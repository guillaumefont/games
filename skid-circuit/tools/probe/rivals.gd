extends SceneTree
## How the drift race rivals drive (Drift.drive): on every drift circuit (both ways, tarmac and
## dirt), races the rivals and prints, per rival, the score, the average bend, links, trips off,
## wall hits, spins and the finish time, then totals per ground and per rival skill.
## Run: godot --headless --path . --script tools/probe/rivals.gd -- [solo] [quiet] [style=N] [real]
##   real: everyone on realistic physics (Settings > Physics)
##   solo: one rival alone (its own driving, no traffic); quiet: totals only; style=N: that skill.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var solo := "solo" in args
	var style := -1
	var seeds := 1
	for a: String in args:
		if a.begins_with("style="):
			style = int(a.trim_prefix("style="))
		if a.begins_with("seeds="):
			seeds = int(a.trim_prefix("seeds="))
	var tot := {}
	var rt := {"physics": "real"}
	var skt := {}  # Skidit model numbers to try: tj={"accel_k": 1.0, ...}
	for a: String in args:
		if a.begins_with("tj="):
			skt = JSON.parse_string(a.trim_prefix("tj="))
	for a: String in args:
		if a.begins_with("rv="):  # Drift.REAL_* driver numbers to try, as JSON
			var o: Dictionary = JSON.parse_string(a.trim_prefix("rv="))
			if o.has("KICK"): Drift.REAL_KICK = o.KICK
			if o.has("HOLD"): Drift.REAL_HOLD = o.HOLD
			if o.has("ANGLE_K"): Drift.REAL_ANGLE_K = o.ANGLE_K
			if o.has("LINE_K"): Drift.REAL_LINE_K = o.LINE_K
			if o.has("KICK_AHEAD"): Drift.REAL_KICK_AHEAD = o.KICK_AHEAD
			if o.has("LINE_SHARE"): Drift.REAL_LINE_SHARE = o.LINE_SHARE
		if a.begins_with("rj="):  # Sim.REAL numbers to try, as JSON
			rt.real = JSON.parse_string(a.trim_prefix("rj="))
	var t0 := Time.get_ticks_msec()
	var runs := []
	for sd in seeds:
		for id: String in Tracks.variants():
			runs.append([id, sd])
	for run: Array in runs:
		var id: String = run[0]
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var cls := Sim.track_class(def)
		var line: String = id + ":"
		seed(id.hash() + run[1] * 7919)
		var race := Sim.make_race(t, {"rivals": 1 if solo else Drift.RACE_RIVALS, "no_player": true, "mode": "drift_race", "laps": Drift.RACE_LAPS, "car_class": cls, "tuning": rt if "real" in args else skt})
		var b := Drift.battle(race)
		var st := {}
		var k := 0
		for c in race.cars:
			st[c] = {"spins": 0, "spun": false, "sheet": [], "style": k if style < 0 else style}
			if style >= 0:
				b.rivals[c] = Drift.make_rival(style)
			for a: String in args:
				for key in ["angle", "react", "shake", "slip"]:
					if a.begins_with(key + "="):
						(b.rivals[c] as Drift.Rival).set(key, float(a.trim_prefix(key + "=")))
			(b.rivals[c] as Drift.Rival).rng.seed = id.hash() + k + run[1] * 7919
			k += 1
		var dt := 1.0 / 60.0
		while not b.over and race.time < 400.0:
			Drift.drive_rivals(b, race)
			for pair in b.step(race, dt, Sim.step_race(race, dt)):
				if pair[1].type == "judge":
					st[pair[0]].sheet.append(pair[1].score)
			for c in race.cars:
				var sl := absf(c.body_slip)
				if sl > deg_to_rad(75.0) and not st[c].spun:
					st[c].spins += 1
				st[c].spun = sl > deg_to_rad(60.0)
		for c in b.order(race):
			var d: Drift = b.scores[c]
			line += "\n   %-6s %d %6d  avg %3d  judged %2d links %2d off %d walls %2d spins %d  %s  %s" % [c.name, st[c].style, d.score, d.average(), d.judged, d.links, d.lost, c.knocks, st[c].spins, ("%.1fs" % c.finish_time) if c.finished else "DNF", str(st[c].sheet) if "-v" in args else ""]
			for key: String in ["dirt" if cls == "rally" else "tarmac"]:
				if not tot.has(key):
					tot[key] = {"avg": 0.0, "n": 0, "links": 0, "off": 0, "walls": 0, "spins": 0, "judged": 0, "score": 0}
				tot[key].avg += d.average(); tot[key].n += 1; tot[key].links += d.links; tot[key].off += d.lost
				tot[key].walls += c.knocks; tot[key].spins += st[c].spins; tot[key].judged += d.judged; tot[key].score += d.score
		if not "quiet" in args:
			print(line)
	for key in tot:
		var v: Dictionary = tot[key]
		print("%-8s per race: score %5.0f, avg bend %.0f, links %.1f/%.1f judged, off %.2f, walls %.1f, spins %.2f" % [key, float(v.score) / v.n, v.avg / v.n, float(v.links) / v.n, float(v.judged) / v.n, float(v.off) / v.n, float(v.walls) / v.n, float(v.spins) / v.n])
	print("(%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	quit()
