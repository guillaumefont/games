extends Node3D
## The main scene: the domain map (home screen), then runs down the chosen piste in third
## person. Steering is one touch: hold the left half of the screen to turn left, the right
## half to turn right, let go and the skis come back to the fall line. Keys: Left/A,
## Right/D, Esc to pause.
##
## Saves progress to user://poudreuse.json. `autoplay` lets the bot ski (tools, tests).

const SAVE_PATH := "user://poudreuse.json"
const CAM_BACK := 6.5
const CAM_UP := 3.0
const LOOK_AHEAD := 9.0
const CAM_TURN := 2.6          # 1/s, how fast the camera swings round behind the skis
const END_DELAY := 1.4

enum State { MAP, RUN, END, PAUSE }

var domain := Domain.new()
var progress := Progress.new()
var state := State.MAP
var run: Run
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
	cam.fov = 68.0
	cam.near = 0.2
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
	map.play.connect(start_run)
	autoplay = OS.get_environment("POUDREUSE_AUTOPLAY") == "1"
	show_map()


func show_map() -> void:
	state = State.MAP
	hud.hide_result()
	hud.visible = false
	map.visible = true
	map.select(map.selected)
	if not _opened.is_empty():
		map.reveal(_opened)
		_opened = []
	# a still view of the summit behind the map, so the 3D is ready when a run starts
	_preview(domain.piste(map.selected))


func _preview(p: Dictionary) -> void:
	if p.is_empty():
		return
	run = Run.new(domain, p)
	world.set_course(p)
	_cam_dir = Vector3(run.skier.dir().x, 0, run.skier.dir().y)
	_place_camera(1.0)
	body.pose(run.skier, 1.0)


func start_run(id: String) -> void:
	var p := domain.piste(id)
	if p.is_empty() or not progress.is_open(id):
		return
	run = Run.new(domain, p)
	world.set_course(p)
	map.visible = false
	hud.visible = true
	hud.start(p)
	_touches.clear()
	_order.clear()
	_cam_dir = Vector3(run.skier.dir().x, 0, run.skier.dir().y)
	state = State.RUN
	_place_camera(1.0)


func _again() -> void:
	if state == State.PAUSE:
		state = State.RUN
		hud.hide_result()
		hud.start_resume()
		return
	start_run(run.piste.id)


func _pause() -> void:
	if state != State.RUN:
		return
	state = State.PAUSE
	hud.show_pause()


## The steering input: the newest held touch's half of the screen, else the keys.
func steer_input() -> float:
	if autoplay and run:
		return bot.steer(run)
	if not _order.is_empty():
		var x: float = _touches[_order[-1]]
		return -1.0 if x < get_viewport().get_visible_rect().size.x * 0.5 else 1.0
	var s := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		s -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		s += 1.0
	return s


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and state == State.RUN:
			_touches[e.index] = e.position.x
			_order.erase(e.index)
			_order.append(e.index)
		elif not e.pressed:
			_touches.erase(e.index)
			_order.erase(e.index)
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position.x
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if state == State.RUN:
			_pause()
		elif state == State.PAUSE:
			_again()


func _physics_process(dt: float) -> void:
	if run == null:
		return
	if state == State.RUN:
		run.step(dt, steer_input())
		for ev in run.events:
			_on_event(ev)
		run.events.clear()
		if run.done:
			_finish()
	elif state == State.END:
		# coast to a stop past the line
		run.skier.speed = maxf(run.skier.speed * (1.0 - 1.8 * dt), 0.0)
		run.skier.pos += run.skier.dir() * run.skier.speed * dt
		run.skier.pos.y = minf(run.skier.pos.y, Domain.LENGTH - 2.0)
		run.skier.steer = 0.0
		_end_t -= dt
		if _end_t <= 0.0 and not hud.result_shown():
			var names := []
			for id in _opened:
				names.append(str(domain.piste(id).name))
			hud.show_result(run, _opened, names)


func _on_event(ev: Array) -> void:
	match ev[0]:
		"gate":
			world.mark_gate(ev[2], ev[1])
			if ev[1]:
				hud.callout("Gate %d" % (run.gates_ok), 0.7, 44)
			else:
				hud.callout("Missed", 0.8, 44)
				_buzz(40)
		"flake":
			world.take_flake(ev[1])
			hud.callout("+1", 0.6, 52)
			_buzz(15)
		"crash":
			hud.callout("Ouch!", 1.0)
			_buzz(120)


func _finish() -> void:
	state = State.END
	_end_t = END_DELAY
	_opened = progress.record(run)
	_save()
	for id in _opened:
		world.reveal(id)
	hud.callout("Challenge met!" if run.success else "Finish", 1.2)


func _process(dt: float) -> void:
	_t += dt
	world.spin_flakes(_t)
	if run == null:
		return
	hud.steer = run.skier.steer if state == State.RUN else 0.0
	if state == State.RUN:
		hud.update(run)
	if state != State.MAP:
		body.pose(run.skier, dt)
		_place_camera(dt)


func _place_camera(dt: float) -> void:
	var s := run.skier
	var p := Vector3(s.pos.x, s.height(), s.pos.y)
	var d := Vector3(s.dir().x, 0, s.dir().y)
	_cam_dir = _cam_dir.slerp(d, 1.0 - exp(-CAM_TURN * dt)).normalized()
	var at := p - _cam_dir * CAM_BACK + Vector3.UP * CAM_UP
	var ground := domain.height(at.x, at.z) + 1.6
	at.y = maxf(at.y, ground)
	cam.global_position = at
	# look at the snow a little ahead, so the slope (not the sky) fills the screen
	var ahead := p + _cam_dir * LOOK_AHEAD
	ahead.y = lerpf(p.y, domain.height(ahead.x, ahead.z), 0.7) + 0.4
	cam.look_at(ahead, Vector3.UP)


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
