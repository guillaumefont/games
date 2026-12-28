class_name Ui
## Colours and small builders shared by the workshop and the fight screen.

const NAVY := Color("0f1b33")
const CARD := Color("1d2c4b")
const LINE := Color("3b4a63")
const WHITE := Color("eef1f6")
const SOFT := Color("a9b8d0")
const ORANGE := Color("ff6a1f")
const CYAN := Color("22e6ff")
const GREEN := Color("8fe05a")
const FONT := preload("res://fonts/Inter-Variable.ttf")

static var _bold: FontVariation


static func bold() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = FONT
		_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 720}
	return _bold


static func label(text: String, size := 20, color := WHITE, heavy := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold() if heavy else FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func box(bg: Color, border := Color.TRANSPARENT, radius := 14, width := 3, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(width)
	s.set_content_margin_all(pad)
	return s


static func button(text: String, size := 22, bg := CARD, color := WHITE) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", size)
	paint(b, bg, color)
	return b


static func paint(b: Button, bg: Color, color := WHITE, border := Color.TRANSPARENT) -> void:
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c := bg
		if st == "pressed":
			c = bg.darkened(0.2)
		elif st == "disabled":
			c = Color(bg, 0.35)
		b.add_theme_stylebox_override(st, box(c, border))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, color)
	b.add_theme_color_override("font_disabled_color", Color(color, 0.4))


static func place(c: Control, preset: int, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b
