extends SceneTree
## The baked light (Bake): every circuit has its pictures, they were made from the scenery that stands there
## now, and every shape has its shading. If this fails after changing a circuit, its
## scenery or its sun, bake again: tools/light/bake.py says how.
var g: Game
var frame := 0
var ids: Array = []
var scenes := {}
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	Save.reset()
	Save.set_setting("tutorial_offered", true)
	ids = Tracks.variants()
	var noted = JSON.parse_string(FileAccess.get_file_as_string("res://tools/light/scenes.json"))
	check(noted is Dictionary, "tools/light/scenes.json says what was baked")
	scenes = noted if noted is Dictionary else {}
	for m in Garage.MODELS:
		if View3D.LIVERY.has(m.id):
			check(CarShadow.menu_tex(m.id) != null and CarShadow.race_tex(m.id) != null, "%s has its shadows (tools/cars/shadows.py)" % m.id)
	for th in World.THEMES:
		if World.THEMES[th].has("sun"):
			check(absf((World.THEMES[th].sun as Vector2).length() / CarShadow.THROW - 1.0) < 0.06, "%s: the cars' shadows were traced for a sun this low" % th)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)


func _process(_d: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	if ids.is_empty():
		print("%d failed" % fails if fails else "all good")
		quit(1 if fails else 0)
		return true
	var id: String = ids.pop_front()
	Save.set_setting("night", "off")
	var w := _open(id)
	check(w.view3d.bake != null, "%s has its baked light" % id)
	check(int(scenes.get(id, 0)) == w.view3d.planted, "%s: baked from the scenery that stands there" % id)
	if w.view3d.bake:
		var b := w.view3d.bake
		var r := Bake.area(w.bounds)
		check(absf(b.sun_tex.get_width() / float(b.sun_tex.get_height()) - r.size.x / r.size.y) < 0.02, "%s: the pictures fit the circuit" % id)
	for n in w.view3d.get_children():
		if n is MultiMeshInstance3D and n.get_meta("kind", "leaves") != "leaves":
			var cols: PackedColorArray = (n.multimesh.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if not Array(cols).any(func(c: Color) -> bool: return c.a < 0.99):
				check(false, "%s: %s has its shading" % [id, n.get_meta("kind")])
				break
	return false


func _open(id: String) -> World:
	g.start_race(Tracks.by_id(id), {"mode": "drift"})
	g.world.view3d.set_active(true)
	return g.world
