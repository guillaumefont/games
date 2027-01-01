extends SceneTree
## Free training: every move of every apparatus can be asked for at any time, is done, and she is
## ready for the next one; then the real scene (menu button, tabs, buttons, drawn gestures).
##   godot --headless --path . --script tests/training_test.gd

const DT := 1.0 / 60.0

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func idle(ev: GymEvent) -> bool:
	if not ev.queue.is_empty() or not ev.get("anim").is_empty():
		return false
	if ev is VaultEvent:
		return ev.phase == "ready"
	if ev is Training.FreeBars:
		return ev.phase == "swing" and (ev as Training.FreeBars).move.is_empty()
	return ev.phase in ["walk", "play"]


func _initialize() -> void:
	var arena := Arena.new()
	root.add_child(arena)
	var g := Gymnast.new()
	root.add_child(g)
	await process_frame
	for app: String in ["vault", "bars", "floor", "beam"]:
		print(app)
		g.ground = func(x: float, z: float, py: float) -> float: return arena.ground_y(app, x, z, py)
		var ev := Training.make(app)
		var bad: PackedStringArray = []
		var finite := true
		var jump := 0.0
		var keys: Array = Training.moves(app).keys()
		# each move twice, asked at different moments
		for i in keys.size() * 2:
			var k: String = keys[i % keys.size()]
			for _w in (i * 7) % 40:
				ev.update(DT)
			ev.said.clear()
			if not ev.request(k):
				bad.append(k + " refused")
			if app == "vault":
				ev.request("run")
			var done := false
			var n := 0
			var last := Vector3.INF
			while n < 60 * 20 and not (done and idle(ev)):
				n += 1
				var before: String = ev.phase
				ev.update(DT)
				arena.update(ev, n * DT)
				g.apply(ev.pose(), DT)
				for s: Dictionary in ev.said:
					done = done or s.text == Training.moves(app)[k].name + " !"
				ev.said.clear()
				var p := g.pelvis_pos()
				finite = finite and is_finite(p.x + p.y + p.z)
				if last != Vector3.INF and before == ev.phase:
					jump = maxf(jump, p.distance_to(last))
				last = p
			if not (done and idle(ev)):
				bad.append(k + " not finished")
		check(bad.is_empty(), "every move is done and she is ready again %s" % ", ".join(bad))
		check(finite and jump < 0.5, "the body moves smoothly (max %.2f m)" % jump)
		check(ev.e_score == 10.0 and not ev.fell and not ev.is_done(), "no deduction, no fall, no end")
		for i in Training.MAX_QUEUE:
			ev.request(keys[i % keys.size()])
		check(not ev.request(keys[0]), "the waiting line is limited")

	print("timing")
	var fl := Training.make("floor")
	fl.request("salto")
	fl.update(DT)
	check(not fl.get("anim").is_empty(), "floor: she starts at once")
	var bm := Training.make("beam")
	for _i in 60:
		bm.update(DT)
	bm.request("roue")
	bm.update(DT)
	check(bm.get("anim").type == "wheel", "beam: she starts at once, where she is")
	var vt := Training.make("vault")
	for _i in 120:
		vt.update(DT)
	check(vt.phase == "ready", "vault: she waits for « Cours ! »")

	print("drawn gestures")
	var b2 := Training.make("beam")
	check(Training.key_for(b2, "D") == "sortie" and Training.key_for(b2, "shape_z") == "chat", "a gesture finds its move")
	b2.request("sortieT")
	check(Training.key_for(b2, "D") == "sortieT", "a shared gesture means the last one picked")
	check(Training.key_for(b2, "") == "", "a scribble means nothing")

	print("the real screen")
	arena.queue_free()
	g.queue_free()
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var best: String = JSON.stringify(game.save)
	game.hud.menu.training_pressed.emit()
	await process_frame
	check(game.state == "play" and game.ev.free and game.hud.train.visible and not game.hud.menu.visible, "the menu opens the training")
	for app: String in ["floor", "beam", "bars", "vault"]:
		game.hud.train.app_pressed.emit(app)
		await process_frame
		check(game.ev.kind == app and game.hud.train._grid.get_child_count() == Training.moves(app).size(), app + ": one button per move")
	game.hud.train.app_pressed.emit("floor")
	(game.hud.train._grid.get_child(2) as Button).pressed.emit()
	await process_frame
	await process_frame
	check(not (game.ev as FloorEvent).anim.is_empty(), "a button makes her move")
	game.to_menu()
	check(game.hud.menu.visible and not game.hud.train.visible, "back to the menu")
	check(JSON.stringify(game.save) == best, "the training changes no score and opens no level")
	game.begin()
	check(not game.ev.free and not game.hud.train.visible, "a normal routine is unchanged")
	print("fails: ", fails)
	quit(1 if fails > 0 else 0)
