extends SceneTree
## The big map: the hidden island, the Kraken (its warned blows, dive, anger), its size for each
## hull, being sunk by it, the big chest, and picking the hunt up again from a save. Runs headless:
##   godot --headless --path . --script tests/hunt_test.gd

const SAVE := "user://test_hunt.json"
const DT := 1.0 / 60

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func make_game() -> Game:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.save_path = SAVE
	g.driven = true
	root.add_child(g)
	g.rng.seed = 5
	return g


## Nothing else at sea.
func clear_sea(g: Game) -> void:
	for e in g.enemies.duplicate():
		if e.kind != "boss":
			e.node.queue_free()
			g.enemies.erase(e)


func run(g: Game, secs: float) -> void:
	for i in int(secs * 60):
		g.step(DT)


func rules() -> void:
	print("rules")
	var s := Rules.fresh()
	check(s.bigmaps == 1 and s.hunt == {}, "a new game starts with one big map")
	check(Rules.migrate({"coins": 5}).bigmaps == 1, "an old save gets one too")
	check(Rules.migrate({"bigmaps": 0}).bigmaps == 0, "a used one stays used")
	var h: Dictionary = Rules.migrate({"hunt": {"x": 10, "z": -90, "won": true}}).hunt
	check(h == {"x": 10.0, "z": -90.0, "won": true} and Rules.migrate({"hunt": "x"}).hunt == {}, "the hunt is saved")
	for k in Rules.HULLS:
		var b := Rules.boss_build(k, 0)
		check(b.hp > 0 and b.dive < Rules.HULLS[k].hp * 0.25 and Rules.boss_build(k, 2).hp > b.hp, "%s: a boss its size, tougher each time" % k)
	check(Rules.boss_build("galion", 99).hp == Rules.boss_build("galion", 5).hp, "up to a limit")
	check(Rules.hunt_gold("chaloupe") >= 2500 and Rules.hunt_gold("galion") > Rules.hunt_gold("sloop"), "a big treasure, bigger for a bigger ship")
	var got := []
	for i in range(1, 7):
		s.stats.treasures = i
		if Rules.finds_big_map(s):
			got.append(i)
	check(got == [3, 6], "every third treasure holds a big map")
	var rng := RandomNumberGenerator.new()
	var isles := Rules.islands()
	var ok := true
	for i in 60:
		rng.seed = i
		var from := Vector2.from_angle(i) * 150.0
		var p := Rules.hunt_spot(isles, from, rng)
		if p.length() > Rules.WORLD_R - 40 or p.distance_to(from) < 90:
			ok = false
		for isl in isles:
			if p.distance_to(Vector2(isl.x, isl.z)) < isl.r + Rules.HUNT_R + 15:
				ok = false
	check(ok, "the hidden island lies in open water, away from you")


func hunt() -> void:
	print("the hunt")
	DirAccess.remove_absolute(SAVE)
	var g := make_game()
	await process_frame
	clear_sea(g)
	g.step(DT)
	check(g.hud.press_action("Grande carte"), "the big map has its button")
	check(g.s.bigmaps == 0 and g.hunt != null and g.isles.size() == 19, "it is used, the island is still hidden")
	var at := g.hunt.at
	g.step(DT)
	check(not g.hud.action_labels().any(func(l): return l.begins_with("Grande carte")), "no button without a map")
	g.P.node.position = Vector3(at.x, 0, at.y) + Vector3(70, 0, 0)
	run(g, 4)
	clear_sea(g)
	check(g.isles.size() == 20 and g.hunt.boss != null and g.hunt.land.position.y > -0.01, "near it, the island rises out of the mist with its boss")
	check(g.combat.is_empty(), "the boss waits for you to come closer")
	for i in 40:
		g.treasure = {}
		g.s.maps = 1
		g.use_map()
		if Vector2(g.treasure.pos.x, g.treasure.pos.z).distance_to(at) < 20:
			check(false, "an ordinary treasure lies on the hidden island")
		g.treasure.node.queue_free()
	g.treasure = {}
	# the chest is guarded
	var coins: int = g.s.coins
	var by_chest := g.hunt.chest_at + (g.hunt.chest_at - at).normalized() * 5.0
	g.P.node.position = Vector3(by_chest.x, 0, by_chest.y)
	g.step(DT)
	check(g.s.coins == coins and not g.hunt.won(), "the chest can't be taken while the boss lives")
	# the fight
	g.P.node.position = Vector3(at.x + 38, 0, at.y)
	g.step(DT)
	var b := g.hunt.boss
	check(g.combat and g.combat.e == b, "close enough: it attacks")
	g.s.hook = true
	g.step(DT)
	check(g.can_aim() and not g.can_grapple(), "the green stick aims at it; no grapple")
	# a blow: warned, then it hurts whoever stays in the circle
	g.P.hp = g.P.max_hp
	g.hunt.next_t = 99
	g.hunt._slam(g.P.xz(), 1.6)
	run(g, 1.4)
	check(g.P.hp == g.P.max_hp and g.hunt.zones.size() == 1, "a red circle warns before the blow")
	run(g, 0.4)
	check(is_equal_approx(g.P.hp, g.P.max_hp - g.hunt.build.slam), "staying in it hurts")
	run(g, 1.5)
	check(g.hunt.zones.is_empty(), "the tentacle goes back under")
	var hp := g.P.hp
	g.hunt._slam(g.P.xz() + Vector2(0, 7), 1.6)
	run(g, 1.8)
	check(g.P.hp == hp, "out of the circle: safe")
	# cannonballs
	var aim := (b.xz() - g.P.xz()).normalized()
	check(g.aim_ray(aim).boat == b, "the red line meets it")
	g.fire(g.P.pos(), b, 1, 7.0, true, NAN, b.pos(), [], true)
	run(g, 1)
	check(is_equal_approx(b.hp, b.max_hp - 7), "a cannonball hurts it")
	# the dive
	g.hunt._dive()
	run(g, 1.0)
	check(g.hunt.hidden() and g.aim_ray((b.xz() - g.P.xz()).normalized()).boat == null, "under water nothing aims at it")
	run(g, 1.5)
	check(not g.hunt.hidden() and b.pos().y > -1, "then it comes up")
	g.hurt(b, b.hp - b.max_hp * 0.4, true)
	g.step(DT)
	check(g.hunt.angry, "below half, it is furious")
	# sunk by it
	coins = g.s.coins
	g.hurt(g.P, 9999, false, b)
	check(g.combat.is_empty() and b.coins == coins - g.s.coins, "it sinks you and keeps what you lose")
	run(g, 3)
	check(b.hp == b.max_hp and not g.hunt.angry and g.s.hunt, "it heals; the hunt goes on")
	# reload the game half way
	g.save()
	g.queue_free()
	await process_frame
	g = make_game()
	await process_frame
	clear_sea(g)
	check(g.hunt != null and g.hunt.at.distance_to(at) < 0.01, "the hunt survives closing the game")
	g.P.node.position = Vector3(at.x + 38, 0, at.y)
	run(g, 4)
	check(g.combat and g.combat.e.kind == "boss", "and the boss is still there")
	# win
	b = g.hunt.boss
	b.coins = 50
	coins = g.s.coins
	var timers := g.spawn_timers.size()
	g.hurt(b, 99999, true)
	check(g.combat.is_empty() and g.hunt.won() and g.s.stats.boss == 1 and g.s.coins == coins + 50, "beaten: it gives back what it took")
	check(g.spawn_timers.size() == timers and g.s.stats.sunk == 0, "a boss is not one of the ships at sea")
	run(g, 4)
	check(not g.enemies.has(b), "it is gone")
	check(Rules.load_game(SAVE).hunt.won, "the win is saved before the chest is taken")
	coins = g.s.coins
	by_chest = g.hunt.chest_at + (g.hunt.chest_at - at).normalized() * 5.0
	g.P.node.position = Vector3(by_chest.x, 0, by_chest.y)
	g.step(DT)
	check(g.s.coins == coins + Rules.hunt_gold(g.s.ship) and g.s.hunt == {}, "the big chest pays")
	g.step(DT)
	check(g.s.coins == coins + Rules.hunt_gold(g.s.ship), "once")
	g.P.node.position = Rules.DOCK
	run(g, 0.1)
	check(g.hunt == null and g.isles.size() == 19, "the island goes back to the mist")
	# a third treasure, a new hunt, then a new game in the middle of it
	g.s.stats.treasures = 2
	g.treasure = {"pos": g.P.pos(), "node": Node3D.new(), "gold": 10}
	g.add_child(g.treasure.node)
	g.step(DT)
	check(g.s.bigmaps == 1, "the third treasure holds a big map")
	g.use_big_map()
	g.reset_game()
	g.step(DT)
	check(g.hunt == null and g.s.hunt == {} and g.s.bigmaps == 1, "a new game forgets the hunt")
	g.queue_free()
	await process_frame


## A plain player sails circles around the boss, turns out of the red circles and fires whenever it
## can: with each bare hull it must win, and not in a few seconds.
func balance() -> void:
	print("balance")
	for hk in Rules.HULLS:
		var wins := 0
		var secs := 0.0
		var left := 0.0
		for n in 4:
			DirAccess.remove_absolute(SAVE)
			var g := make_game()
			await process_frame
			g.rng.seed = 100 + n
			clear_sea(g)
			g.spawn_timers.clear()
			g.s.ship = hk
			g.s.balls = 400
			g.rebuild_player()
			g.P.hp = g.pstats().max_hp
			g.use_big_map()
			var at := g.hunt.at
			g.P.node.position = Vector3(at.x + 60, 0, at.y)
			run(g, 4)
			g.P.node.position = Vector3(at.x + 38, 0, at.y)
			var t := 0.0
			while t < 240 and g.alive and not g.hunt.won():
				t += DT
				play(g)
				g.step(DT)
			if g.hunt.won():
				wins += 1
				left += g.P.hp / g.P.max_hp
			secs += t
			g.queue_free()
			await process_frame
		print("       %s: %d/4 won, %.0f s, %d %% hull left" % [hk, wins, secs / 4, 100 * left / maxi(1, wins)])
		check(wins >= 2 and secs / 4 > 15, "%s: the boss can be beaten, not at once" % hk)


func play(g: Game) -> void:
	var b := g.hunt.boss
	var off := g.P.xz() - b.xz()
	# around the boss, some 18 m away
	var a := off.angle() + 0.6
	var want := b.xz() + Vector2.from_angle(a) * 18.0
	var throttle := 0.8
	for z in g.hunt.zones:
		if z.t < z.dur and z.dur - z.t < 1.2 and g.hunt._lead(z.dur - z.t).distance_to(z.p) < z.r + 1.5:
			# turn away from the circle's middle
			var side := Vector2(cos(g.P.h), -sin(g.P.h))
			var s := 1.0 if (z.p - g.P.xz()).dot(side) < 0 else -1.0
			want = g.P.xz() + side * s * 20.0
			throttle = 1.0
			break
	var rel := Rules.wrap_a(atan2(want.x - g.P.xz().x, want.y - g.P.xz().y) - g.P.h)
	g.kb = {"l": rel > 0.08, "r": rel < -0.08, "f": g.throttle < throttle, "b": g.throttle > throttle + 0.1}
	if g.can_aim() and not g.hunt.hidden() and Engine.get_process_frames() >= 0:
		g.hud.aim_vec = -off.normalized()
		var ready := false
		for bt in Rules.batteries(g.P.st):
			if g.P.rl.get(bt.k, 0.0) <= -0.4:
				ready = true
		if ready:
			g.fire_aimed()


func _initialize() -> void:
	print("Mer des Brumes hunt test")
	rules()
	await hunt()
	await balance()
	DirAccess.remove_absolute(SAVE)
	print("hunt test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
