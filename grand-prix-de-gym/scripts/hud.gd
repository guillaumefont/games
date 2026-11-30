class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: the menu, the result card, the score boxes, the gesture
## card ("pancarte"), the line the finger draws, and the words that pop up.
## The score boxes and words are drawn in the original 800 x 400 logical space, letterboxed in the
## window; the pancarte and the finger's line are drawn in screen pixels.
## One pancarte at a time slides in from the side when the gesture is due, as the gymnast slows
## down (Guillaume, 2026-11-30); on the floor it waits on the side while a ring closes in on the beat.

signal start_pressed
signal again_pressed
signal next_pressed
signal menu_pressed
signal sound_pressed
signal update_pressed
signal update_check_pressed
signal choice_changed(what: String, value: Variant)

const INK := Color("#1d2a4d")
const PINK := Color("#ff4f9a")
const MUTED := Color("#5a6890")
const BLUE := Color("#1f4fb0")

var game: Node                      ## the Game node (reads its state to draw)
var board := Control.new()
var menu := Control.new()
var result := Control.new()
var tools := HBoxContainer.new()
var b_menu: Button
var b_sound: Button
var floats: Array[Dictionary] = []
var font: Font
var theme_ := Theme.new()
var _menu_box: VBoxContainer
var _result_box: VBoxContainer
var shown := {}                     ## the card on screen
var shown_t := 0.0                  ## seconds since it came in
var leaving: Array[Dictionary] = [] ## cards going away: {cd, t}
const SLIDE := 0.22                 ## seconds for a pancarte to come in
const LEAVE := 0.4


func _init() -> void:
	font = ThemeDB.fallback_font
	_make_theme()
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_draw_board)
	add_child(board)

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

	_menu_box = _overlay(menu)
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

func show_menu(save: Dictionary, app: String, level: int) -> void:
	for c in _menu_box.get_children():
		c.queue_free()
	var title := _label(_menu_box, "Grand Prix de Gym", 40, BLUE)
	title.add_theme_color_override("font_color", BLUE)
	_label(_menu_box, "AGRÈS", 13, MUTED)
	var r := _row(_menu_box)
	for a: Dictionary in Rules.APPS:
		var id: String = a.id
		_chip(r, a.name, app == id, func() -> void: choice_changed.emit("app", id))
	_label(_menu_box, "NIVEAU", 13, MUTED)
	r = _row(_menu_box)
	var best: Array = save.best[app]
	for i in Rules.levels_of(app).size():
		var locked: bool = i >= int(save.unlocked[app])
		var txt := str(i + 1)
		if i < best.size() and best[i] != null and float(best[i]) > 0.0:
			txt += " · " + Rules.fmt(float(best[i]))
		var lv := i
		_chip(r, txt, level == i, func() -> void: choice_changed.emit("level", lv), locked)
	if level + 1 < Rules.levels_of(app).size():
		_label(_menu_box, "Objectif pour ouvrir le niveau %d : %s points" % [level + 2, Rules.fmt1(Rules.target(app, level))], 15, PINK)
	_label(_menu_box, "DIFFICULTÉ", 13, MUTED)
	r = _row(_menu_box)
	for i in Rules.DIFFS.size():
		var d := i
		_chip(r, Rules.DIFFS[i].name, int(save.diff) == i, func() -> void: choice_changed.emit("diff", d))
	_label(_menu_box, "JUSTAUCORPS", 13, MUTED)
	r = _row(_menu_box)
	for col: String in Rules.COLORS:
		var b := _chip(r, "    ", save.color == col, func() -> void: choice_changed.emit("color", col))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col)
		sb.set_corner_radius_all(16)
		sb.set_border_width_all(4)
		sb.border_color = PINK if save.color == col else Color.WHITE
		for st: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
	for a: Dictionary in Rules.APPS:
		if a.id == app:
			_label(_menu_box, a.how, 15, MUTED)
	var go := _row(_menu_box)
	_go(go, "Entrer en piste", func() -> void: start_pressed.emit())
	var nb = game.get("new_build") if game != null else null
	if nb is int and nb > 0:
		var up := _chip(_row(_menu_box), "Nouvelle version %d : touche pour relancer" % nb, false, func() -> void: update_pressed.emit())
		up.add_theme_color_override("font_color", PINK)
	var build: String = ProjectSettings.get_setting("application/config/version", "")
	var vtxt := "Version " + (build if build != "" else "dev")
	if not OS.has_feature("store"):
		var note: String = str(game.get("version_note")) if game != null and game.get("version_note") != null else ""
		vtxt += "  ·  " + (note if note != "" else "Chercher une mise à jour")
	var vb := Button.new()
	vb.text = vtxt
	vb.flat = true
	vb.focus_mode = Control.FOCUS_NONE
	vb.add_theme_font_size_override("font_size", 13)
	for st: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		vb.add_theme_color_override(st, MUTED)
	vb.disabled = OS.has_feature("store")
	vb.pressed.connect(func() -> void: update_check_pressed.emit())
	_menu_box.add_child(vb)
	menu.visible = true
	result.visible = false
	b_menu.visible = false


func show_play() -> void:
	menu.visible = false
	result.visible = false
	b_menu.visible = true
	floats.clear()
	shown = {}
	leaving.clear()


func show_result(title: String, score: String, d: String, e: String, medal: String, medal_color: Color, notes: PackedStringArray, can_next: bool, goal := "", opened := false) -> void:
	for c in _result_box.get_children():
		c.queue_free()
	_label(_result_box, title, 32, BLUE)
	_label(_result_box, score, 48)
	if d != "":
		_label(_result_box, d + "      " + e, 18, MUTED)
	_label(_result_box, medal, 22, medal_color)
	if goal != "":
		_label(_result_box, goal, 20, Color("#2e9d4a") if opened else PINK)
	for i in mini(6, notes.size()):
		_label(_result_box, notes[i], 15, MUTED)
	var r := _row(_result_box)
	_chip(r, "Recommencer", false, func() -> void: again_pressed.emit())
	if can_next:
		_go(r, "Niveau suivant", func() -> void: next_pressed.emit())
	_chip(r, "Menu", false, func() -> void: menu_pressed.emit())
	result.visible = true
	b_menu.visible = false


func set_sound(on: bool) -> void:
	b_sound.text = "Son : " + ("oui" if on else "non")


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


## Which card is on screen: the current one while its gesture is due (or being drawn).
func _tick_card(dt: float) -> void:
	shown_t += dt
	var keep: Array[Dictionary] = []
	for l: Dictionary in leaving:
		l.t += dt
		if l.t < LEAVE:
			keep.append(l)
	leaving = keep
	var want := {}
	var ev: GymEvent = game.ev if game != null and game.state == "play" else null
	if ev is FloorEvent:
		return                      # the floor's cards follow the music (_draw_floor_cards)
	if ev != null:
		var cd := ev.current()
		if not cd.is_empty() and (ev.in_window() or ev.stroke_in):
			want = cd
	if not is_same(want, shown):
		if not shown.is_empty():
			leaving.append({"cd": shown, "t": 0.0})
		shown = want
		shown_t = 0.0


# ------------------------------------------------------------------ play overlay

## Letterbox of the 800 x 400 logical space in the window: [offset, scale].
func frame() -> Array:
	var sz := board.size
	var s := minf(sz.x / Rules.W, sz.y / Rules.H)
	return [(sz - Vector2(Rules.W, Rules.H) * s) / 2.0, s]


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
		_draw_progress(ev)
	for fl: Dictionary in floats:
		var y: float = fl.y - (1.2 - fl.life) * 30.0
		var col: Color = fl.color
		col.a = minf(1.0, fl.life * 2.0)
		_text(Vector2(400, y), fl.text, 30, col, HORIZONTAL_ALIGNMENT_CENTER, 760.0, 10, Color(0.06, 0.1, 0.24, col.a))
	board.draw_set_transform(Vector2.ZERO)
	if ev != null and game.state == "play":
		if ev is FloorEvent:
			_draw_floor_cards(ev as FloorEvent)
		else:
			_draw_card_slot()
	_draw_trails()


func _draw_hud(ev: GymEvent) -> void:
	_box(Rect2(12, 10, 330, 34), Color(1, 1, 1, 0.9), 12)
	_text(Vector2(24, 33), "%s · niv. %d · %s" % [Rules.app_name(ev.kind), ev.lv + 1, Rules.DIFFS[ev.diff].name], 15, INK)
	_box(Rect2(12, 50, 330, 30), Color(1, 1, 1, 0.9), 12)
	var last := ev.lv + 1 >= Rules.levels_of(ev.kind).size()
	var goal := "" if last else "    Objectif %s" % Rules.fmt1(Rules.target(ev.kind, ev.lv))
	_text(Vector2(24, 71), "D %s    E %s%s" % [Rules.fmt(ev.d_score), Rules.fmt(ev.e_score), goal], 15, INK)
	if ev is VaultEvent:
		var v := ev as VaultEvent
		if v.phase in ["ready", "run"]:
			var q := clampf((v.v - 110.0) / 310.0, 0.0, 1.0)
			_text(Vector2(400, 49), "VITESSE", 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200.0)
			_box(Rect2(290, 54, 220, 22), Color(1, 1, 1, 0.9), 11)
			var col := Color("#2e9d4a") if q > 0.75 else (Color("#ffb81c") if q > 0.4 else PINK)
			_box(Rect2(294, 58, maxf(10.0, 212.0 * q), 14), col, 7)
			if v.phase == "ready" or v.x < 200.0:
				var m := "Tape vite pour courir !" if v.phase == "ready" else "Tape, tape, tape !"
				_text(Vector2(400, 125), m, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 700.0, 10, BLUE)
	if ev is BarsEvent:
		var b := ev as BarsEvent
		if b.misses > 0 and b.phase == "swing":
			_text(Vector2(350, 33), "Hésitations : %d/3" % b.misses, 15, Color("#ff8a8a"))
	if ev is FloorEvent:
		var fe := ev as FloorEvent
		if fe.phase == "play" and fe.clock < 4.0 * fe.beat:
			var i := floori(fe.clock / fe.beat)
			var m: String = ["Prête ?", "3", "2", "1"][clampi(i, 0, 3)]
			_text(Vector2(400, 135), m, 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 12, BLUE)


## A row of small dots under the score: one per gesture, green done, red missed, pink next.
func _draw_progress(ev: GymEvent) -> void:
	var n := ev.cards.size()
	for i in n:
		var cd: Dictionary = ev.cards[i]
		var c := Color(1, 1, 1, 0.75)
		if cd.done:
			c = Rules.BAD if cd.missed else Color("#2e9d4a")
		elif i == ev.idx:
			c = PINK
		var p := Vector2(24 + i * 20, 94)
		board.draw_circle(p, 7.0, Color(0.06, 0.1, 0.24, 0.6))
		board.draw_circle(p, 5.0 if i != ev.idx else 6.0, c)


# ------------------------------------------------------------------ the pancarte (screen pixels)

## Size of a pancarte and where it rests: on the right, at mid-height, clear of the gymnast.
func card_size() -> float:
	var sz := board.size
	return clampf(minf(sz.x, sz.y) * 0.3, 110.0, 280.0)


func card_rest() -> Vector2:
	var sz := board.size
	var c := card_size()
	return Vector2(sz.x - c * 0.62 - 16.0, sz.y * 0.5)


func _draw_card_slot() -> void:
	var c := card_size()
	var rest := card_rest()
	for l: Dictionary in leaving:
		var k: float = l.t / LEAVE
		var cd: Dictionary = l.cd
		if cd.done and not cd.missed:
			# done: a green pop
			_draw_card(rest, c * (1.0 + 0.3 * k), cd, 1.0 - k, Color("#2e9d4a"), true)
		else:
			# not done (late, or missed): slides back out
			_draw_card(rest + Vector2(c * 1.4 * k * k, 0), c, cd, 1.0 - k, Color("#b04848"), false)
	if not shown.is_empty():
		var k := clampf(shown_t / SLIDE, 0.0, 1.0)
		# ease out with a little overshoot
		var e := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2)
		var pos := rest + Vector2((1.0 - e) * (board.size.x - rest.x + c), 0)
		var shake := Vector2(sin(shown_t * 70.0) * 8.0, 0) if shown.flash > 0.0 else Vector2.ZERO
		var border := Color("#e11d48") if shown.flash > 0.0 else PINK
		_draw_card(pos + shake, c, shown, 1.0, border, false)


## Floor: each card waits at the side while a ring closes in on it; draw when the ring touches it.
func _draw_floor_cards(ev: FloorEvent) -> void:
	var c := card_size()
	var rest := card_rest()
	var lead := 2.0 * ev.beat
	var near := ev.near_beat()
	board.draw_arc(rest, c * 0.62, 0, TAU, 48, Color(Rules.GOOD, 0.95) if near else Color(1, 1, 1, 0.45), 8.0 if near else 4.0, true)
	for l: Dictionary in leaving:
		var k: float = l.t / LEAVE
		_draw_card(rest, c * (1.0 + 0.3 * k), l.cd, 1.0 - k, Color("#2e9d4a"), true)
	var cd := ev.current()
	if cd.is_empty() or ev.phase != "play":
		if not shown.is_empty():
			leaving.append({"cd": shown, "t": 0.0})
			shown = {}
		return
	var ahead: float = cd.time - ev.clock
	if not is_same(cd, shown):
		if not shown.is_empty() and shown.done and not shown.missed:
			leaving.append({"cd": shown, "t": 0.0})
		shown = cd
	if ahead > lead:
		return
	var k := clampf(1.0 - ahead / lead, 0.0, 1.0)
	var alpha := clampf(k * 3.0, 0.0, 1.0)
	var slide := clampf(k * 3.0, 0.0, 1.0)
	var pos := rest + Vector2((1.0 - slide) * (1.0 - slide) * (board.size.x - rest.x + c), 0)
	var border := Color("#e11d48") if cd.flash > 0.0 else PINK
	_draw_card(pos, c, cd, alpha, border, false)
	# the ring closes in: it touches the card on the beat
	var r := c * 0.62 * (1.0 + 1.6 * maxf(0.0, ahead) / lead)
	board.draw_arc(rest, r, 0, TAU, 64, Color(Rules.GOLD, alpha), 7.0, true)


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
