extends SceneTree
# The arc a car drifts: each class's slowest and fastest car reach their pace on Drift Park's
# straight, then hold the wheel at 0.7; the path's radius 0.8 s later, and the speed.
#   godot --headless --path . --script tools/probe/arc.gd
func _init() -> void:
	for id: String in ["driftpark", "driftpark-dirt", "frozenlake"]:
		var def := Tracks.by_id(id)
		var cls := Sim.track_class(def)
		var models: Array = Sim.CLASS_MODELS[cls]
		var line: String = id + ":"
		for m: int in [models[0], models[models.size() - 1]]:
			var t := Sim.build_track(def)
			var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 2, "player_slot": 0, "tuning": {}, "car_class": cls, "player_model": m, "player_rating": Garage.rating(m)})
			var p := race.cars[0]
			for i in 900:
				p.in_steer = 0.0
				Sim.step_race(race, 1.0 / 60.0)
				if race.time > 2.5:
					break
			var v0 := p.s
			var va0 := p.va
			for i in 48:
				p.in_steer = -0.7
				p.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
			var va1 := p.va
			for i in 12:
				p.in_steer = -0.7
				p.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
			var rate := absf(Sim.wrap_angle(p.va - va1)) / 0.2
			line += "  %s: in %.0f m/s, radius %.0f m at %.0f m/s, %.0f deg" % [Garage.MODELS[m].name, v0, p.s / maxf(rate, 0.01), p.s, rad_to_deg(absf(p.body_slip))]
		print(line)
	quit()
