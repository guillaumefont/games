extends SceneTree
## Film strips of the gymnast's figures, seen from the side, to check them frame by frame (one file per
## apparatus and level, one picture every STEP seconds of the routine, left to right, top to bottom):
##   xvfb-run -s "-screen 0 400x400x24" godot --rendering-driver opengl3 --resolution 240x240 --path . --script tools/film.gd -- out_dir beam:9 floor:5 ...

const STEP := 4                    ## frames (at 60 per second) between two pictures
const COLS := 14


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var arena := Arena.new()
	root.add_child(arena)
	var g := Gymnast.new()
	root.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	cam.current = true
	await process_frame
	RenderingServer.render_loop_enabled = false
	DirAccess.make_dir_recursive_absolute(args[0])
	for spec: String in args.slice(1):
		var app := spec.get_slice(":", 0)
		var ev := Game.make_event(app, int(spec.get_slice(":", 1)), 1)
		g.ground = func(x: float, z: float, py: float) -> float: return arena.ground_y(app, x, z, py)
		arena.show_only(app)
		arena.marks_root.visible = false
		for c in arena.get_children():
			if c is MultiMeshInstance3D:
				c.visible = false      # no crowd: easier to read, faster to draw
		var pics: Array[Image] = []
		var n := 0
		var look := Vector3.INF
		while not (ev.is_done() and ev.result_in <= 0.0) and n < 60 * 60:
			n += 1
			_play(ev)
			ev.update(1.0 / 60.0)
			g.apply(ev.pose(), 1.0 / 60.0)
			var running: bool = ev is VaultEvent and (ev as VaultEvent).phase == "run" and (ev as VaultEvent).x < 250.0
			if n % STEP != 0 or running:
				continue
			var p := g.pelvis_pos()
			if ev is BarsEvent and (ev as BarsEvent).phase != "landed":
				p = Vector3(clampf(p.x, -0.3, 2.4), 1.4, 0)
			look = p
			var side := Vector3(0, 0, 1)
			if ev is FloorEvent and not ev.anim.is_empty():
				side = Vector3(0, 0, 1).rotated(Vector3.UP, ev.anim.yaw)
			elif ev is FloorEvent and not ev.current().is_empty():
				side = Vector3(0, 0, 1).rotated(Vector3.UP, ev.current().yaw)
			cam.look_at_from_position(look + side * (5.2 if ev is BarsEvent else 2.4) + Vector3(0, 0.25, 0), look)
			await process_frame                    # moves the nodes; only this one frame is drawn
			RenderingServer.force_draw(false)
			pics.append(root.get_texture().get_image())
		var w := pics[0].get_width()
		var sheet := Image.create(w * COLS, w * ceili(pics.size() / float(COLS)), false, pics[0].get_format())
		for i in pics.size():
			sheet.blit_rect(pics[i], Rect2i(0, 0, w, w), Vector2i(i % COLS, i / COLS) * w)
		sheet.save_png(args[0].path_join("%s-%s.png" % [app, spec.get_slice(":", 1)]))
		print(spec, ": ", pics.size(), " pictures")
	quit()


## Plays well: each move at its best moment.
func _play(ev: GymEvent) -> void:
	if ev is VaultEvent and (ev as VaultEvent).phase in ["ready", "run"]:
		ev.tap(400.0)
	var cd := ev.current()
	if not cd.is_empty() and ev.perfect_now():
		ev.gesture(cd.dir)
