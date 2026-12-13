// Project a common refracted sun pattern onto moving animals, reef and seabed.
// Gradual softening at depth and in the distance keeps small ripples from aliasing.
float sun_flecks(vec3 world, float seconds, float distance_m) {
	float depth = max(0., -world.y);
	vec2 x = world.xz + world.y * vec2(.24, .33);
	vec2 uv = x * 1.34;
	float t = seconds * .63;
	vec2 w = uv + .42 * sin(uv.yx * vec2(.91, 1.24) + vec2(t, -.82*t));
	w += .22 * sin(uv * 2.36 + w.yx - .58*t);
	vec3 lines = sin(vec3(2.47*w.x + .91*w.y, 2.83*w.y - .54*w.x, 1.68*(w.y-w.x)) + vec3(.82, -.64, .53)*t);
	float d = min(abs(lines.x + .81*lines.y), abs(lines.z - .65*lines.x + .44*lines.y));
	float width = .065 + .006*depth + .006*distance_m;
	float flux = .135 / width * (1. - smoothstep(.0, width * 1.95, d));
	float patch = .54 + .22*sin(x.y*.74 + .4*t) + .24*sin(dot(x, vec2(.43,-.39))-.51*t);
	return (flux + .31*patch) * (.48 + patch) * (1. - smoothstep(14., 37., depth))
		* (1. - smoothstep(12., 52., distance_m)) * (1. - smoothstep(-.38, .0, world.y));
}
