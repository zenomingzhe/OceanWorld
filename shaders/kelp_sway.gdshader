shader_type spatial;
// 海藻 / 海草摆动：以节点原点为根部，摆动幅度随高度非线性增长（根部不动）。
//
// 同一材质可被 MultiMesh 复用；每个实例的相位通过 INSTANCE_CUSTOM.x 传入，
// 因此一片海藻不会整齐划一地摆动。

render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/sun_flecks.gdshaderinc"
uniform bool leaf_veins = true;
uniform float sway_time = 0.0;
uniform float sway_strength : hint_range(0.0, 2.0) = 0.55;
uniform float sway_frequency : hint_range(0.05, 4.0) = 0.55;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.26;
uniform vec2 wind_direction = vec2(1.0, 0.35);
uniform float plant_height : hint_range(0.2, 40.0) = 18.0;
uniform float twist = 0.35;

uniform vec3 base_color : source_color = vec3(0.055, 0.180, 0.075);
uniform vec3 tip_color : source_color = vec3(0.240, 0.430, 0.130);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.72;

varying float v_height_ratio;
varying float v_phase;
varying float v_variation;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	v_phase = phase;
	// 逐实例明度差异：一片海藻林不能是同一个绿色（GAMEPLAY_QA QA-22）。
	v_variation = INSTANCE_CUSTOM.y;
	float h = clamp(VERTEX.y / max(plant_height, 0.001), 0.0, 1.0);
	v_height_ratio = h;

	// 根部锁定，越靠近顶端摆动越大（1.7 次幂让中段仍然稳）。
	float bend = pow(h, 1.7);
	// Correct for each instance's random yaw so the current has a common world direction.
	vec3 current = vec3(wind_direction.x, 0.0, wind_direction.y);
	vec2 wind = vec2(dot(normalize(MODEL_MATRIX[0].xyz), current),
		dot(normalize(MODEL_MATRIX[2].xyz), current));

	float wave_a = sin(sway_time * sway_frequency * 6.2831853 + phase + h * 3.1);
	float wave_b = sin(sway_time * sway_frequency * 4.1 + phase * 1.7 + h * 5.3) * 0.35;
	float amount = (wave_a + wave_b) * sway_strength * bend * (0.8 + 0.75 * wind_strength);

	if (leaf_veins) {
		float flutter = sin(12.0 * UV2.y + phase + sway_time * 2.1);
		VERTEX.y += flutter * UV.x * (1.0 - UV2.y) * min(plant_height * 0.015, 0.09);
	}
	VERTEX.x += wind.x * amount;
	VERTEX.z += wind.y * amount;
	// 轻微扭转，避免叶片始终朝向同一平面。
	VERTEX.x += sin(h * 6.0 + phase) * twist * bend * 0.25 * sway_strength;

	NORMAL = normalize(NORMAL - vec3(wind.x, 0.0, wind.y) * amount * 0.35);
}

void fragment() {
	vec3 color = mix(base_color, tip_color, smoothstep(0.15, 1.0, v_height_ratio));
	// 顶部透光更亮，模拟水下透射。
	if (leaf_veins) {
		float rib = abs(UV2.x - 0.5);
		float spine = 1.0 - smoothstep(0.015, 0.064, rib);
		float veins = sin(118.0 * UV2.y + rib * 9.0);
		float fringe = smoothstep(0.33, 0.5, rib);
		color *= 0.82 + 0.31 * (1.0 - UV2.y) + UV.x * (0.40 * spine + 0.27 * fringe + 0.064 * veins);
		color *= mix(vec3(0.68, 0.87, 1.2), vec3(1.14, 1.1, 0.80), v_variation);
	} else {
		color *= 0.65 + 0.75 * v_variation;
	}
	color *= 0.47 + 0.59 * smoothstep(0.0, 0.28, v_height_ratio);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
	float light = sun_flecks(world,TIME,length(VERTEX));
	float bleach = smoothstep(.7,1.,v_height_ratio)*v_variation;
	float fleck = sin(UV2.y*86. + .48*sin(UV2.x*34.)) * sin(UV2.x*71.+v_phase);
	if (leaf_veins) {
		color *= .84 + .11*fleck + .086*sin(v_height_ratio*63.);
		color = mix(color,vec3(.27,.217,.067),bleach*.37);
	}
	ALBEDO = color * (1.+.63*light) * vec3(.91,1.,.96);
	ROUGHNESS = roughness_value;
	SPECULAR = 0.25;
	METALLIC = 0.0;
	BACKLIGHT = color * .33;
	// 双面叶片：背面略微提亮以免出现死黑。
	AO = mix(0.55, 1.0, v_height_ratio);
	AO_LIGHT_AFFECT = 0.4;
}
