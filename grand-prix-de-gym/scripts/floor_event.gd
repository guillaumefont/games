class_name FloorEvent
extends GymEvent
## Sol: a routine in music. Cards come in on a track; swipe when a card reaches the frame, on the beat.
## The gymnast travels corner -> centre -> corner on the 12 m square (seen from above).

## Path on the square, in the floor's own top-down units (centre FC).
const FC := Vector2(410.0, 168.0)
const HALF := 140.0
const PATH: Array[Vector2] = [Vector2(300, 278), Vector2(410, 168), Vector2(520, 58), Vector2(300, 58), Vector2(410, 168), Vector2(520, 278)]
## Tighter than on the other apparatus: here she has nothing else to watch.
const FLOOR_WINDOW := 0.22
const FLOOR_PERFECT := 0.09

var wp := 0
var anim: Dictionary = {}
var end_time := 0.0


func _init(level: int, difficulty: int) -> void:
	kind = "floor"
	lv = level
	diff = difficulty
	phase = "play"
	d_score = 1.2
	best_d = Rules.max_d(kind, lv)
	beat = (0.6 + lv * 0.015) / spd()
	var keys: Array = Rules.FLOOR_LEVELS[lv]
	for i in keys.size():
		var c := card(Rules.FLOOR_EL[keys[i]])
		c.key = keys[i]
		c.time = (4 + i * 2) * beat
		cards.append(c)
	end_time = cards[-1].time + 2.0 * beat


func window() -> float:
	return FLOOR_WINDOW * tm()


func perfect_window() -> float:
	return FLOOR_PERFECT * tm()


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase != "play":
		return
	var d := offset()
	if d < -0.7:
		return
	if dir != cd.dir:
		wrong(cd)
		return
	if absf(d) > window():
		cd.flash = 0.4
		streak = 0
		penalty(0.2, "Pas en rythme")
		say("Trop tôt !", Rules.BAD)
		sound("bad")
		return
	var perfect := judge()
	cd.done = true
	idx += 1
	stroke_in = false
	d_score += float(cd.val)
	cheer(cd.name, perfect)
	_start_move(cd)


## She leaves for the next point of the path doing this figure (an entry of Rules.FLOOR_EL).
func _start_move(cd: Dictionary) -> void:
	if not anim.is_empty():
		wp = anim.to
	anim = {"type": cd.anim, "sense": cd.sense, "t": 0.0, "dur": 0.6 if cd.anim in ["low", "front"] else (1.0 if cd.anim == "double" else 0.8),
		"from": wp, "to": (wp + 1) % PATH.size()}


func air_k() -> float:
	if anim.is_empty() or anim.type not in ["high", "twist", "double"]:
		return -1.0
	return clampf(anim.t / anim.dur, 0.0, 1.0)


func can_arm() -> bool:
	return phase == "play"


func _step(dt: float) -> void:
	if phase != "play":
		return
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			wp = anim.to
			anim = {}
	var cd := current()
	if not cd.is_empty() and clock > cd.time + window() and not stroke_in:
		cd.done = true
		cd.missed = true
		idx += 1
		streak = 0
		penalty(0.3, cd.name + " ratée")
		say("Raté !", Rules.BAD)
		sound("bad")
	if clock > end_time and anim.is_empty():
		say("Salut final !", Rules.GOOD)
		finish(1.3)


func pose() -> Dictionary:
	if not anim.is_empty():
		var k := clampf(anim.t / anim.dur, 0.0, 1.0)
		var p0: Vector2 = PATH[anim.from]
		var p1: Vector2 = PATH[anim.to]
		var arc := 4.0 * k * (1.0 - k)
		var p := {"type": "floor", "pos": p0.lerp(p1, k), "yaw": atan2(p1.y - p0.y, p1.x - p0.x),
			"flip": 0.0, "roll": 0.0, "twist": 0.0, "h": 0.0, "arms": "up"}
		match anim.type:
			"low":
				if anim.sense > 0:
					p.merge({"roll": k * TAU, "h": 0.25 * arc, "straddle": true}, true)
				else:
					p.merge({"flip": -k * TAU, "h": 0.25 * arc, "arch": true}, true)
			"front":
				# saut de mains: forward onto the hands and over, body arched (the flic-flac goes backward)
				p.merge({"flip": k * TAU, "h": 0.35 * arc, "arch": true}, true)
			"high":
				p.merge({"flip": k * TAU, "h": 1.1 * arc, "tuck": true}, true)
			"double":
				p.merge({"flip": k * 2.0 * TAU, "h": 1.5 * arc, "tuck": true}, true)
			_:
				p.merge({"flip": k * TAU, "twist": 2.0 * k, "h": 1.0 * arc, "cross": true}, true)
		return p
	var a: Vector2 = PATH[wp]
	var n: Vector2 = PATH[(wp + 1) % PATH.size()]
	var playing := phase == "play"
	return {"type": "floor", "pos": a, "yaw": atan2(n.y - a.y, n.x - a.x), "flip": 0.0, "roll": 0.0,
		"twist": 0.0, "h": 0.0, "arms": "dance" if playing else "up", "salute": not playing,
		"wave": sin(clock * PI / beat) if playing else 0.0}
