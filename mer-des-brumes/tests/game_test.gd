extends SceneTree
## The game: rules (hulls, caps, spending, saves), the joystick, broadside fire, the green aim
## stick, defending alone only when disconnected, the AI's manoeuvre, sinking and being sunk, treasure maps and the port. Runs headless:
##   godot --headless --path . --script tests/game_test.gd

const SAVE := "user://test_save.json"

var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func rules() -> void:
	print("rules")
	var s := Rules.fresh()
	check(s.coins == 2000 and s.maps == 10 and s.ship == "chaloupe", "a new game starts with 2 000 coins, 10 maps, a chaloupe")
	check(not s.has("diamonds"), "no diamonds")
	check(not s.hook and s.skin == "classique" and s.skins == ["classique"], "no grapple at the start; the classic style only")
	var m := Rules.migrate({"coins": 50, "diamonds": 3, "ship": "nope", "up": {"rameurs": 2, "voiles": 4}})
	check(m.vault == 300 and not m.has("diamonds"), "old diamonds come back as 100 coins each, in the coffre")
	check(m.ship == "chaloupe" and not m.up.has("rameurs") and m.up.voiles == 2, "unknown hull reset, upgrades clamped to the hull's caps")
	check(m.coins == 50 + 150 + 350, "the rowers are gone: what they cost comes back as coins")
	check(Rules.migrate({"up": {"grappin": 1}}).hook and not Rules.migrate({"up": {"grappin": 0}}).hook, "a save that had grapples keeps the grapple")
	check(Rules.migrate({"skins": ["glace", "nope"], "skin": "glace"}).skin == "glace" and Rules.migrate({"skin": "volcan"}).skin == "classique", "saved styles: only unlocked ones")
	check(Rules.migrate("garbage").coins == 2000, "a broken save starts a new game")
	# stats
	var st := Rules.ship_stats("chaloupe", {"voiles": 1, "capitaine": 1, "coque": 2}, 4)
	check(is_equal_approx(st.speed, 7 + 1.6), "one sail to start, each sail bought +1.6 knots")
	check(st.max_hp == 180 and st.crew_cap == 9, "hull +40, captain +3 crew places")
	var gal := Rules.ship_stats("galion", {}, 0)
	var bats := Rules.batteries(gal)
	check(bats.size() == 4, "the galion has broadsides and bow and stern chasers")
	check(Rules.guns_in_arcs(bats, PI / 2) == 5 and Rules.guns_in_arcs(bats, -PI / 2) == 5, "five guns a side")
	check(Rules.guns_in_arcs(Rules.batteries(Rules.ship_stats("chaloupe", {}, 0)), PI) == 0, "nothing fires astern of a chaloupe: get behind it")
	check(is_equal_approx(Rules.rel_bearing(0, 0, 0, 10, 0), PI / 2), "a target to +x is abeam to port of a ship heading +z")
	# money
	s = Rules.fresh()
	s.coins = 100
	s.vault = 500
	check(Rules.spend(s, 300) and s.coins == 0 and s.vault == 300, "purchases take coins on board first, then the coffre")
	check(not Rules.spend(s, 301), "can't spend more than you have")
	s = Rules.fresh()
	check(Rules.can_upgrade(s, "voiles"), "sails can be bought from the start")
	for i in 2:
		Rules.buy_upgrade(s, "voiles")
	check(s.up.voiles == 2 and not Rules.buy_upgrade(s, "voiles"), "upgrades stop at the hull's cap")
	check(Models.extra_sails(1, 2) == ["jib", "top0"] and Models.extra_sails(3, 9).size() == 4, "each sail bought shows: a jib, then topsails")
	# the grapple: bought once, with coins
	s.coins = 2000
	check(not Rules.can_upgrade(s, "grappin"), "no longer grapple before the grapple")
	check(not Rules.player_stats(s).hook, "no grapple at first")
	check(Rules.buy_hook(s) and s.hook and s.coins == 2000 - Rules.HOOK_COST, "the grapple is bought with coins")
	check(not Rules.buy_hook(s) and s.coins == 2000 - Rules.HOOK_COST, "only once")
	check(Rules.player_stats(s).hook and Rules.can_upgrade(s, "grappin"), "then it can be made longer")
	s.coins = 9000
	s.crew.sabre = 7
	check(Rules.buy_hull(s, "sloop") and s.ship == "sloop" and s.up.voiles == 0, "a new hull starts with no upgrades")
	check(s.hook, "the grapple follows you to the new hull")
	check(Rules.crew_count(s) == 7 and s.coins == 5500, "the sloop keeps its crew (8 places) and costs 3 500")
	s.crew.sabre = 8
	check(Rules.buy_hull(s, "fregate") and Rules.crew_count(s) == 8, "a bigger hull keeps everyone")
	check(Rules.yard_list(s) == ["sloop", "fregate", "galion"], "the starting boat leaves the shipyard once sold")
	s.coins = 1001
	check(Rules.defeat_loss(s) == 500 and s.coins == 501, "being sunk costs half the coins on board")
	s = Rules.fresh()
	s.coins = 5000
	check(Rules.deposit(s) == 3000 and s.vault == 3000, "the coffre holds 3 000 per level")
	check(Rules.buy_base(s, "coffre") and Rules.vault_cap(s) == 6000, "a bigger coffre")
	check(Rules.islands().size() == 19 and Rules.islands() == Rules.islands(), "the same 18 islands around the port every time")
	check(Rules.enemy_build(5).hull == "galion" and Rules.enemy_build(1).up.canons == 0, "enemy levels pick hull and upgrades")
	check(Rules.fmt(1234567) == "1 234 567", "French number format")
	Rules.save_game(s, SAVE)
	check(Rules.load_game(SAVE) == Rules.migrate(s), "saves and loads")
	# boarding: crews and captains
	var mine := Rules.fighters({"sabre": 4}, 0)
	check(mine.size() == 5 and mine[4].k == "capitaine" and mine[4].hp > Rules.CREW_HP, "four sabres and a captain, who falls last")
	var theirs := Rules.fighters({"sabre": 1}, 0)
	for i in 200:
		Rules.melee(mine, theirs, 0.05)
	check(Rules.alive_count(theirs) == 0 and Rules.alive_count(mine) > 0, "the bigger crew wins the melee")
	var weak := Rules.fighters({"sabre": 2}, 0)
	var strong := Rules.fighters({"fusil": 6}, 2)
	Rules.melee(strong, weak, 0.9)
	check(weak[0].hp <= 0 and weak[2].hp == weak[2].max, "the blows fall on the crew before the captain")
	check(Rules.survivors(mine).sabre == Rules.alive_count(mine) - 1, "survivors: the crew left standing")
	s = Rules.fresh()
	s.crew.sabre = 7
	Rules.take_hull(s, "sloop", {"voiles": 3, "grappin": 1, "capitaine": 0})
	check(s.ship == "sloop" and s.up.voiles == 3 and s.up.grappin == 1 and s.crew.sabre == 7, "a taken sloop keeps its upgrades and your crew")
	Rules.take_hull(s, "chaloupe", {"voiles": 3})
	check(s.up.voiles == 2 and s.crew.sabre == 6, "a smaller prize: upgrades to its caps, extra crew ashore")
	check(Rules.ship_stats("sloop", {"grappin": 1}, 0).grapple == 14.0, "grapples throw further")
	check(not Rules.enemy_build(1).st.hook and Rules.enemy_build(3).st.hook, "small enemies have no grapple")
	# ship styles: unlocked at the port by feats, never bought
	s = Rules.fresh()
	check(Rules.unlock_skins(s).is_empty(), "nothing to unlock at first")
	check(not Rules.set_skin(s, "glace") and s.skin == "classique", "a locked style can't be chosen")
	s.stats.sunk = 3
	s.stats.treasures = 1
	var got := Rules.unlock_skins(s)
	check(got.size() == 2 and s.skins.has("glace") and s.skins.has("foret"), "3 ships sunk: ice; a treasure: forest")
	check(Rules.set_skin(s, "glace") and s.skin == "glace" and s.coins == 2000, "an unlocked style is chosen for free")
	s.ship = "fregate"
	check(Rules.unlock_skins(s).size() == 1 and s.skins.has("abysses"), "sailing a frégate: the abysses")
	for sk in Rules.SKINS:
		check(Looks.C.has(sk.k), "the %s style has its look" % sk.k)


func make_game() -> Game:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.save_path = SAVE
	g.driven = true
	root.add_child(g)
	g.rng.seed = 3
	check(g != null, "the game scene loads")
	return g


func run(g: Game, secs: float) -> void:
	for i in int(secs * 60):
		g.step(1.0 / 60)


## Sends a mouse event to the screen (as a finger would, with touch emulation).
func touch(pos: Vector2, pressed: bool, motion := false) -> void:
	var ev: InputEvent
	if motion:
		ev = InputEventMouseMotion.new()
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)


## A finger with its own index, sent the way the OS does (Godot also makes up mouse events
## from the first finger, which the sticks must ignore).
func finger(i: int, pos: Vector2, pressed: bool, drag := false) -> void:
	var ev: InputEvent
	if drag:
		ev = InputEventScreenDrag.new()
		ev.index = i
	else:
		ev = InputEventScreenTouch.new()
		ev.index = i
		ev.pressed = pressed
	ev.position = pos
	root.push_input(ev, true)
	if i == 0:
		# what Godot's touch emulation adds for the first finger
		var m: InputEventMouse
		if drag:
			m = InputEventMouseMotion.new()
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			m = InputEventMouseButton.new()
			m.button_index = MOUSE_BUTTON_LEFT
			m.pressed = pressed
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.position = pos + Vector2(400, 0)
		m.global_position = m.position
		root.push_input(m, true)


func clear_sea(g: Game) -> void:
	for e in g.enemies:
		e.node.position = Vector3(-200, 0, -200) + Vector3(g.enemies.find(e) * 12, 0, 0)
		e.aggro_cd = 999


func game() -> void:
	print("game")
	var g := make_game()
	await process_frame
	clear_sea(g)
	g.step(1.0 / 60)
	check(g.P.xz().distance_to(Vector2(Rules.DOCK.x, Rules.DOCK.z)) < 0.1, "starts at the port's jetty")
	check(g.hud.action_labels().has("Entrer au port"), "the port can be entered from the jetty")

	# the joystick: appears under the thumb, its direction is the heading and its reach the speed
	var c := Vector2(360, 500)
	touch(c, true)
	await process_frame
	check(g.hud.joy_active, "a thumb on the sea shows the joystick")
	touch(c + Vector2(90, 0), true, true)
	await process_frame
	run(g, 3)
	check(absf(Rules.wrap_a(g.P.h - PI / 2)) < 0.05, "stick to the right: the ship turns east")
	check(g.throttle > 0.95 and g.P.v > 5, "full reach: full speed")
	touch(c + Vector2(30, 0), true, true)
	await process_frame
	run(g, 0.5)
	check(g.throttle > 0.1 and g.throttle < 0.35, "a short reach: slow")
	touch(c + Vector2(30, 0), false)
	await process_frame
	var thr := g.throttle
	run(g, 1)
	check(not g.hud.joy_active and is_equal_approx(g.throttle, thr), "lifting the thumb keeps the sail as it was")

	# broadside: an enemy abeam is fired at, one ball per battery volley
	g.P.node.position = Vector3(100, 0, -120)
	g.P.h = 0
	g.P.v = 0
	g.throttle = 0
	var e: Game.Boat = g.enemies[0]
	e.node.position = Vector3(112, 0, -120)
	e.h = 0
	e.v = 0
	var balls: int = g.s.balls
	g.start_combat(e, "fight")
	g.shoot_batteries(g.P, e, 0.016, g._pay_ball)
	check(g.s.balls == balls - 1 and g.balls.size() >= 1, "an enemy abeam takes a broadside")
	var hp := e.hp
	for i in 120:
		g._update_balls(1.0 / 60)
	check(e.hp < hp, "the balls hit")
	# an enemy dead astern: the chaloupe has no stern gun
	e.node.position = Vector3(100, 0, -132)
	g.P.rl = {}
	balls = g.s.balls
	check(g.shoot_batteries(g.P, e, 0.016, g._pay_ball).is_empty() and g.s.balls == balls, "no shot at a ship dead astern")

	# connected, the guns wait for the green stick: nothing fires on its own
	var isles_saved := g.isles
	g.isles = []
	e.offline = true   # it only defends: no grapple of its own in these checks
	g.P.hp = 99999     # its broadsides mustn't sink us halfway through
	e.node.position = Vector3(112, 0, -120)
	e.aggro_cd = 999
	g.P.rl = {}
	g.balls.clear()
	balls = g.s.balls
	var ehp := e.hp
	for i in 180:
		e.node.position = Vector3(g.P.pos().x + 12, 0, g.P.pos().z)
		e.v = 0
		g.step(1.0 / 60)
	check(g.s.balls == balls and g.balls.is_empty(), "connected: the ship never fires by itself")
	check(g.hud._aim.visible and not g.hud._aim.off and g.can_aim(), "the green aim stick is ready in a fight")
	# aim at the enemy (12 m to +x = right on screen) and let go
	var ac := g.hud.aim_center()
	touch(ac, true)
	await process_frame
	check(g.hud.aim_active and not g.hud.joy_active, "a thumb on the green stick aims, it doesn't steer")
	touch(ac + Vector2(Hud.AIM_R * 0.4, 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	var at := g.aim_point()
	var ray := g.aim_ray()
	check(ray.boat == e and absf(float(ray.dist) - (12 - Game.HIT_R)) < 0.3, "the red line runs until it meets the enemy")
	check(absf(at.x - (g.P.pos().x + 12)) < 0.3 and absf(at.z - g.P.pos().z) < 0.3, "the balls go for the ship the line meets")
	check(g.aim_mark.visible and absf(g._aim_line.scale.z - float(ray.dist)) < 0.3, "the red line shows on the water and stops at the enemy")
	touch(ac + Vector2(Hud.AIM_R, 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	check(g.aim_point().distance_to(at) < 0.3, "pushing the stick further doesn't change the target")
	touch(ac + Vector2(Hud.AIM_R, 0), false)
	await process_frame
	check(g.s.balls == balls - 1 and g.balls.size() >= 1 and not g.hud.aim_active, "letting go fires the battery that bears")
	var b0: Dictionary = g.balls.filter(func(b): return b.by_player)[0]   # (not the enemy's)
	check(float(b0.dur) < 0.2, "the balls are very fast: under 0.2 s for 12 m")
	var from: Vector3 = b0.from
	check(from.x - g.P.pos().x > 1.2 and absf(from.z - g.P.pos().z) < 2.5 and from.y > 0.9, "each ball leaves from a gun on the side, not from the middle of the ship")
	# the ball follows its target: move the enemy while the ball flies
	for i in 120:
		e.node.position = Vector3(g.P.pos().x + 12, 0, g.P.pos().z + 5.0)   # 5 m off the point aimed at
		g.step(1.0 / 60)
	check(e.hp < ehp, "the aimed ball goes to the target of the red line, even when it moves")
	e.node.position = Vector3(g.P.pos().x + 12, 0, g.P.pos().z)
	# a miss: aiming at empty sea on the other side
	g.P.rl = {}
	balls = g.s.balls
	ehp = e.hp
	touch(ac, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), true, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), false)
	await process_frame
	for i in 120:
		e.node.position = Vector3(g.P.pos().x + 12, 0, g.P.pos().z)
		g.step(1.0 / 60)
	check(g.s.balls == balls - 1 and is_equal_approx(e.hp, ehp), "aimed away, the balls miss")
	# nothing in the way: the red line runs on into the fog
	touch(ac, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	check(g.aim_ray().boat == null and is_equal_approx(float(g.aim_ray().dist), Game.LINE_LEN), "nothing in the way: an endless red line")
	# an island in the way: the line stops on it and the guns fire at it
	g.isles = [{"x": g.P.pos().x - 15, "z": g.P.pos().z, "r": 5.0}]
	g.step(1.0 / 60)
	ray = g.aim_ray()
	check(ray.isle and absf(float(ray.dist) - 10) < 0.5, "the red line stops on an island")
	g.P.rl = {}
	balls = g.s.balls
	touch(ac + Vector2(-Hud.AIM_R, 0), false)
	await process_frame
	check(g.s.balls == balls - 1 and g.balls.size() >= 1, "the guns fire at the island")
	check(g.on_island(g.balls[0].to) or Vector2(g.balls[0].to.x - ray.point.x, g.balls[0].to.z - ray.point.z).length() < 1.8, "the balls fall on the island's shore")
	# too far: the line meets an island beyond the guns' range
	g.isles = [{"x": g.P.pos().x - 60, "z": g.P.pos().z, "r": 5.0}]
	g.P.rl = {}
	balls = g.s.balls
	touch(ac, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), true, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), false)
	await process_frame
	check(g.s.balls == balls, "an obstacle beyond range: no shot")
	# 50 m range: an island 45 m away can be shot
	check(is_equal_approx(float(g.P.st.range), 50.0), "the guns reach 50 m")
	g.isles = [{"x": g.P.pos().x - 48, "z": g.P.pos().z, "r": 4.0}]
	touch(ac, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), true, true)
	touch(ac + Vector2(-Hud.AIM_R, 0), false)
	await process_frame
	check(g.s.balls == balls - 1, "a target 44 m away is in range")
	g.P.rl = {}
	balls = g.s.balls
	g.isles = []
	# straight astern: the chaloupe has no stern gun, but its guns now fire any way
	g.P.rl = {}
	balls = g.s.balls
	touch(ac, true)
	touch(ac + Vector2(0, -Hud.AIM_R), true, true)
	touch(ac + Vector2(0, -Hud.AIM_R), false)
	await process_frame
	check(g.s.balls == balls - 1, "the guns fire all around the ship, astern too")
	g.P.rl = {}
	balls = g.s.balls
	# let go in the middle: cancelled
	touch(ac, true)
	touch(ac + Vector2(8, 0), true, true)
	touch(ac + Vector2(8, 0), false)
	await process_frame
	check(g.s.balls == balls, "letting go in the middle cancels the shot")
	# two thumbs: one steers while the other aims
	finger(0, Vector2(200, 500), true)
	finger(1, ac, true)
	finger(0, Vector2(290, 500), false, true)
	finger(1, ac + Vector2(Hud.AIM_R, 0), false, true)
	await process_frame
	check(g.hud.joy_active and g.hud.aim_active, "two fingers: steering and aiming together")
	check(g.hud.joy_vec.x > 0.9 and g.hud.aim_vec.x > 0.9, "each stick follows its own finger")
	finger(1, ac + Vector2(Hud.AIM_R, 0), false)
	await process_frame
	check(g.hud.joy_active and not g.hud.aim_active and g.s.balls == balls - 1, "lifting the aiming finger fires, the other still steers")
	finger(0, Vector2(290, 500), false)
	await process_frame
	check(not g.hud.joy_active, "and the steering finger lifts")
	g.isles = isles_saved

	# disconnected: the ship defends itself, manoeuvring and firing alone
	g.P.rl = {}
	g.balls.clear()
	balls = g.s.balls
	g.throttle = 0
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not g.connected, "leaving the game disconnects")
	for i in 240:
		g.step(1.0 / 60)
	check(g.s.balls < balls, "disconnected: the ship fires on its own")
	check(absf(g.P.v) > 0.5, "and manoeuvres on its own")
	check(g.hud._aim.off, "the green stick is off while away")
	g._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	g.step(1.0 / 60)
	check(g.connected and not g.hud._aim.off, "back in the game: the guns are yours again")
	g.P.rl = {}
	balls = g.s.balls
	for i in 120:
		g.step(1.0 / 60)
	check(g.s.balls == balls, "and they stop firing alone")
	# the AI looks for a heading that brings its guns to bear and keeps out of ours
	# (from a fixed spot: the enemy dead astern of us, both heading +z)
	g.P.node.position = Vector3(100, 0, -120)
	g.P.h = 0
	e.node.position = Vector3(100, 0, -132)
	e.h = 0
	var r := Rules.ai_choose(e.view(), e.st, g.P.view(), g.P.st, 1.0, g.isles)
	var rel := Rules.rel_bearing(e.pos().x, e.pos().z, r[0], g.P.pos().x, g.P.pos().z)
	check(Rules.guns_in_arcs(Rules.batteries(e.st), rel) > 0 or absf(Rules.wrap_a(r[0] - e.h)) > 0.3, "the AI turns to bring a battery to bear")
	# sinking an enemy pays and replaces it later
	var coins: int = g.s.coins
	var n := g.enemies.size()
	g.hurt(e, 9999, true)
	check(e.state == "sink" and g.s.coins == coins + e.coins and g.combat.is_empty(), "a sunk enemy pays its coins and ends the fight")
	run(g, 4)
	check(g.enemies.size() == n - 1, "the wreck goes down")
	run(g, 12)
	check(g.enemies.size() == n, "a new ship comes 15 s later")

	# an attack: the prompt waits 6 s, but a connected player's ship never defends itself
	clear_sea(g)
	var a: Game.Boat = g.enemies[1]
	a.node.position = g.P.pos() + Vector3(14, 0, 0)
	g.P.v = 0
	g.throttle = 0
	g.P.hp = 9999
	a.st = a.st.duplicate()
	a.st.grapple = 0.0   # this check is about the prompt and the guns, not a boarding
	balls = g.s.balls
	g.start_combat(a, "pending")
	check(g.hud.prompt_visible(), "being attacked asks: fight back or flee")
	run(g, 6.2)
	check(not g.hud.prompt_visible() and g.combat.get("mode", "") == "fight", "no answer: the prompt goes, the fight is on")
	run(g, 6)
	check(absf(g.P.v) < 0.2 and g.s.balls == balls, "connected: the ship neither manoeuvres nor fires by itself")
	g.P.hp = g.P.max_hp
	g.on_flee()
	check(g.combat.mode == "flee" and g.auto_flee, "flee runs away")

	# being sunk: half the coins on board, the coffre is safe, back at the port
	g.s.coins = 1000
	g.s.vault = 700
	g.hurt(g.P, 9999, false)
	check(not g.alive and g.s.coins == 500 and g.s.vault == 700, "sunk: half the coins on board lost, the coffre is intact")
	run(g, 3)
	check(g.alive and g.P.pos().distance_to(Rules.DOCK) < 1 and g.P.hp == g.P.max_hp, "back at the jetty, repaired")

	# treasure
	clear_sea(g)
	var maps: int = g.s.maps
	g.use_map()
	check(g.s.maps == maps - 1 and not g.treasure.is_empty(), "a map shows where the treasure is")
	g.use_map()
	check(g.s.maps == maps - 1, "one map at a time")
	coins = g.s.coins
	var gold: int = g.treasure.gold
	g.P.node.position = g.treasure.pos
	g.step(1.0 / 60)
	check(g.treasure.is_empty() and g.s.coins == coins + gold, "sailing onto the X digs it up")

	# the port
	g.P.node.position = Rules.DOCK
	g.step(1.0 / 60)
	g.s.stats.sunk = 3
	check(g.hud.press_action("Entrer au port") and g.hud.port_open(), "entering the port opens it")
	check(g.s.skins.has("glace") and Rules.load_game(SAVE).skins.has("glace"), "back at the port with 3 ships sunk: the ice style unlocks")
	run(g, 0.5)
	check(g.P.v == 0, "the ship waits at the port")
	g.s.coins = 20000
	g.hud._tab = "bateau"
	g.hud.refresh_port()
	await process_frame
	check(g.hud.preview_hull() == "chaloupe", "the shipyard shows your ship")
	var pick := find_button(g.hud._body, "Choisir")
	check(pick != null and find_button(g.hud._body, "Verrouillé") != null, "styles: the unlocked one can be chosen, the others say how to get them")
	pick.pressed.emit()
	await process_frame
	check(g.s.skin != "classique" and g.s.skins.has(g.s.skin) and g.s.coins == 20000 and g.P.node.get_meta("skin") == g.s.skin, "the chosen style is on, for free")
	g.hud._tab = "equipage"
	g.hud.refresh_port()
	await process_frame
	var hook := find_button(g.hud._body, Rules.fmt(Rules.HOOK_COST))
	check(hook != null and not hook.disabled, "the crew tab sells the grapple")
	hook.pressed.emit()
	await process_frame
	check(g.s.hook and g.s.coins == 20000 - Rules.HOOK_COST and g.P.st.hook, "grapple bought")
	g.s.coins = 20000
	g.hud._tab = "bateau"
	g.hud.refresh_port()
	await process_frame
	g.hud._pv_idx = 3
	g.hud.refresh_port()
	await process_frame
	check(g.hud.preview_hull() == "galion", "and the hulls for sale")
	var buy := find_button(g.hud._body, "Acheter")
	check(buy != null and not buy.disabled, "the galion can be bought")
	buy.pressed.emit()
	await process_frame
	check(g.s.ship == "galion" and g.P.max_hp == 380, "bought: you sail a galion")
	check(Rules.load_game(SAVE).ship == "galion", "and it is saved")
	var sheet: Control = g.hud._port.get_node("Sheet")
	var size := sheet.size
	for t in ["coffre", "equipage", "base", "bateau"]:
		g.hud._tab = t
		g.hud.refresh_port()
		await process_frame
		await process_frame
		check(sheet.size == size, "the port keeps its size on tab " + t)
	g.hud.close_port()
	check(not g.hud.port_open(), "cast off")
	g.queue_free()
	await process_frame


## Both sticks are on screen and usable at any time at sea, outside a fight too (2026-12-25).
func always_ready() -> void:
	print("sticks always ready")
	var g := make_game()
	await process_frame
	clear_sea(g)
	g.isles = []
	g.P.node.position = Vector3(100, 0, -120)
	g.P.h = 0
	g.throttle = 0
	g.step(1.0 / 60)
	check(g.combat.is_empty() and g.hud._aim.visible and g.hud._hook.visible, "both sticks show while sailing, no enemy around")
	check(not g.hud._aim.off and g.hud._hook.off, "the guns are ready; the grapple isn't bought: faded")
	# the faded purple stick says where to get the grapple, and doesn't steer
	var hc := g.hud.hook_center()
	var said := g.hud._toasts.get_child_count()
	touch(hc, true)
	await process_frame
	check(not g.hud.hook_active and not g.hud.joy_active and g.hud._toasts.get_child_count() > said, "touching it tells where to buy one")
	touch(hc, false)
	# a shot at the empty sea
	var ac := g.hud.aim_center()
	var balls: int = g.s.balls
	await flick(ac, Vector2(-Hud.AIM_R, 0))
	check(g.s.balls == balls - 1 and not g.balls.is_empty() and g.combat.is_empty(), "the guns fire at the empty sea, no fight starts")
	run(g, 1)
	check(g.balls.is_empty(), "and the balls fall in the water")
	run(g, float(g.P.st.reload) + 0.5)
	await flick(ac, Vector2(0, -Hud.AIM_R))
	await flick(ac, Vector2(0, -Hud.AIM_R))
	check(g.s.balls <= balls - 2, "the guns reload outside a fight")
	g.s.balls = 0
	g.P.rl = {}
	var flying := g.balls.size()
	await flick(ac, Vector2(-Hud.AIM_R, 0))
	check(g.balls.size() == flying and g.s.balls == 0, "no ball left: no shot, and no crash")
	g.s.balls = 20
	run(g, 1)
	# a shot at a ship starts the fight
	var e: Game.Boat = g.enemies[0]
	e.offline = true
	e.node.position = g.P.pos() + Vector3(14, 0, 0)
	g.P.rl = {}
	g.step(1.0 / 60)
	await flick(ac, Vector2(Hud.AIM_R, 0))
	check(g.combat and g.combat.e == e and g.combat.mode == "fight", "shooting at a ship starts the fight")
	g.end_combat()
	# and so does the grapple
	g.s.hook = true
	g.s.crew = {"sabre": 2, "pistolet": 0, "fusil": 0, "grenade": 0}
	e.node.position = g.P.pos() + Vector3(8, 0, 0)
	g.step(1.0 / 60)
	check(not g.hud._hook.off, "bought: the purple stick is ready while sailing")
	await flick(hc, Vector2(reach(g, e.xz().distance_to(g.P.xz())), 0))
	run(g, 0.6)
	check(g.combat.has("board") and g.combat.e == e, "the grapple catches a ship outside a fight")
	g.queue_free()
	await process_frame


## Pushes a stick and lets go.
func flick(c: Vector2, d: Vector2) -> void:
	touch(c, true)
	touch(c + d, true, true)
	await process_frame
	touch(c + d, false)
	await process_frame


## The game is laid out for a phone held sideways, and nothing covers the sticks.
func landscape() -> void:
	print("landscape")
	check(ProjectSettings.get_setting("display/window/handheld/orientation") == DisplayServer.SCREEN_SENSOR_LANDSCAPE, "the phone app is in landscape")
	var before := root.size
	var g := make_game()
	g.s.maps = 3
	for sz in [Vector2i(1280, 720), Vector2i(2340, 1080), Vector2i(1024, 768), Vector2i(540, 1170)]:
		root.size = sz
		await process_frame
		await process_frame
		clear_sea(g)
		g.enemies[0].node.position = g.P.pos() + Vector3(15, 0, 0)
		g.enemies[0].name = "Barbe-Rousse le Terrible"
		g.step(1.0 / 60)
		await process_frame
		await process_frame
		var h := g.hud
		var view := Rect2(Vector2.ZERO, h.root.size)
		var a := stick_box(h.aim_center())
		var k := stick_box(h.hook_center())
		check(view.encloses(a) and view.encloses(k) and not a.intersects(k), "%s: both sticks whole on screen, apart" % sz)
		check(h._aim.position == h.aim_center() and h._hook.position == h.hook_center(), "%s: drawn where they are touched" % sz)
		var clear := true
		for c: Control in h._actions.get_children() + [h._hud_panel, h._gauge, h._board, h._prompt]:
			var rc := c.get_global_rect()
			if rc.intersects(a) or rc.intersects(k) or not view.encloses(rc):
				clear = false
				print("    in the way: ", c, " ", rc)
		check(h._actions.get_child_count() == 3 and clear, "%s: no panel or button over them" % sz)
		h.open_port()
		await process_frame
		await process_frame
		for t in ["coffre", "bateau", "equipage", "base"]:
			h._tab = t
			h.refresh_port()
			await process_frame
			await process_frame
			var sheet: Control = h._port.get_node("Sheet")
			check(view.encloses(sheet.get_global_rect()) and h._scroll.size.y > 300, "%s: the port fits, tab %s" % [sz, t])
		check(h._port_wide == (sz.x > sz.y), "%s: the port follows the screen's shape" % sz)
		h.close_port()
	root.size = before
	await process_frame
	await process_frame
	# a camera notch on the left, a gesture bar at the bottom
	var ins := Hud.insets(Rect2(100, 0, 2240, 1040), Vector2(2340, 1080), Vector2(1560, 720))
	check(ins.is_equal_approx(Vector4(100 / 1.5, 0, 0, 40 / 1.5)), "the phone's notch is kept clear")
	g.queue_free()
	await process_frame


func stick_box(c: Vector2) -> Rect2:
	return Rect2(c - Vector2.ONE * Hud.AIM_R, Vector2.ONE * Hud.AIM_R * 2)


## The purple grapple stick and the boarding.
func boarding() -> void:
	print("boarding")
	var g := make_game()
	await process_frame
	clear_sea(g)
	g.isles = []
	g.P.node.position = Vector3(100, 0, -120)
	g.P.h = 0
	g.throttle = 0
	var e: Game.Boat = g.enemies[0]
	e.offline = true   # it defends only: never grapples us on its own
	e.node.position = Vector3(110, 0, -120)
	e.h = 0
	e.v = 0
	g.start_combat(e, "fight")
	g.step(1.0 / 60)
	check(not g.hud._aim.off and g.hud._hook.visible and g.hud._hook.off, "no grapple bought: the purple stick shows, faded")
	g.s.hook = true
	g.step(1.0 / 60)
	check(not g.hud._hook.off and not g.hud._aim.off, "grapple bought: both sticks are ready")
	var men: Array = g.P.node.get_meta("men")
	check(men.size() == Rules.crew_count(g.s) + 1, "the whole crew and the captain stand on deck")
	var hc := g.hud.hook_center()
	touch(hc, true)
	touch(hc + Vector2(Hud.AIM_R, 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	check(g.hud.hook_active and not g.hud.aim_active and not g.hud.joy_active, "a thumb on the purple stick aims the grapple")
	check(g.hook_mark.visible and g._hook_line.material_override == Models.flat_mat(Game.HOOK_PURPLE, 0.9), "a bright purple curve runs to the ship in reach")
	var ht: Dictionary = g.hook_target()
	check(absf(float(ht.dist) - float(g.P.st.grapple)) < 0.1 and ht.boat == e, "full reach: the ring lands at the grapple's length, on the ship")
	check(g.hook_arc(g.P.pos(), ht.at, 0.5).y > 3.0 and g.hook_arc(g.P.pos(), ht.at, 1.0).y < 1.0, "the grapple flies in a curve and comes down on the ring")
	# a short push: the ring lands near the ship (direction AND distance count)
	touch(hc + Vector2(reach(g, 5.0), 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	ht = g.hook_target()
	check(absf(float(ht.dist) - 5.0) < 0.1 and ht.boat == null, "a short push: the ring lands 5 m off, short of the ship")
	check(g._hook_line.material_override == Models.flat_mat(Game.HOOK_PURPLE, 0.35), "nothing under the ring: the curve fades")
	touch(hc + Vector2(Hud.AIM_R, 0), true, true)
	await process_frame
	g.step(1.0 / 60)
	# a strong crew boards a weak one
	g.s.crew = {"sabre": 0, "pistolet": 0, "fusil": 6, "grenade": 0}
	e.fighters = Rules.fighters({"sabre": 2}, 0)
	var coins: int = g.s.coins
	touch(hc + Vector2(Hud.AIM_R, 0), false)
	await process_frame
	check(g.hooks.size() == 1, "letting go throws the grapple")
	run(g, 0.5)
	check(g.combat.has("board"), "the grapple catches: boarding")
	check(g.hud._aim.visible and g.hud._hook.visible and g.hud._aim.off and g.hud._hook.off and g.hud._board.visible, "at a boarding the sticks stay on screen, faded, and the melee shows")
	check(g.boarders.size() > 0 and g.boarders_across() == 0, "our men line up to cross the rope")
	check(g.cam_zoom < 0.9, "the camera comes in on the boarding")
	run(g, 0.9)
	var on_rope := false
	for bd in g.boarders:
		var n: Node3D = bd.n
		var a := g.P.pos()
		var b := e.pos()
		var along := (n.position - a).dot((b - a).normalized())
		if bd.t > 0 and bd.t < Game.CROSS_T and along > 0.5 and along < a.distance_to(b) - 0.5 and n.position.y > 1.0:
			on_rope = true
	check(on_rope, "a man walks across on the grapple's rope")
	var hidden := 0
	for n: Node3D in g.P.node.get_meta("men"):
		if not n.visible:
			hidden += 1
	check(hidden == g.boarders.size(), "the men who cross are no longer on our deck")
	run(g, 0.6)
	check(e.xz().distance_to(g.P.xz()) < 6.5, "the ships are pulled side by side")
	run(g, 0.4)
	var over := 0
	for bd in g.boarders:
		if (bd.n as Node3D).position.distance_to(e.pos()) < 3.0 and bd.t > Game.CROSS_T:
			over += 1
	check(over > 0 and g.boarders_across() > 0, "they fight on the other deck")
	var arm0: float = (g.boarders[0].n as Node3D).get_child(1).rotation.x
	g.step(1.0 / 60)
	g.step(1.0 / 60)
	g.step(1.0 / 60)
	check(absf((g.boarders[0].n as Node3D).get_child(1).rotation.x - arm0) > 0.02, "swinging their swords")
	var fallen := 0
	for n: Node3D in e.node.get_meta("men"):
		if absf(n.rotation.x) > 1.0:
			fallen += 1
	check(fallen > 0, "their fallen men lie on deck")
	run(g, 10)
	check(e.state == "taken" and g.combat.is_empty(), "nobody left over there: the ship is ours")
	check(g.boarders.is_empty(), "the boarders are back")
	check(g.s.coins == coins + e.coins * 2, "and its treasure counts twice")
	check(g.hud.prompt_visible() and g.s.crew.fusil == 6, "keep it or sink it? (no man lost)")
	var hk := e.hk
	check(g.hud.press_prompt("Prendre"), "keep it")
	check(g.s.ship == hk and not g.enemies.has(e) and not g.hud.prompt_visible(), "we sail the prize")

	# out of reach: the grapple falls short
	clear_sea(g)
	var f: Game.Boat = g.enemies[1]
	f.offline = true
	f.node.position = g.P.pos() + Vector3(30, 0, 0)
	g.start_combat(f, "fight")
	g.hook_cd = 0
	g.step(1.0 / 60)
	touch(hc, true)
	touch(hc + Vector2(Hud.AIM_R, 0), true, true)
	touch(hc + Vector2(Hud.AIM_R, 0), false)
	await process_frame
	run(g, 1.5)
	check(not g.combat.has("board"), "a ship out of the grapple's reach isn't caught")
	# sinking the prize instead (the grapple thrown just as far as the ship: 9 m)
	f.node.position = g.P.pos() + Vector3(9, 0, 0)
	f.fighters = Rules.fighters({}, 0)
	g.hook_cd = 0
	g.step(1.0 / 60)
	touch(hc, true)
	touch(hc + Vector2(reach(g, 9.0), 0), true, true)
	touch(hc + Vector2(reach(g, 9.0), 0), false)
	await process_frame
	run(g, 8)
	check(f.state == "taken", "a lone captain is beaten")
	check(g.hud.press_prompt("Le couler") and f.state == "sink", "or send the prize down")

	# cutting the ropes
	clear_sea(g)
	var c: Game.Boat = g.enemies[2]
	c.offline = true
	c.node.position = g.P.pos() + Vector3(8, 0, 0)
	g.start_combat(c, "fight")
	g.start_boarding(c, true)
	g.step(1.0 / 60)
	check(g.hud.press_action("Couper les cordes"), "the ropes can be cut")
	check(g.combat and not g.combat.has("board"), "boarding over, the fight goes on")

	# an attacker grapples us; with no crew we lose the ship
	g.end_combat()
	clear_sea(g)
	g.s.crew = {"sabre": 0, "pistolet": 0, "fusil": 0, "grenade": 0}
	g.s.coins = 1000
	var a: Game.Boat = g.enemies[3]
	a.offline = false
	a.fighters = Rules.fighters({"fusil": 8}, 3)
	a.node.position = g.P.pos() + Vector3(7, 0, 0)
	a.st = a.st.duplicate()
	a.st.speed = 0.0   # it stays close: the check is about its grapple, not its manoeuvre
	a.st.hook = true
	a.v = 0
	g.start_combat(a, "fight")
	for i in 60 * 30:
		g.step(1.0 / 60)
		if g.combat.has("board") or not g.alive:
			break
	check(g.combat.has("board"), "an attacker close by throws its grapple")
	for i in 60 * 30:
		g.step(1.0 / 60)
		if not g.alive:
			break
	check(not g.alive and g.s.coins == 500, "our captain falls alone: the ship is lost (half the coins)")
	g.queue_free()
	await process_frame


## The islands (bigger, with ports, landmarks and animals) and the three kinds of ships.
func fleet() -> void:
	print("islands and fleet")
	var isl := Rules.islands()
	var small := 99.0
	var kinds := {}
	for i in range(1, isl.size()):
		small = minf(small, float(isl[i].r))
		if isl[i].port != "":
			kinds[isl[i].port] = int(kinds.get(isl[i].port, 0)) + 1
	check(small >= Rules.ISLE_R[0] and isl[0].r == Rules.BASE_R, "the islands are bigger (8 m and up)")
	check(kinds.has("pirate") and kinds.has("corsaire") and kinds.has("marchand"), "pirate dens, royal ports and trading posts")
	var dr := Isles.dress(isl[1])
	check(dr.get_meta("animals").size() >= 3, "animals live on the islands")
	var crab: Node3D = null
	for n: Node3D in dr.get_meta("animals"):
		if n.get_meta("kind") == "crab":
			crab = n
	Isles.animate(dr, 0.0)
	var c0 := crab.position
	Isles.animate(dr, 1.3)
	check(crab.position.distance_to(c0) > 0.2, "a crab scuttles on the beach")
	dr.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var m := Rules.npc_build("marchand", 3, rng)
	var p := Rules.npc_build("pirate", 3, rng)
	var c := Rules.npc_build("corsaire", 3, rng)
	check(m.coins > p.coins * 2 and m.st.side == 1 and not m.st.hook, "merchants: lots of gold, one gun a side, no grapple")
	check(c.crew.keys().all(func(k): return k == "sabre" or k == "fusil") and c.st.hook and c.coins < p.coins, "corsairs: warriors only, grapple, little gold")

	var g := make_game()
	await process_frame
	var n := {}
	for e in g.enemies:
		n[e.kind] = int(n.get(e.kind, 0)) + 1
	check(n == Rules.FLEET, "the sea holds pirates, corsairs and merchants")
	var near_port := 0
	for e in g.enemies:
		for il in Rules.ports_of(g.isles, e.kind):
			if e.xz().distance_to(Rules.port_mouth(il)) < 6:
				near_port += 1
	check(near_port == g.enemies.size(), "each ship sails out of a port of its kind")
	clear_sea(g)
	g.isles = []
	g.P.node.position = Vector3(100, 0, -120)
	g.P.hp = 99999
	var cor: Game.Boat = null
	var pir: Game.Boat = null
	var mer: Game.Boat = null
	for e in g.enemies:
		if e.kind == "corsaire" and cor == null:
			cor = e
		elif e.kind == "pirate" and pir == null:
			pir = e
		elif e.kind == "marchand" and mer == null:
			mer = e
	# a corsair hunts a pirate, who fights back
	cor.node.position = Vector3(-100, 0, 100)
	pir.node.position = Vector3(-85, 0, 100)
	cor.aggro_cd = 0
	pir.hp = 9999
	pir.max_hp = 9999
	cor.hp = 9999   # neither sinks during the check (a big pirate could sink a small corsair)
	cor.max_hp = 9999
	for i in 60 * 12:
		g.step(1.0 / 60)
	check(cor.foe == pir and pir.foe == cor, "a corsair hunts a pirate; the pirate fights back")
	check(pir.hp < 9999, "the corsair's balls hit the pirate")
	var coins: int = g.s.coins
	g.hurt(pir, 99999, false, cor)
	check(pir.state == "sink" and g.s.coins == coins and g.combat.is_empty(), "a pirate sunk by a corsair pays you nothing")
	# a corsair hunts you too
	cor.foe = null
	cor.node.position = g.P.pos() + Vector3(15, 0, 0)
	cor.aggro_cd = 0
	for i in 60 * 30:
		g.step(1.0 / 60)
		if g.combat:
			break
	check(g.combat and g.combat.e == cor and g.hud.prompt_visible(), "a corsair comes for you")
	g.end_combat()
	cor.aggro_cd = 999
	cor.node.position = Vector3(-200, 0, 200)
	# a merchant never attacks; attacked, it flees
	mer.node.position = g.P.pos() + Vector3(15, 0, 0)
	mer.aggro_cd = 0
	run(g, 8)
	check(g.combat.is_empty(), "a merchant never attacks")
	mer.node.position = g.P.pos() + Vector3(12, 0, 0)
	g.start_combat(mer, "fight")
	var d0 := mer.xz().distance_to(g.P.xz())
	run(g, 5)
	check(mer.xz().distance_to(g.P.xz()) > d0 + 8, "attacked, the merchant flees")
	coins = g.s.coins
	g.hurt(mer, 99999, true)
	check(g.s.coins == coins + mer.coins and mer.coins > 900, "a sunk merchant pays its rich cargo")
	g.queue_free()
	await process_frame


## In a fight the camera comes in; the crews fire muskets and throw grenades.
func fight_view() -> void:
	print("fight view")
	var g := make_game()
	await process_frame
	clear_sea(g)
	g.isles = []
	g.P.node.position = Vector3(100, 0, -120)
	g.P.hp = 99999
	g.s.crew = {"sabre": 1, "pistolet": 2, "fusil": 2, "grenade": 2}
	g.rebuild_player()
	run(g, 1)
	check(is_equal_approx(g.cam_zoom, 1.0), "sailing: the camera stays high")
	var e: Game.Boat = g.enemies[0]
	e.offline = true
	e.hp = 99999
	e.node.position = g.P.pos() + Vector3(12, 0, 0)
	g.start_combat(e, "fight")
	for i in 60 * 6:
		e.node.position = g.P.pos() + Vector3(12, 0, 0)
		g.step(1.0 / 60)
	check(g.cam_zoom < 0.6, "attacking: the camera zooms in on the two ships")
	check(g.shot_count.balle > 3, "pistols and muskets fire across")
	check(g.shot_count.grenade > 0, "grenades are thrown")
	var flying := false
	for i in 60:
		g.step(1.0 / 60)
		for sh in g.shots:
			if sh.k == "grenade" and (sh.n as Node3D).position.y > 2.5:
				flying = true
	check(flying, "a grenade flies in an arc")
	g.end_combat()
	run(g, 4)
	check(g.cam_zoom > 0.9, "the fight over, the camera goes back up")
	g.queue_free()
	await process_frame


## How far to push the purple stick (pixels) for the grapple to land `d` metres away.
func reach(g: Game, d: float) -> float:
	var k := (d - Game.HOOK_MIN) / (float(g.P.st.grapple) - Game.HOOK_MIN)
	return Hud.AIM_R * (Hud.AIM_DEAD + clampf(k, 0, 1) * (1.0 - Hud.AIM_DEAD))


func find_button(n: Node, prefix: String) -> Button:
	for c in n.get_children():
		if c is Button and c.text.begins_with(prefix):
			return c
		var f := find_button(c, prefix)
		if f:
			return f
	return null


func _initialize() -> void:
	print("Mer des Brumes game test")
	rules()
	await game()
	await always_ready()
	await landscape()
	await boarding()
	await fleet()
	await fight_view()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	print("game test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
