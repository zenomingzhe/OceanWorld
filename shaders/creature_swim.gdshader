shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/sun_flecks.gdshaderinc"

uniform float body_ratio = 1.0;
uniform float fin_scale = 1.0;
uniform bool rounded_tail = false;
uniform bool swimmer = false;
uniform bool modeled_mouth = false;
uniform bool light_tip = false;
uniform int gill_count = 0;
uniform int pattern = 0;
uniform float stripe_count = 1.0;
uniform bool scales = false;
uniform bool nudibranch = false;
uniform bool fin_rays = false;
uniform bool photophores = false;

void shape_variant(inout vec3 pos, inout vec3 normal, int part) {
	float build = inversesqrt(clamp(body_ratio, 0.7, 1.5));
	pos.xy *= build;
	normal = normalize(vec3(normal.xy / build, normal.z));
	if (part >= 1 && part <= 6) {
		// Blend out the change at the fin root to maintain its attachment.
		float extent = part == 1 ? pos.z - 0.25 : length(pos.xy) - 0.085;
		pos.xy *= mix(1.0, fin_scale, 0.73 * smoothstep(0.0, 0.17, extent));
		if (rounded_tail && part == 1) {
			pos.z -= 0.045 * smoothstep(0.38, 0.49, pos.z) * smoothstep(0.02, 0.13, abs(pos.y));
		}
	}
}

#include "res://shaders/creature_motion.gdshaderinc"

vec3 rgb2hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}


// A staggered field of spots. The derivative keeps small markings stable at distance.
float spot(vec2 pos, float radius) {
	pos.x += floor(pos.y) * 0.5;
	float d = length(fract(pos) - 0.5);
	float aa = clamp(0.6 * fwidth(d), 0.012, 0.45);
	return 1.0 - smoothstep(radius - aa, radius + aa, d);
}

// Reuse model-space coordinates on shells and skin-space coordinates on fish.
vec3 atlas_color(vec3 col, float u, float h, bool fin) {
	int kind = pattern - 100;
	vec2 q = swimmer ? vec2(u, h * .29) : vec2(v_obj.z + .5, v_obj.x + .38 * v_obj.y);
	vec2 tile = q * vec2(10., 8.);
	vec2 warp = .115 * sin(tile.yx * 2.7) + .08 * sin(tile * 4.6);
	float m = 0.;
	vec3 ink = secondary_color;
	if (kind == 1 || kind == 2) {
		float phase = kind == 1 ? q.x + .11*q.y*q.y : q.y*1.6 + .5 + .056*sin(4.*q.x);
		float band = phase*stripe_count;
		float aa = clamp(fwidth(band),.014,.24);
		m = 1. - smoothstep(.16-aa,.16+aa,abs(fract(band)-.5));
	} else if (kind == 3 || kind == 4) {
		m = spot(tile+warp,.212);
		if (kind == 4) m -= spot(tile+warp,.126);
	} else if (kind == 5 || kind == 6 || kind == 7) {
		float r = spot(tile * .53 + warp, kind == 6 ? .29 : .437);
		m = kind == 7 ? 1.-r : r;
	} else if (kind == 8 || kind == 19) {
		m = smoothstep(.5,.8, sin(q.y*93. + (kind == 8 ? 3. : .35)*sin(q.x*33. + q.y*8.)));
	} else if (kind == 9 || kind == 10) {
		m = 1.-smoothstep(-.13,.01,q.y+.025*sin(13.*q.x));
	} else if (kind == 11 || kind == 14 || kind == 15) {
		float mid = kind == 11 ? .156 : (kind == 14 ? .31 : .215);
		m = 1.-smoothstep(.048,.065,abs(u-mid+.13*q.y));
		if (kind!=11) m *= 1.-smoothstep(.08,.18,abs(q.y));
	} else if (kind == 12 || kind == 13 || kind == 23) {
		vec2 d = q - vec2(kind==13 ? .887 : .73,.083);
		if (kind==23) d.x = mod(d.x+.132,.264)-.132;
		m = 1.-smoothstep(.058,.076,length(d));
	} else if (kind == 16 || kind == 17) {
		if (fin) m = smoothstep(.07,.19,abs(v_obj.y)+abs(v_obj.x));
		else if (!swimmer) m = smoothstep(.06,.23,v_obj.y);
	} else if (kind == 18 || kind == 20 || kind == 21 || kind == 24) {
		float a = kind==20 ? q.y : abs(q.y);
		m = smoothstep(.16,.28,cos((q.x + .72*a)* (kind == 18 ? 7. : 19.)));
	} else if (kind == 22) {
		m = smoothstep(.0,.18,q.y + .09*cos(q.x*34.));
	} else if (kind == 25) {
		m = smoothstep(.19,1.,q.x)*.66;
	} else if (kind == 27 && region == 11) {
		return accent_color;
	}
	if (fin && kind != 17 && kind != 16) {
		if (gill_count == 5 || (swimmer && !fin_rays)) return mix(base_color,secondary_color,.12);
		return mix(col,accent_color,.45);
	}
	return mix(col,ink,clamp(m,0.,1.)*.94);
}

vec3 pigmentation(vec3 col, float u, float h, bool fin) {
	vec3 p = v_obj;
	float t = v_along;
	vec3 dark = vec3(0.006, 0.012, 0.019);
	vec2 flank = vec2(u, h);
	float radius = length(p.xz);
	float angle = atan(p.z, p.x + 0.00001);
	if (pattern == 60) {
		if (region == 11) { return secondary_color; }
		return mix(base_color,vec3(.76,.53,.62),.25+.16*cos(71.*p.y));
	}
	if (pattern == 61) { // Blue coconut crab, with rust at the joints and pale carapace granules.
		vec2 plate = (p.xz + vec2(.57,-.24)*p.y) * 37.;
		plate += .26*sin(plate.yx*1.93 + cos(2.1*plate.xy));
		float grain = spot(plate, .16);
		float joint = smoothstep(.36,.5,abs(v_uv.x-.5)) * smoothstep(.106,.235,abs(p.x));
		float flank_color = .5+.5*sin(p.z*27.+2.*sin(41.*p.x)+2.*cos(12.*p.y));
		vec3 shell = mix(base_color,vec3(.09,.082,.128),.23+.32*flank_color);
		shell = mix(shell,secondary_color,.36*joint+.13*grain);
		if (region == 7) { shell = mix(shell,accent_color,.36); }
		return shell;
	}
	if (pattern >= 100) return atlas_color(col, u, h, fin);
	if (pattern == 1) { // Ocellaris
		float bands = min(abs(u - 0.236 + h * 0.037), abs(u - 0.52 + 0.07 * exp(-h * h * 8.0)));
		bands = min(bands, abs(u - 0.87) + 0.021);
		col = mix(base_color, dark, 1.0 - smoothstep(0.069, 0.080, bands));
		col = mix(col, secondary_color, 1.0 - smoothstep(0.046, 0.054, bands));
		if (fin) {
			float trim = smoothstep(.941,.955,v_uv.y)*(1.-smoothstep(.983,.994,v_uv.y));
			col = mix(base_color, dark, trim);
		}
	} else if (pattern == 2) { // Surgeonfish palette and yellow caudal wedge
		float hook = abs(h - 0.54 + 0.45 * u);
		float field = smoothstep(0.16, 0.22, u) * (1.0 - smoothstep(0.26, 0.31, hook));
		field = max(field, smoothstep(0.48, 0.58, u) * smoothstep(-0.58, -0.48, h));
		field *= smoothstep(0.86, 1.04, length((flank - vec2(0.51, 0.06)) * vec2(5.4, 3.1)));
		col = mix(base_color, accent_color, field);
		if (fin) {
			float tip = region == 1 ? 1. : ((region == 3 || region == 4) ? smoothstep(.907,.955,v_uv.y) : 0.);
			col = mix(mix(base_color, dark, .39), secondary_color, tip);
		}
		else { col = mix(col, secondary_color, smoothstep(0.74, 0.78, u - 0.31 * abs(h))); }
	} else if (pattern == 3) {
		float lines = sin(h * 27.0 + 5.0 * u * u);
		col = mix(base_color, secondary_color, smoothstep(-0.10, 0.27, lines));
		if (u < 0.28) { col = mix(secondary_color, dark, smoothstep(0.31, 0.55, sin(u * 24.0 - h))); }
		if (region == 1) { col = secondary_color; }
	} else if (pattern == 4) {
		float bar = cos(u * 23.0 + h * 0.58 + 2.4);
		col = mix(secondary_color, base_color, smoothstep(0.06, 0.28, bar));
	} else if (pattern == 5) {
		float stripe = sin((swimmer ? u : t) * 54.0 + p.y * 8.0 + 0.48 * sin(t * 78.0));
		col = mix(base_color, secondary_color, smoothstep(0.26, 0.54, stripe));
		if (motion_style == 1) {
			col = mix(col, secondary_color, 1.0-smoothstep(.04,.065,u));
			col = mix(col, accent_color, (1.0-smoothstep(.037,.054,u))*(1.0-smoothstep(-.24,.07,h)));
		}
	} else if (pattern == 6) {
		vec2 q = p.zy * vec2(16.0, 18.0) + p.x * vec2(4.3, 10.6);
		q += sin(3.8*q.yx + q) * 0.21 + sin(q * 1.7) * 0.24;
		float mottling = 0.5 + 0.5*sin(1.3*q.x + 1.7*sin(1.82*q.y));
		col = mix(col, accent_color, (0.08 + 0.75*spot(q, 0.17 + 0.11*mottling))*smoothstep(-.91,.05,h));
		col = mix(col, secondary_color, 0.17 * spot(q*1.6, 0.12));
	} else if (pattern == 7) {
		// Wrap the spot rows over the back rather than flattening the dots
		// against the dorsal seam. Fins use their own physical dimensions.
		float arc = min(v_uv.y, .70 - v_uv.y);
		vec2 q = vec2(u, arc * .88);
		if (fin) { q = vec2(p.z, p.y + .92 * abs(p.x)); }
		q += .003 * sin(q.yx * 72. + q * 29.) + .002 * sin(q * 143.);
		vec2 lattice = q * vec2(13., 10.);
		vec2 lines = abs(fract(lattice + .5) - .5);
		float bars = 1. - smoothstep(.008,.061,min(lines.x,lines.y * 1.7));
		float light = fin ? .74 : smoothstep(-.53,-.03,h);
		float spots = spot(q * 27., .16 + .038*sin(q.x * 110. + q.y * 204.));
		col = mix(col, secondary_color, light * max(spots, bars * (fin ? .0 : .28)));
	} else if (pattern == 8) {
		vec2 q = p.xz * 12.;
		col = mix(col, accent_color, spot(q + .09*sin(q.yx*3.),.21)*smoothstep(-.5,.1,h));
	} else if (pattern == 9) {
		float eye_patch = length((flank - vec2(0.205, 0.37)) * vec2(12.0, 4.6));
		float white = max(1.0 - smoothstep(0.85, 1.0, eye_patch), 1.0 - smoothstep(-0.55, -0.45, h));
		white = max(white, smoothstep(0.7, 0.73, u) * (1.0 - smoothstep(-0.24, -0.18, h)));
		col = fin ? base_color : mix(base_color, secondary_color, white);
	} else if (pattern == 10) {
		// Match the cylindrical mantle UVs and the dorsal seam on each arm.
		float side = region == 7 ? (v_uv.y-.78)/.22 : v_uv.y/.70;
		float mask = region == 7 ? 1.-smoothstep(.50,.61,side) : smoothstep(-.55,.1,h);
		vec2 field = region == 7 ? vec2(u*7.,side*1.8+.5) : vec2(u*6.,side*10.+.5);
		field.x += .11*sin(3.*field.y + .7*sin(field.x));
		float d = length(fract(field)-.5);
		float width = clamp(fwidth(d),.022,.13);
		float ring = 1.-smoothstep(.044,.044+width,abs(d-.25));
		vec3 ink = mix(secondary_color,vec3(.015,.39,1.),.68);
		col = mix(base_color,accent_color,.52*(1.-mask));
		col = mix(col,dark,mask*(1.-smoothstep(.31,.37+width,d)));
		col = mix(col,ink,ring*mask);
	} else if ((pattern == 11 || pattern == 20) && region == 11) {
		col = mix(base_color, secondary_color, .82);
	} else if (pattern == 11) {
		// Shell seams follow the domed carapace. Fine pigment radiates
		// outward on each scute instead of projecting a flat checker pattern.
		if (region == 10 && abs(p.z) < .325) {
			float axis = p.z + .015;
			float taper = sqrt(max(.26,1.-9.1*axis*axis));
			vec2 shell = vec2(abs(p.x) / taper * 6.1, axis * 8.84);
			float seam = abs(shell.x - .40 + .092*cos(6.283*shell.y));
			float side = step(.40-.092*cos(6.283*shell.y),shell.x);
			vec2 panel = vec2(shell.x - side*.69, fract(shell.y + .5*side + .54)-.5);
			float a = atan(panel.y,panel.x+.0001);
			float r = length(panel*vec2(1.27,1.));
			float line = sin(56.*panel.x+5.*sin(9.*panel.y)+13.*a);
			float streak = sin(31.*a+1.9*sin(24.*r)+.72*line);
			float marbling = .52+.18*line+.19*streak+.095*sin(77.*r+3.*streak);
			float groove = min(seam,.50-abs(panel.y));
			float band = 1.-smoothstep(.006,.025+fwidth(r),groove);
			col = mix(accent_color,base_color,.32+marbling*.83);
			col = mix(col,secondary_color,.51*smoothstep(.51,.98,marbling));
			col = mix(col,accent_color,band*.67);
			col *= .75+.25*smoothstep(.01,.09,p.y);
		} else {
			// Outlined imbricate scales on the cheeks, neck and front flippers.
			vec2 skin = vec2(p.z*29., (p.x+.66*p.y)*35.);
			skin += .14*sin(skin.yx*2.1+.56*sin(skin*3.8));
			skin.x += mod(floor(skin.y),2.)*.5;
			vec2 q = abs(fract(skin)-.5);
			float margin = max(q.y,.84*q.x+.38*q.y);
			float scale = 1.-smoothstep(.366,.489,margin);
			float belly = 1.-smoothstep(-.023,.035,p.y);
			col = mix(secondary_color,mix(accent_color,base_color,.39+.26*sin(156.*p.x)),scale*.92);
			col = mix(col,secondary_color,belly*.58);
		}
	} else if (pattern == 12 && motion_style == 4) {
		if (region == 10) {
			float v = v_uv.y/.70;
			float curve = u*TAU_F*19. + 3.*sin(v*5.) + .45*sin(u*46.+v*3.);
			float fade = (1.-smoothstep(.49,.81,v))*(1.-smoothstep(.83,.94,u));
			float pigment = smoothstep(.05,.39,sin(curve)) * fade;
			col = mix(base_color, secondary_color, pigment+.36*smoothstep(.73,1.,v));
			col *= .96+.04*sin(6.*curve)*fade;
		} else {
			float freckles = spot((p.xy+.37*p.z)*40.,.27);
			col = mix(accent_color,secondary_color,.38+.44*freckles);
			if (region == 7) { col = mix(base_color,accent_color,.24); }
		}
	} else if (pattern == 12 && region == 10) {
		// Weathered spiral shell on the land hermit crab.
		float layer = atan(p.y+.065,p.z-.08)*5. + length(p.yz-vec2(-.065,.08))*56. + 5.*p.x;
		float suture = smoothstep(.52,.83,sin(layer + .16*sin(117.*p.z)));
		col = mix(vec3(.62,.34,.16), vec3(.225,.105,.048), .74*suture);
		col *= .88 + .12*cos(layer*8.);
	} else if (pattern == 12 && region == 0) {
		col = mix(base_color, secondary_color, .17+.15*spot(p.xz*85.,.19));
	} else if (pattern == 13) {
		float maze = sin(36.0 * t + 2.1 * sin(p.y * 39.0 + t * 11.0) + cos(p.z * 55.0));
		col = mix(base_color, accent_color, smoothstep(-0.58, 0.0, maze));
		col = mix(col, secondary_color, smoothstep(0.08, 0.37, maze));
	} else if (pattern == 14 && fin) {
		float tip = smoothstep(0.13, 0.19, length(p.xy));
		col = mix(base_color, light_tip ? secondary_color : accent_color, tip);
	} else if (pattern == 15) {
		float dots = spot(flank * vec2(17.0, 3.4), 0.175) * smoothstep(0.01, 0.24, h);
		col = mix(col, accent_color, 0.58 * dots);
		col = mix(col, secondary_color, 0.45 * (1.0 - smoothstep(0.015, 0.08, abs(h + 0.12))));
	} else if (pattern == 16) {
		col = mix(base_color, secondary_color, smoothstep(-.28,.12,p.y));
		col = mix(col, accent_color, smoothstep(.08,.31,p.y));
		col += vec3(.19,.12,.13) * smoothstep(.30,.41,p.y);
	} else if (pattern == 17) {
		float tips = smoothstep(0.08, 0.42, p.y) + smoothstep(0.31, 0.48, length(p));
		col = mix(base_color, accent_color, clamp(tips, 0.0, 1.0));
		if (region == 11) { col = secondary_color; }
	} else if (pattern == 18) {
		float edge = smoothstep(0.04, 0.13, abs(p.x));
		col = mix(base_color, secondary_color, edge * (0.65 + 0.3 * sin(t * 65.0)));
	} else if (pattern == 19) {
		col = mix(base_color, secondary_color, smoothstep(0.3, 0.7, sin(64.0 * t + p.y * 14.0)) * 0.69);
		if (region == 7) { col = mix(col, accent_color, 0.48); }
	} else if (pattern == 20) {
		vec2 speckle = (p.xz + vec2(.54,.19)*p.y) * 37.;
		speckle += .25*sin(speckle.yx*1.9+.94*cos(4.*speckle.xy));
		float flecks = spot(speckle,.11) * smoothstep(-.65,.87,cos(speckle.x*4.-speckle.y*8.));
		col = mix(base_color, secondary_color, flecks * 0.81);
	} else if (pattern == 21 && (region == 3 || region == 4)) {
		col = mix(base_color, secondary_color, smoothstep(0.065, 0.148, abs(p.x)));
	} else if (pattern == 22) {
		float band = smoothstep(0.26, 0.30, u) * (1.0 - smoothstep(0.66, 0.71, u));
		col = fin ? accent_color : mix(accent_color, base_color, band);
		if (u < 0.2 && h < -0.45) { col = secondary_color; }
	} else if (pattern == 23) {
		float crown = length((flank - vec2(0.213, 0.82)) * vec2(19.0, 5.2));
		col = mix(base_color, secondary_color, 0.35 * spot(flank * vec2(20.0, 5.0), 0.30));
		if (crown < 1.25) { col = crown < 0.88 ? dark : accent_color; }
		if (fin) { col = region == 1 ? secondary_color : accent_color; }
	} else if (pattern == 24) {
		vec2 cell = flank * vec2(17.0, 4.5);
		cell.x += 0.5 * floor(cell.y);
		float rim = spot(cell, 0.45) - spot(cell + vec2(0.1, 0.0), 0.38);
		col = mix(base_color, accent_color, rim * smoothstep(0.19, 0.34, u));
		if (fin) { col = region == 3 || region == 4 ? accent_color : base_color; }
	} else if (pattern == 25) {
		col = mix(base_color, secondary_color, smoothstep(-0.33, 0.66, sin(74.0*p.z + p.y*15.0)));
		if (region == 11) { col = accent_color; }
	} else if (pattern == 26) {
		float pores = spot(p.xz * 47.0 + p.y * vec2(9.0, 32.0), 0.2);
		col = mix(base_color, secondary_color, 0.21 + 0.14*sin(119.0*p.y) + 0.23*p.y);
		col *= 0.98 - 0.45*pores;
	} else if (pattern == 27) {
		col = mix(col, accent_color, 0.53 * spot((p.zy + p.x) * 18.0, 0.19));
	} else if (pattern == 28) {
		// Glaucus drifts upside down. The ventral side is blue.
		col = mix(base_color, secondary_color, smoothstep(-0.018, 0.022, p.y));
		col = mix(col, accent_color, 0.5 * smoothstep(0.18, 0.31, abs(p.x)));
	}
	if (pattern == 29) {
		col = region == 7 ? mix(secondary_color, accent_color, smoothstep(.29,.45,p.y)) : base_color;
		col *= .91 + .09*cos(22.0*angle + 6.0*p.y);
	} else if (pattern == 30) {
		float shoulder = abs(abs(p.x)-.108) + .40*abs(p.z+.116);
		col = mix(base_color, accent_color, .24 + .66*(1.0-smoothstep(.02,.051,shoulder)));
		col = mix(col, secondary_color, smoothstep(.22,.67,-v_up));
	} else if (pattern == 31) {
		float line = 1.0-smoothstep(.009,.023,abs(p.x));
		col = mix(base_color, secondary_color, max(line, smoothstep(.025,.084,abs(p.x))));
		if (region == 7 || region == 11) { col = secondary_color; }
	} else if (pattern == 32) {
		// Five petaloid ambulacra, with paired pore rows.
		float a = abs(fract(angle*5.0/TAU_F + .5) - .5)*TAU_F*.2;
		vec2 local = vec2(cos(a)*radius-.188,sin(a)*radius);
		float petal = length(local*vec2(6.6,16.3));
		col = mix(base_color, accent_color, 1.0-smoothstep(.85, 1.11, petal));
		col = mix(col, secondary_color, (.57+.31*sin(radius*300.0))*(1.0-smoothstep(.05,.18,abs(petal-.86))));
	} else if (pattern == 33 || pattern == 34) {
		float wash = sin(t*45.0+3.0*sin(p.y*71.0))+sin(p.y*133.0+p.z*56.0);
		float line = pattern == 33 ? -.37+.047*wash : -.16+.18*sin(t*8.0);
		col = mix(secondary_color, base_color, smoothstep(line-.36,line+.16,h));
		if (pattern == 33) {
			vec2 patch_uv = p.zy * vec2(118.0, 166.0);
			patch_uv += 1.7*sin(patch_uv.yx*.39 + wash);
			float cloud = sin(patch_uv.x + .79*sin(patch_uv.y)) + sin(patch_uv.y+.55*patch_uv.x);
			col = mix(col, secondary_color, .135 * smoothstep(-.45,1.75,cloud + wash*.43));
		}
		else { col = mix(col, accent_color, .62*smoothstep(.2,.78,h)); }
		if (fin) { col = mix(base_color, accent_color, .48); }
	} else if (pattern == 35 || pattern == 45 || pattern == 46) {
		vec2 q = vec2(p.x+p.z*.8, p.y-.49*p.z)*32.0;
		float skin = sin(q.x*.73+cos(q.y*.62)*2.8)*cos(q.y*.94+q.x*.56);
		col = mix(col, accent_color, .15+.13*skin+.24*spot(q, .224));
		col = mix(col, secondary_color, .21*(1.0-smoothstep(-.16,.13,p.y)));
		if (region == 11) { col = secondary_color; }
	} else if (pattern == 36) {
		float plate = fract(14.0*t + p.y*2.7);
		col = mix(base_color, secondary_color, .12+.58*smoothstep(.52,.95,plate)*smoothstep(.25,.50,t));
		if (region == 7) { col = mix(base_color, vec3(1.0),.46); }
	} else if (pattern == 37) {
		col = mix(base_color, secondary_color, .18*(1.0-h));
		float spine = length((flank-vec2(.88,.0))*vec2(22.0, 12.0));
		if (!fin) { col = mix(col,accent_color,1.0-smoothstep(.82,1.14,spine)); }
	} else if (pattern == 38 || pattern == 39) {
		float ridge = cos((pattern == 38 ? p.y*122.0 : t*207.0) + 3.0*sin(23.0*p.z));
		col = mix(col, accent_color, .25*smoothstep(.35,.94,ridge));
		col = mix(col, secondary_color, .61*spot((p.zy+.24*p.x)*21.0,.21));
		if (region == 7) { col = secondary_color; }
	} else if (pattern == 40) {
		vec2 q = p.zy*vec2(12.0,15.0) + p.x*vec2(3.0,7.0);
		col = mix(base_color, secondary_color, .48*(1.0-smoothstep(-.96,-.36,h)));
		if (!fin) { col = mix(col, accent_color, spot(q+.11*sin(q.yx*3.0),.188)); }
	} else if (pattern == 41) {
		vec2 q = p.xz*39.0+p.y*vec2(11.0,19.0);
		float fold = sin(q.x+2.12*sin(q.y*.78)+.56*sin(q.x*1.7+q.y*.83));
		col = mix(accent_color, base_color, smoothstep(-.96,.1,fold));
		col = mix(col, secondary_color, .73*smoothstep(.0,.93,fold));
	} else if (pattern == 42) {
		float ring = length(p.xz+vec2(0.0,.26));
		col = mix(accent_color, base_color, .63+.20*cos(110.0*ring));
		col = mix(col, secondary_color, .3+.18*cos(68.0*ring+sin(p.x*53.0)));
	} else if (pattern == 43) {
		col = mix(base_color,accent_color,.17+.14*sin(38.0*p.z+1.9*sin(p.x*46.0)));
		if (region == 7) { col = mix(col,secondary_color,.39+.32*sin(162.0*radius)); }
	} else if (pattern == 44) {
		// Broad bands alternate with narrow dark bars. The soft dorsal,
		// anal and caudal membranes carry separate rows of small spots.
		float lane = 53.*t + 10.*p.y + .54*sin(45.*p.y + 5.*t) + .45*sin(17.*t);
		if (region == 3 || region == 4) { lane += abs(p.x)*23.; }
		float stripe = cos(lane);
		col = mix(base_color, secondary_color, smoothstep(.02,.26,stripe));
		col = mix(col, accent_color, .86*smoothstep(.78,.97,stripe));
		if (region == 1 || region == 6 || (region == 2 && u > .58)) {
			float dots = spot(p.zy*37. + .15*sin(p.yz * 56.), .153);
			col = mix(mix(secondary_color,base_color,.30),accent_color,dots);
		}
	} else if (pattern == 47) {
		col = mix(base_color, secondary_color, .51*(1.0-smoothstep(-.88,-.16,h)));
		col = mix(col, accent_color,.62*spot(flank*vec2(19,6),.29));
		if (fin) { col = mix(base_color,secondary_color,.43); }
	} else if (pattern == 48) {
		col = mix(secondary_color, base_color, smoothstep(-.18,.21,h));
		if (fin) { col = mix(base_color, accent_color, smoothstep(.60,.73,t)); }
	} else if (pattern == 49) { // Garden eel
		vec2 skin = vec2(p.y-.38*p.z, p.x+.52*p.z);
		float freckles = spot(skin*55.+.14*sin(172.*skin.yx),.183);
		float mark = min(length(p.yz-vec2(.37,-.105)),length(p.yz-vec2(.205,.25)));
		mark = min(mark, length(p.yz-vec2(-.143,.327)));
		col = mix(base_color,secondary_color,max(.75*freckles,1.0-smoothstep(.021,.028,mark)));
	} else if (pattern == 50) { // Christmas tree crowns
		col = mix(base_color, secondary_color, smoothstep(.10,.91,sin(56.*p.y + 20.*abs(p.z))));
	} else if (pattern == 51) { // Mantle and limestone valves
		float ribs = cos(19.*p.z+3.*p.y);
		col = base_color*(.84+.12*ribs+.063*sin(117.*p.y+1.6*ribs));
		if (region == 7) {
			vec2 cells = p.xz*vec2(21.,18.);
			cells += .23*sin(cells.yx*2.1);
			float rings = spot(cells,.39) - .87*spot(cells,.19);
			col = mix(secondary_color,accent_color,.17+.63*rings+.14*sin(81.*p.z+9.*p.x));
		}
	} else if (pattern == 52) { // Cardinalfish
		float band = min(min(abs(t-.121),abs(t-.34+.097*p.y)),abs(t-.57-.06*p.y));
		col = mix(base_color,secondary_color,fin ? .96 : 1.-smoothstep(.039,.054,band));
		col = mix(col,accent_color,spot(p.zy*vec2(23.,26.),.166));
	} else if (pattern == 53) { // Moorish idol
		float saddle = min(abs(t-.153+.12*p.y),abs(t-.392+.05*p.y-1.1*p.y*p.y));
		col = mix(secondary_color,base_color,smoothstep(.245,.37,t));
		col = mix(col,accent_color,1.-smoothstep(.061,.078,saddle));
		if (region == 1) { col = mix(accent_color,secondary_color,smoothstep(.86,.89,t)); }
	} else if (pattern == 54) {
		col = mix(base_color,secondary_color,smoothstep(.0,.35,-p.y));
		col = mix(col,accent_color,(fin ? .15 : .91)*spot(p.zy*vec2(12.,14.),.188));
	} else if (pattern == 55) {
		col = mix(base_color,secondary_color,.43+.35*sin(t*54.+3.*p.y));
		col = mix(col,accent_color,spot(p.zy*vec2(26.,34.),.202));
	} else if (pattern == 56) { // Leopard shark
		float saddles = cos(t*54.+.63*sin(7.6*t));
		float blotch = smoothstep(.23,.68,saddles - 1.56*abs(p.x));
		vec2 q = p.zy*vec2(16.,18.);
		float specks = spot(q+.1*sin(q.yx*4.),.245);
		col = mix(col, accent_color, max(blotch*smoothstep(-.19,.26,h),.84*specks*smoothstep(-.66,-.14,h)));
	} else if (pattern == 57) { // Oceanic countershading
		col = mix(secondary_color,accent_color,smoothstep(-.44,-.20,h));
		col = mix(col,base_color,smoothstep(-.09,.72,h));
		if (fin) { col = mix(base_color,dark,smoothstep(.20,.35,abs(p.x))); }
	} else if (pattern == 58) {
		float rim = smoothstep(.48,.96,cos(101.*p.z-.63*sin(16.*p.x)));
		col = mix(base_color,secondary_color,.14+.49*rim);
		col *= 1.0-.30*smoothstep(.57,.99,cos(101.*p.z+1.-.63*sin(16.*p.x)));
		if (region == 7) { col = mix(col,accent_color,.53); }
	} else if (pattern == 59) {
		col = mix(base_color,secondary_color,.55*(1.-smoothstep(-.91,-.17,h)));
		col += vec3(.025,.054,.081)*smoothstep(.29,.93,h);
	}
	return col;
}

void fragment() {
	bool fin = region >= 1 && region <= 6;
	bool eye = region == 8 || region == 9;
	float u = v_uv.x;
	float h = cos(clamp(v_uv.y / 0.70, 0.0, 1.0) * TAU_F);
	float near = 1.0 - smoothstep(2.0, 12.0, length(VERTEX));
	vec3 color = base_color;
	if (swimmer) {
		color = mix(secondary_color, base_color, smoothstep(-0.82, 0.08, h));
		color *= 1.0 - 0.29 * smoothstep(0.2, 1.0, h);
	} else {
		color = mix(color, secondary_color, 0.12 + 0.09 * sin(v_obj.y * 66.0 + u * 12.0));
		if (region == 7) { color = mix(color, secondary_color, 0.20); }
	}
	if (fin) { color = mix(base_color, accent_color, 0.29); }
	color = pigmentation(color, u, h, fin);
	if (fin && fin_rays) {
		float ray = u * 93.0 + v_obj.y * 8.0;
		float fade = near * (1.0 - smoothstep(.8,3.2,fwidth(ray)));
		color *= 1.0 - fade * (.1-.1*cos(ray));
		color = mix(color, secondary_color, .1*fade*pow(abs(sin(.51*ray)),7.0));
	} else if (region == 0 && gill_count > 0 && pattern != 49 && pattern != 7) {
		float x = u + 0.036 * h * h - 0.26;
		float gap = abs(x - clamp(round(x * 52.0), 0.0, float(gill_count - 1)) / 52.0);
		color *= 1.0 - (1.0 - smoothstep(0.002, 0.008, gap)) * (1.0 - smoothstep(0.18, 0.54, abs(h))) * 0.43;
		if (!modeled_mouth) {
			float lip = abs(h + 0.18 + u * 1.7);
			color *= 1.0 - (1.0 - smoothstep(0.02, 0.09, lip)) * (1.0 - smoothstep(0.048, 0.10, u)) * 0.82;
		}
	}
	if (region == 11 && swimmer && pattern != 11 && pattern != 20 && pattern != 60) { color = mix(base_color, secondary_color, 0.68); }
	if (region == 11 && (pattern == 10 || pattern == 35)) {
		vec3 ivory = pattern == 10 ? accent_color : secondary_color;
		color = mix(base_color*.36,ivory,smoothstep(.08,.68,u));
	}
	vec3 hsv = rgb2hsv(clamp(color, vec3(0.0), vec3(1.0)));
	hsv.x = fract(hsv.x + v_hue + 1.0);
	color = hsv2rgb(hsv);
	if (eye) {
		color = region == 8 ? mix(vec3(0.42, 0.23, 0.052), base_color, 0.33) : vec3(0.002, 0.006, 0.012);
	}
	if (region == 12 || region == 14) { color = accent_color; }
	if (region == 13) { color = secondary_color; }
	if (pattern == 17 && motion_style == 15) {
		// Both stars share the tube-foot motion. UV.x spans individual spines.
		if (region == 12) {
			vec3 tip = accent_color.r > .7 ? accent_color : vec3(.86, .49, .37);
			color = mix(accent_color * .61, tip, smoothstep(.04, .88, v_uv.x));
		} else if (region == 13) {
			color = mix(secondary_color, vec3(.93, .70, .45), .53);
		} else if (region == 0) {
			float stipple = spot(v_obj.xz * 112., .22);
			color = mix(base_color, secondary_color, .12 * stipple + .5 * smoothstep(.36,.58,v_uv.y));
		}
	}
	if (region == 14) { EMISSION = color * 1.65; }
	if (region == 15) {
		// Glass-like shield. Openings reveal the paired green tube eyes.
		if (abs(dot(NORMAL, VIEW)) > 0.56) { discard; }
		color = mix(color, vec3(0.55,0.91,0.96), 0.63);
	}
	if (photophores && region == 11) {
		color = accent_color;
		EMISSION = color * 1.7;
	}
	float edge = 1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0);
	if (eye) {
		float glint = smoothstep(.948,.997,dot(NORMAL,normalize(vec3(-.3,.42,.83))));
		color += vec3(.92,.99,1.0) * glint * near + vec3(.015,.035,.047)*edge;
	}
	// Stable, skin-attached variation. Fade detail before a scale becomes subpixel.
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX,1.)).xyz;
	float camera_depth = max(0., -CAMERA_POSITION_WORLD.y);
	float wet = smoothstep(.1,1.2,camera_depth);
	float distance_m = length(VERTEX);
	float depth = min(62., max(0.,-world.y)) * wet;
	float sheen = 0.;
	if (!eye) {
		vec2 skin = v_obj.zy + vec2(.43,-.59)*v_obj.x;
		float freq = swimmer ? 156. : 80.;
		float close = 1.-smoothstep(.25,1.8,length(fwidth(skin*freq)));
		vec2 q = skin*freq;
		float pores = sin(q.x*1.8+sin(q.y*1.17))*sin(q.y*2.3+cos(q.x*.97));
		float mottles = sin(q.x*.24+sin(q.y*.49))*cos(q.y*.36+cos(q.x*.23));
		color *= 1. + (swimmer ? .046 : .116)*(pores + mottles)*close;
		if (scales && region==0) {
			vec2 grid = vec2(u*47.,v_uv.y*59.);
			grid.x += .5*mod(floor(grid.y),2.);
			vec2 cell = fract(grid) - .5;
			float rim = length(vec2(cell.x*.93,cell.y));
			float mask = smoothstep(.19,.36,u)*(1.-smoothstep(.31,.87,length(fwidth(grid))));
			float spec = smoothstep(.24,.42,rim) * (1.-smoothstep(.42,.53,rim));
			sheen = mask * (.15+.85*spec);
			color *= 1. - .12*spec*mask;
			color += vec3(.047,.064,.071)*sheen*smoothstep(.08,.87,edge);
			color *= 1. - .115*(1.-smoothstep(.005,.029,abs(h-.12+.049*sin(6.*u))))*mask;
		} else if (gill_count==5 && region==0 && pattern != 7) {
			// Align the lateral head blades with the upper body even across UV seams.
			float foil = smoothstep(.075,.119,abs(v_obj.x)) * (1.-smoothstep(-.30,-.19,v_obj.z));
			color = mix(color,base_color,foil*.81);
			color = mix(color,vec3(.105,.158,.173),.17+.08*h);
			color *= 1. - .18*smoothstep(.23,.93,h);
			sheen = .17 + .13*pores*close;
		} else if (!swimmer) {
			float ridge = smoothstep(.32,.96,mottles+.23*pores);
			color = mix(color,color*.56,ridge*close);
			sheen = ridge*.34*close;
		}
		if (fin && fin_rays) {
			float fibers = .5+.5*sin(u*217. + 13.*v_obj.y);
			color *= .89 + .16 * fibers * close;
			color = mix(color, secondary_color, .14*edge);
		}
		// Keep hues recognisable while curbing the flat fluorescent peaks.
		float luminance = dot(color, vec3(.2126,.7152,.0722));
		color = mix(color,vec3(luminance), .065 + .05 * wet);
		color *= .91;
	}
	if (nudibranch && region == 11) {
		// Pigment follows the rippled mantle, with a pale band inside the coloured rim.
		float mantle = length(v_obj.xz*vec2(3.63,2.0));
		color = mix(color,vec3(.82,.79,.66),smoothstep(.765,.87,mantle));
		color = mix(color,accent_color,smoothstep(.835,.928,mantle));
	}
	if (pattern == 127) {
		if (region == 14) {
			color = vec3(.73,.96,.91);
			EMISSION = vec3(.58,1.58,1.34)*(1. + .10*sin(TIME*1.8));
		} else if (region == 11) {
			color = vec3(.55,.61,.57);
		} else if (region == 13) {
			color = vec3(.012,.003,.005);
		} else if (!eye) {
			color = color*1.33 + vec3(.014,.023,.033)*(.25+edge*edge);
		}
	}
	if (photophores && pattern == 126 && region==0) {
		float row = 1. - smoothstep(.018,.063, abs(h+.61+.09*sin(7.*u)));
		row *= smoothstep(.90,.98,cos(u*100.))*smoothstep(.21,.34,u)*(1.-smoothstep(.82,.92,u));
		EMISSION += vec3(.24, .96, 1.22)*row;
	}
	if (gill_count == 5 && fin) {
		float leading = smoothstep(.18,.97,edge);
		color *= .89 + .20*leading;
		color += vec3(.013,.019,.024)*leading;
	}
	float flux = sun_flecks(world, TIME, distance_m)*wet;
	float occlusion = mix(1.0, visibility,.65*near+.20);
	float facing = clamp((mat3(INV_VIEW_MATRIX)*NORMAL).y+.26,0.,1.);
	vec3 transmission = exp(-min(36.,depth)*vec3(.025,.010,.005));
	float inspection = (1.-smoothstep(.6,6.,distance_m)) * wet;
	transmission = mix(transmission,vec3(1.), inspection*.56);
	ALBEDO = color * occlusion * transmission * (1. + .40 * flux * facing);
	AO = visibility;
	ROUGHNESS = eye ? .115 : clamp((swimmer ? .41 : .66) - .16*sheen, .23, .91);
	SPECULAR = eye ? .61 : (swimmer ? .33 : .23);
	RIM = eye ? .0 : (fin ? .14 : .056);
	RIM_TINT = .43;
	BACKLIGHT = color * (fin ? .29 : .045);
	if (motion_style == 13 && (region == 12 || region == 13)) {
		BACKLIGHT = color * .42;
		color *= vec3(1.5,1.12,1.08);
	}
	// Soft camera return separates small dark subjects from the abyss.
	EMISSION += (color * vec3(.24,.31,.34) + vec3(.003,.014,.021)*edge*edge)
		* inspection * smoothstep(25.,56.,depth);
}
