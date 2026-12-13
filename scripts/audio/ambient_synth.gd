extends RefCounted
## Ambient beds and short water foley, synthesised from noise and oscillators.
##
## Four looping layers carry the world:
##   * `underwater_bed()` — brown-noise rumble with a slow swell,
##   * `surface_bed()`    — band-passed surf plus airy wind,
##   * `storm_rain()`     — high hiss,
##   * `storm_wind()`     — gusting low wind.
## `bubble()` returns a random short one-shot (each call is a fresh variant).
##
## Looping layers are generated 20 ms longer than their loop point and passed
## through `ProceduralStreams.seamless_loop()`, so the seam is a crossfade rather
## than a cut. LFO rates are integer cycles per loop for the same reason.

const Streams := preload("res://scripts/audio/procedural_streams.gd")
const RATE := 22050

const UNDERWATER_SECONDS := 4.0
const SURFACE_SECONDS := 5.0
const RAIN_SECONDS := 4.0
const WIND_SECONDS := 5.0

const LOOP_PEAK := 0.8


# ---------------------------------------------------------------------------
# Looping beds
# ---------------------------------------------------------------------------

## Deep rumble: leaky-integrated white noise through cascaded one-pole filters,
## plus a quiet 36 Hz body tone. Two very slow periodic swells keep it alive.
static func underwater_bed() -> AudioStreamWAV:
	var loop_frames := Streams.seconds_frames(UNDERWATER_SECONDS)
	var overlay := Streams.seconds_frames(Streams.CROSSFADE_SECONDS)
	var total := loop_frames + overlay
	var raw := PackedFloat32Array()
	raw.resize(total)

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EA_1B00
	var a_low := Streams.one_pole(120.0)
	var a_mid := Streams.one_pole(340.0)
	var a_body := Streams.one_pole(90.0)
	var brown := 0.0
	var low := 0.0
	var mid := 0.0
	var body := 0.0
	var hum_phase := 0.0
	var hum_step := TAU * 36.0 / float(RATE)

	for i in total:
		var white := rng.randf() * 2.0 - 1.0
		brown = brown * 0.996 + white * 0.02
		low += a_low * (brown - low)
		mid += a_mid * (low - mid)
		body += a_body * (mid - body)
		var t := float(i % loop_frames) / float(loop_frames)
		var swell := 0.74 + 0.16 * sin(TAU * 2.0 * t) + 0.10 * sin(TAU * 3.0 * t + 1.2)
		hum_phase += hum_step
		if hum_phase > TAU:
			hum_phase -= TAU
		raw[i] = (body * 11.0 + mid * 2.6 + sin(hum_phase) * 0.07) * swell

	var loop := Streams.seamless_loop(raw, overlay)
	return Streams.make_wav(Streams.peak_normalize(loop, LOOP_PEAK), true)


## Surf and wind: broadband noise through a biquad band-pass with a slow swell,
## a darker wind bed underneath and a thin spray hiss on top.
static func surface_bed() -> AudioStreamWAV:
	var loop_frames := Streams.seconds_frames(SURFACE_SECONDS)
	var overlay := Streams.seconds_frames(Streams.CROSSFADE_SECONDS)
	var total := loop_frames + overlay
	var raw := PackedFloat32Array()
	raw.resize(total)

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EA_5F00
	# RBJ band-pass around 760 Hz, Q ~0.75: wide enough for "surf", narrow
	# enough to avoid a white-noise wash.
	var w0 := TAU * 760.0 / float(RATE)
	var alpha := sin(w0) / (2.0 * 0.75)
	var b0 := alpha
	var b2 := -alpha
	var a0 := 1.0 + alpha
	var a1 := -2.0 * cos(w0)
	var a2 := 1.0 - alpha
	b0 /= a0
	var b1 := 0.0
	b2 /= a0
	a1 /= a0
	a2 /= a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var a_wind := Streams.one_pole(430.0)
	var a_hiss_lp := Streams.one_pole(5200.0)
	var wind := 0.0
	var hiss_lp := 0.0

	for i in total:
		var white := rng.randf() * 2.0 - 1.0
		var x := white
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		wind += a_wind * (white - wind)
		hiss_lp += a_hiss_lp * (white - hiss_lp)
		var t := float(i % loop_frames) / float(loop_frames)
		var swell := 0.58 + 0.28 * sin(TAU * 2.0 * t) + 0.14 * sin(TAU * 5.0 * t + 0.9)
		var spray := 0.06 + 0.05 * sin(TAU * 7.0 * t + 2.1)
		var wind_gain := 0.20 + 0.09 * sin(TAU * 3.0 * t + 0.3)
		raw[i] = y * swell * 5.0 + wind * wind_gain * 2.0 + (white - hiss_lp) * spray * 0.5

	var loop := Streams.seamless_loop(raw, overlay)
	return Streams.make_wav(Streams.peak_normalize(loop, LOOP_PEAK), true)


## A rolling, band-limited clap with two delayed returns. Built once at boot.
static func thunder() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(Streams.seconds_frames(4.6))
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x709AD
	var bass := Streams.one_pole(108.)
	var mid := Streams.one_pole(440.)
	var sub := Streams.one_pole(36.)
	var floor_state := 0.
	var low := 0.
	var high := 0.
	for i in raw.size():
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.,1.)
		high += (noise - high) * mid
		low += (high - low) * bass
		floor_state += (low - floor_state) * sub
		var swell := exp(-1.14*t) + .43*exp(-absf(t-.64)*6.) + .31*exp(-absf(t-1.31)*3.2)
		var roll := (low-floor_state) * (.86+.14*sin(22.*t))
		var crack := (high-low) * (.29*exp(-6.*t)+.15*exp(-12.*absf(t-.29)))
		raw[i] = (roll+crack)*swell*smoothstep(0.,.045,t)*(1.-smoothstep(3.45,4.6,t))
	return Streams.make_wav(Streams.peak_normalize(raw))


## Rain: high-passed noise, gently limited on top, with a periodic flicker so the
## loop breathes instead of hissing flatly. Gain is driven by weather intensity.
static func storm_rain() -> AudioStreamWAV:
	var loop_frames := Streams.seconds_frames(RAIN_SECONDS)
	var overlay := Streams.seconds_frames(Streams.CROSSFADE_SECONDS)
	var total := loop_frames + overlay
	var raw := PackedFloat32Array()
	raw.resize(total)

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EA_2A11
	var a_hp := Streams.one_pole(1500.0)
	var a_limit := Streams.one_pole(7200.0)
	var a_rumble := Streams.one_pole(180.0)
	var hp_state := 0.0
	var limit_state := 0.0
	var rumble := 0.0

	for i in total:
		var white := rng.randf() * 2.0 - 1.0
		hp_state += a_hp * (white - hp_state)
		var high := white - hp_state
		limit_state += a_limit * (high - limit_state)
		rumble += a_rumble * (white - rumble)
		var t := float(i % loop_frames) / float(loop_frames)
		var flicker := 0.78 + 0.14 * sin(TAU * 7.0 * t + 0.6) + 0.08 * sin(TAU * 13.0 * t + 2.4)
		raw[i] = limit_state * flicker * 3.0 + rumble * 0.5

	var loop := Streams.seamless_loop(raw, overlay)
	return Streams.make_wav(Streams.peak_normalize(loop, 0.72), true)


## Storm wind: low noise with a broad gust envelope and a thin whistling band.
static func storm_wind() -> AudioStreamWAV:
	var loop_frames := Streams.seconds_frames(WIND_SECONDS)
	var overlay := Streams.seconds_frames(Streams.CROSSFADE_SECONDS)
	var total := loop_frames + overlay
	var raw := PackedFloat32Array()
	raw.resize(total)

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EA_77AA
	var a_low := Streams.one_pole(260.0)
	var a_mid := Streams.one_pole(780.0)
	var a_high := Streams.one_pole(2600.0)
	var low := 0.0
	var mid := 0.0
	var high := 0.0

	for i in total:
		var white := rng.randf() * 2.0 - 1.0
		low += a_low * (white - low)
		mid += a_mid * (white - mid)
		high += a_high * (white - high)
		var t := float(i % loop_frames) / float(loop_frames)
		var gust := 0.36 + 0.32 * sin(TAU * 2.0 * t + 0.2) \
			+ 0.20 * sin(TAU * 3.0 * t + 1.6) + 0.10 * sin(TAU * 6.0 * t)
		var gust_low := clampf(gust, 0.05, 1.2)
		raw[i] = low * gust_low * 9.0 + mid * gust_low * 2.2 + (white - high) * 0.05

	var loop := Streams.seamless_loop(raw, overlay)
	return Streams.make_wav(Streams.peak_normalize(loop, 0.78), true)


# ---------------------------------------------------------------------------
# One-shots
# ---------------------------------------------------------------------------

## A single water bubble: a sine whose pitch rises as the bubble shrinks, with a
## tiny noise transient at the moment of release.
static func bubble(seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var seconds := 0.14 + rng.randf() * 0.16
	var frames := Streams.seconds_frames(seconds)
	var out := PackedFloat32Array()
	out.resize(frames)
	var start_hz := 340.0 + rng.randf() * 280.0
	var rise := 1.8 + rng.randf() * 1.9
	var phase := 0.0
	var noise_state := 0.0
	var noise_alpha := Streams.one_pole(2600.0)

	for i in frames:
		var p := float(i) / float(frames)
		var frequency := start_hz * (1.0 + rise * p * p)
		phase += TAU * frequency / float(RATE)
		var body := sin(phase) * 0.85 + sin(phase * 2.0) * 0.10
		var noise := rng.randf() * 2.0 - 1.0
		noise_state += noise_alpha * (noise - noise_state)
		var transient := noise_state * exp(-p * 48.0) * 0.9
		var envelope := minf(p / 0.012, 1.0) * exp(-p * 4.2) * (1.0 - p * 0.35)
		out[i] = (body + transient) * envelope

	var stream := Streams.make_wav(Streams.fade_edges(out))
	return stream
