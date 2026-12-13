class_name AtlasSites
extends RefCounted
## Make one deterministic index of measured water columns for the expanded catalogue.
## Store height once so adding species doesn't multiply the physics query cost.

const COUNT := 3
const BOTTOM := ["flat", "octopus", "ray"]
const NEAR_BED := ["moray", "goby", "horse", "pipe", "cuttle", "rock", "bottomshark"]
var _columns := {}
var _used := {}
var _rim_heights := {}
var _terrain: TerrainBuilder


func _init(terrain: TerrainBuilder) -> void:
	_terrain = terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xA71A5
	# Coastal habitats need a finer grid than open water. Sample their actual
	# collision surfaces, including shallow shelves around the lighthouse.
	for zone: Dictionary in terrain.habitat_zones.values():
		var center: Vector3 = zone.center
		var radius := float(zone.radius)
		var n := clampi(ceili(radius * radius * .049), 180, 1250)
		for i in n:
			var offset := Vector2.from_angle(i * 2.399963) * radius * sqrt((i + .5) / n)
			_sample(terrain, center.x + offset.x, center.z + offset.y)
	for i in 2450:
		var point := Vector2.from_angle(i * 2.399963) * 850.0 * sqrt((i + .5) / 2450)
		_sample(terrain, point.x + rng.randf(), point.y + rng.randf())


func _sample(terrain: TerrainBuilder, x: float, z: float) -> void:
	if Vector2(x, z).length_squared() > 890.0 * 890.0:
		return
	var bed := terrain.ground_height_at(x, z)
	if bed > -1.25:
		return
	var bucket := terrain.get_habitat_at(Vector3(x, -1, z))
	if bucket == "lighthouse_island" and bed > -4.5:
		_add("intertidal", Vector3(x, bed, z))
	if bucket == "tidal_isle":
		bucket = "seagrass_meadow"
	if bucket == "caldera_isle":
		bucket = "rocky_reef"
	if bucket in ["lighthouse_island", "crescent_reef", "sunring_atoll"]:
		bucket = "coral_reef"
	var column := Vector3(x, bed, z)
	_add(bucket, column)
	if bed < -49:
		_add("deep_sea", column)


func _add(zone: String, column: Vector3) -> void:
	if not _columns.has(zone):
		_columns[zone] = []
	_columns[zone].append(column)


func choose(entry: Dictionary, rng: RandomNumberGenerator, bottom: bool, large: bool) -> Array[Vector3]:
	var sites: Array[Vector3] = []
	var profile := String(entry.atlas_profile)
	var lower := float(entry.depth_range_m[0])
	var upper := float(entry.depth_range_m[1])
	var deep: bool = "deep_sea" in entry.habitat
	if deep:
		# Represent the twilight zone at the same compressed depth as DeepSea.
		lower = 51.0 if lower >= 70 else maxf(49, lower)
		upper = minf(65, upper)
	else:
		upper = minf(45, upper)
	var tracks: Array = []
	for zone: String in entry.habitat:
		if _columns.has(zone):
			tracks.append(_columns[zone])
	var size := CreatureDatabase.species_size_m(entry.id)
	for i in COUNT:
		var best := Vector3.INF
		var score := -INF
		for track_index in tracks.size():
			var pool: Array = tracks[(i + track_index) % tracks.size()]
			var offset := rng.randi_range(0, pool.size()-1)
			for j in pool.size():
				var point: Vector3 = pool[(offset+j) % pool.size()]
				var depth := -point.y - .35
				if bottom:
					if depth < lower + .1 or depth > upper - .1:
						continue
				else:
					var gap := maxf(3.6, size * .84)
					var low := maxf(lower + 1, 2.7)
					if lower >= 15 and not deep:
						low += 4.0
					var high := minf(upper - .8, depth - gap)
					if upper < 2:
						low = .55
						high = .83
					if low > high or depth < 5.0:
						continue
					if large and depth < maxf(10, size * 1.72):
						continue
					if lower >= 7 and not deep and not _room_for_school(point, lower):
						continue
					depth = rng.randf_range(low, high)
					if profile in NEAR_BED:
						depth = high
				var cell := Vector2i(int(point.x), int(point.z))
				var separation := 900.0
				for other in sites:
					separation = minf(separation, Vector2(point.x-other.x, point.z-other.z).length())
				if separation < 60.5:
					continue
				var quality := minf(separation, 145.0) - float(_used.get(cell, 0))*42 - track_index*5
				if quality > score:
					score = quality
					best = Vector3(point.x, -depth, point.z)
				if score >= 144.0:
					break
			if score >= 144.0:
				break
		if not best.is_finite():
			push_error("No suitable site %d for %s in %s" % [i, entry.id, entry.habitat])
			break
		var key := Vector2i(int(best.x), int(best.z))
		_used[key] = int(_used.get(key, 0)) + 1
		sites.append(best)
	return sites


func _room_for_school(p: Vector3, shallow: float) -> bool:
	# Reject ledges where the outer members would need to swim shallower than the species band.
	if not _rim_heights.has(p):
		var highest := -INF
		for i in 12:
			var d := Vector2.from_angle(i*TAU/12.) * 7.3
			highest = maxf(highest,_terrain.ground_height_at(p.x+d.x,p.z+d.y))
		_rim_heights[p] = highest
	if _rim_heights[p] > -shallow-1.8:
		return false
	return true
