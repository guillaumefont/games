class_name Hud
extends Control
## Touch controls and the screen overlay.
##
## Left thumb: slide anywhere on the left half, a stick appears where it lands (inner ring =
## sneak, past it = run, lift = stop). Right thumb: slide anywhere on the right half to aim the
## active character's main action, release to do it, slide back to the start to cancel; a quick
## tap is the second action. The context button appears above the right thumb when there is
## something to do nearby (hold it). Portraits on the right edge: tap = switch now.
## Nothing is ever done by tapping a spot on the map.
##
## Keyboard and mouse for computers: WASD/arrows move (Shift runs), mouse drag on the right half
## aims, Space = second action, E (hold) = context, 1/2/3 or Tab switch, R restarts.

signal restart_pressed
signal update_pressed

const STICK_R := 130.0
const AIM_DEAD := 26.0
const AIM_FULL := 240.0
const TAP_TIME := 0.28
const PORTRAIT_R := 44.0
const CTX_R := 62.0

var game: Node   # Game
var sim: Sim
var font: Font
var t := 0.0

var touches := {}          # index -> {kind, start, pos, t0, moved}
var stick := Vector2.ZERO  # -1..1 from the left thumb
var aim_vec := Vector2.ZERO
var aiming := false
var ctx_held := false
var keys_ctx := false
var new_build := 0
var version_text := ""
var end_info := {}
var best := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


# ======================================================================= layout

func sz() -> Vector2:
	return get_viewport_rect().size


func portrait_pos(i: int) -> Vector2:
	var s := sz()
	return Vector2(s.x - 62, s.y * 0.5 - 118 + i * 118)


func ctx_pos() -> Vector2:
	var s := sz()
	return Vector2(s.x - 230, s.y - 390)


func restart_rect() -> Rect2:
	return Rect2(18, 16, 150, 58)


func update_rect() -> Rect2:
	return Rect2(sz().x - 380, 16, 250, 58)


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
		if sim.result != "":
			if end_info.get("shown_t", 0.0) + 0.6 < t:
				restart_pressed.emit()
			return
		if restart_rect().grow(10).has_point(p):
			restart_pressed.emit()
			return
		if new_build > 0 and update_rect().has_point(p):
			update_pressed.emit()
			return
		for k in 3:
			if p.distance_to(portrait_pos(k)) < PORTRAIT_R + 16:
				game.switch_to(k)
				return
		if p.x < sz().x * 0.5:
			touches[i] = {"kind": "stick", "start": p, "pos": p, "t0": t}
			return
		if not sim.context(sim.agents[sim.active]).is_empty() and p.distance_to(ctx_pos()) < CTX_R + 18:
			touches[i] = {"kind": "ctx", "start": p, "pos": p, "t0": t}
			ctx_held = true
			return
		touches[i] = {"kind": "aim", "start": p, "pos": p, "t0": t, "moved": false, "cancel": false}
		return
	if not touches.has(i):
		return
	var tc: Dictionary = touches[i]
	touches.erase(i)
	match tc.kind:
		"stick":
			stick = Vector2.ZERO
		"ctx":
			ctx_held = false
		"aim":
			if tc.moved and not tc.cancel:
				game.release_aim(aim_input())
			elif tc.moved:
				game.cancel_aim()
			elif t - tc.t0 < TAP_TIME:
				game.tap()
			aiming = false


func _drag(tc: Dictionary) -> void:
	var d: Vector2 = tc.pos - tc.start
	match tc.kind:
		"stick":
			stick = d / STICK_R
			if stick.length() > 1.0:
				stick = stick.normalized()
		"aim":
			if d.length() > AIM_DEAD:
				tc.moved = true
				tc.cancel = false
				aiming = true
				aim_vec = d
			elif tc.moved:
				tc.cancel = true   # slid back to the start: release cancels
				aiming = false


## Aiming state for the game to feed the sim every tick: [dir (world), length 0..1] or [].
func aim_input() -> Array:
	if not aiming:
		return []
	return [aim_vec.normalized(), clampf((aim_vec.length() - AIM_DEAD) / (AIM_FULL - AIM_DEAD), 0.0, 1.0)]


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
			keys_ctx = e.pressed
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


# ======================================================================= drawing

func _draw() -> void:
	if sim == null:
		return
	var s := sz()
	_draw_markers()
	_draw_offscreen()
	# timer
	var clock := sim.clock
	var txt := "%d:%05.2f" % [int(clock / 60.0), fmod(clock, 60.0)]
	_text(Vector2(s.x / 2, 46), txt, 40, Color(1, 1, 1, 0.95))
	_text(Vector2(s.x / 2, 80), _objective(), 20, Color(0.8, 0.85, 0.9, 0.85))
	if sim.alarm:
		var a := 0.6 + 0.4 * sin(t * 8.0)
		_text(Vector2(s.x / 2, 112), "SIREN" + ("  truck in %d s" % ceili(sim.truck_t) if sim.truck_t > 0 else ""), 22, Color(1, 0.3, 0.2, a))
	# restart
	_button(restart_rect(), "Restart", Color(1, 1, 1, 0.12))
	if new_build > 0:
		_button(update_rect(), "Update to build %d" % new_build, Color(0.3, 0.9, 0.6, 0.25))
	_text(Vector2(96, s.y - 14), version_text, 14, Color(1, 1, 1, 0.35))
	_draw_portraits()
	_draw_context()
	_draw_thumbs()
	if not sim.started and sim.result == "":
		_draw_help()
	if sim.result != "":
		_draw_end()


func _objective() -> String:
	if sim.mast_down:
		return "Everyone to the boat at the jetty"
	if sim.charge_planted:
		return "Charge set: get clear of the mast (%d s)" % ceili(sim.charge_t)
	return "Blow up the radio mast, then reach the boat"


func _text(p: Vector2, s: String, size: int, c: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := 800.0) -> void:
	var x := p.x - width / 2 if align == HORIZONTAL_ALIGNMENT_CENTER else p.x
	draw_string(font, Vector2(x + 1, p.y + 2), s, align, width, size, Color(0, 0, 0, c.a * 0.6))
	draw_string(font, Vector2(x, p.y), s, align, width, size, c)


func _button(r: Rect2, s: String, c: Color) -> void:
	draw_rect(r, c)
	draw_rect(r, Color(1, 1, 1, 0.3), false, 2.0)
	_text(Vector2(r.get_center().x, r.get_center().y + 8), s, 22, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_portraits() -> void:
	for i in 3:
		var a := sim.agents[i]
		var p := portrait_pos(i)
		var c: Color = Stage.SQUAD_COLORS[i]
		var dg := sim.danger(i)
		var bg := Color(0.08, 0.09, 0.12, 0.85)
		draw_circle(p, PORTRAIT_R + 6, bg)
		if not a.alive:
			c = Color(0.3, 0.3, 0.3)
		elif a.aboard:
			c = c.darkened(0.6)
		draw_circle(p, PORTRAIT_R, c.darkened(0.15) if i != sim.active else c)
		_text(p + Vector2(0, 12), Sim.NAMES[i].left(1), 34, Color(0.05, 0.05, 0.08), HORIZONTAL_ALIGNMENT_CENTER, 80)
		_text(p + Vector2(0, PORTRAIT_R + 22), Sim.NAMES[i], 16, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 120)
		if i == sim.active:
			draw_arc(p, PORTRAIT_R + 6, 0, TAU, 40, Color.WHITE, 4.0)
		if dg[0] == 1:
			var pulse := 0.5 + 0.5 * sin(t * 9.0)
			draw_arc(p, PORTRAIT_R + 10, 0, TAU, 40, Color(1, 0.7, 0.2, 0.4 + 0.6 * pulse), 5.0)
		elif dg[0] == 2:
			draw_arc(p, PORTRAIT_R + 10, 0, TAU, 40, Color(1, 0.2, 0.15, 0.35), 6.0)
			draw_arc(p, PORTRAIT_R + 10, -PI / 2, -PI / 2 + TAU * float(dg[1]), 40, Color(1, 0.2, 0.15), 6.0)
		if a.wounded() and a.alive:
			draw_circle(p + Vector2(-PORTRAIT_R * 0.7, -PORTRAIT_R * 0.7), 9, Color(1, 0.2, 0.2))
		# ammo
		var ammo := ""
		if i == Sim.KEEPER:
			ammo = "%d" % a.ammo + (" OW" if a.overwatch else "") + (" ^" if a.perch else "")
		elif i == Sim.FUSE:
			ammo = "%d" % a.ammo + (" flat" if a.flat else "")
		elif a.cooldown > 0.0:
			ammo = "%.1f" % a.cooldown
		if ammo != "":
			_text(p + Vector2(-PORTRAIT_R - 34, 6), ammo, 18, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 60)
		if a.aboard:
			_text(p + Vector2(0, 6), "aboard", 14, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 90)


func _draw_context() -> void:
	var a := sim.agents[sim.active]
	var c := sim.context(a)
	if c.is_empty():
		return
	var p := ctx_pos()
	var held := context_held()
	draw_circle(p, CTX_R, Color(0.1, 0.12, 0.16, 0.85))
	draw_arc(p, CTX_R, 0, TAU, 40, Color(1, 1, 1, 0.8 if held else 0.45), 3.0)
	if a.hold_kind != "":
		draw_arc(p, CTX_R - 6, -PI / 2, -PI / 2 + TAU * a.hold_t / a.hold_need, 40, Stage.SQUAD_COLORS[a.idx], 8.0)
	_text(p + Vector2(0, 2), c.label, 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, CTX_R * 2 + 10)
	_text(p + Vector2(0, 24), "hold", 14, Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 100)


func _draw_thumbs() -> void:
	for tc in touches.values():
		match tc.kind:
			"stick":
				var st: Vector2 = tc.start
				draw_circle(st, STICK_R, Color(1, 1, 1, 0.05))
				draw_arc(st, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
				draw_arc(st, STICK_R * Sim.SNEAK_RING, 0, TAU, 48, Color(0.5, 0.9, 1.0, 0.45), 2.0)
				var k := st + stick * STICK_R
				var run := stick.length() > Sim.SNEAK_RING
				draw_circle(k, 34, Color(1, 0.6, 0.3, 0.6) if run else Color(0.5, 0.9, 1.0, 0.5))
				_text(st + Vector2(0, -STICK_R - 10), "RUN" if run else "sneak", 16, Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 120)
			"aim":
				var st: Vector2 = tc.start
				var pos: Vector2 = tc.pos
				draw_arc(st, AIM_DEAD, 0, TAU, 24, Color(1, 1, 1, 0.4), 2.0)
				if tc.moved:
					var c: Color = Stage.SQUAD_COLORS[sim.active]
					if tc.cancel:
						c = Color(1, 1, 1, 0.4)
					draw_line(st, pos, Color(c, 0.6), 3.0)
					draw_circle(pos, 14, Color(c, 0.6))
					if tc.cancel:
						_text(st + Vector2(0, -36), "cancel", 16, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 100)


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


func _draw_help() -> void:
	var s := sz()
	var lines := [
		"Left thumb: slide to move (inner ring sneaks, outer ring runs)",
		"Right thumb: slide to aim, release to act, tap for the second action",
		"Tap a portrait to switch. Hold the round button to use what's nearby.",
		"Wren: lunge / takedown, tap whistles.  Keeper: aim and fire, tap marks a guard.",
		"Fuse: throw a firecracker, tap to lie flat. She carries the only charge.",
		"The clock starts with your first move.",
	]
	var h := lines.size() * 30 + 30
	draw_rect(Rect2(s.x / 2 - 420, s.y - h - 30, 840, h), Color(0, 0, 0, 0.55))
	for i in lines.size():
		_text(Vector2(s.x / 2, s.y - h - 30 + 38 + i * 30), lines[i], 19, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 840)


func _draw_end() -> void:
	var s := sz()
	if not end_info.has("shown_t"):
		end_info["shown_t"] = t
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	var won := sim.result == "won"
	var m := sim.summary()
	var y := s.y / 2 - 170
	_text(Vector2(s.x / 2, y), "MISSION COMPLETE" if won else "MISSION FAILED", 46, Color(0.5, 1.0, 0.7) if won else Color(1, 0.4, 0.3))
	y += 50
	if won:
		var txt := "%d:%05.2f" % [int(m.time / 60.0), fmod(m.time, 60.0)]
		_text(Vector2(s.x / 2, y), txt + ("   new best!" if end_info.get("new_best", false) else ("   best %d:%05.2f" % [int(best / 60.0), fmod(best, 60.0)] if best > 0 else "")), 32, Color.WHITE)
		y += 40
		var tags := ["Silent" if m.silent else "Siren raised", "%d taken out" % m.takedowns, "%d bodies found" % m.bodies_found, "%d bullets" % m.bullets]
		_text(Vector2(s.x / 2, y), "  ·  ".join(tags), 20, Color(0.85, 0.9, 1.0))
	else:
		_text(Vector2(s.x / 2, y), sim.fail_reason, 26, Color.WHITE)
	y += 50
	var meas := [
		"switches per minute: %.1f" % m.switches_per_min,
		"switch to first input: %.2f s" % m.switch_to_input,
		"shout window saves / misses: %d / %d" % [m.saves, m.misses],
		"actions that could not be done: %d" % m.wrong_actions,
		"restarts before first win: %d" % end_info.get("restarts", 0),
	]
	for line in meas:
		_text(Vector2(s.x / 2, y), line, 18, Color(1, 1, 1, 0.7))
		y += 26
	_text(Vector2(s.x / 2, y + 30), "Tap to play again", 26, Color(1, 1, 1, 0.6 + 0.4 * sin(t * 4.0)))
