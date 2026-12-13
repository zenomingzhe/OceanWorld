shader_type canvas_item;
// 水下后处理：色散折射 + 蓝绿衰减 + 深度压暗 + 焦散光斑 + 光柱 + 暗角 + 出水水滴透镜。
// strength = 0 时完全透传，因此可以长期挂在场景里由 Tween 平滑过渡。
//
// VISUAL_QA 修复点：
//   S7  新增廉价的屏幕空间光柱（朝太阳/水面窗的屏幕位置做 10 次径向采样），
//       让水下有"光从上面来"的方向感，而不是一整块均匀青色；
//   S12 deep_tint 抬亮、vignette 0.9 → 0.55、tint_strength 0.62 → 0.45，
//       让 20 m 的沉船/深水地形重新有轮廓（原来四角被压黑、全体被压成青色）。
//   深海（V18 / deep_sea 约 -62 m）：上面的曲线保留中段可读性，另加一档
//       deep_mix（depth_factor^2.2）只作用于最深处 —— 整体压暗 + 吸收红/绿
//       通道，让深区变成"又黑又蓝的水"而不是一块压暗的青色。
// 光柱只在 depth_factor < 0.55（水面附近）时启用，深处自然消失。

render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float depth_factor : hint_range(0.0, 1.0) = 0.0;
uniform float time_scale = 1.0;

uniform vec3 shallow_tint : source_color = vec3(0.72, 0.90, 0.94);
uniform vec3 deep_tint : source_color = vec3(0.075, 0.29, 0.46);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.30;

uniform float distortion_strength : hint_range(0.0, 0.02) = 0.00034;
uniform float aberration : hint_range(0.0, 0.01) = 0.00022;
uniform float vignette_strength : hint_range(0.0, 2.0) = 0.40;
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.18;
// 出水镜头水滴：0 = 没有水珠，1 = 一层大颗水珠透镜。
// 数量固定为 droplet_count（默认 12 颗），位置/半径由固定 hash 序列生成 —— 这是
// 「镜头上挂着几颗水珠」，不是一层铺满屏幕的规则圆环网格。
uniform float droplets : hint_range(0.0, 1.0) = 0.0;
uniform int droplet_count : hint_range(1, 24) = 12;
// 屏幕宽高比：水珠必须是圆的，不能随分辨率变成椭圆（由 underwater_effect.gd 推送）。
uniform float screen_aspect = 1.7778;

// --- 光柱（god rays）--------------------------------------------------------
// sun_screen_uv：太阳（水面 Snell 窗）在屏幕上的位置，由 underwater_effect.gd
// 每帧从相机与主方向光算出来；太阳在画面外时取画面外的点（仍然能给出方向感）。
uniform float view_elevation = 0.0;
uniform vec2 sun_screen_uv = vec2(0.5, -0.35);
uniform float shaft_strength : hint_range(0.0, 1.0) = 0.30;
uniform vec3 shaft_color : source_color = vec3(0.45, 0.75, 0.85);
uniform int shaft_samples = 10;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 采样 + 径向色散 + 蓝绿衰减 + 暗角。
// Godot 的 shader 自定义函数无法访问 stage built-in（SCREEN_UV 等），必须显式传参。
vec3 shade_water(vec2 sample_uv, vec2 screen_uv) {
	vec2 centered = screen_uv - 0.5;
	float ca = aberration * strength;
	vec3 color;
	color.r = texture(screen_texture, sample_uv + centered * ca).r;
	color.g = texture(screen_texture, sample_uv).g;
	color.b = texture(screen_texture, sample_uv - centered * ca).b;

	vec3 tint = mix(shallow_tint, deep_tint, depth_factor);
	color = mix(color, color * tint * 1.45, tint_strength * strength);

	// 深度压暗：主体沿用 S12 的可读性曲线（浅/中段不至于压黑），
	// 深海段（deep_mix，随 depth_factor 陡增）再额外压暗并吸收红/绿通道
	// —— 水对长波吸收最强。但压暗必须留底线：深区要"更深更暗"，不是全黑，
	// 否则海底轮廓/悬浮颗粒全部消失（用户报告"深海往下走太黑了"）。
	float deep_mix = pow(depth_factor, 2.2) * strength;
	color *= mix(1.0, 1.0 - depth_factor * 0.16, strength);
	color *= mix(1.0, 0.88, deep_mix);
	color *= mix(vec3(1.0), vec3(0.62, 0.82, 0.97), deep_mix);
	// Lift the darkest mid-depth silhouettes without pushing white specular highlights.
	color += vec3(.002, .018, .031) * deep_mix * (1.0 - color) * (1.55 - screen_uv.y);

	float vig = 1.0 - smoothstep(0.26, 0.88, length(centered * vec2(1.15, 1.0)));
	color *= mix(1.0, vig, vignette_strength * strength);
	return color;
}

// 屏幕空间光柱：从当前像素朝光源的屏幕位置做 N 次等距采样，
// 只累积「比周围明显更亮」的部分，再做一次柔和衰减 —— 廉价版体积光。
// 显式传 stage/time 参数：Godot 的自定义函数里不要直接依赖 stage built-in。
float light_shafts(vec2 base_uv, vec2 light_uv, float near_surface, float t_sec) {
	vec2 delta = (light_uv - base_uv) * (1.0 / float(max(shaft_samples, 1)));
	vec2 uv = base_uv;
	float accum = 0.0;
	float decay = 1.0;
	for (int i = 0; i < 24; i++) {
		if (i >= shaft_samples) {
			break;
		}
		uv += delta;
		vec3 tap = texture(screen_texture, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
		float brightness = max(max(tap.r, tap.g), tap.b);
		accum += max(brightness - 0.55, 0.0) * decay;
		decay *= 0.88;
	}
	// 竖向条纹：把光柱切成数条（否则是一整片泛白）。
	float lanes = 0.55 + 0.45 * sin(base_uv.x * 46.0 + sin(base_uv.y * 7.0) * 1.4);
	float flicker = 0.85 + 0.15 * sin(t_sec * 0.9 + base_uv.x * 12.0);
	return accum * lanes * flicker * near_surface;
}

// 屏幕空间水滴透镜。返回水珠的采样 uv（被一颗水珠主导），并累加高光。
// 每颗水珠是一个圆形的「放大镜」：采样点向水珠中心收缩（约 48%），再沿左上方向
// 叠一道窄高光 —— 不是均匀圆环。用 out 参数返回，函数内不碰 stage built-in。
// 位置/半径来自固定 hash 序列：同一批水珠在淡出过程中不会逐帧乱跳。
vec3 droplet_lens(vec2 base_uv, float amount, out vec2 lens_uv, out float coverage) {
	vec2 best_uv = base_uv;
	float best = 0.0;
	vec3 highlight = vec3(0.0);
	float aspect = max(screen_aspect, 0.5);
	coverage = 0.0;
	for (int i = 0; i < 24; i++) {
		if (i >= droplet_count) {
			break;
		}
		float fi = float(i);
		float h1 = hash21(vec2(fi, 3.17));
		float h2 = hash21(vec2(fi, 17.31));
		float h3 = hash21(vec2(fi, 41.73));
		float radius = mix(0.045, 0.115, h3);
		// 水珠偏向画面两侧与下缘，中心视野尽量留干净（玩家在看画面中心）。
		vec2 center;
		if (h3 > 0.55) {
			center = vec2(mix(-0.05, 0.24, h1), mix(-0.05, 1.05, h2));
		} else if (h3 > 0.30) {
			center = vec2(mix(0.76, 1.05, h1), mix(-0.05, 1.05, h2));
		} else {
			center = vec2(mix(0.15, 0.85, h1), mix(0.80, 1.08, h2));
		}
		// 水珠沿屏幕缓慢下滑一点点（随淡出幅度变小），像真的挂在镜头上。
		center.y += (1.0 - amount) * 0.06 * (h2 - 0.5);
		vec2 delta = (base_uv - center) * vec2(aspect, 1.0);
		float d = length(delta);
		float clip = 1.0 - smoothstep(radius * 0.86, radius, d);
		float inside = smoothstep(radius, radius * 0.55, d);
		if (clip > best) {
			best = clip;
			// 球面透镜：采样点向中心收缩 → 画面被放大。
			best_uv = center + (base_uv - center) * (1.0 - 0.48 * inside * amount);
		}
		// 高光弧：偏左上的一道短弧，贴在透镜内侧，不画整圈环。
		vec2 hl = delta - vec2(-0.36, -0.40) * radius;
		float spark = smoothstep(0.30 * radius, 0.0, length(hl));
		highlight += vec3(0.82, 0.93, 1.0) * spark * clip * 0.16;
	}
	lens_uv = clamp(best_uv, vec2(0.002), vec2(0.998));
	coverage = best;
	return highlight * amount;
}

void fragment() {
	vec2 base_uv = SCREEN_UV;
	vec3 out_color = texture(screen_texture, base_uv).rgb;

	if (strength > 0.001) {
		float t = TIME * time_scale;

		// 水体折射：两层不同频率的摆动，避免看出正弦规律。
		float w1 = sin(base_uv.y * 27.0 + t * 1.6) * cos(base_uv.x * 18.0 - t * 1.05);
		float w2 = sin((base_uv.x + base_uv.y) * 31.0 + t * 2.2);
		vec2 warp = vec2(w1, w2) * distortion_strength * strength;
		vec2 uv = base_uv + warp;

		// 光柱只在水面附近有意义（S7：depth_factor < 0.5 启用，向深处淡出）。
		float near_surface = (1.0 - clamp(depth_factor / 0.55, 0.0, 1.0)) * strength;
		float shafts = 0.0;
		if (near_surface > 0.001 && shaft_strength > 0.001) {
			shafts = light_shafts(base_uv, sun_screen_uv, near_surface, t);
		}

		vec3 color = shade_water(clamp(uv, vec2(0.001), vec2(0.999)), base_uv);

		// 焦散光斑：只在水下靠近水面时明显。
		// 这里是"屏幕空间"的附加光斑，频率必须高（原来 9×5 的 sin/cos 在 1080p
		// 上就是几条 5–15 m 宽的软亮带，正是 S7 抱怨的"发光河道"）。
		// 真正的焦散网格由 caustics.gdshader 在世界空间给出，这里只留一层
		// 高频、低强度的粼光。
		vec2 cp = base_uv * vec2(26.0, 15.0);
		float c = 0.0;
		for (int i = 0; i < 3; i++) {
			float fi = float(i) + 1.0;
			vec2 q = cp * (1.0 + fi * 0.37) + vec2(t * 0.19 * fi, t * 0.13);
			c += sin(q.x * 3.1 + sin(q.y * 2.3 + t * fi)) * cos(q.y * 2.7 + sin(q.x * 1.9 - t * fi));
		}
		c = smoothstep(0.55, 0.98, c / 3.0);
		float near_surface_caustic = 1.0 - clamp(depth_factor * 1.8, 0.0, 1.0);
		color += vec3(0.62, 0.90, 0.95) * c * caustic_strength * near_surface_caustic * strength;

		// Project sunbeams as a fan. The water scatters diffuse skylight even
		// when no bright surface is visible in the current screen sample.
		float up = 1.0 - smoothstep(0.03, 0.97, base_uv.y - view_elevation * 0.77);
		float source_x = mix(0.53, sun_screen_uv.x, 0.73);
		float theta = (base_uv.x - source_x) / (base_uv.y + 0.65 + 0.4 * abs(sun_screen_uv.y));
		float beam = sin(theta * 28.0 + t * 0.11) + 0.48 * sin(theta * 68.0 - t * 0.21)
			+ 0.31 * sin(theta * 183.0 + t * 0.35);
		float rays = smoothstep(-0.36, 1.68, beam) * near_surface;
		float sky = (1.0 - depth_factor * 0.82) * strength;
		// Soft, directional residual daylight in the otherwise uniform open water.
		float twilight = smoothstep(.36,.9,depth_factor)*strength;
		color += vec3(.0009,.0084,.015) * (up*up+.08) * twilight;
		float haze = sky * 0.03 + rays * 0.093 + shafts * 0.115;
		color += shaft_color * (up * haze * 1.28 + shafts * 0.064) * shaft_strength;
		out_color = color;
	}

	// 镜头水珠是独立于水下滤镜的一层：出水后水珠挂在"镜头"上，会扭曲整个画面
	// （包括水面以上的场景），所以这里直接对原始屏幕纹理做圆形放大透镜 + 偏心
	// 高光。少量大颗、位置随机（由 hash 固定），不是满屏规则圆环。
	if (droplets > 0.001) {
		vec2 lens_uv;
		float lens_coverage = 0.0;
		vec3 drop_highlight = droplet_lens(base_uv, droplets, lens_uv, lens_coverage);
		float lens_amount = clamp(lens_coverage, 0.0, 1.0) * droplets;
		vec3 lens_view = texture(screen_texture, lens_uv).rgb;
		// 水珠内部略暗、略偏冷（折射损失 + 边缘全反射），再加高光。
		lens_view *= mix(vec3(1.0), vec3(0.84, 0.90, 0.99), 0.6);
		out_color = mix(out_color, lens_view, lens_amount) + drop_highlight;
	}

	COLOR = vec4(out_color, 1.0);
}
