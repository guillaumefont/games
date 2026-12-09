class_name Hud
extends Control
## Over the table: the faint flipper and plunger marks during play, and the cards (title,
## pause, game over). The touches themselves are read by Game, so a card being open is what
## stops them from moving the flippers.

signal play_pressed
signal resume_pressed
signal sound_toggled
signal buzz_toggled
signal quit_pressed

var sim: Sim
var table_rect := Rect2()      # where the table view is, for placing the marks
var left_down := false
var right_down := false
var pull := 0.0
var plunger_ready := false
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
		var gx := r.end.x - 26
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
	panel.resized.connect(_place_card)
	_place_card.call_deferred()
	return box


func _place_card() -> void:
	if card == null:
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
	var fg := Stage.PAPER if primary else Stage.GREEN_DARK
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, fg)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = (Stage.GREEN if primary else Color(Stage.GREEN, 0.0))
		if st == "pressed":
			sb.bg_color = Stage.GREEN_DARK if primary else Color(Stage.GREEN, 0.15)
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
	_label(box, "A café pinball table, three balls a game.", 22, Stage.NAVY)
	_button(box, "PLAY", true, func(): play_pressed.emit())
	_label(box, "Touch the left or right half to flip.\nHold the right half to pull the plunger.\nSlide a finger up to nudge (not too often).", 19, Color(Stage.NAVY, 0.8), bold)
	if not highs.is_empty():
		_label(box, "BEST SCORES", 18, Stage.RED, heavy)
		_scores(box, highs, -1)


func show_pause(sound_on: bool, buzz_on: bool = true) -> void:
	var box := _card("pause")
	_label(box, "PAUSED", 44, Stage.GREEN, heavy)
	_button(box, "RESUME", true, func(): resume_pressed.emit())
	_button(box, "SOUND: " + ("ON" if sound_on else "OFF"), false, func(): sound_toggled.emit())
	if OS.has_feature("mobile"):
		_button(box, "VIBRATION: " + ("ON" if buzz_on else "OFF"), false, func(): buzz_toggled.emit())
	_button(box, "END GAME", false, func(): quit_pressed.emit())
	# which build is running, so a tester can tell whether an update has arrived
	var id := str(ProjectSettings.get_setting("application/config/version", ""))
	if id == "":
		id = "b%d" % int(ProjectSettings.get_setting("zinc/build", 0))
	_label(box, "BUILD " + id, 15, Color(Stage.NAVY, 0.5), bold)


func show_over(score: int, highs: Array, rank: int, match_no: int, matched: bool) -> void:
	var box := _card("over")
	_label(box, "GAME OVER", 40, Stage.GREEN, heavy)
	_label(box, Sim._fmt(score), 54, Stage.NAVY, heavy)
	if rank == 0:
		_label(box, "NEW HIGH SCORE", 22, Stage.RED, heavy)
	_label(box, "MATCH %02d%s" % [match_no, "  ·  FREE GAME!" if matched else ""], 20, Stage.RED if matched else Color(Stage.NAVY, 0.7), bold)
	_scores(box, highs, rank)
	_button(box, "PLAY AGAIN", true, func(): play_pressed.emit())
