extends SceneTree
## The real scene under touches: the thumb's place steers, lifting jumps, the board dents the snow, the stance, Back.

var fails := 0
var g: Game
var ro: Roam
var mark := Vector2.ZERO  # the deepest point the last trace() found


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	fails += 0 if cond else 1


func touch(x: float, down: bool, id := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.pressed = down
	e.position = Vector2(x, 1300)
	root.push_input(e, true)


func drag(x: float, down := 0.0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = Vector2(x, 1300.0 + down)
	root.push_input(e, true)


## The deepest and the highest of the snow across the way, a metre behind the rider.
func trace() -> Vector2:
	var way := Vector2(ro.rider.vel.x, ro.rider.vel.z).normalized()
	var o := Vector2(ro.rider.pos.x, ro.rider.pos.z) - way
	var out := Vector2.ZERO
	for i in range(-40, 41):
		var q := o + way.orthogonal() * (i * 0.025)
		var d: float = g.snow.dent_at(q.x, q.y)
		if d < out.x:
			mark = q
		out = Vector2(minf(out.x, d), maxf(out.y, d))
	return out


func steps(n: int) -> void:
	for i in n:
		ro.frame(Game.STEP)


## Onto a groomed run without kickers, going down it.
func run_down(v: float) -> void:
	var run: Dictionary = g.mountain.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "La Corniche")[0]
	var a := Vector2(run.line[20][0], run.line[20][1])
	var b := Vector2(run.line[24][0], run.line[24][1])
	ro.drop(a, atan2(b.x - a.x, a.y - b.y), v)


func _initialize() -> void:
	print("Game test")
	if FileAccess.file_exists(Game.SAVE):
		DirAccess.remove_absolute(Game.SAVE)
	root.size = Vector2i(720, 1440)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	ro = g.roam
	var w := g.get_viewport().get_visible_rect().size.x
	steps(30)
	check(ro.state == Roam.RIDE and ro.resting and ro.rider.speed < 0.1, "opens on the mountain, the rider waiting for a thumb")
	var far := g.cam.position.distance_to(ro.rider.pos)
	check(far < Roam.BACK * 1.5 and far > 4.0, "the camera is behind the rider from the first picture")
	var front: Vector3 = ro.body.joint("hand_f")
	g.switch_stance()
	steps(1)
	check(g.goofy and ro.body.joint("hand_f").distance_to(front) > 0.1, "goofy turns the rider round")
	g.goofy = false
	g._load()
	check(g.goofy, "and is saved")
	g.switch_stance()

	var early: Color = g.scenery.air.fog_light_color
	ro.day_at = 0.75
	steps(1)
	check(absf(g.scenery.hour - 0.75) < 0.01 and g.scenery.air.fog_light_color != early, "the day goes by, and the light with it")
	g._save()
	ro.day_at = 0.0
	g._load()
	check(absf(ro.day_at - 0.75) < 0.01, "and it goes on where it was the next time")

	touch(w * 0.5, true)
	steps(60)
	check(not ro.resting and g.steer_thumb() == 0.0 and ro.rider.speed > 0.5, "a thumb down sets off; the middle is straight")
	drag(w * 0.7)
	var some := g.steer_thumb()
	drag(w * 0.95)
	check(some > 0.1 and some < 0.8 and g.steer_thumb() == 1.0, "progressive by the thumb's place (%.2f, then 1)" % some)
	drag(w * 0.05)
	check(g.steer_thumb() == -1.0, "left is left")
	drag(w * 0.5, 80.0)
	check(g.press() == 1.0, "pulling the thumb down presses")
	drag(w * 0.5)

	run_down(12.0)
	steps(90)
	var flat := trace()
	check(flat.x < -0.005 and flat.x > -0.05, "a flat board only prints the snow (%.3f m)" % flat.x)
	drag(w * 0.85)
	steps(30)
	var cut := trace()
	check(cut.x < -0.03 and cut.x > -0.14 and cut.x < flat.x * 1.4, "on its edge it cuts a line in it (%.3f m)" % cut.x)
	check(cut.y > 0.004, "with the snow heaped on its side (%.3f m)" % cut.y)
	drag(w * 0.5)
	# a second finger must not jump when it leaves
	run_down(8.0)
	touch(w * 0.9, true, 1)
	touch(w * 0.9, false, 1)
	steps(3)
	check(not ro.rider.air and absf(g.steer_thumb()) < 0.01, "a second finger coming and going changes nothing")
	touch(w * 0.5, false)
	steps(1)
	check(ro.rider.air, "lifting the thumb jumps")
	# in the air: only a swipe is a trick. [what, from, to, seconds it takes, seconds before it moves, spin, flip]
	var mid := Vector2(w * 0.5, 1300.0)
	for how: Array in [
			["a thumb back down and resting", mid, mid, 0.0, 0.0, 0.0, 0.0],
			["one put down far to the side, to steer", Vector2(w * 0.85, 1300), Vector2(w * 0.85, 1300), 0.0, 0.0, 0.0, 0.0],
			["one that comes down and settles a little", mid, mid + Vector2(70, 40), 0.1, 0.0, 0.0, 0.0],
			["one that slides over to steer", mid, mid + Vector2(230, 0), 0.4, 0.0, 0.0, 0.0],
			["one that rests, then moves fast", mid, mid + Vector2(230, 0), 0.08, 0.3, 0.0, 0.0],
			["a swipe right", mid, mid + Vector2(230, 10), 0.12, 0.0, 1.0, 0.0],
			["a swipe left", mid, mid + Vector2(-230, 10), 0.12, 0.0, -1.0, 0.0],
			["a swipe up", mid, mid + Vector2(15, -200), 0.12, 0.0, 0.0, 1.0],
			["a swipe down", mid, mid + Vector2(15, 150), 0.12, 0.0, 0.0, -1.0]]:
		_hang()
		touch(how[1].x, false)
		steps(6)
		_finger(how[1], true)
		for i in 30:
			var t: float = i * Game.STEP
			_finger((how[1] as Vector2).lerp(how[2], clampf((t - how[4]) / maxf(how[3], 0.001), 0.0, 1.0)))
			steps(1)
		var r := ro.rider
		check(r.air and signf(snappedf(r.spin, 0.01)) == how[5] and signf(snappedf(r.flip, 0.01)) == how[6], "%s: %s" % [how[0], "a trick" if how[5] != 0.0 or how[6] != 0.0 else "nothing"])
		touch(how[2].x, false)
		steps(1)
		check(r.twist == 0.0 and r.tumble == 0.0, "and lifted, it asks for no more")
	# over a kicker with the thumb never off the glass, steering hard
	_hang()
	_finger(mid, true)
	ro.game.take_drop()
	for i in 20:
		_finger(mid + Vector2(230 if i > 6 else 0, 0))
		steps(1)
	check(ro.rider.spin == 0.0, "a thumb that never left the glass: nothing")
	touch(w * 0.5, false)
	run_down(8.0)
	steps(1)
	touch(w * 0.5, true)
	touch(w * 0.5, true)
	var redrawn := false
	for i in 60:
		g.snow._dirty = false
		ro.rider.air = true
		ro.rider.pos += Vector3(0, 0, -0.4)
		g.snow.press(ro.rider)
		redrawn = redrawn or g.snow._dirty
	check(redrawn, "the snow ahead is redrawn in the air too")
	touch(w * 0.5, false)
	run_down(8.0)
	check(g.snow.dent_at(mark.x, mark.y) == 0.0, "put somewhere else, the snow is fresh")

	var tucked := RiderBody.joints(0.92, 0.0, 1.0)
	var stood := RiderBody.joints(0.15, 0.0, 0.0)
	for grab: float in [1.0, -1.0]:
		var j := RiderBody.joints(0.92, 0.0, 1.0, 0.0, 0.0, grab)
		var hand: Vector3 = j["hand_b" if grab > 0.0 else "hand_f"].origin
		check(hand.y < 0.35 and absf(hand.x) < 0.45, "and a hand goes down to the board (%.2f m over it)" % hand.y)
	check(stood.pelvis.origin.y - tucked.pelvis.origin.y > 0.2, "in the air the legs fold and the board comes up (%.2f m)" % (stood.pelvis.origin.y - tucked.pelvis.origin.y))
	for how: Array in [[0.0, 0.0, 0.0], [1.1, 1.0, 0.0], [1.1, -1.0, 0.0], [0.9, 0.0, 1.0]]:
		var j := RiderBody.joints(how[0], how[1], how[2])
		for s in ["f", "b"]:
			var thigh: float = j["thigh_" + s].origin.distance_to(j["shin_" + s].origin)
			var shin: float = j["shin_" + s].origin.distance_to(j["foot_" + s].origin)
			if absf(thigh - RiderBody.THIGH) > 0.02 or absf(shin - RiderBody.SHIN) > 0.02:
				check(false, "the legs keep their length at %s (%.2f, %.2f)" % [how, thigh, shin])

	ro.open_map()
	steps(5)
	check(ro.state == Roam.MAP, "MAP")
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(ro.state == Roam.RIDE, "Back leaves it")
	ro.autoplay = Guide.new(g.mountain.info.pistes[0].line)
	ro.drop(ro.autoplay.line[0], 0.0, 5.0)
	steps(200)
	var t0 := Time.get_ticks_usec()
	steps(600)
	print("  a frame's script costs %.2f ms here" % ((Time.get_ticks_usec() - t0) / 600000.0))
	print("game test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	g.queue_free()
	await process_frame
	quit(1 if fails else 0)


## High over the mountain, with two seconds to fall.
func _hang() -> void:
	run_down(12.0)
	var r := g.roam.rider
	r.pos.y += 25.0
	r.air = true
	r.air_time = 0.2
	r._can_pop = false


func _finger(at: Vector2, press := false) -> void:
	var e: InputEvent = InputEventScreenTouch.new() if press else InputEventScreenDrag.new()
	if press:
		e.pressed = true
	e.position = at
	root.push_input(e, true)
