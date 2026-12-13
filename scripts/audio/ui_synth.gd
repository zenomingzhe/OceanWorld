extends RefCounted
## Non-diegetic UI one-shots and the water-entry foley played through
## `AudioManager.play_ui()`. Every sound is a short synthesised recipe:
## filtered noise bursts for splashes/clicks, and small additive note stacks for
## the scan arpeggio, unlock chime and quiz feedback.

const Streams := preload("res://scripts/audio/procedural_streams.gd")
const RATE := 22050


# ---------------------------------------------------------------------------
# Public recipes (all return ready-to-play one-shot streams)
# ---------------------------------------------------------------------------

## Heavy water entry: a downward noise sweep under a falling sub thump.
static func splash_in() -> AudioStreamWAV:
	var frames := Streams.seconds_frames(0.75)
	var out := PackedFloat32Array()
	out.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x51A_5A11
	var low := 0.0
	var phase := 0.0
	for i in frames:
		var p := float(i) / float(frames)
		var white := rng.randf() * 2.0 - 1.0
		var cutoff := lerpf(5200.0, 250.0, p)
		var alpha := 1.0 - exp(-TAU * cutoff / float(RATE))
		low += alpha * (white - low)
		var thump := lerpf(108.0, 44.0, p)
		phase += TAU * thump / float(RATE)
		var envelope := minf(p / 0.004, 1.0) * (1.0 - p) * (1.0 - p)
		out[i] = (low * 1.9 + sin(phase) * 0.6) * envelope
	return _finish(out, 0.92)


## Surfacing: upward spray with a thin hiss tail.
static func splash_out() -> AudioStreamWAV:
	var frames := Streams.seconds_frames(0.6)
	var out := PackedFloat32Array()
	out.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x51A_5A12
	var low := 0.0
	for i in frames:
		var p := float(i) / float(frames)
		var white := rng.randf() * 2.0 - 1.0
		var cutoff := lerpf(700.0, 6200.0, p)
		var alpha := 1.0 - exp(-TAU * cutoff / float(RATE))
		low += alpha * (white - low)
		var spray := white - low
		var envelope := minf(p / 0.02, 1.0) * pow(1.0 - p, 2.4)
		out[i] = (spray * 0.65 + low * 0.8) * envelope
	return _finish(out, 0.88)


## Scan start: two very short filtered blips, a soft "tick-tock" pulse.
static func scan_start() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.085, "f0": 980.0, "amp": 0.5, "decay": 16.0,
			"attack": 0.003, "harm": 0.30},
		{"t": 0.055, "dur": 0.10, "f0": 1310.0, "amp": 0.34, "decay": 18.0,
			"attack": 0.003, "harm": 0.20},
	]
	return _render_notes(notes, 0.17, 0.0, 6.0, 0x51A_5A13, 0.85)


## Scan complete: rising two-note confirmation.
static func scan_complete() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.22, "f0": 880.0, "amp": 0.46, "decay": 9.0,
			"attack": 0.004, "harm": 0.28},
		{"t": 0.085, "dur": 0.30, "f0": 1318.5, "amp": 0.42, "decay": 7.0,
			"attack": 0.004, "harm": 0.30},
	]
	return _render_notes(notes, 0.44, 0.006, 9.0, 0x51A_5A14, 0.88)


## Codex unlock: the reward sound. Rising two-tone bell chime (C5 -> G5) with an
## octave shimmer on top and a breath of sparkle.
static func unlock() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.85, "f0": 523.25, "amp": 0.55, "decay": 3.4,
			"attack": 0.005, "harm": 0.36},
		{"t": 0.16, "dur": 0.95, "f0": 783.99, "amp": 0.48, "decay": 2.7,
			"attack": 0.005, "harm": 0.30},
		{"t": 0.33, "dur": 0.70, "f0": 1046.5, "amp": 0.16, "decay": 4.6,
			"attack": 0.004, "harm": 0.10},
	]
	return _render_notes(notes, 1.1, 0.008, 5.0, 0x51A_5A15, 0.9)


## Observation task completed: a three-note rising arpeggio.
static func task_complete() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.26, "f0": 587.33, "amp": 0.42, "decay": 7.0,
			"attack": 0.005, "harm": 0.30},
		{"t": 0.11, "dur": 0.30, "f0": 739.99, "amp": 0.40, "decay": 6.5,
			"attack": 0.005, "harm": 0.28},
		{"t": 0.22, "dur": 0.46, "f0": 880.0, "amp": 0.42, "decay": 4.8,
			"attack": 0.005, "harm": 0.30},
	]
	return _render_notes(notes, 0.85, 0.006, 8.0, 0x51A_5A16, 0.88)


## Generic UI click: a 60 ms noise-tick over a tiny resonant blip.
static func ui_click() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.06, "f0": 1480.0, "amp": 0.5, "decay": 55.0,
			"attack": 0.0015, "harm": 0.18},
	]
	return _render_notes(notes, 0.085, 0.16, 70.0, 0x51A_5A17, 0.8)


## Quiz answered correctly: bright rising major third.
static func quiz_correct() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.20, "f0": 659.25, "amp": 0.44, "decay": 9.0,
			"attack": 0.004, "harm": 0.30},
		{"t": 0.09, "dur": 0.34, "f0": 830.61, "amp": 0.44, "decay": 7.0,
			"attack": 0.004, "harm": 0.32},
	]
	return _render_notes(notes, 0.52, 0.005, 10.0, 0x51A_5A18, 0.88)


## Quiz answered incorrectly: a falling, slightly detuned minor second.
static func quiz_wrong() -> AudioStreamWAV:
	var notes: Array = [
		{"t": 0.0, "dur": 0.40, "f0": 220.0, "f1": 164.81, "glide": 0.36,
			"amp": 0.50, "decay": 4.6, "attack": 0.008, "harm": 0.55},
		{"t": 0.0, "dur": 0.40, "f0": 233.08, "f1": 174.61, "glide": 0.36,
			"amp": 0.28, "decay": 4.6, "attack": 0.008, "harm": 0.55},
	]
	return _render_notes(notes, 0.5, 0.01, 12.0, 0x51A_5A19, 0.85)


# ---------------------------------------------------------------------------
# Shared renderer
# ---------------------------------------------------------------------------

## Sums a list of note recipes into one stream.
##
## Each note is a dictionary with `t` (start offset, s), `dur`, `f0`, optional
## `f1` + `glide` (linear pitch move, s), `amp`, `decay` (exp rate), `attack` and
## `harm` (second-harmonic mix). Optional `noise_amp` adds a white-noise
## transient that decays with `noise_decay`.
static func _render_notes(notes: Array, duration: float,
		noise_amp: float = 0.0, noise_decay: float = 8.0,
		seed_value: int = 7, target_peak: float = 0.88) -> AudioStreamWAV:
	var frames := Streams.seconds_frames(duration)
	var out := PackedFloat32Array()
	out.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for raw_note: Variant in notes:
		var note: Dictionary = raw_note
		note["_phase"] = 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		var value := 0.0
		for raw_note: Variant in notes:
			var note: Dictionary = raw_note
			var start := float(note.get("t", 0.0))
			if t < start:
				continue
			var note_time := t - start
			var note_duration := float(note.get("dur", 0.4))
			if note_time > note_duration:
				continue
			var attack := maxf(float(note.get("attack", 0.006)), 0.0005)
			var envelope := clampf(note_time / attack, 0.0, 1.0) \
				* exp(-note_time * float(note.get("decay", 6.0)))
			var frequency := float(note.get("f0", 440.0))
			var glide := float(note.get("glide", 0.0))
			if glide > 0.0:
				frequency = lerpf(frequency, float(note.get("f1", frequency)),
					clampf(note_time / glide, 0.0, 1.0))
			var phase := float(note["_phase"]) + TAU * frequency / float(RATE)
			note["_phase"] = phase
			var timbre := sin(phase) + sin(phase * 2.0) * float(note.get("harm", 0.25))
			value += timbre * envelope * float(note.get("amp", 0.5))
		if noise_amp > 0.0:
			value += (rng.randf() * 2.0 - 1.0) * noise_amp * exp(-t * noise_decay)
		out[i] = value
	return _finish(out, target_peak)


static func _finish(samples: PackedFloat32Array, target_peak: float) -> AudioStreamWAV:
	return Streams.make_wav(Streams.fade_edges(Streams.peak_normalize(samples, target_peak), 48, 420))
