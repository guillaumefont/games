extends SceneTree
## Frames of the backglass display alone, for GIFs of its animations:
##   xvfb-run -a -s "-screen 0 1440x256x24" godot --rendering-driver opengl3 --resolution 1440x256 --fixed-fps 30 --path . --script tools/display_shots.gd -- out_dir attract|play [seconds]
## Every frame is saved as out_dir/f0000.png ...; ffmpeg turns them into a GIF.

var out := "/tmp/zinc_display"
var mode := "play"
var secs := 10.0
var bg: Backglass
var sim: Sim
var frame := 0
var t := 0.0
var script_steps := [
	[0.6, "add", 5000], [1.0, "add", 1200], [1.3, "add", 900],
	[2.0, "say", ["LE ZINC", "50,000", 1.4]], [2.0, "add", 50000],
	[4.2, "say", ["JACKPOT", "1,000,000", 2.5]], [4.2, "add", 1000000],
	[7.3, "add", 3000], [7.6, "add", 2500],
	[8.2, "say", ["UN EXPRESS", "POP BUMPERS", 2.5]],
	[11.0, "say", ["DANGER", "", 1.2]],
	[12.6, "say", ["EXTRA BALL", "", 2.5]],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		mode = args[1]
	if args.size() > 2:
		secs = float(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_factor = 2.0
	sim = Sim.new(7)
	bg = Backglass.new()
	bg.sim = sim
	bg.high = 2484150
	bg.highs = [2484150, 1902300, 1210450, 806200, 412900]
	bg.size = Vector2(720, 128)
	root.add_child(bg)
	if mode == "play":
		sim.start_game()
		sim.messages.clear()
	else:
		bg.demo = true


func _process(d: float) -> bool:
	t += d
	if mode == "play":
		while not script_steps.is_empty() and script_steps[0][0] <= t:
			var s: Array = script_steps.pop_front()
			if s[1] == "add":
				sim.score += int(s[2])
			else:
				sim.say(s[2][0], s[2][1], s[2][2])
	if frame > 1:
		RenderingServer.frame_post_draw.connect(_grab.bind(frame), CONNECT_ONE_SHOT)
	frame += 1
	return t > secs


func _grab(n: int) -> void:
	root.get_texture().get_image().save_png(out + "/f%04d.png" % n)
