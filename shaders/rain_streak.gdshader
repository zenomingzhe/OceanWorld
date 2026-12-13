shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 fall_direction = vec3(0.0, -1.0, 0.0);
uniform float intensity = 0.0;
uniform float daylight = 1.0;
varying float opacity;

void vertex() {
	// Project the drop trajectory before widening it in the screen plane.
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float distance_m = length(center);
	float seed = fract(float(INSTANCE_ID) * 0.61803399);
	vec3 travel = mat3(VIEW_MATRIX) * fall_direction;
	vec2 side = normalize(vec2(-travel.y, travel.x) + vec2(0.0001));
	VERTEX = center + travel * VERTEX.y * mix(0.13, 0.34, seed)
		+ vec3(side * VERTEX.x * (0.009 + 0.0022 * distance_m), 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	opacity = smoothstep(0.95, 3.0, distance_m) * (1.0 - smoothstep(8.0, 16.0, distance_m));
	opacity *= smoothstep(seed * 0.77, seed * 0.77 + 0.23, intensity) * mix(0.23, 0.46, seed);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	ALPHA = opacity * (1.0 - smoothstep(0.04, 1.0, dot(d, d)));
	ALBEDO = mix(vec3(0.08, 0.11, 0.17), vec3(0.56, 0.69, 0.78), daylight);
}
