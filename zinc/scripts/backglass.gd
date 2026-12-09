class_name Backglass
extends Control
## The backbox at the top of the screen: the café awning, the name, and the score display
## (amber dots, like the dot-matrix displays of later café tables), drawn flat and clean.

const DISPLAY_BG := Color("1d211f")
const DOT := Color("ffb347")
const DOT_DIM := Color("ffb347", 0.16)

var sim: Sim
var inset := 0.0             # the phone's notch / status bar: the awning grows over it
var demo := false             # the table plays itself behind the title
var high := 0
var font: Font
var bold: FontVariation
var heavy: FontVariation
var _msg: Array = []          # current [text, sub, time left]
var _queue: Array = []
var _shown_score := 0
var _time := 0.0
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


func _process(delta: float) -> void:
	_time += delta
	if sim != null:
		if not demo:
			for m in sim.messages:
				_queue.append(m.duplicate())
		sim.messages.clear()
		# score rolls up like reels
		var target := sim.score
		if _shown_score > target:
			_shown_score = target
		elif _shown_score < target:
			_shown_score += maxi(1, int(ceil((target - _shown_score) * minf(1.0, delta * 12.0))))
	if not _msg.is_empty():
		_msg[2] -= delta
		if _msg[2] <= 0.0:
			_msg = []
	if _msg.is_empty() and not _queue.is_empty():
		_msg = _queue.pop_front()
		# don't let a backlog build up: newer news shortens the wait
		if _queue.size() > 2:
			_msg[2] = minf(_msg[2], 0.8)
	queue_redraw()


func clear_messages() -> void:
	_msg = []
	_queue.clear()


func _gui_input(e: InputEvent) -> void:
	var p := Vector2(-1, -1)
	if e is InputEventScreenTouch and e.pressed:
		p = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		p = e.position
	if p.x >= 0 and pause_rect().grow(16).has_point(p):
		pause_pressed.emit()
		accept_event()


func pause_rect() -> Rect2:
	var aw := AWNING + inset
	return Rect2(Vector2(size.x - 56, aw + (size.y - aw) * 0.5 - 22), Vector2(44, 44))


const AWNING := 26.0


## Compact (Guillaume, 2026-12-09: the table should take more of the screen): a thin awning,
## then one row with the name, the display and the pause button.
func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Stage.CREAM)
	var aw := AWNING + inset
	var stripe := w / 14.0
	for i in 14:
		var c := Stage.RED if i % 2 == 0 else Stage.PAPER
		draw_rect(Rect2(i * stripe, 0, stripe + 1, aw - stripe * 0.25), c)
		draw_circle(Vector2(i * stripe + stripe * 0.5, aw - stripe * 0.25), stripe * 0.5, c)
	var row := Rect2(0, aw, w, h - aw)
	var cy := row.get_center().y
	# name, and under it the ball or the café's line
	var tx := 16.0
	draw_string(heavy, Vector2(tx, cy + 6), "ZINC", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Stage.GREEN)
	var sub := "CAFÉ PINBALL"
	if sim != null and sim.state in ["play", "bonus"] and not demo:
		sub = "BALL %d / %d" % [sim.ball_no, Sim.BALLS_PER_GAME] + ("  +%d" % sim.extra_balls if sim.extra_balls > 0 else "")
	draw_string(bold, Vector2(tx + 2, cy + 28), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Stage.RED)
	# pause button
	var pr := pause_rect()
	draw_circle(pr.get_center(), 21, Stage.GREEN)
	draw_rect(Rect2(pr.get_center() + Vector2(-7, -9), Vector2(5, 18)), Stage.PAPER)
	draw_rect(Rect2(pr.get_center() + Vector2(2, -9), Vector2(5, 18)), Stage.PAPER)
	# the display, between the name and the button
	var x0 := tx + 150.0
	var d := Rect2(x0, row.position.y + 8, pr.position.x - 12 - x0, row.size.y - 16)
	draw_style_box(_panel(), d)
	_dmd(d.grow(-7))


func _panel() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = DISPLAY_BG
	sb.set_corner_radius_all(10)
	sb.border_color = Stage.ZINC
	sb.set_border_width_all(3)
	return sb


func _text_right(s: String, p: Vector2, fs: int, c: Color, f: Font) -> void:
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, p - Vector2(tw, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _text_center(s: String, cx: float, y: float, fs: int, c: Color, f: Font) -> void:
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(cx - tw * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## Amber text with a fine dot grid over it, so it reads as a dot-matrix display.
func _dmd(r: Rect2) -> void:
	var cx := r.get_center().x
	var big := int(clampf(r.size.y * 0.52, 20, 60))
	var small := int(clampf(r.size.y * 0.2, 11, 24))
	if not _msg.is_empty():
		var t: String = _msg[0]
		var s: String = _msg[1]
		var fs := big
		while fs > 16 and heavy.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 16:
			fs -= 2
		if s == "":
			_text_center(t, cx, r.position.y + r.size.y * 0.5 + fs * 0.36, fs, DOT, heavy)
		else:
			_text_center(t, cx, r.position.y + r.size.y * 0.47, fs, DOT, heavy)
			_text_center(s, cx, r.position.y + r.size.y * 0.86, small, DOT, bold)
	elif sim != null and sim.state in ["play", "bonus"] and not demo:
		_text_center(Sim._fmt(_shown_score), cx, r.position.y + r.size.y * 0.5 + big * 0.18, big, DOT, heavy)
		_text_center(_status_line(), cx, r.position.y + r.size.y * 0.88, small, DOT, bold)
	elif sim != null and sim.state == "over" and not demo:
		_text_center(Sim._fmt(sim.score), cx, r.position.y + r.size.y * 0.5 + big * 0.18, big, DOT, heavy)
		_text_center("GAME OVER", cx, r.position.y + r.size.y * 0.88, small, DOT, bold)
	else:
		var lines := ["HIGH SCORE", Sim._fmt(high), "TOUCH TO PLAY"]
		var t: String = lines[int(_time / 2.0) % lines.size()]
		_text_center(t, cx, r.position.y + r.size.y * 0.5 + big * 0.3, big, DOT, heavy)
	# the dot grid
	var step := 3.0
	var x := r.position.x
	while x < r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), DISPLAY_BG, 0.9)
		x += step
	var y := r.position.y
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), DISPLAY_BG, 0.9)
		y += step


func _status_line() -> String:
	if sim.tilted:
		return "TILT"
	if sim.order >= 0:
		var o: Dictionary = Sim.ORDERS[sim.order]
		return "%s  %d/%d  %ds" % [o.name, mini(sim.order_count, o.goal), o.goal, ceili(sim.order_t)]
	if sim.multiball:
		return "HAPPY HOUR  JACKPOT " + Sim._fmt(sim.jackpot)
	if sim.ball_on_plunger() != null and sim.skill_lane >= 0:
		return "SKILL SHOT: LANE " + Table.LANE_NAMES[sim.skill_lane]
	if sim.lock_lit:
		return "LOCK IS LIT AT THE TILL"
	if sim.extra_ball_lit:
		return "EXTRA BALL AT THE TILL"
	if sim.mult > 1:
		return "BONUS X%d" % sim.mult
	return "BALL %d" % sim.ball_no
