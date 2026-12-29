class_name Fences
extends RefCounted
## The safety nets round the flats at the top of the lifts, along the precipices only (Guillaume, 2026-12-29: "in a real
## ski station, you would have that kind of nets to avoid people jumping into the abyss", then "only when there is a
## precipice or danger"). They end well short of the start flags ("It won't go right against the start gate. There will
## be a gap"). Worked out from the flats, the flags and the slope: nothing here is placed by hand.

const GAP := 7.0                      # m free on each side of the flags
const STEP := 2.0

var mountain: Mountain
var tasks: Challenges
var tops: Tops
var nets: Array[PackedVector2Array] = []
var _runs := []                       # the stretches of other runs near this flat: [from, to, half]


func _init(m: Mountain, t: Challenges, at: Tops) -> void:
	mountain = m
	tasks = t
	tops = at
	for f: Dictionary in m.info.flats:
		var gates: Array = tasks.all.filter(func(c: Challenges.One) -> bool:
			return c.pace == Challenges.PUSH_OFF and tops._off(f, _flat(c.start)) < 20.0)
		if not gates.is_empty():
			_round(f, gates)


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _round(f: Dictionary, gates: Array) -> void:
	var line := PackedVector2Array(f.line.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
	var hull: PackedVector2Array = Geometry2D.offset_polyline(line, f.half + 1.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]
	var ring := PackedVector2Array()
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		var n := maxi(roundi(a.distance_to(b) / STEP), 1)
		for k in n:
			if ring.is_empty() or ring[-1].distance_to(a.lerp(b, float(k) / n)) > STEP * 0.6:
				ring.append(a.lerp(b, float(k) / n))
	var room := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		room = room.expand(p)
	room = room.grow(40.0)
	_runs.clear()
	for r: Dictionary in mountain.info.pistes:
		if gates.any(func(c: Challenges.One) -> bool: return c.name == r.name):
			continue
		for i in r.line.size() - 1:
			var a := Vector2(r.line[i][0], r.line[i][1])
			if room.has_point(a):
				_runs.append([a, Vector2(r.line[i + 1][0], r.line[i + 1][1]), r.half])
	var hold := []                        # may a net stand here at all?
	var out := PackedVector2Array()
	for p in ring:
		hold.append(_free(f, p, gates))
		out.append((p - _nearest(line, p)).normalized())
	var from := hold.find(false)          # start where none does
	if from < 0:
		return
	var net := PackedVector2Array()
	var ways := PackedVector2Array()
	for k in ring.size() + 1:
		var i := (from + k) % ring.size()
		if hold[i]:
			net.append(ring[i])
			ways.append(out[i])
			continue
		for kept in mountain.needed(net, ways):
			_keep(kept)
		net = PackedVector2Array()
		ways = PackedVector2Array()


## Is a place on the edge clear of the starts, other flats, other runs and roofs?
func _free(f: Dictionary, p: Vector2, gates: Array) -> bool:
	for c: Challenges.One in gates:
		var off := p - _flat(c.start)
		var ahead := off.dot(c.way)
		if ahead < 40.0 and ahead > -maxf(tops._off(f, _flat(c.start)), 0.0) - 8.0 and absf(off.dot(c.way.orthogonal())) < Challenges.GATE + GAP + maxf(-ahead, 0.0) * 0.5:
			return false
	for o: Dictionary in mountain.info.flats:
		if o != f and tops._off(o, p) < 1.0:
			return false
	for r: Array in _runs:
		if Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < r[2] + 1.0:
			return false
	return not tasks._roofed(p, 1.0)


static func _nearest(line: PackedVector2Array, p: Vector2) -> Vector2:
	var best := line[0]
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


## In pieces of a dozen metres or two, every one with its points close enough together to lie on the snow.
func _keep(net: PackedVector2Array) -> void:
	var out := PackedVector2Array()
	for i in net.size() - 1:
		var n := maxi(ceili(net[i].distance_to(net[i + 1]) / STEP), 1)
		for k in n:
			out.append(net[i].lerp(net[i + 1], float(k) / n))
	if out.size() < 2:
		return
	out.append(net[-1])
	for i in range(0, out.size() - 1, 10):
		nets.append(out.slice(i, i + 11))
