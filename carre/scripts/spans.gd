class_name Spans
extends Node3D
## What lets one run go over another (Guillaume, 2026-12-29: "slopes one above the other, bridges, tunnels"): bridges, tunnels under
## a mound of snow, and the gallery that keeps the snow of the slope above off a run cut into a flank. `bake.over` digs the
## lower run down and writes where the deck lies (info.decks); `Mountain.level` tells who is up on it from who is under it.

const ROOF := 5.6                     # m free under it
const STONE := Color("8d8a86")
const BEAM := Color("5d4634")
const RAIL := Color("d9dee3")
const LAMP := Color("fff0c4")

const SHADE := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
void fragment() {
	ALBEDO = vec3(0.30, 0.34, 0.55);
	ALPHA = 0.5 * smoothstep(1.0, 0.35, length(UV * 2.0 - 1.0));
}
"""

var mountain: Mountain
var _shade := MeshInstance3D.new()    # the rider's own shadow up there: the one on the snow falls on the ground below


func setup(m: Mountain, snow: Material) -> void:
	mountain = m
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.9, 2.6)
	_shade.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADE
	_shade.material_override = mat
	_shade.visible = false
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade)
	for d: Dictionary in m.info.get("decks", []):
		_top(d, snow)
		_under(d)
		if d.upper != "":
			_name(d)


func tick(p: Vector3, to_sun: Vector3) -> void:
	var y := mountain.deck_at(p.x, p.z)
	_shade.visible = not is_nan(y) and p.y > y - 2.0
	if _shade.visible:
		var off := Vector3(-to_sun.x, 0, -to_sun.z).normalized()
		_shade.transform = Transform3D(Basis(Vector3.UP, atan2(off.x, off.z)), Vector3(p.x, y + 0.09, p.z) + off * (0.7 + (p.y - y) * 0.8))


static func _p(q: Array, col: Array, lift := 0.0) -> Vector3:
	return Vector3(q[0] + q[3] * col[0], q[2] + col[1] + lift, q[1] + q[4] * col[0])


## The same for its snow, above the ground wherever that comes up a little higher.
func _over(q: Array, col: Array) -> Vector3:
	var p := _p(q, col, 0.03)
	var more := mountain._wide(p.x, p.z) + 0.05 - p.y
	return p + Vector3(0, more if more > 0.0 and more < 0.8 else 0.0, 0)


## The snow on it, from edge to edge.
func _top(d: Dictionary, snow: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := []
	for i in d.cols.size() - 1:                    # a point every 3 m across too, with a soft hump
		var a: Array = d.cols[i]
		var b: Array = d.cols[i + 1]
		var n := maxi(ceili(absf(b[0] - a[0]) / 3.0), 1)
		for k in n:
			cols.append([lerpf(a[0], b[0], float(k) / n), lerpf(a[1], b[1], float(k) / n)])
	cols.append(d.cols[-1])
	st.set_color(Color(1, 1, 1))
	# a tongue of snow over the joint at both ends, or the shade under it shows as a line across the run
	var rows: Array = d.line.duplicate()
	for e in 2:
		var a: Array = d.line[0 if e == 0 else -1]
		var b: Array = d.line[1 if e == 0 else -2]
		var on := (Vector2(a[0], a[1]) - Vector2(b[0], b[1])).normalized() * 1.6
		var q: Array = a.duplicate()
		q[0] += on.x
		q[1] += on.y
		var ground := mountain._wide(q[0], q[1])
		q[2] = minf(a[2] + (a[2] - b[2]) / maxf(Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])), 0.1) * 1.6, ground) - 0.05
		if d.kind != "gallery":
			rows.insert(0 if e == 0 else rows.size(), q)
	var gone := 0.0
	var all := 0.0
	for i in rows.size() - 1:
		all += Vector2(rows[i][0], rows[i][1]).distance_to(Vector2(rows[i + 1][0], rows[i + 1][1]))
	for i in rows.size() - 1:
		var long := Vector2(rows[i][0], rows[i][1]).distance_to(Vector2(rows[i + 1][0], rows[i + 1][1]))
		for k in cols.size() - 1:
			var a := _over(rows[i], cols[k])
			var b := _over(rows[i], cols[k + 1])
			var c := _over(rows[i + 1], cols[k + 1])
			var e := _over(rows[i + 1], cols[k])
			var on := {a: Vector2(cols[k][0], gone), b: Vector2(cols[k + 1][0], gone), c: Vector2(cols[k + 1][0], gone + long), e: Vector2(cols[k][0], gone + long)}
			for t: Array in [[a, b, c], [a, c, e]]:
				var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
				if n.y < 0.0:
					t = [t[0], t[2], t[1]]
					n = -n
				for v: Vector3 in t:
					st.set_normal(n)
					st.set_uv(on[v])
					st.set_color(Color(1, 1, clampf(minf(on[v].y, all - on[v].y) / 9.0, 0.0, 1.0)))
					st.add_vertex(v)
		gone += long
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = snow
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _under(d: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tunnel: bool = d.kind == "tunnel"
	var at := Vector2(d.at[0], d.at[1])
	var way := Vector2(d.at[2], d.at[3])           # of the run below
	var out := way.orthogonal()
	var half: float = d.half
	# under both edges: a beam, or the face of the tunnel, with an arch; and a rail with a net over it
	for e: float in [0.0, 1.0]:
		var col: Array = d.cols[0 if e == 0.0 else d.cols.size() - 1]
		var thick := 1.1
		for i in d.line.size() - 1:
			var a := _p(d.line[i], col)
			var b := _p(d.line[i + 1], col)
			var low := []
			for p: Vector3 in [a, b]:
				if tunnel:                             # the arch: it comes down to the wall on both sides
					var x := absf((Vector2(p.x, p.z) - at).dot(out)) / (half + 3.0)
					var floor_ := mountain.height(p.x, p.z) if x < 1.0 else 0.0
					low.append((floor_ + ROOF * sqrt(maxf(1.0 - x * x * 0.72, 0.0)) if x < 1.0 else p.y - 12.0))
				else:
					low.append(p.y - thick)
			_wall(st, a + Vector3(0, 0.25, 0), b + Vector3(0, 0.25, 0), low[0], low[1], BEAM if d.kind == "bridge" else STONE)
			if tunnel and absf((Vector2(a.x, a.z) - at).dot(out)) < half + 3.0:      # its rim, in lighter stone
				_wall(st, Vector3(a.x, low[0] + 0.55, a.z) + _aside(d.line[i], col) * 0.12, Vector3(b.x, low[1] + 0.55, b.z) + _aside(d.line[i + 1], col) * 0.12, low[0], low[1], STONE.lightened(0.25))
			if d.upper != "":
				_rail(st, a, b, i % 2 == 0)
	# the ceiling, seen from below
	for i in d.line.size() - 1:
		for k in d.cols.size() - 1:
			var q := []
			for w: Array in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var p := _p(d.line[w[0]], d.cols[w[1]], -1.1)
				if tunnel:
					p.y = minf(p.y, mountain.height(p.x, p.z) + ROOF + 0.2)
				q.append(p)
			var dark := STONE.darkened(0.45) if d.kind == "gallery" else BEAM.darkened(0.35)
			Resort.quad(st, q[0], q[1], q[2], q[3], dark)
			Resort.quad(st, q[3], q[2], q[1], q[0], dark)
			if d.kind != "tunnel" and i % 2 == 0:         # beams from side to side
				var to: Vector3 = (q[3] - q[0]).normalized() * 0.6
				var drop := Vector3(0, -0.6, 0)
				var c := STONE.darkened(0.15) if d.kind == "gallery" else BEAM
				_wall(st, q[0], q[1], q[0].y - 0.6, q[1].y - 0.6, c)
				_wall(st, q[0] + to, q[1] + to, q[0].y + to.y - 0.6, q[1].y + to.y - 0.6, c)
				Resort.quad(st, q[0] + drop, q[1] + drop, q[1] + to + drop, q[0] + to + drop, c.lightened(0.1))
				Resort.quad(st, q[0] + to + drop, q[1] + to + drop, q[1] + drop, q[0] + drop, c.lightened(0.1))
	# the walls of the cutting, under it and tapering away before and behind it
	var deep: float = absf(d.cols[0][0]) / maxf(absf(Vector2(d.line[0][3], d.line[0][4]).dot(way)), 0.5)
	for s: float in [-1.0, 1.0]:
		if d.kind == "gallery":
			break
		var last := []
		var t := -deep - 6.0
		while t <= deep + 6.01:
			var w := at + way * t + out * s * (half + 2.9)
			var top := mountain.height(w.x + out.x * s * 4.5, w.y + out.y * s * 4.5) + 0.35
			var foot := mountain.height(at.x + way.x * t + out.x * s * half, at.y + way.y * t + out.y * s * half) - 0.8
			if absf(t) < deep + 5.0:
				for by: float in [0.0, -2.5, 2.5, -5.0, 5.0]:          # nowhere up through the snow on it, nor beside its edge
					var roof := mountain.deck_at(w.x + way.x * by, w.y + way.y * by)
					top = minf(top, roof - 0.5) if not is_nan(roof) else top
			var now := [Vector3(w.x, maxf(top, foot + 0.2), w.y), foot]
			if last:
				_wall(st, last[0], now[0], last[1], now[1], STONE.darkened(0.12 if int(t / 3.0) % 2 == 0 else 0.2))
			last = now
			t += 3.0
		if tunnel:                                     # lamps along it, and beams from wall to wall
			for i in range(-3, 4):
				var c := at + way * i * deep / 3.4 + out * s * (half * 0.45)
				Resort.box(st, Vector3.ZERO, Vector3(2.6, 0.16, 0.5), LAMP, _hung(c, out * 1.4))
				if s > 0.0 and i < 3:
					Resort.box(st, Vector3.ZERO, Vector3(half * 2.0 + 5.6, 0.5, 0.7), STONE.darkened(0.25), _hung(at + way * (i + 0.5) * deep / 3.4, out * (half + 2.8)))
	if d.kind == "gallery":
		_pillars(st, d)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Picnics.paint()
	mi.visibility_range_end = 1500.0
	mi.add_to_group("built")
	add_child(mi)


## Under the ceiling of a tunnel, `half` a thing's half length: tipped the way the snow above it is, so that no end of it comes out on top.
func _hung(p: Vector2, half: Vector2) -> Transform3D:
	var y := mountain.height(p.x, p.y) + ROOF
	var ends := []
	for k: float in [-1.0, 1.0]:
		var q := p + half * k
		var roof := mountain.deck_at(q.x, q.y)
		ends.append(Vector3(q.x, y if is_nan(roof) else minf(y, roof - 1.25), q.y))
	var along: Vector3 = (ends[1] - ends[0]).normalized()
	var ahead := Vector3(-along.z, 0, along.x).normalized()
	return Transform3D(Basis(along, ahead.cross(along), ahead), (ends[0] + ends[1]) * 0.5)


static func _aside(q: Array, col: Array) -> Vector3:
	return Vector3(q[3], 0, q[4]) * signf(col[0])


## A stretch of wall seen from both sides.
static func _wall(st: SurfaceTool, a: Vector3, b: Vector3, la: float, lb: float, c: Color) -> void:
	var a2 := Vector3(a.x, la, a.z)
	var b2 := Vector3(b.x, lb, b.z)
	Resort.quad(st, a, b, b2, a2, c)
	Resort.quad(st, b, a, a2, b2, c)


func _rail(st: SurfaceTool, a: Vector3, b: Vector3, post: bool) -> void:
	if post:
		Resort.box(st, a + Vector3(0, 0.7, 0), Vector3(0.12, 1.7, 0.12), RAIL)
	for h: float in [0.55, 0.95, 1.4]:
		_wall(st, a + Vector3(0, h + 0.05, 0), b + Vector3(0, h + 0.05, 0), a.y + h - 0.05, b.y + h - 0.05, Color("e0592a") if h < 1.0 else RAIL)


## The open side of a gallery: a pillar every so often, the light falls in between them.
func _pillars(st: SurfaceTool, d: Dictionary) -> void:
	var col: Array = d.cols[0 if d.cols[0][1] < d.cols[-1][1] else -1]
	for i in range(0, d.line.size(), 2):
		var p := _p(d.line[i], col)
		var q: Array = d.line[i]
		var foot := p - _aside(q, col) * 0.7
		var y := mountain.height(foot.x, foot.z)
		var t := Transform3D(Basis(Vector3.UP, atan2(q[3], q[4])), Vector3(foot.x, 0, foot.z))
		Resort.box(st, Vector3(0, (p.y - 0.5 + y - 2.0) * 0.5, 0), Vector3(0.7, p.y - 0.5 - y + 2.0, 0.8), STONE.lightened(0.1), t)
		mountain.block(foot.x, foot.z, 1000.45)


## The name of the run above, on the beam, for whoever comes from up the hill.
func _name(d: Dictionary) -> void:
	var way := Vector2(d.at[2], d.at[3])
	var mid: Array = d.line[d.line.size() / 2]
	var e: Array = d.cols[0] if Vector2(mid[3], mid[4]).dot(way) * d.cols[0][0] < 0.0 else d.cols[-1]
	var p := _p(mid, e, 0.75) + _aside(mid, e) * 0.25
	var l := Label3D.new()
	l.text = " " + d.upper.to_upper() + " "
	l.font = UI.font(800)
	l.font_size = 96
	l.pixel_size = 0.0085
	l.outline_size = 26
	l.modulate = Color.WHITE
	l.outline_modulate = Resort.COLORS[mountain.info.pistes.filter(func(q: Dictionary) -> bool: return q.name == d.upper)[0].color]
	var a := _aside(mid, e)
	l.transform = Transform3D(Basis(Vector3.UP, atan2(a.x, a.z)), p)
	l.visibility_range_end = 260.0
	add_child(l)
