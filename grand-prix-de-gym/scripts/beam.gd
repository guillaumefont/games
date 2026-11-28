class_name BeamEvent
extends GymEvent
## Poutre: the gymnast walks along the beam on her own; swipe each figure while she is on its
## marked spot, then the dismount at the end. (No balance to keep: Constance asked, 2026-11-28.)

const X0 := 110.0
const X1 := 690.0
const BEAM_Y := 236.0
const ZONE_HALF := 30.0
const DISMOUNT_AT := 664.0
const LAND_X := 760.0

var x := X0 + 20.0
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
	for i in keys.size():
		var c := card(Rules.BEAM_EL[keys[i]])
		c.key = keys[i]
		c.at = DISMOUNT_AT if keys[i] == "sortie" else 230.0 + (i + 0.5) * (390.0 / n)
		cards.append(c)


func zone_half(cd: Dictionary) -> float:
	return ZONE_HALF * tm() + (22.0 if cd.key == "sortie" else 0.0)


func on_mark(cd: Dictionary) -> bool:
	return absf(x - cd.at) <= zone_half(cd)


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
	anim = {"type": cd.anim, "t": 0.0, "dur": dur, "x0": x, "plain": false}


func _step(dt: float) -> void:
	if phase != "walk":
		return
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			if anim.type in ["wheel", "flip"]:
				x = anim.x0 + 40.0
			var was: String = anim.type
			anim = {}
			if was == "dismount":
				phase = "landed"
				say("Réception !", Rules.GOOD)
				finish(1.3)
		return
	x += speed * dt
	var cd := current()
	if not cd.is_empty() and cd.key != "sortie" and x > cd.at + ZONE_HALF * tm():
		cd.done = true
		cd.missed = true
		idx += 1
		penalty(0.3, cd.name + " oublié")
		say("Oublié !", Rules.BAD)
		sound("bad")
	if x >= X1 - 6.0:
		x = X1 - 6.0
		var s := current()
		if not s.is_empty():
			s.done = true
			s.missed = true
			idx += 1
		penalty(0.5, "Pas de sortie")
		anim = {"type": "dismount", "t": 0.0, "dur": 0.8, "x0": x, "plain": true}


func pose() -> Dictionary:
	if not anim.is_empty():
		var k := clampf(anim.t / anim.dur, 0.0, 1.0)
		var x0: float = anim.x0
		var top := BEAM_Y - 39.0
		match anim.type:
			"jump":
				return {"type": "center", "x": x0 + 10.0 * k, "y": top - 180.0 * k * (1.0 - k), "a": 0.0, "split": sin(k * PI)}
			"wheel":
				return {"type": "center", "x": x0 + 40.0 * k, "y": top - 40.0 * k * (1.0 - k), "a": TAU * k, "straddle": true}
			"spin":
				return {"type": "center", "x": x0, "y": top, "a": 0.0, "twist": k, "crown": true}
			"flip":
				return {"type": "center", "x": x0 + 40.0 * k, "y": top - 220.0 * k * (1.0 - k), "a": -TAU * k, "tuck": true}
			_:
				var plain: bool = anim.plain
				return {"type": "center", "x": lerpf(x0, LAND_X, k),
					"y": lerpf(top, Rules.GROUND - 12.0 - 39.0, k) - 280.0 * k * (1.0 - k),
					"a": 0.0 if plain else TAU * k, "tuck": not plain and k > 0.15 and k < 0.85}
	if phase != "walk":
		return {"type": "center", "x": LAND_X, "y": Rules.GROUND - 12.0 - 39.0, "a": 0.0, "salute": true}
	return {"type": "feet", "x": x, "y": BEAM_Y, "walk": true, "arms": "side"}
