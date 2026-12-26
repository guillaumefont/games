extends SceneTree
## One scene of a film of the mountain, a guide at the controls. Each is recorded on its own:
##   xvfb-run -a -s "-screen 0 480x960x24" godot --rendering-driver opengl3 --resolution 480x960 --path . \
##     --write-movie /tmp/arete.avi --fixed-fps 30 --script tools/roam_film.gd -- arete 12
## and joined with ffmpeg. Scenes: arete, powder, air, slide, lift, cross, map.

var g: Game
var scene := ""
var left := 0.0
var t := 0.0
var spun := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	scene = args[0]
	left = float(args[1])
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.hud.get_node("Veil").visible = false
	var ro := g.roam
	ro.learnt = 9
	match scene:
		"arete":
			_run("Grande Arête", 5.0, 0)
		"piste":
			_run("Combe Noire", 5.0, 18)
		"trees":
			_run("Les Mélèzes", 6.0, 6)
		"powder":
			_way([[-640, 1190], [-600, 1050], [-590, 900], [-560, 760], [-520, 620], [-470, 480]], 7.0)
		"air":
			var c := _task("Big Air")
			_way([[c.start.x, c.start.z + 14], [c.start.x, c.start.z], [c.start.x, -400]], 1.0)
		"slide":
			var c := _task("Avalanche")
			var line := [[c.line[0].x, c.line[0].y + 14.0]]
			for q in c.line:
				line.append([q.x, q.y])
			_way(line, 2.0)
		"lift":
			ro.board(ro.resort.lifts[1])
		"cross":
			ro.close()
			g.enter_cross()
			g.taught = true
			g.autoplay = Bot.new()
			g.autoplay.link = 3.0
			g.autoplay.jumps = true
		"map":
			ro.open_map()
	if ro.state == Roam.RIDE and ro.active and args.size() > 2:
		for i in int(float(args[2]) * 60.0):      # ride a while before the film starts
			_step(Game.STEP)
		g.snow.trail.wipe()                       # none of it was drawn


func _task(name_: String) -> Challenges.One:
	for c in g.roam.tasks.all:
		if c.name == name_:
			return c
	return null


func _run(name_: String, swing: float, from: int) -> void:
	for p: Dictionary in g.mountain.info.pistes:
		if p.name == name_:
			_way(p.line.slice(from), swing)


func _way(line: Array, swing: float) -> void:
	var ro := g.roam
	ro.autoplay = Guide.new(line)
	ro.autoplay.swing = swing
	var a := ro.autoplay.line[0]
	var way := ro.autoplay.line[1] - a
	ro.drop(a, atan2(way.x, -way.y), 5.0)


func _step(dt: float) -> void:
	g.roam.frame(dt)


func _process(dt: float) -> bool:
	if left <= 0.0 or g == null or not g.is_inside_tree() or g.is_processing():
		return false
	t += dt
	if scene == "cross":
		g._process(dt)
	else:
		_step(dt)
	return t >= left
