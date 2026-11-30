class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: the menu, the result card, the score boxes, the gesture
## cards ("pancartes") or the floor's rhythm track, and the words that pop up.
## The play overlay is drawn in logical units: the short side of the window is 400 units, so the
## play area is 800 x 400 in landscape and about 400 x 800 in portrait (the game's normal way).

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
var lw := 800.0                     ## logical size of the window this frame (see frame())
var lh := 400.0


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
	board.queue_redraw()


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


func _arrow(c: Vector2, dir: String, s: float, col: Color) -> void:
	var rot: float = {"U": 0.0, "R": PI / 2.0, "D": PI, "L": -PI / 2.0}[dir]
	var pts := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -s), Vector2(s * 0.8, -s * 0.1), Vector2(s * 0.3, -s * 0.1), Vector2(s * 0.3, s),
			Vector2(-s * 0.3, s), Vector2(-s * 0.3, -s * 0.1), Vector2(-s * 0.8, -s * 0.1)]:
		pts.append(c + p.rotated(rot))
	board.draw_colored_polygon(pts, col)


func _draw_board() -> void:
	if game == null:
		return
	var ev: GymEvent = game.ev
	var f := frame()
	board.draw_set_transform(f[0], 0.0, Vector2(f[1], f[1]))
	if ev != null and game.state != "menu":
		_draw_hud(ev)
		if ev is FloorEvent:
			_draw_rhythm(ev as FloorEvent)
		else:
			_draw_cards(ev)
	for fl: Dictionary in floats:
		var y: float = fl.y - (1.2 - fl.life) * 30.0
		var col: Color = fl.color
		col.a = minf(1.0, fl.life * 2.0)
		_text(Vector2(lw / 2.0, y + top() - 10.0 + (60.0 if portrait() else 0.0)), fl.text, 30, col, HORIZONTAL_ALIGNMENT_CENTER, lw - 40.0, 10, Color(0.06, 0.1, 0.24, col.a))
	board.draw_set_transform(Vector2.ZERO)


func _draw_hud(ev: GymEvent) -> void:
	var y0 := top()
	var bw := minf(330.0, lw - 24.0)
	_box(Rect2(12, y0, bw, 34), Color(1, 1, 1, 0.9), 12)
	_text(Vector2(24, y0 + 23), "%s · niv. %d · %s" % [Rules.app_name(ev.kind), ev.lv + 1, Rules.DIFFS[ev.diff].name], 15, INK)
	_box(Rect2(12, y0 + 40, bw, 30), Color(1, 1, 1, 0.9), 12)
	var last := ev.lv + 1 >= Rules.levels_of(ev.kind).size()
	var goal := "" if last else "    Objectif %s" % Rules.fmt1(Rules.target(ev.kind, ev.lv))
	_text(Vector2(24, y0 + 61), "D %s    E %s%s" % [Rules.fmt(ev.d_score), Rules.fmt(ev.e_score), goal], 15, INK)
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
				_text(Vector2(mid, y1 + 10), "Hésitations : %d/3" % b.misses, 18, Color("#ff8a8a"), HORIZONTAL_ALIGNMENT_CENTER, lw, 6, BLUE)
			else:
				_text(Vector2(350, 33), "Hésitations : %d/3" % b.misses, 15, Color("#ff8a8a"))
	if ev is FloorEvent:
		var fe := ev as FloorEvent
		if fe.phase == "play" and fe.clock < 4.0 * fe.beat:
			var i := floori(fe.clock / fe.beat)
			var m: String = ["Prête ?", "3", "2", "1"][clampi(i, 0, 3)]
			_text(Vector2(mid, y1 + 86), m, 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 12, BLUE)


## Bottom of the cards: a bit above the edge of the screen in portrait (thumbs, rounded corners).
func _bottom() -> float:
	return lh - (24.0 if portrait() else 8.0)


func _draw_cards(ev: GymEvent) -> void:
	var n := ev.cards.size()
	var gap := 8.0
	# a narrow (portrait) screen puts long routines on two rows, so the cards stay big enough to read
	var per_row := n if n * 72.0 <= lw - 40.0 else ceili(n / 2.0)
	var rows := ceili(float(n) / per_row)
	var cw := minf(100.0, (lw - 40.0) / per_row - gap)
	for i in n:
		var row := i / per_row
		var in_row := mini(per_row, n - row * per_row)
		var x := (lw - (in_row * cw + (in_row - 1) * gap)) / 2.0 + (i - row * per_row) * (cw + gap)
		var y := _bottom() - 56.0 - (rows - 1 - row) * 66.0
		var cd: Dictionary = ev.cards[i]
		var cur := i == ev.idx and not ev.is_done()
		var dy := -6.0 if cur else 0.0
		var bg := Color.WHITE
		if cd.done:
			bg = Color("#ffd6d6") if cd.missed else Color("#d8f7d8")
		var border := Color("#e11d48") if cd.flash > 0.0 else (PINK if cur else Color("#c7d4ef"))
		_box(Rect2(x, y + dy, cw, 56), bg, 10, border, 4 if cur else 2)
		var ac := Color("#2e9d4a") if cd.done else (PINK if cur else INK)
		_arrow(Vector2(x + cw / 2.0, y + 20.0 + dy), cd.dir, 12.0, ac)
		_text(Vector2(x + cw / 2.0, y + 48.0 + dy), cd.name, 11 if cw < 80.0 else 12, INK, HORIZONTAL_ALIGNMENT_CENTER, cw)


func _draw_rhythm(ev: FloorEvent) -> void:
	const HIT_X := 80.0
	# the cards show about 2.8 s ahead whatever the width (so slower on a narrow portrait screen)
	var speed := (lw - 40.0 - HIT_X) / 2.8
	var y := _bottom() - 56.0
	_box(Rect2(24, y - 6, lw - 48, 66), Color(0.04, 0.08, 0.19, 0.8), 14)
	var near := ev.near_beat()
	_box(Rect2(HIT_X - 46, y - 3, 92, 60), Color(0, 0, 0, 0), 12, Rules.GOOD if near else Color(1, 1, 1, 0.55), 5 if near else 3)
	for cd: Dictionary in ev.cards:
		var cx: float = HIT_X + (cd.time - ev.clock) * speed
		if cx < 40.0 or cx > lw - 40.0:
			continue
		if cd.done and not cd.missed:
			continue
		var border := Color("#e11d48") if cd.flash > 0.0 else Color(0, 0, 0, 0)
		_box(Rect2(cx - 40, y + 1, 80, 52), Color("#ffd6d6") if cd.missed else Color.WHITE, 10, border, 3 if cd.flash > 0.0 else 0)
		_arrow(Vector2(cx, y + 20), cd.dir, 12.0, Color("#b04848") if cd.missed else PINK)
		_text(Vector2(cx, y + 46), cd.name, 11, INK, HORIZONTAL_ALIGNMENT_CENTER, 80.0)
