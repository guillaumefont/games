extends SceneTree
## The touch controls on the real game scene: touches go through the viewport like a phone's.
## Left thumb moves (sneak inside the ring, run past it), right thumb slides to aim and releases
## to act (from the action button or anywhere on the right half), the second button taps, a
## portrait tap switches at once, the use button holds, Restart is instant. A new player starts
## in Training 1 with Wren alone; the mission list and "Next" move between missions.

var game: Game
var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	root.push_input(e, true)


func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	root.push_input(e, true)


func frames(n: int) -> void:
	for k in n:
		await physics_frame


func _initialize() -> void:
	print("Quiet Hands controls test")
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await frames(5)
	var hud := game.hud
	# a new player (no save) starts with the first training: Wren alone
	if (game.save.done as Array).is_empty():
		check(game.sim.mission.id == "wren", "a new player starts in Training 1")
	check(game.sim.mission.squad.size() >= 1, "the mission has a squad")
	# the mission list: tap the raid's card
	touch(0, hud.menu_rect().get_center(), true)
	touch(0, hud.menu_rect().get_center(), false)
	await frames(1)
	check(hud.menu, "Missions opens the mission list")
	touch(0, hud.card_rect(3).get_center(), true)
	touch(0, hud.card_rect(3).get_center(), false)
	await frames(2)
	check(not hud.menu and game.sim.mission.id == "raid" and game.sim.agents.filter(func(a): return a.in_play()).size() == 3, "tapping a card starts that mission (the raid, three in play)")
	var s := game.sim

	# left thumb: a stick where it lands; inside the ring = sneak (silent)
	var wren := s.agents[0]
	var p0 := wren.pos
	touch(0, Vector2(300, 500), true)
	drag(0, Vector2(300, 450))   # 50 px of 130: inside the sneak ring
	await frames(60)
	check(s.started, "the first touch starts the clock")
	check(wren.pos.y < p0.y - 1.0 and wren.pos.y > p0.y - 2.4, "a short slide sneaks north (%.2f m in 1 s)" % (p0.y - wren.pos.y))
	check(not wren.running, "inside the ring is silent")
	drag(0, Vector2(300, 380))   # past the ring
	await frames(2)
	check(wren.running, "past the ring runs")
	touch(0, Vector2(300, 380), false)
	var p1 := wren.pos
	await frames(10)
	check(wren.pos == p1, "lift = stop")

	# portrait tap: switch now
	touch(1, hud.portrait_pos(2), true)
	touch(1, hud.portrait_pos(2), false)
	await frames(1)
	check(s.active == 2, "tapping Fuse's portrait switches to her at once")
	var t_switch := s.clock
	touch(0, Vector2(300, 500), true)
	drag(0, Vector2(360, 500))
	await frames(3)
	check(s.agents[2].moving, "the left thumb drives Fuse right away")
	touch(0, Vector2(360, 500), false)

	# right thumb: slide to aim, release to throw; slide back to cancel
	var ammo := s.agents[2].ammo
	touch(2, Vector2(900, 330), true)
	drag(2, Vector2(900, 210))
	await frames(3)
	check(s.agents[2].aiming and s.agents[2].aim_dir.y < -0.9, "a right slide aims the firecracker north")
	drag(2, Vector2(904, 326))
	touch(2, Vector2(904, 326), false)
	await frames(3)
	check(s.agents[2].ammo == ammo, "sliding back to the start cancels")
	touch(2, Vector2(900, 330), true)
	drag(2, Vector2(1000, 330))
	touch(2, Vector2(1000, 330), false)
	await frames(3)
	check(s.agents[2].ammo == ammo - 1 and s.crackers.size() == 1, "release throws")

	# the action button: hold it, slide, let go
	var ap := hud.action_pos()
	touch(2, ap, true)
	drag(2, ap + Vector2(-200, -40))
	await frames(3)
	check(s.agents[2].aiming and s.agents[2].aim_dir.x < -0.9, "holding THROW and sliding left aims left")
	touch(2, ap + Vector2(-200, -40), false)
	await frames(3)
	check(s.agents[2].ammo == ammo - 2, "letting go throws")
	# a quick tap on it throws straight ahead
	touch(2, ap, true)
	touch(2, ap, false)
	await frames(3)
	check(s.agents[2].ammo == ammo - 3, "a quick tap on THROW throws ahead")

	# the lie-down button (everyone): Fuse lies flat
	touch(2, hud.prone_pos(), true)
	touch(2, hud.prone_pos(), false)
	await frames(2)
	check(s.agents[2].flat, "the lie-down button lays Fuse down")

	# Keeper: aim, switch away while aiming -> overwatch
	touch(1, hud.portrait_pos(1), true)
	touch(1, hud.portrait_pos(1), false)
	await frames(2)
	check(s.active == 1, "switch to Keeper")
	touch(2, Vector2(900, 330), true)
	drag(2, Vector2(900, 180))
	await frames(5)
	check(s.agents[1].aiming, "Keeper aims")
	touch(3, hud.portrait_pos(0), true)
	touch(3, hud.portrait_pos(0), false)
	await frames(2)
	check(s.active == 0 and s.agents[1].overwatch, "switching away while aiming leaves Keeper on overwatch")
	touch(2, Vector2(900, 180), false)
	await frames(2)
	check(s.agents[1].overwatch and s.agents[0].cooldown == 0.0, "the lifted thumb doesn't fire anything for Wren")

	# context button: Wren at the cliff wall, hold to vault
	wren.pos = Vector2(5, 26.2)
	await frames(1)
	check(s.context(wren).get("kind", "") == "vault", "the use button offers Vault")
	touch(4, hud.use_pos(), true)
	await frames(30)
	touch(4, hud.use_pos(), false)
	check(wren.pos.y < 25.0, "holding it vaults the wall")

	# touching the world: a finger on a guard sends Wren after him
	var gd: Sim.Guard = null
	for g in s.guards:
		if g.state != Sim.DEAD and (gd == null or g.pos.distance_to(wren.pos) < gd.pos.distance_to(wren.pos)):
			gd = g
	var gsp = game.screen_pos(gd.pos, 1.0)
	if gsp != null and Rect2(Vector2.ZERO, hud.sz()).has_point(gsp):
		touch(7, gsp, true)
		touch(7, gsp, false)
		await frames(2)
		check((wren.go_kind == "knife" and int(wren.go_target) == gd.idx) or wren.cooldown > 0.0, "a tap on a guard on screen sends Wren after him (he's in reach: strikes at once)")
		s.act("cancel")
		s.move = Vector2(0.3, 0)
		await frames(2)
		s.move = Vector2.ZERO
		check(wren.go_kind == "", "and the stick takes over again")
	else:
		check(false, "a guard is on screen to touch")

	# restart: one tap, instant
	var old := game.sim
	touch(5, hud.restart_rect().get_center(), true)
	touch(5, hud.restart_rect().get_center(), false)
	await frames(1)
	check(game.sim != old and not game.sim.started and game.sim.clock == 0.0, "Restart gives a fresh run at once")
	check(int(game.save.restarts_since_win) >= 1, "and counts toward 'restarts before first win'")


	# a won training offers Next, which starts the following one
	game.play("wren")
	await frames(1)
	game.sim.result = "won"
	game.sim.started = true
	await frames(40)
	var r: Array = hud.end_rects()
	touch(6, r[1].get_center(), true)
	touch(6, r[1].get_center(), false)
	await frames(2)
	check(game.sim.mission.id == "keeper" and game.sim.agents.filter(func(a): return a.in_play()).size() == 1, "Next after Training 1 starts Training 2 (Keeper alone)")
	check(hud.coach_step() == 0, "with its coach at step 1")

	print("controls test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
