extends RefCounted
## Distances in this file are metres relative to the island centre.
const LAND_SCALE := 1.65
const LANDING := Vector3(0, 0, 28) * LAND_SCALE
const TOWER := Vector3(0, 0, -12) * LAND_SCALE
const SIDE := 321
const WIDTH := 500.0

enum { MASONRY, LEAF, TRUNK, ROCK }
var _kind := MASONRY
var _scatter := RandomNumberGenerator.new()
var _surface := SurfaceTool.new()
var _body := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()


static func height(world_x: float, world_z: float) -> float:
	var x := world_x / LAND_SCALE
	var z := world_z / LAND_SCALE
	var r := Vector2(x * 0.84, z).length()
	var bay := 14.0 * exp(-x * x / 350.0) * smoothstep(0, 28, z)
	var inland := 48.0 + 4.6 * sin(x * 0.107) + 2.7 * sin(z * 0.17 + x * 0.12) - bay - r
	var hill := 4.8 + 2.3 * sin(x * 0.115) * cos(z * 0.17)
	var y := inland * 0.174 + smoothstep(6.0, 32.0, inland) * hill
	# The sand slopes gently into a reef terrace. Let the shelf break meander
	# around the coast rather than dropping at one fixed distance from shore.
	var radius := Vector2(world_x, world_z).length()
	var ridge := 0.68 * sin(world_x * 0.10) + 0.45 * sin(world_z * 0.11 + world_x * 0.06)
	var shelf := -8.6 - (radius - 105.0) * 0.113 + ridge
	y = lerpf(y, shelf, smoothstep(90.0, 136.0, radius))
	# A shallow saddle opens a sightline from the south beach up to the tower.
	var ramp := 1.0 + 0.26 * (LANDING.z / LAND_SCALE - z)
	var trail := (1.0 - smoothstep(2.0, 23.0, absf(x))) * smoothstep(-15.0, -6.0, z)
	y = lerpf(y, ramp, trail * (1.0 - smoothstep(19.0, 28.0, z)))
	return lerpf(10.5, y, smoothstep(4.0, 11.0, Vector2(world_x, world_z - TOWER.z).length()))


static func build(floor_y: float, scale_factor: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for row in SIDE:
		for col in SIDE:
			var x := WIDTH * (float(col) / (SIDE - 1) - 0.5)
			var z := WIDTH * (float(row) / (SIDE - 1) - 0.5)
			var radius := Vector2(x, z).length()
			var edge := 117.0 + 5.0 * sin(x * 0.02) + 3.0 * sin(z * 0.035)
			var t := smoothstep(edge, WIDTH * 0.5, radius)
			vertices.append(Vector3(x / scale_factor, lerpf(height(x, z), floor_y - 0.08, t), z / scale_factor))
	return preload("res://scripts/world/shelf_terrain.gd").grid(vertices, SIDE)


func decorate(terrain: Node3D, centre: Vector3) -> void:
	_scatter.seed = 381761
	_rng.seed = 3283
	_body.name = "LighthouseIsland"
	_body.collision_layer = 4 # Keep seabed queries on layer 1.
	_body.collision_mask = 0
	terrain.add_child(_body)
	_body.global_position = centre
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tower(TOWER + Vector3.UP * 10.5)
	# Leave an open trail between the landing and the tower.
	# Reserve the first specimen beside the sandy path before scattering rocks.
	var trail_tree := Vector3(4.6, 0., LANDING.z - 17.)
	trail_tree.y = terrain.ground_height_at(centre.x + trail_tree.x, centre.z + trail_tree.z)
	var trail_free: bool = terrain.seabed.reserve(Vector2(centre.x + trail_tree.x, centre.z + trail_tree.z), 3.4)
	var shrubs: Array[Transform3D] = []
	for i in 762:
		var x := _rng.randf_range(-59, 59) * LAND_SCALE
		var z := _rng.randf_range(-49, 49) * LAND_SCALE
		if absf(x) < 5.5 and z > TOWER.z - 7:
			continue
		var y: float = terrain.ground_height_at(centre.x + x, centre.z + z)
		if y < -0.45:
			continue
		var p := Vector3(x, y, z)
		var palm := y > 1.35 and i < 183
		var radius := 3.4 if palm else _rng.randf_range(0.65, 1.95)
		if not terrain.seabed.reserve(Vector2(centre.x + x, centre.z + z), radius):
			continue
		if palm:
			_palm(terrain, p, _rng.randf_range(5.0, 9.2))
		elif y < 1.35 or i % 4 == 0:
			var stone := Color("#756a60").lerp(Color("#c0ad90"), _rng.randf())
			_stone(p, radius, stone)
			_collider(p + Vector3.UP * radius * 0.28, radius * 0.74, radius * 1.32)
		else:
			shrubs.append(_plant_pose(p, radius))
	if trail_free:
		_palm(terrain, trail_tree, 5.6)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/coastal.gdshader")
	material.set_shader_parameter("bark", preload("res://assets/surfaces/bark_brown_01_albedo.jpg"))
	material.set_shader_parameter("ridges", preload("res://assets/surfaces/bark_brown_01_normal.jpg"))
	material.set_shader_parameter("stone", preload("res://assets/surfaces/rock_face_03_albedo.jpg"))
	material.set_shader_parameter("cracks", preload("res://assets/surfaces/rock_face_03_normal.jpg"))
	var scenery := MeshInstance3D.new()
	scenery.mesh = _surface.commit()
	scenery.material_override = material
	_body.add_child(scenery)
	# Scatter undergrowth in broken stands. Keep the sandy track open.
	var grasses: Array[Transform3D] = []
	for i in 1280:
		var x := _scatter.randf_range(-85,85)
		var z := _scatter.randf_range(-72,70)
		if height(x,z) < 1.8 or absf(x + sin(z*.36)) < 3.1:
			continue
		var density := sin(x*.23 + sin(z*.76)) + cos(z*.27 + x*.09)
		for j in range(6 + int(3*density)):
			var xx := x + _scatter.randfn(0,1.78)
			var zz := z + _scatter.randfn(0,1.78)
			if absf(xx + sin(zz*.36)) < 1.95:
				continue
			var y: float = terrain.ground_height_at(centre.x+xx, centre.z+zz)
			if y < 1.67:
				continue
			var pos := Vector3(xx, y - .045, zz)
			if density > .43 and j < 3 and absf(xx) > 4.2:
				shrubs.append(_plant_pose(pos, _scatter.randf_range(.42,1.32)))
			else:
				grasses.append(_plant_pose(pos, _scatter.randf_range(.48,1.36)))
	_kind = LEAF
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shrub()
	_plant_batch(shrubs, material, 270.)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		_grass(Vector3(_scatter.randf_range(-.28,.28),-.04,_scatter.randf_range(-.28,.28)))
	_plant_batch(grasses, material, 106.)


func _plant_pose(p: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _scatter.randf()*TAU).scaled(Vector3.ONE*size),p)


func _plant_batch(poses: Array[Transform3D], material: Material, limit: float) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _surface.commit()
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i,poses[i])
	var plants := MultiMeshInstance3D.new()
	plants.multimesh = batch
	plants.material_override = material
	plants.visibility_range_end = limit
	plants.visibility_range_end_margin = 16.
	plants.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if limit < 150.:
		plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(plants)


func _tower(p: Vector3) -> void:
	var red := Color("#ce3926")
	var cream := Color("#fff1ce")
	var iron := Color("#405869")
	var brass := Color("#dfa958")
	var deck := p + Vector3.UP * 17
	_collider(p + Vector3.UP * 8, 3.65, 17)
	# Three continuous treads stay inside the existing circular collision shape.
	for i in 3:
		var r := 3.65 - i * .215
		var h := .15 * (i + 1)
		var bottom := -1.0 if i == 0 else h - .15
		_tower_turn(p, [r,bottom, r,h-.025, r-.025,h, r-.235,h], Color("#b9a58d"), 48)
	for i in 5:
		var base := p + Vector3.UP * (.45 + 3.2 * i)
		_frustum(base, base + Vector3.UP * 3.2, 3.05 - i * .26, 2.79 - i * .26,
			cream if i % 2 == 0 else red, 48)
	_tower_arch(p)
	_tower_turn(deck, [1.74,-.56, 2.08,-.56, 2.18,-.46, 2.18,-.39], cream, 48)
	_tower_turn(deck, [1.64,0., 1.64,.4], red, 48)
	_frustum(deck + Vector3.UP * 2.7, deck + Vector3.UP * 4.38, 2.17, .22, red, 48)

	# Keep the island's masonry surface open while batching the metal and glass.
	var masonry := _surface
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tower_door(p, iron, brass)
	for i in range(1, 5):
		_tower_window(p + Vector3(0., 1.91 + 3.2*i, 3.0 - .26*i), iron, cream)
	_tower_gallery(deck, iron, brass)
	_tower_batch("Ironwork", .0)

	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tower_glass(p, deck)
	_tower_batch("LanternGlass", 1.45)
	_surface = masonry
	_tower_light(p + Vector3(0., 2.74, 3.61), 3.4, .72)
	_tower_light(deck + Vector3.UP * 1.55, 4.3, 1.6)


func _tower_batch(label: String, glow: float) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .34 if glow == 0. else .19
	material.metallic = .32 if glow == 0. else .0
	if glow > 0.:
		material.emission_enabled = true
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		material.emission = Color.WHITE
		material.emission_energy_multiplier = glow
	var part := MeshInstance3D.new()
	part.name = label
	part.material_override = material
	part.mesh = _surface.commit()
	_body.add_child(part)


func _tower_light(at: Vector3, reach: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color("#ffd297")
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.0
	light.light_volumetric_fog_energy = .0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24.
	light.distance_fade_length = 14.
	_body.add_child(light)


# Revolve successive (radius, height) pairs. The profile runs up the outside,
# in across a lip and back down the bore. Use +Z for hardware on the door.
func _tower_turn(at: Vector3, profile: Array[float], tint: Color, sides := 32,
		axis := Vector3.UP) -> void:
	var start := axis.cross(Vector3.BACK if absf(axis.z) < .9 else Vector3.UP).normalized()
	var a := start
	for i in sides:
		var b := start.rotated(axis, -TAU * (i + 1) / sides)
		for j in range(2, profile.size(), 2):
			var lo := at + axis * profile[j-1]
			var hi := at + axis * profile[j+1]
			var r0 := profile[j-2]
			var r1 := profile[j]
			if r0 > 0.:
				_tri(lo + a*r0, lo + b*r0, hi + b*r1, tint)
			if r1 > 0.:
				_tri(lo + a*r0, hi + b*r1, hi + a*r1, tint)
		a = b


# Clockwise corners viewed from the trail. Extend into the tapered masonry.
func _tower_panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, depth: float, tint: Color) -> void:
	var z := Vector3.BACK * depth
	_quad(a, b, c, d, tint)
	_quad(b, a, a-z, b-z, tint)
	_quad(c, b, b-z, c-z, tint)
	_quad(d, c, c-z, d-z, tint)
	_quad(a, d, d-z, a-z, tint)


func _tower_box(front: Vector3, size: Vector3, tint: Color) -> void:
	var x := Vector3.RIGHT * size.x * .5
	var y := Vector3.UP * size.y * .5
	_tower_panel(front-x-y, front-x+y, front+x+y, front+x-y, size.z, tint)


func _tower_arch(p: Vector3) -> void:
	var stone := Color("#eedab4")
	# The squared sill carries both jambs past the curved edge of the top tread.
	_tower_box(p + Vector3(0., .387, 3.225), Vector3(1.78, .174, .39), stone.darkened(.12))
	for side: float in [-1., 1.]:
		for i in 6:
			_tower_box(p + Vector3(.742*side, .63 + .36*i, 3.17 + .009*(i%2)),
				Vector3(.224, .36, .53), stone.darkened(.04*(i%3)))
		_tower_box(p + Vector3(.742*side, 2.565, 3.21), Vector3(.29, .09, .58), stone)
	var spring := p + Vector3(0., 2.61, 3.17)
	for i in 11:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, PI * i / 11)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, PI * (i+1) / 11)
		var r := .93 if i == 5 else .854
		var o := spring + Vector3.BACK * (.06 if i == 5 else .01*(i%2))
		_tower_panel(o+a*.63, o+b*.63, o+b*r, o+a*r, .58, stone.darkened(.04*(i%3)))


func _tower_door(p: Vector3, iron: Color, brass: Color) -> void:
	_tower_box(p + Vector3(0.,1.53,3.092), Vector3(1.28,2.16,.49), iron.darkened(.32))
	for i in 8:
		var paint := Color("#317a86").darkened(.034*((i*5)%3))
		_tower_box(p + Vector3((i-3.5)*.143,1.53,3.123), Vector3(.139,2.08,.04), paint)
	for side: float in [-1., 1.]:
		_tower_box(p + Vector3(side*.603,1.53,3.15), Vector3(.064,2.16,.095), iron)
	_tower_box(p + Vector3(0.,.591,3.133), Vector3(1.13,.159,.02), brass.darkened(.17))
	# Strap hinges, pins, the two raised feet and grip of the pull handle.
	for y: float in [.81, 2.36]:
		_tower_box(p + Vector3(-.366,y,3.148), Vector3(.47,.074,.035), iron)
		_tower_turn(p + Vector3(-.572,y,3.155), [0.,-.07, .026,-.07, .026,.07, 0.,.07], brass, 10)
		for x: float in [-.47,-.34,-.19]:
			_tower_turn(p + Vector3(x,y,3.147), [.014,0., .014,.01, 0.,.01], brass, 6, Vector3.BACK)
	for y: float in [1.259, 1.521]:
		_tower_turn(p + Vector3(.417,y,3.12), [.048,0., .048,.02, .023,.027, .023,.105, 0.,.105],
			brass, 16, Vector3.BACK)
	_tower_turn(p + Vector3(.417,1.39,3.22), [0.,-.15, .022,-.15, .022,.15, 0.,.15], brass, 12)

	# Rebated porthole with a bronze rim, rubber gasket and hexagonal nuts.
	var port := p + Vector3(0., 1.87, 3.12)
	_tower_turn(port, [.268,0., .268,.027, .255,.04, .207,.04, .2,.059, .184,.059, .184,.02],
		brass, 40, Vector3.BACK)
	_tower_turn(port, [.185,.017, .185,.05, .17,.05, .17,.02], iron, 40, Vector3.BACK)
	for i in 12:
		var bolt := port + Vector3.RIGHT.rotated(Vector3.BACK, i*TAU/12) * .231
		_tower_turn(bolt, [.014,.039, .014,.053, .01,.057, 0.,.057], brass.darkened(.22), 6, Vector3.BACK)
	var spring := p + Vector3(0., 2.61, 3.145)
	_tower_box(spring, Vector3(1.274,.083,.07), iron)
	for i in range(1, 6):
		var ray := Vector3.RIGHT.rotated(Vector3.BACK, PI*i/6)
		_tower_turn(spring, [.017,.0, .017,.642], iron, 8, ray)
	_tower_turn(spring, [.072,0., .072,.03, .061,.043, 0.,.043], brass, 20, Vector3.BACK)


func _tower_window(p: Vector3, iron: Color, cream: Color) -> void:
	_tower_box(p, Vector3(.7,1.28,.33), iron)
	_tower_box(p + Vector3.BACK*.012, Vector3(.535,1.106,.022), Color("#6397a5"))
	for side: float in [-1., 1.]:
		_tower_box(p + Vector3(.304*side,0.,.061), Vector3(.07,1.26,.083), cream)
		_tower_box(p + Vector3(0.,.605*side,.075), Vector3(.823,.095,.39), cream)
	_tower_box(p + Vector3.BACK*.038, Vector3(.031,1.15,.032), iron)
	_tower_box(p + Vector3.BACK*.041, Vector3(.56,.043,.042), iron)


func _tower_gallery(deck: Vector3, iron: Color, brass: Color) -> void:
	_tower_turn(deck, [2.18,-.39, 2.76,-.2, 2.92,-.2, 2.92,-.04, 2.88,0., 1.6,0.], iron, 48)
	_tower_turn(deck, [2.918,-.15, 2.93,-.15, 2.93,-.105, 2.918,-.105], brass.darkened(.16), 48)
	# Continuous round rails. The nearest edge stays clear of the player's
	# 2.24 m orbit and the handrail sits below the normal sightline.
	for h: float in [.22,.59,1.02]:
		var radius := .043 if h > 1. else .023
		var profile: Array[float] = []
		for j in 9:
			profile.append(2.73 + radius*cos(TAU*j/8))
			profile.append(h + radius*sin(TAU*j/8))
		_tower_turn(deck, profile, iron.lightened(.17) if h > 1. else iron, 48)
	for i in 16:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16)
		var foot := deck + d * 2.73
		_tower_turn(foot, [.104,0., .104,.033, .063,.048, .039,.12, .039,1.024], iron, 10)
		_tower_turn(foot, [.038,.95, .055,.96, .055,1.045, .044,1.075, 0.,1.084], brass, 12)
		_tower_turn(foot, [.038,.56, .047,.565, .047,.615, .038,.619], iron, 10)
		if i % 2 == 0:
			var post := deck + d * 1.51
			_tower_turn(post, [.095,.423, .095,.525, .054,.58, .054,2.51,
				.09,2.56, .09,2.685], iron, 12)
			for h: float in [.5,2.56]:
				_tower_turn(post, [.081,h-.006, .098,h, .098,h+.031, .081,h+.04], brass, 12)

	# Drip edges enclose both ends of the optical assembly and the roof soffit.
	_tower_turn(deck, [1.67,0., 1.67,.073, 1.639,.097], iron, 48)
	_tower_turn(deck, [1.636,.332, 1.69,.36, 1.69,.433, 1.65,.46, 1.25,.46], iron, 48)
	_tower_turn(deck, [1.27,2.64, 1.78,2.64, 1.86,2.68, 2.17,2.68, 2.17,2.715, 2.14,2.715], iron, 48)
	for h: float in [.46,1.29,1.81,2.64]:
		_tower_turn(deck, [1.28,h-.017, 1.467,h-.017, 1.474,h, 1.467,h+.017, 1.28,h+.017],
			brass.darkened(.16), 48)
	_tower_turn(deck, [.21,4.375, .23,4.375, .23,4.48, .13,4.57, .06,5.85, 0.,5.85], iron, 20)
	_tower_turn(deck, [.1,4.75, .16,4.82, .177,4.91, .16,5., .091,5.08], brass, 20)


func _tower_glass(p: Vector3, deck: Vector3) -> void:
	var spring := p + Vector3(0.,2.61,3.116)
	for i in 24:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, PI*i/24)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, PI*(i+1)/24)
		_tri(spring, spring+b*.64, spring+a*.64, Color("#ecad62"))
	_tower_turn(p + Vector3(0.,1.87,3.12), [.178,.032, .153,.037, 0.,.039],
		Color("#c98b46"), 40, Vector3.BACK)

	# A convex central belt and stepped glass prisms above and below it.
	# The short return facets are dimmer so the ridges survive tonemapping.
	_tower_turn(deck, [1.3,1.29, 1.39,1.38, 1.43,1.5, 1.43,1.6, 1.39,1.72, 1.3,1.81],
		Color("#ffda91"), 48)
	for i in 6:
		var upper := 1.81 + .14*i
		var lower := 1.29 - .14*i
		var r := 1.43 - .016*i
		var amber := Color("#ffc168").darkened(.041*i)
		var edge := Color("#ce7d33").darkened(.039*i)
		_tower_turn(deck, [1.3,upper, r,upper+.11], amber, 48)
		_tower_turn(deck, [r,upper+.11, 1.3,upper+.14], edge, 48)
		_tower_turn(deck, [1.3,lower-.14, r,lower-.11], edge, 48)
		_tower_turn(deck, [r,lower-.11, 1.3,lower], amber, 48)


func _grass(p: Vector3) -> void:
	var tint := Color("#425535").lerp(Color("#b9a667"), _rng.randf())
	var length := _rng.randf_range(0.26, 0.65)
	for i in 8:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var across := d.cross(Vector3.UP) * length * 0.063
		var root := p + d * length * 0.15
		var tip := root + (Vector3.UP * _rng.randf_range(0.64, 1.1) + d * 0.68) * length
		var mid := root.lerp(tip, 0.54) + Vector3.UP * length * 0.18
		_quad(root - across, root + across, mid + across, mid - across, tint.darkened(0.21))
		_tri(mid - across, mid + across, tip, tint)


func _stone(p: Vector3, radius: float, tint: Color) -> void:
	_kind = ROCK
	var prev := PackedVector3Array()
	var angle := _scatter.randf() * TAU
	var lean := Vector3.RIGHT.rotated(Vector3.UP,angle)
	var stretch := Vector3(1.0,1.,_scatter.randf_range(.68,1.14))
	for ring in 5:
		var rim := PackedVector3Array()
		var r: float = [.89,1.,.91,.7,.31][ring]
		var h: float = [-.77,.06,.44,.72,.84][ring]
		for j in 11:
			var d := Vector3.RIGHT.rotated(Vector3.UP,angle + j * TAU/11)
			var v := d*stretch*r*(.94+.15*sin(j*4.2+angle)+_scatter.randf_range(-.09,.09))
			v.y = h - .21*lean.dot(d)*r + _scatter.randf_range(-.068,.068)
			rim.append(p + radius*(v+.21*h*lean))
		for j in 11:
			if ring > 0:
				_quad(prev[j], prev[j-1], rim[j-1], rim[j], tint)
			if ring == 4:
				_tri(p+radius*(Vector3.UP*.85+lean*.17),rim[j],rim[j-1],tint)
		prev = rim


func _shrub() -> void:
	# A rosette of folded leaves surrounded by smaller shoots.
	for j in 4:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j*2.4)
		var root := Vector3.DOWN*.13 if j == 0 else dir*.43 + Vector3.DOWN*.16
		var size := 1.14 if j == 0 else .72
		for i in 16:
			var d := Vector3.RIGHT.rotated(Vector3.UP, i*2.4+j)
			var edge := d.cross(Vector3.UP) * size * _scatter.randf_range(.06,.105)
			var axis := d * (.16 + i*.036) + Vector3.UP * (1.42 - i*.064)
			var end := root + axis*size*_scatter.randf_range(.67,1.04)
			var fold := root.lerp(end,.56) + Vector3.UP*.17*size
			var green := Color("#234835").lerp(Color("#889344"), _scatter.randf())
			for sign_x: float in [-1.,1.]:
				var wing := fold + edge*sign_x - Vector3.UP*.04*size
				_tri(root,fold,wing,green.darkened(.23))
				_tri(fold,end,wing,green)


func _palm(terrain: Node3D, p: Vector3, size: float) -> void:
	_kind = TRUNK
	var lean := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * size * _scatter.randf_range(.12,.38)
	var crown := p - Vector3.UP * .65
	for i in 13:
		var t := float(i + 1) / 13
		var next := p + Vector3.UP * size * t + lean * sin(t*1.42)
		_frustum(crown,next,.28 - t*.11+.18*exp(-t*21.),.25-t*.11,Color("#99816c"),10)
		crown = next
	_collider(p+lean*.19+Vector3.UP*1.35,.31,3.6)
	# Register the actual leaning crown, not the foot of the trunk.
	terrain.flora.append({"id": "coconut_palm", "position": _body.to_global(crown),
		"length": size, "island": "lighthouse_island"})
	_kind = LEAF
	for i in 5:
		var fruit := crown + Vector3.RIGHT.rotated(Vector3.UP, 1.257*i)*.25 - Vector3.UP*(.27 + .11*(i%2))
		_frustum(fruit - Vector3.UP*.17, fruit, .045, .13, Color("#909445"), 7)
		_frustum(fruit, fruit + Vector3.UP*.19, .13, .046, Color("#778237"), 7)
	for i in 16:
		var forward := Vector3.RIGHT.rotated(Vector3.UP, i*2.4+lean.z)
		var side := forward.cross(Vector3.UP)
		var reach := size * _scatter.randf_range(.34,.51)
		var rise := .89 - i*.094
		var green := Color("#175239").lerp(Color("#849947"), _scatter.randf()*.91)
		if i >= 14:
			green = green.lerp(Color("#aa7846"), .72)
		var prev := crown
		for j in 18:
			var t := float(j + 1)/18
			var tip := crown + reach*(forward*t + Vector3.UP*(rise*t + .34*sin(t*PI)))
			var width := reach*(.031 + .131*sin(t*PI))
			var rib := side*reach*(.018-.013*t)
			_quad(prev-rib,prev+rib,tip+rib,tip-rib,green.darkened(.22))
			for sign_x: float in [-1.,1.]:
				var fringe := (side*sign_x - Vector3.UP*.55 + forward*(.55+.59*t)) * width
				var end := prev + fringe*_scatter.randf_range(.85,1.15)
				var split := prev.lerp(tip, _scatter.randf_range(.57,1.))
				var bend := end.lerp(prev,.38) + Vector3.UP*width*.19
				var leaf := green.darkened(_scatter.randf()*.21)
				_quad(prev,split,bend+(tip-prev)*.49,bend,leaf)
				_tri(bend,bend+(tip-prev)*.49,end-Vector3.UP*width*.22,leaf)
			prev = tip


func _collider(centre: Vector3, radius: float, height_m: float) -> void:
	var shape := CylinderShape3D.new()
	shape.height = height_m
	shape.radius = radius
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = centre
	_body.add_child(node)


func _frustum(base: Vector3, top: Vector3, r1: float, r2: float, color: Color, sides := 20) -> void:
	var a := Vector3.RIGHT
	for i in sides:
		var b := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / sides)
		_quad(base + a * r1, base + b * r1, top + b * r2, top + a * r2, color)
		_tri(top, top + a * r2, top + b * r2, color)
		a = b


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_uv(Vector2(_kind, clampf((a.y+b.y+c.y)*.48,0.,1.)))
	_surface.set_color(color.srgb_to_linear())
	_surface.set_normal((c - a).cross(b - a).normalized())
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)
