extends SceneTree
## The four apparatus played by a bot (every first and last level, Moyen and Très difficile),
## what happens when nothing is done, scores, medals, unlocks and saves.
##   godot --headless --path . --script tests/game_test.gd

const DT := 1.0 / 120.0
const SAVE := "user://test_save.json"

var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


## Plays a routine perfectly: each gesture right on time.
func play_well(ev: GymEvent) -> void:
	var guard := 0
	while not (ev.is_done() and ev.result_in <= 0.0) and guard < 120 * 120:
		guard += 1
		var cd := ev.current()
		if ev is VaultEvent:
			var v := ev as VaultEvent
			if v.phase in ["ready", "run"]:
				v.tap(400.0)
				if v.phase == "run" and absf(v.x - VaultEvent.BOARD_X) < 3.0:
					v.gesture("U")
			elif v.phase == "push":
				v.gesture("U")
			elif v.phase == "flight" and not cd.is_empty():
				if cd.kind == "skill" and v.anim.is_empty():
					v.gesture(cd.dir)
				elif cd.kind == "land" and (1.0 - v.u) * v.flight_dur < 0.12 * v.tm():
					v.gesture("D")
		elif ev is BarsEvent:
			var b := ev as BarsEvent
			if b.phase == "swing" and not cd.is_empty() and Rules.ang_diff(b.theta, Rules.ZONES[cd.zone]) < 0.05:
				b.gesture(cd.dir)
		elif ev is FloorEvent:
			if not cd.is_empty() and absf((ev as FloorEvent).clock - cd.time) < 0.006:
				ev.gesture(cd.dir)
		elif ev is BeamEvent:
			if not cd.is_empty() and absf((ev as BeamEvent).x - cd.at) < 2.0:
				ev.gesture(cd.dir)
		ev.update(DT)


## Lets the routine run with no input at all.
func play_idle(ev: GymEvent) -> void:
	var guard := 0
	while not (ev.is_done() and ev.result_in <= 0.0) and guard < 120 * 120:
		guard += 1
		if ev is VaultEvent and (ev as VaultEvent).phase == "ready":
			ev.tap(400.0)
		ev.update(DT)


func _init() -> void:
	print("data")
	for app: String in ["vault", "bars", "floor", "beam"]:
		var n := Rules.levels_of(app).size()
		check(n == 10, "%s has 10 levels" % app)
		check(is_equal_approx(Rules.max_d(app, n - 1), 10.0), "%s: the last level is worth a difficulty of 10" % app)
		var grows := true
		for i in range(1, n):
			grows = grows and Rules.max_d(app, i) >= Rules.max_d(app, 0)
		check(grows, "%s: no level is easier than the first" % app)

	print("perfect routines")
	for app: String in ["vault", "bars", "floor", "beam"]:
		for diff: int in [1, 3]:
			for lv: int in [0, 9]:
				var ev := Game.make_event(app, lv, diff)
				play_well(ev)
				var tag := "%s level %d, %s" % [app, lv + 1, Rules.DIFFS[diff].name]
				check(ev.fail == "" and not ev.fell, tag + ": no fall")
				check(is_equal_approx(ev.d_score, ev.best_d), tag + ": every figure counted (D %.1f)" % ev.d_score)
				check(is_equal_approx(ev.e_score, 10.0), tag + ": no deduction (E %.2f %s)" % [ev.e_score, ", ".join(ev.notes)])
				check(Rules.medal(ev.total(), ev.best_d + 10.0) == "or", tag + ": gold")

	print("doing nothing")
	var v := Game.make_event("vault", 0, 1)
	play_idle(v)
	check(v.fail != "", "vault: no take-off is a failed try")
	var b := Game.make_event("bars", 0, 1) as BarsEvent
	play_idle(b)
	check(b.fell and b.misses == 3, "bars: three late passes and she falls")
	check(b.pose().type == "ragdoll", "bars: the fall is a ragdoll")
	var f := Game.make_event("floor", 0, 1)
	play_idle(f)
	check(f.d_score == 1.2 and f.e_score < 10.0, "floor: missed cards give nothing and cost points")
	var bm := Game.make_event("beam", 0, 1)
	play_idle(bm)
	check(bm.d_score == 0.8 and bm.notes.size() == 2, "beam: forgotten figure and no dismount")

	print("timing")
	var early := Game.make_event("floor", 0, 1) as FloorEvent
	while early.clock < early.cards[0].time - 0.4:
		early.update(DT)
	early.gesture(early.cards[0].dir)
	check(early.e_score < 10.0 and not early.cards[0].done, "floor: a swipe well before the beat is off-rhythm")
	var wrong := Game.make_event("beam", 0, 1) as BeamEvent
	wrong.gesture("D")
	check(wrong.e_score < 10.0 and wrong.idx == 0, "beam: a wrong gesture costs points and keeps the card")
	var easy := Game.make_event("bars", 0, 0) as BarsEvent
	var hard := Game.make_event("bars", 0, 3) as BarsEvent
	check(easy.zone_tol() > hard.zone_tol() and easy.omega < hard.omega, "difficulty: Facile is slower with a wider window")
	var slow := Game.make_event("beam", 9, 1) as BeamEvent
	var fast := Game.make_event("beam", 0, 1) as BeamEvent
	check(slow.speed < fast.speed, "levels with more figures go a little slower")

	var synced := Game.make_event("floor", 0, 1) as FloorEvent
	synced.music_clock = 50.0
	synced.update(DT)
	check(synced.clock < 0.1, "floor: a music clock that is way off is ignored")
	synced.music_clock = synced.clock + 0.1
	synced.update(DT)
	check(synced.clock > DT * 2.0 and synced.clock < synced.music_clock, "floor: the routine eases toward the music's clock")

	print("saves")
	for p: String in [SAVE, SAVE + ".tmp", SAVE + ".bak"]:
		DirAccess.remove_absolute(p)
	check(Rules.load_game(SAVE) == Rules.fresh(), "no save is a fresh start")
	var s := Rules.fresh()
	s.unlocked.beam = 4
	s.best.beam = [19.5, 18.0]
	s.diff = 3
	check(Rules.save_game(s, SAVE), "save works")
	check(Rules.save_game(s, SAVE), "saving again keeps the previous one as a backup")
	var back := Rules.load_game(SAVE)
	check(back.unlocked.beam == 4 and back.diff == 3 and back.best.beam.size() == 2, "and loads back")
	var fw := FileAccess.open(SAVE, FileAccess.WRITE)
	fw.store_string("{\"diff\": 2, \"unl")
	fw.close()
	check(Rules.load_game(SAVE).diff == 3, "a half-written save falls back to the backup")

	print("fails: ", fails)
	quit(1 if fails > 0 else 0)
