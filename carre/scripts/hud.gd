class_name Hud
extends CanvasLayer
## The place, the clock, the speed, the thumb's rail, and the start and finish screens.

const ON_SNOW := Color("2f7fd0")     # your line on the finish card's map
const IN_AIR := Color("e58a1a")

var game: Game
var record := false
var updater: Updater

var _place: Label
var _card: PanelContainer     # the lesson: what to do now
var _title: Label
var _task: Label
var _steps: Control
var _strip: Control           # the rollers ahead, seen from the side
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
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var top := _notch() + 28.0

	_card = PanelContainer.new()
	var paper := UI.box(Color(UI.PAPER, 0.92), 32)
	paper.content_margin_top = 18
	paper.content_margin_bottom = 22
	_card.add_theme_stylebox_override("panel", paper)
	_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_card.offset_left = 22
	_card.offset_right = -22
	_card.offset_top = top - 12
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_card)
	var said := VBoxContainer.new()
	said.add_theme_constant_override("separation", 8)
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(said)
	_title = UI.label("", 50, 900)
	_title.custom_minimum_size.y = 76
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	said.add_child(_title)
	_task = UI.label("", 35, 600)
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task.custom_minimum_size.y = 134
	said.add_child(_task)
	_steps = Control.new()
	_steps.custom_minimum_size.y = 14
	_steps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steps.draw.connect(_draw_steps)
	said.add_child(_steps)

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
			game.lesson.skip()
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

	_strip = Control.new()
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_left = 60
	_strip.offset_right = -60
	_strip.offset_top = -478
	_strip.offset_bottom = -318
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.draw.connect(_draw_strip)
	root.add_child(_strip)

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
	_start.add_child(_on_snow(UI.label("CARRE", 128, 900, Color.WHITE)))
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


## The first pictures are where a phone gets its shaders ready: they stay under the loading screen's
## colour, which then fades, so the game doesn't flash up.
func unveil() -> void:
	var veil := ColorRect.new()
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
	_card.visible = lesson
	_again.text = "SKIP" if lesson else "RESTART"
	_say.visible = s == Game.COUNT or s == Game.RUN
	_say.offset_top = 372 if lesson else 610
	_count.offset_top = 440 if lesson else 300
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
		if game.lesson.demo:
			return "WATCH"
		return "Thumb on the screen" if game.lesson.waiting else ""
	if game.state == Game.COUNT and not game._pushed:
		return "Hold..." if game._loaded else "Pull your thumb down"
	if game.state == Game.RUN and _rolling() and game.race.clock > 2.0:
		return "Thumb down on the blue\nup on the white"
	return ""


## Is it time to show the rollers from the side: in their lesson, and in races until they are learnt?
func _rolling() -> bool:
	if game.lesson:
		return game.lesson.at == Lesson.ROLLERS
	return game.state == Game.RUN and game.good_pumps < 6 and game.rider.s < 100.0


func refresh(_dt: float) -> void:
	if game.state == Game.WAIT:
		_gate.text = _at_the_gate()
	elif game.state == Game.COUNT:
		_count.text = str(ceili(game.count / Game.BEAT))
	elif game.state == Game.DONE:
		_standings()
	_say.text = _word()
	_strip.visible = _rolling()
	if _strip.visible:
		_strip.queue_redraw()
	if game.lesson:
		if _task.text != game.lesson.text:
			_title.text = Lesson.TITLES[game.lesson.at]
			_task.text = game.lesson.text
			_steps.queue_redraw()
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


## Which part of the lesson this is.
func _draw_steps() -> void:
	var n: int = Lesson.STEPS
	var w := (_steps.size.x - 12.0 * (n - 1)) / n
	for i in n:
		_steps.draw_rect(Rect2(i * (w + 12.0), 2, w, 10), ON_SNOW if game.lesson and i <= game.lesson.at else Color(UI.INK, 0.15))


## The rollers under and ahead of the board: blue where the thumb goes down, grey where it comes up.
func _draw_strip() -> void:
	var c := game.course
	var r := game.rider
	var w := _strip.size.x
	var h := _strip.size.y
	_strip.draw_style_box(UI.box(Color(UI.PAPER, 0.9), 26), Rect2(0, 0, w, h))
	const BACK := 9.0
	const SPAN := 42.0
	const TALL := 62.0
	var base := h - 52.0
	var pts := PackedVector2Array()
	var blue := false
	for i in 85:
		var s := r.s - BACK + SPAN * i / 84.0
		var p := Vector2(20.0 + (w - 40.0) * i / 84.0, base - c.bumps(s) * TALL)
		var now := c.presses(s)
		pts.append(p)
		if now != blue or i == 84:
			if pts.size() > 1:
				_strip.draw_polyline(pts, ON_SNOW if blue else Color(UI.INK, 0.35), 14.0 if blue else 8.0, true)
			if blue and pts.size() > 8:
				var mid := (pts[0].x + pts[-1].x) * 0.5
				_strip.draw_string(UI.font(800), Vector2(mid - 60.0, h - 14.0), "DOWN", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 28, ON_SNOW)
			pts = PackedVector2Array([p])
			blue = now
	var here := Vector2(20.0 + (w - 40.0) * BACK / SPAN, base - c.bumps(r.s) * TALL - 24.0 + 6.0 * game.press())
	_strip.draw_circle(here, 19.0, Color("ffd54a") if game.press() > 0.3 else Color.WHITE, true, -1.0, true)
	_strip.draw_circle(here, 19.0, UI.INK, false, 5.0, true)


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


## Where the thumb should be now, as a ring to follow; in a demonstration, the thumb itself.
func _draw_hint(w: float, y: float) -> void:
	var l := game.lesson
	var o := Vector2.ZERO
	if l.at == Lesson.JUMP and game.rider.air:
		return
	match l.at:
		Lesson.STEER:
			o.x = [0.55, -0.55, 0.0][l.phase]
		Lesson.START:
			o.y = 1.0 if game.state == Game.COUNT else 0.0
		_:
			var t := l.hint.steer(game.rider)
			o.x = signf(t) * lerpf(Game.DEAD, Game.FULL, absf(t)) if absf(t) > 0.08 and l.at != Lesson.ROLLERS else 0.0
			o.y = l.hint.press(game.rider) if l.at == Lesson.ROLLERS else 0.0
	var p := Vector2(w * 0.5 + o.x * w * 0.5, y + o.y * Game.PULL)
	if l.demo:
		_rail.draw_circle(p, 46.0, Color("ffd54a") if o.y > 0.3 else Color(1, 1, 1, 0.9), true, -1.0, true)
	if l.at == Lesson.JUMP and l.wants_lift():
		_rail.draw_string(UI.font(900), Vector2(0, y - 74.0), "LIFT", HORIZONTAL_ALIGNMENT_CENTER, w, 60, UI.ACCENT)
		return
	_rail.draw_circle(p, 60.0, UI.ACCENT, false, 9.0, true)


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
