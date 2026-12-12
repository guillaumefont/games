extends SceneTree
## The islands up close: each kind of port, the landmarks and the animals (needs a display):
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --resolution 540x1170 --script tools/isle_shots.gd -- /tmp/shots

var out := "/tmp/shots"
var g: Game


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var tmp := "user://isle_shots_save.json"
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	g = load("res://scenes/main.tscn").instantiate()
	g.save_path = tmp
	g.rng.seed = 7
	root.add_child(g)
	await frames(10)
	g.hud.visible = false
	g.driven = true   # the camera stays where it is put
	var done := {}
	for isl in g.isles:
		var k: String = isl.port if isl.port != "" else isl.deco
		if k == "" or done.has(k):
			continue
		done[k] = true
		var pa: float = isl.get("pa", 0.0)
		var spot: Vector3 = (isl.node as Node3D).get_meta("spot")
		var c := Vector3(isl.x, 0, isl.z) + spot
		g.P.node.position = Vector3(isl.x, 0, isl.z) + Vector3(cos(pa), 0, sin(pa)) * (float(isl.r) + 6.0)
		g.cam_off = Vector3(0, 30, 26)
		g.camera.position = c + g.cam_off
		g._aim_camera()
		g.time = 3.0
		Isles.animate(isl.node, g.time)
		await frames(10)
		await shot("ile-" + k)
	# the three kinds of ships side by side: a pirate, a corsair of the king, a merchant
	var c := Vector3(-140, 0, 140)
	var row := {"pirate": -10.0, "corsaire": 0.0, "marchand": 10.0}
	var seen := {}
	for e in g.enemies:
		if seen.has(e.kind):
			e.node.position = Vector3(400, 0, 400)
			continue
		seen[e.kind] = true
		e.node.position = c + Vector3(0, 0, row[e.kind])
		e.h = PI / 2 + 0.35
		e.node.rotation.y = e.h
	g.P.node.position = c + Vector3(0, 0, 60)
	g.cam_off = Vector3(0, 30, 24)
	g.camera.position = c + g.cam_off
	g._aim_camera()
	for e in g.enemies:
		g.anim_boat(e, 2.0, 0.016)
		e.node.position.y = 0
	await frames(10)
	await shot("flotte")
	quit()
