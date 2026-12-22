class_name Hud
extends Control
## The run's overlay: piste name and challenge progress at the top, speed, a pause button,
## the steering gauge at the bottom (shows how hard the skier turns), short callouts in the
## middle, and the result card at the end of a run.

signal pause_pressed
signal again_pressed
signal map_pressed

var top_inset := 0.0
var bottom_inset := 0.0
var steer := 0.0
var held := false              # a finger (or key) is steering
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
	_callout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_r_again = UI.button("TAKE THE LIFT")
	_r_map = UI.button("MAP", false)
	_r_again.pressed.connect(func(): again_pressed.emit())
	_r_map.pressed.connect(func(): map_pressed.emit())
	row.add_child(_r_map)
	row.add_child(_r_again)
	rv.add_child(row)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var w := size.x
	_top.position = Vector2(24, 24 + top_inset)
	_top.size = Vector2(w - 48 - 120, 0)
	_pause.position = Vector2(w - 24 - 96, 30 + top_inset)
	_speed.position = Vector2(36, 150 + top_inset)
	_callout.position = Vector2(40, size.y * 0.3)
	_callout.size = Vector2(w - 80, 80)
	_result.position = Vector2(30, size.y * 0.5 - 220)
	_result.size = Vector2(w - 60, 0)


func start(p: Dictionary) -> void:
	_name.text = str(p.name)
	_name.add_theme_color_override("font_color", p.color)
	_result.visible = false
	_top.visible = true
	_pause.visible = true
	_speed.visible = true
	callout(Run.describe(p.challenge, p.gates.size()).trim_suffix("."), 2.6, 30)


## Free riding: no challenge until a start gate.
func start_free() -> void:
	_name.text = "Free ride"
	_name.add_theme_color_override("font_color", UI.INK)
	_status.text = "Ski through a start gate"
	_result.visible = false
	_top.visible = true
	_pause.visible = true
	_speed.visible = true


func update_free(s: Skier) -> void:
	_speed.text = "%d km/h" % roundi(s.speed * 3.6)


## On the lift: just the name, no steering.
func start_lift() -> void:
	_result.visible = false
	_top.visible = true
	_pause.visible = false
	_speed.visible = false
	_name.text = "Téléski du Sommet"
	_name.add_theme_color_override("font_color", UI.INK)
	_status.text = "Up to the summit…"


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
	_r_again.text = "TAKE THE LIFT"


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


## The steering gauge across the bottom: a track with the straight zone in the middle and a
## knob that shows how hard the skier turns (progressive steering, centre = straight).
func _draw() -> void:
	if not _speed.visible:
		return
	var y := size.y - 130.0 - bottom_inset
	var x0 := size.x * 0.08
	var x1 := size.x * 0.92
	var mid := size.x * 0.5
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.55), 14.0, true)
	draw_circle(Vector2(x0, y), 7.0, Color(1, 1, 1, 0.55))
	draw_circle(Vector2(x1, y), 7.0, Color(1, 1, 1, 0.55))
	var dz: float = size.x * 0.5 * 0.08
	draw_line(Vector2(mid - dz, y), Vector2(mid + dz, y), Color(UI.INK, 0.35), 14.0)
	for side in [-1.0, 1.0]:
		var cx: float = mid + side * size.x * 0.36
		var s: float = side * 14.0
		var on: bool = signf(steer) == side
		draw_polyline(PackedVector2Array([Vector2(cx - s * 0.6, y - 46), Vector2(cx + s * 0.6, y - 30), Vector2(cx - s * 0.6, y - 14)]),
			Color(UI.INK, 0.25 + 0.6 * absf(steer) * float(on)), 6.0, true)
	if held:
		var kx := mid + steer * (x1 - mid)
		if steer != 0.0:
			draw_line(Vector2(mid, y), Vector2(kx, y), Color(UI.ACCENT, 0.8), 14.0)
		draw_circle(Vector2(kx, y), 22.0, Color.WHITE)
		draw_circle(Vector2(kx, y), 16.0, UI.INK)
