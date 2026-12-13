shader_type spatial;
// The substrate, rocks and coral share the same moving light field.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/sun_flecks.gdshaderinc"

uniform sampler2D sand_tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reef_tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reef_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D basalt_tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D basalt_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 sand_color : source_color = vec3(0.740, 0.660, 0.510);
uniform vec3 sand_dark : source_color = vec3(0.460, 0.400, 0.280);
uniform vec3 rock_color : source_color = vec3(0.330, 0.330, 0.320);
uniform vec3 algae_color : source_color = vec3(0.200, 0.320, 0.190);

uniform float macro_scale : hint_range(0.001, 0.2) = 0.030;
uniform float micro_scale : hint_range(0.05, 4.0) = 0.85;
uniform float algae_amount : hint_range(0.0, 1.0) = 0.30;
uniform float rock_amount : hint_range(0.0, 1.0) = 0.22;

uniform float caustic_strength : hint_range(0.0, 2.0) = 0.42;
uniform float caustic_scale : hint_range(0.05, 2.0) = 0.55;
uniform float caustic_speed : hint_range(0.0, 2.0) = 0.50;
uniform vec3 caustic_color : source_color = vec3(0.800, 0.960, 0.980);

uniform float water_level = 0.0;
uniform float depth_tint_strength : hint_range(0.0, 1.0) = 0.38;
// 粗糙度覆盖：<0 = 用默认的沙/岩混合，>=0 = 直接用该值（沉船 = 0.78）。
uniform float roughness_hint : hint_range(-1.0, 1.0) = -1.0;

uniform sampler2D cover_map : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec2 cover_origin;
uniform float tile_width = 360.0;
global uniform vec4 coastal_weather;
uniform bool is_island = false;
uniform int coast = 0;
uniform bool is_coral = false;
uniform bool is_vent = false;
uniform bool is_wreck = false;
uniform float prop_height = 1.0;
varying vec3 local_pos;
varying vec3 world_n;
uniform bool is_prop = false;
uniform vec3 prop_color : source_color = vec3(0.540, 0.330, 0.300);
uniform vec3 prop_color_alt : source_color = vec3(0.400, 0.430, 0.330);
// 道具的缝隙压暗强度（S8）：0 = 保持旧观感，1 = 最强结构感。
uniform float crevice_strength : hint_range(0.0, 1.0) = 0.45;

varying vec3 v_world;
varying float v_instance_variation;

float hash21(vec2 p) {
	// Dave Hoskins 的 hash（比旧的 fract(p*vec2(234.34,435.345)) 分布更均匀）：
	// 旧 hash 在整数格点上会退化出低频条纹，和 fbm 叠加后就是一层规则的"砖块"。
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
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

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += value_noise(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return value;
}

// 旋转矩阵：让各层噪声/焦散不沿世界轴对齐（网格感的第一来源就是轴对齐）。
vec2 rotate2(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Blend projections by orientation. World-space relief avoids a tangent seam
// on skinned cliff faces and runtime heightfields that have no UV tangents.
vec3 cliff_color(sampler2D tex, vec3 at, vec3 w) {
	return texture(tex, at.zy).rgb * w.x + texture(tex, at.xz).rgb * w.y + texture(tex, at.xy).rgb * w.z;
}

vec3 cliff_gradient(sampler2D tex, vec3 at, vec3 w) {
	vec2 dx = texture(tex, at.zy).rg * 2. - 1.;
	vec2 dy = texture(tex, at.xz).rg * 2. - 1.;
	vec2 dz = texture(tex, at.xy).rg * 2. - 1.;
	return vec3(0., -dx.y, dx.x) * w.x + vec3(dy.x, 0., -dy.y) * w.y + vec3(dz.x, -dz.y, 0.) * w.z;
}

void vertex() {
	local_pos = VERTEX;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_instance_variation = INSTANCE_CUSTOM.x;
}

void fragment() {
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(7.0, 28.0, dist);
	float depth = max(water_level - v_world.y, 0.0);
	vec2 p = v_world.xz;
	vec2 surface = is_prop ? p + v_world.y * vec2(0.54, 0.81) : p;
	float drift = value_noise(rotate2(p, 0.57) * 0.19);
	float fine = value_noise(surface * 5.6);
	float mottling = fbm(surface * micro_scale);
	vec3 base;
	vec3 bump = vec3(0.0);
	float occlusion;
	if (is_prop) {
		float h = clamp(local_pos.y / max(prop_height, 0.01), 0.0, 1.0);
		float seed = v_instance_variation;
		base = mix(prop_color, prop_color_alt, smoothstep(0.19, 0.77, seed));
		float texture_mask = mottling * 0.74 + fine * 0.26;
		if (is_vent) {
			// Mineral crusts follow the chimney, with pale deposits near the lip.
			vec3 w = pow(abs(world_n), vec3(4.));
			w /= max(dot(w,vec3(1.)),.001);
			vec3 stone_at = v_world * vec3(.91,.58,.91);
			vec3 ore = cliff_color(basalt_tile, stone_at, w);
			bump = cliff_gradient(basalt_relief,stone_at,w) * (.48 + .39 * near);
			float vein = abs(texture_mask+.32*ore.r-.54);
			float iron = smoothstep(.44,.73,texture_mask+.41*ore.r+.16*world_n.y);
			float crust = smoothstep(.58,.98,UV.x+fine*.29-.12);
			vec3 core = mix(vec3(.051,.071,.083),vec3(.43,.193,.051),iron);
			core *= .48+ore.g*2.58+.18*fine;
			base = mix(core,vec3(.58,.49,.32),crust*.8+.16*(1.-smoothstep(.0,.047,vein)));
		} else if (is_coral) {
			float tips = smoothstep(0.30, 0.98, UV.x);
			vec2 grain = surface * 2.7;
			float pores = texture(sand_tile, grain).g;
			float polyps = smoothstep(.33,.79,pores) * near;
			base *= .68 + 1.5 * pores;
			bump = vec3(texture(sand_relief, grain).rg - .5, fine - .5) * .39;
			base *= mix(vec3(.65,.60,.54),vec3(.98,.94,.88),seed);
			base *= (0.49 + 0.78 * h) * (0.73 + 0.55 * texture_mask);
			base = mix(base, vec3(.83,.62,.41), tips * .27 + polyps * .12);
		} else {
			float moss = smoothstep(0.45, 0.82, texture_mask + world_n.y * 0.17);
			float seam = sin(v_world.y * 16.0 + 3.2 * mottling + 1.5 * drift);
			if (is_wreck) {
				vec2 grain = vec2(local_pos.x * 8.0 + local_pos.y * 33.0, local_pos.z * 0.9);
				base *= 0.55 + 0.86 * value_noise(grain + mottling);
				base = mix(base, vec3(0.25, 0.066, 0.021), smoothstep(0.54, 0.88, mottling));
			} else {
				vec3 w = pow(abs(world_n), vec3(4.));
				w /= max(.001, dot(w,vec3(1.)));
				vec3 coords = v_world * .38 + vec3(seed * 3.1);
				vec3 stone = cliff_color(basalt_tile, coords, w);
				vec3 stain = cliff_color(reef_tile, coords * .74, w);
				float cover = smoothstep(.27,.68,texture_mask + .18*world_n.y) * (1. - smoothstep(28.,51.,depth));
				bump = mix(cliff_gradient(basalt_relief, coords, w), cliff_gradient(reef_relief, coords*.74, w), cover)*.77;
				base = mix(stone, stain, cover) * (.55 + base * 1.7) * (.89 + .18*texture_mask + seam*.085);
			}
			base = mix(base, algae_color * (0.5 + fine), moss * .23 * (1. - smoothstep(20.,39.,depth)));
		}
		occlusion = mix(1.0 - crevice_strength, 1.0, smoothstep(0.01, 0.54, h));
		bump.xz += vec2(fine - 0.5, texture_mask - 0.5) * 0.15;
	} else {
		float cover = texture(cover_map, (p - cover_origin) / tile_width + 0.5).r;
		float slope = 1.0 - clamp(world_n.y, 0.0, 1.0);
		float bank = fbm(rotate2(p, 1.2) * macro_scale);
		float rock = smoothstep(0.30, 0.61, slope * 2.9 + rock_amount * bank + cover * 0.41 + 0.19 * mottling);
		float algae = smoothstep(0.45, 0.84, mottling + bank * algae_amount + 0.25 * cover);
		// Current-aligned asymmetric ripples, warped over the longer dunes.
		float phase = dot(p, vec2(3.76, 8.11)) + 4.3 * drift + 1.1 * sin(1.4 * p.x + p.y);
		float ridge = sin(phase) + 0.30 * sin(phase * 2.0 + 0.8);
		float ripple = (1.0 - rock) * near * (0.4 + 0.6 * drift);
		float grit = value_noise(surface * 65.0) - 0.5;
		base = mix(sand_dark, sand_color, 0.18 + 0.66 * bank + 0.17 * drift);
		base *= 0.91 + 0.18 * mottling + ridge * ripple * 0.09 + grit * near * 0.24;
		base = mix(base, mix(rock_color, algae_color, algae) * (0.41 + mottling + 0.27 * fine), rock);
		// Use shared mineral colours on the deep flank, even across habitat boundaries.
		float shelf = smoothstep(16.0, 30.0, depth);
		vec3 weights = world_n * world_n;
		float mineral = value_noise(v_world.zy * 0.91) * weights.x
			+ value_noise(v_world.xy * 0.91) * weights.z + mottling * weights.y;
		float bedding = sin(v_world.y * 2.6 + 4.0 * drift + 0.45 * p.x + 0.17 * p.y);
		vec3 shale = mix(vec3(0.12, 0.14, 0.16), vec3(0.42, 0.38, 0.30), bank);
		shale *= 0.42 + 0.81 * mineral + fine * 0.26 + bedding * 0.11;
		// Thin silt over the abyssal plain. Keep ripple crests, grains and
		// scattered mineral inclusions legible at the scale of a small animal.
		float abyss = smoothstep(39.0, 62.0, depth);
		float deposit = smoothstep(0.46, 0.80, fine * 0.51 + mottling * 0.49);
		float flecks = smoothstep(0.27, 0.46, grit) * deposit;
		float silt = 0.66 + 0.42 * mineral + 0.17 * ridge + 0.34 * grit;
		shale *= mix(1.0, silt, abyss * near);
		shale += vec3(0.42, 0.35, 0.28) * flecks * near * abyss;
		base = mix(base, shale, shelf);
		bump.xz = vec2(0.09, 0.19) * ripple * (cos(phase) + 0.46 * cos(phase * 2.0 + 0.8));
		bump.xz += vec2(fine - 0.5, grit) * (0.045 + 0.32 * rock) * near;
		vec2 sand_uv = rotate2(p,.63)*.56;
		vec2 bed_uv = (p + world_n.xz*.07) * .17;
		vec3 grains = texture(sand_tile, sand_uv).rgb;
		vec3 bottom = texture(gravel_tile, bed_uv).rgb;
		float gravel = smoothstep(.37,.83,cover*.61 + rock*.41 + .33*mottling + .17*bank);
		gravel = max(gravel, smoothstep(.47,.82,slope*2. + .45*drift));
		vec3 sediment = base * (.46 + 2.0 * grains);
		sediment *= .75 + .29 * drift + .11*ridge*ripple;
		vec3 outcrop = bottom * mix(vec3(1.02,.95,.86), vec3(.67,.80,.61),algae);
		outcrop += .134*sediment;
		base = mix(sediment, outcrop, gravel);
		vec2 sand_n = texture(sand_relief,sand_uv).rg*2.-1.;
		vec2 stone_n = texture(gravel_relief,bed_uv).rg*2.-1.;
		bump.xz += mix(rotate2(sand_n*vec2(1.,-1.),-.63)*.46,stone_n*vec2(1.,-1.)*.87,gravel);
		occlusion = 1.0 - cover * (.36 - 0.21 * fine);
	}
	// The macro lens can resolve the sand grains between an animal's feet.
	float macro_focus = 1. - smoothstep(.00028,.00195, length(fwidth(surface)));
	if (macro_focus > .001) {
		vec2 close_uv = surface*8.2;
		vec3 flake = textureLod(sand_tile, close_uv, 1.).rgb;
		vec2 dust = textureLod(sand_relief, close_uv, 1.).xy-.5;
		base *= mix(vec3(1.), .47 + flake*1.95, macro_focus);
		base += flake*macro_focus*(is_prop ? .035 : .107);
		bump.xz += dust*.71*macro_focus;
	}
	float sunlight = sun_flecks(v_world, TIME * caustic_speed * 2., dist);
	float flux = sunlight * caustic_strength * caustic_scale * 3.3 * max(.15, world_n.y);
	vec3 absorption = exp(-min(depth,45.) * vec3(.057,.029,.013) * depth_tint_strength * 2.2);
	ALBEDO = base * absorption * occlusion * (.79 + flux * caustic_color);
	float wet = 0.;
	if (is_island && v_world.y > -0.6) {
		vec2 island = p - cover_origin;
		float trail = 1.0 - smoothstep(1.15, 2.4, abs(island.x + sin(island.y * 0.36)) + drift * 0.63);
		trail *= coast == 0 ? smoothstep(-26.0, -20.0, island.y) : 0.;
		float grass = smoothstep(1.18, 2.64, v_world.y + drift*.85 + fine*.42 - .22) * (1.0 - trail);
		wet = 1. - smoothstep(.02,.84,v_world.y+drift*.25);
		vec3 sand = mix(vec3(0.34, 0.18, 0.075), vec3(0.66, 0.46, 0.24), smoothstep(0.1, 0.75, v_world.y));
		// Damp sediment in the sheltered pocket on each side of the landing.
		float mud = smoothstep(3.0, 7.0, abs(island.x)) * (1.0 - smoothstep(15.0, 26.0, abs(island.x)));
		mud *= smoothstep(28.0, 45.0, island.y) * (1.0 - smoothstep(0.1, 0.78, v_world.y));
		sand = mix(sand, vec3(0.17, 0.115, 0.055), mud * (0.4 + 0.45 * drift));
		vec2 uv = rotate2(p, .43)*.39;
		vec3 turf = texture(grass_tile, uv).rgb * mix(vec3(.22,.41,.24),vec3(.83,.84,.65),drift);
		turf = mix(turf, texture(gravel_tile, p*.18).rgb, .34 * smoothstep(.53,.86,mottling));
		sand *= (.48 + 1.91 * texture(sand_tile, p*.47).rgb) * (1.-wet*.52);
		vec3 land = mix(sand, turf, grass) * (.57 + fine*.18 + mottling*.37);
		vec2 normal_xy = mix(texture(sand_relief, p*.47).rg,texture(grass_relief, uv).rg,grass);
		bump.xz = (normal_xy * 2.-1.) * vec2(.61,-.61);
		if (coast == 1) {
			// Project texture and relief along the same axes on the inner walls.
			vec3 w = pow(abs(world_n), vec3(4.));
			w /= max(.001, dot(w, vec3(1.)));
			vec3 stone_uv = v_world * vec3(.17, .24, .17);
			vec3 stone = cliff_color(basalt_tile, stone_uv, w);
			vec3 relief = cliff_gradient(basalt_relief, stone_uv, w);
			float steep = 1. - smoothstep(.36, .85, world_n.y);
			float exposed = max(steep, smoothstep(.7, 4.3, v_world.y + drift));
			// Layers of dark lava and oxidised scoria. Vary thickness along
			// the rim, taper the small ledges out at subpixel distances.
			float bed = v_world.y + dot(island, vec2(.086, -.051)) + .52*drift + .23*mottling;
			float strata = sin(1.78*bed + 1.31*sin(bed*.73 + drift));
			float seam = smoothstep(.62, .99, strata) * (1. - smoothstep(.13, .55, fwidth(bed)));
			float iron = smoothstep(.38, .85, drift*.63 + mottling*.3 + .31*seam);
			vec3 cinder = mix(vec3(.36,.42,.49), vec3(.99,.47,.25), iron);
			vec3 basalt = dot(stone, vec3(.33,.53,.14)) * cinder;
			basalt *= (.88 + .32*mottling + .14*strata - .37*seam) * (1. - .38*wet);
			float moss = smoothstep(.65, .92, world_n.y) * smoothstep(.47,.86,drift) * grass;
			land = mix(mix(sand*vec3(.15,.22,.32), basalt, exposed), turf*.78, moss);
			relief.y += (.17*seam - .09*strata) * steep;
			bump = mix(bump, relief*.83, exposed*(1. - moss));
		} else if (coast == 2) {
			land = mix(vec3(.104,.071,.042)*(.61+mottling), turf*.87, smoothstep(.37,1.67,v_world.y+drift*.37));
		} else if (coast == 3) {
			land = mix(sand*vec3(1.,1.07,1.28), turf, grass*smoothstep(.29,.67,drift));
		}
		float wet_patch = coastal_weather.z * smoothstep(.16,.83,world_n.y + .41*drift);
		wet = max(wet, wet_patch);
		land *= 1. - .29*wet_patch;
		ALBEDO = mix(ALBEDO, land, smoothstep(-0.6, 0.12, v_world.y));
	}
	// Short-range fill from the diver's observation light fades out into blue.
	float pool = smoothstep(36.0, 58.0, depth) * (1.0 - smoothstep(1.3, 17.0, dist));
	float facing = max(0.0, dot(NORMAL, VIEW));
	EMISSION = base * vec3(0.136, 0.307, 0.391) * pool * occlusion * (0.23 + 0.77 * facing);
	if (is_vent) {
		EMISSION += base * (0.046 + UV.x * 0.16);
	}
	ROUGHNESS = roughness_hint >= 0.0 ? roughness_hint : (is_coral ? 0.59 : 0.86);
	ROUGHNESS = mix(ROUGHNESS, .36, wet);
	SPECULAR = .21 + .11 * wet;
	bump -= world_n * dot(bump,world_n);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * bump);
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.27;
}
