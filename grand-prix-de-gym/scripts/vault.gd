class_name VaultEvent
extends GymEvent
## Saut de cheval: tap to run, swipe up on the springboard, swipe up to push off the table,
## then the figures in the air (drawn: a loop for the double salto), then swipe down to land.

const BOARD_X := 405.0
const TABLE_X := 520.0
const TABLE_TOP := 228.0
const LAND_X := 690.0
const MAT := 14.0           ## landing mat thickness (logical px)
const START_X := 40.0

var x := START_X
var v := 0.0
var phase_t := 0.0
var board_q := 1.0
var speed_q := 0.0
var push_q := 1.0
var land_q := 1.0
var flight_dur := 1.0
var arc_h := 100.0
var u := 0.0
var rot := 0.0
var anim: Dictionary = {}


func _init(level: int, difficulty: int) -> void:
	kind = "vault"
	lv = level
	diff = difficulty
	phase = "ready"
	d_score = 2.0
	best_d = Rules.max_d(kind, lv)
	cards = [card({"name": "Appel", "dir": "U", "kind": "board"}), card({"name": "Poussée", "dir": "U", "kind": "push"})]
	for k: String in Rules.VAULT_LEVELS[lv]:
		var c := card(Rules.SKILLS[k])
		c.kind = "skill"
		c.key = k
		cards.append(c)
	cards.append(card({"name": "Réception", "dir": "D", "kind": "land"}))


func board_window() -> float:
	return 34.0 * tm()


func in_window() -> bool:
	var cd := current()
	if cd.is_empty():
		return false
	match cd.kind:
		"board":
			return phase == "run" and absf(x - BOARD_X) < board_window()
		"push":
			return phase == "push"
		"skill":
			return phase == "flight" and anim.is_empty()
		"land":
			return phase == "flight" and (1.0 - u) * flight_dur < 0.38 * tm()
	return false


func air_k() -> float:
	return clampf(anim.t / anim.dur, 0.0, 1.0) if phase == "flight" and not anim.is_empty() else -1.0


func can_arm() -> bool:
	return phase in ["ready", "run", "pre", "push", "flight"]


func perfect_now() -> bool:
	var cd := current()
	if cd.is_empty():
		return false
	if cd.kind == "board":
		return phase == "run" and absf(x - BOARD_X) < 10.0 * tm()
	if cd.kind == "skill":
		return in_window() and u > 0.12
	if cd.kind == "land":
		return in_window() and (1.0 - u) * flight_dur < 0.15 * tm()
	return in_window()


func tap(_lx: float) -> void:
	if phase == "ready":
		phase = "run"
		v = 120.0
	if phase == "run":
		v = minf(420.0, v + 34.0)
		sound("tap")


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase == "ready" or phase == "done":
		return
	if dir != cd.dir:
		wrong(cd)
		return
	match cd.kind:
		"board":
			if phase != "run":
				return
			var d := absf(x - BOARD_X)
			if d > board_window():
				wrong(cd, "Appel trop tôt")
				return
			var pile := d < 14.0 * tm()
			board_q = 1.0 if pile else 0.7
			if not pile:
				penalty(0.2, "Appel pas pile")
			say("Appel parfait !" if pile else "Appel", Rules.GOOD)
			sound("good")
			speed_q = clampf((v - 160.0) / 220.0, 0.0, 1.0)
			cd.done = true
			idx += 1
			phase = "pre"
			phase_t = 0.0
		"push":
			if phase != "push":
				wrong(cd, "Trop tôt")
				return
			push_q = 1.0 if phase_t < 0.28 * tm() else 0.8
			if push_q < 1.0:
				penalty(0.1, "Poussée un peu tard")
			say("Super poussée !" if push_q == 1.0 else "Poussée", Rules.GOOD)
			sound("good")
			cd.done = true
			idx += 1
			_start_flight()
		"skill":
			if not anim.is_empty():
				return
			if phase != "flight":
				wrong(cd, "Trop tôt")
				return
			cd.done = true
			idx += 1
			d_score += float(cd.val)
			_start_move(cd.key)
			good(cd.name + " !")
		"land":
			if phase != "flight":
				return
			var left := (1.0 - u) * flight_dur
			if left > 0.38 * tm():
				wrong(cd, "Réception trop tôt")
				return
			cd.done = true
			idx += 1
			land_q = 1.0 if left < 0.22 * tm() else 0.8
			say("Réception parfaite !" if land_q == 1.0 else "Réception", Rules.GOOD)
			sound("good")


## Starts a figure of Rules.SKILLS in the air.
func _start_move(key: String) -> void:
	var turns := 2.0 if key == "double" else 1.0
	anim = {"type": "vrille" if key.begins_with("vrille") else "salto", "t": 0.0, "dur": 0.38 * turns, "turns": turns}


## Moves the figure she is doing in the air forward.
func _tick_move(dt: float) -> void:
	if anim.is_empty():
		return
	anim.t += dt
	if anim.type == "salto":
		rot += TAU * anim.turns * dt / anim.dur
	if anim.t >= anim.dur:
		if anim.type == "salto":
			rot = roundf(rot / TAU) * TAU
		anim = {}


func _start_flight() -> void:
	phase = "flight"
	u = 0.0
	rot = 0.0
	var n := 0
	for c: Dictionary in cards:
		if c.kind == "skill":
			n += 2 if c.key == "double" else 1     # a loop takes longer to draw
	# faster run and a good push give more time in the air for the figures
	flight_dur = (0.6 * n + 0.75) * (0.78 + 0.32 * speed_q) * (1.0 if push_q == 1.0 else 0.9) * (0.92 + 0.08 * board_q)
	flight_dur /= spd()
	arc_h = 80.0 + 70.0 * speed_q + 25.0 * push_q


func _step(dt: float) -> void:
	match phase:
		"run":
			v = maxf(110.0, v - 60.0 * dt)
			x += v * dt
			if x > BOARD_X + board_window():
				fail = "Pas d'appel sur le tremplin : glisse vers le haut quand tu arrives dessus."
				x = BOARD_X + board_window()
				sound("bad")
				finish(0.8)
		"pre":
			phase_t += dt
			if phase_t >= 0.3:
				phase = "push"
				phase_t = 0.0
		"push":
			phase_t += dt
			if phase_t > 0.5 * tm():
				push_q = 0.6
				penalty(0.5, "Pas de poussée")
				say("Pousse sur le cheval !", Rules.BAD)
				sound("bad")
				cards[idx].done = true
				cards[idx].missed = true
				idx += 1
				_start_flight()
		"flight":
			_tick_move(dt)
			u += dt / flight_dur
			if u >= 1.0:
				u = 1.0
				anim = {}
				var missing := 0
				for c: Dictionary in cards:
					if c.kind == "skill" and not c.done:
						missing += 1
				if missing > 0:
					fell = true
					penalty(1.0, "Chute (figures pas finies)")
					say("Chute !", Rules.BAD)
					sound("bad")
				elif not cards[-1].done:
					penalty(0.5, "Réception pas tenue")
					say("Réception pas tenue", Rules.BAD)
				elif land_q < 1.0:
					penalty(0.1, "Réception un peu tard")
				phase = "landed"
				finish(1.4)


func pose() -> Dictionary:
	if phase in ["ready", "run"] or (fail != "" and phase == "done"):
		return {"type": "feet", "x": x, "y": Rules.GROUND, "run": phase == "run", "speed": v,
			"arms": "swing" if phase == "run" else "down"}
	if phase == "pre":
		var k := clampf(phase_t / 0.3, 0.0, 1.0)
		return {"type": "center", "x": lerpf(BOARD_X, TABLE_X, k),
			"y": lerpf(Rules.GROUND - 39.0, TABLE_TOP - 39.0, k) - sin(k * PI) * 30.0, "a": PI * k}
	if phase == "push":
		return {"type": "hands", "x": TABLE_X, "y": TABLE_TOP, "a": PI}
	if phase == "flight":
		var tw := 0.0
		if not anim.is_empty() and anim.type == "vrille":
			tw = anim.t / anim.dur
		return {"type": "center", "x": lerpf(TABLE_X, LAND_X, u),
			"y": lerpf(TABLE_TOP - 39.0, Rules.GROUND - MAT - 39.0, u) - 4.0 * arc_h * u * (1.0 - u),
			"a": PI + PI * u + rot, "twist": tw,
			"tuck": not anim.is_empty() and anim.type == "salto",
			"cross": not anim.is_empty() and anim.type == "vrille"}
	if fell:
		return {"type": "ragdoll", "push": Vector3(1.4, 0.3, 0.0)}
	return {"type": "center", "x": LAND_X, "y": Rules.GROUND - MAT - 39.0, "a": 0.0, "salute": true}
