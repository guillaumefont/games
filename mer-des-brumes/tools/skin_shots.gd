extends SceneTree
## A picture of every style (needs a display): the ship, then its crew with all it fires.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --resolution 640x640 --script tools/skin_shots.gd -- /tmp/skins [hull] [style,style...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/skins"
	var hk: String = args[1] if args.size() > 1 else "fregate"
	var only: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.html("7cc4d4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.html("dce8f0")
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.95
	sun.light_color = Color.html("fff0da")
	root.add_child(sun)
	sun.look_at_from_position(Vector3(7, 12, 8), Vector3.ZERO, Vector3.UP)
	var cam := Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	await process_frame
	var up := {"voiles": 3}
	var crew := ["sabre", "sabre", "pistolet", "fusil", "grenade", "grenade"]
	for sk in Rules.SKINS:
		if only.size() and not only.has(sk.k):
			continue
		var sc: float = Rules.HULLS[hk].scale.z
		var n := Models.ship(Models.ship_cfg(hk, up, crew, {}, sk.k, true))
		root.add_child(n)
		Models.billow(n, 0.4, 1.0)
		Crew.animate(n.get_meta("men"), 1.0, "fight", 1.2)
		cam.look_at_from_position(Vector3(12.5, 7.0, 10.5) * sc, Vector3(0, 3.0 * sc, 0.4), Vector3.UP)
		await shot(out + "/%s-%s.png" % [hk, sk.k])
		n.free()
		var g := Crew.lineup(sk.k)
		root.add_child(g)
		Crew.animate(g.get_meta("men"), 2.0, "sail", 0)
		for m: Node3D in g.get_meta("men"):
			(m.get_child(1) as Node3D).rotation = Vector3(-2.2, 0.5, 0)   # weapons up
		var x := -1.95
		for what in ["ball", "pistolet", "fusil", "grenade"]:
			var pr := Attacks.projectile(sk.k, what)
			pr.scale = Vector3.ONE * 0.42
			pr.position = Vector3(x, 3.6, 0.6)
			pr.rotation = Vector3(0.25, 0.9 if pr.get_meta("motion") == "face" else 0.3, 0)
			root.add_child(pr)
			pr.reparent(g)
			x += 1.3
		cam.look_at_from_position(Vector3(0, 2.6, 10.5), Vector3(0, 2.05, 0), Vector3.UP)
		await shot(out + "/crew-%s.png" % sk.k)
		g.free()
	quit()


func shot(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
