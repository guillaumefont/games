extends SceneTree
## The shot map: from each flipper (1 left, 2 right, 3 upper), balls set on the flipper at points
## along it are flipped; where each shot goes first is recorded and drawn on the whole table.
##   xvfb-run -a -s "-screen 0 720x1560x24" godot --rendering-driver opengl3 --resolution 720x1560 --path . --script tools/shot_map.gd -- out_dir
##   python3 tools/shot_map.py out_dir
## Headless (no picture, just the tally): godot --headless --path . --script tools/shot_map.gd -- out_dir
## ZINC_BOARD=<id> maps a packed board (scripts/boards.gd) instead of Le Zinc (tally only).
const GOALS := ["ramp", "ramp_fail", "orbit", "scoop", "drop", "standup", "lane", "spinner", "bumper"]

var out := "/tmp/zinc_shots"
var game: Node
var frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if DisplayServer.get_name() == "headless":
		_save(_shots(), null)
		quit()
		return
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	if game == null:
		return true
	frame += 1
	if frame == 100:
		game.hud.visible = false
		RenderingServer.frame_post_draw.connect(_grab, CONNECT_ONE_SHOT)
	return frame > 104


func _grab() -> void:
	root.get_texture().get_image().save_png(out + "/board.png")
	_save(_shots(), game.cam)


func _shots() -> Array:
	var shots := []
	for fi in 3:
		for k in 16:
			var d := 0.12 + 0.88 * k / 15.0
			for roll in [0.0, 80.0]:
				shots.append(_shot(fi, d, roll))
	return shots


func _shot(fi: int, d: float, roll: float) -> Dictionary:
	var s := Sim.new(1, Boards.spec(OS.get_environment("ZINC_BOARD")) if OS.get_environment("ZINC_BOARD") != "" else {})
	s.start_game()
	s.ball_save = 30.0
	var f: Sim.Flipper = s.flippers[fi]
	var b: Sim.Ball = s.balls[0]
	var ang := f.angle()
	var dir := Vector2(cos(ang), sin(ang))
	var n := Vector2(-dir.y, dir.x)
	if n.y < 0.0:
		n = -n
	if fi == 2:
		n = Vector2(-0.966, 0.259)
	var r := lerpf(Table.FLIP_R1, Table.FLIP_R2, d)
	b.p = f.pivot + dir * f.len * d + n * (r + Table.BALL_R + 0.05)
	b.v = -dir * roll if fi != 2 else dir * roll
	var key := "left" if fi == 0 else "right"
	var path := [b.p]
	var hit := "none"
	for i in 160:
		s.step({key: true})
		if i % 2 == 0:
			path.append(b.p)
		for e in s.events:
			if e[0] in GOALS:
				hit = e[0] if e[0] in ["orbit", "scoop", "lane", "spinner", "bumper"] else ("ramp%d" % e[1] if e[0] == "ramp" else "%s%d" % [e[0], e[1]])
		if hit != "none" or not (b in s.balls):
			break
	path.append(b.p)
	return {"flipper": fi + 1, "d": d, "roll": roll, "hit": hit, "path": path}


func _save(shots: Array, cam: Camera3D) -> void:
	var tally := {}
	var rows := []
	for sh in shots:
		var key := "%d:%s" % [sh.flipper, sh.hit]
		tally[key] = tally.get(key, 0) + 1
		var pts := []
		if cam != null:
			var off: Vector2 = game.view.global_position
			for p in sh.path:
				var sp := cam.unproject_position(Vector3(p.x, 1.5, -p.y)) + off
				pts.append([sp.x, sp.y])
		rows.append({"flipper": sh.flipper, "d": sh.d, "roll": sh.roll, "hit": sh.hit, "pts": pts})
	var f := FileAccess.open(out + "/shots.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()
	var keys := tally.keys()
	keys.sort()
	for k in keys:
		print(k, " ", tally[k])
