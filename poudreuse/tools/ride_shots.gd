extends SceneTree
## Screenshots of roaming the station on skis (`Ride`): off the gondola, at a piste's start
## flags, racing down (the follower bot steers; physics stepped ahead so it is quick under
## software rendering), the finish card, at a lift:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 \
##     --resolution 720x1440 --path . --script tools/ride_shots.gd -- out_dir

var out := "shots"
var view: MountainView
var ride: Ride
var frame := 0
var plan: Array = []     # [name, Callable] run in order, a shot a few frames after each


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	view = load("res://scenes/main.tscn").instantiate()
	view.autostart = false
	root.add_child(view)
	plan = [
		["r0_map", func() -> void: pass],
		["r1_gondola_top", func() -> void: _start()],
		["r2_flags", func() -> void: _at_flags(_piste("black"))],
		["r3_racing", func() -> void: _ahead(25.0)],
		["r4_racing_more", func() -> void: _ahead(30.0)],
		["r5_finish", func() -> void: _ahead(600.0)],
		["r6_blue", func() -> void: _at_flags(_piste("blue")); _ahead(18.0)],
		["r7_red", func() -> void: _at_flags(_piste("red")); _ahead(22.0)],
		["r8_close_side", func() -> void: _close(Vector3(2.6, 0.9, 2.2))],
		["r9_close_back", func() -> void: _close(Vector3(-1.2, 1.6, -3.4))],
		["r10_close_front", func() -> void: _close(Vector3(-0.4, 1.0, 3.2))],
	]


func _piste(level: String) -> int:
	var want := ["green", "blue", "red", "black"].find(level)
	var best := 0
	var len_ := 0.0
	for k in view.resort.pistes.size():
		var l: float = ride.station.lines[k].length if ride else 0.0
		if view.resort.pistes[k].level == want and l > len_:
			len_ = l
			best = k
	return best


func _start() -> void:
	view.ski()


func _at_flags(k: int) -> void:
	ride = view.ride
	ride.autoplay = true
	ride.set_physics_process(false)
	ride.end_challenge()
	ride.put_at_start(k, -14.0)


## Steps the ride `secs` seconds (stops at a finish).
func _ahead(secs: float) -> void:
	ride = view.ride
	var n := int(secs * 60.0)
	for i in n:
		var was := ride.challenge
		ride._physics_process(1.0 / 60.0)
		ride._lay_tracks()
		if was >= 0 and ride.challenge < 0:
			break
		if i % 60 == 0:
			ride.stream(true)
	ride.stream(true)
	ride._cam_dir = Vector3(ride.skier.dir().x, 0, ride.skier.dir().y)
	ride._place_camera(1.0)


## A close look at the skier (offset in the skier's frame: x left, y up, z ahead), mid-turn.
func _close(off: Vector3) -> void:
	ride = view.ride
	ride.skier.steer = 0.8
	ride.cam_hold = true
	var d := ride.skier.dir()
	var fwd := Vector3(d.x, 0, d.y)
	var left := Vector3.UP.cross(fwd)
	var p := Vector3(ride.skier.pos.x, ride.skier.height(), ride.skier.pos.y)
	ride.cam.global_position = p + left * off.x + Vector3.UP * off.y + fwd * off.z
	ride.cam.look_at(p + Vector3.UP * 0.8, Vector3.UP)
	ride.cam.fov = 50.0


func _process(_dt: float) -> bool:
	frame += 1
	var k := (frame - 10) / 12
	var step := (frame - 10) % 12
	if frame < 10:
		return false
	if k >= plan.size():
		return true
	if step == 0:
		plan[k][1].call()
	elif step == 11:
		root.get_viewport().get_texture().get_image().save_png(out.path_join(plan[k][0] + ".png"))
		print("shot ", plan[k][0])
	return false
