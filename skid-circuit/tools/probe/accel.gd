extends SceneTree
# 0-100 km/h, 0-150 and speed after 3/6/10 s, Skidit vs realistic, on a long straight (no bends ahead).
#   godot --headless --path . --script tools/probe/accel.gd [-- {"tuning key": value}]
func _init() -> void:
	var pts := [[0.0, 0.0], [40000.0, 0.0], [40000.0, 3000.0], [0.0, 3000.0]]
	var t := Sim.build_track({"id": "_scratch", "points": pts, "width": 14.0, "runoff": 5.0}, 12.0)
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	for phys in ["", "real", "skidit+", "clean"]:
		var tun: Dictionary = Sim.TUNING.duplicate()
		if phys == "real":
			tun.physics = "real"
			tun.real = {"foot_hot": 50.0}
		if phys == "skidit+":
			tun.merge(extra, true)
		if phys == "clean":
			tun.physics = "clean"
			tun.merge(extra, true)
		var c := Sim.Car.new()
		var p0 := t.pos(0)
		c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
		var marks := {}
		var line := ""
		for k in int(15.0 / Sim.PHYS_DT):
			Sim.step_car(c, Sim.PHYS_DT, tun, t)
			var tm := (k + 1) * Sim.PHYS_DT
			for kmh in [100, 150]:
				if not marks.has(kmh) and c.s * 3.6 >= kmh:
					marks[kmh] = tm
			for s in [3, 6, 10, 15]:
				if absf(tm - s) < Sim.PHYS_DT * 0.5:
					line += " %ds:%3.0f" % [s, c.s * 3.6]
		print("%-8s 0-100 %4.1f s  0-150 %4.1f s |%s km/h" % [phys if phys != "" else "skidit", marks.get(100, 99.0), marks.get(150, 99.0), line])
	quit()
