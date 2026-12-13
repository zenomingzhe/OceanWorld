extends Node
## Registers every gameplay input action at startup and supports runtime rebinding.
##
## Input actions are intentionally *not* declared in `project.godot` so that the
## whole binding table lives in one place and can be remapped (and persisted) at
## runtime by the accessibility / settings screen (M8).

signal bindings_changed

const BINDINGS_PATH := "user://input_bindings.cfg"

## action -> { "keys": PackedInt32Array of physical keycodes, "mouse": Array[int], "deadzone": float }
const DEFAULTS := {
	"move_forward": {"keys": [KEY_W], "deadzone": 0.2},
	"move_back": {"keys": [KEY_S], "deadzone": 0.2},
	"move_left": {"keys": [KEY_A], "deadzone": 0.2},
	"move_right": {"keys": [KEY_D], "deadzone": 0.2},
	"ascend": {"keys": [KEY_SPACE], "deadzone": 0.2},
	"descend": {"keys": [KEY_C], "deadzone": 0.2},
	"sprint": {"keys": [KEY_SHIFT], "deadzone": 0.3},
	"guide_next": {"keys": [KEY_G], "deadzone": 0.5},
	"toggle_lens": {"keys": [KEY_Q], "deadzone": 0.5},
	"review_species": {"keys": [KEY_R], "deadzone": 0.5},
	"scan": {"keys": [KEY_E], "deadzone": 0.5},
	"toggle_codex": {"keys": [KEY_TAB], "deadzone": 0.5},
	"toggle_tasks": {"keys": [KEY_T], "deadzone": 0.5},
	"toggle_quiz": {"keys": [KEY_K], "deadzone": 0.5},
	"toggle_settings": {"keys": [KEY_ESCAPE], "deadzone": 0.5},
	"toggle_perf_hud": {"keys": [KEY_F3], "deadzone": 0.5},
	"toggle_flashlight": {"keys": [KEY_L], "deadzone": 0.5},
	"toggle_fullscreen": {"keys": [KEY_F11], "deadzone": 0.5},
	"toggle_help": {"keys": [KEY_H], "deadzone": 0.5},
	"visit_island": {"keys": [KEY_I], "deadzone": 0.5},
	"toggle_map": {"keys": [KEY_M], "deadzone": 0.5},
	"next_dive_site": {"keys": [KEY_F6], "deadzone": 0.5},
	"cycle_weather": {"keys": [KEY_B], "deadzone": 0.5},
}

## Human readable names used by the remapping UI. `[KEY_W]` etc. are resolved at runtime.
const ACTION_LABELS := {
	"move_forward": "前进 / Forward",
	"move_back": "后退 / Back",
	"move_left": "左移 / Strafe left",
	"move_right": "右移 / Strafe right",
	"ascend": "上浮 / Ascend",
	"descend": "下潜 / Descend",
	"sprint": "冲刺 / Sprint",
	"scan": "扫描 / Scan",
	"guide_next": "物种导览 / Guided visit",
	"toggle_lens": "观察镜 / Lens",
	"review_species": "随堂题 / Quick review",
	"toggle_codex": "图鉴 / Codex",
	"toggle_tasks": "任务 / Tasks",
	"toggle_quiz": "知识测验 / Quiz",
	"toggle_settings": "设置 / Settings",
	"toggle_perf_hud": "性能面板 / Perf HUD",
	"toggle_flashlight": "头灯 / Flashlight",
	"toggle_fullscreen": "全屏 / Fullscreen",
	"toggle_help": "帮助 / Help",
	"visit_island": "前往灯塔岛 / Visit island",
	"toggle_map": "切换海图范围 / Map range",
	"next_dive_site": "下一潜点 / Next dive site",
	"cycle_weather": "切换天气 / Cycle weather",
}

var _overrides: Dictionary = {}
## Suppress gameplay actions while a modal screen owns input.
var ui_modal := false
var _isolated := false


func _ready() -> void:
	_isolated = OS.get_environment("OW_ISOLATED") == "1" or not OS.get_environment("OW_SELFTEST").is_empty()
	if not _isolated:
		_load_overrides()
	apply_all()


## Recordings, tests and benchmarks never take the system pointer on a menu close.
func capture_pointer() -> void:
	if OS.get_environment("OW_CAPTURE").is_empty() and OS.get_environment("OW_BENCHMARK").is_empty() \
			and OS.get_environment("OW_EXPEDITION").is_empty() and OS.get_environment("OW_SELFTEST").is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Called by `main.gd` when the codex / settings screen opens or closes.
func set_ui_modal(blocked: bool) -> void:
	if ui_modal == blocked:
		return
	ui_modal = blocked
	if blocked:
		# Do not leave gameplay actions latched while the player types into a menu;
		# a held key must not keep driving the character after the menu closes.
		for action: String in ["move_forward", "move_back", "move_left", "move_right",
				"ascend", "descend", "sprint", "scan"]:
			Input.action_release(action)


## Register every action with the current (possibly user-overridden) events.
func apply_all() -> void:
	for action: String in DEFAULTS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, float(DEFAULTS[action]["deadzone"]))
		else:
			InputMap.action_erase_events(action)
		for keycode: int in _keys_for(action):
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)
	bindings_changed.emit()


func _keys_for(action: String) -> Array:
	if _overrides.has(action):
		var saved: Variant = _overrides[action]
		if saved is Array:
			return saved
	return DEFAULTS[action]["keys"]


## Rebind a single action to one physical key.
func rebind(action: String, keycode: Key) -> bool:
	if not DEFAULTS.has(action) or keycode == KEY_NONE:
		return false
	# Refuse duplicates so two actions never fight over one key.
	for other: String in DEFAULTS.keys():
		if other == action:
			continue
		if _keys_for(other).has(keycode):
			return false
	_overrides[action] = [keycode]
	apply_all()
	save()
	return true


func reset_to_defaults() -> void:
	_overrides.clear()
	apply_all()
	save()


func key_for(action: String) -> Key:
	var keys := _keys_for(action)
	return keys[0] if keys.size() > 0 else KEY_NONE


func key_label(action: String) -> String:
	var key := key_for(action)
	if key == KEY_NONE:
		return "—"
	return OS.get_keycode_string(key)


func _save_path() -> String:
	return BINDINGS_PATH


func save() -> void:
	if _isolated:
		return
	var config := ConfigFile.new()
	for action: String in _overrides.keys():
		config.set_value("bindings", action, _overrides[action])
	var err := config.save(_save_path())
	if err != OK:
		push_warning("Could not save key bindings (error %d)" % err)


func _load_overrides() -> void:
	var config := ConfigFile.new()
	if config.load(_save_path()) != OK:
		return
	if not config.has_section("bindings"):
		return
	for action: String in DEFAULTS.keys():
		if config.has_section_key("bindings", action):
			var value: Variant = config.get_value("bindings", action)
			if value is Array and not value.is_empty() and value.all(
					func(key: Variant) -> bool: return key is int and key > 0):
				_overrides[action] = value
