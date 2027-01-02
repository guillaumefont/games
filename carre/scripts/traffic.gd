class_name Traffic
extends Node3D
## Others on their way down, to look at: each follows one of the old lines on a run. Near the player they are
## kept off their line by nobody: they weave round (`_aside`), and never knock anyone over.

const MANY := 20
const SEEN := 620.0                   # m: from further off nobody makes them out
const LEFT := 1250.0                  # and here they are somebody else's
const REST := 14.0                    # m before the end of a run where they come to a stop, by the lift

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
var groomers: Groomers


func setup(m: Mountain) -> void:
	_mountain = m
	_rng.seed = 21
	for p: Dictionary in m.info.pistes:
		if hard(p):
			continue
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
		o.node.layers |= Figure.LAYER    # their shadow
		add_child(o.node)
		o.lane = i % OldLines.ACROSS
		o.pace = _rng.randf_range(5.5, 12.0)
		_all.append(o)


## Nobody else rides where it is hard: slaloms, races, the wing's ramps, the blacks and the steepest reds (Guillaume,
## 2026-12-29: "remove skiers from hardcore slalom slopes").
static func hard(p: Dictionary) -> bool:
	return p.kind in ["wing", "cross", "slalom", "giant", "pitches"] or p.color == "black"


## Starts anew all round: only for when nobody is looking, before the first picture of a day.
func scatter(p: Vector3) -> void:
	for o in _all:
		o.run = {}
		o.node.visible = false
		for k in 12:
			if _send(o, p, null):
				break


## Puts one on a run near `p`, where the camera can't see it happen: people don't come out of thin air (Guillaume,
## 2026-12-29: "I don't want other skiers to appear randomly on the slopes").
func _send(o: One, p: Vector3, cam: Camera3D) -> bool:
	var r: Array = _runs[_rng.randi() % _runs.size()]
	for k in 5:
		var q: Array = _runs[_rng.randi() % _runs.size()]
		if _near(q, p) < _near(r, p):
			r = q
	var line: Array = r[0].line
	var best := INF
	var i := 0
	for k in range(0, line.size(), 3):
		var d := Vector2(line[k][0] - p.x, line[k][1] - p.z).length_squared()
		if d < best:
			best = d
			i = k
	var s := clampf(r[1][i] + _rng.randf_range(-200.0, 900.0), 0.0, r[1][-1] - 60.0)
	var at := maxi(r[1].bsearch(s) - 1, 0)
	var place: Vector2 = _spot(r, at, s, o.lane)[0]
	var off := place.distance_to(Vector2(p.x, p.z))
	if off > LEFT - 150.0 or off < 25.0 or cam and seen(_mountain.on(place.x, place.y), cam, 2.5):
		return false
	o.run = r[0]
	o.ends = r[1]
	o.s = s
	o.at = at
	o.away = 0.0
	return true


## Could anybody make out a skier who stands there? Not from very far, behind the camera or behind a hill. With more to
## `spare` also not in the next moment, when the camera has turned a little or come over the hill.
func seen(p: Vector3, cam: Camera3D, spare := 1.0) -> bool:
	var eye := cam.global_position
	var far := eye.distance_to(p)
	if far > SEEN + (spare - 1.0) * 30.0:
		return false
	if far < 60.0:
		return true
	if not cam.is_position_in_frustum(p) and not cam.is_position_in_frustum(p + (eye - p).normalized() * 12.0 + cam.global_basis.x * 8.0 * spare) \
			and not cam.is_position_in_frustum(p - cam.global_basis.x * 8.0 * spare):
		return false
	var head := p + Vector3(0, 2.2, 0)
	for k in range(1, 40):
		var q := head.lerp(eye, k / 40.0)
		if _mountain.quick(q.x, q.z).y > q.y + spare:
			return false
	return true


## The same for a place right by the camera: is it in the picture, or could it be in a moment?
func seen_close(p: Vector3, cam: Camera3D) -> bool:
	var to := p - cam.global_position
	var flat := Vector2(to.x, to.z)
	if flat.length() < 9.0:
		return true
	var on := -cam.global_basis.z
	return absf(flat.angle_to(Vector2(on.x, on.z))) < deg_to_rad(cam.fov * 0.5 * 0.62 + 22.0) and seen(p, cam)


## So many metres down a run and in a lane of it: the place, and the way of the run there, turning evenly from one point of its
## line to the next (or whoever rides at the edge jumps sideways at every corner).
func _spot(r: Array, at: int, s: float, lane: int) -> Array:
	var line: Array = r[0].line
	var pt := func(k: int) -> Vector2: return Vector2(line[clampi(k, 0, line.size() - 1)][0], line[clampi(k, 0, line.size() - 1)][1])
	var a: Vector2 = pt.call(at)
	var b: Vector2 = pt.call(at + 1)
	var t: float = (s - r[1][at]) / maxf(r[1][at + 1] - r[1][at], 0.01)
	var on: Vector2 = ((b - pt.call(at - 1)) as Vector2).normalized().lerp(((pt.call(at + 2) - a) as Vector2).normalized(), t).normalized()
	var x: float = OldLines.beside(lane, s, r[0].half - 1.5, hash(r[0].name) % 97, r[0].clumps)
	return [a.lerp(b, t) + on.orthogonal() * x, on]


func _near(r: Array, p: Vector3) -> float:
	var best := INF
	for k in range(0, r[0].line.size(), 6):
		best = minf(best, Vector2(r[0].line[k][0] - p.x, r[0].line[k][1] - p.z).length_squared())
	return best


## Where they all are.
func places() -> Array:
	return _all.filter(func(o: One) -> bool: return not o.run.is_empty()).map(func(o: One) -> Vector3: return o.node.position)


func tick(dt: float, me: Vector3, cam: Camera3D) -> void:
	_turn = (_turn + 1) % MANY
	var level := _mountain.level
	for i in MANY:
		var o := _all[i]
		if o.run.is_empty():
			if i == _turn:
				_send(o, me, cam)
			continue
		# at the foot of the run they stand and wait, each a little further from the end, till nobody looks
		var goal: float = o.ends[-1] - REST - (i % 5) * 2.5
		var going := minf(o.pace, maxf((goal - o.s) * 0.45, 0.0))
		o.s += going * dt
		while o.at < o.ends.size() - 2 and o.ends[o.at + 1] < o.s:
			o.at += 1
		var here := _spot([o.run, o.ends], o.at, o.s, o.lane)
		var side: Vector2 = here[1].orthogonal()
		var p: Vector2 = here[0] + side * o.away
		var off := Vector2(me.x, me.z) - p
		if i == _turn and (going < 0.3 or off.length_squared() > LEFT * LEFT) and not seen(o.node.position, cam, 2.5):
			o.run = {}
			o.node.visible = false
			continue
		if off.length_squared() < 100.0:         # make room
			o.away -= signf(off.dot(side)) * 4.0 * dt
		elif groomers and groomers.swerve(p + here[1] * 9.0, here[1]) != 0.0:
			o.away += groomers.swerve(p + here[1] * 9.0, here[1]) * 4.5 * dt
		else:
			o.away = move_toward(o.away, 0.0, dt)
		var next := mini(o.at + (1 if o.ends[o.at + 1] < o.s + 1.5 else 0), o.ends.size() - 2)
		var way: Vector2 = _spot([o.run, o.ends], next, o.s + 1.5, o.lane)[0] - here[0]
		var yaw := atan2(way.x, way.y)
		var turn := wrapf(yaw - o.yaw, -PI, PI) / maxf(dt, 0.001)
		o.yaw = yaw
		o.lean = lerpf(o.lean, clampf(turn * going * 0.09, -0.6, 0.6), 1.0 - exp(-6.0 * dt))
		var q := _mountain.quick(p.x, p.y)
		var over := _mountain.deck_over(p.x, p.y)
		if over and over[0].upper == o.run.name:           # on the bridge, not under it
			q = Vector3(0, _mountain.deck_at(p.x, p.y), 0)
			_mountain.level = q.y
		else:
			_mountain.level = Mountain.LOW
		var up := Vector3(-q.x, 1.0, -q.z).normalized()
		var f := Vector3(way.x, 0, way.y)
		f = (f - up * f.dot(up)).normalized()
		var t := Basis(up.cross(f), up, f) * Basis(Vector3.BACK, -o.lean)
		o.node.transform = Transform3D(t, Vector3(p.x, _mountain.height(p.x, p.y) if off.length_squared() < 10000.0 else q.y, p.y))
		o.node.visible = true
	_mountain.level = level
