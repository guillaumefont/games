extends SceneTree
## Fake touches on the real scene: tap a piste on the map and PLAY, hold the left and right
## halves to steer, two fingers (the newest wins), let go, the pause button, resume, Esc,
## and back to the map. Headless Godot needs `root.push_input(e, true)`.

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
	# tap a closed piste: no PLAY
	var map: MapView = game.map
	var p2: Dictionary = game.domain.piste("chamois")
	await click(map.to_screen(Domain.center_x(p2, 600.0), 600.0))
	check(map.selected == "chamois" and map._play.disabled, "tapping a closed piste selects it, PLAY is off")
	var p1: Dictionary = game.domain.piste("marmottes")
	await click(map.to_screen(Domain.center_x(p1, 700.0), 700.0))
	check(map.selected == "marmottes" and not map._play.disabled, "tapping the open piste selects it, PLAY is on")
	await click(map._play.get_global_rect().get_center())
	check(game.state == game.State.RUN and not map.visible, "PLAY starts the run")
	var left := Vector2(size.x * 0.2, size.y * 0.7)
	var right := Vector2(size.x * 0.8, size.y * 0.7)
	await touch(0, left, true)
	check(game.steer_input() == -1.0, "holding the left half steers left")
	var h0: float = game.run.skier.heading
	await frames(20)
	await touch(1, right, true)
	check(game.steer_input() == 1.0, "a second finger on the right half takes over")
	await touch(1, right, false)
	check(game.steer_input() == -1.0, "lifting it gives the steering back to the first")
	await touch(0, left, false)
	check(game.steer_input() == 0.0, "no finger, no steering")
	check(game.run.skier.heading != h0, "the skier turned")
	await touch(0, right, true)
	check(game.steer_input() == 1.0, "holding the right half steers right")
	await touch(0, right, false)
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
	await key(KEY_ESCAPE)
	await click(game.hud._r_map.get_global_rect().get_center())
	check(game.state == game.State.MAP and map.visible, "MAP from the pause card goes back to the map")
	printerr("controls_test: ", "FAILED %d" % fails if fails else "all passed")
	quit(1 if fails else 0)
