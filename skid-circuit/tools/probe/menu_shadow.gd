extends SceneTree
## The cars and their shadows in the menus: xvfb-run godot --path . --rendering-method gl_compatibility
## --resolution 1080x2410 --script tools/probe/menu_shadow.gd -- <out dir> <car ids, by commas> [light|dark] [paint 0..9]
## Then home_<id>.png and garage_<id>.png, cut round the car. --turn adds the turn from one to the other.
var g: Game


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	Save.set_setting("tutorial_offered", true)
	Save.set_setting("theme", a[2] if a.size() > 2 else "light")
	Save.set_setting("car_paint", int(a[3]) if a.size() > 3 else 0)
	await process_frame
	for id in a[1].split(","):
		for k in Garage.MODELS.size():
			if Garage.MODELS[k].id == id:
				Save.set_setting("car_model", k)
				if not Garage.owns(k):
					Save.set_v("garage", "owned", (Save.get_v("garage", "owned", []) as Array) + [id])
		g = load("res://scenes/main.tscn").instantiate()
		root.add_child(g)
		await _shot("%s/home_%s.png" % [a[0], id], 40)
		g._press("garage", null)
		if a.has("--turn"):
			for n in 6:
				await _shot("%s/turn_%s_%d.png" % [a[0], id, n], 4)
		await _shot("%s/garage_%s.png" % [a[0], id], 60)
		g.free()
	quit()


func _shot(path: String, frames: int) -> void:
	for f in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var w := img.get_width()
	img.get_region(Rect2i(0, int(w * 0.62), w, int(w * 0.86))).save_png(path)
