extends SceneTree
# Realistic physics: how steady a held drift is. From 22 m/s on a wide open circle, the thumb kicks
# to `w` and holds it (steady, or shaking +-0.05 like a real thumb); prints the slide angle's mean
# and swing (sd, min..max) from 1.5 s to 5 s, per wheel position.
#   godot --headless --path . --script tools/probe/real_wobble.gd [-- {"key": value} ...]
func _init() -> void:
	var pts := []
	for k in 12:
		var ang := TAU * k / 12.0
		pts.append([cos(ang) * 3000.0, sin(ang) * 3000.0])
	var t := Sim.build_track({"id": "_scratch", "points": pts, "width": 1500.0, "runoff": 5.0}, 12.0)
	var cfgs: Array = [{}]
	for a in OS.get_cmdline_user_args():
		cfgs.append(JSON.parse_string(a))
	for cfg in cfgs:
		var tot := 0.0
		var line := ""
		for shake in [0.0, 0.05]:
			for w in [0.45, 0.6, 0.75, 0.9]:
				var r := run(t, cfg, w, shake)
				tot += r[1]
				line += "  %.2f%s: %2.0f+-%2.0f (%2.0f..%2.0f)" % [w, "~" if shake > 0.0 else " ", r[0], r[1], r[2], r[3]]
		print("%-50s swing %4.1f |%s" % [str(cfg), tot / 8.0, line])
	quit()

func run(t: Sim.Track, cfg: Dictionary, w: float, shake: float) -> Array:
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.physics = "real"
	tun.real = cfg
	var c := Sim.Car.new()
	c.is_player = true
	var p0 := t.pos(0)
	c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
	c.vx = cos(c.h) * 22.0; c.vy = sin(c.h) * 22.0; c.s = 22.0
	c.in_analog = true
	var n := 0; var sum := 0.0; var sq := 0.0; var mn := 999.0; var mx := 0.0
	for k in 600:
		var tm := k / 120.0
		c.in_steer = clampf(w + shake * sin(tm * 9.0) + shake * 0.6 * sin(tm * 23.0 + 1.0), -1.0, 1.0)
		Sim.step_car(c, 1.0 / 120.0, tun, t)
		c.wrong_t = 0.0
		if tm > 1.5:
			var a := rad_to_deg(absf(c.body_slip))
			n += 1; sum += a; sq += a * a; mn = minf(mn, a); mx = maxf(mx, a)
	var m := sum / n
	return [m, sqrt(maxf(0.0, sq / n - m * m)), mn, mx]
