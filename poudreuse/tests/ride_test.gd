extends SceneTree
## Roaming the station on skis (Guillaume, 2026-12-21: "I want to roam in the station, all slopes
## available, and challenge starts when I cross flags"). Every piste's groomed line goes
## down (never climbing more than a skated catwalk); a skier following it (the follower bot, steering like a finger) goes through its
## start flags (that starts its challenge) and reaches its finish in a fair time with few falls;
## no fir on a piste; the real scene: SKI -> roam -> flags start a race -> finish -> a lift.


var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	if OS.get_environment("RIDE_SCENE_ONLY") != "1":
		_slopes()
	await _scene()
	print("ride_test: %s" % ("OK" if fails == 0 else "%d failures" % fails))
	quit(1 if fails > 0 else 0)


## The bot down piste k from just above its flags: [flags crossed, finished, seconds, falls].
static func run_bot(st: Station, k: int, limit := 480.0) -> Array:
	var at := st.point(k, st.starts[k] - 8.0)
	var s := Skier.new(st, at, 6.0)
	var d := st.direction(k, st.starts[k] - 8.0)
	s.heading = atan2(d.x, d.y)
	var t := 0.0
	var dt := 1.0 / 60.0
	var started := false
	var clock := 0.0                 # all the time spent, before the flags too
	while t < limit and clock < limit * 1.5:
		clock += dt
		var before := s.pos
		Ride.skate(s, st, dt)
		s.step(dt, Ride.bot_steer(s, st, k))
		if not started:
			started = st.crossed_start(before, s.pos) == k
		else:
			t += dt
			if st.finished(k, s.pos):
				return [true, true, t, s.crashes]
		if not started and s.pos.distance_to(at) > 120.0:
			return [false, false, t, s.crashes]
	return [started, false, t, s.crashes]


func _slopes() -> void:
	var t0 := Time.get_ticks_msec()
	var good := 0
	var total := 0
	var m := Mountain.new()
	var r := Resort.new(m)
	var st := Station.new(m, r)
	for k in r.pistes.size():
		var p: Dictionary = r.pistes[k]
		var line: Dictionary = st.lines[k]
		var gy: PackedFloat32Array = line.gy
		var tag := "piste %d %s" % [k + 1, p.name]
		# the snow along the line never climbs more than a skater can push up (over 40 m)
		var along: PackedFloat32Array = line.along
		var pts0: PackedVector2Array = line.pts
		var steep := 0.0
		for i in range(10, pts0.size()):
			var a := st.height(pts0[i - 10].x, pts0[i - 10].y)
			var b := st.height(pts0[i].x, pts0[i].y)
			steep = maxf(steep, (b - a) / (along[i] - along[i - 10]))
		check(gy[gy.size() - 1] < gy[0] - 25.0, "%s: the groomed line drops" % tag)
		var on := 0
		var pts: PackedVector2Array = line.pts
		for i in range(0, pts.size(), 3):
			if st.tree_hit(pts[i].x, pts[i].y, Station.HALF_W) != Vector2.INF:
				on += 1
		check(on == 0, "%s: %d firs on the piste" % [tag, on])
		var res := run_bot(st, k)
		var avg: float = (line.length - st.starts[k] - Station.FINISH_AT) / maxf(res[2], 0.01)
		print("  %s (%s, %.1f km): %s in %.0f s, %.0f km/h avg, %d falls" % [tag, ["green", "blue", "red", "black"][p.level],
			line.length / 1000.0, "finished" if res[1] else "NOT finished", res[2], avg * 3.6, res[3]])
		check(res[0], "%s: the bot goes through the start flags" % tag)
		total += 1
		if res[1] and res[3] <= 2 and avg > 4.0 and steep < 0.1:
			good += 1
		else:
			print("    rough: %s" % tag)
	# the station is drawn by hand: every piste must ride clean
	print("  %d of %d pistes ridden clean by the bot" % [good, total])
	check(good == total, "every piste rides clean (%d of %d)" % [good, total])
	print("  slopes: %d ms" % (Time.get_ticks_msec() - t0))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _scene() -> void:
	# no menu: the app opens on the skis, standing on a flat patch at the top of the mountain
	var view: MountainView = load("res://scenes/main.tscn").instantiate()
	root.add_child(view)
	await _frames(8)
	var ride := view.ride
	check(ride != null, "the app opens straight onto the skis")
	if ride == null:
		return
	check(not view._ui.visible, "no menu on screen")
	var highest := -INF
	for st in ride.resort.stations:
		highest = maxf(highest, ride.resort.stations[st].y)
	var here0 := ride.world_pos()
	check(absf(ride.station.height(here0.x, here0.y) - highest) < 3.0, "the skier starts at the top station (%d m)" % int(highest))
	check(ride.station.grad(here0.x, here0.y).length() < 0.03, "on a flat patch (grade %.3f)" % ride.station.grad(here0.x, here0.y).length())
	check(ride.skier.speed < 0.1, "standing still")
	ride.set_physics_process(false)
	for i in 60:
		ride.skier.step(1.0 / 60.0, 0.0)
	check(ride.skier.speed < 0.5, "and stays put on the flat (%.2f m/s)" % ride.skier.speed)
	# skating: alternate left and right, each switch a push; holding one side only turns
	for i in 6:
		for j in 12:
			ride.skate_by_hand(1.0 if i % 2 == 0 else -1.0, 1.0 / 60.0)
			ride.skier.step(1.0 / 60.0, 0.0)
	check(ride.skier.speed > 3.0, "left, right, left... skates off (%.1f m/s)" % ride.skier.speed)
	ride.start_on_top()
	for j in 72:
		ride.skate_by_hand(1.0, 1.0 / 60.0)
		ride.skier.step(1.0 / 60.0, 0.0)
	check(ride.skier.speed < 0.5, "holding one side does not skate (%.2f m/s)" % ride.skier.speed)
	ride.set_physics_process(true)
	# MAP: the map (with its update button); SKI comes back to the top
	var stop0: Button = ride._ui.get_node("Stop")
	stop0.pressed.emit()
	await _frames(3)
	check(view.ride == null and view._ui.visible, "MAP shows the map")
	check(view._ui.get_node_or_null("Updater") != null or view.updater != null, "the update button is on the map")
	var ski: Button = view._ui.get_node("Ski")
	check(ski.visible, "SKI button on the map")
	ski.pressed.emit()
	await _frames(6)
	ride = view.ride
	check(ride != null, "SKI opens the station")
	if ride == null:
		return
	check(not view._ui.visible, "the map's buttons hide while skiing")
	check(ride.cam.current, "the chase camera is on")
	check(ride._chunks.size() > 50, "detailed snow round the skier (%d chunks)" % ride._chunks.size())
	var here1 := ride.world_pos()
	check(absf(ride.station.height(here1.x, here1.y) - highest) < 3.0, "SKI starts at the top again")
	check(ride.challenge == -1, "roaming, no race at first")
	# a finger on the right turns right (+1), on the left turns left, in the middle goes straight
	var w := root.get_visible_rect().size.x
	for c in [[w * 0.95, 1.0], [w * 0.05, -1.0], [w * 0.5, 0.0]]:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = Vector2(c[0], 900)
		t.pressed = true
		root.push_input(t, true)
		check(is_equal_approx(ride.steer_input(), c[1]), "finger at %d steers %d (got %.2f)" % [c[0], c[1], ride.steer_input()])
		t.pressed = false
		root.push_input(t, true)
	# the flags of a piste start its race; its finish stops the clock
	ride.set_physics_process(false)
	ride.autoplay = true
	var k := 0
	ride.put_at_start(k, -10.0)
	for i in 300:
		ride._physics_process(1.0 / 60.0)
		if ride.challenge == k:
			break
	check(ride.challenge == k, "through piste 1's flags: its race starts")
	check(ride._chip.visible and ride._clock.visible, "the race's name and clock show")
	check(ride.has_node("Finish"), "the finish arch is up")
	var end := ride.station.point(k, ride.station.lines[k].length - Station.FINISH_AT - 6.0)
	ride.skier.place(end)
	for i in 120:
		ride._physics_process(1.0 / 60.0)
		if ride.challenge < 0:
			break
	check(ride.challenge == -1, "past the finish: the race ends")
	check(ride._toast.visible, "the result card shows")
	check(ride.best.has(k), "the time is kept")
	# into a lift's bottom station: up at its top
	var l: Dictionary = ride.resort.lifts[1]
	ride._lift_cool = 0.0
	ride.skier.place(Vector2(l.a.x, l.a.z) + Vector2(5, 5))
	ride._physics_process(1.0 / 60.0)
	check(ride.world_pos().distance_to(Vector2(l.b.x, l.b.z)) < 60.0, "a lift takes the skier up")
	# MAP: back to the map
	var stop: Button = ride._ui.get_node("Stop")
	stop.pressed.emit()
	await _frames(3)
	check(view.ride == null, "MAP goes back to the map")
	check(view._ui.visible and view.cam.current, "the map is back")
	view.queue_free()
	await _frames(2)
