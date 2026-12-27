extends SceneTree
## The real scene under touches: thumb down starts, its place steers, lifting jumps, the board dents
## the snow, the finish card, AGAIN, Back.

var fails := 0
var g: Game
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


func drag(x: float) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = Vector2(x, 1300)
	root.push_input(e, true)


func pull(x: float, down: float) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = Vector2(x, 1300.0 + down)
	root.push_input(e, true)


## The deepest and the highest of the snow across the way, a metre behind the rider.
func trace() -> Vector2:
	var way := Vector2(g.rider.vel.x, g.rider.vel.z).normalized()
	var o := Vector2(g.rider.pos.x, g.rider.pos.z) - way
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
		g.step()


## Rides the lesson with a thumb that does what it is told `late` seconds after it is told. `deaf`: it
## never does. Gives what was said, when time was slowest and how the lesson went.
func lesson(w: float, late: float, deaf := false) -> Dictionary:
	g.wait()
	g.taught = false
	touch(w * 0.5, true)
	g._process(0.0)
	var out := {"cues": [], "words": [], "time": 0.0, "at": 0.0, "pumped": 0, "jumped": 0, "nets": 0, "push": 0.0, "race": g.lesson == null}
	var orders := []               # [due, aim, lift]
	var held := true
	while g.lesson and out.time < 150.0:
		var l := g.lesson
		if out.cues.is_empty() or out.cues[-1] != l.cue:
			out.cues.append(l.cue)
		if out.words.is_empty() or out.words[-1] != g.said:
			out.words.append(g.said)
		orders.append([out.time + late, l.aim, l.lift])
		while orders.size() > 1 and orders[1][0] <= out.time:
			orders.pop_front()
		var o: Array = orders[0]
		if orders[0][0] <= out.time and not deaf:
			var up: bool = o[2]
			if up == held:
				held = not up
				touch(w * 0.5, held)
			if held:
				var k: float = o[1].x
				pull(w * (0.5 + 0.5 * signf(k) * lerpf(Game.DEAD, Game.FULL, absf(k))), o[1].y * 80.0)
		out.pumped = l.pumped
		out.jumped = l.jumped
		out.push = g.push
		out.at = g.rider.s
		out.nets += 1 if g.rider.tangled else 0
		g._process(Game.STEP)
		out.time += Game.STEP
	touch(w * 0.5, false)
	return out


func lessons(w: float) -> void:
	for late: float in [0.15, 0.4]:
		var o := lesson(w, late)
		print("  %.2f s late: %s" % [late, o])
		check(not o.race and g.lesson == null and g.state == Game.WAIT and g.taught and not g.race.solo, "told and done %.2f s later: through the lesson in %.0f s, then to the gate" % [late, o.time])
		check(o.push > 0.5 and o.pumped >= 3 and o.jumped >= 1 and o.nets == 0, "with a push, %d rollers pumped, %d jumps" % [o.pumped, o.jumped])
	var d := lesson(w, 0.2, true)
	print("  deaf: ", d)
	check(d.time < 149.0 and d.words.has("ONCE MORE") and d.words.has("PULL ON THE BLUE") and d.pumped == 0, "a thumb that never does it is told again, and still gets out (%.0f s)" % d.time)
	g.wait()
	g.taught = false
	touch(w * 0.5, true)
	for i in 400:
		g._process(Game.STEP)
		if g.state == Game.RUN:
			break
		if i > 60:
			pull(w * 0.5, 80.0)
	touch(w * 0.5, false)
	for i in 30:
		g._process(Game.STEP)
	var s := g.rider.s
	for i in 60:
		g._process(Game.STEP)
	check(g.rider.s - s < 0.1 and not g.rider.air and "THUMB" in g.lesson.cue, "a thumb that slips off stops time, and doesn't jump")
	g.hud._again.pressed.emit()
	check(g.lesson == null and g.state == Game.WAIT and g.taught, "SKIP leaves for the race")


func _initialize() -> void:
	print("Game test")
	if FileAccess.file_exists(Game.SAVE):
		DirAccess.remove_absolute(Game.SAVE)
	root.size = Vector2i(720, 1440)
	Game.autostart = false
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.taught = true
	var w := g.get_viewport().get_visible_rect().size.x
	check(g.state == Game.WAIT, "waits at the top")
	var b := g.hud._update.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = b
		root.push_input(e, true)
		g._process(0.0)
	check(g.state == Game.WAIT, "a tap on CHECK FOR UPDATES doesn't start the run")
	check(g.cam.position.distance_to(g.rider.pos) < 20.0 and g.cam.position.distance_to(g.rider.pos) > 4.0, "the camera is behind the riders from the first picture")
	var before := g.goofy
	var front: Vector3 = g.body.joint("hand_f")
	b = g.hud._stance.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = b
		root.push_input(e, true)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = down
		m.position = b
		root.push_input(m, true)
	g._process(0.0)
	var flipped: Vector3 = g.body.joint("hand_f")
	check(g.goofy != before and g.state == Game.WAIT and flipped.distance_to(front) > 0.1, "the stance button turns the rider round, and doesn't start the race")
	g._load()
	check(g.goofy != before, "and the stance is saved")
	g.goofy = false
	g._stances()
	touch(w * 0.5, true)
	g._process(0.0)
	check(g.state == Game.COUNT and g.rider.speed == 0.0, "thumb down calls the race: a countdown")
	for i in 30:
		g._process(0.1)
	check(g.state == Game.RUN and g.steer() == 0.0 and g.race.riders.all(func(r: Rider) -> bool: return r.speed > 4.0), "then all four drop in; the middle is straight")
	drag(w * 0.7)
	var some := g.steer()
	drag(w * 0.95)
	check(some > 0.1 and some < 0.8 and g.steer() == 1.0, "progressive by the thumb's place (%.2f, then 1)" % some)
	drag(w * 0.05)
	check(g.steer() == -1.0, "left is left")
	drag(w * 0.5)
	steps(150)
	var flat := trace()
	check(flat.x < -0.005 and flat.x > -0.04, "a flat board only prints the snow (%.3f m)" % flat.x)
	drag(w * 0.85)
	steps(30)
	var cut := trace()
	check(cut.x < -0.03 and cut.x > -0.12, "on its edge it cuts a line in a thin layer (%.3f m)" % cut.x)
	check(cut.x < flat.x * 1.5, "deeper than the flat board's print")
	check(cut.y > 0.004, "with the snow heaped on its side (%.3f m)" % cut.y)
	drag(w * 0.5)
	# a second finger must not jump when it leaves
	touch(w * 0.9, true, 1)
	touch(w * 0.9, false, 1)
	g.rider.place(1140.0, 8.0)
	steps(3)
	check(not g.rider.air and absf(g.steer()) < 0.01, "a second finger coming and going changes nothing")
	touch(w * 0.5, false)
	steps(1)
	check(g.rider.air, "lifting the thumb jumps")
	touch(w * 0.5, true)
	var redrawn := false
	for i in 60:
		g.snow._dirty = false
		g.rider.air = true
		g.rider.pos += Vector3(0, 0, -0.4)
		g.snow.press(g.rider)
		redrawn = redrawn or g.snow._dirty
	check(redrawn, "the snow ahead is redrawn in the air too")
	var tucked := RiderBody.joints(0.92, 0.0, 1.0)
	var stood := RiderBody.joints(0.15, 0.0, 0.0)
	check(stood.pelvis.origin.y - tucked.pelvis.origin.y > 0.2, "in the air the legs fold and the board comes up (%.2f m)" % (stood.pelvis.origin.y - tucked.pelvis.origin.y))
	for how: Array in [[0.0, 0.0, 0.0], [1.1, 1.0, 0.0], [1.1, -1.0, 0.0], [0.9, 0.0, 1.0]]:
		var j := RiderBody.joints(how[0], how[1], how[2])
		for s in ["f", "b"]:
			var thigh: float = j["thigh_" + s].origin.distance_to(j["shin_" + s].origin)
			var shin: float = j["shin_" + s].origin.distance_to(j["foot_" + s].origin)
			if absf(thigh - RiderBody.THIGH) > 0.02 or absf(shin - RiderBody.SHIN) > 0.02:
				check(false, "the legs keep their length at %s (%.2f, %.2f)" % [how, thigh, shin])
	g.autoplay = Bot.new()
	g.rider.place(g.course.finish - 60.0, 20.0)
	steps(400)
	check(g.state == Game.DONE and g.best > 0.0 and g.hud._end.visible, "the finish shows the time")
	g.wait()
	check(g.state == Game.WAIT and g.rider.s < 20.0 and g.snow.dent_at(mark.x, mark.y) == 0.0, "AGAIN: back to the top, fresh snow")
	g.autoplay = null
	g.drop_in()
	g.rider.place(150.0, 16.0, g.course.at(g.course.cw, 150.0) - 1.0)
	g.rider.dir += 1.2
	steps(200)
	g.draw_frame(0.0)
	check(g.state == Game.DONE and g.race.out[g.race.me] and g.hud._end_time.text == "DNF" and g.race.place_of(g.race.me) == 4, "into the net: a crash, DNF, last (state %d, %s)" % [g.state, g.hud._end_time.text])
	g.wait()
	check(not g.race.out[g.race.me] and g.state == Game.WAIT, "AGAIN starts afresh")
	# the push at the gate: pulled down while it counts, let go early, on time or late
	var speeds := {}
	for t: float in [-0.5, -0.05, 0.05, 0.35]:
		g.wait()
		touch(w * 0.5, true)
		g._process(0.0)
		pull(w * 0.5, 80.0)
		check(g.press() == 1.0 or t != 0.05, "pulling the thumb down presses")
		var n := 0
		var up := false
		while n < 400 and (g.state == Game.COUNT or g.race.clock < 0.7):
			n += 1
			if not up and (g.count <= -t if g.state == Game.COUNT else g.race.clock >= t):
				up = true
				pull(w * 0.5, 0.0)
			g._process(Game.STEP)
			if g.state == Game.RUN and not speeds.has(t) and up and g.race.clock > maxf(t, 0.0) + 0.02:
				speeds[t] = g.rider.speed
		touch(w * 0.5, false)
	check(speeds[-0.05] > 7.5 and speeds[0.05] > 7.5, "let go as the gate drops: a perfect push (%s)" % [speeds])
	check(speeds[-0.5] < 4.5 and speeds[0.35] < speeds[0.05] and speeds[0.35] > 5.0, "too early hits the gate, late gives less")
	lessons(w)
	g.wait()
	g._on_room(2, [true, false, true, false], 0)
	g.draw_frame(0.0)
	check(g.race.me == 2 and g.people() == 2 and not g.race.hosting and "2 riders" in g.hud._gate.text, "online: someone else at the gate, and we sit where the server says")
	g._on_go()
	check(g.state == Game.COUNT, "the server starts the race")
	g.drop_in()
	steps(5)
	g._on_lost()
	check(g.people() == 1 and g.race.hosting, "the line drops: bots ride on in their place")
	g.wait()
	g.best = 0.0
	g._load()
	check(g.best > 0.0, "the best time is saved")
	g.drop_in()
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(g.state == Game.WAIT, "Back leaves the run")
	g.autoplay = Bot.new()
	g.drop_in()
	steps(300)
	var t0 := Time.get_ticks_usec()
	steps(600)
	print("  a step costs %.2f ms here" % ((Time.get_ticks_usec() - t0) / 600000.0))
	print("game test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	g.queue_free()
	await process_frame
	quit(1 if fails else 0)
