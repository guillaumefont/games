extends SceneTree
## Jumps over a bank's ledge, four riders at once, and a race between two phones (their words are
## carried by hand, late, instead of by the server).

const DT := 1.0 / 60.0

var fails := 0
var c: Course


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	fails += 0 if cond else 1


## Rides up the outside of the bank that starts near s; {} if it never got over the ledge.
func ledge(s: float, v: float, steer: float, pop: bool) -> Dictionary:
	var r := Rider.new(c)
	r.place(s, v)
	var out := {}
	while r.s < s + 70.0 and r.time < 10.0:
		var o := c.outside(r.s)
		var lip := c.at(c.cw, r.s) + Course.RIM
		r.step(DT, steer * o if c.bank(r.s) > 0.1 else 0.0, pop and r.u * o > lip - 0.9 and not r.air)
		if r.ledge != 0.0 and out.is_empty():
			out = {"far": 0.0, "s": r.s, "net": 0.0}
		if not out.is_empty() and not out.has("time"):
			out.far = maxf(out.far, r.u * o - lip)
			out.net = maxf(out.net, r.netted)
			if not r.air:
				out.time = r.air_time
				out.back = r.u * o - lip
				out.on = r.s - out.s
				out.down = r.down
				break
	return out


func _initialize() -> void:
	print("Race test")
	c = Course.new()
	for v: float in [14.0, 18.0, 22.0]:
		var plain := ledge(182.0, v, 0.6, false)
		check(plain.get("far", 0.0) > 0.4 and plain.back < 0.0 and plain.net == 0.0 and plain.down <= 0.0,
			"up a bank at %d m/s: out over the ledge and back on the slope (%s)" % [v, plain])
	var plain := ledge(182.0, 16.0, 0.6, false)
	var high := ledge(182.0, 16.0, 0.6, true)
	check(high.time > plain.time + 0.3 and high.back < 0.0, "lifting the thumb there goes higher (%.1f s against %.1f s)" % [high.time, plain.time])

	# shoulder to shoulder
	var a := Rider.new(c)
	var b := Rider.new(c)
	a.place(1225.0, 15.0, -0.4)
	b.place(1225.0, 15.0, 0.4)
	b.vel.x -= 3.0
	Rider.meet(a, b)
	check(b.pos.x - a.pos.x > 0.95 and a.vel.x < 0.0 and b.vel.x > -3.0 and a.down <= 0.0, "a nudge pushes both, nobody falls")
	a.place(1228.0, 5.0)
	b.place(1227.5, 22.0)
	Rider.meet(a, b)
	check(a.down > 0.0 and b.down <= 0.0, "run into at full speed from behind is a fall for the one in front")

	# a whole race, the player held back or not
	var places := []
	for level: float in [1.0, 2.2]:
		seed(4)
		var race := Race.new(c)
		race.go()
		var bot := Bot.new()
		race.mine().pace = level
		var closest := INF
		while race.times.has(0.0) and race.clock < 120.0:
			race.step(DT, bot.steer(race.mine()), false)
		for i in 4:
			if i != race.me:
				closest = minf(closest, absf(race.times[i] - race.times[race.me]))
		var o := race.order()
		var sorted := race.times.duplicate()
		sorted.sort()
		check(not race.times.has(0.0) and o.map(func(i: int) -> float: return race.times[i]) == sorted, "all four finish, in order (%s)" % [race.times])
		check(closest < 4.0, "somebody is always near (%.1f s)" % closest)
		places.append(race.place_of(race.me))
	check(places[0] < places[1] and places[0] <= 2, "riding better gives a better place (%s)" % [places])

	# two phones: A in seat 0 hosts the two bots, B in seat 1
	var A := Race.new(c)
	var B := Race.new(c)
	A.line_up(0, [true, true, false, false], true)
	B.line_up(1, [true, true, false, false], false)
	check(A.kind == [Race.ME, Race.FAR, Race.BOT, Race.BOT] and B.here(1) and not B.here(2), "seats: people where they sit, the host rides the bots")
	A.go()
	B.go()
	var pa := Bot.new()
	var pb := Bot.new()
	pb.link = 2.0
	B.goofy[1] = true
	var post := []                 # [due, race, word]
	var worst := 0.0
	var n := 0
	while (A.times.has(0.0) or B.times.has(0.0)) and n < 7200:
		n += 1
		A.step(DT, pa.steer(A.mine()), false)
		B.step(DT, pb.steer(B.mine()), false)
		if n % 5 == 0:
			for i in 4:
				if A.here(i):
					post.append([n + 6, B, JSON.parse_string(JSON.stringify(A.pack(i)))])
				if B.here(i):
					post.append([n + 6, A, JSON.parse_string(JSON.stringify(B.pack(i)))])
		while post.size() > 0 and post[0][0] <= n:
			var p: Array = post.pop_front()
			p[1].unpack(p[2])
		A.settle()
		B.settle()
		if n > 60 and not A.times.any(func(t: float) -> bool: return t > 0.0):
			for i in 4:
				worst = maxf(worst, Vector2(A.riders[i].pos.x - B.riders[i].pos.x, A.riders[i].pos.z - B.riders[i].pos.z).length())
	check(worst < 2.5, "with words 0.1 s late both phones see everyone within %.1f m" % worst)
	check(A.order() == B.order() and not A.times.has(0.0), "and agree on who won (%s, %s)" % [A.order(), B.order()])
	check(A.goofy[1] and not A.goofy[0], "and see each other's stance")
	var was := B.riders[2].pos
	B.unpack([1.0, 9999.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	B.unpack([2.0, "x"])
	check(B.riders[2].pos == was and B.riders[1].pos != Vector3.ZERO, "nobody else can move your rider")
	A.line_up(0, [true, true, false, false], true)
	A.riders[2].tangled = true
	A.step(DT, 0.0, false)
	B.line_up(1, [true, true, false, false], false)
	B.unpack(A.pack(2))
	check(A.out[2] and B.out[2] and B.place_of(2) == 4, "a crash into a net is seen on the other phone, and ranks last")
	print("race test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
