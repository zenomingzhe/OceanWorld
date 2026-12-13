extends RefCounted
## Shared synthesis primitives for the M6 procedural audio system.
##
## OceanWorld ships no audio files: every sound is generated from code at boot
## into a 16-bit PCM `AudioStreamWAV`. These helpers keep that code compact —
## they are static, allocation-light and free of engine state so the individual
## sound modules (`ambient_synth.gd`, `ui_synth.gd`, `creature_voices.gd`) can be
## read as plain recipes.
##
## Convention: all generators produce normalised mono floats in [-1, 1] at
## `RATE` Hz, then hand the buffer to `make_wav()`.

const RATE := 22050
## Length of the loop-seam crossfade. 20 ms is long enough to hide the seam of
## filtered noise and short enough to be inaudible as a fade.
const CROSSFADE_SECONDS := 0.02


## Frames needed for `seconds` at the project audio rate.
static func seconds_frames(seconds: float) -> int:
	return int(round(seconds * float(RATE)))


## Encodes normalised float samples as a mono 16-bit PCM stream.
## `looped` sets a forward loop over the whole buffer (callers must have already
## made the seam continuous with `seamless_loop`).
static func make_wav(samples: PackedFloat32Array, looped: bool = false) -> AudioStreamWAV:
	var frames := samples.size()
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	for i in frames:
		var value: float = clampf(samples[i], -1.0, 1.0) * 32767.0
		bytes.encode_s16(i * 2, int(round(value)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frames
	return stream


## Crossfades the tail of `raw` into its head so that looping the first
## `raw.size() - overlay` frames has no discontinuity.
##
## `raw` must be generated as `loop_frames + overlay` samples of one continuous
## signal; the first `overlay` samples are then blended from the continuation
## (`raw[loop + i]`) towards the actual loop start (`raw[i]`).
static func seamless_loop(raw: PackedFloat32Array, overlay: int) -> PackedFloat32Array:
	var total := raw.size()
	var loop_frames := total - overlay
	var out := PackedFloat32Array()
	if loop_frames <= 0:
		return out
	out.resize(loop_frames)
	for i in loop_frames:
		out[i] = raw[i]
	var blend := mini(overlay, loop_frames)
	for i in blend:
		var weight := float(i) / float(maxi(blend, 1))
		out[i] = raw[loop_frames + i] * (1.0 - weight) + raw[i] * weight
	return out


## Scales a buffer so its loudest sample sits at `target_peak` (0..1).
static func peak_normalize(samples: PackedFloat32Array, target_peak: float = 0.85) -> PackedFloat32Array:
	var peak := 0.0
	for i in samples.size():
		var magnitude: float = absf(samples[i])
		if magnitude > peak:
			peak = magnitude
	if peak < 0.000001:
		return samples
	var gain: float = target_peak / peak
	var out := PackedFloat32Array()
	out.resize(samples.size())
	for i in samples.size():
		out[i] = samples[i] * gain
	return out


## Short linear fades at both ends of a one-shot so it cannot click on start/stop.
static func fade_edges(samples: PackedFloat32Array, fade_in: int = 64, fade_out: int = 320) -> PackedFloat32Array:
	var frames := samples.size()
	var out := samples
	var in_frames := mini(fade_in, frames)
	for i in in_frames:
		out[i] = out[i] * (float(i) / float(maxi(in_frames, 1)))
	var out_frames := mini(fade_out, frames)
	for i in out_frames:
		var index := frames - 1 - i
		out[index] = out[index] * (float(i) / float(maxi(out_frames, 1)))
	return out


## One-pole low-pass coefficient for `cutoff_hz` (used inline by generators).
static func one_pole(cutoff_hz: float) -> float:
	return 1.0 - exp(-TAU * cutoff_hz / float(RATE))
