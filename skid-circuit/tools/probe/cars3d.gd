extends SceneTree
## The 3D view's cars side by side (View3D.make_car), seen from the 3D camera's angle and close up:
##   godot --path . --rendering-method gl_compatibility --resolution 1600x1000 --script tools/probe/cars3d.gd -- out.png [id ...]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "cars3d.png"
	var ids: Array = args.slice(1)
	var root := Node3D.new()
	get_root().add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#4b5058")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = View3D.AMBIENT
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	var d := Vector3(View3D.SUN.x, -1.0, View3D.SUN.y).normalized()
	sun.look_at_from_position(Vector3.ZERO, d, Vector3.UP)
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#4b5058")
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	var models := []
	for k in Garage.MODELS.size():
		var m: Dictionary = Garage.MODELS[k]
		if (ids.is_empty() and not m.get("retired", false)) or ids.has(m.id):
			models.append(k)
	var cols := 6
	var paints := [Color("#ff7a1a"), Color("#2e86de"), Color("#e74c3c"), Color("#f1c40f"), Color("#2ecc71"), Color("#f4f4f0")]
	for i in models.size():
		var car := View3D.make_car(models[i], paints[i % paints.size()])
		car.position = Vector3((i % cols) * 3.6, 0.0, (i / cols) * 6.0)
		car.rotation.y = PI / 2.0  # nose up the screen (-z)
		root.add_child(car)
	var rows := ceili(models.size() / float(cols))
	var cam := Camera3D.new()
	cam.fov = 30.0
	var centre := Vector3((cols - 1) * 1.8, 0.0, (rows - 1) * 3.0)
	cam.look_at_from_position(centre + Vector3(0, 1, 0.75).normalized() * (rows * 8.0 + 8.0), centre, Vector3.UP)
	root.add_child(cam)
	cam.current = true
	for f in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
