class_name Hud
extends Control
## Fight screen: two joysticks (Guillaume, 2026-12-30) and one button for the module on the back, seen from behind the robot (2027-01-01).
## Both follow the view: up is straight ahead. Left thumb: move. Right thumb: the robot and the view turn towards
## where it points, faster the further it is from straight ahead, and every weapon fires as long as it is held.

signal quit
signal said(sound: String)

const STICK_R := 92.0
const MAP := Vector2(214, 176)
const MAP_SCALE := 2.5         # pixels for a metre
const BLUE := Color("58b4ff")   # the joysticks
const MATE := Color("4b9dff")
const HEADS := {"casque": preload("res://icons/pieces/tete_casque.png"), "antenne": preload("res://icons/pieces/tete_antenne.png")}
const FOE := Color("ff4a36")
const TURN := 1.75         # turning speed for one radian between the thumb and straight ahead
const TURN_MAX := 3.3
const MAGNET := 0.24       # how near the middle an opponent pulls the aim, radians

var sim: Sim
var move := Vector2.ZERO         # on the ground of the arena, like aim
var aim := Vector2.ZERO
var yaw := PI                    # way the view looks
var stick := Vector2.ZERO        # left thumb, as on the screen
var turn_stick := Vector2.ZERO   # right thumb
var _side := 0.0                 # side it turns to when the thumb points behind
var aiming := false
var fire := false
var use := false                 # the module button was pressed
var help := false
var names := []
var arena: Arena
var paused := false
var _stick := -1
var _aim := -1
var _home := Vector2.ZERO
var _knob := Vector2.ZERO
var _aim_home := Vector2.ZERO
var _aim_knob := Vector2.ZERO
var _pics := {}                  # kept: a picture that is freed while it is drawn comes out white
var _seen := {}                  # robot -> shown life, eased towards the real one
var _pause: Button
var _menu: Control
var _map: Control                # clips what is drawn on it
var _mute: Button
var hurt := 0.0                  # red edges, after a hit
var tapped := false              # a touch once the fight is over: go on
var _news := []                  # [text, good for the player, seconds left]
var _big := ""
var _big_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pause = Ui.button("II", 22, Color(Ui.NAVY, 0.85))
	Ui.place(_pause, PRESET_TOP_RIGHT, -84, 20, -28, 74)
	_pause.pressed.connect(func(): pause(true))
	add_child(_pause)
	_map = Control.new()
	_map.position = Vector2(28, 20)
	_map.size = MAP
	_map.clip_contents = true
	_map.mouse_filter = MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	add_child(_map)
	_menu = ColorRect.new()
	_menu.color = Color(Ui.NAVY, 0.7)
	_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_menu.visible = false
	add_child(_menu)
	var v := VBoxContainer.new()
	Ui.place(v, PRESET_CENTER, -180, -175, 180, 175)
	v.add_theme_constant_override("separation", 16)
	_menu.add_child(v)
	_mute = Ui.button("", 24)
	_mute.pressed.connect(func(): Sfx.set_mute(not Sfx.muted); _show_mute(); said.emit("clic"))
	var t := Ui.label("Pause", 40, Ui.WHITE, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var go := Ui.button("Reprendre", 26, Ui.ORANGE, Color.WHITE)
	go.pressed.connect(func(): pause(false))
	var out := Ui.button("Retour au montage", 24)
	out.pressed.connect(func(): pause(false); quit.emit())
	_show_mute()
	for b in [go, _mute, out]:
		b.custom_minimum_size.y = 72
		v.add_child(b)
	# for a screenshot of a drawing bug
	var chip := Ui.label(RenderingServer.get_video_adapter_name(), 16, Ui.SOFT)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(chip)


func start(s: Sim, who: Array, first: bool) -> void:
	sim = s
	names = who
	help = first
	_seen = {}
	_news.clear()
	hurt = 0.0
	tapped = false
	yaw = PI
	aim = Sim.dir(yaw)
	release()
	pause(false)


func _show_mute() -> void:
	_mute.text = "Son coupé" if Sfx.muted else "Son activé"


func release() -> void:
	_stick = -1
	_aim = -1
	move = Vector2.ZERO
	stick = Vector2.ZERO
	turn_stick = Vector2.ZERO
	fire = false
	use = false
	aiming = false


func pause(on: bool) -> void:
	paused = on
	_menu.visible = on
	_pause.visible = not on
	release()
	said.emit("clic")


func say(text: String, time := 1.0) -> void:
	_big = text
	_big_t = time


## One line under the clock.
func tell(text: String, good: bool) -> void:
	_news.push_front([text, good, 1.6])
	_news.resize(mini(_news.size(), 3))


func _stick_rest() -> Vector2:
	return Vector2(170, size.y - 165)


func _aim_rest() -> Vector2:
	return Vector2(size.x - 165, size.y - 160)


func _module_at() -> Vector2:
	return Vector2(size.x - 345, size.y - 96)


func _press_right(at: Vector2, index: int) -> void:
	if _aim < 0 and at.y > 140:
		_aim = index
		_aim_home = _aim_rest() if at.distance_to(_aim_rest()) < STICK_R * 1.4 else Vector2(minf(at.x, size.x - STICK_R), minf(at.y, size.y - STICK_R * 0.6))
		_aim_knob = at


func _input(e: InputEvent) -> void:
	if not visible or paused or sim == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			tapped = true
			if e.position.y < 90 and e.position.x > size.x - 110:
				return
			if sim.robots[0].out:
				arena.watch += 1
				return
			if sim.robots[0].module != "" and e.position.distance_to(_module_at()) < 64:
				use = true
			elif e.position.x >= size.x * 0.5:
				_press_right(e.position, e.index)
			elif _stick < 0:
				_stick = e.index
				_home = Vector2(maxf(e.position.x, STICK_R), minf(e.position.y, size.y - STICK_R * 0.6))
				_knob = e.position
				_steer()
		elif e.index == _stick:
			_stick = -1
			stick = Vector2.ZERO
		elif e.index == _aim:
			_aim = -1
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_SPACE:
		use = sim.robots[0].module != ""
	elif e is InputEventScreenDrag and e.index == _stick:
		_knob = e.position
		_steer()
	elif e is InputEventScreenDrag and e.index == _aim:
		_aim_knob = e.position


func _steer() -> void:
	var d := _knob - _home
	# the base follows a thumb that slides too far, so turning back is immediate
	if d.length() > STICK_R * 1.35:
		_home = _knob - d.normalized() * STICK_R * 1.35
	d = (d / STICK_R).limit_length(1.0)
	stick = Vector2.ZERO if d.length() < 0.12 else d


## From the screen to the ground: up is the way the view looks.
static func world(v: Vector2, angle: float) -> Vector2:
	var f := Sim.dir(angle)
	return Vector2(-f.y, f.x) * v.x - f * v.y


## The other way round.
static func screen(v: Vector2, angle: float) -> Vector2:
	var f := Sim.dir(angle)
	return Vector2(v.dot(Vector2(-f.y, f.x)), -v.dot(f))


func _turn(dt: float) -> void:
	if sim.over or sim.robots[0].out:
		return
	var rate := 0.0
	if aiming:
		var off := atan2(turn_stick.x, -turn_stick.y)    # 0 straight ahead, to the right is positive
		if absf(off) > 2.5 and _side != 0.0:
			off = absf(off) * _side       # behind: keeps turning the same way
		else:
			_side = signf(off)
		var far := absf(off)
		rate = -signf(off) * minf(maxf(0.0, far - 0.06) * TURN, TURN_MAX) * smoothstep(0.15, 0.8, turn_stick.length())
		rate += _pull() * 3.0 * (1.0 - smoothstep(0.35, 0.8, far))
	else:
		_side = 0.0
		# one thumb is enough to go round: walking sideways turns the view a little
		rate = -stick.x * 0.85 * (1.0 if stick.y < 0.3 else 0.5)
	yaw = wrapf(yaw + rate * dt, -PI, PI)


## Angle to the opponent nearest to the middle of the view, 0 when none is close to it or in sight.
func _pull() -> float:
	var me := sim.robots[0]
	var best := 0.0
	var near := MAGNET
	for e in sim.enemies(0):
		var off := wrapf(Sim.angle_of(e.pos - me.pos) - yaw, -PI, PI)
		if absf(off) < near and e.pos.distance_to(me.pos) < 24.0 and not Sim.hidden(me, e):
			near = absf(off)
			best = off
	return best


static func _keys(left: Key, right: Key, up: Key, down: Key) -> Vector2:
	var k := func(a: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) else 0.0
	return Vector2(k.call(right) - k.call(left), k.call(down) - k.call(up)).limit_length(1.0)


func _process(dt: float) -> void:
	if not visible or sim == null:
		return
	var keys := _keys(KEY_A, KEY_D, KEY_W, KEY_S)
	if keys != Vector2.ZERO:
		stick = keys
	elif _stick < 0:
		stick = Vector2.ZERO
	turn_stick = _keys(KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN)
	if _aim >= 0:
		turn_stick = ((_aim_knob - _aim_home) / STICK_R).limit_length(1.0)
	aiming = turn_stick.length() > 0.15
	fire = aiming
	if not paused:
		_turn(dt)
	move = world(stick, yaw)
	aim = Sim.dir(yaw)
	if not paused:
		_big_t = maxf(0.0, _big_t - dt)
		hurt = maxf(0.0, hurt - dt * 2.2)
		for n in _news:
			n[2] -= dt
		_news = _news.filter(func(n): return n[2] > 0.0)
	for r in sim.robots:
		_seen[r.id] = move_toward(_seen.get(r.id, 1.0), r.life(), dt * 0.7)
	_map.visible = not sim.over
	_map.queue_redraw()
	queue_redraw()


func _text(at: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(Ui.bold(), at, s, align, w, sz, c)


func _draw() -> void:
	if sim == null:
		return
	if hurt > 0.02:
		_edges(Color(1.0, 0.18, 0.08, 0.5 * hurt))
	_pause.visible = not paused and not sim.over
	if sim.over and _big_t < 2.6:
		_result()
		return
	_marks()
	_tags()
	for i in _news.size():
		var a := minf(1.0, _news[i][2] * 3.0)
		var at := Vector2(0, (122 if sim.zones.is_empty() else 164) + i * 34)
		draw_string_outline(Ui.bold(), at, _news[i][0], HORIZONTAL_ALIGNMENT_CENTER, size.x, 27, 10, Color(Ui.NAVY, a))
		_text(at, _news[i][0], 27, Color(Ui.GREEN if _news[i][1] else Ui.ORANGE, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_teams()
	_score()
	if sim.over:
		_result()
		return
	if sim.robots[0].out:
		draw_style_box(Ui.box(Color(Ui.NAVY, 0.75), Color.TRANSPARENT, 12), Rect2(size.x / 2 - 310, size.y - 106, 620, 84))
		_text(Vector2(0, size.y - 70), "Ton robot est détruit, ton équipe continue" if sim.zones.is_empty() else "Retour au combat dans %d s" % ceili(sim.robots[0].back), 28, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if sim.robots.filter(func(r): return r.team == 0 and not r.out).size() > 1:
			_text(Vector2(0, size.y - 36), "Touche pour suivre l’autre robot", 20, Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	_sight()
	_my_life()
	# joysticks
	for q in [[_home if _stick >= 0 else _stick_rest(), stick], [_aim_home if _aim >= 0 else _aim_rest(), turn_stick if aiming else Vector2.ZERO]]:
		draw_circle(q[0], STICK_R, Color(BLUE, 0.2), true, -1, true)
		draw_circle(q[0], STICK_R, Color(BLUE, 0.75), false, 3, true)
		draw_circle(q[0] + q[1] * STICK_R * 0.75, 42, Color(BLUE, 0.55), true, -1, true)
		draw_circle(q[0] + q[1] * STICK_R * 0.75, 42, Color(Ui.WHITE, 0.9), false, 3, true)
	var k := (_aim_home if _aim >= 0 else _aim_rest()) + (turn_stick * STICK_R * 0.75 if aiming else Vector2.ZERO)
	_cross(k, 13, Ui.WHITE, 3)
	_module()
	if help and sim.time < 12.0:
		_tip(Vector2(_stick_rest().x, size.y - 292), "Glisse pour bouger")
		_tip(Vector2(_aim_rest().x, size.y - 292), "Vise ici : tes armes tirent")
		if sim.robots[0].module != "":
			_tip(_module_at() + Vector2(-20, -72), Parts.MODULES[sim.robots[0].module].nom)
	if _big_t > 0.0:
		var a := minf(1.0, _big_t * 3.0)
		draw_string_outline(Ui.bold(), Vector2(0, size.y * 0.42), _big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 84, 18, Color(Ui.NAVY, a))
		_text(Vector2(0, size.y * 0.42), _big, 84, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _edges(c: Color) -> void:
	var o := Color(c, 0.0)
	var d := 110.0
	var w := size.x
	var h := size.y
	for q in [[Vector2.ZERO, Vector2(w, 0), Vector2(w, d), Vector2(0, d)], [Vector2(0, h), Vector2(w, h), Vector2(w, h - d), Vector2(0, h - d)],
			[Vector2.ZERO, Vector2(0, h), Vector2(d, h), Vector2(d, 0)], [Vector2(w, 0), Vector2(w, h), Vector2(w - d, h), Vector2(w - d, 0)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([c, c, o, o]))


static func team_color(r: Sim.Robot) -> Color:
	return Ui.CYAN if r.id == 0 else MATE if r.team == 0 else FOE


func _cross(at: Vector2, r: float, c: Color, w: float) -> void:
	draw_circle(at, r, c, false, w, true)
	for a in 4:
		var q := Vector2.from_angle(a * PI / 2)
		draw_line(at + q * r * 0.65, at + q * r * 1.6, c, w, true)


## Where the shots go. It jumps on an opponent when the weapons can hit it.
func _sight() -> void:
	if arena == null or paused:
		return
	var t := arena.target()
	if arena.cam.is_position_behind(t[0]):
		return
	var at := arena.cam.unproject_position(t[0])
	var c := FOE if t[1] else Ui.WHITE
	_cross(at, 23, Color(Ui.NAVY, 0.55), 7)
	_cross(at, 23, c, 3)
	draw_circle(at, 3.5, c, true, -1, true)


## The button of the movement module, the only button of a fight: it fills up while the module recharges.
func _module() -> void:
	var r := sim.robots[0]
	if r.module == "":
		return
	var at := _module_at()
	var spec: Dictionary = Parts.MODULES[r.module]
	var on := r.mod_t > 0.0
	var ready := r.mod_cd <= 0.0 and (not on or r.module == "balise")
	draw_circle(at, 50, Color(BLUE, 0.55) if ready else Color(Ui.NAVY, 0.6), true, -1, true)
	draw_circle(at, 50, Ui.WHITE if ready else Color(Ui.WHITE, 0.3), false, 3, true)
	draw_texture_rect(_module_pic(r.module), Rect2(at - Vector2(37, 37), Vector2(74, 74)), false, Color.WHITE if ready or on else Color(1, 1, 1, 0.35))
	if on:
		draw_arc(at, 50, -PI / 2, -PI / 2 + TAU * r.mod_t / float(spec.duree), 40, Ui.ORANGE, 7, true)
	elif r.mod_cd > 0.0:
		draw_arc(at, 50, -PI / 2, -PI / 2 + TAU * (1.0 - r.mod_cd / float(spec.recharge)), 40, BLUE, 7, true)
		draw_string_outline(Ui.bold(), at + Vector2(-40, 11), str(ceili(r.mod_cd)), HORIZONTAL_ALIGNMENT_CENTER, 80, 32, 8, Ui.NAVY)
		_text(at + Vector2(-40, 11), str(ceili(r.mod_cd)), 32, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80)


func _module_pic(m: String) -> Texture2D:
	if not _pics.has(m):
		_pics[m] = load("res://icons/pieces/dos_%s.png" % m)
	return _pics[m]


func _my_life() -> void:
	var r := sim.robots[0]
	var box := Rect2(size.x / 2 - 170, size.y - 52, 340, 28)
	draw_style_box(Ui.box(Color(Ui.NAVY, 0.85), Color.TRANSPARENT, 8), box.grow(4))
	draw_rect(Rect2(box.position, Vector2(box.size.x * _seen.get(0, 1.0), box.size.y)), Color(1, 1, 1, 0.85))
	draw_rect(Rect2(box.position, Vector2(box.size.x * r.life(), box.size.y)), Color("4fc64a") if r.life() > 0.35 else Color("f0a02c") if r.life() > 0.18 else FOE)
	var n := str(ceili(r.hp))
	draw_string_outline(Ui.bold(), box.position + Vector2(0, 22), n, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 22, 6, Color(Ui.NAVY, 0.9))
	_text(box.position + Vector2(0, 22), n, 22, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)


## The five robots of each team: a head, and its life under it.
func _teams() -> void:
	const W := 46.0
	for t in 2:
		var x0 := size.x / 2 + (12.0 if t else -12.0 - W * 5 - 12.0)
		draw_style_box(Ui.box(Color("7d1d1c", 0.85) if t else Color("143f7d", 0.85), Color.TRANSPARENT, 10), Rect2(x0, 16, W * 5 + 12, 60))
		var n := 0
		for r in sim.robots:
			if r.team != t:
				continue
			# the first of each team next to the middle
			var at := Vector2(x0 + 6 + W * (n if t else 4 - n), 18)
			n += 1
			draw_texture_rect(HEADS[r.build.tete], Rect2(at + Vector2(4, 0), Vector2(38, 38)), false, Color(0, 0, 0, 0.45) if r.out else Color.WHITE)
			var bar := Rect2(at + Vector2(4, 43), Vector2(38, 6))
			draw_rect(bar.grow(1.5), Color(Ui.NAVY, 0.8))
			if r.out:
				draw_line(at + Vector2(12, 9), at + Vector2(34, 31), Color(1, 1, 1, 0.75), 4, true)
				draw_line(at + Vector2(34, 9), at + Vector2(12, 31), Color(1, 1, 1, 0.75), 4, true)
			else:
				draw_rect(Rect2(bar.position, Vector2(38 * r.life(), 6)), Ui.GREEN if r.id == 0 else Color.WHITE)


static func zone_color(z: Sim.Zone) -> Color:
	return [MATE, FOE, Color("e8eef6")][z.team]


## The letter of a zone in the colour of who holds it. The ring shows how much of it is taken.
func _badge(on: CanvasItem, at: Vector2, k: int, r: float) -> void:
	var z := sim.zones[k]
	var c := zone_color(z)
	on.draw_circle(at, r + 2, Color(Ui.NAVY, 0.9), true, -1, true)
	on.draw_circle(at, r - 1, c if z.team >= 0 else Color("5b6a80"), true, -1, true)
	if absf(z.own) > 0.01 and absf(z.own) < 1.0:
		on.draw_arc(at, r, -PI / 2, -PI / 2 + TAU * absf(z.own), 32, Ui.WHITE if z.team >= 0 else MATE if z.own > 0.0 else FOE, maxf(2.5, r * 0.2), true)
	var s := roundi(r * 1.3)
	on.draw_string(Ui.bold(), at + Vector2(-r, s * 0.36), "ABC"[k], HORIZONTAL_ALIGNMENT_CENTER, r * 2, s, Ui.WHITE)


## Zones mode: the points of both teams, and the three zones between them.
func _score() -> void:
	if sim.zones.is_empty():
		return
	const LONG := 186.0
	for t in 2:
		var side := 1.0 if t else -1.0
		var full := Rect2(size.x / 2 + (68.0 if t else -68.0 - LONG), 90, LONG, 20)
		draw_rect(full.grow(3), Color(Ui.NAVY, 0.85))
		var w: float = LONG * sim.score[t] / Sim.GOAL
		draw_rect(Rect2(full.position.x if t else full.end.x - w, full.position.y, w, full.size.y), FOE if t else MATE)
		var n := str(int(sim.score[t]))
		var at := Vector2(size.x / 2 + side * (68.0 + LONG / 2) - 40, 108)
		draw_string_outline(Ui.bold(), at, n, HORIZONTAL_ALIGNMENT_CENTER, 80, 21, 6, Color(Ui.NAVY, 0.9))
		_text(at, n, 21, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80)
	for k in 3:
		_badge(self, Vector2(size.x / 2 + (k - 1) * 41, 100), k, 17.0)


## Zones mode: the letter of each zone over it in the arena, with its distance.
func _marks() -> void:
	if arena == null or sim.over:
		return
	var from := sim.robots[arena.watched()].pos
	for k in sim.zones.size():
		var z := sim.zones[k]
		var top := Vector3(z.pos.x, 5.5, z.pos.y)
		if arena.cam.is_position_behind(top) or from.distance_to(z.pos) < Sim.ZONE_R:
			continue
		var at := arena.cam.unproject_position(top)
		if at.x < 20 or at.x > size.x - 20 or at.x < 260 and at.y < 220:
			continue
		at.y = maxf(at.y, 150.0)
		_badge(self, at, k, 20.0)
		var d := "%d m" % from.distance_to(z.pos)
		draw_string_outline(Ui.bold(), at + Vector2(-40, 42), d, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, 6, Color(Ui.NAVY, 0.85))
		_text(at + Vector2(-40, 42), d, 17, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80)


## The map turns with the view: up is straight ahead. The robot the camera follows stays at the same place on it.
func _draw_map() -> void:
	if sim == null or arena == null:
		return
	_map.draw_rect(Rect2(Vector2.ZERO, MAP), Color("0d2a45", 0.55))
	var me := sim.robots[arena.watched()].pos
	var on := func(p: Vector2) -> Vector2: return Vector2(MAP.x / 2, MAP.y * 0.62) + screen(p - me, arena.yaw) * MAP_SCALE
	var shape := func(a: Array) -> PackedVector2Array: return PackedVector2Array(a.map(func(p): return on.call(p)))
	var w := Sim.WIDE
	var l := Sim.LONG
	var edge: PackedVector2Array = shape.call([Vector2(-w, -l + 5), Vector2(-w + 5, -l), Vector2(w - 5, -l), Vector2(w, -l + 5), Vector2(w, l - 5), Vector2(w - 5, l), Vector2(-w + 5, l), Vector2(-w, l - 5)])
	_map.draw_colored_polygon(edge, Color("8fa2b8", 0.55))
	edge.append(edge[0])
	_map.draw_polyline(edge, Color(Ui.WHITE, 0.9), 2.5, true)
	for z in sim.zones:
		_map.draw_circle(on.call(z.pos), Sim.ZONE_R * MAP_SCALE, Color(zone_color(z), 0.55), true, -1, true)
	for q in Sim.walls:
		_map.draw_colored_polygon(shape.call([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]), Color("26364d", 0.95))
	for k in sim.zones.size():
		var at: Vector2 = on.call(sim.zones[k].pos)
		_badge(_map, at.clamp(Vector2(13, 13), MAP - Vector2(13, 13)), k, 11.0)
	for r in sim.robots:
		if r.out:
			continue
		var at: Vector2 = on.call(r.pos)
		if r.id == arena.watched():
			_map.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-34, -62), at + Vector2(34, -62)]), Color(Ui.WHITE, 0.16))
			_map.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -10), at + Vector2(8, 8), at + Vector2(0, 4), at + Vector2(-8, 8)]), Ui.WHITE)
			continue
		# those further away wait on the edge of the map
		at = at.clamp(Vector2(7, 7), MAP - Vector2(7, 7))
		_map.draw_circle(at, 6.5, Ui.NAVY, true, -1, true)
		_map.draw_circle(at, 5, team_color(r), true, -1, true)
	_map.draw_rect(Rect2(Vector2.ONE, MAP - Vector2.ONE * 2), Color(Ui.WHITE, 0.35), false, 2)


## In the arena: the life of the robots in sight over them, and arrows on the edge towards the opponents behind.
func _tags() -> void:
	if arena == null or sim.over:
		return
	var eye := Vector2(arena.cam.position.x, arena.cam.position.z)
	var told := []      # distances already written, so that two do not overlap
	for r in sim.robots:
		if r.out or r.id == arena.watched():
			continue
		var top := Vector3(r.pos.x, r.y + r.top + 1.3, r.pos.y)
		var c := team_color(r)
		var at := arena.cam.unproject_position(top)
		if not arena.cam.is_position_behind(top) and at.x > -30 and at.x < size.x + 30:
			if Sim.blocked(eye, r.pos) and Sim.hidden(sim.robots[arena.watched()], r):
				continue
			var k := clampf(20.0 / eye.distance_to(r.pos), 0.5, 1.1)
			at.y = maxf(at.y, 110.0 if sim.zones.is_empty() else 150.0)
			var w := 92.0 * k
			var h := 10.0 * k
			var box := Rect2(at.x - w / 2, at.y - h, w, h)
			draw_rect(box.grow(2), Color(Ui.NAVY, 0.85))
			draw_rect(Rect2(box.position, Vector2(w * _seen.get(r.id, 1.0), h)), Color.WHITE)
			draw_rect(Rect2(box.position, Vector2(w * r.life(), h)), c)
			if k > 0.62:
				draw_string_outline(Ui.bold(), Vector2(at.x - 70, at.y - h - 6), names[r.id], HORIZONTAL_ALIGNMENT_CENTER, 140, 16, 6, Color(Ui.NAVY, 0.8))
				_text(Vector2(at.x - 70, at.y - h - 6), names[r.id], 16, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 140)
			continue
		if r.team == 0:
			continue
		var from := sim.robots[arena.watched()].pos
		var way := screen((r.pos - from).normalized(), arena.yaw)
		var mid := size / 2
		var box := size / 2 - Vector2(46, 46)
		var k := minf(box.x / maxf(absf(way.x), 0.001), box.y / maxf(absf(way.y), 0.001))
		var p := mid + way * k
		# not under the thumbs nor on the map
		p.y = clampf(p.y, 230.0, size.y - 300.0) if p.x < 300 or p.x > size.x - 300 else clampf(p.y, 120.0, size.y - 110.0)
		var side := way.orthogonal()
		draw_colored_polygon(PackedVector2Array([p + way * 24, p - way * 14 + side * 19, p - way * 14 - side * 19]), c)
		if told.any(func(q): return absf(q.x - p.x) < 56 and absf(q.y - p.y) < 20):
			continue
		told.append(p)
		draw_string_outline(Ui.bold(), p - way * 34 + Vector2(-30, 7), "%d m" % from.distance_to(r.pos), HORIZONTAL_ALIGNMENT_CENTER, 60, 18, 6, Ui.NAVY)
		_text(p - way * 34 + Vector2(-30, 7), "%d m" % from.distance_to(r.pos), 18, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60)


## End of the fight: the controls go away and leave the winner on screen.
func _result() -> void:
	if _big_t <= 0.0:
		return
	var y := size.y * 0.86
	draw_string_outline(Ui.bold(), Vector2(0, y), _big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 92, 22, Ui.NAVY)
	_text(Vector2(0, y), _big, 92, [Ui.GREEN, Ui.ORANGE, Ui.WHITE][sim.winner], HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _big_t < 1.7:
		_text(Vector2(0, y + 44), "Touche pour continuer", 22, Color(Ui.WHITE, 0.8), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _tip(c: Vector2, s: String) -> void:
	var w := Ui.bold().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 28
	var x := clampf(c.x - w / 2, 12, size.x - w - 12)
	var b := StyleBoxFlat.new()
	b.bg_color = Color(Ui.NAVY, 0.88)
	b.set_corner_radius_all(12)
	draw_style_box(b, Rect2(x, c.y - 28, w, 42))
	_text(Vector2(x + 14, c.y), s, 21, Ui.WHITE)
