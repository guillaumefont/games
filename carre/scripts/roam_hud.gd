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
var _trick_what: Label
var _place: Label
var _hint: Label
var _hop: Button                      # the lift close by: `Game` reads the taps on it, so that a second finger can
var _hop_look := -1
var _clock: Label
var _record: Label                   # the best, under the clock
var _gap: Label                      # ahead or behind it at the last gate
var _gap_t := 0.0
var _slow := 0.0                      # s they have crept along the flat
var _map_button: Button
var _signs: Control
var _rail: Control
const GOLDEN := Color("a8740a")        # stars, on paper
const HUT := Color("c9772b")
const ABOUT := {"kickers": "Kickers to fly off", "jumps": "Tabletops, one after another", "walls": "As steep as it gets",
	"slalom": "Tight slalom gates", "giant": "Giant slalom gates", "pitches": "Steep pitches, a jump into each", "path": "Across the hill",
	"ledge": "A ledge cut into the wall, nothing beside it", "pipe": "A gully with walls to ride up", "woods": "It parts round the trees and meets again",
	"wing": "With the wing: ramps, and long high jumps", "stream": "Down a frozen stream and its falls", "hamlet": "Between the chalets, and off their roofs"}

var _card: PanelContainer
var _card_name: Label
var _card_result: Label
var _card_note: Label
var _way_signs: Array[Control] = []
var _card_next: Label                 # stars, and what they open next
var _ways: Array[Button] = []         # the card's two buttons
var _does := [Callable(), Callable()]  # and what they do
var _edge: Array[Rect2] = []           # the names at the picture's edge, so that none covers another
var _names := []                      # on the map: [text, colour, size, from (world), to (world) or null, side]
var _named := 0.0                     # the zoom they were placed for
var _named_at := Vector2.INF
var _fingers := {}                    # on the map: index -> where
var _tap := Vector2.INF               # a finger that has not moved yet
var _tapped := -1000                  # ms, the last tap on nothing
var _pace: Label                      # frames a second and how finely drawn, for a word about a slow phone
var _map: Control
var _pick: PanelContainer
var _pick_name: Label
var _pick_note: Label
var _update: Button
var _stance: Button
var _aside := {}                     # how far each badge is off its place on the map, now and where it goes
var _music: Button
var _ghost: Button
var _kits: Array[Button] = []        # snowboard or skis: what is lit is on their feet
var _dark: ColorRect
var _shout_t := 0.0
var _trick_t := 0.0
var _place_t := 0.0
var _fell := false                    # the card is about a fall they are still down from
var _card_t := 0.0
var _task: Challenges.One
var _chosen = null
var _from_here := []                  # the posts of the flat the rider stands on


func setup(r: Roam) -> void:
	roam = r
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var top := _notch() + 28.0

	_signs = _layer(_draw_signs)
	_rail = _layer(_draw_rail)

	_speed = _line(42, 800)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_speed.position = Vector2(36, top)
	_clock = _line(64, 900)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_clock.position = Vector2(34, top + 48)

	_record = _line(28, 700)
	_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_record.position = Vector2(36, top + 126)
	_gap = _wide(72, 900, top + 420)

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
	_under.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_under.offset_left = 40
	_under.offset_right = -40
	_place = _wide(44, 800, top + 100)
	_trick = _line(62, 900)
	_trick.add_theme_color_override("font_color", Color("ffe07a"))
	_trick_what = _line(30, 800)
	_hint = _wide(38, 800, 0.0)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -400
	_hint.offset_bottom = -340
	_hint.offset_left = 50
	_hint.offset_right = -50
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hop = UI.button("")
	_hop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hop.focus_mode = Control.FOCUS_NONE
	_hop.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hop.offset_left = -190
	_hop.offset_right = 190
	_hop.offset_top = -440
	_hop.offset_bottom = -344
	_hop.visible = false
	_root.add_child(_hop)


	_card = _panel()
	_card.offset_top = top + 100
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_card.add_child(col)
	_card_name = _mid(col, 30, 700, UI.SOFT)
	_card_result = _mid(col, 80, 900, UI.INK)
	_card_note = _mid(col, 28, 700, UI.SOFT)
	_card_name.custom_minimum_size.y = 40              # as high whatever it says, so that the buttons are always in the same place
	_card_result.custom_minimum_size.y = 98
	_card_result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for look: String in ["normal", "hover", "pressed", "focus"]:
			b.get_theme_stylebox(look).content_margin_left = 92      # room for its sign
		var sign_ := UI.sign_(Color.WHITE if i == 0 else UI.INK)
		b.add_child(sign_)
		_way_signs.append(sign_)
		if i:
			var between := Control.new()
			between.custom_minimum_size.y = 6
			col.add_child(between)
		col.add_child(b)
		_ways.append(b)
	_card_next = _mid(col, 28, 800, GOLDEN)
	_card_next.custom_minimum_size.y = 46
	_card_next.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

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
	_pick.offset_bottom = -128
	_pick.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 6)
	_pick.add_child(pc)
	_pick_name = _mid(pc, 40, 800, UI.INK)
	_pick_note = _mid(pc, 26, 600, UI.SOFT)
	var go := _small("Remove the marker", false)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void:
		roam.unmark()
		_pick.visible = false
		_chosen = null)
	pc.add_child(go)
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -96
	foot.offset_bottom = -32
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	_map.add_child(foot)
	var kits := HBoxContainer.new()
	kits.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	kits.offset_top = -286
	kits.offset_bottom = -214
	kits.alignment = BoxContainer.ALIGNMENT_CENTER
	kits.add_theme_constant_override("separation", 10)
	_map.add_child(kits)
	for i in 2:
		var b := _small(["SNOWBOARD", "SKIS"][i], true)
		b.custom_minimum_size.x = 196
		b.pressed.connect(func() -> void:
			roam.game.wear(i)
			_buttons())
		kits.add_child(b)
		_kits.append(b)
	_stance = _small("", false)
	_stance.pressed.connect(func() -> void:
		roam.game.switch_stance()
		_buttons())
	kits.add_child(_stance)
	_pick.visibility_changed.connect(func() -> void: kits.visible = not _pick.visible)      # it lies where they are
	_music = _small("", false)
	_music.pressed.connect(func() -> void:
		roam.game.mute()
		_buttons())
	foot.add_child(_music)
	_ghost = _small("", false)
	_ghost.pressed.connect(func() -> void:
		roam.game.haunt()
		_buttons())
	foot.add_child(_ghost)
	_update = _small("", false)
	_update.pressed.connect(func() -> void: roam.game.updater.tap())
	roam.game.updater.changed.connect(_buttons)
	foot.add_child(_update)
	for b: Button in [_music, _ghost, _update]:      # three in the width of a phone
		b.custom_minimum_size.x = 160
		for look: String in ["normal", "hover", "pressed"]:
			var slim: StyleBox = b.get_theme_stylebox(look).duplicate()
			slim.content_margin_left = 16
			slim.content_margin_right = 16
			b.add_theme_stylebox_override(look, slim)
	_pace = UI.label("", 22, 600, UI.SOFT)
	_pace.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_pace.offset_left = 36
	_pace.offset_top = -136
	_map.add_child(_pace)
	for i in 2:
		var z := UI.button(["+", "–"][i], false)
		z.add_theme_font_size_override("font_size", 40)
		z.custom_minimum_size = Vector2(76, 76)
		for look: String in ["normal", "hover", "pressed"]:
			var round_ := UI.box(Color(UI.PAPER, 0.92 if look != "pressed" else 0.7), 38)
			round_.set_content_margin_all(0)
			z.add_theme_stylebox_override(look, round_)
		z.focus_mode = Control.FOCUS_NONE
		z.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		z.offset_left = -104
		z.offset_right = -28
		z.offset_top = -520 + i * 88
		z.offset_bottom = z.offset_top + 76
		z.pressed.connect(func() -> void: roam.zoom_map([1.7, 1.0 / 1.7][i], _map.size * 0.5, _map.size))
		_map.add_child(z)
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
	var l := _on_snow(UI.label("", size, weight, Color.WHITE))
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


## Is this place on the glass the offer of a lift? A thumb's breadth round it counts too.
func on_hop(at: Vector2) -> bool:
	return _hop.visible and _hop.get_global_rect().grow(18.0).has_point(at)


func _show_hop(riding: bool) -> void:
	var l := roam.offered if riding else null
	_hop.visible = l != null
	if l == null:
		return
	var yes := roam.wanted == l
	_hop.text = "Getting on" if yes else "↑ " + l.title()
	if l.shut:
		_hop.text = "Closed: %d more ★" % roam.progress.missing(l)
	var look := 2 if l.shut else int(yes)
	if _hop_look != look:
		_hop_look = look
		var bg: Color = [Color(UI.PAPER, 0.95), Color("2f9e5b"), Color(0.82, 0.86, 0.90, 0.95)][look]
		_hop.add_theme_stylebox_override("normal", UI.box(bg, 48))
		_hop.add_theme_color_override("font_color", Color.WHITE if yes else UI.INK)


func shout(what: String, under: String, for_ := 2.4) -> void:
	_shout.text = what
	_shout.add_theme_font_size_override("font_size", 76 if what.length() < 14 else 56)
	_under.text = under
	_shout_t = for_
	_card.visible = false


func hush() -> void:
	_shout_t = 0.0


## Under the card: the stars this has brought, and what is next.
func earned(n: int) -> void:
	var p := roam.progress
	var has := "+%d ★" % n if n > 0 else "%d ★" % p.stars()
	_card_next.text = has + "   " + (p.lift(p.news).title() + " is open!" if p.news >= 0 else p.next_up())


## What the rider has just done, beside them, and what it was worth.
func trick(what: String, points := 0) -> void:
	_trick.text = "%d" % points if points > 0 else what
	_trick_what.text = what if points > 0 else ""
	_trick_t = 1.7


## Seconds against the best at a gate.
func gap(s: float) -> void:
	_gap.text = "%+.2f" % s
	_gap.add_theme_color_override("font_color", Color("5fe08a") if s < 0.005 else Color("ff7a66"))
	_gap_t = 1.3


func place(what: String) -> void:
	_place.text = what
	_place_t = 2.6


static func worth(c: Challenges.One, v: float) -> String:
	match c.kind:
		Challenges.AIR:
			return "%.1f m" % v
		Challenges.PARK:
			return "%d" % roundi(v)
	return clock(v)


## The two things to choose from on the card, the same everywhere (Guillaume, 2026-12-30: "Add icons to retry/continue menu and keep it
## consistent"): going on is always the first and the dark one, going back the second. `sign_`: "retry" or "map".
func _choose(second: String, sign_: String, other: Callable) -> void:
	_ways[0].text = "Keep riding"
	_ways[1].text = second
	_way_signs[0].set_meta("sign", "on")
	_way_signs[1].set_meta("sign", sign_)
	for w in _way_signs:
		w.queue_redraw()
	_does = [func() -> void: roam.get_up(), other]


func no_card() -> void:
	if _card:
		_card.visible = false


## After a fall: get up, or go back to the start.
func fallen() -> void:
	var on := roam.tasks.on
	_task = on
	_card_name.text = on.name if on else roam.last_run
	_card_result.text = "You fell"
	_card_result.add_theme_font_size_override("font_size", 52)
	_card_note.text = "The clock is still running" if on else "You will be up again in a moment"
	_card_note.add_theme_color_override("font_color", UI.SOFT)
	if on:
		_choose("Try again from the flags", "retry", func() -> void: roam.again(on))
	elif roam.last_run != "":
		var run := roam.last_run
		_choose("Back to the top", "retry", func() -> void: roam.to_the_top(run))
	else:
		_choose("Open the map", "map", func() -> void: roam.open_map())
	_card_next.text = ""
	_card_t = 5.0
	_fell = true
	_shout_t = 0.0
	_card.visible = true


const PLACES := ["1st", "2nd", "3rd", "4th"]


func result(c: Challenges.One, v: float, medal: int, better: bool, why := "") -> void:
	_task = c
	_card_name.text = c.name
	_choose("Try again from the flags", "retry", func() -> void: roam.again(c))
	earned(0)
	_card_t = 9.0
	_fell = false
	_shout_t = 0.0
	_card.visible = true
	if v < 0.0:
		_card_result.text = why
		_card_result.add_theme_font_size_override("font_size", 52)
		_card_note.text = "Best " + worth(c, c.best) if c.best > 0.0 else c.what
	elif c.kind == Challenges.CROSS:
		_card_result.text = PLACES[roam.tasks.place - 1]
		_card_result.add_theme_font_size_override("font_size", 80)
		_card_note.text = worth(c, v) + (", a new best" if better else ".  Best " + worth(c, c.best))
	else:
		_card_result.text = worth(c, v)
		_card_result.add_theme_font_size_override("font_size", 80)
		var note: String = Challenges.NAMES[medal] if medal >= 0 else "Bronze is " + worth(c, Challenges.MARKS[c.name][2])
		if medal > 0:
			note += ", " + Challenges.NAMES[medal - 1].to_lower() + " is " + worth(c, Challenges.MARKS[c.name][medal - 1])
		_card_note.text = ("New best. " if better else "Best " + worth(c, c.best) + ". ") + note
	_card_note.add_theme_color_override("font_color", Challenges.MEDALS[medal].darkened(0.25) if medal >= 0 else UI.SOFT)


func _buttons() -> void:
	for i in _kits.size():
		var on := i == roam.game.kit
		for look: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			_kits[i].add_theme_color_override(look, Color.WHITE if on else UI.INK)
		for look: String in ["normal", "hover", "pressed"]:
			_kits[i].add_theme_stylebox_override(look, UI.box(UI.INK if on else Color(UI.PAPER, 0.92), 36))
	_stance.text = "GOOFY" if roam.game.goofy else "REGULAR"
	_stance.visible = roam.game.kit == Rider.BOARD
	_music.text = "MUSIC ON" if roam.game.music.on else "MUSIC OFF"
	_ghost.text = "GHOST ON" if roam.tasks.ghost else "GHOST OFF"
	_update.text = roam.game.updater.label()
	_update.visible = Updater.available()
	var k := roam.game.keen
	_pace.text = "%d fps, picture %d%%" % [roundi(k.fps), roundi(k.scale * 100.0)] if k.fps > 0.0 else ""


func show_map(on: bool) -> void:
	_map.visible = on
	_pick.visible = false
	_chosen = null
	_fingers.clear()
	_named = 0.0
	_signs.visible = not on
	_rail.visible = not on
	_map_button.text = "RIDE" if on else "MAP"
	if roam.game.updater:
		_buttons()


func refresh(dt: float) -> void:
	_shout_t = maxf(_shout_t - dt, 0.0)
	_trick_t = maxf(_trick_t - dt, 0.0)
	_place_t = maxf(_place_t - dt, 0.0)
	_card_t = maxf(_card_t - dt, 0.0)
	if _fell and roam.rider.down <= 0.0:          # up again: nothing left to say but the way back, for a moment
		_fell = false
		_card_note.text = ""
		_card_t = minf(_card_t, 1.2)
	if _card_t == 0.0:
		_card.visible = false
	_shout.modulate.a = smoothstep(0.0, 0.5, _shout_t)
	_under.modulate.a = _shout.modulate.a
	_place.modulate.a = smoothstep(0.0, 0.6, _place_t) * (0.0 if _shout_t > 0.0 or _card.visible else 1.0)
	_trick.modulate.a = smoothstep(0.0, 0.4, _trick_t) * (0.0 if _card.visible else 1.0)
	_trick_what.modulate.a = _trick.modulate.a
	if _trick.modulate.a > 0.0 and not roam.game.cam.is_position_behind(roam.rider.pos):
		var by := roam.game.cam.unproject_position(roam.rider.pos + Vector3(0, 1.4, 0))
		var room := _root.size.x - 24.0 - maxf(_trick.size.x, _trick_what.size.x)
		_trick.position = Vector2(minf(by.x + 70.0, room), by.y - 110.0 - 26.0 * (1.7 - _trick_t))
		if roam.rider.kit == Rider.WING:             # under them, clear of the canopy
			var wide := _trick.get_minimum_size().x
			_trick.position = Vector2(clampf(by.x - wide * 0.5, 24.0, maxf(_root.size.x - 24.0 - wide, 24.0)), by.y + 120.0)
		_trick_what.position = _trick.position + Vector2(2, 66)
	_trick.pivot_offset = _trick.size * 0.5
	_trick.scale = Vector2.ONE * (1.0 + 0.5 * smoothstep(1.5, 1.7, _trick_t))
	_gap_t = maxf(_gap_t - dt, 0.0)
	_gap.modulate.a = smoothstep(0.0, 0.35, _gap_t) * (0.0 if _card.visible else 1.0)
	_dark.color.a = roam._fade
	var riding := roam.state == Roam.RIDE
	_speed.visible = riding
	_speed.text = "%d km/h" % roundi(roam.rider.speed * 3.6)
	if roam.rider.flying:
		var up := roam.rider.pos.y - roam.mountain.height(roam.rider.pos.x, roam.rider.pos.z)
		if up > 2.5:                                 # a jump, not skis held just clear of the snow in a turn
			_speed.text += "   %d m up" % roundi(up)
	var on := roam.tasks.on
	_clock.visible = riding and on != null
	_place.position.y = _clock.position.y + (126.0 if _clock.visible else 52.0)        # under the best time, never over it
	_record.visible = _clock.visible and (on.best > 0.0 or on.kind == Challenges.CROSS)
	if _record.visible:
		_record.text = "Best  " + worth(on, on.best) if on.kind != Challenges.CROSS else PLACES[roam.tasks.place - 1]
	_map_button.visible = roam.state not in [Roam.LIFT, Roam.SHOW]
	if on:
		_map_button.text = "STOP"
		_clock.text = "%d" % roundi(roam.tasks.score) if on.kind == Challenges.PARK else clock(roam.tasks.clock).left(-1)
		if on.kind == Challenges.AIR:
			_clock.text = "%d m" % roundi(Vector2(roam.rider.pos.x - roam.rider.takeoff.x, roam.rider.pos.z - roam.rider.takeoff.z).length()) if roam.rider.air else "Jump!"
	elif riding:
		_map_button.text = "MAP"
	_show_hop(riding)
	_hint.text = _say() if riding and not _hop.visible and not _card.visible else ""
	_creeping(dt)
	_signs.queue_redraw()
	_rail.queue_redraw()
	if roam.state == Roam.MAP:
		_map.queue_redraw()


func _say() -> String:
	var r := roam.rider
	if _slow > 0.0 and roam.learnt > 0:
		return "Swing your thumb to push"
	if roam.learnt > 2 and not r.air and r.down <= 0.0 and r.steps < 0.2 and r.speed < 5.0 and r.normal().y < 0.975 and Rider._along(r.dir, r.normal()).y > 0.06:
		return "Swing your thumb left and right to climb"
	if r.kit == Rider.WING and roam.floats < 3:
		if r.flying:
			return ("Let go to drop" if r.float_ else "Put your thumb down to float") if r.loft < 0.2 and r.thrown else ""
		if roam.floats > 0 and r.speed > Rider.LOFT_WIND[1]:
			return "Turn hard and the wing lifts your skis"
		return "Lift your thumb on a ramp and the wing carries you" if r.speed > Rider.WIND and not r.air else ("Get some speed to fill the wing" if r.speed > 1.0 and not r.air else "")
	match roam.learnt:
		0:
			return "Put your thumb down to go"
		1:
			return "Slide it left or right to turn"
		2:
			return "Lift your thumb to jump" if r.speed > 7.0 else ""
		3:
			return "In the air, one quick swipe: sideways spins, up or down flips. Lift your thumb to stop" if r.air and r.air_time > 0.1 else ""
	return ""


## Creeping along where it is flat: shown how to push, each time until they have done it often enough, later only when
## they seem stuck.
func _creeping(dt: float) -> void:
	var r := roam.rider
	var knows := roam.pushed >= 24
	if roam.state != Roam.RIDE or r.air or r.down > 0.0 or r.rail or r.normal().y < 0.975 or r.speed > (3.0 if knows else 6.5) or r.pushing > 0.0 and knows:
		_slow = -2.5 if knows else -0.4
	else:
		_slow = minf(_slow + dt, 1.0)


## A thumb that swings from side to side, over the place where theirs is.
func _draw_push() -> void:
	if _slow <= 0.0 or _card.visible or roam.learnt == 0:
		return
	var a := smoothstep(0.0, 0.3, _slow)
	var mid := Vector2(_signs.size.x * 0.5, _signs.size.y - 250.0)
	var x := sin(roam._t * 7.0)
	_signs.draw_line(mid - Vector2(150, 0), mid + Vector2(150, 0), Color(1, 1, 1, 0.35 * a), 10.0, true)
	for s: float in [-1.0, 1.0]:
		var tip := mid + Vector2(212 * s, 0)
		var lit := 0.35 + 0.6 * maxf(x * s, 0.0)
		_signs.draw_polyline(PackedVector2Array([tip + Vector2(-20 * s, -24), tip, tip + Vector2(-20 * s, 24)]), Color(1, 1, 1, lit * a), 9.0, true)
	_signs.draw_circle(mid + Vector2(150 * x, 0), 40.0, Color(UI.ACCENT, a), true, -1.0, true)
	_signs.draw_circle(mid + Vector2(150 * x, 0), 40.0, Color(1, 1, 1, a), false, 5.0, true)


## Signs over what is near: flags in the colour of the run, lifts in white. Further off they shrink to a dot.
func _draw_signs() -> void:
	_draw_push()
	if roam.state != Roam.RIDE or roam.tasks.on:
		if roam.tasks.on and roam.tasks._arch.visible:
			_sign(roam.tasks.on.finish + Vector3(0, 10, 0), "FINISH", Color("e0523a"), 900.0)
		return
	_leaving()
	for c in roam.tasks.all:
		if _from_here.any(func(p: Array) -> bool: return p[0] == c.name):
			continue
		_sign(c.start + Vector3(0, 7.5, 0), c.name, Challenges.COLORS[c.color], 420.0, c.medal)
	for l in roam.resort.lifts:
		if l.shut:
			_sign(l.bottom + Vector3(0, 10, 0), "%s  %d ★" % [l.title(), roam.progress.missing(l)], Progress.SHUT, 300.0)
		else:
			_sign(l.bottom + Vector3(0, 10, 0), l.title() + "  ▲", Color("f4f7fa"), 420.0)
	for h in roam.huts.all:
		_sign(h.at + Vector3(0, 11, 0), h.name, HUT, 130.0 if h.small else 260.0)
	if roam.marker != Vector3.INF:
		var far := roam.rider.pos.distance_to(roam.marker)
		_toward(roam.marker + Vector3(0, 6, 0), "%s  %s" % [roam.marker_name, "%.1f km" % (far / 1000.0) if far > 950.0 else "%d m" % (roundi(far / 10.0) * 10)],
			UI.ACCENT, true)


## On the flat at the top of a lift: which runs leave from here, over their posts or in an arrow towards them.
func _leaving() -> void:
	_from_here.clear()
	_edge.clear()
	var r := roam.rider
	if r.speed > 9.0 or roam.tops.flat_at(Vector2(r.pos.x, r.pos.z)).is_empty():
		return
	for p: Array in roam.tops.posts:
		if r.pos.distance_to(p[2]) < 115.0:
			_from_here.append(p)
			_toward(p[2] + Vector3(0, 3.6, 0), p[0], p[1], false)


## Shows where a place is: over it when it is in the picture, an arrow at the edge towards it when it isn't.
func _toward(at: Vector3, text: String, color: Color, pin: bool) -> void:
	var cam := roam.game.cam
	var size := _signs.size
	var room := Rect2(60, 330, size.x - 120, size.y - 330 - 470)
	var there := cam.global_transform.affine_inverse() * at
	var p := cam.unproject_position(at) if there.z < -1.0 else Vector2.INF
	var font := UI.font(800)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	if p != Vector2.INF and room.grow_individual(-w * 0.5 if not pin else 0.0, 0, -w * 0.5 if not pin else 0.0, 0).has_point(p):
		if not pin:
			_sign(at, text, color, 300.0)
			return
		_pin(_signs, p, 1.0)
		p.y -= 62.0
	else:
		var way := Vector2(there.x, -there.y)
		if there.z > -1.0:                       # behind: down and round to that side
			way = Vector2(there.x, maxf(absf(there.x) * 0.4, 60.0))
		way = way.normalized()
		var mid := room.get_center()
		var k := minf(room.size.x * 0.5 / maxf(absf(way.x), 0.001), room.size.y * 0.5 / maxf(absf(way.y), 0.001))
		p = mid + way * k
		var o := way.orthogonal()
		_signs.draw_colored_polygon(PackedVector2Array([p + way * 34.0, p + o * 20.0 - way * 4.0, p - o * 20.0 - way * 4.0]), color)
		p -= way * 30.0
		p.x -= signf(way.x) * 8.0
	p.x = clampf(p.x, w * 0.5 + 86.0, size.x - w * 0.5 - 86.0)
	if not pin:
		var box := Rect2(p.x - w * 0.5 - 14.0, p.y - 22.0, w + 28.0, 44.0)
		while _edge.any(func(o: Rect2) -> bool: return o.intersects(box)):       # two runs the same way: one under the other
			box.position.y += 50.0
		_edge.append(box)
		p.y = box.position.y + 22.0
		_signs.draw_style_box(UI.box(Color(color, 0.92), 20), box)
		_signs.draw_string(font, p + Vector2(-w * 0.5, 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
		return
	_signs.draw_string_outline(font, p + Vector2(-w * 0.5, 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 10, Color(UI.INK, 0.75))
	_signs.draw_string(font, p + Vector2(-w * 0.5, 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)


## A map pin with its point at `p`.
static func _pin(on: Control, p: Vector2, big: float) -> void:
	var c := p + Vector2(0, -30.0) * big
	for l: Array in [[17.0, Color.WHITE], [13.5, UI.ACCENT]]:
		var r: float = l[0] * big
		on.draw_circle(c, r, l[1], true, -1.0, true)
		on.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.92, r * 0.4), c + Vector2(r * 0.92, r * 0.4), p + Vector2(0, 2.0 if l[0] > 15.0 else -4.0) * big]), l[1])
	on.draw_circle(c, 5.5 * big, Color.WHITE, true, -1.0, true)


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

## Closer than this the map tells more: names, lifts, restaurants. The whole mountain only has the starts of the challenges (Guillaume,
## 2026-12-31: "the map, when you see all the slopes, is too heavy. Maybe remove the trace of each slope and just put the start of
## each challenge").
const CLOSE := 1.6


func _spots() -> Array:
	var out := []
	for c in roam.tasks.all:
		out.append([c, c.start, c.name, Challenges.COLORS[c.color] if roam.progress.is_open(c.name) else Progress.SHUT])
	if roam.map_zoom > CLOSE:
		for l in roam.resort.lifts:
			out.append([l, l.bottom.lerp(l.top, 0.62), l.name, UI.INK if not l.shut else Progress.SHUT.darkened(0.2)])
		for h in roam.huts.all:
			out.append([h, h.at, h.name, HUT])
	elif not roam.progress.all_open():                                 # far out, of the lifts only the one that comes next
		var l := roam.progress.lift(roam.progress.step + 1)
		out.append([l, l.bottom.lerp(l.top, 0.62), l.name, Progress.SHUT.darkened(0.2)])
	return out


## Where a badge is on the paper: over its place, or a little beside it where starts are close together.
func _badge(s: Array) -> Vector2:
	return roam.game.cam.unproject_position(s[1]) + _aside.get(s[2], [Vector2.ZERO, Vector2.ZERO])[0]


## Moves badges that lie on each other apart.
func _part() -> void:
	var spots := _spots()
	var at := PackedVector2Array()
	for s: Array in spots:
		at.append(roam.game.cam.unproject_position(s[1]))
	var from := at.duplicate()
	var room := 54.0 * _icon_size()
	for turn in 80:
		var moved := false
		for i in at.size():
			for k in range(i + 1, at.size()):
				var d := at[k] - at[i]
				var l := d.length()
				if l < room:
					var way := d / l if l > 0.5 else Vector2.RIGHT.rotated(i * 2.4)
					at[i] -= way * (room - l) * 0.5
					at[k] += way * (room - l) * 0.5
					moved = true
		if not moved:
			break
	for i in at.size():
		var was: Vector2 = _aside.get(spots[i][2], [Vector2.ZERO])[0]
		_aside[spots[i][2]] = [was, at[i] - from[i]]


func _on_map(line: Array, step: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, line.size() + step - 1, step):
		var q: Array = line[mini(i, line.size() - 1)]
		pts.append(roam.game.cam.unproject_position(roam.mountain.on(q[0], q[1])))
	return pts


## The badges glide to their places.
func _settle() -> void:
	for n: String in _aside:
		_aside[n][0] = (_aside[n][0] as Vector2).lerp(_aside[n][1], 0.2)


func _draw_map() -> void:
	var cam := roam.game.cam
	var fat := lerpf(1.0, 1.5, inverse_lerp(1.0, Roam.MAP_ZOOM, roam._zoom_now))
	if roam.map_zoom > CLOSE:
		for l in roam.resort.lifts:
			_lift(cam.unproject_position(l.bottom), cam.unproject_position(l.top), is_same(l, _chosen), fat, l.shut)
	elif not roam.progress.all_open():
		var l := roam.progress.lift(roam.progress.step + 1)
		_lift(cam.unproject_position(l.bottom), cam.unproject_position(l.top), is_same(l, _chosen), fat, true)
	if _chosen is Challenges.One and _chosen.line.size() > 1:         # only the one they ask for shows its way down
		var pts := PackedVector2Array()
		for q: Vector2 in _chosen.line:
			pts.append(cam.unproject_position(roam.mountain.on(q.x, q.y)))
		_map.draw_polyline(pts, Color.WHITE, 12.0 * fat, true)
		_map.draw_polyline(pts, Challenges.COLORS[_chosen.color], 7.0 * fat, true)
		_map.draw_circle(pts[-1], 8.0 * fat, Color.WHITE, true, -1.0, true)
		_map.draw_circle(pts[-1], 5.0 * fat, Challenges.COLORS[_chosen.color], true, -1.0, true)
	# the names find new places once the map has stopped moving
	if absf(roam._zoom_now / roam.map_zoom - 1.0) < 0.01 and (_named != roam.map_zoom or _fingers.is_empty() and _named_at != roam.map_off):
		_named = roam.map_zoom
		_named_at = roam.map_off
		_part()
		_place_names()
	for n: Array in _names:
		_name(n)
	_settle()
	var small := _icon_size()
	var spots := _spots()
	for s: Array in spots:
		var a: Array = _aside.get(s[2], [])
		if a.size() == 2:
			if (a[0] as Vector2).length() > 14.0:                      # it stands beside its place: a line to it
				var foot := cam.unproject_position(s[1])
				_map.draw_line(foot, foot + a[0], Color.WHITE, 5.0, true)
				_map.draw_line(foot, foot + a[0], s[3], 2.5, true)
				_map.draw_circle(foot, 4.5, s[3], true, -1.0, true)
	for s: Array in spots:
		_map.draw_set_transform(_badge(s), 0.0, Vector2.ONE * small)
		_icon(s, Vector2.ZERO)
	_map.draw_set_transform(Vector2.ZERO)
	if roam.marker != Vector3.INF:
		_pin(_map, cam.unproject_position(roam.marker), 1.35)
	var me := cam.unproject_position(roam.rider.pos)
	_map.draw_circle(me, 17.0 + 7.0 * sin(roam._t * 5.0), Color(UI.ACCENT, 0.4), true, -1.0, true)
	_map.draw_circle(me, 11.0, Color.WHITE, true, -1.0, true)
	_map.draw_circle(me, 8.0, UI.ACCENT, true, -1.0, true)
	_map.draw_rect(Rect2(0, _map.size.y - 116.0, _map.size.x, 116.0), Color(UI.PAPER, 0.9))
	if roam.marker == Vector3.INF:
		var say := "Touch a start to see its run" if roam.map_zoom <= CLOSE else "Touch a place to put a marker there"
		var from := Vector2(0, _map.size.y - 150.0)
		_map.draw_string_outline(UI.font(800), from, say, HORIZONTAL_ALIGNMENT_CENTER, _map.size.x, 28, 10, Color.WHITE)
		_map.draw_string(UI.font(800), from, say, HORIZONTAL_ALIGNMENT_CENTER, _map.size.x, 28, UI.INK)
	_map.draw_style_box(UI.box(Color(UI.PAPER, 0.9), 36), Rect2(_map_button.position, _map_button.size))
	var font := UI.font(800)
	var top := _notch() + 62.0
	var n := "%d of %d medals" % [roam.tasks.medals(), roam.tasks.all.size()]
	_map.draw_string_outline(font, Vector2(36, top), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color(UI.INK, 0.8))
	_map.draw_string(font, Vector2(36, top), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
	n = "%d of %d restaurants" % [roam.huts.seen(), roam.huts.all.size()]
	_map.draw_string_outline(font, Vector2(36, top + 36), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, Color(UI.INK, 0.8))
	_map.draw_string(font, Vector2(36, top + 36), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	n = "★ %d   " % roam.progress.stars() + roam.progress.next_up()
	_map.draw_string_outline(font, Vector2(36, top + 74), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, 9, Color(UI.INK, 0.85))
	_map.draw_string(font, Vector2(36, top + 74), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("ffd766"))


## Smaller while the whole mountain is in sight: there are many.
func _icon_size() -> float:
	return lerpf(0.8, 1.0, smoothstep(1.0, 1.8, roam._zoom_now))


## A lift: its cable from foot to top. The badge in the middle is one of the `_spots`.
func _lift(a: Vector2, b: Vector2, chosen: bool, fat: float, shut := false) -> void:
	_map.draw_line(a, b, Challenges.GOLD if chosen else Color(1, 1, 1, 0.85), (12.0 if chosen else 6.0) * fat, true)
	var ink := UI.INK if not shut else Progress.SHUT.darkened(0.2)
	_map.draw_line(a, b, ink, 2.5 * fat, true)
	for p: Vector2 in [a, b]:
		_map.draw_circle(p, 6.0 * fat, ink, true, -1.0, true)


func _icon(s: Array, p: Vector2) -> void:
	var chosen: bool = is_same(s[0], _chosen)
	if s[0] is Huts.Hut:
		_cup(p, chosen, s[0].been)
		return
	var white := Color.WHITE
	if s[0] is Resort.Lift:
		if s[0].shut:
			_padlock(p, chosen)
			return
		var tile := Rect2(p - Vector2(17, 17), Vector2(34, 34))      # a chair on its cable
		_map.draw_style_box(UI.box(Challenges.GOLD if chosen else UI.INK, 9), tile.grow(2.5))
		_map.draw_style_box(UI.box(white, 7), tile)
		_map.draw_line(p + Vector2(-12, -8), p + Vector2(12, -13), UI.INK, 2.5, true)
		_map.draw_polyline(PackedVector2Array([p + Vector2(0, -10), p + Vector2(0, -3), p + Vector2(-8, -3), p + Vector2(-8, 6), p + Vector2(8, 6)]), UI.INK, 2.5, true)
		_map.draw_line(p + Vector2(8, 6), p + Vector2(8, 11), UI.INK, 2.5, true)
		_map.draw_line(p + Vector2(-8, 0), p + Vector2(8, 0), UI.INK, 2.5, true)
		return
	var c: Challenges.One = s[0]
	_map.draw_circle(p, 25.0, UI.ACCENT if chosen else white, true, -1.0, true)
	_map.draw_circle(p, 21.0, s[3], true, -1.0, true)
	if c.medal >= 0:                                         # the medal won hangs over it
		_map.draw_circle(p + Vector2(0, -27), 11.0, white, true, -1.0, true)
		_map.draw_circle(p + Vector2(0, -27), 8.5, Challenges.MEDALS[c.medal], true, -1.0, true)
		_map.draw_arc(p + Vector2(0, -27), 5.5, 0.0, TAU, 16, Color(1, 1, 1, 0.6), 1.5, true)
	match c.kind:
		Challenges.CROSS:                                    # over the rolls
			var wave := PackedVector2Array()
			for i in 25:
				wave.append(p + Vector2(i - 12, 4.0 - 7.0 * absf(sin(i * PI / 12.0))))
			_map.draw_polyline(wave, white, 3.0, true)
			_map.draw_circle(p + Vector2(-1, -9), 3.5, white, true, -1.0, true)
		Challenges.RUN:                                      # a flag
			_map.draw_line(p + Vector2(-5, 11), p + Vector2(-5, -11), white, 3.0, true)
			_map.draw_colored_polygon(PackedVector2Array([p + Vector2(-4, -11), p + Vector2(10, -6), p + Vector2(-4, 0)]), white)
		Challenges.GATES:                                    # poles, and the way between them
			_map.draw_polyline(PackedVector2Array([p + Vector2(1, -12), p + Vector2(7, -6), p + Vector2(-6, 2), p + Vector2(1, 11)]), white, 3.0, true)
			_map.draw_circle(p + Vector2(-3, -6), 3.0, white, true, -1.0, true)
			_map.draw_circle(p + Vector2(4, 3), 3.0, white, true, -1.0, true)
		Challenges.AIR:                                      # off a kicker
			_map.draw_colored_polygon(PackedVector2Array([p + Vector2(-12, 9), p + Vector2(0, 9), p + Vector2(0, 1)]), white)
			_map.draw_arc(p + Vector2(4, 4), 11.0, -PI * 0.72, -PI * 0.05, 12, white, 3.0, true)
		Challenges.FLY:                                      # under a wing
			_map.draw_arc(p + Vector2(0, 5), 14.0, -PI * 0.86, -PI * 0.14, 16, white, 5.0, true)
			for x: float in [-11.0, 0.0, 11.0]:
				_map.draw_line(p + Vector2(x, -4.0 - (4.0 if x == 0.0 else 0.0)), p + Vector2(0, 9), white, 1.5, true)
			_map.draw_circle(p + Vector2(0, 10), 3.5, white, true, -1.0, true)
		Challenges.PARK:                                     # a star
			var star := PackedVector2Array()
			for i in 10:
				star.append(p + Vector2.UP.rotated(i * PI / 5.0) * (13.0 if i % 2 == 0 else 5.5))
			_map.draw_colored_polygon(star, white)


## A closed lift: a padlock, and how many stars it still takes.
func _padlock(p: Vector2, chosen: bool) -> void:
	var ink := Progress.SHUT.darkened(0.35)
	var tile := Rect2(p - Vector2(19, 19), Vector2(38, 38))
	_map.draw_style_box(UI.box(Challenges.GOLD if chosen else ink, 10), tile.grow(2.5))
	_map.draw_style_box(UI.box(Color.WHITE, 8), tile)
	_map.draw_arc(p + Vector2(0, -3), 6.5, -PI, 0.0, 12, ink, 3.5, true)
	_map.draw_style_box(UI.box(ink, 3), Rect2(p + Vector2(-10, -3), Vector2(20, 15)))


## Close up each badge has its name beside it, and each lift along its cable, clear of the badges and the other names.
func _place_names() -> void:
	const CELL := 14.0
	var cam := roam.game.cam
	var font := UI.font(800)
	var taken := {}
	_names.clear()
	if roam.map_zoom <= CLOSE:
		return
	for s: Array in _spots():
		var at := Vector2i((cam.unproject_position(s[1]) + _aside[s[2]][1]) / CELL)
		for x in range(-2, 3):
			for y in range(-2, 3):
				taken[at + Vector2i(x, y)] = 3.0
	for s: Array in _spots():
		if s[0] is Resort.Lift or s[0] is Huts.Hut and roam.map_zoom < 2.4:
			continue
		var small := 26 if s[0] is Challenges.One else 22
		var w := font.get_string_size(s[2], HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		var p: Vector2 = cam.unproject_position(s[1]) + _aside[s[2]][1]
		var least := 7.0
		var off := Vector2.INF
		for o: Vector2 in [Vector2(0, 42), Vector2(w * 0.5 + 34.0, 0), Vector2(-w * 0.5 - 34.0, 0), Vector2(0, -46)]:
			var bad := 0.0
			for i in 9:
				for h: float in [-0.35, 0.35]:
					bad += taken.get(Vector2i((p + o + Vector2(w * (i / 8.0 - 0.5), h * small)) / CELL), 0.0)
			if absf(p.x + o.x - _map.size.x * 0.5) > (_map.size.x - w) * 0.5 - 8.0:
				bad += 6.0
			if bad < least:
				least = bad
				off = o
		if off == Vector2.INF:
			continue
		for i in 13:
			for h: float in [-0.5, 0.0, 0.5]:
				taken[Vector2i((p + off + Vector2(w * (i / 12.0 - 0.5), h * small)) / CELL)] = 3.0
		_names.append([s[2], s[3].darkened(0.25), small, s[1], null, off + _aside[s[2]][1]])
	for l in roam.resort.lifts:
		var line := []
		for i in 41:
			var q: Vector3 = l.bottom.lerp(l.top, i / 40.0)
			line.append([q.x, q.z])
		var job := [l.name, UI.INK, 24, line]
		for i in 3:
			if _place_name(job, taken):
				break
			job[2] -= 2


## Writes one name beside its line, if there is a place for it.
func _place_name(job: Array, taken: Dictionary) -> bool:
	const CELL := 14.0
	var font := UI.font(800)
	var w := font.get_string_size(job[0], HORIZONTAL_ALIGNMENT_LEFT, -1, job[2]).x
	var pts := _on_map(job[3], 1)
	var best := INF
	var pick := []
	for t in range(1, 20):
		var mid := int(t / 20.0 * (pts.size() - 1))
		# the stretch of line as long as the name
		var a := mid
		var b := mid
		while pts[a].distance_to(pts[b]) < w and (a > 0 or b < pts.size() - 1):
			a = maxi(a - 1, 0)
			b = mini(b + 1, pts.size() - 1)
		if a == b:
			continue
		for side: float in [-1.0, 1.0, -1.7, 1.7, -2.6, 2.6]:
			var way := _upright(pts[b] - pts[a])
			var at: Vector2 = (pts[a] + pts[b]) * 0.5 + way.orthogonal() * side * (job[2] * 0.5 + 9.0)
			var bad := absf(side) + absf(t - 10) * 0.03 + absf(way.y) * 0.6
			for i in 9:
				for h: float in [-0.35, 0.35]:
					var q: Vector2 = at + way * w * (i / 8.0 - 0.5) + way.orthogonal() * h * job[2]
					bad += taken.get(Vector2i(q / CELL), 0.0)
					if q.x < 12.0 or q.x > _map.size.x - 12.0 or q.y < 190.0 or q.y > _map.size.y - 130.0:
						bad += 2.0
			if bad < best:
				best = bad
				pick = [a, b, side, at, way]
	if pick.is_empty() or best > 9.0:
		return false
	for i in 13:
		for h: float in [-0.5, 0.0, 0.5]:
			taken[Vector2i((pick[3] + pick[4] * w * (i / 12.0 - 0.5) + pick[4].orthogonal() * h * job[2]) / CELL)] = 3.0
	var from: Array = job[3][pick[0]]
	var to: Array = job[3][pick[1]]
	_names.append([job[0], job[1], job[2], roam.mountain.on(from[0], from[1]), roam.mountain.on(to[0], to[1]), pick[2]])
	return true


static func _upright(way: Vector2) -> Vector2:
	way = way.normalized()
	return -way if way.x < 0.0 else way


func _name(n: Array) -> void:
	var cam := roam.game.cam
	var font := UI.font(800)
	var size: int = n[2]
	var w := font.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := cam.unproject_position(n[3])
	var way := Vector2.RIGHT
	if n[4] == null:
		at += n[5]
	else:
		var b := cam.unproject_position(n[4])
		way = _upright(b - at)
		at = (at + b) * 0.5 + way.orthogonal() * n[5] * (size * 0.5 + 9.0)
	_map.draw_set_transform(at, way.angle())
	var from := Vector2(-w * 0.5, size * 0.36)
	_map.draw_string_outline(font, from, n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 9, Color.WHITE)
	_map.draw_string(font, from, n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, n[1])
	_map.draw_set_transform(Vector2.ZERO)


## A restaurant: a steaming cup.
func _cup(p: Vector2, chosen: bool, been: bool) -> void:
	_map.draw_circle(p, 20.0, UI.ACCENT if chosen else Color.WHITE, true, -1.0, true)
	_map.draw_circle(p, 16.5, HUT if been else HUT.darkened(0.25), true, -1.0, true)
	_map.draw_rect(Rect2(p + Vector2(-8, -2), Vector2(12, 9)), Color.WHITE)
	_map.draw_arc(p + Vector2(5, 2), 3.5, -PI * 0.5, PI * 0.5, 8, Color.WHITE, 2.0, true)
	for x: float in [-5.0, -1.0]:
		_map.draw_line(p + Vector2(x, -10), p + Vector2(x + 1.5, -5), Color.WHITE, 2.0, true)


## One finger drags the map, two zoom it, a tap picks what is there, and two taps on nothing come closer.
func _touch_map(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			roam.zoom_map(1.15, e.position, _map.size)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			roam.zoom_map(1.0 / 1.15, e.position, _map.size)
	elif e is InputEventScreenTouch:
		if e.pressed:
			_fingers[e.index] = e.position
			_tap = e.position if _fingers.size() == 1 else Vector2.INF
		else:
			_fingers.erase(e.index)
			if _tap != Vector2.INF:
				_tap_map(_tap)
			_tap = Vector2.INF
	elif e is InputEventScreenDrag and _fingers.has(e.index):
		if _tap != Vector2.INF:
			if e.position.distance_to(_tap) < 14.0:
				return
			_tap = Vector2.INF
		var was: Vector2 = _fingers[e.index]
		_fingers[e.index] = e.position
		if _fingers.size() == 1:
			roam.slide_map(e.position - was, _map.size)
		elif _fingers.size() == 2:
			var other: Vector2
			for i: int in _fingers:
				if i != e.index:
					other = _fingers[i]
			roam.slide_map((e.position - was) * 0.5, _map.size)
			roam.zoom_map(maxf(e.position.distance_to(other), 20.0) / maxf(was.distance_to(other), 20.0), (e.position + other) * 0.5, _map.size)


## A tap puts the marker there: on what is under the finger, or on the bare mountain. Nobody is carried to it: it is
## for the player to find the way, run by run and lift by lift.
func _tap_map(at: Vector2) -> void:
	var cam := roam.game.cam
	var best := 40.0 * _icon_size()
	var got = null
	var there := Vector3.INF
	for s in _spots():
		var d: float = _badge(s).distance_to(at)
		if d < best:
			best = d
			got = s
			there = roam.resort.foot(s[0]) if s[0] is Resort.Lift else (s[0].terrace if s[0] is Huts.Hut else s[1])
	if got == null:
		if Time.get_ticks_msec() - _tapped < 350:
			roam.zoom_map(1.9, at, _map.size)
			_tapped = -1000
			return
		_tapped = Time.get_ticks_msec()
		there = _under_finger(at)
	_chosen = got[0] if got else null
	_pick.visible = there != Vector3.INF
	if there == Vector3.INF:
		return
	roam.mark(there, got[2] if got else "Marker")
	_pick_name.text = roam.marker_name if got else "Off the runs"
	if got == null:
		_pick_note.text = "%d m up" % roundi(there.y - roam.mountain.on(-60, -1760).y)
	elif got[0] is Huts.Hut:
		_pick_note.text = "Mountain restaurant" + (".  You have been here" if got[0].been else "")
	elif got[0] is Resort.Lift:
		_pick_note.text = "Lift, %d m up" % roundi(got[0].top.y - got[0].bottom.y)
		if got[0].shut:
			var n := roam.progress.missing(got[0])
			_pick_note.text += ".  Closed: %d more %s" % [n, "star" if n == 1 else "stars"]
	else:
		var c: Challenges.One = got[0]
		var long := ""
		if c.line.size() > 1:
			long = _long(Array(c.line).map(func(q: Vector2) -> Array: return [q.x, q.y])) + "\n"
		var what := c.what
		for p: Dictionary in roam.mountain.info.pistes:
			if p.name == c.name:
				what = ABOUT[p.kind]
		_pick_note.text = long + what + (".  Best " + worth(got[0], got[0].best) if got[0].best > 0.0 else "")
		if not roam.progress.is_open(c.name):
			_pick_note.text += "\nOpens with " + roam.progress.lift(Progress.step_of(c.name)).title()


## The place on the mountain under a point of the map, INF for none.
func _under_finger(at: Vector2) -> Vector3:
	var cam := roam.game.cam
	var from := cam.project_ray_origin(at)
	var way := cam.project_ray_normal(at)
	var t := 2500.0
	while t < 9000.0:
		var p := from + way * t
		if roam.mountain.inside(p.x, p.z, Roam.SAFE + 20.0) and p.y < roam.mountain.height(p.x, p.z):
			var a := t - 12.0
			var b := t
			for i in 6:
				var m := (a + b) * 0.5
				var q := from + way * m
				if q.y < roam.mountain.height(q.x, q.z):
					b = m
				else:
					a = m
			p = from + way * b
			return roam.mountain.on(p.x, p.z)
		t += 12.0
	return Vector3.INF


## "1.4 km, 510 m down"
func _long(line: Array) -> String:
	var far := 0.0
	for i in line.size() - 1:
		far += Vector2(line[i][0], line[i][1]).distance_to(Vector2(line[i + 1][0], line[i + 1][1]))
	var drop := roam.mountain.on(line[0][0], line[0][1]).y - roam.mountain.on(line[-1][0], line[-1][1]).y
	return "%.1f km, %d m down" % [far / 1000.0, roundi(drop / 10.0) * 10]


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
