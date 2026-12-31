class_name BigGate
extends MeshInstance3D
## The gate that comes next in a challenge, big enough to see from far: two broad posts outside its flags and a slim bar across, all of it
## in the gate's colour (Guillaume, 2026-12-30: "I liked the concept of a big gate"). It rises out of the snow, and stands until the camera is through.

const RISE := 0.35                    # s
const DARK := Color("23272e")
const WHITE := Color("f7f5f0")
const FACES := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.UP, Vector3.DOWN]

var low := 0.0                        # under the bar, over the highest snow of the way through
var _at := Vector2.ZERO
var _way := Vector2.ZERO
var _grown := 1.0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_meta("moves", true)
	var m := Resort._painted()
	m.emission_enabled = true
	m.emission_energy_multiplier = 0.38
	material_override = m


## `gate`: [x, z, and which way through it]; `half`: from its middle to its flags.
func stand(m: Mountain, gate: Array, half: float, color: Color) -> void:
	var slalom := half < 7.0
	_at = Vector2(gate[0], gate[1])
	_way = Vector2(gate[2], gate[3])
	var out := Vector2(-gate[3], gate[2])
	var reach := half + (2.65 if slalom else 3.5)
	var feet := []
	for s: float in [-1.0, 1.0]:
		var q := _at + out * s * reach
		feet.append(m.on(q.x, q.y))
	var highest := -INF
	var roof := INF
	for k in range(-6, 7):
		var q := _at + out * reach * k / 6.0
		var snow := m.height(q.x, q.y)
		highest = maxf(highest, snow)
		var deck := m.deck_at(q.x, q.y)
		if not is_nan(deck) and deck > snow + 2.5:        # below a bridge or in a tunnel
			roof = minf(roof, deck - 1.5)
	var level := minf(highest + (7.0 if slalom else 9.5), roof)
	low = level - 0.25 - highest
	var ground := minf(feet[0].y, feet[1].y) - 0.6
	position = Vector3(_at.x, ground, _at.y)
	var turn := Basis(Vector3(out.x, 0, out.y), Vector3.UP, Vector3(_way.x, 0, _way.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 2:
		var foot: Vector3 = feet[i] - position
		var tall := level + 0.25 - ground
		var part := func(from: float, to: float, wide: Vector2, paint: Color) -> void:
			_box(st, turn, Vector3(foot.x, (from + to) * 0.5, foot.z), Vector3(wide.x, to - from, wide.y), paint)
		var body := Vector2(0.85, 0.6) if slalom else Vector2(1.05, 0.7)
		part.call(foot.y - 0.6, foot.y + 0.35, body + Vector2(0.4, 0.4), DARK)
		part.call(foot.y + 0.35, lerpf(foot.y, tall, 0.70), body, color)
		part.call(lerpf(foot.y, tall, 0.70), lerpf(foot.y, tall, 0.80), body, WHITE)
		part.call(lerpf(foot.y, tall, 0.80), tall, body, color)
	_box(st, turn, Vector3(0, level - ground, 0), Vector3(reach * 2.0, 0.5, 0.45), color)
	mesh = st.commit()
	(material_override as StandardMaterial3D).emission = color
	visible = true
	_grown = 0.0
	tick(0.0)


func tick(dt: float) -> void:
	_grown = minf(_grown + dt / RISE, 1.0)
	scale.y = maxf(1.0 - pow(1.0 - _grown, 3.0), 0.01)


## How far beyond it somebody is, m.
func behind(p: Vector3) -> float:
	return (Vector2(p.x, p.z) - _at).dot(_way)


static func _box(st: SurfaceTool, turn: Basis, at: Vector3, size: Vector3, color: Color) -> void:
	st.set_color(color)
	for n: Vector3 in FACES:
		var u := Vector3(n.y, n.z, n.x)
		var v := n.cross(u)
		st.set_normal(turn * n)
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			st.add_vertex(at + turn * ((n + u * q.x + v * q.y) * size * 0.5))
