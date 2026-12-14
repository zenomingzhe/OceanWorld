extends Node
## Runs only when OW_SELFTEST is set. Individual world systems own their local probes.

@onready var player: PlayerController = get_parent().player
@onready var marine_life: MarineLifeManager = get_parent().marine_life
@onready var weather: WeatherTimeSystem = get_parent().weather
@onready var ocean: MeshInstance3D = get_parent().ocean
@onready var codex: CodexScreen = get_parent().codex
@onready var settings_screen: SettingsScreen = get_parent().settings_screen
@onready var hud: CanvasLayer = get_parent().hud
@onready var terrain: TerrainBuilder = get_parent().terrain


func _ready() -> void:
	var test := OS.get_environment("OW_SELFTEST")
	if test.is_empty():
		return
	match test:
		"weather":
			await _selftest_weather()
		"quality":
			await _selftest_quality()
		"habits":
			await _selftest_habits()
		"navigation":
			await _selftest_navigation()
		"completion":
			await _selftest_completion()
		"flora":
			await _selftest_flora()
		"survey":
			await _selftest_survey()
		"ecology":
			await _selftest_ecology()
		"island":
			await _selftest_island()
		"sites":
			await _selftest_sites()
		"dive":
			await _selftest_dive()
		"surface":
			await _selftest_surface()
		"hover":
			await _selftest_hover()
		"save":
			await _selftest_save()
		"ui":
			await _selftest_ui()
		"quiz":
			await _selftest_quiz()
		"period":
			await _selftest_period()
		"logic":
			await _selftest_logic()
		"creature":
			await _selftest_creature()
		"roam":
			# 巡游要真的跑一段时间才看得出来：等 25 秒再看锚点动了多远。
			await get_tree().create_timer(25.0).timeout
			if marine_life != null and marine_life.has_method("run_roam_selftest"):
				marine_life.call("run_roam_selftest")
		_:
			return


func _click_control(button: Control) -> void:
	# Let nested containers and scroll bars finish layout, then go through
	# the actual GUI hit test so covered or off-screen controls fail.
	await get_tree().process_frame
	await get_tree().process_frame
	var center := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = center
		click.global_position = center
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)


func _selftest_navigation() -> void:
	while not marine_life.is_built():
		await get_tree().process_frame
	await get_tree().physics_frame
	var game := get_parent()
	const FieldGuide := preload("res://scripts/world/field_guide.gd")
	var guide: FieldGuide = game.guide
	weather.set_process(false)
	weather.set_time_of_day(0.5)
	var misses := []
	var visits := 0
	var fewest := 999
	for id: String in CreatureDatabase.species_ids:
		var anchors := guide.anchors(id)
		fewest = mini(anchors.size(), fewest)
		if anchors.size() < 3:
			misses.append(id + " count")
		for i in anchors.size():
			for j in i:
				if anchors[i].distance_to(anchors[j]) < guide.SITE_SPACING:
					misses.append(id + " spacing")
		if not guide.active(id):
			var activity: String = CreatureDatabase.get_species(id).get("activity", "diurnal")
			weather.set_time_of_day(0.25 if activity == "crepuscular" else (0.0 if activity == "nocturnal" else 0.5))
		var seen := {}
		for i in anchors.size():
			var arrived := guide.visit_species(id, player, marine_life, terrain, game.perception.habitats)
			game.perception._refresh()
			var number := guide.current_number(id)
			var hit: String = game.perception.target_species_id()
			if not arrived or seen.has(number) or hit != id:
				misses.append("%s#%d hit=%s" % [id, number, hit])
			seen[number] = true
			visits += 1
		if OS.get_environment("OW_ECOLOGY_AUDIT") == "1":
			print("NAV,%s,%d" % [id, anchors.size()])
	print("NAV_CHECK species=", CreatureDatabase.count(), " visits=", visits, " min=", fewest, " misses=", misses)

	# Real menu shortcuts, an explicit time change and two short presses.
	weather.set_time_of_day(0.0)
	_send_key(KEY_TAB, true)
	await get_tree().process_frame
	_send_key(KEY_TAB, false)
	await get_tree().process_frame
	var menu_ok := codex.is_open() and get_tree().paused
	if menu_ok:
		codex._select_species("blue_tang")
		await _click_control(codex._visit_button)
		await get_tree().process_frame
		menu_ok = not get_tree().paused and guide.focused_id() == "blue_tang" and not weather.is_night
	var first := guide.current_number("blue_tang")
	_send_key(KEY_SHIFT, true)
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.keycode = KEY_G
	key.shift_pressed = true
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	_send_key(KEY_SHIFT, false)
	await get_tree().create_timer(.25).timeout
	var switched := guide.focused_id() == "blue_tang" and guide.current_number("blue_tang") != first
	_send_key(KEY_E, true)
	await get_tree().process_frame
	_send_key(KEY_E, false)
	await get_tree().create_timer(2.3).timeout
	var tapped := LearningSystem.observation_count("blue_tang") == 1
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		Input.parse_input_event(click)
		await get_tree().process_frame
	await get_tree().create_timer(1.4).timeout
	var clicked := LearningSystem.observation_count("blue_tang") == 2
	codex.open()
	codex._select_species("blue_tang")
	var marker := codex._detail_box.find_child("Site0", true, false) as Button
	if marker != null:
		await _click_control(marker)
	await get_tree().process_frame
	var map_ok := not get_tree().paused and guide.current_number("blue_tang") == 1 \
		and guide.focused_id() == "blue_tang" and LearningSystem.current_scan_target().is_empty()
	codex.open(CodexScreen.Page.SITES)
	var island := codex._page_host.find_child("lighthouse_island", true, false) as Button
	if island != null:
		await _click_control(island)
	var landed := not get_tree().paused and terrain.get_habitat_at(player.global_position) == "lighthouse_island"
	var beach := player.global_position
	var shore_id := guide.visit_nearby(player, marine_life, terrain, game.perception.habitats)
	game.perception._refresh()
	landed = landed and shore_id == "coconut_palm" and game.perception.target_species_id() == shore_id
	# The local tour cannot silently become a full tour when its radius is empty.
	var empty_water := Vector3(3000., -8., 3000.)
	player.global_position = empty_water
	var exhausted := guide.visit_nearby(player, marine_life, terrain, game.perception.habitats)
	landed = landed and exhausted.is_empty() and player.global_position == empty_water
	guide.cancel()
	player.move_to_dive_site(beach)
	print("LOCAL_TOUR shore=", shore_id, " empty=", exhausted.is_empty(), " stayed=", landed)
	_send_key(KEY_H, true)
	await get_tree().process_frame
	_send_key(KEY_H, false)
	await get_tree().process_frame
	var helped: bool = hud._help_panel.visible
	_send_key(KEY_T, true)
	await get_tree().process_frame
	_send_key(KEY_T, false)
	await get_tree().process_frame
	var link := codex._page_host.find_child("Go_task_reef_census",true,false) as Button
	if link != null:
		await _click_control(link)
	await get_tree().process_frame
	var task_id := guide.focused_id()
	var route_ok: bool = helped and not hud._help_panel.visible and not get_tree().paused and not LearningSystem.is_discovered(task_id) \
		and not task_id.is_empty() and CreatureDatabase.get_species(task_id).habitat.has("coral_reef")
	print("SELFTEST_TASK_LINK id=",task_id," result=", "PASS" if route_ok else "FAIL")
	codex.open()
	codex._select_species("green_sea_turtle")
	await get_tree().process_frame
	await _click_control(codex._search_area)
	await get_tree().process_frame
	var hunt: bool = not get_tree().paused and game.hud.seeking == "green_sea_turtle" \
		and guide.focused_id().is_empty() and not player.observing
	var point := guide.current_number("green_sea_turtle")
	player.global_position.x += 2.
	var before_aim := player.global_position
	_send_key(KEY_G, true)
	await get_tree().process_frame
	_send_key(KEY_G, false)
	await get_tree().process_frame
	hunt = hunt and guide.focused_id() == "green_sea_turtle" and game.hud.seeking == "green_sea_turtle" \
		and point == guide.current_number("green_sea_turtle") and player.global_position.distance_to(before_aim) < .1 \
		and game.perception.target_species_id() == "green_sea_turtle"
	print("SEARCH_AIM acquired=", hunt, " focus=", guide.focused_id(), " target=", game.perception.target_species_id(),
		" seeking=", hud.seeking, " moved=", player.global_position.distance_to(before_aim))
	# A swimming turtle turns. An explicit return must frame the same animal
	# from a clear vantage at this site, which can move with its heading.
	player.global_position.x += 12.
	_send_key(KEY_SHIFT, true)
	await get_tree().process_frame
	_send_key(KEY_G, true)
	await get_tree().process_frame
	_send_key(KEY_G, false)
	_send_key(KEY_SHIFT, false)
	await get_tree().process_frame
	var range_to_subject := player.camera.global_position.distance_to(guide.search_position("green_sea_turtle", marine_life))
	hunt = hunt and hud.seeking == "" and guide.current_number("green_sea_turtle") == point \
		and guide.focused_id() == "green_sea_turtle" and game.perception.target_species_id() == "green_sea_turtle" \
		and range_to_subject < 5.
	print("SELFTEST_SEARCH site=", point, " distance=", range_to_subject, " result=", "PASS" if hunt else "FAIL")
	var ok := misses.is_empty() and menu_ok and switched and tapped and clicked and map_ok and landed and route_ok and hunt
	print("SELFTEST_NAVIGATION menu=%s switch=%s key=%s mouse=%s chart=%s island=%s result=%s"
		% [menu_ok, switched, tapped, clicked, map_ok, landed, "PASS" if ok else "FAIL"])
	get_tree().quit()


func _selftest_weather() -> void:
	while not terrain.is_built():
		await get_tree().process_frame
	weather.auto_weather = false
	weather.set_process(false)
	weather.set_time_of_day(0.5)
	weather.set_weather("cloudy", true)
	var changes: Array[String] = []
	weather.weather_changed.connect(func(id: String, _amount: float) -> void: changes.append(id))
	var ok := is_zero_approx(weather.rainfall) and is_zero_approx(AudioManager._weather_target)
	weather.cycle_weather()
	var previous := 0.0
	# Interrupt a manual storm halfway. All consumers must continue from the
	# current blend, and the weather announcement fires only once per switch.
	for i in 25:
		weather._process(0.1)
		var rain := weather.rainfall
		ok = ok and rain >= previous and rain - previous < 0.07
		ok = ok and is_equal_approx(rain, player._rainfall) and is_equal_approx(rain, AudioManager._weather_target)
		previous = rain
	var peak := previous
	var waves := WaveModel.amplitude_scale
	weather.cycle_weather()
	ok = ok and is_equal_approx(previous, weather.rainfall) and is_equal_approx(waves, WaveModel.amplitude_scale)
	for i in 51:
		weather._process(0.1)
		ok = ok and weather.rainfall <= previous and previous - weather.rainfall < 0.07
		previous = weather.rainfall
	ok = ok and peak > 0.3 and peak < 0.6 and changes == ["storm", "fog"]
	ok = ok and is_zero_approx(previous) and is_zero_approx(AudioManager._weather_target)
	ok = ok and is_equal_approx(WaveModel.amplitude_scale, 0.72)
	weather.set_weather("storm", true)
	ok = ok and is_equal_approx(player._rainfall, 1.0) and is_equal_approx(WaveModel.amplitude_scale, 2.2)
	weather.set_weather("cloudy")
	weather._process(5.0)
	ok = ok and weather.rainfall > 0.8
	weather._process(17.1)
	ok = ok and is_zero_approx(weather.rainfall) and is_zero_approx(AudioManager._weather_target)
	weather.set_weather("clear", true)
	for id in ["breeze", "drizzle", "cloudy", "storm", "fog", "clear"]:
		weather.cycle_weather()
		for step in 52:
			weather._process(.1)
		ok = ok and weather.weather_id == id and is_equal_approx(WaveModel.amplitude_scale, WeatherTimeSystem.WEATHER[id].waves)
		if id == "drizzle":
			ok = ok and weather.wetness > .1 and player._rainfall > .1 and player._rainfall < .45
	var score_ok := _check_music()
	print("SELFTEST_MUSIC layers=", AudioManager.score.layers.size(), " result=", "PASS" if score_ok else "FAIL")
	ok = ok and score_ok
	var recovery_ok := _check_school_recovery()
	var fog_ok := await _check_fog_transition()
	ok = ok and recovery_ok and fog_ok
	print("SELFTEST_WEATHER interrupted_rain=%.3f switches=%d waves=%.2f recovery=%s fog=%s result=%s"
		% [peak, changes.size(), waves, recovery_ok, fog_ok, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _check_music() -> bool:
	const Score := preload("res://scripts/managers/adaptive_score.gd")
	var day := Score.arrangement(0., .5, 0., .1)
	var deep := Score.arrangement(60., .5, 0., .1)
	var rain := Score.arrangement(0., .5, 1., 1.)
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0 or AudioManager.score.layers.size() != 4:
		return false
	for layer: AudioStreamPlayer in AudioManager.score.layers:
		if absf(layer.stream.get_length() - 96.) > .02 or not layer.stream.loop:
			return false
		if DisplayServer.get_name() != "headless" and not layer.playing:
			return false
	var volume: float = SettingsManager.get_value("music_volume")
	SettingsManager.set_value("music_volume", .17)
	var changed := absf(db_to_linear(AudioServer.get_bus_volume_db(bus)) - .17) < .001
	SettingsManager.set_value("music_volume", volume)
	return changed and day.y > deep.y and deep.z > day.z and rain.w > day.w and rain.y < day.y


func _check_school_recovery() -> bool:
	var school := MarineLifeManager.RenderGroup.new()
	school.flee_offset = Vector3.RIGHT * school.flee_limit
	school.flee_timer = 0.2
	school.flee_direction = Vector3.RIGHT
	var retention := MarineLifeManager.escape_retention(0.25)
	school.advance_escape(0.25, retention)
	if absf(retention - 0.893597347) > 0.000006 or not is_equal_approx(school.flee_offset.length(), school.flee_limit):
		return false
	# More than three minutes of recovery. No endlessly shrinking residuals.
	for i in 800:
		school.advance_escape(0.25, retention)
	if school.flee_offset != Vector3.ZERO:
		return false
	school.flee_offset = Vector3(INF, 0, 0)
	school.advance_escape(0.25, retention)
	return school.flee_offset == Vector3.ZERO


## Run the live key path with the whole scene ticking. The interpolation
## assertions above intentionally advance the weather system in isolation.
func _check_fog_transition() -> bool:
	player.frozen = true
	player.global_position = Vector3(0, 3.3, 0)
	weather.set_process(true)
	weather.set_weather("storm", true)
	await get_tree().create_timer(0.35).timeout
	if player._rain != null and not player._rain.emitting:
		return false
	var before := marine_life._elapsed
	_send_key(KEY_B, true)
	await get_tree().process_frame
	_send_key(KEY_B, false)
	await get_tree().create_timer(WeatherTimeSystem.MANUAL_TRANSITION_TIME + 0.4).timeout
	if weather.weather_id != "fog" or not is_zero_approx(weather.rainfall):
		return false
	if player._rain != null and (player._rain.emitting or player._rain.visible):
		return false
	if not is_equal_approx(get_parent().environment_controller._weather_fog, WeatherTimeSystem.WEATHER.fog.fog):
		return false
	if marine_life._elapsed <= before:
		return false
	for group in marine_life.groups:
		if not group.flee_offset.is_finite() or not group.node.global_position.is_finite():
			return false
	_send_key(KEY_B, true)
	await get_tree().process_frame
	_send_key(KEY_B, false)
	await get_tree().process_frame
	return weather.weather_id == "clear"


## Run the live targeting path for every entry. Batch the discovery writes here.
## Navigation, survey and flora cover the timed scan, GUI and per-scan autosave.
func _selftest_completion() -> void:
	while not marine_life.is_built():
		await get_tree().physics_frame
	var game := get_parent()
	weather.set_process(false)
	var misses := []
	var ids := CreatureDatabase.catalogue_ids()
	var scans := 0
	for hour: float in [0., .25, .5]:
		weather.set_time_of_day(hour)
		for id: String in ids:
			if LearningSystem.is_discovered(id) or not game.guide.active(id):
				continue
			if not game.guide.visit_species(id, player, marine_life, terrain, game.perception.habitats):
				continue
			game.perception._refresh()
			if game.perception.target_species_id() != id:
				continue
			# Accelerate only the elapsed scan time. Go through the HUD and the
			# same autosave as a click, including a partially filled reticle.
			hud.request_scan()
			hud._update_scan(.6)
			if LearningSystem.current_scan_target() != id or LearningSystem.is_discovered(id):
				misses.append("scan_start:" + id)
			hud._update_scan(.61)
			if LearningSystem.is_discovered(id) and hud.last_observation == id:
				scans += 1
			if LearningSystem.discovered.size() % 40 == 0:
				await get_tree().process_frame
	# Prove the last autosave is sufficient without retaining live progress.
	LearningSystem.discovered.clear()
	LearningSystem.completed_tasks.clear()
	LearningSystem.task_state.clear()
	LearningSystem.load_game()
	for id in ids:
		if int(LearningSystem.discovered.get(id, {}).get("scans", 0)) != 1:
			misses.append(id)
	for task: Dictionary in CreatureDatabase.tasks:
		if not LearningSystem.is_task_done(task.id):
			misses.append(task.id)
	var progress := LearningSystem.task_progress("task_complete")
	var ok := misses.is_empty() and progress == Vector2i(ids.size(),ids.size()) and scans == 1012
	print("SELFTEST_COMPLETION progress=", progress, " scans=", scans, " tasks=", LearningSystem.completed_task_count(),
		" misses=", misses, " result=", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func _selftest_flora() -> void:
	while not marine_life.is_built():
		await get_tree().physics_frame
	var game := get_parent()
	var misses := []
	var plants := CreatureDatabase.ids_in_group("coastal_flora").duplicate()
	var visits := 0
	weather.set_process(false)
	weather.set_time_of_day(.5)
	for id: String in plants:
		var sites: Array = game.guide.anchors(id)
		if sites.is_empty():
			misses.append(id + " missing")
		for i in sites.size():
			visits += 1
			var arrived: bool = game.guide.visit_species(id, player, marine_life, terrain, game.perception.habitats, false, i)
			game.perception._refresh()
			if not arrived or game.perception.target_species_id() != id:
				misses.append([id, i, arrived, game.perception.target_species_id()])
				continue
			if i == 0:
				await get_tree().create_timer(.32).timeout
				Input.action_press("scan")
				await get_tree().create_timer(2.35).timeout
				Input.action_release("scan")
				await get_tree().process_frame
				if LearningSystem.observation_count(id) != 1 or hud.last_observation != id:
					misses.append([id,"scan",game.perception.target_species_id(),player.global_position, LearningSystem.observation_count(id),hud.last_observation])
					continue
				_send_key(KEY_R, true)
				await get_tree().process_frame
				_send_key(KEY_R, false)
				await get_tree().process_frame
				if codex._review == null:
					misses.append(id + " review")
				else:
					codex._review._choose(codex._review.question.correct)
					codex.set_page(CodexScreen.Page.LIBRARY)
					if codex._selected_species != id or codex._preview == null:
						misses.append(id + " preview")
				codex.close()
	LearningSystem.load_game()
	var ok := misses.is_empty() and plants == CreatureDatabase.ids_in_group("coastal_flora") and plants.size() == 12 and LearningSystem.reviewed_count() == plants.size() \
		and LearningSystem.completed_tasks.has("task_mangroves") and LearningSystem.completed_tasks.has("task_botany")
	print("SELFTEST_FLORA specimens=", terrain.flora.size(), " visits=", visits, " reviewed=", LearningSystem.reviewed_count(),
		" misses=", misses, " result=", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## Travel by the bound key and scan a rendered member of every new species.
func _selftest_survey() -> void:
	while not marine_life.is_built():
		await get_tree().physics_frame
	var game := get_parent()
	var deep := preload("res://scripts/world/deep_sea.gd").ENCOUNTERS
	var field_review := preload("res://scripts/ui/field_review.gd")
	var ok := true
	var scaled := {}
	var copies := {}
	for group in marine_life.groups:
		var record := CreatureDatabase.get_species(group.species_id)
		var sizes: Array = record.size_cm
		var lower := float(sizes[0])
		if record.has("size_basis"):
			lower *= float(record.variant.scale[0])
		for scale_factor: float in group.instance_scales:
			var cm: float = group.mesh_length * scale_factor * 100.0
			if cm < lower - .01 or cm > float(sizes[1]) + .01:
				ok = false
		scaled[group.species_id] = true
		if deep.has(group.species_id):
			copies[group.species_id] = int(copies.get(group.species_id, 0)) + 1
	for animal in marine_life.large_creatures:
		scaled[animal.species_id] = true
		ok = ok and is_equal_approx(animal.size_m, CreatureDatabase.species_size_m(animal.species_id))
	for key: String in field_review.QUESTIONS:
		ok = ok and CreatureDatabase.has_species(key)
	for id: String in CreatureDatabase.catalogue_ids():
		var q: Dictionary = field_review.make_question(id)
		var unique := {}
		for option: String in q.options:
			unique[option] = true
		ok = ok and unique.size() == 3 and not q.hint.is_empty()
		ok = ok and q.options.size() == 3 and q.options.has(q.correct) and not q.explanation.is_empty()
	ok = ok and scaled.size() == CreatureDatabase.count()
	print("SURVEY_MODELS ", scaled.size(), " sizes_and_cards=", ok)
	var seen := 0
	for id: String in deep:
		var visited: String = game._guided_visit()
		await get_tree().create_timer(.55).timeout
		if visited != id or game.perception.target_species_id() != id or copies.get(id, 0) < 2:
			print("SURVEY_MISS ", id, " visited=", visited, " hit=", game.perception.target_species_id())
			ok = false
			continue
		seen += 1
		if id == "giant_tubeworm":
			Input.action_press("scan")
			await get_tree().create_timer(2.35).timeout
			Input.action_release("scan")
			await get_tree().process_frame
			ok = ok and LearningSystem.observation_count(id) == 1 and hud.last_observation == id
			_send_key(KEY_R, true)
			await get_tree().process_frame
			_send_key(KEY_R, false)
			await get_tree().process_frame
			if not codex.is_open() or codex._review == null:
				print("SURVEY_MISS review")
				ok = false
			else:
				var q: Dictionary = codex._review.question
				var wrong: Array = q.options.duplicate()
				wrong.erase(q.correct)
				codex._review._choose(wrong.front())
				codex._review._choose(wrong.front())
				ok = ok and LearningSystem.reviewed_count() == 0 and q.hint != q.explanation
				ok = ok and not codex._review._feedback.text.contains("共生细菌")
				codex._review._choose(q.correct)
				codex._review._choose(q.correct)
				ok = ok and LearningSystem.quiz_stats.asked == 2
				codex.set_page(CodexScreen.Page.LIBRARY)
				ok = ok and codex._selected_species == id and codex._preview != null
				codex.close()
				LearningSystem.load_game()
				ok = ok and LearningSystem.reviewed_count() == 1
		if id == "barreleye":
			ok = ok and player.observing and player.camera.fov < 30.0
			var lens_pace := marine_life._pace
			_send_key(KEY_Q, true)
			await get_tree().process_frame
			_send_key(KEY_Q, false)
			await get_tree().create_timer(0.5).timeout
			var released := not player.observing and is_equal_approx(marine_life._pace, 1.0)
			# Aim once, then hold a normal scan without the guide following the fish.
			game.guide.cancel()
			game.perception._refresh()
			Input.action_press("scan")
			await get_tree().create_timer(0.4).timeout
			var scan_pace := marine_life._pace
			await get_tree().create_timer(0.95).timeout
			Input.action_release("scan")
			var logged := LearningSystem.is_discovered(id)
			await get_tree().create_timer(0.45).timeout
			var resumed := is_equal_approx(marine_life._pace, 1.0)
			var pace_ok := lens_pace < 0.4 and released and scan_pace < 0.4 and logged and resumed
			print("SELFTEST_PACE lens=%.2f released=%s scan=%.2f logged=%s resumed=%s result=%s"
				% [lens_pace, released, scan_pace, logged, resumed, "PASS" if pace_ok else "FAIL"])
			ok = ok and pace_ok
	game.guide.cancel()
	var recognized := false
	for record: Dictionary in terrain.prop_records:
		if record.name != "mineral_vent":
			continue
		var point: Vector3 = record.position + Vector3.UP * record.center_y * record.scale
		player.move_to_dive_site(point + Vector3(0, .5, 3.6))
		var dir := player.camera.global_position.direction_to(point)
		player.set_look(rad_to_deg(asin(dir.y)), rad_to_deg(atan2(-dir.x, -dir.z)))
		game.perception._refresh()
		if game.perception.current_target.get("note") == "mineral_vent":
			recognized = game.perception.target_species_id().is_empty()
			break
	ok = ok and recognized
	print("SELFTEST_SURVEY species=%d tour=%d notes=%s reviewed=%d result=%s" % [
		scaled.size(), seen, recognized, LearningSystem.reviewed_count(), "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _selftest_habits() -> void:
	while not marine_life.is_built():
		await get_tree().process_frame
	await get_tree().physics_frame
	const Assets := preload("res://scripts/creatures/creature_assets.gd")
	var errors := []
	var seen := {}
	var residents := []
	var swimmers := {}
	var breaths := 0
	var kraits := 0
	var shelters := {}
	var reflexes := {}
	var checked_vent := false
	var index = get_parent().perception.habitats
	for prop in terrain.prop_records:
		if prop.name != "mineral_vent" or not prop.has("inverse"):
			continue
		# Check both sides of one actual stack, including its rotation and scale.
		var pose: Transform3D = prop.inverse.affine_inverse()
		var eye := pose * Vector3(0., 2., 2.8)
		var hidden := pose * Vector3(0., 2., -2.8)
		var clear := pose * Vector3(0., 2., 2.2)
		index.nearby(eye, eye.direction_to(hidden), .05)
		checked_vent = index.blocked(eye, hidden) and not index.blocked(eye, clear)
		if checked_vent:
			break
	if not checked_vent:
		errors.append("mineral vent line of sight")
	marine_life.set_activity_period("night")
	for group in marine_life.groups:
		var id := group.species_id
		var entry := CreatureDatabase.get_species(id)
		var stroke := Assets.stroke_for(entry)
		seen[id] = stroke
		if group.count <= 0 or group.node.multimesh.mesh == null or group.material.get_shader_parameter("motion_style") != stroke:
			errors.append(id + " render")
		if group.sessile and (not group.benthic or group.crawl or group.roam_enabled):
			errors.append(id + " fixed")
		if id == "hippocampus_bargibanti" and (group.count != 2 or not group.node.has_node("Muricella") \
				or group.swim_radius > .0 or not group.tethered or group.roam_enabled):
			errors.append(id + " host")
		if id in MarineLifeManager.RESIDENTS and (not group.resident or group.roam_enabled or group.sim_enabled):
			errors.append(id + " home")
		if id in ["christmas_worm", "garden_eel", "giant_clam"]:
			var spot := group.node.to_global(group.instance_origins[0])
			marine_life._update_withdrawal(group, spot, .5)
			if not group.withdraws or group.instance_custom[0].a < .99:
				errors.append(id + " retract")
			var hidden := marine_life.instance_position(group, 0)
			marine_life._update_withdrawal(group, spot + Vector3.UP * 12, 3.)
			if group.instance_custom[0].a > .01 or (id != "giant_clam" and hidden.y >= spot.y):
				errors.append(id + " reopen")
			reflexes[id] = int(reflexes.get(id, 0)) + 1
		if id in ["banggai_cardinalfish", "christmas_worm"]:
			var expected := "brain_coral" if id == "christmas_worm" else "long_spined_urchin"
			if group.host == null or group.host.species_id != expected or group.anchor.distance_to(marine_life._host_top(group.host)) > .19:
				errors.append(id + " host")
			else:
				shelters[id] = int(shelters.get(id, 0)) + 1
		if group.sea_snake:
			group.node.multimesh.visible_instance_count = -1
			var surfaced := {}
			var submerged := {}
			# A deep-water snake can spend more than a minute on each leg.
			var cycle := 65.0 + 2.0 * maxf(6.0, -group.anchor.y * 1.65)
			for step in ceili(2.0 * cycle):
				marine_life._update_kraits(group, step)
				for i in group.count:
					var p := marine_life.instance_position(group, i)
					var surface := float(marine_life._ocean.water_height_at(p))
					if absf(p.y - surface) < .04:
						surfaced[i] = true
						var hits := marine_life.scan_candidates(p + Vector3.BACK, Vector3.FORWARD, 4.0, .99)
						if not hits.any(func(hit: Dictionary): return hit.species_id == id):
							errors.append(id + " surface scan")
					if surfaced.has(i) and p.y <= group.anchor.y + .2:
						submerged[i] = true
			if submerged.size() != group.count:
				errors.append("%s breath %d/%d returned %d at %s" % [id, surfaced.size(), group.count, submerged.size(), group.anchor])
			kraits += submerged.size()
		if id == "clownfish":
			if group.host == null or group.host.species_id != "magnificent_anemone":
				errors.append(id + " missing host")
			else:
				residents.append(group)
		if id in ["moon_jelly", "comb_jelly", "bloodybelly", "blue_dragon_nudibranch"] and (not group.drifter or group.sim_enabled):
			errors.append(id + " plankton")
	marine_life.set_activity_period("day")
	for group in marine_life.groups:
		if group.host != null and group.node.visible and not group.host.node.is_visible_in_tree():
			errors.append(group.species_id + " hidden host by day")
		if group.species_id == "banggai_cardinalfish" and group.host != null:
			var host_pos := marine_life.instance_position(group.host, 0)
			marine_life._update_groups(.4, group.anchor, PackedVector3Array())
			if host_pos.distance_to(marine_life.instance_position(group.host, 0)) > .001 or group.shelter < .7:
				errors.append("urchin shelter")
	for fish: MarineLifeManager.RenderGroup in residents:
		for frame in 4:
			marine_life._update_groups(.2, fish.anchor, PackedVector3Array())
		var shelter := marine_life.instance_position(fish.host, 0)
		if fish.shelter < .99 or fish.node.global_position.distance_to(shelter) > .3:
			errors.append("shelter " + str(fish.anchor))
		for frame in 15:
			marine_life._update_groups(.2, fish.anchor + Vector3.RIGHT * 8, PackedVector3Array())
		if fish.shelter > .01:
			errors.append("emerge")
	for animal in marine_life.large_creatures:
		var id := animal.species_id
		if swimmers.has(id):
			continue
		var entry := CreatureDatabase.get_species(id)
		seen[id] = Assets.stroke_for(entry)
		swimmers[id] = true
		var player_anim := animal._animation_player
		if player_anim == null or player_anim.current_animation.is_empty() or player_anim.get_animation(player_anim.current_animation).loop_mode != Animation.LOOP_LINEAR:
			errors.append(id + " animation")
		var air: bool = entry.group in ["mammalia", "reptilia"]
		var surfaced := false
		var returned := false
		animal._next_breath = 0.0
		for frame in 1800:
			animal.advance(.1)
			if animal._surface_hold > 0 and animal.global_position.y >= animal._breath_y - .07:
				surfaced = true
			if surfaced and animal.global_position.y <= animal._surface_limit() and not animal._surfacing:
				returned = true
				break
		if air != surfaced or air != returned:
			errors.append(id + " breath")
		if returned:
			breaths += 1
	print("HABIT_CHECK hosts=%s responses=%s" % [shelters, reflexes])
	if shelters.size() != 2 or reflexes.size() != 3:
		errors.append("missing microhabitat")
	if LearningSystem.task_progress("task_complete").y != CreatureDatabase.catalogue_count():
		errors.append("collection target")
	for id in CreatureDatabase.species_ids:
		if String(CreatureDatabase.get_species(id).get("observation_zh", "")).is_empty():
			errors.append(id + " missing observation")
		if not seen.has(id):
			errors.append(id + " absent")
		elif OS.get_environment("OW_ECOLOGY_AUDIT") == "1":
			print("STROKE,%s,%s" % [id, Assets.Stroke.keys()[seen[id]]])
	var ok := errors.is_empty() and residents.size() >= 3 and breaths > 0 and kraits > 0
	print("SELFTEST_HABITS species=%d hosts=%d swimmers=%d surfaced=%d kraits=%d errors=%s result=%s" % [
		seen.size(), residents.size(), swimmers.size(), breaths, kraits, errors, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _selftest_ecology() -> void:
	while not terrain.is_built():
		await get_tree().physics_frame
	var audit := preload("res://scripts/dev/ecology_audit.gd").new()
	var ok := audit.run(marine_life, terrain)
	get_tree().quit(0 if ok else 1)


func _selftest_island() -> void:
	while not terrain.is_built():
		await get_tree().physics_frame
	const Banks := preload("res://scripts/world/outer_reefs.gd")
	var chart: Control = hud.chart
	var progress := chart.get_node("../CodexProgress") as Control
	var ui_ok := chart.is_visible_in_tree() and not chart.get_global_rect().intersects(progress.get_global_rect()) \
		and chart.get_viewport_rect().encloses(chart.get_global_rect())
	_send_key(KEY_I, true)
	await get_tree().create_timer(0.6).timeout
	_send_key(KEY_I, false)
	var pos := player.global_position
	var landed := terrain.get_habitat_at(pos) == "lighthouse_island" and player.is_on_floor() \
		and not player.is_submerged and pos.y > 0.85 and pos.length() > 620
	var local: Vector2 = chart.world_to_map(pos)
	var mapped: bool = not chart.overview and local.distance_to(chart.CENTRE) < 1.0
	_send_key(KEY_M, true)
	await get_tree().create_timer(0.2).timeout
	_send_key(KEY_M, false)
	var north_east: Vector2 = chart.world_to_map(pos) - chart.CENTRE
	var south_west: Vector2 = chart.world_to_map(Banks.CRESCENT_CENTER) - chart.CENTRE
	mapped = mapped and chart.overview and north_east.x > 0 and north_east.y < 0 \
		and south_west.x < 0 and south_west.y > 0 and south_west.length() < chart.RADIUS
	_send_key(KEY_M, true)
	await get_tree().physics_frame
	_send_key(KEY_M, false)
	await get_tree().create_timer(0.15).timeout
	mapped = mapped and not chart.overview
	var schools := 0
	for group in marine_life.groups:
		var bank := terrain.get_habitat_at(group.spawn_anchor)
		if Banks.SHOALS.has(bank) and Banks.SHOALS[bank].has(group.species_id) and group.spawn_anchor.y < 0:
			schools += 1
	# Exercise movement, buoyancy and the shore collision without teleporting.
	Input.action_press("move_back")
	Input.action_press("sprint")
	await get_tree().create_timer(3.15).timeout
	Input.action_release("move_back")
	Input.action_press("descend")
	await get_tree().create_timer(0.62).timeout
	Input.action_release("descend")
	var wet := player.is_underwater and player.global_position.z > pos.z + 18
	Input.action_press("move_forward")
	await get_tree().create_timer(11.8).timeout
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await get_tree().create_timer(0.5).timeout
	var returned := player.is_on_floor() and not player.is_submerged and player.global_position.z < pos.z
	var tower: Vector3 = Banks.ISLAND_CENTER + Banks.Island.TOWER
	var stop_distance := player.global_position.z - tower.z
	var climbed := player.global_position.y > 10.0 and stop_distance > 3.1 and stop_distance < 4.5
	_send_key(KEY_I,true)
	await get_tree().process_frame
	_send_key(KEY_I,false)
	await get_tree().process_frame
	var up := player.global_position
	Input.action_press("move_right")
	await get_tree().create_timer(.72).timeout
	Input.action_release("move_right")
	climbed = climbed and player.on_gallery and up.y > 28. and player.global_position.distance_to(up) > .6
	_send_key(KEY_I,true)
	await get_tree().process_frame
	_send_key(KEY_I,false)
	await get_tree().process_frame
	climbed = climbed and not player.on_gallery and player.near_tower()
	player.move_to_dive_site(Vector3(PlayerController.WORLD_HARD_LIMIT + 5.0, -10, 0))
	await get_tree().create_timer(0.2).timeout
	var bounded := absf(player.global_position.x - PlayerController.WORLD_HARD_LIMIT) < 0.1
	var ok := ui_ok and landed and mapped and wet and returned and climbed and bounded \
		and schools == Banks.SHOALS.lighthouse_island.size() + Banks.SHOALS.crescent_reef.size()
	print("SELFTEST_ISLAND ui=%s landed=%s mapped=%s dive=%s return=%s tower=%.2fm limit=%s schools=%d result=%s"
		% [ui_ok, landed, mapped, wet, returned, stop_distance, bounded, schools, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _selftest_sites() -> void:
	while not terrain.is_built():
		await get_tree().physics_frame
	var offshore := preload("res://scripts/world/outer_reefs.gd").SIGHTINGS
	var scanned := {}
	var completed := 0
	var ok := true
	for expected: String in ["seagrass_meadow", "rocky_reef", "sponge_garden",
			"kelp_forest", "sandy_flat", "deep_sea", "crescent_reef", "lighthouse_island",
			"caldera_isle", "tidal_isle", "sunring_atoll", "coral_reef"]:
		_send_key(KEY_F6, true)
		await get_tree().create_timer(0.25).timeout
		_send_key(KEY_F6, false)
		var pos := player.global_position
		var actual := terrain.get_habitat_at(pos)
		ok = ok and actual == expected
		if preload("res://scripts/world/outer_reefs.gd").LANDFALL.has(expected):
			ok = ok and pos.y > 0 and player.is_on_floor()
		else:
			ok = ok and pos.y < -1.0 and pos.y > terrain.ground_height_at(pos.x, pos.z) + 1.0
		print("SITE expected=%s actual=%s position=%s" % [expected, actual, pos])
		for group in marine_life.groups:
			var id: String = group.species_id
			if not offshore.has(id) or scanned.has(id) or group.spawn_anchor.distance_to(pos) > 13.0:
				continue
			if not CreatureDatabase.get_species(id).habitat.has(expected):
				continue
			for i in group.count:
				var target := marine_life.instance_position(group, i)
				var eye := player.camera.global_position
				var hit := marine_life.find_scan_target(eye, eye.direction_to(target), 22.0, 0.99999)
				if hit.get("species_id") == id and get_parent().perception._has_line_of_sight(target):
					LearningSystem.start_scan(id)
					LearningSystem.advance_scan(2.0)
					if LearningSystem.is_discovered(id):
						scanned[id] = true
					break
		if LearningSystem.completed_tasks.has("task_" + expected):
			completed += 1
	for id: String in offshore:
		if not scanned.has(id):
			print("SITE_MISSING ", id)
	ok = ok and scanned.size() == offshore.size() and completed == 3
	print("SELFTEST_SITES scanned=%d tasks=%d result=%s" % [scanned.size(), completed, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _selftest_dive() -> void:
	await get_tree().create_timer(2.5).timeout
	if player == null:
		get_tree().quit()
		return
	var before := float(player.get("depth_m"))
	var before_under := bool(player.get("is_underwater"))
	Input.action_press("descend")
	await get_tree().create_timer(2.5).timeout
	Input.action_release("descend")
	var after := float(player.get("depth_m"))
	var after_under := bool(player.get("is_underwater"))
	print("SELFTEST_DIVE before_depth=%.2f after_depth=%.2f underwater=%s->%s result=%s"
		% [before, after, before_under, after_under,
			"PASS" if after > before + 2.5 and after_under else "FAIL"])
	get_tree().quit()


## OW_SELFTEST=hover: a diver who lets go of the controls at −15 m must stay
## exactly there. The old buoyancy gate (`offset > -3.0`) was the wrong sign, so
## the surface spring ran at every depth and shot the player back to the top.
##
## The weather clock is frozen and the swell flattened for the measurement:
## `depth_m` is measured against the (moving) water surface, so a 2.5 m
## peak-to-trough swell would otherwise dominate the number with wave motion
## instead of diver drift. `body_drift` is also reported — that is the number the
## diver actually feels, and it is unaffected by the swell.
func _selftest_hover() -> void:
	await get_tree().create_timer(2.5).timeout
	if player == null:
		print("SELFTEST_HOVER result=FAIL (no player)")
		get_tree().quit()
		return
	# Freeze the weather/time driver (it re-pushes the wave amplitude 10×/s) and
	# flatten the sea so the depth readout measures the diver, not the swell.
	if weather != null:
		weather.set_process(false)
	if ocean != null and ocean.has_method("set_wave_amplitude"):
		ocean.set_wave_amplitude(0.05)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dive_timeout := 20.0
	var dive_elapsed := 0.0
	Input.action_press("descend")
	while dive_elapsed < dive_timeout:
		await get_tree().physics_frame
		dive_elapsed += get_physics_process_delta_time()
		if float(player.get("depth_m")) >= 15.0:
			break
	Input.action_release("descend")
	var release_depth := float(player.get("depth_m"))
	# Let the swim glide settle first: measuring from the release instant would
	# measure the (intentional) coast, not the buoyancy.
	await get_tree().create_timer(0.75).timeout
	var start_depth := float(player.get("depth_m"))
	var start_y := float(player.global_position.y)
	var max_drift := 0.0
	var sample_time := 0.0
	while sample_time < 5.0:
		await get_tree().physics_frame
		sample_time += get_physics_process_delta_time()
		max_drift = maxf(max_drift, absf(float(player.global_position.y) - start_y))
	var end_depth := float(player.get("depth_m"))
	var end_y := float(player.global_position.y)
	var depth_drift := absf(end_depth - start_depth)
	var body_drift := absf(end_y - start_y)
	var reached := release_depth >= 14.0
	var still_down := bool(player.get("is_underwater"))

	# --- Seabed rest: keep descending to the bottom, let go and confirm the diver
	# sits on the floor instead of sinking through or bouncing off it. -----------
	var bottom_y := 0.0
	var rest_drift := 99.0
	var unpinned := true
	var terrain_node: Node = terrain
	if terrain_node != null and terrain_node.has_method("ground_height_at"):
		Input.action_press("descend")
		var descend_elapsed := 0.0
		var previous_y := float(player.global_position.y)
		while descend_elapsed < 14.0:
			await get_tree().physics_frame
			descend_elapsed += get_physics_process_delta_time()
			var now_y := float(player.global_position.y)
			if now_y > previous_y - 0.0005 and descend_elapsed > 1.0:
				break   # floor contact: the descent stopped
			previous_y = now_y
		Input.action_release("descend")
		await get_tree().create_timer(1.5).timeout
		bottom_y = float(player.global_position.y)
		await get_tree().create_timer(2.0).timeout
		rest_drift = absf(float(player.global_position.y) - bottom_y)
		var ground := float(terrain_node.call("ground_height_at",
			float(player.global_position.x), float(player.global_position.z)))
		# Wedge the capsule 2 m *inside* the seabed and make sure it is recovered.
		player.global_position.y = ground - 2.0
		await get_tree().create_timer(0.5).timeout
		unpinned = float(player.global_position.y) > ground + 0.3
		bottom_y = ground

	print("SELFTEST_HOVER release_depth=%.2f start_depth=%.2f end_depth=%.2f depth_drift_5s=%.3f body_drift_5s=%.3f max_body_drift=%.3f seabed_y=%.2f rest_drift_2s=%.3f unpinned=%s underwater=%s result=%s"
		% [release_depth, start_depth, end_depth, depth_drift, body_drift, max_drift,
			bottom_y, rest_drift, unpinned, still_down,
			"PASS" if reached and depth_drift < 0.5 and body_drift < 0.5 and still_down
				and rest_drift < 0.25 and unpinned else "FAIL"])
	get_tree().quit()


func _selftest_surface() -> void:
	# Let go of everything and confirm the player settles with eyes above water.
	await get_tree().create_timer(6.0).timeout
	var depth := float(player.get("depth_m")) if player != null else -1.0
	var under := bool(player.get("is_underwater")) if player != null else true
	var body_y := float(player.global_position.y) if player != null else 0.0
	var camera_y := 0.0
	var water_y := 0.0
	if player != null:
		camera_y = float((player.get("camera") as Camera3D).global_position.y)
		water_y = float(player.get("_last_water_height"))
	print("SELFTEST_SURFACE depth=%.2f underwater=%s body_y=%.2f camera_y=%.2f water_y=%.2f result=%s"
		% [depth, under, body_y, camera_y, water_y,
			"PASS" if depth < 1.0 and not under else "FAIL"])
	get_tree().quit()


## Write -> corrupt the main file -> reload: progress must come back from `.bak`
## (and the primary save must be clean again). Uses a separate save path so a
## developer's real codex progress is never touched.
func _selftest_save() -> void:
	await get_tree().create_timer(0.8).timeout
	var original_path := LearningSystem.current_save_path()
	var test_path := original_path + ".recovery"
	var suffixes: Array[String] = ["", ".tmp", ".bak", ".corrupt", ".bak.tmp"]
	_remove_test_save(test_path, suffixes)

	LearningSystem.set_save_path(test_path)
	LearningSystem.discovered.clear()
	LearningSystem.completed_tasks.clear()
	var ids := CreatureDatabase.species_ids
	var first_id := String(ids[0]) if ids.size() > 0 else ""
	var second_id := String(ids[1]) if ids.size() > 1 else ""
	if not first_id.is_empty():
		LearningSystem.start_scan(first_id)
		LearningSystem.advance_scan(2.0)
	if not second_id.is_empty():
		LearningSystem.record_observation(second_id)
		LearningSystem.save_game()

	var main_written := FileAccess.file_exists(test_path)
	var backup_written := FileAccess.file_exists(test_path + ".bak")

	# Simulate a half-written / truncated save (the pre-C-01 failure mode).
	var corrupt := FileAccess.open(test_path, FileAccess.WRITE)
	if corrupt != null:
		corrupt.store_string("{\"version\": 2, \"discovered\": {\"unterminated")
		corrupt.close()
	LearningSystem.discovered.clear()
	LearningSystem.last_save_warning = ""
	LearningSystem.load_game()
	var recovered_first := LearningSystem.is_discovered(first_id) \
		and not LearningSystem.is_discovered(second_id) \
		and int(LearningSystem.discovered[first_id].scans) == 1 \
		and LearningSystem.task_progress("task_first_contact") == Vector2i(1, 1)
	var warning_raised := not LearningSystem.last_save_warning.is_empty()
	var primary_clean := bool(JSON.parse_string(
		FileAccess.get_file_as_string(test_path)) is Dictionary)
	# The recovered state must be writable again (no lingering corrupt main file).
	LearningSystem.save_game()
	var reread_ok := bool(JSON.parse_string(
		FileAccess.get_file_as_string(test_path)) is Dictionary)

	# An empty object is valid JSON but cannot replace progress. Recover the
	# interrupted write even without a backup and clear stale in-memory stats.
	_remove_test_save(test_path, [".corrupt", ".bak"])
	var pending := FileAccess.open(test_path + ".tmp", FileAccess.WRITE)
	pending.store_string(JSON.stringify({"version": 2, "discovered": {second_id: {"scans": 2}}}))
	pending.close()
	var empty := FileAccess.open(test_path, FileAccess.WRITE)
	empty.store_string("{}")
	empty.close()
	LearningSystem.quiz_stats.asked = 50
	LearningSystem.load_game()
	var migrated: bool = LearningSystem.is_discovered(second_id) and not LearningSystem.is_discovered(first_id) \
		and LearningSystem.quiz_stats.asked == 0 and LearningSystem.observation_count(second_id) == 1 \
		and not FileAccess.file_exists(test_path + ".tmp")
	LearningSystem.set_save_path(original_path)
	_remove_test_save(test_path, suffixes)
	print("SELFTEST_SAVE main=%s bak=%s recovered=%s warning=%s primary_clean=%s rewrite_ok=%s migrated=%s result=%s"
		% [main_written, backup_written, recovered_first, warning_raised, primary_clean,
			reread_ok, migrated,
			"PASS" if main_written and backup_written and recovered_first and warning_raised
				and primary_clean and reread_ok and migrated else "FAIL"])
	get_tree().quit()


func _remove_test_save(path: String, suffixes: Array[String]) -> void:
	for suffix: String in suffixes:
		var candidate := path + suffix
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))


## A menu must (a) pause the simulation and (b) set the global UI input gate, so
## WASD / E cannot leak into gameplay while the player interacts with the UI.
func _selftest_ui() -> void:
	await get_tree().create_timer(1.0).timeout
	if player == null or codex == null:
		print("SELFTEST_UI result=FAIL (missing nodes)")
		get_tree().quit()
		return
	var depth_before := float(player.get("depth_m"))
	codex.open(CodexScreen.Page.QUIZ)
	await get_tree().create_timer(0.3).timeout
	var paused_while_open := get_tree().paused
	var modal_flag := InputBindings.ui_modal
	Input.action_press("descend")
	await get_tree().create_timer(0.7).timeout
	Input.action_release("descend")
	var moved := absf(float(player.get("depth_m")) - depth_before)
	codex.close()
	await get_tree().create_timer(0.3).timeout
	var resumed := not get_tree().paused and not InputBindings.ui_modal
	var quiz_action := InputMap.has_action("toggle_quiz")

	# Check the default and remapped physical keys after the menu releases input.
	var flashlight_on := not player.flashlight.visible
	for key in [KEY_L, KEY_F]:
		if key != KEY_L:
			InputBindings.rebind("toggle_flashlight", key)
		for enabled in [true, false]:
			_send_key(key, true)
			await get_tree().process_frame
			_send_key(key, false)
			await get_tree().create_timer(0.2).timeout
			var state := "已开" if enabled else "已关"
			flashlight_on = flashlight_on and player.flashlight.is_visible_in_tree() == enabled \
				and hud._lamp_label.text.contains(OS.get_keycode_string(key)) \
				and hud._lamp_label.text.contains(state)
	# The low-light shortcut follows rebinding and leaves the lamp under player control.
	var previous_time := weather.time_of_day
	weather.set_time_of_day(0.0)
	hud._update_world_info()
	flashlight_on = flashlight_on and not player.flashlight.visible \
		and hud._lamp_label.text.contains("[F] 打开头灯")
	weather.set_time_of_day(previous_time)
	InputBindings.reset_to_defaults()

	# Accessibility restyle rebuilds the HUD in place; no orphan roots may pile up
	# (C-21 / QA-14). The settings screen itself must also restyle while open.
	SettingsManager.set_value("ui_font_scale", 1.35)
	settings_screen.ui_restyle_requested.emit()
	await get_tree().create_timer(0.05).timeout
	var hud_roots := _control_child_count(hud)
	settings_screen.open(SettingsScreen.Page.CONTROLS)
	await get_tree().create_timer(0.05).timeout
	SettingsManager.set_value("ui_font_scale", 1.5)
	settings_screen.ui_restyle_requested.emit()
	await get_tree().create_timer(0.05).timeout
	var settings_restyled := _control_child_count(settings_screen) == 1
	var settings_still_open: bool = bool(settings_screen.is_open()) and get_tree().paused
	settings_screen.close()
	SettingsManager.set_value("ui_font_scale", 1.0)
	settings_screen.ui_restyle_requested.emit()
	# Persist the restored value immediately so a self-test run never leaves the
	# developer's accessibility font scale changed.
	SettingsManager.save_settings()
	await get_tree().create_timer(0.05).timeout
	var restyle_ok: bool = hud_roots == 1 and settings_restyled and settings_still_open

	# Changing pages, filtering to zero, and reopening must not leave stale details.
	var id := CreatureDatabase.species_ids[0]
	LearningSystem.record_observation(id)
	codex.open()
	var library_ok: bool = codex._preview != null and codex._matches.size() == CreatureDatabase.catalogue_count() \
		and codex._grid.get_child_count() > 0 and codex._grid.get_child_count() < 120
	await get_tree().process_frame
	await get_tree().process_frame
	codex._grid_view.scroll_vertical = 50000
	await get_tree().process_frame
	library_ok = library_ok and codex._species_buttons.has(codex._matches[-1])
	codex._progress_filter = 2
	codex._refresh_species_grid()
	library_ok = library_ok and codex._matches.has(id) and not codex._matches.has(CreatureDatabase.species_ids[-1])
	codex._progress_filter = 0
	codex._select_species("giant_squid")
	codex._on_search_text_changed("抹香鲸")
	await get_tree().create_timer(.35).timeout
	library_ok = library_ok and codex._selected_species == "sperm_whale" and codex._matches.has("giant_squid")
	for query: String in ["椰", "椰子", "COCONUT PALM", "Cocos nucifera", "coconut_palm"]:
		library_ok = library_ok and CreatureDatabase.search(query, 1) == PackedStringArray(["coconut_palm"])
	codex._on_search_text_changed("no_such_species_123")
	await get_tree().create_timer(0.35).timeout
	library_ok = library_ok and codex._grid.get_child_count() == 0 and codex._preview == null
	codex._on_search_text_changed(CreatureDatabase.get_species(id).name_latin)
	await get_tree().create_timer(0.35).timeout
	codex.close()
	codex.open()
	library_ok = library_ok and codex._grid.get_child_count() == 1 and codex._preview != null
	codex.close()

	# C-06 end-to-end: K must be a bound action whose handler opens the quiz page.
	# (Feeds the same input pipeline a real key press uses.)
	var k_opens_quiz := false
	var esc_closes := false
	_send_key(KEY_K, true)
	await get_tree().create_timer(0.25).timeout
	k_opens_quiz = bool(codex.is_open()) and int(codex.current_page()) == int(CodexScreen.Page.QUIZ)
	_send_key(KEY_K, false)
	if k_opens_quiz:
		var quiz: Control = codex._quiz
		var score_ok: bool = not quiz._questions.is_empty()
		if score_ok:
			var answer: int = quiz._questions[0].correct_index
			await _click_control(quiz._answer_buttons[answer])
			score_ok = quiz._progress.text.ends_with("1" if SettingsManager.is_chinese() else "1 correct") \
				and quiz._correct == 1 and quiz._answered_count == 1
		print("SELFTEST_SCORE immediate=", score_ok, " result=", "PASS" if score_ok else "FAIL")
		k_opens_quiz = k_opens_quiz and score_ok
	_send_key(KEY_ESCAPE, true)
	await get_tree().create_timer(0.25).timeout
	esc_closes = not bool(codex.is_open()) and not get_tree().paused
	_send_key(KEY_ESCAPE, false)
	if codex.is_open():
		codex.close()

	print("SELFTEST_UI paused=%s modal=%s moved=%.3f resumed=%s quiz_action=%s flashlight=%s restyle=%s k_quiz=%s esc_close=%s library=%s result=%s"
		% [paused_while_open, modal_flag, moved, resumed, quiz_action, flashlight_on,
			restyle_ok, k_opens_quiz, esc_closes, library_ok,
			"PASS" if paused_while_open and modal_flag and moved < 0.05 and resumed
				and quiz_action and flashlight_on and restyle_ok and k_opens_quiz
				and esc_closes and library_ok else "FAIL"])
	get_tree().quit()


func _send_key(keycode: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _control_child_count(layer: Node) -> int:
	var count := 0
	for child: Node in layer.get_children():
		if child is Control:
			count += 1
	return count


## Every quiz template (including the array-valued `habitat` one) must produce
## well-formed 4-option questions.
func _selftest_quiz() -> void:
	await get_tree().create_timer(0.5).timeout
	var templates: Array = CreatureDatabase.quiz_templates.templates
	var samples := 0
	var ok := true
	for template: Dictionary in templates:
		var checked := 0
		for id: String in CreatureDatabase.catalogue_ids():
			var question := LearningSystem.QuizGenerator.build_question(template, id)
			if question.is_empty():
				continue
			var answers: Array = question.answers
			var correct := int(question.correct_index)
			var unique := {}
			for answer: String in answers:
				unique[answer] = true
			if correct < 0 or correct >= 4 or answers.size() != 4 or unique.size() != 4:
				ok = false
				continue
			ok = ok and String(question.explain).contains(answers[correct])
			if id == "clownfish" and template.answer_field == "diet":
				ok = ok and "浮游动物" in question.explain and "底栖藻类" in question.explain
			if id == "giant_tubeworm" and template.answer_field == "habitat":
				ok = ok and "1900" in question.explain and "压缩" in question.explain
			if template.answer_field == "habitat":
				var habitats: Array = CreatureDatabase.get_species(id).habitat
				for index in range(habitats.size()):
					var label := CreatureDatabase.habitat_label(habitats[index])
					ok = ok and answers.find(label) == (correct if index == 0 else -1)
			checked += 1
		ok = ok and checked > 0
		samples += checked
	# A homogeneous four-species pool used to produce a short or empty quiz.
	var pool := {}
	for id: String in CreatureDatabase.ids_in_group("osteichthyes").slice(0, 4):
		pool[id] = true
	var first := LearningSystem.QuizGenerator.generate(8, {"clownfish":true}, true)
	ok = ok and not first.is_empty() and LearningSystem.QuizGenerator.generate(8,{},true).is_empty()
	var tubes := LearningSystem.QuizGenerator.generate(8, {"giant_tubeworm":true}, true)
	ok = ok and not tubes.is_empty() and tubes[0].template_id == "habitat_type"
	for item: Dictionary in first:
		ok = ok and item.species_id == "clownfish" and String(item.explain).contains("眼斑双锯鱼")
	var challenge := LearningSystem.QuizGenerator.generate(8,{},false)
	var categories := {}
	for item: Dictionary in challenge:
		categories[item.template_id] = true
	ok = ok and challenge.size() == 8 and categories.size() == templates.size()
	var quiz := LearningSystem.QuizGenerator.generate(8, pool, true)
	var pairs := {}
	for question: Dictionary in quiz:
		ok = ok and pool.has(question.species_id)
		pairs[question.species_id + "|" + question.template_id] = true
	ok = ok and quiz.size() == 8 and pairs.size() == 8 and samples > 0
	print("SELFTEST_QUIZ questions=%d templates=%d small_pool=%d result=%s"
		% [samples, templates.size(), pairs.size(), "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


## C-11 / C-12 regression: nocturnal shoals must be hidden by day and shown at
## night, and the "Night shift" task may only count discoveries made after dark.
func _selftest_period() -> void:
	await get_tree().create_timer(1.2).timeout
	if marine_life == null or weather == null:
		print("SELFTEST_PERIOD result=FAIL (missing nodes)")
		get_tree().quit()
		return
	var hidden_by_day := 0
	var visible_by_day := 0
	for group: Variant in marine_life.groups:
		if String((group as Object).get("activity")) != "nocturnal":
			continue
		var node: Node = (group as Object).get("node")
		if node != null and node.visible:
			visible_by_day += 1
		else:
			hidden_by_day += 1
	weather.set_time_of_day(0.0)   # midnight
	await get_tree().create_timer(0.4).timeout
	var visible_at_night := 0
	for group: Variant in marine_life.groups:
		if String((group as Object).get("activity")) != "nocturnal":
			continue
		var node: Node = (group as Object).get("node")
		if node != null and node.visible:
			visible_at_night += 1

	# A night visitor must not disappear between pressing E and filling the ring.
	weather.set_time_of_day(6.15/24.)
	var held := weather.is_night
	weather.on_guide_arrival()
	weather.time_of_day = 6.28/24.
	weather._apply_sun()
	held = held and weather.is_night
	LearningSystem.start_scan("gymnothorax_undulatus")
	weather._arrival_grace = 0.
	weather._apply_sun()
	held = held and weather.is_night and WeatherTimeSystem.current_is_night
	LearningSystem.cancel_scan()
	weather._apply_sun()
	held = held and not weather.is_night and not WeatherTimeSystem.current_is_night
	print("SELFTEST_DAWN result=", "PASS" if held else "FAIL")
	weather.set_time_of_day(0.0)

	# --- task_night_shift: only night discoveries count ---------------------
	var original_path := LearningSystem.current_save_path()
	var save_path := original_path + ".period"
	LearningSystem.set_save_path(save_path)
	var night_task: Dictionary = {}
	for entry: Variant in CreatureDatabase.tasks:
		if entry is Dictionary \
				and String((entry as Dictionary).get("id", "")) == "task_night_shift":
			night_task = entry
			break
	var nocturnal_unseen: Array[String] = []
	for id: String in CreatureDatabase.species_ids:
		var entry := CreatureDatabase.get_species(id)
		if String(entry.get("activity", "")) == "nocturnal" \
				and not LearningSystem.is_discovered(id):
			nocturnal_unseen.append(id)
	var night_ok := false
	var day_ok := false
	if not night_task.is_empty() and nocturnal_unseen.size() >= 2:
		LearningSystem.record_observation(nocturnal_unseen[0])
		var after_night := LearningSystem.task_progress("task_night_shift").x
		weather.set_time_of_day(0.5)   # noon
		await get_tree().create_timer(0.3).timeout
		LearningSystem.record_observation(nocturnal_unseen[1])
		var after_day := LearningSystem.task_progress("task_night_shift").x
		night_ok = after_night >= 1
		day_ok = after_day == after_night
	LearningSystem.set_save_path(original_path)
	for suffix: String in ["", ".tmp", ".bak", ".corrupt"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("SELFTEST_PERIOD day_hidden=%d day_visible=%d night_visible=%d night_task=%s daytime_not_counted=%s result=%s"
		% [hidden_by_day, visible_by_day, visible_at_night, night_ok, day_ok,
			"PASS" if hidden_by_day > 0 and visible_by_day == 0 and visible_at_night > 0
				and night_ok and day_ok else "FAIL"])
	get_tree().quit()


## Headless assertions for wiring that has no visible side effect: the SOCIAL state
## must be reachable (S-03), variant/behaviour JSON params must be normalized
## (S-01/S-02), and a scan must reset when the scanner switches species (C-02).
func _selftest_logic() -> void:
	await get_tree().create_timer(0.5).timeout
	var social_state := CreatureBehavior.choose_state(0.0, 0.0, false,
		CreatureBehavior.State.CRUISE, 20.0, true)
	var social_ok := social_state == CreatureBehavior.State.SOCIAL
	var variant_ok := false
	var behavior_ok := false
	var scan_ok := true
	var ids := CreatureDatabase.species_ids
	if ids.size() >= 2:
		var first := String(ids[0])
		var variant := CreatureDatabase.variant_params(first)
		variant_ok = not String(variant.get("tail_type", "")).is_empty() \
			and float(variant.get("body_ratio", 0.0)) > 0.0 \
			and float(variant.get("fin_scale", 0.0)) > 0.0
		var behavior := CreatureDatabase.behavior_params(first)
		behavior_ok = float(behavior.get("alert_distance", 0.0)) > 0.0 \
			and float(behavior.get("flee_speed_mult", 0.0)) > 0.0

		LearningSystem.start_scan(first)
		LearningSystem.advance_scan(0.5)
		var progress_a := LearningSystem.scan_progress_value()
		LearningSystem.start_scan(String(ids[1]))
		var progress_b := LearningSystem.scan_progress_value()
		scan_ok = progress_a > 0.0 and progress_b == 0.0 \
			and LearningSystem.current_scan_target() == String(ids[1])
		LearningSystem.cancel_scan()
	print("SELFTEST_LOGIC social=%s variant=%s behavior=%s scan_retarget=%s result=%s"
		% [social_ok, variant_ok, behavior_ok, scan_ok,
			"PASS" if social_ok and variant_ok and behavior_ok and scan_ok else "FAIL"])
	get_tree().quit()


## QA-04 (large creatures must not be white untextured models) and C-15 (a shark
## must flee away from the threat, not toward the world origin) are assertable
## headlessly, so they are part of the automated suite rather than screenshot-only.
func _selftest_creature() -> void:
	await get_tree().create_timer(1.0).timeout
	if marine_life == null or marine_life.large_creatures.is_empty():
		print("SELFTEST_CREATURE result=FAIL (no large creatures)")
		get_tree().quit()
		return
	var creature: Node3D = marine_life.large_creatures[0]
	var mesh_instance := _first_mesh_instance(creature)
	var tinted := mesh_instance != null and mesh_instance.material_override != null
	var start := creature.global_position
	# A threat 2 m in front of the animal: it must turn and swim away from it.
	var threat := start + Vector3(0.0, 0.0, -2.0)
	var fled_during := false
	for step in range(24):
		creature.call("add_threat", threat, 1.0, 22.0)
		creature.call("advance", 0.1)
		if int(creature.get("state")) == CreatureBehavior.State.FLEE:
			fled_during = true
	var moved := creature.global_position - start
	var away := start - threat
	var moved_away := moved.dot(away) > 0.0
	print("SELFTEST_CREATURE species=%s tinted=%s fled=%s moved_away=%s result=%s"
		% [String(creature.get("species_id")), tinted, fled_during, moved_away,
			"PASS" if tinted and fled_during and moved_away else "FAIL"])
	get_tree().quit()


func _first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child: Node in node.get_children():
		var found := _first_mesh_instance(child)
		if found != null:
			return found
	return null


func _selftest_quality() -> void:
	await get_tree().create_timer(0.5).timeout
	var original := SettingsManager.get_quality()
	var original_vertices := (ocean.mesh as ArrayMesh).surface_get_array_len(0)
	SettingsManager.set_value("quality", SettingsManager.Quality.LOW)
	await get_tree().process_frame
	await get_tree().process_frame
	var low_vertices := (ocean.mesh as ArrayMesh).surface_get_array_len(0)
	var visible := marine_life.measure_visible_instances()
	var budget := int(SettingsManager.quality_preset_value("instance_budget"))
	var wind_ok := terrain._plant_materials.size() > 1
	for material: ShaderMaterial in terrain._plant_materials:
		wind_ok = wind_ok and float(material.get_shader_parameter("sway_time")) > 0.0 \
			and material.get_shader_parameter("wind_direction") is Vector2
	SettingsManager.set_value("quality", original)
	await get_tree().process_frame
	await get_tree().process_frame
	var restored := original_vertices == (ocean.mesh as ArrayMesh).surface_get_array_len(0)
	var ok := restored and low_vertices < original_vertices and wind_ok \
		and visible > 0 and visible <= budget and marine_life.measure_visible_instances() > visible
	print("SELFTEST_QUALITY vertices=%d->%d visible=%d wind=%s restored=%s result=%s"
		% [original_vertices, low_vertices, visible, wind_ok, restored, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)
