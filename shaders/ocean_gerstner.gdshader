shader_type spatial;
// 风格化写实海面：5 波 Gerstner 位移 + 解析法线 + 解析水深（浅水通透）+ 泡沫 + 峰值高光。
//
// 波表由 GDScript（scripts/world/wave_model.gd）在运行时写入 wave_data，
// 保证 CPU 浮力采样与 GPU 位移使用完全相同的参数。
// 色彩决策集中在上层：本 shader 只接受 uniform，不硬编码"世界观"色调。
//
// 三个关键分支 / 机制：
//   * 正面（从水面上方看）：高频细节法线按距离衰减，只留涌浪明暗 + 浪尖泡沫，
//     避免 3–20 m 处铺满 5 cm 白色碎纹的"湿羊毛/砂纸"质感（VISUAL_QA S2）。
//   * 浅水通透（VISUAL_QA V17）：透明 pass 里 hint_depth_texture 读到的是水面
//     自身的深度，thickness≈0，所以不再用它。改为采样 TerrainBuilder 烘焙的
//     解析海底高度图（terrain_height_map），得到真实水深，再据此决定水色、
//     alpha、岸边泡沫与透明度 —— 浅水能看到礁盘，深水接近不透明。
//   * 地平线裙边：最远处的水面按距离溶进雾色并淡出 alpha，修掉"天空/海面"
//     3–4 px 硬接缝（水面之上）与水下地平线黑带（水面网格边缘的掠射全反射）。
//   * 背面（从水下抬头看）：按 cos(视线,法线) 分出 Snell's window（折射天空，
//     明亮）+ 全反射区（暗青）；越深 both 越暗（深海真实性，由 uniform 推送）。

render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

const float TAU_F = 6.28318530718;
const float GRAVITY_F = 9.81;

uniform vec4 wave_data[6];
uniform int wave_count = 6;
uniform float wave_time : hint_range(0.0, 100000.0) = 0.0;
uniform float wave_amplitude : hint_range(0.0, 4.0) = 1.0;

uniform vec3 deep_color : source_color = vec3(0.008, 0.048, 0.092);
uniform vec3 shallow_color : source_color = vec3(0.040, 0.290, 0.345);
uniform vec3 crest_color : source_color = vec3(0.310, 0.545, 0.650);
uniform vec3 foam_color : source_color = vec3(0.880, 0.945, 0.975);
uniform vec3 sky_tint : source_color = vec3(0.240, 0.420, 0.575);

global uniform vec4 solar_reflection;
uniform float rainfall = 0.0;
uniform float sea_mist = 0.0;
uniform float depth_falloff : hint_range(0.5, 40.0) = 14.0;
uniform float foam_depth : hint_range(0.2, 12.0) = 1.7;
uniform float crest_foam_height : hint_range(0.0, 4.0) = 1.45;
uniform float foam_sharpness : hint_range(0.5, 12.0) = 0.88;

uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.32;
uniform float detail_scale : hint_range(0.0, 1.0) = 0.045;
uniform float detail_scroll = 0.02;
// 细波在近处清晰，远处逐步过渡到较宽的风浪。
uniform vec2 detail_fade_range = vec2(15.0, 220.0);

uniform float fresnel_power : hint_range(1.0, 9.0) = 5.0;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.166;
uniform float specular_strength : hint_range(0.0, 2.0) = 0.32;
uniform float peak_highlight : hint_range(0.0, 4.0) = 0.25;

// 水下看水面：Snell's window 参数（cos(入射角) 的两个门限）与两种颜色。
// 临界角 48.6° → cos ≈ 0.661。门限收窄到 0.60..0.70（旧版 0.62..0.78 的宽过渡
// 会让整个上半个屏幕都变成"窗口"），窗口边缘再由细节法线扰动成波浪形。
uniform vec2 snell_window_range = vec2(0.54, 0.78);
uniform vec3 under_tir_color : source_color = vec3(0.085, 0.235, 0.300);
uniform vec3 under_sky_color : source_color = vec3(0.480, 0.700, 0.800);
// 窗口亮度（旧版 1.05 + ALBEDO 双重叠加，在 ACES 下整块过曝成白斑）。
uniform float under_window_emission : hint_range(0.0, 4.0) = 0.42;
// 夜景：夜里水面不能比天空更黑（用户报告"晚上天空是白的、水面是黑的"）。
// 由 ocean.gd 按昼夜推送 0..1。
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

// --- 解析水深（VISUAL_QA V17）：地形块高度图 -------------------------------
// 各地块使用原始网格分辨率的高度图，并排存在同一张 R 纹理里；
// world = (x0, z0, size_x, size_z)，uv = (u0, v0, du, dv)。
#include "res://shaders/seabed.gdshaderinc"
// 浅水透明度：0 m 水深处最透，shallow_clarity_depth 米之后接近不透明。
// 礁盘顶在 -3 m 上下、大部分在 7–17 m —— 透明区间必须覆盖到 ~20 m 才能看到礁盘，
// 但 25 m 之后必须回到近乎不透明（否则整片海都变成玻璃）。
uniform float shallow_alpha_min : hint_range(0.0, 1.0) = 0.58;
uniform float shallow_clarity_depth = 6.7;

// --- 地平线裙边：远处水面按距离溶进雾色，再淡出 alpha ----------------------
uniform vec3 horizon_color : source_color = vec3(0.66, 0.78, 0.87);
uniform vec2 horizon_fade_range = vec2(400.0, 3200.0);
uniform vec2 horizon_alpha_range = vec2(3000.0, 9500.0);

// --- 深层水体：从水下看水面时的深度压暗（由 EnvironmentController 推送） --
uniform float under_depth_darkening : hint_range(0.0, 1.0) = 0.0;
/// 相机离水面的距离越近越接近 1。等于 1 时把"从下往上看的水面"整体读成天空：
/// 眼睛贴着水线时，现实中看到的就是"透出水面的明亮天空"，而不是暗色全反射。
uniform float surface_sky_lift : hint_range(0.0, 1.0) = 0.0;

varying float v_world_height;
varying vec3 v_world_pos;
varying float v_crest;

vec3 gerstner_offset(vec2 xz, float t, out vec3 out_normal) {
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	vec3 offset = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		if (i >= wave_count) {
			break;
		}
		vec4 w = wave_data[i];
		vec2 dir = normalize(w.xy);
		float k = TAU_F / max(w.w, 0.001);
		float phase_speed = sqrt(GRAVITY_F / k);
		float q = w.z * wave_amplitude;
		float a = q / k;
		float f = k * (dot(dir, xz) - phase_speed * t);
		float cf = cos(f);
		float sf = sin(f);

		offset += vec3(dir.x * a * cf, a * sf, dir.y * a * cf);

		tangent += vec3(-q * dir.x * dir.x * sf, q * dir.x * cf, -q * dir.x * dir.y * sf);
		binormal += vec3(-q * dir.x * dir.y * sf, q * dir.y * cf, -q * dir.y * dir.y * sf);
	}
	out_normal = normalize(cross(binormal, tangent));
	return offset;
}

// 单个地形块的高度采样。未命中（或该槽位未启用）返回一个极小的哨兵值。
// 注意：不访问 stage built-in（本项目 shader helper 约定）。
void vertex() {
	// 以世界坐标计算波场：网格跟随相机移动时波形不会"粘"在网格上。
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 world_xz = world_origin.xz + VERTEX.xz;

	vec3 normal;
	vec3 offset = gerstner_offset(world_xz, wave_time, normal);

	VERTEX.xz += offset.xz;
	VERTEX.y += offset.y;

	NORMAL = normal;

	v_world_height = offset.y;
	v_world_pos = world_origin + VERTEX;
	v_crest = clamp(offset.y / max(0.05, wave_amplitude * 1.4), 0.0, 1.0);
}

// One short-lived impact per cell. Keep rings inside the cell and integrate
// their width over the pixel footprint at grazing angles.
float rain_ring(vec2 pos, float t) {
	vec2 cell = floor(pos);
	float phase = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 4375.5453);
	float age = fract(phase + t * 2.6);
	vec2 center = vec2(0.28) + 0.44 * fract(phase * vec2(13.3, 27.1));
	float dist = length(fract(pos) - center);
	float width = max(fwidth(dist), 0.022);
	return (1.0 - smoothstep(0.0, width, abs(dist - age * 0.26)))
		* (1.0 - age) * min(1.0, 0.032 / width);
}

void fragment() {
	// --- 细节法线（两层不同流速的滚动，避免明显的平铺感） ---------------------
	// 叠加两法线图：平面法线 (0.5,0.5) 相加再减 1 必须回到 (0,0)，否则会得到
	// 一个恒定的假偏移，把整个水面推向同一个高光方向。
	vec2 world_uv = v_world_pos.xz * detail_scale;
	vec3 n1 = texture(detail_normal, world_uv + vec2(wave_time * detail_scroll, wave_time * detail_scroll * 0.6)).rgb;
	vec3 n2 = texture(detail_normal, world_uv * 2.7 - vec2(wave_time * detail_scroll * 1.7, wave_time * detail_scroll * 0.9)).rgb;
	vec2 raw_detail = n1.xy + n2.xy - 1.0;
	// Crossing chop breaks up the parallel streaks at low viewing angles.
	vec2 chop_uv = mat2(vec2(0.42, 0.90), vec2(-0.90, 0.42)) * world_uv;
	vec2 chop = texture(detail_normal, chop_uv * vec2(0.53, 1.4) - wave_time * 0.035).xy - vec2(0.5);
	raw_detail = raw_detail * 0.70 + chop.yx * (0.69 + 0.52 * rainfall);

	// 相机在世界空间的位置：用世界高度判断"从水下看"（与网格绕序无关）。
	vec3 camera_world = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_camera = camera_world - v_world_pos;
	float view_distance = length(to_camera);

	// S2：细节法线必须按距离衰减，否则 3–20 m 处会铺满厘米级白色高光碎纹
	// （"湿羊毛 / 砂纸"）。
	float detail_fade = 1.0 - smoothstep(detail_fade_range.x, detail_fade_range.y, view_distance);
	// Broader wind ripples stay visible after the fine surface texture fades.
	vec2 wind_uv = v_world_pos.xz * 0.007 + vec2(wave_time * 0.004, -wave_time * 0.003);
	vec2 wind_ripples = texture(detail_normal, wind_uv).xy - vec2(0.5);
	float wind_mix = smoothstep(18.0, 86.0, view_distance);
	vec2 detail_xy = raw_detail * detail_fade
		+ wind_ripples * wind_mix * (1.0 - smoothstep(150.0, 440.0, view_distance));
	// Fragment normals are in view space. Perturb the wave normal in world space.
	// High frequency capillary waves live only in the foreground.
	vec2 ripple = texture(detail_normal, chop_uv * vec2(4.8,7.5) + wave_time * vec2(.026,-.058)).xy - .5;
	detail_xy += (.24 + rainfall * .22) * ripple.yx * (1.-smoothstep(6.,43.,view_distance));
	vec3 wave_normal = mat3(INV_VIEW_MATRIX) * NORMAL;
	// At grazing angles the two-sided mesh can expose the underside of a crest.
	// Keep the lighting on the viewer's side of the water across those triangles.
	bool seen_from_below = camera_world.y < v_world_pos.y;
	if ((wave_normal.y < 0.0) != seen_from_below) {
		wave_normal *= -1.0;
	}
	vec3 normal_ws = normalize(wave_normal + vec3(detail_xy.x, 0.0, detail_xy.y) * detail_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal_ws, 0.0)).xyz);

	float storm = rainfall;

	// 地平线裙边：远处水面溶进雾色。水面在水平线附近本来就在反射天空/雾，
	// 这样天空与海面之间不再有 3–4 px 的硬接缝；水下则同时消掉水面网格
	// 最外圈的掠射黑带（VISUAL_QA V02 残留）。
	float horizon_fade = smoothstep(horizon_fade_range.x, horizon_fade_range.y, view_distance);
	float horizon_dissolve = smoothstep(horizon_alpha_range.x, horizon_alpha_range.y, view_distance);

	if (seen_from_below) {
		// ================== 从水下看水面背面（S1） ==========================
		// 物理：约 48.6° 的 Snell 锥内能看到折射后的天空 —— 明亮、有波纹、朝
		// 天顶更亮；锥外是全反射 —— 暗青，反射的是水下视野而不是黑色。
		//
		// 修复用户报告的"水下往上看就是一片亮光"：
		//   * 门限从 0.62..0.78 收窄到 0.60..0.70，窗口读成一个真正的圆窗；
		//   * 窗口亮度分成 ALBEDO(0.55×) + EMISSION(0.55×) 两份，不再双重叠加；
		//   * 窗口内做出"天顶更亮 / 靠边更暗"的梯度，并在边缘压一圈窄 TIR 暗环，
		//     让亮区有边界、有层次，而不是一整块过曝白斑。
		float cos_i = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		// 细节法线扰动窗口边界：水面在动，Snell 窗的边缘不能是完美圆。
		// 低频样本驱动窗口边界：高频法线会走样成毛刺，改用 LOD 2 的低频采样。
		vec2 lf = textureLod(detail_normal, world_uv * 0.18, 2.0).xy;
		float wobble = clamp(length(lf - vec2(0.5)) * 3.0, 0.0, 0.8);
		float cos_w = clamp(cos_i + (wobble - 0.22) * 0.030, 0.0, 1.0);
		float window = smoothstep(snell_window_range.x, snell_window_range.y, cos_w);
		float zenith_lift = smoothstep(snell_window_range.y, 1.0, cos_w);
		float ripple = 0.62 + 0.45 * wobble;
		vec3 sky_refr = under_sky_color * ripple * mix(0.62, 1.0, zenith_lift);
		// 风暴时透过水面的天空变暗、变绿。
		sky_refr *= mix(1.0, 0.58, storm);
		// 深海：窗口变暗变青，但仍保留轮廓（不是消失）。
		sky_refr *= mix(1.0, 0.38, under_depth_darkening);
		// 全反射区：暗青顶棚 + 轻微波纹明暗游动。
		vec3 tir = under_tir_color * mix(1.0, 1.20, storm);
		tir *= 0.55 + wobble * 0.45;
		tir *= mix(1.0, 0.72, under_depth_darkening);
		// 极浅水 + 极掠射角：此时视线几乎是贴着水面出去的，物理上看到的是"透出
		// 水面的地平线天空"，而不是暗色全反射。不做这层混合的话，相机停在 0.1 m
		// 时屏幕上半部会是一整片近黑顶棚（用户报告的"水线以上纯黑"）。
		float shallow_lift = 0.38 * (1.0 - under_depth_darkening)
			* smoothstep(0.40, 0.02, cos_i) * smoothstep(1.5, 18.0, view_distance);
		tir = mix(tir, under_sky_color * 1.25, clamp(shallow_lift, 0.0, 0.88));
		// 紧贴 Snell 边界外侧的 TIR 暗环：让窗口有"圆窗"的边，而不是渐变光斑。
		float edge_cos = (snell_window_range.x + snell_window_range.y) * 0.5;
		float tir_ring = smoothstep(edge_cos - 0.10, edge_cos - 0.01, cos_w) * (1.0 - window);
		// 窗口内侧边缘的窄青白高光（折射压缩在天顶方向更亮）。
		float window_rim = exp(-pow((cos_w - edge_cos) / 0.055, 2.0));
		float rim_energy = window_rim * (1.0 - under_depth_darkening * 0.7);

		ALBEDO = mix(tir, sky_refr * 0.18, window);
		ALBEDO *= mix(1.0, 0.55, tir_ring);
		EMISSION = mix(tir * 0.80, sky_refr, window) * under_window_emission;
		EMISSION += vec3(0.35, 0.62, 0.72) * rim_energy * 0.22;
		// 夜景：窗口亮度随夜光下降；TIR 区保留一点月光反射，避免整块黑顶棚。
		EMISSION *= mix(1.0, 0.42, night_factor);
		EMISSION += vec3(0.05, 0.09, 0.13) * window * (0.0 + night_factor);
		ROUGHNESS = 0.10;
		SPECULAR = 0.35;
		METALLIC = 0.0;
		AO = 1.0;
		AO_LIGHT_AFFECT = 0.0;

		// 地平线：最远端溶进水下雾色并淡出，消掉水面网格边缘的黑色横带。
		ALBEDO = mix(ALBEDO, horizon_color, horizon_fade * 0.95);
		EMISSION *= (1.0 - horizon_fade);

		// 极浅水：眼睛贴着水线时，整片水面应读成"透出水面的天空"而不是暗顶棚。
		// 这是"水位线以上纯黑"的最终修补（着色器侧），与环境侧的 BG_SKY 修复配合。
		if (surface_sky_lift > 0.001) {
			vec3 sky_look = under_sky_color * mix(1.35, 1.0, clamp(view_distance / 900.0, 0.0, 1.0));
			sky_look *= mix(1.0, 0.62, storm) * mix(1.0, 0.45, night_factor);
			ALBEDO = mix(ALBEDO, sky_look * 0.55, surface_sky_lift);
			EMISSION = mix(EMISSION, sky_look * under_window_emission * 1.9, surface_sky_lift);
		}
		ALPHA = clamp(1.0 - horizon_dissolve * 0.92, 0.0, 1.0);
	} else {
		// ================== 从水面上方看正面 ================================
		// --- 水体厚度：解析水深（V17 的核心） --------------------------------
		// 透明 pass 读屏幕深度得到的是水面自身深度；这里改用烘焙好的海底高度，
		// 得到真实水深，浅水才可能真的透出礁盘。
		float seabed_y = seabed_height_at(v_world_pos.xz);
		float water_depth = max(0.0, v_world_pos.y - seabed_y);
		float shallow_mix = exp(-water_depth / max(depth_falloff, 0.01));

		// --- 颜色：浅水偏青、深水偏靛 ----------------------------------------
		vec3 water = mix(deep_color, shallow_color, shallow_mix);
		// 风暴：水体压成铅灰蓝，和晴朗的蓝绿区分开。
		water = mix(water, vec3(0.075, 0.125, 0.155), storm * 0.55);

		// --- 菲涅尔：掠射角更强反射天空色 ------------------------------------
		float fresnel = .0204 + .9796 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);
		vec3 reflected = reflect(-normalize(to_camera), normal_ws);
		vec3 reflection = mix(horizon_color * 0.68, sky_tint * 0.57, smoothstep(0.0, 0.47, reflected.y));
		water *= 1.0 - .74*fresnel;
		// 夜景：水面不能被压成纯黑 —— 它至少要反射出夜空/月光的一点暗蓝。
		water = mix(water, sky_tint * 0.90, night_factor * 0.45);

		// --- 涌浪明暗：让长波在平面上读得出来（V01：海面不能是一张噪声平面）----
		// 用世界高度（不是归一化 crest）压暗波谷、提亮波峰，形成可读的明暗带。
		float swell = smoothstep(-0.55, 1.05, v_world_height);
		water *= mix(0.60, 1.14, swell);

		// --- 浪峰提亮 + 泡沫 --------------------------------------------------
		float crest = smoothstep(0.35, 1.0, v_crest);
		water = mix(water, crest_color, crest * mix(0.18, 0.30, storm));

		// 泡沫噪声刻意用低频采样：拿高频细节法线当噪声会让泡沫变成砂纸。
		float foam_noise = clamp(length(wind_ripples) * 2.6, 0.0, 1.0);

		// 岸边泡沫只在真的浅（礁顶 / 水线附近）出现。解析水深保证深海 foam=0，
		// 不会回归"整片海面铺满泡沫"的旧问题。
		float shore_foam = 1.0 - smoothstep(0.0, max(foam_depth, 0.01), water_depth);
		// 只有真正的浪尖才出白沫：门限抬高 + 过渡收窄。
		float crest_foam = smoothstep(crest_foam_height, crest_foam_height + 0.22, v_world_height);
		// 风暴白浪：浪峰位置更普遍地翻白。
		float storm_foam = smoothstep(0.46, 0.79, v_crest) * storm;
		float foam = clamp((shore_foam * 0.85 + crest_foam * 0.55 + storm_foam * 0.75)
			* foam_noise * foam_sharpness, 0.0, 1.0);

		// Breaking edge, receding lace and torn bubbles, all tied to local water depth.
		float froth_noise = (.5 + chop.x*.31 + ripple.x*.51 + raw_detail.y*.42);
		// A receding swash separates into radial folds and thin lace. Its
		// breakup follows the same wave time as the player and waterline.
		float drain = sin(1.67*wave_time + dot(v_world_pos.xz, vec2(.31,.17)) + 1.1*chop.x);
		float swash = water_depth + .21*chop.x + .08*ripple.y - .10*drain;
		float front = 1. - smoothstep(.08,.34,swash);
		float strand = 1. - smoothstep(.01,.15,abs(swash - .61 - .24*raw_detail.x));
		float pulse = abs(fract(swash*1.51 - .14*wave_time + .13*chop.y)-.5);
		float lace = 1. - smoothstep(.015,.082+min(.12,fwidth(swash)),pulse);
		foam *= mix(1.,.54+.14*drain,shore_foam);
		foam += (.64*front + .45*strand + (.17+.31*lace)*shore_foam) * smoothstep(.24,.71,froth_noise);
		float impacts = 0.0;
		if (rainfall > 0.001) {
			float froth = 0.47 * n2.r + 0.53 * (chop.x + 0.5);
			float breaker = smoothstep(0.40, 0.71, v_crest + 0.25 * (froth - 0.5));
			foam += storm * breaker * smoothstep(0.44, 0.73, froth) * 0.45;
			impacts = rainfall * rain_ring(v_world_pos.xz * 1.9 + 0.09 * chop, wave_time)
				* (1.0 - smoothstep(6.0, 22.0, view_distance));
		}
		foam = clamp(foam, 0.0, 1.0);
		vec3 final_color = mix(water, foam_color, foam);

		ALBEDO = final_color;
		ROUGHNESS = clamp(mix(roughness_base, 0.72, foam) + storm * 0.10, 0.0, 1.0);
		METALLIC = 0.0;
		SPECULAR = mix(specular_strength, 0.22, foam);

		// 峰值高光：浪尖处额外提高高光强度，产生"亮点缀在水脊上"的效果。
		float peak = smoothstep(0.55, 1.0, v_crest) * peak_highlight;
		float glint = smoothstep(0.19, 0.40, dot(detail_xy, vec2(0.8, 0.6))) * fresnel * (1.0 - night_factor);
		EMISSION = crest_color * peak * 0.08 + foam_color * foam * 0.02 + reflection * (glint*.36 + fresnel*.61) * (1.-foam) * (1.-storm*.43);
		EMISSION += (vec3(0.018, 0.052, 0.068) * (0.5 + swell) * storm
			+ foam_color * (impacts * 0.24 + foam * storm * 0.15)) * (1.0 - night_factor);
		// 夜景：海面必须"比天空略暗但看得见"。夜里太阳/月亮能量都很低，纯物理
		// 着色会把水面压成纯黑（用户报告"水面是黑的"）。给一层很暗的蓝色月光
		// 反射：近处弱、掠射角（远处）稍强，模拟海面把夜空反射回相机。
		// Geometric glints and a softer aureole reflected by the unresolved
		// capillary waves beyond the camera's pixel footprint.
		float sunlight = max(dot(reflected,solar_reflection.xyz),.0);
		float scatter = 1. - smoothstep(.08,.69,solar_reflection.y);
		vec3 incident = mix(vec3(1.,.94,.78),vec3(1.,.44,.14),scatter*.91);
		float sheen = 1.83*pow(sunlight,196.) + .32*pow(sunlight,27.);
		float sea_glow = sheen * (1.-foam) * solar_reflection.w * (.13+.87*fresnel);
		EMISSION += incident * sea_glow;
		float night_sea = night_factor * (0.55 + 0.45 * fresnel);
		EMISSION += vec3(0.085, 0.134, 0.206) * night_sea * (0.79 + 0.56 * swell);
		EMISSION += foam_color * foam * night_factor * 0.45;

		// V17：浅水通透。水深 -> 透明度：几十厘米的水几乎全透，8 m 之后接近
		// 不透明；掠射角（fresnel）重新把水面推向不透明（反射天空），这样远处
		// 海面不会变成一块"透明玻璃"。泡沫也必须不透明，否则白沫会透出海底。
		float clarity = exp(-1.3 * water_depth / max(shallow_clarity_depth, 0.1)) * (1.0 - storm * 0.75);
		float shallow_alpha = mix(.999, shallow_alpha_min, clarity);
		float opacity_lock = max(fresnel, clamp(foam * 1.6, 0.0, 1.0));
		ALPHA = clamp(mix(shallow_alpha, 1.0, opacity_lock), 0.0, 1.0);
		// 夜景不透明化：白天浅水透明是为了看见礁盘；夜里水下漆黑，透明表层
		// 只会把"海底的黑"当成"海面的黑"露出来（用户报告"晚上水面是黑的"）。
		ALPHA = clamp(mix(ALPHA, 1.0, night_factor * 0.85), 0.0, 1.0);

		// 地平线裙边：颜色溶进雾色，最远端继续淡出 alpha 与背景（天空）无缝衔接。
		// 远处水面在物理上就是"天空的镜子"，所以这一段必须走不带光照的 emission：
		// 只混 ALBEDO 会被环境光乘暗，与天空差一截（这就是残留的 3–4 px 硬接缝）。
		float mist = (1.0 - exp(-sea_mist * sea_mist * view_distance * 0.044)) * (1.0 - night_factor * 0.6);
		horizon_fade = max(horizon_fade, mist);
		ALBEDO = mix(ALBEDO, horizon_color * 0.10, horizon_fade);
		EMISSION *= (1.0 - horizon_fade);
		EMISSION += horizon_color * horizon_fade * 1.32;
		ALPHA *= (1.0 - horizon_dissolve);

		// 水面接收阴影会让远海出现诡异的暗块，这里衰减阴影影响。
		AO = 1.0;
		AO_LIGHT_AFFECT = 0.0;
	}
}
