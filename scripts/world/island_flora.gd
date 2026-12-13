extends RefCounted
## A shared mesh per species, rotated and scaled independently at each growth site.
## All dimensions are relative to the illustrated plant height.
const Banks := preload("res://scripts/world/outer_reefs.gd")
const UP := Vector3.UP
const BLADE := Vector2(.89, .52)
const OVAL := Vector2(.85, .92)
const ROUND := Vector2(1., .94)
const NOTCHED := Vector2(.71, 1.)


# A mesh lives for as long as its stand or preview. Avoid pinning resources at shutdown.
static var _models := {}
static var _material: WeakRef
var _s := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var _green := Color.WHITE
var _wood := Color("#916447")


# Growth form controls wind response. Woody twigs keep their leaf bases fixed.
var _wind := .48
var _pivot := Vector3.ZERO
var _wooded := false
var _vertices := 0


static func mesh(entry: Dictionary) -> Mesh:
	var ref: WeakRef = _models.get(entry.id)
	var model: Mesh = ref.get_ref() if ref else null
	if model == null:
		var plant = new()
		model = plant._generate(entry)
		_models[entry.id] = weakref(model)
	return model


static func material() -> ShaderMaterial:
	var shared: ShaderMaterial = _material.get_ref() if _material else null
	if shared == null:
		shared = ShaderMaterial.new()
		shared.shader = preload("res://shaders/coastal.gdshader")
		shared.set_shader_parameter("bark", preload("res://assets/surfaces/bark_brown_01_albedo.jpg"))
		shared.set_shader_parameter("ridges", preload("res://assets/surfaces/bark_brown_01_normal.jpg"))
		shared.set_shader_parameter("stone", preload("res://assets/surfaces/rock_face_03_albedo.jpg"))
		shared.set_shader_parameter("cracks", preload("res://assets/surfaces/rock_face_03_normal.jpg"))
		_material = weakref(shared)
	return shared


# Basalt keeps its hard edges. Plant surfaces use shared, smoothly shaded vertices.
func _tri(a: Vector3,b: Vector3,c: Vector3,color: Color,kind := 1) -> void:
	_s.set_color(color.srgb_to_linear())
	_s.set_normal((c-a).cross(b-a).normalized())
	for p: Vector3 in [a,b,c]:
		_s.set_uv(Vector2(kind,clampf(p.y,.0,1.)*.68))
		_s.add_vertex(p)


func _stem(start: Vector3, end: Vector3, r: float, tip: float, color: Color, n := 6, kind := 2) -> void:
	var axis := start.direction_to(end)
	var arm := axis.cross(Vector3.RIGHT if absf(axis.x)<.92 else Vector3.FORWARD).normalized()
	for i in n:
		var d := arm.rotated(axis,i*TAU/n)
		var e := arm.rotated(axis,(i+1)*TAU/n)
		_tri(start+d*r,end+e*tip,start+e*r,color,kind)
		_tri(start+d*r,end+d*tip,end+e*tip,color,kind)
		_tri(end,end+e*tip,end+d*tip,color,kind)


func _point(p: Vector3, n: Vector3, tone: Color, kind := 1, uv2 := Vector2.ZERO, flex := -1.) -> int:
	_s.set_normal(n)
	_s.set_color(tone.srgb_to_linear())
	if flex < 0.:
		var distance := p.y if _pivot == Vector3.ZERO else p.distance_to(_pivot)
		flex = clampf(distance * _wind, 0., 1.)
	_s.set_uv(Vector2(kind, flex))
	_s.set_uv2(uv2)
	_s.add_vertex(p)
	_vertices += 1
	return _vertices - 1


func _face(a: int, b: int, c: int, flip := false) -> void:
	_s.add_index(a)
	_s.add_index(c if flip else b)
	_s.add_index(b if flip else c)


func _dir(i: int) -> Vector3:
	return Vector3.RIGHT.rotated(UP, i * 2.39996 + _rng.randf_range(-.16, .16))


# Transport the ring along the centreline. Rings share vertices at the bends,
# so there are no sliced-off caps or daylight between successive segments.
func _tube(path: PackedVector3Array, radii: PackedFloat32Array, tone: Color,
		sides := 5, kind := 2) -> void:
	var side := Vector3.ZERO
	var last := path.size() - 1
	for j in path.size():
		var tangent := (path[mini(j + 1, last)] - path[maxi(0, j - 1)]).normalized()
		side = side.slide(tangent)
		if side.length_squared() < .01:
			side = tangent.cross(Vector3.RIGHT if absf(tangent.x) < .9 else UP)
		side = side.normalized()
		var start := _vertices
		var shade := tone.darkened(.14 * (1. - float(j) / last))
		for i in sides:
			var radial := side.rotated(tangent, i * TAU / sides)
			_point(path[j] + radial * radii[j], radial, shade, kind)
		if j > 0:
			for i in sides:
				var a := start + i
				var b := start + (i + 1) % sides
				_face(a - sides, b, b - sides)
				_face(a - sides, a, b)
		if j == last:
			var cap := _vertices
			for i in sides:
				var radial := side.rotated(tangent, i * TAU / sides)
				_point(path[j] + radial * radii[j], tangent, shade, kind)
			for i in range(1, sides - 1):
				_face(cap, cap + i + 1, cap + i)


# UV2.x measures distance from the central vein. UV2.y goes from petiole to tip.
# A distinct tip shape gives the railroad vine its characteristic cleft.
func _leaf(base: Vector3, blade: Vector3, width: float, hue: Color, profile := BLADE,
		arch := .18, roll := 0.) -> void:
	var tip := base + blade
	var lateral := blade.cross(UP).normalized().rotated(blade.normalized(), roll)
	var n := lateral.cross(blade).normalized()
	var bend := n * blade.length() * arch
	var fold := .42 if profile == BLADE else .20
	var p := base + blade * .32 + bend * .8
	var q := base + blade * .72 + bend
	var end := tip - blade * .19 + bend * .8 if profile == NOTCHED else tip
	var root := _point(base, n, hue.darkened(.33), 1, Vector2.ZERO, 0. if _wooded else -1.)
	var a := _point(p, n, hue, 1, Vector2(0, .32), .11 if _wooded else -1.)
	var b := _point(q, n, hue.lightened(.045), 1, Vector2(0, .72), .21 if _wooded else -1.)
	var apex := _point(end, n, hue.lightened(.07), 1, Vector2.DOWN, .26 if _wooded else -1.)
	for sign_x: float in [-1., 1.]:
		var dir := lateral * sign_x
		var normal := (n + dir * fold).normalized()
		var side := (dir - n * fold) * width
		var l := _point(p + side * profile.x, normal, hue.darkened(.18), 1, Vector2(sign_x, .32), .13 if _wooded else -1.)
		var r := _point(q + side * profile.y, normal, hue, 1, Vector2(sign_x, .72), .23 if _wooded else -1.)
		var flip := sign_x < 0.
		_face(root, a, l, flip)
		_face(a, b, l, flip)
		_face(l, b, r, flip)
		if profile in [NOTCHED, ROUND]:
			var wing := tip + side * .56 + bend * .34
			if profile == ROUND:
				wing -= blade * .07
			var c := _point(wing, normal, hue, 1, Vector2(sign_x, .97), .26 if _wooded else -1.)
			_face(b, c, r, flip)
			_face(b, apex, c, flip)
		else:
			_face(b, apex, r, flip)


# Two shaded rings plus poles produce a closed, smooth ovoid without inner caps.
func _fruit(p: Vector3, radius: float, hue: Color, stretch := 1., sides := 4) -> void:
	var height := UP * radius * stretch
	var bottom := _point(p - height, -UP, hue.darkened(.29))
	var top := _point(p + height, UP, hue.lightened(.09))
	var ring := _vertices
	for i in sides:
		var d := Vector3.RIGHT.rotated(UP, TAU * i / sides)
		var base := p + d * radius
		_point(base - height * .42, (d - UP * .45).normalized(), hue.darkened(.12))
		_point(base + height * .42, (d + UP * .45).normalized(), hue)
	for i in sides:
		var a := ring + 2 * i
		var b := ring + 2 * ((i + 1) % sides)
		_face(bottom, a, b)
		_face(a, b + 1, b)
		_face(a, a + 1, b + 1)
		_face(top, b + 1, a + 1)


func _roots(form: String) -> void:
	if form == "root":
		_wood = Color("#98583e")
		# Arching stilts brace each other, then taper into the mud.
		for i in 10:
			var d := _dir(i)
			var join := UP * _rng.randf_range(.21, .46)
			var reach := d * _rng.randf_range(.19, .36)
			var bend := reach.rotated(UP, .13) * .70 + join * .72
			var knee := reach + join * .39
			_tube([join, join * .945 + reach * .30, bend, knee, reach * 1.12 - UP * .19],
				[.022, .018, .012, .009, .005], _wood)
			if i % 2 == 0:
				var fork := reach.rotated(UP, .38)
				_tube([bend, fork + join * .48, fork * 1.21 - UP * .18], [.01, .008, .003], _wood, 4)
	elif form == "air":
		_wood = Color("#735f50")
		for i in 34:
			var p := _dir(i) * _rng.randf_range(.08, .39)
			_tube([p - UP * .14, p + UP * _rng.randf_range(.037, .101)],
				[.007, .003], _wood, 4)
	elif form == "white":
		_wood = Color("#a89478")
	for i in (0 if form == "root" else 5):
		var toe := _dir(i) * _rng.randf_range(.074, .13)
		_tube([UP * .13, toe * .5 + UP * .025, toe - UP * .155], [.026, .018, .009], _wood)


func _cluster(p: Vector3, grapes: bool) -> void:
	var count := 7 if grapes else 3
	var step := Vector3(.004, -.016, .002) if grapes else Vector3(.013, .006, -.005)
	_tube([p, p + step * count], [.003, .0015], Color("#906544"), 3)
	for j in count:
		var c := p + step * (j + 1) + _dir(j) * .010
		var shade := Color("#803859").lerp(Color("#3c263e"), .13 * j) if grapes else Color("#ab6038")
		_fruit(c, .014 if grapes else .012, shade, 1.18)


func _shoot(start: Vector3, tip: Vector3, form: String) -> void:
	_tube([start, tip], [.008, .002], _wood, 4)
	var paired := form in ["white", "air", "root"]
	var shape := ROUND if form == "grape" else (BLADE if form in ["button", "air"] else OVAL)
	var half_width := .46 if form == "grape" else (.29 if form == "white" else .218)
	var turn := _rng.randf() * TAU
	for i in (8 if paired else 7):
		var index := floori(i * .5) if paired else i
		var node := start.lerp(tip, .37 + index * (.21 if paired else .105))
		var angle := turn + (index * PI * .5 + (i % 2) * PI if paired else i * 2.4)
		var dir := Vector3.RIGHT.rotated(UP, angle)
		dir.y = _rng.randf_range(-.46, .67)
		var length := _rng.randf_range(.076, .121)
		var tone := _green.lerp(Color("#dfc464"), _rng.randf() * .16)
		tone = tone.darkened(.23 * (1. - node.y))
		_leaf(node, dir * length, length * half_width, tone, shape, .15, _rng.randf_range(-.32, .32))


func _tree(form: String) -> void:
	_wooded = true
	_wind = 0.
	_roots(form)
	var lean := Vector3(.033, .63, .018)
	var low := Vector3.UP * (.19 if form == "root" else -.17)
	_tube([low, UP * .22, lean * .67, lean], [.037, .031, .023, .012], _wood, 8)
	for i in 9:
		var d := _dir(i)
		var t := i * .125
		var start := lean * lerpf(.38 if form == "root" else .21, 1., t)
		var reach := lerpf(.285, .079, t) + _rng.randf_range(-.05, .05)
		var end := d * reach + UP * lerpf(.50 if form == "button" else .59, .78, t)
		var elbow := start.lerp(end, .52) + d.rotated(UP, .36) * .059
		_tube([start, elbow, end], [.022, .011, .005], _wood)
		for j in 5:
			var axis := _dir(i + j)
			var tip := end + axis * .128 + UP * _rng.randf_range(-.067, .14)
			var stem := elbow.lerp(end, .6 + .10 * j)
			_shoot(stem, tip, form)
			if j == 1 and form in ["grape", "button"]:
				_cluster(tip, form == "grape")


func _fan(origin: Vector3, axis: Vector3, size: float, hue: Color) -> void:
	var lateral := axis.cross(UP).normalized()
	var n := lateral.cross(axis).normalized()
	var base := _point(origin, n, hue.darkened(.21))
	var prev := -1
	for i in 18:
		var angle := (i - 8.5) * .143
		var ray := axis * cos(angle) + lateral * sin(angle)
		var valley := origin + ray * size * _rng.randf_range(.52, .65)
		var rim := _point(valley, n, hue.darkened(.21), 1, Vector2(1., .57))
		if i > 0:
			var rib := ray.rotated(n, .0715)
			var ridge := origin + (rib * .56 + n * .056) * size
			var end := origin + (rib * _rng.randf_range(.85, 1.06) - UP * .089) * size
			var spine := _point(ridge, n, hue.lightened(.095), 1, Vector2(0., .56))
			var tip := _point(end, n, hue, 1, Vector2.DOWN)
			_face(base, prev, spine)
			_face(prev, tip, spine)
			_face(base, spine, rim)
			_face(spine, tip, rim)
		prev = rim


func _palmetto() -> void:
	_wind = .58
	var crown := Vector3(.088, .182, 0.)
	_pivot = crown
	_tube([Vector3(-.23, -.175, 0.), Vector3(0., .076, 0.), crown], [.061, .07, .052], _wood, 8)
	for i in 15:
		var d := _dir(i)
		var t := i / 14.
		var reach := crown + d * (.13 + .37 * t) + UP * (.46 - .49 * t)
		var hue := _green.lerp(Color("#c1b271"), .43 * t)
		_tube([crown, reach], [.013, .006], hue, 4, 1)
		var lateral := d.cross(UP)
		for j in 9:
			var p := crown.lerp(reach, .19 + .081 * j)
			var q := p + (reach - crown) * .056
			var thorn := p + lateral * (.021 if j % 2 else -.021)
			var normal := (thorn - p).cross(q - p).normalized()
			_face(_point(p, normal, hue), _point(q, normal, hue), _point(thorn, normal, hue))
		var axis := (d * (.4 + t) + UP * (1.18 - 1.45 * t)).normalized()
		_fan(reach, axis, .348 + .065 * t, hue)


func _coconut() -> void:
	_wind = .98
	var trunk := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 13:
		var t := i / 12.
		trunk.append(Vector3(.092 * sin(t * 1.87), t * .91 - .16, .027 * t))
		radii.append(.022 + .024 * exp(-9. * absf(t - .14)) + .003 * cos(i * PI))
	_tube(trunk, radii, _wood, 9)
	var crown := trunk[-1]
	_pivot = crown
	for i in 14:
		var d := _dir(i)
		var lateral := d.cross(UP)
		var age := i / 13.
		var end := crown + d * (.29 + .181 * age) + UP * (.185 - .41 * age)
		var hue := _green.lerp(Color("#a3bb55"), _rng.randf() * .42)
		if i >= 12:
			hue = hue.lerp(Color("#96712c"), .58)
		var rib := PackedVector3Array([crown])
		var taper := PackedFloat32Array([.009])
		for j in range(1, 12):
			var t := j / 11.
			var node := crown.lerp(end, t) + UP * .126 * sin(t * PI)
			rib.append(node)
			taper.append(.007 - .006 * t)
			for side: float in [-1., 1.]:
				var length := (.05 + .089 * sin(t * PI)) * _rng.randf_range(.9, 1.1)
				var axis := lateral * side + d * (.46 + t * .28) - UP * (.19 + age * .56 + t * .24)
				_leaf(node, axis * length, .014, hue, BLADE, .119, side * .32)
		_tube(rib, taper, hue.darkened(.23), 3, 1)
		if i < 8:
			_fruit(crown + d * .033 - UP * .019, .022, Color("#99813a"), 1.24, 7)


# A narrow throat and flared, scalloped lip for funnel flowers. Invert and
# shorten the same construction for pendant yucca bells.
func _bloom(origin: Vector3, axis: Vector3, width: float, cream := false) -> void:
	var n := axis.normalized()
	var side := axis.cross(Vector3.RIGHT).normalized()
	var hue := Color("#fff4c8") if cream else Color("#d958ad")
	var throat := Color("#aaa24e") if cream else Color("#6c1044")
	var base := _point(origin, n, throat)
	var start := _vertices
	var count := 10 if cream else 20
	for i in count:
		var d := side.rotated(n, TAU * i / count)
		var rim := origin + axis * (1. if i % 2 else .91) + d * width
		var lip := hue.lightened(.14) if i % 2 else hue
		var wall := origin + axis * .5 + d * width * (.87 if cream else .29)
		_point(wall, (n - d * 2.).normalized(), throat.lerp(hue, .66))
		_point(rim, (n - d * .30).normalized(), lip)
	for i in count:
		var a := start + 2 * i
		var b := start + 2 * ((i + 1) % count)
		_face(base, b, a)
		_face(a, b, b + 1)
		_face(a, b + 1, a + 1)


func _yucca() -> void:
	_wind = .24
	_tube([-UP * .18, UP * .17, UP * .31], [.087, .059, .035], _wood, 7)
	for i in 50:
		var t := i / 49.
		var leaf := _dir(i) * (.09 + t * .46) + UP * (.60 - t * .83)
		var base := UP * (.27 - t * .134)
		var hue := _green.lerp(Color("#a18141"), smoothstep(.78, 1., t))
		_leaf(base, leaf, .036, hue, BLADE, .14)
	_tube([UP * .20, UP * 1.014], [.018, .005], _green, 5, 1)
	for i in 17:
		var p := UP * (1.01 - .015 * i)
		var d := _dir(i)
		var stem := p + d * (.034 + .007 * i)
		_tube([p, stem], [.005, .002], _green, 3, 1)
		_bloom(stem, d * .026 - UP * .054, .027, true)


# Two opposed ridges give sea purslane thickness even when seen edge-on.
func _fleshy_leaf(p: Vector3, blade: Vector3, hue: Color) -> void:
	var mid := p + blade * .59 + UP * .029
	var d := blade.normalized()
	var lateral := d.cross(UP).normalized()
	var n := lateral.cross(d)
	var start := _point(p, (n - d).normalized(), hue.darkened(.22))
	var tip := _point(p + blade, d, hue.lightened(.07), 1, Vector2.DOWN)
	var ridge := _point(mid + n * .038, n, hue.lightened(.08), 1, Vector2(0., .59))
	var belly := _point(mid - n * .027, -n, hue.darkened(.29))
	for sign_x: float in [-1., 1.]:
		var side := lateral * sign_x
		var rim := _point(mid + side * .073, side, hue, 1, Vector2(sign_x, .59))
		var flip := sign_x < 0.
		_face(start, ridge, rim, flip)
		_face(ridge, tip, rim, flip)
		_face(start, rim, belly, flip)
		_face(belly, rim, tip, flip)


func _creeper(vine: bool) -> void:
	_wind = .20
	var stem := _green.darkened(.13) if vine else Color("#b95640")
	for i in 7:
		var d := _dir(i)
		var path := PackedVector3Array([d * .13 - UP * .14])
		var radii := PackedFloat32Array([.031])
		var reach := _rng.randf_range(1.1, 1.65)
		for j in 6:
			var t := (j + 1) / 6.
			var p := d * t * reach + UP * (.09 + .22 * pow(t, 4.))
			p += d.cross(UP) * _rng.randf_range(-.091, .091)
			path.append(p)
			radii.append(.028 - .017 * t)
			if j in [1, 4]:
				_tube([p, p - UP * .32], [.016, .004], stem.darkened(.27), 3, 1)
			var lateral := d.cross(UP) * (1. if j % 2 else -1.)
			var hue := _green.lerp(Color("#b6bf51"), _rng.randf() * .27)
			if vine:
				var tip := p + lateral * .113 + UP * .11
				_tube([p, tip], [.016, .01], stem, 3, 1)
				_leaf(tip, (d * .6 + lateral + UP * .14) * .39, .182, hue, NOTCHED, .12)
			else:
				for sign_x: float in [-1., 1.]:
					var blade := lateral * sign_x * .22 + d * .148 + UP * (.08 + t * .27)
					_fleshy_leaf(p, blade, hue)
		_tube(path, radii, stem, 4, 1)
		if vine and i % 2 == 0:
			var pedicel := path[-1] + UP * .22
			_tube([path[-1], pedicel], [.016, .029], stem, 4, 1)
			_bloom(pedicel, UP * .271 + d * .105, .249)
			_fruit(pedicel + UP * .114, .033, Color("#fff0b1"), 1.45)


func _sunflower() -> void:
	_wind = .35
	for i in 8:
		var d := _dir(i)
		var tip := d * _rng.randf_range(.13, .52) + UP * (.939 - i * .053)
		var start := d * .042 - UP * .15
		var bend := tip * .47 + d * .12
		_tube([start, bend, tip], [.021, .014, .009], _green, 4, 1)
		for j in 7:
			var root := start.lerp(bend, .34 + j * .20) if j < 4 else bend.lerp(tip, (j - 3) * .23)
			_leaf(root, _dir(j + i) * .204 + UP * .03, .071, _green, OVAL)
		var axis := (d * .87 + UP).normalized()
		var edge := d.cross(UP)
		var brown := Color("#522812")
		var centre := _point(tip + axis * .026, axis, brown)
		var first := _vertices
		for j in 15:
			var dir := edge.rotated(axis, TAU * j / 15.)
			_point(tip + dir * .048, axis, Color("#a95312") if j % 2 else brown)
		for j in 15:
			_face(centre, first + (j + 1) % 15, first + j)
			var dir := edge.rotated(axis, TAU * j / 15.)
			var side := dir.cross(axis)
			var end := tip + dir * _rng.randf_range(.117, .148) + axis * .018
			var mid := tip.lerp(end, .73) + axis * .013
			var gold := Color("#ffbd11").lightened(.12 * _rng.randf())
			var a := _point(tip + dir * .028, axis, Color("#de6a0e"))
			var b := _point(mid + side * .026, axis, gold)
			var c := _point(mid - side * .026, axis, gold)
			var apex := _point(end, axis, gold.lightened(.21))
			_face(a, c, b)
			_face(b, c, apex)


func _oats() -> void:
	_wind = .78
	for i in 9:
		var d := _dir(i)
		var base := d * .121
		var top := d * _rng.randf_range(.12, .34) + UP * _rng.randf_range(.67, .858)
		var tip := top + d * .127 + UP * .125
		_tube([base - UP * .16, top, tip], [.009, .004, .002], _green, 4, 1)
		for j in 7:
			var blade := _dir(i + j) * .25 + UP * (.64 - .081 * j)
			_leaf(base, blade, .011, _green.darkened(.019 * j), BLADE, .28)
		for j in 6:
			var node := top.lerp(tip, j * .2)
			var side := d.cross(UP) * (.057 if j % 2 else -.057)
			var grain := node + side + d * (.12 - .014 * j) + UP * .017
			var gold := Color("#dbad54").lightened(.023 * j)
			_tube([node, grain], [.003, .002], gold, 3, 1)
			_leaf(grain, d * .042 - UP * .069, .019, gold, OVAL, .18, 1.21)


func _generate(entry: Dictionary) -> Mesh:
	_rng.seed = hash(entry.id)
	_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_green = Color(entry.color)
	match entry.form:
		"palm": _coconut()
		"fan": _palmetto()
		"blade": _yucca()
		"vine", "succulent": _creeper(entry.form == "vine")
		"oats": _oats()
		"sun": _sunflower()
		_: _tree(entry.form)
	var model := _s.commit()
	model.surface_set_material(0, material())
	return model


# The same canonical geometry serves living specimens, atlas plates and turntable.
# Each patch is instanced by species. Identification uses its actual crown position.
func populate(terrain: Node3D) -> void:
	for id: String in ["caldera_isle","tidal_isle","sunring_atoll"]:
		var centre: Vector3 = terrain.habitat_zones[id].center
		var landing: Vector3 = centre + Banks.LANDFALL[id]
		if id=="caldera_isle":
			_basalt(terrain,centre)
		for key: String in CreatureDatabase.ids_in_group("coastal_flora"):
			var entry := CreatureDatabase.get_species(key)
			if not entry.habitat.has(id):
				continue
			var poses: Array[Transform3D] = []
			_rng.seed = hash(id+key)
			var tree: bool = entry.height>2.1
			var count := 38 if tree else 85
			if id=="tidal_isle" and entry.form in ["root","air","white"]:
				count = 74
			for attempt in 1700:
				if poses.size()>=count:
					break
				var offset := Vector2.from_angle(_rng.randf()*TAU)*sqrt(_rng.randf())*54.
				var p := centre+Vector3(offset.x,0,offset.y)
				if p.distance_to(landing)<4.7:
					continue
				p.y = terrain.ground_height_at(p.x,p.z)
				var shore: bool = entry.form in ["root","air","white"]
				if shore:
					var low: float = {"root":-.32,"air":.17,"white":.64}[entry.form]
					if p.y<low or p.y>low+1.19:
						continue
				elif p.y < (.67 if entry.height<2. else 1.23) or p.y>9.4:
					continue
				if entry.form in ["oats","sun","vine","succulent"] and (p.y > 3. or
						absf(terrain.ground_height_at(p.x+.38,p.z)-p.y) > .21 or
						absf(terrain.ground_height_at(p.x,p.z+.38)-p.y) > .21):
					continue
				var scale: float = entry.height*_rng.randf_range(.68,1.09)
				var radius := maxf(.38,scale*(.41 if tree else .75))
				if not terrain.seabed.reserve(Vector2(p.x,p.z),radius,.32):
					continue
				poses.append(Transform3D(Basis(UP,_rng.randf()*TAU).scaled(Vector3.ONE*scale),p))
				terrain.flora.append({"id": key, "position":p+UP*scale*(.75 if tree else .52),
					"length":scale,"island":id})
			_batch(terrain,mesh(entry),poses,key,centre,tree)


func _batch(parent: Node3D, model: Mesh, poses: Array[Transform3D], id: String, centre: Vector3, casts: bool) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = model
	multi.instance_count = poses.size()
	for i in poses.size():
		var tr := poses[i]
		tr.origin -= centre
		multi.set_instance_transform(i,tr)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.name = "Stand_" + id
	node.position = centre
	node.visibility_range_end = 445. if casts else 171.
	node.visibility_range_end_margin = 16.
	if not casts:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _basalt(terrain: Node3D, centre: Vector3) -> void:
	_rng.seed = 373
	_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_stem(-UP*1.1,UP,.52,.49,Color("#645855"),6,3)
	var stone := _s.commit()
	stone.surface_set_material(0,material())
	var poses: Array[Transform3D] = []
	for k in 14:
		var patch := centre+_dir(k)*_rng.randf_range(32.,46.)
		if patch.z>centre.z+18. and absf(patch.x-centre.x)<12.:
			continue
		for j in 30:
			var p := patch+_dir(j)*sqrt(j)*1.27
			p.y = terrain.ground_height_at(p.x,p.z)
			if p.y<.7 or not terrain.seabed.reserve(Vector2(p.x,p.z),.69):
				continue
			var h := _rng.randf_range(.87,5.7)*(1.2-j*.019)
			poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.4,h,1.4)),p))
			var rock := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var body := CylinderShape3D.new()
			body.height = 2.*h
			body.radius = .66
			shape.shape = body
			rock.collision_layer = 4
			rock.add_child(shape)
			rock.position = p
			terrain.add_child(rock)
	_batch(terrain,stone,poses,"basalt",centre,true)
