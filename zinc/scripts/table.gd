class_name Table
extends RefCounted
## The playfield as data, in centimetres. x to the right, y up the table (away from the player),
## 0 at the bottom edge. The playfield proper spans x 0..48; the shooter lane runs up the right
## side, x 48..52. A real table is about 51 x 107 cm; this one is 52 x 128, longer, for a
## centre wire ramp and an upper flipper (Guillaume, 2026-12-09: bigger, more impressive tables).
##
## Every solid is a capsule (a segment with a radius, 0 for a thin wall) or a circle, so the
## physics (sim.gd) needs only one collision routine. Kinds tell the rules what was hit.

const W := 52.0
static var L := 128.0          # table length: 128 for Le Zinc, a board's `length` otherwise (set in _init)
const BALL_R := 1.35          # a real pinball is 27 mm across
const PLAY_W := 48.0          # inner right wall = shooter lane separator
const LANE_X := 50.15         # ball centre in the shooter lane
const PLUNGER_Y := 4.0        # top of the plunger tip
static var TOP := 128.0        # the head of everything there is: L, or the top of the second table (spec.surface)
static var ARC_C := Vector2(26.0, 102.0)   # the arch's centre: (26, L - ARC_R)
const ARC_R := 26.0
const DRAIN_Y := -2.0
## The mezzanine's layer: a raised second playfield (US 4,606,545, expired): its walls, targets,
## sensors and flippers are on this layer, ramps can end on it, and a ball off its open edge
## drops onto the playfield below.
const DECK := 50

## Flippers: pivot, length, pivot radius, tip radius, rest and raised angles (degrees, for the
## left flipper; the right one mirrors).
const FLIP_LEN := 7.6
const FLIP_R1 := 1.25
const FLIP_R2 := 0.62
const FLIP_REST := -30.0
const FLIP_UP := 30.0
const FLIP_L := Vector2(15.2, 15.0)
const FLIP_R := Vector2(32.8, 15.0)

## Upper flipper on the right, mid-table, worked by the right button: it shoots up the left at
## the counter ramp and the orbit.
const FLIP_U := Vector2(46.4, 54.0)
const FLIP_U_LEN := 5.8
## The upper flipper hangs almost vertical against the right wall and swings up to just under
## horizontal (Guillaume, 2026-12-09: "flipper almost vertical, on the far right").
const FLIP_U_REST := -75.0
const FLIP_U_UP := -10.0
const UGUIDE_TOP := Vector2(PLAY_W - 0.4, 58.6)
## Behind the hanging upper flipper: a slim block between it and the right wall, so no ball gets
## trapped there; the space under and left of the flipper stays open.
const UBODY := [Vector2(47.3, 52.1), Vector2(46.5, 48.9), Vector2(46.7, 47.5), Vector2(PLAY_W, 46.7)]

## The centre wireform ("le zinc", the bar top in steel): its mouth in the middle of the table,
## climbing over the menu board and the cups, crossing above the counter ramp at the top,
## and coming down the left side into the left inlane.
const WIRE_X0 := 30.4
const WIRE_X1 := 35.6
const WIRE_Y0 := 47.0
const WIRE_Y1 := 53.0
const WIRE_SENSOR_Y := 49.0
## Off the centre line, a ball wide, steep at the start (Guillaume, 2026-12-09, after the wide
## centre mouth: "too easy, I never miss it ... maybe no ramp right in front of the flippers"),
## and low, about a third of the way up like a real table's ramp ("isn't it too high"). The upper
## flipper's shot to le comptoir passes just over its roof.
const WIRE_PATH := [
	Vector3(33.0, 49.0, 0.0), Vector3(33.1, 54.0, 1.5), Vector3(34.4, 60.0, 3.0),
	Vector3(35.4, 68.0, 4.0), Vector3(34.4, 77.0, 4.7), Vector3(32.4, 85.0, 5.2),
	Vector3(29.0, 91.0, 5.6), Vector3(24.5, 95.5, 6.0),
	Vector3(19.0, 98.0, 6.2), Vector3(13.5, 99.0, 6.4), Vector3(7.8, 99.5, 6.3),
	Vector3(3.6, 96.0, 5.8), Vector3(2.5, 86.0, 5.3), Vector3(2.5, 70.0, 4.6),
	Vector3(2.6, 56.0, 3.7), Vector3(3.2, 46.0, 3.2), Vector3(4.8, 39.5, 2.0),
	Vector3(5.9, 34.0, 0.7), Vector3(6.0, 31.5, 0.2), Vector3(6.0, 29.0, 0.0),
]
const WIRE_HALF := 1.75

## A bowling pin's radius (spec.pins).
const PIN_R := 0.9
## Pop bumpers ("les tasses": three espresso cups seen from above).
const BUMPERS := [Vector2(16.0, 101.0), Vector2(28.0, 101.0), Vector2(22.0, 92.5)]
const BUMPER_R := 2.6

## Top rollover lanes C A F E: guides at x 12, 18, 24, 30, 36.
const LANE_GUIDES := [12.0, 18.0, 24.0, 30.0, 36.0]
const LANE_Y0 := 109.0
const LANE_Y1 := 116.0
const LANE_SENSOR_Y := 112.5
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
const ORBIT_Y1 := 95.5
const SPINNER_Y := 77.0

## The ramp ("le comptoir", the bar counter): its mouth on the upper left, returning over the
## top of the table and setting the ball down inside the right inlane, past its posts.
const RAMP_X0 := 6.0
const RAMP_X1 := 12.5
const RAMP_Y0 := 71.0
const RAMP_Y1 := 83.0
const RAMP_SENSOR_Y := 76.0
const RAMP_ROOF := Vector2(4.6, 89.0)
## The mouth's right wall starts higher than its left one, so it is open on the right too: a shot
## from the upper flipper (3), coming across from the right, goes in under it.
const RAMP_RIGHT_POST := Vector2(13.3, 77.0)
## The ride, in 3D (x, y, height above the playfield).
const RAMP_PATH := [
	Vector3(10.6, 75.0, 0.0), Vector3(9.6, 81.5, 0.3), Vector3(9.4, 87.0, 1.1), Vector3(10.2, 94.0, 2.6),
	Vector3(13.0, 105.0, 4.2), Vector3(19.0, 116.5, 5.0), Vector3(27.0, 120.5, 5.2),
	Vector3(35.5, 118.0, 5.2), Vector3(43.0, 109.0, 5.0), Vector3(46.6, 96.0, 4.7),
	Vector3(47.6, 82.0, 4.3), Vector3(47.8, 70.0, 3.8), Vector3(47.6, 58.0, 3.0),
	Vector3(47.3, 48.0, 2.2), Vector3(46.5, 41.5, 1.5), Vector3(44.4, 37.4, 0.9),
	Vector3(42.3, 34.6, 0.4), Vector3(42.0, 32.0, 0.15), Vector3(42.0, 29.0, 0.0),
]
const RAMP_HALF := 2.0         # half the ramp's inside width
## How hard height pulls the ball back along a ramp, cm/s² per unit of slope. Real gravity is
## 981; the table's own slope pull (Sim.G) is ~2.9x real, so this matches.
const RAMP_GV := 2200.0

## The saucer ("la caisse", the till), kicks out toward the left flipper.
const SCOOP := Vector2(40.5, 86.0)
const SCOOP_R := 1.25
const SCOOP_MAX_SPEED := 230.0
const SCOOP_KICK := Vector2(-150.0, -105.0)

## Drop targets ("les croissants"), a bank of three facing left, and a backstop.
const DROP_X := 44.6
const DROPS := [[62.5, 65.3], [65.8, 68.6], [69.1, 71.9]]

## Stand-up targets ("la carte"), three along the front of the menu board under the bumpers.
const STANDUP_Y := 79.6
const STANDUPS := [[Vector2(16.4, 79.6), Vector2(20.1, 79.6)], [Vector2(20.1, 79.6), Vector2(23.9, 79.6)],
	[Vector2(23.9, 79.6), Vector2(27.6, 79.6)]]
const BOARD := [Vector2(27.6, 79.6), Vector2(27.6, 81.2), Vector2(22.0, 84.5), Vector2(16.4, 81.2), Vector2(16.4, 79.6)]

## Toys, as outlines (no flat tops facing up: a ball could rest there).
const TILL := [Vector2(42.0, 94.9), Vector2(42.0, 88.2), Vector2(47.7, 88.2)]
## The secret door: when la caisse bursts, the espresso machine sinks into the table and a trapdoor
## opens where it stood. A ball over it drops through and comes out on le zinc's descent.
const DOOR_ZONE := Rect2(Vector2(3.0, 96.8), Vector2(7.4, 13.0))
const DOOR_OUT := Vector2(5.5, 98.6)
const ESPRESSO := [Vector2(4.6, 105.6), Vector2(4.6, 100.0), Vector2(8.8, 100.0), Vector2(8.8, 105.6), Vector2(6.7, 108.6), Vector2(4.6, 105.6)]

## Bottom corners (left; right mirrors): from the outer wall, a sharp corner, then a straight
## guide under the inlane and the flipper down to the drain, so a ball through an outlane is seen
## going to the middle. Angular on purpose to slow it (Guillaume's sketches, 2026-12-09), and only
## about a ball wide under the inlane guide and the flipper ("11 is too deep").
const CORNER := [Vector2(0.0, 22.0), Vector2(0.0, 17.2), Vector2(3.0, 16.0), Vector2(15.2, 9.6), Vector2(17.2, 7.9), Vector2(17.2, 5.5)]

## Kickback in the left outlane: straight up, hard enough to ride the orbit round the top and
## come back in (a weaker kick died in the orbit lane and fell back to the outlane: Guillaume,
## 2026-12-09, "the kickback is too weak sometimes"). tools/kick_probe.gd checks it.
const KICKBACK_V := Vector2(0.0, 320.0)

## Right upper deflector, from the gate post down-left.
var corner_r := 5.0            # a square top right corner's rounding radius (Board "corner_r")
const DEFLECT_A := Vector2(48.0, 101.0)
const DEFLECT_B := Vector2(41.5, 94.5)


class Seg:
	var layer := 0         # 0 the playfield, n ramp n-1's surface, -1 every layer
	var a: Vector2
	var b: Vector2
	var r: float
	var e: float           # restitution
	var kind: String       # wall, rubber, sling, drop, standup, gate
	var hidden := false    # solid but not drawn (a blocker under a ramp, Board: mouth_plastics false)
	var id: int
	var one_way := Vector2.ZERO   # if set: solid only from the side this normal points to
	var curve := PackedVector2Array()   # a one-way gate's whole curved flap, when this is one piece of it
	var along := -1.0      # a ramp's side wall: its distance along the ramp (only a ball near it there hits it)
	var active := true
	var front := Vector2.ZERO     # a target in a gate: a ball on its other side always knocks it down, so none stays shut in

	func _init(a_: Vector2, b_: Vector2, r_: float, e_: float, kind_: String, id_: int = -1) -> void:
		a = a_
		b = b_
		r = r_
		e = e_
		kind = kind_
		id = id_


class Circle:
	var layer := 0
	var c: Vector2
	var r: float
	var e: float
	var kind: String       # post, bumper, pin
	var id: int

	func _init(c_: Vector2, r_: float, e_: float, kind_: String, id_: int = -1) -> void:
		c = c_
		r = r_
		e = e_
		kind = kind_
		id = id_


## A line the ball crosses (lanes, spinner, ramp mouth): fires with the crossing direction.
class Sensor:
	var layer := 0
	var a: Vector2
	var b: Vector2
	var kind: String
	var id: int

	func _init(a_: Vector2, b_: Vector2, kind_: String, id_: int = -1) -> void:
		a = a_
		b = b_
		kind = kind_
		id = id_


## A ramp: a real sloped surface on its own layer. The ball goes up it on its own speed and
## rolls back down if it is too slow. pts is the smoothed centre line (x, y, height); the ball
## enters across pts[0] and leaves the layer at the far end.
class Ramp:
	var layer := 1
	var pts: Array[Vector3] = []
	var cum: PackedFloat32Array = []   # 2D distance along pts
	var half := 2.0
	var mouth_half := 3.0
	var carry_d := INF      # from here on the ball never goes slower than carry_v (spec ramp carry): up to the second table
	var carry_v := 0.0
	var taper := 7.0      # how long the mouth takes to narrow to the ramp proper
	var wire := false
	var to_deck := false  # ends on the mezzanine instead of the playfield
	var plastic_to := -1.0  # a plastic ramp that turns into a wireform at this distance (-1: one kind)
	var draw_to := -1.0     # drawn only up to this distance (it rides onto another ramp drawn already)
	var exit_keep := -1.0   # speed kept at the far end (-1: Sim.RAMP_EXIT_KEEP)
	var ring := false       # the wire ends in a ring the ball drops through, losing its speed
	var two_way := false    # its far end is an entrance too (Board: spec ramp two_way)
	var top_half := -1.0    # narrows from half to this by its highest point, and stays so (-1: no)
	var top_at := 0.0       # distance of its highest point
	var narrow := Vector2(-1.0, -1.0)   # where it narrows to top_half (spec `narrow`, cm along it)
	var fed := false        # starts inside a block, no mouth: only a branch puts a ball on it
	var branch: Array[int] = []   # its far end hands the ball to these ramps in turn (a switch)
	var branch_next := 0

	func length() -> float:
		return cum[cum.size() - 1]

	## Half-width at distance s: wide at the mouth, narrowing to the ramp proper.
	func half_at(d: float) -> float:
		var l := length()
		if two_way:
			# both ends are entrances: flared like a mouth at each end (Guillaume, 2026-12-12: ramp 3's
			# left entrance "is too narrow, the walls come together")
			return lerpf(mouth_half, half, smoothstep(0.0, taper, minf(d, l - d)))
		var h := half
		if top_half > 0.0:
			# Guillaume, 2026-12-18: ramp 1 keeps its width up the climb and narrows only near the top
			h = lerpf(half, top_half, smoothstep(narrow.x, narrow.y, d) if narrow.y > 0.0 else smoothstep(top_at * 0.55, top_at, d))
		return lerpf(mouth_half, h, smoothstep(0.0, taper, d)) - 0.4 * smoothstep(l - 7.0, l - 2.0, d)


## The second table above the arch (Board: spec.surface, LE LAGON): a smaller table with its own flippers, under its own arch
## (centre up_c, radius up_r). Its drain is a gap in the big table's arch, between x up_gap.x and up_gap.y.
var has_up := false
var up_c := Vector2.ZERO
var up_r := 20.0
var up_gap := Vector2.ZERO
var up_exit := 0.0             # a ball below this height has left it
var ramps: Array[Ramp] = []
## The mezzanine (Board: spec.deck), empty without one.
var deck := {}
var deck_z := 0.0
var deck_poly := PackedVector2Array()
## Set for a generated board (Board.build), empty for Le Zinc.
var spec: Dictionary = {}
var scoop := SCOOP
var scoop_kick := SCOOP_KICK
var scoop_light := Vector2.INF   # spec.scoop.light: where its insert sits (INF: in front of it)
var has_disc := false          # a record turning flush in the floor (spec.disc)
var disc := Vector2.ZERO
var disc_r := 0.0
var disc_spin := 0.0           # rad/s of table time, positive anticlockwise
var has_scoop := true
var lock_slots: Array[Vector2] = []   # a described board's ball lock (spec.lock): where stored balls sit
var lock_z := 2.6
var lock_vertical := false          # spec.lock.vertical: one upright tube filled from below
var lock_tilt := 0.0                # spec.lock.tilt: the tube leans this many degrees from upright
var lock_lean := Vector2(-1, 0)      # spec.lock.lean: toward this plan direction
var lock_feed := -1                  # spec.lock.feed: the stored balls leave up the tube onto this ramp
var has_upper := true
## The secret door: where it opens (a ball over it drops in), which ramp's descent it comes out
## on and near where. Le Zinc's is under the espresso machine; a generated board's under its kiosk.
var has_door := true
var door_zone := DOOR_ZONE
var door_out := DOOR_OUT
var door_ramp := 1
# a generated board's stack of wine crates over the saucer (Board "crates"): blown up by the
# trigger shots, rebuilt once the cellar behind it is collected
var has_crates := false
var crates_c := Vector2.ZERO
var crates_half := 3.4
var crate_trigger := ""      # what counts, "+"-joined: "ramp", "orbit", "drop" (a target), "bank" (cleared)
var crate_goal := 3
# Multi-stage boards (Board "stages", "walls", "toggles", "upper"):
var stages: Array = []         # [{name, sub, what, goal}]: the board changes as each goal is met
var stage_segs: Array = []     # [seg, lo, hi, style, poly]: solid only in stages lo..hi (1-based);
                               # poly: the closed outline the seg belongs to (or empty)
var drop_groups: Array = []    # [{ids, line}]: the drop targets of each bank (a described board's; line: one behind another down a lane)
var toggles: Array = []        # [{pivot, len, a, b, segs: [seg A, seg B], on, start}]: diverter flaps
var square_corner := false     # top right corner squared off (Board "corner": "square")
var upper := {}                # a flipper on the playfield in some stages: {pivot, right, len, rest, up, lo, hi}
## The lower third's shape (left side; the right mirrors): Le Zinc's constants, or a described
## board's (Board "lower", written by the board model in tools/model/).
var sep_top := Vector2(SEP_X, SEP_TOP)
var guide_a := GUIDE_A
var guide_b := GUIDE_B
var sling_a := SLING_A
var sling_b := SLING_B
var sling_c := SLING_C
var corner: Array = CORNER
var wall_r := 0.35            # wall radius (Board spec wall_r; ENSEMBLE 0.25 since 2026-12-12)
var kick_gate: Array = []     # [a, b]: the left kickback's gate on the outlane guide (Board lower.kick_gate)
var drain_x := 17.2          # the drain's left edge (the right one mirrors)
var segs: Array[Seg] = []
var circles: Array[Circle] = []
var sensors: Array[Sensor] = []


## The solid under and behind the upper flipper: its guide, the right wall, the smooth body.
static func upper_body() -> PackedVector2Array:
	var poly := PackedVector2Array([FLIP_U, UGUIDE_TOP, Vector2(PLAY_W, UGUIDE_TOP.y)])
	for i in range(UBODY.size() - 1, -1, -1):
		poly.append(UBODY[i])
	return poly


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


## The top of the cabinet, `off` outside its inside edge, from the left wall's top (x -off,
## ARC_C.y) to the right wall's: the arch, or with a square corner the left half of the arch, the
## top straight and a small rounding into the right wall.
func rim(off: float, n: int = 48) -> PackedVector2Array:
	if not square_corner:
		return arc_points(ARC_C, ARC_R + off, 180.0, 0.0, n)
	var pts := arc_points(ARC_C, ARC_R + off, 180.0, 90.0, n / 2)
	var c := Vector2(W - corner_r, ARC_C.y + ARC_R - corner_r)
	pts.append_array(arc_points(c, corner_r + off, 90.0, 0.0, 8 if corner_r <= 5.0 else int(corner_r * 2.0)))
	pts.append(Vector2(W + off, ARC_C.y))
	return pts


## The rim without the gap under the second table: one line, or the two sides of it.
func rim_pieces(off: float, n: int = 48) -> Array:
	var pts := rim(off, n)
	if not has_up:
		return [pts]
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for p in pts:
		if p.x < up_gap.x - 0.05:
			left.append(p)
		elif p.x > up_gap.y + 0.05:
			right.append(p)
	left.append(arch_at(up_gap.x, off))
	right.insert(0, arch_at(up_gap.y, off))
	return [left, right]


## The point of the arch over x.
static func arch_at(x: float, off: float = 0.0) -> Vector2:
	return Vector2(x, ARC_C.y + sqrt(maxf(0.0, pow(ARC_R + off, 2.0) - pow(x - ARC_C.x, 2.0))))


## The second table's side walls and arch, from the big table's arch on the left round to it on the right.
func up_rim(off: float = 0.0, n: int = 40) -> PackedVector2Array:
	var pts := PackedVector2Array([arch_at(up_c.x - up_r - off)])
	pts.append_array(arc_points(up_c, up_r + off, 180.0, 0.0, n))
	pts.append(arch_at(up_c.x + up_r + off))
	return pts


## This table's outline (for drawing).
func shape() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(0, 0)])
	pts.append_array(rim(0.0))
	pts.append(Vector2(W, 0))
	return pts


func _poly(pts: Variant, r: float, e: float, kind: String = "wall") -> void:
	for i in pts.size() - 1:
		segs.append(Seg.new(pts[i], pts[i + 1], r, e, kind))


func _both(fn: Callable) -> void:
	fn.call(false)
	fn.call(true)


func _init(board: Dictionary = {}) -> void:
	L = float(board.get("length", 128.0))
	ARC_C = Vector2(26.0, L - ARC_R)
	TOP = L
	if board.has("surface"):
		has_up = true
		up_c = Board.v2(board.surface.c)
		up_r = float(board.surface.r)
		up_gap = Board.v2(board.surface.gap)
		up_exit = float(board.surface.exit)
		TOP = up_c.y + up_r
	if not board.is_empty():
		spec = board
		Board.build(self, board)
		return
	# Cabinet: left wall, top arc, outer right wall (shooter lane side), plunger stop.
	_poly(PackedVector2Array([Vector2(0, -6), Vector2(0, ARC_C.y)]), 0.0, 0.45)
	_poly(arc_points(ARC_C, ARC_R, 180.0, 0.0, 48), 0.0, 0.45)
	_poly(PackedVector2Array([Vector2(W, ARC_C.y), Vector2(W, -6)]), 0.0, 0.45)
	segs.append(Seg.new(Vector2(PLAY_W, PLUNGER_Y), Vector2(W, PLUNGER_Y), 0.0, 0.1, "plunger"))
	# Shooter lane separator, its post, and the one-way gate at its top.
	segs.append(Seg.new(Vector2(PLAY_W, -6), Vector2(PLAY_W, 101.0), 0.3, 0.45, "wall"))
	circles.append(Circle.new(Vector2(PLAY_W, 101.0), 0.5, 0.45, "post"))
	var gate := Seg.new(Vector2(48.2, 101.5), Vector2(51.95, 103.6), 0.15, 0.3, "gate")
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
	var og := Seg.new(Vector2(ORBIT_X, ORBIT_Y1), Vector2(0.05, 98.5), 0.15, 0.3, "gate")
	og.one_way = Vector2(3.0, 4.55).normalized()
	segs.append(og)
	sensors.append(Sensor.new(Vector2(0, SPINNER_Y), Vector2(ORBIT_X, SPINNER_Y), "spinner"))
	sensors.append(Sensor.new(Vector2(0, 88.0), Vector2(ORBIT_X, 88.0), "orbit"))

	# Ramp mouth: two side walls and a back wall; the sensor decides if the ball goes up.
	segs.append(Seg.new(Vector2(RAMP_X0, RAMP_Y0), Vector2(RAMP_X0, RAMP_Y1), 0.4, 0.4, "wall"))
	segs.append(Seg.new(RAMP_RIGHT_POST, Vector2(RAMP_X1, RAMP_Y1), 0.4, 0.4, "wall"))
	# a roof sloping from the orbit guide down to the right, so no ball can rest on the mouth
	segs.append(Seg.new(RAMP_ROOF, Vector2(RAMP_X1, RAMP_Y1), 0.4, 0.15, "wall"))
	circles.append(Circle.new(RAMP_RIGHT_POST, 0.7, 0.7, "post"))
	circles.append(Circle.new(Vector2(RAMP_X0, RAMP_Y0), 0.7, 0.7, "post"))
	# the mouth's side walls and posts guide the ball on the floor and on the ramp alike
	segs[segs.size() - 3].layer = -1
	segs[segs.size() - 2].layer = -1
	circles[circles.size() - 1].layer = -1
	circles[circles.size() - 2].layer = -1
	var rs := Sensor.new(Vector2(RAMP_X0, RAMP_SENSOR_Y), Vector2(RAMP_X1, RAMP_SENSOR_Y), "ramp", 0)
	rs.layer = -1
	sensors.append(rs)
	_add_ramp(RAMP_PATH, RAMP_HALF, (RAMP_X1 - RAMP_X0) * 0.5 - 0.4, false, 12.0)

	# The centre wireform's mouth: side walls and posts on every layer, a pointed roof behind
	# them on the floor so balls coming down glance off it.
	for x in [WIRE_X0, WIRE_X1]:
		var sw := Seg.new(Vector2(x, WIRE_Y0), Vector2(x, WIRE_Y1), 0.4, 0.4, "wall")
		sw.layer = -1
		segs.append(sw)
		var sp := Circle.new(Vector2(x, WIRE_Y0), 0.7, 0.7, "post")
		sp.layer = -1
		circles.append(sp)
	segs.append(Seg.new(Vector2(WIRE_X0, WIRE_Y1), Vector2((WIRE_X0 + WIRE_X1) * 0.5, WIRE_Y1 + 1.6), 0.4, 0.3, "wall"))
	segs.append(Seg.new(Vector2((WIRE_X0 + WIRE_X1) * 0.5, WIRE_Y1 + 1.6), Vector2(WIRE_X1, WIRE_Y1), 0.4, 0.3, "wall"))
	var ws := Sensor.new(Vector2(WIRE_X0, WIRE_SENSOR_Y), Vector2(WIRE_X1, WIRE_SENSOR_Y), "ramp", 1)
	ws.layer = -1
	sensors.append(ws)
	_add_ramp(WIRE_PATH, WIRE_HALF, (WIRE_X1 - WIRE_X0) * 0.5 - 0.4, true, 36.0)

	# Upper flipper: a guide from the right wall feeds it. Under it a closed block runs down to
	# just above the right outlane, as the drop bank did on the shorter table: the right side
	# must not be one long chute into the outlane.
	segs.append(Seg.new(UGUIDE_TOP, FLIP_U + Vector2(0.2, 1.0), 0.35, 0.4, "wall"))
	_poly(PackedVector2Array([FLIP_U + Vector2(0.3, -1.0)] + UBODY), 0.3, 0.4)

	# La carte: the café's menu board, three stand-up targets on its front edge, a roof
	# on top so no ball rests on it.
	for i in STANDUPS.size():
		segs.append(Seg.new(STANDUPS[i][0], STANDUPS[i][1], 0.25, 0.35, "standup", i))
	_poly(BOARD, 0.25, 0.35)
	# Drop targets and their backstop.
	for i in DROPS.size():
		segs.append(Seg.new(Vector2(DROP_X, DROPS[i][0]), Vector2(DROP_X, DROPS[i][1]), 0.25, 0.3, "drop", i))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 61.6), Vector2(DROP_X + 0.9, 72.8), 0.3, 0.3, "wall"))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 72.8), Vector2(PLAY_W, 74.5), 0.3, 0.4, "wall"))
	segs.append(Seg.new(Vector2(DROP_X + 0.9, 61.6), Vector2(PLAY_W, 60.4), 0.3, 0.4, "wall"))
	circles.append(Circle.new(Vector2(DROP_X + 0.3, 61.6), 0.55, 0.6, "post"))
	circles.append(Circle.new(Vector2(DROP_X + 0.3, 72.8), 0.55, 0.6, "post"))

	# Toys: the till (cash register) under the deflector, the espresso machine top left.
	_poly(TILL, 0.25, 0.4, "toy")
	_poly(ESPRESSO, 0.25, 0.4, "espresso")

	# Lower playfield, both sides: separator, inlane guide, slingshot.
	for right in [false, true]:
		var m := func(p: Vector2) -> Vector2: return mirror(p) if right else p
		circles.append(Circle.new(m.call(Vector2(SEP_X, SEP_TOP)), 0.65, 0.75, "post"))
		# angular on purpose (Guillaume, 2026-12-09: "make these angular so they slow down the
		# ball"): the ball knocks into the corner and comes onto the flipper tamed
		var lane := PackedVector2Array([Vector2(SEP_X, SEP_TOP), GUIDE_A, GUIDE_B])
		for i in lane.size():
			lane[i] = m.call(lane[i])
		_poly(lane, 0.35, 0.3)
		var a: Vector2 = m.call(SLING_A)
		var b: Vector2 = m.call(SLING_B)
		var c: Vector2 = m.call(SLING_C)
		var side := 1 if right else 0
		segs.append(Seg.new(a, c, 0.35, 0.7, "sling", side))
		segs.append(Seg.new(a, b, 0.35, 0.5, "wall"))
		segs.append(Seg.new(b, c, 0.35, 0.5, "wall"))
		for p in [a, b, c]:
			circles.append(Circle.new(p, 0.55, 0.7, "post"))

	# Bottom corners: curved guides to the drain.
	for right in [false, true]:
		var pts := PackedVector2Array()
		for p in CORNER:
			pts.append(mirror(p) if right else p)
		_poly(pts, 0.3, 0.3)

	# Saucer and outlane sensors are areas, checked by the sim directly.
	sensors.append(Sensor.new(Vector2(0, 24.0), Vector2(SEP_X, 24.0), "outlane", 0))
	sensors.append(Sensor.new(mirror(Vector2(0, 24.0)), mirror(Vector2(SEP_X, 24.0)), "outlane", 1))
	sensors.append(Sensor.new(Vector2(SEP_X, 26.0), SLING_B + Vector2(0, 3.0), "inlane", 0))
	sensors.append(Sensor.new(mirror(Vector2(SEP_X, 26.0)), mirror(SLING_B + Vector2(0, 3.0)), "inlane", 1))


## Catmull-Rom through the control points, 6 steps per span.
static func smooth(path: Array) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in path.size() - 1:
		var p0: Vector3 = path[maxi(i - 1, 0)]
		var p1: Vector3 = path[i]
		var p2: Vector3 = path[i + 1]
		var p3: Vector3 = path[mini(i + 2, path.size() - 1)]
		for k in 6:
			var t := k / 6.0
			var t2 := t * t
			var t3 := t2 * t
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	pts.append(path[-1])
	return pts


func _add_ramp(path: Array, half: float, mouth_half: float, wire: bool, taper: float = 7.0, two_way: bool = false, top_half: float = -1.0, narrow: Vector2 = Vector2(-1.0, -1.0)) -> Ramp:
	var r := Ramp.new()
	r.taper = taper
	r.layer = ramps.size() + 1
	r.pts = smooth(path)
	r.half = half
	r.mouth_half = mouth_half
	r.wire = wire
	r.two_way = two_way     # before its walls: a two-way ramp's far end flares like a mouth
	var d := 0.0
	r.cum.append(0.0)
	var top_z := -1.0
	for i in range(1, r.pts.size()):
		d += Vector2(r.pts[i].x - r.pts[i - 1].x, r.pts[i].y - r.pts[i - 1].y).length()
		r.cum.append(d)
		if r.pts[i].z > top_z:
			top_z = r.pts[i].z
			r.top_at = d
	r.top_half = top_half
	r.narrow = narrow
	ramps.append(r)
	# its side walls, on its own layer
	for side in [-1.0, 1.0]:
		var prev := Vector2.ZERO
		for i in r.pts.size():
			var p := Vector2(r.pts[i].x, r.pts[i].y)
			var q := Vector2(r.pts[mini(i + 1, r.pts.size() - 1)].x, r.pts[mini(i + 1, r.pts.size() - 1)].y)
			var o := Vector2(r.pts[maxi(i - 1, 0)].x, r.pts[maxi(i - 1, 0)].y)
			var n: Vector2 = (q - o).normalized().orthogonal()
			var w: Vector2 = p + n * side * (r.half_at(r.cum[i]) + 0.2)
			if i > 0:
				var sg := Seg.new(prev, w, 0.2, 0.3, "wall")
				sg.layer = r.layer
				sg.along = r.cum[i]
				segs.append(sg)
			prev = w
	return r

