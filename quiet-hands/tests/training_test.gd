extends SceneTree
## Each training mission is won through real inputs only, by following its coach steps in order:
## every step's condition comes true, and the mission ends in a win. Proves the tutorials work
## and that a beginner doing what the coach says can finish them.

var s: Sim
var seen := {}
var fails := 0
var trace := false


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func guard(id: String) -> Sim.Guard:
	for g in s.guards:
		if g.id == id:
			return g
	return null


func tick() -> void:
	s.step()
	Missions.note(s, seen)
	for e in s.events:
		if e[0] in ["startle", "shout"]:
			for g in s.guards:
				if g.pos == e[1]:
					print("     %.2f %s %s (%s) agent %d point %s from %s %s" % [s.clock, g.id, e[0], g.startle_cause, g.startle_agent, g.point, g.pos, Sim.STATE_NAMES[g.state]])
	if s.result == "failed" and not trace:
		trace = true
		push_error("failed at %.2f: %s" % [s.clock, s.fail_reason])
		for a in s.agents:
			print("     %s at %s hp %d" % [Sim.NAMES[a.idx], a.pos, a.hp])
		for g in s.guards:
			print("     %s %s at %s facing %s" % [g.id, Sim.STATE_NAMES[g.state], g.pos, g.facing])


func use(i: int) -> void:
	if s.active != i:
		s.act("switch", i)
		tick()


## Walks the active-to-be character through points (sneaking, or running). False if stuck.
func walk(i: int, pts: Array, run := false) -> bool:
	use(i)
	var a := s.agents[i]
	for p in pts:
		var stuck := 0
		var last := a.pos
		while a.pos.distance_to(p) > 0.25 and s.result == "" and a.in_play():
			var d: Vector2 = (p - a.pos)
			s.move = d.normalized() * (1.0 if run else 0.5 * minf(1.0, d.length() / 0.6 + 0.3))
			tick()
			stuck = stuck + 1 if a.pos.distance_to(last) < 0.001 else 0
			last = a.pos
			if stuck > 30:
				s.move = Vector2.ZERO
				print("     stuck: %s at %s going to %s" % [Sim.NAMES[i], a.pos, p])
				return false
		if not a.in_play() or s.result != "":
			s.move = Vector2.ZERO
			return a.aboard
	s.move = Vector2.ZERO
	return true


func hold(i: int, kind: String) -> bool:
	use(i)
	var c := s.context(s.agents[i])
	if c.get("kind", "") != kind:
		print("     no '%s' here for %s (have %s) at %s" % [kind, Sim.NAMES[i], c, s.agents[i].pos])
		return false
	s.act("use")   # one tap: it runs to the end by itself
	for k in int(c.need * 60.0) + 4:
		tick()
	return true


func wait_until(cond: Callable, limit := 90.0) -> bool:
	var t := 0.0
	while not cond.call() and t < limit and s.result == "":
		tick()
		t += Sim.DT
	return cond.call()


func start(id: String) -> void:
	s = Sim.new(id)
	seen = {}
	trace = false
	print("-- ", s.mission.title)
	check(s.agents.filter(func(a): return a.in_play()).size() == s.mission.squad.size(), "only %s in play" % s.mission.who)


## Checks that the coach is at step k (0-based) right now.
func coach_at(k: int, what: String) -> void:
	var steps: Array = s.mission.coach
	var at := -1
	for i in steps.size():
		if not Missions.done(steps[i].done, s, seen):
			at = i
			break
	check(at == k, "coach step %d/%d: %s (coach at %d)" % [k + 1, steps.size(), what, at + 1])


func aim_release(dir: Vector2, length := 1.0) -> void:
	s.act("aim", dir.normalized(), length)
	tick()
	s.act("release")
	tick()


func wren() -> void:
	start("wren")
	var t1 := guard("T1")
	var t2 := guard("T2")
	var w := s.agents[Sim.WREN]
	coach_at(0, "move")
	check(walk(Sim.WREN, [Vector2(6, 31.5), Vector2(9.5, 29.4)]), "Wren sneaks up behind the sentry")
	coach_at(1, "get behind the guard")
	check(walk(Sim.WREN, [Vector2(11.8, 29.1)]), "within reach")
	coach_at(2, "knife")
	s.act("knife")
	tick()
	check(t1.state == Sim.DEAD and s.takedowns == 1, "takedown from behind")
	for k in 30:
		tick()
	coach_at(3, "pick up the body")
	check(hold(Sim.WREN, "pickup"), "picks up the body")
	coach_at(4, "hide it in a bush")
	check(walk(Sim.WREN, [Vector2(10.2, 33.9)]), "carries it to the bush")
	check(hold(Sim.WREN, "drop") and t1.body_hidden, "and hides it")
	coach_at(5, "vault")
	check(walk(Sim.WREN, [Vector2(10.6, 27.2)]), "waits in the tall grass")
	check(wait_until(func(): return t2.route_i == 0 and t2.wait_t > 0.0 and t2.pos.y > 22.0, 60.0), "for the walker to come back south")
	check(wait_until(func(): return t2.route_i == 1 and t2.pos.y < 22.2, 60.0), "and turn north again")
	check(walk(Sim.WREN, [Vector2(5, 26.2)]), "reaches the cliff wall")
	check(hold(Sim.WREN, "vault"), "vaults it")
	coach_at(6, "second guard")
	while w.pos.distance_to(t2.pos) > 1.8 and s.result == "":
		s.move = (t2.pos - w.pos).normalized() * 0.5
		tick()
	s.move = Vector2.ZERO
	s.act("knife")
	tick()
	check(t2.state == Sim.DEAD and s.takedowns == 2, "takes the walker from behind")
	coach_at(7, "reach the flag")
	check(walk(Sim.WREN, [Vector2(5, 16.2)]) and hold(Sim.WREN, "vault"), "vaults the second wall")
	walk(Sim.WREN, [s.mission.flag])
	check(s.result == "won", "TRAINING 1 DONE in %.1f s" % s.clock)
	var f := FileAccess.open("user://wren_tape.bin", FileAccess.WRITE)
	f.store_var(s.tape)
	f.close()
	coach_at(-1, "all steps done")


func keeper() -> void:
	start("keeper")
	var k1 := guard("K1")
	var k2 := guard("K2")
	coach_at(0, "walk to the door")
	check(walk(Sim.KEEPER, [Vector2(56, 14.6)]), "Keeper walks to the lighthouse door")
	coach_at(1, "climb")
	check(hold(Sim.KEEPER, "climb") and s.agents[Sim.KEEPER].perch, "climbs up")
	coach_at(2, "mark")
	s.act("tap")
	tick()
	check(k1.marked_t > 0.0 or k2.marked_t > 0.0, "marks a guard")
	coach_at(3, "fire")
	var a := s.agents[Sim.KEEPER]
	for g in [k1, k2]:
		# one tap on FIRE; tap again until it's on this guard; he fires once steady
		s.act("fire")
		tick()
		var n := 0
		while a.auto_target != g.idx and n < 4:
			s.act("fire")
			tick()
			n += 1
		for i in 50:
			tick()
		check(g.state == Sim.DEAD, "shoots %s from the top with taps (%.1f m)" % [g.id, a.pos.distance_to(g.pos)])
		if g == k1:
			coach_at(4, "second guard")
	check(s.result == "won", "TRAINING 2 DONE in %.1f s" % s.clock)


func fuse() -> void:
	start("fuse")
	var f := s.agents[Sim.FUSE]
	coach_at(0, "lie flat")
	s.act("prone")
	tick()
	check(f.flat, "lies flat")
	coach_at(1, "crawl")
	var p0 := f.pos
	s.move = Vector2(1, 0)
	for k in 30:
		tick()
	s.move = Vector2.ZERO
	check(f.flat and f.pos.x > p0.x + 0.3, "crawls while lying down")
	s.act("prone")
	tick()
	coach_at(2, "cut the fence")
	s.act("touch", "cut", 15)   # a touch on the fence panel at (22, 7.25)
	wait_until(func(): return s.fences[15][2], 20.0)
	check(s.fences[15][2], "touches the fence: she walks there and cuts it")
	coach_at(3, "throw")
	s.agents[Sim.FUSE].facing = Vector2(-1, 0.3).normalized()
	aim_release(Vector2(-1, 0.3), 0.55)   # what a tap on THROW does: ahead of her
	for k in 40:
		tick()
	check(seen.has("bang"), "throws a firecracker")
	coach_at(4, "plant")
	s.act("touch", "plant", 0)
	wait_until(func(): return s.charge_planted or s.result != "", 20.0)
	check(s.charge_planted, "touches the mast: she walks there and plants the charge")
	coach_at(5, "get clear")
	check(walk(Sim.FUSE, [Vector2(23.2, 7.0), Vector2(21.5, 7.4)]) and walk(Sim.FUSE, [Vector2(20, 6.6), Vector2(14, 5.6)], true), "sneaks out and runs clear")
	wait_until(func(): return s.result != "", 40.0)
	check(s.result == "won", "TRAINING 3 DONE in %.1f s" % s.clock)
	var tf := FileAccess.open("user://fuse_tape.bin", FileAccess.WRITE)
	tf.store_var(s.tape)
	tf.close()


func _initialize() -> void:
	print("Quiet Hands training test (each tutorial, real inputs, coach steps in order)")
	wren()
	keeper()
	fuse()
	print("training test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
