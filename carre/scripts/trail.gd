class_name Trail
extends SubViewport
## The lines riders have left over the last couple of hundred metres, for looking back up at: a square of
## snow drawn by the graphics card and wrapped round like the dent map, which only knows the last few metres.
## Grey is untouched snow, darker is pressed in, lighter is thrown up. Red holds every line; green only the old
## ones, which stay to be seen close by, where the dent map has today's.

const N := 2048
const SPAN := 204.8
const PX := N / SPAN
const ZERO := 0.5
const RIBS := 15                  # behind a groomer
const EVERY := 8                  # frames

class Pen extends Node2D:
	var before := []              # [from, to, width, tone], the old lines
	var strokes := []             # and today's
	var wipes: Array[Rect2] = []
	var fresh := []               # [from, to, way across at each]: what a groomer has just been over
	func _draw() -> void:
		for w in wipes:
			draw_rect(w, Color(ZERO, ZERO, ZERO))
		for s in before:
			for ox: float in _over(s[0].x, s[1].x):
				for oy: float in _over(s[0].y, s[1].y):
					var o := Vector2(ox, oy)
					draw_line(s[0] + o, s[1] + o, Color(s[3], s[3], ZERO), s[2], true)
		for f in fresh:
			_groom(f)
		for s in strokes:
			# drawn again on the other side where it runs over the edge
			for ox: float in _over(s[0].x, s[1].x):
				for oy: float in _over(s[0].y, s[1].y):
					var o := Vector2(ox, oy)
					draw_line(s[0] + o, s[1] + o, Color(s[3], ZERO, ZERO), s[2], true)
	## Everything gone, and ribs along the groomer's way instead, kept in blue.
	func _groom(f: Array) -> void:
		var mid: Vector2 = (f[0] + f[1]) * 0.5 * PX
		var o := -(mid / N).floor() * N
		for ox: float in [0.0, float(N) if mid.x + o.x < 60.0 else (-float(N) if mid.x + o.x > N - 60.0 else 0.0)]:
			for oy: float in [0.0, float(N) if mid.y + o.y < 60.0 else (-float(N) if mid.y + o.y > N - 60.0 else 0.0)]:
				var by := o + Vector2(ox, oy)
				var a: Vector2 = f[0] * PX + by
				var b: Vector2 = f[1] * PX + by
				var u: Vector2 = f[2] * PX
				var v: Vector2 = f[3] * PX
				var h := Groomers.WIDE * 0.5
				draw_colored_polygon(PackedVector2Array([a - u * h, a + u * h, b + v * h, b - v * h]), Color(ZERO, ZERO, 0.62))
				for k in RIBS:
					var x := h * (2.0 * (k + 0.5) / RIBS - 1.0)
					draw_line(a + u * x, b + v * x, Color(ZERO, ZERO, 1.0), 1.35, true)
				if oy == 0.0 and mid.y + o.y >= 60.0 and mid.y + o.y <= N - 60.0:
					break
			if ox == 0.0 and mid.x + o.x >= 60.0 and mid.x + o.x <= N - 60.0:
				break
	func _over(a: float, b: float) -> Array:
		if minf(a, b) < 4.0:
			return [0.0, float(N)]
		return [0.0, -float(N)] if maxf(a, b) > N - 4.0 else [0.0]

var old: OldLines
var fresh: Groomers
var _pen := Pen.new()
var _last := {}                   # rider -> where their line has got to
var _mid := Vector2i(1 << 30, 0)
var _new := []
var _waits := 0                   # frames since it was last drawn
var _sent := false                # the pen holds something not yet on the picture


func _ready() -> void:
	size = Vector2i(N, N)
	disable_3d = true
	transparent_bg = false
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_pen)
	RenderingServer.frame_post_draw.connect(_drawn)
	wipe()


func wipe() -> void:
	_last.clear()
	_new.clear()
	_mid = Vector2i(1 << 30, 0)


## A rider's board has come to `here`.
func line(r: Rider, here: Vector2) -> void:
	var last: Vector2 = _last.get(r, here)
	var far := last.distance_to(here)
	if far > 0.7 or not _last.has(r):
		_last[r] = here
	if far <= 0.7:
		return
	if far > 4.0:
		return                    # they were in the air
	var a := last * PX
	var b := here * PX
	var slide := clampf(absf(r.askew()) / 0.5, 0.0, 1.0)
	var deep := smoothstep(0.10, 0.5, r.depth())
	var wrap_ := Vector2(floorf(b.x / N), floorf(b.y / N)) * N
	a -= wrap_
	b -= wrap_
	var out := (b - a).orthogonal().normalized() * -signf(r.side) * PX
	var wide := lerpf(0.28, 0.45, deep) + sin(minf(absf(r.askew()), PI * 0.5)) * 0.8
	if deep > 0.1 or slide > 0.2:
		_new.append([a - out * wide * 0.5, b - out * wide * 0.5, (wide + 0.35) * PX, ZERO + 0.10 + 0.14 * deep])
	# reaching back over the last piece, whose end this one's heap has just covered
	if r.kit != Rider.BOARD and slide < 0.4 and r.down <= 0.0:                # a pair of them
		var apart := (b - a).orthogonal().normalized() * Snow.SKIS_APART * PX
		for s: float in [-1.0, 1.0]:
			_new.append([a - (b - a) * 0.6 + apart * s, b + apart * s, wide * 0.55 * PX, ZERO - 0.11 - 0.24 * deep])
	else:
		_new.append([a - (b - a) * 0.6, b, wide * PX, ZERO - 0.10 - 0.24 * deep])


## Something heavy has slid from `a` to `b` (world x, z): wide and rough.
func scrape(a: Vector2, b: Vector2, wide: float, tone: float) -> void:
	if _new.size() > 400 or absf(b.x * PX - _mid.x) > N * 0.46 or absf(b.y * PX - _mid.y) > N * 0.46:
		return
	var wrap_ := (b * PX / N).floor() * N
	_new.append([a * PX - wrap_, b * PX - wrap_, wide * PX, ZERO + tone])


## A groomer has done one more piece (`Groomers._groomed`).
func groom(one: Array) -> void:
	var b: Vector2 = one[1] * PX
	if absf(b.x - _mid.x) < N * 0.48 and absf(b.y - _mid.y) < N * 0.48:
		_pen.fresh.append(one)


func draw_new(at: Vector2) -> void:
	var c := Vector2i(floori(at.x * PX), floori(at.y * PX))
	if absi(c.x - _mid.x) > N / 2 or absi(c.y - _mid.y) > N / 2:
		_pen.wipes = [Rect2(0, 0, N, N)]
		_pen.strokes.clear()
		_pen.before.clear()
		_pen.fresh.clear()
		_mid = c
		_before(Rect2(Vector2(c) / PX - Vector2.ONE * SPAN * 0.5, Vector2.ONE * SPAN))
	else:
		# what comes in at one side is where the other side went out
		if absi(c.x - _mid.x) >= 8:
			_strip(true, _mid.x, c.x)
			_mid.x = c.x
		if absi(c.y - _mid.y) >= 8:
			_strip(false, _mid.y, c.y)
			_mid.y = c.y
	# drawing on it costs a phone the whole square, read and written back, however short the line: so not every frame.
	# (Close by, where it would be missed, the dent map has the line already.)
	_waits += 1
	if (_new.is_empty() and _pen.wipes.is_empty() and _pen.fresh.is_empty()) or (_waits < EVERY and _pen.wipes.size() < 2 * EVERY and _new.size() < 200):
		return
	_waits = 0
	_pen.strokes.append_array(_new)
	_new.clear()
	_sent = true
	_pen.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _drawn() -> void:
	if _sent:
		_sent = false
		_pen.wipes.clear()
		_pen.strokes.clear()
		_pen.before.clear()
		_pen.fresh.clear()
		_pen.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_DISABLED


func _strip(across: bool, was: int, now: int) -> void:
	var a := mini(was, now) + (N / 2 if now > was else -N / 2)
	var n := absi(now - was)
	var p := posmod(a, N)
	var lo := Vector2(_mid) / PX - Vector2.ONE * SPAN * 0.5
	_before(Rect2(a / PX, lo.y, n / PX, SPAN) if across else Rect2(lo.x, a / PX, SPAN, n / PX))
	for r in [[p, mini(n, N - p)], [0, n - (N - p)]]:
		if r[1] > 0:
			_pen.wipes.append(Rect2(r[0], 0, r[1], N) if across else Rect2(0, r[0], N, r[1]))


## The old lines in a piece of the mountain that has just come into the picture.
func _before(box: Rect2) -> void:
	if fresh and not fresh.fresh.is_empty():
		_pen.fresh.append_array(fresh.reveal(box))
	if old == null:
		return
	old.reveal(box, func(a: Vector2, b: Vector2, wide: float, tone: float) -> void:
		var wrap_ := (b * PX / N).floor() * N
		_pen.before.append([a * PX - wrap_, b * PX - wrap_, wide * PX, ZERO + tone]))
