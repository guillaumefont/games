class_name Shapes
extends RefCounted
## The shapes: a point of the surface for each direction, and the meshes made from them.

const FLOOR := {"bowl": -.44, "jar": -.72, "dum": -.46, "mini": -.5, "cat": -.68, "pat": -.5, "star": -.86}
const ROWS := 60
static var _mesh := {}
static var _tri := {}


static func cols(kind: String) -> int:
	return 132 if kind == "dum" else 100


static func _ell(d: Vector3, a: float, b: float, c: float, n: float) -> float:
	return 1.0 / pow(pow(absf(d.x / a), n) + pow(absf(d.y / b), n) + pow(absf(d.z / c), n), 1.0 / n)


static func point(kind: String, d: Vector3) -> Vector3:
	match kind:
		"bowl":
			var p := d * _ell(d, 1.28, .62, 1.28, 2.4)
			return Vector3(p.x, p.y * (.7 if d.y < 0 else 1.0), p.z)
		"jar":
			return d * _ell(Vector3(Vector2(d.x, d.z).length(), d.y, 0), .93, .72, 1, 7)
		"dum":
			var p := d * _ell(d, 1.32, .84, .86, 2)
			var pl := smoothstep(.05, .75, d.y)
			p.z *= 1 + .045 * cos(p.x * 15) * pl
			p.y *= 1 - .3 * pow(p.x / 1.32, 2)
			var crest := smoothstep(.2, .85, d.y) * exp(-pow(p.z / .2, 2)) * smoothstep(1.32, .85, absf(p.x))
			p.y += crest * (.24 + .05 * cos(p.x * 15))
			p.z += crest * .07 * sin(p.x * 15)
			return Vector3(p.x, maxf(p.y, FLOOR.dum), p.z)
		"cat":
			var p := d * _ell(d, 1.14, .84, .92, 2.2)
			var ear := maxf(0, Vector3(absf(d.x), d.y, d.z).dot(Vector3(.62, .78, .05).normalized()))
			p += Vector3(signf(d.x) * .3, .95, 0) * .42 * pow(smoothstep(.88, 1.0, ear), 1.5)
			return Vector3(p.x, maxf(p.y, FLOOR.cat), p.z)
		"pat":
			var p := d * _ell(d, 1.28, .62, .84, 5)
			return Vector3(p.x, maxf(p.y, FLOOR.pat), p.z)
		"star":
			var a := atan2(d.y, d.x) - PI / 2
			var r := .92 * (1 + .27 * cos(a * 5))
			var p := d * _ell(Vector3(Vector2(d.x, d.y).length(), 0, d.z), r, 1, .56, 2.3)
			return Vector3(p.x, maxf(p.y, FLOOR.star), p.z)
		_:
			var p := d * _ell(d, .98, .8, .98, 2)
			var f := 1 + .08 * cos(atan2(p.z, p.x) * 11 + d.y * 4) * smoothstep(.05, .8, d.y)
			return Vector3(p.x * f, maxf(p.y + .2 * smoothstep(.95, 1, d.y), FLOOR.mini), p.z * f)


## The direction of a grid vertex; i goes round, j goes from the top to the bottom.
static func dir(i: int, j: int, nw: int, nh: int) -> Vector3:
	var a := TAU * i / nw
	var t := PI * j / nh
	return Vector3(-cos(a) * sin(t), cos(t), sin(a) * sin(t))


static func indices(nw: int, nh: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for j in nh:
		for i in nw:
			var a := j * (nw + 1) + i
			var b := a + nw + 1
			out.append_array([a, a + 1, b + 1, a, b + 1, b])
	return out


static func normals(p: PackedVector3Array, nw: int, nh: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(p.size())
	for j in nh + 1:
		for i in nw + 1:
			var n := Vector3.UP if j == 0 else Vector3.DOWN
			if j > 0 and j < nh:
				var row := j * (nw + 1)
				var u := p[row + (i + 1 if i < nw else 1)] - p[row + (i - 1 if i > 0 else nw - 1)]
				var v := p[row - nw - 1 + i] - p[row + nw + 1 + i]
				n = u.cross(v).normalized()
			out[j * (nw + 1) + i] = n
	return out


static func arrays(kind: String, nw: int, nh: int) -> Array:
	var p := PackedVector3Array()
	for j in nh + 1:
		for i in nw + 1:
			p.append(point(kind, dir(i, j, nw, nh)))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = normals(p, nw, nh)
	a[Mesh.ARRAY_INDEX] = indices(nw, nh)
	return a


static func mesh(kind: String) -> ArrayMesh:
	if not _mesh.has(kind):
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(kind, cols(kind), ROWS))
		m.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))   # dents and bounces stay inside
		_mesh[kind] = m
		_tri[kind] = m.generate_triangle_mesh()
	return _mesh[kind]


## Where a ray (in the squishy's own space) meets the shape: {position, normal}, or {}.
static func hit(kind: String, from: Vector3, along: Vector3) -> Dictionary:
	mesh(kind)
	var h: Dictionary = _tri[kind].intersect_ray(from, along)
	if h and h.normal.dot(along) > 0:
		h.normal = -h.normal
	return h


## The direction whose surface point is nearest to p.
static func dir_of(kind: String, p: Vector3) -> Vector3:
	var best := Vector3.UP
	var bd := INF
	for j in 41:
		for i in 80:
			var d := dir(i, j, 80, 40)
			var x := point(kind, d).distance_squared_to(p)
			if x < bd:
				bd = x
				best = d
	return best


# ---- the wax crust, cut in pieces once for each shape ----
const PIECES := 46
static var _wax := {}


static func wax_arrays(kind: String) -> Array:
	var nw := 80
	var nh := 40
	var a := arrays(kind, nw, nh)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var homes := PackedVector3Array()
	var vs := []
	var ns := []
	for i in PIECES:
		var y := 1 - 2 * (i + .5) / PIECES
		var h := sqrt(1 - y * y)
		var t := i * 2.39996 + rng.randf() * .5
		homes.append(point(kind, Vector3(cos(t) * h, y, sin(t) * h)))
		vs.append(PackedVector3Array())
		ns.append(PackedVector3Array())
	for k in range(0, ix.size(), 3):
		var c := (p[ix[k]] + p[ix[k + 1]] + p[ix[k + 2]]) / 3
		var w := .03 * sin(c.x * 9 + c.y * 7)
		var b := 0
		var bd := INF
		for i in PIECES:
			var d := homes[i].distance_to(c) + (w if i % 2 else -w)
			if d < bd:
				bd = d
				b = i
		for m in 3:
			vs[b].append(p[ix[k + m]] + n[ix[k + m]] * .055 - homes[b])
			ns[b].append(n[ix[k + m]])
	return [homes, vs, ns]


## Cutting takes a moment: the game calls this from a worker thread at the start.
static func warm_wax() -> void:
	for k in FLOOR.keys().filter(func(k): return k not in ["bowl", "jar"]):
		var w := wax_arrays(k)
		(func(): _keep_wax(k, w)).call_deferred()


static func _keep_wax(kind: String, w: Array) -> void:
	if _wax.has(kind):
		return
	var out := []
	for i in PIECES:
		if w[1][i].is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = w[1][i]
		a[Mesh.ARRAY_NORMAL] = w[2][i]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.append([w[0][i], m])
	_wax[kind] = out


## [[centre, mesh], ...]
static func wax(kind: String) -> Array:
	if not _wax.has(kind):
		_keep_wax(kind, wax_arrays(kind))
	return _wax[kind]
