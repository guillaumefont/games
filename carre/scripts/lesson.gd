class_name Lesson
extends RefCounted
## Learning to ride, on the real track with nobody else on it (Guillaume, 2026-12-24: "the game needs a
## tutorial. I don't understand how the rollers work"). One thing at a time, in slow motion, and each is
## repeated until it is done once: steering, the rollers (shown first, then yours), a banked turn, a
## jump, the push at the gate. Time stands still while the thumb is off the screen.

enum { STEER, ROLLERS, BANK, JUMP, START, STEPS }

const TITLES := ["STEER", "ROLLERS", "BANKED TURNS", "JUMPS", "THE START"]
const FIELD := 1203.0          # the wide run-out below the finish
const ROLLS := 36.0            # just above the first three rollers
const TURN := 173.0            # above the second bank
const LIP := 400.0             # above the first real jump
const PAID := 0.4              # m/s from one roller that counts as done
const REST := 1.5              # s to read how it went

var game: Game
var at := STEER
var phase := 0
var text := ""
var demo := false              # the game is showing how: hands off
var waiting := true            # for the thumb
var hint := Bot.new()          # what a good thumb would do now
var good := 0                  # rollers done in this pass

var _misses := 0               # passes over the rollers that went wrong
var _pause := 0.0              # before going on to `_next`
var _next := Callable()
var _roll := 0                 # which roller is under the board
var _won := 0.0
var _up := 0.0                 # s pressed on the way up it
var _dropped := 0.0
var _high := 0.0
var _still := 0.0
var _off := 0.0                # where a jump left the snow


func _init(g: Game) -> void:
	game = g
	hint.wall = 3.6


## How fast time runs.
func pace() -> float:
	if waiting:
		return 0.0
	match at:
		ROLLERS: return 1.0 if phase == 2 else 0.5
		BANK: return 0.75
		JUMP: return 1.0 if game.rider.air or _off > 0.0 else 0.6
	return 1.0


func begin(step: int, from := 0) -> void:
	at = step
	phase = from
	demo = false
	game.said_at = -10.0
	_pause = 0.0
	waiting = true
	good = 0
	_roll = 0
	_fresh()
	_dropped = 0.0
	_high = 0.0
	_still = 0.0
	_off = 0.0
	match at:
		STEER:
			game.put(FIELD, 10.0)
			_steer_text()
		ROLLERS:
			game.put(ROLLS, 11.0)
			demo = phase == 0
			waiting = not demo
			text = ["Watch the thumb. On the blue you go down: pressing pushes you on. On the white you go up: pressing slows you.",
				"Your turn, slowly. Pull your thumb down on the blue, let it back up on the white.",
				"Now at full speed. Down on the blue, up on the white."][phase]
		BANK:
			game.put(TURN, 17.0)
			text = "Go up the outside wall, close to the red line. The wall holds you, so you keep your speed."
		JUMP:
			game.put(LIP, 17.0)
			text = "Keep your thumb down until the blue line at the end of the ramp, then lift it."
		START:
			game.put_at_gate()
			text = "Pull your thumb down while it counts and hold it. Let it back up as the gate drops."


func _steer_text() -> void:
	text = ["Slide your thumb to the right. The further out, the tighter the turn.", "Now slide it to the left.", "Back to the middle to go straight."][phase]


## On to the next one, or out to the gate.
func skip() -> void:
	if at + 1 < STEPS:
		begin(at + 1)
	else:
		game.learnt()


func _then(what: Callable, word := "", wait := REST) -> void:
	if word != "":
		game.say(word)
	_pause = wait
	_next = what


## Each drawn frame, in real time.
func frame(dt: float) -> void:
	if waiting and game.hand():
		waiting = false
	elif not waiting and not demo and not game.hand() and at != JUMP and at != START and _pause <= 0.0:
		waiting = true
	if _pause > 0.0:
		_pause -= dt
		if _pause <= 0.0:
			_next.call()


## Each step of the ride.
func tick(dt: float) -> void:
	var r := game.rider
	if r.tangled and _pause <= 0.0:
		_then(begin.bind(at, phase), "INTO THE NET")
	if _pause > 0.0 and at != ROLLERS:
		return
	match at:
		STEER: _steer(r, dt)
		ROLLERS: _rollers(r, dt)
		BANK: _bank(r)
		JUMP: _jump(r)
		START: _start(r)


func _steer(r: Rider, dt: float) -> void:
	_still = _still + dt if absf(r.edge) < 0.12 else 0.0
	if [r.u > 2.0 and r.dir > 0.1, r.u < 0.5 and r.dir < -0.1, _still > 0.8][phase]:
		if phase == 2:
			_then(skip, "GOOD")
			return
		phase += 1
		_still = 0.0
		_steer_text()
		game.say("GOOD")
	elif r.s > game.course.length - 22.0:
		begin(STEER, phase)


func _fresh() -> void:
	_won = 0.0
	_up = 0.0


## The three rollers after the start: [s, end] of the one numbered i.
func roller(i: int) -> Vector2:
	var b: Array = game.course._bump[i]
	return Vector2(b[1], b[1] + b[3])


func _rollers(r: Rider, dt: float) -> void:
	if _roll > 2:
		return
	var b := roller(_roll)
	var top := (b.x + b.y) * 0.5
	if r.s < b.x:
		return
	_won += r.pumped
	if r.press > 0.3 and r.s < top - 1.5:
		_up += dt
	if r.s < b.y + 0.5:
		return
	if demo:
		pass
	elif _won > PAID:
		good += 1
		game.say("GOOD  +%d km/h" % maxi(roundi(_won * 3.6), 1))
	elif _up > 0.12:
		game.say("LET UP ON THE WHITE")
	else:
		game.say("PRESS ON THE BLUE")
	_fresh()
	_roll += 1
	if _roll == 3:
		if demo:
			_then(begin.bind(ROLLERS, 1), "", 0.6)
		elif good < 2:
			_misses += 1             # after two, it is shown again
			_then(begin.bind(ROLLERS, phase if _misses % 2 else 0))
		elif phase == 1:
			_then(begin.bind(ROLLERS, 2))
		else:
			_then(skip)


func _bank(r: Rider) -> void:
	_high = maxf(_high, r.held)
	_dropped += r.dropped
	if phase == 0 and _high > 0.55:
		phase = 1
		text = "Now steer down off the wall before the turn ends. The height turns into speed."
		game.say("HIGH ENOUGH")
	if _dropped > 1.0:
		_then(skip, "GOOD  +%d km/h" % roundi(_dropped * 3.6))
	elif r.s > 262.0:
		_then(begin.bind(BANK), "HIGHER ON THE WALL" if phase == 0 else "COME DOWN SOONER")


func _jump(r: Rider) -> void:
	var lip := LIP + game.course.lip_in(LIP)
	if r.popped > 0.0 and _off == 0.0:
		_off = r.s
	if r.air:
		return
	if _off > 0.0 and r.landed > 0.0:
		if _off < lip - 5.0:
			_then(begin.bind(JUMP), "TOO EARLY")
		else:
			_then(skip, "%d METRES" % roundi(r.s - _off))
	elif _off == 0.0 and r.s > lip + 12.0:
		_then(begin.bind(JUMP), "LIFT AT THE BLUE LINE")


## The moment to lift the thumb for the jump.
func wants_lift() -> bool:
	return _off == 0.0 and not waiting and game.course.lip_in(game.rider.s) < 4.0


func _start(_r: Rider) -> void:
	if game.race.clock < 1.6:
		return
	_then(skip if game.push >= 0.5 else begin.bind(START), "", 0.1)
