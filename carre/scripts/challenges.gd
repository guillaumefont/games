class_name Challenges
extends Node3D
## What there is to do on the mountain. Each one is a pair of flags to ride through.

enum { RUN, AIR, PARK, GATES, CROSS, FLY }

const GATE := 5.5                     # half the space between the flags
const PACE := {RUN: 7.0, GATES: 7.0, AIR: 10.0, PARK: 10.0, CROSS: 7.0, FLY: 3.0}      # m/s through the flags, however fast they come (Guillaume, 2026-12-29)
const PUSH_OFF := 3.0                 # and where they stand at the edge of a flat, to be crawled up to
const ROLLING := ["Les Tables", "La Passerelle", "La Traverse", "La Haute Route", "Les Séracs", "Le Torrent", "Le Schuss"]      # the runs whose flags are come to riding, not from a standstill
const EASE := 30.0                    # m before them where the rider starts to be brought to it
const LOST := 75.0                    # this far off the run for `LOST_FOR` seconds and it is over
const LOST_FOR := 3.0
const MISS := 2.0                     # s added for a gate missed
const FIRST := 6                      # the point of a run where the first may stand
const EVERY := 8                      # points of a run's line (12 m each) from one gate to the next
const LONG := {"blue": 1250.0, "red": 1200.0, "black": 1200.0}      # m of a run that one challenge takes: about a minute
const LOW_AIR := 9.0                  # m over the snow: under it a flight scores, the lower the more
const RINGS := [[7.0, 1000], [16.0, 500], [30.0, 200]]      # of the target: how far out, and what landing within is worth
# the wing's own runs (Guillaume, 2026-12-29: "Ski vs surf is a menu toggle but wing is a type of run"): name, flags, which way
# through them (degrees from +x), and the middle of the target: on the Lac des Praz, in the meadow of the village; and where the nets
# beside a run leave a gap for those who skim over it
const FLIGHTS := [["Le Grand Vol", Vector2(1293, -12), 60.0, Vector2(1905, 905), [Vector2(1774, 497)]], ["Le Vol du Sommet", Vector2(-319, 1200), 330.0, Vector2(-330, -755), []]]
const FLAG := Color("e4572e")
const GOLD := Color("f3bf3a")
const MEDALS := [Color("f3bf3a"), Color("c7d0d8"), Color("c98a55")]
const NAMES := ["Gold", "Silver", "Bronze"]
const SIDE := [1.05, 1.9]             # m from pole to pole at each side of a gate: on a slalom, on a run
const GATES_ := [Color("d9252b"), Color("1b57c9")]      # the gates, in turn
const COLORS := {"blue": Color("2f6fe0"), "red": Color("e0453a"), "black": Color("1d2026"), "gold": Color("e58a1a"), "white": Color("7b4fd0")}
## Gold, silver and bronze: seconds for a run, metres or points for the others. From `tools/roam_balance.gd`.
const MARKS := {
	"L'Arête": [55.5, 61.5, 80.5],
	"La Corniche": [66.5, 73.5, 96.5],
	"Le Grand Bol": [41.5, 46.0, 60.0],
	"Le Goulet": [51.0, 56.5, 74.0],
	"Les Lacets": [55.5, 61.5, 80.5],
	"Le Glacier": [50.5, 56.0, 73.0],
	"Le Couloir": [35.0, 38.5, 51.0],
	"Combe Noire": [49.5, 54.5, 72.0],
	"Le Vallon du Lac": [56.0, 62.0, 81.0],
	"Le Hameau": [51.5, 57.0, 74.5],
	"La Forêt Blanche": [53.0, 58.5, 77.0],
	"Le Ruisseau": [36.5, 40.5, 53.0],
	"Le Bois Roux": [47.5, 52.5, 69.0],
	"Les Tables": [53.5, 59.0, 77.5],
	"La Traverse": [30.5, 33.5, 44.0],
	"Le Grand Blanc": [60.0, 66.5, 87.0],
	"La Dent": [49.5, 54.5, 72.0],
	"Les Séracs": [51.0, 56.5, 74.0],
	"La Haute Route": [45.0, 49.5, 65.0],
	"Le Passage": [44.5, 49.0, 64.5],
	"Le Sous-Bois": [57.0, 63.0, 82.5],
	"Le Schuss": [46.0, 51.0, 66.5],
	"Le Torrent": [50.0, 55.0, 72.5],
	"La Balade": [29.0, 32.0, 42.0],
	"Le Balcon": [39.5, 43.5, 57.5],
	"La Passerelle": [35.0, 38.5, 51.0],
	"Le Grand Vol": [2200.0, 1400.0, 700.0], "Le Vol du Sommet": [2300.0, 1400.0, 700.0], "Big Air": [40.0, 32.0, 18.0],
	"Snowpark": [2100.0, 1400.0, 800.0],
	"La Ligne": [2100.0, 1400.0, 800.0],
}

const LOW := ", le bas"               # the second challenge of a long run
const DRAWN := 9                      # goes up when the runs are drawn anew: times from the old ones mean nothing then
const SAME := 4                       # from here on the runs are the same, only timed otherwise (before 6, from further down): medals stay

const NET_SHADER := """
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform vec3 color : source_color;
uniform vec3 push_at;                 // where somebody hangs in it, and how far they have pushed it
uniform vec3 push_by;
varying float dist;
varying float post;
void vertex() {
	// COLOR: how slack it is here, and whether this is a post
	post = COLOR.g;
	VERTEX.x += (sin(TIME * 1.7 + UV.x * 1.3) + 0.6 * sin(TIME * 2.9 + UV.x * 2.1 + UV.y)) * 0.022 * COLOR.r;
	vec3 off = VERTEX - push_at;
	VERTEX += push_by * exp(-dot(off.xz, off.xz) * 0.55 - off.y * off.y * 0.25) * mix(1.0, 0.45, post);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * dist * 0.0007 * post;
}
void fragment() {
	// a net close up, a tint further off; a solid band along its top
	vec2 q = abs(fract(vec2(UV.x + UV.y * 1.25, UV.x - UV.y * 1.25) * 3.6) - 0.5);      // hung by a corner: diamonds
	float mesh = smoothstep(0.38, 0.44, max(q.x, q.y));
	float a = mix(mesh, 0.5, smoothstep(6.0, 22.0, dist)) * 0.8;
	a = max(a, step(0.90, UV.y) * 0.95);
	ALPHA = max(a, step(0.5, post)) * smoothstep(1.5, 4.0, dist);
	ALBEDO = mix(color, color * 0.35, step(0.5, post));
}
"""

class One:
	var name := ""
	var kind := RUN
	var color := "blue"
	var start := Vector3.ZERO
	var way := Vector2.ZERO           # through the flags
	var line := PackedVector2Array()  # the way down, for RUN
	var finish := Vector3.ZERO
	var out := Vector2.ZERO
	var best := 0.0
	var splits := []                  # of the best: seconds at each gate
	var medal := -1                   # 0 gold .. 2 bronze
	var what := ""                    # in a few words
	var gates := []                   # [x, z, way x, way z] of each, down the hill
	var pace := 7.0                   # m/s through the flags
	var half := 0.0                   # half the space between their poles

	func more() -> bool:              # is more better?
		return kind == AIR or kind == PARK or kind == FLY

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
var fences: Array[PackedVector2Array] = []    # round the tops of the lifts
var nets: Array[PackedVector2Array] = []      # along the outside of slalom turns
var low := 0.0                        # points a metre while they skim the snow
var bonus := 0                        # what the landing on the target was worth
var place := 0                        # in a cross race, 1 .. 4: `Roam` keeps it
var _splits := []
var _next: MeshInstance3D             # the light over the flags of the gate that comes next
var _guide: Guide
var _arch: Node3D
var _last := Vector3.ZERO


func setup(m: Mountain) -> void:
	mountain = m
	for p: Dictionary in m.info.pistes:
		if MARKS.has(p.name + LOW):              # a long run has two, one after the other
			_run(p, 70.0, p.name)
			_run(p, 70.0 + LONG[p.color] + 60.0, p.name + LOW)
		elif p.kind == "cross":
			_run(p, _brink(p.line), p.name)
		elif MARKS.has(p.name):
			var d := _brink(p.line)
			while _on_another(p.name, _along(p.line, d), GATE + 1.0) and d < 120.0:      # it leaves another run: past that one's edge
				d += 2.0
			_run(p, d, p.name)
	var air: Dictionary = m.info.big_air
	var a := Vector2(air.line[0][0], air.line[0][1])
	_add("Big Air", AIR, "gold", a - _downhill(air.line) * 8.0, _downhill(air.line), "One jump, for distance")
	var park: Dictionary = m.info.park
	a = Vector2(park.line[0][0], park.line[0][1])
	var c := _add("Snowpark", PARK, "gold", a - _downhill(park.line) * 4.0, _downhill(park.line), "Air and spins count")
	c.line = PackedVector2Array([a, Vector2(park.line[1][0], park.line[1][1])])
	_ends(c)
	var row: Dictionary = m.info.line
	a = Vector2(row.line[0][0], row.line[0][1])
	c = _add("La Ligne", PARK, "gold", a - _downhill(row.line) * 4.0, _downhill(row.line), "Four tables, each bigger than the last")
	c.line = PackedVector2Array([a, Vector2(row.line[1][0], row.line[1][1])])
	_ends(c)
	for f: Array in FLIGHTS:
		c = _add(f[0], FLY, "gold", f[1], Vector2.from_angle(deg_to_rad(f[2])), "The wing opens: fly low for points, land on the target")
		c.finish = m.on(f[3].x, f[3].y)
		_target(c)
	for one in all:
		_flags(one)
	for one in all:
		if one.kind == GATES:
			_side_nets(one)
			_watchers(one)
	_bend_nets()
	_lip_flags()
	_next = MeshInstance3D.new()
	_next.material_override = _glass()
	_next.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_next.visible = false
	add_child(_next)
	_arch = _finish_arch()
	_arch.visible = false
	_next.set_meta("moves", true)
	_arch.set_meta("moves", true)


## The race down a run from `from` m on: between slalom gates where it has them, else through gates as wide as the run
## itself, there to be passed (Guillaume, 2026-12-28: every run has a challenge, with gates, "juste pour avoir des
## checkpoints").
func _run(p: Dictionary, from: float, name_: String) -> void:
	var gated: bool = p.has("gates")
	var c := _add(name_, GATES if gated else (CROSS if p.kind == "cross" else RUN), p.color, _along(p.line, from) + _beside(p, from), Vector2.ZERO,
		"Through every gate" if gated else ({"jumps": "Fly the tables, fast", "walls": "Miss a bend and you are down", "path": "Push for all you are worth",
			"ledge": "Fast, and nothing beside you", "pipe": "Up the walls and down again", "hamlet": "Between the chalets, over the roofs", "stream": "Over the frozen falls", "cross": "Four at the gate, first one down wins"}.get(p.kind, "Fast, bend after bend")))
	for q in p.line:
		c.line.append(Vector2(q[0], q[1]))
	var i := 0
	while c.line[i].distance_to(_along(p.line, from)) > 8.0:
		i += 1
	c.line = c.line.slice(i, -4 if p.kind == "path" else -6)
	if gated:
		c.gates = p.gates.slice(0, int(LONG[p.color] / (33.0 if p.kind == "slalom" else 52.0)))      # they stand that far apart
		if c.gates.size() < p.gates.size():      # home a little after the last
			var last := Vector2(c.gates[-1][0], c.gates[-1][1])
			var k := 0
			for j in c.line.size():
				k = j if c.line[j].distance_to(last) < c.line[k].distance_to(last) else k
			c.line = c.line.slice(0, k + 4)
		c.half = 4.2 if p.kind == "slalom" else 6.0
		c.gates = c.gates.filter(func(g: Array) -> bool: return not _on_another(p.name, Vector2(g[0], g[1]), c.half + SIDE[0] + 3.0))
		_panels(c)
	else:
		c.line = c.line.slice(0, int(LONG[p.color] / 12.0) + maxi(FIRST - i, 0))
		c.half = p.half * 1.2
		# at the places the bake left clear between the clumps of trees, wherever the flags stand
		var k0 := FIRST - i
		while k0 < 3:
			k0 += EVERY
		for k in range(k0, c.line.size() - 4, EVERY):
			var way := (c.line[k + 1] - c.line[k - 1]).normalized()
			if _on_another(p.name, c.line[k], c.half + SIDE[1] + 2.0):
				continue
			c.gates.append([c.line[k].x, c.line[k].y, way.x, way.y])
		_panels(c)
	_ends(c)


## Would something `wide` m to either side of this place stand on another run, where one crosses this one or leaves it?
func _on_another(name_: String, at: Vector2, wide: float) -> bool:
	for o: Dictionary in mountain.info.pistes:
		if o.name == name_:
			continue
		for i in range(0, o.line.size() - 1):
			var a := Vector2(o.line[i][0], o.line[i][1])
			if a.distance_squared_to(at) < 3600.0 and Geometry2D.get_closest_point_to_segment(at, a, Vector2(o.line[i + 1][0], o.line[i + 1][1])).distance_to(at) < wide + o.half:
				return true
	return false


func _add(name_: String, kind: int, color: String, at: Vector2, way: Vector2, what: String) -> One:
	var c := One.new()
	c.name = name_
	c.kind = kind
	c.pace = PACE[kind]
	if kind in [RUN, GATES, CROSS] and not name_ in ROLLING:
		c.pace = PUSH_OFF
	c.color = color
	c.start = mountain.on(at.x, at.y)
	c.way = way
	c.what = what
	all.append(c)
	return c


## How far down a run the flat at its top ends and the slope begins: that is where its flags stand (Guillaume, 2026-12-29:
## "right at the edge of the flat").
func _brink(line: Array) -> float:
	var drop := func(d: float) -> float:
		var a := _along(line, d)
		var b := _along(line, d + 4.0)
		return (mountain.height(a.x, a.y) - mountain.height(b.x, b.y)) / 4.0
	var d := 0.0
	for k in 70:                          # beyond the last of the flat, wherever that is in the first metres
		if drop.call(k) < 0.05:
			d = k
	while d < 70.0 and drop.call(d) < 0.10:
		d += 1.0
	d += 2.0
	while d < 90.0 and not _room(line, d):
		d += 1.0
	return d


## The nets round the tops, see `Fences`.
func fence(all_: Array[PackedVector2Array]) -> void:
	fences = all_
	for net in all_:
		mountain.fence(net, 6.0)
	_hang_all(fences, Color("ee6a1f"))


## A mesh for each place, not one for the whole mountain: how far off it is counts from its middle, and one mesh of all
## the nets was too far to be drawn from anywhere.
func _hang_all(all_: Array[PackedVector2Array], color: Color) -> void:
	var st: SurfaceTool = null
	var first := Vector2.INF
	for net in all_:
		if st == null or first.distance_to(net[0]) > 150.0:
			if st:
				_hang(st, color)
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			first = net[0]
		_net(st, net)
	if st:
		_hang(st, color)


## Are there start flags close by?
func near(pos: Vector3, far: float) -> bool:
	return all.any(func(c: One) -> bool: return c.start.distance_squared_to(pos) < far * far)


## Is there room for a pair of flags there, clear of the lifts' stations?
func _room(line: Array, d: float) -> bool:
	var at := _along(line, d)
	var side := (_along(line, d + 4.0) - at).normalized().orthogonal() * (GATE + 0.5)
	for k in 5:
		if _roofed(at + side * (k - 2) * 0.5, 2.5):
			return false
	return not _roofed(at - side.normalized().orthogonal() * -9.0, 0.5)       # nor hidden behind one as they come


## Is this place under the station at the top of a lift, or within `by` m of it?
func _roofed(p: Vector2, by: float) -> bool:
	for l: Dictionary in mountain.info.lifts:
		var top := Vector2(l.top[0], l.top[1])
		var way := (top - Vector2(l.bottom[0], l.bottom[1])).normalized()
		var q := p - top
		if absf(q.dot(way.orthogonal())) < 5.1 + by and q.dot(way) < 6.4 + by and q.dot(way) > -10.8 - by:
			return true
	return false


## Where to wait for another go: a few metres before the flags, in the open.
func before(c: One) -> Vector2:
	var far := 10.0
	while far > 3.0 and _roofed(Vector2(c.start.x, c.start.z) - c.way * far, 1.0):
		far -= 1.0
	return Vector2(c.start.x, c.start.z) - c.way * far


## Two runs that leave by the same way have their flags side by side, each on the side its run goes: how far aside.
func _beside(p: Dictionary, from: float) -> Vector2:
	var at := _along(p.line, from)
	var side := (_along(p.line, from + 4.0) - at).normalized().orthogonal()
	for o: Dictionary in mountain.info.pistes:
		if o.name == p.name or Vector2(o.line[0][0], o.line[0][1]).distance_to(at) > 30.0:
			continue
		for i in 4:
			var on := Geometry2D.get_closest_point_to_segment(at, Vector2(o.line[i][0], o.line[i][1]), Vector2(o.line[i + 1][0], o.line[i + 1][1]))
			if on.distance_to(at) < GATE:
				var goes := signf((_along(p.line, from + 90.0) - _along(o.line, from + 90.0)).dot(side))
				return side * (goes * (GATE + 1.0) - (at - on).dot(side) * 0.5)
	return Vector2.ZERO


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


## The flags the rider is about to go through, null for none.
func coming(p: Vector3, dir: float) -> One:
	var to := Vector2(sin(dir), -cos(dir))
	for c in all:
		var d := Vector2(c.start.x - p.x, c.start.z - p.z)
		var far := d.dot(c.way)
		if far > 0.0 and far < EASE and to.dot(c.way) > 0.7 and absf((d - to * (far / to.dot(c.way))).dot(c.way.orthogonal())) < GATE:
			return c
	return null


func begin(c: One) -> void:
	on = c
	clock = 0.0
	score = 0.0
	low = 0.0
	bonus = 0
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


## A step of a flight: points for every metre flown close to the snow, up to four of them. True once they are down on the
## target, or have slid to its middle.
func fly(r: Rider) -> bool:
	low = 0.0
	var far := Vector2(r.pos.x - on.finish.x, r.pos.z - on.finish.z).length()
	if r.flying:
		var h := r.pos.y - mountain.height(r.pos.x, r.pos.z)
		low = 1.0 + 3.0 * clampf(1.0 - (h - 1.0) / (LOW_AIR - 1.0), 0.0, 1.0) if h < LOW_AIR else 0.0
		score += low * r.speed / 60.0
		return false
	if r.flew > 1.0 and r.down <= 0.0:
		for ring: Array in RINGS:
			if far <= ring[0]:
				bonus = ring[1]
				score += bonus
				return true
	return not r.air and r.down <= 0.0 and far < RINGS[0][0]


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


## Marks the gate that comes next: light in its colour rising from the flag on either side, strongest on the snow and gone
## far above it. Nothing between the two: whatever spans the way through looks like a barrier (Guillaume, 2026-12-28).
func _point() -> void:
	_next.visible = gate < on.gates.size()
	if not _next.visible:
		return
	var g: Array = on.gates[gate]
	var out := Vector2(-g[3], g[2])
	var slalom := on.half < 7.0
	var wide: float = SIDE[0] if slalom else SIDE[1]
	var high := 7.0 if slalom else 10.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		for k: Array in [[0.0, 0.0], [0.0, 1.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0], [1.0, 0.0]]:
			var x: float = s * (on.half + wide * k[0])
			st.set_uv(Vector2(k[0], k[1]))
			st.add_vertex(mountain.on(g[0] + out.x * x, g[1] + out.y * x) + Vector3(0, high * k[1], 0))
	_next.mesh = st.commit()
	(_next.material_override as ShaderMaterial).set_shader_parameter("color", GATES_[gate % 2])


static func _glass() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color : source_color;
varying float far;
void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	far = length(at);
	// in the same place of the picture but a little further, so that the flag stays crisp before it
	POSITION = PROJECTION_MATRIX * vec4(at * (1.0 + 0.25 / far), 1.0);
}
void fragment() {
	float up = 1.0 - UV.y;
	ALBEDO = color;
	ALPHA = 0.80 * pow(up, 1.6) * (0.92 + 0.08 * sin(TIME * 4.0)) * smoothstep(5.0, 16.0, far);
}
"""
	return m


## 0 .. 1 of the way down.
func progress() -> float:
	return float(_guide.at) / _guide.line.size() if _guide else 0.0


## The metal for a result, -1 for none, and whether it is a new best. Keeps both.
func settle(c: One, result: float) -> Array:
	var marks: Array = MARKS.get(c.name, [])
	var medal := -1
	if c.kind == CROSS:                       # who comes in first has the gold
		medal = place - 1 if place <= 3 else -1
	for i in marks.size():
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
	var d := {"drawn": DRAWN}
	for c in all:
		if c.best > 0.0 or c.medal >= 0:
			d[c.name] = [c.best, c.medal, c.splits]
	return d


func unpack(d: Dictionary) -> void:
	for c in all:
		var old := int(d.get("drawn", 1)) != DRAWN
		if old and int(d.get("drawn", 1)) < SAME and c.kind in [RUN, GATES]:
			continue
		if d.has(c.name) and d[c.name] is Array and d[c.name].size() >= 2:
			c.best = float(d[c.name][0])
			c.medal = clampi(int(d[c.name][1]), -1, 2)
			if old:
				c.best = 0.0
				continue
			if d[c.name].size() > 2 and d[c.name][2] is Array:
				c.splits = d[c.name][2]


# --- to look at

## Gates as they stand on a race: at each side two poles that give way on a joint at the snow, with a cloth stretched
## between them, red and blue in turn (Guillaume, 2026-12-28: "realistic ones"). On the slaloms the snowboarders' kind: a
## short pole on the side of the course, a tall one outside it, the cloth a triangle that leaves room to lean over. On the
## other runs the kind of the fast races: two tall ones and a broad banner, on either side of the run.
func _panels(c: One) -> void:
	var slalom := c.half < 7.0
	for k in 2:
		var color: Color = GATES_[k]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cloth := SurfaceTool.new()
		cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(k, c.gates.size(), 2):
			var g: Array = c.gates[i]
			var out := Vector2(-g[3], g[2])
			var turn := Basis(Vector3.UP, atan2(-g[2], -g[3]))
			for s: float in [-1.0, 1.0]:
				var wide := SIDE[0] if slalom else SIDE[1]
				var tall := 1.95 if slalom else 2.5
				var feet := []
				for q: float in [0.0, wide]:
					feet.append(mountain.on(g[0] + out.x * s * (c.half + q), g[1] + out.y * s * (c.half + q)))
				for n in 2:
					var high := 0.62 if slalom and n == 0 else tall
					Crowd._bone(st, feet[n] - Vector3(0, 0.3, 0), feet[n] + Vector3(0, 0.14, 0), 0.045, 0.045, Color("23272e"))
					Crowd._bone(st, feet[n] + Vector3(0, 0.14, 0), feet[n] + Vector3(0, high, 0), 0.036, 0.032, color)
				# the cloth's corners: by the inner pole below and above, by the outer one above and below
				var low := 0.42 if slalom else 0.95
				var at := [feet[0] + Vector3(0, low, 0), feet[0] + Vector3(0, 0.58 if slalom else tall - 0.12, 0),
					feet[1] + Vector3(0, tall - 0.08 if slalom else tall - 0.12, 0), feet[1] + Vector3(0, low, 0)]
				_cloth(cloth, at, turn * Vector3.BACK, s > 0.0, color, Color("f7f5f0"))
		for part: Array in [[st, 0.25], [cloth, 0.50]]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0].commit()
			var m := Resort._painted()
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = part[1]        # the sun comes through it
			mi.material_override = m
			mi.visibility_range_end = 1100.0        # (to the middle of the run) from further off they are dots, and there are hundreds
			add_child(mi)


## A stretched cloth between four corners (inner low, inner high, outer high, outer low), a white band across it, and
## bellied a little by the wind.
static func _cloth(st: SurfaceTool, at: Array, back: Vector3, right: bool, color: Color, band: Color) -> void:
	const N := 4
	const ROWS := [0.0, 0.5, 0.667, 1.0]       # the band is the middle one
	var place := func(u: float, v: float) -> Vector3:
		return at[0].lerp(at[3], u).lerp(at[1].lerp(at[2], u), v) + back * (0.16 * sin(u * PI) * sin(v * PI))
	for i in N:
		for j in 3:
			st.set_color(band if j == 1 else color)
			st.set_normal(back)
			var q := [place.call(float(i) / N, ROWS[j]), place.call((i + 1.0) / N, ROWS[j]), place.call((i + 1.0) / N, ROWS[j + 1]), place.call(float(i) / N, ROWS[j + 1])]
			for n in [0, 1, 2, 0, 2, 3] if right else [0, 2, 1, 0, 3, 2]:
				st.add_vertex(q[n])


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
			if mountain.ground(p.x, p.y).r < 0.3 and not _on_another(c.name, p, 3.0) and (net.is_empty() or net[-1].distance_to(p) > 1.5):
				net.append(p)
		if net.size() < 3:
			continue
		var out := PackedVector2Array()
		for p in net:
			out.append((c.line[i + 1] - c.line[i]).normalized().orthogonal() * s)
		for kept in mountain.needed(net, out):
			nets.append(kept)
			mountain.fence(kept, 6.0)
			_net(st, kept)
	if not nets.is_empty():
		_hang(st, Color("2f55c8"))


## The nets outside the bends of the hard runs, where rock or a precipice waits: red, and whoever ends in one is down.
func _bend_nets() -> void:
	var all_: Array[PackedVector2Array] = []
	for l: Array in mountain.info.nets:
		all_.append(PackedVector2Array(l.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))))
	_hang_all(all_, Color("d8432f"))


## Netting hung on posts, no two stretches alike (Guillaume, 2026-12-29: "I want net sagging to be less uniform"): posts
## stand closer or further apart and lean, at some the cloth has slid down; here it is still nearly tight, there it hangs
## to the knee, lowest nearer to one of its posts, and it bellies out one way or the other and heaps up at the foot.
func _net(st: SurfaceTool, net: PackedVector2Array) -> void:
	const PARTS := 6
	var long := 0.0
	for k in net.size() - 1:
		long += net[k].distance_to(net[k + 1])
	var at := func(s: float) -> Vector2:
		for k in net.size() - 1:
			var piece := net[k].distance_to(net[k + 1])
			if s <= piece or k == net.size() - 2:
				return net[k].lerp(net[k + 1], clampf(s / maxf(piece, 0.01), 0.0, 1.0))
			s -= piece
		return net[0]
	var side := (net[-1] - net[0]).normalized().orthogonal()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(net[0].round())
	var tired := rng.randf()                  # how long this piece has hung there
	var posts := [0.0]
	while long - posts[-1] > 5.2:
		posts.append(posts[-1] + rng.randf_range(2.1, 4.4))
	posts.append(long)
	var hung := []                            # at each post: how high the cloth is tied, and how the post leans
	for i in posts.size():
		var slid := rng.randf() < 0.12 + 0.20 * tired and i > 0 and i < posts.size() - 1
		hung.append([rng.randf_range(0.75, 1.15) if slid else rng.randf_range(1.42, 1.62), Vector2(rng.randfn(0.0, 0.10), rng.randfn(0.0, 0.14)).limit_length(0.34)])
	for bay in posts.size():
		var foot: Vector2 = at.call(posts[bay])
		var p := mountain.on(foot.x, foot.y) - Vector3(0, 0.2, 0)
		var lean: Vector2 = hung[bay][1]
		var tip := p + Vector3(side.x * lean.y - side.y * lean.x, 1.85 + 0.12 * lean.x, side.y * lean.y + side.x * lean.x)
		st.set_color(Color(0, 1, 0))
		for way: Vector3 in [Vector3(-side.y, 0, side.x), Vector3(side.x, 0, side.y)]:
			for v: Array in [[p, -1.0], [p, 1.0], [tip, 1.0], [p, -1.0], [tip, 1.0], [tip, -1.0]]:
				st.set_uv(Vector2.ZERO)
				st.set_normal(way * v[1])
				st.add_vertex(v[0] + way * v[1] * 0.022)
		if bay == posts.size() - 1:
			break
		var wide: float = posts[bay + 1] - posts[bay]
		var droop := (0.04 + 1.0 * pow(rng.randf(), 1.6 - 0.8 * tired)) * clampf(wide / 3.2, 0.6, 1.25)
		var low := rng.randf_range(0.28, 0.72)                 # where along it hangs lowest
		var belly := rng.randf_range(0.05, 0.50) * (1.0 if rng.randf() < 0.65 else -1.0)
		var foot_out := rng.randf_range(0.2, 1.0)
		var rows := []
		for k in PARTS + 1:
			var u := float(k) / PARTS
			var v := u / low * 0.5 if u < low else 0.5 + (u - low) / (1.0 - low) * 0.5
			var slack := 4.0 * v * (1.0 - v)
			var s: float = posts[bay] + wide * u
			var q: Vector2 = at.call(s)
			var on_ := mountain.on(q.x, q.y)
			var tied := lerpf(hung[bay][0], hung[bay + 1][0], u)
			var tilt: Vector2 = hung[bay][1].lerp(hung[bay + 1][1], u)
			var out := Vector3(side.x, 0, side.y) * belly * slack
			var over := Vector3(side.x, 0, side.y) * tilt.y * tied / 1.65 + Vector3(-side.y, 0, side.x) * tilt.x * tied / 1.65
			var top := maxf(tied - droop * slack, 0.34)
			rows.append([on_ + out * foot_out + Vector3(0, 0.02, 0), on_ + over * 0.45 + out + Vector3(0, top * 0.44, 0), on_ + over + out * 0.25 + Vector3(0, top, 0), slack, s / 1.2])
		st.set_normal(Vector3.ZERO)
		for k in PARTS:
			for r in 2:
				for v: Array in [[k, r], [k + 1, r], [k + 1, r + 1], [k, r], [k + 1, r + 1], [k, r + 1]]:
					var c: Array = rows[v[0]]
					st.set_color(Color(c[3], 0, 0))
					st.set_uv(Vector2(c[4], v[1] * 0.5))
					st.add_vertex(c[v[1]])


var _net_paint := {}                  # colour -> material
var _pushed := Vector3.ZERO           # how far a net is pushed, and which way
var _pushed_v := Vector3.ZERO


func _hang(st: SurfaceTool, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if not _net_paint.has(color):
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = NET_SHADER
		m.set_shader_parameter("color", color)
		_net_paint[color] = m
	mi.material_override = _net_paint[color]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	add_child(mi)


## The netting goes with whoever hangs in it, and swings on for a moment after.
func sag(r: Rider, dt: float) -> void:
	if not r.net.is_empty() and r.net_in > 0.0:
		_pushed = Vector3(r.net_out.x, 0, r.net_out.y) * (r.net_in + 0.25)
		_pushed_v = Vector3.ZERO
		for m: ShaderMaterial in _net_paint.values():
			m.set_shader_parameter("push_at", Vector3(r.pos.x, r.pos.y + 0.8, r.pos.z) - Vector3(r.net_out.x, 0, r.net_out.y) * r.net_in)
	elif _pushed != Vector3.ZERO:
		_pushed_v += (-_pushed * 60.0 - _pushed_v * 3.0) * minf(dt, 0.03)
		_pushed += _pushed_v * minf(dt, 0.03)
		if _pushed.length() < 0.01 and _pushed_v.length() < 0.1:
			_pushed = Vector3.ZERO
	else:
		return
	for m: ShaderMaterial in _net_paint.values():
		m.set_shader_parameter("push_by", _pushed)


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
	for l: Array in [[i.park.line, i.park.jumps, 8.0], [i.line.line, i.line.jumps, 8.0], [i.big_air.line, [i.big_air.jump], 9.0]]:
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

static func _downhill(line: Array) -> Vector2:
	return (Vector2(line[1][0], line[1][1]) - Vector2(line[0][0], line[0][1])).normalized()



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


## Where a flight ends: rings of cloth pegged on the snow, streamers round them, and a windsock.
func _target(c: One) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color("f7f4ec")
	var from := 0.0
	for i in RINGS.size():
		var to: float = RINGS[i][0]
		for band: Array in ([[0.0, 2.0, white], [2.0, to, FLAG]] if i == 0 else [[from, to - (to - from) * 0.45, white], [to - (to - from) * 0.45, to, FLAG]]):
			_ring(st, c.finish, band[0], band[1], band[2])
		from = to
	for k in 12:
		var q := Vector2(c.finish.x, c.finish.z) + Vector2.from_angle(k * TAU / 12.0) * (from + 1.5)
		var p := mountain.on(q.x, q.y)
		Resort.box(st, p + Vector3(0, 1.4, 0), Vector3(0.09, 3.4, 0.09), Color("e9edf2"))
		_feather(st, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.3, 0)), FLAG if k % 2 else GOLD)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Resort._painted()
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.visibility_range_end = 1500.0
	add_child(mi)


func _ring(st: SurfaceTool, mid: Vector3, a: float, b: float, color: Color) -> void:
	st.set_normal(Vector3.UP)
	for k in 96:
		var p := []
		for q: Array in [[a, k], [b, k], [b, k + 1], [a, k + 1]]:
			var d := Vector2.from_angle(q[1] * TAU / 96.0) * float(q[0])
			p.append(mountain.on(mid.x + d.x, mid.z + d.y) + Vector3(0, 0.12, 0))
		for i: int in [0, 1, 2, 0, 2, 3]:
			var there := Vector2(p[i].x, p[i].z)
			var seam := 0.94 if k % 8 == 0 else 1.0
			st.set_color((color * seam).lerp(color * Color(0.52, 0.58, 0.80) * seam, 1.0 - mountain.sunny(there.x, there.y)))      # in the shade of the hills with the snow round it
			st.add_vertex(p[i])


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
