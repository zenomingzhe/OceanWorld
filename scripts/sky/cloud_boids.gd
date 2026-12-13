extends RefCounted
## 云内 boid 群（M3）
##
## 职责：
##   - 维护一团在云层里漂着的 boid（默认数量 = SettingsManager 画质预设的 boids）。
##   - 空间哈希 + 时间分片：哈希每 REBUILD_EVERY 帧重建一次，每帧只推进一小片
##     boid，避免单帧卡顿。
##   - 输出 MultiMesh 实例缓冲（小半透明云絮），让云层内部有"团簇感"。
##   - boid 只影响「视觉团簇」，不参与任何覆盖度计算 —— coverage 完全由天气决定。
##
## 超过 5000 只时由 cloud_manager 尝试 GPU 计算路径；GPU 可用时由外部把
## GPU 回读的位置写入 `override_positions`，本类只负责渲染。

const CELL_SIZE := 130.0
const NEIGHBOR_RADIUS := 155.0
const SEPARATION_RADIUS := 58.0
const MAX_SPEED := 17.0
const MIN_SPEED := 2.5
const REBUILD_EVERY := 4
const SLICE_FRAMES := 10
const PUFF_BUDGET := 5000
const SWARM_RADIUS := 1150.0
const SPAWN_MIN_DENSITY := 0.52

var count := 0
var active_count := 0
var positions := PackedVector3Array()
var velocities := PackedVector3Array()
## GPU 路径回读的位置（只覆盖前 N 个，用于渲染）。
var override_positions := PackedVector3Array()
var use_override := false

var layer_base := 300.0
var layer_top := 760.0
var wind_dir := Vector2(1.0, 0.0)
var wind_strength := 1.0

var _desired_altitude := PackedFloat32Array()
var _puff_scale := PackedFloat32Array()
var _puff_alpha := PackedFloat32Array()
var _cells: Dictionary = {}
var _cursor := 0
var _frame := 0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _density = null


# ---------------------------------------------------------------------------
# 初始化
# ---------------------------------------------------------------------------

## density_field：cloud_density.gd 实例（用于把 boid 撒在云里），可为 null。
func setup(boid_count: int, density_field, base_y: float, top_y: float) -> void:
	_density = density_field
	layer_base = base_y
	layer_top = top_y
	count = maxi(0, boid_count)
	active_count = count
	positions.resize(count)
	velocities.resize(count)
	_desired_altitude.resize(count)
	_puff_scale.resize(count)
	_puff_alpha.resize(count)
	_rng.seed = 0xC10D5EED
	if count > 0:
		_spawn_swarm()


func _spawn_swarm() -> void:
	var threshold := SPAWN_MIN_DENSITY
	for i in count:
		var chosen := Vector3.ZERO
		var found := false
		for _attempt in 28:
			var x := _rng.randf_range(-SWARM_RADIUS, SWARM_RADIUS)
			var z := _rng.randf_range(-SWARM_RADIUS, SWARM_RADIUS)
			var altitude := _rng.randf_range(0.12, 0.88)
			var y := lerpf(layer_base, layer_top, altitude)
			var candidate := Vector3(x, y, z)
			if _density != null:
				var shape: float = float(_density.sample_base(candidate))
				if shape < threshold:
					continue
			chosen = candidate
			found = true
			break
		if not found:
			chosen = Vector3(
				_rng.randf_range(-SWARM_RADIUS, SWARM_RADIUS),
				lerpf(layer_base, layer_top, _rng.randf_range(0.2, 0.8)),
				_rng.randf_range(-SWARM_RADIUS, SWARM_RADIUS))
		positions[i] = chosen
		velocities[i] = Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(-0.4, 0.4),
			_rng.randf_range(-2.0, 2.0))
		_desired_altitude[i] = _rng.randf_range(0.2, 0.82)
		_puff_scale[i] = _rng.randf_range(0.75, 1.5)
		_puff_alpha[i] = _rng.randf_range(0.55, 1.0)


func set_layer(base_y: float, top_y: float) -> void:
	layer_base = base_y
	layer_top = maxf(top_y, base_y + 12.0)


func set_wind(direction: Vector2, strength: float) -> void:
	if direction.length_squared() > 0.0001:
		wind_dir = direction.normalized()
	wind_strength = clampf(strength, 0.0, 4.0)


func set_active_count(value: int) -> void:
	active_count = clampi(value, 0, count)


func get_swarm_radius() -> float:
	return SWARM_RADIUS


func get_puff_budget() -> int:
	return PUFF_BUDGET


# ---------------------------------------------------------------------------
# 每帧推进（时间分片）
# ---------------------------------------------------------------------------

func update(delta: float) -> void:
	if count <= 0 or active_count <= 0 or use_override:
		return
	var step := minf(delta, 0.1)
	_time += step
	_frame += 1
	if _frame % REBUILD_EVERY == 1:
		_rebuild_hash()
	var per_frame := int(ceil(float(active_count) / float(SLICE_FRAMES)))
	var end := mini(_cursor + per_frame, active_count)
	for i in range(_cursor, end):
		_step_boid(i, step)
	_cursor = end
	if _cursor >= active_count:
		_cursor = 0


func _cell_key(position: Vector3) -> Vector3i:
	return Vector3i(
		int(floorf(position.x / CELL_SIZE)),
		int(floorf(position.y / CELL_SIZE)),
		int(floorf(position.z / CELL_SIZE)))


func _rebuild_hash() -> void:
	_cells.clear()
	for i in active_count:
		var key := _cell_key(positions[i])
		var bucket: Array = _cells.get(key, [])
		if bucket.is_empty():
			_cells[key] = bucket
		bucket.append(i)


func _step_boid(index: int, delta: float) -> void:
	var position := positions[index]
	var velocity := velocities[index]
	var key := _cell_key(position)

	var separation := Vector3.ZERO
	var cohesion := Vector3.ZERO
	var alignment := Vector3.ZERO
	var neighbors := 0
	var neighbor_radius_sq := NEIGHBOR_RADIUS * NEIGHBOR_RADIUS
	var separation_radius_sq := SEPARATION_RADIUS * SEPARATION_RADIUS

	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var bucket: Array = _cells.get(key + Vector3i(dx, dy, dz), [])
				for other_index in bucket:
					if other_index == index:
						continue
					var offset: Vector3 = positions[other_index] - position
					var distance_sq := offset.length_squared()
					if distance_sq < 0.0001 or distance_sq > neighbor_radius_sq:
						continue
					var distance := sqrt(distance_sq)
					if distance_sq < separation_radius_sq:
						separation -= (offset / distance) * (1.0 - distance / SEPARATION_RADIUS)
					cohesion += positions[other_index]
					alignment += velocities[other_index]
					neighbors += 1

	var steer := separation * 26.0
	if neighbors > 0:
		var center := cohesion / float(neighbors)
		steer += (center - position) * 0.85
		var average_velocity := alignment / float(neighbors)
		steer += (average_velocity - velocity) * 1.15

	# 风场推动 + 轻微漫游，避免整团静止。
	var wind := Vector3(wind_dir.x, 0.0, wind_dir.y) * (2.5 + wind_strength * 7.5)
	steer += wind * 0.30
	var phase := _time * 0.35 + float(index) * 1.73
	steer += Vector3(sin(phase * 0.9), 0.35 * sin(phase * 1.7), cos(phase * 1.1)) * 0.55

	# 高度保持在云层内部的目标高度附近。
	var target_y := lerpf(layer_base, layer_top, _desired_altitude[index])
	steer.y += clampf((target_y - position.y) * 0.22, -4.0, 4.0)

	# 族群中心约束（本地空间以相机 XZ 为中心）。
	var flat := Vector2(position.x, position.z)
	var flat_length := flat.length()
	if flat_length > SWARM_RADIUS:
		steer -= Vector3(position.x, 0.0, position.z) / maxf(flat_length, 1.0) * 5.0

	velocity += steer * delta
	var speed := velocity.length()
	if speed > MAX_SPEED:
		velocity *= MAX_SPEED / speed
	elif speed < MIN_SPEED and speed > 0.0001:
		velocity *= MIN_SPEED / speed
	position += velocity * delta

	# XZ 环绕，保证玩家移动时头顶一直有 boid 活动。
	if position.x > SWARM_RADIUS:
		position.x -= SWARM_RADIUS * 2.0
	elif position.x < -SWARM_RADIUS:
		position.x += SWARM_RADIUS * 2.0
	if position.z > SWARM_RADIUS:
		position.z -= SWARM_RADIUS * 2.0
	elif position.z < -SWARM_RADIUS:
		position.z += SWARM_RADIUS * 2.0
	position.y = clampf(position.y, layer_base + 4.0, layer_top - 4.0)

	positions[index] = position
	velocities[index] = velocity


# ---------------------------------------------------------------------------
# MultiMesh 填充
# ---------------------------------------------------------------------------

## 把 boid 写成 MultiMesh 实例缓冲（billboard 云絮）。
## 位置的变换只写对角缩放 + 平移：billboard 材质会覆盖旋转，避免矩阵布局歧义。
func fill_multimesh(multimesh: MultiMesh, scale_min: float, scale_max: float,
		tint: Color) -> void:
	if multimesh == null:
		return
	var source := override_positions if use_override else positions
	var render_count := mini(mini(active_count, PUFF_BUDGET), source.size())
	if render_count <= 0:
		if multimesh.visible_instance_count != 0:
			multimesh.visible_instance_count = 0
		return
	# MultiMesh.buffer 的长度必须与 instance_count 精确一致。云絮数量现在跟着云量
	# 变化（晴天只剩几百片、风暴铺满），所以 instance_count 必须同步增删，
	# 否则运行时会刷 "Cannot set a buffer ... different size" 并且云絮不再更新。
	if multimesh.instance_count != render_count:
		multimesh.instance_count = render_count
	var buffer := PackedFloat32Array()
	buffer.resize(render_count * 16)
	var offset := 0
	for i in render_count:
		var position: Vector3 = source[i]
		var scale_value := lerpf(scale_min, scale_max, _puff_scale[i])
		buffer[offset] = scale_value
		buffer[offset + 1] = 0.0
		buffer[offset + 2] = 0.0
		buffer[offset + 3] = position.x
		buffer[offset + 4] = 0.0
		buffer[offset + 5] = scale_value
		buffer[offset + 6] = 0.0
		buffer[offset + 7] = position.y
		buffer[offset + 8] = 0.0
		buffer[offset + 9] = 0.0
		buffer[offset + 10] = scale_value
		buffer[offset + 11] = position.z
		buffer[offset + 12] = tint.r
		buffer[offset + 13] = tint.g
		buffer[offset + 14] = tint.b
		buffer[offset + 15] = _puff_alpha[i]
		offset += 16
	multimesh.buffer = buffer
	multimesh.visible_instance_count = render_count
