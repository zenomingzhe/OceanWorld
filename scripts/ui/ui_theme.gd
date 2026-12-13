class_name UITheme
extends RefCounted
## Shared look & feel for every screen, plus small factory helpers so the UI scripts
## stay declarative instead of repeating StyleBox boilerplate.
##
## CJK note: Godot's built-in font (Open Sans) has no Chinese glyphs, so Chinese text
## would render as tofu. We load a **SystemFont** from the OS instead of shipping a
## font file — see CREDITS.md. The fallback list covers Windows/macOS/Linux.

const BG := Color("#08151e")
const PANEL := Color("#102631")
const PANEL_LIGHT := Color("#1d3944")
const PANEL_DEEP := Color("#0b1f28")
const ACCENT := Color("#83d6bf")
const ACCENT_DIM := Color("#3b887c")
const AMBER := Color("#f2c581")
const CORAL := Color("#ff6b5a")
const TEXT := Color("#e6f4f8")
const TEXT_DIM := Color("#b7d1db")
const TEXT_FAINT := Color("#98b8c6")
const OUTLINE := Color("#254654")

const FONT_TITLE := 34
const FONT_HEADING := 22
const FONT_BODY := 16
const FONT_SMALL := 14
const FONT_TINY := 11

const FONT_NAMES := [
	"Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC",
	"Source Han Sans SC", "PingFang SC", "Hiragino Sans GB", "Segoe UI",
	"DejaVu Sans", "sans-serif",
]

static var _regular: Font = null
static var _bold: Font = null

## Accessibility: global font multiplier applied through `scaled()`.
static var font_scale := 1.0
## 0 = off, 1..3 = deuteranopia / protanopia / tritanopia palettes.
static var colorblind_mode := 0
static var high_contrast := false


static func scaled(size: int) -> int:
	return maxi(9, int(round(float(size) * font_scale)))


## Accent colours that stay distinguishable for the three common colour-vision types.
static func accent_color() -> Color:
	match colorblind_mode:
		1:
			return Color("#3fa7ff")   # deuteranopia: blue instead of teal
		2:
			return Color("#59c3ff")   # protanopia
		3:
			return Color("#ff9f43")   # tritanopia: orange instead of teal
	return ACCENT


static func error_color() -> Color:
	if colorblind_mode == 0:
		return CORAL
	return Color("#ff9f43")


static func text_color() -> Color:
	return Color("#ffffff") if high_contrast else TEXT


static func dim_text_color() -> Color:
	return Color("#c8dbe4") if high_contrast else TEXT_DIM


static func faint_text_color() -> Color:
	return Color("#c8dbe4") if high_contrast else TEXT_FAINT


static func _label_color(color: Color) -> Color:
	if color == TEXT:
		return text_color()
	if color == TEXT_DIM:
		return dim_text_color()
	if color == TEXT_FAINT:
		return faint_text_color()
	if color == ACCENT:
		return accent_color()
	return color


static func apply_accessibility_from_settings() -> void:
	if SettingsManager == null:
		return
	font_scale = clampf(float(SettingsManager.get_value("ui_font_scale", 1.0)), 0.8, 1.6)
	colorblind_mode = int(SettingsManager.get_value("colorblind_mode", 0))
	high_contrast = bool(SettingsManager.get_value("ui_high_contrast", false))


static func regular_font() -> Font:
	if _regular == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(FONT_NAMES)
		font.font_weight = 400
		font.allow_system_fallback = true
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_regular = font
	return _regular


static func bold_font() -> Font:
	if _bold == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(FONT_NAMES)
		font.font_weight = 700
		font.allow_system_fallback = true
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_bold = font
	return _bold


static func make_theme() -> Theme:
	apply_accessibility_from_settings()
	var theme := Theme.new()
	theme.default_font = regular_font()
	theme.default_font_size = scaled(FONT_BODY)

	theme.set_color("font_color", "Label", text_color())
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 1)

	theme.set_stylebox("panel", "PanelContainer", panel_style(PANEL, OUTLINE, 10))
	theme.set_stylebox("panel", "Panel", panel_style(PANEL, OUTLINE, 10))

	# Buttons: flat, teal hover, no border radius noise.
	var normal := panel_style(PANEL_LIGHT, OUTLINE, 8)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#234b56")
	hover.border_color = ACCENT_DIM
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#123f4d")
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#0b222c")
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", text_color())
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_disabled_color", "Button", TEXT_FAINT)

	var edit := panel_style(PANEL_DEEP, OUTLINE, 8)
	edit.content_margin_left = 12
	edit.content_margin_right = 12
	edit.content_margin_top = 7
	edit.content_margin_bottom = 7
	theme.set_stylebox("normal", "LineEdit", edit)
	var edit_focus := edit.duplicate() as StyleBoxFlat
	edit_focus.border_color = ACCENT
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", faint_text_color())

	var grabber := panel_style(Color("#2a6b7d"), Color("#2a6b7d"), 5)
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	theme.set_stylebox("grabber_highlight", "VScrollBar", panel_style(ACCENT_DIM, ACCENT_DIM, 5))
	theme.set_stylebox("grabber_pressed", "VScrollBar", panel_style(ACCENT, ACCENT, 5))
	theme.set_stylebox("scroll", "VScrollBar", panel_style(Color("#0a2129"), Color(0, 0, 0, 0), 5))

	theme.set_color("font_color", "RichTextLabel", TEXT)
	theme.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	return theme


static func panel_style(color: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.0 else 0)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(12)
	style.anti_aliasing = true
	return style


static func label(text: String, size: int = FONT_BODY, color: Color = TEXT,
		use_bold: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", scaled(size))
	node.add_theme_color_override("font_color", _label_color(color))
	if use_bold:
		node.add_theme_font_override("font", bold_font())
	return node


static func heading(text: String, size: int = FONT_HEADING) -> Label:
	return label(text, size, accent_color(), true)


static func button(text: String, callback: Callable, min_width: float = 0.0) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_font_size_override("font_size", scaled(FONT_BODY))
	if min_width > 0.0:
		node.custom_minimum_size.x = min_width
	node.pressed.connect(callback)
	return node


static func spacer(height: float) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(0, height)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func hsep(color: Color = OUTLINE) -> Control:
	var node := ColorRect.new()
	node.color = color
	node.custom_minimum_size = Vector2(0, 1)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Full-rect dark translucent backdrop used by modal screens.
static func backdrop(alpha: float = 0.93) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(BG, alpha)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	return rect


## Colour for an IUCN code, with a fallback so a typo never breaks the UI.
static func iucn_color(code: String) -> Color:
	if CreatureDatabase != null:
		return CreatureDatabase.iucn_color(code)
	return TEXT_DIM
