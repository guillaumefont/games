extends RefCounted
## A clumsy thumb on the touch wheel: a newcomer who doesn't know the track. They see the bend
## coming and set the wheel roughly for it, then correct toward the road ahead; but they react
## 0.3 s late, misjudge how much to turn (by up to 40%), their thumb wobbles, and it moves no
## faster than a thumb can. Used to check that a real player can do a clean lap (Guillaume,
## 2026-12-05: "cornering is hard", "can you do a full lap without going off track?").
##
## `wheel_px`: thumb travel for full lock on the wheel, in pixels. The wobble and the thumb's
## speed are in pixels, so a bigger wheel turns them into smaller steering errors.
## The thumb follows a sensible line round the bends (the racing line), as a player soon does.
## Old wheel: about 200 px; the big wheel of PR 357: about 280 px.

const WOBBLE_PX := 24.0
const THUMB_PX_S := 900.0


## Drives `laps` laps. Per lap it tracks the worst moment:
##   "road": the car's centre never left the tarmac (kerbs count as off),
##   "wheels": no wheel went past the kerb onto the grass,
##   "walls": no wall touched.
static func drive(t: Sim.Track, tuning: Dictionary, laps := 2, seed := 1, wheel_px := 200.0, react := 0.3, clumsy := 1.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.merge(tuning, true)
	var race := Sim.make_race(t, {"rivals": 0, "mode": "trial", "laps": 99, "player_slot": 0, "tuning": tuning})
	var p := race.cars[0]
	var queue := []
	var decide := 0.0
	var want := 0.0
	var wheel := 0.0
	var judge := 1.0
	var lap := {"road": true, "wheels": true, "walls": true}
	var res := {"laps": 0, "road": 0, "wheels": 0, "walls": 0, "off_road_s": 0.0, "grass_s": 0.0, "times": []}
	var in_wall := false
	var wobble := WOBBLE_PX / wheel_px * clumsy
	var slew := THUMB_PX_S / wheel_px
	while race.time < 150.0 * laps and res.laps < laps:
		if race.time >= decide:
			decide = race.time + 1.0 / 20.0
			if rng.randf() < 0.08:
				judge = 1.0 + rng.randf_range(-0.4, 0.4) * clumsy
			# the bend ahead, and the wheel it needs (a rough feel for it, misjudged)
			var look := 10.0 + p.s * 0.7
			var k := (p.idx + roundi(look / t.ds)) % t.n
			var kb := (p.idx + roundi(look * 0.6 / t.ds)) % t.n
			var need := t.line_curv[kb] * p.s  # yaw rate the bend asks for
			var ff := _steer_for(need, p.s, tun) * judge
			# and a correction toward the road ahead
			var err := Sim.wrap_angle(atan2(t.ly[k] - p.y, t.lx[k] - p.x) - atan2(p.vy, p.vx))
			var fb := clampf(err * 1.2, -0.5, 0.5)
			queue.append([race.time + react, clampf(ff + fb + rng.randf_range(-wobble, wobble), -1.0, 1.0)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			want = queue.pop_front()[1]
		wheel = move_toward(wheel, want, slew / 60.0)
		p.in_steer = wheel
		p.in_analog = true
		var lap_before := p.lap
		Sim.step_race(race, 1.0 / 60.0)
		var ao := absf(p.off)
		if ao > t.half:
			lap.road = false
			res.off_road_s += 1.0 / 60.0
		if ao + Sim.CAR_WIDTH / 2.0 > t.half + 1.4:
			lap.wheels = false
			res.grass_s += 1.0 / 60.0
		if p.hit > 0.2 and not in_wall:
			lap.walls = false
		in_wall = p.hit > 0.05
		p.hit = 0.0
		if p.lap > lap_before:
			if p.lap > 1:  # the first crossing is the start of lap 1
				res.laps += 1
				for key in ["road", "wheels", "walls"]:
					if lap[key]:
						res[key] += 1
			lap = {"road": true, "wheels": true, "walls": true}
	res.times = p.lap_times
	return res


## The analog steer that gives a yaw rate `w` at speed `s` (the player's feel for the car).
static func _steer_for(w: float, s: float, tun: Dictionary) -> float:
	var best := 0.0
	var best_e := absf(w)
	var st := 0.06
	while st <= 1.0:
		var ramp := minf(1.0, 0.3 + 0.7 * pow((st - 0.06) / 0.94, 1.3))
		var speed_k := minf(1.0, s / 9.0)
		var w_grip: float = minf(tun.grip * 1.6 / (1.0 + s / 28.0), tun.grip_g * Sim.G / maxf(s, 4.0) * 0.95)
		var w_max: float = maxf(w_grip, tun.drift)
		var got := speed_k * (w_grip + (w_max - w_grip) * maxf(0.0, (ramp - 0.3) / 0.7)) * ramp
		var e := absf(absf(w) - got)
		if e < best_e:
			best_e = e
			best = st
		st += 0.02
	return best * signf(w)
