class_name RoamHud
extends CanvasLayer
## On the mountain: speed, what has just happened, signs over the flags and lifts near by, and the map.

var roam: Roam
var _root: Control
var _speed: Label
var _count: Label
var _shout: Label
var _under: Label
var _trick: Label
var _place: Label
var _hint: Label
var _clock: Label
var _chase: Label                     # how far behind the avalanche is
var _map_button: Button
var _signs: Control
var _rail: Control
const HUT := Color("c9772b")
const ABOUT := {"rollers": "Rollers to pump or fly off", "jumps": "Tabletops, one after another", "bumps": "Fields of moguls",
	"slalom": "Tight slalom gates", "giant": "Giant slalom gates", "plain": "Easy riding", "path": "Along the crest"}

var _card: PanelContainer
var _card_name: Label
var _card_result: Label
var _card_note: Label
var _ways: Array[Button] = []         # the card's two buttons
var _does := [Callable(), Callable()]  # and what they do
var _plates := []                     # the runs' names on the map: [run, where]
var _pace: Label                      # frames a second and how finely drawn, for a word about a slow phone
var _ride_up: Button                  # offered near a lift
var _map: Control
var _pick: PanelContainer
var _pick_name: Label
var _pick_note: Label
var _update: Button
var _stance: Button
var _dark: ColorRect
var _shout_t := 0.0
var _trick_t := 0.0
var _place_t := 0.0
var _card_t := 0.0
var _task: Challenges.One
var _chosen = null


func setup(r: Roam) -> void:
	roam = r
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var top := roam.game.hud._notch() + 28.0

	_signs = _layer(_draw_signs)
	_rail = _layer(_draw_rail)

	_speed = _line(42, 800)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_speed.position = Vector2(36, top)
	_clock = _line(64, 900)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_clock.position = Vector2(34, top + 48)

	_map_button = UI.button("MAP", false)
	_map_button.custom_minimum_size = Vector2(130, 72)
	_map_button.add_theme_font_size_override("font_size", 26)
	_map_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_map_button.position = Vector2(-162, top - 4)
	_map_button.focus_mode = Control.FOCUS_NONE
	_map_button.pressed.connect(func() -> void:
		if roam.tasks.on:
			roam._failed("Stopped")
		elif roam.state == Roam.MAP:
			roam.close_map()
		else:
			roam.open_map())
	_root.add_child(_map_button)

	_shout = _wide(76, 900, top + 190)
	_under = _wide(34, 700, top + 284)
	_place = _wide(44, 800, top + 100)
	_trick = _wide(68, 900, top + 370)
	_hint = _wide(38, 800, 0.0)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -400
	_hint.offset_bottom = -340

	_chase = _wide(46, 900, 0.0)
	_chase.anchor_top = 1.0
	_chase.anchor_bottom = 1.0
	_chase.offset_top = -120
	_chase.offset_bottom = -60

	_card = _panel()
	_card.offset_top = top + 100
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_card.add_child(col)
	_card_name = _mid(col, 30, 700, UI.SOFT)
	_card_result = _mid(col, 80, 900, UI.INK)
	_card_note = _mid(col, 28, 700, UI.SOFT)
	# what can be done now, said in full, one under the other
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	col.add_child(gap)
	for i in 2:
		var b := UI.button("", i == 0)
		b.custom_minimum_size = Vector2(0, 88)
		b.add_theme_font_size_override("font_size", 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_card.visible = false
			(_does[i] as Callable).call())
		col.add_child(b)
		_ways.append(b)

	_ride_up = UI.button("", true)
	_ride_up.add_theme_font_size_override("font_size", 30)
	_ride_up.custom_minimum_size = Vector2(0, 88)
	_ride_up.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ride_up.anchor_left = 0.18
	_ride_up.anchor_right = 0.82
	_ride_up.offset_left = 0
	_ride_up.offset_right = 0
	_ride_up.offset_top = -520
	_ride_up.offset_bottom = -432
	_ride_up.focus_mode = Control.FOCUS_NONE
	_ride_up.visible = false
	_ride_up.pressed.connect(func() -> void:
		var l := roam.lift_near()
		if l:
			roam.cut(func() -> void: roam.board(l)))
	_root.add_child(_ride_up)

	_map = Control.new()
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.gui_input.connect(_touch_map)
	_map.draw.connect(_draw_map)
	_root.add_child(_map)
	_root.move_child(_map, 0)
	_pick = _panel()
	_pick.anchor_top = 1.0
	_pick.anchor_bottom = 1.0
	_pick.offset_top = -330
	_pick.offset_bottom = -120
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 6)
	_pick.add_child(pc)
	_pick_name = _mid(pc, 40, 800, UI.INK)
	_pick_note = _mid(pc, 26, 600, UI.SOFT)
	var go := _small("Ride from here", true)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void: roam.go_to(_chosen))
	pc.add_child(go)
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -96
	foot.offset_bottom = -32
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	_map.add_child(foot)
	_stance = _small("", false)
	_stance.pressed.connect(func() -> void:
		roam.game.switch_stance()
		_buttons())
	foot.add_child(_stance)
	_update = _small("", false)
	_update.pressed.connect(func() -> void: roam.game.hud.updater.tap())
	roam.game.hud.updater.changed.connect(_buttons)
	foot.add_child(_update)
	_pace = UI.label("", 22, 600, UI.SOFT)
	_pace.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_pace.offset_left = 36
	_pace.offset_top = -136
	_map.add_child(_pace)
	_dark = ColorRect.new()
	_dark.color = Color(UI.INK, 0.0)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)
	_card.visible = false
	show_map(false)


func _layer(draw_: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(draw_)
	_root.add_child(c)
	return c


func _line(size: int, weight: int) -> Label:
	var l := Hud._on_snow(UI.label("", size, weight, Color.WHITE))
	_root.add_child(l)
	return l


func _wide(size: int, weight: int, y: float) -> Label:
	var l := _line(size, weight)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = y
	return l


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(UI.PAPER, 0.95), 36))
	p.anchor_left = 0.1
	p.anchor_right = 0.9
	_root.add_child(p)
	return p


static func _mid(to: Control, size: int, weight: int, color: Color) -> Label:
	var l := UI.label("", size, weight, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	to.add_child(l)
	return l


static func _small(text: String, primary: bool) -> Button:
	var b := UI.button(text, primary)
	b.custom_minimum_size = Vector2(230, 72)
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	return b


func shout(what: String, under: String) -> void:
	_shout.text = what
	_shout.add_theme_font_size_override("font_size", 76 if what.length() < 14 else 56)
	_under.text = under
	_shout_t = 2.4
	_card.visible = false


func trick(what: String) -> void:
	_trick.text = what
	_trick_t = 1.7


func place(what: String) -> void:
	_place.text = what
	_place_t = 2.6


static func worth(c: Challenges.One, v: float) -> String:
	match c.kind:
		Challenges.AIR:
			return "%.1f m" % v
		Challenges.PARK:
			return "%d" % roundi(v)
	return Hud.clock(v)


## The two things to choose from on the card.
func _choose(first: String, does: Callable, second: String, other: Callable) -> void:
	_ways[0].text = first
	_ways[1].text = second
	_does = [does, other]


func no_card() -> void:
	if _card:
		_card.visible = false


## After a fall: get up, or go back to the start.
func fallen() -> void:
	var on := roam.tasks.on
	_task = on
	_card_name.text = on.name if on else ""
	_card_name.visible = on != null
	_card_result.text = "You fell"
	_card_result.add_theme_font_size_override("font_size", 52)
	_card_note.text = "The clock is still running" if on else "You will be up again in a moment"
	_card_note.add_theme_color_override("font_color", UI.SOFT)
	var up := func() -> void: roam.get_up()
	if on:
		_choose("Get up and keep going", up, "Start again from the flags", func() -> void: roam.again(on))
	elif roam.last_run != "":
		var run := roam.last_run
		_choose("Get up and keep riding", up, "Back to the top of " + run, func() -> void: roam.to_the_top(run))
	else:
		_choose("Get up and keep riding", up, "Open the map", func() -> void: roam.open_map())
	_card_t = 5.0
	_shout_t = 0.0
	_card.visible = true


func result(c: Challenges.One, v: float, medal: int, better: bool, why := "") -> void:
	_task = c
	_card_name.text = c.name
	_card_name.visible = true
	_choose("Try again from the flags", func() -> void: roam.again(c), "Keep riding from here", func() -> void: roam.get_up())
	_card_t = 9.0
	_shout_t = 0.0
	_card.visible = true
	if v < 0.0:
		_card_result.text = why
		_card_result.add_theme_font_size_override("font_size", 52)
		_card_note.text = "Best " + worth(c, c.best) if c.best > 0.0 else c.what
	else:
		_card_result.text = worth(c, v)
		_card_result.add_theme_font_size_override("font_size", 80)
		var note: String = Challenges.NAMES[medal] if medal >= 0 else "Bronze is " + worth(c, Challenges.MARKS[c.name][2])
		if medal > 0:
			note += ", " + Challenges.NAMES[medal - 1].to_lower() + " is " + worth(c, Challenges.MARKS[c.name][medal - 1])
		_card_note.text = ("New best. " if better else "Best " + worth(c, c.best) + ". ") + note
	_card_note.add_theme_color_override("font_color", Challenges.MEDALS[medal].darkened(0.25) if medal >= 0 else UI.SOFT)


func _buttons() -> void:
	_stance.text = "GOOFY" if roam.game.goofy else "REGULAR"
	_update.text = roam.game.hud.updater.label()
	_update.visible = Updater.available()
	var k := roam.game.keen
	_pace.text = "%d fps, picture %d%%" % [roundi(k.fps), roundi(k.scale * 100.0)] if k.fps > 0.0 else ""


func show_map(on: bool) -> void:
	_map.visible = on
	_pick.visible = false
	_chosen = null
	_signs.visible = not on
	_rail.visible = not on
	_map_button.text = "RIDE" if on else "MAP"
	if roam.game.hud and roam.game.hud.updater:
		_buttons()


func refresh(dt: float) -> void:
	_shout_t = maxf(_shout_t - dt, 0.0)
	_trick_t = maxf(_trick_t - dt, 0.0)
	_place_t = maxf(_place_t - dt, 0.0)
	_card_t = maxf(_card_t - dt, 0.0)
	if _card_t == 0.0:
		_card.visible = false
	_shout.modulate.a = smoothstep(0.0, 0.5, _shout_t)
	_under.modulate.a = _shout.modulate.a
	_place.modulate.a = smoothstep(0.0, 0.6, _place_t) * (0.0 if _shout_t > 0.0 or _card.visible else 1.0)
	_trick.modulate.a = smoothstep(0.0, 0.4, _trick_t) * (0.0 if _card.visible else 1.0)
	_trick.pivot_offset = _trick.size * 0.5
	_trick.scale = Vector2.ONE * (1.0 + 0.5 * smoothstep(1.5, 1.7, _trick_t))
	_dark.color.a = roam._fade
	var riding := roam.state == Roam.RIDE
	_speed.visible = riding
	_speed.text = "%d km/h" % roundi(roam.rider.speed * 3.6)
	var on := roam.tasks.on
	_clock.visible = riding and on != null
	_map_button.visible = roam.state != Roam.LIFT
	var lift := roam.lift_near() if not _card.visible else null
	_ride_up.visible = lift != null
	if lift:
		_ride_up.text = "Take the lift: " + lift.name
	var chase := roam.slide.active and riding
	var gap := roam.slide.front.distance_to(roam.rider.pos) if chase else 999.0
	_chase.visible = chase and gap < 160.0
	_chase.text = "AVALANCHE  %d m" % roundi(gap)
	_chase.add_theme_color_override("font_color", Color.WHITE.lerp(Color("ff5b45"), smoothstep(70.0, 15.0, gap)))
	if on:
		_map_button.text = "STOP"
		_clock.text = "%d" % roundi(roam.tasks.score) if on.kind == Challenges.PARK else Hud.clock(roam.tasks.clock).left(-1)
		if on.kind == Challenges.AIR:
			_clock.text = "%d m" % roundi(Vector2(roam.rider.pos.x - roam.rider.takeoff.x, roam.rider.pos.z - roam.rider.takeoff.z).length()) if roam.rider.air else "Jump!"
	elif riding:
		_map_button.text = "MAP"
	_hint.text = _say() if riding and not _card.visible else ""
	_signs.queue_redraw()
	_rail.queue_redraw()
	if roam.state == Roam.MAP:
		_map.queue_redraw()


func _say() -> String:
	var r := roam.rider
	match roam.learnt:
		0:
			return "Put your thumb down to go"
		1:
			return "Slide it left or right to turn"
		2:
			return "Lift your thumb to jump" if r.speed > 7.0 else ""
		3:
			return "In the air, thumb to one side to spin" if r.air and r.air_time > 0.15 else ""
	if r.speed < 1.0 and r.down <= 0.0 and r.time > 5.0 and mountain_flat():
		return "Left, right, left to push along"
	return ""


func mountain_flat() -> bool:
	return roam.rider.normal().y > 0.99


## Signs over what is near: flags in the colour of the run, lifts in white. Further off they shrink to a dot.
func _draw_signs() -> void:
	if roam.state != Roam.RIDE or roam.tasks.on:
		var t := roam.tasks
		if t.on and t.gate < t.on.gates.size() and roam.state == Roam.RIDE:       # the next gate
			var g: Array = t.on.gates[t.gate]
			_sign(roam.mountain.on(g[0], g[1]) + Vector3(0, 2.6, 0), "%d" % (t.on.gates.size() - t.gate), Color("e0352b") if t.gate % 2 == 0 else Color("1f5fe0"), 260.0)
		if roam.tasks.on and roam.tasks._arch.visible:
			_sign(roam.tasks.on.finish + Vector3(0, 10, 0), "FINISH", Color("e0523a"), 900.0)
		return
	for c in roam.tasks.all:
		_sign(c.start + Vector3(0, 7.5, 0), c.name, Challenges.COLORS[c.color], 420.0, c.medal)
	for l in roam.resort.lifts:
		_sign(l.bottom + Vector3(0, 10, 0), l.name + "  ▲", Color("f4f7fa"), 420.0)
	for h in roam.huts.all:
		_sign(h.at + Vector3(0, 11, 0), h.name, HUT, 260.0)


func _sign(at: Vector3, text: String, color: Color, reach: float, medal := -1) -> void:
	var cam := roam.game.cam
	var far := cam.position.distance_to(at)
	if far > reach or cam.is_position_behind(at):
		return
	var p := cam.unproject_position(at)
	var a := smoothstep(reach, reach * 0.8, far)
	var font := UI.font(800)
	var size := int(lerpf(30.0, 20.0, smoothstep(30.0, reach, far)))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * 1.1 + (size if medal >= 0 else 0)
	var box := Rect2(p.x - w * 0.5, p.y - size * 1.7, w, size * 1.7)
	var ink := UI.INK if color.get_luminance() > 0.7 else Color.WHITE
	_signs.draw_style_box(UI.box(Color(color, 0.92 * a), int(size * 0.8)), box)
	_signs.draw_line(Vector2(p.x, box.end.y), Vector2(p.x, box.end.y + 14), Color(color, a), 4.0)
	_signs.draw_string(font, Vector2(box.position.x + size * 0.55, box.position.y + size * 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(ink, a))
	if medal >= 0:
		_signs.draw_circle(Vector2(box.end.x - size * 0.9, box.get_center().y), size * 0.38, Color(Challenges.MEDALS[medal], a))


## The thumb, where it is.
func _draw_rail() -> void:
	var g := roam.game
	if roam.state != Roam.RIDE:
		return
	var w := _rail.size.x
	var y := _rail.size.y - 220.0
	var half := w * 0.5 * Game.FULL
	var ink := Color(UI.INK, 0.22)
	_rail.draw_line(Vector2(w * 0.5 - half, y), Vector2(w * 0.5 + half, y), ink, 6.0, true)
	_rail.draw_line(Vector2(w * 0.5, y - 16), Vector2(w * 0.5, y + 16), ink, 6.0, true)
	var x := w * 0.5 + g.thumb() * w * 0.5
	if g.thumb_down():
		_rail.draw_circle(Vector2(x, y + g.press() * Game.PULL), 44.0, Color(1, 1, 1, 0.55), true, -1.0, true)
		_rail.draw_circle(Vector2(x, y + g.press() * Game.PULL), 44.0, Color(UI.INK, 0.5), false, 4.0, true)
	else:
		_rail.draw_circle(Vector2(w * 0.5, y), 44.0, Color(UI.INK, 0.3), false, 5.0, true)


# --- the map

func _spots() -> Array:
	var out := []
	for c in roam.tasks.all:
		out.append([c, c.start, c.name, Challenges.COLORS[c.color]])
	for l in roam.resort.lifts:
		out.append([l, l.top, l.name, Color("f4f7fa")])
	for h in roam.huts.all:
		out.append([h, h.at, h.name, HUT])
	return out


func _draw_map() -> void:
	var cam := roam.game.cam
	for p: Dictionary in roam.mountain.info.pistes:
		var pts := PackedVector2Array()
		for i in range(0, p.line.size(), 3):
			pts.append(cam.unproject_position(roam.mountain.on(p.line[i][0], p.line[i][1])))
		_map.draw_polyline(pts, Color(1, 1, 1, 0.8), 8.0, true)
		_map.draw_polyline(pts, Resort.COLORS[p.color], 4.5, true)
	var lane := PackedVector2Array()
	for s in range(0, int(roam.game.course.finish), 12):
		lane.append(cam.unproject_position(roam.game.course.centre(s)))
	_map.draw_polyline(lane, Color("e58a1a"), 5.0, true)
	for l in roam.resort.lifts:
		_map.draw_line(cam.unproject_position(l.bottom), cam.unproject_position(l.top), Color(UI.INK, 0.75), 3.0, true)
	_names()
	for s in _spots():
		var p := cam.unproject_position(s[1])
		if s[0] is Huts.Hut:
			_cup(p, s[0] == _chosen, s[0].been)
			continue
		var big := 17.0 if s[0] is Resort.Lift else 21.0
		_map.draw_circle(p, big + 4.0, Color.WHITE if _chosen != s[0] else UI.ACCENT, true, -1.0, true)
		_map.draw_circle(p, big, s[3] if not s[0] is Resort.Lift else UI.INK, true, -1.0, true)
		if s[0] is Resort.Lift:
			_map.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(9, 6), p + Vector2(-9, 6)]), Color.WHITE)
		elif s[0].medal >= 0:
			_map.draw_circle(p, 11.0, Challenges.MEDALS[s[0].medal], true, -1.0, true)
	var me := cam.unproject_position(roam.rider.pos)
	_map.draw_circle(me, 13.0 + 5.0 * sin(roam._t * 5.0), Color(UI.ACCENT, 0.35), true, -1.0, true)
	_map.draw_circle(me, 8.0, UI.ACCENT, true, -1.0, true)
	var font := UI.font(800)
	var n := "%d of %d medals" % [roam.tasks.medals(), roam.tasks.all.size() - 1]
	_map.draw_string_outline(font, Vector2(36, 90), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color(UI.INK, 0.8))
	_map.draw_string(font, Vector2(36, 90), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
	n = "%d of %d restaurants" % [roam.huts.seen(), roam.huts.all.size()]
	_map.draw_string_outline(font, Vector2(36, 126), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, Color(UI.INK, 0.8))
	_map.draw_string(font, Vector2(36, 126), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)


## Every run's name on its line, where there is room for it.
func _names() -> void:
	var cam := roam.game.cam
	var font := UI.font(700)
	_plates.clear()
	var taken: Array[Rect2] = []
	for s in _spots():
		taken.append(Rect2(cam.unproject_position(s[1]) - Vector2(24, 24), Vector2(48, 48)))
	var size := 19
	for p: Dictionary in roam.mountain.info.pistes:
		var w := font.get_string_size(p.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 18.0
		var box := Rect2()
		var least := INF
		for t: float in [0.5, 0.42, 0.6, 0.34, 0.68, 0.26, 0.76, 0.18, 0.84]:
			var q: Array = p.line[int(t * (p.line.size() - 1))]
			var at := cam.unproject_position(roam.mountain.on(q[0], q[1]))
			for off: Vector2 in [Vector2.ZERO, Vector2(w * 0.5 + 6.0, 0), Vector2(-w * 0.5 - 6.0, 0)]:
				var b := Rect2(at + off - Vector2(w * 0.5, 15), Vector2(w, 30))
				b.position.x = clampf(b.position.x, 6.0, _map.size.x - w - 6.0)
				var over := 0.0
				for r in taken:
					over += b.intersection(r).get_area()
				if over < least:
					least = over
					box = b
			if least == 0.0:
				break
		taken.append(box)
		_plates.append([p, box])
		var color: Color = Resort.COLORS[p.color]
		var chosen: bool = _chosen is Dictionary and _chosen.name == p.name
		_map.draw_style_box(UI.box(Color.WHITE if not chosen else UI.ACCENT, 15), box.grow(2.0))
		_map.draw_style_box(UI.box(color, 13), box)
		_map.draw_string(font, box.position + Vector2(9, 21.5), p.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


## A restaurant: a steaming cup.
func _cup(p: Vector2, chosen: bool, been: bool) -> void:
	_map.draw_circle(p, 20.0, UI.ACCENT if chosen else Color.WHITE, true, -1.0, true)
	_map.draw_circle(p, 16.5, HUT if been else HUT.darkened(0.25), true, -1.0, true)
	_map.draw_rect(Rect2(p + Vector2(-8, -2), Vector2(12, 9)), Color.WHITE)
	_map.draw_arc(p + Vector2(5, 2), 3.5, -PI * 0.5, PI * 0.5, 8, Color.WHITE, 2.0, true)
	for x: float in [-5.0, -1.0]:
		_map.draw_line(p + Vector2(x, -10), p + Vector2(x + 1.5, -5), Color.WHITE, 2.0, true)


func _touch_map(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed or e is InputEventScreenTouch and e.pressed):
		return
	var best := 34.0
	var got = null
	for s in _spots():
		var d: float = roam.game.cam.unproject_position(s[1]).distance_to(e.position)
		if d < best:
			best = d
			got = s
	if got == null:
		for r in _plates:
			if r[1].grow(8.0).has_point(e.position):
				got = [r[0], null, r[0].name]
	_chosen = got[0] if got else null
	_pick.visible = got != null
	if got:
		_pick_name.text = got[2]
		if got[0] is Dictionary:
			_pick_note.text = "%s run.  %s" % [str(got[0].color).capitalize(), ABOUT[got[0].kind]]
		elif got[0] is Huts.Hut:
			_pick_note.text = "Mountain restaurant" + (".  You have been here" if got[0].been else "")
		elif got[0] is Resort.Lift:
			_pick_note.text = "Top of the lift, %d m up" % roundi(got[0].top.y - got[0].bottom.y)
		else:
			_pick_note.text = got[0].what + (".  Best " + worth(got[0], got[0].best) if got[0].best > 0.0 else "")
