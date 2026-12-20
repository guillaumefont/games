extends SceneTree
## Skidit vs Skidit clean (Sim._step_clean) for the test thumbs on the drift tracks: lap time, bends
## judged, trips off, mean slide angle, and the slowest speed in a bend.
##   godot --headless --path . --script tools/probe/clean_feel.gd [-- '{"clean": {"stiff": 10}}']
func _init() -> void:
	var extra: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		extra = JSON.parse_string(a)
	var ids := ["driftpark", "mesa", "driftpark-dirt", "mesa-dirt", "frozenlake", "glacier"]
	for tun in ([{}] if extra.is_empty() else []) + [{"physics": "clean"}.merged(extra)]:
		print(JSON.stringify(tun))
		for id in ids:
			var def := Tracks.by_id(id)
			var r := ThumbDrift.drive(def, tun, {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0}, 1)
			var off := 0.0
			for sd in 2:
				off += ThumbDrift.drive(def, tun, {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3}, sd + 1).get("lost_off", 0) / 2.0
			print("  %-16s thumb lap %3.0f s, bends %2.0f/100, off %d, walls %d, angle %2.0f, %.2f par | clumsy off %.1f" % [id, r.time / 2.0, r.avg, r.lost, r.walls, r.get("mean", 0.0), r.score / Drift.par(def), off])
	quit()
