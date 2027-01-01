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
		if ev.musical() and not cd.is_empty() and not cd.done and absf(ev.clock - cd.time) < 0.006:
			ev.gesture(cd.dir)
		ev.update(DT)


## Plays a routine by drawing each next move as early as possible (before its moment): she must
## do every one by herself at the right moment (Guillaume, 2026-12-13).
var _armed_seen := 0


func play_ahead(ev: GymEvent) -> void:
	var guard := 0
	while not (ev.is_done() and ev.result_in <= 0.0) and guard < 120 * 120:
		guard += 1
		if ev is VaultEvent and (ev as VaultEvent).phase in ["ready", "run"]:
			ev.tap(400.0)
		var cd := ev.current()
		if not cd.is_empty() and not ev.armed and ev.can_arm():
			if not ev.timing_ok():
				ev.input(cd.dir)
				if ev.armed:
					_armed_seen += 1
			elif ev.perfect_now():
				ev.input(cd.dir)   # a vault figure right after the push: no time to draw it before
		ev.update(DT)


## Lets the routine run with no input at all.
func play_idle(ev: GymEvent) -> void:
	var guard := 0
	while not (ev.is_done() and ev.result_in <= 0.0) and guard < 120 * 120:
		guard += 1
		if ev is VaultEvent and (ev as VaultEvent).phase == "ready":
			ev.tap(400.0)
		ev.update(DT)


var _window_seen := false


func check_once_window(ev: GymEvent) -> void:
	_window_seen = _window_seen or ev.timing_ok()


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
				check(ev.perfects == ev.timed_cards(), tag + ": every move perfectly in rhythm (%d of %d)" % [ev.perfects, ev.timed_cards()])
				check(Rules.medal(ev.total(), ev.best_d + 10.0) == "or", tag + ": gold")

	print("next move drawn in advance")
	for app: String in ["vault", "bars", "floor", "beam"]:
		for lv: int in [0, 9]:
			_armed_seen = 0
			var ea := Game.make_event(app, lv, 1)
			play_ahead(ea)
			var tag2 := "%s level %d" % [app, lv + 1]
			check(_armed_seen * 2 >= ea.cards.size(), tag2 + ": moves can be drawn early (%d of %d)" % [_armed_seen, ea.cards.size()])
			check(ea.fail == "" and not ea.fell and is_equal_approx(ea.d_score, ea.best_d), tag2 + ": every early move is done (D %.1f / %.1f)" % [ea.d_score, ea.best_d])
			check(ea.perfects == 0 or ea is VaultEvent, tag2 + ": but only a move done on the beat is called perfect")
			check(is_equal_approx(ea.e_score, 10.0), tag2 + ": on time, no deduction (E %.2f %s)" % [ea.e_score, ", ".join(ea.notes)])
	var ew := Game.make_event("beam", 0, 1)
	ew.input("D" if ew.current().dir != "D" else "U")
	check(not ew.armed and ew.e_score < 10.0, "a wrong gesture is not kept and costs points as before")

	print("doing nothing")
	var v := Game.make_event("vault", 0, 1)
	play_idle(v)
	check(v.fail != "", "vault: no take-off is a failed try")
	var b := Game.make_event("bars", 0, 1) as BarsEvent
	play_idle(b)
	check(b.fell and b.misses == BarsEvent.MAX_MISSES, "bars: %d late passes and she falls" % BarsEvent.MAX_MISSES)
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

	print("unlocking the next level")
	check(is_equal_approx(Rules.target("vault", 0), 11.2), "vault level 1 asks for 11,2 (85 % of 13,2)")
	check(is_equal_approx(Rules.target("beam", 8), snappedf(0.85 * (Rules.max_d("beam", 8) + 10.0), 0.1)), "the target follows the level's difficulty")
	check(Rules.unlocks("vault", 0, 11.2, false), "reaching the target opens the next level")
	check(not Rules.unlocks("vault", 0, 11.1, false), "just below it does not")
	check(not Rules.unlocks("vault", 0, 13.2, true), "a failed try never opens it")
	check(not Rules.unlocks("vault", 9, 20.0, false), "nothing to open after the last level")
	var ok := Game.make_event("beam", 0, 1)
	play_well(ok)
	check(Rules.unlocks("beam", 0, ok.total(), ok.fail != ""), "a clean routine reaches the target")
	var weak := Game.make_event("beam", 0, 1)
	play_idle(weak)
	check(not Rules.unlocks("beam", 0, weak.total(), weak.fail != ""), "doing nothing does not")

	print("beam: there and back")
	var tb := Game.make_event("beam", 9, 1) as BeamEvent
	var dirs := {}
	var turns := 0
	var guard := 0
	while not tb.is_done() and guard < 120 * 120:
		guard += 1
		dirs[tb.dir_at(tb.s)] = true
		if not tb.anim.is_empty() and tb.anim.type in ["turn", "pivot"] and tb.anim.t == 0.0:
			turns += 1
		var c2 := tb.current()
		if not c2.is_empty() and absf(tb.s - c2.s) < 2.0:
			tb.gesture(c2.dir)
		tb.update(DT)
	check(dirs.has(1) and dirs.has(-1), "she walks both ways along the beam")
	check(turns == tb.passes - 1, "and turns round at each end (%d turns)" % turns)
	var spots_ok := true
	for c3: Dictionary in tb.cards:
		for k in range(1, tb.passes):
			if c3.key != "demitour" and not BeamEvent.is_dismount(c3.key) and absf(c3.s - k * tb.pass_len()) < BeamEvent.MARGIN - 0.1:
				spots_ok = false
	check(spots_ok, "no figure is placed in a turn")
	check(is_equal_approx(tb.cards[-1].at, BeamEvent.END), "the dismount is at the end over the mat")

	print("beam: one pass for short routines, a drawn half-turn for long ones")
	var short := Game.make_event("beam", 0, 1) as BeamEvent
	check(short.passes == 1, "level 1 is a single pass")
	check(short.cards[0].time < 1.6, "and the first figure comes after three beats (%.1f s)" % short.cards[0].time)
	var five := Game.make_event("beam", 4, 1) as BeamEvent
	check(five.passes == 1, "three figures still fit in one pass")
	var long_ := Game.make_event("beam", 9, 1) as BeamEvent
	var halfturns := 0
	for c4: Dictionary in long_.cards:
		if c4.key == "demitour":
			halfturns += 1
	check(long_.passes == 3 and halfturns == 2, "a long routine goes there and back, with a half-turn card at each end")
	check(is_equal_approx(long_.best_d, Rules.max_d("beam", 9)), "the half-turn adds no difficulty")
	var lazy := Game.make_event("beam", 9, 1) as BeamEvent
	var waited := false
	guard = 0
	while lazy.idx < lazy.cards.size() and lazy.current().key != "demitour" and guard < 120 * 60:
		guard += 1
		var c5 := lazy.current()
		if absf(lazy.clock - c5.time) < 0.006:
			lazy.gesture(c5.dir)
		lazy.update(DT)
	var hold := lazy.cards[lazy.idx]
	guard = 0
	while not hold.done and guard < 120 * 10:
		guard += 1
		waited = waited or lazy.waiting >= 0.0
		check_once_window(lazy)
		lazy.update(DT)
	check(waited and hold.missed and lazy.notes[-1].begins_with("Demi-tour"), "no U at the end: she waits, then turns by herself (−0,1)")
	check(_window_seen, "and the half-turn can be drawn while she waits")

	print("bars: gestures come quickly")
	var fast_b := Game.make_event("bars", 1, 1) as BarsEvent      # tour, tour, sortie
	var a0 := fast_b.theta
	guard = 0
	while fast_b.idx < 2 and guard < 120 * 20:
		guard += 1
		var c6 := fast_b.current()
		if absf(fast_b.clock - c6.time) < 0.006:
			fast_b.gesture(c6.dir)
			if fast_b.idx == 1:
				a0 = fast_b.theta
		fast_b.update(DT)
	check(fast_b.theta - a0 < PI + 0.1, "the next move comes half a turn later (%.0f°)" % rad_to_deg(fast_b.theta - a0))

	print("drawing a shape takes time")
	var sb2 := Game.make_event("bars", 9, 1) as BarsEvent       # starts with a loop (Soleil)
	check(sb2.current().dir == "shape_o", "bars level 10 starts with a loop")
	sb2.clock = sb2.cards[0].time
	sb2.stroke_begin()
	for _i in 90:
		sb2.update(DT)
	sb2.gesture("shape_o")
	check(sb2.idx == 1 and sb2.e_score == 10.0, "bars: a loop started in the arc counts even if it ends after")
	var late := Game.make_event("bars", 9, 1) as BarsEvent
	late.clock = late.cards[0].time + 0.5
	late.stroke_begin()
	late.gesture("shape_o")
	check(late.idx == 0 and late.e_score < 10.0, "but one started outside is not on time")
	var fl := Game.make_event("floor", 9, 1) as FloorEvent
	var ci := 0
	while fl.cards[ci].dir != "shape_o":
		ci += 1
	for k2 in ci:
		fl.cards[k2].done = true
	fl.idx = ci
	fl.clock = fl.cards[ci].time
	fl.stroke_begin()
	fl.clock += 0.5
	fl.update(DT)
	fl.gesture("shape_o")
	check(fl.cards[ci].done and not fl.cards[ci].missed and is_equal_approx(fl.e_score, 10.0), "floor: a loop started on the beat is on the beat")

	print("rhythm")
	for app: String in ["vault", "bars", "floor", "beam"]:
		for diff: int in 4:
			for lv: int in 10:
				var ry := Game.make_event(app, lv, diff)
				var on_beat := true
				var ordered := true
				play_well(ry)
				var n2 := 0
				for c7: Dictionary in ry.cards:
					if app == "vault" and c7.kind == "board":
						continue
					on_beat = on_beat and absf(c7.time / ry.beat - roundf(c7.time / ry.beat)) < 0.001
					if n2 > 0:
						ordered = ordered and c7.time - ry.cards[ry.cards.find(c7) - 1].time >= ry.beat * 1.99
					n2 += 1
				if not (on_beat and ordered and is_equal_approx(ry.e_score, 10.0) and is_equal_approx(ry.d_score, ry.best_d)):
					check(false, "%s level %d, %s: on whole beats, two apart at least, playable (E %.1f)" % [app, lv + 1, Rules.DIFFS[diff].name, ry.e_score])
	check(true, "all 160 routines checked: every move on a whole beat, two beats apart at least")
	for app: String in ["bars", "floor", "beam"]:
		var off := Game.make_event(app, 1, 1)
		while off.clock < off.cards[0].time + off.perfect_window() + 0.03:
			off.update(DT)
		off.gesture(off.cards[0].dir)
		check(off.idx == 1 and is_equal_approx(off.e_score, 9.9) and off.streak == 0, app + ": a little late counts, for −0,1")
	var bs := Game.make_event("beam", 9, 1) as BeamEvent
	var far := 0.0
	var seen := 0
	while bs.idx < bs.cards.size() and not bs.is_done():
		var c8 := bs.current()
		if absf(bs.clock - c8.time) < 0.006:
			far = maxf(far, absf(bs.s - c8.s))
			seen += 1
			bs.gesture(c8.dir)
		bs.update(DT)
	check(seen == bs.cards.size() and far < 3.0, "beam: she is on each spot on its beat (%.1f off at most)" % far)
	var sr := Game.make_event("vault", 9, 1) as VaultEvent
	sr.tap(400.0)
	while not sr.musical():
		sr.v = 130.0
		if absf(sr.x - VaultEvent.BOARD_X) < 3.0:
			sr.gesture("U")
		sr.update(DT)
	check(sr.song_cue and sr.clock < 0.02, "vault: the take-off starts the song")
	check(is_equal_approx(sr.cards[3].time - sr.cards[2].time, 1.5 * sr.beat), "a slow run leaves less time for each figure")
	play_well(sr)
	check(is_equal_approx(sr.d_score, sr.best_d) and not sr.fell, "but it can still be done")

	print("slow motion")
	var sv := Game.make_event("vault", 0, 1) as VaultEvent
	sv.tap(400.0)
	check(not sv.in_window(), "vault: no slow motion during the run-up")
	sv.x = VaultEvent.BOARD_X
	check(sv.in_window(), "vault: slow motion on the springboard")
	for app: String in ["bars", "beam", "floor"]:
		var sm := Game.make_event(app, 0, 1)
		sm.clock = sm.cards[0].time
		check(sm.timing_ok() and not sm.in_window(), app + ": none on the beat (it follows the music)")
	check(Rules.DIFFS[0].slowmo < Rules.DIFFS[3].slowmo, "more slow motion in Facile than in Très difficile")

	print("stars and the wardrobe")
	var w := Rules.fresh()
	check(Wardrobe.stars(w) == 0, "a fresh start has no star")
	for kind: String in ["outfit", "hair"]:
		check(Wardrobe.is_open(w, Wardrobe.item(kind, w[kind])), "what she wears at first is free (%s)" % kind)
	check(Wardrobe.item("outfit", "inconnu").id == "uni", "an unknown outfit falls back to the plain one")
	w.best.vault = [0.94 * (Rules.max_d("vault", 0) + 10.0), null, 0.75 * (Rules.max_d("vault", 2) + 10.0)]
	check(Wardrobe.stars(w) == 4, "gold is 3 stars, bronze 1, an unplayed level 0")
	# the game played once, each level just good enough to open the next
	for a: Dictionary in Rules.APPS:
		w.best[a.id] = []
		for lv in Rules.levels_of(a.id).size() - 1:
			w.best[a.id].append(Rules.target(a.id, lv))
	var all_open := true
	for it: Dictionary in Wardrobe.ITEMS:
		all_open = all_open and Wardrobe.is_open(w, it)
	check(all_open, "opening every level is enough for the whole wardrobe (%d stars)" % Wardrobe.stars(w))
	var got := Wardrobe.opened(4, 9)
	check(got.size() == 2 and got[0].id == "noeud" and got[1].id == "pois", "going from 4 to 9 stars opens two items")
	check(Wardrobe.next_item(1000).is_empty() and Wardrobe.next_item(0).id == "rayures", "the next item to win")
	check(Rules.new_figures("vault", 5) == PackedStringArray(["Double salto"]), "level 6 of the vault brings the double salto")
	check(Rules.new_figures("vault", 4).is_empty(), "a twist to the left is not a new figure")
	for it2: Dictionary in Wardrobe.items("outfit"):
		check((Wardrobe.texture(it2.id, Color(w.color)) == null) == (it2.id == "uni"), "cloth of " + it2.name)

	print("saves")
	for p: String in [SAVE, SAVE + ".tmp", SAVE + ".bak"]:
		DirAccess.remove_absolute(p)
	check(Rules.load_game(SAVE) == Rules.fresh(), "no save is a fresh start")
	var s := Rules.fresh()
	s.unlocked.beam = 4
	s.best.beam = [19.5, 18.0]
	s.diff = 3
	s.outfit = "pois"
	check(Rules.save_game(s, SAVE), "save works")
	check(Rules.save_game(s, SAVE), "saving again keeps the previous one as a backup")
	var back := Rules.load_game(SAVE)
	check(back.unlocked.beam == 4 and back.diff == 3 and back.best.beam.size() == 2 and back.outfit == "pois", "and loads back")
	var fw := FileAccess.open(SAVE, FileAccess.WRITE)
	fw.store_string("{\"diff\": 2, \"unl")
	fw.close()
	check(Rules.load_game(SAVE).diff == 3, "a half-written save falls back to the backup")

	print("fails: ", fails)
	quit(1 if fails > 0 else 0)
