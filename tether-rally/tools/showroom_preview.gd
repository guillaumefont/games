extends SceneTree
# Renders the garage stage in each world (one PNG per world) for design previews.
#   PREVIEW_OUT=/tmp/shots xvfb-run -a -s "-screen 0 800x800x24" godot --path . --rendering-method mobile --resolution 800x800 --script tools/showroom_preview.gd
const WorldView = preload("res://scripts/world_view.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
func _initialize() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var out := OS.get_environment("PREVIEW_OUT")
	var view := WorldView.new()
	root.add_child(view)
	await process_frame
	root.world_3d.environment = view.env
	var bodies := { "snow": "sled", "forest": "pickup", "sand": "buggy", "rock": "crawler" }
	for t in ["snow", "forest", "sand", "rock"]:
		view.showroom(Cosmetics.look("amber", "none", "car", bodies[t]), t)
		for k in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, t])
	quit()
