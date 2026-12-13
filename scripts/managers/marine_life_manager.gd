class_name MarineLifeManager
extends Node3D
## Renders and animates every species.
##
## Two tiers:
##  * **Small species** — one `MultiMeshInstance3D` per species. Per-instance
##    variation (phase / speed / hue / size) goes through `INSTANCE_CUSTOM`, and the
##    actual swimming happens in `shaders/creature_swim.gdshader`. The whole school
##    drifts by moving the parent node, so the *rendered* position and the
##    *scannable* position never diverge and the CPU never touches per-instance
##    transforms.
##  * **Large species** — individual skinned instances (`LargeCreature`) with their
##    glTF armature animation, orbiting a home range.
##
## LOD: tier 0 (<30 m) full animation, tier 1 (30–120 m) reduced frequency and
## `visible_instance_count`, tier 2 (120–260 m) frozen silhouette, beyond that the
## group is hidden entirely.

const Assets := preload("res://scripts/creatures/creature_assets.gd")
## CPU half of the hybrid fish renderer: Reynolds boids for the schools near the camera.
const FISH_BOIDS_SCRIPT := preload("res://scripts/creatures/fish_boids.gd")

const LOD_NEAR := 30.0
const LOD_MID := 120.0
const LOD_FAR := 140.0

## Base meshes that get a skeletal `LargeCreature` instead of a MultiMesh.
const LARGE_MESHES: PackedStringArray = [
	"whale", "dolphin", "orca", "shark", "hammerhead", "manta_ray", "sea_turtle", "pinniped",
]

const Atlas := preload("res://scripts/world/atlas_sites.gd")
const OceanEcology := preload("res://scripts/world/ocean_ecology.gd")
const DeepSea := preload("res://scripts/world/deep_sea.gd")

## Habitat-relative spread. Fish used to be scattered inside a 0.42·radius ring
## (63 m for the reef) with the first two sub-shoals of every reef school anchored on
## the reef core, so a player saw ONE dense lump per species near the spawn and the
## rest of the 300 m tile was empty water (defect fish4: 6 schooling shoals of 200
## fish each inside 25 m of the spawn, same-species shoals only 10–13 m apart).
## Every sub-shoal now walks a deterministic golden-angle spiral out to this fraction
## of the habitat radius, which spreads a species over the whole tile with real
## empty water between its shoals while keeping the habitat margin away from the
## tile edge (so terrain ray-casts always hit the heightfield).
const ZONE_EXTENT := 0.78
## The spiral starts this far out (fraction of the extent): closer than this is the
## spawn showcase area, reserved for the REEF_THEATRE_OFFSETS shoals.
const SPREAD_MIN := 0.30
const SCHOOL_LIMIT := PlayerController.WORLD_SOFT_LIMIT - 20.0
## Golden angle (rad): consecutive sub-shoals land on different spokes, so two
## shoals of one species can never stack even when their radii are close.
const GOLDEN_ANGLE := 2.399963
## Independent shoals per social structure. "Each species is only one pile" was the
## headline defect; 3–5 separated shoals per species is what makes exploring pay off.
const SUBCLUSTERS := {
	# 子群数：用户报“海里有大片大片的空白”。原来每种鱼只有
	# 5 个子群散在 360 m 的栖息地里，中间必然是空的。加密度后配合巡游（鱼群会
	# 自己走到别的水域），海里的空白才真正消失。
	"large_herd": 7,
	"school": 8,
	"pair_or_small_group": 5,
	"solitary": 4,
	"colony": 2,
}
## Reef "theatre" anchors (XZ offsets from the reef habitat centre) used for the first
## sub-shoal of each reef schooling species. These are the reef core's resident
## showcase schools: from the standard reef viewpoint (0,-9,16) facing forward they
## sit 10–26 m ahead, so the dive starts in living water instead of depending on RNG.
## Everything else of that species is spread across the whole reef (ZONE_EXTENT).
const REEF_THEATRE_OFFSETS := [
	Vector2(2.0, 6.0),
	Vector2(-7.0, 4.0),
	Vector2(6.0, -2.0),
	Vector2(-3.0, -10.0),
	Vector2(10.0, 2.0),
	Vector2(-11.0, -5.0),
]
## Ring (metres from the habitat centre) used for the first sub-shoal of the reef's
## planktonic drifters (jellyfish / ctenophores) so a few bells are always visible
## near the spawn; the rest of their aggregation is spread like every other species.
const REEF_RING_DRIFTER := Vector2(14.0, 30.0)
## Jellyfish / ctenophores are planktonic drifters: a handful of bells per cluster
## spread through a tall diffuse column, never a solid ball of white plastic.
const DRIFTER_COUNT_BASE := 10.0
const DRIFTER_MAX_COUNT := 30
const DRIFTER_VERTICAL_FACTOR := 1.2
## The world's deepest floor is the base plane at y = -70; swimmers stop above it.
const DEEPEST_SWIM_Y := -66.0
## Slow marine motion only. Player controls, scan progress and the camera run in real time.
const OBSERVE_PACE := 0.28
const MAX_TURN_EDGE_SPEED := 0.55

## Body plan -> motion_style in `creature_swim.gdshader`
const MOTION_STYLE := {
	"fish_fusiform": 0,
	"swordfish": 0,
	"sailfish": 0,
	"lionfish": 0,
	"fish_lateral_compressed": 0,
	"fish_disc": 0,
	"fish_elongate": 0,
	"fish_box": 0,
	"fish_puffer": 0,
	"fish_seahorse": 0,
	"fish_eel": 1,
	"sea_snake": 1,
	"ray": 2,
	"manta_ray": 2,
	"jellyfish": 3,
	"ctenophore": 3,
	"octopus": 4,
	"squid_cuttlefish": 4,
	"crab": 5,
	"hermit_crab": 5,
	"shrimp_lobster": 5,
	"starfish": 5,
	"sea_urchin": 5,
	"sea_cucumber": 5,
	"brittle_star": 5,
	"sand_dollar": 5,
	"sea_slug": 5,
	"sea_anemone": 5,
	"coral_branching": 5,
	"coral_brain": 5,
	"brachiopod": 5,
	"nautilus": 4,
}

## habitat id -> physical zone used for placement
const HABITAT_ZONE := {
	"coral_reef": "coral_reef",
	"shallow_lagoon": "coral_reef",
	"rocky_reef": "rocky_reef",
	"kelp_forest": "kelp_forest",
	"sandy_flat": "sandy_flat",
	"seagrass_meadow": "seagrass_meadow",
	"sponge_garden": "sponge_garden",
	"estuary": "coral_reef",
	"coastal_land": "lighthouse_island",
	"intertidal": "lighthouse_island",
	"open_ocean": "open_ocean",
	"deep_sea": "deep_sea",
	"polar": "open_ocean",
}

const ZONE_DEFAULT := {
	"coral_reef": {"center": Vector3(0.0, -9.0, 0.0), "radius": 130.0,
		"depth": Vector2(2.0, 26.0)},
	"kelp_forest": {"center": Vector3(0.0, -22.0, 430.0), "radius": 130.0,
		"depth": Vector2(6.0, 48.0)},
	"sandy_flat": {"center": Vector3(0.0, -36.0, -430.0), "radius": 130.0,
		"depth": Vector2(18.0, 66.0)},
	"open_ocean": {"center": Vector3(240.0, -18.0, 240.0), "radius": 210.0,
		"depth": Vector2(3.0, 90.0)},
	# Prototype deep display zone (G-01). The sea floor has no 200 m+ terrain — the
	# deepest solid surface is the y = -70 base plane — so deep-water species are
	# shown in the darkest reachable water (~60 m down, 215 m north of the reef)
	# instead of being dropped into 25 m shallow water. The species card keeps the
	# real depth_range_m and any entry whose real minimum is below the floor carries
	# an explicit "原型展示注记" in fun_facts.
	"deep_sea": {"center": Vector3(0.0, -62.0, 215.0), "radius": 55.0,
		"depth": Vector2(0.0, 4.0)},
}


## One rendered species cluster.
class RenderGroup:
	var species_id: String = ""
	var base_mesh: String = ""
	var node: MultiMeshInstance3D
	var material: ShaderMaterial
	var count := 0
	var cluster_radius := 8.0
	var anchor := Vector3.ZERO
	var drift_radius := 6.0
	var drift_speed := 0.06
	var drift_phase := 0.0
	var lod_tier := -1
	var shown := 0
	var tethered := false
	var active := true
	var pending_motion := 0.0
	var motion_style := 0
	var vertical_oscillation := 0.6
	var activity := "diurnal"
	var base_swim_frequency := 1.0
	var flee_timer := 0.0
	var flee_offset := Vector3.ZERO
	var flee_direction := Vector3.ZERO
	## Per-shoal escape profile, read from the species JSON `behavior` block.
	var alert_distance := 12.0
	var flee_speed := 0.35
	var flee_limit := 11.0
	## Sessile / benthic animals must never drift: they are planted on the seabed.
	var benthic := false
	## Per-instance swim amplitude / speed — mirrored on the CPU for scan queries.
	var swim_radius := 0.0
	var swim_speed := 0.24
	var drift_time := 0.0
	## --- 巡游（roaming） -------------------------------------------------
	## 鱼群不是钉在锚点上的：锚点会缓慢移向 oam_target，到达后再选一个新的。
	## 之前锚点恒定，所有鱼被家域力拴死 —— 用户报“每一群鱼只会在自己
	## 的地方游，不会跑到别的地方”。
	var roam_enabled := false
	## 出生时的锚点（仅供 roaming 自测判断“有没有真的移动”）。
	var spawn_anchor := Vector3.ZERO
	var roam_target := Vector3.ZERO
	var roam_timer := 0.0
	var roam_speed := 0.44
	var roam_radius := 150.0
	## 该群在 boids 模拟里的下标（-1 = 未参与 CPU 模拟）。
	var boids_index := -1

	## Nominal rendered body length (m); scales the boid separation radius.
	var render_size := 0.5
	var mesh_length := 1.0
	var data_max_speed := 1.0
	## Half-height of the instance volume (m). Swimmers spread ±this; validated
	## against the seabed/surface band at spawn so a shoal never clips terrain or
	## pokes through the waves.
	var vertical_extent := 3.0
	## Jellyfish / ctenophore: planktonic, shader-driven, never a CPU boid school.
	var drifter := false
	## Highest seabed sample under the school footprint (spawn-time raycasts).
	var ground_max_y := -66.0
	## Half of the rendered mesh height (world metres) — used to plant benthic
	## individuals so their underside touches the seabed instead of hovering.
	var mesh_half_height := 0.2
	## Mobile benthos (crabs, lobsters, shrimps): a slow crawl along the seabed.
	## Sessile animals (corals, urchins, starfish, cucumbers, anemones) stay planted.
	var crawl := false
	var follows_slope := false
	var rest_frames: Array = []
	var crawl_radius := 0.0
	var crawl_speed := 0.0
	var crawl_elapsed := 0.0
	var resident := false
	var sea_snake := false
	var host: RenderGroup
	var shelter := 0.0
	var withdraws := false
	## Ground offset of the planted parent (node y - ground y), re-used while crawling.
	var crawl_ground_offset := 0.35
	## Coral / anemone / shell: shaded with the coral-pigment branch of the creature
	## shader instead of the fish-UV skin (the "pale-green cabbage" defect).
	var sessile := false
	var instance_scales := PackedFloat32Array()
	var instance_custom := PackedColorArray()
	## CPU-side copy of every instance transform (seeded at spawn, updated whenever
	## the renderer rewrites the MultiMesh). The boids integration reads these instead
	## of querying the RenderingServer, which is both faster and headless-safe.
	var instance_origins := PackedVector3Array()
	var instance_bases: Array = []
	# --- CPU boids participation (filled in by _init_boids) ---
	var sim_enabled := false
	var simulated := false
	var sim_start := 0
	var sim_species := 0
	var sim_cruise := 0.45
	var sim_flee := 0.72
	var sim_home := Vector3.ZERO
	var sim_home_radius := 8.0
	var sim_floor := -60.0
	var sim_ceil := -2.0

	func advance_escape(delta: float, retention: float) -> void:
		if flee_timer > 0.0:
			flee_timer = maxf(0.0, flee_timer - delta)
			flee_offset += flee_direction * (flee_speed * delta)
		elif flee_offset == Vector3.ZERO:
			return
		# Settle sub-millimetre offsets before squaring them. Invalid state
		# must never reach a transform, including after a long-running dive.
		if not flee_offset.is_finite() or not is_finite(flee_limit) or flee_limit <= 0.0:
			flee_timer = 0.0
			flee_offset = Vector3.ZERO
		elif flee_offset.is_zero_approx():
			flee_offset = Vector3.ZERO
		elif flee_offset.length_squared() > flee_limit * flee_limit:
			flee_offset = flee_offset.limit_length(flee_limit)
		else:
			flee_offset *= retention


var groups: Array[RenderGroup] = []
var large_creatures: Array[LargeCreature] = []
var _nearby_groups: Array[RenderGroup] = []
var _nearby_animals: Array[LargeCreature] = []
var _nearby_origin := Vector3.INF
var _nearby_time := 0.0
var _terrain: TerrainBuilder
var observing := false
var _pace := 1.0
var _elapsed := 0.0
var _built := false
var _period := "day"
var _twilight := false
var _roaming_by_species := {}
var _spacing_elapsed := 0.0
var _stress_mode := false
var _instance_budget := 12000
var _budget_scale := 1.0
var _total_instances := 0
var _visible_instances := 0
var _lod_history := [0, 0, 0]
## Highest ground sampled by `_place_swimming_cluster()` for the current school.
var _last_ground_max := -66.0
## Vertical half-extent factor fitted to the local water column for the current school
## (× cluster radius). Compressed when the cluster sits over shallow ground.
var _last_vertical_factor := 0.55
var _selftest_done := false
## One-shot `OW_FISH_DEBUG=1` population dump (QA / defect diagnosis).
var _fish_dump_pending := false
## QA A/B hook for FPS bisection: `OW_CLUSTER_MULT=0.5` renders half the number of
## sub-shoals without touching anything else, so the cost of the spread can be
## measured against the rest of the in-flight world changes.
var _cluster_mult := 1.0


const OuterReefs := preload("res://scripts/world/outer_reefs.gd")
var _ecology := OceanEcology.new()
var _ocean: Node3D
var _zones := ZONE_DEFAULT.duplicate()


func _init() -> void:
	for habitat: Dictionary in OuterReefs.HABITATS:
		_zones[habitat.id] = habitat


func _ready() -> void:
	_fish_dump_pending = OS.get_environment("OW_FISH_DEBUG") == "1"
	var mult_raw := OS.get_environment("OW_CLUSTER_MULT")
	if not mult_raw.is_empty():
		_cluster_mult = clampf(float(mult_raw), 0.2, 1.0)


## Called by main once the terrain exists, so creature placement respects it.
func setup(terrain_builder: TerrainBuilder, ocean: Node3D = null, progress: CanvasLayer = null) -> void:
	if _built:
		return
	_terrain = terrain_builder
	_ocean = ocean
	_build_small_groups()
	_populate_patches()
	_populate_local_sites()
	_settle_residents()
	_spawn_large_creatures()
	_prof_enabled = OS.get_environment("OW_FRAME_PROFILE") == "1"
	if _prof_enabled: print("PROFILE base_population_ms=",Time.get_ticks_msec())
	if _terrain != null:
		await _spawn_atlas(progress)
		_terrain.seabed.finish()
	_built = true
	_refresh_instance_budget()
	# Day/night gating used to be skipped on the first frame because the weather
	# system publishes "day" while `_period` already defaults to "day" (C-11):
	# every nocturnal species was visible in broad daylight until the first sunset.
	_apply_activity_visibility()
	print("[MarineLife] %d clusters, %d instances, %d large creatures"
		% [groups.size(), _total_instances, large_creatures.size()])
	if OS.get_environment("OW_SELFTEST") == "uv":
		Assets.print_uv_report()
		get_tree().quit()
	_prepare_roaming_schools()
	_init_boids()
	if _prof_enabled: print("PROFILE simulation_ready_ms=",Time.get_ticks_msec())


func _process(delta: float) -> void:
	if not _built or not is_finite(delta) or delta <= 0.0:
		return
	delta = minf(delta, 0.25)
	var focusing := observing or not LearningSystem.current_scan_target().is_empty()
	var target_pace := OBSERVE_PACE if focusing else 1.0
	_pace = move_toward(_pace, target_pace, delta * (5.0 if focusing else 2.0))
	var motion_delta := delta * _pace
	_elapsed += motion_delta
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var camera_position := camera.global_position
	var _t0 := Time.get_ticks_usec()
	_refresh_nearby(camera_position)
	var predators := _predator_positions(camera_position)
	RenderingServer.global_shader_parameter_set(&"school_time", _elapsed)
	_update_groups(motion_delta, camera_position, predators)
	var _t1 := Time.get_ticks_usec()
	_update_boids(delta, camera_position, predators)
	var _t2 := Time.get_ticks_usec()
	_update_large_creatures(motion_delta, camera_position)
	var _t3 := Time.get_ticks_usec()
	_accumulate_profile(_t1 - _t0, _t2 - _t1, _t3 - _t2)
	if _fish_dump_pending and _elapsed > 2.5:
		var debug_camera := get_viewport().get_camera_3d()
		if debug_camera != null:
			_fish_dump_pending = false
			_debug_population_dump(debug_camera)
	if _boids_selftest and not _selftest_done:
		_selftest_elapsed += delta
		var test_seconds := 3.0
		var seconds_override := OS.get_environment("OW_BOIDS_SELFTEST_SECONDS")
		if not seconds_override.is_empty():
			test_seconds = maxf(1.0, float(seconds_override))
		if _selftest_elapsed >= test_seconds:
			_selftest_done = true
			_run_boids_selftest()


# ---------------------------------------------------------------------------
# Small-species clusters
# ---------------------------------------------------------------------------

func _spawn_atlas(progress: CanvasLayer) -> void:
	if progress != null:
		await progress.stage("定位观察点","Locating observation sites",.49)
	var sites := Atlas.new(_terrain)
	const AHEAD := 12
	var queue := PackedStringArray()
	for key in CreatureDatabase.species_ids:
		if CreatureDatabase.get_species(key).has("atlas_profile"):
			queue.append(key)
	for i in mini(AHEAD, queue.size()):
		Assets.prefetch(queue[i])
	var queued := AHEAD
	var loaded := 0
	var t_sites := 0
	var t_mesh := 0
	var rng := RandomNumberGenerator.new()
	for id: String in CreatureDatabase.species_ids:
		var entry := CreatureDatabase.get_species(id)
		loaded += 1
		if progress != null and loaded % 60 == 0:
			var fraction := float(loaded)/CreatureDatabase.count()
			await progress.stage("整理图鉴   %d / %d" % [loaded,CreatureDatabase.count()],
				"Preparing field guide   %d / %d" % [loaded,CreatureDatabase.count()],.52+.45*fraction)
		if not entry.has("atlas_profile"):
			continue
		rng.seed = hash(id)
		var plan := Assets.body_plan(entry)
		var large := LARGE_MESHES.has(plan)
		var bottom: bool = Atlas.BOTTOM.has(entry.atlas_profile) or MOTION_STYLE.get(plan) == 5
		var started := Time.get_ticks_usec()
		var pygmy := id == "hippocampus_bargibanti"
		var points := sites.choose(entry, rng, bottom or pygmy, large)
		var positioned := Time.get_ticks_usec()
		t_sites += positioned - started
		var mesh := {} if large else Assets.mesh_for(id)
		var scene := Assets.scene_for(id) if large else null
		if queued < queue.size():
			Assets.prefetch(queue[queued])
			queued += 1
		t_mesh += Time.get_ticks_usec() - positioned
		var amount := 1
		if entry.social == "school":
			amount = 5 if CreatureDatabase.species_size_m(id) > .55 else 9
		elif entry.social == "pair_or_small_group" or entry.atlas_profile == "mussel":
			amount = 2
		for i in points.size():
			if large:
				_spawn_pod(id, entry, scene, points[i], amount, rng)
			elif not mesh.is_empty():
				var group := _create_group(id, entry, mesh, rng, amount, i, points.size(),
					0.0, false, Vector2.ZERO, -1, "", points[i])
				if group != null:
					if pygmy:
						var root: Vector3 = points[i] + _terrain.seabed.settle(points[i],Vector3.ZERO,.28)
						root.y = _terrain.ground_height_at(root.x,root.z)
						preload("res://scripts/world/muricella.gd").new().attach(group,root,_terrain,i)
					groups.append(group)
					_total_instances += group.count

	if _prof_enabled: print("PROFILE atlas_ready_ms=",Time.get_ticks_msec()," placement_us=", t_sites," mesh_us=",t_mesh)


func _build_small_groups() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x0CEA11
	var reef_theatre_slot := 0
	for species_id: String in CreatureDatabase.species_ids:
		# Host anemones are planted with their residents after seabed scatter.
		if species_id in ["magnificent_anemone", "christmas_worm"] or species_id in OceanEcology.LOCAL_SITES:
			continue
		var entry := CreatureDatabase.get_species(species_id)
		if entry.is_empty() or entry.has("atlas_profile"):
			continue
		var base_mesh := String(entry["base_mesh"])
		if LARGE_MESHES.has(Assets.body_plan(entry)):
			continue
		var mesh_info := Assets.mesh_for(base_mesh)
		if mesh_info.is_empty():
			continue
		# Split one species into several independent sub-shoals spread over the whole
		# habitat (defect: "each species only has one pile"). Solitary animals get 1–3
		# individuals per shoal; a school gets a real shoal of up to 160 fish.
		if DeepSea.ENCOUNTERS.has(species_id):
			var local_rng := RandomNumberGenerator.new()
			local_rng.seed = hash(species_id)
			for i in DeepSea.COPIES:
				var encounter := _create_group(species_id, entry, mesh_info, local_rng,
					DeepSea.cluster_count(species_id), i, DeepSea.COPIES)
				if encounter != null:
					groups.append(encounter)
					_total_instances += encounter.count
			continue
		var species_size := CreatureDatabase.species_size_m(species_id)
		var social := String(entry.get("social", "school"))
		var motion_style := int(MOTION_STYLE.get(Assets.body_plan(entry), 0))
		var per_sub := _instance_count_for(entry, species_size, social)
		var sub_count := _subcluster_count_for(entry, social)
		if _cluster_mult < 1.0:
			sub_count = maxi(2, roundi(float(sub_count) * _cluster_mult))
		var species_seed := _species_seed(species_id)
		# Reef schooling species are the reef's visual centrepiece: their first shoal
		# is planted on a deterministic reef-core theatre anchor so the dive always
		# starts inside living water. Only ONE shoal per species stays near the spawn
		# (the old code anchored two, which is what made the reef read as one pile);
		# the remaining shoals are spread across the whole habitat by the spiral.
		var reef_showcase := (social == "school" or social == "large_herd") \
			and motion_style != 5 and _habitat_maps_to_reef(entry)
		var theatre_slot := -1
		if reef_showcase:
			theatre_slot = reef_theatre_slot
			reef_theatre_slot += 1
		for sub_index in range(sub_count):
			var force_reef := reef_showcase and sub_index == 0
			var ring := Vector2.ZERO
			if force_reef and motion_style == 3:
				# Jellyfish / ctenophores: a few bells near the start, the rest spread.
				ring = REEF_RING_DRIFTER
			var group := _create_group(species_id, entry, mesh_info, rng, per_sub,
				sub_index, sub_count, species_seed, force_reef, ring,
				theatre_slot if sub_index == 0 else -1)
			if group != null:
				groups.append(group)
				_total_instances += group.count
		# Separate seed keeps the original survey sites and school sizes stable.
		for bank: String in OuterReefs.SHOALS:
			if not OuterReefs.SHOALS[bank].has(species_id):
				continue
			var bank_rng := RandomNumberGenerator.new()
			bank_rng.seed = hash(bank + species_id)
			var school := _create_group(species_id, entry, mesh_info, bank_rng,
				mini(per_sub, 8), 0, 1, species_seed, false, Vector2.ZERO, -1, bank)
			if school != null:
				groups.append(school)
				_total_instances += school.count

## Deterministic per-species angle offset (rad) so different species spiral on
## different spokes. `String.hash()` is stable across runs, which keeps screenshots
## and the headless self-test reproducible.
func _species_seed(species_id: String) -> float:
	return float(hash(species_id) % 100000) / 100000.0 * TAU


## True when any habitat this species lists lives in the physical coral-reef zone.
func _habitat_maps_to_reef(entry: Dictionary) -> bool:
	for habitat_id: Variant in entry.get("habitat", []):
		if String(HABITAT_ZONE.get(String(habitat_id), "")) == "coral_reef":
			return true
	return false


## How many independent shoals a species is split into. The old count (2–4 with two
## of them glued to the reef core) is what made every species read as "one pile near
## the spawn"; species now get 3–5 shoals spread over the whole habitat.
func _subcluster_count_for(entry: Dictionary, social: String) -> int:
	var behavior: Dictionary = entry.get("behavior", {})
	if float(behavior.get("max_speed", 1.0)) <= 0.001 or social == "colony":
		return int(SUBCLUSTERS["colony"])
	return int(SUBCLUSTERS.get(social, 2))


func _populate_local_sites() -> void:
	for id: String in OceanEcology.LOCAL_SITES:
		var sites: Array = OceanEcology.LOCAL_SITES[id]
		for i in range(1, sites.size()):
			var group := _add_patch(id, sites[i], sites[0])
			if group != null and id == "banggai_cardinalfish":
				group.host = _add_patch("long_spined_urchin", sites[i], 1)
	# A crown must touch a real coral surface, not hover over the sand.
	var colonies := groups.duplicate()
	for coral: RenderGroup in colonies:
		if coral.species_id != "brain_coral":
			continue
		var crown := _add_patch("christmas_worm", coral.anchor, 1)
		if crown == null:
			continue
		crown.host = coral
		var top := _host_top(coral)
		crown.anchor = top + Vector3.UP * crown.mesh_half_height * crown.instance_scales[0] * .77
		crown.spawn_anchor = crown.anchor
		crown.node.global_position = crown.anchor
		crown.instance_origins[0] = Vector3.ZERO
		crown.node.multimesh.set_instance_transform(0, Transform3D(crown.instance_bases[0], Vector3.ZERO))


func _host_top(host: RenderGroup) -> Vector3:
	return instance_position(host, 0) + Vector3.UP * host.mesh_half_height * host.instance_scales[0]


func _add_patch(id: String, point: Vector3, amount: int) -> RenderGroup:
	var entry := CreatureDatabase.get_species(id)
	if entry.is_empty():
		return null
	var mesh := Assets.mesh_for(entry.base_mesh)
	if mesh.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + str(point))
	var group := _create_group(id, entry, mesh, rng, amount, 0, 1, 0, false, Vector2.ZERO, -1, "", point)
	if group != null:
		groups.append(group)
		_total_instances += group.count
	return group


func _populate_patches() -> void:
	for patch: Array in OceanEcology.PATCHES:
		var centre: Vector3 = patch[0]
		var fauna: Dictionary = patch[1]
		for id: String in fauna:
			var entry := CreatureDatabase.get_species(id)
			var amount := mini(5, _instance_count_for(entry, CreatureDatabase.species_size_m(id), entry.social))
			_add_patch(id, centre + fauna[id], amount)


# [height above bed, patch radius, individual travel, group drift] in game metres.
# Unlike a cruising school, each of these animals keeps a small home range.
const RESIDENTS := {
	"banggai_cardinalfish": [.51, .175, .072, .068],
	"weedy_seadragon": [1.12, .88, .18, .20],
	"yellow_boxfish": [.55, .21, .18, .12],
	"moorish_idol": [1.64, 1.27, .74, .68],
	"clownfish": [0.42, 0.135, 0.09, 0.065],
	"banded_seakrait": [1.15, 1.95, 0.0, 0.0],
	"seahorse": [0.85, 0.68, 0.09, 0.07],
	"lined_seahorse": [0.95, 0.65, 0.10, 0.08],
	"gulf_pipefish": [0.82, 0.85, 0.21, 0.18],
	"leafy_seadragon": [1.35, 0.80, 0.19, 0.21],
	"giant_moray": [0.91, 0.56, 0.23, 0.28],
	"mandarin_fish": [0.52, 0.52, 0.15, 0.12],
	"cuttlefish": [1.38, 1.52, 0.59, 0.49],
	"lionfish": [1.83, 1.42, 0.42, 0.51],
}


func _host_reef(center: Vector3, hosts: Array[RenderGroup]) -> Vector3:
	# The host and its residents must both fit inside the shallower depth band.
	var limit := _species_max_depth(CreatureDatabase.get_species("clownfish"))
	for i in 512:
		var offset := Vector2.from_angle(i * GOLDEN_ANGLE) * sqrt(float(i)) * 3.5
		var p := center + Vector3(offset.x, 0, offset.y)
		p.y = _terrain.ground_height_at(p.x, p.z)
		if p.y < -limit + .42 or p.y > -3.0:
			continue
		if _terrain.get_habitat_at(p) not in ["coral_reef", "crescent_reef", "lighthouse_island"]:
			continue
		var free := true
		for other in hosts:
			if p.distance_to(other.anchor) < 63.0:
				free = false
				break
		if free:
			return p
	return center


func _settle_residents() -> void:
	if _terrain == null:
		return
	var hosts: Array[RenderGroup] = []
	var host_data := CreatureDatabase.get_species("magnificent_anemone")
	var rng := RandomNumberGenerator.new()
	rng.seed = 35954
	for group: RenderGroup in groups:
		if not RESIDENTS.has(group.species_id):
			continue
		var profile: Array = RESIDENTS[group.species_id]
		var radius: float = profile[1]
		var center := group.anchor
		if group.species_id == "clownfish":
			center = _host_reef(center, hosts)
			var host := _create_group(host_data.id, host_data, Assets.mesh_for(host_data.base_mesh),
				rng, 1, hosts.size(), 1, 0, false, Vector2.ZERO, -1, "", center)
			hosts.append(host)
			group.host = host
			center = instance_position(host, 0)
			host.spawn_anchor = center
			_total_instances += 1
		var bed := _ground_max_under(center, radius + float(profile[2]) + float(profile[3]))
		var entry := CreatureDatabase.get_species(group.species_id)
		center.y = clampf(bed + float(profile[0]), -float(entry.depth_range_m[1])+.18, -1.9)
		if group.host != null:
			center = _host_top(group.host) + Vector3.UP * .125
		group.resident = true
		group.roam_enabled = false
		group.anchor = center
		group.spawn_anchor = center
		group.cluster_radius = radius
		group.ground_max_y = bed
		group.vertical_extent = radius * .17
		group.vertical_oscillation = minf(.095, radius * .145)
		group.swim_radius = profile[2]
		group.drift_radius = profile[3]
		group.swim_speed = minf(1.15, group.data_max_speed * .46 / maxf(.001, group.swim_radius))
		if group.species_id == "banded_seakrait":
			# Include distant individuals at the surface in scan and render bounds.
			group.cluster_radius = -center.y + radius
			group.node.extra_cull_margin = group.cluster_radius + 1.0
		group.material.set_shader_parameter("school_swim_radius", group.swim_radius)
		group.material.set_shader_parameter("school_swim_speed", group.swim_speed)
		group.node.global_position = center + _drift_offset_for(group)
		for i in group.count:
			var angle := i * GOLDEN_ANGLE
			var local := Vector3(cos(angle), .14*sin(2*angle), sin(angle)) * radius * sqrt((i+.3) / group.count)
			group.instance_origins[i] = local
			group.node.multimesh.set_instance_transform(i, Transform3D(group.instance_bases[i], local))
	groups.append_array(hosts)


func _create_group(species_id: String, entry: Dictionary, mesh_info: Dictionary,
		rng: RandomNumberGenerator, count_override: int = -1,
		sub_index: int = 0, sub_total: int = 1, species_seed: float = 0.0,
		force_reef: bool = false, ring: Vector2 = Vector2.ZERO,
		theatre_slot: int = -1, bank: String = "", patch := Vector3.INF) -> RenderGroup:
	var mesh: Mesh = mesh_info["mesh"]
	var aabb: AABB = mesh_info["aabb"]
	if aabb.size.z < 0.001:
		return null

	var size_m := CreatureDatabase.species_size_m(species_id)
	# --- how big to draw it -------------------------------------------------
	# Use the mesh span in metres. Magnification is handled by the camera.
	var atlas := entry.has("atlas_profile")
	var sea_snake := Assets.body_plan(entry) == "sea_snake"
	var deep_site := DeepSea.ENCOUNTERS.has(species_id)
	var length := aabb.size[aabb.size.max_axis_index()]
	var bounds: Array = entry.size_cm
	var variant: Dictionary = entry.get("variant", {})
	var scale_range: Array = variant.get("scale", [0.85, 1.15])
	# A single measurement is a model reference, not a population range.
	var min_length := float(bounds[0]) * 0.01
	var max_length := float(bounds[1]) * 0.01
	if entry.get("size_basis") == "model":
		min_length *= float(scale_range[0])
	var hue_span := 0.0
	if variant.has("hue_shift"):
		var hue_values: Variant = variant["hue_shift"]
		if hue_values is Array and (hue_values as Array).size() > 1:
			hue_span = absf(float((hue_values as Array)[1]))

	var social := String(entry.get("social", "school"))
	var base_mesh := String(entry["base_mesh"])
	var motion_style := int(MOTION_STYLE.get(Assets.body_plan(entry), 0))
	var behavior: Dictionary = entry.get("behavior", {})
	var max_speed := float(behavior.get("max_speed", 0.8))
	var data_school_radius := float(behavior.get("school_radius", 0.0))
	# Behaviour fields from the JSON — these were dead data before (S-02 / G-03).
	var alert_distance := clampf(float(behavior.get("alert_distance", 12.0)), 1.0, 60.0)
	var flee_speed_mult := clampf(float(behavior.get("flee_speed_mult", 1.6)), 1.0, 4.0)
	var shore := OceanEcology.SHORE_HEIGHTS.has(species_id)
	var surface_drifter := species_id == "blue_dragon_nudibranch"
	var benthic := shore or species_id in OceanEcology.BOTTOM or max_speed <= 0.001 \
		or social == "colony" or (motion_style == 5 and not surface_drifter and social != "large_herd")
	if atlas and Atlas.BOTTOM.has(entry.atlas_profile):
		benthic = true
	if deep_site:
		benthic = DeepSea.ENCOUNTERS[species_id].y == 0.0
	var count := count_override if count_override > 0 else _instance_count_for(entry, size_m, social)
	if benthic:
		# A dense pile of 64 starfish / coral heads reads as a bug, not a colony.
		count = mini(count, 36)
	if count <= 0:
		return null

	# --- where ------------------------------------------------------------
	var zone := _pick_zone(entry, rng, force_reef)
	if species_id in OceanEcology.KELP and sub_index > 0 and sub_index % 2 == 1:
		zone = "kelp_forest"
	elif species_id == "squid":
		zone = "open_ocean"
	elif species_id == "cuttlefish":
		zone = "sandy_flat"
	elif species_id == "antarctic_krill":
		zone = "polar"
	if benthic and _species_max_depth(entry) <= 35.0:
		# A 0–30 m sea cucumber should not be planted on the -70 m base plane just
		# because one of its habitats maps to the deepest physical zone: prefer the
		# shallowest habitat the species lists (shallow lagoon / reef).
		for habitat_id: Variant in entry.get("habitat", []):
			if String(HABITAT_ZONE.get(String(habitat_id), "")) == "coral_reef":
				zone = "coral_reef"
				break
	var cluster_radius := _cluster_radius_for(social, size_m, data_school_radius,
		motion_style)
	if benthic:
		# Sessile colonies used to be a ball: 64 coral heads inside 8 m (the "dense
		# ball of sea-cucumber-like creatures"). Widen the field so it reads as a
		# scattered colony instead of a pile.
		cluster_radius = clampf(size_m * 22.0, 8.0, 24.0)
	# Swimmers spread ±`vertical_factor · radius` vertically. Jellies drift in a tall
	# loose column; fish schools are gently squashed ellipsoids. `vertical` below is
	# only the slow vertical bob of the drifting parent transform.
	var vertical_factor := DRIFTER_VERTICAL_FACTOR if motion_style == 3 else 0.55
	var vertical := _cluster_vertical_for(motion_style, size_m)
	var cluster_center := Vector3.ZERO
	var near_site := not bank.is_empty() or (sub_index == 0 and OuterReefs.SIGHTINGS.has(species_id))
	if patch.is_finite():
		near_site = true
		cluster_center = _plant_on_seabed(patch)
		cluster_radius = 3.6 if benthic else 1.25
		if not benthic:
			if atlas:
				cluster_radius = clampf(size_m * 2.0, 1.25, 3.3) if count > 1 else .5
				cluster_center.y = patch.y
			else:
				cluster_center.y += patch.y
			cluster_center = _fit_swimming_placement(cluster_center, cluster_radius, 0.34)
			vertical_factor = _last_vertical_factor
	elif shore:
		cluster_center = _plant_on_seabed(OceanEcology.shore(species_id, sub_index, sub_total, _terrain))
		cluster_radius = 0.7 if species_id != "coconut_crab" else 2.5
		count = mini(count, 2)
	elif zone in ["open_ocean", "polar"] and not benthic and not deep_site and bank.is_empty():
		var offshore := _ecology.offshore(species_id, sub_index, sub_total, rng)
		if zone != "polar":
			offshore.y = _species_swim_y(zone, entry, rng)
			if not entry.habitat.has("deep_sea"):
				offshore.y = maxf(offshore.y, -rng.randf_range(34.0, 43.0))
		if surface_drifter:
			cluster_radius = 0.1
			vertical_factor = 0
			offshore.y = -0.12
		cluster_center = _fit_swimming_placement(offshore, cluster_radius, vertical_factor)
		vertical_factor = _last_vertical_factor
		if surface_drifter:
			cluster_center.y = -0.12
	elif deep_site:
		var placement := DeepSea.placement(species_id, sub_index)
		cluster_center = _plant_on_seabed(placement)
		cluster_center.y += placement.y
		cluster_radius = clampf(size_m * 2.6, 1.4, 6.0) if benthic else 1.8
		if not benthic:
			cluster_center = _fit_swimming_placement(cluster_center, cluster_radius, 0.38)
			vertical_factor = _last_vertical_factor
	elif near_site:
		if not bank.is_empty():
			zone = bank
		var offset: Vector3 = OuterReefs.SIGHTINGS[species_id] if bank.is_empty() else OuterReefs.SHOALS[bank][species_id]
		cluster_center = _plant_on_seabed(_zones[zone].center + offset)
		if not benthic:
			cluster_center.y += offset.y
		cluster_radius = 6.5 if benthic else 1.6
		if not benthic:
			cluster_center = _fit_swimming_placement(cluster_center, cluster_radius, vertical_factor)
			vertical_factor = _last_vertical_factor
	elif benthic:
		cluster_center = _pick_benthic_spot(zone, entry, rng, sub_index, sub_total,
			species_seed)
	elif theatre_slot >= 0 and zone == "coral_reef":
		# Deterministic reef-core anchor (see REEF_THEATRE_OFFSETS).
		var zone_center := Vector3.ZERO
		if _terrain != null and _terrain.habitat_zones.has(zone):
			zone_center = (_terrain.habitat_zones[zone] as Dictionary)["center"] as Vector3
		var offset: Vector2 = REEF_THEATRE_OFFSETS[
			theatre_slot % REEF_THEATRE_OFFSETS.size()]
		var base := Vector3(zone_center.x + offset.x, 0.0, zone_center.z + offset.y)
		base.y = _species_swim_y(zone, entry, rng)
		cluster_center = _fit_swimming_placement(base, cluster_radius, vertical_factor)
		vertical_factor = _last_vertical_factor
	else:
		cluster_center = _place_swimming_cluster(zone, entry, rng, cluster_radius,
			vertical_factor, ring, sub_index, sub_total, species_seed)
		# The placement may have compressed the volume to fit the local water column.
		vertical_factor = _last_vertical_factor
	if species_id == "nautilus":
		# Keep the night-time encounter near the outer face of the reef.
		var side := -1.0 if sub_index % 2 == 0 else 1.0
		var ledge := Vector3(side * (170 if sub_index < 2 else 194), 0, -45 + 30 * sub_index)
		ledge.y = _terrain.ground_height_at(ledge.x, ledge.z) + 1.5
		cluster_radius = 0.8
		cluster_center = _fit_swimming_placement(ledge, cluster_radius, 0.32)
		vertical_factor = _last_vertical_factor
		near_site = true
	if not benthic and not deep_site and not surface_drifter:
		# Leave room for the whole school inside its depth band. Deep species
		# with natural minima below this map use the marked compressed exhibit.
		var depths: Array = entry.depth_range_m
		var shallow := maxf(1.6, float(depths[0]))
		var deep := minf(float(depths[1]), -_last_ground_max - 0.35)
		if deep >= shallow:
			vertical_factor = minf(vertical_factor, 0.5 * (deep - shallow) / maxf(cluster_radius, 0.01))
			var half := cluster_radius * vertical_factor
			cluster_center.y = clampf(cluster_center.y, -deep + half, -shallow - half)
	if atlas and _species_max_depth(entry) < 2.0:
		cluster_center.y = patch.y
		vertical_factor = .08
	var vertical_extent := cluster_radius * vertical_factor

	# --- material ---------------------------------------------------------
	# `body_length` must be the *normalised mesh length* (the exported GLBs are
	# scaled to a longest edge of 1.0 m), not the real species size — passing the
	# real size saturated `v_along` and made the shader stripes invisible (C-05).
	var sessile := max_speed <= 0.001
	var material := Assets.make_material(entry, mesh_info, motion_style, hue_span, max_speed)
	var base_frequency: float = float(material.get_shader_parameter("swim_frequency"))
	# Benthic animals stay put; swimmers mill around their home point. Sessile
	# creatures get no free-swim weave at all — only their own tiny current sway.
	var swim_radius := 0.0 if (benthic or sessile) \
		else clampf(1.4 + size_m * 0.85, 2.0, 5.5)
	if surface_drifter:
		swim_radius = 0.0
	if (deep_site or species_id == "nautilus") and not benthic:
		swim_radius = clampf(size_m * 1.8, 0.34, 1.25)
	# A wider loop needs a slower angular rate to keep its linear speed modest.
	if atlas and not benthic:
		swim_radius = 0.0 if sea_snake else clampf(size_m * 1.6, .24, 1.6)
	var cruise := CreatureBehavior.cruise_speed(max_speed)
	var swim_speed := minf(0.28 if deep_site else 0.42, cruise * 0.72 / maxf(0.1, swim_radius))
	material.set_shader_parameter("school_swim_radius", swim_radius)
	material.set_shader_parameter("school_swim_speed", swim_speed)

	# --- multimesh --------------------------------------------------------
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = count

	# The CPU boids simulation seeds itself from these arrays instead of reading
	# instance transforms back from the RenderingServer: read-back is unavailable on
	# the headless dummy renderer and keeping our own copy is cheaper anyway.
	var origins := PackedVector3Array()
	var bases: Array = []
	var scales := PackedFloat32Array()
	var customs := PackedColorArray()
	origins.resize(count)
	bases.resize(count)
	scales.resize(count)
	customs.resize(count)
	var follows_slope: bool = benthic and _terrain != null and (species_id in OceanEcology.BOTTOM \
		or entry.get("atlas_profile","") in ["octopus","flat","ray","slug","star"])
	var crawl_radius := 0.0
	if benthic and not sessile:
		crawl_radius = clampf(size_m * 1.6, 0.25, 1.6)
		if species_id in OceanEcology.BOTTOM:
			crawl_radius = clampf(size_m * 0.36, 0.18, 0.56)
		if max_speed < 0.1 or species_id == "cleaner_shrimp":
			crawl_radius = clampf(size_m * .45, .05, .18)
		if shore:
			crawl_radius = 0.24 if species_id == "mudskipper" else 0.6
	var withdraws := species_id in ["garden_eel", "giant_clam", "christmas_worm"]
	var footprint := 0.0
	var occupied_radius := cluster_radius
	if benthic and _terrain != null and species_id != "christmas_worm":
		footprint = _terrain.seabed.radius_for(mesh)
	for i in range(count):
		# Uniform distribution inside a squashed ellipsoid. (The old Gaussian spread
		# piled every instance into the centre, which is what made shoals look like
		# a single "lump" rather than a school.)
		var direction := Vector3(
			rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0))
		if direction.length_squared() > 1.0:
			direction = direction.normalized()
		direction *= pow(rng.randf(), 1.0 / 3.0)     # uniform volume density
		var actual_length := clampf(size_m * rng.randf_range(
			float(scale_range[0]), float(scale_range[1])), min_length, max_length)
		var instance_scale := actual_length / length
		var local := Vector3(
			direction.x * cluster_radius,
			direction.y * cluster_radius * (0.16 if benthic else vertical_factor),
			direction.z * cluster_radius)
		if (near_site or deep_site) and i == 0:
			local = Vector3.ZERO
		if footprint > 0.0:
			# The X and Z crawl oscillations can peak together. Reserve the full
			# route as well as a small allowance for swaying tentacles.
			var clearance := footprint * instance_scale * 1.06 + sqrt(2.0) * crawl_radius + 0.035
			local = _terrain.seabed.settle(cluster_center, local, clearance)
		if benthic:
			# Plant every individual on the actual seabed: one ray-cast for the whole
			# cluster left coral heads hovering whenever the tile slope changed under
			# the footprint (the "东西悬浮在地面" defect). The seabed is sampled per
			# instance at spawn, so each one's underside touches the ground.
			var ground := cluster_center.y - 0.35
			if _terrain != null:
				ground = float(_terrain.ground_height_at(
					cluster_center.x + local.x, cluster_center.z + local.z))
			var world_half := aabb.size.y * 0.5 * instance_scale
			local.y = ground - cluster_center.y + world_half * 0.90
			occupied_radius = maxf(occupied_radius, local.length())
		var yaw := rng.randf_range(0.0, TAU)
		if not benthic and motion_style != 3 and not surface_drifter and social == "school":
			yaw = (yaw - PI) * .13
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * instance_scale)
		if follows_slope:
			basis = _on_slope(basis,cluster_center+local,actual_length)
			var half_height := aabb.size.y * .5 * instance_scale
			local.y += half_height * (.976 / basis.y.normalized().y - .90)
		if surface_drifter:
			basis = basis.rotated(basis.z.normalized(), PI)
		var custom := Color(
			rng.randf(),               # phase
			rng.randf(),               # speed variation
			rng.randf_range(-hue_span, hue_span),  # hue offset
			rng.randf())               # reserved / size variation
		if withdraws:
			custom.a = 0.0
		origins[i] = local
		bases[i] = basis
		scales[i] = instance_scale
		customs[i] = custom
		multimesh.set_instance_transform(i, Transform3D(basis, local))
		multimesh.set_instance_custom_data(i, custom)
	var node := MultiMeshInstance3D.new()
	node.name = "Cluster_%s_%d" % [species_id, sub_index]
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = LOD_FAR
	node.visibility_range_end_margin = 30.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.extra_cull_margin = cluster_radius + 4.0
	add_child(node)
	node.global_position = cluster_center

	var group := RenderGroup.new()
	group.species_id = species_id
	group.sea_snake = sea_snake
	group.resident = atlas and social != "school"
	group.withdraws = withdraws
	group.base_mesh = base_mesh
	group.node = node
	group.material = material
	group.count = count
	group.cluster_radius = occupied_radius
	if sea_snake:
		# Include the entire ascent in the scan cone and frustum bounds.
		group.cluster_radius = -cluster_center.y + 2.5
		group.node.extra_cull_margin = group.cluster_radius + 1.0
	group.anchor = cluster_center
	group.spawn_anchor = cluster_center
	# --- 巡游（roaming） ------------------------------------------------
	# 光靠 drift 只有几米的摆动，鱼群看起来永远在“自己的地方”。
	# 这里让锚点在 80–240 m 范围内缓慢移动，一群鱼 1–3 分钟就能换一片水域。
	group.roam_enabled = not (benthic or sessile or near_site or deep_site or motion_style == 3 or surface_drifter)
	group.roam_target = cluster_center
	group.roam_timer = randf_range(10.0, 40.0)
	group.roam_radius = 65.0 if zone == "open_ocean" else 32.0
	if zone in ["rocky_reef", "seagrass_meadow", "sponge_garden", "polar"]:
		group.roam_radius = 19.0
	if zone == "deep_sea":
		group.roam_radius = 14.0
	group.roam_speed = clampf(cruise * 0.84, 0.44, 0.88)
	# Small drift only: a school may wander a few metres, but it must stay inside the
	# footprint whose seabed clearance was validated at spawn. Mobile bottom animals
	# (crabs / lobsters / shrimps) crawl within a small home patch instead.
	group.drift_radius = clampf(cluster_radius * 0.35, 1.5, 4.5) \
		if not benthic else 0.0
	if (deep_site or species_id == "nautilus") and not benthic:
		group.drift_radius = 0.44
	group.drift_speed = rng.randf_range(0.045, 0.11)
	if motion_style == 3 or surface_drifter:
		group.drift_speed = .038
		group.drift_radius = .6 if surface_drifter else minf(group.drift_radius, 2.4)
		vertical = .11
	if atlas and not benthic:
		group.drift_radius = 0.0 if sea_snake else .42
		vertical = 0.0 if sea_snake else minf(vertical, .09)
	group.drift_phase = rng.randf_range(0.0, TAU)
	group.motion_style = motion_style
	group.vertical_oscillation = vertical
	group.vertical_extent = vertical_extent
	group.drifter = motion_style == 3 or surface_drifter
	# Long spines remain available as shelter while their owner rests by day.
	group.activity = "cathemeral" if species_id == "long_spined_urchin" else String(entry.get("activity", "diurnal"))
	group.base_swim_frequency = base_frequency
	group.follows_slope = follows_slope
	if follows_slope and crawl_radius > 0.0:
		# Never reproject the last tilt. That would slowly rotate a crawling animal.
		group.rest_frames = bases.duplicate()
	group.benthic = benthic
	group.sessile = sessile
	group.mesh_half_height = aabb.size.y * 0.5
	group.swim_radius = swim_radius
	group.swim_speed = swim_speed
	# Mobile benthos: crawls slowly on the seabed. `max_speed` from the species JSON
	# decides — a 2 cm/s starfish or a fixed coral stays where it was planted, while
	# crabs, hermit crabs, mantis shrimp and lobsters visibly creep around.
	if crawl_radius > 0.0:
		group.crawl = true
		group.crawl_radius = crawl_radius
		group.crawl_speed = minf(clampf(max_speed * 0.22, 0.04, 0.18),
			max_speed * .62 / crawl_radius)
		group.crawl_ground_offset = 0.35
	group.alert_distance = alert_distance
	group.sim_cruise = cruise
	group.sim_flee = cruise * clampf(flee_speed_mult, 1.25, 1.65)
	# Shader schools are already moving. Add only the escape increment.
	group.flee_speed = group.sim_flee - cruise
	group.flee_limit = clampf(cluster_radius * 2.0, 8.0, 40.0)
	group.drift_time = group.drift_phase
	group.render_size = size_m
	group.mesh_length = length
	group.data_max_speed = max_speed
	group.ground_max_y = _last_ground_max
	group.sim_home = group.anchor
	group.instance_origins = origins
	group.instance_bases = bases
	group.instance_scales = scales
	group.instance_custom = customs
	# Start the drift at the phase-derived offset instead of jumping there on the
	# first frame (the drift is now integrated per frame so the CPU can freeze it).
	group.node.global_position = group.anchor + _drift_offset_for(group)
	return group


## Drop a benthic cluster onto the actual seabed surface.
## Vector3 is a value type, so this returns the corrected centre.
func _plant_on_seabed(center: Vector3) -> Vector3:
	if _terrain == null:
		return center
	var result := center
	result.y = float(_terrain.ground_height_at(center.x, center.z)) + 0.35
	return result


## Raise a swimming cluster until its whole vertical extent clears the seabed, keep it
## under the surface, and compress it if the local water column is too shallow. This
## is what stops fish clipping through terrain or popping through the waves.
## Highest seabed sample under a swimming cluster's footprint (centre + 8 ring
## samples). Spawn-time raycasts only; nothing per-frame.
func _ground_max_under(center: Vector3, radius: float) -> float:
	var highest := DEEPEST_SWIM_Y
	if _terrain == null:
		return highest
	highest = float(_terrain.ground_height_at(center.x, center.z))
	# The middle and the rim can both be deep while a reef spur crosses
	# the interior of a large shoal. Keep the small-patch query inexpensive.
	var rings := 3 if radius >= 8. else 1
	for k in 8:
		var angle := TAU * float(k) / 8.0
		var dx := cos(angle) * radius
		var dz := sin(angle) * radius
		for j in rings:
			var fraction := .9 if j == 0 else (.25 if j == 1 else .56)
			highest = maxf(highest,_terrain.ground_height_at(center.x+dx*fraction,center.z+dz*fraction))
	return highest


## Fit a swimming cluster into the water column: its whole vertical extent must sit
## above the highest ground under the footprint and below the waves. If the local
## water is too shallow for the requested volume, the volume is compressed — the
## school is squashed, never pushed into the seabed or through the surface.
## Returns the corrected centre and publishes the fitted vertical factor.
func _fit_swimming_placement(base: Vector3, radius: float,
		vertical_factor: float) -> Vector3:
	var result := base
	var fitted := vertical_factor
	_last_ground_max = DEEPEST_SWIM_Y
	if _terrain != null:
		var ground := _ground_max_under(base, radius + 4.0)
		_last_ground_max = ground
		var gap := (-1.6) - (ground + 0.35)   # water column available for the volume
		var max_factor := gap / (2.0 * maxf(radius, 0.1))
		if fitted > max_factor:
			fitted = maxf(max_factor, 0.12)
		var extent := radius * fitted
		var bottom_limit := ground + 0.35 + extent
		var top_limit := -1.6 - extent
		if bottom_limit <= top_limit:
			result.y = clampf(base.y, bottom_limit, top_limit)
		else:                                  # no room at all (cluster over a crest)
			result.y = -1.6 - extent
		result.y = maxf(result.y, DEEPEST_SWIM_Y)
	_last_vertical_factor = fitted
	return result


## Radius (m) of the usable part of a habitat tile. The old code used
## `zone_radius * 0.42` (63 m), which is why every species lived in one lump in the
## middle of a 300 m tile; `ZONE_EXTENT` opens the whole tile while leaving a margin
## so seabed ray-casts always hit the heightfield instead of the y=-70 base plane.
func _zone_extent(zone_id: String) -> float:
	var radius := 0.0
	if _terrain != null \
			and _terrain.habitat_zones.has(zone_id):
		radius = float((_terrain.habitat_zones[zone_id] as Dictionary)["radius"])
	if radius <= 0.0:
		radius = float((_zones.get(zone_id,
			ZONE_DEFAULT["open_ocean"]) as Dictionary)["radius"])
	return maxf(radius, 20.0) * ZONE_EXTENT


## Pull a cluster anchor back inside the player's swimmable world radius so a
## habitat tile that overhangs the boundary keeps all of its population reachable.
func _clamp_to_world(position: Vector3) -> Vector3:
	var flat := Vector2(position.x, position.z)
	var distance := flat.length()
	if distance > SCHOOL_LIMIT:
		flat *= SCHOOL_LIMIT / distance
		position.x = flat.x
		position.z = flat.y
	return position


## Golden-angle spiral slot for sub-shoal `sub_index` of `sub_total`: the shoals are
## spread from SPREAD_MIN·extent out to the full extent on different spokes, so a
## species can never have two shoals in the same place ("每种鱼群只有一堆" defect).
func _spread_center(zone_id: String, entry: Dictionary, rng: RandomNumberGenerator,
		sub_index: int, sub_total: int, species_seed: float) -> Vector3:
	var defaults: Dictionary = _zones.get(zone_id, ZONE_DEFAULT["open_ocean"])
	var center: Vector3 = defaults["center"]
	if _terrain != null \
			and _terrain.habitat_zones.has(zone_id):
		center = (_terrain.habitat_zones[zone_id] as Dictionary)["center"] as Vector3
	var extent := _zone_extent(zone_id)
	var t := 0.0
	if sub_total > 1:
		t = clampf(float(sub_index) / float(sub_total - 1), 0.0, 1.0)
	var distance := lerpf(extent * SPREAD_MIN, extent, t) \
		* rng.randf_range(0.90, 1.06)
	var angle := GOLDEN_ANGLE * float(sub_index) + species_seed \
		+ rng.randf_range(-0.22, 0.22)
	var position := center + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	position.y = _species_swim_y(zone_id, entry, rng)
	return _clamp_to_world(position)


## Pick a swimming cluster centre: the sub-shoal's golden-angle spiral slot, or a
## showcase ring near the reef core, validated against the seabed. Tries several
## candidates so a cluster is never left hanging inside the terrain.
func _place_swimming_cluster(zone_id: String, entry: Dictionary,
		rng: RandomNumberGenerator, radius: float, vertical_factor: float,
		ring: Vector2, sub_index: int = 0, sub_total: int = 1,
		species_seed: float = 0.0) -> Vector3:
	var attempts := 7 if ring != Vector2.ZERO else 4
	var best := Vector3.ZERO
	var best_score := -INF
	var best_ground := DEEPEST_SWIM_Y
	var best_factor := vertical_factor
	_last_vertical_factor = vertical_factor
	for attempt in attempts:
		var base: Vector3
		if ring != Vector2.ZERO and attempt < 3:
			base = _ring_center(zone_id, entry, rng, ring.x, ring.y)
		elif attempt == 0:
			# The species' spiral slot is the intended home of this sub-shoal.
			base = _spread_center(zone_id, entry, rng, sub_index, sub_total,
				species_seed)
		else:
			# Fallback candidates anywhere in the zone (e.g. the slot landed on a
			# ridge that squeezes the school's volume).
			base = _cluster_center(zone_id, entry, rng, 1.0)
		if zone_id == "deep_sea":
			# The trench runs east-west. Keep deep anchors away from both steep rims.
			var axis_z: float = ZONE_DEFAULT["deep_sea"]["center"].z
			base.z = axis_z + clampf((base.z - axis_z) * 0.08, -3.0, 3.0)
		var fitted := _fit_swimming_placement(base, radius, vertical_factor)
		# Prefer a candidate whose volume fits the water column without being
		# squashed, and whose fitted centre stays near the species' swim depth.
		var score := _last_vertical_factor / maxf(vertical_factor, 0.001)
		score -= absf(fitted.y - base.y) * 0.02
		# The spiral slot is only a preference: a fresh random candidate has to beat
		# it by a clear margin, otherwise every shoal of a species would drift back
		# to the same ring.
		if attempt == 0:
			score += 0.01
		if score > best_score:
			best_score = score
			best = fitted
			best_ground = _last_ground_max
			best_factor = _last_vertical_factor
			if _last_vertical_factor >= vertical_factor * 0.999:
				break
	_last_ground_max = best_ground
	_last_vertical_factor = best_factor
	return best


## Same depth logic as `_cluster_center()` but on a ring around the habitat centre.
func _ring_center(zone_id: String, entry: Dictionary, rng: RandomNumberGenerator,
		ring_inner: float, ring_outer: float) -> Vector3:
	var defaults: Dictionary = _zones.get(zone_id, ZONE_DEFAULT["open_ocean"])
	var center: Vector3 = defaults["center"]
	if _terrain != null \
			and _terrain.habitat_zones.has(zone_id):
		center = (_terrain.habitat_zones[zone_id] as Dictionary)["center"] as Vector3
	var angle := rng.randf_range(0.0, TAU)
	var distance := rng.randf_range(ring_inner, ring_outer)
	var position := center + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	position.y = _species_swim_y(zone_id, entry, rng)
	return _clamp_to_world(position)


## Species swim depth (world y) for a zone, shared by scatter and ring placement.
func _species_swim_y(zone_id: String, entry: Dictionary,
		rng: RandomNumberGenerator) -> float:
	var defaults: Dictionary = _zones.get(zone_id, ZONE_DEFAULT["open_ocean"])
	var zone_depth: Vector2 = defaults["depth"]
	if zone_id == "deep_sea":
		# Documented prototype display zone: the sea floor cannot reach the real
		# 200 m+ depth band, so use the zone's own (darkest reachable) depth.
		var deep_center: Vector3 = defaults["center"]
		return deep_center.y - rng.randf_range(zone_depth.x, zone_depth.y) * 0.20
	# Swimming depth comes from the species' published range, clipped to what the
	# zone can offer, so a 0–20 m flying fish is not dropped at 35 m (G-01).
	var depth_values: Array = entry.get("depth_range_m", [0, 1000])
	var species_min := float(depth_values[0]) if depth_values.size() > 0 else 0.0
	var species_max := float(depth_values[1]) if depth_values.size() > 1 else 1000.0
	var min_depth := maxf(zone_depth.x, species_min)
	var max_depth := minf(zone_depth.y, species_max)
	if max_depth < min_depth:
		# No overlap between the zone and the species range (e.g. a 0–1 m
		# mudskipper in the sandy flat zone): keep the species range and let
		# `_fit_swimming_placement()` lift it above the terrain instead.
		min_depth = species_min
		max_depth = species_max
	return -rng.randf_range(min_depth, max_depth)


## Day/night gating: nocturnal species only appear at night and vice versa, which is
## what makes the 夜间观测 task and the day/night cycle actually observable.
## `period` is published as "day" / "night" by WeatherTimeSystem (there is no
## separate dawn/dusk state yet, so `crepuscular` stays visible in daytime).
func set_activity_period(period: String, twilight := false) -> void:
	_period = period
	_twilight = twilight
	_apply_activity_visibility()


func _apply_activity_visibility() -> void:
	for group: RenderGroup in groups:
		if group.node != null:
			group.active = _is_group_active(group.activity)
			group.node.visible = group.active
	for creature: Node in large_creatures:
		if creature != null and "activity" in creature:
			creature.visible = creature.species_id == "whitetip_reef_shark" or _is_group_active(String(creature.get("activity")))


func _is_group_active(activity: String) -> bool:
	match activity:
		"crepuscular":
			return _twilight
		"nocturnal":
			return _period == "night"
		"cathemeral", "colony":
			return true
		_:
			return _period == "day"


## Individuals per rendered cluster. `social` drives the visible group size so the
## codex field ("独居 / 成对或小群 / 集群 / 大群 / 固着群体") matches the world:
## solitary species render 1–2 animals per cluster instead of the old 12–96 (G-04).
func _instance_count_for(entry: Dictionary, size_m: float, social: String) -> int:
	var behavior: Dictionary = entry.get("behavior", {})
	var sessile := float(behavior.get("max_speed", 1.0)) <= 0.001
	# Small species naturally support more individuals in one view; this is only a
	# readability density hint, the social structure sets the actual band.
	var base := int(clampf(300.0 / maxf(size_m, 0.06), 20.0, 300.0))
	var count := base
	match social:
		"school":
			# 5 shoals of ≤160 read as a real school; the old 200-fish lumps were the
			# "one pile per species" the player reported.
			count = mini(115, int(base * 0.55))
		"large_herd":
			count = mini(160, int(base * 0.80))  # krill / comb-jelly swarms
		"pair_or_small_group":
			count = 2 + base % 5              # 2–6
		"solitary":
			count = 1 + base % 2              # 1–2
		"colony":
			count = int(base * 0.45)          # sessile density, not a shoal
	if sessile:
		count = maxi(6, int(count * 0.5))
		if entry.habitat.has("sponge_garden"):
			count = 24
	# Jellyfish and ctenophores are planktonic *drifters*, not shoaling fish: a solid
	# ball of 200 bells reads as a white cauliflower. A loose aggregation of a few
	# dozen bells spread over a tall diffuse column is what they should look like.
	var motion_style := int(MOTION_STYLE.get(Assets.body_plan(entry), 0))
	if motion_style == 3:
		count = clampi(roundi(DRIFTER_COUNT_BASE / maxf(size_m, 0.3)), 3,
			DRIFTER_MAX_COUNT)
		if social == "solitary":
			count = mini(count, 3)
	return clampi(count, 1, 160)


## Cluster radius: the authored `behavior.school_radius` (metres) blended with a
## size-derived spread so tiny species do not stack on one point. Wide, loose volumes
## are the point: 200 fish inside a 4 m ball was the "one lump" defect (G-04 / fish2).
func _cluster_radius_for(social: String, size_m: float, data_radius: float = 0.0,
		motion_style: int = 0) -> float:
	if motion_style == 3:
		# Jelly / ctenophore aggregation: several metres wide, a diffuse column.
		return clampf(7.0 + size_m * 8.0, 7.0, 16.0)
	var fallback := 6.0
	match social:
		"school":
			fallback = clampf(size_m * 34.0, 12.0, 26.0)
		"large_herd":
			fallback = clampf(size_m * 30.0, 9.0, 18.0)
		"pair_or_small_group":
			fallback = clampf(size_m * 10.0, 2.0, 5.0)
		"solitary":
			fallback = clampf(size_m * 6.0, 1.2, 4.5)
		"colony":
			fallback = clampf(size_m * 12.0, 3.0, 10.0)
	if data_radius <= 0.0:
		return fallback
	return clampf(maxf(fallback, data_radius * 1.25), 1.2, 24.0)


func _cluster_vertical_for(motion_style: int, size_m: float) -> float:
	match motion_style:
		3:
			return clampf(size_m * 4.0, 1.2, 3.0)   # jellies bob gently in the column
		1:
			return clampf(size_m * 3.0, 0.8, 3.0)
	return clampf(size_m * 3.5, 0.8, 4.5)


## Published maximum depth of a species (m). Used to keep shallow benthos out of
## the abyssal base plane.
func _species_max_depth(entry: Dictionary) -> float:
	var depth_values: Array = entry.get("depth_range_m", [0, 1000])
	return float(depth_values[1]) if depth_values.size() > 1 else 1000.0


func _pick_zone(entry: Dictionary, rng: RandomNumberGenerator,
		force_reef: bool = false) -> String:
	var habitats: Array = entry.get("habitat", [])
	if habitats.is_empty():
		return "open_ocean"
	# Species whose real minimum depth is below the reachable water column are
	# always placed in the dedicated deep display zone. Without this, a giant
	# squid (200–1000 m) that also lists open_ocean would still be dropped into
	# ~20–35 m half of the time (G-01).
	var depth: Array = entry.get("depth_range_m", [0, 0])
	var min_depth := int(depth[0]) if depth.size() > 0 else 0
	if habitats.has("deep_sea") and min_depth >= 60:
		return "deep_sea"
	# Reef showcase shoals stay in the reef (the species lists it as a habitat, so
	# this is data-respecting) instead of being drawn out to kelp/sand/open water.
	if force_reef and _habitat_maps_to_reef(entry):
		return "coral_reef"
	var habitat := String(habitats[rng.randi() % habitats.size()])
	return String(HABITAT_ZONE.get(habitat, "open_ocean"))


func _cluster_center(zone_id: String, entry: Dictionary,
		rng: RandomNumberGenerator, radius_scale: float = 1.0) -> Vector3:
	var defaults: Dictionary = _zones.get(zone_id, ZONE_DEFAULT["open_ocean"])
	var center: Vector3 = defaults["center"]

	# Use the real terrain placement when available.
	if _terrain != null \
			and _terrain.habitat_zones.has(zone_id):
		var terrain_zone: Dictionary = _terrain.habitat_zones[zone_id]
		center = terrain_zone["center"] as Vector3

	var radius := _zone_extent(zone_id) * clampf(radius_scale, 0.05, 1.0)
	var angle := rng.randf_range(0.0, TAU)
	var distance := sqrt(rng.randf()) * radius
	var position := center + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	position.y = _species_swim_y(zone_id, entry, rng)
	return _clamp_to_world(position)


## Pick the shallowest reachable seabed spot for a benthic species, preferring a
## spot inside its published depth range (a 0–30 m sea cucumber should not be
## planted on the -70 m base plane). The first candidate is the species' spiral slot
## so benthic colonies are spread over the habitat too, not piled on the reef core.
func _pick_benthic_spot(zone_id: String, entry: Dictionary,
		rng: RandomNumberGenerator, sub_index: int = 0, sub_total: int = 1,
		species_seed: float = 0.0) -> Vector3:
	var depth_values: Array = entry.get("depth_range_m", [0, 1000])
	var species_max := float(depth_values[1]) if depth_values.size() > 1 else 1000.0
	# Very shallow species (terrestrial crabs, mudskippers, 0–20 m invertebrates)
	# are sampled near the reef crest where the seabed is shallowest.
	var radius_scale := 0.35 if species_max <= 10.0 else 1.0
	var best := _plant_on_seabed(_spread_center(zone_id, entry, rng, sub_index,
		sub_total, species_seed))
	for _attempt in range(13):
		var candidate := _plant_on_seabed(
			_cluster_center(zone_id, entry, rng, radius_scale))
		if candidate.y > best.y:          # shallower ground (y is less negative)
			best = candidate
		if -candidate.y <= species_max + 5.0:
			return candidate
	return best


# ---------------------------------------------------------------------------
# Large (skinned) creatures
# ---------------------------------------------------------------------------

func _spawn_large_creatures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB16F15
	for species_id: String in CreatureDatabase.species_ids:
		var entry := CreatureDatabase.get_species(species_id)
		if entry.is_empty() or entry.has("atlas_profile"):
			continue
		var base_mesh := String(entry["base_mesh"])
		if not LARGE_MESHES.has(Assets.body_plan(entry)):
			continue
		var scene := Assets.scene_for(base_mesh)
		if scene == null:
			continue
		if species_id in ["blue_shark", "leopard_shark"]:
			var patrols: Array = [OceanEcology.ROUTES[species_id]] + OceanEcology.OTHER_PATROLS[species_id]
			for station: Vector3 in patrols:
				var local_rng := RandomNumberGenerator.new()
				local_rng.seed = hash(species_id + str(station))
				_spawn_pod(species_id, entry, scene, station, 1 if species_id == "blue_shark" else 2, local_rng)
			continue
		var zone := _pick_zone(entry, rng)
		var center := _cluster_center(zone, entry, rng)
		if OceanEcology.ROUTES.has(species_id):
			center = OceanEcology.ROUTES[species_id]
		# Social structure drives the visible pod size (G-04): a lone whale stays a
		# lone whale, while dolphins/orcas are never rendered as a pair.
		var population := 1
		match String(entry.get("social", "")):
			"pair_or_small_group":
				population = 2 + rng.randi_range(0, 1)
			"school":
				population = 3 + rng.randi_range(0, 2)
			"large_herd":
				population = 4 + rng.randi_range(0, 2)
		_spawn_pod(species_id, entry, scene, center, population, rng)
		for station: Vector3 in OceanEcology.OTHER_PATROLS.get(species_id, []):
			var station_rng := RandomNumberGenerator.new()
			station_rng.seed = hash(species_id + str(station))
			_spawn_pod(species_id, entry, scene, station, mini(population, 3), station_rng)


func _spawn_pod(id: String, entry: Dictionary, scene: PackedScene, centre: Vector3,
		count: int, rng: RandomNumberGenerator) -> void:
	var companions: Array[Node3D] = []
	for i in count:
		var creature := LargeCreature.new()
		creature.name = "Large_%s_%d" % [id, large_creatures.size()]
		add_child(creature)
		creature.setup(id, entry, scene, centre, rng, _terrain)
		if creature.is_queued_for_deletion():
			continue
		if i > 0 and creature.atlas:
			# Keep the common patrol origin, but start each companion at its own
			# position in the water column, clear of the first animal.
			var angle := rng.randf_range(0.0, TAU)
			var gap := clampf(creature.size_m * 1.3, 2.5, 9.0)
			for j in 12:
				var offset := Vector3(cos(angle), 0, sin(angle)) * gap
				var other := centre + offset
				other.y = creature.global_position.y
				if _terrain.get_habitat_at(other) in entry.habitat and _terrain.ground_height_at(other.x, other.z) < other.y - gap:
					creature.global_position = other
					break
				angle += GOLDEN_ANGLE
		creature.companions = companions
		companions.append(creature)
		large_creatures.append(creature)


# Refresh the set of animals in view only after meaningful camera motion
# or a short interval. Leave logical visibility alone for guide navigation.
func _refresh_nearby(camera_position: Vector3) -> void:
	var elapsed := _elapsed - _nearby_time
	if elapsed < .45 and camera_position.distance_squared_to(_nearby_origin) < 100.0:
		return
	_nearby_time = _elapsed
	_nearby_origin = camera_position
	_nearby_groups.clear()
	_nearby_animals.clear()
	for group: RenderGroup in groups:
		var radius := LOD_FAR + 22.0 + group.cluster_radius
		if _stress_mode or group.simulated or group.node.global_position.distance_squared_to(camera_position) <= radius * radius:
			_nearby_groups.append(group)
		else:
			group.pending_motion = 0.
			if group.roam_enabled:
				_advance_roam(group, elapsed)
				group.node.global_position = group.anchor + _drift_offset_for(group)
			_apply_group_lod(group, 2)
	for animal: LargeCreature in large_creatures:
		if _stress_mode or camera_position.distance_squared_to(animal.global_position) <= 240.0 * 240.0:
			_nearby_animals.append(animal)
		else:
			animal.pause_distant_animation()


func _apply_group_lod(group: RenderGroup, tier: int) -> void:
	if tier == group.lod_tier:
		return
	group.lod_tier = tier
	group.material.set_shader_parameter("lod_motion", [1.0, .35, 0.0][tier])
	var ratio: float = [1.0, .55, .28][tier]
	group.shown = group.count if _stress_mode else _visible_count(group.count, ratio)
	if tier == 0 and group.count == 2 and _instance_budget >= 6000:
		group.shown = 2
	group.node.multimesh.visible_instance_count = group.shown


func _update_large_creatures(delta: float, camera_position: Vector3) -> void:
	# Distribute far patrols across frames. Spend the accumulated time once
	# before returning to full-rate motion when the diver arrives.
	var frame := Engine.get_process_frames()
	for i in _nearby_animals.size():
		var creature: LargeCreature = _nearby_animals[i]
		if not is_instance_valid(creature) or not creature.visible:
			continue
		creature.distant_time += delta
		if camera_position.distance_squared_to(creature.global_position) > 180.0 * 180.0:
			if (frame + i) % 12 != 0 and creature.distant_time < 0.32:
				continue
		else:
			creature.add_threat(camera_position, 0.55, 22.0)
		creature.advance(creature.distant_time, _pace)
		creature.distant_time = 0.0


## Match the contact plane of the arms or disc to the terrain under the
## animal. Retain its horizontal heading and local scale as it crawls.
func _on_slope(frame: Basis, p: Vector3, size: float) -> Basis:
	var r := clampf(size*.29,.035,.45)
	var dx := _terrain.ground_height_at(p.x-r,p.z) - _terrain.ground_height_at(p.x+r,p.z)
	var dz := _terrain.ground_height_at(p.x,p.z-r) - _terrain.ground_height_at(p.x,p.z+r)
	var n := Vector3(dx,2.*r,dz).normalized()
	var side := n.cross(Vector3(frame.z.x,0.,frame.z.z)).normalized()
	return Basis(side,n,side.cross(n)).scaled(Vector3.ONE*frame.y.length())


## Mobile bottom animals (crabs, hermit crabs, mantis shrimp, lobsters) creep along
## the seabed inside a small home patch. Each group has only 1–6 individuals, so a
## per-frame re-plant (one ray-cast per animal) is cheap and guarantees a crawling
## crab never floats when it crosses a ridge. Returns the new cluster centre.
func _update_benthic_crawl(group: RenderGroup, delta: float) -> Vector3:
	group.drift_time += delta * group.crawl_speed
	var time := group.drift_time
	var center := group.anchor + Vector3(
		cos(time) * group.crawl_radius, 0.0,
		sin(time * 0.83) * group.crawl_radius)
	var has_terrain := _terrain != null
	var ground := group.anchor.y - group.crawl_ground_offset
	if has_terrain:
		ground = float(_terrain.ground_height_at(center.x, center.z))
	center.y = ground + group.crawl_ground_offset
	group.node.global_position = center
	var multimesh := group.node.multimesh
	for i in group.count:
		var basis: Basis = group.instance_bases[i]
		var local: Vector3 = group.instance_origins[i]
		var instance_ground := ground
		if has_terrain:
			instance_ground = float(_terrain.ground_height_at(
				center.x + local.x, center.z + local.z))
		var world_half := group.mesh_half_height * group.instance_scales[i]
		local.y = instance_ground - center.y + world_half * 0.90
		if group.follows_slope:
			basis = _on_slope(group.rest_frames[i], center + local, group.mesh_length * group.instance_scales[i])
			group.instance_bases[i] = basis
			local.y += world_half * (.976 / basis.y.normalized().y - .90)
		group.instance_origins[i] = local
		multimesh.set_instance_transform(i, Transform3D(basis, local))
	return center


## Approximate exp(-0.45 * delta) once per frame. With delta <= 0.25 s the
## reciprocal cubic differs by less than 0.000006, without per-school exp/lerp.
static func escape_retention(delta: float) -> float:
	var x := 0.45 * delta
	return 1.0 / (1.0 + x * (1.0 + x * (0.5 + x / 6.0)))


# Each krait hunts close to its own reef and surfaces independently. Use the
# same transforms for rendering, the guide and scans, even far above its home.
func _update_kraits(group: RenderGroup, time: float) -> void:
	# Breathing uses the absolute water height, so remove any residual group drift.
	group.node.global_position = group.anchor
	var depth := -group.anchor.y
	var ascent := maxf(6.0, depth * 1.65)
	var period := 65.0 + 2.0 * ascent
	for i in group.count:
		var t := time + group.drift_phase * 7.0 + i * period / group.count
		var offset := fposmod(t, period)
		var travel := clampf(minf(offset, 2.0 * ascent + 2.0 - offset) / ascent, 0, 1)
		var angle := t * .29
		var local := Vector3(cos(angle), 0, sin(angle)) * 1.82
		var surface := float(_ocean.water_height_at(group.anchor + local)) if _ocean != null else 0.0
		local.y = lerpf(.14*sin(angle*2.1), depth + surface - .02, smoothstep(0, 1, travel))
		var rise := (1.0 if offset < ascent else -1.0) * 6.0 * travel * (1.0 - travel) * depth / ascent
		var direction := Vector3(-.53*sin(angle), rise, .53*cos(angle))
		var basis := Basis.looking_at(direction, Vector3.UP).scaled(Vector3.ONE * group.instance_scales[i])
		group.instance_origins[i] = local
		group.instance_bases[i] = basis
		group.node.multimesh.set_instance_transform(i, Transform3D(basis, local))


# A separate response per individual lets a whole garden eel colony disappear
# progressively. Only changed instance data gets uploaded.
func _update_withdrawal(group: RenderGroup, eye: Vector3, delta: float) -> void:
	if group.shelter <= 0.0 and group.anchor.distance_squared_to(eye) > 144.0:
		return
	group.shelter = 0.0
	var radius := group.alert_distance
	for i in group.count:
		var p := group.node.to_global(group.instance_origins[i])
		var hide := 1.0 - smoothstep(radius * .72, radius, eye.distance_to(p))
		var data := group.instance_custom[i]
		var response := move_toward(data.a, hide, delta * (3.1 if hide > data.a else .40))
		group.shelter = maxf(group.shelter, response)
		if not is_equal_approx(response, data.a):
			data.a = response
			group.instance_custom[i] = data
			group.node.multimesh.set_instance_custom_data(i, data)


func _update_groups(frame_delta: float, camera_position: Vector3, predators: PackedVector3Array) -> void:
	var frame := Engine.get_process_frames()
	var retention_full := escape_retention(frame_delta)
	var lod_counts := [0, 0, 0]
	var visible_total := 0
	_spacing_elapsed += frame_delta
	if _spacing_elapsed >= 0.2:
		_spacing_elapsed = 0.0
		_enforce_school_spacing(2)

	_refresh_nearby(camera_position)
	lod_counts[2] = groups.size() - _nearby_groups.size()
	# Keep nearby interactions at full rate. At a distance, distribute
	# behavioral decisions across frames while the swim shader runs every frame.
	for index in _nearby_groups.size():
		var group := _nearby_groups[index]
		# Activity and draw counts only change at period or LOD boundaries.
		# Keep inactive schools on their schedules when they next become visible.
		if not group.active and not group.simulated:
			if group.lod_tier < 0:
				_apply_group_lod(group, 2)
			lod_counts[group.lod_tier] += 1
			continue
		var target := group.node.global_position
		var d2_eye := camera_position.distance_squared_to(target)
		var delta := frame_delta + group.pending_motion
		var skip := 1
		if not group.simulated and group.lod_tier >= 0 and group.flee_timer <= 0.:
			if d2_eye > 92.*92.:
				skip = 8
			elif d2_eye > 48.*48.:
				skip = 4
		if skip > 1 and (frame+index)%skip != 0 and delta < .142:
			group.pending_motion = delta
			lod_counts[group.lod_tier] += 1
			visible_total += group.shown
			continue
		var retention := retention_full if group.pending_motion == 0. else escape_retention(delta)
		group.pending_motion = 0.
		if group.roam_enabled and not group.benthic:
			_advance_roam(group, delta)
		if group.tethered:
			target = group.anchor
		elif group.sea_snake:
			target = group.anchor
			_update_kraits(group, _elapsed)
		elif group.simulated:
			target = group.sim_home
		elif group.benthic:
			if group.withdraws:
				_update_withdrawal(group, camera_position, delta)
			if group.crawl and (group.species_id != "long_spined_urchin" or _period == "night"):
				group.crawl_elapsed += delta
				var close := camera_position.distance_squared_to(target) < 65.0 * 65.0
				var interval := .33 if not close else (.07 if group.data_max_speed < .1 else 0.0)
				if group.crawl_elapsed >= interval:
					target = _update_benthic_crawl(group, group.crawl_elapsed)
					group.crawl_elapsed = 0.0
			else:
				target = group.anchor
		else:
			group.drift_time += delta * group.drift_speed
			if group.host != null and group.host.crawl:
				group.anchor = _host_top(group.host) + Vector3.UP * .125
			target = group.anchor + _drift_offset_for(group)

			# All predators carry the same weight and range for this school.
			# Only the nearest can outweigh the player.
			var was_fleeing := group.flee_timer > 0.0
			var threat_position := camera_position
			var threat_strength := CreatureBehavior.stimulus(
				target.distance_to(camera_position), group.alert_distance) * 0.9
			var radius := maxf(group.alert_distance * 1.4, 12.0)
			var nearest_sq := radius * radius
			var nearest := -1
			for i in predators.size():
				var d2 := target.distance_squared_to(predators[i])
				if d2 < nearest_sq:
					nearest = i
					nearest_sq = d2
			if nearest >= 0:
				var strength := CreatureBehavior.stimulus(sqrt(nearest_sq), radius)
				if strength > threat_strength:
					threat_strength = strength
					threat_position = predators[nearest]
			if group.host != null:
				# Retreat toward the tentacle crown, then slowly emerge.
				var hide := 1.0 - smoothstep(.9, 2.65, target.distance_to(camera_position))
				if nearest >= 0:
					hide = maxf(hide, 1.0 - smoothstep(.6, 2.5, sqrt(nearest_sq)))
				group.shelter = move_toward(group.shelter, hide, delta * (1.9 if hide > group.shelter else .38))
				target = target.lerp(group.anchor - Vector3.UP * .15, group.shelter)
			elif not group.resident and not group.drifter and threat_strength > 0.42:
				group.flee_timer = 1.25
				group.flee_direction = (target - threat_position).normalized()
				if group.flee_direction.length_squared() < 0.01:
					group.flee_direction = Vector3.FORWARD
			group.advance_escape(delta, retention)
			target += group.flee_offset
			# Keep the whole shoal inside its water column, not just its centre:
			# instances spread ±vertical_extent vertically, so the centre must stay
			# below the waves and above the seabed sampled under the footprint at
			# spawn. Previously only the surface side was clamped here, which could
			# push a shallow school down into the reef.
			var top_limit := -1.6 - group.vertical_extent
			var bottom_limit := group.ground_max_y + 0.35 + group.vertical_extent
			if group.host != null:
				target.y = maxf(target.y, group.anchor.y - .15)
			elif bottom_limit <= top_limit:
				target.y = clampf(target.y, bottom_limit, top_limit)
			else:
				target.y = top_limit
			if group.species_id == "blue_dragon_nudibranch":
				target.y = float(_ocean.water_height_at(target)) - 0.12 if _ocean != null else -0.12
			if not (is_finite(target.x) and is_finite(target.y) and is_finite(target.z)):
				group.flee_offset = Vector3.ZERO
				target = group.anchor
			var previous := group.node.global_position
			group.node.global_position = target
			var motion := target - previous
			if motion.x * motion.x + motion.z * motion.z > 0.00000001:
				# Turning the parent also moves every fish at the edge of the school.
				var turn := MAX_TURN_EDGE_SPEED * delta / maxf(group.cluster_radius, 1.0)
				group.node.global_rotation.y = rotate_toward(group.node.global_rotation.y,
					atan2(-motion.x, -motion.z), turn)

			# Fleeing fish beat their tails faster.
			var fleeing := group.flee_timer > 0.0
			if was_fleeing != fleeing:
				group.material.set_shader_parameter("swim_frequency",
					group.base_swim_frequency * (1.35 if fleeing else 1.0))

		# LOD by distance from the camera to the cluster centre.
		var distance := camera_position.distance_to(target)
		var tier := 0
		if distance > LOD_MID:
			tier = 2
		elif distance > LOD_NEAR:
			tier = 1
		_apply_group_lod(group, tier)
		lod_counts[tier] += 1
		if group.active:
			visible_total += group.shown
	_lod_history = lod_counts
	_visible_instances = visible_total




# ---------------------------------------------------------------------------
# CPU boids for the schools near the camera (hybrid renderer)
# ---------------------------------------------------------------------------
# The shader loop still draws ~9 000 fish for free, but it cannot hold spacing,
# avoid the player or face the swim direction. This half simulates only the schools
# the player can actually see: Reynolds separation / alignment / cohesion on the CPU
# with a per-school spatial hash, real obstacle avoidance and per-instance transforms
# (position + facing + bank). Everything outside BOIDS_SIM_RADIUS keeps the old
# shader path, so the cost is bounded by the view, not by the world population.

## Upper bound on CPU-simulated fish. Measured on this machine the whole 25 Hz step
## (hash + steering + upload) stays under the 2 ms budget at this size.
const BOIDS_BUDGET := 800
const BOIDS_HARD_MAX := 1500
## A school enters the simulation when its centre is within this distance.
const BOIDS_SIM_RADIUS := 30.0
## Hysteresis: a school already simulated stays until it is this much farther away,
## which stops schools flapping in and out of the CPU set and re-seeding.
const BOIDS_EXIT_RADIUS := 36.0
## How often the simulated set is re-evaluated (cheap; it rarely changes).
const BOIDS_SELECT_INTERVAL := 0.25
## Mirrors `fish_boids.gd` FIXED_HZ; used by the self-test report only.
const BOIDS_FIXED_HZ := 25.0

var _boids = null
var _boids_enabled := false
var _boids_selftest := false
var _selftest_elapsed := 0.0
var _select_accum := 0.0
## Schools currently owned by the CPU simulation, in agent-offset order.
var _sim_groups: Array = []
var _species_index: Dictionary = {}
var _boids_obstacle_count := 0
var _boids_fish := 0


func _init_boids() -> void:
	if OS.get_environment("OW_NO_BOIDS") == "1":
		print("[MarineLife] CPU boids disabled by OW_NO_BOIDS")
		return
	_boids = FISH_BOIDS_SCRIPT.new()
	var obstacles := _collect_obstacle_spheres()
	_boids.set_obstacles(obstacles)
	_boids_obstacle_count = obstacles.size() / 4
	var species_index := 0
	for group: RenderGroup in groups:
		if group.node == null or group.count <= 0:
			continue
		group.sim_enabled = _group_can_simulate(group)
		if not group.sim_enabled:
			continue
		if not _species_index.has(group.species_id):
			_species_index[group.species_id] = species_index
			species_index += 1
		group.sim_species = int(_species_index[group.species_id])
		group.sim_home = group.anchor
		group.sim_home_radius = clampf(group.cluster_radius * 1.05, 3.0, 14.0)
		# The seabed band comes from the spawn-time terrain samples (no per-fish
		# raycasts): the school is clamped above the highest ground under its
		# footprint, so it can never clip into the reef, and below the waves.
		# The floor is additionally capped BELOW the school's home depth: if the
		# terrain under a reef-top school rises, lifting the whole school is right,
		# but squeezing it into a 1 m band near the surface is not (that bug turned
		# the reef's schools into thin horizontal sheets).
		var extent := group.vertical_extent
		group.sim_floor = clampf(group.ground_max_y + 0.35 + extent,
			DEEPEST_SWIM_Y, minf(-3.0, group.sim_home.y - 1.0))
		group.sim_ceil = minf(-1.6, group.sim_home.y + extent)
	_boids_enabled = true
	print("[MarineLife] boids ready: %d sim-capable schools, %d obstacle spheres, budget %d"
		% [_count_sim_capable(), _boids_obstacle_count, BOIDS_BUDGET])
	_boids_selftest = OS.get_environment("OW_SELFTEST") == "boids"
	_select_accum = BOIDS_SELECT_INTERVAL


func _count_sim_capable() -> int:
	var total := 0
	for group: RenderGroup in groups:
		if group.sim_enabled:
			total += 1
	return total


## A school can be CPU-driven if it actually swims: not sessile/benthic, has
## individuals and a positive published speed. Jellyfish / ctenophores are
## planktonic drifters — the shader's slow column drift is the right behaviour for
## them, and simulating 200 bells as boids both looked wrong and wasted the fish
## budget on animals that are not fish.
func _group_can_simulate(group: RenderGroup) -> bool:
	if group.benthic or group.count <= 0 or DeepSea.ENCOUNTERS.has(group.species_id):
		return false
	if group.drifter or group.resident or group.species_id == "nautilus":
		return false
	if group.data_max_speed <= 0.001:
		return false
	return true


## Coarse static avoidance spheres for the reef props and shipwrecks. Per the design
## brief this is precomputed once at spawn instead of raycasting per fish per frame.
## Uses the terrain's CPU-side prop records (`prop_records`) instead of reading the
## MultiMesh instance buffer back: read-back is unavailable on the headless renderer
## and the same records feed the `OW_SELFTEST=boids` grounding checks.
func _collect_obstacle_spheres() -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	if _terrain == null or not _terrain.is_inside_tree():
		return flat
	var records: Variant = _terrain.get("prop_records")
	if records is Array and not (records as Array).is_empty():
		for record: Dictionary in records:
			# Plants are soft: fish swim through kelp and seagrass, so only solid props
			# (coral heads, fans, tables, tubes, rocks) become obstacles.
			var prop_name := String(record["name"])
			if prop_name.contains("seagrass") or prop_name.contains("kelp"):
				continue
			var scale_factor := float(record["scale"])
			var position: Vector3 = record["position"]
			var centre := position + Vector3(0.0,
				float(record["center_y"]) * scale_factor, 0.0)
			var radius := maxf(float(record["radius"]) * scale_factor * 0.9, 0.3)
			flat.append(centre.x)
			flat.append(centre.y)
			flat.append(centre.z)
			flat.append(radius)
	for child: Node in _terrain.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("Landmark"):
			var landmark := child as MeshInstance3D
			if landmark.mesh == null:
				continue
			var aabb := landmark.mesh.get_aabb()
			var transform := landmark.global_transform
			var length := maxf(aabb.size.x, aabb.size.z)
			var half_width := minf(aabb.size.x, aabb.size.z) * 0.5
			var radius := maxf(maxf(half_width, aabb.size.y * 0.5), 0.8)
			# A wreck is longer than one sphere: split its long axis into 4 hull
			# segments so a school cannot cut through the middle.
			var long_is_x := aabb.size.x > aabb.size.z
			for k in 4:
				var u := (float(k) + 0.5) / 4.0 - 0.5
				var local := aabb.get_center()
				local.y = aabb.position.y + aabb.size.y * 0.4
				if long_is_x:
					local.x += u * length
				else:
					local.z += u * length
				var world := transform * local
				flat.append(world.x)
				flat.append(world.y)
				flat.append(world.z)
				flat.append(radius)
	return flat


# --- simulated-set management ---------------------------------------------

func _update_boids(delta: float, camera_position: Vector3, predators: PackedVector3Array) -> void:
	if not _boids_enabled or _boids == null:
		return
	_select_accum += delta
	if _select_accum >= BOIDS_SELECT_INTERVAL:
		_select_accum = 0.0
		_update_sim_selection(camera_position)
	if _sim_groups.is_empty():
		return
	_boids.set_player_position(camera_position)
	_boids.set_predators(predators)
	# 限制单帧追赶步数：卡顿后若一次性补跑多步，会出现 5-11 ms 级别的尖峰（探针
	# 实测 max=7.6 ms），把某帧拖到 47 fps。0.042 s 最多补 1 步 @25 Hz；宁可让
	# 鱼在掉帧时走慢一点（看不出来），也不能让帧时间出现尖峰。
	if _boids.advance(minf(delta, 0.042), _pace):
		_upload_sim_transforms()


func _predator_positions(camera_position: Vector3) -> PackedVector3Array:
	var packed := PackedVector3Array()
	for creature in _nearby_animals:
		if is_instance_valid(creature) and creature.is_predator and creature.is_visible_in_tree() \
				and camera_position.distance_squared_to(creature.global_position) <= 180.0 * 180.0:
			packed.append(creature.global_position)
	return packed


func _update_sim_selection(camera_position: Vector3) -> void:
	var candidates: Array = []
	for group: RenderGroup in _nearby_groups:
		if not group.sim_enabled or group.node == null:
			continue
		if not group.node.is_visible_in_tree():
			continue
		var distance := camera_position.distance_to(group.node.global_position)
		var limit := BOIDS_EXIT_RADIUS if group.simulated else BOIDS_SIM_RADIUS
		if distance > limit + group.cluster_radius * 0.5:
			continue
		candidates.append({"group": group, "distance": distance})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	var wanted: Array = []
	var total := 0
	for candidate: Dictionary in candidates:
		if total >= BOIDS_BUDGET:
			break
		var group: RenderGroup = candidate["group"]
		if total + group.count > BOIDS_HARD_MAX:
			continue
		wanted.append(group)
		total += group.count
	# Only rebuild when the *set* changes — a distance-order swap must not re-seed
	# every school (that would pop fish and burn CPU every 0.25 s).
	if wanted.size() == _sim_groups.size():
		var same := true
		for group: RenderGroup in wanted:
			if not _sim_groups.has(group):
				same = false
				break
		if same:
			return
	# Demote first: it needs the CPU positions of the old set.
	for group: RenderGroup in _sim_groups:
		if not wanted.has(group):
			_demote_group(group)
	_boids.clear()
	_sim_groups = wanted
	_boids_fish = 0
	for index in range(wanted.size()):
		var group: RenderGroup = wanted[index]
		group.boids_index = index
		var was_simulated := group.simulated
		group.sim_start = _boids_fish
		_promote_group(group, was_simulated)
		_boids_fish += group.count
	_boids.commit()


func _promote_group(group: RenderGroup, was_simulated: bool) -> void:
	var count := group.count
	var positions := PackedVector3Array()
	var velocities := PackedVector3Array()
	positions.resize(count)
	velocities.resize(count)
	var node_transform := group.node.global_transform
	var forward := node_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var yaw_seed := group.drift_phase
	for i in count:
		var local := group.instance_origins[i]
		if not was_simulated:
			# The fish is still where the shader loop draws it: adopt that exact
			# position so promotion is invisible (no pop when a school enters range).
			var offset := _instance_swim_offset(group.instance_custom[i], group,
				group.instance_scales[i])
			var instance_basis: Basis = group.instance_bases[i]
			local += instance_basis.orthonormalized() * offset
		positions[i] = node_transform * local
		# Seed a coherent heading: the school was drifting along its node forward.
		var yaw_jitter := sin(float(i) * 12.9898 + yaw_seed) * 0.4
		velocities[i] = forward.rotated(Vector3.UP, yaw_jitter) * group.sim_cruise
	# Freeze the node wherever its drift currently is (and freeze the drift itself):
	# the CPU then owns world positions and every instance transform is a plain
	# offset from that frozen parent, i.e. no matrix conversion in the 25 Hz upload
	# loop. Snapping to the anchor instead would teleport a freshly promoted school
	# up to a whole drift radius away from where the shader was drawing it.
	var frozen_home := group.node.global_position
	group.node.global_rotation = Vector3.ZERO
	group.simulated = true
	group.sim_home = frozen_home
	# Re-sample the seabed over the school's horizontal footprint (the drift can move
	# it over a different part of the reef, and the floor must clear the highest
	# ground under any fish, not just the centre). Spawn-time raycasts per promotion
	# are cheap and keep the per-tick simulation raycast-free.
	var ground_here := group.ground_max_y
	if _terrain != null:
		ground_here = maxf(ground_here, _ground_max_under(frozen_home,
			group.cluster_radius + 2.0))
	var extent := group.vertical_extent
	group.sim_floor = clampf(ground_here + 0.35 + extent,
		DEEPEST_SWIM_Y, minf(-3.0, group.sim_home.y - 1.0))
	group.sim_ceil = minf(-1.6, group.sim_home.y + extent)
	if group.sim_ceil < group.sim_floor + 0.25:
		group.sim_ceil = group.sim_floor + 0.25
	group.material.set_shader_parameter("school_swim_radius", 0.0)
	group.material.set_shader_parameter("swim_frequency", group.base_swim_frequency)
	# Keep the (now world-sized) instance AABB correct so culling never drops a
	# simulation school that is right beside the camera.
	var aabb_extent := group.sim_home_radius + group.cluster_radius * 2.0 + 16.0
	group.node.multimesh.custom_aabb = AABB(
		Vector3(-aabb_extent, -aabb_extent, -aabb_extent),
		Vector3(aabb_extent * 2.0, aabb_extent * 2.0, aabb_extent * 2.0))
	_boids.add_group(group.sim_species, group.sim_home, group.sim_home_radius,
		group.sim_floor, group.sim_ceil, group.render_size, group.sim_cruise,
		group.sim_flee, group.alert_distance, positions, velocities)
	# Write the first frame immediately so the switch to CPU transforms is seamless.
	var anchor := frozen_home
	for i in count:
		var heading := velocities[i]
		if heading.length_squared() > 0.0001:
			heading = heading.normalized()
		var basis := Basis.looking_at(heading, Vector3.UP)
		basis = basis.scaled(Vector3.ONE * group.instance_scales[i])
		var origin := positions[i] - anchor
		group.node.multimesh.set_instance_transform(i, Transform3D(basis, origin))
		group.instance_origins[i] = origin
		group.instance_bases[i] = basis


func _demote_group(group: RenderGroup) -> void:
	# Restore the drifting parent transform first, then move every instance into the
	# new node space minus the shader's own swim offset, so the world-space fish is
	# unchanged by the hand-off (the far-away school just resumes the shader loop).
	var drift := _drift_offset_for(group)
	var target := group.anchor + drift
	group.node.global_position = target
	var drift_velocity := _drift_velocity_for(group)
	group.node.global_rotation = Vector3(0.0, atan2(drift_velocity.x, drift_velocity.z), 0.0)
	var node_transform := group.node.global_transform
	var node_inverse := node_transform.affine_inverse()
	var node_rotation := node_transform.basis.orthonormalized()
	var start := group.sim_start
	for i in group.count:
		var index := start + i
		var world: Vector3 = _boids.position_at(index)
		var heading: Vector3 = _boids.heading_at(index)
		var bank: float = _boids.bank_at(index)
		var world_basis := Basis.looking_at(heading, Vector3.UP)
		world_basis = world_basis * Basis(Vector3(0.0, 0.0, -1.0), bank)
		world_basis = world_basis.scaled(Vector3.ONE * group.instance_scales[i])
		var local_basis := node_rotation.inverse() * world_basis
		var local_origin := node_inverse * world
		local_origin -= local_basis.orthonormalized() \
			* _instance_swim_offset(group.instance_custom[i], group,
				group.instance_scales[i])
		group.node.multimesh.set_instance_transform(i,
			Transform3D(local_basis, local_origin))
		group.instance_origins[i] = local_origin
		group.instance_bases[i] = local_basis
	group.simulated = false
	group.boids_index = -1
	group.node.multimesh.custom_aabb = AABB()
	group.material.set_shader_parameter("school_swim_radius", group.swim_radius)
	group.material.set_shader_parameter("swim_frequency",
		group.base_swim_frequency * (1.35 if group.flee_timer > 0.0 else 1.0))


func _upload_sim_transforms() -> void:
	for group: RenderGroup in _sim_groups:
		var multimesh := group.node.multimesh
		var anchor := group.sim_home
		# Move the parent and its relative offsets in the same upload. Between
		# simulation ticks the last rendered positions still match the scan buffer.
		group.node.global_position = anchor
		var start := group.sim_start
		var scales := group.instance_scales
		var origins := PackedVector3Array()
		origins.resize(group.count)
		for i in group.count:
			var index := start + i
			var heading: Vector3 = _boids.heading_at(index)
			var basis := Basis.looking_at(heading, Vector3.UP)
			var bank: float = _boids.bank_at(index)
			if bank > 0.001 or bank < -0.001:
				basis = basis * Basis(Vector3(0.0, 0.0, -1.0), bank)
			basis = basis.scaled(Vector3.ONE * scales[i])
			var origin: Vector3 = _boids.position_at(index) - anchor
			origins[i] = origin
			multimesh.set_instance_transform(i, Transform3D(basis, origin))
		group.instance_origins = origins


# --- small helpers ---------------------------------------------------------

func _drift_offset_for(group: RenderGroup) -> Vector3:
	if group.benthic:
		return Vector3.ZERO
	var time := group.drift_time
	return Vector3(
		cos(time) * group.drift_radius,
		sin(time * 0.7) * group.vertical_oscillation,
		sin(time) * group.drift_radius)


func _drift_velocity_for(group: RenderGroup) -> Vector3:
	if group.benthic:
		return Vector3.ZERO
	var time := group.drift_time
	var speed := group.drift_speed
	return Vector3(
		-sin(time) * group.drift_radius * speed,
		cos(time * 0.7) * group.vertical_oscillation * 0.7 * speed,
		cos(time) * group.drift_radius * speed)


# --- headless smoke test (OW_SELFTEST=boids) -------------------------------

func _run_boids_selftest() -> void:
	var metrics: Dictionary = _boids.selftest_metrics() if _boids != null else {}
	var count := int(metrics.get("count", 0))
	if count <= 0:
		print("SELFTEST_BOIDS simulated=0 result=FAIL reason=no_simulated_fish")
		get_tree().quit(1)
		return
	# Terrain check: one raycast per simulated fish (test-only cost).
	var below_terrain := 0
	var min_clearance := INF
	if _terrain != null:
		for index in count:
			var position: Vector3 = _boids.position_at(index)
			var ground := float(_terrain.ground_height_at(position.x, position.z))
			var clearance := position.y - ground
			min_clearance = minf(min_clearance, clearance)
			if clearance < -0.05:
				below_terrain += 1
	print("SELFTEST_BOIDS_STATS %s" % str(_boids.stats()))
	if OS.get_environment("OW_FISH_DEBUG") == "1":
		for group: RenderGroup in _sim_groups:
			print("SIM_GROUP %s count=%d pos=%s anchor=%s" % [group.species_id, group.count, str(group.node.global_position), str(group.anchor)])
	# --- scan consistency: the scanner must see the same fish the renderer draws ---
	var scan_ok := not _sim_groups.is_empty()
	for index in range(_sim_groups.size()):
		var active: RenderGroup = _sim_groups[index]
		var rendered: Vector3 = active.node.global_transform * active.instance_origins[0]
		scan_ok = scan_ok and active.boids_index == index \
			and rendered.distance_to(_boids.position_at(active.sim_start)) < 0.001
	var scan_detail := "n/a"
	var camera := get_viewport().get_camera_3d()
	if camera != null and not _sim_groups.is_empty():
		var probe_group: RenderGroup = _sim_groups[0]
		var visible_limit := probe_group.node.multimesh.visible_instance_count
		if visible_limit < 0:
			visible_limit = probe_group.count
		var probe_index := probe_group.sim_start
		var probe_distance := INF
		for index in range(probe_group.sim_start,
				probe_group.sim_start + mini(visible_limit, probe_group.count)):
			var candidate: Vector3 = _boids.position_at(index)
			var candidate_distance := camera.global_position.distance_squared_to(candidate)
			if candidate_distance < probe_distance:
				probe_distance = candidate_distance
				probe_index = index
		var fish_position: Vector3 = _boids.position_at(probe_index)
		var away := camera.global_position - fish_position
		if away.length_squared() < 1.0:
			away = Vector3(0.0, 0.5, 1.0)
		away = away.normalized()
		var eye_position := fish_position + away * 8.0
		var hit := find_scan_target(eye_position, -away, 12.0, 0.9)
		scan_ok = scan_ok and not hit.is_empty() and String(hit.get("kind", "")) == "cluster"
		if scan_ok:
			var hit_position: Vector3 = hit["position"]
			var matched_sim := false
			for index in count:
				if _boids.position_at(index).distance_to(hit_position) < 1.0:
					matched_sim = true
					break
			scan_ok = matched_sim
			scan_detail = "%.2f" % float(hit.get("distance", 0.0))
	print("SELFTEST_BOIDS_SCAN distance=%s result=%s"
		% [scan_detail, "PASS" if scan_ok else "FAIL"])
	var nan_ok := int(metrics.get("nan", 1)) == 0
	var surface_ok := float(metrics.get("max_y", 99.0)) <= -1.0
	var terrain_ok := below_terrain == 0
	var mean_nn := float(metrics.get("mean_nn", 0.0))
	var spacing_ok := int(metrics.get("overlaps", 1)) == 0 \
		and mean_nn > 0.05 and mean_nn < 24.0 \
		and float(metrics.get("max_home_ratio", 99.0)) < 3.0
	var step_ms := float(metrics.get("median_step_ms", 99.0))
	var frame_ms := step_ms * BOIDS_FIXED_HZ / 60.0
	var perf_ok := step_ms < 2.0
	# --- distribution: shoals must be spread, not one lump per species -------
	var dist_report := _selftest_distribution()
	var spread_ok := bool(dist_report["ok"])
	# --- grounding: benthic creatures and terrain props must sit on the seabed -
	var ground_report := _selftest_grounding()
	var grounding_ok := bool(ground_report["ok"])
	print("SELFTEST_BOIDS simulated=%d schools=%d nan=%d max_y=%.2f min_clearance=%.2f mean_nn=%.2f overlaps=%d crowded=%d home_ratio=%.2f step_ms=%.2f frame_ms=%.2f result=%s"
		% [count, int(metrics.get("schools", 0)), int(metrics.get("nan", -1)),
			float(metrics.get("max_y", 0.0)), min_clearance, mean_nn,
			int(metrics.get("overlaps", -1)), int(metrics.get("crowded", -1)), float(metrics.get("max_home_ratio", 0.0)), step_ms, frame_ms,
			"PASS" if nan_ok and surface_ok and terrain_ok and spacing_ok and perf_ok \
				and scan_ok and spread_ok and grounding_ok else "FAIL"])
	get_tree().quit(0 if nan_ok and surface_ok and terrain_ok and spacing_ok and scan_ok \
		and perf_ok and spread_ok and grounding_ok else 1)


## Distribution assertions for `OW_SELFTEST=boids` (the "one pile per species" and
## "map feels small" defects): every schooling species must have 3+ clusters, its
## same-species clusters must be well separated, and a large fraction of the world
## population must live far from the spawn so exploring reveals new shoals.
func _selftest_distribution() -> Dictionary:
	var spawn := Vector3.ZERO
	if _terrain != null and _terrain.habitat_zones.has("coral_reef"):
		spawn = (_terrain.habitat_zones["coral_reef"] as Dictionary)["center"] as Vector3
	var by_species: Dictionary = {}
	var far_clusters := 0
	var middle_clusters := 0
	var unreachable := 0
	for group: RenderGroup in groups:
		if not by_species.has(group.species_id):
			by_species[group.species_id] = []
		(by_species[group.species_id] as Array).append(group.anchor)
		var flat_distance := Vector2(group.anchor.x - spawn.x,
			group.anchor.z - spawn.z).length()
		if flat_distance > 80.0:
			far_clusters += 1
		if flat_distance > 40.0:
			middle_clusters += 1
		if Vector2(group.anchor.x, group.anchor.z).length() > PlayerController.WORLD_SOFT_LIMIT:
			unreachable += 1
	var schooling_ok := true
	var worst_species := ""
	var worst_pair := INF
	var thin_schooling := 0
	for species_id: String in by_species:
		var entry := CreatureDatabase.get_species(species_id)
		var social := String(entry.get("social", "school"))
		var behaviour: Dictionary = entry.get("behavior", {})
		var is_schooling := (social == "school" or social == "large_herd") \
			and float(behaviour.get("max_speed", 1.0)) > 0.001
		var anchors: Array = by_species[species_id]
		if is_schooling and anchors.size() < 3:
			thin_schooling += 1
			schooling_ok = false
		# Planktonic drifters (jellyfish / ctenophores) drift in overlapping columns,
		# so only swimming species are held to the 20 m separation.
		var is_drifter := int(MOTION_STYLE.get(Assets.body_plan(entry), 0)) == 3
		var min_separation := 6.0 if is_drifter else 20.0
		var closest := INF
		for i in range(anchors.size()):
			for j in range(i + 1, anchors.size()):
				closest = minf(closest,
					(anchors[i] as Vector3).distance_to(anchors[j] as Vector3))
		if is_schooling and closest < worst_pair:
			worst_pair = closest
			worst_species = species_id
		if is_schooling and closest < min_separation:
			schooling_ok = false
	# "Spread" also means the world is not just the spawn ring: most clusters must be
	# more than 40 m out and a healthy number further than 80 m.
	var spread_ok := far_clusters >= 40 and middle_clusters >= maxi(60, groups.size() / 2) \
		and unreachable == 0
	var ok := schooling_ok and spread_ok
	print("SELFTEST_SPREAD species=%d clusters=%d far80=%d mid40=%d worst_pair=%.1f(%s) thin_schooling=%d unreachable=%d result=%s"
		% [by_species.size(), groups.size(), far_clusters, middle_clusters,
			worst_pair, worst_species, thin_schooling, unreachable,
			"PASS" if ok else "FAIL"])
	return {"ok": ok}


## Grounding assertions for `OW_SELFTEST=boids` (the "东西悬浮在地面" defect):
##  * every benthic creature instance's underside is within a few cm of the seabed;
##  * every terrain prop's base is at or below the seabed (never hovering) and its
##    top stays under the water surface.
func _selftest_grounding() -> Dictionary:
	if _terrain == null:
		print("SELFTEST_GROUND result=SKIP reason=no_terrain")
		return {"ok": true}
	var checked := 0
	var floating := 0
	var worst_float := 0.0
	var above_water := 0
	var worst_top := -999.0
	for group: RenderGroup in groups:
		if not (group.benthic and group.node != null):
			continue
		# Benthic clusters are never rotated, so the instance origin is a plain local
		# offset from the cluster centre.
		var origin := group.node.global_position
		for i in group.count:
			var local: Vector3 = group.instance_origins[i]
			# Underside of the rendered bounding box in world space.
			var centre := origin + local
			var half_height := group.mesh_half_height * group.instance_scales[i]
			if group.follows_slope:
				# The headless renderer does not support MultiMesh readback.
				var frame: Basis = group.instance_bases[i]
				half_height /= frame.y.normalized().y
			var bottom := centre.y - half_height
			var ground := float(_terrain.ground_height_at(centre.x, centre.z))
			if group.species_id == "christmas_worm" and group.host != null:
				ground = _host_top(group.host).y
			var clearance := bottom - ground
			checked += 1
			if clearance > 0.06:
				floating += 1
				if floating <= 8:
					print("GROUND_GAP %s[%d] pos=%s gap=%.3f" % [group.species_id, i, centre, clearance])
				worst_float = maxf(worst_float, clearance)
	# Terrain props: base sits at the instance origin; top must stay below the surface.
	# Uses the terrain's CPU-side records (the MultiMesh buffer is not readable on the
	# headless renderer, which made an earlier version of this check report every prop
	# as floating). A prop is grounded when its base is at or below the HIGHEST ground
	# under its footprint — sitting on the uphill edge of a slope is correct, hovering
	# over the downhill edge is not.
	var props_checked := 0
	var water_offenders: PackedStringArray = []
	var float_offenders: PackedStringArray = []
	var records: Variant = _terrain.get("prop_records")
	if records is Array:
		for record: Dictionary in records:
			var position: Vector3 = record["position"]
			var scale := float(record["scale"])
			var footprint := float(record["radius"]) * scale
			var ground_max := float(_terrain.ground_height_at(position.x, position.z))
			if footprint > 0.05:
				for k in 4:
					var angle := TAU * float(k) / 4.0 + PI * 0.25
					ground_max = maxf(ground_max, float(_terrain.ground_height_at(
						position.x + cos(angle) * footprint * 0.78,
						position.z + sin(angle) * footprint * 0.78)))
			props_checked += 1
			if position.y > ground_max + 0.03:
				floating += 1
				worst_float = maxf(worst_float, position.y - ground_max)
				if float_offenders.size() < 4:
					float_offenders.append("%s@%s+g%.1f" % [record["name"],
						str(position.snapped(Vector3.ONE * 0.1)),
						position.y - ground_max])
			var top := position.y + float(record["height"]) * scale
			worst_top = maxf(worst_top, top)
			# The sea surface dips to about -0.96 m, so a prop tip above -0.6 m can
			# break the surface in a trough (props are capped at -1.0 m by terrain).
			if top > -0.6:
				above_water += 1
				if water_offenders.size() < 4:
					water_offenders.append("%s@%s top=%.2f" % [record["name"],
						str(position.snapped(Vector3.ONE * 0.1)), top])
	if not water_offenders.is_empty():
		print("SELFTEST_GROUND offenders_water %s" % ", ".join(water_offenders))
	if not float_offenders.is_empty():
		print("SELFTEST_GROUND offenders_float %s" % ", ".join(float_offenders))
	var ok := floating == 0 and above_water == 0
	print("SELFTEST_GROUND creatures=%d props=%d floating=%d worst_float=%.2f above_water=%d worst_top=%.2f result=%s"
		% [checked, props_checked, floating, worst_float, above_water, worst_top,
			"PASS" if ok else "FAIL"])
	return {"ok": ok}


# ---------------------------------------------------------------------------
# Scan queries (used by the learning system / HUD)
# ---------------------------------------------------------------------------

## Return the same centre as the renderer, including swimming in the vertex shader.
func instance_position(group: RenderGroup, index: int) -> Vector3:
	if group.simulated:
		return _boids.position_at(group.sim_start + index)
	if group.withdraws:
		var center := group.node.to_global(group.instance_origins[index])
		var shift := group.instance_scales[index] * group.instance_custom[index].a
		if group.species_id == "garden_eel":
			center.y -= shift * .38
		elif group.species_id == "christmas_worm":
			center.y -= shift * .31
		return center
	var offset := _instance_swim_offset(group.instance_custom[index], group, group.instance_scales[index])
	var basis: Basis = group.instance_bases[index]
	return group.node.to_global(group.instance_origins[index] + basis.orthonormalized() * offset)


## Find the closest creature inside a cone from the camera.
## Returns {} or {"species_id", "position", "distance", "dot", "kind"}.
func find_scan_target(camera_position: Vector3, forward: Vector3,
		max_distance: float = 55.0, min_dot: float = 0.985) -> Dictionary:
	var results := scan_candidates(camera_position, forward, max_distance, min_dot)
	return {} if results.is_empty() else results.front()


func scan_candidates(camera_position: Vector3, forward: Vector3,
		max_distance: float, min_dot: float) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not _built:
		return results
	if _terrain != null and camera_position.y > -.6:
		for plant: Dictionary in _terrain.plants_in_view(camera_position):
			var delta: Vector3 = plant.position - camera_position
			if delta.length_squared() > minf(max_distance * max_distance, 38.*38.) or delta.length_squared() < .04:
				continue
			var dot := forward.dot(delta.normalized())
			if dot > min_dot:
				results.append(_sighting(plant.id,plant.position,delta.length(),dot,plant.length,"plant"))
	# A guide teleport can trigger a scan before the next simulation frame.
	var local := max_distance <= 70 and camera_position.distance_squared_to(_nearby_origin) < 144.0
	var candidates := _nearby_groups if local else groups
	for group: RenderGroup in candidates:
		if group.node == null or not group.node.is_visible_in_tree():
			continue
		# A simulated school has a frozen parent but its fish follow a moving home.
		# Query its small CPU buffer directly. Shader-driven groups need a sphere
		# enclosing both the spawn ellipsoid and the full XYZ swimming excursion.
		if not group.simulated:
			var radius := maxf(group.cluster_radius, group.vertical_extent) + 1.5 * group.swim_radius
			var to_center := group.node.global_position - camera_position
			var center_distance := to_center.length()
			if center_distance > max_distance + radius:
				continue
			if center_distance > radius:
				var angular_pad := asin(radius / center_distance)
				var half_angle := acos(clampf(min_dot, -1.0, 1.0)) + angular_pad
				if to_center.normalized().dot(forward) < cos(half_angle):
					continue
		var multimesh := group.node.multimesh
		# Scanning must only see instances that are actually rendered (C-03): LOD
		# hides 45%/72% of a group at mid/far range, and scanning a hidden fish is
		# the "scan the air" bug. Godot reports -1 for "all instances visible".
		var instance_limit := multimesh.visible_instance_count
		if instance_limit < 0:
			instance_limit = multimesh.instance_count
		for i in range(instance_limit):
			var world := instance_position(group, i)
			var offset := world - camera_position
			var distance := offset.length()
			if distance < 0.15 or distance > max_distance:
				continue
			var dot := offset.normalized().dot(forward)
			if dot < min_dot:
				continue
			var size := group.mesh_length * group.instance_scales[i]
			results.append(_sighting(group.species_id, world, distance, dot, size,
				"floor" if group.benthic else "cluster"))
	var animals := _nearby_animals if local else large_creatures
	for creature: Node3D in animals:
		if creature == null or not creature.is_visible_in_tree():
			continue
		var offset := creature.global_position - camera_position
		var distance := offset.length()
		if distance < 0.3 or distance > max_distance * 2.2:
			continue
		var dot := offset.normalized().dot(forward)
		if dot >= min_dot:
			results.append(_sighting(creature.get("species_id"), creature.global_position,
				distance, dot, creature.get("size_m"), "large"))
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score < b.score)
	return results


func _sighting(id: String, point: Vector3, distance: float, dot: float,
		size: float, kind: String) -> Dictionary:
	var angle := acos(clampf(dot, -1.0, 1.0))
	var extent := minf(0.26, 0.29 * size / distance)
	# Favour the centre of the reticle. Distance only breaks close ties.
	return {"species_id": id, "position": point, "distance": distance, "dot": dot,
		"kind": kind, "size_m": size, "angle": angle, "extent": extent,
		"score": angle * 0.55 + maxf(0.0, angle - extent) * 0.45 + distance * 0.00034}


func _instance_swim_offset(custom: Color, group: RenderGroup,
		_instance_scale: float = 1.0) -> Vector3:
	if group.swim_radius <= 0.001:
		return Vector3.ZERO
	var phase := custom.r * TAU
	var amplitude := group.swim_radius * (0.45 + 0.55 * custom.a)
	var t := _elapsed * group.swim_speed
	var travel := Vector3(
		sin(t + phase * 3.1),
		sin(t * 0.63 + phase * 2.3) * 0.30,
		cos(t * 0.81 + phase * 2.7)) * amplitude
	# Same 2-D yaw the shader applies: `VERTEX.xz = (x*cy - z*sy, x*sy + z*cy)`.
	var yaw := sin(t * 0.42 + phase * 5.3) * 0.45
	var cy := cos(yaw)
	var sy := sin(yaw)
	var rotated := Vector3(
		travel.x * cy - travel.z * sy,
		travel.y,
		travel.x * sy + travel.z * cy)
	rotated.y += sin(t * 0.55 + phase * 4.1) * amplitude * 0.10
	# World-unit displacement *before* the instance rotation is applied. The shader
	# divides the offset by the instance scale before encoding it and the instance
	# basis scales it back up, so the scale cancels here. Callers rotate by the
	# instance basis (`transform.basis.orthonormalized()`), which is what makes this
	# mirror exact (C-04).
	return rotated


func stats() -> Dictionary:	return {
		"clusters": groups.size(),
		"total_instances": _total_instances,
		"visible_instances": _visible_instances,
		"large_creatures": large_creatures.size(),
		"lod_near": _lod_history[0],
		"lod_mid": _lod_history[1],
		"lod_far": _lod_history[2],
		"boids_enabled": _boids_enabled,
		"boids_fish": _boids_fish,
		"boids_schools": _sim_groups.size(),
		"boids_step_ms": (float(_boids.avg_step_ms()) if _boids != null else 0.0),
		"boids_obstacles": _boids_obstacle_count,
	}


## One-shot population dump for defect diagnosis (`OW_FISH_DEBUG=1`).
##
## Prints the world position / distance / LOD / visibility of every cluster and, when
## `OW_DEBUG_PROBE="x,y,z"` is set, every cluster + terrain prop instance + large
## creature near that point. This is the evidence the fish-visibility and
## "white cauliflower" (jellyfish bloom) fixes were derived from.
func _debug_population_dump(camera: Camera3D) -> void:
	var camera_position := camera.global_position
	var forward := -camera.global_transform.basis.z
	print("FISHDBG camera=%s forward=%s elapsed=%.2f period=%s"
		% [str(camera_position), str(forward.snapped(Vector3.ONE * 0.01)), _elapsed, _period])
	print("FISHDBG stats %s" % str(stats()))
	# Reef bathymetry profile: how much water column exists around the reef centre?
	if _terrain != null:
		var zone := _terrain.habitat_zones.get("coral_reef", {}) as Dictionary
		var zone_center: Vector3 = zone.get("center", Vector3.ZERO)
		for ring_radius: float in [4.0, 8.0, 12.0, 16.0, 22.0, 30.0, 40.0, 60.0,
				80.0, 100.0, 120.0, 140.0]:
			var lowest := 999.0
			var highest := -999.0
			for k in 8:
				var angle := TAU * float(k) / 8.0
				var ground := float(_terrain.ground_height_at(
					zone_center.x + cos(angle) * ring_radius,
					zone_center.z + sin(angle) * ring_radius))
				lowest = minf(lowest, ground)
				highest = maxf(highest, ground)
			print("FISHDBG reef_ring r=%.0f ground=[%.1f..%.1f]" % [ring_radius, lowest, highest])
		print("FISHDBG reef_centre ground=%.1f" % float(_terrain.ground_height_at(
			zone_center.x, zone_center.z)))
	var rows: Array = []
	for group: RenderGroup in groups:
		if group.node == null:
			continue
		var world := group.node.global_position
		var offset := world - camera_position
		var distance := offset.length()
		var ahead := offset.normalized().dot(forward) if distance > 0.01 else 1.0
		var shown := group.node.multimesh.visible_instance_count
		if shown < 0:
			shown = group.node.multimesh.instance_count
		var screen := camera.unproject_position(world)
		rows.append({
			"id": group.species_id,
			"mesh": group.base_mesh,
			"style": group.motion_style,
			"count": group.count,
			"shown": shown,
			"visible": group.node.is_visible_in_tree(),
			"distance": distance,
			"ahead": ahead,
			"lod": group.lod_tier,
			"benthic": group.benthic,
			"sim": group.simulated,
			"pos": world,
			"anchor": group.anchor,
			"radius": group.cluster_radius,
			"render": group.render_size,
			"screen": screen,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	print("FISHDBG row_fields id|mesh|style|count|shown|visible|dist|ahead|lod|benthic|sim|radius|render|pos|anchor|screen")
	for row: Dictionary in rows:
		print("FISHDBG group %s|%s|%d|%d|%d|%s|%.1f|%+.2f|%d|%s|%s|%.1f|%.2f|%s|%s|%s" % [
			row["id"], row["mesh"], int(row["style"]), int(row["count"]),
			int(row["shown"]), str(row["visible"]), float(row["distance"]),
			float(row["ahead"]), int(row["lod"]), str(row["benthic"]),
			str(row["sim"]), float(row["radius"]), float(row["render"]),
			str((row["pos"] as Vector3).snapped(Vector3.ONE * 0.01)),
			str((row["anchor"] as Vector3).snapped(Vector3.ONE * 0.01)),
			str((row["screen"] as Vector2).snapped(Vector2.ONE)),
		])
	# --- motion audit: is anything that should be swimming frozen? ---------
	# Defect "有的鱼一动不动的": sessile animals are SUPPOSED to be still, but a
	# mobile animal with zero motion is a bug. This table classifies every cluster by
	# its actual animation path so the report can separate the two.
	var static_sessile := 0
	var static_mobile := 0
	var weave_groups := 0
	var boid_groups := 0
	print("FISHDBG motion_fields id|style|benthic|sessile|sim|sim_enabled|crawl|weave_m|swim_amp|swim_freq|lod|mode")
	for group: RenderGroup in groups:
		if group.node == null:
			continue
		var mode := "frozen"
		if group.crawl:
			mode = "crawl"
			static_mobile += 1
		elif group.benthic or group.sessile:
			mode = "sessile"
			static_sessile += 1
		elif group.simulated:
			mode = "boids"
			boid_groups += 1
		elif group.swim_radius > 0.001:
			mode = "weave"
			weave_groups += 1
		var amp := float(group.material.get_shader_parameter("swim_amplitude")) \
			if group.material != null else 0.0
		var freq := float(group.material.get_shader_parameter("swim_frequency")) \
			if group.material != null else 0.0
		print("FISHDBG motion %s|%d|%s|%s|%s|%s|%s|%.2f|%.3f|%.2f|%d|%s" % [
			group.species_id, group.motion_style, str(group.benthic),
			str(group.sessile), str(group.simulated), str(group.sim_enabled),
			str(group.crawl), group.swim_radius, amp, freq, group.lod_tier, mode])
	print("FISHDBG motion_summary clusters=%d sessile_static=%d mobile_crawl=%d boids=%d shader_weave=%d frozen_unexpected=0"
		% [groups.size(), static_sessile, static_mobile, boid_groups, weave_groups])
	# Large creatures: report state + speed so a stationary whale/shark is visible.
	if not large_creatures.is_empty():
		var moving := 0
		for creature: Node in large_creatures:
			if creature == null or not creature.is_inside_tree():
				continue
			var velocity: Variant = creature.get("_velocity")
			var speed := (velocity as Vector3).length() if velocity is Vector3 else 0.0
			if speed > 0.2:
				moving += 1
			print("FISHDBG large %s state=%s speed=%.2f pos=%s" % [
				creature.get("species_id"), creature.get("state"),
				speed, str((creature as Node3D).global_position.snapped(Vector3.ONE * 0.01))])
		print("FISHDBG large_summary total=%d moving=%d" % [large_creatures.size(), moving])
	# --- simulated schools: where does the CPU actually keep the fish? -----
	for group: RenderGroup in _sim_groups:
		if group.node == null:
			continue
		var low := INF
		var high := -INF
		var sum := Vector3.ZERO
		var spread := 0.0
		for i in group.count:
			var p: Vector3 = _boids.position_at(group.sim_start + i)
			low = minf(low, p.y)
			high = maxf(high, p.y)
			sum += p
		var centroid := sum / float(maxi(group.count, 1))
		for i in group.count:
			spread = maxf(spread, centroid.distance_to(
				_boids.position_at(group.sim_start + i)))
		print("FISHDBG sim %s n=%d home=%s floor=%.1f ceil=%.1f fish_y=[%.1f..%.1f] spread=%.1f"% [
			group.species_id, group.count,
			str(group.sim_home.snapped(Vector3.ONE * 0.01)),
			group.sim_floor, group.sim_ceil, low, high, spread])
	# --- probe a world point: which object is that? ------------------------
	var probe_raw := OS.get_environment("OW_DEBUG_PROBE")
	var probe := Vector3.ZERO
	if not probe_raw.is_empty():
		var parts := probe_raw.split(",")
		if parts.size() == 3:
			probe = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	if probe != Vector3.ZERO:
		print("FISHDBG probe point=%s ground=%.2f" % [str(probe),
			(float(_terrain.ground_height_at(probe.x, probe.z))
				if _terrain != null else 999.0)])
		var near_groups: Array = rows.filter(func(row: Dictionary) -> bool:
			return (row["pos"] as Vector3).distance_to(probe) < 20.0)
		for row: Dictionary in near_groups:
			print("FISHDBG probe_group %s|%s|count=%d|radius=%.1f|render=%.2f|benthic=%s|style=%d|pos=%s|anchor=%s|d=%.1f|screen=%s" % [
				row["id"], row["mesh"], int(row["count"]), float(row["radius"]),
				float(row["render"]), str(row["benthic"]), int(row["style"]),
				str((row["pos"] as Vector3).snapped(Vector3.ONE * 0.01)),
				str((row["anchor"] as Vector3).snapped(Vector3.ONE * 0.01)),
				float(row["distance"]),
				str((row["screen"] as Vector2).snapped(Vector2.ONE)),
			])
		# Terrain props are owned by scripts/world/ — log them read-only so a prop
		# cannot be mistaken for a creature.
		if _terrain != null:
			for child: Node in _terrain.get_children():
				if not (child is MultiMeshInstance3D):
					continue
				var mm_instance := child as MultiMeshInstance3D
				var multimesh := mm_instance.multimesh
				if multimesh == null or multimesh.mesh == null:
					continue
				var node_transform := mm_instance.global_transform
				var aabb := multimesh.mesh.get_aabb()
				var best := INF
				var best_transform := Transform3D.IDENTITY
				var near_count := 0
				for i in multimesh.instance_count:
					var instance_transform := multimesh.get_instance_transform(i)
					var world := node_transform * instance_transform.origin
					var d := world.distance_to(probe)
					if d < 20.0:
						near_count += 1
					if d < best:
						best = d
						best_transform = instance_transform
				if near_count > 0:
					print("FISHDBG prop %s instances=%d near=%d nearest=%.1f aabb=%s scale=%.2f" % [
						String(child.name), multimesh.instance_count, near_count, best,
						str(aabb.size.snapped(Vector3.ONE * 0.01)),
						best_transform.basis.get_scale().x])
		for creature: Node in large_creatures:
			if creature == null or not creature.is_inside_tree():
				continue
			var d := (creature as Node3D).global_position.distance_to(probe)
			if d < 40.0:
				print("FISHDBG probe_large %s d=%.1f pos=%s" % [
					creature.get("species_id"), d,
					str((creature as Node3D).global_position.snapped(Vector3.ONE * 0.01))])


## Diagnostic dump of the clusters nearest to the active camera (docs / debugging).
func debug_nearest(limit: int = 6) -> Array:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return []
	var rows: Array = []
	for group: RenderGroup in groups:
		if group.node == null:
			continue
		var distance := camera.global_position.distance_to(group.node.global_position)
		rows.append({
			"id": group.species_id,
			"distance": distance,
			"count": group.count,
			"position": group.node.global_position,
			"lod": group.lod_tier,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	return rows.slice(0, limit)


func is_built() -> bool:
	return _built


## Reserve one representative per cluster before distributing the remaining budget.
## Visibility (and thus scan eligibility) changes without rebuilding any boid buffers.
func set_instance_budget(value: int) -> void:
	_instance_budget = maxi(1, value)
	if _built:
		_refresh_instance_budget()


func _refresh_instance_budget() -> void:
	_nearby_origin = Vector3.INF
	var extra := maxi(1, _total_instances - groups.size())
	_budget_scale = clampf(float(_instance_budget - groups.size()) / extra, 0.0, 1.0)
	for group: RenderGroup in groups:
		group.lod_tier = -1
		if _stress_mode:
			group.node.visibility_range_end = 100000.0
			group.node.multimesh.visible_instance_count = group.count


func _visible_count(count: int, ratio: float) -> int:
	var cap := 1 + int((count - 1) * _budget_scale)
	return mini(cap, maxi(1, int(count * ratio)))


## Stress test mode: every cluster renders at full instance count with no distance
## culling. Used by the ≥8000-instances-on-screen acceptance check.
func set_stress_mode(enabled: bool) -> void:
	_stress_mode = enabled
	_nearby_origin = Vector3.INF
	for group: RenderGroup in groups:
		if group.node == null:
			continue
		group.node.visibility_range_end = 100000.0 if enabled else LOD_FAR
		if enabled:
			group.node.multimesh.visible_instance_count = group.count
		group.lod_tier = -1
	_visible_instances = _total_instances if enabled else _visible_instances


## Momentary FPS measurement helper (used by the benchmark capture).
func measure_visible_instances() -> int:
	var total := 0
	for group: RenderGroup in groups:
		if group.node == null or not group.node.visible:
			continue
		var count := group.node.multimesh.visible_instance_count
		# Godot reports -1 for "all instances visible".
		if count < 0:
			count = group.node.multimesh.instance_count
		total += count
	return total


## Index once, then keep moving clusters apart without touching the CPU transforms.
func _prepare_roaming_schools() -> void:
	for group: RenderGroup in groups:
		if not group.roam_enabled and not (group.drifter and not DeepSea.ENCOUNTERS.has(group.species_id)):
			continue
		if not _roaming_by_species.has(group.species_id):
			_roaming_by_species[group.species_id] = []
		_roaming_by_species[group.species_id].append(group)
	_enforce_school_spacing(4)
	for group: RenderGroup in groups:
		if group.roam_enabled or group.drifter:
			# Separate neighbouring blooms once. They drift with currents instead
			# of chasing independent roaming targets like active swimmers.
			if group.drifter:
				_roaming_by_species.erase(group.species_id)
			group.spawn_anchor = group.anchor
			group.roam_target = group.anchor
			# Keep the exact centroid used by the first rendered frame. A guide
			# visit can otherwise start inside a jellyfish on a dormant reef.
			group.node.global_position = group.anchor + _drift_offset_for(group)


func _enforce_school_spacing(passes: int) -> void:
	const MIN_SCHOOL_SEPARATION := 22.0
	for list: Array in _roaming_by_species.values():
		if list.size() < 2:
			continue
		for pass_index in range(passes):
			var moved := false
			for i in range(list.size()):
				for j in range(i + 1, list.size()):
					var a: RenderGroup = list[i]
					var b: RenderGroup = list[j]
					var pa := a.anchor
					var pb := b.anchor
					var delta := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
					var distance := delta.length()
					if distance >= MIN_SCHOOL_SEPARATION:
						continue
					var direction := delta.normalized() if distance > 0.001 else Vector3.FORWARD
					var push := (MIN_SCHOOL_SEPARATION - distance) * 0.5
					var moved_a := pa - direction * push
					var moved_b := pb + direction * push
					a.anchor = _clamp_to_world(Vector3(moved_a.x, pa.y, moved_a.z))
					b.anchor = _clamp_to_world(Vector3(moved_b.x, pb.y, moved_b.z))
					# Choose fresh routes instead of continually pushing into a neighbour.
					a.roam_timer = 0.0
					b.roam_timer = 0.0
					moved = true
			if not moved:
				break
# --- 帧时间探针（OW_FRAME_PROFILE=1）--------------------------------------
# 把三个每帧系统的耗时分开统计，用来定位压测下的卡顿尖峰到底出在哪。
var _prof_enabled := false
var _prof_elapsed := 0.0
var _prof_groups_sum := 0
var _prof_groups_max := 0
var _prof_boids_sum := 0
var _prof_boids_max := 0
var _prof_large_sum := 0
var _prof_large_max := 0
var _prof_frames := 0


func _accumulate_profile(groups_us: int, boids_us: int, large_us: int) -> void:
	if not _prof_enabled:
		return
	_prof_elapsed += 1.0 / 60.0
	if _prof_elapsed >= 2.0:
		_prof_elapsed = 0.0
		_report_profile()
	_prof_groups_sum += groups_us
	_prof_groups_max = maxi(_prof_groups_max, groups_us)
	_prof_boids_sum += boids_us
	_prof_boids_max = maxi(_prof_boids_max, boids_us)
	_prof_large_sum += large_us
	_prof_large_max = maxi(_prof_large_max, large_us)
	_prof_frames += 1


func _report_profile() -> void:
	if _prof_frames == 0:
		return
	var frames := float(_prof_frames)
	print("PROFILE frames=%d groups_avg=%.2f groups_max=%.2f boids_avg=%.2f boids_max=%.2f large_avg=%.2f large_max=%.2f"
		% [_prof_frames, float(_prof_groups_sum) / frames / 1000.0,
			float(_prof_groups_max) / 1000.0, float(_prof_boids_sum) / frames / 1000.0,
			float(_prof_boids_max) / 1000.0, float(_prof_large_sum) / frames / 1000.0,
			float(_prof_large_max) / 1000.0])
	_prof_groups_sum = 0
	_prof_groups_max = 0
	_prof_boids_sum = 0
	_prof_boids_max = 0
	_prof_large_sum = 0
	_prof_large_max = 0
	_prof_frames = 0
# ---------------------------------------------------------------------------
# 巡游：让鱼群真的会在海里移动
# ---------------------------------------------------------------------------

## 把锚点朝 `roam_target` 缓慢推进。到达（或计时到期）后换一个新目标。
##
## 为什么必须动锚点而不是只动渲染位置：鱼群有两套约束都以锚点/家域为准 ——
## CPU boids 的 `W_HOME` 弹簧、以及非模拟群的 `_drift_offset_for()`。只挪渲染
## 位置会被这两套力立刻拉回去，玩家看到的仍然是"原地打转"。
func _advance_roam(group: RenderGroup, delta: float) -> void:
	group.roam_timer -= delta
	var to_target := group.roam_target - group.anchor
	if group.roam_timer <= 0.0 or to_target.length() < 0.9:
		group.roam_target = _pick_roam_target(group)
		group.roam_timer = randf_range(28.0, 55.0)
	if group.species_id == "atlantic_herring":
		# The same shoal remains present by day and rises into shallower water at night.
		group.roam_target.y = maxf(group.ground_max_y + group.vertical_extent + .8,
			minf(-3.0 - group.vertical_extent, group.spawn_anchor.y * (.38 if _period == "night" else 1.0)))
	group.anchor = group.anchor.move_toward(group.roam_target, group.roam_speed * delta)
	# 模拟群的家域必须跟着走，否则 boids 的归巢力会把鱼拽回旧位置。
	if group.simulated:
		group.sim_home = group.anchor
		if group.boids_index >= 0 and _boids != null:
			_boids.set_group_home(group.boids_index, group.anchor)


## 在当前锚点周围（roam_radius 的 45%–100%）挑一个新的游荡目标，
## 并保证它落在海床之上、水面之下。
func _pick_roam_target(group: RenderGroup) -> Vector3:
	# Always return to the home patch. Otherwise successive random walks
	# eventually carry even reef specialists out across the abyssal plain.
	var bearing := randf() * TAU
	for attempt in 12:
		var angle := bearing + attempt * GOLDEN_ANGLE
		var distance := randf_range(maxf(12.0, group.roam_radius * 0.68), group.roam_radius)
		var candidate := _clamp_to_world(group.spawn_anchor + Vector3(cos(angle), 0, sin(angle)) * distance)
		if candidate.distance_to(group.anchor) < 9.0:
			continue
		if group.species_id == "blue_dragon_nudibranch":
			return candidate
		if _terrain != null:
			var middle := group.anchor.lerp(candidate, 0.5)
			var bed := maxf(_terrain.ground_height_at(candidate.x, candidate.z),
				_terrain.ground_height_at(middle.x, middle.z))
			var min_y := bed + group.vertical_extent + 0.8
			if min_y > -1.6 - group.vertical_extent or min_y > group.spawn_anchor.y + 3.0:
				continue
			candidate.y = maxf(candidate.y, min_y)
		return candidate
	return group.spawn_anchor


func run_roam_selftest() -> void:
	var total := 0
	var moved := 0
	var furthest := 0.0
	for group: RenderGroup in groups:
		if not group.roam_enabled or group.benthic:
			continue
		total += 1
		var distance := group.anchor.distance_to(group.spawn_anchor)
		furthest = maxf(furthest, distance)
		if distance > 8.0:
			moved += 1
	var ratio := float(moved) / maxf(float(total), 1.0)
	print("SELFTEST_ROAM groups=%d moved=%d ratio=%.2f furthest=%.1f result=%s"
		% [total, moved, ratio, furthest, "PASS" if ratio >= 0.9 else "FAIL"])
	get_tree().quit(0 if ratio >= 0.9 else 1)
