class_name LargeCreature
extends Node3D
## A single skinned "hero" animal (whale / dolphin / shark / manta / turtle / seal).
##
## Uses the glTF armature + `swim` action that the Blender generator exported, and
## orbits a home range so the animal keeps passing through the playable area.

const Assets := preload("res://scripts/creatures/creature_assets.gd")

const LOD_NEAR := 50.0
const LOD_MID := 150.0

var species_id := ""
var swim_speed := 1.5
var orbit_center := Vector3.ZERO
var orbit_radius := 34.0
var orbit_speed := 0.06
var orbit_phase := 0.0
var orbit_vertical := 6.0
var size_m := 3.0
var activity := "diurnal"

## Behaviour (M5)
var state: int = CreatureBehavior.State.CRUISE
var state_timer := 0.0
var threat_level := 0.0
var hunger := 0.4
var is_predator := false

var _velocity := Vector3.ZERO
var _wander_phase := 0.0
var _steer_target := Vector3.ZERO

## Behaviour parameters read from the species JSON (`behavior` block).
var _alert_distance := 26.0
var _flee_speed_mult := 1.8
var _school_radius := 8.0
var _social_style := "solitary"
## Where the current threat came from. FLEE used to steer away from the never-set
## `_steer_target`, i.e. toward world origin (C-15).
var _threat_position := Vector3.ZERO
var _has_threat := false
var _terrain: TerrainBuilder
var _belly := 0.4
var _dorsal := 0.4
var _bed := -70.0
var _ahead := -70.0
var _sample_timer := 0.0
var _resting_reef_shark := false
var patrol_origin := Vector3.ZERO
var distant_time := 0.0
var atlas := false
var _air_breather := false
var _next_breath := 0.0
var _surface_hold := 0.0
var _surfacing := false
var _breath_y := -0.2
var _returning := false
var companions: Array[Node3D] = []

var _visual: Node3D = null
var _animation_player: AnimationPlayer = null
var _elapsed := 0.0
var _base_animation_speed := 1.0


func setup(p_species_id: String, entry: Dictionary, scene: PackedScene,
		center: Vector3, rng: RandomNumberGenerator, terrain: TerrainBuilder) -> void:
	_terrain = terrain
	patrol_origin = center
	species_id = p_species_id
	size_m = maxf(0.3, CreatureDatabase.species_size_m(species_id))
	activity = String(entry.get("activity", "diurnal"))
	var diet := String(entry.get("diet", "carnivore"))
	is_predator = diet == "carnivore" and species_id not in ["leatherback_turtle", "hawksbill_turtle"]
	var behavior: Dictionary = entry.get("behavior", {})
	swim_speed = 1.6 * CreatureBehavior.cruise_speed(float(behavior.get("max_speed", 1.5)))
	# These three JSON fields used to have zero consumers in the whole project.
	_alert_distance = clampf(float(behavior.get("alert_distance", 26.0)), 5.0, 120.0)
	_flee_speed_mult = clampf(float(behavior.get("flee_speed_mult", 1.8)), 1.0, 1.6)
	_school_radius = clampf(float(behavior.get("school_radius", 8.0)), 1.0, 60.0)
	_social_style = String(entry.get("social", "solitary"))
	orbit_center = center + Vector3(
		rng.randf_range(-40.0, 40.0),
		rng.randf_range(-3.0, 3.0),
		rng.randf_range(-40.0, 40.0))
	if species_id in ["dugong", "green_sea_turtle", "leopard_shark"]:
		orbit_center = center + (orbit_center - center) * 0.5
	orbit_radius = clampf(size_m * 5.0, 14.0, 90.0)
	orbit_vertical = clampf(size_m * 0.55, 1.0, 7.0)
	atlas = entry.has("atlas_profile")
	if atlas:
		orbit_center = center
		orbit_radius = clampf(size_m * 3.0, 6.0, 31.0)
	orbit_speed = clampf(swim_speed / maxf(orbit_radius, 1.0), 0.01, 0.35)
	orbit_phase = rng.randf_range(0.0, TAU)

	_visual = scene.instantiate() as Node3D
	if _visual == null:
		# A creature with no visible mesh must not stay in the world as an invisible
		# but scannable target (R-15).
		push_warning("[LargeCreature] %s: could not instantiate visual, removing." % species_id)
		set_physics_process(false)
		if is_inside_tree() and get_parent() != null:
			get_parent().remove_child(self)
		queue_free()
		return
	add_child(_visual)

	var mesh := Assets.first_mesh(_visual)
	if mesh != null:
		var aabb := mesh.get_aabb()
		var length := maxf(aabb.size.z, aabb.size.x)
		if length > 0.001:
			_visual.scale = Vector3.ONE * clampf(size_m / length, 0.03, 60.0)

			_belly = maxf(0.12, -aabb.position.y * _visual.scale.y)
			_dorsal = maxf(0.12, aabb.end.y * _visual.scale.y)
	_air_breather = entry.group in ["mammalia", "reptilia"]
	if _air_breather and mesh != null:
		# Use the top of the head, not a dorsal fin, to place the airway.
		# Sample the forward portion once at setup. The water plane is y = 0.
		var box := mesh.get_aabb()
		var head_height := 0.0
		for point: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if point.z < box.position.z + box.size.z * .24:
				head_height = maxf(head_height, point.y * _visual.scale.y)
		_breath_y = -maxf(.045, head_height - .045)
		_next_breath = 8.0 + fposmod(orbit_phase * 23.0, 73.0)
	_apply_species_material(entry)

	_animation_player = _find_animation_player(_visual)
	if _animation_player != null:
		var names := _animation_player.get_animation_list()
		if names.size() > 0:
			var chosen := String(names[0])
			for name: String in names:
				if name.contains("swim"):
					chosen = name
					break
			var loop := _animation_player.get_animation(chosen)
			loop.loop_mode = Animation.LOOP_LINEAR
			_animation_player.play(chosen)
			_animation_player.seek(loop.length * orbit_phase / TAU, true)
			_base_animation_speed = clampf(0.55 + swim_speed * 0.28, 0.5, 2.4)
			if _air_breather or species_id in ["whale_shark", "manta_ray"]:
				_base_animation_speed *= clampf(.87 - .022 * size_m, .25, .79)
			_animation_player.speed_scale = _base_animation_speed

	# Fit the path as well as the spawn point to the actual water column.
	var floor_y := _ground(orbit_center)
	orbit_center.y = clampf(floor_y * 0.43, -31.0, -2.6)
	if species_id in ["green_sea_turtle", "hawksbill_turtle", "dugong", "whitetip_reef_shark"]:
		orbit_center.y = floor_y * 0.68
	if species_id == "leopard_shark":
		orbit_center.y = minf(-1.6, floor_y + 1.65)
	if atlas:
		orbit_center.y = maxf(center.y, -minf(float(entry.depth_range_m[1]) - orbit_vertical, 28.0))
	var start := center if atlas else _orbit_position(0.0)
	if atlas:
		start.y = orbit_center.y
	_sample_water(start, Vector3.FORWARD)
	start.y = clampf(start.y, minf(_bottom_limit(), _surface_limit()), _surface_limit())
	global_position = start


func _apply_species_material(entry: Dictionary) -> void:
	for node in _visual.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh != null:
			part.material_override = Assets.standalone_material(entry, part.mesh)
			part.visibility_range_end = 210.0
			part.visibility_range_end_margin = 12.0


func pause_distant_animation() -> void:
	if _animation_player != null and _animation_player.active:
		_animation_player.active = false


func advance(delta: float, pace := 1.0) -> void:
	_elapsed += delta
	state_timer += delta
	_wander_phase += delta * 0.7
	_update_state(delta)
	_update_motion(delta)
	_update_lod(pace)


## Threat sources are pushed in by the manager each frame: the player and any
## nearby predator-class animals.
func add_threat(position: Vector3, weight: float, radius: float) -> void:
	var distance := global_position.distance_to(position)
	# The species' own `alert_distance` decides how far away it reacts (the manager
	# can only offer a coarse radius).
	var effective_radius := minf(radius, _alert_distance)
	if distance > effective_radius:
		return
	var value := CreatureBehavior.stimulus(distance, effective_radius) * weight
	if value >= threat_level or not _has_threat:
		_threat_position = position
		_has_threat = true
	threat_level = maxf(threat_level, value)


func _update_state(delta: float) -> void:
	hunger = clampf(hunger + delta * 0.006, 0.0, 1.0)
	var social_urge := _social_style in ["school", "large_herd", "pair_or_small_group"]
	var night := WeatherTimeSystem.current_is_night
	_resting_reef_shark = species_id == "whitetip_reef_shark" and not night and threat_level < 0.55
	var next_state := CreatureBehavior.choose_state(threat_level, hunger,
		night and activity == "diurnal", state, state_timer, social_urge)
	if _resting_reef_shark:
		next_state = CreatureBehavior.State.REST
	if next_state != state:
		state = next_state
		state_timer = 0.0
		if state == CreatureBehavior.State.FEED:
			hunger = 0.0
	threat_level = maxf(0.0, threat_level - delta * 0.6)
	if threat_level <= 0.01:
		_has_threat = false


func _ground(p: Vector3) -> float:
	return _terrain.ground_height_at(p.x, p.z) if _terrain != null else -70.0


func _sample_water(at: Vector3, heading: Vector3) -> void:
	# The nose and tail span different cells on reef slopes. Cache the envelope
	# for several frames rather than multiplying the ray budget every tick.
	var axis := heading.slide(Vector3.UP).normalized()
	var reach := axis * size_m * 0.5
	_bed = maxf(_ground(at), maxf(_ground(at - reach), _ground(at + reach)))
	_ahead = _ground(at + reach + axis * (3.0 + swim_speed * 2.0))


func _surface_limit() -> float:
	return -maxf(1.3, _dorsal + size_m * 0.12 + 0.45)


func _bottom_limit() -> float:
	var gap := clampf(size_m * 0.55, 1.1, 5.0)
	if species_id == "hammerhead_shark":
		gap = 3.0 if state != CreatureBehavior.State.FEED else 1.45
	elif species_id == "leopard_shark":
		gap = .57
	elif _resting_reef_shark:
		gap = 0.08
	return _bed + _belly + gap


# Times here compress long dives into observable cycles, not real breath limits.
func _breath_ceiling(delta: float) -> float:
	var ceiling := _surface_limit()
	if not _air_breather:
		return ceiling
	if _elapsed >= _next_breath and not _surfacing:
		_surfacing = true
		_surface_hold = 0.0
	if _surfacing and global_position.y >= _breath_y - .06:
		_surface_hold += delta
		if _surface_hold >= 2.0:
			_surfacing = false
			_returning = true
			_next_breath = _elapsed + 56.0 + fposmod(orbit_phase * 17.0, 49.0)
	if _returning and global_position.y <= ceiling:
		_returning = false
	return _breath_y if _surfacing or _returning else ceiling


func _update_motion(delta: float) -> void:
	var desired := Vector3.ZERO
	var speed := swim_speed
	match state:
		CreatureBehavior.State.FLEE:
			# Swim directly away from where the threat actually is. Without a
			# recorded threat position fall back to moving away from the home range
			# centre, never toward the world origin.
			var away_from := _threat_position if _has_threat else orbit_center
			desired = global_position - away_from
			if desired.length_squared() < 0.001:
				desired = Vector3.FORWARD
			speed *= _flee_speed_mult
		CreatureBehavior.State.FEED:
			_steer_target = orbit_center + Vector3(
				cos(_wander_phase * 2.1) * orbit_radius * 0.45,
				sin(_wander_phase * 1.3) * orbit_vertical,
				sin(_wander_phase * 2.1) * orbit_radius * 0.45)
			desired = _steer_target - global_position
			speed *= 0.55
		CreatureBehavior.State.SOCIAL:
			var companion := _nearest_companion()
			if companion != null:
				desired = companion.global_position - global_position
				if desired.length() < _school_radius:
					# Stay loosely beside a conspecific instead of bumping into it.
					desired = desired.normalized().rotated(Vector3.UP, PI * 0.5) \
						* maxf(desired.length(), 0.5)
			else:
				_steer_target = _orbit_position(_elapsed)
				desired = _steer_target - global_position
			speed *= 0.8
		CreatureBehavior.State.REST:
			desired = (orbit_center - global_position) * 0.01
			speed *= 0.12
			if _resting_reef_shark:
				desired = Vector3.UP * (_bottom_limit() - global_position.y)
				speed = minf(0.45, absf(desired.y))
		_:
			var orbit_target := _orbit_position(_elapsed)
			desired = orbit_target - global_position
			if desired.length() < 2.0:
				_steer_target = orbit_center + Vector3(
					cos(_wander_phase) * orbit_radius,
					sin(_wander_phase * 0.6) * orbit_vertical * 0.5,
					sin(_wander_phase) * orbit_radius)
				desired = _steer_target - global_position
	var heading := _velocity if _velocity.length_squared() > 0.01 else desired
	_sample_timer -= delta
	if _sample_timer <= 0.0:
		_sample_water(global_position, heading if heading.slide(Vector3.UP).length_squared() > 0.01 else -global_basis.z)
		_sample_timer = 0.20
	var bottom := _bottom_limit()
	var surface := _breath_ceiling(delta)
	if _surfacing:
		speed = maxf(speed, swim_speed * .88)
		desired = desired.slide(Vector3.UP)
		if desired.length_squared() < .001:
			desired = -global_basis.z.slide(Vector3.UP)
		desired = desired.normalized()
		desired.y = clampf((surface - global_position.y) * .85, 0.0, .63)
	elif not _resting_reef_shark:
		var predicted := bottom + maxf(0.0, _ahead - _bed)
		if predicted > surface:
			desired = orbit_center - global_position
			predicted = bottom
		if species_id == "leopard_shark" and state != CreatureBehavior.State.FLEE:
			# Track the local sand surface even when the patrol crosses a slope.
			desired.y = predicted + .62 + .37*sin(_wander_phase) - global_position.y
		var target_y := clampf(global_position.y + desired.y, minf(predicted + 0.8, surface), surface)
		var horizontal := maxf(desired.slide(Vector3.UP).length(), 0.1)
		desired.y = clampf((target_y - global_position.y) * 0.48, -0.28, 0.32) * horizontal
	_velocity = CreatureBehavior.steer_towards(_velocity, desired, speed, 2.2, delta)
	var next := global_position + _velocity * delta
	next.y = clampf(next.y, minf(bottom, surface), surface)
	if next.y <= bottom or next.y >= surface:
		_velocity.y = 0.0
	global_position = next
	if _velocity.slide(Vector3.UP).length_squared() > 0.0004:
		look_at(global_position + _velocity.normalized(), Vector3.UP)


func _nearest_companion() -> Node3D:
	var best: Node3D = null
	var best_distance := maxf(_school_radius * 4.0, 12.0)
	for sibling in companions:
		if sibling == self or not is_instance_valid(sibling):
			continue
		var distance := global_position.distance_to(sibling.global_position)
		if distance < best_distance:
			best_distance = distance
			best = sibling
	return best


func _update_lod(pace: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _animation_player == null:
		return
	var distance := camera.global_position.distance_to(global_position)
	_animation_player.active = distance <= LOD_MID
	if _animation_player.active:
		_animation_player.speed_scale = _base_animation_speed * pace * (0.5 if distance > LOD_NEAR else 1.0)


func _orbit_position(time: float) -> Vector3:
	var angle := orbit_phase + time * orbit_speed
	return orbit_center + Vector3(
		cos(angle) * orbit_radius,
		sin(angle * 0.63 + orbit_phase) * orbit_vertical,
		sin(angle) * orbit_radius)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
