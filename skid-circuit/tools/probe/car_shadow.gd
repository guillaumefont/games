extends SceneTree
## The race cars' shadows where they are hardest: in the air, on a bridge, in a tunnel, by the crowd. As car_light.gd:
## ... --script tools/probe/car_shadow.gd -- <out dir> <circuit id> <day|night> then <circuit>_<day|night>_<air|over|under|crowd>.png
var g: Game
var a: PackedStringArray


func _init() -> void:
	a = OS.get_cmdline_user_args()
	Save.set_setting("tutorial_offered", true)
	Save.set_setting("night", "on" if a[2] == "night" else "off")
	await process_frame
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	var def := Tracks.by_id(a[1])
	Save.set_setting("car_model", Sim.CLASS_MODELS[Sim.track_class(def)][0])
	g.start_race(def, {"mode": "drift_race"})
	g.set_process(false)
	await process_frame
	var t := g.race.track
	await _shot("air", t.n / 3, 1.6)
	if not t.crossings.is_empty():
		await _shot("under", t.crossings[0][0], 0.0)
		await _shot("over", t.crossings[0][1], 0.0)
	var crowd = g.world.crowd_node()
	if crowd and not crowd.people().is_empty():
		var p: Vector2 = crowd.people()[-1][0]
		var best := 0
		for i in t.n:
			if t.pos(i).distance_to(p) < t.pos(best).distance_to(p):
				best = i
		await _shot("crowd", best, 0.0, (p - t.pos(best)) * 0.6)
	quit()


func _shot(name: String, at: int, lift: float, aside := Vector2.ZERO) -> void:
	var t := g.race.track
	for k in g.race.cars.size():
		var c: Sim.Car = g.race.cars[k]
		c.idx = (at + [0, 0, -5, -5][k % 4] + t.n) % t.n
		var p := t.pos(c.idx, [-1.8, 1.8, -1.8, 1.8][k % 4]) + aside
		c.level = t.over[c.idx]
		c.x = p.x; c.y = p.y; c.h = t.heading(c.idx) + [0.0, 0.5, -0.5, 0.2][k % 4]; c.va = c.h; c.s = 29.0
		c.air = lift > 0.0
		c.z = t.height(c.idx, c.x, c.y) + lift
	for k in 60:
		g.world.update_camera(0.05, root.get_visible_rect().size)
	for l in g.get_children():
		if l is CanvasLayer:
			l.visible = false
	for f in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a[0], a[1], a[2], name])
