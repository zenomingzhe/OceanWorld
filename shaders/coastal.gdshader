shader_type spatial;
render_mode cull_disabled, diffuse_burley;

global uniform vec4 coastal_weather;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ridges : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// UV.x distinguishes limewash, vegetation, bark and granite. UV.y controls flex.
varying vec3 position;
varying vec3 n_world;
void vertex(){
	position = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n_world = MODEL_NORMAL_MATRIX*NORMAL;
	if (UV.x > .5 && UV.x < 1.5) {
		float gust = sin(dot(position.xz,vec2(.47,.61)) + TIME*1.94);
		float flicker = sin(TIME*3.17 + position.x*.85 + position.y*1.7);
		vec2 wind = coastal_weather.xy;
		float flex = (.035 + .13 * gust + .043 * flicker) * UV.y;
		position += vec3(wind.x, .14*length(wind), wind.y) * flex;
		VERTEX = (inverse(MODEL_MATRIX)*vec4(position,1.)).xyz;
	}
}

void fragment(){
	vec3 n = normalize(n_world);
	vec3 base = COLOR.rgb;
	float gloss = .82;
	if (UV.x > .5 && UV.x < 1.5) {
		vec3 face = FRONT_FACING ? n : -n;
		// Broad two-sided leaf response, with a little subsurface transmission.
		n = normalize(face + vec3(0.,.66,0.));
		base *= .92 + .1*sin(4.8*position.y + position.x);
		// UV2 encodes distance to the midrib and position along the blade.
		if (UV2.y > 0.) {
			float side = abs(UV2.x);
			float width = max(.001, fwidth(side));
			float midrib = 1.-smoothstep(.013, .038 + width, side);
			float ribs = sin(58.*(UV2.y - .22*side + .061*side*side));
			float closeup = 1.-smoothstep(.012,.085,width+fwidth(UV2.y));
			base *= .86 + .14*UV2.y + .04*side + closeup*(ribs*.075 + .47*midrib);
			n = normalize(n + vec3(.011,.035,.026) * (ribs+midrib) * closeup);
		}
		BACKLIGHT = base*.49;
		gloss = .56;
	} else {
		vec3 w = pow(abs(n), vec3(4.));
		w /= max(.00001, dot(w,vec3(1.)));
		vec3 p = position * (UV.x > 1.5 && UV.x < 2.5 ? .81 : .33);
		if (UV.x > 1.5 && UV.x < 2.5) {
			base *= .51 + 3.5*(texture(bark,p.zy).rgb*w.x + texture(bark,p.xy).rgb*(1.-w.x));
			base *= .81 + .22*smoothstep(.02,.17,fract(p.y*7.7+.05*sin(p.x*6.)));
			vec2 bump = mix(texture(ridges,p.xy).xy, texture(ridges,p.zy).xy,w.x) - .5;
			n = normalize(n + vec3(bump.x*w.z,bump.y,bump.x*w.x)*.91);
		} else {
			vec3 mineral = texture(stone,p.zy).rgb*w.x + texture(stone,p.xz).rgb*w.y + texture(stone,p.xy).rgb*w.z;
			vec2 a = texture(cracks,p.zy).xy-.5;
			vec2 b = texture(cracks,p.xz).xy-.5;
			vec2 c = texture(cracks,p.xy).xy-.5;
			vec3 bump = vec3(0.,a.y,a.x)*w.x + vec3(b.x,0.,b.y)*w.y + vec3(c,0.)*w.z;
			if (UV.x > 2.5) {
				float tide = smoothstep(.14,1.07,position.y+mineral.r*.74);
				base *= (.48 + mineral*2.15) * mix(.41,1.,tide);
				gloss = mix(.29,.85,tide);
				n = normalize(n+bump);
			} else {
				// A little salt, shadow and discolouration on the masonry courses.
				float mortar = 1.-smoothstep(.005,.025 + fwidth(position.y),abs(fract(position.y*2.5)-.5));
				base *= (.84 + .52*mineral)*(1.-.105*mortar);
				n = normalize(n + bump*.21);
			}
		}
	}
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
	float damp = coastal_weather.z * (.68+.32*abs(n.y));
	ALBEDO = base * (1.-.19*damp);
	ROUGHNESS = mix(gloss,.23,damp);
	SPECULAR = .27;
}
