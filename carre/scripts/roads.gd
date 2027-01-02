class_name Roads
extends Node3D
## The roads that wind up from the valley, and what drives on them (Guillaume, 2026-12-29: "slopes crossing roads"). `bake.road` finds
## the way, cuts the bench and says where it meets a run: straight across it (1), or in a tunnel under it (2). `paint.py` draws the
## tarmac on the snow. Cars wait at a crossing as long as anybody is about to ride over it.

const HALF := 3.4
const LANE := 1.65                    # m right of the middle
const PACE := 11.0
const CARS := 14
const NEAR := 26.0                    # m before a crossing where a car has to stop for a rider ...
const WATCH := 95.0                   # ... who is this near it
const PAINTS := [Color("c8372d"), Color("e8eaec"), Color("2d5fa8"), Color("2a2d33"), Color("d9a321"), Color("6f8f7a"), Color("9aa3ad")]
const GLASS := Color("20282f")
const STONE := Color("8d8a86")

class Car:
	var node: MeshInstance3D
	var road := 0
	var s := 0.0
	var way := 1.0
	var pace := 0.0
	var top := PACE
	var long := 4.4
	var rest := 0.0

var mountain: Mountain
var cars: Array[Car] = []
var crossings := []                   # [road, from, to (m along), place]
var _lines := []                      # of each road: [points, kinds, its length]
const STEP := 3.0
var _races := []
var _shut := {}                       # crossings nobody drives over as long as a challenge goes over them


## Cars, the bus and the snowplough wait before every crossing on the way of a challenge until it is over.
func clear_for(races: Array) -> void:
	if races == _races:
		return
	_races = races
	_shut.clear()
	for c: Challenges.One in races:
		for x: Array in crossings:
			if Groomers._near(c.line, Vector2(x[3].x, x[3].z), maxf(c.half, 8.0) + 12.0):
				_shut[x] = true


func setup(m: Mountain) -> void:
	mountain = m
	var st := SurfaceTool.new()
	var stakes := []
	for r: Dictionary in m.info.get("roads", []):
		var pts := PackedVector3Array()
		var kinds := PackedByteArray()
		for q: Array in r.line:
			pts.append(Vector3(q[0], q[2], q[1]))
			kinds.append(int(q[3]))
		var k := _lines.size()
		_lines.append([pts, kinds, (pts.size() - 1) * STEP])
		var i := 0
		while i < pts.size():
			if kinds[i] == 0:
				if i % 8 == 4:
					for s: float in [-1.0, 1.0]:
						var p := pts[i] + _side(k, i) * s * (HALF + 1.0)
						if m.ground(p.x, p.z).b < 0.3:
							stakes.append([p.x, p.z])
				i += 1
				continue
			var j := i
			while j + 1 < pts.size() and kinds[j + 1] == kinds[i]:
				j += 1
			if kinds[i] == 1:
				crossings.append([k, i * STEP, j * STEP, pts[(i + j) / 2]])
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var mid := pts[(i + j) / 2]
			for e: Array in [[i, -1], [j, 1]]:
				if kinds[i] == 1:
					_barrier(st, k, clampi(e[0] + e[1] * 2, 1, pts.size() - 2), float(e[1]), mid)
				else:
					_portal(st, k, clampi(e[0], 1, pts.size() - 2), float(e[1]), mid)
			_add(st.commit(), mid, 900.0, true)
			i = j + 1
		_parked(k, 0)
		_parked(k, pts.size() - 1)
	var n := 0
	for l: Array in m.info.get("streets", []):   # and some left along the streets of the village
		for i in range(6, l.size() - 4, 7):
			n += 1
			var d := Vector2(l[i + 1][0] - l[i - 1][0], l[i + 1][1] - l[i - 1][1]).normalized() * (1.0 if n % 3 else -1.0)
			_leave(Vector2(l[i][0], l[i][1]) + Vector2(-d.y, d.x) * (HALF + 0.2), d, n)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)           # stakes along both sides, for whoever ploughs it: by the block, only those nearby
	Resort.box(st, Vector3(0, 0.8, 0), Vector3(0.09, 2.2, 0.09), Color("e8702a"))
	Resort.box(st, Vector3(0, 1.6, 0), Vector3(0.10, 0.3, 0.10), Color.WHITE)
	var stake := st.commit()
	var blocks := {}
	for q: Array in stakes:
		blocks.get_or_add(Vector2i((Vector2(q[0], q[1]) / 200.0).floor()), []).append(m.on(q[0], q[1]))
	for block: Vector2i in blocks:
		var there: Array = blocks[block]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = stake
		mm.instance_count = there.size()
		var mi := MultiMeshInstance3D.new()
		mi.position = there[there.size() / 2]
		for i in there.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, there[i] - mi.position))
		mi.multimesh = mm
		mi.material_override = Picnics.paint()
		mi.visibility_range_end = 480.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	if _lines.is_empty():
		return
	var whole := 0.0
	for l: Array in _lines:
		whole += l[2]
	for i in CARS:                               # spread over all of them, as many each way
		var c := Car.new()
		var at := (i + 0.5) * whole / CARS
		while at > _lines[c.road][2]:
			at -= _lines[c.road][2]
			c.road += 1
		c.s = at
		c.way = 1.0 if i % 2 else -1.0
		var kind := 2 if i % 7 == 3 else (1 if i % 5 == 1 else 0)
		c.long = [4.4, 5.6, 10.5][kind]
		c.top = PACE * [1.0, 0.75, 0.85][kind] * (0.92 + 0.05 * (i % 4))
		c.node = _add([_car, _plough, _bus][kind].call(i), Vector3.ZERO, 1300.0, false)
		cars.append(c)
		_place(c, 1.0)


func _add(mesh: Mesh, at: Vector3, far: float, built: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Picnics.paint()
	mi.position = at
	mi.visibility_range_end = far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if built:
		mi.add_to_group("built")
	add_child(mi)
	return mi


## Across the road at a point of it, to the right of who drives up its line.
func _side(k: int, i: int) -> Vector3:
	var p: PackedVector3Array = _lines[k][0]
	var d := p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]
	return Vector3(-d.z, 0, d.x).normalized()


func _at(k: int, s: float) -> Vector3:
	var p: PackedVector3Array = _lines[k][0]
	var i := clampi(int(s / STEP), 0, p.size() - 2)
	return p[i].lerp(p[i + 1], clampf(s / STEP - i, 0.0, 1.0))


## Under a run, where nobody sees them.
func _hid(k: int, s: float) -> bool:
	return _lines[k][1][clampi(roundi(s / STEP), 0, _lines[k][1].size() - 1)] == 2


## `near`: whoever may be about to cross.
func tick(dt: float, me: Vector3, others: Array, cam: Camera3D) -> void:
	for c in cars:
		if c.node.position.distance_squared_to(cam.global_position) > 1900.0 * 1900.0:      # far off they just go on
			c.s += c.way * c.top * dt
			_turn_back(c)
			_place(c, dt)
			continue
		var want := c.top
		var ahead := _at(c.road, clampf(c.s + c.way * 16.0, 0.0, _lines[c.road][2])) - _at(c.road, c.s)      # slower round a bend
		var on := _at(c.road, clampf(c.s + c.way * 32.0, 0.0, _lines[c.road][2])) - _at(c.road, clampf(c.s + c.way * 16.0, 0.0, _lines[c.road][2]))
		want *= lerpf(0.45, 1.0, clampf(ahead.normalized().dot(on.normalized()), 0.0, 1.0))
		for x: Array in crossings:
			if x[0] != c.road:
				continue
			var gap: float = ((x[1] - 4.0) - c.s if c.way > 0.0 else c.s - (x[2] + 4.0)) - c.long * 0.5
			if gap > -1.0 and gap < NEAR and (_shut.has(x) or _coming(me, x[3]) or others.any(func(o: Vector3) -> bool: return _coming(o, x[3]))):
				want = minf(want, maxf(gap - 0.5, 0.0) * 0.7)
		for o in cars:
			if o != c and o.road == c.road and o.way == c.way:
				var gap := (o.s - c.s) * c.way - (o.long + c.long) * 0.5
				if gap > -4.0 and gap < 16.0:
					want = minf(want, maxf(gap - 2.0, 0.0) * 0.8)
		var off := me - c.node.position
		if off.length_squared() < 625.0 and off.normalized().dot(c.node.basis.z) > 0.6 and absf(off.y) < 4.0:
			want = 0.0
		c.pace = move_toward(c.pace, want, (7.0 if want < c.pace else 2.6) * dt)
		c.s += c.way * c.pace * dt
		_turn_back(c)
		_place(c, dt)


func _coming(p: Vector3, x: Vector3) -> bool:
	return p.distance_squared_to(x) < WATCH * WATCH and p.y > x.y - 6.0


func _turn_back(c: Car) -> void:
	if c.s < 0.0 or c.s > _lines[c.road][2]:
		c.way = -c.way
		c.s = clampf(c.s, 0.0, _lines[c.road][2])


func _place(c: Car, dt: float) -> void:
	var a := _at(c.road, clampf(c.s - c.way * c.long * 0.32, 0.0, _lines[c.road][2] - 0.1))
	var b := _at(c.road, clampf(c.s + c.way * c.long * 0.32, 0.1, _lines[c.road][2]))
	var f := b - a
	if f.length_squared() < 0.01:
		return
	var right := Vector3(-f.z, 0, f.x).normalized()
	c.node.visible = not _hid(c.road, c.s)
	if not c.node.visible:
		c.node.position = (a + b) * 0.5
		return
	a += right * LANE
	b += right * LANE
	a.y = mountain.quick(a.x, a.z).y
	b.y = mountain.quick(b.x, b.z).y
	f = (b - a).normalized()
	right = f.cross(Vector3.UP).normalized()
	var to := Basis(-right, right.cross(f), f)
	var near := c.node.basis.z.dot(f) > 0.2
	c.node.basis = c.node.basis.slerp(to, 1.0 - exp(-7.0 * dt)).orthonormalized() if near else to
	c.node.position = (a + b) * 0.5


## Has the rider run into one of them?
func hit(p: Vector3) -> Vector3:
	for c in cars:
		if c.node.visible and c.node.position.distance_squared_to(p) < 60.0:
			var q := c.node.global_transform.affine_inverse() * p
			if absf(q.x) < 1.5 and absf(q.z) < c.long * 0.5 + 0.6 and q.y < 1.9 and q.y > -2.0:
				return c.node.position
	return Vector3.INF


## Red and white, up as long as nothing comes; a lamp; and a sign for whoever skis.
func _barrier(st: SurfaceTool, k: int, i: int, out: float, mid: Vector3) -> void:
	var p: Vector3 = _lines[k][0][i]
	var side := _side(k, i)
	var way := side.cross(Vector3.UP) * out
	for s: float in [-1.0, 1.0]:
		var at := p + side * s * (HALF + 0.9)
		at.y = mountain.height(at.x, at.z)
		var t := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at - mid)
		Resort.box(st, Vector3(0, 0.5, 0), Vector3(0.5, 1.3, 0.5), Color("e9edf2"), t)
		if s > 0.0:
			for n in 6:
				Resort.box(st, Vector3(0, 1.3 + n * 0.75, 0), Vector3(0.12, 0.75, 0.12), Color("d23a2e") if n % 2 == 0 else Color.WHITE, t * Transform3D(Basis(Vector3.BACK, 0.10), Vector3.ZERO))
		else:
			Resort.box(st, Vector3(0, 1.7, 0), Vector3(0.1, 2.0, 0.1), Color("59636e"), t)
			for x: float in [-0.3, 0.3]:
				Resort.box(st, Vector3(x, 2.5, 0), Vector3(0.34, 0.34, 0.2), Color("ffb52e"), t)
			Resort.box(st, Vector3(0, 3.0, 0), Vector3(1.2, 0.55, 0.08), Color("f2c230"), t)
			Resort.box(st, Vector3(0, 3.0, 0.05), Vector3(0.8, 0.12, 0.02), Color("22272e"), t)


## Where the road goes in under a run: a wall of stone, and the dark behind it.
func _portal(st: SurfaceTool, k: int, i: int, out: float, mid: Vector3) -> void:
	var p: Vector3 = _lines[k][0][i]
	var side := _side(k, i)
	var way := side.cross(Vector3.UP) * out
	p += way * 1.6 * (1.0 if way.dot(p - _lines[k][0][clampi(i - int(out) * 2, 0, _lines[k][0].size() - 1)]) > 0.0 else -1.0)
	var t := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), p - mid)
	Resort.box(st, Vector3(-4.9, 2.6, 0), Vector3(2.4, 8.4, 0.9), STONE, t)
	Resort.box(st, Vector3(4.9, 2.6, 0), Vector3(2.4, 8.4, 0.9), STONE, t)
	Resort.box(st, Vector3(0, 6.0, 0), Vector3(12.2, 1.8, 0.95), STONE.lightened(0.08), t)
	Resort.box(st, Vector3(0, 7.05, 0), Vector3(12.6, 0.35, 1.3), Color(0.94, 0.96, 1.0), t)
	Resort.box(st, Vector3(0, 2.4, -0.25), Vector3(7.6, 5.6, 0.1), Color("14171b"), t)
	Resort.box(st, Vector3(0, 5.25, 0.5), Vector3(1.6, 0.3, 0.1), Color("fff0c4"), t)


## A few cars left at the end of a road.
func _parked(k: int, i: int) -> void:
	var p: PackedVector3Array = _lines[k][0]
	var end := p[i]
	if not mountain.inside(end.x, end.z, 60.0):
		return
	for n in 4:
		var j := absi(i - 3 - n * 2)
		if j >= p.size():
			return
		var side := _side(k, j)
		var q := p[j] + side * (HALF + 1.7) * (1.0 if n % 2 else -1.0)
		if mountain.normal(q.x, q.z).y < 0.93 or mountain.stands(q.x, q.z, 3.0) != Vector3.INF or mountain.ground(q.x, q.z).b > 0.3:
			continue
		var f := side.cross(Vector3.UP)
		_leave(Vector2(q.x, q.z), Vector2(f.x, f.z), n * 3 + k + 1)


func _leave(q: Vector2, f: Vector2, n: int) -> void:
	if mountain.stands(q.x, q.y, 2.0) != Vector3.INF:
		return
	var mi := _add(_car(n), mountain.on(q.x, q.y), 700.0, true)
	mi.basis = Basis(Vector3.UP, atan2(f.x, f.y))
	mountain.block(q.x, q.y, 1001.6)


# --- what drives: +z is ahead

func _wheels(st: SurfaceTool, x: float, z: Array, r: float) -> void:
	for a: float in z:
		for s: float in [-1.0, 1.0]:
			Resort.box(st, Vector3(s * x, r, a), Vector3(0.24, r * 2.0, r * 1.5), Color("191b1e"))
			Resort.box(st, Vector3(s * x, r, a), Vector3(0.24, r * 1.5, r * 2.0), Color("191b1e"))
			Resort.box(st, Vector3(s * (x + 0.02), r, a), Vector3(0.22, r * 0.75, r * 0.75), Color("6f767e"))


func _car(n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Color = PAINTS[n % PAINTS.size()]
	Resort.box(st, Vector3(0, 0.62, 0), Vector3(1.8, 0.55, 4.3), c)
	Resort.box(st, Vector3(0, 0.95, 0.1), Vector3(1.7, 0.2, 4.0), c.lightened(0.06))
	Resort.box(st, Vector3(0, 1.28, -0.35), Vector3(1.55, 0.52, 2.5), GLASS)
	Resort.box(st, Vector3(0, 1.57, -0.4), Vector3(1.5, 0.10, 2.3), c)
	Resort.box(st, Vector3(0, 1.30, -0.35), Vector3(1.57, 0.5, 0.12), c)
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(s * 0.65, 0.74, 2.15), Vector3(0.36, 0.2, 0.08), Color("fff6d8"))
		Resort.box(st, Vector3(s * 0.7, 0.78, -2.15), Vector3(0.3, 0.2, 0.08), Color("c3271f"))
	if n % 2:                                    # skis on the roof
		for x in 4:
			Resort.box(st, Vector3(-0.45 + 0.3 * x, 1.74, -0.3), Vector3(0.10, 0.05, 1.8), Crowd.COATS[(n + x) % Crowd.COATS.size()])
	elif n % 3 == 0:
		Resort.box(st, Vector3(0, 1.80, -0.4), Vector3(0.9, 0.34, 1.9), Color("2a2d33"))
	else:
		Resort.box(st, Vector3(0, 1.66, -0.4), Vector3(1.4, 0.12, 2.1), Color(0.94, 0.96, 1.0))
	_wheels(st, 0.82, [1.35, -1.3], 0.33)
	Resort.box(st, Vector3(0, 0.30, 0), Vector3(1.6, 0.2, 4.0), Color("15171a"))
	return st.commit()


func _bus(_n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Resort.box(st, Vector3(0, 0.95, 0), Vector3(2.4, 1.1, 10.4), Color("e8eaec"))
	Resort.box(st, Vector3(0, 0.75, 0), Vector3(2.44, 0.4, 10.44), Color("2d7fc8"))
	Resort.box(st, Vector3(0, 2.0, 0), Vector3(2.34, 1.1, 10.3), GLASS)
	for z in 6:
		Resort.box(st, Vector3(0, 2.0, -4.6 + z * 1.8), Vector3(2.38, 1.1, 0.14), Color("e8eaec"))
	Resort.box(st, Vector3(0, 2.68, 0), Vector3(2.4, 0.3, 10.4), Color("e8eaec"))
	Resort.box(st, Vector3(0, 2.88, 0), Vector3(2.2, 0.12, 10.0), Color(0.94, 0.96, 1.0))
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(s * 0.85, 0.8, 5.2), Vector3(0.4, 0.24, 0.08), Color("fff6d8"))
		Resort.box(st, Vector3(s * 0.95, 0.9, -5.2), Vector3(0.25, 0.4, 0.08), Color("c3271f"))
	_wheels(st, 1.08, [3.4, -2.9], 0.48)
	return st.commit()


func _plough(_n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color("ef7d1a")
	Resort.box(st, Vector3(0, 0.8, 0), Vector3(2.1, 0.5, 5.2), Color("2a2d33"))
	Resort.box(st, Vector3(0, 1.7, 1.5), Vector3(2.2, 1.6, 1.8), c)
	Resort.box(st, Vector3(0, 2.05, 1.6), Vector3(2.24, 0.7, 1.7), GLASS)
	Resort.box(st, Vector3(0, 2.62, 1.5), Vector3(0.5, 0.22, 0.3), Color("ffb52e"))
	Resort.box(st, Vector3(0, 1.6, -1.0), Vector3(2.2, 1.2, 3.0), c.darkened(0.08))
	Resort.box(st, Vector3(0, 2.25, -1.0), Vector3(1.9, 0.2, 2.7), Color("8d7f6a"))
	var blade := Transform3D(Basis(Vector3.UP, 0.35), Vector3(0, 0, 3.2))
	Resort.box(st, Vector3(0, 0.65, 0), Vector3(3.2, 1.1, 0.18), c, blade)
	Resort.box(st, Vector3(0, 0.16, 0.05), Vector3(3.2, 0.16, 0.2), Color("59636e"), blade)
	_wheels(st, 0.95, [1.6, -1.5], 0.48)
	return st.commit()
