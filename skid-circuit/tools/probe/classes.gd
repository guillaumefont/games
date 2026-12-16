extends SceneTree
# Each class's cars on their own world, driven by three thumbs (tests/thumb_drift.gd):
#   godot --headless --path . --script tools/probe/classes.gd [class ...]
# Prints, per car: trips off, wall knocks, mean slide angle, judged bend score, share of par, lap time.
const THUMBS := {
	"steady": {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0},
	"average": {"line": 2.5, "mid": 1.0, "look_s": 0.8},
	"clumsy": {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3},
}

func _init() -> void:
	var want := OS.get_cmdline_user_args()
	for cls in Sim.CLASS_MODELS:
		if not want.is_empty() and not want.has(cls):
			continue
		var w := Sim.world_of(cls)
		var ids := Tracks.in_world(w).filter(func(i): return not i.ends_with("-r"))
		print("== %s (%s, %d tracks)" % [cls, w, ids.size()])
		var ms: Array = Sim.CLASS_MODELS[cls]
		for mi in [ms[0], ms[ms.size() - 1]]:
			for th in THUMBS:
				var off := 0.0; var walls := 0.0; var ang := 0.0; var avg := 0.0; var lap := 0.0; var share := 0.0
				var n := 0
				for id in ids:
					var d := Tracks.by_id(id)
					var r := ThumbDrift.drive(d, {}, THUMBS[th], 1, 2, mi)
					off += r.get("lost_off", 0); walls += r.walls
					ang += r.get("mean", 0.0); avg += r.avg; lap += r.time / 2.0
					share += r.score / Drift.par(d)
					n += 1
				print("  %-8s %-8s off %4.1f  walls %4.1f  %3.0f deg  judged %3.0f  par %.2f  lap %3.0f s" % [Garage.MODELS[mi].id, th, off / n, walls / n, ang / n, avg / n, share / n, lap / n])
	quit()
