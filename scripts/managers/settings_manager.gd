extends Node
## Global user settings: quality tiers, volumes, accessibility, locale.
##
## Everything that the settings screen (M8) can change funnels through here.
## Values are persisted to `user://settings.cfg` and broadcast through signals so
## the renderer, audio and UI can react without polling.

signal settings_changed(key: String, value: Variant)
signal quality_changed(tier: int)

enum Quality { LOW = 0, MEDIUM = 1, HIGH = 2, ULTRA = 3 }

const SETTINGS_PATH := "user://settings.cfg"

const QUALITY_NAMES_ZH := ["低", "中", "高", "极高"]
const QUALITY_NAMES_EN := ["Low", "Medium", "High", "Ultra"]

## Quality tier -> renderer parameters consumed by the world systems.
const QUALITY_PRESETS := {
	Quality.LOW: {
		"ocean_resolution": 0.45,
		"cloud_steps": 48,
		"cloud_resolution": 32,
		"boids": 500,
		"instance_budget": 3000,
		"shadow_size": 1024,
		"volumetric_fog": false,
		"msaa": 0,
		"ssao": false,
		"ssil": false,
		"glow": true,
	},
	Quality.MEDIUM: {
		"ocean_resolution": 0.7,
		"cloud_steps": 64,
		"cloud_resolution": 48,
		"boids": 1000,
		"instance_budget": 6000,
		"shadow_size": 2048,
		"volumetric_fog": true,
		"msaa": 0,
		"ssao": true,
		"ssil": false,
		"glow": true,
	},
	Quality.HIGH: {
		"ocean_resolution": 1.0,
		"cloud_steps": 84,
		"cloud_resolution": 64,
		"boids": 2000,
		"instance_budget": 12000,
		"shadow_size": 4096,
		"volumetric_fog": true,
		"msaa": 0,
		"ssao": true,
		"ssil": false,
		"glow": true,
	},
	Quality.ULTRA: {
		"ocean_resolution": 1.35,
		"cloud_steps": 112,
		"cloud_resolution": 96,
		"boids": 20000,
		"instance_budget": 20000,
		"shadow_size": 8192,
		"volumetric_fog": true,
		"msaa": 1,
		"ssao": true,
		"ssil": true,
		"glow": true,
	},
}

const COLORBLIND_MODE_NAMES := [
	"关闭 / Off",
	"红绿色弱 (Deuteranopia)",
	"红色弱 (Protanopia)",
	"蓝黄色弱 (Tritanopia)",
]

var _values: Dictionary = {
	# ---- display -------------------------------------------------------------
	"fullscreen": false,
	"vsync": true,
	"resolution_scale": 1.0,
	"quality": Quality.HIGH,
	# ---- audio ---------------------------------------------------------------
	"master_volume": 0.85,
	"ambient_volume": 0.90,
	"creature_volume": 0.80,
	"ui_volume": 0.70,
	"music_volume": 0.52,
	"muffle_underwater": true,
	# ---- accessibility -------------------------------------------------------
	"colorblind_mode": 0,
	"ui_font_scale": 1.0,
	"ui_high_contrast": false,
	"subtitles": true,
	"motion_reduction": false,
	# ---- language ------------------------------------------------------------
	"locale": "zh",
	# ---- gameplay ------------------------------------------------------------
	"hud_visible": true,
	"scan_hold_time": 1.2,
	"perf_hud": false,
}

var _config := ConfigFile.new()
## Debounced persistence: sliders would otherwise write the config file on every
## mouse-move. 1 s after the last change is cheap and survives a window close.
var _isolated := false
var _save_dirty := false
var _save_delay := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_isolated = OS.get_environment("OW_ISOLATED") == "1" or not OS.get_environment("OW_SELFTEST").is_empty()
	if not _isolated:
		load_settings()
	apply_display_settings()
	apply_quality()


func _process(delta: float) -> void:
	if not _save_dirty:
		return
	_save_delay -= delta
	if _save_delay <= 0.0:
		save_settings()


# ---------------------------------------------------------------------------
# Generic accessors
# ---------------------------------------------------------------------------

func get_value(key: String, fallback: Variant = null) -> Variant:
	if _values.has(key):
		return _values[key]
	return fallback


func _normalize(key: String, value: Variant) -> Variant:
	match key:
		"quality":
			return clampi(int(value), Quality.LOW, Quality.ULTRA)
		"colorblind_mode":
			return clampi(int(value), 0, COLORBLIND_MODE_NAMES.size() - 1)
		"locale":
			return "en" if value == "en" else "zh"
		"resolution_scale":
			return clampf(float(value), 0.5, 2.0)
		"ui_font_scale":
			return clampf(float(value), 0.8, 1.6)
		"scan_hold_time":
			return clampf(float(value), 0.4, 3.0)
		"master_volume", "ambient_volume", "creature_volume", "ui_volume", "music_volume":
			return clampf(float(value), 0.0, 1.0)
	return value


func set_value(key: String, value: Variant) -> void:
	value = _normalize(key, value)
	if _values.has(key) and _values[key] == value:
		return
	_values[key] = value
	_mark_dirty()
	settings_changed.emit(key, value)
	match key:
		"quality":
			apply_quality()
			quality_changed.emit(int(value))
		"fullscreen", "vsync", "resolution_scale":
			apply_display_settings()


func _mark_dirty() -> void:
	_save_dirty = true
	_save_delay = 1.0


func get_quality() -> int:
	return int(_values["quality"])


func quality_preset() -> Dictionary:
	return QUALITY_PRESETS.get(get_quality(), QUALITY_PRESETS[Quality.HIGH])


func quality_preset_value(key: String, fallback: Variant = null) -> Variant:
	var preset := quality_preset()
	if preset.has(key):
		return preset[key]
	return fallback


func is_chinese() -> bool:
	return String(_values["locale"]) == "zh"


## Localised label lookup used by the UI: `tr2("zh text", "en text")`.
func tr2(zh: String, en: String) -> String:
	return zh if is_chinese() else en


# ---------------------------------------------------------------------------
# Applying settings to the engine
# ---------------------------------------------------------------------------

func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var wants_fullscreen := bool(_values["fullscreen"])
	var mode := DisplayServer.window_get_mode()
	if wants_fullscreen and mode == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not wants_fullscreen and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if bool(_values["vsync"]) else DisplayServer.VSYNC_DISABLED
	)
	var scale: float = clampf(float(_values["resolution_scale"]), 0.5, 2.0)
	# `scaling_3d_scale` is the *internal* render resolution factor: < 1.0 renders
	# fewer pixels and upscales (faster), > 1.0 supersamples (sharper, slower).
	# The old code passed `1.0 / scale`, which inverted the slider compared to the
	# hint text ("低于 1.0 会以较低内部分辨率渲染再放大").
	RenderingServer.viewport_set_scaling_3d_scale(get_viewport().get_viewport_rid(), scale)


func apply_quality() -> void:
	var preset := quality_preset()
	if DisplayServer.get_name() == "headless":
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	# FXAA is enabled globally. Reserve multisampled render targets for Ultra.
	viewport.msaa_3d = int(preset["msaa"])
	viewport.positional_shadow_atlas_size = int(int(preset["shadow_size"]) / 2)
	settings_changed.emit("render_quality_applied", preset)


func toggle_fullscreen() -> void:
	set_value("fullscreen", not bool(_values["fullscreen"]))


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func save_settings() -> void:
	if _isolated:
		_save_dirty = false
		return
	for key: String in _values.keys():
		_config.set_value("settings", key, _values[key])
	var err := _config.save(SETTINGS_PATH)
	if err != OK:
		_save_delay = 5.0
		push_warning("Could not save settings (error %d)" % err)
	else:
		_save_dirty = false


func load_settings() -> void:
	if _config.load(SETTINGS_PATH) != OK:
		return
	for key: String in _values.keys():
		if _config.has_section_key("settings", key):
			var stored: Variant = _config.get_value("settings", key)
			if typeof(stored) == typeof(_values[key]):
				_values[key] = _normalize(key, stored)
