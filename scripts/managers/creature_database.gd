extends Node
## Loads and validates every piece of game knowledge data.
##
## `data/species/*.json` is the single source of truth for the codex, the scan HUD,
## the behaviour controllers and the quiz generator. This manager turns those files
## into typed dictionaries once at boot, validates the schema and refuses to expose
## malformed entries to the codex (see `docs/SPECIES_MANIFEST.md`).

signal database_loaded

const SPECIES_DIR := "res://data/species"
const HABITATS_PATH := "res://data/habitats.json"
const TASKS_PATH := "res://data/tasks.json"
const QUIZ_PATH := "res://data/quiz_templates.json"
const MESH_DIR := "res://assets/creatures"

const REQUIRED_KEYS: PackedStringArray = [
	"id", "name_zh", "name_en", "name_latin", "group", "taxonomy", "base_mesh",
	"variant", "colors", "habitat", "depth_range_m", "activity", "diet", "social",
	"predators", "prey", "iucn", "size_cm", "features", "fun_facts", "behavior", "sources",
]
const REQUIRED_TAXONOMY: PackedStringArray = [
	"kingdom", "phylum", "class", "order", "family", "genus", "species",
]
const REQUIRED_BEHAVIOR: PackedStringArray = [
	"school_radius", "max_speed", "alert_distance", "flee_speed_mult",
]

const VALID_GROUPS: PackedStringArray = [
	"osteichthyes", "chondrichthyes", "mammalia", "cephalopoda", "cnidaria",
	"crustacea", "echinodermata", "reptilia", "other_invertebrata", "coastal_flora",
]
const GROUP_LABELS := {
	"coastal_flora": {"zh":"海岸植物","en":"Coastal flora","icon":"🌱"},
	"osteichthyes": {"zh": "硬骨鱼", "en": "Bony fishes", "icon": "🐟"},
	"chondrichthyes": {"zh": "软骨鱼", "en": "Sharks & rays", "icon": "🦈"},
	"mammalia": {"zh": "海洋哺乳", "en": "Marine mammals", "icon": "🐋"},
	"cephalopoda": {"zh": "头足类", "en": "Cephalopods", "icon": "🐙"},
	"cnidaria": {"zh": "刺胞动物", "en": "Cnidarians", "icon": "🪼"},
	"crustacea": {"zh": "甲壳类", "en": "Crustaceans", "icon": "🦀"},
	"echinodermata": {"zh": "棘皮动物", "en": "Echinoderms", "icon": "⭐"},
	"reptilia": {"zh": "爬行类", "en": "Marine reptiles", "icon": "🐢"},
	"other_invertebrata": {"zh": "其他无脊椎", "en": "Other invertebrates", "icon": "🦑"},
}

const VALID_IUCN: PackedStringArray = ["LC", "NT", "VU", "EN", "CR", "EW", "EX", "DD", "NE", "NA"]
const IUCN_LABELS := {
	"EX": {"zh": "灭绝", "en": "Extinct", "color": "#1d1d1d"},
	"EW": {"zh": "野外灭绝", "en": "Extinct in the Wild", "color": "#3d2a3d"},
	"CR": {"zh": "极危", "en": "Critically Endangered", "color": "#d93025"},
	"EN": {"zh": "濒危", "en": "Endangered", "color": "#e8710a"},
	"VU": {"zh": "易危", "en": "Vulnerable", "color": "#f2b705"},
	"NT": {"zh": "近危", "en": "Near Threatened", "color": "#a8b400"},
	"LC": {"zh": "无危", "en": "Least Concern", "color": "#2e9e5b"},
	"DD": {"zh": "数据缺乏", "en": "Data Deficient", "color": "#7a8fa6"},
	"NA": {"zh": "本条未核实保护等级", "en": "Status not verified", "color": "#8398a7"},
	"NE": {"zh": "未评估", "en": "Not Evaluated", "color": "#5b6470"},
}
const VALID_ACTIVITY: PackedStringArray = ["diurnal", "nocturnal", "crepuscular", "cathemeral"]
const ACTIVITY_LABELS := {
	"diurnal": {"zh": "昼行性", "en": "Diurnal"},
	"nocturnal": {"zh": "夜行性", "en": "Nocturnal"},
	"crepuscular": {"zh": "晨昏性", "en": "Crepuscular"},
	"cathemeral": {"zh": "无明显昼夜节律", "en": "Cathemeral"},
}
const VALID_DIET: PackedStringArray = [
	"herbivore", "carnivore", "omnivore", "planktivore", "detritivore", "filter_feeder", "symbiotic", "unknown",
]
const DIET_LABELS := {
	"photosynthesis": {"zh":"光合作用", "en":"Photosynthesis"},
	"symbiotic": {"zh": "共生供养", "en": "Symbiotic nutrition"},
	"unknown": {"zh": "尚不明确", "en": "Not established"},
	"herbivore": {"zh": "植食性", "en": "Herbivore"},
	"carnivore": {"zh": "肉食性", "en": "Carnivore"},
	"omnivore": {"zh": "杂食性", "en": "Omnivore"},
	"planktivore": {"zh": "浮游生物食性", "en": "Planktivore"},
	"detritivore": {"zh": "碎屑食性", "en": "Detritivore"},
	"filter_feeder": {"zh": "滤食性", "en": "Filter feeder"},
}
const VALID_SOCIAL: PackedStringArray = [
	"solitary", "pair_or_small_group", "school", "large_herd", "colony",
]
const SOCIAL_LABELS := {
	"stand": {"zh":"成片生长", "en":"Stands"},
	"solitary": {"zh": "独居", "en": "Solitary"},
	"pair_or_small_group": {"zh": "成对或小群", "en": "Pair / small group"},
	"school": {"zh": "集群", "en": "Schooling"},
	"large_herd": {"zh": "大群", "en": "Large herd"},
	"colony": {"zh": "群体（固着）", "en": "Colony (sessile)"},
}

## id -> validated species dictionary
var species: Dictionary = {}
var species_ids: PackedStringArray = []
## group id -> Array[String] of species ids (Arrays are references, so appends stick)
var by_group: Dictionary = {}
var habitats: Dictionary = {}
var tasks: Array = []
var quiz_templates: Dictionary = {}
var validation_errors: PackedStringArray = []
var load_failed := false
var loaded_at_ms := 0


func _ready() -> void:
	reload()


func reload() -> void:
	var started := Time.get_ticks_msec()
	# Build fresh containers. A partial edit must not invalidate the live catalogue.
	var previous := {
		"species": species, "species_ids": species_ids, "by_group": by_group,
		"habitats": habitats, "tasks": tasks, "quiz_templates": quiz_templates,
	}
	species = {}
	species_ids = []
	by_group = {}
	habitats = {}
	tasks = []
	quiz_templates = {}
	validation_errors = []
	load_failed = false

	_load_habitats()
	_load_species()
	_load_flora()
	_load_tasks()
	_load_quiz_templates()
	_rebuild_indices()

	if not validation_errors.is_empty():
		load_failed = true
		push_warning("[CreatureDatabase] %d validation error(s):\n  - %s"
			% [validation_errors.size(), "\n  - ".join(validation_errors)])
		_write_validation_report()
		if loaded_at_ms > 0:
			species = previous.species
			species_ids = previous.species_ids
			by_group = previous.by_group
			habitats = previous.habitats
			tasks = previous.tasks
			quiz_templates = previous.quiz_templates
		if loaded_at_ms > 0:
			return
	else:
		print("[CreatureDatabase] Loaded %d species across %d groups in %d ms."
			% [species_ids.size(), by_group.size(), Time.get_ticks_msec() - started])
	loaded_at_ms = Time.get_ticks_msec()
	database_loaded.emit()


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		validation_errors.append("Missing data file: %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		validation_errors.append("Empty data file: %s" % path)
		return null
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		validation_errors.append("Invalid JSON in %s (line %d): %s"
			% [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Lists can be bare arrays or named arrays. Validate IDs before building indices.
func _entries(path: String, key: String, required: Array[String]) -> Array[Dictionary]:
	var raw: Variant = _read_json(path)
	if raw is Dictionary:
		raw = raw.get(key)
	var entries: Array[Dictionary] = []
	if not raw is Array or raw.is_empty():
		validation_errors.append("%s: expected a non-empty array" % path)
		return entries
	var seen := {}
	for index in range(raw.size()):
		var item: Variant = raw[index]
		var location := "%s[%d]" % [path, index]
		if not item is Dictionary:
			validation_errors.append(location + ": expected an object")
			continue
		var valid := true
		for field: String in required:
			if not _is_text(item.get(field)):
				validation_errors.append("%s: invalid field '%s'" % [location, field])
				valid = false
		if not valid:
			continue
		if seen.has(item.id):
			validation_errors.append("%s: duplicate id '%s'" % [location, item.id])
			continue
		seen[item.id] = true
		entries.append(item)
	return entries


func _is_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


func _load_habitats() -> void:
	for entry in _entries(HABITATS_PATH, "habitats", ["id", "name_zh", "name_en"]):
		habitats[entry.id] = entry


func _load_flora() -> void:
	var fields: Array[String] = ["id","name_zh","name_en","name_latin","form","color","family","order","feature","observation_zh","fact"]
	for row: Dictionary in _entries("res://data/flora.json","flora",fields):
		if species.has(row.id) or row.get("height",0)<=0 or row.get("habitat",[]).is_empty():
			validation_errors.append("Invalid coastal flora entry "+row.id)
			continue
		var scientific := String(row.name_latin).split(" ")
		var palm: bool = row.family in ["Arecaceae","Asparagaceae","Poaceae"]
		var cm := roundi(row.height*100)
		row.merge({"group":"coastal_flora", "base_mesh":row.id, "size_cm":[cm,cm],
			"size_basis":"model", "features":[row.feature], "fun_facts":[row.fact],
			"taxonomy":{"kingdom":"Plantae","phylum":"Tracheophyta",
				"class":"Liliopsida" if palm else "Magnoliopsida",
				"family":row.family,"order":row.order,"genus":scientific[0],"species":scientific[1]},
			"sources":["UF/IFAS","Florida DEP"],"iucn":"NA","activity":"cathemeral",
			"social":"stand","diet":"photosynthesis","predators":[],"prey":[],"depth_range_m":[0,0]})
		species[row.id] = row


func _load_species() -> void:
	var files := DirAccess.get_files_at(SPECIES_DIR)
	var json_files: Array[String] = []
	for file: String in files:
		if file.ends_with(".json"):
			json_files.append(file)
	if json_files.is_empty():
		validation_errors.append("No species JSON found in %s" % SPECIES_DIR)
	json_files.sort()
	var model_owners := {}
	var scientific_names := {}
	for file: String in json_files:
		var path := SPECIES_DIR.path_join(file)
		var data: Variant = _read_json(path)
		if not (data is Dictionary):
			validation_errors.append("%s: root must be a JSON object" % file)
			continue
		var entry: Dictionary = data
		var id := str(entry.get("id", ""))
		if id != file.get_basename():
			validation_errors.append("%s: id '%s' does not match file name" % [file, id])
			continue
		var problems := _validate_species(entry)
		var mesh := str(entry.get("base_mesh", ""))
		var latin := str(entry.get("name_latin", "")).strip_edges().to_lower()
		if scientific_names.has(latin):
			problems.append("name_latin already belongs to %s" % scientific_names[latin])
		if model_owners.has(mesh):
			problems.append("base_mesh '%s' already belongs to %s" % [mesh, model_owners[mesh]])
		if problems.is_empty():
			scientific_names[latin] = id
			model_owners[mesh] = id
			species[id] = entry
		else:
			for problem: String in problems:
				validation_errors.append("%s: %s" % [file, problem])

	# Body plans must resolve directly to a registered base form, never a variant chain.
	for id: String in species.keys():
		var entry: Dictionary = species[id]
		if not entry.has("body_plan"):
			continue
		var owner: String = model_owners.get(entry.body_plan, "")
		if not species.has(owner) or species[owner].has("body_plan"):
			species.erase(id)
			validation_errors.append("%s: invalid body_plan '%s'" % [id, entry.body_plan])


func _validate_species(entry: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for key: String in REQUIRED_KEYS:
		if not entry.has(key):
			problems.append("missing required field '%s'" % key)
	for field: String in ["id", "name_zh", "name_en", "name_latin", "base_mesh",
			"group", "activity", "diet", "social", "iucn"]:
		if entry.has(field) and not _is_text(entry[field]):
			problems.append("invalid text field '%s'" % field)
	if not problems.is_empty():
		return problems

	# -- taxonomy -----------------------------------------------------------
	var taxonomy: Variant = entry["taxonomy"]
	if not (taxonomy is Dictionary):
		problems.append("taxonomy must be an object")
	else:
		for key: String in REQUIRED_TAXONOMY:
			if not _is_text(taxonomy.get(key)):
				problems.append("taxonomy missing '%s'" % key)

	# -- enumerations -------------------------------------------------------
	var group := String(entry["group"])
	if not VALID_GROUPS.has(group):
		problems.append("invalid group '%s'" % group)
	if not VALID_IUCN.has(String(entry["iucn"])):
		problems.append("invalid iucn '%s'" % entry["iucn"])
	if not VALID_ACTIVITY.has(String(entry["activity"])):
		problems.append("invalid activity '%s'" % entry["activity"])
	if not VALID_DIET.has(String(entry["diet"])):
		problems.append("invalid diet '%s'" % entry["diet"])
	if not VALID_SOCIAL.has(String(entry["social"])):
		problems.append("invalid social '%s'" % entry["social"])

	# -- sources (must never be empty: this is a teaching product) -----------
	var sources: Variant = entry["sources"]
	if not (sources is Array) or (sources as Array).is_empty():
		problems.append("sources must be a non-empty array")

	# -- habitat ------------------------------------------------------------
	var habitat: Variant = entry["habitat"]
	if not (habitat is Array) or (habitat as Array).is_empty():
		problems.append("habitat must be a non-empty array")
	else:
		var seen_habitats := {}
		for key: Variant in habitat:
			if not _is_text(key) or not habitats.has(key) or seen_habitats.has(key):
				problems.append("unknown or duplicate habitat '%s'" % str(key))
			else:
				seen_habitats[key] = true

	# -- ranges -------------------------------------------------------------
	var depth: Variant = entry["depth_range_m"]
	if not _is_number_pair(depth):
		problems.append("depth_range_m must be [min, max]")
	elif float(depth[0]) > float(depth[1]):
		problems.append("depth_range_m min > max")
	var size_cm: Variant = entry["size_cm"]
	if not _is_number_pair(size_cm):
		problems.append("size_cm must be [min, max]")
	elif float(size_cm[0]) <= 0.0 or float(size_cm[0]) > float(size_cm[1]):
		problems.append("size_cm must be a positive ascending range")

	# -- behaviour ----------------------------------------------------------
	var behavior: Variant = entry["behavior"]
	if not (behavior is Dictionary):
		problems.append("behavior must be an object")
	else:
		for key: String in REQUIRED_BEHAVIOR:
			if not (behavior as Dictionary).has(key):
				problems.append("behavior missing '%s'" % key)
		for number_key: String in ["school_radius", "max_speed", "alert_distance",
				"flee_speed_mult"]:
			if not (behavior as Dictionary).has(number_key):
				continue
			var number: Variant = (behavior as Dictionary)[number_key]
			if typeof(number) != TYPE_INT and typeof(number) != TYPE_FLOAT:
				problems.append("behavior.%s must be a number" % number_key)
			elif float(number) < 0.0:
				problems.append("behavior.%s must be >= 0" % number_key)

	# -- variant ------------------------------------------------------------
	var variant: Variant = entry["variant"]
	if not (variant is Dictionary):
		problems.append("variant must be an object")
	else:
		var variant_dict: Dictionary = variant as Dictionary
		if not variant_dict.has("scale"):
			problems.append("variant missing scale")
		elif not _is_number_pair(variant_dict["scale"]):
			problems.append("variant.scale must be [min, max]")
		if not variant_dict.has("hue_shift"):
			# Consumed unconditionally by the shoal material builder; a missing key
			# used to be a runtime error instead of a validation message (C-23).
			problems.append("variant missing hue_shift")
		elif not _is_number_pair(variant_dict["hue_shift"]):
			problems.append("variant.hue_shift must be [min, max]")
		if variant_dict.has("body_ratio") and not _is_number(variant_dict["body_ratio"]):
			problems.append("variant.body_ratio must be a number")
		if variant_dict.has("fin_scale") and not _is_number(variant_dict["fin_scale"]):
			problems.append("variant.fin_scale must be a number")
		if variant_dict.has("tail_type") and not _is_text(variant_dict["tail_type"]):
			problems.append("variant.tail_type must not be empty")

	# -- colours ------------------------------------------------------------
	var colors: Variant = entry["colors"]
	if not colors is Dictionary or not colors.has("primary"):
		problems.append("colors.primary is required")
	else:
		for field: String in ["primary", "secondary", "accent"]:
			if colors.has(field) and (not _is_text(colors[field]) or not Color.html_is_valid(colors[field])):
				problems.append("colors.%s must be a hex color" % field)

	# -- text ---------------------------------------------------------------
	var features: Variant = entry["features"]
	if not (features is Array) or features.is_empty() or not features.all(_is_text):
		problems.append("features must be a non-empty array")
	var facts: Variant = entry["fun_facts"]
	if not (facts is Array) or facts.is_empty() or not facts.all(_is_text):
		problems.append("fun_facts must be a non-empty array")

	# -- mesh reference -----------------------------------------------------
	var base_mesh := String(entry["base_mesh"])
	if entry.has("body_plan") and not _is_text(entry.body_plan):
		problems.append("body_plan must be a non-empty string")
	if base_mesh.is_empty():
		problems.append("base_mesh is empty")
	else:
		# A missing GLB used to fail silently: the species stayed in the codex and
		# its completion denominator but could never spawn (S-11 / R-01).
		var mesh_path := "%s/%s.glb" % [MESH_DIR, base_mesh]
		if not ResourceLoader.exists(mesh_path):
			problems.append("base_mesh file is missing: %s" % mesh_path)

	return problems


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _is_number_pair(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 2 \
		and _is_number((value as Array)[0]) and _is_number((value as Array)[1])


func _load_tasks() -> void:
	var required: Array[String] = ["id", "type", "name_zh", "name_en", "description_zh", "description_en"]
	for task in _entries(TASKS_PATH, "tasks", required):
		if task.type == "discover_count" and task.get("count") is String and task.count == "all":
			task.count = species.size()
		var target: Variant = task.get("count")
		if not _is_number(target) or target < 1 or int(target) != target:
			validation_errors.append("tasks.%s: expected a positive integer count" % task.id)
			continue
		var matches := 0
		for entry: Dictionary in species.values():
			if task_matches(task, entry):
				matches += 1
		if matches < int(target):
			validation_errors.append("tasks.%s: only %d species qualify for target %d"
				% [task.id, matches, int(target)])
			continue
		tasks.append(task)


## Use the same species criteria for authoring checks and in-game progress.
func task_matches(task: Dictionary, entry: Dictionary) -> bool:
	match task.type:
		"discover_count":
			return true
		"observe_group":
			return entry.group == task.get("group")
		"observe_habitat":
			return entry.habitat.has(task.get("habitat"))
		"observe_activity":
			return entry.activity == task.get("activity")
		"observe_species":
			return task.get("species") is Array and task.species.has(entry.id)
		"discover_iucn":
			return task.get("iucn") is Array and task.iucn.has(entry.iucn)
	return false


func _load_quiz_templates() -> void:
	var valid := []
	var required: Array[String] = ["id", "answer_field", "label", "question_zh", "question_en"]
	for template in _entries(QUIZ_PATH, "templates", required):
		if template.answer_field not in ["iucn", "diet", "social", "activity", "group", "habitat", "name_latin"] \
				or template.label != template.answer_field or template.get("options", 4) != 4:
			validation_errors.append("quiz_templates.%s: invalid field, label or option count" % template.id)
			continue
		valid.append(template)
	quiz_templates = {"templates": valid}


func _rebuild_indices() -> void:
	species_ids.clear()
	for id: String in species.keys():
		if species[id].group != "coastal_flora":
			species_ids.append(id)
	species_ids.sort()
	var all_ids := species.keys()
	all_ids.sort()
	for id: String in all_ids:
		var entry: Dictionary = species[id]
		var group := String(entry["group"])
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append(id)


func _write_validation_report() -> void:
	var path := "user://data_validation_report.txt"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line("OceanWorld data validation report — %s" % Time.get_datetime_string_from_system())
	file.store_line("")
	for problem: String in validation_errors:
		file.store_line(problem)
	file.close()


# ---------------------------------------------------------------------------
# Query helpers used by the rest of the game
# ---------------------------------------------------------------------------

func get_species(id: String) -> Dictionary:
	return species.get(id, {})


func has_species(id: String) -> bool:
	return species.has(id)


func catalogue_ids() -> PackedStringArray:
	return species_ids + PackedStringArray(ids_in_group("coastal_flora"))


func catalogue_count() -> int:
	return species.size()


func count() -> int:
	return species_ids.size()


func ids_in_group(group: String) -> Array:
	return by_group.get(group, [])


func sorted_groups() -> PackedStringArray:
	var groups := PackedStringArray()
	for group: String in VALID_GROUPS:
		if by_group.has(group):
			groups.append(group)
	return groups


func group_label(group: String) -> String:
	var entry: Dictionary = GROUP_LABELS.get(group, {})
	if entry.is_empty():
		return group
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func iucn_label(code: String) -> String:
	var entry: Dictionary = IUCN_LABELS.get(code, {})
	if entry.is_empty():
		return code
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func iucn_color(code: String) -> Color:
	var entry: Dictionary = IUCN_LABELS.get(code, {})
	return Color(String(entry.get("color", "#5b6470")))


func activity_label(code: String) -> String:
	var entry: Dictionary = ACTIVITY_LABELS.get(code, {})
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func diet_label(code: String) -> String:
	var entry: Dictionary = DIET_LABELS.get(code, {})
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func social_label(code: String) -> String:
	var entry: Dictionary = SOCIAL_LABELS.get(code, {})
	return String(entry["zh"]) if SettingsManager.is_chinese() else String(entry["en"])


func depth_label(entry: Dictionary) -> String:
	if entry.group == "coastal_flora":
		return SettingsManager.tr2("海岸陆生或潮间带", "Shore or tidal flat")
	if entry.id in ["coconut_crab", "hermit_crab"]:
		return SettingsManager.tr2("成体陆栖，幼体在海中", "Adults on land, larvae at sea")
	if entry.id == "mudskipper":
		return SettingsManager.tr2("潮间带", "Intertidal")
	if entry.get("depth_estimate", false):
		return SettingsManager.tr2("待核实", "Unverified")
	var depth: Array = entry.depth_range_m
	return "%d–%d m" % [int(depth[0]), int(depth[1])]


func habitat_label(habitat_id: String) -> String:
	var entry: Dictionary = habitats.get(habitat_id, {})
	if entry.is_empty():
		return habitat_id
	return String(entry["name_zh"]) if SettingsManager.is_chinese() else String(entry.get("name_en", habitat_id))


func display_name(id: String) -> String:
	var entry := get_species(id)
	if entry.is_empty():
		return id
	return String(entry["name_zh"]) if SettingsManager.is_chinese() else String(entry.get("name_en", id))


## Rank names ahead of mentions in field notes. Apply the limit only after
## ranking, so correspondence in an earlier species' diet cannot hide a hit.
func search(query: String, limit: int = 60, group: String = "") -> PackedStringArray:
	if limit <= 0:
		return PackedStringArray()
	var needle := query.strip_edges().to_lower()
	var candidates := catalogue_ids() if group.is_empty() else PackedStringArray(ids_in_group(group))
	if needle.is_empty():
		return candidates.slice(0, limit)
	var exact := PackedStringArray()
	var prefixes := {}
	var contains := PackedStringArray()
	var related := PackedStringArray()
	for id: String in candidates:
		var entry: Dictionary = species[id]
		var shortest := 0
		var partial := false
		for key in ["name_zh", "name_en", "name_latin", "id"]:
			var term := String(entry.get(key, "")).to_lower()
			if term == needle:
				shortest = -1
				break
			if term.begins_with(needle) and (shortest == 0 or term.length() < shortest):
				shortest = term.length()
			partial = partial or term.contains(needle)
		if shortest == -1:
			exact.append(id)
		elif shortest > 0:
			prefixes.get_or_add(shortest, []).append(id)
		elif partial:
			contains.append(id)
		elif _matches_notes(entry, needle):
			related.append(id)
	var lengths := prefixes.keys()
	lengths.sort()
	for length: int in lengths:
		exact.append_array(PackedStringArray(prefixes[length]))
	exact.append_array(contains)
	exact.append_array(related)
	return exact.slice(0, limit)


func _matches_notes(entry: Dictionary, needle: String) -> bool:
	if group_label(entry.group).to_lower().contains(needle):
		return true
	for habitat: String in entry.habitat:
		if habitat_label(habitat).to_lower().contains(needle):
			return true
	if String(entry.group).to_lower().contains(needle):
		return true
	var taxonomy: Dictionary = entry.get("taxonomy", {})
	for key: Variant in taxonomy.values():
		if String(key).to_lower().contains(needle):
			return true
	for list_key: String in ["features", "fun_facts", "habitat"]:
		var list: Variant = entry.get(list_key, [])
		if list is Array:
			for item: Variant in list:
				if String(item).to_lower().contains(needle):
					return true
	return false


## Normalize body and fin variation for the species catalogue.
func variant_params(id: String) -> Dictionary:
	var entry := get_species(id)
	var scale_range := Vector2(1.0, 1.0)
	var hue_span := 0.05
	var tail_type := "homocercal"
	var body_ratio := 1.0
	var fin_scale := 1.0
	var variant: Variant = entry.get("variant", {})
	if variant is Dictionary:
		var variant_dict: Dictionary = variant
		var scale_value: Variant = variant_dict.get("scale")
		if _is_number_pair(scale_value) and (scale_value as Array).size() == 2:
			scale_range = Vector2(float((scale_value as Array)[0]),
				float((scale_value as Array)[1]))
		var hue_value: Variant = variant_dict.get("hue_shift")
		if _is_number_pair(hue_value) and (hue_value as Array).size() == 2:
			hue_span = absf(float((hue_value as Array)[1]))
		tail_type = String(variant_dict.get("tail_type", tail_type))
		var body_value: Variant = variant_dict.get("body_ratio")
		if _is_number(body_value):
			body_ratio = float(body_value)
		var fin_value: Variant = variant_dict.get("fin_scale")
		if _is_number(fin_value):
			fin_scale = float(fin_value)
	return {
		"scale": scale_range,
		"hue_span": hue_span,
		"tail_type": tail_type,
		"body_ratio": body_ratio,
		"fin_scale": fin_scale,
	}


## SPEC §3.4 behaviour parameters, normalized with sensible fallbacks.
func behavior_params(id: String) -> Dictionary:
	var entry := get_species(id)
	var params := {
		"school_radius": 6.0,
		"max_speed": 1.0,
		"alert_distance": 26.0,
		"flee_speed_mult": 1.8,
	}
	var behavior: Variant = entry.get("behavior", {})
	if behavior is Dictionary:
		for key: String in params.keys():
			var value: Variant = (behavior as Dictionary).get(key)
			if _is_number(value):
				params[key] = float(value)
	return params


func species_size_m(id: String) -> float:
	var entry := get_species(id)
	if entry.is_empty():
		return 1.0
	var size_cm: Array = entry["size_cm"]
	# Use the geometric mean of the published range as the in-world body length.
	return sqrt(maxf(1.0, float(size_cm[0]) * float(size_cm[1]))) / 100.0
