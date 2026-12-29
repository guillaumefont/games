class_name Fences
extends RefCounted
## The safety nets round the flats at the top of the lifts: along the drop, and in to the start flags on both sides, so
## that who goes over the edge goes through a start (Guillaume, 2026-12-29: "security nets at strategic points to funnel
## the player into the slopes"). Worked out from the flats, the flags and the slope: nothing here is placed by hand.

const PITCH := 0.17                   # a slope outside from which there is a net
const REACH := 14.0                   # m of net on each side of the flags, whatever the slope
const STEP := 2.0
const EASY := "easy"                 # an edge without a drop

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
	# what each place on the edge is: a net (null), open (false, EASY), or the way to some flags (their challenge)
	var is_ := []
	for i in ring.size():
		is_.append(_what(f, ring[i], (ring[i] - _nearest(line, ring[i])).normalized(), gates))
	# each goes on a little past the drop, so that nobody ends up behind it, and closes small gaps
	var steep := is_.duplicate()
	for i in ring.size():
		if is_[i] is String and range(-7, 8).any(func(k: int) -> bool: return steep[posmod(i + k, ring.size())] == null):
			is_[i] = null
	var from := 0                         # start where a net does
	while from < ring.size() and not (is_[from] == null and is_[from - 1] != null):
		from += 1
	if from == ring.size():
		return
	var net := PackedVector2Array()
	var last: Variant = is_[from - 1]
	for k in ring.size() + 1:
		var i := (from + k) % ring.size()
		var now: Variant = is_[i] if k < ring.size() else is_[from - 1]
		var p := ring[i]
		if now == null and last is Challenges.One:                         # out from the flags
			net = PackedVector2Array([_pole(last, p)])
		if now == null and k < ring.size():
			net.append(p)
		elif last == null and k > 0:
			if now is Challenges.One:
				net.append(_pole(now, ring[i - 1]))
			_keep(net)
			net = PackedVector2Array()
		elif now is Challenges.One and last is Challenges.One and now != last:      # two starts side by side
			_keep(PackedVector2Array([_pole(last, _flat(now.start)), _pole(now, _flat(last.start))]))
		last = now


func _what(f: Dictionary, p: Vector2, out: Vector2, gates: Array) -> Variant:
	var best: Variant = null
	var least := INF
	for c: Challenges.One in gates:
		var off := p - _flat(c.start)
		var ahead := off.dot(c.way)
		var aside := absf(off.dot(c.way.orthogonal()))
		if ahead < 26.0 and ahead > -maxf(tops._off(f, _flat(c.start)), 0.0) - 8.0 and aside < Challenges.GATE + 0.5 + maxf(-ahead, 0.0) * 0.5 and aside < least:
			best = c
			least = aside
	if best:
		return best
	for o: Dictionary in mountain.info.flats:
		if o != f and tops._off(o, p) < 1.0:
			return false
	for r: Array in _runs:
		if Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < r[2] + 1.0:
			return false
	if tasks._roofed(p, 1.0):
		return false
	for far: float in [8.0, 14.0, 20.0]:
		var beyond := p + out * far
		if (mountain.height(p.x, p.y) - mountain.height(beyond.x, beyond.y)) / far > PITCH:
			return null
	for c: Challenges.One in gates:
		if p.distance_to(_flat(c.start)) < Challenges.GATE + REACH + maxf(tops._off(f, _flat(c.start)), 0.0):
			return null
	return EASY


static func _nearest(line: PackedVector2Array, p: Vector2) -> Vector2:
	var best := line[0]
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


## The one of two poles that is nearer.
static func _pole(c: Challenges.One, to: Vector2) -> Vector2:
	var side := c.way.orthogonal() * (Challenges.GATE + 0.2)
	var at := _flat(c.start) + c.way * 0.3
	return at + side if (at + side).distance_to(to) < (at - side).distance_to(to) else at - side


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
