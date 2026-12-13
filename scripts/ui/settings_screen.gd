class_name SettingsScreen
extends CanvasLayer
## Settings, accessibility and credits.
##
## Everything here writes through `SettingsManager`, which persists to
## `user://settings.cfg`. Accessibility is not cosmetic: every IUCN badge also
## prints its textual category, so colour is never the only carrier of meaning.

signal closed
signal opened
signal ui_restyle_requested

enum Page { GRAPHICS, AUDIO, ACCESSIBILITY, CONTROLS, CREDITS }

var _theme: Theme
var _root: Control
var _page_host: Control
var _tab_buttons: Dictionary = {}
var _page := Page.GRAPHICS
var _is_open := false
var _listening_action := ""
var _control_rows: Dictionary = {}
var _control_status: Label = null


func _ready() -> void:
	layer = 25
	# The settings screen must stay interactive while the SceneTree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = UITheme.make_theme()
	_build_shell()
	visible = false


func _build_shell() -> void:
	_tab_buttons.clear()
	_root = Control.new()
	_root.name = "SettingsRoot"
	_root.theme = _theme
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_root.add_child(UITheme.backdrop(0.995))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	_root.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	title_box.add_child(UITheme.label(SettingsManager.tr2("设置 · Settings", "Settings · 设置"),
		UITheme.FONT_TITLE, UITheme.TEXT, true))
	title_box.add_child(UITheme.label(SettingsManager.tr2(
		"画质 / 音频 / 无障碍 / 操作 / 鸣谢",
		"Graphics / Audio / Accessibility / Controls / Credits"),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM))
	header.add_child(UITheme.button(SettingsManager.tr2("退出游戏", "Quit game"), quit_game, 110))
	header.add_child(UITheme.button(SettingsManager.tr2("关闭 (Esc)", "Close (Esc)"), close, 120))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	for entry: Array in [
		[Page.GRAPHICS, SettingsManager.tr2("画质", "Graphics")],
		[Page.AUDIO, SettingsManager.tr2("音频", "Audio")],
		[Page.ACCESSIBILITY, SettingsManager.tr2("无障碍", "Accessibility")],
		[Page.CONTROLS, SettingsManager.tr2("操作", "Controls")],
		[Page.CREDITS, SettingsManager.tr2("鸣谢", "Credits")],
	]:
		var button := UITheme.button(String(entry[1]),
			func() -> void: set_page(int(entry[0])), 110)
		button.custom_minimum_size.y = 34
		tabs.add_child(button)
		_tab_buttons[int(entry[0])] = button
	column.add_child(UITheme.hsep())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_page_host = VBoxContainer.new()
	_page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_host.add_theme_constant_override("separation", 10)
	scroll.add_child(_page_host)


func open(page: Page = Page.GRAPHICS) -> void:
	_is_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_page(page)
	opened.emit()


func close() -> void:
	_is_open = false
	visible = false
	_listening_action = ""
	InputBindings.capture_pointer()
	# Persist now instead of only through the explicit "退出游戏" button, so a
	# window close (or a crash right after changing a setting) keeps the change.
	if SettingsManager != null:
		SettingsManager.save_settings()
	closed.emit()


## Rebuild with the new theme (font scale / colour-vision / high-contrast changes).
func restyle() -> void:
	if _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null
	_theme = UITheme.make_theme()
	_build_shell()
	if _is_open:
		set_page(_page)


func is_open() -> bool:
	return _is_open


## Leave the game cleanly: persist settings and codex progress first.
func quit_game() -> void:
	if SettingsManager != null:
		SettingsManager.save_settings()
	if LearningSystem != null:
		LearningSystem.save_game()
	get_tree().quit()


func set_page(page: Page) -> void:
	_page = page
	for key: int in _tab_buttons.keys():
		(_tab_buttons[key] as Button).add_theme_color_override("font_color",
			UITheme.accent_color() if key == page else UITheme.dim_text_color())
	for child in _page_host.get_children():
		_page_host.remove_child(child)
		child.queue_free()
	_control_rows.clear()
	_control_status = null
	match page:
		Page.GRAPHICS:
			_build_graphics()
		Page.AUDIO:
			_build_audio()
		Page.ACCESSIBILITY:
			_build_accessibility()
		Page.CONTROLS:
			_build_controls()
		Page.CREDITS:
			_build_credits()


# ---------------------------------------------------------------------------
# Small widget helpers
# ---------------------------------------------------------------------------

func _row(label_text: String, control: Control, hint: String = "") -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	row.add_child(line)
	var label := UITheme.label(label_text, UITheme.FONT_BODY, UITheme.text_color())
	label.custom_minimum_size = Vector2(220, 0)
	line.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = 30
	line.add_child(control)
	# Numeric read-out next to sliders: the accessibility/volume sliders had no
	# visible value at all (VISUAL_QA S15).
	if control is HSlider:
		var slider := control as HSlider
		var value_label := UITheme.label(_format_slider_value(slider.value),
			UITheme.FONT_SMALL, UITheme.TEXT)
		value_label.custom_minimum_size = Vector2(64, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value_label)
		slider.value_changed.connect(func(value: float) -> void:
			value_label.text = _format_slider_value(value))
	if not hint.is_empty():
		# TEXT_FAINT on a near-black backdrop measured well under 3:1; use the
		# brighter secondary text colour and a slightly larger size (QA-13/V20).
		var hint_label := UITheme.label(hint, UITheme.FONT_SMALL, UITheme.dim_text_color())
		hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(hint_label)
	row.add_child(UITheme.hsep())
	return row


func _dropdown(options: Array, selected: int, callback: Callable) -> OptionButton:
	var node := OptionButton.new()
	node.focus_mode = Control.FOCUS_NONE
	for option: Variant in options:
		node.add_item(String(option))
	node.selected = clampi(selected, 0, maxi(0, options.size() - 1))
	node.item_selected.connect(callback)
	return node


func _slider(minimum: float, maximum: float, step: float, value: float,
		callback: Callable) -> HSlider:
	var node := HSlider.new()
	node.min_value = minimum
	node.max_value = maximum
	node.step = step
	node.value = value
	node.custom_minimum_size = Vector2(260, 24)
	node.value_changed.connect(callback)
	return node


func _checkbox(checked: bool, callback: Callable) -> CheckButton:
	var node := CheckButton.new()
	node.button_pressed = checked
	node.focus_mode = Control.FOCUS_NONE
	node.toggled.connect(callback)
	return node


func _section(title: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(UITheme.spacer(6))
	box.add_child(UITheme.label(title, UITheme.FONT_HEADING, UITheme.accent_color(), true))
	return box


func _format_slider_value(value: float) -> String:
	if absf(value - roundf(value)) < 0.001:
		return "%d" % int(roundf(value))
	return "%.2f" % value


# ---------------------------------------------------------------------------
# Pages
# ---------------------------------------------------------------------------

func _build_graphics() -> void:
	var quality := int(SettingsManager.get_value("quality", SettingsManager.Quality.HIGH))
	_page_host.add_child(_section("画质 Quality"))
	_page_host.add_child(_row("画质档位 Quality tier",
		_dropdown(["低 Low", "中 Medium", "高 High", "极高 Ultra"], quality,
			func(index: int) -> void: SettingsManager.set_value("quality", index)),
		SettingsManager.tr2("切换档位会调整海面细节、云层、鱼群显示数量、体积雾和抗锯齿。",
			"Adjusts ocean detail, clouds, visible marine life, volumetric fog and anti-aliasing.")))

	var scale_value := float(SettingsManager.get_value("resolution_scale", 1.0))
	_page_host.add_child(_row("渲染分辨率 Scale",
		_slider(0.5, 2.0, 0.05, scale_value,
			func(value: float) -> void: SettingsManager.set_value("resolution_scale", value)),
		"低于 1.0 会以较低内部分辨率渲染再放大，用于低端显卡。"))

	_page_host.add_child(_row("全屏 Fullscreen",
		_checkbox(bool(SettingsManager.get_value("fullscreen", false)),
			func(pressed: bool) -> void: SettingsManager.set_value("fullscreen", pressed))))
	_page_host.add_child(_row("垂直同步 VSync",
		_checkbox(bool(SettingsManager.get_value("vsync", true)),
			func(pressed: bool) -> void: SettingsManager.set_value("vsync", pressed))))

	_page_host.add_child(_section("界面语言 Language"))
	_page_host.add_child(_row("语言",
		_dropdown(["中文 Chinese", "English"], 0 if SettingsManager.is_chinese() else 1,
			func(index: int) -> void:
				SettingsManager.set_value("locale", "zh" if index == 0 else "en")
				ui_restyle_requested.emit()),
		"物种名称、知识卡与界面文案会随语言切换（知识数据本身保留中英双字段）。"))


func _build_audio() -> void:
	_page_host.add_child(_section("音量 Volume"))
	for entry: Array in [
		["master_volume", "主音量 Master"],
		["music_volume", "配乐 Music"],
		["ambient_volume", "环境音 Ambience"],
		["creature_volume", "生物音 Creatures"],
		["ui_volume", "界面音 UI"],
	]:
		var key := String(entry[0])
		_page_host.add_child(_row(String(entry[1]),
			_slider(0.0, 1.0, 0.01, float(SettingsManager.get_value(key, 0.8)),
				func(value: float) -> void: SettingsManager.set_value(key, value))))
	_page_host.add_child(_row("水下低通滤波 Underwater muffle",
		_checkbox(bool(SettingsManager.get_value("muffle_underwater", true)),
			func(pressed: bool) -> void: SettingsManager.set_value("muffle_underwater", pressed)),
		"潜入水下时按深度衰减高频，模拟水体对声音的吸收。"))


func _build_accessibility() -> void:
	_page_host.add_child(_section("无障碍 Accessibility"))
	var colorblind := int(SettingsManager.get_value("colorblind_mode", 0))
	_page_host.add_child(_row("色盲配色 Colour-vision mode",
		_dropdown(SettingsManager.COLORBLIND_MODE_NAMES, colorblind,
			func(index: int) -> void:
				SettingsManager.set_value("colorblind_mode", index)
				ui_restyle_requested.emit()),
		"所有 IUCN 等级同时以文字标注，颜色不是唯一的信息载体。"))

	_page_host.add_child(_row("界面字号 Font scale",
		_slider(0.8, 1.6, 0.05, float(SettingsManager.get_value("ui_font_scale", 1.0)),
			func(value: float) -> void:
				SettingsManager.set_value("ui_font_scale", value)
				ui_restyle_requested.emit()),
		"0.8× – 1.6×，立即生效。"))

	_page_host.add_child(_row("高对比度 High contrast",
		_checkbox(bool(SettingsManager.get_value("ui_high_contrast", false)),
			func(pressed: bool) -> void:
				SettingsManager.set_value("ui_high_contrast", pressed)
				ui_restyle_requested.emit())))
	_page_host.add_child(_row("字幕 Subtitles",
		_checkbox(bool(SettingsManager.get_value("subtitles", true)),
			func(pressed: bool) -> void: SettingsManager.set_value("subtitles", pressed)),
		"为生物发声与关键事件显示文字提示。"))
	_page_host.add_child(_row("减少动态效果 Reduce motion",
		_checkbox(bool(SettingsManager.get_value("motion_reduction", false)),
			func(pressed: bool) -> void:
				SettingsManager.set_value("motion_reduction", pressed)
				if underwater_effect != null:
					underwater_effect.set_reduced_motion(pressed)),
		"关闭水下折射摆动与色散，缓解晕动症。"))
	_page_host.add_child(_row("HUD 显示 HUD",
		_checkbox(bool(SettingsManager.get_value("hud_visible", true)),
			func(pressed: bool) -> void:
				SettingsManager.set_value("hud_visible", pressed)
				if hud != null:
					hud.set_hud_visible(pressed))))
	_page_host.add_child(_row("记录所需时间 Scan duration",
		_slider(0.4, 3.0, 0.1, float(SettingsManager.get_value("scan_hold_time", 1.2)),
			func(value: float) -> void: SettingsManager.set_value("scan_hold_time", value)),
		"降低到 0.4 s 可以更快地搜集图鉴，适合低视力或儿童玩家。"))


var hud: Node = null
var underwater_effect: Node = null
var player: Node = null


func bind_world(p_hud: Node, p_effect: Node, p_player: Node) -> void:
	hud = p_hud
	underwater_effect = p_effect
	player = p_player


func _build_controls() -> void:
	_page_host.add_child(_section(SettingsManager.tr2("按键绑定", "Key bindings")))
	_page_host.add_child(UITheme.label(SettingsManager.tr2(
		"点击按钮后按下任意键完成重绑定；Esc 取消。绑定保存在 user://input_bindings.cfg。",
		"Click a button then press any key to rebind; Esc cancels. Bindings are saved to user://input_bindings.cfg."),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM))
	_control_status = UITheme.label("", UITheme.FONT_SMALL, UITheme.AMBER)
	_control_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page_host.add_child(_control_status)
	for action: String in InputBindings.DEFAULTS.keys():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var label := UITheme.label(String(InputBindings.ACTION_LABELS.get(action, action)),
			UITheme.FONT_SMALL, UITheme.text_color())
		label.custom_minimum_size = Vector2(260, 0)
		row.add_child(label)
		var button := UITheme.button(InputBindings.key_label(action),
			func() -> void: _begin_rebind(action), 140)
		row.add_child(button)
		_control_rows[action] = button
		_page_host.add_child(row)
	_page_host.add_child(UITheme.spacer(8))
	_page_host.add_child(UITheme.button(SettingsManager.tr2(
			"恢复默认", "Reset to defaults"),
		func() -> void:
			InputBindings.reset_to_defaults()
			_refresh_control_labels()
			_set_control_status(SettingsManager.tr2("已恢复默认按键绑定。",
				"Default bindings restored."), false)))


func _begin_rebind(action: String) -> void:
	_listening_action = action
	var button: Button = _control_rows.get(action)
	if button != null:
		button.text = SettingsManager.tr2("按下按键…", "Press a key…")
	_set_control_status(SettingsManager.tr2("按下任意键完成重绑定；Esc 取消。",
		"Press any key to rebind, Esc to cancel."), false)


func _set_control_status(text: String, is_error: bool) -> void:
	if _control_status == null:
		return
	_control_status.text = text
	_control_status.add_theme_color_override("font_color",
		UITheme.error_color() if is_error else UITheme.ACCENT)


func _refresh_control_labels() -> void:
	for action: String in _control_rows.keys():
		var button: Button = _control_rows[action]
		if button != null:
			button.text = InputBindings.key_label(action)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if _listening_action.is_empty():
		# The SceneTree is paused while this screen is open, so main.gd cannot catch
		# Esc/Tab: close the settings screen here.
		if event.is_action_pressed("toggle_settings") or event.is_action_pressed("toggle_codex"):
			close()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
		_listening_action = ""
		_refresh_control_labels()
		_set_control_status(SettingsManager.tr2("已取消重绑定。", "Rebind cancelled."), false)
		get_viewport().set_input_as_handled()
		return
	# Save the *physical* key, matching how `InputBindings.apply_all()` registers it.
	# Reading `keycode` here stored the layout character, so on non-QWERTY layouts
	# the saved binding pointed at a different physical key than the player pressed.
	var physical := key_event.physical_keycode
	if physical == KEY_NONE:
		physical = key_event.keycode
	var accepted := InputBindings.rebind(_listening_action, physical)
	if accepted:
		_set_control_status(SettingsManager.tr2("已绑定 %s → %s。", "Bound %s → %s.")
			% [String(InputBindings.ACTION_LABELS.get(_listening_action, _listening_action)),
				InputBindings.key_label(_listening_action)], false)
	else:
		# Rebind failures used to go to the console only; tell the player (R-14/U-16).
		_set_control_status(SettingsManager.tr2(
			"重绑定失败：该键已被其他动作占用，或按键无效。",
			"Rebind failed: that key is already used by another action."), true)
	_listening_action = ""
	_refresh_control_labels()
	get_viewport().set_input_as_handled()


func _build_credits() -> void:
	_page_host.add_child(_section("鸣谢与资产来源 Credits"))
	_page_host.add_child(UITheme.label(
		"模型由 Blender 与 Godot 程序生成。地表与树皮纹理来自 Poly Haven（CC0）。\n"
		+ "原创配乐《潮汐记忆》随环境混音。资料库含非商业授权数据，详见 CREDITS.md。",
		UITheme.FONT_SMALL, UITheme.text_color()))
	_page_host.add_child(UITheme.hsep())

	for section: Dictionary in [
		{
			"title": "引擎 / 工具",
			"lines": [
				"Godot Engine 4.8 stable — MIT License — godotengine.org",
				"Blender 5.3.1 — GPL-2.0-or-later，仅用于离线生成资产，不随产品分发",
				"Godot 默认主题字体 Open Sans — Apache License 2.0（引擎内置）",
				"CJK 字形回退使用操作系统字体（Microsoft YaHei 等），不随项目分发字体文件",
			],
		},
		{
			"title": "知识数据来源",
			"lines": [
				"WoRMS — World Register of Marine Species（分类学）marinespecies.org",
				"IUCN Red List of Threatened Species（保护等级）iucnredlist.org",
				"FishBase 2024.07（鱼类资料）fishbase.se · CC BY-NC",
				"SeaLifeBase 2024.07（非鱼类资料）sealifebase.org · CC BY-NC",
				"OBIS — Ocean Biodiversity Information System（分布）obis.org",
			],
		},
		{
			"title": "资产清单",
			"lines": [
				"1,000 套动物网格，其中 769 套带骨骼。另有 12 种海岸植物",
				"12 处目的地与 15 套环境模型，包括珊瑚、海藻、海草、岩石、热液喷口和沉船",
				"植物资料参考佛罗里达大学 IFAS 与佛罗里达州环境保护厅",
			],
		},
		{
			"title": "数据准确性声明",
			"lines": [
				"学名和分类参考 WoRMS、FishBase 和 SeaLifeBase。模型、分布和行为均有简化。",
				"每条物种数据在 data/species/<id>.json 的 sources 字段标注来源。",
				"保护等级中的 DD 为数据缺乏，NE 为未评估，NA 表示本条尚未核实。",
				"详细来源清单见 docs/SOURCES.md、docs/OUTER_REEFS.md 和 CREDITS.md。",
			],
		},
	]:
		_page_host.add_child(UITheme.spacer(6))
		_page_host.add_child(UITheme.label(String(section["title"]), UITheme.FONT_BODY,
			UITheme.accent_color(), true))
		for line: Variant in section["lines"]:
			var label := UITheme.label("· " + String(line), UITheme.FONT_SMALL, UITheme.dim_text_color())
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_page_host.add_child(label)
	_page_host.add_child(UITheme.spacer(10))
	_page_host.add_child(UITheme.label(
		"本原型用于教育演示，不作为任何物种保护决策的依据。",
		UITheme.FONT_SMALL, UITheme.TEXT_FAINT))
