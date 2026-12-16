extends SceneTree
# Slow and fast cars on the same bends (Guillaume, 2026-12-16: "the faster a car is, the less it
# should drift"): the thumb drifter in each class's slowest and fastest car on every ground.
#   godot --headless --path . --script tools/probe/car_speed.gd
func _init() -> void:
	var tar := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesa"]
	var grounds := {"tarmac": tar, "dirt": tar.map(func(i): return i + "-dirt"), "ice": ["frozenlake", "glacier", "polarring"]}
	for g in grounds:
		for end in [0, -1]:
			var a := {}
			var n := 0.0
			var label := ""
			for id in grounds[g]:
				var def := Tracks.by_id(id)
				var cls := Sim.track_class(def)
				var models: Array = Sim.CLASS_MODELS[cls]
				var m: int = models[0] if end == 0 else models[models.size() - 1]
				label = "%s (power %d)" % [Garage.MODELS[m].name, Garage.MODELS[m].rating.pow]
				for sd in 3:
					var res := ThumbDrift.drive(def, {}, {"line": 2.2, "mid": 1.0, "look_s": 1.0, "angle": 26.0}, sd + 1, 2, m)
					for k in ["score", "lost", "walls", "time", "slide_s", "avg"]:
						a[k] = a.get(k, 0.0) + float(res.get(k, 0.0))
					n += 1.0
			print("%-6s %-18s sideways %3.0f%%  off %4.1f  walls %3.1f  bends %3.0f  score %5.0f  lap %4.1f s" % [g, label, 100.0 * a.slide_s / a.time, a.lost / n, a.walls / n, a.avg / n, a.score / n, a.time / n / 2.0])
	quit()
