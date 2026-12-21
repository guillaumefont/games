class_name Skier
extends RefCounted
## The skier's physics on a terrain, node-free and deterministic (60 Hz steps). The terrain is
## the ski prototype's Domain or a Slope of the generated station (duck-typed: height, grad,
## normal, tree_hit, bounds, stand_up_point).
##
## One input: `steer` from -1 (full turn to the skier's left) through 0 (straight) to +1
## (full right), from where one finger rests across the screen (Guillaume, 2026-12-20:
## "progressive" controls, centre = straight, the further out the sharper the turn). Heading 0 is straight down (+z); seen from behind, the skier's right is -x.
## The skier carves at a rate that grows with speed up to TURN; turning costs speed (CARVE).
## Hands off, the skis drift back to the fall line (RECENTER), so letting go means "go down":
## that is what makes one-finger steering easy. Gravity along the skis, snow friction and air
## drag set the speed. A tree means a crash: a short tumble, then the skier stands up on the
## nearest piste's centre line at the same depth.

const G := 9.81
const MU := 0.05               # snow friction
const DRAG := 0.009            # air drag, per (m/s)^2: ~90 km/h at most on the steepest part
const TURN := 2.1              # rad/s at full carve
const CARVE := 0.22            # speed lost per second at full carve, as a fraction
const RECENTER := 1.1          # 1/s, how fast free skis come back to the fall line
const MAX_ACROSS := 1.45       # rad, the most the skis can point away from the fall line
const FLAT := 0.06              # rise per metre below which the skis turn freely (no fall line)
const MIN_SPEED := 2.0         # skating: never quite stops
const RADIUS := 0.45
const CRASH_TIME := 1.4
const TAKEOFF := 0.03          # m the snow must fall below the flight path in one step

var domain                     # Domain or Slope
var pos := Vector2.ZERO        # (x, z)
var heading := 0.0             # rad, 0 = straight down the domain (+z), + turns to +x (skier's left)
var speed := 0.0
var min_speed := MIN_SPEED     # the player's skier can stop (and skate off); the bot never does
var steer := 0.0               # last input (for the body's lean)
var crash_t := 0.0             # > 0 while tumbling
var crashes := 0
var y := 0.0                   # height of the skis (the snow's, except in the air)
var vy := 0.0                  # vertical speed
var air := false               # flying off a jump (or a mogul's crest at speed)
var air_t := 0.0
var events: Array = []         # [kind, ...] since the last read: "crash"


func _init(d, at: Vector2, start_speed := 4.0) -> void:
	domain = d
	pos = at
	heading = fall_line()
	speed = start_speed
	y = d.height(at.x, at.y)
	vy = _ground_vy()


## A skier just above piste p's start gate, about to go through it.
static func at_gate(d: Domain, p: Dictionary, before := 6.0) -> Skier:
	var z := Domain.START_Z - before
	return Skier.new(d, Vector2(Domain.center_x(p, Domain.START_Z), z))


## Puts the skier on the snow at `at` (z in .y), keeping heading and speed.
func place(at: Vector2) -> void:
	pos = at
	air = false
	y = domain.height(at.x, at.y)
	vy = _ground_vy()


func dir() -> Vector2:
	return Vector2(sin(heading), cos(heading))


func height() -> float:
	return y


func fall_line() -> float:
	var g: Vector2 = domain.grad(pos.x, pos.y)
	if g.length() < 0.0001:
		return 0.0
	return atan2(-g.x, -g.y)


func step(dt: float, input: float) -> void:
	steer = clampf(input, -1.0, 1.0)
	if crash_t > 0.0:
		crash_t -= dt
		if crash_t <= 0.0:
			_stand_up()
		return
	if air:
		_fly(dt)
		return
	var rate := TURN * clampf(0.45 + speed / 14.0, 0.45, 1.0)
	speed -= speed * CARVE * absf(steer) * dt
	if domain.grad(pos.x, pos.y).length() < FLAT:
		# on the flat there is no fall line: the skis point where they are steered
		heading -= steer * rate * dt
	else:
		var fl := fall_line()
		# heading relative to the fall line, kept in (-PI, PI]
		var rel := wrapf(heading - fl, -PI, PI)
		rel -= steer * rate * dt
		# the less the skier steers, the more the skis come back to the fall line
		rel *= exp(-RECENTER * (1.0 - absf(steer)) * dt)
		rel = clampf(rel, -MAX_ACROSS, MAX_ACROSS)
		heading = fl + rel
	# gravity along the skis, friction, drag
	var d := dir()
	var g: Vector2 = domain.grad(pos.x, pos.y)
	var s := g.dot(d)                          # rise per metre along the skis
	var a := -G * s / sqrt(1.0 + s * s) - MU * G - DRAG * speed * speed
	speed = maxf(speed + a * dt, min_speed)
	var nxt := pos + d * speed * dt
	# side walls of the terrain: slide along them
	var b: Rect2 = domain.bounds()
	if nxt.x < b.position.x or nxt.x > b.end.x:
		nxt.x = clampf(nxt.x, b.position.x, b.end.x)
		speed *= 0.97
	nxt.y = clampf(nxt.y, b.position.y, b.end.y)
	pos = nxt
	# the snow falls away faster than a body would (a jump's lip): take off
	var h: float = domain.height(pos.x, pos.y)
	var ballistic := y + vy * dt - 0.5 * G * dt * dt
	if h < ballistic - TAKEOFF and speed > 8.0:
		air = true
		air_t = 0.0
		y = ballistic
		vy -= G * dt
		events.append(["jump"])
	else:
		vy = (h - y) / dt
		y = h
	if domain.tree_hit(pos.x, pos.y, RADIUS) != Vector2.INF:
		crash_t = CRASH_TIME
		crashes += 1
		events.append(["crash"])


## In the air: the skis keep their heading and speed (a little steering, drag), gravity pulls.
func _fly(dt: float) -> void:
	air_t += dt
	heading -= steer * TURN * 0.3 * dt
	speed = maxf(speed - DRAG * speed * speed * dt, MIN_SPEED)
	pos += dir() * speed * dt
	var b: Rect2 = domain.bounds()
	pos.y = clampf(pos.y, b.position.y, b.end.y)
	vy -= G * dt
	y += vy * dt
	var h: float = domain.height(pos.x, pos.y)
	if y - h < 6.0 and domain.tree_hit(pos.x, pos.y, RADIUS) != Vector2.INF:
		air = false
		y = h
		crash_t = CRASH_TIME
		crashes += 1
		events.append(["crash"])
		return
	if y <= h:
		air = false
		y = h
		vy = _ground_vy()
		events.append(["land", air_t])


## The vertical speed of skis following the snow at the current speed and heading.
func _ground_vy() -> float:
	return domain.grad(pos.x, pos.y).dot(dir()) * speed


func _stand_up() -> void:
	pos = domain.stand_up_point(pos)
	heading = fall_line()
	speed = MIN_SPEED
	air = false
	y = domain.height(pos.x, pos.y)
	vy = _ground_vy()


func crashed() -> bool:
	return crash_t > 0.0
