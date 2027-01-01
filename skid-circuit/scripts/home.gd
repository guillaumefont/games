class_name Home
extends Control
## The main menu, full screen (Guillaume, 2026-12-08: the old one was "too basic, not very themed,
## very small in the middle of the screen"). After three rounds of mock-ups he chose two looks that
## follow the phone's light / carbon setting ("use livery for light mode and carbon livery for carbon mode"):
##  - light: "Livery", a cream page crossed by race-car stripes, the big upright SKIDIT, and the
##    modes as carbon numbered rows with white roundels (the first in the accent colour);
##  - carbon: "Carbon livery", a carbon weave crossed by one accent stripe carrying your car, and the
##    modes as a clean list with big outlined numbers.
## The accent is the player's car paint (orange by default), as everywhere else. Every size is laid
## out from a 412-wide phone mock-up (`k` scales it), and the list shrinks on short screens.

signal picked(act: String, arg: Variant)

const CREAM := Color("#f3efe6")
const INK := Color("#15181c")
const GREY := Color("#8f929a")
const PAGE_DARK := Color("#0f1114")

var carbon := true  # the layout: Carbon livery (true) or Livery
var dark := true  # the palette: dark or light (each layout has both)
var rows: Array = []  # [{title, sub, act, arg, medals: a track id or ""}]
var credits := 0
var model := 0
var paint := Color("#ff7a1a")
var build_text := ""
var build_act := "version"
var build_hot := false  # an update is waiting: show it in the accent

var k := 1.0  # mock-up px -> UI units
var _col := Rect2()  # the content column
var _safe := Vector2.ZERO
var _carbon: ImageTexture
var _font_b: Font = preload("res://fonts/ChakraPetch-Bold.ttf")
var _font_m: Font = preload("res://fonts/ChakraPetch-Medium.ttf")
var _list_top := 0.0
var _hero := Rect2()
var wide := false
var _clip := Rect2()  # solid stripes stay inside this (never behind the list)
var _stripe: Stripe
var art: CarArt  # draws the car
var from := {}  # the garage's car as this menu opens: it carries on from there (Carousel.pose)
var _car_at := []  # where _draw_hero put the car: [centre, angle, width]


## Which look the menus use: the "theme" setting (auto / light / carbon), auto following the device.
static func is_dark() -> bool:
	match str(Save.setting("theme", "auto")):
		"light":
			return false
		"dark":
			return true
	# the same reading of the device as the night circuits, so menus and circuits switch together
	return Night.system_dark()


## Which layout the menus use (setting "menu_style": carbon / livery).
static func is_carbon() -> bool:
	return str(Save.setting("menu_style", "carbon")) != "livery"


## The first row and the row marks: the paint as it is, or the page's ink for a white or black car.
func row_col() -> Color:
	var c := Ui.button_fill()
	return c if c == Ui.accent or not carbon else Ui.button_on_page()


## Text on the page.
func fg() -> Color:
	return Color.WHITE if dark else INK


## Quiet text on the page.
func quiet() -> Color:
	return GREY if dark else Color("#666a72")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_carbon = Home.weave(dark)
	resized.connect(_build)
	_build.call_deferred()


static func _spaced(base: Font, px: float) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = base
	f.spacing_glyph = int(round(px))
	return f


## The carbon weave: diagonal twill, two carbon greys, tiled.
static func weave(on_dark: bool) -> ImageTexture:
	var n := 8
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var a := Color("#17191d") if on_dark else Color("#e6e5e1")
			var b := Color("#1f2227") if on_dark else Color("#dcdbd6")
			img.set_pixel(x, y, a if (x + y) % n < n / 2 else b)
	return ImageTexture.create_from_image(img)


func _label(text: String, font: Font, px: float, col: Color, parent: Control = self) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", int(round(px)))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var vp := size
	if vp.x <= 0.0:
		return
	_safe = Ui.safe_insets(get_viewport())
	# a phone column: the full width in portrait, centred and capped on wide screens
	# portrait (phones): one column, the hero above the list. Wide (desktop): hero left, list right.
	wide = vp.x > vp.y * 1.15
	var w := vp.x if not wide else minf(vp.x - 60.0, 1100.0)
	k = w / 412.0 if not wide else minf(vp.y / 600.0, w / 760.0)
	var top := maxf(_safe.x, 0.0) + 50.0 * k
	var bottom := maxf(_safe.y, 0.0) + 26.0 * k
	_col = Rect2((vp.x - w) / 2.0 + 22.0 * k, top, w - 44.0 * k, vp.y - top - bottom)
	if wide:
		_col = Rect2((vp.x - w) / 2.0, top, w, vp.y - top - bottom)
	# a light wind past the car, behind it (Guillaume, 2026-12-12)
	if carbon:
		_stripe = Stripe.new()
		add_child(_stripe)
	art = CarArt.new()
	art.home = self
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	var ink := fg()
	# title, tagline, credits
	var title := _label("SKIDIT", _spaced(_font_b, (8.0 if carbon else 2.0) * k), (64.0 if carbon else 76.0) * k, ink)
	title.position = _col.position + Vector2(0, -6.0 * k)
	var tag := _label("STEER  ·  SLIDE  ·  SCORE", _spaced(_font_m, (5.0 if carbon else 3.0) * k), (11.0 if carbon else 14.0) * k,
		(Color("#888888") if dark else Color("#666a72")) if carbon else ink)
	tag.position = _col.position + Vector2(2.0 * k, (74.0 if carbon else 88.0) * k)
	var cr := _label("%s CR" % Game._thousands(credits), _spaced(_font_b, 1.5 * k), 15.0 * k, ink)
	cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cr.size.x = 200.0 * k
	cr.position = Vector2(_col.end.x - cr.size.x, _col.position.y + 6.0 * k)
	# the list sits at the bottom; the hero (stripes and car) takes what is left above it
	var foot_h := 44.0 * k
	var room := _col.size.y - 120.0 * k - foot_h
	var gap := 0.0 if carbon else 8.0 * k
	var row_h: float
	var list_x := _col.position.x
	var list_w := _col.size.x
	if wide:
		row_h = minf((room - (rows.size() - 1) * gap) / rows.size(), (82.0 if carbon else 104.0) * k)
		list_x = _col.position.x + _col.size.x * 0.5
		list_w = _col.size.x * 0.5
	else:
		row_h = clampf((room - 150.0 * k) / rows.size(), 56.0 * k * 0.9, (82.0 if carbon else 104.0) * k)
	var list_h := rows.size() * row_h + (rows.size() - 1) * gap
	_list_top = _col.end.y - foot_h - 10.0 * k - list_h
	if wide:
		_hero = Rect2(_col.position.x, _col.position.y + 110.0 * k, _col.size.x * 0.46, _col.size.y - 110.0 * k - foot_h - 10.0 * k)
		_clip = Rect2(0, 0, _hero.end.x + 10.0 * k, vp.y)
	else:
		_hero = Rect2(_col.position.x, _col.position.y + 110.0 * k, _col.size.x, _list_top - _col.position.y - 110.0 * k)
		_clip = Rect2(0, 0, vp.x, _list_top - 14.0 * k)
	_place_car()
	if carbon:
		var hs := _hero_scale()
		# in the mock-up the stripe spans 572 px of a 412 screen
		_stripe.aim(_hero.get_center() + Vector2(0, 30.0 * hs), 150.0 * hs, CarShadow.HOME_ROT, 572.0 * k if not wide else _hero.size.x * 1.2, _clip)
	for i in rows.size():
		var r := Row.new()
		r.home = self
		r.index = i
		r.data = rows[i]
		r.position = Vector2(list_x, _list_top + i * (row_h + gap))
		r.size = Vector2(list_w, row_h)
		add_child(r)
		r.fill()
	# footer: tutorial, settings, and the build / update line
	var fy := _col.end.y - foot_h
	var fs := 12.0 * k if carbon else 15.0 * k
	var fcol := quiet() if carbon else fg()
	var items := [["TUTORIAL", "tutorial"], ["SETTINGS", "settings"]]
	var xs := [0.0, 0.5]
	for j in items.size():
		var b := _text_button(items[j][0], items[j][1], fs, fcol, 3.0 * k if carbon else 1.5 * k)
		b.position = Vector2(_col.position.x + _col.size.x * xs[j], fy)
		b.size = Vector2(_col.size.x * 0.33, foot_h)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT if j == 0 else HORIZONTAL_ALIGNMENT_CENTER
		if j == 1:
			b.position.x -= b.size.x / 2.0
	var vb := _text_button(build_text, build_act, (fs if build_hot else 11.0 * k), Ui.accent if build_hot else Color(fg(), 0.55), 0.5 * k)
	# only the room right of SETTINGS (Guillaume, 2026-12-19: a long note ran over it): a long
	# line breaks in two, the build on top and the note under it
	var v_room := _col.size.x * (1.0 - 0.5 - 0.33 / 2.0) - 8.0 * k
	var font_px := vb.get_theme_font_size("font_size")
	if vb.get_theme_font("font").get_string_size(build_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x > v_room:
		# "build b1425 · error 404 · retry" / "UPDATE TO BUILD 1430": two lines
		var cut := build_text.find(" · ")
		if cut > 0:
			vb.text = build_text.left(cut) + "\n" + build_text.substr(cut + 3)
		elif build_text.contains(" BUILD "):
			vb.text = build_text.replace(" BUILD ", "\nBUILD ")
	vb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vb.size = Vector2(v_room, foot_h)
	vb.size.y = maxf(foot_h, vb.get_combined_minimum_size().y)
	vb.position = Vector2(_col.end.x - v_room, fy + (foot_h - vb.size.y) / 2.0)
	vb.name = "Version"
	queue_redraw()


func _text_button(text: String, act: String, px: float, col: Color, spacing: float) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_override("font", _spaced(_font_m if carbon else _font_b, spacing))
	b.add_theme_font_size_override("font_size", int(round(px)))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, col)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0, 0, 0, 0)
	f.border_color = row_col()
	f.border_width_bottom = 2
	b.add_theme_stylebox_override("focus", f)
	b.pressed.connect(func(): picked.emit(act, null))
	add_child(b)
	return b


func _draw() -> void:
	var vp := size
	if carbon:
		draw_texture_rect(_carbon, Rect2(Vector2.ZERO, vp), true)
		# darker towards the bottom (lighter in the light palette)
		var e := Color(0, 0, 0, 0.55) if dark else Color(1, 1, 1, 0.5)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([Color(e, 0), Color(e, 0), e, e]))
	else:
		draw_rect(Rect2(Vector2.ZERO, vp), CREAM if not dark else PAGE_DARK)
	_draw_hero()
	# the light look's footer rule
	var fy := _col.end.y - 44.0 * k
	if not carbon:
		draw_rect(Rect2(_col.position.x, fy, _col.size.x, 3.0 * k), fg())
	else:
		draw_rect(Rect2(_col.position.x, fy, _col.size.x, 1.0), Color(fg(), 0.12 if dark else 0.18))


## A band across the screen, `h` thick, centred on `c`, turned by `deg`, with colours along its
## length (stops 0..1). Long enough to cross the whole screen.
func _band(c: Vector2, h: float, deg: float, stops: Array) -> void:
	var dir := Vector2.RIGHT.rotated(deg_to_rad(deg))
	var nrm := Vector2(-dir.y, dir.x)
	var half := size.length()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for s in stops:  # [t, color]
		var p: Vector2 = c + dir * lerpf(-half, half, s[0])
		pts.append(p - nrm * h / 2.0)
		cols.append(s[1])
	for i in range(stops.size() - 1, -1, -1):
		var p2: Vector2 = c + dir * lerpf(-half, half, stops[i][0])
		pts.append(p2 + nrm * h / 2.0)
		cols.append(stops[i][1])
	# stop above the list, so a stripe never runs behind the rows (solid stripes only)
	if stops.size() == 2 and stops[0][1] == stops[1][1]:
		var keep := PackedVector2Array([_clip.position, Vector2(_clip.end.x, _clip.position.y), _clip.end, Vector2(_clip.position.x, _clip.end.y)])
		for part in Geometry2D.intersect_polygons(pts, keep):
			draw_colored_polygon(part, stops[0][1])
		return
	# one quad per pair of stops (a single long polygon with collinear points does not triangulate)
	var n := stops.size()
	for i in n - 1:
		var j := 2 * n - 1 - i
		draw_polygon(PackedVector2Array([pts[i], pts[i + 1], pts[j - 1], pts[j]]), PackedColorArray([cols[i], cols[i + 1], cols[j - 1], cols[j]]))


## The mock-up's hero was 240 px tall: scale it to the v_room left above the list (a little past `k`).
func _hero_scale() -> float:
	if wide:
		return minf(k * 1.3, _hero.size.x / 330.0)
	return minf(k * 1.05, _hero.size.y / (240.0 if carbon else 300.0))


func _place_car() -> void:
	var s := _hero_scale()
	var hc := _hero.get_center()
	if carbon:
		_car_at = [hc, CarShadow.HOME_ROT, 120.0 * s]
	else:
		_car_at = [hc + Vector2(15.0 * s, -30.0 * s), deg_to_rad(-14.0), 118.0 * s]


## The car as it is drawn right now, for the garage's to carry on from.
func pose() -> Dictionary:
	return art.now() if art and not _car_at.is_empty() else {}


## The wind gusts, as the car drives off.
func gust() -> void:
	if _stripe:
		_stripe.gust()


func _draw_hero() -> void:
	var a := Garage.stripe_for(Garage.paint())
	# the stripes follow the hero box; the car sits on the main one
	var hc := _hero.get_center()
	var s := _hero_scale()
	if not carbon:  # Carbon's stripe is the Stripe the other screens share
		var bc := INK if not dark else CREAM
		_band(hc + Vector2(0, -30.0 * s), 130.0 * s, -14.0, [[0.0, bc], [1.0, bc]])
		_band(hc + Vector2(0, 56.0 * s), 26.0 * s, -14.0, [[0.0, a], [1.0, a]])
		_band(hc + Vector2(0, 82.0 * s), 10.0 * s, -14.0, [[0.0, a], [1.0, a]])


## Any other menu screen's page (Guillaume, 2026-12-08: "Make them coherent"): the main menu's page and
## palette behind the screen's column. Reads the same settings as the main menu.
class Backdrop:
	extends Control
	var carbon := true
	var dark := true
	var _tex: ImageTexture

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		carbon = Home.is_carbon()
		dark = Home.is_dark()
		_tex = Home.weave(dark)

	func _draw() -> void:
		var vp := size
		if carbon:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, vp), true)
			var e := Color(0, 0, 0, 0.55) if dark else Color(1, 1, 1, 0.5)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
				PackedColorArray([Color(e, 0), Color(e, 0), e, e]))
		else:
			draw_rect(Rect2(Vector2.ZERO, vp), Home.CREAM if not dark else Home.PAGE_DARK)


## The player's car on the stripe: its own canvas item, since the paint shader goes on whatever draws it.
class CarArt:
	extends Control
	var home: Home
	var _t := 0.0  # the way here from the garage, in step with the Stripe

	func _process(dt: float) -> void:
		if _t < 1.0:
			_t = minf(1.0, _t + minf(dt, 1.0 / 30.0) / Stripe.MOVE_S)
			queue_redraw()

	func now() -> Dictionary:
		var p := {"model": home.model, "at": home._car_at[0], "rot": home._car_at[1], "px": home._car_at[2] / Garage.SPRITE_M.y}
		if not home.from.is_empty():
			var u := pow(1.0 - _t, 3.0)
			for k in ["at", "rot", "px"]:
				p[k] = lerp(p[k], home.from[k], u)
		return p

	func _draw() -> void:
		if home._car_at.is_empty():
			return
		var p := now()
		Garage.draw_preview(self, p.at, p.px, home.model, home.paint, p.rot)


## One mode: a full-width row. Dark: a thin rule, a big outlined number, the title (accent when it is
## the first). Light: a carbon band, a white roundel with the number, an arrow; the first in the accent.
class Row:
	extends Button
	var home: Home
	var index := 0
	var data := {}

	func fill() -> void:
		flat = true
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		pressed.connect(func(): home.picked.emit(data.act, data.get("arg")))
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		var k := home.k
		var first := index == 0
		var carbon := home.carbon
		var a := home.row_col()
		var on_accent := Home.INK  # text on an accent band (light look)
		var row_ink := Color.WHITE if not home.dark else Home.INK  # text on a Livery row (dark rows on light, light rows on dark)
		var fg := home.fg()
		# the number
		var num := home._label(str(index + 1), home._font_b, (54.0 if carbon else 46.0) * k, Color(0, 0, 0, 0) if carbon else (Home.INK if not home.dark else Color.WHITE), self)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if carbon:
			num.add_theme_color_override("font_outline_color", a if first else Color(fg, 0.55))
			num.add_theme_constant_override("outline_size", maxi(2, int(round(3.0 * k))))
			num.position = Vector2(-4.0 * k, 0)
			num.size = Vector2(56.0 * k, size.y)
		else:
			var d := minf(70.0 * k, size.y - 16.0 * k)
			num.add_theme_font_size_override("font_size", int(round(d * 0.66)))
			num.position = Vector2(6.0 * k, (size.y - d) / 2.0)
			num.size = Vector2(d, d)
		var tx := (72.0 if carbon else 98.0) * k
		var title_col: Color
		if carbon:
			title_col = a if first else fg
		else:
			title_col = on_accent if first else row_ink
		var tl := home._label(str(data.title).to_upper(), Home._spaced(home._font_b, 2.0 * k if carbon else 0.5 * k), (24.0 if carbon else 27.0) * k, title_col, self)
		var sub_col := home.quiet() if carbon else (Color(on_accent, 0.8) if first else Color(row_ink, 0.7))
		var sl := home._label(str(data.sub), Home._spaced(home._font_m, 1.0 * k if carbon else 0.3 * k), (12.0 if carbon else 13.0) * k, sub_col, self)
		var th := tl.get_combined_minimum_size().y
		var sh := sl.get_combined_minimum_size().y
		var y0 := (size.y - th - sh) / 2.0
		tl.position = Vector2(tx, y0)
		sl.position = Vector2(tx, y0 + th)
		if str(data.get("medals", "")) != "":
			var m := Medals.drift(Tracks.by_id(data.medals), 14.0 * k)  # your best circuit's drift medals
			m.position = Vector2(tx + sl.get_combined_minimum_size().x + 10.0 * k, y0 + th + (sh - 14.0 * k) / 2.0)
			m.size = m.custom_minimum_size
			add_child(m)
		if not carbon:
			var ar := home._label("›", home._font_m, 30.0 * k, Color(on_accent, 0.5) if first else Color(row_ink, 0.5), self)
			ar.position = Vector2(size.x - 34.0 * k, (size.y - ar.get_combined_minimum_size().y) / 2.0)

	func _draw() -> void:
		var k := home.k
		var a := home.row_col()
		var lit := has_focus() or is_hovered()
		var fg := home.fg()
		if home.carbon:
			draw_rect(Rect2(0, 0, size.x, 1.0), Color(fg, 0.12 if home.dark else 0.18))
			if lit:
				draw_rect(Rect2(-8.0 * k, 1.0, size.x + 16.0 * k, size.y - 1.0), Color(fg, 0.05))
				draw_rect(Rect2(-14.0 * k, size.y * 0.2, 3.0 * k, size.y * 0.6), a)
		else:
			var bg := a if index == 0 else (Home.INK if not home.dark else Home.CREAM)
			if lit:
				bg = bg.lightened(0.08) if not home.dark else bg.darkened(0.06)
			draw_rect(Rect2(Vector2.ZERO, size), bg)
			var d := minf(70.0 * k, size.y - 16.0 * k)
			var c := Vector2(6.0 * k + d / 2.0, size.y / 2.0)
			# the roundel: a white disc ringed in ink (inverted on the dark page)
			draw_circle(c, d / 2.0, Home.INK if not home.dark else Home.CREAM)
			draw_circle(c, d / 2.0 - 5.0 * k, Color.WHITE if not home.dark else Home.INK)
