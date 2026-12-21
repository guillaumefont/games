extends SceneTree
## Skidit clean, switching from one drift to the other (a flick): a held 0.7 drift, then the wheel
## thrown to -0.7. Time from +20 to -20 degrees, the peak swing rate, and the overshoot past the
## angle held after. Per street car (Notch .. Kaiju) and for Skidit.
##   godot --headless --path . --script tools/probe/clean_flick.gd [-- '{"clean": {...}}']
func _init() -> void:
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	var pts := []
	for k in 16:
		var ang := TAU * k / 16.0
		pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
	var t := Sim.build_track({"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": "tarmac"}, 12.0)
	for phys in ["", "clean"]:
		for model: int in Sim.CLASS_MODELS["street"]:
			var tun := {} if phys == "" else {"physics": "clean"}.merged(extra)
			var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 9, "player_slot": 0, "tuning": tun, "car_class": "street", "player_model": model, "player_rating": Garage.rating(model)})
			var c := race.cars[0]
			race.time = 5.0
			c.s = 26.0
			c.vx = cos(c.va) * c.s
			c.vy = sin(c.va) * c.s
			var t_a := -1.0
			var t_b := -1.0
			var peak := 0.0
			var low := 0.0
			for i in 240:
				c.in_steer = 0.7 if i < 90 else -0.7
				c.in_analog = true
				var b0 := c.body_slip
				Sim.step_race(race, 1.0 / 60.0)
				c.wrong_t = 0.0
				if i >= 90:
					peak = maxf(peak, absf(Sim.wrap_angle(c.body_slip - b0)) * 60.0)
					low = minf(low, c.body_slip)
					if t_a < 0.0 and c.body_slip < deg_to_rad(20.0):
						t_a = i / 60.0
					if t_b < 0.0 and c.body_slip < deg_to_rad(-20.0):
						t_b = i / 60.0
			print("%-6s %-8s +20 to -20 deg in %.2f s, swing peak %3.0f deg/s, deepest %3.0f, settles %3.0f" % [phys if phys != "" else "skidit", Garage.MODELS[model].name, t_b - t_a, rad_to_deg(peak), rad_to_deg(low), rad_to_deg(c.body_slip)])
	quit()
