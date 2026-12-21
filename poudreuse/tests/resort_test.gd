extends SceneTree
## The ski station drawn on the mountain: about twenty pistes in every colour, staggered (lifts end at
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
	var r := Resort.new(Mountain.new())
	check(r.pistes.size() >= 35, "dense: %d pistes" % [r.pistes.size()])
	check(r.lifts.size() >= 14, "%d lifts" % [r.lifts.size()])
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
	check(downhill, "every piste runs downhill all the way")
	check(levels.min() >= 1 and levels[0] + levels[1] >= 0.2 * r.pistes.size(), "every colour, a fifth or more easy (green %d, blue %d, red %d, black %d)" % [levels[0], levels[1], levels[2], levels[3]])
	drops.sort()
	check(drops[0] < 0.5 * drops[drops.size() - 1], "short and long pistes (drops %d to %d m)" % [int(drops[0]), int(drops[drops.size() - 1])])
	var tops := []
	for l in r.lifts:
		check(l.b.y > l.a.y + 100.0, "%s climbs %d m" % [l.name, int(l.b.y - l.a.y)])
		var band := int(l.b.y / 150.0)
		if not band in tops:
			tops.append(band)
	check(tops.size() >= 4, "staggered: lifts end at %d different levels" % [tops.size()])
	var ends := {}
	for p in r.pistes:
		ends[p.to] = true
	check(ends.size() >= 6, "pistes end at %d different stations, not all at the bottom" % [ends.size()])
	var from_village := r.reachable("village")
	check(from_village.size() == r.stations.size() + 1, "every station reachable from the village (%d of %d)" % [from_village.size() - 1, r.stations.size()])
	var back := 0
	for st in r.stations:
		if r.reachable(st).has("village"):
			back += 1
	check(back == r.stations.size(), "back to the village from every station (%d of %d)" % [back, r.stations.size()])
	check(r.reachable("aiguille").has("balcon") and r.reachable("balcon").has("aiguille"),
		"from the west wall to the east wall and back")
	# the arc: every piste on the cirque side of the village, none down the open valley
	var open_side := 0
	for p in r.pistes:
		for q in p.path:
			if q.z > r.mountain.village.y + Mountain.VILLAGE_RADIUS:
				open_side += 1
				break
	check(open_side == 0, "no piste on the open side of the valley (%d)" % [open_side])
	# not one meeting point: the pistes end at several stations spread round the arc
	var bases := {}
	for p in r.pistes:
		if Resort.STATIONS[p.to] == "base":
			bases[p.to] = true
	check(bases.size() >= 5, "pistes come down to %d different bases round the village" % [bases.size()])
	# drawn with the ground: no piste climbs on the snow it is laid on, and the stations stand
	# in their rings (bases on the village's flat, mid stations above, tops higher again)
	var m := r.mountain
	for p in r.pistes:
		var low := INF
		var climb := 0.0
		for q in p.path:
			var y := m.height(q.x, q.z)
			low = minf(low, y)
			climb = maxf(climb, y - low)
		check(climb < 30.0, "%s never climbs more than 30 m on the snow (%d m)" % [p.name, int(climb)])
	var ring := {"base": [INF, -INF], "mid": [INF, -INF], "top": [INF, -INF]}
	for st in r.stations:
		var k: Array = ring[Resort.STATIONS[st]]
		k[0] = minf(k[0], r.stations[st].y)
		k[1] = maxf(k[1], r.stations[st].y)
	check(ring.base[1] < ring.mid[0] - 100.0 and ring.mid[1] < ring.top[0] - 150.0,
		"stations in rings: bases %d-%d m, mid %d-%d m, tops %d-%d m" % [ring.base[0], ring.base[1],
		ring.mid[0], ring.mid[1], ring.top[0], ring.top[1]])
	check(r.pistes.size() == StationPlan.LINES.size(), "every drawn piste is in the station")
	# traverses: pistes from one lift's top across to another sector's lift top
	var tops_of := {}
	for l in r.lifts:
		tops_of[l.to] = l.from
	var across := 0
	for p in r.pistes:
		if tops_of.has(p.from) and tops_of.has(p.to) and p.from != tops_of[p.to] and tops_of[p.from] != p.to:
			var a: Vector3 = r.stations[p.from]
			var b: Vector3 = r.stations[p.to]
			if Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > 1200.0:
				across += 1
	check(across >= 4, "%d traverses from one lift top to another" % across)
	print("FAILED %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)
