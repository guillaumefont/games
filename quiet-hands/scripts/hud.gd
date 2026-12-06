class_name Hud
extends Control
## Touch controls and the screen overlay. Every control is drawn on screen, labelled with what it
## does for the character you drive now, so nothing has to be guessed:
##
## - MOVE (bottom left): slide your left thumb anywhere on the left half; the stick follows it.
##   Inside the inner ring you sneak (silent), past it you run (loud).
## - The big action button (bottom right), one tap, nothing to hold (Guillaume, 2026-12-06): KNIFE
##   takes down the guard in reach (or lunges ahead), FIRE locks on the guard Keeper faces and
##   fires once steady (tap again: the next guard), THROW throws a firecracker ahead. Sliding from
##   the button, or anywhere on the right half, aims by hand instead (let go to act).
## - The small button: WHISTLE / MARK / LIE FLAT (a tap).
## - The yellow button: whatever is in reach here (Vault, Pick up body, Climb up, Cut fence,
##   Plant charge...): one tap starts it, it finishes by itself; moving cancels. Grey when there
##   is nothing.
## - Portraits on the right, with name and role: tap to switch at once.
## Nothing is ever done by tapping a spot on the map. A coach line at the top says what to do
## next and points at the control or the place to use.
##
## Keyboard and mouse for computers: WASD/arrows move (Shift runs), mouse drag on the right half
## aims, Space = second action, E (hold) = use, 1/2/3 or Tab switch, R restarts.

signal restart_pressed
signal update_pressed
signal next_pressed
signal menu_pressed
signal mission_chosen(id: String)

const STICK_R := 110.0
const AIM_DEAD := 30.0
const AIM_FULL := 240.0
const TAP_TIME := 0.28
const PORTRAIT_R := 40.0
const ACTION_R := 78.0
const SECOND_R := 50.0
const PRONE_R := 42.0
const TOUCH_R := 58.0          # how near a finger must land to a thing in the world
const USE_R := 58.0

const USE_COLOR := Color(1.0, 0.82, 0.3)

var game: Node   # Game
var sim: Sim
var font: Font
var t := 0.0

var touches := {}          # index -> {kind, start, pos, t0, moved, cancel}
var stick := Vector2.ZERO  # -1..1 from the left thumb
var aim_vec := Vector2.ZERO
var aiming := false
var ctx_held := false
var keys_ctx := false
var new_build := 0
var version_text := ""
var end_info := {}
var best := 0.0
var menu := false          # the mission list is open
var done_missions := []    # ids
var bests := {}            # id -> seconds
var seen := {}             # what has happened this run, for the coach (Missions.note)
var _step := -1            # the coach step shown
var _step_t := 0.0         # when it changed (for the tick flash)
var faces: Faces
var _hint := ""            # a one-off hint (e.g. Keeper's tap) and until when
var _hint_until := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	faces = Faces.new()
	add_child(faces)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func reset_run() -> void:
	seen = {}
	_step = -1
	end_info = {}
	drop_aim()
	stick = Vector2.ZERO
	ctx_held = false
	touches.clear()


# ======================================================================= layout

func sz() -> Vector2:
	return get_viewport_rect().size


func stick_home() -> Vector2:
	return Vector2(170, sz().y - 170)


func action_pos() -> Vector2:
	var s := sz()
	return Vector2(s.x - 140, s.y - 140)


func second_pos() -> Vector2:
	var s := sz()
	return Vector2(s.x - 300, s.y - 78)


## Lie down / get up, the same place for everyone.
func prone_pos() -> Vector2:
	var s := sz()
	return Vector2(s.x - 440, s.y - 66)


func use_pos() -> Vector2:
	var s := sz()
	return Vector2(s.x - 290, s.y - 232)


## The squad of this mission, in portrait order.
func squad() -> Array:
	return sim.mission.squad


func portrait_pos(i: int) -> Vector2:
	var k := squad().find(i)
	return Vector2(sz().x - 58, 118 + maxi(k, 0) * 104)


func restart_rect() -> Rect2:
	return Rect2(16, 14, 130, 54)


func menu_rect() -> Rect2:
	return Rect2(156, 14, 130, 54)


func update_rect() -> Rect2:
	return Rect2(sz().x - 400, 14, 250, 54)


## End screen buttons: [retry, next, missions]
func end_rects() -> Array:
	var s := sz()
	var y := s.y / 2 + 150
	return [Rect2(s.x / 2 - 330, y, 200, 70), Rect2(s.x / 2 - 110, y, 220, 70), Rect2(s.x / 2 + 130, y, 200, 70)]


func card_rect(k: int) -> Rect2:
	var s := sz()
	var w := 270.0
	var gap := 22.0
	var x0 := s.x / 2 - (w * 4 + gap * 3) / 2
	return Rect2(x0 + k * (w + gap), s.y / 2 - 150, w, 330)


# ======================================================================= input

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			touches[event.index].pos = event.position
			_drag(touches[event.index])
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and not event.echo:
		_key(event)


func _touch(i: int, p: Vector2, pressed: bool) -> void:
	if pressed:
		if menu:
			for k in Missions.ORDER.size():
				if card_rect(k).has_point(p):
					mission_chosen.emit(Missions.ORDER[k])
			return
		if sim.result != "":
			if end_info.get("shown_t", t) + 0.5 > t:
				return
			var r := end_rects()
			if r[0].has_point(p):
				restart_pressed.emit()
			elif r[1].has_point(p) and _next_id() != "":
				next_pressed.emit()
			elif r[2].has_point(p):
				menu_pressed.emit()
			return
		if restart_rect().grow(8).has_point(p):
			restart_pressed.emit()
			return
		if menu_rect().grow(8).has_point(p):
			menu_pressed.emit()
			return
		if new_build > 0 and update_rect().has_point(p):
			update_pressed.emit()
			return
		for k in squad():
			if p.distance_to(portrait_pos(k)) < PORTRAIT_R + 14:
				game.switch_to(k)
				return
		if p.x < sz().x * 0.5:
			touches[i] = {"kind": "stick", "start": p, "pos": p, "t0": t}
			return
		if p.distance_to(prone_pos()) < PRONE_R + 10:
			game.act("prone")
			return
		if p.distance_to(use_pos()) < USE_R + 12:
			game.act("use")
			return
		if p.distance_to(second_pos()) < SECOND_R + 12 and sim.agents[sim.active].idx != Sim.FUSE:
			game.tap()
			return
		if p.distance_to(action_pos()) < ACTION_R + 14:
			touches[i] = {"kind": "aim", "start": action_pos(), "pos": p, "t0": t, "moved": false, "cancel": false, "button": true}
			_drag(touches[i])
			return
		touches[i] = {"kind": "aim", "start": p, "pos": p, "t0": t, "moved": false, "cancel": false, "button": false}
		return
	if not touches.has(i):
		return
	var tc: Dictionary = touches[i]
	touches.erase(i)
	match tc.kind:
		"stick":
			stick = Vector2.ZERO
			if t - tc.t0 < 0.35 and tc.pos.distance_to(tc.start) < 16:
				touch_world(tc.start)
		"aim":
			if tc.moved and not tc.cancel:
				game.release_aim(aim_input())
			elif tc.moved:
				game.cancel_aim()
			elif tc.button:
				_quick_action()
			else:
				touch_world(tc.start)
			aiming = false


## The touchable thing nearest a finger at `p` (screen), or {}. Everything the character can be
## sent to: a guard to stab or shoot, a body, a bush, a wall, the lighthouse, the fence, the mast.
func thing_at(p: Vector2) -> Dictionary:
	var a := sim.agents[sim.active]
	var best := {}
	var bd := 1e9
	for th in sim.touch_targets(a):
		var sp = game.screen_pos(th.pos, th.h)
		if sp == null:
			continue
		var r := TOUCH_R * (1.8 if th.kind in ["climb", "plant"] else 1.0)
		var d: float = p.distance_to(sp) / r
		if d < 1.0 and d < bd:
			bd = d
			best = th
	return best


## A short tap in the world: send the character to the thing under the finger.
func touch_world(p: Vector2) -> void:
	var th := thing_at(p)
	if th.is_empty():
		return
	if th.kind == "fire" and sim.agents[sim.active].ammo <= 0:
		return
	game.act("touch", th.kind, th.id)


## A tap on the action button: KNIFE goes for the guard in reach, FIRE locks on and fires once
## steady, THROW throws a firecracker ahead.
func _quick_action() -> void:
	var a := sim.agents[sim.active]
	match a.idx:
		Sim.KEEPER:
			if sim.fire_targets(a).is_empty():
				_hint = "No guard in sight"
				_hint_until = t + 1.5
			game.act("fire")
		Sim.FUSE:
			game.release_aim([a.facing, 0.55])
		_:
			game.act("knife")


func _drag(tc: Dictionary) -> void:
	var d: Vector2 = tc.pos - tc.start
	match tc.kind:
		"stick":
			stick = d / STICK_R
			if stick.length() > 1.0:
				stick = stick.normalized()
		"aim":
			var dead := ACTION_R * 0.55 if tc.button else AIM_DEAD
			if d.length() > dead:
				tc.moved = true
				tc.cancel = false
				aiming = true
				aim_vec = d
				tc.dead = dead
			elif tc.moved:
				tc.cancel = true   # slid back to the start: release cancels
				aiming = false


## Aiming state for the game to feed the sim every tick: [dir (world), length 0..1] or [].
func aim_input() -> Array:
	if not aiming:
		return []
	var dead := AIM_DEAD
	for tc in touches.values():
		if tc.kind == "aim":
			dead = tc.get("dead", AIM_DEAD)
	return [aim_vec.normalized(), clampf((aim_vec.length() - dead) / (AIM_FULL - AIM_DEAD), 0.0, 1.0)]


## When the active character changes the right thumb's aim is handed over (Keeper keeps it as
## overwatch) and the gesture ends.
func drop_aim() -> void:
	for i in touches.keys():
		if touches[i].kind == "aim":
			touches.erase(i)
	aiming = false


func _key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_1, KEY_2, KEY_3:
			if e.pressed:
				game.switch_to(e.keycode - KEY_1)
		KEY_TAB:
			if e.pressed:
				game.switch_to(sim.next_in_play(sim.active))
		KEY_SPACE:
			if e.pressed:
				if sim.result != "":
					restart_pressed.emit()
				else:
					game.tap()
		KEY_E:
			if e.pressed:
				game.act("use")
		KEY_C:
			if e.pressed:
				game.act("prone")
		KEY_F:
			if e.pressed:
				_quick_action()
		KEY_R:
			if e.pressed:
				restart_pressed.emit()


func move_input() -> Vector2:
	var k := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	if k != Vector2.ZERO:
		return k.normalized() * (1.0 if Input.is_key_pressed(KEY_SHIFT) else Sim.SNEAK_RING * 0.95)
	return stick


func context_held() -> bool:
	return ctx_held or keys_ctx


func _next_id() -> String:
	return Missions.next_of(sim.mission.id)


# ======================================================================= coach

## The first coach step not done yet, or -1 when all are.
func coach_step() -> int:
	var steps: Array = sim.mission.get("coach", [])
	for k in steps.size():
		if not Missions.done(steps[k].done, sim, seen):
			return k
	return -1


# ======================================================================= drawing

func _draw() -> void:
	if sim == null:
		return
	if menu:
		_draw_menu()
		return
	var s := sz()
	_draw_world_tags()
	_draw_touchables()
	_draw_markers()
	_draw_offscreen()
	# timer and objective
	var clock := sim.clock
	_text(Vector2(s.x / 2, 44), "%d:%05.2f" % [int(clock / 60.0), fmod(clock, 60.0)], 36, Color(1, 1, 1, 0.95))
	_text(Vector2(s.x / 2, 72), _objective(), 18, Color(0.8, 0.85, 0.9, 0.85))
	if sim.alarm and not sim.mission.alarm_fails:
		var a := 0.6 + 0.4 * sin(t * 8.0)
		_text(Vector2(s.x / 2, 98), "SIREN" + ("  truck in %d s" % ceili(sim.truck_t) if sim.truck_t > 0 else ""), 20, Color(1, 0.3, 0.2, a))
	_button(restart_rect(), "Restart", Color(1, 1, 1, 0.12))
	_button(menu_rect(), "Missions", Color(1, 1, 1, 0.12))
	if new_build > 0:
		_button(update_rect(), "Update to build %d" % new_build, Color(0.3, 0.9, 0.6, 0.25))
	_text(Vector2(70, s.y - 10), version_text, 13, Color(1, 1, 1, 0.35))
	_draw_portraits()
	_draw_stick()
	_draw_buttons()
	_draw_aim()
	if sim.result == "":
		_draw_coach()
		if not sim.started:
			_draw_intro()
	else:
		_draw_end()


func _objective() -> String:
	var m := sim.mission
	match m.goal:
		"boat":
			if sim.mast_down:
				return "Everyone to the boat at the jetty"
			if sim.charge_planted:
				return "Charge set: get clear of the mast (%d s)" % ceili(sim.charge_t)
			return "Blow up the radio mast, then reach the boat"
		"mast":
			if sim.charge_planted:
				return "Get clear of the mast! (%d s)" % ceili(sim.charge_t)
			return "Plant the charge on the radio mast"
	var left := 0
	for g in sim.guards:
		if g.state != Sim.DEAD:
			left += 1
	if left > 0:
		return "%s  ·  guards left: %d" % [m.title, left]
	return "Reach the flag" if m.goal == "reach" else m.title


func _text(p: Vector2, s: String, size: int, c: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := 800.0) -> void:
	var x := p.x - width / 2 if align == HORIZONTAL_ALIGNMENT_CENTER else p.x
	draw_string(font, Vector2(x + 1, p.y + 2), s, align, width, size, Color(0, 0, 0, c.a * 0.6))
	draw_string(font, Vector2(x, p.y), s, align, width, size, c)


func _button(r: Rect2, s: String, c: Color) -> void:
	draw_rect(r, c)
	draw_rect(r, Color(1, 1, 1, 0.3), false, 2.0)
	_text(Vector2(r.get_center().x, r.get_center().y + 7), s, 20, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## A pulsing ring that says "this one".
func _pulse(p: Vector2, r: float, c := Color(1, 1, 1)) -> void:
	var k := fmod(t * 1.4, 1.0)
	draw_arc(p, r + 6 + k * 26, 0, TAU, 48, Color(c, 0.9 * (1.0 - k)), 4.0)
	draw_arc(p, r + 4, 0, TAU, 48, Color(c, 0.6 + 0.4 * sin(t * 6.0)), 3.0)


func _draw_portraits() -> void:
	var show_all := squad().size() > 1
	for i in squad():
		var a := sim.agents[i]
		var p := portrait_pos(i)
		var c: Color = Stage.SQUAD_COLORS[i]
		var dg := sim.danger(i)
		draw_circle(p, PORTRAIT_R + 5, Color(0.08, 0.09, 0.12, 0.85))
		if not a.alive:
			c = Color(0.3, 0.3, 0.3)
		elif a.aboard:
			c = c.darkened(0.6)
		draw_circle(p, PORTRAIT_R, c.darkened(0.15) if i != sim.active else c)
		_face(i, p, PORTRAIT_R - 3, 1.0 if a.alive else 0.35)
		# name and role to the left of the portrait
		var tc := Color(1, 1, 1, 0.95 if i == sim.active else 0.7)
		_text(p + Vector2(-PORTRAIT_R - 116, -2), Sim.NAMES[i], 19, tc, HORIZONTAL_ALIGNMENT_RIGHT, 108)
		var sub: String = Sim.ROLES[i]
		if i == Sim.KEEPER:
			sub += "  ·  %d shots" % a.ammo + ("  ·  watching" if a.overwatch else "")
		elif i == Sim.FUSE:
			sub += "  ·  %d bangs" % a.ammo
		if a.aboard:
			sub = "aboard"
		elif i != sim.active and show_all:
			sub = "tap to switch" if a.in_play() else sub
		_text(p + Vector2(-PORTRAIT_R - 236, 18), sub, 14, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_RIGHT, 228)
		if i == sim.active:
			draw_arc(p, PORTRAIT_R + 5, 0, TAU, 40, Color.WHITE, 4.0)
		if dg[0] == 1:
			var pulse := 0.5 + 0.5 * sin(t * 9.0)
			draw_arc(p, PORTRAIT_R + 9, 0, TAU, 40, Color(1, 0.7, 0.2, 0.4 + 0.6 * pulse), 5.0)
		elif dg[0] == 2:
			draw_arc(p, PORTRAIT_R + 9, 0, TAU, 40, Color(1, 0.2, 0.15, 0.35), 6.0)
			draw_arc(p, PORTRAIT_R + 9, -PI / 2, -PI / 2 + TAU * float(dg[1]), 40, Color(1, 0.2, 0.15), 6.0)
		if a.wounded() and a.alive:
			draw_circle(p + Vector2(PORTRAIT_R * 0.7, -PORTRAIT_R * 0.7), 8, Color(1, 0.2, 0.2))


## The move stick: always on screen at rest (bottom left), and under the thumb while moving.
func _draw_stick() -> void:
	var st := stick_home()
	var live := false
	for tc in touches.values():
		if tc.kind == "stick":
			st = tc.start
			live = true
	var keys := move_input() != stick
	var v := move_input() if keys else stick
	var run := v.length() > Sim.SNEAK_RING
	var al := 1.0 if live or keys else 0.6
	draw_circle(st, STICK_R, Color(0, 0, 0, 0.22 * al))
	draw_arc(st, STICK_R, 0, TAU, 56, Color(1, 0.65, 0.35, 0.5 * al), 3.0)
	draw_arc(st, STICK_R * Sim.SNEAK_RING, 0, TAU, 48, Color(0.5, 0.9, 1.0, 0.55 * al), 2.5)
	for k in 4:   # arrow ticks
		var d := Vector2.RIGHT.rotated(k * PI / 2)
		var tip := st + d * (STICK_R - 10)
		draw_colored_polygon(PackedVector2Array([tip, tip - d * 14 + d.orthogonal() * 9, tip - d * 14 - d.orthogonal() * 9]), Color(1, 1, 1, 0.35 * al))
	var knob := st + v * STICK_R
	draw_circle(knob, 32, Color(1, 0.6, 0.3, 0.75) if run else Color(0.5, 0.9, 1.0, 0.6 if live or keys else 0.35))
	if live or keys:
		_text(st + Vector2(0, -STICK_R - 12), "RUN (loud)" if run else "sneak (quiet)", 17, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 200)
	else:
		_text(st + Vector2(0, 7), "MOVE", 20, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 120)
		_text(st + Vector2(0, -STICK_R - 12), "slide your left thumb", 15, Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 240)



func _action_ready(a: Sim.Agent) -> bool:
	match a.idx:
		Sim.KEEPER: return a.ammo > 0
		Sim.FUSE: return a.ammo > 0 and not a.flat
	return a.cooldown <= 0.0 and a.carrying < 0


func _draw_buttons() -> void:
	var a := sim.agents[sim.active]
	if not a.in_play():
		return
	var col: Color = Stage.SQUAD_COLORS[a.idx]
	# action
	var p := action_pos()
	var ready := _action_ready(a)
	var held := false
	for tc in touches.values():
		if tc.kind == "aim":
			held = true
	draw_circle(p, ACTION_R, Color(0.06, 0.07, 0.1, 0.8))
	draw_circle(p, ACTION_R - 6, Color(col, 0.55 if ready else 0.15))
	draw_arc(p, ACTION_R, 0, TAU, 56, Color(1, 1, 1, 0.9 if held else 0.5), 3.0)
	if a.idx == Sim.WREN and a.cooldown > 0.0:
		draw_arc(p, ACTION_R - 3, -PI / 2, -PI / 2 + TAU * (1.0 - a.cooldown / Sim.LUNGE_COOLDOWN), 48, Color.WHITE, 5.0)
	var icon_col := Color(1, 1, 1, 0.95 if ready else 0.4)
	Icons.draw(self, ["knife", "fire", "throw"][a.idx], p, ACTION_R * 0.52, icon_col)
	if a.idx != Sim.WREN:
		_badge(p + Vector2(ACTION_R * 0.66, -ACTION_R * 0.66), str(a.ammo), col)
	if a.idx == Sim.KEEPER and a.auto_target >= 0:
		var k := clampf(a.aim_settle / Sim.AIM_SETTLE, 0.0, 1.0)
		draw_arc(p, ACTION_R - 4, -PI / 2, -PI / 2 + TAU * k, 48, Color.WHITE, 6.0)
	# lie down / get up
	var pp := prone_pos()
	draw_circle(pp, PRONE_R, Color(0.06, 0.07, 0.1, 0.8 if not a.flat else 0.95))
	draw_arc(pp, PRONE_R, 0, TAU, 40, Color(col, 0.8) if not a.flat else Color.WHITE, 3.0)
	Icons.draw(self, "stand" if a.flat else "flat", pp, PRONE_R * 0.55, Color(1, 1, 1, 0.92))
	if a.idx == Sim.FUSE:
		_draw_use(a)
		return
	# second
	var q := second_pos()
	draw_circle(q, SECOND_R, Color(0.06, 0.07, 0.1, 0.8))
	draw_arc(q, SECOND_R, 0, TAU, 40, Color(col, 0.8), 3.0)
	Icons.draw(self, "mark" if a.idx == Sim.KEEPER else "whistle", q, SECOND_R * 0.55, Color(1, 1, 1, 0.92))
	_draw_use(a)


## The yellow button: the picture of what's in reach.
func _draw_use(a: Sim.Agent) -> void:
	var p := action_pos()
	var u := use_pos()
	var c := sim.context(a)
	if c.is_empty():
		draw_circle(u, USE_R, Color(0.06, 0.07, 0.1, 0.5))
		draw_arc(u, USE_R, 0, TAU, 40, Color(1, 1, 1, 0.2), 2.0)
		Icons.draw(self, "use", u, USE_R * 0.5, Color(1, 1, 1, 0.22))
	else:
		draw_circle(u, USE_R, Color(USE_COLOR, 0.92))
		draw_arc(u, USE_R, 0, TAU, 40, Color(1, 1, 1, 0.6), 3.0)
		var kind := str(c.kind)
		if kind == "drop" and str(c.label).begins_with("Hide"):
			kind = "hide"
		Icons.draw(self, kind, u, USE_R * 0.55, Color(0.08, 0.07, 0.04))
		if a.hold_kind != "":
			draw_arc(u, USE_R - 6, -PI / 2, -PI / 2 + TAU * a.hold_t / a.hold_need, 40, Color(0.1, 0.1, 0.1), 8.0)
		else:
			draw_arc(u, USE_R + 5 + 4 * sin(t * 6.0), 0, TAU, 40, Color(USE_COLOR, 0.6), 3.0)
	if _hint != "" and t < _hint_until:
		_text(p + Vector2(-60, -ACTION_R - 20), _hint, 18, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 420)


## A character's face (rendered from the 3D figure, see Faces) in a circle.
func _face(i: int, p: Vector2, r: float, bright: float) -> void:
	var tex: Texture2D = faces.texture(i) if faces != null else null
	if tex == null:
		_text(p + Vector2(0, r * 0.25), Sim.NAMES[i].left(1), int(r * 0.7), Color(0.05, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER, r * 2)
		return
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 32:
		var d := Vector2.RIGHT.rotated(k * TAU / 32)
		pts.append(p + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	draw_colored_polygon(pts, Color(bright, bright, bright), uvs, tex)


func _badge(p: Vector2, s: String, col: Color) -> void:
	draw_circle(p, 15, Color(0.06, 0.07, 0.1, 0.95))
	draw_arc(p, 15, 0, TAU, 24, col, 2.0)
	_text(p + Vector2(0, 6), s, 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 40)


func _draw_aim() -> void:
	for tc in touches.values():
		if tc.kind != "aim":
			continue
		var st: Vector2 = tc.start
		var pos: Vector2 = tc.pos
		if not tc.button:
			draw_arc(st, AIM_DEAD, 0, TAU, 24, Color(1, 1, 1, 0.4), 2.0)
		if tc.moved:
			var c: Color = Stage.SQUAD_COLORS[sim.active]
			if tc.cancel:
				c = Color(1, 1, 1, 0.4)
			draw_line(st, pos, Color(c, 0.7), 4.0)
			draw_circle(pos, 16, Color(c, 0.7))
			_text(pos + Vector2(0, -26), "let go to " + _verb(), 16, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 220)
		if tc.cancel:
			_text(st + Vector2(0, -ACTION_R - 14 if tc.button else -36), "let go to cancel", 16, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 200)


func _verb() -> String:
	var a := sim.agents[sim.active]
	match a.idx:
		Sim.KEEPER:
			if a.aim_blocked:
				return "fire (too close!)"
			return "fire" if a.aim_settle >= Sim.AIM_SETTLE else "fire (steady...)"
		Sim.FUSE:
			return "throw"
	var lt := sim.lunge_target(a, a.aim_dir)
	if lt[1] == "takedown":
		return "take him down"
	if lt[1] == "fumble":
		return "lunge (he sees you!)"
	return "lunge"


## Labels in the world for the character you drive: what the yellow button would do here, which
## guards your knife can take, Keeper's steady ring.
func _draw_world_tags() -> void:
	var a := sim.agents[sim.active]
	if not a.in_play():
		return
	var ap = game.screen_pos(a.pos, Stage.PERCH_H + 2.2 if a.perch else 2.2)
	var c := sim.context(a)
	if not c.is_empty() and ap != null and not a.aiming:
		_tag(ap + Vector2(0, -16), str(c.label), USE_COLOR)
	if a.idx == Sim.WREN and a.carrying < 0:
		for g in sim.guards:
			if g.state == Sim.DEAD or g.pos.distance_to(a.pos) > 5.0:
				continue
			var gp = game.screen_pos(g.pos, 2.9)
			if gp == null:
				continue
			var lt := sim.lunge_target(a, (g.pos - a.pos).normalized())
			if lt[0] != g.idx:
				continue
			if lt[1] == "takedown":
				var in_reach := g.pos.distance_to(a.pos) < Sim.LUNGE_REACH
				_tag(gp, "takedown" if in_reach else "get closer", Color(0.5, 1.0, 0.6))
			else:
				_tag(gp, "he'd see you: go behind", Color(1, 0.55, 0.35))
	if a.idx == Sim.KEEPER and a.aiming and a.aim_snap >= 0:
		var gp = game.screen_pos(sim.guards[a.aim_snap].pos, 1.2)
		if gp != null:
			var k := clampf(a.aim_settle / Sim.AIM_SETTLE, 0.0, 1.0)
			draw_arc(gp, 40 - 22 * k, 0, TAU, 32, Color(1, 0.3, 0.25) if k >= 1.0 else Color(1, 1, 1, 0.8), 3.0)


func _tag(p: Vector2, s: String, c: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 18
	var r := Rect2(p.x - w / 2, p.y - 26, w, 28)
	draw_rect(r, Color(0, 0, 0, 0.65))
	draw_rect(r, Color(c, 0.8), false, 2.0)
	_text(Vector2(p.x, p.y - 7), s, 16, c, HORIZONTAL_ALIGNMENT_CENTER, w + 20)


## The coach: one instruction at a time at the top, pointing at the control or the place.
func _draw_coach() -> void:
	var k := coach_step()
	if k != _step:
		_step = k
		_step_t = t
	if k < 0:
		return
	var s := sz()
	var st: Dictionary = sim.mission.coach[k]
	var steps: int = sim.mission.coach.size()
	var r := Rect2(s.x / 2 - 360, 104, 720, 74)
	var fresh := clampf((t - _step_t) / 0.3, 0.0, 1.0)
	draw_rect(r, Color(0.05, 0.06, 0.09, 0.78 * fresh))
	draw_rect(r, Color(USE_COLOR, 0.8 * fresh), false, 2.0)
	_text(Vector2(r.position.x + (84 if st.has("icon") else 14), r.position.y + 22), "STEP %d / %d" % [k + 1, steps], 14, Color(USE_COLOR, fresh), HORIZONTAL_ALIGNMENT_LEFT, 200)
	var tx := 14.0
	if st.has("icon"):
		var ic := r.position + Vector2(44, 40)
		draw_circle(ic, 28, Color(0.15, 0.17, 0.22, fresh))
		Icons.draw(self, str(st.icon), ic, 17, Color(1, 1, 1, fresh))
		tx = 84.0
	draw_multiline_string(font, r.position + Vector2(tx, 46), st.text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 14, 19, 2, Color(1, 1, 1, fresh))
	if k > 0 and t - _step_t < 1.2:
		_text(Vector2(r.end.x - 40, r.position.y + 24), "✓", 26, Color(0.5, 1, 0.6, 1.0 - (t - _step_t) / 1.2), HORIZONTAL_ALIGNMENT_CENTER, 40)
	_point_at(str(st.get("show", "")))


func _point_at(what: String) -> void:
	var a := sim.agents[sim.active]
	match what:
		"stick": _pulse(stick_home(), STICK_R)
		"action": _pulse(action_pos(), ACTION_R)
		"second": _pulse(second_pos(), SECOND_R)
		"use": _pulse(use_pos(), USE_R, USE_COLOR)
		"prone": _pulse(prone_pos(), PRONE_R)
		"portraits":
			for i in squad():
				if i != sim.active:
					_pulse(portrait_pos(i), PORTRAIT_R)
		"":
			pass
		_:
			var w = _place(what)
			if w != null and (what == "flag" or a.pos.distance_to(w) > 2.0):
				_world_pointer(w, "here" if what != "flag" else "flag")


## A place of the level a coach step points at (sim metres), or null.
func _place(what: String) -> Variant:
	var a := sim.agents[sim.active]
	if what.begins_with("guard:"):
		for g in sim.guards:
			if g.id == what.substr(6) and g.state != Sim.DEAD:
				return g.pos
		return null
	match what:
		"flag":
			return sim.mission.get("flag", Level.BOARD_POINT)
		"stair": return Level.LIGHTHOUSE_STAIR
		"mast": return Level.MAST
		"fence":
			var best = null
			if sim.mission.has("cut_at"):
				for f in sim.fences:
					if f[2]:
						return null
				return sim.mission.cut_at
			for f in sim.fences:
				if not f[2] and (best == null or a.pos.distance_to(f[1]) < a.pos.distance_to(best)):
					best = f[1]
			return best
		"bush":
			var best: Vector2 = Level.BUSHES[0]
			for b in Level.BUSHES:
				if a.pos.distance_to(b) < a.pos.distance_to(best):
					best = b
			return best
	return null


func _world_pointer(w: Vector2, label: String) -> void:
	var s := sz()
	var sp = game.screen_pos(w, 0.3)
	var inside: bool = sp != null and Rect2(Vector2.ZERO, s).grow(-50).has_point(sp)
	if inside:
		var bob := 6.0 * sin(t * 5.0)
		var tip: Vector2 = sp + Vector2(0, -40 + bob)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-14, -24), tip + Vector2(14, -24)]), USE_COLOR)
		_text(tip + Vector2(0, -32), label, 18, USE_COLOR, HORIZONTAL_ALIGNMENT_CENTER, 200)
		var k := fmod(t * 1.2, 1.0)
		draw_arc(sp, 14 + k * 30, 0, TAU, 32, Color(USE_COLOR, 1.0 - k), 3.0)
		return
	var c := s / 2
	var d: Vector2 = (sp - c) if sp != null else Vector2(0, 1)
	var m := minf((s.x / 2 - 70) / maxf(absf(d.x), 0.01), (s.y / 2 - 70) / maxf(absf(d.y), 0.01))
	var p := c + d * m
	var dir := d.normalized()
	draw_colored_polygon(PackedVector2Array([p + dir * 26, p + dir.rotated(2.4) * 20, p + dir.rotated(-2.4) * 20]), USE_COLOR)
	var dist := sim.agents[sim.active].pos.distance_to(w)
	_text(p - dir * 34 + Vector2(0, 6), "%s %d m" % [label, roundi(dist)], 16, USE_COLOR, HORIZONTAL_ALIGNMENT_CENTER, 160)


## Before the first move: the mission's title and goal. The world waits for you.
func _draw_intro() -> void:
	var s := sz()
	var m := sim.mission
	var r := Rect2(s.x / 2 - 290, s.y - 262, 580, 132)
	draw_rect(r, Color(0, 0, 0, 0.6))
	_text(Vector2(s.x / 2, r.position.y + 36), m.title, 28, Color.WHITE)
	draw_multiline_string(font, r.position + Vector2(18, 66), m.brief, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 36, 18, 2, Color(1, 1, 1, 0.85))
	_text(Vector2(s.x / 2, r.end.y - 10), "The clock starts when you move.", 15, Color(1, 1, 1, 0.55))


## Arrows on the screen edge pointing to squad members you can't see.
func _draw_offscreen() -> void:
	var s := sz()
	for a in sim.agents:
		if not a.in_play():
			continue
		var sp = game.screen_pos(a.pos, Stage.PERCH_H if a.perch else 1.0)
		if sp != null and Rect2(Vector2.ZERO, s).grow(-20).has_point(sp):
			continue
		var c := s / 2
		var d: Vector2 = (sp - c) if sp != null else Vector2(0, 1)
		var k := minf((s.x / 2 - 40) / maxf(absf(d.x), 0.01), (s.y / 2 - 40) / maxf(absf(d.y), 0.01))
		var p := c + d * k
		var dir := d.normalized()
		var dg := sim.danger(a.idx)
		var col: Color = Stage.SQUAD_COLORS[a.idx]
		if dg[0] == 1:
			col = Color(1, 0.7, 0.2)
		elif dg[0] == 2:
			col = Color(1, 0.2, 0.15)
		var tri := PackedVector2Array([p + dir * 18, p + dir.rotated(2.4) * 14, p + dir.rotated(-2.4) * 14])
		draw_colored_polygon(tri, col)
		_text(p - dir * 20 + Vector2(0, 6), Sim.NAMES[a.idx].left(1), 16, col, HORIZONTAL_ALIGNMENT_CENTER, 30)


## Over each guard: his meter ("?" filling), "!" with the draining shout window, and what he's
## up to (running for the siren, going for the charge, repairing). The charge's countdown.
## Every thing the character can be sent to gets a small picture on it: touch it to go and do it.
## Far or many things (fence panels, walls) only show near the character.
func _draw_touchables() -> void:
	var a := sim.agents[sim.active]
	if not a.in_play() or aiming:
		return
	var near_cut := []
	for th in sim.touch_targets(a):
		var d: float = a.pos.distance_to(th.pos)
		match th.kind:
			"knife":
				if d > 12.0:
					continue
			"cut":
				near_cut.append([d, th])
				continue
			"vault", "lift", "pickup":
				if d > 10.0:
					continue
			"hide":
				if d > 16.0:
					continue
		_touchable(th, a)
	near_cut.sort_custom(func(x, y): return x[0] < y[0])
	for k in mini(2, near_cut.size()):
		if near_cut[k][0] < 9.0:
			_touchable(near_cut[k][1], a)
	# characters on their way: a line to what they're going to do
	for b in sim.agents:
		if b.in_play() and b.go_kind != "":
			var f = game.screen_pos(b.pos, 0.2)
			var gp = game.screen_pos(_go_pos(b), 0.2)
			if f != null and gp != null:
				var col: Color = Stage.SQUAD_COLORS[b.idx]
				var n := int(f.distance_to(gp) / 14.0)
				for k in n:
					if k % 2 == 0:
						draw_line(f.lerp(gp, float(k) / n), f.lerp(gp, float(k + 1) / n), Color(col, 0.8), 3.0)
				draw_circle(gp, 7, col)


func _go_pos(b: Sim.Agent) -> Vector2:
	match b.go_kind:
		"knife", "pickup":
			return sim.guards[int(b.go_target)].pos
		"hide":
			return b.go_target
		"vault":
			return Sim._clamp_rect(b.pos, Level.OBSTACLES[int(b.go_target)][1])
		"cut":
			return sim.fences[int(b.go_target)][1]
		"climb":
			return Level.LIGHTHOUSE_STAIR
		"plant":
			return Level.MAST
		"cables":
			return Level.GENERATOR_SPOT
		"lift":
			return sim.mines[int(b.go_target)][0] if int(b.go_target) < sim.mines.size() else b.pos
	return b.pos


func _touchable(th: Dictionary, a: Sim.Agent) -> void:
	var sp = game.screen_pos(th.pos, th.h + 1.0)
	if sp == null:
		return
	var kind: String = th.kind
	var col: Color = Stage.SQUAD_COLORS[a.idx] if kind in ["knife", "fire"] else USE_COLOR
	var r := 19.0
	var going: bool = a.go_kind == kind and a.go_target == th.id
	if kind == "fire" and a.auto_target == int(th.id):
		going = true
	var p: Vector2 = sp + Vector2(0, -6.0 + 3.0 * sin(t * 4.0 + float(th.pos.x)))
	draw_circle(p, r + 3, Color(0, 0, 0, 0.55))
	draw_circle(p, r, Color(col, 0.95 if going else 0.75))
	if going:
		draw_arc(p, r + 6 + 3 * sin(t * 8.0), 0, TAU, 32, Color.WHITE, 2.5)
	if kind == "knife" and sim.lunge_target(a, (sim.guards[int(th.id)].pos - a.pos).normalized())[1] == "fumble" and a.pos.distance_to(th.pos) < 4.0:
		draw_arc(p, r + 2, 0, TAU, 32, Color(1, 0.4, 0.3), 3.0)
	Icons.draw(self, "climb" if kind == "climb" else ("stand" if kind == "down" else kind), p, r * 0.62, Color(0.06, 0.06, 0.08))


func _draw_markers() -> void:
	for g in sim.guards:
		if g.state == Sim.DEAD:
			continue
		var sp = game.screen_pos(g.pos, 2.3)
		if sp == null:
			continue
		var top: Vector2 = sp
		match g.state:
			Sim.STARTLED:
				draw_circle(top, 17, Color(0.15, 0, 0, 0.8))
				draw_arc(top, 17, -PI / 2, -PI / 2 + TAU * g.startle_t / g.startle_len, 28, Color(1, 0.25, 0.2), 4.5)
				_text(top + Vector2(0, 9), "!", 26, Color(1, 0.3, 0.25), HORIZONTAL_ALIGNMENT_CENTER, 40)
				_text(top + Vector2(0, -26), "about to shout: silence him!", 15, Color(1, 0.45, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 260)
			Sim.ALERT:
				_text(top + Vector2(0, 9), "!", 30, Color(1, 0.2, 0.15), HORIZONTAL_ALIGNMENT_CENTER, 40)
			_:
				if g.meter > 0.0 or g.state == Sim.SUSPICIOUS:
					draw_circle(top, 14, Color(0, 0, 0, 0.6))
					draw_arc(top, 14, -PI / 2, -PI / 2 + TAU * g.meter, 24, Color(1, 0.7, 0.2), 3.5)
					_text(top + Vector2(0, 7), "?", 20, Color(1, 0.7, 0.2) if g.state == Sim.SUSPICIOUS else Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 40)
		var note := ""
		if g.siren_runner:
			note = "siren!"
		elif g.pull_charge:
			note = "charge!"
		elif g.repairing:
			note = "repairing %d" % ceili(Sim.REPAIR_TIME - g.repair_t)
		if note != "":
			_text(top + Vector2(0, -24), note, 16, Color(1, 0.4, 0.3) if not g.repairing else Color(1, 0.8, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 140)
	if sim.charge_planted:
		var cp = game.screen_pos(sim.charge_pos, 1.4)
		if cp != null:
			_text(cp, "%d" % ceili(sim.charge_t), 28, Color(1, 0.5, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 60)


func _draw_end() -> void:
	var s := sz()
	if not end_info.has("shown_t"):
		end_info["shown_t"] = t
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
	var won := sim.result == "won"
	var m := sim.summary()
	var y := s.y / 2 - 150
	var training: bool = sim.mission.alarm_fails
	var head := ("TRAINING DONE" if training else "MISSION COMPLETE") if won else ("TRY AGAIN" if training else "MISSION FAILED")
	_text(Vector2(s.x / 2, y), head, 46, Color(0.5, 1.0, 0.7) if won else Color(1, 0.4, 0.3))
	y += 30
	_text(Vector2(s.x / 2, y), sim.mission.title, 20, Color(1, 1, 1, 0.7))
	y += 48
	if won:
		var txt := "%d:%05.2f" % [int(m.time / 60.0), fmod(m.time, 60.0)]
		_text(Vector2(s.x / 2, y), txt + ("   new best!" if end_info.get("new_best", false) else ("   best %d:%05.2f" % [int(best / 60.0), fmod(best, 60.0)] if best > 0 else "")), 32, Color.WHITE)
		y += 40
		if not training:
			var tags := ["Silent" if m.silent else "Siren raised", "%d taken out" % m.takedowns, "%d bodies found" % m.bodies_found, "%d bullets" % m.bullets]
			_text(Vector2(s.x / 2, y), "  ·  ".join(tags), 20, Color(0.85, 0.9, 1.0))
			y += 34
			_text(Vector2(s.x / 2, y), "switches per minute %.1f  ·  shout window saves %d / misses %d" % [m.switches_per_min, m.saves, m.misses], 16, Color(1, 1, 1, 0.6))
	else:
		_text(Vector2(s.x / 2, y), sim.fail_reason, 26, Color.WHITE)
		y += 40
		_text(Vector2(s.x / 2, y), "Restart is instant: the guards do exactly the same again.", 17, Color(1, 1, 1, 0.6))
	var r := end_rects()
	var nxt := _next_id()
	_button(r[0], "Retry", Color(1, 1, 1, 0.15))
	if nxt != "":
		_button(r[1], "Next ▶", Color(0.3, 0.9, 0.5, 0.45) if won else Color(1, 1, 1, 0.08))
		if won:
			_text(Vector2(r[1].get_center().x, r[1].end.y + 22), Missions.get_mission(nxt).title, 15, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 300)
	_button(r[2], "Missions", Color(1, 1, 1, 0.15))


func _draw_menu() -> void:
	var s := sz()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.03, 0.05, 0.82))
	_text(Vector2(s.x / 2, s.y / 2 - 200), "QUIET HANDS", 44, Color.WHITE)
	_text(Vector2(s.x / 2, s.y / 2 - 170), "One training per character, then the raid with all three.", 18, Color(1, 1, 1, 0.65))
	var next_up := ""
	for id in Missions.ORDER:
		if not done_missions.has(id):
			next_up = id
			break
	for k in Missions.ORDER.size():
		var id: String = Missions.ORDER[k]
		var m := Missions.get_mission(id)
		var r := card_rect(k)
		var up := id == next_up
		draw_rect(r, Color(0.1, 0.12, 0.16, 0.95))
		draw_rect(r, Color(USE_COLOR, 0.9) if up else Color(1, 1, 1, 0.25), false, 3.0 if up else 2.0)
		# the squad's colours
		var sq: Array = m.squad
		for j in sq.size():
			var cp := Vector2(r.get_center().x + (j - (sq.size() - 1) / 2.0) * 64, r.position.y + 62)
			draw_circle(cp, 28, Stage.SQUAD_COLORS[sq[j]])
			_face(sq[j], cp, 25, 1.0)
		_text(Vector2(r.get_center().x, r.position.y + 126), m.title, 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 10)
		_text(Vector2(r.get_center().x, r.position.y + 150), m.who, 14, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 10)
		draw_multiline_string(font, r.position + Vector2(16, 184), m.brief, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 32, 16, 4, Color(1, 1, 1, 0.8))
		var foot := "PLAY"
		if done_missions.has(id):
			foot = "✓ done" + ("  ·  best %d:%04.1f" % [int(bests[id] / 60.0), fmod(bests[id], 60.0)] if bests.has(id) else "")
		elif up:
			foot = "▶ PLAY NEXT"
		_text(Vector2(r.get_center().x, r.end.y - 20), foot, 17, Color(0.5, 1, 0.6) if done_missions.has(id) else (USE_COLOR if up else Color(1, 1, 1, 0.7)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
