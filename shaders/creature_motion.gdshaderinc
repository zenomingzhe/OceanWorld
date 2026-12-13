const float TAU_F = 6.28318530718;

// The exported GLBs are normalised to a longest edge of 1.0 m, so object space is
// +-0.5 m along the body. v_along = 0 is the head (-Z), 1 the tail (+Z) (C-05).
const float MESH_HALF = 0.5;

// Indices correspond to CreatureAssets.Stroke. The skinned large
// animals have lod_motion=0 and use their exported animation instead.
uniform int motion_style = 0;

global uniform float school_time;
uniform bool fan_pectorals = false;
uniform float swim_time = 0.0; // Independent clock for codex previews.
uniform float body_length = 1.0;
uniform float swim_amplitude : hint_range(0.0, 0.5) = 0.075;
uniform float swim_frequency : hint_range(0.1, 6.0) = 1.0;

// Written by the manager per camera-distance tier: 1 = full animation, 0.35 = slow,
// 0 = frozen silhouette.
uniform float lod_motion : hint_range(0.0, 1.0) = 1.0;

uniform bool standalone = false;
uniform vec3 base_color : source_color;
uniform vec3 secondary_color : source_color;
uniform vec3 accent_color : source_color;
uniform float hue_span = 0.015;
uniform float school_swim_radius = 1.15;
uniform float school_swim_speed = 0.62;

varying float v_along;
varying float v_up;
varying float visibility;
varying float v_hue;
varying vec2 v_uv;
varying vec3 v_obj;
varying flat int region;

float motion_time() {
	return standalone ? swim_time : school_time;
}

void vertex() {
	// ---- per-instance differences --------------------------------------
	float phase = standalone ? 0.0 : INSTANCE_CUSTOM.x * TAU_F;
	float speed = standalone ? 1.0 : mix(0.82, 1.19, INSTANCE_CUSTOM.y);
	// S3: hue only comes from INSTANCE_CUSTOM.z (one extra per-instance random used
	// to make the old shoals look like confetti).
	region = int(round(16.0 * UV2.x));
	v_hue = standalone ? 0.0 : clamp(INSTANCE_CUSTOM.z, -hue_span, hue_span);
	v_obj = VERTEX;
	v_up = NORMAL.y;
	visibility = clamp(UV2.y, 0.0, 1.0);
	v_uv = vec2(UV.x, 1.0 - UV.y);
	shape_variant(VERTEX, NORMAL, region);
	v_along = clamp(VERTEX.z / (MESH_HALF * 2.0) + 0.5, 0.0, 1.0);
	// Instance transforms already include size variation in metres.
	float t = motion_time() * swim_frequency * speed + phase / TAU_F;
	float beat = t * TAU_F;
	// body_length only scales the relative amplitude gently, so a 9 cm goby and a
	// 2 m moray both flex like fish.
	float size_ratio = clamp(body_length, 0.55, 1.6);
	float amp = swim_amplitude * size_ratio * lod_motion;

	// Attached animals use the spare travel channel for their withdrawal reflex.
	if (motion_style >= 19) {
		float hide = standalone ? 0.0 : INSTANCE_CUSTOM.w;
		if (motion_style == 19) {
			float reach = smoothstep(-.48,.41,v_obj.y);
			VERTEX.x += amp*reach*sin(beat-2.4*reach);
			VERTEX.y -= hide*.81;
			VERTEX.z = mix(VERTEX.z,.36,hide*.65);
		} else if (motion_style == 20 && (region == 7 || region == 12)) {
			VERTEX.xz *= 1.0 - .87*hide;
			VERTEX.y = mix(VERTEX.y,-.31,hide);
			VERTEX.x += amp*sin(beat+v_obj.y*4.)*.23;
		} else if (motion_style == 21) {
			VERTEX.x *= 1.0 - hide*smoothstep(-.23,.15,v_obj.y)*.28;
			if (region == 7 || region == 9) {
				VERTEX.y += .009*sin(beat+v_obj.z*7.) - hide*.125;
			}
		}
	}
	// ---- motion styles --------------------------------------------------
	if (lod_motion < 0.001 || motion_style == 5) {
		// Rest pose. Colony bases, shells and spines stay rooted.
	} else if (motion_style == 0 || motion_style == 18) {
		// Lionfish spread both pectoral fans. UV.y measures distance from
		// the root on each ray, keeping the webbing and struts together.
		if (fan_pectorals && (region == 3 || region == 4)) {
			float reach = smoothstep(.78, .995, v_uv.y);
			float stroke = sin(beat * .48 - reach * 1.4 + v_obj.y * 3.2) * lod_motion;
			VERTEX.z += .034 * reach * stroke;
			VERTEX.x -= .018 * reach * stroke * sign(v_obj.x);
		}
		// A travelling wave grows from a slight head movement to a full tail beat.
		float wave_phase = t * TAU_F - v_along * 5.2;
		float envelope = motion_style == 18 ? 0.82 * pow(v_along, 3.6) : 0.05 + 0.95 * pow(v_along, 1.9);
		float lateral = sin(wave_phase) * envelope;
		VERTEX.x += lateral * amp;
		VERTEX.y += sin(wave_phase - 1.2) * envelope * amp * 0.10;
		// Counter-rotate the head as the wave travels down the body.
		float yaw = -sin(beat) * amp * (motion_style == 18 ? 0.10 : 0.31);
		float cos_yaw = cos(yaw);
		float sin_yaw = sin(yaw);
		float original_z = VERTEX.z;
		VERTEX.z = original_z * cos_yaw - VERTEX.x * sin_yaw;
		VERTEX.x = original_z * sin_yaw + VERTEX.x * cos_yaw;
	} else if (motion_style == 1) {
		// Serpentine travelling wave down the whole body (eel / sea snake): the head
		// leads and the tail whips, so the silhouette undulates end to end.
		float wave = sin(t * TAU_F - v_along * 7.0);
		float envelope = 0.18 + 0.82 * pow(v_along, 1.6);
		VERTEX.x += wave * envelope * amp * 2.6;
		VERTEX.y += cos(t * TAU_F - v_along * 7.0 + 0.8) * envelope * amp * 0.22;
	} else if (motion_style == 2) {
		// Benthic rays send a ripple along the margin of the disc.
		float span = clamp(abs(VERTEX.x) / MESH_HALF, 0.0, 1.0);
		float flap = sin(beat - 10.0 * v_along);
		VERTEX.y += (0.6 + 0.55 * flap) * span * span * amp * 1.4;
		VERTEX.x += sin(t * TAU_F - 1.0) * pow(v_along, 2.0) * amp * 0.5;
	} else if (motion_style == 3) {
		// Contract the rim more than the crown. Let the trailing arms lag.
		float pulse = pow(0.5 + 0.5 * sin(beat), 1.65);
		float rim = smoothstep(0.04, 0.31, length(v_obj.xz));
		VERTEX.xz *= 1.0 - pulse * (0.04 + 0.16 * rim) * lod_motion;
		VERTEX.y += (pulse - 0.38) * amp * (1.1 - 0.72 * rim);
		float trail = clamp(0.32 - v_obj.y, 0.0, 1.0);
		VERTEX.x += sin(beat + v_obj.y * 9.0) * trail * trail * amp * 1.7;
	} else if (motion_style == 4 || motion_style == 14) {
		float wave = beat + v_obj.z * 13.0 + v_obj.x * 9.0;
		if (region == 7 || region == 11) {
			float reach = smoothstep(0.02, 0.46, abs(v_obj.z) + 0.37 * abs(v_obj.x));
			VERTEX.x += sin(wave) * amp * reach * 0.49;
			VERTEX.y += (1.0 + cos(wave)) * amp * reach * 0.20;
		} else if (motion_style == 14 && (region == 3 || region == 4)) {
			VERTEX.y += amp * sin(beat * 1.8 - v_obj.z * 17.0) * abs(v_obj.x);
		}
	} else if (motion_style == 6) {
		// Ctenophores propel themselves with combs, never by bell contraction.
		VERTEX.x += sin(beat + 4.0 * v_obj.y) * amp * (region == 7 ? 0.52 : 0.035);
	} else if (motion_style == 7 || motion_style == 9) {
		// Rigid trunk, travelling ripples on dorsal and anal fins.
		if (region == 2 || region == 6) {
			VERTEX.x += sin(beat - 26.0 * (v_obj.z + v_obj.y)) * amp * 0.25;
		} else if (region == 3 || region == 4) {
			VERTEX.z += cos(beat + v_obj.x * 15.0) * amp * 0.26;
		}
	} else if (motion_style == 8 || motion_style == 17) {
		float side = sign(v_obj.x);
		if (region == 7 || region == 11) {
			float stride = sin(beat + 21.0 * v_obj.z + side * 1.57);
			float reach = smoothstep(0.04, 0.32, length(v_obj.xy));
			VERTEX.z += stride * reach * amp * 0.35;
			VERTEX.x += cos(beat * 0.62 + v_obj.z * 6.0) * reach * amp * 0.32;
			VERTEX.y += max(0.0, stride) * reach * amp * 0.19;
		}
		if (motion_style == 17) {
			VERTEX.y += sin(beat - 4.0 * v_obj.z) * amp * pow(v_along, 3.0) * 0.72;
		}
	} else if (motion_style == 10) {
		VERTEX.y += sin(beat - 4.0 * v_along) * amp * pow(v_along, 2.5) * 1.55;
	} else if (motion_style == 11 || motion_style == 12) {
		bool paddle = region == 3 || region == 4 || (region == 7 && v_obj.z < 0.05);
		if (paddle) {
			float distance_out = max(0.0, abs(v_obj.x) - (motion_style == 12 ? 0.05 : 0.14));
			float arc = sin(beat - 2.3 * distance_out) * lod_motion * 0.64;
			VERTEX.y += sin(arc) * distance_out;
			VERTEX.x -= sign(v_obj.x) * (1.0 - cos(arc)) * distance_out;
		}
	} else if (motion_style == 13) {
		float reach = smoothstep(-0.02, 0.47, v_obj.y);
		VERTEX.xz += vec2(sin(beat + v_obj.x*7.0), cos(beat + v_obj.z*8.0)) * amp * reach * 0.52;
	} else if (motion_style == 15) {
		float reach = smoothstep(0.14, 0.49, length(v_obj.xz));
		VERTEX.xz += vec2(-v_obj.z, v_obj.x) * sin(beat + v_obj.x*9.0) * amp * reach;
	} else if (motion_style == 16) {
		VERTEX.y += sin(beat + 11.0*v_obj.z) * abs(v_obj.x) * amp * 0.6;
	}

	// ---- per-instance free swim + bank ---------------------------------
	// World-scale displacement divided by the instance scale, so small and big fish
	// travel the same distance. The same formula is mirrored in GDScript
	// (`_instance_swim_offset`) for scan queries. Sessile / planted animals pass
	// `school_swim_radius = 0`, so they stay exactly where the seabed ray-cast put
	// them; the rigid motion styles still get this weave when they are mobile
	// (krill, nudibranchs).
	if (school_swim_radius > 0.001) {
		float instance_scale = max(length(MODEL_MATRIX[0].xyz), 0.001);
		float amp2 = school_swim_radius * (0.45 + 0.55 * INSTANCE_CUSTOM.w);
		float ts = motion_time() * school_swim_speed;
		// Bank into the weave: roll is proportional to the analytic yaw rate. Applied
		// before the travel offset so it rolls the body without moving the centre
		// (the CPU mirror does the same).
		float yaw_rate = -cos(ts * 0.42 + phase * 5.3) * 0.45 * 0.42 * school_swim_speed;
		float roll = clamp(yaw_rate * 0.42, -0.5, 0.5) * lod_motion;
		float cr = cos(roll);
		float sr = sin(roll);
		VERTEX.xy = vec2(VERTEX.x * cr - VERTEX.y * sr,
			VERTEX.x * sr + VERTEX.y * cr);
		NORMAL.xy = vec2(NORMAL.x * cr - NORMAL.y * sr,
			NORMAL.x * sr + NORMAL.y * cr);

		vec3 travel = vec3(
			sin(ts + phase * 3.1),
			sin(ts * 0.63 + phase * 2.3) * 0.30,
			cos(ts * 0.81 + phase * 2.7)) * amp2;
		VERTEX += travel / instance_scale;
		// Slow yaw so a school does not read as one rigid cloud of parallel stickers.
		float yaw = sin(ts * 0.42 + phase * 5.3) * 0.45;
		float cy = cos(yaw);
		float sy = sin(yaw);
		VERTEX.xz = vec2(VERTEX.x * cy - VERTEX.z * sy, VERTEX.x * sy + VERTEX.z * cy);
		NORMAL.xz = vec2(NORMAL.x * cy - NORMAL.z * sy, NORMAL.x * sy + NORMAL.z * cy);
		VERTEX.y += sin(ts * 0.55 + phase * 4.1) * amp2 * 0.10 / instance_scale;
	}
}
