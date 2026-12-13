extends MeshInstance3D
## Infinite-looking Gerstner ocean.
##
## The surface is a **radial clipmap**: concentric rings whose radius grows
## geometrically, so vertex density is highest under the camera and falls off
## smoothly to the horizon. That replaces the spec's literal 512×512 tile with an
## equivalent-or-better distance-adaptive subdivision at ~1/16th of the triangles
## (16 256 tris for a 5 km view radius).
##
## The mesh follows the camera in XZ. Wave displacement is evaluated in *world*
## space inside the shader, so the surface does not "stick" to the moving grid.

const SECTORS := 128
const RINGS := 64
const NEAR_RADIUS := 0.75
## 视半径 5200 → 10000：相机 far 是 12000，原来的 5200 m 网格在水下抬头/掠射
## 时会在地平线处留下一道"网格边界 → 背景色"的窄黑带（VISUAL_QA V02 的一部分）。
const FAR_RADIUS := 10000.0
## 地平线雾裙：水面网格的远边（10 km）与海底地平线之间，在深水视角下会露出一条
## 5–6 px 的"无几何"楔形，背景色比雾色暗得多 → 一条黑带。用一圈落在 9 km 处的
## 垂直雾墙填满它：颜色取当前雾色（与远处被雾吞掉的地形/水面完全一致），
## 只在水下显示（水面之上由水体 alpha 在远处溶进天空，不需要它）。
const SKIRT_RADIUS := 9000.0
const SKIRT_DEPTH := 600.0

@export var follow_camera := true
@export var wave_time_scale := 1.0

var _mesh_scale := 0.0
var _material: ShaderMaterial
var _elapsed := 0.0
var _daylight := 1.0
var _golden := 0.0
var _look_horizon := Color(0.66, 0.78, 0.87)
var _look_underwater := 0.0
var _look_deep := 0.0
var _skirt: MeshInstance3D
var _skirt_material: StandardMaterial3D


func _ready() -> void:
	apply_quality(float(SettingsManager.quality_preset_value("ocean_resolution", 1.0)))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 8192.0
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/ocean_gerstner.gdshader")
	_material.set_shader_parameter("wave_data", WaveModel.packed_waves())
	_material.set_shader_parameter("wave_count", WaveModel.WAVE_COUNT)
	_material.set_shader_parameter("wave_amplitude", WaveModel.amplitude_scale)
	_material.set_shader_parameter("detail_normal", _make_detail_normal())
	material_override = _material
	_apply_palette()
	_build_horizon_skirt()


func _process(delta: float) -> void:
	_elapsed += delta * wave_time_scale
	if _material != null:
		_material.set_shader_parameter("wave_time", _elapsed)
		_material.set_shader_parameter("wave_amplitude", WaveModel.amplitude_scale)
	if follow_camera:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var cam_position := camera.global_position
			global_position = Vector3(cam_position.x, global_position.y, cam_position.z)


## Re-read the palette from the current habitat / weather (no hard-coded art direction).
func _apply_palette() -> void:
	if _material == null:
		return
	# 昼夜对海水亮度的影响：夜里只剩月光/环境光，海天线不能比天空更亮
	# （GAMEPLAY_QA QA-19）。白天 _daylight = 1。
	# 夜里下限 0.10 → 0.18：水面不能黑成一块（用户报告"水面是黑的"），但仍要
	# 明显暗于白天的蓝绿；配合 ocean_gerstner 的 night_factor 让水面反射夜空。
	var light := lerpf(0.18, 1.0, _daylight)
	# 黄金时刻：天空反射偏暖橙，深水偏紫。
	var warm := _golden
	# 礁岸的绿色散射和开阔海域的深蓝色随日照变化。
	_material.set_shader_parameter("deep_color", Color("#072f4b") * light)
	_material.set_shader_parameter("shallow_color", Color("#127a82") * light)
	_material.set_shader_parameter("crest_color", Color("#4993a2") * lerpf(0.16, 1.0, _daylight))
	var sky_tint := Color("#8fc0da").lerp(Color("#c98a5e"), warm * 0.55)
	_material.set_shader_parameter("sky_tint", sky_tint * lerpf(0.22, 1.0, _daylight))
	_material.set_shader_parameter("foam_color", Color("#e0f1f7") * lerpf(0.22, 1.0, _daylight))
	# 从水下抬头看到的 Snell 窗也跟着昼夜变（夜里是一块淡月光而不是白天蓝）。
	# 基色用更饱和的天蓝 #7cc3e6（旧的 #c6efff 太接近白，窗口一叠加就整块白）。
	var under_sky := Color("#7cc3e6").lerp(Color("#f0b076"), warm * 0.5)
	_material.set_shader_parameter("under_sky_color", under_sky * lerpf(0.10, 1.0, _daylight))
	# 全反射区（水下"顶棚"）：浅水时它反射的是明亮的水柱，不能读成黑顶棚；
	# 深区由 shader 的 under_depth_darkening 单独压暗。基色压暗到 #0d3441：
	# 旧版 #1d6a7c 在 ACES 下与 Snell 窗的明暗差不足，抬头就是"一片亮光"。
	_material.set_shader_parameter("under_tir_color", Color("#0d3441") * lerpf(0.45, 1.0, _daylight))
	# Snell 窗亮度：白天 0.42、夜里 0.14 —— 窗口是"有细节的亮面"，不是发光白斑。
	_material.set_shader_parameter("under_window_emission", lerpf(0.14, 0.42, _daylight))
	# 夜景：水面按夜空反光抬一点亮度，并让浅水不透明（见 ocean_gerstner.gdshader
	# 的 night_factor 用法），修"晚上水面比天空还黑"。
	_material.set_shader_parameter("night_factor", clampf(1.0 - _daylight, 0.0, 1.0))
	if OS.get_environment("OW_OCEAN_DEBUG") == "1":
		print("[Ocean] palette daylight=%.3f golden=%.3f night_factor=%.3f"
			% [_daylight, _golden, clampf(1.0 - _daylight, 0.0, 1.0)])


## 由 EnvironmentController 按昼夜推送：daylight 0=夜 1=正午，golden 0..1 = 黄金时刻。
func set_daylight(daylight: float, golden: float = 0.0) -> void:
	var next_daylight := clampf(daylight, 0.0, 1.0)
	var next_golden := clampf(golden, 0.0, 1.0)
	if absf(next_daylight - _daylight) < 0.004 and absf(next_golden - _golden) < 0.004:
		return
	_daylight = next_daylight
	_golden = next_golden
	_apply_palette()


## VISUAL_QA V17: 解析海底高度图（由 TerrainBuilder 烘焙后推过来）。
## 世界矩形 = (x0, z0, size_x, size_z)，UV 矩形 = (u0, v0, du, dv)（线性过滤，
## 每块都有一圈复制出来的 1 texel 边框，不会跨块串色）。
func set_water_depth_map(terrain: TerrainBuilder) -> void:
	terrain.bind_depth_map(_material)


## 地平线裙边与深层压暗（由 EnvironmentController 每帧推送，内部做变化检测）。
## horizon_color = 当前水体/天空的雾色；underwater 0..1 = 水面/水下混合；
## deep 0..1 = 深海程度（13 m 起算、62 m 饱和）。
func set_water_look(horizon_color: Color, underwater: float, deep: float) -> void:
	if _material == null:
		return
	var next_under := clampf(underwater, 0.0, 1.0)
	var next_deep := clampf(deep, 0.0, 1.0)
	if absf(horizon_color.r - _look_horizon.r) + absf(horizon_color.g - _look_horizon.g) \
			+ absf(horizon_color.b - _look_horizon.b) < 0.004 \
			and absf(next_under - _look_underwater) < 0.004 \
			and absf(next_deep - _look_deep) < 0.004:
		return
	_look_horizon = horizon_color
	# Water is behind transparent creatures when submerged, in front when surfaced.
	_material.render_priority = -2 if next_under >= 0.5 else 1
	_look_underwater = next_under
	_look_deep = next_deep
	_material.set_shader_parameter("horizon_color", horizon_color)
	# 水面之上：从 ~300 m 起溶进天空地平线色，最后 ~50 m（屏幕上的 1–2 px）再淡出
	# alpha，与天空无缝；水下能见度低，溶进雾色的距离提前到几百米（本轮从
	# 1.8 km 收到 600 m，让水下的"海天一色"过渡更柔和，不再是一条亮带）。
	_material.set_shader_parameter("horizon_fade_range",
		Vector2(360.0, 3200.0).lerp(Vector2(600.0, 9000.0), next_under))
	_material.set_shader_parameter("horizon_alpha_range",
		Vector2(4150.0, 9800.0).lerp(Vector2(6500.0, 11000.0), next_under))
	_material.set_shader_parameter("under_depth_darkening", next_deep * next_under)
	# 相机贴着水面时（无论水上水下），"从下往上看的水面"要读成天空而不是暗顶棚。
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var surface_y := water_height_at(camera.global_position)
		var distance_to_surface := absf(camera.global_position.y - surface_y)
		_material.set_shader_parameter("surface_sky_lift",
			1.0 - smoothstep(0.35, 3.0, distance_to_surface))
	# 雾裙颜色 = 当前雾色（EnvironmentController 已经把它换算成 shader/标准材质
	# 所需的 sRGB 值；引擎再转回线性雾色 → 与远处被雾吞掉的地形/水面像素一致）。
	if _skirt != null and _skirt_material != null:
		_skirt_material.albedo_color = horizon_color
		_skirt.visible = next_under > 0.5


func set_weather_look(rain: float, mist: float) -> void:
	if _material != null:
		_material.set_shader_parameter("rainfall", rain)
		_material.set_shader_parameter("sea_mist", mist)


func set_wave_amplitude(value: float) -> void:
	WaveModel.amplitude_scale = clampf(value, 0.05, 2.5)
	if _material != null:
		_material.set_shader_parameter("wave_amplitude", WaveModel.amplitude_scale)


## Water surface height in world space at a position (CPU mirror of the shader).
func water_height_at(world_position: Vector3) -> float:
	return global_position.y + WaveModel.height_at(world_position.x, world_position.z, _elapsed)


# ---------------------------------------------------------------------------
# Mesh construction
# ---------------------------------------------------------------------------

## 地平线雾裙：一圈垂直雾墙，填掉水面网格远边（10 km）与海底地平线之间那条
## 5–6 px 的"无几何"楔形。它比水面更远，写不写深度都无所谓：位置固定在 9 km，
## 只在水下可见，颜色永远等于当前雾色（见 set_water_look）。
func _build_horizon_skirt() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = SKIRT_RADIUS
	cylinder.bottom_radius = SKIRT_RADIUS
	cylinder.height = SKIRT_DEPTH
	cylinder.radial_segments = 96
	cylinder.rings = 1
	cylinder.cap_top = false
	cylinder.cap_bottom = false

	_skirt_material = StandardMaterial3D.new()
	_skirt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_skirt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_skirt_material.disable_receive_shadows = true
	_skirt_material.disable_ambient_light = true
	_skirt_material.albedo_color = Color(0.2, 0.3, 0.35)

	_skirt = MeshInstance3D.new()
	_skirt.name = "HorizonSkirt"
	_skirt.mesh = cylinder
	_skirt.material_override = _skirt_material
	_skirt.position.y = -SKIRT_DEPTH * 0.5
	_skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skirt.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_skirt.visible = false
	add_child(_skirt)


## Rebuild only the radial grid. The shader, wave phase and depth map remain live.
func apply_quality(resolution: float) -> void:
	var next_scale := clampf(resolution, 0.4, 2.0)
	if is_equal_approx(next_scale, _mesh_scale):
		return
	_mesh_scale = next_scale
	mesh = _build_mesh(roundi(RINGS * next_scale), roundi(SECTORS * next_scale))


func _build_mesh(rings: int, sectors: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()

	# Centre vertex (index 0) closes the fan under the camera.
	vertices.append(Vector3.ZERO)

	var radii := PackedFloat32Array()
	radii.resize(rings)
	for ring in range(rings):
		var t := float(ring) / float(rings - 1)
		radii[ring] = NEAR_RADIUS * pow(FAR_RADIUS / NEAR_RADIUS, t)

	for ring in range(rings):
		var radius := radii[ring]
		for sector in range(sectors):
			var angle := TAU * float(sector) / float(sectors)
			vertices.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))

	# Centre fan -> first ring.
	for sector in range(sectors):
		var a := 1 + sector
		var b := 1 + (sector + 1) % sectors
		indices.append(0)
		indices.append(a)
		indices.append(b)

	# Ring-to-ring quads.
	for ring in range(rings - 1):
		var inner_base := 1 + ring * sectors
		var outer_base := 1 + (ring + 1) * sectors
		for sector in range(sectors):
			var next := (sector + 1) % sectors
			var i0 := inner_base + sector
			var i1 := inner_base + next
			var o0 := outer_base + sector
			var o1 := outer_base + next
			indices.append(i0)
			indices.append(o0)
			indices.append(i1)
			indices.append(i1)
			indices.append(o0)
			indices.append(o1)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices

	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.custom_aabb = AABB(Vector3(-FAR_RADIUS, -40.0, -FAR_RADIUS),
		Vector3(FAR_RADIUS * 2.0, 80.0, FAR_RADIUS * 2.0))
	return result


## A tileable ripple normal map generated on the CPU so the project ships with
## zero external textures.
##
## Sampled through a **torus mapping** into 3D simplex noise: because the torus is
## closed in both u and v, the resulting tile is perfectly seamless — unlike the
## usual "sum of sine trains", which reads as a corrugated lattice on large water
## planes.
func _make_detail_normal() -> ImageTexture:
	const SIZE := 256
	const TORUS_RADIUS := 1.0
	const TORUS_TUBE := 0.42
	const NOISE_SCALE := 2.6

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 20261205
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.1
	noise.fractal_gain = 0.5

	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	for y in range(SIZE):
		var phi := TAU * float(y) / float(SIZE)
		var ring := TORUS_RADIUS + TORUS_TUBE * cos(phi)
		var sin_phi := sin(phi)
		for x in range(SIZE):
			var theta := TAU * float(x) / float(SIZE)
			var nx := ring * cos(theta) * NOISE_SCALE
			var ny := ring * sin(theta) * NOISE_SCALE
			var nz := TORUS_TUBE * sin_phi * NOISE_SCALE
			heights[y * SIZE + x] = noise.get_noise_3d(nx, ny, nz)

	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in range(SIZE):
		var y_minus := (y - 1 + SIZE) % SIZE
		var y_plus := (y + 1) % SIZE
		for x in range(SIZE):
			var x_minus := (x - 1 + SIZE) % SIZE
			var x_plus := (x + 1) % SIZE
			var dx := heights[y * SIZE + x_plus] - heights[y * SIZE + x_minus]
			var dy := heights[y_plus * SIZE + x] - heights[y_minus * SIZE + x]
			var normal := Vector3(-dx, -dy, 0.2).normalized()
			image.set_pixel(x, y,
				Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
