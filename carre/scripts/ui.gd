class_name UI
extends RefCounted
## Shared look for the 2D screens: Inter at a few weights, colours, buttons and cards.

const INK := Color("1f3b57")
const SOFT := Color("5d738a")
const PAPER := Color(0.97, 0.98, 1.0)
const ACCENT := Color("d63c36")

static var _fonts := {}


static func font(weight: int) -> FontVariation:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://fonts/Inter-Variable.ttf")
		# a plain "wght" string key is ignored by Godot 4.7: use the tag
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


static func label(text: String, size: int, weight := 500, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func box(bg: Color, radius := 28, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(3)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	return sb


static func button(text: String, primary := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 96)
	b.add_theme_font_override("font", font(700))
	b.add_theme_font_size_override("font_size", 32)
	var fg := Color.WHITE if primary else INK
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.5))
	var bg := INK if primary else Color(INK, 0.08)
	b.add_theme_stylebox_override("normal", box(bg, 48))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.08), 48))
	b.add_theme_stylebox_override("pressed", box(bg.darkened(0.15), 48))
	b.add_theme_stylebox_override("focus", box(bg, 48))
	b.add_theme_stylebox_override("disabled", box(Color(bg, bg.a * 0.4), 48))
	return b


## A drawn sign at the left of a button: its meta "sign" says which, "on" (go on), "retry" or "map".
static func sign_(color: Color) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	c.offset_right = 92
	c.draw.connect(_draw_sign.bind(c, color))
	return c


static func _draw_sign(c: Control, color: Color) -> void:
	var m := Vector2(52, c.size.y * 0.5)
	match c.get_meta("sign", ""):
		"on":
			var play := PackedVector2Array([m + Vector2(-10, -15), m + Vector2(16, 0), m + Vector2(-10, 15)])
			c.draw_colored_polygon(play, color)
			play.append(play[0])
			play.append(play[1])
			c.draw_polyline(play, color, 5.0, true)      # its corners a little rounder
		"retry":
			var from := -PI * 0.70
			var round_ := PackedVector2Array()
			for i in 33:
				round_.append(m + Vector2.from_angle(from + TAU * 0.80 * i / 32.0) * 15.0)
			c.draw_polyline(round_, color, 5.0, true)
			c.draw_circle(round_[-1], 2.5, color, true, -1.0, true)
			var out := Vector2.from_angle(from)            # the head, turning back to the left
			var back := out.rotated(-PI * 0.5)
			var head := PackedVector2Array([round_[0] + out * 10.0 - back * 2.0, round_[0] + back * 13.0 - out * 1.5, round_[0] - out * 10.0 - back * 2.0])
			c.draw_colored_polygon(head, color)
		"map":
			for i in 3:                                   # folded in three
				var x := m.x - 18.0 + i * 12.0
				var a := -4.0 if i % 2 == 0 else 4.0
				c.draw_polyline(PackedVector2Array([Vector2(x, m.y - 12 + a), Vector2(x + 12, m.y - 12 - a), Vector2(x + 12, m.y + 12 - a), Vector2(x, m.y + 12 + a), Vector2(x, m.y - 12 + a)]), color, 4.0, true)


## "Build 1012 · PR 7 · abc1234" from CI's stamp "b1012 pr7 abc1234", "Dev build" if none.
static func build_name(id: String) -> String:
	if id == "":
		return "Dev build"
	var out := []
	for part in id.split(" "):
		if part.begins_with("b") and part.substr(1).is_valid_int():
			out.append("Build " + part.substr(1))
		elif part.begins_with("pr") and part.substr(2).is_valid_int():
			out.append("PR " + part.substr(2))
		else:
			out.append(part)
	return " · ".join(out)
