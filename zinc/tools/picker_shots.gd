extends SceneTree
## Screenshots of the board picker: the title, the menu, then the picker on each board in turn.
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/picker_shots.gd -- out_dir

var out := "/tmp/zinc_picker"
var game: Node
var frame := 0
var step := 0
var shots := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	var n: int = Boards.menu().size()
	if frame == 60:
		_grab("title")
	elif frame == 70:
		game._show_menu()
	elif frame == 100:
		_grab("menu")
	elif frame == 110:
		game._show_boards()
	elif frame > 110 and (frame - 110) % 150 == 0:
		# each board after the bot has played it for a while
		_grab("board_%d_%s" % [step, Boards.menu()[step].id])
	elif frame > 110 and (frame - 110) % 150 == 5:
		step += 1
		if step < n:
			game._step_board(1)
	return step >= n


func _grab(name: String) -> void:
	RenderingServer.frame_post_draw.connect(func():
		root.get_texture().get_image().save_png(out.path_join(name + ".png")), CONNECT_ONE_SHOT)
