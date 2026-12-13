shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, shadows_disabled;

#include "res://shaders/sun_flecks.gdshaderinc"
uniform bool comb_rows = false;
uniform float nettle_rays = 0.0;
uniform bool moon_bell = false;
uniform bool dense_bell = false;

// Bell geometry is authored per species. The shared motion include also calls this for fish.
void shape_variant(inout vec3 pos, inout vec3 normal, int part) {}

#include "res://shaders/creature_motion.gdshaderinc"

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.1);
	float a = atan(v_obj.z, v_obj.x);
	float ribs = smoothstep(0.92, 1.0, cos(a * (comb_rows ? 8.0 : 16.0)));
	float radial = length(v_obj.xz);
	float canals = ribs * smoothstep(0.04, 0.21, radial);
	float organs = 0.0;
	if (moon_bell) {
		vec2 organ = abs(v_obj.xz) - vec2(0.084);
		float opening = smoothstep(-.064,-.043,organ.x + organ.y);
		organs = opening * .5 * (1.0 - smoothstep(.006,.026,abs(length(organ)-.057)));
	}
	float bell = region == 0 ? 1.0 : 0.0;
	float glow = clamp((organs + canals * 0.75) * bell + rim * 0.70, 0.0, 1.0);
	vec3 tint = mix(secondary_color * vec3(0.52, 0.68, 0.92), base_color, 0.40 + 0.56 * glow);
	vec3 glint = comb_rows ? 0.54 + 0.4 * cos(v_obj.y * 62.0 + vec3(0, 2, 4) + motion_time() * 2.0) : accent_color;
	if (comb_rows) {
		float wave = .5 + .5 * sin(115.0*v_obj.y - motion_time()*7.8);
		glint *= (.20+1.72*ribs) * (.62+.38*wave);
	} else {
		glint = mix(glint, base_color, .64);
	}
	if (dense_bell) { tint = mix(tint,base_color,.56); }
	bool nettle = nettle_rays > 0.;
	if (moon_bell && region == 11) {
		tint = mix(tint,accent_color,.66);
		glint = accent_color;
		glow = .53 + rim*.2;
	}
	if (nettle) {
		float spoke_phase = nettle_rays*a + .34*sin(37.*radial);
		float spokes = smoothstep(.4,.8,cos(spoke_phase))*smoothstep(.016,.08,radial);
		tint = mix(secondary_color,base_color,bell*spokes*.83+.17);
		if (region == 7) { tint = mix(base_color, accent_color, .36); }
		glint = mix(secondary_color,accent_color,spokes);
	}
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX,1.)).xyz;
	float threads = pow(.5+.5*cos(32.*a + .47*sin(radial*39.)), 6.);
	float arc = .5 + .5*sin(112.*radial + .58*sin(16.*a));
	tint *= .92 + .16 * arc*threads;
	ALBEDO = tint * (.42+.27*visibility) * (1.+.31*sun_flecks(world, TIME, length(VERTEX)));
	EMISSION = glint * (0.05 + glow * 0.28);
	if (region == 12) {
		ALBEDO = vec3(0.56, 0.008, 0.025);
		EMISSION = vec3(0.23, 0.003, 0.005);
	}
	EMISSION += vec3(.05,.11,.125) * bell * (threads*arc*.48 + rim*rim);
	SPECULAR = 0.48;
	ROUGHNESS = 0.25;
	ALPHA = clamp((dense_bell ? .76 : (nettle ? .49 : .20)) + glow * .46 + (1.0 - bell) * .34, .12, .96);
}
