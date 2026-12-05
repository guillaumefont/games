extends SceneTree
## The touch controls on the real game scene: touches go through the viewport like a phone's.
## Left thumb moves (sneak inside the ring, run past it), right thumb slides to aim and releases
## to act, a quick tap is the second action, a portrait tap switches at once, the context button
## holds, Restart is instant.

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
	var s := game.sim
	var hud := game.hud
	var size := hud.sz()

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
	touch(2, Vector2(1000, 450), true)
	drag(2, Vector2(1000, 330))
	await frames(3)
	check(s.agents[2].aiming and s.agents[2].aim_dir.y < -0.9, "a right slide aims the firecracker north")
	drag(2, Vector2(1004, 446))
	touch(2, Vector2(1004, 446), false)
	await frames(3)
	check(s.agents[2].ammo == ammo, "sliding back to the start cancels")
	touch(2, Vector2(1000, 450), true)
	drag(2, Vector2(1100, 450))
	touch(2, Vector2(1100, 450), false)
	await frames(3)
	check(s.agents[2].ammo == ammo - 1 and s.crackers.size() == 1, "release throws")

	# quick tap: second action (Fuse lies flat)
	touch(2, Vector2(1000, 450), true)
	await frames(3)
	touch(2, Vector2(1000, 450), false)
	await frames(2)
	check(s.agents[2].flat, "a quick tap is the second action (Fuse lies flat)")

	# Keeper: aim, switch away while aiming -> overwatch
	touch(1, hud.portrait_pos(1), true)
	touch(1, hud.portrait_pos(1), false)
	await frames(2)
	check(s.active == 1, "switch to Keeper")
	touch(2, Vector2(1000, 450), true)
	drag(2, Vector2(1000, 300))
	await frames(5)
	check(s.agents[1].aiming, "Keeper aims")
	touch(3, hud.portrait_pos(0), true)
	touch(3, hud.portrait_pos(0), false)
	await frames(2)
	check(s.active == 0 and s.agents[1].overwatch, "switching away while aiming leaves Keeper on overwatch")
	touch(2, Vector2(1000, 300), false)
	await frames(2)
	check(s.agents[1].overwatch and s.agents[0].cooldown == 0.0, "the lifted thumb doesn't fire anything for Wren")

	# context button: Wren at the cliff wall, hold to vault
	wren.pos = Vector2(5, 26.2)
	await frames(1)
	check(s.context(wren).get("kind", "") == "vault", "the context button offers Vault")
	touch(4, hud.ctx_pos(), true)
	await frames(30)
	touch(4, hud.ctx_pos(), false)
	check(wren.pos.y < 25.0, "holding it vaults the wall")

	# restart: one tap, instant
	var old := game.sim
	touch(5, hud.restart_rect().get_center(), true)
	touch(5, hud.restart_rect().get_center(), false)
	await frames(1)
	check(game.sim != old and not game.sim.started and game.sim.clock == 0.0, "Restart gives a fresh run at once")
	check(int(game.save.restarts_since_win) >= 1, "and counts toward 'restarts before first win'")

	print("controls test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
