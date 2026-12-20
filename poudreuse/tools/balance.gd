extends SceneTree
## Balance check: the bot skis every piste with three lookaheads; prints time, challenge, falls.
##   godot --headless --path . --script tools/balance.gd
func _init():
	var d := Domain.new()
	for p in d.pistes:
		var line := "%-10s" % p.id
		for look in [26.0, 50.0, 80.0]:
			var bot := Bot.new()
			bot.look = look
			var r := Run.new(d, p)
			while not r.done and r.time < 400:
				r.step(1.0/60.0, bot.steer(r))
			line += "  look %d: %.1fs %s c%d" % [look, r.time, "ok" if r.success else "--", r.skier.crashes]
		print(line)
	quit()
