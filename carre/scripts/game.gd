class_name Game
extends Node3D
## One track, four riders, one thumb. Put the thumb down to call the race; its place across the
## screen steers (middle: straight down, further out: a harder carve); pull it down to press the legs
## (pump a roller's back, or load for the push at the gate); lift it to jump. First home
## wins. A fall costs speed; a crash into a net is the end of the run (DNF).

enum { WAIT, COUNT, RUN, DONE }

const BEAT := 0.7             # the start's countdown, three of these (s)

const DEAD := 0.07            # half width of the middle that goes straight (of half a screen)
const FULL := 0.80            # a full carve from here out
const STEP := 1.0 / 60.0
const PULL := 58.0            # how far down the thumb goes for a full press (of the 1440 screen)
const PULL_DEAD := 14.0
const PERFECT := 0.10         # s round the gate's drop for a perfect push
const PUSH_LATE := 0.6        # after this there is nothing left to push for
const SAVE := "user://carre.json"

var course: Course
var mountain: Mountain
var resort: Resort
var keen := Keen.new()                # how finely the picture is drawn
var roam: Roam                 # out on the mountain; the rest of this class is the cross
var race: Race
var rider: Rider:             # the player's
	get: return race.mine()
var state := WAIT
var best := 0.0
var goofy := false            # the player's stance
var result := 0.0
var autoplay: Bot             # tests, tools and CARRE_AUTOPLAY=1
var line := PackedVector3Array()    # the way down so far: s, u, how clean

var snow: Snow
var scenery: Scenery
var woods: Woods
var bodies: Array[RiderBody] = []
var body: RiderBody:
	get: return bodies[race.me]
var net: Net
var called := false           # thumb down online, waiting for the others
var hurry := 0.0              # someone else is ready: seconds left to put the thumb down
var count := 0.0              # to the start
var powder: Powder
var sfx: Sfx
var hud: Hud
var lesson: Lesson            # learning to ride, else null
var taught := false           # been through it, or left it
var push := 0.0               # how good the last push at the gate was, 0 .. 1
var cam: Camera3D

var said := ""                # a word on the last push or pump, for the HUD
var said_at := -10.0
var good_pumps := 0           # so far, ever: the hint goes away once it is learnt

var _touches := {}            # finger -> place
var _rest := 0.0              # the height the thumb rests at: pulling down is measured from here
var _loaded := false          # pulled down before the gate dropped
var _early := false
var _pushed := false
var _pump := 0.0              # m/s from the press under way
var _kick := 0.0              # a burst of speed, opening the picture up
var _rumble := 0.0
var _order: Array[int] = []
var _lifted := false          # a thumb came up since the last step
var _dropped := false         # one went down
var _hop_key := false
var _acc := 0.0
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]    # the riders one step back, to draw between steps
var _aside := 0.0             # at the gate the camera looks at all four, not just the player
var _wide := 1.0              # and from further back
var _caught := 0.0            # since the crash into a net (s)
var _odd := false
var _look := 0.0
var _roll := 0.0
var _cam_at := Vector3.ZERO
var _shake := 0.0
var _t := 0.0


func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	course = Course.new()
	mountain = Mountain.new(course)
	race = Race.new(course)
	snow = Snow.new()
	add_child(snow)
	snow.setup(course, mountain)
	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup(course, mountain)
	woods = Woods.new()
	add_child(woods)
	woods.setup(mountain)
	resort = Resort.new()
	add_child(resort)
	resort.setup(mountain)
	for i in Race.SEATS:
		var b := RiderBody.new()
		b.seat = i
		b.jacket_color = Race.COLORS[i]
		b.board_color = Race.BOARDS[i]
		add_child(b)
		bodies.append(b)
	powder = Powder.new()
	add_child(powder)
	sfx = Sfx.new()
	add_child(sfx)
	cam = Camera3D.new()
	cam.near = 0.3
	cam.far = 9000.0
	add_child(cam)
	cam.make_current()
	net = Net.new()
	add_child(net)
	net.room.connect(_on_room)
	net.soon.connect(func(s: float) -> void: hurry = s)
	net.go.connect(_on_go)
	net.word.connect(func(a: Array) -> void: race.unpack(a))
	net.lost.connect(_on_lost)
	keen.setup(get_viewport())
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	roam = Roam.new()
	add_child(roam)
	roam.setup(self)
	_load()
	if OS.get_environment("CARRE_AUTOPLAY") == "1":
		autoplay = Bot.new()
		autoplay.link = 3.0
		autoplay.jumps = true
	wait()
	if autostart:
		enter_mountain()
		roam.draw_frame(0.0)      # the camera is in place before the first picture
	else:
		net.start(Course.stamp())
		draw_frame(0.0)
	hud.unveil()


## The day starts on the summit, nothing in the way (tests and tools of the cross set `autostart` false).
static var autostart := true


func enter_mountain(at := Vector2.INF, way := 0.0, v := 0.0) -> void:
	state = WAIT
	hud.root.visible = false
	net.leave()
	roam.open(at, way, v)


## Through the cross's start flags: its gate, countdown and race.
func enter_cross() -> void:
	hud.root.visible = true
	for b in bodies:
		b.visible = true
	net.start(Course.stamp())
	wait()


## Out of the race, onto the mountain from where it left the rider.
func leave_cross() -> void:
	if lesson:
		lesson = null
		taught = true
	var at := rider.pos
	var way := rider.dir
	if state == WAIT or rider.s < 20.0:
		enter_mountain(Vector2(-36, 4), 0.0, 3.0)       # beside the gate, not back through it
	else:
		enter_mountain(Vector2(at.x, at.z), way, minf(rider.speed, 8.0))


## Back to the top, standing at the start.
func wait() -> void:
	if lesson:
		lesson = null
		taught = true
		_save()
	race.solo = false
	state = WAIT
	called = false
	hurry = 0.0
	said_at = -10.0
	_ready_to_push()
	_caught = 0.0
	race.line_up()
	net.join()                    # the server answers with a room, if there is one
	_set_up()


func _ready_to_push() -> void:
	_loaded = false
	_early = false
	_pushed = false
	push = 0.0
	_pump = 0.0
	_kick = 0.0
	scenery.shut_gate()


# --- the lesson

func learn() -> void:
	if state != WAIT or called:
		return
	lesson = Lesson.new(self)
	race.solo = true
	put_at_gate()


## The player alone at `s`, riding at `v`.
func put(s: float, v: float) -> void:
	state = RUN
	race.clock = 10.0
	_pushed = true
	_pump = 0.0
	rider.reset()
	rider.place(s, v)
	_alone()


func put_at_gate() -> void:
	race.line_up(race.me)
	race.clock = 0.0
	_ready_to_push()
	_alone()
	_aside = -rider.u
	_wide = 1.0
	_count_down()


func _alone() -> void:
	race.out[race.me] = false
	snow.reset()
	powder.clear()
	_from[race.me] = rider.pos
	body.reset()
	_look = rider.dir
	_aside = 0.0
	_wide = 0.0
	_roll = 0.0
	_cam_at = Vector3.ZERO
	_lifted = false
	_hop_key = false
	_acc = 0.0
	hud.show_state()


## The end of it: up to the gate, for a race.
func learnt() -> void:
	wait()


## Is the player's hand on the game?
func hand() -> bool:
	return thumb_down() or autoplay != null or [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE].any(Input.is_physical_key_pressed)


func _set_up() -> void:
	_stances()
	line.clear()
	snow.reset()
	for i in Race.SEATS:
		_from[i] = race.riders[i].pos
		bodies[i].reset()
	powder.clear()
	_look = rider.dir
	_aside = -rider.u
	_wide = 1.0
	_roll = 0.0
	_cam_at = Vector3.ZERO
	_lifted = false
	_dropped = false
	hud.show_state()


## Thumb down at the gate: the countdown, or word to the others that we are ready.
func call_race() -> void:
	if state != WAIT or called:
		return
	if net.open():
		called = true
		net.call_ready()
		hud.show_state()
	else:
		_count_down()


func _count_down() -> void:
	state = COUNT
	count = BEAT * 3.0
	hud.show_state()


## Who sits where: at the gate a new line-up, in a race someone has left.
func _on_room(you: int, seats: Array, host: int) -> void:
	if state == WAIT:
		race.line_up(you, seats, host == you)
		_set_up()
	elif you == race.me:
		race.hosting = host == you
		for i in Race.SEATS:
			if not seats[i]:
				race.give_to_bot(i)


func _on_go() -> void:
	if state == WAIT:
		_count_down()


## The line dropped: the race goes on, with bots in the others' places.
func _on_lost() -> void:
	race.hosting = true
	for i in Race.SEATS:
		race.give_to_bot(i)
	hurry = 0.0
	if called and state == WAIT:
		_count_down()
	hud.show_state()


## The people in the race, the player included.
func people() -> int:
	return race.kind.count(Race.FAR) + 1


func drop_in() -> void:
	state = RUN
	race.go()
	scenery.drop_gate()
	if _early:
		race.push(race.me, -0.45)       # bounced off the gate
	elif _pushed:
		_give_push(1.0)                 # let go a hair before it dropped
	_lifted = false
	sfx.start()
	hud.show_state()


func _finish() -> void:
	state = DONE
	_save()
	hud.record = false
	if race.out[race.me]:
		result = 0.0
		hud.show_state()
		return
	result = race.times[race.me]
	hud.record = best == 0.0 or result < best
	if hud.record:
		best = result
		_save()
	hud.show_state()


func _save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"best": best, "track": Course.stamp(), "goofy": goofy, "pumps": good_pumps, "coached": taught, "ridden": roam.learnt, "medals": roam.tasks.pack(), "fine": keen.scale, "huts": roam.huts.pack(),
			"marker": [roam.marker.x, roam.marker.z, roam.marker_name] if roam.marker != Vector3.INF else []}))


## Regular (left foot in front) or goofy (right foot).
func switch_stance() -> void:
	goofy = not goofy
	_save()
	_stances()
	hud.show_state()


func _stances() -> void:
	race.goofy[race.me] = goofy


func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary:
			goofy = bool(d.get("goofy", false))
			taught = bool(d.get("coached", false))
			good_pumps = int(d.get("pumps", 0))
			roam.learnt = int(d.get("ridden", 0))
			keen.take(float(d.get("fine", 0.0)))
			if d.get("medals") is Dictionary:
				roam.tasks.unpack(d.medals)
			if d.get("huts") is Array:
				roam.huts.unpack(d.huts)
			if d.get("marker") is Array and d.marker.size() == 3:
				roam.mark(Vector3(float(d.marker[0]), 0, float(d.marker[1])), str(d.marker[2]))
			if int(d.get("track", 0)) == Course.stamp():
				best = float(d.get("best", 0.0))


# --- the thumb

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
			_rest = e.position.y
			_order.erase(e.index)
			_order.append(e.index)
			_dropped = true
		else:
			_touches.erase(e.index)
			_order.erase(e.index)
			if _order.is_empty() and (state == RUN or roam.active):
				_lifted = true
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE, KEY_UP, KEY_W:
				if state == RUN or roam.active:
					_hop_key = true
				elif state == WAIT:
					_dropped = true
			KEY_R:
				if not roam.active:
					wait()
			KEY_M:
				if roam.active:
					roam.hud._map_button.pressed.emit()
			KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D:
				if state == WAIT:
					_dropped = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if roam.active and roam.state == Roam.MAP:
			roam.close_map()
		elif roam.active:
			get_tree().quit()
		elif state == WAIT:
			leave_cross()
		else:
			wait()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touches.clear()
		_order.clear()


## The thumb came up (or the jump key went down) since this was last asked.
func take_lift() -> bool:
	var was := _lifted or _hop_key
	_lifted = false
	_hop_key = false
	return was


## And: it came down.
func take_drop() -> bool:
	var was := _dropped
	_dropped = false
	return was


func keyed() -> bool:
	return [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D].any(Input.is_physical_key_pressed)


## The arrows in the air: x a spin, y a flip forward.
func keyed_air() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)))


func thumb_at() -> Vector2:
	return _touches[_order[-1]]


func thumb_down() -> bool:
	return not _order.is_empty()


## Where the thumb is, -1 .. 1 of the screen's half width.
func thumb() -> float:
	if _order.is_empty():
		return 0.0
	var w := get_viewport().get_visible_rect().size.x
	return clampf((_touches[_order[-1]].x - w * 0.5) / (w * 0.5), -1.0, 1.0)


## How far the thumb is pulled down from where it rests, 0 .. 1.
func press() -> float:
	if autoplay:
		return autoplay.press(rider) if state >= RUN else 0.0
	if thumb_down():
		return clampf((_touches[_order[-1]].y - _rest - PULL_DEAD) / (PULL - PULL_DEAD), 0.0, 1.0)
	return 1.0 if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S) else 0.0


## The resting height follows the thumb: at once upwards, slowly downwards (a tired thumb slides).
func _settle_thumb(dt: float) -> void:
	if thumb_down():
		var y: float = _touches[_order[-1]].y
		_rest = minf(_rest, y) if state == COUNT else minf(lerpf(_rest, y, 1.0 - exp(-0.35 * dt)), y)


## The push at the gate: pull down while it counts, let go (up) as the gate drops.
func _gate_push() -> void:
	if _pushed:
		return
	var p := press()
	if p > 0.6 and (state == COUNT or race.clock < 0.05):
		_loaded = true
	elif _loaded and p < 0.35:
		_pushed = true
		if state == COUNT and count > PERFECT:
			_early = true
			say("TOO EARLY")
			_vibrate(40)
		elif state == RUN:
			_give_push(1.0 - clampf((race.clock - PERFECT) / (PUSH_LATE - PERFECT), 0.0, 1.0))
	elif state == RUN and race.clock > PUSH_LATE:
		_pushed = true
		if _loaded:
			say("TOO LATE")


func _give_push(how: float) -> void:
	push = how
	race.push(race.me, how)
	_kick = maxf(_kick, how)
	say("PERFECT START" if how > 0.99 else ("GOOD START" if how > 0.5 else "LATE START"))
	sfx.push(how)
	_vibrate(int(20 + 40 * how))


func say(what: String) -> void:
	said = what
	said_at = _t


static func steer_at(o: float) -> float:
	return signf(o) * clampf((absf(o) - DEAD) / (FULL - DEAD), 0.0, 1.0)


func steer() -> float:
	if lesson:                    # a helping hand keeps a beginner on the track
		return lerpf(steer_thumb(), lesson.hint.steer(rider), lesson.help)
	return steer_thumb()


## What the player steers.
func steer_thumb() -> float:
	if autoplay:
		return autoplay.steer(rider)
	if thumb_down():
		return steer_at(thumb())
	return float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) \
		- float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))


# --- each frame

func _process(dt: float) -> void:
	keen.frame(dt)
	if roam.active:
		roam.frame(dt)
		return
	hurry = maxf(hurry - dt, 0.0)
	if lesson:
		lesson.frame(dt)
	if state == WAIT and (_dropped or autoplay):
		if taught or autoplay:
			call_race()
		else:
			learn()
	elif state == COUNT:
		_settle_thumb(dt)
		_gate_push()
		var beat := ceili(count / BEAT)
		count -= dt * (lesson.pace() if lesson else 1.0)
		if ceili(count / BEAT) != beat:
			sfx.beep(count <= 0.0)
		if count <= 0.0:
			drop_in()
	_dropped = false
	_acc = minf(_acc + dt * (lesson.pace() if lesson else 1.0), 0.1)
	while _acc >= STEP:
		_acc -= STEP
		step()
	draw_frame(dt)


func step() -> void:
	if roam.active or state == WAIT or state == COUNT:
		return
	for i in Race.SEATS:
		_from[i] = race.riders[i].pos
	var pop := _lifted or _hop_key or (autoplay != null and autoplay.pop(rider))
	if lesson and not lesson.may_jump():
		pop = false
	_lifted = false
	_hop_key = false
	_settle_thumb(STEP)
	_gate_push()
	# until the push is over the pulled thumb belongs to the gate
	race.step(STEP, steer(), pop, press() if race.clock > PUSH_LATE else 0.0)
	_count_pump()
	if lesson:
		lesson.tick(STEP)
	net.tell(race, STEP)
	powder.tick(STEP)
	_odd = not _odd
	for i in Race.SEATS:
		var r := race.riders[i]
		var me := i == race.me
		if race.solo and not me:
			continue
		if r.pos.distance_to(_from[i]) > 3.0:
			_from[i] = r.pos
		if me or absf(r.s - rider.s) < 90.0:
			powder.from(r, STEP, 1.0 if me else 0.4)
		bodies[i].pose(r, r.pos, STEP)
	if rider.speed > 0.3 or rider.air:
		snow.press(rider)
	# the others' lines, two riders a step to keep it light
	for i in Race.SEATS:
		if not race.solo and i != race.me and (i % 2 == 0) == _odd:
			snow.press(race.riders[i], rider)
	sfx.ride(rider, STEP, true)
	if rider.landed > 2.0:
		_shake = maxf(_shake, clampf(rider.landed / 10.0, 0.0, 1.0))
		_vibrate(int(12 + rider.landed * 3.0))
	if rider.netted > 1.5:
		_shake = maxf(_shake, 0.6)
		_vibrate(30)
	if rider.bumped > 0.8:
		_shake = maxf(_shake, clampf(rider.bumped / 8.0, 0.2, 0.8))
		_vibrate(25)
	if rider.down > Rider.DOWN_TIME - 0.001 and _caught <= STEP:
		_shake = 1.0
		_vibrate(80)
	_rumble_step(rider, STEP)
	if state == RUN and not lesson:
		line.append(Vector3(rider.s, rider.u, 1.0 if rider.air else 0.0))
		if race.out[race.me]:
			_caught += STEP
			if _caught > 1.5:
				_finish()
		elif rider.finished():
			_finish()
	race.settle()


## A press that is over: did it pay?
func _count_pump() -> void:
	_pump += rider.pumped
	_kick = minf(_kick + maxf(rider.pumped, 0.0) * 0.35 + rider.dropped * 0.2, 1.0)
	if rider.pumped == 0.0 and rider.press < 0.3:
		if _pump > 0.45:
			good_pumps += 1
			sfx.push(0.5)
			_vibrate(18)
		_pump = 0.0


func _vibrate(ms: int, hard := 0.5) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(hard, 0.05, 1.0))


## The snow under the board, felt: a fine buzz that quickens with speed and hardens with the edge.
func _rumble_step(rider: Rider, dt: float) -> void:
	if rider.air or rider.down > 0.0 or rider.speed < 6.0:
		return
	_rumble -= dt * lerpf(4.0, 11.0, clampf(rider.speed / 26.0, 0.0, 1.0))
	if _rumble <= 0.0:
		_rumble = 1.0
		var bite := clampf(absf(rider.side) / Rider.GRIP + absf(rider.slip), 0.0, 1.0)
		var hard := 0.05 + 0.4 * bite + 0.25 * absf(rider.pumped) / STEP / 8.0
		if hard > 0.12:
			_vibrate(12, hard)


func draw_frame(dt: float) -> void:
	_t += dt
	var k := clampf(_acc / STEP, 0.0, 1.0)
	var at := _from[race.me].lerp(rider.pos, k)
	snow.draw(at)
	resort.tick(dt, cam.position)
	for i in Race.SEATS:
		# the board runs inside the line it presses
		var r := race.riders[i]
		var sink := 0.0 if r.air else r.depth() * lerpf(0.25, 0.6, smoothstep(0.12, 0.4, r.depth()))
		bodies[i].goofy = race.goofy[i]
		bodies[i].pose(r, _from[i].lerp(r.pos, k) - r.normal() * sink, 0.0)
	_camera(at, dt)
	snow.ahead = Vector2(sin(_look), -cos(_look))
	snow.look(cam)
	for i in Race.SEATS:              # nobody's back fills the picture
		bodies[i].visible = i == race.me or not race.solo and bodies[i].position.distance_to(cam.position) > 5.2
	hud.refresh(dt)


func _camera(at: Vector3, dt: float) -> void:
	var fast := smoothstep(6.0, 27.0, rider.speed)
	# look down the track more than along the board: the rider swings across the picture
	var want := lerp_angle(rider.dir, course.at(course.ch, minf(rider.s + 14.0, course.length)), 0.45)
	if state != RUN and rider.speed < 1.0:
		want = course.at(course.ch, rider.s)
	_look = lerp_angle(_look, want, 1.0 - exp(-4.2 * dt))
	var f := Vector3(sin(_look), 0, -cos(_look))
	_kick = maxf(_kick - dt * 1.5, 0.0)
	var burst := smoothstep(0.0, 1.0, _kick)
	# faster: closer to the snow and wider open; a burst of speed leaves the camera behind for a moment
	var back := lerpf(8.0, 6.7, fast) + 3.8 * _wide + 0.9 * burst
	var up := lerpf(6.4, 4.7, fast) + 1.2 * _wide
	if state == RUN:
		_aside *= exp(-2.5 * dt)
		_wide *= exp(-2.0 * dt)
	at += Vector3(-f.z, 0, f.x) * _aside
	var spot := at - f * back
	# above the rider, and above the snow behind them
	spot.y = maxf(at.y + up, course.height(spot.x, spot.z) + lerpf(3.4, 2.7, fast))
	if _cam_at == Vector3.ZERO:
		_cam_at = spot
	_cam_at.x = spot.x
	_cam_at.z = spot.z
	_cam_at.y = lerpf(_cam_at.y + rider.vel.y * dt * (1.0 if state >= RUN else 0.0), spot.y, 1.0 - exp(-7.0 * dt))
	_shake = maxf(_shake - dt * 2.6, 0.0)
	var j := (0.022 * fast * fast + 0.02 * absf(rider.slip)) * (0.0 if rider.air or state != RUN else 1.0) + 0.16 * _shake * _shake
	cam.position = _cam_at + Vector3(sin(_t * 47.0), sin(_t * 61.0 + 1.0), 0) * j
	var ahead := at + f * lerpf(6.0, 10.0, fast)
	ahead.y = lerpf(at.y, course.height(ahead.x, ahead.z), 0.75) + 0.4
	_roll = lerpf(_roll, -rider.side / Rider.GRIP * 0.14, 1.0 - exp(-4.5 * dt))
	cam.look_at(ahead)
	cam.rotate_object_local(Vector3.BACK, _roll)
	cam.fov = lerpf(cam.fov, lerpf(66.0, 91.0, fast) + 7.0 * burst, 1.0 - exp(-5.0 * dt)) if state >= RUN else 66.0
