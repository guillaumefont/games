class_name Crowd
extends RefCounted
## People to look at from a distance: a few hundred triangles each, in the clothes of the day. The ones that
## ride with the player are RiderBody.

const COATS := [Color("d9482f"), Color("f0b02e"), Color("2f74c8"), Color("3aa38c"), Color("e27aa0"), Color("7e57b8")]
const LEGS := [Color("2b3440"), Color("3c5a7a"), Color("574337"), Color("26343a")]
const SKIN := Color("d9a585")

static var _made := {}


## Standing on (0, 0, 0) and looking along +z; `board` puts one under them, or skis.
static func person(k: int, board := false) -> ArrayMesh:
	return _mesh(k, "tow" if board else "stand")


## Sitting four abreast on a chair that hangs from (0, 0, 0).
static func seated(k: int) -> ArrayMesh:
	return _mesh(k, "sit")


static func _mesh(k: int, how: String) -> ArrayMesh:
	var key := "%s%d" % [how, k]
	if _made.has(key):
		return _made[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if how == "sit":
		for i in 4:
			if (i + k) % 4 != 1:
				_sat(st, Vector3(-0.78 + 0.52 * i, -2.64, 0.05), k * 3 + i)
	else:
		_stood(st, k, how == "tow")
	_made[key] = st.commit()
	return _made[key]


static func _stood(st: SurfaceTool, k: int, tow: bool) -> void:
	var coat: Color = COATS[k % COATS.size()]
	var legs: Color = LEGS[(k / 2 + k) % LEGS.size()]
	var lean := -0.16 if tow else 0.0
	var skis := k % 3 != 0
	for s: float in [-1.0, 1.0]:
		_bone(st, Vector3(s * 0.13, 0.05, 0.02), Vector3(s * 0.12, 0.48, 0.10 if tow else 0.04), 0.085, 0.10, legs)
		_bone(st, Vector3(s * 0.12, 0.48, 0.10 if tow else 0.04), Vector3(s * 0.09, 0.88, lean * 0.5), 0.10, 0.12, legs)
		Resort.box(st, Vector3(s * 0.13, 0.07, 0.05), Vector3(0.14, 0.14, 0.32), Color("20262c"))
		if skis:
			Resort.box(st, Vector3(s * 0.13, 0.015, 0.1), Vector3(0.09, 0.03, 1.65), COATS[(k + 2) % COATS.size()])
	if not skis:
		Resort.box(st, Vector3(0, 0.015, 0.05), Vector3(1.5 if not tow else 0.27, 0.03, 0.27 if not tow else 1.5), COATS[(k + 1) % COATS.size()])
	_bone(st, Vector3(0, 0.84, lean * 0.5), Vector3(0, 1.40, lean), 0.17, 0.20, coat)
	for s: float in [-1.0, 1.0]:
		# one in three has an arm up
		var up := not tow and k % 3 == 1 and s > 0.0
		var hand := Vector3(s * 0.34, 1.86, 0.10) if up else Vector3(s * 0.27, 0.92, 0.24 + lean)
		var elbow := Vector3(s * 0.36, 1.52 if up else 1.12, 0.04 + lean)
		if tow and s > 0.0:                          # on the pole beside them (`Resort.tow_bar`)
			hand = Vector3(Resort.ASIDE, 1.26, 0.20)
			elbow = Vector3(0.33, 1.08, 0.0)
		_bone(st, Vector3(s * 0.20, 1.36, lean), elbow, 0.075, 0.065, coat)
		_bone(st, elbow, hand, 0.065, 0.055, coat.darkened(0.12))
	_head(st, Vector3(0, 1.60, 0.02 + lean), k)


static func _sat(st: SurfaceTool, at: Vector3, k: int) -> void:
	var coat: Color = COATS[k % COATS.size()]
	var legs: Color = LEGS[k % LEGS.size()]
	for s: float in [-0.1, 0.1]:
		_bone(st, at + Vector3(s, 0.1, 0), at + Vector3(s, 0.08, 0.48), 0.11, 0.09, legs)
		_bone(st, at + Vector3(s, 0.08, 0.48), at + Vector3(s, -0.40, 0.54), 0.09, 0.08, legs)
		Resort.box(st, at + Vector3(s, -0.47, 0.62), Vector3(0.09, 0.05, 1.5 if k % 2 else 0.35), COATS[(k + 2) % COATS.size()])
	_bone(st, at + Vector3(0, 0.05, 0), at + Vector3(0, 0.62, -0.04), 0.17, 0.19, coat)
	_head(st, at + Vector3(0, 0.82, 0), k)


static func _head(st: SurfaceTool, at: Vector3, k: int) -> void:
	_bone(st, at - Vector3(0, 0.14, 0), at + Vector3(0, 0.02, 0), 0.10, 0.125, SKIN)
	_bone(st, at + Vector3(0, 0.0, -0.01), at + Vector3(0, 0.15, -0.01), 0.145, 0.10, COATS[(k * 5 + 3) % COATS.size()])
	Resort.box(st, at + Vector3(0, 0.0, 0.11), Vector3(0.2, 0.08, 0.06), Color("1b2027"))


## A six-sided limb from `a` to `b`.
static func _bone(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, color: Color) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.8 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	st.set_color(color)
	const N := 6
	for i in N:
		var p := TAU * i / N
		var q := TAU * (i + 1) / N
		var u := x * cos(p) + z * sin(p)
		var v := x * cos(q) + z * sin(q)
		for c: Array in [[a + u * ra, u], [b + u * rb, u], [b + v * rb, v], [a + u * ra, u], [b + v * rb, v], [a + v * ra, v],
				[b + u * rb, y], [b + y * rb * 0.5, y], [b + v * rb, y]]:
			st.set_normal(c[1])
			st.add_vertex(c[0])


const HOP := """
shader_type spatial;
render_mode cull_disabled;
uniform float much = 0.0;
void vertex() {
	// each hops and sways in their own time
	float t = TIME * (3.0 + 2.0 * INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.x * 40.0;
	VERTEX.y += INSTANCE_CUSTOM.y * max(sin(t), 0.0) * 0.16;
	VERTEX.x += sin(t * 0.37) * 0.05 * VERTEX.y;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	EMISSION = COLOR.rgb * vec3(0.05, 0.055, 0.07);
}
"""


## A crowd: `at` holds [place, way they look, which person]. `cheer` 0 .. 1: how much they hop.
static func standing(at: Array, cheer := 0.0) -> Node3D:
	var root := Node3D.new()
	var sh := Shader.new()
	sh.code = HOP
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var groups := {}
	for a: Array in at:
		var key := Vector3i(floori(a[0].x / 160.0), floori(a[0].z / 160.0), a[2] % 6)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(a)
	for key: Vector3i in groups:
		var list: Array = groups[key]
		var mid: Vector3 = list[0][0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = person(key.z)
		mm.instance_count = list.size()
		for i in list.size():
			var way: Vector3 = (list[i][1] * Vector3(1, 0, 1)).normalized()
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), list[i][0] - mid))
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(fposmod(list[i][0].x * 7.31 + i * 0.37, 1.0), cheer, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = mid
		mi.visibility_range_end = Traffic.SEEN  # not out of thin air
		mi.add_to_group("built")              # their shadows are baked: they stand where they stand
		root.add_child(mi)
	return root
