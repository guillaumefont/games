extends SceneTree
## Whole races without a screen, the player ridden at several levels: places, gaps, falls.


func _initialize() -> void:
	var c := Course.new()
	for level: float in [1.0, 1.3, 1.8, 2.6]:
		for n in 2:
			seed(n + 1)
			var race := Race.new(c)
			race.go()
			var b := Bot.new()
			b.others = race.riders
			b.jumps = level < 2.0
			race.mine().pace = level
			var falls := [0, 0, 0, 0]
			var bumps := 0
			var swaps := 0
			var last := []
			while race.times.has(0.0) and race.clock < 150.0:
				race.step(1.0 / 60.0, b.steer(race.mine()), b.pop(race.mine()))
				for i in 4:
					if race.riders[i].down > Rider.DOWN_TIME - 0.001:
						falls[i] += 1
						print("   fall %d at s %d u %.1f bump %.1f net %.1f" % [i, race.riders[i].s, race.riders[i].u, race.riders[i].bumped, race.riders[i].netted])
					bumps += 1 if race.riders[i].bumped > 0.5 else 0
				if race.order() != last:
					swaps += 1
					last = race.order()
			print("player drag %.1f: place %d, times %s, falls %s, bumps %d, swaps %d" % [level, race.place_of(race.me),
				race.times.map(func(t: float) -> String: return "%.1f" % t), falls, bumps, swaps])
	quit()
