extends Node
## All stems share the downbeat and length. The decoder never seeks or restarts
## when changing depth or weather, including when a layer is inaudible.
const STEMS := ["undertow", "daybreak", "cavern", "squall"]
var layers: Array[AudioStreamPlayer] = []
var levels := Vector4.ZERO
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for stem in STEMS:
		var player := AudioStreamPlayer.new()
		var clip: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % stem)
		clip.loop = true
		player.name = stem
		player.stream = clip
		player.bus = &"Music"
		player.volume_db = -80.0
		add_child(player)
		layers.append(player)
	if DisplayServer.get_name() != "headless":
		for player in layers:
			player.play()


static func arrangement(depth_m: float, hour: float, rain: float, wind: float) -> Vector4:
	var deep := smoothstep(14., 46., depth_m)
	var daylight := smoothstep(-.17, .32, sin((hour - .25) * TAU))
	var storm := maxf(rain, smoothstep(.45, .99, wind) * .60) * (1. - deep * .90)
	var piano := daylight * (1. - deep) * (1. - storm)
	var bells := maxf(deep, (1. - daylight) * .66)
	return Vector4(.34 - .085 * bells, piano * .32, bells * .33, storm * .32)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < .05:
		return
	var mix := get_parent()
	var target := arrangement(mix._depth_m, WeatherTimeSystem.current_time_of_day,
			mix._weather_gain, mix._wind_gain)
	if get_tree().paused:
		target *= .52
	levels = levels.lerp(target, 1. - exp(-.52 * _elapsed))
	_elapsed = 0.
	for i in layers.size():
		layers[i].volume_db = linear_to_db(maxf(.0001, levels[i]))
