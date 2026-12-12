extends SceneTree
## Headless test of the simulation:
##   godot --headless --path . --script tests/sim_test.gd
## Track geometry, the handling (tap, hold, slide), a "keyboard human" who must lap
## cleanly near the AI's pace on every track, and full AI races.

var fails := 0

const FIGURE_EIGHT := {
	"id": "eight", "name": "Figure Eight", "laps": 3, "width": 13.0, "runoff": 5.0, "theme": "harbour",
	"points": [[-40, -40], [80, 80], [150, 125], [215, 110], [240, 55], [225, -5], [175, -40], [110, -55], [70, -20], [0, 40], [-70, 100], [-140, 125], [-210, 105], [-240, 50], [-225, -10], [-170, -50], [-110, -80]],
}


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	seed(12345)
	for base in Tracks.ALL:
		for def in [base, Tracks.reversed(base)]:
			geometry(def)
	handling()
	draft_and_dirt()
	bridges()
	for base in Tracks.ALL:
		for def in [base, Tracks.reversed(base)]:
			races(def)
	# Muscle cars (big power, little grip, Guillaume: "quick from the start but should handle like
	# shit") are measured on their own cup's wide circuits; they're a handful on the tight ones.
	for id in Cups.ALL.filter(func(c): return c.get("class", "") == "muscle")[0].tracks:
		races(Tracks.by_id(id), "muscle")
	print("\n%s" % ("all checks passed" if fails == 0 else "%d check(s) failed" % fails))
	quit(1 if fails > 0 else 0)


func geometry(def: Dictionary) -> void:
	var t := Sim.build_track(def)
	var kmax := 0.0
	for i in t.n:
		kmax = maxf(kmax, absf(t.curv[i]))
	var closest := INF
	var skip := roundi(120.0 / t.ds)
	# where the road crosses itself on a bridge, the two levels may meet (and their approaches)
	var near_bridge := PackedByteArray()
	near_bridge.resize(t.n)
	var reach := roundi((t.wall * 2.0 + 10.0) / t.ds)
	for i in t.n:
		if t.over[i] == 1:
			for k in range(-reach, reach + 1):
				near_bridge[(i + k + t.n) % t.n] = 1
	for c in t.crossings:
		for k in range(-reach * 2, reach * 2 + 1):
			near_bridge[(int(c[0]) + k + t.n) % t.n] = 1
	for i in range(0, t.n, 2):
		for j in range(0, t.n, 2):
			var di := mini(absi(i - j), t.n - absi(i - j))
			if di >= skip and not (near_bridge[i] == 1 and near_bridge[j] == 1):
				closest = minf(closest, Vector2(t.x[i], t.y[i]).distance_to(Vector2(t.x[j], t.y[j])))
	check(t.length > 900 and t.length < 2600 and 1.0 / kmax > 9.0 and closest > 2.0 * t.wall + 4.0,
		"%s: %d m, tightest radius %.1f m, stretches %.0f m apart (walls need %.0f), %d bridge(s)" % [def.name, t.length, 1.0 / kmax, closest, 2.0 * t.wall + 4.0, t.crossings.size()])


## Where the road crosses itself, a car on the bridge and one passing under don't touch.
func bridges() -> void:
	# the old Figure Eight (removed from the game with the other racing circuits on 2026-12-12): the
	# drift tracks don't cross themselves, but the bridge code stays
	var t := Sim.build_track(FIGURE_EIGHT)
	var race := Sim.make_race(t, {"rivals": 1, "mode": "race"})
	var a := race.cars[0]
	var b := race.cars[1]
	var c: Array = t.crossings[0]
	for pair in [[a, int(c[0])], [b, int(c[1])]]:
		var car: Sim.Car = pair[0]
		car.idx = pair[1]
		Sim.reset_car(t, car)
		car.x = t.x[car.idx]
		car.y = t.y[car.idx]
	race.time = 1.0
	var ax := a.x
	Sim.step_race(race, 1.0 / 60.0)
	check(a.level == 0 and b.level == 1, "figure eight: one car under the bridge, one on it (levels %d, %d)" % [a.level, b.level])
	check(absf(a.x - ax) < 0.5, "the cars at the crossing pass through each other's level (moved %.2f m)" % absf(a.x - ax))


func open_ground() -> Sim.Track:
	var t := Sim.build_track(Tracks.ALL[0])
	t.half = 1e9
	t.wall = 1e9
	return t


func run(c: Sim.Car, t: Sim.Track, secs: float, fn := Callable()) -> void:
	var tun := Sim.TUNING
	for k in int(secs / Sim.PHYS_DT):
		if fn.is_valid():
			fn.call(k * Sim.PHYS_DT)
		Sim.step_car(c, Sim.PHYS_DT, tun, t)


func handling() -> void:
	var t := open_ground()
	var c := Sim.Car.new()
	var t100 := [0.0]
	run(c, t, 8.0, func(tt): if t100[0] == 0.0 and c.s >= 100.0 / 3.6: t100[0] = tt)
	check(t100[0] > 1.5 and t100[0] < 4.5, "0-100 km/h with no input: %.2f s" % t100[0])
	check(c.s * 3.6 > 135.0, "top speed %.0f km/h" % (c.s * 3.6))

	# a tap is a correction, not a slide
	c = Sim.Car.new()
	run(c, t, 6.0)
	var m := [0.0]
	run(c, t, 1.0, func(tt):
		c.in_steer = 1.0 if tt < 0.12 else 0.0
		m[0] = maxf(m[0], absf(c.body_slip)))
	check(m[0] < 0.15, "short tap: slip %.1f deg" % rad_to_deg(m[0]))

	# the touch slide is analog: a small slide grips, a deep slide drifts
	c = Sim.Car.new()
	run(c, t, 6.0)
	c.in_analog = true
	var small := [0.0]
	run(c, t, 1.0, func(_tt):
		c.in_steer = 0.3
		small[0] = maxf(small[0], absf(c.body_slip)))
	var d := Sim.Car.new()
	run(d, t, 6.0)
	d.in_analog = true
	var deep := [0.0]
	run(d, t, 1.0, func(_tt):
		d.in_steer = -1.0
		deep[0] = maxf(deep[0], absf(d.body_slip)))
	check(small[0] < 0.12 and deep[0] > 0.35, "slide: small %.1f deg, deep %.0f deg" % [rad_to_deg(small[0]), rad_to_deg(deep[0])])

	# holding drifts
	c = Sim.Car.new()
	run(c, t, 6.0)
	var v0 := c.s
	var st := [0.0, 0.0]  # max slip, turned
	run(c, t, 1.6, func(_tt):
		c.in_steer = 1.0
		st[0] = maxf(st[0], absf(c.body_slip))
		st[1] += c.r * Sim.PHYS_DT)
	check(st[0] > 0.35, "holding a turn drifts: slip %.0f deg" % rad_to_deg(st[0]))
	check(st[1] > 1.6, "a held drift swings the nose %.0f deg in 1.6 s" % rad_to_deg(st[1]))
	check(c.s < v0 * 0.85 and c.s > v0 * 0.4, "a drift scrubs speed (it is your brake): %.0f of %.0f km/h" % [c.s * 3.6, v0 * 3.6])
	# letting go after a drift fires no boost (Guillaume had it removed, 2026-12-06): the car
	# only gathers speed back at its normal rate
	c.in_steer = 0.0
	var v_rel := c.s
	run(c, t, 1.0)
	check(c.s < v_rel + 6.0, "no boost after a drift: %.0f -> %.0f km/h in 1 s" % [v_rel * 3.6, c.s * 3.6])


func draft_and_dirt() -> void:
	# two cars on the start straight of Drift Park, one 12 m behind the other
	var t := Sim.build_track(Tracks.by_id("driftpark"))
	var race := Sim.make_race(t, {"rivals": 0, "mode": "trial", "laps": 99, "player_slot": 0})
	var lead := race.cars[0]
	var chase := Sim.Car.new()
	race.cars.append(chase)
	var i0 := 4
	for c in [lead, chase]:
		var i := i0 if c == lead else (i0 - 6 + t.n) % t.n
		c.x = t.x[i]; c.y = t.y[i]; c.h = t.heading(i); c.va = c.h; c.idx = i
		c.s = 30.0; c.vx = cos(c.h) * 30.0; c.vy = sin(c.h) * 30.0
	race.time = 0.0
	var gap0 := Vector2(lead.x - chase.x, lead.y - chase.y).length()
	for k in 60 * 3:
		Sim.step_race(race, 1.0 / 60.0)
	var gap1 := Vector2(lead.x - chase.x, lead.y - chase.y).length()
	check(chase.draft > 0.4 and gap1 < gap0 - 2.0, "drafting: slipstream %.2f, gap %.1f m -> %.1f m in 3 s" % [chase.draft, gap0, gap1])

	# grip: racing line > off line > dirt
	var c := Sim.Car.new()
	var tt := Sim.build_track(Tracks.by_id("driftpark"))
	var probe := func(off: float) -> float:
		c.idx = 40
		var p := tt.pos(40, off)
		c.x = p.x; c.y = p.y; c.h = tt.heading(40); c.va = c.h; c.s = 20.0
		c.vx = cos(c.h) * 20.0; c.vy = sin(c.h) * 20.0
		Sim.step_car(c, Sim.PHYS_DT, Sim.TUNING, tt)
		return c.grip
	var on_line: float = probe.call(tt.line_d[40])
	var off_line: float = probe.call(tt.line_d[40] + (6.0 if tt.line_d[40] < 0 else -6.0))
	for k in 5:
		tt.add_dirt(40, tt.line_d[40], 1.0)
	var dirty: float = probe.call(tt.line_d[40])
	check(on_line > 0.99 and off_line < on_line - 0.05 and dirty < off_line, "grip: racing line %.2f, off line %.2f, dirt %.2f" % [on_line, off_line, dirty])

	# running wide onto the grass and back drags dirt onto the road
	var car := Sim.Car.new()
	var d0 := 0.0
	for v in tt.dirt:
		d0 += v
	var i1 := 100
	var p1 := tt.pos(i1, tt.half + 4.0)
	car.x = p1.x; car.y = p1.y; car.idx = i1; car.h = tt.heading(i1) - 0.5; car.va = car.h
	car.s = 25.0; car.vx = cos(car.va) * 25.0; car.vy = sin(car.va) * 25.0
	for k in 240:
		Sim.step_car(car, Sim.PHYS_DT, Sim.TUNING, tt)
	var d1 := 0.0
	for v in tt.dirt:
		d1 += v
	check(d1 > d0 + 1.0, "rejoining from the grass drags dirt onto the road (%.1f -> %.1f)" % [d0, d1])


## A "human" on a keyboard: only left / right / nothing, decided every 1/12 s with a 0.15 s
## reaction delay. Simple rule: steer toward the road ahead.
func human_laps(t: Sim.Track, laps := 3, cls := "") -> Dictionary:
	var o := {"rivals": 0, "mode": "trial", "laps": 99, "player_slot": 0}
	if cls != "":
		o.car_class = cls
	var race := Sim.make_race(t, o)
	var p := race.cars[0]
	var queue := []
	var hits := 0
	var decide := 0.0
	var key := 0.0
	var in_wall := false
	while race.time < 400.0 and p.lap_times.size() < laps:
		if race.time >= decide:
			decide = race.time + 1.0 / 12.0
			var k := (p.idx + roundi((8.0 + p.s * 0.45) / t.ds)) % t.n
			var ang := Sim.wrap_angle(atan2(t.ly[k] - p.y, t.lx[k] - p.x) - p.h)
			var want := signf(ang) if absf(ang) > 0.07 else 0.0
			# a player who has learnt the track: too fast for the corner ahead, throw it sideways
			var corner := Sim.corner_ahead(t, p.idx, p.s)
			if corner[0] != 0.0 and p.s > corner[1] + 2.0:
				want = corner[0]
			queue.append([race.time + 0.15, want])
		while not queue.is_empty() and queue[0][0] <= race.time:
			key = queue.pop_front()[1]
		p.in_steer = key
		Sim.step_race(race, 1.0 / 60.0)
		if p.hit > 0.2 and not in_wall:
			hits += 1
		in_wall = p.hit > 0.05
		p.hit = 0.0
	return {"laps": p.lap_times, "hits": hits}


func races(def: Dictionary, cls := "") -> void:
	var t := Sim.build_track(def)
	var human := human_laps(t, 3, cls)
	var o := {"no_player": true, "rivals": 5}
	if cls != "":
		o.car_class = cls
		def = def.duplicate()
		def.name += " (%s)" % cls
	var race := Sim.make_race(t, o)
	while race.time < 400.0 and race.finish_order.size() < race.cars.size():
		Sim.step_race(race, 1.0 / 60.0)
	var ai_best := INF
	for c in race.cars:
		for l in c.lap_times:
			ai_best = minf(ai_best, l)
	var h_best := INF
	for l in human.laps:
		h_best = minf(h_best, l)
	check(race.finish_order.size() == race.cars.size(), "%s: %d/%d AI cars finished" % [def.name, race.finish_order.size(), race.cars.size()])
	check(human.laps.size() == 3 and human.hits <= 4 and h_best < ai_best * 1.15,
		"%s: keyboard driver %s s, %d wall hits; best %.2f vs AI %.2f" % [def.name, ", ".join(human.laps.map(func(l): return "%.1f" % l)), human.hits, h_best, ai_best])
