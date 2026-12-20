extends SceneTree
## Held wheel from 95 km/h on an open ground: after 1 and 3 s, the slide angle, the speed and the
## radius of the path, Skidit vs Skidit clean. The arc per wheel is what a thumb learns.
##   godot --headless --path . --script tools/probe/arc_wheel.gd [-- '{"clean": {...}}']
func _init() -> void:
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	for ground in ["tarmac", "gravel", "ice"]:
		var pts := []
		for k in 16:
			var ang := TAU * k / 16.0
			pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
		var t := Sim.build_track({"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": ground}, 12.0)
		var cls: String = {"tarmac": "street", "gravel": "rally", "ice": "ice"}[ground]
		for tun in [{}, {"physics": "clean"}.merged(extra)]:
			var line := "%-7s %-6s" % [ground, "clean" if tun.has("physics") else "skidit"]
			for w in [0.2, 0.3, 0.5, 0.7, 0.9, 1.0]:
				var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 9, "player_slot": 0, "tuning": tun, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
				var c := race.cars[0]
				race.time = 5.0
				c.s = 26.5
				c.vx = cos(c.va) * c.s
				c.vy = sin(c.va) * c.s
				var got := ""
				for i in 180:
					c.in_steer = w
					c.in_analog = true
					var va0 := c.va
					Sim.step_race(race, 1.0 / 60.0)
					c.wrong_t = 0.0
					if i == 59 or i == 179:
						var pr := absf(Sim.wrap_angle(c.va - va0)) * 60.0
						got += "%s%.0f/%.0f/R%.0f" % ["" if i == 59 else " ", rad_to_deg(absf(c.body_slip)), c.s * 3.6, c.s / maxf(pr, 1e-3)]
				line += " | w%.1f %s" % [w, got]
			print(line)
	print("(angle deg / km/h / path radius m, after 1 s and after 3 s)")
	quit()
