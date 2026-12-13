extends CanvasLayer
## Full-screen underwater post-process and the "just surfaced" water-droplet lens.
##
## Owns a single `ColorRect` running `shaders/underwater_post.gdshader`. The effect
## strength is tweened so entering and leaving the water reads as a physical event
## rather than a hard cut.

const FADE_IN_TIME := 0.28
const FADE_OUT_TIME := 0.45
## 水珠淡出时长（秒）：必须快 —— 出水后 0.3 s 内就该干净，不能像旧版那样一直
## 盖在屏幕上。旧值 0.55 s + 水线反复穿越重触发 = "满屏圆圈"。
const DROPLET_DECAY := 0.26
## 一次「真正出水」才会留下水珠：必须连续潜水超过这个时长、并且真的下潜过
## 这个深度（米）。涌浪把相机在水线上下反复推时，这两个条件都不成立。
const DROPLET_MIN_SUBMERGE := 0.55
const DROPLET_MIN_DEPTH := 1.0
## 两次水珠之间的最小间隔（秒）：即使判定通过，也不会连续出水就连续触发。
const DROPLET_COOLDOWN := 7.0
const DROPLET_STRENGTH := 0.85
## 光柱强度（0 关闭）。太阳在地平线以下时自动置 0。
## 浅水有可见的光柱才有"光从上面来"的体感；深区光柱自然消失（见后处理）。
const SHAFT_STRENGTH := 0.45

var _rect: ColorRect
var _material: ShaderMaterial
var _strength := 0.0
var _depth_factor := 0.0
var _droplets := 0.0
var _tween: Tween
var _is_underwater := false
var sun: DirectionalLight3D = null
var _sun_timer := 0.0
## 本次连续潜水时长、深浅峰值（用于判定"真正出水"）与上次水珠时间。
var _submerged_time := 0.0
var _peak_depth := 0.0
var _depth_now := 0.0
var _last_droplet_msec := -100000.0
## QA 截图用：OW_DROPLET_FORCE=1 时始终显示水珠透镜（只用于验证水珠外观，
## 不影响正常游玩；出水判定逻辑本身不变）。
var _droplet_force := false


func _ready() -> void:
	layer = 5
	_build_rect()
	_droplet_force = OS.get_environment("OW_DROPLET_FORCE") == "1"


func _build_rect() -> void:
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/underwater_post.gdshader")

	_rect = ColorRect.new()
	_rect.name = "UnderwaterOverlay"
	_rect.material = _material
	_rect.color = Color(1, 1, 1, 1)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)


func _process(delta: float) -> void:
	if _is_underwater:
		_submerged_time += delta
		_peak_depth = maxf(_peak_depth, _depth_now)
	if _droplet_force:
		# 强制显示水珠：只跳过衰减，不改变出水判定逻辑。
		_droplets = DROPLET_STRENGTH
		_material.set_shader_parameter("droplets", _droplets)
		_material.set_shader_parameter("screen_aspect", _viewport_aspect())
		_rect.visible = true
	elif _droplets > 0.0:
		_droplets = maxf(0.0, _droplets - delta / DROPLET_DECAY)
		_material.set_shader_parameter("droplets", _droplets)
	if not _is_underwater and _rect.visible and _strength <= 0.001 and _droplets <= 0.001:
		_rect.visible = false
	_update_light_shafts(delta)


## S7：把太阳投影到屏幕 uv，交给后处理着色器做屏幕空间光柱。
## 每 0.1 s 更新一次即可（太阳移动很慢），避免每帧多算投影矩阵。
func _update_light_shafts(delta: float) -> void:
	if _material == null:
		return
	_sun_timer -= delta
	if _sun_timer > 0.0:
		return
	_sun_timer = 0.1
	if not is_instance_valid(sun):
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	# 方向光沿 -Z 照射，+Z 才是"指向太阳"的方向。
	var to_sun := sun.global_transform.basis.z.normalized()
	var view_dir := camera.global_transform.basis.inverse() * to_sun
	# 太阳在相机背后/地平线以下时，退化成"从画面上方入射"，保留方向感。
	var uv := Vector2(0.5, -0.45)
	if view_dir.z < -0.02:
		var clip := camera.get_camera_projection() * Vector4(view_dir.x, view_dir.y, view_dir.z, 0.0)
		if absf(clip.w) > 0.0001:
			uv = Vector2(clip.x, -clip.y) / clip.w * 0.5 + Vector2(0.5, 0.5)
	uv = uv.clamp(Vector2(-0.35, -0.80), Vector2(1.35, 1.1))
	_material.set_shader_parameter("view_elevation", -camera.global_basis.z.y)
	_material.set_shader_parameter("sun_screen_uv", uv)
	var active := sun.visible and sun.light_energy > 0.05
	_material.set_shader_parameter("shaft_strength", SHAFT_STRENGTH * minf(sun.light_energy, 1.0) if active else 0.0)


func set_underwater(value: bool) -> void:
	if value == _is_underwater:
		return
	_is_underwater = value
	_rect.visible = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	if value:
		_tween.tween_method(_set_strength, _strength, 1.0, FADE_IN_TIME)
		# 入水：水珠被水冲掉，并开始记录这次潜水的时长/深度。
		_submerged_time = 0.0
		_peak_depth = 0.0
		_droplets = 0.0
		_material.set_shader_parameter("droplets", 0.0)
	else:
		# 出水：从当前强度平滑淡出。旧代码先 `_set_strength(0.0)` 再 tween 1→0，
		# 出水那一帧会闪一下满强度的水下滤镜。
		_tween.tween_method(_set_strength, _strength, 0.0, FADE_OUT_TIME)
		# 只有「潜下去又真正游上来」才在水面留下水珠；水线处涌浪反复穿越
		# （潜水时长很短 or 峰值深度很浅）不再触发，且有 7 s 冷却。
		var now := Time.get_ticks_msec() / 1000.0
		var genuine_surfacing := _submerged_time >= DROPLET_MIN_SUBMERGE \
			and _peak_depth >= DROPLET_MIN_DEPTH \
			and now - _last_droplet_msec >= DROPLET_COOLDOWN
		if genuine_surfacing:
			_last_droplet_msec = now
			_droplets = DROPLET_STRENGTH
			_material.set_shader_parameter("droplets", _droplets)
			_material.set_shader_parameter("screen_aspect", _viewport_aspect())
		_submerged_time = 0.0
		_peak_depth = 0.0


## 屏幕宽高比：水滴透镜在着色器里用它在水平方向配平，保证水珠是圆的。
func _viewport_aspect() -> float:
	var size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	return clampf(size.x / maxf(size.y, 1.0), 0.5, 4.0)


func _set_strength(value: float) -> void:
	_strength = value
	_material.set_shader_parameter("strength", value)


## 0 at the surface, 1 at (or below) `max_depth`.
## VISUAL_QA S12 曾把 120 → 60 让 20–30 m 的沉船重新有轮廓；但游戏里有一个物理
## 深区在 y≈-62 m（deep_sea 生境，海底兜底 -70 m），所以最深一档定在 62 m：
## 深区正好到达"最深外观"，再深也不会继续变黑。曲线用 smoothstep：20–30 m 段
## 保持可读，50–62 m 段快速进入深海外观（配合 underwater_post 的深层吸收）。
func set_depth(depth_m: float, max_depth: float = 62.0) -> void:
	_depth_now = maxf(0.0, depth_m)
	if _is_underwater:
		_peak_depth = maxf(_peak_depth, _depth_now)
	var linear := clampf(depth_m / maxf(max_depth, 1.0), 0.0, 1.0)
	var next := linear * linear * (3.0 - 2.0 * linear)
	# P-10：深度每帧都在小幅抖动，没有阈值会每帧写一次 uniform。
	if absf(next - _depth_factor) < 0.004:
		return
	_depth_factor = next
	_material.set_shader_parameter("depth_factor", _depth_factor)
	_update_post_grading()


## 后处理分级（本轮新增）：浅水只保留很轻的青色校正、几乎没有暗角，焦散叠加强一点；
## 深区才压边、压红 —— 否则"深海滤镜"会把 5–15 m 的礁盘一起压成灰蓝。
func _update_post_grading() -> void:
	var d := _depth_factor
	var shallow := 1.0 - smoothstep(0.06, 0.55, d)
	# 深区保留一点暗角与青色，但不能压到看不清（见 underwater_post 的 deep gain）。
	_material.set_shader_parameter("tint_strength", lerpf(0.10, 0.065, shallow))
	_material.set_shader_parameter("vignette_strength", lerpf(0.24, 0.17, shallow))
	_material.set_shader_parameter("caustic_strength", lerpf(0.005, 0.012, shallow))


func set_reduced_motion(enabled: bool) -> void:
	if enabled:
		_material.set_shader_parameter("distortion_strength", 0.00008)
		_material.set_shader_parameter("aberration", 0.0)
	else:
		_material.set_shader_parameter("distortion_strength", 0.00034)
		_material.set_shader_parameter("aberration", 0.00022)


func is_underwater() -> bool:
	return _is_underwater
