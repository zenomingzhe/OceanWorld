extends Node
## Manual visual regression scene. Render all species through the real codex materials.
const Assets = preload("res://scripts/creatures/creature_assets.gd")
const THUMBNAILS := "res://assets/species_plates"


func _caption(viewport: SubViewport, caption: String, x: float, y: int, width: int,
		font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = align
	label.modulate = color
	label.position = Vector2(x, y)
	label.size.x = width
	viewport.add_child(label)


func _rule(viewport: SubViewport, y: int, color: Color) -> void:
	var rule := ColorRect.new()
	rule.color = color
	rule.size = Vector2(viewport.size.x - 68, 1)
	rule.position = Vector2(34, y)
	viewport.add_child(rule)


func _ready() -> void:
	var plates := OS.get_environment("OW_THUMBNAILS") == "1"
	var cell := Vector2i(144, 88) if plates else Vector2i(276, 202)
	var header := 0 if plates else 106
	var ids := Array(CreatureDatabase.catalogue_ids() if plates else CreatureDatabase.species_ids)
	var selection := OS.get_environment("OW_SHEET_SPECIES")
	if not selection.is_empty() and not plates:
		ids = Array(selection.split(",", false))
		for id: String in ids:
			if CreatureDatabase.get_species(id).is_empty():
				push_error("Unknown species %s" % id)
				get_tree().quit(1)
				return
	var columns := 4 if ids.size() <= 16 else (20 if ids.size() > 200 else 8)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var first := CreatureDatabase.get_species(a)
		var second := CreatureDatabase.get_species(b)
		if first.group != second.group:
			return first.group < second.group
		if Assets.body_plan(first) != Assets.body_plan(second):
			return Assets.body_plan(first) < Assets.body_plan(second)
		return first.name_latin < second.name_latin)
	if plates:
		columns = 26
	var rows := ceili(float(ids.size()) / columns)
	var viewport := SubViewport.new()
	viewport.size = cell * Vector2i(columns, rows) + Vector2i(0, header)
	viewport.own_world_3d = true
	viewport.transparent_bg = plates
	viewport.msaa_3d = Viewport.MSAA_4X if plates or ids.size() <= 200 else Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(viewport.size.y) / cell.y
	camera.position.z = 4.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#163247")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9bc7da")
	env.ambient_light_energy = 0.81 if plates else 0.61
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	camera.environment = env
	viewport.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, -27, 0)
	light.light_energy = 1.31 if plates else 1.07
	viewport.add_child(light)
	var mint := Color("#78e8ce")
	var slate := Color("#97bfce")
	if not plates:
		_caption(viewport, "海洋生物图谱", 37, 25, 330, 38, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		_caption(viewport, "OCEANWORLD    /    FIELD GUIDE", 320, 42, 520, 18, mint, HORIZONTAL_ALIGNMENT_LEFT)
		_caption(viewport, "%d  种" % ids.size(), viewport.size.x - 440, 30, 150, 32, mint, HORIZONTAL_ALIGNMENT_RIGHT)
		_caption(viewport, "模型按格缩放，非实际比例", viewport.size.x - 285, 43, 247, 17, slate, HORIZONTAL_ALIGNMENT_RIGHT)
		_rule(viewport, header - 4, mint)
		for row in range(1, rows):
			_rule(viewport, header + cell.y * row, Color("#245064"))
	for i in ids.size():
		var entry := CreatureDatabase.get_species(ids[i])
		var plant: bool = entry.group == "coastal_flora"
		var mesh: Mesh = preload("res://scripts/world/island_flora.gd").mesh(entry) if plant else Assets.mesh_for(entry["base_mesh"]).get("mesh")
		if not mesh:
			push_error("Missing mesh for " + ids[i])
			get_tree().quit(1)
			return
		var model := MeshInstance3D.new()
		model.mesh = mesh
		if not plant:
			model.material_override = Assets.standalone_material(entry, mesh)
		var pitch := Assets.preview_pitch(entry["base_mesh"])
		model.basis = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, Assets.preview_yaw(entry.base_mesh))
		var bounds := model.transform * mesh.get_aabb()
		model.scale = Vector3.ONE * minf(1.16 / bounds.size.x, 0.61 / bounds.size.y)
		if plates:
			model.scale = Vector3.ONE * minf(1.48 / bounds.size.x, .85 / bounds.size.y)
		var col := i % columns
		@warning_ignore("integer_division")
		var row := i / columns
		var width := mini(columns, ids.size() - row * columns)
		var x := (col + (0. if plates else (columns-width)*.5))*cell.x
		var y := header + row * cell.y
		var center := Vector3((x + .5 * cell.x - .5 * viewport.size.x) / cell.y,
			(.5 * viewport.size.y - y - (cell.y * .5 if plates else 75.)) / cell.y, 0)
		model.position = center - bounds.get_center() * model.scale.x
		viewport.add_child(model)
		if plates:
			continue
		_caption(viewport, entry.name_zh, x, y + 142, cell.x, 18, Color("#dbf1f6"))
		_caption(viewport, entry.name_latin, x, y + 168, cell.x, 13, slate)
	for frame in 6:
		await RenderingServer.frame_post_draw
	var file := "models.png" if selection.is_empty() else "selection.png"
	var path := ProjectSettings.globalize_path("res://exports/qa/" + file)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if plates:
		path = ProjectSettings.globalize_path(THUMBNAILS + ".png")
	var result := viewport.get_texture().get_image().save_png(path)
	if plates and result == OK:
		var index := Resource.new()
		index.set_meta("ids", PackedStringArray(ids))
		index.set_meta("cell", cell)
		index.set_meta("columns", columns)
		result = ResourceSaver.save(index, THUMBNAILS + ".tres")
	print("MODEL_SHEET species=%d output=%s result=%s" % [ids.size(), path, error_string(result)])
	get_tree().quit(0 if result == OK else 1)
