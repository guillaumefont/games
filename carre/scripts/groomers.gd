class_name Groomers
extends Node3D
## The snow groomers (Guillaume, 2026-12-30: "Ok for ... grooming"). By day each is parked beside the foot of its run; towards
## evening they set out with their lights on, up one side and down the other, then the same further in, until the morning. Behind them
## the lines of the day are gone and the snow lies in fresh ribs (`Trail.groom`), and stays so until about noon.

const RUNS := ["Le Ruisseau", "La Forêt Blanche", "Le Goulet", "La Traverse", "L'Arête", "Le Hameau", "Le Sous-Bois", "Le Vallon du Lac", "Le Glacier", "La Balade"]
const WIDE := 4.4                     # m: what one pass leaves
const STEP := 3.0
const PACE := 4.2
const FAR := 1500.0
const EVENING := 0.70                 # they work from here on through the night
const CELL := 24.0

class One:
	var node: MeshInstance3D
	var lights: MeshInstance3D
	var run := ""
	var path := PackedVector2Array()  # from where it is parked, round its run and back
	var on := PackedByteArray()       # is it working there, not just driving
	var s := 0.0
	var pace := 0.0
	var yaw := 0.0
	var out := false
	var done := -1                    # the last piece it has finished
	var half := 0.0                   # half its run's width
	var aside := Vector2.INF          # where it waits, off the run, while somebody races there

var mountain: Mountain
var all: Array[One] = []
var busy := {}                        # the runs they are on
var fresh := {}                       # cell -> [[from, to, way across at each], ..]
var trail: Trail
var resort: Resort
var held := {}                        # those that have to keep off their run, for a challenge there
var _races := []
var _on_way := {}                     # challenge -> the groomers whose run it uses or crosses
var _look: ShaderMaterial
var _lit := -1.0


func setup(m: Mountain, resort_: Resort, t: Trail) -> void:
	mountain = m
	resort = resort_
	trail = t
	t.fresh = self
	_look = ShaderMaterial.new()
	_look.shader = Shader.new()
	_look.shader.code = LIGHTS
	var body := _body()
	var lamps := _lamps()
	for p: Dictionary in m.info.pistes:
		if not RUNS.has(p.name):
			continue
		var o := One.new()
		o.run = p.name
		o.half = p.half
		if not _way(o, p, resort):
			push_warning("no place for a groomer: " + p.name)
			continue
		o.node = MeshInstance3D.new()
		o.node.mesh = body
		o.node.material_override = Picnics.paint()
		o.node.layers |= Figure.LAYER
		o.node.visibility_range_end = FAR
		o.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(o.node)
		o.lights = MeshInstance3D.new()
		o.lights.mesh = lamps
		o.lights.material_override = _look
		o.lights.visibility_range_end = FAR
		o.lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.lights.visible = false
		o.node.add_child(o.lights)
		var pool := MeshInstance3D.new()       # its light on the snow: only the figures' camera sees it
		pool.mesh = _pool()
		pool.material_override = _pool_look()
		pool.layers = Figure.LAYER
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.lights.add_child(pool)
		_park(o)
		all.append(o)


# --- their way

func _park(o: One) -> void:
	o.s = 0.0
	o.pace = 0.0
	o.done = -1
	var d := o.path[0] - o.path[1]
	o.yaw = atan2(d.x, d.y)
	_place(o, 1.0, true)


## A round of the run: up its left side, down its right, and again nearer its middle. Clear of trees, lips and houses.
func _way(o: One, p: Dictionary, resort: Resort) -> bool:
	var pts := PackedVector2Array()
	for a: Array in p.line:
		var q := Vector2(a[0], a[1])
		if pts.is_empty() or pts[-1].distance_to(q) > 0.5:
			pts.append(q)
	var even := PackedVector2Array()       # every STEP metres
	var rest := 0.0
	for i in pts.size() - 1:
		var long := pts[i].distance_to(pts[i + 1])
		while rest < long:
			even.append(pts[i].lerp(pts[i + 1], rest / long))
			rest += STEP
		rest -= long
	var n := even.size()
	var from := 14
	var to := n - 12
	for l: Resort.Lift in resort.lifts:    # not in among the people by a lift
		while to > from + 60 and even[to].distance_to(Vector2(l.bottom.x, l.bottom.z)) < 42.0:
			to -= 1
	from = maxi(from, to - 270)
	var across := func(i: int) -> Vector2: return (even[mini(i + 2, n - 1)] - even[maxi(i - 2, 0)]).normalized().orthogonal()
	# its own place first: nothing to do without one
	var best := {}
	for i in range(to, maxi(to - 60, from), -1):
		for side: float in [1.0, -1.0]:
			for off: float in [5.5, 8.0, 11.0]:
				var q: Vector2 = even[i] + across.call(i) * side * (p.half + off)
				if best.is_empty() and _stands_here(q, even[i], resort):
					best = {"at": q, "i": i, "side": side}
	if best.is_empty():
		return false
	to = mini(to, best.i + 6)
	var lanes := []
	for k in 4:
		var side: float = best.side * (1.0 if k % 2 == 0 else -1.0)
		var want: float = p.half - 2.9 - (k / 2) * WIDE * 0.93
		var offs := PackedFloat32Array()
		for i in range(from, to + 1):
			offs.append(_clear(even[i], across.call(i) * side, want, p))
		var soft := offs
		for pass_ in 8:                      # comes round what stands there in a wide bow
			var next := PackedFloat32Array()
			for i in soft.size():
				var sum := 0.0
				for d in range(-2, 3):
					sum += soft[clampi(i + d, 0, soft.size() - 1)]
				sum /= 5.0
				next.append(_clear(even[from + i], across.call(from + i) * side, sum, p) if pass_ < 7 else sum)
			soft = next
		var lane := PackedVector2Array()
		for i in soft.size():
			lane.append(even[from + i] + across.call(from + i) * side * soft[i])
		lanes.append(lane)
	var way := PackedVector2Array([best.at])
	var on := PackedByteArray([0])
	for k in 4:
		var lane: PackedVector2Array = lanes[k]
		if k % 2 == 0:
			lane.reverse()
		_join(way, on, lane[0])
		for q in lane:
			way.append(q)
			on.append(1)
	_join(way, on, best.at)
	way.append(best.at)
	on.append(0)
	o.path = way
	o.on = on
	return true


func _join(way: PackedVector2Array, on: PackedByteArray, to: Vector2) -> void:
	var a := way[-1]
	var n := int(a.distance_to(to) / STEP)
	for i in range(1, n):
		way.append(a.lerp(to, float(i) / n))
		on.append(0)


func _stands_here(q: Vector2, run: Vector2, resort: Resort) -> bool:
	if mountain.stands(q.x, q.y, 5.0) != Vector3.INF or mountain.normal(q.x, q.y).y < 0.945 or not mountain.inside(q.x, q.y, 80.0):
		return false
	if not mountain.net_across(q, run).is_empty() or mountain.deck_over(q.x, q.y):
		return false
	for a in 8:
		var e := q + Vector2.from_angle(a * PI / 4.0) * 4.5
		var g := mountain.ground(e.x, e.y)
		if g.b > 0.45 or g.r > 0.2 or not mountain.net_across(q, e).is_empty():
			return false
	for r: Dictionary in mountain.info.get("roads", []):
		for i in range(0, r.line.size(), 2):
			if Vector2(r.line[i][0], r.line[i][1]).distance_to(q) < 10.0:
				return false
	for l: Resort.Lift in resort.lifts:
		if q.distance_to(Vector2(l.bottom.x, l.bottom.z)) < 24.0 or q.distance_to(Vector2(l.top.x, l.top.z)) < 24.0:
			return false
	for k in range(1, 6):
		var e := q.lerp(run, k / 6.0)
		if mountain.stands(e.x, e.y, 2.6) != Vector3.INF:
			return false
	return true


## Where it wants to be across the run, or as near to that as there is room.
func _clear(mid: Vector2, side: Vector2, want: float, p: Dictionary) -> float:
	for k in 40:
		var x := want + 0.6 * ((k + 1) / 2) * (1.0 if k % 2 else -1.0)
		if absf(x) > p.half - 2.4:
			continue
		var q := mid + side * x
		var ok := mountain.stands(q.x, q.y, 3.0) == Vector3.INF
		if ok:
			for lip: Array in mountain.info.lips:
				var d := q - Vector2(lip[0], lip[1])
				if d.length_squared() < 400.0 and absf(d.dot(Vector2(lip[2], lip[3]))) < 11.0 and absf(d.dot(Vector2(-lip[3], lip[2]))) < 4.6:
					ok = false
		if ok:
			return x
	return want


# --- out of the way of a challenge

## None of them on a run while somebody races there, or is about to (Guillaume, 2026-12-30: "Snow plow should not interfere With challenges").
## Who can be seen drives off beside the run and waits there; who can't is parked at once.
func clear_for(races: Array) -> void:
	if races == _races:
		return
	_races = races
	held.clear()
	for c: Challenges.One in races:
		if not _on_way.has(c):
			var there: Array[One] = []
			var way := c.line if c.line.size() > 1 else PackedVector2Array([Vector2(c.start.x, c.start.z), Vector2(c.start.x, c.start.z) + c.way * 300.0])
			for o in all:
				for i in o.path.size():
					if o.on[i] and _near(way, o.path[i], maxf(c.half, 8.0) + 6.0):
						there.append(o)
						break
			_on_way[c] = there
		for o: One in _on_way[c]:
			held[o] = true


static func _near(l: PackedVector2Array, p: Vector2, far: float) -> bool:
	for i in l.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, l[i], l[i + 1]).distance_squared_to(p) < far * far:
			return true
	return false


## The nearest place beside the run where it can stand, from where it is.
func _refuge(o: One) -> Vector2:
	var here := Vector2(o.node.position.x, o.node.position.z)
	var best := o.path[0]
	var line: Array = mountain.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == o.run)[0].line
	var least := here.distance_to(best)
	for i in range(1, line.size() - 1):
		var mid := Vector2(line[i][0], line[i][1])
		if mid.distance_to(here) > least:
			continue
		var side := Vector2(line[i + 1][0] - line[i - 1][0], line[i + 1][1] - line[i - 1][1]).normalized().orthogonal()
		for s: float in [-1.0, 1.0]:
			for off: float in [5.5, 8.0, 11.0]:
				var q := mid + side * s * (o.half + off)
				if q.distance_to(here) < least and _stands_here(q, mid, resort):
					best = q
					least = q.distance_to(here)
	return best


## Straight to a place, faster than it works. True once it is there.
func _drive(o: One, to: Vector2, dt: float) -> bool:
	var here := Vector2(o.node.position.x, o.node.position.z)
	var way := to - here
	if way.length() < 0.6:
		o.pace = 0.0
		return true
	o.pace = move_toward(o.pace, 7.5, 5.0 * dt)
	_stand_at(o, here + way.limit_length(o.pace * dt), way, dt, false)
	return false


# --- their work

func tick(dt: float, hour: float, me: Vector3, cam: Camera3D, traffic: Traffic) -> void:
	var work := hour >= EVENING or hour < 0.04
	if hour > 0.45 and hour < EVENING - 0.05 and not fresh.is_empty():
		fresh.clear()                          # by noon the day's skiers have been over all of it
	var lit := smoothstep(0.62, 0.80, hour) + smoothstep(0.10, 0.02, hour)
	if absf(lit - _lit) > 0.01:
		_lit = lit
		_look.set_shader_parameter("lit", lit)
		for o in all:
			(o.lights.get_child(0) as MeshInstance3D).material_override.set_shader_parameter("lit", lit)
	for o in all:
		var far := o.node.position.distance_squared_to(cam.global_position)
		if not o.out:
			if work:
				o.out = true
				o.done = -1
			else:
				continue
		elif not work and far > 160000.0 and not traffic.seen(o.node.position, cam, 2.5) \
				and not traffic.seen(mountain.on(o.path[0].x, o.path[0].y), cam, 2.5):
			o.out = false                       # day: it is back when nobody has seen it go
			busy.erase(o.run)
			o.lights.visible = false
			_park(o)
			continue
		o.lights.visible = lit > 0.02
		if held.has(o):
			if not traffic.seen(o.node.position, cam, 2.0) and not traffic.seen(mountain.on(o.path[0].x, o.path[0].y), cam, 2.0):
				if o.s > 0.0 or o.aside != Vector2.INF:
					o.aside = Vector2.INF
					_park(o)
				busy.erase(o.run)
				continue
			if o.s == 0.0 and o.aside == Vector2.INF:      # still where it is parked
				continue
			if o.aside == Vector2.INF:
				o.aside = _refuge(o)
			_drive(o, o.aside, dt)
			busy.erase(o.run)
			continue
		if o.aside != Vector2.INF:              # and back to its work
			if _drive(o, _at(o, o.s), dt):
				o.aside = Vector2.INF
			continue
		var i := clampi(int(o.s / STEP), 0, o.path.size() - 2)
		var ahead := o.path[mini(i + 2, o.path.size() - 1)] - Vector2(o.node.position.x, o.node.position.z)
		var turn := absf(wrapf(atan2(ahead.x, ahead.y) - o.yaw, -PI, PI))
		var want := PACE * (1.0 if o.on[i] else 0.75) * clampf(1.3 - turn * 1.3, 0.0, 1.0)      # turns on its tracks
		var off := me - o.node.position
		if off.length_squared() < 400.0 and off.normalized().dot(o.node.basis.z) > 0.55:
			want = 0.0                          # somebody in front of it
		o.pace = move_toward(o.pace, want, (4.0 if want < o.pace else 1.2) * dt)
		o.s += o.pace * dt
		if o.on[i]:
			busy[o.run] = true
		# what is behind it is done
		var behind := int((o.s - 1.5) / STEP)      # its ribs come out from under its comb
		while o.done < behind - 1:
			o.done += 1
			if o.done > 0 and o.done + 2 < o.path.size() and o.on[o.done] and o.on[o.done + 1]:
				_groomed(o, o.done)
		if o.s >= (o.path.size() - 1) * STEP - 0.5:
			o.s = 0.0
			o.done = -1
			if not work:
				o.out = false
				busy.erase(o.run)
				o.lights.visible = false
				_park(o)
				continue
		_place(o, dt, far > 700.0 * 700.0)


func _groomed(o: One, i: int) -> void:
	var a := o.path[i]
	var b := o.path[i + 1]
	var na := (b - o.path[i - 1]).normalized().orthogonal()
	var nb := (o.path[i + 2] - a).normalized().orthogonal()
	if na.dot(nb) < 0.5 or a.distance_to(b) > STEP * 2.0:
		return
	var one := [a, b, na, nb]
	var c := Vector2i((a / CELL).floor())
	if not fresh.has(c):
		fresh[c] = []
	for e: Array in fresh[c]:
		if e[0] == a and e[1] == b:
			return
	fresh[c].append(one)
	trail.groom(one)


## What they have done in a piece of the mountain that comes into the trail's picture.
func reveal(box: Rect2) -> Array:
	var out := []
	box = box.grow(STEP * 1.5 + WIDE)
	var lo := Vector2i((box.position / CELL).floor())
	var hi := Vector2i((box.end / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for e: Array in fresh.get(Vector2i(x, y), []):
				if box.has_point(e[0]):
					out.append(e)
	return out


func _at(o: One, s: float) -> Vector2:
	var i := clampi(int(s / STEP), 0, o.path.size() - 2)
	return o.path[i].lerp(o.path[i + 1], clampf(s / STEP - i, 0.0, 1.0))


func _place(o: One, dt: float, plain := false) -> void:
	var p := _at(o, o.s)
	_stand_at(o, p, _at(o, o.s + 4.0) - p, dt, plain)


func _stand_at(o: One, p: Vector2, to: Vector2, dt: float, plain: bool) -> void:
	if o.out and to.length() > 0.1:
		var want := atan2(to.x, to.y)
		var by := wrapf(want - o.yaw, -PI, PI)
		o.yaw += clampf(by * 2.0, -0.55, 0.55) * (dt if o.aside == Vector2.INF else dt * 3.0) if dt < 0.5 else by
	var f := Vector3(sin(o.yaw), 0, cos(o.yaw))
	var side := Vector3(f.z, 0, -f.x)
	var at := func(q: Vector3) -> Vector3:
		return Vector3(q.x, mountain.quick(q.x, q.z).y if plain else mountain.height(q.x, q.z), q.z)
	var c := Vector3(p.x, 0, p.y)
	var a: Vector3 = at.call(c + f * 2.4)
	var b: Vector3 = at.call(c - f * 2.4)
	var l: Vector3 = at.call(c + side * 1.6)
	var r: Vector3 = at.call(c - side * 1.6)
	var up := (a - b).cross(l - r).normalized()
	if up.y < 0.0:
		up = -up
	var z := (a - b).normalized()
	var t := Basis(up.cross(z).normalized(), up, z).orthonormalized()
	o.node.basis = t if dt >= 0.5 or plain else o.node.basis.slerp(t, 1.0 - exp(-9.0 * dt)).orthonormalized()
	o.node.position = Vector3(p.x, maxf((a.y + b.y) * 0.5, (l.y + r.y) * 0.5) - 0.05, p.y)


## Has somebody at `p` run into one of them?
func hit(p: Vector3) -> Vector3:
	for o in all:
		if o.node.position.distance_squared_to(p) < 60.0:
			var q := o.node.global_transform.affine_inverse() * p
			if absf(q.x) < 2.3 and q.z < 4.6 and q.z > -4.4 and q.y < 2.6 and q.y > -2.0:
				return o.node.position
	return Vector3.INF


## How far others have to swerve who are at `p` and on their way along `way`: 0 where none is before them.
func swerve(p: Vector2, way: Vector2) -> float:
	for o in all:
		var d := Vector2(o.node.position.x, o.node.position.z) - p
		if d.length_squared() < 700.0:
			var on := d.dot(way)
			var off := d.dot(way.orthogonal())
			if on > -6.0 and absf(off) < 4.6:
				return -signf(off) if off != 0.0 else 1.0
	return 0.0


# --- what they look like: +z is ahead

static func _body() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RED := Color("c4261f")
	const DARK := Color("1d2024")
	const STEEL := Color("7d878f")
	var box := func(at: Vector3, size: Vector3, c: Color, tip := 0.0) -> void:
		Resort.box(st, Vector3.ZERO, size, c, Transform3D(Basis(Vector3.RIGHT, tip), at))
	for s: float in [-1.0, 1.0]:                 # the tracks: a belt round five wheels, with cleats
		var ring := []
		for q: Vector2 in [Vector2(-2.15, 0.98), Vector2(-2.60, 0.72), Vector2(-2.55, 0.36), Vector2(-2.05, 0.02), Vector2(1.75, 0.02), Vector2(2.35, 0.34), Vector2(2.42, 0.70), Vector2(2.0, 0.98)]:
			ring.append(q)
		for i in ring.size():
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			var long := a.distance_to(b)
			var mid := (a + b) * 0.5
			box.call(Vector3(s * 1.55, mid.y, mid.x), Vector3(1.20, 0.09, long + 0.05), DARK, -atan2(b.y - a.y, b.x - a.x))
			for k in maxi(int(long / 0.42), 1):
				var c := a.lerp(b, (k + 0.5) / maxi(int(long / 0.42), 1))
				var out := (b - a).orthogonal().normalized()
				box.call(Vector3(s * 1.55, c.y + out.y * 0.05, c.x + out.x * 0.05), Vector3(1.26, 0.10, 0.07), STEEL.darkened(0.25), -atan2(b.y - a.y, b.x - a.x))
		for z: float in [-2.05, -1.1, -0.2, 0.7, 1.6]:
			box.call(Vector3(s * 1.60, 0.48, z), Vector3(1.0, 0.58, 0.40), Color("3a4047"))
			box.call(Vector3(s * 1.60, 0.48, z), Vector3(1.0, 0.40, 0.58), Color("3a4047"))
			box.call(Vector3(s * 2.12, 0.48, z), Vector3(0.05, 0.24, 0.24), STEEL)
		box.call(Vector3(s * 1.55, 1.14, -0.1), Vector3(1.22, 0.07, 4.1), RED.darkened(0.15))
	box.call(Vector3(0, 0.85, 0), Vector3(1.9, 0.75, 4.7), DARK)
	# the cab: well forward, all glass, a red roof
	box.call(Vector3(0, 1.38, 0.95), Vector3(2.5, 0.55, 1.95), RED)
	box.call(Vector3(0, 2.10, 0.80), Vector3(2.3, 0.95, 1.55), Color("20303c"))
	box.call(Vector3(0, 2.02, 1.62), Vector3(2.26, 1.05, 0.10), Color("2c4354"), -0.22)
	for s: float in [-1.0, 1.0]:
		box.call(Vector3(s * 1.13, 2.08, 1.60), Vector3(0.12, 1.08, 0.12), RED, -0.22)
		box.call(Vector3(s * 1.13, 2.08, 0.10), Vector3(0.12, 1.05, 0.14), RED)
		box.call(Vector3(s * 1.46, 2.05, 1.70), Vector3(0.10, 0.42, 0.22), DARK)
	box.call(Vector3(0, 2.64, 0.72), Vector3(2.42, 0.16, 1.85), RED)
	box.call(Vector3(0, 2.74, 0.60), Vector3(2.1, 0.07, 1.4), Color(0.94, 0.96, 1.0))
	for x: float in [-0.9, -0.32, 0.32, 0.9]:      # its row of lamps
		box.call(Vector3(x, 2.80, 1.56), Vector3(0.34, 0.18, 0.12), STEEL.darkened(0.4))
	# engine and deck behind it
	box.call(Vector3(0, 1.50, -0.85), Vector3(2.0, 0.65, 1.5), RED)
	box.call(Vector3(0, 1.42, -1.95), Vector3(2.3, 0.35, 0.8), RED.darkened(0.2))
	for x in 5:
		box.call(Vector3(-0.7 + 0.35 * x, 1.84, -0.85), Vector3(0.20, 0.05, 1.2), DARK)
	box.call(Vector3(0.85, 2.05, -1.45), Vector3(0.14, 0.9, 0.14), STEEL)
	# the blade, on two arms
	for s: float in [-1.0, 1.0]:
		box.call(Vector3(s * 0.8, 0.62, 2.75), Vector3(0.18, 0.20, 1.3), STEEL.darkened(0.2), 0.08)
		box.call(Vector3(s * 2.25, 0.62, 3.62), Vector3(0.12, 1.0, 0.75), RED)
	box.call(Vector3(0, 0.30, 3.38), Vector3(4.4, 0.55, 0.10), RED, 0.30)
	box.call(Vector3(0, 0.80, 3.36), Vector3(4.4, 0.55, 0.10), RED, -0.18)
	box.call(Vector3(0, 0.05, 3.50), Vector3(4.4, 0.10, 0.14), STEEL)
	# the tiller, and the rubber comb that leaves the ribs
	box.call(Vector3(0, 0.78, -2.85), Vector3(0.5, 0.2, 1.0), STEEL.darkened(0.2), -0.15)
	box.call(Vector3(0, 0.40, -3.35), Vector3(4.3, 0.50, 0.55), DARK.lightened(0.10))
	box.call(Vector3(0, 0.68, -3.35), Vector3(4.3, 0.07, 0.62), RED)
	box.call(Vector3(0, 0.13, -3.95), Vector3(4.3, 0.05, 0.75), DARK, 0.20)
	box.call(Vector3(0, 0.05, -4.30), Vector3(4.3, 0.05, 0.14), STEEL)
	return st.commit()


## Four on the roof, two by the blade, two behind, an amber one that turns: the lamps themselves, a glow round each, and the
## air lit up before them. UV: how bright, and what it is (0 a lamp, 1 the beam, 2 the amber one, 3 a glow).
static func _lamps() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(1.0, 0.93, 0.76)
	var quad := func(p: Array, uv: Array, c: Color) -> void:
		st.set_color(c)
		st.set_normal(Vector3.UP)
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(p[i])
	var lamp := func(at: Vector3, w: float, h: float, z: float, c: Color, kind: float) -> void:
		var uv := Vector2(1.0, kind)
		quad.call([at + Vector3(-w, -h, z), at + Vector3(w, -h, z), at + Vector3(w, h, z), at + Vector3(-w, h, z)], [uv, uv, uv, uv], c)
	var glow := func(at: Vector3, r: float, c: Color, kind: float) -> void:      # a soft round spot, fading out
		for i in 10:
			var u := TAU * i / 10.0
			var v := TAU * (i + 1) / 10.0
			var o := Vector2(0.0, kind)
			quad.call([at, at + Vector3(cos(u), sin(u), 0) * r, at + Vector3(cos(v), sin(v), 0) * r, at], [Vector2(0.55 if kind < 2.5 else 0.34, kind), o, o, Vector2(0.55 if kind < 2.5 else 0.34, kind)], c)
	for x: float in [-0.9, -0.32, 0.32, 0.9]:
		lamp.call(Vector3(x, 2.80, 1.63), 0.15, 0.075, 0.0, white, 0.0)
	for x: float in [-0.95, 0.95]:
		lamp.call(Vector3(x, 1.36, 1.95), 0.17, 0.10, 0.0, white, 0.0)
		lamp.call(Vector3(x, 1.52, -2.38), 0.13, 0.08, 0.0, white, 0.0)
		glow.call(Vector3(x, 1.36, 2.05), 0.9, white, 3.0)
		glow.call(Vector3(x, 1.52, -2.45), 0.7, white, 3.0)
	glow.call(Vector3(0, 2.80, 1.75), 1.7, white, 3.0)
	for turn in 3:
		var r := Basis(Vector3.UP, turn * PI / 3.0)
		var p := []
		for q: Vector3 in [Vector3(-0.11, 2.72, 0), Vector3(0.11, 2.72, 0), Vector3(0.11, 3.0, 0), Vector3(-0.11, 3.0, 0)]:
			p.append(r * q + Vector3(0.75, 0.0, 0.05))
		var uv := Vector2(1.0, 2.0)
		quad.call(p, [uv, uv, uv, uv], Color(1.0, 0.55, 0.08))
	glow.call(Vector3(0.75, 2.9, 0.2), 1.0, Color(1.0, 0.5, 0.06), 2.0)
	# the beams: sheets of lit air from the roof down to the snow
	for s: float in [-0.75, -0.25, 0.25, 0.75]:
		var a := Vector3(s * 0.9, 2.86, 1.7)
		var far := 17.0
		quad.call([a, a + Vector3(0, -0.12, 0), Vector3(s * 5.5, 0.15, far * 0.62), Vector3(s * 6.5, 1.6, far)],
				[Vector2(0.11, 1), Vector2(0.11, 1), Vector2(0.0, 1), Vector2(0.0, 1)], white)
	for y: float in [0.0, 1.0]:
		var a := Vector3(0, 2.84, 1.7)
		quad.call([a - Vector3(0.95, 0, 0), a + Vector3(0.95, 0, 0), Vector3(4.6, 0.3 + y * 1.1, 13.0 + 4.0 * y), Vector3(-4.6, 0.3 + y * 1.1, 13.0 + 4.0 * y)],
				[Vector2(0.10, 1), Vector2(0.10, 1), Vector2(0.0, 1), Vector2(0.0, 1)], white)
	return st.commit()


const LIGHTS := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float lit = 0.0;
void fragment() {
	float much = UV.x * lit;
	if (UV.y > 1.5 && UV.y < 2.5) {
		much *= 0.25 + 0.75 * pow(0.5 + 0.5 * sin(TIME * 6.5), 3.0);
	}
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(much, 0.0, 1.0);
}
"""


## The snow they light, from close before the blade to 24 m ahead, and a little behind.
static func _pool() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := [[2.2, 1.5, 0.0], [4.6, 3.2, 1.0], [9.0, 4.6, 0.85], [15.0, 6.2, 0.45], [25.0, 8.5, 0.0]]
	var back := [[-3.0, 1.5, 0.0], [-4.8, 2.4, 0.55], [-7.5, 3.2, 0.28], [-11.0, 4.0, 0.0]]
	for strip: Array in [rows, back]:
		for i in strip.size() - 1:
			for k in 6:                           # bright in the middle, gone at the sides
				var p := []
				for c: Vector2i in [Vector2i(i, k), Vector2i(i, k + 1), Vector2i(i + 1, k + 1), Vector2i(i + 1, k)]:
					var x := c.y / 3.0 - 1.0
					var row: Array = strip[c.x]
					p.append([Vector3(x * row[1] * 1.35, 0.25, row[0]), row[2] * (1.0 - x * x) * (1.0 - 0.3 * x * x)])
				for v: int in [0, 1, 2, 0, 2, 3]:
					st.set_color(Color(p[v][1], 0, 0))
					st.add_vertex(p[v][0])
	return st.commit()


static func _pool_look() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, shadows_disabled;
uniform float lit = 0.0;
void fragment() {
	ALBEDO = vec3(COLOR.r * lit, 0.0, 0.0);
	ALPHA = 0.0;      // no shadow: the snow's shader takes red without it for light
}
"""
	return m
