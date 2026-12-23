extends SceneTree
## A drift as a thumb lives it (Guillaume, 2026-12-23: "Drift is not yet ok. Did you simulate racing?").
## 1. Thrown, then eased or let go, from race pace: angle, speed and path radius every 0.25 s.
## 2. The test thumb on a circuit: per judged bend, how long after the bend starts the car is sideways,
##    how many separate slides it takes, the share of the bend spent sideways, the angle's swing.
##   godot --headless --path . --script tools/probe/drift_trace.gd -- <class> [track id ...]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var cls: String = a[0]
	var m: int = Sim.CLASS_MODELS[cls][0]
	var pts := []
	for k in 16:
		pts.append([cos(TAU * k / 16.0) * 3000.0, sin(TAU * k / 16.0) * 3000.0])
	var open := Sim.build_track({"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": Sim.world_of(cls)}, 12.0)
	print("== %s: thrown at 0.8 for 0.6 s, then the wheel at...; angle/km/h/radius each 0.25 s" % cls)
	for w in [0.6, 0.4, 0.2, 0.0]:
		var race := Sim.make_race(open, {"rivals": 0, "laps": 9, "player_slot": 0, "car_class": cls, "player_model": m, "player_rating": Garage.rating(m)})
		var c := race.cars[0]
		race.time = 5.0
		c.s = 27.0 if cls in ["street", "muscle"] else 25.0
		c.vx = cos(c.va) * c.s
		c.vy = sin(c.va) * c.s
		c.in_analog = true
		var line := " %.1f:" % w
		var wheel := 0.0
		for i in 180:
			wheel = move_toward(wheel, 0.8 if i < 36 else w, 4.5 / 60.0)
			c.in_steer = wheel
			var va0 := c.va
			Sim.step_race(race, 1.0 / 60.0)
			c.wrong_t = 0.0
			if i % 15 == 14:
				line += " %.0f/%.0f/%s" % [rad_to_deg(absf(c.body_slip)), c.s * 3.6, "%.0f" % minf(999.0, c.s / maxf(1e-3, absf(Sim.wrap_angle(c.va - va0)) * 60.0))]
		print(line)
	for id: String in a.slice(1):
		var t := Sim.build_track(Tracks.by_id(id))
		var rad := []
		for z: Dictionary in Drift.zones(t):
			rad.append("%.0fm/%.0fdeg" % [1.0 / absf(t.curv[z.apex]), rad_to_deg(z.turn)])
		print("== %s bends (tightest radius / turn): %s" % [id, " ".join(rad)])
		var log := []
		ThumbDrift.trace = log
		var r := ThumbDrift.drive(Tracks.by_id(id), {}, {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 30.0}, 1, 2, m)
		ThumbDrift.trace = null
		var cur := -1
		var rows := {}
		var zm := Drift.zone_map(t)
		for e: Array in log:  # [idx, slip, wheel, speed]
			var z := zm[e[0]]
			if z != cur:
				if cur >= 0:
					_say(rows)
				cur = z
				rows = {"z": z, "dir": Drift.zones(t)[z].dir if z >= 0 else 0.0, "n": 0, "in": -1, "slides": 0, "side": 0, "on": false, "sum": 0.0, "flips": 0, "last": 0.0, "v0": e[3], "lo": INF}
			if z < 0:
				continue
			var ang: float = rad_to_deg(e[1] * rows.dir)
			if ang > 15.0 and not rows.on:
				rows.on = true
				rows.slides += 1
				if rows.in < 0:
					rows.in = rows.n
			elif ang < 8.0:
				rows.on = false
			if ang > 15.0:
				rows.side += 1
				rows.sum += ang
			var ws: float = 1.0 if e[2] * rows.dir > 0.55 else (-1.0 if e[2] * rows.dir < 0.1 else 0.0)
			if ws != 0.0 and ws != rows.last:
				rows.flips += 1
				rows.last = ws
			rows.lo = minf(rows.lo, e[3])
			rows.n += 1
		print("   off %d walls %d judged %.0f lap %.0f s" % [r.get("lost_off", 0), r.walls, r.avg, r.time / 2.0])
	quit()


func _say(r: Dictionary) -> void:
	print("   bend %2d: %.1f s, sideways after %s, %d slides, %2.0f%% sideways at %2.0f deg, wheel swaps %d, %.0f > %.0f km/h" % [r.z, r.n / 60.0, "%.1f s" % (r.in / 60.0) if r.in >= 0 else "never", r.slides, 100.0 * r.side / maxf(1, r.n), r.sum / maxf(1, r.side), r.flips, r.v0 * 3.6, r.lo * 3.6])
