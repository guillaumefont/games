extends SceneTree
## Fake touches on the real scene: tap a piste on the map and SKI THERE, progressive
## steering (the finger's distance from the middle), two fingers (the newest wins), let go,
## the start gate starting the challenge, the pause button, resume, Esc, the lift, the map. Headless Godot needs `root.push_input(e, true)`.

var fails := 0
var game: Node


func check(cond: bool, what: String) -> void:
	printerr("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for k in n:
		await process_frame


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	root.push_input(e, true)
	await frames(2)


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
	await frames(2)


func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	root.push_input(e, true)
	await frames(2)


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = down
		root.push_input(e, true)
		await frames(1)


func _initialize() -> void:
	var path := "user://poudreuse.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	create_timer(90.0).timeout.connect(func():
		printerr("  FAIL timed out")
		quit(1))
	await frames(5)
	var size: Vector2 = root.get_visible_rect().size
	check(game.state == game.State.MAP and game.map.visible, "the game opens on the domain map")
	var map: MapView = game.map
	# the update button (no update source outside CI: it says so)
	check(map._update.visible and map._update.text == "CHECK FOR UPDATES", "the map has a CHECK FOR UPDATES button")
	await click(map._update.get_global_rect().get_center())
	await frames(3)
	check(map._update_note.text.contains("no update source"), "checking in a dev build says there is no update source")
	# tap a closed piste: no PLAY
	var p2: Dictionary = game.domain.piste("chamois")
	await click(map.to_screen(Domain.center_x(p2, 600.0), 600.0))
	check(map.selected == "chamois" and map._play.disabled, "tapping a closed piste selects it, PLAY is off")
	var p1: Dictionary = game.domain.piste("marmottes")
	await click(map.to_screen(Domain.center_x(p1, 700.0), 700.0))
	check(map.selected == "marmottes" and not map._play.disabled, "tapping the open piste selects it, PLAY is on")
	await click(map._play.get_global_rect().get_center())
	check(game.state == game.State.FREE and not map.visible, "SKI THERE puts the skier above the piste's start gate, free riding")
	var w := size.x
	var y := size.y * 0.7
	await touch(0, Vector2(w * 0.5, y), true)
	check(game.steer_input() == 0.0, "a finger in the middle skis straight")
	await drag(0, Vector2(w * 0.7, y))
	var part: float = game.steer_input()
	check(part > 0.2 and part < 0.7, "a little to the right turns a little right (%.2f)" % part)
	await drag(0, Vector2(w * 0.98, y))
	check(game.steer_input() == 1.0, "at the right edge, a full turn")
	await drag(0, Vector2(w * 0.1, y))
	check(game.steer_input() < -0.9, "at the left edge, a full turn left")
	await touch(1, Vector2(w * 0.8, y), true)
	check(game.steer_input() > 0.5, "a second finger takes over")
	await touch(1, Vector2(w * 0.8, y), false)
	check(game.steer_input() < -0.9, "lifting it gives the steering back to the first")
	await touch(0, Vector2(w * 0.1, y), false)
	check(game.steer_input() == 0.0, "no finger, no steering")
	# ski down through the gate (the bot steers): the challenge starts
	game.autoplay = true
	for k in 60 * 20:
		game._physics_process(1.0 / 60.0)
		if game.state != game.State.FREE:
			break
	game.autoplay = false
	check(game.state == game.State.RUN and game.run.piste.id == "marmottes", "going through the start gate starts its challenge")
	await click(game.hud._pause.get_global_rect().get_center())
	check(game.state == game.State.PAUSE, "the pause button pauses")
	var t: float = game.run.time
	await frames(10)
	check(game.run.time == t, "the run stands still while paused")
	await click(game.hud._r_again.get_global_rect().get_center())
	check(game.state == game.State.RUN, "RESUME carries on")
	await key(KEY_ESCAPE)
	check(game.state == game.State.PAUSE, "Esc pauses")
	await key(KEY_ESCAPE)
	check(game.state == game.State.RUN, "Esc again resumes")
	# the lift: up to the summit plateau, free riding again
	game.start_lift()
	check(game.state == game.State.LIFT, "the lift ride starts")
	await frames(3)
	for k in int(game.LIFT_TIME * 60.0) + 5:
		game._physics_process(1.0 / 60.0)
	check(game.state == game.State.FREE and game.skier.pos.distance_to(Domain.SPAWN) < 1.0, "the lift drops the skier on the summit plateau")
	await key(KEY_ESCAPE)
	await click(game.hud._r_map.get_global_rect().get_center())
	check(game.state == game.State.MAP and map.visible, "MAP from the pause card goes back to the map")
	printerr("controls_test: ", "FAILED %d" % fails if fails else "all passed")
	quit(1 if fails else 0)
