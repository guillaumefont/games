extends SceneTree
## Close-ups of a ball held still on each wire rail, to check its shadow there.
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/rail_shadow.gd -- out_dir
var out := "/tmp/zinc_rail"
var game: Node
var frame := 0
var spots := []     # [ramp index, distance along it]
var k := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 60:
		game._play()
		game.hud.visible = false
		var t: Table = game.sim.table
		for i in t.ramps.size():
			var r: Table.Ramp = t.ramps[i]
			var from := 0.0
			if r.plastic_to >= 0.0:
				from = r.plastic_to
			elif not r.wire:
				continue
			for f in [0.3, 0.7]:
				spots.append([i, lerpf(from, r.length(), f)])
		print("spots ", spots)
	if frame < 90 or k >= spots.size():
		return frame > 90 and k >= spots.size()
	var sp: Array = spots[k]
	var r: Table.Ramp = game.sim.table.ramps[sp[0]]
	var i := 0
	while i < r.cum.size() - 2 and r.cum[i + 1] < sp[1]:
		i += 1
	var t: float = (sp[1] - r.cum[i]) / maxf(r.cum[i + 1] - r.cum[i], 1e-4)
	var p: Vector3 = r.pts[i].lerp(r.pts[i + 1], t)
	for b in game.sim.balls:
		if b.state == "play":
			b.p = Vector2(p.x, p.y)
			b.v = Vector2.ZERO
			b.layer = r.layer
			b.ramp_i = i
			b.z = p.z
			break
	if (frame - 90) % 20 == 19:
		RenderingServer.frame_post_draw.connect(_grab.bind(k, Vector3(p.x, p.z + Table.BALL_R, -p.y)), CONNECT_ONE_SHOT)
		k += 1
	return false


func _grab(n: int, at: Vector3) -> void:
	var img := root.get_texture().get_image()
	img.save_png("%s/full%d.png" % [out, n])
	var s: Vector2 = game.view.get_global_transform_with_canvas() * (game.cam.unproject_position(at) * game.view.size / Vector2(game.vp.size))
	var c := Rect2i(Vector2i(s) - Vector2i(90, 90), Vector2i(180, 180)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(c)
	crop.resize(c.size.x * 3, c.size.y * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/zoom%d.png" % [out, n])
	print("shot ", n, " ", s)
