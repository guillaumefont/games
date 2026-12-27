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

const WOOD := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
// what a branch in the shade gets from the snow all round it
const vec3 BOUNCE = vec3(0.10, 0.12, 0.15);
void fragment() {
	// seen through when they come between the camera and the rider
	float seen = smoothstep(9.0, 16.0, length(VERTEX));
	if (seen < 0.999 && fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584)))) >= seen) { discard; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.35);
	EMISSION = COLOR.rgb * BOUNCE;
}
"""

var _wood := ShaderMaterial.new()
var _hidden: Array[Node3D] = []


func setup(m: Mountain) -> void:
	_wood.shader = Shader.new()
	_wood.shader.code = WOOD
	var spruce := [_tree(6, 9, false), _cone(4, 6, false), _cone(2, 3, false)]
	var laden := [_tree(6, 9, false, 1.0), _cone(4, 6, false, 1.0)]
	var larch := [_tree(7, 7, true), _cone(4, 5, true)]
	var blocks := {}
	var f := m.firs
	for i in range(0, f.size(), 3):
		var k := Vector2i(floori(f[i] / BLOCK), floori(f[i + 1] / BLOCK))
		if not blocks.has(k):
			blocks[k] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		var rusty := fposmod(sin(f[i] * 12.99 + f[i + 1] * 78.2) * 437.5, 1.0) < 0.10 + 0.30 * smoothstep(-0.2, 0.5, sin(f[i] * 0.011) * cos(f[i + 1] * 0.013))
		# higher up, snow has frozen onto the branches
		var white := fposmod(sin(f[i] * 4.7 + f[i + 1] * 31.9) * 91.7, 1.0) < smoothstep(-330.0, -90.0, m.height(f[i], f[i + 1]) + 60.0 * sin(f[i] * 0.013) * sin(f[i + 1] * 0.017))
		blocks[k][2 if white else (1 if rusty else 0)].append(i)
	for k: Vector2i in blocks:
		var mid := m.on((k.x + 0.5) * BLOCK, (k.y + 0.5) * BLOCK)
		var both := PackedInt32Array()
		var tints := PackedColorArray()
		for kind in 3:
			var list: PackedInt32Array = blocks[k][kind]
			var own := _tints(m, list)
			var full: Array = [spruce, larch, laden][kind]
			_stand(m, list, own, mid, full[0], 0.0, NEAR, Cast.OFF)
			_stand(m, list, own, mid, full[1], 0.0, NEAR, Cast.ONLY)
			_stand(m, list, own, mid, full[1], NEAR, MID, Cast.OFF)
			for i in own.size():
				own[i] *= [Color.WHITE, Color(1.7, 0.95, 0.75), Color(6.0, 3.6, 4.0)][kind]
			both.append_array(list)
			tints.append_array(own)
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
func _tints(m: Mountain, list: PackedInt32Array) -> PackedColorArray:
	var out := PackedColorArray()
	for i in list:
		var x := m.firs[i]
		var z := m.firs[i + 1]
		var p := Vector2i(((Vector2(x, z) - m.origin) / m.cell).round()).clamp(Vector2i.ZERO, m.size - Vector2i.ONE)
		var sun := m.light_map.get_pixelv(p).b
		var c := Color(0.56, 0.65, 0.84).lerp(Color.WHITE, sun)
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
static func _tree(tiers: int, tips: int, larch: bool, frost := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color("6e4526") if larch else Color("27493a")
	var dark := Color("40291b") if larch else Color("183226")
	var snow := Color(0.72, 0.62, 0.56) if larch else Color(0.90, 0.94, 1.0)
	var bark := Color("4a382e")
	leaf = leaf.lerp(Color(0.66, 0.73, 0.82), frost * 0.75)
	dark = dark.lerp(Color(0.30, 0.38, 0.48), frost * 0.6)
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
static func _cone(tiers: int, sides: int, larch: bool, frost := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color("5e3d27") if larch else Color("213f33")
	var rim := Color(0.44, 0.32, 0.25) if larch else Color(0.52, 0.62, 0.66)
	if tiers == 2:
		leaf = Color("26463a")
		rim = Color(0.25, 0.37, 0.39)
	leaf = leaf.lerp(Color(0.62, 0.69, 0.78), frost * 0.7)
	rim = rim.lerp(Color(0.90, 0.93, 0.98), frost * 0.9)
	for t in tiers:
		var f := float(t) / tiers
		var y0 := 0.08 + 0.76 * f
		var r := (0.14 if larch else 0.20) * pow(1.0 - f, 0.85) + 0.015
		var top := 1.0 if t == tiers - 1 else y0 + 1.25 / tiers * (1.0 - 0.25 * f) + 0.06
		for i in sides:
			var a := TAU * i / sides + t * 0.8
			var b := TAU * (i + 1) / sides + t * 0.8
			var out := Vector3(cos((a + b) * 0.5), 0.7, sin((a + b) * 0.5)).normalized()
			# branches reach out and hang on one side of each face, and are shorter on the other: a ragged skirt
			var low := r * (0.16 if tiers > 2 else 0.0)
			var p := [Vector3(0, top, 0), Vector3(cos(a) * r * 0.80, y0 + low, sin(a) * r * 0.80), Vector3(cos(b + 0.12) * r * 1.16, y0 - low, sin(b + 0.12) * r * 1.16)]
			for k in 3:
				st.set_color(leaf if k == 0 else (rim if k == 2 else leaf.lerp(rim, 0.45)))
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


## A block split off a cliff: flat faces, layered stone, and a thick cushion of snow on whatever looks up.
static func _boulder(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + kind
	var planes: Array[Plane] = [Plane(Vector3(0.12, 1, 0.1).normalized(), rng.randf_range(0.42, 0.62)), Plane(Vector3.DOWN, 0.6)]
	for i in 6:
		var a := TAU * (i + rng.randf_range(-0.28, 0.28)) / 6.0
		planes.append(Plane(Vector3(cos(a), rng.randf_range(-0.25, 0.35), sin(a)).normalized(), rng.randf_range(0.62, 1.0)))
	for i in 3:
		var a := TAU * rng.randf()
		planes.append(Plane(Vector3(cos(a), rng.randf_range(0.7, 1.2), sin(a)).normalized(), rng.randf_range(0.66, 0.85)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(p: Vector3, q: Vector3, r: Vector3, c: Color) -> void:
		var n := (r - p).cross(q - p)
		if n.length() < 1e-6:
			return
		for v: Vector3 in [p, q, r]:
			st.set_color(c)
			st.set_normal(n.normalized())
			st.add_vertex(v)
	var white := Color(0.93, 0.95, 0.99)
	for at in planes.size():
		var pl := planes[at]
		var side := pl.normal.cross(Vector3.RIGHT if absf(pl.normal.x) < 0.8 else Vector3.UP).normalized()
		var up := side.cross(pl.normal)
		var mid := pl.normal * pl.d
		var face := PackedVector3Array([mid + side * 4 + up * 4, mid - side * 4 + up * 4, mid - side * 4 - up * 4, mid + side * 4 - up * 4])
		for other in planes.size():
			if other != at and face.size() > 2:
				face = Geometry3D.clip_polygon(face, planes[other])
		if face.size() < 3:
			continue
		mid = Vector3.ZERO
		for v in face:
			mid += v / face.size()
		if (face[2] - face[0]).cross(face[1] - face[0]).dot(pl.normal) < 0.0:
			face.reverse()
		var c := Color(0.31, 0.27, 0.25).lerp(Color(0.47, 0.40, 0.34), rng.randf())
		for i in face.size():
			var p := face[i]
			var q := face[(i + 1) % face.size()]
			if pl.normal.y < 0.55:
				# two beds of stone, the lower one a little darker
				var p2 := p.lerp(mid, 0.45)
				var q2 := q.lerp(mid, 0.45)
				var k := c.darkened(0.12 * float(i % 3))
				tri.call(p, q, q2, k)
				tri.call(p, q2, p2, k)
				tri.call(p2, q2, mid, c.lightened(0.05))
				continue
			var lift := Vector3.UP * (0.10 + 0.05 * pl.normal.y)
			var p1 := mid + (p - mid) * 1.04
			var q1 := mid + (q - mid) * 1.04
			var p2 := mid + (p - mid) * 0.90 + lift
			var q2 := mid + (q - mid) * 0.90 + lift
			tri.call(p1, q1, q2, white.darkened(0.04))
			tri.call(p1, q2, p2, white.darkened(0.04))
			tri.call(p2, q2, mid + lift * 1.5, white)
	return st.commit()
