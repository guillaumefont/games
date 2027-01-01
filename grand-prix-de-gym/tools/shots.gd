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


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for _i in 30:
		await process_frame
	await shot("menu")

	game.app = "vault"
	game.level = 5
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return (e as VaultEvent).phase == "run" and (e as VaultEvent).x > 250.0, "vault_run")
	await play_until(func(e: GymEvent) -> bool: return not (e as VaultEvent).anim.is_empty() and (e as VaultEvent).anim.type == "salto" and (e as VaultEvent).anim.t > 0.15, "vault_salto")
	await play_until(func(e: GymEvent) -> bool: return not (e as VaultEvent).anim.is_empty() and (e as VaultEvent).anim.type == "vrille" and (e as VaultEvent).anim.t > 0.15, "vault_twist")
	await play_until(func(e: GymEvent) -> bool: return e.is_done() and e.result_in < 0.6, "vault_landing")
	await play_until(func(_e: GymEvent) -> bool: return game.state == "result", "result")

	game.app = "bars"
	game.level = 5
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return (e as BarsEvent).in_zone() and e.idx == 0, "bars_zone")
	await play_until(func(e: GymEvent) -> bool: return (e as BarsEvent).phase == "fly", "bars_release")

	# a loop being drawn on the bars (level 10 starts with a Soleil): the card and the finger's line
	game.app = "bars"
	game.level = 9
	game.begin()
	var t0 := 0.0
	while t0 < 10.0 and not (game.ev.in_window() and game.hud.shown_t > 0.4):
		await process_frame
		t0 += 1.0 / 60.0
	var sz := game.get_viewport().get_visible_rect().size
	game.drawing = true
	game.ev.stroke_begin()
	game.stroke = PackedVector2Array()
	for i in 34:
		var a := -PI / 2.0 - TAU * 0.85 * i / 33.0
		game.stroke.append(Vector2(sz.x * 0.35, sz.y * 0.55) + Vector2(cos(a), sin(a)) * sz.y * 0.16)
	await shot("bars_drawing_loop")
	game.drawing = false
	game.ev.stroke_end()

	game.app = "floor"
	game.level = 3
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return (e as FloorEvent).clock > (e as FloorEvent).cards[0].time - 0.5, "floor_cards")
	await play_until(func(e: GymEvent) -> bool: return (e as FloorEvent).clock > (e as FloorEvent).cards[0].time - 0.05, "floor_ring_on_beat")
	await play_until(func(e: GymEvent) -> bool: return not (e as FloorEvent).anim.is_empty() and (e as FloorEvent).anim.type == "high" and (e as FloorEvent).anim.t > 0.35, "floor_salto")

	game.app = "beam"
	game.level = 6
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return (e as BeamEvent).x > 200.0, "beam_marks")
	await play_until(func(e: GymEvent) -> bool: return not (e as BeamEvent).anim.is_empty() and (e as BeamEvent).anim.type == "jump" and (e as BeamEvent).anim.t > 0.2, "beam_leap")
	await play_until(func(e: GymEvent) -> bool: return not (e as BeamEvent).anim.is_empty() and (e as BeamEvent).anim.type == "wheel" and (e as BeamEvent).anim.t > 0.3, "beam_wheel")

	game.app = "beam"
	game.level = 9
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return e.current().get("key", "") == "demitour" and e.in_window() and game.hud.shown_t > 0.3, "beam_halfturn_card", 30.0)
	await play_until(func(e: GymEvent) -> bool: return not (e as BeamEvent).anim.is_empty() and (e as BeamEvent).anim.type == "pivot" and (e as BeamEvent).anim.t > 0.25, "beam_pivot")

	# the slow motion, ribbons and stars of a beautiful dismount, then the crowd and the confetti
	game.app = "beam"
	game.level = 5
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return e.idx >= e.cards.size() and game.juice.speed() < 1.0 and e.air_k() > 0.45, "juice_slow", 40.0)
	await play_until(func(e: GymEvent) -> bool: return e.is_done() and e.result_in < 0.95, "juice_landing", 40.0)

	game.app = "vault"
	game.level = 9
	game.begin()
	await play_until(func(e: GymEvent) -> bool: return (e as VaultEvent).phase == "flight" and (e as VaultEvent).u > 0.12 and e.current().get("dir", "") == "shape_o" and game.hud.shown_t > 0.3, "vault_double_card", 30.0)
	await play_until(func(e: GymEvent) -> bool: return not (e as VaultEvent).anim.is_empty() and (e as VaultEvent).anim.turns == 2.0 and (e as VaultEvent).anim.t > 0.3, "vault_double_air", 30.0)
	quit()
