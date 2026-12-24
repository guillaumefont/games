extends SceneTree
## The feel's rules: which way it steers, progressive arcs, skids that brake, linked arcs that pay,
## jumps, falls, and a full run.

const DT := 1.0 / 60.0

var fails := 0
var c: Course


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	fails += 0 if cond else 1


## Rides from s at speed v for t seconds with a fixed steer.
func ride(s: float, v: float, t: float, steer: float) -> Rider:
	var r := Rider.new(c)
	r.place(s, v)
	for i in int(t / DT):
		r.step(DT, steer)
	return r


func run(link: float, jumps := false) -> Rider:
	var r := Rider.new(c)
	r.speed = 5.0
	var b := Bot.new()
	b.link = link
	b.jumps = jumps
	while not r.finished() and r.time < 200.0:
		r.step(DT, b.steer(r), b.pop(r))
	return r


func hop(s: float, v: float) -> Rider:
	var r := Rider.new(c)
	r.place(s, v)
	r.step(DT, 0.0)
	r.step(DT, 0.0, true)
	while r.air:
		r.step(DT, 0.0)
	return r


func _initialize() -> void:
	print("Ride test")
	c = Course.new()
	const FIELD := 1225.0         # the wide run-out: no bumps, no bends
	var right := ride(FIELD, 16.0, 0.8, 0.6)
	var left := ride(FIELD, 16.0, 0.8, -0.6)
	check(right.pos.x > left.pos.x + 3.0 and right.dir > 0.1 and left.dir < -0.1, "right steers right, left steers left")
	var turned := []
	for k in [0.0, 0.25, 0.5, 0.75]:
		turned.append(ride(FIELD, 14.0, 0.7, k).dir)
	check(turned[0] < turned[1] and turned[1] < turned[2] and turned[2] < turned[3], "progressive: the further out, the tighter (%s)" % [turned])
	check(absf(ride(20.0, 10.0, 1.5, 0.0).u) < 0.8, "the middle goes straight down")
	var held := ride(FIELD, 22.0, 1.2, 0.45)
	var thrown := ride(FIELD, 22.0, 1.2, 1.0)
	check(absf(held.slip) < 0.1 and absf(thrown.slip) > 0.2, "a full turn at speed skids, a measured one holds")
	check(thrown.speed < held.speed - 2.0, "carving hard across the hill brakes (%.0f against %.0f km/h)" % [thrown.speed * 3.6, held.speed * 3.6])

	# a charged arc gives speed back at the change of edge
	var r := Rider.new(c)
	r.place(FIELD, 15.0)
	for i in 50:
		r.step(DT, 0.5)
	var packed := r.charge
	var before := r.speed
	while r.released == 0.0 and r.time < 4.0:
		r.step(DT, -0.5)
	check(packed > 0.2 and r.speed > before + 0.3, "changing edge gives the arc's push back")

	# jumps
	var small := hop(FIELD, 18.0)
	var lip := c.lip_in(0.0)
	var big := hop(lip - 1.5, 20.0)
	check(small.air_total > 0.15 and small.air_total < 0.9, "a pop on plain snow is a small hop (%.2f s)" % small.air_total)
	check(big.air_total > 1.0 and big.air_total < 1.7 and big.landed < 6.5 and big.air_total > small.air_total * 2.0, "at a lip it is real air, and a landing on the slope (%.2f s, %.1f m/s)" % [big.air_total, big.landed])
	var a := Rider.new(c)
	a.place(lip - 1.5, 20.0)
	a.step(DT, 0.0)
	a.step(DT, 0.0, true)
	var d := a.dir
	var peak := a.vel.y
	for i in 20:
		a.step(DT, 1.0, true)
	check(a.air and absf(a.dir - d) < 0.001 and a.vel.y < peak, "no steering and no second jump in the air")

	# the nets: a glancing touch turns the rider back in, head on is a fall, and the run goes on
	var x := ride(FIELD, 14.0, 0.0, 0.0)
	x.place(FIELD, 14.0, c.at(c.cw, FIELD) + 1.5)
	x.dir += 0.3
	var hit := 0.0
	for i in 260:
		x.step(DT, 0.0)
		hit = maxf(hit, x.netted)
	check(hit > 1.0 and x.down <= 0.0 and x.u < c.at(c.cw, x.s) + Course.NET + 0.1, "a brush against a net turns the rider back in (hit at %.1f m/s)" % hit)
	x = ride(FIELD, 16.0, 0.0, 0.0)
	x.dir += 1.2
	for i in 220:
		x.step(DT, 0.0)
	var at := x.pos
	x.step(DT, 1.0, true)
	check(x.tangled and x.speed == 0.0 and x.pos.distance_to(at) < 0.01 and absf(x.u) > c.at(c.cw, x.s) + 2.0, "run into a net and you are tangled in it, for good")

	# banked turns: up on the wall and down off it beats cutting the inside
	var lines := []
	for wall: float in [-3.4, 0.0, 3.4]:
		var b := Bot.new()
		b.wall = wall
		var w := Rider.new(c)
		w.place(170.0, 20.0)
		var gained := 0.0
		while w.s < 270.0 and w.time < 20.0:
			w.step(DT, b.steer(w))
			gained += w.dropped
		lines.append(w.time)
		if wall > 0.0:
			check(gained > 1.5, "dropping off the wall gives speed (+%.0f km/h)" % (gained * 3.6))
	check(lines[2] < lines[0] - 0.3 and lines[2] < lines[1] - 0.2, "the high line wins a banked turn (inside, middle, wall: %s)" % [lines])

	# pumping the rollers: in rhythm it pays, held down it costs, never is in between
	var over := []
	for how: float in [1.0, 0.0, -1.0]:
		var b := Bot.new()
		var w := Rider.new(c)
		w.speed = 5.0
		while w.s < 110.0 and w.time < 20.0:
			w.step(DT, b.steer(w), false, 1.0 if how < 0.0 else b.press(w) * how)
		over.append(w.time)
	check(over[0] < over[1] - 0.2 and over[1] < over[2] - 0.2, "pumping three rollers in rhythm, not at all, held down: %s s" % [over])

	var one := run(0.0, true)
	var two := run(0.0, true)
	var links := run(2.0, true)
	check(one.finished() and one.time < 65.0 and one.time > 45.0, "a tidy run takes %.1f s" % one.time)
	check(one.time == two.time, "same thumb, same run")
	check(links.finished() and links.time < one.time * 1.06, "linking arcs down the straights costs next to nothing (%.1f s)" % links.time)
	var none := Rider.new(c)
	none.speed = 5.0
	while not none.finished() and not none.tangled and none.time < 200.0:
		none.step(DT, 0.0)
	check(none.tangled or none.time > one.time * 1.2, "hands off is no way down (%s after %.1f s)" % ["in the net" if none.tangled else "home", none.time])
	print("ride test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
