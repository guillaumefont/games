class_name Race
extends RefCounted
## Four riders on the course at once, all after first place (Guillaume, 2026-12-23: "four people
## riding, everybody wants to be in first place"). A seat is the player here (ME), a computer rider
## (BOT) or someone on another phone (FAR). No nodes, so tests can run whole races.
##
## Every phone rides its own rider and tells the others where they are (`pack`); a FAR rider is
## carried on along their last known speed until the next word comes (`unpack`). Bots are ridden by
## one phone, the room's host (`hosting`).

enum { ME, BOT, FAR }

const SEATS := 4
const STALLS := [-3.3, -1.1, 1.1, 3.3]
const COLORS := [Color("2f6fe0"), Color("f2992b"), Color("2f9e57"), Color("d8459b")]
const BOARDS := [Color("f7f2e4"), Color("1fa7a0"), Color("e0523a"), Color("3a4dbb")]
const NAMES := ["Blue", "Orange", "Green", "Pink"]
const SKILL := [1.0, 1.25, 1.6]    # the bots' air drag, best first
const WALLS := [3.4, 2.7, 1.8]     # how high they take the banks
const PUMPS := [0.9, 0.6, 0.3]     # how hard they pump the rollers
const PUSHES := [0.95, 0.65, 0.35] # and push off at the gate, give or take
const GATE := 5.0                  # m/s out of the gate
const PUSH := 3.4                  # and more with a perfect push
const HANG := [-6.0, 2.0, 13.0]    # where each settles against the people (m behind)
const STALE := 0.5                 # no word for longer than this: stop guessing ahead (s)

var course: Course
var riders: Array[Rider] = []
var kind := [BOT, ME, BOT, BOT]
var times := [0.0, 0.0, 0.0, 0.0]  # at the finish, 0 while riding
var goofy := [false, false, true, false]    # who rides right foot first; the player's comes from the menu
var out := [false, false, false, false]     # did not finish: tangled in a net
var me := 1
var hosting := true
var solo := false                  # a lesson: only the player rides
var clock := 0.0
var bots: Array[Bot] = []
var _level := [0, 0, 0, 0]         # which SKILL and HANG each bot has
var _told := [0.0, 0.0, 0.0, 0.0]  # race time of a FAR rider's last word
var _aim: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func _init(c: Course) -> void:
	course = c
	for i in SEATS:
		riders.append(Rider.new(c))
		bots.append(Bot.new())
	line_up()


## Everyone in their stall. `seats`: true where a person sits; the rest are bots.
func line_up(my_seat := 1, seats := [], host := true) -> void:
	me = my_seat
	hosting = host
	clock = 0.0
	var order := [0, 1, 2]
	order.shuffle()
	for i in SEATS:
		kind[i] = ME if i == me else (FAR if i < seats.size() and seats[i] else BOT)
		times[i] = 0.0
		out[i] = false
		_told[i] = 0.0
		var r := riders[i]
		r.reset()
		r.place(Course.DROP_IN, 0.0, STALLS[i])
		_aim[i] = r.pos
		r.pace = 1.0
		r.draft = 0.0
		var b := Bot.new()
		b.others = riders
		b.jumps = true
		b.line = STALLS[i]
		b.keep = STALLS[i] * 0.4
		bots[i] = b
		if i != me:
			_level[i] = order.pop_back()
			b.wall = WALLS[_level[i]]
			b.pump = PUMPS[_level[i]]


func go() -> void:
	for i in SEATS:
		riders[i].speed = GATE
		if kind[i] == BOT:
			push(i, clampf(PUSHES[_level[i]] + randf_range(-0.25, 0.1), 0.0, 1.0))


## Off the gate: 0 no push, 1 a perfect one, below 0 too early and into the gate.
func push(i: int, how: float) -> void:
	riders[i].speed += PUSH * how


func mine() -> Rider:
	return riders[me]


## Ridden on this phone?
func here(i: int) -> bool:
	return kind[i] == ME or kind[i] == BOT and hosting


## Someone left: a bot takes over where they were.
func give_to_bot(i: int) -> void:
	if kind[i] == FAR:
		kind[i] = BOT
		riders[i].tangled = out[i]


## Home, or out of it.
func over(i: int) -> bool:
	return times[i] > 0.0 or out[i]


func all_over() -> bool:
	return range(SEATS).all(over)


func step(dt: float, steer: float, pop: bool, press := 0.0) -> void:
	clock += dt
	if solo:
		mine().step(dt, steer, pop, press)
		return
	var lead := -1.0               # how far the best of the people still in it is
	for i in SEATS:
		if kind[i] != BOT and not out[i]:
			lead = maxf(lead, riders[i].s)
	for i in SEATS:
		var r := riders[i]
		if not here(i):
			_carry(i, dt)
			continue
		if times[i] > 0.0:
			# straight on, braking, then a slide across the run-out to stop
			r.step(dt, bots[i].steer(r) if r.speed > 9.0 else (0.75 if r.speed > 3.0 else 0.0))
			r.speed = move_toward(r.speed, 0.0, 8.0 * dt)
			continue
		if kind[i] == BOT:
			# good riders, held near the people so there is always someone to race
			r.pace = SKILL[_level[i]] * (clampf(1.0 + (r.s - lead + HANG[_level[i]]) / 28.0, 0.75, 4.0) if lead >= 0.0 else 1.0)
			r.step(dt, bots[i].steer(r), bots[i].pop(r), bots[i].press(r))
		else:
			r.step(dt, steer, pop, press)
		if r.tangled:
			out[i] = true
		elif r.finished():
			times[i] = clock           # not the rider's own: a bot may have taken over on the way
	_contacts()
	_drafts()


func _contacts() -> void:
	for i in SEATS:
		for j in range(i + 1, SEATS):
			if absf(riders[i].s - riders[j].s) < 4.0 and (here(i) or here(j)):
				Rider.meet(riders[i], riders[j], 0.5 if here(i) else 0.0, 0.5 if here(j) else 0.0)


## Tucked in 2 to 12 m behind someone there is less wind.
func _drafts() -> void:
	for i in SEATS:
		var best := 0.0
		for j in SEATS:
			var gap := riders[j].s - riders[i].s
			if j != i and gap > 1.0 and gap < 12.0:
				best = maxf(best, (1.0 - gap / 14.0) * smoothstep(1.8, 0.7, absf(riders[j].u - riders[i].u)))
		riders[i].draft = lerpf(riders[i].draft, best, 0.05)


## Seats from first to last: the finished by their time, then those
## still riding by how far they are, then those who are out.
func order() -> Array:
	var o := range(SEATS)
	o.sort_custom(func(a: int, b: int) -> bool:
		if times[a] > 0.0 and times[b] > 0.0:
			return times[a] < times[b] if times[a] != times[b] else a < b
		if times[a] > 0.0 or times[b] > 0.0:
			return times[a] > 0.0
		if out[a] != out[b]:
			return out[b]
		return riders[a].s > riders[b].s if riders[a].s != riders[b].s else a < b)
	return o


func place_of(i: int) -> int:
	return order().find(i) + 1


# --- to and from the other phones

func pack(i: int) -> Array:
	var r := riders[i]
	var out := [i, clock, r.pos.x, r.pos.y, r.pos.z, r.vel.x, r.vel.y, r.vel.z, r.dir, r.slip, r.edge, r.side, r.load,
		(1 if r.air else 0) + (2 if r.down > 0.0 else 0) + (4 if goofy[i] else 0) + (8 if out[i] else 0), times[i]]
	for k in range(1, out.size()):
		out[k] = snappedf(out[k], 0.001)
	return out


func unpack(a: Array) -> void:
	if a.size() != 15:
		return
	for v in a:
		if not (v is float or v is int) or not is_finite(v):
			return
	var i := int(a[0])
	if i < 0 or i >= SEATS or here(i) or a[1] < _told[i]:
		return
	var r := riders[i]
	_told[i] = a[1]
	_aim[i] = Vector3(a[2], a[3], a[4])
	var was := r.air
	r.vel = Vector3(a[5], a[6], a[7]).limit_length(60.0)
	r.speed = r.vel.length()
	r.dir = a[8]
	r.slip = a[9]
	r.edge = clampf(a[10], -1.0, 1.0)
	r.side = a[11]
	r.load = a[12]
	r.air = int(a[13]) & 1
	goofy[i] = int(a[13]) & 4 != 0
	out[i] = int(a[13]) & 8 != 0
	r.down = 0.5 if int(a[13]) & 2 else 0.0
	if was and not r.air:
		r.landed = 3.0
	elif r.air and not was:
		r.air_time = 0.0
		r.popped = 1.0
	if a[14] > 0.0 and times[i] == 0.0:
		times[i] = a[14]


## A FAR rider between two words: on along their speed, and gently onto where they really are.
func _carry(i: int, dt: float) -> void:
	var r := riders[i]
	if r.air:
		r.air_time += dt
	if _told[i] == 0.0:
		return
	var age := clampf(clock - _told[i], 0.0, STALE)
	var to := _aim[i] + r.vel * age
	if r.air:
		to.y -= 0.5 * Rider.G * age * age
	if age < STALE:
		r.pos += r.vel * dt
	r.pos = r.pos.lerp(to, 1.0 - exp(-9.0 * dt)) if r.pos.distance_to(to) < 8.0 else to
	var y := course.height(r.pos.x, r.pos.z)
	r.pos.y = maxf(r.pos.y, y) if r.air else y
	r._normal = course.normal(r.pos.x, r.pos.z)
	var q := course.locate(r.pos.x, r.pos.z, r.s)
	r.s = q.x
	r.u = q.y


## Call after the step's drawing: what a word brought is news for one step only.
func settle() -> void:
	for i in SEATS:
		if not here(i):
			riders[i].landed = 0.0
			riders[i].popped = 0.0
