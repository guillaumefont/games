class_name Challenges
extends Node3D
## What there is to do on the mountain. Each one is a pair of flags to ride through; the cross is the one
## with a start gate and three others in it.

enum { CROSS, RUN, AIR, SLIDE, PARK, GATES }

const GATE := 5.5                     # half the space between the flags
const LOST := 75.0                    # this far off the run for `LOST_FOR` seconds and it is over
const LOST_FOR := 3.0
const MISS := 2.0                     # s added for a gate missed
const GOLD := Color("f3bf3a")
const MEDALS := [Color("f3bf3a"), Color("c7d0d8"), Color("c98a55")]
const NAMES := ["Gold", "Silver", "Bronze"]
const COLORS := {"blue": Color("2f6fe0"), "red": Color("e0453a"), "black": Color("1d2026"), "gold": Color("e58a1a"), "white": Color("7b4fd0")}
## Gold, silver and bronze: seconds for a run, metres or points for the others. From `tools/roam_balance.gd`.
const MARKS := {
	"Grande Arête": [58.0, 65.0, 84.0],
	"Le Bol": [51.0, 58.0, 75.0],
	"Les Mélèzes": [70.0, 78.0, 100.0],
	"Lac Blanc": [145.0, 161.0, 200.0],
	"Combe Noire": [127.0, 142.0, 178.0],
	"Le Petit Bois": [63.0, 70.0, 88.0],
	"Les Tables": [60.0, 67.0, 86.0],
	"Le Stade": [36.0, 41.0, 56.0],
	"La Diagonale": [48.5, 54.0, 68.0],
	"Big Air": [31.0, 26.0, 20.0],
	"Snowpark": [1900.0, 1300.0, 800.0],
	"Avalanche": [31.5, 34.0, 60.0],
}

class One:
	var name := ""
	var kind := RUN
	var color := "blue"
	var start := Vector3.ZERO
	var way := Vector2.ZERO           # through the flags
	var line := PackedVector2Array()  # the way down, for RUN and SLIDE
	var finish := Vector3.ZERO
	var out := Vector2.ZERO
	var best := 0.0
	var splits := []                  # of the best: seconds at each gate
	var medal := -1                   # 0 gold .. 2 bronze
	var what := ""                    # in a few words
	var gates := []                   # [x, z, way x, way z] of each, down the hill
	var half := 0.0                   # half the space between their poles

	func more() -> bool:              # is more better?
		return kind == AIR or kind == PARK

var mountain: Mountain
var all: Array[One] = []
var on: One                           # the one under way
var clock := 0.0
var score := 0.0
var away := 0.0                       # s spent off the run
var gate := 0                         # the next one
var missed := 0
var passed := 0                       # +1 or -1 in the step a gate was made or missed
var gaps: Array[float] = []           # against the best, at each gate so far: minus is ahead
var nets: Array[PackedVector2Array] = []      # along the outside of slalom turns
var _splits := []
var _next: Node3D                     # white streamers on the gate that comes next
var _guide: Guide
var _arch: Node3D
var _last := Vector3.ZERO


func setup(m: Mountain) -> void:
	mountain = m
	_add("Snowboard Cross", CROSS, "red", Vector2(0, 14), Vector2(0, -1), "Race three others")
	for p: Dictionary in m.info.pistes:
		if not MARKS.has(p.name):
			continue
		var gated: bool = p.has("gates")
		var c := _add(p.name, GATES if gated else RUN, p.color, _along(p.line, 70.0), Vector2.ZERO,
			"Through every gate" if gated else ("Fly the tables, fast" if p.kind == "jumps" else "Fastest way down"))
		if gated:
			c.gates = p.gates
			c.half = 3.4 if p.kind == "slalom" else 4.6
			_poles(c)
		var i := 0
		for q in p.line:
			c.line.append(Vector2(q[0], q[1]))
		while c.line[i].distance_to(Vector2(c.start.x, c.start.z)) > 8.0:
			i += 1
		c.line = c.line.slice(i, -6)
		_ends(c)
	var air: Dictionary = m.info.big_air
	var a := Vector2(air.line[0][0], air.line[0][1])
	_add("Big Air", AIR, "gold", a + Vector2(0, 8), Vector2(0, -1), "One jump, for distance")
	var park: Dictionary = m.info.park
	a = Vector2(park.line[0][0], park.line[0][1])
	var c := _add("Snowpark", PARK, "gold", a + Vector2(0, 4), Vector2(0, -1), "Air and spins count")
	c.line = PackedVector2Array([a, Vector2(park.line[1][0], park.line[1][1])])
	_ends(c)
	var s: Dictionary = m.info.slide
	c = _add("Avalanche", SLIDE, "white", Vector2(s.line[0][0], s.line[0][1]), Vector2.ZERO, "Stay ahead of it")
	for q in s.line:
		c.line.append(Vector2(q[0], q[1]))
	_ends(c)
	for one in all:
		if one.kind != CROSS:
			_flags(one)
	for one in all:
		if one.kind == GATES:
			_side_nets(one)
			_watchers(one)
	_lip_flags()
	_next = Node3D.new()
	for lean: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = _streamer(Color.WHITE, 0.95, 0.42)
		mi.material_override = _light()
		mi.scale.x = lean
		_next.add_child(mi)
	_next.visible = false
	add_child(_next)
	_arch = _finish_arch()
	_arch.visible = false


func _add(name_: String, kind: int, color: String, at: Vector2, way: Vector2, what: String) -> One:
	var c := One.new()
	c.name = name_
	c.kind = kind
	c.color = color
	c.start = mountain.on(at.x, at.y)
	c.way = way
	c.what = what
	all.append(c)
	return c


func _along(line: Array, far: float) -> Vector2:
	var left := far
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		if left < a.distance_to(b):
			return a.move_toward(b, left)
		left -= a.distance_to(b)
	return Vector2(line[-1][0], line[-1][1])


func _ends(c: One) -> void:
	if c.way == Vector2.ZERO:
		c.way = (c.line[1] - c.line[0]).normalized()
	var n := c.line.size()
	c.finish = mountain.on(c.line[n - 1].x, c.line[n - 1].y)
	c.out = (c.line[n - 1] - c.line[n - 2]).normalized()


## Has the rider just gone through a pair of flags?
func crossed(p: Vector3) -> One:
	var was := _last
	_last = p
	if p.distance_to(was) > 4.0:
		return null
	for c in all:
		var d := Vector2(p.x - c.start.x, p.z - c.start.z)
		if absf(d.x) > 12.0 or absf(d.y) > 12.0:
			continue
		var e := Vector2(was.x - c.start.x, was.z - c.start.z)
		if e.dot(c.way) < 0.0 and d.dot(c.way) >= 0.0 and absf(d.dot(c.way.orthogonal())) < GATE:
			return c
	return null


func begin(c: One) -> void:
	on = c
	clock = 0.0
	score = 0.0
	away = 0.0
	gate = 0
	missed = 0
	gaps.clear()
	_splits.clear()
	_guide = null
	_point()
	if c.line.size() > 1:
		_guide = Guide.new()
		_guide.line = c.line
		_arch.position = c.finish
		_arch.rotation.y = atan2(-c.out.x, -c.out.y)
		_arch.visible = true


func stop() -> void:
	on = null
	_arch.visible = false
	_next.visible = false


## Home?
func step(p: Vector3, dt: float) -> bool:
	clock += dt
	passed = 0
	if gate < on.gates.size():
		var g: Array = on.gates[gate]
		var from := Vector2(p.x - g[0], p.z - g[1])
		var w := Vector2(g[2], g[3])
		if from.dot(w) >= 0.0:
			passed = 1 if absf(from.dot(w.orthogonal())) < on.half + 0.4 else -1
			if passed < 0:
				missed += 1
				clock += MISS
			gate += 1
			_splits.append(snappedf(clock, 0.01))
			if on.splits.size() == on.gates.size():
				gaps.append(clock - on.splits[gate - 1])
			_point()
	if _guide:
		_guide.follow(p)
		away = away + dt if _guide.off(p) > LOST else 0.0
		var d := Vector2(p.x - on.finish.x, p.z - on.finish.z)
		return d.dot(on.out) > 0.0 and d.length() < 45.0
	return false


func lost() -> bool:
	return away > LOST_FOR


## Marks the gate that comes next.
func _point() -> void:
	_next.visible = gate < on.gates.size()
	if _next.visible:
		var g: Array = on.gates[gate]
		_next.transform = Transform3D(Basis(Vector3.UP, atan2(-g[2], -g[3])), mountain.on(g[0], g[1]))
		for mi in _next.get_children():
			mi.position.x = on.half * mi.scale.x


## 0 .. 1 of the way down.
func progress() -> float:
	return float(_guide.at) / _guide.line.size() if _guide else 0.0


## The metal for a result, -1 for none, and whether it is a new best. Keeps both.
func settle(c: One, result: float) -> Array:
	var marks: Array = MARKS[c.name]
	var medal := -1
	for i in 3:
		if result >= marks[i] if c.more() else result <= marks[i]:
			medal = i
			break
	var better := c.best == 0.0 or (result > c.best if c.more() else result < c.best)
	if better:
		c.best = result
		c.splits = _splits.duplicate()
	if medal >= 0 and (c.medal < 0 or medal < c.medal):
		c.medal = medal
	return [medal, better]


func medals() -> int:
	return all.filter(func(c: One) -> bool: return c.medal >= 0).size()


func pack() -> Dictionary:
	var d := {}
	for c in all:
		if c.best > 0.0:
			d[c.name] = [c.best, c.medal, c.splits]
	return d


func unpack(d: Dictionary) -> void:
	for c in all:
		if d.has(c.name) and d[c.name] is Array and d[c.name].size() >= 2:
			c.best = float(d[c.name][0])
			c.medal = clampi(int(d[c.name][1]), -1, 2)
			if d[c.name].size() > 2 and d[c.name][2] is Array:
				c.splits = d[c.name][2]


# --- to look at

## A slalom's gates: a short and a tall pole with a banner between, red and blue in turn.
func _poles(c: One) -> void:
	for k in 2:
		var color := Color("e0352b") if k == 0 else Color("1f5fe0")
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s: float in [-1.0, 1.0]:
			var x := s * c.half
			Resort.box(st, Vector3(x, 0.8, 0), Vector3(0.07, 2.4, 0.07), color)
			Resort.box(st, Vector3(x + s * 0.95, 0.2, 0), Vector3(0.07, 1.4, 0.07), color)
			var p := [Vector3(x, 1.95, 0), Vector3(x, 0.45, 0), Vector3(x + s * 0.95, 0.45, 0), Vector3(x + s * 0.95, 0.85, 0)]
			Resort.quad(st, p[0], p[1], p[2], p[3], color)
			Resort.quad(st, p[3], p[2], p[1], p[0], color)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st.commit()
		mm.instance_count = (c.gates.size() + 1 - k) / 2
		for i in mm.instance_count:
			var g: Array = c.gates[i * 2 + k]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(-g[2], -g[3])), mountain.on(g[0], g[1])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var m := Resort._painted()
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.55
		mi.material_override = m
		add_child(mi)
		# a tall streamer on each outer pole, to be seen from the gate before
		var tails := MultiMesh.new()
		tails.transform_format = MultiMesh.TRANSFORM_3D
		tails.mesh = _streamer(color, 0.55, 0.30)
		tails.instance_count = mm.instance_count * 2
		for i in mm.instance_count:
			var g: Array = c.gates[i * 2 + k]
			var way := Basis(Vector3.UP, atan2(-g[2], -g[3]))
			for s in 2:
				var side := s * 2.0 - 1.0
				tails.set_instance_transform(i * 2 + s, Transform3D(way.scaled_local(Vector3(side, 1, 1)), mountain.on(g[0], g[1]) + way * Vector3(side * c.half, 0, 0)))
		var ti := MultiMeshInstance3D.new()
		ti.multimesh = tails
		ti.material_override = _light()
		ti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ti)


## People along the outside of a slalom, thicker towards the finish, and round the finish itself.
func _side_nets(c: One) -> void:
	var run: Dictionary = mountain.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == c.name)[0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in range(3, c.gates.size() - 1, 3):
		var q := Vector2(c.gates[g][0], c.gates[g][1])
		var i := 1
		for k in range(1, c.line.size() - 1):
			if c.line[k].distance_to(q) < c.line[i].distance_to(q):
				i = k
		var s := signf((c.line[i + 1] - c.line[i]).orthogonal().dot(q - c.line[i]))
		var net := PackedVector2Array()
		for k in range(maxi(i - 2, 1), mini(i + 4, c.line.size() - 1)):
			var p: Vector2 = c.line[k] + (c.line[k + 1] - c.line[k - 1]).normalized().orthogonal() * s * (run.half + 0.7)
			if mountain.ground(p.x, p.y).r < 0.3 and (net.is_empty() or net[-1].distance_to(p) > 1.5):
				net.append(p)
		if net.size() < 3:
			continue
		nets.append(net)
		var far := 0.0
		for k in net.size() - 1:
			var a := mountain.on(net[k].x, net[k].y) - Vector3(0, 0.15, 0)
			var b := mountain.on(net[k + 1].x, net[k + 1].y) - Vector3(0, 0.15, 0)
			var on := far + a.distance_to(b)
			for v: Array in [[a, far, 0], [b, on, 0], [b, on, 1], [a, far, 0], [b, on, 1], [a, far, 1]]:
				st.set_uv(Vector2(v[1] / 1.2, v[2]))
				st.add_vertex(v[0] + Vector3(0, 1.5 * v[2], 0))
			far = on
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = Scenery.NET_SHADER
	m.set_shader_parameter("color", Color("2f55c8"))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	add_child(mi)


func _watchers(c: One) -> void:
	var at := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var n := c.line.size()
	var run: Dictionary = mountain.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == c.name)[0]
	for i in range(8, n - 1):
		var much := lerpf(0.10, 0.75, smoothstep(0.55, 1.0, float(i) / n))
		for s: float in [-1.0, 1.0]:
			for k in 2:
				if rng.randf() > much * (0.4 + 0.6 * smoothstep(-0.2, 0.6, sin(i * 0.21 + s))):
					continue
				var way := (c.line[i + 1] - c.line[i]).normalized()
				var out := way.orthogonal() * s
				var p: Vector2 = c.line[i] + way * rng.randf_range(0, 5) + out * (run.half + rng.randf_range(1.6, 4.5))
				if mountain.stands(p.x, p.y, 0.6) == Vector3.INF and mountain.ground(p.x, p.y).b < 0.6:
					at.append([mountain.on(p.x, p.y), Vector3(-out.x, 0, -out.y) - Vector3(way.x, 0, way.y) * 0.6, rng.randi() % 6])
	add_child(Crowd.standing(at, 1.0))


## A ribbon standing on the wind, thinning out to nothing 9 m up; it leans out, to +x.
static func _streamer(color: Color, thick: float, wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 14
	var at := func(t: float, s: float) -> Vector3: return Vector3(3.4 * t * t + s * wide * 0.5, 1.9 + 7.4 * sin(t * 1.35), 1.6 * t * t)
	for i in N:
		var a := float(i) / N
		var b := (i + 1.0) / N
		for v: Array in [[a, -1.0], [b, -1.0], [b, 1.0], [a, -1.0], [b, 1.0], [a, 1.0]]:
			st.set_color(Color(color, thick * (1.0 - v[0]) * (1.0 - v[0] * 0.4)))
			st.add_vertex(at.call(v[0], v[1]))
	return st.commit()


static func _light() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA      # never across the camera
	m.distance_fade_min_distance = 11.0
	m.distance_fade_max_distance = 24.0
	return m


## A tall feather flag, bent by the wind.
static func _feather(st: SurfaceTool, t: Transform3D, color: Color) -> void:
	for k in 6:
		var a := k / 6.0
		var b := (k + 1) / 6.0
		var w := func(q: float) -> float: return 0.95 * sqrt(sin(PI * clampf(q * 0.86 + 0.14, 0.0, 1.0)))
		var p := [t * Vector3(0, a * 3.7, 0), t * Vector3(0, b * 3.7, 0), t * Vector3(w.call(b), b * 3.7, 0.12 * b), t * Vector3(w.call(a), a * 3.7, 0.12 * a)]
		var tone := color if k != 2 else Color.WHITE
		Resort.quad(st, p[0], p[1], p[2], p[3], tone)
		Resort.quad(st, p[3], p[2], p[1], p[0], tone)


## Blue flags on both sides of every take-off in the park and at the big jump.
func _lip_flags() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i: Dictionary = mountain.info
	for l: Array in [[i.park.line, i.park.jumps, 8.0], [i.big_air.line, [i.big_air.jump], 9.0]]:
		var a := Vector2(l[0][0][0], l[0][0][1])
		var way := (Vector2(l[0][1][0], l[0][1][1]) - a).normalized()
		for j: Array in l[1]:
			for s: float in [-1.0, 1.0]:
				var q: Vector2 = a + way * j[0] + way.orthogonal() * s * l[2]
				var p := mountain.on(q.x, q.y)
				Resort.box(st, p + Vector3(0, 2.0, 0), Vector3(0.10, 5.2, 0.10), Color("e9edf2"))
				_feather(st, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.9, 0)), Color("2a56c8"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Resort._painted()
	m.emission_enabled = true
	m.emission = Color("2a56c8")
	m.emission_energy_multiplier = 0.3
	mi.material_override = m
	add_child(mi)


func _flags(c: One) -> void:
	var root := Node3D.new()
	root.position = c.start
	root.rotation.y = atan2(-c.way.x, -c.way.y)
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var color: Color = COLORS[c.color]
	for x: float in [-GATE, GATE]:
		var y := mountain.height(c.start.x - c.way.y * x, c.start.z + c.way.x * x) - c.start.y
		Resort.box(st, Vector3(x, y + 2.1, 0), Vector3(0.10, 5.2, 0.10), Color("e9edf2"))
		_feather(st, Transform3D(Basis.IDENTITY, Vector3(x, y + 1.0, 0)), color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Resort._painted()
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.18
	mi.material_override = m
	root.add_child(mi)


func _finish_arch() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-9.0, 9.0]:
		Resort.box(st, Vector3(x, 2.0, 0), Vector3(0.5, 9.0, 0.5), Color("e0523a"))
	Resort.box(st, Vector3(0, 6.6, 0), Vector3(18.6, 1.7, 0.4), Color("e0523a"))
	var root := MeshInstance3D.new()
	root.mesh = st.commit()
	var m := Resort._painted()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	root.material_override = m
	add_child(root)
	for z: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "FINISH"
		l.font = UI.font(800)
		l.font_size = 200
		l.pixel_size = 0.0068
		l.outline_size = 0
		l.position = Vector3(0, 6.6, 0.22 * z)
		l.rotation.y = 0.0 if z > 0.0 else PI
		root.add_child(l)
	return root
