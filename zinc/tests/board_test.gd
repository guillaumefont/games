extends SceneTree
## The generated boards (scripts/boards.gd): each one is checked against the gates of Guillaume's
## theory doc that the generator ran (no rest points, launches reach the upper field), and a bot
## plays games on it: games end, balls stay on the table, shots get made.

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func _init() -> void:
	check(not Boards.has("zinc") and Boards.has(Boards.DEFAULT), "ENSEMBLE is the board, Le Zinc is gone")
	check(Boards.menu().size() == Boards.GENERATED.size(), "the menu lists every board")
	for spec in Boards.GENERATED:
		print(spec.name)
		# Guillaume, 2026-12-28: "Baked lighting on all boards is a must"
		# Guillaume, 2026-12-31: "find a quiet theme for each of the boards"
		check(Looks.ALL.has(spec.id) and Looks.word(spec).length() == 4, "the board has its look (scripts/looks.gd)")
		var none := 0
		for r in spec.get("rails", []):
			for i in r.size() - 1:
				none += int(r[i][0] == r[i + 1][0] and r[i][1] == r[i + 1][1])
		check(none == 0, "no wall of zero length (it makes the ball vanish)")
		for n in ["floor.png", "tops.png", "env.hdr"]:
			check(ResourceLoader.exists("%s%s_%s" % [Looks.DIR, spec.id, n]), "its %s is drawn (tools/looks/make.py %s, then --import)" % [n, spec.id])
		check(ResourceLoader.exists(Stage.light_path(spec)), "the light map is baked for this version of the board (tools/bake_light.gd -- %s, then --import)" % spec.id)
		var t := Table.new(spec)
		check(not t.has_upper, "no upper flipper")
		if spec.has("lanes"):
			# Guillaume, 2026-12-31: "when you have cafe switches, that there are four"
			var lane_ids := t.sensors.filter(func(s): return s.kind == "lane").map(func(s): return s.id)
			check(lane_ids == [0, 1, 2, 3], "four CAFE switches in the top lanes %s" % [lane_ids])
		check(t.ramps.size() == spec.ramps.size(), "%d ramps built" % t.ramps.size())
		var rest := BoardGen.rest_points(spec, 4.0)
		check(rest.is_empty(), "G2 no rest points %s" % [rest])
		if spec.has("scoop"):
			var gone := _scoop_lost(spec)
			check(gone <= 2, "the scoop throws the ball at a flipper, not down between them (%d of 15 lost)" % gone)
		var launch := BoardGen.launch_rate(spec)
		check(launch >= 0.95, "G4 launches reach the upper field (or cross it, curved start lane) (%.0f%%)" % (launch * 100.0))
		if spec.has("stages"):
			# every stage, flaps all one way then the other: no ball can rest anywhere
			for s in range(1, spec.stages.size() + 1):
				for side in ["a", "b"]:
					var v: Dictionary = spec.duplicate(true)
					v.start_stage = s
					for tg in v.get("toggles", []):
						tg.start = side
					var rs := BoardGen.rest_points(v, 4.0)
					check(rs.is_empty(), "G2 stage %d, flaps at %s: no rest points %s" % [s, side, rs])
		var crated := false
		for d in spec.get("digital", []):
			crated = crated or d.kind == "crates"
		var events := {}
		var secs := 0.0
		var played := [spec]
		if crated:
			# the board in its other state too (AGENTS.md: "run the tests with the board in every
			# state"): crates blown away for good, so the cellar saucer behind them gets played
			var open: Dictionary = spec.duplicate(true)
			open.digital = open.digital.filter(func(d): return d.kind != "crates")
			played.append(open)
			var rest_open := BoardGen.rest_points(open, 4.0)
			check(rest_open.is_empty(), "G2 no rest points with the crates gone %s" % [rest_open])
		if spec.has("stages"):
			# and in its last stage, where the cellar saucer behind the crates opens
			var last: Dictionary = spec.duplicate(true)
			last.start_stage = spec.stages.size()
			played.append(last)
		for g in 3 * played.size():
			var sim := Sim.new(200 + g, played[g / 3])
			var bot := Bot.new(200 + g)
			sim.step({"start": true})
			var out := false
			for i in int(20.0 * 60.0 * Sim.HZ):
				sim.step(bot.input(sim))
				for e in sim.events:
					events[e[0]] = events.get(e[0], 0) + 1
				for b in sim.balls:
					# a ball riding a ramp may pass outside the playfield where the board lets ramps
					# go out (ENSEMBLE's ramp 1; zmodel allows up to 6 cm out), never further
					var m := 7.0 if b.layer > 0 and spec.get("ramps_outside", false) else 1.0
					if b.state == "play" and (b.p.x < -m or b.p.x > Table.W + m or b.p.y > Table.TOP + 1.0):
						out = true
				if sim.state == "over":
					break
			check(sim.state == "over", "game %d ends (score %s, %.0f s)" % [g, Sim._fmt(sim.score), sim.t])
			check(not out, "game %d: balls stay on the table" % g)
			secs += sim.t
		var per_ball := secs / (3.0 * played.size() * Sim.BALLS_PER_GAME)
		check(per_ball > 15.0, "balls last %.0f s on average" % per_ball)
		var what: String = Sim.new(1, spec).orders[3].what
		check(events.get(what, 0) > 0, "the last order can be filled here (%s)" % what)
		for kind in ["ramp", "orbit", "bumper", "lane"]:
			if kind == "ramp" and spec.ramps.is_empty():
				# no ramps on this board (LE XYLOPHONE): the lane up the side pays the jackpot instead
				_no_ramp_rules(spec)
				continue
			if kind == "lane" and not spec.has("lanes"):
				continue     # no top lanes on this board (La Mezzanine's mezzanine stands there)
			if kind == "bumper" and spec.get("bumpers", []).is_empty():
				continue     # no pops on this board (board 3's first build: shots only)
			if kind == "orbit" and not spec.get("sensors", []).any(func(q): return q.kind == "orbit"):
				continue     # no lane up a side wall on this board (LE BOWLING, redrawn: the arch ramp starts there)
			check(events.get(kind, 0) > 0, "%s made (%d)" % [kind, events.get(kind, 0)])
		if spec.has("scoop"):
			check(events.get("scoop", 0) > 0, "saucer made (%d)" % events.get("scoop", 0))
		if spec.has("lock"):
			check(events.get("lock", 0) > 0 and events.get("multiball", 0) > 0, "La Cafetière: balls stored (%d), multiballs (%d)" % [events.get("lock", 0), events.get("multiball", 0)])
			_lock_rules(spec)
		if crated:
			check(events.get("blast", 0) > 0, "crates blown up (%d)" % events.get("blast", 0))
		if spec.has("stages"):
			check(events.get("stage", 0) > 0, "the board moves on a stage (%d)" % events.get("stage", 0))
			if spec.has("toggles"):
				check(events.get("toggle", 0) > 0, "flaps swing (%d)" % events.get("toggle", 0))
		_target_rules(spec)
		if spec.get("banks", []).any(func(k): return k.get("line", false)):
			_line_test(spec)
		if spec.get("banks", []).any(func(k): return k.get("gate", false)):
			_gate_test(spec)
		if spec.get("banks", []).any(func(k): return k.get("row", false)):
			_row_test(spec)
		if spec.has("disc"):
			_disc_rules(spec)
		if spec.has("small_loop"):
			_lap_rules(spec)
		if spec.has("holes"):
			check(events.get("hole", 0) > 0, "balls drop in the holes (%d), all of them (%d)" % [events.get("hole", 0), events.get("holes", 0)])
			_hole_rules(spec)
		if spec.has("mill"):
			check(events.get("sail", 0) > 0, "balls spin the mill (%d quarter turns), bonuses (%d)" % [events.get("sail", 0), events.get("gale", 0)])
			_mill_rules(spec)
		if spec.has("moles"):
			check(events.get("mole", 0) > 0, "moles are hit (%d), bonuses (%d)" % [events.get("mole", 0), events.get("moles", 0)])
			_mole_rules(spec)
		if spec.has("zip"):
			check(events.get("zip", 0) > 0, "the flippers zip together (%d times)" % events.get("zip", 0))
			_zip_rules(spec)
			_sling_loop(spec)
		if spec.has("belt"):
			check(events.get("plate", 0) > 0, "plates are taken (%d), meals (%d)" % [events.get("plate", 0), events.get("meal", 0)])
			_belt_rules(spec)
		if spec.has("web"):
			check(events.get("web", 0) > 0, "the web catches balls (%d), bonuses (%d)" % [events.get("web", 0), events.get("webs", 0)])
			_web_rules(spec)
		if spec.has("cat"):
			_cat_rules(spec)
		if spec.has("puff"):
			_puff_rules(spec)
		if spec.has("ants"):
			_ants_rules(spec)
		if spec.has("clock"):
			_clock_rules(spec)
		if spec.has("dive"):
			_dive_rules(spec)
		if spec.has("roo"):
			_roo_rules(spec)
		if spec.has("sheep"):
			_sheep_rules(spec)
		if spec.has("whale"):
			check(events.get("gulp", 0) > 0 and events.get("spout", 0) > 0, "the whale swallows balls (%d) and blows them out (%d)" % [events.get("gulp", 0), events.get("spout", 0)])
			_whale_rules(spec)
		if spec.has("dam"):
			check(events.get("flood", 0) > 0 and events.get("ride", 0) > 0, "the dam breaks (%d) and the stream carries balls (%d)" % [events.get("flood", 0), events.get("ride", 0)])
			_dam_rules(spec)
		if spec.has("vine"):
			check(events.get("banana", 0) > 0, "the monkey gets bananas (%d), feasts (%d)" % [events.get("banana", 0), events.get("feast", 0)])
			_vine_rules(spec)
		if spec.has("duck"):
			check(events.get("duck", 0) > 0, "the gliding target is hit (%d), bonuses (%d)" % [events.get("duck", 0), events.get("ducks", 0)])
			_duck_rules(spec)
		if spec.has("captive"):
			check(events.get("captive", 0) + events.get("bell", 0) > 0, "the captive ball climbs (%d), rings the bell (%d)" % [events.get("captive", 0), events.get("bell", 0)])
			_captive_rules(spec)
		if spec.has("surface"):
			check(events.get("surface", 0) > 0 and events.get("plunge_down", 0) > 0 and events.get("nut", 0) > 0, "the second table: %d balls come up, %d fall back, %d coconuts" % [events.get("surface", 0), events.get("plunge_down", 0), events.get("nut", 0)])
			_surface_rules(spec, played)
		if spec.has("pins"):
			check(events.get("pin", 0) > 0, "pins hit (%d)" % events.get("pin", 0))
			_pin_rules(spec)
		for ri in spec.ramps.size():
			if spec.ramps[ri].has("branch"):
				_branch_rules(spec, ri)
			if spec.ramps[ri].get("far_mouth", false):
				_far_mouth_test(spec, ri)
			_own_mouth_test(spec, ri)
		if spec.has("deck"):
			# the mezzanine: reached up the stairs, its bottles hit, and left down the stairs
			for kind in ["deck", "bottle", "deck_drain"]:
				check(events.get(kind, 0) > 0, "mezzanine: %s (%d)" % [kind, events.get(kind, 0)])
		if spec.get("upper") is Dictionary and spec.upper.has("pivot"):
			_behind_flipper_test(spec)
	print("FAILED %d" % fails if fails > 0 else "ALL PASSED")
	quit(1 if fails > 0 else 0)


## A ramp that passes high over its own mouth (LE COBRA's coil): a ball on its way there stays on it.
func _own_mouth_test(spec: Dictionary, ri: int) -> void:
	var sim := Sim.new(4, spec)
	var r: Table.Ramp = sim.table.ramps[ri]
	var flat := func(i: int) -> Vector2: return Vector2(r.pts[i].x, r.pts[i].y)
	var over := -1
	for i in r.pts.size():
		if over < 0 and r.cum[i] > 20.0 and flat.call(i).distance_to(flat.call(0)) < 3.0:
			over = i
	if over < 0 or r.fed:
		return
	var k := over
	while r.cum[k] > r.cum[over] - 10.0:
		k -= 1
	sim.step({"start": true})
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = r.layer
	b.ramp_i = k
	b.ramp_d = r.cum[k]
	b.p = flat.call(k)
	b.v = (flat.call(k + 1) - b.p).normalized() * 120.0
	var got := ""
	for i in int(6.0 * Sim.HZ):
		sim.step()
		for e in sim.events:
			if got == "" and e[0] in ["ramp", "ramp_fail"] and e[1] == ri:
				got = e[0]
	check(got == "ramp", "ramp %d: a ball stays on it where it passes over its own mouth (%s)" % [ri, got])


## Fast balls thrown at an upper flipper while it moves: none may end up inside the wood behind it.
func _behind_flipper_test(spec: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var polys: Array[PackedVector2Array] = []
	for bl in spec.get("blocks", []):
		var poly := PackedVector2Array()
		for q in bl.pts:
			poly.append(Vector2(q[0], q[1]))
		polys.append(poly)
	var edge := func(p: Vector2) -> float:
		var best := INF
		for poly in polys:
			for i in poly.size():
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
		return best
	var inside := func(p: Vector2) -> bool: return polys.any(func(poly): return Geometry2D.is_point_in_polygon(p, poly))
	var sim := Sim.new(4, spec)
	var pivot := Vector2(spec.upper.pivot[0], spec.upper.pivot[1])
	var key := "right" if spec.upper.right else "left"
	var thrown := 0
	var lost := 0
	for n in 400:
		var at := pivot + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(8.0, 16.0)
		if inside.call(at) or edge.call(at) < 1.6 or at.x < 3.0 or at.x > 45.0:
			continue
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		b.state = "play"
		b.layer = 0
		b.p = at
		b.v = (pivot + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-6.0, 3.0)) - at).normalized() * rng.randf_range(150.0, 400.0)
		var flip := rng.randi_range(0, 20)
		thrown += 1
		for i in int(0.3 * Sim.HZ):
			sim.step({key: i >= flip and i < flip + 10})
			if b.state == "play" and b.layer == 0 and inside.call(b.p) and edge.call(b.p) > 0.2:
				lost += 1
				break
	check(thrown > 50 and lost == 0, "upper flipper: no ball goes into the wood behind it (%d of %d)" % [lost, thrown])


## Sink a ball in the scoop: the free ball in play.
func _sink(sim: Sim) -> void:
	# through a guarded lane the ball only gets there once its targets are down
	for g in sim.table.drop_groups:
		if g.line:
			for sg in sim.table.segs:
				if sg.kind == "drop" and sg.id in g.ids:
					sg.active = false
					sim.drops[sg.id] = true
	for b in sim.balls:
		if b.state == "play":
			b.p = sim.table.scoop
			b.v = Vector2.ZERO
			b.layer = 0
			b.z = 0.0
			break
	for i in 30:
		sim.step()


func _stored(sim: Sim) -> int:
	var n := 0
	for b in sim.balls:
		if b.state == "locked" and b.hold < 0.0:
			n += 1
	return n


## The ball lock (spec.lock): one ball stored per place but the last, which lets them all out;
## stored balls stay for the next ball after a drain.
func _lock_rules(spec: Dictionary) -> void:
	var places: int = spec.lock.slots.size()
	var sim := Sim.new(7, spec)
	sim.step({"start": true})
	for k in places - 1:
		_sink(sim)
		check(_stored(sim) == k + 1 and sim.balls_live() == 1, "ball %d stored, a new one served" % (k + 1))
	if spec.lock.get("vertical", false):
		for i in int(1.0 * Sim.HZ):
			sim.step()
		var zs := []
		for b in sim.balls:
			if b.state == "locked" and b.hold < 0.0:
				zs.append(snappedf((b.z - float(spec.lock.z)) / cos(deg_to_rad(float(spec.lock.get("tilt", 0.0)))), 0.01))
		zs.sort()
		var want := range(places - 1).map(func(k): return snappedf(2.0 * k * Table.BALL_R, 0.01))
		check(zs == want, "upright tube: the balls stack from the foot up (%s)" % str(zs))
	_sink(sim)
	var out := 0
	for i in int(4.0 * Sim.HZ):
		sim.step()
		for e in sim.events:
			if e[0] == "eject":
				out += 1
	check(sim.multiball and _stored(sim) == 0 and out == places, "ball %d: they all come out of the scoop, multiball (%d ejects)" % [places, out])
	var sim2 := Sim.new(8, spec)
	sim2.step({"start": true})
	sim2.ball_save = 0.0
	_sink(sim2)
	for b in sim2.balls:
		if b.state == "play":
			b.p = Vector2(Table.PLAY_W * 0.5, -5.0)
			b.v = Vector2(0, -50)
	for i in int(8.0 * Sim.HZ):
		sim2.step()
	check(sim2.ball_no == 2 and _stored(sim2) == 1, "after a drain the stored ball is still there (ball %d, %d stored)" % [sim2.ball_no, _stored(sim2)])


## A ramp shot from both ends (`far_mouth`): up either mouth, the ball comes down the other, counts,
## and rolls on to a flipper by itself, not between them.
func _far_mouth_test(spec: Dictionary, ri: int) -> void:
	var pts: Array = spec.ramps[ri].path
	for from_far in [false, true]:
		var sim := Sim.new(4, spec)
		sim.step({"start": true})
		var q: Array = pts.duplicate()
		if from_far:
			q.reverse()
		var at := Vector2(q[0][0], q[0][1])
		var into := (Vector2(q[2][0], q[2][1]) - at).normalized()
		var b: Sim.Ball = sim.balls[0]
		b.state = "play"
		b.layer = 0
		b.p = at - into * 5.0
		b.v = into * 185.0
		var made := false
		var x := -1.0
		for i in int(8.0 * Sim.HZ):
			sim.step()
			for e in sim.events:
				made = made or (e[0] == "ramp" and e[1] == ri)
			if made and b.layer == 0 and b.p.y < 17.5:
				x = b.p.x
				break
		check(made, "the ramp counts from its %s mouth" % ("far" if from_far else "first"))
		check(x > 15.0 and x < 33.0 and absf(x - 24.0) > 3.0, "and its ball rolls to a flipper (x %.1f)" % x)


## Targets side by side in front of the scoop (a bank's `gate`): any one down lets the ball through to
## the scoop, they come back up once it has taken a ball, and a ball behind a standing one gets out.
func _gate_test(spec: Dictionary) -> void:
	var ids: Array = Sim.new(9, spec).table.drop_groups.filter(func(g): return g.line)[0].ids
	var through := 0
	var back := 0
	var out := 0
	for id in ids:
		for behind in [false, true]:
			var sim := Sim.new(9, spec)
			sim.step({"start": true})
			var sg: Table.Seg = sim.table.segs.filter(func(q): return q.kind == "drop" and q.id == id)[0]
			var mid := (sg.a + sg.b) * 0.5
			var b: Sim.Ball = sim.balls[0]
			b.state = "play"
			b.layer = 0
			if behind:
				b.p = mid - sg.front * 1.8
				b.v = Vector2.ZERO
				for i in int(3.0 * Sim.HZ):
					sim.step()
				out += 1 if (b.p - mid).dot(sg.front) > 0.0 or b.state != "play" else 0
				continue
			b.p = mid + sg.front * 3.0
			b.v = -sg.front * 200.0
			for i in 60:
				sim.step()
				if sim.drops[id]:
					break
			b.p = mid + sg.front * 1.0
			b.v = -sg.front * 230.0
			var took := false
			for i in int(12.0 * Sim.HZ):
				sim.step()
				if not took and sim.events.any(func(e): return e[0] == "scoop"):
					took = true
					through += 1
				if took and sim.events.any(func(e): return e[0] == "line_up"):
					back += 1
					break
	check(through == ids.size(), "the gate: each target down opens a way to the scoop (%d of %d)" % [through, ids.size()])
	check(back == ids.size(), "the gate comes back up once the scoop took the ball (%d)" % back)
	check(out == ids.size(), "a ball behind the gate gets out (%d)" % out)


## Targets one behind another down a lane (a bank's `line`): knocked down front to back they stay
## down, from ball to ball too, until the scoop behind them has taken a ball; then they come back up.
func _line_test(spec: Dictionary) -> void:
	var sim := Sim.new(9, spec)
	sim.step({"start": true})
	var ids: Array = []
	for g in sim.table.drop_groups:
		if g.line:
			ids = g.ids
	var mid := {}
	for sg in sim.table.segs:
		if sg.kind == "drop" and sg.id in ids:
			mid[sg.id] = (sg.a + sg.b) * 0.5
	var into: Vector2 = (mid[ids[-1]] - mid[ids[0]]).normalized()
	var b: Sim.Ball = sim.balls[0]
	var order := []
	for k in ids.size():
		b.p = mid[ids[0]] - into * 2.5
		b.v = into * 220.0
		b.layer = 0
		for i in 30:
			sim.step()
			for e in sim.events:
				if e[0] == "drop" and e[1] in ids:
					order.append(e[1])
			if order.size() > k:
				break
	check(order == ids, "the guarded lane falls front to back, one hit each %s" % [order])
	var down := func(): return ids.filter(func(i): return sim.drops[i]).size()
	sim._new_ball(true)
	check(down.call() == ids.size(), "it stays open for the next ball")
	_sink(sim)
	for i in int(3.0 * Sim.HZ):
		sim.step()
	check(down.call() == 0, "once the scoop has taken a ball its targets come back up")


## No ramps (LE XYLOPHONE): no order asks for one, and in multiball a shot up the side lane wins the jackpot.
func _no_ramp_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	check(not sim.orders.any(func(o): return o.what == "ramp"), "no ramps: no order asks for one")
	sim.step({"start": true})
	sim._start_multiball()
	var gate: Dictionary = spec.sensors.filter(func(q): return q.kind == "orbit")[0]
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	b.p = (Board.v2(gate.a) + Board.v2(gate.b)) * 0.5 - Vector2(0, 4.0)
	b.v = Vector2(0, 250.0)
	var won := false
	for i in 30:
		sim.step()
		won = won or sim.events.any(func(e): return e[0] == "jackpot")
	check(won, "no ramps: the lane up the side pays the jackpot")


## Targets one behind another in a lane that ends at a wall (a bank's `row`): they fall front to back, pay as a bank
## and come back up only once the ball has left the lane.
func _row_test(spec: Dictionary) -> void:
	var sim := Sim.new(9, spec)
	sim.step({"start": true})
	var ids: Array = sim.table.drop_groups.filter(func(g): return g.row)[0].ids
	var segs: Array = ids.map(func(i): return sim.table.segs.filter(func(s): return s.kind == "drop" and s.id == i)[0])
	var mid := segs.map(func(s): return (s.a + s.b) * 0.5)
	var into: Vector2 = (mid[-1] - mid[0]).normalized()
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	var order := []
	var paid := 0
	for k in ids.size():
		b.p = mid[0] - into * 2.5
		b.v = into * 220.0
		for i in 30:
			sim.step()
			for e in sim.events:
				if e[0] == "drop" and e[1] in ids:
					order.append(e[1])
				paid += int(e[0] == "bank")
			if order.size() > k:
				break
	check(order == ids and paid == 1, "the row falls front to back, one hit each, and pays once %s (%d)" % [order, paid])
	b.p = mid[1]
	b.v = Vector2.ZERO
	sim.step()
	check(ids.all(func(i): return sim.drops[i]), "the row stays down while a ball is in its lane")
	b.p = Vector2(24, 50)
	sim.step()
	check(not ids.any(func(i): return sim.drops[i]), "the row comes back up once the ball has left")


## Every standup counts a square hit on its face (a bank's own body once stood in front of its
## targets, so a ball bounced off and nothing scored).
func _target_rules(spec: Dictionary) -> void:
	var dead := []
	for i in spec.get("standups", []).size():
		var su: Dictionary = spec.standups[i]
		var n := Board.v2(su.n).normalized()
		if n.y >= 0.0:
			continue    # facing up the board: the rules don't count those
		var sim := Sim.new(1, spec)
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		b.p = Board.v2(su.c) + n * 2.6
		b.v = -n * 200.0
		var hit := false
		for k in 6:
			sim.step({})
			for e in sim.events:
				hit = hit or (e[0] == "standup" and e[1] == i)
		if not hit:
			dead.append(i)
	check(dead.is_empty(), "every target counts a square hit %s" % [dead])


## The record player: it turns a ball's path its own way without changing its speed much, and a
## target hit reverses it.
func _disc_rules(spec: Dictionary) -> void:
	var bend := []
	for flip in [false, true]:
		var sim := Sim.new(1, spec)
		sim.start_game()
		if flip:
			sim._on("standup", 0, 0.0)
			for k in 30:
				sim.step({})
		var b: Sim.Ball = sim.balls[0]
		b.p = sim.table.disc - Vector2(0, sim.table.disc_r + 0.5)
		b.v = Vector2(0, 300.0)
		for k in 8:
			sim.step({})
			if b.p.distance_to(sim.table.disc) > sim.table.disc_r + 0.6:
				break
		bend.append(rad_to_deg(Vector2.UP.angle_to(Vector2(b.v.x, -b.v.y))))
	check(absf(bend[0]) > 8.0 and absf(bend[1]) > 8.0 and bend[0] * bend[1] < 0.0,
		"the record bends a shot, the other way after a target hit (%.0f, %.0f deg)" % bend)


## Holes in the floor (LE GRUYERE): a slow ball drops in and a fast one skips over, all of them pay once, and
## a ball kicked out always comes down to the flippers: with nobody playing, it drains (it once fell back for ever).
func _hole_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var lit := []
	var pays := 0
	var skips := true
	for k in spec.holes.size():
		var p := Board.v2(spec.holes[k].p)
		for slow in [false, true]:
			sim._cool.clear()
			b.state = "play"
			b.hole = -1
			b.layer = 0
			b.p = p - Vector2(0, 0.0 if slow else 1.5)
			b.v = Vector2(0, 20.0 if slow else 250.0)
			for i in 3:
				sim.step()
				pays += sim.events.filter(func(e): return e[0] == "holes").size()
			skips = skips and (slow or b.hole < 0)
		lit.append(sim.holes.count(true) if b.hole == k else -1)
	check(lit == range(1, spec.holes.size()) + [0] and pays == 1, "every hole catches a slow ball, the last one pays them all %s" % [lit])
	check(skips, "a fast ball skips over the holes")
	var stuck := 0
	for k in spec.holes.size():
		for s in 12:
			var one := Sim.new(s + 1, spec)
			one.start_game()
			one.ball_save = 0.0
			var c: Sim.Ball = one.balls[0]
			c.p = Board.v2(spec.holes[k].p)
			c.v = Vector2.ZERO
			var i := 0
			while i < 60 * 30 and c in one.balls and c.state != "gone" and c.p.y > 20.0:
				one.step()
				i += 1
			stuck += int(i >= 60 * 30)
	check(stuck == 0, "a ball out of a hole always comes back down (%d of %d did not)" % [stuck, 12 * spec.holes.size()])


## The mill (LE MOULIN): the wind turns it slowly and scores nothing, a hit spins it and scores, it slows down
## again, so many quarter turns pay one bonus, and a ball dropped on it at any angle comes down.
func _mill_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var wind := sim.mill_w
	var turns := 0
	for i in 600:
		sim.step()
		turns += sim.events.filter(func(e): return e[0] == "sail").size()
	check(turns == 0 and is_equal_approx(sim.mill_w, wind) and absf(wind) > 0.3, "the wind alone turns the mill and scores nothing (%.1f rad/s)" % sim.mill_w)
	var b: Sim.Ball = sim.balls[0]
	sim.mill_a = 0.0
	b.state = "play"
	b.layer = 0
	b.p = sim.mill_c + Vector2(sim.mill_r * 0.8, -Table.BALL_R - Sim.SAIL_R - 0.3)
	b.v = Vector2(0, 200.0)
	var fast := 0.0
	for i in 20:
		sim.step()
		fast = maxf(fast, absf(sim.mill_w))
	b.p = Vector2(24, 40)
	for i in 1800:
		b.p = Vector2(24, 40)
		b.v = Vector2.ZERO
		sim.step()
		turns += sim.events.filter(func(e): return e[0] == "sail").size()
	check(fast > 4.0 and turns > 3 and absf(sim.mill_w) < absf(wind) * 1.5, "a hit spins the mill (%.1f rad/s, %d quarter turns), then it slows down" % [fast, turns])
	var pays := 0
	sim.mill_n = 0
	for i in Sim.GALE:
		sim.events.clear()
		sim._on("sail", 0, 0.0)
		pays += sim.events.filter(func(e): return e[0] == "gale").size()
	check(pays == 1, "%d quarter turns pay one bonus (%d)" % [Sim.GALE, pays])
	var stuck := 0
	for k in 18:
		var one := Sim.new(k + 1, spec)
		one.start_game()
		one.ball_save = 0.0
		one.mill_a = k * PI / 36.0
		var c: Sim.Ball = one.balls[0]
		c.p = one.mill_c + Vector2(0, one.mill_r + Table.BALL_R + 0.5)
		c.v = Vector2.ZERO
		var i := 0
		while i < 60 * 20 and c in one.balls and c.state == "play" and c.p.y > 20.0:
			one.step()
			i += 1
		stuck += int(i >= 60 * 20)
	check(stuck == 0, "a ball dropped on the mill always comes down (%d of 18 did not)" % stuck)


## The moles (LA TAUPE): one up at a time, never the same twice running, all of them in turn; a hit scores once
## and sends it down, so many pay a bonus; one never comes up under a ball; down, a ball rolls over the hole.
func _mole_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var hits := 0
	var pays := 0
	var back := true
	var twice := false
	var seen := {}
	var last := -1
	for k in Sim.MOLES:
		var i := 0
		while sim.mole < 0 and i < 300:
			b.state = "play"
			b.layer = 0
			b.p = Vector2(24, 40)
			b.v = Vector2.ZERO
			sim.step()
			i += 1
		twice = twice or sim.mole == last
		last = sim.mole
		seen[last] = true
		b.p = sim.moles[sim.mole] - Vector2(0, Sim.MOLE_R + Table.BALL_R + 0.3)
		b.v = Vector2(0, 200.0)
		for j in 12:
			sim.step()
			hits += sim.events.filter(func(e): return e[0] == "mole").size()
			pays += sim.events.filter(func(e): return e[0] == "moles").size()
		back = back and b.v.y < 0.0 and sim.mole < 0
	check(hits == Sim.MOLES and pays == 1 and back, "a hit mole scores once, goes down and throws the ball back (%d hits, %d bonus)" % [hits, pays])
	check(not twice and seen.size() == sim.moles.size(), "every mole takes its turn, never the same twice running (%d of %d)" % [seen.size(), sim.moles.size()])
	var under := false
	for i in 60 * 60:
		b.p = sim.moles[0]
		b.v = Vector2.ZERO
		sim.step()
		under = under or sim.mole == 0
	check(not under, "a mole never comes up under a ball")
	var two := Sim.new(2, spec)
	two.start_game()
	var c: Sim.Ball = two.balls[0]
	two.mole = -1
	two.mole_t = 99.0
	c.state = "play"
	c.layer = 0
	c.p = two.moles[0] - Vector2(0, 4)
	c.v = Vector2(0, 200.0)
	for i in 6:
		two.step()
	check(c.p.y > two.moles[0].y + 2.0 and absf(c.p.x - two.moles[0].x) < 0.5, "a ball rolls over a hole whose mole is down")


## LE JEAN's first shape sent a ball from sling to wall to sling for ever: after a dozen kicks with nothing else
## hit they vary, before that they are always the same.
func _sling_loop(spec: Dictionary) -> void:
	var ways := [{}, {}]
	for k in 2:
		for i in 6:
			var sim := Sim.new(i + 1, spec)
			sim.start_game()
			sim.sling_run = Sim.SLING_LOOP * k
			var b: Sim.Ball = sim.balls[0]
			b.state = "play"
			b.layer = 0
			var s: Table.Seg = sim.table.segs.filter(func(q): return q.kind == "sling" and q.id == 0)[0]
			var n := Vector2(-(s.b - s.a).y, (s.b - s.a).x).normalized()
			b.p = (s.a + s.b) * 0.5 + n * (Table.BALL_R + 1.0)
			b.v = -n * 150.0
			for j in 8:
				sim.step()
			ways[k][snappedf(b.v.angle(), 0.01)] = true
	check(ways[0].size() == 1 and ways[1].size() > 2, "a ball going round between the slings is sent another way (%d, %d ways)" % [ways[0].size(), ways[1].size()])


## The zip (LE JEAN): a finished row of falling targets brings the flippers together, no ball gets through while
## they are, even with nobody playing; then they open, the ball drains, and the next ball starts with them open.
func _zip_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var home := sim.flippers[0].pivot
	for s in sim.table.segs:
		if s.kind == "drop":
			sim._on("drop", s.id, 0.0)
	check(sim.zip_t > 0.0, "the last target of the row zips the flippers together")
	for i in 30:
		sim.step()
	var room := sim.flippers[1].tip().x - sim.flippers[0].tip().x - 2.0 * Table.FLIP_R2
	check(room < Table.BALL_R * 2.0 - 0.5 and room > 0.2, "no ball fits between them (%.1f cm)" % room)
	var b: Sim.Ball = sim.balls[0]
	sim.ball_save = 0.0
	b.state = "play"
	b.layer = 0
	b.p = Vector2(24.0, 40.0)
	b.v = Vector2(0, -150.0)
	var held := true
	while sim.zip_t > 0.0:
		sim.step()
		held = held and b.p.y > 9.0
	check(held, "a ball down the middle stays on them as long as they are shut")
	var left := 0
	while b in sim.balls and b.state == "play" and b.p.y > 5.0 and left < 600:
		sim.step()
		left += 1
	check(left < 600 and sim.flippers[0].pivot.is_equal_approx(home), "then they open again and let it go (%.1f s)" % (left / 60.0))
	sim.zip_t = 9.0
	sim._new_ball(true)
	check(sim.zip_t == 0.0, "the next ball starts with the flippers open")


## The belt (LE SUSHI): its plates go round on the edge, a knock takes the one that is passing and only that one,
## a knock between two takes none, the kitchen fills the places again, and no ball stays on the counter.
func _belt_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var worst := 0.0
	for i in 72:
		var s := sim.belt_len * i / 72.0
		var p := sim.belt_point(s)
		worst = maxf(worst, absf(wrapf(sim.belt_at(p) - s, -sim.belt_len * 0.5, sim.belt_len * 0.5)))
		worst = maxf(worst, absf(Geometry2D.get_closest_point_to_segment(p, sim.belt_a, sim.belt_b).distance_to(p) - sim.belt_r))
	check(worst < 0.01, "a place on the belt and its point on the edge agree all the way round (%.3f)" % worst)
	var b: Sim.Ball = sim.balls[0]
	var knock := func(at: float) -> int:
		var c := Geometry2D.get_closest_point_to_segment(sim.belt_point(at), sim.belt_a, sim.belt_b)
		var n: Vector2 = (sim.belt_point(at) - c).normalized()
		sim._cool.clear()
		b.state = "play"
		b.layer = 0
		b.p = sim.belt_point(at) + n * (Table.BALL_R + 0.2)
		b.v = -n * 150.0
		var got := 0
		for i in 5:
			sim.step()
			got += sim.events.filter(func(e): return e[0] == "plate").size()
		b.p = Vector2(24, 40)
		b.v = Vector2.ZERO
		return got
	var step := sim.belt_len / sim.plates.size()
	check(knock.call(sim.belt_s) == 1 and not sim.plates[0] and sim.plates.count(false) == 1, "a knock takes the plate that is passing")
	check(knock.call(sim.belt_s) == 0 and sim.plates.count(false) == 1, "where it was taken there is none to take")
	check(knock.call(sim.belt_s + step * 3.5) == 0 and sim.plates.count(false) == 1, "a knock halfway between two plates takes neither")
	for i in int(60.0 * float(spec.belt.lap)):
		b.p = Vector2(24, 40)
		b.v = Vector2.ZERO
		sim.step()
	check(sim.plates.count(false) == 0, "after a round the kitchen has filled every place")
	var stuck := 0
	for k in 12:
		var one := Sim.new(k + 1, spec)
		one.start_game()
		one.ball_save = 0.0
		var c: Sim.Ball = one.balls[0]
		c.p = one.belt_point(one.belt_a.distance_to(one.belt_b) + PI * one.belt_r * (0.4 + 0.2 * k / 11.0)) + Vector2(0, Table.BALL_R + 0.2)
		c.v = Vector2.ZERO
		var i := 0
		while i < 60 * 20 and c in one.balls and c.state == "play" and c.p.y > 20.0:
			one.step()
			i += 1
		stuck += int(i >= 60 * 20)
	check(stuck == 0, "a ball set down on top of the counter always comes down (%d of 12 did not)" % stuck)


## The web (L'ARAIGNEE): a fast ball crosses it and loses speed, a slow one is held and then thrown at a flipper
## (never down the middle, not always the same way), from wherever it stuck.
func _web_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	b.p = sim.web_c - Vector2(0, sim.web_r + 0.5)
	b.v = Vector2(0, 400.0)
	var n := 0
	while b.p.y < sim.web_c.y + sim.web_r and n < 120:
		sim.step()
		n += 1
	check(n < 120 and sim.web_ball == null and b.v.length() > 60.0 and b.v.length() < 380.0, "a fast ball crosses the web and slows down (%.0f)" % b.v.length())
	var ends := {}
	var ways := {}
	for k in 40:
		var one := Sim.new(k + 1, spec)
		one.start_game()
		one.ball_save = 0.0
		var c: Sim.Ball = one.balls[0]
		c.state = "play"
		c.layer = 0
		c.p = one.web_c + Vector2.from_angle(k * 2.4) * (one.web_r - 1.2) * sqrt(k / 40.0)
		c.v = Vector2.ZERO
		var end := "stuck"
		for i in 600:
			one.step()
			for f in 2:
				if c.p.distance_to(Geometry2D.get_closest_point_to_segment(c.p, one.flippers[f].pivot, one.flippers[f].tip())) < 2.3:
					end = "flipper"
			if end == "flipper":
				break
			if c.p.y < 9.0:
				end = "drain"
				break
		ends[end] = ends.get(end, 0) + 1
		ways[snappedf(c.p.x, 0.1)] = true
	check(ends.get("flipper", 0) == 40 and ways.size() > 8, "every ball it holds is thrown at a flipper (%s, %d ways)" % [ends, ways.size()])


## The scoop's throw, 15 times a touch different (speed 2%, angle 1 degree), flippers at rest: how many balls come
## down fast between the flipper tips, where no flip reaches them.
func _scoop_lost(spec: Dictionary) -> int:
	var lost := 0
	for k in 15:
		var sim := Sim.new(1, spec)
		sim.start_game()
		sim.ball_save = 0.0
		for sg in sim.table.segs:                  # the targets that guard a hole are down when a ball is in it
			if sg.kind == "drop" and not sim._line_of(sg.id).is_empty():
				sg.active = false
				sim.drops[sg.id] = true
		var kick: Vector2 = (sim.table.scoop_kick * (1.0 + (k % 3 - 1) * 0.02)).rotated(deg_to_rad((k / 3 - 2) * 0.5))
		var b: Sim.Ball = sim.balls[0]
		b.p = sim.table.scoop + kick.normalized() * 1.6
		b.v = kick
		for i in 300:
			sim.step()
			if b.p.y < 15.0 or b.state != "play":
				lost += int(b.state == "play" and b.p.x > 22.0 and b.p.x < 26.0 and absf(b.v.y) > 60.0)
				break
	return lost


## The cat (LE CHAT): awake it bats a ball away from the scoop, asleep it lets it in, and it lets go a ball that comes out.
func _cat_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var seen := {}
	var hole := sim.table.scoop
	var shoot := func(from: Vector2, v: Vector2) -> void:
		var b: Sim.Ball = sim.balls[0]
		b.state = "play"
		b.layer = 0
		b.p = from
		b.v = v
		for i in int(0.4 * Sim.HZ):
			sim.step()
			for e in sim.events:
				seen[e[0]] = seen.get(e[0], 0) + 1
			if seen.has("scoop"):
				return
	shoot.call(Vector2(hole.x, 50), Vector2(0, 150))
	check(seen.get("bat", 0) == 1 and not seen.has("scoop"), "the cat bats a ball away from its bowl")
	check(sim.cat_nap > 0.0, "then it sleeps")
	shoot.call(Vector2(hole.x, 50), Vector2(0, 150))
	check(seen.get("bat", 0) == 1 and seen.has("scoop"), "while it sleeps the ball gets in")
	sim.start_game()
	seen.clear()
	shoot.call(hole + Vector2(0, -2.5), Board.v2(spec.scoop.kick))
	check(not seen.has("bat") and sim.balls[0].p.y < hole.y - 10.0, "a ball thrown out of the hole is let go")
	for k in Sim.LIVES:
		sim.cat_nap = 0.0
		shoot.call(Vector2(hole.x + (0.5 if k % 2 == 0 else -0.5), 55), Vector2(0, 150))
	check(seen.get("bat", 0) == Sim.LIVES and seen.get("lives", 0) == 1, "%d blows pay a bonus (%d, %d)" % [Sim.LIVES, seen.get("bat", 0), seen.get("lives", 0)])


## The swelling bumper (LA GRENOUILLE): grows with every hit, croaks at the last one and is small again, leaks when left alone,
## and never leaves a ball inside it while it grows.
func _puff_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var seen := {}
	var run := func(sec: float, hold: bool) -> void:
		for i in int(sec * Sim.HZ):
			if hold:
				b.p = Vector2(24, 40)
				b.v = Vector2.ZERO
			b.state = "play"
			b.layer = 0
			sim.step()
			for e in sim.events:
				seen[e[0]] = seen.get(e[0], 0) + 1
	var last := sim.puff_r
	var grew := 0
	var pushed := 0
	for k in Sim.PUFFS:
		b.p = sim.puff_at + Vector2(0, -(sim.puff_r + Table.BALL_R + 0.3))
		b.v = Vector2(0, 120)
		run.call(0.05, false)
		pushed += int(b.v.y < 0.0 and b.p.distance_to(sim.puff_at) >= sim.puff_r + Table.BALL_R - 0.1)
		run.call(0.5, true)
		grew += int(sim.puff_r > last)
		last = sim.puff_r
	check(seen.get("puff", 0) == Sim.PUFFS and pushed == Sim.PUFFS, "each hit counts once and sends the ball away (%d, %d)" % [seen.get("puff", 0), pushed])
	check(grew == Sim.PUFFS and absf(sim.puff_r - sim.puff_hi) < 0.05, "it grows with every hit (%.2f cm)" % sim.puff_r)
	check(seen.get("croak", 0) == 1, "the last hit makes it croak")
	run.call(2.5, true)
	check(sim.puff_n == 0 and absf(sim.puff_r - sim.puff_lo) < 0.05, "then its air is out")
	b.p = sim.puff_at + Vector2(0, -(sim.puff_r + Table.BALL_R + 0.3))
	b.v = Vector2(0, 120)
	run.call(0.05, false)
	run.call(Sim.PUFF_LEAK + 1.0, true)
	check(sim.puff_n == 0, "left alone it loses its air")


## The ants (LE PIQUE-NIQUE): one that gets home takes a piece, one that is hit does not and bounces the ball; five
## stopped pay for what is left, and then or when all is gone there is a fresh picnic.
func _ants_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var seen := {}
	var rest := func(sec: float, done: Callable) -> void:
		for i in int(sec * Sim.HZ):
			b.state = "play"
			b.layer = 0
			b.p = Vector2(24, 40)
			b.v = Vector2.ZERO
			sim.step()
			for e in sim.events:
				seen[e[0]] = seen.get(e[0], 0) + 1
			if done.call():
				return
	rest.call(20.0, func(): return seen.has("stolen"))
	check(sim.food == Sim.FOOD - 1, "an ant that gets home has taken a piece (%d left)" % sim.food)
	var bounced := 0
	for k in Sim.ANTS:
		rest.call(20.0, func(): return sim.ant_go == 1 and sim.ant_s > sim.ant_len * 0.5)
		var at := sim.ant_p()
		b.p = at + Vector2(0, -(Sim.ANT_R + Table.BALL_R + 0.3))
		b.v = Vector2(0, 150)
		for i in 4:
			sim.step()
			for e in sim.events:
				seen[e[0]] = seen.get(e[0], 0) + 1
		bounced += int(b.v.y < 0.0)
	check(seen.get("ant", 0) == Sim.ANTS and bounced == Sim.ANTS, "a hit ant counts once and bounces the ball (%d, %d)" % [seen.get("ant", 0), bounced])
	check(seen.get("picnic", 0) == 1 and sim.food == Sim.FOOD, "five stopped save the picnic and bring a fresh one")
	check(seen.get("stolen", 0) == 1, "a hit ant takes nothing home")
	rest.call(90.0, func(): return seen.get("stolen", 0) == 1 + Sim.FOOD)
	check(seen.get("stolen", 0) == 1 + Sim.FOOD and sim.food == Sim.FOOD, "all eaten: a fresh picnic")


## The clock (LE COUCOU): hits move it on, the cuckoo comes out on the hour and not before, goes back in when it is hit
## or after its time, pushes a ball out of its way; twelve o'clock pays its bonus once.
func _clock_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var wait := func(sec: float) -> void:
		for i in int(sec * Sim.HZ):
			b.state = "play"
			b.layer = 0
			b.p = Vector2(24, 40)
			b.v = Vector2.ZERO
			sim.step()
	wait.call(0.2)
	check(sim.clock_min == 540 and sim.bird == 0.0, "a game starts at nine with the cuckoo in")
	sim.clock_min = 590
	sim._tick("bumper")
	wait.call(0.5)
	check(sim.clock_min == 593 and sim.bird == 0.0, "a bumper moves it on by three minutes")
	sim._tick("standup")
	wait.call(0.5)
	check(sim.bird == 1.0, "the cuckoo comes out on the hour")
	b.p = sim.bird_at + Vector2(0, -(Sim.BIRD_R + Table.BALL_R + 0.3))
	b.v = Vector2(0, 150)
	var hits := 0
	for i in 20:
		sim.step()
		hits += sim.events.filter(func(e): return e[0] == "cuckoo").size()
	check(hits == 1 and b.v.y < 0.0, "a ball hits it once and bounces off (%d)" % hits)
	wait.call(0.6)
	check(sim.bird == 0.0, "hit, it goes back in")
	sim.clock_min = 715
	sim._tick("orbit")
	check(sim.events.any(func(e): return e[0] == "noon"), "twelve o'clock pays")
	for i in 20:
		if i == 0:
			b.p = sim.bird_at
			b.v = Vector2.ZERO
		sim.step()
	check(b.p.distance_to(sim.bird_at) >= Sim.BIRD_R + Table.BALL_R - 0.1, "it pushes a ball out of its way")
	wait.call(Sim.BIRD_TIME + 1.0)
	check(sim.bird == 0.0, "nobody hits it: it goes back in by itself")


## The diving board (LE PLONGEOIR): a slow ball rolls back to the flippers' side, a faster one dives farther and gets
## better marks, all in the pool; 24 points of marks pay the podium.
func _dive_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var throw := func(speed: float) -> Array:
		b.state = "play"
		b.layer = 0
		b.p = sim.dive_at - sim.dive_u * 3.0
		b.v = sim.dive_u * speed
		var got := [-1, 0]
		for i in 200:
			sim.step()
			for e in sim.events:
				if e[0] == "splash":
					got[0] = e[1]
				got[1] += int(e[0] == "podium")
			if b.state == "play" and (got[0] >= 0 or i > 5) and sim.dive_ball == null:
				break
		return got
	check(throw.call(65.0)[0] == -1 and b.p.y < sim.dive_at.y and b.v.y < 0.0, "a slow ball rolls back down the board")
	var rings := [throw.call(130.0)[0], throw.call(250.0)[0], throw.call(380.0)[0]]
	check(rings == [0, 1, 2], "the faster the farther %s" % [rings])
	var far := []
	var paid: int = throw.call(400.0)[1]           # 6 + 8 + 10 came first: this one starts anew
	for k in 8:
		paid += throw.call(400.0)[1]
		far.append(snappedf(b.p.y, 0.1))
	check(paid == 3, "every third perfect dive pays the podium (%d in 9)" % paid)
	check(far.max() < 99.0 and far.min() > 88.0, "perfect dives end at the far end of the pool %s" % [far])


## The kangaroo (LE KANGOUROU): a ball shot up at it goes into the pouch and comes down one of the top lanes, a slow
## one or one from above does not; every third pays the bonus; it goes home and does not land on a ball.
func _roo_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var home := Vector2(spec.roo.at[0], spec.roo.at[1])
	var reach := Sim.ROO_R + Table.BALL_R + 0.3
	var lanes := {}
	var rode := 0
	var bonus := 0
	for k in 12:
		b.state = "play"
		b.layer = 0
		b.p = home + Vector2(0.4 * (k % 3 - 1), -reach)
		b.v = Vector2(0, 150)
		var there := false
		for i in 400:
			sim.step()
			bonus += sim.events.filter(func(e): return e[0] == "leaps").size()
			for e in sim.events:
				if e[0] == "lane" and not there:
					lanes[e[1]] = true
					there = true
			if b.state == "play" and b.p.y < 96.0 and sim.roo_go != 1:
				break
		rode += int(there)
		for i in 200:
			b.p = Vector2(24, 45)
			b.v = Vector2.ZERO
			sim.step()
	check(rode >= 11, "the kangaroo brings the ball to a top lane (%d of 12)" % rode)
	check(lanes.size() >= 3, "not always the same lane (%d of 4)" % lanes.size())
	check(bonus == 4, "every third ride pays the bonus (%d)" % bonus)
	var refused := 0
	for way in [[Vector2(0, -reach), Vector2(0, 30)], [Vector2(0.3, reach), Vector2(0, -150)], [Vector2(reach, 0.5), Vector2(-150, 0)]]:
		b.p = home + way[0]
		b.v = way[1]
		for i in 10:
			sim.step()
		refused += int(b.state == "play")
	check(refused == 3, "a slow ball or one from above or beside stays out (%d of 3)" % refused)
	# a ball lies where it wants to land
	sim.roo_go = 3
	sim.roo_t = 1.0
	for i in 120:
		b.p = home
		b.v = Vector2.ZERO
		sim.step()
	check(sim.roo_go == 3, "it waits until there is room to land")
	for i in 120:
		b.p = Vector2(24, 45)
		b.v = Vector2.ZERO
		sim.step()
	check(sim.roo_go == 0, "then it comes home")


## The sheep (LE MOUTON): one that is hit kicks the ball and walks on to the next spot; no two ever come closer than
## a ball fits between; twenty hits pay the bonus.
func _sheep_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var near := INF
	var flocks := 0
	var weak := 0
	var walked := 0
	for k in Sim.FLOCK:
		var s: Dictionary = sim.sheep[k % sim.sheep.size()]
		while s.t < 1.0:                                     # wait until it stands
			b.p = Vector2(24, 45)
			b.v = Vector2.ZERO
			sim.step()
		s.rest = 5.0
		var was: int = s.to
		b.state = "play"
		b.layer = 0
		b.p = s.p + Vector2(0, -(Sim.SHEEP_R + Table.BALL_R + 0.2))
		b.v = Vector2(0, 120)
		var away := 0.0
		for i in 3:
			sim.step()
			away = minf(away, b.v.y)
			flocks += sim.events.filter(func(e): return e[0] == "flock").size()
		weak += int(away > -200.0)
		b.p = Vector2(24, 45)
		for i in 150:
			b.p = Vector2(24, 45)
			b.v = Vector2.ZERO
			sim.step()
			for x in sim.sheep:
				for y in sim.sheep:
					if x != y:
						near = minf(near, x.p.distance_to(y.p))
		walked += int(s.to != was)
	check(weak == 0, "every sheep kicks the ball away (%d did not)" % weak)
	check(walked >= Sim.FLOCK * 0.6, "a sheep that is hit walks on (%d of %d)" % [walked, Sim.FLOCK])
	check(near >= 2.0 * (Sim.SHEEP_R + Table.BALL_R) + 0.1, "a ball always fits between two sheep (%.1f cm)" % (near - 2.0 * Sim.SHEEP_R))
	check(flocks == 1, "twenty hits pay the bonus (%d)" % flocks)


## The whale (LA BALEINE): it swallows one ball at a time, holds it for a moment and blows it up to the top of the
## table, never the same way; every third pays the bonus.
func _whale_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var tops := []
	var ways := {}
	var jonas := 0
	for k in 9:
		b.state = "play"
		b.layer = 0
		b.p = sim.whale_mouth + Vector2(0, -6.0)
		b.v = Vector2(0, 150)
		var top := 0.0
		var held := 0
		for i in 400:
			sim.step()
			held += int(sim.whale_ball == b)
			jonas += sim.events.filter(func(e): return e[0] == "jonas").size()
			if sim.events.any(func(e): return e[0] == "spout"):
				ways[b.v.snapped(Vector2(1, 1))] = true
				for j in 40:
					sim.step()
					top = maxf(top, b.p.y)
				break
		if held * 1.0 / Sim.HZ < Sim.GULP * 0.8:
			top = -1.0
		tops.append(snappedf(top, 1.0))
	check(tops.min() > 85.0, "each ball is held and blown up the table %s" % [tops])
	check(ways.size() >= 7, "never the same way (%d of 9)" % ways.size())
	check(jonas == 3, "every third pays the bonus (%d)" % jonas)


## The dam (LE CASTOR): a soft touch takes no log, three knocks break it; then a slow ball is carried down to the
## end of the stream and a fast one crosses it; with a ball in the way it is not built again, without one it is.
func _dam_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var mid := sim.dam_a.lerp(sim.dam_b, 0.5)
	var down := (sim.dam_b - sim.dam_a).normalized().orthogonal()
	if down.y > 0.0:
		down = -down
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	var knock := func(speed: float) -> void:
		b.p = mid + down * (Sim.LOG_R + Table.BALL_R + 0.1)
		b.v = -down * speed
		sim.step()
		b.p = Vector2(10, 45)
		b.v = Vector2.ZERO
		for i in 40:
			sim.step()
			b.p = Vector2(10, 45)
			b.v = Vector2.ZERO
	knock.call(20.0)
	check(sim.logs == Sim.LOGS, "a soft touch takes no log")
	for i in Sim.LOGS:
		knock.call(150.0)
	check(sim.logs == 0 and sim.flow > 0.0, "three knocks break the dam (%d logs)" % sim.logs)
	var rides := 0
	b.p = sim.stream[2]
	b.v = Vector2(0, -20)
	var low := 999.0
	for i in 200:
		sim.step()
		rides += sim.events.filter(func(e): return e[0] == "ride").size()
		low = minf(low, b.p.distance_to(sim.stream[-1]))
		if rides > 0:
			break
	check(rides == 1 and low < Table.BALL_R * 2.5, "a slow ball rides the stream to its end (%.1f cm from it)" % low)
	b.p = sim.stream[sim.stream.size() / 2] - Vector2(0, 5.0)
	b.v = Vector2(0, 330)
	for i in 2:
		sim.step()
	check(b.v.y > 280.0 and absf(b.v.x) < 10.0, "a fast ball crosses it (%.0f)" % b.v.y)
	sim.flow = 0.01
	for i in 30:
		b.p = mid
		b.v = Vector2.ZERO
		sim.step()
	check(sim.flow == 0.0 and sim.logs == 0, "it is not built on top of a ball")
	b.p = Vector2(10, 45)
	b.v = Vector2.ZERO
	sim.step()
	check(sim.logs == Sim.LOGS, "the way is free: the dam stands again")


## The monkey (LE SINGE): left alone it hangs still; hit, it swings and stays on its vine and within its arc; it
## takes one banana a swing, six make a feast and hang there again; it comes to rest.
func _vine_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var rest := sim.vine_at - Vector2(0, sim.vine_len)
	for i in 300:
		sim.step()
	check(sim.monkey_p.distance_to(rest) < 0.05, "left alone the monkey hangs still")
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	b.p = rest + Vector2(-(Sim.MONKEY_R + Table.BALL_R + 0.2), -0.5)
	b.v = Vector2(350.0, 0)
	var far := 0.0
	var worst := 0.0
	var got := 0
	var knocks := 0
	for i in 900:
		sim.step()
		knocks += sim.events.filter(func(e): return e[0] == "monkey").size()
		got += sim.events.filter(func(e): return e[0] == "banana").size()
		if i > 8:
			b.p = Vector2(24, 40)
			b.v = Vector2.ZERO
		var hang := sim.monkey_p - sim.vine_at
		far = maxf(far, absf(rad_to_deg(Vector2(0, -1).angle_to(hang))))
		worst = maxf(worst, hang.length() - sim.vine_len)
	check(knocks == 1 and far > Sim.BANANA_AT and far < Sim.VINE_MAX + 0.1 and worst < 0.01, "a hit swings it out to the bananas and never past its arc (%.0f degrees)" % far)
	check(got >= 1 and sim.bananas[0] + sim.bananas[1] == 2 * Sim.BUNCH - got, "it takes one banana a swing (%d)" % got)
	check(sim.monkey_v.length() < 12.0, "then it comes to rest (%.1f)" % sim.monkey_v.length())
	sim.bananas = [0, 1]
	sim.monkey_p = rest
	sim.monkey_v = Vector2(200.0, 0)
	var feasts := 0
	for i in 120:
		sim.step()
		feasts += sim.events.filter(func(e): return e[0] == "feast").size()
	check(feasts == 1 and sim.bananas[0] > 0 and sim.bananas[1] > 0, "the last banana pays the feast and new ones hang there (%d)" % feasts)


## The gliding target (LE CANARD): it stays on its way and never stops for long, throws a ball back and counts
## it once, and so many hits pay one bonus; with nobody playing, a ball dropped on it anywhere comes down.
func _duck_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var hits := 0
	var pays := 0
	var back := true
	for k in Sim.DUCKS:
		sim._cool.clear()
		b.state = "play"
		b.layer = 0
		b.p = sim.duck_p - Vector2(0, Sim.DUCK_R + Table.BALL_R + 0.3)
		b.v = Vector2(0, 200.0)
		for i in 12:
			sim.step()
			hits += sim.events.filter(func(e): return e[0] == "duck").size()
			pays += sim.events.filter(func(e): return e[0] == "ducks").size()
		back = back and b.v.y < 0.0
	check(hits == Sim.DUCKS and pays == 1 and back, "the gliding target counts each hit once and throws the ball back (%d hits, %d bonus)" % [hits, pays])
	var still := 0.0
	var worst := 0.0
	var on_way := true
	for i in int(60 * float(spec.duck.period)):
		sim.step()
		on_way = on_way and Geometry2D.get_closest_point_to_segment(sim.duck_p, Board.v2(spec.duck.a), Board.v2(spec.duck.b)).distance_to(sim.duck_p) < 0.01
		still = still + 1.0 / 60.0 if sim.duck_v.length() < 2.0 else 0.0
		worst = maxf(worst, still)
	check(on_way and worst < 1.0, "the gliding target keeps to its way and never stops (%.1f s at most)" % worst)
	var stuck := 0
	for k in 16:
		var one := Sim.new(k + 1, spec)
		one.start_game()
		one.ball_save = 0.0
		for i in int(k * 60 * float(spec.duck.period) / 16.0):
			one._glide(1.0 / 60.0)
		var c: Sim.Ball = one.balls[0]
		c.p = one.duck_p + Vector2(0, Sim.DUCK_R + Table.BALL_R + 0.1)
		c.v = Vector2.ZERO
		var i := 0
		while i < 60 * 20 and c in one.balls and c.state == "play" and c.p.y > 20.0:
			one.step()
			i += 1
		stuck += int(i >= 60 * 20)
	check(stuck == 0, "a ball dropped on the gliding target always comes down (%d of 16 did not)" % stuck)


## The captive ball (LE COSTAUD): a soft hit climbs to a mark, a hard one rings the bell, harder is never
## lower, it always comes back to rest, and the ball that hit it never ends up behind it.
func _captive_rules(spec: Dictionary) -> void:
	var got := []
	var back := true
	var out := true
	for v in [20.0, 90.0, 130.0, 170.0, 210.0, 320.0]:
		var sim := Sim.new(1, spec)
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		b.p = sim.cap_a - sim.cap_dir * (Table.BALL_R * 2.0 + 0.1)
		b.v = sim.cap_dir * v
		var best := 0
		for k in 180:
			sim.step()
			for e in sim.events:
				if e[0] == "captive":
					best = maxi(best, e[1])
				elif e[0] == "bell":
					best = Sim.CAP_MARKS + 1
			# only a ball in play in the lane can be behind it: LE TRAIN's hole stores one in its tube higher up the table
			var inside: bool = b.state == "play" and absf((b.p - sim.cap_a).cross(sim.cap_dir)) < Table.BALL_R * 2.0
			out = out and (not inside or (b.p - sim.cap_a).dot(sim.cap_dir) < sim.cap_s)
		got.append(best)
		back = back and sim.cap_s == 0.0
	var rising := range(1, got.size()).all(func(i): return got[i] >= got[i - 1])
	check(got[0] == 0 and got[-1] == Sim.CAP_MARKS + 1 and rising and got.any(func(x): return x in [1, 2, 3, 4, 5]), "the harder the hit, the higher the captive ball climbs %s" % [got])
	check(back and out, "the captive ball comes back down, and no ball gets behind it")


## Bowling pins (LE BOWLING): a hit lights a pin once, the last one makes a strike and clears them all.
func _pin_rules(spec: Dictionary) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	var lit := []
	var strikes := 0
	var before := 0
	for i in spec.pins.size():
		b.state = "play"
		b.layer = 0
		b.p = Board.v2(spec.pins[i]) - Vector2(0, Table.PIN_R + Table.BALL_R + 0.1)
		b.v = Vector2(0, 120.0)
		before = sim.score
		for k in 4:
			sim.step()
			strikes += sim.events.filter(func(e): return e[0] == "strike").size()
		b.p = Vector2(24, 40)
		b.v = Vector2.ZERO
		lit.append(sim.pins.count(true))
	check(lit == range(1, spec.pins.size()) + [0], "every pin lights when it is hit, the last one clears them %s" % [lit])
	check(strikes == 1 and sim.score - before >= Sim.SCORES.strike, "all the pins are one strike (%d, %d points)" % [strikes, sim.score - before])


## A second table above the arch (LE LAGON): a ramp carries the ball up, everything counts double there, and a ball lost
## up there only falls back onto the big table. The balls in play are always all on one of the two, for the camera.
func _surface_rules(spec: Dictionary, played: Array) -> void:
	var sim := Sim.new(1, spec)
	sim.start_game()
	var b: Sim.Ball = sim.balls[0]
	for ri in spec.ramps.size():
		_on_ramp_up(sim, b, ri)
		var n := 0
		while not b.above and n < 600:
			sim.step()
			n += 1
		check(b.above and sim.on_top(), "ramp %d brings the ball onto the second table (%.1f s)" % [ri + 1, n / 60.0])
	var was := sim.score
	sim.add_score(1000)
	check(sim.score - was == 2000, "up there everything counts double")
	# with the flippers at rest it falls through the gap, back into play below
	var fell := false
	for i in 1800:
		sim.step()
		if sim.events.any(func(e): return e[0] == "plunge_down"):
			fell = true
			break
	var alive: bool = b.state == "play" and not sim.on_top() and sim.ball_no == 1
	check(fell and alive, "a ball lost up there falls back onto the big table, still in play")
	for i in 30:
		sim.step()
	check(b.p.y < Table.L, "and through the gate in the arch")
	was = sim.score
	sim.add_score(1000)
	check(sim.score - was == 1000, "down there everything counts once")
	# two balls: the first one up waits for the other, and so does the first one down
	sim = Sim.new(1, spec)
	sim.start_game()
	b = sim.balls[0]
	var c := Sim.Ball.new()
	c.id = 99
	sim.balls.append(c)
	c.state = "play"
	_on_ramp_up(sim, b, 0)
	for i in 300:
		c.p = Vector2(24, 40)
		c.v = Vector2.ZERO
		sim.step()
	check(b.state == "wait" and not sim.on_top(), "the first ball up waits at the ramp's end for the other one")
	_on_ramp_up(sim, c, 1)
	for i in 300:
		sim.step()
		if b.above and c.above:
			break
	check(b.above and c.above, "both are let onto the second table once the other has come")
	b.p = Vector2(sim.table.up_c.x, sim.table.up_exit + 1.0)
	b.v = Vector2(0, -30)
	for i in 60:
		c.p = sim.table.up_c
		c.v = Vector2.ZERO
		sim.step()
	check(b.state == "wait" and sim.on_top(), "the first ball down waits in the gap for the other one")
	c.p = Vector2(sim.table.up_c.x, sim.table.up_exit + 1.0)
	c.v = Vector2(0, -30)
	for i in 120:
		sim.step()
	check(b.state == "play" and c.state == "play" and not sim.on_top(), "both fall back into play together")
	# backstops: bumpers up there can't throw a ball out over the top, and one sent up a side lane comes in over them
	var gates: Array = spec.get("gates", []).filter(func(q): return float(q.a[1]) > sim.table.up_c.y)
	check(gates.size() == 2, "a backstop on each side above the bumpers of the second table (%d)" % gates.size())
	if gates.size() == 2:
		var xs := [minf(gates[0].a[0], gates[1].a[0]), maxf(gates[0].a[0], gates[1].a[0])]
		var y0 := float(gates[0].a[1])
		var out := 0
		for k in 60:
			sim = Sim.new(k, spec)
			sim.start_game()
			b = sim.balls[0]
			b.state = "play"
			b.above = true
			b.p = Vector2(sim.table.up_c.x, y0 - 1.0)
			b.v = Vector2.from_angle(PI * (k + 0.5) / 60.0) * (80.0 + 40.0 * (k % 5))
			for i in 90:
				sim.step()
				if b.p.y > y0 and (b.p.x < xs[0] - 3.0 or b.p.x > xs[1] + 3.0):
					out += 1
					break
				if b.p.y < y0 - 1.5:
					break
		check(out == 0, "no ball flies out over the backstops (%d of 60)" % out)
		var lane := (spec.sensors.filter(func(q): return q.kind == "orbit" and float(q.a[1]) > Table.L) as Array)
		var came := 0
		for k in 20:
			sim = Sim.new(k, spec)
			sim.start_game()
			b = sim.balls[0]
			b.state = "play"
			b.above = true
			b.p = (Board.v2(lane[k % 2].a) + Board.v2(lane[k % 2].b)) * 0.5
			b.v = Vector2(0, 150.0 + 6.0 * k)
			for i in 300:
				sim.step()
				if b.p.y < y0 - 1.0 and b.p.x > xs[0] and b.p.x < xs[1]:
					came += 1
					break
		check(came == 20, "a ball sent up a side lane stops at the far backstop and drops onto the bumpers (%d of 20)" % came)
	# the palm: every hit shakes a coconut off, the last one pays, then they grow back
	if spec.has("palm"):
		sim = Sim.new(1, spec)
		sim.start_game()
		b = sim.balls[0]
		b.state = "play"
		b.above = true
		var left := []
		var paid := 0
		for k in int(spec.palm.nuts):
			b.p = Board.v2(spec.palm.c) - Vector2(0, spec.palm.r + Table.BALL_R + 0.5)
			b.v = Vector2(0, 80)
			for i in 20:
				sim.step()
				paid += sim.events.filter(func(e): return e[0] == "nuts").size()
			left.append(sim.nuts)
		check(left == range(int(spec.palm.nuts) - 1, -1, -1) and paid == 1, "the palm drops its coconuts one a hit %s, and pays for the last" % [left])
		for i in int(Sim.NUT_BACK * 60) + 5:
			b.p = sim.table.up_c + Vector2(0, 12)
			b.v = Vector2.ZERO
			sim.step()
		check(sim.nuts == int(spec.palm.nuts), "and they grow back")
	# never balls in play on both tables: the camera shows one
	var split := 0
	for g in 4:
		sim = Sim.new(500 + g, played[g % played.size()])
		var bot := Bot.new(500 + g)
		sim.step({"start": true})
		for i in int(6.0 * 60.0 * Sim.HZ):
			sim.step(bot.input(sim))
			if sim._below() and sim.balls.any(func(q): return sim._is_up(q)):
				split += 1
			if sim.state == "over":
				break
	check(split == 0, "balls are never in play on both tables at once (%d frames)" % split)


func _on_ramp_up(sim: Sim, b: Sim.Ball, ri: int) -> void:
	var r: Table.Ramp = sim.table.ramps[ri]
	b.state = "play"
	b.above = false
	b.layer = 0
	b.z = 0.0
	var m := Vector2(r.pts[0].x, r.pts[0].y)
	var dir := (Vector2(r.pts[2].x, r.pts[2].y) - m).normalized()
	b.p = m - dir * 4.0
	b.v = dir * 240.0


## The small loop (VÉLODROME): up one end and out of the other is a lap, either way round; a ball
## dropping in through the roof is not one; laps in a row are worth more.
func _lap_rules(spec: Dictionary) -> void:
	var ends: Array = spec.small_loop
	var laps := []
	for from in [0, 1]:
		laps.append(_lap(Sim.new(1, spec), ends[from], 260.0))
	check(laps == [1, 1], "the small loop counts a lap from either end %s" % [laps])
	var sim := Sim.new(1, spec)
	var pay := []
	for from in [0, 1, 0]:
		var before := sim.score
		_lap(sim, ends[from], 260.0)
		pay.append(sim.score - before)
	check(pay[0] < pay[1] and pay[1] < pay[2], "laps in a row are worth more %s" % [pay])
	# down through the roof: out of one end, no lap
	var drop := Sim.new(1, spec)
	drop.start_game()
	var roof := (Board.v2(ends[0][0]) + Board.v2(ends[1][1])) / 2.0 + Vector2(0, 14.0)
	check(_run_lap(drop, roof, Vector2(12.0, -60.0)) == 0, "a ball dropping through the roof is not a lap")


## Send the ball up one end of the small loop; how many laps that counts.
func _lap(sim: Sim, end: Array, speed: float) -> int:
	if sim.balls.is_empty():
		sim.start_game()
	return _run_lap(sim, (Board.v2(end[0]) + Board.v2(end[1])) / 2.0 - Vector2(0, 5.0), Vector2(0, speed))


func _run_lap(sim: Sim, p: Vector2, v: Vector2) -> int:
	var b: Sim.Ball = sim.balls[0]
	b.state = "play"
	b.layer = 0
	b.z = 0.0
	b.p = p
	b.v = v
	var n := 0
	for k in 90:
		sim.step({})
		for e in sim.events:
			if e[0] == "loop":
				n += 1
		if b.p.y < p.y - 6.0 and k > 10:
			break
	return n


## Board 3's block (Guillaume, 2026-12-16): a ball off the ramp's end goes out on one of its rails,
## not always the same one, and each rail sets it down in its inlane.
func _branch_rules(spec: Dictionary, ri: int) -> void:
	var landed := {}
	for k in 24:
		var sim := Sim.new(100 + k, spec)
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		var r: Table.Ramp = sim.table.ramps[ri]
		var n := r.pts.size()
		var p := r.pts[n - 6]
		b.state = "play"
		b.layer = ri + 1
		b.ramp_i = n - 6
		b.ramp_d = r.cum[n - 6]
		b.p = Vector2(p.x, p.y)
		b.z = p.z
		b.v = Vector2(r.pts[n - 1].x - p.x, r.pts[n - 1].y - p.y).normalized() * 120.0
		var rail := -1
		for s in 60 * 8:
			sim.step({})
			if b.layer > 0 and b.layer != ri + 1:
				rail = b.layer - 1
			if b.layer == 0:
				break
		if rail >= 0 and b.layer == 0 and b.p.y < 40.0:
			landed[rail] = landed.get(rail, 0) + 1
	check(landed.size() == spec.ramps[ri].branch.size(), "the block's switch uses every rail %s" % [landed])
