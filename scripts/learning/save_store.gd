extends RefCounted
## A primary file, a checked pending write, and the last known-good primary.
## This layer handles files only. LearningSystem owns migrations and live state.

signal warning(message: String)


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	# A valid JSON object like {} is not a valid save. Let the backup win.
	if not data.get("discovered") is Dictionary:
		return {}
	for key: String in ["quiz_stats", "completed_tasks"]:
		if data.has(key) and not data[key] is Dictionary:
			return {}
	return data


func write(path: String, data: Dictionary) -> void:
	var target := ProjectSettings.globalize_path(path)
	var pending := target + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		warning.emit("无法写入临时存档：%s" % pending)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or _read(pending).is_empty():
		warning.emit("临时存档写入不完整，原存档已保留。")
		return
	if not _read(target).is_empty():
		# A failed copy must leave the previous backup intact.
		var backup := target + ".bak"
		var copied := DirAccess.copy_absolute(target, backup + ".tmp")
		if copied != OK or DirAccess.rename_absolute(backup + ".tmp", backup) != OK:
			warning.emit("无法更新备份，已保留上次的备份。")
	if DirAccess.rename_absolute(pending, target) != OK:
		warning.emit("存档替换失败，已保留临时文件 %s" % pending)


func read(path: String) -> Dictionary:
	var target := ProjectSettings.globalize_path(path)
	var data := _read(target)
	if not data.is_empty():
		return data
	if FileAccess.file_exists(target):
		var corrupt := target + ".corrupt"
		if FileAccess.file_exists(corrupt):
			corrupt += ".%d" % Time.get_ticks_usec()
		if DirAccess.rename_absolute(target, corrupt) != OK:
			warning.emit("无法保留异常存档：%s" % target)
		else:
			warning.emit("存档格式异常，原文件已保留为 %s" % corrupt)
	for suffix: String in [".tmp", ".bak"]:
		var candidate := target + suffix
		data = _read(candidate)
		if data.is_empty():
			continue
		warning.emit("已从 %s 恢复进度。" % candidate.get_file())
		# Promote the only good pending file directly without truncating it.
		if suffix == ".tmp":
			if DirAccess.rename_absolute(candidate, target) != OK:
				warning.emit("无法恢复主存档，请检查存档目录权限。")
		else:
			write(path, data)
		return data
	return {}
