extends SceneTree
# Staying on the road on dirt vs tarmac, with three thumbs: godot --headless --path . --script tools/probe/dirt.gd
const THUMBS := {
	"steady": {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0},
	"average": {"line": 2.5, "mid": 1.0, "look_s": 0.8},
	"clumsy": {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3},
}
const IDS := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesa"]

func measure(ground: String, tun: Dictionary) -> String:
	var out := []
	for th in THUMBS:
		var off := 0.0; var walls := 0.0; var edge := 0.0; var ang := 0.0; var avg := 0.0; var lap := 0.0
		var n := 0
		for id in IDS:
			for s in 2:
				var r := ThumbDrift.drive(Tracks.by_id(id + ground), tun, THUMBS[th], s + 1)
				off += r.get("lost_off", 0); walls += r.walls; edge += r.get("edge_s", 0.0)
				ang += r.get("mean", 0.0); avg += r.avg; lap += r.time / 2.0
				n += 1
		out.append("%s: off %.1f, walls %.1f, %.0f s past the edge, %.0f deg, judged %.0f, lap %.0f s" % [th, off / n, walls / n, edge / n, ang / n, avg / n, lap / n])
	return " | ".join(out)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var tun := {}
	for a in args:
		var kv: PackedStringArray = a.split("=")
		tun[kv[0]] = float(kv[1])
	if args.is_empty():
		print("tarmac   " + measure("", tun))
	print("dirt %s  %s" % [str(tun), measure("-dirt", tun)])
	quit()
