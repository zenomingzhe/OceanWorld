class_name ScanReticle
extends Control
## The crosshair plus its scan progress ring, drawn procedurally so the
## project needs no icon assets.

var progress := 0.0
var has_target := false
var is_scanning := false
## 1.0 right after a scan completes, decaying to 0 — draws a short "lock-on" flash
## instead of the progress ring simply vanishing (U-13).
var flash := 0.0
var accent := UITheme.ACCENT
var idle_color := Color(1.0, 1.0, 1.0, 0.30)

const RADIUS := 30.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var center := size * 0.5
	if size.x <= 1.0 or size.y <= 1.0:
		return

	# --- outer ring (always) ------------------------------------------------
	var ring_color := accent if has_target else idle_color
	draw_arc(center, RADIUS, 0.0, TAU, 72, Color(ring_color, ring_color.a * 0.55), 1.4, true)

	# --- four corner ticks --------------------------------------------------
	var tick := 7.0
	var gap := RADIUS + 5.0
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from: Vector2 = center + direction * gap
		var to: Vector2 = center + direction * (gap + tick)
		draw_line(from, to, Color(ring_color, ring_color.a * 0.8), 1.6, true)

	# --- centre dot ---------------------------------------------------------
	if has_target:
		draw_circle(center, 2.6, accent)
		draw_arc(center, 6.0, 0.0, TAU, 24, Color(accent, 0.55), 1.0, true)
	else:
		draw_circle(center, 1.6, Color(1.0, 1.0, 1.0, 0.4))

	# --- scan progress arc --------------------------------------------------
	if progress > 0.001:
		var start := -PI * 0.5
		draw_arc(center, RADIUS + 9.0, start, start + TAU * clampf(progress, 0.0, 1.0),
			72, accent, 3.4, true)
		# A soft inner glow while actively scanning.
		if is_scanning:
			draw_arc(center, RADIUS + 14.0, start, start + TAU * progress, 72,
				Color(accent, 0.16), 6.0, true)

	# --- completion flash ---------------------------------------------------
	if flash > 0.001:
		var strength := clampf(flash, 0.0, 1.0)
		draw_arc(center, RADIUS + 9.0, 0.0, TAU, 72, Color(accent, strength), 4.0, true)
		draw_circle(center, 3.2 + 6.0 * (1.0 - strength), Color(accent, strength * 0.9))
