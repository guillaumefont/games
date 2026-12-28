class_name Hud
extends Control
## Fight screen: joystick under the left thumb, fire button under the right one, health of both robots.

signal quit
signal said(sound: String)

const STICK_R := 92.0
const FIRE_R := 84.0

var sim: Sim
var move := Vector2.ZERO
var fire := false
var help := false
var names := ["", ""]
var paused := false
var _stick := -1
var _fire := -1
var _home := Vector2.ZERO
var _knob := Vector2.ZERO
var _seen := [{}, {}]            # shown health, eased towards the real one
var _pause: Button
var _menu: Control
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
	Ui.place(v, PRESET_CENTER, -180, -130, 180, 130)
	v.add_theme_constant_override("separation", 16)
	_menu.add_child(v)
	var t := Ui.label("Pause", 40, Ui.WHITE, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var go := Ui.button("Reprendre", 26, Ui.ORANGE, Color.WHITE)
	go.pressed.connect(func(): pause(false))
	var out := Ui.button("Retour au montage", 24)
	out.pressed.connect(func(): pause(false); quit.emit())
	for b in [go, out]:
		b.custom_minimum_size.y = 72
		v.add_child(b)


func start(s: Sim, a: String, b: String, first: bool) -> void:
	sim = s
	names = [a, b]
	help = first
	_seen = [{}, {}]
	release()
	pause(false)


func release() -> void:
	_stick = -1
	_fire = -1
	move = Vector2.ZERO
	fire = false


func pause(on: bool) -> void:
	paused = on
	_menu.visible = on
	_pause.visible = not on
	release()
	said.emit("clic")


func say(text: String, time := 1.0) -> void:
	_big = text
	_big_t = time


func _stick_rest() -> Vector2:
	return Vector2(170, size.y - 165)


func _fire_at() -> Vector2:
	return Vector2(size.x - 160, size.y - 150)


func _input(e: InputEvent) -> void:
	if not visible or paused or sim == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.y < 140 and absf(e.position.x - size.x / 2) < 80:
				return
			if e.position.x < size.x * 0.5 and _stick < 0:
				_stick = e.index
				_home = Vector2(maxf(e.position.x, STICK_R), minf(e.position.y, size.y - STICK_R * 0.6))
				_knob = e.position
				_steer()
			elif e.position.x >= size.x * 0.5 and _fire < 0:
				_fire = e.index
		elif e.index == _stick:
			_stick = -1
			move = Vector2.ZERO
		elif e.index == _fire:
			_fire = -1
	elif e is InputEventScreenDrag and e.index == _stick:
		_knob = e.position
		_steer()


func _steer() -> void:
	var d := _knob - _home
	# the base follows a thumb that slides too far, so turning back is immediate
	if d.length() > STICK_R * 1.35:
		_home = _knob - d.normalized() * STICK_R * 1.35
	d = (d / STICK_R).limit_length(1.0)
	move = Vector2.ZERO if d.length() < 0.12 else d


func _keys() -> Vector2:
	var k := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	return Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP)).limit_length(1.0)


func _process(dt: float) -> void:
	if not visible or sim == null:
		return
	var keys := _keys()
	if keys != Vector2.ZERO:
		move = keys
	elif _stick < 0:
		move = Vector2.ZERO
	fire = _fire >= 0 or Input.is_physical_key_pressed(KEY_SPACE)
	if not paused:
		_big_t = maxf(0.0, _big_t - dt)
	for i in 2:
		for k in ["tete", "corps", "bas"]:
			var v := _share(i, k)
			_seen[i][k] = move_toward(_seen[i].get(k, v), v, dt * 0.7)
	queue_redraw()


func _share(i: int, id: String) -> float:
	var a := 0.0
	var b := 0.0
	for p in sim.robots[i].parts:
		if p.id == id:
			a += p.hp
			b += p.max_hp
	return a / b


func _text(at: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(Ui.bold(), at, s, align, w, sz, c)


func _bar(r: Rect2, v: float, ghost: float, c: Color, flip: bool) -> void:
	draw_rect(r, Color(Ui.CARD))
	for q in [[ghost, Color.WHITE], [v, c]]:
		var w: float = r.size.x * q[0]
		draw_rect(Rect2(r.position + Vector2(r.size.x - w if flip else 0.0, 0), Vector2(w, r.size.y)), q[1])


func _draw() -> void:
	if sim == null:
		return
	for i in 2:
		_robot(i)
	var left := ceili(Sim.TIME_LIMIT - sim.time)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Ui.NAVY, 0.88)
	box.set_corner_radius_all(14)
	draw_style_box(box, Rect2(size.x / 2 - 48, 14, 96, 54))
	_text(Vector2(size.x / 2 - 48, 53), str(left), 34, Ui.ORANGE if left <= 10 else Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 96)
	# joystick
	var base := _home if _stick >= 0 else _stick_rest()
	draw_circle(base, STICK_R, Color(Ui.NAVY, 0.35), true, -1, true)
	draw_circle(base, STICK_R, Color(Ui.WHITE, 0.7), false, 4, true)
	draw_circle(base + move * STICK_R * 0.75, 40, Color(Ui.WHITE, 0.95), true, -1, true)
	# fire button
	var f := _fire_at()
	draw_circle(f, FIRE_R * (0.92 if fire else 1.0), Color(Ui.ORANGE, 1.0 if fire else 0.9), true, -1, true)
	draw_circle(f, FIRE_R * (0.92 if fire else 1.0), Color(1, 1, 1, 0.9), false, 4, true)
	_text(f + Vector2(-FIRE_R, 13), "TIR", 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, FIRE_R * 2)
	if help and sim.time < 9.0:
		_tip(Vector2(_stick_rest().x, size.y - 292), "Glisse pour bouger")
		_tip(Vector2(f.x, size.y - 270), "Garde appuyé pour tirer")
	if _big_t > 0.0:
		var a := minf(1.0, _big_t * 3.0)
		draw_string_outline(Ui.bold(), Vector2(0, size.y * 0.42), _big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 84, 18, Color(Ui.NAVY, a))
		_text(Vector2(0, size.y * 0.42), _big, 84, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _tip(c: Vector2, s: String) -> void:
	var w := Ui.bold().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 28
	var x := clampf(c.x - w / 2, 12, size.x - w - 12)
	var b := StyleBoxFlat.new()
	b.bg_color = Color(Ui.NAVY, 0.88)
	b.set_corner_radius_all(12)
	draw_style_box(b, Rect2(x, c.y - 28, w, 42))
	_text(Vector2(x + 14, c.y), s, 21, Ui.WHITE)


func _robot(i: int) -> void:
	var flip := i == 1
	var w := 372.0
	var x := size.x - w - 20 if flip else 20.0
	var b := StyleBoxFlat.new()
	b.bg_color = Color(Ui.NAVY, 0.88)
	b.set_corner_radius_all(16)
	draw_style_box(b, Rect2(x, 14, w, 128))
	var al := HORIZONTAL_ALIGNMENT_RIGHT if flip else HORIZONTAL_ALIGNMENT_LEFT
	_text(Vector2(x + 16, 40), names[i], 22, Ui.WHITE, al, w - 32)
	var rows := [["Tête", "tete"], ["Corps", "corps"], ["Bas", "bas"]]
	for n in 3:
		var y := 52.0 + n * 21
		var v := _share(i, rows[n][1])
		var c := Ui.GREEN if v > 0.5 else Color("ffc23d") if v > 0.25 else Ui.ORANGE
		_text(Vector2(x + w - 74 if flip else x + 16, y + 14), rows[n][0], 17, Ui.SOFT, al, 58)
		_bar(Rect2(x + 16 if flip else x + 80, y + 2, w - 96, 13), v, _seen[i].get(rows[n][1], v), c, flip)
	# one small bar per arm
	var arms := []
	for p in sim.robots[i].parts:
		if p.id == "bras":
			arms.append(p.hp / p.max_hp)
	_text(Vector2(x + w - 74 if flip else x + 16, 129), "Bras", 17, Ui.SOFT, al, 58)
	if arms.size() > 0:
		var aw: float = (w - 96 - 8.0 * (arms.size() - 1)) / arms.size()
		for n in arms.size():
			var c := Ui.GREEN if arms[n] > 0.5 else Color("ffc23d") if arms[n] > 0.25 else Ui.ORANGE
			_bar(Rect2((x + 16 if flip else x + 80) + n * (aw + 8), 117, aw, 13), arms[n], arms[n], c, flip)
