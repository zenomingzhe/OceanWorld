extends Node
## Deterministic rehearsal and recording of real gameplay in an isolated save.
## See tools/expedition.ps1. Never runs in a normal launch.
@onready var game := get_parent()
@onready var player: PlayerController = game.player
@onready var weather: WeatherTimeSystem = game.weather
@onready var codex: CodexScreen = game.codex
var directory := ""
var sequence := 0
var failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	if OS.get_environment("OW_ISOLATED") != "1":
		get_tree().quit(2)
		return
	var path := OS.get_environment("OW_EXPEDITION")
	var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not plan is Array or plan.is_empty():
		push_error("An expedition needs a JSON array of shots.")
		get_tree().quit(1)
		return
	directory = path.get_basename() + "/"
	DirAccess.make_dir_recursive_absolute(directory)
	while not game.marine_life.is_built():
		await get_tree().process_frame
	if game._landfall != null or game.has_node("Landfall"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(directory+"arrival.png")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var resolution := OS.get_environment("OW_RESOLUTION").split("x")
	if resolution.size() == 2:
		get_window().borderless = true
		get_window().size = Vector2i(int(resolution[0]),int(resolution[1]))
	player.frozen = true
	weather.auto_weather = false
	for i in 6:
		await RenderingServer.frame_post_draw
	var completed := 0
	for shot: Dictionary in plan:
		completed += 1
		await _shoot(shot)
		if failures > 0 and shot.has("known"):
			# Later assertions rely on this observation being saved.
			print("TRIP_STOP expected=",shot.known," actual=",LearningSystem.discovered.size())
			get_viewport().get_texture().get_image().save_png(directory+"interrupted.png")
			break
	print("EXPEDITION shots=",completed," frames=",sequence," failures=",failures)
	get_tree().quit(0 if failures == 0 else 1)


func _point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])


func _key(key: String, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = OS.find_keycode_from_string(key)
	event.physical_keycode = event.keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _click_at(location: Vector2) -> void:
	# Move the virtual pointer with the scroll position, just as on a real click.
	var motion := InputEventMouseMotion.new()
	motion.position = location
	motion.global_position = location
	get_viewport().push_input(motion,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = location
		click.global_position = location
		click.pressed = down
		# Keep both edges in the same event batch. A desktop mouse motion
		# between them can cancel the button press in a windowed run.
		get_viewport().push_input(click,true)
	await get_tree().process_frame


func _press_button(label: String) -> void:
	var buttons := codex.find_children("*","Button",true,false)
	buttons.append_array(game.settings_screen.find_children("*","Button",true,false))
	for button: Button in buttons:
		if button.disabled or not button.is_visible_in_tree():
			continue
		if button.name != label and not button.text.contains(label):
			continue
		var ancestor := button.get_parent()
		while ancestor != null:
			if ancestor is ScrollContainer:
				ancestor.ensure_control_visible(button)
			ancestor = ancestor.get_parent()
		await get_tree().process_frame
		# Wait for deferred container sorting before reading the new rect.
		await get_tree().process_frame
		var center := button.get_global_rect().get_center()
		var caption := button.text
		var activations: Array[bool] = []
		if label.begins_with("Go_task_"):
			button.pressed.connect(func() -> void: activations.append(true), CONNECT_ONE_SHOT)
		await _click_at(center)
		if label.begins_with("Go_task_") and codex.is_open():
			var hovered := get_viewport().gui_get_hovered_control()
			print("TRIP_MISS visit ",caption," at ",center," activated=",not activations.is_empty()," hovered=",hovered)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(directory+"visit-missed.png")
			failures += 1
		return
	print("TRIP_MISS button ",label)
	failures += 1


func _shoot(shot: Dictionary) -> void:
	if shot.get("close", false):
		if codex.is_open():
			codex.close()
		if game.settings_screen.visible:
			game.settings_screen.close()
		await get_tree().process_frame
	if shot.has("hud"):
		game.hud.visible = shot.hud
	if shot.has("freeze"):
		player.frozen = shot.freeze
	if shot.has("hour"):
		weather.capture_time_override = shot.hour / 24.
		weather.set_time_of_day(weather.capture_time_override)
	if shot.has("weather"):
		weather.set_weather(shot.weather, not shot.has("blend"), shot.get("blend", -1.))
	if shot.has("site"):
		game._visit_site(shot.site)
	if shot.has("from"):
		game.guide.cancel()
		game.hud.cancel_scan()
		player.move_to_dive_site(_point(shot.from))
		player.set_look(shot.get("pitch",0), shot.get("yaw",0))
	if shot.has("species"):
		var id: String = shot.species
		if not CreatureDatabase.has_species(id):
			print("TRIP_MISS unknown species ",id)
			failures += 1
			return
		if not game.guide.active(id):
			weather.capture_time_override = 0.25 if CreatureDatabase.get_species(id).activity == "crepuscular" else 0.
			weather.set_time_of_day(weather.capture_time_override)
		if not game.guide.visit_species(id,player,game.marine_life,game.terrain,
				game.perception.habitats,false,int(shot.get("point",0))):
			print("TRIP_MISS ",id)
			failures += 1
			return
		game._show_visit(id)
	if shot.has("look"):
		game.guide.cancel()
		player.set_look(shot.look[0],shot.look[1])
	if shot.has("search"):
		if codex.is_open() and codex._search_edit != null:
			codex._search_edit.text = shot.search
			codex._search_edit.text_changed.emit(shot.search)
		else:
			failures += 1
	if shot.has("button"):
		await _press_button(shot.button)
	if shot.has("click"):
		await _click_at(get_viewport().get_visible_rect().size * Vector2(shot.click[0],shot.click[1]))
	if shot.has("tap"):
		_key(shot.tap,true)
		await get_tree().process_frame
		_key(shot.tap,false)
	if shot.has("press"):
		_key(shot.press,true)
	var base: Vector3 = player.global_position
	var move := _point(shot.to) - base if shot.has("to") else Vector3.ZERO
	var frames := maxi(1, int(shot.get("frames",1)))
	var settle := int(shot.get("settle",20))
	var fov: float = shot.get("fov",player.base_fov)
	var subject: Dictionary = game.guide._focus
	var offset := Vector3.ZERO
	if shot.has("arc") and not subject.is_empty():
		offset = player.camera.global_position - game.guide._position(subject,game.marine_life)
	for i in range(-settle, frames):
		await get_tree().process_frame
		var t := maxf(0.,i/float(maxi(1,frames-1)))
		if shot.has("to"):
			player.global_position = base + move*t
		if shot.has("aim"):
			var aim := _point(shot.aim)
			if shot.has("end_aim"):
				aim = aim.lerp(_point(shot.end_aim),t)
			var d := player.camera.global_position.direction_to(aim)
			player.set_look(rad_to_deg(asin(d.y)),rad_to_deg(atan2(-d.x,-d.z)))
		if offset.length_squared() > 0.:
			var target: Vector3 = game.guide._position(subject,game.marine_life)
			var bearing := offset.rotated(Vector3.UP,deg_to_rad(shot.arc*(t-.5)))
			player.global_position = target + bearing - Vector3.UP*.62
			game.guide.track(player,game.marine_life)
		if shot.has("fov"):
			player.camera.fov = lerpf(fov,shot.get("end_fov",fov),t)
		await RenderingServer.frame_post_draw
		if i < 0:
			continue
		if shot.get("film",false):
			var frame := get_viewport().get_texture().get_image()
			if frame.save_jpg(directory + "%05d.jpg" % sequence,.963) != OK:
				failures += 1
			sequence += 1
		if i == frames-1 and shot.has("save"):
			if get_viewport().get_texture().get_image().save_png(directory + String(shot.save).get_file()+".png") != OK:
				failures += 1
	if shot.has("press"):
		_key(shot.press,false)
		# A following visit can start in this very frame. Commit the release
		# before track() checks whether the diver is moving away.
		Input.flush_buffered_events()
	var seen: String = game.perception.target_species_id()
	if shot.has("expect") and seen != shot.expect:
		failures += 1
	if shot.has("known") and shot.known != LearningSystem.discovered.size():
		failures += 1
	print("TRIP ",shot.get("save",shot.get("species","-")), " position=",player.global_position,
		" focus=",seen," distance=",snappedf(game.perception.current_target.get("distance",0.),.01)," known=",LearningSystem.discovered.size()," reviewed=",LearningSystem.reviewed_count(),
		" weather=",weather.weather_id," menu=",codex.is_open()," fov=",snappedf(player.camera.fov,.1))
