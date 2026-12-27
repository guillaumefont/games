class_name Rails
extends Node3D
## Boxes and rails to slide in the snowpark. A board that comes to the near end more or less in line hops up
## by itself; so does one that lands on top. `RoamRider._grind` does the sliding.

## m down the park, m aside (right +), length, height, half the width, kind
const PLAN := [[104, -4.6, 13, 0.45, 0.34, "Box"], [106, 4.6, 14, 0.55, 0.10, "Rail"], [212, 4.6, 18, 0.45, 0.34, "Box"],
	[216, -4.6, 13, 0.6, 0.10, "Rail"], [331, -4.4, 24, 0.45, 0.34, "Box"], [336, 4.6, 16, 0.65, 0.10, "Rail"]]

class One:
	var name := ""
	var a := Vector3.ZERO             # its top, near end and far end
	var b := Vector3.ZERO
	var half := 0.3
	var length := 0.0
	var way := Vector3.ZERO
	var flat := Vector2.ZERO
	var high := 0.5

var all: Array[One] = []


func setup(m: Mountain) -> void:
	var l: Array = m.info.park.line
	var from := Vector2(l[0][0], l[0][1])
	var way := (Vector2(l[1][0], l[1][1]) - from).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in PLAN:
		var o := One.new()
		o.name = p[5]
		o.half = p[4]
		o.high = p[3]
		var a: Vector2 = from + way * p[0] - way.orthogonal() * p[1]
		var b: Vector2 = a + way * p[2]
		o.a = m.on(a.x, a.y) + Vector3(0, p[3], 0)
		o.b = m.on(b.x, b.y) + Vector3(0, p[3], 0)
		# clear of the snow all along
		var up := 0.0
		for i in 11:
			var q := a.lerp(b, i / 10.0)
			up = maxf(up, m.height(q.x, q.y) + 0.3 - lerpf(o.a.y, o.b.y, i / 10.0))
		o.a.y += up
		o.b.y += up
		o.length = o.a.distance_to(o.b)
		o.way = (o.b - o.a) / o.length
		o.flat = way
		all.append(o)
		_draw(st, o, m)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Resort._painted()
	add_child(mi)


func _draw(st: SurfaceTool, o: One, m: Mountain) -> void:
	var side := o.way.cross(Vector3.UP).normalized()
	var t := Transform3D(Basis(side, side.cross(o.way) * -1.0, o.way).orthonormalized(), (o.a + o.b) * 0.5)
	if t.basis.y.y < 0.0:
		t.basis = Basis(-t.basis.x, -t.basis.y, t.basis.z)
	if o.name == "Box":
		Resort.box(st, Vector3(0, -0.06, 0), Vector3(o.half * 2.0, 0.12, o.length), Color("8fd9c4"), t)
		for s: float in [-1.0, 1.0]:
			Resort.box(st, Vector3(s * o.half, -0.05, 0), Vector3(0.07, 0.16, o.length), Color("c8402f"), t)
			Resort.box(st, Vector3(0, -0.055, s * (o.length * 0.5 - 0.25)), Vector3(o.half * 2.0 - 0.06, 0.13, 0.5), Color("20262c"), t)
	else:
		Resort.box(st, Vector3(0, -0.06, 0), Vector3(0.13, 0.12, o.length), Color("f0b02e"), t)
	for k in int(o.length / 3.2) + 1:
		var p := o.a.lerp(o.b, (0.4 + k * 3.2) / o.length)
		var low := m.height(p.x, p.z) - 0.3
		Resort.box(st, Vector3(p.x, (p.y + low) * 0.5 - 0.08, p.z), Vector3(o.half * 1.6 + 0.08, p.y - low - 0.1, 0.12), Color("4a545f"))


## The one that a board going `v` at `p` gets onto, or null.
func catch(p: Vector3, v: Vector3, air: bool) -> One:
	var fast := Vector2(v.x, v.z)
	if fast.length() < 3.0:
		return null
	for o in all:
		var d := Vector2(p.x - o.a.x, p.z - o.a.z)
		var along := d.dot(o.flat)
		if along < -0.4 or along > o.length - 1.0 or absf(d.dot(o.flat.orthogonal())) > o.half + 0.55:
			continue
		if absf(fast.angle_to(o.flat)) > 0.6:
			continue
		var top := o.a.y + o.way.y * maxf(along, 0.0)
		if air and v.y < 1.0 and p.y < top + 0.15 and p.y > top - 0.7 or not air and along < 1.2:
			return o
	return null
