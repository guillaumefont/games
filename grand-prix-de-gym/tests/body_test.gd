extends SceneTree
## The 3D side: the gymnast follows every apparatus's poses without NaNs or jumps, lands on the
## floor, falls as a ragdoll that comes to rest on the mat; the arena's markers and the music.
##   godot --headless --path . --script tests/body_test.gd

const DT := 1.0 / 60.0

var fails := 0
var kind := "vault"                ## read by the ground callable (lambdas copy locals)


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _initialize() -> void:
	var arena := Arena.new()
	root.add_child(arena)
	var g := Gymnast.new()
	root.add_child(g)
	g.ground = func(x: float, z: float, py: float) -> float: return arena.ground_y(kind, x, z, py)
	await process_frame

	print("every apparatus, played well")
	for app: String in ["vault", "bars", "floor", "beam"]:
		kind = app
		var ev := Game.make_event(app, 9, 1)
		var ok := true
		var max_jump := 0.0
		var last := Vector3.INF
		var steps := 0
		var sink := 0.0
		while not ev.is_done() and steps < 60 * 60:
			steps += 1
			var cd := ev.current()
			# coarse bot (60 fps): good enough to drive every pose
			if ev is VaultEvent:
				var v := ev as VaultEvent
				if v.phase in ["ready", "run"]:
					v.tap(400.0)
					if v.phase == "run" and absf(v.x - VaultEvent.BOARD_X) < 8.0:
						v.gesture("U")
			if ev.musical() and not cd.is_empty() and not cd.done and ev.timing_ok() and ev.clock >= cd.time - 0.01:
				ev.gesture(cd.dir)
			ev.update(DT)
			arena.update(ev, steps * DT)
			g.apply(ev.pose(), DT)
			if ev.pose().type != "ragdoll":
				sink = maxf(sink, g.foot_depth(g.sole_y() + 0.06))
			var p := g.pelvis_pos()
			ok = ok and finite(p)
			if last != Vector3.INF:
				max_jump = maxf(max_jump, p.distance_to(last))
			last = p
		check(ok, app + ": the body stays finite")
		check(sink < 0.01, app + ": her feet never go into the mats, the beam or the floor (deepest %.3f m)" % sink)
		check(max_jump < 0.5, app + ": no jump of the body between frames (max %.2f m)" % max_jump)
		for _i in 90:
			g.apply(ev.pose(), DT)
		var feet := minf((g.marks.ftL as Node3D).global_position.y, (g.marks.ftR as Node3D).global_position.y)
		check(absf(feet - arena.ground_y(app, g.pelvis_pos().x, 0.0, 9.0)) < 0.08, app + ": she ends standing on the floor (feet at %.2f m)" % feet)

	print("every figure, frame by frame")
	kind = "floor"
	for name: String in Moves.MOVES:
		var rows: Array = Moves.MOVES[name]
		var order := true
		for i in range(1, rows.size()):
			order = order and rows[i][0] > rows[i - 1][0]
		check(order and rows[0][0] == 0.0 and rows[-1][0] == 1.0 and fposmod(rows[-1][2], 360.0) == 0.0, name + ": runs from 0 to 1 and ends upright")
		var f := Gymnast.new()
		root.add_child(f)
		f.ground = g.ground
		var hands := INF
		var slide := 0.0
		var held := -1
		var last_at := Vector3.ZERO
		for n in 61:
			f.apply(Moves.ground(name, n / 60.0, Vector2.ZERO, Vector2(1.1, 0.0), 0.0), DT)
			var pts := f.contacts()
			hands = minf(hands, minf(pts[2].y, pts[3].y))
			if f._mode == "Fplant":
				if held == f._plant:
					slide = maxf(slide, Vector2(pts[held].x - last_at.x, pts[held].z - last_at.z).length())
				held = f._plant
				last_at = pts[held]
			else:
				held = -1
		if name in ["roundoff", "flicflac", "handspring", "cartwheel"]:
			check(hands < 0.07, name + ": her hands are on the floor (%.3f m)" % hands)
		check(slide < 0.03, name + ": the foot or hand that holds her doesn't slide (max %.3f m a frame)" % slide)
		f.queue_free()

	print("the floor routines stay on the square")
	for lv in 10:
		var fe := Game.make_event("floor", lv, 1) as FloorEvent
		var out := 0.0
		for c: Dictionary in fe.cards:
			out = maxf(out, maxf(maxf(absf(c.at.x), absf(c.at.y)), maxf(absf(c.to.x), absf(c.to.y))))
		check(out < FloorEvent.HALF * Gymnast.SF, "level %d: at most %.2f m from the centre" % [lv + 1, out])

	print("her hands hold the bar")
	kind = "bars"
	for key: String in ["tour", "soleil", "pirouette"]:
		var fb := Game.make_event("bars", 0, 1, [key, key, key, "sortie"]) as BarsEvent
		var key_dir: String = Rules.MOVES[key].dir
		var both := 0.0
		var one := 0.0
		for _i in 300:
			if fb.idx < 3 and not fb.armed and fb.can_arm():
				fb.input(key_dir)
			fb.update(DT)
			if fb.idx == 3 and fb.anim.is_empty():
				break
			var pose := fb.pose()
			g.apply(pose, DT)
			var bar := Vector2(Gymnast.x3(fb.bar_pos().x), Gymnast.y3(fb.bar_pos().y))
			var far: Array[float] = []
			for i in 2:
				var h := g.elbows[i].global_transform * Gymnast.GRIP
				far.append(Vector2(h.x, h.y).distance_to(bar))
			if _i > 30:
				one = maxf(one, minf(far[0], far[1]))
				if fb.anim.get("type", "") != "vrille":
					both = maxf(both, maxf(far[0], far[1]))
		check(one < 0.05 and both < 0.03, "%s: always held by a hand (%.3f m), by both outside the twist (%.3f m)" % [key, one, both])

	print("a fall from the bars")
	kind = "bars"
	var bars := Game.make_event("bars", 0, 1) as BarsEvent
	var steps := 0
	while bars.pose().type != "ragdoll" and steps < 60 * 30:
		steps += 1
		bars.update(DT)
		g.apply(bars.pose(), DT)
	check(bars.fell, "three late passes: she lets go")
	for _i in 240:
		g.apply(bars.pose(), DT)
	var pel := g.pelvis_pos()
	check(finite(pel) and pel.y < 0.45 and pel.y > 0.1, "the ragdoll comes to rest on the mat (pelvis at %.2f m, x %.2f, z %.2f, kind %s, ground %.2f)" % [pel.y, pel.x, pel.z, kind, arena.ground_y(kind, pel.x, pel.z, 9.0)])
	check(not g.body.visible and g.rag.visible, "the ragdoll replaces the body")
	g.apply(Moves.still(Moves.shape("side"), Gymnast.x3(120.0), 0.0, 0.0), DT)
	check(g.body.visible and not g.rag.visible, "and the body comes back after")

	print("arena")
	kind = "beam"
	var beam := Game.make_event("beam", 9, 1) as BeamEvent
	arena.show_only("beam")
	arena.update(beam, 0.0)
	check(arena.marks.size() == beam.cards.size(), "one marked spot on the beam per figure")
	check(arena.groups.beam.visible and not arena.groups.vault.visible, "only the chosen apparatus shows")

	print("music")
	var m := Music.new()
	root.add_child(m)
	await process_frame
	var n := Music.render("square", 440.0, 0.2, 0.1)
	var peak := 0.0
	for x: float in n:
		peak = maxf(peak, absf(x))
	check(n.size() == int(0.2 * Music.RATE) and peak > 0.05 and peak <= 0.1001, "a note is rendered at its volume")
	var drum := Music.render_drum("kick")
	check(drum.size() > 0, "drums render")
	m.start_song("floor", 0.5)
	check(m.step_frame(2) - m.step_frame(0) == int(0.5 * Music.RATE), "two eighths = one beat at the floor's tempo")
	check(Music.step_notes(Music.MOODS.beam, 0).size() >= 1 and Music.step_notes(Music.MOODS.floor, 0).size() > Music.step_notes(Music.MOODS.beam, 0).size(), "the beam's music has no drums")
	var thin := Music.step_notes(Music.MOODS.beam, 0, 0).size()
	check(Music.step_notes(Music.MOODS.beam, 0, 1).size() > thin and Music.step_notes(Music.MOODS.beam, 0, 2).size() > Music.step_notes(Music.MOODS.beam, 0, 1).size(), "moves in rhythm add instruments")
	check(Music.step_notes(Music.MOODS.run, 0).size() > 0, "a drum roll for the vault's run-up")
	m.set_enabled(false)
	check(not m.song, "sound off stops the music")

	print("fails: ", fails)
	quit(1 if fails > 0 else 0)
