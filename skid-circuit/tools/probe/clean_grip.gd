extends SceneTree
## Skidit clean, turning without drifting: for wheels under the slide point, the slide angle and the
## radius of the turn at 70 and 100 km/h (held 1.5 s, speed held). Skidit for comparison.
##   godot --headless --path . --script tools/probe/clean_grip.gd [-- '{"clean": {...}}']
func _init() -> void:
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	var t := Sim.build_track(Tracks.ALL[0])
	t.half = 1e9
	t.wall = 1e9
	for phys in ["", "clean"]:
		var tun: Dictionary = Sim.TUNING.duplicate()
		if phys != "":
			tun.physics = phys
			tun.merge(extra, true)
		for kmh in [70.0, 100.0]:
			var line := "%-6s %3.0f km/h:" % [phys if phys != "" else "skidit", kmh]
			for w in [0.1, 0.15, 0.2, 0.25, 0.3, 0.35]:
				var c := Sim.Car.new()
				for k in int(6.0 / Sim.PHYS_DT):
					Sim.step_car(c, Sim.PHYS_DT, tun, t)
				c.in_analog = true
				var turned := 0.0
				var n := int(1.5 / Sim.PHYS_DT)
				for k in n:
					c.in_steer = w
					c.s = kmh / 3.6
					c.vx = cos(c.va) * c.s
					c.vy = sin(c.va) * c.s
					var va0 := c.va
					Sim.step_car(c, Sim.PHYS_DT, tun, t)
					if k >= n - int(0.5 / Sim.PHYS_DT):
						turned += absf(Sim.wrap_angle(c.va - va0))
				line += "  w%.2f %2.0fdeg R%4.0f" % [w, rad_to_deg(absf(c.body_slip)), c.s / maxf(1e-4, turned / 0.5)]
			print(line)
	quit()
