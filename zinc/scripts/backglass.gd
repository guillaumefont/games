class_name Backglass
extends Control
## The backbox at the top of the screen: the café awning, the name, and the score, painted in
## green straight onto the cream band like the café's sign (Guillaume, 2026-12-14: no digital
## display, it doesn't fit the look; he picked "painted, green on cream, balls as red tokens").
##
## The display animates like a real one (Guillaume, 2026-12-09): the score rolls up and
## punches on big awards with a "+points" tag, callouts slide in, big news flashes in
## inverse video with sparks, alerts shake, sub lines type on, and between games an
## attract loop plays (the name, high score, top scores, a scrolling marquee, touch to play).
## It stays inside the compact one-row backglass: nothing here changes its size.

const PIX := 3.0                  # size unit of the sparks and the typing caret

## Callouts that get the full show (flash, zoom, sparks, shimmer).
const BIG_NEWS := ["JACKPOT", "EXTRA BALL", "HAPPY HOUR", "SERVICE COMPRIS", "SKILL SHOT",
		"SHOOT AGAIN", "BALL SAVED"]
const ALERTS := ["TILT", "DANGER"]
const MARQUEE := "SERVE THE ORDERS  ·  LOCK THE CROISSANTS  ·  HAPPY HOUR ON THE RAMPS"
const MARQUEE_GEN := "SERVE THE ORDERS  ·  LOCK AT THE TILL  ·  HAPPY HOUR ON THE RAMPS"
const MARQUEE_OPEN := "SHOOT THE RAMPS  ·  RIDE THE LOOPS  ·  HIT THE BUMPERS"   # no saucer: no orders, no lock
const MARQUEE_SPEED := 200.0

const ENTER := 0.24           # a callout's way in
const LEAVE := 0.18           # and out
const POP_LIFE := 0.9         # the "+points" tag

var sim: Sim
var inset := 0.0             # the phone's notch / status bar: the awning grows over it
var demo := false             # the table plays itself behind the title
var high := 0
var highs: Array = []         # top scores, for the attract loop
var font: Font
var bold: FontVariation
var heavy: FontVariation
var _screen: Control          # the display's glass: clips what moves in and out
var _msg := {}                # text, sub, dur, age, style
var _queue: Array = []
var _shown := 0.0             # the rolling score
var _last_score := 0
var _punch := 0.0             # 1 right after a big award, then decays
var _pops: Array = []         # [points, age]
var _score_age := 99.0        # time since the score came back on the display
var _time := 0.0
var _attract_t := 0.0
signal pause_pressed


func _ready() -> void:
	font = load("res://fonts/Inter-Variable.ttf")
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 760}
	heavy = FontVariation.new()
	heavy.base_font = font
	heavy.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 900}
	heavy.spacing_glyph = 6
	mouse_filter = Control.MOUSE_FILTER_STOP
	_screen = Control.new()
	_screen.clip_contents = true
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_screen.draw.connect(_draw_screen)
	resized.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	_time += delta
	_attract_t += delta
	_score_age += delta
	if sim != null:
		if not demo:
			for m in sim.messages:
				_queue.append(_make_msg(m))
		sim.messages.clear()
		_roll(delta)
	if not _msg.is_empty():
		_msg.age += delta
		if _msg.age >= _msg.dur:
			_msg = {}
			_score_age = 0.0
	if _msg.is_empty() and not _queue.is_empty():
		_msg = _queue.pop_front()
		# don't let a backlog build up: newer news shortens the wait
		if _queue.size() > 2:
			_msg.dur = minf(_msg.dur, 0.8)
	for p in _pops:
		p[1] += delta
	_pops = _pops.filter(func(p): return p[1] < POP_LIFE)
	_punch = maxf(0.0, _punch - delta * 4.0)
	_layout()
	queue_redraw()
	_screen.queue_redraw()


## The score rolls up like reels: quick for small change, a visible count for big awards.
func _roll(delta: float) -> void:
	var target := sim.score
	if target < _last_score or demo or sim.state not in ["play", "bonus", "over"]:
		_shown = target
		_last_score = target
		_pops.clear()
		return
	var gain := target - _last_score
	if gain > 0:
		if gain >= 1000:
			if not _pops.is_empty() and _pops[-1][1] < 0.15:
				_pops[-1][0] += gain
			else:
				_pops.append([gain, 0.0])
		if gain >= 25000:
			_punch = 1.0
		_last_score = target
	if _shown < target:
		_shown = minf(target, _shown + maxf(37.0, (target - _shown) * minf(1.0, delta * 7.0)))


func _make_msg(m: Array) -> Dictionary:
	var t: String = m[0]
	var style := "normal"
	for b in BIG_NEWS:
		if t.begins_with(b):
			style = "big"
	if t in ALERTS:
		style = "alert"
	if t == "GAME OVER":
		style = "alert"
	return {"text": t, "sub": m[1], "dur": float(m[2]), "age": 0.0, "style": style}


func clear_messages() -> void:
	_msg = {}
	_queue.clear()
	_pops.clear()
	_attract_t = 0.0


func _gui_input(e: InputEvent) -> void:
	var p := Vector2(-1, -1)
	if e is InputEventScreenTouch and e.pressed:
		p = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		p = e.position
	if p.x >= 0 and pause_rect().grow(16).has_point(p):
		pause_pressed.emit()
		accept_event()


## The pause button, up in the top-right corner beside the notch (Guillaume, 2026-12-14: "put
## the pause icon further top in the corner ... the space between is devoted to the display").
func pause_rect() -> Rect2:
	var rr := _corner_r()
	var c := Vector2(size.x - CORNER_IN - rr, (AWNING + inset) * 0.5)
	return Rect2(c - Vector2(rr, rr), Vector2(rr, rr) * 2.0)


func _corner_r() -> float:
	return clampf((AWNING + inset) * 0.5 - 4.0, 10.0, 18.0)


const AWNING := 26.0
## the ZINC name and the pause button, in from the screen's edges (Guillaume, 2026-12-15:
## "can be brought closer to the middle slightly")
const CORNER_IN := 40.0
const BOARD_GAP := 16.0      # cream left between the score and the board
const NAME_W := 0.0           # no name on the left (Guillaume, 2026-12-14: everything in the panel)


func _display_rect() -> Rect2:
	var aw := AWNING + inset
	var x0 := 10.0 + NAME_W
	# up against the corner row and clear of the board below (Guillaume, 2026-12-15: "push it a
	# little bit higher, it's awkwardly close to the board"); the notch is already in `aw`
	return Rect2(x0, aw - 4, size.x - 2.0 * x0, size.y - aw - BOARD_GAP)


func _layout() -> void:
	if _screen == null:
		return
	var d := _display_rect().grow(-7)
	_screen.position = d.position
	_screen.size = d.size


## Compact (Guillaume, 2026-12-09: the table should take more of the screen): a thin awning,
## then one row with the name, the display and the pause button.
func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Stage.CREAM)
	# no awning stripes here (Guillaume, 2026-12-15): the awning is the board's decoration now
	# (spec.decor, Stage._decor), so it can change from one board to another
	# pause button and the name, up in the top corners beside the notch
	var pr := pause_rect()
	var rr := _corner_r()
	var k := rr / 21.0
	draw_circle(pr.get_center(), rr, Stage.GREEN)
	draw_rect(Rect2(pr.get_center() + Vector2(-7, -9) * k, Vector2(5, 18) * k), Stage.PAPER)
	draw_rect(Rect2(pr.get_center() + Vector2(2, -9) * k, Vector2(5, 18) * k), Stage.PAPER)
	var fs := int(rr * 1.25)
	var tw := heavy.get_string_size("ZINC", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tag := StyleBoxFlat.new()
	tag.bg_color = Stage.CREAM
	tag.set_corner_radius_all(int(rr))
	var nc := Vector2(CORNER_IN + tw * 0.5 + rr * 0.6, pr.get_center().y)
	draw_style_box(tag, Rect2(nc - Vector2(tw * 0.5 + rr * 0.6, rr), Vector2(tw + rr * 1.2, rr * 2.0)))
	draw_string(heavy, Vector2(nc.x - tw * 0.5, nc.y + fs * 0.36), "ZINC", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Stage.GREEN)
	# no frame: the score is painted on the band itself (_draw_screen)


# ---------------------------------------------------------------- the glass

func _big() -> int:
	return int(clampf(_screen.size.y * 0.64, 20, 72))


func _small() -> int:
	return int(clampf(_screen.size.y * 0.2, 11, 24))


func _draw_screen() -> void:
	var s := _screen
	var r := Rect2(Vector2.ZERO, s.size)
	if not _msg.is_empty():
		_draw_msg(r)
	elif sim != null and sim.state in ["play", "bonus"] and not demo:
		_draw_score(r, _status_line())
	elif sim != null and sim.state == "over" and not demo:
		_draw_score(r, "GAME OVER" if fmod(_time, 1.6) < 1.1 else "")
	else:
		_draw_attract(r)


## The score with its status line; it rises back in after a callout, punches on a big
## award, and each award floats up as a "+points" tag on the right.
func _draw_score(r: Rect2, status: String) -> void:
	var big := _big()
	var small := _small()
	var cx := r.get_center().x
	var k := _ease_out(clampf(_score_age / 0.22, 0, 1))
	var dy := (1.0 - k) * r.size.y
	var sc := 1.0 + 0.14 * _punch * _punch
	var col := Stage.GREEN.lerp(Stage.RED, _punch)
	_line(Sim._fmt(int(_shown)), cx, r.size.y * 0.5 + big * 0.18 + dy, big, heavy, col, sc)
	_draw_balls(r, dy)
	if status != "":
		_marquee_line(status, r, r.size.y * 0.88 + dy, small, bold)
	for p in _pops:
		var a: float = p[1] / POP_LIFE
		var t := "+" + Sim._fmt(p[0])
		var tw := bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		var y := r.size.y * 0.34 - a * r.size.y * 0.3
		var c := Color(Stage.RED, 1.0 - a * a)
		_screen.draw_string(bold, Vector2(r.end.x - tw - 6, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, small, c)


## The balls of the game as red tokens on the left, with BALL under them (Guillaume,
## 2026-12-14): the ball in play solid, the ones still to come pale, played ones an empty ring,
## an extra ball one more token (green-edged).
func _draw_balls(r: Rect2, dy: float) -> void:
	var rad := clampf(r.size.y * 0.13, 5.0, 11.0)
	var n := Sim.BALLS_PER_GAME + sim.extra_balls
	var gap := rad * 2.6
	var x0 := 8.0 + rad
	var y := r.size.y * 0.42 + dy
	for i in n:
		var c := Vector2(x0 + i * gap, y)
		if i + 1 == sim.ball_no:
			_screen.draw_circle(c, rad, Stage.RED)
		elif i + 1 > sim.ball_no:
			_screen.draw_circle(c, rad, Color(Stage.RED, 0.4))
			_screen.draw_arc(c, rad - 0.75, 0, TAU, 24, Stage.RED, 1.5, true)
		else:
			_screen.draw_arc(c, rad - 0.75, 0, TAU, 24, Color(Stage.RED, 0.45), 1.5, true)
		if i >= Sim.BALLS_PER_GAME:
			_screen.draw_arc(c, rad + 1.5, 0, TAU, 24, Stage.GREEN, 1.5, true)
	var fs := int(clampf(r.size.y * 0.17, 10, 16))
	var lw := (n - 1) * gap
	var tw := bold.get_string_size("BALL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_screen.draw_string(bold, Vector2(x0 + lw * 0.5 - tw * 0.5, y + rad + fs + 2), "BALL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Stage.RED)


## A line that fits, or scrolls by when it doesn't.
func _marquee_line(t: String, r: Rect2, y: float, fs: int, f: Font) -> void:
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw <= r.size.x - 8:
		_line(t, r.get_center().x, y, fs, f, Stage.GREEN)
		return
	var loop := t + "     "
	var lw := f.get_string_size(loop, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := -fmod(_time * 60.0, lw)
	_screen.draw_string(f, Vector2(x, y), loop + loop, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Stage.GREEN)


func _draw_msg(r: Rect2) -> void:
	var s := _screen
	var m := _msg
	var a: float = m.age
	var cx := r.get_center().x
	var big := _big()
	var small := _small()
	var t: String = m.text
	var sub: String = m.sub
	var fs := big
	while fs > 16 and heavy.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 16:
		fs -= 2
	var y_t := r.size.y * 0.5 + fs * 0.36 if sub == "" else r.size.y * 0.47
	var y_s := r.size.y * 0.86
	# way out: everything slides up off the glass
	var out := clampf((a - (m.dur - LEAVE)) / LEAVE, 0, 1)
	var oy := -_ease_in(out) * r.size.y
	var ink := Stage.GREEN
	var shift := Vector2.ZERO
	var sc := 1.0
	var chars := Callable()
	match m.style:
		"big":
			# the paint flashes red and green, the title zooms in, confetti flies, then a
			# shimmer runs over it (no lit panel to invert any more)
			if a < 0.5 and int(a / 0.1) % 2 == 0:
				ink = Stage.RED
			sc = 1.0 + 0.7 * (1.0 - _ease_out(clampf(a / 0.32, 0, 1)))
			_sparks(r, a)
			if a > 0.5:
				var sweep := fmod(a - 0.5, 1.1) / 0.8
				chars = func(i: int, n: int) -> Array:
					var d := absf(float(i) / maxf(1, n - 1) - (sweep * 1.4 - 0.2))
					return [-maxf(0, 1.0 - d * 5.0) * 3.0, Stage.GREEN.lerp(Stage.RED, maxf(0, 1.0 - d * 4.0))]
		"alert":
			if int(a / 0.18) % 2 == 1 and a < m.dur - 0.4:
				ink = Color(Stage.GREEN, 0.25)
			shift.x = sin(a * 60.0) * 4.0 * maxf(0, 1.0 - a * 1.5)
		_:
			# slides in from the right, the letters landing one after the other
			var k := clampf(a / ENTER, 0, 1)
			shift.x = (1.0 - _ease_out_back(k)) * r.size.x
			if a < ENTER + 0.3:
				chars = func(i: int, n: int) -> Array:
					var li := clampf((a - float(i) * 0.02) / 0.18, 0, 1)
					return [-(1.0 - _ease_out(li)) * 8.0 * float(li > 0), Stage.GREEN]
	var y0 := y_t + oy + shift.y
	if chars.is_valid():
		_line_chars(t, cx + shift.x, y0, fs, heavy, chars)
	else:
		_line(t, cx + shift.x, y0, fs, heavy, ink, sc)
	if sub != "":
		# the sub line types on
		var n := clampi(int((a - 0.15) * 40.0), 0, sub.length())
		var shown := sub.substr(0, n)
		var full := bold.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		var x := cx - full * 0.5 + shift.x
		s.draw_string(bold, Vector2(x, y_s + oy), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, small, ink)
		if n < sub.length() and n > 0:
			var cw := bold.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
			s.draw_rect(Rect2(x + cw + 1, y_s + oy - small * 0.75, PIX * 2, small * 0.8), Stage.RED)


## Confetti bursting out from the middle, red and green.
func _sparks(r: Rect2, a: float) -> void:
	if a > 0.9:
		return
	var c := r.get_center()
	var alpha := 1.0 - a / 0.9
	for i in 22:
		var ang := float(i) / 22.0 * TAU + float(i % 3) * 0.3
		var sp := 260.0 + float((i * 37) % 5) * 60.0
		var p := c + Vector2(cos(ang) * sp, sin(ang) * sp * 0.45) * a
		var col := Stage.RED if i % 2 == 0 else Stage.GREEN
		_screen.draw_circle(p, PIX * (1.0 + float(i % 3) * 0.4), Color(col, alpha))


# ---------------------------------------------------------------- attract loop

## Between games: the name with a steaming cup, the high score counting up, the top
## scores, a marquee of what to shoot for, and touch to play. A scan bar wipes each in.
func _draw_attract(r: Rect2) -> void:
	var scenes := ["logo", "high", "marquee", "touch"]
	if highs.size() > 1:
		scenes.insert(2, "top")
	var lens := {"logo": 3.0, "high": 2.6, "top": 0.9 * mini(highs.size(), 5) + 0.6, "marquee": 0.0, "touch": 2.8}
	var mw := heavy.get_string_size(_marquee(), HORIZONTAL_ALIGNMENT_LEFT, -1, _big()).x
	lens.marquee = (mw + r.size.x) / MARQUEE_SPEED
	var total := 0.0
	for n in scenes:
		total += lens[n]
	var t := fmod(_attract_t, total)
	var scene: String = scenes[0]
	for n in scenes:
		if t < lens[n]:
			scene = n
			break
		t -= lens[n]
	var cx := r.get_center().x
	var big := _big()
	var small := _small()
	match scene:
		"logo":
			# the letters drop in, then (on a café board) a cup steams beside them
			var word := "ZINC"
			var cup := sim == null or Looks.of(sim.table.spec).is_empty()
			_line_chars(word, cx - (26 if cup else 0), r.size.y * 0.5 + big * 0.36, big + 6, heavy, func(i: int, _n: int) -> Array:
				var k := clampf((t - 0.1 - i * 0.12) / 0.35, 0, 1)
				return [-(1.0 - _ease_out_bounce(k)) * r.size.y, Stage.GREEN])
			var ww := heavy.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, big + 6).x
			if cup:
				_cup(Vector2(cx - 26 + ww * 0.5 + 34, r.size.y * 0.62), clampf((t - 0.7) / 0.3, 0, 1))
		"high":
			var k := _ease_out(clampf((t - 0.25) / 0.9, 0, 1))
			_line("HIGH SCORE", cx, r.size.y * 0.3, small, bold, Stage.GREEN)
			_line(Sim._fmt(int(high * k)), cx, r.size.y * 0.5 + big * 0.42, big, heavy, Stage.RED if k >= 1.0 and fmod(t, 0.3) < 0.15 else Stage.GREEN)
		"top":
			# the top scores roll by one under the other
			var i := mini(int(t / 0.9), mini(highs.size(), 5) - 1)
			var f := clampf((t - i * 0.9) / 0.2, 0, 1)
			var y := r.size.y * 0.5 + big * 0.42
			_line("TOP SCORES", cx, r.size.y * 0.3, small, bold, Stage.GREEN)
			for j in [i - 1, i]:
				if j < 0:
					continue
				var yy: float = y + (j - i + 1.0 - _ease_out(f)) * r.size.y
				_line("%d.  %s" % [j + 1, Sim._fmt(int(highs[j]))], cx, yy, big - 6, heavy, Stage.GREEN)
		"marquee":
			var x := r.size.x - t * MARQUEE_SPEED
			_screen.draw_string(heavy, Vector2(x, r.size.y * 0.5 + big * 0.36), _marquee(), HORIZONTAL_ALIGNMENT_LEFT, -1, big, Stage.GREEN)
		"touch":
			var on := fmod(t, 0.7) < 0.5
			_line("TOUCH TO PLAY", cx, r.size.y * 0.5 + big * 0.3, big - 4, heavy, Stage.GREEN if on else Color(Stage.GREEN, 0.3))
			var tw := heavy.get_string_size("TOUCH TO PLAY", HORIZONTAL_ALIGNMENT_LEFT, -1, big - 4).x
			for side in [-1, 1]:
				for c in 2:
					var ph := fmod(t * 2.0 + c * 0.5, 1.0)
					var px: float = cx + side * (tw * 0.5 + 34 - ph * 18)
					_chevron(Vector2(px, r.size.y * 0.5), -side, Color(Stage.GREEN, 1.0 - ph))
	# the scan bar wipes the new scene in
	if t < 0.3:
		var wx := _ease_out(t / 0.3) * (r.size.x + 12)
		_screen.draw_rect(Rect2(wx, 0, r.size.x, r.size.y), Stage.CREAM)
		_screen.draw_rect(Rect2(wx - PIX * 3, 0, PIX * 3, r.size.y), Stage.RED)


## A café cup in amber, steam waving above it once it has appeared.
func _cup(p: Vector2, k: float) -> void:
	if k <= 0.0:
		return
	var s := _screen
	var c := Color(Stage.GREEN, k)
	var w := 30.0
	s.draw_rect(Rect2(p.x - w * 0.5, p.y - 14, w, 16), c)
	s.draw_circle(Vector2(p.x, p.y + 2), w * 0.5, c, true)
	s.draw_rect(Rect2(p.x - w * 0.5, p.y - 14, w, 6), c)
	s.draw_arc(Vector2(p.x + w * 0.5 + 2, p.y - 4), 6, -PI * 0.5, PI * 0.5, 8, c, 3.0)
	s.draw_rect(Rect2(p.x - w * 0.8, p.y + 15, w * 1.6, 3), c)
	for i in 3:
		var pts := PackedVector2Array()
		for j in 8:
			var yy := p.y - 20 - j * 3.0
			var xx := p.x - 9 + i * 9 + sin(_time * 5.0 + j * 0.7 + i) * 3.0
			pts.append(Vector2(xx, yy))
		s.draw_polyline(pts, Color(Stage.GREEN, k * 0.7), 2.0)


func _chevron(p: Vector2, dir: int, c: Color) -> void:
	var h := 9.0
	_screen.draw_polyline(PackedVector2Array([p + Vector2(-dir * 5, -h), p + Vector2(dir * 5, 0), p + Vector2(-dir * 5, h)]), c, 4.0)


# ---------------------------------------------------------------- text helpers

## A centred line, optionally scaled about its middle.
func _line(t: String, cx: float, y: float, fs: int, f: Font, c: Color, sc := 1.0) -> void:
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if absf(sc - 1.0) < 0.001:
		_screen.draw_string(f, Vector2(cx - tw * 0.5, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		return
	var mid := Vector2(cx, y - fs * 0.36)
	_screen.draw_set_transform(mid, 0.0, Vector2(sc, sc))
	_screen.draw_string(f, Vector2(-tw * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	_screen.draw_set_transform_matrix(Transform2D.IDENTITY)


## A centred line drawn letter by letter: fx(i, n) gives each letter [dy, colour].
func _line_chars(t: String, cx: float, y: float, fs: int, f: Font, fx: Callable) -> void:
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := cx - tw * 0.5
	var n := t.length()
	for i in n:
		var ch := t[i]
		var v: Array = fx.call(i, n)
		_screen.draw_string(f, Vector2(x, y + v[0]), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, v[1])
		x = cx - tw * 0.5 + f.get_string_size(t.substr(0, i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


static func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - k, 3.0)


static func _ease_in(k: float) -> float:
	return k * k * k


static func _ease_out_back(k: float) -> float:
	var c := 1.7
	return 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)


static func _ease_out_bounce(k: float) -> float:
	if k < 1.0 / 2.75:
		return 7.5625 * k * k
	if k < 2.0 / 2.75:
		k -= 1.5 / 2.75
		return 7.5625 * k * k + 0.75
	if k < 2.5 / 2.75:
		k -= 2.25 / 2.75
		return 7.5625 * k * k + 0.9375
	k -= 2.625 / 2.75
	return 7.5625 * k * k + 0.984375


func _status_line() -> String:
	if sim.tilted:
		return "TILT"
	if sim.order >= 0:
		var o: Dictionary = sim.orders[sim.order]
		return "%s  %d/%d  %ds" % [o.name, mini(sim.order_count, o.goal), o.goal, ceili(sim.order_t)]
	if sim.multiball:
		return "HAPPY HOUR  JACKPOT " + Sim._fmt(sim.jackpot)
	if sim.ball_on_plunger() != null and sim.skill_lane >= 0:
		return "SKILL SHOT IS LIT" if sim.skill_sensor else "SKILL SHOT: LANE " + Looks.word(sim.table.spec)[sim.skill_lane]
	if sim.lock_lit:
		return "LOCK IS LIT AT THE TILL"
	if sim.extra_ball_lit:
		return "EXTRA BALL AT THE TILL"
	if sim.mult > 1:
		return "BONUS X%d" % sim.mult
	return ""      # the ball is shown as dots on the left (_draw_balls)


func _marquee() -> String:
	if sim == null or sim.table.spec.is_empty():
		return MARQUEE
	return MARQUEE_GEN if sim.table.has_scoop else MARQUEE_OPEN
