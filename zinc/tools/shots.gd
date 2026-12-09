extends SceneTree
## Screenshots of the real game. Needs a display:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir [frames...]
## ZINC_BOARD=<id> (scripts/boards.gd) shoots a generated board instead of Le Zinc.
## The title over the attract demo, then a real game played by the bot; extra frame numbers
## in the arguments add shots.

var out := "/tmp/zinc_shots"
var game: Node
var frame := 0
var shots := {90: "title", 200: "plunger", 420: "play1", 700: "play2", 1100: "play3", 1600: "play4"}
var last := 1600


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		shots = {}
		last = 0
	for a in args.slice(1):
		shots[int(a)] = "f%s" % a
		last = maxi(last, int(a))
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if game.stage == null:
		printerr("the scene failed to load")
		return true
	if frame == 120:
		game._play()
		game.autoplay = true
	if shots.has(frame):
		RenderingServer.frame_post_draw.connect(_grab.bind(shots[frame]), CONNECT_ONE_SHOT)
	return frame > last + 2


func _grab(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("shot ", name)
