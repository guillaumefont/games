extends SceneTree
# Compares the drift handling with and without "hold_angle" using the thumb drifter (tests/thumb_drift.gd):
#   godot --headless --path . --script tools/probe/run_thumb.gd
func tuning() -> Dictionary:
	var t: Dictionary = Sim.HANDLING[Drift.LEVEL].duplicate()
	t.merge(Drift.TUNING, true)
	return t

func summary(tun: Dictionary, p: Dictionary, ids: Array, seeds := 2) -> Dictionary:
	var acc := {}
	var cnt := 0
	for id in ids:
		for s in seeds:
			var r := ThumbDrift.drive(Tracks.by_id(id), tun, p, s + 1)
			for k in r:
				if typeof(r[k]) in [TYPE_INT, TYPE_FLOAT]:
					acc[k] = acc.get(k, 0.0) + float(r[k])
			cnt += 1
	for k in acc:
		acc[k] /= cnt
	acc.mult = acc.score / maxf(1.0, acc.raw)
	return acc

func line(name: String, a: Dictionary) -> String:
	return "%-28s score %6.0f  sliding %4.0f%%  angle %4.1f+-%4.1f  walls %4.1f  chains lost %4.1f  spins %3.1f  x%.1f  lap time %4.0f s | off %4.1f wall %4.1f mult lost %4.1f past edge %4.1f s" % [name, a.score, 100.0 * a.slide_s / a.time, a.get("mean", 0.0), a.sd, a.walls, a.lost, a.spins, a.mult, a.time / 2.0, a.get("lost_off", 0.0), a.get("lost_wall", 0.0), a.get("lost_mult", 0.0), a.get("edge_s", 0.0)]

func _init() -> void:
	var ids := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]
	var dirt := ids.map(func(i): return i + "-dirt")
	var tun := tuning()
	var pols := [{"line": 2.0, "mid": 1.0}, {"line": 2.5, "mid": 1.0, "look_s": 0.8}, {"line": 3.0, "mid": 1.0}, {"line": 1.2, "mid": 1.0}]
	for set in [["tarmac", ids], ["dirt", dirt]]:
		for hold in [false, true]:
			tun.hold_angle = hold
			print("\n== %s, %s ==" % [set[0], "NEW" if hold else "now"])
			for pp in pols:
				print(line(str(pp), summary(tun, pp, set[1], 2)))
	quit()
