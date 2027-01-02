class_name ComposePanel
extends Control
## The screen where the player puts her routine together (see Routine): at the bottom the routine
## itself, in order, then every move with its gesture and what it is worth. Tap a move: it goes at the
## end of the routine. In the routine: drag a card to move it, tap it to take it out.
## In training, tabs choose the apparatus; in competition the level and the score to beat are shown.

signal app_pressed(kind: String)
signal changed(keys: Array)
signal go_pressed

var app := ""
var lv := Routine.TRAINING
var keys: Array = []
var strip := Strip.new()
var _tabs := HBoxContainer.new()
var _title := Label.new()
var _hint := Label.new()
var _panel := PanelContainer.new()
var _grid := GridContainer.new()
var _score := Label.new()
var _reset := Button.new()
var _go := Button.new()
var _font: Font = MenuScreen._font("res://fonts/Fredoka-700.ttf")


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_tabs.mouse_filter = MOUSE_FILTER_IGNORE
	_tabs.add_theme_constant_override("separation", 8)
	add_child(_tabs)
	for a: Dictionary in Rules.APPS:
		var b := _button(_tabs, MenuScreen.short_name(a.id), func() -> void:
			if app != a.id:
				app_pressed.emit(a.id))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.set_meta("app", a.id)
	for l: Label in [_title, _hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = MOUSE_FILTER_IGNORE
		_text(l, 40 if l == _title else 26, Color.WHITE)
		l.add_theme_color_override("font_outline_color", MenuScreen.NIGHT)
		l.add_theme_constant_override("outline_size", 10)
		add_child(l)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_panel.add_theme_stylebox_override("panel", MenuScreen._sb(Color(MenuScreen.NIGHT, 0.82), 28, 12))
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	strip.panel = self
	strip.font = _font
	col.add_child(strip)
	var row := HBoxContainer.new()
	col.add_child(row)
	_text(_score, 26, Rules.GOLD)
	_score.size_flags_horizontal = SIZE_EXPAND_FILL
	_score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_score)
	_reset = _button(row, "", func() -> void:
		_set_keys(Routine.clean(app, [], lv) if lv == Routine.TRAINING else Routine.suggested(app, lv)))
	_style(_reset, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.3), Color.WHITE, 22)
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(_grid)
	_go = _button(col, "C'est parti !", func() -> void: go_pressed.emit())
	_go.custom_minimum_size.y = 76
	_style(_go, MenuScreen.PINK, MenuScreen.PINK, Color.WHITE, 40)
	resized.connect(_layout)


func _text(c: Control, font_size: int, color: Color) -> void:
	c.add_theme_font_override("font", _font)
	c.add_theme_font_size_override("font_size", font_size)
	c.add_theme_color_override("font_color", color)


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _style(b: Button, bg: Color, border: Color, font_color: Color, font_size: int) -> void:
	for st: String in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, MenuScreen._sb(bg, 18, 8, border, 4))
	b.add_theme_stylebox_override("pressed", MenuScreen._sb(bg.lerp(Color("#ff9cc8"), 0.5), 18, 8, MenuScreen.PINK, 4))
	_text(b, font_size, font_color)
	for st: String in ["font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(st, font_color)


## Shows the screen for an apparatus, at a level or in training, from the routine `start`.
func open(kind: String, level: int, start: Array) -> void:
	app = kind
	lv = level
	keys = start.duplicate()
	var free := lv == Routine.TRAINING
	_tabs.visible = free
	_title.visible = not free
	_title.text = "%s · niveau %d" % [Rules.app_name(app), lv + 1]
	_reset.text = "Tout effacer" if free else "Conseil"
	for b: Button in _tabs.get_children():
		var on: bool = b.get_meta("app") == app
		_style(b, MenuScreen.PINK if on else Color.WHITE, MenuScreen.PINK if on else MenuScreen.ROW_LINE, Color.WHITE if on else MenuScreen.INK, 28)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for k: String in Routine.moves(app):
		var m := MoveButton.new()
		m.key = k
		m.move = Rules.table(app)[k]
		m.font = _font
		if not Routine.is_open(app, k, lv):
			m.opens = Routine.opens_at(app, k) + 1
			m.disabled = true
		m.pressed.connect(func() -> void: add(k))
		_grid.add_child(m)
	_refresh()
	_layout()


## How many of the keys are figures (not the dismount).
func figures() -> int:
	return keys.size() - (1 if Routine.has_dismount(app) else 0)


func full() -> bool:
	return figures() >= Routine.slots(app, lv)


## A move was tapped: to the end of the routine, or in place of the dismount.
func add(key: String) -> void:
	if not Routine.is_open(app, key, lv):
		return
	var out := keys.duplicate()
	if Routine.has_dismount(app) and Routine.is_dismount(key):
		out[-1] = key
	elif full():
		return
	else:
		out.insert(figures(), key)
	_set_keys(out)


func remove(i: int) -> void:
	if i >= 0 and i < figures():
		var out := keys.duplicate()
		out.remove_at(i)
		_set_keys(out)


func move(from: int, to: int) -> void:
	to = clampi(to, 0, figures() - 1)
	if from != to and from >= 0 and from < figures():
		var out := keys.duplicate()
		var k: String = out[from]
		out.remove_at(from)
		out.insert(to, k)
		_set_keys(out)


func _set_keys(k: Array) -> void:
	keys = k
	_refresh()
	changed.emit(keys)


func _refresh() -> void:
	var ok := Routine.ready(app, keys)
	_go.disabled = not ok
	_go.modulate.a = 1.0 if ok else 0.45
	var d := Rules.routine_d(app, keys)
	_score.text = "Difficulté " + Rules.fmt1(d)
	_hint.text = "Touche les figures dans l'ordre que tu veux" if figures() < 2 else "Glisse une carte pour la déplacer, touche-la pour l'enlever"
	if lv != Routine.TRAINING:
		_score.text += "   Note max " + Rules.fmt1(d + 10.0)
		if lv + 1 < Rules.levels_of(app).size():
			var need := Rules.target(app, lv)
			_hint.text = "Objectif : %s" % Rules.fmt1(need)
			if d + 10.0 < need:
				_hint.text += "\nTrop facile : mets des figures plus difficiles"
			else:
				_hint.text += "\nPlus c'est difficile, plus tu peux marquer de points"
	for m: MoveButton in _grid.get_children():
		var end: bool = Routine.has_dismount(app) and Routine.is_dismount(m.key)
		m.chosen = end and keys[-1] == m.key
		m.faded = not end and full()
		m.queue_redraw()
	strip.queue_redraw()


func _layout() -> void:
	if size.x <= 0.0 or app == "":
		return
	var tall := size.y > size.x
	# the Menu / Son buttons are at the top right: under them on a phone, beside on a computer
	_tabs.position = Vector2(12, 64 if tall else 10)
	_tabs.size = Vector2(size.x - 24 if tall else size.x - 340, 62)
	_title.position = _tabs.position
	_title.size = _tabs.size
	_hint.position = Vector2(12, _tabs.position.y + 74)
	_hint.size = Vector2(size.x - 24, 40)
	var n := _grid.get_child_count()
	_grid.columns = (4 if n > 6 else (2 if n == 4 else 3)) if tall else n
	var width := size.x - 48.0 if tall else minf(size.x - 48.0, 1180.0)
	var bw := floorf((width - 8.0 * (_grid.columns - 1)) / _grid.columns)
	for m: MoveButton in _grid.get_children():
		m.custom_minimum_size = Vector2(bw if tall else minf(bw, 170.0), 112 if tall else 104)
	strip.custom_minimum_size = Vector2(width, 112 if tall else 100)
	_go.custom_minimum_size.y = 76 if tall else 58
	_panel.reset_size()
	var ms := _panel.get_combined_minimum_size()
	_panel.size = ms
	_panel.position = Vector2((size.x - ms.x) / 2.0, size.y - ms.y - (24.0 if tall else 8.0))


## The routine: one place per figure, numbered, and the dismount at the end.
class Strip extends Control:
	const GAP := 6.0
	const TAP := 12.0               ## pixels: less is a tap, more is a drag
	var panel: ComposePanel
	var font: Font
	var held := -1                  ## the card under the finger
	var from_x := 0.0
	var at_x := 0.0
	var dragging := false

	func places() -> int:
		return Routine.slots(panel.app, panel.lv) + (1 if Routine.has_dismount(panel.app) else 0)

	func card_w() -> float:
		return minf(100.0, (size.x - GAP * (places() - 1)) / places())

	## Left side of a place. The dismount (the last place) is always at the end.
	func place_x(i: int) -> float:
		var w := card_w()
		return (size.x - places() * w - (places() - 1) * GAP) / 2.0 + i * (w + GAP)

	func place_at(x: float) -> int:
		return floori((x - place_x(0)) / (card_w() + GAP))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				var i := place_at(e.position.x)
				held = i if i >= 0 and i < panel.figures() else -1
				from_x = e.position.x
				at_x = from_x
				dragging = false
			elif held >= 0:
				var i := held
				var tapped := not dragging
				held = -1
				dragging = false
				if tapped:
					panel.remove(i)
			queue_redraw()
			accept_event()
		elif e is InputEventMouseMotion and held >= 0:
			at_x = e.position.x
			dragging = dragging or absf(at_x - from_x) > TAP
			if dragging:
				var to := clampi(place_at(at_x), 0, panel.figures() - 1)
				panel.move(held, to)
				held = to
			queue_redraw()
			accept_event()

	func _draw() -> void:
		var w := card_w()
		var n := panel.figures()
		for i in places():
			var r := Rect2(place_x(i), 0, w, size.y)
			var last := Routine.has_dismount(panel.app) and i == places() - 1
			draw_style_box(MenuScreen._sb(Color(1, 1, 1, 0.07), 14, 0, Color(1, 1, 1, 0.35), 2), r)
			if last:
				_card(r, panel.keys[-1], "fin", false)
			elif i < n:
				if not (dragging and i == held):
					_card(r, panel.keys[i], str(i + 1), false)
			else:
				draw_string(font, Vector2(r.position.x, size.y * 0.6), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, w, 26, Color(1, 1, 1, 0.45))
		if dragging and held >= 0 and held < n:
			_card(Rect2(clampf(at_x - w / 2.0, 0.0, size.x - w), -6.0, w, size.y), panel.keys[held], str(held + 1), true)

	func _card(r: Rect2, key: String, num: String, lifted: bool) -> void:
		var mv: Dictionary = Rules.table(panel.app)[key]
		draw_style_box(MenuScreen._sb(Color("#fff0f7") if lifted else Color.WHITE, 14, 0, MenuScreen.PINK, 4 if lifted else 3), r)
		var s := minf(r.size.x * 0.56, r.size.y * 0.44)
		Hud.draw_gesture(self, mv.dir, Rect2(r.position + Vector2((r.size.x - s) / 2.0, r.size.y * 0.17), Vector2(s, s)), MenuScreen.PINK, 5.0)
		draw_string(font, r.position + Vector2(7, 18), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MenuScreen.MUTED)
		var fs := 15
		for word: String in String(mv.name).split(" "):
			while fs > 9 and font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 8.0:
				fs -= 1
		var lines := 2 if font.get_string_size(mv.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 8.0 else 1
		draw_multiline_string(font, r.position + Vector2(4, r.size.y - (fs + 11.0 if lines == 2 else 16.0)), mv.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, fs, 2, MenuScreen.INK)


## One move to pick: its gesture, its name and what it is worth (or the level that opens it).
class MoveButton extends Button:
	var key := ""
	var move := {}
	var chosen := false             ## the dismount of the routine
	var faded := false              ## no place left
	var opens := 0                  ## > 0: closed until this level
	var font: Font

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _draw() -> void:
		var green := Color("#2e9d4a")
		var down := is_pressed()
		var a := 0.45 if opens > 0 else (0.6 if faded else 1.0)
		var bg := Color("#d8f7d8") if chosen else (Color("#ffe3f0") if down else Color.WHITE)
		var line := green if chosen else (MenuScreen.PINK if down else MenuScreen.ROW_LINE)
		draw_style_box(MenuScreen._sb(Color(bg, a), 18, 0, Color(line, a), 4), Rect2(Vector2.ZERO, size))
		var fs := 21
		var w := font.get_string_size(move.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > size.x - 14.0:
			fs = maxi(12, int(fs * (size.x - 14.0) / w))
		var s := size.y * 0.48
		Hud.draw_gesture(self, move.dir, Rect2((size.x - s) / 2.0, size.y * 0.12, s, s), Color(green if chosen else MenuScreen.PINK, a), 6.0)
		draw_string(font, Vector2(4, size.y - 14.0), move.name, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, fs, Color(MenuScreen.INK, a))
		var tag := "niv. %d" % opens if opens > 0 else "+" + Rules.fmt1(move.val)
		draw_string(font, Vector2(size.x - 70.0, 24), tag, HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 17, Color.WHITE if opens > 0 else MenuScreen.MUTED)
