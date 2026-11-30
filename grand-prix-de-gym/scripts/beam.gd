class_name BeamEvent
extends GymEvent
## Poutre: the gymnast walks along the beam on her own, there and back (three passes, turning at
## each end), and each figure is swiped on its marked spot; the dismount comes at the end of the
## last pass. (No balance to keep: Constance asked, 2026-11-28. Back and forth: Guillaume, 2026-11-29.)

const X0 := 110.0
const X1 := 690.0
const BEAM_Y := 236.0
const ZONE_HALF := 30.0
const START := X0 + 20.0
const END := 664.0                  ## where she turns, and where the dismount spot is
const PASSES := 3                   ## odd: the last pass ends at the right-hand end, over the mat
const MARGIN := 60.0                ## no figure this close to a turn
const LAND_X := 760.0
const TURN_TIME := 0.45

var s := 0.0                        ## distance walked along the passes
var x := START
var speed := 100.0
var anim: Dictionary = {}


func _init(level: int, difficulty: int) -> void:
	kind = "beam"
	lv = level
	diff = difficulty
	phase = "walk"
	d_score = 0.8
	best_d = Rules.max_d(kind, lv)
	speed = (100.0 - lv * 2.0) * spd()
	var keys: Array = Rules.BEAM_LEVELS[lv]
	var n := keys.size() - 1
	var total := path_len()
	for i in keys.size():
		var c := card(Rules.BEAM_EL[keys[i]])
		c.key = keys[i]
		if keys[i] == "sortie":
			c.s = total
		else:
			c.s = _away_from_turns(MARGIN + (i + 0.5) * (total - 2.0 * MARGIN) / n)
		c.at = x_at(c.s)
		cards.append(c)


static func pass_len() -> float:
	return END - START


static func path_len() -> float:
	return PASSES * pass_len()


## Moves a spot out of the turning zone at the ends of a pass.
static func _away_from_turns(d: float) -> float:
	var pl := pass_len()
	for k in range(1, PASSES):
		var b := k * pl
		if absf(d - b) < MARGIN:
			return b - MARGIN if d < b else b + MARGIN
	return d


static func x_at(d: float) -> float:
	var pl := pass_len()
	var p := clampi(floori(d / pl), 0, PASSES - 1)
	var f := d - p * pl
	return START + f if p % 2 == 0 else END - f


## +1 walking right, -1 walking left.
static func dir_at(d: float) -> int:
	var p := clampi(floori(minf(d, path_len() - 0.001) / pass_len()), 0, PASSES - 1)
	return 1 if p % 2 == 0 else -1


func zone_half(cd: Dictionary) -> float:
	return ZONE_HALF * tm() + (22.0 if cd.key == "sortie" else 0.0)


func on_mark(cd: Dictionary) -> bool:
	return absf(s - cd.s) <= zone_half(cd)


## True while a gesture is due right now (the game slows time down a little).
func in_window() -> bool:
	var cd := current()
	return phase == "walk" and anim.is_empty() and not cd.is_empty() and on_mark(cd)


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase != "walk" or not anim.is_empty():
		return
	if dir != cd.dir:
		wrong(cd)
		return
	if not on_mark(cd):
		wrong(cd, "Pas au bon endroit")
		return
	cd.done = true
	idx += 1
	d_score += float(cd.val)
	good(cd.name + " !")
	var dur := 1.0 if cd.anim == "dismount" else (0.5 if cd.anim == "jump" else 0.6)
	anim = {"type": cd.anim, "t": 0.0, "dur": dur, "x0": x, "dir": dir_at(s), "plain": false}


func _step(dt: float) -> void:
	if phase != "walk":
		return
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			if anim.type in ["wheel", "flip"]:
				s += 40.0
				x = x_at(s)
			var was: String = anim.type
			anim = {}
			if was == "dismount":
				phase = "landed"
				say("Réception !", Rules.GOOD)
				finish(1.3)
		return
	var before := s
	s += speed * dt
	# reached the end of a pass: stop and turn round
	var pl := pass_len()
	for k in range(1, PASSES):
		var b := k * pl
		if before < b and s >= b:
			s = b
			anim = {"type": "turn", "t": 0.0, "dur": TURN_TIME, "x0": x_at(b), "dir": dir_at(b - 1.0)}
	x = x_at(s)
	var cd := current()
	if not cd.is_empty() and cd.key != "sortie" and s > cd.s + ZONE_HALF * tm():
		cd.done = true
		cd.missed = true
		idx += 1
		penalty(0.3, cd.name + " oublié")
		say("Oublié !", Rules.BAD)
		sound("bad")
	if s >= path_len():
		s = path_len()
		x = x_at(s)
		var last := current()
		if not last.is_empty():
			last.done = true
			last.missed = true
			idx += 1
		penalty(0.5, "Pas de sortie")
		anim = {"type": "dismount", "t": 0.0, "dur": 0.8, "x0": x, "dir": 1, "plain": true}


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
			"jump":
				return {"type": "center", "x": x0 + 10.0 * k * d, "y": top - 180.0 * k * (1.0 - k), "a": 0.0, "split": sin(k * PI), "yaw": yaw}
			"wheel":
				return {"type": "center", "x": x0 + 40.0 * k * d, "y": top - 40.0 * k * (1.0 - k), "a": TAU * k * d, "straddle": true, "yaw": 0.0}
			"spin":
				return {"type": "center", "x": x0, "y": top, "a": 0.0, "twist": k, "crown": true, "yaw": yaw}
			"flip":
				return {"type": "center", "x": x0 + 40.0 * k * d, "y": top - 220.0 * k * (1.0 - k), "a": -TAU * k * d, "tuck": true, "yaw": 0.0}
			_:
				var plain: bool = anim.plain
				return {"type": "center", "x": lerpf(x0, LAND_X, k),
					"y": lerpf(top, Rules.GROUND - 12.0 - 39.0, k) - 280.0 * k * (1.0 - k),
					"a": 0.0 if plain else TAU * k, "tuck": not plain and k > 0.15 and k < 0.85}
	if phase != "walk":
		return {"type": "center", "x": LAND_X, "y": Rules.GROUND - 12.0 - 39.0, "a": 0.0, "salute": true}
	return {"type": "feet", "x": x, "y": BEAM_Y, "walk": true, "arms": "side", "yaw": yaw_for(dir_at(s))}
