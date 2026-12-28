class_name Bowl
extends Node3D
## The bowl that goes from workshop to workshop: a base, a colour, bits, and kneading.

signal said(what: String)      # a sound to play
signal kneaded                 # just became perfectly mixed

const REACH := 1.34            # the marbling covers the slime from -REACH to REACH
const POUR := .9               # seconds a base takes to pour, and a colour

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
var _flow := -1.0              # what pours: seconds since it began, or -1
var _flow_is := ""
var _thread: MeshInstance3D
var _from := 0.0
var _bubbles := []             # [node, age]
var _now := 0.0


func _init() -> void:
	position = Vector3(Stage.X.bowl, .66, 0)
	soft.rise = .5
	add_child(marble)
	_thread = Looks.node(Stage._cylinder(1.3, .85, 1, 20), null)
	_thread.visible = false
	add_child(_thread)


func ready_to_knead() -> bool:
	return fill.base != null and fill.color != null


## Mixed enough to be used.
func usable() -> bool:
	return ready_to_knead() and mix >= .5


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
	_grow = 0
	fill.base = b
	fill.color = null
	mix = 0
	kept = false
	_was = Color(Looks.RAW[b])
	marble.clear()
	_build()
	_start("base", _was)


func pour_color(c: String) -> void:
	if fill.color == c:
		return
	_was = now_color()
	fill.color = c
	mix = 0
	kept = false
	marble.clear()
	_build()
	_start("color", Looks.mixed_color(fill.base, c))


func _start(what: String, c: Color) -> void:
	_flow = 0
	_flow_is = what
	_from = _now
	_thread.material_override = Looks.plain(c, .15)
	said.emit("pour")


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
	add_child(_bits[k])
	spread = 0
	_drop = .5
	_scatter()
	said.emit("sprinkle")


func _scatter() -> void:
	for k in _bits:
		Looks.scatter(_bits[k], "bowl", smoothstep(0.0, 1.0, spread))


## The finger went from a to b, points of the slime.
func knead(a: Vector3, b: Vector3) -> void:
	var v := Vector2(b.x - a.x, b.z - a.z) / REACH
	if v.length() < .001 or fill.base == null:
		return
	marble.stroke(Vector2(a.x, a.z) / REACH, v)
	if randf() < v.length() * 1.6:
		_bubble(b)
	mix_by(v.length() / 13)


func mix_by(d: float) -> void:
	if _bits and spread < 1:
		spread = minf(1, spread + d * 1.5)
		_scatter()
	if not ready_to_knead() or mix >= 1:
		return
	mix = minf(1, mix + d)
	_body.material_override.set_shader_parameter("mixed", mix)
	if mix == 1:
		kneaded.emit()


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
	scale = Vector3.ONE
	if _body:
		var g := smoothstep(0.0, 1.0, _grow)
		_body.scale = Vector3(.25 + .75 * g, .1 + .9 * g, .25 + .75 * g)
		_body.position.y = Shapes.FLOOR.bowl * (1 - _body.scale.y)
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


## A thread falls from above and coils on the slime.
func _pour(dt: float) -> void:
	if _flow < 0:
		return
	_flow += dt
	var u := minf(1, _flow / POUR)
	var a := _flow * 9
	var p := Vector2(cos(a), sin(a)) * (.05 + .42 * u if _flow_is == "color" else .1)
	var thick := (.07 if _flow_is == "color" else .2) * smoothstep(1.0, .85, u)
	var low := .3 if _flow_is == "color" else lerpf(-.4, .3, u)
	var high := 5.0
	var tip := lerpf(high, low, smoothstep(0.0, .16, u))   # it falls, then its end leaves the tap
	_thread.visible = u < 1
	_thread.scale = Vector3(thick, high - tip, thick)
	_thread.position = Vector3(p.x * REACH, (high + tip) / 2, p.y * REACH)
	if u > .16:
		if _flow_is == "color":
			marble.drop(p, .13 + .1 * u, _from)
			soft.shake(-.02)
		else:
			_grow = maxf(_grow, (u - .16) / .84)
			soft.shake(-.05)
	if u == 1:
		_flow = -1
		soft.bounce(1.4)
		said.emit("plop")


func pouring() -> bool:
	return _flow >= 0


func touch(from: Vector3, along: Vector3) -> Dictionary:
	if fill.base == null:
		return {}
	var inv := global_transform.affine_inverse()
	return Shapes.hit("bowl", inv * from, (inv.basis * along).normalized())
