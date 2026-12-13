extends Node
## Owns the single `Environment` and cross-fades it between the surface and
## underwater look. All colour decisions for the world live here (or in
## `weather_time_system.gd`), never hard-coded inside a shader.

const STAR_SHADER := preload("res://shaders/night_sky.gdshader")
## 星空球半径（米）：必须在相机 far(12000) 以内，且远大于海洋 clipmap 之外的地形。
const STAR_RADIUS := 9000.0

@export var surface_fog_color := Color("#a9c9de")
@export var underwater_fog_color := Color("#117889")
@export var underwater_background := Color("#073a51")
@export var shallow_ambient_color := Color(0.48, 0.7, 0.85)
@export var shallow_ambient_energy := 0.82
@export var shore_ambient_color := Color(0.90, 0.76, 0.55)
@export var shore_ambient_energy := 0.09
@export var shallow_fog_density := 0.020
@export var shallow_exposure := 0.95
@export var deep_exposure := 1.14
@export var shallow_saturation := 1.01
@export var deep_saturation := 0.95
@export var deep_fog_color := Color("#092741")
@export var deep_background := Color("#04152c")
@export var deep_ambient_color := Color("#3e748b")
@export var deep_grading_start := 13.0
@export var deep_grading_full := 62.0
@export var deep_ambient_energy := 0.63
@export var night_fog_color := Color("#0b1622")

@export var blend_speed := 3.2

var environment: Environment
var _target := 0.0
var _current := 0.0
var _base_ambient := 0.55
var _time_of_day := 0.35
var _weather_fog := 0.0

## 当前相机深度（米，平滑后）与深海系数 0..1（deep_grading_start 起算，
## deep_grading_full 饱和）。驱动环境雾/环境光/背景色/后处理的深海化。
var _depth_now := 0.0
## 相机当前是否在水下（由玩家上报）。
var _is_underwater := false
## 浅水判定（带滞回）：贴着水面时背景必须保持天空，否则 0.1 m 深度就会因为
## background_mode 切到 BG_COLOR 而让屏幕上半部露出近黑背景。
var _shallow_sky := false
const SHALLOW_ENTER_M := 2.0
const SHALLOW_EXIT_M := 3.0
var _deep_factor := 0.0

# --- 深海悬浮颗粒（marine snow） -------------------------------------------
## 水面以下一层极稀疏的缓慢下沉颗粒：深区没有它，画面会读成"黑色空腔"。
var _marine_snow: CPUParticles3D
var _snow_material: StandardMaterial3D

# --- 昼夜 / 黄金时刻 / 星空 -------------------------------------------------
var _daylight := 1.0
var _night_factor := 0.0
var _golden_factor := 0.0
## 天空地平线色（由 set_time_of_day 更新）：海面地平线裙边用它才能和天空接上。
var _sky_horizon := Color("#cfe4f0")
## 程序化天空的"基础"颜色（不含天气）。天气对天空的染色（雾霾/灰云）在
## _apply_blend 里做，必须回写进 ProceduralSkyMaterial，否则雾天的天空缝隙
## 仍是蓝色 —— 那就不是雾了。
var _sky_top_base := Color("#185a94")
var _sky_horizon_base := Color("#cfe4f0")
var _sky_ground_horizon_base := Color("#9dbfd4")
var _sky_ground_bottom_base := Color("#123049")
var _stars: MeshInstance3D
var _star_material: ShaderMaterial
var _star_elapsed := 0.0

var ocean: MeshInstance3D

# --- 天气光照 ---------------------------------------------------------------
## 天气的日照倍率（clear 1.0 / cloudy 0.74 / fog 0.55 / storm 0.42），由
## weather_time_system 推送：把"晴天/多云/风暴"的天空与环境光亮度拉开，
## 而不是只靠一层雾色滤镜。
var _weather_light := 1.0
# 备注：雨丝粒子由 `player_controller.gd` 统一负责（世界空间、只在水面以上、
# 只在风暴且强度足够时发射）。这里曾有一份重复的 StormRain 发射器，两个系统
# 同时开雨会让雨量翻倍、也让"下雨时在水下还能看到雨"更难排查 —— 已删除。

# --- 画质开关（来自 SettingsManager 预设；运行时按水上/水下裁剪） -----------
var _volumetric_fog_allowed := true
var _ssao_allowed := true


func setup(world_environment: WorldEnvironment) -> void:
	environment = _build_environment()
	world_environment.environment = environment
	_apply_blend(0.0)
	apply_quality()
	_build_starfield()
	_build_marine_snow()


func _build_environment() -> Environment:
	var env := Environment.new()

	# --- background ---------------------------------------------------------
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#1d5c94")
	sky_material.sky_horizon_color = Color("#a9cbdd")
	sky_material.ground_horizon_color = Color("#6f97ae")
	sky_material.ground_bottom_color = Color("#0b1e30")
	sky_material.sky_energy_multiplier = 1.0
	sky_material.ground_energy_multiplier = 0.5
	sky_material.sun_angle_max = 22.0
	sky_material.sun_curve = 0.14
	sky.sky_material = sky_material
	env.sky = sky
	env.background_color = underwater_background

	# --- ambient ------------------------------------------------------------
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = _base_ambient

	# --- tonemap / grading (HDR pipeline) -----------------------------------
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 2.45

	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.7
	env.ssao_power = 1.5

	env.ssr_enabled = false

	# --- fog ----------------------------------------------------------------
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = surface_fog_color
	env.fog_light_energy = 1.0
	env.fog_density = 0.00042
	env.fog_sky_affect = 0.22
	env.fog_aerial_perspective = 0.18

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0018
	env.volumetric_fog_albedo = Color("#cfe4f0")
	env.volumetric_fog_emission = Color("#0b2733")
	env.volumetric_fog_emission_energy = 0.25
	env.volumetric_fog_length = 320.0
	env.volumetric_fog_gi_inject = 0.8
	# VISUAL_QA S7: 各向异性 0.25 → 0.55，让光柱/浑浊有方向感（光从上面来）。
	env.volumetric_fog_anisotropy = 0.55

	# --- underwater absorption approximations ------------------------------
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 1.0

	return env


## 夜空球：只在夜间可见，跟着相机走（见 shaders/night_sky.gdshader 的说明）。
func _build_starfield() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = STAR_RADIUS
	sphere.height = STAR_RADIUS * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_star_material = ShaderMaterial.new()
	_star_material.shader = STAR_SHADER
	_star_material.render_priority = -2
	_stars = MeshInstance3D.new()
	_stars.name = "NightSky"
	_stars.mesh = sphere
	_stars.material_override = _star_material
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stars.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_stars.visible = false
	add_child(_stars)


## A small CPU simulation avoids allocating GPU particle buffers during dives.
func _build_marine_snow() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_marine_snow = CPUParticles3D.new()
	_marine_snow.name = "MarineSnow"
	_marine_snow.amount = 740
	_marine_snow.lifetime = 16.0
	_marine_snow.local_coords = false
	_marine_snow.preprocess = 11.0
	_marine_snow.emitting = false
	_marine_snow.visible = false
	_marine_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marine_snow.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_marine_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_marine_snow.emission_box_extents = Vector3(10.0, 7.5, 10.0)
	_marine_snow.direction = Vector3.DOWN
	_marine_snow.spread = 22.0
	_marine_snow.initial_velocity_min = 0.02
	_marine_snow.initial_velocity_max = 0.10
	_marine_snow.gravity = Vector3(0.0, -0.015, 0.0)
	_marine_snow.scale_amount_min = 0.35
	_marine_snow.scale_amount_max = 1.0
	var snow_dot := QuadMesh.new()
	snow_dot.size = Vector2(.052, .052)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,.31), Color(1,1,1,0)])
	gradient.offsets = PackedFloat32Array([0.0, .43, 1.0])
	var fleck := GradientTexture2D.new()
	fleck.gradient = gradient
	fleck.width = 32
	fleck.height = 32
	fleck.fill_from = Vector2(.5,.5)
	fleck.fill_to = Vector2(1,.5)
	fleck.fill = GradientTexture2D.FILL_RADIAL
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_texture = fleck
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = .35
	material.distance_fade_max_distance = 1.5
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.78, 0.90, 0.96, 0.50)
	material.disable_receive_shadows = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	snow_dot.material = material
	_snow_material = material
	_marine_snow.mesh = snow_dot
	add_child(_marine_snow)


func _update_marine_snow(_delta: float) -> void:
	if _marine_snow == null:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var underwater := _current > 0.55 and camera != null and camera.global_position.y < 0.2
	if underwater:
		var moved := _marine_snow.global_position.distance_squared_to(camera.global_position) > 144.0
		_marine_snow.global_position = camera.global_position
		if moved:
			_marine_snow.restart()
		# Vary opacity without restarting the simulation when the camera changes depth.
		_snow_material.albedo_color.a = lerpf(0.19, 0.71, _deep_factor)
	_marine_snow.visible = underwater
	_marine_snow.emitting = underwater


## 相机深度与深海系数。水深直接来自海洋的水面高度（含涌浪），因此 buoyancy
## 抖动不会让分级跳变；再做一次指数平滑。
func _update_depth(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var water_y := 0.0
	if ocean != null and ocean.has_method("water_height_at"):
		water_y = float(ocean.call("water_height_at", camera.global_position))
	var depth := maxf(0.0, water_y - camera.global_position.y)
	_depth_now = lerpf(_depth_now, depth, 1.0 - exp(-7.0 * delta))
	var span := maxf(deep_grading_full - deep_grading_start, 1.0)
	var linear := clampf((_depth_now - deep_grading_start) / span, 0.0, 1.0)
	# smoothstep 让 20–30 m 段保持可读（VISUAL_QA S12），62 m 处正好到最深一档。
	_deep_factor = linear * linear * (3.0 - 2.0 * linear)

	# 浅水滞回：贴着水面的镜头仍要看到天空。进入用 SHALLOW_ENTER_M、退出用
	# 更大的 SHALLOW_EXIT_M，避免在阈值附近来回抖动造成背景闪烁。
	var want_shallow := (depth < SHALLOW_ENTER_M) if not _shallow_sky \
		else (depth < SHALLOW_EXIT_M)
	if want_shallow != _shallow_sky:
		_shallow_sky = want_shallow
		_update_background_mode()


func _process(delta: float) -> void:
	if environment == null:
		return
	if absf(_current - _target) < 0.002:
		_current = _target
	else:
		_current = lerpf(_current, _target, 1.0 - exp(-blend_speed * delta))
	_update_depth(delta)
	_apply_blend(_current)
	_update_starfield(delta)
	_update_marine_snow(delta)


func _update_starfield(delta: float) -> void:
	if _stars == null or _star_material == null:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var strength := _night_factor * (1.0 - smoothstep(0.02, 0.41, _weather_fog))
	var visible_now := strength > 0.02 \
		and (camera == null or camera.global_position.y > -0.05)
	_stars.visible = visible_now
	if not visible_now:
		return
	_star_elapsed += delta
	_stars.global_position = camera.global_position
	_star_material.set_shader_parameter("star_strength", strength)
	_star_material.set_shader_parameter("twinkle_time", _star_elapsed)
	# 一天转一圈：让星空相对于地平线缓慢移动。
	_star_material.set_shader_parameter("rotation", _time_of_day * TAU)


## Called by the player when the camera crosses the water line.
func set_underwater(value: bool) -> void:
	_is_underwater = value
	_target = 1.0 if value else 0.0
	# Background mode cannot be interpolated; the post-process fade hides the cut.
	_update_background_mode()


## 背景模式：只有"确实在水下且不贴着水面"时才用纯色背景，
## 否则保持天空 —— 这是"水位线以上纯黑"的修复点。
func _update_background_mode() -> void:
	if environment == null:
		return
	var show_sky := (not _is_underwater) or _shallow_sky
	environment.background_mode = Environment.BG_SKY if show_sky else Environment.BG_COLOR


func _apply_blend(t: float) -> void:
	if environment == null:
		return
	var deep := _deep_factor
	var night := _night_factor
	# 最上面 ~5 m 的"日光暖区"：只加暖环境光，不改水体颜色。
	var shore := 1.0 - smoothstep(2.0, 9.0, _depth_now)
	# 水下深区：雾更浓、颜色更暗、环境光收窄（deep_sea 真实感）。
	var under_fog := underwater_fog_color.lerp(deep_fog_color, deep)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var kelp_mix := smoothstep(235.0, 284.0, camera.global_position.z)
		var sand_mix := smoothstep(235.0, 284.0, -camera.global_position.z)
		under_fog = under_fog.lerp(Color("#245b58"), kelp_mix * (1.0 - deep))
		under_fog = under_fog.lerp(Color("#195480"), sand_mix * (1.0 - deep))
		if camera.global_position.distance_to(Vector3(717,0,45)) < 196.0:
			var creek := 1.0 - smoothstep(57.,196.,camera.global_position.distance_to(Vector3(717,0,45)))
			under_fog = under_fog.lerp(Color("#405d42"), creek * (1.-deep))
		var lagoon := 1. - smoothstep(33.,164.,camera.global_position.distance_to(Vector3(443,0,578)))
		under_fog = under_fog.lerp(Color("#158a88"), lagoon*(1.-deep))
	under_fog = under_fog.lerp(night_fog_color, night * 0.82)
	var under_background := underwater_background.lerp(deep_background, deep)
	var under_ambient := lerpf(shallow_ambient_energy, deep_ambient_energy, deep)
	var under_exposure := lerpf(shallow_exposure, deep_exposure, deep)
	var under_saturation := lerpf(shallow_saturation, deep_saturation, deep)
	var under_ambient_color := shallow_ambient_color.lerp(deep_ambient_color, deep)
	# 顶 5 m：环境光再往暖日光色推一档（太阳直射的水柱体感），并额外加一点能量。
	under_ambient_color = under_ambient_color.lerp(shore_ambient_color, shore * 0.22)
	under_ambient += shore_ambient_energy * shore
	# 夜里水下也要跟着变暗（否则夜里潜水比白天还亮）：保留 35% 底线，深区仍可读。
	under_ambient *= lerpf(0.35, 1.0, clampf(_daylight, 0.0, 1.0))
	under_ambient *= lerpf(_weather_light, 1.0, 0.38 + 0.56 * deep)
	under_exposure *= lerpf(0.82, 1.0, clampf(_daylight, 0.0, 1.0))

	# --- 水面之上海雾色：随昼夜/天气变化 -----------------------------------
	# 旧实现无论白天黑夜都拿 #a9c9de（亮蓝灰）当雾色，再被雾天气放大 5.5 倍 ——
	# 夜里的天空被这层亮雾洗成"白天"（用户报告"晚上天空是白的"）。现在：
	#   * 雾色按 daylight 从 night_fog_color（深蓝灰）过渡到 surface_fog_color；
	#   * 阴雨再往中性灰压一点（风暴不能用蓝天色）；
	#   * 入夜后再向 night_fog_color 收一档，保证夜里雾比天空暗。
	var above_fog := night_fog_color.lerp(surface_fog_color, clampf(_daylight, 0.0, 1.0))
	# 风暴/雾的灰调：白天用中性灰蓝，夜里必须再用 night_fog_color 压回去，
	# 否则夜里的雾会被这层"亮灰"重新提亮（fix-player 的 A/B 结论）。
	var weather_grey := Color("#7e8d99").lerp(night_fog_color, night)
	above_fog = above_fog.lerp(weather_grey, clampf(_weather_fog, 0.0, 1.0) * 0.32)
	above_fog = above_fog.lerp(night_fog_color, night * 0.80)

	# --- background --------------------------------------------------------
	# 水下背景必须可变（深区更黑/更蓝）：地平线处水面裙边溶进的雾色与它一致，
	# 才不会再有黑带/亮带。fog_light_color 按线性值使用，背景色按 sRGB 处理，
	# 所以这里把雾色转成 sRGB 再交给 background_color，让两者最终亮度一致。
	environment.background_color = Color(under_background.r * 0.35 + under_fog.r * 0.65,
		under_background.g * 0.35 + under_fog.g * 0.65,
		under_background.b * 0.35 + under_fog.b * 0.65).linear_to_srgb()

	# --- ambient -----------------------------------------------------------
	# A sky-based ambient goes to zero the moment the background switches to a flat
	# colour, which made the underwater scene pitch black. Switch to an explicit
	# ambient colour at the water line instead.
	if t > 0.5:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_sky_contribution = 0.0
		# 浅水（<18 m）用偏暖白光 + 顶 5 m 的暖日光档：沙才读得暖、读得亮。
		environment.ambient_light_color = under_ambient_color
		environment.ambient_light_energy = lerpf(_base_ambient, under_ambient, (t - 0.5) * 2.0)
	else:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_sky_contribution = 1.0
		# 风暴/厚雾 + 天气日照倍率一起压天光（风暴天不能亮得像晴天）。
		var light_mult := lerpf(0.55, 1.0, clampf(_weather_light, 0.0, 1.0))
		environment.ambient_light_energy = _base_ambient * (1.0 - _weather_fog * 0.25) * light_mult

	# 天空亮度 + 天空染色：风暴/雾把程序化天空压暗并染成灰蓝雾霭；夜间夜空本身
	# 已由 time_of_day 压暗，不再额外乘，否则夜里天空死黑、海面还有反光，反而
	# "天比海黑"。雾天/风暴的"天空缝隙"必须也是灰的，否则读成"蓝天 + 几朵云"。
	var sky_mult := lerpf(0.27, 1.0, clampf(_weather_light, 0.0, 1.0))
	sky_mult = lerpf(sky_mult, 0.91, smoothstep(0.42, 0.85, _weather_fog))
	var sky := environment.sky
	if sky != null and sky.sky_material is ProceduralSkyMaterial:
		var material := sky.sky_material as ProceduralSkyMaterial
		var haze := clampf(_weather_fog, 0.0, 1.0)
		var haze_color := night_fog_color.lerp(Color(0.54, 0.59, 0.62),
			clampf(_daylight, 0.0, 1.0))
		var top := _sky_top_base.lerp(haze_color, haze * 0.80)
		var horizon := _sky_horizon_base.lerp(haze_color, haze * 0.92)
		material.sky_top_color = top
		material.sky_horizon_color = horizon
		material.ground_horizon_color = _sky_ground_horizon_base.lerp(haze_color, haze * 0.88)
		material.ground_bottom_color = _sky_ground_bottom_base.lerp(haze_color, haze * 0.70)
		material.sky_energy_multiplier = sky_mult
		# 海面地平线裙边用"染过天气色"的天空地平线，海天线才不会在雾天里
		# 露出一条和天空对不上的亮线。
		_sky_horizon = horizon

	# --- fog ------------------------------------------------------------
	var sea_haze := 0.00061 + 0.024 * _weather_fog * _weather_fog
	environment.fog_light_color = above_fog.lerp(under_fog, t)
	environment.fog_light_energy = lerpf(1.0 - 0.35 * _weather_fog, 0.91 - deep * 0.11, t)
	# Weather affects the light reaching the surface, not suspended matter at depth.
	var water_haze := lerpf(shallow_fog_density, 0.026, deep) + 0.003 * _weather_fog * (1.0 - deep)
	environment.fog_density = lerpf(sea_haze, water_haze, t * t)
	# 雾对天空的影响：白天厚雾允许把远处天空洗灰（雾天）；夜里必须几乎不用雾色
	# 染天空/星星（否则夜空被重新洗白）。fog=0 时保持原来的 0.22。
	var sky_affect_above := lerpf(0.22, 0.78, clampf(_weather_fog, 0.0, 1.0)) * (1.0 - night * 0.92)
	environment.fog_sky_affect = lerpf(sky_affect_above, 1.0, t)
	environment.fog_aerial_perspective = lerpf(0.18, 0.04, t)
	environment.fog_sun_scatter = lerpf(0.14, 0.075 * (1.0 - deep), t) * lerpf(1.0, 0.35, night)

	# --- volumetric haze ---------------------------------------------------
	# S7: 水下密度 0.0055 → 0.0042，让深水重新有层次而不是一块青色；
	# 深区密度略降（0.0050）+ 自发光提高，避免"发光的青色棉花"糊死海底轮廓。
	environment.volumetric_fog_density = lerpf(0.0018, lerpf(0.0048, 0.0032, deep), t)
	environment.volumetric_fog_albedo = Color("#cfe4f0") \
		.lerp(Color("#1a9aab").lerp(Color("#0f4d5a"), deep), t)
	environment.volumetric_fog_emission = Color("#0b2733") \
		.lerp(Color("#0a3d4a").lerp(Color("#062028"), deep), t)
	environment.volumetric_fog_emission_energy = lerpf(0.25, lerpf(0.32, 0.08, deep), t)
	environment.volumetric_fog_length = lerpf(320.0, 90.0, t)

	# --- exposure / grading ------------------------------------------------
	environment.tonemap_exposure = lerpf(0.87, under_exposure, t)
	environment.glow_intensity = lerpf(0.14, lerpf(0.14, 0.21, deep), t)
	environment.ssao_intensity = lerpf(1.3, 1.28, t)
	environment.adjustment_contrast = lerpf(1.02, lerpf(1.05, 1.06, deep), t)
	environment.adjustment_saturation = lerpf(1.0, under_saturation, t)

	# --- 通知海面：地平线裙边颜色 / 深海程度 ---------------------------------
	# 水面之上：天空真正的地平线色（会被天气压暗），这样海天线才能和天空接上；
	# 水下雾色在渲染端按线性值使用，所以转成 sRGB 交给 shader / StandardMaterial。
	var above_horizon := _sky_horizon * sky_mult * lerpf(0.25, 1.0, clampf(_daylight, 0.0, 1.0))
	var under_horizon := Color(under_fog.r, under_fog.g, under_fog.b).linear_to_srgb()
	var horizon := above_horizon.lerp(under_horizon, clampf(t * 2.0, 0.0, 1.0))
	if ocean != null and ocean.has_method("set_water_look"):
		ocean.call("set_water_look", horizon, t, deep)

	# --- 性能：水面上方关掉两个全屏 pass（VISUAL_QA S13 / GAMEPLAY_QA QA-08） --
	# 体积雾的价值是水下光柱与浑浊（S7），SSAO 只对水下近景几何有意义；
	# 而"水面之上"正是帧率不达标的那条硬性验收路径。切换只在跨越水线时发生。
	var underwater := t > 0.55
	environment.volumetric_fog_enabled = _volumetric_fog_allowed and underwater
	environment.ssao_enabled = _ssao_allowed


## Quality tiers from SettingsManager: toggles the expensive Environment features.
func apply_quality() -> void:
	if environment == null or SettingsManager == null:
		return
	var preset: Dictionary = SettingsManager.quality_preset()
	_volumetric_fog_allowed = bool(preset.get("volumetric_fog", true))
	_ssao_allowed = bool(preset.get("ssao", true))
	environment.ssil_enabled = bool(preset.get("ssil", false))
	environment.glow_enabled = bool(preset.get("glow", true))


## Time of day 0..1 (0 = midnight, 0.5 = noon). M6's weather system drives this.
func set_time_of_day(value: float) -> void:
	_time_of_day = clampf(value, 0.0, 1.0)
	if environment == null:
		return
	# Sun elevation: -1 = midnight, 0 = sunrise/sunset, +1 = noon.
	var elevation := sin(_time_of_day * TAU - PI * 0.5)
	# Daylight factor: 0 at night, 1 at noon.
	var daylight := clampf(elevation * 1.25 + 0.55, 0.0, 1.0)
	_daylight = daylight
	# 黄金时刻：太阳贴近地平线且仍在地平线之上（GAMEPLAY_QA QA-10）。
	var golden := clampf(1.0 - absf(elevation) / 0.30, 0.0, 1.0) \
		* clampf(elevation * 5.0 + 0.55, 0.0, 1.0)
	_golden_factor = golden
	_night_factor = clampf((0.06 - elevation) / 0.34, 0.0, 1.0)

	var sky := environment.sky
	if sky != null and sky.sky_material is ProceduralSkyMaterial:
		var top := Color("#060d1c").lerp(Color("#27689f"), daylight)
		var horizon := Color("#132033").lerp(Color("#c2dceb"), daylight)
		var ground_horizon := Color("#0a1522").lerp(Color("#c2dceb"), daylight)
		var ground_bottom := Color("#04080f").lerp(Color("#123049"), daylight)
		# 黄金时刻把地平线染暖橙、天顶压成紫蓝：日落/日出不再与深夜一样灰。
		horizon = horizon.lerp(Color("#ff9252"), golden * 0.91)
		top = top.lerp(Color("#493c69"), golden * 0.79)
		ground_horizon = ground_horizon.lerp(Color("#c98a5e"), golden * 0.55)
		# 只记录"基础色"；天空的实际颜色（含天气染色）由 _apply_blend 每帧写入，
		# 不能在这里写材质 —— 本节点在 weather 之前 _process，10 Hz 的 time_of_day
		# 更新会把"雾天的灰天空"还原成蓝色一帧，形成可见闪烁。
		_sky_top_base = top
		_sky_horizon_base = horizon
		_sky_ground_horizon_base = ground_horizon
		_sky_ground_bottom_base = ground_bottom
		# 记住天空地平线色：水面在远处就是天空的镜子，海天接缝要溶进"天空本来的
		# 地平线色"而不是雾色，否则会差一截（GAMEPLAY_QA QA-19 / 海天线）。
		_sky_horizon = horizon
	_base_ambient = lerpf(0.06, 0.55, daylight)
	if _target < 0.5:
		environment.ambient_light_energy = _base_ambient
	_apply_ocean_lighting()


## 把昼夜状态推给海面材质：夜里把海水/天空反射色压暗，修掉"海天线整条发光"
## （GAMEPLAY_QA QA-19），黄金时刻把反射染暖。
func _apply_ocean_lighting() -> void:
	if ocean == null or not ocean.has_method("set_daylight"):
		return
	ocean.set_daylight(_daylight, _golden_factor)


## Airborne haze and sky visibility. Affects underwater light separately.
func set_weather_fog(amount: float) -> void:
	_weather_fog = clampf(amount, 0.0, 1.0)


## Weather system hook: 0.4–1.0 的太阳/天光倍率（晴 1.0 / 多云 0.74 / 雾 0.55 /
## 风暴 0.42）。让"晴天/多云/风暴"的天空与环境光亮度真正拉开差距。
func set_weather_light(amount: float) -> void:
	_weather_light = clampf(amount, 0.0, 1.0)
