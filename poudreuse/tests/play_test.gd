extends SceneTree
## Runs and challenges, node-free: the bot meets every piste's challenge, the same inputs
## give the same run, opening pistes one challenge at a time reaches the whole domain,
## steering turns the skier the right way, let go and the skis come back to the fall line,
## a tree means a fall and the skier stands up on the piste, and progress saves and loads.

const DT := 1.0 / 60.0

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func ride(d: Domain, p: Dictionary, input: Callable, limit := 400.0) -> Run:
	var r := Run.new(d, p)
	while not r.done and r.time < limit:
		r.step(DT, input.call(r))
	return r


func _initialize() -> void:
	var d := Domain.new()
	var bot := Bot.new()
	var progress := Progress.new()
	var order: Array = []
	# play the domain like a player would: any open piste not yet done
	for round in d.pistes.size():
		for p in d.pistes:
			if progress.is_open(p.id) and not progress.done.has(p.id):
				var r := ride(d, p, bot.steer)
				print("    %-10s %6.1f s  %s  falls %d  %s" % [p.id, r.time, r.status(), r.skier.crashes, "met" if r.success else "NOT met"])
				check(r.done and r.success, "the bot meets the challenge on %s" % p.id)
				check(not r.lost(), "%s is not marked lost when met" % p.id)
				progress.record(r)
				order.append(p.id)
	check(progress.open.size() == d.pistes.size(), "the whole domain opens, in the order %s" % ", ".join(order))
	# jumps: the green piste's three kickers send the skier flying
	var jr := Run.new(d, d.piste("marmottes"))
	var jumps := 0
	var longest := 0.0
	while not jr.done:
		jr.step(DT, bot.steer(jr))
		for e in jr.events:
			if e[0] == "jump":
				jumps += 1
			elif e[0] == "land":
				longest = maxf(longest, e[1])
		jr.events.clear()
	check(jumps >= 3 and longest > 0.8 and longest < 3.0, "the kickers send the skier flying (%d jumps, longest %.1f s)" % [jumps, longest])
	# determinism
	var a := ride(d, d.pistes[0], bot.steer)
	var b := ride(d, d.pistes[0], bot.steer)
	check(a.time == b.time and a.skier.pos == b.skier.pos, "same inputs, same run")
	# steering: +1 is the skier's right (-x when facing down the slope)
	var p0: Dictionary = d.pistes[0]
	var s := Skier.at_gate(d, p0, 0.0)
	for k in 60:
		s.step(DT, 0.0)
	var x0 := s.pos.x
	var h0 := s.heading
	for k in 30:
		s.step(DT, 1.0)
	check(s.heading < h0 - 0.3 and s.pos.x < x0, "steer right turns the skier to their right (-x)")
	var away := absf(wrapf(s.heading - s.fall_line(), -PI, PI))
	for k in 120:
		s.step(DT, 0.0)
	var back := absf(wrapf(s.heading - s.fall_line(), -PI, PI))
	check(back < away * 0.3, "let go and the skis come back to the fall line (%.2f -> %.2f rad)" % [away, back])
	# speed: some, never too much
	var fast := 0.0
	var r2 := Run.new(d, p0)
	while not r2.done:
		r2.step(DT, bot.steer(r2))
		fast = maxf(fast, r2.skier.speed)
	check(fast > 15.0 and fast < 33.0, "top speed is believable (%d km/h)" % roundi(fast * 3.6))
	# trees: aim straight at one
	var tree := Vector2.INF
	for t in d.trees():
		if t.y > 450.0 and t.y < 550.0 and absf(t.x - Domain.center_x(p0, t.y)) < 50.0:
			tree = t
			break
	check(tree != Vector2.INF, "there is a tree near the first piste to ski into")
	var c := Skier.at_gate(d, p0, 0.0)
	c.place(tree + Vector2(0, -6))
	c.heading = 0.0
	c.speed = 12.0
	var fell := false
	for k in 60:
		c.step(DT, 0.0)
		c.heading = 0.0
		if c.crashed():
			fell = true
			break
	check(fell, "skiing into a tree is a fall")
	for k in int(Skier.CRASH_TIME * 60.0) + 2:
		c.step(DT, 0.0)
	check(not c.crashed() and absf(c.pos.x - Domain.center_x(d.nearest_piste(c.pos.x, c.pos.y), c.pos.y)) < 0.5, "after a fall the skier stands up on the nearest piste")
	# hands off: still gets down
	var idle := ride(d, p0, func(_r): return 0.0)
	check(idle.done, "hands off, the skier still reaches the village (%.0f s, %d falls)" % [idle.time, idle.skier.crashes])
	check(not idle.success and idle.lost(), "but hands off fails the slalom (%s)" % idle.status())
	# progressive steering: half a turn turns about half as fast as a full one
	var half := Skier.at_gate(d, p0, 0.0)
	var full := Skier.at_gate(d, p0, 0.0)
	for k in 20:
		half.step(DT, 0.5)
		full.step(DT, 1.0)
	var hh := absf(wrapf(half.heading - half.fall_line(), -PI, PI))
	var fh := absf(wrapf(full.heading - full.fall_line(), -PI, PI))
	check(hh > fh * 0.3 and hh < fh * 0.75, "half steering turns less than full steering (%.2f vs %.2f rad)" % [hh, fh])
	# free ride: from the lift's drop at the summit, every start gate can be reached
	for p in d.pistes:
		var f := Skier.new(d, Domain.SPAWN, 3.0)
		var through := {}
		for k in 60 * 40:
			var before := f.pos
			f.step(DT, bot.steer_free(f, d, p))
			through = d.gate_crossed(before, f.pos)
			if not through.is_empty() or f.pos.y > Domain.START_Z + 5.0:
				break
		check(not through.is_empty() and through.id == p.id, "from the summit the skier can ski through %s's start gate" % p.id)
	# saves
	var copy := Progress.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(progress.to_dict())))
	check(copy.open.size() == progress.open.size() and copy.done.size() == progress.done.size()
		and is_equal_approx(float(copy.best[p0.id]), float(progress.best[p0.id])), "progress saves and loads")
	print("play_test: ", "FAILED %d" % fails if fails else "all passed")
	quit(1 if fails else 0)
