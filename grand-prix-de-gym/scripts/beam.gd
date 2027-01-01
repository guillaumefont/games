class_name BeamEvent
extends GymEvent
## Poutre: the gymnast walks along the beam on her own and each figure is drawn on its marked spot;
## the dismount comes at the end, over the mat. The walk is only as long as the figures need
## (FIRST + GAP per figure): a short routine is one pass that starts close to the first figure; when
## that is longer than the beam she goes there and back in three shorter passes, and at each end the
## player draws a U for her half-turn (if not, she turns by herself, a little late).
## Guillaume, 2026-12-01: the beam was too long.
## In music: every spot is reached on a beat (`_plan`), and she walks a little faster or slower to be
## there on time.
## (No balance to keep: Constance, 2026-11-28. Passes only for long routines and the half-turn
## gesture: Guillaume, 2026-11-30.)

const X0 := 110.0
const X1 := 690.0
const BEAM_Y := 236.0
const ZONE_HALF := 30.0
const END := 664.0                  ## where she turns, and where the dismount spot is
const MIN_START := X0 + 20.0
const LONG_PASSES := 3              ## odd: the last pass ends at the right-hand end, over the mat
const FIRST := 80.0                 ## walked before the first figure
const GAP := 150.0                  ## between figures (and from the last one to the dismount)
const MARGIN := 60.0                ## no figure this close to a turn
const LAND_X := 760.0
const TURN_TIME := 0.5
const INTRO := 3                    ## beats before the first figure

var s := 0.0                        ## distance walked along the passes
var x := 0.0
var speed := 100.0
var anim: Dictionary = {}
var passes := 1
var start := MIN_START
var waiting := -1.0                 ## >= 0: stopped at the end of a pass, waiting for the half-turn

## How long each figure lasts (s) and how far it carries her along the beam.
const DUR := {"tuckjump": 0.55, "stag": 0.65, "cat": 0.65, "wheel": 0.6, "flip": 0.6, "spin": 0.6}
const MOVE := {"stag": 45.0, "cat": 25.0, "wheel": 40.0, "flip": 40.0}
const DISMOUNT_DUR := {"tuck": 1.0, "pike": 1.0, "layout": 1.05, "twist": 1.1, "double": 1.25}


static func is_dismount(key: String) -> bool:
	return key.begins_with("sortie")


func _init(level: int, difficulty: int) -> void:
	kind = "beam"
	lv = level
	diff = difficulty
	phase = "walk"
	d_score = 0.8
	best_d = Rules.max_d(kind, lv)
	speed = (110.0 - lv * 2.0) * spd()
	var keys: Array = Rules.BEAM_LEVELS[lv]
	var n := keys.size() - 1
	var need := FIRST + n * GAP
	passes = 1 if need <= END - MIN_START else LONG_PASSES
	start = maxf(MIN_START, END - need / passes)
	x = start
	var total := path_len()
	for i in keys.size():
		var c := card(Rules.BEAM_EL[keys[i]])
		c.key = keys[i]
		if is_dismount(keys[i]):
			c.s = total
		else:
			c.s = _away_from_turns(FIRST + i * (total - FIRST) / n)
		cards.append(c)
	for k in range(1, passes):
		var t := card(Rules.BEAM_EL.demitour)
		t.key = "demitour"
		t.s = k * pass_len()
		cards.append(t)
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	for c: Dictionary in cards:
		c.at = x_at(c.s)
	beat = 55.0 / speed
	_plan()


## Puts every figure on a beat: as many beats after the previous one as her usual walk takes, with
## enough time to finish the figure before.
func _plan() -> void:
	var at := INTRO
	for i in cards.size():
		var c := cards[i]
		if i > 0:
			var before := cards[i - 1]
			var busy: float = TURN_TIME if before.key == "demitour" else DUR.get(before.anim, 0.6)
			if Gestures.is_shape(before.dir):
				busy += 0.3          # it takes a moment to draw
			var walk: float = (c.s - before.s - MOVE.get(before.anim, 0.0)) / speed
			at += maxi(ceili((busy + window() + 0.1) / beat), roundi((busy + walk) / beat))
		c.time = at * beat


func pass_len() -> float:
	return END - start


func path_len() -> float:
	return passes * pass_len()


## Moves a spot out of the turning zone at the ends of a pass.
func _away_from_turns(d: float) -> float:
	var pl := pass_len()
	for k in range(1, passes):
		var b := k * pl
		if absf(d - b) < MARGIN:
			return b - MARGIN if d < b else b + MARGIN
	return d


func x_at(d: float) -> float:
	var pl := pass_len()
	var p := clampi(floori(d / pl), 0, passes - 1)
	var f := d - p * pl
	return start + f if p % 2 == 0 else END - f


## +1 walking right, -1 walking left.
func dir_at(d: float) -> int:
	var p := clampi(floori(minf(d, path_len() - 0.001) / pass_len()), 0, passes - 1)
	return 1 if p % 2 == 0 else -1


func zone_half(cd: Dictionary) -> float:
	return ZONE_HALF * tm() + (22.0 if is_dismount(cd.key) else 0.0)


## The current figure can be done now: its spot is green.
func on_mark(cd: Dictionary) -> bool:
	return phase == "walk" and is_same(cd, current()) and near_beat()


func timing_ok() -> bool:
	return phase == "walk" and anim.is_empty() and near_beat()


func air_k() -> float:
	if anim.is_empty() or anim.type not in ["tuckjump", "stag", "cat", "flip", "dismount"]:
		return -1.0
	return clampf(anim.t / anim.dur, 0.0, 1.0)


func can_arm() -> bool:
	return phase == "walk"


func perfect_now() -> bool:
	return anim.is_empty() and super.perfect_now()


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase != "walk" or not anim.is_empty():
		return
	if dir != cd.dir:
		wrong(cd)
		return
	if not on_mark(cd) and not stroke_in:
		wrong(cd, "Pas au bon moment")
		return
	var perfect := judge()
	cd.done = true
	idx += 1
	stroke_in = false
	d_score += float(cd.val)
	if cd.key == "demitour":
		cheer("Demi-tour", perfect)
		if waiting >= 0.0:
			_turn(true)
		return
	cheer(cd.name, perfect)
	_start_move(cd)


## Starts a figure or a dismount where she is (a card: an entry of Rules.BEAM_EL with its key).
func _start_move(cd: Dictionary) -> void:
	var style: String = cd.get("style", "")
	var dur: float = to_beat(DISMOUNT_DUR.get(style, 1.0)) if cd.anim == "dismount" else DUR.get(cd.anim, 0.6)
	anim = {"type": cd.anim, "t": 0.0, "dur": dur, "x0": x, "dir": dir_at(s), "plain": false, "key": cd.key, "style": style}


## Starts the half-turn at the end of the pass she is on (styled when the player drew it).
func _turn(styled: bool) -> void:
	waiting = -1.0
	var b := roundf(s / pass_len()) * pass_len()
	s = b
	x = x_at(b)
	anim = {"type": "pivot" if styled else "turn", "t": 0.0, "dur": TURN_TIME, "x0": x, "dir": dir_at(b - 1.0)}


func _step(dt: float) -> void:
	if phase != "walk":
		return
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			if MOVE.has(anim.type):
				s += float(MOVE[anim.type])
				x = x_at(s)
			var was: String = anim.type
			anim = {}
			if was == "dismount":
				phase = "landed"
				say("Réception !", Rules.GOOD)
				finish(1.3)
		return
	if waiting >= 0.0:
		waiting += dt
		var cd := current()
		if clock > cd.time + window() and not stroke_in:
			streak = 0
			cd.done = true
			cd.missed = true
			idx += 1
			penalty(0.1, "Demi-tour en retard")
			say("Demi-tour !", Rules.BAD)
			_turn(false)
		return
	var before := s
	s += _stride(dt)
	# reached the end of a pass: turn round at once if the U was drawn, else stop and wait for it
	var pl := pass_len()
	for k in range(1, passes):
		var b := k * pl
		if before < b and s >= b - 0.001:
			s = b
			x = x_at(s)
			var cd := current()
			if not cd.is_empty() and cd.key == "demitour" and not cd.done:
				waiting = 0.0
			else:
				_turn(true)
			return
	x = x_at(s)
	var cd := current()
	if not cd.is_empty() and cd.key != "demitour" and not is_dismount(cd.key) and clock > cd.time + window() and not stroke_in:
		cd.done = true
		cd.missed = true
		idx += 1
		streak = 0
		penalty(0.3, cd.name + " oublié")
		say("Oublié !", Rules.BAD)
		sound("bad")
	if s >= path_len() - 0.001:
		s = path_len()
		x = x_at(s)
		var last := current()
		if not last.is_empty():
			if clock <= last.time + window() or stroke_in:
				return                  # at the end, ready: the dismount's beat is now
			streak = 0
			last.done = true
			last.missed = true
			idx += 1
		penalty(0.5, "Pas de sortie")
		anim = {"type": "dismount", "t": 0.0, "dur": 0.8, "x0": x, "dir": 1, "plain": true}


## How far she walks in this step: just what it takes to be on the next spot on its beat.
func _stride(dt: float) -> float:
	var cd := current()
	if cd.is_empty():
		return speed * dt
	var left: float = cd.s - s
	var rem: float = cd.time - clock
	if rem > 0.0:
		return clampf(left * dt / (rem + dt), 0.0, 3.0 * speed * dt)
	return minf(left, 3.0 * speed * dt) if left > 0.0 else speed * dt


## Facing: 0 looking right, PI looking left.
static func yaw_for(dir: int) -> float:
	return 0.0 if dir > 0 else PI


func pose() -> Dictionary:
	if not anim.is_empty():
		var k := clampf(anim.t / anim.dur, 0.0, 1.0)
		var x0: float = anim.x0
		var d: int = anim.dir
		var yaw := yaw_for(d)
		var top := BEAM_Y - 39.0
		match anim.type:
			"turn":
				return {"type": "feet", "x": x0, "y": BEAM_Y, "arms": "side", "yaw": lerpf(yaw_for(d), yaw_for(-d), k)}
			"pivot":
				# the drawn half-turn: up on her toes, arms in a crown, a quick spin
				var e := k * k * (3.0 - 2.0 * k)
				return {"type": "feet", "x": x0, "y": BEAM_Y, "crown": true, "yaw": lerpf(yaw_for(d), yaw_for(-d), e)}
			"tuckjump":
				# saut groupé: straight up, knees pulled to the chest at the top, arms high
				var g := clampf(sin(k * PI) * 1.4, 0.0, 1.0)
				return {"type": "center", "x": x0, "y": top - 150.0 * k * (1.0 - k), "a": 0.0, "group": g, "yaw": yaw}
			"stag":
				# saut de biche: a long leap forward, front knee bent (foot under it), back leg
				# straight behind, one arm up and one to the side
				return {"type": "center", "x": x0 + MOVE.stag * k * d, "y": top - 170.0 * k * (1.0 - k), "a": 0.0,
					"stag": clampf(sin(k * PI) * 1.3, 0.0, 1.0), "yaw": yaw}
			"cat":
				# saut de chat: one knee then the other comes up in front, arms raised in front
				var c0 := clampf(sin(clampf((k - 0.05) / 0.55, 0.0, 1.0) * PI) * 1.2, 0.0, 1.0)
				var c1 := clampf(sin(clampf((k - 0.35) / 0.55, 0.0, 1.0) * PI) * 1.2, 0.0, 1.0)
				return {"type": "center", "x": x0 + MOVE.cat * k * d, "y": top - 140.0 * k * (1.0 - k), "a": 0.0,
					"cat": [c0, c1], "yaw": yaw}
			"wheel":
				return {"type": "center", "x": x0 + 40.0 * k * d, "y": top - 40.0 * k * (1.0 - k), "a": TAU * k * d, "straddle": true, "yaw": 0.0}
			"spin":
				# full turn up on one foot, the other foot at the knee (passé), arms in a crown
				return {"type": "center", "x": x0, "y": top, "a": 0.0, "twist": k, "crown": true, "passe": true, "yaw": yaw}
			"flip":
				return {"type": "center", "x": x0 + 40.0 * k * d, "y": top - 220.0 * k * (1.0 - k), "a": -TAU * k * d, "tuck": true, "yaw": 0.0}
			"dismount":
				return _dismount_pose(k, x0, top, anim.get("style", ""), anim.plain)
		return {}
	if phase != "walk":
		return {"type": "center", "x": LAND_X, "y": Rules.GROUND - 12.0 - 39.0, "a": 0.0, "salute": true}
	return {"type": "feet", "x": x, "y": BEAM_Y, "walk": waiting < 0.0 and s < path_len(), "arms": "side", "yaw": yaw_for(dir_at(s))}


## The dismounts: off the end of the beam onto the mat, each with its own shape in the air.
## k: 0 -> 1 through the dismount. A plain one (no gesture drawn) is just a jump down.
func _dismount_pose(k: float, x0: float, top: float, style: String, plain: bool) -> Dictionary:
	var land_y := Rules.GROUND - 12.0 - 39.0
	var high := {"tuck": 280.0, "pike": 300.0, "layout": 320.0, "twist": 330.0, "double": 400.0}.get(style, 280.0) as float
	if plain:
		high = 200.0
	var p := {"type": "center", "x": lerpf(x0, LAND_X, k), "y": lerpf(top, land_y, k) - high * k * (1.0 - k), "a": 0.0}
	if plain:
		return p
	# the turns happen between take-off and landing (u: 0 -> 1), feet first at both ends
	var u := clampf((k - 0.08) / 0.82, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var air := k > 0.12 and k < 0.88
	match style:
		"pike":
			p.merge({"a": TAU * e, "pike": air}, true)
		"layout":
			p.merge({"a": TAU * e, "arch": air and u < 0.45}, true)
		"twist":
			p.merge({"a": TAU * e, "twist": e, "cross": air}, true)
		"double":
			p.merge({"a": 2.0 * TAU * e, "tuck": air}, true)
		_:
			p.merge({"a": TAU * e, "tuck": air}, true)
	return p
