extends SceneTree
## Skiing takes skill (Guillaume on build 1016: "descending a slope requires no skill
## whatsoever"), the snow has depth, and the start shows the way.
##   - asking far more turn than the edges hold, fast, catches an edge (a fall);
##   - a firm push past the grip skids, and a skid scrubs speed (that is how to slow down);
##   - a hard landing is a fall, a soft one across the slope is not;
##   - the steep pistes roll (the reds and blacks most), the greens don't;
##   - the snow is soft and deep off the pistes, packed on them, and powder holds the skis back;
##   - at the start every piste has a signpost and chevrons on the snow.
##   godot --headless --path . --script tests/skill_test.gd

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL ", what)
	else:
		print("ok   ", what)


## A skier on piste k at its steepest stretch, heading down the line at `v`.
func _on_steep(st: Station, k: int, v: float) -> Skier:
	var line: Dictionary = st.lines[k]
	var gy: PackedFloat32Array = line.gy
	var along: PackedFloat32Array = line.along
	var best := 0
	var steep := 0.0
	for i in range(10, gy.size() - 10):
		var g := (gy[i - 10] - gy[i + 10]) / (along[i + 10] - along[i - 10])
		if g > steep:
			steep = g
			best = i
	var at: Vector2 = line.pts[best]
	var s := Skier.new(st, at, v)
	var d := st.direction(k, along[best])
	s.heading = atan2(d.x, d.y)
	return s


func _initialize() -> void:
	var m := Mountain.new()
	var r := Resort.new(m)
	var st := Station.new(m, r)
	var black := -1
	var green := -1
	for k in r.pistes.size():
		if r.pistes[k].level == 3 and black < 0:
			black = k
		if r.pistes[k].level == 0 and green < 0:
			green = k
	var dt := 1.0 / 60.0
	# full turn at 80 km/h: an edge catches
	var s := _on_steep(st, black, 22.0)
	var fell := ""
	for i in 60:
		s.step(dt, 1.0)
		for e in s.events:
			if e[0] == "crash":
				fell = e[1]
		if fell != "":
			break
	check(fell == "edge", "a full turn at 80 km/h catches an edge (%s)" % fell)
	# a firm push (past the grip, short of a catch) skids and slows down
	s = _on_steep(st, black, 20.0)
	var free := _on_steep(st, black, 20.0)
	var skidded := false
	for i in 90:
		var cap := Skier.GRIP * Skier.CATCH * 0.8 / (maxf(s.speed, 1.0) * Skier.TURN)
		s.step(dt, cap if i % 60 < 30 else -cap)
		free.step(dt, 0.0)
		skidded = skidded or s.skid > 0.2
	check(skidded and s.crashes == 0, "a firm push skids without falling")
	check(s.speed < free.speed - 3.0, "skidding scrubs speed (%.0f vs %.0f km/h)" % [s.speed * 3.6, free.speed * 3.6])
	# a hard landing (falling square into the snow faster than the legs take) is a fall; a
	# landing on a slope with the skis pointing across it, gently, is not (Guillaume on build
	# 1017: "I keep on hitting bad landing" - the old rule judged the skis against the fall
	# line, so riding a traverse counted as landing across)
	s = _on_steep(st, black, 18.0)
	s.air = true
	s.air_t = 0.6
	s.y = s.domain.height(s.pos.x, s.pos.y) + 0.05
	s.vy = s._ground_vy() - 16.0
	for i in 10:
		s.step(dt, 0.0)
	check(s.crashes == 1, "a hard landing is a fall")
	s = _on_steep(st, black, 18.0)
	s.heading = s.fall_line() + 1.3
	s.air = true
	s.air_t = 0.6
	s.y = s.domain.height(s.pos.x, s.pos.y) + 0.05
	s.vy = s._ground_vy() - 2.0
	for i in 10:
		s.step(dt, 0.0)
	check(s.crashes == 0, "a soft landing across the slope is fine")
	# riding the pistes straight at full speed, without checking it, a few hard landings at most
	var falls := 0
	for k in r.pistes.size():
		if r.pistes[k].level < 2:
			continue
		var g := Skier.new(st, st.point(k, st.starts[k]), 8.0)
		var d0 := st.direction(k, st.starts[k])
		g.heading = atan2(d0.x, d0.y)
		for i in 60 * 120:
			var aim := st.ahead_of(k, g.pos, 10.0 + g.speed * 0.5)
			var dd := aim - g.pos
			g.step(dt, clampf(wrapf(g.heading - atan2(dd.x, dd.y), -PI, PI) * 2.5, -1.0, 1.0))
			if st.finished(k, g.pos):
				break
		falls += g.crashes
	check(falls <= 4, "letting it run down the reds and blacks: %d falls" % falls)
	# rollers: the reds and blacks roll, the greens don't
	var roll := [0.0, 0.0, 0.0, 0.0]
	for k in r.pistes.size():
		var amp: PackedFloat32Array = st.lines[k].rolls
		for a in amp:
			roll[r.pistes[k].level] = maxf(roll[r.pistes[k].level], a)
	check(roll[0] == 0.0, "the greens have no rollers")
	check(roll[2] > 0.4 and roll[3] > 0.6, "the reds and blacks roll (%.1f m, %.1f m)" % [roll[2], roll[3]])
	# deep snow off the pistes, packed on them, and powder slows
	var on: Vector2 = st.point(green, 200.0)
	var off := on + Vector2(1, 0) * 200.0
	for tries in 40:
		if st.groom(off.x, off.y).x <= 0.0:
			break
		off += Vector2(37, 53)
	check(st.depth(off.x, off.y) > 0.25 and st.depth(on.x, on.y) < 0.1, "soft snow off the pistes (%.2f m), packed on them (%.2f m)" % [st.depth(off.x, off.y), st.depth(on.x, on.y)])
	# the start: signposts and chevrons for every piste
	var view: MountainView = load("res://scenes/main.tscn").instantiate()
	root.add_child(view)
	for i in 8:
		await process_frame
	var ride: Ride = view.ride
	var posts := ride.get_node("Signposts")
	var signs := 0
	for c in posts.get_children():
		if c is Label3D:
			signs += 1
	check(signs == r.pistes.size(), "a signpost for every piste (%d)" % signs)
	check(posts.get_child_count() > r.pistes.size() * 4, "chevrons on the snow to the start flags")
	check(ride.get_node_or_null("Wind") == null and ride.cam.get_node_or_null("Wind") == null, "no wind streaks")
	var here := ride.world_pos()
	var near := 1e9
	for k in r.pistes.size():
		near = minf(near, st.point(k, 22.0).distance_to(here))
	check(near < 60.0, "the skier starts by a piste's signpost (%.0f m)" % near)
	print("FAILED %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)
