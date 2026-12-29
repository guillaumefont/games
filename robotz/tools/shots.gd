extends SceneTree
## Screens of the real game: xvfb-run -a godot --path . --fixed-fps 60 --script tools/shots.gd -- <folder>

var out := "/tmp/shots"

func snap(n: String) -> void:
	# drawing is off between two screens (much faster without a GPU); needs --fixed-fps 60
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false

func wait(s: float) -> void:
	await create_timer(s).timeout

func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute("user://robotz.json")
	var g: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await wait(1.5)
	for i in 5:
		g.workshop.tab = i
		g.workshop.refresh()
		await wait(0.2)
		await snap("atelier%d" % i)
	g.stock.gain({"fer": 12, "cuivre": 3, "cristal": 5})
	g.stock.pieces["arme_scie"] = 1
	g.workshop._seen = "roquettes"
	g.workshop.refresh()
	await wait(0.2)
	await snap("atelier_armes")
	var big := Parts.make("large", "jambes", "casque", ["grand", "petit"], ["roquettes", "flammes"], "scie", "fusil")
	g.stock.grant(big)
	g.build = big
	g.workshop.build = big
	g.workshop.refresh()
	g.arena.show_robot(big)
	await wait(1.0)
	await snap("atelier_large")
	var foes := Parts.opponents()
	var gun := Parts.make("large", "jambes", "antenne", ["grand", "petit"], ["canon", "minigun"], "rail", "pistolet")
	for j in [[big, foes.size() - 1], [gun, 8], [Parts.starter(), 1]]:
		g.build = j[0]
		g.workshop.build = j[0]
		g.workshop.opponent = j[1]
		g.stock.grant(j[0])
		g.start_fight()
		var me := Bot.new(0, 0.9)
		var n := 0
		var next := 1.0
		while g.sim and not g.sim.over:
			me.think(g.sim)
			g.hud.move = g.sim.robots[0].move
			g.hud._stick = 0
			g.hud._home = g.hud._stick_rest()
			g.hud._fire = 0 if g.sim.robots[0].fire else -1
			var show := g.sim.events.any(func(e): return e.t in ["perce", "eclair", "frappe"])
			if (g.sim.time > next or show) and n < 6:
				next = g.sim.time + 1.7
				n += 1
				await snap("combat%d_%d" % [j[1], n])
			await process_frame
		await wait(0.6)
		await snap("fin%d" % j[1])
		await wait(1.6)
		await snap("fin%d_b" % j[1])
		await wait(2.0)
		await snap("retour%d" % j[1])
	quit()
