class_name Training
extends RefCounted
## Free training ("Entraînement"): on any apparatus the player picks which move she does and when,
## with the buttons (TrainingPanel) or by drawing the move's gesture. No cards, no score, no fall, no
## end. Guillaume, 2027-01-01. Each apparatus is the real one (same poses, same Rules tables) with
## its own _step(), so a new figure or a better pose shows up here too.
## A move asked for while she is busy waits in `queue` and comes right after.

const HOW := "Choisis ce qu'elle fait, et quand : touche une figure, ou dessine son geste. Pas de note, pas de chute. Tu peux en demander plusieurs à la suite."
const MAX_QUEUE := 4
const PAUSE := 1.5                  ## seconds on the mat after a landing, before she starts again
const DIFF := 1                     ## always the "Moyen" speed


static func make(kind: String) -> GymEvent:
	match kind:
		"vault": return FreeVault.new()
		"bars": return FreeBars.new()
		"floor": return FreeFloor.new()
	return FreeBeam.new()


## Every move of an apparatus: key -> {name, dir, ...}.
static func moves(kind: String) -> Dictionary:
	match kind:
		"vault": return Rules.SKILLS
		"bars": return Rules.MOVES
		"floor": return Rules.FLOOR_EL
	return Rules.BEAM_EL


## The move a drawn gesture means. When several share it (the beam's swipe down), the last one
## picked with its button, else the first.
static func key_for(ev: GymEvent, dir: String) -> String:
	var table := moves(ev.kind)
	var last: String = ev.get_meta("last_" + dir, "") if dir != "" else ""
	if last != "":
		return last
	for k: String in table:
		if table[k].dir == dir:
			return k
	return ""


static func _setup(ev: GymEvent) -> void:
	ev.free = true
	ev.cards.clear()


static func _enqueue(ev: GymEvent, key: String) -> bool:
	var table := moves(ev.kind)
	if not table.has(key):
		return false
	ev.set_meta("last_" + str(table[key].dir), key)
	if ev.queue.size() >= MAX_QUEUE:
		ev.say("Attends un peu !", Rules.BAD)
		return false
	ev.queue.append(key)
	ev.sound("tap")
	return true


## Takes the next move out of the queue: its data with its key.
static func _pop(ev: GymEvent) -> Dictionary:
	var key := ev.queue[0]
	ev.queue.remove_at(0)
	var cd: Dictionary = moves(ev.kind)[key].duplicate()
	cd.key = key
	ev.good(cd.name + " !")
	return cd


static func _queue_text(ev: GymEvent, idle: String) -> String:
	if ev.queue.is_empty():
		return idle
	var names: PackedStringArray = []
	for k in ev.queue:
		names.append(moves(ev.kind)[k].name)
	return "Ensuite : " + ", ".join(names)


# ------------------------------------------------------------------ floor

## She dances on the spot; each figure has its short run-up and takes her across the square.
class FreeFloor extends FloorEvent:
	const LEAD := 0.45              ## seconds of run-up (or arm swing) before the figure
	var ahead: Dictionary = {}      ## the figure she is running for
	var before := ""                ## the last one she did
	var dir := Vector2.ZERO

	func _init() -> void:
		super(0, DIFF)
		Training._setup(self)

	func request(key: String) -> bool:
		return Training._enqueue(self, key)

	func hint() -> String:
		return Training._queue_text(self, "Touche une figure")

	func coming() -> Dictionary:
		return ahead

	func _step(dt: float) -> void:
		clock += dt
		if not anim.is_empty():
			anim.t += dt
			if anim.t >= anim.dur:
				if anim.type == "run":
					_start_move(ahead)
					ahead = {}
				else:
					_end_figure()
		if anim.is_empty() and not queue.is_empty():
			ahead = Training._pop(self)
			ahead.back = FloorEvent._backward(ahead.key, before)
			dir = FloorEvent._line(pos, dir, float(FIGURES[ahead.key][3]) + (0.0 if ahead.back else RUN_UP))
			FloorEvent._lay(ahead, pos, dir)
			ahead.time = clock + LEAD
			before = ahead.key
			anim = {"type": "run", "t": 0.0, "dur": LEAD}


# ------------------------------------------------------------------ beam

## She walks up and down the beam and does each figure where she is. A dismount waits for the end
## of the beam over the mat: she hurries there, then climbs back on.
class FreeBeam extends BeamEvent:
	var face := 1
	var rest := 0.0

	func _init() -> void:
		super(0, DIFF)
		Training._setup(self)
		speed = 85.0
		x = MIN_START

	func request(key: String) -> bool:
		return Training._enqueue(self, key)

	func hint() -> String:
		if phase == "walk" and not queue.is_empty() and is_dismount(queue[0]):
			return "Elle va au bout pour la sortie"
		return Training._queue_text(self, "Touche une figure")

	func dir_at(_d: float) -> int:
		return face

	func _turn_round(styled: bool) -> void:
		anim = {"type": "pivot" if styled else "turn", "t": 0.0, "dur": TURN_TIME, "x0": x, "dir": face}

	func _step(dt: float) -> void:
		if phase == "landed":
			rest -= dt
			if rest <= 0.0:
				phase = "walk"
				x = MIN_START
				face = 1
			return
		if not anim.is_empty():
			anim.t += dt
			if anim.t < anim.dur:
				return
			var was: String = anim.type
			anim = {}
			if was == "dismount":
				phase = "landed"
				rest = PAUSE
				say("Réception !", Rules.GOOD)
				return
			if was in ["turn", "pivot"]:
				face = -face
			x += float(MOVE.get(was, 0.0)) * face
		var go_end := not queue.is_empty() and is_dismount(queue[0])
		if go_end:
			if face < 0:
				_turn_round(false)
				return
			if x >= END:
				_start_move(Training._pop(self))
				return
		elif not queue.is_empty():
			var next: Dictionary = Rules.BEAM_EL[queue[0]]
			var to := x + float(MOVE.get(next.anim, 0.0)) * face
			if queue[0] == "demitour":
				Training._pop(self)
				_turn_round(true)
			elif to > END + 10.0 or to < MIN_START - 10.0:
				_turn_round(false)          # no room left in front of her
			else:
				_start_move(Training._pop(self))
			return
		x += speed * (2.0 if go_end else 1.0) * face * dt
		if x >= END:
			x = END
			if not go_end:
				_turn_round(false)
		elif x <= MIN_START and face < 0:
			_turn_round(false)


# ------------------------------------------------------------------ bars

## She swings under the bar. A move starts on the next swing forward: one turn round the bar
## (two quick ones for the Soleil), with the twist up top, and the releases in front. The Lâcher goes
## to the high bar, and from there up and back to it; after a dismount she starts again on the low bar.
class FreeBars extends BarsEvent:
	const SWING := 0.95             ## how far she swings (radians)
	const SWING_W := 3.0
	const TURN_SPEED := 3.6
	const FAST := 5.2
	var base_a := 0.0               ## whole turns done so far (theta never jumps back)
	var swing_p := 0.0
	var move: Dictionary = {}       ## the move of this turn, {} while she just swings
	var started := false            ## its special part (twist, release) has begun
	var goal := 0.0
	var rate := 0.0
	var rest := 0.0

	func _init() -> void:
		super(0, DIFF)
		Training._setup(self)
		theta = 0.0

	func request(key: String) -> bool:
		return Training._enqueue(self, key)

	func hint() -> String:
		return Training._queue_text(self, "Touche une figure")

	func _next() -> void:
		move = Training._pop(self)
		started = false
		goal = base_a + TAU * (2.0 if move.key == "soleil" else 1.0)

	func _step(dt: float) -> void:
		if not anim.is_empty():
			anim.t += dt
			if anim.t >= anim.dur:
				anim = {}
		match phase:
			"swing", "fly":
				if move.is_empty():
					_swing(dt)
				else:
					_circle(dt)
			"dismount":
				fly.t += dt
				if fly.t >= fly.dur:
					phase = "landed"
					rest = PAUSE
					say("Réception !", Rules.GOOD)
			"landed":
				rest -= dt
				if rest <= 0.0:
					phase = "swing"
					bar = "low"
					fly = {}
					move = {}
					theta = 0.0
					base_a = 0.0
					swing_p = 0.0

	func _swing(dt: float) -> void:
		swing_p = fposmod(swing_p + SWING_W * dt, TAU)
		theta = base_a + SWING * sin(swing_p)
		if not queue.is_empty() and cos(swing_p) > 0.0 and theta - base_a < 0.5:
			rate = SWING * SWING_W * cos(swing_p)
			_next()

	func _circle(dt: float) -> void:
		rate = lerpf(rate, FAST if move.key == "soleil" else TURN_SPEED, 1.0 - exp(-dt * 6.0))
		theta += rate * dt
		var at: float = {"pirouette": PI - 0.9, "lacher": 1.3, "sortie": 1.3, "sortieV": 1.3}.get(move.key, 0.0)
		if not started and theta - base_a >= at:
			started = true
			_start_move(move.key)
		if phase == "fly":
			fly.t += dt
			if fly.t >= fly.dur:
				phase = "swing"
				bar = "high"
				fly = {}
		if phase == "swing" and theta >= goal:
			base_a = goal
			if queue.is_empty():
				move = {}
				swing_p = (theta - goal) / SWING
			else:
				_next()


# ------------------------------------------------------------------ vault

## She waits at the start. "Cours !" (or a tap) sends her: the run, the springboard and the push are
## done for her, and the long flight is for the figures, picked before or in the air.
class FreeVault extends VaultEvent:
	const WAIT_X := 125.0           ## a shorter run-up than in competition: she waits in full view
	const FLIGHT := 3.0             ## seconds in the air
	var rest := 0.0

	func _init() -> void:
		super(0, DIFF)
		Training._setup(self)
		x = WAIT_X

	func request(key: String) -> bool:
		if key == "run":
			tap(0.0)
			return phase == "run"
		if phase == "landed":
			return false
		return Training._enqueue(self, key)

	func hint() -> String:
		if phase == "landed":
			return ""
		return Training._queue_text(self, "Choisis tes figures, puis « Cours ! »" if phase == "ready" else "Touche une figure quand elle vole")

	func tap(_lx: float) -> void:
		if phase == "ready":
			phase = "run"
			v = 200.0
			sound("tap")

	## Slow motion at the start of the flight, until the first figure is picked.
	func in_window() -> bool:
		return phase == "flight" and anim.is_empty() and queue.is_empty() and u < 0.4

	func _step(dt: float) -> void:
		match phase:
			"run":
				v = minf(400.0, v + 260.0 * dt)
				x = minf(BOARD_X, x + v * dt)
				if x >= BOARD_X:
					phase = "pre"
					phase_t = 0.0
					sound("good")
			"pre":
				phase_t += dt
				if phase_t >= 0.3:
					phase = "push"
					phase_t = 0.0
			"push":
				phase_t += dt
				if phase_t >= 0.15:
					speed_q = 1.0
					_start_flight()
					flight_dur = FLIGHT
			"flight":
				_tick_move(dt)
				u = minf(1.0, u + dt / flight_dur)
				if anim.is_empty() and not queue.is_empty() and u > 0.05:
					# a figure only starts when there is time to finish it before the mat
					if 0.38 * (2.0 if queue[0] == "double" else 1.0) + 0.1 < (1.0 - u) * flight_dur:
						_start_move(Training._pop(self).key)
					else:
						queue.clear()
						say("Plus le temps !", Rules.BAD)
				if u >= 1.0:
					anim = {}
					rot = 0.0
					phase = "landed"
					rest = PAUSE
					queue.clear()
					say("Réception !", Rules.GOOD)
			"landed":
				rest -= dt
				if rest <= 0.0:
					phase = "ready"
					x = WAIT_X
					v = 0.0
