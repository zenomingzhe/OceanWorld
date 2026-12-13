// Distant cloud banks beyond the raymarch budget. The curved projection
// compresses detail at the horizon without stretching a flat sheet to infinity.
uniform sampler2D cloud_field : repeat_enable, filter_linear_mipmap;
uniform float fog_bank = 0.0;
uniform float daylight = 1.0;

vec4 cloud_banks(vec3 ray, vec3 eye) {
	float humidity = clamp(storm_amount + fog_bank, 0.0, 1.0);
	float veil = humidity * (1.0 - smoothstep(0.0, mix(0.065, 0.11, fog_bank), abs(ray.y)));
	vec3 spray = mix(vec3(0.216, 0.302, 0.386), vec3(0.286, 0.370, 0.43), fog_bank);
	spray = mix(vec3(0.031, 0.049, 0.084), spray, daylight);
	spray *= 0.98 + 0.02 * sin(ray.x * 14.0 + ray.z * 27.0 + wind_scroll.x);
	if (ray.y <= 0.0) {
		return vec4(spray, veil);
	}
	float elevation = max(ray.y, 0.0);
	vec2 plane = ray.xz / sqrt(elevation * elevation + 0.009);
	vec2 uv = plane * 0.087 + eye.xz * 0.00017 - wind_scroll.xz * 0.37;
	float billow = texture(cloud_field, uv).r;
	float medium = texture(cloud_field, uv * 2.48 + wind_scroll.xz * 0.26).r;
	float cut = texture(cloud_field, uv * 6.75 + medium * 0.047).r;
	float field = billow * 0.63 + medium * 0.27 + cut * 0.10;
	float edge = mix(0.742, 0.325, coverage);
	float thick = smoothstep(edge - 0.055, edge + 0.046, field);
	float high = texture(cloud_field, uv * vec2(0.83, 2.14) + wind_scroll.xz * 0.14 + 0.36).r;
	float wisps = smoothstep(0.46, 0.76, high + medium * 0.10) * (0.17 + coverage * 0.38);
	float ceiling = mix(max(wisps, thick), 1.0, storm_amount);
	float horizon = 1.0 - smoothstep(0.0, 0.22, elevation);
	float facing = max(dot(ray, sun_direction), 0.0);
	float shadow = texture(cloud_field, uv + sun_direction.xz * 0.027).r;
	float lit = clamp(0.65 + 1.7 * (billow - shadow) + (cut - 0.5)
		- (field - edge) * 1.82, 0.0, 1.0);
	vec3 grey = mix(vec3(0.24, 0.32, 0.43), vec3(0.95, 0.98, 1.0), lit);
	grey = grey * daylight * cloud_scatter_color + sun_color * (0.045 + pow(facing, 9.0) * 0.24);
	vec3 rainsky = mix(vec3(0.076, 0.10, 0.14), vec3(0.30, 0.37, 0.44),
		clamp(1.38 - field * 2.2 + (cut - 0.5) * 0.45, 0.0, 1.0));
	grey = mix(grey, rainsky * daylight, storm_amount);
	grey += vec3(0.049, 0.074, 0.13) * (1.0 - daylight) * (0.53 + lit);
	vec3 haze = mix(vec3(0.53, 0.68, 0.80), vec3(0.23, 0.30, 0.36), storm_amount);
	grey = mix(grey, haze * daylight + vec3(0.031, 0.047, 0.086) * (1.0 - daylight), horizon * 0.65);
	// Sunlit edges around broken clouds. Rain curtains draw down a few of
	// the lower banks without tracing a second volume at the horizon.
	float edge_light = pow(facing,12.) * max(0.,lit-.33) * (1.-storm_amount);
	grey += sun_color * edge_light * (.32+.16*cut);
	if (storm_amount>.01 && elevation<.42) {
		vec2 fall = normalize(ray.xz + vec2(.00001)) * 1.39 + wind_scroll.xz * .25;
		float band = texture(cloud_field, fall + vec2(-.52,.32)*elevation).r;
		float shaft = smoothstep(.49,.71,band) * (1.-smoothstep(.02,.42,elevation));
		grey *= 1. - shaft * (.33*storm_amount);
	}
	grey += vec3(0.64, 0.75, 0.95) * lightning_flash * (0.21 + high);
	// The lowest directions blend into the same humid air as the water.
	float sea_fog = fog_bank * (1.0 - smoothstep(0.0, 0.63, elevation));
	float alpha = ceiling * (1.0 - horizon * 0.98) * (1.0 - fog_bank * 0.95);
	grey = mix(grey, vec3(0.23, 0.31, 0.37) * daylight + vec3(0.009, 0.011, 0.018),
		sea_fog + (1.0 - sea_fog) * storm_amount * horizon * 0.45);
	alpha = mix(alpha, 1.0, sea_fog);
	alpha = mix(alpha, 1.0, storm_amount * horizon);
	alpha *= smoothstep(0.0, 0.092, ray.y);
	float opacity = alpha + veil * (1.0 - alpha);
	return vec4((grey * alpha * (1.0 - veil) + spray * veil) / max(0.0001, opacity), opacity);
}
