class_name Hud
extends CanvasLayer
## The clock, the speed, the thumb's rail, and the start and finish screens.

var game: Game
var record := false
var updater: Updater

var _clock: Label
var _speed: Label
var _rail: Control
var _again: Button
var _start: Control
var _best: Label
var _update: Button
var _note: Label
var _end: Control
var _end_time: Label
var _end_note: Label
var _map: Control


func setup(g: Game) -> void:
	game = g
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var top := _notch() + 28.0

	_clock = _on_snow(UI.label("0:00.0", 76, 800, Color.WHITE))
	_clock.position = Vector2(32, top)
	root.add_child(_clock)
	_speed = _on_snow(UI.label("0 km/h", 34, 700, Color.WHITE))
	_speed.position = Vector2(36, top + 92)
	root.add_child(_speed)

	_again = UI.button("RESTART", false)
	_again.custom_minimum_size = Vector2(170, 72)
	_again.add_theme_font_size_override("font_size", 24)
	_again.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_again.position = Vector2(-202, top + 8)
	_again.focus_mode = Control.FOCUS_NONE
	_again.pressed.connect(game.wait)
	root.add_child(_again)

	_rail = Control.new()
	_rail.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_rail.offset_top = -190
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.draw.connect(_draw_rail)
	root.add_child(_rail)

	_start = _column(root, Control.PRESET_TOP_WIDE)
	_start.offset_top = top + 60
	_start.add_child(_on_snow(UI.label("CARRE", 128, 900, Color.WHITE)))
	_best = _on_snow(UI.label("", 36, 700, Color.WHITE))
	_start.add_child(_best)
	var how := _column(root, Control.PRESET_BOTTOM_WIDE)
	how.name = "How"
	how.offset_top = -470
	how.offset_bottom = -200
	for t in ["Thumb down to drop in", "Slide left or right to carve", "Lift to jump, best off a lip"]:
		how.add_child(_on_snow(UI.label(t, 36, 700, Color.WHITE)))
	how.visibility_changed.connect(func(): pass)
	_start.set_meta("how", how)

	updater = Updater.new()
	add_child(updater)
	_update = UI.button("", false)
	_update.custom_minimum_size = Vector2(300, 64)
	_update.add_theme_font_size_override("font_size", 22)
	_update.focus_mode = Control.FOCUS_NONE
	_update.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_update.pressed.connect(updater.tap)
	_note = _on_snow(UI.label("", 24, 600, Color.WHITE))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start.add_child(_update)
	_start.add_child(_note)
	updater.changed.connect(_refresh_update)
	_refresh_update()

	_end = PanelContainer.new()
	_end.add_theme_stylebox_override("panel", UI.box(Color(UI.PAPER, 0.95), 40))
	_end.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.anchor_left = 0.07
	_end.anchor_right = 0.93
	_end.anchor_top = 0.14
	_end.anchor_bottom = 0.86
	root.add_child(_end)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_end.add_child(col)
	_end_time = UI.label("", 104, 800)
	_end_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_end_time)
	_end_note = UI.label("", 32, 600, UI.SOFT)
	_end_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_end_note)
	_map = Control.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	col.add_child(_map)
	var b := UI.button("AGAIN")
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(game.wait)
	col.add_child(b)


static func _column(root: Control, preset: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(preset)
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	return v


static func _on_snow(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(UI.INK, 0.8))
	l.add_theme_constant_override("outline_size", 10)
	return l


func _notch() -> float:
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if not OS.has_feature("mobile") or win.y <= 0:
		return 0.0
	return maxf(safe.position.y, 0) * get_viewport().get_visible_rect().size.y / win.y


static func clock(t: float) -> String:
	var c := int(round(t * 100.0))
	return "%d:%02d.%02d" % [c / 6000, c / 100 % 60, c % 100]


func show_state() -> void:
	var s := game.state
	_start.visible = s == Game.WAIT
	_start.get_meta("how").visible = s == Game.WAIT
	_end.visible = s == Game.DONE
	_clock.visible = s == Game.RUN
	_speed.visible = s == Game.RUN
	_again.visible = s == Game.RUN
	_rail.visible = s != Game.DONE
	_best.text = "Best " + clock(game.best) if game.best > 0.0 else "One track. Deep snow."
	if s == Game.DONE:
		_end_time.text = clock(game.result)
		_end_note.text = "New best" if record else "Best %s  (+%.2f)" % [clock(game.best), game.result - game.best]
		_map.queue_redraw()


func refresh(_dt: float) -> void:
	if game.state == Game.RUN:
		_clock.text = clock(game.rider.time).left(-1)
		_speed.text = "%d km/h" % roundi(game.rider.speed * 3.6)
	_rail.queue_redraw()


func _refresh_update() -> void:
	_update.text = updater.label()
	_update.visible = Updater.available()
	_note.text = updater.note if updater.note != "" else UI.build_name(str(ProjectSettings.get_setting("application/config/version", "")))


## The thumb's rail: a tick for the middle, the thumb where it is.
func _draw_rail() -> void:
	var w := _rail.size.x
	var y := _rail.size.y * 0.5
	var half := w * 0.5 * Game.FULL
	var ink := Color(UI.INK, 0.28)
	_rail.draw_line(Vector2(w * 0.5 - half, y), Vector2(w * 0.5 + half, y), ink, 6.0, true)
	_rail.draw_line(Vector2(w * 0.5, y - 18), Vector2(w * 0.5, y + 18), ink, 6.0, true)
	var x := w * 0.5 + game.thumb() * w * 0.5
	if game.thumb_down():
		_rail.draw_circle(Vector2(x, y), 46.0, Color(1, 1, 1, 0.55), true, -1.0, true)
		_rail.draw_circle(Vector2(x, y), 46.0, Color(UI.INK, 0.5), false, 4.0, true)
	else:
		_rail.draw_circle(Vector2(w * 0.5, y), 46.0, Color(UI.INK, 0.35), false, 5.0, true)


## The way you took, seen from above (stretched across so it can be read).
func _draw_map() -> void:
	var c := game.course
	var tall := _map.size.y - 24.0
	var lo := INF
	var hi := -INF
	for x in c.cx:
		lo = minf(lo, x)
		hi = maxf(hi, x)
	var run := -c.at(c.cz, c.finish)
	var sy := tall / run
	var sx := minf(sy * 2.0, (_map.size.x - 60.0) / (hi - lo + 30.0))
	var ox := _map.size.x * 0.5 - (lo + hi) * 0.5 * sx
	var put := func(s: float, u: float) -> Vector2:
		var p := c.centre(s)
		var h := c.at(c.ch, s)
		return Vector2(ox + (p.x + cos(h) * u) * sx, 12.0 - (p.z + sin(h) * u) * sy)
	for side: float in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in range(0, int(c.finish), 5):
			edge.append(put.call(float(i), side * c.at(c.cw, i)))
		_map.draw_polyline(edge, Color(UI.INK, 0.16), 3.0, true)
	var pts := PackedVector2Array()
	var flying := false
	for i in range(0, game.line.size(), 3):
		var q := game.line[i]
		var now := q.z > 0.5
		if now != flying and pts.size() > 0:
			pts.append(put.call(q.x, q.y))
			_stroke(pts, flying)
			pts = PackedVector2Array()
		flying = now
		pts.append(put.call(q.x, q.y))
	_stroke(pts, flying)


func _stroke(pts: PackedVector2Array, flying: bool) -> void:
	if pts.size() > 1:
		_map.draw_polyline(pts, Color("f2992b") if flying else Color("2f7fd0"), 5.0, true)
