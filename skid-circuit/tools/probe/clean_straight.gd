extends SceneTree
## Skidit clean on a straight: how far the nose wanders after a key tap, a short mouse/thumb nudge,
## and with no input at all. godot --headless --path . --script tools/probe/clean_straight.gd
func _init() -> void:
	var pts := [[0.0, 0.0], [40000.0, 0.0], [40000.0, 3000.0], [0.0, 3000.0]]
	var t := Sim.build_track({"id": "_s", "points": pts, "width": 400.0, "runoff": 5.0}, 12.0)
	for phys in ["", "clean"]:
		var tun: Dictionary = Sim.TUNING.duplicate()
		if phys != "":
			tun.physics = phys
		for test in ["none", "tap 0.1 s", "tap 0.25 s", "nudge 0.15", "nudge 0.25"]:
			var c := Sim.Car.new()
			var p0 := t.pos(0)
			c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
			for k in int(5.0 / Sim.PHYS_DT):
				Sim.step_car(c, Sim.PHYS_DT, tun, t)
			var h0 := c.h
			var mx := 0.0
			for k in int(3.0 / Sim.PHYS_DT):
				var tt := k * Sim.PHYS_DT
				c.in_analog = test.begins_with("nudge")
				c.in_steer = 0.0
				if test.begins_with("tap") and tt < float(test.split(" ")[1]):
					c.in_steer = 1.0
				if test.begins_with("nudge") and tt < 0.3:
					c.in_steer = float(test.split(" ")[1])
				Sim.step_car(c, Sim.PHYS_DT, tun, t)
				mx = maxf(mx, absf(c.body_slip))
			print("%-7s %-11s max slide %4.1f deg, heading turned %5.1f deg, still turning %5.2f rad/s" % [phys if phys != "" else "skidit", test, rad_to_deg(mx), rad_to_deg(Sim.wrap_angle(c.h - h0)), c.r])
	quit()
