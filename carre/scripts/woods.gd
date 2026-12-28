class_name Woods
extends Node3D
## The forest: spruces, and larches bare and rust-coloured in winter. Each 128 m of
## mountain holds its trees three times, from full branches close by to plain cones across the valley.

const BLOCK := 128.0
const NEAR := 85.0                    # every branch
const PLAIN := 180.0                  # fewer and wider ones, then plain skirts
const MID := 620.0
const END := 6500.0

const WOOD := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
// what a branch in the shade gets from the snow all round it
const vec3 BOUNCE = vec3(0.10, 0.12, 0.15);
void fragment() {
	// seen through when they come between the camera and the rider
	float seen = smoothstep(9.0, 16.0, length(VERTEX));
	if (seen < 0.999 && fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584)))) >= seen) { discard; }
	// snow lies on top of a branch; from below it is dark needles
	vec3 c = FRONT_FACING ? COLOR.rgb : COLOR.rgb * vec3(0.30, 0.36, 0.42);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.25);
	EMISSION = c * BOUNCE;
}
"""

var _wood := ShaderMaterial.new()
var _hidden: Array[Node3D] = []


func setup(m: Mountain) -> void:
	_wood.shader = Shader.new()
	_wood.shader.code = WOOD
	var spruce := [_tree(9, 7, false), _tree(6, 5, false), _cone(4, 6, false), _cone(2, 3, false)]
	var laden := [_tree(9, 7, false, 1.0), _tree(6, 5, false, 1.0), _cone(4, 6, false, 1.0)]
	var larch := [_tree(9, 6, true), _tree(6, 5, true), _cone(4, 5, true)]
	var blocks := {}
	var f := m.firs
	for i in range(0, f.size(), 3):
		var k := Vector2i(floori(f[i] / BLOCK), floori(f[i + 1] / BLOCK))
		if not blocks.has(k):
			blocks[k] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		var here = m.area(f[i], f[i + 1])
		var kind_: String = here.kind if here else ""
		var rusty := fposmod(sin(f[i] * 12.99 + f[i + 1] * 78.2) * 437.5, 1.0) < (0.72 if kind_ == "larch" else 0.10) + 0.30 * smoothstep(-0.2, 0.5, sin(f[i] * 0.011) * cos(f[i + 1] * 0.013))
		# higher up, snow has frozen onto the branches
		var white := fposmod(sin(f[i] * 4.7 + f[i + 1] * 31.9) * 91.7, 1.0) < smoothstep(-330.0, -90.0, (400.0 if kind_ == "frost" else (-600.0 if kind_ == "larch" else m.height(f[i], f[i + 1]))) + 60.0 * sin(f[i] * 0.013) * sin(f[i + 1] * 0.017))
		blocks[k][2 if white else (1 if rusty else 0)].append(i)
	for k: Vector2i in blocks:
		var mid := m.on((k.x + 0.5) * BLOCK, (k.y + 0.5) * BLOCK)
		var both := PackedInt32Array()
		var tints := PackedColorArray()
		for kind in 3:
			var list: PackedInt32Array = blocks[k][kind]
			var own := _tints(m, list)
			var full: Array = [spruce, larch, laden][kind]
			_stand(m, list, own, mid, full[0], 0.0, NEAR)
			_stand(m, list, own, mid, full[1], NEAR, PLAIN)
			_stand(m, list, own, mid, full[2], PLAIN, MID)
			for i in own.size():
				own[i] *= [Color.WHITE, Color(1.7, 0.95, 0.75), Color(6.0, 3.6, 4.0)][kind]
			both.append_array(list)
			tints.append_array(own)
		_stand(m, both, tints, mid, spruce[3], MID, END)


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
		var out_ := Vector2(Scenery.SUN.x, Scenery.SUN.z).normalized() * (m.firs[i + 2] * 0.2 + 1.2)     # beside its own shadow
		var sun := m.sunny(x + out_.x, z + out_.y)
		var c := Color(0.56, 0.65, 0.84).lerp(Color.WHITE, sun)
		out.append(c * (0.86 + 0.14 * sin(z * 1.7)))
	return out


func _stand(m: Mountain, list: PackedInt32Array, tints: PackedColorArray, mid: Vector3, mesh: Mesh, from: float, to: float) -> void:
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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # theirs are in the light map
	add_child(mi)


## A conifer 1 m tall: a trunk and rings of drooping branches, each a blade folded along its middle with snow lying
## on it, and air between them. A larch is thin, open and brown.
static func _tree(rings: int, round_: int, larch: bool, frost := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color("6e4526") if larch else Color("22503c")
	var snow := Color(0.74, 0.60, 0.50) if larch else Color(0.90, 0.94, 1.0)
	var bark := Color("4a382e")
	leaf = leaf.lerp(Color(0.42, 0.55, 0.68), frost * 0.7)
	for i in 4:
		var p := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0))
		var q := Vector3(cos(TAU * (i + 1) / 4.0), 0, sin(TAU * (i + 1) / 4.0))
		for v: Vector3 in [p * 0.017 + Vector3(0, -0.05, 0), Vector3(0, 0.97, 0), q * 0.017 + Vector3(0, -0.05, 0)]:
			st.set_color(bark)
			st.set_normal((p + q).normalized())
			st.add_vertex(v)
	for t in rings:
		var f := float(t) / (rings - 1)
		var y := (0.24 + 0.68 * f) if larch else (0.17 + 0.77 * pow(f, 0.92))
		var long := (0.15 if larch else 0.20) * pow(1.0 - f, 0.75) + 0.028
		var many := maxi(round_ - int(f * 2.5), 4)
		for i in many:
			var a := TAU * (i + 0.5 * (t % 2)) / many + 0.35 * sin(t * 4.1 + i * 2.7)
			var r := long * (1.0 + 0.16 * sin(i * 5.3 + t * 3.7))
			var out := Vector3(cos(a), 0, sin(a))
			var wide := Vector3(-out.z, 0, out.x) * (r * (0.17 if larch else 0.31) * sqrt(54.0 / maxf(rings * round_, 1.0)) + 0.003)
			var fall := r * ((0.10 if larch else 0.42) + 0.10 * sin(i * 3.1 + t)) * (1.0 - 0.5 * f)
			var root := Vector3(0, y + 0.030 + 0.02 * (1.0 - f), 0)
			var mid := out * r * 0.56 + Vector3(0, y + 0.012 - fall * 0.30, 0)
			var tip := out * r + Vector3(0, y - fall, 0)
			var left := out * r * 0.62 - wide + Vector3(0, y - 0.014 - fall * 0.62, 0)
			var right := out * r * 0.62 + wide + Vector3(0, y - 0.014 - fall * 0.62, 0)
			var edge := leaf.lerp(snow, 0.10 + 0.45 * frost)
			for tri in [[root, left, mid, leaf, edge, snow], [root, mid, right, leaf, snow, edge], [left, tip, mid, edge, snow, snow], [mid, tip, right, snow, snow, edge]]:
				var n: Vector3 = ((tri[2] as Vector3) - tri[0]).cross((tri[1] as Vector3) - tri[0]).normalized()
				n = (n * signf(n.y) + out * 0.35 + Vector3(0, 0.35, 0)).normalized()
				for k in 3:
					st.set_color(tri[3 + k])
					st.set_normal(n)
					st.add_vertex(tri[k])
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
