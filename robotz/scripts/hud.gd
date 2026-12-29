class_name Hud
extends Control
## Fight screen. Left thumb: joystick to move. Right thumb: joystick to aim, and around it the
## buttons that fire: TIRER for every weapon, one for each kind of weapon, and a fist to punch. Nothing ever fires by itself.
## Sliding the thumb from a fire button aims too, and the last aim holds for a moment, so one thumb is enough.

signal quit
signal said(sound: String)

const STICK_R := 92.0
const ALL_R := 57.0        # the button that fires everything
const HOLD := 2.5          # seconds the aim holds after the thumb leaves
const FIST_ICON := preload("res://icons/poing.png")
const BTN_R := 41.0
const FIST := -2           # its button, apart from TIRER

var sim: Sim
var move := Vector2.ZERO
var aim := Vector2.ZERO
var aiming := false
var fire := false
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
var _groups := []                # one for each button: {"type", "of": indices of the robot's weapons}
var _guns := 0                   # one bit for each weapon
var _fists := 0                  # and for each fist
var _pressed := {}               # finger -> {"b": button, -1 for TIRER, "from", "at"}
var _held := 0.0
var _icons := {}
var _seen := {}                  # robot -> shown life, eased towards the real one
var _pause: Button
var _menu: Control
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
	Ui.place(_pause, PRESET_CENTER_TOP, -28, 74, 28, 126)
	_pause.pressed.connect(func(): pause(true))
	add_child(_pause)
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


func start(s: Sim, who: Array, first: bool) -> void:
	sim = s
	names = who
	help = first
	_seen = {}
	_groups.clear()
	_guns = 0
	_fists = 0
	for i in s.robots[0].weapons.size():
		var type := s.robots[0].weapons[i].type
		if Parts.is_fist(type):
			_fists |= 1 << i
			continue
		_guns |= 1 << i
		var known := _groups.filter(func(g): return g.type == type)
		if known.is_empty():
			_groups.append({"type": type, "of": [i]})
			_icons[type] = load("res://icons/pieces/arme_%s.png" % type)
		else:
			known[0].of.append(i)
	_news.clear()
	hurt = 0.0
	tapped = false
	release()
	pause(false)


func _show_mute() -> void:
	_mute.text = "Son coupé" if Sfx.muted else "Son activé"


func release() -> void:
	_stick = -1
	_aim = -1
	move = Vector2.ZERO
	aim = Vector2.ZERO
	fire = false
	aiming = false
	_pressed.clear()
	_held = 0.0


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


## Centre of a fire button: -1 is TIRER, then the weapons on a ring around the aim stick and on a second one.
func button_at(i: int) -> Vector2:
	var c := _aim_rest()
	if i == FIST:
		return c + Vector2(-322, 92)
	if i < 0:
		return c + Vector2(-212, 62)
	if i < 4:
		return c + Vector2.from_angle(deg_to_rad(-(159.0 - 30.0 * i))) * 190.0
	return c + Vector2.from_angle(deg_to_rad(-(170.0 - 18.5 * (i - 4)))) * 284.0


func _down(i: int) -> bool:
	return _pressed.values().any(func(q): return q.b == i) or Input.is_physical_key_pressed(KEY_F if i == FIST else KEY_SPACE if i < 0 else KEY_1 + i)


## One bit for each weapon that fires now.
func chosen() -> int:
	var bits := _guns if _down(-1) else 0
	if _down(FIST):
		bits |= _fists
	for i in _groups.size():
		if _down(i):
			for w in _groups[i].of:
				bits |= 1 << w
	return bits


## A touch on the right half: a fire button, or else the aim stick.
func _press_right(at: Vector2, index: int) -> void:
	for i in range(FIST, _groups.size()):
		if i == FIST and _fists == 0 or i == -1 and _guns == 0:
			continue
		if at.distance_to(button_at(i)) < (ALL_R if i < 0 else BTN_R) + 7:
			_pressed[index] = {"b": i, "from": at, "at": at}
			return
	if _aim < 0 and at.y > 200:
		_aim = index
		_aim_home = _aim_rest() if at.distance_to(_aim_rest()) < STICK_R * 1.4 else at
		_aim_knob = at


func _input(e: InputEvent) -> void:
	if not visible or paused or sim == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			tapped = true
			if e.position.y < 140 and absf(e.position.x - size.x / 2) < 80:
				return
			if sim.robots[0].out:
				arena.watch += 1
				return
			if e.position.x >= size.x * 0.5:
				_press_right(e.position, e.index)
			elif _stick < 0:
				_stick = e.index
				_home = Vector2(maxf(e.position.x, STICK_R), minf(e.position.y, size.y - STICK_R * 0.6))
				_knob = e.position
				_steer()
		elif e.index == _stick:
			_stick = -1
			move = Vector2.ZERO
		elif e.index == _aim:
			_aim = -1
		else:
			_pressed.erase(e.index)
	elif e is InputEventScreenDrag and e.index == _stick:
		_knob = e.position
		_steer()
	elif e is InputEventScreenDrag and e.index == _aim:
		_aim_knob = e.position
	elif e is InputEventScreenDrag and _pressed.has(e.index):
		_pressed[e.index].at = e.position


func _steer() -> void:
	var d := _knob - _home
	# the base follows a thumb that slides too far, so turning back is immediate
	if d.length() > STICK_R * 1.35:
		_home = _knob - d.normalized() * STICK_R * 1.35
	d = (d / STICK_R).limit_length(1.0)
	move = Vector2.ZERO if d.length() < 0.12 else d


static func _keys(left: Key, right: Key, up: Key, down: Key) -> Vector2:
	var k := func(a: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) else 0.0
	return Vector2(k.call(right) - k.call(left), k.call(down) - k.call(up)).limit_length(1.0)


func _process(dt: float) -> void:
	if not visible or sim == null:
		return
	var keys := _keys(KEY_A, KEY_D, KEY_W, KEY_S)
	if keys != Vector2.ZERO:
		move = keys
	elif _stick < 0:
		move = Vector2.ZERO
	var d := _keys(KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN)
	if _aim >= 0:
		d = ((_aim_knob - _aim_home) / STICK_R).limit_length(1.0)
	else:
		for q in _pressed.values():
			var slide: Vector2 = q.at - q.from
			if slide.length() > 26.0:
				d = (slide / STICK_R).limit_length(1.0)
	fire = chosen() != 0
	aiming = d.length() > 0.15
	if aiming:
		aim = d
		_held = HOLD
	elif fire and _held > 0.0:
		_held = HOLD
	else:
		_held -= dt
		if _held <= 0.0:
			aim = Vector2.ZERO
	if not paused:
		_big_t = maxf(0.0, _big_t - dt)
		hurt = maxf(0.0, hurt - dt * 2.2)
		for n in _news:
			n[2] -= dt
		_news = _news.filter(func(n): return n[2] > 0.0)
	for r in sim.robots:
		_seen[r.id] = move_toward(_seen.get(r.id, 1.0), r.life(), dt * 0.7)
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
	_tags()
	for i in _news.size():
		var a := minf(1.0, _news[i][2] * 3.0)
		var at := Vector2(0, 172 + i * 34)
		draw_string_outline(Ui.bold(), at, _news[i][0], HORIZONTAL_ALIGNMENT_CENTER, size.x, 27, 10, Color(Ui.NAVY, a))
		_text(at, _news[i][0], 27, Color(Ui.GREEN if _news[i][1] else Ui.ORANGE, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	# robots still up on each side
	draw_style_box(Ui.box(Color(Ui.NAVY, 0.88), Color.TRANSPARENT, 14), Rect2(size.x / 2 - 66, 14, 132, 54))
	var up := [0, 0]
	for r in sim.robots:
		up[r.team] += 0 if r.out else 1
	_text(Vector2(size.x / 2 - 66, 53), str(up[0]), 34, Ui.CYAN, HORIZONTAL_ALIGNMENT_CENTER, 56)
	_text(Vector2(size.x / 2 - 20, 49), "–", 26, Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER, 40)
	_text(Vector2(size.x / 2 + 10, 53), str(up[1]), 34, Ui.ORANGE, HORIZONTAL_ALIGNMENT_CENTER, 56)
	if sim.over:
		_result()
		return
	if sim.robots[0].out:
		_text(Vector2(0, size.y - 70), "Ton robot est détruit, ton équipe continue", 28, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if up[0] > 1:
			_text(Vector2(0, size.y - 36), "Touche pour suivre l’autre robot", 20, Ui.SOFT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	# joystick
	var base := _home if _stick >= 0 else _stick_rest()
	draw_circle(base, STICK_R, Color(Ui.NAVY, 0.35), true, -1, true)
	draw_circle(base, STICK_R, Color(Ui.WHITE, 0.7), false, 4, true)
	draw_circle(base + move * STICK_R * 0.75, 40, Color(Ui.WHITE, 0.95), true, -1, true)
	# aim stick
	var c := _aim_home if _aim >= 0 else _aim_rest()
	draw_circle(c, STICK_R, Color(Ui.NAVY, 0.4), true, -1, true)
	draw_circle(c, STICK_R, Color(Ui.ORANGE, 0.95), false, 4, true)
	var k := c + (aim * STICK_R * 0.75 if aiming else Vector2.ZERO)
	draw_circle(k, 40, Ui.WHITE, true, -1, true)
	draw_circle(k, 14, Ui.ORANGE, false, 4, true)
	for a in 4:
		var q := Vector2.from_angle(a * PI / 2)
		draw_line(k + q * 10, k + q * 23, Ui.ORANGE, 4, true)
	if _fists:
		_fist()
	var all := button_at(-1)
	var on := _down(-1)
	if _guns:
		_all(all, on)
	for i in _groups.size():
		_button(i)
	if help and sim.time < 15.0:
		var low := Vector2(button_at(FIST).x - 170, size.y - 26)
		_tip(Vector2(_stick_rest().x, size.y - 292), "Glisse pour bouger")
		if sim.time < 5.0:
			_tip(c + Vector2(0, 142), "Glisse ici pour viser")
		elif sim.time < 9.0 and _guns:
			_tip(low, "TIRER : toutes tes armes")
		elif sim.time < 12.0 and _guns:
			_tip(button_at(0) + Vector2(-150, -56), "Tire avec une seule arme")
		elif _fists:
			_tip(low, "Poing : tape de près")
	if _big_t > 0.0:
		var a := minf(1.0, _big_t * 3.0)
		draw_string_outline(Ui.bold(), Vector2(0, size.y * 0.42), _big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 84, 18, Color(Ui.NAVY, a))
		_text(Vector2(0, size.y * 0.42), _big, 84, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _all(all: Vector2, on: bool) -> void:
	draw_circle(all, ALL_R * (0.93 if on else 1.0), Color(Ui.ORANGE, 1.0 if on else 0.9), true, -1, true)
	draw_circle(all, ALL_R * (0.93 if on else 1.0), Color.WHITE, false, 5 if on else 3, true)
	_text(all + Vector2(-ALL_R, 9), "TIRER", 25, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, ALL_R * 2)


## The fists: a smaller button, with an arc that fills until the next blow.
func _fist() -> void:
	var at := button_at(FIST)
	draw_circle(at, BTN_R, Ui.ORANGE if _down(FIST) else Color(Ui.NAVY, 0.6), true, -1, true)
	draw_texture_rect(FIST_ICON, Rect2(at - Vector2(26, 26), Vector2(52, 52)), false)
	draw_circle(at, BTN_R, Color(Ui.SOFT, 0.35), false, 4, true)
	var full := 0.0
	for w in sim.robots[0].weapons:
		if Parts.is_fist(w.type):
			full = maxf(full, 1.0 - clampf(w.cd / float(Parts.spec(w.type).rythme), 0.0, 1.0))
	draw_arc(at, BTN_R, -PI / 2, -PI / 2 + maxf(0.02, TAU * full), 40, Ui.CYAN if full >= 1.0 else Ui.WHITE, 5, true)


func _edges(c: Color) -> void:
	var o := Color(c, 0.0)
	var d := 110.0
	var w := size.x
	var h := size.y
	for q in [[Vector2.ZERO, Vector2(w, 0), Vector2(w, d), Vector2(0, d)], [Vector2(0, h), Vector2(w, h), Vector2(w, h - d), Vector2(0, h - d)],
			[Vector2.ZERO, Vector2(0, h), Vector2(d, h), Vector2(d, 0)], [Vector2(w, 0), Vector2(w, h), Vector2(w - d, h), Vector2(w - d, 0)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([c, c, o, o]))


## One weapon: orange while it fires, with an arc that fills while it reloads or spins up.
func _button(i: int) -> void:
	var g: Dictionary = _groups[i]
	var at := button_at(i)
	var r := sim.robots[0]
	var spec: Dictionary = Parts.ARMES[g.type]
	var on := _down(i) or _down(-1)
	draw_circle(at, BTN_R, Color(Ui.NAVY, 0.6) if not on else Ui.ORANGE, true, -1, true)
	var tex: Texture2D = _icons[g.type]
	var sz := Vector2(tex.get_size()) * (58.0 / maxf(tex.get_width(), tex.get_height()))
	draw_texture_rect(tex, Rect2(at - sz / 2, sz), false, Color.WHITE)
	draw_circle(at, BTN_R, Color(Ui.SOFT, 0.35), false, 4, true)
	var full := 0.0
	for x in g.of:
		var w := r.weapons[x]
		var f := 1.0
		if w.beam > 0.0:
			f = w.beam / float(spec.tenue)
		elif spec.has("lancement"):
			f = w.spin if w.spin > 0.0 else 1.0
		elif spec.rythme >= 0.7 or spec.genre == "rayon":
			f = 1.0 - clampf(w.cd / float(spec.get("repos", spec.rythme)), 0.0, 1.0)
		full = maxf(full, f)
	draw_arc(at, BTN_R, -PI / 2, -PI / 2 + maxf(0.02, TAU * full), 40, Ui.CYAN if full >= 1.0 else Ui.WHITE, 5, true)
	if g.of.size() > 1:
		draw_circle(at + Vector2(28, 28), 14, Ui.NAVY, true, -1, true)
		_text(at + Vector2(14, 34), "×%d" % g.of.size(), 16, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 28)


static func team_color(r: Sim.Robot) -> Color:
	return Ui.CYAN if r.id == 0 else Color("6aa8ff") if r.team == 0 else Color("ff5a3a")


## In the arena: the life of each robot over it, and arrows on the edge towards the ones out of sight.
func _tags() -> void:
	if arena == null or sim.over:
		return
	for r in sim.robots:
		if r.out:
			continue
		var top := Vector3(r.pos.x, r.top + 0.9, r.pos.y)
		var c := team_color(r)
		var at := arena.cam.unproject_position(top)
		var ground := arena.cam.unproject_position(Vector3(r.pos.x, 1.0, r.pos.y))
		if not arena.cam.is_position_behind(top) and Rect2(Vector2.ZERO, size).grow(20).has_point(ground):
			var w := 124.0 if r.id == 0 else 92.0
			var h := 14.0 if r.id == 0 else 10.0
			var box := Rect2(at.x - w / 2, at.y - h, w, h)
			draw_rect(box.grow(3), Color(Ui.NAVY, 0.9))
			draw_rect(Rect2(box.position, Vector2(w * _seen.get(r.id, 1.0), h)), Color.WHITE)
			draw_rect(Rect2(box.position, Vector2(w * r.life(), h)), Ui.GREEN if r.id == 0 else c)
			draw_string_outline(Ui.bold(), Vector2(at.x - 70, at.y - h - 7), names[r.id], HORIZONTAL_ALIGNMENT_CENTER, 140, 16, 6, Color(Ui.NAVY, 0.8))
			_text(Vector2(at.x - 70, at.y - h - 7), names[r.id], 16, Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 140)
			continue
		if r.id == arena.watched():
			continue
		var from := sim.robots[arena.watched()].pos
		var way := (r.pos - from).normalized()
		var mid := size / 2
		var box := size / 2 - Vector2(46, 46)
		var k := minf(box.x / maxf(absf(way.x), 0.001), box.y / maxf(absf(way.y), 0.001))
		var p := mid + way * k
		# not under the thumbs
		if p.x < 300 or p.x > size.x - 480:
			p.y = minf(p.y, size.y - (300 if p.x < 300 else 480))
		elif absf(p.x - size.x / 2) < 120:
			p.y = maxf(p.y, 165)
		var side := way.orthogonal()
		if r.team == 0:
			draw_colored_polygon(PackedVector2Array([p + way * 15, p - way * 8 + side * 12, p - way * 8 - side * 12]), Color(c, 0.8))
			continue
		draw_colored_polygon(PackedVector2Array([p + way * 24, p - way * 14 + side * 19, p - way * 14 - side * 19]), c)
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
