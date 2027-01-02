class_name Queues
extends Node3D
## Who waits at the bottom of the lifts (Guillaume, 2026-12-30: "Ok for life around the lifts"). They stand in files between ropes,
## a row of them goes in under the roof for each chair that takes people up, just in time for it, and those behind move up. Others
## ski in and join the end, from where the camera isn't looking: nobody comes out of thin air, and nobody goes up in smoke.

const FAR := 320.0                    # m: from here nobody makes them out
const FILES := [3.95, 4.85, 5.75]     # m across from the cable's middle, outside the riders' own way in
const FIRST := -8.6                   # m along: the first row, behind the gates
const ROW := 2.1
const LEAD := 40.0                    # m of cable before a chair is there: its people set off
const PACE := 1.5
const ROPE := Color("d8432f")

class One:
	var node: MeshInstance3D
	var home := Vector2i.ZERO          # file and row they start the day in
	var file := 0
	var row := 0                      # places from the front, -1 on the way to a chair, -2 gone up
	var chair := 0
	var seat := 0
	var from := Vector2.ZERO           # where they set off to it: metres across and along
	var at := Vector2.ZERO
	var pace := 0.0
	var yaw := 0.0
	var wait := 0.0
	var idle := 0.0                    # which way they look as they stand about

class Line:
	var lift: Resort.Lift
	var all: Array[One] = []
	var next := 0                      # which of the four kinds of chair the front row is waiting for
	var near := false
	var hidden := false
	var seen := 0                      # the last chair whose people have set off

var mountain: Mountain
var resort: Resort
var traffic: Traffic
var lines: Array[Line] = []
var hold: Resort.Lift                 # the lift the rider is about to get on
var _turn := 0


func setup(m: Mountain, r: Resort, t: Traffic) -> void:
	mountain = m
	resort = r
	traffic = t
	var paint := Resort._painted()
	paint.emission_enabled = true
	paint.emission = Color(0.05, 0.05, 0.06)
	for l in r.lifts:
		var q := Line.new()
		q.lift = l
		q.seen = _soon(l)
		for row in rows(l):
			for file in files(l).size():
				if row >= rows(l) - 2 and row > 1 and (file * 5 + row * 3 + hash(l.name)) % 5 < 2:      # no two files as long
					continue
				var o := One.new()
				o.home = Vector2i(file, row)
				o.file = file
				o.row = row
				o.idle = 0.35 * sin((q.all.size() + hash(l.name) % 11) * 2.3)
				if q.all.size() % 4 == 2:           # some have turned to talk to who is next to them
					o.idle = 1.0 if file == 0 else -1.0
				o.yaw = o.idle
				o.node = MeshInstance3D.new()
				o.node.material_override = paint
				o.node.layers |= Figure.LAYER
				o.node.visibility_range_end = FAR
				o.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(o.node)
				o.at = _slot(l, o)
				q.all.append(o)
		# whose turn it is: the first chair with people that has yet to call them
		q.next = _kind_after(l, q.seen)
		for o in q.all:
			_dress(q, o)
			_stand(l, o)
		lines.append(q)
		_ropes(l)


static func files(l: Resort.Lift) -> Array:
	return [3.7] if l.drag else FILES


static func rows(l: Resort.Lift) -> int:
	return 4 + hash(l.name) % (4 if l.drag else 3)


## A place by the lift: `p` metres across from the middle of the cable and along it, on the snow.
func place(l: Resort.Lift, p: Vector2) -> Vector3:
	var q := l.bottom + l.across * p.x + l.way() * p.y
	return mountain.on(q.x, q.z)


func _slot(l: Resort.Lift, o: One) -> Vector2:
	var k := o.file * 7 + o.row * 3
	return Vector2(files(l)[o.file] + 0.15 * sin(k * 1.9), FIRST - 0.45 * (1.0 + sin(o.file * 2.6 + hash(l.name) % 7)) - ROW * o.row + 0.2 * sin(k * 2.7))


## Where they stand as the chair comes: before the seat they will sit on.
func _load(l: Resort.Lift, o: One) -> Vector2:
	if l.drag:
		return Vector2(l.wide() + Resort.ASIDE, Resort.LOAD - Resort.TOW)
	if l.cabin:
		return Vector2(l.wide() + 0.5, Resort.LOAD + 0.4 * (o.seat - 1))
	var seats := []
	for i in 4:                         # as `Crowd.seated` leaves one out; a chair's own x is the other way round
		if (i + o.chair) % 4 != 1:
			seats.append(0.78 - 0.52 * i)
	return Vector2(l.wide() + seats[2 - o.seat], Resort.LOAD)


## Of the chairs that take people from here: the last one that has called them by now.
func _soon(l: Resort.Lift) -> int:
	return ceili((Resort.LOAD - LEAD - l.gone) / l.gap())


func _kind_after(l: Resort.Lift, n: int) -> int:
	for k in range(1, 12):
		if l.boards(n - k) >= 0:
			return l.boards(n - k)
	return 0


## In the clothes of whoever will be seen on that chair.
func _dress(q: Line, o: One) -> void:
	var l := q.lift
	var kinds := 3 if l.drag else 4
	var k := (q.next + maxi(o.row, 0)) % kinds
	o.seat = o.file
	if l.drag:
		o.node.mesh = Crowd.person(k, true)
		return
	var who := []
	for i in 4:
		if (i + k) % 4 != 1:
			who.append(k * 3 + i)
	o.node.mesh = Crowd.person(who[2 - o.seat], true)


func _stand(l: Resort.Lift, o: One) -> void:
	var way := l.way()
	o.node.transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z) + o.yaw), place(l, o.at))


func tick(dt: float, cam: Camera3D) -> void:
	_turn += 1
	var eye := cam.global_position
	for n in lines.size():
		var q := lines[n]
		var l := q.lift
		if l.empty:                             # closed: nobody waits
			if q.near or q.all.any(func(o: One) -> bool: return o.node.visible):
				for o in q.all:
					o.node.visible = false
			q.near = true
			q.hidden = true
			continue
		if q.hidden:                            # and then they are all there
			q.hidden = false
			q.seen = _soon(l)
			_fill(q)
		if eye.distance_squared_to(l.bottom) > (FAR + 40.0) * (FAR + 40.0):
			if q.near:                          # out of everybody's sight: all are back in their places
				q.near = false
				_fill(q)
			q.seen = _soon(l)
			continue
		if not q.near:
			q.near = true
			q.seen = _soon(l)
			var first := _kind_after(l, q.seen)
			if first != q.next:
				q.next = first
				for o in q.all:
					_dress(q, o)
		_call(q)
		for o in q.all:
			if o.row == -2:
				if o.file == _turn % 3 and n == (_turn / 3) % lines.size() or files(l).size() == 1:
					_join(q, o, cam)
			elif o.row == -1:
				_to_chair(q, o, dt)
			else:
				_move_up(l, o, dt)


## The next chair with room for them is near enough: the front row goes.
func _call(q: Line) -> void:
	var l := q.lift
	var now := _soon(l)
	if now < q.seen - 3:                        # the lift has jumped ahead with a cut
		q.seen = now
	while q.seen > now:
		q.seen -= 1
		var k := l.boards(q.seen)
		if k < 0:
			continue
		for o in q.all:
			if o.row == 0:
				o.row = -1
				o.chair = q.seen if l.cabin or l.drag else k
				o.set_meta("chair", q.seen)
				o.from = o.at
			elif o.row > 0:
				o.row -= 1
				o.wait = 0.5 + 0.35 * o.row + 0.3 * absf(sin(o.file * 2.1 + o.row))      # one after the other
		q.next = _kind_after(l, q.seen)


## As far along their way in as the chair is on its own, so both are there together.
func _to_chair(q: Line, o: One, dt: float) -> void:
	var l := q.lift
	var n: int = o.get_meta("chair")
	var left := Resort.LOAD - (l.gone + n * l.gap())
	if left <= 0.0:
		o.row = -2
		o.node.visible = false
		return
	var t := clampf(1.0 - left / LEAD, 0.0, 1.0)
	t = clampf((t - 0.05 * o.seat) / 0.86, 0.0, 1.0)      # there with a moment to spare
	var gate := Vector2(files(l)[o.file], -6.2)
	var to := _load(l, o)
	var mid := Vector2(lerpf(gate.x, to.x, 0.55), -1.0)
	var pts := [o.from, gate, mid, to]
	var long := [0.0]
	for i in 3:
		long.append(long[i] + (pts[i] as Vector2).distance_to(pts[i + 1]))
	var s: float = t * long[3]
	var i := 0
	while i < 2 and s > long[i + 1]:
		i += 1
	var was := o.at
	var goal: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1], (s - long[i]) / maxf(long[i + 1] - long[i], 0.01))
	o.at = was.lerp(goal, 1.0 - exp(-8.0 * dt)) if was.distance_to(goal) < 4.0 else goal
	_face(o, o.at - was, dt)
	_stand(l, o)


func _move_up(l: Resort.Lift, o: One, dt: float) -> void:
	var goal := _slot(l, o)
	var off := goal - o.at
	if off.length() < 0.03 and absf(o.yaw - o.idle) < 0.02:
		return
	o.wait = maxf(o.wait - dt, 0.0)
	# round the end of the ropes, not over them
	var end := FIRST - ROW * rows(l) - 0.5
	if absf(off.x) > 0.6:
		off = Vector2(goal.x, minf(end, goal.y)) - o.at
		if off.length() < 0.7:
			off = goal - o.at
	var want := minf(PACE if absf(off.x) < 1.0 else 2.6, off.length() * 1.6 + 0.1) if o.wait <= 0.0 else 0.0
	o.pace = move_toward(o.pace, want, 2.5 * dt)
	var by := off.limit_length(o.pace * dt)
	o.at += by
	_face(o, by if off.length() > 0.5 else Vector2.ZERO, dt)
	_stand(l, o)


## Their skis go the way they go, and more or less up the hill once they stand.
func _face(o: One, by: Vector2, dt: float) -> void:
	var to := -atan2(by.x, by.y) if by.length() > 0.002 else (o.idle if o.row >= 0 else 0.0)
	o.yaw = lerp_angle(o.yaw, to, 1.0 - exp(-5.0 * dt))


## Somebody new at the end of a file: they ski up from a place nobody is looking at.
func _join(q: Line, o: One, cam: Camera3D) -> void:
	var l := q.lift
	var row := 0
	for p in q.all:
		if p.file == o.file and p.row >= 0:
			row = maxi(row, p.row + 1)
	if row >= rows(l):
		return
	for try in 4:
		var a := (_turn * 0.7 + try * 1.7 + o.file) * 2.4
		var from := Vector2(4.0 + 17.0 * sin(a), FIRST - ROW * rows(l) - 6.0 - 11.0 * absf(cos(a)))
		var p := place(l, from)
		if traffic.seen_close(p, cam) or mountain.stands(p.x, p.z, 1.0) != Vector3.INF or absf(p.y - l.bottom.y) > 7.0 or not _clear(l, from, Vector2(files(l)[o.file], FIRST - ROW * rows(l))):
			continue
		o.row = row
		o.at = from
		o.pace = 2.0
		o.wait = 0.0
		o.yaw = 0.0
		_dress(q, o)
		_stand(l, o)
		o.node.visible = true
		return


func _clear(l: Resort.Lift, a: Vector2, b: Vector2) -> bool:
	for i in 8:
		var p := place(l, a.lerp(b, i / 7.0))
		if mountain.stands(p.x, p.z, 0.5) != Vector3.INF:
			return false
	return true


func _fill(q: Line) -> void:
	for o in q.all:
		o.file = o.home.x
		o.row = o.home.y
		o.at = _slot(q.lift, o)
		o.yaw = o.idle
		o.pace = 0.0
		o.node.visible = true
		_dress(q, o)
		_stand(q.lift, o)


## Between the ropes there is no way through: how far a rider at `p` is pushed out, if they got in among them.
func aside(p: Vector3) -> Vector3:
	for q in lines:
		var l := q.lift
		var d := p - l.bottom
		if d.x * d.x + d.z * d.z > 900.0 or absf(d.y) > 4.0:
			continue
		var x := d.dot(l.across)
		var z := d.dot(l.way())
		var f := files(l)
		var lo: float = f[0] - 0.75
		var hi: float = f[-1] + 0.75
		if x > lo and x < hi and z < FIRST + 1.0 and z > FIRST - ROW * rows(l):
			return l.across * (lo - x if x - lo < (hi - lo) * 0.6 else hi - x)
	return Vector3.ZERO


## Posts in the snow with a rope from one to the next, on both sides of each file.
func _ropes(l: Resort.Lift) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f := files(l)
	var sides := [f[0] - 0.45]
	for x: float in f:
		sides.append(x + 0.45)
	var n := maxi(roundi(rows(l) / 2.0), 2)
	var step := ROW * rows(l) / n
	for s in sides.size():
		var last := Vector3.INF
		for i in n + 1:
			var p := place(l, Vector2(sides[s], FIRST + 0.9 - step * i)) - l.bottom
			Resort.box(st, p + Vector3(0, 0.45, 0), Vector3(0.07, 1.3, 0.07), Color("e9edf0") if i % 2 else Color("2b3440"))
			Resort.box(st, p + Vector3(0, 1.12, 0), Vector3(0.10, 0.06, 0.10), ROPE)
			if last != Vector3.INF:
				for k in 4:
					var a := last.lerp(p, k / 4.0) + Vector3(0, 0.98 - 0.22 * sin(PI * k / 4.0), 0)
					var b := last.lerp(p, (k + 1) / 4.0) + Vector3(0, 0.98 - 0.22 * sin(PI * (k + 1) / 4.0), 0)
					Crowd._bone(st, a, b, 0.025, 0.025, ROPE)
			last = p
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Picnics.paint()
	mi.position = l.bottom
	mi.visibility_range_end = 220.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("built")
	add_child(mi)
