extends Node
## Development-only data reload. Existing schools keep their original spawn data.

var _elapsed := 0.0
var _data_stamp := -1


func _ready() -> void:
	_data_stamp = _compute_data_stamp()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 1.0:
		return
	_elapsed = 0.0
	var stamp := _compute_data_stamp()
	if stamp == _data_stamp:
		return
	_data_stamp = stamp
	CreatureDatabase.reload()


func _compute_data_stamp() -> int:
	var files := []
	for directory: String in ["res://data", CreatureDatabase.SPECIES_DIR]:
		for file_name: String in DirAccess.get_files_at(directory):
			if file_name.ends_with(".json"):
				var path := directory.path_join(file_name)
				files.append([path, FileAccess.get_modified_time(path)])
	return files.hash()
