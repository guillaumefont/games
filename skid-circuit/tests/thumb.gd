extends RefCounted
## A clumsy thumb on the touch wheel: a newcomer who doesn't know the track, looks at the road
## a short way ahead, reacts a quarter second late, turns the wheel imprecisely and no faster
## than a thumb can move. Used to check that a real player can do a clean lap (Guillaume,
## 2026-12-05: "cornering is hard", "can you do a full lap without going off track?").

## Drives `laps` laps; returns {"laps", "clean" (laps with no grass and no wall), "grass" (s),
## "hits"}.
static func drive(t: Sim.Track, tuning: Dictionary, laps := 2, seed := 1, react := 0.35, gain := 4.0, look_t := 0.6) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var race := Sim.make_race(t, {"rivals": 0, "mode": "trial", "laps": 99, "player_slot": 0, "tuning": tuning})
	var p := race.cars[0]
	var queue := []
	var decide := 0.0
	var want := 0.0
	var wheel := 0.0
	var gain_noise := 1.0
	var hits := 0
	var grass := 0.0
	var in_wall := false
	var dirty := false
	var clean := 0
	var done := 0
	while race.time < 200.0 * laps and done < laps:
		if race.time >= decide:
			decide = race.time + 1.0 / 20.0
			if rng.randf() < 0.1:
				gain_noise = rng.randf_range(0.6, 1.4)
			var look := 12.0 + p.s * look_t
			var k := (p.idx + roundi(look / t.ds)) % t.n
			var err := Sim.wrap_angle(atan2(t.y[k] - p.y, t.x[k] - p.x) - atan2(p.vy, p.vx))
			queue.append([race.time + react, clampf(err * gain * gain_noise + rng.randf_range(-0.12, 0.12), -1.0, 1.0)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			want = queue.pop_front()[1]
		wheel = move_toward(wheel, want, 5.0 / 60.0)  # a thumb crosses the wheel in about 0.4 s
		p.in_steer = wheel
		p.in_analog = true
		var lap_before := p.lap
		Sim.step_race(race, 1.0 / 60.0)
		if p.hit > 0.2 and not in_wall:
			hits += 1
			dirty = true
		in_wall = p.hit > 0.05
		p.hit = 0.0
		if p.surface == "grass":
			grass += 1.0 / 60.0
			dirty = true
		if p.lap > lap_before:
			if p.lap > 1:  # the first crossing is the start of lap 1
				done += 1
				if not dirty:
					clean += 1
			dirty = false
	return {"laps": done, "clean": clean, "grass": grass, "hits": hits, "times": p.lap_times}
