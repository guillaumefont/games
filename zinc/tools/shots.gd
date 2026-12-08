extends SceneTree
## Screenshots of the real game. Needs a display:
##   xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir
## Plays a scripted game (plunge, flips on a timer) and grabs frames along the way.

var out := "/tmp/zinc_shots"
var game: Node
var frame := 0
var shots := {30: "title", 140: "plunger", 260: "play1", 330: "play2", 420: "play3", 560: "play4"}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 60:
		game._play()
	if frame >= 100 and frame < 200:
		game.keys.pull = frame < 170
	# flip when a ball comes near a flipper
	if game.sim != null and frame > 200:
		var l := false
		var r := false
		for b in game.sim.balls:
			if b.state == "play" and b.p.y < 22 and b.v.y < 0:
				if b.p.x < 24.0 and b.p.x > 12.0: l = true
				if b.p.x >= 24.0 and b.p.x < 36.0: r = true
		game.keys.left = l
		game.keys.right = r
	if shots.has(frame):
		RenderingServer.frame_post_draw.connect(_grab.bind(shots[frame]), CONNECT_ONE_SHOT)
	if frame > 600:
		return true
	return false


func _grab(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("shot ", name)
