extends SceneTree
## Usage: godot --headless --path . --script tools/inlane_speed.gd
## Bot games: speed (real cm/s) of balls crossing the inlane line (y 26) and the time they take
## to reach the flipper guide (y 19), split by ramp returns and everything else.
func _init() -> void:
	var rows := {"ramp": [], "other": []}
	for g in 8:
		var s := Sim.new(g + 3)
		var bot := Bot.new(g + 11)
		s.start_game()
		var track := {}      # ball -> [t0, v0, kind]
		var last_ramp := {}  # ball -> time of last ramp exit
		var n := 0
		while s.state != "over" and n < 60 * 60 * 12:
			s.step(bot.input(s))
			n += 1
			var t := n / 60.0
			for e in s.events:
				if e[0] == "ramp":
					for b in s.balls:
						if b.p.y < 32.0:
							last_ramp[b] = t
			for b in s.balls:
				var inl: bool = b.layer == 0 and (b.p.x < 9.0 or b.p.x > 39.0) and b.p.x > 4.4 and b.p.x < 43.6
				if inl and b.p.y < 26.5 and b.p.y > 25.0 and b.v.y < 0.0 and not track.has(b):
					track[b] = [t, b.v.length() * Sim.SPEED, "ramp" if t - last_ramp.get(b, -9.0) < 1.0 else "other"]
				if track.has(b) and b.p.y < 19.0:
					var r: Array = track[b]
					rows[r[2]].append([r[1], t - r[0]])
					track.erase(b)
				if track.has(b) and t - track[b][0] > 3.0:
					track.erase(b)
	for k in rows:
		var a: Array = rows[k]
		if a.is_empty():
			continue
		var sv := 0.0
		var st := 0.0
		for r in a:
			sv += r[0]
			st += r[1]
		print("%s: %d balls, speed at the inlane %.0f cm/s, %.2f s to the guide" % [k, a.size(), sv / a.size(), st / a.size()])
	quit()
