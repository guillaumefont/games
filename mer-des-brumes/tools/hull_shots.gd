extends SceneTree
## The eight hulls: one close-up each, on the sea (needs a display):
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --resolution 540x480 --script tools/hull_shots.gd -- /tmp/shots

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(out)
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.save_path = "user://hull_shots_save.json"
	g.driven = true
	root.add_child(g)
	await process_frame
	g.s = Rules.fresh()
	g.s.crew = {"sabre": 2, "pistolet": 1, "fusil": 1, "grenade": 1}
	g.hud.visible = false
	g.gulls.visible = false
	for e in g.enemies:
		e.node.visible = false
	g.P.node.position = Vector3(-140, 0, 140)
	for hk: String in Rules.HULL_ORDER:
		g.s.ship = hk
		g.s.up.voiles = 1
		g.rebuild_player()
		g.P.h = 0.75
		g.anim_boat(g.P, 2.0, 0.016)
		var c := g.P.pos() + Vector3(0, 2.2, 0)
		g.camera.look_at_from_position(c + Vector3(17, 10, 2), c, Vector3.UP)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/coque-%s.png" % [out, hk])
	quit()
