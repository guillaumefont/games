extends SceneTree
# Staying on the ice tracks vs the tarmac ones, with three thumbs (in each track's own class):
#   godot --headless --path . --script tools/probe/ice.gd [key=value ...]  (Sim.TUNING overrides)
const THUMBS := {
	"steady": {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0},
	"average": {"line": 2.5, "mid": 1.0, "look_s": 0.8},
	"clumsy": {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3},
}
const TARMAC := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesa"]
const ICE := ["frozenlake", "glacier", "polarring"]

func measure(ids: Array, tun: Dictionary) -> String:
	var out := []
	for th in THUMBS:
		var off := 0.0; var walls := 0.0; var ang := 0.0; var avg := 0.0; var lap := 0.0; var share := 0.0
		var n := 0
		for id in ids:
			for s in 2:
				var d := Tracks.by_id(id + ("-r" if s == 1 else ""))
				var r := ThumbDrift.drive(d, tun, THUMBS[th], s + 1)
				off += r.get("lost_off", 0); walls += r.walls
				ang += r.get("mean", 0.0); avg += r.avg; lap += r.time / 2.0
				share += r.score / Drift.par(d)
				n += 1
		out.append("%s: off %.1f, walls %.1f, %.0f deg, judged %.0f, par %.2f, lap %.0f s" % [th, off / n, walls / n, ang / n, avg / n, share / n, lap / n])
	return "\n    ".join(out)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var tun := {}
	for a in args:
		var kv: PackedStringArray = a.split("=")
		tun[kv[0]] = float(kv[1])
	if args.is_empty():
		print("tarmac\n    " + measure(TARMAC, tun))
	print("ice %s\n    %s" % [str(tun), measure(ICE, tun)])
	quit()
