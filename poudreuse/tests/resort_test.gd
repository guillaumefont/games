extends SceneTree
## The ski station on the mountain: about twenty pistes in every colour, staggered (lifts end at
## many levels, pistes of very different lengths), every piste downhill all the way, and the
## network links everything: from the village to every station and back, and from one side of
## the valley to the other.
##   godot --headless --path . --script tests/resort_test.gd

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL ", what)
	else:
		print("ok   ", what)


func _initialize() -> void:
	for s in [1, 2, 3]:
		var r := Resort.new(Mountain.new(s))
		check(r.pistes.size() >= 20, "seed %d: %d pistes" % [s, r.pistes.size()])
		check(r.lifts.size() >= 10, "seed %d: %d lifts" % [s, r.lifts.size()])
		var levels := [0, 0, 0, 0]
		var downhill := true
		var drops := []
		for p in r.pistes:
			levels[p.level] += 1
			drops.append(p.drop)
			var path: PackedVector3Array = p.path
			for k in range(1, path.size()):
				if path[k].y > path[k - 1].y + 0.01:
					downhill = false
			if p.drop < 25.0:
				downhill = false
		check(downhill, "seed %d: every piste runs downhill all the way" % s)
		check(levels.min() >= 1 and levels[0] + levels[1] >= 0.2 * r.pistes.size(), "seed %d: every colour, a fifth or more easy (green %d, blue %d, red %d, black %d)" % [s, levels[0], levels[1], levels[2], levels[3]])
		drops.sort()
		check(drops[0] < 0.5 * drops[drops.size() - 1], "seed %d: short and long pistes (drops %d to %d m)" % [s, int(drops[0]), int(drops[drops.size() - 1])])
		var tops := []
		for l in r.lifts:
			check(l.b.y > l.a.y + 100.0, "seed %d: %s climbs %d m" % [s, l.name, int(l.b.y - l.a.y)])
			var band := int(l.b.y / 150.0)
			if not band in tops:
				tops.append(band)
		check(tops.size() >= 5, "seed %d: lifts end at %d different levels" % [s, tops.size()])
		var ends := {}
		for p in r.pistes:
			ends[p.to] = true
		check(ends.size() >= 6, "seed %d: pistes end at %d different stations, not all at the bottom" % [s, ends.size()])
		var from_village := r.reachable("village")
		check(from_village.size() == r.stations.size() + 1, "seed %d: every station reachable from the village (%d of %d)" % [s, from_village.size() - 1, r.stations.size()])
		var back := 0
		for st in r.stations:
			if r.reachable(st).has("village"):
				back += 1
		check(back == r.stations.size(), "seed %d: back to the village from every station (%d of %d)" % [s, back, r.stations.size()])
		check(r.reachable("aiguille").has("balcon") and r.reachable("balcon").has("aiguille"),
			"seed %d: from the west wall to the east wall and back" % s)
		# the arc: every piste on the cirque side of the village, none down the open valley
		var open_side := 0
		for p in r.pistes:
			for q in p.path:
				if q.z > r.mountain.village.y + Mountain.VILLAGE_RADIUS:
					open_side += 1
					break
		check(open_side == 0, "seed %d: no piste on the open side of the valley (%d)" % [s, open_side])
		# not one meeting point: the pistes end at several stations spread round the arc
		var bases := {}
		for p in r.pistes:
			if Resort.STATIONS[p.to][2] == "base":
				bases[p.to] = true
		check(bases.size() >= 5, "seed %d: pistes come down to %d different bases round the village" % [s, bases.size()])
	print("FAILED %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)
