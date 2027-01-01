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

# ---- the music: every routine is played on the beat (Guillaume, 2027-01-01: "time the moves to
# music, like a rhythm game"). Each card has its `time` on `clock`, always a whole beat.
const PERFECT := 0.12               ## seconds from the beat, times the difficulty tolerance: perfect
const WINDOW := 0.3                 ## the same, for a gesture that still counts
var beat := 0.5                     ## seconds per beat (the game gives it to the music)
var clock := 0.0                    ## seconds since the song's first beat
## When the music plays, the game sets this to the music's own clock so the routine follows it.
var music_clock := -1.0
var song_cue := false               ## set when the song must start again now (the game clears it)
var last_beat := -1
var stroke_clock := 0.0             ## when the finger started drawing the current shape
var streak := 0                     ## perfect moves in a row: the music gets richer
var perfects := 0
var auto := false                   ## the move being done was drawn in advance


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


## True while the routine follows the music (not during the vault's run-up, nor in
## free training, where the player chooses when).
func musical() -> bool:
	return not free


## What the music plays now (a key of Music.MOODS).
func song() -> String:
	return kind


func window() -> float:
	return WINDOW * tm()


func perfect_window() -> float:
	return PERFECT * tm()


func near_beat() -> bool:
	var cd := current()
	return not cd.is_empty() and phase != "done" and musical() and absf(clock - cd.time) < window()


## Seconds between the gesture being made now and its beat (< 0: early). A drawn shape counts
## from the moment the finger started it.
func offset() -> float:
	return (stroke_clock if stroke_in else clock) - float(current().time)


## Rates a move done now against the beat: true when perfect. Not quite on it costs 0.1, and
## late past the window (where that is allowed) 0.2. A move drawn in advance costs nothing but is
## not "perfect" either: that is for the ones really done in rhythm.
func judge() -> bool:
	if auto:
		return false
	var d := absf(offset())
	if d <= perfect_window():
		perfects += 1
		streak += 1
		return true
	streak = 0
	if d > window():
		penalty(0.2, "Pas en rythme")
	else:
		penalty(0.1, "Presque en rythme")
	return false


## How many moves of the routine are played on the beat (the vault's take-off is not).
func timed_cards() -> int:
	return cards.size()


## The words and the sound for a move done: higher and brighter when it was on the beat.
func cheer(name: String, perfect: bool) -> void:
	say(name + (" : parfait !" if perfect else " !"), Rules.GOLD)
	sound("perfect" if perfect else "good")


## A duration stretched or cut a little so that something started now ends on a beat.
func to_beat(dur: float) -> float:
	var end := roundf((clock + dur) / beat) * beat
	if end - clock < dur * 0.75:
		end += beat
	return end - clock


## Advances the clock. It follows the music's gently, and ignores it if it is way off (no audio
## device, a stall). Without music it ticks.
func _tick_clock(dt: float) -> void:
	clock += dt
	if music_clock >= 0.0:
		var d := music_clock - clock
		if absf(d) < 0.25:
			clock += clampf(d, -0.02, 0.02)
	else:
		var b := floori(clock / beat)
		if b != last_beat:
			last_beat = b
			sound("tick" if b % 2 == 0 else "tock")


## Ticks the routine. Subclasses do the apparatus part in _step().
func update(dt: float) -> void:
	t += dt
	land_t = land_t + dt if phase in ["landed", "done"] else 0.0
	for c: Dictionary in cards:
		if c.flash > 0.0:
			c.flash = maxf(0.0, c.flash - dt)
	if result_in > 0.0:
		result_in -= dt
	if musical() and phase != "done":
		_tick_clock(dt)
	_step(dt)
	if armed:
		var cd := current()
		if cd.is_empty() or cd.done or idx != armed_idx or phase == "done":
			armed = false
		elif perfect_now():
			armed = false
			stroke_in = false
			auto = true
			gesture(cd.dir)
			auto = false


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


## True at the best moment for the next move (its beat): where a move drawn in advance is done.
func perfect_now() -> bool:
	return near_beat() and clock >= float(current().time) - 0.01


## A tap (no swipe). lx is the logical x of the finger (0-800).
func tap(_lx: float) -> void:
	pass


## Free training: the player asks for a move. False when it can't be kept.
func request(_key: String) -> bool:
	return false


## Free training: one short line saying what to do or what she is about to do.
func hint() -> String:
	return ""


## True while the game should slow time down a little for the gesture that is due. Never in the
## music, whose beat must stay steady: only on the vault's springboard.
func in_window() -> bool:
	return false


## True while a gesture done now would be on time (where the game starts a drawn shape's timing).
func timing_ok() -> bool:
	return near_beat()


## How far she is through a figure in the air, 0..1; -1 when she is not in one (used by Juice).
func air_k() -> float:
	return -1.0


## May the game slow down for the beauty of a move now? Not while there are moves left to do on the
## beat: only the last one (on the vault the landing is always still to come, so never there).
func can_slow() -> bool:
	return not musical() or idx >= cards.size()


## The finger touches the screen: a shape started now counts as on time.
func stroke_begin() -> void:
	stroke_in = Gestures.is_shape(str(current().get("dir", ""))) and timing_ok()
	stroke_clock = clock


## The finger lifts (or draws for too long).
func stroke_end() -> void:
	stroke_in = false


## The pose the 3D gymnast should take. See Gymnast.apply().
func pose() -> Dictionary:
	return {}
