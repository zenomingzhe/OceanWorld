extends RefCounted
## G visits an active individual. The camera follows the real swimming model
## until the diver moves, looks around or leaves the dive site.
const DeepSea := preload("res://scripts/world/deep_sea.gd")
const DIVE_SITES := ["coral_reef", "seagrass_meadow", "rocky_reef", "sponge_garden",
	"kelp_forest", "sandy_flat", "deep_sea", "crescent_reef", "lighthouse_island",
	"caldera_isle", "tidal_isle", "sunring_atoll"]
const SITE_SPACING := 60.0

var _route: Array = []
var _cursor := 0
var _sites := {}
var _last := {}
var _focus := {}
var _local_seen := {}


# Register one representative per home range. Multiple pod members and overlapping
# colonies don't become separate destinations. Follow the live model on arrival.
func prepare(life: MarineLifeManager) -> void:
	cancel()
	_sites.clear()
	_last.clear()
	_cursor = 0
	_local_seen.clear()
	_route = DeepSea.ENCOUNTERS.keys()
	for id: String in CreatureDatabase.species_ids:
		if not DeepSea.ENCOUNTERS.has(id):
			_route.append(id)
	# Start the coastal walk on the sandy bank. The volcanic slope stays
	# accessible as an alternate observation point.
	var shrubs := life._terrain.flora.duplicate()
	shrubs.reverse()
	for plant: Dictionary in shrubs:
		var id: String = plant.id
		if not _sites.has(id):
			_route.append(id)
		_register(id, plant.position, {"node": life._terrain, "length": plant.length, "plant":plant.position})
	for group in life.groups:
		_register(group.species_id, group.spawn_anchor, {"group": group, "node": group.node,
			"length": group.mesh_length * group.instance_scales[0],
			"height": 2. * group.mesh_half_height * group.instance_scales[0]})
	for animal in life.large_creatures:
		_register(animal.species_id, animal.patrol_origin, {"node": animal, "length": animal.size_m})


func _register(id: String, home: Vector3, site: Dictionary) -> void:
	var anchor := Vector2(home.x, home.z)
	var points: Array = _sites.get_or_add(id, [])
	for other: Dictionary in points:
		if anchor.distance_to(other.anchor) < SITE_SPACING:
			return
	site.anchor = anchor
	site.id = id
	points.append(site)


func dive_position(id: String, terrain: TerrainBuilder) -> Vector3:
	if id == "deep_sea":
		return Vector3(0, 0, 215)
	var pos: Vector3 = terrain.habitat_zones[id].center
	pos += preload("res://scripts/world/outer_reefs.gd").LANDFALL.get(id, Vector3.ZERO)
	return pos


func anchors(id: String) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for point: Dictionary in _sites.get(id, []):
		result.append(point.anchor)
	return result


func nearby_species(center: Vector2, radius: float) -> Array:
	var nearby := {}
	for id: String in _sites:
		if not active(id):
			continue
		for site: Dictionary in _sites[id]:
			var distance := center.distance_to(site.anchor)
			if distance < radius and distance < nearby.get(id, INF):
				nearby[id] = distance
	var ids := nearby.keys()
	ids.sort_custom(func(a, b): return nearby[a] < nearby[b])
	return ids


func site_count(id: String) -> int:
	return _sites.get(id, []).size()


func current_number(id: String) -> int:
	return _last.get(id, -1) + 1


func focused_id() -> String:
	return _focus.get("id", "")


func active(id: String) -> bool:
	return site_count(id) > 0 and _sites[id][0].node.is_visible_in_tree()


func cancel() -> void:
	_focus = {}


## Reuse a reachable, unobstructed observation point. Leave the subject
## within the player's field of view but away from the centre and unlock aim.
func release_for_search(player: PlayerController) -> void:
	cancel()
	player.observing = false
	player.observation_fov = 24.0
	var shift := minf(24., player.base_fov * .32)
	var pitch := rad_to_deg(player.head.rotation.x)
	player.set_look(pitch * .74, rad_to_deg(player.rotation.y) + shift)


func search_position(id: String, life: MarineLifeManager) -> Vector3:
	var index := current_number(id) - 1
	if index < 0 or index >= site_count(id):
		return Vector3.INF
	var site: Dictionary = _sites[id][index]
	return _position(site, life) if site.node.is_visible_in_tree() else Vector3.INF


## Turn towards the same individual even if it has swum beyond scanning range.
## The player must explicitly request travel to change position.
func aim_from_here(id: String, player: PlayerController, life: MarineLifeManager) -> void:
	cancel()
	var offset := search_position(id, life) - player.camera.global_position
	if not offset.is_finite() or offset.is_zero_approx():
		return
	_face(player, offset)
	if offset.length() <= 55.:
		_focus = _sites[id][current_number(id) - 1]
		player.observing = _focus.length < 1.15
		track(player, life)


## Rank nearby undiscovered subjects by live three-dimensional distance.
## Crossing the shoreline or starting the global route is an explicit action.
func visit_nearby(player: PlayerController, life: MarineLifeManager,
		terrain: TerrainBuilder, index: RefCounted) -> String:
	var origin := player.global_position
	var ashore := origin.y > .5 and (player.on_gallery or terrain.ground_height_at(origin.x, origin.z) > 0.)
	var choices := []
	for id: String in _sites:
		if LearningSystem.is_discovered(id) or not active(id):
			continue
		var points: Array = _sites[id]
		for i in points.size():
			var site: Dictionary = points[i]
			if Vector2(origin.x,origin.z).distance_squared_to(site.anchor) > 165.*165.:
				continue
			var target := _position(site,life)
			var distance := origin.distance_to(target)
			if distance > 125. or (target.y > 0.) != ashore:
				continue
			var score := distance
			if _local_seen.has(id):
				score += 310.
			choices.append({"id":id,"i":i,"score":score})
	choices.sort_custom(func(a,b): return a.score < b.score)
	for item: Dictionary in choices:
		if visit_species(item.id,player,life,terrain,index,false,item.i):
			_local_seen[item.id] = true
			return item.id
	return ""


func visit(player: PlayerController, life: MarineLifeManager, terrain: TerrainBuilder,
		index: RefCounted) -> String:
	for allow_repeat in [false, true]:
		for step in _route.size():
			var i := (_cursor + step) % _route.size()
			var id: String = _route[i]
			if not allow_repeat and LearningSystem.is_discovered(id):
				continue
			if visit_species(id, player, life, terrain, index):
				_cursor = (i + 1) % _route.size()
				return id
	return ""


func visit_species(id: String, player: PlayerController, life: MarineLifeManager,
		terrain: TerrainBuilder, index: RefCounted, switch_site := false, chosen := -1) -> bool:
	if not active(id):
		return false
	var points: Array = _sites[id]
	if chosen >= points.size():
		return false
	for step in (1 if chosen >= 0 else points.size()):
		var i := chosen if chosen >= 0 else (current_number(id) + step) % points.size()
		if chosen < 0 and points.size() > 1 and i + 1 == current_number(id):
			continue
		var site: Dictionary = points[i]
		var target := _position(site, life)
		if switch_site and player.global_position.distance_to(target) < 40.0:
			continue
		var length: float = site.length
		var distance := clampf(length * (3.0 if length < 1.15 else 1.35), 1.65, 34.0)
		if site.has("plant"):
			var bank := _plant_view(target, length, terrain, index)
			if not bank.is_finite():
				continue
			_last[id] = i
			_focus = site
			player.move_to_dive_site(bank)
			player.observing = length < 1.1
			track(player,life)
			return true
		var tall: bool = float(site.get("height", 0.)) > length * .83
		var bearing := Vector3.BACK
		var lift := .16
		var shape: String = CreatureDatabase.get_species(id).get("atlas_profile", "")
		if shape in ["slug", "hare", "flat", "star", "urchin", "clam", "swimcrab"]:
			lift = .89
		if site.node is LargeCreature:
			# Start beside the shoulder to show the whole animal, including its tail.
			bearing = (site.node.global_basis.x - .38 * site.node.global_basis.z).slide(Vector3.UP).normalized()
		elif site.has("group") and site.group.instance_bases.size() > 0:
			var frame: Basis = site.node.global_basis * site.group.instance_bases[0]
			bearing = (frame.x - .22 * frame.z).slide(Vector3.UP).normalized()
		var vantage := Vector3.INF
		var best_cost := INF
		for attempt in 12:
			var side := bearing.rotated(Vector3.UP, attempt * 2.4)
			var point := target + side * distance
			var bottom := terrain.ground_height_at(point.x, point.z)
			var limit := -2.3 if target.y < -2.0 else -0.8
			point.y = maxf(bottom + 1.18, minf(limit, target.y + distance * (lift + (.46 if length < .60 and attempt >= 6 else 0.)) - .62))
			if target.y < -2.0 and point.y > -1.0:
				continue
			if not _clear_path(point + Vector3.UP * .62, target, terrain, index):
				continue
			var eye := point + Vector3.UP*.62
			var cost: float = index.canopy_cost(eye,target) if length < .60 else 0.
			if site.has("group") and _screened(site.group, life, eye, target):
				cost += 100.
			if cost < best_cost:
				best_cost = cost
				vantage = point
			if cost <= .001:
				break
		if vantage.is_finite():
			_last[id] = i
			_focus = site
			player.move_to_dive_site(vantage)
			player.observing = length < 1.15 or (tall and length < 3.)
			track(player, life)
			return true
	return false


func _screened(group: MarineLifeManager.RenderGroup, life: MarineLifeManager,
		eye: Vector3, target: Vector3) -> bool:
	var ray := target - eye
	var length_sq := ray.length_squared()
	if length_sq <= .0001:
		return true
	for i in range(1, group.count):
		var relative := life.instance_position(group, i) - eye
		var t := relative.dot(ray) / length_sq
		if t > 1. or t < -.2:
			continue
		var radius := group.mesh_length * group.instance_scales[i] * .45
		if relative.distance_squared_to(ray*maxf(t,0.)) < radius * radius:
			return true
	return false


## Prefer a clear gap through the canopy. A single ray against the ground
## cannot detect the fan leaves and aerial roots of instanced plants.
func _plant_view(target: Vector3, length: float, terrain: TerrainBuilder, index: RefCounted) -> Vector3:
	var space := terrain.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = .45
	body.height = 1.72
	probe.shape = body
	probe.collision_mask = 4
	var neighbors := terrain.plants_in_view(target).filter(func(other: Dictionary) -> bool:
		return other.position != target and other.position.distance_squared_to(target) < pow(6. + 2.4 * length, 2.))
	var best := Vector3.INF
	var least := INF
	for turn in 64:
		var factor: float = [1., .74, 1.5, 2.2][turn >> 4]
		var radius := maxf(1.24, length * 1.27) * factor
		var spot := target + Vector3.BACK.rotated(Vector3.UP, turn * 2.4) * radius
		var ground := terrain.ground_height_at(spot.x,spot.z)
		if ground < .38 or absf(ground - target.y) > length+1.6:
			continue
		spot.y = ground + .97
		var eye := spot + Vector3.UP * .62
		# Basalt columns are on a separate collision layer so they don't
		# distort the analytical water-depth map. Test body and view ray.
		probe.transform = Transform3D(Basis.IDENTITY, spot)
		if not space.intersect_shape(probe, 1).is_empty():
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, 4)).is_empty():
			continue
		if not _clear_path(eye,target,terrain,index):
			continue
		var rise := 0.
		for dir: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
			rise = maxf(rise,absf(terrain.ground_height_at(spot.x+dir.x*.56, spot.z+dir.z*.56)-ground))
		var cost := maxf(0., rise-.19)*7. + absf(1.-factor)*.76 + .055 * absf(ground + .49 * length - target.y)
		for plant: Dictionary in neighbors:
			var p: Vector3 = plant.position
			var h: float = plant.length
			var crown := Geometry3D.get_closest_point_to_segment(p, eye, target)
			var gap := crown.distance_to(p) / maxf(.41, .48*h)
			cost += maxf(0., 1.23-gap) * 3.
			if h > 2.:
				var a := Vector2(eye.x,eye.z)
				var b := Vector2(target.x,target.z)
				var trunk := Vector2(p.x,p.z)
				var point := Geometry2D.get_closest_point_to_segment(trunk,a,b)
				if eye.y < p.y + .2:
					cost += maxf(0., .44 - point.distance_to(trunk)) * 8.
			if cost >= least:
				break
		if cost < least:
			least = cost
			best = spot
			if least < .026:
				break
	return best


func _clear_path(eye: Vector3, target: Vector3, terrain: TerrainBuilder, index: RefCounted) -> bool:
	for i in range(1, 9):
		var point := eye.lerp(target, i / 9.0)
		if point.y < terrain.ground_height_at(point.x, point.z):
			return false
	index.nearby(eye, eye.direction_to(target), 0.06)
	return not index.blocked(eye, target)


func _position(site: Dictionary, life: MarineLifeManager) -> Vector3:
	if site.has("plant"):
		return site.plant
	if site.has("group"):
		return life.instance_position(site.group, 0)
	return site.node.global_position


func track(player: PlayerController, life: MarineLifeManager) -> void:
	if _focus.is_empty() or not player.observing:
		player.observation_fov = 24.0
	if _focus.is_empty() or InputBindings.ui_modal:
		return
	if Input.get_vector("move_left","move_right","move_forward","move_back").length() > 0.0 \
			or Input.is_action_pressed("ascend") or Input.is_action_pressed("descend"):
		cancel()
		return
	var subject: Node3D = _focus.node
	var offset := _position(_focus, life) - player.camera.global_position
	if not subject.is_visible_in_tree() or offset.length() > 55.0:
		cancel()
		return
	if player.observing:
		# Keep the physical scale and stand-off distance, use a macro lens for small species.
		var upright := float(_focus.get("height",0.)) > float(_focus.length)*.83
		var extent := .91 if upright else .73
		var angular_size := 2.0 * atan(extent * float(_focus.length) / maxf(.3, offset.length()))
		player.observation_fov = clampf(rad_to_deg(angular_size), 1.6, 61. if upright else 24.)
	_face(player, offset)


func _face(player: PlayerController, offset: Vector3) -> void:
	var direction := offset.normalized()
	player.set_look(rad_to_deg(asin(direction.y)), rad_to_deg(atan2(-direction.x, -direction.z)))
