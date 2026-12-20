class_name Skier
extends RefCounted
## The skier's physics on the Domain's terrain, node-free and deterministic (60 Hz steps).
##
## One input: `steer` -1 (the skier's left), 0 or +1 (right), from one touch on a half of the
## screen. Heading 0 is straight down (+z); seen from behind, the skier's right is -x.
## The skier carves at a rate that grows with speed up to TURN; turning costs speed (CARVE).
## Hands off, the skis drift back to the fall line (RECENTER), so letting go means "go down":
## that is what makes one-finger steering easy. Gravity along the skis, snow friction and air
## drag set the speed. A tree means a crash: a short tumble, then the skier stands up on the
## piste's centre line at the same depth.

const G := 9.81
const MU := 0.05               # snow friction
const DRAG := 0.0055           # air drag, per (m/s)^2
const TURN := 1.55             # rad/s at full carve
const CARVE := 0.22            # speed lost per second at full carve, as a fraction
const RECENTER := 1.1          # 1/s, how fast free skis come back to the fall line
const MAX_ACROSS := 1.45       # rad, the most the skis can point away from the fall line
const MIN_SPEED := 2.0         # skating: never quite stops
const RADIUS := 0.45
const CRASH_TIME := 1.4

var domain: Domain
var piste: Dictionary
var pos := Vector2.ZERO        # (x, z)
var heading := 0.0             # rad, 0 = straight down the domain (+z), + turns to +x (skier's left)
var speed := 0.0
var steer := 0.0               # last input (for the body's lean)
var crash_t := 0.0             # > 0 while tumbling
var crashes := 0
var events: Array = []         # [kind, ...] since the last read: "crash"


func _init(d: Domain, p: Dictionary) -> void:
	domain = d
	piste = p
	var z: float = p.z0 + 4.0
	pos = Vector2(Domain.center_x(p, z), z)
	heading = fall_line()
	speed = 4.0


func dir() -> Vector2:
	return Vector2(sin(heading), cos(heading))


func height() -> float:
	return domain.height(pos.x, pos.y)


func fall_line() -> float:
	var g := domain.grad(pos.x, pos.y)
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
	var fl := fall_line()
	# heading relative to the fall line, kept in (-PI, PI]
	var rel := wrapf(heading - fl, -PI, PI)
	if steer != 0.0:
		var rate := TURN * clampf(0.45 + speed / 14.0, 0.45, 1.0)
		rel -= steer * rate * dt
		speed -= speed * CARVE * absf(steer) * dt
	else:
		rel *= exp(-RECENTER * dt)
	rel = clampf(rel, -MAX_ACROSS, MAX_ACROSS)
	heading = fl + rel
	# gravity along the skis, friction, drag
	var d := dir()
	var g := domain.grad(pos.x, pos.y)
	var s := g.dot(d)                          # rise per metre along the skis
	var a := -G * s / sqrt(1.0 + s * s) - MU * G - DRAG * speed * speed
	speed = maxf(speed + a * dt, MIN_SPEED)
	var nxt := pos + d * speed * dt
	# side walls of the domain: slide along them
	var lim := Domain.HALF - 6.0
	if absf(nxt.x) > lim:
		nxt.x = signf(nxt.x) * lim
		speed *= 0.97
	nxt.y = clampf(nxt.y, 0.0, Domain.LENGTH)
	pos = nxt
	if domain.tree_hit(pos.x, pos.y, RADIUS) != Vector2.INF:
		crash_t = CRASH_TIME
		crashes += 1
		events.append(["crash"])


func _stand_up() -> void:
	pos.x = Domain.center_x(piste, pos.y)
	heading = fall_line()
	speed = MIN_SPEED


func crashed() -> bool:
	return crash_t > 0.0
