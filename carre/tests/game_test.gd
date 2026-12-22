extends SceneTree
## The real scene under touches: thumb down starts, its place steers, lifting jumps, the skis dent
## the snow, the finish card, AGAIN, Back.

var fails := 0
var g: Game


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


func steps(n: int) -> void:
	for i in n:
		g.step()


func _initialize() -> void:
	print("Game test")
	if FileAccess.file_exists(Game.SAVE):
		DirAccess.remove_absolute(Game.SAVE)
	root.size = Vector2i(720, 1440)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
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
	touch(w * 0.5, true)
	g._process(0.0)
	check(g.state == Game.RUN and g.steer() == 0.0, "thumb down drops in; the middle is straight")
	drag(w * 0.7)
	var some := g.steer()
	drag(w * 0.95)
	check(some > 0.1 and some < 0.8 and g.steer() == 1.0, "progressive by the thumb's place (%.2f, then 1)" % some)
	drag(w * 0.05)
	check(g.steer() == -1.0, "left is left")
	drag(w * 0.5)
	steps(150)
	var p := g.rider.pos
	var heap := 0.0
	var line := 0.0
	for i in range(-30, 31):
		heap = maxf(heap, g.snow.dent_at(p.x + i * 0.05, p.z + 1.0))
		line = minf(line, g.snow.dent_at(p.x + i * 0.05, p.z + 1.0))
	check(line < -0.03 and line > -0.12, "the skis leave thin lines in a thin layer (%.3f m)" % line)
	check(heap > 0.004, "with the snow heaped on their sides (%.3f m)" % heap)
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
	for i in 60:
		g.snow._dirty = false
		g.rider.air = true
		g.rider.pos += Vector3(0, 0, -0.4)
		g.snow.press(g.rider)
	check(g.snow._dirty, "the snow ahead is redrawn in the air too")
	g.autoplay = Bot.new()
	g.rider.place(g.course.finish - 60.0, 20.0)
	steps(400)
	check(g.state == Game.DONE and g.best > 0.0 and g.hud._end.visible, "the finish shows the time")
	g.wait()
	check(g.state == Game.WAIT and g.rider.s < 20.0 and g.snow.dent_at(p.x, p.z + 1.0) == 0.0, "AGAIN: back to the top, fresh snow")
	g.autoplay = null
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
