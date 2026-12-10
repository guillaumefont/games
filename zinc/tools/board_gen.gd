extends SceneTree
## Generates a board from Guillaume's theory doc:
##   godot --headless --path . --script tools/board_gen.gd -- <archetype> <first seed> <candidates> <name> [out_dir]
## Writes boards/<name>.json (the board) and <out_dir>/<name>_dump.json (for tools/board_plan.py).

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var archetype: String = args[0]
	var seed0 := int(args[1])
	var count := int(args[2])
	var name: String = args[3]
	var out: String = args[4] if args.size() > 4 else "/tmp/gen"
	DirAccess.make_dir_recursive_absolute(out)
	var skel := {"name": "skeleton"}
	var flips := [BoardGen.measure(skel, 0), BoardGen.measure(skel, 1)]
	var ranked := []
	var seed_value := seed0
	var made := 0
	while made < count and seed_value < seed0 + count * 40:
		var spec := BoardGen.candidate(seed_value, archetype, flips)
		seed_value += 1
		if spec.is_empty():
			continue
		made += 1
		var sw := BoardGen.sweep(spec)
		var m := BoardGen.metrics(spec, sw, BoardGen.markov(spec, sw))
		ranked.append([m.fitness, spec, sw, m])
		print("seed %d F=%.2f shots=%d %s" % [spec.seed, m.fitness, m.shots.size(), m.tiers])
	ranked.sort_custom(func(a, b): return a[0] > b[0])
	for r in ranked:
		var spec: Dictionary = r[1]
		if r[0] < 0.75:
			print("no candidate reaches the doc's F 0.75")
			break
		if spec.has("scoop"):
			var ej := BoardGen.scoop_eject(spec)
			spec.scoop.kick = [ej[0].x, ej[0].y]
			spec.scoop.eject_rate = ej[1]
			print("  eject %s rate %.2f" % [ej[0], ej[1]])
			if ej[1] < 0.95:
				continue
			r[2] = BoardGen.sweep(spec)
			r[3] = BoardGen.metrics(spec, r[2], BoardGen.markov(spec, r[2]))
		var launch := BoardGen.launch_rate(spec)
		var rest := BoardGen.rest_points(spec, 4.0)
		print("check seed %d F=%.2f launch=%.2f rest=%d" % [spec.seed, r[0], launch, rest.size()])
		if launch < 0.95 or rest.size() > 0:
			continue
		var games := BoardGen.bot_games(spec, 3)
		print("  bot games end %s, %.0f s a ball" % [games[0], games[1]])
		if not games[0] or games[1] < 15.0:
			continue
		spec.name = name
		spec.id = name.to_snake_case()
		var nr: int = spec.ramps.size()
		var no: int = spec.orbits.size()
		var bits := ["%d ramp%s" % [nr, "" if nr == 1 else "s"], "%d orbit%s" % [no, "" if no == 1 else "s"]]
		if spec.has("scoop"):
			bits.append("saucer")
		if not spec.banks.is_empty():
			bits.append("drop targets")
		spec.about = "Generated · " + " · ".join(bits)
		spec.erase("plan")
		spec.fitness = r[0]
		spec.metrics = r[3].metrics
		var shots := []
		for sh in r[3].shots:
			shots.append({"flipper": sh.flipper, "shot": sh.shot, "ms": sh.total, "tier": sh.tier, "phi": sh.phi})
		spec.shots = shots
		var f := FileAccess.open("res://boards/%s.json" % name.to_snake_case(), FileAccess.WRITE)
		f.store_string(JSON.stringify(spec, "\t"))
		f.close()
		f = FileAccess.open(out + "/%s_dump.json" % name.to_snake_case(), FileAccess.WRITE)
		f.store_string(JSON.stringify(BoardGen.dump(spec, r[2])))
		f.close()
		print("kept seed %d" % spec.seed)
		break
	quit()
