extends SceneTree
## A scripted player wins level 1 through real inputs only (stick, switches, aims, taps and holds,
## no teleporting): the quiet cliff route from the design doc. Proves the level can be won and
## guards the route against layout or rule changes.
##   Keeper slips along the shore rocks to the jetty and waits.
##   Wren vaults the first cliff wall, takes G1 from behind, drops him into the sea, waits.
##   Fuse goes up behind the hedges, cuts the back fence, plants behind G3, and everyone runs for
##   the boat when the mast blows.

var s: Sim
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
	s.holding = true
	for k in int(c.need * 60.0) + 3:
		tick()
	s.holding = false
	tick()
	return true


func wait_until(cond: Callable, limit := 90.0) -> bool:
	var t := 0.0
	while not cond.call() and t < limit and s.result == "":
		tick()
		t += Sim.DT
	return cond.call()


func _initialize() -> void:
	print("Quiet Hands route test (cliff route, real inputs)")
	s = Sim.new()
	var g1 := guard("G1")
	var g7 := guard("G7")

	# Keeper along the shore rocks to the jetty end of the shore
	check(walk(Sim.KEEPER, [Vector2(9, 37.3), Vector2(52.5, 37.3)]), "Keeper slips along the shore to the jetty")
	check(s.result == "" and not s.alarm, "unseen (%.1f s)" % s.clock)

	# Wren: wait for G1 to turn north, vault the wall, catch him from behind
	check(walk(Sim.WREN, [Vector2(5, 34.2)]), "Wren waits among the cove rocks")
	check(wait_until(func(): return g1.route_i == 1 and g1.pos.y < 22.5), "G1 walks north, his back to the cove")
	check(walk(Sim.WREN, [Vector2(5, 26.2)]), "Wren reaches the first cliff wall")
	check(hold(Sim.WREN, "vault"), "Wren vaults the wall")
	use(Sim.WREN)
	var w := s.agents[Sim.WREN]
	while w.pos.distance_to(g1.pos) > 1.8 and s.result == "":
		if s.context(w).get("kind", "") == "vault" and w.pos.y > 16.0 and g1.pos.y < 15.0:
			s.move = Vector2.ZERO
			check(hold(Sim.WREN, "vault"), "Wren vaults the second wall behind G1")
		s.move = (g1.pos - w.pos).normalized() * 0.5
		tick()
	s.move = Vector2.ZERO
	s.act("aim", (g1.pos - w.pos).normalized(), 1.0)
	tick()
	s.act("release")
	tick()
	check(g1.state == Sim.DEAD, "takedown on G1 from behind")
	for k in 30:
		tick()
	check(hold(Sim.WREN, "pickup"), "Wren picks up the body")
	check(walk(Sim.WREN, [Vector2(0.8, w.pos.y)]), "carries it to the cliff edge")
	check(hold(Sim.WREN, "drop") and g1.body_hidden, "and drops it into the sea")
	check(walk(Sim.WREN, [Vector2(5, 14.7)]) and hold(Sim.WREN, "vault"), "Wren vaults back over the walls")
	check(walk(Sim.WREN, [Vector2(5, 24.3)]) and hold(Sim.WREN, "vault"), "both of them")
	check(walk(Sim.WREN, [Vector2(5, 34.2), Vector2(9, 37.3), Vector2(50.5, 37.3)]), "and slips along the shore to wait by the jetty")

	# Fuse up behind the hedges to the back fence
	check(walk(Sim.FUSE, [Vector2(10.6, 33), Vector2(10.6, 11), Vector2(14, 6.0), Vector2(17.5, 6.0)]), "Fuse goes up behind the hedges to the generator hut")
	check(s.result == "" and not s.alarm, "unseen (%.1f s)" % s.clock)
	check(wait_until(func(): return g7.route_i == 0 and g7.pos.distance_to(Level.OFFICER_DOOR) < 0.5), "waits behind the hut for the officer to go back to the barracks")
	check(walk(Sim.FUSE, [Vector2(20, 6.6), Vector2(21.5, 7.2)]), "goes to the back fence")
	check(hold(Sim.FUSE, "cut"), "cuts the back fence")
	var g4 := guard("G4")
	check(walk(Sim.FUSE, [Vector2(23.2, 7.0), Vector2(24.5, 3.5)]), "slips through the gap")
	s.act("tap")
	tick()
	check(s.agents[Sim.FUSE].flat, "and lies flat inside the fence (hidden beyond 5 m)")
	# the officer looks into the compound from the gate and the courtyard pair from the lamppost:
	# go while he is at the hut or walking back, and the pair are walking away from the lamppost
	check(wait_until(func(): return (g7.route_i == 2 or (g7.route_i == 0 and g7.pos.distance_to(Level.OFFICER_DOOR) > 3.0)) and g4.route_i == 1, 180.0),
		"waits for the officer and the courtyard pair to look elsewhere")
	s.act("tap")
	tick()
	check(walk(Sim.FUSE, [Vector2(29.3, 6.2)]), "slips in behind the mast sentry")
	check(hold(Sim.FUSE, "plant") and s.charge_planted, "plants the charge")
	check(walk(Sim.FUSE, [Vector2(23.2, 7.0), Vector2(21.5, 7.4), Vector2(20, 6.4), Vector2(14, 6.0)]), "sneaks back out past the hut (running would be heard)")
	check(walk(Sim.FUSE, [Vector2(10.6, 12), Vector2(10.6, 33), Vector2(11, 37.3), Vector2(30, 37.3)], true), "runs clear of the mast, down to the shore")
	check(walk(Sim.FUSE, [Vector2(48.5, 37.3)]), "and sneaks past the gunner")
	wait_until(func(): return s.mast_down, 40.0)
	check(s.mast_down and s.result == "", "the mast blows, nobody hurt (%.1f s)" % s.clock)

	# everyone to the boat
	check(walk(Sim.KEEPER, [Vector2(55, 37.4), Level.BOARD_POINT], true) and s.agents[Sim.KEEPER].aboard, "Keeper boards")
	check(walk(Sim.WREN, [Vector2(55, 37.4), Level.BOARD_POINT], true) and s.agents[Sim.WREN].aboard, "Wren boards")
	check(walk(Sim.FUSE, [Vector2(55, 37.4), Level.BOARD_POINT], true), "Fuse boards")
	check(s.result == "won", "MISSION COMPLETE in %.2f s" % s.clock)
	check(not s.alarm_before_mast and s.bodies_found == 0, "a silent run: no siren before the mast, no body found")
	# the same tape replayed gives the same run (ghosts and replays are possible)
	var r := Sim.new()
	for rec in s.tape:
		r.step_from(rec)
	check(r.result == "won" and r.digest() == s.digest(), "replaying the recorded inputs gives the same run")
	var f := FileAccess.open("user://route_tape.txt", FileAccess.WRITE)
	f.store_string(var_to_str(s.tape))
	f.close()
	var m := s.summary()
	print("     ", m)
	print("route test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
