class_name Picnics
extends Node3D
## What makes a station look lived in (Guillaume, 2026-12-29: "picnic tables with skiers on it, racks of skis here and there"):
## places beside the runs with a few tables and people at lunch, and racks of skis wherever people take them off.
## `bake.halts` finds the places (info.tables) and levels them.

const PLANK := Color("b98a5c")
const WOOD := Color("8a5733")
const STEEL := Color("77828d")
const FOOD := [Color("d8432f"), Color("2f7fd0"), Color("f1b52c"), Color("f4f1ea")]

var racks: Array[Vector3] = []


func setup(m: Mountain, resort: Resort) -> void:
	var n := 0
	for q: Array in m.info.get("tables", []):
		_place(m, m.on(q[0], q[1]), q[2], n)
		n += 1
	for l: Resort.Lift in resort.lifts:                  # at the foot of each lift, on both sides of the queue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var got := 0
		var way := Vector3(l.top.x - l.bottom.x, 0, l.top.z - l.bottom.z).normalized()
		for try: Array in [[13.0, -9.0], [-15.0, -7.0], [16.0, 1.0], [-17.0, 3.0], [15.0, -17.0], [-15.0, -17.0]]:
			var p: Vector3 = l.bottom + l.across * try[0] + way * try[1]
			if got == 2 or not _free(m, p, 4.0):
				continue
			var t := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z) + 0.3 * sin(n * 2.3)), m.on(p.x, p.z) - l.bottom)
			rack(st, t, 8, n)
			_wall(m, Transform3D(t.basis, t.origin + l.bottom))
			got += 1
			n += 1
		if got:
			_add(st, Transform3D(Basis.IDENTITY, l.bottom), 420.0)


static func _free(m: Mountain, p: Vector3, r: float) -> bool:
	if m.stands(p.x, p.z, r) != Vector3.INF or m.normal(p.x, p.z).y < 0.95:
		return false
	for q: Dictionary in m.info.pistes:                 # not where a run comes in
		for a: Array in q.line:
			if Vector2(a[0] - p.x, a[1] - p.z).length() < q.half + r:
				return false
	return true


## Three tables or so, no two places alike.
func _place(m: Mountain, at: Vector3, turn: float, n: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var way := Basis(Vector3.UP, -turn)                 # -z looks at the run
	var here := func(p: Vector3, a: float) -> Transform3D:
		var w := at + way * p
		return Transform3D(way * Basis(Vector3.UP, a), m.on(w.x, w.z) - at)
	var spots := [Vector3(-3.4, 0, 0.8), Vector3(1.0, 0, 3.0), Vector3(3.6, 0, -1.2)]
	for i in (2 if n % 3 == 2 else 3):
		var t: Transform3D = here.call(spots[i], 0.5 * sin(n * 1.7 + i * 2.1))
		table(st, t, n * 3 + i, [3, 4, 2, 5][(n + i) % 4])
		if (n + i) % 2:
			Resort.box(st, Vector3(0, 1.6, 0), Vector3(0.06, 2.6, 0.06), Color("e9edf2"), t)
			Huts._parasol(st, t * Vector3(0, 2.75, 0), 1.6, FOOD[(n + i) % 3])
		m.block(at.x + t.origin.x, at.z + t.origin.z, 1001.2)
	var by: Transform3D = here.call(Vector3(-0.6, 0, -4.4), 0.12 * sin(n * 3.1))
	rack(st, by, 9, n)
	_wall(m, Transform3D(by.basis, by.origin + at))
	for i in 2 + n % 3:                                 # those who can't be bothered: stuck in the snow
		var t: Transform3D = here.call(Vector3(-6.2 + 0.7 * i, 0, -2.6 + 0.5 * sin(i * 2.0 + n)), 0.4 * sin(i * 3.0 + n))
		_pair(st, t * Transform3D(Basis(Vector3.RIGHT, 0.10 * sin(i + n * 1.3)), Vector3(0, -0.25, 0)), n + i * 2)
	_add(st, Transform3D(Basis.IDENTITY, at), 520.0)
	var people := []
	for i in 1 + n % 2:                                 # one more who comes over with the soup
		var w := at + way * Vector3(-0.6 + 1.0 * i, 0, 0.3)
		people.append([m.on(w.x, w.z), way * Vector3(0.8 - 1.7 * i, 0, 0.5), n * 5 + i * 3 + 1])
	add_child(Crowd.standing(people))


func _wall(m: Mountain, t: Transform3D) -> void:
	racks.append(t.origin)
	for x: float in [-1.3, 0.0, 1.3]:
		var q := t * Vector3(x, 0, 0)
		m.block(q.x, q.z, 1000.5)


func _add(st: SurfaceTool, t: Transform3D, far: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = paint()
	mi.transform = t
	mi.visibility_range_end = far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("built")
	add_child(mi)


static var _paint: Material


static func paint() -> Material:
	if _paint == null:
		var p := Resort._painted()
		p.emission_enabled = true                         # the snow all round lights the side in the shade
		p.emission = Color(0.10, 0.085, 0.07)
		_paint = p
	return _paint


## A table with its benches, what is on it, and `n` people round it (up to six).
static func table(st: SurfaceTool, t: Transform3D, k: int, n: int) -> void:
	for z in 3:
		Resort.box(st, Vector3(0, 0.78, -0.27 + 0.27 * z), Vector3(2.1, 0.06, 0.25), PLANK.lightened(0.05 * (z % 2)), t)
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(0, 0.46, s * 0.82), Vector3(2.1, 0.06, 0.32), PLANK, t)
		Resort.box(st, Vector3(s * 0.75, 0.42, 0), Vector3(0.1, 0.1, 1.9), WOOD, t)
		Resort.box(st, Vector3(s * 0.75, 0.35, 0), Vector3(0.12, 0.85, 0.12), WOOD, t)
	for i in 5:
		var p := Vector3(-0.8 + 0.4 * i, 0.86, 0.24 * sin(i * 2.7 + k))
		match (i + k) % 3:
			0: Resort.box(st, p + Vector3(0, 0.02, 0), Vector3(0.1, 0.13, 0.1), FOOD[(i + k) % 4], t)          # a mug
			1: Resort.box(st, p, Vector3(0.36, 0.08, 0.12), Color("d99a4e"), t)                              # bread
			2: Resort.box(st, p + Vector3(0, -0.02, 0), Vector3(0.26, 0.05, 0.26), Color("f7f4ec"), t)       # a plate
	for i in n:
		var s := -1.0 if i % 2 == 0 else 1.0
		var x: float = [-0.62, 0.55, 0.62, -0.5, 0.0, 0.05][i] + 0.05 * sin(k + i * 2.0)
		diner(st, t * Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI), Vector3(x, 0.5, s * 0.82)), k * 2 + i)


## Somebody on a bench, looking along +z, with their hands on the table.
static func diner(st: SurfaceTool, t: Transform3D, k: int) -> void:
	var coat: Color = Crowd.COATS[k % Crowd.COATS.size()]
	var legs: Color = Crowd.LEGS[k % Crowd.LEGS.size()]
	var lean := 0.10 + 0.06 * sin(k * 2.3)
	for s: float in [-0.12, 0.12]:
		Crowd._bone(st, t * Vector3(s, 0.09, 0), t * Vector3(s, 0.08, 0.44), 0.10, 0.09, legs)
		Crowd._bone(st, t * Vector3(s, 0.08, 0.44), t * Vector3(s, -0.42, 0.40), 0.085, 0.09, legs)
		var elbow := Vector3(s * 2.3, 0.33, 0.20)
		var up := 0.30 if (k + int(s > 0.0)) % 3 == 0 else 0.0              # a mug on its way up
		Crowd._bone(st, t * Vector3(s * 1.7, 0.60, lean), t * elbow, 0.07, 0.06, coat)
		Crowd._bone(st, t * elbow, t * Vector3(s * 0.9, 0.38 + up, 0.46 - up * 0.3), 0.06, 0.05, coat.darkened(0.12))
	Crowd._bone(st, t * Vector3(0, 0.02, 0), t * Vector3(0, 0.64, lean), 0.17, 0.19, coat)
	var turned := t * Transform3D(Basis(Vector3.UP, 0.7 * sin(k * 1.9)), Vector3(0, 0.84, lean + 0.02))
	Crowd._bone(st, turned * Vector3(0, -0.14, 0), turned * Vector3(0, 0.02, 0), 0.10, 0.125, Crowd.SKIN)
	Crowd._bone(st, turned * Vector3(0, 0, -0.01), turned * Vector3(0, 0.15, -0.01), 0.14, 0.09, Crowd.COATS[(k * 5 + 3) % Crowd.COATS.size()])
	Resort.box(st, Vector3(0, 0.0, 0.11), Vector3(0.2, 0.07, 0.06), Color("1b2027"), turned)


## A wooden rack along x with up to `n` pairs of skis and boards leaning on it, from both sides; some of its places are free.
static func rack(st: SurfaceTool, t: Transform3D, n: int, k: int) -> void:
	var long := n * 0.36
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Resort.box(st, Vector3(x * (long * 0.5 + 0.1), 0.5, z * 0.22), Vector3(0.09, 1.5, 0.09), WOOD, t * Transform3D(Basis(Vector3.RIGHT, -z * 0.28), Vector3.ZERO))
	Resort.box(st, Vector3(0, 1.12, 0), Vector3(long + 0.5, 0.1, 0.1), WOOD, t)
	Resort.box(st, Vector3(0, 1.20, 0), Vector3(long + 0.5, 0.06, 0.14), Color(0.94, 0.96, 1.0), t)
	for i in n:
		if (i * 7 + k * 3) % 5 == 0:
			continue
		var s := 1.0 if (i + k) % 2 else -1.0
		var x := -long * 0.5 + 0.36 * (i + 0.5)
		_pair(st, t * Transform3D(Basis(Vector3.RIGHT, -s * 0.30) * Basis(Vector3.BACK, 0.05 * sin(i * 2.7 + k)), Vector3(x, 0.0, s * 0.46)), i * 5 + i / 2 + k)


## Standing up in the snow: a pair of skis with its poles, or now and then a board.
static func _pair(st: SurfaceTool, t: Transform3D, k: int) -> void:
	var c: Color = Crowd.COATS[(k * 7 + k / 3 * 2 + 1) % Crowd.COATS.size()]
	if k % 4 == 0:
		Resort.box(st, Vector3(0, 0.76, 0), Vector3(0.28, 1.35, 0.035), c, t)
		Resort.box(st, Vector3(0, 1.47, 0), Vector3(0.18, 0.12, 0.035), c.lightened(0.2), t)
		for y: float in [0.52, 1.0]:
			Resort.box(st, Vector3(0, y, 0.06), Vector3(0.22, 0.16, 0.09), Color("22272e"), t)
		return
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(s * 0.055, 0.80, 0), Vector3(0.085, 1.65, 0.03), c, t)
		Resort.box(st, Vector3(s * 0.055, 1.70, 0.03), Vector3(0.06, 0.18, 0.03), c.lightened(0.25), t)
		Resort.box(st, Vector3(s * 0.055, 0.72, 0.05), Vector3(0.07, 0.34, 0.07), Color("2a3038"), t)
	Resort.box(st, Vector3(0.17, 0.60, 0.02), Vector3(0.025, 1.2, 0.025), STEEL, t)
	Resort.box(st, Vector3(0.17, 1.22, 0.02), Vector3(0.045, 0.14, 0.045), Color("22272e"), t)
