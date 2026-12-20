extends SceneTree
## Screenshots of the real game: the domain map, the bot skiing to a start gate and through
## it, the run, its result card, the lift ride, the summit with the start gates, and the map
## with the clouds lifting.
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 \
##     --resolution 720x1440 --path . --script tools/shots.gd -- out_dir [piste_id]
## Uses a fresh save (user://poudreuse.json is moved aside and put back).

var out := "shots"
var piste := "marmottes"
var game: Node
var frame := 0
var _saved := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		piste = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var path: String = "user://poudreuse.json"
	if FileAccess.file_exists(path):
		_saved = FileAccess.get_file_as_string(path)
		DirAccess.remove_absolute(path)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func snap(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("shot ", name)


## Runs the game's physics `sec` seconds ahead inside one frame (software rendering is slow).
func ahead(sec: float) -> void:
	for k in int(sec * 60.0):
		game._physics_process(1.0 / 60.0)


func _process(_dt: float) -> bool:
	frame += 1
	match frame:
		20:
			snap("01_map")
		25:
			if piste != "marmottes":
				game.progress.open[piste] = true
				game.map.select(piste)
			game.autoplay = true
			game.go_to_gate(piste)
		40:
			snap("02_above_gate")
		41:
			while game.state == game.State.FREE:
				ahead(0.25)
			ahead(1.0)
		55:
			snap("03_through_gate")
		56:
			while not game.skier.air:
				ahead(0.1)
			ahead(0.45)
		70:
			snap("04_jump")
		71:
			ahead(26.0)
		85:
			snap("05_run")
		86:
			while game.state == game.State.RUN:
				ahead(1.0)
			ahead(2.0)
		100:
			snap("06_result")
			game.start_lift()
		101:
			ahead(2.2)
		115:
			snap("07_lift")
		116:
			while game.state == game.State.LIFT:
				ahead(0.5)
			ahead(1.5)
		130:
			snap("08_summit")
			game.show_map()
		140:
			snap("09_map_reveal")
		300:
			snap("10_map_after")
			var path: String = "user://poudreuse.json"
			DirAccess.remove_absolute(path)
			if _saved != "":
				var f := FileAccess.open(path, FileAccess.WRITE)
				f.store_string(_saved)
			return true
	return false
