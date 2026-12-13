extends Node
## Discovery, observation tasks and quiz state — the "learning loop" of the game.
##
## Flow: player aims at a creature -> `start_scan()` -> `advance_scan(dt)` while the
## reticle stays valid -> at 100 % the species is discovered, a knowledge card is
## shown and every observation task is re-evaluated.

signal species_discovered(id: String)
signal species_observed(id: String, total_observations: int)
signal tasks_changed
signal task_completed(task_id: String)
## Raised when the save could not be written, or when a damaged save was
## recovered/reset. The HUD listens to this so the player is never silently wiped.
signal save_warning(message: String)

const QuizGenerator := preload("res://scripts/learning/quiz_generator.gd")
const SaveStore := preload("res://scripts/learning/save_store.gd")
const EMPTY_STATS := {"asked": 0, "correct": 0, "sessions": 0, "best_streak": 0, "current_streak": 0}
const SAVE_PATH := "user://oceanworld_save.json"
## Bumped when the on-disk shape changes. v3 records *when* a species was first
## discovered (`first_seen_hour` / `discovered_at_night`) so the night-observation
## task cannot be completed in broad daylight.
const SAVE_VERSION := 3

## id -> {"first_seen": unix, "last_seen": unix, "scans": int, "observations": int,
##        "first_seen_hour": float, "discovered_at_night": bool}
var discovered: Dictionary = {}
## task id -> unix completion time
var completed_tasks: Dictionary = {}
## task id -> {"progress": int, "target": int, "done": bool}
var task_state: Dictionary = {}
var quiz_stats := EMPTY_STATS.duplicate()
var total_play_seconds := 0.0

## Last warning about persistence; read by the HUD during its own `_ready`
## (the HUD is created after this autoload, so the signal alone would be missed).
var last_save_warning := ""

var _scan_target := ""
var _scan_elapsed := 0.0
var _scan_required := 1.2
## Overridable so the headless `OW_SELFTEST=save` run never touches the real save.
var _save_path := SAVE_PATH
var _store := SaveStore.new()


func _ready() -> void:
	# Dev/testing hook: run against a scratch save file (never touches the player's).
	var override_path := OS.get_environment("OW_SAVE_PATH")
	if not override_path.is_empty():
		_save_path = override_path
	elif not OS.get_environment("OW_SELFTEST").is_empty():
		_save_path = "user://selftest_%d.json" % OS.get_process_id()
	_store.warning.connect(_warn_save)
	CreatureDatabase.database_loaded.connect(QuizGenerator.reset)
	CreatureDatabase.database_loaded.connect(_rebuild_task_state)
	load_game()
	if SettingsManager != null:
		SettingsManager.settings_changed.connect(_on_settings_changed)
		_scan_required = maxf(0.3, float(SettingsManager.get_value("scan_hold_time", 1.2)))


## Point persistence at another file. Only used by the automated save smoke test.
func set_save_path(path: String) -> void:
	_save_path = path if not path.is_empty() else SAVE_PATH


func current_save_path() -> String:
	return _save_path


func _process(delta: float) -> void:
	total_play_seconds += delta


func _on_settings_changed(key: String, value: Variant) -> void:
	if key == "scan_hold_time":
		_scan_required = maxf(0.3, float(value))


# ---------------------------------------------------------------------------
# Scanning
# ---------------------------------------------------------------------------

func is_discovered(id: String) -> bool:
	return discovered.has(id)


func observation_count(id: String) -> int:
	if not discovered.has(id):
		return 0
	return int((discovered[id] as Dictionary).get("observations", 0))


## Start (or continue) scanning a species. Resets the scan timer when the target changes.
func start_scan(id: String) -> void:
	if not CreatureDatabase.has_species(id):
		cancel_scan()
		return
	if id != _scan_target:
		_scan_target = id
		_scan_elapsed = 0.0


## Call every frame while the reticle is locked on a valid creature.
## Returns the normalised progress in 0..1.
func advance_scan(delta: float) -> float:
	if _scan_target.is_empty():
		return 0.0
	var speed_mult := 1.0
	# Already known creatures scan faster — the player is confirming, not discovering.
	if is_discovered(_scan_target):
		speed_mult = 2.2
	_scan_elapsed += delta * speed_mult
	var progress := scan_progress_value()
	if progress >= 1.0:
		var finished := _scan_target
		cancel_scan()
		_complete_scan(finished)
	return progress


func scan_progress_value() -> float:
	if _scan_target.is_empty():
		return 0.0
	return clampf(_scan_elapsed / _scan_required, 0.0, 1.0)


func current_scan_target() -> String:
	return _scan_target


func cancel_scan() -> void:
	_scan_target = ""
	_scan_elapsed = 0.0


func _complete_scan(id: String) -> void:
	if _record_observation(id, true):
		save_game()


## Scripted observations can be batched and saved once by the caller.
func record_observation(id: String) -> void:
	_record_observation(id, false)


func _record_observation(id: String, scanned: bool) -> bool:
	if not CreatureDatabase.has_species(id):
		return false
	var now := int(Time.get_unix_time_from_system())
	var first := not discovered.has(id)
	if first:
		discovered[id] = _new_discovery_entry(now)
	var entry: Dictionary = discovered[id]
	if scanned:
		entry["scans"] += 1
	if first:
		species_discovered.emit(id)
	else:
		entry["last_seen"] = now
		entry["observations"] += 1
		species_observed.emit(id, entry["observations"])
	_evaluate_tasks()
	return true


## Build the first-seen record for a newly discovered species, including the
## in-game clock at the moment of discovery (v3 save fields).
func _new_discovery_entry(now: int) -> Dictionary:
	var clock := _observation_clock()
	return {
		"first_seen": now,
		"last_seen": now,
		"scans": 0,
		"observations": 1,
		"reviewed": false,
		"first_seen_hour": clock["hour"],
		"discovered_at_night": clock["night"],
	}


## Current in-game time, read from the weather/day-night system's static state.
## Before the world exists both statics keep their defaults (noon, not night).
func _observation_clock() -> Dictionary:
	return {
		"hour": WeatherTimeSystem.current_time_of_day * 24.0,
		"night": WeatherTimeSystem.current_is_night,
	}


## True when the saved discovery happened after dark. Old (v2) saves only have a
## unix timestamp, so they cannot prove a night discovery and do not count.
func _is_night_discovery(entry: Variant) -> bool:
	if not (entry is Dictionary):
		return false
	if (entry as Dictionary).has("discovered_at_night"):
		return bool((entry as Dictionary)["discovered_at_night"])
	if (entry as Dictionary).has("first_seen_hour"):
		var hour := float((entry as Dictionary)["first_seen_hour"])
		return hour < 6.0 or hour >= 18.0
	return false


# ---------------------------------------------------------------------------
# Tasks
# ---------------------------------------------------------------------------

func _rebuild_task_state() -> void:
	task_state.clear()
	for task: Variant in CreatureDatabase.tasks:
		if not (task is Dictionary):
			continue
		var task_id := String((task as Dictionary).get("id", ""))
		if task_id.is_empty():
			continue
		var target := maxi(1, int((task as Dictionary).get("count", 1)))
		# An older save may have filled the smaller catalogue. Keep every
		# discovery but recalculate this one target after the catalogue grows.
		if task_id == "task_complete" and discovered.size() < target:
			completed_tasks.erase(task_id)
		var done := completed_tasks.has(task_id)
		task_state[task_id] = {
			# A finished task must show N/N, not 0/N — `_evaluate_tasks()` skips
			# completed entries, so their progress would otherwise stay at zero.
			"progress": target if done else 0,
			"target": target,
			"done": done,
		}
	_evaluate_tasks()


func task_progress(task_id: String) -> Vector2i:
	var state: Dictionary = task_state.get(task_id, {})
	if state.is_empty():
		return Vector2i(0, 1)
	return Vector2i(int(state.get("progress", 0)), int(state.get("target", 1)))


func is_task_done(task_id: String) -> bool:
	return completed_tasks.has(task_id)


func completed_task_count() -> int:
	return completed_tasks.size()


## Recompute progress for all *active* tasks from the discovery log.
func _evaluate_tasks() -> void:
	var changed := false
	for task: Variant in CreatureDatabase.tasks:
		if not (task is Dictionary):
			continue
		var task_id := String((task as Dictionary).get("id", ""))
		if task_id.is_empty() or completed_tasks.has(task_id):
			continue
		var target := maxi(1, int((task as Dictionary).get("count", 1)))
		var progress := _measure_task(task)
		var state: Dictionary = task_state.get(task_id, {"progress": 0, "target": target, "done": false})
		var clamped := mini(progress, target)
		if int(state.get("progress", -1)) != clamped or int(state.get("target", -1)) != target:
			state["progress"] = clamped
			state["target"] = target
			task_state[task_id] = state
			changed = true
		if progress >= target:
			completed_tasks[task_id] = int(Time.get_unix_time_from_system())
			state["done"] = true
			task_state[task_id] = state
			changed = true
			task_completed.emit(task_id)
	if changed:
		tasks_changed.emit()


func _measure_task(task: Dictionary) -> int:
	if task.type == "discover_count":
		return discovered.size()
	var night_only: bool = task.type == "observe_activity" and bool(task.get("night_only", task.get("activity") == "nocturnal"))
	var seen := 0
	for id: String in discovered:
		var entry := CreatureDatabase.get_species(id)
		if entry.is_empty() or not CreatureDatabase.task_matches(task, entry):
			continue
		if night_only and not _is_night_discovery(discovered[id]):
			continue
		seen += 1
	return seen


# ---------------------------------------------------------------------------
# Quiz generation
# ---------------------------------------------------------------------------

func generate_quiz(question_count: int = 8, discovered_only: bool = true) -> Array:
	return QuizGenerator.generate(question_count, discovered, discovered_only)


func reviewed_count() -> int:
	var count := 0
	for id: String in discovered:
		if discovered[id].get("reviewed", false):
			count += 1
	return count


func submit_review(id: String, correct: bool) -> void:
	if not is_discovered(id):
		return
	if correct:
		discovered[id]["reviewed"] = true
	submit_quiz_answer(correct)
	tasks_changed.emit()


func submit_quiz_answer(was_correct: bool) -> void:
	quiz_stats["asked"] = int(quiz_stats["asked"]) + 1
	if was_correct:
		quiz_stats["correct"] = int(quiz_stats["correct"]) + 1
		quiz_stats["current_streak"] = int(quiz_stats["current_streak"]) + 1
		quiz_stats["best_streak"] = maxi(int(quiz_stats["best_streak"]), int(quiz_stats["current_streak"]))
	else:
		quiz_stats["current_streak"] = 0
	save_game()


func finish_quiz_session() -> void:
	quiz_stats["sessions"] = int(quiz_stats["sessions"]) + 1
	save_game()


func quiz_accuracy() -> float:
	var asked := int(quiz_stats["asked"])
	if asked <= 0:
		return 0.0
	return float(quiz_stats["correct"]) / float(asked)


# ---------------------------------------------------------------------------
# Progress metrics
# ---------------------------------------------------------------------------

func completion_ratio() -> float:
	var total := CreatureDatabase.catalogue_count()
	if total <= 0:
		return 0.0
	return float(discovered.size()) / float(total)


func group_completion(group: String) -> Vector2i:
	var ids := CreatureDatabase.ids_in_group(group)
	var seen := 0
	for id: Variant in ids:
		if discovered.has(String(id)):
			seen += 1
	return Vector2i(seen, ids.size())


func discoveries_in_order() -> Array[String]:
	var entries: Array = []
	for id: String in discovered.keys():
		var value: Variant = discovered[id]
		if not (value is Dictionary):
			continue
		entries.append({"id": id, "first": int((value as Dictionary).get("first_seen", 0))})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["first"]) > int(b["first"]))
	var out: Array[String] = []
	for entry: Dictionary in entries:
		out.append(String(entry["id"]))
	return out


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func _warn_save(message: String) -> void:
	last_save_warning = message
	push_warning("[LearningSystem] %s" % message)
	save_warning.emit(message)


func save_game() -> void:
	var data := {
		"version": SAVE_VERSION,
		"discovered": discovered,
		"completed_tasks": completed_tasks,
		"quiz_stats": quiz_stats,
		"play_seconds": total_play_seconds,
		"saved_at": Time.get_datetime_string_from_system(true),
	}
	_store.write(_save_path, data)


func load_game() -> void:
	var data := _store.read(_save_path)
	if not data.is_empty():
		cancel_scan()
		_apply_save_data(data)
	_rebuild_task_state()


## Validate and migrate the parsed save into the live state. Unknown species ids
## (removed or renamed content) and malformed entries are dropped with a warning
## instead of poisoning completion ratios or crashing later readers.
func _apply_save_data(data: Dictionary) -> void:
	var version := _as_int(data.get("version"), 0)
	if version > SAVE_VERSION:
		_warn_save("存档来自更新的版本（v%d > v%d），已按当前版本尽量兼容载入。"
			% [version, SAVE_VERSION])

	discovered.clear()
	var dropped_unknown := 0
	var dropped_malformed := 0
	var raw_discovered: Variant = data.get("discovered", {})
	if raw_discovered is Dictionary:
		for id: Variant in (raw_discovered as Dictionary).keys():
			var species_id := String(id)
			var value: Variant = (raw_discovered as Dictionary)[id]
			if not CreatureDatabase.has_species(species_id):
				dropped_unknown += 1
				continue
			if not (value is Dictionary):
				dropped_malformed += 1
				continue
			discovered[species_id] = _normalize_discovery_entry(value as Dictionary)
	elif raw_discovered != null:
		_warn_save("存档中的图鉴数据格式异常，已忽略。")

	completed_tasks.clear()
	var raw_tasks: Variant = data.get("completed_tasks", {})
	if raw_tasks is Dictionary:
		for id: Variant in (raw_tasks as Dictionary).keys():
			var task_id := String(id)
			var value: Variant = (raw_tasks as Dictionary)[id]
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				completed_tasks[task_id] = int(value)
			else:
				completed_tasks[task_id] = int(Time.get_unix_time_from_system())

	quiz_stats = EMPTY_STATS.duplicate()
	var stats: Dictionary = data.get("quiz_stats", {})
	for key: String in quiz_stats:
		quiz_stats[key] = maxi(0, _as_int(stats.get(key), 0))
	quiz_stats.correct = mini(quiz_stats.asked, quiz_stats.correct)
	quiz_stats.best_streak = mini(quiz_stats.correct, quiz_stats.best_streak)
	quiz_stats.current_streak = mini(quiz_stats.best_streak, quiz_stats.current_streak)
	var raw_play: Variant = data.get("play_seconds", 0.0)
	total_play_seconds = maxf(0.0, _as_float(raw_play, 0.0))

	if dropped_unknown > 0 or dropped_malformed > 0:
		_warn_save("存档中有 %d 条已不存在的物种、%d 条格式异常的图鉴记录，已跳过。"
			% [dropped_unknown, dropped_malformed])


func _as_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT:
		return int(value)
	return fallback


func _as_float(value: Variant, fallback: float) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return fallback


func _as_bool(value: Variant, fallback: bool) -> bool:
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	return fallback


## Bring a loaded discovery entry to the current schema (all numeric fields typed,
## v3 night-discovery fields defaulted for older saves).
func _normalize_discovery_entry(entry: Dictionary) -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	var first_seen := _as_int(entry.get("first_seen", now), now)
	var normalized := {
		"first_seen": first_seen,
		"last_seen": _as_int(entry.get("last_seen", first_seen), first_seen),
		"scans": maxi(0, _as_int(entry.get("scans", 0), 0)),
		"reviewed": _as_bool(entry.get("reviewed"), false),
		"observations": maxi(1, _as_int(entry.get("observations", 1), 1)),
	}
	if typeof(entry.get("first_seen_hour")) == TYPE_INT or typeof(entry.get("first_seen_hour")) == TYPE_FLOAT:
		normalized["first_seen_hour"] = float(entry["first_seen_hour"])
	if entry.has("discovered_at_night"):
		normalized["discovered_at_night"] = _as_bool(entry["discovered_at_night"], false)
	return normalized
