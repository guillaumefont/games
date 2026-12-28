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
	var shaded := true
	var peopled := true
	var moving: Array[ShaderMaterial] = []      # its chairs and people: the shader takes them along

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
	var heads := [l.bottom + Vector3(0, head, 0)]
	var last := 0
	while last < n:
		var next := n
		var best := -INF
		var there := Vector3.ZERO
		for more: float in [0.0, 4.0, 8.0]:            # taller and further before one that stands in the way
			for i in range(mini(last + most + int(more), n), last, -1):
				var p := l.bottom + flat * float(i) / n
				var b := mountain.on(p.x, p.z) + Vector3(0, head + (0.0 if l.drag else 0.2) if i == n else high + more, 0)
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
	l.towers = heads.slice(1, -1)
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
	_station(l.bottom, l.across, true, l.drag, l.at(9.0).y - l.line[0].y)
	_station(l.top, l.across, false, l.drag)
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
		_going(l, chair, up, 0.0, gap, 1)
		_going(l, chair, back, 0.0, gap, 1)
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


## A four-seat chair hanging from (0, 0, 0), looking along +z.
static func _chair() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("4a545f")
	box(st, Vector3(0, -1.35, 0.0), Vector3(0.09, 2.7, 0.09), steel)
	box(st, Vector3(0, -1.55, -0.15), Vector3(2.1, 0.08, 0.08), steel)
	for x: float in [-1.05, 1.05]:
		box(st, Vector3(x, -2.15, -0.12), Vector3(0.07, 1.2, 0.07), steel)
	box(st, Vector3(0, -2.72, 0.12), Vector3(2.1, 0.12, 0.55), Color("c8402f"))
	box(st, Vector3(0, -2.35, -0.18), Vector3(2.1, 0.62, 0.10), Color("c8402f"))
	return st.commit()


## The wheel at either end of a lift, under a roof big enough to hide whoever gets on or off beneath it: from high
## behind, where the camera is, nobody sees how they do it. `up` is how much higher the cable is 9 m along.
func _station(p: Vector3, across: Vector3, low: bool, small := false, up := 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var on := -1.0 if low else 1.0             # along the line, away from the wheel
	var wide := 4.6 if small else 10.4
	var from := -5.5                           # the roof reaches from behind the wheel
	var to := 7.0 if small else 10.0           # to where the chairs are well under way
	var high := 5.6 if small else 5.2
	var tip := atan2(maxf(up, 0.0) if low else 0.0, 9.0)
	var lean := Transform3D(Basis(Vector3.RIGHT, -tip * on), Vector3(0, high, 0))
	var mid := Vector3(0, 0, on * (from + to) * 0.5)
	var long := (to - from) / cos(tip)
	# two slopes of red sheet metal, the snow lying on them short of the edges
	for x: float in [-1.0, 1.0]:
		var half := lean * Transform3D(Basis(Vector3.BACK, -x * 0.20), Vector3(0, wide * 0.10, 0))
		var out := Vector3(x * wide * 0.26, 0, mid.z)
		box(st, out, Vector3(wide * 0.52, 0.22, long), Color("c93a32"), half)
		box(st, out + Vector3(-x * 0.3, 0.22, on * 0.3), Vector3(wide * 0.52 - 1.1, 0.30, long - 1.7), Color(0.80, 0.85, 0.94), half)
		box(st, out + Vector3(-x * 0.9, 0.42, -on * 0.4), Vector3(wide * 0.52 - 2.6, 0.24, long - 4.0), Color(0.84, 0.89, 0.97), half)
	box(st, mid + Vector3(0, wide * 0.10 + 0.24, 0), Vector3(0.4, 0.22, long + 0.3), Color("9c2a25"), lean)
	for x: float in [-1.0, 1.0]:
		box(st, mid + Vector3(x * wide * 0.5, -0.25, 0), Vector3(0.18, 0.55, long), Color("e8ecef"), lean)
		for z: float in [from + 0.8, to - 0.8]:
			var top := high + z * tan(tip)
			box(st, Vector3(x * (wide * 0.5 - 0.35), (top - 3.0) * 0.5, on * z), Vector3(0.34, top + 3.0, 0.34), Color("5a646f"))
	if not small:
		box(st, Vector3(0, 1.4, -on * 2.4), Vector3(0.9, 5.2, 0.9), Color("5a646f"))
		box(st, Vector3(0, 4.1, -on * 0.9), Vector3(2.6, 0.6, 4.0), Color("e8ecef"))
		house(st, Transform3D(Basis.IDENTITY, Vector3(-9.5, -0.6, -on * 2.0)), Vector3(5.0, 3.2, 6.0), Color("7a4d30"), Color("d9d2c6"))
		for k in 4:                               # the big wheel the cable turns round
			box(st, Vector3(0, 3.45, 0), Vector3(5.0, 0.12, 0.35), Color("3a434d"), Transform3D(Basis(Vector3.UP, k * PI / 4.0), Vector3.ZERO))
	else:                                      # a hut for whoever watches it
		house(st, Transform3D(Basis.IDENTITY, Vector3(-6.5, -0.5, -on * 2.0)), Vector3(2.8, 2.6, 3.2), Color("7a4d30"), Color("d9d2c6"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _painted()
	mi.transform = Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), p)
	add_child(mi)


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
func _going(l: Lift, mesh: Mesh, path: Callable, from: float, gap: float, step: int) -> void:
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
		l.moving.append(mat)


func tick(dt: float, eye: Vector3) -> void:
	for l in lifts:
		l.gone += l.pace * dt
		var ab := l.top - l.bottom
		var off := eye.distance_to(l.bottom + ab * clampf((eye - l.bottom).dot(ab) / ab.length_squared(), 0.0, 1.0))
		# from far off nobody makes out the people on it, and the sun's shadows only reach 110 m
		var peopled := off < 330.0
		var shaded := off < 130.0             # (somebody on a chair has the chair's shadow)
		if shaded != l.shaded:
			l.shaded = shaded
			for mat in l.moving:
				(mat.get_meta("node") as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shaded and (l.drag or mat.get_meta("parts") == 1) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		quad(st, p[f[0]], p[f[1]], p[f[2]], p[f[3]], color)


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
