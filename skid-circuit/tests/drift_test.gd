extends SceneTree
## Drift mode, headless:
##   godot --headless --path . --script tests/drift_test.gd
## The scoring rules (a slide scores, a quick second slide links and multiplies, a pause banks the
## chain, a wall or the grass loses it), the medal targets, and the drifting keyboard driver on
## every circuit: it must score and its score must sit between bronze and gold, so the medals are
## reachable but gold asks for more than a driver who loses a chain in most bends.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	rules()
	var ratios := []
	for def in Tracks.ALL:
		ratios.append(run(def))
	ratios.sort()
	var med: float = ratios[ratios.size() / 2]
	check(med > 0.6 and med < 1.6, "the keyboard drifter's median score is about the silver target (%.2f x silver)" % med)
	print("\n%s" % ("all checks passed" if fails == 0 else "%d check(s) failed" % fails))
	quit(1 if fails > 0 else 0)


func _car(slip: float, speed: float) -> Sim.Car:
	var c := Sim.Car.new()
	c.body_slip = slip
	c.s = speed
	c.surface = "road"
	return c


func rules() -> void:
	var d := Drift.new()
	var c := _car(0.6, 28.0)
	var ev := []
	for i in 60:
		ev.append_array(d.step(c, 1.0 / 60.0))
	check(d.chain > 50.0 and d.score == 0, "a second of slide fills the chain (%.0f) without banking it" % d.chain)
	var straight := _car(0.0, 28.0)
	for i in 30:
		ev.append_array(d.step(straight, 1.0 / 60.0))
	for i in 30:
		ev.append_array(d.step(c, 1.0 / 60.0))
	check(d.mult == 2 and ev.any(func(e): return e.type == "link"), "a slide within the grace links: x%d" % d.mult)
	var chain := d.pending()
	for i in roundi((Drift.GRACE + 0.1) * 60.0):
		ev.append_array(d.step(straight, 1.0 / 60.0))
	check(d.score == chain and d.chain == 0.0, "after the grace the chain banks chain x multiplier (%d)" % d.score)
	# a long unbroken slide adds to the multiplier by itself
	var d2 := Drift.new()
	for i in roundi(Drift.HOLD_STEP * 2.0 * 60.0 + 2):
		d2.step(c, 1.0 / 60.0)
	check(d2.mult == 3, "a slide held %.0f s reaches x3 (x%d)" % [Drift.HOLD_STEP * 2.0, d2.mult])
	# a bigger angle and more speed score more
	var a := Drift.new()
	var b := Drift.new()
	for i in 60:
		a.step(_car(0.3, 20.0), 1.0 / 60.0)
		b.step(_car(0.7, 32.0), 1.0 / 60.0)
	check(b.chain > a.chain * 1.8, "more angle and speed score more (%.0f vs %.0f)" % [b.chain, a.chain])
	# a wall loses the chain
	var w := Drift.new()
	for i in 60:
		w.step(c, 1.0 / 60.0)
	c.knocks += 1
	var lost := w.step(c, 1.0 / 60.0)
	check(w.chain == 0.0 and w.score == 0 and lost.any(func(e): return e.type == "lost" and e.why == "wall"), "a wall loses the chain")
	# the grass: a dropped wheel is forgiven, staying off loses it
	var g := Drift.new()
	var cg := _car(0.6, 28.0)
	for i in 60:
		g.step(cg, 1.0 / 60.0)
	cg.surface = "grass"
	for i in roundi(Drift.GRASS_GRACE * 60.0 * 0.5):
		g.step(cg, 1.0 / 60.0)
	check(g.chain > 0.0, "a moment on the grass keeps the chain")
	for i in roundi(Drift.GRASS_GRACE * 60.0):
		g.step(cg, 1.0 / 60.0)
	check(g.chain == 0.0 and g.lost == 1, "staying on the grass loses it")
	# too slow or too straight doesn't count
	var z := Drift.new()
	for i in 60:
		z.step(_car(0.1, 30.0), 1.0 / 60.0)
		z.step(_car(0.6, 6.0), 1.0 / 60.0)
	check(z.chain == 0.0, "a wobble or a slow spin scores nothing")
	var tg := Drift.targets(Tracks.ALL[0])
	check(tg[0] < tg[1] and tg[1] < tg[2], "medal targets rise bronze < silver < gold %s" % str(tg))


## The drifting keyboard driver (Drift.bot_key with a human's 0.15 s reaction) runs two laps.
func run(def: Dictionary) -> float:
	var t := Sim.build_track(def)
	var tuning: Dictionary = Sim.HANDLING[Drift.LEVEL].duplicate()
	tuning.merge(Drift.TUNING, true)
	var o := {"rivals": 0, "mode": "drift", "laps": Drift.LAPS, "player_slot": 0, "tuning": tuning}
	var cls := Sim.track_class(def)
	o.car_class = cls
	o.player_model = Sim.CLASS_MODELS[cls][0]
	var race := Sim.make_race(t, o)
	var p := race.cars[0]
	var d := Drift.new()
	var queue := []
	var decide := 0.0
	var key := 0.0
	var finished := false
	while race.time < 400.0 and not finished:
		if race.time >= decide:
			decide = race.time + 1.0 / 12.0
			queue.append([race.time + 0.15, Drift.bot_key(t, p)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			key = queue.pop_front()[1]
		p.in_steer = key
		for e in Sim.step_race(race, 1.0 / 60.0):
			finished = finished or (e.type == "finish" and e.car == p)
		if p.lap >= 1 and not p.finished and race.time > 0.0:
			d.step(p, 1.0 / 60.0)
		p.hit = 0.0
	d.bank()
	var tg := Drift.targets(def)
	check(finished and d.score > 0 and d.score < tg[2],
		"%s: two laps in %.0f s, %d points (bronze %d, gold %d), %.0f s sliding, %d chains lost" % [def.name, race.time, d.score, tg[0], tg[2], d.drift_time, d.lost])
	return float(d.score) / tg[1]
