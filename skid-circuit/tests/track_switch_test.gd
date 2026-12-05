extends SceneTree
## Switching tracks with real frames in between (nodes queued for freeing really go): every
## open track starts from the menu with a live camera. Guillaume hit a crash on the second
## and third quick race circuits (2026-12-05): the camera was freed with the old track.

var g: Game
var frame := 0
var ids: Array = []
var k := -1
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	Save.reset()
	Save.set_setting("tutorial_offered", true)
	for cup in Cups.ALL:
		Save.offer_trophy(cup.id, 1)  # open every track
	ids = Cups.open_tracks()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)


func _process(_d: float) -> bool:
	frame += 1
	if frame % 4 != 0:
		return false
	if k >= 0:
		var cam_ok := is_instance_valid(g.world.cam) and g.get_viewport().get_camera_2d() == g.world.cam
		check(cam_ok and g.state == "race" and g.world.track.def.id == ids[k], "quick race on %s: camera live" % ids[k])
		g._on_action("quit", null)
	k += 1
	if k >= ids.size():
		print("all checks passed" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails else 0)
		return true
	g._on_action("quick", ids[k])
	return false
