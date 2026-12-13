extends RefCounted
## GPU boid 计算路径（M3）
##
## 当 boid 数量超过 5000（ULTRA 预设 20000）时，cloud_manager 会尝试走这里：
##   1. 取 RenderingServer 的 RenderingDevice（headless / gl_compatibility 下为 null）；
##   2. 运行时把 shaders/cloud_boids_compute.glsl 编译成 SPIR-V
##      （RenderingDevice.shader_compile_spirv_from_source）；
##   3. 建 storage buffer / uniform buffer / compute pipeline，逐帧 dispatch；
##   4. 回读位置给 MultiMesh 渲染。
## 任一步失败都返回 false 并给出 reason，由调用方记录一次日志后回退 CPU。
## 本类绝不抛错、不在 headless 下报错。

const PARAMS_FLOATS := 16
const READ_LIMIT := 6000

var available := false
var reason := ""

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _boids_buffer: RID
var _params_buffer: RID
var _uniform_set: RID
var _count := 0
var _time := 0.0
var _params := PackedFloat32Array()


## 尝试初始化 GPU 路径。成功返回 true；失败把原因写进 `reason`。
func try_initialize(initial_positions: PackedVector3Array, boid_count: int, glsl_path: String) -> bool:
	available = false
	reason = ""
	_count = maxi(0, boid_count)
	if _count <= 0:
		reason = "boid 数量为 0"
		return false
	if DisplayServer.get_name() == "headless":
		reason = "headless 无 RenderingDevice"
		return false
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		reason = "RenderingServer.get_rendering_device() 返回 null"
		return false
	var shader_source := FileAccess.get_file_as_string(glsl_path)
	if shader_source.is_empty():
		reason = "读不到 %s" % glsl_path
		return false
	if not _rd.has_method("shader_compile_spirv_from_source"):
		reason = "当前构建没有运行时 GLSL 编译器"
		return false
	# 运行时编译器只接受纯 GLSL（#version 必须首行），去掉文件名里给
	# Godot 编辑器/离线管线用的 #[compute] 标记后编译。
	var cleaned := ""
	for line in shader_source.split("\n"):
		if String(line).strip_edges().begins_with("#[compute]"):
			continue
		cleaned += String(line) + "\n"
	if cleaned.strip_edges().is_empty():
		reason = "compute shader 源为空"
		return false
	# --- 运行时编译 compute GLSL ------------------------------------------
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute = cleaned
	var spirv: RDShaderSPIRV = _rd.shader_compile_spirv_from_source(source, false)
	if spirv == null:
		reason = "shader_compile_spirv_from_source 返回 null"
		return false
	var compile_error := spirv.compile_error_compute.strip_edges()
	if not compile_error.is_empty():
		reason = "compute 编译失败: " + compile_error.substr(0, 220)
		return false
	_shader = _rd.shader_create_from_spirv(spirv)
	if _shader == RID():
		reason = "shader_create_from_spirv 失败"
		return false
	# --- 缓冲区 ------------------------------------------------------------
	var floats := PackedFloat32Array()
	floats.resize(_count * 4)
	for i in _count:
		var position: Vector3 = initial_positions[i] if i < initial_positions.size() else Vector3.ZERO
		floats[i * 4] = position.x
		floats[i * 4 + 1] = position.y
		floats[i * 4 + 2] = position.z
		floats[i * 4 + 3] = 1.0
	_boids_buffer = _rd.storage_buffer_create(floats.to_byte_array().size(), floats.to_byte_array())
	if _boids_buffer == RID():
		reason = "storage_buffer_create 失败"
		return false
	_params.resize(PARAMS_FLOATS)
	_params_buffer = _rd.uniform_buffer_create(_params.size() * 4, _params.to_byte_array())
	if _params_buffer == RID():
		reason = "uniform_buffer_create 失败"
		return false

	var params_uniform := RDUniform.new()
	params_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	params_uniform.binding = 0
	params_uniform.add_id(_params_buffer)
	var boids_uniform := RDUniform.new()
	boids_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	boids_uniform.binding = 1
	boids_uniform.add_id(_boids_buffer)
	_uniform_set = _rd.uniform_set_create([params_uniform, boids_uniform], _shader, 0)
	if _uniform_set == RID():
		reason = "uniform_set_create 失败"
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	if _pipeline == RID():
		reason = "compute_pipeline_create 失败"
		return false
	available = true
	return true


## 逐帧 dispatch（位置在 GPU 上推进）。active_count 供性能回退时缩小活跃 boid 数。
func step(delta: float, wind_direction: Vector2, wind_strength: float,
		layer_base: float, layer_top: float, swarm_radius: float,
		active_count: int = -1) -> void:
	if not available:
		return
	_time += minf(delta, 0.1)
	var simulated := _count if active_count < 0 else clampi(active_count, 0, _count)
	var wind := Vector3(wind_direction.x, 0.0, wind_direction.y).normalized() * (3.0 + wind_strength * 9.0)
	_params[0] = wind.x
	_params[1] = wind.y
	_params[2] = wind.z
	_params[3] = _time
	_params[4] = layer_base
	_params[5] = layer_top
	_params[6] = minf(delta, 0.1)
	_params[7] = float(simulated)
	_params[8] = swarm_radius
	_params[9] = 0.0
	_params[10] = 0.0
	_params[11] = 0.0
	_rd.buffer_update(_params_buffer, 0, _params.size() * 4, _params.to_byte_array())
	var groups := int(ceil(float(simulated) / 64.0))
	var compute_list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(compute_list, _pipeline)
	_rd.compute_list_bind_uniform_set(compute_list, _uniform_set, 0)
	_rd.compute_list_dispatch(compute_list, groups, 1, 1)
	_rd.compute_list_end()


## 回读位置（只回读渲染需要的前 limit 个），供 MultiMesh 使用。
func read_positions(limit: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	if not available:
		return result
	var read_count := mini(mini(limit, READ_LIMIT), _count)
	if read_count <= 0:
		return result
	var bytes := _rd.buffer_get_data(_boids_buffer, 0, read_count * 16)
	if bytes.size() < read_count * 16:
		return result
	var floats := bytes.to_float32_array()
	result.resize(read_count)
	for i in read_count:
		result[i] = Vector3(floats[i * 4], floats[i * 4 + 1], floats[i * 4 + 2])
	return result


func release() -> void:
	if _rd == null:
		return
	if _pipeline != RID():
		_rd.free_rid(_pipeline)
	if _uniform_set != RID():
		_rd.free_rid(_uniform_set)
	if _params_buffer != RID():
		_rd.free_rid(_params_buffer)
	if _boids_buffer != RID():
		_rd.free_rid(_boids_buffer)
	if _shader != RID():
		_rd.free_rid(_shader)
	_rd = null
	available = false
