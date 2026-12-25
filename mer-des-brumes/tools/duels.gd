extends SceneTree
## Balance check of the eight hulls, headless (prints tables, checks nothing):
##   godot --headless --path . --script tools/duels.gd -- ai     every hull against every hull, both sailed by the AI
##   godot --headless --path . --script tools/duels.gd -- kite   a player who keeps his distance, against enemies of level 1..5
## Add seeds (default 6) and a hull (default: all) to run several at once. Ships are fresh from the yard, with no upgrade.

const LIMIT := 150.0     # seconds before a fight counts as a draw
const DT := 1.0 / 30

var g: Game


func setup(mine: String, foe_hull: String, foe_lvl: int, sd: int) -> Game.Boat:
	g.end_combat()
	for b in g.balls:
		b.n.queue_free()
	g.balls.clear()
	while g.enemies.size() > 1:
		var x: Game.Boat = g.enemies.pop_back()
		x.node.queue_free()
	g.spawn_timers.clear()
	if g.enemies.is_empty():
		g.spawn_enemy(true, "pirate")
	g.rng.seed = sd
	g.alive = true
	g.s.ship = mine
	g.s.balls = 9999
	for k in g.s.up:
		g.s.up[k] = 0
	g.rebuild_player()
	g.P.hp = g.P.max_hp
	g.P.rl = {}
	g.P.v = 0.0
	var e: Game.Boat = g.enemies[0]
	e.kind = "pirate"
	e.state = "wander"
	e.offline = false
	e.lvl = foe_lvl
	e.up = {}
	if foe_lvl > 0:
		var bd := Rules.enemy_build(foe_lvl, g.rng)
		e.hk = bd.hull
		e.st = bd.st
	else:
		e.hk = foe_hull
		e.st = Rules.ship_stats(foe_hull, {}, 0.0, false)
		e.st.range /= Rules.AI_RANGE_K   # same reach as the player's
	e.st.hook = false
	e.hp = e.st.max_hp
	e.max_hp = e.hp
	e.rl = {}
	e.v = 0.0
	var a := g.rng.randf() * TAU
	g.P.node.position = Vector3(-140, 0, 140)
	e.node.position = g.P.pos() + Vector3(cos(a), 0, sin(a)) * 45.0
	g.P.h = g.rng.randf() * TAU
	e.h = g.rng.randf() * TAU
	g.isles.clear()
	g.start_combat(e, "fight")
	return e


## 1 won, 0 lost, 0.5 out of time; and how long it took.
func duel(e: Game.Boat, kite: bool) -> Array:
	var t := 0.0
	g.connected = kite
	while t < LIMIT:
		t += DT
		# keep to the open sea
		var c := g.P.xz()
		if c.length() > 215.0 or c.length() < 70.0:
			var to := Vector2(-140, 140) - c
			g.P.node.position += Vector3(to.x, 0, to.y)
			e.node.position += Vector3(to.x, 0, to.y)
		if kite:
			_kite(e)
		g.step(DT)
		if not g.alive or g.P.hp <= 0:
			return [0.0, t]
		if e.state == "sink":
			return [1.0, t]
		if g.combat.is_empty():
			g.start_combat(e, "fight")
	return [0.5, t]


## A cautious player: sails away whenever the foe can reach him, else closes in; fires all he can.
func _kite(e: Game.Boat) -> void:
	var to := e.xz() - g.P.xz()
	var d := to.length()
	var keep := minf(float(g.P.st.range) - 4.0, maxf(float(e.st.range) + 4.0, float(g.P.st.min_range) + 4.0))
	var want := atan2(to.x, to.y)
	if g.P.st.ram > 0:
		if not g.P.ram_ready:
			want += PI
	elif d < keep:
		want += PI
	g.hud.joy_active = true
	g.hud.joy_mag = 1.0
	g.hud.joy_vec = Vector2(sin(want), cos(want))
	if d < g.P.st.range and d >= g.P.st.min_range:
		g.hud.aim_vec = to.normalized()
		for i in 4:
			var ready := false
			for b in Rules.batteries(g.P.st):
				ready = ready or g.P.rl.get(b.k, 0.0) <= 0
			if ready:
				g.fire_aimed()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "ai"
	var seeds: int = int(args[1]) if args.size() > 1 else 6
	g = load("res://scenes/main.tscn").instantiate()
	g.save_path = "user://duels_save.json"
	g.driven = true
	root.add_child(g)
	await process_frame
	g.s = Rules.fresh()
	g.s.crew = {"sabre": 0, "pistolet": 0, "fusil": 0, "grenade": 0}
	var cols: Array = Rules.HULL_ORDER if mode == "ai" else [1, 2, 3, 4, 5]
	print("%-10s" % mode, " ".join(cols.map(func(c): return "%9s" % str(c).left(9))), "    mean")
	for hk: String in ([args[2]] if args.size() > 2 else Rules.HULL_ORDER):
		var row := ""
		var sum := 0.0
		for c in cols:
			var w := 0.0
			var tt := 0.0
			for i in seeds:
				var e := setup(hk, c if mode == "ai" else "", 0 if mode == "ai" else c, 100 + i)
				var r := duel(e, mode == "kite")
				w += r[0]
				tt += r[1]
			row += " %4d%% %3ds" % [roundi(w / seeds * 100), roundi(tt / seeds)]
			sum += w / seeds
			await process_frame
		print("%-10s" % hk, row, "   %3d%%" % roundi(sum / cols.size() * 100))
	quit()
