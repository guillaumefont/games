extends SceneTree
## Haptics (Guillaume, 2026-12-02: vibrations on hits, boss sections breaking off and the fortress
## kill): each moment sends its pulse, heavier moments pulse longer, a light tap never cuts a long
## rumble short, and the hangar's switch turns them off, saved and kept through a progress reset.
## Runs headless:
##   godot --headless --path . --script tests/haptics_test.gd

const SAVE := "user://test_haptics_save.json"

var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func last() -> String:
	return Haptics.felt.back() if not Haptics.felt.is_empty() else ""


func _initialize() -> void:
	print("Vantage haptics test")
	var ms := func(k: String) -> int: return int(Haptics.PULSES[k][0])
	check(ms.call("hit") < ms.call("section") and ms.call("section") < ms.call("boss")
		and ms.call("boss") < ms.call("fortress"), "heavier moments pulse longer")
	for k: String in Haptics.PULSES:
		var p: Array = Haptics.PULSES[k]
		check(int(p[0]) <= 1000 and float(p[1]) > 0.0 and float(p[1]) <= 1.0, "%s is a short pulse" % k)
	Haptics.reset()
	Haptics.pulse("fortress")
	Haptics.pulse("hit")
	check(Haptics.felt == ["fortress"], "a tap doesn't cut the fortress's rumble short")

	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.save_path = SAVE
	g.driven = true
	root.add_child(g)
	g.rng.seed = 3
	await process_frame
	check(Haptics.on and g.s.haptics, "haptics are on for a new pilot")
	g.pick_level(0)
	g.launch()

	# hits
	Haptics.reset()
	g.inv = 0.0
	g.hp = 2
	g.phase = "vert"
	g.hurt()
	check(last() == "hit", "a hit taps")
	Haptics.reset()
	g.inv = 0.0
	g.hurt()
	check(last() == "down", "being shot down pulses longer")

	# the mid-boss: each section breaking off thumps, the heart going pulses longer
	g.phase = "vert"
	g.spawn_vert("boss", 0.0, 0, 1)
	var sections := 0
	var guard := 0
	Haptics.reset()
	while not g.boss_done and guard < 40:
		guard += 1
		for f in g.boss_parts.duplicate():
			if not f.dead:
				g.kill(f)
		Haptics._busy_until = 0   # time passes between sections
	sections = Haptics.felt.count("section")
	check(g.boss_done, "the mid-boss goes down")
	check(sections >= 1, "its sections thump as they break off (%d)" % sections)
	check(Haptics.felt.has("boss"), "its heart going pulses")

	# the fortress: a section breaking off, then the reactor
	g.spawn_fortress()
	Haptics.reset()
	g.section_down()
	check(last() == "section", "a fortress section breaking off thumps")
	Haptics.reset()
	g.begin_escape()
	check(last() == "fortress", "the fortress's reactor going rumbles")

	# the hangar's switch
	g.to_hangar()
	check(g.hud.haptics_btn.text == "Haptics on", "the hangar shows haptics on by default")
	Haptics.reset()
	g.hud.haptics_btn.pressed.emit()
	check(g.hud.haptics_btn.text == "Haptics off" and not Haptics.on, "tapping it switches them off")
	check(Haptics.felt.is_empty(), "switched off, no pulse")
	check(g.hud.voice_btn.text == "Voice on", "the voice switch is left alone")
	check(not Rules.load_game(SAVE).haptics, "the choice is saved")
	g.inv = 0.0
	g.hp = 3
	g.phase = "vert"
	g.hurt()
	check(Haptics.felt.is_empty(), "a hit doesn't pulse while switched off")
	g.reset_progress()
	check(not g.s.haptics, "resetting progress keeps the haptics choice")
	g.queue_free()
	await process_frame
	var again: Game = load("res://scenes/main.tscn").instantiate()
	again.save_path = SAVE
	again.driven = true
	root.add_child(again)
	await process_frame
	check(not Haptics.on, "a new session starts with haptics off as saved")
	again.toggle_haptics()
	check(Haptics.on and Rules.load_game(SAVE).haptics and last() == "hit", "switched back on, it taps to show")
	check(Rules.migrate({"runs": 3}).haptics, "an older save gets haptics on")
	again.queue_free()
	await process_frame
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
