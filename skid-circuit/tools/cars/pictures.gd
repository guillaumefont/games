extends SceneTree
## Draws the garage's and menus' pictures of the cars from their 3D models, straight from above:
##   godot --path . --rendering-method gl_compatibility --script tools/cars/pictures.gd [-- id ...]
## cars/<id>.png (the shading in grey, details in colour) and cars/<id>_mask.png (red: paint, green:
## stripes), as shaders/car_paint.gdshader reads them. Run it after prepare_models.py or a change to
## View3D.LIVERY, then commit the PNGs.

const SIZE := Vector2i(1200, 600)


func _init() -> void:
	var vp := SubViewport.new()
	vp.size = SIZE * 2  # twice the size, scaled down: smooth edges
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = Garage.SPRITE_M.y
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 0), Vector3.ZERO, Vector3(0, 0, -1))  # nose (+x) to the right
	cam.current = true
	var ids := OS.get_cmdline_user_args()
	for k in Garage.MODELS.size():
		var id: String = Garage.MODELS[k].id
		if not View3D.LIVERY.has(id) or not (ids.is_empty() or ids.has(id)):
			continue
		var car := View3D.make_car(k, Color.WHITE)
		vp.add_child(car)
		for pass_i in [1, 2]:
			for m: ShaderMaterial in car.get_meta("mats"):
				m.set_shader_parameter("picture", pass_i)
			for f in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.linear_to_srgb()  # a transparent viewport comes back linear
			img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
			img.save_png("res://cars/%s%s.png" % [id, "_mask" if pass_i == 2 else ""])
		car.free()
	quit()
