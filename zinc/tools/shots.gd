extends SceneTree
## Screenshots of the real game. Needs a display:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir [frames...]
## ZINC_BOARD=<id> (scripts/boards.gd) shoots a generated board instead of Le Zinc.
## ZINC_SHOT_DOOR=<frame> opens the secret door at that frame; ZINC_SHOT_BLAST=<frame> blows up
## the crates. ZINC_SHOT_DECK=<frame> puts the ball on a mezzanine. ZINC_SHOT_LOCK=<frame> stores
## two balls in the ball lock.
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
	# ZINC_SHOT_DOOR=<frame> opens the secret door then, to shoot the sunk espresso machine or kiosk
	if frame == int(OS.get_environment("ZINC_SHOT_DOOR")) and game.sim.table.has_door:
		game.sim._set_door(true)
		game.sim.game_stats["burst"] = game.sim.game_stats.get("burst", 0) + 1
	# ZINC_SHOT_LOCK=<frame> stores two balls in a board's ball lock (La Cafetière) then
	if frame == int(OS.get_environment("ZINC_SHOT_LOCK")) and not game.sim.table.lock_slots.is_empty():
		game.sim.locks = 2
		game.sim._restock_lock()
	# ZINC_SHOT_BLAST=<frame> blows up a generated board's crates then
	if frame == int(OS.get_environment("ZINC_SHOT_BLAST")) and game.sim.table.has_crates:
		game.sim.crate_hits = game.sim.table.crate_goal - 1
		game.sim._crate_progress(game.sim.table.crate_trigger.split("+")[0])
	# ZINC_SHOT_STAGES="<frame>:<stage>,..." moves a multi-stage board to a stage, flaps swung
	for pair in OS.get_environment("ZINC_SHOT_STAGES").split(",", false):
		var fs := pair.split(":")
		if frame == int(fs[0]):
			game.sim.stage = int(fs[1])
			game.sim._apply_stage()
			for i in game.sim.toggle_b.size():
				game.sim._toggle_wait[i] = true
				game.sim._flip_toggle(i)
	# ZINC_SHOT_DECK=<frame> puts the ball on a board's mezzanine then, rolling down its floor
	if frame == int(OS.get_environment("ZINC_SHOT_DECK")) and not game.sim.table.deck.is_empty():
		for b in game.sim.balls:
			if b.state == "play":
				var poly: PackedVector2Array = game.sim.table.deck_poly
				var c := Vector2.ZERO
				for q in poly:
					c += q
				b.p = c / poly.size() + Vector2(0, 6)
				b.v = Vector2(-20, 0)
				b.layer = Table.DECK
				b.z = game.sim.table.deck_z
				break
	if shots.has(frame):
		RenderingServer.frame_post_draw.connect(_grab.bind(shots[frame]), CONNECT_ONE_SHOT)
	return frame > last + 2


func _grab(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("shot ", name)
