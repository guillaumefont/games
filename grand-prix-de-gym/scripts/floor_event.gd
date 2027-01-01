class_name FloorEvent
extends GymEvent
## Sol: a routine in music. Cards come in on a track; swipe when a card reaches the frame, on the beat.
## The gymnast tumbles across the 12 m square like in a real routine: she dances, takes a short run-up
## that ends right on the beat, and after a round-off or a back handspring she carries on backward along
## the same line (see _plan).

## Half the side of the square, in the floor's own units (Gymnast.SF metres each).
const HALF := 140.0
const CORNER := 1.55         ## where she starts, and how far out she goes (metres from the centre)
const RUN_UP := 0.85         ## metres
const RUN_SPEED := 2.2
## Per figure of Rules.FLOOR_EL: [forward, backward figure of Moves, seconds at 0.6 s a beat, metres].
const FIGURES := {
	"rondade": ["roundoff", "", 1.0, 1.25],
	"flicflac": ["", "flicflac", 1.0, 1.1],
	"sautmains": ["handspring", "", 1.0, 1.3],
	"salto": ["salto", "salto_b", 0.95, 1.0],
	"vrille": ["twist", "twist_b", 1.0, 1.1],
	"double": ["double", "double_b", 1.12, 1.15],
}
const WINDOW := 0.22        ## seconds either side of the beat, times the difficulty tolerance
const PERFECT := 0.09

var beat := 0.6
var clock := 0.0
## When the music plays, the game sets this to the music's own clock so the cards follow the music.
var music_clock := -1.0
var last_beat := -1
var pos := Vector2(-CORNER, CORNER)     ## where she is (metres, x and z)
var facing := 0.0
var free_at := 0.0                       ## when she finished her last figure
var anim: Dictionary = {}
var end_time := 0.0
var stroke_clock := 0.0     ## when the finger started drawing the current shape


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
	_plan()
	end_time = cards[-1].time + 2.0 * beat


## Does this figure go backward? After a round-off or a back handspring she carries on backward.
static func _backward(key: String, before: String) -> bool:
	var f: Array = FIGURES[key]
	return f[0] == "" or (f[1] != "" and before in ["rondade", "flicflac"])


## Places every figure on the square: the ones that follow each other stay on one line, a new line
## goes toward the farthest corner.
func _plan() -> void:
	var p := pos
	var dir := Vector2.ZERO
	for i in cards.size():
		var c := cards[i]
		c.back = _backward(c.key, cards[i - 1].key if i > 0 else "")
		var need: float = FIGURES[c.key][3] + (0.0 if c.back else RUN_UP)
		if not c.back:
			for n in range(i + 1, cards.size()):
				if not _backward(cards[n].key, cards[n - 1].key):
					break
				need += FIGURES[cards[n].key][3]
		dir = _line(p, dir, need)
		_lay(c, p, dir)
		p = c.to
	facing = cards[0].yaw


## The way to go from p with `need` metres to cover: straight on if there is room.
static func _line(p: Vector2, dir: Vector2, need: float) -> Vector2:
	if dir != Vector2.ZERO and _inside(p + dir * need):
		return dir
	var far := 0.0
	for corner: Vector2 in [Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1)]:
		var d := corner * CORNER - p
		if d.length() > far + 0.01:
			far = d.length()
			dir = d / far
	return dir


## Where this figure starts (`at`, after the run-up), ends (`to`) and goes (`yaw`).
static func _lay(c: Dictionary, p: Vector2, dir: Vector2) -> void:
	c.figure = FIGURES[c.key][1 if c.back else 0]
	c.at = p if c.back else p + dir * RUN_UP
	c.to = c.at + dir * float(FIGURES[c.key][3])
	c.yaw = -atan2(dir.y, dir.x)


static func _inside(p: Vector2) -> bool:
	return maxf(absf(p.x), absf(p.y)) <= CORNER + 0.15


func timing_ok() -> bool:
	return near_beat()


func stroke_begin() -> void:
	super.stroke_begin()
	stroke_clock = clock


func gesture(dir: String) -> void:
	var cd := current()
	if cd.is_empty() or phase != "play":
		return
	# a drawn shape is on the beat when it starts on the beat
	var d: float = (stroke_clock if stroke_in else clock) - cd.time
	if d < -0.7:
		return
	if dir != cd.dir:
		wrong(cd)
		return
	if absf(d) > WINDOW * tm():
		cd.flash = 0.4
		penalty(0.2, "Pas en rythme")
		say("Trop tôt !", Rules.BAD)
		sound("bad")
		return
	var perfect := absf(d) <= PERFECT * tm()
	if not perfect:
		penalty(0.1, "Presque en rythme")
	cd.done = true
	idx += 1
	stroke_in = false
	d_score += float(cd.val)
	good(cd.name + (" parfaite !" if perfect else " !"))
	_start_move(cd)


## Starts this figure where she is (a card placed by _lay).
func _start_move(cd: Dictionary) -> void:
	if anim.has("figure"):
		_end_figure()
	var from := _idle_spot(cd)
	anim = {"type": cd.anim, "figure": cd.figure, "t": 0.0, "dur": float(FIGURES[cd.key][2]) * beat / 0.6,
		"from": from, "to": from + (cd.to - cd.at), "yaw": cd.yaw}


func _end_figure() -> void:
	pos = anim.to
	# a figure that ends backward leaves her with her back to where she was going
	facing = float(anim.yaw) + deg_to_rad(float(Moves.MOVES[anim.figure][-1][3]))
	free_at = clock
	anim = {}


## The figure she is getting ready for.
func coming() -> Dictionary:
	return current()


## When she starts running for the next card, so that she gets there on the beat.
func _run_start(cd: Dictionary) -> float:
	return maxf(free_at, cd.time - maxf(0.12, pos.distance_to(cd.at) / RUN_SPEED))


## Where she is while she waits or runs for that card.
func _idle_spot(cd: Dictionary) -> Vector2:
	var t0 := _run_start(cd)
	return pos.lerp(cd.at, clampf((clock - t0) / maxf(0.05, cd.time - t0), 0.0, 1.0))


func air_k() -> float:
	if anim.is_empty() or anim.type not in ["high", "twist", "double"]:
		return -1.0
	return Moves.air_k(anim.figure, anim.t / anim.dur)


## Only the last move: before it, the routine follows the music.
func can_slow() -> bool:
	return idx >= cards.size()


func can_arm() -> bool:
	return phase == "play"


func perfect_now() -> bool:
	var cd := current()
	return not cd.is_empty() and phase == "play" and clock >= cd.time - PERFECT * tm() * 0.5


func near_beat() -> bool:
	var cd := current()
	return not cd.is_empty() and phase == "play" and absf(clock - cd.time) < WINDOW * tm()


func _step(dt: float) -> void:
	if phase != "play":
		return
	clock += dt
	if music_clock >= 0.0:
		# follow the music's clock gently; ignore it if it is way off (no audio device, a stall)
		var d := music_clock - clock
		if absf(d) < 0.25:
			clock += clampf(d, -0.02, 0.02)
	else:
		var b := floori(clock / beat)
		if b != last_beat:
			last_beat = b
			sound("tick" if b % 2 == 0 else "tock")
	if not anim.is_empty():
		anim.t += dt
		if anim.t >= anim.dur:
			_end_figure()
	var cd := current()
	if not cd.is_empty() and clock > cd.time + WINDOW * tm() and not stroke_in:
		if anim.is_empty():
			pos = _idle_spot(cd)
			facing = cd.yaw
			free_at = clock
		cd.done = true
		cd.missed = true
		idx += 1
		penalty(0.3, cd.name + " ratée")
		say("Raté !", Rules.BAD)
		sound("bad")
	if clock > end_time and anim.is_empty():
		say("Salut final !", Rules.GOOD)
		finish(1.3)


func pose() -> Dictionary:
	if anim.has("figure"):
		return Moves.ground(anim.figure, anim.t / anim.dur, anim.from, anim.to, anim.yaw)
	if phase != "play":
		# the final salute, turned toward the public
		var since := land_t
		return Moves.still(Moves.blend("up", "salute", since * 2.0), pos.x, pos.y, lerp_angle(facing, -PI / 2.0, smoothstep(0.0, 0.5, since)))
	# dancing on the music
	var w := 0.5 + 0.5 * sin(clock * PI / beat)
	var j := Moves.mix(Moves.blend("up", "danceL", (clock - free_at) * 4.0), Moves.shape("danceR"), smoothstep(0.0, 1.0, w) * clampf((clock - free_at) * 4.0, 0.0, 1.0))
	var cd := coming()
	if cd.is_empty():
		return Moves.still(j, pos.x, pos.y, facing)
	var t0 := _run_start(cd)
	var at := _idle_spot(cd)
	var run: float = pos.distance_to(cd.at)
	var heading := facing
	if run > 0.1:
		heading = -atan2(cd.at.y - pos.y, cd.at.x - pos.x)
		heading = lerp_angle(facing, heading, smoothstep(t0 - 0.25, t0 + 0.08, clock))
		j = Moves.mix(j, Moves.gait(pos.distance_to(at), true, Moves.shape("stand")), smoothstep(t0 - 0.05, t0 + 0.08, clock))
	# the last moment before the beat: into the figure's first shape, turned the right way
	var ready := smoothstep(cd.time - 0.14, cd.time, clock)
	var start: Array = Moves.MOVES[cd.figure][0]
	heading = lerp_angle(heading, float(cd.yaw) + deg_to_rad(float(start[3])), ready if run > 0.1 else smoothstep(cd.time - 0.5, cd.time - 0.1, clock))
	return Moves.still(Moves.mix(j, Moves.shape(start[1]), ready), at.x, at.y, heading)
