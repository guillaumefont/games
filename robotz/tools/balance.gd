extends SceneTree
## Bots fight every sensible robot against every other: godot --headless --path . --script tools/balance.gd

var shard := 0

func builds() -> Array:
	var out := []
	var W := ["fusil", "scie", "flammes", "roquettes"]
	for c in Parts.CORPS:
		for bas in Parts.CORPS[c].bas:
			for t in Parts.TETES:
				var arms := [["petit", "petit"], ["grand"]] if c == "compact" else [["moyen", "moyen"], ["grand", "petit"], ["petit", "petit", "petit"]]
				for a in arms:
					for w in W:
						if w == "roquettes" and not a.has("grand"):
							continue
						var ws := []
						for x in a:
							ws.append(w if Parts.weapon_fits(w, x) else "fusil")
						out.append(Parts.make(c, bas, t, a, ws))
	return out

func _initialize() -> void:
	var B := builds()
	var win := {}
	var n := {}
	var duel := {}
	var times := []
	var ends := {}
	var falls := 0
	var fights := 0
	for i in B.size():
		for j in range(i + 1, B.size()):
			if (i * 7 + j * 3) % 8 != shard:
				continue
			var s := Sim.new(B[i], B[j])
			var bots := [Bot.new(0, 1.0), Bot.new(1, 1.0)]
			while not s.over:
				for b in bots: b.think(s)
				s.step()
				s.events.clear()
			fights += 1
			times.append(s.time)
			ends[s.cause] = ends.get(s.cause, 0) + 1
			for k in 2:
				if s.robots[k].fallen: falls += 1
				var b: Dictionary = [B[i], B[j]][k]
				var keys := {b.bas: 1, b.corps: 1, b.tete: 1, b.armes.bras[0]: 1, "+".join(b.bras): 1, "%s/%s/%s/%s/%s" % [b.corps, b.bas, b.tete, "+".join(b.bras), b.armes.bras[0]]: 1}
				for key in keys:
					n[key] = n.get(key, 0) + 1
					if s.winner == k: win[key] = win.get(key, 0) + 1
			for pair in [[B[i].bas, B[j].bas], [B[i].armes.bras[0], B[j].armes.bras[0]]]:
				if pair[0] != pair[1] and s.winner >= 0:
					var x: String = pair[s.winner] + ">" + pair[1 - s.winner]
					duel[x] = duel.get(x, 0) + 1
	times.sort()
	print(B.size(), " robots, ", fights, " fights. median ", times[times.size() / 2], " p10 ", times[times.size() / 10], " p90 ", times[times.size() * 9 / 10], " ends ", ends, " falls/robot ", falls / 2.0 / fights)
	var keys := n.keys()
	keys.sort_custom(func(a, b): return win.get(a, 0) / float(n[a]) > win.get(b, 0) / float(n[b]))
	for k in keys:
		if not "/" in k or keys.find(k) < 6 or keys.find(k) > keys.size() - 6: print("  %5.1f %% %s" % [100.0 * win.get(k, 0) / n[k], k])
	print(duel)
	quit()
