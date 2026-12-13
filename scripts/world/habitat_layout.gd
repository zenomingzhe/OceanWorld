extends RefCounted
## Shared nursery sites let different prop species grow around the same outcrop.
## XZ coordinates are relative to a tile. Keep a swimming lane through the centre.
const RESOLUTION := 768
const SITES := {
	"lighthouse_island": [Vector2(-12, 90), Vector2(8, 93), Vector2(-26, 108), Vector2(28, 109),
		Vector2(-118, 7), Vector2(121, -12)],
	"crescent_reef": [Vector2(-6, -8), Vector2(6, -9), Vector2(-11, -15), Vector2(12, -14)],
	"seagrass_meadow": [Vector2(-6, -8), Vector2(5, -9), Vector2(1, -18), Vector2(-10, -19)],
	"rocky_reef": [Vector2(-9, -7), Vector2(7, -12), Vector2(-13, -23), Vector2(5, -26)],
	"sponge_garden": [Vector2(-5, -8), Vector2(6, -11), Vector2(-9, -18), Vector2(3, -20)],
	"coral_reef": [Vector2(-10, -10), Vector2(5, -13), Vector2(-4, -22), Vector2(13, 3), Vector2(-9, 9)],
	"kelp_forest": [Vector2(-8, -9), Vector2(7, -15), Vector2(-14, -21), Vector2(8, 5)],
	"sandy_flat": [Vector2(-12, -15), Vector2(6, -21), Vector2(50, -63), Vector2(66, -79)],
}
const SITE_COUNT := {"coral_reef": 164, "kelp_forest": 130, "sandy_flat": 78,
	"seagrass_meadow": 102, "rocky_reef": 76, "sponge_garden": 81,
	"lighthouse_island": 146, "crescent_reef": 92}
const SPREAD := {
	"rock_c": 1.3, "rock_b": 3.9, "rock_a": 5.7, "kelp": 6.7,
	"coral_branching_prop": 3.4, "coral_fan": 4.5, "coral_table": 4.1,
	"coral_tube": 5.4, "seagrass": 7.5,
}

var _sites: Array[Vector2] = []
var _ledges: Array[Vector2] = []
var _coverage := Image.create(RESOLUTION, RESOLUTION, false, Image.FORMAT_R8)
var _width: float
var _spread: float
var _centre: Vector2


func _init(habitat_id: String, centre: Vector3, width: float) -> void:
	_centre = Vector2(centre.x, centre.z)
	_width = width
	_sites.assign(SITES.get(habitat_id, []))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(habitat_id + "_nursery")
	_spread = width * (0.23 if width < 300.0 else 0.38)
	var half := _spread
	while _sites.size() < int(SITE_COUNT.get(habitat_id, 68)):
		var point := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if habitat_id == "lighthouse_island":
			point = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(100.0, 145.0)
		elif habitat_id in ["tidal_isle","caldera_isle","sunring_atoll"]:
			point = Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(48.,76.)
		elif habitat_id == "crescent_reef" and _sites.size() % 2 == 0:
			point = Vector2(0, 11) + Vector2.from_angle(rng.randf_range(-PI, 0)) * rng.randf_range(26, 35)
		if point.length() > 16.0:
			_sites.append(point)

	# Keep rock outcrops together along the drop, with open sand between them.
	for i in (34 if width < 300.0 else 105):
		var point: Vector2
		if habitat_id == "lighthouse_island":
			point = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(148, 212)
		elif width < 300.0:
			point = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(68.0, 104.0)
		else:
			point = Vector2(rng.randf_range(-167.0, 167.0), rng.randf_range(149.0, 194.0))
			point = point.rotated(float(i % 4) * PI * 0.5)
		_ledges.append(point)


func ledge(index: int, rng: RandomNumberGenerator) -> Vector2:
	var offset := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 9.0
	return _centre + _ledges[index % _ledges.size()] + offset


func sample(mesh: String, index: int, rng: RandomNumberGenerator) -> Vector2:
	var point := _sites[index % _sites.size()]
	if index >= _sites.size() and rng.randf() < 0.23:
		var half := _spread
		point = Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
	# Seagrass grows in smaller clumps along the outer edge of a colony.
	var radius := sqrt(rng.randf()) * float(SPREAD.get(mesh, 5.0))
	if mesh == "seagrass":
		var clump := float(index) / _sites.size()
		point += Vector2.from_angle(index % _sites.size() + floorf(clump / 5.0) * 2.4) * 5.3
		radius *= 0.24
	point += Vector2.from_angle(rng.randf() * TAU) * radius
	if point.length() < 4.0:
		point += Vector2(9, 0)
	return point + _centre


func stamp(point: Vector2, radius: float) -> void:
	# Bake one soft footprint per prop, sampled in the seabed shader even on Low.
	var scale := RESOLUTION / _width
	var p := (point - _centre) * scale + Vector2.ONE * (RESOLUTION * 0.5 - 0.5)
	var r := maxf(radius * scale, 1.6)
	for y in range(maxi(0, ceili(p.y - r)), mini(RESOLUTION, floori(p.y + r) + 1)):
		for x in range(maxi(0, ceili(p.x - r)), mini(RESOLUTION, floori(p.x + r) + 1)):
			var density := 1.0 - p.distance_squared_to(Vector2(x, y)) / (r * r)
			if density > _coverage.get_pixel(x, y).r:
				_coverage.set_pixel(x, y, Color(density, 0, 0))


func bind_ground(material: ShaderMaterial) -> void:
	_coverage.generate_mipmaps()
	material.set_shader_parameter("cover_map", ImageTexture.create_from_image(_coverage))
	material.set_shader_parameter("cover_origin", _centre)
	material.set_shader_parameter("tile_width", _width)
