class_name Hud
extends CanvasLayer
## Everything drawn over the race: position, lap, times, the standings board, the speed and
## drift meter, the minimap, banners, the touch steering wheel; and the screens (menus, results).
## Built in code; the game connects to `action` to hear button presses.

signal action(name: String, arg: Variant)

const GOLD := Color("#ffc542")
const COOL := Color("#6ad1ff")
const CARD := Color(0.086, 0.094, 0.114, 0.78)
## The race HUD's look: "Festival", lighter variant (Guillaume picked both, 2026-12-06): white italic
## numbers and thin white lines floating on the track with a soft shadow, one accent (the car's paint, `Ui.accent`), no panels.
const SHADE := Color(0, 0, 0, 0.42)
const BATTLE_LINE := 26  # a drift race's gap line under the score (px)

var font_bold: Font = preload("res://fonts/ChakraPetch-Bold.ttf")
var font_med: Font = preload("res://fonts/ChakraPetch-Medium.ttf")

var root: Control
var race_ui: Control
var screen: Control  # the current menu / result screen, or null
var pos_l: Label
var lap_l: Label
var time_l: Label
var sub_l: Label
var speed_ring: SpeedRing
var pos_suffix: Label
var top_left: Control
var font_italic: FontVariation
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
var wedge: Wedge
# drift mode: the scoring to show (null in other races), the next medal score, and the judged bend readout
# centred under the score, in the top band (the middle of the screen stays free)
var drift: Drift = null
var battle: Drift.Battle = null  # a drift race: rank and gap by points
var drift_target := 0
var daily_target := 0  # the daily challenge's score to beat (0: not in one)
var drift_box: Control
var chain_l: Label
var mult_l: Label
var grace_bar: ColorRect
var bank_l: Label
var bank_sub: Label
var _bank_t := 0.0
var _pop_t := 0.0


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
		sb.bg_color = {"normal": Color(1, 1, 1, 0.1), "hover": Color(1, 1, 1, 0.18), "pressed": Color(1, 1, 1, 0.26),
			"focus": Color(1, 1, 1, 0.14), "disabled": Color(1, 1, 1, 0.04)}[st]
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		if st == "focus":
			sb.border_color = Color(1, 1, 1, 0.8)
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


## A small grey line of help under a menu button: wraps so it never widens the panel.
func note(parent: Control, text: String, size := 14) -> Label:
	var l := label(text, size, false, Color(1, 1, 1, 0.6))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 1  # let the panel set the width, not the text
	parent.add_child(l)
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


## White italic text that floats on the track, readable on any background by its soft shadow.
func _float_label(text: String, size: int) -> Label:
	var l := label(text, size, true)
	l.add_theme_font_override("font", font_italic)
	l.add_theme_color_override("font_shadow_color", SHADE)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


func _build_race_ui() -> void:
	race_ui = Control.new()
	race_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	race_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_ui.visible = false
	root.add_child(race_ui)
	font_italic = FontVariation.new()
	font_italic.base_font = font_bold
	font_italic.variation_transform = Transform2D(Vector2(1, 0.22), Vector2(0, 1), Vector2.ZERO)  # FreeType reads x_axis.y as the slant
	# top left: the position, underlined in the accent; lap and lap time centred at the top
	var tl := HBoxContainer.new()
	tl.add_theme_constant_override("separation", 18)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_ui.add_child(tl)
	top_left = tl
	wedge = Wedge.new()
	wedge.custom_minimum_size = Vector2(118, 84)
	wedge.color = Ui.accent
	var wh := HBoxContainer.new()
	wh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wh.alignment = BoxContainer.ALIGNMENT_BEGIN
	wh.add_theme_constant_override("separation", 0)
	wh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pos_l = _float_label("-", 64)
	pos_suffix = _float_label("", 26)
	pos_suffix.size_flags_vertical = Control.SIZE_SHRINK_END
	pos_suffix.add_theme_constant_override("line_spacing", 0)
	wh.add_child(pos_l)
	wh.add_child(pos_suffix)
	wedge.add_child(wh)
	tl.add_child(wedge)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -8)
	tv.custom_minimum_size = Vector2(260, 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_l = _float_label("", 18)
	time_l = _float_label("0:00.00", 36)
	sub_l = _float_label("", 14)
	sub_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	for l in [lap_l, time_l, sub_l]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(l)
	race_ui.add_child(tv)
	time_card = tv
	# top right on a desktop: standings
	var bc := card(Vector2(190, 0))
	bc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bc.position = Vector2(-206, 14)
	board = VBoxContainer.new()
	board.add_theme_constant_override("separation", 0)
	bc.add_child(board)
	race_ui.add_child(bc)
	board_card = bc
	# speed: a thin ring, the drift shown in the accent under the number
	speed_ring = SpeedRing.new()
	speed_ring.size = Vector2(150, 150)
	race_ui.add_child(speed_ring)
	speed_card = speed_ring
	draft_l = _float_label("SLIPSTREAM", 18)
	draft_l.add_theme_color_override("font_color", Ui.accent)
	draft_l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	draft_l.position = Vector2(-60, -150)
	draft_l.modulate.a = 0.0
	race_ui.add_child(draft_l)
	# minimap
	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.position = Vector2(-196, -166)
	minimap.size = Vector2(160, 160)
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
	pause_btn.text = "❚❚"
	pause_btn.add_theme_font_override("font", font_bold)
	pause_btn.add_theme_font_size_override("font_size", 26)
	pause_btn.add_theme_color_override("font_shadow_color", SHADE)
	pause_btn.add_theme_constant_override("shadow_offset_y", 2)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-70, 14)
	pause_btn.custom_minimum_size = Vector2(54, 50)
	pause_btn.focus_mode = Control.FOCUS_NONE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0, 0, 0, 0.0)
	pause_btn.add_theme_stylebox_override("normal", psb)
	pause_btn.add_theme_stylebox_override("hover", psb)
	pause_btn.visible = false
	pause_btn.pressed.connect(func(): action.emit("pause", null))
	race_ui.add_child(pause_btn)
	# drift modes: the bend being judged (score so far, LINK) and the slide angle
	var db := VBoxContainer.new()
	db.custom_minimum_size = Vector2(300, 0)
	db.add_theme_constant_override("separation", -6)
	db.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cr := HBoxContainer.new()
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	cr.add_theme_constant_override("separation", 10)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chain_l = _float_label("", 40)
	mult_l = _float_label("", 30)
	mult_l.pivot_offset = Vector2(24, 24)
	cr.add_child(chain_l)
	cr.add_child(mult_l)
	db.add_child(cr)
	var gm := CenterContainer.new()
	gm.custom_minimum_size = Vector2(300, 12)
	gm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grace_bar = ColorRect.new()
	grace_bar.custom_minimum_size = Vector2(160, 3)
	grace_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gm.add_child(grace_bar)
	db.add_child(gm)
	bank_l = _float_label("", 24)
	bank_sub = _float_label("", 20)
	for l in [bank_l, bank_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		db.add_child(l)
	db.visible = false
	race_ui.add_child(db)
	drift_box = db
	for c: Control in [tl, tv, bc, speed_ring, draft_l, minimap, bn, wheel, pause_btn, coach_card, db]:
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_layout)
	_layout()


## Places the race HUD for the screen's shape. Portrait (a phone held upright, the main way to
## play on a phone): the steering wheel sits alone at the bottom centre, speed and map at the top.
func _layout() -> void:
	var v := get_viewport().get_visible_rect().size
	var portrait := v.y > v.x
	# insets keep everything clear of rounded screen corners and the status bar, and the middle
	# of the screen stays free for the car (Guillaume, 2026-12-06)
	var mx := 40.0 if portrait else 28.0
	var top := 56.0 if portrait else 22.0
	# only the time moves for the notch: it is centred, right where phones put their camera hole
	# ("Put the time a bit below because of the notch", 2026-12-07). Everything else stays put
	# ("I just need the element down", 2026-12-08); capped so an odd safe area can't sink it.
	var time_top := top
	if portrait:
		time_top = clampf(Ui.safe_insets(get_viewport()).x + 14.0, 92.0, 130.0)
	top_left.position = Vector2(mx, top - 6.0)
	time_card.position = Vector2((v.x - 260.0) / 2.0, time_top)
	# a drift race's gap line (and the daily challenge's) is bigger than Score Attack's: the bend readout moves down for it
	var under := 78.0 + (BATTLE_LINE - 14.0 if battle or daily_target > 0 else 0.0)
	drift_box.position = Vector2((v.x - 300.0) / 2.0, time_top + under)
	board_card.position = Vector2(v.x - 206.0, 14)
	pause_btn.position = Vector2(v.x - mx - 54.0, top)
	banner_box.position = Vector2(v.x / 2.0 - 400.0, v.y * 0.3 - 60.0)
	var cw := minf(v.x - 32.0, 540.0)
	coach_card.custom_minimum_size = Vector2(cw, 0)
	coach_card.size = Vector2(cw, 0)
	coach_card.position = Vector2((v.x - cw) / 2.0, top + 250.0 if portrait else 96.0)
	minimap.size = Vector2(160, 160)
	if portrait:
		var d := clampf(v.x * 0.36, 200.0, 280.0)
		wheel.size = Vector2(d, d)
		wheel.position = Vector2((v.x - d) / 2.0, v.y - d - 30.0)
		# the bottom is the wheel's alone: the thumb covered the map there (Guillaume, 2026-12-06).
		# Speed and map sit in the top band, under position / lap and the pause button.
		var row2 := top + 100.0
		speed_ring.position = Vector2(mx - 4.0, row2)
		minimap.position = Vector2(v.x - mx - 160.0, row2 - 10.0)
		draft_l.position = Vector2(v.x / 2.0 - 60.0, row2 + 60.0)
	else:
		# the wheel in the bottom right corner, under the thumb, clear of the car; the map moves up
		wheel.size = Vector2(220, 220)
		wheel.position = Vector2(v.x - 240.0, v.y - 236.0)
		speed_ring.position = Vector2(mx, v.y - 172.0)
		minimap.position = Vector2(v.x - mx - 160.0, v.y - 180.0)
		draft_l.position = Vector2(v.x / 2.0 - 60.0, v.y - 150.0)
	if touch_mode and not portrait:
		minimap.position = Vector2(v.x - mx - 160.0, 80.0)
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


## The circuit's name over the intro, set like the menus' titles; the intro slides it in and frees it.
func intro_title(text: String, sub: String) -> Control:
	var view := get_viewport().get_visible_rect().size
	var width := minf(view.x - 72.0, 640.0)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = width
	var sp := Home._spaced(font_bold, 6.0)
	var fs := 84
	while fs > 36 and sp.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 4
	var name_l := label(text.to_upper(), fs, true)
	name_l.add_theme_font_override("font", sp)
	var rule := ColorRect.new()
	rule.color = Ui.readable(Ui.button_fill(), Color("#1a1c20"), 3.0)  # as on the menus, light enough over a circuit
	rule.custom_minimum_size = Vector2(160, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_label := label(sub, 20, false)
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.custom_minimum_size.x = width
	for l: Label in [name_l, sub_label]:
		l.add_theme_color_override("font_shadow_color", SHADE)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("outline_size", 10 if l == name_l else 6)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))  # it has to read on ice too
	for c: Control in [name_l, rule, sub_label]:
		v.add_child(c)
	root.add_child(v)
	v.position = Vector2(36.0, view.y * 0.72)
	v.set_meta("x", v.position.x)
	v.modulate.a = 0.0
	return v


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


## A bend entered still in the drift: LINK pops.
func drift_pop(_text: String) -> void:
	_pop_t = 0.35


## A bend judged (or the track left): a word and the points under the live readout.
func drift_bank(word: String, points: String, lost := false) -> void:
	bank_l.text = word
	bank_sub.text = points
	var col := Color(1, 1, 1, 0.75) if lost else Ui.accent
	bank_l.add_theme_color_override("font_color", col)
	bank_sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.6) if lost else Color.WHITE)
	_bank_t = 1.6


func _update_drift(p: Sim.Car, dt: float) -> void:
	var d := drift
	var laps := Drift.RACE_LAPS if battle else Drift.LAPS
	lap_l.text = "LAP %d/%d" % [clampi(p.lap, 1, laps), laps]
	time_l.text = Game._thousands(d.score)
	if battle:
		# the gap by points to the car above (or below, when leading); bleeding: say so. Big and
		# fully white: at 14 px it went unnoticed (Guillaume, 2026-12-14: "I didn't see it clearly")
		sub_l.text = _battle_line(p)
		sub_l.add_theme_font_size_override("font_size", BATTLE_LINE)
		sub_l.add_theme_color_override("font_color", Ui.accent if battle.bleeding(p) else Color.WHITE)
	else:
		var day := daily_target > 0
		sub_l.text = ("next medal %s" % Game._thousands(drift_target)) if drift_target > 0 else "all three medals"
		if day:
			sub_l.text = "%s to beat" % Game._thousands(daily_target) if d.score < daily_target else "target beaten"
		sub_l.add_theme_font_size_override("font_size", BATTLE_LINE if day else 14)
		sub_l.add_theme_color_override("font_color", Color.WHITE if day else Color(1, 1, 1, 0.8))
	# the bend being judged: its score so far out of 100, LINK if it was entered still in the drift
	var live := d.zone >= 0 and d.live() > 0
	chain_l.text = str(d.live()) if live else ""
	mult_l.text = ("LINK" if d.streak < 2 else "LINK %d" % d.streak) if live and d.linked else ""
	chain_l.add_theme_color_override("font_color", Color.WHITE)
	mult_l.add_theme_color_override("font_color", Ui.accent)
	_pop_t = maxf(0.0, _pop_t - dt)
	mult_l.scale = Vector2.ONE * (1.0 + 0.5 * (_pop_t / 0.35))
	# the angle now: the bar grows with the slide, in the accent once it is a real drift
	grace_bar.visible = d.sliding
	grace_bar.custom_minimum_size.x = 220.0 * clampf(d.angle / 50.0, 0.0, 1.0)
	grace_bar.color = Ui.accent if d.angle >= rad_to_deg(Drift.BIG_ANGLE) else Color(1, 1, 1, 0.5 if Ui.accent == Color.WHITE else 0.8)
	_bank_t = maxf(0.0, _bank_t - dt)
	var ba := clampf(_bank_t / 0.3, 0.0, 1.0)
	bank_l.modulate.a = ba
	bank_sub.modulate.a = ba


## A drift race's line under the score: the points to the car ahead, or the lead; while the clock
## takes points off, that first.
func _battle_line(p: Sim.Car) -> String:
	if battle.bleeding(p):
		return "-%d a second · finish!" % Drift.BLEED
	var cars: Array = battle.scores.keys()
	var mine: int = battle.total(p)
	var ahead := -1
	var behind := -1
	for c in cars:
		if c == p:
			continue
		var t: int = battle.total(c)
		if t >= mine and (ahead < 0 or t < ahead):
			ahead = t
		if t < mine and t > behind:
			behind = t
	if ahead >= 0:
		return "%s to %s" % [Game._thousands(ahead - mine), ordinal(p.place - 1)]
	return "leading by %s" % Game._thousands(mine - maxi(behind, 0)) if behind >= 0 else "leading"


func update_race(race: Sim.Race, p: Sim.Car, order: Array, dt: float) -> void:
	var trial := battle == null  # Score Attack: alone, no place or board
	drift_box.visible = drift != null
	pos_l.get_parent().get_parent().visible = not trial
	board.get_parent().visible = not trial and not touch_mode
	pos_l.text = "%d" % p.place
	pos_suffix.text = ordinal(p.place).trim_prefix(str(p.place)).to_upper()
	lap_l.text = ("LAP %d" % maxi(1, p.lap)) if trial else ("LAP %d/%d" % [clampi(p.lap, 1, race.laps), race.laps])
	var cur := 0.0
	if race.time > 0.0 and p.lap > 0:
		cur = (p.finish_time if p.finished else race.time) - p.lap_start
	time_l.text = fmt(cur) if cur > 0.0 else "0:00.00"
	if drift:
		_update_drift(p, dt)
	speed_ring.kmh = absf(Sim.forward_speed(p)) * 3.6
	speed_ring.drift = clampf(p.drift, 0.0, 1.0)
	speed_ring.font = font_italic
	speed_ring.queue_redraw()
	draft_l.modulate.a = lerpf(draft_l.modulate.a, 1.0 if p.draft > 0.3 else 0.0, minf(1.0, dt * 6.0))
	_board_t -= dt
	if not trial and not touch_mode and _board_t <= 0.0:
		_board_t = 0.25
		for c in board.get_children():
			c.queue_free()
		for c in order:
			var row := HBoxContainer.new()
			var sw := ColorRect.new()
			sw.color = c.color
			sw.custom_minimum_size = Vector2(10, 10)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(sw)
			row.add_child(label("%d. %s" % [c.place, c.name], 16, c.is_player, Ui.accent if c.is_player else Color.WHITE))
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)
			var gap := Game._thousands(battle.total(c))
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

## The car's paint changed in the garage: recolour the HUD pieces that keep a colour.
func refresh_accent() -> void:
	if wedge:
		wedge.color = Ui.accent
		wedge.queue_redraw()
	if draft_l:
		draft_l.add_theme_color_override("font_color", Ui.accent)


func clear_screen() -> void:
	if screen:
		screen.queue_free()
	screen = null


## A menu screen on the main menu's page: the title (upright, spaced, a thin accent rule) and the
## screen's content in one column, then the action bar pinned at the bottom (`actions`).
## Balanced on a tall phone (Guillaume, 2026-12-09: "make sure that every menu is balanced... the
## pause menu is tiny on the top, so is the end of race menu"): a short screen's title and content sit
## together in the middle of the room above the action bar, and the main action stays at the bottom
## by the thumb; a long list starts at the top and scrolls. Returns the VBox to fill.
## big: the main menu's big type for the title (Guillaume, 2026-12-16: the screens after Race were
## "very bland compared to the homepage"), shrunk to one line.
func open_screen(title: String, subtitle := "", width := 640.0, big := false) -> VBoxContainer:
	clear_screen()
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the main menu's page and palette behind every screen ("Make them coherent", 2026-12-08)
	var page := Home.Backdrop.new()
	screen.add_child(page)
	stripe = Stripe.new()
	screen.add_child(stripe)
	# the menu column stays out of the notch / cutout and the system bars, and clear of rounded corners
	var safe := Ui.safe_insets(get_viewport())
	var cc := HBoxContainer.new()
	cc.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.offset_top = safe.x + 28.0
	cc.offset_bottom = -safe.y - 28.0
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(cc)
	var vp := get_viewport().get_visible_rect().size
	# never wider than the screen (portrait phones), with room for rounded corners
	width = vp.x - 72.0 if vp.y > vp.x else minf(width, vp.x - 80.0)
	var colm := VBoxContainer.new()
	colm.custom_minimum_size.x = width + 24
	colm.add_theme_constant_override("separation", 10)
	colm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(colm)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colm.add_child(sc)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 16)
	pad.custom_minimum_size.x = width + 24
	sc.add_child(pad)
	# the content is at least as tall as the scroll: a short screen centres in it, a long one scrolls
	sc.resized.connect(func(): pad.custom_minimum_size.y = sc.size.y)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(v)
	# the action bar: Back / Menu on the left, the big main action on the right (`go_button`)
	var fm := MarginContainer.new()
	for side in ["left", "right"]:
		fm.add_theme_constant_override("margin_" + side, 12)
	fm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fm.visible = false
	colm.add_child(fm)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 12)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fm.add_child(_bar)
	if title != "":
		var tl := label(title.to_upper(), 48, true)
		tl.add_theme_font_override("font", Home._spaced(font_bold, 4.0))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if big:
			var fs := 104
			var sp := Home._spaced(font_bold, 8.0)
			while fs > 48 and sp.get_string_size(title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				fs -= 4
			tl.add_theme_font_override("font", sp)
			tl.add_theme_font_size_override("font_size", fs)
			tl.autowrap_mode = TextServer.AUTOWRAP_OFF
			tl.clip_text = true
		tl.custom_minimum_size.x = 1
		v.add_child(tl)
		var w := ColorRect.new()
		w.color = Ui.accent_mark()
		w.custom_minimum_size = Vector2(minf(width * 0.3, 160.0), 4)
		w.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(w)
	if subtitle != "":
		var st := label(subtitle, 18, false, Color(1, 1, 1, 0.7))
		st.add_theme_font_override("font", Home._spaced(font_med, 0.5))
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st.custom_minimum_size.x = 1
		v.add_child(st)
	if title != "" or subtitle != "":
		gap(v, 10)
	root.add_child(screen)
	# once the caller has filled the column, let finger drags reach the scroll, and dress it
	_let_drags_through.call_deferred(sc)
	_restyle.call_deferred(screen)
	return v


var _bar: HBoxContainer
var stripe: Stripe  # the open screen's; Game._hero_band puts it behind the circuit or car


## The open screen's action bar, pinned at the bottom under the thumb: add Back / Menu first (left),
## then the `go_button` (right, fills the rest).
func actions() -> HBoxContainer:
	_bar.get_parent().visible = true
	return _bar


## Empty room in a menu column.
func gap(parent: Control, h: float) -> Control:
	var g := Control.new()
	g.custom_minimum_size.y = h
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(g)
	return g


## A Back / Menu / Done chip for the action bar's left end.
func back_button(text: String, act: String, arg: Variant = null) -> Button:
	var b := button(actions(), text, act, arg)
	b.custom_minimum_size = Vector2(140, 76)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.set_meta("bar", true)
	return b


## A finger drag that starts on a button must still scroll the menu (Guillaume, 2026-12-07: "I cannot
## scroll the track selection"). Godot's ScrollContainer only sees a touch that its children pass up:
## a Button stops it by default, so a list made of tiles could not be dragged at all. Every control in
## the scroll passes instead; the button still fires on a tap, and a drag past the deadzone cancels
## the press. A control that needs the drag itself (the garage's car carousel) sets meta "own_drag".
static func _let_drags_through(sc: ScrollContainer) -> void:
	if not is_instance_valid(sc):
		return
	var stack: Array[Node] = sc.get_children()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and n.mouse_filter == Control.MOUSE_FILTER_STOP and not n.has_meta("own_drag"):
			n.mouse_filter = Control.MOUSE_FILTER_PASS
		stack.append_array(n.get_children())


## Gives a finished screen the menus' palette: in the light palette white text on the page turns ink,
## text on a Livery row takes the row's colour, shadows go, italics stand up. Accent text stays.
func _restyle(scr: Control) -> void:
	if not is_instance_valid(scr):
		return
	var carbon := Home.is_carbon()
	var dark := Home.is_dark()
	var fg := Color.WHITE if dark else Home.INK
	var stack: Array[Node] = [scr]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var btn := _row_of(n)
		var ink := fg
		if btn and not carbon:
			ink = Home.INK if (btn.get_meta("primary", false) or dark) else Color.WHITE
		if btn and carbon and btn.get_meta("primary", false) and (n is Button or (n is Label and n.get_theme_font_size("font_size") >= 20)):
			ink = Ui.accent_on_page()
		if n is Label:
			var l := n as Label
			var c := l.get_theme_color("font_color")
			if c.r > 0.85 and c.g > 0.85 and c.b > 0.85:
				l.add_theme_color_override("font_color", Color(ink, c.a))
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
			var f := l.get_theme_font("font")
			if f == Ui.italic():
				l.add_theme_font_override("font", Home._spaced(font_bold, 1.0))
			elif f == Ui.italic_med():
				l.add_theme_font_override("font", font_med)
		elif n is Button and n.has_meta("primary") and not n.has_meta("cta"):
			var b := n as Button
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(c, ink)
			b.add_theme_color_override("font_disabled_color", Color(ink, 0.4))


## The menu button (made by `button`) that a node sits in, if any.
static func _row_of(n: Node) -> Button:
	var p := n
	while p != null:
		if p is Button and p.has_meta("primary"):
			return p
		p = p.get_parent()
	return null


## A slanted chip button. `sub`: a second, smaller line under the title.
func button(parent: Control, text: String, act: String, arg: Variant = null, primary := false, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 30
		e.content_margin_right = 26
		e.content_margin_top = 12
		e.content_margin_bottom = 12
		b.add_theme_stylebox_override(st, e)
	b.add_theme_font_override("font", Home._spaced(font_bold, 1.5))
	b.add_theme_font_size_override("font_size", 22)
	b.set_meta("primary", primary)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	b.custom_minimum_size.y = 56
	var chip := Ui.Chip.new()
	chip.primary = primary
	b.add_child(chip)
	b.pressed.connect(func(): action.emit(act, arg))
	parent.add_child(b)
	return b


## The screen's main action (race, next race, buy...): a big solid block in the accent, text centred.
## In an action row put it last, so it sits on the right under a right thumb, and let it fill the row.
func go_button(parent: Control, text: String, act: String, arg: Variant = null, enabled := true) -> Button:
	var b := button(parent, text.to_upper(), act, arg, true, enabled)
	b.set_meta("cta", true)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e := b.get_theme_stylebox(st) as StyleBoxEmpty
		e.content_margin_left = 34
		e.content_margin_right = 58  # room for the chevrons
		e.content_margin_top = 16
		e.content_margin_bottom = 20
	b.add_theme_font_override("font", Ui.italic())
	b.add_theme_font_size_override("font_size", 28)
	var on := Ui.on_button()
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, on)
	b.add_theme_color_override("font_disabled_color", Color(Ui.ink(), 0.4))
	b.custom_minimum_size.y = 76
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ch in b.get_children():
		if ch is Ui.Chip:
			ch.cta = true
	return b


## A tall chip: a title, a grey line under it, and room on the right (returned `extra`) for medals.
func tile(parent: Control, title: String, sub: String, act: String, arg: Variant = null, primary := false, enabled := true, left_pad := 30.0) -> Dictionary:
	var b := button(parent, "", act, arg, primary, enabled)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(left_pad))
	m.add_theme_constant_override("margin_right", 26)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 14)
	m.add_child(h)
	var lead := HBoxContainer.new()  # room on the left, for a medal or a map
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(lead)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(col)
	var tl := label(title, 23, true, Color.WHITE if enabled else Color(1, 1, 1, 0.45))
	tl.add_theme_font_override("font", Home._spaced(font_bold, 1.5))
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size.x = 1
	col.add_child(tl)
	if sub != "":
		var sl := label(sub, 15, false, Color(1, 1, 1, 0.78 if enabled else 0.4))
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.custom_minimum_size.x = 1
		col.add_child(sl)
	var extra := HBoxContainer.new()
	extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	extra.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(extra)
	m.minimum_size_changed.connect(func(): b.custom_minimum_size.y = maxf(64.0, m.get_combined_minimum_size().y))
	b.custom_minimum_size.y = 64.0
	b.set_deferred("custom_minimum_size", Vector2(0, maxf(64.0, m.get_combined_minimum_size().y)))
	return {"button": b, "lead": lead, "extra": extra, "title": tl}


func row(parent: Control, sep := 10) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func focus_first() -> void:
	if screen == null:
		return
	# the screen's main action (`go_button`) first, so Enter / A still races now that Back or Menu
	# comes before it in its row; otherwise the first button
	var first: Button = null
	var fallback: Button = null  # Back in the action bar, when the screen has nothing else
	var stack: Array[Node] = [screen]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		if n is Button and not n.disabled:
			if n.has_meta("cta"):
				n.grab_focus.call_deferred()
				return
			if first == null and not n.has_meta("bar"):
				first = n
			if fallback == null:
				fallback = n
		stack.append_array(n.get_children())
	if first == null:
		first = fallback
	if first:
		first.grab_focus.call_deferred()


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
		var pad := 8.0
		var s := minf((size.x - 2 * pad) / (maxp.x - minp.x), (size.y - 2 * pad) / (maxp.y - minp.y))
		var o := (size - (maxp - minp) * s) / 2.0 - minp * s
		var pts := PackedVector2Array()
		for i in range(0, t.n + 1, 3):
			var k := i % t.n
			pts.append(Vector2(t.x[k], t.y[k]) * s + o)
		pts.append(pts[0])
		var shp := PackedVector2Array()
		for q in pts:
			shp.append(q + Vector2(0, 2))
		draw_polyline(shp, Color(0, 0, 0, 0.4), 8.0, true)
		draw_polyline(pts, Color(1, 1, 1, 0.95), 4.5, true)
		var st := Vector2(t.x[0], t.y[0]) * s + o
		var plain := Ui.accent == Color.WHITE  # a white or black car: a dark edge tells its white from the track's
		if plain:
			draw_line(st + Vector2(-8, 0), st + Vector2(8, 0), Home.INK, 7.0)
			draw_line(st + Vector2(-6, 0), st + Vector2(6, 0), Ui.accent, 3.0)
		else:
			draw_line(st + Vector2(-5, 0), st + Vector2(5, 0), Ui.accent, 3.0)
		var me := Vector2.ZERO
		for c in race.cars:
			var p := Vector2(c.x, c.y) * s + o
			if c.is_player:
				me = p
			else:
				draw_circle(p, 3.5, c.color)
		draw_circle(me, 7.5, Home.INK if plain else Color.WHITE)
		draw_circle(me, 5.0, Ui.accent)


class TouchWheel:
	extends Control
	## The steering wheel on touch: it points where the finger is round its centre (straight
	## up = straight ahead); let go and it springs back. Thrown past the marks on the outer ring the car drifts.
	const LOCK := deg_to_rad(90.0)  # full lock: the finger level with the hub, left or right
	var slide_from := 0.6  # share of the lock where the tail breaks loose (the car's, on its ground)
	var angle := 0.0
	var active := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func centre() -> Vector2:
		return get_global_rect().get_center()

	func _draw() -> void:
		var c := size / 2.0
		var r := size.x / 2.0 - 8.0
		var a := 1.0 if active else 0.8
		# drift zones on a fixed outer ring: where the top marker drifts the car
		var ring := r + 4.0
		for sgn: float in [-1.0, 1.0]:
			var from := -PI / 2.0 + sgn * LOCK * slide_from
			var to := -PI / 2.0 + sgn * LOCK
			draw_arc(c, ring, minf(from, to), maxf(from, to), 24, Color(Ui.accent, 0.75 * a), 4.0, true)
		var rot := Transform2D(angle, c)
		var spokes := [PI / 2.0, PI, 0.0]
		var lw := maxf(5.0, r * 0.06)
		var rr := r - lw
		var hub := r * 0.25
		# an outline wheel: white lines with a soft shadow, an accent band at the top
		var sh := Vector2(0, 3)
		draw_arc(c + sh, rr, 0, TAU, 72, Color(0, 0, 0, 0.3 * a), lw + 3.0, true)
		for sa: float in spokes:
			var d := Vector2(cos(sa), sin(sa))
			draw_line(rot * (d * hub) + sh, rot * (d * rr) + sh, Color(0, 0, 0, 0.3 * a), lw * 0.8 + 3.0, true)
		draw_arc(c + sh, hub, 0, TAU, 48, Color(0, 0, 0, 0.3 * a), lw * 0.8 + 3.0, true)
		draw_arc(c, rr, 0, TAU, 72, Color(1, 1, 1, 0.95 * a), lw, true)
		for sa: float in spokes:
			var d := Vector2(cos(sa), sin(sa))
			draw_line(rot * (d * hub), rot * (d * rr), Color(1, 1, 1, 0.95 * a), lw * 0.8, true)
		draw_arc(c, hub, 0, TAU, 48, Color(1, 1, 1, 0.95 * a), lw * 0.8, true)
		var hot := absf(angle) > LOCK * slide_from
		if hot:
			draw_circle(c, hub * 0.4, Color(Ui.accent, a))
		# the top marker: an accent band on the rim
		var span := 0.25
		if Ui.accent == Color.WHITE:  # a dark edge, so it stands out on the white rim
			draw_arc(c, rr, -PI / 2.0 + angle - span - 0.04, -PI / 2.0 + angle + span + 0.04, 16, Color(Home.INK, a), lw * 2.2 + 4.0, true)
		draw_arc(c, rr, -PI / 2.0 + angle - span, -PI / 2.0 + angle + span, 16, Color(Ui.accent, a), lw * 2.2, true)



## A slanted accent underline under the position number.
class Wedge:
	extends Control
	var color := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := 7.0
		var k := h * 0.4
		var y := size.y - h
		var w := size.x * 0.82
		var pts := PackedVector2Array([Vector2(k + 4, y), Vector2(w + k + 4, y), Vector2(w + 4, y + h), Vector2(4, y + h)])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(0, 2))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		draw_colored_polygon(pts, color)


## The speed: a thin ring that fills with speed, the number inside, "DRIFT" in the accent while sliding.
class SpeedRing:
	extends Control
	const TOP_KMH := 160.0
	const SEGS := 30
	var kmh := 0.0
	var drift := 0.0
	var font: Font

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 8.0
		# a thin open ring: a faint track, a white arc filling with speed, the accent near the top
		var a0 := PI * 0.75
		var sweep := PI * 1.5
		var fill := clampf(kmh / TOP_KMH, 0.0, 1.0)
		var rr := r - 4.0
		draw_arc(c + Vector2(0, 2), rr, a0, a0 + sweep, 64, Color(0, 0, 0, 0.3), 6.0, true)
		draw_arc(c, rr, a0, a0 + sweep, 64, Color(1, 1, 1, 0.35), 3.0, true)
		var hot := 0.82
		if fill > 0.0:
			draw_arc(c + Vector2(0, 2), rr, a0, a0 + sweep * fill, 64, Color(0, 0, 0, 0.3), 8.0, true)
			draw_arc(c, rr, a0, a0 + sweep * minf(fill, hot), 64, Color.WHITE, 6.0, true)
		if fill > hot:
			draw_arc(c, rr, a0 + sweep * hot, a0 + sweep * fill, 16, Ui.accent, 9.0 if Ui.accent == Color.WHITE else 6.0, true)
		if font == null:
			return
		var txt := "%d" % roundi(kmh)
		var fs := int(r * 0.62)
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w / 2.0, fs * 0.33 + 2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.4))
		draw_string(font, c + Vector2(-w / 2.0, fs * 0.33), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var u := "KM/H"
		var us := int(r * 0.17)
		var uw := font.get_string_size(u, HORIZONTAL_ALIGNMENT_LEFT, -1, us).x
		draw_string(font, c + Vector2(-uw / 2.0, r * 0.42), u, HORIZONTAL_ALIGNMENT_LEFT, -1, us, Color(1, 1, 1, 0.8))
		if drift > 0.05:
			var dtx := "DRIFT"
			var ds := int(r * 0.2)
			var dw := font.get_string_size(dtx, HORIZONTAL_ALIGNMENT_LEFT, -1, ds).x
			draw_string(font, c + Vector2(-dw / 2.0, r * 0.82), dtx, HORIZONTAL_ALIGNMENT_LEFT, -1, ds, Color(Ui.accent, clampf(drift * 3.0, 0.0, 1.0)))
