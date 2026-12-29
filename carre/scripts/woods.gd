class_name Woods
extends Node3D
## The forest: spruces, larches bare and rust-coloured in winter, and higher up trees white with frost. They are cut
## like folded paper, as in Tether Rally and Skidit (Guillaume, 2026-12-28: "simplify the trees ... with distant LOD"):
## skirts of flat panels with a wavy hem. One mesh serves every kind, what differs is the instance's colours, so a
## 128 m block of forest is one draw call. Lit at the corners only: no light, no shadow, nothing a pixel has to work out.

const BLOCK := 128.0
const NEAR := 120.0                   # snow and needles each on their own panels
const MID := 560.0                    # plain skirts, then a single one
const END := 6500.0

const TREES := [[5, 8, true], [4, 6, false], [1, 4, false]]              # skirts, sides, snow on panels of its own

const LEAF := [Color("2f6450"), Color("9c6238"), Color("7fa0ac")]       # spruce, larch, frosted
const SNOWY := [0.0, -0.45, 0.55]     # more or less snow than most

const WOOD := """
shader_type spatial;
render_mode cull_back, unshaded, shadows_disabled;
uniform vec3 to_sun;
uniform vec3 sun_light = vec3(0.7);
uniform vec3 shade_light = vec3(0.4);
uniform vec4 mist;
LIGHT_SUMSvarying vec3 tone;
void vertex() {
	// UV: how dark the needles are here, how much snow lies on them; the instance has their colour and its place's light
	float snowed = clamp(UV.y + INSTANCE_CUSTOM.a * step(0.01, UV.y), 0.0, 1.0);
	vec3 k = to_light(mix(INSTANCE_CUSTOM.rgb * UV.x, vec3(0.86, 0.90, 0.96), snowed) * COLOR.a);
	// The light is baked (tools/mountain/trees.py): the sun on this corner by how the tree is turned to it, the sky and
	// the snow it sees; and for the tree (COLOR), the sun at its foot, the sun at its top, how open the sky is round it.
	vec2 turn = normalize(vec2(dot(MODEL_MATRIX[0].xz, to_sun.xz) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), dot(MODEL_MATRIX[2].xz, to_sun.xz) / dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz)));
	vec4 w = CUSTOM0 * 2.0 - 1.0;
	float lit = clamp(CUSTOM0.x + w.y * turn.x + w.z * turn.y + w.w * (turn.x * turn.x - turn.y * turn.y) + (CUSTOM1.x * 4.0 - 2.0) * turn.x * turn.y, 0.0, 1.0);
	lit *= mix(COLOR.r, COLOR.g, smoothstep(0.1, 0.85, VERTEX.y));
	float open = mix(COLOR.b, 1.0, 0.7 * VERTEX.y * VERTEX.y);
	float sky = CUSTOM1.y * open;
	vec3 snow = (shade_light * 0.7 + sun_light * 0.42 * COLOR.r) * (CUSTOM1.z * open);
	vec3 soft = shade_light * sky * 1.8 + snow * 0.65;
	soft += (shade_light * 0.26 + sun_light * 0.08 * COLOR.g) * k;       // from branch to branch
	float air = 1.0 - exp(-length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * mist.a);
	tone = both(mix(k * soft, mist.rgb, air), k * sun_light * lit * 1.45 * (1.0 - air));
}
void fragment() {
#ifdef CLOSE
	// seen through when they come between the camera and the rider
	float seen = smoothstep(9.0, 16.0, length(VERTEX));
	if (seen < 0.999 && fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584)))) >= seen) { discard; }
#endif
	ALBEDO = tone;
	FOG = vec4(0.0);
}
"""

var _close := ShaderMaterial.new()
var _wood := ShaderMaterial.new()     # the same without holes: the phone can then skip what stands behind
var mats: Array[ShaderMaterial] = [_wood, _close]
var _light: PackedByteArray           # of where each tree stands
var _hidden: Array[Node3D] = []


func setup(m: Mountain) -> void:
	var code := WOOD.replace("LIGHT_SUMS", Scenery.SUMS)
	for k in 2:
		mats[k].shader = Shader.new()
		mats[k].shader.code = "#define %s\n%s" % [["PLAIN", "CLOSE"][k], code]
	_light = FileAccess.get_file_as_bytes(Mountain.DIR + "tree_stand.bin")
	var baked := FileAccess.get_file_as_bytes(Mountain.DIR + "tree_light.bin")
	var shapes: Array[Mesh] = []
	for t: Array in TREES:
		var tree := _tree(t[0], t[1], t[2])
		var n := tree.surface_get_array_len(0) * 8
		shapes.append(_lit(tree, baked.slice(0, n)))
		baked = baked.slice(n)
	var blocks := {}
	var f := m.firs
	for i in range(0, f.size(), 3):
		var k := Vector2i(floori(f[i] / BLOCK), floori(f[i + 1] / BLOCK))
		if not blocks.has(k):
			blocks[k] = [PackedInt32Array(), PackedInt32Array()]
		blocks[k][0].append(i)
		blocks[k][1].append(kind(m, f[i], f[i + 1]))
	for k: Vector2i in blocks:
		var mid := m.on((k.x + 0.5) * BLOCK, (k.y + 0.5) * BLOCK)
		var first := _stand(m, blocks[k][0], blocks[k][1], mid, shapes[0])
		_show(first, mid, _close, 0.0, NEAR)
		_show(_same(first, shapes[1]), mid, _wood, NEAR, MID)
		_show(_same(first, shapes[2]), mid, _wood, MID, END)


## What grows at a place: 0 spruce, 1 larch, 2 frosted.
static func kind(m: Mountain, x: float, z: float) -> int:
	var here = m.area(x, z)
	var kind_: String = here.kind if here else ""
	var rusty := fposmod(sin(x * 12.99 + z * 78.2) * 437.5, 1.0) < (0.72 if kind_ == "larch" else 0.10) + 0.30 * smoothstep(-0.2, 0.5, sin(x * 0.011) * cos(z * 0.013))
	# higher up, snow has frozen onto the branches
	var white := fposmod(sin(x * 4.7 + z * 31.9) * 91.7, 1.0) < smoothstep(-330.0, -90.0, (400.0 if kind_ == "frost" else (-600.0 if kind_ == "larch" else m.height(x, z))) + 60.0 * sin(x * 0.013) * sin(z * 0.017))
	return 2 if white else (1 if rusty else 0)


## How the tree that is `tall` stands there: no two turned or leaning alike.
static func place(m: Mountain, x: float, z: float, tall: float, sort: int) -> Transform3D:
	var wide := tall * (1.0 + 0.22 * sin(x * 3.1)) * (0.78 if sort == 1 else 1.0)
	var b := Basis(Vector3.UP, x * 7.0).scaled(Vector3(wide, tall, wide))
	b = Basis(Vector3(sin(z * 5.0), 0, cos(x * 5.0)).normalized(), 0.05 * sin(x + z)) * b
	return Transform3D(b, Vector3(x, m.height(x, z) - 0.1, z))


## Shows only what stands in `box`.
func only(box: Rect2) -> void:
	for n in _hidden:
		n.visible = true
	_hidden.clear()
	for n: Node3D in get_children():
		if not box.has_point(Vector2(n.position.x, n.position.z)):
			n.visible = false
			_hidden.append(n)


## The same shape with its baked light, 8 bytes a corner.
static func _lit(tree: ArrayMesh, light: PackedByteArray) -> ArrayMesh:
	var a := tree.surface_get_arrays(0)
	var one := PackedFloat32Array()             # (as bytes only the first of the four gets to the shader)
	var two := PackedFloat32Array()
	for i in light.size():
		(one if i % 8 < 4 else two).append(light[i] / 255.0)
	a[Mesh.ARRAY_CUSTOM0] = one
	a[Mesh.ARRAY_CUSTOM1] = two
	a[Mesh.ARRAY_NORMAL] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return out


func _stand(m: Mountain, list: PackedInt32Array, kinds: PackedInt32Array, mid: Vector3, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for k in list.size():
		var x := m.firs[list[k]]
		var z := m.firs[list[k] + 1]
		var tall := m.firs[list[k] + 2]
		var at := place(m, x, z, tall, kinds[k])
		mm.set_instance_transform(k, Transform3D(at.basis, at.origin - mid))
		var i := list[k]                      # (three bytes a tree, as `firs` has three numbers)
		mm.set_instance_color(k, Color(_light[i] / 255.0, _light[i + 1] / 255.0, _light[i + 2] / 255.0, 0.93 + 0.07 * sin(z * 1.7)))
		var leaf: Color = LEAF[kinds[k]]
		mm.set_instance_custom_data(k, Color(leaf.r, leaf.g, leaf.b, SNOWY[kinds[k]] + 0.12 * sin(x * 9.0)))
	return mm


## The same trees drawn with another mesh.
func _same(a: MultiMesh, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = a.instance_count
	if not a.buffer.is_empty():             # (nothing in it without a screen)
		mm.buffer = a.buffer
	return mm


func _show(mm: MultiMesh, mid: Vector3, mat: Material, from: float, to: float) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.position = mid
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # theirs are in the light map
	add_child(mi)


## A conifer 1 m tall: skirts of `sides` flat panels meeting at folds, each flaring out past the one above it, the points
## of its hem low and high in turn. Close by (`fine`) snow has panels of its own; from further off it is a gradient.
static func _tree(tiers: int, sides: int, fine: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := func(p: Array, tones: Array, away: Vector3) -> void:
		var n: Vector3 = ((p[2] as Vector3) - p[0]).cross((p[1] as Vector3) - p[0]).normalized()
		var turned := n.dot(away) < 0.0
		for k: int in ([0, 2, 1] if turned else [0, 1, 2]):
			st.set_uv(tones[k])
			st.set_normal(-n if turned else n)
			st.add_vertex(p[k])
	if fine:
		for i in 4:
			var p := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0)) * 0.022
			var q := Vector3(cos(TAU * (i + 1) / 4.0), 0, sin(TAU * (i + 1) / 4.0)) * 0.022
			face.call([p + Vector3(0, -0.06, 0), q + Vector3(0, -0.06, 0), Vector3(0, 0.4, 0)], [Vector2(0.55, 0), Vector2(0.55, 0), Vector2(0.55, 0)], p + q)
	for t in tiers:
		var f := float(t) / maxi(tiers - 1, 1)
		var last := t == tiers - 1
		var y := 0.12 + 0.66 * pow(f, 0.92) if tiers > 1 else 0.10
		var top := 1.0 if last else y + 0.36 - 0.08 * f
		var r := lerpf(0.21, 0.065, pow(f, 0.9)) if tiers > 1 else 0.16
		var tall := top - y
		var hem: Array[Vector3] = []
		for k in sides:
			var a := TAU * (k + 0.5 * (t % 2)) / sides + 0.22 * sin(t * 4.1 + k * 2.7)
			var wave := (-0.16 if k % 2 == 0 else 0.14 + 0.05 * sin(k * 5.3 + t * 2.1)) * tall if tiers > 1 else 0.0
			hem.append(Vector3(cos(a), 0, sin(a)) * r * (1.12 if k % 2 == 0 else 0.86) + Vector3(0, y + wave, 0))
		var tip := Vector3(0, top, 0)
		var dark := Vector2(0.84 + 0.22 * f, 0.0)
		for k in sides:
			var a := hem[k]
			var b := hem[(k + 1) % sides]
			var out := a + b - Vector3(0, a.y + b.y, 0) + Vector3(0, 0.05, 0)
			if fine:
				# the snow's edge follows the hem, further down on one side of each fold
				var c := a.lerp(tip, 0.26 if k % 2 == 0 else 0.12)
				var d := b.lerp(tip, 0.12 if k % 2 == 0 else 0.26)
				var white := Vector2(1.0, 0.82)
				face.call([a, b, d], [dark, dark, dark], out)
				face.call([a, d, c], [dark, dark, dark], out)
				face.call([c, d, tip], [white, white, white], out)
				face.call([b, a, Vector3(0, y + tall * 0.12, 0)], [Vector2(0.45, 0), Vector2(0.45, 0), Vector2(0.45, 0)], Vector3.DOWN)
			else:
				var rim := Vector2(0.95, 0.20)
				face.call([a, b, tip], [rim, rim, Vector2(1.0, 0.85 if tiers > 1 else 0.60)], out)
	return st.commit()
