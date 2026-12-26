extends SceneTree
## Screenshots of a bot's run, physics stepped ahead between them:
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 \
##     --path . --script tools/shots.gd -- out_dir [s metres ...]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	Game.autostart = false
	var g: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	await _shot(g, out + "/start.png")
	g.autoplay = Bot.new()
	g.autoplay.link = 4.5
	g.autoplay.jumps = true
	g.drop_in()
	for a in args.slice(1):
		var guard := 0
		while g.rider.s < float(a) and g.state != Game.DONE and guard < 20000:
			g.step()
			g.draw_frame(Game.STEP)
			guard += 1
		await _shot(g, out + "/s%s.png" % a)
		print("%s: %.0f km/h side %.1f slip %.2f load %.2f u %.1f air %s" % [a, g.rider.speed * 3.6, g.rider.side, g.rider.slip, g.rider.load, g.rider.u, g.rider.air])
	quit()


func _shot(g: Game, path: String) -> void:
	g.draw_frame(0.0)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(path)
