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

const STONE := """
shader_type spatial;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float ice = 0.0;            // 1: a tower of the glacier
varying highp vec3 at;
varying vec3 up;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(transpose(inverse(MODEL_MATRIX))) * NORMAL);
}
void fragment() {
	// broken stone has flat faces, the snow on it has none
	vec3 flat_ = normalize((INV_VIEW_MATRIX * vec4(normalize(cross(dFdy(VERTEX), dFdx(VERTEX))), 0.0)).xyz);
	flat_ *= sign(dot(flat_, up) + 1e-4);
	vec2 wall = vec2(at.x * 0.8 + at.z * 0.6, at.y);
	vec2 a = texture(grain, wall * vec2(0.09, 0.21)).rg - 0.5;
	vec2 b = texture(grain, wall.yx * vec2(0.53, 0.37)).rg - 0.5;
	float bed = texture(grain, vec2(at.y * 0.16 + a.x * 0.09, wall.x * 0.004)).g - 0.5;
	float snow = smoothstep(0.34, 0.46, up.y + a.x * 0.35 + b.y * 0.18);
	snow = max(snow, smoothstep(0.16, 0.26, bed + b.x * 0.2) * smoothstep(0.05, 0.4, up.y) * 0.8);       // and on its ledges
	vec3 stone = mix(vec3(0.215, 0.195, 0.19), vec3(0.45, 0.385, 0.33), clamp(0.5 + bed * 1.5 + b.x * 0.9, 0.0, 1.0));
	stone = mix(stone, mix(vec3(0.24, 0.47, 0.62), vec3(0.52, 0.73, 0.83), clamp(0.5 + bed * 1.1 + b.x * 0.18, 0.0, 1.0)), ice);
	vec3 n = normalize(mix(normalize(flat_ + vec3(a.x, bed * 0.8, b.x) * 0.7), up + vec3(a.x, 0.0, a.y) * 0.2, snow));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(stone, vec3(0.83, 0.835, 0.85), snow);
	AO = clamp(0.36 + 0.74 * dot(n, vec3(0.45, 0.80, 0.40)), 0.40, 1.12);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = vec3(0.05, 0.17, 0.24) * ice * (1.0 - snow);          // light gets through it
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
	SPECULAR_LIGHT += ice * pow(max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0), 60.0) * 0.6 * ATTENUATION * LIGHT_COLOR;
	float l = clamp((dot(NORMAL, LIGHT) + 0.12) / 1.12, 0.0, 1.0);
	DIFFUSE_LIGHT += 0.84 * (1.0 - exp(-2.0 * l)) * ATTENUATION * LIGHT_COLOR * 0.84 / PI;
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
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = STONE
	mat.set_shader_parameter("grain", Snow._grain())
	var ice := mat.duplicate() as ShaderMaterial
	ice.set_shader_parameter("ice", 1.0)
	const KINDS := 4
	const PATCH := 192.0
	var kinds := range(KINDS).map(func(k: int) -> ArrayMesh: return _boulder(k, 20, 11))
	var rough := range(KINDS).map(func(k: int) -> ArrayMesh: return _boulder(k, 9, 5))
	var patches := {}
	for i in range(0, m.rocks.size(), 3):
		var here = m.area(m.rocks[i], m.rocks[i + 1])
		var style: int = {"ice": 1, "needles": 2}.get(here.kind, 0) if here else 0
		var at := Vector4i(floori(m.rocks[i] / PATCH), floori(m.rocks[i + 1] / PATCH), i / 3 % KINDS, style)
		if not patches.has(at):
			patches[at] = []
		patches[at].append(i)
	for at: Vector4i in patches:
		var list: Array = patches[at]
		var mid := m.on((at.x + 0.5) * PATCH, (at.y + 0.5) * PATCH)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[at.z]
		mm.instance_count = list.size()
		var plain := MultiMesh.new()
		plain.transform_format = MultiMesh.TRANSFORM_3D
		plain.mesh = rough[at.z]
		plain.instance_count = list.size()
		for k in list.size():
			var i: int = list[k]
			var x := m.rocks[i]
			var z := m.rocks[i + 1]
			var r := m.rocks[i + 2]
			var n := m.normal(x, z).lerp(Vector3.UP, 0.5).normalized()
			var b := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, x * 3.0)
			var where := Transform3D(b * Basis.from_scale([Vector3.ONE, Vector3(0.9, 1.5, 0.9), Vector3(0.72, 2.7, 0.72)][at.w] * r), Vector3(x, m.height(x, z) - r * [0.24, 0.3, 0.5][at.w], z) - mid)
			mm.set_instance_transform(k, where)
			plain.set_instance_transform(k, where)
		for far_: bool in [false, true]:
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = plain if far_ else mm
			mi.material_override = ice if at.w == 1 else mat
			mi.position = mid
			mi.visibility_range_begin = 170.0 if far_ else 0.0
			mi.visibility_range_end = 1100.0 if far_ else 170.0
			if far_:
				mi.cast_shadow = Cast.OFF                 # further than shadows are drawn
			add_child(mi)


## A block split off a cliff: broken faces between worn edges, its beds showing, and the snow lying thick on its
## back. One closed skin, each point as far out as the nearest of the planes that cut it.
static func _boulder(kind: int, ROUND: int, HIGH: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + kind
	var planes: Array[Plane] = [Plane(Vector3(0.22 * sin(kind * 2.0), 1, 0.2 * cos(kind * 3.0)).normalized(), rng.randf_range(0.44, 0.72)), Plane(Vector3.DOWN, 0.6)]
	for i in 6:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 6.0
		planes.append(Plane(Vector3(cos(a), rng.randf_range(-0.25, 0.45), sin(a)).normalized(), rng.randf_range(0.55, 1.0)))
	for i in 4:
		var a := TAU * rng.randf()
		planes.append(Plane(Vector3(cos(a), rng.randf_range(0.5, 1.3), sin(a)).normalized(), rng.randf_range(0.6, 0.82)))
	var lumps := FastNoiseLite.new()
	lumps.seed = kind
	lumps.frequency = 1.1
	var at := PackedVector3Array()
	for j in HIGH + 1:
		for i in ROUND:
			var b := PI * j / HIGH
			var d := Vector3(sin(b) * cos(TAU * i / ROUND), cos(b), sin(b) * sin(TAU * i / ROUND))
			var out := 2.0
			for pl in planes:
				var c := pl.normal.dot(d)
				if c > 0.05:
					# the nearest plane, worn a little where two meet
					var q := pl.d / c
					var k := clampf(0.5 + 0.5 * (out - q) / 0.10, 0.0, 1.0)
					out = lerpf(out, q, k) - 0.10 * k * (1.0 - k)
			at.append(d * out * (1.0 + 0.09 * lumps.get_noise_3dv(d * 2.0)))
	var index := PackedInt32Array()
	for j in HIGH:
		for i in ROUND:
			var a := j * ROUND + i
			var b := j * ROUND + (i + 1) % ROUND
			index.append_array([a, b, a + ROUND, b, b + ROUND, a + ROUND])
	var normals := PackedVector3Array()
	normals.resize(at.size())
	for i in range(0, index.size(), 3):
		var n := (at[index[i + 1]] - at[index[i]]).cross(at[index[i + 2]] - at[index[i]])
		for k in 3:
			normals[index[i + k]] += n
	for i in ROUND:                              # the two ends are one point each
		normals[i] = Vector3.UP
		normals[HIGH * ROUND + i] = Vector3.DOWN
	for i in at.size():
		normals[i] = normals[i].normalized()
		at[i] += Vector3.UP * 0.16 * smoothstep(0.50, 0.85, normals[i].y)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
