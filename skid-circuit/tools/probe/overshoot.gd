extends SceneTree
## Overshoot probe: full lock for a while (too much angle), then countersteer at various depths.
func _init() -> void:
	for id in ["driftpark", "driftpark-dirt"]:
		for cs in [0.0, -0.2, -0.4, -0.6, -1.0]:
			var def := Tracks.by_id(id)
			var t := Sim.build_track(def)
			var cls := Sim.track_class(def)
			var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 2, "player_slot": 0, "tuning": {}, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
			var p := race.cars[0]
			for i in 600:
				Sim.step_race(race, 1.0 / 60.0)
				if p.s > 26.0 and race.time > 2.0:
					break
			var line := "%s cs %+.1f:" % [id, cs]
			var va0 := p.va
			for i in 150:
				p.in_steer = 1.0 if i < 60 else cs
				p.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
				if i % 10 == 9:
					line += " %.0f/%.0f/%.0f" % [rad_to_deg(p.body_slip), rad_to_deg(Sim.wrap_angle(p.va - va0)), p.s]
			print(line)
	quit()
