class_name Drift
extends RefCounted
## Drift scoring, judged like a real drift competition (Guillaume, 2026-12-13: "How does a real
## drift competition work? I don't see them wiggling their tail to keep a multiplier", then "small
## wiggling does not count as linking"). No nodes here, so the headless tests run the same scoring
## as the game.
##
## Every bend of the track is a judged ZONE (`zones()`), with a CLIPPING POINT on the inside of its
## apex, marked on the track. Each zone the car drives through gets a score out of 100, like the
## judges' sheet in Formula Drift or D1GP:
##   ANGLE  (40): how far sideways, held steadily (a big angle that swings about scores less);
##   STYLE  (35): commitment, the share of the zone spent properly sideways (past STYLE_ANGLE);
##   LINE   (25): how close the car passes the clipping point.
## The zone pays its score x its size (a hairpin is worth twice a right angle) x its speed.
## LINKED: a zone entered while still in the drift from the zone before (the tail swung straight
## from one slide into the next, both past BIG_ANGLE) pays half as much again. A tail wiggle never
## reaches BIG_ANGLE, so it never links; neither does a corner judged under LINK_MIN.
## Off the track: that zone scores zero, the link is broken and PENALTY comes off the score
## (Guillaume, 2026-12-13: "restore the penalty for going off track"). A wall costs nothing by
## itself ("Crashing is its own penalty as it slows you down"). Straights score nothing.

const MIN_ANGLE := 0.17     # rad (~10 degrees) of slide before it counts as sliding
const MIN_SPEED := 11.0     # m/s; slower slides don't count
const BIG_ANGLE := 0.42     # rad (~24 degrees): a real drift, the angle a link needs at both ends
const REF_SPEED := 28.0
const LAPS := 2
# The judges' sheet
const W_ANGLE := 40.0
const W_STYLE := 35.0
const W_LINE := 25.0
const ANGLE_LOW := 12.0     # degrees, mean slide angle that scores nothing for angle...
const ANGLE_FULL := 38.0    # ...and the angle that scores it all
const STEADY_SD := 4.0      # degrees of swing (standard deviation) a steady slide is allowed...
const SHAKY_SD := 16.0      # ...and where an angle swinging this much keeps only SHAKY_KEEP of its marks
const SHAKY_KEEP := 0.4
const CLIP_NEAR := 2.5      # m from the clipping point: full marks for line...
const CLIP_FAR := 8.5       # ...none from here
const STYLE_SHARE := 0.85   # sideways this share of the zone is full style (the kick takes a moment)
const STYLE_ANGLE := 0.26   # rad (~15 degrees): sideways enough to count for style (a wiggle isn't)
const POINTS := 10.0        # points per score point per quarter turn (a perfect right angle: 1000)
const LINK_BONUS := 0.5     # a linked zone pays this much more
const LINK_MIN := 50        # a zone judged under this can't be linked out of
const LINK_GAP := 0.6       # s the angle may stay under BIG_ANGLE between two slides that link
# The zones: bends tighter than ZONE_RADIUS, merged across short gaps, big enough to judge.
const ZONE_RADIUS := 80.0
const ZONE_MERGE := 25.0    # m: a same-way bend after a gap shorter than this is the same zone
const ZONE_MIN_TURN := 0.5  # rad (~29 degrees)
# Off the track = all four wheels past the edge line (the car's centre a metre past it), as in
# real track limits, for OFF_GRACE s.
const OFF_GRACE := 0.3
const OFF_MARGIN := 1.0
const PENALTY := 300        # points off the score for leaving the track (not for a wall)

var track: Sim.Track = null
var road_half := 0.0  # the track's half width (Sim.Track.half)
var zone_list: Array = []
var zone_of := PackedInt32Array()
var score := 0
var sliding := false
var angle := 0.0      # slide angle now, degrees (HUD)
var zone := -1        # the zone the car is in (-1: none)
var linked := false   # the zone the car is in was linked into
var streak := 0       # zones linked in a row (the current one included)
var best_corner := 0  # the most points one zone paid
var judged := 0       # zones judged
var score_sum := 0    # their scores added up (average corner)
var links := 0        # zones linked
var best_streak := 0
var drift_time := 0.0
var lost := 0         # trips off the track
var penalties := 0    # points taken off the score
var raw := 0.0        # every zone's pay before link bonus (calibration)
var _off := 0.0
var _was_off := false
# the zone being judged
var _t_in := 0.0
var _t_side := 0.0
var _t_slide := 0.0
var _n := 0
var _sum := 0.0
var _sq := 0.0
var _clip := INF
var _speed := 0.0
var _z_off := false
var _link_tried := false
# linking
var _low := INF       # s the angle has been under BIG_ANGLE
var _side := 0.0      # which way the last real drift pointed
var _can_link := false


## `t`: the track (zones and clipping points), or just its half width (rules tests, no zones).
func _init(t: Variant = null) -> void:
	if t is Sim.Track:
		track = t
		road_half = t.half
		zone_list = zones(t)
		zone_of = _zone_map(t, zone_list)
	elif t != null:
		road_half = float(t)


## Advances the scoring by dt for car c. Returns events: {"type": "judge", "score", "points",
## "linked", "streak", ...} when a zone is done, {"type": "link", "streak"} when a zone is entered
## in the drift, {"type": "lost", "why": "off", "penalty"}.
func step(c: Sim.Car, dt: float) -> Array:
	var ev := []
	var slip := absf(c.body_slip)
	angle = rad_to_deg(slip)
	var off_now := c.surface != "road" and c.surface != "kerb" and absf(c.off) > road_half + OFF_MARGIN
	_off = _off + dt if off_now else 0.0
	if _off > OFF_GRACE and not _was_off:
		var pen := clampi(score, 0, PENALTY)
		score -= pen
		penalties += pen
		lost += 1
		_z_off = zone >= 0
		_can_link = false
		linked = false
		streak = 0
		ev.append({"type": "lost", "points": pen, "why": "off", "penalty": pen})
	_was_off = _off > OFF_GRACE
	# zones
	var z := zone_of[c.idx] if zone_of.size() > c.idx else -1
	if z != zone:
		if zone >= 0:
			ev.append_array(_judge())
		if z >= 0:
			_enter(z)
	var now := slip > MIN_ANGLE and c.s > MIN_SPEED and not _was_off
	sliding = now
	if now:
		drift_time += dt
	# linking: the drift goes on from one slide to the next past BIG_ANGLE, a short swing between
	var big := slip >= BIG_ANGLE and c.s > MIN_SPEED and not _was_off
	if big:
		_low = 0.0
		_side = signf(c.body_slip)
	else:
		_low += dt
		if _low > LINK_GAP:
			_can_link = false
			if zone < 0 or _link_tried:
				streak = 0
	if zone >= 0:
		_t_in += dt
		if now and slip >= STYLE_ANGLE:
			_t_side += dt
		if now:
			_n += 1
			_sum += slip
			_sq += slip * slip
			_speed += c.s * dt
			_t_slide += dt
		var clip: Vector2 = zone_list[zone].clip
		_clip = minf(_clip, Vector2(c.x, c.y).distance_to(clip))
		if big and not _link_tried:
			_link_tried = true
			if _can_link:
				linked = true
				streak += 1
				ev.append({"type": "link", "streak": streak})
			else:
				streak = 0
	return ev


## The zone the car is in, judged so far: 0-100 (the HUD's live readout).
func live() -> int:
	if zone < 0 or _z_off:
		return 0
	return roundi(_marks()[0])


## Judges the zone being driven now (the run ended in it).
func bank() -> Array:
	if zone < 0:
		return []
	var ev := _judge()
	zone = -1
	return ev


## Marks for the zone so far: [score, angle 0-1, style 0-1, line 0-1, mean angle in degrees].
func _marks() -> Array:
	if _n == 0 or _t_in <= 0.0:
		return [0.0, 0.0, 0.0, 0.0, 0.0]
	var mean := rad_to_deg(_sum / _n)
	var sd := rad_to_deg(sqrt(maxf(0.0, _sq / _n - (_sum / _n) * (_sum / _n))))
	var a := clampf((mean - ANGLE_LOW) / (ANGLE_FULL - ANGLE_LOW), 0.0, 1.0)
	a *= lerpf(1.0, SHAKY_KEEP, clampf((sd - STEADY_SD) / (SHAKY_SD - STEADY_SD), 0.0, 1.0))
	var st := clampf(_t_side / (_t_in * STYLE_SHARE), 0.0, 1.0)
	var ln := clampf(1.0 - (_clip - CLIP_NEAR) / (CLIP_FAR - CLIP_NEAR), 0.0, 1.0)
	# the line only counts for a car that is sliding past the clipping point
	ln *= st
	return [W_ANGLE * a + W_STYLE * st + W_LINE * ln, a, st, ln, mean]


func _enter(z: int) -> void:
	zone = z
	_t_in = 0.0
	_t_side = 0.0
	_t_slide = 0.0
	_n = 0
	_sum = 0.0
	_sq = 0.0
	_clip = INF
	_speed = 0.0
	_z_off = false
	_link_tried = false
	linked = false


func _judge() -> Array:
	var zd: Dictionary = zone_list[zone]
	var m := _marks()
	var s := 0 if _z_off else roundi(m[0])
	var sp := clampf((_speed / _t_slide) / REF_SPEED, 0.6, 1.25) if _t_slide > 0.0 else 1.0
	var base: float = s * POINTS * zd.quarters * sp
	var pay := roundi(base * (1.0 + LINK_BONUS if linked else 1.0))
	var was_linked := linked
	zone = -1
	linked = false
	if _t_slide < 0.2 and not _z_off:
		_can_link = false
		return []  # driven straight through: not a drift, nothing to judge
	judged += 1
	score_sum += s
	score += pay
	raw += base
	best_corner = maxi(best_corner, pay)
	if was_linked:
		links += 1
		best_streak = maxi(best_streak, streak)
	# the next zone can link if this one was a real drift and the car is still in it
	_can_link = s >= LINK_MIN and _low <= LINK_GAP
	if not _can_link:
		streak = 0
	return [{"type": "judge", "score": s, "points": pay, "linked": was_linked, "streak": streak,
		"angle": m[4], "angle_k": m[1], "style": m[2], "line": m[3], "off": _z_off, "zone": zd}]


## The average zone score (results screen).
func average() -> int:
	return roundi(float(score_sum) / judged) if judged > 0 else 0


## A word for a judged zone, by its score.
static func praise(s: int) -> String:
	if s >= 92:
		return "PERFECT"
	if s >= 80:
		return "GREAT"
	if s >= 65:
		return "GOOD"
	if s >= 45:
		return "OK"
	return "WEAK"


## The judged zones of a track: [{start, end, apex, dir (+1 right), turn (rad), quarters, clip}],
## in track order. A zone is a bend tighter than ZONE_RADIUS (the centreline), with same-way bends
## closer than ZONE_MERGE merged; a bend changing direction starts a new zone.
static var _zones := {}


static func zones(t: Sim.Track) -> Array:
	var key: String = str(t.def.get("id", "")) + ":%d" % t.n
	if _zones.has(key):
		return _zones[key]
	var N := t.n
	var kmin := 1.0 / ZONE_RADIUS
	var sgn := func(i: int) -> int:
		var k: float = t.curv[(i + N) % N]
		return 0 if absf(k) < kmin else (1 if k > 0.0 else -1)
	# start the scan on a straight sample so no zone is cut in two
	var s0 := 0
	for i in N:
		if sgn.call(i) == 0:
			s0 = i
			break
	var runs := []  # [start j, end j, dir]
	var j := 0
	while j < N:
		var d: int = sgn.call(s0 + j)
		if d == 0:
			j += 1
			continue
		var a := j
		while j < N and sgn.call(s0 + j) == d:
			j += 1
		runs.append([a, j - 1, d])
	var merged := []
	var gap := roundi(ZONE_MERGE / t.ds)
	for r in runs:
		if not merged.is_empty() and merged[-1][2] == r[2] and r[0] - merged[-1][1] <= gap:
			merged[-1][1] = r[1]
		else:
			merged.append(r.duplicate())
	var out := []
	for r in merged:
		var turn := 0.0
		var apex: int = r[0]
		var kmax := 0.0
		for q in range(r[0], r[1] + 1):
			var i := (s0 + q) % N
			turn += t.curv[i] * t.ds
			if absf(t.curv[i]) > kmax:
				kmax = absf(t.curv[i])
				apex = q
		if absf(turn) < ZONE_MIN_TURN:
			continue
		var ai := (s0 + apex) % N
		var dir := float(r[2])
		# the clipping point: the inside edge at the apex (the normal points right)
		var clip := t.pos(ai, dir * t.half)
		out.append({"start": (s0 + r[0]) % N, "end": (s0 + r[1]) % N, "apex": ai, "dir": dir,
			"turn": absf(turn), "quarters": absf(turn) / (PI / 2.0), "clip": clip})
	out.sort_custom(func(p, q): return p.start < q.start)
	_zones[key] = out
	return out


## For every sample of the track, the zone it is in (-1: none).
static func _zone_map(t: Sim.Track, zl: Array) -> PackedInt32Array:
	var m := PackedInt32Array()
	m.resize(t.n)
	m.fill(-1)
	for zi in zl.size():
		var zd: Dictionary = zl[zi]
		var i: int = zd.start
		while true:
			m[i] = zi
			if i == zd.end:
				break
			i = (i + 1) % t.n
	return m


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


## Medal targets for a circuit (bronze, silver, gold), from its judged zones: PAR is every zone
## scored 100, unlinked, at REF_SPEED, both laps. The targets ask for a share of it (a link pays
## half as much again, so gold can be beaten only by linking).
const MEDAL_SHARE := [0.25, 0.5, 0.8]
static var _targets := {}


static func par(def: Dictionary) -> float:
	var t := Sim.build_track(def)
	var q := 0.0
	for zd in zones(t):
		q += zd.quarters
	return q * 100.0 * POINTS * LAPS


static func targets(def: Dictionary) -> Array:
	if _targets.has(def.id):
		return _targets[def.id]
	var p := par(def)
	_targets[def.id] = MEDAL_SHARE.map(func(k): return _round(p * k))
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
		return (scores[c] as Drift).score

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
		b.scores[c] = Drift.new(race.track)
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
