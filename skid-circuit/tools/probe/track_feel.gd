extends SceneTree
## How drivable circuits are, one line each: the test thumb (drift_test's), a clumsy thumb (2 seeds)
## and a three-rival drift race. Compare a layout change before and after with the same drivers.
## godot --headless --path . --script tools/probe/track_feel.gd -- <id>...
func _init() -> void:
	for id: String in OS.get_cmdline_user_args():
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var kmax := 0.0
		for i in t.n:
			kmax = maxf(kmax, absf(t.curv[i]))
		var r := ThumbDrift.drive(def, {}, {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0}, 1)
		var clumsy := 0.0
		for sd in 2:
			clumsy += ThumbDrift.drive(def, {}, {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3}, sd + 1).get("lost_off", 0) / 2.0
		seed(id.hash())
		var race := Sim.make_race(t, {"rivals": Drift.RACE_RIVALS, "no_player": true, "mode": "drift_race", "laps": Drift.RACE_LAPS, "car_class": Sim.track_class(def)})
		var b := Drift.battle(race, id.hash())
		var where := {}
		while not b.over and race.time < 400.0:
			Drift.drive_rivals(b, race)
			var before := {}
			for c in race.cars:
				before[c] = b.scores[c].lost
			b.step(race, 1.0 / 60.0, Sim.step_race(race, 1.0 / 60.0))
			for c in race.cars:
				if b.scores[c].lost > before[c]:
					var key := "(%d,%d)" % [roundi(t.x[c.idx] / 10.0) * 10, roundi(t.y[c.idx] / 10.0) * 10]
					where[key] = where.get(key, 0) + 1
		var rb := 0.0
		var ro := 0.0
		var each := []
		for c in race.cars:
			each.append(b.scores[c].lost)
			rb += b.scores[c].average() / race.cars.size()
			ro += b.scores[c].lost / float(race.cars.size())
		print("%-20s %5d m R%5.1f | thumb %2.0f/100 walls %d off %d lap %3.0f s, %.2f par | clumsy off %4.1f | rivals %2.0f/100 off %.1f, race %3.0f s" % [id, t.length, 1.0 / kmax, r.avg, r.walls, r.lost, r.time / 2.0, r.score / Drift.par(def), clumsy, rb, ro, race.time])
		if OS.get_environment("WHERE") != "":
			print("   rivals off at ", where, " each ", each)
	quit()
