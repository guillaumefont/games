class_name Woods
extends Node3D
## The forest: spruces, larches bare and rust-coloured in winter, and higher up trees white with frost. They are cut
## like folded paper, as in Tether Rally and Skidit (Guillaume, 2026-12-28: "simplify the trees ... with distant LOD"):
## skirts of flat panels with a wavy hem. One mesh serves every kind, what differs is the instance's colours, so a
## 128 m block of forest is one draw call. Lit at the corners only: no light, no shadow, nothing a pixel has to work out.

const BLOCK := 128.0
const SPLIT := 260.0                  # m to the middle of a block: closer, its quarters are drawn each by itself
const NEAR := 55.0                    # m to a quarter: snow and needles each on their own panels
const MID := 420.0                    # plain skirts, then a single one
const TOGETHER := 800.0               # m to the middle of four blocks: from there on they are one
const STOOD := Mountain.DIR + "stood.bin"
const FLOATS := 20                    # a tree in a MultiMesh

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
var anew := false                     # for the tool: work out how they stand, and keep it in `all_stood`
var all_stood := PackedFloat32Array()
var _blocks: Array[Block] = []
enum {NONE, QUARTERS, WHOLE, FAR}
var _eye := Vector3.INF
var _from := Vector3.INF              # where the camera was when this round began
var _next := 0                        # the block whose turn it is
var _fours: Array[Four] = []
var _split: Array[Block] = []         # those close by, never left waiting
var _box := ALL
var _box_was := ALL

const ALL := Rect2(-1e6, -1e6, 2e6, 2e6)

class Quarter:
	var box: Rect2
	var high := 0.0
	var near: MultiMeshInstance3D
	var mid_: MultiMeshInstance3D

## Four blocks together, for when they are far away: a quarter of the draw calls.
class Four:
	var mid := Vector3.ZERO
	var top := -1e9
	var all := PackedFloat32Array()
	var many := 0
	var far: MultiMeshInstance3D

class Block:
	var four: Four
	var mid: Vector3
	var shape := NONE
	var top := -1e9                    # of its highest tree
	var mid_: MultiMeshInstance3D
	var far: MultiMeshInstance3D
	var quarters: Array[Quarter] = []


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
			blocks[k] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		blocks[k][int(fposmod(f[i], BLOCK) >= BLOCK * 0.5) + 2 * int(fposmod(f[i + 1], BLOCK) >= BLOCK * 0.5)].append(i)
	var keys := blocks.keys()
	var lists: Array[PackedInt32Array] = []
	var mids := PackedVector3Array()
	for k: Vector2i in keys:
		var list := PackedInt32Array()
		for quarter: PackedInt32Array in blocks[k]:
			list.append_array(quarter)
		lists.append(list)
		mids.append(m.on((k.x + 0.5) * BLOCK, (k.y + 0.5) * BLOCK))
	# how each tree stands was worked out beforehand (tools/stands.gd): it is a phone's two seconds
	var stood := PackedFloat32Array()
	if FileAccess.file_exists(STOOD) and not anew:
		var file := FileAccess.open_compressed(STOOD, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		stood = file.get_buffer(file.get_length()).to_float32_array()
	if stood.size() != f.size() / 3 * FLOATS:
		stood.clear()
		for i in keys.size():
			stood.append_array(_stand(m, lists[i], mids[i]))
	all_stood = stood if anew else PackedFloat32Array()
	var gone := 0
	for at in keys.size():
		var k: Vector2i = keys[at]
		var b := Block.new()
		b.mid = mids[at]
		var list := lists[at]
		for i in list:
			b.top = maxf(b.top, m.height(f[i], f[i + 1]) + f[i + 2])
		var trees := stood.slice(gone, gone + list.size() * FLOATS)
		gone += trees.size()
		b.mid_ = _show(_same(trees, shapes[1], 0, list.size()), b.mid, _wood)
		b.far = _show(_some(trees, list.size(), shapes[2]), b.mid, _wood)
		var from := 0
		for q in 4:
			var n: int = blocks[k][q].size()
			if n > 0:
				var here := Quarter.new()
				here.box = Rect2(Vector2(k) * BLOCK + Vector2(q % 2, q / 2) * BLOCK * 0.5, Vector2.ONE * BLOCK * 0.5)
				here.high = m.height(here.box.get_center().x, here.box.get_center().y)
				here.near = _show(_same(trees, shapes[0], from, n), b.mid, _wood)
				here.mid_ = _show(_same(trees, shapes[1], from, n), b.mid, _wood)
				b.quarters.append(here)
			from += n
		_blocks.append(b)
	var fours := {}
	for b in _blocks:
		var k := Vector2i((Vector2(b.mid.x, b.mid.z) / (BLOCK * 2.0)).floor())
		if not fours.has(k):
			fours[k] = Four.new()
			fours[k].mid = m.on((k.x + 0.5) * BLOCK * 2.0, (k.y + 0.5) * BLOCK * 2.0)
			_fours.append(fours[k])
		b.four = fours[k]
		b.four.top = maxf(b.four.top, b.top)
		b.four.many += b.far.multimesh.instance_count
		var trees := b.far.multimesh.buffer
		var by := b.mid - b.four.mid
		for i in range(0, trees.size(), FLOATS):
			trees[i + 3] += by.x
			trees[i + 7] += by.y
			trees[i + 11] += by.z
		b.four.all.append_array(trees)
	for a in _fours:
		a.far = _show(_same(a.all, shapes[2], 0, a.many), a.mid, _wood)
		a.all.clear()
	look(Vector3.ZERO)


## Which shape every tree has from here. A block close by is drawn in four quarters, each as fine as it needs; only a
## quarter the camera is about to touch wears the paint with holes in it, for with that one the phone has to work out every
## tree behind every other.
func look(eye: Vector3, horizon: Horizon = null) -> void:
	var all := _box != _box_was or eye.distance_squared_to(_eye) > 1600.0      # somewhere else altogether
	if all or eye.distance_squared_to(_from) > 25.0 or (horizon and horizon.fresh):
		_from = eye
		_next = 0
		for b in _split.duplicate():
			_dress(b, eye, horizon)
	_eye = eye
	_box_was = _box
	if _next == 0:
		for a in _fours:
			a.far.visible = _box == ALL and a.mid.distance_to(eye) >= TOGETHER \
				and not (horizon and horizon.hides(a.mid.x - BLOCK, a.mid.z - BLOCK, BLOCK * 2.0, a.top))
	# the rest a few at a time: all of them at once is a hitch on a phone
	var last := _blocks.size() if all else mini(_next + 48, _blocks.size())
	while _next < last:
		_dress(_blocks[_next], eye, horizon)
		_next += 1


func _dress(b: Block, eye: Vector3, horizon: Horizon) -> void:
	var off := b.mid.distance_to(eye)
	var shape := FAR if off >= MID else (WHOLE if off >= SPLIT else QUARTERS)
	if not _box.has_point(Vector2(b.mid.x, b.mid.z)) or (_box == ALL and b.four.mid.distance_to(eye) >= TOGETHER) or (horizon and off > 150.0 and horizon.hides(b.mid.x - BLOCK * 0.5, b.mid.z - BLOCK * 0.5, BLOCK, b.top)):
		shape = NONE
	if shape != b.shape:
		b.mid_.visible = shape == WHOLE
		b.far.visible = shape == FAR
		if b.shape == QUARTERS:
			_split.erase(b)
			for q in b.quarters:
				q.near.visible = false
				q.mid_.visible = false
		elif shape == QUARTERS:
			_split.append(b)
		b.shape = shape
	if shape != QUARTERS:
		return
	var p := Vector2(eye.x, eye.z)
	for q in b.quarters:
		var beside := p.distance_to(p.clamp(q.box.position, q.box.end))
		var near := Vector2(beside, eye.y - q.high).length() < NEAR
		q.near.visible = near
		q.mid_.visible = not near
		if near:
			q.near.material_override = _close if beside < 22.0 else _wood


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
	_box = box
	look(_eye)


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


func _stand(m: Mountain, list: PackedInt32Array, mid: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(list.size() * FLOATS)
	var n := 0
	for k in list.size():
		var x := m.firs[list[k]]
		var z := m.firs[list[k] + 1]
		var tall := m.firs[list[k] + 2]
		var sort := kind(m, x, z)
		var at := place(m, x, z, tall, sort)
		var i := list[k]                      # (three bytes a tree, as `firs` has three numbers)
		var leaf: Color = LEAF[sort]
		var b := at.basis
		var o := at.origin - mid
		for v: float in [b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
				_light[i] / 255.0, _light[i + 1] / 255.0, _light[i + 2] / 255.0, 0.93 + 0.07 * sin(z * 1.7),
				leaf.r, leaf.g, leaf.b, SNOWY[sort] + 0.12 * sin(x * 9.0)]:
			out[n] = v
			n += 1
	return out


## `n` of the same trees, drawn with another mesh.
func _same(trees: PackedFloat32Array, mesh: Mesh, from: int, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	if not trees.is_empty() and n > 0:
		mm.buffer = trees.slice(from * FLOATS, (from + n) * FLOATS)
	return mm


## From across the valley two trees in three do, each a little wider: a phone pays dearly for trees of two dots.
func _some(all: PackedFloat32Array, many: int, mesh: Mesh) -> MultiMesh:
	var out := PackedFloat32Array()
	var n := 0
	for k in many:
		if k % 3 == 1:
			continue
		n += 1
		if not all.is_empty():
			var one := all.slice(k * FLOATS, (k + 1) * FLOATS)
			for c: int in [0, 2, 4, 6, 8, 10]:
				one[c] *= 1.25
			out.append_array(one)
	var mm := _same(all, mesh, 0, 0)
	mm.instance_count = n
	if not out.is_empty():
		mm.buffer = out
	return mm


func _show(mm: MultiMesh, mid: Vector3, mat: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.position = mid
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # theirs are in the light map
	add_child(mi)
	return mi


## Where a tree's skirt starts.
static func _low(t: int, tiers: int) -> float:
	return 0.12 + 0.66 * pow(float(t) / maxi(tiers - 1, 1), 0.92) if tiers > 1 else 0.10


## The points of a skirt's hem, and its tip last.
static func _skirt(t: int, tiers: int, sides: int) -> Array[Vector3]:
	var f := float(t) / maxi(tiers - 1, 1)
	var last := t == tiers - 1
	var y := _low(t, tiers)
	var top := 1.0 if last else y + 0.36 - 0.08 * f
	var r := lerpf(0.21, 0.065, pow(f, 0.9)) if tiers > 1 else 0.16
	var tall := top - y
	var hem: Array[Vector3] = []
	for k in sides:
		var a := TAU * (k + 0.5 * (t % 2)) / sides + 0.22 * sin(t * 4.1 + k * 2.7)
		var wave := (-0.16 if k % 2 == 0 else 0.14 + 0.05 * sin(k * 5.3 + t * 2.1)) * tall if tiers > 1 else 0.0
		hem.append(Vector3(cos(a), 0, sin(a)) * r * (1.12 if k % 2 == 0 else 0.86) + Vector3(0, y + wave, 0))
	hem.append(Vector3(0, top, 0))
	return hem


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
		var hem := _skirt(t, tiers, sides)
		var tip: Vector3 = hem.pop_back()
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
				face.call([b, a, Vector3(0, _low(t, tiers) * 0.88 + tip.y * 0.12, 0)], [Vector2(0.45, 0), Vector2(0.45, 0), Vector2(0.45, 0)], Vector3.DOWN)
			else:
				var rim := Vector2(0.95, 0.20)
				face.call([a, b, tip], [rim, rim, Vector2(1.0, 0.85 if tiers > 1 else 0.60)], out)
	return st.commit()
