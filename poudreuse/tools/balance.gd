extends SceneTree
## Balance check: the bot races every piste with three lookaheads; prints time (with
## penalties), gates passed, falls and top speed. Speed limits are set from it.
##   godot --headless --path . --script tools/balance.gd
func _init():
	var d := Domain.new()
	for p in d.pistes:
		var line := "%-10s %-9s %-7s %2d gates" % [p.id, p.challenge.race, p.challenge.rule, p.gates.size()]
		for gain in [3.0, 5.0, 8.0]:
			var bot := Bot.new()
			bot.gain = gain
			var r := Run.new(d, p)
			var top := 0.0
			while not r.done and r.time < 400:
				r.step(1.0/60.0, bot.steer(r))
				top = maxf(top, r.skier.speed)
			line += "  | g%d %.1fs +%d/%d c%d %dkm/h %s" % [gain, r.total(), r.gates_ok, r.gates_ok + r.gates_missed, r.skier.crashes, roundi(top * 3.6), "ok" if r.success else "--"]
		print(line)
	quit()
