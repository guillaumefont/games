class_name Game
extends Node2D
## The level being played: owns the Sim (stepped in _physics_process at 60 Hz), the View, the
## camera, the controls (Hud) and the sounds. Restart is one tap and instant: a new Sim.

const SAVE_PATH := "user://quiet_hands.json"
const GLIDE := 0.25
const ZOOM := 1.0
const SNIPER_WIDEN := 1.4

var sim: Sim
var view: View
var camera: Camera2D
var hud: Hud
var sfx: Sfx
var replay := []   # a recorded tape to play instead of the controls (tools/replay.gd)
var save := {"best": 0.0, "restarts_since_win": 0, "wins": 0, "runs": []}

var _glide_from := Vector2.ZERO
var _glide_t := 1.0
var _cam_target := Vector2.ZERO


func _ready() -> void:
	_load()
	view = View.new()
	add_child(view)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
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
	hud.version_text = str(ProjectSettings.get_setting("application/config/version", "dev"))
	hud.best = save.best
	new_run()
	check_update()


func new_run() -> void:
	sim = Sim.new()
	view.sim = sim
	hud.sim = sim
	hud.end_info = {"restarts": int(save.restarts_since_win)}
	hud.drop_aim()
	camera.position = sim.agents[sim.active].pos * View.M
	camera.zoom = Vector2.ONE * ZOOM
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
	_glide_from = camera.position
	_glide_t = 0.0


func tap() -> void:
	sim.act("tap")


## The last aim goes with the release, so a quick flick between two ticks still acts.
func release_aim(aim: Array) -> void:
	if not aim.is_empty():
		sim.act("aim", aim[0], aim[1])
	sim.act("release")


func cancel_aim() -> void:
	sim.act("cancel")


func _physics_process(_delta: float) -> void:
	if sim.result != "":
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
		_glide_from = camera.position
		_glide_t = 0.0
	for e in sim.events:
		view.on_event(e[0], e[1])
		sfx.play(e[0])
	if sim.result != "":
		_finish()


func _process(delta: float) -> void:
	if sim == null:
		return
	var a := sim.agents[sim.active]
	var target := a.pos * View.M
	if a.perch:
		target -= Vector2(0, 2.4 * View.M)
	var want_zoom := ZOOM / (SNIPER_WIDEN if sim.active == Sim.KEEPER else 1.0)
	_fit_zoom()
	want_zoom *= _base_zoom
	camera.zoom = camera.zoom.lerp(Vector2.ONE * want_zoom, minf(1.0, delta * 8.0))
	if _glide_t < 1.0:
		_glide_t = minf(1.0, _glide_t + delta / GLIDE)
		var u := 1.0 - pow(1.0 - _glide_t, 3.0)
		camera.position = _glide_from.lerp(target, u)
	else:
		camera.position = camera.position.lerp(target, minf(1.0, delta * 10.0))


var _base_zoom := 1.0


## Shows about 32 x 18 m whatever the screen's shape (taller phones see a bit more sideways).
func _fit_zoom() -> void:
	var s := get_viewport_rect().size
	_base_zoom = s.y / (18.0 * View.M)


func _finish() -> void:
	var m := sim.summary()
	if sim.result == "won":
		hud.end_info["restarts"] = int(save.restarts_since_win)
		if save.best <= 0.0 or m.time < save.best:
			save.best = m.time
			hud.end_info["new_best"] = true
		hud.best = save.best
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
