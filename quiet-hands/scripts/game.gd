class_name Game
extends Node
## The level being played: owns the Sim (stepped in _physics_process at 60 Hz), the 3D Stage,
## the raised tactical camera, the controls (Hud) and the sounds. Restart is one tap and
## instant: a new Sim on the same Stage.

const SAVE_PATH := "user://quiet_hands.json"
const GLIDE := 0.25
const CAM_DIST := 18.0       # metres from what it looks at
const CAM_PITCH := 56.0      # degrees down from the horizon
const SNIPER_WIDEN := 1.4

var sim: Sim
var stage: Stage
var camera: Camera3D
var hud: Hud
var sfx: Sfx
var zoom := 1.0   # camera distance factor (screenshots)
var replay := []   # a recorded tape to play instead of the controls (tools/replay.gd)
var save := {"best": 0.0, "restarts_since_win": 0, "wins": 0, "runs": [], "done": [], "bests": {}}
var mission_id := ""

var _glide_from := Vector3.ZERO
var _glide_t := 1.0


func _ready() -> void:
	_load()
	stage = Stage.new()
	add_child(stage)
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.5
	camera.far = 200.0
	camera.rotation_degrees = Vector3(-CAM_PITCH, 0, 0)
	add_child(camera)
	camera.make_current()
	sfx = Sfx.new()
	add_child(sfx)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	hud.restart_pressed.connect(restart)
	hud.update_pressed.connect(refresh_game)
	hud.next_pressed.connect(func(): play(Missions.next_of(mission_id)))
	hud.menu_pressed.connect(open_menu)
	hud.mission_chosen.connect(play)
	hud.version_text = str(ProjectSettings.get_setting("application/config/version", "dev"))
	hud.done_missions = save.done
	hud.bests = save.bests
	# a new player starts with the first training (Wren alone); after that, the next one not done
	var first := "raid"
	for id in Missions.ORDER:
		if not (save.done as Array).has(id):
			first = id
			break
	play(first)
	check_update()


## Starts a mission (an id from Missions.ORDER).
func play(id: String) -> void:
	if id == "":
		return
	if sim != null and sim.started and sim.result == "":
		_record()
	mission_id = id
	hud.menu = false
	new_run()


func open_menu() -> void:
	if sim != null and sim.started and sim.result == "":
		_record()
		new_run()
	hud.menu = true


func new_run() -> void:
	sim = Sim.new(mission_id)
	stage.bind(sim)
	hud.sim = sim
	hud.reset_run()
	hud.best = float((save.bests as Dictionary).get(mission_id, 0.0))
	hud.end_info = {"restarts": int(save.restarts_since_win)}
	_look = _target()
	_dist = CAM_DIST
	_place_camera()
	_glide_t = 1.0


func restart() -> void:
	if sim.result != "won" and sim.started:
		save.restarts_since_win = int(save.restarts_since_win) + 1
		_record()
	new_run()


func switch_to(i: int) -> void:
	if i < 0 or i == sim.active or sim.result != "":
		return
	sim.act("switch", i)
	hud.drop_aim()
	# the controls take over at once; the camera glides 0.25 s
	_glide_from = _look
	_glide_t = 0.0


func tap() -> void:
	sim.act("tap")


## A one-tap action: knife, fire, use.
func act(kind: String, a: Variant = null, b: Variant = null) -> void:
	if sim.result == "":
		sim.act(kind, a, b)


## The last aim goes with the release, so a quick flick between two ticks still acts.
func release_aim(aim: Array) -> void:
	if not aim.is_empty():
		sim.act("aim", aim[0], aim[1])
	sim.act("release")


func cancel_aim() -> void:
	sim.act("cancel")


func _physics_process(_delta: float) -> void:
	if sim.result != "" or hud.menu:
		return
	var was := sim.active
	if not replay.is_empty():
		if sim.tape.size() >= replay.size():
			return
		sim.step_from(replay[sim.tape.size()])
	else:
		sim.move = hud.move_input()
		sim.holding = hud.context_held()
		var aim := hud.aim_input()
		if not aim.is_empty():
			sim.act("aim", aim[0], aim[1])
		sim.step()
	if sim.active != was:   # someone boarded: the next one takes over
		hud.drop_aim()
		_glide_from = _look
		_glide_t = 0.0
	Missions.note(sim, hud.seen)
	for e in sim.events:
		stage.on_event(e[0], e[1])
		sfx.play(e[0])
	if sim.result != "":
		_finish()


var _look := Vector3.ZERO   # the point on the ground the camera looks at
var _dist := CAM_DIST


func _target() -> Vector3:
	var a := sim.agents[sim.active]
	return Vector3(a.pos.x, Stage.PERCH_H if a.perch else 0.0, a.pos.y)


func _place_camera() -> void:
	var back := Vector3(0, sin(deg_to_rad(CAM_PITCH)), cos(deg_to_rad(CAM_PITCH))) * _dist
	camera.position = _look + back


func _process(delta: float) -> void:
	if sim == null:
		return
	var target := _target()
	var want := CAM_DIST * zoom * (SNIPER_WIDEN if sim.active == Sim.KEEPER else 1.0)
	# a taller screen (less wide) backs off a little so the sides stay in view
	var s := get_viewport().get_visible_rect().size
	want *= clampf(1.78 / maxf(s.x / maxf(s.y, 1.0), 0.5), 1.0, 1.5)
	_dist = lerpf(_dist, want, minf(1.0, delta * 6.0))
	if _glide_t < 1.0:
		_glide_t = minf(1.0, _glide_t + delta / GLIDE)
		var u := 1.0 - pow(1.0 - _glide_t, 3.0)
		_look = _glide_from.lerp(target, u)
	else:
		_look = _look.lerp(target, minf(1.0, delta * 10.0))
	_place_camera()


## Where a point of the level (sim metres, height) is on screen, or null when behind the camera.
func screen_pos(p: Vector2, h := 0.0) -> Variant:
	var w := Vector3(p.x, h, p.y)
	if camera.is_position_behind(w):
		return null
	return camera.unproject_position(w)


func _finish() -> void:
	var m := sim.summary()
	if sim.result == "won":
		hud.end_info["restarts"] = int(save.restarts_since_win)
		var bests: Dictionary = save.bests
		var was := float(bests.get(mission_id, 0.0))
		if was <= 0.0 or m.time < was:
			bests[mission_id] = m.time
			hud.end_info["new_best"] = true
		hud.best = float(bests[mission_id])
		if mission_id == "raid" and (save.best <= 0.0 or m.time < save.best):
			save.best = m.time
		if not (save.done as Array).has(mission_id):
			(save.done as Array).append(mission_id)
		save.wins = int(save.wins) + 1
		save.restarts_since_win = 0
	_record()


func _record() -> void:
	var m := sim.summary()
	m["at"] = Time.get_datetime_string_from_system()
	m["build"] = str(ProjectSettings.get_setting("application/config/version", "dev"))
	print("RUN ", JSON.stringify(m))
	var runs: Array = save.runs
	runs.append(m)
	while runs.size() > 100:
		runs.pop_front()
	_save()


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if d is Dictionary:
		for k in d:
			save[k] = d[k]


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(save))
	f.close()
	DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)


# ----------------------------------------------------------------------- self-update

## Quietly looks for a newer build while playing; the HUD then offers "Update to build N".
func check_update() -> bool:
	var url: String = ProjectSettings.get_setting("quiet_hands/update_url", "")
	if url == "" or OS.has_feature("store"):
		return false
	var http := HTTPRequest.new()
	http.timeout = 5
	add_child(http)
	if http.request(url + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		http.queue_free()
		return false
	var r: Array = await http.request_completed
	http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return false
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	var have := int(ProjectSettings.get_setting("quiet_hands/build", 0))
	var running := str(ProjectSettings.get_setting("application/config/version", ""))
	if d is Dictionary and int(d.get("build", 0)) > have and not running.begins_with("b%d" % int(d.get("build", 0))):
		hud.new_build = int(d.build)
	return true


## Restarts the game so the launch check loads the newest build.
func refresh_game() -> void:
	_save()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		OS.set_restart_on_exit(true)
		get_tree().quit()
