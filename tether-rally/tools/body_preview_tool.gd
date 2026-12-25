extends SceneTree
# scratch: render chosen bodies from three angles (front 3/4, rear 3/4, race camera-ish)
const TrackData = preload("res://scripts/track.gd")
const Defs = preload("res://scripts/track_defs.gd")
const WorldView = preload("res://scripts/world_view.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
func _initialize() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var out := OS.get_environment("PREVIEW_OUT")
	var bodies := OS.get_environment("BODIES").split(",")
	var themes := { "sled": "snow", "snowcat": "snow", "van": "snow", "pickup": "forest", "jeep": "forest", "hauler": "forest",
		"buggy": "sand", "rally": "sand", "bug": "sand", "monster": "rock", "crawler": "rock", "expedition": "rock" }
	var view := WorldView.new()
	root.add_child(view)
	await process_frame
	var cur := ""
	for b in bodies:
		if themes[b] != cur:
			cur = themes[b]
			view.theme_override = cur
			view.build(TrackData.new(Defs.TRACKS[1], "standard"))
		var tr: TrackData = view.track
		var s := tr.start_s + 260.0
		var p := tr.point_at(s)
		var look := Cosmetics.look("signal", "none", "hemp", b)
		var car := view._make_car(look["color"], false, look)
		view.dyn_root.add_child(car)
		var dir: Vector2 = p["dir"]
		car.position = WorldView.w3(p["pos"], tr.height_at(s) + WorldView.ROAD_Y)
		car.rotation.y = -dir.angle()
		var fwd := Vector3(dir.x, 0, dir.y)
		var left := Vector3(dir.y, 0, -dir.x)
		var i := 0
		for v in [[1.3, 1.5, 0.9], [-1.4, 1.4, 1.0], [0.25, 0.9, 2.6]]:
			view.camera.position = car.position + fwd * v[0] + left * v[1] + Vector3(0, v[2], 0)
			view.camera.look_at(car.position + Vector3(0, 0.3, 0))
			view.camera.fov = 34
			for k in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, b, i])
			i += 1
		car.queue_free()
		await process_frame
	quit()
