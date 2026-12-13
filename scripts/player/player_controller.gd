class_name PlayerController
extends CharacterBody3D
## First-person free-swimming controller (M1).
##
## Amphibious by design: fully 3D movement under water, a spring-like buoyancy
## keeps the head at the surface when idle, and gravity takes over above the
## water line. Emits water-crossing signals that drive the underwater
## post-process, audio filter and splash particles.

signal water_state_changed(underwater: bool)
signal depth_changed(depth_m: float)

const SURFACE_REST_OFFSET := 0.34
## Ease outward motion over the last 60 m of the chart.
const WORLD_SOFT_LIMIT := 940.0
const WORLD_HARD_LIMIT := 1000.0
## Safety floor built by TerrainBuilder (infinite WorldBoundary plane). The
## capsule must never end up below it, even if a collision is missed.
const WORLD_FLOOR_Y := -70.0
## How far the capsule may end up below the analytic seabed before the pin
## recovery lifts it back onto the terrain. Deliberately deeper than any normal
## collision depenetration so swimming along a slope can never trigger it.
const TERRAIN_EMBED_MARGIN := 0.75

@export_group("Movement")
@export var swim_speed := 4.6
@export var sprint_multiplier := 2.15
@export var vertical_speed := 3.6
@export var swim_acceleration := 7.0
## Buoyancy spring stiffness. Tuned together with the wave-follow damping below so
## the idle surface float tracks ~2.5 m swells instead of being left behind by them.
@export var buoyancy_strength := 12.0
@export var gravity := 9.81
@export_group("Buoyancy")
## Depth band below the surface where the idle buoyancy spring is active. The
## spring tapers to zero at this depth, so below it a diver is *neutrally
## buoyant*: release the controls and you stay exactly where you stopped. (The
## old gate was `offset > -3.0`, but `offset` is positive *below* the surface,
## so the spring ran at every depth and accelerated the diver back to the top —
## the "must hold C to stay down" bug.)
@export var surface_pull_depth := 2.0
## Small downward speed used while resting on the seabed. It keeps the capsule in
## contact with the ground (`move_and_slide` cancels it) instead of hovering a
## few centimetres above it or bouncing off the surface spring.
@export var seabed_settle_speed := 0.45
@export_group("Look")
@export var mouse_sensitivity := 0.0022
@export var pitch_limit_deg := 88.0
@export var look_smoothing := 22.0
@export_group("Feel")
@export var bob_amplitude := 0.035
@export var bob_frequency := 1.9
@export var sprint_fov_boost := 9.0
@export var base_fov := 78.0
## Freezes movement but keeps water-state detection alive (used by docs capture).
@export var frozen := false

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Camera3D/Flashlight

var is_underwater := false
## Physics submersion (body centre below the surface) — deliberately separate from
## `is_underwater`, which describes the *camera* and drives post-process + audio.
var is_submerged := false
var depth_m := 0.0
var is_sprinting := false
var is_moving := false

var _pitch := 0.0
var _target_pitch := 0.0
var _bob_time := 0.0
var _head_base_position := Vector3.ZERO
var _splash: CPUParticles3D
var _rain: CPUParticles3D = null
var _rainfall := 0.0
var _rain_material: ShaderMaterial
var _ocean: Node = null
var _last_water_height := 0.0
## Vertical speed of the water surface under the player, used to feed-forward the
## wave motion into buoyancy (otherwise a big swell leaves the camera underwater).
var _surface_speed := 0.0
var _water_height_initialised := false
var _last_emitted_depth := -1000.0
## Seabed querying (bound by main.gd) and capsule half height, used by the
## "rest on the seabed" and "never pinned under terrain" checks.
var terrain: TerrainBuilder
var _capsule_half_height := 0.85
var observing := false
var observation_fov := 24.0
var lamp_subject_distance := INF
const Banks := preload("res://scripts/world/outer_reefs.gd")
const TOWER_CENTER := Banks.ISLAND_CENTER + Banks.Island.TOWER
var on_gallery := false
var _gallery_angle := 0.
var is_resting_on_seabed := false


func _ready() -> void:
	floor_snap_length = 0.35
	_head_base_position = head.position
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node != null and shape_node.shape is CapsuleShape3D:
		_capsule_half_height = (shape_node.shape as CapsuleShape3D).height * 0.5
	if DisplayServer.get_name() != "headless":
		_build_splash()
		_build_rain()
	InputBindings.capture_pointer()
	base_fov = camera.fov


func bind_ocean(ocean: Node) -> void:
	_ocean = ocean


func near_tower() -> bool:
	return global_position.y > 8. and global_position.y < 14. \
		and Vector2(global_position.x-TOWER_CENTER.x,global_position.z-TOWER_CENTER.z).length() < 7.


func toggle_gallery() -> void:
	if on_gallery:
		move_to_dive_site(TOWER_CENTER + Vector3(0.,11.46,4.65))
		set_look(-5.,180.)
	else:
		move_to_dive_site(TOWER_CENTER + Vector3(0.,28.44,2.24))
		on_gallery = true
		_gallery_angle = 0.
		set_look(-14.,180.)


func move_to_dive_site(destination: Vector3) -> void:
	on_gallery = false
	observing = false
	global_position = destination
	velocity = Vector3.ZERO
	rotation.y = 0.0
	_pitch = deg_to_rad(-15.0)
	_target_pitch = _pitch
	head.rotation.x = _pitch
	_water_height_initialised = false
	is_resting_on_seabed = false
	reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	# A modal screen owns the mouse: do not steer the camera from search-box typing.
	if InputBindings.ui_modal:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sensitivity := mouse_sensitivity * (observation_fov / base_fov if observing else 1.0)
		rotate_y(-motion.relative.x * sensitivity)
		_target_pitch = clampf(_target_pitch - motion.relative.y * sensitivity,
			deg_to_rad(-pitch_limit_deg), deg_to_rad(pitch_limit_deg))
	if event.is_action_pressed("toggle_settings"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		InputBindings.capture_pointer()


func _physics_process(delta: float) -> void:
	_update_water_state()
	if flashlight.visible:
		_update_flashlight_energy(delta)
	_apply_look(delta)
	# `frozen` is the docs-capture freeze; `ui_modal` is the codex/settings gate.
	# Both keep water-state detection alive but stop the character from moving.
	if frozen or InputBindings.ui_modal:
		velocity = Vector3.ZERO
		_update_feel(delta)
		return
	if on_gallery:
		# Stay between the lantern room and the parapet. Use arc length
		# to move at a walking pace and keep the same view relative to the rail.
		var angle := Input.get_axis("move_right","move_left") * delta * .68
		_gallery_angle += angle
		global_position = TOWER_CENTER + Vector3(0.,28.44,2.24).rotated(Vector3.UP,_gallery_angle)
		rotate_y(angle)
		return
	_apply_movement(delta)
	move_and_slide()
	_recover_from_terrain()
	_update_feel(delta)


# ---------------------------------------------------------------------------
# Water state
# ---------------------------------------------------------------------------

func _update_water_state() -> void:
	var previous_height := _last_water_height
	_last_water_height = _water_height_at(global_position)
	if _water_height_initialised:
		_surface_speed = clampf((_last_water_height - previous_height) / maxf(0.001, get_physics_process_delta_time()),
			-4.0, 4.0)
	else:
		_water_height_initialised = true
		_surface_speed = 0.0
	is_submerged = global_position.y < _last_water_height
	var camera_under := camera.global_position.y < _last_water_height
	if camera_under != is_underwater:
		is_underwater = camera_under
		water_state_changed.emit(is_underwater)
		var speed := absf(velocity.y)
		if speed > 1.2:
			_spawn_splash(speed)
			if AudioManager != null:
				AudioManager.play_ui("splash_in" if is_underwater else "splash_out")
		if AudioManager != null:
			AudioManager.set_underwater(is_underwater)
	depth_m = maxf(0.0, _last_water_height - camera.global_position.y)
	# 60 Hz physics used to push a shader uniform on every frame even when the depth
	# had not visibly changed (P-10).
	if absf(depth_m - _last_emitted_depth) > 0.05:
		_last_emitted_depth = depth_m
		depth_changed.emit(depth_m)
	_refresh_rain()


func _water_height_at(world_position: Vector3) -> float:
	if _ocean != null and _ocean.has_method("water_height_at"):
		return float(_ocean.water_height_at(world_position))
	return WaveModel.height_at(world_position.x, world_position.z, Time.get_ticks_msec() * 0.001)


# ---------------------------------------------------------------------------
# Look / movement
# ---------------------------------------------------------------------------

func _apply_look(delta: float) -> void:
	_pitch = lerpf(_pitch, _target_pitch, 1.0 - exp(-look_smoothing * delta))
	head.rotation.x = _pitch


func _apply_movement(delta: float) -> void:
	var input_vector := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	var vertical_input := Input.get_action_strength("ascend") - Input.get_action_strength("descend")
	is_sprinting = Input.is_action_pressed("sprint") and input_vector.length() > 0.1
	is_moving = input_vector.length() > 0.1 or absf(vertical_input) > 0.1

	var speed := swim_speed * (sprint_multiplier if is_sprinting else 1.0)
	var cam_basis := camera.global_transform.basis
	var wish := (cam_basis.x * input_vector.x + cam_basis.z * input_vector.y)
	wish.y = 0.0
	if wish.length() > 0.001:
		wish = wish.normalized() * speed
	wish += Vector3.UP * vertical_input * vertical_speed

	# Physics uses the *body* submersion, not the camera height. Using the camera
	# made the player oscillate forever at the water line: body above water ->
	# gravity falls -> camera submerges -> buoyancy pushes back up -> repeat.
	if is_submerged:
		var blend := 1.0 - exp(-swim_acceleration * delta)
		velocity = velocity.lerp(wish, blend)
		# Idle vertical forces only; ascend/descend must stay authoritative or the
		# player can never dive or surface (the old "stuck half in / half out" bug).
		if absf(vertical_input) < 0.01:
			_apply_idle_vertical(delta)
	else:
		velocity.y -= gravity * delta
		var horizontal := Vector3(wish.x, 0.0, wish.z)
		var air_blend := 1.0 - exp(-(14.0 if is_on_floor() else 2.2) * delta)
		velocity.x = lerpf(velocity.x, horizontal.x, air_blend)
		velocity.z = lerpf(velocity.z, horizontal.z, air_blend)
		velocity.y = maxf(velocity.y, -25.0)
	_apply_world_bounds()


## Vertical behaviour while the diver is submerged and not pressing ascend/descend.
##
## Three regimes:
##   1. surface band (|offset| < surface_pull_depth): spring toward the rest line,
##      damped against the *water's* vertical velocity so the diver rides swells
##      instead of being left behind by them;
##   2. neutral depth: no buoyancy force at all — the diver stays where released
##      (only the residual swim glide is killed);
##   3. resting on the seabed: sit on the bottom instead of being pushed up.
func _apply_idle_vertical(delta: float) -> void:
	var resting_y := _last_water_height - SURFACE_REST_OFFSET
	# offset > 0 means the body centre is *below* the resting line.
	var offset := resting_y - global_position.y
	is_resting_on_seabed = _probe_seabed_rest(offset)
	if is_resting_on_seabed:
		# A small downward bias keeps the capsule glued to the ground; move_and_slide
		# cancels it, so there is no sinking, and it can never bounce off the spring.
		velocity.y = minf(velocity.y, -seabed_settle_speed)
		return
	if absf(offset) < surface_pull_depth:
		# Taper the spring out toward the band edge: the force fades to exactly
		# zero at `surface_pull_depth`, so the neutral regime begins without the
		# multi-metre "pop" the old hard gate produced.
		var taper := 1.0 - absf(offset) / surface_pull_depth
		var spring := offset * buoyancy_strength * taper
		var damping := (_surface_speed - velocity.y) * 6.0
		velocity.y += (spring + damping) * delta
	else:
		# Neutral buoyancy: kill the leftover dive glide so the diver stops in
		# well under a metre and then holds that depth indefinitely.
		velocity.y *= exp(-4.0 * delta)


## True when the capsule is close enough to the seabed to settle on it. Uses the
## physics floor contact first, then the analytic terrain height (TerrainBuilder)
## for the case where the diver comes to rest with (almost) no vertical velocity.
func _probe_seabed_rest(offset: float) -> bool:
	if not is_submerged:
		return false
	if is_on_floor():
		return true
	# Only bother with the analytic query when the surface spring would otherwise
	# launch the diver off a shallow reef; deep water is neutral anyway.
	if global_position.y > -1.0:
		return false
	var ground := _sample_ground_height()
	if is_inf(ground):
		return false
	var bottom := global_position.y - _capsule_half_height
	if bottom > ground + 0.45:
		return false
	# Rising away from the bottom is not "resting" — let the diver leave.
	return velocity.y <= 0.5 or offset > surface_pull_depth


func _sample_ground_height() -> float:
	if terrain == null:
		return INF
	return terrain.ground_height_at(global_position.x, global_position.z)


## Last-resort safety pass: the diver must never stay buried in the terrain or
## pinned under it. Runs after `move_and_slide()`.
func _recover_from_terrain() -> void:
	# 1) The infinite safety floor at y = WORLD_FLOOR_Y: even a missed collision
	#    can never leave the capsule below the world.
	var lowest := WORLD_FLOOR_Y + _capsule_half_height + 0.02
	if global_position.y < lowest:
		global_position.y = lowest
		velocity.y = maxf(velocity.y, 0.0)
	# 2) Embedded well below the analytic seabed (trimesh overlap / cave wedge):
	#    lift the capsule back onto the surface. The 0.75 m threshold is far deeper
	#    than normal depenetration, so sliding along a slope never teleports.
	if global_position.y > -1.0:
		return
	var ground := _sample_ground_height()
	if is_inf(ground):
		return
	if global_position.y - _capsule_half_height < ground - TERRAIN_EMBED_MARGIN:
		global_position.y = ground + _capsule_half_height + 0.1
		velocity.y = maxf(velocity.y, 2.0)


## Gently push the swimmer back toward the playable area instead of letting them
## wander into an empty ocean forever (R-06).
func _apply_world_bounds() -> void:
	var flat := Vector2(global_position.x, global_position.z)
	var distance := flat.length()
	if distance <= WORLD_SOFT_LIMIT or distance < 0.001:
		return
	# Cap only outward travel so the player can still swim along the perimeter.
	var outward := Vector3(flat.x, 0, flat.y) / distance
	var fraction := clampf((WORLD_HARD_LIMIT - distance) / (WORLD_HARD_LIMIT - WORLD_SOFT_LIMIT), 0, 1)
	var cap := swim_speed * sprint_multiplier * fraction
	velocity -= outward * maxf(0.0, velocity.dot(outward) - cap)
	if distance > WORLD_HARD_LIMIT:
		global_position -= outward * (distance - WORLD_HARD_LIMIT)


func _update_feel(delta: float) -> void:
	# Head bob while swimming, plus a roll when strafing.
	var moving_now := is_moving and is_underwater
	_bob_time += delta * bob_frequency * (1.6 if is_sprinting else 1.0)
	var bob := sin(_bob_time * TAU) * bob_amplitude if moving_now else 0.0
	var strafe := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var roll_deg := -strafe * 1.6
	head.position = _head_base_position + Vector3(0.0, bob, 0.0)
	head.rotation.z = lerp_angle(head.rotation.z, deg_to_rad(roll_deg), 1.0 - exp(-6.0 * delta))

	var target_fov := base_fov + (sprint_fov_boost if is_sprinting else 0.0)
	if observing:
		target_fov = observation_fov
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-6.0 * delta))

	if AudioManager != null:
		AudioManager.update_depth(depth_m)


# ---------------------------------------------------------------------------
# Splash FX
# ---------------------------------------------------------------------------

func _build_splash() -> void:
	_splash = CPUParticles3D.new()
	_splash.name = "SplashFX"
	_splash.emitting = false
	_splash.amount = 48
	_splash.lifetime = 1.1
	_splash.one_shot = true
	_splash.explosiveness = 0.9
	_splash.local_coords = false

	_splash.direction = Vector3(0, 1, 0)
	_splash.spread = 42.0
	_splash.initial_velocity_min = 1.8
	_splash.initial_velocity_max = 4.6
	_splash.gravity = Vector3(0, -9.0, 0)
	_splash.scale_amount_min = 0.05
	_splash.scale_amount_max = 0.18
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_splash.emission_sphere_radius = 0.4

	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.06
	particle_mesh.height = 0.12
	particle_mesh.radial_segments = 6
	particle_mesh.rings = 3
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.albedo_color = Color("#e6f6ff")
	particle_mesh.material = particle_material
	_splash.mesh = particle_mesh
	add_child(_splash)


func _spawn_splash(speed: float) -> void:
	if _splash == null:
		return
	_splash.global_position = Vector3(global_position.x,
		_last_water_height + 0.1, global_position.z)
	_splash.initial_velocity_min = clampf(speed * 0.35, 1.0, 3.0)
	_splash.initial_velocity_max = clampf(speed * 0.9, 2.0, 7.0)
	_splash.amount = 24 if speed < 4.0 else 64
	_splash.restart()
	_splash.emitting = true


## Snap the view direction (used by the docs capture harness).
func set_look(pitch_deg: float, yaw_deg: float) -> void:
	rotation.y = deg_to_rad(yaw_deg)
	_target_pitch = deg_to_rad(pitch_deg)
	_pitch = _target_pitch
	head.rotation.x = _pitch


## Gradually compensate for deep-water absorption without washing out the reef.
func _update_flashlight_energy(delta := 0.0) -> void:
	var deep := smoothstep(12., 55., depth_m)
	var beam := lerpf(6., 30., deep)
	# Ease the beam down for a macro subject. The aim point can briefly
	# disappear behind a fin, so restore the wide beam more slowly.
	var distance := minf(lamp_subject_distance, 8. if observing else 32.)
	var energy := lerpf(1.1 + deep * 3.1, beam, smoothstep(2., 12., distance))
	var rate := 10. if energy < flashlight.light_energy else 3.
	var target := lerpf(flashlight.light_energy, energy, 1.-exp(-delta*rate)) if delta > 0. else energy
	if absf(target - flashlight.light_energy) > .002:
		flashlight.light_energy = target


func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible
	if flashlight.visible:
		_update_flashlight_energy()
	if AudioManager != null:
		AudioManager.play_ui("ui_click")


# ---------------------------------------------------------------------------
# Weather visuals (storm rain)
# ---------------------------------------------------------------------------

func set_weather_visual(rain: float, drift: Vector2, daylight_factor: float) -> void:
	_rainfall = rain
	if _rain == null:
		return
	_rain.direction = Vector3(drift.x * 0.45, -1.0, drift.y * 0.45).normalized()
	_rain_material.set_shader_parameter("fall_direction", _rain.direction)
	_rain_material.set_shader_parameter("intensity", rain)
	_rain_material.set_shader_parameter("daylight", daylight_factor)
	_refresh_rain()


func _refresh_rain() -> void:
	if _rain == null:
		return
	# `visible` is toggled as well as `emitting`: hiding the node kills the drop
	# quads that are still alive in the buffer, without touching shaders/pipelines.
	var emitting := _rainfall > 0.001 and not is_underwater
	_rain.visible = emitting
	# A running emitter must stay running; re-setting `emitting = true` every frame
	# is a no-op, while `true -> false` restarts cleanly on the next storm.
	_rain.emitting = emitting
	if not emitting:
		return
	# Keep the emission volume upright and above the sea surface regardless of where
	# the head is looking (local_coords = false, so this is a world-space spawn box).
	var camera_position := camera.global_position
	var base_y := maxf(_last_water_height, camera_position.y) + 6.0
	_rain.global_position = Vector3(camera_position.x, base_y, camera_position.z) \
		- Vector3(_rain.direction.x, 0.0, _rain.direction.z) * 6.0
	_rain.global_rotation = Vector3.ZERO


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "RainFX"
	_rain.emitting = false
	_rain.visible = false
	_rain.amount = 3400
	_rain.lifetime = 0.73
	_rain.preprocess = 0.5
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(11.0, 1.0, 11.0)
	_rain.direction = Vector3(0.12, -1.0, 0.06)
	_rain.spread = 3.0
	_rain.initial_velocity_min = 20.0
	_rain.initial_velocity_max = 28.0
	_rain.gravity = Vector3(0.0, -9.8, 0.0)
	var drop := QuadMesh.new()
	_rain_material = ShaderMaterial.new()
	_rain_material.shader = preload("res://shaders/rain_streak.gdshader")
	_rain_material.render_priority = 5
	drop.material = _rain_material
	_rain.mesh = drop
	camera.add_child(_rain)
