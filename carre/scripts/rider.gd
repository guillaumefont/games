class_name Rider
extends RefCounted
## One rider loose on the mountain, on a snowboard, on skis, or on skis under a small wing (`kit`). No nodes, same inputs give the same run at 60 Hz.
##
## One input, `steer` (-1 left .. +1 right), sets how far the board tips on edge. An edged board draws an arc, tighter
## the more it is tipped. The snow only holds so much (`HOLD`, more when the ground presses back in a hollow, less over
## a crest): ask for more and the tail slides out, which costs speed. A clean arc packs snow under the board (`charge`);
## rolling over to the other edge gives it back as a push forward. So linked, clean arcs are the fast way down.
##
## Lifting the thumb (`pop`) springs the rider up: half a metre on plain snow, more off a lip. Nothing bends the
## flight, only turns the rider over and round. There is no brake: carving across the hill is what slows you.
## Snow is groomed, deep, scoured to ice or gone to rock; there are drops, trees, falls, skating
## on the flat.

enum { BOARD, SKIS, WING }

const G := 9.81
const EDGE_DAMP := 0.82
const GRIP := 14.5                    # m/s2 of sideways push that counts as a full turn
const STAND := 0.10                   # slope on which they can stand still
const GLIDE := 0.034                  # snow friction
const AIR := 0.0040                   # air drag
const TUCK := 0.0007                  # less of it with hands off
const SLIDE := 11.0                   # braking of a full slide (m/s2)
const REBOUND := 2.8                  # m/s from a fully charged arc
const FAST := 27.0                    # no push above this
const ABSORB := -3.6                  # g's under which the board leaves the snow with the legs pressing
const LATE := 0.14                    # a pop this long after leaving a lip still counts (s)
const NET_HIGH := 2.4                 # over this nets are cleared (m)
const NET_PULL := 34.0                # how a slack net holds a rider: harder the deeper they are in it (1/s2),
const NET_DRAG := 5.0                 # and the faster they go (1/s)
const NET_DEEP := 1.7                 # and no further than this (m)
const BUMP_FALL := 7.5                # m/s between two riders that knocks the hit one down
const BODY := 0.5                     # a rider's half width when they touch (m)
const DEEP := 0.55                    # m of soft snow where it is deepest
const FLOAT := 13.0                   # m/s at which the board planes on top of it
const TRUNK := 0.28                   # half a rider, squeezing past a trunk (m)
const JUMP := 3.1                     # m/s up from a lifted thumb, half a metre of air: a strong rider's ollie
const BIG := 3.7                      # and at a lip, on top of what the lip gives
const KNEES := 0.42                   # s of air a kicker or a ledge of a run gives when only ridden over, the legs swallowing the rest
const KNEES_FAST := 0.012             # and more of it for each m/s
const REACH := 0.35                   # s past the lip that legs still reach the snow for
const PULL := 24.0                    # and how hard they bring the board back down to it (m/s2)
const CLEAR := 0.45                   # m they leave under it, so the board does fly
const SPRUNG := 1.25                  # s of air, for a jump off one, past which legs and air take their share too
const SPRUNG_GIVE := 0.42             # all but this part
const HARD := 9.4                     # m/s square into packed snow that knees can take: a fall of 4.5 m
const SOFT := 4.0                     # and more into deep snow
const READY := 4.0                     # and more yet off one only ridden over: that never throws anyone down
const TWIST := 6.6                    # rad/s of a full spin, about one turn a second
const FLIP := 6.0                     # and of a somersault
const WIND_UP := 5.0                  # how fast a turn gets going under the thumb (1/s)
const OPEN_UP := 4.5                  # and dies away once let go, arms and legs out. Nothing brings it round for them
const OFF := 0.85                     # rad out of line across the snow a landing forgives: about 50 degrees
const OVER := 0.60                    # and head over heels, about 35
const STILL := 0.05                   # each rad/s left of a turn at touchdown counts as this many rad more
const ROLL_STOP := 4.6                # and one that rolls down through it
const ROLL_KEEP := 0.62               # of their speed a rider thrown by a landing goes on rolling with, at most ROLL_FAST
const ROLL_FAST := 10.0
const SHED := 7.0                     # m/s at a fall that open the bindings of skis
const STOP := 25.0                    # m/s2 that a body lying in the snow stops at
const LEAVE := -0.12                  # g's under which the board leaves the snow: a rider out here lets it fly
const SEEN := 0.18                    # m of air it has to be worth, a quarter of a second on
const TIGHT := 8.0                    # arc of a fully tipped board out here (m)
const HOLD := 17.5                    # and what the snow holds of it (m/s2)
const QUICK := 10.0                   # and how fast it rolls over
const SKID := 0.62                    # rad a board drifts at most: a full thumb still carves
const PUSH := 1.5                     # m/s that the thumb's way from the middle to one side gives where it is flat
const CRAWL := 2.2                    # m/s that a thumb only held makes there (Guillaume, 2026-12-29: "take my time and slowly crawl")
const PUSH_HARD := 9.0                # and the most of it in a second
const PUSH_MAX := 12.0                # it gives nothing any more from here (m/s)
const PUSH_UP := 5.5                  # up a climb of 12 degrees from here,
const PUSH_STEEP := 1.7               # and up one of 45, where skis go up in a V and a board is kicked in step by step
const CLIMB := 0.60                   # the steepest that can be climbed: the normal's y, about 53 degrees; steeper than that is rock
const TIRED := 1.6                    # how fast a step up a steep climb is over (1/s)
const WAG := 0.42                    # how far the legs swing the board either way while pushing (rad)
const STROKE := 0.30                  # a swing of the thumb this long, and back, is a push to see and to hear

const SKI_QUICK := 1.35               # skis go from edge to edge faster than a board, one leg after the other,
const SKI_HOLD := 1.06                # hold a little better,
const SKI_TIGHT := 1.12               # draw longer arcs,
const SKI_SKID := 0.75                # and drift less
const WIND := 6.5                     # m/s that fill the wing: from here it carries a jump
const WING_LIFT := 0.0167              # of the wing with the thumb down (m/s2 for each (m/s)2): 0.3 of what its 10 m2 make of the wind, for 90 kg,
const WING_DROP := 0.0040              # and with the thumb off it, or pulled down: hardly any
const WING_MOST := [0.88, 0.60]       # of what would hold them over the slope for good: near the snow, where they come in softly, and high up.
const WING_HIGH := [2.0, 9.0]         # m. So every flight comes down by itself
const WING_DRAG := 0.0061             # what the two of them cost in the air, the same as on the snow without its friction,
const WING_PAY := 2.2                 # and what the lift costs on top: the slower, the more
const WING_PAY_TURN := 0.6            # the same for the pull to a side
const WING_TURN := 9.0                # m/s2 to a side with the thumb there
const WING_JUMP := 3.6                # m/s up from a lifted thumb,
const WING_BIG := 4.9                 # and off a ramp
const BANK := 0.95                    # rad it tips with the thumb at the side
const LOFT := [0.60, 0.88]            # how hard a turn on the snow has to be for the wing to begin to pick them up out of it, and to do so,
const LOFT_WIND := [8.5, 13.0]        # and how fast (m/s)
const LOFT_HIGH := 1.15               # m their skis are off the snow then
const LOFT_TURN := 14.0               # m/s2 of the turn they go on with: as sharp as the one on the skis
const LOFT_RISE := 2.4                # m/s up as they swing back under it out of a long one

var kit := BOARD
var flying := false                   # on the wing
var float_ := true                   # the thumb is down: the wing carries them; let go, and it drops them
var loft := 0.0                       # how much it is holding them up in a hard turn, 0 .. 1
var bank := 0.0                       # rad, right +
var mountain: Mountain
var pos := Vector3.ZERO               # on the snow's surface (or above it in the air)
var vel := Vector3.ZERO
var speed := 0.0
var dir := 0.0                        # where the rider goes (rad, right +)
var slip := 0.0                       # how far the board points off it
var edge := 0.0                       # -1 .. 1
var edge_v := 0.0
var load := 1.0                       # g's under the feet
var side := 0.0                       # sideways push of the edges (m/s2, right +)
var charge := 0.0
var press := 0.0                      # 0 .. 1: the thumb pulled down, legs pressing the board into the snow
var air := false
var air_time := 0.0
var down := 0.0                       # time left on the ground after a fall
var time := 0.0
var top_speed := 0.0
var pace := 1.35                      # times the drag on the snow: how the others are held back
var snow := Color(0, 0, 1, 0)         # rock, powder, groomed, ice underfoot
var tarmac := 0.0                     # and how much of it is a road, 0 .. 1
var spin := 0.0                       # turned in the air (rad, right +)
var spin_v := 0.0
var twist := 0.0                      # what the thumb asks of it, set before each step
var flip := 0.0                       # somersaults (rad, forward +)
var flip_v := 0.0
var tumble := 0.0                     # what the thumb asks of those
var thrown := false                   # this air came off a lip or a drop, not off flat snow
var skated := 0.0                     # the side of a push along the flat, in the step it is made
var switched := false                 # riding the other foot first, after half a turn; on skis backwards, for a moment
var _round := 0.0                     # on skis: how far they are still turned round (rad), and for how long they stay so (s)
var _backwards := 0.0
var takeoff := Vector3.ZERO
var hit := ""                         # what the last fall was: "tree", "net", "wall", "landing", "snow"
var brushed := 0.0                    # went through a tree's branches
var landed := 0.0                     # impact m/s, in the step it happens; so are the next ones
var released := 0.0                   # charge given back
var popped := 0.0                     # m/s jumped up
var netted := 0.0                     # m/s into a net
var net := []                         # the one they hang in: [from, to, hard]
var net_out := Vector2.ZERO           # square through it, away from the run
var net_in := 0.0                     # and how far they have pushed it (m)
var _net_hit := 0.0
var _net_done := false                # it has stopped them, and springs back
var bumped := 0.0                     # m/s into another rider
var landed_spin := 0.0                # half turns of a landing held, for this step
var landed_flip := 0.0                # and somersaults
var landed_air := 0.0                 # seconds and metres of it
var landed_far := 0.0
var flew := 0.0                       # seconds on the wing, in the step they come down
var landed_drop := 0.0
var scraped := 0.0                    # over bare rock, 0 .. 1
var sunk := 0.0                       # how deep the board rides under the surface (m)
var trod := 0.0                       # 0 .. 1: how far the snow here has been ridden down already, set before each step
var _turn := 0.0                      # side of the arc being charged
var _normal := Vector3.UP
var _can_pop := true
var _reach := 0.0                     # how long after a lip only ridden over the legs still work
var _long := 0.0                      # and the time in the air they make of it
var _sprung := 0.0                    # m/s of the jump that left the snow, if it was one
var _sink_v := 0.0
var _carry := 1.0                     # how much of its lift the wing gives just now
var rails: Rails                      # what there is to slide on
var rail: Rails.One                   # and the one underfoot
var slid := 0.0                       # m of a slide that ended in this step
var slid_on := ""
var slid_turn := 0.0                  # and how far across the board stood (rad)
var _rail_at := 0.0
var _rail_from := 0.0
var sway := 0.0                       # where the legs have swung the board, -1 left .. 1 right, following the thumb
var work := 0.0                       # and how much of that movement there is, 0 .. 1
var pushing := 0.0                    # 1 while the thumb swings to push along, dying away after it
var chest := 1.0                      # the side a snowboarder looks to: 1 right, -1 left
var steps := 0.0                      # the same where it is steep: how much they walk up it rather than slide
var _climbing := 0.0                  # how much the pushing legs keep the hill from turning the board, 0 .. 1
var _thumb := 0.0                     # where it was a step ago, and how far down
var _pull := 0.0
var _turned := 0.0                    # where it last turned back, and which way it goes
var _swing := 0.0
var _even := 0.0                      # the middle it swings about: that still steers
var _was := Vector3.ZERO


func _init(m: Mountain) -> void:
	mountain = m
	put(Vector3(0, 0, 60), 0.0, 0.0)


static func _along(angle: float, n: Vector3) -> Vector3:
	var f := Vector3(sin(angle), 0.0, -cos(angle))
	f.y = -(f.x * n.x + f.z * n.z) / n.y
	return f.normalized()


## Stands the rider on the snow, looking along `way`.
func put(at: Vector3, way: float, v: float) -> void:
	mountain.level = at.y if at.y != 0.0 else Mountain.LOW
	pos = mountain.on(at.x, at.z)
	dir = way
	_normal = mountain.normal(pos.x, pos.z)
	speed = v
	vel = _along(dir, _normal) * v
	slip = 0.0
	edge = 0.0
	edge_v = 0.0
	load = 1.0
	side = 0.0
	charge = 0.0
	press = 0.0
	air = false
	air_time = 0.0
	down = 0.0
	rolling = false
	shed = false
	_round = 0.0
	if kit != BOARD:
		switched = false
	_level()
	rail = null
	net = []
	flying = false
	_climbing = 0.0
	steps = 0.0
	bank = 0.0
	_reach = 0.0
	_sprung = 0.0
	_can_pop = true


func heading() -> float:
	return dir + slip + spin + wag() + _round - (1.25 * steps * chest if kit == BOARD else 0.0)      # up a steep climb the board goes in crosswise


## Landed the other way round. On skis they ride backwards for a moment and then swing round to look ahead (Guillaume,
## 2026-12-29, of a skier who had gone backwards ever since a half turn: "What's happening").
func _other_way() -> void:
	switched = not switched
	if kit != BOARD:
		_round = wrapf(_round + (PI - 0.001) * (-1.0 if landed_spin > 0.0 else 1.0), -PI, PI)
		switched = absf(_round) > PI * 0.5
		_backwards = 0.45


func _face_ahead(dt: float) -> void:
	if _round == 0.0 or air and _backwards > 0.0 or rail or down > 0.0:
		return
	_backwards -= dt
	if _backwards <= 0.0:
		_round = move_toward(_round, 0.0, dt * clampf(absf(_round) * 7.0, 0.6, 6.0))
		switched = absf(_round) > PI * 0.5


## The board swung off its way by the legs, to push along the flat (rad).
func wag() -> float:
	return sway * work * WAG * (1.0 if kit == BOARD else 0.3)


## How far the board stands across the way it goes (rad).
func askew() -> float:
	return slip + wag()


func depth() -> float:
	return lerpf(0.09, DEEP, snow.g) * (1.0 - 0.9 * maxf(snow.r, snow.a)) * (1.0 - tarmac)


func normal() -> Vector3:
	return _normal


## How much of a lip is just ahead: 0 on plain snow, 1 where the ground drops away.
func lip() -> float:
	if air:
		return 1.0
	var f := _along(dir, _normal)
	var best := 0.0
	for d: float in [3.0, 6.0, 9.0]:
		var gap := pos.y + f.y * d - mountain.height(pos.x + f.x * d, pos.z + f.z * d)
		best = maxf(best, gap / (0.5 + 0.11 * d))
	return smoothstep(0.25, 1.0, best)


func step(dt: float, steer: float, pop := false, down_ := 0.0) -> void:
	press = down_
	_face_ahead(dt)
	landed = 0.0
	released = 0.0
	popped = 0.0
	netted = 0.0
	bumped = 0.0
	brushed = 0.0
	landed_spin = 0.0
	landed_flip = 0.0
	landed_air = 0.0
	flew = 0.0
	skated = 0.0
	slid = 0.0
	hit = ""
	time += dt
	mountain.level = pos.y
	snow = mountain.ground(pos.x, pos.z)
	tarmac = mountain.tarmac(pos.x, pos.z)
	if rail:
		_grind(dt, steer, pop)
		return
	if pop and (speed > crawl + 0.4 or air or Vector2(_normal.x, _normal.z).length() > STAND):       # a crawl is stopped, not jumped out of
		_pop()
	if down > 0.0:
		_tumble(dt)
		_hang_in(dt)
		return
	if not air:
		steer = _push(steer, dt)
	_swing_legs(steer if air else _thumb, dt)
	var quick := QUICK * (1.0 if kit == BOARD else SKI_QUICK)
	edge_v += ((steer - edge) * quick * quick - 2.0 * EDGE_DAMP * quick * edge_v) * dt
	edge = clampf(edge + edge_v * dt, -1.0, 1.0)
	_was = pos
	if kit == WING:
		_lofted(dt)
	if flying:
		_soar(steer, dt)
	elif air:
		_fly(dt)
	else:
		_ride(dt)
	if rails and down <= 0.0 and not flying:
		var r := rails.catch(pos, vel, air)
		if r:
			_mount(r)
			return
	_meet_net(dt)
	_meet_things()
	_keep_on_deck()
	top_speed = maxf(top_speed, speed)


## The board on its edges, on whatever snow this is.
func _ride(dt: float) -> void:
	var n := _normal
	var fwd := _along(dir, n)
	var right := fwd.cross(n)
	var pull := Vector3(0, -G, 0)
	pull -= n * pull.dot(n)
	var v := maxf(speed, 3.0)
	var soft := snow.g * (1.0 - 0.7 * trod)              # an old line is packed: quicker, and it holds
	var planing := smoothstep(2.0, FLOAT, speed)
	# the board rides on a spring of snow: pressed in by a turn or a landing, it comes back up
	var rest := depth() * lerpf(0.7, 0.30, planing) * clampf(0.35 + 0.65 * load, 0.4, 1.7) * (1.0 - 0.6 * trod)
	_sink_v += ((rest - sunk) * 90.0 - _sink_v * 9.0) * dt
	sunk = clampf(sunk + _sink_v * dt, 0.0, depth())

	var tip := absf(edge)
	# deep snow turns the board on its whole base: rounder, slower arcs that never quite let go
	var want := signf(edge) * tip * (0.3 + 0.7 * tip) / lerpf(TIGHT * (1.0 if kit == BOARD else SKI_TIGHT), 9.5, soft) * v * v
	var gravity := pull.dot(right) * (1.0 - _climbing)
	var ask := want - gravity * lerpf(0.4, 1.0, tip)
	var hold := HOLD * (1.0 if kit == BOARD else SKI_HOLD) * clampf(load, 0.25, 2.2) * (1.0 - 0.18 * soft) * (1.0 - 0.52 * snow.a) * (1.0 - 0.5 * snow.r)
	side = clampf(ask, -hold, hold)
	var over := maxf(absf(ask) - hold, 0.0) / GRIP
	var slide := signf(ask) * SKID * (1.0 if kit == BOARD else SKI_SKID) * (1.0 - exp(-over * lerpf(0.8, 0.45, soft)))
	slip = lerpf(slip, slide, 1.0 - exp(-(7.0 if absf(slide) > absf(slip) else 4.5) * dt))
	dir = wrapf(dir + (side + gravity) / v * dt, -PI, PI)
	# come to a stop looking up or across the hill: the nose swings down it again, whatever the thumb does
	var hill := Vector2(n.x, n.z).length()
	if not scoot and speed < crawl + 0.4 and hill < STAND:
		speed = move_toward(speed, 0.0, 2.5 * dt)           # no thumb, no slope to speak of: they stand where they are
	elif speed < 2.5 and hill > 0.04:
		dir = lerp_angle(dir, atan2(n.x, -n.z), minf(3.0 * smoothstep(2.5, 0.5, speed) * smoothstep(0.04, 0.15, hill) * dt, 1.0) * (1.0 - _climbing))

	var a := pull.dot(fwd) * (1.0 - _climbing) - TIRED * speed * _climbing * smoothstep(0.12, 0.4, hill)
	var c := AIR - (TUCK if tip < 0.15 else 0.0) + (0.0012 if kit == WING else 0.0)
	a -= (GLIDE * lerpf(1.0, 0.7, snow.a)) * G * maxf(load, 0.0) * (1.0 if speed > 0.05 else 0.0) + c * speed * speed * pace
	# pushing snow aside: much of it until the board planes, and again when it is laid into a turn
	a -= soft * speed * (0.050 + 0.15 * (1.0 - planing) + 0.050 * (side / GRIP) * (side / GRIP))
	a -= SLIDE * lerpf(1.0, 1.25, soft) * (1.0 - 0.45 * snow.a) * sin(absf(slip)) * minf(speed / 6.0, 1.0)
	scraped = smoothstep(0.45, 0.8, snow.r) * minf(speed / 6.0, 1.0)
	a -= 5.5 * scraped
	if _climbing > 0.5 and not scoot and speed < 0.05:
		pass                                             # resting on the way up, dug in
	elif scoot or speed > 0.05 or hill >= STAND:
		speed = maxf(speed + a * dt, 0.0)

	var clean := 1.0 - smoothstep(0.08, 0.3, absf(slip))
	if tip > 0.22:
		if _turn != 0.0 and signf(edge) != _turn:
			released = charge
			speed += charge * REBOUND * (1.0 - smoothstep(FAST - 6.0, FAST, speed)) * (1.0 - 0.4 * soft)
			charge = 0.0
		_turn = signf(edge)
		charge = clampf(charge + (absf(side) / GRIP * 1.35 * clean - 0.9 * (1.0 - clean)) * dt, 0.0, 1.0)
	else:
		charge = maxf(charge - 0.8 * dt, 0.0)
	var before := vel
	vel = _along(dir, n) * speed
	var next := pos + vel * dt
	var m := mountain.normal(next.x, next.z)
	var push := (G * n.y - vel.dot(m - n) / dt) / G
	if push < lerpf(LEAVE, ABSORB, press) and speed > 5.0 and _worth(next) or n.y < 0.42 and speed > 3.0:
		air = true
		air_time = 0.0
		takeoff = pos
		thrown = true
		_level()
		load = 0.0
		side = 0.0
		if before.length() > 1.0:
			vel = before.normalized() * speed
		_take_off()
		_reach = REACH if snow.b > 0.6 else 0.0          # on a run; a drop off it is a drop
		_long = (KNEES + KNEES_FAST * speed) * (1.0 - 0.6 * press)
		pos += vel * dt
		return
	load = lerpf(load, clampf(push, 0.0, 3.0), 1.0 - exp(-14.0 * dt))
	pos = next
	pos.y = mountain.height(pos.x, pos.z)
	_normal = m


## Up on a box or a rail.
func _mount(r: Rails.One) -> void:
	if air:                                  # what was turned on the way there counts as landed
		if absf(flip - roundf(flip / TAU) * TAU) > OVER:
			_crash("landing")
			return
		landed_spin = roundi(spin / PI)
		landed_flip = roundi(flip / TAU)
		landed_air = air_time
		landed_far = Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length()
		landed_drop = maxf(takeoff.y - pos.y, 0.0)
		if int(landed_spin) % 2 != 0:
			_other_way()
		landed = 2.0
	else:
		popped = 0.6
	rail = r
	_rail_at = maxf(Vector2(pos.x - r.a.x, pos.z - r.a.z).dot(r.flat), 0.0)
	_rail_from = _rail_at
	slid_turn = 0.0
	air = false
	_level()
	side = 0.0
	edge = 0.0
	edge_v = 0.0
	load = 1.0
	charge = 0.0
	speed = maxf(vel.dot(r.way), 3.0)


## Sliding along it. The thumb to one side turns the board across; lifting it jumps off.
func _grind(dt: float, steer: float, pop: bool) -> void:
	var r := rail
	speed = maxf(speed + (-G * r.way.y - 0.05 * G) * dt, 2.5)
	_rail_at += speed * dt
	pos = r.a + r.way * _rail_at + (pos - r.a - r.way * _rail_at).slide(r.way) * exp(-14.0 * dt)
	vel = r.way * speed
	dir = atan2(r.way.x, -r.way.z)
	slip = lerpf(slip, clampf(steer * 1.8, -1.5, 1.5), 1.0 - exp(-9.0 * dt))
	slid_turn = maxf(slid_turn, absf(slip))
	_normal = r.way.cross(Vector3.UP).cross(r.way).normalized()
	if _rail_at < r.length and not pop:
		return
	slid = _rail_at - _rail_from
	slid_on = r.name
	rail = null
	_reach = 0.0
	air = true
	air_time = 0.0
	takeoff = pos
	thrown = true
	load = 0.0
	_can_pop = false
	if pop:
		vel.y += JUMP
		popped = 1.0
		_sprung = 1.0


## A jump far longer than anyone would hold is cut down: takes away as much of the way up as makes it that much shorter.
func _swallow(most: float, give: float) -> void:
	var whole := _flight(vel)
	if whole <= most:
		return
	var want := most + (whole - most) * give
	var little := 0.0
	var much := 8.0
	for i in 7:
		var half := (little + much) * 0.5
		if _flight(vel - Vector3(0, half, 0)) > want:
			little = half
		else:
			much = half
	vel.y -= little


## Seconds in the air, leaving here at `v`.
func _flight(v: Vector3) -> float:
	var t := 0.0
	while t < 4.0:
		t += 0.07
		var q := pos + v * t - Vector3(0, 0.5 * G * t * t, 0)
		if q.y < mountain.height(q.x, q.z):
			break
	return t


## Is there air under the way it is going? Small ripples are for the knees.
func _worth(p: Vector3) -> bool:
	const T := 0.25
	var q := p + vel * T - Vector3(0, 0.5 * G * T * T, 0)
	return q.y - mountain.height(q.x, q.z) > lerpf(SEEN, 0.5, press)


## How far over the snow it will be in a moment.
func _over_in(t: float) -> float:
	var q := pos + vel * t - Vector3(0, 0.5 * G * t * t, 0)
	return q.y - mountain.height(q.x, q.z)


func _level() -> void:
	spin = 0.0
	spin_v = 0.0
	flip = 0.0
	flip_v = 0.0


## The thumb came up: a real jump, and off a lip or just after it a big one.
func _pop() -> void:
	if not _can_pop or down > 0.0 or (air and air_time > LATE and loft < 0.3):
		return
	var edge_ := lip()
	popped = lerpf(JUMP, BIG, edge_) if kit != WING or speed < WIND else lerpf(WING_JUMP, WING_BIG, edge_)
	if not air or loft > 0.3:
		if not air:
			popped *= 1.0 - 0.2 * snow.g              # deep snow gives way under the push
		takeoff = pos
		thrown = edge_ > 0.35
		_level()
	vel += _normal * popped
	_take_off()
	if not flying:
		_swallow(SPRUNG, SPRUNG_GIVE)
	_sprung = popped
	_reach = 0.0
	air = true
	air_time = 0.0
	load = 0.0
	side = 0.0
	_can_pop = false


## One way of turning in the air. A thumb held over keeps it going; let go, and it dies away wherever it has got to.
## Whether that is on the board or on the head is for the rider to judge. Gives the new speed.
static func _whirl(v: float, ask: float, fast: float, dt: float) -> float:
	if ask == 0.0:
		return v * exp(-OPEN_UP * dt)
	return lerpf(v, ask * fast, 1.0 - exp(-WIND_UP * dt))


## Leaving the snow with wind in the wing.
func _take_off() -> void:
	flying = kit == WING and speed > WIND
	bank = 0.0
	_carry = 1.0


## A hard turn lays the wing over, and then it pulls harder than they weigh: it picks them up off the snow, and they swing
## round under it with the skis clear of the ground until the thumb eases off (Guillaume, 2026-12-31: "when you turn really
## hard, your ski should lift up").
func _lofted(dt: float) -> void:
	var up := 0.0
	if down <= 0.0 and (not air or flying):
		up = smoothstep(LOFT[0], LOFT[1], absf(edge)) * smoothstep(LOFT_WIND[0], LOFT_WIND[1], speed) * (1.0 - press)
		if air:                                      # not high up in a jump
			up *= 1.0 - smoothstep(2.0, 4.0, pos.y - mountain.height(pos.x, pos.z))
	loft = lerpf(loft, up, 1.0 - exp(-(6.0 if up > loft else 9.0) * dt))
	if not air and loft > 0.45:
		_level()
		air = true
		flying = true
		air_time = 0.0
		takeoff = pos
		thrown = false
		bank = clampf(atan2(side, G), -BANK, BANK)
		charge = 0.0
		_reach = 0.0


## A jump under the wing. With the thumb down it carries them far and sets them down gently; let go, and they drop back to the snow
## early. Neither is faster: its lift stands square to the way they fly and costs about what the snow would have (Guillaume,
## 2027-01-01, on and off the ground "almost equal", "the thumb decides"). To a side it pulls them that way.
func _soar(steer: float, dt: float) -> void:
	air_time += dt
	slip = lerpf(slip, 0.0, 1.0 - exp(-4.0 * dt))
	bank = lerpf(bank, steer * BANK, 1.0 - exp(-4.5 * dt))
	_carry = lerpf(_carry, (1.0 - press) if float_ else 0.0, 1.0 - exp(-6.0 * dt))
	var flat := Vector3(vel.x, 0, vel.z)
	var v := maxf(vel.length(), 1.0)
	var wind := smoothstep(WIND * 0.6, 14.0, flat.length())
	var n := mountain.normal(pos.x, pos.z)
	var over := pos.y - mountain.height(pos.x, pos.z)
	var most := G * n.y * lerpf(WING_MOST[0], WING_MOST[1], smoothstep(WING_HIGH[0], WING_HIGH[1], over))
	var held := minf(lerpf(WING_DROP, WING_LIFT, _carry) * v * v, most) * (1.0 - loft)
	var along := vel / v
	vel.y -= G * (1.0 - loft) * dt
	vel += (Vector3.UP - along * along.y).normalized() * held * dt
	var aside := sin(bank) / sin(BANK) * lerpf(WING_TURN, LOFT_TURN, loft) * wind
	vel += flat.normalized().cross(Vector3.UP) * aside * dt
	if loft > 0.01:
		# along the snow, just clear of it: down with the slope, which still pulls them on
		var ahead := pos + flat * 0.12
		var falls_ := (mountain.height(ahead.x, ahead.z) - mountain.height(pos.x, pos.z)) / 0.12
		vel.y = lerpf(vel.y, falls_ + clampf((LOFT_HIGH * loft - over) * 4.0, -3.0, 3.0), (1.0 - exp(-9.0 * dt)) * loft)
		vel += Vector3(n.x, 0, n.z) * G * n.y * loft * dt
		held += G * n.y * loft * 0.6                     # close to the snow the air under it helps
		charge = minf(charge + 1.1 * loft * dt, 1.0)
	if charge > 0.25 and loft < 0.5:                 # and out of it they swing under it again: up
		vel.y += LOFT_RISE * charge
		charge = 0.0
	elif loft < 0.05:
		charge = 0.0
	vel -= vel.normalized() * (WING_DRAG * v * v + (WING_PAY * held * held + WING_PAY_TURN * aside * aside) / (v * v)) * dt
	pos += vel * dt
	speed = vel.length()
	if flat.length() > 0.5:
		dir = atan2(vel.x, -vel.z)
	load = held / G
	_touch()


## In the air the thumb no longer steers where the rider goes: it turns them round, and over.
func _fly(dt: float) -> void:
	air_time += dt
	slip = lerpf(slip, 0.0, 1.0 - exp(-4.0 * dt))
	charge = maxf(charge - 0.8 * dt, 0.0)
	spin_v = _whirl(spin_v, twist, TWIST, dt)
	flip_v = _whirl(flip_v, tumble, FLIP, dt)
	spin += spin_v * dt
	flip += flip_v * dt
	if air_time < _reach and _over_in(0.25) > CLEAR and air_time + _flight(vel) > _long:
		vel.y -= PULL * dt
	vel.y -= G * dt
	vel *= 1.0 - AIR * vel.length() * dt
	pos += vel * dt
	speed = vel.length()
	if Vector2(vel.x, vel.z).length() > 0.5:
		dir = atan2(vel.x, -vel.z)
	_touch()


## Back on the snow, if they are.
func _touch() -> void:
	var y := mountain.height(pos.x, pos.z)
	if pos.y > y:
		return
	air = false
	flew = air_time if flying else 0.0
	flying = false
	_sprung = 0.0
	_can_pop = true
	_normal = mountain.normal(pos.x, pos.z)
	pos.y = y
	snow = mountain.ground(pos.x, pos.z)
	tarmac = mountain.tarmac(pos.x, pos.z)
	landed = maxf(-vel.dot(_normal), 0.1)
	_sink_v = minf(landed * 0.8, 5.0)                    # it goes in deep, and floats up again
	var halves := roundi(spin / PI)
	var askew := spin - halves * PI
	var off := maxf((absf(askew) + STILL * absf(spin_v)) / OFF, (absf(flip - roundf(flip / TAU) * TAU) + STILL * absf(flip_v)) / OVER)
	landed_air = air_time
	landed_spin = halves
	landed_flip = roundi(flip / TAU)
	landed_far = Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length()
	landed_drop = takeoff.y - pos.y
	vel -= _normal * vel.dot(_normal)
	speed = vel.length()
	load = 1.0 + landed * 0.15
	_level()
	if halves % 2 != 0:
		_other_way()
	if landed > HARD + SOFT * snow.g + 1.5 * press + (READY if _reach > 0.0 else 0.0) + (4.5 if flew > 0.0 else 0.0) or off > 1.0 or snow.r > 0.7 and landed > 5.0:
		_crash("landing")
		slip = askew
		return
	slip = askew                                         # what is missing of the turn is skidded out, and costs speed
	if off > 0.5:
		speed *= 0.85
		vel *= 0.85


## On the flat: left, right, left is a push each time; a thumb held in the middle shuffles along.
## Where it is flat the thumb pushes the board along: swung left and right, all the way it goes is speed, at once, with
## nothing to time or to hit (Guillaume, 2026-12-28: they never found the push that took two well placed swings). Pulled
## down and let up again does the same. Meanwhile the board wriggles but goes where the middle of the swing points.
## Gives back what there is to steer with.
func _push(steer: float, dt: float) -> float:
	# up a climb as well (Guillaume, 2026-12-28: it "should also allow to go slightly up"; 2026-12-29: "I would like to be able to
	# crawl up the mountain even if it's a lot of work"): slower the steeper it is, a step at a time, and whoever goes up
	# is dug in, so that the hill neither pulls them back nor turns them round. A thumb held to one side turns them.
	var rise := _along(dir, _normal).y
	var steep := smoothstep(0.985, 0.72, _normal.y)
	var most := lerpf(lerpf(PUSH_MAX, PUSH_UP, smoothstep(0.03, 0.20, rise)), PUSH_STEEP, smoothstep(0.20, 0.70, rise)) * (1.0 - 0.35 * snow.g)
	var up_ := smoothstep(-0.02, 0.05, rise) * smoothstep(CLIMB - 0.03, CLIMB + 0.03, _normal.y) * (1.0 - smoothstep(0.45, 0.7, snow.r))
	var flat := maxf(smoothstep(0.962, 0.984, _normal.y), up_) * (1.0 - smoothstep(most * 0.667, most, speed))
	# holds as long as they push, and for a moment's rest with the thumb down
	var dig := smoothstep(0.05, 0.5, pushing) * up_ * (1.0 - smoothstep(most * 1.2, most * 1.8, speed))
	if scoot and _climbing > 0.3 and rise > 0.02:
		dig = maxf(dig, up_)
	_climbing = dig if dig > _climbing else move_toward(_climbing, dig, dt * (1.2 if up_ > 0.5 else 6.0))
	steps = _climbing * smoothstep(0.975, 0.88, _normal.y)
	var went := absf(steer - _thumb) + 0.6 * absf(press - _pull)
	var way := signf(steer - _thumb)
	_even = lerpf(_even, steer, 1.0 - exp(-2.0 * dt))
	pushing = maxf(pushing - dt * 1.3, 0.0)
	if way != 0.0 and way != _swing:
		_swing = way
		_turned = _thumb
	var was := absf(_thumb - _turned)
	_thumb = steer
	_pull = press
	dir = wrapf(dir + signf(_even) * maxf(absf(_even) - 0.45, 0.0) * 2.6 * _climbing * dt, -PI, PI)      # a thumb held to a side: they step round
	if flat <= 0.0 and _climbing <= 0.0:
		pushing = 0.0
		return steer
	if went > 0.003:
		speed += minf(went * PUSH, PUSH_HARD * dt) * flat
	if was < STROKE and absf(steer - _turned) >= STROKE:
		skated = _swing
		pushing = minf(pushing + 0.75, 1.0)
	_shuffle = scoot and speed < 4.3 and flat > 0.5
	if scoot and speed < crawl and steep < 0.35:
		speed = minf(speed + 3.4 * flat * dt, crawl)
	return lerpf(steer, _even * 0.6, smoothstep(0.2, 0.7, pushing) * maxf(flat, _climbing))


## The movement of a push: the legs swing the board to the side the thumb is on, smoothly, and never jump to it. With a
## thumb that only rests they shuffle along by themselves while the board is slow.
func _swing_legs(thumb: float, dt: float) -> void:
	var busy := not air and rail == null
	var strokes := busy and pushing > 0.0
	var shuffles := busy and _shuffle and not strokes
	work = lerpf(work, 1.0 if strokes else (0.7 if shuffles else 0.0), 1.0 - exp(-(7.0 if strokes or shuffles else 4.0) * dt))
	_step = _step + dt * TAU * 1.25 if work > 0.02 else 0.0
	var to := clampf((thumb - _even) * 1.8, -1.0, 1.0) if strokes else (0.8 * sin(_step) if shuffles else 0.0)
	_sway_v += ((to - sway) * 196.0 - _sway_v * 18.0) * dt
	sway = clampf(sway + _sway_v * dt, -1.1, 1.1)


var _sway_v := 0.0
var _step := 0.0                      # where in the shuffle they are (rad)
var _shuffle := false
var crawl := CRAWL                    # faster on the way from one place to another, see `Roam`
var scoot := false                    # a thumb is down: the rider wants to get going


# --- what goes wrong

var falls := 0                        # so far: whoever draws them knows a new one by it
var rolling := false                  # thrown by a landing: over and over down the slope, not down on the spot
var roll := 0.0                       # rad they have rolled forward, a few whole turns and a quarter when they lie still
var hop := 0.0                        # m the body is off the snow while it does
var shed := false                     # their skis have come off
var thud := 0.0                       # how hard they hit the snow in this step, rolling
var _roll_all := 0.0
var _roll_from := 0.0                 # m/s they began it with

## Down. Against a tree, a net or somebody they stop where they are (Guillaume, 2026-12-27: "the surfer should stop in
## place"); a landing that goes wrong throws them head over heels down the slope (2026-12-29: "When landing wrong I want a
## real animation, rolling in the snow, losing skis etc").
func _crash(what: String) -> void:
	hit = what
	falls += 1
	var fast := speed
	shed = fast > SHED
	rolling = what == "landing" and fast > 4.0
	roll = 0.0
	hop = 0.0
	if rolling:
		vel = vel.normalized() * clampf(fast * ROLL_KEEP, 3.0, ROLL_FAST)
		_roll_from = vel.length()
		var far := _roll_from * _roll_from / (2.0 * ROLL_STOP)
		_roll_all = TAU * clampi(roundi(far / 3.4), 1, 3) + PI * 0.5
		down = _roll_from / ROLL_STOP + 1.1
	else:
		down = 1.5
		vel = (vel * 0.2).limit_length(4.0)
	flying = false
	speed = vel.length()
	air = false
	pos.y = mountain.height(pos.x, pos.z)
	_normal = mountain.normal(pos.x, pos.z)
	_level()
	slip = 0.0
	work = 0.0
	charge = 0.0


## Something with a mass of its own in the way: down, and off to the side of it.
func run_into(at: Vector3) -> void:
	var away := pos - at
	away.y = 0.0
	vel = away.normalized() * minf(speed, 5.0)
	_crash("car")


## Shoulder to shoulder: two riders are pushed apart and trade part of the speed between them.
static func meet(a: Rider, b: Rider) -> void:
	if a.down > 0.0 or b.down > 0.0 or absf(a.pos.y - b.pos.y) > 1.3:
		return
	var d := a.pos - b.pos
	d.y = 0.0
	var gap := d.length()
	if gap >= BODY * 2.0:
		return
	var n := d / gap if gap > 0.01 else Vector3(cos(a.dir), 0, sin(a.dir))
	var into := maxf((b.vel - a.vel).dot(n), 0.0)
	var a_hit := a.speed < b.speed           # the one run into, not the one running
	a._pushed(n, BODY * 2.0 - gap, into, a_hit)
	b._pushed(-n, BODY * 2.0 - gap, into, not a_hit)


func _pushed(n: Vector3, gap: float, into: float, fall: bool) -> void:
	pos += n * gap * 0.5
	if not air:
		pos.y = mountain.height(pos.x, pos.z)
	if into <= 0.0:
		return
	bumped = into
	if into > BUMP_FALL and fall and steps < 0.2:      # (whoever climbs is only pushed aside)
		_crash("rider")
		return
	vel += n * into * 0.6
	speed = maxf(vel.length(), 2.0)
	dir = atan2(vel.x, -vel.z)


## Down: the body digs in and lies still, on any slope; or it rolls, slower and slower, until something holds it.
func _tumble(dt: float) -> void:
	_was = pos
	vel -= _normal * vel.dot(_normal)
	vel = vel.move_toward(Vector3.ZERO, (ROLL_STOP if rolling else STOP) * dt)
	if rolling and vel != Vector3.ZERO:
		var on := pos + vel * dt
		var way := vel.normalized()
		if mountain.stands(on.x + way.x * 0.5, on.z + way.z * 0.5, BODY) != Vector3.INF or not mountain.net_across(Vector2(pos.x, pos.z), Vector2(on.x + way.x * 0.6, on.z + way.z * 0.6)).is_empty():
			vel = Vector3.ZERO
	speed = vel.length()
	pos += vel * dt
	pos.y = mountain.height(pos.x, pos.z)
	_normal = mountain.normal(pos.x, pos.z)
	if speed > 0.5:
		dir = atan2(vel.x, -vel.z)
	thud = 0.0
	if rolling:
		# round by round with the way they make; stopped short, they still come down flat
		var left := speed * speed / (_roll_from * _roll_from)
		var was := roll
		roll = move_toward(roll, _roll_all * (1.0 - left) if speed > 0.0 else (ceilf((roll - PI * 0.5) / TAU) * TAU + PI * 0.5), 13.0 * dt)
		hop = absf(sin(roll)) * 0.62 * sqrt(left) if speed > 0.0 else move_toward(hop, 0.0, 3.0 * dt)
		if floorf(roll / PI) > floorf(was / PI):
			thud = speed
	down -= dt
	if down <= 0.0:
		rise()


## Up again, looking down the slope.
func rise() -> void:
	down = 0.0
	rolling = false
	hop = 0.0
	slip = 0.0
	_round = 0.0                          # on skis they never get up backwards
	if kit != BOARD:
		switched = false
	var fall := Vector2(_normal.x, _normal.z)
	if fall.length() > 0.05:
		dir = atan2(fall.x, -fall.y) + (0.9 if wrapf(dir - atan2(fall.x, -fall.y), -PI, PI) > 0.0 else -0.9)
	speed = maxf(speed, 1.0)
	vel = _along(dir, _normal) * speed
	edge = 0.0
	edge_v = 0.0
	load = 1.0


## A net between slack posts gives: it takes the way out of them over a metre or so, then swings back to where it hung
## and leaves them on the right side of it (Guillaume, 2026-12-29: "Make the nets soggy to be more realistic").
func _meet_net(dt: float) -> void:
	if not net.is_empty():
		_hang_in(dt)
		return
	if pos.y - mountain.height(pos.x, pos.z) > NET_HIGH:
		return
	var was := Vector2(_was.x, _was.z)
	var now := Vector2(pos.x, pos.z)
	if now.distance_squared_to(was) > 25.0 or now == was:
		return
	var one := mountain.net_across(was, now)
	if one.is_empty():
		return
	net = one
	net_out = (one[1] - one[0]).normalized().orthogonal()
	if net_out.dot(now - was) < 0.0:
		net_out = -net_out
	_net_hit = maxf(Vector2(vel.x, vel.z).dot(net_out), 0.0)
	_net_done = false
	netted = _net_hit
	_hang_in(dt)


func _hang_in(dt: float) -> void:
	if net.is_empty():
		return
	net_in = (Vector2(pos.x, pos.z) - net[0]).dot(net_out)
	var into := Vector2(vel.x, vel.z).dot(net_out)
	if not _net_done:
		var to := into - (NET_PULL * maxf(net_in, 0.0) + NET_DRAG * into) * dt
		if net_in > NET_DEEP:
			to = minf(to, 0.0)
		_net_done = to <= 0.4
		_steer_to(net_out * (to - into))
		if _net_done and _net_hit > net[2]:
			_crash("net")
		return
	# it swings back, and takes them along
	var back := clampf(net_in * 4.0, 0.6, 2.5)
	if into > -back:
		_steer_to(net_out * (-back - into))
	if down > 0.0 or speed < 3.0:
		pos.x -= net_out.x * back * dt
		pos.z -= net_out.y * back * dt
		if not air:
			pos.y = mountain.height(pos.x, pos.z)
	if net_in < -0.3:
		net = []
		net_in = 0.0


## The rail along a bridge: nobody goes over its edge.
func _keep_on_deck() -> void:
	var on_ := mountain.deck_over(pos.x, pos.z)
	if on_.is_empty() or mountain.height(pos.x, pos.z) - mountain._wide(pos.x, pos.z) < 1.5 or pos.y - mountain.height(pos.x, pos.z) > 1.8:
		return
	var d: Dictionary = on_[0]
	var edge_: float = (d.cols[-1][0] if on_[2] > 0.0 else -d.cols[0][0]) - 1.0
	var past: float = absf(on_[2]) - edge_
	if past <= 0.0:
		return
	var q: Array = d.line[mini(int(on_[1]), d.line.size() - 1)]
	var out := Vector2(q[3], q[4]) * signf(on_[2])
	pos.x -= out.x * past
	pos.z -= out.y * past
	var into := maxf(vel.x * out.x + vel.z * out.y, 0.0)
	if into > 0.0:
		netted = into
		_steer_to(-out * into * 1.1)
	if not air:
		pos.y = mountain.height(pos.x, pos.z)


func _steer_to(by: Vector2) -> void:
	vel.x += by.x
	vel.z += by.y
	speed = vel.length()
	if speed > 0.8 and down <= 0.0:
		dir = atan2(vel.x, -vel.z)


func _meet_things() -> void:
	var t := mountain.stands(pos.x, pos.z, 1.15)
	if t == Vector3.INF or down > 0.0:
		return
	var solid := t.z >= 1000.0
	var r := fmod(t.z, 1000.0)
	var over := pos.y - mountain.height(t.x, t.y)
	if over > (r * 0.9 if solid else 9.0):
		return
	var away := Vector2(pos.x - t.x, pos.z - t.y)
	var far := away.length()
	if not solid:
		brushed = smoothstep(1.4, 0.4, far) * minf(speed / 8.0, 1.0)
		speed *= 1.0 - 0.012 * brushed
	if far > r + TRUNK:
		return
	away = away / far if far > 0.01 else Vector2(1, 0)
	var into := -(vel.x * away.x + vel.z * away.y)
	pos.x = t.x + away.x * (r + TRUNK + 0.02)
	pos.z = t.y + away.y * (r + TRUNK + 0.02)
	if not air:
		pos.y = mountain.height(pos.x, pos.z)
	if into <= 0.0:
		return
	vel.x += away.x * into * 1.35
	vel.z += away.y * into * 1.35
	speed = vel.length()
	if into > 4.5:
		vel *= 0.35
		speed *= 0.35
		_crash("wall" if solid else "tree")
	elif speed > 0.3:
		dir = atan2(vel.x, -vel.z)
