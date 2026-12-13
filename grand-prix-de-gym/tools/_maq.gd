extends SceneTree
## Screenshots of the real game (menu, a moment of each apparatus, a result) for PRs and reviews.
## Needs a display; on a server:
##   xvfb-run -s "-screen 0 1280x1600x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir
##   (portrait like a phone; --resolution 1280x640 for landscape)

var game: Game
var out := "user://shots"


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("saved ", name)


## One frame of a bot that plays well (same rules as the tests).
func bot() -> void:
	var ev := game.ev
	if ev == null:
		return
	var cd := ev.current()
	if ev is VaultEvent:
		var v := ev as VaultEvent
		if v.phase in ["ready", "run"]:
			v.tap(400.0)
			if v.phase == "run" and absf(v.x - VaultEvent.BOARD_X) < 8.0:
				v.gesture("U")
		elif v.phase == "push":
			v.gesture("U")
		elif v.phase == "flight" and not cd.is_empty():
			if cd.kind == "skill" and v.anim.is_empty() and v.u > 0.15:
				v.gesture(cd.dir)
			elif cd.kind == "land" and (1.0 - v.u) * v.flight_dur < 0.15:
				v.gesture("D")
	elif ev is BarsEvent:
		if (ev as BarsEvent).phase == "swing" and (ev as BarsEvent).in_zone() and Rules.ang_diff((ev as BarsEvent).theta, float(cd.zone_a)) < 0.12:
			ev.gesture(cd.dir)
	elif ev is FloorEvent:
		if not cd.is_empty() and absf((ev as FloorEvent).clock - cd.time) < 0.03:
			ev.gesture(cd.dir)
	elif not cd.is_empty() and absf((ev as BeamEvent).s - cd.s) < 4.0:
		ev.gesture(cd.dir)


## Plays until cond(ev) is true (or a time limit), then takes the shot.
func play_until(cond: Callable, name: String, limit := 20.0) -> void:
	var t := 0.0
	while t < limit and not cond.call(game.ev):
		bot()
		await process_frame
		t += 1.0 / 60.0
	await shot(name)


func both(name: String) -> void:
	Engine.time_scale = 0.0
	for st in [0, 1, 2]:
		Hud.list_style = st
		game.hud.board.queue_redraw()
		await shot("%s_%d" % [name, st])
	Engine.time_scale = 1.0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for _i in 30:
		await process_frame
	game.app = "beam"
	game.level = 6
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return e.idx >= 3 and e.in_window() and game.hud.shown_t > 0.35, "_x", 40.0)
	await both("beam")
	game.app = "floor"
	game.level = 6
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return e.idx >= 2 and (e as FloorEvent).clock > (e as FloorEvent).cards[2].time - 0.08, "_y", 40.0)
	await both("floor")
	quit()
