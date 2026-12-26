extends SceneTree
## Writes what stands round each circuit for tools/light/bake.py to light (needs a real renderer, for the
## MultiMeshes): xvfb-run godot --path . --rendering-method gl_compatibility --script tools/light/export.gd --
## --unbaked --day <out dir> [circuit ids]. Per circuit <id>.json + <id>.bin, per theme <theme>.kinds.*
var g: Game
var out := ""
var ids: Array = []
var frame := 0
var themes := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			continue
		if out == "":
			out = a
		else:
			ids.append(a)
	if ids.is_empty():
		ids = Tracks.variants()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(g)


func _process(_dt: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	if ids.is_empty():
		return true
	var id: String = ids.pop_front()
	g.start_race(Tracks.by_id(id), {"mode": "drift"})
	g.world.view3d.set_active(true)
	_write(id, g.world)
	return false


func _write(id: String, w: World) -> void:
	var bin := FileAccess.open("%s/%s.bin" % [out, id], FileAccess.WRITE)
	var meshes := []
	var seen := {}
	var things := []
	for n in w.view3d.get_children():
		if not n is GeometryInstance3D or n == w.view3d._ground_sheet or n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		if n.material_override == w.view3d._crowd_mat:
			continue  # the people move
		var mesh: Mesh = n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		if mesh.get_surface_count() == 0:
			continue  # nothing of it on this circuit (no slow corner, no tyre stacks)
		if not seen.has(mesh):
			seen[mesh] = meshes.size()
			meshes.append(_mesh(bin, mesh))
		var xfs := []
		if n is MultiMeshInstance3D:
			for k in n.multimesh.instance_count:
				xfs.append(_xf(n.transform * n.multimesh.get_instance_transform(k)))
		else:
			xfs.append(_xf(n.transform))
		things.append({"mesh": seen[mesh], "kind": n.get_meta("kind", ""), "xf": xfs})
	var t := w.track
	var line := []
	for i in range(0, t.n, 4):
		line.append([t.x[i], t.y[i], t.wall_at[i], t.over[i]])
	var r := Bake.area(w.bounds)
	var th := w.theme
	var lin := func(c: Color) -> Array:
		var l := c.srgb_to_linear()
		return [l.r, l.g, l.b]
	var f := FileAccess.open("%s/%s.json" % [out, id], FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": id, "print": w.view3d.planted, "rect": [r.position.x, r.position.y, r.size.x, r.size.y], "sun": [th.sun.x, th.sun.y], "canopy": th.get("canopy", 0.0), "casts": th.get("casts", "leaves"),
		"shade": [th.shade.r, th.shade.g, th.shade.b], "grass": lin.call(th.grass), "road": lin.call(th.road), "sand": lin.call(th.sand),
		"half": t.half, "wall": t.wall, "snowy": w.ice or th.has("snowy"), "line": line, "meshes": meshes, "things": things}))
	print(id, ": ", things.size(), " things, ", meshes.size(), " meshes")
	var theme: String = w.track.def.get("theme", "pines")
	if themes.has(theme):
		return
	themes[theme] = true
	# the shapes on their own: every kind the theme's land can plant
	var s := Scenery.new()
	s.world = w
	s.land = Scenery.LANDS[theme]
	var kinds := {}
	for k in s.land.woods + [s.land.under]:
		kinds.merge(k)
	for k in [s.land.rocks, s.land.ring] + s.land.strew + [s.land.get("prop", ""), s.land.get("inside", ""), "bank" if s.land.has("bank") else ""]:
		if k != "":
			kinds[k] = 1
	var kb := FileAccess.open("%s/%s.kinds.bin" % [out, theme], FileAccess.WRITE)
	var list := []
	for k in kinds:
		var ms := []
		for m in s._shapes(k):
			ms.append(_mesh(kb, m))
		list.append({"kind": k, "meshes": ms})
	FileAccess.open("%s/%s.kinds.json" % [out, theme], FileAccess.WRITE).store_string(JSON.stringify(list))


## Its corners, three floats each, then their colours, four floats each, at a place in the file.
func _mesh(f: FileAccess, m: Mesh) -> Dictionary:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if a[Mesh.ARRAY_INDEX] != null and a[Mesh.ARRAY_INDEX].size() > 0:
		push_error("an indexed mesh")
	var c = a[Mesh.ARRAY_COLOR]
	var at := f.get_position()
	f.store_buffer(v.to_byte_array())
	if c != null:
		f.store_buffer((c as PackedColorArray).to_byte_array())
	return {"at": at, "n": v.size(), "colours": c != null}


func _xf(x: Transform3D) -> Array:
	return [x.basis.x.x, x.basis.y.x, x.basis.z.x, x.origin.x, x.basis.x.y, x.basis.y.y, x.basis.z.y, x.origin.y, x.basis.x.z, x.basis.y.z, x.basis.z.z, x.origin.z]
