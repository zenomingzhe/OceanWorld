class_name TerrainBuilder
extends Node3D
## Builds the sea floor: coastal and offshore habitat tiles, a safety floor, and MultiMesh-scattered
## reef props (coral, kelp, seagrass, rocks, shipwrecks).
##
## Props are placed by ray-casting onto the terrain collider, so they always sit on
## the actual surface regardless of what the Blender heightfield looks like.
## Everything shares the two "wash" materials (`caustics.gdshader`, `kelp_sway.gdshader`)
## so assets from different builders still read as one world.

signal terrain_ready

const OuterReefs := preload("res://scripts/world/outer_reefs.gd")
const ENV_DIR := "res://assets/environment"
const TILE_SIZE := 300.0
const BASE_FLOOR_Y := -70.0
## The original 300 m habitat spans 360 m. The surrounding slope adds 35 m per side.
const TILE_SCALE := 1.2
## Never let a prop (or its coral branches / kelp blades) poke through the water
## surface: prop tops are capped this far below y = 0. The swell dips to about -0.96 m
## in a calm sea, so the cap sits below that trough; giant kelp stopping just under
## the surface is also what it does in reality.
const PROP_SURFACE_MARGIN := 1.0
## Replicated edge pixels separating depth tiles in the water atlas.
const WATER_MAP_PAD := 1

## Terrain tiles. `top_y` is the desired y of the shallowest point of the tile.
const HABITATS := [
	{
		"id": "coral_reef",
		"mesh": "terrain_reef",
		"center": Vector3(0.0, 0.0, 0.0),
		"top_y": -3.2,
	},
	{
		"id": "kelp_forest",
		"mesh": "terrain_kelp_forest",
		"center": Vector3(0.0, 0.0, 430.0),
		"top_y": -9.0,
	},
	{
		"id": "sandy_flat",
		"mesh": "terrain_open_sand",
		"center": Vector3(0.0, 0.0, -430.0),
		"top_y": -21.0,
	},
]

## Counts are totals per habitat. Placement is grouped in HabitatLayout.
const PROP_TABLES := {
	"lighthouse_island": [
		{"mesh": "seagrass", "count": 1280, "scale": [0.8, 1.95], "plant": true,
			"color": "#328053", "alt": "#bbcb4c", "sink": 0.06, "shadow": false},
		{"mesh": "coral_branching_prop", "count": 338, "scale": [0.45, 1.38],
			"color": "#d96d48", "alt": "#f4af92", "sink": 0.09},
		{"mesh": "rock_a", "count": 235, "scale": [0.45, 1.65],
			"color": "#796c61", "alt": "#97875a", "sink": 0.28},
	],
	"crescent_reef": [
		{"mesh": "coral_table", "count": 195, "scale": [0.58, 1.74],
			"color": "#cc716e", "alt": "#fabc66", "sink": 0.1},
		{"mesh": "coral_fan", "count": 216, "scale": [0.68, 1.6],
			"color": "#b34452", "alt": "#f1ae64", "sink": 0.09, "sway": true},
		{"mesh": "coral_tube", "count": 123, "scale": [0.58, 1.24],
			"color": "#7542ac", "alt": "#f099b9", "sink": 0.09},
		{"mesh": "rock_b", "count": 144, "scale": [0.65, 1.48],
			"color": "#716863", "alt": "#8c7354", "sink": 0.19},
	],
	"seagrass_meadow": [
		{"mesh": "seagrass", "count": 3600, "scale": [1.35, 3.35], "plant": true,
			"color": "#176239", "alt": "#bcd745", "sink": 0.06, "shadow": false},
		{"mesh": "rock_a", "count": 163, "scale": [0.36, 1.25],
			"color": "#867a53", "alt": "#7c9053", "sink": 0.2},
		{"mesh": "coral_fan", "count": 43, "scale": [0.42, 0.86],
			"color": "#ae733b", "alt": "#ffbf55", "sink": 0.09, "sway": true},
	],
	"rocky_reef": [
		{"mesh": "rock_c", "count": 214, "scale": [0.46, 1.42],
			"color": "#293041", "alt": "#6d5254", "sink": 0.62},
		{"mesh": "rock_b", "count": 475, "scale": [0.75, 2.32],
			"color": "#474458", "alt": "#856a68", "sink": 0.45},
		{"mesh": "kelp", "count": 147, "scale": [0.32, 0.83],
			"color": "#4b411c", "alt": "#c99535", "sink": 0.13, "plant": true, "shadow": false},
		{"mesh": "coral_fan", "count": 240, "scale": [0.67, 1.61],
			"color": "#c63639", "alt": "#ff9547", "sink": 0.14, "sway": true},
	],
	"sponge_garden": [
		{"mesh": "rock_b", "count": 227, "scale": [0.47, 1.55],
			"color": "#553955", "alt": "#92595e", "sink": 0.38},
		{"mesh": "coral_tube", "count": 725, "scale": [0.82, 2.64],
			"color": "#a43a77", "alt": "#ff9529", "sink": 0.14, "shadow": false},
		{"mesh": "coral_fan", "count": 160, "scale": [1.18, 2.37],
			"color": "#7240a2", "alt": "#e967bc", "sink": 0.17, "sway": true},
		{"mesh": "coral_table", "count": 103, "scale": [0.72, 1.43],
			"color": "#563575", "alt": "#d784bb", "sink": 0.23},
	],
	"coral_reef": [
		{"mesh": "coral_branching_prop", "count": 1148, "scale": [0.41, 1.57],
			"color": "#d65642", "alt": "#ffae55", "sink": 0.18},
		{"mesh": "coral_fan", "count": 492, "scale": [0.8, 1.7],
			"color": "#8c4456", "alt": "#d57860", "sink": 0.12, "sway": true},
		{"mesh": "coral_table", "count": 492, "scale": [0.7, 1.5],
			"color": "#81544b", "alt": "#c48a72", "sink": 0.12},
		{"mesh": "coral_tube", "count": 660, "scale": [0.7, 1.6],
			"color": "#873f39", "alt": "#d28e49", "sink": 0.15, "shadow": false},
		{"mesh": "rock_a", "count": 830, "scale": [0.7, 2.0],
			"color": "#54595e", "alt": "#6d6a5f", "sink": 0.25},
		{"mesh": "rock_c", "count": 120, "scale": [0.42, 0.96],
			"color": "#334748", "alt": "#716556", "sink": 0.55},
		{"mesh": "rock_b", "count": 328, "scale": [0.8, 1.6],
			"color": "#4b5055", "alt": "#625f57", "sink": 0.30},
		{"mesh": "seagrass", "count": 3600, "scale": [0.7, 1.5],
			"color": "#184834", "alt": "#78ad46", "sink": 0.05, "plant": true,
			"shadow": false},
	],
	"kelp_forest": [
		{"mesh": "kelp", "count": 910, "scale": [0.47, 1.48],
			"color": "#174437", "alt": "#9aa438", "sink": 0.0, "plant": true,
			"shadow": false},
		{"mesh": "rock_b", "count": 320, "scale": [0.68, 1.65],
			"color": "#4a4f54", "alt": "#5f5c54", "sink": 0.30},
		{"mesh": "rock_c", "count": 93, "scale": [0.48, 1.12],
			"color": "#42474c", "alt": "#585349", "sink": 0.40},
		{"mesh": "coral_fan", "count": 260, "scale": [0.8, 1.5],
			"color": "#8a4a63", "alt": "#b5734a", "sink": 0.12, "sway": true},
		{"mesh": "seagrass", "count": 2340, "scale": [0.8, 1.6],
			"color": "#184834", "alt": "#78ad46", "sink": 0.05, "plant": true,
			"shadow": false},
	],
	"sandy_flat": [
		{"mesh": "rock_a", "count": 430, "scale": [0.7, 2.0],
			"color": "#55585c", "alt": "#6b675c", "sink": 0.25},
		{"mesh": "rock_b", "count": 115, "scale": [0.8, 1.7],
			"color": "#4d5156", "alt": "#615d54", "sink": 0.30},
		{"mesh": "seagrass", "count": 1180, "scale": [0.7, 1.4],
			"color": "#335c26", "alt": "#4f7d2e", "sink": 0.05, "plant": true,
			"shadow": false},
		{"mesh": "coral_tube", "count": 98, "scale": [0.6, 1.2],
			"color": "#9a5866", "alt": "#bf8a4e", "sink": 0.15, "shadow": false},
	],
}

## One-off landmarks: mesh name -> habitat it belongs to.
const LANDMARKS := [
	{"mesh": "shipwreck", "habitat": "kelp_forest", "offset": Vector3(-62.0, 0.0, 44.0),
		"yaw_deg": 34.0, "scale": 1.0},
	{"mesh": "shipwreck", "habitat": "sandy_flat", "offset": Vector3(58.0, 0.0, -70.0),
		"yaw_deg": -118.0, "scale": 0.78},
]

## habitat id -> { "center": Vector3, "radius": float, "top_y": float }
var habitat_zones: Dictionary = {}
## Habitat nodes, keyed by habitat id.
var habitat_nodes: Dictionary = {}
var _tiles: Array[Dictionary] = []
## CPU-side copy of every scattered prop instance. The MultiMesh instance buffer
## cannot be read back on the headless renderer, so the creature obstacle cache and
## the `OW_SELFTEST=boids` grounding checks read these records instead.
## Each record: { "name", "position": Vector3, "scale": float, "radius": float
## (xz half size), "center_y": float (obstacle sphere offset), "height": float }.
var flora: Array[Dictionary] = []
var _plant_cells := {}


func plants_in_view(origin: Vector3) -> Array[Dictionary]:
	var cell := Vector2i(floori(origin.x / 40.), floori(origin.z / 40.))
	var local: Array[Dictionary] = []
	for x in range(cell.x-1, cell.x+2):
		for z in range(cell.y-1, cell.y+2):
			var key := Vector2i(x,z)
			if _plant_cells.has(key):
				local.append_array(_plant_cells[key])
	return local

var prop_records: Array[Dictionary] = []
var seabed := preload("res://scripts/world/seabed_layout.gd").new()
var _landmark_material: ShaderMaterial
var _plant_materials: Array[ShaderMaterial] = []
var _prop_group_count := 0
var _elapsed := 0.0
var _ready_done := false

# --- 解析水深图（VISUAL_QA V17 浅水通透） -----------------------------------
## 单个 float 纹理里并排放着每块地形的高度场（R = 世界 y）。Ocean 着色器
## 直接据此算出真实水深：透明 pass 里屏幕深度纹理读到的是水面自身深度
## （thickness≈0），解析高度图绕开了这个限制，且不需要任何额外渲染 pass。
var _water_map: ImageTexture
var _water_map_world_rects: Array = []
var _water_map_uv_rects: Array = []
var _water_map_grid := 0
var _water_map_register_attempts := 0


func _ready() -> void:
	if OS.get_environment("OW_FRAME_PROFILE") == "1": print("PROFILE terrain_start_ms=",Time.get_ticks_msec())
	_build_base_floor()
	for habitat: Dictionary in HABITATS:
		_build_habitat_tile(habitat)
	for habitat: Dictionary in OuterReefs.HABITATS:
		_build_habitat_tile(habitat)
	# V17：地形网格建好后立刻烘焙解析水深图，并推给已存在的海洋。
	_build_water_depth_map()
	_register_water_depth_map()
	# Colliders need one physics step before ray-casts can hit them.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if OS.get_environment("OW_FRAME_PROFILE") == "1": print("PROFILE elevations_ready_ms=",Time.get_ticks_msec())
	prop_records.clear()
	OuterReefs.Island.new().decorate(self, OuterReefs.ISLAND_CENTER)
	preload("res://scripts/world/island_flora.gd").new().populate(self)
	for plant in flora:
		var p: Vector3 = plant.position
		_plant_cells.get_or_add(Vector2i(floori(p.x / 40.), floori(p.z / 40.)), []).append(plant)
	if OS.get_environment("OW_FRAME_PROFILE") == "1": print("PROFILE flora_ready_ms=",Time.get_ticks_msec())
	_place_landmarks()
	for habitat: Dictionary in HABITATS + OuterReefs.HABITATS:
		_scatter_props(habitat)
	_build_trench_outcrops()
	_build_deep_banks()
	_scatter_pebbles()
	_ready_done = true
	if OS.get_environment("OW_FRAME_PROFILE") == "1": print("PROFILE seabed_ready_ms=",Time.get_ticks_msec())
	terrain_ready.emit()
	print("[Terrain] %d habitat tiles, %d props groups, base floor at y=%.0f, water map %s"
		% [_tiles.size(), _prop_group_count + _plant_materials.size(), BASE_FLOOR_Y,
			("%dx%d" % [_water_map_grid, _water_map_world_rects.size()]) if _water_map != null else "unavailable"])
	if OS.get_environment("OW_SELFTEST") == "terrain":
		_report_continuity()


func _process(delta: float) -> void:
	_elapsed += delta
	for material: ShaderMaterial in _plant_materials:
		material.set_shader_parameter("sway_time", _elapsed)


func set_wind(direction: Vector2, strength: float) -> void:
	var wind := Vector2.RIGHT if direction.is_zero_approx() else direction.normalized()
	for material: ShaderMaterial in _plant_materials:
		material.set_shader_parameter("wind_direction", wind)
		material.set_shader_parameter("wind_strength", clampf(strength, 0.0, 1.0))


# ---------------------------------------------------------------------------
# Terrain tiles
# ---------------------------------------------------------------------------

func _build_habitat_tile(habitat: Dictionary) -> void:
	var mesh_name := String(habitat.get("mesh", ""))
	var mesh: Mesh = OuterReefs.build(habitat.id, BASE_FLOOR_Y, TILE_SCALE) if mesh_name.is_empty() \
		else _load_environment_mesh(mesh_name).get("mesh")
	var geometry := _tile_geometry(mesh, habitat)
	if geometry.is_empty() and mesh != null and not mesh_name.is_empty():
		# Reload the resource itself, bypassing both caches, before giving up on a tile.
		_mesh_cache.erase(mesh_name)
		mesh = _load_environment_mesh(mesh_name, ResourceLoader.CACHE_MODE_IGNORE_DEEP).get("mesh")
		geometry = _tile_geometry(mesh, habitat)
	if geometry.is_empty():
		push_warning("[Terrain] Using fallback plane for invalid mesh: %s" % mesh_name)
		mesh = _fallback_tile_mesh()["mesh"]
		geometry = _tile_geometry(mesh, habitat)
	mesh = geometry.mesh
	var tile_verts: PackedVector3Array = geometry["vertices"]
	var node := MeshInstance3D.new()
	node.name = "Terrain_%s" % habitat["id"]
	node.mesh = mesh
	var ground := _terrain_material()
	for key: String in habitat.get("substrate", {}):
		ground.set_shader_parameter(key, habitat.substrate[key])
	node.material_override = ground
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)

	var aabb := mesh.get_aabb()
	node.position = habitat["center"]
	node.scale = Vector3(TILE_SCALE, 1.0, TILE_SCALE)

	# The height map uses unit cells, with uniform physics scale matching the
	# horizontal vertex spacing. Heights are pre-divided by that same spacing.
	var body := StaticBody3D.new()
	body.name = "TerrainBody_%s" % habitat["id"]
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.position = node.position
	var shape := CollisionShape3D.new()
	shape.shape = geometry["collision"]
	shape.scale = Vector3.ONE * float(geometry["spacing"])
	body.add_child(shape)

	# The habitat query radius must use the *world* size, otherwise creature
	# placement falls back to a 63 m ring in the middle of a 360 m tile.
	var zone_radius := TILE_SIZE * TILE_SCALE * 0.5
	habitat_zones[String(habitat["id"])] = {
		"center": node.position,
		"radius": habitat.get("radius", zone_radius),
		"top_y": node.position.y + aabb.end.y,
		"bottom_y": node.position.y + aabb.position.y,
	}
	habitat_nodes[String(habitat["id"])] = node
	_tiles.append({"habitat": habitat.id, "node": node, "aabb": aabb, "vertices": tile_verts})


func _build_base_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(7000.0, 7000.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24

	var node := MeshInstance3D.new()
	node.name = "BaseFloor"
	node.mesh = plane
	node.position = Vector3(0.0, BASE_FLOOR_Y, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := _terrain_material()
	material.set_shader_parameter("sand_color", Color("#4d4a40"))
	material.set_shader_parameter("sand_dark", Color("#2e2c26"))
	material.set_shader_parameter("algae_amount", 0.12)
	material.set_shader_parameter("caustic_strength", 0.25)
	node.material_override = material
	add_child(node)

	# Infinite-floor collision: cheap and guaranteed, no trimesh needed.
	var body := StaticBody3D.new()
	body.name = "BaseFloorBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var boundary := WorldBoundaryShape3D.new()
	boundary.plane = Plane(Vector3.UP, BASE_FLOOR_Y)
	shape.shape = boundary
	body.add_child(shape)
	body.position = Vector3.ZERO
	add_child(body)


## The Blender tiles are regular square heightfields. Read the vertices directly
## instead of expanding 614,400 triangle indices for each physics surface.
func _tile_geometry(mesh: Mesh, habitat: Dictionary = {}) -> Dictionary:
	if mesh == null or mesh.get_surface_count() != 1:
		return {}
	var arrays := mesh.surface_get_arrays(0)
	if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return {}
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var side := roundi(sqrt(float(points.size())))
	var bounds := mesh.get_aabb()
	if side < 2 or side * side != points.size() or not is_equal_approx(bounds.size.x, bounds.size.z):
		return {}
	var spacing := bounds.size.x * TILE_SCALE / (side - 1)
	if not is_finite(spacing) or spacing <= 0.0:
		return {}
	var heights := _heightfield_from_vertices(points, bounds, side)
	for i in heights.size():
		if not is_finite(heights[i]) or absf(heights[i]) > 100.0:
			return {}
	if habitat.has("mesh"):
		var shelf := preload("res://scripts/world/shelf_terrain.gd").mainland(
			heights, side, float(habitat.top_y) - bounds.end.y, habitat.center.z, TILE_SCALE, BASE_FLOOR_Y)
		return _tile_geometry(shelf)
	for i in heights.size():
		heights[i] /= spacing
	var collision := HeightMapShape3D.new()
	collision.map_width = side
	collision.map_depth = side
	collision.map_data = heights
	return {"mesh": mesh, "vertices": points, "collision": collision, "spacing": spacing}


func _bind_surfaces(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sand_tile", preload("res://assets/surfaces/coast_sand_03_albedo.jpg"))
	material.set_shader_parameter("sand_relief", preload("res://assets/surfaces/coast_sand_03_normal.jpg"))
	material.set_shader_parameter("gravel_tile", preload("res://assets/surfaces/rocky_terrain_03_albedo.jpg"))
	material.set_shader_parameter("gravel_relief", preload("res://assets/surfaces/rocky_terrain_03_normal.jpg"))
	material.set_shader_parameter("reef_tile", preload("res://assets/surfaces/mossy_rock_albedo.jpg"))
	material.set_shader_parameter("reef_relief", preload("res://assets/surfaces/mossy_rock_normal.jpg"))
	material.set_shader_parameter("basalt_tile", preload("res://assets/surfaces/rock_face_03_albedo.jpg"))
	material.set_shader_parameter("basalt_relief", preload("res://assets/surfaces/rock_face_03_normal.jpg"))
	material.set_shader_parameter("grass_tile", preload("res://assets/surfaces/leafy_grass_albedo.jpg"))
	material.set_shader_parameter("grass_relief", preload("res://assets/surfaces/leafy_grass_normal.jpg"))


func _terrain_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/caustics.gdshader")
	_bind_surfaces(material)
	material.set_shader_parameter("water_level", 0.0)
	material.set_shader_parameter("is_prop", false)
	return material


# ---------------------------------------------------------------------------
# Analytic water-depth map
# ---------------------------------------------------------------------------
# VISUAL_QA V17 (shallow-water transparency): the ocean is a *transparent*
## spatial material, so reading `hint_depth_texture` inside its fragment shader
## returns the water's own depth (thickness ≈ 0) instead of the seabed's.
## Instead of an extra depth prepass / SubViewport, the seabed height is baked
## once from the tile vertex buffers into a small float atlas and sampled
## analytically by the ocean shader. One texture fetch per water pixel, no
## render pass, and it also gives the shader a real thickness for shallow tint,
## alpha and shore foam.

## Build the seabed height atlas. The Blender tiles are regular square
## heightfields, so the heights can be read directly from ARRAY_VERTEX — no
## raycasts, no second render pass, and far cheaper than a SubViewport prepass.
func _build_water_depth_map() -> void:
	var samples: Array = []
	for entry: Dictionary in _tiles:
		var node: MeshInstance3D = entry["node"]
		if node == null or node.mesh == null:
			continue
		var verts: PackedVector3Array = entry["vertices"]
		entry.erase("vertices")
		if verts.size() < 16:
			continue
		samples.append({
			"verts": verts,
			"aabb": entry["aabb"],
			"node": node,
			"side": int(round(sqrt(float(verts.size())))),
		})
	if samples.is_empty():
		return

	# Keep each heightfield at native resolution inside a padded atlas cell.
	var max_side := 0
	for sample: Dictionary in samples:
		max_side = maxi(max_side, sample.side)
	var block := max_side + WATER_MAP_PAD * 2
	var atlas_w := block * samples.size()
	var atlas := Image.create(atlas_w, block, false, Image.FORMAT_RF)
	var world_rects: Array = []
	var uv_rects: Array = []
	for index in range(samples.size()):
		var sample: Dictionary = samples[index]
		var side := int(sample.side)
		var heights := _heightfield_from_vertices(
			sample["verts"] as PackedVector3Array, sample["aabb"] as AABB, side)
		var node: MeshInstance3D = sample["node"]
		var left := index * block + WATER_MAP_PAD
		for gz in range(side):
			for gx in range(side):
				atlas.set_pixel(left + gx, WATER_MAP_PAD + gz,
					Color(heights[gz * side + gx] + node.global_position.y, 0.0, 0.0, 1.0))
		# Duplicate the 1-texel border so linear filtering can never blend two
		# different tiles into one water-depth reading.
		for gx in range(side):
			atlas.set_pixel(left + gx, WATER_MAP_PAD - 1,
				atlas.get_pixel(left + gx, WATER_MAP_PAD))
			atlas.set_pixel(left + gx, WATER_MAP_PAD + side,
				atlas.get_pixel(left + gx, WATER_MAP_PAD + side - 1))
		for gz in range(side + WATER_MAP_PAD * 2):
			atlas.set_pixel(left - 1, WATER_MAP_PAD - 1 + gz,
				atlas.get_pixel(left, WATER_MAP_PAD - 1 + gz))
			atlas.set_pixel(left + side, WATER_MAP_PAD - 1 + gz,
				atlas.get_pixel(left + side - 1, WATER_MAP_PAD - 1 + gz))

		var aabb: AABB = sample["aabb"]
		var origin: Vector3 = node.global_position
		# The tile is stretched horizontally by TILE_SCALE, so the world rectangle the
		# ocean samples must be stretched too (height samples are already in metres).
		world_rects.append(Vector4(
			origin.x + aabb.position.x * TILE_SCALE,
			origin.z + aabb.position.z * TILE_SCALE,
			maxf(aabb.size.x * TILE_SCALE, 0.001),
			maxf(aabb.size.z * TILE_SCALE, 0.001)))
		uv_rects.append(Vector4(
			(float(index * block + WATER_MAP_PAD) + 0.5) / float(atlas_w),
			(float(WATER_MAP_PAD) + 0.5) / float(block),
			float(side - 1) / float(atlas_w),
			float(side - 1) / float(block)))

	_water_map = ImageTexture.create_from_image(atlas)
	_water_map_world_rects = world_rects
	_water_map_uv_rects = uv_rects
	_water_map_grid = max_side
	# 自检用：地形块/网格尺寸写进启动日志，方便确认水深图没有退化成兜底高度。
	print("[Terrain] water depth map: %d blocks, %dx%d, atlas %dx%d" % [
		samples.size(), max_side, max_side, atlas_w, block])


## Bin the tile vertices into a regular `n`×`n` height grid (local space).
func _heightfield_from_vertices(verts: PackedVector3Array, aabb: AABB, n: int) -> PackedFloat32Array:
	var grid := PackedFloat32Array()
	grid.resize(n * n)
	grid.fill(-99999.0)
	var inv_w := 1.0 / maxf(aabb.size.x, 0.001)
	var inv_d := 1.0 / maxf(aabb.size.z, 0.001)
	var samples := 0
	for v: Vector3 in verts:
		var fx := clampf((v.x - aabb.position.x) * inv_w, 0.0, 1.0)
		var fz := clampf((v.z - aabb.position.z) * inv_d, 0.0, 1.0)
		var gx := clampi(roundi(fx * float(n - 1)), 0, n - 1)
		var gz := clampi(roundi(fz * float(n - 1)), 0, n - 1)
		var index := gz * n + gx
		if grid[index] < -90000.0:
			grid[index] = v.y
			samples += 1
		else:
			# Split vertices (rare) are averaged instead of overwritten.
			grid[index] = (grid[index] + v.y) * 0.5
	# A regular heightfield fills every cell; fill the few gaps that a
	# non-square export can leave, so the ocean never samples "no data".
	if samples == grid.size():
		return grid
	for _pass in range(6):
		var snapshot := grid.duplicate()
		var holes := 0
		for gz in range(n):
			for gx in range(n):
				var index := gz * n + gx
				if snapshot[index] >= -90000.0:
					continue
				holes += 1
				var sum := 0.0
				var count := 0
				for oz in range(-1, 2):
					for ox in range(-1, 2):
						if ox == 0 and oz == 0:
							continue
						var nx := gx + ox
						var nz := gz + oz
						if nx < 0 or nz < 0 or nx >= n or nz >= n:
							continue
						var neighbor: float = snapshot[nz * n + nx]
						if neighbor >= -90000.0:
							sum += neighbor
							count += 1
				if count > 0:
					grid[index] = sum / float(count)
		if holes == 0:
			break
	# Anything still empty (should not happen) falls back to the mean height.
	var sum_all := 0.0
	var count_all := 0
	for value in grid:
		if value >= -90000.0:
			sum_all += value
			count_all += 1
	var mean := sum_all / float(maxi(count_all, 1))
	for index in range(grid.size()):
		if grid[index] < -90000.0:
			grid[index] = mean
	return grid


## Hand the baked map to the ocean. main.gd spawns the ocean before the terrain,
## but stay defensive with a few deferred retries.
func _register_water_depth_map() -> void:
	if _water_map == null:
		return
	var ocean := _find_ocean()
	if ocean == null:
		if _water_map_register_attempts < 60:
			_water_map_register_attempts += 1
			call_deferred("_register_water_depth_map")
		return
	ocean.call("set_water_depth_map", self)


func bind_depth_map(material: ShaderMaterial) -> void:
	if material == null or _water_map == null:
		return
	# Keep the capacity in sync with seabed.gdshaderinc.
	const MAX_TILES := 12
	assert(_water_map_world_rects.size() == _water_map_uv_rects.size() and _water_map_world_rects.size() <= MAX_TILES)
	var worlds := PackedVector4Array(_water_map_world_rects)
	var uvs := PackedVector4Array(_water_map_uv_rects)
	worlds.resize(MAX_TILES)
	uvs.resize(MAX_TILES)
	material.set_shader_parameter("terrain_world", worlds)
	material.set_shader_parameter("terrain_uv", uvs)
	material.set_shader_parameter("terrain_count", _water_map_world_rects.size())
	material.set_shader_parameter("terrain_height_map", _water_map)
	material.set_shader_parameter("seabed_fallback_height", BASE_FLOOR_Y)


func _find_ocean() -> Node:
	var scene := get_tree().current_scene
	var root: Node = scene if scene != null else get_tree().root
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.has_method("set_water_depth_map"):
			return node
		for child in node.get_children():
			stack.append(child)
	return null


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------

func _scatter_props(habitat: Dictionary) -> void:
	var habitat_id := String(habitat["id"])
	var palette := {"caldera_isle":"rocky_reef", "tidal_isle":"seagrass_meadow", "sunring_atoll":"lighthouse_island"}
	var table: Array = PROP_TABLES.get(palette.get(habitat_id, habitat_id), []).duplicate(true)
	if palette.has(habitat_id):
		for row: Dictionary in table:
			row.count = roundi(row.count * (.52 if habitat_id == "sunring_atoll" else .31))
	var offshore := not habitat.has("mesh")
	table.append_array([
		{"mesh": "rock_b", "count": 64 if offshore else 185, "scale": [1.12, 2.45],
			"color": "#4e5358", "alt": "#887562", "ledge": true},
		{"mesh": "rock_a", "count": 128 if offshore else 390, "scale": [0.45, 1.75],
			"color": "#535961", "alt": "#778076", "ledge": true},
	])
	var center: Vector3 = habitat["center"]
	# The tile is stretched by TILE_SCALE; the prop field has to follow it or the
	# outer third of every habitat stays bare sand.
	var tile: MeshInstance3D = habitat_nodes[habitat_id]
	var width := tile.mesh.get_aabb().size.x * TILE_SCALE
	var layout := preload("res://scripts/world/habitat_layout.gd").new(habitat_id, center, width)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(habitat_id)

	for entry: Dictionary in table:
		var mesh_name := String(entry["mesh"])
		var extracted := _load_environment_mesh(mesh_name)
		if extracted.is_empty():
			push_warning("[Terrain] Missing prop mesh: %s" % mesh_name)
			continue
		var mesh: Mesh = extracted["mesh"]
		var mesh_aabb: AABB = mesh.get_aabb()
		var count := int(entry["count"])
		var is_plant := bool(entry.get("plant", false))
		var sway := bool(entry.get("sway", false))
		var material := _plant_material_for(mesh_name, entry) if (is_plant or sway) \
			else _prop_material_for(mesh_name, entry)

		var cells := {}
		var footprint := maxf(mesh_aabb.size.x, mesh_aabb.size.z) * 0.5
		var envelope := seabed.radius_for(mesh)
		var root_ratio := 1.0
		if is_plant:
			# Kelp's canopy sways several metres above the rock. Protect its stem.
			if mesh_name == "kelp":
				envelope = minf(envelope, 1.0)
			root_ratio = 0.32
		var sink := float(entry.get("sink", 0.15))
		var on_ledge := bool(entry.get("ledge", false))
		var placed := 0
		var attempts := 0
		while placed < count and attempts < count * 6:
			attempts += 1
			var point := layout.ledge(attempts - 1, rng) if on_ledge \
				else layout.sample(mesh_name, attempts - 1, rng)
			var x := point.x
			var z := point.y
			var hit: Variant = _raycast_ground(x, z)
			if hit == null:
				continue
			var scale_factor := rng.randf_range(float(entry["scale"][0]),
				float(entry["scale"][1]))
			# Anchor the root at the actual contact point, independent of canopy width.
			var ground := (hit as Vector3).y
			if on_ledge:
				if ground > -15.0 or ground < -61.0:
					continue
				sink = mesh_aabb.size.y * scale_factor * 0.28
			elif is_plant and ground < -32.0:
				continue
			var max_scale := (-PROP_SURFACE_MARGIN - ground + sink) / maxf(mesh_aabb.size.y, 0.01)
			if max_scale < 0.05:
				continue
			scale_factor = minf(scale_factor, max_scale)
			var reach := envelope * scale_factor + 0.025
			if point.distance_to(Vector2(center.x, center.z)) < reach + 2.0:
				continue
			if not seabed.reserve(point, reach, root_ratio):
				continue
			var position := Vector3(x, ground - sink, z)
			var yaw := rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor)
			var cell := Vector2i((point / 58.0).floor())
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append([Transform3D(basis, position), Color(rng.randf(), rng.randf(), rng.randf(), 0.0)])
			var contact := 0.52 if mesh_name == "kelp" else footprint
			layout.stamp(point, contact * scale_factor * 1.38)
			prop_records.append({
				"name": mesh_name,
				"position": position,
				"scale": scale_factor,
				"radius": footprint,
				"center_y": mesh_aabb.position.y + mesh_aabb.size.y * 0.45,
				"height": mesh_aabb.size.y,
			})
			placed += 1
		for cell: Vector2i in cells:
			var prefix := "Shelf" if on_ledge else "Props"
			var batch_name := "%s_%s_%s_%d_%d" % [prefix, habitat_id, mesh_name, cell.x, cell.y]
			_add_prop_batch(batch_name, mesh, material, cells[cell], bool(entry.get("shadow", true)))
		if not (is_plant or sway):
			_prop_group_count += 1
	layout.bind_ground(tile.material_override as ShaderMaterial)


## Each visible cell gets one draw per mesh. A distant patch can be culled
## independently of matching props immediately in front of the diver.
func _add_prop_batch(batch_name: String, mesh: Mesh, material: Material, records: Array, shadows: bool) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = records.size()
	for i in records.size():
		batch.set_instance_transform(i, records[i][0])
		batch.set_instance_custom_data(i, records[i][1])
	var node := MultiMeshInstance3D.new()
	node.name = batch_name
	node.multimesh = batch
	node.material_override = material
	node.extra_cull_margin = 1.8
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
		if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Batches cover a 58 m cell. Allow its half diagonal beyond where the
	# smallest leaves and stones disappear in the water, plus hysteresis.
	var span := mesh.get_aabb().get_longest_axis_size()
	node.visibility_range_end = 98.0 if span < 1.6 else (128.0 if span < 4.0 else 165.0)
	node.lod_bias = .68 if span < 4.0 else .9
	node.visibility_range_end_margin = 8.0
	add_child(node)


func _prop_material_for(mesh_name: String, entry: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/caustics.gdshader")
	_bind_surfaces(material)
	material.set_shader_parameter("water_level", 0.0)
	material.set_shader_parameter("is_prop", true)
	material.set_shader_parameter("is_coral", mesh_name.begins_with("coral"))
	material.set_shader_parameter("is_wreck", mesh_name == "shipwreck")
	var source := _load_environment_mesh(mesh_name)
	if not source.is_empty():
		material.set_shader_parameter("prop_height", (source["mesh"] as Mesh).get_aabb().size.y)
	material.set_shader_parameter("prop_color", Color(String(entry.get("color", "#8a6a5a"))))
	material.set_shader_parameter("prop_color_alt", Color(String(entry.get("alt", "#6a6a5a"))))
	material.set_shader_parameter("macro_scale", 0.06)
	material.set_shader_parameter("micro_scale", 1.4)
	# 可选覆盖（沉船用）：更粗糙、焦散更弱、深度染色更淡，让 20 m 外的船体
	# 仍然读得出木质/锈色而不是全黑剪影（V18）。
	if entry.has("roughness"):
		material.set_shader_parameter("roughness_hint", float(entry["roughness"]))
	if entry.has("caustic_strength"):
		material.set_shader_parameter("caustic_strength", float(entry["caustic_strength"]))
	if entry.has("depth_tint"):
		material.set_shader_parameter("depth_tint_strength", float(entry["depth_tint"]))
	if entry.has("crevice"):
		material.set_shader_parameter("crevice_strength", float(entry["crevice"]))
	return material


func _plant_material_for(mesh_name: String, entry: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/kelp_sway.gdshader")
	material.set_shader_parameter("base_color", Color(String(entry.get("color", "#174437"))))
	material.set_shader_parameter("tip_color", Color(String(entry.get("alt", "#9aa438"))).lightened(.065))
	material.set_shader_parameter("sway_strength", 1.04 if mesh_name == "kelp" else 0.14)
	material.set_shader_parameter("leaf_veins", mesh_name != "coral_fan")
	# The shader locks the root and sways the tip, so it needs the real mesh height.
	var extracted := _load_environment_mesh(mesh_name)
	if not extracted.is_empty():
		var aabb: AABB = (extracted["mesh"] as Mesh).get_aabb()
		material.set_shader_parameter("plant_height", maxf(0.2, aabb.size.y))
	_plant_materials.append(material)
	return material


func _raycast_ground(x: float, z: float) -> Variant:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, 60.0, z), Vector3(x, BASE_FLOOR_Y - 5.0, z), 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var point: Variant = space.intersect_ray(query).get("position")
	if point is Vector3 and point.is_finite():
		return point
	return null


func _place_landmarks() -> void:
	for landmark: Dictionary in LANDMARKS:
		var habitat_id := String(landmark["habitat"])
		if not habitat_zones.has(habitat_id):
			continue
		var extracted := _load_environment_mesh(String(landmark["mesh"]))
		if extracted.is_empty():
			continue
		var center: Vector3 = habitat_zones[habitat_id]["center"]
		var target: Vector3 = center + (landmark["offset"] as Vector3)
		var ground: Variant = _raycast_ground(target.x, target.z)
		if ground == null:
			continue
		var node := MeshInstance3D.new()
		node.name = "Landmark_%s" % String(landmark["mesh"])
		node.mesh = extracted["mesh"]
		var wreck_aabb: AABB = (extracted["mesh"] as Mesh).get_aabb()
		if _landmark_material == null:
			# S8：沉船单独一套材质 —— 偏暖的木质/锈色、粗糙、弱焦散、淡深度染色，
			# 这样 20 m 外还能读出船体结构，而不是一块黑色剪影。
			_landmark_material = _prop_material_for(String(landmark["mesh"]), {
				"color": "#6b5946", "alt": "#4a3c2c",
				"roughness": 0.78, "caustic_strength": 0.15,
				"depth_tint": 0.32, "crevice": 0.75})
		node.material_override = _landmark_material
		var scale_factor := float(landmark["scale"])
		var yaw_rad := deg_to_rad(float(landmark["yaw_deg"]))
		# Fit the keel to the middle 70% of the hull. A high bow over a bank
		# should not lift the entire ship off the bottom.
		var axis := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
		var span := wreck_aabb.size.z * scale_factor * 0.35
		var centre_y := (ground as Vector3).y
		var fore := target - axis * span
		var aft := target + axis * span
		var fore_y := ground_height_at(fore.x, fore.z, centre_y)
		var aft_y := ground_height_at(aft.x, aft.z, centre_y)
		var slope := clampf(atan2(fore_y - aft_y, span * 2.0), -0.21, 0.21)
		var hull_y := minf(centre_y, (fore_y + aft_y) * 0.5) - 1.15 * scale_factor
		var rotation_basis := Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, slope)
		node.transform = Transform3D(rotation_basis.scaled(Vector3.ONE * scale_factor),
			Vector3(target.x, hull_y, target.z))
		# Reserve a hull-sized footprint before scattering any of the smaller props.
		var world_bounds: AABB = node.transform * wreck_aabb
		var p := world_bounds.get_center()
		var half := Vector2(wreck_aabb.size.x, wreck_aabb.size.z) * scale_factor * 0.5
		seabed.reserve(Vector2(p.x, p.z), half.length())
		add_child(node)
		# Simple box collider so the player cannot swim through the hull.
		var aabb := wreck_aabb
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		# The body inherits the hull transform, including its uniform scale.
		box.size = aabb.size * 0.85
		shape.shape = box
		shape.position = aabb.get_center()
		body.add_child(shape)
		node.add_child(body)


# ---------------------------------------------------------------------------
# Asset loading
# ---------------------------------------------------------------------------

var _mesh_cache: Dictionary = {}


## Load `<ENV_DIR>/<name>.glb` and return its first mesh + node transform.
##
## 防御性设计：导入缓存（.godot/imported/*.scn）在极端情况下可能损坏，
## 表现为 ERR_FILE_CORRUPT + 返回 null。之前这会静默丢掉一整块地形，然后下游
## 代码按「一定有 3 块」假设运行，最终 signal 11 崩溃（已复现 2/25）。
## 现在：失败重试一次 → 仍失败则返回 {} 由调用方用兜底平面代替，绝不崩溃。
func _load_environment_mesh(mesh_name: String, cache_mode := ResourceLoader.CACHE_MODE_REUSE) -> Dictionary:
	if _mesh_cache.has(mesh_name):
		return _mesh_cache[mesh_name]
	var path := "%s/%s.glb" % [ENV_DIR, mesh_name]
	if not ResourceLoader.exists(path):
		push_warning("[Terrain] Missing asset: %s" % path)
		_mesh_cache[mesh_name] = {}
		return {}
	for attempt in range(2):
		var scene := ResourceLoader.load(path, "PackedScene", cache_mode) as PackedScene
		if scene != null:
			var instance := scene.instantiate()
			var found := _find_mesh_instance(instance, Transform3D.IDENTITY)
			instance.free()
			if not found.is_empty():
				_mesh_cache[mesh_name] = found
				return found
		# 第一次失败可能是导入缓存在读取时被重写；重试能救回绝大多数情况。
		push_warning("[Terrain] Load failed (attempt %d): %s" % [attempt + 1, path])
	_mesh_cache[mesh_name] = {}
	return {}


## 兜底地形网格：任意尺寸的平面片，保证「3 块地块」这个契约永远成立。
func _fallback_tile_mesh() -> Dictionary:
	var plane := PlaneMesh.new()
	plane.size = Vector2(TILE_SIZE, TILE_SIZE)
	# Match the native sample spacing of the imported terrain.
	plane.subdivide_width = 319
	plane.subdivide_depth = 319
	var mesh: Mesh = plane
	return {"mesh": mesh, "transform": Transform3D.IDENTITY}


func _find_mesh_instance(node: Node, parent_transform: Transform3D) -> Dictionary:
	var transform := parent_transform
	if node is Node3D:
		transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return {"mesh": (node as MeshInstance3D).mesh, "transform": transform}
	for child in node.get_children():
		var found := _find_mesh_instance(child, transform)
		if not found.is_empty():
			return found
	return {}


# ---------------------------------------------------------------------------
# Queries used by the creature / weather systems
# ---------------------------------------------------------------------------

func get_habitat_at(world_position: Vector3) -> String:
	if world_position.y < -47.0:
		return "deep_sea"
	for habitat_id: String in habitat_zones.keys():
		var zone: Dictionary = habitat_zones[habitat_id]
		var center: Vector3 = zone["center"]
		var dx := world_position.x - center.x
		var dz := world_position.z - center.z
		var radius: float = zone["radius"]
		if dx * dx + dz * dz <= radius * radius:
			return habitat_id
	if preload("res://scripts/world/ocean_ecology.gd").polar(Vector2(world_position.x, world_position.z)):
		return "polar"
	return "open_ocean"


func is_built() -> bool:
	return _ready_done


## Seabed height at a world XZ position. Used to plant benthic animals (starfish,
## urchins, corals, crabs) on the actual surface instead of leaving them hovering.
func ground_height_at(x: float, z: float, fallback: float = BASE_FLOOR_Y) -> float:
	var hit: Variant = _raycast_ground(x, z)
	# At an exact heightfield vertex the physics ray can slip between triangles
	# and hit the abyssal plane instead. Probe just inside a neighbouring cell.
	if hit == null or hit.y <= BASE_FLOOR_Y + 0.001:
		var offset := Vector2(x - OuterReefs.ISLAND_CENTER.x, z - OuterReefs.ISLAND_CENTER.z)
		if offset.length_squared() < pow(OuterReefs.Island.WIDTH * 0.5, 2):
			var adjacent: Variant = _raycast_ground(x + 0.011, z + 0.018)
			if adjacent != null and (hit == null or adjacent.y > hit.y):
				hit = adjacent
	if hit == null:
		return fallback
	return (hit as Vector3).y


## Check the central route, transverse joins and peripheral banks on real collision.
func _report_continuity() -> void:
	const STEP := 4.0
	var previous := NAN
	var worst := 0.0
	var worst_z := 0.0
	var samples := 0
	var z := -PlayerController.WORLD_HARD_LIMIT
	while z <= PlayerController.WORLD_HARD_LIMIT:
		var height := ground_height_at(0.0, z)
		if not is_nan(previous):
			var delta := absf(height - previous)
			if delta > worst:
				worst = delta
				worst_z = z
		previous = height
		samples += 1
		z += STEP
	var trench_y := ground_height_at(0.0, 215.0)
	var banks_ok := _water_map_world_rects.size() == HABITATS.size() + OuterReefs.HABITATS.size()
	for bank: Dictionary in OuterReefs.HABITATS:
		var center: Vector3 = bank.center
		for offset in [Vector2.ZERO, Vector2(25, 0), Vector2(-25, 24), Vector2(0, -42)]:
			var x: float = center.x + offset.x
			var zz: float = center.z + offset.y
			var actual := ground_height_at(x, zz)
			var expected := OuterReefs.Island.height(x - center.x, zz - center.z) if bank.id == "lighthouse_island" \
				else OuterReefs.height(bank.id, offset.x / TILE_SCALE, offset.y / TILE_SCALE)
			banks_ok = banks_ok and absf(actual - expected) < 0.6 \
				and get_habitat_at(Vector3(x, actual + 2.0, zz)) == bank.id
	print("SELFTEST_OFFSHORE tiles=%d result=%s" % [_tiles.size(), "PASS" if banks_ok else "FAIL"])
	# Sample both sides of the shared rows and all four outer corners. NAN
	# catches missing collision even if a gap happens to be at abyssal depth.
	var seam_error := 0.0
	for boundary in [-215.0, 215.0]:
		for x in range(-214, 215, 4):
			var a := ground_height_at(x, boundary - 0.1, NAN)
			var b := ground_height_at(x, boundary + 0.1, NAN)
			banks_ok = banks_ok and is_finite(a) and is_finite(b)
			seam_error = maxf(seam_error, absf(a - b))
		for edge_z in range(-644, 645, 8):
			var edge_y := ground_height_at(boundary * 0.998, edge_z, NAN)
			banks_ok = banks_ok and is_finite(edge_y) and absf(edge_y - BASE_FLOOR_Y) < 0.2
	print("SELFTEST_SHELF max_seam_delta=%.3f result=%s"
		% [seam_error, "PASS" if banks_ok and seam_error < 0.15 else "FAIL"])
	var trench_ok := seam_error < 0.15 and banks_ok and trench_y > BASE_FLOOR_Y and trench_y < -65.0
	print("SELFTEST_TERRAIN samples=%d worst_step=%.2f at_z=%.0f trench_y=%.2f result=%s"
		% [samples, worst, worst_z, trench_y, "PASS" if worst <= 8.0 and trench_ok else "FAIL"])
	get_tree().quit()


## Deep-water rock and mineral colonies follow the trench floor.
func _build_trench_outcrops() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("mineral_vent")
	for key: String in ["mineral_vent", "rock_c", "rock_b", "rock_a"]:
		var extracted := _load_environment_mesh(key)
		if extracted.is_empty():
			continue
		var mesh: Mesh = extracted["mesh"]
		var bounds := mesh.get_aabb()
		var extent := seabed.radius_for(mesh)
		var vent: bool = key == "mineral_vent"
		var mat := _prop_material_for(key, {"color": "#343c45", "alt": "#805739"})
		mat.set_shader_parameter("is_vent", vent)
		var instances := []
		for centre: float in [-84.0, -55.0, -24.0, -7.0, 11.0, 37.0, 70.0]:
			for i in (3 if vent else 17):
				var x := centre + rng.randf_range(-3.6, 3.6) * (1.0 if vent else 2.1)
				var z := 215.0 + rng.randf_range(-2.6, 2.6) * (1.0 if vent else 3.6)
				var size := rng.randf_range(0.42, 1.15)
				if key == "rock_c":
					size *= 0.65
				var root := Vector3(x, ground_height_at(x, z) - 0.36 * size, z)
				var orientation := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size)
				var tint := Color(rng.randf(), 0, 0, 0)
				if not seabed.reserve(Vector2(x, z), extent * size):
					continue
				instances.append([Transform3D(orientation, root), tint])
				_index_deep_prop(key, root, orientation, size, mesh, maxf(bounds.size.x, bounds.size.z) * .5)
				if vent and i == 0:
					_add_vent_plume(root + Vector3.UP * 5.55 * size)
		_add_prop_batch("Trench_%s" % key, mesh, mat, instances, false)


## Rocky ridges, broken talus and vent chimneys in the channels between reefs.
## Each bank is culled independently, and shares the animal placement index.
func _build_deep_banks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71295
	var stations := preload("res://scripts/world/deep_sea.gd").STATIONS
	for key: String in ["mineral_vent", "rock_c", "rock_b", "rock_a"]:
		var mesh: Mesh = _load_environment_mesh(key).get("mesh")
		if mesh == null:
			continue
		var is_vent := key == "mineral_vent"
		var material := _prop_material_for(key, {"color": "#514960", "alt": "#697c85"})
		material.set_shader_parameter("is_vent", is_vent)
		var bounds := mesh.get_aabb()
		var radius := seabed.radius_for(mesh)
		for i in stations.size():
			if is_vent and (i < 5 or (i - 5) % 4 != 0):
				continue
			var bank: Vector2 = stations[i]
			var instances := []
			var turn := 1.17 * i
			for j in (5 if is_vent else 36):
				var reach := rng.randf_range(-19, 19)
				var point := bank + Vector2(reach, 4.0 * sin(reach * .29) + rng.randfn(0,3)).rotated(turn)
				if is_vent:
					point = bank + Vector2.from_angle(j * 2.4) * (0.9 * j)
				var ground := ground_height_at(point.x, point.y)
				if ground > -48.0:
					continue
				var size := rng.randf_range(0.42,1.22)
				if key == "rock_c":
					size *= 2.15 if j % 7 == 0 else 0.73
				if not seabed.reserve(point, radius * size):
					continue
				var root := Vector3(point.x, ground - bounds.size.y * size * 0.16, point.y)
				var basis := Basis(Vector3.UP, turn + rng.randf_range(-.64,.64)).scaled(Vector3.ONE * size)
				instances.append([Transform3D(basis, root), Color(rng.randf(), 0, 0, 0)])
				_index_deep_prop(key, root, basis, size, mesh, radius)
				if is_vent and instances.size() == 1:
					_add_vent_plume(root + Vector3.UP * bounds.end.y * size)
			if not instances.is_empty():
				_add_prop_batch("Deep_%s_%d" % [key, i], mesh, material, instances, false)


func _index_deep_prop(key: String, root: Vector3, basis: Basis, size: float,
		mesh: Mesh, radius: float) -> void:
	var height := mesh.get_aabb().size.y
	var record := {"name": key, "position": root, "scale": size,
		"radius": radius, "center_y": height * .45, "height": height}
	if key == "mineral_vent":
		record.inverse = Transform3D(basis, root).affine_inverse()
		record.geometry = mesh
	prop_records.append(record)


func _add_vent_plume(mouth: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var glimmer := OmniLight3D.new()
	glimmer.position = mouth + Vector3.UP * 1.2
	glimmer.light_color = Color("#52d7ce")
	glimmer.light_energy = 1.7
	glimmer.omni_range = 8.0
	glimmer.omni_attenuation = 0.7
	glimmer.distance_fade_enabled = true
	glimmer.distance_fade_begin = 27.0
	glimmer.distance_fade_length = 12.0
	add_child(glimmer)
	var plume := CPUParticles3D.new()
	plume.name = "MineralPlume"
	plume.position = mouth
	plume.amount = 68
	plume.lifetime = 6.0
	plume.preprocess = 3.0
	plume.visibility_range_end = 85.0
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	plume.emission_sphere_radius = 0.12
	plume.direction = Vector3.UP
	plume.initial_velocity_min = 0.6
	plume.initial_velocity_max = 1.2
	plume.gravity = Vector3(0.14, 0.05, 0.0)
	plume.spread = 14.0
	plume.scale_amount_min = 0.3
	plume.scale_amount_max = 1.1
	var tint := Gradient.new()
	tint.colors = PackedColorArray([Color(0.73, 0.92, 1, 0.38), Color(0.27, 0.54, 0.75, 0)])
	plume.color_ramp = tint
	var particle := SphereMesh.new()
	particle.radial_segments = 6
	particle.rings = 3
	particle.radius = 0.082
	particle.height = 0.16
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle.material = mat
	plume.mesh = particle
	add_child(plume)


func _scatter_pebbles() -> void:
	const PEBBLE_MESHES := ["rock_a", "rock_b", "rock_c"]
	for habitat: Dictionary in HABITATS:
		var zone_id := String(habitat["id"])
		if not habitat_zones.has(zone_id):
			continue
		var zone: Dictionary = habitat_zones[zone_id]
		var center: Vector3 = zone["center"]
		var radius: float = float(zone["radius"]) * 0.92
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(zone_id) ^ 0x5EED
		var placements: Array[Dictionary] = []
		# Sample the collision surface so stones follow even narrow ridges.
		for i in range(1800):
			# 圆盘内均匀取样（sqrt 保证不在中心堆积）。
			var angle := rng.randf() * TAU
			var dist := sqrt(rng.randf()) * radius
			var x := center.x + cos(angle) * dist
			var z := center.z + sin(angle) * dist
			var y := ground_height_at(x, z)
			if y > -1.2 or y < BASE_FLOOR_Y + 1.0:
				continue
			placements.append({
				"position": Vector3(x, y, z),
				"scale": rng.randf_range(0.05, 0.24),
				"yaw": rng.randf() * TAU,
				"tilt": Vector2(rng.randf_range(-0.28, 0.28), rng.randf_range(-0.28, 0.28)),
				"mesh": PEBBLE_MESHES[rng.randi() % PEBBLE_MESHES.size()],
			})
		if placements.is_empty():
			continue
		# 按基础形态分组，每种一个 MultiMesh（draw call 数 = 用到的形态数）。
		var by_mesh := {}
		for record: Dictionary in placements:
			var key := String(record["mesh"])
			if not by_mesh.has(key):
				by_mesh[key] = []
			by_mesh[key].append(record)
		for key: String in by_mesh.keys():
			var records: Array = by_mesh[key]
			var extracted := _load_environment_mesh(key)
			if extracted.is_empty():
				continue
			var source_mesh: Mesh = extracted["mesh"]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = false
			multimesh.mesh = source_mesh
			# A tilted pebble can expose any side, so use its full 3D radius.
			var pebble_bounds := source_mesh.get_aabb()
			var reach := pebble_bounds.size.length() * 0.5 + pebble_bounds.get_center().length()
			var filtered: Array = []
			for record: Dictionary in records:
				var p: Vector3 = record.position
				if seabed.reserve(Vector2(p.x, p.z), reach * float(record.scale)):
					filtered.append(record)
			if filtered.is_empty():
				continue
			records = filtered
			multimesh.instance_count = records.size()
			var index := 0
			for record: Dictionary in records:
				var scale_factor := float(record["scale"])
				var basis := Basis(Vector3.UP, float(record["yaw"]))
				var tilt: Vector2 = record["tilt"]
				basis = basis * Basis(Vector3.RIGHT, tilt.x) * Basis(Vector3.FORWARD, tilt.y)
				basis = basis.scaled(Vector3.ONE * scale_factor)
				# 略微埋进沙里，避免圆石头"浮"在表面。
				var position: Vector3 = record["position"] - Vector3(0.0, scale_factor * 0.22, 0.0)
				multimesh.set_instance_transform(index, Transform3D(basis, position))
				index += 1
			var node := MultiMeshInstance3D.new()
			node.name = "Pebbles_%s_%s" % [zone_id, key]
			node.multimesh = multimesh
			node.material_override = _pebble_material()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)


## 碎石材质：比沙底略深、略冷的岩石色，仍然走 caustics 着色器（会吃到水光）。
func _pebble_material() -> ShaderMaterial:
	var material := _prop_material_for("rock_a", {"color": "#6a7163", "alt": "#454849"})
	return material
