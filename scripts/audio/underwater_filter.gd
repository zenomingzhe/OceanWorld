extends RefCounted
## Depth-driven bus treatment for the M6 audio system.
##
## While the camera is underwater the `Ambient` bus is low-passed and pushed a
## little further into a reverb: the deeper the player, the darker and more
## cavernous the world becomes. The `Creature` bus gets the same low-pass with a
## higher cutoff so distant calls stay intelligible. Both are opened back up
## above the surface, and the whole treatment is bypassed when the player turned
## `muffle_underwater` off in the settings.
##
## The effects are created once and their parameters are updated in place, which
## is cheap enough to call from the player's per-physics-frame depth update.

const SURFACE_CUTOFF_HZ := 12000.0
const DEEP_CUTOFF_HZ := 1200.0
## Depth at which the low-pass reaches its darkest setting.
const DEEP_DEPTH_M := 80.0
const OPEN_CUTOFF_HZ := 20500.0
const ABOVE_WATER_CUTOFF_HZ := 18000.0

var _ambient_lowpass: AudioEffectLowPassFilter
var _creature_lowpass: AudioEffectLowPassFilter
var _ambient_reverb: AudioEffectReverb
var _cutoff_hz := OPEN_CUTOFF_HZ
var _wet := 0.0
var _room_size := 0.35


## Adds the effect chain to the already-created buses. Safe to call on a bus
## index of -1 (the corresponding chain is then skipped).
func setup(ambient_bus: int, creature_bus: int) -> void:
	if ambient_bus >= 0:
		_ambient_lowpass = AudioEffectLowPassFilter.new()
		_ambient_lowpass.cutoff_hz = OPEN_CUTOFF_HZ
		_ambient_lowpass.resonance = 0.2
		AudioServer.add_bus_effect(ambient_bus, _ambient_lowpass)

		_ambient_reverb = AudioEffectReverb.new()
		_ambient_reverb.room_size = _room_size
		_ambient_reverb.damping = 0.62
		_ambient_reverb.spread = 0.55
		_ambient_reverb.hipass = 0.18
		_ambient_reverb.dry = 1.0
		_ambient_reverb.wet = 0.0
		_ambient_reverb.predelay_msec = 36.0
		AudioServer.add_bus_effect(ambient_bus, _ambient_reverb)

	if creature_bus >= 0:
		_creature_lowpass = AudioEffectLowPassFilter.new()
		_creature_lowpass.cutoff_hz = OPEN_CUTOFF_HZ
		_creature_lowpass.resonance = 0.1
		AudioServer.add_bus_effect(creature_bus, _creature_lowpass)

	apply(0.0, false, true)


## Updates the chain for the current depth / water state. Called often, so it
## early-outs when nothing meaningful changed.
func apply(depth_m: float, underwater: bool, muffle_enabled: bool) -> void:
	if _ambient_lowpass == null:
		return
	var cutoff := OPEN_CUTOFF_HZ
	var wet := 0.0
	var room := 0.35
	if muffle_enabled and underwater:
		var depth_factor := clampf(depth_m / DEEP_DEPTH_M, 0.0, 1.0)
		cutoff = SURFACE_CUTOFF_HZ * pow(DEEP_CUTOFF_HZ / SURFACE_CUTOFF_HZ, depth_factor)
		wet = 0.035 + 0.20 * depth_factor
		room = 0.38 + 0.34 * depth_factor
	elif muffle_enabled:
		cutoff = ABOVE_WATER_CUTOFF_HZ
		wet = 0.012
	if absf(cutoff - _cutoff_hz) > 1.0:
		_cutoff_hz = cutoff
		_ambient_lowpass.cutoff_hz = cutoff
		if _creature_lowpass != null:
			_creature_lowpass.cutoff_hz = minf(cutoff * 1.35, OPEN_CUTOFF_HZ)
	if absf(wet - _wet) > 0.0005:
		_wet = wet
		_ambient_reverb.wet = wet
	if absf(room - _room_size) > 0.002:
		_room_size = room
		_ambient_reverb.room_size = room


## Debug string for the `OW_AUDIO_DEBUG` report.
func debug_state() -> String:
	return "lowpass=%.0f Hz reverb_wet=%.3f room=%.2f" % [_cutoff_hz, _wet, _room_size]
