extends Control
## Auto-generated knowledge quiz.
##
## Questions come from `LearningSystem.generate_quiz()`, which builds them from the
## species JSON + `data/quiz_templates.json` — there is no hand-written question
## bank, so every new species automatically becomes quiz material.

signal inspect_species(id: String)

const QUESTION_COUNT := 8
var _scope: OptionButton
var _inspect: Button
var _missed := ""

var _questions: Array = []
var _index := 0
var _correct := 0
var _answered_count := 0
var _answered := false
var _started := false
var _finished := false
var _box: VBoxContainer
var _answer_buttons: Array[Button] = []
var _feedback: Label
var _progress: Label
var _next_button: Button
var _question_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_start_quiz()


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 8)
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_box)

	var header := HBoxContainer.new()
	_box.add_child(header)
	header.add_child(UITheme.label(SettingsManager.tr2("知识测验", "Knowledge quiz"),
		UITheme.FONT_HEADING, UITheme.TEXT, true))
	header.add_theme_constant_override("separation", 18)
	_scope = OptionButton.new()
	_scope.add_item(SettingsManager.tr2("只考已收录", "My discoveries"))
	_scope.add_item(SettingsManager.tr2("全图鉴挑战", "Entire catalogue"))
	if LearningSystem.discovered.is_empty():
		_scope.select(1)
		_scope.set_item_disabled(0, true)
	_scope.item_selected.connect(func(_which: int) -> void: _start_quiz())
	header.add_child(_scope)
	_progress = UITheme.label("", UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_progress)

	_box.add_child(UITheme.hsep())
	_question_label = UITheme.label("", UITheme.FONT_BODY, UITheme.TEXT)
	_question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_label.custom_minimum_size = Vector2(0, 34)
	_box.add_child(_question_label)

	for index in range(4):
		var button := Button.new()
		button.add_theme_font_size_override("font_size", UITheme.scaled(UITheme.FONT_BODY))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 42)
		button.pressed.connect(func() -> void: _answer(index))
		_box.add_child(button)
		_answer_buttons.append(button)

	_feedback = UITheme.label("", UITheme.FONT_SMALL, UITheme.TEXT_DIM)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.custom_minimum_size = Vector2(0, 46)
	_box.add_child(_feedback)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_box.add_child(actions)
	actions.add_child(UITheme.button(SettingsManager.tr2("重新出题", "New quiz"), _start_quiz, 130))
	_next_button = UITheme.button(SettingsManager.tr2("下一题", "Next question"), _next_question, 130)
	_next_button.disabled = true
	actions.add_child(_next_button)
	_inspect = UITheme.button("", func() -> void: inspect_species.emit(_missed), 180)
	actions.add_child(_inspect)


func _start_quiz() -> void:
	finalize_session()
	_questions = LearningSystem.generate_quiz(QUESTION_COUNT, _scope.selected == 0)
	_missed = ""
	_inspect.visible = false
	_index = 0
	_correct = 0
	_answered_count = 0
	_answered = false
	_started = true
	_finished = false
	_next_button.visible = true
	if _questions.is_empty():
		_question_label.text = SettingsManager.tr2(
			"题库为空：请检查 data/species/*.json 与 data/quiz_templates.json。",
			"Quiz pool is empty — check data/species/*.json and data/quiz_templates.json.")
		_feedback.text = ""
		for button in _answer_buttons:
			button.visible = false
		_next_button.disabled = true
		return
	for button in _answer_buttons:
		button.visible = true
	_show_question()


func _refresh_score() -> void:
	_progress.text = SettingsManager.tr2(
		"第 %d / %d 题 · 已答对 %d", "Question %d / %d · %d correct") \
		% [_index + 1, _questions.size(), _correct]


func _show_question() -> void:
	_inspect.visible = false
	_answered = false
	_next_button.disabled = true
	_feedback.text = ""
	if _index >= _questions.size():
		_show_results()
		return
	var question: Dictionary = _questions[_index]
	_refresh_score()
	_question_label.text = String(question.get("question", ""))
	var answers: Array = question.get("answers", [])
	for i in range(_answer_buttons.size()):
		var button := _answer_buttons[i]
		if i < answers.size():
			button.visible = true
			button.text = "%s  %s" % [char(65 + i), String(answers[i])]
			button.disabled = false
			button.add_theme_color_override("font_color", UITheme.TEXT)
			button.add_theme_color_override("font_disabled_color", UITheme.TEXT)
		else:
			button.visible = false


func _answer(index: int) -> void:
	if _answered or _index >= _questions.size():
		return
	_answered = true
	_answered_count += 1
	var question: Dictionary = _questions[_index]
	var correct_index := int(question.get("correct_index", 0))
	var is_correct := index == correct_index
	if is_correct:
		_correct += 1
	_refresh_score()
	LearningSystem.submit_quiz_answer(is_correct)
	if AudioManager != null:
		AudioManager.play_ui("quiz_correct" if is_correct else "quiz_wrong")

	for i in range(_answer_buttons.size()):
		var button := _answer_buttons[i]
		button.disabled = true
		# A disabled Button draws `font_disabled_color`, so overriding `font_color`
		# alone produced no visible right/wrong highlight at all (QA-03).
		var colour := UITheme.faint_text_color()
		if i == correct_index:
			colour = UITheme.accent_color()
		elif i == index:
			colour = UITheme.error_color()
		button.add_theme_color_override("font_disabled_color", colour)
		button.add_theme_color_override("font_color", colour)

	var explain := String(question.get("explain", ""))
	var answers: Array = question.get("answers", [])
	var correct_text := String(answers[correct_index]) if correct_index >= 0 \
		and correct_index < answers.size() else "—"
	_feedback.text = SettingsManager.tr2("✔ 正确。", "✔ Correct.") if is_correct \
		else SettingsManager.tr2("✘ 正确答案是 %s。", "✘ The correct answer is %s.") % correct_text
	_feedback.text += "\n" + explain
	if not is_correct:
		_missed = question.species_id
		_inspect.text = SettingsManager.tr2("查图鉴  ·  %s", "Guide  ·  %s") % CreatureDatabase.display_name(_missed)
		_inspect.visible = true
	_feedback.add_theme_color_override("font_color",
		UITheme.ACCENT if is_correct else UITheme.AMBER)
	_next_button.disabled = false
	_next_button.text = SettingsManager.tr2("查看结果", "See results") \
		if _index + 1 >= _questions.size() else SettingsManager.tr2("下一题", "Next question")


func _next_question() -> void:
	_index += 1
	_show_question()


func _show_results() -> void:
	_inspect.visible = not _missed.is_empty()
	for button in _answer_buttons:
		button.visible = false
	var total := _questions.size()
	var ratio := float(_correct) / maxf(1.0, float(total))
	_progress.text = SettingsManager.tr2("测验完成", "Quiz complete")
	_question_label.text = SettingsManager.tr2(
		"本轮得分 %d / %d（%.0f%%）", "Score %d / %d (%.0f%%)") \
		% [_correct, total, ratio * 100.0]
	var comment := SettingsManager.tr2("继续观察，你正在成为野外生物学家。",
		"Keep observing — you are becoming a field biologist.")
	if ratio >= 0.9:
		comment = SettingsManager.tr2("优秀！你已经掌握了图鉴里的大部分知识。",
			"Excellent! You have mastered most of the codex.")
	elif ratio >= 0.6:
		comment = SettingsManager.tr2("不错，再扫描几种生物就能补全知识盲区。",
			"Good — a few more scans will fill the gaps.")
	elif ratio < 0.3:
		comment = SettingsManager.tr2("建议先在图鉴里阅读知识卡，再回来挑战。",
			"Read a few codex cards first, then come back.")
	_feedback.text = comment + "\n" + SettingsManager.tr2(
		"累计答题 %d 次，正确率 %.0f%%，最佳连对 %d。",
		"%d answers so far · %.0f%% accuracy · best streak %d.") % [
		int(LearningSystem.quiz_stats["asked"]),
		LearningSystem.quiz_accuracy() * 100.0,
		int(LearningSystem.quiz_stats["best_streak"])]
	_feedback.add_theme_color_override("font_color", UITheme.TEXT)
	_next_button.disabled = true
	# Results are already on screen; leaving a greyed-out "See results" button was
	# confusing and duplicated the action (QA-20).
	_next_button.visible = false
	_finished = true
	LearningSystem.finish_quiz_session()


## Called by the codex when the player closes it mid-quiz: the answered questions
## still count as a session instead of being silently discarded (R-09).
func finalize_session() -> void:
	if _finished or not _started or _answered_count <= 0:
		return
	_finished = true
	LearningSystem.finish_quiz_session()
