class_name Ui
extends RefCounted
## Small pieces the screens are made of. Sizes are in points: the screen is 400 wide on a phone.

const INK := Color("3a0f3d")
const PINK := Color("ff8fc4")
const SOFT := Color("ffe3f1")
const YELLOW := Color("ffe45c")
const TEAL := Color("12bdb5")
const MEDIUM: FontFile = preload("res://fonts/Fredoka-600.ttf")
const BOLD: FontFile = preload("res://fonts/Fredoka-700.ttf")


static func style(bg: Color, radius := 20.0, pad := Vector4(16, 10, 16, 10), border := 0.0, line := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(int(radius))
	s.corner_detail = 12
	s.anti_aliasing_size = .5
	s.set_border_width_all(int(border))
	s.border_color = line
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


static func text(t: String, size := 16, color := INK, bold := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", BOLD if bold else MEDIUM)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", -2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func hbox(gap := 8, items := []) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	return _fill(b, "separation", gap, items)


static func vbox(gap := 8, items := []) -> VBoxContainer:
	return _fill(VBoxContainer.new(), "separation", gap, items)


## A row that wraps, centred.
static func flow(gap := 8, items := []) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.add_theme_constant_override("v_separation", gap)
	return _fill(f, "h_separation", gap, items)


static func grid(columns: int, gap := 10, items := []) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("v_separation", gap)
	return _fill(g, "h_separation", gap, items)


static func _fill(c: Container, key: String, gap: int, items: Array) -> Container:
	c.add_theme_constant_override(key, gap)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in items:
		if i:
			c.add_child(i)
	return c


static func panel(bg: Color, radius: float, pad: Vector4, child: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, radius, pad))
	if child:
		p.add_child(child)
	return p


static func tag(t: String, bg := SOFT, size := 15) -> PanelContainer:
	var p := panel(bg, 10, Vector4(10, 2, 10, 2), text(t, size))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A button around any content. do: called when pressed.
static func press(content: Control, bg: Color, radius: float, pad: Vector4, do: Callable, border := 0.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # so a finger on it can still scroll a page
	for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, style(bg, radius, Vector4.ZERO, border))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", int(pad.x))
	m.add_theme_constant_override("margin_top", int(pad.y))
	m.add_theme_constant_override("margin_right", int(pad.z))
	m.add_theme_constant_override("margin_bottom", int(pad.w))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_child(content)
	b.add_child(m)
	b.set_meta("floor", Vector2.ZERO)
	var fit := func(): b.custom_minimum_size = m.get_combined_minimum_size().max(b.get_meta("floor"))
	m.minimum_size_changed.connect(fit)
	b.tree_entered.connect(fit)
	b.button_down.connect(func():
		b.pivot_offset = b.size / 2
		b.scale = Vector2(.95, .95))
	b.button_up.connect(func(): b.scale = Vector2.ONE)
	if do.is_valid():
		b.pressed.connect(do)
	return b


static func least(b: Button, size: Vector2) -> Button:
	b.set_meta("floor", size)
	return b


static func off(b: Button, disabled := true, dim := .35) -> Button:
	b.disabled = disabled
	b.modulate.a = dim if disabled else 1.0
	return b


## kind: "" (dark), "y" (yellow), "w" (white), "s" (soft pink)
static func btn(t: String, kind: String, do: Callable, size := 18, height := 52.0) -> Button:
	var l := text(t, size, Color.WHITE if kind == "" else INK)
	var b := press(l, {"": INK, "y": YELLOW, "w": Color.WHITE, "s": SOFT}[kind], 20, Vector4(12, 6, 12, 6), do)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return least(b, Vector2(0, height))


## A choice in the dock: dark outline when chosen.
static func opt(items: Array, on: bool, do: Callable) -> Button:
	return least(press(hbox(7, items), Color.WHITE if on else SOFT, 16, Vector4(13, 5, 13, 5), do, 3.0 if on else 0.0), Vector2(0, 48))


static func dot(c: Color, size: float) -> ColorRect:
	var r := ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/dot.gdshader")
	m.set_shader_parameter("color", c)
	r.material = m
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func color_opt(c: Color, on: bool, do: Callable) -> Button:
	var b := press(dot(c, 40), Color(1, 1, 1, 0), 26, Vector4(6, 6, 6, 6), do, 3.0 if on else 0.0)
	return least(b, Vector2(52, 52))


static func gauge(height: float, back: Color, fill: Color, radius := 15.0) -> ColorRect:
	var r := ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/gauge.gdshader")
	m.set_shader_parameter("back", back)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("radius", radius)
	r.material = m
	r.custom_minimum_size = Vector2(0, height)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.resized.connect(func(): m.set_shader_parameter("size", r.size))
	return r


static func over(base: Control, child: Control) -> Control:
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.add_child(child)
	return base


const LINES := {
	"back": [[15, 5, 8, 12, 15, 19]], "pause": [[8, 5, 8, 19], [16, 5, 16, 19]],
	"on": [[4, 10, 4, 14, 8, 14, 13, 18, 13, 6, 8, 10, 4, 10], [17, 9, 18, 12, 17, 15]],
	"off": [[4, 10, 4, 14, 8, 14, 13, 18, 13, 6, 8, 10, 4, 10], [17, 9, 22, 15], [22, 9, 17, 15]],
}


static func icon(name: String, do: Callable, size := 46.0) -> Button:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var o := c.size / 2 - Vector2(12, 12)
		for l in LINES[name]:
			var p := PackedVector2Array()
			for i in range(0, l.size(), 2):
				p.append(o + Vector2(l[i], l[i + 1]))
				c.draw_circle(p[-1], 1.3, INK, true, -1, true)
			c.draw_polyline(p, INK, 2.6, true))
	var b := press(c, Color.WHITE, size * .34, Vector4.ZERO, do)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return least(b, Vector2(size, size))


static func stars(n: int, size: float, on := Color("ffab00")) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size * 3 + 4, size)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		for k in 3:
			var p := PackedVector2Array()
			for i in 11:
				p.append(Vector2(size / 2 + k * (size + 2), size / 2) + Vector2.UP.rotated(i * PI / 5) * size * (.24 if i % 2 else .5))
			var col := on if k < n else Color(INK, .15)
			c.draw_colored_polygon(p.slice(0, 10), col)
			if k < n:
				c.draw_polyline(p, col, 1, true))
	return c


static func image(tex: Texture2D, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func pop(c: Control, from := .85) -> void:
	c.scale = Vector2(from, from)
	c.modulate.a = 0
	var t := c.create_tween().set_parallel()
	t.tween_callback(func(): c.pivot_offset = c.size / 2)
	t.tween_property(c, "scale", Vector2.ONE, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, .12)
