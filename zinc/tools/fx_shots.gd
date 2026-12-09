extends SceneTree
## Screenshots of the light shows and effects: fires one table event at a set frame and shoots
## a few frames later. Needs a display (see shots.gd):
##   ... --script tools/fx_shots.gd -- out_dir event [delay_frames]
var out := "/tmp/zinc_fx"
var kind := "jackpot"
var delay := 6
var game: Node
var frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		kind = args[1]
	if args.size() > 2:
		delay = int(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 60:
		game._play()
		game.autoplay = true
	if frame == 300:
		game.stage.on_event(kind, 0, 0.0)
		game.sim.say(kind.to_upper(), "1,000,000", 2.0)
	if frame == 300 + delay:
		RenderingServer.frame_post_draw.connect(_grab, CONNECT_ONE_SHOT)
	return frame > 300 + delay + 2


func _grab() -> void:
	root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, kind, delay])
