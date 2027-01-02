extends SceneTree
## Screenshots of the screen where a routine is put together (training and competition). Same command as
## tools/shots.gd, plus --fixed-fps 60: frames between the shots are not drawn, so they are very
## short without it. (Remove the render_loop_enabled switch if the game gets GPU particles.)

func wait(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		if i >= n - 4:
			RenderingServer.render_loop_enabled = true
		await process_frame


func shot(out: String, name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await wait(10)
	for s: Array in [["beam", ["saut", "biche", "salto", "roue", "chat", "pirouette", "sortieV"]], ["bars", ["soleil", "lacher", "pirouette", "sortie"]], ["vault", ["double", "vrille"]]]:
		game.app = s[0]
		game.compose(true)
		game.hud.compose.open(s[0], Routine.TRAINING, s[1])
		await wait(40)
		shot(out, "train_" + s[0])
	game.app = "floor"
	game.level = 3
	game.compose()
	await wait(40)
	shot(out, "compet_floor")
	game.hud.compose.remove(0)
	game.hud.compose.remove(0)
	await wait(5)
	shot(out, "compet_easy")
	game.hud.compose.add("salto")
	game.hud.compose.go_pressed.emit()
	await wait(200)
	shot(out, "play")
	game.ev.finish(0.01)
	await wait(30)
	shot(out, "result")
	quit()
