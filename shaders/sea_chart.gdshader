shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/seabed.gdshaderinc"

uniform vec2 centre;
uniform float radius;
uniform float limit;
uniform vec2 cold_boundary;

void fragment() {
	vec2 disc = UV * 2.0 - 1.0;
	float r = length(disc);
	if (r > 1.0) {
		discard;
	}
	vec2 world = centre + radius * disc;
	float h = seabed_height_at(world);
	vec3 sea = mix(vec3(0.035, 0.14, 0.24), vec3(0.045, 0.39, 0.50), smoothstep(-70.0, -20.0, h));
	float cold = smoothstep(-50.0, 50.0, world.y - cold_boundary.y) * smoothstep(-50.0, 50.0, cold_boundary.x - world.x);
	sea = mix(sea, vec3(0.19, 0.38, 0.56), cold);
	sea = mix(sea, vec3(0.16, 0.72, 0.70), smoothstep(-22.0, -2.0, h));
	float contour = abs(fract(h / 10.0 + 0.5) - 0.5);
	sea += 0.064 * (1.0 - smoothstep(0.015, 0.09, contour)) * smoothstep(-69.0, -60.0, h);
	vec3 land = mix(vec3(1.0, 0.87, 0.58), vec3(0.38, 0.68, 0.29), smoothstep(0.9, 5.0, h));
	vec3 tint = mix(sea, land, smoothstep(-0.7, 0.0, h));
	vec2 grid = abs(fract(world / (radius * 0.5) + 0.5) - 0.5);
	tint += 0.055 * (1.0 - smoothstep(0.0, 0.022, min(grid.x, grid.y)));
	if (length(world) > limit) {
		tint = vec3(0.025, 0.075, 0.12);
	}
	COLOR = vec4(tint * (1.0 - 0.28 * smoothstep(0.77, 1.0, r)), 0.96);
}
