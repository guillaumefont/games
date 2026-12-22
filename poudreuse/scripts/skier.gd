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
##
## Skill (Guillaume on build 1016: "descending a slope requires no skill whatsoever"): the
## edges hold only so much (GRIP). Asking a sharper turn than that at speed makes the skis
## skid, which scrubs speed (that is how you slow down); asking far more than they hold, fast,
## for a moment catches an edge: a fall. Rollers throw a fast skier in the air, and a landing
## with the skis across the slope, or flat onto a steep landing, is a fall too. Off the pistes
## the soft snow holds the skis back (POWDER_DRAG, by its depth). A fall costs CRASH_TIME and
## all the speed.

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
const CRASH_TIME := 2.2
const GRIP := 10.0             # m/s^2 of sideways pull the edges hold before skidding
const SKID := 0.9              # speed scrubbed per second when skidding twice past the grip
const CATCH := 2.3             # times the grip asked for...
const CATCH_SPEED := 15.0      # ...above this speed (m/s, 54 km/h)...
const CATCH_TIME := 0.3        # ...for this long (s): an edge catches
const LAND_HARD := 12.0        # m/s into the snow a landing absorbs (a flat landing from ~7 m)
const LAND_FLIGHT := 0.3       # s in the air before a landing can be a fall
const POWDER_DRAG := 1.4       # per second per metre of soft snow
const ABSORB := 1.8            # g the legs can pull the body down over a crest before it flies
const TAKEOFF := 0.03          # m the snow must fall below the flight path in one step

var domain                     # Domain or Slope
var pos := Vector2.ZERO        # (x, z)
var heading := 0.0             # rad, 0 = straight down the domain (+z), + turns to +x (skier's left)
var speed := 0.0
var min_speed := MIN_SPEED     # the player's skier can stop (and skate off); the bot never does
var steer := 0.0               # last input (for the body's lean)
var crash_t := 0.0             # > 0 while tumbling
var crashes := 0
var last_impact := 0.0         # how hard the last landing was (m/s into the snow)
var skid := 0.0                # > 0 while the skis skid (how far past the grip)
var depth := 0.0               # how deep the skis are in the snow (m)
var _over := 0.0               # how long the edges have been asked far too much
var skill := false             # the station's rules (grip, rollers, landings, powder); the old
                               # gate prototype's Domain keeps its forgiving physics
var y := 0.0                   # height of the skis (the snow's, except in the air)
var vy := 0.0                  # vertical speed
var air := false               # flying off a jump (or a mogul's crest at speed)
var air_t := 0.0
var events: Array = []         # [kind, ...] since the last read: "crash"


func _init(d, at: Vector2, start_speed := 4.0) -> void:
	domain = d
	skill = d.has_method("depth")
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
	# the edges hold GRIP: past it the skis turn only that much and skid, scrubbing speed
	var ask := speed * rate * absf(steer)
	skid = 0.0
	if skill and ask > GRIP and speed > 1.0:
		skid = ask / GRIP - 1.0
		rate *= GRIP / ask
		speed -= speed * SKID * minf(skid, 2.0) * 0.5 * dt
	_over = _over + dt if skill and ask > GRIP * CATCH and speed > CATCH_SPEED else maxf(_over - 2.0 * dt, 0.0)
	if _over > CATCH_TIME:
		_fall("edge")
		return
	depth = domain.depth(pos.x, pos.y) if skill else 0.0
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
	var a := -G * s / sqrt(1.0 + s * s) - MU * G - DRAG * speed * speed - POWDER_DRAG * maxf(depth - 0.06, 0.0) * speed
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
	# the legs soak up a convex roll until the snow falls away faster than ABSORB g (a kicker's
	# lip, going up, can't be soaked up: off it the skier flies)
	var pull := G * (ABSORB if skill and vy <= 0.0 else 1.0)
	var ballistic := y + vy * dt - 0.5 * pull * dt * dt
	if h < ballistic - TAKEOFF and speed > 8.0:
		air = true
		air_t = 0.0
		y = ballistic
		vy -= G * dt
		events.append(["jump"])
	else:
		# (kept near what the slope under the skis says: a kink in the snow is no springboard)
		var gv := _ground_vy()
		vy = clampf((h - y) / dt, gv - 2.0, gv + 1.0) if skill else (h - y) / dt
		y = h
	if domain.tree_hit(pos.x, pos.y, RADIUS) != Vector2.INF:
		_fall("tree")


## A fall: a tumble, the speed gone.
func _fall(why: String) -> void:
	crash_t = CRASH_TIME
	crashes += 1
	speed = 0.0
	skid = 0.0
	_over = 0.0
	air = false
	y = domain.height(pos.x, pos.y)
	events.append(["crash", why])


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
		_fall("tree")
		return
	if y <= h:
		air = false
		y = h
		var ground := _ground_vy()
		var g: Vector2 = domain.grad(pos.x, pos.y)
		# how hard the body meets the snow, square to it; a real flight (not a hop off a kink)
		# landing harder than the legs take is a fall (the skis always point where they go,
		# so a landing is never "across")
		var impact := (ground - vy) / sqrt(1.0 + g.length_squared())
		if skill and air_t > LAND_FLIGHT and impact > LAND_HARD:
			_fall("landing")
			return
		last_impact = impact
		vy = ground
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
