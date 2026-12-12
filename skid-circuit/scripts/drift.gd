class_name Drift
extends RefCounted
## Drift mode (Guillaume, 2026-12-11: "I realize the fun part is the drift. Make a mode centered
## about drift racing"). Alone on a circuit, two laps: slide the car to score. No nodes here, so the
## headless tests run the same scoring as the game.
##
## While the car slides (nose off its direction of travel), points pour into the running CHAIN:
## more for a bigger angle, more for more speed. Straighten up and the chain waits a moment (GRACE):
## start another slide in time and it links, adding x1 to the multiplier. A long unbroken slide
## also adds x1 every HOLD_STEP seconds. Let the grace run out and the chain is banked: chain x
## multiplier goes into the score. Touch a wall or put the car on the grass and the chain is lost.
## Same two controls as racing: holding a turn is what throws the tail out.

const MIN_ANGLE := 0.17     # rad (~10 degrees) of slide before it counts
const FULL_ANGLE := 0.75    # rad (~43 degrees): full points
const MIN_SPEED := 11.0     # m/s; slower slides don't count
const RATE := 110.0         # points per second at full angle and REF_SPEED
const REF_SPEED := 28.0
const GRACE := 1.3          # s to start the next slide and keep the chain
const HOLD_STEP := 2.0      # s of one slide for another x1
const MAX_MULT := 8
const LAPS := 2
const GRASS_GRACE := 0.5   # s on the grass before the chain is lost (a dropped wheel is forgiven)

var score := 0
var chain := 0.0
var mult := 1
var sliding := false
var grace := 0.0      # time left to link (counts down after a slide ends)
var held := 0.0       # length of the current slide
var angle := 0.0      # slide angle now, degrees (HUD)
var best_chain := 0   # the biggest banked chain (chain x mult)
var drift_time := 0.0
var lost := 0         # chains lost to walls or grass
var _knocks := -1
var _grass := 0.0


## The chain as it would bank now.
func pending() -> int:
	return int(chain) * mult


## Advances the scoring by dt for car c. Returns events: {"type": "link", "mult"},
## {"type": "bank", "points"}, {"type": "lost", "points", "why"}.
func step(c: Sim.Car, dt: float) -> Array:
	var ev := []
	if _knocks < 0:
		_knocks = c.knocks
	var slip := absf(c.body_slip)
	angle = rad_to_deg(slip)
	# a wall or the grass ends the chain, and its points are lost
	var why := ""
	_grass = _grass + dt if c.surface == "grass" else 0.0
	if c.knocks != _knocks:
		why = "wall"
	elif _grass > GRASS_GRACE:
		why = "grass"
	_knocks = c.knocks
	if why != "":
		if chain > 0.0:
			ev.append({"type": "lost", "points": pending(), "why": why})
			lost += 1
		_reset()
		return ev
	var now := slip > MIN_ANGLE and c.s > MIN_SPEED and _grass == 0.0
	if now:
		if not sliding:
			sliding = true
			held = 0.0
			if grace > 0.0 and chain > 0.0 and mult < MAX_MULT:
				mult += 1
				ev.append({"type": "link", "mult": mult})
		held += dt
		if held >= HOLD_STEP:
			held -= HOLD_STEP
			if mult < MAX_MULT:
				mult += 1
				ev.append({"type": "link", "mult": mult})
		drift_time += dt
		var a := clampf((slip - MIN_ANGLE) / (FULL_ANGLE - MIN_ANGLE), 0.0, 1.0)
		chain += dt * RATE * (0.35 + 0.65 * a) * clampf(c.s / REF_SPEED, 0.4, 1.4)
		grace = GRACE
	else:
		sliding = false
		if grace > 0.0:
			grace -= dt
			if grace <= 0.0:
				ev.append_array(bank())
	return ev


## Banks the running chain (the grace ran out, or the run ended).
func bank() -> Array:
	var p := pending()
	_reset()
	if p <= 0:
		return []
	score += p
	best_chain = maxi(best_chain, p)
	return [{"type": "bank", "points": p}]


func _reset() -> void:
	chain = 0.0
	mult = 1
	sliding = false
	grace = 0.0
	held = 0.0


## A keyboard driver who drifts (tests, screenshots, the autopilot in drift mode): steers for the
## road ahead and throws the car sideways into every bend it comes to too fast. Returns -1, 0 or 1.
static func bot_key(t: Sim.Track, p: Sim.Car) -> float:
	var k := (p.idx + roundi((8.0 + p.s * 0.45) / t.ds)) % t.n
	var ang := Sim.wrap_angle(atan2(t.ly[k] - p.y, t.lx[k] - p.x) - p.h)
	var want := signf(ang) if absf(ang) > 0.07 else 0.0
	var corner := Sim.corner_ahead(t, p.idx, p.s)
	if corner[0] != 0.0 and p.s > corner[1]:
		want = corner[0]
	return want


## A word for a banked chain, by its size.
static func praise(points: int) -> String:
	if points >= 6000:
		return "LEGENDARY"
	if points >= 3000:
		return "INSANE"
	if points >= 1500:
		return "HUGE DRIFT"
	if points >= 700:
		return "GREAT DRIFT"
	if points >= 250:
		return "NICE DRIFT"
	return "DRIFT"


## The handling in drift mode: the Medium feel the player knows, but the throttle stays half on
## in a held turn, so a slide is driven on the power instead of bogging down.
const TUNING := {"lift": 0.5}
const LEVEL := "normal"

## Medal targets for a circuit (bronze, silver, gold), from how much it turns: every radian of
## bend is a chance to slide. PER_RADIAN is about what tests/drift_test.gd's keyboard driver scores
## (it loses a chain in most corners): bronze is half that, silver matches it, gold takes long
## linked chains.
const PER_RADIAN := 300.0
static var _targets := {}


static func targets(def: Dictionary) -> Array:
	if def.has("drift_targets"):
		return def.drift_targets  # a drift track sets its own (it chains far longer)
	if _targets.has(def.id):
		return _targets[def.id]
	var t := Sim.build_track(def)
	var turn := 0.0
	for i in t.n:
		turn += absf(t.curv[i]) * t.ds
	var base := turn * PER_RADIAN * LAPS
	_targets[def.id] = [_round(base * 0.5), _round(base * 1.0), _round(base * 2.5)]
	return _targets[def.id]


## Medals won on a circuit with its best score: 0 to 3 (bronze, silver, gold).
static func medals(def: Dictionary, best: int) -> int:
	var tg := targets(def)
	var n := 0
	for v in tg:
		if best >= v:
			n += 1
	return n


static func _round(v: float) -> int:
	return maxi(500, roundi(v / 500.0) * 500)
