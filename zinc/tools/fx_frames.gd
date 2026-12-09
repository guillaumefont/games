extends SceneTree
## Frames of the board's moving parts for a GIF: la caisse bursting, the espresso machine sinking
## over the secret door, the kickback plunger firing.
##   xvfb-run -a -s "-screen 0 720x1560x24" godot --rendering-driver opengl3 --resolution 720x1560 --path . --script tools/fx_frames.gd -- out_dir
var out := "/tmp/zinc_fx"
var game: Node
var frame := 0
var shot := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	var sim: Sim = game.sim
	if frame == 90:
		game.hud.visible = false
	if frame == 100:
		sim.game_stats["burst"] = sim.game_stats.get("burst", 0) + 1
		sim._set_door(true)
	if frame == 150:
		sim.kick_flash = 0.25
	if frame == 200:
		sim._set_door(false)
	if frame >= 96 and frame < 250 and frame % 2 == 0:
		RenderingServer.frame_post_draw.connect(_grab, CONNECT_ONE_SHOT)
	return frame > 252


func _grab() -> void:
	root.get_texture().get_image().save_png("%s/f%03d.png" % [out, shot])
	shot += 1
