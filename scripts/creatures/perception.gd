class_name Perception
extends Node
## Turns the camera view into a "what am I looking at" answer for the scan HUD.
##
## Retargets at 10 Hz (not every frame) and validates that nothing opaque sits
## between the camera and the candidate, so you cannot scan a fish through a rock.

const RETARGET_INTERVAL := 0.1
const SCAN_MAX_DISTANCE := 60.0
const SCAN_MIN_DOT := 0.998
const HabitatIndex := preload("res://scripts/world/habitat_index.gd")
var habitats := HabitatIndex.new()
var sightings: Array[Dictionary] = []

@export var max_distance := SCAN_MAX_DISTANCE
@export var min_dot := SCAN_MIN_DOT

var current_target: Dictionary = {}
var marine_life: Node = null

var _accumulator := 0.0
var _camera: Camera3D = null


func setup(camera: Camera3D, life: Node, records: Array = []) -> void:
	habitats.build(records)
	_camera = camera
	marine_life = life


func _process(delta: float) -> void:
	_accumulator += delta
	if _accumulator < RETARGET_INTERVAL:
		return
	_accumulator = 0.0
	_refresh()


func _refresh() -> void:
	if _camera == null or marine_life == null:
		return
	var origin := _camera.global_position
	var forward := -_camera.global_basis.z
	var cone := acos(min_dot) * clampf(_camera.fov / 70.0, 0.42, 1.0)
	var choices := habitats.nearby(origin, forward, cone)
	choices.append_array(marine_life.scan_candidates(origin, forward, max_distance, 0.89))
	var scanning := LearningSystem.current_scan_target()
	for item: Dictionary in choices:
		if not scanning.is_empty() and item.species_id == scanning:
			item.extent += cone
			item.score -= cone
		item.focused = item.angle <= cone + item.extent
		if not item.focused:
			item.score += 1.0
	choices.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.score < b.score)
	var found := {}
	var seen := {}
	var checked := 0
	sightings.clear()
	for item: Dictionary in choices:
		var key: String = item.get("note", item.species_id)
		if seen.has(key) or not _camera.is_position_in_frustum(item.position):
			continue
		if not item.focused and (item.distance > 32.0 or item.get("size_m", 1.0) / item.distance < 0.007):
			continue
		checked += 1
		if checked > 24:
			break
		if not _has_line_of_sight(item.position):
			continue
		if key != "rock" and habitats.blocked(origin, item.position):
			continue
		if found.is_empty() and item.focused:
			found = item
		seen[key] = true
		sightings.append(item)
		if sightings.size() >= 5:
			break
	current_target = found


## Raycast against the world layer only; creatures themselves have no collider so
## this catches terrain, rocks and wrecks.
func _has_line_of_sight(point: Vector3) -> bool:
	if _camera == null:
		return false
	var world := _camera.get_world_3d()
	if world == null:
		return true
	var space := world.direct_space_state
	var origin := _camera.global_position
	var direction := point - origin
	var distance := direction.length()
	if distance < 0.2:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin, point, 5)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return true
	# Allow the ray to hit something very close to the target (the creature may be
	# sitting on the seabed); anything clearly in front blocks the scan.
	var hit_position: Vector3 = hit["position"]
	return origin.distance_to(hit_position) > distance - 0.6


func has_target() -> bool:
	return not current_target.is_empty()


func target_species_id() -> String:
	return String(current_target.get("species_id", ""))
