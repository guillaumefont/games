extends SceneTree
## Headless test of the simulation:
##   godot --headless --path . --script tests/sim_test.gd
## Track geometry, bridges, the handling (tap, hold, slide), drafting and dirt. Driving the tracks
## is checked by tests/drift_test.gd (the drifting keyboard driver, a thumb, drift races).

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
	real_physics()
	clean_physics()
	draft_and_dirt()
	bridges()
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
	var race := Sim.make_race(t, {"rivals": 1})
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
	# traction caps the launch (Guillaume, 2026-12-20, liked the realistic model's slower pull, 4.9 s)
	check(t100[0] > 4.0 and t100[0] < 6.0, "0-100 km/h with no input: %.2f s" % t100[0])
	check(c.s * 3.6 > 125.0, "top speed %.0f km/h" % (c.s * 3.6))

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
		c.in_steer = 0.15
		small[0] = maxf(small[0], absf(c.body_slip)))
	var d := Sim.Car.new()
	run(d, t, 6.0)
	d.in_analog = true
	var deep := [0.0]
	run(d, t, 1.0, func(_tt):
		d.in_steer = -1.0
		deep[0] = maxf(deep[0], absf(d.body_slip)))
	check(small[0] < 0.12 and deep[0] > 0.35, "slide: small %.1f deg, deep %.0f deg" % [rad_to_deg(small[0]), rad_to_deg(deep[0])])
	# one curve both ways (Guillaume, 2026-12-20: "You're in drift mode, it's hard to get out of it,
	# and when you're in not drift mode, it's hard to get into it"): a wheel held still gives the
	# same slide whether the car was driving straight or drifting hard just before
	for w in [0.15, 0.25, 0.3, 0.5]:
		var got := []
		for from_drift in [false, true]:
			var e := Sim.Car.new()
			run(e, t, 6.0)
			e.in_analog = true
			run(e, t, 2.5, func(tt):
				e.in_steer = 0.85 if from_drift and tt < 1.0 else w
				e.s = maxf(e.s, 24.0))
			got.append(rad_to_deg(absf(e.body_slip)))
		check(absf(got[0] - got[1]) < 3.0, "wheel %.2f held: %.0f deg from straight, %.0f deg after a drift" % [w, got[0], got[1]])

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
	# the wheel holds the slide angle: a held drift turns the car round the bend, not into a spin
	check(st[1] > 1.2 and st[0] < 0.9, "a held drift turns the car %.0f deg in 1.6 s at a held %.0f deg of slide" % [rad_to_deg(st[1]), rad_to_deg(st[0])])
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
	var race := Sim.make_race(t, {"rivals": 0, "laps": 99, "player_slot": 0})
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
	check(on_line > 0.99 and off_line < on_line - 0.03 and dirty < off_line, "grip: racing line %.2f, off line %.2f, dirt %.2f" % [on_line, off_line, dirty])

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


## Realistic physics (Settings > Physics, Sim._step_real): it drives like a car, a held wheel holds a
## slide angle, and the thumb drifter gets round every drift track without living off the road.
func real_physics() -> void:
	var t := open_ground()
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.physics = "real"
	tun.real = {"foot_hot": 10.0}  # open ground over a real track: don't brake for its bends here
	var c := Sim.Car.new()
	c.is_player = true
	var t100 := 0.0
	for k in int(12.0 / Sim.PHYS_DT):
		Sim.step_car(c, Sim.PHYS_DT, tun, t)
		if t100 == 0.0 and c.s > 27.78:
			t100 = k * Sim.PHYS_DT
	check(t100 > 3.0 and t100 < 8.0 and c.s * 3.6 > 125.0, "realistic: 0-100 km/h in %.1f s, %.0f km/h after 12 s" % [t100, c.s * 3.6])
	tun.erase("real")
	tun.erase("_real")
	var angles := []
	for w in [0.2, 0.5, 0.8]:
		c = Sim.Car.new()
		c.is_player = true
		c.s = 25.0; c.vx = 25.0
		c.in_analog = true
		c.in_steer = w
		var ok := true
		var lo := 99.0
		var hi := 0.0
		for k in int(5.0 / Sim.PHYS_DT):
			Sim.step_car(c, Sim.PHYS_DT, tun, t)
			ok = ok and is_finite(c.x) and is_finite(c.r)
			if k * Sim.PHYS_DT > 2.0:
				lo = minf(lo, rad_to_deg(absf(c.body_slip)))
				hi = maxf(hi, rad_to_deg(absf(c.body_slip)))
		check(ok, "realistic: stays finite at wheel %.1f" % w)
		angles.append(rad_to_deg(absf(c.body_slip)))
		# Guillaume, 2026-12-20: "Difficult to sustain a drift, it wobbles"
		if w > 0.3:
			check(hi - lo < 10.0, "realistic: a held wheel %.1f holds the angle steady (%.0f..%.0f deg)" % [w, lo, hi])
	# the wheel draws the curve (Guillaume, 2026-12-20: "bring up the assistance. So it's usable"; "freedom
	# to draw a curve"): a held wheel gives a steady curve, tighter the more it is turned
	var radii := []
	# (0.8 at most: past it the wheel is the hairpin help, a pivot, not a curve to hold)
	for w in [0.3, 0.6, 0.8]:
		c = Sim.Car.new()
		c.is_player = true
		c.s = 25.0; c.vx = 25.0
		c.in_analog = true
		c.in_steer = w
		var dtun: Dictionary = tun.duplicate()
		dtun.real_draw = 1.0
		var ks := []
		for k in int(6.0 / Sim.PHYS_DT):
			var va0 := c.va
			Sim.step_car(c, Sim.PHYS_DT, dtun, t)
			if k * Sim.PHYS_DT > 3.0:
				ks.append(absf(Sim.wrap_angle(c.va - va0)) / maxf(0.01, c.s * Sim.PHYS_DT))
		ks.sort()
		radii.append([1.0 / ks[ks.size() / 2], ks[ks.size() / 10] / ks[ks.size() * 9 / 10]])
	check(radii[0][0] > radii[1][0] and radii[1][0] > radii[2][0] and radii[2][1] > 0.6 and radii[1][1] > 0.6, "realistic, wheel draws the curve: held 0.3/0.6/0.8 -> radius %.0f/%.0f/%.0f m (steady %.2f/%.2f/%.2f)" % [radii[0][0], radii[1][0], radii[2][0], radii[0][1], radii[1][1], radii[2][1]])
	check(angles[0] < 6.0 and angles[1] > 12.0 and angles[2] > angles[1] and angles[2] < 60.0, "realistic: a held wheel holds a slide angle (0.2/0.5/0.8 -> %.0f/%.0f/%.0f deg)" % angles)
	var off := 0.0
	var laps := 0
	for id in ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]:
		var r := ThumbDrift.drive(Tracks.by_id(id), {"physics": "real"}, {"line": 2.0, "mid": 1.0, "base": 0.6, "angle_k": 2.5, "look_s": 0.9}, 1, 1)
		off += r.get("edge_s", 0.0)
		laps += 1 if r.time < 150.0 else 0
	# (90 s: since 2026-12-20 your car no longer brakes for bends by itself, Guillaume: "the auto pilot is
	# doing the most. The car brakes itself". This thumb never brakes, so it arrives hot; with the
	# self-braking it was under 40 s)
	# (120 s, 2026-12-20: the handbrake kick for re-entering drifts; this run is chaotic, a change in
	# the 4th decimal moved it between 77 and 109 s, so only a big jump means something)
	check(laps == 5 and off < 120.0, "realistic: the thumb gets round all 5 tracks (%d) with %.0f s off the road in all" % [laps, off])


## Skidit clean (Sim._step_clean; Guillaume, 2026-12-20: "go for rebuild"): stays finite, a held
## wheel gives one angle whichever way it came, more wheel draws a tighter arc, and a car at full
## lock picks its speed up again instead of crawling round sideways.
func clean_physics() -> void:
	var t := open_ground()
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.physics = "clean"
	var radii := []
	for w in [0.3, 0.5, 0.7, 0.9]:
		var got := []
		for from_drift in [false, true]:
			var c := Sim.Car.new()
			for k in int(6.0 / Sim.PHYS_DT):
				Sim.step_car(c, Sim.PHYS_DT, tun, t)
			c.in_analog = true
			var turned := 0.0  # path turn over the last 0.5 s (one frame is noisy: grip varies along the road)
			var n := int(2.0 / Sim.PHYS_DT)
			for k in n:
				c.in_steer = 0.85 if from_drift and k < int(0.8 / Sim.PHYS_DT) else w
				c.s = maxf(c.s, 26.0)  # hold the pace: compare angles and arcs, not speeds
				c.vx = cos(c.va) * c.s
				c.vy = sin(c.va) * c.s
				var va0 := c.va
				Sim.step_car(c, Sim.PHYS_DT, tun, t)
				if k >= n - int(0.5 / Sim.PHYS_DT):
					turned += absf(Sim.wrap_angle(c.va - va0))
			check(is_finite(c.x) and is_finite(c.h), "clean: stays finite at wheel %.1f" % w)
			got.append(rad_to_deg(absf(c.body_slip)))
			if not from_drift:
				radii.append(c.s / maxf(1e-4, turned / 0.5))
		check(absf(got[0] - got[1]) < 3.0, "clean: wheel %.1f held: %.0f deg from straight, %.0f deg after a drift" % [w, got[0], got[1]])
	check(radii[0] > radii[1] and radii[1] > radii[2] and radii[2] > radii[3], "clean: more wheel, tighter arc at the same pace (%s m)" % " > ".join(radii.map(func(r): return "%.0f" % r)))
	var c2 := Sim.Car.new()
	for k in int(6.0 / Sim.PHYS_DT):
		Sim.step_car(c2, Sim.PHYS_DT, tun, t)
	c2.in_analog = true
	var low := 99.0
	for k in int(8.0 / Sim.PHYS_DT):
		c2.in_steer = 1.0
		Sim.step_car(c2, Sim.PHYS_DT, tun, t)
		if k > int(2.0 / Sim.PHYS_DT):
			low = minf(low, c2.s)
	check(low > 9.0, "clean: full lock held for 8 s never bogs under 9 m/s (lowest %.1f)" % low)
