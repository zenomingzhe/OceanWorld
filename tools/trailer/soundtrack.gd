extends SceneTree
## Export only sounds synthesized by the game for the trailer mix.
const Ambience := preload("res://scripts/audio/ambient_synth.gd")
const UI := preload("res://scripts/audio/ui_synth.gd")
const Voices := preload("res://scripts/audio/creature_voices.gd")

func _initialize() -> void:
	var directory := ProjectSettings.globalize_path("res://exports/qa/trailer-audio")
	DirAccess.make_dir_recursive_absolute(directory)
	var calls := Voices.new()
	var sounds := {
		"shore": Ambience.surface_bed(), "water": Ambience.underwater_bed(),
		"rain": Ambience.storm_rain(), "wind": Ambience.storm_wind(),
		"thunder": Ambience.thunder(), "bubbles": Ambience.bubble(2),
		"dive": UI.splash_in(), "lock": UI.scan_start(), "chime": UI.scan_complete(),
		"answer": UI.quiz_correct(), "call": calls._moan(1)
	}
	for name: String in sounds:
		var sound: AudioStreamWAV = sounds[name]
		if sound.save_to_wav(directory.path_join(name+".wav")) != OK:
			push_error("Cannot write " + name)
			quit(1)
			return
	print("TRAILER_AUDIO sounds=", sounds.size())
	quit(0)
