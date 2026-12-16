extends SceneTree
# A drift at 0.7 wheel, then the thumb eases to a wheel under the slide point: how long it stays
# sideways (past 10 degrees). godot --headless --path . --script tools/probe/shallow.gd
func _init() -> void:
	for id: String in ["driftpark", "driftpark-dirt", "frozenlake"]:
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var cls := Sim.track_class(def)
		var line: String = id + ":"
		for w2 in [0.0, 0.15, 0.3, 0.4]:
			var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 2, "player_slot": 0, "tuning": {}, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
			var p := race.cars[0]
			for i in 600:
				Sim.step_race(race, 1.0 / 60.0)
				if p.s > 22.0 and race.time > 2.0:
					break
			var held := 0.0
			var ang := []
			for i in 150:
				p.in_steer = -0.7 if i < 45 else -w2
				p.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
				if p.knocks > 0:
					break
				if i >= 45 and absf(p.body_slip) > deg_to_rad(10.0) and held == (i - 45) / 60.0:
					held = (i - 44) / 60.0
				if i == 44 or i == 74 or i == 104:
					ang.append(rad_to_deg(absf(p.body_slip)))
			line += "  wheel %.2f: sideways %.2f s more (%s deg)" % [w2, held, "/".join(ang.map(func(x): return "%.0f" % x))]
		print(line)
	quit()
