extends SceneTree
## What a visit to the bumper zone gives in real play: bot games, and for each visit (ball on the
## floor inside x 25.4..47.1 above y 80) the pop hits, top lanes lit / turned off, points and time.
##   godot --headless --path . --script tools/zone_probe.gd -- [board_id] [games]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() > 0 else "ensemble"
	var games: int = int(a[1]) if a.size() > 1 else 8
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://boards/%s.json" % id))
	var visits := []
	for g in games:
		var sim := Sim.new(500 + g, spec)
		var bot := Bot.new(500 + g)
		sim.step({"start": true})
		var cur = null
		for i in int(20.0 * 60.0 * Sim.HZ):
			var lanes_before: Array = sim.lanes.duplicate()
			var score_before: int = sim.score
			sim.step(bot.input(sim))
			if sim.state == "over":
				break
			var b = sim.balls[0] if sim.balls.size() > 0 else null
			var inside: bool = b != null and b.layer == 0 and b.p.x > 25.4 and b.p.x < 47.1 and b.p.y > 79.0
			if inside and cur == null:
				cur = {"pops": 0, "lit": 0, "off": 0, "pts": 0, "t": 0.0, "from": "L" if b.p.x < 36 else "R", "at": b.p, "v": b.v}
			if cur != null:
				cur.t += 1.0 / Sim.HZ
				cur.pts += sim.score - score_before
				for e in sim.events:
					if e[0] == "bumper":
						cur.pops += 1
					elif e[0] == "lane":
						if lanes_before[e[1]]:
							cur.off += 1
						else:
							cur.lit += 1
				if not inside:
					visits.append(cur)
					cur = null
	var n := visits.size()
	var tot := {"pops": 0, "lit": 0, "off": 0, "pts": 0, "t": 0.0}
	var dull := 0
	var nolane := 0
	for v in visits:
		for k in tot:
			tot[k] += v[k]
		if v.pops <= 1 and v.lit == 0:
			dull += 1
		if v.lit + v.off == 0:
			nolane += 1
			if OS.get_environment("ZP_V") != "":
				print("  no lane: in at (%.1f,%.1f) v (%.0f,%.0f), pops %d, %.1f s" % [v.at.x, v.at.y, v.v.x, v.v.y, v.pops, v.t])
	print("%s: %d visits in %d games (%.1f/game) | per visit: pops %.2f, lanes lit %.2f, lanes off %.2f, pts %.0f, %.1f s | dull (<=1 pop, nothing lit) %.0f%% | no lane %.0f%%" % [
		id, n, games, n / float(games), tot.pops / float(n), tot.lit / float(n), tot.off / float(n),
		tot.pts / float(n), tot.t / n, 100.0 * dull / n, 100.0 * nolane / n])
	quit()
