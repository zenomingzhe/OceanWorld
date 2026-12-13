extends RefCounted
## Count one school or one large animal per position, independent of LOD.
var _species := {}
var _sectors := {}
var _outer := 0
var _cells := {}
var _outside := 0
var _depth_errors := {}
var _zones := {}
var _wrong_medium := {}
var _habitat_matches := {}
var _unmatched := {}
var _swimmers_below := {}
var _bad_depth := 0
var _large_buried := 0
const Ecology := preload("res://scripts/world/ocean_ecology.gd")


func _matches(zone: String, habitats: Array, pos: Vector3) -> bool:
	if zone in habitats:
		return true
	# The HUD displays depth first. A deep shelf may still have sandy substrate.
	if zone == "deep_sea" and pos.z < -215 and absf(pos.x) <= 215 and "sandy_flat" in habitats:
		return true
	if zone == "lighthouse_island" and ("coastal_land" in habitats or "intertidal" in habitats):
		return true
	if zone == "caldera_isle":
		return "rocky_reef" in habitats
	if zone == "tidal_isle":
		return "seagrass_meadow" in habitats
	if zone in ["crescent_reef", "lighthouse_island", "sunring_atoll"]:
		var flat := pos * Vector3(1, 0, 1)
		if "seagrass_meadow" in habitats and minf(flat.distance_to(Ecology.GRASS_W), flat.distance_to(Ecology.GRASS_E)) < 64:
			return true
		if "sponge_garden" in habitats and minf(flat.distance_to(Ecology.SPONGES_N), flat.distance_to(Ecology.SPONGES_SW)) < 20:
			return true
		return "coral_reef" in habitats or "shallow_lagoon" in habitats
	if zone == "coral_reef":
		return "shallow_lagoon" in habitats
	if zone == "kelp_forest":
		return "rocky_reef" in habitats
	return false


func _record(id: String, pos: Vector3, terrain: TerrainBuilder, kind: String) -> void:
	var flat := Vector2(pos.x, pos.z)
	var zone := terrain.get_habitat_at(pos)
	_species[id] = true
	_cells[Vector2i((flat / 200.0).floor())] = true
	_zones[zone] = _zones.get(zone, 0) + 1
	if flat.length() > 500.0:
		_sectors[floori(flat.angle() / (TAU / 8.0))] = true
		_outer += 1
	if flat.length() > PlayerController.WORLD_HARD_LIMIT:
		_outside += 1
	var entry := CreatureDatabase.get_species(id)
	if _matches(zone, entry.habitat, pos):
		_habitat_matches[id] = true
	else:
		_unmatched[id] = zone
	var ground := terrain.ground_height_at(pos.x, pos.z)
	if kind == "large" and pos.y <= ground:
		_large_buried += 1
	if id == "antarctic_krill" and zone != "polar" or id == "dugong" and zone not in ["seagrass_meadow", "lighthouse_island"]:
		_wrong_medium[id] = zone
	var depths: Array = entry.depth_range_m
	var depth := maxf(0, -pos.y)
	if float(depths[0]) < 70 and (depth > float(depths[1]) + 0.5 or depth < float(depths[0]) - 0.5):
		_depth_errors[id] = _depth_errors.get(id, 0) + 1
	if float(depths[0]) >= 70 and pos.y > -47:
		_bad_depth += 1
	if OS.get_environment("OW_ECOLOGY_AUDIT") == "1":
		print("ECO,%s,%s,%s,%.2f,%.2f,%.2f,%.2f" % [id, kind, zone,
			pos.x, pos.y, pos.z, ground])


func _shoreline(terrain: TerrainBuilder) -> bool:
	const Banks := preload("res://scripts/world/outer_reefs.gd")
	var peak := 0.0
	var grade := 0.0
	var edge_error := 0.0
	var area := 0
	for x in range(-110, 111, 2):
		for z in range(-100, 101, 2):
			var y := terrain.ground_height_at(Banks.ISLAND_CENTER.x + x, Banks.ISLAND_CENTER.z + z)
			if y > 0:
				area += 4
				peak = maxf(peak, y)
	for i in 64:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64)
		var previous := NAN
		for r in range(80, 251, 2):
			var point := Banks.ISLAND_CENTER + dir * r
			var y := terrain.ground_height_at(point.x, point.z)
			if is_finite(previous):
				if absf(y - previous) * 0.5 > 0.85:
					print("COAST_JUMP point=%s r=%d from=%.3f to=%.3f" % [point, r, previous, y])
				grade = maxf(grade, absf(y - previous) * 0.5)
			previous = y
		edge_error = maxf(edge_error, absf(previous - terrain.BASE_FLOOR_Y))
	var ok := grade < 0.85 and edge_error < 0.15 and area > 17500
	print("SELFTEST_COAST area_m2=%d peak=%.1f grade=%.3f seam=%.3f result=%s" % [
		area, peak, grade, edge_error, "PASS" if ok else "FAIL"])
	return ok


func _shark_track(shark: LargeCreature, terrain: TerrainBuilder) -> bool:
	# Test the clearance below both fins and the body along a complete patrol.
	var night := WeatherTimeSystem.current_is_night
	var minimum := INF
	var maximum := 0.0
	var travelled := 0.0
	var span := shark.size_m * 0.5
	var rest := 0
	for step in 1200:
		WeatherTimeSystem.current_is_night = step >= 600
		var start := shark.global_position
		shark.advance(0.2)
		var current := shark.global_position
		travelled += current.distance_to(start)
		if shark.state == CreatureBehavior.State.REST:
			rest += 1
		for offset in [-1.0, 0.0, 1.0]:
			var p := current + shark.global_basis.z * span * float(offset)
			var gap := p.y - shark._belly - terrain.ground_height_at(p.x, p.z)
			minimum = minf(minimum, gap)
			maximum = maxf(maximum, gap)
	WeatherTimeSystem.current_is_night = night
	var ok := minimum > 1.0 and travelled > 110.0 and rest == 0
	print("SELFTEST_HAMMERHEAD min_gap=%.2f max_gap=%.2f travel=%.1f rest=%d result=%s" % [
		minimum, maximum, travelled, rest, "PASS" if ok else "FAIL"])
	return ok


func run(life: MarineLifeManager, terrain: TerrainBuilder) -> bool:
	for group in life.groups:
		_record(group.species_id, group.spawn_anchor, terrain, "bottom" if group.benthic else "swim")
		if not group.benthic:
			for i in group.count:
				var swimmer := life.instance_position(group, i)
				var gap := swimmer.y - terrain.ground_height_at(swimmer.x, swimmer.z)
				if gap < -0.05:
					if not _swimmers_below.has(group.species_id):
						print("GROUND_INTRUSION ",group.species_id," center=",group.anchor," body=",swimmer,
							" bed=",group.ground_max_y," radius=",group.cluster_radius," span=",group.vertical_extent)
					_swimmers_below[group.species_id] = minf(gap, float(_swimmers_below.get(group.species_id, 0.0)))
		if Ecology.SHORE_HEIGHTS.has(group.species_id):
			for local: Vector3 in group.instance_origins:
				var p: Vector3 = group.node.global_position + local
				var bed := terrain.ground_height_at(p.x, p.z)
				if (absf(bed) > 0.6 if group.species_id == "mudskipper" else bed < 0.45):
					_wrong_medium[group.species_id] = bed
	var tracks := 0
	var shark_ok := true
	for animal in life.large_creatures:
		_record(animal.species_id, animal.global_position, terrain, "large")
		if animal.species_id == "hammerhead_shark":
			tracks += 1
			shark_ok = _shark_track(animal, terrain) and shark_ok
	var missing := Array(CreatureDatabase.species_ids).filter(func(id): return not _habitat_matches.has(id))
	var ok := _shoreline(terrain) and shark_ok and tracks >= 3 and _outside == 0 and _large_buried == 0 \
		and _species.size() == CreatureDatabase.species_ids.size() and _sectors.size() == 8 \
		and _cells.size() >= 55 and _wrong_medium.is_empty() and _bad_depth == 0 \
		and _depth_errors.is_empty() and missing.is_empty() and _unmatched.is_empty() and _swimmers_below.is_empty()
	print("SELFTEST_SPAWNS mismatched=%s below=%s" % [_unmatched, _swimmers_below])
	print("SELFTEST_HABITATS unmatched=%s medium=%s buried=%d shallow_deep=%d" % [
		missing, _wrong_medium, _large_buried, _bad_depth])
	print("SELFTEST_REGION zones=%s depth_flags=%s" % [_zones, _depth_errors])
	print("SELFTEST_ECOLOGY species=%d cells=%d outer=%d sectors=%d outside=%d result=%s" % [
		_species.size(), _cells.size(), _outer, _sectors.size(), _outside, "PASS" if ok else "FAIL"])
	return ok
