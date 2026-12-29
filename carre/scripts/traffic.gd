class_name Traffic
extends Node3D
## Others on their way down, to look at: each follows one of the old lines on a run. Near the player they are
## kept off their line by nobody: they weave round (`_aside`), and never knock anyone over.

const MANY := 16
const SEEN := 380.0

class One:
	var node: MeshInstance3D
	var run: Dictionary
	var ends := PackedFloat32Array()      # m from the top at each point of the run
	var at := 0                           # the piece they are on
	var s := 0.0
	var pace := 8.0
	var lane := 0
	var away := 0.0                       # m aside, out of the player's way
	var yaw := 0.0
	var lean := 0.0

var _mountain: Mountain
var _all: Array[One] = []
var _runs := []                           # [run, m from the top]
var _rng := RandomNumberGenerator.new()
var _turn := 0
var cast := Cast.new()                    # their shadows, and after them those of the friends (`Roam`)


func setup(m: Mountain) -> void:
	_mountain = m
	_rng.seed = 21
	cast.setup(MANY + Roam.FRIENDS)
	add_child(cast)
	for p: Dictionary in m.info.pistes:
		var far := PackedFloat32Array([0.0])
		for i in p.line.size() - 1:
			far.append(far[-1] + Vector2(p.line[i][0], p.line[i][1]).distance_to(Vector2(p.line[i + 1][0], p.line[i + 1][1])))
		_runs.append([p, far])
	var paint := Resort._painted()
	paint.emission_enabled = true
	paint.emission = Color(0.05, 0.05, 0.06)
	for i in MANY:
		var o := One.new()
		o.node = MeshInstance3D.new()
		o.node.mesh = Crowd.person(i, true)
		o.node.material_override = paint
		o.node.visible = false
		add_child(o.node)
		o.lane = i % OldLines.ACROSS
		o.pace = _rng.randf_range(5.5, 12.0)
		_all.append(o)


## Puts one on a run near `p`, not in front of the player's nose.
func _send(o: One, p: Vector3) -> void:
	var r: Array = _runs[_rng.randi() % _runs.size()]
	for k in 5:
		var q: Array = _runs[_rng.randi() % _runs.size()]
		if _near(q, p) < _near(r, p):
			r = q
	o.run = r[0]
	o.ends = r[1]
	var i := 0
	var best := INF
	for k in range(0, o.run.line.size(), 3):
		var d := Vector2(o.run.line[k][0] - p.x, o.run.line[k][1] - p.z).length()
		if d < best:
			best = d
			i = k
	o.s = clampf(o.ends[i] + _rng.randf_range(-130, 240), 0.0, o.ends[-1] - 20.0)
	o.at = maxi(o.ends.bsearch(o.s) - 1, 0)
	o.away = 0.0


func _near(r: Array, p: Vector3) -> float:
	var best := INF
	for k in range(0, r[0].line.size(), 6):
		best = minf(best, Vector2(r[0].line[k][0] - p.x, r[0].line[k][1] - p.z).length_squared())
	return best


func tick(dt: float, me: Vector3) -> void:
	_turn = (_turn + 1) % MANY
	for i in MANY:
		var o := _all[i]
		if o.run.is_empty():
			if i == _turn:
				_send(o, me)
			continue
		o.s += o.pace * dt
		while o.at < o.ends.size() - 2 and o.ends[o.at + 1] < o.s:
			o.at += 1
		if o.s > o.ends[-1] - 12.0:
			o.run = {}
			o.node.visible = false
			cast.put(i, Vector3.ZERO, 0.0, 0.0)
			continue
		var a := Vector2(o.run.line[o.at][0], o.run.line[o.at][1])
		var b := Vector2(o.run.line[o.at + 1][0], o.run.line[o.at + 1][1])
		var on := (b - a).normalized()
		var side := on.orthogonal()
		var x := OldLines.round_(OldLines._aside(o.lane, o.s, o.run.half - 1.5, hash(o.run.name) % 97), o.s, o.run.clumps)
		var p := a + on * (o.s - o.ends[o.at]) + side * (x + o.away)
		var off := Vector2(me.x, me.z) - p
		if off.length_squared() > SEEN * SEEN:
			if i == _turn:
				o.run = {}
			o.node.visible = false
			cast.put(i, Vector3.ZERO, 0.0, 0.0)
			continue
		if off.length_squared() < 100.0:         # make room
			o.away -= signf(off.dot(side)) * 4.0 * dt
		else:
			o.away = move_toward(o.away, 0.0, dt)
		var x2 := OldLines.round_(OldLines._aside(o.lane, o.s + 1.5, o.run.half - 1.5, hash(o.run.name) % 97), o.s + 1.5, o.run.clumps)
		var way := on * 1.5 + side * (x2 - x)
		var yaw := atan2(way.x, way.y)
		var turn := wrapf(yaw - o.yaw, -PI, PI) / maxf(dt, 0.001)
		o.yaw = yaw
		o.lean = lerpf(o.lean, clampf(turn * o.pace * 0.09, -0.6, 0.6), 1.0 - exp(-6.0 * dt))
		var q := _mountain.quick(p.x, p.y)
		var up := Vector3(-q.x, 1.0, -q.z).normalized()
		var f := Vector3(way.x, 0, way.y)
		f = (f - up * f.dot(up)).normalized()
		var t := Basis(up.cross(f), up, f) * Basis(Vector3.BACK, -o.lean)
		o.node.transform = Transform3D(t, Vector3(p.x, _mountain.height(p.x, p.y) if off.length_squared() < 10000.0 else q.y, p.y))
		o.node.visible = true
		cast.put(i, o.node.position, o.yaw)
