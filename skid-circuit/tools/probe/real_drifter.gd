extends SceneTree
# A skilled drifter for realistic physics (Sim._step_real): kicks the tail out at a bend, then
# holds the slide by countersteering the front wheels along their own travel, more or less as the
# angle is under or over the one it wants, and steers the slide's line with the angle.
# Human limits: sees 0.2 s late, decides 20 times a second, thumb moves 4.5 wheel widths a second.
#   godot --headless --path . --script tools/probe/real_drifter.gd [-- tune]
static func wheel_for(delta: float, s: float) -> float:
	var R := Sim.REAL
	var x: float = absf(delta) * (1.0 + maxf(0.0, s - 8.0) / float(R.lock_speed)) / float(R.lock)
	return signf(delta) * pow(clampf(x, 0.0, 1.0), 1.0 / float(R.curve))

static func drive(id: String, p: Dictionary, seed := 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var t := Sim.build_track(Tracks.by_id(id))
	var race := Sim.make_race(t, {"rivals": 0, "laps": 1, "player_slot": 0, "tuning": {"physics": "real"}})
	var c := race.cars[0]
	var d := Drift.new(t)
	var dt := 1.0 / 60.0
	var queue := []
	var decide := 0.0
	var want := 0.0
	var wheel := 0.0
	var res := {"off": 0, "spins": 0, "slide_t": 0.0, "edge": 0.0}
	var spun := false
	var target: float = deg_to_rad(p.get("angle", 30.0))
	while race.time < 200.0 and not c.finished:
		if race.time >= decide:
			decide = race.time + 0.05
			var look: float = 6.0 + c.s * p.get("look_s", 0.7)
			var k := (c.idx + roundi(look / t.ds)) % t.n
			var err := Sim.wrap_angle(atan2(t.y[k] - c.y, t.x[k] - c.x) - c.va)
			var bend: float = t.line_curv[(c.idx + roundi(look * 0.5 / t.ds)) % t.n]
			var u := Sim.forward_speed(c)
			var v := -c.vx * sin(c.h) + c.vy * cos(c.h)
			var bs := c.body_slip  # + = nose right of travel
			var aim := 0.0
			if absf(bs) > deg_to_rad(8.0) and c.s > 8.0:
				# in a slide: front wheels along their travel (countersteer), then trim the angle
				var front: float = atan2(v + float(Sim.REAL.cg_front) * c.r, maxf(4.0, absf(u)))
				var sd := signf(bs)
				var want_b: float = sd * target + sd * clampf(err * sd, -0.4, 0.4) * p.get("line_k", 1.0)
				var dl: float = p.get("hold_k", 1.0) * (want_b - bs)
				aim = wheel_for(dl, c.s)
			elif absf(bend) > 1.0 / 60.0 and c.s > 14.0 and p.get("kick", 1.0) > 0.0:
				aim = signf(bend) * p.get("kick", 1.0)
			else:
				var curv := 2.0 * sin(err) / maxf(4.0, look)
				aim = wheel_for(curv * 2.55 * p.get("line", 1.3), c.s)
			queue.append([race.time + p.get("react", 0.2), clampf(aim + rng.randfn(0.0, 0.04), -1.0, 1.0)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			want = queue.pop_front()[1]
		wheel = move_toward(wheel, want, 4.5 * dt)
		c.in_steer = wheel
		c.in_analog = true
		Sim.step_race(race, dt)
		for e in d.step(c, dt):
			pass
		if absf(c.off) > t.half:
			res.edge += dt
		if p.get("trace", false) and race.time > 0.0 and int(race.time * 60.0) % 12 == 0:
			print("t %5.2f s %4.1f off %5.1f slide %6.1f wheel %5.2f want %5.2f delta %5.2f thr %.2f spin %.2f r %.2f" % [race.time, c.s, c.off, rad_to_deg(c.body_slip), wheel, want, c.delta, c.throttle, c.wheelspin, c.r])
		var sl := absf(c.body_slip)
		if sl > deg_to_rad(15.0):
			res.slide_t += dt
		if sl > deg_to_rad(75.0) and not spun:
			res.spins += 1
		spun = sl > deg_to_rad(60.0)
	d.bank()
	res.score = d.score
	res.avg = d.average()
	res.time = race.time
	res.off = d.lost
	res.walls = c.knocks
	return res

func _init() -> void:
	var ids := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]
	if OS.get_cmdline_user_args().has("trace"):
		drive("harbourhook", {"trace": true})
		quit()
		return
	var pols := [{}, {"kick": 0.0}, {"angle": 20.0}, {"angle": 40.0}, {"hold_k": 2.0}, {"hold_k": 0.5}, {"look_s": 1.0}]
	for p in pols:
		var acc := {}
		for id in ids:
			var r := drive(id, p)
			for kk in r:
				acc[kk] = acc.get(kk, 0.0) + float(r[kk]) / ids.size()
		print("%-24s score %5.0f avg %3.0f lap %4.0f s sliding %3.0f%% edge %4.1f s off %3.1f spins %3.1f walls %3.1f" % [str(p), acc.score, acc.avg, acc.time, 100.0 * acc.slide_t / acc.time, acc.edge, acc.off, acc.spins, acc.walls])
	quit()
