// OceanWorld — billboard 积云片
//
// 为什么需要它：体积射线步进（volumetric_cloud_raymarch）依赖一张 CPU 烘焙的
// 低分辨率密度纹理，形状必然偏"软"，而且每像素几十步进受性能约束，从下往上看
// 容易出现径向拉伸的"薄饼感"。真实的积云是**边缘清晰的一团团**，这种轮廓用
// 多张朝相机的云片叠加反而最省也最像。
//
// 本着色器与体积云同时存在（混合方案）：
//   * billboard 负责"看得见的云朵轮廓"（近、中距离）
//   * 体积层负责"大气感 / 过cast / 云层厚度"
//
// 技术要点：
//   * 手工朝向相机：在 vertex 里用 INV_VIEW_MATRIX 的右/上向量重建四边形，
//     Godot 4 没有 billboard 渲染模式（那是 Godot 3 的东西）。
//   * 每个实例的形状由 INSTANCE_CUSTOM.x 作为种子，所以 225 片云没有两片一样。
//   * 轮廓用两层 fbm 打碎，而不是一个纯高斯圆——纯圆一眼就是塑料。
//   * unshaded：ALBEDO 直接就是最终颜色（云不吃场景灯，明暗由本着色器自己算）。

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;

// 由 cloud_manager 按昼夜/天气写入，shader 内不出现世界观色调。
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 shade_color : source_color = vec3(0.52, 0.58, 0.70);
uniform vec3 sky_color : source_color = vec3(0.55, 0.70, 0.88);
uniform vec3 sun_direction = vec3(0.4, 0.7, 0.3);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float puffiness : hint_range(0.0, 1.0) = 0.55;
uniform float brightness : hint_range(0.0, 2.0) = 1.0;
uniform float time_seconds = 0.0;
uniform float wind_phase = 0.0;

varying vec2 v_uv;
varying vec4 v_custom;
varying float v_height;

// --- 噪声 -----------------------------------------------------------------
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 三倍频足够：云片本身只有几百像素，再多倍频只是在噪声上浪费填充率。
float fbm2(vec2 p) {
	return value_noise(p) * 0.66 + value_noise(p * 2.07) * 0.34;
}


float fbm3(vec2 p) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 3; i++) {
		sum += value_noise(p) * amplitude;
		p *= 2.07;
		amplitude *= 0.5;
	}
	return sum;
}

void vertex() {
	vec4 custom = INSTANCE_CUSTOM;
	// 实例原点（MultiMesh 的实例矩阵已经包含在 MODEL_MATRIX 里）
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// 相机在世界空间的右 / 上向量
	vec3 camera_right = INV_VIEW_MATRIX[0].xyz;
	vec3 camera_up = INV_VIEW_MATRIX[1].xyz;
	float scale = length(MODEL_MATRIX[0].xyz);
	// 云片允许轻微滚转，避免所有云都是水平的"贴纸"
	float roll = (custom.z - 0.5) * 0.21;
	float cos_roll = cos(roll);
	float sin_roll = sin(roll);
	vec3 axis_right = camera_right * cos_roll + camera_up * sin_roll;
	vec3 axis_up = camera_up * cos_roll - camera_right * sin_roll;
	vec3 world = origin + axis_right * (VERTEX.x * scale * mix(1.12, 1.74, custom.x)) + axis_up * (VERTEX.y * scale * 0.78);
	v_uv = UV;
	v_custom = custom;
	v_height = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 uv = v_uv;
	float seed = v_custom.x;
	vec2 centered = uv - vec2(0.5);
	vec2 drift = vec2(wind_phase * 0.02, 0.0);
	// 用噪声**扭曲径向距离**：这样轮廓是花椰菜，而不是一个圆。
	// 之前的实现只把噪声叠在圆形遮罩上，条件不足时仍然读成一个白蛋。
	vec2 warp = vec2(
		fbm3(uv * 3.6 + seed * 23.0 + drift),
		fbm3(uv * 3.6 + seed * 71.0 - drift)) - vec2(0.5);
	// 云片是横向扁的（积云比高度宽），所以 y 轴压扁。
	float radial = length((centered + warp * 0.17) * vec2(1.0, 1.22));
	// 廉价早期剔除：云片四角必然透明，先把它们丢掉，省掉下面的 fbm。
	// 填充率是这个着色器的主要成本（169+ 片大面积透明片）。
	if (radial > 0.62) {
		discard;
	}
	float mask = 1.0 - smoothstep(0.16, 0.50, radial);

	float low = fbm3(uv * 3.2 + seed * 41.0 + drift);
	float high = fbm2(uv * 10.0 + seed * 97.0 - drift * 1.6);
	// 噪声权重必须**大于**遮罩权重，否则遮罩的形状会盖过“蓬松感”。
	float body = mask * (0.42 + puffiness * 0.46) + low * 0.72 + high * 0.34 - 0.62;

	// Always taper the noise before the edge of the billboard.
	float edge = 1.0 - smoothstep(0.34, 0.5, max(abs(centered.x), abs(centered.y)));
	float alpha = smoothstep(0.0, 0.24, body) * edge * opacity * v_custom.y;
	if (alpha < 0.012) {
		discard;
	}

	// ---- 明暗：云顶受光 / 云底发灰 / 厚处自阴影 ------------------------
	// 纯白剪影是「贴纸感」的最大来源。真实积云的白只出现在受光面，底面与背光面
	// 是偏蓝的灰。这里叠三层：垂直梯度、厚度自阴影、朝太阳方向的散射。
	float vertical = clamp(v_height * v_height * 1.15 + 0.04, 0.0, 1.0);
	// 云体越厚 -> 底部越照不亮（廉价自阴影，不做真的体积积分）。
	float thickness = clamp(body * 1.7, 0.0, 1.0);
	float self_shadow = 1.0 - thickness * (1.0 - v_height) * 0.55;
	vec3 pseudo_normal = normalize(vec3(centered.x * 1.6, 0.45 + v_height * 1.0, centered.y * 1.6));
	vec3 dir = normalize(sun_direction);
	float sun_amount = clamp(dot(pseudo_normal, dir) * 0.5 + 0.52, 0.0, 1.0);
	// 薄处透光 -> 银边（云缘最亮，是积云最强的读图线索）。
	float thin = clamp(1.0 - body * 2.0, 0.0, 1.0);
	float silver = thin * thin * sun_amount;
	// 受光面暖白；背光/云底冷灰蓝（阴影偏蓝是大气散射的常识）。
	vec3 lit_color = sun_color * (0.55 + 0.75 * sun_amount);
	vec3 shadow_color = shade_color * 0.92;
	vec3 color = mix(shadow_color, lit_color, clamp(vertical * sun_amount * 1.25, 0.0, 1.0));
	color *= self_shadow;
	color += sun_color * silver * 0.30;
	// 远处云要溶进天空色，避免出现「贴在天上的白块」。
	color = mix(color, sky_color, 0.26);
	ALBEDO = color * brightness;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
