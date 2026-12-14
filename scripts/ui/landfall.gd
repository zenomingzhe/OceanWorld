extends CanvasLayer
## Show real initialization stages while the island and field guide are populated.
## Progress follows world construction, with no artificial hold on faster systems.
var _surface: Control
var _status: Label
var _bar: ColorRect


func _ready() -> void:
	layer = 121
	process_mode = Node.PROCESS_MODE_ALWAYS
	_surface = Control.new()
	_surface.theme = UITheme.make_theme()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_surface)
	var photo := TextureRect.new()
	photo.texture = load("res://assets/landfall.png")
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(photo)
	var shade := GradientTexture2D.new()
	shade.width = 8
	shade.height = 256
	shade.fill_to = Vector2.DOWN
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.,.38,.66,1.])
	shade.gradient.colors = PackedColorArray([Color("#031522a8"),Color("#0717222d"),Color("#04152124"),Color("#031522ff")])
	var scrim := TextureRect.new()
	scrim.texture = shade
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(scrim)
	var brand := _line("O C E A N   /   W O R L D",19,Color("#93f4e0"),.113)
	brand.add_theme_color_override("font_shadow_color", Color("#05223488"))
	_line(SettingsManager.tr2("海洋世界","OceanWorld"),68,Color("#fff6e5"),.192)
	_line(SettingsManager.tr2("群岛自然观察手册","An island naturalist’s field guide"),24,Color("#f0e3d4"),.262)
	var track := ColorRect.new()
	track.color = Color("#ccf7f540")
	track.anchor_left = .345
	track.anchor_right = .655
	track.anchor_top = .828
	track.anchor_bottom = .828
	track.offset_bottom = 3.
	_surface.add_child(track)
	_bar = ColorRect.new()
	_bar.color = Color("#89ecd7")
	_bar.anchor_bottom = 1.
	track.add_child(_bar)
	_status = _line("",21,Color("#e0f7f8"),.79)
	_line(SettingsManager.tr2("%s 初次接触    ·    对准生物，点一下左键记录    ·    %s 随堂题",
		"%s First encounter    ·    Aim and click to record    ·    %s Review") % [
		InputBindings.key_label("toggle_tasks"), InputBindings.key_label("review_species")],20,Color("#c5d6d8"),.897)


func _line(body: String, pt: int, tint: Color, y: float) -> Label:
	var label := UITheme.label(body,pt,tint,pt>=50)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.
	label.anchor_top = y
	label.anchor_bottom = y
	label.offset_top = -pt
	label.offset_bottom = pt
	_surface.add_child(label)
	return label


func stage(zh: String, en: String, fraction: float) -> void:
	_status.text = SettingsManager.tr2(zh,en)
	_bar.anchor_right = fraction
	await RenderingServer.frame_post_draw


func finish() -> void:
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if SettingsManager.get_value("motion_reduction",false):
		queue_free()
		return
	var fade := create_tween()
	fade.tween_property(_surface,"modulate:a",0.,.52).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(queue_free)
