class_name Furniture
extends Node3D
## What a real station puts up along its runs (Guillaume, 2026-12-29: "I want the landscape to be believable"): marker poles in the
## run's colour with a number that counts down to its foot, orange tops on the right-hand side; snow guns; short nets and
## a sign before a crossing; mattresses round the lift towers that stand by a run; rows of steel fences on the steep slopes above.
## Where they go is worked out beforehand (tools/furnish.gd).

const CELL := 330.0
const INK := [Color("2456c4"), Color("cf2f2b"), Color("17181d")]
const SIGN := Color("f2c21a")
const PAD := Color("1f4fa8")

var mountain: Mountain
var _near := []                       # number plates: few, and always those close by
var _poles := []
var _t := 0.0


func setup(m: Mountain, resort: Resort) -> void:
	mountain = m
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Mountain.DIR + "furniture.json"))
	_poles = all.poles
	_spread(all.poles, 5, _pole(), 0.0, 300.0, false, true)
	_spread(all.poles.filter(func(q: Array) -> bool: return int(q[4]) == 1), 5, _cap(), 0.0, 300.0, false)
	_spread(all.guns, 2, _gun(), 0.0, 900.0, true)
	for q: Array in all.guns:
		m.block(q[0], q[1], 1000.25)
	_pads(resort)
	_fences(all.fences)
	_slow(all.slow)
	_bridge(all.bridge)
	_closed(all.closed)
	for i in 6:
		var l := Label3D.new()
		l.font = UI.font(800)
		l.font_size = 64
		l.pixel_size = 0.0036
		l.outline_size = 0
		l.modulate = Color.WHITE
		l.visible = false
		add_child(l)
		_near.append(l)


## The numbers on the next few poles ahead.
func tick(eye: Vector3, dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.4
	var best := []
	for q: Array in _poles:
		var d := Vector2(q[0] - eye.x, q[1] - eye.z).length_squared()
		if d < 3600.0:
			best.append([d, q])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _near.size():
		var l: Label3D = _near[i]
		l.visible = i < best.size()
		if l.visible:
			var q: Array = best[i][1]
			l.text = str(int(q[3]))
			l.position = mountain.on(q[0], q[1]) + Vector3(0, 1.72, 0) - Vector3(sin(q[5]), 0, cos(q[5])) * 0.07
			l.rotation.y = q[5] + PI


## The same mesh in many places, a MultiMesh for each part of the mountain, so that what is far away is not drawn.
func _spread(places: Array, turn: int, mesh: Mesh, from: float, far: float, built: bool, inked := false) -> void:
	var cells := {}
	for q: Array in places:
		cells.get_or_add(Vector2i((Vector2(q[0], q[1]) / CELL).floor()), []).append(q)
	for c: Vector2i in cells:
		var here: Array = cells[c]
		var mid := mountain.on(here[0][0], here[0][1])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = inked
		mm.mesh = mesh
		mm.instance_count = here.size()
		for i in here.size():
			if inked:
				mm.set_instance_color(i, INK[int(here[i][2])])
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, here[i][turn]), mountain.on(here[i][0], here[i][1]) - mid))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = mid
		_show(mi, from, far, built)


func _show(mi: GeometryInstance3D, from: float, far: float, built: bool) -> void:
	mi.material_override = _paint
	mi.visibility_range_begin = from
	mi.visibility_range_end = far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if built:
		mi.add_to_group("built")
	add_child(mi)


var _paint := Resort._painted()


## A round post: `n` sides, from `a` up to `b`.
static func _post(st: SurfaceTool, a: Vector3, b: Vector3, r: float, r2: float, color: Color, n := 5) -> void:
	var up := (b - a).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(up)
	for i in n:
		var p := x * cos(TAU * i / n) + z * sin(TAU * i / n)
		var q := x * cos(TAU * (i + 1) / n) + z * sin(TAU * (i + 1) / n)
		Resort.quad(st, a + q * r, b + q * r2, b + p * r2, a + p * r, color)


## In white: each takes the colour of its run.
static func _pole() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_post(st, Vector3(0, -0.5, 0), Vector3(0, 1.5, 0), 0.045, 0.045, Color.WHITE, 4)
	_post(st, Vector3(0, 1.98, 0), Vector3(0, 2.3, 0), 0.045, 0.045, Color.WHITE, 4)
	Resort.box(st, Vector3(0, 1.74, 0), Vector3(0.50, 0.50, 0.06), Color.WHITE)
	return st.commit()


## The orange top of those on the right-hand side.
static func _cap() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_post(st, Vector3(0, 2.0, 0), Vector3(0, 2.6, 0), 0.06, 0.06, Color("f07a1c"), 4)
	return st.commit()


## A lance: a slender mast that leans over the run, its hoses and its head.
static func _gun() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("b9c2ca")
	_post(st, Vector3(0, -1.0, 0), Vector3(0, 1.5, 0), 0.13, 0.13, Color("f2b51d"), 6)
	_post(st, Vector3(0, 1.2, 0), Vector3(0, 8.6, 2.6), 0.075, 0.05, steel, 5)
	_post(st, Vector3(0, 0.9, -0.5), Vector3(0, 3.6, 0.85), 0.04, 0.04, Color("59636e"), 4)
	Resort.box(st, Vector3(0, 8.6, 2.75), Vector3(0.22, 0.34, 0.5), Color("d9dee3"))
	Resort.box(st, Vector3(0.35, 0.55, -0.1), Vector3(0.45, 0.9, 0.4), Color("8a949e"))
	Resort.box(st, Vector3(0.35, 1.05, -0.1), Vector3(0.52, 0.12, 0.46), Color(0.93, 0.95, 1.0))
	return st.commit()


## Mattresses round the towers a rider could run into.
func _pads(resort: Resort) -> void:
	var at := []
	for l: Resort.Lift in resort.lifts:
		for h: Vector3 in l.towers:
			for p: Dictionary in mountain.info.pistes:
				var close: bool = p.line.any(func(q: Array) -> bool: return Vector2(q[0] - h.x, q[1] - h.z).length() < p.half + 13.0)
				if close:
					at.append([h.x, h.z, atan2(l.across.x, l.across.z)])
					break
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:                                   # one on top of the other, strapped
		_post(st, Vector3(0, -0.4 + i * 0.86, 0), Vector3(0, 0.42 + i * 0.86, 0), 0.62, 0.62, PAD if i % 2 == 0 else Color("e9edf2"), 8)
	Resort.quad(st, Vector3(-0.44, 2.14, -0.44), Vector3(-0.44, 2.14, 0.44), Vector3(0.44, 2.14, 0.44), Vector3(0.44, 2.14, -0.44), PAD)
	_spread(at, 2, st.commit(), 0.0, 500.0, false)


func _fences(rows: Array) -> void:
	var sites := []
	for r: Array in rows:                         # rows of one place in one mesh
		if sites.is_empty() or Vector2(sites[-1][0][0][0], sites[-1][0][0][1]).distance_to(Vector2(r[0][0], r[0][1])) > 170.0:
			sites.append([])
		sites[-1].append(r)
	var steel := Color("5d5148")
	for s: Array in sites:
		var mid := mountain.on(s[0][0][0], s[0][0][1])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r: Array in s:
			for i in r.size():
				var p := mountain.on(r[i][0], r[i][1])
				var n := mountain.normal(p.x, p.z)
				var down := Vector3(n.x, 0, n.z).normalized()
				var top := p + (n + down * 0.25).normalized() * 2.9
				p -= mid
				top -= mid
				_post(st, p - n * 0.5, top, 0.10, 0.08, steel, 4)
				_post(st, p + down * 2.1 - Vector3(0, 1.7, 0), p.lerp(top, 0.62), 0.07, 0.07, steel, 3)
				if i + 1 < r.size():
					var p2 := mountain.on(r[i + 1][0], r[i + 1][1])
					var n2 := mountain.normal(p2.x, p2.z)
					var top2 := p2 + (n2 + Vector3(n2.x, 0, n2.z).normalized() * 0.25).normalized() * 2.9 - mid
					p2 -= mid
					for k in 5:
						var a := p.lerp(top, 0.24 + 0.18 * k)
						var b := p2.lerp(top2, 0.24 + 0.18 * k)
						var h := (top - p).normalized() * 0.09
						Resort.quad(st, a - h, a + h, b + h, b - h, steel)
						Resort.quad(st, b - h, b + h, a + h, a - h, steel)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.position = mid
		_show(mi, 0.0, 1800.0, true)


func _slow(places: Array) -> void:
	for s: Dictionary in places:
		if s.nets.is_empty() and s.sign.is_empty():
			continue
		var first: Array = s.nets[0] if not s.nets.is_empty() else s.sign
		var mid := mountain.on(first[0], first[1])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for n: Array in s.nets:
			var a := Vector2(n[0], n[1])
			var b := Vector2(n[2], n[3])
			mountain.fence(PackedVector2Array([a, a.lerp(b, 0.5), b]), 3.0)
			for k in 3:
				var p := mountain.on(a.lerp(b, k / 2.0).x, a.lerp(b, k / 2.0).y) - mid
				_post(st, p - Vector3(0, 0.4, 0), p + Vector3(0, 1.55, 0), 0.05, 0.05, SIGN, 5)
			for k in 2:                              # a banner, black and yellow
				var p := mountain.on(a.lerp(b, k / 2.0).x, a.lerp(b, k / 2.0).y) - mid
				var q := mountain.on(a.lerp(b, (k + 1) / 2.0).x, a.lerp(b, (k + 1) / 2.0).y) - mid
				for i in 6:
					var u := p.lerp(q, i / 6.0)
					var v := p.lerp(q, (i + 1) / 6.0)
					var low := Vector3(0, 0.40 - 0.05 * sin(PI * i / 6.0), 0)
					var high := Vector3(0, 1.35 - 0.10 * sin(PI * (i + 0.5) / 6.0), 0)
					var c := SIGN if i % 2 == 0 else Color("1a1b1f")
					Resort.quad(st, u + low, u + high, v + high, v + low, c)
					Resort.quad(st, v + low, v + high, u + high, u + low, c)
		if not s.sign.is_empty():                    # a yellow lozenge with a cross on it
			var p := mountain.on(s.sign[0], s.sign[1]) - mid
			var t := Transform3D(Basis(Vector3.UP, s.sign[2] + PI), p)
			_post(st, p - Vector3(0, 0.5, 0), p + Vector3(0, 1.9, 0), 0.05, 0.05, Color("8a949e"), 5)
			var o := Vector3(0, 2.35, 0.03)
			for d: Array in [[0.66, Color("1a1b1f"), 0.0], [0.58, SIGN, 0.015]]:
				var z := Vector3(0, 0, d[2])
				Resort.quad(st, t * (o + z + Vector3(-d[0], 0, 0)), t * (o + z + Vector3(0, -d[0], 0)), t * (o + z + Vector3(d[0], 0, 0)), t * (o + z + Vector3(0, d[0], 0)), d[1])
			for d: float in [-1.0, 1.0]:
				var a := o + Vector3(-0.24 * d, -0.24, 0.035)
				var b := o + Vector3(0.24 * d, 0.24, 0.035)
				var w := Vector3(-0.05 * d, 0.05, 0)
				if d > 0.0:
					Resort.quad(st, t * (a - w), t * (b - w), t * (b + w), t * (a + w), Color("1a1b1f"))
				else:
					Resort.quad(st, t * (a + w), t * (b + w), t * (b - w), t * (a - w), Color("1a1b1f"))
			Resort.quad(st, t * (o + Vector3(-0.66, 0, -0.05)), t * (o + Vector3(0, 0.66, -0.05)), t * (o + Vector3(0.66, 0, -0.05)), t * (o + Vector3(0, -0.66, -0.05)), Color("8a949e"))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.position = mid
		_show(mi, 0.0, 320.0, false)


## From post to post, hanging a little, flags on it.
static func rope(st: SurfaceTool, tops: Array) -> void:
	for i in tops.size():
		_post(st, tops[i] - Vector3(0, 1.6, 0), tops[i] + Vector3(0, 0.15, 0), 0.04, 0.04, Color("e8641b"), 5)
		if i == tops.size() - 1:
			break
		for k in 8:
			var a: Vector3 = tops[i].lerp(tops[i + 1], k / 8.0) - Vector3(0, 0.28 * sin(PI * k / 8.0), 0)
			var b: Vector3 = tops[i].lerp(tops[i + 1], (k + 1) / 8.0) - Vector3(0, 0.28 * sin(PI * (k + 1) / 8.0), 0)
			_post(st, a, b, 0.018, 0.018, Color("f07a1c"), 3)
			var tip := (a + b) / 2.0 - Vector3(0, 0.36, 0)
			var ink := Color("f07a1c") if k % 2 == 0 else Color("1a1b1f")
			for t: Array in [[a.lerp(b, 0.15), a.lerp(b, 0.85)], [a.lerp(b, 0.85), a.lerp(b, 0.15)]]:
				Resort.quad(st, t[0], t[1], tip, tip, ink)


## On a pole at `t`, to be read from its +z.
static func closed_sign(st: SurfaceTool, t: Transform3D) -> void:
	_post(st, t.origin - Vector3(0, 0.5, 0), t.origin + Vector3(0, 1.7, 0), 0.05, 0.05, Color("8a949e"), 5)
	var o := Vector3(0, 2.1, 0.04)
	for d: Array in [[0.55, Color("d3222a"), 0.0], [0.41, Color.WHITE, 0.015]]:      # white in a red ring
		for i in 12:
			var u := TAU * i / 12.0
			var v := TAU * (i + 1) / 12.0
			var z := o + Vector3(0, 0, d[2])
			Resort.quad(st, t * z, t * (z + Vector3(cos(v), sin(v), 0) * d[0]), t * (z + Vector3(cos(u), sin(u), 0) * d[0]), t * z, d[1])
			if d[2] == 0.0:
				Resort.quad(st, t * (z - Vector3(0, 0, 0.05)), t * (z + Vector3(cos(u) * d[0], sin(u) * d[0], -0.05)), t * (z + Vector3(cos(v) * d[0], sin(v) * d[0], -0.05)), t * (z - Vector3(0, 0, 0.05)), Color("8a949e"))


## A rope with flags across good snow that ends at a cliff, and a round sign: closed. Whoever wants to can still go under it.
func _closed(places: Array) -> void:
	for c: Dictionary in places:
		var mid := mountain.on(c.rope[2][0], c.rope[2][1])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tops: Array = c.rope.map(func(q: Array) -> Vector3: return mountain.on(q[0], q[1]) - mid + Vector3(0, 1.15, 0))
		rope(st, tops)
		closed_sign(st, Transform3D(Basis(Vector3.UP, c.turn + PI), tops[0] - Vector3(0, 1.15, 0)))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.position = mid
		_show(mi, 0.0, 260.0, false)


## A footbridge on cables over the run called after one, with people looking down from it.
func _bridge(q: Array) -> void:
	var a := Vector3(q[0], q[4], q[1])
	var b := Vector3(q[2], q[4], q[3])
	var mid := (a + b) / 2.0
	var on := (b - a).normalized()
	var side := on.cross(Vector3.UP) * 0.95
	var long := a.distance_to(b)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("7a5236")
	var steel := Color("6b7681")
	var snow := Color(0.92, 0.94, 0.985)
	var deck := func(t: float) -> Vector3: return a.lerp(b, t) - mid - Vector3(0, 0.9 * sin(PI * t), 0)
	var rope := func(t: float) -> Vector3: return a.lerp(b, t) - mid + Vector3(0, 5.0 - 4.1 * sin(PI * t), 0)
	var n := int(long / 2.0)
	for i in n:
		var p: Vector3 = deck.call(float(i) / n)
		var r: Vector3 = deck.call(float(i + 1) / n)
		Resort.quad(st, p - side, r - side, r + side, p + side, snow)
		Resort.quad(st, p + side - Vector3(0, 0.22, 0), r + side - Vector3(0, 0.22, 0), r - side - Vector3(0, 0.22, 0), p - side - Vector3(0, 0.22, 0), wood)
		for s: float in [-1.0, 1.0]:
			var o := side * s
			var down := Vector3(0, 0.22, 0)
			if s < 0.0:
				Resort.quad(st, p + o, p + o - down, r + o - down, r + o, wood)
			else:
				Resort.quad(st, r + o, r + o - down, p + o - down, p + o, wood)
			var c: Vector3 = rope.call(float(i) / n)
			var d: Vector3 = rope.call(float(i + 1) / n)
			_post(st, c + o, d + o, 0.06, 0.06, steel, 3)
			_post(st, p + o, c + o, 0.025, 0.025, steel, 3)
			_post(st, p + o + Vector3(0, 1.05, 0), r + o + Vector3(0, 1.05, 0), 0.04, 0.04, wood, 3)
			_post(st, p + o, p + o + Vector3(0, 1.05, 0), 0.04, 0.04, wood, 3)
	for e: Array in [[a, -on], [b, on]]:                          # its towers, their stays, and steps down to the snow
		var foot := mountain.on(e[0].x, e[0].z)
		for s: float in [-1.0, 1.0]:
			_post(st, foot - mid + side * s * 1.25 - Vector3(0, 1.5, 0), e[0] - mid + side * s * 1.05 + Vector3(0, 5.2, 0), 0.20, 0.16, wood, 5)
			var tie := mountain.on(e[0].x + e[1].x * 9.0, e[0].z + e[1].z * 9.0) - mid
			_post(st, e[0] - mid + side * s + Vector3(0, 5.0, 0), tie + side * s, 0.05, 0.05, steel, 3)
		_post(st, e[0] - mid - side * 1.2 + Vector3(0, 4.7, 0), e[0] - mid + side * 1.2 + Vector3(0, 4.7, 0), 0.13, 0.13, wood, 4)
		var steps := maxi(int((e[0].y - foot.y) / 0.35), 1)
		for k in steps:
			var p: Vector3 = e[0] - mid + e[1] * (0.3 + k * 0.42) - Vector3(0, 0.35 * k + 0.1, 0)
			if p.y + mid.y < mountain.height(p.x + mid.x, p.z + mid.z):
				break
			Resort.quad(st, p - side - on * 0.24, p - side + on * 0.24, p + side + on * 0.24, p + side - on * 0.24, wood)
			Resort.quad(st, p + side - on * 0.24, p + side + on * 0.24, p - side + on * 0.24, p - side - on * 0.24, wood)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = mid
	_show(mi, 0.0, 1100.0, true)
	var people := []
	for t: float in [0.36, 0.41, 0.58]:
		people.append([mid + deck.call(t) + side * 0.5, side + on * 0.3 * (t - 0.45), int(t * 100.0)])
	add_child(Crowd.standing(people))
