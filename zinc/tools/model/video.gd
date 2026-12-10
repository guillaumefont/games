extends SceneTree
## Frames for a progress video of a board: the bot plays, and every `GAP` frames a ball is put
## into a ramp's mouth (each ramp in turn, at a speed that makes it) so every ramp is seen.
##   ZINC_BOARD=<id> xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 \
##     --resolution 720x1440 --path . --script tools/model/video.gd -- out_dir [frames]
##   ffmpeg -framerate 30 -i out_dir/%05d.png -vf scale=360:-2 -pix_fmt yuv420p video.mp4
var out := "/tmp/zinc_video"
var game: Node
var frame := 0
var length := 900
const START := 150
const GAP := 170
var shown := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		length = int(args[1])
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 120:
		game._play()
		game.autoplay = true
	if frame > 120:
		game.sim.ball_save = 5.0      # a video of play, not of the game-over card
	var ramps: Array = game.sim.table.spec.get("ramps", [])
	if frame > START + 60 and (frame - START) % GAP == 0 and not ramps.is_empty():
		for b in game.sim.balls:
			if b.state == "play":
				var r: Dictionary = ramps[shown % ramps.size()]
				var dir := Vector2(r.dir[0], r.dir[1]).normalized()
				b.p = Vector2(r.mouth[0], r.mouth[1]) - dir * 7.0
				b.v = dir * 340.0
				b.layer = 0
				b.z = 0.0
				shown += 1
				break
	if frame >= START and frame < START + length and frame % 2 == 0:
		RenderingServer.frame_post_draw.connect(_grab.bind((frame - START) / 2), CONNECT_ONE_SHOT)
	return frame > START + length + 2


func _grab(i: int) -> void:
	root.get_texture().get_image().save_png(out + "/%05d.png" % i)
