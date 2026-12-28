class_name Resort
extends Node3D
## What people built on the mountain: the lifts, the village, and the lips of the jumps.

const PACE := 5.0                     # the cable (m/s)
const GAP := 26.0                     # between two chairs
const TOW := 2.2                       # a drag lift's rider trails this far behind their bar
const BOARD := 13.0                   # ride this close to where the chairs pick people up to get on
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
	var gone := 0.0                   # m the cable has run
	var pace := PACE                  # and how fast it goes: `Roam` slows it to get on and off
	var peopled := true
	var moving: Array[ShaderMaterial] = []      # its chairs and people: the shader takes them along

	var shadows: Array[MultiMeshInstance3D] = []

	func wide() -> float:             # half the way between the two cables
		return 1.7 if drag else 2.6

	func gap() -> float:
		return 15.0 if drag else GAP

	func way() -> Vector3:
		return Vector3(top.x - bottom.x, 0, top.z - bottom.z).normalized()

	## Who sits on the chair (or holds the bar) that is `n` gaps ahead of the cable's mark: which of Crowd's, or -1.
	func taken(n: int) -> int:
		var k := posmod(n, 6 if drag else 9)
		return (k - 1) / 2 if k % 2 == 1 and k < 8 else -1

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
	cast.code = (CAST % (CUT * 0.4)).replace("LIGHT_SUMS", Scenery.SUMS)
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
	_station(l.bottom, l.across, true, l.drag, l.name)
	_station(l.top, l.across, false, l.drag, l.name)
	var up := func(d: float) -> Vector3: return l.at(d) + l.across * l.wide()
	var back := func(d: float) -> Vector3: return l.at(l.length - d) - l.across * l.wide()
	var gap := l.gap()
	if l.drag:
		var snow := func(d: float) -> Vector3:
			var p: Vector3 = up.call(maxf(d - TOW, 0.0))
			return mountain.on(p.x, p.z)
		_going(l, _bar(false), back, 0.0, gap, 1)
		for k in 3:                                  # one in six goes up empty
			_going(l, _bar(true), up, k * 2.0 * gap, gap, 6)
			_going(l, _bar(true), up, (k * 2.0 + 1.0) * gap, gap, 6)
		for k in 3:
			_going(l, Crowd.person(k, true), snow, (k * 2.0 + 1.0) * gap, gap, 6)
	else:
		_going(l, chair, up, 0.0, gap, 1, true)
		_going(l, chair, back, 0.0, gap, 1, true)
		for k in 4:                                  # and people on some of the chairs
			_going(l, Crowd.seated(k), up, (k * 2.0 + 1.0) * gap, gap, 9)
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
		for x: float in [1.3, 2.6, 3.9]:
			box(st, Vector3(x, 0.1, on * -7.8), Vector3(0.20, 1.9, 0.8), SILVER)
			box(st, Vector3(x, 1.09, on * -7.8), Vector3(0.22, 0.08, 0.82), SKIRT)
			box(st, Vector3(x + 0.42, 0.7, on * -8.0), Vector3(0.65, 0.05, 0.05), Color("c8402f"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = gloss
	mi.transform = Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), p)
	mi.add_to_group("built")
	add_child(mi)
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

const GOING := """
shader_type spatial;
render_mode cull_disabled;
uniform float along;           // m gone since the last gap
uniform float gap;
uniform vec3 without;          // the chair the rider is on: `Roam` draws that one
void vertex() {
	// custom: how far to the place one gap on, and how much the way there bends up at its middle
	float k = along / gap;
	vec3 go = INSTANCE_CUSTOM.xyz * k + vec3(0.0, INSTANCE_CUSTOM.w * (1.0 - abs(2.0 * k - 1.0)), 0.0);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * go;
	if (distance(MODEL_MATRIX[3].xyz + go, without) < 4.0) VERTEX = vec3(0.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	EMISSION = COLOR.rgb * vec3(0.05, 0.055, 0.07);
}
"""
static var _going_shader: Shader


## Things that go along `path` (m -> place) for ever, `step` gaps apart. Their places are given once, for `step`
## times as many as are seen, and the shader moves each on to the next: nothing is sent to the graphics card but the time.
func _going(l: Lift, mesh: Mesh, path: Callable, from: float, gap: float, step: int, shadow := false) -> void:
	if _going_shader == null:
		_going_shader = Shader.new()
		_going_shader.code = GOING
	for part in step:                    # one gap further each time a gap has gone by
		var places := []
		var d := fposmod(from + part * gap, step * gap)
		while d + gap < l.length:
			places.append(d)
			d += step * gap
		if places.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true                 # without it the meshes' own colours come out black
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = places.size()
		for i in places.size():
			var a: Vector3 = path.call(places[i])
			var b: Vector3 = path.call(places[i] + gap)
			var m: Vector3 = path.call(places[i] + gap * 0.5)
			var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), a))
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(b.x - a.x, b.y - a.y, b.z - a.z, m.y - (a.y + b.y) * 0.5))
		var mat := ShaderMaterial.new()
		mat.shader = _going_shader
		mat.set_shader_parameter("gap", gap)
		mat.set_meta("part", part)
		mat.set_meta("parts", step)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.custom_aabb = AABB(l.bottom, Vector3.ZERO).expand(l.top).grow(60.0)
		mi.visible = part == 0
		add_child(mi)
		mat.set_meta("node", mi)
		if shadow:
			_shadows(l, mesh, mi)
		l.moving.append(mat)


## The chairs' shadows on the snow (Guillaume, 2026-12-28: "it's a bit weird without it"), without the sun casting any: a
## flat cut-out of a chair as the sun sees it goes along with each one, laid on the snow where the sun's ray through the
## chair comes down. The shader finds that place and darkens what is there. Only for lifts close by.
const CAST := """
shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float along;
uniform float gap;
uniform highp sampler2D hmap : filter_nearest, repeat_disable;
uniform sampler2D sun_map : filter_linear, repeat_disable;
uniform highp vec2 m_origin;
uniform vec2 m_size;
uniform float m_low;
uniform vec3 to_sun;
uniform sampler2D cut_out : filter_linear_mipmap, repeat_disable;
uniform vec3 flat_x;             // the cut-out's own plane: sideways, and up, both square to the sun
uniform vec3 flat_y;
uniform vec3 sun_light;
uniform vec3 shade_light;
varying float much;
LIGHT_SUMS
highp float mh(ivec2 i) {
	vec3 b = texelFetch(hmap, clamp(i, ivec2(0), ivec2(m_size) - 1), 0).rgb * 255.0;
	return dot(floor(b + 0.5), vec3(0.00390625, 1.0, 256.0));
}
highp float snow(highp vec2 p) {                 // as in Snow: a quadratic spline over its 2 m cells
	highp vec2 f = clamp((p - m_origin) * 0.5, vec2(1.0), m_size - 2.51);
	ivec2 i = ivec2(f + 0.5);
	f -= vec2(i);
	highp vec2 a = 0.5 * (0.5 - f) * (0.5 - f);
	highp vec2 c = 0.5 * (0.5 + f) * (0.5 + f);
	highp vec2 b = 1.0 - a - c;
	highp float y0 = mh(i + ivec2(-1, -1)) * a.x + mh(i + ivec2(0, -1)) * b.x + mh(i + ivec2(1, -1)) * c.x;
	highp float y1 = mh(i + ivec2(-1, 0)) * a.x + mh(i) * b.x + mh(i + ivec2(1, 0)) * c.x;
	highp float y2 = mh(i + ivec2(-1, 1)) * a.x + mh(i + ivec2(0, 1)) * b.x + mh(i + ivec2(1, 1)) * c.x;
	return m_low + y0 * a.y + y1 * b.y + y2 * c.y;
}
void vertex() {
	float k = along / gap;
	highp vec3 at = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * k + vec3(0.0, INSTANCE_CUSTOM.w * (1.0 - abs(2.0 * k - 1.0)), 0.0);
	float off = distance(at, CAMERA_POSITION_WORLD);
	much = 0.0;
	highp vec3 w = vec3(0.0, -9000.0, 0.0);
	if (off < 150.0) {
		// down the sun's ray, first in long steps, then between the last two
		highp vec3 p = at - vec3(0.0, 2.2, 0.0);
		float far = 0.0;
		float step_ = 3.0;
		float over = p.y - snow(p.xz);
		for (int i = 0; i < 16; i++) {
			highp vec3 q = p - to_sun * (far + step_);
			float now = q.y - m_low - mh(ivec2((q.xz - m_origin) * 0.5 + 0.5));
			if (now <= 0.0) {
				far += step_ * clamp(over / max(over - now, 0.01), 0.0, 1.0);
				break;
			}
			over = now;
			far += step_;
		}
		highp vec3 mid = p - to_sun * far;
		mid.y = snow(mid.xz);
		vec3 n = normalize(vec3(mid.y - snow(mid.xz + vec2(1.0, 0.0)), 1.0, mid.y - snow(mid.xz + vec2(0.0, 1.0))));
		highp vec3 v = at + flat_x * VERTEX.x + flat_y * (VERTEX.z - %.2f);
		w = v - to_sun * (dot(v - mid, n) / max(dot(to_sun, n), 0.12));
		w.y = snow(w.xz) + 0.07;
		w += normalize(CAMERA_POSITION_WORLD - w) * 0.25;       // clear of the snow's fine shape
		vec2 uv = ((mid.xz - m_origin) * 0.5 + 0.5) / m_size;
		much = textureLod(sun_map, uv, 0.0).r * smoothstep(150.0, 110.0, off) * smoothstep(0.12, 0.3, dot(to_sun, n)) * step(far, 47.0);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	// what is left of the light on snow without the sun
	vec3 low = to_screen(shade_light * 0.62);
	vec3 rest = low / min(low + to_screen(sun_light * 0.42), vec3(1.0));
	ALBEDO = mix(vec3(1.0), rest, much * 0.9 * texture(cut_out, UV).r);
}
"""
var cast := Shader.new()
var casts: Array[ShaderMaterial] = []


## A chair going `way` as the sun sees it, its edges softened: how dark, over a square CUT m wide.
const CUT := 4.8
func _cut_out(chair: Mesh, way: Vector3) -> ImageTexture:
	var s := Scenery.SUN.normalized()
	var x := Vector3.UP.cross(s).normalized()
	var y := s.cross(x)
	var turn := Basis(Vector3.UP.cross(way), Vector3.UP, way)
	const N := 96
	var im := Image.create_empty(N, N, false, Image.FORMAT_R8)
	var f := chair.get_faces()
	for i in range(0, f.size(), 3):
		var p: Array[Vector2] = []
		for k in 3:
			var v: Vector3 = turn * f[i + k]
			p.append((Vector2(v.dot(x), v.dot(y)) / CUT + Vector2(0.5, 0.9)) * N)
		var lo := p[0].min(p[1]).min(p[2]).floor()
		var hi := p[0].max(p[1]).max(p[2]).ceil()
		for b in range(maxi(int(lo.y), 2), mini(int(hi.y) + 1, N - 2)):
			for a in range(maxi(int(lo.x), 2), mini(int(hi.x) + 1, N - 2)):
				if Geometry2D.point_is_inside_triangle(Vector2(a + 0.5, b + 0.5), p[0], p[1], p[2]):
					im.set_pixel(a, b, Color.WHITE)
	im.resize(N / 2, N / 2, Image.INTERPOLATE_BILINEAR)
	im.resize(N, N, Image.INTERPOLATE_CUBIC)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## Lays one under every chair of `l`: `from` is what draws the chairs themselves.
func _shadows(l: Lift, chair: Mesh, from: MultiMeshInstance3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var sheet := PlaneMesh.new()             # folded a little, to follow the snow
	sheet.size = Vector2.ONE * CUT
	sheet.subdivide_width = 3
	sheet.subdivide_depth = 4
	mm.mesh = sheet
	mm.instance_count = from.multimesh.instance_count
	for i in mm.instance_count:
		mm.set_instance_transform(i, from.multimesh.get_instance_transform(i))
		mm.set_instance_custom_data(i, from.multimesh.get_instance_custom_data(i))
	var mat := ShaderMaterial.new()
	mat.shader = cast
	mat.set_shader_parameter("gap", l.gap())
	mat.set_shader_parameter("cut_out", _cut_out(chair, from.multimesh.get_instance_transform(0).basis.z))
	var s := Scenery.SUN.normalized()
	var x := Vector3.UP.cross(s).normalized()
	mat.set_shader_parameter("flat_x", x)
	mat.set_shader_parameter("flat_y", s.cross(x))
	casts.append(mat)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = from.custom_aabb.grow(40.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	l.shadows.append(mi)


func tick(dt: float, eye: Vector3) -> void:
	for l in lifts:
		l.gone += l.pace * dt
		var ab := l.top - l.bottom
		var off := eye.distance_to(l.bottom + ab * clampf((eye - l.bottom).dot(ab) / ab.length_squared(), 0.0, 1.0))
		# from far off nobody makes out the people on it
		var peopled := off < 330.0
		for s in l.shadows:
			s.visible = off < 150.0
			if s.visible:
				(s.material_override as ShaderMaterial).set_shader_parameter("along", fposmod(l.gone, l.gap()))
		if off > 700.0 and not l.peopled:
			continue                         # nobody sees those step
		l.peopled = peopled
		var gone := l.gone
		var gap := l.gap()
		for mat in l.moving:
			var parts: int = mat.get_meta("parts")
			var now: bool = posmod(int(gone / gap), parts) == mat.get_meta("part") and (peopled or parts == 1)
			var node: Node3D = mat.get_meta("node")
			if node.visible != now:
				node.visible = now
			if now:
				mat.set_shader_parameter("along", fposmod(gone, gap))
				mat.set_shader_parameter("without", without)


## A drag lift's bar on its spring, hanging from (0, 0, 0); `pulled` it reaches down and back to somebody.
static func _bar(pulled: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -0.25, 0), Vector3(0.16, 0.5, 0.16), Color("2f363d"))
	var foot := Vector3(0, -4.6, -2.3) if pulled else Vector3(0, -2.2, -0.2)
	var rope := foot - Vector3(0, -0.4, 0)
	var t := Transform3D(Basis(Quaternion(Vector3.DOWN, rope.normalized())), rope * 0.5 + Vector3(0, -0.4, 0))
	box(st, Vector3.ZERO, Vector3(0.05, rope.length(), 0.05), Color("20262c"), t)
	box(st, foot, Vector3(0.9, 0.09, 0.09), Color("c8402f"))
	return st.commit()


## Where the chairs pick people up.
func foot(l: Lift) -> Vector3:
	var p := l.at(LOAD - (TOW if l.drag else 0.0)) + l.across * l.wide()
	return mountain.on(p.x, p.z)


## The lift the rider has come to. At any speed: there is no brake, so there is no riding in too fast.
func at_foot(p: Vector3) -> Lift:
	for l in lifts:
		var f := foot(l)
		if Vector2(p.x - f.x, p.z - f.z).length() < BOARD:
			return l
	return null


## People waiting at the bottom of every lift, and a few at the top getting ready.
func _queues() -> void:
	var at := []
	for l in lifts:
		var way := (l.top - l.bottom) * Vector3(1, 0, 1)
		way = way.normalized()
		for i in 9:
			var p := l.bottom - way * (7.0 + 1.5 * i) + l.across * (l.wide() + 2.6 + 0.8 * sin(i * 2.4))
			at.append([mountain.on(p.x, p.z), way, i + 3])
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
	for c: Array in mountain.info.chalets:
		var at := mountain.on(c[0], c[1])
		var t := Transform3D(Basis(Vector3.UP, -c[2] + PI), at - Vector3(0, 1.4, 0))
		house(st, t, Vector3(7.4, 5.4, 8.6) * c[3], woods[i % 4], Color("d9d2c6"))
		mountain.block(c[0], c[1], 1000.0 + 3.6 * c[3])
		i += 1
	for l: Array in mountain.info.roofs:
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
	_ice(st)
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
		for k in 12:
			var p: Array[Vector3] = []
			for c: Vector2 in [Vector2(k, -1), Vector2(k + 1, -1), Vector2(k + 1, 1), Vector2(k, 1)]:
				var q: Vector2 = mid + side * (c.x / 6.0 - 1.0) * l[4] + on * c.y * 0.13
				p.append(mountain.on(q.x, q.y) + Vector3(0, 0.05, 0))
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


# --- the village

func _village() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var v: Array = mountain.info.village
	var mid := Vector2(v[0], v[1])
	var taken: Array[Vector2] = []
	var woods := [Color("7a4a2b"), Color("8d5a35"), Color("5f3b26"), Color("9a6a42")]
	for i in 900:
		var a := rng.randf_range(0.0, TAU)
		var p: Vector2 = mid + Vector2(cos(a) * 1.75, sin(a)) * v[2] * sqrt(rng.randf()) + Vector2(0, -25)
		var clear := absf(p.x - mid.x) > 26.0                       # the street up to the lifts
		clear = clear and p.y < -1722.0 and mountain.ground(p.x, p.y).b < 0.1
		for l in lifts:
			clear = clear and Vector2(l.bottom.x, l.bottom.z).distance_to(p) > 34.0
		for q in taken:
			clear = clear and q.distance_to(p) > 21.0
		if not clear or taken.size() >= 44:
			continue
		taken.append(p)
		var big := rng.randf_range(0.85, 1.35)
		var turn := snappedf(rng.randf_range(-0.6, 0.6), 0.15) + (PI if rng.randf() < 0.5 else 0.0)
		var at := mountain.on(p.x, p.y) - Vector3(0, 1.2, 0)
		house(st, Transform3D(Basis(Vector3.UP, turn), at), Vector3(8.5, 5.6, 10.0) * big, woods[i % 4], Color("e9e2d4"))
	# the church at the end of the street
	var c := mountain.on(mid.x + 4.0, mid.y - 95.0) - Vector3(0, 1.0, 0)
	house(st, Transform3D(Basis.IDENTITY, c), Vector3(9, 7, 17), Color("ddd5c6"), Color("ddd5c6"))
	var b := Transform3D(Basis.IDENTITY, c + Vector3(0, 0, 10.5))
	box(st, b * Vector3(0, 8.0, 0), Vector3(4.6, 18.0, 4.6), Color("ddd5c6"))
	for k in 4:
		var q := [Vector3(-2.9, 17, -2.9), Vector3(2.9, 17, -2.9), Vector3(2.9, 17, 2.9), Vector3(-2.9, 17, 2.9)]
		_tri(st, b * q[k], b * Vector3(0, 30, 0), b * q[(k + 1) % 4], Color("4a5a66"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _painted()
	mi.add_to_group("built")
	add_child(mi)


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
	box(st, Vector3(0, base * 0.5, 0), Vector3(s.x, base, s.z), stone, t)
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
	for z: float in [-1.0, 1.0]:
		box(st, Vector3(0, base + 0.1, z * (d + 0.7)), Vector3(s.x * 0.9, 0.14, 1.1), wood.darkened(0.25), t)
		box(st, Vector3(0, base + 1.0, z * (d + 1.2)), Vector3(s.x * 0.9, 0.12, 0.08), wood.darkened(0.25), t)
		for x: float in [-0.28, 0.0, 0.28]:
			box(st, Vector3(x * s.x, base + (s.y - base) * 0.55, z * (d + 0.17)), Vector3(1.1, 1.3, 0.08), Color(1.0, 0.80, 0.48), t)
