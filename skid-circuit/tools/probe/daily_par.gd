extends SceneTree
## What a drive earns alone in each car and on each circuit, as a share of the circuit's par, for
## Daily.target (the daily challenge's score to beat): the autopilot, two laps, the middle of `seeds` runs.
## Run: godot --headless --path . --script tools/probe/daily_par.gd -- <track id,...> <car id,...> [seeds=N]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := 3
	for a: String in args:
		if a.begins_with("seeds="):
			seeds = int(a.trim_prefix("seeds="))
	Drift.aside = false
	for id in args[0].split(","):
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var p := Drift.par(def)
		for car in args[1].split(","):
			var mi: int = Garage.MODELS.map(func(m): return m.id).find(car)
			var got := []
			for sd in seeds:
				t.dirt.fill(0.0)
				var race := Sim.make_race(t, {"rivals": 0, "player_slot": 0, "mode": "drift", "laps": Drift.LAPS, "player_model": mi, "player_rating": Garage.rating(mi)})
				var me: Sim.Car = race.cars[0]
				me.ai = null
				var r := Drift.make_rival(3, 7 + sd * 7919)
				var d := Drift.new(t)
				while not me.finished and race.time < 300.0:
					Drift.drive(me, r, t, race.cars, race.time)
					Sim.step_race(race, 1.0 / 60.0)
					if me.lap >= 1 and not me.finished and race.time > 0.0:
						d.step(me, 1.0 / 60.0)
				d.bank()
				got.append(d.score / p)
			got.sort()
			print("%-20s %-9s par %6.0f  %.2f  %s" % [id, car, p, got[seeds / 2], str(got.map(func(x): return snappedf(x, 0.01)))])
	quit()
