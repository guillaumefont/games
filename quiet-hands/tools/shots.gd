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


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await ticks(10)
	await shot("01_start")
	var s := game.sim
	var hud := game.hud
	# Wren creeps up behind the cliff walker, thumbs on screen
	touch(0, Vector2(260, 520), true)
	drag(0, Vector2(262, 470))
	await ticks(2)
	touch(0, Vector2(262, 470), false)
	s.agents[0].pos = Vector2(5, 14.0)
	s.agents[0].facing = Vector2.UP
	var g1 := s.guards[0]
	g1.pos = Vector2(5, 11.4)
	g1.route_i = 1
	g1.path = PackedVector2Array([Vector2(5, 9)])
	g1.path_speed = 1.25
	touch(0, Vector2(260, 520), true)
	drag(0, Vector2(262, 470))
	touch(1, Vector2(1000, 470), true)
	drag(1, Vector2(1000, 380))
	await ticks(20)
	await shot("02_wren_lunge")
	touch(0, Vector2(262, 470), false)
	touch(1, Vector2(1000, 380), false)
	await ticks(30)
	# Keeper on the lighthouse aiming at the mast sentry
	s.agents[1].pos = Level.PERCH
	s.agents[1].perch = true
	game.switch_to(1)
	await ticks(30)
	var g3 := s.guards[2]
	var d: Vector2 = (g3.pos - Level.PERCH).normalized()
	touch(1, Vector2(900, 560), true)
	drag(1, Vector2(900, 560) + d * 200.0)
	await ticks(45)
	await shot("03_keeper_aim")
	# leave her on overwatch, switch to Fuse at the mast with the charge set
	game.switch_to(2)
	touch(1, Vector2(900, 560) + d * 200.0, false)
	s.agents[2].pos = Vector2(29.3, 6.2)
	s.charge_planted = true
	s.charge_pos = Vector2(30.1, 6.6)
	s.charge_t = 21.4
	await ticks(40)
	await shot("04_fuse_charge")
	# a startled guard: Wren's portrait warns, the shout window drains
	s.charge_planted = false
	game.switch_to(0)
	s.agents[0].pos = s.guards[1].pos + Vector2(-1.2, 4.2)
	s.agents[0].facing = Vector2.UP
	s.agents[1].overwatch = false
	s.guards[1].beat_t = 0.0
	s.guards[1].beat_i = 0
	await ticks(36)
	await shot("05_shout_window")
	quit()
