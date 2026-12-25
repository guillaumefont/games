class_name Rider
extends RefCounted
## One snowboarder. No nodes, same inputs give the same run at 60 Hz.
##
## One input, `steer` (-1 left .. +1 right), sets how far the board tips on edge. An edged board
## draws an arc, tighter the more it is tipped. The snow only holds so much (`GRIP`, more when the
## ground presses back in a hollow or a bank, less over a crest): ask for more and the tail slides
## out, which costs speed. A clean arc packs snow under the board (`charge`); rolling over to the
## other edge gives it back as a push forward. So linked, clean arcs are the fast way down.
##
## Lifting the thumb (`pop`) springs the rider up: a small hop on plain snow, real air off a lip.
## There is no steering in the air, and no brake: carving across the hill is what slows you.

const G := 9.81
const EDGE_RATE := 8.6        # how fast the body rolls from edge to edge (rad/s of its spring)
const EDGE_DAMP := 0.82
const R_MIN := 11.0           # arc of a fully tipped board (m)
const GRIP := 14.5            # m/s2 of sideways hold at one g
const SLIP_MAX := 1.0        # rad
const GLIDE := 0.034          # snow friction
const AIR := 0.0040           # air drag
const TUCK := 0.0007          # less of it with hands off
const SLIDE := 11.0           # braking of a full slide (m/s2)
const POWDER := 0.115         # drag off the track (1/s)
const REBOUND := 2.8          # m/s from a fully charged arc
const FAST := 27.0            # no push above this
const STICK := -1.8          # g's the legs soak up before the board leaves the snow
const DOWN_TIME := 1.3
const HOP := 1.5              # m/s up from a pop on plain snow
const LEAP := 1.7             # and at a lip
const NET_FALL := 4.0        # m/s straight into the nets that tangles the rider up: out of the race
const NET_HIGH := 2.4        # over this they are cleared
const LEDGE_FALL := 1.6       # how far below a bank's ledge a jump over it aims to land (m)
const LEDGE_OUT := 1.6        # and how far out past it the rider goes at most
const BUMP_FALL := 7.5        # m/s between two riders that knocks the hit one down
const BODY := 0.5             # a rider's half width when they touch (m)
const SCRAPED := 0.30         # grip lost on the inside of a banked turn, where everyone has scraped the snow off
const SCRUB := 3.0            # and what a full arc there costs (m/s2)
const WALL := 5.0             # m/s from dropping off the top of a bank to its foot
const PUMP := 7.5             # m/s2 from pressing down the back of a bump, and nearly lost pressing up its front
const PUMP_TIME := 0.5        # how long one press pushes (s)
const REACH := 14.0           # m/s2 down, pressing just after a roller threw the board off
const ABSORB := -3.6          # STICK with the legs pressing: the board stays down over a roller
const SOAK := -6.0            # and over a roller, pressing or not: riders bend their knees over it instead of flying off
const LATE := 0.14            # a pop this long after leaving a lip still counts (s)

var course: Course
var pos := Vector3.ZERO       # on the snow's surface (or above it in the air)
var vel := Vector3.ZERO
var speed := 0.0
var dir := 0.0                # where the rider goes (rad, right +)
var slip := 0.0               # how far the board points off it
var edge := 0.0               # -1 .. 1
var edge_v := 0.0
var load := 1.0               # g's under the feet
var side := 0.0               # sideways push of the edges (m/s2, right +)
var charge := 0.0
var wall := 0.0               # height of the bank under the board, 0 at its foot .. 1 near the ledge
var held := 0.0               # 0 .. 1: how much of it is stored, to come back as speed on the way down
var press := 0.0              # 0 .. 1: the thumb pulled down, legs pressing the board into the snow
var spring := 1.0             # what the legs have left to push with; comes back when they are released
var air := false
var air_time := 0.0
var tangled := false          # crashed in a net: this run is over
var ledge := 0.0              # -1, +1: flying out over the ledge of a bank on that side, and back
var down := 0.0               # time left on the ground after a fall
var s := 0.0
var u := 0.0
var time := 0.0
var clean_time := 0.0         # time spent in arcs that hold
var turn_time := 0.0
var top_speed := 0.0
var pace := 1.0               # air drag against a fair run's: how the race holds a bot back
var draft := 0.0              # 0 .. 1: sheltered behind another rider
var air_total := 0.0

# what happened in this step, for the body, the snow and the sounds
var landed := 0.0             # impact m/s
var released := 0.0           # charge given back
var pumped := 0.0             # m/s gained (or lost, -) on a bump
var dropped := 0.0            # m/s gained coming down off a bank
var popped := 0.0             # m/s jumped up
var netted := 0.0             # m/s into the nets
var bumped := 0.0             # m/s into another rider
var _turn := 0.0              # side of the arc being charged
var _normal := Vector3.UP
var _stuck := 0.0
var _can_pop := true
var _sprung := 0.0            # m/s of the jump that left the snow, if it was one
var _out := 0.0               # m/s away from the track's centre during a ledge jump
var _on := 0.0                # and along the track
var _fallen := 0.0            # how fast the ground falls away under it
var _back := 0.0              # m/s2 that brings it back

func _init(c: Course) -> void:
	course = c
	reset()


func reset() -> void:
	place(Course.DROP_IN, 0.0)
	time = 0.0
	clean_time = 0.0
	turn_time = 0.0
	top_speed = 0.0
	air_total = 0.0
	down = 0.0


func place(at_s: float, v: float, at_u := 0.0) -> void:
	var c := course.centre(at_s)
	var across := course.at(course.ch, at_s)
	c += Vector3(cos(across), 0, sin(across)) * at_u
	s = at_s
	u = at_u
	pos = Vector3(c.x, course.height(c.x, c.z), c.z)
	dir = course.at(course.ch, at_s)
	_normal = course.normal(pos.x, pos.z)
	speed = v
	vel = _along(dir, _normal) * v
	slip = 0.0
	edge = 0.0
	edge_v = 0.0
	load = 1.0
	side = 0.0
	charge = 0.0
	wall = 0.0
	held = 0.0
	press = 0.0
	spring = 1.0
	air = false
	air_time = 0.0
	ledge = 0.0
	tangled = false
	_sprung = 0.0
	_stuck = 0.0
	_can_pop = true


static func _along(angle: float, n: Vector3) -> Vector3:
	var f := Vector3(sin(angle), 0.0, -cos(angle))
	f.y = -(f.x * n.x + f.z * n.z) / n.y
	return f.normalized()


## Where the board points.
func heading() -> float:
	return dir + slip


func normal() -> Vector3:
	return _normal


## How deep the untouched snow is here: a thin layer on the groomed lane (Guillaume:
## "keep the feeling, but on a very shallower snow thickness"), deep on the hill around it.
func depth() -> float:
	return lerpf(0.10, 0.55, smoothstep(2.0, 7.0, absf(u) - course.at(course.cw, s)))


func finished() -> bool:
	return s >= course.finish


## How much of a lip is just ahead: 0 on plain snow, 1 where the ground drops away.
func lip() -> float:
	if air:
		return 1.0
	var f := _along(dir, _normal)
	var best := 0.0
	for d: float in [3.0, 6.0, 9.0]:
		var gap := pos.y + f.y * d - course.height(pos.x + f.x * d, pos.z + f.z * d)
		best = maxf(best, gap / (0.5 + 0.11 * d))
	return smoothstep(0.25, 1.0, best)


func _pop() -> void:
	if not _can_pop or down > 0.0 or (air and air_time > LATE):
		return
	if ledge != 0.0:                             # just over a ledge: the same flight, higher
		if _sprung == 0.0:
			popped = LEAP
			_sprung = LEAP
			vel.y += LEAP
			_aim()
		return
	popped = lerpf(HOP, LEAP, lip())
	vel += _normal * popped
	_sprung = popped
	air = true
	air_time = 0.0
	load = 0.0
	side = 0.0
	_can_pop = false


## `pop` is true in the step where the thumb is lifted, `down_` is how far it is pulled down.
func step(dt: float, steer: float, pop := false, down_ := 0.0) -> void:
	press = down_
	landed = 0.0
	released = 0.0
	dropped = 0.0
	pumped = 0.0
	popped = 0.0
	netted = 0.0
	bumped = 0.0
	if pop:
		_pop()
	if tangled:
		speed = move_toward(speed, 0.0, 30.0 * dt)
		vel = _along(dir, _normal) * speed
		_go(dt)
		time += dt
		return
	if down > 0.0:
		down -= dt
		speed = move_toward(speed, 0.0, 22.0 * dt)
		vel = _along(dir, _normal) * speed
		_go(dt)
		time += dt
		if down <= 0.0:
			place(maxf(s - 6.0, 1.0), 7.0)
		return
	edge_v += ((steer - edge) * EDGE_RATE * EDGE_RATE - 2.0 * EDGE_DAMP * EDGE_RATE * edge_v) * dt
	edge = clampf(edge + edge_v * dt, -1.0, 1.0)
	if air:
		_fly(dt)
	else:
		_ride(dt)
	time += dt
	top_speed = maxf(top_speed, speed)
	var r := course.locate(pos.x, pos.z, s)
	s = r.x
	u = r.y
	_ledge()
	_nets()
	_stuck = _stuck + dt if speed < 1.5 and s > 20.0 else 0.0
	if _stuck > 2.0:
		place(s, 7.0)


## Riding up a bank and over its ledge: out above the deck, then back onto the slope further down
## (Guillaume: "jump out of the ledge and go back on it"). The faster the climb, the higher; lifting
## the thumb at the ledge adds the spring of a lip. The way there and back is worked out here, along
## the bend, so it always comes down on the slope and never on the deck.
func _ledge() -> void:
	if ledge != 0.0 or down > 0.0 or course.bank(s) < 0.35:
		return
	var side_ := course.outside(s)
	var top := course.at(course.cw, s) + Course.RIM
	var far := u * side_
	if far < top - 0.7 or far > top + 0.8 or (air and air_time > (0.4 if _sprung > 0.0 else LATE)):
		return
	var h := course.at(course.ch, s)
	var way := Vector3(sin(h), 0, -cos(h))
	var out := Vector3(cos(h), 0, sin(h)) * side_
	var climb := vel.dot(out)
	if climb < 0.8:
		return
	_on = maxf(vel.dot(way), vel.length() * 0.85)      # most of the climb comes back as speed down the bend
	ledge = side_
	air = true
	air_time = 0.0
	load = 0.0
	side = 0.0
	# the ground runs away downhill under the flight: count heights from there
	_fallen = (course.at(course.cy, s + 4.0) - course.at(course.cy, s)) / 4.0 * _on / (1.0 - u * course.at(course.ck, s))
	vel.y = _fallen + minf(climb * 0.6, 3.6) + _sprung + 1.0
	_out = 0.6 + climb * 0.8
	_aim()


## Sets the pull that brings a ledge jump back onto the slope by the time it comes down: at most
## LEDGE_OUT past the ledge, landing LEDGE_FALL below it.
func _aim() -> void:
	var up := vel.y - _fallen
	var t := (up + sqrt(maxf(up * up + 2.0 * G * LEDGE_FALL, 0.0))) / G * 0.86    # sooner, to be over the slope well before
	var to := course.at(course.cw, s) + Course.RIM - LEDGE_FALL * 1.25 - u * ledge
	_out = minf(_out, 4.0 * LEDGE_OUT / t)
	_back = 2.0 * (_out * t - to) / (t * t)


## The nets along the lane. A brush turns the rider back in and costs speed; run into one and they
## are tangled in it, out of the race (Guillaume: "a crash and a DNF").
func _nets() -> void:
	var over := absf(u) - course.net(s, signf(u))
	if over <= 0.0 or down > 0.0:
		return
	if pos.y - course.height(pos.x, pos.z) > NET_HIGH:
		return
	if over > 1.5:                               # came down on the wrong side
		_tangle()
		return
	var h := course.at(course.ch, s)
	var out := Vector3(cos(h), 0, sin(h)) * signf(u)
	var into := vel.dot(out)
	pos -= out * over
	if not air:
		pos.y = course.height(pos.x, pos.z)
	if into <= 0.0:
		return
	netted = into
	if into > NET_FALL:
		_tangle()
		return
	vel -= out * into * 1.15
	speed = maxf(vel.length() - into * 0.5, 2.0)
	vel = vel.normalized() * speed
	dir = atan2(vel.x, -vel.z)
	slip *= 0.3
	charge = 0.0


## Shoulder to shoulder: two riders are pushed apart and trade part of the speed between them.
## `share_a` and `share_b` are how much of it each takes (0 for one who is ridden on another phone).
static func meet(a: Rider, b: Rider, share_a := 0.5, share_b := 0.5) -> void:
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
	a._pushed(n, BODY * 2.0 - gap, into, share_a, a_hit)
	b._pushed(-n, BODY * 2.0 - gap, into, share_b, not a_hit)


func _pushed(n: Vector3, gap: float, into: float, share: float, hit: bool) -> void:
	if share == 0.0:
		return
	pos += n * gap * share
	if not air:
		pos.y = course.height(pos.x, pos.z)
	if into <= 0.0:
		return
	bumped = into
	if into > BUMP_FALL and hit:
		_fall()
		return
	vel += n * into * 1.2 * share
	speed = maxf(vel.length(), 2.0)
	dir = atan2(vel.x, -vel.z)


func _tangle() -> void:
	_fall()
	tangled = true
	speed = minf(speed, 5.0)


func _fall() -> void:
	down = DOWN_TIME
	air = false
	ledge = 0.0
	speed = minf(speed, 14.0)
	pos.y = course.height(pos.x, pos.z)
	_normal = course.normal(pos.x, pos.z)


func _go(dt: float) -> void:
	pos += vel * dt
	var r := course.locate(pos.x, pos.z, s)
	s = r.x
	var over := absf(r.y) - course.net(s, signf(r.y))
	if over > 0.0:
		var h := course.at(course.ch, s)
		pos -= Vector3(cos(h), 0, sin(h)) * signf(r.y) * over
	pos.y = course.height(pos.x, pos.z)
	_normal = course.normal(pos.x, pos.z)


func _ride(dt: float) -> void:
	var n := _normal
	var fwd := _along(dir, n)
	var right := fwd.cross(n)
	var pull := Vector3(0, -G, 0)
	pull -= n * pull.dot(n)
	var v := maxf(speed, 3.0)

	# the arc the edges ask for, and what the snow can hold of it
	var tip := absf(edge)
	var want := signf(edge) * tip * (0.3 + 0.7 * tip) / R_MIN * v * v
	var gravity := pull.dot(right)
	var ask := want - gravity * lerpf(0.4, 1.0, tip)    # a flat board drifts back to the fall line
	var inside := _bank(dt)
	var hold := GRIP * clampf(load, 0.25, 2.2) * (1.0 - SCRAPED * inside)
	side = clampf(ask, -hold, hold)
	var over := maxf(absf(ask) - hold, 0.0) / GRIP
	var slide := signf(ask) * minf(over * 0.72, SLIP_MAX)
	slip = lerpf(slip, slide, 1.0 - exp(-(7.0 if absf(slide) > absf(slip) else 4.5) * dt))
	dir += (side + gravity) / v * dt

	# along the board
	var a := pull.dot(fwd)
	var c := AIR - (TUCK if tip < 0.15 else 0.0)
	a -= GLIDE * G * maxf(load, 0.0) + c * speed * speed * pace * (1.0 - 0.4 * draft)
	a -= POWDER * speed * smoothstep(0.0, 9.0, absf(u) - course.at(course.cw, s))
	a -= SCRUB * inside * (side / GRIP) * (side / GRIP)
	a -= SLIDE * sin(absf(slip)) * minf(speed / 6.0, 1.0)
	speed = maxf(speed + a * dt, 0.0)
	_pump(dt)

	# an arc that holds charges; changing edge gives it back
	var clean := 1.0 - smoothstep(0.08, 0.3, absf(slip))
	if tip > 0.22:
		turn_time += dt
		clean_time += clean * dt
		if _turn != 0.0 and signf(edge) != _turn:
			released = charge
			speed += charge * REBOUND * (1.0 - smoothstep(FAST - 6.0, FAST, speed))
			charge = 0.0
		_turn = signf(edge)
		charge = clampf(charge + (absf(side) / GRIP * 1.35 * clean - 0.9 * (1.0 - clean)) * dt, 0.0, 1.0)
	else:
		charge = maxf(charge - 0.8 * dt, 0.0)

	# over the ground: does it press back, or fall away?
	var before := vel
	vel = _along(dir, n) * speed
	var next := pos + vel * dt
	var m := course.normal(next.x, next.z)
	var push := (G * n.y - vel.dot(m - n) / dt) / G
	if push < (SOAK if course.roller_at(s) >= 0 else lerpf(STICK, ABSORB, press)) and speed > 7.0:
		air = true
		air_time = 0.0
		load = 0.0
		side = 0.0
		if before.length() > 1.0:
			vel = before.normalized() * speed
		pos += vel * dt
		return
	load = lerpf(load, clampf(push, 0.0, 3.0), 1.0 - exp(-14.0 * dt))
	pos = next
	pos.y = course.height(pos.x, pos.z)
	_normal = m


## Pumping: press as the board goes over the top of a bump and down its back, let go before the next
## one rises. A press only pushes for as long as the legs last, so it is the rhythm that pays:
## holding it down costs as much on the way up as it gives.
func _pump(dt: float) -> void:
	if press < 0.3:
		spring = minf(spring + dt / 0.3, 1.0)
		return
	var slope := course.bump_slope(s) * (1.0 - smoothstep(0.0, Course.RIM, absf(u) - course.at(course.cw, s)))
	if slope < -0.015 and spring > 0.0:
		pumped = PUMP * press * minf(-slope / 0.16, 1.2) * dt * (1.0 - smoothstep(FAST - 3.0, FAST + 3.0, speed))
	elif slope > 0.0:
		pumped = -PUMP * 0.7 * press * minf(slope / 0.16, 1.2) * smoothstep(0.06, 0.13, slope) * dt
	speed = maxf(speed + pumped, 2.0)
	spring = maxf(spring - press * dt / PUMP_TIME, 0.0)


## Banked turns are ridden up on the wall, not cut like a car's apex (Guillaume, 2026-12-23): the wall
## carries the turn, so little is lost up there, and height held in a clean arc comes back as speed
## when the rider drops down it. The flat inside is shorter but scraped: less grip, and arcs that drag.
## Gives how far onto that inside the board is, 0 .. 1.
func _bank(dt: float) -> float:
	var steep := course.bank(s)
	var far := u * course.outside(s)
	var w := course.at(course.cw, s)
	var was := wall
	# past the turn there is no bank left to come down from
	wall = smoothstep(0.0, w - 1.0, far) if steep > 0.12 else maxf(wall - dt, 0.0)
	if steep > 0.3 and wall > held:
		held = minf(held + 1.6 * dt * (1.0 - smoothstep(0.1, 0.35, absf(slip))), wall)
	elif steep <= 0.12:
		held = maxf(held - 0.6 * dt, 0.0)
	if wall < was and held > 0.0 and steep > 0.12:
		var part := minf(was - wall, held)
		held -= part
		dropped = part * WALL * (1.0 - smoothstep(FAST - 4.0, FAST + 2.0, speed))
		speed += dropped
	return steep * (1.0 - smoothstep(-0.5, w * 0.5, far))


func _fly(dt: float) -> void:
	air_time += dt
	air_total += dt
	slip = lerpf(slip, 0.0, 1.0 - exp(-4.0 * dt))
	charge = maxf(charge - 0.8 * dt, 0.0)
	vel.y -= G * dt
	if press > 0.0 and _sprung == 0.0 and ledge == 0.0 and pos.y - course.height(pos.x, pos.z) < 0.9:
		vel.y -= REACH * press * dt        # thrown off a roller: the legs reach for its back
	vel *= 1.0 - AIR * vel.length() * dt
	if ledge != 0.0:
		_out = maxf(_out - _back * dt, -5.0)
		var h := course.at(course.ch, s)
		var out := Vector3(cos(h), 0, sin(h)) * ledge
		_on *= 1.0 - AIR * _on * dt
		vel = Vector3(sin(h), 0, -cos(h)) * _on + out * _out + Vector3(0, vel.y, 0)
	pos += vel * dt
	speed = vel.length()
	dir = atan2(vel.x, -vel.z)
	var y := course.height(pos.x, pos.z)
	if pos.y > y:
		return
	air = false
	ledge = 0.0
	_sprung = 0.0
	_can_pop = true
	_normal = course.normal(pos.x, pos.z)
	pos.y = y
	landed = maxf(-vel.dot(_normal), 0.1)
	vel -= _normal * vel.dot(_normal)            # landing on the flat costs what the slope doesn't take
	speed = vel.length()
	load = 1.0 + landed * 0.15
