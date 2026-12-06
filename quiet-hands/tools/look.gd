extends SceneTree
## Art screenshots: the same four places of the headland every time, for before/after comparisons.
##   xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --path . --script tools/look.gd -- out_dir [nohud]

var game: Game
var out := "user://look"


func shot(name: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved ", name)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 5:
		await physics_frame
	game.play("raid")
	game.hud.visible = not args.has("nohud")
	var s := game.sim
	var spots := [["a_cove", 0, Vector2(5, 33)], ["b_compound", 2, Vector2(26, 15.5)],
		["c_barracks", 0, Vector2(31, 28.5)], ["d_lighthouse", 1, Vector2(52, 18)], ["e_jetty", 1, Vector2(50, 33)]]
	for sp in spots:
		s.agents[sp[1]].pos = sp[2]
		game.switch_to(sp[1])
		for i in 40:
			await process_frame
		await shot(sp[0])
	# close-ups of the people
	game.zoom = 0.4
	s.agents[0].pos = Vector2(30.0, 17.2)
	s.agents[2].pos = Vector2(28.8, 17.8)
	s.agents[1].pos = Vector2(31.2, 17.9)
	game.switch_to(0)
	for i in 60:
		await process_frame
	await shot("f_people")
	quit()
