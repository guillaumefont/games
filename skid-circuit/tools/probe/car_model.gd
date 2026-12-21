extends SceneTree
## One car's 3D view model before and after its real model (tools/cars/model3d.py), side by side:
## the extruded body on the left, the modelled one on the right, seen from the 3D camera's angle.
##   godot --path . --rendering-method gl_compatibility --resolution 1400x800 --script tools/probe/car_model.gd -- out.png slide [paint] [dist] [yaw]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "car_model.png"
	var id: String = args[1] if args.size() > 1 else "slide"
	var paint := Color(args[2]) if args.size() > 2 else Color("#ff7a1a")
	var dist := float(args[3]) if args.size() > 3 else 9.0
	var yaw := float(args[4]) if args.size() > 4 else 0.0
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
	sun.light_energy = View3D.SUN_COMPAT if RenderingServer.get_current_rendering_method() == "gl_compatibility" else View3D.SUN_ENERGY
	sun.shadow_enabled = true
	sun.look_at_from_position(Vector3.ZERO, Vector3(View3D.SUN.x, -1.0, View3D.SUN.y).normalized(), Vector3.UP)
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#4b5058")
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	var model := 0
	for k in Garage.MODELS.size():
		if Garage.MODELS[k].id == id:
			model = k
	for i in 2:
		View3D.use_models = i == 1
		var car := View3D.make_car(model, paint)
		car.position = Vector3(-1.6 + i * 3.2, 0.0, 0.0)
		car.rotation.y = PI / 2.0 + yaw  # nose up the screen (-z)
		root.add_child(car)
	var cam := Camera3D.new()
	cam.fov = 30.0
	var pitch := acos((1.0 + World.TILT_R) * 0.5)  # the game's 3D camera, from straight down
	cam.look_at_from_position(Vector3(0, cos(pitch), sin(pitch)) * dist, Vector3(0, 0.5, 0), Vector3.UP)
	root.add_child(cam)
	cam.current = true
	for f in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
