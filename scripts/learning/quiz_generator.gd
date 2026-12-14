extends RefCounted
## Each species/template pair is visited at most once. A small discovery pool
## restricts the questions, but the entire catalogue can supply wrong answers.

const OPTIONS := 4
static var _labels := {}
static var _foods: Dictionary = {}


static func reset() -> void:
	_labels.clear()


static func _options(field: String) -> Array:
	var key := field + ("_zh" if SettingsManager.is_chinese() else "_en")
	if not _labels.has(key):
		var distinct := {}
		for id: String in CreatureDatabase.catalogue_ids():
			var other := CreatureDatabase.get_species(id)
			for value: String in _values(other, field):
				distinct[_answer_label(field, value, other)] = true
		_labels[key] = distinct.keys()
	return _labels[key]


static func generate(count: int, discoveries: Dictionary, discovered_only: bool) -> Array:
	var questions := []
	var templates: Array = CreatureDatabase.quiz_templates.get("templates", [])
	if count <= 0 or templates.is_empty():
		return questions

	var pool: Array[String] = []
	for id: String in CreatureDatabase.catalogue_ids():
		if not discovered_only or discoveries.has(id):
			pool.append(id)
	# Wrong answers can still use the whole catalogue. Keep every subject in
	# the selected pool, even after just one discovery.
	pool.shuffle()
	var rounds := templates.duplicate()
	rounds.shuffle()
	# Open with the habitat the player just saw. Save nomenclature for later.
	if discovered_only:
		for template: Dictionary in templates:
			if template.answer_field == "habitat":
				rounds.erase(template)
				rounds.push_front(template)
			elif template.answer_field == "name_latin":
				rounds.erase(template)
				rounds.push_back(template)
	var remaining := {}
	for template: Dictionary in rounds:
		remaining[template.id] = pool.duplicate()
	var used := {}
	while questions.size() < count:
		var before := questions.size()
		for template: Dictionary in rounds:
			var pending: Array = remaining[template.id]
			var deferred := []
			while not pending.is_empty():
				var id: String = pending.pop_back()
				if used.has(id):
					deferred.append(id)
					continue
				var item := build_question(template,id)
				if not item.is_empty():
					questions.append(item)
					used[id] = true
					break
			pending.append_array(deferred)
			if questions.size() == count:
				return questions
		if before == questions.size():
			if used.is_empty():
				break
			used.clear()
	return questions


static func _values(entry: Dictionary, field: String) -> Array:
	if entry.group == "coastal_flora" and field not in ["group", "habitat", "name_latin"]:
		return []
	if field == "diet" and (entry.diet == "unknown" or entry.has("atlas_profile")):
		return []
	if field == "iucn" and entry.get(field) == "NA":
		return []
	if entry.has("size_basis") and field in ["activity", "social"]:
		return []
	var value: Variant = entry.get(field)
	if value is Array:
		return value
	if value is String and not value.is_empty() and value != "DD":
		return [value]
	return []


static func build_question(template: Dictionary, species_id: String) -> Dictionary:
	var entry := CreatureDatabase.get_species(species_id)
	var field := String(template["answer_field"])
	var label_fn := String(template["label"])
	var values := _values(entry, field)
	if values.is_empty():
		return {}
	var correct := _answer_label(label_fn, values[0], entry)
	var excluded := {}
	# Secondary habitats of this species are valid too. Never offer them as distractors.
	for value: String in values:
		excluded[_answer_label(label_fn, value, entry)] = true
	var candidates: Array[String] = []
	for label: String in _options(field):
		if not excluded.has(label):
			candidates.append(label)
	if candidates.size() < OPTIONS - 1:
		return {}
	candidates.shuffle()
	var answers: Array[String] = [correct]
	answers.append_array(candidates.slice(0, OPTIONS - 1))
	answers.shuffle()

	var name := CreatureDatabase.display_name(species_id)
	var locale := "zh" if SettingsManager.is_chinese() else "en"
	var clue := String(template.get("explain_" + locale, "")).replace("{name}", name)
	if locale == "zh":
		clue = _explain_zh(entry, field, correct)
	else:
		clue = "%s • %s. %s" % [name, correct, clue]
	return {
		"question": String(template["question_" + locale]).replace("{name}", name),
		"answers": answers,
		"correct_index": answers.find(correct),
		"species_id": species_id,
		"explain": clue,
		"template_id": template["id"],
	}


## Use the same field and scope as the question. The world compresses deep sites
## and some records have no verified range, so game locations and depths differ.
static func _explain_zh(entry: Dictionary, field: String, answer: String) -> String:
	var name: String = entry.name_zh
	match field:
		"habitat":
			var places := PackedStringArray()
			for id: String in entry.habitat:
				places.append(CreatureDatabase.habitat_label(id))
			var location := "游戏里可以在%s找到%s。" % ["、".join(places), name]
			if entry.group == "coastal_flora":
				return location + entry.observation_zh
			if entry.get("depth_estimate", false):
				return location
			if entry.id in ["mudskipper", "coconut_crab", "hermit_crab"]:
				return location + CreatureDatabase.depth_label(entry) + "。"
			var depth := "图鉴记录的栖深为 %s。" % CreatureDatabase.depth_label(entry)
			return location + depth + ("游戏中的深海经过压缩。" if entry.depth_range_m[1] > 70 else "")
		"diet":
			if entry.diet == "symbiotic":
				return "%s依靠%s。%s" % [name, answer, entry.fun_facts[0]]
			if _foods.is_empty():
				_foods = JSON.parse_string(FileAccess.get_file_as_string("res://data/prey_glossary.json")).glossary
			var menu := PackedStringArray()
			for food: String in entry.prey:
				menu.append(CreatureDatabase.display_name(food) if CreatureDatabase.has_species(food) else _foods.get(food, food))
			return "%s的食物包括%s。图鉴将它归为%s。" % [name, "、".join(menu), answer]
		"activity":
			var time: String = {"diurnal":"白天", "nocturnal":"夜间", "crepuscular":"日出或日落前后",
				"cathemeral":"白天和夜间"}[entry.activity]
			return "%s的活动节律为%s。可以在%s去它的生境观察。" % [name, answer, time]
		"social":
			var pattern: String = {"solitary":"通常单独活动", "pair_or_small_group":"常成对或与少数同伴一起活动",
				"school":"多个个体一起活动，留意它们转向时的队形", "large_herd":"许多个体聚在一起活动",
				"colony":"许多个体聚在一起，附着在基底上"}[entry.social]
			return "%s属于%s类型，%s。" % [name, answer, pattern]
		"group":
			return "%s属于%s。查图鉴时，可以用科名 %s 找到它的近亲。" % [name, answer, entry.taxonomy.family]
		"iucn":
			var note := "等级反映灭绝风险，在游戏里看到的数量不能用来判断等级。"
			if entry.iucn == "NE":
				note = "这个标记表示还没有评估结果。"
			return "图鉴中%s的标记是 %s（%s）。%s" % [name, entry.iucn, answer, note]
		"name_latin":
			return "%s的学名是 %s。开头的 %s 是属名。" % [name, answer, entry.taxonomy.genus]
	return answer


static func _answer_label(label_fn: String, value: String, entry: Dictionary) -> String:
	match label_fn:
		"iucn":
			return CreatureDatabase.iucn_label(value)
		"diet":
			return CreatureDatabase.diet_label(value)
		"social":
			return CreatureDatabase.social_label(value)
		"activity":
			return CreatureDatabase.activity_label(value)
		"group":
			return CreatureDatabase.group_label(value)
		"habitat":
			return CreatureDatabase.habitat_label(value)
		"name_latin":
			return String(entry.get("name_latin", value))
		_:
			return value
