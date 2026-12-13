extends RefCounted
## Immutable mesh data shared by the world and codex. Materials stay per cluster
## or preview because animation parameters change independently.

## Attached animals sway slowly with the current.
const SESSILE_SKIN_MESHES: PackedStringArray = [
	"coral_brain", "coral_branching", "sea_anemone", "brachiopod",
]

static var _scenes: Dictionary = {}
static var _requested: Dictionary = {}


## Feed a small window of the atlas into Godot's worker pool. Loading all
## scenes at once spikes memory. Instance creation stays on the main thread.
static func prefetch(base_mesh: String) -> void:
	if _scenes.has(base_mesh) or _requested.has(base_mesh):
		return
	var path := "%s/%s.glb" % [CreatureDatabase.MESH_DIR, base_mesh]
	if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
		_requested[base_mesh] = path


static var _meshes: Dictionary = {}

# Each index selects a pigment pattern in creature_swim.gdshader.
const PATTERNS := [
	[], # Natural countershading
	["clownfish"],
	["blue_tang"],
	["emperor_angelfish"],
	["copperband_butterflyfish"],
	["banded_seakrait", "goby", "mudskipper"],
	["giant_moray", "grouper", "flounder", "harbor_seal"],
	["whale_shark"],
	["blue_spotted_stingray", "electric_ray"],
	["orca"],
	["blue_ringed_octopus"],
	["green_sea_turtle", "hawksbill_turtle"],
	["nautilus", "hermit_crab"],
	["mandarin_fish", "humphead_wrasse", "cuttlefish"],
	["blacktip_reef_shark", "whitetip_reef_shark"],
	["sardine", "atlantic_herring", "sailfish", "lanternfish", "red_seabream"],
	["sea_anemone"],
	["staghorn_coral", "long_spined_urchin", "crown_of_thorns",
		"purple_sea_urchin", "ochre_sea_star"],
	["spanish_dancer"],
	["mantis_shrimp", "spiny_lobster"],
	["leatherback_turtle"],
	["humpback_whale"],
	["california_sheephead"],
	["queen_angelfish"],
	["french_angelfish"],
	["queen_conch"],
	["giant_barrel_sponge", "yellow_tube_sponge"],
	["lined_seahorse"],
	["blue_dragon_nudibranch"],
	["magnificent_anemone"],
	["manta_ray"],
	["cleaner_shrimp"],
	["sand_dollar"],
	["blue_whale"],
	["bottlenose_dolphin"],
	["common_octopus", "warty_octopus"],
	["antarctic_krill"],
	["yellow_tang"],
	["seahorse", "leafy_seadragon"],
	["gulf_pipefish"],
	["yellow_boxfish", "pufferfish"],
	["brain_coral"],
	["lamp_shell"],
	["brittle_star", "sea_cucumber"],
	["lionfish"],
	["giant_squid", "squid"],
	["sea_pig"],
	["parrotfish"],
	["bluefin_tuna"],
	["garden_eel"],
	["christmas_worm"],
	["giant_clam"],
	["banggai_cardinalfish"],
	["moorish_idol"],
	["boxfish"],
	["weedy_seadragon"],
	["leopard_shark"],
	["blue_shark"],
	["giant_isopod"],
	["pacific_blackdragon"],
	["hippocampus_bargibanti"],
	["coconut_crab"],
]


## A mesh identifies one species. Its body plan controls shared rig and motion behaviour.
static func body_plan(entry: Dictionary) -> String:
	return String(entry.get("body_plan", entry["base_mesh"]))


static func preview_yaw(base_mesh: String) -> float:
	if base_mesh in ["garden_eel", "pacific_blackdragon"]:
		return 1.45
	return .34 if base_mesh in ["bubblegum_coral", "coral_branching", "christmas_worm"] else 1.89


static func preview_pitch(base_mesh: String) -> float:
	var entry := CreatureDatabase.get_species(base_mesh)
	if entry.has("atlas_profile"):
		match entry.atlas_profile:
			"flat", "star", "slug", "hare", "ray", "manta", "eagle", "scallop", "mussel", "oyster", "clam", "turtle", "hammer", "octopus", "cuttle", "snake", "krait":
				return 1.04
			"jelly", "anemone", "sponge", "spider", "lobster", "clawed", "crab", "swimcrab", "hermit", "spongecrab", "cuke", "brain", "boulder":
				return .68
			"rorqual", "right", "gray", "beluga", "moray", "dolphin", "porpoise", "seal", "shrimp":
				return .42
	if base_mesh == "japanese_sea_nettle":
		return .61
	if base_mesh in ["giant_isopod", "giant_clam"]:
		return .91
	if base_mesh == "christmas_worm":
		return .48
	if base_mesh in ["magnificent_anemone", "manta_ray", "flounder", "electric_ray", "hawksbill_turtle", "leatherback_turtle",
			"flying_fish", "spanish_dancer", "ochre_sea_star", "southern_stingray"]:
		return 1.02
	if base_mesh in ["giant_squid", "cuttlefish", "blue_ringed_octopus", "humpback_whale",
			"dugong", "sperm_whale", "california_sea_lion", "mantis_shrimp", "spiny_lobster",
			"antarctic_krill", "whale_shark", "giant_barrel_sponge", "yellow_tube_sponge", "queen_conch"]:
		return 0.49
	if base_mesh in ["ray", "sea_turtle", "starfish", "brittle_star",
			"crab", "sand_dollar", "hammerhead", "brachiopod", "sea_slug"]:
		return 0.96
	if base_mesh in ["whale", "dolphin", "orca", "pinniped", "octopus", "sea_snake", "fish_eel"]:
		return 0.46
	return 0.18


static func scene_for(base_mesh: String) -> PackedScene:
	if _scenes.has(base_mesh):
		var cached: Variant = _scenes[base_mesh]
		return cached as PackedScene
	var path := "%s/%s.glb" % [CreatureDatabase.MESH_DIR, base_mesh]
	var scene: PackedScene = null
	if _requested.erase(base_mesh):
		scene = ResourceLoader.load_threaded_get(path) as PackedScene
	elif ResourceLoader.exists(path):
		scene = ResourceLoader.load(path) as PackedScene
	_scenes[base_mesh] = scene
	return scene


static func mesh_for(base_mesh: String) -> Dictionary:
	if _meshes.has(base_mesh):
		return _meshes[base_mesh] as Dictionary
	var scene := scene_for(base_mesh)
	var result: Dictionary = {}
	if scene != null:
		var instance := scene.instantiate()
		var found := first_mesh(instance)
		instance.free()
		if found != null:
			# The exported meshes are skinned (they carry ARRAY_BONES/ARRAY_WEIGHTS).
			# MultiMesh does not support skeleton deformation, so bake the bind pose
			# into a plain static ArrayMesh; the swim shader then animates it.
			var static_mesh := _strip_to_static_mesh(found)
			if static_mesh != null:
				result = {"mesh": static_mesh, "aabb": static_mesh.get_aabb()}
	_meshes[base_mesh] = result
	return result


## Drop skinning only. Retain indexed vertices, split normals and both UV sets.
static func _strip_to_static_mesh(source: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if arrays.is_empty():
			return null
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
	return result if result.get_surface_count() > 0 else null


static func print_uv_report() -> void:
	var forms := {}
	for id: String in CreatureDatabase.species_ids:
		forms[CreatureDatabase.get_species(id)["base_mesh"]] = true
	var expected := CreatureDatabase.species_ids.size()
	var checked := 0
	for key: String in forms:
		var mesh := mesh_for(key).get("mesh") as ArrayMesh
		if mesh == null:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		var valid := true
		for channel in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_NORMAL]:
			if arrays[channel] == null or arrays[channel].size() != count:
				valid = false
				break
		if valid:
			var brightest := 0.0
			var darkest := 1.0
			for detail: Vector2 in arrays[Mesh.ARRAY_TEX_UV2]:
				brightest = maxf(brightest, detail.y)
				darkest = minf(darkest, detail.y)
			valid = brightest > .94 and darkest >= 0.0 and darkest < .99
		if valid:
			checked += 1
		else:
			push_error("Invalid creature vertex data or baked shading for %s" % key)
	print("SELFTEST_UV_DONE meshes=%d expected=%d result=%s"
		% [checked, expected, "PASS" if checked > 0 and checked == expected else "FAIL"])


static func first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			return mesh_instance.mesh
	for child in node.get_children():
		var found := first_mesh(child)
		if found != null:
			return found
	return null


# Separate propulsion from habitat placement. A comb jelly and a medusa
# drift in the same water column but only the latter contracts a bell.
enum Stroke { TAIL, WAVE, DISC, BELL, ARMS, FIXED, COMB, HOVER, WALK, FAN,
	FLUKE, FLIPPERS, MANTA, POLYP, SKIRT, TUBE_FEET, DRIFT, KRILL, CRUISE, BURROW, CROWN, MANTLE }


static func stroke_for(entry: Dictionary) -> int:
	var id := String(entry.id)
	match entry.get("atlas_profile", ""):
		"pipe", "flat": return Stroke.FAN
		"swift", "jack", "dolphinfish", "thresher": return Stroke.CRUISE
	match id:
		"garden_eel": return Stroke.BURROW
		"christmas_worm": return Stroke.CROWN
		"giant_clam": return Stroke.MANTLE
		"weedy_seadragon": return Stroke.HOVER
	match body_plan(entry):
		"fish_eel", "sea_snake": return Stroke.WAVE
		"ray": return Stroke.DISC
		"manta_ray": return Stroke.MANTA
		"jellyfish": return Stroke.BELL
		"ctenophore": return Stroke.COMB
		"fish_seahorse": return Stroke.HOVER
		"fish_puffer", "fish_box": return Stroke.FAN
		"fish_disc", "fish_elongate":
			if id in ["ocean_sunfish", "gulf_pipefish"]:
				return Stroke.FAN
		"crab", "hermit_crab", "shrimp_lobster":
			return Stroke.KRILL if id == "antarctic_krill" else Stroke.WALK
		"whale", "dolphin", "orca": return Stroke.FLUKE
		"sea_turtle": return Stroke.FLIPPERS
		"pinniped": return Stroke.FLIPPERS if id == "california_sea_lion" else Stroke.TAIL
		"octopus", "nautilus": return Stroke.ARMS
		"squid_cuttlefish": return Stroke.SKIRT
		"sea_anemone": return Stroke.POLYP
		"brachiopod": return Stroke.POLYP if id == "giant_tubeworm" else Stroke.FIXED
		"coral_brain", "coral_branching", "sea_urchin", "sand_dollar": return Stroke.FIXED
		"brittle_star", "starfish", "sea_cucumber": return Stroke.TUBE_FEET
		"sea_slug": return Stroke.DRIFT
	if id in ["bluefin_tuna", "swordfish", "sailfish", "whale_shark", "ocean_sunfish"]:
		return Stroke.CRUISE
	return Stroke.TAIL


# Indices correspond to atlas_color() in creature_swim.gdshader.
const ATLAS_PIGMENTS := [
	"plain", "v", "h", "dots", "eyelets", "mottled", "blotch", "net", "maze", "half",
	"belly", "mask", "eye", "peduncle", "shoulder", "cheek", "rim", "tips", "cross",
	"scratches", "diagonal", "chevron", "saddle", "trio", "picasso", "grad", "glow", "lure",
]


static func make_material(entry: Dictionary, mesh_info: Dictionary, motion_style: int,
		hue_span: float, max_speed: float) -> ShaderMaterial:
	var base_mesh := body_plan(entry)
	var sessile := SESSILE_SKIN_MESHES.has(base_mesh)
	var body_length: float = mesh_info["aabb"].size.z
	var material := ShaderMaterial.new()
	var jelly := base_mesh in ["jellyfish", "ctenophore"]
	material.shader = preload("res://shaders/gelatinous.gdshader") if jelly \
		else preload("res://shaders/creature_swim.gdshader")
	var stroke := stroke_for(entry)
	material.set_shader_parameter("motion_style", stroke)
	material.set_shader_parameter("body_length", maxf(body_length, 0.02))
	material.set_shader_parameter("hue_span", clampf(hue_span * 0.35, 0.0, 0.025))
	var colors: Dictionary = entry.get("colors", {})
	material.set_shader_parameter("base_color", Color(colors.get("primary", "#9a8f80")))
	material.set_shader_parameter("secondary_color", Color(colors.get("secondary", "#dcd6c8")))
	material.set_shader_parameter("accent_color", Color(colors.get("accent", "#f0e6d2")))
	var id := String(entry.get("id", ""))
	if jelly:
		material.set_shader_parameter("comb_rows", base_mesh == "ctenophore")
		material.set_shader_parameter("moon_bell", id == "moon_jelly")
		if id == "japanese_sea_nettle":
			material.set_shader_parameter("nettle_rays", 32.0)
		elif id.begins_with("chrysaora_"):
			material.set_shader_parameter("nettle_rays", 16.0)
		material.set_shader_parameter("dense_bell", id in ["big_red_jelly", "phantom_jelly", "bloodybelly"])
	else:
		# The specialist GLBs already have the final body proportions and fin profiles.
		var modeled := entry.has("body_plan") or id in ["hammerhead_shark", "lionfish"]
		var variant: Dictionary = {} if modeled else entry.get("variant", {})
		material.set_shader_parameter("fan_pectorals", id == "lionfish")
		material.set_shader_parameter("modeled_mouth", id == "hammerhead_shark")
		var fish: bool = base_mesh.begins_with("fish_") or entry.get("group") in ["osteichthyes", "chondrichthyes"]
		var swimmer: bool = fish or base_mesh in ["whale", "orca", "dolphin", "pinniped", "sea_snake"]
		material.set_shader_parameter("swimmer", swimmer)
		material.set_shader_parameter("fin_rays", entry.group == "osteichthyes")
		material.set_shader_parameter("nudibranch", entry.get("atlas_profile") == "slug")
		material.set_shader_parameter("scales", entry.group == "osteichthyes" and id != "melanocetus_johnsonii" and not base_mesh in ["fish_eel", "fish_seahorse", "fish_puffer", "fish_box"])
		material.set_shader_parameter("photophores", id == "lanternfish" or entry.get("atlas_pattern") == "glow")
		material.set_shader_parameter("body_ratio", float(variant.get("body_ratio", 1.0)) if swimmer else 1.0)
		material.set_shader_parameter("fin_scale", float(variant.get("fin_scale", 1.0)))
		material.set_shader_parameter("rounded_tail", fish and variant.get("tail_type") == "rounded")
		material.set_shader_parameter("light_tip", id == "whitetip_reef_shark")
		material.set_shader_parameter("gill_count", 5 if base_mesh in ["shark", "hammerhead"] else int(fish and not base_mesh in ["ray", "manta_ray", "fish_seahorse"]))
		if entry.has("atlas_pattern"):
			var kind := String(entry.atlas_pattern)
			if kind[0] in ["v", "h"] and kind.substr(1).is_valid_int():
				material.set_shader_parameter("stripe_count", float(kind.substr(1)))
				kind = kind[0]
			material.set_shader_parameter("pattern", 100 + ATLAS_PIGMENTS.find(kind))
		for pattern in range(1, PATTERNS.size()):
			if id in PATTERNS[pattern]:
				material.set_shader_parameter("pattern", pattern)
				break
	var amplitude := clampf(0.062 + max_speed * 0.010, 0.062, 0.18)
	var frequency := clampf(0.72 + max_speed * 0.35, 0.45, 1.85)
	if motion_style == 5 and sessile:
		frequency = 0.30
	match stroke:
		Stroke.FIXED: amplitude = 0.0
		Stroke.BELL: frequency = 0.29 if id in ["phantom_jelly", "big_red_jelly"] else 0.53
		Stroke.COMB: frequency = 0.20
		Stroke.HOVER: frequency = 4.5
		Stroke.FAN: frequency = 1.9
		Stroke.DISC: frequency = 0.52
		Stroke.POLYP, Stroke.DRIFT: frequency = 0.24
		Stroke.FLUKE, Stroke.MANTA, Stroke.FLIPPERS: frequency = 0.42
		Stroke.WALK: frequency = 1.18
		Stroke.KRILL: frequency = 2.1
		Stroke.TUBE_FEET: frequency = 0.14
		Stroke.ARMS, Stroke.SKIRT: frequency = 0.48
		Stroke.CRUISE: frequency = 0.79
		Stroke.BURROW, Stroke.CROWN, Stroke.MANTLE: frequency = .21
	material.set_shader_parameter("swim_amplitude", amplitude)
	material.set_shader_parameter("swim_frequency", frequency)
	return material


## Standalone previews and skinned animals use the same pigments as schools.
## The armature or the preview turntable owns the movement.
static func standalone_material(entry: Dictionary, mesh: Mesh, animate := false) -> ShaderMaterial:
	var material := make_material(entry, {"aabb": mesh.get_aabb()}, 5, 0.0, 0.0)
	material.set_shader_parameter("standalone", true)
	material.set_shader_parameter("lod_motion", 0.74 if animate else 0.0)
	material.set_shader_parameter("school_swim_radius", 0.0)
	return material
