extends SceneTree
## Plays a recorded tape (Sim.tape, saved by tests/route_test.gd as user://route_tape.bin) in the
## real game scene, e.g. to film it:
##   xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 --write-movie run.avi --path . --script tools/replay.gd -- <tape file>

var game: Game


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "user://route_tape.bin"
	var mission := args[1] if args.size() > 1 else "raid"
	var f := FileAccess.open(path, FileAccess.READ)
	var tape = f.get_var()
	var check := Sim.new(mission)
	for rec in tape:
		check.step_from(rec)
	print("tape: %d steps, %s in %.2f s" % [tape.size(), check.result, check.clock])
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.play(mission)
	if args.size() > 2:
		game.zoom = float(args[2])
	game.replay = tape
	print("playing ", game.sim.mission.id)
	var after := 0
	while true:
		await physics_frame
		if game.sim.result != "" or game.sim.tape.size() >= tape.size():
			after += 1
			if after > 150:
				break
	print("replayed: ", game.sim.result, " in ", game.sim.clock)
	quit()
