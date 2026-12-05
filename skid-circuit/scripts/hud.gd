class_name Hud
extends CanvasLayer
## Everything drawn over the race: position, lap, times, the standings board, the speed and
## drift meter, the minimap, banners, the touch steering wheel; and the screens (menus, results).
## Built in code; the game connects to `action` to hear button presses.

signal action(name: String, arg: Variant)

const HOT := Color("#ff6b35")
const GOLD := Color("#ffc542")
const COOL := Color("#6ad1ff")
const CARD := Color(0.086, 0.094, 0.114, 0.78)

var font_bold: Font = preload("res://fonts/ChakraPetch-Bold.ttf")
var font_med: Font = preload("res://fonts/ChakraPetch-Medium.ttf")

var root: Control
var race_ui: Control
var screen: Control  # the current menu / result screen, or null
var pos_l: Label
var lap_l: Label
var time_l: Label
var sub_l: Label
var speed_l: Label
var drift_l: Label
var drift_bar: ColorRect
var rev_bar: ColorRect
var board: VBoxContainer
var banner: Label
var banner_sub: Label
var banner_t := 0.0
var minimap: Minimap
var wheel: TouchWheel
var pause_btn: Button
var draft_l: Label
var touch_mode := false
var time_card: Control
var board_card: Control
var speed_card: Control
var banner_box: Control
var coach_card: PanelContainer
var coach_step: Label
var coach_title: Label
var coach_text: Label
var _board_t := 0.0


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	_build_race_ui()


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_med
	t.default_font_size = 20
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color(1, 1, 1, 0.1), "hover": Color(1, 1, 1, 0.18), "pressed": HOT.darkened(0.2),
			"focus": Color(1, 1, 1, 0.14), "disabled": Color(1, 1, 1, 0.04)}[st]
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		if st == "focus":
			sb.border_color = HOT
			sb.set_border_width_all(2)
		t.set_stylebox(st, "Button", sb)
	t.set_font("font", "Button", font_bold)
	t.set_font_size("font_size", "Button", 22)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	return t


func card(min_size := Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD
	sb.set_corner_radius_all(12)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = min_size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func label(text: String, size := 20, bold := false, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_bold if bold else font_med)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _stat(title: String) -> Label:
	var c := card(Vector2(96, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.add_child(label(title.to_upper(), 13, false, Color(1, 1, 1, 0.7)))
	var val := label("-", 34, true)
	v.add_child(val)
	c.add_child(v)
	return val


func _build_race_ui() -> void:
	race_ui = Control.new()
	race_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	race_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_ui.visible = false
	root.add_child(race_ui)
	# top left: position and lap
	var tl := HBoxContainer.new()
	tl.position = Vector2(16, 14)
	tl.add_theme_constant_override("separation", 10)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_ui.add_child(tl)
	pos_l = _stat("Pos")
	tl.add_child(pos_l.get_parent().get_parent())
	lap_l = _stat("Lap")
	tl.add_child(lap_l.get_parent().get_parent())
	# top centre: lap time
	var tc := card()
	tc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc.position = Vector2(-110, 14)
	tc.custom_minimum_size = Vector2(220, 0)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	time_l = label("0:00.00", 32, true)
	time_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_l = label("", 15, false, Color(1, 1, 1, 0.8))
	sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(time_l)
	tv.add_child(sub_l)
	tc.add_child(tv)
	race_ui.add_child(tc)
	time_card = tc
	# top right: standings
	var bc := card(Vector2(190, 0))
	bc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bc.position = Vector2(-206, 14)
	board = VBoxContainer.new()
	board.add_theme_constant_override("separation", 0)
	bc.add_child(board)
	race_ui.add_child(bc)
	board_card = bc
	# bottom left: speed, drift / boost
	var sc := card(Vector2(200, 0))
	sc.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sc.position = Vector2(16, -126)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	speed_l = label("0", 46, true)
	sv.add_child(speed_l)
	var rev_bg := ColorRect.new()
	rev_bg.color = Color(1, 1, 1, 0.15)
	rev_bg.custom_minimum_size = Vector2(170, 6)
	rev_bar = ColorRect.new()
	rev_bar.color = COOL
	rev_bar.size = Vector2(0, 6)
	rev_bg.add_child(rev_bar)
	sv.add_child(rev_bg)
	var dr := HBoxContainer.new()
	drift_l = label("DRIFT", 13, false, Color(1, 1, 1, 0.5))
	drift_l.custom_minimum_size = Vector2(96, 0)
	dr.add_child(drift_l)
	var dbg := ColorRect.new()
	dbg.color = Color(1, 1, 1, 0.15)
	dbg.custom_minimum_size = Vector2(70, 6)
	dbg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drift_bar = ColorRect.new()
	drift_bar.color = COOL
	drift_bar.size = Vector2(0, 6)
	dbg.add_child(drift_bar)
	dr.add_child(dbg)
	sv.add_child(dr)
	sc.add_child(sv)
	race_ui.add_child(sc)
	speed_card = sc
	draft_l = label("SLIPSTREAM", 18, true, COOL)
	draft_l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	draft_l.position = Vector2(-60, -150)
	draft_l.modulate.a = 0.0
	race_ui.add_child(draft_l)
	# minimap
	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.position = Vector2(-196, -166)
	minimap.size = Vector2(180, 150)
	race_ui.add_child(minimap)
	# banner
	var bn := VBoxContainer.new()
	bn.set_anchors_preset(Control.PRESET_CENTER)
	bn.position = Vector2(-400, -190)
	bn.custom_minimum_size = Vector2(800, 0)
	bn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner = label("", 72, true)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size", 10)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	banner_sub = label("", 22, false)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_constant_override("outline_size", 6)
	banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	bn.add_child(banner)
	bn.add_child(banner_sub)
	race_ui.add_child(bn)
	banner_box = bn
	# the tutorial's coach: what to do now
	coach_card = card()
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	coach_step = label("", 13, false, Hud.GOLD)
	coach_title = label("", 26, true)
	coach_text = label("", 17, false, Color(1, 1, 1, 0.85))
	coach_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l in [coach_step, coach_title, coach_text]:
		cv.add_child(l)
	coach_card.add_child(cv)
	coach_card.visible = false
	race_ui.add_child(coach_card)
	# touch: the steering wheel and a pause button
	wheel = TouchWheel.new()
	wheel.visible = false
	race_ui.add_child(wheel)
	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-70, 14)
	pause_btn.custom_minimum_size = Vector2(54, 50)
	pause_btn.focus_mode = Control.FOCUS_NONE
	var psb := StyleBoxFlat.new()
	psb.bg_color = CARD
	psb.set_corner_radius_all(12)
	pause_btn.add_theme_stylebox_override("normal", psb)
	pause_btn.add_theme_stylebox_override("hover", psb)
	pause_btn.visible = false
	pause_btn.pressed.connect(func(): action.emit("pause", null))
	race_ui.add_child(pause_btn)
	for c: Control in [tc, bc, sc, draft_l, minimap, bn, wheel, pause_btn, coach_card]:
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_layout)
	_layout()


## Places the race HUD for the screen's shape. Portrait (a phone held upright, the main way to
## play on a phone): the steering wheel sits at the bottom centre, speed and map either side.
func _layout() -> void:
	var v := get_viewport().get_visible_rect().size
	var portrait := v.y > v.x
	time_card.position = Vector2(v.x / 2.0 - 110.0, 14)
	board_card.position = Vector2(v.x - 206.0, 14)
	pause_btn.position = Vector2(v.x - 70.0, 14)
	banner_box.position = Vector2(v.x / 2.0 - 400.0, v.y * 0.3 - 60.0)
	var cw := minf(v.x - 32.0, 540.0)
	coach_card.custom_minimum_size = Vector2(cw, 0)
	coach_card.size = Vector2(cw, 0)
	coach_card.position = Vector2((v.x - cw) / 2.0, 100.0 if portrait else 96.0)
	if portrait:
		# the big wheel's rim across the bottom; speed and map sit just above it, in the corners
		var band := clampf(v.y * 0.13, 130.0, 190.0)
		wheel.fit(v.x, band, v.y)
		speed_card.position = Vector2(16, v.y - band - 112.0)
		minimap.size = Vector2(150, 130)
		minimap.position = Vector2(v.x - 166.0, v.y - band - 140.0)
		draft_l.position = Vector2(v.x / 2.0 - 60.0, v.y - band - 40.0)
		time_card.position.y = 92.0 if v.x < 560.0 else 14.0  # under pos / lap on a narrow screen
	else:
		# the wheel in the bottom right corner, under the thumb, clear of the car; the map moves up
		var band := 120.0
		wheel.fit(v.x, band, v.y)
		speed_card.position = Vector2(16, v.y - 126.0 - (band if touch_mode else 0.0))
		minimap.size = Vector2(180, 150)
		minimap.position = Vector2(v.x - 196.0, v.y - 166.0)
		draft_l.position = Vector2(v.x / 2.0 - 60.0, v.y - 150.0 - (band if touch_mode else 0.0))
	if touch_mode and not portrait:
		minimap.position = Vector2(v.x - 196.0, 80.0)
	wheel.queue_redraw()


func set_touch(on: bool) -> void:
	touch_mode = on
	_layout()
	wheel.visible = on
	pause_btn.visible = on


## The tutorial's instruction card; an empty title hides it.
func coach(title: String, text: String, n: int, total: int) -> void:
	coach_card.visible = title != ""
	if title == "":
		return
	coach_step.text = "TUTORIAL · STEP %d OF %d" % [n, total]
	coach_title.text = title
	coach_text.text = text


func flash(text: String, sub := "", dur := 1.2, small := false) -> void:
	banner.text = text
	banner_sub.text = sub
	banner.add_theme_font_size_override("font_size", 46 if small else 72)
	banner_t = dur


static func fmt(t: float) -> String:
	if t <= 0.0:
		return "-"
	var m := int(t / 60.0)
	return "%d:%05.2f" % [m, t - m * 60.0]


static func ordinal(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suf]


func update_race(race: Sim.Race, p: Sim.Car, order: Array, record: float, dt: float) -> void:
	var trial := race.mode == "trial"
	pos_l.get_parent().get_parent().visible = not trial
	board.get_parent().visible = not trial and not touch_mode
	pos_l.text = "%d/%d" % [p.place, race.cars.size()]
	lap_l.text = ("%d" % maxi(1, p.lap)) if trial else ("%d/%d" % [clampi(p.lap, 1, race.laps), race.laps])
	var cur := 0.0
	if race.time > 0.0 and p.lap > 0:
		cur = (p.finish_time if p.finished else race.time) - p.lap_start
	time_l.text = fmt(cur) if cur > 0.0 else "0:00.00"
	sub_l.text = "last %s · best %s%s" % [fmt(p.last_lap), fmt(p.best_lap), ("  · record %s" % fmt(record)) if record > 0.0 else ""]
	var kmh := absf(Sim.forward_speed(p)) * 3.6
	speed_l.text = "%d km/h" % roundi(kmh)
	rev_bar.size.x = 170.0 * minf(1.0, kmh / 200.0)
	var dfrac := (p.boost / p.boost_max) if p.boost > 0.0 else minf(1.0, p.drift)
	drift_bar.size.x = 70.0 * clampf(dfrac, 0.0, 1.0)
	drift_bar.color = GOLD if p.boost > 0.0 else COOL
	if p.boost > 0.0:
		drift_l.text = "BOOST"
	elif p.drift >= 1.0:
		drift_l.text = "SUPER"
	elif p.drift >= 0.45:
		drift_l.text = "BOOST READY"
	else:
		drift_l.text = "DRIFT"
	drift_l.add_theme_color_override("font_color", GOLD if p.boost > 0.0 else (Color.WHITE if p.drift > 0.05 else Color(1, 1, 1, 0.5)))
	draft_l.modulate.a = lerpf(draft_l.modulate.a, 1.0 if p.draft > 0.3 else 0.0, minf(1.0, dt * 6.0))
	_board_t -= dt
	if not trial and _board_t <= 0.0:
		_board_t = 0.25
		for c in board.get_children():
			c.queue_free()
		var lead: Sim.Car = order[0]
		for c in order:
			var row := HBoxContainer.new()
			var sw := ColorRect.new()
			sw.color = c.color
			sw.custom_minimum_size = Vector2(10, 10)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(sw)
			row.add_child(label("%d. %s" % [c.place, c.name], 16, c.is_player, HOT if c.is_player else Color.WHITE))
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)
			var gap := ""
			if c.finished:
				gap = "FIN"
			elif c != lead:
				var dl: int = (lead.lap * race.track.n + lead.idx) - (c.lap * race.track.n + c.idx)
				gap = "+%.1f" % (dl * race.track.ds / maxf(15.0, Vector2(c.vx, c.vy).length()))
			row.add_child(label(gap, 15, false, Color(1, 1, 1, 0.7)))
			board.add_child(row)
	if banner_t > 0.0:
		banner_t -= dt
	var a := clampf(banner_t / 0.2, 0.0, 1.0)
	banner.modulate.a = a
	banner_sub.modulate.a = a
	minimap.race = race
	minimap.queue_redraw()


# ---------------------------------------------------------------------------------------
# Screens

func clear_screen() -> void:
	if screen:
		screen.queue_free()
	screen = null


## A centred panel on a dimmed backdrop; returns the VBox to fill.
func open_screen(title: String, subtitle := "", width := 640.0) -> VBoxContainer:
	clear_screen()
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.086, 0.094, 0.114, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(cc)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(width + 40, 0)
	var vp_h := get_viewport().get_visible_rect().size.y
	var panel := card(Vector2(width, 0))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	if title != "":
		var tl := label(title, 44, true)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tl)
	if subtitle != "":
		var st := label(subtitle, 18, false, Color(1, 1, 1, 0.75))
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(st)
	sc.add_child(panel)
	cc.add_child(sc)
	root.add_child(screen)
	# fit tall content on short screens: scroll inside the panel
	sc.custom_minimum_size.y = minf(vp_h - 24.0, 2000.0)
	sc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.resized.connect(func(): sc.custom_minimum_size.y = minf(vp_h - 24.0, panel.size.y))
	return v


func button(parent: Control, text: String, act: String, arg: Variant = null, primary := false, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	if primary:
		var sb := StyleBoxFlat.new()
		sb.bg_color = HOT
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		b.add_theme_stylebox_override("normal", sb)
		var sh := sb.duplicate()
		sh.bg_color = HOT.lightened(0.12)
		b.add_theme_stylebox_override("hover", sh)
	b.pressed.connect(func(): action.emit(act, arg))
	parent.add_child(b)
	return b


func row(parent: Control, sep := 10) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func focus_first() -> void:
	if screen == null:
		return
	var stack: Array[Node] = [screen]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		if n is Button and not n.disabled:
			n.grab_focus.call_deferred()
			return
		stack.append_array(n.get_children())


# ---------------------------------------------------------------------------------------

class Minimap:
	extends Control
	var race: Sim.Race

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if race == null:
			return
		var t := race.track
		var minp := Vector2(INF, INF)
		var maxp := Vector2(-INF, -INF)
		for i in range(0, t.n, 4):
			minp = minp.min(Vector2(t.x[i], t.y[i]))
			maxp = maxp.max(Vector2(t.x[i], t.y[i]))
		var pad := 10.0
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.086, 0.094, 0.114, 0.45))
		var s := minf((size.x - 2 * pad) / (maxp.x - minp.x), (size.y - 2 * pad) / (maxp.y - minp.y))
		var o := (size - (maxp - minp) * s) / 2.0 - minp * s
		var pts := PackedVector2Array()
		for i in range(0, t.n + 1, 3):
			var k := i % t.n
			pts.append(Vector2(t.x[k], t.y[k]) * s + o)
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.45), 7.0, true)
		draw_polyline(pts, Color(1, 1, 1, 0.9), 3.0, true)
		var st := Vector2(t.x[0], t.y[0]) * s + o
		draw_circle(st, 3.5, Color.WHITE)
		for c in race.cars:
			var p := Vector2(c.x, c.y) * s + o
			if c.is_player:
				draw_circle(p, 6.0, Color.WHITE)
			draw_circle(p, 4.5 if c.is_player else 3.5, c.color)


class TouchWheel:
	extends Control
	## The steering wheel on touch: a big wheel whose hub is below the screen, so only the top
	## of its rim shows, across the bottom (Guillaume, 2026-12-05). The thumb slides along the
	## rim; the wheel turns to point where the thumb is round the hub (positional: the middle is
	## always the same place, marked by the notch on top). The big radius means a long thumb
	## travel for a small turn: fine control. Past the orange marks the car drifts.
	const LOCK := deg_to_rad(90.0)  # the game's full lock (the steering maths use this)
	var angle := 0.0  # in the game's units: -LOCK .. LOCK
	var active := false
	var radius := 700.0
	var lock_angle := deg_to_rad(23.0)  # the thumb's angle round the hub for full lock
	const RIM := 56.0
	const TOP := 22.0  # gap from the top of the band to the rim

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func centre() -> Vector2:
		return global_position + _c()

	func _c() -> Vector2:
		return Vector2(size.x / 2.0, TOP + radius)

	## Fits the wheel to a band `h` tall across the bottom of a screen `w` wide.
	func fit(w: float, h: float, screen_h: float) -> void:
		size = Vector2(w, h)
		position = Vector2(0, screen_h - h)
		radius = clampf(w, 600.0, 820.0)
		# full lock a bit before the rim leaves the screen, so it is always reachable
		var edge := asin(clampf((w / 2.0 - 40.0) / (radius - RIM / 2.0), 0.1, 1.0))
		lock_angle = minf(edge * 0.82, deg_to_rad(26.0))

	## The steering angle (game units) for a finger at `pos` (screen).
	func steer_at(pos: Vector2) -> float:
		var d := pos - centre()
		return clampf(Sim.wrap_angle(d.angle() + PI / 2.0) / lock_angle, -1.0, 1.0) * LOCK

	func _draw() -> void:
		var c := _c()
		var a := 1.0 if active else 0.8
		var r := radius - RIM / 2.0  # the middle of the rim
		var show := asin(clampf(size.x / 2.0 / r, 0.0, 1.0)) + 0.05
		var turn := angle / LOCK * lock_angle  # how far the wheel itself has turned
		# a soft shade under the rim, the rim, and grip notches turning with it
		draw_arc(c, radius - RIM - 22.0, -PI / 2.0 - show, -PI / 2.0 + show, 64, Color(0.086, 0.094, 0.114, 0.25 * a), 44.0, true)
		draw_arc(c, r, -PI / 2.0 - show, -PI / 2.0 + show, 96, Color(0.12, 0.13, 0.15, 0.88 * a), RIM, true)
		var step := deg_to_rad(3.0)
		var k := -int(show / step) - 2
		while k * step < show + step * 2.0:
			var ang := -PI / 2.0 + k * step + fmod(turn, step)
			var u := Vector2(cos(ang), sin(ang))
			draw_line(c + u * (radius - RIM + 10.0), c + u * (radius - 10.0), Color(1, 1, 1, 0.07 * a), 3.0, true)
			k += 1
		# drift zones on a fixed outer edge: where the top marker drifts the car
		for sgn: float in [-1.0, 1.0]:
			var from := -PI / 2.0 + sgn * lock_angle * 0.6
			var to := -PI / 2.0 + sgn * lock_angle
			draw_arc(c, radius + 4.0, minf(from, to), maxf(from, to), 32, Color(1, 0.42, 0.21, 0.75 * a), 6.0, true)
		# straight ahead: a fixed notch above the rim
		var top := c + Vector2(0, -radius - 6.0)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-9, -12), top + Vector2(9, -12), top]), Color(1, 1, 1, 0.55 * a))
		# the top marker, turning with the wheel
		var hot := absf(angle) > LOCK * 0.6
		var col := Color("#ff6b35") if hot else Color.WHITE
		var m := Vector2(cos(-PI / 2.0 + turn), sin(-PI / 2.0 + turn))
		draw_line(c + m * (radius - RIM + 4.0), c + m * (radius - 4.0), Color(col, a), 14.0, true)
