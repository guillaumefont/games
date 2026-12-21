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
		["m1_home", s, 0.45, 0.38, 4700.0, Vector3(0, 700, 0)],
		["m2_side", s, 1.6, 0.3, 5200.0, Vector3(0, 650, 0)],
		["m3_face", s, 0.1, 0.16, 3000.0, Vector3(0, 900, -500)],
		["m4_village", s, 0.7, 0.35, 1500.0, Vector3(0, 200, 1300)],
		["m5_slope", s, 0.2, 0.05, 1400.0, Vector3(150, 700, 100)],
		["m6_seed2", s + 1, 0.45, 0.38, 4700.0, Vector3(0, 700, 0)],
		["m7_seed3", s + 2, 0.45, 0.38, 4700.0, Vector3(0, 700, 0)],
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
		view.idle = -1e9
		view._place_camera()
	elif step == 5:
		root.get_viewport().get_texture().get_image().save_png(out.path_join(sh[0] + ".png"))
		print("shot ", sh[0])
	return false
