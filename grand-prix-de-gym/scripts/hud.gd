class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: the menu, the result card, the score boxes, the gesture
## card ("pancarte"), the line the finger draws, and the words that pop up.
## The cards come down a column on the right: the next ones wait above, small, and the current one
## drops into the frame when it is due, as the gymnast slows down (on the floor, on the beat).
## The pancarte and the finger's line are drawn in screen pixels.
## The play overlay is drawn in logical units: the short side of the window is 400 units, so the
## play area is 800 x 400 in landscape and about 400 x 800 in portrait (the game's normal way).

signal start_pressed
signal again_pressed
signal next_pressed
signal menu_pressed
signal training_pressed(kind: String)
signal compose_pressed              ## from the result: back to putting the routine together
signal sound_pressed
signal update_pressed
signal update_check_pressed
signal wardrobe_pressed
signal choice_changed(what: String, value: Variant)

const INK := Color("#1d2a4d")
const PINK := Color("#ff4f9a")
const MUTED := Color("#5a6890")
const BLUE := Color("#1f4fb0")

var game: Node                      ## the Game node (reads its state to draw)
var board := Control.new()
var menu := MenuScreen.new()
var result := Control.new()
var compose := ComposePanel.new()   ## where the player puts her routine together
var tools := HBoxContainer.new()
var b_menu: Button
var b_sound: Button
var floats: Array[Dictionary] = []
var font: Font
var theme_ := Theme.new()
var _result_box: VBoxContainer
var lw := 800.0                     ## logical size of the window this frame (see frame())
var lh := 400.0
var shown := {}                     ## the card on screen
var shown_t := 0.0                  ## seconds since it came in
var leaving: Array[Dictionary] = [] ## cards going away: {cd, t}
const QUEUE := 1                    ## next cards shown above the frame (only the next one: Guillaume)
const QSCALE := 0.62                ## their size (the card in the frame is 1)
var lane := {}                      ## card index -> {y, s, a}: where it is drawn in the column
var lane_ev: GymEvent = null
const LEAVE := 0.4


func _init() -> void:
	font = ThemeDB.fallback_font
	_make_theme()
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_draw_board)
	add_child(board)

	add_child(compose)
	compose.visible = false
	compose.app_pressed.connect(func(kind: String) -> void: training_pressed.emit(kind))
	tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tools.offset_left = -300
	tools.offset_right = -10
	tools.offset_top = 10
	tools.offset_bottom = 54
	tools.alignment = BoxContainer.ALIGNMENT_END
	tools.add_theme_constant_override("separation", 8)
	tools.theme = theme_
	b_menu = _tool_button("Menu", menu_pressed)
	b_sound = _tool_button("Son : oui", sound_pressed)
	add_child(tools)

	add_child(menu)
	menu.start_pressed.connect(func() -> void: start_pressed.emit())
	menu.training_pressed.connect(func() -> void: training_pressed.emit(""))
	menu.sound_pressed.connect(func() -> void: sound_pressed.emit())
	menu.update_pressed.connect(func() -> void: update_pressed.emit())
	menu.update_check_pressed.connect(func() -> void: update_check_pressed.emit())
	menu.choice_changed.connect(func(what: String, value: Variant) -> void: choice_changed.emit(what, value))
	_result_box = _overlay(result)
	result.visible = false


func _make_theme() -> void:
	theme_.default_font_size = 20
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color.WHITE
	panel.set_corner_radius_all(18)
	panel.set_content_margin_all(18)
	panel.shadow_color = BLUE
	panel.shadow_offset = Vector2(0, 8)
	theme_.set_stylebox("panel", "PanelContainer", panel)
	theme_.set_color("font_color", "Label", INK)
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#f5f8ff") if st != "pressed" else Color("#fff0f7")
		sb.border_color = Color("#d6e2fb") if st != "pressed" else PINK
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = Color("#ffb81c")
		theme_.set_stylebox(st, "Button", sb)
	theme_.set_color("font_color", "Button", INK)
	theme_.set_color("font_pressed_color", "Button", INK)
	theme_.set_color("font_hover_color", "Button", INK)
	theme_.set_color("font_hover_pressed_color", "Button", INK)
	theme_.set_color("font_disabled_color", "Button", Color(INK, 0.4))


func _tool_button(text: String, sig: Signal) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: sig.emit())
	tools.add_child(b)
	return b


func _overlay(root: Control) -> VBoxContainer:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme_
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.055, 0.14, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	add_child(root)
	return box


func _label(box: Container, text: String, size := 18, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _row(box: Container) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.alignment = FlowContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("h_separation", 8)
	r.add_theme_constant_override("v_separation", 6)
	box.add_child(r)
	return r


func _chip(row: Container, text: String, on: bool, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	row.add_child(b)
	return b


func _go(row: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PINK
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color("#c42c72")
	sb.shadow_offset = Vector2(0, 5)
	for st: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	for st: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, Color.WHITE)
	b.pressed.connect(cb)
	row.add_child(b)
	return b


# ------------------------------------------------------------------ menu

## The menu is the athlete's badge (scripts/menu.gd). No level to pick: an event starts at its
## highest open level. `app` and `level` are kept for callers; the badge does not need them.
func show_menu(save: Dictionary, _app := "", _level := 0) -> void:
	var nb = game.get("new_build") if game != null else null
	var build: String = ProjectSettings.get_setting("application/config/version", "")
	var note = game.get("version_note") if game != null else null
	menu.refresh(save, nb if nb is int else 0, build if build != "" else "dev", note if note is String else "")
	menu.visible = true
	compose.visible = false
	result.visible = false
	tools.visible = false


## Putting a routine together, for a level or in training (Routine.TRAINING).
func show_compose(app: String, lv: int, keys: Array) -> void:
	menu.visible = false
	result.visible = false
	tools.visible = true
	b_menu.visible = true
	floats.clear()
	compose.visible = true
	compose.open(app, lv, keys)


func show_play() -> void:
	menu.visible = false
	tools.visible = true
	result.visible = false
	b_menu.visible = true
	compose.visible = false
	floats.clear()
	shown = {}
	leaving.clear()


func show_result(title: String, score: String, d: String, e: String, medal: String, medal_color: Color, notes: PackedStringArray, can_next: bool, goal := "", opened := false, won := {}) -> void:
	for c in _result_box.get_children():
		c.queue_free()
	_label(_result_box, title, 32, BLUE)
	_label(_result_box, score, 48)
	if d != "":
		_label(_result_box, d + "      " + e, 18, MUTED)
	_label(_result_box, medal, 22, medal_color)
	if not won.is_empty() and medal_color != MUTED:
		_result_box.add_child(Wardrobe.StarRow.new(3, won.lit, 46.0))
	if goal != "":
		_label(_result_box, goal, 20, Color("#2e9d4a") if opened else PINK)
	var gifts: Array = [] if won.is_empty() else Wardrobe.opened(won.before, won.now)
	for g: Dictionary in gifts:
		_label(_result_box, "Nouveau dans ta garde-robe : %s !" % g.name, 20, Color("#2e9d4a"))
	if gifts.is_empty() and not won.is_empty() and won.now > won.before:
		_label(_result_box, Wardrobe.goal_text(won.now, Wardrobe.next_item(won.now)), 16, MUTED)
	for i in mini(6, notes.size()):
		_label(_result_box, notes[i], 15, MUTED)
	var r := _row(_result_box)
	_chip(r, "Recommencer", false, func() -> void: again_pressed.emit())
	_chip(r, "Changer ma combinaison", false, func() -> void: compose_pressed.emit())
	if can_next:
		_go(r, "Niveau suivant", func() -> void: next_pressed.emit())
	if not gifts.is_empty():
		_chip(r, "Ma tenue", false, func() -> void: wardrobe_pressed.emit())
	_chip(r, "Menu", false, func() -> void: menu_pressed.emit())
	result.visible = true
	menu.visible = false
	tools.visible = true
	b_menu.visible = false


func set_sound(on: bool) -> void:
	b_sound.text = "Son : " + ("oui" if on else "non")
	menu.set_sound(on)


func say(text: String, color: Color) -> void:
	for f: Dictionary in floats:
		f.y -= 36.0
	var keep: Array[Dictionary] = []
	for f: Dictionary in floats:
		if f.y > 100.0:
			keep.append(f)
	floats = keep.slice(-1)
	floats.append({"text": text, "color": color, "y": 142.0, "life": 1.2})


func tick(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for f: Dictionary in floats:
		f.life -= dt
		if f.life > 0.0:
			keep.append(f)
	floats = keep
	_tick_card(dt)
	board.queue_redraw()


## The column of cards ("la file"): the next gestures wait above the frame, small, and come down
## one after the other; the current one drops into the frame when it is due (as she slows down).
## On the floor they come down with the music and reach the frame on the beat.
## Guillaume, 2026-12-01: "voir les prochains gestes… les faire descendre de haut en bas".
func _tick_card(dt: float) -> void:
	shown_t += dt
	var keep: Array[Dictionary] = []
	for l: Dictionary in leaving:
		l.t += dt
		if l.t < LEAVE:
			keep.append(l)
	leaving = keep
	var ev: GymEvent = game.ev if game != null and game.state == "play" else null
	if ev == null:
		return
	if lane_ev != ev:
		lane.clear()
		leaving.clear()
		lane_ev = ev
		shown = {}
	var due := _due(ev)
	var want: Dictionary = ev.current() if due else {}
	if not is_same(want, shown):
		shown = want
		shown_t = 0.0
	# finished cards leave the column (a green pop, or a red slide when missed)
	for i: int in lane.keys():
		var done_cd: Dictionary = ev.cards[i]
		if done_cd.done:
			var l: Dictionary = lane[i]
			leaving.append({"cd": done_cd, "t": 0.0, "y": l.y, "s": l.s})
			lane.erase(i)
	var c := card_size()
	var k_ease := 1.0 - exp(-dt * 9.0)
	for k in QUEUE + 1:
		var i := ev.idx + k
		if i >= ev.cards.size():
			break
		var cd: Dictionary = ev.cards[i]
		if cd.done:
			continue
		var tgt := _slot(ev, cd, k, due)
		# what moves with the music goes straight there: any smoothing would be late on the beat
		var on_music: bool = ev is FloorEvent or (ev.musical() and k == 0)
		if on_music or not lane.has(i):
			lane[i] = {"y": tgt.x - (0.0 if on_music else c * 0.4), "s": tgt.y, "a": tgt.z if on_music else 0.0}
		else:
			var l: Dictionary = lane[i]
			var e := minf(1.0, k_ease * (1.8 if k == 0 and due else 1.0))
			l.y = lerpf(l.y, tgt.x, e)
			l.s = lerpf(l.s, tgt.y, e)
			l.a = lerpf(l.a, tgt.z, e)


func _due(ev: GymEvent) -> bool:
	if ev.current().is_empty():
		return false
	if ev is FloorEvent:
		return ev.near_beat()
	return ev.in_window() or ev.stroke_in or ev.timing_ok()


## Where a card of the column goes: (y in pixels, scale, alpha). k = place after the current card.
func _slot(ev: GymEvent, cd: Dictionary, k: int, due: bool) -> Vector3:
	var c := card_size()
	var rest := card_rest()
	var wait_y := rest.y - c * 0.98          # the first place above the frame
	var step := c * 0.76
	if ev is FloorEvent:
		# with the music: one place per card (two beats), in the frame on the beat
		var fe := ev as FloorEvent
		var u: float = (cd.time - fe.clock) / (2.0 * fe.beat)
		var y := rest.y - u * (rest.y - wait_y) if u < 1.0 else wait_y - (u - 1.0) * step
		var sc := lerpf(1.0, QSCALE, clampf(u, 0.0, 1.0)) - 0.05 * maxf(0.0, u - 1.0)
		return Vector3(y, sc, _fade(y, sc) * clampf(QUEUE + 0.5 - u, 0.0, 1.0))
	if ev.musical() and k == 0:
		# the current card waits just above, then comes down and is in the frame on the beat
		var u: float = clampf((cd.time - ev.clock) / (2.0 * ev.beat), 0.0, 1.0)
		var sc := lerpf(1.0, QSCALE, u)
		var y := rest.y - u * (rest.y - wait_y)
		return Vector3(y, sc, _fade(y, sc))
	if k == 0 and due:
		return Vector3(rest.y, 1.0, 1.0)
	var j := k - (1 if due else 0)
	var y2 := wait_y - j * step
	var sc2 := QSCALE - 0.05 * j
	return Vector3(y2, sc2, _fade(y2, sc2) * (1.0 if j < QUEUE else 0.0) * (0.95 - 0.15 * j))


## Cards fade out near the top of the screen (under the score boxes and the buttons).
func _fade(y: float, sc: float) -> float:
	var c := card_size()
	var top_px := 64.0 * board.size.y / maxf(1.0, lh)
	return clampf((y - c * 0.56 * sc - top_px) / (c * 0.3), 0.0, 1.0)


# ------------------------------------------------------------------ play overlay

## The logical space in the window: [offset, scale]. It fills the window: 400 units on the short side
## (at least 800 on the long one), so lw x lh is 800 x 400 in landscape, 400 x 800 in portrait.
func frame() -> Array:
	var sz := board.size
	var s := minf(sz.x, sz.y) / 400.0
	if sz.x >= sz.y:
		s = minf(sz.x / 800.0, sz.y / 400.0)
	else:
		s = minf(sz.x / 400.0, sz.y / 800.0)
	s = maxf(s, 0.01)
	lw = sz.x / s
	lh = sz.y / s
	return [Vector2.ZERO, s]


func portrait() -> bool:
	return lh > lw


## Top of the play overlay, under the Menu / Son buttons in portrait.
func top() -> float:
	return 40.0 if portrait() else 10.0


func to_logical(p: Vector2) -> Vector2:
	var f := frame()
	return (p - f[0]) / f[1]


func _box(r: Rect2, bg: Color, radius := 10.0, border := Color(0, 0, 0, 0), bw := 0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(radius))
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	board.draw_style_box(sb, r)


func _text(pos: Vector2, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 0, outline_color := Color.BLACK) -> void:
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		p.x -= width / 2.0
	if outline > 0:
		board.draw_string_outline(font, p, text, align, width, size, outline, outline_color)
	board.draw_string(font, p, text, align, width, size, color)


func _draw_board() -> void:
	if game == null:
		return
	var ev: GymEvent = game.ev
	var f := frame()
	board.draw_set_transform(f[0], 0.0, Vector2(f[1], f[1]))
	if ev != null and game.state != "menu":
		_draw_hud(ev)
	for fl: Dictionary in floats:
		var y: float = fl.y - (1.2 - fl.life) * 30.0
		var col: Color = fl.color
		col.a = minf(1.0, fl.life * 2.0)
		_text(Vector2(lw / 2.0, y + top() - 10.0 + (60.0 if portrait() else 0.0)), fl.text, 30, col, HORIZONTAL_ALIGNMENT_CENTER, lw - 40.0, 10, Color(0.06, 0.1, 0.24, col.a))
	board.draw_set_transform(Vector2.ZERO)
	if ev != null and game.state == "play":
		_draw_routine(ev)
		_draw_card_slot()
	_draw_trails()


func _draw_hud(ev: GymEvent) -> void:
	var y0 := top()
	var bw := minf(330.0, lw - 24.0)
	_box(Rect2(12, y0, bw, 34), Color(1, 1, 1, 0.9), 12)
	_text(Vector2(24, y0 + 23), "%s · %s · %s" % [Rules.app_name(ev.kind), "entraînement" if game.training else "niv. %d" % (ev.lv + 1), Rules.DIFFS[ev.diff].name], 15, INK)
	_box(Rect2(12, y0 + 40, bw, 30), Color(1, 1, 1, 0.9), 12)
	var last: bool = game.training or ev.lv + 1 >= Rules.levels_of(ev.kind).size()
	var goal := "" if last else "    Objectif %s" % Rules.fmt1(Rules.target(ev.kind, ev.lv))
	_text(Vector2(24, y0 + 61), "D %s    E %s%s" % [Rules.fmt(ev.d_score), Rules.fmt(ev.e_score), goal], 15, INK)
	if ev.streak >= 2:
		# perfect moves in a row: the music plays with more instruments too
		_box(Rect2(12, y0 + 76, 132, 26), Color(Rules.GOLD, 0.95), 13)
		_text(Vector2(24, y0 + 94), "En rythme × %d" % ev.streak, 15, INK)
	# in portrait the speed bar, the warnings and the big words go under the score boxes
	var mid := lw / 2.0
	var y1 := y0 + 80.0 if portrait() else 49.0
	if ev is VaultEvent:
		var v := ev as VaultEvent
		if v.phase in ["ready", "run"]:
			var q := clampf((v.v - 110.0) / 310.0, 0.0, 1.0)
			_text(Vector2(mid, y1 - 2), "VITESSE", 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 6, BLUE)
			_box(Rect2(mid - 110, y1 + 5, 220, 22), Color(1, 1, 1, 0.9), 11)
			var col := Color("#2e9d4a") if q > 0.75 else (Color("#ffb81c") if q > 0.4 else PINK)
			_box(Rect2(mid - 106, y1 + 9, maxf(10.0, 212.0 * q), 14), col, 7)
			if v.phase == "ready" or v.x < 200.0:
				var m := "Tape vite pour courir !" if v.phase == "ready" else "Tape, tape, tape !"
				_text(Vector2(mid, y1 + 76), m, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, lw - 20.0, 10, BLUE)
	if ev is BarsEvent:
		var b := ev as BarsEvent
		if b.misses > 0 and b.phase == "swing":
			if portrait():
				_text(Vector2(mid, y1 + 10), "Hésitations : %d/%d" % [b.misses, BarsEvent.MAX_MISSES], 18, Color("#ff8a8a"), HORIZONTAL_ALIGNMENT_CENTER, lw, 6, BLUE)
			else:
				_text(Vector2(350, 33), "Hésitations : %d/%d" % [b.misses, BarsEvent.MAX_MISSES], 15, Color("#ff8a8a"))
	if ev is FloorEvent:
		var fe := ev as FloorEvent
		if fe.phase == "play" and fe.clock < 4.0 * fe.beat:
			var i := floori(fe.clock / fe.beat)
			var m: String = ["Prête ?", "3", "2", "1"][clampi(i, 0, 3)]
			_text(Vector2(mid, y1 + 86), m, 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 12, BLUE)


# ------------------------------------------------------------------ the pancarte (screen pixels)

## Size of a pancarte and where its frame is: on the right, clear of the gymnast (at the bottom
## in landscape, lower down in portrait, under her); the next cards wait above it.
func card_size() -> float:
	var sz := board.size
	return clampf(minf(sz.x, sz.y) * 0.3, 110.0, 280.0)


func card_rest() -> Vector2:
	var sz := board.size
	var c := card_size()
	return Vector2(sz.x - c * 0.62 - 16.0, sz.y * 0.74 if sz.y > sz.x else sz.y - c * 0.62 - 28.0)


func _draw_card_slot() -> void:
	var ev: GymEvent = game.ev
	var c := card_size()
	var rest := card_rest()
	var due := _due(ev)
	# the frame where a card must be when its gesture is done
	var fr := Rect2(rest - Vector2(c, c * 1.12) / 2.0, Vector2(c, c * 1.12)).grow(c * 0.06)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.12)
	sb.set_corner_radius_all(int(c * 0.15))
	sb.border_color = Color(Rules.GOOD, 0.95) if due else Color(1, 1, 1, 0.5)
	sb.set_border_width_all(maxi(3, int(c * (0.045 if due else 0.025))))
	if ev.musical():
		_draw_beat(ev, fr, c)
	board.draw_style_box(sb, fr)
	# far cards first, so the nearer ones are drawn over them
	var keys := lane.keys()
	keys.sort()
	keys.reverse()
	for i: int in keys:
		var l: Dictionary = lane[i]
		var cd: Dictionary = ev.cards[i]
		var cur: bool = i == ev.idx and is_same(cd, shown)
		var shake := Vector2(sin(shown_t * 70.0) * 8.0, 0) if cd.flash > 0.0 and i == ev.idx else Vector2.ZERO
		var border := Color("#e11d48") if cd.flash > 0.0 and i == ev.idx else (PINK if cur or i == ev.idx else Color("#c7d4ef"))
		var ready := ev.armed and i == ev.idx
		if ready:
			border = Color("#2e9d4a")
		_draw_card(Vector2(rest.x, l.y) + shake, c * l.s, cd, l.a, border, false)
		if ready and l.a > 0.0:
			# drawn in advance: a green tick, she will do it by herself at the right moment
			var cs: float = c * l.s
			_mark(Vector2(rest.x + cs * 0.5, l.y - cs * 0.56), cs * 0.16, Color("#2e9d4a", l.a), "v")
	for lv: Dictionary in leaving:
		var k: float = lv.t / LEAVE
		var cd2: Dictionary = lv.cd
		var at := Vector2(rest.x, lv.y)
		if not cd2.missed:
			_draw_card(at, c * lv.s * (1.0 + 0.3 * k), cd2, 1.0 - k, Color("#2e9d4a"), true)
		else:
			_draw_card(at + Vector2(c * 1.4 * k * k, 0), c * lv.s, cd2, 1.0 - k, Color("#b04848"), false)


## The beat, seen: the frame throbs on every beat, and a ring closes on it during the last beat and a
## half before the move. The gesture is due when the ring touches the frame.
func _draw_beat(ev: GymEvent, fr: Rect2, c: float) -> void:
	var since := fposmod(ev.clock, ev.beat) / ev.beat
	var throb := StyleBoxFlat.new()
	throb.bg_color = Color(1, 1, 1, 0.28 * pow(1.0 - since, 3.0))
	throb.set_corner_radius_all(int(c * 0.17))
	board.draw_style_box(throb, fr.grow(c * 0.05))
	var cd := ev.current()
	if cd.is_empty():
		return
	var u: float = (cd.time - ev.clock) / (1.5 * ev.beat)
	if u < 0.0 or u > 1.0:
		return
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.set_corner_radius_all(int(c * (0.15 + 0.3 * u)))
	ring.border_color = Color(Rules.GOLD, 1.0 - u * u)
	ring.set_border_width_all(maxi(4, int(c * 0.045)))
	board.draw_style_box(ring, fr.grow(c * 0.45 * u))


## A pancarte: the gesture to draw, and the figure's name under it.
func _draw_card(center: Vector2, c: float, cd: Dictionary, alpha: float, border: Color, ok: bool) -> void:
	if alpha <= 0.0:
		return
	var w := c
	var h := c * 1.12
	var r := Rect2(center - Vector2(w, h) / 2.0, Vector2(w, h))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Color("#d8f7d8") if ok else Color.WHITE, alpha)
	sb.set_corner_radius_all(int(c * 0.12))
	sb.border_color = Color(border, alpha)
	sb.set_border_width_all(maxi(3, int(c * 0.035)))
	sb.shadow_color = Color(0.06, 0.1, 0.24, 0.35 * alpha)
	sb.shadow_size = int(c * 0.05)
	sb.shadow_offset = Vector2(0, c * 0.03)
	board.draw_style_box(sb, r)
	var icon := Rect2(r.position + Vector2(w * 0.17, h * 0.08), Vector2(w * 0.66, w * 0.66))
	var col := Color(Color("#2e9d4a") if ok else PINK, alpha)
	draw_gesture(board, cd.dir, icon, col, c * 0.06)
	var fs := int(c * (0.12 if String(cd.name).length() < 12 else 0.1))
	var tp := Vector2(center.x - w / 2.0, r.end.y - h * 0.1)
	board.draw_string(font, tp, cd.name, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(INK, alpha))


## Draws a gesture in a box: a fat arrow for a swipe, or the shape's line with a dot where to
## start and an arrowhead where to finish.
static func draw_gesture(ci: CanvasItem, dir: String, box: Rect2, col: Color, width: float) -> void:
	if not Gestures.is_shape(dir):
		var rot: float = {"U": 0.0, "R": PI / 2.0, "D": PI, "L": -PI / 2.0}.get(dir, 0.0)
		var s := box.size.x * 0.42
		var pts := PackedVector2Array()
		for p: Vector2 in [Vector2(0, -s), Vector2(s * 0.8, -s * 0.1), Vector2(s * 0.3, -s * 0.1), Vector2(s * 0.3, s),
				Vector2(-s * 0.3, s), Vector2(-s * 0.3, -s * 0.1), Vector2(-s * 0.8, -s * 0.1)]:
			pts.append(box.get_center() + p.rotated(rot))
		ci.draw_colored_polygon(pts, col)
		return
	var model: PackedVector2Array = Gestures.MODELS[dir][0]
	var inner := box.grow(-width)
	var line := PackedVector2Array()
	for p in model:
		line.append(inner.position + p * inner.size)
	ci.draw_polyline(line, col, width, true)
	ci.draw_circle(line[0], width * 1.1, Color("#2e9d4a", col.a))
	var tip := line[-1]
	var back := (line[-1] - line[maxi(0, line.size() - 3)]).normalized()
	var side := Vector2(-back.y, back.x)
	ci.draw_colored_polygon(PackedVector2Array([tip + back * width * 1.6, tip - back * width * 1.2 + side * width * 1.6,
		tip - back * width * 1.2 - side * width * 1.6]), col)


# ------------------------------------------------------------------ the finger's line

func _draw_trails() -> void:
	if game == null:
		return
	var w := clampf(minf(board.size.x, board.size.y) * 0.022, 8.0, 22.0)
	for tr: Dictionary in game.trails:
		var a: float = tr.life / Game.TRAIL_LIFE
		_draw_line(tr.pts, tr.col, a, w)
	if game.drawing and game.stroke.size() > 1:
		_draw_line(game.stroke, game.stroke_col, 1.0, w)


func _draw_line(pts: PackedVector2Array, col: Color, alpha: float, w: float) -> void:
	if pts.size() < 2:
		return
	var glow := PINK if col == Color.WHITE else col
	board.draw_polyline(pts, Color(glow, 0.45 * alpha), w * 1.9, true)
	board.draw_polyline(pts, Color(col, 0.95 * alpha), w, true)
	board.draw_circle(pts[-1], w * 0.75, Color(col, alpha))


# ------------------------------------------------------------------ the whole routine (screen pixels)

## Background, border and mark of a move in the strip: done (green ✓), missed (red ✗), current
## (pink), still to do (grey).
func _move_look(ev: GymEvent, i: int) -> Array:
	var cd: Dictionary = ev.cards[i]
	if cd.done and cd.missed:
		return [Color("#ffd9d9"), Color("#d23b3b"), "x"]
	if cd.done:
		return [Color("#d8f7d8"), Color("#2e9d4a"), "v"]
	if i == ev.idx:
		return [Color.WHITE, PINK, ""]
	return [Color(1, 1, 1, 0.82), Color("#c7d4ef"), ""]


## A round mark on a card: a tick (sym "v") or a cross ("x").
func _mark(at: Vector2, r: float, col: Color, sym: String) -> void:
	board.draw_circle(at, r, col)
	var w := r * 0.3
	if sym == "v":
		board.draw_polyline(PackedVector2Array([at + Vector2(-r * 0.5, 0), at + Vector2(-r * 0.12, r * 0.4), at + Vector2(r * 0.52, -r * 0.42)]), Color.WHITE, w, true)
	else:
		board.draw_line(at + Vector2(-r * 0.4, -r * 0.4), at + Vector2(r * 0.4, r * 0.4), Color.WHITE, w, true)
		board.draw_line(at + Vector2(r * 0.4, -r * 0.4), at + Vector2(-r * 0.4, r * 0.4), Color.WHITE, w, true)


## The whole routine in a strip at the bottom of the screen: one small card per move, in order,
## numbered, with its gesture and its name. Guillaume and Constance, 2026-12-13 ("une liste avec
## tous les mouvements", picked from two mockups). In landscape it stays left of the frame.
func _draw_routine(ev: GymEvent) -> void:
	var sz := board.size
	var n := ev.cards.size()
	if n == 0:
		return
	var pad := minf(sz.x, sz.y) * 0.03
	var room := sz.x - 2.0 * pad
	if sz.x >= sz.y:
		var c := card_size()
		room = card_rest().x - c * 0.62 - 2.0 * pad
	var gap := minf(sz.x, sz.y) * 0.012
	var w := minf(minf(sz.x, sz.y) * 0.16, (room - gap * (n - 1)) / n)
	var fs := int(maxf(w * 0.17, minf(sz.x, sz.y) * 0.022))
	var h := w * 0.8 + fs * 2.3
	var total := w * n + gap * (n - 1)
	var x0 := pad + (room - total) / 2.0
	var y0 := sz.y - h - (sz.y * 0.025 if sz.y > sz.x else pad * 0.6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.1, 0.24, 0.55)
	bg.set_corner_radius_all(int(w * 0.22))
	board.draw_style_box(bg, Rect2(x0 - gap * 1.5, y0 - gap * 1.5 - h * 0.08, total + gap * 3.0, h + gap * 3.0 + h * 0.08))
	for i in n:
		var cd: Dictionary = ev.cards[i]
		var look := _move_look(ev, i)
		var cur: bool = i == ev.idx and not cd.done
		var r := Rect2(x0 + i * (w + gap), y0, w, h)
		if cur:
			r = r.grow(w * 0.05)
			r.position.y -= h * 0.08
		var sb := StyleBoxFlat.new()
		sb.bg_color = look[0]
		sb.set_corner_radius_all(int(w * 0.14))
		sb.border_color = Color("#2e9d4a") if cur and ev.armed else look[1]
		sb.set_border_width_all(maxi(2, int(w * (0.07 if cur else 0.035))))
		board.draw_style_box(sb, r)
		var icon := Rect2(r.position + Vector2(r.size.x * 0.2, r.size.x * 0.12), Vector2(r.size.x * 0.6, r.size.x * 0.6))
		var ic: Color = look[1] if cd.done else (PINK if cur else Color("#8a97bd"))
		draw_gesture(board, cd.dir, icon, ic, r.size.x * 0.07)
		# a long word gets a smaller font so it stays inside its card
		var tfs := fs
		for word: String in String(cd.name).split(" "):
			var ww := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x
			if ww > r.size.x - 6:
				tfs = maxi(6, int(tfs * (r.size.x - 6) / ww))
		var ty := icon.end.y + fs * 1.0
		board.draw_multiline_string(font, Vector2(r.position.x + 2, ty), cd.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4, tfs, 2, INK, TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY)
		board.draw_string(font, r.position + Vector2(w * 0.09, w * 0.2), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, int(w * 0.15), Color(INK, 0.55))
		if cd.done:
			_mark(r.position + Vector2(r.size.x - w * 0.1, w * 0.1), w * 0.16, look[1], look[2])
