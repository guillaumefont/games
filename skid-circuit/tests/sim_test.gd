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
	clean_physics()
	draft_and_dirt()
	bridges()
	crossings()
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
	# the old Figure Eight (removed from the game with the other racing circuits on 2026-12-12)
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


## The circuits that cross themselves (Guillaume, 2026-12-23): a bridge on tarmac, a jump on dirt.
## A car at pace flies over the lower road and lands past it, a slow one drives over the deck, nobody
## leaves the ground on a bridge, and in the air the wheel turns the nose but not the path.
func crossings() -> void:
	for id: String in ["harbourhook", "pinering", "mesa", "harbourhook-dirt", "pinering-dirt", "mesa-dirt", "quarrysweep"]:
		for way: String in ["", "-r"]:
			var t := Sim.build_track(Tracks.by_id(id + way))
			var dirt := Sim.ground_of(t.def) == "gravel"
			check(t.crossings.size() == 1 and t.jumps == dirt, "%s crosses itself once, by a %s" % [id + way, "jump" if t.jumps else "bridge"])
			var lo: int = t.crossings[0][0]
			var up: int = t.crossings[0][1]
			check(t.hgt[lo] == 0.0 and t.hgt[up] >= 3.4 and t.over[0] == 0 and mini(lo, t.n - lo) < mini(up, t.n - up),
				"%s: the start straight's side passes under, %.1f m below" % [id + way, t.hgt[up]])
			# no judged bend's post on the raised road
			check(Drift.zones(t).all(func(z): return t.over[z.apex] == 0), "%s: no clipping post on the raised road" % (id + way))
			for v: float in [12.0, 30.0]:
				var c := Sim.Car.new()
				c.idx = (up - roundi(70.0 / t.ds) + t.n) % t.n
				c.x = t.x[c.idx]; c.y = t.y[c.idx]; c.h = t.heading(c.idx); c.va = c.h
				var flight := 0.0
				var landed := -INF
				var dist := -70.0
				var over_clear := INF  # its height right over the road below
				while dist < 70.0:
					c.s = v
					c.vx = cos(c.va) * v; c.vy = sin(c.va) * v
					Sim.step_car(c, Sim.PHYS_DT, Sim.TUNING, t)
					dist += v * Sim.PHYS_DT
					if c.air:
						flight = maxf(flight, c.air_t)
						landed = dist
					if absf(dist) < 1.0:
						over_clear = minf(over_clear, c.z)
				check(over_clear >= t.hgt[up] - 0.05 and c.z < 0.01 and not c.air, "%s at %.0f m/s: over the crossing at %.1f m and back down" % [id + way, v, over_clear])
				if not dirt:
					check(flight == 0.0, "%s at %.0f m/s: stays on the bridge" % [id + way, v])
				elif v > 20.0:
					check(flight > 0.9 and landed > Sim.deck_half(t, 1.0, 0.0) and landed < 50.0, "%s at %.0f m/s: flies %.1f s, down %.0f m past the crossing" % [id + way, v, flight, landed])
	# ice: the start straight's side dips into a tunnel, the other road runs level over its clear
	# roof, where there is far less grip; and only there
	for id: String in ["glacier", "polarring"]:
		for way: String in ["", "-r"]:
			var ti := Sim.build_track(Tracks.by_id(id + way))
			check(ti.crossings.size() == 1 and ti.dips and not ti.jumps, "%s crosses itself once, by a tunnel" % (id + way))
			var lo: int = ti.crossings[0][0]
			var up: int = ti.crossings[0][1]
			check(ti.hgt[lo] < -4.0 and ti.hgt[up] == 0.0 and ti.hgt[0] == 0.0 and mini(lo, ti.n - lo) < mini(up, ti.n - up),
				"%s: the start straight's side dips %.1f m under" % [id + way, -ti.hgt[lo]])
			check(Drift.zones(ti).all(func(z): return ti.glass[z.apex] == 0 and ti.hgt[z.apex] == 0.0), "%s: no clipping post on the clear ice or in the dip" % (id + way))
			# full wheel for half a second, on the clear ice and on the ice before it
			var turned := []
			for from: float in [0.0, 60.0]:
				var ci := Sim.Car.new()
				ci.idx = (up - roundi((from + 8.0) / ti.ds) + ti.n) % ti.n
				ci.x = ti.x[ci.idx]; ci.y = ti.y[ci.idx]; ci.h = ti.heading(ci.idx); ci.va = ci.h
				ci.s = 26.0
				ci.vx = cos(ci.va) * 26.0; ci.vy = sin(ci.va) * 26.0
				ci.in_analog = true
				ci.in_steer = 0.8
				var h0 := ci.va
				for k in 60:
					Sim.step_car(ci, Sim.PHYS_DT, Sim.TUNING, ti)
				turned.append(absf(Sim.wrap_angle(ci.va - h0)))
			check(turned[0] < turned[1] * 0.6, "%s: the clear ice turns the car %.1f deg where the ice before it turns it %.1f" % [id + way, rad_to_deg(turned[0]), rad_to_deg(turned[1])])
	# in the air: the nose follows the wheel, the path does not
	var t := Sim.build_track(Tracks.by_id("mesa-dirt"))
	var c := Sim.Car.new()
	c.idx = t.crossings[0][1]
	c.x = t.x[c.idx]; c.y = t.y[c.idx]; c.h = t.heading(c.idx); c.va = c.h
	c.s = 28.0
	c.vx = cos(c.va) * 28.0; c.vy = sin(c.va) * 28.0
	c.z = t.hgt[c.idx] + 2.0
	c.air = true
	c.in_analog = true
	c.in_steer = 0.8
	var va := c.va
	for k in 36:
		Sim.step_car(c, Sim.PHYS_DT, Sim.TUNING, t)
	check(c.air and absf(Sim.wrap_angle(c.va - va)) < 1e-6 and c.body_slip > 0.15 and absf(c.s - 28.0) < 1e-3, "in the air the wheel sets the angle (%.0f deg in 0.3 s), not the path" % rad_to_deg(c.body_slip))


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
	# thrown in, then it holds (Guillaume, 2026-12-23: "to initiate the drift you need to swing the
	# car hard. Then it holds the drift until the car straightens out"; before, one wheel gave one
	# angle both ways): the same light wheel grips from straight, and keeps a thrown drift going
	for w in [0.2, 0.3, 0.45]:
		var got := []
		for thrown in [false, true]:
			var e := Sim.Car.new()
			run(e, t, 6.0)
			e.in_analog = true
			run(e, t, 4.0, func(tt):
				e.in_steer = 0.85 if thrown and tt < 0.8 else w
				e.s = maxf(e.s, 24.0))
			got.append(rad_to_deg(absf(e.body_slip)))
		check(got[0] < 4.0 and got[1] > 17.0, "wheel %.2f held: grips from straight (%.0f deg), holds a thrown drift (%.0f deg)" % [w, got[0], got[1]])
	# and in the drift the wheel draws the arc: light = wide, more = tighter, at the same pace
	var arcs := []
	for w in [0.2, 0.4, 0.6]:
		var e := Sim.Car.new()
		run(e, t, 6.0)
		e.in_analog = true
		var turned := [0.0, 0.0]
		run(e, t, 3.0, func(tt):
			e.in_steer = 0.85 if tt < 0.8 else w
			e.s = 24.0
			e.vx = cos(e.va) * e.s
			e.vy = sin(e.va) * e.s
			if tt > 2.5:
				turned[0] += absf(Sim.wrap_angle(e.va - turned[1]))
			turned[1] = e.va)
		arcs.append(24.0 * 0.5 / maxf(1e-3, turned[0]))
	check(arcs[0] > arcs[1] * 1.3 and arcs[1] > arcs[2] * 1.2, "in a drift the wheel draws the arc: %.0f / %.0f / %.0f m at wheel 0.2 / 0.4 / 0.6" % arcs)
	# straight again, it stays straight: the same light wheel is a grip turn, no slide comes back
	var f := Sim.Car.new()
	run(f, t, 6.0)
	f.in_analog = true
	run(f, t, 4.0, func(tt): f.in_steer = 0.85 if tt < 0.8 else (0.0 if tt < 2.3 else 0.3))
	check(absf(f.body_slip) < deg_to_rad(4.0), "a drift let go is over: a light wheel then grips (%.0f deg)" % rad_to_deg(absf(f.body_slip)))
	# each class on its own ground: pickups and buggies slide on longer than the ice and rally cars
	# ("Pickups don't slide enough on the ice", "Same for dirt")
	var out := {}
	var def0: Dictionary = t.def
	t.def = def0.duplicate()
	for cls: String in ["ice", "pickup", "rally", "buggy"]:
		var ground := Sim.world_of(cls)
		t.def["surface"] = ground
		var tun: Dictionary = Sim.TUNING.duplicate()
		tun.merge(Sim.CLASSES[cls], true)
		var e := Sim.Car.new()
		e.in_analog = true
		var secs := 0.0
		for k in int(12.0 / Sim.PHYS_DT):
			var tt := k * Sim.PHYS_DT
			e.in_steer = 0.8 if tt > 6.0 and tt < 7.2 else 0.0
			Sim.step_car(e, Sim.PHYS_DT, tun, t)
			if tt >= 7.2 and absf(e.body_slip) > deg_to_rad(6.0):
				secs += Sim.PHYS_DT
		out[cls] = secs
	# out of a drift, the car pulls harder the more it straightens (Guillaume, 2026-12-24: "the car does
	# not accelerate back until perfectly straight ... not realistic"), on every ground
	for cls: String in ["street", "rally", "pickup"]:
		t.def["surface"] = Sim.world_of(cls)
		var tun: Dictionary = Sim.TUNING.duplicate()
		tun.merge(Sim.CLASSES[cls], true)
		var e := Sim.Car.new()
		e.in_analog = true
		var pull := {}  # degrees of slide -> m/s^2, first time through while the wheel is let go
		for k in int(10.0 / Sim.PHYS_DT):
			var tt := k * Sim.PHYS_DT
			e.in_steer = 0.8 if tt > 5.0 and tt < 6.0 else 0.0
			var v0 := e.s
			Sim.step_car(e, Sim.PHYS_DT, tun, t)
			var deg := rad_to_deg(absf(e.body_slip))
			if tt > 6.05:
				for at: int in [30, 20, 10, 3]:
					if deg <= at and not pull.has(at):
						pull[at] = (e.s - v0) / Sim.PHYS_DT
		check(pull.size() == 4 and pull[30] < pull[20] and pull[20] < pull[10] and pull[20] > 0.5 and pull[3] > pull[10] * 0.8,
			"%s: straightening, the pull comes back: %.1f / %.1f / %.1f / %.1f m/s2 at 30 / 20 / 10 / 3 degrees" % [cls, pull.get(30, 0.0), pull.get(20, 0.0), pull.get(10, 0.0), pull.get(3, 0.0)])
	t.def = def0
	check(out.pickup > out.ice * 1.4 and out.buggy > out.rally * 1.4, "let go, a pickup slides on %.1f s (ice car %.1f), a buggy %.1f s (rally car %.1f)" % [out.pickup, out.ice, out.buggy, out.rally])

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
	# a powered drift keeps most of its pace (PR 525), but going sideways still costs some
	check(c.s < v0 * 0.92 and c.s > v0 * 0.4, "a drift scrubs speed (it is your brake): %.0f of %.0f km/h" % [c.s * 3.6, v0 * 3.6])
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
	var h0 := t.heading(i0)
	for c in [lead, chase]:
		# the same heading, the chaser 12 m straight behind (on the centreline the start bends a little)
		var back := 0.0 if c == lead else 12.0
		c.x = t.x[i0] - cos(h0) * back; c.y = t.y[i0] - sin(h0) * back
		c.h = h0; c.va = h0; c.idx = i0 if c == lead else (i0 - 6 + t.n) % t.n
		c.s = 30.0; c.vx = cos(h0) * 30.0; c.vy = sin(h0) * 30.0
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


## The model (Sim.clean_rates): stays finite, a wheel past the slide point gives one slide angle whatever came
## before, more wheel draws a tighter arc, and full lock never bogs the car down.
func clean_physics() -> void:
	var t := open_ground()
	var tun: Dictionary = Sim.TUNING.duplicate()
	var radii := []
	for w in [0.65, 0.75, 0.85, 1.0]:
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
			check(is_finite(c.x) and is_finite(c.h), "stays finite at wheel %.1f" % w)
			got.append(rad_to_deg(absf(c.body_slip)))
			if not from_drift:
				radii.append(c.s / maxf(1e-4, turned / 0.5))
		check(absf(got[0] - got[1]) < 3.0, "wheel %.1f held: %.0f deg from straight, %.0f deg after a drift" % [w, got[0], got[1]])
	check(radii[0] > radii[1] and radii[1] > radii[2] and radii[2] > radii[3], "more wheel, tighter arc at the same pace (%s m)" % " > ".join(radii.map(func(r): return "%.0f" % r)))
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
	check(low > 9.0, "full lock held for 8 s never bogs under 9 m/s (lowest %.1f)" % low)
