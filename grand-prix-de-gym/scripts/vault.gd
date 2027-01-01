class_name VaultEvent
extends GymEvent
## Saut de cheval: tap to run, swipe up on the springboard, swipe up to push off the table,
## then the figures in the air (drawn: a loop for the double salto), then swipe down to land.
## The run-up is free, on a drum roll; the take-off starts the music, and from there everything is on
## the beat: the push on beat 1, the figures every two beats (a beat and a half after a slow run),
## the landing on the last one.

const BOARD_X := 405.0
const TABLE_X := 520.0
const TABLE_TOP := 228.0
const LAND_X := 690.0
const MAT := 14.0           ## landing mat thickness (logical px)
const START_X := 40.0

var x := START_X
var v := 0.0
var board_q := 1.0
var speed_q := 0.0
var push_q := 1.0
var phase_t := 0.0
var flight_from := 0.0      ## clock at the push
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
	beat = 0.44 / spd()
	_plan()


func board_window() -> float:
	return 34.0 * tm()


func musical() -> bool:
	return not free and phase in ["pre", "push", "flight"]


## The figures' beats. A faster run and a good push give more time in the air for each of them.
func _plan() -> void:
	var q := (0.78 + 0.32 * speed_q) * (1.0 if push_q == 1.0 else 0.9) * (0.92 + 0.08 * board_q)
	var gap := 2.0 if q >= 0.85 or phase in ["ready", "run"] else 1.5
	var at := 1.0
	for c: Dictionary in cards:
		match c.kind:
			"board":
				c.time = 0.0
			"push":
				c.time = beat
				at += gap
			"skill":
				c.time = at * beat
				at += gap + (1.0 if c.key == "double" else 0.0)     # a loop takes longer to draw
			"land":
				c.time = ceilf(at) * beat


## The run-up has its own drum roll; the song starts at the take-off.
func song() -> String:
	return "run" if phase in ["ready", "run"] and not free else kind


func timed_cards() -> int:
	return cards.size() - 1


func in_window() -> bool:
	return phase == "run" and absf(x - BOARD_X) < board_window()


func timing_ok() -> bool:
	if not musical():
		return in_window()
	if current().get("kind", "") == "skill":
		# a late figure can still be caught up in the air
		return phase == "flight" and anim.is_empty() and clock >= float(current().time) - window()
	return near_beat()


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
		return phase == "flight" and anim.is_empty() and clock >= cd.time - 0.01
	return super.perfect_now()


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
			clock = 0.0
			last_beat = 0
			music_clock = -1.0
			song_cue = true
			_plan()
		"push":
			if not near_beat():
				wrong(cd, "Trop tôt")
				return
			var perfect := judge()
			push_q = 1.0 if perfect or auto else 0.8
			cheer("Poussée", perfect)
			cd.done = true
			idx += 1
			if phase == "push":
				_start_flight()         # else as soon as her hands are on the table
		"skill":
			if not anim.is_empty():
				return
			if phase != "flight" or not (timing_ok() or stroke_in):
				wrong(cd, "Trop tôt")
				return
			var perfect := judge()
			cd.done = true
			idx += 1
			d_score += float(cd.val)
			_start_move(cd.key)
			cheer(cd.name, perfect)
		"land":
			if phase != "flight":
				return
			if not near_beat() and not stroke_in:
				wrong(cd, "Réception trop tôt")
				return
			var perfect := judge()
			cd.done = true
			idx += 1
			cheer("Réception", perfect)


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
	_plan()
	flight_from = clock
	if not cards.is_empty():
		flight_dur = maxf(0.1, float(cards[-1].time) - clock)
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
			phase_t = 0.3 * clock / beat         # one beat from the springboard to the table
			if clock >= beat:
				phase = "push"
				if cards[1].done:
					_start_flight()
		"push":
			if clock > cards[1].time + window():
				push_q = 0.6
				streak = 0
				penalty(0.5, "Pas de poussée")
				say("Pousse sur le cheval !", Rules.BAD)
				sound("bad")
				cards[idx].done = true
				cards[idx].missed = true
				idx += 1
				_start_flight()
		"flight":
			_tick_move(dt)
			u = (clock - flight_from) / flight_dur
			if u >= 1.0:
				u = 1.0
				var missing := 0
				for c: Dictionary in cards:
					if c.kind == "skill" and not c.done:
						missing += 1
				if missing > 0:
					fell = true
					penalty(1.0, "Chute (figures pas finies)")
					say("Chute !", Rules.BAD)
					sound("bad")
				elif not cards[-1].done and (clock <= cards[-1].time + window() or stroke_in):
					return              # on the mat: the landing's beat is now
				elif not cards[-1].done:
					streak = 0
					penalty(0.5, "Réception pas tenue")
					say("Réception pas tenue", Rules.BAD)
				anim = {}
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
