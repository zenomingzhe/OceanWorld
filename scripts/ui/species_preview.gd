class_name SpeciesPreview
extends SubViewportContainer
## Small turntable viewer for the codex knowledge card.
##
## Renders the species' base mesh in its own `SubViewport` with a neutral studio
## rig, so the card shows a real 3D model the player can spin — not a screenshot.

const Assets := preload("res://scripts/creatures/creature_assets.gd")
const VIEW_SIZE := Vector2(480, 300)

var _viewport: SubViewport
var _camera: Camera3D
var _pivot: Node3D
var _model: Node3D
var _material: ShaderMaterial
var _species_id := ""
var _auto_spin := 0.21
var _drag := false
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	stretch = true
	custom_minimum_size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.size = Vector2i(VIEW_SIZE)
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#163a50")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#6d93a8")
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, -140, 0)
	key.light_energy = 1.23
	key.light_color = Color("#fff4dd")
	_viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 40, 0)
	fill.light_energy = 0.57
	fill.light_color = Color("#8fc4e0")
	_viewport.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-62, 166, 0)
	rim.light_color = Color("#b7ebf4")
	rim.light_energy = .81
	_viewport.add_child(rim)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.position = Vector3(0.0, 0.0, 4.2)
	_viewport.add_child(_camera)

	_pivot = Node3D.new()
	_viewport.add_child(_pivot)


func _process(delta: float) -> void:
	if _model != null:
		if not _drag:
			_yaw += _auto_spin * delta
		_model.basis = Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.UP, _yaw)
	if _material != null:
		_material.set_shader_parameter("swim_time", Time.get_ticks_msec() * 0.001)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_drag = button.pressed
			accept_event()
	elif event is InputEventMouseMotion and _drag:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * 0.012
		_pitch = clampf(_pitch - motion.relative.y * 0.008, -0.7, 0.7)
		accept_event()


func show_species(species_id: String) -> void:
	if species_id == _species_id and _model != null:
		return
	_species_id = species_id
	_clear_model()
	var entry := CreatureDatabase.get_species(species_id)
	if entry.is_empty():
		return

	var base_mesh := String(entry["base_mesh"])
	var plant: bool = entry.group=="coastal_flora"
	var mesh_info := {"mesh":preload("res://scripts/world/island_flora.gd").mesh(entry)} if plant else Assets.mesh_for(base_mesh)
	var mesh: Mesh = mesh_info.get("mesh")
	if mesh == null:
		var placeholder := UITheme.label("[模型生成中] %s" % base_mesh, UITheme.FONT_SMALL, UITheme.TEXT_FAINT)
		_viewport.add_child(placeholder)
		return

	var node := MeshInstance3D.new()
	node.mesh = mesh
	# The turntable supplies its own clock while the game is paused.
	if not plant:
		_material = Assets.standalone_material(entry, mesh, true)
		node.material_override = _material
	_model = Node3D.new()
	_model.add_child(node)
	_pivot.add_child(_model)

	# Frame the mesh: scale to a unit box and pull the camera back accordingly.
	var aabb := mesh.get_aabb()
	var extent := maxf(maxf(aabb.size.x, aabb.size.y), aabb.size.z)
	if extent < 0.0001:
		extent = 1.0
	var fit := minf(2.74 / extent, 1.93 / maxf(aabb.size.y, aabb.size.x))
	node.scale = Vector3.ONE * fit
	node.position = -aabb.get_center() * fit
	_camera.position = Vector3(0.0, 0.0, 3.4)
	_yaw = Assets.preview_yaw(base_mesh)
	_pitch = Assets.preview_pitch(base_mesh)


func _clear_model() -> void:
	_material = null
	for child in _viewport.get_children():
		if child is Label:
			child.queue_free()
	if _model != null:
		_model.queue_free()
		_model = null
