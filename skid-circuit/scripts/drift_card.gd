class_name DriftCard
extends Control
## A big mode card on the Drift screen (Guillaume, 2026-12-12, of the plain two-row list: "This menu
## is boring"). A slanted dark slab, like the menus' chips grown to half the screen, with a live drift
## scene in it: cars sliding round a little drift mat, leaving tyre marks and smoke. Race shows your
## car and three rivals chasing; Score Attack shows your car alone with its score and multiplier
## ticking up. Text is drawn here (not Labels) so the menus' light palette doesn't turn it to ink.
## Lives inside the mode's button (`Hud.button`), ignores the mouse, the button takes the tap.

const SLANT := 26.0            # px, the slab's slant (the chips' family)
const LAP := 6.5               # s for one lap of the mat
const SLIP_MAX := 0.8          # rad, the deepest drift angle drawn
const MARK_LIFE := 2.4         # s a tyre mark stays

var mode := "drift_race"       # "drift_race" (Race) or "drift" (Score Attack)
var title := ""
var line := ""                 # one short line under the title
var stat := ""                 # your record, bottom left
var medals := -1               # Score Attack: gold medals won (-1: none to show)
var font_title: Font
var font_text: Font

var _t := 0.0
var _path := PackedVector2Array()  # the mat's centre line, card space
var _cum := PackedFloat32Array()   # arc length at each point
var _len := 1.0
var _cars: Array = []              # {art, model, paint, phase, slip, pos, yaw, marks: [], speed_k}
var _smoke: Array = []             # {p, v, age, r}
var _score := 0.0
var _mult := 1
var _chain := 0.0
var _pop := []                     # {text, p, age}
var _btn: Button
var _over: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_btn = get_parent() as Button
	if _btn:
		for sig in ["mouse_entered", "mouse_exited", "button_down", "button_up", "focus_entered", "focus_exited"]:
			_btn.connect(sig, _refresh)
	var me := Garage.model_index()
	var paints := [Garage.paint()]
	var models := [me]
	if mode == "drift_race":
		var rivals := ["dart", "wedge", "pickup", "muscle"]
		for c in [Color("#e8323c"), Color("#16c0b0"), Color("#ffc93c"), Color("#2f7cf6"), Color("#f1f3f6")]:
			if paints.size() < 4 and Ui.contrast(c, paints[0]) > 1.4:
				paints.append(c)
		for id in rivals:
			var mi := _model(id)
			if models.size() < 4 and mi != me and mi >= 0:
				models.append(mi)
	var under := _Layer.new()
	under.card = self
	add_child(under)
	for i in models.size():
		var art := _CarArt.new()
		art.card = self
		art.index = i
		add_child(art)
		_cars.append({"art": art, "model": models[i], "paint": paints[i], "phase": -0.085 * i,
			"slip": 0.0, "pos": Vector2.ZERO, "yaw": 0.0, "marks": [], "speed_k": 1.0})
	_over = _Layer.new()
	_over.card = self
	_over.top = true
	add_child(_over)
	resized.connect(_build_path)
	_build_path()


func _refresh() -> void:
	queue_redraw()
	if _over:
		_over.queue_redraw()


static func _model(id: String) -> int:
	for i in Garage.MODELS.size():
		if Garage.MODELS[i].id == id:
			return i
	return -1


## Pixels per metre: the card's height is about 34 m of mat.
func px() -> float:
	return maxf(size.y, 120.0) / 30.0


## The mat: a closed loop that bulges in and out (r = 1 + e sin 3θ), so it bends both ways:
## long sweepers that flick into the next slide, as on a drift mat.
func _build_path() -> void:
	_path.clear()
	_cum.clear()
	var c := Vector2(size.x * 0.61, size.y * 0.61)
	var rx := size.x * 0.28
	var ry := size.y * 0.27
	var ph := 0.4 if mode == "drift_race" else 2.3
	var n := 360
	for i in n + 1:
		var a := TAU * i / n
		var r := 1.0 + 0.2 * sin(3.0 * a + ph)
		_path.append(c + Vector2(cos(a) * rx, sin(a) * ry) * r)
	_cum.append(0.0)
	for i in range(1, _path.size()):
		_cum.append(_cum[i - 1] + _path[i].distance_to(_path[i - 1]))
	_len = maxf(_cum[_cum.size() - 1], 1.0)
	for car in _cars:
		car.marks.clear()
	_smoke.clear()


## Position, heading and signed curvature (rad per px) at arc length `s`.
func _at(s: float) -> Array:
	s = fposmod(s, _len)
	var lo := 0
	var hi := _cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var f := (s - _cum[lo]) / maxf(_cum[hi] - _cum[lo], 0.001)
	var p := _path[lo].lerp(_path[hi], f)
	var d := (_path[hi] - _path[lo]).angle()
	var j := (lo + 6) % (_path.size() - 1)
	var k := (lo - 6 + _path.size() - 1) % (_path.size() - 1)
	var d2 := (_path[j + 1] - _path[j]).angle()
	var d1 := (_path[k + 1] - _path[k]).angle()
	var curv := wrapf(d2 - d1, -PI, PI) / maxf(_path[j].distance_to(_path[k]), 1.0)
	return [p, d, curv]


func _process(dt: float) -> void:
	if _path.size() < 3 or not is_visible_in_tree():
		return
	dt = minf(dt, 0.05)
	_t += dt
	var pxm := px()
	var speed := _len / LAP
	for i in _cars.size():
		var car: Dictionary = _cars[i]
		# rivals breathe a little faster or slower so the pack shuffles
		var s: float = _t * speed + car.phase * _len + (sin(_t * 0.7 + i * 1.9) * 0.03 * _len if i > 0 else 0.0)
		var at := _at(s)
		var target := clampf(at[2] * pxm * 9.0, -SLIP_MAX, SLIP_MAX)
		car.slip = lerpf(car.slip, target, 1.0 - exp(-dt * 3.2))  # the lag swings the tail on the flicks
		car.pos = at[0]
		car.yaw = at[1] + car.slip
		var amt := absf(car.slip)
		if amt > 0.22:
			for side in [-1.0, 1.0]:
				var w: Vector2 = car.pos + Vector2(-1.45, 0.78 * side).rotated(car.yaw) * pxm
				car.marks.append({"p": w, "side": side, "age": 0.0, "a": clampf((amt - 0.22) * 2.2, 0.0, 1.0)})
			if randf() < amt * 0.9:
				var back: Vector2 = car.pos + Vector2(-1.8, randf_range(-0.8, 0.8)).rotated(car.yaw) * pxm
				_smoke.append({"p": back, "v": Vector2(-14.0, randf_range(-8, 8)).rotated(car.yaw), "age": 0.0, "r": pxm * randf_range(0.7, 1.1)})
		else:
			car.marks.append({"p": Vector2.INF, "side": 0.0, "age": 0.0, "a": 0.0})  # a break in the line
		for m in car.marks:
			m.age += dt
		while not car.marks.is_empty() and car.marks[0].age > MARK_LIFE:
			car.marks.pop_front()
		car.art.queue_redraw()
	for p in _smoke:
		p.age += dt
		p.p += p.v * dt
		p.v *= 1.0 - dt * 1.5
		p.r += dt * px() * 2.2
	_smoke = _smoke.filter(func(p): return p.age < 1.3)
	if mode == "drift":
		_tick_score(dt)
	for ch in get_children():
		if ch is _Layer:
			ch.queue_redraw()


## Score Attack's little HUD: points while sliding, a multiplier that climbs as the slide is held,
## banked with a pop when the chain ends; the run starts again every two laps.
func _tick_score(dt: float) -> void:
	var slip: float = absf(_cars[0].slip)
	if fposmod(_t, LAP * 2.0) < dt:
		_score = 0.0
		_mult = 1
		_chain = 0.0
	if slip > 0.22:
		_chain += dt * 120.0 * slip
		_mult = mini(8, 1 + int(_chain / 90.0))
	elif _chain > 0.0:
		var bank := roundi(_chain * _mult / 10.0) * 10
		_score += bank
		if bank >= 50:
			_pop.append({"text": "+%d" % bank, "p": _cars[0].pos, "age": 0.0})
		_chain = 0.0
		_mult = 1
	for p in _pop:
		p.age += dt
	_pop = _pop.filter(func(p): return p.age < 1.1)


func _slab() -> PackedVector2Array:
	return Ui.slant(Rect2(Vector2.ZERO, size), SLANT)


func _draw() -> void:
	# the slab: night tarmac for Race, sun-baked dirt for Score Attack; the layers above are clipped to it
	var down := _btn != null and _btn.button_pressed
	draw_colored_polygon(_slab(), _ground().lightened(0.06) if down else _ground())


func _ground() -> Color:
	return Color("#1d2026") if mode == "drift_race" else Color("#2a2420")


## Under the cars: painted mat lines, the mat, tyre marks, smoke.
func _draw_under(ci: CanvasItem) -> void:
	var pxm := px()
	var step := pxm * 6.0
	var x := -size.y
	while x < size.x:
		ci.draw_line(Vector2(x, size.y), Vector2(x + size.y * 0.45, 0), Color(1, 1, 1, 0.025), 2.0)
		x += step
	_draw_mat(ci, pxm)
	_draw_marks(ci)
	for p in _smoke:
		var a: float = (1.0 - p.age / 1.3) * 0.22
		ci.draw_circle(p.p, p.r, Color(0.92, 0.92, 0.94, a))
		ci.draw_circle(p.p, p.r * 0.6, Color(0.95, 0.95, 0.97, a))


## Over the cars: a dark wash under the text, the text, the accent stripe.
func _draw_over(ci: CanvasItem) -> void:
	var g := _ground()
	var hot := _btn != null and (_btn.has_focus() or _btn.is_hovered())
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x * 0.62, 0), Vector2(size.x * 0.42, size.y), Vector2(0, size.y)]),
		PackedColorArray([Color(g, 0.92), Color(g, 0.0), Color(g, 0.0), Color(g, 0.92)]))
	_draw_text(ci)
	# the accent: a thick slanted stripe down the left edge, thicker on the one you're on
	var sw := 16.0 if hot else 9.0
	ci.draw_colored_polygon(PackedVector2Array([Vector2(SLANT, 0), Vector2(SLANT + sw, 0), Vector2(sw, size.y), Vector2(0, size.y)]), Ui.accent)
	if hot:
		ci.draw_polyline(_closed(_slab()), Color(Ui.accent, 0.9), 5.0, true)


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var out := p.duplicate()
	out.append(p[0])
	return out


## The mat: a wide band of tarmac (or packed dirt), white edge lines, kerbs on the tight bits.
func _draw_mat(ci: CanvasItem, pxm: float) -> void:
	var w := pxm * 8.0
	var road := Color("#3a3e46") if mode == "drift_race" else Color("#8a6b48")
	var loop := _path
	ci.draw_polyline(loop, Color(0, 0, 0, 0.25), w + pxm * 2.0, true)
	ci.draw_polyline(loop, road, w, true)
	# edge lines: offset copies of the centre line
	for side in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in loop.size():
			var a := loop[i]
			var b := loop[(i + 1) % (loop.size() - 1)]
			var nrm := (b - a).orthogonal().normalized()
			edge.append(a + nrm * side * (w * 0.5 - pxm * 0.35))
		ci.draw_polyline(edge, Color(1, 1, 1, 0.55 if mode == "drift_race" else 0.35), maxf(1.5, pxm * 0.22), true)
	# kerbs: red and white blocks on the inside of the tightest bends
	for i in range(0, loop.size() - 1, 4):
		var at := _at(_cum[i])
		var curv: float = at[2]
		if absf(curv) * pxm < 0.05:
			continue
		var a := loop[i]
		var nrm := Vector2.from_angle(at[1]).orthogonal() * signf(curv)
		var c := Color("#e8323c") if (i / 4) % 2 == 0 else Color(1, 1, 1, 0.9)
		ci.draw_line(a + nrm * (w * 0.5), a + nrm * (w * 0.5 + pxm * 0.9), c, pxm * 1.6)


func _draw_marks(ci: CanvasItem) -> void:
	for car in _cars:
		var m: Array = car.marks
		for side in [-1.0, 1.0]:
			var prev = null
			for k in m.size():
				var e: Dictionary = m[k]
				if e.side != side and e.side != 0.0:
					continue
				if e.side == 0.0:
					prev = null
					continue
				if prev != null:
					var fade: float = (1.0 - e.age / MARK_LIFE) * e.a
					ci.draw_line(prev, e.p, Color(0.05, 0.05, 0.06, 0.55 * fade), px() * 0.45, true)
				prev = e.p


func _draw_text(ci: CanvasItem) -> void:
	var pad := Vector2(SLANT + 34.0, 0)
	var big := clampi(int(size.y * 0.15), 34, 64)
	var ink := Color.WHITE
	var y := 18.0 + big
	ci.draw_string(font_title, Vector2(pad.x, y), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)
	if line != "":
		ci.draw_string(font_text, Vector2(pad.x + 4, y + 30), line, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.6, 18, Color(1, 1, 1, 0.82))
	# bottom left: your record, and the go chevrons on the right
	var by := size.y - 22.0
	var sx := pad.x - SLANT * 0.7
	if medals >= 0:
		for i in 3:
			var col: Color = [Color("#d08a4e"), Color("#d9dde3"), Color("#ffc93c")][i]
			ci.draw_circle(Vector2(sx + 10 + i * 26, by - 7), 9.0, col if i < medals else Color(col, 0.22))
		sx += 3 * 26 + 8
	if stat != "":
		ci.draw_string(font_text, Vector2(sx, by), stat, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.9))
	var cx := size.x - 40.0
	for i in 3:
		var o := cx - (2 - i) * 18.0 - SLANT * 0.3
		var a := 0.35 + 0.65 * clampf(sin(_t * 4.0 - i * 0.9) * 0.5 + 0.5, 0.0, 1.0)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(o, by - 22), Vector2(o + 10, by - 22), Vector2(o + 22, by - 8), Vector2(o + 10, by + 6), Vector2(o, by + 6), Vector2(o + 12, by - 8)]), Color(Ui.accent, a))
	if mode == "drift":
		_draw_score(ci, pad)


func _draw_score(ci: CanvasItem, pad: Vector2) -> void:
	var sc := Game._thousands(roundi(_score + _chain))
	var top := 18.0 + clampi(int(size.y * 0.15), 34, 64) + 62.0
	ci.draw_string(font_title, Vector2(pad.x + 2, top + 30), sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
	if _chain > 0.0:
		ci.draw_string(font_title, Vector2(pad.x + 4 + font_title.get_string_size(sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 12, top + 30), "x%d" % _mult, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Ui.accent)
	for p in _pop:
		var a: float = 1.0 - p.age / 1.1
		ci.draw_string(font_title, p.p + Vector2(-20, -30 - p.age * 40.0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Ui.accent, a))


## One car: its own canvas item, since the paint shader goes on whatever draws it.
class _CarArt:
	extends Control
	var card: DriftCard
	var index := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var car: Dictionary = card._cars[index]
		if car.pos == Vector2.ZERO:
			return
		var yaw: float = car.yaw
		Garage._base = Transform2D(yaw, Vector2.ONE * card.px(), 0.0, car.pos)
		draw_set_transform_matrix(Garage._base)
		Garage.draw_car(self, car.model, car.paint, 0.0, false, Vector2(0.35, 0.55).rotated(-yaw), false, true)
		Garage._base = Transform2D.IDENTITY
		draw_set_transform_matrix(Garage._base)


## A drawing layer of the card (under or over the cars), clipped to the slab like the cars.
class _Layer:
	extends Control
	var card: DriftCard
	var top := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if top:
			card._draw_over(self)
		else:
			card._draw_under(self)
