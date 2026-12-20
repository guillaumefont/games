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
var pay_k := 1.0      # share of each bend's points banked (rivals: their style's "pay", see STYLES)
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
	var pay := roundi(base * (1.0 + LINK_BONUS if linked else 1.0) * pay_k)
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


## An AI drifter (Guillaume, 2026-12-13: the rivals "drive like shit"). It drives the touch wheel
## like a good player since the wheel sets the slide angle (PR 482). In this handling a drift bends
## the path as hard as the tyres allow, so where the car goes is decided mostly by WHEN the tail is
## kicked out: too early and the arc cuts across the inside, too late and it runs wide. So before
## every judged bend the rival looks ahead along the arc it would drive if it kicked now, and kicks
## the moment that arc reaches the apex without cutting the inside: past the clipping point, on the
## road. In the bend it holds its angle (picking among a few angles the one whose arc stays on the
## road, closest to the angle it likes), and it swings the tail straight into the next bend as soon
## as that bend's arc works (a link), or catches the slide on a straight.
## Each rival has a skill (STYLES): the angle it holds, how close to the clipping point it dares
## to pass, how steady its thumb is and how quickly it reacts, so races are not three clones.
class Rival:
	var angle := 36.0      # degrees of slide it aims to hold in a bend
	var react := 0.08      # s between seeing and acting
	var shake := 0.03      # wobble of its thumb (wheel units)
	var slip := 0.0        # now and then it kicks this much late or early
	var clip := 1.0        # how much it goes for the clipping point
	var link := 1.0        # how much it goes for links
	var lane := 0.0        # aims this far right of the line (m): room from the car ahead
	var decide := 0.0
	var queue := []        # [time, wheel] decided but not yet acted on (reaction time)
	var want := 0.0        # wheel it has decided on
	var last := 0.0        # race time of the last frame
	var key := 0.0         # wheel now (moves no faster than a thumb)
	var dir := 0.0         # the way it is drifting (+1 right, -1 left, 0 gripping)
	var zone := -1         # the bend it is drifting for
	var done := -1         # the bend it has finished (no second kick in it)
	var hold := -1.0       # the angle it picked last (rad)
	var miss := 0.0        # this bend's kick error (m)
	var rng := RandomNumberGenerator.new()
	var pred := []         # tools (Drift.probing): the plan it took, as Drift.probe
	var vals := []         # tools (Drift.probing): what each plan was worth
	var ctx: Ctx = null    # the planner's view of the track and car (Drift._ctx)


## Rival skills, from the best down. Picked per car in order (a drift race has three): the angle
## each likes to hold (more angle, more marks), how quickly it reacts, how steady its thumb is, how
## far off its timing can be (`slip`: a kick a little late or early), and how much it goes for the
## clipping point and for links. Shakier thumbs mostly mean trips off the road, which reads as bad
## driving, so the weaker rivals are tidy but less ambitious instead.
## 2026-12-18, with the hairpins: the club drifter holds 33 degrees (was 32) and slips 0.6 (was
## 0.8); a late kick into a hairpin ran it off ~4 times a race.
## Since the powered drift (2026-12-16) a shallow slide keeps its speed and turns less, so every
## rival holds a few degrees more than before (a 27 degree club drifter went off 3-4 times a race).
## `pay`: the share of each bend's points a rival banks. Guillaume, 2026-12-17: races were "too
## hard. You feel like you are doing a very good job and you end up third". The planner drives
## every rival to 0.6-1.0 of par (Score Attack silver to past gold), all three close together, and
## less angle, sloppier timing or ignoring the clipping point only cost them trips off (shallow or
## late slides run wide), not points. So they keep their tidy driving and bank a share of it:
## about 0.49 / 0.40 / 0.31 of par on average (tools/probe/race_par.gd), so a silver-level drive
## wins, a bronze-level one makes the podium, and the three are spread out.
const STYLES := [
	{"angle": 37.0, "react": 0.05, "shake": 0.01, "slip": 0.3, "clip": 1.0, "link": 1.0, "pay": 0.65},   # the ace
	{"angle": 34.0, "react": 0.06, "shake": 0.012, "slip": 0.6, "clip": 0.6, "link": 0.5, "pay": 0.55},  # a pro
	{"angle": 33.0, "react": 0.06, "shake": 0.012, "slip": 0.6, "clip": 0.2, "link": 0.0, "pay": 0.45},  # a club drifter
	{"angle": 37.0, "react": 0.06, "shake": 0.015, "slip": 0.5, "clip": 0.8, "link": 0.8, "pay": 1.0},   # (the autopilot)
]


## seed: 0 for a random rival; tests pass one so the whole race repeats exactly (the angle is drawn
## from the same generator, so seeding it afterwards left each run's angles different).
static func make_rival(i: int, seed_v := 0) -> Rival:
	var r := Rival.new()
	var st: Dictionary = STYLES[i % STYLES.size()]
	if seed_v == 0:
		r.rng.randomize()
	else:
		r.rng.seed = seed_v
	r.angle = st.angle + r.rng.randf_range(-1.0, 1.0)
	r.react = st.react
	r.shake = st.shake
	r.slip = st.slip
	r.clip = st.clip
	r.link = st.link
	return r


## Drives a rival for this frame (called before Sim.step_race): decides 10 times a second, acts
## after its reaction time, and its thumb moves the wheel no faster than a person's.
static func drive(c: Sim.Car, r: Rival, t: Sim.Track, cars: Array, time: float) -> void:
	if time >= r.decide:
		r.decide = time + 1.0 / 10.0
		# keep a little room from the car just ahead on the same line
		var dodge := 0.0
		for oc in cars:
			var o: Sim.Car = oc
			if o == c:
				continue
			var di: int = (o.idx - c.idx + t.n) % t.n
			if di > 0 and di * t.ds < 16.0 and absf(o.off - c.off) < 2.6:
				dodge += -2.0 if o.off > c.off else 2.0
		r.lane += (dodge - r.lane) * 0.2
		var real: bool = c.tun.get("physics", "") == "real"
		r.queue.append([time + r.react, real_wheel(t, c, r) if real else rival_wheel(t, c, r)])
	while not r.queue.is_empty() and r.queue[0][0] <= time:
		r.want = r.queue.pop_front()[1]
	r.key = move_toward(r.key, r.want, 10.0 * clampf(time - r.last, 0.0, 0.1))  # a quick thumb
	r.last = time
	c.in_steer = r.key
	c.in_analog = true


## The line a rival follows between bends (an offset from the centreline per sample): outside on
## the way into each judged bend, inside at its apex, outside on the way out, smoothed.
static var _lines := {}


static func drift_line(t: Sim.Track) -> PackedFloat64Array:
	var key: String = str(t.def.get("id", "")) + ":%d" % t.n
	if _lines.has(key):
		return _lines[key]
	var N := t.n
	var zl := zones(t)
	var out_d := t.half - 2.5
	var in_d := t.half - 1.5
	var lead := roundi(24.0 / t.ds)
	var pts := []  # [sample, offset]
	for zi in zl.size():
		var zd: Dictionary = zl[zi]
		var dir: float = zd.dir
		var prev: Dictionary = zl[(zi - 1 + zl.size()) % zl.size()]
		if zl.size() == 1 or (zd.start - prev.end + N) % N > lead * 2 or prev.dir == dir:
			pts.append([(zd.start - lead + N) % N, -dir * out_d])
		pts.append([zd.apex, dir * in_d])
		var nxt: Dictionary = zl[(zi + 1) % zl.size()]
		if zl.size() == 1 or (nxt.start - zd.end + N) % N > lead * 2 or nxt.dir == dir:
			pts.append([(zd.end + lead) % N, -dir * out_d])
	pts.sort_custom(func(a, b): return a[0] < b[0])
	var d := PackedFloat64Array()
	d.resize(N)
	d.fill(0.0)
	for pi in pts.size():
		var a: Array = pts[pi]
		var b: Array = pts[(pi + 1) % pts.size()]
		var span: int = (int(b[0]) - int(a[0]) + N) % N
		if span == 0:
			span = N
		for j in span:
			var f := float(j) / span
			f = f * f * (3.0 - 2.0 * f)
			d[(int(a[0]) + j) % N] = lerpf(a[1], b[1], f)
	var w := maxi(1, roundi(5.0 / t.ds))
	var sm := PackedFloat64Array()
	sm.resize(N)
	for i in N:
		var s := 0.0
		for k in range(-w, w + 1):
			s += d[(i + k + N) % N]
		sm[i] = s / (2 * w + 1)
	_lines[key] = sm
	return sm


static var _maps := {}


static func zone_map(t: Sim.Track) -> PackedInt32Array:
	var key: String = str(t.def.get("id", "")) + ":%d" % t.n
	if not _maps.has(key):
		_maps[key] = _zone_map(t, zones(t))
	return _maps[key]


## Samples from i forward to j (0..N-1).
static func _ahead(t: Sim.Track, i: int, j: int) -> int:
	return (j - i + t.n) % t.n


## What a plan would be worth to a rival over the next PLAN_T seconds, by a simple model of
## Sim.step_car (checked against it: within ~0.5 m over 1.2 s). The plan: slide at angle `a` (rad)
## the way of bend `z` until it ends (or for `release` s), then into the next bend if it follows
## close behind (a link), else grip and steer for the line. `a` < 0: grip from now on. `z` < 0: a
## slide the way of `side` outside the judged bends (to scrub speed in a fast bend on dirt), then
## grip, or with `then_z` a flick into that bend (a feint: shed speed before a fast bend). In a drift the path bends as hard
## as the tyres allow and the angle scrubs speed, so where the car goes is set by when it kicks and
## how much speed the angle sheds. Higher is better: time sideways in the bends at a good angle,
## passing near the clipping points, minus leaving the road (by far the biggest term).
const PLAN_T := 3.0
const PLAN_DT := 0.1
static var probe := []  # tools: the planned [off, speed, slide, sample] each step of the last plan
static var probing := false  # tools: keep each rival's chosen plan in Rival.pred


static func _plan(c: Ctx, p: Sim.Car, r: Rival, z: int, a: float, release := INF, side := 0.0, then_z := -1) -> float:
	var t := c.t
	var N := t.n
	var zm := c.zm
	var line := c.line
	var x := p.x
	var y := p.y
	var va := p.va
	var s := p.s
	var bs := p.body_slip
	var yr := p.r
	var i := p.idx
	var mu := maxf(0.5, p.grip)
	var dt := PLAN_DT
	var dir := 0.0 if a < 0.0 else (side if z < 0 else c.zdir[z])
	var ang := a
	# what it does until its thumb gets there: what it was doing
	var lag := r.react + 0.12
	release += lag
	var new_dir := dir
	var new_ang := ang
	dir = r.dir
	ang = r.hold
	var cur := z      # the bend the slide is for
	var end_i: int = c.zend[z] if z >= 0 else -1
	var value := 0.0
	var lim := t.half - 0.6
	var clip_best := INF
	var last_z := zm[p.idx]
	var slid := absf(p.body_slip) >= BIG_ANGLE  # sideways in the bend it is leaving (a link needs it)
	var g := c.grip_g * Sim.G * mu
	var link_look := roundi(45.0 / t.ds)
	if probing:
		probe.clear()
	for n in roundi(PLAN_T / dt):
		if lag >= 0.0 and n * dt >= lag:
			lag = -1.0
			dir = new_dir
			ang = new_ang
		if n * dt >= release:
			release = INF
			if then_z >= 0:
				# the flick: from the feint straight into the bend
				cur = then_z
				dir = c.zdir[then_z]
				ang = c.like
				end_i = c.zend[then_z]
			else:
				dir = 0.0
		# past the end of the bend: carry the slide into the next one if it is close, else grip
		if dir != 0.0 and end_i >= 0:
			var past := (i - end_i + N) % N
			if past > 0 and past < N / 2:
				var nz := -1
				for j in range(1, link_look):
					var zj := zm[(i + j) % N]
					if zj >= 0 and zj != cur:
						nz = zj
						break
				if nz >= 0:
					cur = nz
					dir = c.zdir[nz]
					ang = c.like
					end_i = c.zend[nz]
				else:
					dir = 0.0
					end_i = -1
		var depth := 0.0 if dir == 0.0 else clampf((ang - c.b0) / (c.guard - c.b0), 0.0, 1.0)
		var wheel := c.s0 * 0.5 if dir == 0.0 else c.s0 + (1.0 - c.s0) * depth
		var ramp := minf(1.0, 0.3 + 0.7 * pow((wheel - 0.06) / 0.94, 1.3))
		var thr := 1.0 - c.lift * maxf(0.0, (ramp - 0.55) / 0.45)
		var cap := g / maxf(s, 4.0)
		# the powered drift (Sim.step_car): sideways the bend's way, the throttle stays on, the
		# slide scrubs less and the drive bends the path into the bend
		var side_k := 0.0
		if dir != 0.0 and signf(bs) == dir and s > 9.0:
			side_k = clampf((absf(bs) - 0.15) / 0.25, 0.0, 1.0)
		var keep := side_k * clampf((c.guard - absf(bs)) / c.power_brake, 0.0, 1.0)
		thr = lerpf(thr, 1.0, keep * c.power_gas)
		cap += c.power_turn * side_k * minf(1.0, absf(sin(bs)) / 0.707) * mu / maxf(s, 4.0)
		var turn := 0.0
		if c.ck != null:
			# Skidit clean (Sim.clean_rates): the same equations the car runs
			var wh := dir * wheel
			if dir == 0.0:
				var gm := c.grip_max(s)
				wh = _grip_wheel_at(c.turns, s, clampf(_pursue(t, line, r.lane, i, x, y, va, s), -gm, gm))
			for q in 3:  # in steps a third of the plan's, as the turning momentum settles fast
				var o: Array = Sim.clean_rates(c.ck, wh, s, bs, yr, mu, c.top, 0.0, false, dt / 3.0)
				turn += o[0] / 3.0
				yr = o[1]
				bs = Sim.wrap_angle(bs + (yr - o[0]) * dt / 3.0)
				s = maxf(4.0, s + o[2] * dt / 3.0)
		else:
			if dir == 0.0:
				# the nose comes back to the path (and on to where it steers); until it has, the path
				# still bends towards the nose as hard as the tyres allow
				var gm := c.grip_max(s)
				var cmd := clampf(_pursue(t, line, r.lane, i, x, y, va, s), -gm, gm)
				var tsum := 0.0
				for q in 2:
					var tq := clampf(12.0 * bs, -cap, cap)
					var nose := cmd * (1.0 + c.catch / 12.0) - clampf(bs * c.catch, -2.5, 2.5)
					bs += (nose - tq) * dt / 2.0
					tsum += tq
				turn = tsum / 2.0
			else:
				# the nose swings to the angle asked (no faster than the car can rotate), the path
				# bends after it as hard as the tyres allow
				var bend := cap * (0.85 + 0.15 * depth)
				var tsum := 0.0
				for q in 4:
					var tq := signf(bs) * minf(c.slide * absf(bs), bend)
					var nose := clampf(dir * cap + c.k_hold * (dir * ang - bs), -c.spin_rate, c.spin_rate)
					bs += (nose - tq) * dt / 4.0
					tsum += tq
				turn = tsum / 4.0
				s *= 1.0 - maxf(0.0, ramp - 0.4) * 0.22 * dt * minf(1.0, s / 25.0) * (1.0 - keep)
				# the tyres past their limit (the path can't follow the nose): they bite off speed
				var under := clampf((c.slide * absf(bs) - bend) / maxf(bend, 1e-3), 0.0, 1.0)
				if under > 0.0:
					s = maxf(minf(s, 12.0), s - c.bite * minf(1.0, under * 3.0) * dt)
			if s < c.top:
				s += minf((c.top - s) * minf(1.0, c.accel * thr * dt), (c.launch + c.launch_s * s) * dt)
				if thr > 0.5:
					s = minf(c.top, s + 2.5 * dt)
			s = maxf(4.0, s - c.slide_drag * lerpf(1.0, c.power_slide, keep) * g * absf(sin(bs)) * dt)
			# full lock is the hairpin brake (Sim.step_car)
			if c.lock_brake > 0.0 and ramp > 0.95 and dir != 0.0 and signf(bs) == dir and s > 14.0:
				s = maxf(14.0, s - c.lock_brake * clampf((absf(bs) - (c.guard - c.lock_from)) / c.lock_from, 0.0, 1.0) * mu * dt)
		va += turn * dt
		x += cos(va) * s * dt
		y += sin(va) * s * dt
		for m in 8:
			var j := (i + 1) % N
			var ax := x - t.x[i]
			var ay := y - t.y[i]
			var bx := x - t.x[j]
			var by := y - t.y[j]
			if bx * bx + by * by < ax * ax + ay * ay:
				i = j
			else:
				break
		var off := (x - t.x[i]) * t.nx[i] + (y - t.y[i]) * t.ny[i]
		if probing:
			probe.append([off, s, bs, i])
		var w := 1.0 - 0.4 * n * dt / PLAN_T  # the near future counts a little more
		# off the road: the worst thing (a zero for the bend and points off)
		if absf(off) > lim:
			value -= 40.0 * (absf(off) - lim) * dt * w
			if absf(off) > t.half + 1.5:
				value -= 20.0 * w
				break
		# sideways in a bend, the right way, at a good angle
		var zi := zm[i]
		if zi >= 0 and zi != last_z:
			# into the next bend still sideways from the last one: a link (half as much again)
			if last_z >= 0 and slid and bs * c.zdir[zi] >= BIG_ANGLE:
				value += r.link * w
			last_z = zi
			slid = false
		if zi >= 0:
			var side_slip := bs * c.zdir[zi]
			if side_slip >= BIG_ANGLE:
				slid = true
			value += clampf((rad_to_deg(side_slip) - ANGLE_LOW) / (ANGLE_FULL - ANGLE_LOW), -0.3, 1.0) * dt * w
			var cx := x - c.clipx[zi]
			var cy := y - c.clipy[zi]
			clip_best = minf(clip_best, cx * cx + cy * cy)
		# keep near the line between bends (where the next kick starts from)
		value -= absf(off - line[i] - r.lane) / t.half * 0.15 * dt
	if clip_best < INF:
		value += 0.4 * r.clip * clampf(1.0 - (sqrt(clip_best) - CLIP_NEAR) / (CLIP_FAR - CLIP_NEAR), 0.0, 1.0)
	return value


## What a rival's planner needs about the track and its car, read once per decision (Dictionary
## look-ups are slow in a loop that runs thousands of times a second).
class Ctx:
	var t: Sim.Track
	var zl: Array
	var zm: PackedInt32Array
	var line: PackedFloat64Array
	var zdir := PackedFloat64Array()
	var zend := PackedInt32Array()
	var clipx := PackedFloat64Array()
	var clipy := PackedFloat64Array()
	var ground := "tarmac"
	var s0 := 0.0
	var b0 := 0.0
	var guard := 0.0
	var like := 0.0
	var top := 0.0
	var k_hold := 0.0
	var grip_g := 0.0
	var lift := 0.0
	var catch := 0.0
	var slide := 0.0
	var spin_rate := 0.0
	var bite := 0.0
	var accel := 0.0
	var launch := 99.0
	var launch_s := 0.0
	var slide_drag := 0.0
	var power_slide := 1.0
	var power_turn := 0.0
	var power_gas := 0.0
	var power_brake := 0.2
	var lock_brake := 0.0
	var lock_from := 0.12
	var turns: Array  # Drift._turn_table
	var ck: Sim.CleanK = null  # Skidit clean's numbers (null: the Skidit model)

	## How hard the car can turn gripping at speed s (rad/s): the top of the turn table.
	func grip_max(s: float) -> float:
		var fi := clampf((s - TURN_SPEEDS[0]) / (TURN_SPEEDS[1] - TURN_SPEEDS[0]), 0.0, TURN_SPEEDS.size() - 1.001)
		var k := int(fi)
		return lerpf(turns[k][TURN_WHEELS - 1][1], turns[k + 1][TURN_WHEELS - 1][1], fi - k)


static func _ctx(t: Sim.Track, p: Sim.Car, r: Rival) -> Ctx:
	var c := Ctx.new()
	c.t = t
	c.zl = zones(t)
	c.zm = zone_map(t)
	c.line = drift_line(t)
	for zd: Dictionary in c.zl:
		c.zdir.append(zd.dir)
		c.zend.append(zd.end)
		c.clipx.append(zd.clip.x)
		c.clipy.append(zd.clip.y)
	c.ground = Sim.ground_of(t.def)
	var tun: Dictionary = Sim.TUNING if p.tun.is_empty() else p.tun
	c.s0 = Sim.gk(tun, "wheel_from", c.ground)
	c.b0 = Sim.gk(tun, "angle_from", c.ground)
	c.guard = tun.spin
	c.like = clampf(deg_to_rad(r.angle), c.b0 + 0.05, c.guard - 0.04)
	c.top = tun.top * tun.top_k * tun.get("top_" + c.ground, 1.0)
	c.k_hold = Sim.gk(tun, "hold", c.ground)
	c.grip_g = tun.grip_g
	c.lift = tun.lift
	c.catch = tun.catch * tun.get("catch_mul", 1.0)
	c.slide = tun.slide
	c.spin_rate = tun.drift * 1.4
	c.bite = tun.bite
	c.accel = tun.accel
	c.launch = tun.get("launch", 99.0) * tun.accel / 0.42
	c.launch_s = tun.get("launch_s", 0.0) * tun.accel / 0.42
	c.slide_drag = tun.slide_drag
	var pw: float = tun.get("power", 1.0)
	c.power_slide = lerpf(1.0, Sim.gk(tun, "power_slide", c.ground), pw)
	c.power_turn = Sim.gk(tun, "power_turn", c.ground) * pw
	c.power_gas = Sim.gk(tun, "power_gas", c.ground) * pw
	c.power_brake = tun.get("power_brake", 0.2)
	c.lock_brake = tun.get("lock_brake", 0.0)
	c.lock_from = tun.get("lock_from", 0.12)
	c.turns = _turn_table(tun, c.ground)
	if tun.get("physics", "") == "clean":
		c.ck = Sim.clean_k(tun, c.ground)
	return c


## The wheel a rival wants now: -1..1 (the touch wheel, analog). It weighs a few plans (grip, or
## slide into the bend at a few angles around the one it likes) and takes the best.
static func rival_wheel(t: Sim.Track, p: Sim.Car, r: Rival) -> float:
	var N := t.n
	var zl := zones(t)
	if zl.is_empty():
		return 0.0
	var zm := zone_map(t)
	var line := drift_line(t)
	var ground := Sim.ground_of(t.def)
	var tun: Dictionary = Sim.TUNING if p.tun.is_empty() else p.tun
	var s0: float = Sim.gk(tun, "wheel_from", ground)
	var b0: float = Sim.gk(tun, "angle_from", ground)
	var guard: float = tun.spin
	var like := clampf(deg_to_rad(r.angle), b0 + 0.05, guard - 0.04)
	if r.ctx == null or r.ctx.t != t:
		r.ctx = _ctx(t, p, r)
	var cx: Ctx = r.ctx
	# the bends worth a plan: the one it is in, and the next one within reach
	var cands := []
	var here := zm[p.idx]
	if here >= 0:
		cands.append(here)
	# (no swinging into the next bend before this one's apex: it saves the phone the planning)
	var before_apex: bool = here >= 0 and (zl[here].apex - p.idx + N) % N < N / 2
	for j in range(1, 0 if before_apex else roundi((p.s * PLAN_T) / t.ds)):
		var zj := zm[(p.idx + j) % N]
		if zj >= 0 and zj != here:
			cands.append(zj)
			break
	var pick := -1.0
	var pz := -1
	var pdir := 0.0
	var hz := hairpin_ahead(t, p, zl, zm)  # too fast for a hairpin: brake at full lock
	if hz >= 0:
		pick = guard - 0.03
		pz = hz
		pdir = zl[hz].dir
	elif p.s > 11.0:
		# gripping on: a little worse if it is sliding now (no dithering between the two)
		var best := _plan(cx, p, r, cands[0] if not cands.is_empty() else -1, -1.0) + r.miss - (0.1 if r.dir != 0.0 else 0.0)
		if probing:
			r.vals = ["grip:%.2f" % best]
		# a short slide outside the bends, when gripping can't hold the road (dirt)
		var side := signf(_pursue(t, line, r.lane, p.idx, p.x, p.y, p.va, p.s))
		if here < 0 and side != 0.0:
			for rel in [0.5, 1.0]:
				var v := _plan(cx, p, r, -1, like, rel, side) - (0.1 if r.dir != side else 0.0)
				if v > best:
					best = v
					pick = like
					pz = -1
					pdir = side
		# a feint: slide away from the next bend to shed speed, then flick into it
		if cands.size() > 0 and here < 0:
			var fz: int = cands[cands.size() - 1]
			var fdir: float = -zl[fz].dir
			for rel in [0.4, 0.8]:
				var v := _plan(cx, p, r, -1, like, rel, fdir, fz) - (0.1 if r.dir != fdir else 0.0)
				if probing:
					r.vals.append("feint%.1f:%.2f" % [rel, v])
				if v > best:
					best = v
					pick = like
					pz = -1
					pdir = fdir
		for z: int in cands:
			var zdir: float = zl[z].dir
			var same := r.dir == zdir
			var steady := r.hold if r.hold >= 0.0 and same else like
			for plan in [[0.0, INF], [-6.0, INF], [6.0, INF], [-12.0, INF], [10.0, INF], [-19.0, INF], [99.0, 0.3], [99.0, 0.7]]:
				if plan[1] < INF and not same:
					continue  # letting go soon only makes sense in a slide
				var a := steady if plan[0] > 90.0 else clampf(like + deg_to_rad(plan[0]), b0 + 0.03, guard - 0.03)
				var v := _plan(cx, p, r, z, a, plan[1])
				if not same:
					v -= 0.1  # a kick (or a swing the other way) has to be clearly worth it
				v -= 0.15 * absf(a - like) / 0.17  # its own angle, unless the road asks for another
				if r.hold >= 0.0 and same:
					v -= 0.25 * absf(a - r.hold) / 0.17  # a steady angle (judged)
				if probing:
					r.vals.append("%s%d%s:%.2f" % ["R" if zdir > 0 else "L", roundi(rad_to_deg(a)), "" if plan[1] == INF else "r%.1f" % plan[1], v])
				if v > best:
					best = v
					pick = a
					pz = z
					pdir = zdir
	if probing:
		# tools: keep the prediction of the plan taken
		if pick >= 0.0:
			_plan(cx, p, r, pz, pick, INF, pdir)
		else:
			_plan(cx, p, r, cands[0] if not cands.is_empty() else -1, -1.0)
		r.pred = probe.duplicate()
	if pick >= 0.0:
		if r.dir != pdir:
			r.miss = r.rng.randfn(0.0, r.slip) * 0.1
		r.dir = pdir
		r.hold = pick
		var depth := (pick - b0) / (guard - b0)
		return clampf(r.dir * (s0 + (1.0 - s0) * depth) + r.rng.randfn(0.0, r.shake), -1.0, 1.0)
	r.dir = 0.0
	r.hold = -1.0
	# gripping: turn for the line as the plans assume, through the wheel that gives that turn
	return clampf(_grip_wheel(p, tun, ground, _pursue(t, line, r.lane, p.idx, p.x, p.y, p.va, p.s)) + r.rng.randfn(0.0, r.shake), -s0 * 0.97, s0 * 0.97)


## A rival on realistic physics (Settings > Physics, Sim._step_real; Guillaume, 2026-12-19, asked
## whether the rivals drive it too: "Yes"). The planner above models Skidit's handling, so here a
## simpler driver: it follows the drift line by pure pursuit on grip (front wheel angle for the turn
## it needs, wheel through the realistic steering curve), kicks the tail out on the way into each
## judged bend, and in the slide works the wheel to hold its style's angle, more angle when the
## line needs a tighter turn. The car brakes for the bends by itself (Sim REAL foot) and countersteer
## help is always on for rivals: they countersteer as a good driver would.
static var REAL_KICK := 0.85       # wheel that throws the tail out
static var REAL_HOLD := 0.65       # wheel that holds about 25-30 degrees at drift speed
static var REAL_ANGLE_K := 0.3     # wheel per rad of angle error
static var REAL_LINE_K := 0.35     # wheel per rad/s of turn the line still needs
static var REAL_KICK_AHEAD := 14.0 # m before a judged bend that it kicks
static var REAL_LINE_SHARE := 0.0  # share of the drift line it follows (0: the middle of the road)


static func real_wheel(t: Sim.Track, p: Sim.Car, r: Rival) -> float:
	var zl := zones(t)
	var zm := zone_map(t)
	var line := drift_line(t)
	var N := t.n
	# turn rate the line asks for: a tamer drift line (REAL_LINE_SHARE of it), a sliding car
	# needs the room
	var look := 10.0 + p.s * 0.8
	var k := (p.idx + roundi(look / t.ds)) % N
	var lo := clampf(line[k] * REAL_LINE_SHARE + r.lane, -t.half + 2.0, t.half - 2.0)
	var dx := t.x[k] + t.nx[k] * lo - p.x
	var dy := t.y[k] + t.ny[k] * lo - p.y
	var need := 2.0 * p.s * sin(Sim.wrap_angle(atan2(dy, dx) - p.va)) / maxf(4.0, sqrt(dx * dx + dy * dy))
	var z := zm[p.idx]
	if z < 0:
		var j := roundi(REAL_KICK_AHEAD / t.ds)
		var zj := zm[(p.idx + j) % N]
		if zj >= 0:
			z = zj
	var bs := p.body_slip  # + = nose right of travel = a slide to the right
	var like := deg_to_rad(r.angle) * 0.8
	var w := 0.0
	if z >= 0 and p.s > 12.0 and zl[z].dir * need > 0.0:
		var dir: float = zl[z].dir
		var ang := dir * bs
		if ang < deg_to_rad(8.0) and r.dir != dir:
			w = dir * REAL_KICK * clampf(1.0 - (p.s - 22.0) / 30.0, 0.55, 1.0)  # throw it in (gentler when fast)
		else:
			r.dir = dir
			var turn := dir * p.r
			w = dir * (REAL_HOLD + REAL_ANGLE_K * (like - ang) + REAL_LINE_K * (dir * need - turn))
		r.miss = 0.0
	else:
		r.dir = 0.0
		# gripping: the front wheel angle for the turn the line needs, back through the steering curve
		var R := Sim.REAL
		var lock: float = R.lock
		var slow_k: float = 1.0 / (1.0 + maxf(0.0, p.s - 8.0) / float(R.lock_speed))
		var dl := need * (float(R.cg_front) + float(R.cg_rear)) / maxf(4.0, p.s) * 1.15
		w = signf(dl) * pow(clampf(absf(dl) / (lock * slow_k), 0.0, 1.0), 1.0 / float(R.curve))
		# a slide still running from the last bend: steer it straight
		if absf(bs) > 0.15:
			w -= signf(bs) * 0.3
		w = clampf(w, -0.5, 0.5)
	return clampf(w + r.rng.randfn(0.0, r.shake), -1.0, 1.0)


## A hairpin ahead (Guillaume, 2026-12-18: "I want tighter bends and hairpins"): a drift keeps
## most of its speed, so arriving fast no plan within PLAN_T fit and the rivals ran wide in every
## hairpin. In the bend that winds into one, too fast for its tightest point: full lock (the
## brake, Sim TUNING lock_brake) until the speed is down to sqrt(HAIRPIN_G * radius), counting on
## HAIRPIN_SCRUB m/s^2. Then the planner takes over again.
const HAIRPIN_R := 24.0       # m: only bends tighter than this
const HAIRPIN_G := 18.0
const HAIRPIN_SCRUB := 9.0


static func hairpin_ahead(t: Sim.Track, p: Sim.Car, zl: Array, zm: PackedInt32Array) -> int:
	var here := zm[p.idx]
	if here < 0:
		return -1
	var reach := roundi(p.s * PLAN_T / t.ds)
	for j in reach:
		var i := (p.idx + j) % t.n
		var z := zm[i]
		if z != here:
			return -1
		if zl[z].apex != i:
			continue
		var r := 1.0 / maxf(0.001, absf(t.curv[i]))
		if r > HAIRPIN_R:
			return -1
		var ok := sqrt(HAIRPIN_G * r)
		if p.s <= ok + 1.0:
			return -1
		var need := (p.s * p.s - ok * ok) / (2.0 * HAIRPIN_SCRUB)
		return z if j * t.ds < need else -1
	return -1


## Pure pursuit of the line: the turn rate (rad/s) that arcs onto the line a little way ahead.
static func _pursue(t: Sim.Track, line: PackedFloat64Array, lane: float, i: int, x: float, y: float, va: float, s: float) -> float:
	var look := 10.0 + s * 0.8
	var k := (i + roundi(look / t.ds)) % t.n
	var lo := clampf(line[k] + lane, -t.half + 1.0, t.half - 1.0)
	var dx := t.x[k] + t.nx[k] * lo - x
	var dy := t.y[k] + t.ny[k] * lo - y
	var e := Sim.wrap_angle(atan2(dy, dx) - va)
	return 2.0 * s * sin(e) / maxf(4.0, sqrt(dx * dx + dy * dy))


## The wheel (under the slide point) that turns the car at `w` rad/s, from a table of how the
## car really turns (Sim.step_car on a scratch straight, measured once per kind of car and ground).
static var _turns := {}
const TURN_SPEEDS := [6.0, 10.0, 14.0, 18.0, 22.0, 26.0, 30.0, 34.0, 38.0]
const TURN_WHEELS := 10
static var _scratch: Sim.Track = null


## [speed row][wheel step] = [wheel, turn rad/s].
static func _turn_table(tun: Dictionary, ground: String) -> Array:
	var key := "%s:%s:%s:%s:%s:%s" % [ground, tun.grip, tun.grip_g, tun.drift, tun.get("loose", 0.0), tun.get("ice", 0.0)]
	if _turns.has(key):
		return _turns[key]
	if _scratch == null:
		var pts := []
		for k in 12:
			var ang := TAU * k / 12.0
			pts.append([cos(ang) * 400.0, sin(ang) * 400.0])
		_scratch = Sim.build_track({"id": "_scratch", "points": pts, "width": 40.0, "runoff": 5.0}, 12.0)
	var t := _scratch
	t.def["surface"] = ground
	var s0: float = Sim.gk(tun, "wheel_from", ground)
	var table := []
	for sp in TURN_SPEEDS:
		var row := []
		for k in TURN_WHEELS:
			var st := 0.06 + (s0 * 0.97 - 0.06) * k / (TURN_WHEELS - 1.0)
			var c := Sim.Car.new()
			c.idx = 0
			var p0 := t.pos(0)
			c.x = p0.x; c.y = p0.y
			c.h = t.heading(0); c.va = c.h
			c.in_steer = st
			c.in_analog = true
			var va0 := 0.0
			for n in 48:
				if n == 24:
					va0 = c.va
				c.vx = cos(c.va) * sp; c.vy = sin(c.va) * sp
				Sim.step_car(c, 1.0 / 120.0, tun, t)
			row.append([st, absf(Sim.wrap_angle(c.va - va0)) / 0.2])
		table.append(row)
	_turns[key] = table
	return table


static func _grip_wheel(p: Sim.Car, tun: Dictionary, ground: String, w: float) -> float:
	return _grip_wheel_at(_turn_table(tun, ground), p.s, w)


static func _grip_wheel_at(table: Array, sp: float, w: float) -> float:
	var fi := clampf((sp - TURN_SPEEDS[0]) / (TURN_SPEEDS[1] - TURN_SPEEDS[0]), 0.0, TURN_SPEEDS.size() - 1.001)
	var r0: Array = table[int(fi)]
	var r1: Array = table[int(fi) + 1]
	var f := fi - int(fi)
	var want := absf(w)
	var prev_st := 0.0
	var prev_w := 0.0
	for k in TURN_WHEELS:
		var st: float = r0[k][0]
		var tw: float = lerpf(r0[k][1], r1[k][1], f)
		if tw >= want:
			if k == 0:
				return signf(w) * st if want > tw * 0.5 else 0.0
			return signf(w) * lerpf(prev_st, st, (want - prev_w) / maxf(1e-4, tw - prev_w))
		prev_st = st
		prev_w = tw
	return signf(w) * prev_st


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
static func battle(race: Sim.Race, seed_v := 0) -> Battle:
	var b := Battle.new()
	var i := 0
	for c in race.cars:
		b.scores[c] = Drift.new(race.track)
		if not c.is_player:
			c.ai = null
			c.skill = 1.0
			b.rivals[c] = make_rival(i, seed_v + i if seed_v != 0 else 0)
			(b.scores[c] as Drift).pay_k = STYLES[i % STYLES.size()].get("pay", 1.0)
			# each thinks on its own frame (the planner is the costly part)
			(b.rivals[c] as Rival).decide = race.time + i * 0.1 / RACE_RIVALS
			i += 1
			# the planner's tables, now rather than in the first bend (a hitch on a phone)
			_turn_table(race.tun if c.tun.is_empty() else c.tun, Sim.ground_of(race.track.def))
	drift_line(race.track)
	zone_map(race.track)
	return b


## Drives every rival for this frame.
static func drive_rivals(b: Battle, race: Sim.Race) -> void:
	for c in b.rivals:
		drive(c, b.rivals[c], race.track, race.cars, race.time)
