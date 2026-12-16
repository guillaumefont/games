extends SceneTree
# Powered drift (2026-12-16) on and off, the thumb drifter on every ground:
#   godot --headless --path . --script tools/probe/power_drift.gd
func run(tun: Dictionary, ids: Array, p: Dictionary) -> String:
	var a := {}
	for id in ids:
		for sd in 4:
			var r := ThumbDrift.drive(Tracks.by_id(id), tun, p, sd + 1)
			for k in ["score", "lost", "walls", "time", "avg", "mean", "sd", "spins", "links", "slide_s"]:
				a[k] = a.get(k, 0.0) + float(r.get(k, 0.0))
			a.par = a.get("par", 0.0) + r.score / Drift.par(Tracks.by_id(id))
	var n := ids.size() * 4.0
	for k in a:
		a[k] /= n
	return "sideways %3.0f%%  score %5.0f (%.2f par) bends %3.0f  off %4.1f walls %3.1f  lap %4.1f s  angle %4.1f+-%4.1f spins %3.1f links %4.1f" % [100.0 * a.slide_s / a.time, a.score, a.par, a.avg, a.lost, a.walls, a.time / 2.0, a.mean, a.sd, a.spins, a.links]

func _init() -> void:
	var tar := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesa"]
	var grounds := {"tarmac": tar, "dirt": tar.map(func(i): return i + "-dirt"), "ice": ["frozenlake", "glacier", "polarring"]}
	var extra: Dictionary = {}
	var pk: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv[0].begins_with("p_"):
			pk[kv[0].substr(2)] = float(kv[1])
			continue
		if kv[0] in ["g", "pol"]:
			extra[kv[0]] = kv[1]
		else:
			extra[kv[0]] = float(kv[1])
	var only_g: String = extra.get("g", "")
	var only_p: String = extra.get("pol", "")
	extra.erase("g"); extra.erase("pol")
	var pols := {"good": {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0}, "clumsy": {"line": 2.0, "mid": 1.0, "wobble": 0.2, "react": 0.32}}
	if not pk.is_empty():
		var base: Dictionary = pols.good.duplicate()
		base.merge(pk, true)
		pols = {"custom": base}
	for g in grounds:
		if only_g != "" and g != only_g:
			continue
		for pn in pols:
			if only_p != "" and pn != only_p:
				continue
			print("%-6s %-6s %s  %s" % [g, pn, str(extra), run(extra, grounds[g], pols[pn])])
	quit()
