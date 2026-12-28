extends SceneTree
## Takes the picture tools/icon.py makes the icons from: a chubby pink squishy kitten, on nothing.
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script tools/icon_shot.gd -- /tmp/kitten.png


func _initialize() -> void:
	var v := SubViewport.new()
	v.size = Vector2i(1024, 1024)
	v.own_world_3d = true
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_8X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var we := WorldEnvironment.new()
	we.environment = Stage.environment(1.25)
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	v.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = .45
	v.add_child(sun)
	sun.look_at_from_position(Vector3(-3, 5, 5), Vector3.ZERO)
	var c := Camera3D.new()
	c.fov = 21
	v.add_child(c)
	c.look_at_from_position(Vector3(0, .9, 8.2), Vector3(0, .12, 0))
	v.add_child(_kitten())
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()


## Round like a mochi, wide low eyes, big cheeks: nothing pointed.
func _kitten() -> Node3D:
	var k := Node3D.new()
	var pink := _glowing("ff9fcb", .4, .5)
	var rose := _glowing("ff5f9c", .7, .35)
	var ink := Looks.plain(Color("3a0f3d"), .1)
	var white := _glowing("ffffff", .3, .7)
	var ball := func(m: Material, at: Vector3, size: Vector3, lean := 0.0):
		var o := Looks.node(Looks.sphere(1, 64, 40), m, at)
		o.scale = size
		o.rotation.z = lean
		k.add_child(o)
	k.add_child(Looks.node(_mochi(), pink))
	for x in [-1, 1]:
		ball.call(pink, Vector3(x * .8, .86, 0), Vector3(.36, .46, .26), -x * .5)
		ball.call(rose, Vector3(x * .8, .86, .17), Vector3(.2, .29, .13), -x * .5)
		ball.call(ink, Vector3(x * .5, -.06, .93), Vector3(.18, .22, .09))
		ball.call(white, Vector3(x * .5 - .055, .03, 1.02), Vector3(.075, .085, .03))
		ball.call(white, Vector3(x * .5 + .065, -.13, 1.02), Vector3(.035, .04, .02))
		ball.call(rose, Vector3(x * .84, -.34, .83), Vector3(.2, .13, .12), x * .1)
		ball.call(pink, Vector3(x * .42, -.77, .9), Vector3(.25, .2, .24))
		var lip := Looks.node(Looks.arc(.085, .024, PI, TAU, 24, 10), ink, Vector3(x * .085, -.25, 1.05))
		k.add_child(lip)
	return k


## A ball that sags: widest low down, flat underneath.
func _mochi() -> ArrayMesh:
	var p := PackedVector3Array()
	for j in 81:
		for i in 97:
			var d := Shapes.dir(i, j, 96, 80)
			var low := smoothstep(.7, -.6, d.y)
			p.append(Vector3(d.x * (1.2 + .24 * low), d.y * (1.06 if d.y > 0 else .98), d.z * (.98 + .12 * low)))
	return Looks.build(p, Shapes.normals(p, 96, 80), Shapes.indices(96, 80))


## A colour that keeps some light of its own, so its shadows stay soft.
func _glowing(c: String, rough: float, light: float) -> StandardMaterial3D:
	var m := Looks.plain(Color(c), rough)
	m.emission_enabled = true
	m.emission = Color(c) * light
	return m
