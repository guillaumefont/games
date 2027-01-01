class_name BarsEvent
extends GymEvent
## Barres asymétriques: the gymnast circles the bar; each move is a gesture made while her body
## passes through the move's zone. Most moves have three zones per turn (in front, up top, behind),
## and the next zone is the first one far enough ahead, so the gestures follow each other quickly.
## MAX_MISSES late passes in a row: a fall.

const LOW := Vector2(330.0, 236.0)
const HIGH := Vector2(468.0, 150.0)
const LAND_X := 650.0
const MAX_MISSES := 4

var bar := "low"
var theta := 0.3            ## body angle around the bar, 0 = hanging straight down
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
	for k: String in Rules.BARS_LEVELS[lv]:
		var c := card(Rules.MOVES[k])
		c.key = k
		cards.append(c)
	_aim()


## Picks the zone of the current move: the first of its spots far enough ahead to see it come.
func _aim() -> void:
	var cd := current()
	if cd.is_empty():
		return
	var lead := zone_tol() + 0.35
	var best := INF
	for a: float in Rules.ZONES[cd.zone]:
		var ahead := fposmod(a - theta, TAU)
		if ahead < lead:
			ahead += TAU
		if ahead < best:
			best = ahead
			cd.zone_a = fposmod(a, TAU)
	cd.was_in = false


func zone_angle() -> float:
	var cd := current()
	return float(cd.get("zone_a", PI))

func bar_pos() -> Vector2:
	return LOW if bar == "low" else HIGH


func zone_tol() -> float:
	return 0.6 * tm()


func in_zone() -> bool:
	var cd := current()
	return not cd.is_empty() and Rules.ang_diff(theta, float(cd.zone_a)) < zone_tol()


func in_window() -> bool:
	return phase == "swing" and in_zone()


func air_k() -> float:
	return clampf(fly.t / fly.dur, 0.0, 1.0) if phase in ["fly", "dismount"] else -1.0


func can_arm() -> bool:
	return phase in ["swing", "fly"]


func perfect_now() -> bool:
	# near the middle of the arc, or already past it
	return phase == "swing" and in_zone() and wrapf(zone_angle() - theta, -PI, PI) < zone_tol() * 0.4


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
	cd.done = true
	idx += 1
	d_score += float(cd.val)
	misses = 0
	stroke_in = false
	good(cd.name + " !")
	_start_move(cd.key)
	_aim()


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
			fly = {"t": 0.0, "dur": 0.55, "from": bar_pos()}
		"sortie", "sortieV":
			var h := bar_pos()
			var a0 := theta
			phase = "dismount"
			fly = {"t": 0.0, "dur": 1.0, "cx": h.x + 39.0 * sin(theta), "cy": h.y + 39.0 * cos(theta),
				"a0": a0, "a1": ceilf(a0 / TAU) * TAU + TAU, "twist": key == "sortieV"}


func _step(dt: float) -> void:
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			anim = {}
	match phase:
		"swing", "fly":
			theta += omega * dt
			var cd := current()
			if phase == "swing" and not cd.is_empty():
				if in_zone():
					cd.was_in = true
				elif cd.was_in and not stroke_in:
					cd.was_in = false
					misses += 1
					penalty(0.2, "Hésitation")
					say("Trop tard ! Au prochain passage…", Rules.BAD)
					sound("bad")
					_aim()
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
					_aim()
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
