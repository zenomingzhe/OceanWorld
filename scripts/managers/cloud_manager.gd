extends Node3D
## Volumetric sky and cloud layers. The main scene supplies the sun before _ready().
## 架构：
##   - 密度场：scripts/sky/cloud_density.gd 启动时用 FastNoiseLite 在 CPU 烘焙
##     ImageTexture3D（替代「compute shader 写 3D 纹理」方案，headless 安全）。
##   - 渲染：CloudShell（反立方体）+ shaders/volumetric_cloud_raymarch.gdshader，
##     逐像素在世界空间云层板里积分；curl 噪声负责漂移/呼吸（不重传纹理）。
##   - boid：scripts/sky/cloud_boids.gd（CPU 空间哈希 + 分片），
##     >5000 时尝试 scripts/sky/cloud_gpu_boids.gd + shaders/cloud_boids_compute.glsl。
##   - 颜色：全部在 set_time_of_day() 里按昼夜算出，天气再整体压暗/增厚；
##     shader 只接受 uniform，不硬编码世界观色调。
##   - 性能回退顺序（需求 7）：先降 raymarch 步数 → 再降 boid 数 → 最后才降覆盖度。

const DENSITY_SCRIPT := preload("res://scripts/sky/cloud_density.gd")
const BOIDS_SCRIPT := preload("res://scripts/sky/cloud_boids.gd")
const GPU_BOIDS_SCRIPT := preload("res://scripts/sky/cloud_gpu_boids.gd")
const CLOUD_SHADER := preload("res://shaders/volumetric_cloud_raymarch.gdshader")
const COMPUTE_SHADER_PATH := "res://shaders/cloud_boids_compute.glsl"

const TAU_F := 6.28318530718

## 反立方体（相机在内部）。必须小于相机 far(12000)，这里 6000 足够覆盖全屏。
const SHELL_SIZE := 6000.0
## 云密度域在世界空间覆盖的边长（与 cloud_density.VOLUME_WORLD_SIZE 一致）。
const VOLUME_WORLD_SIZE := 2400.0
## Smooth the weather system’s 10 Hz updates between rendered frames.
const WEATHER_TAU := 0.32
## boid 的 MultiMesh 每 3 帧刷新一次（boid 移动慢，没必要每帧重建缓冲）。
const BOID_RENDER_EVERY := 3
## 性能回退目标帧率与采样窗口。
## VISUAL_QA S13 / GAMEPLAY_QA QA-08：1080p HIGH 下水面之上帧率不达标，云是单一
## 最大开销。把预设的 raymarch 步数整体压到 0.68 倍（HIGH 84→57），并把密度
## 纹理分辨率压到 0.75 倍（64→48，体素数降到 42%，烘焙与采样缓存都更省）。
## 如果将来 settings_manager 的 QUALITY_PRESETS 直接改成 S13 建议值（84→56），
## 必须同时把这两个系数改回 1.0，否则会重复打折。
const STEPS_SCALE := 0.68
const RESOLUTION_SCALE := 0.75
const MIN_CLOUD_STEPS := 32
const MAX_CLOUD_STEPS := 76
const PERF_TARGET_FPS := 55.0
const PERF_WINDOW_SAMPLES := 45

# --- 场景节点 ---------------------------------------------------------------

var _shell: MeshInstance3D
var _boids_node: MultiMeshInstance3D

# --- 被 CLOUD_SHADER 的 uniform 驱动 ---------------------------------------

var _material: ShaderMaterial
var _puff_material: StandardMaterial3D
var sun: DirectionalLight3D

# --- 子模块 -----------------------------------------------------------------

var _density = null
var _boids = null
var _gpu_boids = null

# --- 画质 / 性能 ------------------------------------------------------------

var _headless := false
var _ready_done := false
var _debug := false
var _base_steps := 84
var _effective_steps := 84
var _resolution := 64
var _boid_limit := 2000
var _perf_level := 0
var _perf_cooldown := 0.0
var _fps_sum := 0.0
var _fps_samples := 0
var _fps_average := 60.0

# --- 状态 -------------------------------------------------------------------

var _time_of_day := 0.35
var _time_seconds := 0.0
var _wind_direction := Vector2(1.0, 0.0)
var _wind_strength := 1.0
var _wind_scroll := Vector3.ZERO
var _underwater_forced := false
var _current := {}
var _target := {}
## 日照强度 0..1（set_time_of_day 计算）：夜里云絮/云体必须跟着变暗，
## 否则 boid 云絮会用白天亮色在星空上糊出一层灰白（"晚上天空是白的"的一半原因）。
var _daylight_factor := 1.0
## 云絮数量随云量缩放：晴天只有零星几团，风暴才铺满（旧版恒为 2000 片）。
var _boid_weather_scale := 1.0
var _camera_below_surface := false

# --- 风暴闪电（GAMEPLAY_QA QA-07：风暴要有可见表现，不只是一层灰滤镜） ---
var _lightning := 0.0
var _lightning_wait := 6.0
var _rng := RandomNumberGenerator.new()

# --- 光照（set_time_of_day 计算，天气再修饰） -------------------------------

var _sun_direction := Vector3(0.0, 0.7, 0.4)
var _sun_color := Color(1.0, 0.97, 0.92)
var _ambient_top := Color(0.42, 0.58, 0.78)
var _ambient_bottom := Color(0.22, 0.26, 0.34)
var _scatter_color := Color(0.93, 0.95, 0.99)
var _time_lighting := {}
var _render_frame := 0
var _debug_timer := 0.0


# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_debug = OS.get_environment("OW_CLOUD_DEBUG") == "1"
	_shell = get_node_or_null("CloudShell") as MeshInstance3D
	_boids_node = get_node_or_null("Boids") as MultiMeshInstance3D
	if _shell == null:
		_shell = MeshInstance3D.new()
		_shell.name = "CloudShell"
		add_child(_shell)
	if _boids_node == null:
		_boids_node = MultiMeshInstance3D.new()
		_boids_node.name = "Boids"
		add_child(_boids_node)
	_apply_quality_preset()
	_build_shell()
	_billboards_only = OS.get_environment("OW_CLOUD_MODE") == "billboard"
	if _billboards_only:
		_build_billboards()
	_build_density()
	if OS.get_environment("OW_SELFTEST") == "cloud":
		_run_cloud_selftest()
		return
	var preset: Dictionary = WeatherTimeSystem.WEATHER.cloudy
	set_conditions(preset.coverage, preset.rain, preset.fog, true)
	_build_boids()
	_apply_time_of_day()
	_ready_done = true
	_rng.randomize()
	if SettingsManager != null and SettingsManager.has_signal("quality_changed"):
		SettingsManager.quality_changed.connect(_on_quality_changed)
	if not _headless:
		# GPU boid 路径要等第一帧 RenderingDevice 就绪；失败一次即回退 CPU。
		call_deferred("_maybe_try_gpu_boids")


func _exit_tree() -> void:
	# 只有 ULTRA(>5000) 才会创建 RenderingDevice 资源；退出时归还，避免 RID 泄漏。
	if _gpu_boids != null:
		_gpu_boids.release()
		_gpu_boids = null


# ---------------------------------------------------------------------------
# 公开 API
# ---------------------------------------------------------------------------

## 昼夜：0=午夜，0.25=日出，0.5=正午，0.75=日落。
func set_time_of_day(t: float) -> void:
	_time_of_day = clampf(t, 0.0, 1.0)
	_apply_time_of_day()


## All inputs come from the same interpolated weather front, even if B is
## pressed halfway through the previous change.
func set_conditions(cover: float, rain: float, mist: float, immediate := false) -> void:
	var fog := smoothstep(0.42, 0.85, mist)
	_target = {
		"coverage": cover, "storm": rain, "fog": fog,
		"base": lerpf(860.0, 625.0, rain), "top": lerpf(1840.0, 2370.0, cover),
		"extinction": lerpf(0.016, 0.034, cover), "detail": lerpf(0.48, 0.21, cover)
	}
	if immediate:
		_reset_state_instant()


## 风向：Vector2(x, z)。strength 0..4 左右，1 = 正常风。
func set_wind(direction: Vector2, strength: float) -> void:
	if direction.length_squared() > 0.0001:
		_wind_direction = direction.normalized()
	_wind_strength = clampf(strength, 0.0, 4.0)
	if _boids != null:
		_boids.set_wind(_wind_direction, _wind_strength)


func get_coverage() -> float:
	if _current.is_empty():
		return 0.0
	return float(_current.get("coverage", 0.0))


func stats() -> Dictionary:
	var boid_count := 0
	if _boids != null:
		boid_count = int(_boids.active_count)
	return {
		"boids": boid_count,
		"coverage": get_coverage(),
		"quality": _effective_steps,
	}


## 需求 8：水下隐藏云壳，出水恢复。父级应把玩家 water_state_changed 接过来。
func set_underwater(value: bool) -> void:
	_underwater_forced = value
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_update_visibility(camera)


# ---------------------------------------------------------------------------
# 构建
# ---------------------------------------------------------------------------

func _apply_quality_preset() -> void:
	var preset: Dictionary = {}
	if SettingsManager != null:
		preset = SettingsManager.quality_preset()
	_base_steps = clampi(int(round(float(preset.get("cloud_steps", 84)) * STEPS_SCALE)),
		MIN_CLOUD_STEPS, MAX_CLOUD_STEPS)
	_resolution = maxi(24, int(round(float(preset.get("cloud_resolution", 64)) * RESOLUTION_SCALE)))
	_boid_limit = int(preset.get("boids", 2000))
	# 调试/回归用：允许临时覆盖 boid 数量（例如强制 GPU 路径测试）。
	var override := OS.get_environment("OW_CLOUD_BOIDS")
	if not override.is_empty():
		_boid_limit = maxi(0, int(override))
	# 调试/性能 A/B 用：直接覆盖 raymarch 步数与密度纹理分辨率。
	var steps_override := OS.get_environment("OW_CLOUD_STEPS")
	if not steps_override.is_empty():
		_base_steps = clampi(int(steps_override), 8, 160)
	var res_override := OS.get_environment("OW_CLOUD_RESOLUTION")
	if not res_override.is_empty():
		_resolution = clampi(int(res_override), 8, 128)
	_effective_steps = _base_steps


## C-08（渲染侧）：画质档位切换后运行时重新应用云参数，不必重启。
func _on_quality_changed(_tier: int) -> void:
	if not _ready_done:
		return
	var previous_resolution := _resolution
	var previous_limit := _boid_limit
	_apply_quality_preset()
	if _resolution != previous_resolution:
		_build_density()
	if _resolution != previous_resolution or previous_limit != _boid_limit:
		# The simulation holds the density field and buffers sized for this tier.
		if _gpu_boids != null:
			_gpu_boids.release()
			_gpu_boids = null
		_build_boids()
		call_deferred("_maybe_try_gpu_boids")
	_apply_perf_level()
	if _debug:
		print("[Clouds] quality changed -> steps=%d resolution=%d boids=%d"
			% [_base_steps, _resolution, _boid_limit])


func _build_shell() -> void:
	_shell.mesh = null
	var box := BoxMesh.new()
	box.size = Vector3(SHELL_SIZE, SHELL_SIZE, SHELL_SIZE)
	_shell.mesh = box
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var material := ShaderMaterial.new()
	material.shader = CLOUD_SHADER
	var noise := FastNoiseLite.new()
	noise.seed = 28413
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.54
	var field := NoiseTexture2D.new()
	field.noise = noise
	field.seamless = true
	field.generate_mipmaps = true
	material.set_shader_parameter("cloud_field", field)
	# The haze at grazing angles also covers distant waves. Rain draws last.
	material.render_priority = 2
	_shell.material_override = material
	_material = material
	_shell.visible = not _headless


func _build_density() -> void:
	_density = DENSITY_SCRIPT.new()
	if _headless:
		return
	var ok: bool = _density.build(_resolution)
	if not ok:
		print("[Clouds] 密度场烘焙失败：%s（回退为无云壳绘制）" % _density.error)


func _build_boids() -> void:
	_boids = BOIDS_SCRIPT.new()
	var base_y := float(_current.get("base", 620.0))
	var top_y := float(_current.get("top", 1700.0))
	if _density != null and _density.texture != null:
		_boids.setup(_boid_limit, _density, base_y, top_y)
	else:
		_boids.setup(0, null, base_y, top_y)
	_boids.set_wind(_wind_direction, _wind_strength)
	_build_puff_render()


func _build_puff_render() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _make_puff_texture()
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.075)
	material.render_priority = 0
	material.disable_receive_shadows = true
	material.no_depth_test = false
	_puff_material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	_boids_node.multimesh = multimesh
	_boids_node.material_override = material
	_boids_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boids_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_boids_node.visible = not _headless


## 程序化云絮贴图：径向软边 + 一点噪声，避免 MultiMesh 方块感。
func _make_puff_texture() -> ImageTexture:
	var size := 64
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var center := float(size) * 0.5
	for y in size:
		for x in size:
			var dx := (float(x) + 0.5 - center) / center
			var dy := (float(y) + 0.5 - center) / center
			var distance := sqrt(dx * dx + dy * dy)
			var alpha := clampf(1.0 - distance, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			var wobble := 0.78 + 0.22 * sin(float(x) * 0.9 + float(y) * 0.37)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(alpha * wobble, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


# ---------------------------------------------------------------------------
# 每帧
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _headless or not _ready_done:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_time_seconds += delta
	_update_wind_drift(delta)
	_update_camera_follow(camera)
	if _billboard_node != null:
		_update_billboards(camera)
	_update_weather(delta)
	_update_lightning(delta)
	_update_boids(delta)
	_update_visibility(camera)
	_push_uniforms()
	_update_perf(delta)
	_update_debug(delta)


## Cloud illumination and sound share one event. Farther claps arrive later.
func _update_lightning(delta: float) -> void:
	var storm := float(_current.get("storm", 0.0)) if not _current.is_empty() else 0.0
	if _lightning > 0.0:
		_lightning = maxf(0.0, _lightning - delta * 3.7)
	if storm < 0.76:
		_lightning = 0.0
		_lightning_wait = 4.0
		return
	_lightning_wait -= delta
	if _lightning_wait <= 0.0:
		_lightning = _rng.randf_range(0.65, 1.0)
		_lightning_wait = _rng.randf_range(9.5, 21.)
		AudioManager.thunder_after(lerpf(3.35, .8, inverse_lerp(.65, 1., _lightning)), _lightning)


func _update_camera_follow(camera: Camera3D) -> void:
	if camera == null:
		return
	if _shell != null:
		_shell.global_position = camera.global_position
	if _boids_node != null:
		_boids_node.global_position = Vector3(camera.global_position.x, 0.0, camera.global_position.z)


## 风把密度纹理的 UV 推走（uv 单位/秒 = 风速 / 密度域边长）。
func _update_wind_drift(delta: float) -> void:
	var wind_speed := 6.0 + _wind_strength * 16.0
	_wind_scroll += Vector3(_wind_direction.x, 0.0, _wind_direction.y) \
		* (wind_speed / VOLUME_WORLD_SIZE) * delta


func _update_weather(delta: float) -> void:
	if _current.is_empty():
		_reset_state_instant()
		return
	var blend := 1.0 - exp(-delta / WEATHER_TAU)
	for key in _current.keys():
		var name := String(key)
		if _target.has(name):
			_current[name] = lerpf(float(_current[name]), float(_target[name]), blend)
	if _boids != null:
		_boids.set_layer(float(_current["base"]), float(_current["top"]))
	# 云絮数量跟着云量走：晴天只剩零星几团，风暴才铺满整层。
	var target_scale := _puff_visibility()
	if absf(target_scale - _boid_weather_scale) > 0.02 or (target_scale == 0.0 and _boid_weather_scale > 0.0):
		_boid_weather_scale = target_scale
		_apply_perf_level()
	_refresh_lighting()


## Dense low clouds conceal the high layer. Stop simulating obscured wisps
## in the same proportion as the raymarch fades out.
func _puff_visibility() -> float:
	var occlusion := maxf(float(_current["storm"]), float(_current["fog"]))
	return smoothstep(0.08, 0.62, float(_current["coverage"])) * (1.0 - smoothstep(0.46, 0.98, occlusion))


func _update_boids(delta: float) -> void:
	if _boids == null or _boids.active_count == 0:
		return
	if _gpu_boids != null and _gpu_boids.available:
		_gpu_boids.step(delta, _wind_direction, _wind_strength,
			float(_current["base"]), float(_current["top"]),
			_boids.get_swarm_radius(), _boids.active_count)
		_render_frame += 1
		if _render_frame % BOID_RENDER_EVERY == 0:
			_boids.override_positions = _gpu_boids.read_positions(_boids.get_puff_budget())
			_boids.use_override = not _boids.override_positions.is_empty()
			_fill_boids()
		return
	_boids.update(delta)
	_render_frame += 1
	if _render_frame % BOID_RENDER_EVERY == 0:
		_fill_boids()


func _fill_boids() -> void:
	if _boids == null or _boids_node == null:
		return
	# 云絮尺寸/颜色：取环境光与太阳的混合，再按日照强度整体压暗。
	# 旧版这里用 45% 的白天亮色 _scatter_color，且 material.albedo_color 又被
	# 乘一遍 tint —— 夜里 2000 片云絮在星空上糊成灰白色（"夜空发白"的一半原因）。
	var tint := _ambient_top.lerp(_scatter_color, 0.38).lerp(_sun_color, 0.22)
	tint = _scale_color(tint, lerpf(0.10, 1.0, _daylight_factor))
	tint.a = 1.0
	_boids.fill_multimesh(_boids_node.multimesh, 34.0, 92.0, tint)
	if _puff_material != null:
		# RGB 由 MultiMesh 顶点色承担；这里只留 alpha（双重相乘会把云絮压成黑团）。
		_puff_material.albedo_color = Color(1.0, 1.0, 1.0, 0.075)


func _update_visibility(camera: Camera3D) -> void:
	var underwater := _underwater_forced
	# 必须用滞回：水面波浪振幅约 ±1.25 m，玩家浮在水面时相机高度会随浪上下摆动。
	# 之前这里是硬阈值 -0.05 m，浪一压就把云隐藏、浪一抬又恢复 —— 玩家感受到的就是
	# "抬头看天、低头再看，云没了"（云明明在天上，却和相机高低有关）。
	# 现在：真正沉到水面下 0.9 m 才隐藏，回到 -0.15 m 以上才恢复。
	if camera != null:
		# 用**真实波面高度**判定，而不是世界 y = 0：波浪振幅约 ±1.25 m，玩家浮在
		# 水面时相机 y 会随浪摆到 -1.16 m 去，固定阈值必然误判（这就是玩家看到的
		# “抬头看天、低头再看，云没了”）。
		if _camera_submerged(camera.global_position):
			underwater = true
	if _shell != null:
		_shell.visible = not underwater and not _billboards_only
	if _billboard_node != null:
		_billboard_node.visible = not underwater and _billboards_only
	if _boids_node != null:
		# 云量低到几乎无云时连 MultiMesh 一起隐藏（省掉大量透明面片的绘制）。
		_boids_node.visible = not underwater and _boid_weather_scale > 0.05


func _push_uniforms() -> void:
	if _material == null:
		return
	var coverage := float(_current["coverage"])
	_material.set_shader_parameter("density_volume", _density.texture if _density != null else null)
	_material.set_shader_parameter("volume_scale", 1.0 / VOLUME_WORLD_SIZE)
	_material.set_shader_parameter("time_seconds", _time_seconds)
	_material.set_shader_parameter("coverage", coverage)
	_material.set_shader_parameter("fog_bank", float(_current["fog"]))
	_material.set_shader_parameter("daylight", _daylight_factor)
	_material.set_shader_parameter("layer_base", float(_current["base"]))
	_material.set_shader_parameter("layer_top", float(_current["top"]))
	_material.set_shader_parameter("extinction", float(_current["extinction"]))
	_material.set_shader_parameter("detail_erosion", float(_current["detail"]))
	_material.set_shader_parameter("wind_scroll", _wind_scroll)
	_material.set_shader_parameter("sun_direction", _sun_direction)
	_material.set_shader_parameter("sun_color", _sun_color)
	_material.set_shader_parameter("ambient_top", _ambient_top)
	_material.set_shader_parameter("ambient_bottom", _ambient_bottom)
	_material.set_shader_parameter("cloud_scatter_color", _scatter_color)
	# 风暴云是平坦的过cast层：不需要晴积云那么多步进与光照采样。按风暴权重降
	# 步数 + 把太阳透射采样降到 1 次（视觉上只是云底更平，换回来的是帧率）。
	# 这是 1080p 风暴预设从 <40 fps 回到 ≥50 fps 的关键（云壳全屏，步数是最大开销）。
	var storm_norm := clampf(float(_current.get("storm", 0.0)), 0.0, 1.0)
	var steps_uniform := int(round(float(_effective_steps) * lerpf(0.92, 0.47, storm_norm)))
	_material.set_shader_parameter("raymarch_steps", maxi(steps_uniform, 18))
	_material.set_shader_parameter("light_taps", 1 if storm_norm > 0.45 else 2)
	# 风暴：压暗云体 + 闪电闪光（GAMEPLAY_QA QA-07）。
	var storm_uniform := storm_norm
	if OS.get_environment("OW_CLOUD_NO_STORM") == "1":
		storm_uniform = 0.0
	_material.set_shader_parameter("storm_amount", storm_uniform)
	_material.set_shader_parameter("lightning_flash", 0. if SettingsManager.get_value("motion_reduction", false) else _lightning * .48)


# ---------------------------------------------------------------------------
# 天气 / 光照
# ---------------------------------------------------------------------------

func _reset_state_instant() -> void:
	_current = _target.duplicate(true)
	_boid_weather_scale = _puff_visibility()
	if _boids != null:
		_boids.set_layer(float(_current["base"]), float(_current["top"]))
		_apply_perf_level()


## 昼夜光照：所有颜色从此函数产出（shader 不硬编码）。
func _apply_time_of_day() -> void:
	var t := _time_of_day
	var elevation := sin((t - 0.25) * TAU_F)            # -1=夜, 0=地平线, 1=正午
	var altitude := asin(clampf(elevation, -1.0, 1.0))
	var daylight := clampf((elevation + 0.12) / 0.55, 0.0, 1.0)
	daylight = daylight * daylight * (3.0 - 2.0 * daylight)
	_daylight_factor = daylight
	var horizon := clampf(1.0 - absf(elevation) / 0.34, 0.0, 1.0)
	var sunrise := t < 0.5

	# 太阳直射色：夜近黑 → 地平线暖 → 正午白蓝。
	var night_sun := Color(0.055, 0.075, 0.14)
	var noon_sun := Color(1.0, 0.975, 0.93)
	var horizon_sun := Color(1.0, 0.56, 0.24) if sunrise else Color(1.0, 0.30, 0.14)
	var sun_color := night_sun.lerp(noon_sun, daylight)
	sun_color = sun_color.lerp(horizon_sun, horizon * (0.30 + 0.70 * daylight))
	sun_color = _scale_color(sun_color, lerpf(0.10, 1.75, daylight))

	# 天穹环境（云顶）：夜深蓝 → 白天淡蓝，日出日落染暖。
	# 黄金时刻暖光权重：只看太阳高度，**不能乘以 daylight**。日出时 daylight 只有
	# 0.26，乘进去后暖色只剩 0.09，云会一直是蓝的（截图里就是这样）。
	var warm := horizon * clampf((elevation + 0.10) / 0.20, 0.0, 1.0)
	var ambient_top := Color(0.300, 0.340, 0.460).lerp(Color(0.55, 0.70, 0.88), daylight)
	ambient_top = ambient_top.lerp(Color(0.94, 0.62, 0.44), warm * 0.50)
	ambient_top = _scale_color(ambient_top, lerpf(0.78, 1.0, daylight))
	# 云底环境：更暗、更冷，日出日落时带一点暖反弹。
	var ambient_bottom := Color(0.200, 0.230, 0.320).lerp(Color(0.28, 0.34, 0.45), daylight)
	ambient_bottom = ambient_bottom.lerp(Color(0.55, 0.30, 0.20), warm * 0.48)
	ambient_bottom = _scale_color(ambient_bottom, lerpf(0.80, 0.95, daylight))
	var scatter := Color(0.93, 0.95, 0.99).lerp(Color(1.0, 0.80, 0.66), warm * 0.45)
	# 云的反照基色必须跟日照一起变暗：它是 shader 里所有云体辐亮度的乘数，
	# 也是 boid 云絮的 tint 来源。夜里保持 0.93 白会把云染成发光的灰白团。
	scatter = _scale_color(scatter, lerpf(0.36, 1.0, daylight))

	# 太阳方向：默认按昼夜解析（日出 +X，正午天顶，日落 -X）。
	var azimuth := (t - 0.25) * TAU_F
	var horizontal := cos(altitude)
	_sun_direction = Vector3(horizontal * cos(azimuth), sin(altitude),
		horizontal * sin(azimuth)).normalized()
	# 若主场景提供了真实 Sun 节点，云的方向光与它对齐：这样云受光方向与海面
	# 高光一致；M6 转动太阳时云也会自动跟随（解析方向仅作为无 Sun 时的兜底）。
	if is_instance_valid(sun) and sun.is_inside_tree():
		var actual := sun.global_transform.basis.z.normalized()
		if actual.length_squared() > 0.5:
			_sun_direction = actual
	_time_lighting = {
		"sun_color": sun_color,
		"ambient_top": ambient_top,
		"ambient_bottom": ambient_bottom,
		"scatter": scatter,
	}
	_refresh_lighting()


func _scale_color(color: Color, scale: float) -> Color:
	return Color(clampf(color.r * scale, 0.0, 8.0),
		clampf(color.g * scale, 0.0, 8.0),
		clampf(color.b * scale, 0.0, 8.0), 1.0)


## 昼夜底色 + 天气压暗（storm 灰暗、fog 漫射）合成最终 uniform 颜色。
func _refresh_lighting() -> void:
	if _time_lighting.is_empty():
		return
	var storm := float(_current.get("storm", 0.0))
	var fog := float(_current.get("fog", 0.0))
	var sun_color: Color = _time_lighting["sun_color"]
	var ambient_top: Color = _time_lighting["ambient_top"]
	var ambient_bottom: Color = _time_lighting["ambient_bottom"]
	var scatter: Color = _time_lighting["scatter"]

	var storm_ambient := _scale_color(Color(0.34, 0.36, 0.40),
		lerpf(0.18, 1.0, _daylight_factor))
	var dim := lerpf(1.0, 0.34, storm) * lerpf(1.0, 0.62, fog)
	sun_color = sun_color.lerp(Color(sun_color.r * dim, sun_color.g * dim, sun_color.b * dim),
		clampf(storm * 0.9 + fog * 0.6, 0.0, 1.0))
	ambient_top = ambient_top.lerp(storm_ambient, clampf(storm * 0.72 + fog * 0.35, 0.0, 1.0))
	ambient_bottom = ambient_bottom.lerp(storm_ambient.darkened(0.35),
		clampf(storm * 0.75 + fog * 0.4, 0.0, 1.0))
	# 风暴的灰蓝不能把夜间云重新提亮：按日照强度缩放后再混入。
	scatter = scatter.lerp(_scale_color(Color(0.62, 0.64, 0.68),
		lerpf(0.16, 1.0, _daylight_factor)), storm * 0.55)

	# 夜间月光底光（加法）：云体的辐亮度主要由 sun_color 驱动，而它在夜里被压到
	# 近零，结果是纯黑剪影（用户报“晚上云是一个个黑块”）。这里按
	# (1 - 日照) 加一层冷蓝月光的散射/环境底光，保证云在夜里是暗蓝灰而不是黑洞。
	var moon := (1.0 - clampf(_daylight_factor, 0.0, 1.0)) * (1.0 - fog * 0.35)
	var moon_tint := Color(0.085, 0.110, 0.170)
	ambient_top = Color(ambient_top.r + moon_tint.r * moon, ambient_top.g + moon_tint.g * moon,
		ambient_top.b + moon_tint.b * moon, 1.0)
	ambient_bottom = Color(ambient_bottom.r + moon_tint.r * 0.70 * moon,
		ambient_bottom.g + moon_tint.g * 0.70 * moon,
		ambient_bottom.b + moon_tint.b * 0.70 * moon, 1.0)
	scatter = Color(scatter.r + moon_tint.r * 1.45 * moon, scatter.g + moon_tint.g * 1.45 * moon,
		scatter.b + moon_tint.b * 1.45 * moon, 1.0)

	_push_billboard_uniforms(sun_color, ambient_top, ambient_bottom)

	_sun_color = sun_color
	_ambient_top = ambient_top
	_ambient_bottom = ambient_bottom
	_scatter_color = scatter


# ---------------------------------------------------------------------------
# GPU boid 尝试（>5000 时）
# ---------------------------------------------------------------------------

func _maybe_try_gpu_boids() -> void:
	if _boids == null or _boid_limit <= 5000 or _headless:
		return
	if _gpu_boids != null and _gpu_boids.available:
		return
	_gpu_boids = GPU_BOIDS_SCRIPT.new()
	var ok: bool = _gpu_boids.try_initialize(_boids.positions, _boids.count, COMPUTE_SHADER_PATH)
	if ok:
		_boids.use_override = false
		print("[Clouds] GPU boid 计算路径已启用（%d boids, compute shader 编译成功）" % _boids.count)
	elif _gpu_boids.reason != "":
		# 只记录一次：绝不 printerr，headless 下更是静默回退。
		print("[Clouds] GPU boid 路径不可用，回退 CPU：%s" % _gpu_boids.reason)


# ---------------------------------------------------------------------------
# 性能回退仅减少采样步数和云絮数量，保留天气系统指定的覆盖度。
# ---------------------------------------------------------------------------

func _update_perf(delta: float) -> void:
	if _perf_cooldown > 0.0:
		_perf_cooldown -= delta
	_fps_sum += float(Engine.get_frames_per_second())
	_fps_samples += 1
	if _fps_samples < PERF_WINDOW_SAMPLES:
		return
	_fps_average = _fps_sum / float(_fps_samples)
	_fps_sum = 0.0
	_fps_samples = 0
	_evaluate_perf()


func _evaluate_perf() -> void:
	if _perf_cooldown > 0.0:
		return
	if _fps_average < PERF_TARGET_FPS and _perf_level < 6:
		_perf_level += 1
		_apply_perf_level()
		_perf_cooldown = 2.0
	elif _fps_average > 59.0 and _perf_level > 0:
		_perf_level -= 1
		_apply_perf_level()
		_perf_cooldown = 3.0


func _apply_perf_level() -> void:
	# Recompute both budgets on every change so stepping back up restores
	# the correct count, even as the weather changes mid-recovery.
	var step_scale := float([1.0, 0.78, 0.58, 0.58, 0.58, 0.58, 0.50][_perf_level])
	_effective_steps = maxi(24, roundi(_base_steps * step_scale))
	if _boids != null:
		var scale_factor := float([1.0, 1.0, 1.0, 0.62, 0.32, 0.16, 0.10][_perf_level])
		_boids.set_active_count(roundi(_boid_limit * _boid_weather_scale * scale_factor))
	if _debug:
		print("[Clouds] perf level=%d fps=%.1f steps=%d boids=%d" % [
			_perf_level, _fps_average, _effective_steps,
			_boids.active_count if _boids != null else 0])


# ---------------------------------------------------------------------------
# 调试（仅 OW_CLOUD_DEBUG=1 时输出，正常启动路径无任何打印）
# ---------------------------------------------------------------------------

func _update_debug(delta: float) -> void:
	if not _debug:
		return
	_debug_timer += delta
	if _debug_timer < 1.0:
		return
	_debug_timer = 0.0
	print("[Clouds] fps=%d avg=%.1f steps=%d boids=%d coverage=%.2f res=%d rain=%.2f fog=%.2f"
		% [Engine.get_frames_per_second(), _fps_average, _effective_steps,
			_boids.active_count if _boids != null else 0, get_coverage(),
			_resolution, _current["storm"], _current["fog"]])
	print("[Clouds] light sun=%s ambient_top=%s ambient_bottom=%s scatter=%s daylight=%.2f"
		% [str(_sun_color), str(_ambient_top), str(_ambient_bottom),
			str(_scatter_color), _daylight_factor])

## 相机是否真的在水面以下（相对**当地波面**，带滞回）。
##
## 不能用世界 y=0 当判据：波浪振幅约 ±1.25 m，玩家浮在水面时相机 y 会随浪
## 摆到 -1.16 m，固定阈值会在浪谷把云隐藏、浪峰又显示出来 —— 玩家看到的就是
## 「抬头看天、低头再看，云没了」。
func _camera_submerged(camera_position: Vector3) -> bool:
	var wave_y := WaveModel.height_at(camera_position.x, camera_position.z, _time_seconds)
	var submersion := wave_y - camera_position.y
	if submersion > 0.9:
		_camera_below_surface = true
	elif submersion < 0.2:
		_camera_below_surface = false
	return _camera_below_surface


## `OW_SELFTEST=cloud`：验证"贴着水面时云不会因为波浪起伏而闪没"。
func _run_cloud_selftest() -> void:
	var failures := 0
	for index in range(16):
		var x := float(index) * 6.5
		var wave_y := WaveModel.height_at(x, 0.0, _time_seconds)
		_camera_below_surface = false
		var above_hidden := _camera_submerged(Vector3(x, wave_y + 0.35, 0.0))
		_camera_below_surface = false
		var below_shown := not _camera_submerged(Vector3(x, wave_y - 1.2, 0.0))
		if above_hidden or below_shown:
			failures += 1
	print("SELFTEST_CLOUD samples=16 failures=%d result=%s"
		% [failures, "PASS" if failures == 0 else "FAIL"])
	get_tree().quit()
# ---------------------------------------------------------------------------
# Billboard 积云片（混合方案里负责"看得见的云朵轮廓"的那一半）
# ---------------------------------------------------------------------------

const BILLBOARD_SHADER := preload("res://shaders/cloud_billboard.gdshader")
## 网格边长：13×13 = 169 片云铺满相机周围一个 3.6 km 的循环网格。
const BILLBOARD_GRID := 19
const BILLBOARD_CELL := 7000.0
const BILLBOARD_LAYER_BASE := 900.0
const BILLBOARD_LAYER_SPAN := 720.0
const BILLBOARD_MIN_SCALE := 170.0
const BILLBOARD_MAX_SCALE := 820.0

var _billboard_node: MultiMeshInstance3D
var _billboard_material: ShaderMaterial
## 每片云的静态属性：x/z（循环网格基准）、y（层高）、尺寸、种子、滚转。
var _billboard_static := PackedFloat32Array()
## true 时隐藏体积云壳，只留 billboard（A/B 对比与性能兜底用）。
var _billboards_only := false


func _build_billboards() -> void:
	if _headless:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_billboard_material = ShaderMaterial.new()
	_billboard_material.shader = BILLBOARD_SHADER
	# 在体积壳之前绘制，让云壳的雾化层盖在云片之上，产生"大气包裹感"。
	_billboard_material.render_priority = -1

	var count := BILLBOARD_GRID * BILLBOARD_GRID
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = count

	_billboard_node = MultiMeshInstance3D.new()
	_billboard_node.name = "CloudBillboards"
	_billboard_node.multimesh = multimesh
	_billboard_node.material_override = _billboard_material
	_billboard_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_billboard_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_billboard_node)

	# 静态属性只生成一次：位置在循环网格上抖动，尺寸/层高/种子随机。
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xC10DD
	var spacing := BILLBOARD_CELL / float(BILLBOARD_GRID)
	_billboard_static.resize(count * 6)
	for index in range(count):
		var gx := index % BILLBOARD_GRID
		var gz := index / BILLBOARD_GRID
		var base := index * 6
		_billboard_static[base + 0] = (float(gx) + rng.randf_range(-0.34, 0.34)) * spacing
		_billboard_static[base + 1] = (float(gz) + rng.randf_range(-0.34, 0.34)) * spacing
		_billboard_static[base + 2] = BILLBOARD_LAYER_BASE + rng.randf() * BILLBOARD_LAYER_SPAN
		_billboard_static[base + 3] = lerpf(BILLBOARD_MIN_SCALE, BILLBOARD_MAX_SCALE,
			pow(rng.randf(), 1.7))
		_billboard_static[base + 4] = rng.randf()
		_billboard_static[base + 5] = rng.randf()


## 每帧把云片循环到相机周围：超出半个网格就绕回另一侧，所以云层看起来是
## 无限的，跟着玩家走但不会跟着玩家"平移"（那样云会像贴在挡风玻璃上）。
func _update_billboards(camera: Camera3D) -> void:
	if _billboard_node == null or camera == null:
		return
	var multimesh := _billboard_node.multimesh
	if multimesh == null:
		return
	var camera_position := camera.global_position
	var half := BILLBOARD_CELL * 0.5
	var coverage := clampf(float(_current.get("coverage", 0.3)), 0.0, 1.0)
	# 覆盖率低 -> 阈值高，只有最"实"的那些云片出现；覆盖率 1 -> 全部出现。
	# 出现的云片比例必须**随覆盖率递增**。上一版写成 lerpf(0.92, 0.18, coverage)，
	# 是反的：晴天反而有 80% 的云片出现、多云只有 51%，于是"晴"看起来像"多云"。
	# 用幂曲线拉开：晴 ≈ 8% 的云片（疏朗），多云 ≈ 42%，雾 ≈ 64%。
	var presence := pow(coverage, 1.35) * 0.95
	var size_boost := lerpf(0.82, 1.42, coverage)
	var count := multimesh.instance_count
	for index in range(count):
		var base := index * 6
		var world_x := _billboard_static[base + 0]
		var world_z := _billboard_static[base + 1]
		var rel_x := fposmod(world_x - camera_position.x + half, BILLBOARD_CELL) - half
		var rel_z := fposmod(world_z - camera_position.z + half, BILLBOARD_CELL) - half
		var position := Vector3(camera_position.x + rel_x,
			_billboard_static[base + 2], camera_position.z + rel_z)
		var scale_factor := _billboard_static[base + 3] * size_boost
		var basis := Basis.IDENTITY.scaled(Vector3.ONE * scale_factor)
		multimesh.set_instance_transform(index, Transform3D(basis, position))
		# 每片云的出现程度：种子 < 阈值则实体化，边界处线性淡出（不会突跳）。
		var seed_value := _billboard_static[base + 4]
		var fade := clampf((presence - seed_value) / 0.14, 0.0, 1.0)
		multimesh.set_instance_custom_data(index, Color(seed_value, fade,
			_billboard_static[base + 5], 0.0))


func _push_billboard_uniforms(sun_color: Color, ambient_top: Color,
		ambient_bottom: Color) -> void:
	if _billboard_material == null:
		return
	var coverage := clampf(float(_current.get("coverage", 0.3)), 0.0, 1.0)
	_billboard_material.set_shader_parameter("sun_color", sun_color)
	# 云底比天空环境更暗更冷；用 ambient_bottom 抬一点避免夜里变黑块。
	_billboard_material.set_shader_parameter("shade_color", ambient_bottom * 1.45)
	_billboard_material.set_shader_parameter("sky_color", ambient_top)
	_billboard_material.set_shader_parameter("sun_direction", _sun_direction)
	_billboard_material.set_shader_parameter("wind_phase", _time_seconds)
	_billboard_material.set_shader_parameter("puffiness", lerpf(0.30, 0.72, coverage))
	# 夜里云片要跟着压暗，否则星空上会浮着一层发光的棉花。
	_billboard_material.set_shader_parameter("brightness",
		lerpf(0.16, 0.86, _daylight_factor))
	_billboard_material.set_shader_parameter("opacity", lerpf(0.85, 1.0, coverage))
