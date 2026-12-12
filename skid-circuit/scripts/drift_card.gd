class_name DriftCard
extends Control
## A mode on the Drift screen, in the main menu's own look (Guillaume, 2026-12-12: the plain list was
## "boring", then animated drift-mat cards were "too cheesy": "Take the graphics from the main menu
## instead with one or multiple cars"). The upper part is the main menu's hero: a fading accent band
## at -16 degrees with a thin line under it, carrying cars (Race: your car leading three rivals; Score
## Attack: your car alone, sideways in a slide). Under it, one row as on the main menu: a rule, an
## outlined number, the title and a quiet line. Only motion: the main menu's light wind (`Ui.Wind`).
## Lives inside the mode's button (`Hud.button`); ignores the mouse, the button takes the tap. Text
## is drawn here so `Hud._restyle` leaves it alone; each car is its own canvas item (paint shader).

const ANGLE := -16.0           # degrees, the main menu's stripe

var mode := "drift_race"       # "drift_race" (Race) or "drift" (Score Attack)
var number := 1
var title := ""
var line := ""                 # the quiet line under the title
var medals := -1               # Score Attack: medals of your best run (-1: none to show)
var font_b: Font
var font_m: Font

var _hero: _Hero
var _btn: Button
var _wind: Ui.Wind


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_btn = get_parent() as Button
	if _btn:
		for sig in ["mouse_entered", "mouse_exited", "focus_entered", "focus_exited"]:
			_btn.connect(sig, queue_redraw)
	_hero = _Hero.new()
	_hero.card = self
	add_child(_hero)
	var me := Garage.model_index()
	# each car: [model, paint, along (fraction of the width), lane (fraction of the band), extra yaw, scale]
	var cars: Array = []
	if mode == "drift_race":
		var paints: Array = []
		for c in [Color("#e8323c"), Color("#16c0b0"), Color("#2f7cf6"), Color("#ffc93c"), Color("#f1f3f6"), Color("#2a2d34")]:
			if paints.size() < 3 and Ui.contrast(c, Ui.accent) > 1.3:
				paints.append(c)
		var models: Array = []
		for id in ["dart", "wedge", "pickup", "proto", "muscle"]:
			var mi := _model(id)
			if models.size() < 3 and mi >= 0 and mi != me:
				models.append(mi)
		# a pack in echelon down the band, you at its head
		cars.append([models[2], paints[2], -0.36, -0.2, -0.05, 0.9])
		cars.append([models[1], paints[1], -0.15, 0.2, -0.1, 0.95])
		cars.append([models[0], paints[0], 0.06, -0.18, -0.16, 1.0])
		cars.append([me, Garage.paint(), 0.28, 0.12, -0.24, 1.05])
	else:
		cars.append([me, Garage.paint(), 0.04, 0.0, -0.5, 1.0])  # alone, sideways in a slide
	# a light wind past the cars, as on the main menu (Guillaume, 2026-12-12)
	_wind = Ui.Wind.new()
	_hero.add_child(_wind)
	for c in cars:
		var art := _CarArt.new()
		art.card = self
		art.spec = c
		_hero.add_child(art)


static func _model(id: String) -> int:
	for i in Garage.MODELS.size():
		if Garage.MODELS[i].id == id:
			return i
	return -1


## The main menu's scale: its mock-up was a 412-wide phone.
func k() -> float:
	return clampf(size.x / 380.0, 0.8, 1.9)


func row_h() -> float:
	return minf(size.y * 0.42, 82.0 * k())


func hero_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(size.x, size.y - row_h()))


func lit() -> bool:
	return _btn != null and (_btn.has_focus() or _btn.is_hovered())


func _draw() -> void:
	if font_b == null:
		return
	var kk := k()
	var fg := Ui.ink()
	var dark := Home.is_dark()
	var rh := row_h()
	var top := size.y - rh
	var a := Ui.accent
	# the row, as on the main menu: a rule above, a soft wash and an accent tick when it's the one you're on
	draw_rect(Rect2(0, top, size.x, 1.0), Color(fg, 0.12 if dark else 0.18))
	if lit():
		draw_rect(Rect2(0, top + 1.0, size.x, rh - 1.0), Color(fg, 0.05))
		draw_rect(Rect2(0, top + rh * 0.2, 3.0 * kk, rh * 0.6), a)
	var num_px := int(round(54.0 * kk))
	var asc := font_b.get_ascent(num_px)
	draw_string_outline(font_b, Vector2(14.0 * kk, top + (rh + asc * 0.75) / 2.0), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, num_px,
		maxi(2, int(round(3.0 * kk))), Ui.accent_mark() if lit() else Color(fg, 0.55))
	var tx := 76.0 * kk
	var tpx := int(round(24.0 * kk))
	var spx := int(round(12.0 * kk))
	var tf := Home._spaced(font_b, 2.0 * kk)
	var sf := Home._spaced(font_m, 1.0 * kk)
	var th := tf.get_height(tpx)
	var sh := sf.get_height(spx)
	var y0 := top + (rh - th - sh) / 2.0
	draw_string(tf, Vector2(tx, y0 + tf.get_ascent(tpx)), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, tpx, Ui.accent_on_page() if lit() else fg)
	var quiet := Color("#9a9da4") if dark else Color("#5d6169")
	var sy := y0 + th + sf.get_ascent(spx)
	draw_string(sf, Vector2(tx, sy), line, HORIZONTAL_ALIGNMENT_LEFT, size.x - tx - 20.0 * kk, spx, quiet)
	if medals >= 0:
		var mx := tx + sf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, spx).x + 12.0 * kk
		var r := 7.0 * kk
		for i in 3:
			var col: Color = [Color("#d08a4e"), Color("#d9dde3"), Color("#ffc93c")][i]
			var c := Vector2(mx + r + i * (r * 2.0 + 4.0 * kk), sy - sf.get_ascent(spx) * 0.4)
			if i < medals:
				draw_circle(c, r, col)
			draw_arc(c, r - 0.8 * kk, 0, TAU, 24, col.darkened(0.15), 1.6 * kk, true)


## The hero: the main menu's band and line, clipped to the card's upper part, cars on top.
class _Hero:
	extends Control
	var card: DriftCard

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		card.resized.connect(_fit)
		_fit()

	func _fit() -> void:
		var r := card.hero_rect()
		position = r.position
		size = r.size
		queue_redraw()
		for c in get_children():
			if c is Ui.Wind:
				c.fit(Rect2(Vector2.ZERO, size), centre(), band_h(), deg_to_rad(DriftCard.ANGLE))
				continue
			c.size = size
			c.queue_redraw()

	func band_h() -> float:
		return minf(size.y * 0.42, size.x * 0.24)

	func centre() -> Vector2:
		return Vector2(size.x * 0.5, size.y * 0.5)

	func _draw() -> void:
		var a := Ui.accent
		var c := centre()
		var dir := Vector2.RIGHT.rotated(deg_to_rad(DriftCard.ANGLE))
		var nrm := Vector2(-dir.y, dir.x)
		var half := size.x * 0.54
		var h := band_h()
		# the accent band: clear at both ends, full in the middle, as on the main menu
		var stops := [[-1.0, 0.0], [-0.45, 0.9], [0.3, 1.0], [1.0, 0.0]]
		for i in stops.size() - 1:
			var p0: Vector2 = c + dir * half * float(stops[i][0])
			var p1: Vector2 = c + dir * half * float(stops[i + 1][0])
			var c0 := Color(a, float(stops[i][1]))
			var c1 := Color(a, float(stops[i + 1][1]))
			draw_polygon(PackedVector2Array([p0 - nrm * h / 2.0, p1 - nrm * h / 2.0, p1 + nrm * h / 2.0, p0 + nrm * h / 2.0]),
				PackedColorArray([c0, c1, c1, c0]))
		# the thin line under it, brightest in the middle
		var lc := Color.WHITE if Home.is_dark() else Home.INK
		var lo := c + nrm * h * 0.58
		var lh := maxf(2.0, h * 0.027)
		for s in [-1.0, 1.0]:
			var e: Vector2 = lo + dir * half * s
			draw_polygon(PackedVector2Array([lo - nrm * lh / 2.0, e - nrm * lh / 2.0, e + nrm * lh / 2.0, lo + nrm * lh / 2.0]),
				PackedColorArray([Color(lc, 0.7), Color(lc, 0.0), Color(lc, 0.0), Color(lc, 0.7)]))


## One car on the band: its own canvas item, since the paint shader goes on whatever draws it.
class _CarArt:
	extends Control
	var card: DriftCard
	var spec: Array

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var hero := card._hero
		if hero == null or hero.size.y <= 0.0:
			return
		var ang := deg_to_rad(DriftCard.ANGLE)
		var dir := Vector2.RIGHT.rotated(ang)
		var nrm := Vector2(-dir.y, dir.x)
		var h := hero.band_h()
		var at: Vector2 = hero.centre() + dir * hero.size.x * float(spec[2]) + nrm * h * float(spec[3])
		var yaw: float = ang + float(spec[4])
		# as on the main menu the car is about as wide as 0.8 of the band; the pack's a little smaller
		var px: float = h * (0.8 if card.mode == "drift" else 0.5) * float(spec[5]) / Garage.SPRITE_M.y
		Garage._base = Transform2D(yaw, Vector2.ONE * px, 0.0, at)
		draw_set_transform_matrix(Garage._base)
		Garage.draw_car(self, spec[0], spec[1], 0.0, false, Vector2(-0.35, 0.55).rotated(-yaw) * 0.9)
		Garage._base = Transform2D.IDENTITY
		draw_set_transform_matrix(Garage._base)
