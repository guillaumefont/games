class_name Drift
extends RefCounted
## Drift mode (Guillaume, 2026-12-11: "I realize the fun part is the drift. Make a mode centered
## about drift racing"). Alone on a circuit, two laps: slide the car to score. No nodes here, so the
## headless tests run the same scoring as the game.
##
## While the car slides (nose off its direction of travel), points pour into the running CHAIN:
## more for a bigger angle, more for more speed. Straighten up and the chain waits a moment (GRACE):
## start another slide in time and it links, adding x1 to the multiplier, but only if the slide
## before it was a real one (MIN_LINK s: a wiggle doesn't count). A long unbroken slide also adds
## x1 every HOLD_STEP seconds. Let the grace run out and the chain is banked: chain x multiplier
## goes into the score. Leave the track (past the road and its kerb) or touch a wall and the chain
## is lost AND PENALTY points come off the score (Guillaume, 2026-12-12: "Drift multiplier goes up
## too quickly, and I should be penalized for going off track").
## Same two controls as racing: holding a turn is what throws the tail out.

const MIN_ANGLE := 0.17     # rad (~10 degrees) of slide before it counts
const FULL_ANGLE := 0.75    # rad (~43 degrees): full points
const MIN_SPEED := 11.0     # m/s; slower slides don't count
const RATE := 110.0         # points per second at full angle and REF_SPEED
const REF_SPEED := 28.0
const GRACE := 1.3          # s to start the next slide and keep the chain
# The multiplier, after "goes up too quickly" (2026-12-12 morning: was x1 per 2 s held, any slide
# linked) then "It seems hard to keep the multiplier up" (afternoon, after 5 s and 1 s): a test
# driver with a human's reaction averaged x1.6 there; with these it averages x3-5.
const HOLD_STEP := 3.0      # s of one slide for another x1
const MIN_LINK := 0.6       # s a slide must last for the next one to raise the multiplier
const MAX_MULT := 8
const LAPS := 2
# Off the track = all four wheels past the edge line (the car's centre a metre past it), as in
# real track limits, for OFF_GRACE s. With the centre on the line, a test driver following the
# racing line was "off" 5-12 times in two laps of plain driving.
const OFF_GRACE := 0.3
const OFF_MARGIN := 1.0
const PENALTY := 300        # points off the score for leaving the track or hitting a wall

var road_half := 0.0  # the track's half width (Sim.Track.half)
var score := 0
var chain := 0.0
var mult := 1
var sliding := false
var grace := 0.0      # time left to link (counts down after a slide ends)
var held := 0.0       # length of the current slide
var angle := 0.0      # slide angle now, degrees (HUD)
var best_chain := 0   # the biggest banked chain (chain x mult)
var drift_time := 0.0
var lost := 0         # chains lost to walls or leaving the track
var penalties := 0    # points taken off the score
var raw := 0.0        # every slide point earned, before multipliers and losses (calibration)
var _knocks := -1
var _off := 0.0
var _was_off := false
var _slide_len := 0.0
var _last_slide := 0.0  # how long the slide that just ended lasted


func _init(half := 0.0) -> void:
	road_half = half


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
	# a wall or leaving the track (the paved run-off counts as off) ends the chain, its points
	# are lost, and a penalty comes off the score: once per excursion
	var off_now := c.surface != "road" and c.surface != "kerb" and absf(c.off) > road_half + OFF_MARGIN
	_off = _off + dt if off_now else 0.0
	var why := ""
	if c.knocks != _knocks:
		why = "wall"
	elif _off > OFF_GRACE and not _was_off:
		why = "off"
	_was_off = _off > OFF_GRACE
	_knocks = c.knocks
	if why != "":
		var pen := mini(PENALTY, score)
		score -= pen
		penalties += pen
		if chain > 0.0:
			lost += 1
		ev.append({"type": "lost", "points": pending(), "why": why, "penalty": pen})
		_reset()
		return ev
	if _was_off:
		return ev  # no points until back on the track
	var now := slip > MIN_ANGLE and c.s > MIN_SPEED
	if now:
		if not sliding:
			sliding = true
			held = 0.0
			_slide_len = 0.0
			if grace > 0.0 and chain > 0.0 and mult < MAX_MULT and _last_slide >= MIN_LINK:
				mult += 1
				ev.append({"type": "link", "mult": mult})
		held += dt
		_slide_len += dt
		if held >= HOLD_STEP:
			held -= HOLD_STEP
			if mult < MAX_MULT:
				mult += 1
				ev.append({"type": "link", "mult": mult})
		drift_time += dt
		var a := clampf((slip - MIN_ANGLE) / (FULL_ANGLE - MIN_ANGLE), 0.0, 1.0)
		var gain := dt * RATE * (0.35 + 0.65 * a) * clampf(c.s / REF_SPEED, 0.4, 1.4)
		chain += gain
		raw += gain
		grace = GRACE
	else:
		if sliding:
			_last_slide = _slide_len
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
	_last_slide = 0.0


## A keyboard driver who drifts (tests, screenshots, the autopilot in drift mode): steers for the
## road ahead and throws the car sideways into every bend it comes to too fast. Returns -1, 0 or 1.
static func bot_key(t: Sim.Track, p: Sim.Car) -> float:
	var k := (p.idx + roundi((8.0 + p.s * 0.45) / t.ds)) % t.n
	var ang := Sim.wrap_angle(atan2(t.ly[k] - p.y, t.lx[k] - p.x) - p.h)
	var want := signf(ang) if absf(ang) > 0.07 else 0.0
	var corner := Sim.corner_ahead(t, p.idx, p.s)
	if corner[0] != 0.0 and p.s > corner[1]:
		want = corner[0]
	# at the edge and still heading out: turn back in
	if absf(p.off) > t.half and sin(p.va - t.heading(p.idx)) * signf(p.off) > 0.0:
		want = -signf(p.off)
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
# How the surfaces feel (Guillaume, 2026-12-12: "asphalt should stick, and when you go into drift,
# should be quite sudden, because you lose grip ... dirt should be more progressive because you have
# less grip"). Tarmac: the tail holds, then lets go all at once and the car is sliding. Dirt: less
# grip, and the slide starts early and grows as you hold the turn. Races keep their own feel.
const TUNING := {"lift": 0.5,
	"onset_tarmac": 3.2, "slide_from_tarmac": 0.62, "kick_tarmac": 1.35,
	"onset_gravel": 0.7, "slide_from_gravel": 0.3, "kick_gravel": 0.8, "loose_k": 0.85}
const LEVEL := "normal"

## Medal targets for a circuit (bronze, silver, gold), from how much it turns: every radian of
## bend is a chance to slide. PER_RADIAN is about the slide points (before multipliers) that
## tests/drift_test.gd's keyboard driver earns per radian per lap, so the targets ask for that much
## sliding banked at about x1.5 (bronze), x3 (silver) and x5 (gold) with nothing lost.
const PER_RADIAN := 90.0
static var _targets := {}


static func targets(def: Dictionary) -> Array:
	if _targets.has(def.id):
		return _targets[def.id]
	var t := Sim.build_track(def)
	var turn := 0.0
	for i in t.n:
		turn += absf(t.curv[i]) * t.ds
	# medal_k: a track whose long sweepers make big multipliers easy asks for more
	var base: float = turn * PER_RADIAN * LAPS * def.get("medal_k", 1.0)
	_targets[def.id] = [_round(base * 1.5), _round(base * 3.0), _round(base * 5.0)]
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
