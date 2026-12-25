class_name Lesson
extends RefCounted
## Learning to ride by riding: one run from the gate down the first half of the real track, alone, with
## a few words at the very moment to do something (Guillaume, 2026-12-25: "tell the player what to do as
## they do it, not tell them upfront and then wait for them to do it").
##
## Nothing is explained ahead. When it is time to act the words come up, a ring shows where the thumb
## goes, and time slows down until the thumb does it; each time a move comes back it slows less, until
## it doesn't at all. A move that was missed is shown again at the next place for it.

const PAID := 0.4              # m/s from one roller that counts as pumped
const SLOW := [0.18, 0.30, 0.50]      # time at a cue not yet followed: the 1st, 2nd, 3rd time
const ROLLS := 34.0            # just above the first three rollers
const JUMP := 419.0            # and above the first real jump
const DONE := 527.0            # past everything there is to learn
const EARLY := 5.0             # how far before a lip the words come (m)
const TRIES := 2               # times a place is ridden again

var game: Game
var cue := ""                  # what to do now
var why := ""                  # and what for, the first time
var met := false               # the thumb is doing it
var aim := Vector2.ZERO        # where the thumb goes: steering -1 .. 1, pull 0 .. 1
var lift := false              # now off the screen
var help := 0.0                # how much of the steering is done for the player
var hint := Bot.new()          # what a good thumb would steer
var pumped := 0                # rollers that paid
var jumped := 0

var _pace := 1.0
var _slow := 1.0
var _ramp := 0                 # right, left, middle
var _won := 0.0
var _pulled := false           # at all, on this one
var _up := 0.0                 # s pressed on the way up a roller
var _in := -1                  # the roller, bank or kicker under the board (in Course._bump, or 100 + piece)
var _rolls := 0                # how many of each there have been
var _banks := 0
var _lips := 0
var _off := 0.0                # where a jump left the snow
var _dropped := 0.0
var _again := 0
var _end := 0.0
var _turns := []               # [start, end, piece] of the banked turns


func _init(g: Game) -> void:
	game = g
	hint.wall = 3.4
	var s := 0.0
	for i in Course.PIECES.size():
		var p: Array = Course.PIECES[i]
		if absf(p[1]) >= 50.0:
			_turns.append([s, s + p[0], i])
		s += p[0]


## How fast time runs, eased so it never jerks.
func pace() -> float:
	return _pace


## May a lifted thumb jump here? Elsewhere it is only a thumb that slipped.
func may_jump() -> bool:
	return lift


## Is it a moment where the thumb may be off the screen?
func _free() -> bool:
	return lift or _off > 0.0 or game.rider.air


## Each drawn frame, in real time.
func frame(dt: float) -> void:
	if game.state == Game.COUNT:
		_gate()
	elif not game.hand() and not _free() and _end == 0.0:
		_say("THUMB ON THE SCREEN", "", 0.0)
		aim = Vector2.ZERO
	_pace = lerpf(_pace, _slow, 1.0 - exp(-14.0 * dt))
	if _slow == 0.0 and _pace < 0.02:
		_pace = 0.0
	if _end > 0.0:
		_end -= dt
		if _end <= 0.0:
			game.learnt()


func _say(what: String, reason := "", time := 1.0, done := false) -> void:
	cue = what
	why = reason
	met = done
	_slow = time


## While it counts: pull, hold, and let go as the gate drops.
func _gate() -> void:
	help = 1.0
	lift = false
	if not game.hand():
		_say("THUMB ON THE SCREEN", "", 0.0)
	elif not game._loaded:
		aim = Vector2(0, 1)
		_say("PULL DOWN", "to push off the gate", 1.0 if game.count > 0.6 else 0.3)
	elif game._pushed:
		aim = Vector2.ZERO
		_say("", "", 1.0)
	elif game.count > Game.PERFECT:
		aim = Vector2(0, 1)
		_say("HOLD", "", 1.0 if game.count > 0.3 else 0.5, true)
	else:
		aim = Vector2.ZERO
		_say("LET UP!", "", 0.2)


## Each step of the ride.
func tick(dt: float) -> void:
	var r := game.rider
	if _end > 0.0:
		return
	if r.tangled:
		_back(maxf(r.s - 30.0, ROLLS), "ONCE MORE")
		return
	lift = false
	aim = Vector2.ZERO
	help = 0.6
	if game.race.clock < Game.PUSH_LATE and not game._pushed and game._loaded:
		_say("LET UP!", "", 0.3)
		return
	if r.s >= DONE:
		help = 1.0
		_say("YOU'VE GOT IT", "Now race", 1.0, true)
		_end = 1.8
		return
	if _flight(r):
		return
	if not (_roller(r, dt) or _kicker(r) or _bank(r)):
		_leave()
		if r.s < ROLLS:
			_steering(r)
		else:
			_say("")


func _back(s: float, word: String) -> void:
	_again += 1
	game.put(s, 12.0 if s < 100.0 else 17.0)
	_in = -1
	_off = 0.0
	_won = 0.0
	_up = 0.0
	_dropped = 0.0
	game.say(word)


## On the ramp: right, left, middle.
func _steering(r: Rider) -> void:
	help = 0.0
	if _ramp == 0 and (r.dir > 0.07 or r.s > 22.0):
		_ramp = 1
	elif _ramp == 1 and (r.dir < -0.05 or r.s > 29.0):
		_ramp = 2
	var x: float = [0.45, -0.45, 0.0][_ramp]
	aim.x = x
	var t := game.thumb()
	var on := signf(t) == signf(x) and absf(t) > 0.2 if _ramp < 2 else absf(t) < 0.15
	_say(["SLIDE RIGHT", "SLIDE LEFT", "TO THE MIDDLE"][_ramp], "", 0.6 if on else 0.3, on)
	if _ramp == 2:
		help = 0.6


## The rollers: down the back pull, up the front let go.
func _roller(r: Rider, dt: float) -> bool:
	var n := game.course.roller_at(r.s)
	if n < 0:
		return false
	if n != _in:
		_leave()
		_in = n
		_won = 0.0
		_up = 0.0
		_pulled = false
	var pull := game.course.presses(r.s + 0.8)
	var time: float = SLOW[_rolls] if _rolls < SLOW.size() else 1.0
	_won += r.pumped
	var down := r.press > 0.5
	aim.y = 1.0 if pull else 0.0
	if pull:
		_pulled = _pulled or down
		_say("PULL DOWN", "downhill: it pushes you on" if _rolls < 2 else "", 0.8 if down and _rolls < 3 else (1.0 if down else time), down)
	else:
		if r.press > 0.3:
			_up += dt
		_say("LET UP", "uphill: pulling slows you" if _rolls < 2 else "", time if r.press > 0.3 else (0.8 if _rolls < 3 else 1.0), r.press <= 0.3)
	return true


## The banked turns, in the thumb's words: into the turn, hold it while the wall carries the board, ease back
## to drop off the wall.
func _bank(r: Rider) -> bool:
	for t: Array in _turns:
		if r.s < t[0] - 6.0 or r.s > t[1] - 4.0:
			continue
		if _in != 100 + t[2]:
			_leave()
			_in = 100 + t[2]
			_dropped = 0.0
		_dropped += r.dropped
		help = 0.5 if _banks < 2 else 0.35
		var turn: float = signf(Course.PIECES[t[2]][1])
		var part: float = (r.s - t[0]) / (t[1] - t[0])
		var k := hint.steer(r)
		aim.x = k
		var mine := game.steer_thumb()
		var on := absf(mine - k) < 0.35
		var time := 0.6 if _banks == 0 else (0.75 if _banks == 1 else 1.0)
		var first := _banks < 2
		if part > 0.52:
			_say("EASE BACK", "and drop off the wall: speed" if first else "", time, on)
		elif not on and mine * turn > k * turn:
			_say("EASE OFF", "let it run up the wall" if first else "", time, false)
		elif part > 0.14 and on:
			_say("HOLD IT", "the wall carries you" if first else "", time, true)
		else:
			_say("SLIDE RIGHT" if turn > 0.0 else "SLIDE LEFT", "into the turn" if first else "", time, on)
		return true
	return false


## A jump: hold on, then lift at the lip.
func _kicker(r: Rider) -> bool:
	for i in game.course._bump.size():
		var b: Array = game.course._bump[i]
		if b[0] != "table":
			continue
		var gap: float = b[1] + b[3] - r.s
		if gap > 14.0 or gap < -8.0:
			continue
		if _in != i:
			_leave()
			_in = i
		if gap < -1.0:                       # rode over it
			_say("")
			return true
		if gap > EARLY:
			_say("WAIT FOR THE LINE", "", 0.8 if _lips < 2 else 1.0, true)
		else:
			lift = true
			_say("LIFT!", "", [0.12, 0.25][_lips] if _lips < 2 else 0.6)
		return true
	return false


func _flight(r: Rider) -> bool:
	if r.popped > 0.0:
		_off = r.s
	if _off == 0.0:
		return false
	if r.air:
		_say("" if game.hand() else "THUMB BACK DOWN", "", 0.75, game.hand())
		return true
	jumped += 1
	game.say("%d METRES" % roundi(r.s - _off))
	_off = 0.0
	return false


## The place just ridden is behind: how did it go?
func _leave() -> void:
	if _in < 0:
		return
	var was := _in
	_in = -1
	if was >= 100:
		_banks += 1
		if _dropped > 1.0:
			game.say("+%d km/h" % roundi(_dropped * 3.6))
	elif game.course._bump[was][0] == "roll":
		_rolls += 1
		if _won > PAID:
			pumped += 1
			game.say("+%d km/h" % maxi(roundi(_won * 3.6), 1))
		elif _up > 0.12:
			game.say("LET UP SOONER")
		else:
			game.say("PULL SOONER" if _pulled else "PULL ON THE BLUE")
		if was == 2 and pumped == 0 and _again < TRIES:       # not one of three: over them again
			_rolls = 0
			_back(ROLLS, "ONCE MORE")
	else:
		_lips += 1
		if jumped == 0 and _lips >= 2 and _again < TRIES * 2:
			_back(JUMP, "ONCE MORE")
