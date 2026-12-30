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
	await snap("depart")
	var w := g.workshop
	g.stock.build_part("bas_pattes")
	w.refresh()
	await wait(0.7)
	await snap("geste")
	w.build.merge(Parts.make("petit", "pattes", ""), true)
	g.stock.build_part("corps_petit")
	w.first = false
	g.stock.gain({"fer": 30, "cuivre": 9, "cristal": 14})
	for k in ["bras_petit", "bras_petit", "tete_antenne", "arme_fusil", "arme_fusil"]:
		g.stock.build_part(k)
	for i in 5:
		w.tab = i
		w.refresh()
		w.changed.emit([])
		await wait(0.5)
		await snap("atelier%d" % i)
	w.build.merge(Parts.starter(), true)
	g.unlocked = 6
	w.unlocked = 6
	for k in ["scie", "flammes"]:
		g.stock.build_part("arme_" + k)
	w.refresh()
	w.changed.emit([])
	await wait(0.8)
	await snap("premier")
	w.held = "arme_scie"
	w._ghost.texture = load("res://icons/pieces/arme_scie.png")
	w._ghost.visible = true
	w._at = w._spot("torse_1") + Vector2(6, 44)
	await wait(0.2)
	await snap("glisser")
	w.held = ""
	w._ghost.visible = false
	var big := Parts.make("grand", "jambes", "casque", ["grand", "grand"], ["scie", "flammes", "roquettes"], [["mitraillette", "fusil"], ["pilon", ""]], "fusil")
	var mid := Parts.make("moyen", "roues", "casque", ["moyen", "moyen"], ["mitraillette", "", "minigun"], [["scie"], ["taser"]])
	for b in [mid, big]:
		g.stock.grant(b)
		w.build.merge(b, true)
		w.refresh()
		w.changed.emit([])
		await wait(1.5)
		await snap("atelier_" + b.corps)
	w.tab = 5
	for q in [["petit", "roues", "antenne", "petit"], ["moyen", "roues", "casque", "moyen"], ["grand", "jambes", "casque", "grand"]]:
		var b := Parts.make(q[0], q[1], q[2], [q[3], q[3]], ["fusil", "fusil", "fusil", "fusil"], [["fusil", "fusil"], ["fusil", "fusil"]], "", Parts.DECOS.keys())
		g.stock.grant(b)
		w.build.merge(b, true)
		for angle in [0.4, 2.6]:
			g.arena.spin = angle
			w.refresh()
			w.changed.emit([])
			await wait(1.2)
			await snap("deco_%s_%d" % [q[0], int(angle)])
	g.arena.spin = 0.4
	big.deco = Parts.DECOS.keys()
	g.stock.grant(big)
	w.build.merge(big, true)
	w.tab = 4
	w.refresh()
	w.changed.emit([])
	await wait(1.2)
	w.held = "arme_canon"
	w._ghost.texture = load("res://icons/pieces/arme_canon.png")
	w._ghost.visible = true
	w._at = Vector2(330, 250)
	await wait(0.2)
	await snap("glisser_grand")
	w.held = ""
	w._ghost.visible = false
	var foes := Parts.opponents()
	var gun := Parts.make("grand", "roues", "antenne", ["grand", "grand"], ["mitraillette", "", "canon", "rail"], [["minigun", ""], ["", "pistolet"]])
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
			g.hud._pressed = {2: {"b": Hud.FIST if n % 4 == 0 else 0, "from": Vector2.ZERO, "at": Vector2.ZERO}} if r.fire and n % 2 == 0 else {}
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
