class_name Resort
extends Node3D
## What people built on the mountain: the lifts, the village, and the lips of the jumps.

const PACE := 5.0                     # the cable (m/s)
const GAP := 26.0                     # between two chairs
const TOW := 3.0                       # a drag lift's rider is pulled along this far behind where the pole meets the cable
const ASIDE := 0.30                    # and stands this far beside the pole, one half of the bar behind their thighs
const BAR := 0.70                      # which is this high above the snow
const BOARD := 16.0                   # ride this close to where the chairs pick people up to get on
const LOAD := 5.0                     # m up the cable to that place
const LEAVE := 7.0                    # and before its end where they stand up
const COLORS := {"blue": Color("2f6fe0"), "red": Color("e0453a"), "black": Color("1d2026")}

class Lift:
	var name := ""
	var bottom := Vector3.ZERO
	var top := Vector3.ZERO
	var line := PackedVector3Array()  # the cable's middle, bottom to top
	var towers := []                 # their heads
	var far := PackedFloat32Array()   # metres along it at each point
	var length := 0.0
	var across := Vector3.RIGHT
	var drag := false                 # towed over the snow, not carried
	var cabin := false                # a télécabine
	var gone := 0.0                   # m the cable has run
	var pace := PACE                  # and how fast it goes: `Roam` slows it to get on and off
	var peopled := true
	var shut := false                 # not theirs to ride yet (`Progress`)
	var still := false                # its cable stands
	var empty := false                # and nobody sits on it or waits for it
	var run := 1.0                    # 0 .. 1: how far it has got going
	var moving: Array[ShaderMaterial] = []      # its chairs and people: the shader takes them along



	func wide() -> float:             # half the way between the two cables
		return 1.7 if drag else 2.6

	func gap() -> float:
		return 15.0 if drag else (GAP * 2.0 if cabin else GAP)

	## Its name as people say it.
	func title() -> String:
		if not cabin:
			return name
		return "Télécabine " + ("de la " + name.substr(3) if name.begins_with("La ") else "des " + name.substr(4))

	func way() -> Vector3:
		return Vector3(top.x - bottom.x, 0, top.z - bottom.z).normalized()

	## Who sits on the chair (or holds the bar) that is `n` gaps ahead of the cable's mark: which of Crowd's, or -1.
	func taken(n: int) -> int:
		if cabin:                     # nobody can see in
			return -1
		var k := posmod(n, 6 if drag else 9)
		return (k - 1) / 2 if k % 2 == 1 and k < 8 else -1

	## The same for whoever waits below: into every second cabin some of them go.
	func boards(n: int) -> int:
		return posmod(n, 8) / 2 if cabin and posmod(n, 2) == 0 else taken(n)

	func at(d: float) -> Vector3:
		var i := clampi(far.bsearch(d) - 1, 0, line.size() - 2)
		return line[i].lerp(line[i + 1], clampf((d - far[i]) / (far[i + 1] - far[i]), 0.0, 1.0))

var mountain: Mountain
var lifts: Array[Lift] = []
var without := Vector3(0, -9999, 0)      # where the rider's own chair is
var _steel := _plain(Color("5b6672"), 0.5)


static func _plain(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func setup(m: Mountain) -> void:
	mountain = m
	gloss.shader = Shader.new()
	gloss.shader.code = GLOSS
	var chair := _chair()
	for l in m.info.lifts:
		_lift(l, chair)
	_lips()
	_village()
	_hamlet()
	_queues()


# --- lifts

static func _hang(a: Vector3, b: Vector3, t: float) -> Vector3:
	return a.lerp(b, t) - Vector3(0, a.distance_to(b) * 0.072 * t * (1.0 - t), 0)


## How much higher than it must be a cable from a to b passes over the snow, at its lowest. Near the ends it comes down.
func _over(a: Vector3, b: Vector3, l: Lift, want: float) -> float:
	var least := INF
	var steps := int(a.distance_to(b) / 3.0)
	for k in range(1, steps):
		var c := _hang(a, b, float(k) / steps)
		var to_end := minf(Vector2(c.x - l.bottom.x, c.z - l.bottom.z).length(), Vector2(c.x - l.top.x, c.z - l.top.z).length())
		for s: float in [-1.0, 1.0]:
			var q := c + l.across * l.wide() * s
			least = minf(least, c.y - mountain.height(q.x, q.z) - minf(want, 2.9 + to_end * 0.08))
	return least


func _lift(d: Dictionary, chair: Mesh) -> void:
	var l := Lift.new()
	l.name = d.name
	l.drag = d.has("drag")
	l.cabin = d.has("cabin")
	var high := 10.5 if not l.drag else 6.2
	var head := 3.3 if not l.drag else 4.6             # low enough at both ends to sit down on
	var most := 13 if not l.drag else 6
	l.bottom = mountain.on(d.bottom[0], d.bottom[1])
	l.top = mountain.on(d.top[0], d.top[1])
	var flat := Vector3(l.top.x - l.bottom.x, 0, l.top.z - l.bottom.z)
	l.across = flat.normalized().cross(Vector3.UP)
	# each tower as far on as the chairs still pass well over the snow, 130 m at most, and beside the runs, not on them
	var n := int(flat.length() / 10.0)
	# through a station the cable runs level, or as the snow under it does: it sets off from its far edge
	var out := func(from: Vector3, way: Vector3, up: float) -> Vector3:
		var y := from.y + up
		for k in range(1, 12):
			for s: float in [-1.0, 0.0, 1.0]:
				var q := from + way * k + l.across * l.wide() * s
				y = maxf(y, mountain.height(q.x, q.z) + up - 0.35)
		return Vector3(from.x + way.x * 11.0, y, from.z + way.z * 11.0)
	var heads := [l.bottom + Vector3(0, head, 0)]
	heads.append(out.call(l.bottom, flat.normalized(), head))
	var leave: Vector3 = out.call(l.top, -flat.normalized(), head + (0.0 if l.drag else 0.2))
	var last := 1
	n -= 1
	while last < n:
		var next := n
		var best := -INF
		var there := Vector3.ZERO
		for more: float in [0.0, 4.0, 8.0]:            # taller and further before one that stands in the way
			for i in range(mini(last + most + int(more), n), last, -1):
				var p := l.bottom + flat * float(i) / (n + 1)
				var b := leave if i == n else mountain.on(p.x, p.z) + Vector3(0, high + more, 0)
				var over := minf(_over(heads[-1], b, l, 3.4 if l.drag else 5.5), 0.0)
				if i < n and not l.drag and mountain.ground(p.x, p.z).b > 0.2:
					over -= 3.5
				if over > best:
					best = over
					next = i
					there = b
				if over >= 0.0:
					break
			if best >= 0.0:
				break
		heads.append(there)
		last = next
	l.towers = heads.slice(2, -1)
	heads.append(l.top + Vector3(0, head + (0.0 if l.drag else 0.2), 0))
	_towers(l.towers, l.across, 0.62 if l.drag else 1.0)
	for i in heads.size() - 1:
		var a: Vector3 = heads[i]
		var b: Vector3 = heads[i + 1]
		for k in 8:
			l.line.append(_hang(a, b, k / 8.0))
	l.line.append(heads[-1])
	l.far.append(0.0)
	for i in range(1, l.line.size()):
		l.far.append(l.far[-1] + l.line[i].distance_to(l.line[i - 1]))
	l.length = l.far[-1]
	_cable(l)
	_station(l.bottom, l.across, true, l.drag, l.title())
	_station(l.top, l.across, false, l.drag, l.title())
	var up := func(d: float) -> Vector3: return l.at(d) + l.across * l.wide()
	var back := func(d: float) -> Vector3: return l.at(l.length - d) - l.across * l.wide()
	var gap := l.gap()
	if l.drag:
		var snow := func(d: float) -> Vector3:
			return on_tow(l, d, ASIDE)
		_going(l, _bar(), back, 0.0, gap, 1)
		for k in 3:                                  # one in six goes up empty
			_going(l, _bar(), up, k * 2.0 * gap, gap, 6)
			_going(l, tow_bar(), up, (k * 2.0 + 1.0) * gap, gap, 6, 320.0, 0.0, 420.0, snow, true)
		for k in 3:
			_going(l, Crowd.person(k, true), snow, (k * 2.0 + 1.0) * gap, gap, 6, 320.0, 0.0, 420.0, Callable(), true)
	elif l.cabin:
		for way: Callable in [up, back]:
			_going(l, _cabin(), way, 0.0, gap, 1, 160.0, 0.0, 260.0)
			_going(l, _plain_cabin(), way, 0.0, gap, 1, 480.0, 260.0, 3000.0)
	else:
		_going(l, chair, up, 0.0, gap, 1, 160.0, 0.0, PLAIN)
		_going(l, _plain_chair(), up, 0.0, gap, 1, 480.0, PLAIN, FAINT)
		_going(l, chair, back, 0.0, gap, 1, 160.0, 0.0, PLAIN)
		_going(l, _plain_chair(), back, 0.0, gap, 1, 480.0, PLAIN, FAINT)
		for k in 4:                                  # and people on some of the chairs
			_going(l, Crowd.seated(k), up, (k * 2.0 + 1.0) * gap, gap, 9, 320.0, 0.0, 420.0, Callable(), true)
	lifts.append(l)


static func _painted() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	return m


func _towers(at: Array, across: Vector3, size := 1.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -10.5, 0), Vector3(0.55, 21.0, 0.55), Color("6b7681"))
	box(st, Vector3(0, 0.15, 0), Vector3(6.2, 0.35, 0.5), Color("59636e"))
	for x: float in [-2.6, 2.6]:
		box(st, Vector3(x, -0.1, 0), Vector3(0.25, 0.35, 2.6), Color("2f363d"))
	box(st, Vector3(0, 0.42, 0), Vector3(5.6, 0.16, 0.6), Color(0.92, 0.95, 1.0))      # snow on the arm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis(across * size, Vector3.UP, across.cross(Vector3.UP) * size), at[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _painted()
	mi.add_to_group("built")
	add_child(mi)


func _cable(l: Lift) -> void:
	for side: float in [-l.wide(), l.wide()]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p in l.line:
			st.set_normal(Vector3.UP)
			st.add_vertex(p + l.across * side + Vector3(0, 0.05, 0))
			st.set_normal(Vector3.UP)
			st.add_vertex(p + l.across * side - Vector3(0, 0.05, 0))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := _plain(Color("1c2127"))
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## A four-seat chair hanging from (0, 0, 0), looking along +z: a curved hanger, a bent silver frame, four seats side by side.
static func _chair() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("aeb8c0")
	var seat := Color("26405f")
	var bar := func(a: Vector3, b: Vector3, r: float) -> void:
		var way := b - a
		box(st, Vector3.ZERO, Vector3(r, way.length() + r * 0.6, r), steel, Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), (a + b) * 0.5))
	box(st, Vector3(0, -0.06, 0), Vector3(0.20, 0.26, 0.62), Color("6c7882"))      # the grip
	var hang := [Vector3(0, -0.1, 0), Vector3(0, -0.75, -0.30), Vector3(0, -1.25, -0.30), Vector3(0, -1.55, -0.16)]
	for i in 3:
		bar.call(hang[i], hang[i + 1], 0.10)
	bar.call(Vector3(-0.92, -1.55, -0.16), Vector3(0.92, -1.55, -0.16), 0.08)
	for s: float in [-1.0, 1.0]:
		var hoop := [Vector3(s * 0.92, -1.55, -0.16), Vector3(s * 1.07, -1.75, -0.18), Vector3(s * 1.09, -2.45, -0.24), Vector3(s * 1.06, -2.76, 0.0), Vector3(s * 1.05, -2.76, 0.42)]
		for i in 4:
			bar.call(hoop[i], hoop[i + 1], 0.07)
		bar.call(Vector3(s * 1.08, -2.36, -0.22), Vector3(s * 1.08, -2.36, 0.30), 0.06)      # an arm rest
	for i in 4:
		var x := (i - 1.5) * 0.52
		box(st, Vector3(x, -2.71, 0.12), Vector3(0.48, 0.11, 0.55), seat)
		box(st, Vector3(x, -2.33, -0.18), Vector3(0.48, 0.64, 0.09), seat)
	return st.commit()


const POD := Color("d8402f")

## A cabin for eight hanging from (0, 0, 0), looking along +z: a rounded pod of dark glass over a red belly, skis in the rack
## on its door (Guillaume, 2026-12-29: "télécabines"). The glass is the stations': it shines, and nobody sees in.
static func _cabin() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("aeb8c0")
	box(st, Vector3(0, -0.06, 0), Vector3(0.22, 0.28, 0.80), Color("6c7882"))
	box(st, Vector3(0, -0.45, 0), Vector3(0.13, 0.72, 0.16), steel)
	box(st, Vector3(0, -0.82, 0), Vector3(1.3, 0.09, 0.16), steel)
	const GLASS := Color(0.055, 0.08, 0.105, 0.0)
	# rings from the roof down: height, half its width, half its length, what lies under it
	var rings := [[-0.84, 0.50, 0.55, Color("c9d0d6")], [-0.93, 0.84, 0.96, Color("c9d0d6")], [-1.04, 0.97, 1.12, GLASS], [-1.55, 1.05, 1.22, GLASS], [-2.05, 1.08, 1.26, Color("e9edf0")],
		[-2.12, 1.08, 1.26, POD], [-2.62, 1.02, 1.18, POD], [-2.84, 0.86, 1.00, Color("2a3037")], [-2.90, 0.70, 0.84, Color("2a3037")]]
	const ROUND := 5                       # points to a corner
	var ring := func(r: Array) -> Array:
		var out := []
		for q in 4:
			var c := Vector2([1, -1, -1, 1][q], [1, 1, -1, -1][q])
			for k in ROUND:
				var a := PI * 0.5 * (q + float(k) / (ROUND - 1))
				var soft: float = 0.34
				out.append(Vector3(c.x * (r[1] - soft) + cos(a) * soft, r[0], c.y * (r[2] - soft) + sin(a) * soft))
		return out
	for i in rings.size() - 1:
		var a: Array = ring.call(rings[i])
		var b: Array = ring.call(rings[i + 1])
		var lean: float = (rings[i + 1][1] - rings[i][1]) / maxf(rings[i][0] - rings[i + 1][0], 0.01)
		for k in a.size():
			var n := (k + 1) % a.size()
			var c: Color = rings[i][3]
			var corner := k % ROUND != ROUND - 1
			if c.a < 0.5 and corner and k % ROUND in [1, 2]:
				c = Color("30363d")            # the posts between its panes
			for v: Array in [[a, k], [b, n], [a, n], [a, k], [b, k], [b, n]]:
				var p: Vector3 = v[0][v[1]]
				var turn := int(v[1])
				var angle := PI * 0.5 * (turn / ROUND + float(turn % ROUND) / (ROUND - 1))
				var out := Vector3(cos(angle), lean, sin(angle)).normalized()
				st.set_color(c)
				st.set_normal(out)
				st.add_vertex(p)
	for r: Array in [rings[0], rings[-1]]:       # its roof and its floor
		var up: bool = r == rings[0]
		var a: Array = ring.call(r)
		for k in range(1, a.size() - 1):
			for v: int in ([0, k, k + 1] if up else [0, k + 1, k]):
				st.set_color(r[3])
				st.set_normal(Vector3.UP if up else Vector3.DOWN)
				st.add_vertex(a[v])
	for s: float in [-1.0, 1.0]:           # the rack, and what is in it
		box(st, Vector3(s * 1.13, -2.45, 0), Vector3(0.10, 0.34, 1.1), Color("30363d"))
		for k in 3:
			box(st, Vector3(s * 1.17, -1.92, -0.34 + 0.3 * k), Vector3(0.05, 1.45, 0.11), [Color("2f74c8"), Color("f0b02e"), Color("3aa38c")][k])
	return st.commit()


## The same from further off.
static func _plain_cabin() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -0.4, 0), Vector3(0.14, 0.9, 0.14), Color("aeb8c0"))
	box(st, Vector3(0, -0.92, 0), Vector3(1.8, 0.16, 2.1), Color("c9d0d6"))
	box(st, Vector3(0, -1.54, 0), Vector3(2.1, 1.08, 2.45), Color("26333f"))
	box(st, Vector3(0, -2.48, 0), Vector3(2.1, 0.80, 2.45), POD)
	return st.commit()


## The two ends of a lift, after pictures of modern ones Guillaume sent (2026-12-28; a smooth white shell was "inflated
## instead of realistic"): a long straight vault of dark glass over a dark skirt, a pale line where they meet, slanted
## glass ends in a silver frame, on two square columns; beside it a small tiled house. No maker's name or mark on it.
## It is big enough to hide whoever gets on or off beneath it: from high behind, where the camera is, nobody sees how
## they do it. The cable runs level through it (`_lift`).
func _station(p: Vector3, across: Vector3, low: bool, small := false, called := "") -> void:
	const SILVER := Color("b4bdc5")
	const GLASS := [Color(0.050, 0.075, 0.10, 0.0), Color(0.075, 0.105, 0.135, 0.0)]      # no alpha: it shines, see GLOSS
	const SEAM := Color("5d6a75")
	const SKIRT := Color("2a3037")
	const STRIPE := Color("e9edf0")
	const WOOD := Color("8a7458")
	const TILE := Color("a9afb4")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var on := -1.0 if low else 1.0             # along the line, away from the wheel
	var k := 0.56 if small else 1.0
	var wide := 5.1 * k                        # half of it
	var from := -5.2 if small else -6.4        # it reaches from behind the wheel
	var to := 7.4 if small else 10.8           # to where the chairs are well under way
	var high := 4.2 if small else 3.05         # its underside: hangers go through it, chairs pass below
	# the section, from the ridge out and down: how far out, how high, how far the ends are cut back there
	var cut := [Vector3(0.0, 3.75, 1.5), Vector3(0.30, 3.66, 1.42), Vector3(0.56, 3.36, 1.2), Vector3(0.77, 2.86, 0.86), Vector3(0.91, 2.24, 0.48),
		Vector3(1.0, 1.42, 0.0), Vector3(1.0, 1.28, 0.0), Vector3(0.90, 0.0, 0.75)]
	var spot := func(i: int, s: float, z: float) -> Vector3:      # on the skin, no further along than the end lets it
		var c: Vector3 = cut[i]
		return Vector3(s * c.x * wide, high + c.y * k, on * clampf(z, from + c.z * k, to - c.z * k))
	var normal := func(i: int, s: float) -> Vector3:
		var a: Vector3 = cut[maxi(i - 1, 0)]
		var b: Vector3 = cut[mini(i + 1, 5)]
		return Vector3(s * (a.y - b.y) * k, (b.x - a.x) * wide, 0).normalized() if i > 0 else Vector3.UP
	var skin := func(q: Array, n: Array, c: Color, turned: bool) -> void:
		for tri: Array in [[0, 1, 2], [0, 2, 3]]:
			for v: int in ([tri[0], tri[2], tri[1]] if not turned else tri):
				st.set_color(c)
				st.set_normal(n[v])
				st.add_vertex(q[v])
	# panes and the thin seams between them
	var ends := [from, from + 0.34 * k]
	var z := from + 1.75 * k
	while z < to - 1.8 * k:
		ends.append_array([z, z + 0.07])
		z += 1.32 * k
	ends.append_array([to - 0.34 * k, to])
	for g in ends.size() - 1:
		var seam := g % 2 == 0
		var edge := g == 0 or g == ends.size() - 2
		for s: float in [-1.0, 1.0]:
			var turned := (s > 0.0) != (on > 0.0)
			for i in cut.size() - 1:
				var c: Color = GLASS[(g / 2) % 2] if i < 5 else SKIRT
				if seam:
					c = SEAM if i < 5 else SKIRT.lightened(0.10)
				if i == 5:
					c = STRIPE
				if edge:
					c = SILVER
				var za: float = ends[g]
				var zb: float = ends[g + 1]
				var q := []
				for v: Vector2i in [Vector2i(i, 0), Vector2i(i, 1), Vector2i(i + 1, 1), Vector2i(i + 1, 0)]:
					var c_: Vector3 = cut[v.x]
					var w := za if v.y == 0 else zb
					if edge:                   # the frame keeps its width all round the slanted end
						w = (from + c_.z * k + (0.0 if v.y == 0 else 0.34 * k)) if g == 0 else (to - c_.z * k - (0.0 if v.y == 1 else 0.34 * k))
					else:
						w = clampf(w, from + (c_.z + 0.34) * k, to - (c_.z + 0.34) * k)
					q.append(Vector3(s * c_.x * wide, high + c_.y * k, on * w))
				var flat: Vector3 = Vector3(s, -0.42, 0).normalized() if i == 6 else Vector3(s, 0, 0)
				var off := Vector3(0, 0.0, 0.06 * sin(g * 2.4))      # each pane a hair out of true, as they are
				var na: Vector3 = (normal.call(i, s) + off).normalized()
				var nb: Vector3 = (normal.call(i + 1, s) + off).normalized()
				skin.call(q, [na, na, nb, nb] if i < 5 else [flat, flat, flat, flat], c, turned)
	# the slanted ends: glass set back in its frame, upright bars, a sill
	for e: float in [-1.0, 1.0]:
		var way := on * e
		for i in cut.size() - 1:
			for s: float in [-1.0, 1.0]:
				var ps := []
				for v: Array in [[i, 1.0, 0.0], [i + 1, 1.0, 0.0], [i + 1, 0.93, 0.0], [i, 0.93, 0.0]]:
					var c: Vector3 = cut[v[0]]
					var y := lerpf(1.6, c.y, v[1])
					ps.append(Vector3(s * c.x * v[1] * wide, high + y * k, on * ((to if e > 0.0 else from) - e * c.z * k)))
				var out := Vector3(0, 0, way)
				var n := [out, out, out, out]
				var turned := (s > 0.0) != (way > 0.0)
				skin.call(ps, n, SILVER, not turned)
				var deep := Vector3(0, 0, -way * 0.30 * k)
				var mid := Vector3(0, high + 1.6 * k, on * ((to if e > 0.0 else from) - e * 0.5 * k)) + deep
				var tri := [ps[3] + deep, ps[2] + deep, mid, mid]
				skin.call(tri, n, GLASS[0], not turned)
				skin.call([ps[3], ps[2], ps[2] + deep, ps[3] + deep], n, SILVER.darkened(0.35), not turned)
		var low_: Array = []                   # the glass goes down to the sill
		for s: float in [-1.0, 1.0]:
			low_.append(Vector3(s * 0.90 * 0.93 * wide, high + 1.6 * 0.07 * k, on * ((to if e > 0.0 else from) - e * 0.75 * k) - way * 0.30 * k))
		var heart := Vector3(0, high + 1.6 * k, on * ((to if e > 0.0 else from) - e * 0.5 * k) - way * 0.30 * k)
		var ahead := Vector3(0, 0, way)
		skin.call([low_[0], low_[1], heart, heart], [ahead, ahead, ahead, ahead], GLASS[0], way < 0.0)
		box(st, (low_[0] + low_[1]) * 0.5 + Vector3(0, -0.06, way * 0.17 * k), Vector3(wide * 1.80, 0.20 * k, 0.34 * k), SILVER)
		for x: float in [-0.66, -0.33, 0.0, 0.33, 0.66]:
			var top_ := lerpf(3.4, 2.75, absf(x) / 0.66)
			var plane := func(y: float) -> float:             # how far back the glass is at this height
				return (0.75 - 0.5 * y) if y < 1.4 else (y - 1.4) * 0.58
			var a := Vector3(x * wide, high + 0.15 * k, on * ((to if e > 0.0 else from) - e * plane.call(0.15) * k))
			var m := Vector3(x * wide, high + 1.45 * k, on * ((to if e > 0.0 else from) - e * plane.call(1.45) * k))
			var b := Vector3(x * wide, high + top_ * k, on * ((to if e > 0.0 else from) - e * plane.call(top_) * k))
			var back := Vector3(0, 0, -way * 0.22 * k)
			Crowd._bone(st, a + back, m + back, 0.045, 0.045, SEAM)
			Crowd._bone(st, m + back, b + back, 0.045, 0.045, SEAM)
	# its underside: boards, and the two slots the hangers run in
	var bed := (from + to) * 0.5 * on
	var length := to - from - 1.7 * k
	box(st, Vector3(0, high + 0.05, bed), Vector3(wide * 1.78, 0.12, length), WOOD)
	for s: float in [-1.0, 1.0]:
		box(st, Vector3(s * (1.7 if small else 2.6), high - 0.03, bed), Vector3(0.5, 0.10, length + 0.2), Color("15191d"))
	# two square columns
	for at: float in ([-1.8, 4.6] if small else [-2.7, 7.0]):
		var r := 0.46 if small else 0.85
		box(st, Vector3(0, high * 0.5 - 1.2, on * at), Vector3(r, high + 2.4, r * 1.25), SILVER)
		box(st, Vector3(0, high - 0.16, on * at), Vector3(wide * 1.5, 0.34 * k, r * 0.8), SILVER.darkened(0.25))
	# the small house beside it: tiles, dark windows, a door, a flat roof
	var room := Vector3(2.6, 2.7, 3.2) if small else Vector3(3.4, 3.0, 5.2)
	var hut := Transform3D(Basis.IDENTITY, Vector3(-wide - room.x * 0.5 - 1.3, 0, -on * 1.0))
	box(st, Vector3(0, room.y * 0.5 - 0.9, 0), Vector3(room.x, room.y + 1.8, room.z), TILE, hut)
	for y: float in [0.75, 1.5, 2.25]:
		box(st, Vector3(0, y, 0), Vector3(room.x + 0.02, 0.035, room.z + 0.02), TILE.darkened(0.25), hut)
	box(st, Vector3(0, 1.55, 0), Vector3(room.x + 0.05, 1.0, room.z * 0.62), GLASS[1], hut)
	box(st, Vector3(-0.35, 1.55, 0), Vector3(room.x * 0.45, 1.0, room.z + 0.05), GLASS[1], hut)
	box(st, Vector3(room.x * 0.32, 1.0, 0), Vector3(0.85, 2.1, room.z + 0.06), SKIRT, hut)
	box(st, Vector3(0, room.y + 0.10, 0), Vector3(room.x + 0.5, 0.24, room.z + 0.5), SKIRT, hut)
	box(st, Vector3(0, room.y + 0.32, 0), Vector3(room.x + 0.2, 0.22, room.z + 0.2), Color(0.80, 0.85, 0.94), hut)
	if low and not small:                      # gates the queue goes through
		for x: float in [1.7, 3.5, 4.4, 5.3, 6.2]:        # the wide one is for whoever rides in, the others for `Queues`
			box(st, Vector3(x, 0.1, on * -7.4), Vector3(0.16, 1.9, 0.8), SILVER)
			box(st, Vector3(x, 1.09, on * -7.4), Vector3(0.18, 0.08, 0.82), SKIRT)
			if x > 3.0 and x < 6.0:
				box(st, Vector3(x + 0.34, 0.7, on * -7.2), Vector3(0.5, 0.05, 0.05), Color("c8402f"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = gloss
	mi.transform = Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), p)
	mi.add_to_group("built")
	mi.visibility_range_end = SMALL
	add_child(mi)
	st = SurfaceTool.new()                     # from across the valley: its outline
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := on * (from + to) * 0.5
	box(st, Vector3(0, high + 1.2 * k, mid), Vector3(wide * 2.0, 2.4 * k, to - from - 1.0), GLASS[1])
	box(st, Vector3(0, high + 2.9 * k, mid), Vector3(wide * 1.3, 1.2 * k, to - from - 2.6), GLASS[1])
	for at: float in ([-1.8, 4.6] if small else [-2.7, 7.0]):
		box(st, Vector3(0, high * 0.5 - 1.2, on * at), Vector3(1.0 * k, high + 2.4, 1.2 * k), SILVER)
	box(st, Vector3(0, room.y * 0.5 - 0.9, 0), Vector3(room.x, room.y + 1.8, room.z), TILE, hut)
	box(st, Vector3(0, room.y + 0.2, 0), Vector3(room.x + 0.4, 0.4, room.z + 0.4), Color(0.80, 0.85, 0.94), hut)
	var plain := MeshInstance3D.new()
	plain.mesh = st.commit()
	plain.material_override = gloss
	plain.transform = mi.transform
	plain.visibility_range_begin = SMALL
	add_child(plain)
	for s: float in [-1.0, 1.0]:               # its name on the skirt
		var name_ := Label3D.new()
		name_.text = called.to_upper()
		name_.font = UI.font(600)
		name_.font_size = 96
		name_.pixel_size = 0.82 * k / 96.0
		name_.outline_size = 0
		name_.modulate = Color("e9edf0")
		name_.double_sided = false
		name_.visibility_range_end = 160.0
		var lean := Basis(Vector3.UP, s * PI * 0.5) * Basis(Vector3.RIGHT, 0.38)
		name_.transform = mi.transform * Transform3D(lean, Vector3(s * (wide * 0.955 + 0.04), high + 0.68 * k, on * (from + to) * 0.5))
		add_child(name_)


## What a station is made of. Its glass mirrors the sky, a line of peaks and the snow, and never lets anybody see in
## (Guillaume, 2026-12-28: "glossy but not transparent"): all made up here from the way it faces, nothing is drawn twice.
const GLOSS := """
shader_type spatial;
render_mode cull_back;
uniform vec4 mist;
uniform vec3 to_sun;
uniform vec3 sun_thrown = vec3(1.0);
varying vec3 out_;
varying highp vec3 at;
void vertex() {
	out_ = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	ALBEDO = COLOR.rgb;
	if (COLOR.a < 0.5) {
		vec3 n = normalize(out_);
		vec3 v = normalize(CAMERA_POSITION_WORLD - at);
		vec3 r = reflect(-v, n);
		vec3 low = pow(max(mist.rgb, vec3(0.0)), vec3(0.4545));
		vec3 c = mix(low, low * vec3(0.26, 0.46, 0.80), smoothstep(0.05, 0.75, r.y));
		float way = atan(r.x, r.z);
		float peaks = 0.10 + 0.05 * sin(way * 5.0) + 0.035 * abs(sin(way * 13.0 + 1.0)) + 0.02 * sin(way * 29.0);
		c = mix(c, low * vec3(0.30, 0.37, 0.50), smoothstep(peaks + 0.015, peaks - 0.015, r.y));
		c = mix(c, low * vec3(0.86, 0.91, 1.0), smoothstep(0.02, -0.12, r.y));
		float glance = 1.0 - max(dot(n, v), 0.0);
		float much = 0.40 + 0.58 * glance * glance;
		float sun = max(dot(r, to_sun), 0.0);
		EMISSION = COLOR.rgb * (1.0 - much) + c * much + sun_thrown * (pow(sun, 220.0) * 1.5 + pow(sun, 14.0) * 0.28);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
"""
var gloss := ShaderMaterial.new()
const SMALL := 600.0                   # a station from here on: a few boxes
const FAINT := 1400.0                  # and from here two or three dots, not drawn
const PLAIN := 170.0                   # m: from here a chair is three boxes

const GOING := """
shader_type spatial;
render_mode cull_disabled;
uniform float along;           // m gone since the last gap
uniform float gap;
uniform vec4 on_from = vec4(0.0, 0.0, 0.0, -1.0);      // before this line nobody is on it yet
uniform vec3 without;          // the chair the rider is on: `Roam` draws that one
uniform float towed = 0.0;     // a drag lift's bar with somebody on it: how far behind them it is
uniform vec3 own = vec3(0.0);  // the rider's: from the cable to the bar
void vertex() {
	if (towed > 0.0) {
		// UV: how far down the pole (0 at the cable, 1 at the bar), what it is made of. The snow is nearer or further from
		// the cable all the way up: in the instance's colour, how far down it is now, half way, and one gap on, and how far back
		float q = 2.0 * along / gap;
		vec2 to = vec2(COLOR.a, q < 1.0 ? mix(COLOR.r, COLOR.g, q) : mix(COLOR.g, COLOR.b, q - 1.0));
		VERTEX += UV.x * (own.y < 0.0 ? own : vec3(0.0, to.y + 0.70, -to.x - towed));
		COLOR = vec4(UV.y < 0.5 ? vec3(0.028, 0.037, 0.046) : UV.y < 1.5 ? vec3(0.30, 0.34, 0.38) : vec3(0.578, 0.051, 0.028), 1.0);
	}
	// custom: how far to the place one gap on, and how much the way there bends up at its middle
	float k = along / gap;
	vec3 go = INSTANCE_CUSTOM.xyz * k + vec3(0.0, INSTANCE_CUSTOM.w * (1.0 - abs(2.0 * k - 1.0)), 0.0);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * go;
	if (distance(MODEL_MATRIX[3].xyz + go, without) < 4.0 || dot(MODEL_MATRIX[3].xyz + go, on_from.xyz) < on_from.w - 0.05) VERTEX = vec3(0.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	EMISSION = COLOR.rgb * vec3(0.05, 0.055, 0.07);
	if (COLOR.a < 0.5) {                 // a cabin's glass: the sky in it, and the snow
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		vec3 c = mix(vec3(0.50, 0.62, 0.78), vec3(0.12, 0.27, 0.55), smoothstep(0.02, 0.7, r.y));
		c = mix(c, vec3(0.55, 0.62, 0.72), smoothstep(0.02, -0.15, r.y));
		float glance = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION = COLOR.rgb + c * (0.14 + 0.5 * glance * glance);
		ALBEDO = vec3(0.0);
	}
}
"""
static var _going_shader: Shader


## Things that go along `path` (m -> place) for ever, `step` gaps apart. Their places are given once, for `step`
## times as many as are seen, and the shader moves each on to the next: nothing is sent to the graphics card but the time.
func _going(l: Lift, mesh: Mesh, path: Callable, from: float, gap: float, step: int, piece := 320.0, near := 0.0, far := 420.0, behind := Callable(), people := false) -> void:
	if _going_shader == null:
		_going_shader = Shader.new()
		_going_shader.code = GOING
	for part in step:                    # one gap further each time a gap has gone by
		var pieces := {}
		var d := fposmod(from + part * gap, step * gap)
		while d + gap < l.length:
			var k := int(d / piece)
			if not pieces.has(k):
				pieces[k] = []
			pieces[k].append(d)
			d += step * gap
		if pieces.is_empty():
			continue
		var mat := ShaderMaterial.new()
		mat.shader = _going_shader
		mat.set_shader_parameter("gap", gap)
		if behind.is_valid():
			mat.set_shader_parameter("towed", 0.2)
		if people:                           # they get on where they waited (`Queues`), not before
			var foot_ := l.bottom + l.way() * (LOAD - (TOW if l.drag and not behind.is_valid() else 0.0))
			mat.set_shader_parameter("on_from", Vector4(l.way().x, 0.0, l.way().z, l.way().dot(foot_)))
		mat.set_meta("part", part)
		mat.set_meta("parts", step)
		var nodes := []
		for k: int in pieces:
			var places: Array = pieces[k]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true                 # without it the meshes' own colours come out black
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = places.size()
			var box_ := AABB(path.call(places[0]), Vector3.ZERO)
			for i in places.size():
				var a: Vector3 = path.call(places[i])
				var b: Vector3 = path.call(places[i] + gap)
				var m: Vector3 = path.call(places[i] + gap * 0.5)
				box_ = box_.expand(a).expand(b)
				var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), a))
				mm.set_instance_color(i, Color.WHITE)
				if behind.is_valid():
					var on: Array = [0.0, 0.5, 1.0].map(func(q: float) -> Vector3: return behind.call(places[i] + gap * q))
					var mid := m - on[1] as Vector3
					mm.set_instance_color(i, Color(on[0].y - a.y, on[1].y - m.y, on[2].y - b.y, Vector2(mid.x, mid.z).dot(Vector2(way.x, way.z))))
				mm.set_instance_custom_data(i, Color(b.x - a.x, b.y - a.y, b.z - a.z, m.y - (a.y + b.y) * 0.5))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.custom_aabb = box_.grow(6.0)
			mi.visibility_range_begin = near
			mi.visibility_range_end = far
			mi.visible = part == 0
			if near == 0.0:
				mi.layers |= Figure.LAYER    # its shadow (Guillaume, 2026-12-28: "it's a bit weird without it")
			add_child(mi)
			nodes.append(mi)
		mat.set_meta("nodes", nodes)
		l.moving.append(mat)


## A chair from further off: a hanger, a seat and a back.
static func _plain_chair() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -0.85, -0.22), Vector3(0.14, 1.7, 0.14), Color("aeb8c0"))
	box(st, Vector3(0, -2.71, 0.12), Vector3(2.1, 0.13, 0.55), Color("26405f"))
	box(st, Vector3(0, -2.2, -0.2), Vector3(2.1, 0.95, 0.09), Color("26405f"))
	return st.commit()


func tick(dt: float, eye: Vector3) -> void:
	for l in lifts:
		l.run = move_toward(l.run, 0.0 if l.still else 1.0, dt * 0.45)
		l.gone += l.pace * l.run * dt
		var ab := l.top - l.bottom
		var off := eye.distance_to(l.bottom + ab * clampf((eye - l.bottom).dot(ab) / ab.length_squared(), 0.0, 1.0))
		# from far off nobody makes out the people on it
		var peopled := off < 330.0
		if off > 700.0 and not l.peopled:
			continue                         # nobody sees those step
		l.peopled = peopled
		var gone := l.gone
		var gap := l.gap()
		for mat in l.moving:
			var parts: int = mat.get_meta("parts")
			var now: bool = posmod(int(gone / gap), parts) == mat.get_meta("part") and (peopled and not l.empty or parts == 1)
			var nodes: Array = mat.get_meta("nodes")
			if nodes[0].visible != now:
				for node: Node3D in nodes:
					node.visible = now
			if now:
				mat.set_shader_parameter("along", fposmod(gone, gap))
				mat.set_shader_parameter("without", without)


## A drag lift's bar with nobody on it, pulled up under its reel, hanging from (0, 0, 0).
static func _bar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -0.02, 0), Vector3(0.14, 0.20, 0.34), Color("aeb8c0"))        # its grip on the cable
	box(st, Vector3(0, -0.32, 0), Vector3(0.20, 0.44, 0.34), Color("2f363d"))
	box(st, Vector3(0, -1.35, 0), Vector3(0.05, 1.7, 0.05), Color("949ea6"))
	box(st, Vector3(0, -2.2, 0), Vector3(1.1, 0.08, 0.08), Color("c8402f"))
	return st.commit()


## One with somebody on it: the shader (GOING, `towed`) pulls its rope out down to them.
static func tow_bar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0, 1))
	box(st, Vector3(0, -0.02, 0), Vector3(0.14, 0.20, 0.34), Color.WHITE)
	st.set_uv(Vector2(0, 0))
	box(st, Vector3(0, -0.32, 0), Vector3(0.20, 0.44, 0.34), Color.WHITE)
	for part: Array in [[0.05, 0.66, 0.012, 0.0], [0.64, 1.0, 0.024, 1.0]]:      # the rope, and the pole at its end
		for i in 4:
			var u: Vector3 = Vector3(1, 0, 0).rotated(Vector3.UP, i * PI * 0.5 + PI * 0.25) * part[2] * 1.4
			var v: Vector3 = Vector3(1, 0, 0).rotated(Vector3.UP, i * PI * 0.5 + PI * 0.75) * part[2] * 1.4
			st.set_normal((u + v).normalized())
			for c: Array in [[u, 0], [v, 0], [v, 1], [u, 0], [v, 1], [u, 1]]:
				st.set_uv(Vector2(part[c[1]], part[3]))
				st.add_vertex(c[0])
	st.set_uv(Vector2(1, 2))
	box(st, Vector3.ZERO, Vector3(1.1, 0.08, 0.08), Color.WHITE)
	return st.commit()


## Where somebody stands who holds the bar at `d` on the cable, `side` of its pole (+ right).
func on_tow(l: Lift, d: float, side: float) -> Vector3:
	var p := l.at(maxf(d - TOW, 0.0)) + l.across * (l.wide() + side)
	return mountain.on(p.x, p.z)


## Where the chairs pick people up.
func foot(l: Lift) -> Vector3:
	var p := l.at(LOAD - (TOW if l.drag else 0.0)) + l.across * l.wide()
	return mountain.on(p.x, p.z)


## How far from where `l` picks people up. At any speed: there is no brake, so there is no riding in too fast.
func off_foot(l: Lift, p: Vector3) -> float:
	var f := foot(l)
	return Vector2(p.x - f.x, p.z - f.z).length()


## A few at the top of every lift, getting ready. Those who wait at the bottom: `Queues`.
func _queues() -> void:
	var at := []
	for l in lifts:
		var way := (l.top - l.bottom) * Vector3(1, 0, 1)
		way = way.normalized()
		for i in 3:
			var p := l.top - l.across * (5.0 + 1.6 * i) + way * (6.0 + 1.4 * sin(i * 5.0))
			at.append([mountain.on(p.x, p.z), l.across.rotated(Vector3.UP, i * 2.0), i])
	add_child(Crowd.standing(at))

# --- the hamlet, and the frozen falls

## Chalets on both sides of one run; and those it goes over: dug into the hill, snow from the slope onto the roof, a
## drop at its lower edge.
func _hamlet() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var woods := [Color("7a4a2b"), Color("8d5a35"), Color("5f3b26"), Color("9a6a42")]
	var i := 0
	var here := Vector2.INF
	for c: Array in mountain.info.chalets:        # a mesh for every few of them, so that only those in sight are drawn
		if here != Vector2.INF and here.distance_to(Vector2(c[0], c[1])) > 130.0:
			_houses(st)
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			here = Vector2.INF
		if here == Vector2.INF:
			here = Vector2(c[0], c[1])
		var at := mountain.on(c[0], c[1])
		var t := Transform3D(Basis(Vector3.UP, -c[2] + PI), at - Vector3(0, 1.4, 0))
		house(st, t, Vector3(7.4, 5.4, 8.6) * c[3], woods[i % 4], Color("d9d2c6"))
		mountain.block(c[0], c[1], 1000.0 + 3.6 * c[3])
		i += 1
	_houses(st)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	here = Vector2.INF
	for l: Array in mountain.info.roofs:
		if here != Vector2.INF and here.distance_to(Vector2(l[0], l[1])) > 200.0:
			_houses(st)
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			here = Vector2.INF
		if here == Vector2.INF:
			here = Vector2(l[0], l[1])
		var way := Vector2(l[2], l[3])
		var lip := mountain.on(l[0], l[1])
		var low := mountain.height(l[0] + way.x * 5.0, l[1] + way.y * 5.0)
		var t := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), lip - Vector3(0, 0.3, 0))
		var tall := maxf(lip.y - low, 2.0) + 0.8
		# -z is down the hill: the front wall under the edge, its beam, a door and two lit windows
		box(st, Vector3(0, -0.4 - tall * 0.5, -0.5), Vector3(l[4] * 2.0, tall, 1.6), woods[1], t)
		box(st, Vector3(0, -0.17, -1.0), Vector3(l[4] * 2.0 + 0.9, 0.24, 1.5), woods[2], t)
		box(st, Vector3(0, -1.4, -1.33), Vector3(1.0, 1.9, 0.08), woods[2], t)
		for s: float in [-1.0, 1.0]:
			box(st, Vector3(s * l[4] * 0.55, -1.15, -1.33), Vector3(1.3, 0.95, 0.08), Color("ffd58a"), t)
			box(st, Vector3(s * l[4] * 0.55, -1.15, -1.36), Vector3(0.08, 0.95, 0.08), woods[2], t)
			box(st, Vector3(s * (l[4] - 0.2), -0.4 - tall * 0.5, -1.35), Vector3(0.3, tall, 0.2), woods[2], t)
			# its side walls come out of the hill, a board along the top of each
			var edge: Array[Vector3] = []
			var foot_: Array[Vector3] = []
			for k in 7:
				var c: Vector2 = Vector2(l[0], l[1]) - way * k * 2.0
				var in_: Vector2 = c + way.orthogonal() * s * (l[4] - 0.6)
				var out_: Vector2 = c + way.orthogonal() * s * (l[4] + 2.8)
				var on_: Vector2 = c + way.orthogonal() * s * (l[4] + 0.35)
				edge.append(Vector3(on_.x, mountain.height(in_.x, in_.y) + 0.14, on_.y))
				foot_.append(Vector3(on_.x, minf(mountain.height(out_.x, out_.y) - 0.3, edge[-1].y - 0.2), on_.y))
			for k in 6:
				quad(st, edge[k], edge[k + 1], foot_[k + 1], foot_[k], woods[1])
				quad(st, foot_[k], foot_[k + 1], edge[k + 1], edge[k], woods[1])
				Crowd._bone(st, edge[k], edge[k + 1], 0.16, 0.16, woods[2])
		# the chimney, beside the way over the roof
		var at := t * Vector3(l[4] + 1.0, 0, 4.0)
		box(st, Vector3(l[4] + 1.0, 0.4, 4.0), Vector3(1.0, 4.4, 1.0), Color("b9aca0"), t)
		box(st, Vector3(l[4] + 1.0, 2.7, 4.0), Vector3(1.3, 0.3, 1.3), Color(0.94, 0.96, 1.0), t)
		mountain.block(at.x, at.z, 1000.6)
	_houses(st)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ice(st)
	_houses(st)


func _houses(st: SurfaceTool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _painted()
	mi.add_to_group("built")
	add_child(mi)


## Icicles under the edge of every fall of the stream, longer in the middle.
func _ice(st: SurfaceTool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for l: Array in mountain.info.falls:
		var way := Vector2(l[2], l[3])
		var side := way.orthogonal()
		var n := int(l[4] * 2.6)
		for k in n:
			var x := (float(k) + rng.randf()) / n * 2.0 - 1.0
			var p: Vector2 = Vector2(l[0], l[1]) + side * x * l[4] * 0.8 + way * rng.randf_range(1.0, 1.5)
			var top: float = mountain.on(l[0] + side.x * x * l[4] * 0.8, l[1] + side.y * x * l[4] * 0.8).y - 0.12
			var foot := mountain.height(p.x + way.x, p.y + way.y)
			var long := minf(rng.randf_range(0.5, 1.0) * (1.0 - 0.5 * absf(x)) * 2.4, top - foot + 0.3)
			if long < 0.3:
				continue
			var a := Vector3(p.x, top, p.y)
			var r := rng.randf_range(0.10, 0.24)
			var c := Color(0.62, 0.82, 0.95).lerp(Color(0.85, 0.95, 1.0), rng.randf())
			for q in 3:
				var u := Vector3(cos(q * 2.1), 0, sin(q * 2.1)) * r
				var v := Vector3(cos(q * 2.1 + 2.1), 0, sin(q * 2.1 + 2.1)) * r
				_tri(st, a + v, a + u, a - Vector3(0, long, 0), c)
				_tri(st, a + u, a + v, a - Vector3(0, long, 0), c)


# --- on the runs

## A blue line across every roller and jump, where the snow falls away: seen in time to lift the thumb.
func _lips() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l: Array in mountain.info.lips:
		var mid := Vector2(l[0], l[1])
		var on := Vector2(l[2], l[3])
		var side := on.orthogonal()
		var row: Array[Vector3] = []
		for k in 13:
			for c: float in [-0.13, 0.13]:
				var q: Vector2 = mid + side * (k / 6.0 - 1.0) * l[4] + on * c
				row.append(mountain.on(q.x, q.y) + Vector3(0, 0.05, 0))
		for k in 12:
			var p: Array[Vector3] = [row[k * 2], row[k * 2 + 2], row[k * 2 + 3], row[k * 2 + 1]]
			quad(st, p[0], p[1], p[2], p[3], Color("7d9fd8"))
			quad(st, p[3], p[2], p[1], p[0], Color("7d9fd8"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _painted()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# and a pennant on each side, to see from far up the run where there is something to fly off
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Crowd._bone(st, Vector3(0, -0.3, 0), Vector3(0, 2.1, 0), 0.05, 0.035, Color("f1efe8"))
	_tri(st, Vector3(0, 2.1, 0), Vector3(0.95, 1.72, 0.1), Vector3(0, 1.3, 0), Color("f07a1f"))
	_tri(st, Vector3(0, 2.1, 0), Vector3(0, 1.3, 0), Vector3(0.95, 1.72, 0.1), Color("f07a1f"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = mountain.info.lips.size() * 2
	for i in mm.instance_count:
		var l: Array = mountain.info.lips[i / 2]
		var way := Vector2(l[2], l[3])
		var p: Vector2 = Vector2(l[0], l[1]) + way.orthogonal() * (l[4] + 0.6) * (1.0 if i % 2 == 0 else -1.0)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y) + (0.0 if i % 2 == 0 else PI)), mountain.on(p.x, p.y)))
	var fi := MultiMeshInstance3D.new()
	fi.multimesh = mm
	var m := _painted()
	m.emission_enabled = true
	m.emission = Color("f07a1f")
	m.emission_energy_multiplier = 0.25
	fi.material_override = m
	add_child(fi)


## The village and Les Praz: houses along their streets, which `village.py` finds. A mesh for every few of them, so that only those
## in sight are drawn.
func _village() -> void:
	var woods := [Color("7a4a2b"), Color("8d5a35"), Color("5f3b26"), Color("9a6a42")]
	var walls := [Color("e9e2d4"), Color("ddd0ba"), Color("d9d5cc"), Color("e6d3b1")]
	var blocks := {}
	for q: Array in mountain.info.get("houses", []):
		blocks.get_or_add(Vector2i((Vector2(q[0], q[1]) / 90.0).floor()), []).append(q)
	var i := 0
	for at: Vector2i in blocks:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: Array in blocks[at]:
			i += 1
			var t := Transform3D(Basis(Vector3.UP, q[2]), mountain.on(q[0], q[1]) - Vector3(0, 0.9, 0))
			if q[6] == 2:
				_church(st, t)
			else:
				house(st, t, Vector3(q[3], q[4] + 0.6, q[5]), woods[(i * 7) % 4], walls[(i * 5 + i / 4) % 4])
		_houses(st)


static func _church(st: SurfaceTool, t: Transform3D) -> void:
	house(st, t * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.0)), Vector3(9, 7, 17), Color("ddd5c6"), Color("ddd5c6"))
	var b := t * Transform3D(Basis.IDENTITY, Vector3(0, 0, 8.5))
	box(st, Vector3(0, 8.0, 0), Vector3(4.6, 18.0, 4.6), Color("ddd5c6"), b)
	for k in 4:
		var q := [Vector3(-2.9, 17, -2.9), Vector3(2.9, 17, -2.9), Vector3(2.9, 17, 2.9), Vector3(-2.9, 17, 2.9)]
		_tri(st, b * q[k], b * Vector3(0, 30, 0), b * q[(k + 1) % 4], Color("4a5a66"))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal((c - a).cross(b - a).normalized())
	for v in [a, b, c]:
		st.add_vertex(v)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


static func box(st: SurfaceTool, at: Vector3, size: Vector3, color: Color, t := Transform3D.IDENTITY) -> void:
	var h := size * 0.5
	var p := []
	for i in 8:
		p.append(t * (at + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)))
	for f in [[0, 2, 3, 1], [5, 7, 6, 4], [4, 6, 2, 0], [1, 3, 7, 5], [2, 6, 7, 3], [4, 0, 1, 5]]:
		quad(st, p[f[3]], p[f[2]], p[f[1]], p[f[0]], color)


## A chalet: stone below, wood above, a wide roof under thick snow, a balcony and lit windows.
static func house(st: SurfaceTool, t: Transform3D, s: Vector3, wood: Color, stone: Color) -> void:
	var w := s.x * 0.5
	var d := s.z * 0.5
	var base := s.y * 0.42
	box(st, Vector3(0, base * 0.5 - 1.2, 0), Vector3(s.x, base + 2.4, s.z), stone, t)      # its foot well in the ground, on a slope too
	box(st, Vector3(0, (base + s.y) * 0.5, 0), Vector3(s.x + 0.3, s.y - base, s.z + 0.3), wood, t)
	var ridge := s.y + s.x * 0.30
	for z: float in [-1.0, 1.0]:                                # gables
		var a := t * Vector3(-w - 0.15, s.y, z * (d + 0.15))
		var b := t * Vector3(0, ridge, z * (d + 0.15))
		var c := t * Vector3(w + 0.15, s.y, z * (d + 0.15))
		if z > 0.0:
			_tri(st, a, b, c, wood.darkened(0.1))
		else:
			_tri(st, c, b, a, wood.darkened(0.1))
	for x: float in [-1.0, 1.0]:                                # roof: dark boards, half a metre of snow
		var slope := (ridge - s.y) / (w + 0.15)
		var eave := Vector3(x * (w + 1.3), s.y - 1.15 * slope, 0)
		for k in 2:
			var up := Vector3(0, 0.12 + 0.55 * k, 0)
			var z := d + 1.3 - 0.15 * k
			var e := eave * Vector3(1.0 - 0.02 * k, 1, 1) + up
			var r := Vector3(0, ridge, 0) + up
			var color := Color("3d2c22") if k == 0 else Color(0.94, 0.96, 1.0)
			var q := [Vector3(e.x, e.y, -z), Vector3(r.x, r.y, -z), Vector3(r.x, r.y, z), Vector3(e.x, e.y, z)]
			var under := Vector3(0, -0.5 if k == 1 else -0.2, 0)
			if x > 0.0:
				q.reverse()
			quad(st, t * q[0], t * q[1], t * q[2], t * q[3], color)
			quad(st, t * (q[3] + under), t * (q[2] + under), t * (q[1] + under), t * (q[0] + under), color.darkened(0.3))
			var out: Array = [q[0], q[3]] if x < 0.0 else [q[3], q[0]]
			for edge in [[Vector3(e.x, e.y, -z), Vector3(e.x, e.y, z)], [Vector3(e.x, e.y, z), Vector3(r.x, r.y, z)], [Vector3(r.x, r.y, -z), Vector3(e.x, e.y, -z)]]:
				var a: Vector3 = edge[0]
				var b: Vector3 = edge[1]
				if x < 0.0:
					quad(st, t * a, t * b, t * (b + under), t * (a + under), color.darkened(0.12))
				else:
					quad(st, t * b, t * a, t * (a + under), t * (b + under), color.darkened(0.12))
			out.clear()
	var floors := maxi(1, int((s.y - base) / 2.7))              # each with its balcony and its windows
	var rows := maxi(1, int(s.x / 4.6))
	var high := (s.y - base) / floors
	for z: float in [-1.0, 1.0]:
		for f in floors:
			var y := base + f * high
			box(st, Vector3(0, y + 0.1, z * (d + 0.7)), Vector3(s.x * 0.9, 0.14, 1.1), wood.darkened(0.25), t)
			box(st, Vector3(0, y + 1.0, z * (d + 1.2)), Vector3(s.x * 0.9, 0.12, 0.08), wood.darkened(0.25), t)
			for k in rows + 1:
				box(st, Vector3((float(k) / rows - 0.5) * 0.56 * s.x * (1.0 if rows < 3 else 1.3), y + high * 0.55, z * (d + 0.17)), Vector3(1.1, 1.3, 0.08), Color(1.0, 0.80, 0.48), t)

