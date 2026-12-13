extends RefCounted
## Lazily synthesised creature-call pools.
##
## Calls are generated once per animal group (three variants), never per species:
## `AudioManager.play_creature()` picks a random variant from the species' group
## pool and shifts its playback pitch with body size. That keeps memory and
## first-use cost flat while still letting an orca, a dolphin and a whale sound
## related but distinct.
##
## Group character:
##   * mammals        -> slow frequency-swept sine moans
##   * crustaceans    -> impulsive clicks / snaps
##   * fishes         -> short low thumps (sharks deeper and longer)
##   * cnidarians     -> near-silent (ambient gel, not a call)
##   * cephalopods    -> soft bloops
##   * echinoderms    -> tiny ticks
##   * reptiles       -> airy hiss
##
## The first call of a group builds its pool (~30-90 ms for three short calls);
## everything after that is free.

const Streams := preload("res://scripts/audio/procedural_streams.gd")
const RATE := 22050
const VARIANTS := 3
## Body length (cm) at which playback pitch is unchanged.
const REFERENCE_SIZE_CM := 120.0

var _pools: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 0xC0FFEE


## A random cached call for `group`, or null for an unknown group.
func get_call(group: String) -> AudioStreamWAV:
	var pool := _pool_for(group)
	if pool.is_empty():
		return null
	return pool[_rng.randi_range(0, pool.size() - 1)]


## Larger animals sound bigger: playback pitch falls with body length.
func pitch_for_size(size_cm: float) -> float:
	return clampf(pow(REFERENCE_SIZE_CM / maxf(size_cm, 1.0), 0.28), 0.55, 1.9)


## Debug helper: "3 groups / 9 calls / 123456 B".
func debug_summary() -> String:
	var total := 0
	var bytes := 0
	for key: Variant in _pools.keys():
		var pool: Array = _pools[key]
		total += pool.size()
		for stream: AudioStreamWAV in pool:
			bytes += stream.data.size()
	return "%d groups / %d calls / %d B" % [_pools.size(), total, bytes]


func _pool_for(group: String) -> Array:
	if _pools.has(group):
		var cached: Array = _pools[group]
		return cached
	var pool: Array = []
	for variant in VARIANTS:
		var stream := _synthesise(group, variant)
		if stream != null:
			pool.append(stream)
	_pools[group] = pool
	return pool


func _synthesise(group: String, variant: int) -> AudioStreamWAV:
	match group:
		"mammalia":
			return _moan(variant)
		"crustacea":
			return _clicks(variant)
		"osteichthyes":
			return _thump(variant, false)
		"chondrichthyes":
			return _thump(variant, true)
		"cephalopoda":
			return _bloop(variant)
		"cnidaria":
			return _jelly(variant)
		"reptilia":
			return _hiss(variant)
		"echinodermata", "other_invertebrata":
			return _tick(variant)
		_:
			return _tick(variant)


# ---------------------------------------------------------------------------
# Recipes
# ---------------------------------------------------------------------------

## Whale / dolphin moan: slow downward glide with vibrato and two overtones.
func _moan(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x1100 + variant
	var duration := 1.1 + rng.randf() * 0.55
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var start_hz := 140.0 + rng.randf() * 70.0
	var end_hz := 55.0 + rng.randf() * 45.0
	var vibrato_hz := 4.0 + rng.randf() * 3.0
	var vibrato_depth := 3.0 + rng.randf() * 5.0
	var phase := 0.0
	var vibrato_phase := rng.randf() * TAU
	for i in frames:
		var p := float(i) / float(frames)
		var frequency := start_hz * pow(end_hz / start_hz, p)
		vibrato_phase += TAU * vibrato_hz / float(RATE)
		phase += TAU * (frequency + sin(vibrato_phase) * vibrato_depth * (0.3 + p)) / float(RATE)
		var envelope := sin(PI * clampf(p * 1.08, 0.0, 1.0))
		var timbre := sin(phase) * 0.82 + sin(phase * 2.0) * 0.14 + sin(phase * 3.0) * 0.04
		out[i] = timbre * envelope
	return _finish(out, 0.72, 48, 620)


## Crustacean snap: a burst of short resonant clicks over a soft body thump.
func _clicks(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x2200 + variant
	var duration := 0.34 + rng.randf() * 0.2
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var click_count := 4 + rng.randi_range(0, 3)
	var starts: Array[float] = []
	var frequencies: Array[float] = []
	var amplitudes: Array[float] = []
	for _c in click_count:
		starts.append(0.01 + rng.randf() * duration * 0.7)
		frequencies.append(700.0 + rng.randf() * 1900.0)
		amplitudes.append(0.45 + rng.randf() * 0.55)
	for i in frames:
		var t := float(i) / float(RATE)
		var value := 0.0
		for c in click_count:
			var note_time := t - starts[c]
			if note_time < 0.0 or note_time > 0.03:
				continue
			value += sin(TAU * frequencies[c] * note_time) * exp(-note_time * 260.0) * amplitudes[c]
		value += sin(TAU * 95.0 * t) * exp(-t * 3.5) * 0.10
		out[i] = value
	return _finish(out, 0.70, 32, 300)


## Fish (and shark) thump: short pitch-dropping sine with a filtered noise
## transient. Sharks land lower and longer.
func _thump(variant: int, deep: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = (0x3300 if deep else 0x3400) + variant
	var duration := (0.28 if deep else 0.19) + rng.randf() * 0.1
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var base_hz := (92.0 if deep else 128.0) + rng.randf() * 36.0
	var start_hz := base_hz * (2.1 if deep else 2.55)
	var phase := 0.0
	var noise_state := 0.0
	var noise_alpha := Streams.one_pole(900.0 if deep else 1400.0)
	for i in frames:
		var p := float(i) / float(frames)
		var frequency := lerpf(start_hz, base_hz, minf(p * 2.2, 1.0))
		phase += TAU * frequency / float(RATE)
		var envelope := minf(p / 0.006, 1.0) * exp(-p * 7.5)
		var white := rng.randf() * 2.0 - 1.0
		noise_state += noise_alpha * (white - noise_state)
		out[i] = sin(phase) * envelope + noise_state * exp(-p * 26.0) * 0.5
	return _finish(out, 0.66, 40, 320)


## Cnidarian "call": a near-silent low gel — present in the mix, not audible as
## an event. Jellyfish and corals do not vocalise.
func _jelly(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4400 + variant
	var duration := 0.6 + rng.randf() * 0.3
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var phase := 0.0
	var base_hz := 64.0 + rng.randf() * 26.0
	for i in frames:
		var p := float(i) / float(frames)
		phase += TAU * base_hz * (0.94 + 0.12 * sin(TAU * 0.7 * p)) / float(RATE)
		var envelope := sin(PI * p)
		out[i] = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.2) * envelope
	return _finish(out, 0.018, 64, 500)


## Cephalopod bloop: a soft rounded pitch drop.
func _bloop(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5500 + variant
	var duration := 0.3 + rng.randf() * 0.16
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var start_hz := 240.0 + rng.randf() * 120.0
	var end_hz := 105.0 + rng.randf() * 40.0
	var phase := 0.0
	for i in frames:
		var p := float(i) / float(frames)
		phase += TAU * lerpf(start_hz, end_hz, minf(p * 1.7, 1.0)) / float(RATE)
		var envelope := minf(p / 0.012, 1.0) * exp(-p * 8.5)
		out[i] = (sin(phase) * 0.9 + sin(phase * 2.0) * 0.1) * envelope
	return _finish(out, 0.55, 48, 340)


## Marine reptile hiss: band-limited airy noise.
func _hiss(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6600 + variant
	var duration := 0.5 + rng.randf() * 0.25
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var a_high := Streams.one_pole(820.0)
	var a_low := Streams.one_pole(260.0)
	var high := 0.0
	var low := 0.0
	for i in frames:
		var p := float(i) / float(frames)
		var white := rng.randf() * 2.0 - 1.0
		high += a_high * (white - high)
		low += a_low * (white - low)
		var envelope := minf(p / 0.05, 1.0) * pow(1.0 - p, 1.6)
		out[i] = (high - low) * envelope
	return _finish(out, 0.34, 64, 400)


## Echinoderm / invertebrate tick: a tiny resonant click.
func _tick(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x7700 + variant
	var duration := 0.15 + rng.randf() * 0.08
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var resonance := 1500.0 + rng.randf() * 1100.0
	var noise_state := 0.0
	var noise_alpha := Streams.one_pole(3200.0)
	for i in frames:
		var t := float(i) / float(RATE)
		var p := float(i) / float(frames)
		var white := rng.randf() * 2.0 - 1.0
		noise_state += noise_alpha * (white - noise_state)
		var click := sin(TAU * resonance * t) * exp(-t * 210.0)
		out[i] = click + noise_state * exp(-t * 320.0) * 0.6 * (1.0 - p)
	return _finish(out, 0.34, 24, 240)


func _finish(samples: PackedFloat32Array, target_peak: float,
		fade_in: int, fade_out: int) -> AudioStreamWAV:
	return Streams.make_wav(
		Streams.fade_edges(Streams.peak_normalize(samples, target_peak), fade_in, fade_out))
