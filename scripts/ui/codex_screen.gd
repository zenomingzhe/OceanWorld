class_name CodexScreen
extends CanvasLayer
## The codex: browse every species by group, search the catalogue, read the full
## knowledge card (with a live 3D turntable), check observation tasks and take an
## automatically generated quiz.

signal closed
signal opened

const SEARCH_DEBOUNCE := 0.16
const ROW_STEP := 92.
const WINDOW_ROWS := 20
var _matches := PackedStringArray()
var _grid_first := -1
var _grid_view: ScrollContainer
var _grid_track: Control
var _progress_filter := 0

signal next_visit_requested
signal visit_requested(id: String, chosen: int)
signal search_area_requested(id: String)
signal site_requested(id: String)

const FieldGuide := preload("res://scripts/world/field_guide.gd")
const SeaChart := preload("res://scripts/ui/sea_chart.gd")
var guide: FieldGuide
var terrain: TerrainBuilder
var _visit_button: Button
var _search_area: Button
var _species_buttons := {}
var _plates := {}


# The field guide shares one pre-rendered atlas. Only the selected specimen
# needs a live 3D viewport. Invalidating the grid does not recreate textures.
func _load_plates() -> void:
	if not _plates.is_empty():
		return
	var texture := load("res://assets/species_plates.png") as Texture2D
	var index := preload("res://assets/species_plates.tres")
	var ids: PackedStringArray = index.get_meta("ids")
	var cell: Vector2i = index.get_meta("cell")
	var columns: int = index.get_meta("columns")
	for i in ids.size():
		var plate := AtlasTexture.new()
		plate.atlas = texture
		@warning_ignore("integer_division")
		plate.region = Rect2i(Vector2i(i % columns, i / columns) * cell, cell)
		plate.filter_clip = true
		_plates[ids[i]] = plate


var _selected_style := UITheme.panel_style(Color("#1b403f"), Color("#70c6ad"), 8)
var _entry_style := UITheme.panel_style(Color("#132731"), Color.TRANSPARENT, 6)

enum Page { LIBRARY, TASKS, QUIZ, REVIEW, SITES }

var _theme: Theme
var _root: Control
var _page := Page.LIBRARY
var _page_host: Control
var _tab_buttons: Dictionary = {}
var _group_filter := ""
var _group_buttons: Dictionary = {}
var _search_text := ""
var _selected_species := ""
var _preview: SpeciesPreview = null
var _detail_box: VBoxContainer = null
var _grid: GridContainer = null
var _search_edit: LineEdit = null
var _search_timer: Timer = null
var _quiz: Control = null
var _is_open := false
var _review: VBoxContainer


func _ready() -> void:
	layer = 20
	# Menus must keep receiving input while the SceneTree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = UITheme.make_theme()
	_build_shell()
	visible = false
	LearningSystem.species_discovered.connect(func(_id: String) -> void: _refresh_if_visible())


# ---------------------------------------------------------------------------
# Shell
# ---------------------------------------------------------------------------

func _build_shell() -> void:
	_tab_buttons.clear()
	_root = Control.new()
	_root.name = "CodexRoot"
	_root.theme = _theme
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Nearly opaque: at 95 % the HUD knowledge card / world info read through the
	# codex pages (V19).
	var backdrop := UITheme.backdrop(0.995)
	_root.add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_root.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	# --- header ------------------------------------------------------------
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var title := UITheme.heading(SettingsManager.tr2("海洋探索", "Ocean Explorer"), 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	for entry: Array in [
		[Page.LIBRARY, SettingsManager.tr2("物种图鉴", "Species")],
		[Page.SITES, SettingsManager.tr2("潜点", "Dive sites")],
		[Page.TASKS, SettingsManager.tr2("任务", "Tasks")],
		[Page.QUIZ, SettingsManager.tr2("测验", "Quiz")],
	]:
		var button := UITheme.button(String(entry[1]), func() -> void: set_page(int(entry[0])), 112)
		button.custom_minimum_size.y = 48
		button.add_theme_font_size_override("font_size", UITheme.scaled(19))
		header.add_child(button)
		_tab_buttons[int(entry[0])] = button
	var close_button := UITheme.button(SettingsManager.tr2("返回  %s", "Back  %s") % InputBindings.key_label("toggle_codex"), close, 120)
	header.add_child(close_button)
	column.add_child(UITheme.hsep())

	_page_host = Control.new()
	_page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_page_host)

	# Debounce for the species search: rebuilding 74 themed buttons per keystroke
	# produced a visible double-pop and an allocation spike (C-19). Lives on the
	# CanvasLayer (not on `_root`) so a restyle does not create duplicate timers.
	if _search_timer == null:
		_search_timer = Timer.new()
		_search_timer.one_shot = true
		_search_timer.wait_time = SEARCH_DEBOUNCE
		_search_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		_search_timer.timeout.connect(_refresh_species_grid.bind(true))
		add_child(_search_timer)


# ---------------------------------------------------------------------------
# Open / close
# ---------------------------------------------------------------------------

func open_review(id: String) -> void:
	if not LearningSystem.is_discovered(id):
		return
	_selected_species = id
	_progress_filter = 0
	_search_text = ""
	_group_filter = ""
	open(Page.REVIEW)


func open(page: Page = Page.LIBRARY) -> void:
	_is_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_page(page)
	# Deliberately *not* grabbing focus for the search box: it made every global
	# hotkey (T / K / H / B…) get typed into the search field instead of acting
	# (QA-21). The player can click the field when they want to search.
	opened.emit()


func close() -> void:
	_is_open = false
	visible = false
	InputBindings.capture_pointer()
	_clear_page()
	closed.emit()


func _clear_page() -> void:
	_search_timer.stop()
	if _quiz != null:
		_quiz.finalize_session()
	for child in _page_host.get_children():
		_page_host.remove_child(child)
		child.queue_free()
	_group_buttons.clear()
	_species_buttons.clear()
	_visit_button = null
	_review = null
	_quiz = null
	_preview = null
	_detail_box = null
	_grid = null
	_grid_view = null
	_grid_track = null
	_matches.clear()
	_search_edit = null


func is_open() -> bool:
	return _is_open


func current_page() -> Page:
	return _page


func set_page(page: Page) -> void:
	_page = page
	for key: int in _tab_buttons.keys():
		var button: Button = _tab_buttons[key]
		button.add_theme_stylebox_override("normal", _selected_style if key == page else _entry_style)
		button.add_theme_color_override("font_color",
			UITheme.accent_color() if key == page else UITheme.dim_text_color())
	_clear_page()
	match page:
		Page.LIBRARY:
			_build_library_page()
		Page.SITES:
			_build_sites_page()
		Page.TASKS:
			_build_tasks_page()
		Page.QUIZ:
			_build_quiz_page()
		Page.REVIEW:
			_build_review_page()


func _refresh_if_visible() -> void:
	if _is_open:
		set_page(_page)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("toggle_codex"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_settings"):
		close()
		get_viewport().set_input_as_handled()


## T / K jump between codex pages while it is open. These live in
## `_unhandled_input` so typing "t" into the search LineEdit still types.
func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if _search_edit != null and _search_edit.has_focus():
		return
	if _page == Page.LIBRARY and event.is_action_pressed("guide_next"):
		get_viewport().set_input_as_handled()
		_request_visit()
	elif _page == Page.REVIEW and event.is_action_pressed("guide_next"):
		get_viewport().set_input_as_handled()
		_continue_tour()
	elif event.is_action_pressed("toggle_tasks"):
		set_page(Page.TASKS)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_quiz"):
		set_page(Page.QUIZ)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Library page
# ---------------------------------------------------------------------------

func _build_review_page() -> void:
	var entry := CreatureDatabase.get_species(_selected_species)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page_host.add_child(center)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 44)
	center.add_child(split)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	split.add_child(left)
	left.add_child(UITheme.heading(CreatureDatabase.display_name(_selected_species), UITheme.FONT_TITLE))
	left.add_child(UITheme.label(entry.name_latin, UITheme.FONT_BODY, UITheme.TEXT_DIM))
	_preview = SpeciesPreview.new()
	left.add_child(_preview)
	_preview.custom_minimum_size = Vector2(650, 472)
	_preview.show_species(_selected_species)
	left.add_child(UITheme.label(SettingsManager.tr2("拖动模型，从不同角度观察", "Drag the specimen to inspect it"),
		UITheme.FONT_BODY, UITheme.TEXT_DIM))
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 670
	panel.add_theme_stylebox_override("panel", UITheme.panel_style(Color("#0c2a38"), UITheme.OUTLINE, 16))
	split.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	_review = preload("res://scripts/ui/field_review.gd").new()
	box.add_child(_review)
	_review.setup(_selected_species)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(space)
	box.add_child(UITheme.hsep())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	box.add_child(actions)
	actions.add_child(UITheme.button(SettingsManager.tr2("查看完整资料", "Full profile"), set_page.bind(Page.LIBRARY), 194))
	actions.add_child(UITheme.button(SettingsManager.tr2("返回探索", "Resume exploring"), close, 164))
	actions.add_child(UITheme.button(SettingsManager.tr2("下一种  ·  %s", "Next  ·  %s") % InputBindings.key_label("guide_next"), _continue_tour, 175))


func _continue_tour() -> void:
	close()
	next_visit_requested.emit()


func _site_backdrop(card: Button, id: String, shade: Texture2D) -> void:
	var photo := TextureRect.new()
	var path := "res://assets/dive_sites/%s.png" % id
	if ResourceLoader.exists(path):
		photo.texture = load(path)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	card.add_child(photo)
	# Preserve contrast over the beach at noon and the near-black trench.
	var veil := TextureRect.new()
	veil.texture = shade
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo.add_child(veil)
	card.mouse_entered.connect(func() -> void: veil.modulate.a = .84)
	card.mouse_exited.connect(func() -> void: veil.modulate.a = 1.)


func _build_sites_page() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 14)
	_page_host.add_child(column)
	column.add_child(UITheme.label(SettingsManager.tr2("点击潜点前往    ·    地图朝北，金色标记为落点", "Click to travel   ·   North up, gold marks your arrival"), UITheme.FONT_BODY, UITheme.TEXT_DIM))
	if terrain == null or not terrain.is_built():
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(grid)
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.colors = PackedColorArray([Color("#030f19ee"), Color("#031421c3"), Color("#0318270c")])
	shade.gradient.offsets = PackedFloat32Array([0., .38, .97])
	shade.fill_from = Vector2(.0, .65)
	shade.fill_to = Vector2(.76,.29)
	shade.width = 128
	shade.height = 64
	for id: String in FieldGuide.DIVE_SITES:
		var point := guide.dive_position(id, terrain)
		var center := Vector2(point.x, point.z)
		var bed := terrain.ground_height_at(point.x, point.z)
		var card := UITheme.button("", func() -> void: site_requested.emit(id))
		card.name = id
		card.add_theme_stylebox_override("normal", _entry_style)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		_site_backdrop(card, id, shade)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 24)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 28)
		card.add_child(row)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var info := VBoxContainer.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 8)
		row.add_child(info)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var site_name := UITheme.label(CreatureDatabase.habitat_label(id), 32, UITheme.TEXT, true)
		site_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(site_name)
		var depth := SettingsManager.tr2("水深约 %d m", "Depth ~%d m") % roundi(-bed)
		if preload("res://scripts/world/outer_reefs.gd").LANDFALL.has(id):
			depth = SettingsManager.tr2("登岛步行", "Walk ashore")
		info.add_child(UITheme.label(depth, 19, UITheme.accent_color(), true))
		var species := guide.nearby_species(center, 155.0)
		var names := PackedStringArray()
		for nearby in species.slice(0, 2):
			names.append(CreatureDatabase.display_name(nearby))
		var sightings := UITheme.label("  ·  ".join(names), UITheme.FONT_BODY, UITheme.TEXT_DIM)
		sightings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not names.is_empty():
			info.add_child(sightings)
		var inset := SeaChart.inset(terrain, center, 180.0, 116., [center])
		inset.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(inset)


func _request_visit(explore := false) -> void:
	# A quick click or Enter can arrive before the search debounce expires.
	if not _search_timer.is_stopped():
		_search_timer.stop()
		_refresh_species_grid(true)
	if _visit_button == null or not _visit_button.visible or _visit_button.disabled:
		return
	if explore:
		search_area_requested.emit(_selected_species)
	else:
		visit_requested.emit(_selected_species, -1)


func show_visit_error() -> void:
	if _visit_button != null:
		_visit_button.text = SettingsManager.tr2("暂时受阻，点击重试", "View blocked. Try again")
	elif _page == Page.TASKS:
		_show_task_hint(SettingsManager.tr2("视线被挡，请从物种图鉴选择其他观察点。","View blocked. Choose another site from the field guide."))


func _update_visit() -> void:
	var id := _selected_species
	var count := guide.site_count(id) if guide != null else 0
	_visit_button.visible = count > 0
	_search_area.visible = count > 0
	_search_area.text = SettingsManager.tr2("自己找", "Find it") if guide.active(id) \
		else SettingsManager.tr2("调时后自己找", "Change time & find")
	if count == 0:
		return
	var number := guide.current_number(id)
	_visit_button.text = "%s    %s   ·   %d / %d" % [InputBindings.key_label("guide_next"), _visit_action(id), number % count + 1, count]


func _visit_action(id: String) -> String:
	var action := SettingsManager.tr2("前往观察", "Visit")
	if guide.current_number(id) > 0 and guide.site_count(id) > 1:
		action = SettingsManager.tr2("换个地点", "Next site")
	if not guide.active(id):
		match CreatureDatabase.get_species(id).get("activity", "diurnal"):
			"nocturnal": action = SettingsManager.tr2("切到夜间并前往", "Visit at night")
			"crepuscular": action = SettingsManager.tr2("切到清晨并前往", "Visit at dawn")
			_: action = SettingsManager.tr2("切到白天并前往", "Visit by day")
	return action


func _build_library_page() -> void:
	_load_plates()
	var split := HBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 14)
	_page_host.add_child(split)

	# --- left: search + groups --------------------------------------------
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(254, 0)
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)

	left.add_child(UITheme.label(SettingsManager.tr2("搜索", "Search"),
		UITheme.FONT_SMALL, UITheme.TEXT_DIM))
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = SettingsManager.tr2(
		"名称 / 拉丁名 / 分类 / 特征", "Name / Latin / group / feature")
	_search_edit.custom_minimum_size.y = 46
	_search_edit.clear_button_enabled = true
	_search_edit.text = _search_text
	_search_edit.text_changed.connect(_on_search_text_changed)
	_search_edit.text_submitted.connect(func(_value: String) -> void: _request_visit())
	left.add_child(_search_edit)
	left.add_child(UITheme.hsep())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 4)
	scroll.add_child(groups)

	groups.add_child(_group_button("", SettingsManager.tr2("全部物种", "All species"), CreatureDatabase.catalogue_count(), -1))
	for group: String in CreatureDatabase.sorted_groups():
		var total := CreatureDatabase.ids_in_group(group).size()
		var found := LearningSystem.group_completion(group).x
		groups.add_child(_group_button(group, CreatureDatabase.group_label(group), total, found))

	# --- centre: species grid ---------------------------------------------
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", 8)
	split.add_child(centre)
	var center_header := HBoxContainer.new()
	centre.add_child(center_header)
	var count_label := UITheme.label("", UITheme.FONT_SMALL, UITheme.TEXT_FAINT)
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.name = "CountLabel"
	center_header.add_child(count_label)
	var status := OptionButton.new()
	for item: String in [SettingsManager.tr2("全部进度","All progress"),SettingsManager.tr2("未收录","Undiscovered"),
			SettingsManager.tr2("已收录","Logged"),SettingsManager.tr2("待复习","Review due")]:
		status.add_item(item)
	status.selected = _progress_filter
	status.custom_minimum_size = Vector2(154,42)
	status.item_selected.connect(func(index: int) -> void:
		_progress_filter = index
		_refresh_species_grid())
	center_header.add_child(status)
	var grid_scroll := ScrollContainer.new()
	_grid_view = grid_scroll
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	centre.add_child(grid_scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid_track = Control.new()
	_grid_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.add_child(_grid_track)
	_grid_track.add_child(_grid)
	_grid_track.resized.connect(_paint_rows)
	grid_scroll.get_v_scroll_bar().value_changed.connect(_paint_rows)

	# --- right: knowledge card --------------------------------------------
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(460, 0)
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)
	_visit_button = UITheme.button("", _request_visit)
	_visit_button.custom_minimum_size.y = 58
	_visit_button.add_theme_font_override("font", UITheme.bold_font())
	_visit_button.add_theme_font_size_override("font_size", UITheme.scaled(19))
	_visit_button.add_theme_color_override("font_color", Color("#062335"))
	_visit_button.add_theme_stylebox_override("normal", UITheme.panel_style(UITheme.accent_color(), Color.TRANSPARENT, 8))
	var travel := HBoxContainer.new()
	right.add_child(travel)
	_visit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	travel.add_child(_visit_button)
	_search_area = UITheme.button("", _request_visit.bind(true), 114)
	_search_area.name = "FindInArea"
	_search_area.tooltip_text = SettingsManager.tr2("抵达附近后，按 %s 原地对准，%s+%s 返回观察点。", "Arrive nearby. %s aims in place, %s+%s returns to the site.") % [
		InputBindings.key_label("guide_next"), InputBindings.key_label("sprint"), InputBindings.key_label("guide_next")]
	travel.add_child(_search_area)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(detail_scroll)
	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 8)
	detail_scroll.add_child(_detail_box)

	_refresh_species_grid()


func _group_button(group: String, label: String, total: int, found: int) -> Button:
	var text := label
	if found >= 0:
		text = "%s   %d/%d" % [label, found, total]
	var button := UITheme.button(text, func() -> void:
		_group_filter = group
		_refresh_species_grid())
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", UITheme.scaled(UITheme.FONT_BODY))
	button.custom_minimum_size.y = 52
	_group_buttons[group] = button
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.tooltip_text = text
	return button


func _on_search_text_changed(text: String) -> void:
	_search_text = text
	if _search_timer != null:
		_search_timer.start()
	else:
		_refresh_species_grid(true)


func _refresh_species_grid(new_query := false) -> void:
	if _grid == null:
		return
	var ids := CreatureDatabase.search(_search_text, CreatureDatabase.catalogue_count(), _group_filter)
	var unlocked := 0
	_matches.clear()
	for id: String in ids:
		var known := LearningSystem.is_discovered(id)
		if _progress_filter == 1 and known:
			continue
		if _progress_filter >= 2 and not known:
			continue
		if _progress_filter == 3 and LearningSystem.discovered[id].get("reviewed",false):
			continue
		_matches.append(id)
		if known:
			unlocked += 1
	ids = _matches
	if new_query and not _search_text.strip_edges().is_empty() and not ids.is_empty() and _selected_species != ids[0]:
		_selected_species = ""
	_grid_first = -1
	_grid_track.custom_minimum_size.y = maxf(0., ceilf(ids.size()/3.) * ROW_STEP - 8.)
	_grid_view.scroll_vertical = 0
	_paint_rows()
	var current := ids.find(_selected_species)
	if current >= 3:
		_grid_view.set_deferred("scroll_vertical",maxi(0, floori(current/3.)-2)*int(ROW_STEP))
	var label := _page_host.find_child("CountLabel", true, false) as Label
	if label != null:
		label.text = SettingsManager.tr2("%d 个条目 · 已解锁 %d", "%d entries · %d unlocked") \
			% [ids.size(), unlocked]
	for key: String in _group_buttons:
		_group_buttons[key].add_theme_stylebox_override("normal", _selected_style if key == _group_filter else _entry_style)
		_group_buttons[key].add_theme_color_override("font_color",
			UITheme.accent_color() if key == _group_filter else UITheme.text_color())
	if ids.is_empty():
		_select_species("")
		_detail_box.add_child(UITheme.label(SettingsManager.tr2("未找到匹配的物种", "No matching species")))
	elif _detail_box.get_child_count() == 0 or not ids.has(_selected_species):
		_select_species(_selected_species if ids.has(_selected_species) else ids[0])


## Keep the scrollbar at the full height, rendering only the visible rows
## plus a buffer. Scrolling never needs 1,012 simultaneous GUI buttons.
func _paint_rows(_value := 0.) -> void:
	if _grid == null or _grid_track == null:
		return
	var y := _grid_view.scroll_vertical
	var count := maxi(WINDOW_ROWS, ceili(_grid_view.size.y/ROW_STEP)+10)
	var row := maxi(0, floori(y / ROW_STEP) - 4)
	_grid.size.x = _grid_track.size.x
	if _grid_first == row:
		return
	_grid_first = row
	_grid.position.y = row * ROW_STEP
	_species_buttons.clear()
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for i in range(3*row, mini(_matches.size(), 3*(row+count))):
		_grid.add_child(_species_button(_matches[i]))


func _species_button(species_id: String) -> Button:
	var entry := CreatureDatabase.get_species(species_id)
	var known := LearningSystem.is_discovered(species_id)
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, ROW_STEP-8)
	button.icon = _plates.get(species_id)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 98)
	button.add_theme_constant_override("h_separation", 15)
	if not known:
		for key in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
			button.add_theme_color_override(key, Color(.38,.47,.53,.65))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_species_buttons[species_id] = button
	button.add_theme_stylebox_override("normal", _entry_style)
	button.add_theme_stylebox_override("pressed", _selected_style)
	button.toggle_mode = true
	button.button_pressed = species_id == _selected_species
	button.add_theme_color_override("font_pressed_color", UITheme.accent_color())
	button.text = CreatureDatabase.display_name(species_id)
	button.tooltip_text = button.text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", UITheme.scaled(18))
	button.add_theme_color_override("font_color",
		UITheme.text_color() if known else UITheme.TEXT_FAINT)
	button.pressed.connect(func() -> void:
		_search_edit.release_focus()
		_select_species(species_id))
	var iucn := String(entry.get("iucn", "NE"))
	if known:
		button.tooltip_text = "%s · %s · %s" % [button.text, CreatureDatabase.group_label(String(entry.get("group", ""))),
			CreatureDatabase.iucn_label(iucn)]
	return button


func _select_species(species_id: String) -> void:
	_selected_species = species_id
	for id: String in _species_buttons:
		_species_buttons[id].set_pressed_no_signal(id == species_id)
	_update_visit()
	(_detail_box.get_parent() as ScrollContainer).scroll_vertical = 0
	_preview = null
	for child in _detail_box.get_children():
		_detail_box.remove_child(child)
		child.queue_free()
	var entry := CreatureDatabase.get_species(species_id)
	if entry.is_empty():
		return
	var known := LearningSystem.is_discovered(species_id)

	_detail_box.add_child(UITheme.spacer(6))
	_detail_box.add_child(UITheme.label(CreatureDatabase.display_name(species_id), 26, UITheme.TEXT, true))
	if known:
		_detail_box.add_child(UITheme.label(String(entry.get("name_latin", "")),
			UITheme.FONT_BODY, UITheme.TEXT_DIM))
		_preview = SpeciesPreview.new()
		_preview.custom_minimum_size = Vector2(410, 275)
		_detail_box.add_child(_preview)
		_preview.show_species(species_id)
		var note := String(entry.get("observation_zh", ""))
		if not note.is_empty():
			var tip := UITheme.label("观察要点　" + note, UITheme.FONT_SMALL, UITheme.ACCENT)
			tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_detail_box.add_child(tip)
	else:
		_add_distribution_map(species_id)
		var clue := UITheme.label(_undiscovered_clue(entry), UITheme.FONT_BODY, UITheme.TEXT_DIM)
		clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(clue)
		var hint := UITheme.label(SettingsManager.tr2(
			"对准后点左键或按 %s，解锁模型和知识卡。",
			"Aim and click or press %s to unlock the model and field notes.") % InputBindings.key_label("scan"),
			UITheme.FONT_SMALL, UITheme.AMBER)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(hint)
		return

	var review_label := SettingsManager.tr2("回答随堂题", "Quick review")
	if LearningSystem.discovered[species_id].get("reviewed", false):
		review_label = SettingsManager.tr2("已复习  ·  再试一次", "Reviewed  ·  Try again")
	_detail_box.add_child(UITheme.button(review_label, func() -> void:
		_group_filter = ""
		_search_text = ""
		set_page(Page.REVIEW)))
	# IUCN badge
	var iucn := String(entry.get("iucn", "NE"))
	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 8)
	_detail_box.add_child(badge_row)
	badge_row.add_child(UITheme.label("IUCN", UITheme.FONT_TINY, UITheme.TEXT_FAINT))
	var badge := UITheme.label("%s · %s" % [iucn, CreatureDatabase.iucn_label(iucn)],
		UITheme.FONT_SMALL, UITheme.iucn_color(iucn), true)
	badge_row.add_child(badge)
	if iucn == "NA":
		badge.text = CreatureDatabase.iucn_label(iucn)

	_detail_box.add_child(UITheme.hsep())

	_add_distribution_map(species_id)
	# --- taxonomy chain ----------------------------------------------------
	var taxonomy: Dictionary = entry.get("taxonomy", {})
	_detail_box.add_child(UITheme.label("分类 Taxonomy", UITheme.FONT_SMALL, UITheme.ACCENT))
	for rank: Array in [["phylum", "门"], ["class", "纲"], ["order", "目"],
			["family", "科"], ["genus", "属"], ["species", "种"]]:
		var value := String(taxonomy.get(String(rank[0]), "DD"))
		_detail_box.add_child(UITheme.label("  %s  %s" % [String(rank[1]), value],
			UITheme.FONT_SMALL, UITheme.TEXT_DIM))

	_detail_box.add_child(UITheme.hsep())

	# --- ecology -----------------------------------------------------------
	_detail_box.add_child(UITheme.label("生态 Ecology", UITheme.FONT_SMALL, UITheme.ACCENT))
	var size_cm: Array = entry.get("size_cm", [0, 0])
	var ecology := [
		["生境", _habitat_names(entry)],
		["自然栖深", CreatureDatabase.depth_label(entry)],
		["模型参考", "%s cm" % str(size_cm[1])] if entry.has("size_basis") else ["尺寸", "%d – %d cm" % [int(size_cm[0]), int(size_cm[1])]],
		["游戏活动" if entry.has("size_basis") else "活动节律", CreatureDatabase.activity_label(String(entry.get("activity", "")))],
		["食性参考" if entry.has("atlas_profile") else "食性", CreatureDatabase.diet_label(String(entry.get("diet", "")))],
		["游戏群居" if entry.has("atlas_profile") else "社会结构", CreatureDatabase.social_label(String(entry.get("social", "")))],
		["捕食者", _names_from_ids(entry.get("predators", []))],
		["猎物", _names_from_ids(entry.get("prey", []))],
	]
	if entry.group == "coastal_flora":
		ecology = [["观测岛屿",_habitat_names(entry)],["模型株高", "%s cm" % str(size_cm[1])],["营养方式","光合作用"]]
	if entry.habitat.has("deep_sea"):
		ecology.insert(1, ["潜点", "游戏内深海为压缩展示区"])
	for row: Array in ecology:
		var line := HBoxContainer.new()
		var key_label := UITheme.label(String(row[0]), UITheme.FONT_SMALL, UITheme.TEXT_FAINT)
		key_label.custom_minimum_size = Vector2(74, 0)
		line.add_child(key_label)
		var value_label := UITheme.label(String(row[1]), UITheme.FONT_SMALL, UITheme.TEXT)
		value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(value_label)
		_detail_box.add_child(line)

	_detail_box.add_child(UITheme.hsep())

	# --- field marks / facts ----------------------------------------------
	_detail_box.add_child(UITheme.label("观察特征" if entry.has("atlas_profile") else "野外识别特征", UITheme.FONT_SMALL, UITheme.ACCENT))
	for feature: Variant in entry.get("features", []):
		var label := UITheme.label("· %s" % String(feature), UITheme.FONT_SMALL, UITheme.TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(label)

	_detail_box.add_child(UITheme.label("趣味知识", UITheme.FONT_SMALL, UITheme.ACCENT))
	for fact: Variant in entry.get("fun_facts", []):
		var label := UITheme.label("· %s" % String(fact), UITheme.FONT_SMALL, UITheme.TEXT_DIM)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(label)

	_detail_box.add_child(UITheme.hsep())
	_add_references(entry)
	var observations := LearningSystem.observation_count(species_id)
	_detail_box.add_child(UITheme.label("观测次数 %d · 基础形态 %s"
		% [observations, String(entry.get("base_mesh", ""))],
		UITheme.FONT_TINY, UITheme.TEXT_FAINT))


# Keep primary records accessible without making network requests during play.
func _add_references(entry: Dictionary) -> void:
	_detail_box.add_child(UITheme.label(SettingsManager.tr2("资料出处", "References"), UITheme.FONT_SMALL, UITheme.ACCENT))
	var lines := PackedStringArray(entry.get("sources", []))
	if entry.has("atlas_profile"):
		lines.append(SettingsManager.tr2("食性与外形含类群推定。群体、活动时段和地图位置为游戏设置。",
			"Diet and appearance include group estimates. Schools, times and locations are game settings."))
	var label := UITheme.label("\n".join(lines), UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(label)
	var actions := HBoxContainer.new()
	_detail_box.add_child(actions)
	_copy_button(actions, SettingsManager.tr2("复制学名", "Copy scientific name"), String(entry.get("name_latin", "")))
	var url := String(entry.get("source_url", ""))
	if url.begins_with("https://"):
		_copy_button(actions, SettingsManager.tr2("复制资料链接", "Copy source link"), url)


func _copy_button(row: HBoxContainer, caption: String, value: String) -> void:
	if value.is_empty():
		return
	var button := UITheme.button(caption, func() -> void: DisplayServer.clipboard_set(value))
	button.tooltip_text = value
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		button.text = SettingsManager.tr2("已复制", "Copied")
		get_tree().create_timer(1.5).timeout.connect(_restore_copy_button.bind(button, caption)))
	row.add_child(button)


func _restore_copy_button(button: Button, caption: String) -> void:
	if is_instance_valid(button):
		button.text = caption


func _add_distribution_map(id: String) -> void:
	if terrain == null or guide == null or guide.site_count(id) == 0:
		return
	var points := guide.anchors(id)
	var center := Vector2.ZERO
	for point in points:
		center += point
	center /= points.size()
	var radius := 90.0
	for point in points:
		radius = maxf(radius, center.distance_to(point) * 1.2)
	_detail_box.add_child(UITheme.spacer(12))
	var chart := SeaChart.inset(terrain, center, radius, 316, points, guide.current_number(id) % points.size())
	_detail_box.add_child(chart)
	# Give each dot a larger hit area. Click only on release so closing the
	# menu cannot pass a new mouse press on to the scanner.
	var half := chart.custom_minimum_size.x * 0.5
	for i in points.size():
		var spot := Button.new()
		spot.name = "Site%d" % i
		spot.flat = true
		spot.focus_mode = Control.FOCUS_NONE
		spot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var ring := UITheme.panel_style(Color("#ffffff26"), UITheme.AMBER, 14)
		ring.set_content_margin_all(0)
		spot.add_theme_stylebox_override("hover", ring)
		spot.add_theme_stylebox_override("pressed", ring)
		# On wide-ranging patrols, nearby colonies may project only a few
		# pixels apart. Never cover another marker's centre with this button.
		var hit_side := 28.0
		for j in points.size():
			if i != j:
				hit_side = minf(hit_side, points[i].distance_to(points[j]) * half / radius)
		spot.size = Vector2.ONE * hit_side
		spot.position = (Vector2.ONE + (points[i] - center) / radius) * half - spot.size * 0.5
		spot.tooltip_text = SettingsManager.tr2("观察点 %d", "Site %d") % (i + 1)
		if not guide.active(id):
			spot.tooltip_text += "  ·  " + _visit_action(id)
		spot.pressed.connect(func() -> void: visit_requested.emit(id, i))
		chart.add_child(spot)
	var legend := UITheme.label(SettingsManager.tr2("%d 处可选  ·  点圆点前往，金色为下一站", "Choose from %d sites   ·   Next in gold") % points.size(), UITheme.FONT_BODY, UITheme.AMBER)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_box.add_child(legend)
	_detail_box.add_child(UITheme.spacer(12))


## Data-driven hint for a still-locked codex entry: group, habitats, depth band and
## body length — everything already stored in the species JSON.
func _undiscovered_clue(entry: Dictionary) -> String:
	var habitat_names := PackedStringArray()
	for habitat_id: Variant in entry.get("habitat", []):
		habitat_names.append(CreatureDatabase.habitat_label(String(habitat_id)))
	if habitat_names.is_empty():
		habitat_names.append(CreatureDatabase.habitat_label("open_ocean"))
	var size_cm: Variant = entry.get("size_cm", [0, 0])
	if entry.group == "coastal_flora":
		return " / ".join(habitat_names)+"\n"+entry.feature
	var depth_text := CreatureDatabase.depth_label(entry)
	var size_text := "—"
	if size_cm is Array and (size_cm as Array).size() >= 2:
		size_text = "%d–%d cm" % [int((size_cm as Array)[0]), int((size_cm as Array)[1])]
	if entry.has("size_basis"):
		var zone := " / ".join(habitat_names)
		if entry.habitat.has("deep_sea"):
			zone = SettingsManager.tr2("深海压缩展示区", "Compressed deep zone")
		return SettingsManager.tr2("%s  ·  栖深 %s\n模型参考 %s cm", "%s  ·  Depth %s\nModel reference %s cm") % [zone, depth_text, str(size_cm[1])]
	return SettingsManager.tr2(
		"类群 %s · 生境 %s\n常见深度 %s · 体长 %s · 活动节律 %s",
		"Group %s · Habitat %s\nDepth %s · Length %s · Activity %s") % [
		CreatureDatabase.group_label(String(entry.get("group", ""))),
		" / ".join(habitat_names),
		depth_text,
		size_text,
		CreatureDatabase.activity_label(String(entry.get("activity", ""))),
	]


func _habitat_names(entry: Dictionary) -> String:
	var names := PackedStringArray()
	for habitat_id: Variant in entry.get("habitat", []):
		names.append(CreatureDatabase.habitat_label(String(habitat_id)))
	return " / ".join(names)


func _names_from_ids(values: Variant) -> String:
	if not (values is Array) or (values as Array).is_empty():
		return "—"
	var names := PackedStringArray()
	for value: Variant in values:
		var id := String(value)
		if CreatureDatabase.has_species(id):
			names.append(CreatureDatabase.display_name(id))
		else:
			names.append(id.replace("_", " "))
	return ", ".join(names)


# ---------------------------------------------------------------------------
# Tasks page
# ---------------------------------------------------------------------------

# Prioritize distinctive field marks on a new player's first trip. Once
# those subjects are logged, continue with the rest of the matching list.
const INTRO_SUBJECTS := ["clownfish","green_sea_turtle","giant_tubeworm","blue_tang",
	"hammerhead_shark","manta_ray","bottlenose_dolphin","hawksbill_turtle",
	"barreleye","humpback_whale","red_mangrove","black_mangrove","white_mangrove",
	"lined_seahorse","ochre_sea_star","giant_barrel_sponge","blue_whale"]
var _task_hint: Label


func _show_task_hint(value: String) -> void:
	if is_instance_valid(_task_hint):
		_task_hint.text = value


func _next_subject(task: Dictionary, candidates: Array) -> String:
	var fallback := ""
	for id: String in candidates:
		if LearningSystem.is_discovered(id) or guide.site_count(id) == 0:
			continue
		if not CreatureDatabase.task_matches(task,CreatureDatabase.get_species(id)):
			continue
		if guide.active(id):
			return id
		if fallback.is_empty():
			fallback = id
	return fallback


func _build_tasks_page() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_host.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)

	var done := LearningSystem.completed_task_count()
	var total := CreatureDatabase.tasks.size()
	column.add_child(UITheme.label(SettingsManager.tr2("观测任务 · %d / %d 完成",
		"Observation tasks · %d / %d complete") % [done, total],
		UITheme.FONT_HEADING, UITheme.TEXT, true))
	_task_hint = UITheme.label(SettingsManager.tr2(
		"选择任务旁的物种前往观察，点一次左键记录。再次按 T 查看下一种。",
		"Choose a subject to visit. Click once to record, then press T for your next sighting."),
		UITheme.FONT_BODY, UITheme.TEXT_DIM)
	column.add_child(_task_hint)
	column.add_child(UITheme.spacer(4))
	var candidates := INTRO_SUBJECTS + Array(CreatureDatabase.catalogue_ids())

	for task: Variant in CreatureDatabase.tasks:
		if not (task is Dictionary):
			continue
		var entry: Dictionary = task
		var task_id := String(entry.get("id", ""))
		var progress := LearningSystem.task_progress(task_id)
		var is_done := LearningSystem.is_task_done(task_id)
		if is_done and progress.x < progress.y:
			# A finished task renders N/N, never the old "✔ 0/N" (QA-09).
			progress = Vector2i(progress.y, progress.y)
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UITheme.panel_style(
			Color(0.055, 0.157, 0.196, 0.9) if not is_done else Color(0.06, 0.22, 0.20, 0.9),
			UITheme.ACCENT_DIM if not is_done else UITheme.ACCENT, 8))
		column.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var header := HBoxContainer.new()
		box.add_child(header)
		var key := "name_zh" if SettingsManager.is_chinese() else "name_en"
		var title := UITheme.label(("✔ " if is_done else "") + String(entry.get(key, task_id)),
			UITheme.FONT_BODY, UITheme.ACCENT if is_done else UITheme.TEXT, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title)
		if not is_done and guide != null:
			var subject := _next_subject(entry,candidates)
			if not subject.is_empty():
				var label := "%s  ·  %s  ↗" % [CreatureDatabase.display_name(subject),_visit_action(subject)]
				var link := UITheme.button(label,visit_requested.emit.bind(subject,-1),255)
				link.name = "Go_" + task_id
				link.custom_minimum_size.y = 44
				link.add_theme_color_override("font_color",UITheme.accent_color())
				header.add_child(link)
		header.add_child(UITheme.label("%d / %d" % [progress.x, progress.y],
			UITheme.FONT_SMALL, UITheme.TEXT_DIM))
		var description := String(entry.get("description_zh" if SettingsManager.is_chinese()
			else "description_en", ""))
		var desc_label := UITheme.label(description, UITheme.FONT_SMALL, UITheme.TEXT_DIM)
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc_label)
		var bar := ProgressBar.new()
		bar.max_value = progress.y
		bar.value = progress.x
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		var fill := StyleBoxFlat.new()
		fill.bg_color = UITheme.ACCENT if is_done else UITheme.AMBER
		fill.set_corner_radius_all(3)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("#0b2a33")
		bg.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		box.add_child(bar)


# ---------------------------------------------------------------------------
# Quiz page
# ---------------------------------------------------------------------------

func _build_quiz_page() -> void:
	_quiz = preload("res://scripts/ui/quiz_panel.gd").new()
	_quiz.name = "QuizPanel"
	_quiz.theme = _theme
	_quiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quiz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quiz.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_quiz.inspect_species.connect(_show_quiz_subject)
	_page_host.add_child(_quiz)


func _show_quiz_subject(id: String) -> void:
	_search_text = ""
	_group_filter = ""
	_progress_filter = 0
	_selected_species = id
	set_page(Page.LIBRARY)


## Rebuild with a freshly generated theme (accessibility changes). The old version
## left the previous `_root` attached to the CanvasLayer forever.
func restyle() -> void:
	_clear_page()
	if _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null
	_theme = UITheme.make_theme()
	_build_shell()
	if _is_open:
		set_page(_page)
