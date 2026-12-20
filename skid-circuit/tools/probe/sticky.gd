extends SceneTree
# Drift stickiness (Guillaume, 2026-12-20: "You're in drift mode, it's hard to get out of it, and when
# you're in not drift mode, it's hard to get into it"). On an open ground at race pace, a thumb on
# the touch wheel sweeps slowly up to full lock and back down: the slide angle at each wheel going up
# vs coming down (the gap is the stickiness), then step tests: from straight to wheel w, the time to
# 10 degrees; from a 0.7 drift to wheel w, the time under 6 degrees.
#   godot --headless --path . --script tools/probe/sticky.gd [-- '{"tuning key": value}']
func _init() -> void:
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	for ground in ["tarmac", "gravel"]:
		var pts := []
		for k in 16:
			var ang := TAU * k / 16.0
			pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
		var def := {"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": ground}
		var t := Sim.build_track(def, 12.0)
		var cls := "street" if ground == "tarmac" else "rally"
		print("== %s (%s starter)" % [ground, cls])
		# held for 1.5 s: from driving straight, and from a 0.7 drift (same wheel, the gap is the stickiness)
		var l0 := "wheel       "
		var l1 := "from grip   "
		var l2 := "from drift  "
		for k in 10:  # (full lock from straight spins the car round on the open ground)
			var w := k * 0.1
			l0 += "%5.1f" % w
			for from_drift in [false, true]:
				var p := _car(t, cls, extra)
				var race: Sim.Race = p[0]
				var c: Sim.Car = p[1]
				for i in 150:
					c.in_steer = 0.7 if from_drift and i < 60 else w
					c.in_analog = true
					Sim.step_race(race, 1.0 / 60.0)
					c.s = maxf(c.s, 24.0)  # hold the pace (an open ground has no bends to slow for)
				if from_drift:
					l2 += "%5.0f" % rad_to_deg(absf(c.body_slip))
				else:
					l1 += "%5.0f" % rad_to_deg(absf(c.body_slip))
		print(l0 + "   (slide angle after 1.5 s at 86 km/h, degrees)")
		print(l1)
		print(l2)
		var into := "into a drift (s to 10 deg): "
		for w2 in [0.2, 0.3, 0.4, 0.5, 0.7]:
			var p := _car(t, cls, extra)
			var race: Sim.Race = p[0]
			var c: Sim.Car = p[1]
			var tt := -1.0
			for i in 180:
				c.in_steer = w2
				c.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
				if absf(c.body_slip) > deg_to_rad(10.0):
					tt = (i + 1) / 60.0
					break
			into += " w%.1f:%s" % [w2, ("%.2f" % tt) if tt >= 0.0 else "never"]
		print(into)
		var out := "out of a 0.7 drift (s under 6 deg): "
		for w2 in [0.0, 0.1, 0.2, 0.3, -0.2]:
			var p := _car(t, cls, extra)
			var race: Sim.Race = p[0]
			var c: Sim.Car = p[1]
			for i in 90:
				c.in_steer = 0.7
				c.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
			var tt := -1.0
			for i in 240:
				c.in_steer = w2
				c.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
				if absf(c.body_slip) < deg_to_rad(6.0):
					tt = (i + 1) / 60.0
					break
			out += " w%.1f:%s" % [w2, ("%.2f" % tt) if tt >= 0.0 else "never"]
		print(out)
	quit()


func _car(t: Sim.Track, cls: String, extra: Dictionary) -> Array:
	var tun := extra.duplicate()
	var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 9, "player_slot": 0, "tuning": tun, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
	var c := race.cars[0]
	race.time = 5.0
	c.s = 26.0
	c.vx = cos(c.va) * c.s
	c.vy = sin(c.va) * c.s
	for i in 30:
		Sim.step_race(race, 1.0 / 60.0)
	return [race, c]
