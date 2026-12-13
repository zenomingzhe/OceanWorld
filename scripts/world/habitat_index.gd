extends RefCounted
## Index static scenery once. Scenery silhouettes identify habitat types, never
## a species record. Distances and the reticle use the middle of the mesh.
const NOTES := {
	"muricella": ["柳珊瑚", "Muricella sea fan", "细看红色的珊瑚虫。形似珊瑚虫的小突起也可能长在豆丁海马身上。"],
	"seagrass": ["海草丛", "Seagrass", "海草会开花。留意草叶间躲藏的幼鱼。"],
	"kelp": ["大型褐藻", "Kelp", "与海草不同，褐藻没有真正的根，靠固着器附在岩石上。"],
	"coral_fan": ["扇状珊瑚", "Sea fan", "细枝排成扇面，水流会把食物带到珊瑚虫附近。"],
	"coral_branching_prop": ["枝状珊瑚", "Branching coral", "珊瑚虫是动物。枝杈间的空隙能为小鱼遮挡捕食者。"],
	"coral_table": ["桌状珊瑚", "Table coral", "观察平展的生长形态和下方形成的阴影。"],
	"coral_tube": ["管状海绵群", "Tube sponges", "水从小孔进入海绵，经过过滤再从较大的孔排出。"],
	"mineral_vent": ["热液喷口", "Hydrothermal vent", "喷口附近的微生物能利用化学能合成有机物。找找附近的管虫。"],
	"rock": ["海底岩礁", "Rocky outcrop", "观察岩石表面和缝隙，寻找附着生物与躲藏的小动物。"],
	"shipwreck": ["沉船", "Shipwreck", "沉船为附着生物提供硬表面，也形成可供鱼类躲藏的空间。"],
}
const CELL := 8.0
var _cells := {}
var _rocks: Array[Dictionary] = []
var _vents: Array[Dictionary] = []
var _chimney: TriangleMesh


func build(records: Array) -> void:
	_cells.clear()
	_chimney = null
	for record: Dictionary in records:
		var key: String = record.name
		if key.begins_with("rock_"):
			key = "rock"
		if not NOTES.has(key):
			continue
		var point: Vector3 = record.position + Vector3.UP * record.center_y * record.scale
		var cell := _cell(point)
		if not _cells.has(cell):
			_cells[cell] = []
		var prop := {"key": key, "point": point,
			"radius": float(record.radius * record.scale),
			"height": float(record.height * record.scale)}
		if key == "mineral_vent" and record.has("inverse"):
			# A single triangle tree handles every rotated and scaled outcrop.
			# A sphere would reject clear lines between neighbouring chimneys.
			if _chimney == null:
				_chimney = TriangleMesh.new()
				_chimney.create_from_faces(record.geometry.get_faces())
			prop.inverse = record.inverse
		_cells[cell].append(prop)


func _cell(point: Vector3) -> Vector2i:
	return Vector2i((Vector2(point.x, point.z) / CELL).floor())


func nearby(origin: Vector3, forward: Vector3, cone: float) -> Array[Dictionary]:
	_rocks.clear()
	_vents.clear()
	var candidates: Array[Dictionary] = []
	var cell := _cell(origin)
	for x in range(-2, 3):
		for z in range(-2, 3):
			for prop: Dictionary in _cells.get(cell + Vector2i(x, z), []):
				var offset: Vector3 = prop.point - origin
				var distance := offset.length()
				if distance < 0.15 or distance > 16.0:
					continue
				var dot := offset.dot(forward) / distance
				if prop.has("inverse"):
					_vents.append(prop)
				if prop.key == "rock" and dot > 0:
					_rocks.append(prop)
				if dot < 0.84:
					continue
				var angle := acos(clampf(dot, -1.0, 1.0))
				var extent := minf(0.34, maxf(prop.radius * .48, prop.height * .28) / distance)
				if angle > maxf(cone + extent, .31):
					continue
				candidates.append({"note": prop.key, "kind": "habitat", "species_id": "",
					"position": prop.point, "distance": distance, "angle": angle,
					"extent": extent, "score": angle + distance * .002 + .012})
	return candidates


# Soft vegetation has no collision. Penalise sight lines that cross a canopy.
# This is only used when choosing a viewpoint for a small animal.
func canopy_cost(eye: Vector3, subject: Vector3) -> float:
	var cell := _cell(subject)
	var score := 0.
	for x in range(-1, 2):
		for z in range(-1, 2):
			for plant: Dictionary in _cells.get(cell + Vector2i(x,z), []):
				if plant.key != "seagrass" and plant.key != "kelp":
					continue
				var center: Vector3 = plant.point
				if center.distance_squared_to(subject) > pow(4.0+plant.height*.6,2.):
					continue
				var radius := maxf(.18,plant.radius*.89)
				var start: float = center.y-plant.height*.5
				for i in 8:
					var sample := eye.lerp(subject,.125*i)
					if sample.y < start or sample.y > start+plant.height*1.08:
						continue
					var gap := Vector2(sample.x-center.x, sample.z-center.z).length()
					score += maxf(0.,1.-gap/radius) * (1.-.07*i)
	return score


# Batched rocks have no physics bodies. Approximate their solid cores.
func blocked(origin: Vector3, point: Vector3, rock_target := false) -> bool:
	for prop: Dictionary in _vents:
		if point.is_equal_approx(prop.point):
			continue
		var local: Transform3D = prop.inverse
		if not _chimney.intersect_segment(local * origin, local * point).is_empty():
			return true
	if rock_target:
		return false
	var delta := point - origin
	for prop: Dictionary in _rocks:
		var radius: float = maxf(.01, prop.radius * .75)
		var axes := Vector3(radius, maxf(.01, prop.height * .42), radius)
		var relative: Vector3 = (prop.point - origin) / axes
		var ray := delta / axes
		var t := ray.dot(relative) / maxf(ray.length_squared(), .000001)
		if t > 0.0 and t < 1.0 and (ray * t - relative).length_squared() < 1.0:
			return true
	return false
