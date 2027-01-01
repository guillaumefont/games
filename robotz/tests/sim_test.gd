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


## A robot with these weapons on its torso, and no arm.
func bearer(weapons: Array, head := "casque") -> Dictionary:
	return Parts.make("petit", "pattes", head, ["", ""], weapons)


## A robot with a movement module, and an opponent far away.
func mover(module: String, at: Vector2) -> Sim:
	var s := Sim.new(Parts.make("petit", "pattes", "casque", ["", ""], ["fusil"], [], module), Parts.starter())
	s.robots[0].pos = at
	return s


## Two robots face to face, the second one only stands there. weapon: "" for none.
func duel(weapon: String, dist: float, facing := 0.0, arm := "") -> Sim:
	var s := Sim.new(Parts.make("petit", "pattes", "casque", [arm, arm], [weapon]), Parts.make("grand", "jambes", "casque", ["moyen", "moyen"], ["fusil", "fusil"]))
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
	check(Parts.CORPS.petit.bas == ["pattes", "roues"] and Parts.CORPS.grand.bas == ["roues", "jambes"], "small: 6 legs or 4 wheels, big: 4 wheels or 2 legs")
	check([Parts.BAS.pattes.nombre, Parts.BAS.roues.nombre, Parts.BAS.jambes.nombre] == [6, 4, 2], "6 insect legs, 4 wheels, 2 mechanical legs")
	b = Parts.make("petit", "pattes", "casque", ["petit", "moyen"])
	check(b.bras == ["petit", ""], "a medium arm falls off a small body")
	b = Parts.starter()
	for c in Parts.CORPS:
		var bare := Parts.make(c, "roues", "casque")
		check(bare.bras == ["", ""] and Parts.weapons_of(bare).is_empty(), "the %s body comes bare" % c)
		var arm: String = Parts.BRAS.keys()[int(Parts.CORPS[c].bras) - 1]
		var full := Parts.make(c, "roues", "casque", [arm, arm])
		for p in Parts.weapon_places(full):
			Parts.put(full, p, "fusil")
		check(Parts.error(full) == "" and full.bras == [arm, arm] and full.armes == ["fusil", "fusil", "fusil", "fusil"], "the %s body holds two %s arms and four weapons" % [c, arm])
		check(Sim.new(full, Parts.starter()).robots[0].weapons.size() == 4, "each of its weapons is in the fight")
		var ports := Parts.PLACES.map(func(p): return Parts.port(full, p))
		check(ports[0].x < 0.0 and ports[1].x > 0.0 and ports[2].x < 0.0 and ports[3].x > 0.0 and ports[2].y < ports[0].y and ports[3].y < ports[1].y, "two on the shoulders, two a little below")
	check(Parts.why_not(Parts.make("petit", "roues", "casque"), "bras_moyen") != "" and Parts.why_not(Parts.make("moyen", "roues", "casque"), "bras_grand") != "", "a bigger arm needs a bigger body")
	check(Parts.why_not(Parts.make("petit", "roues", ""), "bas_jambes") != "" and Parts.why_not(Parts.make("", "jambes", ""), "corps_petit") != "", "mechanical legs do not go under a small body")
	b = Parts.empty()
	check(Parts.error(b) != "" and Parts.why_not(b, "corps_petit") != "" and Parts.why_not(b, "bras_petit") != "" and Parts.places_for(b, "arme_fusil").is_empty(), "nothing holds without what is under it")
	for step_ in [["bas", "pattes"], ["corps", "petit"], ["tete", "antenne"]]:
		Parts.put(b, step_[0], step_[1])
	Parts.put(b, "bras_1", "petit")
	check(Parts.error(b) != "", "a robot needs a weapon")
	Parts.put(b, "arme_0", "scie")
	check(Parts.error(b) == "", "one is enough to fight")
	b = Parts.make("grand", "roues", "casque", ["grand", "petit"], ["scie", "fusil", "canon", "rail"])
	Parts.put(b, "corps", "petit")
	check(b.bras == ["", "petit"] and b.armes == ["scie", "fusil", "canon", "rail"] and Parts.error(b) == "", "a smaller body keeps what still fits")
	check(Parts.sharing(Parts.starter()) == 1.0 and Parts.sharing(Parts.opponents()[-1].robot) < 0.8, "weapons beyond two slow each other down")
	check(Parts.ORDRE.size() == Parts.ARMES.size() and Parts.ORDRE.all(func(w): return Parts.ARMES.has(w)) and Parts.ORDRE.size() == Parts.opponents().size(), "every weapon unlocks, one a team")
	for o in Parts.opponents():
		check(Parts.error(o.robot) == "" and Parts.weight(o.robot) <= Parts.BAS[o.robot.bas].charge * 1.1, "%s follows the rules" % o.nom)
	for i in Parts.ORDRE.size() - 1:
		check(Parts.ORDRE[i + 1] in Parts.weapons_of(foes_()[i].robot), "%s carries the weapon it unlocks" % foes_()[i].nom)

	var plain: Dictionary = foes_()[7].robot
	var dressed := plain.duplicate(true)
	for d in Parts.DECOS:
		check(Parts.why_not(dressed, "deco_" + d) == "" and Parts.why_not(Parts.empty(), "deco_" + d) != "", "%s need a robot to go on" % d)
		Parts.put(dressed, "deco_" + d, d)
	check(dressed.deco.size() == 4 and Parts.weight(dressed) == Parts.weight(plain) and Parts.solidity(dressed) == Parts.solidity(plain) and Stock.loot(dressed) == Stock.loot(plain), "decorations weigh nothing and bring nothing")
	var fa := fight(dressed, foes_()[6].robot)
	var fb := fight(plain, foes_()[6].robot)
	check(fa.time == fb.time and fa.robots[0].hp == fb.robots[0].hp, "and change nothing in a fight")
	Parts.put(dressed, "tete", "")
	check(not "cornes" in dressed.deco and "ailes" in dressed.deco, "horns leave with the head")

	print("Materials")
	check(Stock.cost("bas_jambes").fer == 20 and Stock.cost("bas_jambes").fer > 2 * Stock.cost("bas_roues").fer, "mechanical legs cost much more than the other bottoms")
	for w in Parts.ARMES:
		check(Stock.cost("arme_" + w).cristal == Parts.ARMES[w].force, "%s costs its strength in crystal" % w)
	var st := Stock.start()
	check(st.pieces.is_empty(), "nothing is given")
	for k in Stock.parts_of(Parts.starter()):
		check(st.build_part(k), "the first materials pay for %s" % k)
	check(st.cuivre == 0 and st.cristal == 0 and st.fer == 2, "and for little more")
	check(not st.build_part("bas_roues") and st.owned("bas_roues") == 0, "nothing is built without materials")
	check(not st.recycle("bas_pattes", Parts.starter()), "a part on the robot is not taken apart")
	check(st.recycle("bas_pattes", Parts.empty()) and st.fer == 8 and st.owned("bas_pattes") == 0, "a spare one gives everything back")
	check(st.build_part("bas_roues") and st.fer == 0, "so the player can always change his mind")
	st.gain(Stock.loot(foes_()[0].robot))
	check([st.fer, st.cuivre, st.cristal] == [6, 2, 2], "a win brings half the materials of the opponent's own parts")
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
	s = Sim.new(bearer(["rail"]), [Parts.starter(), Parts.starter()])
	s.robots[0].pos = Vector2(0, 0)
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, 6)
	s.robots[2].pos = Vector2(0, 11)
	run(s, 0.3)
	check(s.robots[1].life() < 1.0 and s.robots[2].life() < 1.0 and s.robots[0].weapons[0].cd > 3.0, "the rail gun goes through several robots, then reloads for long")
	s = Sim.new(bearer(["roquettes"]), [Parts.starter(), Parts.starter()])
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
	s.robots[0].pos = Vector2(13, 5.5)
	s.robots[1].pos = Vector2(13, 21.5)
	run(s, 1.0)
	check(s.robots[1].life() == 1.0, "a wall stops the rail gun")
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
	s = Sim.new(bearer(["fusil", "pistolet"]), Parts.starter())
	s.robots[0].aim = Vector2(0, -1)
	s.robots[0].chosen = 2
	run(s, 1.0)
	check(s.events.any(func(e): return e.t == "tir") and s.events.all(func(e): return e.t != "tir" or e.arme == "pistolet"), "only the chosen weapon fires")
	s.robots[0].chosen = -1
	run(s, 1.0)
	check(s.events.any(func(e): return e.t == "tir" and e.arme == "fusil"), "all of them fire together")
	# Guillaume's rule: a weapon reaches every height, down to the ground, wherever it is mounted
	s = Sim.new(Parts.make("grand", "jambes", "casque", ["", ""], ["scie"]), Parts.make("petit", "pattes", "antenne", ["", ""], ["fusil"]))
	s.robots[0].pos = Vector2.ZERO
	s.robots[0].torso = 0.0
	s.robots[1].pos = Vector2(0, 3.6)
	s.robots[1].torso = PI
	run(s, 0.5)
	check(s.robots[1].life() < 1.0, "a saw on the shoulder of the tallest robot reaches the lowest one")
	s = duel("fusil", 9.0)
	s.robots[0].pos = Vector2(13, 5.5)
	s.robots[1].pos = Vector2(13, 21.5)
	run(s, 3.0)
	check(s.robots[1].life() == 1.0, "a wall stops bullets")

	var weak := duel("fusil", 7.0)
	run(weak, 3.0)
	s = duel("fusil", 7.0)
	s.robots[0].strength = Parts.strength(Parts.make("grand", "roues", "casque", ["grand", "grand"]))
	run(s, 3.0)
	check(is_equal_approx(s.robots[0].strength, 1.2) and s.robots[1].hp < weak.robots[1].hp, "bigger arms make the weapons hit harder")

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
		s = Sim.new(Parts.make("grand" if bas == "jambes" else "petit", bas, "antenne", ["", ""], ["fusil"]), Parts.starter())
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
		out = out or absf(s.robots[0].pos.x) > Sim.WIDE or absf(s.robots[0].pos.y) > Sim.LONG or Sim.in_wall(s.robots[0].pos)
	check(not out, "a robot never leaves the arena nor enters a wall")

	print("Zones A, B and C")
	s = Sim.new(Parts.starter(), Parts.starter(), true)
	var z := s.zones[1]
	s.robots[0].pos = z.pos
	for i in 60 * 2:
		s.step()
	check(z.team == -1 and s.score == [0.0, 0.0], "a zone takes a few seconds, and brings nothing before")
	s.robots[1].pos = z.pos + Vector2(3.5, 0)
	var part := z.own
	for i in 60:
		s.step()
	check(z.fought() and z.own == part, "nobody takes a zone with two opponents in it")
	s.robots[1].pos = Vector2(0, -40)
	for i in 120:
		s.step()
	check(z.team == 0 and s.score[0] > 0.5 and s.score[1] == 0.0, "alone in it, the robot takes it and it brings points")
	s.robots[0].pos = Vector2(0, 40)
	part = s.score[0]
	for i in 60:
		s.step()
	check(z.team == 0 and is_equal_approx(s.score[0] - part, 1.0), "it stays ours once left: one point a second")
	s.robots[1].pos = z.pos
	for i in 60 * 7:
		s.step()
	check(z.team == 1, "the other team can take it back")
	s._hurt(0, 99999, "test")
	check(s.robots[0].out and not s.over, "a destroyed robot does not end this fight")
	for i in int(Sim.BACK * 60) + 2:
		s.step()
	var b0 := s.robots[0]
	check(not b0.out and b0.hp == b0.max_hp and b0.pos.distance_to(b0.home) < 0.5, "it comes back to its side, as new")
	s._hurt(0, 50, "test")
	check(b0.hp == b0.max_hp, "nothing hurts it for a moment")
	s._hurt(0, 99999, "test")
	for i in int(Sim.SAFE * 60) + 1:
		s.step()
	s._hurt(0, 99999, "test")
	s.score[0] = Sim.GOAL - 0.001
	z.team = 0
	z.own = 1.0
	s.robots[1].pos = Vector2(0, -40)
	s.step()
	check(s.over and s.winner == 0 and not b0.out, "the first team with enough points wins, and all its robots are there")
	for i in [0, 7]:
		var team := Parts.teams(i)
		var y := Sim.new([Parts.starter()] + team.allies.map(func(q): return q.robot), team.foes.map(func(q): return q.robot), true)
		var crew := range(10).map(func(q): return Bot.new(q, 0.6))
		var held := 0
		while not y.over and y.time < 400.0:
			for q in crew:
				q.think(y)
			y.step()
			for q in y.zones:
				held += 1 if q.team >= 0 else 0
		check(y.over and y.time > 45.0 and held > y.time * 60.0, "five against five fight for the zones to the end (%.0f s, %d to %d)" % [y.time, y.score[0], y.score[1]])
	print("Movement modules")
	for m in Parts.MODULES:
		s = mover(m, Vector2(-6, 30))
		var foe := s.robots[1]
		foe.pos = Vector2(-6, 22)
		s.robots[0].move = Vector2(0, -1)
		s.robots[0].use = true
		var moved := [foe.pos, foe.hp]
		var harm := false
		var high := 0.0
		for i in 60 * 16:
			if i == 120:
				s.robots[0].use = m == "balise"
			s.step()
			high = maxf(high, s.robots[0].y)
			harm = harm or s.robots[0].carried() and foe.pos != moved[0] or foe.hp != moved[1]
			if not s.robots[0].carried() and i > 30:
				s.robots[0].move = Vector2.ZERO   # from here on it only walks
		check(not harm, "%s does no harm to an opponent on its way" % m)
		check(s.robots[0].mod_t == 0.0 and s.robots[0].mod_cd < float(Parts.MODULES[m].recharge), "%s stops by itself, then recharges" % m)
		check(s.robots[0].y == 0.0 or Sim.in_wall(s.robots[0].pos), "and the robot is back on something solid")
		check((high > 1.0) == (m in ["saut", "jetpack", "planeur", "tremplin"]), "%s goes up to %.1f m" % [m, high])
	var plain_ := mover("", Vector2(0, 36))
	plain_.robots[0].move = Vector2(0, -1)
	run(plain_, 1.0, false)
	for m in ["saut", "ruee", "turbo", "coussin", "planeur", "teleport"]:
		s = mover(m, Vector2(0, 36))
		s.robots[0].move = Vector2(0, -1)
		s.robots[0].use = true
		run(s, 1.0, false)
		check(s.robots[0].pos.y < plain_.robots[0].pos.y - 1.5, "%s takes it further than walking (%.1f m more)" % [m, plain_.robots[0].pos.y - s.robots[0].pos.y])
	s = mover("esquive", Vector2(0, 30))
	s.robots[0].move = Vector2(1, 0)
	s.robots[0].use = true
	run(s, 0.4, false)
	check(s.robots[0].pos.x > 4.0, "the side thrusters dodge %.1f m" % s.robots[0].pos.x)
	# the stack at (13, 13.5) is 5.2 m high
	for m in ["saut", "jetpack", "semelles", "grappin"]:
		s = mover(m, Vector2(13, 27))
		s.robots[0].move = Vector2(0, -1)
		s.robots[0].torso = PI
		if m == "semelles":
			s.robots[0].pos = Vector2(13, 22)
		s.robots[0].use = true
		var top := 0.0
		for i in 150:
			s.step()
			if s.robots[0].y > 5.0 and Sim.in_wall(s.robots[0].pos):
				s.robots[0].move = Vector2.ZERO
			top = maxf(top, s.robots[0].y)
		run(s, 2.0, false)
		check(absf(s.robots[0].y - 5.2) < 0.01, "%s gets on top of the containers (%.1f m)" % [m, s.robots[0].y])
	s.robots[1].pos = Vector2(13, 1)
	s.robots[0].torso = PI
	s.robots[0].aim = Vector2(0, -1)
	run(s, 2.0)
	check(s.robots[1].life() < 1.0 or Sim.hidden(s.robots[0], s.robots[1]), "from up there it shoots down, unless the edge hides the target")
	s.robots[0].move = Vector2(0, -1)
	run(s, 4.0, false)
	check(s.robots[0].y == 0.0, "and it walks off the edge")
	s = mover("balise", Vector2(0, 30))
	s.robots[0].use = true
	s.robots[0].move = Vector2(1, 0)
	run(s, 1.5, false)
	s.robots[0].move = Vector2.ZERO
	s.robots[0].use = true
	run(s, 0.1, false)
	check(s.robots[0].pos.distance_to(Vector2(0, 30)) < 0.5, "the beacon brings it back")
	s = Sim.new([Parts.make("petit", "pattes", "casque", ["", ""], ["fusil"], [], "tremplin"), Parts.starter()], Parts.starter())
	s.robots[0].pos = Vector2(0, 34)
	s.robots[1].pos = Vector2(0, 37)
	s.robots[0].torso = 0.0
	s.robots[2].pos = Vector2(0, 30)
	s.robots[0].use = true
	s.step()
	s.robots[1].pos = s.pads[0].pos
	s.robots[2].pos = s.pads[0].pos + Vector2(0.5, 0)
	s.robots[1].move = Vector2(1, 0)
	s.robots[2].move = Vector2(1, 0)
	run(s, 0.3, false)
	check(s.robots[1].y > 2.0 and s.robots[2].y == 0.0, "the springboard throws team mates, not opponents")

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
