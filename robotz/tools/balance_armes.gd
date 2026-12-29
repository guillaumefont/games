extends SceneTree
## Every weapon against every other, on the same robots: godot --headless --path . --script tools/balance_armes.gd
## In four pieces at once: add -- 0, -- 1, -- 2, -- 3 and give the outputs to tools/balance_armes.py.
## A weapon of a higher strength should win more, two of the same strength should be close.

func _initialize() -> void:
	var W := Parts.ARMES.keys()
	var args := OS.get_cmdline_user_args()
	var hosts := [
		func(w): return Parts.make("compact", "roues", "casque", ["grand"], [w]),
		func(w): return Parts.make("compact", "pattes", "casque", ["grand"], [w]),
		func(w): return Parts.make("large", "jambes", "casque", ["grand", "petit"], [w, "fusil"], w),
		func(w): return Parts.make("large", "roues", "antenne", ["grand", "petit"], [w, "fusil"])]
	for i in W.size():
		for j in range(i + 1, W.size()):
			for h in hosts.size():
				for k in [0, 1]:
					if args.size() > 0 and (i + j * 3 + h + k * 2) % 4 != int(args[0]):
						continue
					var a: String = W[i] if k == 0 else W[j]
					var b: String = W[j] if k == 0 else W[i]
					var s := Sim.new(hosts[h].call(a), hosts[h].call(b))
					var bots := [Bot.new(0, 1.0), Bot.new(1, 0.95)]
					while not s.over:
						for x in bots: x.think(s)
						s.step()
						s.events.clear()
					print("D %s %s %d %.1f" % [W[i], W[j], 2 if s.winner < 0 else 0 if s.winner == k else 1, s.time])
	quit()
