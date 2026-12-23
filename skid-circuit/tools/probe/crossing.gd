extends SceneTree
## Pictures of a car going over or under where a circuit crosses itself, a few moments each, from the
## real game: xvfb-run godot --path . --script tools/probe/crossing.gd -- <out dir> <id> <over|under> <day|night> [cars]
## (cars: rivals beside you). Then <id>_<over|under>_<day|night>_<n>.png.
var g: Game
var a: PackedStringArray
var f := 0
var shots := 0
const AT := [6, 26, 40, 52, 74]  # frames after the start, at 30 a second


func _init() -> void:
	a = OS.get_cmdline_user_args()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(g)


func _process(_dt: float) -> bool:
	f += 1
	if f == 3:
		Save.set_setting("tutorial_offered", true)
		Save.set_setting("night", "on" if a[3] == "night" else "off")
		g.touch_seen = true
		var def := Tracks.by_id(a[1])
		Save.set_setting("car_model", Sim.CLASS_MODELS[Sim.track_class(def)][0])
		g.autoplay = true
		g.start_race(def, {"mode": "drift_race" if a.size() > 4 else "drift"})
		g.race.time = 1.0
		var t := g.race.track
		var x: Array = t.crossings[0]
		for k in g.race.cars.size():
			var c: Sim.Car = g.race.cars[k]
			var back := (62.0 if a[2] == "over" else 45.0) + (0.0 if c == g.player else 9.0 * (k + 1) - 14.0)
			c.idx = (int(x[1] if a[2] == "over" else x[0]) - roundi(back / t.ds) + t.n) % t.n
			var p := t.pos(c.idx, 0.0 if c == g.player else (3.5 if k % 2 else -3.5))
			c.x = p.x; c.y = p.y; c.h = t.heading(c.idx); c.va = c.h; c.s = 29.0
			c.vx = cos(c.h) * c.s; c.vy = sin(c.h) * c.s; c.z = t.height(c.idx, c.x, c.y)
			c.lap = 1
		g.world.snap_camera()
		for k in 60:
			g.world.update_camera(0.05, root.get_visible_rect().size)
	if f >= 3 and AT.has(f - 3):
		_save.call_deferred()
	return shots >= AT.size()


func _save() -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s_%s_%d.png" % [a[0], a[1], a[2], a[3], shots])
	shots += 1
