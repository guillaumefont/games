extends SceneTree
# Realistic physics: drift, come out, go back in. From 22 m/s on open ground: wheel `w` for 2 s (drift),
# then the exit wheel for `x` s, then `w` again (same way) or `-w` (the other way, a link). Prints the
# slide angle through it and how long the second drift takes to pass 25 degrees.
#   godot --headless --path . --script tools/probe/real_reenter.gd [-- draw|skidit] [-- {"REAL key": value}]
func _init() -> void:
	var pts := []
	for k in 12:
		var ang := TAU * k / 12.0
		pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
	var t := Sim.build_track({"id": "_scratch", "points": pts, "width": 1500.0, "runoff": 5.0}, 12.0)
	var draw := OS.get_cmdline_user_args().has("draw")
	var cfg := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("{"):
			cfg = JSON.parse_string(a)
	for case in [["same, centred 0.6 s", 0.8, 0.0, 0.6, 0.8], ["same, centred 1.2 s", 0.8, 0.0, 1.2, 0.8], ["same, eased to 0.3", 0.8, 0.3, 1.0, 0.8], ["same, eased to 0.1 0.5 s", 0.8, 0.1, 0.5, 0.8], ["same, eased to 0.1 0.8 s", 0.8, 0.1, 0.8, 0.8], ["same, eased to 0 0.4 s", 0.8, 0.0, 0.4, 0.6], ["link, straight across", 0.8, -0.8, 0.0, -0.8], ["link, via centre 0.4 s", 0.8, 0.0, 0.4, -0.8], ["link, countersteer 0.5 s", 0.8, -0.5, 0.5, -0.8], ["same, countersteer 0.4 s", 0.8, -0.5, 0.4, 0.8], ["same, countersteer 0.7 s", 0.8, -0.4, 0.7, 0.8], ["same, small counter 1 s", 0.8, -0.2, 1.0, 0.8]]:
		var tun: Dictionary = Sim.TUNING.duplicate()
		tun.physics = "" if OS.get_cmdline_user_args().has("skidit") else "real"
		tun.real = cfg.duplicate()
		tun.real.foot_hot = 50.0
		if draw:
			tun.real_draw = 1.0
		var c := Sim.Car.new()
		c.is_player = true
		var p0 := t.pos(0)
		c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
		c.vx = cos(c.h) * 22.0; c.vy = sin(c.h) * 22.0; c.s = 22.0
		c.in_analog = true
		var line := ""
		var t2 := -1.0
		var t_in: float = 2.0 + case[3]
		var w2: float = case[4]
		for k in int((t_in + 3.0) * 120.0):
			var tm := k / 120.0
			c.in_steer = case[1] if tm < 2.0 else (case[2] if tm < t_in else w2)
			Sim.step_car(c, 1.0 / 120.0, tun, t)
			c.wrong_t = 0.0
			if tm >= t_in and t2 < 0.0 and c.body_slip * signf(w2) > deg_to_rad(25.0):
				t2 = tm - t_in
			if k % 30 == 0 and tm > 1.5:
				line += " %d" % roundi(rad_to_deg(c.body_slip))
		print("%-26s back in after %s | %s  (%.0f km/h)" % [case[0], ("%.1f s" % t2) if t2 >= 0.0 else "NEVER", line, c.s * 3.6])
	quit()
