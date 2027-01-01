class_name Guide
extends RefCounted
## Rides a Rider down a line of points like someone out for the day: linked turns, slower where it
## bends. Steers the other riders, and the tests.

const ARC := 11.0                     # what a full thumb is taken to turn in (m)

var line := PackedVector2Array()
var press := 0.0                      # a thumb pulled down, and one lifted: who flies sets them
var pop := false
var hold := true                     # and a thumb kept down under the wing
var swing := 6.0                     # m either side
var ease := 1.0                      # above 1: slower, wider awake
var at := 0                          # the point it is next to
var _side := 1.0
var _aim := 0.0


func _init(points: Array = []) -> void:
	for p in points:
		line.append(Vector2(p[0], p[1]))


## A run's line, but round the clumps of trees that stand in the middle of some of them.
static func past(p: Dictionary) -> Array:
	var out := []
	var s := 0.0
	for i in p.line.size():
		var a := Vector2(p.line[i][0], p.line[i][1])
		var b := Vector2(p.line[mini(i + 1, p.line.size() - 1)][0], p.line[mini(i + 1, p.line.size() - 1)][1])
		var aside := 0.0
		for c: float in p.clumps:
			aside = maxf(aside, 14.0 * smoothstep(60.0, 30.0, absf(s - c)))
		out.append(a + (b - a).normalized().orthogonal() * aside)
		s += a.distance_to(b)
	return out.map(func(q: Vector2) -> Array: return [q.x, q.y])


## Finds its place on the line again.
func find(p: Vector3) -> void:
	var best := INF
	for i in line.size():
		var d := line[i].distance_squared_to(Vector2(p.x, p.z))
		if d < best:
			best = d
			at = i


func off(p: Vector3) -> float:
	var a := line[at]
	var b := line[mini(at + 1, line.size() - 1)]
	if a == b:
		return a.distance_to(Vector2(p.x, p.z))
	return Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b).distance_to(Vector2(p.x, p.z))


func follow(p: Vector3) -> void:
	var here := Vector2(p.x, p.z)
	while at < line.size() - 2 and (here - line[at + 1]).dot(line[at + 1] - line[at]) > 0.0:
		at += 1


func done() -> bool:
	return at >= line.size() - 2


func steer(r: Rider) -> float:
	follow(r.pos)
	var here := Vector2(r.pos.x, r.pos.z)
	var way := (line[mini(at + 1, line.size() - 1)] - line[at]).normalized()
	var across := way.orthogonal() * -1.0
	var u := (here - line[at]).dot(across)
	if u * _side > swing * 0.55:
		_side = -_side
	var far := 7.0 + r.speed * 0.9
	var i := at
	var left := far + (here - line[at]).dot(way)
	while i < line.size() - 2 and left > line[i].distance_to(line[i + 1]):
		left -= line[i].distance_to(line[i + 1])
		i += 1
	var on := (line[i + 1] - line[i]).normalized()
	var to := line[i] + on * left - on.orthogonal() * swing * _side - here
	var turn := wrapf(atan2(to.x, -to.y) - r.dir, -PI, PI)
	var bend := 2.0 * sin(clampf(turn, -1.5, 1.5)) / maxf(to.length(), 1.0) * ARC
	var a := absf(bend)
	return signf(bend) * clampf((-0.3 + sqrt(0.09 + 2.8 * a)) / 1.4, 0.0, 1.0)
