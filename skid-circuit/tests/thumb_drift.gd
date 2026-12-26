class_name ThumbDrift
extends RefCounted
## A person drifting with a thumb on the touch wheel (tests/drift_test.gd; tools/probe/run_thumb.gd
## compares handling models with it). They follow the road ahead and, in a bend,
## push the wheel past the point where the tail lets go, then work it by the slide they see:
## less wheel if the nose swings too far, more if it straightens or the car runs wide.
## Human limits: they see 0.25 s late, decide 20 times a second, their thumb wobbles (24 px on a
## 200 px wheel) and moves no faster than a thumb. `p` holds their habits (gains), so each handling
## model gets the habits that suit it best: a player learns the car.

## model: a garage car to drive (its class and ratings), else the track's main class as tuned.
static var trace: Variant = null  # tools: an Array to get [track sample, slide, wheel, speed] each frame


static func drive(def: Dictionary, tuning: Dictionary, p: Dictionary, seed := 1, laps := 2, model := -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var t := Sim.build_track(def)
	var cls := Sim.track_class(def) if model < 0 else Sim.class_of(model)
	var opts := {"rivals": 0, "mode": "drift", "laps": laps, "player_slot": 0, "tuning": tuning, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0] if model < 0 else model}
	if model >= 0:
		opts.player_rating = Garage.rating(model)
	var race := Sim.make_race(t, opts)
	var c := race.cars[0]
	var d := Drift.new(t)
	var react: float = p.get("react", 0.25)
	var wob: float = p.get("wobble", 0.12)
	var target: float = deg_to_rad(p.get("angle", 30.0))
	var dt := 1.0 / 60.0
	var queue := []
	var decide := 0.0
	var want := 0.0
	var wheel := 0.0
	var res := {"sheet": [], "signs": [0, 0], "score": 0, "slide_s": 0.0, "spins": 0, "walls": 0, "lost": 0, "time": 0.0, "sd": 0.0, "mult": 0.0, "banks": 0, "flips": 0}
	var n := 0; var sum := 0.0; var sq := 0.0
	var spun := false
	var last_sign := 0.0
	var knocks := 0
	while race.time < 300.0 and not c.finished:
		if race.time >= decide:
			decide = race.time + 1.0 / 20.0
			var look: float = p.get("look0", 8.0) + c.s * p.get("look_s", 0.55)
			var k := (c.idx + roundi(look / t.ds)) % t.n
			var mix: float = p.get("mid", 0.0)  # 1 = aims down the middle of the road, 0 = the racing line
			var ax: float = lerpf(t.lx[k], t.x[k], mix)
			var ay: float = lerpf(t.ly[k], t.y[k], mix)
			var err := Sim.wrap_angle(atan2(ay - c.y, ax - c.x) - c.va)
			var bend: float = t.line_curv[(c.idx + roundi(look * 0.7 / t.ds)) % t.n]
			# turn toward the road ahead, by how far off it the car is heading
			var aim: float = err * p.get("line", 2.0)
			# in a bend: the wheel that throws the tail out, then worked by the slide angle
			if absf(bend) > 1.0 / 70.0 and c.s > 14.0:
				var dir := signf(bend)
				var over: float = (c.body_slip * dir - target) / deg_to_rad(45.0)
				# a long open sweeper gets a gentler kick than a pocket: a person throws the tail out
				# as hard as the bend needs (full kick from a 40 m radius, half on a 80 m sweeper or wider)
				var kick: float = p.get("base", 0.5) * clampf(absf(bend) * 40.0, 0.5, 1.0)
				aim = dir * kick + err * p.get("line", 2.0) - dir * over * p.get("angle_k", 0.6)
				# (2026-12-23: a drift is thrown, then it holds) not sideways yet: a hard swing in
				if c.body_slip * dir < 0.2 and err * dir > 0.0:
					aim = dir * p.get("throw", 0.75)
				# a hairpin coming up too fast: full lock, the brake, as the rivals do (Drift.hairpin_ahead)
				for j in range(0, roundi(c.s * p.get("hairpin_s", 1.0) / t.ds), 3):
					var tight: float = t.curv[(c.idx + j) % t.n]
					if absf(tight) > 1.0 / 24.0 and signf(tight) == dir and c.s > sqrt(Drift.HAIRPIN_G / absf(tight)) + 1.0:
						aim = dir
						break
			elif absf(c.body_slip) > 0.17:
				# out of the bend and still sideways: let go, with a touch of countersteer (a hard one
				# throws it into the walls), and the slide runs out
				aim = err * p.get("line", 2.0) - c.body_slip * p.get("catch", 0.3)
			queue.append([race.time + react, clampf(aim + rng.randfn(0.0, wob * 0.5), -1.0, 1.0)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			want = queue.pop_front()[1]
		wheel = move_toward(wheel, want, 4.5 * dt)
		c.in_steer = wheel
		c.in_analog = true
		var ev := Sim.step_race(race, dt)
		if trace != null:
			trace.append([c.idx, c.body_slip, wheel, c.s])
		for e in d.step(c, dt):
			if e.type == "lost":
				res["lost_" + e.why] = res.get("lost_" + e.why, 0) + 1
				res.where = res.get("where", []) + [roundi(c.idx * t.ds)]  # m round the lap, for tools
			if e.type == "judge":
				res.banks += 1
				res.sheet.append("%d%s" % [e.score, "L" if e.linked else ""])
				if not e.off:
					for k in ["angle_k", "style", "line"]:
						res["m_" + k] = res.get("m_" + k, 0.0) + e[k]
					res.m_n = res.get("m_n", 0) + 1
		if d.zone >= 0 and d.sliding:
			var zd: Dictionary = d.zone_list[d.zone]
			res.signs[0 if signf(c.body_slip) == zd.dir else 1] += 1
		var sl := absf(c.body_slip)
		if absf(c.off) > t.half:
			res["edge_s"] = res.get("edge_s", 0.0) + dt
		if d.sliding:
			n += 1; sum += sl; sq += sl * sl
		if sl > deg_to_rad(75.0) and not spun:
			res.spins += 1
		spun = sl > deg_to_rad(60.0)
		if absf(wheel) > 0.3 and signf(wheel) != last_sign:
			res.flips += 1
			last_sign = signf(wheel)
	d.bank()
	res.score = d.score
	res.slide_s = d.drift_time
	res.lost = d.lost
	res.walls = c.knocks
	res.time = race.time
	if n > 0:
		var m := sum / n
		res.sd = rad_to_deg(sqrt(maxf(0.0, sq / n - m * m)))
		res.mean = rad_to_deg(m)
	res.raw = d.raw
	res.avg = d.average()
	res.links = d.links
	res.judged = d.judged
	return res
