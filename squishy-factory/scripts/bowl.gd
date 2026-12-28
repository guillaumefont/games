class_name Bowl
extends Node3D
## The bowl that goes from workshop to workshop: a base, a colour, bits, and kneading.

signal said(what: String)      # a sound to play
signal kneaded                 # just became perfectly mixed

const REACH := 1.34            # the marbling covers the slime from -REACH to REACH
const POUR := {"base": 2.0, "color": 1.5}   # seconds of holding the finger down
const MARBLED := .35           # stirred enough by hand to be a fine marbling
const HIGH := 5.0
const STIRRED := .85           # this much of the bowl stirred is perfectly mixed

var soft := Soft.new(Shapes.FLOOR.bowl)
var fill := {"base": null, "color": null, "glitter": false, "beads": false}
var mix := 0.0
var spread := 0.0              # how far the bits went into the slime
var kept := false              # the player likes it marbled
var marble := Marble.new()
var _body: MeshInstance3D
var _bits := {}
var _was := Color.WHITE        # the slime's colour before the one being mixed in
var _grow := 0.0
var _drop := 0.0
var need := ""                 # what the finger must still pour: "base", "color" or ""
var poured := 0.0              # how much of it is in, 0 to 1
var open := false              # the finger holds the tap open
var _aim := Vector2.ZERO       # where it pours, the bowl is -1 to 1
var _last := Vector2.ZERO
var _tip := HIGH               # the two ends of the falling thread
var _tail := HIGH
var _thread: MeshInstance3D
var _coil: MeshInstance3D      # the rope it makes as it lands
var _heap := Vector2.ZERO      # where the first slime landed
var _melt := 0.0               # the last streaks go
var _bubbles := []             # [node, age]
var _now := 0.0
var _whisk: Node3D             # the mixer's, while it works


func _init() -> void:
	position = Vector3(0, .66, 0)
	soft.rise = .5
	add_child(marble)
	_thread = Looks.node(Stage._cylinder(1.3, .85, 1, 20), null)
	_thread.visible = false
	add_child(_thread)
	var rope := SurfaceTool.new()
	for k in 4:
		rope.append_from(Looks.arc(.2 - k * .045, .075), 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(.03 * (k % 2), k * .085, .03 * (k / 2))))
	_coil = Looks.node(rope.commit(), null)
	_coil.visible = false
	add_child(_coil)


func ready_to_knead() -> bool:
	return fill.base != null and fill.color != null and need == ""


## Mixed enough to be used.
func usable() -> bool:
	return ready_to_knead() and mix >= MARBLED


func mixed() -> bool:
	return ready_to_knead() and (mix >= 1 or kept)


func now_color() -> Color:
	if fill.base == null:
		return Color.WHITE
	return _was.lerp(Looks.mixed_color(fill.base, fill.color), smoothstep(0.0, 1.0, mix)) if fill.color else _was


func _build() -> void:
	if _body:
		soft.mats.erase(_body.material_override)
		_body.queue_free()
	var m := Looks.slime(soft, fill.base, _was, Looks.mixed_color(fill.base, fill.color) if fill.color else _was, mix)
	m.set_shader_parameter("marbled", 1.0)
	m.set_shader_parameter("ink", marble.texture())
	_body = Looks.node(Shapes.mesh("bowl"), m)
	add_child(_body)


func pour_base(b: String) -> void:
	if fill.base == b:
		return
	fill.base = b
	fill.color = null
	mix = 0
	kept = false
	_was = Color(Looks.RAW[b])
	marble.clear()
	_build()
	_heap = Vector2.ZERO
	_start("base", _was)


func pour_color(c: String) -> void:
	if fill.color == c or need == "base":
		return
	_was = now_color()
	fill.color = c
	mix = 0
	kept = false
	marble.clear()
	_build()
	_start("color", Looks.mixed_color(fill.base, c))


func _start(what: String, c: Color) -> void:
	need = what
	poured = 0
	open = false
	_melt = 0
	_tip = HIGH
	_tail = HIGH
	_thread.material_override = Looks.plain(c, .15)
	_coil.material_override = Looks.plain(c, .15)
	said.emit("tap")


## The finger holds the tap open over a place of the bowl (where the ray meets the slime's height).
func pour_at(from: Vector3, along: Vector3) -> void:
	var p := from + along * ((global_position.y - from.y) / along.y) - global_position
	_aim = (Vector2(p.x, p.z) / REACH).limit_length(.72)
	if not open:
		open = true
		_last = _aim
		_tip = HIGH
		_tail = HIGH
		if poured == 0:
			_heap = _aim


func stop_pouring() -> void:
	open = false


## Everything at once (tests and pictures).
func pour_all() -> void:
	open = true
	_tip = -1
	while need:
		_pour(.05)


func toggle_bits(k: String) -> void:
	if fill[k]:
		soft.mats.erase(_bits[k].material_override)
		_bits[k].queue_free()
		_bits.erase(k)
		fill[k] = false
		said.emit("tap")
		return
	fill[k] = true
	_bits[k] = Looks.bits(soft, k)
	Looks.scatter(_bits[k], "bowl")
	add_child(_bits[k])
	spread = 0
	_drop = .5
	_gather()
	said.emit("sprinkle")


func _gather() -> void:
	for k in _bits:
		_bits[k].material_override.set_shader_parameter("gather", 1 - smoothstep(0.0, 1.0, spread))


## The finger went from a to b, points of the slime.
func knead(a: Vector3, b: Vector3) -> void:
	var v := Vector2(b.x - a.x, b.z - a.z) / REACH
	if v.length() < .001 or fill.base == null:
		return
	marble.stroke(Vector2(a.x, a.z) / REACH, v)
	if randf() < v.length() * 1.6:
		_bubble(b)
	if _bits and spread < 1:
		spread = minf(1, spread + v.length() / 11)
		_gather()
	if ready_to_knead() and mix < 1:
		mix = minf(1, maxf(mix, marble.stir(Vector2(a.x, a.z) / REACH, v) / STIRRED))
		if mix == 1:
			kneaded.emit()


## The whisk goes round and drags the colour along.
func machine(dt: float) -> void:
	if _whisk == null:
		_whisk = Node3D.new()
		var steel := Looks.plain(Color("dfe3ee"), .2)
		_whisk.add_child(Looks.node(Stage._cylinder(.1, .1, 5, 16), steel, Vector3(0, 3.4, 0), true))
		for i in 4:
			var o := Looks.node(Looks.arc(.42, .035), steel, Vector3(0, .5, 0), true)
			o.rotation.y = i * PI / 4
			o.scale.y = 1.25
			_whisk.add_child(o)
		add_child(_whisk)
	var was := Vector2(cos(_now * 3), sin(_now * 3)) * (.45 + .3 * sin(_now * .9))
	var next := _now + dt
	var to := Vector2(cos(next * 3), sin(next * 3)) * (.45 + .3 * sin(next * .9))
	marble.stroke(was, to - was)
	_whisk.position = Vector3(to.x * REACH, 0, to.y * REACH)
	_whisk.rotation.y = _now * 14


## The mixer's work: even all over. Marbling is only made by hand (Guillaume, 2026-12-28).
func machine_mixed() -> void:
	if _whisk:
		_whisk.queue_free()
		_whisk = null
	mix = 1
	kept = false


## A bubble of air comes up beside the finger, and pops.
func _bubble(at: Vector3) -> void:
	if _bubbles.size() > 6:
		return
	var m := Looks.plain(now_color().lerp(Color.WHITE, .35), .05, .75)
	var o := Looks.node(Looks.sphere(1, 18, 12), m, at + Vector3(randf_range(-.25, .25), -.01, randf_range(-.25, .25)))
	o.scale = Vector3.ONE * .001
	o.set_meta("size", randf_range(.05, .11))
	add_child(o)
	_bubbles.append([o, 0.0])


func update(dt: float) -> void:
	_now += dt
	soft.update(dt)
	_pour(dt)
	if mix >= 1 and _melt < 1 and _body:
		_melt = minf(1, _melt + dt / .8)
		_body.material_override.set_shader_parameter("mixed", _melt)
	scale = Vector3.ONE
	if _body:
		_grow = lerpf(_grow, poured if need == "base" else 1.0, 1 - exp(-dt * 9))
		var g := sqrt(_grow)
		_body.visible = _grow > .01
		_body.scale = Vector3(.25 + .75 * g, .1 + .9 * g, .25 + .75 * g)
		_body.position = Vector3(_heap.x * (1 - g), Shapes.FLOOR.bowl * (1 - _body.scale.y), _heap.y * (1 - g))
	if _drop > 0:
		_drop -= dt
		for k in _bits:
			_bits[k].position.y = pow(maxf(0, _drop), 2) * 6
	for b in _bubbles.duplicate():
		b[1] += dt
		var size: float = b[0].get_meta("size")
		b[0].scale = Vector3(1, .75, 1) * maxf(.001, size * smoothstep(0.0, .35, b[1]))
		if b[1] > .8:
			b[0].queue_free()
			_bubbles.erase(b)
			said.emit("bubble")
	if marble.step() and _body:
		_body.material_override.set_shader_parameter("ink", marble.texture())


## A thread falls from above under the finger and coils on the slime.
func _pour(dt: float) -> void:
	var color := need == "color"
	var low := .3 if color else lerpf(-.4, .32, sqrt(_grow))
	low -= .22 * _aim.length_squared()
	_tip = maxf(low, _tip - dt * 26) if open or _tip < HIGH else HIGH
	if not open:
		_tail = maxf(low, _tail - dt * 26)
	var flows := need != "" and open and _tip <= low
	_thread.visible = _tail > _tip + .02
	_coil.visible = flows
	var thick := (.06 if color else .13) * (1 + .12 * sin(_now * 21))
	var round_ := Vector2(cos(_now * 11), sin(_now * 11)) * (.02 if color else .07)
	_thread.scale = Vector3(thick, maxf(.01, _tail - _tip), thick)
	_thread.position = Vector3((_aim.x + round_.x) * REACH, (_tail + _tip) / 2, (_aim.y + round_.y) * REACH)
	_coil.position = Vector3(_aim.x * REACH, low - .05, _aim.y * REACH)
	_coil.scale = Vector3.ONE * (.45 if color else 1.0 + .12 * sin(_now * 9))
	_coil.rotation.y = -_now * 11
	if not flows:
		return
	poured = minf(1, poured + dt / POUR[need])
	if color:
		for k in 3:
			marble.drop(_last.lerp(_aim, (k + 1) / 3.0), .1, _now * 3)
		_last = _aim
		soft.shake(-.02)
	else:
		soft.shake(-.05)
	if poured == 1:
		need = ""
		open = false
		soft.bounce(1.4)
		said.emit("plop")


func pouring() -> bool:
	return need != ""


func touch(from: Vector3, along: Vector3) -> Dictionary:
	if fill.base == null or need:
		return {}
	var inv := global_transform.affine_inverse()
	return Shapes.hit("bowl", inv * from, (inv.basis * along).normalized())
