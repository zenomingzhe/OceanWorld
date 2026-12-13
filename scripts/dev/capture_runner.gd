extends Node
## Screenshot and GPU benchmark harness. No scene nodes are added in normal play.

@onready var player: PlayerController = get_parent().player
@onready var marine_life: MarineLifeManager = get_parent().marine_life
@onready var weather: WeatherTimeSystem = get_parent().weather
@onready var ocean: MeshInstance3D = get_parent().ocean
@onready var codex: CodexScreen = get_parent().codex
@onready var settings_screen: SettingsScreen = get_parent().settings_screen


var capture_path := ""


func _ready() -> void:
	var benchmark_raw := OS.get_environment("OW_BENCHMARK")
	var wants_benchmark := not benchmark_raw.is_empty()
	if capture_path.is_empty() and not wants_benchmark:
		return
	var delay := 3.0
	var delay_raw := OS.get_environment("OW_CAPTURE_DELAY")
	if not delay_raw.is_empty():
		delay = maxf(0.2, float(delay_raw))
	if OS.get_environment("OW_HOLD") == "1" and player != null:
		# Freeze movement so the framing is deterministic for docs shots; water
		# detection keeps running so the underwater look still kicks in.
		player.set("frozen", true)
		player.velocity = Vector3.ZERO
	if OS.get_environment("OW_STRESS") == "1" and marine_life != null \
			and marine_life.has_method("set_stress_mode"):
		marine_life.set_stress_mode(true)
		if weather != null and weather.has_method("set_weather"):
			weather.set_weather("storm", true)
	var pitch_raw := OS.get_environment("OW_PITCH")
	var yaw_raw := OS.get_environment("OW_YAW")
	if player != null and (not pitch_raw.is_empty() or not yaw_raw.is_empty()):
		player.set_look(float(pitch_raw) if not pitch_raw.is_empty() else 0.0,
			float(yaw_raw) if not yaw_raw.is_empty() else 0.0)
	var dir := capture_path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dir)
	await get_tree().create_timer(delay).timeout
	if wants_benchmark:
		var seconds := maxf(3.0, float(benchmark_raw))
		await _run_benchmark(seconds)
		return
	if OS.get_environment("OW_HIDE_HUD") == "1" and get_parent().hud != null:
		get_parent().hud.hide()
		await get_tree().process_frame
	# Optional UI state for docs shots: OW_OPEN=species-<id>|map|codex|tasks|quiz|settings|credits
	# and OW_DISCOVER=<n> to pre-unlock the first n species.
	var discover_raw := OS.get_environment("OW_DISCOVER")
	if not discover_raw.is_empty():
		var wanted := int(discover_raw)
		for index in range(mini(wanted, CreatureDatabase.species_ids.size())):
			LearningSystem.record_observation(CreatureDatabase.species_ids[index])
	var open_target := OS.get_environment("OW_OPEN")
	if not open_target.is_empty():
		if open_target.begins_with("species-"):
			get_parent()._visit_species(open_target.trim_prefix("species-"))
		match open_target:
			"map":
				if not get_parent().hud.chart.overview:
					get_parent().hud.chart.toggle_range()
			"sites":
				codex.open(CodexScreen.Page.SITES)
			"codex":
				codex.open(CodexScreen.Page.LIBRARY)
			"tasks":
				codex.open(CodexScreen.Page.TASKS)
			"quiz":
				codex.open(CodexScreen.Page.QUIZ)
			"settings":
				settings_screen.open(SettingsScreen.Page.GRAPHICS)
			"accessibility":
				settings_screen.open(SettingsScreen.Page.ACCESSIBILITY)
			"credits":
				settings_screen.open(SettingsScreen.Page.CREDITS)
		await get_tree().create_timer(1.2).timeout
	if marine_life != null and marine_life.has_method("debug_nearest"):
		print("[Debug] creature stats: %s" % str(marine_life.stats()))
		for row: Dictionary in marine_life.debug_nearest(6):
			print("  near %-28s d=%6.1f n=%3d lod=%d pos=%s" % [
				row["id"], float(row["distance"]), int(row["count"]),
				int(row["lod"]), str(row["position"])])
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(capture_path)
	if err == OK:
		print("CAPTURE_SAVED %s" % capture_path)
	else:
		print("CAPTURE_FAILED %d %s" % [err, capture_path])
	get_tree().quit()


## Rolling FPS benchmark: `OW_BENCHMARK=<seconds>`.
# Render travel, not just an idle camera. Every cut and the first frame of
# each weather transition count towards the result.
const ROUTE := [
	["reef", Vector3(-7,-8,4), Vector3(7,-10,3), "clear", -11.0],
	["shore", Vector3(477,1.5,-464), Vector3(487,2.1,-493), "breeze", 5.0],
	["squall", Vector3(487,2.1,-493), Vector3(473,2.2,-475), "storm", 5.0],
	["mist", Vector3(473,2.2,-475), Vector3(461,2.5,-496), "fog", 8.0],
	["mangroves", Vector3(717,2.3,99), Vector3(713,2,88), "clear", -1.0],
	["atoll", Vector3(460,34,657), Vector3(474,31,645), "clear", -23.0],
]


func _travel(progress: float, previous_leg: int) -> int:
	var step := progress * ROUTE.size()
	var leg := mini(floori(step), ROUTE.size() - 1)
	var t := step - leg
	var shot: Array = ROUTE[leg]
	if leg != previous_leg:
		weather.set_weather(shot[3], false, 5.)
	var origin: Vector3 = shot[1]
	player.global_position = origin.lerp(shot[2], t)
	player.set_look(shot[4], 17. * sin(PI * t))
	return leg


func _run_benchmark(seconds: float) -> void:
	# VSync would pin every measurement to the display rate.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var resolution := OS.get_environment("OW_RESOLUTION").split("x")
	if resolution.size() == 2:
		get_window().borderless = true
		get_window().size = Vector2i(int(resolution[0]),int(resolution[1]))
	Engine.max_fps = 0
	var travelling := OS.get_environment("OW_ROUTE") == "1"
	var leg := -1
	var leg_times: Array[PackedFloat32Array] = []
	if travelling:
		player.frozen = true
		weather.auto_weather = false
		weather.set_weather("clear", true)
		weather.set_time_of_day(.45)
		for _stage in ROUTE:
			leg_times.append(PackedFloat32Array())
	var frames := 0
	var elapsed := 0.0
	var frame_times := PackedFloat32Array()
	var render_cpu_ms := 0.0
	var render_gpu_ms := 0.0
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	# Two warm-up seconds so shader compilation does not poison the average.
	await get_tree().create_timer(2.0).timeout
	var start := Time.get_ticks_usec()
	var previous := start
	while elapsed < seconds:
		if travelling:
			leg = _travel(elapsed / seconds, leg)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		elapsed = (now - start) * 0.000001
		var frame_ms := (now - previous) * .001
		if travelling and frame_ms > 33.333:
			print("BENCHMARK_HITCH leg=%s at=%.3f dt=%.2f cpu=%.2f gpu=%.2f draw_pipelines=%d surface_pipelines=%d" % [
				ROUTE[leg][0], elapsed, frame_ms, Performance.get_monitor(Performance.TIME_PROCESS)*1000.,
				RenderingServer.viewport_get_measured_render_time_gpu(viewport),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)])
		frame_times.append(frame_ms)
		if travelling:
			leg_times[leg].append(frame_ms)
		previous = now
		frames += 1
		render_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		render_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	for i in leg_times.size():
		var samples := leg_times[i]
		if samples.is_empty():
			push_error("Missed benchmark segment " + ROUTE[i][0])
			get_tree().quit(1)
			return
		samples.sort()
		var duration := 0.
		for ms in samples:
			duration += ms
		print("BENCHMARK_ROUTE leg=%s frames=%d fps=%.1f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f" % [
			ROUTE[i][0], samples.size(), samples.size() * 1000. / duration,
			samples[int(samples.size() * .95)], samples[int(samples.size() * .99)], samples[-1]])
	frame_times.sort()
	print("BENCHMARK_STALLS over33=%d over50=%d over100=%d" % [
		frames - frame_times.bsearch(1000./30., false), frames - frame_times.bsearch(50., false),
		frames - frame_times.bsearch(100., false)])
	var minimum := 1000.0 / maxf(frame_times[-1], 0.001)
	var average := float(frames) / maxf(elapsed, 0.0001)
	var instances := 0
	if marine_life != null and marine_life.has_method("measure_visible_instances"):
		instances = marine_life.measure_visible_instances()
	var size := get_window().size
	print("BENCHMARK seconds=%.1f frames=%d avg_fps=%.1f min_fps=%.1f visible_instances=%d quality=%s resolution=%dx%d"
		% [elapsed, frames, average, minimum, instances,
			SettingsManager.QUALITY_NAMES_ZH[SettingsManager.get_quality()], size.x, size.y])
	print("BENCHMARK_TIMING p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f render_cpu_ms=%.2f render_gpu_ms=%.2f primitives=%d calls=%d" % [
		frame_times[int(frames * 0.50)], frame_times[int(frames * 0.95)], frame_times[int(frames * 0.99)],
		render_cpu_ms / frames, render_gpu_ms / frames, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("BENCHMARK_DONE")
	get_tree().quit()
