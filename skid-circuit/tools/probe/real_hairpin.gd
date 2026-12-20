extends SceneTree
# Realistic physics: a hairpin. From `v` m/s on open ground, wheel 0.5 for 1 s, then the wheel at `w` until
# the car has turned 180 degrees: prints how long it took, how wide the turn was (the most it got
# sideways from where it started, i.e. the hairpin's width) and the speed at the end.
#   godot --headless --path . --script tools/probe/real_hairpin.gd [-- draw|skidit] [-- {"REAL key": value}]
func _init() -> void:
	var pts := []
	for k in 12:
		var ang := TAU * k / 12.0
		pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
	var t := Sim.build_track({"id": "_scratch", "points": pts, "width": 1500.0, "runoff": 5.0}, 12.0)
	var cfg := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("{"):
			cfg = JSON.parse_string(a)
	var out := ""
	for v in [20.0, 27.0]:
		for w in [0.8, 0.9, 1.0]:
			var tun: Dictionary = Sim.TUNING.duplicate()
			tun.physics = "" if OS.get_cmdline_user_args().has("skidit") else "real"
			tun.real = cfg.duplicate()
			tun.real.foot_hot = 50.0
			if OS.get_cmdline_user_args().has("draw"):
				tun.real_draw = 1.0
			var c := Sim.Car.new()
			c.is_player = true
			var p0 := t.pos(0)
			c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
			c.vx = cos(c.h) * v; c.vy = sin(c.h) * v; c.s = v
			c.in_analog = true
			var h0 := c.h
			var turned := 0.0
			var last := c.h
			var wide := 0.0
			var tt := -1.0
			var x0 := Vector2(c.x, c.y)
			var side := Vector2(cos(h0 + PI / 2), sin(h0 + PI / 2))
			for k in 120 * 12:
				var tm := k / 120.0
				c.in_steer = 0.5 if tm < 1.0 else w
				Sim.step_car(c, 1.0 / 120.0, tun, t)
				c.wrong_t = 0.0
				turned += wrapf(atan2(c.vy, c.vx) - last, -PI, PI)
				last = atan2(c.vy, c.vx)
				if OS.get_cmdline_user_args().has("trace") and v > 25.0 and w > 0.95 and k % 30 == 0:
					print("  t%.2f turned %3.0f  slip %3.0f  %3.0fkm/h  sd %d  r %.2f" % [tm, rad_to_deg(turned), rad_to_deg(c.body_slip), c.s * 3.6, c.slide_dir, c.yaw_rate if "yaw_rate" in c else 0.0])
				if tm >= 1.0:
					wide = maxf(wide, absf((Vector2(c.x, c.y) - x0).dot(side)))
				if absf(turned) >= PI:
					tt = tm - 1.0
					break
			out += "  %2.0fkm/h w%.1f: %s wide %3.0fm %3.0fkm/h" % [v * 3.6, w, ("%4.1fs" % tt) if tt >= 0.0 else "NEVER", wide, c.s * 3.6]
		out += "\n"
	print(cfg, "\n", out)
	quit()
