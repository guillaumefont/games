extends SceneTree
## Drift mode, headless:
##   godot --headless --path . --script tests/drift_test.gd
## The scoring rules (a slide scores, a quick second slide links and multiplies, a pause banks the
## chain, a wall or the grass cuts it), the medal targets, and the drifting keyboard driver on
## every drift track: it slides about as much as the medal targets assume, and stays under gold.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	rules()
	feel()
	wheel_holds_angle()
	thumb()
	var ratios := []
	for id in Tracks.variants():  # every circuit, tarmac and dirt
		if not id.ends_with("-r"):
			ratios.append(run(Tracks.by_id(id)))
	ratios.sort()
	var med: float = ratios[ratios.size() / 2]
	check(med > 0.6 and med < 1.6, "the keyboard drifter's slide points match what the medal targets assume (%.2f x)" % med)
	print("\n%s" % ("all checks passed" if fails == 0 else "%d check(s) failed" % fails))
	quit(1 if fails > 0 else 0)


func _car(slip: float, speed: float) -> Sim.Car:
	var c := Sim.Car.new()
	c.body_slip = slip
	c.s = speed
	c.surface = "road"
	return c


func rules() -> void:
	var d := Drift.new()
	var c := _car(0.6, 28.0)
	var ev := []
	for i in 60:
		ev.append_array(d.step(c, 1.0 / 60.0))
	check(d.chain > 50.0 and d.score == 0, "a second of slide fills the chain (%.0f) without banking it" % d.chain)
	var straight := _car(0.0, 28.0)
	for i in 30:
		ev.append_array(d.step(straight, 1.0 / 60.0))
	for i in 30:
		ev.append_array(d.step(c, 1.0 / 60.0))
	check(d.mult == 2 and ev.any(func(e): return e.type == "link"), "a slide within the grace links: x%d" % d.mult)
	var chain := d.pending()
	for i in roundi((Drift.GRACE + 0.1) * 60.0):
		ev.append_array(d.step(straight, 1.0 / 60.0))
	check(d.score == chain and d.chain == 0.0, "after the grace the chain banks chain x multiplier (%d)" % d.score)
	# a long unbroken slide adds to the multiplier by itself
	var d2 := Drift.new()
	for i in roundi(Drift.HOLD_STEP * 2.0 * 60.0 + 2):
		d2.step(c, 1.0 / 60.0)
	check(d2.mult == 3, "a slide held %.0f s reaches x3 (x%d)" % [Drift.HOLD_STEP * 2.0, d2.mult])
	# a small slide scores but never raises the multiplier, held or linked
	var sm := Drift.new()
	var small := _car(0.3, 28.0)
	var flat := _car(0.0, 28.0)
	for k in 3:
		for i in roundi(Drift.HOLD_STEP * 60.0) + 2:
			sm.step(small, 1.0 / 60.0)
		for i in 30:
			sm.step(flat, 1.0 / 60.0)
	check(sm.mult == 1 and sm.chain > 100.0, "small slides (%.0f degrees) score (%.0f) but stay at x1" % [rad_to_deg(0.3), sm.chain])
	# a bigger angle and more speed score more
	var a := Drift.new()
	var b := Drift.new()
	for i in 60:
		a.step(_car(0.3, 20.0), 1.0 / 60.0)
		b.step(_car(0.7, 32.0), 1.0 / 60.0)
	check(b.chain > a.chain * 1.8, "more angle and speed score more (%.0f vs %.0f)" % [b.chain, a.chain])
	# a wall drops the multiplier to x1: the chain and the score keep their points
	var w := Drift.new()
	for i in roundi(Drift.HOLD_STEP * 3.0 * 60.0) + 2:
		w.step(c, 1.0 / 60.0)
	var chain0 := w.chain
	var mult0 := w.mult
	c.knocks += 1
	var lost := w.step(c, 1.0 / 60.0)
	check(lost.any(func(e): return e.type == "lost" and e.why == "wall"), "a wall is reported")
	check(w.score == 0 and w.chain_shown() == int(chain0) and w.mult == 1 and mult0 > 1,
		"a wall keeps the chain's points (%d of %.0f) and only the multiplier drops (x%d to x1)" % [w.chain_shown(), chain0, mult0])
	for i in 60:
		w.step(c, 1.0 / 60.0)
	check(w.chain_shown() > int(chain0) and w.mult == 1 and w.score == 0, "sliding again carries on the same chain at x1")
	var before_bank := w.pending()
	check(before_bank == int(chain0) + int(w.chain), "the points from before the crash bank at x1 (%d)" % before_bank)

	# leaving the track: a moment on the line is forgiven, staying off loses the chain and costs points
	var g := Drift.new(8.0)
	g.score = 1000
	var cg := _car(0.6, 28.0)
	for i in 60:
		g.step(cg, 1.0 / 60.0)
	cg.surface = "apron"
	cg.off = 10.0  # all four wheels past the edge of a road 16 m wide
	g.step(cg, 1.0 / 60.0)
	check(g.chain > 0.0, "a frame past the edge keeps the chain")
	var g2 := Drift.new(8.0)
	var c2 := _car(0.6, 28.0)
	c2.surface = "apron"
	c2.off = 8.6  # two wheels over the line
	for i in 120:
		g2.step(c2, 1.0 / 60.0)
	check(g2.lost == 0 and g2.chain > 0.0, "two wheels over the line is still on the track")
	for i in roundi(Drift.OFF_GRACE * 60.0) + 2:
		g.step(cg, 1.0 / 60.0)
	check(g.chain_shown() > 0 and g.lost == 1 and g.mult == 1 and g.score == 1000 - Drift.PENALTY, "off the track: chain kept, multiplier x1, %d points off (score %d, chain %d)" % [Drift.PENALTY, g.score, g.chain_shown()])
	var kept := g.chain_shown()
	for i in 60:
		g.step(cg, 1.0 / 60.0)
	check(g.score == 1000 - Drift.PENALTY and g.chain_shown() == kept, "one penalty per trip off, no points while off")
	# a wiggle doesn't raise the multiplier: the slide before a link must be a real one
	var q := Drift.new()
	for k in 4:
		for i in 20:
			q.step(c, 1.0 / 60.0)
		for i in 20:
			q.step(straight, 1.0 / 60.0)
	check(q.mult == 1, "short flicks don't raise the multiplier (x%d)" % q.mult)
	# too slow or too straight doesn't count
	var z := Drift.new()
	for i in 60:
		z.step(_car(0.1, 30.0), 1.0 / 60.0)
		z.step(_car(0.6, 6.0), 1.0 / 60.0)
	check(z.chain == 0.0, "a wobble or a slow spin scores nothing")
	var tg := Drift.targets(Tracks.ALL[0])
	check(tg[0] < tg[1] and tg[1] < tg[2], "medal targets rise bronze < silver < gold %s" % str(tg))
	battle_rules()


## Drift race: the first car home keeps its points, every car still racing then loses BLEED a
## second (never below zero), and the race ends when all are home or after CUTOFF.
func battle_rules() -> void:
	var t := Sim.build_track(Tracks.by_id(Tracks.listed()[0]))
	var race := Sim.make_race(t, {"rivals": 2, "mode": "drift_race", "laps": 1, "player_slot": 0})
	var b := Drift.battle(race)
	var a: Sim.Car = race.cars[0]
	var c1: Sim.Car = race.cars[1]
	var c2: Sim.Car = race.cars[2]
	for c in race.cars:
		(b.scores[c] as Drift).score = 5000
	race.time = 10.0
	a.finished = true
	race.finish_order.append(a)
	b.step(race, 0.0, [{"type": "finish", "car": a, "place": 1}])
	for i in 60:
		b.step(race, 1.0 / 60.0, [])
	check(b.bled.get(a, 0) == 0 and (b.scores[a] as Drift).score == 5000, "the first home loses nothing")
	check(absi(b.bled.get(c1, 0) - Drift.BLEED) <= 1, "a car still racing loses %d a second (%d)" % [Drift.BLEED, b.bled.get(c1, 0)])
	c1.finished = true
	race.finish_order.append(c1)
	var at := (b.scores[c1] as Drift).score
	for i in 60:
		b.step(race, 1.0 / 60.0, [])
	check((b.scores[c1] as Drift).score == at, "a car stops losing points once home")
	(b.scores[c2] as Drift).score = 50
	for i in roundi(Drift.CUTOFF * 60.0) + 2:
		race.time += 1.0 / 60.0
		b.step(race, 1.0 / 60.0, [])
	check((b.scores[c2] as Drift).score < 0, "the clock can take a score below zero (%d)" % (b.scores[c2] as Drift).score)
	check(b.over, "the race ends %.0f s after the first finish even if a car is still out" % Drift.CUTOFF)
	check(b.order(race)[0] == c1 or b.order(race)[0] == a, "the order is by points")


## Asphalt sticks, then lets go at once; dirt slides early and builds (Guillaume, 2026-12-12). A car at
## speed on the start straight holds a full turn: the slide angle over the first second, each surface.
func slide_curve(def: Dictionary) -> Array:
	var t := Sim.build_track(def)
	var tuning: Dictionary = {}  # Sim.TUNING is the drift feel
	var cls := Sim.track_class(def)
	var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 2, "player_slot": 0, "tuning": tuning, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
	var p := race.cars[0]
	for i in 600:  # up to speed down the straight
		Sim.step_race(race, 1.0 / 60.0)
		if p.s > 26.0 and race.time > 2.0:
			break
	var out := []
	for i in 60:
		p.in_steer = -1.0
		Sim.step_race(race, 1.0 / 60.0)
		if i % 6 == 5:
			out.append(rad_to_deg(absf(p.body_slip)))
	return out


func feel() -> void:
	var road := slide_curve(Tracks.by_id("driftpark"))
	var dirt := slide_curve(Tracks.by_id("driftpark-dirt"))
	var fmt := func(a): return " ".join(a.map(func(v): return "%.0f" % v))
	print("     slide angle every 0.1 s holding a turn, asphalt: %s" % fmt.call(road))
	print("     slide angle every 0.1 s holding a turn, dirt:    %s" % fmt.call(dirt))
	check(dirt[1] > road[1] + 3.0, "dirt starts sliding sooner (%.0f vs %.0f deg at 0.2 s)" % [dirt[1], road[1]])
	var jump_road := 0.0
	var jump_dirt := 0.0
	for i in range(1, road.size()):
		jump_road = maxf(jump_road, road[i] - road[i - 1])
		jump_dirt = maxf(jump_dirt, dirt[i] - dirt[i - 1])
	check(jump_road > jump_dirt * 1.3, "asphalt lets go suddenly (+%.0f deg in 0.1 s vs +%.0f on dirt)" % [jump_road, jump_dirt])


## The touch wheel holds a slide angle (Guillaume, 2026-12-12: "I was imagining bliss while
## chasing the right angle ... I'm struggling"). Before, any wheel past the grip limit made the
## angle grow until the spin guard (~60 degrees), so no thumb position held an angle in between.
func wheel_holds_angle() -> void:
	for id in ["driftpark", "driftpark-dirt"]:
		var got := []
		for w in [0.6, 0.8, 1.0]:
			var def := Tracks.by_id(id)
			var t := Sim.build_track(def)
			var tuning: Dictionary = {}
			var cls := Sim.track_class(def)
			var race := Sim.make_race(t, {"rivals": 0, "mode": "drift", "laps": 2, "player_slot": 0, "tuning": tuning, "car_class": cls, "player_model": Sim.CLASS_MODELS[cls][0]})
			var p := race.cars[0]
			for i in 600:
				Sim.step_race(race, 1.0 / 60.0)
				if p.s > 26.0 and race.time > 2.0:
					break
			var at := []
			for i in 90:
				p.in_steer = -w
				p.in_analog = true
				Sim.step_race(race, 1.0 / 60.0)
				if i == 59 or i == 89:
					at.append(rad_to_deg(absf(p.body_slip)))
			got.append(at)
		print("     %s, wheel 0.6 / 0.8 / 1.0 held: %s degrees after 1 s and 1.5 s" % [id, " / ".join(got.map(func(a): return "%.0f-%.0f" % [a[0], a[1]]))])
		check(got[0][1] + 4.0 < got[1][1] and got[1][1] + 4.0 < got[2][1], "%s: more wheel, more angle" % id)
		check(got.all(func(a): return absf(a[1] - a[0]) < 4.0) and got[2][1] < 52.0, "%s: a still thumb holds a steady angle, full lock under 52 degrees" % id)


## A thumb on the touch wheel (late, wobbly, thumb speed) drifts two laps on every tarmac drift
## track: it should rarely touch a wall or drop its multiplier.
func thumb() -> void:
	var tuning: Dictionary = {}  # Sim.TUNING is the drift feel
	var walls := 0.0
	var lost := 0.0
	var mean := 0.0
	var ids := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]
	for id in ids:
		var r := ThumbDrift.drive(Tracks.by_id(id), tuning, {"line": 2.5, "mid": 1.0, "look_s": 0.8}, 1)
		walls += r.walls
		lost += r.lost
		mean += r.get("mean", 0.0)
	walls /= ids.size()
	lost /= ids.size()
	mean /= ids.size()
	check(walls <= 1.0 and lost <= 8.0 and mean > 20.0 and mean < 45.0,
		"a thumb drifts two laps with %.1f wall hits and %.1f chains lost a run, at %.0f degrees on average" % [walls, lost, mean])


## The drifting keyboard driver (Drift.bot_key with a human's 0.15 s reaction) runs two laps.
func run(def: Dictionary) -> float:
	var t := Sim.build_track(def)
	var tuning: Dictionary = {}  # Sim.TUNING is the drift feel
	var o := {"rivals": 0, "mode": "drift", "laps": Drift.LAPS, "player_slot": 0, "tuning": tuning}
	var cls := Sim.track_class(def)
	o.car_class = cls
	o.player_model = Sim.CLASS_MODELS[cls][0]
	var race := Sim.make_race(t, o)
	var p := race.cars[0]
	var d := Drift.new(t.half)
	var queue := []
	var decide := 0.0
	var key := 0.0
	var finished := false
	while race.time < 400.0 and not finished:
		if race.time >= decide:
			decide = race.time + 1.0 / 12.0
			queue.append([race.time + 0.15, Drift.bot_key(t, p)])
		while not queue.is_empty() and queue[0][0] <= race.time:
			key = queue.pop_front()[1]
		p.in_steer = key
		for e in Sim.step_race(race, 1.0 / 60.0):
			finished = finished or (e.type == "finish" and e.car == p)
		if p.lap >= 1 and not p.finished and race.time > 0.0:
			d.step(p, 1.0 / 60.0)
		p.hit = 0.0
	d.bank()
	var tg := Drift.targets(def)
	var turn := 0.0
	for i in t.n:
		turn += absf(t.curv[i]) * t.ds
	check(finished and d.score < tg[2],
		"%s: two laps in %.0f s, %d points, %.0f before multipliers (bronze %d, gold %d), %.0f s sliding, %d chains lost" % [def.name, race.time, d.score, d.raw, tg[0], tg[2], d.drift_time, d.lost])
	return d.raw / (turn * Drift.LAPS * Drift.PER_RADIAN)
