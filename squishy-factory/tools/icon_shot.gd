extends SceneTree
## Takes the picture tools/icon.py makes the icons from: a pink dumpling with rhinestones, on nothing.
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script tools/icon_shot.gd -- /tmp/dumpling.png


func _initialize() -> void:
	var v := SubViewport.new()
	v.size = Vector2i(1024, 1024)
	v.own_world_3d = true
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_8X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var we := WorldEnvironment.new()
	we.environment = Stage.environment(1.0)
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	v.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = .8
	v.add_child(sun)
	sun.look_at_from_position(Vector3(-3, 5, 5), Vector3.ZERO)
	var c := Camera3D.new()
	c.fov = 21
	v.add_child(c)
	c.look_at_from_position(Vector3(0, 1.5, 7.6), Vector3(0, .1, 0))
	var s := Squishy.new(Game.plain({}, "dum", "rose"))
	s.rotation.y = -.15
	v.add_child(s)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
