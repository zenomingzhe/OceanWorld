class_name WeatherTimeSystem
extends Node
## Day/night cycle + weather state, and the single place that pushes those values
## into every other world system (sun rig, sky, ocean amplitude, clouds, audio and
## which species are observable).
##
## Time is expressed as `time_of_day` in 0..1 (0 = midnight, 0.5 = noon) so the
## environment controller and cloud shader can share one number.
##
## Natural fronts take 22 seconds. Manual changes use the same curve over 5 seconds.

signal weather_changed(weather_id: String, intensity: float)
signal precipitation_changed(rain: float, drift: Vector2, daylight_factor: float)
## Pushed into the vegetation shaders so kelp/seagrass react to the same wind field
## as the clouds and waves (S-13).
signal wind_changed(direction: Vector2, strength: float)

const DAY_LENGTH_SECONDS := 720.0
## 天气切换的过渡时长（秒）：20 s 以上才像"天气在变"，而不是切滤镜。
const WEATHER_TRANSITION_TIME := 22.0
const MANUAL_TRANSITION_TIME := 5.0
## 参与天气过渡的参数（也必须和 WEATHER 表里的键保持一致）。
const WEATHER_PARAM_KEYS: PackedStringArray = ["coverage", "wind", "waves", "fog", "sun", "rain"]

## weather id -> { cloud_coverage, wind, wave_amplitude, fog_boost, sun_energy,
##                 label_zh, label_en }
##   coverage : 云量 0..1
##   wind     : 风速 0..1（云层/海藻/浪的侧向驱动）
##   waves    : 波幅倍率（1.0 = 晴，2.2 = 风暴）
##   fog      : 近地雾强度 0..1（环境控制器把它变成 fog density 倍率）
##   sun      : 太阳/月光能量倍率（1.0 = 晴，0.42 = 风暴）
const WEATHER := {
	"clear": {
		"coverage": 0.12, "wind": 0.26, "waves": 1.0, "fog": 0.0, "sun": 1.0, "rain": 0.0,
		"zh": "晴", "en": "Clear",
	},
	"cloudy": {
		"coverage": 0.55, "wind": 0.48, "waves": 1.38, "fog": 0.10, "sun": 0.74, "rain": 0.0,
		"zh": "多云", "en": "Cloudy",
	},
	"breeze": {
		"coverage": .31, "wind": .68, "waves": 1.62, "fog": .025, "sun": .96, "rain": 0.,
		"zh": "海风", "en": "Trade winds",
	},
	"drizzle": {
		"coverage": .78, "wind": .32, "waves": .94, "fog": .54, "sun": .62, "rain": .44,
		"zh": "细雨", "en": "Drizzle",
	},
	"storm": {
		"coverage": 0.94, "wind": 1.0, "waves": 2.2, "fog": 0.42, "sun": 0.42, "rain": 1.0,
		"zh": "风暴", "en": "Storm",
	},
	"fog": {
		"coverage": 0.50, "wind": 0.14, "waves": 0.72, "fog": 0.85, "sun": 0.55, "rain": 0.0,
		"zh": "雾", "en": "Fog",
	},
}

const WEATHER_ORDER: PackedStringArray = ["clear", "breeze", "drizzle", "cloudy", "storm", "fog"]

## Natural weather follows adjacent fronts. B cycles all six for exploration.
const WEATHER_TRANSITIONS := {
	"clear": ["cloudy", "breeze", "fog"],
	"breeze": ["clear", "cloudy"],
	"cloudy": ["clear", "drizzle", "storm", "fog", "breeze"],
	"drizzle": ["fog", "cloudy", "storm"],
	"storm": ["cloudy", "drizzle"],
	"fog": ["cloudy", "clear", "drizzle"],
}

## Readable from anywhere without a node lookup (creatures, UI, shaders' uniforms).
static var current_is_night := false
var _twilight := false
static var current_time_of_day := 0.3

@export var start_hour := 7.0
@export var auto_weather := true
## 5–10 分钟（真实秒）换一次天气：远长于旧的 90–170 s，天气不再像随机闪烁。
@export var weather_interval_range := Vector2(300.0, 600.0)

var time_of_day := 0.3
var weather_id := "clear"
var wind_direction := Vector2(0.86, 0.51)
var wind_strength := 0.28
var is_night := false
var _arrival_grace := 0.0
## 文档截图覆盖（`OW_TIME` / `OW_WEATHER`，见 `_apply_capture_overrides`）。
var capture_time_override := -1.0
## 过渡时长（秒）。正常就是 WEATHER_TRANSITION_TIME；QA 可以用 `OW_WEATHER_FADE`
## 缩短它来给"天气过渡中的中间帧"截图。
var weather_transition_seconds := WEATHER_TRANSITION_TIME

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _environment: Node
var _ocean: Node
var _clouds: Node
var _marine_life: Node
var _elapsed := 0.0
var _weather_timer := 0.0
## P-01: a 12-minute day means nothing visible changes inside 100 ms, yet the old
## loop rewrote the Environment, cloud uniforms, wind, waves and audio every frame.
var _apply_accum := 0.0
const APPLY_INTERVAL := 0.1
var _last_wind := -1.0
var wetness := 0.0
var _gust_phase := 0.0

## 天气过渡状态：_params 是当前实际使用的参数（_from → _to 之间的插值结果）。
## 所有下游系统只读 _params，因此换天气时云量/雾/浪/太阳是同步渐变的。
var _from_params: Dictionary = {}
var _to_params: Dictionary = {}
var _params: Dictionary = {}
var _transition := 1.0
var _duration := WEATHER_TRANSITION_TIME
var rainfall: float:
	get:
		return smoothstep(0.12, 1.0, _param("rain"))


func setup(sun: DirectionalLight3D, moon: DirectionalLight3D, environment: Node,
		ocean: Node, clouds: Node = null) -> void:
	_sun = sun
	_moon = moon
	_environment = environment
	_ocean = ocean
	_clouds = clouds
	time_of_day = fposmod(start_hour / 24.0, 1.0)
	_from_params = _weather_params(weather_id)
	_to_params = _from_params.duplicate()
	_params = _from_params.duplicate()
	_transition = 1.0
	_weather_timer = randf_range(weather_interval_range.x, weather_interval_range.y)
	_apply_everything(true)
	# `_process()` derives time_of_day as `_elapsed / DAY + start_hour / 24`.
	# Seeding `_elapsed` with `time_of_day * DAY` here applied the start hour twice,
	# so a 07:00 start opened the game at ~14:00 (C-10).
	_elapsed = 0.0
	_apply_capture_overrides()


func bind_marine_life(node: Node) -> void:
	_marine_life = node
	_publish_period()


## Let the player start recording after a guide jump even at dusk or dawn.
## Waves, lighting and clock continue advancing during this brief grace period.
func on_guide_arrival() -> void:
	_arrival_grace = .9


func _process(delta: float) -> void:
	_arrival_grace = maxf(0., _arrival_grace - delta)
	if capture_time_override >= 0.0:
		# 文档截图：冻结时钟在指定时刻，长延迟截图也不会漂走。
		time_of_day = capture_time_override
	else:
		_elapsed += delta
		time_of_day = fposmod(_elapsed / DAY_LENGTH_SECONDS + start_hour / 24.0, 1.0)
	_update_weather(delta)
	# Push the (slowly changing) world state at 10 Hz instead of every frame; the
	# sun/clock readouts are still interpolated smoothly enough at this rate.
	_apply_accum += delta
	if _apply_accum < APPLY_INTERVAL:
		return
	_apply_everything(false, _apply_accum)
	_apply_accum = 0.0


# ---------------------------------------------------------------------------
# Public controls
# ---------------------------------------------------------------------------

func set_time_of_day(value: float) -> void:
	_arrival_grace = 0.
	time_of_day = fposmod(value, 1.0)
	_elapsed = (time_of_day - start_hour / 24.0) * DAY_LENGTH_SECONDS
	_apply_everything(true)


## `immediate = true` 跳过过渡（文档截图 / 载入存档需要确定的状态）。
func set_weather(next_id: String, immediate: bool = false, duration: float = -1.0) -> void:
	if not WEATHER.has(next_id):
		return
	_duration = weather_transition_seconds if duration < 0.0 else duration
	weather_id = next_id
	_from_params = _params.duplicate() if not _params.is_empty() else _weather_params(next_id)
	_to_params = _weather_params(next_id)
	_transition = 1.0 if immediate else 0.0
	if immediate:
		_params = _to_params.duplicate()
		wetness = rainfall
	_weather_timer = _next_weather_interval()
	weather_changed.emit(weather_id, float(_to_params["coverage"]))
	if immediate:
		_apply_everything(true)


func cycle_weather() -> void:
	var index := WEATHER_ORDER.find(weather_id)
	set_weather(WEATHER_ORDER[(index + 1) % WEATHER_ORDER.size()], false, MANUAL_TRANSITION_TIME)


func weather_label() -> String:
	var entry: Dictionary = WEATHER.get(weather_id, WEATHER["clear"])
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func get_clock_text() -> String:
	var hours := time_of_day * 24.0
	var hh := int(floor(hours))
	var mm := int(floor((hours - float(hh)) * 60.0))
	return "%02d:%02d · %s" % [hh, mm, weather_label()]


# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _update_weather(delta: float) -> void:
	if auto_weather:
		_weather_timer -= delta
		if _weather_timer <= 0.0:
			set_weather(_pick_next_weather())
	# 天气过渡：22 s 内把整组参数从 _from 平滑推到 _to。
	if _transition < 1.0 and not _to_params.is_empty():
		_transition = minf(1.0, _transition + delta / maxf(_duration, 0.1))
		var k := smoothstep(0.0, 1.0, _transition)
		for key: String in WEATHER_PARAM_KEYS:
			_params[key] = lerpf(float(_from_params.get(key, 0.0)),
				float(_to_params.get(key, 0.0)), k)


## 从当前天气出发，在有意义的相邻天气里随机挑下一个。
func _pick_next_weather() -> String:
	var candidates: Array = WEATHER_TRANSITIONS.get(weather_id, ["cloudy"])
	return String(candidates[randi() % candidates.size()])


## 下一次自动切天气的等待时间。风暴/雾稍短一点，晴天/多云更稳定。
func _next_weather_interval() -> float:
	var base := randf_range(weather_interval_range.x, weather_interval_range.y)
	match weather_id:
		"storm":
			return base * 0.70
		"fog":
			return base * 0.85
		_:
			return base


func _weather_params(id: String) -> Dictionary:
	var entry: Dictionary = WEATHER.get(id, WEATHER["clear"])
	var result := {}
	for key: String in WEATHER_PARAM_KEYS:
		result[key] = float(entry.get(key, 0.0))
	return result


func _param(key: String) -> float:
	return float(_params.get(key, 0.0))


func _apply_everything(force: bool, delta: float = 0.0) -> void:
	_apply_sun(force)
	if _environment != null and _environment.has_method("set_time_of_day"):
		_environment.set_time_of_day(time_of_day)
		_apply_fog_modifier()
		if _environment.has_method("set_weather_light"):
			_environment.set_weather_light(_param("sun"))
	if _ocean != null and _ocean.has_method("set_wave_amplitude"):
		# 过渡本身已经是 22 s 的平滑曲线，直接推目标值即可（不再叠一层指数平滑，
		# 否则风暴要 3–4 秒才把浪推起来，和云层/雾的节奏对不上）。
		_ocean.set_wave_amplitude(_param("waves"))
	if _ocean != null and _ocean.has_method("set_weather_look"):
		_ocean.set_weather_look(rainfall, _param("fog"))
	# Move the same gust through leaves, rain and sea grass. Do not change
	# wave phase or amplitude here, physics and the water shader share them.
	_gust_phase = fposmod(_gust_phase + delta, TAU * 100.)
	var gust := .072 * sin(.48*_gust_phase) + .052 * sin(1.29*_gust_phase)
	var next_wind := clampf(_param("wind") * (1. + gust), 0., 1.)
	var heading := .535 + .22*sin(_gust_phase*.18) + gust*.48
	wind_direction = Vector2.from_angle(heading)
	var wind_blend := 1.0 if force or delta <= 0.0 else 1.0 - exp(-0.6 * delta)
	wind_strength = lerpf(wind_strength, next_wind, wind_blend)
	if absf(wind_strength - _last_wind) > 0.01 or force:
		_last_wind = wind_strength
		wind_changed.emit(wind_direction, wind_strength)
	# Rain wets the strand quickly. Evaporation depends on sunshine.
	var rate := .72 if rainfall > wetness else (.022 + .063 * daylight() * _param("sun"))
	wetness = lerpf(wetness, rainfall, 1. - exp(-rate * delta))
	var flow := wind_direction * wind_strength
	RenderingServer.global_shader_parameter_set("coastal_weather", Vector4(flow.x, flow.y, wetness, rainfall))
	_apply_weather_to_clouds(force)
	if AudioManager != null:
		AudioManager.set_weather_intensity(rainfall, smoothstep(0.22, 1.0, wind_strength))
	precipitation_changed.emit(rainfall, wind_direction * wind_strength, daylight())


func _apply_weather_to_clouds(immediate: bool) -> void:
	if _clouds == null:
		return
	if _clouds.has_method("set_time_of_day"):
		_clouds.set_time_of_day(time_of_day)
	if _clouds.has_method("set_wind"):
		_clouds.set_wind(wind_direction, wind_strength)
	if _clouds.has_method("set_conditions"):
		_clouds.set_conditions(_param("coverage"), _param("rain"), _param("fog"), immediate)


func _apply_fog_modifier() -> void:
	if _environment == null or not _environment.has_method("set_weather_fog"):
		return
	# 过渡后的雾强度 0..1 直接交给环境控制器；昼夜的加雾/压黑在那边统一处理
	# （旧实现按 coverage 归一化再取 max(night_boost)，夜里硬塞 0.35 的雾，
	# 再乘上白天的亮色雾 = 夜空被洗白）。
	_environment.set_weather_fog(_param("fog"))


func _apply_sun(force := false) -> void:
	if _sun == null:
		return
	# Angle swept by the sun: 0 at 06:00, +1 at 12:00, 0 at 18:00, -1 at midnight.
	var sun_angle := (time_of_day - 0.25) * TAU
	var elevation := sin(sun_angle) * 84.0
	var azimuth := -35.0 + cos(sun_angle) * 78.0
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)

	var daylight := smoothstep(-0.12, 0.38, sin(sun_angle))
	var warm := Color("#ff8a4a")
	var white := Color("#fff6e2")
	_sun.light_color = warm.lerp(white, clampf(daylight * 1.5, 0.0, 1.0))
	# 每种天气有自己的日照倍率（晴 1.0 / 多云 0.74 / 雾 0.55 / 风暴 0.42），
	# 配合云量让"晴、多云、风暴"的光照一眼可分（QA-07）。
	_sun.light_energy = maxf(0.0, daylight * 1.55 * _param("sun"))
	_sun.visible = daylight > 0.01
	# Include the same azimuth and optical attenuation in the wave highlights.
	var dir := _sun.global_basis.z.normalized()
	var direct := daylight * pow(_param("sun"),2.) * (1. - _param("fog"))
	RenderingServer.global_shader_parameter_set("solar_reflection",Vector4(dir.x,dir.y,dir.z,direct))

	if _moon != null:
		_moon.rotation_degrees = Vector3(-(sin(sun_angle + PI) * 70.0), azimuth + 140.0, 0.0)
		_moon.light_energy = maxf(0.0, (1.0 - daylight) * 0.32)
		_moon.visible = daylight < 0.25

	var night_now := daylight < 0.28
	current_time_of_day = time_of_day
	var twilight := absf(sin(sun_angle)) < 0.26
	# Recheck on the next 10 Hz update after completion or cancellation. Keep
	# night-task credit in sync with the animal visible when recording began.
	if not force and (_arrival_grace > 0. or not LearningSystem.current_scan_target().is_empty()):
		return
	current_is_night = night_now
	if night_now != is_night or twilight != _twilight:
		_twilight = twilight
		is_night = night_now
		_publish_period()


func _publish_period() -> void:
	if _marine_life == null or not _marine_life.has_method("set_activity_period"):
		return
	_marine_life.set_activity_period("night" if is_night else "day", _twilight)


## 文档/QA 截图用的环境变量覆盖（tools/capture.ps1 会设置它们）：
##   OW_TIME=<0..1>      0 = 午夜，0.5 = 正午。**冻结**时钟在该时刻，因此
##                       `-Delay 45` 这种长延迟截图也会停在请求的小时上。
##   OW_WEATHER=<id>     clear | breeze | drizzle | cloudy | storm | fog。强制该天气并关闭自动轮换，
##                       截图不会因为等待而变天。
##   OW_WEATHER_FADE=<秒> 可选：强制天气时用 N 秒过渡而不是瞬时到位（默认瞬时），
##                       用来给"天气正在变"的中间帧截图；同时打印一行天气状态，
##                       便于 QA 核对自动轮换的保持时长（5–10 分钟）。
## 正常游玩（不设这些变量）完全不受影响。
func _apply_capture_overrides() -> void:
	var time_raw := OS.get_environment("OW_TIME")
	if not time_raw.is_empty() and time_raw.is_valid_float():
		capture_time_override = fposmod(time_raw.to_float(), 1.0)
		set_time_of_day(capture_time_override)
	var weather_raw := OS.get_environment("OW_WEATHER")
	if weather_raw.is_empty() or not WEATHER.has(weather_raw):
		return
	auto_weather = false
	var fade_raw := OS.get_environment("OW_WEATHER_FADE")
	var fade := -1.0
	if not fade_raw.is_empty() and fade_raw.is_valid_float():
		fade = maxf(0.2, fade_raw.to_float())
	if fade > 0.0:
		# 从"晴"（启动状态）开始，用 N 秒过渡到目标天气：可截到中间帧。
		weather_transition_seconds = fade
		set_weather(weather_raw)
	else:
		set_weather(weather_raw, true)
	print("[Weather] forced=%s immediate=%s hold=%.0fs transition=%.1fs auto=%s"
		% [weather_raw, str(fade <= 0.0), _weather_timer, weather_transition_seconds,
			str(auto_weather)])


## Convenience for the HUD: sunlight strength 0..1.
func daylight() -> float:
	var sun_angle := (time_of_day - 0.25) * TAU
	return smoothstep(-0.12, 0.38, sin(sun_angle))
