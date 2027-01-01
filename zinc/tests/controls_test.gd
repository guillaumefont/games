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
	# every board stays cheap to draw on a phone (Stage._merge_fixed)
	for b in Boards.menu():
		game._load_board(b.id)
		var n: int = game.stage.find_children("*", "MeshInstance3D", true, false).size()
		check(n < 200, "%s is drawn in few pieces (%d, was 1,400 to 3,500)" % [b.name, n])
		await frames(1)
	game._load_board(str(game.save.board))
	await frames(1)
	var size := root.get_visible_rect().size
	check(game.hud.card_kind == "title", "the title card shows first")
	check(game.demo and game.sim.state == "play", "the table plays itself behind the title")
	check(game.sfx._tune == "valse" and game.sfx._tunes.valse.playing, "the waltz plays on the title")
	check(game.sfx._tunes.valse.stream.loop and game.sfx._tunes.valse.stream.get_length() > 20.0, "and loops")
	# press the PLAY button
	var btn: Button = _find_button(game.hud.card, "PLAY")
	check(btn != null, "the title has a Play button")
	await click(btn.get_global_rect().get_center())
	await frames(3)
	check(game.sim.state == "play" and not game.hud.menu_open(), "Play starts a game")
	check(game.sfx._tune == "swing" and game.sfx._tunes.swing.playing, "the swing plays under the game")
	await frames(90)
	check(not game.sfx._tunes.valse.playing and absf(game.sfx._tunes.swing.volume_db - game.sfx._tune_target("swing")) < 0.5, "the waltz has faded out, the swing in (%.1f dB)" % game.sfx._tunes.swing.volume_db)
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
	# the cards take each board's colours: every button and name must stand out on all of them
	for b in Boards.menu():
		game.stage._dress(b)
		var faint := []
		game.hud.show_pause()
		_faint(game.hud.card, faint)
		game.hud.show_menu({"board": b.id, "can_update": true}, "pause")
		_faint(game.hud.card, faint)
		game.hud.show_boards(Boards.menu(), 0, [], b.id)
		_faint(game.hud.card, faint)
		check(faint.is_empty(), "the cards' buttons and names can be read in %s's colours %s" % [b.name, faint])
	game.stage._dress(game.sim.table.spec)
	game.hud.show_pause()
	await frames(2)
	var res: Button = _find_button(game.hud.card, "RESUME")
	await click(res.get_global_rect().get_center())
	await frames(3)
	check(not game.paused and game.sim.t > t0, "Resume carries on")
	# the phone's back button pauses, and resumes from the pause card
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(game.paused and game.hud.card_kind == "pause", "the back button opens the pause menu")
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not game.paused, "back again resumes")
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
	check(_find_label(game.hud.card, Boards.spec(game._on_table).name.to_upper()) != null, "the menu shows the board")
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
	check(game.sfx._duck, "the music is lower under the pause")
	var ms: HSlider = _find_slider_after(game.hud.card, sl)
	check(ms != null and absf(ms.value - 0.7) < 0.01, "a Music slider, 70% by default")
	ms.value = 0.0
	await frames(1)
	check(game.sfx.music_level == 0.0 and game.sfx._tune_target("swing") <= -60.0, "the music slider at 0 silences the band")
	ms.value = 0.5
	await frames(1)
	check(absf(game.sfx.music_level - 0.5) < 0.01 and absf(float(game.save.music) - 0.5) < 0.01, "and sets its level")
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
	check(saved.left == true and absf(float(saved.volume) - 0.6) < 0.01 and absf(float(saved.music) - 0.5) < 0.01, "the options are saved")
	check(Hud.build_name("b132 pr423 abc1234") == "Build 132" and Hud.build_tag("b132 pr423 abc1234") == "PR 423 · abc1234", "build ids read well")


## The board picker: ENSEMBLE is the board played (Le Zinc and the older boards are gone since
## 2026-12-12); since 2026-12-16 CARREFOUR (board 3) is there too. The picker opens on the board
## played, Next shows another one live, and comes round again.
func board_checks(size: Vector2) -> void:
	var name: String = Boards.spec(game._on_table).name.to_upper()
	await click(_find_button(game.hud.card, "BOARD: " + name).get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "boards" and _find_label(game.hud.card, name) != null, "the title opens the board picker on the board played")
	var n := Boards.menu().size()
	if n > 1:
		await click(game.hud.card.find_child("Next", true, false).get_global_rect().get_center())
		await frames(3)
		check(_find_label(game.hud.card, name) == null and game.sim.table.spec != Boards.spec(Boards.DEFAULT),
			"Next shows another board")
		for i in n - 1:
			await click(game.hud.card.find_child("Next", true, false).get_global_rect().get_center())
			await frames(3)
	else:
		await click(game.hud.card.find_child("Next", true, false).get_global_rect().get_center())
		await frames(3)
	check(_find_label(game.hud.card, name) != null and game.sim.table.spec == Boards.spec(Boards.DEFAULT),
		"Next comes round to the board played")
	check(game.demo and game.sim.state == "play", "the bot plays the board on show")
	await click(_find_button(game.hud.card, "BACK").get_global_rect().get_center())
	await frames(3)
	check(game.hud.card_kind == "menu", "Back opens the menu")
	await click(_find_label(game.hud.card, "CHANGE").get_global_rect().get_center())
	await frames(2)
	check(game.hud.card_kind == "boards", "the menu's board opens the picker")
	await click(_find_button(game.hud.card, "PLAY THIS BOARD").get_global_rect().get_center())
	await frames(3)
	check(str(game.save.board) == Boards.DEFAULT and not game.demo and game.sim.state == "play" and not game.hud.menu_open(),
		"Play this board starts a game on it")
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://zinc.json"))
	check(saved.board == Boards.DEFAULT, "the board is saved")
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


## Adds to `out` the buttons and big labels under `n` whose words are too close to what is behind
## them (contrast under 4.5 to 1; the small red heads are accents and are left out).
func _faint(n: Node, out: Array) -> void:
	if (n is Button or n is Label) and n.text != "":
		var ink: Color = n.get_theme_color("font_color")
		var back := Stage.PAPER
		if n is Button:
			back = back.blend(n.get_theme_stylebox("normal").bg_color)
		if ink != Stage.RED and _contrast(back.blend(ink), back) < (4.5 if ink.a == 1.0 else 3.0):
			out.append(n.text)
	for ch in n.get_children():
		_faint(ch, out)


func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance() + 0.05
	var lb := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(la, lb) / minf(la, lb)


## The next slider after `first` in the tree.
func _find_slider_after(n: Node, first: HSlider) -> HSlider:
	var all: Array[HSlider] = []
	_sliders(n, all)
	var i := all.find(first)
	return all[i + 1] if i >= 0 and i + 1 < all.size() else null


func _sliders(n: Node, out: Array[HSlider]) -> void:
	if n is HSlider:
		out.append(n)
	for ch in n.get_children():
		_sliders(ch, out)


func _find_button(n: Node, text: String) -> Button:
	if n is Button and n.text == text:
		return n
	for ch in n.get_children():
		var b := _find_button(ch, text)
		if b != null:
			return b
	return null
