extends SceneTree
## Plays the whole progression with materials: godot --headless --path . --script tools/ladder.gd -- 0.6 37
## At each opponent, tries every robot the player could build by then, and fights the best earlier opponent
## again for materials when none of them wins. Shows how many robots win and how many fights it takes.

func builds() -> Array:
	var out := []
	for c in Parts.CORPS:
		for bas in Parts.CORPS[c].bas:
			for t in Parts.TETES:
				for arm in Parts.BRAS.keys().slice(0, int(Parts.CORPS[c].bras)):
					for w in Parts.ORDRE:
						for n in [1, 2, 3, 4]:
							# n times the same weapon, and rifles in half of the robots
							for more in ["", "fusil"]:
								var b := Parts.make(c, bas, t, [arm, arm])
								for p in Parts.weapon_places(b):
									var it: String = w if Parts.weapons_of(b).count(w) < n else more
									if it == "" or Parts.fits(b, p, it):
										Parts.put(b, p, it)
								if Parts.weight(b) <= Parts.BAS[bas].charge:
									out.append(b)
	return out


## Materials left after building it, or {} when it is too dear.
func afford(st: Stock, b: Dictionary) -> Stock:
	var s := Stock.from_dict(st.to_dict().duplicate(true))
	# the parts it does not use are taken apart
	for k in s.pieces.keys():
		while s.recycle(k, b):
			pass
	var need := Stock.parts_of(b)
	for k in need:
		while s.owned(k) < need.count(k):
			if not s.build_part(k):
				return null
	return s


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var level := float(a[0]) if a.size() > 0 else 0.6
	var one := int(a[1]) if a.size() > 1 else 37
	var all := builds()
	var st := Stock.new()
	st.gain(Stock.DEPART)
	var foes := Parts.opponents()
	var total := 0
	for i in foes.size():
		var again := 0
		while true:
			var tried := 0
			var wins := []
			var time := 0.0
			for n in all.size() + 1:
				var b: Dictionary = all[n] if n < all.size() else Parts.starter()
				if (n + again * 7) % one != i % one and n < all.size():
					continue   # one robot in 37 is enough, or the second argument
				if Parts.weapons_of(b).any(func(w): return Parts.ORDRE.find(w) > i):
					continue   # still locked
				var after := afford(st, b)
				if after == null:
					continue
				tried += 1
				var teams := Parts.teams(i)
				var robot := func(x): return x.robot
				var s := Sim.new([b] + teams.allies.map(robot), teams.foes.map(robot))
				var bots := [Bot.new(0, level)]
				for o in teams.allies + teams.foes:
					bots.append(Bot.new(bots.size(), o.niveau))
				while not s.over:
					for x in bots: x.think(s)
					s.step()
					s.events.clear()
				time += s.time
				if s.winner == 0:
					wins.append([s.robots[0].life(), b, after])
			if not wins.is_empty() or again > 5:
				print("%-10s %3d of %3d robots win, %d extra fights, %2.0f s on average" % [foes[i].nom, wins.size(), tried, again, time / tried])
				total += 1 + again
				if not wins.is_empty():
					# keeps most of its materials: the cheapest of the winners
					wins.sort_custom(func(x, y): return x[2].fer + x[2].cuivre + x[2].cristal > y[2].fer + y[2].cuivre + y[2].cristal)
					st = wins[0][2]
				break
			again += 1
			st.gain(Stock.loot(foes[maxi(0, i - 1)].robot))
		st.gain(Stock.loot(foes[i].robot))
	print("fights to the end: ", total)
	quit()
