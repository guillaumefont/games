# The garage's side views of the vehicles, drawn from the game's own 3D models so the two
# can never drift apart (the hand-drawn outlines they replace still showed the old angular
# bodies after the clean look reshaped every vehicle).
# A vehicle is built once, its triangles are projected on its side (nose to the right) and
# sorted far to near; a tile then draws them as one flat-coloured 2D mesh in its paint.
extends RefCounted

const WorldView = preload("res://scripts/world_view.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
const Themes = preload("res://scripts/themes.gd")

const PROBE := Color(0.9, 0.3, 0.6)   # built in this paint, to tell painted parts from fixed ones

static var _profiles := {}   # id -> { pts, tone, fixed, paint (1 = painted), size }
static var _meshes := {}     # "id#colour" -> ArrayMesh

# The projected model of vehicle `id` in car units (x to the nose, y up, the ground at 0).
static func profile(id: String) -> Dictionary:
	if _profiles.has(id):
		return _profiles[id]
	var view := WorldView.new()
	view.th = Themes.get_theme("forest")
	var look := Cosmetics.look("signal", "none", "hemp", id)
	var car: Node3D = view._make_car(PROBE, false, look)
	var tris: Array = []   # [depth, a, b, c, tone, colour, painted]
	_collect(car, Transform3D.IDENTITY, tris)
	car.free()
	view.free()
	tris.sort_custom(func(x, y): return x[0] < y[0])
	var pts := PackedVector2Array()
	var tone := PackedFloat32Array()
	var fixed := PackedColorArray()
	var paint := PackedByteArray()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for t in tris:
		for k in 3:
			var p: Vector2 = t[1 + k]
			pts.append(p)
			lo = lo.min(p)
			hi = hi.max(p)
		tone.append(t[4])
		fixed.append(t[5])
		paint.append(1 if t[6] else 0)
	_profiles[id] = { "pts": pts, "tone": tone, "fixed": fixed, "paint": paint, "lo": lo, "hi": hi }
	return _profiles[id]

static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(si)
			var col := Color.WHITE
			var painted := false
			var scale := 1.0
			if m is ShaderMaterial:
				var c = (m as ShaderMaterial).get_shader_parameter("body")
				if c == null:
					continue
				col = c if c is Color else Color(c.x, c.y, c.z)
			elif m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.albedo_color.a < 0.99:
					continue   # the soft shadow under the car, a ghost
				col = sm.albedo_color
			else:
				continue
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var probe := WorldView.soft_col(PROBE)
			painted = absf(col.h - probe.h) < 0.03 and col.s > 0.25
			scale = col.v / probe.v if painted else 1.0
			var idx = arr[Mesh.ARRAY_INDEX]
			var count: int = idx.size() if idx != null and idx.size() > 0 else vs.size()
			for t in count / 3:
				var p: Array = []
				for k in 3:
					var vi: int = idx[t * 3 + k] if idx != null and idx.size() > 0 else t * 3 + k
					p.append(xf * vs[vi] / WorldView.U)
				var a: Vector3 = p[0]
				var b: Vector3 = p[1]
				var c3: Vector3 = p[2]
				var nrm := (b - a).cross(c3 - a)
				if nrm.length_squared() < 0.000001:
					continue
				nrm = nrm.normalized()
				# two flat tones, like the game: faces that look up are lit, the rest a shade down
				var up := absf(nrm.y)
				var tn := (1.0 if up > 0.55 else 0.9) * scale
				# glass panes sit a hair proud of the leaning cabin wall behind them: a nudge keeps a
				# pane's two triangles in front of the wall's (else the wall shows along the diagonal)
				var bias := 3.0 if col.is_equal_approx(WorldView.CC_GLASS) else 0.0
				out.append([(a.z + b.z + c3.z) / 3.0 + bias, Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c3.x, c3.y), tn, col, painted])
	for ch in n.get_children():
		_collect(ch, xf, out)

# The side view as a 2D mesh in car units (y up), painted `body`.
static func mesh(id: String, body: Color) -> ArrayMesh:
	var key := id + "#" + body.to_html()
	if _meshes.has(key):
		return _meshes[key]
	var pr := profile(id)
	var pts: PackedVector2Array = pr["pts"]
	var soft := WorldView.soft_col(body)   # the game softens a paint the same way
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for t in pts.size() / 3:
		var c: Color = soft if pr["paint"][t] == 1 else pr["fixed"][t]
		var f: float = pr["tone"][t]
		c = Color(minf(c.r * f, 1.0), minf(c.g * f, 1.0), minf(c.b * f, 1.0))
		cols[t * 3] = c
		cols[t * 3 + 1] = c
		cols[t * 3 + 2] = c
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if _meshes.size() > 48:
		_meshes.clear()   # a long garage visit tries many paints
	_meshes[key] = m
	return m
