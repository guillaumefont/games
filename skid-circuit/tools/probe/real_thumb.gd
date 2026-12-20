extends SceneTree
# The thumb drifter (tests/thumb_drift.gd) on every track with realistic physics against Skidit's.
#   godot --headless --path . --script tools/probe/real_thumb.gd [-- tarmac|dirt|ice] [real] [rj={REAL numbers}]
func summary(tun: Dictionary, p: Dictionary, ids: Array, seeds := 2) -> Dictionary:
	var acc := {}
	var cnt := 0
	for id in ids:
		for s in seeds:
			var r := ThumbDrift.drive(Tracks.by_id(id), tun, p, s + 1, 1)
			for k in r:
				if typeof(r[k]) in [TYPE_INT, TYPE_FLOAT]:
					acc[k] = acc.get(k, 0.0) + float(r[k])
			cnt += 1
	for k in acc:
		acc[k] /= cnt
	return acc

func line(name: String, a: Dictionary) -> String:
	return "%-44s score %6.0f avg %4.0f sliding %4.0f%% angle %4.1f+-%4.1f walls %4.1f spins %3.1f lap %4.0f s past edge %4.1f s off %3.1f" % [name, a.score, a.get("avg", 0.0), 100.0 * a.slide_s / a.time, a.get("mean", 0.0), a.sd, a.walls, a.spins, a.time, a.get("edge_s", 0.0), a.get("lost_off", 0.0)]

func _init() -> void:
	var ids := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]
	if OS.get_cmdline_user_args().has("dirt"):
		ids = ids.map(func(i): return i + "-dirt")
	if OS.get_cmdline_user_args().has("ice"):
		ids = ["glacier", "polarring"]
	var pols := [{"line": 2.0, "mid": 1.0}]
	for b in [0.6]:
		for ak in [2.5]:
			for ls in [0.55, 0.9]:
				pols.append({"line": 2.0, "mid": 1.0, "base": b, "angle_k": ak, "look_s": ls})
	var rj := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("rj="):
			rj = JSON.parse_string(a.substr(3))
	var which: Array = ["", "real"] if not OS.get_cmdline_user_args().has("real") else ["real"]
	for phys in which:
		print("\n== physics %s ==" % (phys if phys != "" else "skidit"))
		for pp in pols:
			print(line(str(pp), summary({"physics": phys, "real": rj} if phys == "real" else {"physics": phys}, pp, ids, 1)))
	quit()
