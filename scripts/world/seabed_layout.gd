extends RefCounted
## One spatial index for the entire placement pass. X/Y are the world X/Z
## coordinates, Z the root radius, W the full horizontal envelope. Two plants
## may intermingle their leaves. Rigid objects and animals need the full space.

const CELL := 5.0
var _cells := {}
var _radii := {}
var _audit := OS.get_environment("OW_SELFTEST") == "boids"
var _placed: Array[Vector4] = []
var rejected := 0


func radius_for(mesh: Mesh) -> float:
	if not _radii.has(mesh):
		var squared := 0.0
		for surface in mesh.get_surface_count():
			var points: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in points:
				squared = maxf(squared, point.x*point.x + point.z*point.z)
		_radii[mesh] = sqrt(squared)
	return _radii[mesh]


static func intersects(a: Vector4, b: Vector4) -> bool:
	var gap := a.z + b.z if a.z < a.w and b.z < b.w else a.w + b.w
	var dx := a.x - b.x
	var dz := a.y - b.y
	return dx*dx + dz*dz < gap*gap


func reserve(point: Vector2, radius: float, root_ratio := 1.0) -> bool:
	var item := Vector4(point.x, point.y, radius * root_ratio, radius)
	var start := Vector2i(((point - Vector2.ONE * radius) / CELL).floor())
	var end := Vector2i(((point + Vector2.ONE * radius) / CELL).floor())
	for x in range(start.x, end.x + 1):
		for z in range(start.y, end.y + 1):
			var cell := Vector2i(x,z)
			if not _cells.has(cell):
				continue
			for other: Vector4 in _cells[cell]:
				if intersects(item, other):
					rejected += 1
					return false
	for x in range(start.x, end.x + 1):
		for z in range(start.y, end.y + 1):
			var cell := Vector2i(x,z)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(item)
	if _audit:
		_placed.append(item)
	return true


func settle(center: Vector3, local: Vector3, radius: float) -> Vector3:
	# Find the nearest open patch without changing the species random stream.
	var point := Vector2(center.x + local.x, center.z + local.z)
	for i in 1024:
		var offset := Vector2.from_angle(i * 2.399963) * sqrt(float(i)) * maxf(0.54, radius * 0.54)
		if reserve(point + offset, radius):
			return local + Vector3(offset.x, 0, offset.y)
	push_error("No open seabed near %s for radius %.2f" % [point, radius])
	return local


func finish() -> void:
	# Check the accepted list independently of the hash grid, including
	# neighbours that straddle a cell boundary or have negative coordinates.
	if _audit:
		_placed.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x - a.w < b.x - b.w)
		var overlaps := 0
		for i in _placed.size():
			var current := _placed[i]
			for j in range(i + 1, _placed.size()):
				var other := _placed[j]
				if other.x - other.w > current.x + current.w:
					break
				if intersects(current, other):
					overlaps += 1
		print("SELFTEST_SEABED footprints=%d rejected=%d overlaps=%d result=%s" % [
			_placed.size(), rejected, overlaps, "PASS" if overlaps == 0 and not _placed.is_empty() else "FAIL"])
	_placed.clear()
	_cells.clear()
	_radii.clear()
