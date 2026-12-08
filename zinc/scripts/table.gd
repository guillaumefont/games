class_name Table
extends RefCounted
## The playfield as data, in centimetres. x to the right, y up the table (away from the player),
## 0 at the bottom edge. The playfield proper spans x 0..48; the shooter lane runs up the right
## side, x 48..52. A real table is about 51 x 107 cm; this one is 52 x 106.
##
## Every solid is a capsule (a segment with a radius, 0 for a thin wall) or a circle, so the
## physics (sim.gd) needs only one collision routine. Kinds tell the rules what was hit.

const W := 52.0
const L := 106.0
const BALL_R := 1.35          # a real pinball is 27 mm across
const PLAY_W := 48.0          # inner right wall = shooter lane separator
const LANE_X := 50.15         # ball centre in the shooter lane
const PLUNGER_Y := 4.0        # top of the plunger tip
const ARC_C := Vector2(26.0, 80.0)
const ARC_R := 26.0
const DRAIN_Y := -2.0

## Flippers: pivot, length, pivot radius, tip radius, rest and raised angles (degrees, for the
## left flipper; the right one mirrors).
const FLIP_LEN := 7.6
const FLIP_R1 := 1.25
const FLIP_R2 := 0.62
const FLIP_REST := -30.0
const FLIP_UP := 30.0
const FLIP_L := Vector2(15.2, 15.0)
const FLIP_R := Vector2(32.8, 15.0)

## Pop bumpers ("les tasses": three espresso cups seen from above).
const BUMPERS := [Vector2(16.0, 79.0), Vector2(28.0, 79.0), Vector2(22.0, 70.5)]
const BUMPER_R := 2.6

## Top rollover lanes C A F E: guides at x 12, 18, 24, 30, 36.
const LANE_GUIDES := [12.0, 18.0, 24.0, 30.0, 36.0]
const LANE_Y0 := 87.0
const LANE_Y1 := 94.0
const LANE_SENSOR_Y := 90.5
const LANE_NAMES := ["C", "A", "F", "E"]

## Slingshots (left; right mirrors): top, bottom-left, bottom-right corners. A-C is the kicker.
const SLING_A := Vector2(7.8, 31.0)
const SLING_B := Vector2(7.8, 23.0)
const SLING_C := Vector2(12.6, 21.5)

## Inlane / outlane separator and the inlane guide down to the flipper.
const SEP_X := 4.2
const SEP_TOP := 34.0
const GUIDE_A := Vector2(4.2, 20.0)
const GUIDE_B := Vector2(15.0, 16.3)

## Left orbit (the spinner lane): guide wall, one-way gate at its top, spinner line.
const ORBIT_X := 4.6
const ORBIT_Y0 := 46.0
const ORBIT_Y1 := 73.5
const SPINNER_Y := 55.0

## The ramp ("le comptoir", the bar counter): its mouth on the upper left, returning over the
## top of the table to the right inlane.
const RAMP_X0 := 6.0
const RAMP_X1 := 12.5
const RAMP_Y0 := 49.0
const RAMP_Y1 := 61.0
const RAMP_SENSOR_Y := 54.0
const RAMP_ROOF := Vector2(4.6, 67.0)
const RAMP_MIN_SPEED := 150.0
## The ride, in 3D (x, y, height above the playfield).
const RAMP_PATH := [
	Vector3(9.25, 54.0, 0.0), Vector3(9.4, 62.0, 1.8), Vector3(10.2, 72.0, 4.0),
	Vector3(13.0, 84.0, 6.2), Vector3(19.0, 95.5, 7.6), Vector3(27.0, 99.0, 8.0),
	Vector3(35.5, 96.0, 7.6), Vector3(43.0, 87.0, 6.8), Vector3(46.6, 74.0, 5.8),
	Vector3(47.6, 60.0, 4.8), Vector3(47.8, 50.0, 3.8), Vector3(47.2, 41.0, 2.6),
	Vector3(44.4, 36.0, 1.2), Vector3(42.0, 34.5, 0.3),
]
const RAMP_EXIT_V := Vector2(-6.0, -90.0)

## The saucer ("la caisse", the till), kicks out toward the left flipper.
const SCOOP := Vector2(40.5, 64.0)
const SCOOP_R := 1.25
const SCOOP_MAX_SPEED := 230.0
const SCOOP_KICK := Vector2(-150.0, -105.0)

## Drop targets ("les croissants"), a bank of three facing left, and a backstop.
const DROP_X := 44.6
const DROPS := [[40.5, 43.3], [43.8, 46.6], [47.1, 49.9]]

## Stand-up targets ("la carte"), three along the front of the menu board under the bumpers.
const STANDUP_Y := 57.6
const STANDUPS := [[Vector2(16.4, 57.6), Vector2(20.1, 57.6)], [Vector2(20.1, 57.6), Vector2(23.9, 57.6)],
	[Vector2(23.9, 57.6), Vector2(27.6, 57.6)]]
const BOARD := [Vector2(27.6, 57.6), Vector2(27.6, 59.2), Vector2(22.0, 62.5), Vector2(16.4, 59.2), Vector2(16.4, 57.6)]

## Toys, as outlines (no flat tops facing up: a ball could rest there).
const TILL := [Vector2(42.0, 72.9), Vector2(42.0, 66.2), Vector2(47.7, 66.2)]
const ESPRESSO := [Vector2(4.6, 83.6), Vector2(4.6, 78.0), Vector2(8.8, 78.0), Vector2(8.8, 83.6), Vector2(6.7, 86.6), Vector2(4.6, 83.6)]

## Kickback in the left outlane.
const KICKBACK_V := Vector2(42.0, 175.0)

## Right upper deflector, from the gate post down-left.
const DEFLECT_A := Vector2(48.0, 79.0)
const DEFLECT_B := Vector2(41.5, 72.5)


class Seg:
	var a: Vector2
	var b: Vector2
	var r: float
	var e: float           # restitution
	var kind: String       # wall, rubber, sling, drop, standup, gate
	var id: int
	var one_way := Vector2.ZERO   # if set: solid only from the side this normal points to
	var active := true

	func _init(a_: Vector2, b_: Vector2, r_: float, e_: float, kind_: String, id_: int = -1) -> void:
		a = a_
		b = b_
		r = r_
		e = e_
		kind = kind_
		id = id_


class Circle:
	var c: Vector2
	var r: float
	var e: float
	var kind: String       # post, bumper
	var id: int

	func _init(c_: Vector2, r_: float, e_: float, kind_: String, id_: int = -1) -> void:
		c = c_
		r = r_
		e = e_
		kind = kind_
		id = id_


## A line the ball crosses (lanes, spinner, ramp mouth): fires with the crossing direction.
class Sensor:
	var a: Vector2
	var b: Vector2
	var kind: String
	var id: int

	func _init(a_: Vector2, b_: Vector2, kind_: String, id_: int = -1) -> void:
		a = a_
		b = b_
		kind = kind_
		id = id_


var segs: Array[Seg] = []
var circles: Array[Circle] = []
var sensors: Array[Sensor] = []


static func mirror(p: Vector2) -> Vector2:
	return Vector2(PLAY_W - p.x, p.y)


static func arc_points(c: Vector2, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## The outline of the cabinet's inside (for drawing): left wall, arc, right wall.
static func outline() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(0, 0)])
	pts.append_array(arc_points(ARC_C, ARC_R, 180.0, 0.0, 48))
	pts.append(Vector2(W, 0))
	return pts


func _poly(pts: Variant, r: float, e: float, kind: String = "wall") -> void:
	for i in pts.size() - 1:
		segs.append(Seg.new(pts[i], pts[i + 1], r, e, kind))


func _both(fn: Callable) -> void:
	fn.call(false)
	fn.call(true)


func _init() -> void:
	# Cabinet: left wall, top arc, outer right wall (shooter lane side), plunger stop.
	_poly(PackedVector2Array([Vector2(0, -6), Vector2(0, ARC_C.y)]), 0.0, 0.45)
	_poly(arc_points(ARC_C, ARC_R, 180.0, 0.0, 48), 0.0, 0.45)
	_poly(PackedVector2Array([Vector2(W, ARC_C.y), Vector2(W, -6)]), 0.0, 0.45)
	segs.append(Seg.new(Vector2(PLAY_W, PLUNGER_Y), Vector2(W, PLUNGER_Y), 0.0, 0.1, "plunger"))
	# Shooter lane separator, its post, and the one-way gate at its top.
	segs.append(Seg.new(Vector2(PLAY_W, -6), Vector2(PLAY_W, 79.0), 0.3, 0.45, "wall"))
	circles.append(Circle.new(Vector2(PLAY_W, 79.0), 0.5, 0.45, "post"))
	var gate := Seg.new(Vector2(48.2, 79.5), Vector2(51.95, 81.6), 0.15, 0.3, "gate")
	gate.one_way = Vector2(-2.1, 3.75).normalized()
	segs.append(gate)
	# Upper right deflector.
	segs.append(Seg.new(DEFLECT_A, DEFLECT_B, 0.35, 0.5, "wall"))
	circles.append(Circle.new(DEFLECT_B, 0.6, 0.7, "post"))

	# Top lanes.
	for x in LANE_GUIDES:
		segs.append(Seg.new(Vector2(x, LANE_Y0), Vector2(x, LANE_Y1), 0.35, 0.5, "wall"))
		circles.append(Circle.new(Vector2(x, LANE_Y1), 0.6, 0.6, "post"))
		circles.append(Circle.new(Vector2(x, LANE_Y0), 0.6, 0.7, "post"))
	for i in 4:
		sensors.append(Sensor.new(Vector2(LANE_GUIDES[i], LANE_SENSOR_Y), Vector2(LANE_GUIDES[i + 1], LANE_SENSOR_Y), "lane", i))

	# Pop bumpers.
	for i in BUMPERS.size():
		circles.append(Circle.new(BUMPERS[i], BUMPER_R, 0.6, "bumper", i))

	# Left orbit: guide wall, gate at its top (one way: up only), spinner.
	segs.append(Seg.new(Vector2(ORBIT_X, ORBIT_Y0), Vector2(ORBIT_X, ORBIT_Y1), 0.35, 0.45, "wall"))
	circles.append(Circle.new(Vector2(ORBIT_X, ORBIT_Y0), 0.6, 0.7, "post"))
	var og := Seg.new(Vector2(ORBIT_X, ORBIT_Y1), Vector2(0.05, 76.5), 0.15, 0.3, "gate")
	og.one_way = Vector2(3.0, 4.55).normalized()
	segs.append(og)
	sensors.append(Sensor.new(Vector2(0, SPINNER_Y), Vector2(ORBIT_X, SPINNER_Y), "spinner"))
	sensors.append(Sensor.new(Vector2(0, 66.0), Vector2(ORBIT_X, 66.0), "orbit"))

	# Ramp mouth: two side walls and a back wall; the sensor decides if the ball goes up.
	segs.append(Seg.new(Vector2(RAMP_X0, RAMP_Y0), Vector2(RAMP_X0, RAMP_Y1), 0.4, 0.4, "wall"))
	segs.append(Seg.new(Vector2(RAMP_X1, RAMP_Y0), Vector2(RAMP_X1, RAMP_Y1), 0.4, 0.4, "wall"))
	# a roof sloping from the orbit guide down to the right, so no ball can rest on the mouth
	segs.append(Seg.new(RAMP_ROOF, Vector2(RAMP_X1, RAMP_Y1), 0.4, 0.15, "wall"))
	circles.append(Circle.new(Vector2(RAMP_X1, RAMP_Y0), 0.7, 0.7, "post"))
	circles.append(Circle.new(Vector2(RAMP_X0, RAMP_Y0), 0.7, 0.7, "post"))
	sensors.append(Sensor.new(Vector2(RAMP_X0, RAMP_SENSOR_Y), Vector2(RAMP_X1, RAMP_SENSOR_Y), "ramp"))

	# La carte: the café's menu board, three stand-up targets on its front edge, a roof
	# on top so no ball rests on it.
	for i in STANDUPS.size():
		segs.append(Seg.new(STANDUPS[i][0], STANDUPS[i][1], 0.25, 0.35, "standup", i))
	_poly(BOARD, 0.25, 0.35)
	# Drop targets and their backstop.
	for i in DROPS.size():
		segs.append(Seg.new(Vector2(DROP_X, DROPS[i][0]), Vector2(DROP_X, DROPS[i][1]), 0.25, 0.3, "drop", i))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 39.6), Vector2(DROP_X + 0.9, 50.8), 0.3, 0.3, "wall"))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 50.8), Vector2(PLAY_W, 52.5), 0.3, 0.4, "wall"))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 39.6), Vector2(PLAY_W, 38.4), 0.3, 0.4, "wall"))
	circles.append(Circle.new(Vector2(DROP_X + 0.3, 39.6), 0.55, 0.6, "post"))
	circles.append(Circle.new(Vector2(DROP_X + 0.3, 50.8), 0.55, 0.6, "post"))

	# Toys: the till (cash register) under the deflector, the espresso machine top left.
	_poly(TILL, 0.25, 0.4, "toy")
	_poly(ESPRESSO, 0.25, 0.4, "toy")

	# Lower playfield, both sides: separator, inlane guide, slingshot.
	for right in [false, true]:
		var m := func(p: Vector2) -> Vector2: return mirror(p) if right else p
		segs.append(Seg.new(m.call(Vector2(SEP_X, GUIDE_A.y)), m.call(Vector2(SEP_X, SEP_TOP)), 0.35, 0.5, "wall"))
		circles.append(Circle.new(m.call(Vector2(SEP_X, SEP_TOP)), 0.65, 0.75, "post"))
		segs.append(Seg.new(m.call(GUIDE_A), m.call(GUIDE_B), 0.35, 0.3, "wall"))
		var a: Vector2 = m.call(SLING_A)
		var b: Vector2 = m.call(SLING_B)
		var c: Vector2 = m.call(SLING_C)
		var side := 1 if right else 0
		segs.append(Seg.new(a, c, 0.35, 0.7, "sling", side))
		segs.append(Seg.new(a, b, 0.35, 0.5, "wall"))
		segs.append(Seg.new(b, c, 0.35, 0.5, "wall"))
		for p in [a, b, c]:
			circles.append(Circle.new(p, 0.55, 0.7, "post"))

	# Saucer and outlane sensors are areas, checked by the sim directly.
	sensors.append(Sensor.new(Vector2(0, 24.0), Vector2(SEP_X, 24.0), "outlane", 0))
	sensors.append(Sensor.new(mirror(Vector2(0, 24.0)), mirror(Vector2(SEP_X, 24.0)), "outlane", 1))
	sensors.append(Sensor.new(Vector2(SEP_X, 26.0), SLING_B + Vector2(0, 3.0), "inlane", 0))
	sensors.append(Sensor.new(mirror(Vector2(SEP_X, 26.0)), mirror(SLING_B + Vector2(0, 3.0)), "inlane", 1))


## Ramp path length (cm) and the point at distance s along it.
static func ramp_length() -> float:
	var l := 0.0
	for i in RAMP_PATH.size() - 1:
		l += (RAMP_PATH[i + 1] - RAMP_PATH[i]).length()
	return l


static func ramp_point(s: float) -> Vector3:
	for i in RAMP_PATH.size() - 1:
		var a: Vector3 = RAMP_PATH[i]
		var b: Vector3 = RAMP_PATH[i + 1]
		var l := (b - a).length()
		if s <= l:
			return a.lerp(b, s / l)
		s -= l
	return RAMP_PATH[-1]
