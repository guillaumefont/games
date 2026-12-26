extends SceneTree
## Pictures of a ride on the mountain, physics stepped ahead between them:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 \
##     --path . --script tools/roam_shots.gd -- out_dir run [seconds ...]
## `run` is a run's name, "x,z,way" for a straight ride from there, "map" or "lift".


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var g: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.hud.get_node("Veil").visible = false
	var ro := g.roam
	ro.learnt = 9
	var tag := args[1].replace(",", "_").replace(" ", "_")
	var t := 0.0
	if args[1] == "map":
		ro.open_map()
	elif args[1] == "lift":
		ro.board(g.resort.lifts[int(args[2])])
	else:
		for p: Dictionary in g.mountain.info.pistes:
			if p.name == args[1]:
				ro.autoplay = Guide.new(p.line)
				var a := ro.autoplay.line[0]
				var w := ro.autoplay.line[2] - a
				ro.drop(a, atan2(w.x, -w.y), 5.0)
		if ro.autoplay == null:
			var q := args[1].split(",")
			var a := Vector2(float(q[0]), float(q[1]))
			var way := deg_to_rad(float(q[2]))
			var line := []
			for i in 200:
				var p := a + Vector2(sin(way), -cos(way)) * i * 12.0
				line.append([p.x, p.y])
			ro.autoplay = Guide.new(line)
			ro.autoplay.swing = float(q[3]) if q.size() > 3 else 7.0
			ro.drop(a, way, 5.0)
	RenderingServer.render_loop_enabled = false
	for a in args.slice(2 if args[1] != "lift" else 3) if args.size() > 2 else ["0"]:
		while t < float(a):
			ro.frame(Game.STEP)
			t += Game.STEP
		RenderingServer.render_loop_enabled = true
		ro.draw_frame(0.0)
		await process_frame
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, tag, a])
		RenderingServer.render_loop_enabled = false
		var r := ro.rider
		print("%s %s: at %s %.0f km/h depth %.2f air %s down %.1f slide %d strain %.2f" % [tag, a, r.pos.round(), r.speed * 3.6, r.depth(), r.air, r.down, ro.slide.moving, ro.slide.strain])
	quit()
