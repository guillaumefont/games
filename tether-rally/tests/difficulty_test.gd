# Difficulty levels (Guillaume, 2026-12-15: "The game is too hard now ... the level that you've
# set could be used for hard difficulty"). Easy / Normal / Hard in the home Settings, Normal by
# default; Hard is the tuning of 2026-12-14 (rivals as in Rivals.TIERS, PR 505's walls).
# Checks: Hard leaves the game as it was, lower levels make rivals slower and sloppier and a
# wall touch cheaper, but never touch the car itself; the Settings button cycles and saves; the
# pause menu has no difficulty; a race takes the saved level; Special Stages always run Hard.
#   godot --headless --path . --script tests/difficulty_test.gd
extends SceneTree

const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Defs = preload("res://scripts/track_defs.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Settings = preload("res://scripts/settings.gd")

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func frames(n := 2) -> void:
	for i in n:
		await process_frame

# speed left after the player's car runs into the road edge at 25 degrees, 1 s later
func wall_speed(diff: int) -> float:
	seed(5)
	var race := Race.new(TrackData.new(Defs.TRACKS[0], "standard"), "trial", 1)
	race.set_difficulty(diff)
	var c = race.cars[0]
	var tr = race.track
	var nr: Dictionary = tr.nearest(c.pos, c.seg)
	var fd: Vector2 = tr.seg_dir[int(nr["i"])]
	var side: Vector2 = Vector2(-fd.y, fd.x)
	c.pos = nr["p"] + side * (Race.HW - Race.CR - 5.0)
	c.vel = fd.rotated(deg_to_rad(25.0) * signf(fd.cross(side))) * 900.0
	c.h = c.vel.angle()
	var dt := 1.0 / 60.0
	for i in 60:
		race.update(dt)
		race.events.clear()
	return c.speed()

func settings_labels(ui) -> Array:
	var out := []
	for b in ui.settings_panel.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.has_meta("label"):
			out.append(String(b.get_meta("label").text))
	return out

func pause_labels(ui) -> Array:
	var out := []
	for b in ui.pause_panel.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.has_meta("label"):
			out.append(String(b.get_meta("label").text))
	return out

func _init() -> void:
	# --- the levels
	var lv := Difficulty.LEVELS
	check(lv.size() == 3 and Difficulty.NAMES == ["EASY", "NORMAL", "HARD"], "three levels: Easy, Normal, Hard")
	check(Settings.DEFAULTS["difficulty"] == Difficulty.NORMAL, "Normal by default")
	var h: Dictionary = lv[Difficulty.HARD]
	check(h["keep"] == Race.WALL_KEEP and h["headon"] == Race.WALL_HEADON and h["graze"] == Race.WALL_GRAZE and h["scrape"] == Race.SCRAPE_DRAG,
		"Hard walls are the 2026-12-14 tuning")
	check(h["pace"] == 0.0 and h["aim"] == 1.0 and h["blunder"] == 1.0 and h["block"] == 1.0, "Hard rivals are Rivals.TIERS as they are")
	var r0 := Race.new(TrackData.new(Defs.TRACKS[0], "standard"), "race", 1)
	check(r0.difficulty == Difficulty.HARD and r0.wall_keep == Race.WALL_KEEP, "a race built without a level is Hard (tests, tools)")
	for d in [Difficulty.EASY, Difficulty.NORMAL]:
		var a: Dictionary = lv[d]
		var b: Dictionary = lv[d + 1]
		var nm := Difficulty.name_of(d)
		check(a["pace"] < b["pace"] and a["aim"] > b["aim"] and a["blunder"] > b["blunder"] and a["block"] < b["block"],
			"%s rivals: slower, sloppier, block less than the next level" % nm)
		check(a["keep"] > b["keep"] and a["graze"] > b["graze"] and a["scrape"] < b["scrape"], "%s walls cost less than the next level" % nm)

	# rivals in a race follow the level; the player's car never does
	for t in Rivals.TIERS.size():
		var skills := []
		var mine := []
		for d in 3:
			var r := Race.new(TrackData.new(Defs.TRACKS[0], "standard"), "race", 1)
			r.set_rivals(t, true)
			r.set_difficulty(d)
			skills.append(r.cars[1].skill)
			mine.append([r.cars[0].skill, r.cars[0].aim, r.cars[0].blunder])
		check(skills[0] < skills[1] and skills[1] < skills[2], "%s rivals faster from Easy to Hard: %s" % [Rivals.tier_name(t), skills])
		check(mine[0] == mine[1] and mine[1] == mine[2] and mine[0][0] == 1.0, "the player's car is the same on every level")

	# a hard wall hit costs least on Easy, most on Hard
	var sp := [wall_speed(0), wall_speed(1), wall_speed(2)]
	check(sp[0] > sp[1] and sp[1] > sp[2], "speed 1 s after a wall hit, Easy > Normal > Hard: %s" % [sp])

	check(Difficulty.for_run(Difficulty.EASY, true) == Difficulty.HARD, "a Special Stage is always Hard")
	check(Difficulty.for_run(Difficulty.EASY, false) == Difficulty.EASY, "other runs take the chosen level")

	# --- the Settings button and the race
	root.size = Vector2i(1280, 720)
	Settings._load().set_value("options", "tutorial_done", true)
	Settings.set_opt("difficulty", Difficulty.NORMAL)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	var ui = main.ui
	ui.show_settings(main._options(true, true))
	await frames(2)
	check(settings_labels(ui).has("DIFFICULTY  NORMAL"), "home Settings shows Difficulty Normal: %s" % [settings_labels(ui)])
	var btn: Button = null
	for b in ui.settings_panel.find_children("*", "Button", true, false):
		if b.has_meta("label") and String(b.get_meta("label").text).begins_with("DIFFICULTY"):
			btn = b
	btn.pressed.emit()
	await frames(1)
	check(String(btn.get_meta("label").text) == "DIFFICULTY  HARD" and Settings.get_opt("difficulty") == Difficulty.HARD, "a tap steps to Hard and saves it")
	btn.pressed.emit()
	await frames(1)
	check(String(btn.get_meta("label").text) == "DIFFICULTY  EASY" and Settings.get_opt("difficulty") == Difficulty.EASY, "then wraps round to Easy")
	ui.hide_settings()

	main._start_event({ "track": 0, "variant": "standard", "mode": "race", "humans": 1, "kind": "custom", "idx": 0, "theme": "", "tier": 2, "laps": 0 })
	var t0 := Time.get_ticks_msec()
	while not main._can_pause() and Time.get_ticks_msec() - t0 < 60000:
		await frames(1)
	check(main.race != null and main.race.difficulty == Difficulty.EASY and main.race.wall_keep == lv[0]["keep"], "a race runs on the saved level (Easy)")
	main._toggle_pause()
	await frames(2)
	ui.show_pause_settings(true)
	await frames(2)
	check(not pause_labels(ui).any(func(l): return l.begins_with("DIFFICULTY")), "no difficulty on the pause Settings page: %s" % [pause_labels(ui)])
	main._toggle_pause()
	await frames(2)

	var before = main.race
	main._start_event({ "track": 0, "variant": "standard", "mode": "trial", "humans": 1, "kind": "attack", "idx": 0, "theme": "" })
	t0 = Time.get_ticks_msec()
	while (main.race == before or not main._can_pause()) and Time.get_ticks_msec() - t0 < 60000:
		await frames(1)
	check(main.stage_run and main.race != before and main.race.difficulty == Difficulty.HARD, "a Special Stage runs Hard even on Easy: %s %s" % [main.stage_run, main.race.difficulty])
	Settings.set_opt("difficulty", Difficulty.NORMAL)

	if fails > 0:
		printerr("difficulty_test: %d failure(s)" % fails)
		quit(1)
	else:
		print("difficulty_test: ok")
		quit(0)
