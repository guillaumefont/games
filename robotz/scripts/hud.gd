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


func start(s: Sim, a: String, b: String, first: bool) -> void:
	sim = s
	names = [a, b]
	help = first
	_seen = [{}, {}]
	_news.clear()
	hurt = 0.0
	tapped = false
	release()
	pause(false)


func _show_mute() -> void:
	_mute.text = "Son coupé" if Sfx.muted else "Son activé"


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


## One line under the clock.
func tell(text: String, good: bool) -> void:
	_news.push_front([text, good, 1.6])
	_news.resize(mini(_news.size(), 3))


func _stick_rest() -> Vector2:
	return Vector2(170, size.y - 165)


func _fire_at() -> Vector2:
	return Vector2(size.x - 160, size.y - 150)


func _input(e: InputEvent) -> void:
	if not visible or paused or sim == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			tapped = true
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
		hurt = maxf(0.0, hurt - dt * 2.2)
		for n in _news:
			n[2] -= dt
		_news = _news.filter(func(n): return n[2] > 0.0)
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
	if hurt > 0.02:
		_edges(Color(1.0, 0.18, 0.08, 0.5 * hurt))
	_pause.visible = not paused and not sim.over
	if sim.over and _big_t < 2.6:
		_result()
		return
	for i in 2:
		_robot(i)
	for i in _news.size():
		var a := minf(1.0, _news[i][2] * 3.0)
		var at := Vector2(0, 172 + i * 34)
		draw_string_outline(Ui.bold(), at, _news[i][0], HORIZONTAL_ALIGNMENT_CENTER, size.x, 27, 10, Color(Ui.NAVY, a))
		_text(at, _news[i][0], 27, Color(Ui.GREEN if _news[i][1] else Ui.ORANGE, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var left := ceili(Sim.TIME_LIMIT - sim.time)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Ui.NAVY, 0.88)
	box.set_corner_radius_all(14)
	draw_style_box(box, Rect2(size.x / 2 - 48, 14, 96, 54))
	_text(Vector2(size.x / 2 - 48, 53), str(left), 34, Ui.ORANGE if left <= 10 else Ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 96)
	if sim.over:
		_result()
		return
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
	_loads(f)
	if help and sim.time < 9.0:
		_tip(Vector2(_stick_rest().x, size.y - 292), "Glisse pour bouger")
		_tip(Vector2(f.x, size.y - 278), "Garde appuyé pour tirer")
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


## Around the fire button, one arc per weapon: it fills while the weapon reloads or spins up.
func _loads(at: Vector2) -> void:
	var r := sim.robots[0]
	var n := r.weapons.size()
	for i in n:
		var w := r.weapons[i]
		var spec: Dictionary = Parts.ARMES[w.type]
		var full := 1.0
		if w.beam > 0.0:
			full = w.beam / float(spec.tenue)
		elif spec.has("lancement"):
			full = w.spin
		elif spec.rythme >= 0.7 or spec.genre == "rayon":
			full = 1.0 - clampf(w.cd / float(spec.get("repos", spec.rythme)), 0.0, 1.0)
		var span := TAU / n - (0.12 if n > 1 else 0.0)
		var from := -PI / 2 + TAU * i / n + 0.06
		draw_arc(at, FIRE_R + 13, from, from + span, 24, Color(Ui.NAVY, 0.6), 9, true)
		if not r.parts[w.part].alive():
			continue
		draw_arc(at, FIRE_R + 13, from, from + maxf(0.02, span * full), 24, Ui.CYAN if full >= 1.0 or w.beam > 0.0 else Color(Ui.WHITE, 0.8), 6, true)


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
