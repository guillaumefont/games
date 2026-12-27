class_name Rider
extends RefCounted
## One snowboarder loose on the mountain. No nodes, same inputs give the same run at 60 Hz.
##
## One input, `steer` (-1 left .. +1 right), sets how far the board tips on edge. An edged board draws an arc, tighter
## the more it is tipped. The snow only holds so much (`HOLD`, more when the ground presses back in a hollow, less over
## a crest): ask for more and the tail slides out, which costs speed. A clean arc packs snow under the board (`charge`);
## rolling over to the other edge gives it back as a push forward. So linked, clean arcs are the fast way down.
##
## Lifting the thumb (`pop`) springs the rider up: about a metre on plain snow, far more off a lip. Nothing bends the
## flight, only turns the rider over and round. There is no brake: carving across the hill is what slows you.
## Snow is groomed, deep, scoured to ice or gone to rock; there are drops, trees, tumbling down a slope, skating
## on the flat, and moving snow that takes the board away.

const G := 9.81
const EDGE_DAMP := 0.82
const GRIP := 14.5                    # m/s2 of sideways push that counts as a full turn
const GLIDE := 0.034                  # snow friction
const AIR := 0.0040                   # air drag
const TUCK := 0.0007                  # less of it with hands off
const SLIDE := 11.0                   # braking of a full slide (m/s2)
const REBOUND := 2.8                  # m/s from a fully charged arc
const FAST := 27.0                    # no push above this
const ABSORB := -3.6                  # g's under which the board leaves the snow with the legs pressing
const LATE := 0.14                    # a pop this long after leaving a lip still counts (s)
const NET_HIGH := 2.4                 # over this nets are cleared (m)
const BUMP_FALL := 7.5                # m/s between two riders that knocks the hit one down
const BODY := 0.5                     # a rider's half width when they touch (m)
const DEEP := 0.55                    # m of soft snow where it is deepest
const FLOAT := 13.0                   # m/s at which the board planes on top of it
const TRUNK := 0.28                   # half a rider, squeezing past a trunk (m)
const JUMP := 4.3                     # m/s up from a lifted thumb, about a metre of air (Guillaume: "je veux que mon ski saute")
const BIG := 6.2                      # and at a lip, on top of what the lip gives
const HARD := 13.5                    # m/s square into packed snow that knees can take
const SOFT := 3.5                     # and more into deep snow
const TWIST := 7.2                    # rad/s of a full spin
const FLIP := 8.2                     # and of a somersault
const HURRY := 12.0                   # and the most, tucked up to get round in time
const OFF := 1.0                      # rad out of line a landing forgives
const LEAVE := -0.12                  # g's under which the board leaves the snow: a rider out here lets it fly
const SEEN := 0.18                    # m of air it has to be worth, a quarter of a second on
const TIGHT := 8.0                    # arc of a fully tipped board out here (m)
const HOLD := 17.5                    # and what the snow holds of it (m/s2)
const QUICK := 10.0                   # and how fast it rolls over
const SKID := 0.62                    # rad a board drifts at most: a full thumb still carves
const SKATE := 2.3                    # m/s from one push on the flat
const SKATE_MAX := 8.5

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
var spin := 0.0                       # turned in the air (rad, right +)
var spin_v := 0.0
var twist := 0.0                      # what the thumb asks of it, set before each step
var flip := 0.0                       # somersaults (rad, forward +)
var flip_v := 0.0
var tumble := 0.0                     # what the thumb asks of those
var thrown := false                   # this air came off a lip or a drop, not off flat snow
var skated := 0.0                     # the side of a push along the flat, in the step it is made
var switched := false                 # riding the other foot first, after half a turn
var takeoff := Vector3.ZERO
var hit := ""                         # what the last fall was: "tree", "rock", "landing", "snow"
var brushed := 0.0                    # went through a tree's branches
var landed := 0.0                     # impact m/s, in the step it happens; so are the next ones
var released := 0.0                   # charge given back
var popped := 0.0                     # m/s jumped up
var netted := 0.0                     # m/s into a net
var bumped := 0.0                     # m/s into another rider
var landed_spin := 0.0                # half turns of a landing held, for this step
var landed_flip := 0.0                # and somersaults
var landed_air := 0.0                 # seconds and metres of it
var landed_far := 0.0
var landed_drop := 0.0
var scraped := 0.0                    # over bare rock, 0 .. 1
var sunk := 0.0                       # how deep the board rides under the surface (m)
var trod := 0.0                       # 0 .. 1: how far the snow here has been ridden down already, set before each step
var _turn := 0.0                      # side of the arc being charged
var _normal := Vector3.UP
var _can_pop := true
var _sprung := 0.0                    # m/s of the jump that left the snow, if it was one
var _sink_v := 0.0
var flood := Vector3.ZERO             # an avalanche's speed here
var flooded := 0.0                    # and how much of it is round the rider, 0 .. 1
var strain := 0.0                     # what this step does to a loaded slope
var rails: Rails                      # what there is to slide on
var rail: Rails.One                   # and the one underfoot
var slid := 0.0                       # m of a slide that ended in this step
var slid_on := ""
var slid_turn := 0.0                  # and how far across the board stood (rad)
var _rail_at := 0.0
var _rail_from := 0.0
var _skated := 0.0                    # the side of the last push
var _skate_at := -9.0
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
	_level()
	flooded = 0.0
	rail = null
	_sprung = 0.0
	_can_pop = true


func heading() -> float:
	return dir + slip + spin


func depth() -> float:
	return lerpf(0.09, DEEP, snow.g) * (1.0 - 0.9 * maxf(snow.r, snow.a))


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
	landed = 0.0
	released = 0.0
	popped = 0.0
	netted = 0.0
	bumped = 0.0
	brushed = 0.0
	landed_spin = 0.0
	landed_flip = 0.0
	landed_air = 0.0
	skated = 0.0
	strain = 0.0
	slid = 0.0
	hit = ""
	time += dt
	snow = mountain.ground(pos.x, pos.z)
	if rail:
		_grind(dt, steer, pop)
		return
	if pop:
		_pop()
	if down > 0.0:
		_tumble(dt)
		return
	edge_v += ((steer - edge) * QUICK * QUICK - 2.0 * EDGE_DAMP * QUICK * edge_v) * dt
	edge = clampf(edge + edge_v * dt, -1.0, 1.0)
	_was = pos
	if air:
		_fly(dt)
	else:
		_skate(steer, dt)
		_ride(dt)
	if rails and down <= 0.0:
		var r := rails.catch(pos, vel, air)
		if r:
			_mount(r)
			return
	if flooded > 0.0:
		_swept(dt)
	_meet_things()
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
	var want := signf(edge) * tip * (0.3 + 0.7 * tip) / lerpf(TIGHT, 9.5, soft) * v * v
	var gravity := pull.dot(right)
	var ask := want - gravity * lerpf(0.4, 1.0, tip)
	var hold := HOLD * clampf(load, 0.25, 2.2) * (1.0 - 0.18 * soft) * (1.0 - 0.52 * snow.a) * (1.0 - 0.5 * snow.r)
	hold *= 1.0 - 0.7 * flooded
	side = clampf(ask, -hold, hold)
	var over := maxf(absf(ask) - hold, 0.0) / GRIP
	var slide := signf(ask) * SKID * (1.0 - exp(-over * lerpf(0.8, 0.45, soft)))
	slip = lerpf(slip, slide, 1.0 - exp(-(7.0 if absf(slide) > absf(slip) else 4.5) * dt))
	dir = wrapf(dir + (side + gravity) / v * dt, -PI, PI)
	# come to a stop looking up or across the hill: the nose swings down it again, whatever the thumb does
	var hill := Vector2(n.x, n.z).length()
	if speed < 2.5 and hill > 0.04:
		dir = lerp_angle(dir, atan2(n.x, -n.z), minf(3.0 * smoothstep(2.5, 0.5, speed) * smoothstep(0.04, 0.15, hill) * dt, 1.0))

	var a := pull.dot(fwd)
	var c := AIR - (TUCK if tip < 0.15 else 0.0)
	a -= (GLIDE * lerpf(1.0, 0.7, snow.a)) * G * maxf(load, 0.0) * (1.0 if speed > 0.05 else 0.0) + c * speed * speed * pace
	# pushing snow aside: much of it until the board planes, and again when it is laid into a turn
	a -= soft * speed * (0.050 + 0.15 * (1.0 - planing) + 0.050 * (side / GRIP) * (side / GRIP))
	a -= SLIDE * lerpf(1.0, 1.25, soft) * (1.0 - 0.45 * snow.a) * sin(absf(slip)) * minf(speed / 6.0, 1.0)
	scraped = smoothstep(0.45, 0.8, snow.r) * minf(speed / 6.0, 1.0)
	a -= 5.5 * scraped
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
	# a hard turn on a steep loaded slope works at the layer underneath
	strain = maxf(load - 0.8, 0.0) * (0.3 + absf(side) / GRIP) * dt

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
		pos += vel * dt
		return
	load = lerpf(load, clampf(push, 0.0, 3.0), 1.0 - exp(-14.0 * dt))
	pos = next
	pos.y = mountain.height(pos.x, pos.z)
	_normal = m


## Up on a box or a rail.
func _mount(r: Rails.One) -> void:
	if air:                                  # what was turned on the way there counts as landed
		landed_spin = roundi(spin / PI)
		landed_flip = roundi(flip / TAU)
		landed_air = air_time
		landed_far = Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length()
		landed_drop = maxf(takeoff.y - pos.y, 0.0)
		if int(landed_spin) % 2 != 0:
			switched = not switched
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


## Is there air under the way it is going? Small ripples are for the knees.
func _worth(p: Vector3) -> bool:
	const T := 0.25
	var q := p + vel * T - Vector3(0, 0.5 * G * T * T, 0)
	return q.y - mountain.height(q.x, q.z) > lerpf(SEEN, 0.5, press)


func _level() -> void:
	spin = 0.0
	spin_v = 0.0
	flip = 0.0
	flip_v = 0.0


## The thumb came up: a real jump, and off a lip or just after it a big one.
func _pop() -> void:
	if not _can_pop or down > 0.0 or (air and air_time > LATE):
		return
	var edge_ := lip()
	popped = lerpf(JUMP, BIG, edge_)
	if not air:
		popped *= 1.0 - 0.2 * snow.g                  # deep snow gives way under the push
		takeoff = pos
		thrown = edge_ > 0.35
		_level()
	vel += _normal * popped
	_sprung = popped
	air = true
	air_time = 0.0
	load = 0.0
	side = 0.0
	_can_pop = false


## Seconds to the snow, the way it is flying.
func _left() -> float:
	var t := 0.0
	for i in 14:
		var on := t + 0.06 + 0.02 * i
		var q := pos + vel * on - Vector3(0, 0.5 * G * on * on, 0)
		if q.y < mountain.height(q.x, q.z):
			return (t + on) * 0.5
		t = on
	return t


## One way of turning in the air. A thumb held over keeps it going; let go, and it comes round to the next `whole`
## turn. What there is no time left for is not begun, so a small hop never throws anyone on their back.
## Gives the new speed.
static func _round(angle: float, v: float, ask: float, whole: float, fast: float, left: float, dt: float) -> float:
	var s := signf(ask) if ask != 0.0 else signf(v)
	var time_ := maxf(left - 0.07, 0.05)
	var next := (floorf(angle * s / whole + 0.02) + 1.0) * whole * s
	var need := absf(next - angle) / time_
	var want := 0.0
	if s != 0.0 and need < HURRY and (ask != 0.0 or absf(v) > 2.2):
		want = s * clampf(need, fast * maxf(absf(ask), 0.6) if ask != 0.0 else minf(absf(next - angle) * 7.0, fast), HURRY)
	else:
		var near := roundf(angle / whole) * whole
		want = clampf((near - angle) / minf(time_, 0.16), -HURRY, HURRY)
	return lerpf(v, want, 1.0 - exp(-(13.0 if ask != 0.0 else 24.0) * dt))


## In the air the thumb no longer steers where the rider goes: it turns them round, and over.
func _fly(dt: float) -> void:
	air_time += dt
	slip = lerpf(slip, 0.0, 1.0 - exp(-4.0 * dt))
	charge = maxf(charge - 0.8 * dt, 0.0)
	if twist != 0.0 or tumble != 0.0 or spin != 0.0 or flip != 0.0:
		var left := _left()
		spin_v = _round(spin, spin_v, twist, PI, TWIST, left, dt)
		flip_v = _round(flip, flip_v, tumble, TAU, FLIP, left, dt)
		spin += spin_v * dt
		flip += flip_v * dt
	vel.y -= G * dt
	vel *= 1.0 - AIR * vel.length() * dt
	pos += vel * dt
	speed = vel.length()
	if Vector2(vel.x, vel.z).length() > 0.5:
		dir = atan2(vel.x, -vel.z)
	var y := mountain.height(pos.x, pos.z)
	if pos.y > y:
		return
	air = false
	_sprung = 0.0
	_can_pop = true
	_normal = mountain.normal(pos.x, pos.z)
	pos.y = y
	snow = mountain.ground(pos.x, pos.z)
	landed = maxf(-vel.dot(_normal), 0.1)
	_sink_v = minf(landed * 0.8, 5.0)                    # it goes in deep, and floats up again
	var halves := roundi(spin / PI)
	var off := maxf(absf(spin - halves * PI), absf(flip - roundf(flip / TAU) * TAU))
	landed_air = air_time
	landed_spin = halves
	landed_flip = roundi(flip / TAU)
	landed_far = Vector2(pos.x - takeoff.x, pos.z - takeoff.z).length()
	landed_drop = takeoff.y - pos.y
	strain = landed * 0.16
	vel -= _normal * vel.dot(_normal)
	speed = vel.length()
	load = 1.0 + landed * 0.15
	_level()
	if halves % 2 != 0:
		switched = not switched
	if landed > HARD + SOFT * snow.g + 1.5 * press or off > OFF and speed > 4.0 or snow.r > 0.7 and landed > 5.0:
		_crash("landing")
		return
	if off > 0.45:
		speed *= 0.8
		vel *= 0.8


## On the flat: left, right, left is a push each time; a thumb held in the middle shuffles along.
func _skate(steer: float, _dt: float) -> void:
	var flat := smoothstep(0.982, 0.992, _normal.y)
	if flat <= 0.0 or speed > SKATE_MAX:
		return
	if absf(steer) > 0.3 and signf(steer) != _skated:
		if time - _skate_at < 1.3 and _skated != 0.0:
			speed += SKATE * flat * (1.0 - smoothstep(SKATE_MAX - 3.0, SKATE_MAX, speed))
			popped = 0.01
			skated = signf(steer)
			slip = 0.55 * skated                   # the tail is kicked round
		_skated = signf(steer)
		_skate_at = time
	if scoot and speed < 4.0:
		speed += 3.4 * flat * _dt


var scoot := false                    # a thumb is down: the rider wants to get going


# --- what goes wrong

func _crash(what: String) -> void:
	hit = what
	down = 1.5
	air = false
	pos.y = mountain.height(pos.x, pos.z)
	_normal = mountain.normal(pos.x, pos.z)
	_level()
	slip = 0.0
	charge = 0.0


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
	if into > BUMP_FALL and fall:
		_crash("rider")
		return
	vel += n * into * 0.6
	speed = maxf(vel.length(), 2.0)
	dir = atan2(vel.x, -vel.z)


## Down: the body slides and rolls on by itself, further where it is steep, and gets up when it has slowed.
func _tumble(dt: float) -> void:
	var n := _normal
	var pull := Vector3(0, -G, 0)
	pull -= n * pull.dot(n)
	vel -= n * vel.dot(n)
	vel += pull * dt
	var v := vel.length()
	if v > 0.01:
		vel *= maxf(v - (0.62 + 0.25 * snow.g) * G * n.y * dt, 0.0) / v
	if flooded > 0.0:
		vel = vel.lerp(flood, 1.0 - exp(-4.0 * flooded * dt))
	vel = vel.limit_length(24.0)
	speed = vel.length()
	pos += vel * dt
	pos.y = mountain.height(pos.x, pos.z)
	_normal = mountain.normal(pos.x, pos.z)
	if speed > 0.5:
		dir = atan2(vel.x, -vel.z)
	if speed < 4.0 and flooded < 0.2:
		down -= dt
	else:
		down = maxf(down - dt * 0.4, 0.5)
	if down <= 0.0:
		rise()


## Up again, looking down the slope.
func rise() -> void:
	down = 0.0
	var fall := Vector2(_normal.x, _normal.z)
	if fall.length() > 0.05:
		dir = atan2(fall.x, -fall.y) + (0.9 if wrapf(dir - atan2(fall.x, -fall.y), -PI, PI) > 0.0 else -0.9)
	speed = maxf(speed, 1.0)
	vel = _along(dir, _normal) * speed
	edge = 0.0
	edge_v = 0.0
	load = 1.0


func _swept(dt: float) -> void:
	vel = vel.lerp(flood, 1.0 - exp(-2.2 * flooded * dt))
	if not air:
		speed = vel.length()
		if speed > 1.0:
			dir = lerp_angle(dir, atan2(vel.x, -vel.z), 1.0 - exp(-1.5 * flooded * dt))


func _meet_things() -> void:
	var t := mountain.stands(pos.x, pos.z, 1.15)
	if t == Vector3.INF or down > 0.0:
		return
	var rock := t.z >= 1000.0
	var r := fmod(t.z, 1000.0)
	var over := pos.y - mountain.height(t.x, t.y)
	if over > (r * 0.9 if rock else 9.0):
		return
	var away := Vector2(pos.x - t.x, pos.z - t.y)
	var far := away.length()
	if not rock:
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
		_crash("rock" if rock else "tree")
	elif speed > 0.3:
		dir = atan2(vel.x, -vel.z)
