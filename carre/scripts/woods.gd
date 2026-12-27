class_name Woods
extends Node3D
## The forest and the loose rocks: spruces, and larches bare and rust-coloured in winter. Each 128 m of
## mountain holds its trees three times, from full branches close by to plain cones across the valley.

const BLOCK := 128.0
const NEAR := 150.0
const MID := 620.0
const END := 6500.0

## The full trees' shadows are drawn from the simpler ones.
const Cast := {OFF = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, ONLY = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY}

var _wood := StandardMaterial3D.new()
var _hidden: Array[Node3D] = []


func setup(m: Mountain) -> void:
	_wood.vertex_color_use_as_albedo = true
	_wood.roughness = 1.0
	_wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	# seen through when they come between the camera and the rider
	_wood.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	_wood.distance_fade_min_distance = 9.0
	_wood.distance_fade_max_distance = 16.0
	var spruce := [_tree(6, 9, false), _cone(3, 5, false), _cone(1, 4, false)]
	var larch := [_tree(7, 7, true), _cone(3, 5, true)]
	var blocks := {}
	var f := m.firs
	for i in range(0, f.size(), 3):
		var k := Vector2i(floori(f[i] / BLOCK), floori(f[i + 1] / BLOCK))
		if not blocks.has(k):
			blocks[k] = [PackedInt32Array(), PackedInt32Array()]
		var rusty := fposmod(sin(f[i] * 12.99 + f[i + 1] * 78.2) * 437.5, 1.0) < 0.10 + 0.30 * smoothstep(-0.2, 0.5, sin(f[i] * 0.011) * cos(f[i + 1] * 0.013))
		blocks[k][1 if rusty else 0].append(i)
	for k: Vector2i in blocks:
		var mid := m.on((k.x + 0.5) * BLOCK, (k.y + 0.5) * BLOCK)
		var both: PackedInt32Array = blocks[k][0] + blocks[k][1]
		var tints := _tints(m, both, blocks[k][0].size())
		var n0: int = blocks[k][0].size()
		_stand(m, blocks[k][0], tints.slice(0, n0), mid, spruce[0], 0.0, NEAR, Cast.OFF)
		_stand(m, blocks[k][0], tints.slice(0, n0), mid, spruce[1], 0.0, NEAR, Cast.ONLY)
		_stand(m, blocks[k][0], tints.slice(0, n0), mid, spruce[1], NEAR, MID, Cast.OFF)
		_stand(m, blocks[k][1], tints.slice(n0), mid, larch[0], 0.0, NEAR, Cast.OFF)
		_stand(m, blocks[k][1], tints.slice(n0), mid, larch[1], 0.0, NEAR, Cast.ONLY)
		_stand(m, blocks[k][1], tints.slice(n0), mid, larch[1], NEAR, MID, Cast.OFF)
		for i in range(n0, both.size()):
			tints[i] *= Color(1.7, 0.95, 0.75)
		_stand(m, both, tints, mid, spruce[2], MID, END, Cast.OFF)
	_rocks(m)


## Shows only what stands in `box`.
func only(box: Rect2) -> void:
	for n in _hidden:
		n.visible = true
	_hidden.clear()
	for n: Node3D in get_children():
		if not box.has_point(Vector2(n.position.x, n.position.z)):
			n.visible = false
			_hidden.append(n)


## Darker in the mountain's shade, and no two alike.
func _tints(m: Mountain, list: PackedInt32Array, _n: int) -> PackedColorArray:
	var out := PackedColorArray()
	for i in list:
		var x := m.firs[i]
		var z := m.firs[i + 1]
		var p := Vector2i(((Vector2(x, z) - m.origin) / m.cell).round()).clamp(Vector2i.ZERO, m.size - Vector2i.ONE)
		var sun := m.light_map.get_pixelv(p).b
		var c := Color(0.50, 0.60, 0.80).lerp(Color.WHITE, sun)
		out.append(c * (0.86 + 0.14 * sin(z * 1.7)))
	return out


func _stand(m: Mountain, list: PackedInt32Array, tints: PackedColorArray, mid: Vector3, mesh: Mesh, from: float, to: float, cast: GeometryInstance3D.ShadowCastingSetting) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for k in list.size():
		var x := m.firs[list[k]]
		var z := m.firs[list[k] + 1]
		var tall := m.firs[list[k] + 2]
		var wide := tall * (1.0 + 0.22 * sin(x * 3.1))
		var b := Basis(Vector3.UP, x * 7.0).scaled(Vector3(wide, tall, wide))
		b = Basis(Vector3(sin(z * 5.0), 0, cos(x * 5.0)).normalized(), 0.05 * sin(x + z)) * b
		mm.set_instance_transform(k, Transform3D(b, Vector3(x, m.height(x, z) - 0.1, z) - mid))
		var c := tints[k]
		mm.set_instance_color(k, Color(c.r, c.g, c.b))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _wood
	mi.position = mid
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = cast
	add_child(mi)


## A conifer 1 m tall: skirts of branches with snow lying on them; a larch is thin, open and brown.
static func _tree(tiers: int, tips: int, larch: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color("6e4526") if larch else Color("1f4a45")
	var dark := Color("40291b") if larch else Color("14332f")
	var snow := Color(0.72, 0.62, 0.56) if larch else Color(0.90, 0.94, 1.0)
	var bark := Color("4a382e")
	for i in 5:
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		var top := 0.95 if larch else 0.25
		var p := [Vector3(cos(a) * 0.020, -0.05, sin(a) * 0.020), Vector3(cos(b) * 0.020, -0.05, sin(b) * 0.020)]
		var q := [Vector3(p[0].x * 0.3, top, p[0].z * 0.3), Vector3(p[1].x * 0.3, top, p[1].z * 0.3)]
		for v: Vector3 in [p[0], q[0], p[1], p[1], q[0], q[1]]:
			st.set_color(bark)
			st.set_normal(Vector3(v.x, 0, v.z).normalized())
			st.add_vertex(v)
	for t in tiers:
		var f := float(t) / tiers
		var y0 := (0.22 + 0.66 * f) if larch else (0.10 + 0.74 * f)
		var r := (0.17 if larch else 0.21) * pow(1.0 - f, 0.8) + 0.02
		var top := y0 + (0.10 if larch else 0.27 - 0.08 * f)
		for i in tips:
			var off := t * 0.9
			var a := TAU * i / tips + off
			var mid := a + TAU * 0.5 / tips
			var b := a + TAU / tips
			var droop := 0.03 * (1.0 - f) + 0.008 * sin(i * 5.1 + t)
			var in_ := 0.30 if larch else 0.62
			var va := Vector3(cos(a) * r * in_, y0 + 0.035, sin(a) * r * in_)
			var vb := Vector3(cos(b) * r * in_, y0 + 0.035, sin(b) * r * in_)
			var tip := Vector3(cos(mid) * r, y0 - droop, sin(mid) * r)
			var peak := Vector3(0, top, 0)
			var half_a := peak.lerp(va, 0.62)
			var half_b := peak.lerp(vb, 0.62)
			var out := Vector3(cos(mid), 0.75, sin(mid)).normalized()
			for tri in [[peak, half_a, half_b, leaf, leaf], [half_a, va, tip, leaf, snow], [half_a, tip, half_b, leaf, snow], [half_b, tip, vb, leaf, snow]]:
				for k in 3:
					var v: Vector3 = tri[k]
					var tipness := smoothstep(0.35, 1.0, Vector2(v.x, v.z).length() / r)
					st.set_color((tri[3] as Color).lerp(tri[4], tipness * 0.95))
					st.set_normal((out + Vector3(v.x, 0, v.z).normalized() * 0.5).normalized())
					st.add_vertex(v)
			for v: Vector3 in [va, Vector3(0, y0 + 0.05, 0), tip, tip, Vector3(0, y0 + 0.05, 0), vb]:
				st.set_color(dark)
				st.set_normal(Vector3.DOWN)
				st.add_vertex(v)
	return st.commit()


## The same tree from further off: a few skirts, or one.
static func _cone(tiers: int, sides: int, larch: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color("5e3d27") if larch else Color("1b3f3b")
	var rim := Color(0.44, 0.32, 0.25) if larch else Color(0.27, 0.39, 0.41)
	if tiers == 1:
		leaf = Color("1f4643")
		rim = Color(0.21, 0.33, 0.35)
	for t in tiers:
		var f := float(t) / tiers
		var y0 := 0.08 + 0.74 * f
		var r := (0.13 if larch else 0.18) * pow(1.0 - f, 0.8) + 0.02
		var top := 1.0 if t == tiers - 1 else y0 + 0.42
		for i in sides:
			var a := TAU * i / sides + t
			var b := TAU * (i + 1) / sides + t
			var out := Vector3(cos((a + b) * 0.5), 0.7, sin((a + b) * 0.5)).normalized()
			var p := [Vector3(0, top, 0), Vector3(cos(a) * r, y0, sin(a) * r), Vector3(cos(b) * r, y0, sin(b) * r)]
			for k in 3:
				st.set_color(leaf if k == 0 else rim)
				st.set_normal(out)
				st.add_vertex(p[k])
	return st.commit()


## Boulders, with the snow still on their backs.
func _rocks(m: Mountain) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	const KINDS := 4
	const PATCH := 192.0
	var kinds := range(KINDS).map(func(k: int) -> ArrayMesh: return _boulder(k))
	var patches := {}
	for i in range(0, m.rocks.size(), 3):
		var at := Vector3i(floori(m.rocks[i] / PATCH), floori(m.rocks[i + 1] / PATCH), i / 3 % KINDS)
		if not patches.has(at):
			patches[at] = []
		patches[at].append(i)
	for at: Vector3i in patches:
		var list: Array = patches[at]
		var mid := m.on((at.x + 0.5) * PATCH, (at.y + 0.5) * PATCH)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[at.z]
		mm.instance_count = list.size()
		for k in list.size():
			var i: int = list[k]
			var x := m.rocks[i]
			var z := m.rocks[i + 1]
			var r := m.rocks[i + 2]
			var n := m.normal(x, z).lerp(Vector3.UP, 0.5).normalized()
			var b := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, x * 3.0)
			mm.set_instance_transform(k, Transform3D(b.scaled(Vector3.ONE * r), Vector3(x, m.height(x, z) - r * 0.18, z) - mid))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = mid
		mi.visibility_range_end = 1100.0
		add_child(mi)


static func _boulder(kind: int) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 12
	s.rings = 7
	var a := s.get_mesh_arrays()
	var n := FastNoiseLite.new()
	n.seed = kind
	n.frequency = 0.55
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	var place: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in place.size():
		var v := place[i]
		place[i] = v * (0.95 + 0.55 * n.get_noise_3dv(v * 1.4)) * Vector3(1.0, 0.72, 0.85 + 0.1 * kind)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, index.size(), 3):
		var p := [place[index[t]], place[index[t + 1]], place[index[t + 2]]]
		var f: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
		if f.length() < 1e-5:
			continue
		f = f.normalized()
		var snowy := smoothstep(0.45, 0.75, f.y)
		var c := Color(0.33, 0.30, 0.29).lerp(Color(0.45, 0.40, 0.36), fposmod(t * 0.37, 1.0)).lerp(Color(0.88, 0.91, 0.96), snowy)
		for v: Vector3 in p:
			st.set_color(c)
			st.set_normal(f)
			st.add_vertex(v * (1.0 + 0.06 * snowy))
	return st.commit()
