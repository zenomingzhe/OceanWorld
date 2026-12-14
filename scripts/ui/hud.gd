extends CanvasLayer
## In-world HUD: reticle + scan ring, depth/biome readout, codex progress, toasts,
## the knowledge card that pops on first discovery, and the F3 performance panel.

const TOAST_LIFETIME := 3.6
const CARD_LIFETIME := 12.0
const HabitatIndex := preload("res://scripts/world/habitat_index.gd")
var _overlay: Control
var guided := false
var seeking := ""
var search_target := Vector3.INF
var last_observation := ""
const WORLD_INFO_INTERVAL := 0.15

var player: Node = null
var perception: Node = null
var terrain: Node = null
var ocean: Node = null

var _reticle: ScanReticle
var _root: Control
var _target_panel: PanelContainer
var _target_name: Label
var _target_meta: Label
var _target_hint: Label
var _depth_label: Label
var _biome_label: Label
var _clock_label: Label
var _lamp_label: Label
const SeaChart := preload("res://scripts/ui/sea_chart.gd")
var chart: SeaChart
var _progress_label: Label
var _progress_bar: ProgressBar
var _warning_label: Label
var _toast_box: VBoxContainer
var _card_panel: PanelContainer
var _card_body: VBoxContainer
var _card_timer := 0.0
var _perf_panel: PanelContainer
var _perf_label: Label
var _help_panel: PanelContainer
var _hint_bar: PanelContainer
var _hint_label: Label
var _default_hint := ""
var _hint_place := -1
var _subtitle_panel: PanelContainer
var _subtitle_label: Label
var _subtitle_timer := 0.0
var _scan_active := false
var _scan_down := false
var _scan_flash := 0.0
var _world_info_timer := 0.0
var _modal_open := false
var _theme: Theme


func _ready() -> void:
	layer = 10
	_theme = UITheme.make_theme()
	_build()
	LearningSystem.species_discovered.connect(_on_species_discovered)
	LearningSystem.species_observed.connect(_on_species_observed)
	LearningSystem.task_completed.connect(_on_task_completed)
	LearningSystem.tasks_changed.connect(_refresh_progress)
	LearningSystem.save_warning.connect(_on_save_warning)
	InputBindings.bindings_changed.connect(restyle)
	SettingsManager.quality_changed.connect(func(_tier: int) -> void: _refresh_progress())
	# The save is loaded before the HUD exists; surface any recovery warning that
	# was raised during boot instead of swallowing it.
	if not LearningSystem.last_save_warning.is_empty():
		_on_save_warning(LearningSystem.last_save_warning)
	if CreatureDatabase.load_failed:
		_on_save_warning(SettingsManager.tr2(
			"数据校验发现 %d 个问题（详见 user://data_validation_report.txt），部分内容可能缺失。"
				% CreatureDatabase.validation_errors.size(),
			"Data validation reported %d issue(s) — see user://data_validation_report.txt."
				% CreatureDatabase.validation_errors.size()))


func setup(p_player: Node, p_perception: Node, p_terrain: Node, p_ocean: Node) -> void:
	player = p_player
	perception = p_perception
	_overlay.tracker = perception
	terrain = p_terrain
	ocean = p_ocean
	chart.bind(player, terrain)
	_refresh_progress()


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "HUDRoot"
	_root.theme = _theme
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_overlay = preload("res://scripts/ui/survey_overlay.gd").new()
	_overlay.tracker = perception
	_root.add_child(_overlay)
	_reticle = ScanReticle.new()
	_reticle.name = "ScanReticle"
	_root.add_child(_reticle)

	_build_world_info()
	_build_target_panel()
	# The label object was just recreated: forget the cached override colour.
	_build_progress()
	var was_overview := is_instance_valid(chart) and chart.overview
	chart = SeaChart.new()
	chart.overview = was_overview
	_root.add_child(chart)
	if terrain != null:
		chart.bind(player, terrain)
	_build_hint_bar()
	_build_toasts()
	_build_card()
	_build_perf_panel()
	_build_help_panel()
	_build_subtitles()
	_overlay.panels.assign([chart, _target_panel, _card_panel, _help_panel])
	_root.visible = _hud_enabled and not _modal_open


## Subtitles used to be a completely dead settings toggle (S-06). Key events and
## creature calls now print a short line here when the toggle is on.
func _build_subtitles() -> void:
	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.name = "Subtitles"
	_subtitle_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle_panel.position = Vector2(-330, -150)
	_subtitle_panel.custom_minimum_size = Vector2(660, 0)
	_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.visible = false
	_subtitle_panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.02, 0.06, 0.08, 0.86), UITheme.OUTLINE, 8))
	_subtitle_label = UITheme.label("", UITheme.FONT_BODY, UITheme.TEXT)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_panel.add_child(_subtitle_label)
	_root.add_child(_subtitle_panel)


func _show_subtitle(text: String) -> void:
	if not bool(SettingsManager.get_value("subtitles", true)):
		return
	if _subtitle_label == null or text.is_empty():
		return
	_subtitle_label.text = text
	_subtitle_panel.visible = true
	_subtitle_timer = 3.2


func _build_world_info() -> void:
	var panel := PanelContainer.new()
	panel.name = "WorldInfo"
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(24, 20)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.043, 0.117, 0.157, 0.72), Color(0, 0, 0, 0), 8))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	_depth_label = UITheme.label(SettingsManager.tr2("深度 0.0 m", "Depth 0.0 m"),
		19, UITheme.TEXT, true)
	_biome_label = UITheme.label(SettingsManager.tr2("生境 —", "Biome —"),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	_clock_label = UITheme.label("07:00 · ", UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	box.add_child(_depth_label)
	box.add_child(_biome_label)
	box.add_child(_clock_label)
	_lamp_label = UITheme.label("", UITheme.FONT_SMALL, UITheme.TEXT_DIM, true)
	box.add_child(_lamp_label)
	_root.add_child(panel)


func _build_target_panel() -> void:
	_target_panel = PanelContainer.new()
	_target_panel.name = "TargetPanel"
	_target_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_target_panel.position = Vector2(-390, -80)
	_target_panel.custom_minimum_size = Vector2(360, 0)
	_target_panel.visible = false
	_target_panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color("#081923d9"), Color("#95bfbf42"), 7))
	_target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_target_panel.add_child(box)
	_target_name = UITheme.label("", UITheme.FONT_HEADING, UITheme.ACCENT, true)
	_target_meta = UITheme.label("", UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	_target_hint = UITheme.label("", UITheme.FONT_SMALL, UITheme.AMBER)
	for label in [_target_name, _target_meta, _target_hint]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 318
	_target_hint.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	_target_meta.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	box.add_child(_target_name)
	box.add_child(_target_meta)
	box.add_child(UITheme.hsep())
	box.add_child(_target_hint)
	_root.add_child(_target_panel)


func _build_progress() -> void:
	var panel := PanelContainer.new()
	panel.name = "CodexProgress"
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-626, 20)
	panel.size.x = 345
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(345, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.043, 0.117, 0.157, 0.72), Color(0, 0, 0, 0), 8))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	_progress_label = UITheme.label(SettingsManager.tr2("图鉴 0 / 0", "Codex 0 / 0"),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(196, 7)
	_progress_bar.show_percentage = false
	_progress_bar.max_value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = UITheme.ACCENT
	fill.set_corner_radius_all(3)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#0b2a33")
	bg.set_corner_radius_all(3)
	_progress_bar.add_theme_stylebox_override("fill", fill)
	_progress_bar.add_theme_stylebox_override("background", bg)
	box.add_child(_progress_label)
	box.add_child(_progress_bar)
	# Persistent data/save warning line (validation problems, recovered save…).
	_warning_label = UITheme.label("", UITheme.FONT_TINY, UITheme.AMBER)
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_label.custom_minimum_size = Vector2(196, 0)
	_warning_label.visible = false
	box.add_child(_warning_label)
	_root.add_child(panel)


func _build_hint_bar() -> void:
	_hint_bar = PanelContainer.new()
	_hint_bar.name = "KeyHints"
	_hint_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint_bar.position = Vector2(20, -52)
	_hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Darker, more opaque backing plus a brighter text colour: the old 66 % panel
	# with TEXT_FAINT (#5c7b89) measured ~2.4:1 contrast and was unreadable.
	_hint_bar.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.031, 0.086, 0.118, 0.88), Color(0, 0, 0, 0), 8))
	var hint := UITheme.label(SettingsManager.tr2(
		"WASD 移动    %s 任务    %s 附近生物    %s 图鉴与潜点    %s 帮助",
		"WASD Move    %s Tasks    %s Nearby    %s Codex & sites    %s Help") % [
			InputBindings.key_label("toggle_tasks"), InputBindings.key_label("guide_next"),
			InputBindings.key_label("toggle_codex"),
			InputBindings.key_label("toggle_help")], UITheme.FONT_BODY, UITheme.TEXT)
	_hint_place = -1
	_hint_label = hint
	_default_hint = hint.text
	_hint_bar.add_child(hint)
	_root.add_child(_hint_bar)


func _search_hint() -> void:
	_hint_place = -1
	var name_text := CreatureDatabase.display_name(seeking)
	if not search_target.is_finite():
		_hint_label.text = SettingsManager.tr2("%s 暂未出没    Ctrl+%s 结束寻找", "%s inactive    Ctrl+%s End search") % [
			name_text, InputBindings.key_label("guide_next")]
		return
	# Another member of the same species may already be under the reticle.
	var matched: bool = perception.target_species_id() == seeking
	var target: Vector3 = perception.current_target.position if matched else search_target
	var offset: Vector3 = target - player.camera.global_position
	var view: Vector3 = player.camera.global_basis.inverse() * offset.normalized()
	var angle := atan2(view.x, -view.z)
	var bearing := SettingsManager.tr2("前方", "Ahead")
	if absf(angle) > 2.55:
		bearing = SettingsManager.tr2("身后", "Behind")
	elif absf(angle) > .11:
		bearing = SettingsManager.tr2("右", "Right") if angle > 0 else SettingsManager.tr2("左", "Left")
	if absf(view.y) > .10 and absf(angle) < 1.5:
		if absf(angle) <= .11:
			bearing = SettingsManager.tr2("上方", "Up") if view.y > 0 else SettingsManager.tr2("下方", "Down")
		else:
			bearing += SettingsManager.tr2("上方", " / up") if view.y > 0 else SettingsManager.tr2("下方", " / down")
	var guide_key := InputBindings.key_label("guide_next")
	var action := SettingsManager.tr2("%s 原地对准", "%s Aim here") % guide_key
	if matched:
		action = SettingsManager.tr2("%s 记录", "%s Record") % InputBindings.key_label("scan")
	_hint_label.text = SettingsManager.tr2("%s   %s %.1f m    %s    %s+%s 返回观察点    Ctrl+%s 结束寻找",
		"%s   %s %.1f m    %s    %s+%s Return    Ctrl+%s Cancel") % [
		name_text, bearing, offset.length(), action, InputBindings.key_label("sprint"), guide_key, guide_key]


func _tower_hint() -> void:
	var place := 2 if player.on_gallery else (1 if player.near_tower() else 0)
	if _hint_place == place:
		return
	_hint_place = place
	var key := InputBindings.key_label("visit_island")
	if place == 2:
		_hint_label.text = SettingsManager.tr2("灯塔观景台    A / D 沿栏杆移动    %s 下楼",
			"Lantern gallery    A / D Walk around    %s Descend") % key
	elif place == 1:
		_hint_label.text = SettingsManager.tr2("%s 登上灯塔观景台", "%s Climb to the gallery") % key
	else:
		_hint_label.text = _default_hint


func _build_toasts() -> void:
	_toast_box = VBoxContainer.new()
	_toast_box.name = "Toasts"
	_toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_box.position = Vector2(-200, 22)
	_toast_box.custom_minimum_size = Vector2(400, 0)
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.add_theme_constant_override("separation", 6)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_box)


func _build_card() -> void:
	_card_panel = PanelContainer.new()
	_card_panel.name = "KnowledgeCard"
	# Bottom-left rather than centre-left: a 9 s card parked on the horizon blocked
	# the view while scanning. Also shorter now (CARD_LIFETIME).
	_card_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_card_panel.position = Vector2(22, -315)
	_card_panel.custom_minimum_size = Vector2(540, 0)
	_card_panel.visible = false
	_card_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_body = VBoxContainer.new()
	_card_body.add_theme_constant_override("separation", 6)
	_card_panel.add_child(_card_body)
	_root.add_child(_card_panel)


func _build_perf_panel() -> void:
	_perf_panel = PanelContainer.new()
	_perf_panel.name = "PerfPanel"
	_perf_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_perf_panel.position = Vector2(-300, -220)
	_perf_panel.custom_minimum_size = Vector2(276, 0)
	_perf_panel.visible = false
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.02, 0.06, 0.08, 0.85), UITheme.OUTLINE, 8))
	_perf_label = UITheme.label("", UITheme.FONT_TINY, UITheme.ACCENT)
	_perf_label.add_theme_font_override("font", UITheme.regular_font())
	_perf_panel.add_child(_perf_label)
	_root.add_child(_perf_panel)


func _build_help_panel() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.position = Vector2(-300, -220)
	_help_panel.custom_minimum_size = Vector2(600, 0)
	_help_panel.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_help_panel.add_child(box)
	box.add_child(UITheme.heading(SettingsManager.tr2("帮助 / Help", "Help / 帮助")))
	box.add_child(UITheme.label(
		SettingsManager.tr2(
			"第一次潜水？按 %s 打开任务，选择「初次接触」旁的观察按钮。\n对准生物，按一次 %s，等进度环走完。按 %s 看模型和答题。",
			"Press %s for Tasks and choose First Contact.\nAim and tap %s. Once the ring fills, press %s to review.")
			% [InputBindings.key_label("toggle_tasks"),InputBindings.key_label("scan"),InputBindings.key_label("review_species")],
		UITheme.FONT_SMALL, UITheme.TEXT_DIM))
	box.add_child(UITheme.hsep())
	var lines: Array[String] = [
		SettingsManager.tr2("W A S D — 游动或步行", "W A S D — swim or walk"),
		SettingsManager.tr2("Space — 上浮      C — 下潜", "Space — ascend      C — descend"),
		SettingsManager.tr2("Shift — 冲刺     %s — 下一潜点", "Shift — sprint     %s — next dive site")
			% InputBindings.key_label("next_dive_site"),
		SettingsManager.tr2("%s — 前往灯塔岛    %s — 切换小地图范围", "%s — Lighthouse Island    %s — map range")
			% [InputBindings.key_label("visit_island"), InputBindings.key_label("toggle_map")],
		SettingsManager.tr2("%s 导览    %s 观察镜    左键或 %s 记录    %s 随堂题", "%s tour    %s lens    Click or %s scan    %s review") % [
			InputBindings.key_label("guide_next"), InputBindings.key_label("toggle_lens"),
			InputBindings.key_label("scan"), InputBindings.key_label("review_species")],
		SettingsManager.tr2("寻找中    %s 原地对准    %s+%s 返回观察点    Ctrl+%s 结束寻找",
			"While searching    %s Aim    %s+%s Return    Ctrl+%s Cancel") % [
			InputBindings.key_label("guide_next"), InputBindings.key_label("sprint"),
			InputBindings.key_label("guide_next"), InputBindings.key_label("guide_next")],
		SettingsManager.tr2("Ctrl + %s 全图导览      %s + %s 换地点", "Ctrl + %s Full tour     %s + %s Next site")
			% [InputBindings.key_label("guide_next"), InputBindings.key_label("sprint"), InputBindings.key_label("guide_next")],
		SettingsManager.tr2("深海区压缩展示，真实栖深见图鉴。环境标记仅识别类型。", "The deep zone is compressed. See the codex for natural depths."),
		SettingsManager.tr2("Tab — 图鉴    T — 观测任务    K — 知识测验",
			"Tab — codex    T — observation tasks    K — quiz"),
		SettingsManager.tr2("B — 切换天气    %s — 头灯    F3 — 性能面板    F11 — 全屏",
			"B — cycle weather    %s — flashlight    F3 — perf panel    F11 — fullscreen")
			% InputBindings.key_label("toggle_flashlight"),
		SettingsManager.tr2("Esc — 设置（图鉴中按 Esc 先关闭图鉴）    H — 关闭帮助",
			"Esc — settings (inside the codex, Esc closes the codex first)    H — close help"),
	]
	for line: String in lines:
		box.add_child(UITheme.label(line, UITheme.FONT_SMALL, UITheme.TEXT))
	_root.add_child(_help_panel)


# ---------------------------------------------------------------------------
# Per-frame
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_scan(delta)
	if player != null and seeking.is_empty():
		_tower_hint()
	# World readout (depth/biome/clock) is throttled: the depth string changed every
	# frame and forced a HUD relayout for text that is unreadable at that rate.
	_world_info_timer += delta
	if _world_info_timer >= WORLD_INFO_INTERVAL:
		_world_info_timer = 0.0
		_update_world_info()
		if player != null and not seeking.is_empty():
			_search_hint()
	_update_target_panel()
	_update_card(delta)
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0 and _subtitle_panel != null:
			_subtitle_panel.visible = false
	if _perf_panel.visible:
		_update_perf()


func request_scan() -> void:
	if InputBindings.ui_modal or perception == null or _scan_active:
		return
	var id: String = perception.target_species_id()
	if id.is_empty():
		return
	close_help()
	_scan_active = true
	LearningSystem.start_scan(id)
	AudioManager.play_ui("scan_start")


func cancel_scan() -> void:
	if _scan_active:
		LearningSystem.cancel_scan()
		_scan_active = false
		_reticle.progress = 0.0
		_reticle.is_scanning = false
		_reticle.queue_redraw()


func _update_scan(delta: float) -> void:
	if perception == null:
		return
	_scan_flash = maxf(0.0, _scan_flash - delta * 2.2)
	var lens := player != null and bool(player.get("observing"))
	_overlay.visible = seeking.is_empty() and not (guided or lens)
	_reticle.visible = not guided or _scan_active or _scan_flash > .0
	var prev_has_target := _reticle.has_target
	var prev_scanning := _reticle.is_scanning
	var prev_progress := _reticle.progress
	var prev_flash := _reticle.flash

	var blocked: bool = InputBindings.ui_modal
	var has_target: bool = perception.has_target() and not blocked
	var target_id: String = perception.target_species_id() if has_target else ""
	var pressed := Input.is_action_pressed("scan")
	if not _scan_down and (pressed or Input.is_action_just_pressed("scan")):
		request_scan()
	_scan_down = pressed
	if _scan_active and (target_id.is_empty() or LearningSystem.current_scan_target() != target_id):
		cancel_scan()
	if _scan_active:
		if LearningSystem.advance_scan(delta) >= 1.0:
			_scan_active = false
			_start_scan_flash()
		_reticle.progress = LearningSystem.scan_progress_value()
		_reticle.is_scanning = _scan_active
	_reticle.has_target = has_target
	_reticle.flash = _scan_flash
	# Redraw only when something visible actually changed (the old code redrew the
	# 72-segment ring twice per frame even when idle).
	if prev_has_target != _reticle.has_target or prev_scanning != _reticle.is_scanning \
			or absf(prev_progress - _reticle.progress) > 0.0005 \
			or prev_flash > 0.0 or _reticle.flash > 0.0:
		_reticle.queue_redraw()


func _start_scan_flash() -> void:
	# Sound feedback is driven by the LearningSystem signals (unlock / observed) so
	# a single completion never plays two overlapping cues.
	_scan_flash = 1.0
	_reticle.flash = 1.0


func _update_world_info() -> void:
	var depth := 0.0
	var underwater := false
	if player != null:
		depth = float(player.get("depth_m"))
		underwater = bool(player.get("is_underwater"))
	_depth_label.text = SettingsManager.tr2("水下 %.1f m" % depth, "Depth %.1f m" % depth) \
		if underwater else SettingsManager.tr2("水面以上", "Above water")
	if player != null and player.is_on_floor() and not player.is_submerged:
		_depth_label.text = SettingsManager.tr2("岸上", "On shore")
	_biome_label.text = SettingsManager.tr2("生境 %s", "Biome %s") % _biome_name()
	if depth > 47:
		_biome_label.text += SettingsManager.tr2(" · 压缩展示", " · compressed")
	if player != null and player.observing:
		_depth_label.text += SettingsManager.tr2("  ◉ 慢速观察", "  ◉ Slow view")
	var clock := "—"
	if _weather_ref != null and _weather_ref.has_method("get_clock_text"):
		clock = _weather_ref.get_clock_text()
	_clock_label.text = clock
	var lit: bool = player != null and player.flashlight.visible
	var key := InputBindings.key_label("toggle_flashlight")
	var status := (SettingsManager.tr2("[%s] 头灯已开", "[%s] Light on") if lit
		else SettingsManager.tr2("[%s] 头灯已关", "[%s] Light off")) % key
	var low_light := underwater and (depth >= 35.0 or WeatherTimeSystem.current_is_night)
	if low_light and not lit:
		status = SettingsManager.tr2("[%s] 打开头灯", "[%s] Turn light on") % key
	if _lamp_label.text != status:
		_lamp_label.text = status
		_lamp_label.add_theme_color_override("font_color", UITheme.AMBER if lit else (
			UITheme.accent_color() if low_light else UITheme.dim_text_color()))


var _weather_ref: Node = null


func bind_weather(node: Node) -> void:
	_weather_ref = node
	if _weather_ref != null and _weather_ref.has_signal("weather_changed"):
		if not _weather_ref.weather_changed.is_connected(_on_weather_changed):
			_weather_ref.weather_changed.connect(_on_weather_changed)


func _on_weather_changed(_weather_id: String, _intensity: float) -> void:
	if _weather_ref != null and _weather_ref.has_method("weather_label"):
		_show_subtitle(SettingsManager.tr2("天气转为 · %s", "Weather · %s")
			% String(_weather_ref.weather_label()))


func _biome_name() -> String:
	if player == null or terrain == null or not terrain.has_method("get_habitat_at"):
		return SettingsManager.tr2("开阔水域", "Open water")
	var habitat_id := String(terrain.get_habitat_at(player.global_position))
	return CreatureDatabase.habitat_label(habitat_id)


func _update_target_panel() -> void:
	if perception == null or not perception.has_target():
		_target_panel.visible = false
		return
	_target_panel.visible = not _help_panel.visible
	var item: Dictionary = perception.current_target
	if item.has("note"):
		var note: Array = HabitatIndex.NOTES[item.note]
		_target_name.text = SettingsManager.tr2(note[0], note[1])
		_target_meta.text = SettingsManager.tr2("生境观察  ·  %.1f m", "Habitat  ·  %.1f m") % item.distance
		_target_hint.text = note[2]
		return
	var id: String = item.species_id
	var entry := CreatureDatabase.get_species(id)
	var length: float = item.size_m
	var measure := "%.2f m" % length if length >= 1.0 else "%.1f cm" % (100.0 * length)
	_target_name.text = CreatureDatabase.display_name(id)
	_target_meta.text = SettingsManager.tr2("%s  ·  距离 %.1f m  ·  模型约 %s", "%s  ·  %.1f m away  ·  model ~%s") % [
		CreatureDatabase.group_label(entry.group), item.distance, measure]
	var clue := String(entry.features[0]) if not entry.get("features", []).is_empty() else ""
	var action := SettingsManager.tr2("左键 / %s  记录", "Click / %s  Record")
	if LearningSystem.is_discovered(id):
		action = SettingsManager.tr2("已收录   左键 / %s  再观察", "Logged   Click / %s  Revisit")
	var prompt := SettingsManager.tr2("保持对准…", "Keep in sight…") if _scan_active else action % InputBindings.key_label("scan")
	_target_hint.text = clue + "\n" + prompt


func _update_card(delta: float) -> void:
	if not _card_panel.visible:
		return
	_card_timer -= delta
	if _card_timer <= 0.0:
		_card_panel.visible = false


func _update_perf() -> void:
	if marine_life == null:
		return
	var stats: Dictionary = marine_life.stats()
	# `stats().visible_instances` accumulates visible_instance_count where -1 means
	# "all visible"; use the manager's own helper when available so tier-0 groups do
	# not make the total negative.
	var visible := int(stats.get("visible_instances", 0))
	if marine_life.has_method("measure_visible_instances"):
		visible = int(marine_life.measure_visible_instances())
	_perf_label.text = "\n".join([
		"FPS        %d" % Engine.get_frames_per_second(),
		SettingsManager.tr2("进程帧      %.2f ms", "Process     %.2f ms")
			% (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
		SettingsManager.tr2("绘制调用    %d", "Draw calls  %d")
			% Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		SettingsManager.tr2("图元        %s", "Primitives  %s")
			% _format_number(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		SettingsManager.tr2("生物实例    %d / %d 可见", "Instances   %d / %d visible")
			% [visible, int(stats.get("total_instances", 0))],
		SettingsManager.tr2("大型生物    %d", "Large life  %d")
			% int(stats.get("large_creatures", 0)),
		"LOD 0/1/2   %d / %d / %d" % [int(stats.get("lod_near", 0)),
			int(stats.get("lod_mid", 0)), int(stats.get("lod_far", 0))],
		SettingsManager.tr2("图鉴        %d / %d", "Codex       %d / %d")
			% [LearningSystem.discovered.size(), CreatureDatabase.catalogue_count()],
		SettingsManager.tr2("品质        %s", "Quality     %s")
			% _quality_name(),
	])


func _quality_name() -> String:
	var tier := SettingsManager.get_quality()
	if SettingsManager.is_chinese():
		return SettingsManager.QUALITY_NAMES_ZH[tier]
	return SettingsManager.QUALITY_NAMES_EN[tier]


func _format_number(value: float) -> String:
	if value > 1000000.0:
		return "%.2f M" % (value / 1000000.0)
	if value > 1000.0:
		return "%.1f K" % (value / 1000.0)
	return "%d" % int(value)


# ---------------------------------------------------------------------------
# Signals & public toggles
# ---------------------------------------------------------------------------

func _refresh_progress() -> void:
	var total := CreatureDatabase.catalogue_count()
	var found := LearningSystem.discovered.size()
	_progress_label.text = SettingsManager.tr2(
		"图鉴 %d / %d · 任务 %d / %d", "Codex %d / %d · Tasks %d / %d") % [
		found, total,
		LearningSystem.completed_task_count(),
		CreatureDatabase.tasks.size()]
	_progress_label.text += SettingsManager.tr2("  ·  已复习 %d", "  ·  Reviewed %d") % LearningSystem.reviewed_count()
	_progress_bar.value = LearningSystem.completion_ratio() * 100.0


func _on_species_discovered(species_id: String) -> void:
	if AudioManager != null:
		AudioManager.play_ui("unlock")
	# Creature voices were synthesized but never triggered at runtime; a scan
	# completion is the natural place to let the animal "speak" (M6).
	_play_creature_call(species_id)
	_show_knowledge_card(species_id)
	_show_subtitle(SettingsManager.tr2("已记录新物种：%s", "New species recorded: %s")
		% CreatureDatabase.display_name(species_id))
	_refresh_progress()


## Repeated scans of an already-known species used to give zero feedback: the ring
## filled, reset, and nothing happened. Play the completion sound and show a count.
func _on_species_observed(species_id: String, total_observations: int) -> void:
	if AudioManager != null:
		AudioManager.play_ui("scan_complete")
	_play_creature_call(species_id)
	_show_knowledge_card(species_id)
	_toast(SettingsManager.tr2("已观测 · %s · 第 %d 次", "Observed · %s · #%d")
		% [CreatureDatabase.display_name(species_id), total_observations], UITheme.TEXT_DIM)


func _play_creature_call(species_id: String) -> void:
	if AudioManager == null or player == null:
		return
	if not AudioManager.has_method("play_creature"):
		return
	AudioManager.play_creature(species_id, player.global_position, -6.0)


func _on_save_warning(message: String) -> void:
	_toast(message, UITheme.AMBER)
	if _warning_label != null:
		_warning_label.text = message
		_warning_label.visible = true


func _on_task_completed(task_id: String) -> void:
	if AudioManager != null:
		AudioManager.play_ui("task_complete")
	var task_name := task_id
	for task: Variant in CreatureDatabase.tasks:
		if task is Dictionary and String((task as Dictionary).get("id", "")) == task_id:
			var key := "name_zh" if SettingsManager.is_chinese() else "name_en"
			task_name = String((task as Dictionary).get(key, task_id))
			break
	_toast(SettingsManager.tr2("观测任务完成 · %s", "Task complete · %s") % task_name, UITheme.AMBER)
	_refresh_progress()


func _show_knowledge_card(species_id: String) -> void:
	if seeking == species_id:
		seeking = ""
	var entry := CreatureDatabase.get_species(species_id)
	if entry.is_empty():
		return
	for child in _card_body.get_children():
		child.queue_free()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	_card_body.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	title_box.add_child(UITheme.label(CreatureDatabase.display_name(species_id),
		UITheme.FONT_HEADING, UITheme.TEXT, true))
	title_box.add_child(UITheme.label(String(entry.get("name_latin", "")),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM))
	last_observation = species_id
	_card_body.add_child(UITheme.hsep())
	var info := SettingsManager.tr2("自然栖深 %s  ·  %s", "Natural depth %s  ·  %s") % [
		CreatureDatabase.depth_label(entry), CreatureDatabase.diet_label(entry.diet)]
	_card_line(info, UITheme.TEXT_DIM)
	var index := LearningSystem.observation_count(species_id) - 1
	for key: String in ["features", "fun_facts"]:
		var pool: Array = entry.get(key, [])
		if not pool.is_empty():
			_card_line(pool[index % pool.size()], UITheme.TEXT if key == "features" else UITheme.ACCENT)
	_card_line(SettingsManager.tr2("%s 随堂题   ·   %s 图鉴   ·   %s 附近生物",
		"%s review   ·   %s codex   ·   %s nearby") % [
		InputBindings.key_label("review_species"), InputBindings.key_label("toggle_codex"),
		InputBindings.key_label("guide_next")], UITheme.AMBER)
	_card_panel.visible = true
	_card_timer = CARD_LIFETIME


func _card_line(value: String, color: Color) -> void:
	var line := UITheme.label(value, UITheme.FONT_BODY, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 508
	_card_body.add_child(line)


func start_search(id: String) -> void:
	close_help()
	cancel_scan()
	seeking = id
	_card_panel.visible = false
	_subtitle_panel.visible = false
	_world_info_timer = WORLD_INFO_INTERVAL


func prompt_approach() -> void:
	if search_target.is_finite():
		_show_subtitle(SettingsManager.tr2("目标暂时无法记录，靠近一些或换个角度。", "Move closer or try a different angle."))


func show_guide(id: String, number: int, count: int) -> void:
	seeking = ""
	close_help()
	_card_panel.visible = false
	_show_subtitle(SettingsManager.tr2("%s   ·   观察点 %d/%d     %s + %s 换地点", "%s   ·   Site %d/%d     %s + %s Next site") % [
		CreatureDatabase.display_name(id), number, count, InputBindings.key_label("sprint"),
		InputBindings.key_label("guide_next")])


func no_local_subjects() -> void:
	_show_subtitle(SettingsManager.tr2("附近暂无未收录目标。换个位置，或按 Ctrl+%s 开始全图导览。",
		"No new subjects nearby. Move on or press Ctrl+%s for the world tour.") % InputBindings.key_label("guide_next"))


func show_visit_error() -> void:
	_toast(SettingsManager.tr2("暂时找不到合适的观察点，请从图鉴选择。", "No clear view. Try the codex."), UITheme.AMBER)


func prompt_scan() -> void:
	_toast(SettingsManager.tr2("先对准生物，点击左键或按 %s 记录", "Aim and click or press %s first") % InputBindings.key_label("scan"), UITheme.AMBER)


func show_dive_site(id: String) -> void:
	close_help()
	var label := CreatureDatabase.habitat_label(id)
	if id == "lighthouse_island":
		label += SettingsManager.tr2(" · 往北走到灯塔，抬头观察右侧的椰树", " · Walk north to the tower. Look up at the coconut palm on your right.")
	_toast(label, UITheme.TEXT)


func _toast(message: String, color: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		UITheme.panel_style(Color(0.043, 0.117, 0.157, 0.92), color, 8))
	var label := UITheme.label(message, UITheme.FONT_BODY, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(260, 0)
	panel.add_child(label)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(panel)
	var tween := create_tween()
	tween.tween_interval(TOAST_LIFETIME)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)
	# `queue_free()` is deferred, so it must be paired with an immediate
	# `remove_child()` or the child count never drops inside this loop.
	while _toast_box.get_child_count() > 4:
		var oldest := _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()


func toggle_perf() -> void:
	_perf_panel.visible = not _perf_panel.visible


func close_help() -> void:
	_help_panel.visible = false


func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible


func set_hud_visible(value: bool) -> void:
	_hud_enabled = value
	_root.visible = value and not _modal_open


var _hud_enabled := true


## Hide the HUD while a modal screen is open: a 95 % backdrop still let the world
## info / knowledge card bleed through the codex and settings pages.
func set_modal_open(value: bool) -> void:
	_modal_open = value
	if _root != null:
		_root.visible = _hud_enabled and not value
	if value:
		close_help()
		cancel_scan()


var marine_life: Node = null


func bind_marine_life(node: Node) -> void:
	marine_life = node


## Rebuild the whole HUD with a freshly generated theme (font scale / contrast /
## colour-vision changes take effect immediately). The old implementation left the
## previous `_root` orphaned in the tree on every call.
func restyle() -> void:
	if _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null
	_theme = UITheme.make_theme()
	_build()
	_refresh_progress()
	# `_build()` re-creates every widget hidden; restore the current state.
	_root.visible = _hud_enabled and not _modal_open
	_warning_label.visible = not LearningSystem.last_save_warning.is_empty()
	if _warning_label.visible:
		_warning_label.text = LearningSystem.last_save_warning
