extends SceneTree
## Building rules and fight rules, without any node.

var fails := 0


func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok:
		fails += 1


func fight(a: Dictionary, b: Dictionary, la := 1.0, lb := 1.0) -> Sim:
	var s := Sim.new(a, b)
	var bots := [Bot.new(0, la), Bot.new(1, lb)]
	while not s.over and s.time < 300.0:
		for x in bots:
			x.think(s)
		s.step()
	return s


## Two robots face to face, the second one only stands there.
func duel(weapon: String, dist: float, facing := 0.0, arm := "grand") -> Sim:
	var s := Sim.new(Parts.make("compact", "pattes", "casque", [arm], [weapon]), Parts.make("large", "jambes", "casque", ["moyen", "moyen"], ["fusil", "fusil"]))
	s.robots[0].pos = Vector2(0, 0)
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, dist)
	s.robots[1].torso = PI + facing
	return s


func run(s: Sim, seconds: float, fire := true) -> void:
	s.robots[0].fire = fire
	for i in int(seconds / Sim.DT):
		s.step()


func foes_() -> Array:
	return Parts.opponents()


func _initialize() -> void:
	print("Building rules")
	var b := Parts.starter()
	check(Parts.error(b) == "", "the starting robot is valid")
	check(Parts.CORPS.compact.bas == ["pattes", "roues"] and Parts.CORPS.large.bas == ["roues", "jambes"], "compact: 6 legs or 4 wheels, large: 4 wheels or 2 legs")
	check([Parts.BAS.pattes.nombre, Parts.BAS.roues.nombre, Parts.BAS.jambes.nombre] == [6, 4, 2], "6 insect legs, 4 wheels, 2 mechanical legs")
	check([Parts.BRAS.petit.points, Parts.BRAS.moyen.points, Parts.BRAS.grand.points] == [2, 3, 4], "arms take 2, 3 and 4 points")
	check(not Parts.add_arm(b, "petit"), "no fifth point on a compact body")
	b.bas = "jambes"
	check(Parts.error(b) != "", "mechanical legs do not fit a compact body")
	b = Parts.make("large", "jambes", "casque", ["petit", "petit", "petit"], ["fusil", "fusil", "fusil"])
	check(Parts.error(b) == "", "a large body holds three small arms")
	check(Parts.set_body(b, "compact") != "" and b.bas == "roues" and b.bras.size() == 2 and Parts.error(b) == "", "going compact swaps the legs and drops the extra arm")
	check(not Parts.weapon_fits("roquettes", "petit") and Parts.weapon_fits("roquettes", "grand") and Parts.weapon_fits("roquettes", "corps"), "rockets need a big arm or the body")
	check(not Parts.weapon_fits("flammes", "tete") and Parts.weapon_fits("scie", "tete"), "the head holds strength 1 and 2 only")
	check(Parts.error(Parts.make("compact", "roues", "antenne", [], [])) != "", "a robot needs a weapon")
	check(Parts.sharing(Parts.starter()) == 1.0 and Parts.sharing(Parts.opponents()[-1].robot) < 0.8, "weapons beyond two slow each other down")
	for o in Parts.opponents():
		check(Parts.error(o.robot) == "" and Parts.weight(o.robot) <= Parts.BAS[o.robot.bas].charge * 1.1, "%s follows the rules" % o.nom)
	for c in Parts.CORPS:
		for combo in [["petit"], ["moyen"], ["grand"], ["petit", "petit"], ["petit", "moyen"], ["petit", "grand"], ["moyen", "moyen"], ["petit", "petit", "petit"]]:
			var x := Parts.make(c, "roues", "casque", combo, combo.map(func(_a): return "fusil"))
			if Parts.error(x) != "":
				continue
			var ok := true
			for i in combo.size():
				ok = ok and PartData.PORTS.has(Parts.arm_model(x, i))
			check(ok, "%s with %s has a model for each arm" % [c, "+".join(combo)])

	print("Materials")
	check(Stock.cost("bas_jambes").fer == 20 and Stock.cost("bas_jambes").fer > 2 * Stock.cost("bas_roues").fer, "mechanical legs cost much more than the other bottoms")
	check([2, 3, 4] == ["petit", "moyen", "grand"].map(func(x): return Stock.cost("bras_" + x).cuivre), "an arm costs one copper per attachment point")
	for w in Parts.ARMES:
		check(Stock.cost("arme_" + w).cristal == Parts.ARMES[w].force, "%s costs its strength in crystal" % w)
	var st := Stock.new()
	st.grant(Parts.starter())
	check(st.owned("bras_petit") == 2 and st.free_of("bras_petit", Parts.starter()) == 0, "the first robot is owned")
	check(not st.build_part("bas_roues") and st.owned("bas_roues") == 0, "nothing is built without materials")
	st.gain(Stock.loot(foes_()[0].robot))
	check([st.fer, st.cuivre, st.cristal] == [6, 1, 2], "a win brings half the materials of the opponent's own parts")
	st.gain({"fer": 6})
	check(st.build_part("bas_roues") and st.fer == 4, "building uses them")
	check(Stock.from_dict(JSON.parse_string(JSON.stringify(st.to_dict()))).to_dict() == st.to_dict(), "the stock survives a save")

	print("Aiming")
	for w in Parts.ARMES:
		var near: float = Parts.ARMES[w].portee
		var s := duel(w, minf(near, 6.0) * 0.8 + 2.95)
		run(s, 4.0)
		check(s.robots[1].life() < 1.0, "%s hurts at its range" % w)
	var s := duel("scie", 9.0)
	run(s, 2.0)
	check(s.robots[1].life() == 1.0, "the saw does nothing from afar")
	s = duel("fusil", 7.0)
	run(s, 3.0, false)
	check(s.robots[1].life() == 1.0, "nothing fires without the button")
	run(s, 3.0)
	check(s.robots[1].life() < 1.0, "with it, it does")
	s = duel("taser", 6.5)
	s.robots[1].move = Vector2(1, 0)
	run(s, 0.6)
	check(s.robots[1].slow > 0.0 and s.robots[1].vel.length() < s.robots[1].top_speed * 0.6, "the taser slows the opponent")
	s = duel("pilon", 4.0)
	run(s, 0.5)
	check(s.gap() > 2.0, "the hammer pushes the opponent away")
	s = duel("canon", 9.0)
	run(s, 0.5)
	check(s.robots[0].pos.y < -0.3, "the cannon pushes its own robot back")
	s = duel("minigun", 9.0)
	run(s, 0.7)
	check(s.shots.is_empty(), "the minigun spins up first")
	run(s, 1.0)
	check(s.shots.size() >= 2 and s.robots[1].life() < 1.0, "then it fires in bursts")
	s = Sim.new(Parts.make("compact", "pattes", "casque", ["grand"], ["rail"]), [Parts.starter(), Parts.starter()])
	s.robots[0].pos = Vector2(0, 0)
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, 6)
	s.robots[2].pos = Vector2(0, 11)
	run(s, 0.3)
	check(s.robots[1].life() < 1.0 and s.robots[2].life() < 1.0 and s.robots[0].weapons[0].cd > 3.0, "the rail gun goes through several robots, then reloads for long")
	s = Sim.new(Parts.make("compact", "pattes", "casque", ["grand"], ["roquettes"]), [Parts.starter(), Parts.starter()])
	s.robots[0].pos = Vector2(0, 0)
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, 8)
	s.robots[2].pos = Vector2(2.75, 8)
	run(s, 1.2)
	check(s.robots[2].life() < 1.0 and s.robots[2].life() > s.robots[1].life(), "a rocket also hurts the robot beside its target")
	s = duel("mega", 9.0)
	s.robots[0].move = Vector2(0, -1)
	run(s, 1.0)
	check(s.robots[0].weapons[0].beam > 0.0 and s.robots[0].vel.length() < s.robots[0].top_speed * 0.6, "the mega laser holds its beam and slows its own robot")
	run(s, 1.5)
	check(s.robots[0].weapons[0].beam == 0.0, "then it has to rest")
	s = duel("rail", 9.0)
	s.robots[0].pos = Sim.PILLARS[1] + Vector2(0, -2.2)
	s.robots[1].pos = Sim.PILLARS[1] + Vector2(0, 3.0)
	run(s, 1.0)
	check(s.robots[1].life() == 1.0, "a pillar stops the rail gun")
	# the player aims: the joystick turns the weapons, and only what is in front of them is hit
	s = duel("fusil", 7.0)
	s.robots[0].aim = Vector2(1, 0)
	run(s, 1.0, false)
	run(s, 2.0)
	check(absf(s.robots[0].torso - PI / 2) < 0.01 and s.robots[1].life() == 1.0, "aiming beside the opponent misses it")
	s.robots[0].aim = Vector2(0, 1)
	run(s, 2.0)
	check(s.robots[1].life() < 1.0, "aiming at it hits it")
	s = duel("fusil", 7.0)
	s.robots[0].move = Vector2(1, 0)
	s.robots[0].aim = Vector2(0, 1)
	run(s, 1.0)
	check(absf(s.robots[0].torso) < 0.01 and s.robots[0].pos.x > 2.0, "the robot moves one way and aims another")
	s = Sim.new(Parts.make("compact", "pattes", "casque", ["petit", "petit"], ["fusil", "pistolet"]), Parts.starter())
	s.robots[0].aim = Vector2(0, -1)
	s.robots[0].chosen = 2
	run(s, 1.0)
	check(s.events.any(func(e): return e.t == "tir") and s.events.all(func(e): return e.t != "tir" or e.arme == "pistolet"), "only the chosen weapon fires")
	s.robots[0].chosen = -1
	run(s, 1.0)
	check(s.events.any(func(e): return e.t == "tir" and e.arme == "fusil"), "all of them fire together")
	# Guillaume's rule: a weapon reaches every height, down to the ground, wherever it is mounted
	s = Sim.new(Parts.make("large", "jambes", "casque", [], [], "", "scie"), Parts.make("compact", "pattes", "antenne", [], [], "", "fusil"))
	s.robots[0].pos = Vector2.ZERO
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, 3.6)
	s.robots[1].torso = PI
	run(s, 0.5)
	check(s.robots[1].life() < 1.0, "a saw on the head of the tallest robot reaches the lowest one")
	s = duel("fusil", 9.0)
	s.robots[0].pos = Sim.PILLARS[1] + Vector2(0, -2.2)
	s.robots[1].pos = Sim.PILLARS[1] + Vector2(0, 3.0)
	run(s, 3.0)
	check(s.robots[1].life() == 1.0, "a pillar stops bullets")

	print("Life and endings")
	s = duel("flammes", 5.0)
	run(s, 0.5)
	run(s, 0.1, false)
	var hot := s.robots[1].hp
	run(s, 1.0, false)
	check(s.robots[1].hp < hot, "flames go on burning")
	s = duel("fusil", 7.0)
	s._hurt(1, s.robots[1].max_hp * 0.95, "test")
	s.step()
	check(not s.over and s.robots[1].weapons.size() == 2 and s.robots[1].life() > 0.0, "one life for the whole robot: nothing breaks before it is empty")
	s._hurt(1, s.robots[1].max_hp * 0.1, "test")
	s.step()
	check(s.over and s.winner == 0 and s.robots[1].out, "no life left, the robot is destroyed")
	s = duel("scie", 12.0)
	run(s, 200.0, false)
	check(not s.over, "no time limit")
	print("Teams")
	s = Sim.new([Parts.starter(), Parts.starter()], [Parts.starter(), Parts.starter()])
	check(s.robots.map(func(r): return r.team) == [0, 0, 1, 1], "two teams of two")
	s._hurt(2, 9999, "test")
	s.step()
	check(s.robots[2].out and not s.over, "a team goes on without a destroyed robot")
	s._hurt(0, 9999, "test")
	s.step()
	check(not s.over, "even without the player's")
	s._hurt(3, 9999, "test")
	s.step()
	check(s.over and s.winner == 0, "the last robot of a team loses the fight")
	s = Sim.new([Parts.starter(), Parts.starter()], Parts.starter())
	s.robots[0].pos = Vector2(0, -8)
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, -3)
	s.robots[2].pos = Vector2(0, 2)
	run(s, 3.0)
	check(s.robots[1].life() == 1.0 and s.robots[2].life() < 1.0, "shots go past a team mate")
	print("Moving")
	var dist := {}
	for bas in Parts.BAS:
		s = Sim.new(Parts.make("large" if bas == "jambes" else "compact", bas, "antenne", [], [], "fusil"), Parts.starter())
		s.robots[0].pos = Vector2(-10, 0)
		s.robots[0].heading = PI / 2
		s.robots[0].move = Vector2(1, 0)
		run(s, 2.0, false)
		dist[bas] = s.robots[0].pos.x + 10.0
	check(dist.roues > dist.pattes and dist.pattes > dist.jambes, "wheels fastest, then insect legs, then mechanical legs %s" % dist)
	s = Sim.new(Parts.starter(), Parts.starter())
	var out := false
	for i in 3600:
		s.robots[0].move = Vector2.from_angle(i * 0.004)
		s.step()
		out = out or s.robots[0].pos.length() > Sim.ARENA
		for p in Sim.PILLARS:
			out = out or s.robots[0].pos.distance_to(p) < Sim.PILLAR_R
	check(not out, "a robot never leaves the arena nor enters a pillar")

	print("Whole fights")
	var foes := Parts.opponents()
	var times := []
	for i in foes.size():
		var x := fight(foes[i].robot, foes[(i + 3) % foes.size()].robot)
		times.append(x.time)
		check(x.over, "%s against %s ends (%.0f s)" % [foes[i].nom, foes[(i + 3) % foes.size()].nom, x.time])
	times.sort()
	check(times[times.size() / 2] > 7.0 and times[times.size() / 2] < 45.0, "a typical fight lasts long enough and not too long (%.0f s)" % times[times.size() / 2])
	var f1 := fight(foes[3].robot, foes[5].robot)
	var f2 := fight(foes[3].robot, foes[5].robot)
	for i in foes.size():
		var t := Parts.teams(i)
		check(t.foes.size() == 5 and t.allies.size() == 4 and t.foes[0].nom == foes[i].nom, "%s leads five robots against five" % foes[i].nom)
		var who: Array = [{"robot": foes[maxi(0, i - 1)].robot, "niveau": 0.7}] + t.allies + t.foes
		var x := Sim.new(who.slice(0, 5).map(func(q): return q.robot), who.slice(5).map(func(q): return q.robot))
		var bots := []
		for k in 10:
			bots.append(Bot.new(k, who[k].niveau))
		while not x.over and x.time < 400.0:
			for q in bots:
				q.think(x)
			x.step()
		check(x.over, "and that fight ends (%.0f s)" % x.time)
	check(f1.time == f2.time and f1.winner == f2.winner and f1.robots[0].life() == f2.robots[0].life(), "no luck: the same fight twice gives the same result")
	check(fight(Parts.starter(), foes[0].robot, 0.4, foes[0].niveau).winner == 0, "the starting robot beats the first opponent")
	print("sim test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
