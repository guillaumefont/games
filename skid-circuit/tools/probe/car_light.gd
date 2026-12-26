extends SceneTree
## The cars in the light: a row of four paints across the road at each place, as light.gd otherwise:
## xvfb-run godot --path . --rendering-method gl_compatibility --resolution 720x1280 --script tools/probe/car_light.gd --
## <out dir> <circuit id> <day|night> <places, 0..1, by commas> [--unbaked]. Then <id>_<day|night>[_unbaked]_<n>.png.
var g: Game
var a: PackedStringArray
var places := []
var f := 0
var n := 0


func _init() -> void:
	a = OS.get_cmdline_user_args()
	places = Array(a[3].split(","))
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(g)


func _process(_dt: float) -> bool:
	f += 1
	if f == 3:
		Save.set_setting("tutorial_offered", true)
		Save.set_setting("night", "on" if a[2] == "night" else "off")
		var def := Tracks.by_id(a[1])
		Save.set_setting("car_model", Sim.CLASS_MODELS[Sim.track_class(def)][0])
		g.start_race(def, {"mode": "drift_race"})
		g.set_process(false)
	if f < 3:
		return false
	if n >= places.size():
		return true
	if f % 4 == 3:
		var t := g.race.track
		for k in g.race.cars.size():
			var c: Sim.Car = g.race.cars[k]
			c.idx = (int(float(places[n]) * t.n) + [0, 0, 4, 4][k % 4] * 2 + t.n * 2) % t.n
			var p := t.pos(c.idx, [-1.5, 1.8, -1.5, 1.8][k % 4])
			c.x = p.x; c.y = p.y; c.h = t.heading(c.idx); c.va = c.h; c.s = 29.0
			c.vx = cos(c.h) * c.s; c.vy = sin(c.h) * c.s; c.z = t.height(c.idx, c.x, c.y)
		g.world.snap_camera()
		for k in 60:
			g.world.update_camera(0.05, root.get_visible_rect().size)
		for l in g.get_children():
			if l is CanvasLayer:
				l.visible = false
	elif f % 4 == 2:
		_save.call_deferred(n)
		n += 1
	return false


func _save(k: int) -> void:
	print("%s %d: %d draw calls, %d triangles" % [a[1], k, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	root.get_texture().get_image().save_png("%s/%s_%s%s_%d.png" % [a[0], a[1], a[2], "_unbaked" if a.has("--unbaked") else "", k])
