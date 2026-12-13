extends Node
## Procedural audio director: ambience, one-shots, underwater filtering.
##
## Milestone M6. Nothing is loaded from disk — every stream is synthesised in
## GDScript at boot (or lazily on first use for creature calls) into
## `AudioStreamWAV` objects. That keeps OceanWorld CC0-clean and shippable with
## no third-party audio assets.
##
## Layers, each on its own `AudioStreamPlayer`:
##   * `Ambient` bus: surface bed, underwater bed, storm rain, storm wind,
##     bubbles, all mixed by water state and `set_weather_intensity()`.
##   * `UI` bus: splash, scan, unlock, quiz one-shots from `play_ui()`.
##   * `Creature` bus: a small 3D voice pool driven by `play_creature()`.
## The `Ambient` and `Creature` buses are low-passed and reverberated by
## `scripts/audio/underwater_filter.gd` as the player dives.

const BUS_MUSIC := "Music"
const BUS_AMBIENT := "Ambient"
const BUS_CREATURE := "Creature"
const BUS_UI := "UI"

const ProceduralStreams := preload("res://scripts/audio/procedural_streams.gd")
const AmbientSynth := preload("res://scripts/audio/ambient_synth.gd")
const UiSynth := preload("res://scripts/audio/ui_synth.gd")
const CreatureVoicesScript := preload("res://scripts/audio/creature_voices.gd")
const UnderwaterFilterScript := preload("res://scripts/audio/underwater_filter.gd")

## Every name `play_ui()` understands; anything else is silently ignored.
const UI_SOUND_NAMES := [
	"splash_in", "splash_out", "scan_start", "scan_complete", "unlock",
	"task_complete", "ui_click", "quiz_correct", "quiz_wrong",
]

const UI_VOICES := 4
const CREATURE_VOICES := 6
const BUBBLE_VOICES := 2
const BUBBLE_VARIANTS := 3
const BUBBLE_INTERVAL_MIN := 2.6
const BUBBLE_INTERVAL_MAX := 7.0

## Mix levels (dB, before the bus volume from SettingsManager).
const SILENT_DB := -70.0
const UNDERWATER_BED_DB := -8.0
const SURFACE_BED_DB := -10.0
const STORM_BED_DB := -7.0

const AMBIENT_BLEND_RATE := 3.2
const WEATHER_BLEND_RATE := 1.4
## Depth change (m) that justifies touching the bus filter again.
const DEPTH_UPDATE_EPSILON := 0.25
const DEFAULT_AMBIENT_VOLUME := 0.90
const DEFAULT_CREATURE_VOLUME := 0.80
const DEFAULT_UI_VOLUME := 0.70
const DEFAULT_MASTER_VOLUME := 0.85

var _underwater := false
var _depth_m := 0.0
var _weather_target := 0.0
var _weather_gain := 0.0
var _wind_target := 0.0
var _wind_gain := 0.0
var _mix_underwater := 0.0
var _muffle_underwater := true
var _ready_done := false
var _headless := false
var _thunder: AudioStreamPlayer
var score: Node
var _synth_ms := 0.0
var _synth_report: PackedStringArray = PackedStringArray()

## Bus treatment and creature-call cache (untyped so their own scripts stay
## decoupled from this autoload).
var _filter = null
var _voices = null

var _underwater_stream: AudioStreamWAV = null
var _surface_stream: AudioStreamWAV = null
var _rain_stream: AudioStreamWAV = null
var _wind_stream: AudioStreamWAV = null
var _ui_streams: Dictionary = {}
var _bubble_streams: Array[AudioStreamWAV] = []

var _underwater_player: AudioStreamPlayer = null
var _surface_player: AudioStreamPlayer = null
var _rain_player: AudioStreamPlayer = null
var _wind_player: AudioStreamPlayer = null
var _ui_players: Array[AudioStreamPlayer] = []
var _creature_players: Array[AudioStreamPlayer3D] = []
var _bubble_players: Array[AudioStreamPlayer] = []
var _ui_index := 0
var _creature_index := 0
var _bubble_index := 0

var _bubble_timer: Timer = null
var _filter_depth := -1000.0
var _filter_underwater := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_rng.seed = 0x0CEA_4A0D
	_ensure_buses()
	_apply_volumes()
	score = preload("res://scripts/managers/adaptive_score.gd").new()
	add_child(score)
	_read_settings()
	if SettingsManager != null:
		SettingsManager.settings_changed.connect(_on_settings_changed)
	_build_filter()
	_build_streams()
	_build_players()
	_build_bubble_timer()
	_apply_ambient_levels()
	set_process(false)
	_ready_done = true
	if _debug_enabled():
		_print_debug_report()
		_run_debug_selftest()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Called by the player controller when the camera crosses the water line.
func set_underwater(value: bool) -> void:
	if value == _underwater:
		return
	_underwater = value
	_refresh_filter(true)
	if _underwater:
		_start_bubble_timer()
	else:
		_stop_bubble_timer()
	set_process(true)


func is_underwater() -> bool:
	return _underwater


## Depth-driven low-pass and reverb; 0 m is open, 80 m is very muffled.
## Cheap to call every physics frame: early-outs unless depth changed by 25 cm.
func update_depth(depth_m: float) -> void:
	_depth_m = maxf(0.0, depth_m)
	_refresh_filter(false)


## Short non-diegetic one-shots: "splash_in", "splash_out", "scan_start",
## "scan_complete", "unlock", "task_complete", "ui_click", "quiz_correct",
## "quiz_wrong". Unknown names are ignored on purpose.
func play_ui(sound: String, volume_db: float = 0.0) -> void:
	if _ui_players.is_empty():
		return
	var stream: AudioStreamWAV = _ui_streams.get(sound, null)
	if stream == null:
		return
	var player := _ui_players[_ui_index]
	_ui_index = (_ui_index + 1) % _ui_players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0
	player.play()
	# Entering the water churns a short burst of bubbles on top of the splash.
	if sound == "splash_in":
		_play_bubble_burst()


## Positional creature call keyed by species id. The call character comes from
## the species' group; body length shifts its playback pitch.
func play_creature(species_id: String, position: Vector3, volume_db: float = 0.0) -> void:
	if _creature_players.is_empty() or _voices == null or CreatureDatabase == null:
		return
	var entry: Dictionary = CreatureDatabase.get_species(species_id)
	if entry.is_empty():
		return
	var group := String(entry.get("group", ""))
	var size_cm := 100.0
	var size_range: Variant = entry.get("size_cm", [])
	if size_range is Array and (size_range as Array).size() == 2:
		size_cm = sqrt(maxf(1.0, float((size_range as Array)[0]) * float((size_range as Array)[1])))
	var stream: AudioStreamWAV = _voices.get_call(group)
	if stream == null:
		return
	var player := _creature_players[_creature_index]
	_creature_index = (_creature_index + 1) % _creature_players.size()
	player.global_position = position
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = _voices.pitch_for_size(size_cm)
	player.play()


## Wind can be audible on dry days. Rain never follows cloud cover.
func set_weather_intensity(rain: float, wind: float) -> void:
	if is_equal_approx(rain, _weather_target) and is_equal_approx(wind, _wind_target):
		return
	_weather_target = clampf(rain, 0.0, 1.0)
	_wind_target = clampf(wind, 0.0, 1.0)
	set_process(true)


func is_ready() -> bool:
	return _ready_done


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

func _ensure_buses() -> void:
	for bus_name: String in [BUS_AMBIENT, BUS_CREATURE, BUS_UI, BUS_MUSIC]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var index := AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _apply_volumes() -> void:
	var master := DEFAULT_MASTER_VOLUME
	var ambient := DEFAULT_AMBIENT_VOLUME
	var creature := DEFAULT_CREATURE_VOLUME
	var ui := DEFAULT_UI_VOLUME
	if SettingsManager != null:
		master = float(SettingsManager.get_value("master_volume", DEFAULT_MASTER_VOLUME))
		ambient = float(SettingsManager.get_value("ambient_volume", DEFAULT_AMBIENT_VOLUME))
		creature = float(SettingsManager.get_value("creature_volume", DEFAULT_CREATURE_VOLUME))
		ui = float(SettingsManager.get_value("ui_volume", DEFAULT_UI_VOLUME))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, master)))
	_set_bus_volume(BUS_AMBIENT, ambient)
	_set_bus_volume(BUS_CREATURE, creature)
	_set_bus_volume(BUS_UI, ui)
	_set_bus_volume(BUS_MUSIC, float(SettingsManager.get_value("music_volume", .52)))


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, linear)))


func _read_settings() -> void:
	if SettingsManager != null:
		_muffle_underwater = bool(SettingsManager.get_value("muffle_underwater", true))


func _on_settings_changed(key: String, value: Variant) -> void:
	match key:
		"master_volume", "ambient_volume", "creature_volume", "ui_volume", "music_volume":
			_apply_volumes()
		"muffle_underwater":
			_muffle_underwater = bool(value)
			_refresh_filter(true)


func _build_filter() -> void:
	_filter = UnderwaterFilterScript.new()
	_filter.setup(AudioServer.get_bus_index(BUS_AMBIENT), AudioServer.get_bus_index(BUS_CREATURE))


## Generates every startup stream once, timing each one for the debug report.
func _build_streams() -> void:
	var report: Array[String] = []
	var started_usec := Time.get_ticks_usec()

	var step_usec := Time.get_ticks_usec()
	_underwater_stream = AmbientSynth.underwater_bed()
	report.append(_describe("ambient.underwater_bed", _underwater_stream,
		Time.get_ticks_usec() - step_usec))

	step_usec = Time.get_ticks_usec()
	_surface_stream = AmbientSynth.surface_bed()
	report.append(_describe("ambient.surface_bed", _surface_stream,
		Time.get_ticks_usec() - step_usec))

	step_usec = Time.get_ticks_usec()
	_rain_stream = AmbientSynth.storm_rain()
	report.append(_describe("ambient.storm_rain", _rain_stream,
		Time.get_ticks_usec() - step_usec))

	step_usec = Time.get_ticks_usec()
	_wind_stream = AmbientSynth.storm_wind()
	report.append(_describe("ambient.storm_wind", _wind_stream,
		Time.get_ticks_usec() - step_usec))

	for variant in BUBBLE_VARIANTS:
		step_usec = Time.get_ticks_usec()
		_bubble_streams.append(AmbientSynth.bubble(variant))
		report.append(_describe("bubble[%d]" % variant, _bubble_streams[variant],
			Time.get_ticks_usec() - step_usec))

	for sound: String in UI_SOUND_NAMES:
		step_usec = Time.get_ticks_usec()
		_ui_streams[sound] = _synthesise_ui(sound)
		report.append(_describe("ui.%s" % sound, _ui_streams[sound],
			Time.get_ticks_usec() - step_usec))

	# Creature calls are generated lazily per group on first `play_creature()`.
	_voices = CreatureVoicesScript.new()

	_synth_ms = float(Time.get_ticks_usec() - started_usec) / 1000.0
	report.append("startup synthesis total %.1f ms (budget 1500 ms)" % _synth_ms)
	_synth_report = PackedStringArray(report)


func _synthesise_ui(sound: String) -> AudioStreamWAV:
	match sound:
		"splash_in":
			return UiSynth.splash_in()
		"splash_out":
			return UiSynth.splash_out()
		"scan_start":
			return UiSynth.scan_start()
		"scan_complete":
			return UiSynth.scan_complete()
		"unlock":
			return UiSynth.unlock()
		"task_complete":
			return UiSynth.task_complete()
		"ui_click":
			return UiSynth.ui_click()
		"quiz_correct":
			return UiSynth.quiz_correct()
		"quiz_wrong":
			return UiSynth.quiz_wrong()
	return null


func _describe(label: String, stream: AudioStreamWAV, usec: int) -> String:
	var frames: int = stream.data.size() / 2
	var seamless := stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
	if seamless:
		# Debug builds only: measure the seam against ordinary sample steps so the
		# report proves the crossfade removed the click instead of just showing a
		# number. The scan is skipped in shipping builds to keep boot cheap.
		var seam := _stream_seam_jump(stream)
		var max_step := _stream_max_step(stream) if _debug_enabled() else 0.0
		return "%-24s %5.2fs %7d B %6.2f ms loop seam=%.4f max_step=%.4f" % [
			label, float(frames) / float(ProceduralStreams.RATE), stream.data.size(),
			float(usec) / 1000.0, seam, max_step]
	return "%-24s %5.2fs %7d B %6.2f ms one-shot" % [
		label, float(frames) / float(ProceduralStreams.RATE), stream.data.size(),
		float(usec) / 1000.0]


## Absolute sample step across the loop point (first sample minus last sample).
func _stream_seam_jump(stream: AudioStreamWAV) -> float:
	var data := stream.data
	if data.size() < 4:
		return 0.0
	var first := float(data.decode_s16(0)) / 32767.0
	var last := float(data.decode_s16(data.size() - 2)) / 32767.0
	return absf(first - last)


## Largest neighbouring-sample step in the whole loop (debug report only).
func _stream_max_step(stream: AudioStreamWAV) -> float:
	var data := stream.data
	var previous := 0.0
	var worst := 0.0
	var offset := 0
	var size := data.size()
	while offset + 1 < size:
		var value := float(data.decode_s16(offset)) / 32767.0
		if offset > 0:
			var step := absf(value - previous)
			if step > worst:
				worst = step
		previous = value
		offset += 2
	return worst


func _build_players() -> void:
	# Headless boots on the Dummy audio driver. Buses and effects work there, but
	# an active playback is not released cleanly when the audio server shuts down
	# (Godot 4.7 reports the leftover AudioStreamPlayback objects as leaked), so
	# the voices are skipped: the self-check still builds every bus, stream and
	# piece of API state, it just cannot hear them. Windowed builds take the full
	# path below.
	if _headless:
		return
	_thunder = AudioStreamPlayer.new()
	_thunder.name = "RollingThunder"
	_thunder.bus = BUS_AMBIENT
	_thunder.stream = AmbientSynth.thunder()
	add_child(_thunder)
	_underwater_player = _make_ambient_player("UnderwaterBed", _underwater_stream, SILENT_DB)
	_surface_player = _make_ambient_player("SurfaceBed", _surface_stream, SURFACE_BED_DB)
	_rain_player = _make_ambient_player("StormRain", _rain_stream, SILENT_DB)
	_wind_player = _make_ambient_player("StormWind", _wind_stream, SILENT_DB)

	for i in UI_VOICES:
		var player := AudioStreamPlayer.new()
		player.name = "UiVoice%d" % i
		player.bus = BUS_UI
		add_child(player)
		_ui_players.append(player)

	for i in CREATURE_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "CreatureVoice%d" % i
		voice.bus = BUS_CREATURE
		voice.max_distance = 140.0
		voice.unit_size = 9.0
		voice.max_db = 3.0
		voice.panning_strength = 0.8
		add_child(voice)
		_creature_players.append(voice)

	for i in BUBBLE_VOICES:
		var bubble := AudioStreamPlayer.new()
		bubble.name = "BubbleVoice%d" % i
		bubble.bus = BUS_AMBIENT
		add_child(bubble)
		_bubble_players.append(bubble)


func thunder_after(delay: float, energy: float) -> void:
	if _thunder == null:
		return
	await get_tree().create_timer(delay, false).timeout
	if _weather_target < .34 or _depth_m > 28.:
		return
	_thunder.volume_db = -12. - 3. * delay - _mix_underwater * 8.
	_thunder.pitch_scale = .88 + energy * .17
	_thunder.play()


func _make_ambient_player(player_name: String, stream: AudioStreamWAV,
		volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = BUS_AMBIENT
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.play()
	return player


func _build_bubble_timer() -> void:
	_bubble_timer = Timer.new()
	_bubble_timer.name = "BubbleTimer"
	_bubble_timer.one_shot = true
	_bubble_timer.timeout.connect(_on_bubble_timer_timeout)
	add_child(_bubble_timer)


# ---------------------------------------------------------------------------
# Shutdown
# ---------------------------------------------------------------------------

## Release every active playback before the audio server goes away. Godot's
## active `AudioStreamPlayback` instances otherwise survive the scene-tree free
## and are reported as leaked objects on quit.
func _exit_tree() -> void:
	_stop_all_audio()


func _stop_all_audio() -> void:
	if _bubble_timer != null:
		_bubble_timer.stop()
	for player: AudioStreamPlayer in _ui_players:
		player.stop()
		player.stream = null
	for voice: AudioStreamPlayer3D in _creature_players:
		voice.stop()
		voice.stream = null
	for bubble: AudioStreamPlayer in _bubble_players:
		bubble.stop()
		bubble.stream = null
	for ambient: AudioStreamPlayer in [_underwater_player, _surface_player,
			_rain_player, _wind_player]:
		if ambient != null:
			ambient.stop()
			ambient.stream = null


# ---------------------------------------------------------------------------
# Runtime mixing
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _underwater_player == null:
		set_process(false)
		return
	var mix_blend := 1.0 - exp(-AMBIENT_BLEND_RATE * delta)
	var weather_blend := 1.0 - exp(-WEATHER_BLEND_RATE * delta)
	var next_mix := lerpf(_mix_underwater, 1.0 if _underwater else 0.0, mix_blend)
	var next_weather := lerpf(_weather_gain, _weather_target, weather_blend)
	var next_wind := lerpf(_wind_gain, _wind_target, weather_blend)
	var settled := absf(next_wind - _wind_gain) < 0.002 \
		and absf(next_mix - _mix_underwater) < 0.002 \
		and absf(next_weather - _weather_gain) < 0.002
	_mix_underwater = next_mix
	_weather_gain = next_weather
	_wind_gain = next_wind
	_apply_ambient_levels()
	if settled:
		_mix_underwater = 1.0 if _underwater else 0.0
		_weather_gain = _weather_target
		_wind_gain = _wind_target
		_apply_ambient_levels()
		set_process(false)


func _apply_ambient_levels() -> void:
	if _underwater_player == null:
		return
	var underwater_gain := maxf(_mix_underwater, 0.0001)
	_underwater_player.volume_db = linear_to_db(underwater_gain) + UNDERWATER_BED_DB
	var surface_gain := maxf(1.0 - 0.45 * _mix_underwater, 0.0001)
	_surface_player.volume_db = linear_to_db(surface_gain) + SURFACE_BED_DB
	var above := 1.0 - 0.94 * _mix_underwater
	var weather_gain := maxf(_weather_gain * above, 0.0001)
	_rain_player.volume_db = linear_to_db(weather_gain) + STORM_BED_DB
	_wind_player.volume_db = linear_to_db(maxf(_wind_gain * above, 0.0001)) + STORM_BED_DB - 1.5


func _refresh_filter(force: bool) -> void:
	if _filter == null:
		return
	if not force and absf(_depth_m - _filter_depth) < DEPTH_UPDATE_EPSILON \
			and _underwater == _filter_underwater:
		return
	_filter_depth = _depth_m
	_filter_underwater = _underwater
	_filter.apply(_depth_m, _underwater, _muffle_underwater)


# ---------------------------------------------------------------------------
# Bubbles
# ---------------------------------------------------------------------------

func _start_bubble_timer() -> void:
	if _bubble_timer == null:
		return
	_bubble_timer.stop()
	_schedule_bubble_timer()


func _stop_bubble_timer() -> void:
	if _bubble_timer != null:
		_bubble_timer.stop()


func _schedule_bubble_timer() -> void:
	if _bubble_timer == null:
		return
	_bubble_timer.wait_time = _rng.randf_range(BUBBLE_INTERVAL_MIN, BUBBLE_INTERVAL_MAX)
	_bubble_timer.start()


func _on_bubble_timer_timeout() -> void:
	if not _underwater:
		return
	_play_bubble(-16.0 + _rng.randf() * 6.0)
	_schedule_bubble_timer()


func _play_bubble_burst() -> void:
	_play_bubble(-10.0)
	_play_bubble(-14.0)
	_play_bubble(-17.0)


func _play_bubble(volume_db: float) -> void:
	if _bubble_players.is_empty() or _bubble_streams.is_empty():
		return
	var player := _bubble_players[_bubble_index]
	_bubble_index = (_bubble_index + 1) % _bubble_players.size()
	player.stream = _bubble_streams[_rng.randi_range(0, _bubble_streams.size() - 1)]
	player.volume_db = volume_db
	player.pitch_scale = _rng.randf_range(0.85, 1.25)
	player.play()


# ---------------------------------------------------------------------------
# Debug reporting (gated: debug builds only, with OW_AUDIO_DEBUG=1)
# ---------------------------------------------------------------------------

func _debug_enabled() -> bool:
	return OS.is_debug_build() and OS.get_environment("OW_AUDIO_DEBUG") == "1"


func _print_debug_report() -> void:
	print("[Audio] synthesis %.1f ms" % _synth_ms)
	for line: String in _synth_report:
		print("  " + line)
	print("[Audio] buses ambient=%d creature=%d ui=%d | voices ui=%d creature=%d bubble=%d ambient=%d" % [
		AudioServer.get_bus_index(BUS_AMBIENT), AudioServer.get_bus_index(BUS_CREATURE),
		AudioServer.get_bus_index(BUS_UI), _ui_players.size(), _creature_players.size(),
		_bubble_players.size(), _ambient_voice_count()])
	print("[Audio] filter %s" % _filter.debug_state())
	if _headless:
		print("[Audio] headless: players skipped (Dummy driver leaks active playbacks on quit)")


func _run_debug_selftest() -> void:
	print("[Audio] self-test begin")
	print("[Audio] self-test ui streams=%d bytes=%d bubbles=%d" % [
		_ui_streams.size(), _total_bytes(_ui_streams), _bubble_streams.size()])
	for sound: String in UI_SOUND_NAMES:
		var stream: AudioStreamWAV = _ui_streams.get(sound, null)
		if stream == null:
			print("  MISSING ui.%s" % sound)
		else:
			play_ui(sound)
	# Unknown names must be silent, not an error.
	play_ui("this_sound_does_not_exist")

	var mammal: AudioStreamWAV = _voices.get_call("mammalia")
	var crustacean: AudioStreamWAV = _voices.get_call("crustacea")
	var fish_call: AudioStreamWAV = _voices.get_call("osteichthyes")
	var jelly: AudioStreamWAV = _voices.get_call("cnidaria")
	print("  creature calls mammal=%d B crustacean=%d B fish=%d B jelly=%d B" % [
		mammal.data.size(), crustacean.data.size(), fish_call.data.size(), jelly.data.size()])
	print("  pitch by size: 20cm=%.2f 250cm=%.2f 1300cm=%.2f" % [
		_voices.pitch_for_size(20.0), _voices.pitch_for_size(250.0),
		_voices.pitch_for_size(1300.0)])
	for species: String in ["orca", "mantis_shrimp", "pufferfish", "moon_jelly", "whale_shark"]:
		play_creature(species, Vector3(6.0, 0.0, 0.0), -4.0)
	play_creature("not_a_species", Vector3.ZERO)

	# Weather / water-state / depth-filter state machine.
	set_weather_intensity(1.0, 1.0)
	set_underwater(true)
	for depth: float in [0.0, 20.0, 40.0, 80.0]:
		update_depth(depth)
		print("  depth %5.1f m -> %s" % [depth, _filter.debug_state()])
	print("[Audio] self-test underwater=%s ready=%s weather=%.2f mix=%.2f" % [
		is_underwater(), is_ready(), _weather_target, _mix_underwater])
	print("[Audio] self-test creature pools %s" % _voices.debug_summary())

	set_underwater(false)
	update_depth(0.0)
	set_weather_intensity(0.0, 0.0)


func _total_bytes(streams: Dictionary) -> int:
	var total := 0
	for key: Variant in streams.keys():
		var stream: AudioStreamWAV = streams[key]
		total += stream.data.size()
	return total


func _ambient_voice_count() -> int:
	var count := 0
	for player: AudioStreamPlayer in [_underwater_player, _surface_player,
			_rain_player, _wind_player]:
		if player != null:
			count += 1
	return count
