uniform sampler2D terrain_height_map : filter_linear, repeat_disable;
uniform vec4 terrain_world[12];
uniform vec4 terrain_uv[12];
uniform int terrain_count = 0;

uniform float seabed_fallback_height = -70.0;

float seabed_from_rect(vec2 xz, vec4 world_rect, vec4 uv_rect) {
	float height = -1.0e30;
	if (world_rect.z > 0.0 && world_rect.w > 0.0) {
		vec2 f = (xz - world_rect.xy) / world_rect.zw;
		if (f.x >= 0.0 && f.x <= 1.0 && f.y >= 0.0 && f.y <= 1.0) {
			height = texture(terrain_height_map, uv_rect.xy + f * uv_rect.zw).r;
		}
	}
	return height;
}

// The rendered shelf, physics grid and depth atlas share the same perimeter.
float seabed_height_at(vec2 xz) {
	for (int i = 0; i < terrain_count; i++) {
		float h = seabed_from_rect(xz, terrain_world[i], terrain_uv[i]);
		if (h > -1.0e29) {
			return h;
		}
	}
	return seabed_fallback_height;
}
