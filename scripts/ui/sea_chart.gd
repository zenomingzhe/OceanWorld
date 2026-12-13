extends Control
## North-up chart. Use the ocean's static depth atlas, never a second 3D camera.
const Banks := preload("res://scripts/world/outer_reefs.gd")
const CENTRE := Vector2(124, 119)
const RADIUS := 108.0
const LOCAL_RANGE := 200.0
const INK := Color("#0a1d28")
const LIGHT := Color("#c1e1da")
const TOWER := Banks.ISLAND_CENTER + Banks.Island.TOWER
const GOLD := Color("#f3c985")

var overview := false
var _player: PlayerController
var _spots := {}
var _centre := Vector2.ZERO
var _position := Vector2.ZERO
var _yaw := 0.0
var _elapsed := 0.0
var _map := ShaderMaterial.new()
var _plate := StyleBoxFlat.new()


func _init() -> void:
	name = "SeaChart"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	size = Vector2(248, 274)
	position = Vector2(-266, 14)
	var disc := ColorRect.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.size = Vector2.ONE * RADIUS * 2
	disc.position = CENTRE - disc.size * 0.5
	disc.show_behind_parent = true
	_configure(_map)
	disc.material = _map
	add_child(disc)
	_plate.bg_color = Color(0.016, 0.085, 0.13, 0.9)
	_plate.set_corner_radius_all(13)


static func _configure(material: ShaderMaterial) -> void:
	material.shader = preload("res://shaders/sea_chart.gdshader")
	material.set_shader_parameter("cold_boundary", preload("res://scripts/world/ocean_ecology.gd").COLD_BOUNDARY)
	material.set_shader_parameter("limit", PlayerController.WORLD_HARD_LIMIT)


## A fixed chart for the library and the dive picker. Reuse the terrain atlas.
static func inset(terrain: TerrainBuilder, center: Vector2, radius: float, diameter: float,
		marks: Array[Vector2], highlight: int = 0) -> Control:
	var disc := ColorRect.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.custom_minimum_size = Vector2.ONE * diameter
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chart := ShaderMaterial.new()
	_configure(chart)
	chart.set_shader_parameter("centre", center)
	chart.set_shader_parameter("radius", radius)
	terrain.bind_depth_map(chart)
	disc.material = chart
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(overlay)
	overlay.draw.connect(func() -> void:
		var half := diameter * 0.5
		var origin := Vector2.ONE * half
		overlay.draw_arc(origin, half - 1, 0, TAU, 128, Color("#83d4e4aa"), 2.0, true)
		for i in 32:
			var direction := Vector2.UP.rotated(i * TAU / 32)
			overlay.draw_line(origin + direction * (half - 2), origin + direction * (half - (11 if i % 8 == 0 else 5)), LIGHT, 1.2, true)
		for i in marks.size():
			if i == highlight:
				continue
			var marker := origin + (marks[i] - center) / radius * half
			overlay.draw_circle(marker, 6.5, INK)
			overlay.draw_circle(marker, 4.5, LIGHT)
		if highlight >= 0 and highlight < marks.size():
			var selected := origin + (marks[highlight] - center) / radius * half
			overlay.draw_arc(selected, 12, 0, TAU, 40, GOLD, 1.5, true)
			overlay.draw_circle(selected, 8, INK)
			overlay.draw_circle(selected, 6, GOLD))
	return disc


func bind(player: PlayerController, terrain: TerrainBuilder) -> void:
	_player = player
	_spots = terrain.habitat_zones
	terrain.bind_depth_map(_map)
	_refresh()


func toggle_range() -> void:
	overview = not overview
	_refresh()


func _radius_m() -> float:
	return PlayerController.WORLD_HARD_LIMIT if overview else LOCAL_RANGE


func world_to_map(world: Vector3) -> Vector2:
	return CENTRE + (Vector2(world.x, world.z) - _centre) * (RADIUS / _radius_m())


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.08 or _player == null or not is_visible_in_tree():
		return
	_elapsed = 0
	var pos := _player.global_position
	if _position.distance_squared_to(Vector2(pos.x, pos.z)) > 0.01 or not is_equal_approx(_yaw, _player.rotation.y):
		_refresh()


func _refresh() -> void:
	if _player == null:
		return
	var pos := _player.global_position
	_position = Vector2(pos.x, pos.z)
	_centre = Vector2.ZERO if overview else _position
	_yaw = _player.rotation.y
	_map.set_shader_parameter("centre", _centre)
	_map.set_shader_parameter("radius", _radius_m())
	queue_redraw()


func _caption(at: Vector2, value: String, color: Color, font_size: int) -> void:
	var font := UITheme.bold_font()
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var available := 132.0 if color == GOLD else 95.0
	if at.y > 230 and width > available:
		font_size = maxi(10, floori(font_size * available / width))
		width = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := at - Vector2(width * 0.5, 0)
	draw_string_outline(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, INK)
	draw_string(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw() -> void:
	if _player == null:
		return
	draw_arc(CENTRE, RADIUS + 2, 0, TAU, 128, INK, 8, true)
	draw_arc(CENTRE, RADIUS, 0, TAU, 128, Color("#72b8ba"), 2, true)
	for i in 48:
		var d := Vector2.from_angle(i * TAU / 48)
		draw_line(CENTRE + d * (RADIUS - (8 if i % 4 == 0 else 4)), CENTRE + d * RADIUS, LIGHT, 1.4, true)
	_caption(CENTRE + Vector2(0, -84), "N", LIGHT, 17)

	var here := CENTRE + (_position - _centre) * (RADIUS / _radius_m())
	for id: String in _spots:
		if id == "lighthouse_island":
			continue
		var spot := world_to_map(_spots[id].center)
		if spot.distance_to(CENTRE) < RADIUS - 5 and spot.distance_to(here) > 10.0:
			draw_circle(spot, 4.6, INK, true, -1, true)
			draw_circle(spot, 2.8, LIGHT, true, -1, true)
			if id == "crescent_reef" and overview:
				_caption(spot + Vector2(2, -9), SettingsManager.tr2("月牙礁", "Reef"), LIGHT, 15)

	var beacon := world_to_map(TOWER)
	var mark := CENTRE + (beacon - CENTRE).limit_length(RADIUS - 8)
	if mark.distance_to(here) > 10:
		draw_circle(mark, 8, INK, true, -1, true)
		draw_colored_polygon(PackedVector2Array([mark + Vector2.UP * 7, mark + Vector2.RIGHT * 5,
			mark + Vector2.DOWN * 7, mark + Vector2.LEFT * 5]), GOLD)
	if overview:
		var label_pos := mark + Vector2(0, 26)
		if here.distance_to(label_pos - Vector2(0, 6)) < 32:
			label_pos = mark - Vector2(12, 17)
		_caption(label_pos, SettingsManager.tr2("灯塔岛", "Island"), GOLD, 15)
		var cold_label := CENTRE + Vector2(-20, 87)
		if here.distance_to(cold_label) > 33:
			_caption(cold_label, SettingsManager.tr2("冷水区", "Cold"), LIGHT, 14)
	var fwd := Vector2.UP.rotated(-_yaw)
	var right := fwd.orthogonal()
	var arrow := PackedVector2Array([here + fwd * 12, here - fwd * 8 + right * 8, here - fwd * 4,
		here - fwd * 8 - right * 8])
	draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	draw_polyline(arrow, INK, 2.5, true)

	draw_style_box(_plate, Rect2(0, 230, size.x, 42))
	var distance := _position.distance_to(Vector2(TOWER.x, TOWER.z))
	var label := SettingsManager.tr2("%s 灯塔 %d m", "%s Tower %d m") % [InputBindings.key_label("visit_island"), roundi(distance)]
	var scale_label := "%s  %d m" % [InputBindings.key_label("toggle_map"), int(_radius_m())]
	_caption(Vector2(75, 257), label, GOLD, 17)
	draw_line(Vector2(145, 240), Vector2(145, 262), Color("#446571"), 1)
	_caption(Vector2(196, 257), scale_label, LIGHT, 16)
