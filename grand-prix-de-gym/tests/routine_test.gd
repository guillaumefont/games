extends SceneTree
## Routines put together by the player: any moves in any order can be performed in full; what is
## open in competition, the saves; then the real screen (menu, picking, moving, performing, result).
##   godot --headless --path . --fixed-fps 60 --script tests/routine_test.gd

const DT := 1.0 / 60.0
const APPS := ["vault", "bars", "floor", "beam"]

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


## Every move drawn in advance, or on its beat when there was no time.
func step(ev: GymEvent) -> void:
	if ev is VaultEvent and ev.phase in ["ready", "run"]:
		ev.tap(400.0)
	var cd := ev.current()
	if not cd.is_empty() and not ev.armed and ((ev.can_arm() and not ev.timing_ok()) or ev.perfect_now()):
		ev.input(cd.dir)


func perform(ev: GymEvent) -> void:
	var n := 0
	while not ev.is_done() and n < 60 * 90:
		n += 1
		step(ev)
		ev.update(DT)


func _initialize() -> void:
	seed(7)
	print("any moves in any order")
	for app: String in APPS:
		var figs := Routine.moves(app).filter(func(k: String) -> bool: return not (Routine.has_dismount(app) and Routine.is_dismount(k)))
		var ends := Routine.moves(app).filter(func(k: String) -> bool: return Routine.has_dismount(app) and Routine.is_dismount(k))
		var lists: Array = []
		for k: String in figs:             # one alone, then the same one everywhere
			lists.append([k])
			var all: Array = []
			all.resize(Routine.slots(app, Routine.TRAINING))
			all.fill(k)
			lists.append(all)
		for _i in 40:
			var l: Array = []
			for _j in randi_range(1, Routine.slots(app, Routine.TRAINING)):
				l.append(figs.pick_random())
			lists.append(l)
		var bad: PackedStringArray = []
		var out := 0.0
		for i in lists.size():
			var l: Array = lists[i]
			if not ends.is_empty():
				l.append(ends[i % ends.size()])
			var ev := Game.make_event(app, clampi(l.size() - 1, 0, 9), i % 4, l)
			for c: Dictionary in ev.cards:
				if c.has("to"):
					out = maxf(out, maxf(maxf(absf(c.at.x), absf(c.at.y)), maxf(absf(c.to.x), absf(c.to.y))))
			perform(ev)
			if not ev.is_done() or ev.fell or absf(ev.d_score - Rules.routine_d(app, l)) > 0.001 or ev.e_score < 9.99:
				bad.append("%s (D %.1f / %.1f, E %.1f)" % [l, ev.d_score, ev.best_d, ev.e_score])
		check(bad.is_empty(), "%s: %d routines done in full %s" % [app, lists.size(), " ".join(bad.slice(0, 4))])
		if app == "floor":
			check(out < FloorEvent.HALF * Gymnast.SF, "floor: always on the square (at most %.2f m)" % out)

	print("competition")
	for app: String in APPS:
		var ok := true
		for lv in 10:
			var s := Routine.suggested(app, lv)
			ok = ok and Routine.clean(app, s, lv) == s
		check(ok, app + ": the level's own routine can always be picked")
	check(Routine.is_open("floor", "salto", 0) and not Routine.is_open("floor", "double", 0), "a move opens with the first level that has it")
	check(Routine.is_open("floor", "double", Routine.TRAINING), "all of them are open in training")
	check(Routine.clean("bars", ["sortieV", "nope", "tour", 3], Routine.TRAINING) == ["tour", "sortieV"], "a broken save gives a routine that works")
	check(Routine.clean("beam", null, 0) == ["sortie"] and not Routine.ready("beam", ["sortie"]), "a dismount alone is not a routine")

	print("the real screen")
	var path := Game.SAVE_PATH
	for p: String in [path, path + ".tmp", path + ".bak"]:
		DirAccess.remove_absolute(p)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var cp := game.hud.compose
	game.hud.menu.training_pressed.emit()
	await process_frame
	check(game.state == "compose" and cp.visible and not game.hud.menu.visible, "the menu opens the training")
	cp.app_pressed.emit("beam")
	await process_frame
	check(cp.app == "beam" and cp._grid.get_child_count() == 11, "a tab changes the apparatus, one button per move")
	cp._reset.pressed.emit()
	check(cp._go.disabled and cp.keys == ["sortie"], "nothing picked: she can't start")
	for k: String in ["roue", "chat", "saut", "sortieT"]:
		cp.add(k)
	check(cp.keys == ["roue", "chat", "saut", "sortieT"] and not cp._go.disabled, "moves go in the order they are tapped, the dismount last")
	await process_frame
	await process_frame
	# a real finger: drag the third card to the first place, then tap the second one
	drag(cp.strip, 2, 0)
	check(cp.keys == ["saut", "roue", "chat", "sortieT"], "a card can be dragged to another place %s" % [cp.keys])
	drag(cp.strip, 1, 1)
	check(cp.keys == ["saut", "chat", "sortieT"], "a tap takes it out %s" % [cp.keys])
	drag(cp.strip, 8, 0)
	check(cp.keys == ["saut", "chat", "sortieT"], "the dismount stays at the end")
	for _i in 12:
		cp.add("saut")
	check(cp.figures() == 8, "no more than the places")
	for _i in 6:
		cp.remove(7 - _i)
	check(Rules.load_game(path).routines.libre_beam.keys == ["saut", "chat", "sortieT"], "the routine is kept")
	game.hud.compose._go.pressed.emit()
	game.music.set_enabled(false)
	check(game.state == "play" and game.ev.cards.size() == 3 and game.ev.cards[1].key == "chat", "she performs that routine")
	await finish(game)
	check(game.state == "result" and absf(game.ev.d_score - game.ev.best_d) < 0.001, "to the end, and gets a result")
	check(game.save.best.beam.is_empty() and int(game.save.unlocked.beam) == 1, "training saves no score and opens no level")
	game.hud.again_pressed.emit()
	check(game.state == "play" and game.ev.cards[1].key == "chat", "again: the same routine")
	for _i in 10:
		await process_frame
	check(game.gymnast.sole_y() > Gymnast.y3(BeamEvent.BEAM_Y) - 0.05, "standing on the beam, not on the mat under it (%.2f m)" % game.gymnast.sole_y())
	await finish(game)
	game.hud.compose_pressed.emit()
	check(game.state == "compose" and cp.lv == Routine.TRAINING and cp.keys.size() == 3, "or change it")

	game.to_menu()
	game.app = "floor"
	game.level = 0
	game.hud.menu.start_pressed.emit()
	check(game.state == "compose" and cp.lv == 0 and cp.keys == Rules.FLOOR_LEVELS[0], "competition starts from the level's routine")
	cp.add("double")
	check(cp.keys == Rules.FLOOR_LEVELS[0], "a move of a higher level is closed")
	cp.remove(1)
	check(cp._hint.text.contains("Objectif : 11,2") and not cp._hint.text.contains("Trop facile"), "the target is shown")
	cp.add("salto")
	cp.add("salto")
	cp.add("salto")
	check(cp.keys.size() == 3, "one place more than the level's routine")
	cp._go.pressed.emit()
	await finish(game)
	check(absf(game.ev.d_score - 4.4) < 0.001 and int(game.save.unlocked.floor) == 2 and float(game.save.best.floor[0]) > 14.0, "a harder routine scores more and opens the next level (D %.1f)" % game.ev.d_score)
	game.hud.next_pressed.emit()
	check(game.state == "compose" and cp.lv == 1 and cp.keys == Rules.FLOOR_LEVELS[1], "the next level starts with its own routine")
	cp.open("floor", 8, ["rondade"])
	check(cp._hint.text.contains("Trop facile"), "a routine too easy for the target: she is told")
	game.to_menu()
	check(game.hud.menu.visible and not cp.visible and game.routine.is_empty(), "back to the menu")
	for p: String in [path, path + ".tmp", path + ".bak"]:
		DirAccess.remove_absolute(p)
	print("fails: ", fails)
	quit(1 if fails > 0 else 0)


func finish(game: Game) -> void:
	var n := 0
	while game.state == "play" and n < 60 * 60:
		n += 1
		step(game.ev)
		await process_frame


func drag(s: ComposePanel.Strip, from: int, to: int) -> void:
	var at := func(i: int) -> Vector2: return Vector2(s.place_x(i) + s.card_w() / 2.0, 40)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at.call(from)
	s._gui_input(e)
	if from != to:
		for i in 9:
			var m := InputEventMouseMotion.new()
			m.position = (at.call(from) as Vector2).lerp(at.call(to), i / 8.0)
			s._gui_input(m)
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.position = at.call(to)
	s._gui_input(u)
