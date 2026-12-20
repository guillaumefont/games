extends SceneTree
# Realistic physics, the wheel draws the curve (Settings > Physics, tun.real_draw): from 25 m/s on open ground the thumb holds `w`
# (steady, or shaking +-0.05); prints, from 2 s to 6 s, the path radius (m), its swing, the slide
# angle and the speed at the end. A good wheel: radius shrinks steadily with w, angle steady.
#   godot --headless --path . --script tools/probe/real_draw.gd [-- {"REAL key": value} ...]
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
		print(str(cfg))
		for shake in [0.0, 0.05]:
			var line := ""
			for w in [0.2, 0.4, 0.55, 0.7, 0.85, 1.0]:
				line += "  " + run(t, cfg, w, shake)
			print(("  shaky" if shake > 0.0 else "  held ") + line)
	quit()

func run(t: Sim.Track, cfg: Dictionary, w: float, shake: float) -> String:
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.physics = "real"
	tun.real_draw = 1.0
	tun.real = cfg.duplicate()
	tun.real.foot_hot = 50.0
	var c := Sim.Car.new()
	c.is_player = true
	var p0 := t.pos(0)
	c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
	c.vx = cos(c.h) * 25.0; c.vy = sin(c.h) * 25.0; c.s = 25.0
	c.in_analog = true
	var n := 0; var sk := 0.0; var sk2 := 0.0; var sa := 0.0; var sa2 := 0.0
	var va0 := 0.0
	for k in 720:
		var tm := k / 120.0
		c.in_steer = clampf(w + shake * sin(tm * 9.0) + shake * 0.6 * sin(tm * 23.0 + 1.0), -1.0, 1.0)
		va0 = c.va
		Sim.step_car(c, 1.0 / 120.0, tun, t)
		c.wrong_t = 0.0
		if tm > 2.0:
			var kk: float = absf(Sim.wrap_angle(c.va - va0)) / maxf(0.1, c.s / 120.0)  # curvature 1/m
			var a := rad_to_deg(absf(c.body_slip))
			n += 1; sk += kk; sk2 += kk * kk; sa += a; sa2 += a * a
	var mk := sk / n
	var ma := sa / n
	return "%.2f: R%4.0f+-%2.0f%% a%2.0f+-%2.0f %3.0fkm/h" % [w, 1.0 / maxf(mk, 0.0001), 100.0 * sqrt(maxf(0.0, sk2 / n - mk * mk)) / maxf(mk, 0.0001), ma, sqrt(maxf(0.0, sa2 / n - ma * ma)), c.s * 3.6]
