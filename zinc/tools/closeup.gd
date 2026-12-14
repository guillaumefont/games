extends SceneTree
## A still close-up of one spot of the board, from a free camera (the game is frozen).
##   xvfb-run -a -s "-screen 0 1440x1440x24" godot --rendering-driver opengl3 --resolution 1440x1440 --path . --script tools/closeup.gd -- out.png cx cy dist height [ball_x ball_y]
var game: Node
var frame := 0
var a: PackedStringArray


func _initialize() -> void:
	a = OS.get_cmdline_user_args()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 30:
		game._play()
		game.hud.visible = false
		game.backglass.visible = false
	if frame == 60:
		if a.size() > 6:
			for b in game.sim.balls:
				if true:
					b.state = "play"
					b.p = Vector2(float(a[5]), float(a[6]))
					b.v = Vector2.ZERO
					b.layer = 0
					b.z = 0.0
					break
	if frame == 62:
		game.set_process(false)
		game.view.size = Vector2(root.size)
		game.view.position = Vector2.ZERO
		var c := Vector3(float(a[1]), 0, -float(a[2]))
		game.cam.fov = 40.0
		game.cam.position = c + Vector3(0, float(a[4]), float(a[3]))
		game.cam.look_at(c, Vector3.UP)
	if frame == 70:
		RenderingServer.frame_post_draw.connect(func(): root.get_texture().get_image().save_png(a[0]), CONNECT_ONE_SHOT)
	return frame > 72
