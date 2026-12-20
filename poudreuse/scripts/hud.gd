class_name Hud
extends Control
## The run's overlay: piste name and challenge progress at the top, speed, a pause button,
## the two steering halves at the bottom (they light while held), short callouts in the
## middle, and the result card at the end of a run.

signal pause_pressed
signal again_pressed
signal map_pressed

var top_inset := 0.0
var bottom_inset := 0.0
var steer := 0.0
var _name: Label
var _status: Label
var _speed: Label
var _pause: Button
var _top: PanelContainer
var _callout: Label
var _callout_t := 0.0
var _result: PanelContainer
var _r_title: Label
var _r_info: Label
var _r_again: Button
var _r_map: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = PanelContainer.new()
	_top.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.88), 30))
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(v)
	_name = UI.label("", 30, 800)
	_status = UI.label("", 28, 600, UI.SOFT)
	v.add_child(_name)
	v.add_child(_status)
	_speed = UI.label("", 34, 800, Color.WHITE)
	_speed.add_theme_color_override("font_outline_color", Color(UI.INK, 0.6))
	_speed.add_theme_constant_override("outline_size", 8)
	add_child(_speed)
	_pause = UI.button("II", false)
	_pause.custom_minimum_size = Vector2(96, 96)
	_pause.add_theme_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.88), 48))
	_pause.pressed.connect(func(): pause_pressed.emit())
	add_child(_pause)
	_callout = UI.label("", 56, 800, Color.WHITE)
	_callout.add_theme_color_override("font_outline_color", Color(UI.INK, 0.55))
	_callout.add_theme_constant_override("outline_size", 14)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_callout)
	_result = PanelContainer.new()
	_result.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 40))
	_result.visible = false
	add_child(_result)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 16)
	_result.add_child(rv)
	_r_title = UI.label("", 48, 800)
	_r_info = UI.label("", 30, 500)
	_r_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_r_info.custom_minimum_size.x = 560
	rv.add_child(_r_title)
	rv.add_child(_r_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_END
	_r_again = UI.button("AGAIN", false)
	_r_map = UI.button("MAP")
	_r_again.pressed.connect(func(): again_pressed.emit())
	_r_map.pressed.connect(func(): map_pressed.emit())
	row.add_child(_r_again)
	row.add_child(_r_map)
	rv.add_child(row)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var w := size.x
	_top.position = Vector2(24, 24 + top_inset)
	_top.size = Vector2(w - 48 - 120, 0)
	_pause.position = Vector2(w - 24 - 96, 30 + top_inset)
	_speed.position = Vector2(36, 150 + top_inset)
	_callout.position = Vector2(0, size.y * 0.3)
	_callout.size = Vector2(w, 80)
	_result.position = Vector2(30, size.y * 0.5 - 220)
	_result.size = Vector2(w - 60, 0)


func start(p: Dictionary) -> void:
	_name.text = str(p.name)
	_name.add_theme_color_override("font_color", p.color)
	_result.visible = false
	_top.visible = true
	_pause.visible = true
	_speed.visible = true
	callout(Run.describe(p.challenge).trim_suffix("."), 2.6, 34)


func update(r: Run) -> void:
	_status.text = r.status()
	_speed.text = "%d km/h" % roundi(r.skier.speed * 3.6)


func callout(text: String, t := 1.0, fs := 56) -> void:
	_callout.text = text
	_callout.add_theme_font_size_override("font_size", fs)
	_callout_t = t
	_callout.modulate.a = 1.0


func show_result(r: Run, opened: Array, names: Array) -> void:
	_top.visible = false
	_pause.visible = false
	_speed.visible = false
	_callout.text = ""
	_result.visible = true
	_r_title.text = "Challenge met!" if r.success else "Not this time"
	_r_title.add_theme_color_override("font_color", Color("3f9d4a") if r.success else UI.ACCENT)
	var lines := [r.status(), "Time " + Run.clock(r.time)]
	if r.skier.crashes > 0:
		lines.append("Falls: %d" % r.skier.crashes)
	if not names.is_empty():
		lines.append("")
		lines.append("The clouds lift: %s %s open." % [" and ".join(names), "is" if names.size() == 1 else "are"])
	_r_info.text = "\n".join(lines)
	_r_map.text = "SEE MAP" if not opened.is_empty() else "MAP"
	_r_again.text = "AGAIN"


func hide_result() -> void:
	_result.visible = false


func result_shown() -> bool:
	return _result.visible


## The pause card: RESUME (the AGAIN button's signal) or back to the MAP.
func show_pause() -> void:
	_result.visible = true
	_r_title.text = "Paused"
	_r_title.add_theme_color_override("font_color", UI.INK)
	_r_info.text = "Leaving for the map ends this run."
	_r_again.text = "RESUME"
	_r_map.text = "MAP"


func start_resume() -> void:
	_result.visible = false


func _process(dt: float) -> void:
	if _callout_t > 0.0:
		_callout_t -= dt
		_callout.modulate.a = clampf(_callout_t / 0.4, 0.0, 1.0)
	queue_redraw()


## The two steering halves: a soft chevron in each bottom corner, brighter while held.
func _draw() -> void:
	if not _top.visible:
		return
	var y := size.y - 150.0 - bottom_inset
	for side in [-1.0, 1.0]:
		var on: bool = signf(steer) == side
		var cx: float = size.x * 0.5 + side * size.x * 0.3
		var a := 0.75 if on else 0.28
		draw_circle(Vector2(cx, y), 62, Color(1, 1, 1, a * 0.6))
		var s: float = side * 22.0
		var pts := PackedVector2Array([Vector2(cx - s * 0.6, y - 26), Vector2(cx + s * 0.6, y), Vector2(cx - s * 0.6, y + 26)])
		draw_polyline(pts, Color(UI.INK, a + 0.2), 9.0, true)
