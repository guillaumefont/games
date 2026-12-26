class_name Hud
extends CanvasLayer
## The place, the clock, the speed, the thumb's rail, and the start and finish screens.

const ON_SNOW := Color("2f7fd0")     # your line on the finish card's map
const IN_AIR := Color("e58a1a")

var game: Game
var record := false
var updater: Updater

var root: Control
var _place: Label
var _cue: Label                # the lesson: what to do now
var _why: Label
var _learn: Button
var _count: Label
var _say: Label
var _gate: Label
var _drop: Label
var _clock: Label
var _speed: Label
var _rail: Control
var _again: Button
var _start: Control
var _best: Label
var _update: Button
var _stance: Button
var _note: Label
var _end: Control
var _end_time: Label
var _end_note: Label
var _table: VBoxContainer
var _map: Control


func setup(g: Game) -> void:
	game = g
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var top := _notch() + 28.0

	_place = _on_snow(UI.label("1st", 112, 900, Color.WHITE))
	_place.position = Vector2(32, top - 18)
	root.add_child(_place)
	_clock = _on_snow(UI.label("0:00.0", 48, 800, Color.WHITE))
	_clock.position = Vector2(36, top + 116)
	root.add_child(_clock)
	_speed = _on_snow(UI.label("0 km/h", 34, 700, Color.WHITE))
	_speed.position = Vector2(36, top + 176)
	root.add_child(_speed)

	_again = UI.button("RESTART", false)
	_again.custom_minimum_size = Vector2(170, 72)
	_again.add_theme_font_size_override("font_size", 24)
	_again.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_again.position = Vector2(-202, top + 8)
	_again.focus_mode = Control.FOCUS_NONE
	_again.pressed.connect(func() -> void:
		if game.lesson:
			game.learnt()
		else:
			game.wait())
	root.add_child(_again)

	_rail = Control.new()
	_rail.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_rail.offset_top = -330        # room under the thumb to pull it down
	_rail.offset_bottom = -110
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.draw.connect(_draw_rail)
	root.add_child(_rail)

	_cue = _on_snow(UI.label("", 78, 900, Color.WHITE))
	_cue.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_cue.offset_top = 330
	_cue.add_theme_constant_override("outline_size", 18)
	root.add_child(_cue)
	_why = _on_snow(UI.label("", 40, 800, Color.WHITE))
	_why.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_why.offset_top = 432
	root.add_child(_why)

	_count = _on_snow(UI.label("", 260, 900, Color.WHITE))
	_count.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_count.offset_top = 300
	root.add_child(_count)

	_say = _on_snow(UI.label("", 52, 900, Color.WHITE))
	_say.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_say.offset_top = 610
	root.add_child(_say)

	_start = _column(root, Control.PRESET_TOP_WIDE)
	_start.offset_top = top + 60
	_start.add_child(_on_snow(UI.label("CROSS", 128, 900, Color.WHITE)))
	_best = _on_snow(UI.label("", 36, 700, Color.WHITE))
	_start.add_child(_best)
	var how := _column(root, Control.PRESET_BOTTOM_WIDE)
	how.name = "How"
	how.offset_top = -612
	how.offset_bottom = -290
	_gate = _on_snow(UI.label("", 36, 800, Color("ffe27a")))
	how.add_child(_gate)
	for t in ["", "Slide left or right to carve", "Pull down on the blue of the rollers", "Lift to jump"]:
		how.add_child(_on_snow(UI.label(t, 36, 700, Color.WHITE)))
	_drop = how.get_child(1)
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
	_stance = UI.button("", false)
	_stance.custom_minimum_size = Vector2(420, 72)
	_stance.add_theme_font_size_override("font_size", 24)
	_stance.focus_mode = Control.FOCUS_NONE
	_stance.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stance.pressed.connect(game.switch_stance)
	_learn = UI.button("HOW TO RIDE", false)
	_learn.custom_minimum_size = Vector2(420, 72)
	_learn.add_theme_font_size_override("font_size", 24)
	_learn.focus_mode = Control.FOCUS_NONE
	_learn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_learn.pressed.connect(game.learn)
	_start.add_child(_learn)
	_start.add_child(_stance)
	var leave := UI.button("BACK TO THE MOUNTAIN", false)
	leave.custom_minimum_size = Vector2(420, 72)
	leave.add_theme_font_size_override("font_size", 24)
	leave.focus_mode = Control.FOCUS_NONE
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leave.pressed.connect(game.leave_cross)
	_start.add_child(leave)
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
	_table = VBoxContainer.new()
	_table.add_theme_constant_override("separation", 6)
	col.add_child(_table)
	for i in Race.SEATS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		_table.add_child(row)
		var spot := UI.label("%d" % (i + 1), 34, 800)
		spot.custom_minimum_size.x = 34
		row.add_child(spot)
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(34, 34)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
		var who := UI.label("", 34, 700)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		row.add_child(UI.label("", 34, 600, UI.SOFT))
	_map = Control.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	col.add_child(_map)
	var key := HBoxContainer.new()
	key.alignment = BoxContainer.ALIGNMENT_CENTER
	key.add_theme_constant_override("separation", 10)
	key.add_child(UI.label("Your line:", 26, 600, UI.SOFT))
	key.add_child(UI.label("on the snow", 26, 800, ON_SNOW))
	key.add_child(UI.label("in the air", 26, 800, IN_AIR))
	col.add_child(key)
	var b := UI.button("AGAIN")
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(game.wait)
	col.add_child(b)
	var on := UI.button("RIDE ON", false)
	on.focus_mode = Control.FOCUS_NONE
	on.pressed.connect(game.leave_cross)
	col.add_child(on)


## The first pictures are where a phone gets its shaders ready: they stay under the loading screen's
## colour, which then fades, so the game doesn't flash up.
func unveil() -> void:
	var veil := ColorRect.new()
	veil.name = "Veil"
	veil.color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	for i in 4:
		await get_tree().process_frame
	var t := create_tween()
	t.tween_property(veil, "color:a", 0.0, 0.45)
	t.tween_callback(veil.queue_free)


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
	_stance.text = "GOOFY: right foot first" if game.goofy else "REGULAR: left foot first"
	var lesson := game.lesson != null
	_drop.text = "Thumb down to drop in" if game.taught else "Thumb down to learn to ride"
	_cue.visible = lesson or s == Game.RUN
	_why.visible = lesson
	_again.text = "SKIP" if lesson else "RESTART"
	_say.visible = s == Game.COUNT or s == Game.RUN
	_say.offset_top = 505 if lesson else 610
	_count.offset_top = 90 if lesson else 300
	_place.visible = s == Game.RUN and not lesson
	_count.visible = s == Game.COUNT or s == Game.RUN
	_clock.visible = s == Game.RUN and not lesson
	_speed.visible = s == Game.RUN and not lesson
	_again.visible = s == Game.RUN or lesson
	_rail.visible = s != Game.DONE
	_best.text = "Best " + clock(game.best) if game.best > 0.0 else "Four riders. One thumb."
	if s == Game.DONE:
		_end_time.text = nth(game.race.place_of(game.race.me))
		_end_note.text = "Tangled in the net" if game.race.out[game.race.me] else clock(game.result) + "   New best" if record else clock(game.result) + "   Best %s  (+%.2f)" % [clock(game.best), game.result - game.best]
		_map.queue_redraw()


static func nth(place: int) -> String:
	return ["1st", "2nd", "3rd", "4th"][place - 1]


## Who is who in the race: "You", a colour for someone else, a colour and "bot".
func _who(i: int) -> String:
	if i == game.race.me:
		return "You"
	return Race.NAMES[i] + (" (bot)" if game.race.kind[i] == Race.BOT else "")


func _standings() -> void:
	var o := game.race.order()
	_end_time.text = "DNF" if game.race.out[game.race.me] else nth(o.find(game.race.me) + 1)
	for k in Race.SEATS:
		var row := _table.get_child(k)
		var t: float = game.race.times[o[k]]
		row.get_child(1).color = Race.COLORS[o[k]]
		row.get_child(2).text = _who(o[k])
		row.get_child(3).text = clock(t) if t > 0.0 else ("DNF" if game.race.out[o[k]] else "riding")


func _at_the_gate() -> String:
	var n := game.people()
	if game.called:
		return "Waiting for the others"
	if n > 1 and game.hurry > 0.0:
		return "Race starts in %d" % ceili(game.hurry)
	if n > 1:
		return "%d riders at the gate" % n
	return ""


## What to do now, until it is learnt, or how the last push went.
func _word() -> String:
	if game._t - game.said_at < 1.1:
		return game.said
	if game.lesson:
		return ""
	if game.state == Game.COUNT and not game._pushed:
		return "Hold..." if game._loaded else "Pull your thumb down"
	return ""


## In a race, until the rollers are learnt: the same words as in the lesson, at the same moments.
func _live() -> String:
	if game.state != Game.RUN or game.good_pumps >= 6 or game.race.clock < 1.2:
		return ""
	if game.course.presses(game.rider.s + 0.8):
		return "PULL DOWN"
	return "LET UP" if game.course.roller_at(game.rider.s) >= 0 and game.rider.press > 0.3 else ""


func refresh(_dt: float) -> void:
	if game.state == Game.WAIT:
		_gate.text = _at_the_gate()
	elif game.state == Game.COUNT:
		_count.text = str(ceili(game.count / Game.BEAT))
	elif game.state == Game.DONE:
		_standings()
	_say.text = _word()
	var l := game.lesson
	_cue.text = l.cue if l else _live()
	_why.text = l.why if l else ""
	_cue.add_theme_font_size_override("font_size", 78 if _cue.text.length() < 15 else 56)
	_cue.add_theme_color_override("font_color", Color("b9f27c") if l and l.met else Color.WHITE)
	if game.state == Game.RUN:
		_count.text = "GO" if game.race.clock < 0.8 else ""
		_place.text = "DNF" if game.race.out[game.race.me] else nth(game.race.place_of(game.race.me))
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
	var down := game.press()
	y += down * Game.PULL
	if game.thumb_down():
		_rail.draw_circle(Vector2(x, y), 46.0, Color(1, 1, 1, 0.55).lerp(Color("ffd54a"), down), true, -1.0, true)
		_rail.draw_circle(Vector2(x, y), 46.0, Color(UI.INK, 0.5), false, 4.0, true)
	else:
		_rail.draw_circle(Vector2(w * 0.5, y), 46.0, Color(UI.INK, 0.35), false, 5.0, true)
	if game.lesson:
		_draw_hint(w, _rail.size.y * 0.5)


## Where the thumb goes now: a ring, with arrows running to it from where the thumb is.
func _draw_hint(w: float, y: float) -> void:
	var l := game.lesson
	var at := Vector2(w * 0.5 + game.thumb() * w * 0.5, y + game.press() * Game.PULL)
	if l.lift:
		_arrows(at + Vector2(0, -60), at + Vector2(0, -150))
		return
	if l.cue == "" or not game.thumb_down() and game.rider.air:
		return
	var x := signf(l.aim.x) * lerpf(Game.DEAD, Game.FULL, absf(l.aim.x)) if absf(l.aim.x) > 0.08 else 0.0
	var to := Vector2(w * 0.5 + x * w * 0.5, y + l.aim.y * Game.PULL)
	_rail.draw_circle(to, 60.0, Color("6fbf3a") if l.met else UI.ACCENT, false, 9.0, true)
	if at.distance_to(to) > 45.0:
		_arrows(at, to)


func _arrows(from: Vector2, to: Vector2) -> void:
	var way := (to - from).normalized()
	var side := way.orthogonal() * 24.0
	var far := from.distance_to(to)
	for i in 3:
		var k := fposmod(i / 3.0 + game._t * 1.6, 1.0)
		var tip := from + way * (far * k + 14.0)
		var ink := Color(UI.ACCENT, sin(PI * k))
		_rail.draw_polyline([tip - way * 24.0 + side, tip, tip - way * 24.0 - side], ink, 11.0, true)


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
		_map.draw_polyline(pts, IN_AIR if flying else ON_SNOW, 5.0, true)
