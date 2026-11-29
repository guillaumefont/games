extends SceneTree
## The same moments of play in four worlds, to compare shadows before and after a change (needs a
## display; shoot at phone resolution, the shadow mask is drawn at the game's 720 px width):
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --resolution 1080x1920 --script tools/shadow_shots.gd -- /tmp/shadows

var out := "/tmp/shadows"
var g: Game
## When to shoot in each world (s of play).
const AT := {0: [16, 30], 1: [16, 30], 2: [10, 24], 4: [16, 30]}


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)


func tick() -> void:
	g.hp = maxi(g.hp, 2)
	g.prel.x = lerpf(g.prel.x, sin(g.stage_t * 0.9) * 3.5, 0.05)
	g.step(1.0 / 60.0)
	await process_frame


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var tmp := "user://shadow_save.json"
	var s := Rules.fresh()
	s.up.cannon = 3
	s.hinted = true
	s.open = Campaign.count() - 1
	Rules.save_game(s, tmp)
	g = load("res://scenes/main.tscn").instantiate()
	g.save_path = tmp
	g.driven = true
	root.add_child(g)
	await process_frame
	for w in [0, 1, 2, 4]:
		g.rng.seed = 7
		g.to_hangar()
		g.pick_level(w * Campaign.PER_WORLD)
		g.launch()
		g.started = true
		g.touching = true
		g.time_k = 1.0
		var t := 0
		for at in AT[w]:
			# only the last few frames before a shot are drawn (the shadow mask needs them)
			RenderingServer.render_loop_enabled = false
			while t < 60 * at - 4:
				g.hp = maxi(g.hp, 2)
				g.prel.x = lerpf(g.prel.x, sin(g.stage_t * 0.9) * 3.5, 0.05)
				g.step(1.0 / 60.0)
				t += 1
			RenderingServer.render_loop_enabled = true
			while t < 60 * at:
				await tick()
				t += 1
			await shot("w%d-%ds" % [w + 1, at])
	quit()
