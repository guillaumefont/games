class_name BarsEvent
extends GymEvent
## Barres asymétriques, in music: the gymnast circles the bar a quarter turn per beat, and each move
## is a gesture made on its beat, when her body passes the middle of the green arc. Most moves have
## three spots per turn (in front, up top, behind) and come LEAD beats after the previous one.
## MAX_MISSES late passes in a row: a fall.

const LOW := Vector2(330.0, 236.0)
const HIGH := Vector2(468.0, 150.0)
const LAND_X := 650.0
const MAX_MISSES := 4
const QUARTER := PI / 2.0
const LEAD := 2                     ## beats between two moves, at least
const INTRO := 3                    ## beats before the first one

var bar := "low"
var theta := 0.0            ## body angle around the bar, 0 = hanging straight down
var omega := 2.5
var misses := 0
var anim: Dictionary = {}
var fly: Dictionary = {}


func _init(level: int, difficulty: int) -> void:
	kind = "bars"
	lv = level
	diff = difficulty
	phase = "swing"
	d_score = 1.0
	best_d = Rules.max_d(kind, lv)
	omega = (2.8 - lv * 0.04) * spd()
	beat = QUARTER / omega
	for k: String in Rules.BARS_LEVELS[lv]:
		var c := card(Rules.MOVES[k])
		c.key = k
		cards.append(c)
	_aim(INTRO)


## Puts the current move on the first beat, at least `from`, where her body is in one of its spots
## (and the one after it too, so its card can already be shown).
func _aim(from: int) -> void:
	for i in range(idx, mini(idx + 2, cards.size())):
		var cd := cards[i]
		var at := from
		while not _spot_at(at, cd.zone):
			at += 1
		cd.time = at * beat
		cd.zone_a = fposmod(at * QUARTER, TAU)
		from = at + LEAD


static func _spot_at(at: int, zone: String) -> bool:
	for a: float in Rules.ZONES[zone]:
		if Rules.ang_diff(at * QUARTER, a) < 0.01:
			return true
	return false


func zone_angle() -> float:
	return float(current().get("zone_a", PI))


func bar_pos() -> Vector2:
	return LOW if bar == "low" else HIGH


## Half the green arc (radians): what she turns during the time window.
func zone_tol() -> float:
	return window() * omega


func in_zone() -> bool:
	return phase == "swing" and near_beat()


func timing_ok() -> bool:
	return in_zone()


func air_k() -> float:
	return clampf(fly.t / fly.dur, 0.0, 1.0) if phase in ["fly", "dismount"] else -1.0


func can_arm() -> bool:
	return phase in ["swing", "fly"]


func perfect_now() -> bool:
	return phase == "swing" and super.perfect_now()


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase != "swing":
		return
	if dir != cd.dir:
		wrong(cd)
		return
	if not in_zone() and not stroke_in:
		wrong(cd, "Pas au bon moment")
		return
	var perfect := judge()
	var at := roundi(float(cd.time) / beat)
	cd.done = true
	idx += 1
	d_score += float(cd.val)
	misses = 0
	stroke_in = false
	cheer(cd.name, perfect)
	_start_move(cd.key)
	# a shape that took long to draw: not before she can be seen coming round
	_aim(maxi(at + LEAD, ceili((clock + window()) / beat)))


## Starts a move of Rules.MOVES from where she is on the circle.
func _start_move(key: String) -> void:
	match key:
		"soleil":
			anim = {"type": "glow", "t": 0.0, "dur": 0.5}
		"pirouette":
			anim = {"type": "vrille", "t": 0.0, "dur": 0.5}
		"tour":
			anim = {"type": "glow", "t": 0.0, "dur": 0.5}
		"lacher":
			phase = "fly"
			fly = {"t": 0.0, "dur": to_beat(0.55), "from": bar_pos()}
		"sortie", "sortieV":
			var h := bar_pos()
			var a0 := theta
			phase = "dismount"
			fly = {"t": 0.0, "dur": to_beat(1.0), "cx": h.x + 39.0 * sin(theta), "cy": h.y + 39.0 * cos(theta),
				"a0": a0, "a1": ceilf(a0 / TAU) * TAU + TAU, "twist": key == "sortieV"}


func _step(dt: float) -> void:
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			anim = {}
	match phase:
		"swing", "fly":
			theta = clock * omega
			var cd := current()
			if phase == "swing" and not cd.is_empty() and clock > cd.time + window() and not stroke_in:
				misses += 1
				streak = 0
				penalty(0.2, "Hésitation")
				say("Trop tard ! Au prochain passage…", Rules.BAD)
				sound("bad")
				_aim(roundi(float(cd.time) / beat) + LEAD)
				if misses >= MAX_MISSES:
					fell = true
					penalty(1.0, "Chute")
					phase = "falling"
					finish(1.5)
					phase = "done"
			if phase == "fly":
				fly.t += dt
				if fly.t >= fly.dur:
					phase = "swing"
					bar = "high"
					fly = {}
		"dismount":
			fly.t += dt
			if fly.t >= fly.dur:
				phase = "landed"
				say("Réception !", Rules.GOOD)
				finish(1.3)


func pose() -> Dictionary:
	if phase == "swing":
		var h := bar_pos()
		var tw := 0.0
		if not anim.is_empty() and anim.type == "vrille":
			tw = anim.t / anim.dur
		return {"type": "hands", "x": h.x, "y": h.y, "a": -theta, "twist": tw}
	if phase == "fly":
		var k: float = fly.t / fly.dur
		return {"type": "hands", "x": lerpf(fly.from.x, HIGH.x, k), "y": lerpf(fly.from.y, HIGH.y, k) - sin(k * PI) * 45.0, "a": -theta}
	if not fell and not fly.is_empty():
		var k := clampf(fly.t / fly.dur, 0.0, 1.0)
		return {"type": "center", "x": lerpf(fly.cx, LAND_X, k),
			"y": lerpf(fly.cy, Rules.GROUND - 12.0 - 39.0, k) - sin(k * PI) * 90.0,
			"a": -lerpf(fly.a0, fly.a1, k), "tuck": k > 0.15 and k < 0.85 and not fly.twist,
			"twist": clampf((k - 0.15) / 0.7, 0.0, 1.0) * 2.0 if fly.twist else 0.0, "cross": fly.twist and k > 0.15 and k < 0.85,
			"salute": k >= 1.0}
	if fell:
		return {"type": "ragdoll"}
	var h2 := bar_pos()
	return {"type": "hands", "x": h2.x, "y": h2.y, "a": -theta}
