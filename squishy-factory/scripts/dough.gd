class_name Dough
extends MeshInstance3D
## The dumpling skin on the board: a ball, rolled flat, then gathered pleat by pleat.

const NW := 120
const NH := 44
static var _meshes := {}

var type := "dum"
var roll := 0.0
var n := 8
var reach := 1.8              # radius once rolled
var shut := PackedFloat32Array()
var _look := {}


func _init(t: String, skin: Dictionary) -> void:
	type = t
	n = 5 if t == "mini" else 8
	reach = 1.35 if t == "mini" else 1.8
	shut.resize(8)
	mesh = _shape()
	dress(skin)


func _shape() -> ArrayMesh:
	if _meshes.has(type):
		return _meshes[type]
	var a := Shapes.arrays(type, NW, NH)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var open := PackedFloat32Array()
	var ball := PackedFloat32Array()
	var k := .78 if type == "mini" else 1.0
	for j in NH + 1:
		for i in NW + 1:
			var d := Shapes.dir(i, j, NW, NH)
			var th := 1 - float(j) / NH
			var a0 := TAU * i / NW
			var x := -cos(a0)
			var z := sin(a0)
			open.append_array([x * th * reach, .03 + .025 * sin(th * 9), z * th * reach, th])
			ball.append_array([d.x * .72, d.y * .5 + .5, d.z * .72, atan2(z, x)])
			var v := j * (NW + 1) + i
			p[v] = Vector3(p[v].x * k, (p[v].y - Shapes.FLOOR[type]) * k + .02, p[v].z * k)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_CUSTOM0] = open
	a[Mesh.ARRAY_CUSTOM1] = ball
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	m.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	_meshes[type] = m
	return m


func dress(s: Dictionary) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/dough_clear.gdshader") if s.clear else preload("res://shaders/dough.gdshader")
	m.set_shader_parameter("color", Color("eefcff") if s.clear else Rules.color(s.color).lerp(Color.WHITE, .22))
	m.set_shader_parameter("rough", .15 if s.clear else .55)
	m.set_shader_parameter("pleats", n)
	material_override = m
	apply()


## Direction of a pleat round the dough.
func angle(i: int) -> float:
	return TAU * i / n - PI


func apply() -> void:
	material_override.set_shader_parameter("roll", roll)
	material_override.set_shader_parameter("shut", shut)
