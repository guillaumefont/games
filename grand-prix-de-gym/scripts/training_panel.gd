class_name TrainingPanel
extends Control
## The buttons of the free training: a tab per apparatus at the top, and every move of the apparatus
## at the bottom with its gesture and its name (green while it waits its turn). See Training.

signal move_pressed(key: String)
signal app_pressed(kind: String)

const QUEUED := Color("#2e9d4a")

var ev: GymEvent
var _tabs := HBoxContainer.new()
var _hint := Label.new()
var _panel := PanelContainer.new()
var _col := VBoxContainer.new()
var _grid := GridContainer.new()
var _run: Button
var _font: Font = MenuScreen._font("res://fonts/Fredoka-700.ttf")


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_tabs.mouse_filter = MOUSE_FILTER_IGNORE
	_tabs.add_theme_constant_override("separation", 8)
	add_child(_tabs)
	for a: Dictionary in Rules.APPS:
		var b := Button.new()
		b.text = MenuScreen.short_name(a.id)
		b.focus_mode = FOCUS_NONE
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.set_meta("app", a.id)
		b.pressed.connect(func() -> void:
			if ev == null or ev.kind != a.id:
				app_pressed.emit(a.id))
		_tabs.add_child(b)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", _font)
	_hint.add_theme_font_size_override("font_size", 28)
	_hint.add_theme_color_override("font_color", Color.WHITE)
	_hint.add_theme_color_override("font_outline_color", MenuScreen.NIGHT)
	_hint.add_theme_constant_override("outline_size", 10)
	add_child(_hint)
	_panel.add_theme_stylebox_override("panel", MenuScreen._sb(Color(MenuScreen.NIGHT, 0.72), 28, 12))
	add_child(_panel)
	_col.add_theme_constant_override("separation", 10)
	_panel.add_child(_col)
	_run = Button.new()
	_run.text = "Cours !"
	_run.focus_mode = FOCUS_NONE
	_run.custom_minimum_size.y = 76
	_style(_run, MenuScreen.PINK, MenuScreen.PINK, Color.WHITE, 40)
	_run.pressed.connect(func() -> void: move_pressed.emit("run"))
	_col.add_child(_run)
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_col.add_child(_grid)
	resized.connect(_layout)


func _style(b: Button, bg: Color, border: Color, font_color: Color, font_size: int) -> void:
	for st: String in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, MenuScreen._sb(bg, 18, 4, border, 4))
	b.add_theme_stylebox_override("pressed", MenuScreen._sb(bg.lerp(Color("#ff9cc8"), 0.5), 18, 4, MenuScreen.PINK, 4))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(st, font_color)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", font_size)


## Builds the buttons for the apparatus of this training.
func show_for(e: GymEvent) -> void:
	ev = e
	for b: Button in _tabs.get_children():
		var on: bool = b.get_meta("app") == ev.kind
		_style(b, MenuScreen.PINK if on else Color.WHITE, MenuScreen.PINK if on else MenuScreen.ROW_LINE, Color.WHITE if on else MenuScreen.INK, 28)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var table := Training.moves(ev.kind)
	for k: String in table:
		var m := MoveButton.new()
		m.key = k
		m.move = table[k]
		m.font = _font
		m.pressed.connect(func() -> void: move_pressed.emit(k))
		_grid.add_child(m)
	_run.visible = ev.kind == "vault"
	refresh()
	_layout()


## Called every frame: the hint, and which moves are waiting.
func refresh() -> void:
	if ev == null:
		return
	_hint.text = ev.hint()
	if ev is VaultEvent:
		_run.disabled = (ev as VaultEvent).phase != "ready"
		_run.modulate.a = 0.45 if _run.disabled else 1.0
	for m: MoveButton in _grid.get_children():
		var q := ev.queue.has(m.key)
		if q != m.queued:
			m.queued = q
			m.queue_redraw()


func _layout() -> void:
	if size.x <= 0.0 or ev == null:
		return
	var tall := size.y > size.x
	var n := _grid.get_child_count()
	# the Menu / Son buttons are at the top right: the tabs go under them on a phone, beside on a computer
	_tabs.position = Vector2(12, 64 if tall else 10)
	_tabs.size = Vector2(size.x - 24 if tall else size.x - 340, 62)
	_hint.position = Vector2(12, _tabs.position.y + 74)
	_hint.size = Vector2(size.x - 24, 40)
	_grid.columns = (4 if n > 6 else (2 if n == 4 else 3)) if tall else n
	var bw := floorf((size.x - 24.0 - 24.0 - 8.0 * (_grid.columns - 1)) / _grid.columns)
	if not tall:
		bw = minf(bw, 150.0)
	for m: MoveButton in _grid.get_children():
		m.custom_minimum_size = Vector2(bw, 124 if tall else 112)
	_panel.reset_size()
	var ms := _panel.get_combined_minimum_size()
	_panel.size = ms
	_panel.position = Vector2((size.x - ms.x) / 2.0, size.y - ms.y - (24.0 if tall else 10.0))


## One move: its gesture and its name.
class MoveButton extends Button:
	var key := ""
	var move := {}
	var queued := false
	var font: Font

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for st: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _draw() -> void:
		var down := is_pressed()
		var bg := Color("#d8f7d8") if queued else (Color("#ffe3f0") if down else Color.WHITE)
		draw_style_box(MenuScreen._sb(bg, 18, 0, QUEUED if queued else (MenuScreen.PINK if down else MenuScreen.ROW_LINE), 4), Rect2(Vector2.ZERO, size))
		var fs := 22
		var w := font.get_string_size(move.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > size.x - 14.0:
			fs = maxi(12, int(fs * (size.x - 14.0) / w))
		var s := size.y * 0.5
		Hud.draw_gesture(self, move.dir, Rect2((size.x - s) / 2.0, size.y * 0.1, s, s), QUEUED if queued else MenuScreen.PINK, 7.0)
		draw_string(font, Vector2(4, size.y - 16.0), move.name, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, fs, MenuScreen.INK)
