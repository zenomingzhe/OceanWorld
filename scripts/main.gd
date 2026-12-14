extends Node3D
## Root of the running world.
##
## Creates the world and connects UI, weather and gameplay once terrain is ready.

const BOOT_BANNER := "OCEANWORLD BOOT OK"

const OCEAN_SCENE := preload("res://scenes/ocean/ocean.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const UNDERWATER_EFFECT_SCRIPT := preload("res://scripts/world/underwater_effect.gd")
const ENVIRONMENT_CONTROLLER_SCRIPT := preload("res://scripts/world/environment_controller.gd")
const TERRAIN_BUILDER_SCRIPT := preload("res://scripts/world/terrain_builder.gd")
const MARINE_LIFE_SCENE := preload("res://scenes/creatures/marine_life.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const CODEX_SCENE := preload("res://scenes/ui/codex.tscn")
const PERCEPTION_SCRIPT := preload("res://scripts/creatures/perception.gd")
const WEATHER_SCRIPT := preload("res://scripts/managers/weather_time_system.gd")
const SETTINGS_SCENE := preload("res://scenes/ui/settings.tscn")
const CLOUDS_SCENE_PATH := "res://scenes/sky/volumetric_clouds.tscn"

## Where the player starts: a few metres above the surface so the first thing the
## player sees is the drop into the water.
const SPAWN_POSITION := Vector3(0.0, 3.5, 0.0)

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var moon: DirectionalLight3D = $Moon
@onready var boot_camera: Camera3D = $BootCamera

var ocean: Node3D
var player: PlayerController
var terrain: TerrainBuilder
var marine_life: MarineLifeManager
var environment_controller: Node
var underwater_effect: CanvasLayer
var perception: Node
var hud: CanvasLayer
var codex: CodexScreen
var weather: WeatherTimeSystem
var clouds: Node
var settings_screen: SettingsScreen
var guide := preload("res://scripts/world/field_guide.gd").new()


var _landfall: CanvasLayer


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	var automatic := not OS.get_environment("OW_SELFTEST").is_empty() or not _capture_path().is_empty() \
		or not OS.get_environment("OW_BENCHMARK").is_empty()
	if DisplayServer.get_name() != "headless" and not automatic:
		_landfall = preload("res://scripts/ui/landfall.gd").new()
		_landfall.name = "Landfall"
		add_child(_landfall)
		await _landfall.stage("测绘海床","Charting the seafloor",.08)
	print_rich("[b]=== OceanWorld ===[/b]")
	environment_controller = ENVIRONMENT_CONTROLLER_SCRIPT.new()
	environment_controller.name = "EnvironmentController"
	add_child(environment_controller)
	environment_controller.setup(world_environment)
	_setup_sun_rig()

	underwater_effect = UNDERWATER_EFFECT_SCRIPT.new()
	underwater_effect.name = "UnderwaterEffect"
	underwater_effect.sun = sun
	add_child(underwater_effect)

	_spawn_ocean()
	_spawn_terrain()
	_spawn_clouds()
	_spawn_weather()
	_spawn_marine_life()
	_spawn_player()
	_spawn_ui()
	if terrain.is_built():
		_on_terrain_ready()
	else:
		terrain.terrain_ready.connect(_on_terrain_ready, CONNECT_ONE_SHOT)
	SettingsManager.quality_changed.connect(_on_quality_changed)
	_on_quality_changed(SettingsManager.get_quality())
	_boot_report()
	_start_dev_tools()


func _start_dev_tools() -> void:
	if OS.get_environment("OW_EXPEDITION") != "" and OS.get_environment("OW_ISOLATED") == "1":
		add_child(preload("res://scripts/dev/expedition.gd").new())
		return
	if OS.get_environment("OW_HOTRELOAD") == "1":
		CreatureDatabase.database_loaded.connect(_on_ui_restyle)
		add_child(preload("res://scripts/dev/catalog_watcher.gd").new())
	if not OS.get_environment("OW_SELFTEST").is_empty():
		add_child(preload("res://scripts/dev/gameplay_tests.gd").new())
		return
	var path := _capture_path()
	if not path.is_empty() or not OS.get_environment("OW_BENCHMARK").is_empty():
		var runner := preload("res://scripts/dev/capture_runner.gd").new()
		runner.capture_path = path
		add_child(runner)


## Persist everything that would otherwise be lost when the player closes the
## window with the OS close button (progress is saved incrementally, settings are
## not). Also called by the "退出游戏" button through the settings screen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if SettingsManager != null:
			SettingsManager.save_settings()
		if LearningSystem != null:
			LearningSystem.save_game()
		get_tree().quit()


# ---------------------------------------------------------------------------
# World setup
# ---------------------------------------------------------------------------

func _setup_sun_rig() -> void:
	sun.rotation_degrees = Vector3(-32.0, -138.0, 0.0)
	sun.light_color = Color("#fff2d6")
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.42

	moon.rotation_degrees = Vector3(-58.0, 62.0, 0.0)
	moon.light_color = Color("#9fc0ff")
	moon.light_energy = 0.0
	moon.visible = false


func _spawn_ocean() -> void:
	ocean = OCEAN_SCENE.instantiate()
	ocean.name = "Ocean"
	add_child(ocean)
	environment_controller.ocean = ocean


func _spawn_terrain() -> void:
	terrain = TERRAIN_BUILDER_SCRIPT.new()
	terrain.name = "Terrain"
	add_child(terrain)


## The volumetric cloud system is optional: if its scene is not present (or fails to
## build) the game still runs, just without clouds.
func _spawn_clouds() -> void:
	if not ResourceLoader.exists(CLOUDS_SCENE_PATH):
		return
	var scene: PackedScene = ResourceLoader.load(CLOUDS_SCENE_PATH) as PackedScene
	if scene == null:
		return
	clouds = scene.instantiate()
	if clouds == null:
		return
	clouds.name = "VolumetricClouds"
	clouds.sun = sun
	add_child(clouds)


func _spawn_weather() -> void:
	weather = WEATHER_SCRIPT.new()
	weather.name = "WeatherTime"
	add_child(weather)
	weather.setup(sun, moon, environment_controller, ocean, clouds)


func _spawn_marine_life() -> void:
	marine_life = MARINE_LIFE_SCENE.instantiate()
	marine_life.name = "MarineLife"
	add_child(marine_life)


func _on_terrain_ready() -> void:
	if _landfall != null:
		get_tree().paused = true
		await _landfall.stage("绘制岛屿与礁盘","Mapping the islands and reefs",.33)
	await marine_life.setup(terrain, ocean, _landfall)
	guide.prepare(marine_life)
	_wire_systems()
	if _landfall != null:
		_landfall.finish()
		_landfall = null
		get_tree().paused = false
	print("OCEANWORLD WORLD READY")


func _spawn_ui() -> void:
	perception = PERCEPTION_SCRIPT.new()
	perception.name = "Perception"
	add_child(perception)

	hud = HUD_SCENE.instantiate()
	hud.name = "HUD"
	add_child(hud)

	codex = CODEX_SCENE.instantiate()
	codex.name = "Codex"
	codex.guide = guide
	codex.terrain = terrain
	codex.visit_requested.connect(_visit_species)
	codex.search_area_requested.connect(func(id: String) -> void: _visit_species(id, -1, true))
	codex.site_requested.connect(_visit_site)
	add_child(codex)
	codex.next_visit_requested.connect(_guided_visit.bind(true))
	codex.closed.connect(_refresh_modal_state)
	codex.opened.connect(_refresh_modal_state)

	settings_screen = SETTINGS_SCENE.instantiate()
	settings_screen.name = "Settings"
	add_child(settings_screen)
	settings_screen.closed.connect(_refresh_modal_state)
	settings_screen.opened.connect(_refresh_modal_state)
	settings_screen.ui_restyle_requested.connect(_on_ui_restyle)


## Connect the systems that need both the creature world and the UI to exist.
func _wire_systems() -> void:
	# Resolve school motion before tracking and reticle projection.
	marine_life.process_priority = -2
	process_priority = -1
	perception.setup(player.camera, marine_life, terrain.prop_records)
	hud.setup(player, perception, terrain, ocean)
	hud.bind_marine_life(marine_life)
	weather.bind_marine_life(marine_life)
	hud.bind_weather(weather)
	weather.precipitation_changed.connect(player.set_weather_visual)
	weather.wind_changed.connect(terrain.set_wind)
	player.set_weather_visual(weather.rainfall, weather.wind_direction * weather.wind_strength, weather.daylight())
	terrain.set_wind(weather.wind_direction, weather.wind_strength)
	settings_screen.bind_world(hud, underwater_effect, player)


func _on_quality_changed(_tier: int) -> void:
	environment_controller.apply_quality()
	ocean.apply_quality(float(SettingsManager.quality_preset_value("ocean_resolution", 1.0)))
	marine_life.set_instance_budget(int(SettingsManager.quality_preset_value("instance_budget", 12000)))


func _refresh_modal_state() -> void:
	var modal_open: bool = (codex != null and codex.is_open()) \
		or (settings_screen != null and settings_screen.is_open())
	InputBindings.set_ui_modal(modal_open)
	if hud != null and hud.has_method("set_modal_open"):
		hud.set_modal_open(modal_open)
	# A real pause: creatures, weather, scanning and the player all stop while a
	# menu is open. The UI CanvasLayers are set to PROCESS_MODE_ALWAYS so they keep
	# receiving clicks and keys. `get_tree().paused` is restored on close.
	get_tree().paused = modal_open
	if not modal_open:
		InputBindings.capture_pointer()


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	# Must be set after `add_child` or `global_position` is meaningless.
	player.global_position = _spawn_position()
	player.bind_ocean(ocean)
	player.terrain = terrain
	player.water_state_changed.connect(_on_player_water_state_changed)
	player.depth_changed.connect(_on_player_depth_changed)

	# The player camera owns the view from now on.
	if boot_camera != null:
		boot_camera.current = false
		boot_camera.queue_free()


func _on_player_water_state_changed(underwater: bool) -> void:
	if environment_controller != null:
		environment_controller.set_underwater(underwater)
	if underwater_effect != null:
		underwater_effect.set_underwater(underwater)
	# The cloud shell is only meaningful above the water line.
	if clouds != null and clouds.has_method("set_underwater"):
		clouds.set_underwater(underwater)


func _on_player_depth_changed(depth_m: float) -> void:
	if underwater_effect != null:
		underwater_effect.set_depth(depth_m)


# ---------------------------------------------------------------------------
# Boot report / self-check
# ---------------------------------------------------------------------------

func _boot_report() -> void:
	var species_count := CreatureDatabase.count()
	var tasks_count := CreatureDatabase.tasks.size()
	var groups := CreatureDatabase.sorted_groups()
	print("[Boot] species=%d groups=%s tasks=%d" % [species_count, ", ".join(groups), tasks_count])
	print("[Boot] world: ocean_mesh=%s player=%s" % [ocean != null, player != null])
	if CreatureDatabase.load_failed:
		print("[Boot] WARNING: data validation reported %d issue(s); see user://data_validation_report.txt"
			% CreatureDatabase.validation_errors.size())
	print(BOOT_BANNER)


func _capture_path() -> String:
	var path := OS.get_environment("OW_CAPTURE")
	if path.is_empty():
		for argument: String in OS.get_cmdline_args():
			if argument.begins_with("--capture="):
				path = argument.substr("--capture=".length())
	return path


func _spawn_position() -> Vector3:
	var raw := OS.get_environment("OW_SPAWN")
	if raw.is_empty():
		return SPAWN_POSITION
	var parts := raw.split(",")
	if parts.size() != 3:
		return SPAWN_POSITION
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


# ---------------------------------------------------------------------------
# Global hotkeys
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _landfall != null:
		return
	marine_life.observing = player.observing
	player.lamp_subject_distance = perception.current_target.get("distance", INF)
	guide.track(player, marine_life)
	hud.guided = not guide.focused_id().is_empty()
	if not hud.seeking.is_empty():
		hud.search_target = guide.search_position(hud.seeking, marine_life)


func _guided_visit(local := false) -> String:
	var id := guide.visit_nearby(player,marine_life,terrain,perception.habitats) if local \
		else guide.visit(player, marine_life, terrain, perception.habitats)
	if not id.is_empty():
		_show_visit(id)
	elif local:
		hud.no_local_subjects()
	return id


func _visit_species(id: String, chosen := -1, explore := false) -> void:
	var before := weather.time_of_day
	if not guide.active(id) and codex.is_open():
		# The library button explicitly offers the time change before travel.
		match CreatureDatabase.get_species(id).get("activity", "diurnal"):
			"nocturnal": weather.set_time_of_day(0.0)
			"crepuscular": weather.set_time_of_day(0.25)
			_: weather.set_time_of_day(0.5)
	if guide.visit_species(id, player, marine_life, terrain, perception.habitats, not codex.is_open() and chosen < 0, chosen):
		if codex.is_open():
			codex.close()
		if explore:
			guide.release_for_search(player)
			perception._refresh()
			hud.start_search(id)
		else:
			_show_visit(id)
	else:
		if weather.time_of_day != before:
			weather.set_time_of_day(before)
		if codex.is_open():
			codex.show_visit_error()
		else:
			hud.show_visit_error()


func _show_visit(id: String) -> void:
	weather.on_guide_arrival()
	hud.cancel_scan()
	guide.track(player, marine_life)
	perception._refresh()
	hud.show_guide(id, guide.current_number(id), guide.site_count(id))


func _next_dive_site() -> void:
	var route := guide.DIVE_SITES
	var current := terrain.get_habitat_at(player.global_position)
	_visit_site(route[(route.find(current) + 1) % route.size()])


func _visit_site(next: String) -> void:
	if not terrain.is_built():
		return
	if codex.is_open():
		codex.close()
	guide.cancel()
	hud.seeking = ""
	hud.cancel_scan()
	var destination := guide.dive_position(next, terrain)
	var on_shore := preload("res://scripts/world/outer_reefs.gd").LANDFALL.has(next)
	var bottom := terrain.ground_height_at(destination.x, destination.z)
	destination.y = bottom + 0.95 if on_shore else minf(-2.4, bottom + 3.3)
	player.move_to_dive_site(destination)
	if on_shore:
		player.set_look(14.0, 0.0)
	perception._refresh()
	hud.show_dive_site(next)


func _unhandled_input(event: InputEvent) -> void:
	if _landfall != null:
		return
	# Open menus handle their own shortcuts, including switching codex pages.
	if InputBindings.ui_modal:
		return
	if event is InputEventMouseMotion:
		if event.relative.length() > 0.0:
			guide.cancel()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		hud.request_scan()
	elif event.is_action_pressed("guide_next"):
		if not hud.seeking.is_empty():
			if Input.is_key_pressed(KEY_CTRL):
				guide.cancel()
				hud.seeking = ""
			elif Input.is_action_pressed("sprint"):
				_visit_species(hud.seeking, guide.current_number(hud.seeking) - 1)
			else:
				guide.aim_from_here(hud.seeking, player, marine_life)
				perception._refresh()
				if perception.target_species_id() != hud.seeking:
					guide.cancel()
					hud.prompt_approach()
		elif Input.is_action_pressed("sprint"):
			var id := guide.focused_id()
			if id.is_empty():
				id = perception.target_species_id()
			if id.is_empty():
				id = hud.last_observation
			if id.is_empty():
				hud.prompt_scan()
			else:
				_visit_species(id)
		else:
			_guided_visit(not Input.is_key_pressed(KEY_CTRL))
	elif event.is_action_pressed("toggle_lens"):
		hud.close_help()
		player.observing = not player.observing
	elif event.is_action_pressed("review_species"):
		var id: String = hud.last_observation
		if not LearningSystem.is_discovered(id):
			var known := LearningSystem.discoveries_in_order()
			if known.is_empty():
				hud.prompt_scan()
				return
			id = known.front()
		codex.open_review(id)
	elif event.is_action_pressed("toggle_fullscreen"):
		SettingsManager.toggle_fullscreen()
	elif event.is_action_pressed("toggle_codex"):
		codex.open(CodexScreen.Page.LIBRARY)
	elif event.is_action_pressed("toggle_tasks"):
		codex.open(CodexScreen.Page.TASKS)
	elif event.is_action_pressed("toggle_quiz"):
		codex.open(CodexScreen.Page.QUIZ)
	elif event.is_action_pressed("toggle_perf_hud"):
		hud.toggle_perf()
	elif event.is_action_pressed("toggle_help"):
		hud.toggle_help()
	elif event.is_action_pressed("toggle_flashlight"):
		player.toggle_flashlight()
	elif event.is_action_pressed("visit_island"):
		if player.near_tower() or player.on_gallery:
			hud.seeking = ""
			guide.cancel()
			hud.cancel_scan()
			hud.close_help()
			player.toggle_gallery()
			perception._refresh()
		else:
			_visit_site("lighthouse_island")
	elif event.is_action_pressed("toggle_map"):
		hud.chart.toggle_range()
	elif event.is_action_pressed("next_dive_site"):
		_next_dive_site()
	elif event.is_action_pressed("cycle_weather"):
		weather.cycle_weather()
	elif event.is_action_pressed("toggle_settings"):
		settings_screen.open()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_ui_restyle() -> void:
	hud.restyle()
	codex.restyle()
	settings_screen.restyle()
