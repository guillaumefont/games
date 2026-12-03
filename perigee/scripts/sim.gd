class_name Sim
extends RefCounted
## The whole Perigee game rules, ported one to one from the web prototype (web/index.html).
##
## Deterministic: it only moves forward in fixed steps of DT, and every random choice that
## changes the game comes from one seeded RandomNumberGenerator. The same seed and the same
## inputs at the same steps always give the same run (tests/sim_test.gd checks it), which the
## daily seeded run and replays will need. No nodes, no drawing, no sound: the view
## (scripts/main.gd) reads the state and drains `events` for effects.

const DT := 1.0 / 120.0
const START_RING := 110.0
const CAPTURE_LOCK := 0.15 ## a release this soon after a capture does not fling
const MAX_FLIGHT := 4.5 ## seconds of fuel per flight: the ship is lost when it runs out (the view draws the gauge)
const FUEL_LOW := 1.5 ## seconds of fuel left when the gauge turns to a warning
const RESTART_LOCK := 0.45 ## seconds after a death before a tap restarts
const TRAIL := 44 ## trail points (one per step, so about 0.37 s)

# Scoring (perigee combo and leaps, chosen by Guillaume on 2026-11-16; same rules as the options page demos)
const INNER_GAP := 16.0 ## the deepest orbit is this far above a moon's surface
const PERIGEE_DEPTH := 0.6 ## a catch this deep into the ring (0 = edge, 1 = deepest orbit) is a perigee
const PERIGEE_POINTS := 2 ## times the multiplier
const MAX_MULT := 5
const LEAP_POINTS: Array[int] = [0, 3, 9, 18] ## by moons skipped (3 or more: 18), times the multiplier

# Combo milestones (Guillaume, 2026-12-02: "reward long combos"). The multiplier tops out at combo 8, so a
# streak that keeps going earns these instead: each time the combo climbs past a milestone it pays the
# milestone's points (not multiplied) and a flourish; past the last one, every MILESTONE_EVERY more combo
# pays MILESTONE_POINTS' last value again. The listed milestones also pay MILESTONE_SPARKS bonus sparks,
# once per run each (a new best combo in this run), banked with the run's sparks. Kept small so the
# spark economy stays easy to retune.
const MILESTONES: Array[int] = [15, 25, 40]
const MILESTONE_POINTS: Array[int] = [20, 40, 80]
const MILESTONE_EVERY := 20 ## after the last milestone: 60, 80, 100...
const MILESTONE_SPARKS := 1

# Rush, Drift's reward for fast runs (Guillaume, 2026-11-21: "find a way to reward fast runs"). Each block
# of LAP_MOONS moons is a lap on the clock; reaching its last moon within LAP_PAR seconds wins a speed star,
# RUSH_POINTS plus RUSH_PER_SECOND for every whole second to spare, and a bonus spark. Moons skipped by a
# leap count as reached, so shortcuts are how a lap gets really fast (his aiming-skill wish). The bot
# averages about 16 s a lap (tools/drift_pace.gd), so 18 s takes sharp flinging or leaps.
const LAP_MOONS := 10
const LAP_PAR := 18.0
const RUSH_POINTS := 15
const RUSH_PER_SECOND := 3

# Kinds of moon (plan: "Content: new kinds of moon"). Each changes the timing or the line, never the controls.
const KINDS: Array[String] = ["moon", "twin", "retro", "pulsar"]
const TWIN_RING := 0.72 ## each twin's ring, relative to a single moon's ring at that point of the curve
const TWIN_SEP := 1.15 ## distance between the twins, in twin rings (under 2: the rings overlap in a figure eight)
const PULSAR_PERIOD := 1.6 ## seconds per blink
const PULSAR_LIT := 0.6 ## part of each blink the ring is lit (and can catch)


class Planet:
	var k := 0 ## running moon number in this run (0 = the first moon)
	var ox := 0.0 ## centre x without drift
	var x := 0.0
	var y := 0.0
	var pr := 20.0 ## body radius
	var ring := 100.0 ## capture ring radius
	var amp := 0.0 ## side-to-side drift amplitude (0 = still)
	var freq := 0.7
	var ph := 0.0
	var col := 0 ## palette index
	var visited := false
	var speed := 185.0 ## orbit speed around this moon
	var spin := 0.0
	var flash := 0.0
	var kind := "moon" ## see KINDS
	var partner: Planet = null ## the other twin
	var gx := 0.0 ## where the next moon is placed from (the centre of a twin pair)
	var pulse_ph := 0.0 ## pulsar blink phase, 0..1
	var skipped := false ## passed by a leap, never caught
	var finish := false ## a Voyage sector's waypoint
	var graze_flight := -1 ## the flight that last grazed it (one graze per moon per flight)

	## A pulsar's ring only catches while lit; every other ring always does.
	func lit(time: float) -> bool:
		return kind != "pulsar" or fposmod(time / PULSAR_PERIOD + pulse_ph, 1.0) < PULSAR_LIT

	## Radius inside which a catch is a perigee.
	func perigee_radius() -> float:
		return ring - PERIGEE_DEPTH * (ring - (pr + INNER_GAP))

	## How deep a distance from the centre is in the ring: 0 at the ring, 1 at the deepest orbit.
	func depth(d: float) -> float:
		return clampf((ring - d) / (ring - (pr + INNER_GAP)), 0.0, 1.0)


class Spark:
	var x := 0.0
	var y := 0.0
	var got := false


class Player:
	var x := 0.0
	var y := 0.0
	var px := 0.0 ## position at the previous step (for interpolated drawing)
	var py := 0.0
	var vx := 0.0
	var vy := 0.0
	var planet: Planet = null ## the moon being orbited, or null in flight
	var last: Planet = null ## the moon just left (ignored until we are clear of its ring)
	var ang := PI * 0.5
	var r := 54.0
	var r_target := 54.0
	var dir := 1
	var speed := 185.0
	var vr := 0.0 ## radial speed on the orbit
	var vt := 185.0 ## tangential speed on the orbit
	var fly_t := 0.0
	var cap_t := -9.0
	var trail: Array[Vector2] = []


var rng := RandomNumberGenerator.new()
var seed_value := 0
## The seed the next run uses when a tap restarts after a game over. The owner picks it.
var next_seed := 0
## What the world is made of. Every key is optional:
##   mix: {kind: weight}  kinds of moon after the first one (none: plain moons, no random roll)
##   moons: int           a Voyage sector: moon number `moons` is the waypoint, catching it clears the run
##   k_offset: int        start further along the difficulty curve
##   zigzag: [k, ...]     moons k, k+1, k+2 zigzag so k and k+2 line up: a shortcut line to leap along
##   rush: bool           run Drift's lap clock and speed stars with this recipe (the Daily)
## The default is the endless mode of the prototype. The lab and Voyage sectors pass their own.
var recipe: Dictionary = {}

## The play area every device gets, in world units (the prototype's W and H). Leaving it
## kills and the camera frames it, so it is part of the rules: it never follows the screen.
## The view scales it to fit and dims whatever a screen shows beyond it (main._draw_frame).
const PLAY_W := 400.0
const PLAY_H := 700.0

## Size of the play area in world units. Always PLAY_W x PLAY_H in the game; tests may pass
## others to Sim.new.
var W := PLAY_W
var H := PLAY_H

var state := "start" ## start, play or over
var steps := 0 ## steps since this run began
var run_t := 0.0 ## seconds played in this run (the Voyage clock)
var t := 0.0
var score := 0
var hops := 0 ## moons reached in this run
var sparks_got := 0
var combo := 0 ## perigees, sparks and skipped moons in a row; a shallow catch resets it
var mult := 1 ## score multiplier: 1 + combo / 2, up to MAX_MULT
var best_combo := 0
var milestone_sparks := 0 ## bonus sparks this run's combo milestones paid
var perigees := 0
var grazes := 0
var leaps := 0
var rush_on := false ## laps and speed stars: Drift (an empty recipe) and Daily (recipe key rush), set by new_run
var laps := 0 ## laps of LAP_MOONS moons finished in this run
var lap_start := 0.0 ## run_t when the current lap began
var rush_stars := 0 ## laps finished within LAP_PAR: the run's speed stars (each also pays a bonus spark)
var last_k := 0 ## highest moon number caught (leaps skip the ones in between)
var flight_id := 0
var moons_made := 0 ## moons generated so far: the difficulty index (see make_planet)
var holding := false
var launched_from: Planet = null ## the moon of the last fling (the tutorial's rescue goes back to it)
var swallow := false ## the press that started a run must not also fling on release
var death_t := 0.0
var death_why := ""
var planets: Array[Planet] = []
var sparks: Array[Spark] = []
var player := Player.new()
var cam_x := 0.0
var cam_y := 0.0
var cam_px := 0.0 ## camera at the previous step
var cam_py := 0.0
var cam_w := 1.0
## What happened since the view last looked: {type, x, y, ...}. The view clears it.
var events: Array[Dictionary] = []


func _init(seed_in := 0, w := PLAY_W, h := PLAY_H) -> void:
	W = w
	H = h
	new_run(seed_in)
	state = "start"


# ---------- difficulty ----------

## The difficulty curve for moon number k: everything eases in over about 50 moons.
## Same numbers as the prototype's diff(k) (the drift amplitude, which is random, is rolled
## in make_planet so this stays a pure function).
static func curve(k: int) -> Dictionary:
	var s := clampf(k / 50.0, 0.0, 1.0)
	var e := s * s * (3.0 - 2.0 * s) * 0.6 + s * 0.4 # gentle start
	return {
		"ring": lerpf(104.0, 66.0, e),
		"gap": lerpf(160.0, 265.0, e),
		"speed": lerpf(185.0, 255.0, e),
	}


## Gravity assist strength after `hops` moons: strong early, fades to 0.3 by moon 22.
static func assist(hops_in: int) -> float:
	return lerpf(1.0, 0.3, clampf(hops_in / 22.0, 0.0, 1.0))


# ---------- world ----------

## Makes the next moon. Its difficulty comes from `moons_made`, a running counter.
## (The prototype used the length of the moon list, which shrinks as far moons are culled,
## so the index repeated and the difficulty stopped ramping after about 12 moons.)
func make_planet(prev: Planet) -> Planet:
	var k := moons_made
	moons_made += 1
	var dk := k + int(recipe.get("k_offset", 0)) # difficulty index
	var d := curve(dk)
	var p := Planet.new()
	p.k = k
	var zig := _zigzag_part(k)
	p.kind = _roll_kind() if k > 0 and zig == 0 and not (k in recipe.get("zigzag", [])) else "moon"
	if k == int(recipe.get("moons", -1)):
		p.kind = "moon"
		p.finish = true
	var twin_ring := float(d.ring) * TWIN_RING
	var half_sep := twin_ring * TWIN_SEP / 2.0 if p.kind == "twin" else 0.0
	if prev != null:
		var gap: float = d.gap
		var a := rng.randf_range(-1.05, 1.05)
		p.ox = prev.gx + sin(a) * gap
		p.y = prev.y - cos(a) * gap
		if absf(p.ox) > 130.0 - half_sep:
			a = -a
			p.ox = prev.gx + sin(a) * gap
		p.ox = clampf(p.ox, -135.0 + half_sep, 135.0 - half_sep)
		if zig == 1: # out to the side...
			p.ox = clampf(prev.gx + (190.0 if prev.gx <= 0.0 else -190.0), -135.0, 135.0)
			p.y = prev.y - 140.0
		elif zig == 2: # ...and back in line with the moon before it
			p.ox = _zig_from
			p.y = prev.y - 140.0
	if k in recipe.get("zigzag", []):
		_zig_from = p.ox
	p.gx = p.ox
	p.x = p.ox
	p.pr = 24.0 if k == 0 else rng.randf_range(15.0, 25.0)
	p.ring = START_RING if k == 0 else float(d.ring)
	if p.kind == "twin":
		p.pr = rng.randf_range(12.0, 16.0)
		p.ring = twin_ring
	if p.kind == "pulsar":
		p.pulse_ph = rng.randf()
	if dk >= 12 and zig == 0 and rng.randf() < clampf((dk - 12) / 25.0, 0.35, 0.8):
		p.amp = minf(70.0, (dk - 10) * 2.4)
	p.freq = rng.randf_range(0.55, 0.9)
	p.ph = rng.randf() * TAU
	p.col = k % 4
	p.speed = d.speed
	p.spin = rng.randf() * TAU
	if p.kind == "twin":
		var q := Planet.new()
		q.k = k
		q.kind = "twin"
		q.gx = p.gx
		q.y = p.y
		q.ox = p.ox + half_sep
		p.ox -= half_sep
		p.x = p.ox
		q.x = q.ox
		q.pr = rng.randf_range(12.0, 16.0)
		q.ring = p.ring
		q.amp = p.amp
		q.freq = p.freq
		q.ph = p.ph
		q.col = (p.col + 1) % 4
		q.speed = p.speed
		q.spin = rng.randf() * TAU
		p.partner = q
		q.partner = p
	if prev != null:
		# a spark near the midpoint, slightly off the straight line
		var mx := (prev.gx + p.gx) / 2.0
		var my := (prev.y + p.y) / 2.0
		var dx := p.gx - prev.gx
		var dy := p.y - prev.y
		var l := maxf(Vector2(dx, dy).length(), 1.0)
		var off := rng.randf_range(-26.0, 26.0)
		var s := Spark.new()
		s.x = mx - dy / l * off
		s.y = my + dx / l * off
		sparks.append(s)
	return p


var _zig_from := 0.0 ## x of the first moon of the current zigzag


## 1 or 2 for the second and third moons of a zigzag (see recipe), else 0.
func _zigzag_part(k: int) -> int:
	var zz: Array = recipe.get("zigzag", [])
	if (k - 1) in zz:
		return 1
	if (k - 2) in zz:
		return 2
	return 0


func _roll_kind() -> String:
	var mix: Dictionary = recipe.get("mix", {})
	if mix.is_empty():
		return "moon" # no roll: the endless mode stays exactly the prototype's world
	var total := 0.0
	for kind in mix:
		total += float(mix[kind])
	var r := rng.randf() * total
	for kind in mix:
		r -= float(mix[kind])
		if r < 0.0:
			return kind
	return "moon"


func ensure_planets() -> void:
	while (planets.is_empty() or planets[-1].y > cam_y - H * 1.2) \
			and moons_made <= int(recipe.get("moons", 1 << 30)):
		var pl := make_planet(null if planets.is_empty() else planets[-1])
		planets.append(pl)
		if pl.partner != null:
			planets.append(pl.partner)
	# cull far below
	while planets.size() > 3 and planets[0].y > cam_y + H * 1.5 \
			and planets[0] != player.planet and planets[0] != player.last \
			and not (planets[0] == launched_from and recipe.get("rescue", false)):
		planets.pop_front()
	while not sparks.is_empty() and sparks[0].y > cam_y + H * 1.5:
		sparks.pop_front()


## Starts a fresh run from `seed_in`, in the play state (a first launch sits in "start").
func new_run(seed_in: int) -> void:
	seed_value = seed_in
	next_seed = seed_in + 1
	launched_from = null
	rng.seed = seed_in
	planets.clear()
	sparks.clear()
	events.clear()
	steps = 0
	run_t = 0.0
	t = 0.0
	hops = 0
	score = 0
	sparks_got = 0
	combo = 0
	mult = 1
	best_combo = 0
	milestone_sparks = 0
	perigees = 0
	grazes = 0
	leaps = 0
	rush_on = recipe.is_empty() or bool(recipe.get("rush", false))
	laps = 0
	lap_start = 0.0
	rush_stars = 0
	last_k = 0
	flight_id = 0
	moons_made = 0
	holding = false
	swallow = false
	cam_x = 0.0
	cam_w = 1.0
	var p0 := make_planet(null)
	p0.visited = true
	planets.append(p0)
	player = Player.new()
	player.planet = p0
	player.r = p0.pr + 30.0
	player.r_target = player.r
	player.speed = p0.speed
	player.vt = p0.speed
	player.x = p0.x + cos(player.ang) * player.r
	player.y = p0.y + sin(player.ang) * player.r
	player.px = player.x
	player.py = player.y
	cam_y = -H * 0.18
	cam_px = cam_x
	cam_py = cam_y
	ensure_planets()
	state = "play"


# ---------- input ----------

## The one button goes down (touch, click, Space or Enter).
func press() -> void:
	if state == "start":
		state = "play"
		holding = false
		swallow = true
		events.append({"type": "start"})
		return
	if state == "clear":
		return # the owner decides what comes next (next sector, replay)
	if state == "over":
		if t - death_t > RESTART_LOCK:
			new_run(next_seed)
			swallow = true
			events.append({"type": "start"})
		return
	holding = true


## The one button comes up.
func release() -> void:
	if swallow:
		swallow = false
		holding = false
		return
	holding = false
	if state != "play":
		return
	if player.planet != null and t - player.cap_t > CAPTURE_LOCK:
		launch()


## The press was cancelled (the app lost focus): let go without flinging.
func cancel() -> void:
	holding = false


func launch() -> void:
	var p := player
	# leave with the exact velocity we had on the orbit (radial + tangential), so there is no kink
	var v := orbit_velocity()
	var m := v.length()
	if m == 0.0:
		m = 1.0
	p.vx = v.x / m * p.speed
	p.vy = v.y / m * p.speed
	p.last = p.planet
	launched_from = p.planet
	p.planet = null
	p.fly_t = 0.0
	flight_id += 1
	events.append({"type": "launch", "x": p.x, "y": p.y})


## The ship's velocity while orbiting (radial plus tangential parts).
func orbit_velocity() -> Vector2:
	var p := player
	var c := cos(p.ang)
	var s := sin(p.ang)
	return Vector2(p.vr * c - s * p.dir * p.vt, p.vr * s + c * p.dir * p.vt)


func capture(pl: Planet) -> void:
	var p := player
	var dx := p.x - pl.x
	var dy := p.y - pl.y
	var d := Vector2(dx, dy).length()
	var cross := dx * p.vy - dy * p.vx
	p.dir = 1 if cross >= 0.0 else -1
	p.ang = atan2(dy, dx)
	p.r = d
	p.r_target = clampf(d, pl.pr + 16.0, pl.ring) # keep the altitude we arrived at
	# split the incoming velocity into radial and tangential parts; the orbit starts from them
	var ux := dx / (d if d != 0.0 else 1.0)
	var uy := dy / (d if d != 0.0 else 1.0)
	p.vr = p.vx * ux + p.vy * uy
	p.vt = absf(-uy * p.vx + ux * p.vy)
	if pl.kind == "retro":
		# a retrograde moon turns the orbit around: keep moving the way we came (negative speed
		# in the new direction), then ease through zero into the reversed orbit
		p.dir = -p.dir
		p.vt = -p.vt
	p.planet = pl
	p.cap_t = t
	p.speed = pl.speed
	var first := not pl.visited
	var e := {"type": "capture", "x": p.x, "y": p.y, "col": pl.col, "first": first, "perigee": false, "points": 0, "skipped": 0, "kind": pl.kind}
	if first:
		pl.visited = true
		if pl.partner != null:
			pl.partner.visited = true
		hops += 1
		# a leap: moons between the last one caught and this one count as passed
		var skipped := maxi(0, pl.k - last_k - 1)
		last_k = maxi(last_k, pl.k)
		if skipped > 0:
			for q in planets:
				if not q.visited and q.k < pl.k:
					q.visited = true
					q.skipped = true
			hops += skipped
		if pl.depth(d) >= PERIGEE_DEPTH:
			_add_combo(1)
			perigees += 1
			e.perigee = true
			e.points = PERIGEE_POINTS * mult
		else:
			combo = 0
			_set_mult()
			e.points = 1
		score += e.points
		if skipped > 0:
			leaps += 1
			_add_combo(skipped)
			var lp := LEAP_POINTS[mini(skipped, 3)] * mult
			score += lp
			e.skipped = skipped
			e.leap_points = lp
	e.hops = hops
	e.mult = mult
	pl.flash = 1.0
	events.append(e)
	if first and rush_on:
		_check_lap(p.x, p.y)
	if first and pl.finish:
		state = "clear"
		death_t = t
		holding = false
		events.append({"type": "clear", "x": p.x, "y": p.y})


## Ends the lap (or laps, after a long leap) that the moons reached so far complete, paying the
## speed star and Rush points when it was under par.
func _check_lap(x: float, y: float) -> void:
	while hops >= (laps + 1) * LAP_MOONS:
		var lt := run_t - lap_start
		laps += 1
		lap_start = run_t
		var e := {"type": "lap", "x": x, "y": y, "lap": laps, "time": lt, "star": lt <= LAP_PAR, "points": 0}
		if e.star:
			rush_stars += 1
			e.points = RUSH_POINTS + RUSH_PER_SECOND * int(LAP_PAR - lt)
			score += e.points
		events.append(e)


## Seconds on the current lap's clock.
func lap_time() -> float:
	return run_t - lap_start


func _add_combo(n: int) -> void:
	var before := combo
	var best_before := best_combo
	combo += n
	best_combo = maxi(best_combo, combo)
	_set_mult()
	# a leap adds several steps at once, so it can pass more than one milestone
	for m in milestones_between(before, combo):
		var e := {"type": "milestone", "x": player.x, "y": player.y, "combo": m, "points": milestone_points(m), "sparks": 0}
		if m > best_before and MILESTONES.has(m):
			e.sparks = MILESTONE_SPARKS
			milestone_sparks += MILESTONE_SPARKS
		score += e.points
		events.append(e)


## The combo milestones above `from` and up to `to`, lowest first.
static func milestones_between(from: int, to: int) -> Array[int]:
	var out: Array[int] = []
	for m in MILESTONES:
		if m > from and m <= to:
			out.append(m)
	var last: int = MILESTONES[-1]
	var m := last + MILESTONE_EVERY * maxi(1, (from - last) / MILESTONE_EVERY + 1)
	while m <= to:
		if m > from:
			out.append(m)
		m += MILESTONE_EVERY
	return out


## Points a combo milestone pays.
static func milestone_points(m: int) -> int:
	var i := MILESTONES.find(m)
	return MILESTONE_POINTS[i] if i >= 0 else MILESTONE_POINTS[-1]


## The next milestone a combo is heading for.
static func next_milestone(c: int) -> int:
	return milestones_between(c, c + MILESTONES[-1] + MILESTONE_EVERY)[0]


func _set_mult() -> void:
	mult = mini(MAX_MULT, 1 + combo / 2)


func die(why: String) -> void:
	if state != "play":
		return
	if recipe.get("rescue", false) and launched_from != null:
		# the tutorial never ends a run: back into orbit round the moon we left
		var pl: Planet = launched_from
		var p := player
		p.planet = pl
		p.ang = -PI / 2.0
		p.r = pl.pr + 30.0
		p.r_target = p.r
		p.vr = 0.0
		p.vt = pl.speed
		p.speed = pl.speed
		p.vx = 0.0
		p.vy = 0.0
		p.x = Sim.planet_x(pl, t) + cos(p.ang) * p.r
		p.y = pl.y + sin(p.ang) * p.r
		p.px = p.x
		p.py = p.y
		p.cap_t = t
		p.trail.clear()
		p.last = null
		holding = false
		combo = 0
		_set_mult()
		events.append({"type": "rescue", "x": p.x, "y": p.y, "why": why})
		return
	state = "over"
	death_t = t
	death_why = why
	holding = false
	events.append({"type": "die", "x": player.x, "y": player.y, "why": why})


# ---------- step ----------

## Moves the world one fixed step of DT.
func step() -> void:
	var dt := DT
	steps += 1
	t += dt
	if state == "play":
		run_t += dt
	var p := player
	p.px = p.x
	p.py = p.y
	cam_px = cam_x
	cam_py = cam_y
	for pl in planets:
		pl.x = planet_x(pl, t)
		pl.spin += dt * 0.3
		if pl.flash > 0.0:
			pl.flash = maxf(0.0, pl.flash - dt * 2.0)

	if state == "play" or state == "start" or state == "clear":
		if p.planet != null:
			var pl := p.planet
			# radius: critically damped spring that starts from the incoming radial speed
			# (a smooth spiral in)
			var w0 := 5.0
			var sub := 2
			var h := dt / sub
			for i in sub:
				var acc := -w0 * w0 * (p.r - p.r_target) - 2.0 * w0 * p.vr
				p.vr += acc * h
				p.r += p.vr * h
				if p.r < pl.pr + 10.0:
					p.r = pl.pr + 10.0
					if p.vr < 0.0:
						p.vr = 0.0
			# tangential speed eases toward this moon's orbit speed
			var goal := p.speed * (0.8 if state == "start" else 1.0)
			p.vt = lerpf(p.vt, goal, 1.0 - exp(-dt * 3.0))
			p.ang += p.dir * p.vt / p.r * dt
			p.x = pl.x + cos(p.ang) * p.r
			p.y = pl.y + sin(p.ang) * p.r
		elif state == "play":
			_fly(dt)
		p.trail.append(Vector2(p.x, p.y))
		if p.trail.size() > TRAIL:
			p.trail.pop_front()

	# camera: blend the focus between "follow the ship" and "frame the moon" instead of
	# switching targets
	cam_w = lerpf(cam_w, 1.0 if p.planet != null else 0.0, 1.0 - exp(-dt * (2.2 if p.planet != null else 3.0)))
	var anchor: Planet = p.planet if p.planet != null else p.last
	var ship_y := p.y - H * 0.05
	var ty := lerpf(ship_y, anchor.y - H * 0.18, cam_w) if anchor != null else ship_y
	if state != "over":
		cam_y = lerpf(cam_y, ty, 1.0 - exp(-dt * 2.6))
		cam_x = lerpf(cam_x, 0.0, 1.0 - exp(-dt * 2.0))
	ensure_planets()


func _fly(dt: float) -> void:
	var p := player
	p.fly_t += dt
	# gentle gravity assist toward moons ahead: bends the path, keeps the speed
	var a0 := assist(hops)
	for pl in planets:
		if pl == p.last:
			continue
		var dx := pl.x - p.x
		var dy := pl.y - p.y
		var d := Vector2(dx, dy).length()
		var big_r := pl.ring * 1.7
		if d < big_r and d > 1.0:
			var a := a0 * 420.0 * (1.0 - d / big_r)
			p.vx += dx / d * a * dt
			p.vy += dy / d * a * dt
	var sp := Vector2(p.vx, p.vy).length()
	p.vx = p.vx / sp * p.speed
	p.vy = p.vy / sp * p.speed
	p.x += p.vx * dt
	p.y += p.vy * dt
	# capture / collision
	for pl in planets:
		var d := Vector2(p.x - pl.x, p.y - pl.y).length()
		if pl == p.last:
			if d > pl.ring + 6.0:
				p.last = null
			else:
				continue
		if d < pl.pr + 3.0:
			die("Crashed into a moon")
			return
		if holding and d < pl.ring and pl.lit(t):
			capture(pl)
			break
		# graze: skimming past a moon close to its surface without being caught
		if d < pl.pr + INNER_GAP and pl.graze_flight != flight_id:
			pl.graze_flight = flight_id
			grazes += 1
			score += 1
			events.append({"type": "graze", "x": p.x, "y": p.y, "points": 1})
	# sparks
	for s in sparks:
		if not s.got and Vector2(p.x - s.x, p.y - s.y).length() < 20.0:
			s.got = true
			sparks_got += 1
			_add_combo(1)
			score += mult
			events.append({"type": "spark", "x": s.x, "y": s.y, "points": mult})
	# lost
	var sx := p.x - cam_x
	var sy := p.y - cam_y
	if absf(sx) > W / 2.0 + 50.0 or absf(sy) > H / 2.0 + 50.0:
		die("Drifted off into the dark")
	elif p.fly_t > MAX_FLIGHT:
		die("Ran out of fuel")


## Seconds of fuel left in this flight (a full tank while orbiting, refilled by every catch).
func fuel_left() -> float:
	if player.planet != null:
		return MAX_FLIGHT
	return maxf(0.0, MAX_FLIGHT - player.fly_t)


static func planet_x(pl: Planet, time: float) -> float:
	return pl.ox + (pl.amp * sin(time * pl.freq + pl.ph) if pl.amp != 0.0 else 0.0)


## The path a fling would take right now (with the assist), for the first hops' guide dots.
## Ends with a point marked hit=true when it crosses an unvisited moon's ring.
func predict() -> Array[Dictionary]:
	var p := player
	var pts: Array[Dictionary] = []
	if p.planet == null:
		return pts
	var x := p.x
	var y := p.y
	var v := orbit_velocity()
	var vx := v.x
	var vy := v.y
	var a0 := assist(hops)
	var dt := 1.0 / 30.0
	for i in 40:
		for pl in planets:
			if pl == p.planet:
				continue
			var dx := pl.x - x
			var dy := pl.y - y
			var d := Vector2(dx, dy).length()
			var big_r := pl.ring * 1.7
			if d < big_r and d > 1.0:
				var a := a0 * 420.0 * (1.0 - d / big_r)
				vx += dx / d * a * dt
				vy += dy / d * a * dt
			if d < pl.ring and not pl.visited:
				pts.append({"x": x, "y": y, "hit": true})
				return pts
		var sp := Vector2(vx, vy).length()
		vx = vx / sp * p.speed
		vy = vy / sp * p.speed
		x += vx * dt
		y += vy * dt
		if i % 2 == 0:
			pts.append({"x": x, "y": y, "hit": false})
	return pts


## A short fingerprint of the run so far, for the replay test.
func fingerprint() -> String:
	return "%s|%d|%d|%d|%d|%d|%.3f|%.3f" % [state, steps, score, hops, combo, moons_made, player.x, player.y]
