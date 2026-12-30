class_name Jet
extends Node3D
## Flames of the flamethrower and sparks of the saw: a few plain meshes that are moved, never CPUParticles3D or MultiMesh.
## On Guillaume's phone a huge flat colour covered the fight (2026-12-30) and instanced drawing is the suspect.

const FLAME := [Color(1, 0.95, 0.6, 0.95), Color(1, 0.55, 0.12, 0.8), Color(0.75, 0.15, 0.05, 0.0)]
const SPARK := [Color(1, 1, 0.8), Color(1, 0.75, 0.2), Color(1, 0.4, 0.1, 0.0)]

static var _ball: SphereMesh

var emitting := false
var flame := true
var _bits := []        # {"node", "paint", "age": 0 to 1, or -1 while it waits, "way"}
var _wait := 0.0
var _turn := 0


static func make(fire: bool) -> Jet:
	var j := Jet.new()
	j.flame = fire
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 8
		_ball.rings = 4
	for i in 14 if fire else 6:
		var n := MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		n.mesh = _ball
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		j.add_child(n)
		j._bits.append({"node": n, "paint": m, "age": -1.0, "way": Vector3.ZERO})
	return j


func _process(dt: float) -> void:
	var life := 0.45 if flame else 0.3
	_wait -= dt
	for b in _bits:
		if b.age < 0.0:
			if not emitting or _wait > 0.0:
				continue
			_wait = life / _bits.size()
			_turn += 1
			var q := _turn * 2.4
			b.way = Vector3(sin(q) * 1.1, cos(q * 1.7) * 0.9, 10.5) if flame else Vector3(sin(q) * 3.5, 4.5 + 1.5 * cos(q * 1.3), 2.5 + 2.0 * sin(q * 0.7))
			b.age = 0.0
			b.node.visible = true
		else:
			b.age += dt / life
			if b.age >= 1.0:
				b.age = -1.0
				b.node.visible = false
				continue
		var t: float = b.age * life
		b.node.position = b.way * t + Vector3(0, (0.75 if flame else -7.0) * t * t, 0)
		b.node.scale = Vector3.ONE * ((0.17 + 0.4 * sin(PI * minf(1.0, b.age * 0.75 + 0.05))) if flame else 0.06)
		var c: Array = FLAME if flame else SPARK
		b.paint.albedo_color = c[0].lerp(c[1], b.age / 0.45) if b.age < 0.45 else c[1].lerp(c[2], (b.age - 0.45) / 0.55)
