class_name UiTheme
extends RefCounted
## CIVITAS visual system: deep forest panels, warm ivory typography and living-green accents.

const PANEL := Color("#111e20")
const BORDER := Color("#304b43")
const ACCENT := Color("#83c9a5")
const VIOLET := Color("#b7a4df")
const TEXT := Color("#edf1e8")
const MUTED := Color("#9aaea3")
const GOOD := Color("#83c9a5")
const WARN := Color("#e9bd70")
const BAD := Color("#e47e70")

const FONT_REGULAR := "res://assets/fonts/Vazirmatn-Regular.ttf"
const FONT_BOLD := "res://assets/fonts/Vazirmatn-Bold.ttf"


## Persian-capable UI font (OFL). Used for every Label/Button so Persian text shapes correctly.
static func font(bold: bool = false) -> Font:
	var path := FONT_BOLD if bold else FONT_REGULAR
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


static func box(bg: Color, border: Color, radius: int = 8, margin: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func make() -> Theme:
	var th := Theme.new()
	var f := font(false)
	if f != null:
		th.default_font = f
		th.default_font_size = 13
	th.set_stylebox("panel", "PanelContainer", box(Color("#111e20", 0.96), BORDER, 12, 10))
	th.set_color("font_color", "Label", TEXT)
	th.set_font_size("font_size", "Label", 13)
	th.set_stylebox("normal", "Button", box(Color("#1a2b2b"), Color("#3b5a4e"), 8, 8))
	th.set_stylebox("hover", "Button", box(Color("#263e37"), ACCENT.darkened(0.2), 8, 8))
	th.set_stylebox("pressed", "Button", box(Color("#315344"), ACCENT, 8, 8))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", ACCENT)
	th.set_font_size("font_size", "Button", 12)
	th.set_stylebox("background", "ProgressBar", box(Color("#20302d"), Color(0, 0, 0, 0), 4, 0, 0))
	th.set_stylebox("fill", "ProgressBar", box(ACCENT, Color(0, 0, 0, 0), 4, 0, 0))
	th.set_color("default_color", "RichTextLabel", TEXT)
	th.set_font_size("normal_font_size", "RichTextLabel", 13)
	return th


static func label(text: String, size: int = 13, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.language = "fa"
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0.0
	b.max_value = 100.0
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 8)
	b.add_theme_stylebox_override("fill", box(color, Color(0, 0, 0, 0), 4, 0, 0))
	return b
