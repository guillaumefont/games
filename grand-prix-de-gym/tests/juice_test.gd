extends SceneTree
## Juice: slow motion on the beautiful moves (never while the floor follows the music), the crowd's
## reactions, and that none of it changes the score. Plays the real game (scenes/main.tscn).
##   godot --headless --path . --fixed-fps 60 --script tests/juice_test.gd

var fails := 0
var game: Game


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


## Plays one routine with every move done by the "drawn in advance" way, so it is always on time.
func play(app: String, level: int, miss := false) -> Dictionary:
	game.app = app
	game.level = level
	game.begin()
	# the music plays in real time but --fixed-fps frames don't: following it could hold the routine
	# back until the frame limit, so the routine keeps its own beat here
	game.music.set_enabled(false)
	var ev := game.ev
	var r := {"slow": 0.0, "slow_due": 0, "hype": 0.0, "streak": 0, "confetti": false, "e": 0.0, "d": 0.0, "ev": ev, "zoom": 0.0}
	var n := 0
	while game.state == "play" and n < 60 * 60:
		n += 1
		var cd := ev.current()
		if not miss and not cd.is_empty():
			if ev is VaultEvent and ev.phase in ["ready", "run"]:
				ev.tap(400.0)
			if not ev.armed:
				if ev.can_arm() and not ev.timing_ok():
					ev.input(cd.dir)
				elif ev.perfect_now():
					ev.input(cd.dir)
		await process_frame
		if game.juice.speed() < 1.0:
			r.slow += 1.0 / 60.0
			if ev.musical() and not ev.current().is_empty():
				r.slow_due += 1
		r.hype = maxf(r.hype, game.juice.hype)
		r.zoom = maxf(r.zoom, game.juice.zoom)
		r.streak = maxi(r.streak, game.juice.streak)
		r.confetti = r.confetti or game.juice._confetti.emitting
	r.e = ev.e_score
	r.d = ev.d_score
	return r


func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game.save.diff = 1
	game.save.unlocked = {"vault": 10, "bars": 10, "floor": 10, "beam": 10}

	print("hall sounds")
	var n := 0
	while not game.juice.sounds.ready_all and n < 600:
		n += 1
		await process_frame
	check(game.juice.sounds.ready_all, "all made after %d frames" % n)
	for k: String in game.juice.sounds.players:
		var data: PackedByteArray = game.juice.sounds.players[k].stream.data
		var top := 0
		var sum := 0.0
		for i in range(0, data.size(), 2):
			var s := data.decode_s16(i)
			top = maxi(top, absi(s))
			sum += float(s) * s
		check(top > 3000 and top < 32000, "%s: heard, not clipped (peak %.2f, rms %.3f)" % [k, top / 32768.0, sqrt(sum / (data.size() / 2)) / 32768.0])

	for app: String in ["vault", "bars", "floor", "beam"]:
		print(app, ", played well")
		var r := await play(app, 9)
		if app == "vault":
			check(r.slow == 0.0, "no slow motion: everything up to the landing is on the beat")
		else:
			check(r.slow > 0.1, "slow motion on the last move (%.2f s in all)" % r.slow)
		check(r.slow_due == 0, "never while there are moves left on the beat")
		check(r.hype > 0.9 and r.streak >= 5 and r.zoom > 0.3, "the crowd is up (streak %d, zoom %.2f)" % [r.streak, r.zoom])
		check(absf(r.d - r.ev.best_d) < 0.001, "full difficulty (D %.2f, E %.2f)" % [r.d, r.e])
		if r.e > 9.999:
			check(r.confetti, "confetti for a routine without a fault")

	print("bars, nothing done")
	var b := await play("bars", 0, true)
	check(b.ev.fell and b.slow == 0.0 and b.streak == 0, "a fall: no slow motion, no streak")
	check(not b.confetti, "and no confetti")

	print("free training")
	for a: Array in [["vault", "double"], ["bars", "sortie"], ["floor", "double"], ["beam", "sortie"]]:
		game.begin_training(a[0])
		game.ev.request(a[1])
		if a[0] == "vault":
			game.ev.request("run")
		var slow := 0
		var up := 0.0
		for _i in 60 * 14:
			await process_frame
			slow += 1 if game.juice.speed() < 1.0 else 0
			up = maxf(up, game.juice.hype)
			if slow > 0 and game.ev.air_k() < 0.0 and game.ev.phase != "flight":
				break
		check(slow > 5 and slow < 60 and up > 0.5, "%s: %s in slow motion (%d frames), the crowd is up" % [a[0], a[1], slow])
	check(game.camera.v_offset < -0.2 or game.get_viewport().get_visible_rect().size.x > 720.0, "the camera keeps the training's framing")

	print("back to the menu")
	game.to_menu()
	await process_frame
	check(game.juice.ev == null and game.camera.v_offset == 0.0, "nothing left over")
	print("FAILED: %d" % fails if fails > 0 else "all good")
	quit(1 if fails > 0 else 0)
