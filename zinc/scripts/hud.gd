class_name Hud
extends Control
## Over the table: the faint flipper and plunger marks during play, and the cards (title,
## pause, game over). The touches themselves are read by Game, so a card being open is what
## stops them from moving the flippers.

signal play_pressed
signal resume_pressed
signal quit_pressed
signal menu_pressed
signal back_pressed
signal option_changed(key: String, value: Variant)
signal update_pressed
signal board_pressed            # open the board picker
signal board_step(d: int)       # picker: previous (-1) / next (+1) board
signal board_play               # picker: play the board on show
signal board_back               # picker: back to the menu


var sim: Sim
var table_rect := Rect2()      # where the table view is, for placing the marks
var left_down := false
var right_down := false
var pull := 0.0
var plunger_ready := false
var plunger_left := false      # left-handed launch: the plunger is the left half
var demo := false
var card: Control = null
var card_kind := ""
var font: Font
var bold: FontVariation
var heavy: FontVariation


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://fonts/Inter-Variable.ttf")
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	heavy = FontVariation.new()
	heavy.base_font = font
	heavy.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 900}
	heavy.spacing_glyph = 4


func menu_open() -> bool:
	return card != null


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if sim == null or card != null or sim.state != "play" or demo:
		return
	var r := table_rect
	var y := r.end.y - 70
	# flipper marks at the bottom corners
	for i in 2:
		var down := left_down if i == 0 else right_down
		var cx := r.position.x + 70 if i == 0 else r.end.x - 70
		var col := Color(Stage.GREEN, 0.55 if down else 0.18)
		draw_circle(Vector2(cx, y), 34, col)
		var s := 1.0 if i == 0 else -1.0
		var pts := PackedVector2Array([Vector2(cx - 16 * s, y - 6), Vector2(cx + 16 * s, y + 6), Vector2(cx - 16 * s, y + 10)])
		draw_colored_polygon(pts, Color(Stage.PAPER, 0.9))
	# the plunger: a gauge on the right while the ball waits
	if plunger_ready:
		var gx := r.position.x + 26 if plunger_left else r.end.x - 26
		var gh := 220.0
		var top := y - 60 - gh
		var bar := Rect2(gx - 9, top, 18, gh)
		draw_rect(bar, Color(Stage.NAVY, 0.25))
		draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x, gh * pull), Color(Stage.RED, 0.9))
		var t := "HOLD" if pull <= 0.0 else "%d%%" % int(pull * 100)
		var tw := bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(bold, Vector2(gx - tw * 0.5, top - 10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Stage.NAVY)


# ---------------------------------------------------------------- cards

func close_card() -> void:
	if card != null:
		card.queue_free()
	card = null
	card_kind = ""
	_boards_panel = null
	_swipe.clear()


func _card(kind: String) -> VBoxContainer:
	close_card()
	card_kind = kind
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Stage.PAPER, 0.97)
	sb.set_corner_radius_all(22)
	sb.border_color = Stage.GREEN
	sb.set_border_width_all(3)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 28
	sb.content_margin_bottom = 30
	sb.shadow_color = Color(0, 0, 0, 0.12)
	sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	card = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	# fit the content both ways: a card never shrinks by itself when its content does (a long
	# update note replaced by a short one left the menu tall and half empty)
	panel.resized.connect(_place_card)
	panel.minimum_size_changed.connect(_place_card)
	_place_card.call_deferred()
	return box


func _place_card() -> void:
	if card == null:
		return
	if card_kind == "boards":
		_place_boards()
		return
	var w := minf(table_rect.size.x - 60, 520)
	card.custom_minimum_size.x = w
	card.size = card.get_combined_minimum_size()
	card.position = table_rect.get_center() - card.size * 0.5 + Vector2(0, -table_rect.size.y * 0.06)


func _label(box: Control, text: String, fs: int, c: Color, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", f if f != null else bold)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	box.add_child(l)
	return l


func _button(box: Control, text: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 74 if primary else 60)
	b.add_theme_font_override("font", heavy if primary else bold)
	b.add_theme_font_size_override("font_size", 30 if primary else 24)
	# GREEN, never GREEN_DARK: that one is the cabinet's colour, and a look may make it as pale as the card
	var fg := Stage.PAPER if primary else Stage.GREEN
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, fg)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = (Stage.GREEN if primary else Color(Stage.GREEN, 0.0))
		if st == "pressed":
			sb.bg_color = Stage.GREEN.darkened(0.2) if primary else Color(Stage.GREEN, 0.15)
		sb.border_color = Stage.GREEN
		sb.set_border_width_all(0 if primary else 2)
		sb.set_corner_radius_all(37 if primary else 30)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func _scores(box: Control, highs: Array, mark: int) -> void:
	if highs.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(grid)
	for i in mini(5, highs.size()):
		var c := Stage.RED if i == mark else Stage.NAVY
		var a := Label.new()
		a.text = "%d." % (i + 1)
		a.add_theme_font_override("font", bold)
		a.add_theme_font_size_override("font_size", 22)
		a.add_theme_color_override("font_color", c)
		grid.add_child(a)
		var b := Label.new()
		b.text = Sim._fmt(int(highs[i]))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_theme_font_override("font", heavy if i == mark else bold)
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_color_override("font_color", c)
		grid.add_child(b)


func show_title(highs: Array) -> void:
	var box := _card("title")
	_label(box, "ZINC", 76, Stage.GREEN, heavy)
	_label(box, "A pinball table, three balls a game.", 22, Stage.NAVY)
	_button(box, "PLAY", true, func(): play_pressed.emit())
	_button(box, "BOARD: " + board_name, false, func(): board_pressed.emit())
	_button(box, "MENU", false, func(): menu_pressed.emit())
	_label(box, "Touch the left or right half to flip.\nHold the %s half to pull the plunger." % ("left" if plunger_left else "right") + "\nSlide a finger up to nudge (not too often).", 19, Color(Stage.NAVY, 0.8), bold)
	if not highs.is_empty():
		_label(box, "BEST SCORES", 18, Stage.RED, heavy)
		_scores(box, highs, -1)


func show_pause() -> void:
	var box := _card("pause")
	_label(box, "PAUSED", 44, Stage.GREEN, heavy)
	_button(box, "RESUME", true, func(): resume_pressed.emit())
	_button(box, "MENU", false, func(): menu_pressed.emit())
	_button(box, "END GAME", false, func(): quit_pressed.emit())


func show_over(score: int, highs: Array, rank: int, match_no: int, matched: bool) -> void:
	var box := _card("over")
	_label(box, "GAME OVER", 40, Stage.GREEN, heavy)
	_label(box, Sim._fmt(score), 54, Stage.NAVY, heavy)
	if rank == 0:
		_label(box, "NEW HIGH SCORE", 22, Stage.RED, heavy)
	_label(box, "MATCH %02d%s" % [match_no, "  ·  FREE GAME!" if matched else ""], 20, Stage.RED if matched else Color(Stage.NAVY, 0.7), bold)
	_scores(box, highs, rank)
	_button(box, "PLAY AGAIN", true, func(): play_pressed.emit())


# ---------------------------------------------------------------- menu

var update_note: Label = null   # the update check's line, rewritten as the check goes
var menu_from := ""              # "title" or "pause": where BACK goes


## The menu (from the title or the pause card): the board, the options, the build and a
## check for updates. `o`: volume 0..1, music 0..1, buzz, show_buzz, left, shake, board, build, status,
## can_update, note.
func show_menu(o: Dictionary, from: String) -> void:
	menu_from = from
	var box := _card("menu")
	box.add_theme_constant_override("separation", 10)
	_label(box, "MENU", 44, Stage.GREEN, heavy)

	_section(box, "BOARD")
	for b in Boards.menu():
		if b.id == str(o.get("board", Boards.DEFAULT)):
			_board(box, b)

	_section(box, "OPTIONS")
	_level(box, "Sound", "volume", float(o.get("volume", 1.0)))
	_level(box, "Music", "music", float(o.get("music", 0.7)))
	if o.get("show_buzz", false):
		_toggle(_row(box, "Vibration"), ["OFF", "ON"], 1 if o.get("buzz", true) else 0, func(i): option_changed.emit("buzz", i == 1))
	_toggle(_row(box, "Plunger hand"), ["LEFT", "RIGHT"], 0 if o.get("left", false) else 1, func(i): option_changed.emit("left", i == 0))
	_toggle(_row(box, "Table shake"), ["OFF", "ON"], 1 if o.get("shake", true) else 0, func(i): option_changed.emit("shake", i == 1))

	_section(box, "BUILD")
	var b_row := _row(box, build_name(str(o.get("build", ""))))
	(b_row.get_child(0) as Label).add_theme_font_override("font", heavy)
	var tag := Label.new()
	tag.text = build_tag(str(o.get("build", "")))
	tag.add_theme_font_override("font", bold)
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", Color(Stage.NAVY, 0.6))
	b_row.add_child(tag)
	if o.get("can_update", false):
		_button(box, str(o.get("update_label", "CHECK FOR UPDATES")), false, func(): update_pressed.emit())
	update_note = _label(box, str(o.get("note", "")), 18, Color(Stage.NAVY, 0.7), bold)
	update_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_note.visible = update_note.text != ""
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	box.add_child(gap)
	_button(box, "BACK", true, func(): back_pressed.emit())


func set_update_note(t: String) -> void:
	if card_kind == "menu" and is_instance_valid(update_note):
		update_note.text = t
		update_note.visible = t != ""


## "b132 pr423 abc1234" -> "Build 132"; a build without CI stamps is a dev build.
static func build_name(id: String) -> String:
	var parts := id.split(" ", false)
	if parts.is_empty() or not parts[0].begins_with("b") or not parts[0].substr(1).is_valid_int():
		return "Dev build"
	return "Build " + parts[0].substr(1)


static func build_tag(id: String) -> String:
	var parts := id.split(" ", false)
	if parts.size() < 2:
		return ""
	var bits := []
	for p in parts.slice(1):
		bits.append("PR " + p.substr(2) if p.begins_with("pr") else p)
	return " · ".join(bits)


static func _pct(v: float) -> String:
	return "OFF" if v <= 0.001 else "%d%%" % int(round(v * 100))


func _section(box: Control, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	var l := _label(box, text, 16, Stage.RED, heavy)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var rule := ColorRect.new()
	rule.color = Color(Stage.GREEN, 0.25)
	rule.custom_minimum_size.y = 2
	box.add_child(rule)


## A settings row: the name on the left, controls added on the right by the caller.
func _row(box: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 56
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", bold)
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Stage.NAVY)
	row.add_child(l)
	return row


## A two-way pill (segments), the chosen one filled green.
func _toggle(row: Control, names: Array, on: int, cb: Callable) -> void:
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(seg)
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(92, 48)
		b.add_theme_font_override("font", heavy if i == on else bold)
		b.add_theme_font_size_override("font_size", 18)
		var fg := Stage.PAPER if i == on else Stage.GREEN
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(st, fg)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Stage.GREEN if i == on else Color(Stage.GREEN, 0.15 if st == "pressed" else 0.0)
			sb.border_color = Stage.GREEN
			sb.set_border_width_all(2)
			var r := 24
			sb.corner_radius_top_left = r if i == 0 else 0
			sb.corner_radius_bottom_left = r if i == 0 else 0
			sb.corner_radius_top_right = r if i == names.size() - 1 else 0
			sb.corner_radius_bottom_right = r if i == names.size() - 1 else 0
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func():
			if i != on:
				cb.call(i))
		seg.add_child(b)


## A 0..1 level row (a slider and its percentage) for the option `key`.
func _level(box: Control, text: String, key: String, v: float) -> void:
	var row := _row(box, text)
	var pct := Label.new()
	pct.custom_minimum_size.x = 64
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.add_theme_font_override("font", bold)
	pct.add_theme_font_size_override("font_size", 20)
	pct.add_theme_color_override("font_color", Color(Stage.NAVY, 0.7))
	pct.text = _pct(v)
	var sl := _slider(v)
	row.add_child(sl)
	row.add_child(pct)
	sl.value_changed.connect(func(nv: float):
		pct.text = _pct(nv)
		option_changed.emit(key, nv))


func _slider(v: float) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = v
	sl.custom_minimum_size = Vector2(200, 48)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(Stage.GREEN, 0.18)
	track.set_corner_radius_all(5)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	sl.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate()
	fill.bg_color = Stage.GREEN
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _knob(30)
	sl.add_theme_icon_override("grabber", knob)
	sl.add_theme_icon_override("grabber_highlight", knob)
	sl.add_theme_icon_override("grabber_disabled", knob)
	return sl


## The slider's knob: a paper disc ringed in green.
static func _knob(d: int) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) * 0.5
	for y in d:
		for x in d:
			var r := Vector2(x - c, y - c).length()
			var a := clampf(c - r + 0.5, 0.0, 1.0)
			var col := Stage.GREEN if r > c - 4.0 else Stage.PAPER
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


## The board being played, in the menu: its name and what it holds; a tap opens the picker.
func _board(box: Control, b: Dictionary) -> void:
	var chosen := true
	var btn := Button.new()
	btn.custom_minimum_size.y = 84
	btn.clip_contents = true
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Stage.GREEN, 0.12 if chosen else 0.0)
		sb.border_color = Stage.GREEN if chosen else Color(Stage.GREEN, 0.4)
		sb.set_border_width_all(3 if chosen else 2)
		sb.set_corner_radius_all(18)
		btn.add_theme_stylebox_override(st, sb)
	btn.pressed.connect(func(): board_pressed.emit())
	box.add_child(btn)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 22)
	btn.add_child(m)
	# the button grows with its text (a long "about" wraps onto two lines)
	m.minimum_size_changed.connect(func(): btn.custom_minimum_size.y = maxf(84.0, m.get_combined_minimum_size().y + 20.0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var n := _label(col, b.name, 28, Stage.GREEN, heavy)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var a := _label(col, b.about, 17, Color(Stage.NAVY, 0.75), bold)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a.custom_minimum_size.x = 180
	var ch := _label(row, "CHANGE", 18, Stage.GREEN, heavy)
	ch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chev := Chevron.new()
	chev.custom_minimum_size = Vector2(22, 34)
	chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chev)


# ---------------------------------------------------------------- board picker

var board_name := "LE ZINC"      # the board being played, for the title card
var _boards_panel: PanelContainer = null
var _swipe := {}                 # touch index -> start position


## The board picker (Guillaume, 2026-12-10: "choose boards while seeing them"): the table above
## shows the board on show, live; this panel sits low on the screen, over the lower third that
## every board shares. Arrows or a swipe across the table step through the boards.
## `list`: Boards.menu(); `i`: the one on show; `highs`: its top scores; `playing`: the saved board.
func show_boards(list: Array, i: int, highs: Array, playing: String) -> void:
	close_card()
	card_kind = "boards"
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.gui_input.connect(_swipe_input)
	add_child(root)
	card = root
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Stage.PAPER, 0.96)
	sb.set_corner_radius_all(22)
	sb.border_color = Stage.GREEN
	sb.set_border_width_all(3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 20
	sb.shadow_color = Color(0, 0, 0, 0.14)
	sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)
	_boards_panel = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var b: Dictionary = list[i]
	var head := _label(box, "CHOOSE A BOARD  ·  %d / %d" % [i + 1, list.size()], 16, Stage.RED, heavy)
	head.name = "Head"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_arrow(row, -1)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 2)
	row.add_child(mid)
	var n := _label(mid, b.name, 34, Stage.GREEN, heavy)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var a := _label(mid, b.about, 17, Color(Stage.NAVY, 0.75), bold)
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a.custom_minimum_size.x = 200
	_arrow(row, 1)
	var best := "BEST  " + Sim._fmt(int(highs[0])) if not highs.is_empty() else "NOT PLAYED YET"
	if b.id == playing:
		best += "  ·  YOUR BOARD"
	_label(box, best, 17, Stage.RED if not highs.is_empty() else Color(Stage.NAVY, 0.75), heavy)
	var dots := Dots.new()
	dots.count = list.size()
	dots.on = i
	dots.custom_minimum_size = Vector2(0, 14)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(dots)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	box.add_child(btns)
	var back := _button(btns, "BACK", false, func(): board_back.emit())
	back.custom_minimum_size = Vector2(150, 70)
	var play := _button(btns, "PLAY THIS BOARD", true, func(): board_play.emit())
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.custom_minimum_size.y = 70
	play.add_theme_font_size_override("font_size", 26)
	panel.resized.connect(_place_card)
	panel.minimum_size_changed.connect(_place_card)
	_place_card.call_deferred()


func _place_boards() -> void:
	if not is_instance_valid(_boards_panel):
		return
	var w := minf(table_rect.size.x - 24, 640)
	_boards_panel.custom_minimum_size.x = w
	_boards_panel.size = _boards_panel.get_combined_minimum_size()
	_boards_panel.position = Vector2(table_rect.get_center().x - w * 0.5,
		table_rect.end.y - _boards_panel.size.y - 12 - bottom_inset)


var bottom_inset := 0.0          # the phone's gesture bar, kept clear by the picker


func _arrow(row: Control, d: int) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(64, 96)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Stage.GREEN, 0.22 if st == "pressed" else 0.08)
		sb.border_color = Color(Stage.GREEN, 0.5)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(18)
		btn.add_theme_stylebox_override(st, sb)
	btn.name = "Prev" if d < 0 else "Next"
	btn.pressed.connect(func(): board_step.emit(d))
	row.add_child(btn)
	var chev := Chevron.new()
	chev.flip = d < 0
	chev.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(chev)


## A swipe across the table steps the boards like the arrows.
func _swipe_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_swipe[e.index] = e.position
		elif _swipe.has(e.index):
			var dv: Vector2 = e.position - _swipe[e.index]
			_swipe.erase(e.index)
			if absf(dv.x) > 70.0 and absf(dv.x) > absf(dv.y) * 1.3:
				board_step.emit(-1 if dv.x > 0.0 else 1)


## A chevron pointing right (left when `flip`), green.
class Chevron extends Control:
	var flip := false

	func _draw() -> void:
		var c := size * 0.5
		var s := -1.0 if flip else 1.0
		var h := minf(size.y, 34.0) * 0.32
		draw_polyline(PackedVector2Array([c + Vector2(-h * 0.5 * s, -h), c + Vector2(h * 0.5 * s, 0), c + Vector2(-h * 0.5 * s, h)]), Stage.GREEN, 4.0, true)


## One dot per board, the one on show filled.
class Dots extends Control:
	var count := 1
	var on := 0

	func _draw() -> void:
		var gap := 20.0
		var x0 := size.x * 0.5 - gap * (count - 1) * 0.5
		for i in count:
			var p := Vector2(x0 + gap * i, size.y * 0.5)
			if i == on:
				draw_circle(p, 6.0, Stage.GREEN)
			else:
				draw_circle(p, 5.0, Color(Stage.GREEN, 0.3))
