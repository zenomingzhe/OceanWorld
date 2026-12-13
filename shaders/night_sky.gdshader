shader_type spatial;
// 夜空星空：一个以相机为中心、半径 9 km 的内表面球（透明队列），只在夜间可见。
//
// 设计取舍（GAMEPLAY_QA QA-10/QA-19：夜空没有星星、天顶/海天线不随昼夜变化）：
//   * 不用自定义 Sky 着色器替换 ProceduralSkyMaterial（会牵动整条天空管线与云），
//     而是在 9 km 处放一个「只画星星」的球：海洋/地形/云都是更近的几何体，
//     深度测试天然把星空限制在地平线以上、云层之后。
//   * 透明队列按到相机距离排序，这个球在 9 km 处会被排序到最远，因此云和
//     海面都会盖在它上面（云 render_priority = 1 更高，仍在其后绘制）。
//   * 星星用 3D 方向上的等距柱状网格 + hash 生成，不依赖任何贴图；
//     整体亮度由 star_strength 控制（白天 = 0，整球 alpha = 0 完全不出像素）。
//
// QA 修复（"晚上天空是白的"）：`fog_disabled`。这个球在 9 km 处，而水面之上
// 的环境雾是**白天亮色**的 `fog_light_color`（#a9c9de）+ 夜间雾量再放大 35%。
// 没有 fog_disabled 时，整张夜空底色被雾几乎 100% 洗成亮蓝灰 —— 球把整个天空
// 盖住，于是"夜空发白、星星全没"。星空球描述的是无限远的天空，本来就不该受
// 近地雾影响；雾的昼夜颜色问题在 environment_controller 里另行修正（见报告）。
// 同时把 star radius 从 ~0.2 个格（≈1° 的糊团）缩到 ~0.03（≈2 px），
// 之前 bloom 会把每颗星吹成一团棉花。

render_mode unshaded, cull_front, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform float star_strength : hint_range(0.0, 1.0) = 0.0;
uniform float twinkle_time = 0.0;
// 天顶颜色（夜间深蓝）：球体同时提供一层「夜空底色」，避免到夜里天空发灰。
// 注意：source_color 会做 sRGB→线性 转换，所以这里填的是**肉眼看到的 sRGB**。
// 旧值 0.006/0.011/0.028 sRGB ≈ 0.0004 线性 → ACES 之后就是纯黑，和用户报告的
// "晚上天空是白的"相反，现在是"晚上天空是黑的"。目标：可读的深蓝夜空 +
// 地平线一圈更亮的月光散射，夜空比海面略亮。
uniform vec3 sky_zenith : source_color = vec3(0.30, 0.38, 0.55);
uniform vec3 sky_horizon : source_color = vec3(0.42, 0.48, 0.60);
uniform vec3 star_tint : source_color = vec3(0.82, 0.89, 1.00);
uniform float star_density : hint_range(0.80, 0.999) = 0.930;
uniform float star_brightness : hint_range(0.0, 8.0) = 2.2;
uniform float rotation = 0.0;

varying vec3 v_dir;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	// 局部空间方向：球心在原点，顶点方向就是视线方向。
	v_dir = normalize(VERTEX);
}

void fragment() {
	// 随时间绕 Y 轴缓慢旋转（约 1 天一圈由 CPU 换算），让星空真的在动。
	float ca = cos(rotation);
	float sa = sin(rotation);
	vec3 d = normalize(vec3(v_dir.x * ca - v_dir.z * sa, v_dir.y, v_dir.x * sa + v_dir.z * ca));

	// 等距柱状网格：经度 64 格、纬度 36 格（赤道附近接近正方形）。
	float lon = atan(d.z, d.x);                 // -PI..PI
	float lat = asin(clamp(d.y, -1.0, 1.0));    // -PI/2..PI/2
	vec2 grid = vec2(lon * 10.18592, lat * 11.4592);  // 64 / (2PI), 36 / PI
	vec2 cell = floor(grid);
	vec2 local = fract(grid) - 0.5;

	float h = hash21(cell);
	float star = 0.0;
	if (h > star_density) {
		// 星点在格子内的位置：轻微抖动，避免规则网格感。
		vec2 offset = vec2(hash21(cell + 17.3), hash21(cell + 41.9)) - 0.5;
		// 0.02..0.055 个格子 ≈ 1..3 px：真正的“星点”，而不是一团软斑。
		float radius = mix(0.020, 0.055, hash21(cell + 7.7));
		float distance = length(local - offset * 0.62);
		// 核心 + 一点点晕，避免走样成像素点。
		float core = smoothstep(radius, radius * 0.15, distance);
		float halo = smoothstep(radius * 2.6, radius, distance) * 0.22;
		float twinkle = 0.70 + 0.30 * sin(twinkle_time * 1.9 + h * 63.0);
		star = (core + halo) * twinkle;
		// 少数亮星更大更白（星等差异）。
		star *= mix(0.5, 1.9, smoothstep(0.975, 1.0, h));
	}

	// 夜空底色：天顶深、地平线略亮（贴近物理上的大气散射残留）。
	float up = clamp(d.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.62, up));
	// 地平线一圈很淡的月光散射余辉：让"海天相接"处有一条可读的亮带，
	// 而不是一条纯黑的硬边（数值是线性空间，很小）。
	sky += vec3(0.0035, 0.0055, 0.0105) * exp(-up * 6.5);
	// 星星在地平线附近被大气消光压暗。
	float horizon_extinction = smoothstep(-0.02, 0.26, d.y);
	vec3 color = sky + star_tint * star * star_brightness * horizon_extinction;

	ALBEDO = color;
	// 地平线以下（被海面/地形挡住的部分）快速淡出：星空球只负责"天"，不是"海"。
	// 上边缘要压到略低于地平线才淡出，否则海天线会露出一条被雾染亮的天空缝。
	ALPHA = clamp(star_strength * smoothstep(-0.035, 0.045, d.y), 0.0, 1.0);
}
