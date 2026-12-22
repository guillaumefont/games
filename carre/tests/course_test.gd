extends SceneTree
## The track: baked and up to date, downhill, no tree near it, banks and lips where they should be.

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	fails += 0 if cond else 1


func _initialize() -> void:
	print("Track test")
	var f := FileAccess.open_compressed(Course.FILE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	check(f != null and f.get_64() == Course.stamp(), "assets/course.bin was baked from this Course (tools/bake.gd)")
	var c := Course.new()
	var worst := 0.0
	var climbs := -INF
	for s in range(10, int(c.finish), 5):
		var a := c.centre(s)
		var b := c.centre(s + 30.0)
		climbs = maxf(climbs, c.height(b.x, b.z) - c.height(a.x, a.z))
		var r := c.locate(a.x + cos(c.at(c.ch, s)) * 5.0, a.z + sin(c.at(c.ch, s)) * 5.0, s - 12.0)
		worst = maxf(worst, Vector2(r.x - s, r.y - 5.0).length())
	check(climbs < -1.0, "downhill over any 30 m (least drop %.1f m)" % -climbs)
	check(worst < 0.3, "locate finds a point's place on the track (%.2f m off at worst)" % worst)
	var close := INF
	for t in c.trees:
		for i in range(0, c.cx.size(), 2):
			var dx := c.cx[i] - t.x
			var dz := c.cz[i] - t.z
			if absf(dz) < 40.0:
				close = minf(close, sqrt(dx * dx + dz * dz) - c.cw[i])
	check(c.trees.size() > 500 and close > 10.0, "%d firs, the nearest %.1f m off the track" % [c.trees.size(), close])
	var banks := 0
	for i in range(0, int(c.finish)):
		if c.bank(i) > 0.8:
			var p := c.centre(i)
			var h := c.ch[i]
			var out := -signf(c.ck[i]) * (c.cw[i] + Course.RIM)
			var up := c.height(p.x + cos(h) * out, p.z + sin(h) * out) - c.height(p.x, p.z)
			banks += 1 if up > 2.5 else -1000
	check(banks > 150, "the outside of every tight bend is banked")
	check(c.lip_in(0.0) < c.finish and c.lip_in(c.finish) == INF, "there are kickers before the finish")
	print("track test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
