class_name BoardGen
extends RefCounted
## Board generator, after Guillaume's "Pinball board generation theory" (2026-12-09). Works from
## the flippers outward: the lower third is fixed (Board._lower), the flipper's shots are measured
## in the game's own physics, shot entrances are placed on the measured ball paths and sized to a
## difficulty tier, then every candidate is checked by simulation and scored.
##
## Time: the player's timing window is measured in real milliseconds. One physics substep is
## 1/(60*8) s of real time (Sim.SPEED slows the table, not the clock).

const SUB_MS := 1000.0 / (Sim.HZ * Sim.SUB)
const D := 2.7                       # ball diameter, cm: the doc's unit
const INLANE_START := Vector2(6.0, 36.0)


## A flip: the ball state at the substep the button went down, where it touched the flipper
## (s, 0 pivot .. 1 tip), and the path it took (every 2 substeps) until it first hit something.
class Flip:
	var t_ms := 0.0
	var s := 0.0
	var speed := 0.0
	var path := PackedVector2Array()


## Rolls a ball in from the inlane onto flipper fi and records its state every substep while it
## is on the flipper (the moments a player can flip).
static func roll_states(spec: Dictionary, fi: int) -> Array:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	b.p = INLANE_START if fi == 0 else Table.mirror(INLANE_START)
	b.v = Vector2(0, -30)
	var f: Sim.Flipper = sim.flippers[fi]
	var h := (1.0 / Sim.HZ) * Sim.SPEED / Sim.SUB
	var states := []
	for i in 400 * Sim.SUB:
		sim._move_flippers(h)
		sim._move_ball(b, h)
		var ax := f.tip() - f.pivot
		var s := (b.p - f.pivot).dot(ax) / ax.length_squared()
		var near := b.p.distance_to(f.pivot + ax * clampf(s, 0, 1)) < 4.5
		if near and s > -0.15 and s < 1.05:
			states.append([b.p, b.v, s])
		elif not states.is_empty():
			break
	return states


## Flips from a recorded state and follows the ball until it first touches something after
## leaving the flipper (a sharp turn), or comes back down.
static func flip_from(spec: Dictionary, fi: int, st: Array) -> Flip:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	b.p = st[0]
	b.v = st[1]
	var fl := Flip.new()
	fl.s = st[2]
	var key := "left" if fi == 0 else "right"
	var h := (1.0 / Sim.HZ) * Sim.SPEED / Sim.SUB
	var f: Sim.Flipper = sim.flippers[fi]
	f.held = true
	var left_flipper := false
	var prev_v := b.v
	fl.path.append(b.p)
	for i in 240 * Sim.SUB:
		sim._move_flippers(h)
		sim._move_ball(b, h)
		if i % 2 == 0:
			fl.path.append(b.p)
		var dist := b.p.distance_to(f.pivot)
		if not left_flipper and dist > f.len + 3.5:
			left_flipper = true
			fl.speed = b.v.length()
		if left_flipper:
			if b.v.y < 0.0 or b.layer != 0 or b.v.angle_to(prev_v) > 0.12 or b.v.angle_to(prev_v) < -0.12:
				break
		prev_v = b.v
	fl.path.append(b.p)
	return fl


## Every flip a player can make from a ball rolling in from the inlane, in time order.
static func measure(spec: Dictionary, fi: int) -> Array:
	var states := roll_states(spec, fi)
	var flips := []
	for j in states.size():
		var fl := flip_from(spec, fi, states[j])
		fl.t_ms = j * SUB_MS
		flips.append(fl)
	return flips


# ---------------------------------------------------------------- the doc's numbers

## Difficulty tiers by timing window, real ms (doc: "Difficulty tiers").
static func tier(ms: float) -> String:
	if ms >= 30.0:
		return "easy"
	if ms >= 15.0:
		return "medium"
	if ms >= 8.0:
		return "hard"
	return "expert" if ms > 0.0 else "none"


## Element quotas per archetype (doc: "Archetypes").
const ARCHETYPES := {
	"flow": {"orbits": 2, "ramps": 2, "scoop": 1, "banks": 0, "standups": 1, "flow": [0.65, 0.75]},
	"stop_and_go": {"orbits": 1, "ramps": 1, "scoop": 1, "banks": 1, "standups": 2, "flow": [0.40, 0.50]},
	"classic": {"orbits": 1, "ramps": 1, "scoop": 1, "banks": 1, "standups": 3, "flow": [0.35, 0.50]},
}

## Shot events: what counts as making a shot, per element.
const SHOT_EVENTS := ["ramp", "orbit", "scoop", "drop", "standup", "loop", "cuplane"]


# ---------------------------------------------------------------- a candidate

## Lays out one candidate from a seed: picks the elements for the archetype, then places each
## entrance on a measured ball path of a flipper, at a flip time and a distance along the path.
## flips[fi] are the skeleton's measured flips for flipper fi.
static func candidate(seed_value: int, archetype: String, flips: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var q: Dictionary = ARCHETYPES[archetype]
	var spec := {"name": "", "seed": seed_value, "archetype": archetype, "orbits": [], "ramps": [],
		"banks": [], "standups": [], "plan": []}
	# Orbits: the right one is a left-flipper tip shot, the left one a right-flipper tip shot.
	var sides := ["right", "left"] if rng.randf() < 0.5 else ["left", "right"]
	for i in q.orbits:
		var side: String = sides[i]
		var y0 := rng.randf_range(44.0, 54.0)
		var gx := rng.randf_range(4.2, 5.2)
		spec.orbits.append({"side": side, "guide_x": gx if side == "left" else Table.PLAY_W - gx,
			"y0": y0, "y1": 95.5 if side == "left" else 97.0})
	# The mid-field shots, alternating flippers so both have work.
	var mids := []
	for i in q.ramps:
		mids.append("ramp")
	if q.scoop > 0:
		mids.append("scoop")
	for i in q.banks:
		mids.append("bank")
	for i in q.standups:
		mids.append("standup")
	var fi := rng.randi_range(0, 1)
	var used := []    # [flipper, t_ms] already aimed at
	var foot := []    # [centre, radius] of every placed element
	var paths := []   # each placed shot's path up to its entrance
	for kind in mids:
		var placed := false
		for attempt in 40:
			var f_list: Array = flips[fi]
			var j := rng.randi_range(4, f_list.size() * 2 / 3)
			var fl: Flip = f_list[j]
			var clash := false
			for u in used:
				if u[0] == fi and absf(u[1] - fl.t_ms) < 14.0:
					clash = true
			if clash:
				continue
			var y_lo: float = {"ramp": 44.0, "scoop": 66.0}.get(kind, 50.0)
			var y_hi: float = {"ramp": 70.0, "scoop": 86.0}.get(kind, 80.0)
			var ye := rng.randf_range(y_lo, y_hi)
			var at := _at_height(fl.path, ye)
			if at.is_empty():
				continue
			var c: Vector2 = at[0]
			var dir: Vector2 = at[1]
			if c.x < 9.5 or c.x > 38.5:
				continue
			# no ramp mouth right in front of the flippers (Guillaume, 2026-12-09, on Le Zinc:
			# "maybe no ramp right in front of the flippers")
			if kind == "ramp" and absf(c.x - 24.0) < 7.0:
				continue
			# Footprint (doc G1/G11): clear of the other elements, of the orbit lanes, and of
			# the other shots' paths up to their entrances; and its own path must be clear.
			var fp := _footprint(kind, c, dir)
			var path_in := _path_to(fl.path, c)
			if not _clear(fp, path_in, foot, paths, spec.orbits):
				continue
			foot.append_array(fp)
			paths.append(path_in)
			placed = true
			used.append([fi, fl.t_ms])
			spec.plan.append({"kind": kind, "flipper": fi, "t_ms": fl.t_ms})
			match kind:
				"ramp":
					var half := rng.randf_range(3.4, 4.0)
					spec.ramps.append({"mouth": [c.x, c.y], "dir": [dir.x, dir.y], "half": half,
						"wire": true, "flipper": fi, "path": []})
				"scoop":
					spec.scoop = {"p": [c.x, c.y], "kick": [0.0, -150.0]}
				"bank":
					spec.banks.append({"c": [c.x, c.y], "n": [-dir.x, -dir.y], "count": 3, "w": D})
				"standup":
					spec.standups.append({"c": [c.x, c.y], "n": [-dir.x, -dir.y], "w": 1.3 * D})
			break
		fi = 1 - fi
		if not placed:
			return {}
	# Two ramps heading opposite ways cross over the top: the second rides over the first.
	if spec.ramps.size() == 2 and (spec.ramps[0].dir[0] < 0.0) == (spec.ramps[1].dir[0] < 0.0):
		return {}
	for i in spec.ramps.size():
		var r: Dictionary = spec.ramps[i]
		r.path = ramp_path(Board.v2(r.mouth), Board.v2(r.dir), r.dir[0] < 0.0, i == 1, rng)
		if r.path.is_empty():
			return {}
	# Upper field: three cups in a triangle (clear of the shots' paths and the elements), top
	# lanes above them.
	if spec.has("scoop"):
		foot.append([Board.v2(spec.scoop.p), 3.2])
	var cups_ok := false
	for attempt in 30:
		var bx := rng.randf_range(15.0, 33.0)
		var by := rng.randf_range(88.0, 99.0)
		var sp := rng.randf_range(9.0, 10.5)
		var rot := rng.randf_range(-0.35, 0.35)
		var cups := []
		var fp := []
		for k in 3:
			var a := rot + PI / 2.0 + k * TAU / 3.0
			var p := Vector2(bx, by) + Vector2(cos(a), sin(a)) * sp / sqrt(3.0)
			cups.append([p.x, p.y])
			fp.append([p, Table.BUMPER_R + 0.5])
		if not _clear(fp, PackedVector2Array(), foot, paths, spec.orbits):
			continue
		spec.bumpers = cups
		foot.append_array(fp)
		var lx := clampf(bx - 9.0 + rng.randf_range(-3.0, 3.0), 11.0, 19.0)
		spec.lanes = {"guides": [lx, lx + 6.0, lx + 12.0, lx + 18.0], "y0": 109.0, "y1": 116.0}
		cups_ok = true
		break
	if not cups_ok:
		return {}
	# Digital (Guillaume: "objects fly off, explosions, secret doors"): a kiosk that sinks over a
	# secret door when la caisse bursts, out on a ramp's descent. Needs a ramp and a saucer.
	spec.digital = []
	if spec.has("scoop") and not spec.ramps.is_empty():
		for attempt in 40:
			var c := Vector2(rng.randf_range(8.0, 40.0), rng.randf_range(76.0, 104.0))
			if c.y > Table.ARC_C.y and c.distance_to(Table.ARC_C) > Table.ARC_R - 7.0:
				continue
			if c.y > 104.0 or (c.x > 16.0 and c.x < 32.0 and c.y > 105.0):
				continue
			var fp := [[c, 4.0]]
			if _near_ramp(c, spec.ramps, 7.0) or not _clear(fp, PackedVector2Array(), foot, paths, spec.orbits):
				continue
			spec.digital.append({"kind": "kiosk", "c": [c.x, c.y], "r": 3.0, "ramp": rng.randi_range(0, spec.ramps.size() - 1)})
			foot.append_array(fp)
			break
	return spec


## True when c lies within d of any ramp's path seen from above (the kiosk stands 4 cm tall).
static func _near_ramp(c: Vector2, ramps: Array, d: float) -> bool:
	for r in ramps:
		var pts: Array = r.path
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < d:
				return true
	return false


## Circles covering an element on the floor.
static func _footprint(kind: String, c: Vector2, dir: Vector2) -> Array:
	match kind:
		"ramp":
			var p := dir.orthogonal()
			var fp := []
			for k in 5:
				var a := c + dir * lerpf(-Board.MOUTH_BACK, Board.MOUTH_FRONT + 2.6, k / 4.0)
				fp.append([a + p * 4.0, 1.4])
				fp.append([a - p * 4.0, 1.4])
			return fp
		"scoop":
			return [[c, 3.2]]
		"bank":
			return [[c, 6.0], [c - dir * 3.0, 4.0]]
		_:
			return [[c, 3.4], [c - dir * 2.0, 3.0]]


## The part of a path before it reaches c.
static func _path_to(path: PackedVector2Array, c: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in path:
		if p.distance_to(c) < 5.0:
			break
		out.append(p)
	return out


static func _clear(fp: Array, path_in: PackedVector2Array, foot: Array, paths: Array, orbits: Array) -> bool:
	for a in fp:
		var ac: Vector2 = a[0]
		var ar: float = a[1]
		for b in foot:
			if ac.distance_to(b[0]) < ar + b[1] + Table.BALL_R * 1.3:
				return false
		for pth in paths:
			for p in pth:
				if ac.distance_to(p) < ar + Table.BALL_R:
					return false
		for o in orbits:
			if ac.y > o.y0 - 4.0 and absf(ac.x - o.guide_x) < ar + Table.BALL_R * 2.0:
				return false
			if (o.side == "left" and ac.x < o.guide_x) or (o.side == "right" and ac.x > o.guide_x):
				return false
	for p in path_in:
		for b in foot:
			if p.distance_to(b[0]) < b[1] + Table.BALL_R:
				return false
	return true


## Where a path crosses height y: [point, direction], or [] if it never does going up.
static func _at_height(path: PackedVector2Array, y: float) -> Array:
	for i in range(1, path.size()):
		if path[i - 1].y < y and path[i].y >= y:
			var t := (y - path[i - 1].y) / (path[i].y - path[i - 1].y)
			return [path[i - 1].lerp(path[i], t), (path[i] - path[i - 1]).normalized()]
	return []


## A ramp's ride, Le Zinc style: up from the mouth along the shot, a wide turn over the top of
## the table away from the side it heads for, down the far wall and into that side's inlane
## (Le Zinc's exits, which set the ball down past the inlane posts). A ramp heading left comes
## down the right wall, so the right flipper's ramps feed the right flipper again. high: the
## ride passes over the other ramp where they cross (at least 3.5 cm apart).
static func ramp_path(c: Vector2, dir: Vector2, heading_left: bool, high: bool, rng: RandomNumberGenerator) -> Array:
	var sx := -1.0 if heading_left else 1.0     # the way the shot heads
	var p1 := c + dir * 7.0
	var p2 := c + dir * 15.0
	var top := rng.randf_range(110.0, 115.0)
	var peak := rng.randf_range(8.6, 9.4) if high else rng.randf_range(4.6, 5.2)
	var near_x := 24.0 + sx * 13.5               # where it turns over, on the heading side
	var far_x := 24.0 - sx * 22.8                # the wall it comes down
	if (p2.x - near_x) * sx > 2.0 or p2.y > top - 22.0:
		return []
	var pts := [
		[c.x, c.y, 0.0], [p1.x, p1.y, 0.5], [p2.x, p2.y, 1.6],
		[lerpf(p2.x, near_x, 0.6), lerpf(p2.y, top - 8.0, 0.6), peak * 0.55],
		[near_x, top - 4.0, peak * 0.85],
		[24.0 + sx * 4.0, top + 2.0, peak], [24.0 - sx * 10.0, top, peak],
		[24.0 - sx * 18.5, top - 8.0, peak * 0.95], [far_x, top - 20.0, peak * 0.85],
	]
	for p in pts:
		if p[1] > Table.ARC_C.y and Vector2(p[0], p[1]).distance_to(Table.ARC_C) > Table.ARC_R - 4.5:
			return []
	var y := top - 32.0
	var z0: float = pts[-1][2]
	while y > 54.0:
		pts.append([far_x, y, lerpf(z0, 3.0, inverse_lerp(top - 20.0, 54.0, y))])
		y -= 12.0
	if heading_left:
		pts.append_array([[47.3, 48.0, 2.4], [46.5, 41.5, 1.5], [44.4, 37.4, 0.9], [42.3, 34.6, 0.4], [42.0, 32.0, 0.15], [42.0, 29.0, 0.0]])
	else:
		pts.append_array([[3.2, 46.0, 2.6], [4.8, 39.5, 1.8], [5.9, 34.0, 0.7], [6.0, 31.5, 0.2], [6.0, 29.0, 0.0]])
	return pts


# ---------------------------------------------------------------- measuring a built board

## Plays one flip on a built board from a recorded roll state and follows it for up to 3 s:
## the first shot made (kind:id), what came of it (control, drain, wild) and the path.
static func play_flip(spec: Dictionary, fi: int, st: Array) -> Dictionary:
	var sim := Sim.new(1, spec)
	sim.start_game()
	sim.ball_save = 0.0
	sim.kickback = false       # measured without the kickback: a ball through an outlane is gone
	sim.kickback_r = false
	var b: Sim.Ball = sim.balls[0]
	b.p = st[0]
	b.v = st[1]
	var h := (1.0 / Sim.HZ) * Sim.SPEED / Sim.SUB
	var f: Sim.Flipper = sim.flippers[fi]
	f.held = true
	var shot := ""
	var path := PackedVector2Array([b.p])
	# the flip itself, substep by substep (the flip time is finer than a frame)
	for i in 24 * Sim.SUB:
		sim.events.clear()
		sim._move_flippers(h)
		if b.state == "play":
			sim._move_ball(b, h)
		if i % Sim.SUB == 0:
			sim._special(b, 1.0 / Sim.HZ)
			path.append(b.p)
		for e in sim.events:
			if shot == "" and e[0] in SHOT_EVENTS:
				shot = "%s:%d" % [e[0], e[1]]
	f.held = false
	# then the game goes on, a survival player flipping at what comes down, to the next state
	var nx := _next_state(sim, b, 3.0, [], b.p.y > 36.0, shot == "")
	if shot == "":
		shot = nx.shot
		path.append_array(nx.trail)
	return {"shot": shot, "after": nx.state, "secs": 0.4 + nx.secs, "path": path, "tail": nx.trail if shot != "" else PackedVector2Array(),
		"unfair": nx.unfair}


## Plays on from where the ball is, with Bot flipping at balls that come down (the doc's survival
## player), until the next state: under control at a flipper (rolling in from an inlane, or slow
## on a flipper), drained (an outlane, or down the middle), or still loose after limit seconds.
## A ball must first leave the flippers' area (away) before coming back counts as control.
static func _next_state(sim: Sim, b: Sim.Ball, limit: float, cups: Array, away: bool, watch_shots: bool) -> Dictionary:
	var bot := Bot.new(3)
	var dt := 1.0 / Sim.HZ
	var in_cups := 0.0
	var trail := PackedVector2Array()
	var shot := ""
	for i in int(limit * Sim.HZ):
		sim.step(bot.input(sim))
		trail.append(b.p)
		var secs := (i + 1) * dt
		for e in sim.events:
			if watch_shots and shot == "" and e[0] in SHOT_EVENTS:
				shot = "%s:%d" % [e[0], e[1]]
			if e[0] == "outlane":
				return {"state": "X_out", "secs": secs, "cups": in_cups, "unfair": false, "shot": shot, "trail": trail}
			if e[0] == "drain":
				return {"state": "X_ctr", "secs": secs, "cups": in_cups, "unfair": not _passed_flippers(trail), "shot": shot, "trail": trail}
			if e[0] == "inlane" and away:
				return {"state": "C_L" if e[1] == 0 else "C_R", "secs": secs, "cups": in_cups, "unfair": false, "shot": shot, "trail": trail}
		if not (b in sim.balls):
			return {"state": "X_ctr", "secs": secs, "cups": in_cups, "unfair": false, "shot": shot, "trail": trail}
		for c in cups:
			if b.p.distance_to(c) < Table.BUMPER_R + 4.0:
				in_cups += dt
				break
		if away and b.p.y < 36.0 and b.layer == 0:
			watch_shots = false    # back down: what the survival flips make is not this shot
		away = away or b.p.y > 36.0
		if away and b.layer == 0 and b.state == "play" and b.v.length() < 80.0:
			for k in 2:
				var f: Sim.Flipper = sim.flippers[k]
				if b.p.distance_to(f.pivot) < f.len + 2.0 and b.p.y < f.pivot.y + 5.0:
					return {"state": "C_L" if k == 0 else "C_R", "secs": secs, "cups": in_cups, "unfair": false, "shot": shot, "trail": trail}
	return {"state": "W", "secs": limit, "cups": in_cups, "unfair": false, "shot": shot, "trail": trail}


## Whether a drained ball's path came within a flipper's reach (doc: an unfair drain is one the
## player had no way to save).
static func _passed_flippers(path: PackedVector2Array) -> bool:
	for k in range(maxi(path.size() - 40, 0), path.size()):
		var p := path[k]
		if p.distance_to(Table.FLIP_L) < Table.FLIP_LEN + Table.BALL_R + 0.5 or p.distance_to(Table.FLIP_R) < Table.FLIP_LEN + Table.BALL_R + 0.5:
			return true
	return false


## A ball the player can deal with: low on the table, slow, over a flipper or its inlane.
static func _controllable(sim: Sim, b: Sim.Ball) -> bool:
	if b.p.y > 30.0 or b.v.length() > 260.0:
		return false
	for k in 2:
		var f: Sim.Flipper = sim.flippers[k]
		if b.p.distance_to(f.pivot) < f.len + 3.0:
			return true
	return b.p.y > 20.0 and (b.p.x < 8.5 or b.p.x > Table.PLAY_W - 8.5) and b.p.x > Table.SEP_X and b.p.x < Table.PLAY_W - Table.SEP_X


## The shot sweep (doc: G5 and the Markov measurements): every flip time from the inlane on both
## flippers. Returns per shot: flipper, window (longest run of flip times that make it, ms),
## total ms, and its outcomes; plus every flip for drawing.
static func sweep(spec: Dictionary) -> Dictionary:
	var shots := {}
	var flips := []
	for fi in 2:
		var states := roll_states(spec, fi)
		var run_key := ""
		var run := 0
		for j in states.size():
			var r := play_flip(spec, fi, states[j])
			r.flipper = fi
			r.t_ms = j * SUB_MS
			flips.append(r)
			var key: String = r.shot
			if key != "":
				var k := "%d/%s" % [fi, key]
				if not shots.has(k):
					shots[k] = {"flipper": fi, "shot": key, "window": 0.0, "total": 0.0, "n": 0, "control": 0, "drain": 0, "t0": r.t_ms}
				var sh: Dictionary = shots[k]
				sh.total += SUB_MS
				sh.n += 1
				var kind: String = "control" if r.after.begins_with("C_") else ("drain" if r.after.begins_with("X") else "wild")
				sh[kind] = sh.get(kind, 0) + 1
				run = run + 1 if run_key == k else 1
				run_key = k
				sh.window = maxf(sh.window, run * SUB_MS)
			else:
				run_key = ""
				run = 0
	return {"shots": shots, "flips": flips}


## Geometry and sweep as plain JSON, for tools/board_plan.py.
static func dump(spec: Dictionary, sw: Dictionary) -> Dictionary:
	var t := Table.new(spec)
	var segs := []
	for s in t.segs:
		segs.append([s.a.x, s.a.y, s.b.x, s.b.y, s.r, s.kind, s.layer])
	var circles := []
	for c in t.circles:
		circles.append([c.c.x, c.c.y, c.r, c.kind, c.layer])
	var ramps := []
	for r in t.ramps:
		var pts := []
		for p in r.pts:
			pts.append([p.x, p.y, p.z])
		ramps.append(pts)
	var flips := []
	for f in sw.get("flips", []):
		var pts := []
		for p in f.path:
			pts.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		var tail := []
		for p in f.tail:
			tail.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		flips.append({"flipper": f.flipper, "t_ms": f.t_ms, "shot": f.shot, "after": "control" if f.after.begins_with("C_") else f.after, "path": pts, "tail": tail})
	var scoop := []
	if t.has_scoop:
		scoop = [t.scoop.x, t.scoop.y]
	return {"spec": spec, "segs": segs, "circles": circles, "ramps": ramps, "scoop": scoop,
		"flips": flips, "shots": sw.get("shots", {})}


# ---------------------------------------------------------------- metrics and gates

## A shot is (flipper, element); one hit by a stray flip or two is noise, not a shot.
const MIN_SHOT_MS := 4.0


## The doc's metrics that the shot sweep can measure, each with its target, weight and
## satisfaction (1 inside the range, down to 0 at 50% outside it), and the fitness F.
static func metrics(spec: Dictionary, sw: Dictionary, mk: Dictionary = {}) -> Dictionary:
	var shots := []
	for k in sw.shots:
		if sw.shots[k].total >= MIN_SHOT_MS:
			shots.append(sw.shots[k])
	var tiers := {"easy": 0, "medium": 0, "hard": 0, "expert": 0}
	var phi := 0.0
	var per_flipper := [0, 0]
	var stops := 0
	for sh in shots:
		sh.tier = tier(sh.total)
		tiers[sh.tier] += 1
		sh.phi = float(sh.get("control", 0)) / sh.n
		phi += sh.phi
		per_flipper[sh.flipper] += 1
		if sh.shot.begins_with("scoop"):
			stops += 1
	var n := shots.size()
	var q: Dictionary = ARCHETYPES[spec.get("archetype", "flow")]
	# a ramp nobody misses is no challenge (Guillaume, 2026-12-09: "the middle ramp is so wide
	# that I never miss it anymore"): an easy ramp sinks the board
	var easy_ramp := 0
	for sh in shots:
		if sh.shot.begins_with("ramp") and sh.tier == "easy":
			easy_ramp += 1
	var m := {}
	m.shot_count = [n, 6, 9, 1.0]
	m.easy_shots = [tiers.easy, 2, 99, 0.5]
	m.hard_shots = [tiers.hard + tiers.expert, 2, 99, 0.5]
	m.flow_ratio = [phi / maxf(n, 1), q.flow[0], q.flow[1], 1.5]
	m.stop_shots = [mini(stops, 1) + (1 if spec.has("scoop") else 0) - mini(stops, 1), 1, 2, 0.5]
	m.flipper_balance = [float(per_flipper[0]) / maxf(n, 1), 0.4, 0.6, 0.5]
	m.easy_ramps = [easy_ramp, 0, 0, 2.0]
	if not mk.is_empty():
		var mid: Dictionary = mk.intermediate
		# the doc's 60-120 s, calibrated as it asks on a board Guillaume plays: Le Zinc measures
		# ~27 s for the intermediate player in this chain (no kickback, survival bot)
		m.ball_time = [mid.t_ball, 30.0, 60.0, 2.0]
		m.skill_gradient = [mk.expert.t_ball / maxf(mk.novice.t_ball, 0.1), 4.0, 8.0, 1.5]
		m.drain_mix = [mid.outlane_share, 0.4, 0.6, 0.5]
		m.unfair_drains = [mk.unfair_share, 0.0, 0.02, 2.0]
		m.flipper_balance = [mid.left_share, 0.4, 0.6, 0.5]
		m.chaos_share = [mid.chaos_share, 0.1, 0.2, 0.5]
		m.asymmetry = [mk.asymmetry, 0.3, 0.7, 0.5]
		m.combos = [mk.combos, 3, 99, 1.0]
	var total := 0.0
	var wsum := 0.0
	for k in m:
		var v: float = m[k][0]
		var lo: float = m[k][1]
		var hi: float = m[k][2]
		var sat := 1.0
		var span := maxf(absf(lo), 0.01) * 0.5
		if v < lo:
			sat = clampf(1.0 - (lo - v) / span, 0.0, 1.0)
		elif v > hi:
			sat = clampf(1.0 - (v - hi) / maxf(absf(hi), 0.01) / 0.5, 0.0, 1.0)
		m[k].append(sat)
		total += sat * m[k][3]
		wsum += m[k][3]
	return {"metrics": m, "fitness": total / wsum, "shots": shots, "tiers": tiers}


## G2: no rest points. A ball let go at rest anywhere on the floor must not come to a stop
## (the ball search firing, or 2.5 s still) before it reaches a flipper, the saucer or the drain,
## within 6 s of table time (the doc's seconds are a real table's; Zinc's table runs at
## Sim.SPEED, so ~11 s on the clock). A ball still rattling in the cups at the end is not a rest
## point. Returns [start x, y, where it stopped x, y] for each one.
static func rest_points(spec: Dictionary, step: float) -> Array:
	var bad := []
	var t := Table.new(spec)
	# the start lane's column is open to the board above its wall's top: a weak launch falls back
	# there, so it is scanned too (Guillaume, 2026-12-20: a ball stuck on CARREFOUR's start lane
	# flap, "isn't there a rule for that?")
	var top := float(spec.get("shooter_top", 999.0))
	var y := 32.0
	while y < 120.0:
		var x := 1.5
		var x_end := Table.PLAY_W + 3.0 if y > top + 1.5 else Table.PLAY_W - 1.0
		while x < x_end:
			var p := Vector2(x, y)
			if p.y > Table.ARC_C.y and p.distance_to(Table.ARC_C) > Table.ARC_R - 1.5:
				x += step
				continue
			if _inside_solid(t, p) or _closed_off(t, spec, p):
				x += step
				continue
			var sim := Sim.new(1, spec)
			sim.start_game()
			var b: Sim.Ball = sim.balls[0]
			b.p = p
			b.v = Vector2.ZERO
			var ok := true
			for i in int(6.0 / Sim.SPEED * Sim.HZ):
				sim.step()
				if b.state != "play" or b.p.y < 30.0 or not (b in sim.balls):
					break
				var searched := false
				for e in sim.events:
					searched = searched or e[0] == "search"
				if b.still > 2.5 or searched:
					ok = false
					break
			if not ok:
				bad.append([p.x, p.y, b.p.x, b.p.y])
			x += step
		y += step
	if not t.deck.is_empty():
		bad.append_array(deck_rest_points(spec, step))
	if t.has_up:
		bad.append_array(up_rest_points(spec, step))
	return bad


## The same on the second table (spec.surface): a ball let go anywhere rolls off it by itself, past its resting flippers.
static func up_rest_points(spec: Dictionary, step: float) -> Array:
	var bad := []
	var t := Table.new(spec)
	var y := t.up_exit + 1.0
	while y < Table.TOP - 1.5:
		var x := t.up_c.x - t.up_r + 1.5
		while x < t.up_c.x + t.up_r - 1.4:
			var p := Vector2(x, y)
			x += step
			if (y > t.up_c.y and p.distance_to(t.up_c) > t.up_r - 1.5) or _inside_solid(t, p) or _closed_off(t, spec, p):
				continue
			var sim := Sim.new(1, spec)
			sim.start_game()
			var b: Sim.Ball = sim.balls[0]
			b.p = p
			b.above = true
			b.v = Vector2.ZERO
			var ok := false
			for i in int(8.0 / Sim.SPEED * Sim.HZ):
				sim.step()
				if b.p.y < t.up_exit or b.state != "play":
					ok = true
					break
				if b.still > 2.5 or sim.events.any(func(e): return e[0] == "search"):
					break
			if not ok:
				bad.append([p.x, p.y, b.p.x, b.p.y])
		y += step
	return bad


## Places a ball can't get to, so G2 doesn't drop balls there: inside a solid block, under a
## playfield plastic (spec.covers: zmodel's covers.py found no way in), or under a ramp running
## lower than a ball past its mouth (its sides are walls on the floor there).
static func _closed_off(t: Table, spec: Dictionary, p: Vector2) -> bool:
	for bl in spec.get("blocks", []):
		var poly := PackedVector2Array()
		for q in bl.pts:
			poly.append(Board.v2(q))
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	if spec.has("captive"):
		# the captive ball's lane: it closes the mouth, no ball in play gets behind it
		var ca := Board.v2(spec.captive.a)
		var cb := Board.v2(spec.captive.b)
		if Geometry2D.get_closest_point_to_segment(p, ca, cb + (cb - ca).normalized() * 2.0).distance_to(p) < 2.4:
			return true
	var cv: Dictionary = spec.get("covers", {})
	if not cv.is_empty():
		var res: float = cv.res
		var row := int(p.y / res)
		var col := int(p.x / res)
		for run in cv.get("closed", cv.runs):
			if int(run[0]) == row and col >= int(run[1]) and col <= int(run[2]):
				return true
	var rs: Array = spec.get("ramps", [])
	for i in mini(rs.size(), t.ramps.size()):
		if not rs[i].get("floor_sides", false):
			continue
		var r: Table.Ramp = t.ramps[i]
		for k in r.pts.size() - 1:
			if r.pts[k].z >= Table.BALL_R * 2.0 + 1.2 or r.cum[k] < 4.0:
				continue
			var a := Vector2(r.pts[k].x, r.pts[k].y)
			var c := Vector2(r.pts[k + 1].x, r.pts[k + 1].y)
			if Geometry2D.get_closest_point_to_segment(p, a, c).distance_to(p) < r.half_at(r.cum[k]) + 0.3:
				return true
	return false


## G2 on the mezzanine: a ball let go anywhere on its floor must reach one of its flippers or
## leave it (down the stairs).
static func deck_rest_points(spec: Dictionary, step: float) -> Array:
	var bad := []
	var t := Table.new(spec)
	var r := Rect2(t.deck_poly[0], Vector2.ZERO)
	for q in t.deck_poly:
		r = r.expand(q)
	var y := r.position.y + step * 0.5
	while y < r.end.y:
		var x := r.position.x + step * 0.5
		while x < r.end.x:
			var p := Vector2(x, y)
			x += step
			if not Geometry2D.is_point_in_polygon(p, t.deck_poly) or _deck_solid(t, p):
				continue
			var sim := Sim.new(1, spec)
			sim.start_game()
			var b: Sim.Ball = sim.balls[0]
			b.p = p
			b.v = Vector2.ZERO
			b.layer = Table.DECK
			b.z = t.deck_z
			var ok := true
			for i in int(6.0 / Sim.SPEED * Sim.HZ):
				sim.step()
				if b.layer != Table.DECK or b.state != "play" or not (b in sim.balls):
					break
				var cradled := false
				for f in sim.flippers:
					if f.layer == Table.DECK and b.p.distance_to(f.pivot) < f.len + 2.0 and b.p.y < f.pivot.y + 2.5:
						cradled = true
				if cradled:
					break
				var searched := false
				for e in sim.events:
					searched = searched or e[0] == "search"
				if b.still > 2.5 or searched:
					ok = false
					break
			if not ok:
				bad.append([p.x, p.y, b.p.x, b.p.y])
		y += step
	return bad


static func _deck_solid(t: Table, p: Vector2) -> bool:
	for s in t.segs:
		if s.layer != Table.DECK and s.layer >= 0:
			continue
		var ab := s.b - s.a
		var tt := clampf((p - s.a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if p.distance_to(s.a + ab * tt) < s.r + Table.BALL_R + 0.1:
			return true
	for c in t.circles:
		if (c.layer == Table.DECK or c.layer < 0) and p.distance_to(c.c) < c.r + Table.BALL_R + 0.1:
			return true
	for poly in t.deck.get("solid", []):
		var pp := PackedVector2Array()
		for q in poly:
			pp.append(Board.v2(q))
		if Geometry2D.is_point_in_polygon(p, pp):
			return true
	return false


static func _inside_solid(t: Table, p: Vector2) -> bool:
	for s in t.segs:
		if s.layer > 0:
			continue
		var ab := s.b - s.a
		var tt := clampf((p - s.a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if p.distance_to(s.a + ab * tt) < s.r + Table.BALL_R + 0.1:
			return true
	for c in t.circles:
		if c.layer <= 0 and p.distance_to(c.c) < c.r + Table.BALL_R + 0.1:
			return true
	# under the mezzanine
	if not t.deck_poly.is_empty() and Geometry2D.is_point_in_polygon(p, t.deck_poly):
		return true
	# inside a loop's closed-off middle
	for lp in t.spec.get("loops", []):
		if lp.has("solid"):
			var poly := PackedVector2Array()
			for q in lp.solid:
				poly.append(Board.v2(q))
			if Geometry2D.is_point_in_polygon(p, poly):
				return true
	# inside a closed stage wall (a panel, a crate block) standing in the stage being checked
	var st := int(t.spec.get("start_stage", 1))
	for w in t.spec.get("walls", []):
		var pts: Array = w.pts
		var on: Array = w.get("stage", [1, 99])
		if pts.size() > 3 and Board.v2(pts[0]) == Board.v2(pts[-1]) and st >= on[0] and st <= on[1]:
			var poly := PackedVector2Array()
			for q in pts:
				poly.append(Board.v2(q))
			if Geometry2D.is_point_in_polygon(p, poly):
				return true
	return false


## G4: launches across the plunger range reach the upper field.
static func launch_rate(spec: Dictionary) -> float:
	var good := 0
	# Guillaume, 2026-12-20 (CARREFOUR): a start lane may curve left and shoot across the board, low,
	# toward the upper left: that counts too once the ball crosses to the left half above the lane's top
	var top := float(spec.get("shooter_top", 999.0))
	for k in 20:
		var sim := Sim.new(1, spec)
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		b.v = Vector2(0, Sim.plunge_speed(0.45 + 0.55 * k / 19.0))
		for i in 240:
			sim.step()
			if b.layer == 0 and ((b.p.x < Table.PLAY_W - 1.0 and b.p.y > 76.0) or (b.p.x < Table.PLAY_W * 0.5 and b.p.y > top + 3.0)):
				good += 1
				break
	return good / 20.0


## The saucer's eject (doc: "at least 95% of ejected balls arrive controllable at the intended
## flipper"): tries kick directions and speeds, each with ±5% speed and ±2° jitter, and keeps the
## best. Returns [kick, rate].
static func scoop_eject(spec: Dictionary) -> Array:
	var best := [Vector2(0, -150), -1.0]
	for deg in range(-165, -14, 10):
		for speed in [100.0, 150.0, 200.0]:
			var good := 0
			for k in 6:
				var j := 1.0 + (k % 3 - 1) * 0.05
				var a := deg_to_rad(deg + (k / 3 * 2 - 1) * 2.0)
				var kick: Vector2 = Vector2(cos(a), sin(a)) * speed * j
				if _eject_ok(spec, kick):
					good += 1
			var rate := good / 6.0
			if rate > best[1] or (rate == best[1] and rate == 1.0 and absf(deg + 90.0) < absf(rad_to_deg(best[0].angle()) + 90.0)):
				best = [Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * speed, rate]
	return best


static func _eject_ok(spec: Dictionary, kick: Vector2) -> bool:
	var sim := Sim.new(1, spec)
	sim.start_game()
	sim.ball_save = 0.0
	var b: Sim.Ball = sim.balls[0]
	b.p = sim.table.scoop + kick.normalized() * 1.6
	b.v = kick
	for i in 240:
		sim.step()
		if not (b in sim.balls) or b.state != "play":
			return false
		for e in sim.events:
			if e[0] == "outlane" or e[0] == "drain":
				return false
		if _controllable(sim, b) and b.p.y < 28.0:
			return true
	return false


## G9 and a sanity check: the bot plays whole games; each must end (no endless loop, no ball
## held for ever) within 20 minutes. Returns [all ended, seconds per ball].
static func bot_games(spec: Dictionary, n: int) -> Array:
	var ended := true
	var secs := 0.0
	for g in n:
		var sim := Sim.new(200 + g, spec)
		var bot := Bot.new(200 + g)
		sim.step({"start": true})
		for i in int(20.0 * 60.0 * Sim.HZ):
			sim.step(bot.input(sim))
			if sim.state == "over":
				break
		ended = ended and sim.state == "over"
		secs += sim.t
	return [ended, secs / (n * Sim.BALLS_PER_GAME)]


# ---------------------------------------------------------------- the board as a Markov chain

## Timing error of a novice, an intermediate and an expert player, ms (doc: "Hit probability").
const SIGMA := {"novice": 30.0, "intermediate": 15.0, "expert": 7.0}
## Seconds a player spends with the ball under control before shooting (the roll in from the
## inlane, a cradle): added to every control state's dwell.
const CONTROL_DWELL := 1.5
const STATES := ["L", "C_L", "C_R", "W"]       # transient: launch, control left/right, wild
const SINKS := ["X_out", "X_ctr"]


## Wild balls (doc: "Wild outcomes"): balls let go across the mid and upper field with a random
## push, no flipping, until a flipper has them, they drain, or 8 s pass. Also how long each
## spends among the cups (the chaos share).
static func wild_runs(spec: Dictionary, n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var t := Table.new(spec)
	var cups := []
	for c in t.circles:
		if c.kind == "bumper":
			cups.append(c.c)
	var runs := []
	while runs.size() < n:
		var p := Vector2(rng.randf_range(6.0, 42.0), rng.randf_range(44.0, 104.0))
		if p.y > Table.ARC_C.y and p.distance_to(Table.ARC_C) > Table.ARC_R - 3.0:
			continue
		if _inside_solid(t, p):
			continue
		var a := rng.randf_range(0.0, TAU)
		runs.append(_follow(spec, p, Vector2(cos(a), sin(a)) * rng.randf_range(40.0, 200.0), cups, 8.0))
	return runs


## Follows one loose ball (no flipping) to its next state: [state, seconds, seconds among the
## cups, and for a centre drain whether it was unfair].
static func _follow(spec: Dictionary, p: Vector2, v: Vector2, cups: Array, limit: float) -> Array:
	var sim := Sim.new(1, spec)
	sim.start_game()
	sim.ball_save = 0.0
	sim.kickback = false
	sim.kickback_r = false
	var b: Sim.Ball = sim.balls[0]
	b.p = p
	b.v = v
	var nx := _next_state(sim, b, limit, cups, p.y > 36.0, false)
	return [nx.state, nx.secs, nx.cups, nx.unfair]


## Launches across the plunger's useful range, to their next state.
static func launch_runs(spec: Dictionary) -> Array:
	var runs := []
	for k in 10:
		var speed := Sim.plunge_speed(0.45 + 0.55 * k / 9.0)
		runs.append(_follow(spec, Vector2(Table.LANE_X, Table.PLUNGER_Y + Table.BALL_R + 0.01), Vector2(0, speed), [], 8.0))
	return runs


## The chain for one player (doc: "The board as a Markov chain"). From a control state the player
## aims at one of that flipper's shots, chosen uniformly; their flip lands around the shot's
## centre with a normal timing error of sigma ms, and the flips actually measured at those times
## say where the ball goes next and how long it takes. Returns ball time, drain mix, flipper
## balance, chaos share and each shot's hit probability and risk.
static func chain(sw: Dictionary, wild: Array, launch: Array, sigma: float) -> Dictionary:
	var Q := []
	var R := []
	var tau := []
	for s in STATES:
		Q.append([0.0, 0.0, 0.0, 0.0])
		R.append([0.0, 0.0])
		tau.append(0.0)
	var cups_per_wild := 0.0
	var shot_stats := {}
	# launch and wild: straight from their runs
	for pair in [[0, launch], [3, wild]]:
		var row: int = pair[0]
		var runs: Array = pair[1]
		for r in runs:
			_add(Q, R, row, r[0], 1.0 / runs.size())
			tau[row] += r[1] / runs.size()
			if row == 3:
				cups_per_wild += r[2] / runs.size()
	# control states: an aimed flip at each shot of that flipper
	for fi in 2:
		var row := 1 + fi
		var flips := []
		for f in sw.flips:
			if f.flipper == fi:
				flips.append(f)
		var aims := {}
		for k in sw.shots:
			var sh: Dictionary = sw.shots[k]
			if sh.flipper == fi and sh.total >= MIN_SHOT_MS:
				aims[k] = _aim(flips, sh.shot)
		if aims.is_empty():
			aims["none"] = flips[flips.size() / 2].t_ms
		for k in aims:
			var w := _weights(flips, aims[k], sigma)
			var hit := 0.0
			var risk := 0.0
			for j in flips.size():
				var f: Dictionary = flips[j]
				_add(Q, R, row, f.after, w[j] / aims.size())
				tau[row] += w[j] * f.secs / aims.size()
				if f.shot != "" and "%d/%s" % [fi, f.shot] == k:
					hit += w[j]
				if f.after.begins_with("X"):
					risk += w[j]
			shot_stats[k] = {"p_hit": hit, "risk": risk}
		tau[row] += CONTROL_DWELL
	# N = (I - Q)^-1: expected visits from each state
	var I_Q := []
	for i in 4:
		var r := []
		for j in 4:
			r.append((1.0 if i == j else 0.0) - Q[i][j])
		I_Q.append(r)
	var visits := _solve_row0(I_Q)       # visits to each state starting from the launch
	var t_ball := 0.0
	for i in 4:
		t_ball += visits[i] * tau[i]
	var out := 0.0
	var ctr := 0.0
	for i in 4:
		out += visits[i] * R[i][0]
		ctr += visits[i] * R[i][1]
	var ctl_l: float = visits[1] * tau[1]
	var ctl_r: float = visits[2] * tau[2]
	return {"t_ball": t_ball, "outlane_share": out / maxf(out + ctr, 1e-6),
		"left_share": ctl_l / maxf(ctl_l + ctl_r, 1e-6), "chaos_share": visits[3] * cups_per_wild / maxf(t_ball, 1e-6),
		"shots": shot_stats, "visits": visits}


static func _add(Q: Array, R: Array, row: int, state: String, p: float) -> void:
	var j := STATES.find(state)
	if j >= 0:
		Q[row][j] += p
	else:
		R[row][SINKS.find(state)] += p


## Where to aim at a shot: the middle of its longest run of flip times.
static func _aim(flips: Array, shot: String) -> float:
	var best := [0, 0]
	var start := -1
	for j in flips.size() + 1:
		var on: bool = j < flips.size() and flips[j].shot == shot
		if on and start < 0:
			start = j
		elif not on and start >= 0:
			if j - start > best[1] - best[0]:
				best = [start, j]
			start = -1
	return (flips[best[0]].t_ms + flips[maxi(best[1] - 1, 0)].t_ms) * 0.5


static func _weights(flips: Array, aim: float, sigma: float) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	var sum := 0.0
	for f in flips:
		var d: float = (f.t_ms - aim) / sigma
		var x := exp(-0.5 * d * d)
		w.append(x)
		sum += x
	for j in w.size():
		w[j] /= sum
	return w


## Row 0 of the inverse of a (here 4x4) matrix: solves x A = e0 by Gaussian elimination on A^T.
static func _solve_row0(A: Array) -> Array:
	var n := A.size()
	var M := []
	for i in n:
		var r := []
		for j in n:
			r.append(A[j][i])
		r.append(1.0 if i == 0 else 0.0)
		M.append(r)
	for c in n:
		var piv := c
		for r in range(c + 1, n):
			if absf(M[r][c]) > absf(M[piv][c]):
				piv = r
		var tmp = M[c]
		M[c] = M[piv]
		M[piv] = tmp
		if absf(M[c][c]) < 1e-9:
			return [INF, INF, INF, INF]
		for r in n:
			if r != c:
				var k: float = M[r][c] / M[c][c]
				for j in range(c, n + 1):
					M[r][j] -= k * M[c][j]
	var x := []
	for i in n:
		x.append(M[i][n] / M[i][i])
	return x



## Everything the chain gives for the doc's metrics 5-15 that need it, plus combos and the upper
## field's asymmetry.
static func markov(spec: Dictionary, sw: Dictionary) -> Dictionary:
	var wild := wild_runs(spec, 40)
	var launch := launch_runs(spec)
	var mk := {}
	for who in SIGMA:
		mk[who] = chain(sw, wild, launch, SIGMA[who])
	# unfair drains: centre drains that never came within a flipper's reach
	var drains := 0
	var unfair := 0
	for r in wild:
		if r[0].begins_with("X"):
			drains += 1
			if r.size() > 3 and r[3]:
				unfair += 1
	for f in sw.flips:
		if f.after.begins_with("X"):
			drains += 1
			if f.get("unfair", false):
				unfair += 1
	mk.unfair_share = float(unfair) / maxf(drains, 1)
	# combos: a flowing shot (phi >= 0.7) whose exit feeds a flipper, times that flipper's shots
	var per_flipper := [0, 0]
	for k in sw.shots:
		if sw.shots[k].total >= MIN_SHOT_MS:
			per_flipper[sw.shots[k].flipper] += 1
	var combos := 0
	for k in sw.shots:
		var sh: Dictionary = sw.shots[k]
		if sh.total < MIN_SHOT_MS or float(sh.get("control", 0)) / sh.n < 0.7:
			continue
		var to := [0, 0]
		for f in sw.flips:
			if f.flipper == sh.flipper and f.shot == sh.shot and f.after.begins_with("C_"):
				to[0 if f.after == "C_L" else 1] += 1
		combos += per_flipper[0 if to[0] >= to[1] else 1]
	mk.combos = combos
	mk.asymmetry = asymmetry(spec)
	return mk


## Metric 14: 1 minus how much of the upper field (y > 76) is mirrored by a like element.
static func asymmetry(spec: Dictionary) -> float:
	var items := []
	for b in spec.get("bumpers", []):
		items.append(["bumper", Vector2(b[0], b[1])])
	for k in ["banks", "standups"]:
		for t in spec.get(k, []):
			items.append([k, Board.v2(t.c)])
	for r in spec.get("ramps", []):
		items.append(["ramp", Board.v2(r.mouth)])
	if spec.has("scoop"):
		items.append(["scoop", Board.v2(spec.scoop.p)])
	for o in spec.get("orbits", []):
		items.append(["orbit", Vector2(o.guide_x, o.y0)])
	var upper := 0
	var mirrored := 0
	for a in items:
		if a[1].y < 76.0 and a[0] != "orbit":
			continue
		upper += 1
		for b in items:
			if b[0] == a[0] and Table.mirror(a[1]).distance_to(b[1]) < 4.0:
				mirrored += 1
				break
	return 1.0 - float(mirrored) / maxf(upper, 1)
