class_name Stripe
extends Control
## The menus' one stripe in the car's colour (`Garage.stripe_for`), with its thin line and its wind (Guillaume, 2026-12-24: "keep the stripes
## animated as well, but continuous from one screen to the other"). Every menu screen has its own Stripe
## node, but they share one state: a new screen's stripe starts where the last one was, streaks and all,
## and eases to its own place. On a screen with nothing to carry it thins away, and grows back from there.

const MOVE_S := 0.55

static var _now := {}  # where the stripe is: c (centre), h (thickness), tilt (radians), span (length before it has faded out), clip (the wind's room), col

var anchor: Control  # the circuit or car it runs behind, or null
var _to := {}  # where this screen wants it
var _from := {}
var _t := 0.0
var _wind: Ui.Wind


## A race begins: the next menu's stripe grows afresh.
static func forget() -> void:
	_now = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_from = _now.duplicate()
	_wind = Ui.Wind.new()
	add_child(_wind)
	_show()


## This screen's place for it.
func aim(c: Vector2, h: float, tilt: float, span: float, clip: Rect2) -> void:
	_to = {"c": c, "h": h, "tilt": tilt, "span": span, "clip": clip}


## The wind gusts (a new car or circuit flips in, or the car drives off).
func gust() -> void:
	Ui.Wind.rush = 1.0


func _process(dt: float) -> void:
	if is_instance_valid(anchor):
		var r := anchor.get_global_rect()
		r.position -= get_global_rect().position
		if r.size.y <= 0.0:
			return  # not laid out yet: the stripe waits where it was
		aim(r.get_center() + Vector2(0, r.size.y * 0.04), clampf(r.size.y * 0.62, 90.0, 300.0),
			deg_to_rad(-12.0), minf(size.x * 1.4, 1100.0), Rect2(Vector2.ZERO, size))
	elif _to.is_empty():
		if _from.is_empty():
			return
		_to = _from.duplicate()
		_to.erase("col")
		_to.h = 0.0
	if _from.is_empty():
		_from = _to.duplicate()
		_from.h = 0.0
	if not _from.has("col"):
		_from.col = Garage.stripe_for(Garage.paint())
	_t = minf(1.0, _t + minf(dt, 1.0 / 30.0) / MOVE_S)
	var u := 1.0 - pow(1.0 - _t, 3.0)
	var was := _now
	_now = {"col": (_from.col as Color).lerp(Garage.stripe_for(Garage.paint()), u)}
	for k in _to:
		if _to[k] is Rect2:
			_now[k] = Rect2(_from[k].position.lerp(_to[k].position, u), _from[k].size.lerp(_to[k].size, u))
		else:
			_now[k] = lerp(_from[k], _to[k], u)
	if _now != was:
		_show()


func _show() -> void:
	if _now.is_empty():
		_wind.visible = false
		return
	_wind.visible = _now.h > 1.0
	_wind.modulate.a = clampf(_now.h / 80.0, 0.0, 1.0)
	_wind.fit(_now.clip, _now.c, _now.h, _now.tilt, size.length() * 0.6)
	queue_redraw()


func _draw() -> void:
	if _now.is_empty() or _now.h < 1.0:
		return
	var a: Color = _now.col
	var h: float = _now.h
	var dir := Vector2.RIGHT.rotated(_now.tilt)
	var nrm := Vector2(-dir.y, dir.x)
	var half := size.length()
	var f: float = _now.span / (half * 2.0)
	var t0 := Color(a, 0.0)
	_band(dir, nrm, half, _now.c, h, [[0.0, t0], [0.5 - f * 0.5, t0], [0.5 - f * 0.1, Color(a, 0.9)], [0.5 + f * 0.1, a], [0.5 + f * 0.5, t0], [1.0, t0]])
	var lc := Ui.ink()
	var w0 := Color(lc, 0.0)
	_band(dir, nrm, half, _now.c + nrm * (h * 0.58), minf(h, maxf(3.0, h * 0.027)), [[0.0, w0], [0.5 - f * 0.5, w0], [0.5, Color(lc, 0.7)], [0.5 + f * 0.5, w0], [1.0, w0]])


func _band(dir: Vector2, nrm: Vector2, half: float, c: Vector2, h: float, stops: Array) -> void:
	for i in stops.size() - 1:
		var p0: Vector2 = c + dir * lerpf(-half, half, stops[i][0])
		var p1: Vector2 = c + dir * lerpf(-half, half, stops[i + 1][0])
		draw_polygon(PackedVector2Array([p0 - nrm * h / 2.0, p1 - nrm * h / 2.0, p1 + nrm * h / 2.0, p0 + nrm * h / 2.0]),
			PackedColorArray([stops[i][1], stops[i + 1][1], stops[i + 1][1], stops[i][1]]))
