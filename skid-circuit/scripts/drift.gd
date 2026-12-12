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
## keeps its points but its multiplier goes back to x1 (no penalty since 2026-12-12 evening) (Guillaume, 2026-12-12: "Drift multiplier goes up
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
# A wall or a trip off the track (Guillaume, 2026-12-12 evening: "Combo reset and penalty is too
# punishing", then "In case of off-road reset the combo to 1 but remove the 300 point penalty"):
# then "When going off track the multiplier should reset to 1 not the score": the chain carries on
# with its points so far kept (counted at x1, `carried`) and only the multiplier drops to x1.
const PENALTY := 0          # points off the score for leaving the track or hitting a wall (was 300)
const CRASH_KEEP := 1.0     # share of the running chain's points carried on (at x1) after a crash

var road_half := 0.0  # the track's half width (Sim.Track.half)
var score := 0
var chain := 0.0
var carried := 0      # chain points from before a crash: kept, counted at x1 when the chain banks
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
	return carried + int(chain) * mult


## The running chain's points as shown (before the multiplier).
func chain_shown() -> int:
	return carried + int(chain)


## Advances the scoring by dt for car c. Returns events: {"type": "link", "mult"},
## {"type": "bank", "points"}, {"type": "lost", "points", "why"}.
func step(c: Sim.Car, dt: float) -> Array:
	var ev := []
	if _knocks < 0:
		_knocks = c.knocks
	var slip := absf(c.body_slip)
	angle = rad_to_deg(slip)
	# a wall or leaving the track (the paved run-off counts as off) drops the multiplier to x1;
	# the chain and the score keep their points: once per excursion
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
		var pen := clampi(score, 0, PENALTY)
		score -= pen
		penalties += pen
		var before := pending()
		var drop := mult - 1
		var live := chain > 0.0 or carried > 0
		if live:
			lost += 1
			# the chain goes on: its points so far are kept at x1, the multiplier starts again
			carried += int(chain * CRASH_KEEP)
			chain = 0.0
			grace = GRACE
		mult = 1
		sliding = false
		held = 0.0
		_last_slide = 0.0  # the next slide doesn't link up straight away
		ev.append({"type": "lost", "points": before - pending(), "why": why, "penalty": pen, "drop": drop})
		return ev
	if _was_off:
		return ev  # no points until back on the track
	var now := slip > MIN_ANGLE and c.s > MIN_SPEED
	if now:
		if not sliding:
			sliding = true
			held = 0.0
			_slide_len = 0.0
			if grace > 0.0 and (chain > 0.0 or carried > 0) and mult < MAX_MULT and _last_slide >= MIN_LINK:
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
	carried = 0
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
	"onset_gravel": 0.7, "slide_from_gravel": 0.3, "kick_gravel": 0.8, "loose_k": 0.85,
	"hold_angle": true,
	"wheel_from_tarmac": 0.45, "angle_from_tarmac": 0.3, "hold_tarmac": 6.0,
	"wheel_from_gravel": 0.2, "angle_from_gravel": 0.1, "hold_gravel": 3.5}
const LEVEL := "normal"

## Medal targets for a circuit (bronze, silver, gold), from how much it turns: every radian of
## bend is a chance to slide. PER_RADIAN is about the slide points (before multipliers) that
## tests/drift_test.gd's keyboard driver earns per radian per lap, so the targets ask for that much
## sliding banked at about x1.5 (bronze), x3.5 (silver) and x7 (gold) (silver and gold raised from
## x3 / x5 when crashes stopped costing points, 2026-12-12: the test driver passed gold).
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
	_targets[def.id] = [_round(base * 1.5), _round(base * 3.5), _round(base * 7.0)]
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


# ---------------------------------------------------------------------------------------
# Drift race (Guillaume, 2026-12-12): race rivals on the same scoring. The most points at the end
# wins, not the first home. The first car across the line loses nothing, but from that moment every
# car still racing bleeds points each second until it finishes: slide to score, but don't dawdle.

const RACE_RIVALS := 3
const RACE_LAPS := 2
## Points lost per second by each car still racing once the first car has finished. A rival
## banks about 100 points a second over a race (multipliers in), so a car still out loses more
## than it can slide back: about 10% of a winning score for 10 s behind.
const BLEED := 100
## After the first finish, the race ends anyway after this long (the rest stop bleeding there).
const CUTOFF := 20.0


## An AI drifter: the drifting keyboard driver with a reaction time, and a style. `eager` < 1
## throws the car sideways earlier (more sliding, slower); `look` shifts where it aims.
class Rival:
	var react := 0.15
	var eager := 1.0
	var look := 0.0
	var lane := 0.0       # aims this far right of the racing line (m), drifting slowly
	var wobble := 0.0
	var decide := 0.0
	var queue := []        # [time, key] decided but not yet acted on (reaction time)
	var key := 0.0


## Rival styles, from the tidiest racer to the biggest showboat. Picked per car in order.
const STYLES := [
	{"react": 0.13, "eager": 1.0, "look": 1.0},   # races: slides only when the corner asks
	{"react": 0.15, "eager": 0.95, "look": 0.0},  # balanced
	{"react": 0.17, "eager": 0.9, "look": -0.5},  # throws it sideways a little early
	{"react": 0.15, "eager": 0.97, "look": 0.5},
]


static func make_rival(i: int) -> Rival:
	var r := Rival.new()
	var st: Dictionary = STYLES[i % STYLES.size()]
	r.react = st.react + randf() * 0.03
	r.eager = st.eager + (randf() - 0.5) * 0.06
	r.look = st.look
	r.wobble = randf() * 10.0
	return r


## Drives a rival for this frame (called before Sim.step_race): decides a key 12 times a second
## and acts on it after its reaction time, like the keyboard driver in the tests.
static func drive(c: Sim.Car, r: Rival, t: Sim.Track, cars: Array, time: float) -> void:
	if time >= r.decide:
		r.decide = time + 1.0 / 12.0
		# keep a little room from the car ahead on the same line
		var dodge := sin(time * 0.3 + r.wobble) * 1.5
		for oc in cars:
			var o: Sim.Car = oc
			if o == c:
				continue
			var di: int = (o.idx - c.idx + t.n) % t.n
			if di > 0 and di * t.ds < 18.0 and absf(o.off - c.off) < 3.0:
				dodge += -3.0 if o.off > c.off else 3.0
		r.lane += (dodge - r.lane) * 0.3
		r.queue.append([time + r.react, rival_key(t, c, r)])
	while not r.queue.is_empty() and r.queue[0][0] <= time:
		r.key = r.queue.pop_front()[1]
	c.in_steer = r.key
	c.in_analog = false


static func rival_key(t: Sim.Track, p: Sim.Car, r: Rival) -> float:
	var k := (p.idx + roundi((8.0 + r.look + p.s * 0.45) / t.ds)) % t.n
	var lim := t.half - 2.0
	var off := clampf(t.line_d[k] + r.lane, -lim, lim)
	var tx := t.x[k] + t.nx[k] * off
	var ty := t.y[k] + t.ny[k] * off
	var ang := Sim.wrap_angle(atan2(ty - p.y, tx - p.x) - p.h)
	var want := signf(ang) if absf(ang) > 0.07 else 0.0
	var corner := Sim.corner_ahead(t, p.idx, p.s)
	if corner[0] != 0.0 and p.s > corner[1] * r.eager:
		want = corner[0]
	if absf(p.off) > t.half and sin(p.va - t.heading(p.idx)) * signf(p.off) > 0.0:
		want = -signf(p.off)
	return want


## A drift race in progress: one scorer per car, the bleed after the first finish.
class Battle:
	var scores := {}       # Car -> Drift
	var rivals := {}       # Car -> Rival (AI cars only)
	var first_at := -1.0   # race time the first car finished (-1: nobody yet)
	var bled := {}         # Car -> points lost to the bleed so far
	var _bleed_acc := {}   # Car -> fraction of a point not yet taken
	var over := false

	## The points a car has now: its score plus the chain it would bank.
	func total(c: Sim.Car) -> int:
		var d: Drift = scores[c]
		return d.score + d.pending()

	## Advances every car's scoring and the bleed. Call after Sim.step_race with its events.
	## Returns the scoring events of each car: [[car, event], ...].
	func step(race: Sim.Race, dt: float, events: Array) -> Array:
		var out := []
		for e in events:
			if e.type == "finish":
				var d: Drift = scores[e.car]
				for b in d.bank():
					out.append([e.car, b])
				if first_at < 0.0:
					first_at = race.time
		for c in race.cars:
			var d: Drift = scores[c]
			if c.lap >= 1 and not c.finished and race.time > 0.0:
				for ev in d.step(c, dt):
					out.append([c, ev])
			if first_at >= 0.0 and not c.finished and not over:
				_bleed_acc[c] = _bleed_acc.get(c, 0.0) + BLEED * dt
				var take: int = int(_bleed_acc[c])
				if take > 0:
					_bleed_acc[c] -= take
					d.score -= take  # may go below zero: crawling home is worse than nothing
					bled[c] = bled.get(c, 0) + take
		if first_at >= 0.0 and not over:
			var all_in := race.cars.all(func(c): return c.finished)
			if all_in or race.time - first_at > CUTOFF:
				over = true
				for c in race.cars:
					if not c.finished:
						for b in (scores[c] as Drift).bank():
							out.append([c, b])
		return out

	func bleeding(c: Sim.Car) -> bool:
		return first_at >= 0.0 and not c.finished and not over

	## Cars by points, most first (ties: the earlier finisher).
	func order(race: Sim.Race) -> Array:
		var cars := race.cars.duplicate()
		cars.sort_custom(func(a, b):
			var ta: int = total(a)
			var tb: int = total(b)
			if ta != tb:
				return ta > tb
			return race.finish_order.find(a) < race.finish_order.find(b) if a.finished and b.finished else a.finished)
		return cars


## Sets up a drift race's scoring on a race made by Sim.make_race (rivals get their drivers here:
## their Sim AI is taken off so they drift instead of racing the line).
static func battle(race: Sim.Race) -> Battle:
	var b := Battle.new()
	var i := 0
	for c in race.cars:
		b.scores[c] = Drift.new(race.track.half)
		if not c.is_player:
			c.ai = null
			c.skill = 1.0
			b.rivals[c] = make_rival(i)
			i += 1
	return b


## Drives every rival for this frame.
static func drive_rivals(b: Battle, race: Sim.Race) -> void:
	for c in b.rivals:
		drive(c, b.rivals[c], race.track, race.cars, race.time)
