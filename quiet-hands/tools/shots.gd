extends SceneTree
## Screenshots of the real game for PRs and reviews. Needs a display; on a server:
##   xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --path . --script tools/shots.gd -- out_dir
## Moments are set up by driving the Sim directly (same rules as the game) and by fake touches.

var game: Game
var out := "user://shots"


func shot(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("saved ", name)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	root.push_input(e, true)


func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	root.push_input(e, true)


func guard(id: String) -> Sim.Guard:
	for g in game.sim.guards:
		if g.id == id:
			return g
	return null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await ticks(5)
	var hud := game.hud
	hud.done_missions = []
	hud.bests = {}
	game.open_menu()
	await ticks(5)
	await shot("01_missions")
	# Training 1: Wren alone, before the first move
	game.play("wren")
	await ticks(10)
	await shot("02_wren_start")
	# behind the sentry, holding KNIFE and sliding toward him
	var s := game.sim
	var w := s.agents[0]
	touch(0, Vector2(260, 520), true)
	drag(0, Vector2(262, 490))
	await ticks(20)
	touch(0, Vector2(262, 490), false)
	var t1 := guard("T1")
	w.pos = t1.pos + Vector2(-2.1, 0.3)
	w.facing = Vector2.RIGHT
	await ticks(30)
	var ap := hud.action_pos()
	touch(1, ap, true)
	drag(1, ap + Vector2(-60, -150))
	drag(1, ap + Vector2(-20, -160))
	await ticks(6)
	var dir := (t1.pos - w.pos).normalized()
	s.act("aim", dir, 1.0)
	hud.aim_vec = dir * 200.0
	await ticks(4)
	await shot("03_wren_knife")
	touch(1, ap + Vector2(-20, -160), false)
	hud.drop_aim()
	s.act("aim", dir, 1.0)
	s.act("release")
	await ticks(40)
	# carrying the body to the bush
	w.pos = t1.pos + Vector2(0.3, 0.2)
	await ticks(2)
	s.holding = true
	hud.ctx_held = true
	await ticks(40)
	hud.ctx_held = false
	w.pos = Vector2(10.4, 33.6)
	w.facing = Vector2.DOWN
	await ticks(20)
	await shot("04_wren_hide_body")
	# Training 2: Keeper on the lighthouse, aim settling on the sentry
	game.play("keeper")
	await ticks(5)
	s = game.sim
	var k := s.agents[1]
	k.pos = Level.PERCH
	k.perch = true
	hud.seen["climb"] = true
	hud.seen["mark"] = true
	s.started = true
	await ticks(30)
	var k1 := guard("K1")
	var d := (k1.pos - k.pos).normalized()
	touch(1, ap, true)
	drag(1, ap + d * 200.0)
	await ticks(20)
	await shot("05_keeper_fire")
	touch(1, ap + d * 200.0, false)
	hud.drop_aim()
	# Training 3: Fuse at the fence
	game.play("fuse")
	await ticks(5)
	s = game.sim
	s.agents[2].pos = Vector2(21.5, 7.2)
	s.agents[2].facing = Vector2.RIGHT
	hud.seen["flat"] = true
	s.started = true
	await ticks(30)
	await shot("06_fuse_cut_fence")
	# the raid: all three, switch by portrait
	game.play("raid")
	await ticks(10)
	await shot("07_raid_start")
	# a won training: Next
	game.play("wren")
	await ticks(3)
	game.sim.started = true
	game.sim.clock = 48.37
	game.sim.result = "won"
	await ticks(10)
	await shot("08_training_done")
	quit()
