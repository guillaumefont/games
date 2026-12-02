extends SceneTree
## The Daily drift (scripts/daily.gd and its screens): the day's seed and recipe, the same run for
## everyone, one scored run a day (used as soon as it starts), practice after it, the streak, the save,
## and that the Daily never touches Drift's best score or boards.
## Run: godot --headless --path perigee --script tests/daily_test.gd
## Last line on success: DAILY TEST DONE

const SAVE := "user://daily_test_save.json"
const DAY1 := "2026-12-02"
const NOON := 1796169600 + 12 * 3600 # 2026-12-02 12:00 UTC

var main: Node2D
var fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1


func tick(seconds: float) -> void:
	for i in int(round(seconds / Sim.DT)):
		main.advance(Sim.DT)


## The world of a run, as text: every moon's place and kind.
func world(s: Sim, n: int) -> String:
	while s.moons_made < n:
		s.planets.append(s.make_planet(s.planets[-1]))
	var parts: Array[String] = []
	for p in s.planets:
		parts.append("%d:%s:%.2f,%.2f" % [p.k, p.kind, p.ox, p.y])
	return " ".join(parts)


func end_run(score: int, hops: int) -> void:
	main.sim.score = score
	main.sim.hops = hops
	main.sim.die("Drifted off into the dark")
	tick(1.0)


func _initialize() -> void:
	print("Perigee daily test")

	# --- the day's run ---
	check(Daily.day_of(NOON) == DAY1 and Daily.day_of(NOON + 12 * 3600) == "2026-12-03", "days are UTC dates, the next starts at 00:00 UTC")
	check(Daily.seed_of(DAY1) == 254120146, "the seed is a stable hash of the date (%d)" % Daily.seed_of(DAY1))
	check(Daily.seed_of(DAY1) != Daily.seed_of("2026-12-03"), "each day has its own seed")
	var kinds := {}
	var d := DAY1
	for i in 30:
		kinds[Daily.featured(d)] = true
		d = Daily.prev_day(d)
	check(kinds.size() == 3, "over a month every new kind of moon gets featured days (%s)" % [kinds.keys()])
	var a := Sim.new(0, 400, 700)
	a.recipe = Daily.recipe_of(DAY1)
	a.new_run(Daily.seed_of(DAY1))
	var b := Sim.new(12345, 400, 700)
	b.recipe = Daily.recipe_of(DAY1)
	b.new_run(Daily.seed_of(DAY1))
	var wa := world(a, 40)
	check(wa == world(b, 40), "two players get exactly the same 40 moons")
	check(wa.contains(":" + Daily.featured(DAY1) + ":"), "the featured kind shows up")
	check(a.rush_on, "the Daily runs the lap clock (speed stars)")
	var c := Sim.new(0, 400, 700)
	c.recipe = Daily.recipe_of("2026-12-03")
	c.new_run(Daily.seed_of("2026-12-03"))
	check(world(c, 40) != wa, "the next day is a different run")
	check(Daily.label(DAY1) == "Wed 2 Dec", "the card names the day (%s)" % Daily.label(DAY1))
	check(Daily.countdown_text(Daily.seconds_left(NOON)) == "12 h 0 min" and Daily.countdown_text(90) == "2 min",
		"the countdown to the next daily")

	# --- streaks and history ---
	var days := {}
	check(Daily.streak(days, DAY1) == 0, "no runs, no streak")
	Daily.begin(days, "2026-11-30")
	Daily.begin(days, "2026-12-01")
	check(Daily.streak(days, DAY1) == 2, "a streak up to yesterday is still alive today")
	Daily.begin(days, DAY1)
	check(Daily.streak(days, DAY1) == 3, "playing today extends it")
	check(Daily.streak(days, "2026-12-04") == 0, "a missed day breaks it")
	var rec := Daily.recent(days, DAY1)
	check(rec.size() == 7 and rec[6].day == DAY1 and rec[6].weekday == "Wed" and rec[0].score == -1 and rec[5].score == 0,
		"the card's week: oldest first, unplayed days marked")
	for i in 80:
		Daily.begin(days, Daily.day_of(NOON - i * Daily.DAY))
	check(days.size() == Daily.HISTORY_DAYS and days.has(DAY1), "only the last %d days are kept" % Daily.HISTORY_DAYS)

	# --- in the game ---
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = SAVE
	main.vis_seed = 7
	main.clock = func() -> int: return NOON
	main.ready.connect(func() -> void: main.save.data.tutorial_done = true)
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var hud: Hud = main.hud
	var db: Button = hud.start_card.find_child("Daily", true, false)
	check(db != null and db.text == "Daily · Retrograde moons", "the start card has today's Daily (%s)" % (db.text if db else ""))
	db.pressed.emit()
	check(hud.daily_card.visible and not hud.start_card.visible, "it opens the Daily card")
	check(hud.daily_title.text == "Wed 2 Dec" and hud.daily_result.text == "Not played yet" and hud.daily_play_button.text == "Play",
		"the card: today, not played, Play")
	check(hud.daily_next.text == "Next daily in 12 h 0 min", "and when the next one comes (%s)" % hud.daily_next.text)
	check(hud.daily_week.get_child_count() == 7, "and the last 7 days")
	hud.daily_card.find_child("Done", true, false).pressed.emit()
	check(not hud.daily_card.visible and hud.start_card.visible, "Done goes back to the start card")

	# the scored run
	var sparks0 := int(main.save.data.sparks)
	db.pressed.emit()
	hud.daily_play_button.pressed.emit()
	tick(0.1)
	check(main.mode == "daily" and main.daily_scored and main.sim.state == "play", "Play starts the scored run")
	check(main.sim.seed_value == Daily.seed_of(DAY1) and main.sim.recipe == Daily.recipe_of(DAY1), "on today's seed and recipe")
	check(hud.mode_label.text == "Daily · Wed 2 Dec", "the HUD says it counts (%s)" % hud.mode_label.text)
	check(hud.timer_label.text.begins_with("Lap 1 · "), "with the lap clock")
	var saved := SaveData.new(SAVE)
	saved.load_file()
	check(Daily.played(saved.data.daily, DAY1) and not bool(saved.data.daily[DAY1].done),
		"the try is used (and saved) as soon as it starts")
	main.sim.sparks_got = 3
	end_run(42, 7)
	var e: Dictionary = main.save.data.daily[DAY1]
	check(bool(e.done) and int(e.score) == 42 and int(e.moons) == 7, "the result is the day's score")
	check(int(main.save.data.sparks) == sparks0 + 3 + Daily.PLAY_SPARKS, "it pays its sparks plus the Daily bonus")
	check(int(main.save.data.best) == 0 and main.save.data.boards.farthest.is_empty(), "Drift's best and boards are untouched")
	check(hud.over_card.visible and hud.over_best.text == "Daily · Wed 2 Dec", "the game over card says it was the Daily")
	check(hud.over_rush_label.text.begins_with("Daily counted · +%d sparks" % (3 + Daily.PLAY_SPARKS)),
		"and what it paid (%s)" % hud.over_rush_label.text)
	check(hud.over_daily_row.visible and not hud.over_lab_row.visible and hud.over_pill_label.text == "Tap to practise",
		"game over offers practice, the Daily card and Drift")

	# practice: a tap replays the same layout, never counts
	main.on_press()
	main.on_release()
	tick(0.1)
	check(main.mode == "daily" and not main.daily_scored and main.sim.seed_value == Daily.seed_of(DAY1),
		"a tap after the scored run is practice on the same layout")
	check(hud.mode_label.text == "Daily practice · Wed 2 Dec", "the HUD says practice")
	var sparks1 := int(main.save.data.sparks)
	main.sim.sparks_got = 5
	end_run(90, 12)
	check(int(main.save.data.daily[DAY1].score) == 42 and int(main.save.data.daily[DAY1].practice) == 90,
		"a better practice run keeps the day's score, and is noted as practice")
	check(int(main.save.data.sparks) == sparks1, "practice pays no sparks")
	check(hud.over_best.text == "Your daily: 42" and hud.over_rush_label.text.begins_with("Practice"), "the card says it was practice")
	hud.over_card.find_child("OverDaily", true, false).pressed.emit()
	check(hud.daily_card.visible and hud.daily_play_button.text == "Practise", "the Daily card now offers practice")
	check(hud.daily_result.text.begins_with("Today: 42 points · 7 moons") and hud.daily_result.text.contains("Best practice 90"),
		"and shows the day's score (%s)" % hud.daily_result.text)
	var today_cell: Label = hud.daily_week.get_child(6).find_child("Score", true, false)
	check(today_cell.text == "42", "today's cell in the week shows it")
	hud.daily_card.find_child("Done", true, false).pressed.emit()
	check(hud.over_card.visible, "Done goes back to the game over card")
	main.go_to_menu()
	check(db.text == "Daily done · 42", "the start card says today's Daily is done (%s)" % db.text)

	# the next day: a new run, and the streak grows
	main.clock = func() -> int: return NOON + Daily.DAY
	main.go_to_menu()
	check(db.text.begins_with("Daily · ") and not db.text.contains("done"), "a new day brings a new Daily (%s)" % db.text)
	main.start_daily()
	tick(0.1)
	check(main.daily_scored and main.sim.seed_value == Daily.seed_of("2026-12-03"), "the next day's run counts again")
	# leaving it from pause keeps what it had: no second try
	main.sim.score = 17
	main.pause_game()
	main.go_to_menu()
	var e2: Dictionary = main.save.data.daily["2026-12-03"]
	check(bool(e2.done) and int(e2.score) == 17, "a scored run left from pause keeps its score")
	check(db.text == "Daily done · 17 · 2-day streak", "two days in a row is a streak (%s)" % db.text)
	check(int(main.save.data.daily_best_streak) == 2, "the best streak is saved")
	main.start_daily()
	tick(0.1)
	check(not main.daily_scored, "and the next start is practice")
	main.go_to_menu()

	# the save keeps it all
	saved = SaveData.new(SAVE)
	saved.load_file()
	check(int(saved.data.daily[DAY1].score) == 42 and int(saved.data.daily_best_streak) == 2
		and typeof(saved.data.daily_best_streak) == TYPE_INT, "the Daily survives a save and load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	if fails:
		print("%d check(s) failed" % fails)
		quit(1)
	else:
		print("DAILY TEST DONE")
		quit(0)
