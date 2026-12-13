extends RefCounted
## Reynolds boids simulation for the fish schools near the camera.
##
## Distant schools use shader animation. Simulated schools aggregate grid
## cells for cohesion and alignment and use smaller buckets for separation.
## Steering reads the previous positions and velocities and writes the next
## frame into a second set of buffers.

const FIXED_HZ := 25.0
## Steering runs at a fixed 25 Hz; the manager accumulates render delta.
const FIXED_DT := 1.0 / FIXED_HZ
const MAX_STEPS_PER_FRAME := 2
const REBUILD_EVERY := 8
## Apply positional correction on alternate ticks.
const SEPARATION_EVERY := 2

# --- Reynolds rule weights (m/s^2) ----------------------------------------
const W_SEPARATION := 11.0
## Soft personal-space push (2.6x the hard radius). Hard separation alone lets a
## school pack down to the hard radius because there is no force between 1x and 2.6x
## body length, which made 200-fish shoals collapse into a ball of scales.
const W_SEPARATION_SOFT := 0.9
const W_ALIGNMENT := 1.7
const W_COHESION := 0.9
const COHESION_DEAD_ZONE := 0.9
const COHESION_CAP := 2.4
const W_HOME := 1.9
const HOME_CAP := 4.5
const W_HOME_VERTICAL := 1.0
## Extra spring beyond 1.6x the home radius; keeps runaway (scared) fish inside the habitat.
const W_HOME_LEASH := 0.8
const W_WANDER := 0.30
const W_THREAT_PLAYER := 3.5
const W_THREAT_PREDATOR := 10.0
const W_OBSTACLE := 10.0
const W_GROUP_SEPARATION := 1.6

# --- vertical envelope ----------------------------------------------------
## Hard ceiling for a simulated fish centre. The renderer keeps whole shoals below
## the waves; a centre above -2 m pokes through the first swell.
const SURFACE_Y := -2.0
const FLOOR_CLEARANCE := 0.45

# --- body orientation -----------------------------------------------------
const MAX_BANK := 0.62            # radians, about 35 degrees
const BANK_GAIN := 0.42           # roll per rad/s of turn rate
const BANK_RESPONSE := 8.0        # 1/s

# --- neighbour / obstacle grid -------------------------------------------
const NEIGHBOUR_BODY_FACTOR := 8.0   # in body lengths
const MIN_NEIGHBOUR_RADIUS := 2.6    # metres
const MAX_NEIGHBOUR_RADIUS := 7.0
const SEPARATION_BODY_FACTOR := 1.15
const SEPARATION_SOFT_FACTOR := 2.6
const MIN_SEPARATION_SOFT := 0.6
const MIN_SEPARATION_RADIUS := 0.22
const MAX_SEPARATION_RADIUS := 2.2
const OBSTACLE_CELL := 8.0
const MAX_CELLS_PER_GROUP := 8192

const MAX_OBSTACLE_NEIGHBOURS := 3
const MAX_GROUP_NEIGHBOURS := 3

# --- per-school state -----------------------------------------------------
var _g_start := PackedInt32Array()
var _g_count := PackedInt32Array()
var _g_species := PackedInt32Array()
var _g_home := PackedVector3Array()
var _g_home_radius := PackedFloat32Array()
var _g_floor := PackedFloat32Array()
var _g_ceil := PackedFloat32Array()
var _g_sep := PackedFloat32Array()
var _g_sep_soft := PackedFloat32Array()
var _g_obs_range := PackedFloat32Array()
var _g_flee := PackedFloat32Array()
var _g_max_speed := PackedFloat32Array()
var _g_min_speed := PackedFloat32Array()
var _g_alert := PackedFloat32Array()
var _g_cell := PackedFloat32Array()
var _g_centroid := PackedVector3Array()
var _g_agg_count: Array = []               # PackedInt32Array per school
var _g_agg_px: Array = []
var _g_agg_py: Array = []
var _g_agg_pz: Array = []
var _g_agg_vx: Array = []
var _g_agg_vy: Array = []
var _g_agg_vz: Array = []
var _g_nb_count: Array = []                # 3x3x3 aggregate count, per cell
var _g_nb_px: Array = []
var _g_nb_py: Array = []
var _g_nb_pz: Array = []
var _g_nb_vx: Array = []
var _g_nb_vy: Array = []
var _g_nb_vz: Array = []
var _g_cell_start: Array = []              # PackedInt32Array, cells+1 entries
var _g_items: Array = []                   # PackedInt32Array of agent indices
var _g_occupied: Array = []                # PackedInt32Array of cell ids
var _g_group_nb: Array = []                # PackedInt32Array of other-school ids
## Predator positions near each school (per-fish loops only see these few).
var _g_pred_near: Array = []
## Packed bucket indices for the fine and soft separation grids.
const FACE_OFFSETS := [1 << 28, 1 << 14, 1]
var _g_fine_values: Array = []
## Coarse personal-space grid (cell = soft separation radius), rebuilt on each hash
## rebuild; the soft force is refreshed there instead of every tick to stay cheap.
var _g_soft_values: Array = []
var _g_pairs: Array = []
## Bucket-index pairs for the coarse soft-separation grid.
var _g_soft_pairs: Array = []

# --- per-agent state ------------------------------------------------------
var _pos := PackedVector3Array()
var _pos_next := PackedVector3Array()
var _vel := PackedVector3Array()
var _vel_next := PackedVector3Array()
var _heading := PackedVector3Array()
var _bank := PackedFloat32Array()
var _sep_force := PackedVector3Array()
## Slow wander force, precomputed on each hash rebuild (saves 3 trig calls per fish/tick).
var _wander_force := PackedVector3Array()
## Home-range + vertical-band force, refreshed on each rebuild (slowly varying).
var _home_force := PackedVector3Array()
## Cohesion cell of each agent, cached on rebuild to skip the index division every tick.
var _cell_id := PackedInt32Array()
## Obstacle + cross-species + personal-space forces, refreshed on every hash rebuild.
var _extra_force := PackedVector3Array()
var _phase := PackedFloat32Array()

# --- static obstacles (reef props + wrecks) -------------------------------
var _obs_px := PackedFloat32Array()
var _obs_py := PackedFloat32Array()
var _obs_pz := PackedFloat32Array()
var _obs_r := PackedFloat32Array()
var _obs_grid: Dictionary = {}              # int cell key -> PackedInt32Array

# --- threats --------------------------------------------------------------
var _player_pos := Vector3(0.0, -10.0, 0.0)
var _predator_pos := PackedVector3Array()

# --- timing / diagnostics -------------------------------------------------
var _count := 0
var _groups := 0
var _tick_acc := 0.0
var _tick_index := 0
var _sim_time := 0.0
var _last_step_ms := 0.0
var _avg_step_ms := 0.0
var _step_samples := 0
var _steps_total := 0
var _rebuilds_total := 0
var _dbg_rebuild_ms := 0.0
var _dbg_obs_ms := 0.0
var _dbg_sep_ms := 0.0
var _dbg_steer_ms := 0.0
var _dbg_fine_ms := 0.0
var _dbg_sort_ms := 0.0
## Ring buffer of the most recent step costs; the self-test asserts on the median
## so a busy desktop (or another Godot instance) cannot fake a failure.
var _recent_step := PackedFloat32Array()
var _recent_index := 0


# ---------------------------------------------------------------------------
# Population setup
# ---------------------------------------------------------------------------

func clear() -> void:
	_g_start.resize(0)
	_g_count.resize(0)
	_g_species.resize(0)
	_g_home.resize(0)
	_g_home_radius.resize(0)
	_g_floor.resize(0)
	_g_ceil.resize(0)
	_g_sep.resize(0)
	_g_sep_soft.resize(0)
	_g_obs_range.resize(0)
	_g_flee.resize(0)
	_g_max_speed.resize(0)
	_g_min_speed.resize(0)
	_g_alert.resize(0)
	_g_cell.resize(0)
	_g_centroid.resize(0)
	_g_agg_count.clear()
	_g_agg_px.clear()
	_g_agg_py.clear()
	_g_agg_pz.clear()
	_g_agg_vx.clear()
	_g_agg_vy.clear()
	_g_agg_vz.clear()
	_g_nb_count.clear()
	_g_nb_px.clear()
	_g_nb_py.clear()
	_g_nb_pz.clear()
	_g_nb_vx.clear()
	_g_nb_vy.clear()
	_g_nb_vz.clear()
	_g_cell_start.clear()
	_g_items.clear()
	_g_occupied.clear()
	_g_fine_values.clear()
	_g_soft_values.clear()
	_g_pairs.clear()
	_g_soft_pairs.clear()
	_g_group_nb.clear()
	_g_pred_near.clear()
	_pos.resize(0)
	_pos_next.resize(0)
	_vel.resize(0)
	_vel_next.resize(0)
	_heading.resize(0)
	_bank.resize(0)
	_sep_force.resize(0)
	_wander_force.resize(0)
	_home_force.resize(0)
	_cell_id.resize(0)
	_extra_force.resize(0)
	_phase.resize(0)
	_count = 0
	_groups = 0
	_tick_acc = 0.0
	_tick_index = 0
	_avg_step_ms = 0.0
	_step_samples = 0


## Append one school. `positions` / `velocities` are world-space, one entry per
## rendered instance of that school. `floor_y` is the local seabed height, so the
## simulation can clamp the school above the terrain without a per-fish raycast.
func add_group(species: int, home: Vector3, home_radius: float, floor_y: float,
		ceiling_y: float, body_length: float, cruise_speed: float, flee_speed: float,
		alert_radius: float, positions: PackedVector3Array,
		velocities: PackedVector3Array) -> void:
	var count := positions.size()
	if count <= 0:
		return
	var body := clampf(body_length, 0.08, 8.0)
	var sep := clampf(body * SEPARATION_BODY_FACTOR, MIN_SEPARATION_RADIUS,
		MAX_SEPARATION_RADIUS)
	var cell := clampf(body * NEIGHBOUR_BODY_FACTOR, MIN_NEIGHBOUR_RADIUS,
		MAX_NEIGHBOUR_RADIUS)
	var cruise := clampf(cruise_speed, 0.22, 3.0)
	var flee := clampf(flee_speed, cruise * 1.25, 5.0)
	var alert := clampf(alert_radius, 1.0, 18.0)
	_g_start.append(_count)
	_g_count.append(count)
	_g_species.append(species)
	_g_home.append(home)
	_g_home_radius.append(maxf(home_radius, 2.0))
	_g_floor.append(minf(floor_y, ceiling_y - 1.0))
	_g_ceil.append(minf(ceiling_y, SURFACE_Y))
	_g_sep.append(sep)
	_g_sep_soft.append(maxf(sep * SEPARATION_SOFT_FACTOR, MIN_SEPARATION_SOFT))
	_g_obs_range.append(clampf(body * 3.0, 0.9, 3.6))
	_g_flee.append(flee)
	_g_max_speed.append(cruise)
	_g_min_speed.append(cruise * 0.30)
	_g_alert.append(alert)
	_g_cell.append(cell)
	_g_centroid.append(home)
	_g_agg_count.append(PackedInt32Array())
	_g_agg_px.append(PackedFloat32Array())
	_g_agg_py.append(PackedFloat32Array())
	_g_agg_pz.append(PackedFloat32Array())
	_g_agg_vx.append(PackedFloat32Array())
	_g_agg_vy.append(PackedFloat32Array())
	_g_agg_vz.append(PackedFloat32Array())
	_g_nb_count.append(PackedInt32Array())
	_g_nb_px.append(PackedFloat32Array())
	_g_nb_py.append(PackedFloat32Array())
	_g_nb_pz.append(PackedFloat32Array())
	_g_nb_vx.append(PackedFloat32Array())
	_g_nb_vy.append(PackedFloat32Array())
	_g_nb_vz.append(PackedFloat32Array())
	_g_cell_start.append(PackedInt32Array())
	_g_items.append(PackedInt32Array())
	_g_occupied.append(PackedInt32Array())
	_g_fine_values.append([])
	_g_soft_values.append([])
	_g_pairs.append(PackedInt32Array())
	_g_soft_pairs.append(PackedInt32Array())
	_g_group_nb.append(PackedInt32Array())
	_g_pred_near.append(PackedVector3Array())
	var start := _count
	_pos.append_array(positions)
	_pos_next.append_array(positions)
	_vel.append_array(velocities)
	_vel_next.append_array(velocities)
	_count += count
	_heading.resize(_count)
	_bank.resize(_count)
	_phase.resize(_count)
	for i in range(start, start + count):
		var v := velocities[i - start]
		var h := Vector3(0.0, 0.0, 1.0)
		if v.length_squared() > 0.0001:
			h = v.normalized()
		_heading[i] = h
		_bank[i] = 0.0
		_phase[i] = float(i) * 2.399963


## Finish a population rebuild and build the first hashes.
func commit() -> void:
	_groups = _g_start.size()
	_tick_index = 0
	for g in _groups:
		_g_pred_near[g] = PackedVector3Array()
	_tick_acc = 0.0
	if _groups <= 0 or _count <= 0:
		_count = 0
		_groups = 0
		return
	_sep_force.resize(_count)
	_wander_force.resize(_count)
	_home_force.resize(_count)
	_cell_id.resize(_count)
	_extra_force.resize(_count)
	for g in _groups:
		_rebuild_group(g)
	_update_group_centroids()
	_resolve_group_pairs()
	_refresh_obstacle_cache()
	_separation_pass(true)
	_rebuilds_total += 1


func count() -> int:
	return _count


# ---------------------------------------------------------------------------
# Obstacles: coarse static spheres from reef props / wrecks
# ---------------------------------------------------------------------------

## `flat` is a flat `[x, y, z, radius]` quad list. Called once after terrain setup.
func set_obstacles(flat: PackedFloat32Array) -> void:
	_obs_px.resize(0)
	_obs_py.resize(0)
	_obs_pz.resize(0)
	_obs_r.resize(0)
	_obs_grid.clear()
	var total := flat.size() / 4
	for i in total:
		var o := i * 4
		_obs_px.append(flat[o])
		_obs_py.append(flat[o + 1])
		_obs_pz.append(flat[o + 2])
		_obs_r.append(flat[o + 3])
	for i in _obs_px.size():
		var cx := int(floorf(_obs_px[i] / OBSTACLE_CELL))
		var cz := int(floorf(_obs_pz[i] / OBSTACLE_CELL))
		var radius_cells := int(ceilf(_obs_r[i] / OBSTACLE_CELL))
		if radius_cells > 2:
			radius_cells = 2
		for dz in range(-radius_cells, radius_cells + 1):
			for dx in range(-radius_cells, radius_cells + 1):
				var key := (cx + dx + 4096) * 16384 + (cz + dz + 4096)
				var bucket: PackedInt32Array = _obs_grid.get(key, PackedInt32Array())
				bucket.append(i)
				_obs_grid[key] = bucket


# ---------------------------------------------------------------------------
# Threats
# ---------------------------------------------------------------------------

func set_player_position(position: Vector3) -> void:
	_player_pos = position


## Shark-class predator positions (world space), refreshed by the manager.
func set_predators(packed: PackedVector3Array) -> void:
	_predator_pos = packed


# ---------------------------------------------------------------------------
# Fixed-step simulation
# ---------------------------------------------------------------------------

## Accumulate render delta and run as many fixed steps as needed.
## Returns true when at least one steering tick ran (the manager then uploads the
## CPU transforms). `last_step_ms()` stores the cost of the newest tick.
func advance(delta: float, pace := 1.0) -> bool:
	if _count <= 0:
		return false
	_tick_acc += clampf(delta, 0.0, 0.25)
	var stepped := false
	var guard := 0
	while _tick_acc >= FIXED_DT and guard < MAX_STEPS_PER_FRAME:
		# Keep the 25 Hz update rate even during slow observation.
		_run_tick(FIXED_DT * pace)
		_tick_acc -= FIXED_DT
		stepped = true
		guard += 1
	if guard >= MAX_STEPS_PER_FRAME:
		# Do not let a long hitch (loading, alt-tab) spiral into a burst of ticks.
		_tick_acc = minf(_tick_acc, FIXED_DT)
	return stepped


func _run_tick(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick_index += 1
	_sim_time += dt
	# commit() has already constructed every map. Spread subsequent rebuilds
	# over the same eight ticks, keeping the fast pairwise contact pass intact.
	var phase := _tick_index % REBUILD_EVERY
	if phase == 0:
		_update_group_centroids()
		_resolve_group_pairs()
		_rebuilds_total += 1
	if phase < _groups:
		var tr0 := Time.get_ticks_usec()
		for g in range(phase,_groups,REBUILD_EVERY):
			_rebuild_group(g)
		_dbg_rebuild_ms += float(Time.get_ticks_usec() - tr0) / 1000.0
		var to0 := Time.get_ticks_usec()
		_refresh_obstacle_cache(phase, REBUILD_EVERY)
		_dbg_obs_ms += float(Time.get_ticks_usec() - to0) / 1000.0
		_separation_pass(true,phase,REBUILD_EVERY)
	var ts0 := Time.get_ticks_usec()
	if _tick_index % SEPARATION_EVERY == 0:
		_separation_pass()
	_dbg_sep_ms += float(Time.get_ticks_usec() - ts0) / 1000.0
	var tt0 := Time.get_ticks_usec()
	_steer_pass(dt)
	_dbg_steer_ms += float(Time.get_ticks_usec() - tt0) / 1000.0
	var tmp_pos := _pos
	_pos = _pos_next
	_pos_next = tmp_pos
	var tmp_vel := _vel
	_vel = _vel_next
	_vel_next = tmp_vel
	_steps_total += 1
	_last_step_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if _recent_step.is_empty():
		_recent_step.resize(128)
	_recent_step[_recent_index] = _last_step_ms
	_recent_index = (_recent_index + 1) % 128
	_step_samples += 1
	var blend := 1.0 / float(_step_samples)
	_avg_step_ms = _avg_step_ms * (1.0 - blend) + _last_step_ms * blend


func last_step_ms() -> float:
	return _last_step_ms


func median_step_ms() -> float:
	if _recent_step.is_empty():
		return _last_step_ms
	var sorted := _recent_step.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func min_step_ms() -> float:
	var best := INF
	for value in _recent_step:
		best = minf(best, value)
	return best


func avg_step_ms() -> float:
	return _avg_step_ms


# ---------------------------------------------------------------------------
# Spatial hash per school
# ---------------------------------------------------------------------------

func _cell_index(x: float, y: float, z: float, lo: Vector3, dimx: int, dimy: int,
		cell: float) -> int:
	var cx := int((x - lo.x) / cell) + 1
	var cy := int((y - lo.y) / cell) + 1
	var cz := int((z - lo.z) / cell) + 1
	return (cz * dimy + cy) * dimx + cx


func _rebuild_group(g: int) -> void:
	var tsort0 := Time.get_ticks_usec()
	var start := int(_g_start[g])
	var count := int(_g_count[g])
	if count <= 0:
		return
	var pos := _pos
	var lo := pos[start]
	var hi := lo
	for i in range(start + 1, start + count):
		var p := pos[i]
		lo.x = minf(lo.x, p.x)
		lo.y = minf(lo.y, p.y)
		lo.z = minf(lo.z, p.z)
		hi.x = maxf(hi.x, p.x)
		hi.y = maxf(hi.y, p.y)
		hi.z = maxf(hi.z, p.z)
	var cell := float(_g_cell[g])
	var dimx := int((hi.x - lo.x) / cell) + 3
	var dimy := int((hi.y - lo.y) / cell) + 3
	var dimz := int((hi.z - lo.z) / cell) + 3
	var total := dimx * dimy * dimz
	var guard := 0
	while total > MAX_CELLS_PER_GROUP and guard < 5:
		cell *= 1.4
		dimx = int((hi.x - lo.x) / cell) + 3
		dimy = int((hi.y - lo.y) / cell) + 3
		dimz = int((hi.z - lo.z) / cell) + 3
		total = dimx * dimy * dimz
		guard += 1
	_g_cell[g] = cell

	# --- counting sort ----------------------------------------------------
	var counts := PackedInt32Array()
	counts.resize(total)
	counts.fill(0)
	for i in range(start, start + count):
		var p := pos[i]
		counts[_cell_index(p.x, p.y, p.z, lo, dimx, dimy, cell)] += 1
	var cell_start: PackedInt32Array = _g_cell_start[g]
	cell_start.resize(total + 1)
	var occupied: PackedInt32Array = _g_occupied[g]
	occupied.resize(0)
	var running := 0
	for c in total:
		cell_start[c] = running
		if counts[c] > 0:
			occupied.append(c)
		running += counts[c]
	cell_start[total] = running
	var cursor := cell_start.duplicate()
	var items: PackedInt32Array = _g_items[g]
	items.resize(count)
	for i in range(start, start + count):
		var p := pos[i]
		var ci := _cell_index(p.x, p.y, p.z, lo, dimx, dimy, cell)
		items[cursor[ci]] = i
		cursor[ci] += 1

	# --- per-cell position / velocity sums --------------------------------
	var agg_count: PackedInt32Array = _g_agg_count[g]
	var agg_px: PackedFloat32Array = _g_agg_px[g]
	var agg_py: PackedFloat32Array = _g_agg_py[g]
	var agg_pz: PackedFloat32Array = _g_agg_pz[g]
	var agg_vx: PackedFloat32Array = _g_agg_vx[g]
	var agg_vy: PackedFloat32Array = _g_agg_vy[g]
	var agg_vz: PackedFloat32Array = _g_agg_vz[g]
	agg_count.resize(total)
	agg_px.resize(total)
	agg_py.resize(total)
	agg_pz.resize(total)
	agg_vx.resize(total)
	agg_vy.resize(total)
	agg_vz.resize(total)
	agg_count.fill(0)
	agg_px.fill(0.0)
	agg_py.fill(0.0)
	agg_pz.fill(0.0)
	agg_vx.fill(0.0)
	agg_vy.fill(0.0)
	agg_vz.fill(0.0)
	var vel := _vel
	for occ in occupied:
		agg_count[occ] = counts[occ]
	for i in range(start, start + count):
		var p := pos[i]
		var v := vel[i]
		var ci := _cell_index(p.x, p.y, p.z, lo, dimx, dimy, cell)
		agg_px[ci] += p.x
		agg_py[ci] += p.y
		agg_pz[ci] += p.z
		agg_vx[ci] += v.x
		agg_vy[ci] += v.y
		agg_vz[ci] += v.z

	# --- 3x3x3 neighbourhood aggregates (cohesion centre + mean heading) --
	var nb_count: PackedInt32Array = _g_nb_count[g]
	var nb_px: PackedFloat32Array = _g_nb_px[g]
	var nb_py: PackedFloat32Array = _g_nb_py[g]
	var nb_pz: PackedFloat32Array = _g_nb_pz[g]
	var nb_vx: PackedFloat32Array = _g_nb_vx[g]
	var nb_vy: PackedFloat32Array = _g_nb_vy[g]
	var nb_vz: PackedFloat32Array = _g_nb_vz[g]
	nb_count.resize(total)
	nb_px.resize(total)
	nb_py.resize(total)
	nb_pz.resize(total)
	nb_vx.resize(total)
	nb_vy.resize(total)
	nb_vz.resize(total)
	nb_count.fill(0)
	var zstride := dimx * dimy
	for occ in occupied:
		var cz := occ / zstride
		var rem := occ - cz * zstride
		var cy := rem / dimx
		var cx := rem - cy * dimx
		var tc := 0
		var spx := 0.0
		var spy := 0.0
		var spz := 0.0
		var svx := 0.0
		var svy := 0.0
		var svz := 0.0
		var z0 := maxi(cz - 1, 0)
		var z1 := mini(cz + 1, dimz - 1)
		for z in range(z0, z1 + 1):
			var y0 := maxi(cy - 1, 0)
			var y1 := mini(cy + 1, dimy - 1)
			var row := z * zstride
			for y in range(y0, y1 + 1):
				var base := row + y * dimx
				var x0 := maxi(cx - 1, 0)
				var x1 := mini(cx + 1, dimx - 1)
				for x in range(x0, x1 + 1):
					var oi := base + x
					var oc := agg_count[oi]
					if oc != 0:
						tc += oc
						spx += agg_px[oi]
						spy += agg_py[oi]
						spz += agg_pz[oi]
						svx += agg_vx[oi]
						svy += agg_vy[oi]
						svz += agg_vz[oi]
		nb_count[occ] = tc
		nb_px[occ] = spx
		nb_py[occ] = spy
		nb_pz[occ] = spz
		nb_vx[occ] = svx
		nb_vy[occ] = svy
		nb_vz[occ] = svz

	# --- fine separation grid ---------------------------------------------
	# Small buckets keep pair counts low even in dense schools.
	var tf0 := Time.get_ticks_usec()
	_dbg_sort_ms += float(tf0 - tsort0) / 1000.0
	_build_separation_grid(g)
	_dbg_fine_ms += float(Time.get_ticks_usec() - tf0) / 1000.0

	# --- predators near this school (a fish only reacts to sharks that are close) ---
	var group_home := _g_home[g]
	var predator_positions := _predator_pos
	var predator_near := PackedVector3Array()
	var predator_reach := float(_g_home_radius[g]) + 45.0
	var predator_reach2 := predator_reach * predator_reach
	for tp in predator_positions:
		if tp.distance_squared_to(group_home) < predator_reach2:
			predator_near.append(tp)
	_g_pred_near[g] = predator_near

	# --- cache the cohesion cell + slow wander force for the steering loop ---
	var t := _sim_time
	var home := _g_home[g]
	var home_radius := float(_g_home_radius[g])
	var home_radius2 := home_radius * home_radius
	var band_top := home.y + home_radius * 0.55
	var band_bottom := home.y - home_radius * 0.55
	for i in range(start, start + count):
		var p := pos[i]
		_cell_id[i] = _cell_index(p.x, p.y, p.z, lo, dimx, dimy, cell)
		var ph := _phase[i]
		_wander_force[i] = Vector3(
			sin(t * 0.7 + ph),
			sin(t * 1.1 + ph * 2.0) * 0.35,
			cos(t * 0.9 + ph * 1.3)) * W_WANDER
		# home-range spring (only outside the habitat volume) + vertical band
		var hx := home.x - p.x
		var hy := home.y - p.y
		var hz := home.z - p.z
		var hd2 := hx * hx + hy * hy + hz * hz
		var fx := 0.0
		var fy := 0.0
		var fz := 0.0
		if hd2 > home_radius2:
			var hd := sqrt(hd2)
			var overshoot := hd - home_radius
			if overshoot > HOME_CAP:
				overshoot = HOME_CAP
			var k := W_HOME * overshoot / hd
			fx = hx * k
			fy = hy * k
			fz = hz * k
		# Outer leash: a scared fish may sprint past the home volume; pull it back
		# harder once it is well outside, so a shoal never migrates across the reef.
		var leash_start := home_radius * 1.6
		if hd2 > leash_start * leash_start:
			var hd_far := sqrt(hd2)
			var leash := W_HOME_LEASH * (hd_far - leash_start)
			if leash > 6.0:
				leash = 6.0
			fx += hx / hd_far * leash
			fy += hy / hd_far * leash
			fz += hz / hd_far * leash
		if p.y > band_top:
			fy -= minf(p.y - band_top, 3.0) * W_HOME_VERTICAL
		elif p.y < band_bottom:
			fy += minf(band_bottom - p.y, 3.0) * W_HOME_VERTICAL
		_home_force[i] = Vector3(fx, fy, fz)


func _build_separation_grid(g: int) -> void:
	_fill_buckets(g, _g_sep[g] * 1.15, _g_fine_values[g], _g_pairs[g])
	_fill_buckets(g, _g_sep_soft[g] * 1.1, _g_soft_values[g], _g_soft_pairs[g])


func _fill_buckets(g: int, cell_size: float, values: Array, pairs: PackedInt32Array) -> void:
	values.clear()
	pairs.clear()
	var start := _g_start[g]
	var count := _g_count[g]
	if count <= 1:
		return
	var bucket_index: Dictionary = {}
	for i in range(start, start + count):
		var p := _pos[i]
		var ix := int(floorf(p.x / cell_size)) + 8192
		var iy := int(floorf(p.y / cell_size)) + 8192
		var iz := int(floorf(p.z / cell_size)) + 8192
		var key := (ix << 28) | (iy << 14) | iz
		var slot := int(bucket_index.get(key, -1))
		if slot < 0:
			slot = values.size()
			bucket_index[key] = slot
			values.append(PackedInt32Array())
		var bucket: PackedInt32Array = values[slot]
		bucket.append(i)
	# Visit each occupied face pair once, in bucket insertion order.
	for key: int in bucket_index:
		var slot := int(bucket_index[key])
		for offset: int in FACE_OFFSETS:
			var neighbor := int(bucket_index.get(key - offset, -1))
			if neighbor >= 0:
				pairs.append(slot)
				pairs.append(neighbor)


func _update_group_centroids() -> void:
	for g in _groups:
		var start := int(_g_start[g])
		var count := int(_g_count[g])
		var centroid := Vector3.ZERO
		if count > 0:
			for i in range(start, start + count):
				centroid += _pos[i]
			centroid /= float(count)
		_g_centroid[g] = centroid


## Repel nearby schools of different species using their centroids.
func _resolve_group_pairs() -> void:
	for g in _groups:
		var species := int(_g_species[g])
		var home := _g_home[g]
		var reach := float(_g_home_radius[g]) + 8.0
		var nbs := PackedInt32Array()
		for h in _groups:
			if h == g or int(_g_species[h]) == species:
				continue
			if home.distance_to(_g_home[h]) > reach + float(_g_home_radius[h]):
				continue
			nbs.append(h)
			if nbs.size() >= MAX_GROUP_NEIGHBOURS:
				break
		_g_group_nb[g] = nbs


## Cache reef avoidance and cross-school repulsion until the next grid rebuild.
func _refresh_obstacle_cache(first := 0, stride := 1) -> void:
	var chosen := PackedInt32Array()
	var dists := PackedFloat32Array()
	var has_obstacles := not _obs_px.is_empty()
	for g in range(first,_groups,stride):
		var start := int(_g_start[g])
		var count := int(_g_count[g])
		var extra := float(_g_obs_range[g])
		var home_radius := float(_g_home_radius[g])
		var group_nbs: PackedInt32Array = _g_group_nb[g]
		var nb_total := group_nbs.size()
		for i in range(start, start + count):
			var p := _pos[i]
			var px := p.x
			var py := p.y
			var pz := p.z
			var fx := 0.0
			var fy := 0.0
			var fz := 0.0
			if has_obstacles:
				var cell_x := int(floorf(px / OBSTACLE_CELL))
				var cell_z := int(floorf(pz / OBSTACLE_CELL))
				var bucket: Variant = _obs_grid.get((cell_x + 4096) * 16384 + (cell_z + 4096))
				chosen.resize(0)
				dists.resize(0)
				if bucket is PackedInt32Array:
					var list: PackedInt32Array = bucket
					for oi in list:
						var range_total := _obs_r[oi] + extra
						var dx := px - _obs_px[oi]
						var dy := py - _obs_py[oi]
						var dz := pz - _obs_pz[oi]
						var d2 := dx * dx + dy * dy + dz * dz
						if d2 > range_total * range_total:
							continue
						if chosen.size() < MAX_OBSTACLE_NEIGHBOURS:
							chosen.append(oi)
							dists.append(d2)
						else:
							var worst := 0
							for k in range(1, MAX_OBSTACLE_NEIGHBOURS):
								if dists[k] > dists[worst]:
									worst = k
							if d2 < dists[worst]:
								chosen[worst] = oi
								dists[worst] = d2
				for oi in chosen:
					var range_total := _obs_r[oi] + extra
					var dx := px - _obs_px[oi]
					var dy := py - _obs_py[oi]
					var dz := pz - _obs_pz[oi]
					var od := sqrt(dx * dx + dy * dy + dz * dz)
					if od <= 0.0001:
						fy += W_OBSTACLE
						continue
					var kk := W_OBSTACLE * (1.0 - od / range_total)
					fx += dx / od * kk
					fy += dy / od * kk
					fz += dz / od * kk
			# cross-species repulsion from nearby schools' centroids (light term)
			for ni in nb_total:
				var og := group_nbs[ni]
				var oc := _g_centroid[og]
				var dxg := px - oc.x
				var dyg := py - oc.y
				var dzg := pz - oc.z
				var reach := home_radius + float(_g_home_radius[og])
				var gd2 := dxg * dxg + dyg * dyg + dzg * dzg
				if gd2 < reach * reach and gd2 > 0.0001:
					var gd := sqrt(gd2)
					var kk := W_GROUP_SEPARATION * (1.0 - gd / reach)
					fx += dxg / gd * kk
					fy += dyg / gd * kk
					fz += dzg / gd * kk
			_extra_force[i] = Vector3(fx, fy, fz)


## Soft spacing updates the cached steering force on grid rebuilds. Hard
## separation also moves overlapping fish apart on the faster collision tick.
func _separation_pass(soft := false, first := 0, stride := 1) -> void:
	if not soft:
		_sep_force.fill(Vector3.ZERO)
	var grids := _g_soft_values if soft else _g_fine_values
	var neighbors := _g_soft_pairs if soft else _g_pairs
	var radii := _g_sep_soft if soft else _g_sep
	for g in range(first,_groups,stride):
		if _g_count[g] <= 1:
			continue
		var sep := radii[g]
		var sep2 := sep * sep
		var values: Array = grids[g]
		var pairs: PackedInt32Array = neighbors[g]
		# Within a bucket only visit b > a. Between buckets visit all pairs.
		for bucket: PackedInt32Array in values:
			if bucket.size() > 1:
				_separate_buckets(bucket, bucket, true, sep, sep2, soft)
		for i in range(0, pairs.size(), 2):
			_separate_buckets(values[pairs[i]], values[pairs[i + 1]], false, sep, sep2, soft)


func _separate_buckets(left: PackedInt32Array, right: PackedInt32Array, same: bool,
		sep: float, sep2: float, soft: bool) -> void:
	for a in left.size():
		var ia := left[a]
		var pa := _pos[ia]
		for b in range(a + 1 if same else 0, right.size()):
			var ib := right[b]
			var pb := _pos[ib]
			var dx := pa.x - pb.x
			var dy := pa.y - pb.y
			var dz := pa.z - pb.z
			var d2 := dx * dx + dy * dy + dz * dz
			if d2 < sep2:
				_push_apart(ia, ib, dx, dy, dz, d2, sep, soft)


func _push_apart(ia: int, ib: int, dx: float, dy: float, dz: float, d2: float,
		sep: float, soft: bool) -> void:
	var dist := sqrt(d2)
	var nx := 0.7071
	var ny := 0.0
	var nz := 0.7071
	if dist > 0.0001:
		nx = dx / dist
		ny = dy / dist
		nz = dz / dist
	var overlap := clampf(1.0 - dist / sep, 0.0, 1.0)
	if not soft:
		var push := overlap * sep * 0.5
		var p1 := _pos[ia]
		_pos[ia] = Vector3(p1.x + nx * push, p1.y + ny * push, p1.z + nz * push)
		var p2 := _pos[ib]
		_pos[ib] = Vector3(p2.x - nx * push, p2.y - ny * push, p2.z - nz * push)
	var forces := _extra_force if soft else _sep_force
	var force := overlap * (W_SEPARATION_SOFT if soft else W_SEPARATION)
	var f1 := forces[ia]
	forces[ia] = Vector3(f1.x + nx * force, f1.y + ny * force, f1.z + nz * force)
	var f2 := forces[ib]
	forces[ib] = Vector3(f2.x - nx * force, f2.y - ny * force, f2.z - nz * force)


# ---------------------------------------------------------------------------
# Steering tick
# ---------------------------------------------------------------------------

func _steer_pass(dt: float) -> void:
	var pos := _pos
	var vel := _vel
	var pos_next := _pos_next
	var vel_next := _vel_next
	var heading_of := _heading
	var bank_of := _bank
	var sep_force := _sep_force
	var extra_force := _extra_force
	var wander_force := _wander_force
	var home_force := _home_force
	var cell_ids := _cell_id

	var player := _player_pos
	var player_x := player.x
	var player_y := player.y
	var player_z := player.z
	var bank_blend := 1.0 - exp(-BANK_RESPONSE * dt)
	var dead_zone2 := COHESION_DEAD_ZONE * COHESION_DEAD_ZONE
	var do_orient := (_tick_index % 2) == 0
	for g in _groups:
		var start := int(_g_start[g])
		var count := int(_g_count[g])
		if count <= 0:
			continue
		var floor_y := float(_g_floor[g]) + FLOOR_CLEARANCE
		var ceil_y := float(_g_ceil[g])
		var max_speed := float(_g_max_speed[g])
		var min_speed := float(_g_min_speed[g])
		var flee_speed := float(_g_flee[g])
		var alert := float(_g_alert[g])
		var player_radius := minf(3.0, alert * 0.55)
		var predator_radius := alert * 1.7
		if predator_radius < 14.0:
			predator_radius = 14.0
		var predators: PackedVector3Array = _g_pred_near[g]
		var predator_count := predators.size()

		var nb_count: PackedInt32Array = _g_nb_count[g]
		var nb_px: PackedFloat32Array = _g_nb_px[g]
		var nb_py: PackedFloat32Array = _g_nb_py[g]
		var nb_pz: PackedFloat32Array = _g_nb_pz[g]
		var nb_vx: PackedFloat32Array = _g_nb_vx[g]
		var nb_vy: PackedFloat32Array = _g_nb_vy[g]
		var nb_vz: PackedFloat32Array = _g_nb_vz[g]
		for i in range(start, start + count):
			var p := pos[i]
			var px := p.x
			var py := p.y
			var pz := p.z
			var v := vel[i]
			var vx := v.x
			var vy := v.y
			var vz := v.z
			var sf := sep_force[i]
			var stx := sf.x
			var sty := sf.y
			var stz := sf.z
			# --- cohesion / alignment from the 3x3x3 cell aggregate --------
			var ci := cell_ids[i]
			var tc := nb_count[ci]
			if tc > 1:
				var inv := 1.0 / float(tc)
				var cx := nb_px[ci] * inv - px
				var cy := nb_py[ci] * inv - py
				var cz := nb_pz[ci] * inv - pz
				var coh2 := cx * cx + cy * cy + cz * cz
				if coh2 > dead_zone2:
					var coh_len := sqrt(coh2)
					var pull := coh_len - COHESION_DEAD_ZONE
					if pull > COHESION_CAP:
						pull = COHESION_CAP
					var k := W_COHESION * pull / coh_len
					stx += cx * k
					sty += cy * k
					stz += cz * k
				stx += (nb_vx[ci] * inv - vx) * W_ALIGNMENT
				sty += (nb_vy[ci] * inv - vy) * W_ALIGNMENT
				stz += (nb_vz[ci] * inv - vz) * W_ALIGNMENT
			# --- home range (habitat), cached per rebuild -------------------
			var hf := home_force[i]
			stx += hf.x
			sty += hf.y
			stz += hf.z
			# --- slow wander (precomputed on rebuild) ----------------------
			var wf := wander_force[i]
			stx += wf.x
			sty += wf.y
			stz += wf.z
			# --- player avoidance (the player IS the camera) ---------------
			var threatened := false

			var ax := px - player_x
			var ay := py - player_y
			var az := pz - player_z
			var ad2 := ax * ax + ay * ay + az * az
			if ad2 < player_radius * player_radius and ad2 > 0.0001:
				var ad := sqrt(ad2)
				var k := W_THREAT_PLAYER * (1.0 - ad / player_radius)
				stx += ax / ad * k
				sty += ay / ad * k
				stz += az / ad * k
				threatened = true
			# --- predator avoidance (shark-class large creatures) ----------
			for pi in predator_count:
				var tp := predators[pi]
				var prad := predator_radius
				var dxp := px - tp.x
				var dyp := py - tp.y
				var dzp := pz - tp.z
				var pd2 := dxp * dxp + dyp * dyp + dzp * dzp
				if pd2 < prad * prad and pd2 > 0.0001:
					var pd := sqrt(pd2)
					var k := W_THREAT_PREDATOR * (1.0 - pd / prad)
					stx += dxp / pd * k
					sty += dyp / pd * k
					stz += dzp / pd * k
					threatened = true
			# --- static extras: reef props / wrecks + cross-species ---------
			var ef := extra_force[i]
			stx += ef.x
			sty += ef.y
			stz += ef.z
			# --- integrate -------------------------------------------------
			var nvx := vx + stx * dt
			var nvy := vy + sty * dt
			var nvz := vz + stz * dt
			var speed := sqrt(nvx * nvx + nvy * nvy + nvz * nvz)
			var speed_max := flee_speed if threatened else max_speed
			if speed > speed_max:
				var s := speed_max / speed
				nvx *= s
				nvy *= s
				nvz *= s
				speed = speed_max
			elif speed < min_speed:
				if speed > 0.0001:
					var s := min_speed / speed
					nvx *= s
					nvy *= s
					nvz *= s
				else:
					nvx = sin(_phase[i]) * min_speed
					nvz = cos(_phase[i]) * min_speed
				speed = min_speed
			var nx := px + nvx * dt
			var ny := py + nvy * dt
			var nz := pz + nvz * dt
			if ny > ceil_y:
				ny = ceil_y
				if nvy > 0.0:
					nvy *= 0.2
			elif ny < floor_y:
				ny = floor_y
				if nvy < 0.0:
					nvy *= 0.2
			pos_next[i] = Vector3(nx, ny, nz)
			vel_next[i] = Vector3(nvx, nvy, nvz)
			# --- facing + bank (half rate: turn rate changes slowly) --------
			# Fish face their velocity and bank into turns proportional to turn rate.
			if do_orient:
				var nhx := nvx / speed
				var nhy := nvy / speed
				var nhz := nvz / speed
				var hd := heading_of[i]
				var cross_y := hd.z * nhx - hd.x * nhz
				# small-angle turn rate: sin(angle) == angle for a per-tick delta, no atan2
				var yaw_rate := cross_y / dt
				var bank_target := yaw_rate * BANK_GAIN
				if bank_target > MAX_BANK:
					bank_target = MAX_BANK
				elif bank_target < -MAX_BANK:
					bank_target = -MAX_BANK
				bank_of[i] = lerpf(bank_of[i], bank_target, bank_blend)
				heading_of[i] = Vector3(nhx, nhy, nhz)


# ---------------------------------------------------------------------------
# Read-back API (used by the manager to write instance transforms / scans)
# ---------------------------------------------------------------------------

func position_at(index: int) -> Vector3:
	return _pos[index]


func heading_at(index: int) -> Vector3:
	return _heading[index]


func bank_at(index: int) -> float:
	return _bank[index]


func stats() -> Dictionary:
	return {		"simulated": _count,
		"schools": _groups,
		"steps": _steps_total,
		"rebuilds": _rebuilds_total,
		"last_step_ms": _last_step_ms,
		"avg_step_ms": _avg_step_ms,
		"dbg_rebuild_ms": _dbg_rebuild_ms / maxf(float(_steps_total), 1.0),
		"dbg_obs_ms": _dbg_obs_ms / maxf(float(_steps_total), 1.0),
		"dbg_sep_ms": _dbg_sep_ms / maxf(float(_steps_total), 1.0),
		"dbg_steer_ms": _dbg_steer_ms / maxf(float(_steps_total), 1.0),
		"dbg_fine_ms": _dbg_fine_ms / maxf(float(_steps_total), 1.0),
		"dbg_sort_ms": _dbg_sort_ms / maxf(float(_steps_total), 1.0),
	}


# ---------------------------------------------------------------------------
# Headless self-test helpers
# ---------------------------------------------------------------------------

## O(population) metrics for the `OW_SELFTEST=boids` assertions: NaN count, vertical
## envelope, nearest-neighbour statistics and overlapping pairs.
func selftest_metrics() -> Dictionary:
	var nan := 0
	var min_y := INF
	var max_y := -INF
	var max_speed := 0.0
	for i in _count:
		var p := _pos[i]
		var v := _vel[i]
		if is_nan(p.x) or is_nan(p.y) or is_nan(p.z) or is_nan(v.x) \
				or is_nan(v.y) or is_nan(v.z):
			nan += 1
			continue
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
		max_speed = maxf(max_speed, v.length())
	var max_home_ratio := 0.0
	for g in _groups:
		var start := int(_g_start[g])
		var count := int(_g_count[g])
		var home := _g_home[g]
		var limit := maxf(float(_g_home_radius[g]), 1.0)
		for i in range(start, start + count):
			max_home_ratio = maxf(max_home_ratio, _pos[i].distance_to(home) / limit)
	var nn_sum := 0.0
	var nn_count := 0
	var nn_min := INF
	var nn_max := 0.0
	var overlaps := 0
	var crowded := 0
	for g in _groups:
		var start := int(_g_start[g])
		var count := int(_g_count[g])
		var sep := float(_g_sep[g])
		for i in range(start, start + count):
			var p := _pos[i]
			var best := INF
			for j in range(start, start + count):
				if i == j:
					continue
				var d := _pos[j].distance_squared_to(p)
				if d < best:
					best = d
			if best < INF:
				var dist := sqrt(best)
				nn_sum += dist
				nn_count += 1
				nn_min = minf(nn_min, dist)
				nn_max = maxf(nn_max, dist)
				if dist < 0.02:
					overlaps += 1
				elif dist < sep * 0.35:
					crowded += 1
	return {
		"count": _count,
		"schools": _groups,
		"nan": nan,
		"min_y": min_y,
		"max_y": max_y,
		"max_speed": max_speed,
		"mean_nn": nn_sum / maxf(float(nn_count), 1.0),
		"min_nn": nn_min,
		"max_nn": nn_max,
		"overlaps": overlaps,
		"crowded": crowded,
		"median_step_ms": median_step_ms(),
		"min_step_ms": min_step_ms(),
		"nn_samples": nn_count,
		"max_home_ratio": max_home_ratio,
		"avg_step_ms": _avg_step_ms,
		"last_step_ms": _last_step_ms,
	}


## Move the home point as the school roams.
func set_group_home(index: int, home: Vector3) -> void:
	if index < 0 or index >= _g_home.size():
		return
	_g_home[index] = home
