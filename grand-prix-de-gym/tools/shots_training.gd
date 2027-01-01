extends SceneTree
## Screenshots of the free training (menu, then each apparatus during a move). Same command as
## tools/shots.gd, plus --fixed-fps 60: frames between the shots are not drawn, so they are very
## short without it. (Remove the render_loop_enabled switch if the game gets GPU particles.)

func wait(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		if i >= n - 4:
			RenderingServer.render_loop_enabled = true
		await process_frame


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await wait(30)
	root.get_texture().get_image().save_png(out.path_join("train_menu.png"))
	for s: Array in [["floor", ["salto", "double"], 20], ["beam", ["biche", "sortieT"], 20], ["bars", ["lacher", "pirouette"], 60], ["vault", ["double", "vrille", "run"], 200]]:
		game.begin_training(s[0])
		await wait(40)
		if s[0] == "vault":
			root.get_texture().get_image().save_png(out.path_join("train_vault_ready.png"))
		for k: String in s[1]:
			game.hud.train.move_pressed.emit(k)
		await wait(int(s[2]))
		root.get_texture().get_image().save_png(out.path_join("train_%s.png" % s[0]))
	quit()
