extends Node3D
## The main scene: the domain map (home screen), then the mountain in third person. The
## skier free rides from the summit; going through an open piste's start gate starts its
## challenge; at the village a lift takes them back up to the summit plateau.
## Steering is one finger: rest it in the middle of the screen to ski straight, move it out to
## the side to turn, the further out the sharper; let go and the skis come back to the fall
## line. Keys: Left/A, Right/D, Esc to pause.
##
## Saves progress to user://poudreuse.json. `autoplay` lets the bot ski (tools, tests).

const SAVE_PATH := "user://poudreuse.json"
## Camera far behind and high above (Guillaume, 2026-12-20: "much further from the
## character", then "even higher, I want to feel the slope"): the horizon stays level and the
## camera looks down past the skier, so the mountain is seen dropping away below.
const CAM_BACK := 17.0
const CAM_UP := 21.0           # above the skier (the snow behind is ~10 m higher on this slope)
const LOOK_AHEAD := 12.0
const LOOK_DOWN := 4.0         # the look point sits this far below the skier
## Progressive steering: a finger within DEAD of the centre (as a fraction of half the
## screen) skis straight; the turn grows linearly to full at FULL of the way to the edge.
const DEAD := 0.08
const FULL := 0.85
const CAM_TURN := 2.6          # 1/s, how fast the camera swings round behind the skis
const END_DELAY := 1.4

enum State { MAP, FREE, RUN, END, LIFT, PAUSE }

const LIFT_TIME := 5.0         # the ride up, "a bit like a teleport"
const VILLAGE_Z := Domain.LENGTH - 25.0

var domain := Domain.new()
var progress := Progress.new()
var state := State.MAP
var skier: Skier
var run: Run                   # null while free riding
var autoplay := false
var bot := Bot.new()
var world: World
var body: SkierBody
var cam: Camera3D
var hud: Hud
var map: MapView
var _touches := {}             # touch index -> x
var _order: Array = []         # touch indices, newest last
var _cam_dir := Vector3(0, 0, 1)
var _end_t := 0.0
var _opened: Array = []
var _t := 0.0
var _paused_from := State.FREE
var _lift: Array = []          # the lift being ridden
var _lift_t := 0.0
var _closed_msg := 0.0


func _ready() -> void:
	_load()
	world = World.new()
	world.name = "World"
	add_child(world)
	world.build(domain, progress)
	body = SkierBody.new()
	body.name = "Skier"
	add_child(body)
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.3
	cam.far = World.VIEW + 80.0
	cam.current = true
	add_child(cam)
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = Hud.new()
	hud.top_inset = _safe_top()
	hud.bottom_inset = _safe_bottom()
	ui.add_child(hud)
	hud.pause_pressed.connect(_pause)
	hud.again_pressed.connect(_again)
	hud.map_pressed.connect(show_map)
	map = MapView.new()
	map.top_inset = _safe_top()
	ui.add_child(map)
	map.setup(domain, progress)
	map.play.connect(go_to_gate)
	var updater := Updater.new()
	updater.name = "Updater"
	updater.before_restart = _save
	add_child(updater)
	map.set_updater(updater)
	autoplay = OS.get_environment("POUDREUSE_AUTOPLAY") == "1"
	skier = Skier.new(domain, Domain.SPAWN, 3.0)
	show_map()


func show_map() -> void:
	state = State.MAP
	run = null
	world.set_course({})
	hud.hide_result()
	hud.visible = false
	map.visible = true
	map.select(map.selected)
	if not _opened.is_empty():
		map.reveal(_opened)
		_opened = []
	# a still view above the selected piste's start gate behind the map
	var p := domain.piste(map.selected)
	if not p.is_empty():
		skier = Skier.at_gate(domain, p, 30.0)
		_snap_camera()


## From the map: stand a little above piste `id`'s start gate, free riding; going through the
## gate starts the challenge.
func go_to_gate(id: String) -> void:
	var p := domain.piste(id)
	if p.is_empty() or not progress.is_open(id):
		return
	skier = Skier.at_gate(domain, p, 30.0)
	_free()


## Free riding from wherever the skier is.
func _free() -> void:
	run = null
	world.set_course({})
	map.visible = false
	hud.visible = true
	hud.start_free()
	_touches.clear()
	_order.clear()
	state = State.FREE
	_snap_camera()


## The challenge of piste p starts now, with the skier as they are (through its gate).
func start_run(p: Dictionary) -> void:
	run = Run.new(domain, p, skier)
	world.set_course(p)
	hud.start(p)
	state = State.RUN
	_buzz(30)


## Result card: TAKE THE LIFT. Pause card: RESUME.
func _again() -> void:
	if state == State.PAUSE:
		state = _paused_from
		hud.start_resume()
		return
	start_lift()


func _pause() -> void:
	if state != State.RUN and state != State.FREE:
		return
	_paused_from = state
	state = State.PAUSE
	hud.show_pause()


## Up the nearest lift to the summit plateau.
func start_lift() -> void:
	_lift = Domain.LIFTS[0] if skier.pos.x < 0.0 else Domain.LIFTS[1]
	_lift_t = 0.0
	run = null
	world.set_course({})
	hud.visible = true
	hud.start_lift()
	map.visible = false
	state = State.LIFT


## The steering input: where the newest held finger is across the screen, else the keys.
func steer_input() -> float:
	if autoplay:
		if run:
			return bot.steer(run)
		return bot.steer_free(skier, domain, _autopilot_target())
	if not _order.is_empty():
		return steer_at(_touches[_order[-1]], get_viewport().get_visible_rect().size.x)
	return _key_steer()


## Steering for a finger at x on a screen w wide: 0 near the centre, up to -1 / +1 at the sides.
static func steer_at(x: float, w: float) -> float:
	var o := (x - w * 0.5) / (w * 0.5)
	var a := clampf((absf(o) - DEAD) / (FULL - DEAD), 0.0, 1.0)
	return signf(o) * a


func _key_steer() -> float:
	var s := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		s -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		s += 1.0
	return s


## Autoplay while free riding heads for the selected piste's gate (tools and screenshots).
func _autopilot_target() -> Dictionary:
	var p := domain.piste(map.selected)
	return p if progress.is_open(map.selected) else domain.pistes[0]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and (state == State.RUN or state == State.FREE):
			_touches[e.index] = e.position.x
			_order.erase(e.index)
			_order.append(e.index)
		elif not e.pressed:
			_touches.erase(e.index)
			_order.erase(e.index)
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position.x
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if state == State.RUN or state == State.FREE:
			_pause()
		elif state == State.PAUSE:
			_again()
		elif state == State.MAP:
			back_to_mountain()


## The ski prototype sits behind the mountain viewer for now: Back (or Esc) on its map returns.
func back_to_mountain() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and state == State.MAP:
		back_to_mountain()


func _physics_process(dt: float) -> void:
	_closed_msg = maxf(_closed_msg - dt, 0.0)
	match state:
		State.FREE:
			var before := skier.pos
			skier.step(dt, steer_input())
			for ev in skier.events:
				_on_event(ev)
			skier.events.clear()
			var p := domain.gate_crossed(before, skier.pos)
			if not p.is_empty():
				if progress.is_open(p.id):
					start_run(p)
				elif _closed_msg <= 0.0:
					_closed_msg = 2.0
					hud.callout("%s is closed" % p.name, 1.6, 40)
			elif skier.pos.y >= VILLAGE_Z:
				start_lift()
		State.RUN:
			run.step(dt, steer_input())
			for ev in run.events:
				_on_event(ev)
			run.events.clear()
			if run.done:
				_finish()
		State.END:
			# coast to a stop past the line
			skier.speed = maxf(skier.speed * (1.0 - 1.8 * dt), 0.0)
			var to := skier.pos + skier.dir() * skier.speed * dt
			skier.place(Vector2(to.x, minf(to.y, Domain.LENGTH - 2.0)))
			skier.steer = 0.0
			_end_t -= dt
			if _end_t <= 0.0 and not hud.result_shown():
				var names := []
				for id in _opened:
					names.append(str(domain.piste(id).name))
				hud.show_result(run, _opened, names)
		State.LIFT:
			_lift_t += dt / LIFT_TIME
			if _lift_t >= 1.0:
				skier = Skier.new(domain, Domain.SPAWN, 3.0)
				_free()
				hud.callout("Pick a start gate", 2.0, 40)


func _on_event(ev: Array) -> void:
	match ev[0]:
		"gate":
			world.mark_gate(ev[2], ev[1])
			if ev[1]:
				hud.callout("Gate %d" % (run.gates_ok), 0.7, 44)
			else:
				hud.callout("Missed", 0.8, 44)
				_buzz(40)
		"out":
			hud.callout("Out!", 1.4)
			_buzz(160)
		"crash":
			hud.callout("Ouch!", 1.0)
			_buzz(120)
		"land":
			if ev[1] > 0.5:
				hud.callout("Air %.1f s" % ev[1], 0.9, 44)
			_buzz(25)


func _finish() -> void:
	state = State.END
	_end_t = END_DELAY
	_opened = progress.record(run)
	_save()
	for id in _opened:
		world.reveal(id)
	world.refresh(progress)
	hud.callout("Challenge met!" if run.success else "Finish", 1.2)


func _process(dt: float) -> void:
	_t += dt
	var steering := state == State.RUN or state == State.FREE
	hud.steer = skier.steer if steering else 0.0
	hud.held = steering and (not _order.is_empty() or autoplay or _key_steer() != 0.0)
	if state == State.RUN:
		hud.update(run)
	elif state == State.FREE:
		hud.update_free(skier)
	if state == State.LIFT:
		_ride(dt)
	elif state == State.END:
		# the camera stops before the finish banner and watches the skier glide to a halt
		body.pose(skier, dt)
		cam.look_at(Vector3(skier.pos.x, skier.height() + 1.0, skier.pos.y), Vector3.UP)
	elif state != State.MAP and state != State.PAUSE:
		body.pose(skier, dt)
		_place_camera(dt)


func _snap_camera() -> void:
	_cam_dir = Vector3(skier.dir().x, 0, skier.dir().y)
	_place_camera(1.0)
	body.pose(skier, 1.0)


func _place_camera(dt: float) -> void:
	var p := Vector3(skier.pos.x, skier.height(), skier.pos.y)
	var d := Vector3(skier.dir().x, 0, skier.dir().y)
	_cam_dir = _cam_dir.slerp(d, 1.0 - exp(-CAM_TURN * dt)).normalized()
	var at := p - _cam_dir * CAM_BACK + Vector3.UP * CAM_UP
	at.y = maxf(at.y, domain.height(at.x, at.z) + 6.0)
	cam.global_position = at
	cam.look_at(p + _cam_dir * LOOK_AHEAD - Vector3.UP * LOOK_DOWN, Vector3.UP)


## On the lift: the skier sits on a chair going up the cable, the camera rides behind.
func _ride(_dt: float) -> void:
	var t := smoothstep(0.0, 1.0, _lift_t)
	var c := world.cable_point(_lift, t, -1.0)
	body.global_transform = Transform3D(Basis(Vector3.UP, PI), c + Vector3(0, -3.0, 0))
	cam.global_position = c + Vector3(-signf(_lift[0]) * 6.0, 1.0, 16.0)
	cam.look_at(c + Vector3(0, -1.5, -10.0), Vector3.UP)


func _buzz(ms: int) -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(ms)


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if d is Dictionary:
		progress.from_dict(d)


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(progress.to_dict()))


## The screen's bottom safe inset (gesture bar) in UI units. Phones only.
func _safe_bottom() -> float:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return 0.0
	var win := Vector2(DisplayServer.window_get_size())
	var v := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0.0 or v.y <= 0.0 or safe.size.y <= 0:
		return 0.0
	var wp := Vector2(DisplayServer.window_get_position())
	return clampf(wp.y + win.y - safe.end.y, 0.0, win.y * 0.08) * v.y / win.y


## The screen's top safe inset (notch, status bar) in UI units. Phones only;
## POUDREUSE_NOTCH=<px> fakes one for screenshots.
func _safe_top() -> float:
	var fake := OS.get_environment("POUDREUSE_NOTCH")
	if fake != "":
		return float(fake)
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return 0.0
	var win := Vector2(DisplayServer.window_get_size())
	var v := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0.0 or v.y <= 0.0 or safe.size.y <= 0:
		return 0.0
	var wp := Vector2(DisplayServer.window_get_position())
	return clampf(safe.position.y - wp.y, 0.0, win.y * 0.1) * v.y / win.y
