extends SceneTree
## Draws track layouts to PNGs and prints their geometry and judged bends:
## godot --headless --path . --script tools/probe/layout.gd -- <out dir> <id>...
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	for id in args.slice(1):
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		var kmax := 0.0
		for i in t.n:
			kmax = maxf(kmax, absf(t.curv[i]))
		var closest := INF
		var skip := roundi(120.0 / t.ds)
		for i in range(0, t.n, 2):
			for j in range(0, t.n, 2):
				if mini(absi(i - j), t.n - absi(i - j)) >= skip:
					closest = minf(closest, Vector2(t.x[i], t.y[i]).distance_to(Vector2(t.x[j], t.y[j])))
		var zl := Drift.zones(t)
		var desc := zl.map(func(z): return "%s%.0f" % ["R" if z.dir > 0 else "L", rad_to_deg(z.turn)])
		print("%s: %d m, tightest R %.1f, closest %.0f (need %.0f), %d zones %s, par %d" % [id, t.length, 1.0 / kmax, closest, 2.0 * t.wall + 4.0, zl.size(), " ".join(desc), Drift.par(def)])
		var lo := Vector2(INF, INF)
		var hi := -lo
		for i in t.n:
			lo = lo.min(Vector2(t.x[i], t.y[i])); hi = hi.max(Vector2(t.x[i], t.y[i]))
		lo -= Vector2(30, 30); hi += Vector2(30, 30)
		var s := 2.0
		var img := Image.create(int((hi.x - lo.x) * s), int((hi.y - lo.y) * s), false, Image.FORMAT_RGB8)
		img.fill(Color("#557f3e"))
		for pass_ in 3:
			var r: float = [t.wall, t.half, 1.0][pass_]
			var col: Color = [Color("#3c5a2c"), Color("#a68559"), Color.WHITE][pass_]
			for i in t.n:
				var c := (Vector2(t.x[i], t.y[i]) - lo) * s
				var rr := int(r * s)
				for dx in range(-rr, rr + 1, 2):
					for dy in range(-rr, rr + 1, 2):
						if dx * dx + dy * dy <= rr * rr:
							var px := int(c.x) + dx
							var py := int(c.y) + dy
							if px >= 0 and py >= 0 and px < img.get_width() - 1 and py < img.get_height() - 1:
								img.fill_rect(Rect2i(px, py, 2, 2), col)
		for z in zl:  # judged bend apexes
			var a := (Vector2(t.x[z.apex], t.y[z.apex]) - lo) * s
			img.fill_rect(Rect2i(int(a.x) - 5, int(a.y) - 5, 10, 10), Color("#ff6a00"))
		var st := (Vector2(t.x[0], t.y[0]) - lo) * s
		img.fill_rect(Rect2i(int(st.x) - 3, int(st.y) - 20, 6, 40), Color.BLACK)
		img.save_png("%s/%s.png" % [out, id])
	quit()
