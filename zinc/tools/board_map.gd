extends SceneTree
## The labelled board map: the whole table without the title card, plus where each named
## element lands on screen. Then tools/board_map.py draws the callouts.
##   xvfb-run -a -s "-screen 0 720x1560x24" godot --rendering-driver opengl3 --resolution 720x1560 --path . --script tools/board_map.gd -- out_dir
##   python3 tools/board_map.py out_dir
## Names follow the code. Keep this list in step with the layout.
const ELEMENTS := [
	["Left flipper", "FLIP_L", Vector2(18.0, 13.0)],
	["Right flipper", "FLIP_R", Vector2(30.0, 13.0)],
	["Upper flipper (hanging)", "FLIP_U", Vector2(44.6, 50.0)],
	["Strip behind the upper flipper", "UBODY", Vector2(47.4, 48.0)],
	["Left inlane", "inlane 0", Vector2(6.0, 27.0)],
	["Right inlane", "inlane 1", Vector2(42.0, 27.0)],
	["Left outlane + kickback", "outlane 0", Vector2(2.1, 25.0)],
	["Right outlane", "outlane 1", Vector2(45.9, 25.0)],
	["Inlane guides", "GUIDE_A/B", Vector2(9.0, 18.0)],
	["Slingshots", "SLING", Vector2(10.0, 25.5)],
	["Corner guides", "CORNER", Vector2(6.0, 9.0)],
	["Drain", "DRAIN", Vector2(24.0, 2.0)],
	["Commandes (orders)", "ORDERS", Vector2(24.0, 27.5)],
	["Bonus multipliers", "mult", Vector2(24.0, 49.0)],
	["Le zinc (centre wireform)", "WIRE_PATH", Vector2(24.0, 60.0)],
	["Le comptoir (counter ramp)", "RAMP_PATH", Vector2(9.3, 76.0)],
	["Ramp return (right)", "RAMP_PATH end", Vector2(47.5, 70.0)],
	["Croissants (drop targets)", "DROPS", Vector2(44.6, 67.0)],
	["La carte (stand-ups)", "STANDUPS", Vector2(22.0, 81.0)],
	["La caisse (saucer)", "SCOOP", Vector2(40.5, 86.0)],
	["Orbit + spinner", "ORBIT", Vector2(2.3, 77.0)],
	["Cups (pop bumpers)", "BUMPERS", Vector2(31.5, 93.0)],
	["Espresso machine", "ESPRESSO", Vector2(6.7, 103.0)],
	["Deflector", "DEFLECT", Vector2(45.0, 98.0)],
	["C-A-F-E lanes", "LANE", Vector2(24.0, 112.5)],
	["Plunger lane", "LANE_X", Vector2(50.15, 30.0)],
]

var out := "/tmp/zinc_map"
var game: Node
var frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 100:
		game.hud.visible = false
		RenderingServer.frame_post_draw.connect(_grab, CONNECT_ONE_SHOT)
	return frame > 104


func _grab() -> void:
	root.get_texture().get_image().save_png(out + "/board.png")
	var cam: Camera3D = game.cam
	var vp: SubViewport = game.vp
	var off: Vector2 = game.view.global_position
	var scale := Vector2(root.size) / Vector2(root.get_visible_rect().size)
	var rows := []
	for e in ELEMENTS:
		var p: Vector2 = e[2]
		var sp := cam.unproject_position(Vector3(p.x, 1.0, -p.y))
		rows.append({"name": e[0], "code": e[1], "x": (sp.x + off.x) * scale.x, "y": (sp.y + off.y) * scale.y})
	var f := FileAccess.open(out + "/points.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()
