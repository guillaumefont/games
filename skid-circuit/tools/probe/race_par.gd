extends SceneTree
## How hard a drift race is to win: races the three rivals on one track and prints each one's
## score as a share of par (Score Attack medals are 0.25 / 0.5 / 0.8 of par), so the field can be
## compared with the medals a player earns alone.
## Run: godot --headless --path . --script tools/probe/race_par.gd -- <track id> [seeds=N]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0]
	var seeds := 1
	for a: String in args:
		if a.begins_with("seeds="):
			seeds = int(a.trim_prefix("seeds="))
	var def := Tracks.by_id(id)
	var p := Drift.par(def) * Drift.RACE_LAPS / Drift.LAPS
	var cls := Sim.track_class(def)
	var sums := [0.0, 0.0, 0.0]
	var offs := [0.0, 0.0, 0.0]
	for sd in seeds:
		var t := Sim.build_track(def)
		seed(id.hash() + sd * 7919)
		var race := Sim.make_race(t, {"rivals": Drift.RACE_RIVALS, "no_player": true, "mode": "drift_race", "laps": Drift.RACE_LAPS, "car_class": cls})
		var b := Drift.battle(race, id.hash() + sd * 7919)
		var dt := 1.0 / 60.0
		while not b.over and race.time < 400.0:
			Drift.drive_rivals(b, race)
			b.step(race, dt, Sim.step_race(race, dt))
		var k := 0
		for c in race.cars:
			sums[k] += (b.scores[c] as Drift).score / p / seeds
			offs[k] += (b.scores[c] as Drift).lost / float(seeds)
			k += 1
	print("%-22s par %6.0f  ace %.2f  pro %.2f  club %.2f   off %.1f %.1f %.1f" % [id, p, sums[0], sums[1], sums[2], offs[0], offs[1], offs[2]])
	quit()
