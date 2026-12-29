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
	print("DC ", n, " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tri ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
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
			var r := g.sim.robots[0]
			me.think(g.sim)
			g.hud.move = r.move
			g.hud._stick = 0
			g.hud._home = g.hud._stick_rest()
			g.hud._aim = 1 if r.aim != Vector2.ZERO else -1
			g.hud._aim_home = g.hud._aim_rest()
			g.hud._aim_knob = g.hud._aim_home + r.aim.limit_length(1.0) * Hud.STICK_R
			g.hud._pressed = {2: {"b": -1 if n % 2 else 0, "from": Vector2.ZERO, "at": Vector2.ZERO}} if r.fire else {}
			var show := g.sim.events.any(func(e): return e.t in ["perce", "eclair", "frappe"])
			if (g.sim.time > next or show and g.sim.time > next - 4.0) and n < 6:
				next = g.sim.time + 6.0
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
