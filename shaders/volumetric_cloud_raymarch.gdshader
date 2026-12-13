shader_type spatial;
// 体积云 raymarch —— M3
//
// 渲染载体：一个以相机为中心的大反立方体（camera 在内部），
// 只用来产生「每个像素一条射线」的片元；密度本身在一个世界空间的
// 水平云层板（layer_base..layer_top）里积分。
//
// 密度来源：scripts/sky/cloud_density.gd 在启动时用 FastNoiseLite 烘焙的
// ImageTexture3D（R=基础 FBM+域扭曲, G=高频侵蚀, B=大尺度团簇）。
// 漂移/呼吸：本 shader 里解析 curl 噪声对采样坐标做无散度扰动，
// 因此运行时不需要重传纹理。
//
// 所有颜色决策都来自 uniform（sun_color / ambient_top / ambient_bottom /
// cloud_scatter_color），脚本按昼夜与天气写入；shader 内不出现"世界观色调"。
//
// 视觉 QA 修复（"云像一团糊掉的棉絮 / 细长噪声条"，本轮）：
//   * 形态：B 通道（~900 m 波长）从"18% 微调"改为真正的**大尺度成团**门限，
//     积云之间因此有蓝天间隙；R 通道做花椰菜状团块；G 通道只在 0<d<1 的
//     云缘做侵蚀（不再把云体挖成丝状）。
//   * 高度：云底平、云顶被 G 通道扰动成起伏的塔状（旧版是两条 smoothstep
//     夹出的光滑穹顶，看着像失焦的圆斑）。
//   * 步进：近密远疏的非均匀步幅 + 去掉空域跳步，修掉低仰角下的"条纹"。
//   * 光照：双叶 HG 相函数（前向银边 + 背向散射）、云底压暗、云缘银边、
//     风暴云保留可读的灰蓝体块而不是一片黑。
//   * `fog_disabled`：云是 0.5–7 km 的几何体，会被水面之上那层**白天亮色**
//     的环境雾几乎 100% 洗白（风暴/夜里"整片天是灰白色、看不到云"的根因）。
//     云的远近融合由本 shader 自己的 distance_fade 负责。
//
// 性能（VISUAL_QA S13）：max_march_distance 7000、light_taps 2、步数由
// cloud_manager 按画质档位压过（STEPS_SCALE 0.68），本轮不改这些上限。

render_mode unshaded, cull_front, depth_draw_never, blend_mix, fog_disabled;

const float TAU_F = 6.28318530718;
const float PI_F = 3.14159265359;

// --- 体积密度场 -------------------------------------------------------------

// 密度纹理（RGBA8）。R=基础密度，G=高频侵蚀，B=大尺度团簇。
uniform sampler3D density_volume : filter_linear, repeat_enable;
// 世界空间 -> 纹理 UV 的缩放（= 1.0 / 云密度域边长，米）。
uniform float volume_scale = 0.0004166667;

// R=基础密度，G=边缘侵蚀，B=团簇（只影响分布细节，不改变总覆盖度）
// 由脚本以 coverage 控制阈值，boids 永远不会修改这个值。

// --- 时间 / 天气 ------------------------------------------------------------

uniform float time_seconds = 0.0;
uniform float coverage = 0.55;
uniform float layer_base = 620.0;
uniform float layer_top = 1700.0;
uniform float extinction = 0.030;
uniform float detail_erosion = 0.36;
uniform float warp_strength = 34.0;
uniform vec3 wind_scroll = vec3(0.0);

// --- 光照（全部由 cloud_manager.gd 按昼夜算出） -----------------------------

uniform vec3 sun_direction = vec3(0.0, 0.6, 0.8);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 ambient_top : source_color = vec3(0.42, 0.58, 0.78);
uniform vec3 ambient_bottom : source_color = vec3(0.22, 0.26, 0.34);
uniform vec3 cloud_scatter_color : source_color = vec3(0.93, 0.95, 0.99);
uniform float phase_g = 0.62;

// 风暴强度 0..1：压暗云体、拉低云底、并让云层更"实"（不再是灰滤镜）。
uniform float storm_amount = 0.0;
// 闪电闪光 0..1（cloud_manager 在风暴中随机注入并衰减）。
uniform float lightning_flash = 0.0;

// --- 质量 / 性能 ------------------------------------------------------------

uniform int raymarch_steps = 56;
uniform int light_taps = 2;
// 视觉 QA：7000→4500。distance_fade 之外的远云本来 alpha≈0，多走 2.5 km 只是
// 白烧 GPU（云是性能热点）；4500 m 处云已淡出 72%，画面无差别但步长更细。
uniform float max_march_distance = 4500.0;
uniform float distance_fade = 0.72;
uniform float ambient_energy = 0.60;

// ---------------------------------------------------------------------------
// 噪声工具
// ---------------------------------------------------------------------------

// 交错梯度噪声：给步进起点加偏移，打散步进条带（静态抖动，避免闪烁）。
float interleaved_gradient_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// 白噪声抖动：交错梯度噪声在步长 >30 m 时会留下规则的斜向网纹（截图上很明显的
// "布纹"），这里与白噪声混合，把结构化图案打散。
float pixel_hash_noise(vec2 pixel) {
	vec3 p3 = fract(vec3(pixel.x, pixel.y, pixel.x) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 竖直剖面：平底 + 起伏塔顶。`wobble` (0..1) 来自**低频**团簇通道，让不同水平
// 位置的云顶/云底高度不同（积云塔/花椰菜），而不是一个光滑穹顶。
float height_profile(float height_fraction, float wobble) {
	float bottom = smoothstep(0.0, 0.12 + wobble * 0.10, height_fraction);
	float top_start = 0.28 + wobble * 0.34;
	float top = 1.0 - smoothstep(top_start, top_start + 0.40, height_fraction);
	return bottom * top;
}

// 解析 curl 噪声：两个正弦势场 F=(F1,F2,0) 的旋度。
// 无散度 => 采样空间被"推着走"而不是整体缩放，体积会呼吸、漂移。
// 返回单位约等于米（由 warp_strength 控制振幅）。
vec3 curl_offset(vec3 p, float t) {
	float f = 0.0028;                       // ~1/357 m 的涡旋尺度
	vec3 k1 = vec3(0.94, 0.22, 0.61) * (f * TAU_F);
	vec3 k2 = vec3(-0.57, 0.31, 1.05) * (f * TAU_F);
	float theta1 = dot(k1, p) + t * 0.055;
	float theta2 = dot(k2, p) - t * 0.047;
	float c1 = cos(theta1);
	float c2 = cos(theta2);
	// curl(F) = (-dF2/dz, dF1/dz, dF2/dx - dF1/dy)
	vec3 curl = vec3(-k2.z * c2, k1.z * c1, k2.x * c2 - k1.y * c1);
	return curl / (f * TAU_F) * warp_strength;
}

// 基础密度（不含 curl 扰动，光路采样用：省三角函数）。
float density_raw(vec3 p) {
	float thickness = max(layer_top - layer_base, 1.0);
	float height_fraction = clamp((p.y - layer_base) / thickness, -0.2, 1.2);
	vec3 uv = p * volume_scale - wind_scroll;
	// 竖直去相干：让不同高度的切片用不同的水平偏移。只有一种图案被竖直拉伸时，
	// 积云会读成“薄饼”；这里用两个低频正弦做廉价的 3D 扭曲
	// （比再采样一张噪声便宜得多），云体随高度自然错位、有塔状结构。
	uv.x += sin(p.y * 0.0042) * 0.040 + sin(p.z * 0.0017) * 0.022;
	uv.z += cos(p.y * 0.0037) * 0.040 + cos(p.x * 0.0019) * 0.022;
	vec4 voxel = texture(density_volume, uv);

	float profile = height_profile(height_fraction, voxel.g);
	if (profile <= 0.0005) {
		return 0.0;
	}

	// 大尺度团簇：决定"哪片天有云"，让积云成团、云间留出蓝天。
	float clump = smoothstep(0.30, 0.80, voxel.b);
	// 覆盖度 -> 阈值。coverage 低时只有团簇核心出云（疏朗的晴积云），
	// coverage 高时整层连成一片（层积云/风暴云）。
	float threshold = mix(0.70, 0.20, clamp(coverage, 0.0, 1.0));
	float shape = voxel.r * mix(0.70, 1.18, clump);
	float density = smoothstep(threshold, threshold + 0.075, shape);
	if (density <= 0.001) {
		return 0.0;
	}

	// 云缘侵蚀：只在 0<d<1 的边缘生效（不会挖穿云体），
	// 高频噪声 + 团簇权重 -> 花椰菜状轮廓，而不是丝状噪声。
	float rim = density * (1.0 - density) * 4.0;
	float erosion = voxel.g * detail_erosion * (0.55 + 0.45 * clump);
	density = clamp(density - erosion * rim * 1.05, 0.0, 1.0);
	return density * profile;
}

// 完整密度：带 curl 采样空间扰动（主 march 用）。
float density_at(vec3 p) {
	vec3 warped = p + curl_offset(p, time_seconds);
	return density_raw(warped);
}

// Henyey-Greenstein 相位函数。
float henyey_greenstein(float cos_theta, float g) {
	float g2 = g * g;
	float denom = 1.0 + g2 - 2.0 * g * cos_theta;
	return (1.0 - g2) / (4.0 * PI_F * max(pow(denom, 1.5), 0.0001));
}

// 朝太阳方向 2~3 次采样的光学厚度 -> 透过率。
// 只取真实消光的一部分（多重散射近似）：云体内部不会压成纯黑，
// 同时保留云顶亮、云底暗的方向感。阳光采样步长按云层厚度自适应。
float sun_transmittance(vec3 p) {
	float thickness = max(layer_top - layer_base, 1.0);
	float step_len = max(thickness * 0.14, 16.0);
	float optical_depth = 0.0;
	vec3 sample_pos = p;
	for (int i = 0; i < 3; i++) {
		if (i >= light_taps) {
			break;
		}
		sample_pos += sun_direction * step_len;
		optical_depth += density_raw(sample_pos) * step_len;
		step_len *= 1.65;
	}
	float transmittance = exp(-optical_depth * extinction * 0.55);
	// 多次散射的兜底亮度：让厚云内部保留灰蓝色而不是死黑。
	return max(transmittance, 0.18);
}

// ---------------------------------------------------------------------------
// 片元
// ---------------------------------------------------------------------------

#include "res://shaders/cloud_banks.gdshaderinc"

void fragment() {
	// 世界空间相机位置 / 射线方向。反立方体的远端面给出每个像素的方向。
	vec3 camera_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 fragment_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ray_dir = normalize(fragment_world - camera_pos);

	float thickness = max(layer_top - layer_base, 1.0);

	// --- 与云层板求交 ------------------------------------------------------
	if (ray_dir.y < -0.11 || (ray_dir.y <= 0.0 && storm_amount + fog_bank < 0.001)) {
		discard;
	}
	vec4 banks = cloud_banks(ray_dir, camera_pos);
	float elevation = max(ray_dir.y, 0.0001);
	float t_enter = max((layer_base - camera_pos.y) / elevation, 0.0);
	float t_exit = min((layer_top - camera_pos.y) / elevation, max_march_distance);
	// Distant clouds already cover the horizon. Restrict expensive density
	// and self-shadow samples to directions with a visible near layer.
	float nearby = smoothstep(0.21, 0.67, elevation) * (1.0 - fog_bank)
		* 0.62 * smoothstep(0.12, 0.57, coverage) * (1.0 - smoothstep(0.46, 0.98, storm_amount));
	int steps = 0;
	if (t_exit > t_enter && nearby > 0.004) {
		float quality = mix(0.65, 1.0, smoothstep(0.23, 0.70, elevation));
		steps = clamp(int(float(raymarch_steps) * quality), 14, 160);
	}
	float span = max(t_exit - t_enter, 1.0);
	// 白噪声 + 交错梯度混合：纯 IGN 在大步长下会显出规则斜纹。
	float jitter = mix(interleaved_gradient_noise(FRAGCOORD.xy),
		pixel_hash_noise(FRAGCOORD.xy), 0.70);

	jitter = mix(0.5, jitter, 0.29);
	float cos_theta = dot(ray_dir, sun_direction);
	// 双叶相位：前向（银边/透光） + 弱背向（逆光厚度感）。
	float phase = mix(henyey_greenstein(cos_theta, phase_g),
		henyey_greenstein(cos_theta, -0.22), 0.32);

	// 远处淡出区间：把「不透明度」淡出到 0，让远云融进天空色，
	// 而不是把辐亮度压黑（后者在地平线留一条暗斑带）。
	float fade_start = max_march_distance * distance_fade;

	vec3 scattered = vec3(0.0);
	float transmittance = 1.0;

	int step_index = 0;
	while (step_index < steps) {
		if (transmittance < 0.008) {
			break;
		}
		// 近密远疏：前 1/4 步数走完约 22% 的路程，近处云缘锐利；
		// 越远步长越大（远景只剩雾状体积，粗步幅看不出来）。
		float u0 = (float(step_index) + jitter) / float(steps);
		float u1 = (float(step_index) + 1.0 + jitter) / float(steps);
		float s0 = u0 * (0.42 + 0.58 * u0);
		float s1 = u1 * (0.42 + 0.58 * u1);
		float t0 = t_enter + span * s0;
		float t1 = t_enter + span * s1;
		float step_len = max(t1 - t0, 0.5);
		vec3 p = camera_pos + ray_dir * (t0 + (t1 - t0) * 0.5);
		float density = density_at(p);
		if (density <= 0.002) {
			// 空域跳步：远段无云时一次跨两步（近处保持细步幅，避免把云缘跳掉）。
			// 这是性能热点唯一允许的"偷时间"手段：云壳全屏、步数是最大开销。
			step_index += (u0 > 0.35) ? 2 : 1;
			continue;
		}
		float sigma = density * extinction;
		float step_transmittance = exp(-sigma * step_len);
		float shadow = sun_transmittance(p);

		float height_fraction = clamp((p.y - layer_base) / thickness, 0.0, 1.0);
		vec3 ambient = mix(ambient_bottom, ambient_top, smoothstep(0.0, 0.78, height_fraction));
		// 云底暗、云顶亮（廉价的环境光遮蔽 + 自阴影方向感）。
		float base_darken = mix(0.66, 1.0, smoothstep(0.05, 0.78, height_fraction));
		// 银边：云缘/薄云朝向太阳时透光最强，是"积云"最关键的读图线索。
		float rim = 1.0 - smoothstep(0.0, 0.55, density);
		float toward_sun = clamp(cos_theta * 0.5 + 0.5, 0.0, 1.0);
		float lining = rim * rim * toward_sun * toward_sun;

		vec3 radiance = cloud_scatter_color * (
			sun_color * (shadow * phase * 1.95 * base_darken + 0.10)
			+ ambient * ambient_energy * (0.42 + 0.58 * shadow)
			+ ambient_top * 0.20
		);
		// 银边额外的一层前向散射（不是简单加白：随太阳色温变化）。
		radiance += cloud_scatter_color * sun_color * lining * 0.48 * shadow;

		// --- 风暴：灰蓝低对比、云底更暗，但保留可读的体块 ----------------
		// 风暴里太阳/环境 uniform 都已被压暗，乘出来的辐亮度会趋近 0（截图上是
		// 一整块纯黑"天洞"）。过cast 云底实际由整个天空穹顶照亮，所以这里直接用
		// "天空亮度"的绝对档位（随 cloud_scatter_color 的昼夜缩放自动变暗）。
		if (storm_amount > 0.001) {
			float overcast = (0.32 + 0.22 * shadow)
				* mix(0.62, 1.05, smoothstep(0.05, 0.85, height_fraction));
			vec3 storm_lit = cloud_scatter_color * overcast * vec3(0.94, 0.97, 1.04);
			radiance = mix(radiance, storm_lit, storm_amount);
		}

		// 夜间下限：夜里 sun_color 被压到近零，云体辐亮度会低于天空本身，
		// 看起来就是一个一个纯黑洞（用户报“晚上云是黑块”）。
		// 物理上云是被整个天空穹顶照亮的，所以给一个随照明变暗的绝对下限。
		float light_dim = 1.0 - clamp(dot(sun_color, vec3(0.333)) * 3.0, 0.0, 1.0);
		if (light_dim > 0.01) {
			vec3 sky_dome_lit = cloud_scatter_color
				* (ambient_top * 1.55 + ambient_bottom * 0.85) * 1.35;
			radiance = mix(radiance, max(radiance, sky_dome_lit), light_dim);
		}

		// 闪电：从云团内部把体积点亮（只加在受光/上部云体，避免整屏泛白）。
		if (lightning_flash > 0.001) {
			float bolt = lightning_flash * (0.35 + 0.65 * height_fraction);
			radiance += vec3(0.72, 0.80, 0.95) * bolt * 0.85;
		}

		// 远处淡出：只衰减不透明度贡献（见 fade_start 注释）。
		float far_fade = 1.0 - smoothstep(fade_start, max_march_distance, t0);
		float opacity = (1.0 - step_transmittance) * far_fade;

		scattered += transmittance * opacity * radiance;
		transmittance *= 1.0 - opacity;
		step_index += 1;
	}

	float volume_alpha = (1.0 - transmittance) * nearby;
	float alpha = volume_alpha + banks.a * (1.0 - volume_alpha);
	scattered = scattered * nearby + banks.rgb * banks.a * (1.0 - volume_alpha);
	if (alpha <= 0.0035) {
		discard;
	}
	// 预乘累加 / alpha 还原出平均辐亮度：blend_mix 合成得到正确的透射结果
	vec3 average = scattered / max(alpha, 0.001);
	// 非有限值保护：极低光照 + 极端覆盖度下累加量偶尔会落到 NaN/Inf，
	// 渲染结果是整片纯黑云（风暴截图里的"天洞"）。钳到有效范围。
	if (any(isnan(average)) || any(isinf(average))) {
		average = vec3(0.0);
	}
	average = clamp(average, vec3(0.0), vec3(8.0));
	ALBEDO = average;
	ALPHA = alpha;
}
