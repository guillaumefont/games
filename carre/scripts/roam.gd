class_name Roam
extends Node3D
## Loose on the mountain: the rider, the camera high behind them, lifts, challenges, avalanches and the
## few other people out today. `Game` hands over to this and takes back for a cross race.

enum { RIDE, LIFT, MAP }

const HOME := Vector2(-168, 1450)     # where a day starts: by the top of the summit lift
const HOME_WAY := 1.0                 # looking down the ridge, at the first flags
const MAP_AT := Vector3(-215, -260, -190)
const MAP_FROM := MAP_AT + Vector3(-820, 3900, -4300)
const MAP_VIEW := 0.455               # tan of half the map's field of view, all of it in sight
const MAP_ZOOM := 4.0
const SAFE := 60.0                    # the edge of the world is this far from the edge of the map
const FRIENDS := 3
const SLOW_LIFT := 7.0                # s on the chair

var cutout := Cutout.new()
var traffic := Traffic.new()
var rails := Rails.new()
var map_zoom := 1.0
var map_off := Vector2.ZERO           # where the map is dragged to, as a tangent off its middle
var _zoom_now := 1.0
var _off_now := Vector2.ZERO
var game: Game
var mountain: Mountain
var resort: Resort
var rider: RoamRider
var body: RiderBody
var slide: Avalanche
var tasks: Challenges
var hud: RoamHud
var active := false
var resting := false                  # standing at the start until the first thumb
var state := RIDE
var friends: Array[RoamRider] = []
var guides: Array[Guide] = []
var autoplay: Guide                   # tests, tools and CARRE_AUTOPLAY=1
var auto_pop := false                 # and its jumps

# what the day has brought, for the HUD
var learnt := 0                       # how many of the first hints are done
var airs := 0

var _acc := 0.0
var _from := Vector3.ZERO
var _friend_from: Array[Vector3] = []
var _yaw := 0.0
var _cam_at := Vector3.ZERO
var _back := 15.0
var _shake := 0.0
var _roll := 0.0
var _chased := 0.0                    # an avalanche is close behind, 0 .. 1
var _spinning := false                # the thumb came down in the air: it turns the rider
var _was_up := true
var _trick := 0.0                     # points of the last landing
var _lift: Resort.Lift
var _lift_t := 0.0
var _fade := 0.0
var _after := Callable()
var _odd := false
var _down_for := 0.0
var _look_round := 0
var last_run := ""                      # the run ridden last
var sluff := Sluff.new()
var huts := Huts.new()
var _swept := false
var _here := ""                       # the place last named
var _net_from := Vector2.INF
var _net_side := 0.0
var _net_s := 0.0
var _t := 0.0


func setup(g: Game) -> void:
	game = g
	mountain = g.mountain
	resort = g.resort
	rider = RoamRider.new(mountain)
	body = RiderBody.new()
	body.seat = 1
	body.jacket_color = Race.COLORS[1]
	body.board_color = Race.BOARDS[1]
	add_child(body)
	for i in FRIENDS:
		friends.append(RoamRider.new(mountain))
		guides.append(Guide.new())
		_friend_from.append(Vector3.ZERO)
	slide = Avalanche.new()
	add_child(slide)
	slide.setup(mountain, g.snow.trail)
	tasks = Challenges.new()
	add_child(tasks)
	tasks.setup(mountain)
	add_child(huts)
	huts.setup(mountain)
	add_child(rails)
	rails.setup(mountain)
	rider.rails = rails
	add_child(traffic)
	traffic.setup(mountain)
	add_child(cutout)
	cutout.setup(mountain)
	hud = RoamHud.new()
	add_child(hud)
	hud.setup(self)
	visible = false
	hud.visible = false


func open(at := Vector2.INF, way := 0.0, v := 0.0) -> void:
	active = true
	visible = true
	hud.visible = true
	state = RIDE
	game.sfx.start()
	if at == Vector2.INF:
		at = HOME
		way = HOME_WAY
	for b in game.bodies:
		b.visible = false
	drop(at, way, v)
	resting = v == 0.0
	for i in FRIENDS:
		_send(i, true)


## Off to the cross: the course has its own rules, camera and screens.
func close() -> void:
	active = false
	visible = false
	hud.visible = false
	slide.clear()
	tasks.stop()


## Puts the rider somewhere, ready to go.
func drop(at: Vector2, way: float, v := 0.0) -> void:
	resting = false
	rider.put(Vector3(at.x, 0, at.y), way, v)
	_from = rider.pos
	_yaw = way
	_cam_at = Vector3.ZERO
	_acc = 0.0
	_spinning = false
	body.reset()
	game.snow.reset()
	game.powder.clear()
	slide.clear()
	sluff.clear()
	hud.no_card()
	_down_for = 0.0
	tasks._last = rider.pos


func frame(dt: float) -> void:
	_t += dt
	if _fade > 0.0 or _after.is_valid():
		if _after.is_valid():
			_fade = minf(_fade + dt * 4.0, 1.0)
			if _fade >= 1.0:
				var f := _after
				_after = Callable()
				f.call()
		else:
			_fade = maxf(_fade - dt * 2.6, 0.0)
	match state:
		MAP:
			_over_the_map(dt)
		LIFT:
			_ride_lift(dt)
		RIDE:
			_acc = minf(_acc + dt, 0.1)
			while _acc >= Game.STEP and state == RIDE and active:
				_acc -= Game.STEP
				step()
	if active:
		draw_frame(dt)


## Goes dark, does it, and comes back.
func cut(what: Callable) -> void:
	if not _after.is_valid():
		_after = what


# --- a step of riding

func step() -> void:
	const DT := Game.STEP
	if resting:
		resting = not (game.thumb_down() or game.keyed() or autoplay)
		game.take_lift()
		_friends(DT)
		game.powder.tick(DT)
		return
	_from = rider.pos
	var held := game.thumb_down() or autoplay != null
	var pop := game.take_lift() or auto_pop
	auto_pop = false
	if game.take_drop() and rider.air:
		_spinning = true
	if not rider.air or not game.thumb_down() and not game.keyed():
		_spinning = false
	if game.keyed() and rider.air and rider.air_time > 0.1:
		_spinning = true
	var steer := autoplay.steer(rider) if autoplay else game.steer_thumb()
	rider.twist = steer if _spinning else 0.0
	rider.scoot = held or game.keyed()
	game._settle_thumb(DT)
	var f := slide.at(rider.pos)
	rider.flooded = f[0]
	rider.flood = f[1]
	rider.trod = 0.0 if rider.air else clampf(-game.snow.dent_at(rider.pos.x + sin(rider.dir) * 0.8, rider.pos.z - cos(rider.dir) * 0.8) / maxf(rider.depth() * 0.5, 0.03), 0.0, 1.0)
	rider.step(DT, steer if not rider.air else 0.0, pop, game.press())
	_nets()
	if slide.feel(rider, DT):
		_swept = false
		hud.shout("AVALANCHE!", "Get out of its way")
		game.sfx.crack()
		game._vibrate(300, 0.9)
		_shake = 1.0
	slide.step(DT)
	if rider.rail == null:
		game.powder.from(rider, DT)
	_throw()
	sluff.step(DT, mountain, game.snow.trail, game.powder)
	game.powder.tick(DT)
	body.pose(rider, rider.pos, DT)
	if (rider.speed > 0.3 or rider.air) and rider.rail == null:
		game.snow.press(rider)
	_friends(DT)
	game.sfx.ride(rider, DT, true)
	game.sfx.rumble(slide.moving if slide.active else 0, slide.middle.distance_to(rider.pos))
	_knocks()
	_tasks(DT)
	_where()
	_learn(steer)
	var hut := huts.visit(rider.pos) if tasks.on == null and rider.down <= 0.0 else null
	if hut:
		hut.been = true
		hud.shout(hut.name, "%s on the terrace.  %d of %d places visited" % [hut.warm, huts.seen(), huts.all.size()])
		game._save()
	var l := resort.at_foot(rider.pos)
	if l and tasks.on == null and rider.down <= 0.0 and _fade == 0.0:
		board(l)
	elif not mountain.inside(rider.pos.x, rider.pos.z, SAFE):
		hud.shout("END OF THE MAP", "Back to the lift")
		cut(func() -> void: _to_lift())
	game._rumble_step(rider, DT)


func _knocks() -> void:
	if rider.landed > 2.0:
		_shake = maxf(_shake, clampf(rider.landed / 11.0, 0.0, 1.0))
		game._vibrate(int(12 + rider.landed * 3.0))
	if rider.hit != "":
		_shake = 1.0
		game._vibrate(90)
		game.sfx.thump(1.0, 0.8 if rider.hit == "tree" else 1.1)
		if tasks.on and tasks.on.kind == Challenges.PARK:
			tasks.score = maxf(tasks.score - 200.0, 0.0)
		hud.fallen()
	if rider.landed_air > 0.55 and rider.down <= 0.0:
		_landing()
	if rider.slid > 1.0:
		_slid()
	if rider.down > 0.0 and rider.flooded > 0.3 and not _swept:
		_swept = true
		hud.shout("SWEPT AWAY", "")
		hud.fallen()
	if rider.flooded > 0.5 and rider.down <= 0.0 and rider.speed > 4.0:
		_down_for += Game.STEP
		if _down_for > 0.6:
			rider._crash("snow")
			_down_for = 0.0
			hud.fallen()
	else:
		_down_for = 0.0


## A jump that was held: what it was worth.
func _landing() -> void:
	airs += 1
	var turns := absi(int(rider.landed_spin))
	_trick = rider.landed_far * 6.0 + turns * 180.0 + turns * maxi(turns - 1, 0) * 60.0 + rider.landed_air * 60.0
	var words := []
	if turns > 0:
		words.append("%d" % (turns * 180))
	if rider.landed_drop > 7.0 and rider.landed_far < rider.landed_drop * 3.0:
		words.append("%d m drop" % roundi(rider.landed_drop))
	elif rider.landed_far > 12.0:
		words.append("%d m" % roundi(rider.landed_far))
	if words.size() > 0:
		hud.trick("  ".join(words), roundi(_trick))
	if tasks.on and tasks.on.kind == Challenges.PARK:
		tasks.score += _trick
	if tasks.on and tasks.on.kind == Challenges.AIR and rider.landed_far > 15.0:
		_finished(rider.landed_far)


## The end of a slide on a box or a rail.
func _slid() -> void:
	game.sfx.thump(0.4, 2.4)
	var across := rider.slid_turn > 1.0
	var worth := rider.slid * (14.0 if across else 9.0) * (1.4 if rider.slid_on == "Rail" else 1.0)
	hud.trick("%d m %s%s" % [roundi(rider.slid), rider.slid_on.to_lower(), " across" if across else ""], roundi(worth))
	if tasks.on and tasks.on.kind == Challenges.PARK:
		tasks.score += worth


## Snow knocked out of branches, chips of rock, and the bow wave of deep snow.
func _throw() -> void:
	var p := game.powder
	if rider.brushed > 0.1:
		p.burst(rider.pos + Vector3(0, 1.8, 0), rider.vel * 0.2 + Vector3(0, -0.4, 0), 2, 1.1, 0.5, 1.3, 0.9)
	if rider.hit == "tree":
		p.burst(rider.pos + Vector3(0, 3.0, 0), Vector3(0, -1.0, 0), 70, 1.6, 0.6, 1.8, 0.85)
	elif rider.hit != "":
		p.burst(rider.pos + Vector3(0, 0.4, 0), rider.vel * 0.5 + Vector3(0, 2.0, 0), 50, 2.4, 0.6, 1.4, 0.85)
	# a hard turn on a steep face sends the loose snow running
	var steep := 1.0 - rider.normal().y
	if not rider.air and rider.down <= 0.0 and rider.snow.g > 0.35 and steep > 0.10 and rider.speed > 6.0:
		var bite := clampf(absf(rider.side) / RoamRider.HOLD, 0.0, 1.0) + rider.landed * 0.4
		if randf() < 0.30 * bite * rider.snow.g:
			var away := Vector2(cos(rider.dir), sin(rider.dir)) * -signf(rider.side)
			sluff.start(rider.pos + Vector3(away.x, 0, away.y) * randf_range(0.4, 1.0), Vector2(rider.vel.x, rider.vel.z) * 0.35 + away * randf_range(1.0, 3.5))
	if not rider.air and rider.down <= 0.0 and rider.snow.g > 0.25 and rider.speed > 5.0:
		var k := rider.snow.g * smoothstep(5.0, 16.0, rider.speed)
		var f := Vector3(sin(rider.dir), 0, -cos(rider.dir))
		for s: float in [-1.0, 1.0]:
			if randf() < 0.65 * k:
				var out := f.cross(Vector3.UP) * s
				p.puff(rider.pos + f * 0.6 + out * 0.25, rider.vel * 0.72 + out * randf_range(0.8, 2.2) + Vector3(0, randf_range(0.8, 2.6) * k, 0),
					randf_range(0.10, 0.34), randf_range(0.5, 1.0), randf_range(0.0, 0.9))


# --- the cross's nets, from outside

## The nets on the outside of slalom turns hold a rider as the cross's do.
func _side_nets() -> void:
	var now := Vector2(rider.pos.x, rider.pos.z)
	var was := _net_from
	_net_from = now
	if now.distance_to(was) > 5.0 or rider.down > 0.0 or rider.pos.y - mountain.height(now.x, now.y) > Rider.NET_HIGH:
		return
	for net in tasks.nets:
		if net[0].distance_squared_to(now) > 3600.0:
			continue
		for i in net.size() - 1:
			if Geometry2D.segment_intersects_segment(was, now, net[i], net[i + 1]) == null:
				continue
			var o := (net[i + 1] - net[i]).normalized().orthogonal()
			if o.dot(now - was) < 0.0:
				o = -o
			_net_from = was - o * 0.1
			rider.pos = mountain.on(_net_from.x, _net_from.y)
			_caught(Vector3(o.x, 0, o.y))
			return


func _caught(out: Vector3) -> void:
	var into := rider.vel.dot(out)
	if into <= 0.0:
		return
	rider.netted = into
	rider.vel -= out * into * 1.2
	rider.speed = rider.vel.length()
	rider.dir = atan2(rider.vel.x, -rider.vel.z)
	if into > 6.0:
		rider._crash("net")


func _nets() -> void:
	_side_nets()
	var c := game.course
	var p := rider.pos
	if p.x < c.x0 + 4 or p.x > c.x0 + c.nx - 5 or p.z > 6.0 or p.z < c.at(c.cz, c.finish + 30.0) or c.past(p.x, p.z) > 9.0:
		_net_side = 0.0
		return
	if _net_side == 0.0:
		_net_s = 0.0
		while _net_s < c.length and c.at(c.cz, _net_s) > p.z:
			_net_s += 4.0
	var q := c.locate(p.x, p.z, _net_s)
	_net_s = q.x
	var over := absf(q.y) - c.net(q.x, signf(q.y))
	var now := signf(over)
	if _net_side != 0.0 and now != _net_side and rider.pos.y - mountain.height(p.x, p.z) < Rider.NET_HIGH and rider.down <= 0.0:
		var h := c.at(c.ch, q.x)
		var out := Vector3(cos(h), 0, sin(h)) * signf(q.y) * now
		rider.pos -= out * (absf(over) + 0.05)
		if not rider.air:
			rider.pos.y = mountain.height(rider.pos.x, rider.pos.z)
		_caught(out)
		return
	_net_side = now


# --- challenges

func _tasks(dt: float) -> void:
	var c := tasks.crossed(rider.pos)
	if c and rider.down <= 0.0:
		if c.kind == Challenges.CROSS:
			cut(func() -> void:
				close()
				game.enter_cross())
			return
		tasks.begin(c)
		hud.shout(c.name.to_upper(), c.what)
		game.sfx.beep(true)
		if c.kind == Challenges.SLIDE:
			slide.clear()
			slide.release(rider.pos, 50.0)
			game.sfx.crack()
			_shake = 0.8
	if tasks.on == null:
		return
	var on := tasks.on
	var home := tasks.step(rider.pos, dt)
	if tasks.passed > 0:
		game.sfx.beep(false)
		if not tasks.gaps.is_empty():
			hud.gap(tasks.gaps[-1])
	elif tasks.passed < 0:
		hud.trick("Missed: +%d s" % roundi(Challenges.MISS))
		game._vibrate(60)
	if home:
		_finished(tasks.score if on.kind == Challenges.PARK else tasks.clock)
	elif tasks.lost():
		_failed("Off the run")
	elif on.kind == Challenges.SLIDE and rider.hit == "snow":
		_failed("It caught you")
	elif on.kind == Challenges.AIR and (tasks.clock > 25.0 or rider.hit != ""):
		_failed("No jump" if rider.hit == "" else "You fell")


func _finished(result: float) -> void:
	var c := tasks.on
	var r := tasks.settle(c, result)
	tasks.stop()
	hud.result(c, result, r[0], r[1])
	game.sfx.beep(true)
	game._save()


func _failed(why: String) -> void:
	var c := tasks.on
	tasks.stop()
	hud.result(c, -1.0, -1, false, why)


## Up from a fall without waiting.
func get_up() -> void:
	if rider.down > 0.0:
		rider.speed = minf(rider.speed, 4.0)
		rider.rise()


## Back to the top of the run last ridden.
func to_the_top(run: String) -> void:
	for p: Dictionary in mountain.info.pistes:
		if p.name == run:
			cut(func() -> void:
				var a := Vector2(p.line[1][0], p.line[1][1])
				var b := Vector2(p.line[5][0], p.line[5][1])
				tasks.stop()
				if state == MAP:
					close_map()
				drop(a, atan2(b.x - a.x, a.y - b.y), 1.0))


## The lift near enough to be offered: close by, or a way off once the rider has slowed down.
func lift_near() -> Resort.Lift:
	if state != RIDE or tasks.on or rider.down > 0.0 or resting:
		return null
	var l := resort.near(rider.pos)
	var far := Vector2(l.bottom.x - rider.pos.x, l.bottom.z - rider.pos.z).length()
	return l if far < lerpf(320.0, 150.0, smoothstep(4.0, 9.0, rider.speed)) else null


## Back up at a challenge's flags.
func again(c: Challenges.One) -> void:
	cut(func() -> void:
		var back := Vector2(c.start.x, c.start.z) - c.way * 16.0
		drop(back, atan2(c.way.x, -c.way.y), 2.0))


# --- lifts

func board(l: Resort.Lift) -> void:
	state = LIFT
	_lift = l
	_lift_t = 0.0
	hud.shout(l.name, "Tap to skip the ride" if tasks.medals() < 3 else "")


func _ride_lift(dt: float) -> void:
	_lift_t += dt
	if game.take_drop() and _lift_t > 0.8 or _lift_t > SLOW_LIFT:
		var l := _lift
		cut(func() -> void: _step_off(l))
	game.take_lift()
	_lift.ridden = _along_lift()
	game.sfx.hush(dt)


func _step_off(l: Resort.Lift) -> void:
	var at := Vector2(l.top.x, l.top.z)
	# down the nearest run from here
	var way := atan2(l.bottom.x - l.top.x, -(l.bottom.z - l.top.z))
	var best := 70.0
	for p: Dictionary in mountain.info.pistes:
		var d := Vector2(p.line[0][0], p.line[0][1]).distance_to(at)
		if d < best:
			best = d
			var on := Vector2(p.line[4][0], p.line[4][1]) - at
			way = atan2(on.x, -on.y)
	state = RIDE
	l.ridden = -1.0
	drop(at + Vector2(sin(way), -cos(way)) * 9.0, way, 2.5)
	for i in FRIENDS:
		_send(i, true)


## Where the rider sits on the chair now.
func _seat() -> Vector3:
	var p := _lift.at(_along_lift() - (Resort.TOW if _lift.drag else 0.0)) + _lift.across * _lift.wide()
	return mountain.on(p.x, p.z) if _lift.drag else p


func _along_lift() -> float:
	return minf(10.0 + _lift_t * 11.0 + maxf(_lift_t - 1.5, 0.0) * 14.0, _lift.length - 6.0)


func _to_lift() -> void:
	var best := INF
	var at: Resort.Lift
	for l in resort.lifts:
		var d := l.bottom.distance_to(rider.pos)
		if d < best:
			best = d
			at = l
	tasks.stop()
	state = RIDE
	drop(Vector2(at.bottom.x, at.bottom.z) + Vector2(0, 40), 0.0, 1.0)


# --- the others

## Puts a friend on a run near the player, where they won't be seen appearing.
func _send(i: int, anywhere := false) -> void:
	var g := guides[i]
	var best := INF
	var run: Dictionary
	for p: Dictionary in mountain.info.pistes:
		for q in p.line:
			var d := Vector2(q[0], q[1]).distance_to(Vector2(rider.pos.x, rider.pos.z)) + absf(hash([p.name, i]) % 60)
			if d < best:
				best = d
				run = p
	g.line = Guide.new(run.line).line
	g.find(rider.pos)
	g.at = clampi(g.at + (randi_range(3, 9) + 5 * i if anywhere else randi_range(-12, -6)), 1, g.line.size() - 3)
	g.swing = 3.0 + 2.5 * i
	var a := g.line[g.at]
	var way := g.line[g.at + 1] - a
	friends[i].put(Vector3(a.x + i * 2.0 - 2.0, 0, a.y), atan2(way.x, -way.y), 5.0)
	friends[i].pace = 2.6 + 0.9 * i
	_friend_from[i] = friends[i].pos


func _friends(dt: float) -> void:
	_odd = not _odd
	for i in FRIENDS:
		var f := friends[i]
		_friend_from[i] = f.pos
		var far := f.pos.distance_to(rider.pos)
		if far > 330.0 or guides[i].done():
			if far > 90.0:
				_send(i)
			elif guides[i].done():
				f.speed = move_toward(f.speed, 0.0, 6.0 * dt)
			continue
		f.step(dt, guides[i].steer(f))
		Rider.meet(rider, f, 0.5, 0.5)
		if far < 120.0:
			game.powder.from(f, dt, 0.35)
			game.bodies[_seat_of(i)].pose(f, f.pos, dt)
			if (i % 2 == 0) == _odd:
				game.snow.press(f, rider)


static func _seat_of(i: int) -> int:
	return [0, 2, 3][i]


# --- names of places, and the first minutes

func _where() -> void:
	_look_round = (_look_round + 1) % 20
	if _look_round != 0 or tasks.on or rider.speed < 3.0:
		return
	var g := rider.snow
	var name_ := ""
	if g.b > 0.7:
		var p := Vector2(rider.pos.x, rider.pos.z)
		for run: Dictionary in mountain.info.pistes:
			for q in run.line:
				if absf(q[0] - p.x) < 14.0 and absf(q[1] - p.y) < 14.0:
					name_ = run.name
	if name_ != "":
		last_run = name_
	if name_ != "" and name_ != _here:
		_here = name_
		hud.place(name_)


## What to do, said when it is time to do it, and gone once done.
func _learn(steer: float) -> void:
	match learnt:
		0:
			if game.thumb_down() or game.keyed() or autoplay:
				learnt = 1
		1:
			if absf(steer) > 0.3 and rider.speed > 4.0:
				learnt = 2
		2:
			if rider.air_time > 0.2 and rider._sprung > 0.0 and rider.air:
				learnt = 3
				game._save()
		3:
			if rider.landed_spin != 0.0 or airs > 6:
				learnt = 4
				game._save()


# --- drawing

func draw_frame(dt: float) -> void:
	var k := clampf(_acc / Game.STEP, 0.0, 1.0)
	var at := _from.lerp(rider.pos, k)
	if state == RIDE or state == MAP:
		var sink := 0.0 if rider.air else rider.sunk
		body.goofy = game.goofy != rider.switched
		body.visible = true
		body.pose(rider, at - rider.normal() * sink, 0.0)
	else:
		at = _seat()
		if _lift.drag:                           # pulled along on the board
			var way := _lift.top - _lift.bottom
			rider.put(at, atan2(way.x, -way.z), 4.0)
			body.pose(rider, rider.pos, dt)
		else:
			body.sit(at - Vector3(0, 3.12, 0), atan2(_lift.across.z, _lift.across.x), dt)
	for i in FRIENDS:
		var b := game.bodies[_seat_of(i)]
		var f := friends[i]
		b.visible = active and state == RIDE and f.pos.distance_to(rider.pos) < 260.0
		if b.visible:
			b.pose(f, _friend_from[i].lerp(f.pos, k) - f.normal() * (0.0 if f.air else f.sunk), 0.0)
	match state:
		RIDE:
			_camera(at, dt)
		LIFT:
			_lift_camera(at, dt)
	game.snow.ahead = Vector2(sin(_yaw), -cos(_yaw))
	game.snow.draw(at if state != LIFT else _lift.bottom)
	game.snow.look(game.cam)
	resort.tick(dt, game.cam.position)
	if state != MAP:
		traffic.tick(dt, at)
	hud.refresh(dt)


## High behind the rider and looking down past them, swung a little towards where they go but mostly down
## the mountain: the slope ahead is what you play with.
func _camera(at: Vector3, dt: float) -> void:
	var fast := smoothstep(5.0, 25.0, rider.speed)
	var n := mountain.normal(rider.pos.x + sin(rider.dir) * 8.0, rider.pos.z - cos(rider.dir) * 8.0)
	var steep := Vector2(n.x, n.z).length()
	var fall := atan2(n.x, -n.z)
	var want := lerp_angle(rider.dir, fall, 0.45 * smoothstep(0.08, 0.35, steep) * smoothstep(PI, PI * 0.5, absf(wrapf(fall - rider.dir, -PI, PI))))
	if rider.down <= 0.0 and (rider.speed > 1.0 or _cam_at == Vector3.ZERO):
		_yaw = lerp_angle(_yaw, want, 1.0 - exp(-(1.6 + 1.2 * fast) * dt)) if _cam_at != Vector3.ZERO else want
	var f := Vector3(sin(_yaw), 0, -cos(_yaw))
	var high := clampf(rider.pos.y - mountain.height(rider.pos.x, rider.pos.z), 0.0, 14.0)
	_back = lerpf(_back, lerpf(13.0, 11.5, fast) + high * 0.5, 1.0 - exp(-2.5 * dt))
	var up := lerpf(12.0, 9.8, fast) + high * 0.35
	# with an avalanche behind, high enough and far enough back to see it come
	var chased := 0.0
	if slide.active:
		var behind := (at - slide.front).dot(f)
		chased = smoothstep(-10.0, 5.0, behind) * smoothstep(150.0, 90.0, behind) * smoothstep(20.0, 60.0, slide.moving)
	_chased = lerpf(_chased, chased, 1.0 - exp(-1.6 * dt))
	up += 15.0 * _chased
	var spot := at - f * (_back + 9.0 * _chased)
	spot.y = maxf(at.y + up, mountain.height(spot.x, spot.z) + 4.2)
	var mid := at.lerp(spot, 0.5)
	spot.y = maxf(spot.y, 2.0 * (mountain.height(mid.x, mid.z) + 2.0) - at.y)      # nothing in between
	if _cam_at == Vector3.ZERO:
		_cam_at = spot
	_cam_at.x = spot.x
	_cam_at.z = spot.z
	_cam_at.y = lerpf(_cam_at.y + rider.vel.y * dt, spot.y, 1.0 - exp(-5.0 * dt))
	_shake = maxf(_shake - dt * 2.2, 0.0)
	var near_slide := 0.0
	if slide.active:
		near_slide = clampf(1.0 - slide.middle.distance_to(rider.pos) / 160.0, 0.0, 1.0) * clampf(slide.moving / 200.0, 0.0, 1.0)
	var j := (0.016 * fast * fast + 0.05 * rider.scraped) * (0.0 if rider.air else 1.0) + 0.18 * _shake * _shake + 0.09 * near_slide
	var cam := game.cam
	cam.position = _cam_at + Vector3(sin(_t * 47.0), sin(_t * 61.0 + 1.0), 0) * j
	var ahead := at + f * (lerpf(3.0, 6.0, fast) - 9.0 * _chased)
	ahead.y = lerpf(at.y, mountain.height(ahead.x, ahead.z), 0.7) + 0.6
	_roll = lerpf(_roll, -rider.side / Rider.GRIP * 0.07, 1.0 - exp(-4.0 * dt))
	cam.look_at(ahead)
	cam.rotate_object_local(Vector3.BACK, _roll)
	cam.fov = lerpf(cam.fov, lerpf(64.0, 82.0, fast), 1.0 - exp(-4.0 * dt))


func _lift_camera(at: Vector3, dt: float) -> void:
	var way := (_lift.top - _lift.bottom).normalized()
	var a := 0.42 + _lift_t * 0.10
	var off := (-way * cos(a) + _lift.across * sin(a)) * lerpf(7.0, 12.0, smoothstep(0.0, 6.0, _lift_t))
	var spot := at + off + Vector3(0, 1.5 + _lift_t * 0.5, 0)
	spot.y = maxf(spot.y, mountain.height(spot.x, spot.z) + 2.0)
	game.cam.position = spot
	game.cam.look_at(at + way * (1.5 + _lift_t * 0.4) - Vector3(0, 1.6, 0))
	game.cam.fov = lerpf(game.cam.fov, 66.0, 1.0 - exp(-4.0 * dt))
	_yaw = atan2(way.x, -way.z)


# --- the map: the mountain itself, from across the valley

func open_map() -> void:
	if state == RIDE and tasks.on == null:
		state = MAP
		cutout.cut(game, true)
		game._touches.clear()
		game._order.clear()
		map_zoom = 1.0
		map_off = Vector2.ZERO
		_zoom_now = 1.0
		_off_now = Vector2.ZERO
		hud.show_map(true)
		_over_the_map(100.0)


func close_map() -> void:
	state = RIDE
	cutout.cut(game, false)
	_cam_at = Vector3.ZERO
	hud.show_map(false)


func _over_the_map(dt: float) -> void:
	game.take_drop()
	game.take_lift()
	var cam := game.cam
	cam.position = MAP_FROM
	cam.look_at(MAP_AT)
	var ease_ := 1.0 - exp(-16.0 * dt)
	_zoom_now = lerpf(_zoom_now, map_zoom, ease_)
	_off_now = _off_now.lerp(map_off, ease_)
	cam.rotation.y -= atan(_off_now.x)
	cam.rotation.x += atan(_off_now.y)
	cam.fov = rad_to_deg(2.0 * atan(MAP_VIEW / _zoom_now))


## Drags the map by `by` pixels on a screen `size` big.
func slide_map(by: Vector2, size: Vector2) -> void:
	var k := 2.0 * MAP_VIEW / size.y / map_zoom
	map_off += Vector2(-by.x, by.y) * k
	_keep_map(size)


## Zooms the map by `times`, and what is under `at` stays there.
func zoom_map(times: float, at: Vector2, size: Vector2) -> void:
	var before := map_zoom
	map_zoom = clampf(map_zoom * times, 1.0, MAP_ZOOM)
	var from := at - size * 0.5
	map_off += Vector2(from.x, -from.y) * 2.0 * MAP_VIEW / size.y * (1.0 / before - 1.0 / map_zoom)
	_keep_map(size)


func _keep_map(size: Vector2) -> void:
	var most := Vector2(size.x / size.y, 1.0) * MAP_VIEW * (1.0 - 1.0 / map_zoom)
	map_off = map_off.clamp(-most, most)


## From the map: to the flags of a challenge, or a lift.
func go_to(where) -> void:
	var c := where as Challenges.One
	var l := where as Resort.Lift
	if where is Dictionary:
		to_the_top(where.name)
		return
	cut(func() -> void:
		close_map()
		if where is Huts.Hut:
			var h: Huts.Hut = where
			drop(Vector2(h.terrace.x, h.terrace.z) + h.way * 9.0, atan2(h.way.x, -h.way.y), 1.5)
		elif c:
			drop(Vector2(c.start.x, c.start.z) - c.way * 16.0, atan2(c.way.x, -c.way.y), 1.5)
		else:
			_step_off(l))
