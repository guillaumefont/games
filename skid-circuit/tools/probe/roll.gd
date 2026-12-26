extends SceneTree
## The cars' body roll (View3D.Lean), from the real game: frames of your car on autopilot, as the race sees it.
## xvfb-run godot --path . --fixed-fps 30 --script tools/probe/roll.gd -- <out dir> <track id> <class> <first s> <last s> [flat]
## flat: the bodies held upright, to compare. Prints how far your car's body leans.
var g: Game
var a: PackedStringArray
var f := 0
var n := 0
var most := 0.0


func _init() -> void:
	a = OS.get_cmdline_user_args()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(g)


func _process(_dt: float) -> bool:
	f += 1
	if f == 3:
		seed(1)
		Save.set_setting("tutorial_offered", true)
		Save.set_setting("night", "off")
		Save.set_setting("car_model", Sim.CLASS_MODELS[a[2]][2])
		g.touch_seen = true
		g.autoplay = true
		g.start_race(Tracks.by_id(a[1]), {"mode": "drift", "car_class": a[2]})
	if f < 4:
		return false
	if f == 4 and a.size() > 5:
		for e in g.world.view3d._cars:
			e[3].body.transform = Transform3D.IDENTITY
			e[3].body = Node3D.new()  # what leans now is out of sight
	var now := g.race.time
	var on := now >= float(a[3])
	RenderingServer.render_loop_enabled = now >= float(a[3]) - 0.2
	for e in g.world.view3d._cars:
		if on and e[0] == g.player:
			most = maxf(most, absf(e[3].roll))
	if on:
		root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [a[0], n], 0.92)
		n += 1
	if now > float(a[4]):
		print("%s %s: leans up to %.1f deg" % [a[1], a[2], rad_to_deg(most)])
		return true
	return false
