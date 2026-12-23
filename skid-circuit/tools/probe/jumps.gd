extends SceneTree
## Every flight over the jumps in a rivals' race on dirt, per circuit: speed at the lip, time in the
## air, how hard the landing, trips off the road. A flight that lands on the deck hops off it again.
## godot --headless --path . --script tools/probe/jumps.gd -- mesa-dirt quarrysweep
func _init() -> void:
	for id: String in OS.get_cmdline_user_args():
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		seed(id.hash())
		var race := Sim.make_race(t, {"rivals": Drift.RACE_RIVALS, "no_player": true, "mode": "drift_race", "laps": Drift.RACE_LAPS, "car_class": Sim.track_class(def)})
		var b := Drift.battle(race, id.hash())
		var up := {}
		var out := []
		while not b.over and race.time < 200.0:
			Drift.drive_rivals(b, race)
			b.step(race, 1.0 / 60.0, Sim.step_race(race, 1.0 / 60.0))
			for c in race.cars:
				if c.air and not up.has(c):
					up[c] = c.s
				elif not c.air and up.has(c):
					out.append("%.0f m/s %.2f s" % [up[c], c.air_t])
					up.erase(c)
		print("%s: %s | off %s, walls %s, bends %s" % [id, ", ".join(out), race.cars.map(func(c): return b.scores[c].lost), race.cars.map(func(c): return c.knocks), race.cars.map(func(c): return b.scores[c].average())])
	quit()
