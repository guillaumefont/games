class_name Looks
extends RefCounted
## Materials and small pieces shared by the bowl, the board and the finished squishies.

const RAW := {"glossy": "fdf6fb", "clear": "dff4f6", "butter": "fff2cf", "foam": "ffffff"}
const BEADS := ["ff5d9e", "ffd84d", "57d6ff", "8f6bff", "ffffff", "5fe39a"]
const FLAKES := ["ffd23e", "ffffff", "ff7fdc", "8ff0ff"]
const GEMS := ["ff4f93", "ffe45c", "4ac7ff", "a274ff", "48e2a5"]
const INK := Color("3a0f3d")
const COUNT := {"beads": 80, "glitter": 150}
static var _geo := {}


static func mixed_color(base: String, color: String) -> Color:
	return Rules.color(color).lerp(Color.WHITE, .28 if base == "butter" else .04)


static func slime(soft: Soft, base: String, a: Color, b: Color, mixed := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/body_clear.gdshader") if base == "clear" else preload("res://shaders/body.gdshader")
	m.set_shader_parameter("rough", {"glossy": .2, "clear": .06, "butter": .85}[base])
	m.set_shader_parameter("alpha", .7)
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("mixed", mixed)
	return soft.add(m)


static func plain(c: Color, rough := .6, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.roughness = rough
	m.metallic_specular = .3 if rough > .4 else .5
	if alpha < 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func node(mesh: Mesh, mat: Material, at := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	o.position = at
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


static func sphere(r: float, w := 28, h := 16, squeeze := Vector3.ONE) -> ArrayMesh:
	var key := "s%s%s%s%s" % [r, w, h, squeeze]
	if not _geo.has(key):
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		for j in h + 1:
			for i in w + 1:
				var d := Shapes.dir(i, j, w, h)
				p.append(d * r * squeeze)
				n.append((d / squeeze).normalized())
		_geo[key] = build(p, n, Shapes.indices(w, h))
	return _geo[key]


static func build(p: PackedVector3Array, n: PackedVector3Array, ix := PackedInt32Array()) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	if ix:
		a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## A tube along an arc of a circle in the xy plane (from angle a0 to a1).
static func arc(radius: float, tube: float, a0 := 0.0, a1 := TAU, seg := 48, sides := 10) -> ArrayMesh:
	var key := "t%s%s%s%s" % [radius, tube, a0, a1]
	if not _geo.has(key):
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		for j in seg + 1:
			var a := lerpf(a0, a1, float(j) / seg)
			var o := Vector3(cos(a), sin(a), 0)
			for i in sides + 1:
				var b := TAU * i / sides
				var d := o * cos(b) + Vector3(0, 0, sin(b))
				p.append(o * radius + d * tube)
				n.append(d)
		_geo[key] = build(p, n, Shapes.indices(sides, seg))
	return _geo[key]


static func _gem() -> ArrayMesh:
	if not _geo.has("gem"):
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		for s in [[1, 1, 1], [1, 1, -1], [1, -1, 1], [1, -1, -1], [-1, 1, 1], [-1, 1, -1], [-1, -1, 1], [-1, -1, -1]]:
			var f := Vector3(s[0], s[1], s[2] / .6).normalized()
			var tri := [Vector3(.1 * s[0], 0, 0), Vector3(0, .1 * s[1], 0), Vector3(0, 0, .06 * s[2])]
			if s[0] * s[1] * s[2] > 0:
				tri.reverse()
			for v in tri:
				p.append(v)
				n.append(f)
		_geo.gem = build(p, n, PackedInt32Array(range(p.size())))
	return _geo.gem


static func _flake() -> ArrayMesh:
	if not _geo.has("flake"):
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		for i in 6:
			for v in [Vector3.ZERO, Vector3(cos((i + 1) * TAU / 6), sin((i + 1) * TAU / 6), 0) * .046, Vector3(cos(i * TAU / 6), sin(i * TAU / 6), 0) * .046]:
				p.append(v)
				n.append(Vector3.BACK)
		_geo.flake = build(p, n)
	return _geo.flake


## The big charms: one mesh each, z away from the squishy.
static func _charm(kind: String) -> ArrayMesh:
	if _geo.has(kind):
		return _geo[kind]
	var st := SurfaceTool.new()
	var put := func(m: Mesh, at: Vector3, turn := Vector3.ZERO, s := Vector3.ONE):
		st.append_from(m, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(s), at))
	match kind:
		"bow":
			for x in [-1, 1]:
				for y in [-1, 1]:   # each loop opens like a fan
					put.call(sphere(1, 24, 16), Vector3(x * .2, y * .07, .09), Vector3(0, 0, x * y * .42), Vector3(.2, .12, .11))
			put.call(sphere(1, 20, 12), Vector3(0, 0, .13), Vector3.ZERO, Vector3(.085, .1, .1))
		"heart":
			for x in [-1, 1]:
				put.call(sphere(1, 28, 18), Vector3(x * .085, 0, .07), Vector3(0, 0, -x * .72), Vector3(.14, .24, .11))
		"crown":
			put.call(arc(.26, .05), Vector3(0, 0, .04))
			for i in 6:
				var a := TAU * i / 6
				var c := Vector3(cos(a), sin(a), 0) * .27
				put.call(sphere(1, 16, 10), c + Vector3(0, 0, .15), Vector3.ZERO, Vector3(.06, .06, .16))
				put.call(sphere(.05, 14, 10), c + Vector3(0, 0, .33))
	_geo[kind] = st.commit()
	return _geo[kind]


static func charm(soft: Soft, kind: String) -> MultiMeshInstance3D:
	return riders(soft, _charm(kind), 1, [{"bow": "ff4f93", "heart": "f2414f", "crown": "ffd23e"}[kind]], {"rough": .2, "glow": .12, "normal_mul": Vector3(.6, 1.2, 1.3), "normal_add": Vector3(0, .15, 0)})


static func riders(soft: Soft, mesh: Mesh, count: int, palette: Array, look: Dictionary) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, Color(palette[i % palette.size()]).srgb_to_linear())
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/bits_clear.gdshader") if look.has("alpha") else preload("res://shaders/bits.gdshader")
	for k in look:
		m.set_shader_parameter(k, look[k])
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.material_override = soft.add(m)
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


static func place(o: MultiMeshInstance3D, i: int, p: Vector3, r := 0.0) -> void:
	o.multimesh.set_instance_custom_data(i, Color(p.x, p.y, p.z, r))


## Beads or glitter, spread by scatter().
static func bits(soft: Soft, kind: String) -> MultiMeshInstance3D:
	var bead := kind == "beads"
	var o := riders(soft, sphere(.062, 10, 7) if bead else _flake(), COUNT[kind], BEADS if bead else FLAKES,
		{"rough": .35} if bead else {"rough": .2, "glow": .45, "sparkle": .8, "jitter": .5, "lift": .02})
	var seeds := []
	for i in COUNT[kind]:
		seeds.append([1 - randf() * 1.7, randf() * TAU, randf(), .91 + randf() * .13])
	o.set_meta("seeds", seeds)
	return o


## Spreads bits over a shape. k: size of the shape. Done once: a phone's driver lost its way when their places
## were sent again at every move of the finger (a long yellow line across the screen, 2026-12-28).
static func scatter(o: MultiMeshInstance3D, shape: String, k := 1.0) -> void:
	var flat: bool = o.multimesh.mesh == _geo.get("flake")
	var i := 0
	for s in o.get_meta("seeds"):
		var h := sqrt(maxf(0, 1 - s[0] * s[0]))
		place(o, i, Shapes.point(shape, Vector3(cos(s[1]) * h, s[0], sin(s[1]) * h)) * k * (.985 if flat else s[3]), s[2])
		i += 1


static func gems(soft: Soft, n: int) -> MultiMeshInstance3D:
	return riders(soft, _gem(), n, GEMS, {"rough": .08, "metal": .2, "glow": .12, "normal_mul": Vector3(.6, 1.2, 1.3), "normal_add": Vector3(0, .15, 0)})


static func face(soft: Soft, kind: String, to: Node3D) -> void:
	var s := 1.15 if kind == "mini" else 1.0
	var y := .02
	var add := func(mesh: Mesh, color: String, look: Dictionary, dirs: Array):
		look.merge({"normal_mul": Vector3(.6, .9, 1.6), "normal_add": Vector3(0, .1, 0)})
		var o := riders(soft, mesh, dirs.size(), [color], look)
		for i in dirs.size():
			place(o, i, Shapes.point(kind, Vector3(dirs[i][0], dirs[i][1], 1).normalized()))
		o.sorting_offset = .5
		to.add_child(o)
	add.call(sphere(.085 * s, 14, 10, Vector3(1, 1.2, .55)), "3a0f3d", {"rough": .12}, [[-.33, y], [.33, y]])
	add.call(sphere(.03 * s, 8, 6), "ffffff", {"glow": .8, "lift": .04}, [[-.3, y + .07], [.36, y + .07]])
	add.call(sphere(.09 * s, 12, 8, Vector3(1.2, .7, .18)), "ff5f8f", {"rough": .8, "alpha": .65}, [[-.56, y - .13], [.56, y - .13]])
	add.call(arc(.075 * s, .02 * s, PI, TAU, 14, 8), "3a0f3d", {"rough": .4, "lift": .05}, [[0, y - .1]])
