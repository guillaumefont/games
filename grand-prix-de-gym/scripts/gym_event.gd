class_name GymEvent
extends RefCounted
## One routine on one apparatus. Pure game logic (no nodes): the game feeds it time, taps and
## swipes, and reads back the cards, the scores and the pose of the gymnast.
## Gestures: the swipes "U", "D", "L", "R" and the drawn shapes "shape_o", "shape_u", ... (Gestures).

var kind := ""
var lv := 0
var diff := 1
var cards: Array[Dictionary] = []
var idx := 0
var phase := ""
var d_score := 0.0          ## difficulty (D)
var e_score := 10.0         ## execution (E), out of 10
var best_d := 0.0           ## highest D this level can give
var notes: PackedStringArray = []
var fell := false
var fail := ""              ## set when the try doesn't count at all
var result_in := -1.0       ## > 0: seconds left before the result is shown
var t := 0.0
var land_t := 0.0           ## seconds since she landed (for the pose: bent knees, then the salute)
## Things the game should show or play this frame; it empties them.
var said: Array[Dictionary] = []
var sounds: PackedStringArray = []
## A shape takes a moment to draw: when the finger starts drawing it while the gesture is due,
## its timing counts from that start, and the window stays open until the finger lifts.
var stroke_in := false
## The next move was drawn early (before its moment): she does it by herself at the right moment.
## Guillaume, 2026-12-13: "pas seulement quand le geste est dans le carré", the next one, earlier.
var armed := false
var armed_idx := -1
## Free training (Training): no cards and no score, the player asks for any move at any time.
var free := false
var queue: PackedStringArray = []   ## the moves asked for and not started yet, in order


func spd() -> float:
	return Rules.DIFFS[diff].spd


func tm() -> float:
	return Rules.DIFFS[diff].tol


static func card(d: Dictionary) -> Dictionary:
	var c := d.duplicate()
	c.merge({"done": false, "missed": false, "flash": 0.0, "was_in": false})
	return c


func current() -> Dictionary:
	return cards[idx] if idx < cards.size() else {}


func penalty(v: float, why: String) -> void:
	e_score = maxf(0.0, e_score - v)
	notes.append("%s : −%s" % [why, ("%.1f" % v).replace(".", ",")])


func say(text: String, color: Color = Color.WHITE) -> void:
	said.append({"text": text, "color": color})


func sound(name: String) -> void:
	sounds.append(name)


func wrong(cd: Dictionary, why := "Mauvais geste") -> void:
	cd.flash = 0.4
	penalty(0.3, why)
	say(why, Rules.BAD)
	sound("bad")


func good(text: String) -> void:
	say(text, Rules.GOLD)
	sound("good")


func finish(delay := 1.3) -> void:
	if phase == "done":
		return
	phase = "done"
	result_in = delay


func is_done() -> bool:
	return phase == "done"


func total() -> float:
	return d_score + e_score


## Ticks the routine. Subclasses do the apparatus part in _step().
func update(dt: float) -> void:
	t += dt
	land_t = land_t + dt if phase in ["landed", "done"] else 0.0
	for c: Dictionary in cards:
		if c.flash > 0.0:
			c.flash = maxf(0.0, c.flash - dt)
	if result_in > 0.0:
		result_in -= dt
	_step(dt)
	if armed:
		var cd := current()
		if cd.is_empty() or cd.done or idx != armed_idx or phase == "done":
			armed = false
		elif perfect_now():
			armed = false
			stroke_in = false
			gesture(cd.dir)


func _step(_dt: float) -> void:
	pass


func gesture(_dir: String) -> void:
	pass


## A gesture from the player. The right gesture for the next move, drawn before its moment, is
## kept ("Prête !") and done at the best moment; anything else goes to gesture() as before.
func input(dir: String) -> void:
	var cd := current()
	if not cd.is_empty() and dir == cd.dir and not timing_ok() and not stroke_in and can_arm():
		if not armed:
			armed = true
			armed_idx = idx
			say("Prête !", Rules.GOOD)
			sound("tap")
		return
	gesture(dir)


## True when the next move can be drawn in advance now (she is on her way to it).
func can_arm() -> bool:
	return false


## True at the best moment for the next move: where a move drawn in advance is done.
func perfect_now() -> bool:
	return in_window()


## A tap (no swipe). lx is the logical x of the finger (0-800).
func tap(_lx: float) -> void:
	pass


## Free training: the player asks for a move. False when it can't be kept.
func request(_key: String) -> bool:
	return false


## Free training: one short line saying what to do or what she is about to do.
func hint() -> String:
	return ""


## True while a gesture is due right now: the game slows time down a little (not on the floor,
## which follows the music).
func in_window() -> bool:
	return false


## True while a gesture done now would be on time (where the game starts a drawn shape's timing).
func timing_ok() -> bool:
	return in_window()


## How far she is through a figure in the air, 0..1; -1 when she is not in one (used by Juice).
func air_k() -> float:
	return -1.0


## May the game slow down for the beauty of a move now? An apparatus that follows the music says no
## while there are moves left to do on the beat.
func can_slow() -> bool:
	return true


## The finger touches the screen: a shape started now counts as on time.
func stroke_begin() -> void:
	stroke_in = Gestures.is_shape(str(current().get("dir", ""))) and timing_ok()


## The finger lifts (or draws for too long).
func stroke_end() -> void:
	stroke_in = false


## The pose the 3D gymnast should take. See Gymnast.apply().
func pose() -> Dictionary:
	return {}
