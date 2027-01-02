class_name Roam
extends Node3D
## Loose on the mountain: the rider, the camera high behind them, lifts, challenges and the
## few other people out today.

enum { RIDE, LIFT, MAP, SHOW}          # SHOW: a lift that has just opened
enum { GLIDE, UP, RISE, OFF }          # on a lift: in under the roof, up on the chair, in under the roof at the top, out to the view

const DAY_LASTS := 1100.0              # s of riding from dawn to dusk
const AHEAD := 14.0                    # m past the end of a lift where they are left standing
const HOME := Vector2(-380, 1214)     # where a day starts: at the back of the summit, well away from every edge, so that
const HOME_LOW := Vector2(-632, 193)     # until the lift to it runs: on L'Épaule, above the first two runs
const HOME_WAY := 0.0                 # the runs are ahead and to each side, to choose from (Guillaume, 2026-12-29)
const MAP_AT := Vector3(448, -260, -330)
const MAP_FROM := MAP_AT + Vector3(-140, 6400, -3300)
const MAP_VIEW := 0.64               # tan of half the map's field of view, all of it in sight
const MAP_ZOOM := 4.0
const SAFE := 60.0                    # the edge of the world is this far from the edge of the map
const FRIENDS := 3
const BACK := 25.0                    # m from the rider back to the camera
const JACKETS := [Color("2f6fe0"), Color("2f9e57"), Color("d8459b")]
const BOARDS := [Color("f7f2e4"), Color("e0523a"), Color("3a4dbb")]
const SHOW_FOR := 3.2                   # s each of the two pictures of a newly opened lift lasts
const THERE := 16.0                   # m from the marker that is there
const SIT_PACE := 2.4
const UP_FOR := 5.5                   # s going up before the way is cut short, to the last few metres

var cutout := Cutout.new()
var traffic := Traffic.new()
var queues := Queues.new()
var boards := Boards.new()
var groomers := Groomers.new()
var rails := Rails.new()
var map_zoom := 1.0
var map_off := Vector2.ZERO           # where the map is dragged to, as a tangent off its middle
var _zoom_now := 1.0
var _off_now := Vector2.ZERO
var game: Game
var mountain: Mountain
var resort: Resort
var rider: Rider
var body: RiderBody
var tasks: Challenges
var hud: RoamHud
var resting := false                  # standing at the start until the first thumb
var state := RIDE
var friends: Array[Rider] = []
var friend_bodies: Array[RiderBody] = []
var guides: Array[Guide] = []
var autoplay: Guide                   # tests and tools
var auto_pop := false                 # and its jumps

# what the day has brought, for the HUD
var pushed := 0                       # swings of the thumb that pushed them along the flat
var learnt := 0                       # how many of the first hints are done
var airs := 0
var _uphill := 0.0
var _down := 0.0                      # how far the camera has come down with the speed
var _high := 0.0                      # m over the snow at most, on the wing
var floats := 0                       # and of those since the thumb decides how far (2027-01-01): told how the first few times
var flights := 0                      # landed on their feet from

var _acc := 0.0
var _from := Vector3.ZERO
var _friend_from: Array[Vector3] = []
var _next_send := 0.0
var _next_look := 0.0
var _yaw := 0.0
var _cam_at := Vector3.ZERO
var _back := BACK
var _shake := 0.0
var _roll := 0.0
var _swipe := Vector2.ZERO            # where the thumb came down in this air
var _swipe_t := INF                   # and how long ago (s): a swipe is one quick stroke, or none
var _ask := Vector2.ZERO              # the turn it asked for, until it is lifted
var _was_up := true
var _trick := 0.0                     # points of the last landing
var _lift: Resort.Lift
var offered: Resort.Lift              # the one they are close to
var wanted: Resort.Lift               # and have asked to be taken up by
var _lift_t := 0.0                    # since the step of the ride under way began
var _shone := []                        # the light the shaders have been told of
var _boarding := GLIDE
var _seats: Mesh
var _bar: ArrayMesh
var _cabins: Mesh
var _waiting: Challenges.One           # the cross whose others stand at the gate, or race down it
var _own_bar := ShaderMaterial.new()   # a drag lift's, its rope as long as it has to be
var _own := MeshInstance3D.new()       # the chair they sit on: the others are gone before the very end of the cable
var _chair := 0                       # which one it is: gaps ahead of the cable's mark
var _path := []                       # gliding in and out: [from, to, tangent, tangent], in x and z
var _path_s := 0.0                    # s it takes
var _chair_far := 0.0                 # m the chair had to come when they rode in, and the seconds it takes
var _chair_in := 1.0
var _cam_from := Transform3D.IDENTITY # where the camera comes from, while it changes from one way of looking to another
var _cam_mix := 0.0
var _fade := 0.0
var marker := Vector3.INF             # the place picked on the map, INF for none
var marker_name := ""
var _beam: MeshInstance3D
var _after := Callable()
var _odd := false
var _look_round := 0
var last_run := ""                      # the run ridden last
var sluff := Sluff.new()
var huts := Huts.new()
var picnics := Picnics.new()
var spans := Spans.new()
var roads := Roads.new()
var _low := 0.0                       # how far down the camera has come to follow under a bridge
var cornices := Cornices.new()
var furniture := Furniture.new()
var tops := Tops.new()
var progress := Progress.new()
var _show_t := 0.0                     # since a new lift began to be shown
var _shown: Resort.Lift
var flakes := Flakes.new()
var birds := Birds.new()
var _here := ""                       # the place last named
var _t := 0.0
var _sunny := 1.0
var _area := ""                       # the part of the mountain they are in
var _mist_to := 0.0
var _mist := 0.0
var day_at := 0.1                     # days gone by


func setup(g: Game) -> void:
	game = g
	mountain = g.mountain
	resort = g.resort
	_seats = Resort._chair()
	_cabins = Resort._cabin()
	_bar = Resort.tow_bar()
	_own_bar.shader = Resort._going_shader
	_own_bar.set_shader_parameter("gap", 1.0)
	_own.mesh = _seats
	_own.material_override = Resort._painted()
	_own.visible = false
	_own.layers |= Figure.LAYER
	add_child(_own)
	rider = Rider.new(mountain)
	body = RiderBody.new()
	body.seat = 1
	add_child(body)
	for i in FRIENDS:
		var b := RiderBody.new()
		b.seat = [0, 2, 3][i]
		b.jacket_color = JACKETS[i]
		b.board_color = BOARDS[i]
		add_child(b)
		if i == 1:                               # one of them is on skis
			b.wear(Rider.SKIS)
		friend_bodies.append(b)
		friends.append(Rider.new(mountain))
		friends[i].kit = friend_bodies[i].kit
		guides.append(Guide.new())
		_friend_from.append(Vector3.ZERO)
	tasks = Challenges.new()
	add_child(tasks)
	tasks.setup(mountain)
	add_child(huts)
	huts.setup(mountain)
	add_child(picnics)
	picnics.setup(mountain, resort)
	add_child(furniture)
	furniture.setup(mountain, resort)
	add_child(cornices)
	cornices.setup(mountain)
	cornices.look.set_shader_parameter("lit_map", game.snow.mats[0].get_shader_parameter("lit_map"))
	add_child(spans)
	spans.setup(mountain, cornices.look)
	add_child(roads)
	roads.setup(mountain)
	add_child(tops)
	tops.setup(mountain, resort, tasks.all)
	tasks.fence(Fences.new(mountain, tasks, tops).nets)
	add_child(progress)
	progress.setup(resort, tasks)
	_beam = _light_beam()
	add_child(_beam)
	add_child(flakes)
	add_child(birds)
	add_child(rails)
	rails.setup(mountain)
	rider.rails = rails
	add_child(traffic)
	traffic.setup(mountain)
	add_child(queues)
	queues.setup(mountain, resort, traffic)
	add_child(boards)
	boards.setup(mountain, resort, queues, tops.posts)
	add_child(groomers)
	groomers.setup(mountain, resort, game.snow.trail)
	traffic.groomers = groomers
	add_child(cutout)
	cutout.setup(mountain)
	hud = RoamHud.new()
	add_child(hud)
	hud.setup(self)
	game.snow.horizon.watch([resort, huts, tops, tasks])


func home() -> Vector2:
	return HOME if progress.is_open("Le Sommet") else HOME_LOW


## The day starts on the summit, nothing in the way; before they can get there, half way up.
func start() -> void:
	drop(home(), HOME_WAY)
	resting = true
	traffic.scatter(rider.pos)
	for i in FRIENDS:
		_send(i, true)


func put_on(kit: int) -> void:
	rider.kit = kit
	rider.switched = false
	rider.flying = false
	body.wear(kit)


## Puts the rider somewhere, ready to go.
func drop(at: Vector2, way: float, v := 0.0) -> void:
	resting = false
	rider.put(Vector3(at.x, 0, at.y), way, v)
	_from = rider.pos
	_yaw = way
	_cam_at = Vector3.ZERO
	_acc = 0.0
	_swipe_t = INF
	_ask = Vector2.ZERO
	body.reset()
	game.snow.reset()
	game.powder.clear()
	sluff.clear()
	hud.no_card()
	_waiting = null
	tasks._last = rider.pos


func frame(dt: float) -> void:
	game.music.tick(dt, rider.speed if state == RIDE else 0.0, state == RIDE and tasks.on != null)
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
		SHOW:
			_show(dt)
		RIDE:
			_acc = minf(_acc + dt, 0.1)
			while _acc >= Game.STEP and state == RIDE:
				_acc -= Game.STEP
				step()
	draw_frame(dt)
	tasks.sag(rider, dt)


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
	body.folded = false
	var held := game.thumb_down() or autoplay != null
	var pop := game.take_lift() or auto_pop
	auto_pop = false
	var steer := autoplay.steer(rider) if autoplay else game.steer_thumb()
	var press := autoplay.press if autoplay else game.press()
	pop = pop or autoplay != null and autoplay.pop
	var turn := _gesture()
	rider.twist = turn.x
	rider.tumble = turn.y
	rider.scoot = held or game.keyed()
	rider.float_ = (autoplay.hold if autoplay else held) or game.keyed() or Input.is_physical_key_pressed(KEY_SPACE)
	rider.crawl = Rider.CRAWL if tasks.near(rider.pos, 45.0) or Vector2(rider.pos.x, rider.pos.z).distance_to(home()) < 60.0 else 2.0 * Rider.CRAWL
	game._settle_thumb(DT)
	rider.trod = 0.0 if rider.air else clampf(-game.snow.dent_at(rider.pos.x + sin(rider.dir) * 0.8, rider.pos.z - cos(rider.dir) * 0.8) / maxf(rider.depth() * 0.5, 0.03), 0.0, 1.0)
	_to_flags(DT)
	rider.chest = 1.0 if game.goofy == rider.switched else -1.0
	rider.step(DT, steer if not rider.air or rider.flying else 0.0, pop, press if not rider.air or rider.flying else 0.0)
	if rider.rail == null:
		game.powder.from(rider, DT)
	_throw()
	sluff.step(DT, mountain, game.snow.trail, game.powder)
	game.powder.tick(DT)
	body.pose(rider, rider.pos, DT)
	if (rider.speed > 0.3 or rider.air) and rider.rail == null:
		game.snow.press(rider)
	_friends(DT)
	mountain.level = rider.pos.y
	game.sfx.ride(rider, DT, true)
	if rider.skated != 0.0 and autoplay == null:
		pushed += 1
		game._vibrate(14, 0.5)
	_knocks()
	_tasks(DT)
	_where()
	_marked()
	_learn(steer)
	var hut := huts.visit(rider.pos) if tasks.on == null and rider.down <= 0.0 else null
	if hut:
		hut.been = true
		hud.shout(hut.name, "%s on the terrace.  %d of %d places visited" % [hut.warm, huts.seen(), huts.all.size()])
		game._save()
	if progress.news >= 0 and tasks.on == null and rider.speed < 3.0 and not rider.air and rider.down <= 0.0 and not hud._card.visible:
		show_lift(progress.news)
	_offer()
	if wanted and not rider.air and _fade == 0.0 and resort.off_foot(wanted, rider.pos) < Resort.BOARD:
		board(wanted)
	elif not mountain.inside(rider.pos.x, rider.pos.z, SAFE):
		hud.shout("END OF THE MAP", "Back to the lift")
		cut(func() -> void: _to_lift())
	game._rumble_step(rider, DT)


## What the thumb asks for in the air: x right is a spin that way, y up is a front flip, down a back flip. Only a swipe
## does it: put down in the air and drawn across at once, in one stroke. It lasts until the thumb is lifted. A thumb
## that comes down and stays, to be ready for the landing, or slides over to steer, asks for nothing, and neither does
## one that never left the glass (Guillaume, 2026-12-27: it got in the way of plain jumps in a race).
func _gesture() -> Vector2:
	const QUICK := 0.18
	const ACROSS := 150.0                 # 15 mm on a phone
	const ALONG := 110.0
	var fell := game.take_drop()
	if not rider.air or rider.flying:
		_swipe_t = INF
		_ask = Vector2.ZERO
		return Vector2.ZERO
	if game.keyed_air() != Vector2.ZERO:
		return game.keyed_air() if rider.air_time > 0.1 else Vector2.ZERO
	if not game.thumb_down():
		_swipe_t = INF
		_ask = Vector2.ZERO
		return Vector2.ZERO
	if fell:
		_swipe = game.touched
		_swipe_t = 0.0
		_ask = Vector2.ZERO
	if _ask != Vector2.ZERO or _swipe_t > QUICK:
		return _ask
	_swipe_t += Game.STEP
	var by := game.thumb_at() - _swipe
	if absf(by.x) < ACROSS and absf(by.y) < ALONG:
		return Vector2.ZERO
	# mostly along one line is that line, in between is both at once
	var way := by.normalized()
	_ask = Vector2(signf(way.x) if absf(way.x) > 0.38 else 0.0, -signf(way.y) if absf(way.y) > 0.38 else 0.0)
	game._vibrate(18, 0.5)                # felt: it has begun
	return _ask


## The challenge under way, or those whose flags they are coming up to: a run has to be clear before they are through them.
func _races_near(at: Vector3) -> Array:
	if tasks.on != null:
		return [tasks.on]
	return tasks.all.filter(func(c: Challenges.One) -> bool: return c.start.distance_squared_to(at) < 260.0 * 260.0)


func _knocks() -> void:
	if rider.down <= 0.0 and rider.rail == null:
		var car := roads.hit(rider.pos)
		if car != Vector3.INF:
			rider.run_into(car)
		car = groomers.hit(rider.pos)
		if car != Vector3.INF:
			if rider.speed > 4.0:
				rider.run_into(car)
			else:                              # slowly up to one: along it, not through it
				var off := (rider.pos - car) * Vector3(1, 0, 1)
				rider.pos += off.normalized() * 0.12
		if not rider.air:
			rider.pos += queues.aside(rider.pos).limit_length(0.16)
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
	if rider.thud > 1.0:                                 # over once more
		game.sfx.thump(0.35 + 0.05 * rider.thud, 1.25)
		game._vibrate(int(10 + rider.thud * 4.0))
		_shake = maxf(_shake, rider.thud * 0.05)
	if rider.landed_air > 0.55 and rider.down <= 0.0:
		_landing()
	if rider.slid > 1.0:
		_slid()


## A jump that was held: what it was worth.
func _landing() -> void:
	airs += 1
	if rider.flew > 0.0:
		if rider.flew > 2.0 and rider.thrown:
			flights += 1
			floats += 1
			hud.trick("%d m far, %d m up" % [roundi(rider.landed_far), roundi(_high)])
		_high = 0.0
		return
	var turns := absi(int(rider.landed_spin))
	var over := absi(int(rider.landed_flip))
	if turns == 0 and over == 0 and not rider.thrown:
		return                                       # just a hop
	_trick = rider.landed_far * 6.0 + turns * 180.0 + turns * maxi(turns - 1, 0) * 60.0 + over * 420.0 + over * maxi(over - 1, 0) * 200.0 + rider.landed_air * 60.0
	var words := []
	if over > 0:
		words.append(["", "", "double ", "triple "][mini(over, 3)] + ("front flip" if rider.landed_flip > 0.0 else "back flip"))
		words[0] = (words[0] as String).capitalize()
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
	if tasks.on and tasks.on.kind == Challenges.AIR and rider.thrown and rider.landed_far > 15.0:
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
	if rider.thud > 1.0:
		p.burst(rider.pos + Vector3(0, 0.3, 0), rider.vel * 0.5 + Vector3(0, 1.4, 0), 12, 2.4, 0.3, 0.8, 0.8)
	# the air under the wing lifts loose snow when they skim over it
	if rider.flying:
		var up := rider.pos.y - mountain.height(rider.pos.x, rider.pos.z)
		_high = maxf(_high, up)
		if up < 3.0 and rider.tarmac < 0.5 and randf() < 0.6 * (1.0 - up / 3.0):
			p.burst(rider.pos - Vector3(0, up - 0.2, 0) - rider.vel * 0.05, rider.vel * 0.45 + Vector3(0, 0.8, 0), 3, 1.1, 0.35, 1.1, 0.7)
	# a hard turn on a steep face sends the loose snow running
	var steep := 1.0 - rider.normal().y
	if not rider.air and rider.down <= 0.0 and rider.snow.g > 0.35 and rider.tarmac < 0.5 and steep > 0.10 and rider.speed > 6.0:
		var bite := clampf(absf(rider.side) / Rider.HOLD, 0.0, 1.0) + rider.landed * 0.4
		if randf() < 0.30 * bite * rider.snow.g:
			var away := Vector2(cos(rider.dir), sin(rider.dir)) * -signf(rider.side)
			sluff.start(rider.pos + Vector3(away.x, 0, away.y) * randf_range(0.4, 1.0), Vector2(rider.vel.x, rider.vel.z) * 0.35 + away * randf_range(1.0, 3.5))
	if not rider.air and rider.down <= 0.0 and rider.snow.g > 0.25 and rider.speed > 5.0 and rider.tarmac < 0.5:
		var k := rider.snow.g * smoothstep(5.0, 16.0, rider.speed)
		var f := Vector3(sin(rider.dir), 0, -cos(rider.dir))
		for s: float in [-1.0, 1.0]:
			if randf() < 0.65 * k:
				var out := f.cross(Vector3.UP) * s
				p.puff(rider.pos + f * 0.6 + out * 0.25, rider.vel * 0.72 + out * randf_range(0.8, 2.2) + Vector3(0, randf_range(0.8, 2.6) * k, 0),
					randf_range(0.10, 0.34), randf_range(0.5, 1.0), randf_range(0.0, 0.9))


# --- challenges

func _pace(v: float) -> void:
	rider.speed = v
	if rider.air:
		var flat := Vector2(rider.vel.x, rider.vel.z).normalized() * v
		rider.vel = Vector3(flat.x, rider.vel.y, flat.y)
	else:
		rider.vel = Rider._along(rider.dir, rider._normal) * v


## Everybody goes through the flags of a challenge at the same speed, so that times can be compared (Guillaume,
## 2026-12-29: "normalize speed when starting a challenge"). They are eased to it over the last metres.
func _to_flags(dt: float) -> void:
	if tasks.on or rider.air or rider.down > 0.0 or rider.rail or rider.speed < 0.5:
		return
	var c := tasks.coming(rider.pos, rider.dir)
	if c and rider.speed > c.pace:            # who comes slower takes their time up to the line
		var left := Vector2(c.start.x - rider.pos.x, c.start.z - rider.pos.z).dot(c.way)
		# as hard all the way: what it takes to be at that speed a step before the flags
		_pace(maxf(rider.speed - (rider.speed * rider.speed - c.pace * c.pace) / (2.0 * maxf(left - 1.0, 0.1)) * dt, c.pace))


func _tasks(dt: float) -> void:
	if rider.kit == Rider.WING and tasks.on == null and not rider.air and rider.down <= 0.0:      # the flight is over: back on their own
		put_on(game.kit)
	var c := tasks.crossed(rider.pos)
	if c and rider.down <= 0.0:
		_pace(c.pace)
		rider.charge = 0.0
		tasks.begin(c)
		if (rider.kit == Rider.WING) != (c.kind == Challenges.FLY):
			put_on(Rider.WING if c.kind == Challenges.FLY else game.kit)
		tasks.rival.wear(rider.kit, game.goofy != rider.switched)
		if c.kind == Challenges.CROSS:
			_off_they_go(c)
		hud.shout(c.name.to_upper(), c.what)
		game.sfx.beep(true)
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
	elif on.kind == Challenges.AIR and (tasks.clock > 25.0 or rider.hit != ""):
		_failed("No jump" if rider.hit == "" else "You fell")


func _finished(result: float) -> void:
	var c := tasks.on
	var had := Progress.worth(c)
	var r := tasks.settle(c, result)
	tasks.stop()
	progress.count()
	hud.result(c, result, r[0], r[1])
	hud.earned(Progress.worth(c) - had)
	game.sfx.beep(true)
	game._save()
	if tasks.fresh:
		tasks.save_lines(Game.LINES)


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
	for c in tasks.all:                              # before its flags, wherever they stand
		if c.name == run and c.line.size() > 1:
			again(c)
			return
	for p: Dictionary in mountain.info.pistes:
		if p.name == run:
			cut(func() -> void:
				var a := Vector2(p.line[1][0], p.line[1][1])
				var b := Vector2(p.line[5][0], p.line[5][1])
				tasks.stop()
				if state == MAP:
					close_map()
				_stand(a, b - a))


## Back up before a challenge's flags, standing: they cross the line themselves (Guillaume, 2026-12-30: "When starting back up a slope be
## careful to start before the starting line").
func again(c: Challenges.One) -> void:
	cut(func() -> void:
		tasks.stop()
		if state == MAP:
			close_map()
		var at := tasks.before(c)
		_stand(at, Vector2(c.start.x, c.start.z) - at))


func _stand(at: Vector2, way: Vector2) -> void:
	drop(at, atan2(way.x, -way.y))
	resting = true


# --- lifts

## The lift they are coming up to is theirs to take or to leave (Guillaume, 2026-12-29: "I want to be able to choose
## whether I want to hop on"). Close to its station the screen offers it by name. Asked for, it takes them as they ride in
## under the roof; left alone, they ride on past, and it never carries anybody off.
func _offer() -> void:
	var was := offered
	offered = null
	if tasks.on == null and rider.down <= 0.0:
		var near := INF
		for l in resort.lifts:
			var d := resort.off_foot(l, rider.pos)
			var to := resort.foot(l) - rider.pos
			var ahead := Vector2(to.x, to.z).normalized().dot(Vector2(sin(rider.dir), -cos(rider.dir)))
			var from := clampf(rider.speed * 2.5, 24.0, 60.0) + (6.0 if l == was else 0.0)
			if d < near and (d < Resort.BOARD + 5.0 or d < from and ahead > 0.6 or l == wanted and d < from):
				near = d
				offered = l
	if wanted != offered:
		wanted = null


## A tap on the offer: yes, and a second one: no, after all.
func hop_on() -> void:
	if offered and offered.shut:
		game._vibrate(30, 0.3)
	elif offered:
		wanted = null if wanted == offered else offered
		game._vibrate(18, 0.6)


## In under the station's roof, where the next empty chair comes along just as they get there. What goes on
## in there nobody sees: they come out on the chair (Guillaume, 2026-12-28: no neat animation of sitting down).
func board(l: Resort.Lift) -> void:
	state = LIFT
	_start(l, 1.0)
	if progress.news >= 0 and progress.lift(progress.news) == l:      # they have found it by themselves
		progress.news = -1
	offered = null
	wanted = null
	_lift = l
	_own.mesh = _bar if l.drag else (_cabins if l.cabin else _seats)
	_own.material_override = _own_bar if l.drag else resort.gloss
	_own.custom_aabb = AABB(Vector3(-1, -12, -6), Vector3(2, 13, 8)) if l.drag else AABB()      # the shader draws it out
	_boarding = GLIDE
	_lift_t = 0.0
	if rider.air:
		rider.air = false
		rider._level()
	var to := resort.foot(l) if not l.drag else resort.on_tow(l, Resort.LOAD, _beside())
	var at := Vector2(rider.pos.x, rider.pos.z)
	_glide(at, Vector2(sin(rider.dir), -cos(rider.dir)), Vector2(to.x, to.z), Vector2(l.way().x, l.way().z), rider.speed, 0.9)
	var soon := _path_s + 0.5
	_chair = ceili((Resort.LOAD - soon * 2.5 - l.gone) / l.gap())
	while l.taken(_chair) >= 0 or Resort.LOAD - l.gone - _chair * l.gap() < soon * 2.5:
		_chair -= 1
	_chair_far = Resort.LOAD - _chair_at()
	_chair_in = soon
	_change_view()


## Sets out a curve from a to b, leaving and arriving along `out` and `in_`.
func _glide(a: Vector2, out: Vector2, b: Vector2, in_: Vector2, v0: float, v1: float) -> void:
	var far := maxf(a.distance_to(b), 5.0) * (1.0 + 0.5 * absf(out.angle_to(in_)) / PI)
	_path = [a, b, out * far, in_ * far]
	var long := 0.0
	for i in 20:
		long += _curve(i / 20.0).distance_to(_curve((i + 1) / 20.0))
	_path_s = clampf(long / lerpf(v0, v1, 0.55), 1.3, 4.5)


func _curve(t: float) -> Vector2:
	var u := 1.0 - t
	return _path[0] * (u * u * (1.0 + 2.0 * t)) + _path[2] * (t * u * u) + _path[1] * (t * t * (3.0 - 2.0 * t)) - _path[3] * (t * t * u)


## One moment further along the curve, quick at first and slow at the end; the body leans as in any turn.
func _along_curve(dt: float) -> void:
	var ease_ := func(q: float) -> float: return 1.0 - pow(1.0 - clampf(q, 0.0, 1.0), 1.6)
	var p := _curve(ease_.call(_lift_t / _path_s))
	var q := _curve(ease_.call((_lift_t + 0.05) / _path_s))
	var way := q - p
	var was := rider.dir
	rider.pos = mountain.on(p.x, p.y)
	rider._normal = mountain.normal(p.x, p.y)
	rider.speed = way.length() / 0.05
	if way.length() > 0.005:
		rider.dir = atan2(way.x, -way.y)
	rider.slip = 0.0
	rider.edge = 0.0
	rider.sunk = 0.03
	rider.load = 1.0
	rider.side = clampf(wrapf(rider.dir - was, -PI, PI) / maxf(dt, 0.001) * rider.speed, -9.0, 9.0)
	rider.vel = Rider._along(rider.dir, rider._normal) * rider.speed
	if rider.speed > 0.4:
		game.snow.press(rider)


func _ride_lift(dt: float) -> void:
	_lift_t += dt
	var l := _lift
	var tapped := game.take_drop()
	game.take_lift()
	game.sfx.hush(dt)
	game.powder.tick(dt)
	var d := _chair_at()
	match _boarding:
		GLIDE:
			_along_curve(dt)
			# the chair comes fast at first and as slow as they can sit down on by the time it is there
			var to_go := maxf(_chair_in - _lift_t, 0.0)
			l.pace = SIT_PACE + 2.0 * maxf(_chair_far - SIT_PACE * _chair_in, 0.0) * to_go / (_chair_in * _chair_in)
			if d >= Resort.LOAD - 0.35:
				_go_on(UP)
				hud.shout(l.title(), "")
				game.sfx.thump(0.35, 1.8)
				game._vibrate(20)
		UP:
			l.pace = move_toward(l.pace, 14.0, dt * 3.2)
			var end := l.length - Resort.LEAVE - 20.0
			if d < end and (_lift_t > UP_FOR or tapped and _lift_t > 0.8):
				cut(func() -> void:
					if state == LIFT and _boarding == UP:
						l.gone += maxf(end - _chair_at(), 0.0)
						l.pace = 7.5
						_go_on(RISE)
						_cam_mix = 0.0)
			elif d >= end:
				_go_on(RISE)
		RISE:
			var left := l.length - Resort.LEAVE - d
			l.pace = clampf(1.8 + left * 0.30, 1.8, l.pace)
			if left < 0.6:
				_step_off()
		OFF:
			l.pace = move_toward(l.pace, Resort.PACE, dt * 2.0)
			_along_curve(dt)
			var out := (rider.pos - l.top).dot(l.way()) > (5.0 if l.drag else 9.0)       # of the roof
			if game.thumb_down() and out or _lift_t >= _path_s:
				_off()


func _go_on(step_: int) -> void:
	_boarding = step_
	_lift_t = 0.0


## How far up the cable the rider's chair is.
func _chair_at() -> float:
	return _lift.gone + _chair * _lift.gap()


## On their feet and straight on, out from under the roof onto the flat, with the ways down to the left and to the
## right (Guillaume, 2026-12-29: "I want to go straight to be able to choose between left and right slopes"). The thumb
## has them as soon as they are out; without it they come to rest `AHEAD` of the lift's end.
func _step_off() -> void:
	var l := _lift
	var at := _seat()
	var way := Vector2(l.way().x, l.way().z)
	var on := Vector2(at.x, at.z)
	_glide(on, way, on + way * (AHEAD - (on - Vector2(l.top.x, l.top.z)).dot(way)), way, 8.0, 4.0)
	_go_on(OFF)
	rider.put(at, atan2(way.x, -way.y), 3.0)
	body.reset()
	_from = rider.pos
	_yaw = rider.dir
	_cam_at = Vector3.ZERO
	_change_view()
	var from := []
	for p: Array in tops.posts:
		if p[2].distance_to(l.top) < 95.0:
			from.append(p[0])
	hud.shout(Tops.PLACES.get(l.name, l.name).to_upper(), "  ·  ".join(from))


func _off() -> void:
	state = RIDE
	_acc = 0.0
	_from = rider.pos
	rider.speed = maxf(rider.speed, 0.6)
	rider.vel = Rider._along(rider.dir, rider._normal) * rider.speed
	_lift.pace = Resort.PACE
	tasks._last = rider.pos


## Straight to the top of a lift and out onto the flat: tests, tools.
func arrive(l: Resort.Lift) -> void:
	state = LIFT
	_lift = l
	_chair = 0
	l.gone = l.length - Resort.LEAVE
	_step_off()


## Where the seat hangs now: the rider's place on it, up at the cable; for a drag lift, on the snow behind the bar.
func _seat() -> Vector3:
	if _lift.drag:
		return resort.on_tow(_lift, _chair_at(), _beside())
	var p := _lift.at(clampf(_chair_at(), 0.0, _lift.length)) + _lift.across * _lift.wide()
	return p + _lift.across * (0.0 if _lift.cabin else 0.76)           # by the side bar, on the side the camera is on


## Which side of a drag lift's pole they stand on: a snowboarder with their chest to it.
func _beside() -> float:
	return -Resort.ASIDE if game.kit == Rider.BOARD and game.goofy == rider.switched else Resort.ASIDE


## The drag lift's bar behind their thighs, its pole up past them to the cable, and a hand on it.
func _hold_bar(at: Vector3) -> void:
	var way := _lift.way()
	var top := _lift.at(_chair_at()) + _lift.across * _lift.wide()
	var n := rider.normal()                              # they stand square to the snow, however steep it is
	var on := (way - n * way.dot(n)).normalized()
	var foot := at + n * Resort.BAR - on * (0.02 if game.kit == Rider.BOARD else 0.28) - on.cross(n) * _beside()
	var to := foot - top
	_own_bar.set_shader_parameter("towed", 1.0)
	_own_bar.set_shader_parameter("own", Vector3(-to.dot(_lift.across), to.y, to.dot(way)))
	body.grip = Geometry3D.get_closest_point_to_segment(at + n * 1.2 + on * 0.25, foot, top)      # chest high
	body.pole = [foot, top]


## The camera goes over from how it looks now to how it is about to.
func _change_view() -> void:
	_cam_from = game.cam.global_transform
	_cam_mix = 1.0


func _to_lift() -> void:
	var best := INF
	var at: Resort.Lift
	for l in resort.lifts:
		var d := l.bottom.distance_to(rider.pos)
		if d < best and not l.shut:
			best = d
			at = l
	tasks.stop()
	state = RIDE
	var foot := resort.foot(at) + at.way() * 28.0 + at.across * 6.0
	drop(Vector2(foot.x, foot.z), 0.0, 1.0)


# --- a lift opens

func _start(l: Resort.Lift, run: float) -> void:
	l.still = false
	l.empty = false
	l.run = run


## It is shown to them: its chairs begin to move, and where it goes.
func show_lift(n: int) -> void:
	progress.news = -1
	cut(func() -> void:
		if state != RIDE:
			return
		state = SHOW
		_show_t = 0.0
		_shown = progress.lift(n)
		for l in resort.lifts:
			if not l.shut and l.still:
				l.still = false
				l.run = 0.0
		hud.no_card()
		hud.shout(_shown.title(), "is open", SHOW_FOR))


func _show(dt: float) -> void:
	var was := _show_t
	_show_t += dt
	game.sfx.hush(dt)
	game.powder.tick(dt)
	game.take_lift()
	var tapped := game.take_drop() and _show_t > 0.8
	if was < SHOW_FOR and _show_t >= SHOW_FOR:
		hud.shout(Tops.PLACES.get(_shown.name, _shown.name), "  ·  ".join(Progress.STEPS[Progress.step_of(_shown.name)][2].slice(0, 5)), SHOW_FOR)
	if _show_t > 2.0 * SHOW_FOR or tapped:
		cut(func() -> void:
			if state != SHOW:
				return
			for l in resort.lifts:
				if not l.shut:
					_start(l, 1.0)
			state = RIDE
			_acc = 0.0
			_cam_at = Vector3.ZERO
			hud.hush()
			game._touches.clear()
			game._order.clear())


## First the station at its foot, then its top from the air.
func _show_camera() -> void:
	var l := _shown
	var way := l.way()
	var spot: Vector3
	var look: Vector3
	var t := _show_t / SHOW_FOR
	if t < 1.0:
		spot = l.bottom - way * lerpf(40.0, 32.0, t) + l.across * lerpf(20.0, 14.0, t) + Vector3(0, lerpf(13.0, 10.0, t), 0)
		look = l.bottom + way * 10.0 + Vector3(0, 6.0, 0)
	else:
		t -= 1.0
		spot = l.top - way * lerpf(95.0, 70.0, t) + l.across * lerpf(46.0, 34.0, t) + Vector3(0, lerpf(44.0, 36.0, t), 0)
		look = l.top + way * 8.0
	spot.y = maxf(spot.y, mountain.height(spot.x, spot.z) + 5.0)
	game.cam.position = spot
	game.cam.look_at(look)
	game.cam.fov = 62.0
	_cam_mix = 0.0


# --- the others

## Puts a friend on a run near the player, where they won't be seen appearing.
## Onto the run the player is on, unless it is one where nobody else goes, from a place they can't see (`Traffic.seen`).
func _send(i: int, anywhere := false) -> void:
	var g := guides[i]
	var best := INF
	var run: Dictionary
	for p: Dictionary in mountain.info.pistes:
		if anywhere and Traffic.hard(p):
			continue
		for q in p.line:
			var d := Vector2(q[0], q[1]).distance_to(Vector2(rider.pos.x, rider.pos.z)) + absf(hash([p.name, i]) % 60)
			if d < best:
				best = d
				run = p
	if Traffic.hard(run):
		return
	var was := g.at
	var line := g.line
	g.line = Guide.new(run.line).line
	g.find(rider.pos)
	g.at = clampi(g.at + (randi_range(3, 9) + 5 * i if anywhere else randi_range(-12, -6)), 1, g.line.size() - 3)
	g.swing = 1.0 + 0.8 * i               # things stand in the runs: no wide turns
	var a := g.line[g.at]
	if not anywhere and (traffic.seen(mountain.on(a.x, a.y), game.cam) or Vector2(rider.pos.x, rider.pos.z).distance_to(a) < 45.0):
		g.line = line
		g.at = was
		return
	var way := g.line[g.at + 1] - a
	friends[i].put(Vector3(a.x + i * 2.0 - 2.0, 0, a.y), atan2(way.x, -way.y), 5.0)
	friends[i].pace = 2.6 + 0.9 * i
	_friend_from[i] = friends[i].pos


func _friends(dt: float) -> void:
	_odd = not _odd
	_at_the_gate()
	for i in FRIENDS:
		var f := friends[i]
		_friend_from[i] = f.pos
		if _waiting:
			if tasks.on == _waiting:
				_race(i, dt)
			else:
				f.speed = 0.0
				friend_bodies[i].pose(f, f.pos, dt)
			continue
		var far := f.pos.distance_to(rider.pos)
		if far > 330.0 or guides[i].done():
			if guides[i].done():
				f.speed = move_toward(f.speed, 0.0, 6.0 * dt)
			if far > 90.0 and _t > _next_send:       # not in sight, neither gone nor come (Guillaume, 2026-12-29)
				_next_send = _t + 0.35
				if not traffic.seen(f.pos, game.cam):
					_send(i)
			if guides[i].done():
				continue
		f.step(dt, guides[i].steer(f))
		Rider.meet(rider, f)
		if far < 120.0:
			game.powder.from(f, dt, 0.35)
			friend_bodies[i].pose(f, f.pos, dt)
			if (i % 2 == 0) == _odd:
				game.snow.press(f, rider)


# --- the cross: three others wait at its gate, and race whoever goes through it (Guillaume, 2026-12-29: "cross runs")

const LANES := [-4.0, -1.9, 4.0]      # m to the side of the middle of the gate, 0 and 2 are for the player
const HANDY := [1.55, 2.1, 2.9]       # how well each of them goes: times the drag


## They line up once the player comes near, and go back to their day when they are gone.
func _at_the_gate() -> void:
	if tasks.on:
		if _waiting and tasks.on != _waiting:
			_waiting = null
		return
	var here: Challenges.One = null
	for c in tasks.all:
		if c.kind == Challenges.CROSS and c.start.distance_to(rider.pos) < (80.0 if _waiting == null else 460.0):
			here = c
		elif c.kind == Challenges.CROSS and _waiting == null and _t > _next_look and c.start.distance_to(rider.pos) < 420.0:
			_next_look = _t + 0.5                    # there already when the player comes in sight of it
			if not traffic.seen(c.start, game.cam) and not friends.any(func(f: Rider) -> bool: return traffic.seen(f.pos, game.cam)):
				here = c
	if here == _waiting:
		return
	_waiting = here
	for i in FRIENDS:
		if here == null:
			_send(i)
			continue
		var at: Vector2 = Vector2(here.start.x, here.start.z) + here.way.orthogonal() * -LANES[i] - here.way * 0.8
		friends[i].put(Vector3(at.x, 0, at.y), atan2(here.way.x, -here.way.y), 0.0)
		_friend_from[i] = friends[i].pos
		friend_bodies[i].reset()


func _off_they_go(c: Challenges.One) -> void:
	_waiting = c
	tasks.place = 4
	for i in FRIENDS:
		var f := friends[i]
		f.speed = c.pace
		f.pace = HANDY[i]
		f.time = 0.0
		guides[i].line = c.line
		guides[i].at = 0
		guides[i].swing = 0.6 + 0.9 * i


## One step of one of them. Far ahead they take it a little easier, far behind they hurry: it stays a race.
func _race(i: int, dt: float) -> void:
	var f := friends[i]
	var g := guides[i]
	if g.done():
		f.speed = move_toward(f.speed, 0.0, 6.0 * dt)
		if f.speed > 0.0:
			f.step(dt, 0.0)
	else:
		var lead := _how_far(g, f.pos) - _how_far(tasks._guide, rider.pos)
		f.pace = HANDY[i] * clampf(1.0 + lead * 0.008, 0.80, 1.5)
		f.step(dt, g.steer(f))
	Rider.meet(rider, f)
	for k in i:
		Rider.meet(friends[k], f)
	var far := f.pos.distance_to(rider.pos)
	if far < 160.0:
		game.powder.from(f, dt, 0.35)
		friend_bodies[i].pose(f, f.pos, dt)
		if (i % 2 == 0) == _odd and far < 60.0:
			game.snow.press(f, rider)
	if i == 0:
		tasks.place = 1
	if _how_far(g, f.pos) > _how_far(tasks._guide, rider.pos):
		tasks.place += 1


static func _how_far(g: Guide, p: Vector3) -> float:
	var a := g.line[g.at]
	var b := g.line[mini(g.at + 1, g.line.size() - 1)]
	return g.at * 12.0 + (Vector2(p.x, p.z) - a).dot((b - a).normalized())


# --- names of places, and the first minutes

func _where() -> void:
	_look_round = (_look_round + 1) % 20
	if _look_round != 0 or rider.speed < 3.0:
		return
	var area = mountain.area(rider.pos.x, rider.pos.z)
	if (area.name if area else "") != _area:
		_area = area.name if area else ""
		_mist_to = {"frost": 1.0, "gorge": 0.22}.get(area.kind, 0.0) if area else 0.0
		if area and not tasks.on:
			hud.place(_area)
			return
	if tasks.on:
		return
	var g := rider.snow
	var name_ := ""
	if g.b > 0.7:
		var p := Vector2(rider.pos.x, rider.pos.z)
		var best := 14.0
		for run: Dictionary in mountain.info.pistes:
			for i in run.line.size() - 1:
				var a := Vector2(run.line[i][0], run.line[i][1])
				if absf(a.x - p.x) > 28.0 or absf(a.y - p.y) > 28.0:
					continue
				var off := Geometry2D.get_closest_point_to_segment(p, a, Vector2(run.line[i + 1][0], run.line[i + 1][1])).distance_to(p)
				if off < best:                   # where two meet, the one whose middle is nearer
					best = off
					name_ = run.name
	var over := mountain.deck_over(rider.pos.x, rider.pos.z)
	if over:                                    # which of the two they are on
		name_ = over[0].upper if rider.pos.y > mountain.deck_at(rider.pos.x, rider.pos.z) - 3.0 else over[0].lower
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
			if rider.landed_spin != 0.0 or rider.landed_flip != 0.0 or airs > 12:
				learnt = 4
				game._save()


# --- drawing

func draw_frame(dt: float) -> void:
	var k := clampf(_acc / Game.STEP, 0.0, 1.0)
	var at := _from.lerp(rider.pos, k)
	if state != LIFT:
		var sink := 0.0 if rider.air else maxf(rider.sunk - (0.0 if rider.kit == Rider.BOARD else 0.05), 0.0)
		body.goofy = game.goofy != rider.switched
		body.visible = true
		body.pose(rider, at - rider.normal() * sink, 0.0)
	else:
		body.goofy = game.goofy != rider.switched
		body.visible = true
		body.folded = true
		if _boarding == GLIDE or _boarding == OFF:
			at = rider.pos
			body.pose(rider, at - rider.normal() * 0.03, dt)
		elif _lift.drag:                         # pulled along on the board
			at = _seat()
			var way := _lift.way()
			rider.put(at, atan2(way.x, -way.z), _lift.pace)
			_hold_bar(at)
			body.pose(rider, rider.pos, dt)
			game.snow.press(rider)
		else:
			at = _seat()
			body.visible = not _lift.cabin        # its glass lets nobody see in
			body.sit(at - Vector3(0, 2.66, 0), _lift.way(), dt)
			rider.pos = Vector3(at.x, at.y - 3.12, at.z)
	tasks.rival.between(k)
	_own.visible = state == LIFT and _boarding in [UP, RISE]
	resort.without = Vector3(0, -9999, 0)
	if _own.visible:
		var way := _lift.way()
		_own.transform = Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), _lift.at(_chair_at()) + _lift.across * _lift.wide())
		resort.without = _own.position
	for i in FRIENDS:
		var b := friend_bodies[i]
		var f := friends[i]
		b.visible = state == RIDE and f.pos.distance_to(rider.pos) < 260.0
		if b.visible:
			b.pose(f, _friend_from[i].lerp(f.pos, k) - f.normal() * (0.0 if f.air else f.sunk), 0.0)
	match state:
		RIDE:
			_camera(at, dt)
		LIFT:
			if _boarding == OFF:
				_camera(at, dt, false)
			elif _boarding == GLIDE:
				_yaw = lerp_angle(_yaw, atan2(_lift.way().x, -_lift.way().z), 1.0 - exp(-2.0 * dt))
				_camera(at, dt, false)
			else:
				_lift_camera(at, dt)
		SHOW:
			_show_camera()
	if _cam_mix > 0.0:
		_cam_mix = maxf(_cam_mix - dt / 1.6, 0.0)
		game.cam.global_transform = game.cam.global_transform.interpolate_with(_cam_from, smoothstep(0.0, 1.0, _cam_mix))
		# between two good views the rider can fall out of the picture: look back at them as far as it takes
		var to := (body.global_position + Vector3.UP - game.cam.global_position).normalized()
		var fwd := -game.cam.global_basis.z
		var off := fwd.angle_to(to) - 0.28
		if off > 0.0 and fwd.cross(to).length() > 0.001:
			game.cam.global_basis = Basis(fwd.cross(to).normalized(), off) * game.cam.global_basis
	game.snow.ahead = Vector2(sin(_yaw), -cos(_yaw))
	game.snow.figure.on = state != MAP
	game.snow.draw(at, dt)
	var hidden := game.snow.horizon
	if state == MAP:                          # from up there nothing hides anything
		hidden.from = Vector3.INF
		hidden.fresh = false
	else:
		hidden.look(game.cam.global_position, -game.cam.global_basis.z)
	game.snow.look(game.cam)
	game.woods.look(game.cam.global_position, hidden)
	hidden.sweep()
	resort.tick(dt, game.cam.position)
	if state != MAP:
		var races := _races_near(at)
		roads.clear_for(races)
		groomers.clear_for(races)
		traffic.tick(dt, at, game.cam)
		roads.tick(dt, at, friends.map(func(f: Rider) -> Vector3: return f.pos) + traffic.places(), game.cam)
		mountain.level = rider.pos.y
		queues.tick(dt, game.cam)
		groomers.tick(dt, game.scenery.hour, at, game.cam, traffic)
		boards.tick(groomers.busy, progress.step)
	spans.tick(rider.pos, Scenery.SUN)
	_pass_time(dt)
	hud.refresh(dt)


## The day goes by as they ride, faster on a lift: from first light to dusk, and round to a new morning.
func _pass_time(dt: float) -> void:
	if not resting and state != MAP:
		day_at += dt / DAY_LASTS * (3.0 if state == LIFT else 1.0)
	var h := fposmod(day_at, 1.12)
	h = h if h < 1.0 else 1.0 - (h - 1.0) / 0.12               # the night is short: back to the dawn
	game.scenery.day(0.42 if state == MAP else h)              # the map is always seen in plain daylight
	var lit := mountain.sunny(rider.pos.x, rider.pos.z)
	_mist = lerpf(_mist, _mist_to, 1.0 - exp(-0.5 * dt))
	game.scenery.mist(_mist)
	var now := [game.scenery.hour, snappedf(game.scenery.air.fog_density, 0.000002)]
	if now != _shone:                       # the hour's light changes slowly: no need to send it every frame
		_shone = now
		for m: ShaderMaterial in game.snow.mats + game.woods.mats + [resort.gloss, cornices.look]:
			game.scenery.shine(m)
	_sunny = lerpf(_sunny, lit, 1.0 - exp(-6.0 * dt))
	furniture.tick(rider.pos, dt)
	body.shine(_sunny)
	game.powder.colour(game.scenery.tint(_sunny))
	flakes.visible = state != MAP
	birds.visible = state != MAP
	birds.tick(_t, mountain, rider.pos, game.snow.ahead)
	flakes.tick(dt, game.cam.position, _t, Color.WHITE.lerp(game.scenery.tint(1.0), 0.5))


## High behind the rider and looking down past them, swung a little towards where they go but mostly down
## the mountain: the slope ahead is what you play with.
func _camera(at: Vector3, dt: float, turn := true) -> void:
	var fast := smoothstep(5.0, 25.0, rider.speed)
	# down towards the snow with the speed, and wider: what rushes past is what speed is felt by. From where it stays at
	# rest 50 km/h looked like 30 (Guillaume, 2026-12-29: "50kph feels like 30kph, 100kph feels like 70kph")
	_down = lerpf(_down, smoothstep(4.0, 17.0, rider.speed), 1.0 - exp(-1.2 * dt))
	_uphill = lerpf(_uphill, rider.steps, 1.0 - exp(-1.5 * dt))          # on the way up low behind them, to see where it goes
	var n := mountain.normal(rider.pos.x + sin(rider.dir) * 8.0, rider.pos.z - cos(rider.dir) * 8.0)
	var steep := Vector2(n.x, n.z).length()
	var fall := atan2(n.x, -n.z)
	var want := lerp_angle(rider.dir, fall, 0.45 * smoothstep(0.08, 0.35, steep) * smoothstep(PI, PI * 0.5, absf(wrapf(fall - rider.dir, -PI, PI))))
	if turn and rider.down <= 0.0 and (rider.speed > 1.0 or _cam_at == Vector3.ZERO):
		_yaw = lerp_angle(_yaw, want, 1.0 - exp(-(1.6 + 1.2 * fast) * dt)) if _cam_at != Vector3.ZERO else want
	var f := Vector3(sin(_yaw), 0, -cos(_yaw))
	var high := clampf(rider.pos.y - mountain.height(rider.pos.x, rider.pos.z), 0.0, 14.0)
	# as far behind them at any speed (Guillaume, 2026-12-29: "I'm too close though", then "I want the camera back all the time")
	_back = lerpf(_back, BACK + high * 0.5, 1.0 - exp(-1.6 * dt))
	var up := lerpf(21.0, 15.5, _down) - 13.0 * _uphill + high * 0.35
	_low = lerpf(_low, mountain.under(rider.pos), 1.0 - exp(-7.0 * dt)) if dt > 0.0 else _low
	var spot := at - f * _back
	spot.y = maxf(at.y + up, mountain.height(spot.x, spot.z) + 4.2)
	var mid := at.lerp(spot, 0.5)
	spot.y = maxf(spot.y, 2.0 * (mountain.height(mid.x, mid.z) + 2.0) - at.y)      # nothing in between
	mountain.level = Mountain.LOW
	spot.y = lerpf(spot.y, maxf(mountain.height(spot.x, spot.z) + 2.7, at.y + 1.6), _low)
	mountain.level = rider.pos.y
	if _cam_at == Vector3.ZERO:
		_cam_at = spot
	_cam_at.x = spot.x
	_cam_at.z = spot.z
	_cam_at.y = lerpf(_cam_at.y + rider.vel.y * dt, spot.y, 1.0 - exp(-5.0 * dt))
	_shake = maxf(_shake - dt * 2.2, 0.0)
	var j := (0.016 * fast * fast + 0.05 * rider.scraped) * (0.0 if rider.air else 1.0) + 0.18 * _shake * _shake
	var cam := game.cam
	cam.position = _cam_at + Vector3(sin(_t * 47.0), sin(_t * 61.0 + 1.0), 0) * j
	var ahead := at + f * (lerpf(4.0, 8.0, fast) + 2.0 * _down)
	ahead.y = maxf(lerpf(at.y, mountain.height(ahead.x, ahead.z), 0.7), at.y - 9.0) + 0.6
	_roll = lerpf(_roll, -rider.side / Rider.GRIP * 0.07, 1.0 - exp(-4.0 * dt))
	cam.look_at(ahead)
	cam.rotate_object_local(Vector3.BACK, _roll)
	cam.fov = lerpf(cam.fov, lerpf(62.0, 74.0, _down) + 10.0 * smoothstep(14.0, 30.0, rider.speed), 1.0 - exp(-4.0 * dt))


## Drifting round in front of the chair to look back over the valley, and at the top from high behind: the roof they go
## in under, and the flat they are coming to.
func _lift_camera(at: Vector3, dt: float) -> void:
	var way := _lift.way()
	var spot := at
	var look := at
	match _boarding:
		UP:
			var up := (_lift.top - _lift.bottom).normalized()
			var a := lerpf(0.75, 2.5, smoothstep(0.0, UP_FOR, _lift_t))
			spot = at + (up * cos(a) + _lift.across * sin(a)) * lerpf(15.0, 9.5, smoothstep(0.0, 3.5, _lift_t)) + Vector3(0, lerpf(12.0, 2.4, smoothstep(0.5, 4.5, _lift_t)), 0)
			look = at - Vector3(0, 2.3, 0)
		RISE:
			spot = at - way * 14.0 + _lift.across * 2.5 + Vector3(0, 13.0, 0)
			look = at + way * 5.0 - Vector3(0, 2.6, 0)
	spot.y = maxf(spot.y, mountain.height(spot.x, spot.z) + 1.6)
	if _boarding == UP and _lift_t <= dt:
		_change_view()
	game.cam.position = spot
	game.cam.look_at(look)
	game.cam.fov = lerpf(game.cam.fov, 62.0, 1.0 - exp(-4.0 * dt))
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
	cam.look_at(cam.position + cam.basis * Vector3(_off_now.x, _off_now.y, -1.0))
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
	var tan_ := Vector2(from.x, -from.y) * 2.0 * MAP_VIEW / size.y          # the camera turns, so it is angles that add up
	for k in 2:
		map_off[k] = tan(atan(map_off[k]) + atan(tan_[k] / before) - atan(tan_[k] / map_zoom))
	_keep_map(size)


func _keep_map(size: Vector2) -> void:
	var most := Vector2(size.x / size.y, 1.0) * MAP_VIEW * (1.0 - 1.0 / map_zoom)
	map_off = map_off.clamp(-most, most)


# --- the marker: a place picked on the map, to be found by run and lift (Guillaume, 2026-12-27: "je dois me
# débrouiller de piste en piste, de remontée en remontée pour arriver à ce marqueur")

func mark(at: Vector3, name_: String) -> void:
	marker = mountain.on(at.x, at.z)
	marker_name = name_
	_beam.visible = true
	_beam.position = marker
	game._save()


func unmark() -> void:
	marker = Vector3.INF
	marker_name = ""
	_beam.visible = false
	game._save()


func _marked() -> void:
	if marker == Vector3.INF or rider.down > 0.0:
		return
	if Vector2(rider.pos.x - marker.x, rider.pos.z - marker.z).length() < THERE:
		hud.shout("YOU MADE IT", marker_name)
		game.sfx.beep(true)
		game._vibrate(40)
		unmark()


## A tall soft light over it, seen from a long way off.
static func _light_beam() -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 1.1
	c.bottom_radius = 1.1
	c.height = 90.0
	c.radial_segments = 12
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = c
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying float up;
void vertex() {
	up = VERTEX.y / 90.0 + 0.5;
	float far = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	VERTEX.xz *= max(1.0, far / 160.0);      // as wide on the screen from across the valley
	VERTEX.y += 45.0;
}
void fragment() {
	ALBEDO = vec3(1.0, 0.45, 0.10);
	ALPHA = 0.55 * pow(1.0 - up, 1.5) * (0.35 + 0.65 * abs(NORMAL.z));
	FOG = vec4(0.0);
}
"""
	mi.material_override = m
	mi.extra_cull_margin = 200.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi
