extends SceneTree
## Screenshots of the mountain viewer (the home screen) from a few angles and seeds:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 \
##     --resolution 720x1440 --path . --script tools/mountain_shots.gd -- out_dir [seed]

var out := "shots"
var view: Node
var frame := 0
var shots := []          # [name, seed, yaw, pitch, dist, target]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var s := int(args[1]) if args.size() > 1 else 1
	DirAccess.make_dir_recursive_absolute(out)
	view = load("res://scenes/main.tscn").instantiate()
	view.seed = s
	root.add_child(view)
	shots = [
		["m1_home", s, 0.25, 0.42, 12000.0, Vector3(0, 500, -500), false],
		["m2_map", s, 0.0, 0.9, 11000.0, Vector3(0, 300, -200), false],
		["m3_inside", s, 0.0, 0.32, 6200.0, Vector3(0, 800, -1800), false],
		["m4_inside_zones", s, 0.0, 0.32, 6200.0, Vector3(0, 800, -1800), true],
		["m5_col", s, 0.0, 0.35, 2600.0, Vector3(0, 1100, 0), false],
		["m6_village", s, 0.0, 0.35, 3800.0, Vector3(0, 500, -1000), false],
		["m7_seed2", s + 1, 0.25, 0.42, 12000.0, Vector3(0, 500, -500), false],
		["m8_seed3", s + 2, 0.25, 0.42, 12000.0, Vector3(0, 500, -500), false],
	]


func _process(_dt: float) -> bool:
	frame += 1
	var k := (frame - 10) / 6
	var step := (frame - 10) % 6
	if frame < 10 or k >= shots.size():
		return k >= shots.size()
	var sh: Array = shots[k]
	if step == 0:
		if sh[1] != view.seed:
			view.generate(sh[1])
		view.yaw = sh[2]
		view.pitch = sh[3]
		view.dist = sh[4]
		view.target = sh[5]
		view.set_zones(sh[6])
		view.set_pistes(true)
		if sh[0] == "m5_col":
			var c: Vector3 = view.mountain.cols[0]
			view.target = c + Vector3(0, 100, 0)
			view.yaw = atan2(-c.x, -c.z)
		view.idle = -1e9
		view._place_camera()
	elif step == 5:
		root.get_viewport().get_texture().get_image().save_png(out.path_join(sh[0] + ".png"))
		print("shot ", sh[0])
	return false
