extends SceneTree
## Fake touches on the real scene: the title's Play button, flippers on each half, the
## plunger held on the right half, a slide up to nudge, pause and resume, keys.

var fails := 0
var game: Node
var step := 0


func check(cond: bool, what: String) -> void:
	printerr("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	root.push_input(e, true)


## Buttons: on phones a tap reaches them as an emulated mouse click.
func click(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = down
		root.push_input(e, true)
		await frames(1)


func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	root.push_input(e, true)


func frames(n: int) -> void:
	for k in n:
		await physics_frame


func _initialize() -> void:
	DirAccess.remove_absolute("user://zinc.json")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run.call_deferred()
	create_timer(90.0).timeout.connect(func():
		printerr("  FAIL timed out")
		quit(1))


func run() -> void:
	await frames(5)
	var size := root.get_visible_rect().size
	check(game.hud.card_kind == "title", "the title card shows first")
	check(game.demo and game.sim.state == "play", "the table plays itself behind the title")
	# press the PLAY button
	var btn: Button = _find_button(game.hud.card, "PLAY")
	check(btn != null, "the title has a Play button")
	await click(btn.get_global_rect().get_center())
	await frames(3)
	check(game.sim.state == "play" and not game.hud.menu_open(), "Play starts a game")
	check(game.sim.ball_on_plunger() != null, "the ball waits on the plunger")
	# hold the right half: the plunger pulls, release fires
	var right := Vector2(size.x * 0.8, size.y * 0.8)
	var left := Vector2(size.x * 0.2, size.y * 0.8)
	touch(1, right, true)
	await frames(30)
	check(game.pull > 0.4, "holding the right half pulls the plunger (%.2f)" % game.pull)
	check(not game.sim.flippers[1].held, "while the ball waits, the right half is the plunger, not the flipper")
	touch(1, right, false)
	await frames(10)
	check(game.sim.ball_on_plunger() == null and game.sim.balls[0].p.y > 20.0, "releasing launches the ball")
	# flippers
	touch(2, left, true)
	await frames(4)
	check(game.sim.flippers[0].held and not game.sim.flippers[1].held, "the left half lifts the left flipper")
	touch(3, right, true)
	await frames(4)
	check(game.sim.flippers[0].held and game.sim.flippers[1].held, "both halves at once lift both flippers")
	touch(2, left, false)
	touch(3, right, false)
	await frames(4)
	check(not game.sim.flippers[0].held and not game.sim.flippers[1].held, "letting go drops them")
	# slide up to nudge
	var nudged := false
	touch(4, left, true)
	await frames(1)
	drag(4, left + Vector2(0, -100))
	for k in 3:
		await frames(1)
		for e in game.sim.events:
			if e[0] == "nudge":
				nudged = true
	touch(4, left, false)
	check(nudged, "a quick slide up nudges the table")
	# pause
	var pr: Rect2 = game.backglass.pause_rect()
	var pp: Vector2 = game.backglass.global_position + pr.get_center()
	touch(5, pp, true)
	await frames(1)
	touch(5, pp, false)
	await frames(2)
	check(game.paused and game.hud.card_kind == "pause", "the pause button pauses")
	check(not game.sim.flippers[1].held, "the pause touch does not flip")
	var t0: float = game.sim.t
	await frames(5)
	check(game.sim.t == t0, "nothing moves while paused")
	check(_find_button(game.hud.card, "BALL SPEED: NORMAL") == null, "no ball speed setting: the pace is part of the table")
	var res: Button = _find_button(game.hud.card, "RESUME")
	await click(res.get_global_rect().get_center())
	await frames(3)
	check(not game.paused and game.sim.t > t0, "Resume carries on")
	# keys
	var k := InputEventKey.new()
	k.physical_keycode = KEY_LEFT
	k.pressed = true
	root.push_input(k, true)
	await frames(3)
	check(game.sim.flippers[0].held, "the left arrow key flips")
	k = k.duplicate()
	k.pressed = false
	root.push_input(k, true)
	await frames(2)
	await menu_checks(size)
	print("FAILED %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)


## The menu: from the pause card and the title, the board, options that stick, the build, BACK.
func menu_checks(size: Vector2) -> void:
	game._pause()
	await frames(2)
	var m: Button = _find_button(game.hud.card, "MENU")
	check(m != null, "the pause card has a Menu button")
	await click(m.get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "menu" and game.paused, "Menu opens over the paused game")
	check(_find_label(game.hud.card, "LE ZINC") != null, "the menu shows the board")
	check(_find_label(game.hud.card, "Dev build") != null, "the menu shows the build")
	check(_find_button(game.hud.card, "CHECK FOR UPDATES") != null, "the menu offers an update check")
	check(_find_button(game.hud.card, "BALL SPEED: NORMAL") == null and _find_label(game.hud.card, "Ball speed") == null, "no ball speed option in the menu either")
	var sl := _find_slider(game.hud.card)
	sl.value = 0.0
	await frames(1)
	check(game.sfx.muted and float(game.save.volume) == 0.0, "the sound slider at 0 mutes")
	sl.value = 0.6
	await frames(1)
	check(not game.sfx.muted and absf(float(game.save.volume) - 0.6) < 0.01, "and sets the volume")
	await click(_find_button(game.hud.card, "LEFT").get_global_rect().get_center())
	await frames(2)
	check(game.save.left and game.hud.card_kind == "menu", "Plunger hand: left")
	await click(_find_button(game.hud.card, "CHECK FOR UPDATES").get_global_rect().get_center())
	await frames(2)
	check(game.hud.update_note.visible and game.hud.update_note.text.contains("no update source"), "the update check says why it can't run in a dev build")
	check(game._found.is_empty() and _find_button(game.hud.card, "CHECK FOR UPDATES") != null, "a check installs nothing by itself")
	game._found = {"build": 999, "shell": "other", "_base": "https://example.invalid/"}
	game._show_menu()
	await frames(2)
	check(_find_button(game.hud.card, "UPDATE TO BUILD 999") != null, "a newer build found turns the button into Update to build n")
	game._found = {}
	game._show_menu()
	await frames(2)
	var h0: float = game.hud.card.size.y
	game._note("Can't reach the update server. Check the connection and try again, a long line that wraps.")
	await frames(2)
	game._note("Up to date.")
	await frames(2)
	check(absf(game.hud.card.size.y - game.hud.card.get_combined_minimum_size().y) < 1.0 and game.hud.card.size.y <= h0 + 30.0,
		"the menu shrinks back when its update note gets shorter (%.0f, was %.0f)" % [game.hud.card.size.y, h0])
	await click(_find_button(game.hud.card, "BACK").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "pause", "Back returns to the pause card")
	await click(_find_button(game.hud.card, "END GAME").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "title", "End game shows the title")
	await click(_find_button(game.hud.card, "MENU").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "menu", "the title has the menu too")
	await click(_find_button(game.hud.card, "BACK").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "title", "Back returns to the title")
	await board_checks(size)
	# left-handed: the left half launches, the right half flips
	game._play()
	await frames(3)
	var left := Vector2(size.x * 0.2, size.y * 0.8)
	touch(7, left, true)
	await frames(30)
	check(game.pull > 0.4 and not game.sim.flippers[0].held, "left-handed: holding the left half pulls the plunger")
	touch(7, left, false)
	await frames(10)
	check(game.sim.ball_on_plunger() == null, "and letting go launches")
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://zinc.json"))
	check(saved.left == true and absf(float(saved.volume) - 0.6) < 0.01, "the options are saved")
	check(Hud.build_name("b132 pr423 abc1234") == "Build 132" and Hud.build_tag("b132 pr423 abc1234") == "PR 423 · abc1234", "build ids read well")


## The board picker: the table shows each board live as you step through them; only PLAY keeps it.
func board_checks(size: Vector2) -> void:
	var zinc_stage = game.stage
	await click(_find_button(game.hud.card, "BOARD: LE ZINC").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "boards" and _find_label(game.hud.card, "LE ZINC") != null, "the title opens the board picker on the board played")
	await click(game.hud.card.find_child("Next", true, false).get_global_rect().get_center())
	await frames(3)
	var second: Dictionary = Boards.menu()[1]
	check(_find_label(game.hud.card, second.name) != null, "Next shows the next board's name")
	check(game.sim.table.spec == Boards.spec(second.id) and game.stage != zinc_stage and is_instance_valid(game.stage),
		"and builds that board on the table")
	check(game.demo and game.sim.state == "play", "the bot plays the board on show")
	check(str(game.save.board) == "zinc", "stepping through boards doesn't change the board played")
	await frames(30)
	check(game.sim.balls.size() > 0, "the preview runs")
	# a swipe right goes back
	touch(3, Vector2(size.x * 0.2, size.y * 0.35), true)
	await frames(1)
	var drag := InputEventScreenTouch.new()
	drag.index = 3
	drag.position = Vector2(size.x * 0.75, size.y * 0.36)
	drag.pressed = false
	root.push_input(drag, true)
	await frames(3)
	check(game.sim.table.spec.is_empty() and _find_label(game.hud.card, "LE ZINC") != null, "a swipe across the table steps back")
	await click(game.hud.card.find_child("Prev", true, false).get_global_rect().get_center())
	await frames(3)
	var last: Dictionary = Boards.menu()[-1]
	check(_find_label(game.hud.card, last.name) != null, "Prev wraps round to the last board")
	await click(_find_button(game.hud.card, "BACK").get_global_rect().get_center())
	await frames(3)
	check(game.hud.card_kind == "menu" and game.sim.table.spec.is_empty(), "Back puts the board played back and opens the menu")
	await click(_find_label(game.hud.card, "CHANGE").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "boards", "the menu's board opens the picker")
	await click(game.hud.card.find_child("Next", true, false).get_global_rect().get_center())
	await frames(3)
	await click(_find_button(game.hud.card, "PLAY THIS BOARD").get_global_rect().get_center())
	await frames(3)
	check(str(game.save.board) == second.id and not game.demo and game.sim.state == "play" and not game.hud.menu_open(),
		"Play this board keeps it and starts a game on it")
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://zinc.json"))
	check(saved.board == second.id, "the board is saved")
	# back to Le Zinc, from the pause card (which ends the game)
	game._pause()
	await frames(2)
	await click(_find_button(game.hud.card, "MENU").get_global_rect().get_center())
	await frames(2)
	await click(_find_label(game.hud.card, "CHANGE").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "boards" and not game.paused and game.demo, "the picker from the pause card ends the game")
	await click(game.hud.card.find_child("Prev", true, false).get_global_rect().get_center())
	await frames(3)
	await click(_find_button(game.hud.card, "PLAY THIS BOARD").get_global_rect().get_center())
	await frames(3)
	check(str(game.save.board) == "zinc" and game.sim.table.spec.is_empty(), "and Le Zinc can be picked again")
	game._quit_game()
	await frames(2)


func _find_label(n: Node, text: String) -> Label:
	if n is Label and n.text == text:
		return n
	for ch in n.get_children():
		var l := _find_label(ch, text)
		if l != null:
			return l
	return null


func _find_slider(n: Node) -> HSlider:
	if n is HSlider:
		return n
	for ch in n.get_children():
		var l := _find_slider(ch)
		if l != null:
			return l
	return null


func _find_button(n: Node, text: String) -> Button:
	if n is Button and n.text == text:
		return n
	for ch in n.get_children():
		var b := _find_button(ch, text)
		if b != null:
			return b
	return null
