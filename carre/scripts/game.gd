class_name Game
extends Node3D
## One track, one rider, one thumb. Put the thumb down to drop in; its place across the screen
## steers (middle: straight down, further out: a harder carve); lift it to jump. Only the time
## counts. A fall costs speed, not the run.

enum { WAIT, RUN, DONE }

const DEAD := 0.07            # half width of the middle that goes straight (of half a screen)
const FULL := 0.80            # a full carve from here out
const STEP := 1.0 / 60.0
const SAVE := "user://carre.json"

var course: Course
var rider: Rider
var state := WAIT
var best := 0.0
var result := 0.0
var autoplay: Bot             # tests, tools and CARRE_AUTOPLAY=1
var line := PackedVector3Array()    # the way down so far: s, u, how clean

var snow: Snow
var body: RiderBody
var powder: Powder
var sfx: Sfx
var hud: Hud
var cam: Camera3D

var _touches := {}            # finger -> x
var _order: Array[int] = []
var _lifted := false          # a thumb came up since the last step
var _dropped := false         # one went down
var _hop_key := false
var _acc := 0.0
var _from := Vector3.ZERO     # the rider's place one step back, to draw between steps
var _look := 0.0
var _roll := 0.0
var _cam_at := Vector3.ZERO
var _shake := 0.0
var _t := 0.0
var _buzz := 0.0


func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	course = Course.new()
	rider = Rider.new(course)
	snow = Snow.new()
	add_child(snow)
	snow.setup(course)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.setup(course)
	body = RiderBody.new()
	add_child(body)
	powder = Powder.new()
	add_child(powder)
	sfx = Sfx.new()
	add_child(sfx)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	_load()
	if OS.get_environment("CARRE_AUTOPLAY") == "1":
		autoplay = Bot.new()
		autoplay.link = 3.0
		autoplay.jumps = true
	wait()


## Back to the top, standing at the start.
func wait() -> void:
	state = WAIT
	rider.reset()
	_from = rider.pos
	line.clear()
	snow.reset()
	body.reset()
	powder.clear()
	_look = rider.dir
	_roll = 0.0
	_cam_at = Vector3.ZERO
	_lifted = false
	_dropped = false
	hud.show_state()


func drop_in() -> void:
	state = RUN
	rider.speed = 5.0
	_lifted = false
	sfx.start()
	hud.show_state()


func _finish() -> void:
	state = DONE
	result = rider.time
	hud.record = best == 0.0 or result < best
	if hud.record:
		best = result
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"best": best, "track": Course.stamp()}))
	hud.show_state()


func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary and int(d.get("track", 0)) == Course.stamp():
			best = float(d.get("best", 0.0))


# --- the thumb

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position.x
			_order.erase(e.index)
			_order.append(e.index)
			_dropped = true
		else:
			_touches.erase(e.index)
			_order.erase(e.index)
			if _order.is_empty() and state == RUN:
				_lifted = true
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position.x
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE, KEY_UP, KEY_W:
				if state == RUN:
					_hop_key = true
				else:
					_dropped = true
			KEY_R:
				wait()
			KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D:
				if state == WAIT:
					_dropped = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == WAIT:
			get_tree().quit()
		else:
			wait()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touches.clear()
		_order.clear()


func thumb_down() -> bool:
	return not _order.is_empty()


## Where the thumb is, -1 .. 1 of the screen's half width.
func thumb() -> float:
	if _order.is_empty():
		return 0.0
	var w := get_viewport().get_visible_rect().size.x
	return clampf((_touches[_order[-1]] - w * 0.5) / (w * 0.5), -1.0, 1.0)


static func steer_at(o: float) -> float:
	return signf(o) * clampf((absf(o) - DEAD) / (FULL - DEAD), 0.0, 1.0)


func steer() -> float:
	if autoplay:
		return autoplay.steer(rider)
	if thumb_down():
		return steer_at(thumb())
	return float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) \
		- float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))


# --- each frame

func _process(dt: float) -> void:
	if state == WAIT and (_dropped or autoplay):
		drop_in()
	_dropped = false
	_acc = minf(_acc + dt, 0.1)
	while _acc >= STEP:
		_acc -= STEP
		step()
	draw_frame(dt)


func step() -> void:
	if state == WAIT:
		return
	_from = rider.pos
	var pop := _lifted or _hop_key or (autoplay != null and autoplay.pop(rider))
	_lifted = false
	_hop_key = false
	if state == DONE:
		# coast to a stop across the run-out
		rider.step(STEP, 0.75 if rider.speed > 3.0 else 0.0)
		rider.speed = move_toward(rider.speed, 0.0, 5.0 * STEP)
	else:
		rider.step(STEP, steer(), pop)
	if rider.pos.distance_to(_from) > 3.0:
		_from = rider.pos
	if rider.speed > 0.3 or rider.air:
		snow.press(rider)
	powder.from(rider, STEP)
	sfx.ride(rider, STEP, true)
	body.pose(rider, rider.pos, STEP)
	if rider.landed > 2.0:
		_shake = maxf(_shake, clampf(rider.landed / 10.0, 0.0, 1.0))
		_vibrate(int(12 + rider.landed * 3.0))
	if rider.netted > 1.5:
		_shake = maxf(_shake, 0.6)
		_vibrate(30)
	if rider.down > Rider.DOWN_TIME - 0.001:
		_shake = 1.0
		_vibrate(80)
	_buzz -= STEP
	if absf(rider.side) > Rider.GRIP * 0.6 and _buzz <= 0.0:
		_buzz = 0.11
		_vibrate(8)
	if state == RUN:
		line.append(Vector3(rider.s, rider.u, 1.0 if rider.air else 0.0))
		if rider.finished():
			_finish()


func _vibrate(ms: int) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, 0.5)


func draw_frame(dt: float) -> void:
	_t += dt
	var at := _from.lerp(rider.pos, clampf(_acc / STEP, 0.0, 1.0))
	snow.draw(at)
	# the board runs inside the line it presses
	var sink := 0.0 if rider.air else rider.depth() * lerpf(0.25, 0.6, smoothstep(0.12, 0.4, rider.depth()))
	body.pose(rider, at - rider.normal() * sink, 0.0)
	_camera(at, dt)
	hud.refresh(dt)


func _camera(at: Vector3, dt: float) -> void:
	var fast := smoothstep(6.0, 27.0, rider.speed)
	# look down the track more than along the board: the rider swings across the picture
	var want := lerp_angle(rider.dir, course.at(course.ch, minf(rider.s + 14.0, course.length)), 0.45)
	if state != RUN and rider.speed < 1.0:
		want = course.at(course.ch, rider.s)
	_look = lerp_angle(_look, want, 1.0 - exp(-4.2 * dt))
	var f := Vector3(sin(_look), 0, -cos(_look))
	var back := lerpf(8.0, 7.4, fast)
	var up := lerpf(6.4, 5.4, fast)
	var spot := at - f * back
	# above the rider, and above the snow behind them
	spot.y = maxf(at.y + up, course.height(spot.x, spot.z) + lerpf(3.4, 3.0, fast))
	if _cam_at == Vector3.ZERO:
		_cam_at = spot
	_cam_at.x = spot.x
	_cam_at.z = spot.z
	_cam_at.y = lerpf(_cam_at.y + rider.vel.y * dt * (1.0 if state != WAIT else 0.0), spot.y, 1.0 - exp(-7.0 * dt))
	_shake = maxf(_shake - dt * 2.6, 0.0)
	var j := 0.012 * fast * (0.0 if rider.air else 1.0) + 0.16 * _shake * _shake
	cam.position = _cam_at + Vector3(sin(_t * 47.0), sin(_t * 61.0 + 1.0), 0) * j
	var ahead := at + f * lerpf(6.0, 10.0, fast)
	ahead.y = lerpf(at.y, course.height(ahead.x, ahead.z), 0.75) + 0.4
	_roll = lerpf(_roll, -rider.side / Rider.GRIP * 0.09, 1.0 - exp(-4.0 * dt))
	cam.look_at(ahead)
	cam.rotate_object_local(Vector3.BACK, _roll)
	cam.fov = lerpf(cam.fov, lerpf(66.0, 86.0, fast), 1.0 - exp(-3.0 * dt)) if state != WAIT else 66.0
