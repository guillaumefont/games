extends SceneTree
## The mountain, one fixed hand-drawn valley head: the same every time, grand (2 km of relief),
## steep at the top, the ski bowl stepping up in terraces round the village, flat for the village
## and the lake; and the viewer builds and turns, with no NEW MOUNTAIN button.
##   godot --headless --path . --script tests/mountain_test.gd

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL ", what)
	else:
		print("ok   ", what)


func _initialize() -> void:
	var m := Mountain.new()
	var top := m.summit()
	check(top.y - Mountain.FLOOR > 1800.0, "summit %d m above the valley" % [int(top.y)])
	check(m.peaks.size() >= 9, "a range of %d peaks" % [m.peaks.size()])
	check(is_equal_approx(Mountain.new().height(123.0, -456.0), m.height(123.0, -456.0)), "the same mountain every time")
	# slopes: count steep faces (> 45 deg) and ski slopes (15-35 deg)
	var steep := 0
	var ski := 0
	var n := 0
	for z in range(-3900, 3900, 200):
		for x in range(-3900, 3900, 200):
			var nr := m.normal(x, z)
			var deg := rad_to_deg(acos(nr.y))
			n += 1
			if deg > 45.0:
				steep += 1
			elif deg > 15.0 and deg < 35.0:
				ski += 1
	# room for pistes: every colour has big areas, and together they cover much of the range
	var lv := [0, 0, 0, 0]
	var any := 0
	var cells := 0
	for z in range(-3900, 3900, 150):
		for x in range(-3900, 3900, 150):
			if absf(x) > 3000.0 or z < -3700.0:
				continue         # the valley and its inner flanks
			cells += 1
			var l := Mountain.piste_level(m.normal(x, z, 60.0))
			if l >= 0 and m.height(x, z) > Mountain.FLOOR + 80.0:
				lv[l] += 1
				any += 1
	check(any > 0.4 * cells and lv.min() > 50, "ski zones %s of %d in the cirque" % [str(lv), cells])
	check(steep > n * 0.03, "steep faces (%d of %d)" % [steep, n])
	check(ski > n * 0.2, "skiable slopes (%d of %d)" % [ski, n])
	# the end of a valley: crest round the back and the sides, open at the front
	var low := INF
	for k in 25:
		var ang := PI * (k / 24.0)                  # from the left, round the back, to the right
		var dir := Vector2(-cos(ang), -sin(ang))
		var best := 0.0
		for r in range(2000, 4800, 100):
			var p := Vector2(0, -900) + dir * r
			best = maxf(best, m.height(p.x, p.y))
		low = minf(low, best)
	check(low > 700.0, "mountains round the back and sides (lowest crest %d m)" % [int(low)])
	var mouth := INF
	for x in range(-1500, 1501, 50):
		mouth = minf(mouth, m.height(x, 4800))
	check(mouth < Mountain.FLOOR + 120.0, "the valley opens at the front (entrance at %d m)" % [int(mouth)])
	var gentle := 0
	for z in range(-1000, 4800, 200):
		var x0: float = m._axis_point(z).x
		if m.normal(x0, z, 40.0).y > 0.96:
			gentle += 1
	check(gentle > 22, "a valley floor from the cirque to the entrance (%d of 29 gentle)" % [gentle])
	check(m.cols.size() == 3, "%d cols" % [m.cols.size()])
	for ci in m.cols.size():
		var c: Vector3 = m.cols[ci]
		var d: Vector2 = m.col_dirs[ci]
		var at := m.height(c.x, c.z)
		var inside := m.height(c.x - d.x * 900.0, c.z - d.y * 900.0)
		var outside := m.height(c.x + d.x * 900.0, c.z + d.y * 900.0)
		var side := Vector2(-d.y, d.x) * 900.0
		var flank := maxf(m.height(c.x + side.x, c.z + side.y), m.height(c.x - side.x, c.z - side.y))
		check(inside < at - 150.0 and outside < at - 150.0 and flank > at + 100.0,
			"col at %d m: down %d in, down %d out to the next valley, crest %d higher beside" % [int(at), int(at - inside), int(at - outside), int(flank - at)])
	var v := m.village
	check(absf(m.height(v.x, v.y) - m.village_level) < 5.0 and m.normal(v.x, v.y).y > 0.97, "village on flat ground")
	check(m.height(m.lake.x, m.lake.y) < m.lake_level, "the lake bowl holds water")
	check(m.forest(v.x, v.y, m.height(v.x, v.y), Vector3.UP) == 0.0, "no forest in the village")
	# the ski bowl in terraces: on the line up from the village to the back, the benches (mid
	# stations) are much gentler than the bands between them
	var benches := []
	for f in [0.48, 0.735]:
		var bands := []
		for g in [f - 0.09, f, f + 0.09]:
			var p: Vector2 = m.village + Vector2(0, -1) * g * 3300.0
			bands.append(rad_to_deg(acos(m.normal(p.x, p.y, 60.0).y)))
		check(bands[1] < bands[0] and bands[1] < bands[2], "a bench at %.2f of the way to the crest (%d deg between %d and %d)" % [f, int(bands[1]), int(bands[0]), int(bands[2])])
	var view: Node3D = load("res://scenes/main.tscn").instantiate()
	view.autostart = false
	root.add_child(view)
	await process_frame
	check(view.get_node("Mountain/Terrain") != null and view.get_node("Mountain/Plinth") != null, "viewer builds terrain and plinth")
	var firs: MultiMeshInstance3D = view.get_node("Mountain/Firs")
	check(firs.multimesh.instance_count > 1000, "forests (%d firs)" % firs.multimesh.instance_count)
	var yaw0: float = view.yaw
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = Vector2(360, 700)
	e.pressed = true
	root.push_input(e, true)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = Vector2(460, 700)
	d.relative = Vector2(100, 0)
	root.push_input(d, true)
	check(view.yaw < yaw0, "dragging turns the view")
	var dist0: float = view.dist
	var e2 := InputEventScreenTouch.new()
	e2.index = 1
	e2.position = Vector2(360, 900)
	e2.pressed = true
	root.push_input(e2, true)
	var d2 := InputEventScreenDrag.new()
	d2.index = 1
	d2.position = Vector2(360, 1100)
	d2.relative = Vector2(0, 200)
	root.push_input(d2, true)
	check(view.dist < dist0, "pinching out zooms in")
	check(view._ui.get_node_or_null("NewMountain") == null, "no NEW MOUNTAIN: one fixed mountain")
	print("FAILED %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)
