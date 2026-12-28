extends SceneTree
## Pictures of the factory: -- out.png rush [close]


func _initialize() -> void:
	seed(4)
	var a := OS.get_cmdline_user_args()
	var we := WorldEnvironment.new()
	we.environment = Stage.environment(.62)
	we.environment.background_color = Color("ff8fc4")
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff4e6")
	sun.light_energy = .5
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.shadow_opacity = .6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90
	root.add_child(sun)
	sun.look_at_from_position(Vector3(-5, 12, 7), Vector3.ZERO)
	var f := Factory.new()
	root.add_child(f)
	f.build(int(a[1]))
	var me := ["ef4d7f", "d8562f", "ffd3b5", "tails"]
	var cam := Camera3D.new()
	root.add_child(cam)
	if a.size() > 2:
		f.person(me, Vector3(-3.1, 0, -2.9), -.9)
		cam.fov = 26
		cam.look_at_from_position(Vector3(-1.2, 7.4, 7.0), Vector3(-4.1, .7, -3.2))
	else:
		var maker := f.person(me, Vector3(-1.6, 0, -2.6), -.6)
		var tray := Looks.node(Factory.round_box(Vector3(1.3, .08, .8), .04), Looks.plain(Color.WHITE, .4), Vector3(0, .75, .85), true)
		maker.add_child(tray)
		var s := Squishy.new(Game.plain({"color": "bleu"}))
		s.scale *= .42
		s.position = Vector3(0, .8 + .34, .85)
		maker.add_child(s)
		f.person(Stage.FOLK[0], Vector3(4.1, 0, 10.0), PI * .96)
		f.person(Stage.FOLK[1], Vector3(-2.2, 0, 9.35), .35)
		f.person(Stage.FOLK[3], Vector3(-.4, 0, 9.5), -.2)
		f.person(Stage.FOLK[2], Vector3(.7, 0, 11.0), .1)
		cam.fov = 24
		cam.look_at_from_position(Vector3(0, 41, 33), Vector3(0, 0, .75))
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()
