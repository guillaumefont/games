extends SceneTree
## Headless tests of the rules (scripts/sim.gd) on level 1: senses, the shout window, takedowns,
## overwatch, the charge, the boat, determinism, and that the level itself holds together.

var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


func run(s: Sim, seconds: float) -> void:
	for i in int(seconds * 60.0):
		s.step()


func guard(s: Sim, id: String) -> Sim.Guard:
	for g in s.guards:
		if g.id == id:
			return g
	return null


## A sim with the squad parked out of everyone's way (the cove), clock started.
func fresh() -> Sim:
	var s := Sim.new()
	s.started = true
	return s


func _initialize() -> void:
	print("Quiet Hands rules test")

	# --- the level holds together
	var s := Sim.new()
	for a in s.agents:
		check(s._free(a, a.pos), "%s starts on free ground" % Sim.NAMES[a.idx])
	for g in s.guards:
		var inside := false
		for w in Level.WALKABLE:
			if (w as Rect2).has_point(g.pos):
				inside = true
		check(inside, "%s starts on land" % g.id)
	var perch := Level.PERCH
	check(perch.distance_to(guard(s, "G3").pos) <= Sim.AIM_MAX, "the lighthouse covers the mast sentry")
	check(perch.distance_to(Level.GATE) <= Sim.AIM_MAX, "the lighthouse covers the gate")
	check(perch.distance_to(Level.LAMPS[1][0]) <= Sim.AIM_MAX, "the lighthouse covers the courtyard")
	check(guard(s, "G3").pos.distance_to(guard(s, "G2").pos) < Sim.FAR and s.los(guard(s, "G3").pos, guard(s, "G2").pos), "G3 can see G2's post")

	# --- the world waits for the first touch
	s = Sim.new()
	var g4 := guard(s, "G4")
	var p0 := g4.pos
	run(s, 3.0)
	check(g4.pos == p0 and s.clock == 0.0, "nothing moves and the clock waits until the first input")
	s.move = Vector2(0, -0.3)
	s.step()
	check(s.started and s.clock > 0.0, "the first move starts the clock")

	# --- patrols on their own for 3 minutes: nobody notices the parked squad, nobody gets stuck
	s = fresh()
	var last := {}
	var moved := {}
	for g in s.guards:
		last[g.id] = g.pos
		moved[g.id] = 0.0
	for i in 180 * 60:
		s.step()
		for g in s.guards:
			moved[g.id] += g.pos.distance_to(last[g.id])
			last[g.id] = g.pos
	check(s.result == "" and not s.alarm, "3 minutes of patrols with the squad in the cove: no alarm")
	var calm := true
	for g in s.guards:
		if g.state != Sim.CALM:
			calm = false
			print("     ", g.id, " is ", Sim.STATE_NAMES[g.state])
	check(calm, "every guard still calm")
	for id in ["G1", "G4", "G5", "G7"]:
		check(moved[id] > 100.0, "%s keeps walking his route (%.0f m)" % [id, moved[id]])
	check(guard(s, "G4").pos.distance_to(guard(s, "G5").pos) < 15.0, "the courtyard pair stay in step")
	check(s.mines.size() == 5, "no guard walks into the minefield")

	# --- the same inputs give the same run
	var d := []
	for k in 2:
		s = Sim.new()
		for i in 1800:
			s.move = Vector2(0.4, -1.0).normalized() * (0.5 if i < 900 else 1.0) if i < 1500 else Vector2.ZERO
			if i == 600:
				s.act("switch", 1)
			if i == 700:
				s.act("switch", 0)
			if i == 1000:
				s.act("tap")
			s.step()
		d.append(s.digest())
	check(d[0] == d[1], "deterministic: same inputs, same run")

	# --- near sight fills the meter in about 0.4 s, then 1.5 s of shout window
	s = fresh()
	var g2 := guard(s, "G2")
	s.agents[0].pos = g2.pos + Vector2(0, 4)   # right in front of the gate sentry
	var t_startle := -1.0
	var t_shout := -1.0
	for i in 240:
		s.step()
		if t_startle < 0 and g2.state == Sim.STARTLED:
			t_startle = s.clock
		if t_shout < 0 and g2.state == Sim.ALERT:
			t_shout = s.clock
	check(t_startle > 0.3 and t_startle < 0.5, "near sight: startled after %.2f s" % t_startle)
	check(absf(t_shout - t_startle - Sim.SHOUT_WINDOW) < 0.05, "he shouts %.2f s later" % (t_shout - t_startle))
	check(s.misses >= 1, "a shout counts as a missed window")
	check(guard(s, "G3").state == Sim.ALERT, "the shout reaches G3 within 15 m")

	# --- far sight is slower, and slower still while sneaking
	s = fresh()
	var gf := guard(s, "G1")
	gf.pos = Vector2(5, 12)
	gf.route = [[Vector2(5, 12), 1000.0, Vector2.DOWN]]
	gf.wait_t = 1000.0
	gf.facing = Vector2.DOWN
	s.lights_on = false
	s.agents[0].pos = Vector2(5, 20.5)
	t_startle = -1.0
	for i in 400:
		s.step()
		if gf.state == Sim.STARTLED:
			t_startle = s.clock
			break
	check(t_startle > 1.5 and t_startle < 3.3, "far sight, sneaking, in the dark: startled after %.2f s (he walks closer once suspicious)" % t_startle)

	# --- cover hides a sneaking squad member from far sight
	s = fresh()
	var g1 := guard(s, "G1")
	s.agents[0].pos = Vector2(13, 26)   # tall grass in the dunes
	g1.pos = Vector2(5, 26)
	g1.route = [[Vector2(5, 26), 1000.0, Vector2.RIGHT]]
	g1.wait_t = 1000.0
	g1.facing = Vector2.RIGHT
	run(s, 4.0)
	check(g1.meter == 0.0 and g1.state == Sim.CALM, "Wren in tall grass 8 m away stays unseen")

	# --- the shout window: Keeper drops the startled guard, nobody hears
	s = fresh()
	g2 = guard(s, "G2")
	var k := s.agents[1]
	k.pos = Level.PERCH
	k.perch = true
	s.agents[0].pos = g2.pos + Vector2(0, 4)
	for i in 30:
		s.step()
	check(g2.state == Sim.STARTLED, "G2 is startled by Wren")
	s.act("switch", 1)
	for i in 40:
		s.act("aim", (g2.pos - k.pos).normalized(), 0.85)
		s.step()
	check(k.aim_snap == g2.idx, "Keeper's sight snaps onto G2")
	check(k.aim_settle >= Sim.AIM_SETTLE, "and settles after 0.6 s")
	s.act("release")
	s.step()
	check(g2.state == Sim.DEAD and k.ammo == Sim.BULLETS - 1, "the shot drops him")
	check(s.saves == 1 and not s.alarm, "a save inside the window: no shout, no siren")
	check(guard(s, "G3").state == Sim.STARTLED, "but G3 sees the body fall")

	# --- an early release misses and is still heard
	s = fresh()
	k = s.agents[1]
	k.pos = Level.PERCH
	k.perch = true
	s.act("switch", 1)
	var g6 := guard(s, "G6")
	for i in 10:
		s.act("aim", (g6.pos - k.pos).normalized(), 0.6)
		s.step()
	s.act("release")
	s.step()
	check(g6.state != Sim.DEAD and k.ammo == Sim.BULLETS - 1, "released before settling: a miss, a bullet spent")

	# --- overwatch: switch away while aiming, the first startled guard in the cone is shot
	s = fresh()
	k = s.agents[1]
	k.pos = Level.PERCH
	k.perch = true
	var g3 := guard(s, "G3")
	g2 = guard(s, "G2")
	s.act("switch", 1)
	for i in 20:
		s.act("aim", (g3.pos - k.pos).normalized(), 0.85)
		s.step()
	s.act("switch", 0)
	s.step()
	check(k.overwatch, "switching away while aiming leaves Keeper on overwatch")
	# Wren takes G2 from behind while he looks south; G3 sees the body, startles, is shot
	var w := s.agents[0]
	w.pos = g2.pos + Vector2(0, -1.5)
	w.pos = g2.pos + Vector2(-1.6, 0.0)
	s.act("aim", Vector2.RIGHT, 1.0)
	s.step()
	g2.facing = Vector2.DOWN
	s.act("release")
	s.step()
	check(g2.state == Sim.DEAD and s.takedowns == 1, "Wren takes G2 down from the side")
	for i in 30:
		s.step()
	check(g3.state == Sim.DEAD and s.saves == 1 and not k.overwatch, "overwatch drops G3 inside his shout window")
	check(not s.alarm and g3.state != Sim.ALERT, "nobody shouted")

	# --- a takedown from the front fails and he shouts at once
	s = fresh()
	g2 = guard(s, "G2")
	w = s.agents[0]
	w.pos = g2.pos + Vector2(0, 1.8)   # he faces south: Wren is in front
	s.agents[1].pos = Vector2(5, 36)
	g2.facing = Vector2.DOWN
	s.act("aim", Vector2.UP, 1.0)
	s.act("release")
	s.step()
	check(g2.state == Sim.ALERT, "a takedown from the front makes him shout")

	# --- whistle: the nearest guard comes to look, then goes back
	s = fresh()
	g1 = guard(s, "G1")
	w = s.agents[0]
	w.pos = Vector2(10.5, 29)
	s.act("tap")
	s.step()
	check(g1.state == Sim.SUSPICIOUS and g1.point.distance_to(w.pos) < 0.1, "the whistle brings G1 to look")
	w.pos = Vector2(5, 36)
	run(s, 20.0)
	check(g1.state == Sim.CALM, "after looking around he goes back to his route")

	# --- Fuse: fence, generator, charge; the blast; the boat
	s = fresh()
	var f := s.agents[2]
	s.act("switch", 2)
	s.step()
	f.pos = Vector2(21.4, 11)
	var c := s.context(f)
	check(c.get("kind", "") == "cut", "Fuse can cut the back fence")
	s.holding = true
	run(s, 1.6)
	s.holding = false
	var open := false
	for fe in s.fences:
		if fe[2]:
			open = true
	check(open, "a gap is cut")
	f.pos = Level.GENERATOR_SPOT + Vector2(0.4, 0)
	s.holding = true
	run(s, 3.1)
	s.holding = false
	check(not s.lights_on, "the cables are cut: lamps out")
	f.pos = Vector2(4, 36)
	var off := guard(s, "G7")
	check(off.repairing, "the officer goes to repair the generator")
	run(s, 60.0)
	check(s.lights_on, "and has the lights back on within a minute")
	# plant
	s = fresh()
	f = s.agents[2]
	s.act("switch", 2)
	s.step()
	for g in s.guards:
		g.state = Sim.DEAD
		g.body_hidden = true
	f.pos = Level.MAST + Vector2(-2.0, 0.5)
	s.holding = true
	run(s, 2.1)
	s.holding = false
	check(s.charge_planted, "the charge is planted")
	s.agents[0].pos = Level.MAST + Vector2(0, 8)
	f.pos = Vector2(20, 30)
	run(s, Sim.FUSE_TIME + 0.2)
	check(s.mast_down and s.alarm, "30 s later the mast blows and the siren sounds")
	check(s.result == "failed" and not s.agents[0].alive, "anyone within 10 m of the mast dies")

	s = fresh()
	for g in s.guards:
		g.state = Sim.DEAD
		g.body_hidden = true
	s.mast_down = true
	s.agents[0].pos = Level.BOARD_POINT + Vector2(0, -3)
	s.agents[1].pos = Level.BOARD_POINT
	s.agents[2].pos = Level.BOARD_POINT + Vector2(0.5, 0)
	s.step()
	check(s.agents[1].aboard and s.agents[2].aboard and s.result == "", "two aboard, the boat waits")
	var tclock := s.clock
	s.move = Vector2(0, 1) * 0.5
	run(s, 2.0)
	check(s.result == "won", "the third steps on: mission complete")
	var tw := s.clock
	run(s, 1.0)
	check(s.clock == tw, "the clock stops when the boat leaves")

	# --- a guard who sees the planted charge pulls it: fail
	s = fresh()
	g3 = guard(s, "G3")
	s.charge_planted = true
	s.charge_t = Sim.FUSE_TIME
	s.charge_pos = g3.pos + Vector2(0, 2)
	run(s, 8.0)
	check(s.result == "failed" and s.fail_reason.contains("charge"), "a guard who sees the charge pulls it: " + s.fail_reason)

	# --- two hits kill
	s = fresh()
	g2 = guard(s, "G2")
	w = s.agents[0]
	w.pos = g2.pos + Vector2(0, 3.5)
	run(s, 6.0)
	check(s.result == "failed" and not w.alive, "an alert guard shoots: two hits and Wren is dead")

	# --- the siren: the truck brings 4 more 40 s later; the level can still be won
	s = fresh()
	g2 = guard(s, "G2")
	s.agents[0].pos = g2.pos + Vector2(0, 4)
	for i in 60:
		s.step()
	check(g2.state == Sim.STARTLED, "G2 startled")
	s.agents[0].pos = Vector2(5, 36)
	run(s, 15.0)
	check(s.alarm and s.result == "", "the siren is not a fail")
	run(s, 45.0)
	check(s.truck_arrived and s.guards.size() == 11, "the truck brings 4 reinforcements")

	# --- switching
	s = fresh()
	s.act("switch", 2)
	s.step()
	check(s.active == 2 and s.switches == 1, "switch is instant")
	s.move = Vector2(1, 0) * 0.4
	s.step()
	check(s.switch_delays.size() == 1, "time from switch to first input is measured")
	var wren_pos := s.agents[0].pos
	run(s, 1.0)
	check(s.agents[0].pos == wren_pos, "the one you left stays where he is")
	check(s.agents[2].pos.x > Level.STARTS[2].x, "the new one moves at once")

	# --- mines: a lifted mine laid again takes out a guard
	s = fresh()
	f = s.agents[2]
	s.act("switch", 2)
	s.step()
	f.pos = Level.MINES[0] + Vector2(0.5, 0)
	s.holding = true
	run(s, 2.1)
	s.holding = false
	check(f.carrying_mine and s.mines.size() == 4, "Fuse lifts a mine")
	g1 = guard(s, "G1")
	f.pos = g1.route[1][0] + Vector2(0, 2.0)
	f.facing = Vector2.UP
	s.holding = true
	run(s, 1.1)
	s.holding = false
	f.pos = Vector2(5, 36)
	check(s.mines.size() == 5, "and lays it on G1's path")
	run(s, 40.0)
	check(g1.state == Sim.DEAD, "G1 walks onto it")

	# --- one-tap actions (Guillaume, 2026-12-06: no holding; the knife is a single push)
	s = Sim.new("wren")
	s.started = true
	var wt := s.agents[Sim.WREN]
	var tt1 := guard(s, "T1")
	wt.pos = tt1.pos + Vector2(-2.0, 0.4)
	wt.facing = Vector2(0, -1)   # not even facing him: the knife finds the guard in reach
	s.act("knife")
	s.step()
	check(tt1.state == Sim.DEAD and s.takedowns == 1, "one tap on KNIFE takes down the guard in reach from behind")
	run(s, 0.6)
	s.act("use")
	run(s, 0.8)
	check(wt.carrying == tt1.idx, "one tap on USE picks up the body (no holding)")
	wt.pos = Vector2(5, 26.2)
	wt.facing = Vector2.UP
	s.act("use")
	s.move = Vector2(0.4, 0)
	s.step()
	s.move = Vector2.ZERO
	run(s, 0.6)
	check(wt.carrying == tt1.idx and wt.pos.y > 25.5, "moving cancels a tapped action")
	s = Sim.new("keeper")
	s.started = true
	var kt := s.agents[Sim.KEEPER]
	kt.pos = Level.PERCH
	kt.perch = true
	kt.facing = Vector2(-1, -0.5).normalized()
	var kk1 := guard(s, "K1")
	s.act("fire")
	s.step()
	check(kt.aiming and kt.auto_target == kk1.idx, "one tap on FIRE locks on the guard Keeper faces")
	s.act("fire")
	s.step()
	check(kt.auto_target != kk1.idx and kt.auto_target >= 0, "a second tap moves to the next guard")
	s.act("fire")
	s.step()
	run(s, Sim.AIM_SETTLE + 0.1)
	check(kt.ammo == Sim.BULLETS - 1 and s.guards.filter(func(g): return g.state == Sim.DEAD).size() == 1, "and he fires by himself once steady")

	# --- crawling (Guillaume, 2026-12-06: move while lying down), anyone
	s = Sim.new("wren")
	s.started = true
	var wc := s.agents[Sim.WREN]
	wc.pos = Vector2(5, 35)
	s.act("prone")
	s.step()
	check(wc.flat, "Wren can lie down too")
	var c0 := wc.pos
	s.move = Vector2(0, -1)
	run(s, 1.0)
	s.move = Vector2.ZERO
	check(wc.flat and absf(c0.distance_to(wc.pos) - Sim.CRAWL) < 0.1, "lying down, the stick crawls at %.1f m/s (%.2f m)" % [Sim.CRAWL, c0.distance_to(wc.pos)])
	check(not wc.running, "crawling is never running")
	s.act("prone")
	s.step()
	check(not wc.flat, "a second tap gets up")

	# --- touching things on screen (Guillaume, 2026-12-06: touch the tower to climb, the target to stab)
	s = Sim.new("wren")
	s.started = true
	var wg := s.agents[Sim.WREN]
	var gt1 := guard(s, "T1")
	wg.pos = gt1.pos + Vector2(-6.0, 0.5)   # behind him (he faces east)
	s.act("touch", "knife", gt1.idx)
	run(s, 5.0)
	check(gt1.state == Sim.DEAD and s.takedowns == 1, "touching a guard: Wren sneaks up and takes him down")
	run(s, 0.6)
	wg.pos = gt1.pos + Vector2(-3.0, 0.0)
	s.act("touch", "pickup", gt1.idx)
	run(s, 3.0)
	check(wg.carrying == gt1.idx, "touching the body: he walks to it and picks it up")
	s.act("touch", "hide", Level.BUSHES[2])
	run(s, 15.0)
	check(wg.carrying < 0 and gt1.body_hidden, "touching a bush while carrying: he hides the body there")
	wg.pos = Vector2(5, 35)
	s.act("touch", "knife", gt1.idx)
	s.step()
	check(s.wrong_actions > 0, "a dead guard can't be touched to knife")
	s = Sim.new("keeper")
	s.started = true
	var kc := s.agents[Sim.KEEPER]
	kc.pos = Level.LIGHTHOUSE_STAIR + Vector2(0, 4.0)
	s.act("touch", "climb", 0)
	run(s, 5.0)
	check(kc.perch, "touching the lighthouse: Keeper walks to the door and climbs")
	var kg2 := guard(s, "K2")
	var ok := false
	for tt in s.touch_targets(kc):
		ok = ok or (tt.kind == "fire" and tt.id == kg2.idx)
	check(ok, "from the top every guard in sight can be touched")
	s.act("touch", "fire", kg2.idx)
	run(s, Sim.AIM_SETTLE + 0.2)
	check(kg2.state == Sim.DEAD, "touching a guard: Keeper shoots that one once steady")
	s = Sim.new("fuse")
	s.started = true
	var fc := s.agents[Sim.FUSE]
	s.act("prone")
	s.step()
	s.act("touch", "cut", 15)   # the panel at the training's cut_at (22, 7.25)
	var tick0 := s.tick
	run(s, 30.0)
	check(s.fences[15][2], "touching the fence: Fuse crawls there, gets up and cuts it")
	s.act("touch", "plant", 0)
	run(s, 30.0)
	check(s.charge_planted, "touching the mast: she walks to it and plants the charge")

	print("rules test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
