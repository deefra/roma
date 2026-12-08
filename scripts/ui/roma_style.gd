class_name RomaStyle
extends RefCounted
## The look of the interface, in one place: colours, fonts, the theme for
## panels and buttons, the bronze trim, and the small pictures (coin, loaf...).
## Everything is drawn in code, so real art can replace it later.

const WOOD := Color("#221912")
const WOOD_LIGHT := Color("#33251a")
const BRONZE := Color("#8c6b3c")
const GOLD := Color("#e9bd5c")
const PARCHMENT := Color("#eee1c4")
const FADED := Color("#b3a284")
const TERRACOTTA := Color("#a8442e")
const INK := Color("#2a1e12")
const GREEN := Color("#8fae5c")
const AMBER := Color("#d99a3d")
const RED := Color("#c4503a")

static var _theme: Theme = null
static var _serif: Font = null
static var _bold: Font = null


static func serif() -> Font:
	if _serif == null:
		_serif = _system_font(400)
	return _serif


static func bold() -> Font:
	if _bold == null:
		_bold = _system_font(700)
	return _bold


static func _system_font(weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
	f.font_weight = weight
	return f


static func box(bg: Color, border: Color, width: int = 1, margin: float = 8.0, radius: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_content_margin_all(margin)
	s.set_corner_radius_all(radius)
	return s


static func panel_box(margin: float = 12.0) -> StyleBoxFlat:
	var s := box(Color(WOOD, 0.96), BRONZE, 2, margin, 4)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = serif()
	t.default_font_size = 15
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("default_color", "RichTextLabel", PARCHMENT)
	t.set_font("bold_font", "RichTextLabel", bold())
	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, _button(WOOD_LIGHT, Color(BRONZE, 0.55)))
		t.set_stylebox("hover", type, _button(Color("#55291c"), GOLD))
		t.set_stylebox("pressed", type, _button(Color("#74331f"), GOLD))
		t.set_stylebox("hover_pressed", type, _button(Color("#74331f"), GOLD))
		t.set_stylebox("disabled", type, _button(Color("#271e17"), Color(BRONZE, 0.25)))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, PARCHMENT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, PARCHMENT)
		t.set_color("font_disabled_color", type, Color(FADED, 0.55))
	t.set_stylebox("normal", "LineEdit", _button(Color("#17110c"), BRONZE))
	t.set_stylebox("focus", "LineEdit", _button(Color(0, 0, 0, 0), GOLD))
	t.set_color("font_color", "LineEdit", PARCHMENT)
	t.set_color("caret_color", "LineEdit", GOLD)
	var rule := StyleBoxLine.new()
	rule.color = Color(BRONZE, 0.8)
	rule.thickness = 1
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "HSeparator", 6)
	_theme = t
	return t


static func _button(bg: Color, border: Color) -> StyleBoxFlat:
	var s := box(bg, border, 1, 4.0, 3)
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	return s


## A label in the interface's lettering.
static func label(size: int, color: Color = PARCHMENT, font: Font = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font if font != null else serif())
	return l


## The inner line and corner studs of a framed panel.
static func trim(on: CanvasItem, size: Vector2) -> void:
	on.draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), Color(BRONZE, 0.35), false, 1.0)
	for corner: Vector2 in [Vector2(5, 5), Vector2(size.x - 5, 5), Vector2(5, size.y - 5), size - Vector2(5, 5)]:
		on.draw_colored_polygon(PackedVector2Array([corner + Vector2(0, -4), corner + Vector2(4, 0), corner + Vector2(0, 4), corner + Vector2(-4, 0)]), GOLD)


## Text with keys such as [E] shown as little keycaps (BBCode).
static func keycap(key: String) -> String:
	return "[bgcolor=#%s][color=#%s][b] %s [/b][/color][/bgcolor]" % [PARCHMENT.to_html(false), INK.to_html(false), key]


## A small picture, centred on `at`. For the hunger and bread icons a loaf.
static func icon(on: CanvasItem, kind: String, at: Vector2) -> void:
	match kind:
		"coin":
			on.draw_circle(at, 8.0, Color("#b98a3e"))
			on.draw_circle(at, 6.0, Color("#d9ab55"))
			on.draw_arc(at, 3.0, 0, TAU, 12, Color("#8c6527"), 1.5, true)
		"loaf":
			on.draw_circle(at + Vector2(0, 1), 8.0, Color("#a86c30"))
			on.draw_circle(at, 6.5, Color("#c98d47"))
			for k in 4:
				on.draw_line(at, at + Vector2.from_angle(TAU * k / 4.0 + 0.8) * 6.0, Color("#8a5222"), 1.2, true)
		"laurel":
			for side: float in [-1.0, 1.0]:
				for k in 5:
					var a := PI * 0.5 + side * (0.35 + k * 0.52)
					var p := at + Vector2.from_angle(a) * 7.0
					on.draw_line(p, p + Vector2.from_angle(a - side * 1.9) * 4.5, GREEN, 2.6, true)
		"people":
			for p: Array in [[Vector2(-5, 1), FADED], [Vector2(5, 1), FADED], [Vector2(0, 0), PARCHMENT]]:
				on.draw_circle(at + p[0] + Vector2(0, -3), 2.8, p[1])
				on.draw_rect(Rect2(at + p[0] + Vector2(-3, 0), Vector2(6, 6)), p[1])
		"flame":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(6, 0), at + Vector2(4, 7), at + Vector2(-4, 7), at + Vector2(-6, 0), at + Vector2(-2, -2)]), TERRACOTTA)
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -2), at + Vector2(3, 3), at + Vector2(0, 7), at + Vector2(-3, 3)]), GOLD)
		"scroll":
			on.draw_rect(Rect2(at + Vector2(-6, -6), Vector2(12, 12)), PARCHMENT)
			for k in 3:
				on.draw_line(at + Vector2(-4, -3 + k * 3), at + Vector2(4, -3 + k * 3), BRONZE, 1.0)
			for end: float in [-7.0, 7.0]:
				on.draw_line(at + Vector2(-7, end), at + Vector2(7, end), BRONZE, 2.5)
		"fish":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-8, 0), at + Vector2(-3, -4), at + Vector2(3, -3), at + Vector2(6, 0), at + Vector2(3, 3), at + Vector2(-3, 4)]), Color("#a9c0c9"))
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(5, 0), at + Vector2(9, -4), at + Vector2(9, 4)]), Color("#8ea7b3"))
			on.draw_circle(at + Vector2(-4.5, -0.8), 1.0, INK)
		"hook":
			on.draw_arc(at + Vector2(-5, -5), 3.0, 0, TAU, 12, Color("#c9a36b"), 1.2, true)
			on.draw_line(at + Vector2(-3, -3), at + Vector2(3, 2), Color("#c9a36b"), 1.0, true)
			on.draw_line(at + Vector2(3, -2), at + Vector2(3, 5), Color("#d8d8d8"), 1.6, true)
			on.draw_arc(at + Vector2(0, 5), 3.0, 0, PI, 10, Color("#d8d8d8"), 1.6, true)
			on.draw_line(at + Vector2(-3, 5), at + Vector2(-2, 2), Color("#d8d8d8"), 1.4, true)
		"bait":
			on.draw_polyline(PackedVector2Array([at + Vector2(-7, 2), at + Vector2(-4, -3), at + Vector2(0, 2), at + Vector2(4, -3), at + Vector2(7, 0)]), Color("#c77b6a"), 2.8, true)
			on.draw_circle(at + Vector2(7, 0), 1.8, Color("#c77b6a"))
		"jar":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-2, -9), at + Vector2(2, -9), at + Vector2(3, -5), at + Vector2(6, -2), at + Vector2(3, 6), at + Vector2(0, 9), at + Vector2(-3, 6), at + Vector2(-6, -2), at + Vector2(-3, -5)]), Color("#b5693f"))
			on.draw_line(at + Vector2(-5, -1), at + Vector2(5, -1), Color("#7d4526"), 1.0)
		"greens":
			for p: Array in [[Vector2(-4, 2), Color("#6f9a3c")], [Vector2(4, 2), Color("#b4553a")], [Vector2(0, -3), Color("#c9b458")]]:
				on.draw_circle(at + p[0], 4.2, p[1])
		"cloth":
			on.draw_rect(Rect2(at + Vector2(-7, -6), Vector2(14, 12)), Color("#a33a3a"))
			for y: float in [-2.0, 2.0]:
				on.draw_line(at + Vector2(-7, y), at + Vector2(7, y), Color("#6e2424"), 1.0)
		"sack":
			on.draw_circle(at + Vector2(0, 2), 7.0, Color("#bda374"))
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-4, -8), at + Vector2(4, -8), at + Vector2(2, -4), at + Vector2(-2, -4)]), Color("#bda374"))
			on.draw_line(at + Vector2(-3, -4), at + Vector2(3, -4), Color("#6b4a2e"), 1.5)
		"pot":
			on.draw_circle(at + Vector2(0, 1), 7.0, Color("#a8603c"))
			on.draw_rect(Rect2(at + Vector2(-4, -8), Vector2(8, 3)), Color("#c98563"))
		"crate":
			on.draw_rect(Rect2(at + Vector2(-7, -6), Vector2(14, 12)), Color("#a8763f"))
			on.draw_rect(Rect2(at + Vector2(-7, -6), Vector2(14, 12)), Color("#5a3a1e"), false, 1.2)
			on.draw_line(at + Vector2(-7, -6), at + Vector2(7, 6), Color("#5a3a1e"), 1.2)
