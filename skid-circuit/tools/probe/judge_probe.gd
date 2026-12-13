extends SceneTree
## Prints each drift track's judged zones and how a thumb (tests/thumb_drift.gd) is judged on them.
func _init() -> void:
	for id in ["driftpark", "harbourhook", "snowsnake", "pinering", "mesa", "driftpark-dirt"]:
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var zl := Drift.zones(t)
		var desc := zl.map(func(z): return "%s%.0f" % ["R" if z.dir > 0 else "L", rad_to_deg(z.turn)])
		print("%s: %d m, %d zones %s, par %d, targets %s" % [id, t.length, zl.size(), " ".join(desc), Drift.par(def), str(Drift.targets(def))])
		var r := ThumbDrift.drive(def, {}, {"line": 2.5, "mid": 1.0, "look_s": 0.8}, 1)
		print("   thumb: score %d, avg %d, links %d, judged %d, off %d, walls %d, mean %.0f, signs %s" % [r.score, r.avg, r.links, r.judged, r.get("lost_off", 0), r.walls, r.get("mean", 0.0), str(r.signs)])
		print("   ", r.sheet)
	quit()
