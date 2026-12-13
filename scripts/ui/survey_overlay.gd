extends Control
## Project a few real sighting positions into HUD space, one label per type.
const HabitatIndex := preload("res://scripts/world/habitat_index.gd")
var tracker: Node
var panels: Array[Control] = []
var _active := UITheme.panel_style(Color("#063343f2"), UITheme.ACCENT, 7)
var _normal := UITheme.panel_style(Color("#082333d9"), Color("#6499ab88"), 7)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if visible and tracker != null:
		queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or tracker == null:
		return
	var blocked: Array[Rect2] = [Rect2(size * .5 - Vector2(54,54), Vector2(108,108))]
	for panel in panels:
		if panel.visible:
			blocked.append(panel.get_rect().grow(8))
	var font := get_theme_default_font()
	var bounds := Rect2(Vector2(22,140), size - Vector2(44,216))
	var count := 0
	for item: Dictionary in tracker.sightings:
		if camera.is_position_behind(item.position):
			continue
		var point := camera.unproject_position(item.position)
		if not bounds.has_point(point):
			continue
		var active: bool = item == tracker.current_target
		# The observation panel already describes a centred animal. Keep its face clear.
		var centre_distance := point.distance_to(size * .5)
		if centre_distance < (72. if active else 128.) or camera.global_position.y > .75:
			continue
		var title := CreatureDatabase.display_name(item.species_id) if not item.has("note") else ""
		if item.has("note"):
			var note: Array = HabitatIndex.NOTES[item.note]
			title = SettingsManager.tr2(note[0], note[1])
		var caption := "%s   %.1f m" % [title, item.distance] if active else title
		var font_size := 18 if active else 16
		var label_size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) + Vector2(24,12)
		var offset: float = clampf(item.extent * size.y * .5 / tan(deg_to_rad(camera.fov * .5)) + 24, 62, 190)
		for corner: Vector2 in [Vector2(1,-1), Vector2(-1,-1), Vector2(1,1), Vector2(-1,1)]:
			var tip := point + corner * offset
			var rect := Rect2(tip - Vector2(label_size.x if corner.x < 0 else 0.0, label_size.y * .5), label_size)
			if not bounds.encloses(rect):
				continue
			var conflict := false
			for other in blocked:
				if other.intersects(rect):
					conflict = true
					break
			if conflict:
				continue
			blocked.append(rect.grow(8))
			var color := UITheme.ACCENT if active else Color("#bde6ed")
			var anchor := point + corner.normalized() * (28 if active else 5)
			draw_line(anchor, tip, color, 1.6, true)
			draw_circle(anchor, 3.0, color)
			draw_style_box(_active if active else _normal, rect)
			draw_string(font, rect.position + Vector2(12,6 + font.get_ascent(font_size)), caption,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
			count += 1
			break
		if count == 2:
			break
