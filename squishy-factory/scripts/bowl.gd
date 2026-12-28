class_name Bowl
extends Node3D
## The bowl: a base, a colour, bits, then knead.

signal said(what: String)      # a sound to play
signal kneaded                 # just became perfectly mixed

var soft := Soft.new(Shapes.FLOOR.bowl)
var fill := {"base": null, "color": null, "glitter": false, "beads": false}
var mix := 0.0
var _body: MeshInstance3D
var _bits := {}
var _grow := 0.0
var _drop := 0.0
var _twist := 0.0


func _init() -> void:
	position = Vector3(Stage.X.bowl, .66, 0)
	soft.rise = .5


func ready_to_knead() -> bool:
	return fill.base != null and fill.color != null


func _build() -> void:
	if _body:
		soft.mats.erase(_body.material_override)
		_body.queue_free()
	var raw := Color(Looks.RAW[fill.base])
	_body = Looks.node(Shapes.mesh("bowl"), Looks.slime(soft, fill.base, raw, Looks.mixed_color(fill.base, fill.color) if fill.color else raw, mix))
	_body.material_override.set_shader_parameter("twist", _twist)
	add_child(_body)


func pour_base(b: String) -> void:
	if fill.base == null:
		_grow = 0
	fill.base = b
	mix = minf(mix, .3)
	_build()
	soft.bounce(2)
	said.emit("plop")


func pour_color(c: String) -> void:
	fill.color = c
	mix = minf(mix, .15)
	_build()
	soft.bounce(1.6)
	said.emit("plop")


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
	mix = minf(mix, .3)
	_drop = .5
	_spread()
	said.emit("sprinkle")


func _spread() -> void:
	for k in _bits:
		Looks.scatter(_bits[k], "bowl", smoothstep(.1, 1.0, mix))


func knead(d: float) -> void:
	if not ready_to_knead():
		return
	var was := mix
	mix = minf(1, mix + d)
	_twist += d * 5
	_body.material_override.set_shader_parameter("twist", _twist)
	_body.material_override.set_shader_parameter("mixed", mix)
	if was < 1:
		_spread()
		if mix == 1:
			kneaded.emit()


func update(dt: float) -> void:
	_grow = minf(1, _grow + dt * 3.5)
	soft.update(dt)
	scale = Vector3.ONE * (.2 + .8 * smoothstep(0.0, 1.0, _grow) if fill.base else 1.0)
	if _drop > 0:
		_drop -= dt
		for k in _bits:
			_bits[k].position.y = pow(maxf(0, _drop), 2) * 6


func touch(from: Vector3, along: Vector3) -> Dictionary:
	if fill.base == null:
		return {}
	var inv := global_transform.affine_inverse()
	return Shapes.hit("bowl", inv * from, (inv.basis * along).normalized())
