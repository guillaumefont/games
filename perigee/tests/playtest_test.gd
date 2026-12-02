extends SceneTree
## The play diary for tuning (scripts/playtest_log.gd): sessions and runs are noted, kept apart from
## the save, trimmed, saved and exported; in the game, a Drift run with its laps, a run left from
## pause, and Settings' "Copy play data".
## Run: godot --headless --path perigee --script tests/playtest_test.gd
## Last line on success: PLAYTEST TEST DONE

const SAVE := "user://playtest_test_save.json"
const LOG := "user://playtest_test_save.playtest.json"

var fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1


func _clean() -> void:
	for p in [SAVE, LOG]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _initialize() -> void:
	print("Perigee playtest log test")
	_clean()

	# --- the log on its own ---
	var log := PlaytestLog.new(LOG)
	check(log.data.player.length() == 8, "a fresh log gets a random player id (%s)" % log.data.player)
	log.add_session(1234, 1000)
	var s := Sim.new(5, 400, 700)
	s.new_run(5)
	s.run_t = 21.456
	s.score = 88
	s.hops = 12
	s.perigees = 3
	s.leaps = 1
	s.best_combo = 6
	s.die("Ran out of fuel")
	var rec := log.add_run(s, "voyage", "1-2", "over", [9.123], true, 2000)
	check(rec.mode == "voyage" and rec.sector == "1-2" and rec.out == "over" and rec.why == "Ran out of fuel",
		"a run notes its mode, sector and how it ended")
	check(rec.time == 21.46 and rec.score == 88 and rec.moons == 12 and rec.perigees == 3 and rec.leaps == 1 and rec.combo == 6,
		"and its time, score, moons, perigees, leaps and best combo")
	check(rec.laps.size() == 1 and absf(rec.laps[0] - 9.12) < 0.001 and rec.aim and rec.w == 400 and rec.h == 700 and rec.seed == 5,
		"and its laps, the aim guide and the play area size")
	check(log.save_file(), "the log saves")
	var back := PlaytestLog.new(LOG)
	back.load_file()
	check(back.data.player == log.data.player and back.run_count() == 1 and back.data.sessions.size() == 1,
		"and loads back the same")
	var ex: Variant = JSON.parse_string(back.export_text(1234))
	check(ex is Dictionary and ex.build == 1234 and ex.runs.size() == 1 and ex.runs[0].sector == "1-2",
		"the export is one JSON object with every run")
	for i in PlaytestLog.MAX_RUNS + 5:
		log.add_run(s, "endless", "", "over", [], false, 3000 + i)
	check(log.run_count() == PlaytestLog.MAX_RUNS and int(log.data.runs[0].t) == 3005,
		"it keeps the newest %d runs" % PlaytestLog.MAX_RUNS)
	_clean()

	# --- in the game ---
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	main.save_path = SAVE
	main.vis_seed = 7
	main.ready.connect(func() -> void: main.save.data.tutorial_done = true)
	root.add_child(main)
	main.set_process(false)
	await process_frame
	check(main.playtest.path == LOG and main.playtest.data.sessions.size() == 1, "a launch notes a session, next to the save")

	# a Drift run with one lap, then game over
	main.start_mode("endless")
	main.advance(Sim.DT)
	var ms: Sim = main.sim
	ms.hops = Sim.LAP_MOONS
	ms.run_t = 14.0
	ms._check_lap(ms.player.x, ms.player.y)
	ms.die("Drifted off into the dark")
	for i in 120:
		main.advance(Sim.DT)
	var on_disk := PlaytestLog.new(LOG)
	on_disk.load_file()
	check(on_disk.run_count() == 1, "a finished run is in the diary on disk")
	var r: Dictionary = on_disk.data.runs[0]
	check(r.mode == "endless" and r.out == "over" and r.laps.size() == 1 and absf(float(r.laps[0]) - 14.0) < 0.01,
		"a Drift run keeps its lap time (%s)" % [r])
	for i in 120:
		main.advance(Sim.DT)
	check(main.playtest.run_count() == 1, "it is noted once")

	# a Voyage run left from pause
	main.start_sector("1-1")
	main.advance(Sim.DT)
	main.pause_game()
	main.go_to_menu()
	check(main.playtest.run_count() == 2 and main.playtest.data.runs[1].out == "quit"
		and main.playtest.data.runs[1].sector == "1-1", "a run left from pause is noted as quit")
	main.go_to_menu()
	check(main.playtest.run_count() == 2, "the menu with no run playing notes nothing")

	# Settings: Copy play data
	main.open_settings()
	var copy: Button = main.hud.settings_card.find_child("CopyPlayData", true, false)
	check(copy != null, "Settings has a Copy play data button")
	copy.pressed.emit()
	check(main.hud.play_data_note.text.begins_with("Copied 2 runs"), "it says what it copied (%s)" % main.hud.play_data_note.text)
	main.close_settings()

	main.queue_free()
	await process_frame
	_clean()
	if fails:
		print("%d check(s) failed" % fails)
		quit(1)
	else:
		print("PLAYTEST TEST DONE")
		quit(0)
