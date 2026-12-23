class_name Scenery
extends RefCounted
## A circuit's surroundings in the rich look (themes with "rich": Harbour Hook, 2026-12-23. Guillaume, after
## a first pass with only new light: "We are still very far from the style of the other game, please keep
## iterating", the other game being Circuit Superstars). Everything is built here in code, original shapes:
## steel barriers on timber posts, woods of shaggy trees, rocks, hay bales, tufts of dry grass, flowers.
## View3D calls build() in place of its tyre walls and simple trees. Woods are MultiMeshes in squares of
## CELL metres, so only the ones in view are drawn.

const CELL := 48.0
const RAIL_H := 1.15
const REACH := 46.0  # how far from the road anything is planted: past that it is never seen
const FAR := 1e6
# the race camera at racing speed (View3D._place_camera, World.update_camera): metres behind the car, up
const EYE_BACK := 36.0
const EYE_H := 62.0

var world: World
var view: View3D
var rng := RandomNumberGenerator.new()
var _road: PackedVector2Array = []  # the centreline every few metres
var _dir: PackedVector2Array = []
var _near := {}  # cells of NEAR metres -> distance to the centreline, close to the road only
const NEAR := 3.0


static func build(v: View3D) -> void:
	var s := Scenery.new()
	s.view = v
	s.world = v.world
	s.rng.seed = hash(v.world.track.def.id) + 41
	s._map_road()
	s._barriers()
	s._tyre_stacks()
	s._plant()


## Distance to the centreline on a coarse grid: planting asks for it thousands of times.
func _map_road() -> void:
	var t := world.track
	var step := maxi(1, roundi(6.0 / t.ds))
	var r := ceili((t.wall + 9.0) / NEAR)
	for i in range(0, t.n, step):
		var p := t.pos(i, 0.0)
		_road.append(p)
		_dir.append(Vector2(t.tx[i], t.ty[i]))
		var c := Vector2i((p / NEAR).floor())
		for y in range(c.y - r, c.y + r + 1):
			for x in range(c.x - r, c.x + r + 1):
				var k := Vector2i(x, y)
				var d := p.distance_to((Vector2(k) + Vector2(0.5, 0.5)) * NEAR)
				if d < _near.get(k, FAR):
					_near[k] = d


func _off_road(p: Vector2) -> float:
	return _near.get(Vector2i((p / NEAR).floor()), FAR)


## Whether something r metres round and h up at p would cover road in the race camera's picture.
func _hides_road(p: Vector2, h: float, r: float) -> bool:
	var t := world.track
	for k in range(0, _road.size(), 2):
		var to := p - _road[k]
		if absf(to.x) > 80.0 or absf(to.y) > 80.0:
			continue
		var ahead := to.dot(_dir[k])
		if ahead < -25.0 or ahead > 75.0 or absf(to.cross(_dir[k])) > 45.0:
			continue
		var eye := _road[k] - _dir[k] * EYE_BACK
		if _off_road(eye + (p - eye) * EYE_H / (EYE_H - h)) < t.half + r * 0.8:
			return true
	return false


# ---------------------------------------------------------------------------------------
# Building blocks: facets that always face out from `inside`

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		n = -n
		var q := b
		b = c
		c = q
		var qc := cb
		cb = cc
		cc = qc
	st.set_normal(n.normalized())
	for v in [[a, ca], [c, cc], [b, cb]]:  # clockwise is Godot's front
		st.set_color(v[1])
		st.add_vertex(v[0])


static func box(st: SurfaceTool, mid: Vector3, along: Vector3, across: Vector3, up: Vector3, col: Color, top: Color) -> void:
	for f in [[along, across, up], [across, up, along], [up, along, across]]:
		for sg in [-1.0, 1.0]:
			var m: Vector3 = mid + f[0] * sg
			var q := [m - f[1] - f[2], m + f[1] - f[2], m + f[1] + f[2], m - f[1] + f[2]]
			var c: Color = top if f[0] == up and sg > 0.0 else col
			tri(st, q[0], q[1], q[2], mid, c, c, c)
			tri(st, q[0], q[2], q[3], mid, c, c, c)


## A lumpy ball (an icosahedron cut once), its colours from `low` at the bottom to `high` on top.
func _blob(st: SurfaceTool, mid: Vector3, r: Vector3, rough: float, low: Color, high: Color) -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
		Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	var moved := {}
	var at := func(d: Vector3) -> Vector3:
		var k := Vector3i(d * 100.0)
		if not moved.has(k):
			moved[k] = turn * d * r * (1.0 + rng.randf_range(-rough, rough)) + mid
		return moved[k]
	var tint := func(d: Vector3) -> Color: return low.lerp(high, clampf(d.y * 0.6 + 0.5, 0.0, 1.0))
	for f in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		var a: Vector3 = v[f[0]].normalized()
		var b: Vector3 = v[f[1]].normalized()
		var c: Vector3 = v[f[2]].normalized()
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		for q in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			tri(st, at.call(q[0]), at.call(q[1]), at.call(q[2]), mid, tint.call(q[0]), tint.call(q[1]), tint.call(q[2]))


static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# ---------------------------------------------------------------------------------------
# Along the road

## Two steel beams on timber posts, where the tyre walls stand on the other circuits.
func _barriers() -> void:
	var t := world.track
	var st := _new_st()
	var steel := Color("#a9a6bd")
	var bright := Color("#d5d0dc")
	var wood := Color("#7c3f36")
	var step := maxi(1, roundi(2.2 / t.ds))
	for sg in [-1.0, 1.0]:
		var run := 0.0
		for i in range(0, t.n, step):
			var j := mini(i + step, t.n) % t.n
			if t.over[i] != 0 or t.over[j] != 0 or t.hgt[i] != 0.0 or t.hgt[j] != 0.0:
				continue
			var a := t.pos(i, sg * t.wall_at[i])
			var b := t.pos(j, sg * t.wall_at[j])
			var oa := (t.pos(i, sg) - t.pos(i, 0.0)).normalized()
			var ob := (t.pos(j, sg) - t.pos(j, 0.0)).normalized()
			for h: Vector2 in [Vector2(0.3, 0.58), Vector2(0.76, 1.04)]:
				var f0 := View3D.v3(a, h.x)
				var f1 := View3D.v3(b, h.x)
				var g0 := View3D.v3(a + oa * 0.05, h.y)
				var g1 := View3D.v3(b + ob * 0.05, h.y)
				var t0 := View3D.v3(a + oa * 0.46, h.y)
				var t1 := View3D.v3(b + ob * 0.46, h.y)
				var k0 := View3D.v3(a + oa * 0.46, h.x)
				var k1 := View3D.v3(b + ob * 0.46, h.x)
				var mid := (f0 + t1) * 0.5
				for q in [[f0, f1, g1, g0, steel], [g0, g1, t1, t0, bright], [t0, t1, k1, k0, steel]]:
					tri(st, q[0], q[1], q[2], mid, q[4], q[4], q[4])
					tri(st, q[0], q[2], q[3], mid, q[4], q[4], q[4])
			run += a.distance_to(b)
			if run >= 4.2:
				run = 0.0
				var al := View3D.v3((b - a).normalized() * 0.24, 0.0)
				box(st, View3D.v3(b + ob * 0.66, RAIL_H * 0.5), al, View3D.v3(ob * 0.24, 0.0), Vector3(0, RAIL_H * 0.5, 0), wood, wood.lightened(0.16))
	view._mesh_node(st, View3D.vcol_mat())


## Painted tyre stacks behind the barrier on the outside of the slower corners.
func _tyre_stacks() -> void:
	var t := world.track
	var st := _new_st()
	for k in t.corners:
		if int(k[4]) < 2:
			continue
		var side: float = -float(k[2])
		var span := roundi(34.0 / t.ds)
		var every := maxi(1, roundi(2.0 / t.ds))
		var n := 0
		for m in range(-span / 3, span, every):
			var i: int = (int(k[1]) + m + t.n) % t.n
			n += 1
			if t.over[i] != 0 or t.hgt[i] != 0.0:
				continue
			var p := t.pos(i, side * (t.wall_at[i] + 1.5))
			if _off_road(p) < t.wall - 1.0:
				continue
			var out := (t.pos(i, side) - t.pos(i, 0.0)).normalized()
			var al := out.orthogonal()
			var col := Color("#ece6df") if (n / 2) % 2 == 0 else Color("#2f7d58")
			for q in 2:
				box(st, View3D.v3(p + out * 0.0, 0.32 + q * 0.62), View3D.v3(al * 0.95, 0.0), View3D.v3(out * (0.62 - q * 0.06), 0.0), Vector3(0, 0.28, 0), col.darkened(0.12), col)
	view._mesh_node(st, View3D.vcol_mat())


# ---------------------------------------------------------------------------------------
# The woods and everything on the grass

## A broad tree: a crown of lumpy balls with leaf sprays standing out all over it. About 1 m = 1 m, 9 m tall.
func _tree(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	var bark := Color("#6a4038")
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		for q in [[d0 * 0.55, d1 * 0.55, d1 * 0.3 + Vector3.UP * 6.0], [d0 * 0.55, d1 * 0.3 + Vector3.UP * 6.0, d0 * 0.3 + Vector3.UP * 6.0]]:
			tri(st, q[0], q[1], q[2], Vector3(0, 3, 0), bark, bark, bark)
	var balls := [[Vector3(0, 7.6, 0), 2.5]]
	for k in 6:
		var a := TAU * k / 6.0 + rng.randf_range(-0.3, 0.3)
		balls.append([Vector3(cos(a) * 2.3, rng.randf_range(5.2, 6.6), sin(a) * 2.3), rng.randf_range(1.5, 2.1)])
	for b in balls:
		var r: float = b[1]
		var lift: float = (b[0].y - 5.0) / 3.5
		var lo := low.lerp(high, lift * 0.35)
		var hi := low.lerp(high, 0.55 + lift * 0.45)
		_blob(st, b[0], Vector3(r, r * 0.85, r), 0.13, lo, hi)
		for k in 26:
			var d := Vector3(rng.randfn(), rng.randf_range(-0.5, 1.4), rng.randfn()).normalized()
			_spray(st, b[0] + d * r * Vector3(1, 0.85, 1) * 0.93, d, rng.randf_range(0.45, 0.85), lo.lerp(hi, clampf(d.y * 0.6 + 0.55, 0.0, 1.0)))
	return st.commit()


## One spray of leaves: a small three-pointed fan standing out from the crown.
func _spray(st: SurfaceTool, p: Vector3, d: Vector3, s: float, col: Color) -> void:
	var a := d.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
	var b := d.cross(a)
	var c := col.lightened(rng.randf_range(0.0, 0.1))
	for k in 3:
		var w := TAU * k / 3.0
		var o := a * cos(w) + b * sin(w)
		var tip := p + (o * 0.95 + d * 0.45) * s
		var wide := d.cross(o) * s * 0.42
		tri(st, p + wide, p - wide, tip, p - d * s * 2.0, col, col, c)


## A shaggy conifer: skirts of drooping points, wide at the bottom. 10 m tall.
func _conifer(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	var bark := Color("#6a4038")
	box(st, Vector3(0, 0.9, 0), Vector3(0.3, 0, 0), Vector3(0, 0, 0.3), Vector3(0, 0.9, 0), bark, bark)
	for k in 6:
		var y := 1.3 + k * 1.42
		var r := 3.0 * (1.0 - k / 6.6)
		var top := Vector3(0, y + 2.1, 0)
		var c0 := low.lerp(high, k / 8.0)
		var c1 := low.lerp(high, 0.35 + k / 9.0)
		var n := 9
		var turn := rng.randf() * TAU
		for q in n:
			var a := turn + TAU * q / n
			var half := PI / n
			var tip := Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.88, 1.12) + Vector3(0, y - 0.35, 0)
			var l := Vector3(cos(a - half), 0, sin(a - half)) * r * 0.62 + Vector3(0, y + 0.35, 0)
			var rr := Vector3(cos(a + half), 0, sin(a + half)) * r * 0.62 + Vector3(0, y + 0.35, 0)
			var core := Vector3(0, y - 1.0, 0)
			tri(st, top, l, tip, core, c0, c0, c1)
			tri(st, top, tip, rr, core, c0, c1, c0)
	return st.commit()


## What a broad tree's shadow is made of: flat leaf clusters where its crown is, thinning out to the edge,
## so the shadow has a broken rim and flecks of sun in it (a crown of balls throws a plain blot).
func _leaves() -> Mesh:
	var st := _new_st()
	for k in 62:
		var a := rng.randf() * TAU
		var c := Vector3(cos(a), 0, sin(a)) * 4.6 * pow(rng.randf(), 0.62) + Vector3(0, rng.randf_range(5.6, 8.2), 0)
		var s := rng.randf_range(0.4, 1.1)
		var turn := rng.randf() * TAU
		for q in 5:
			var a0 := turn + TAU * q / 5.0
			var a1 := a0 + TAU / 5.0
			tri(st, c, c + Vector3(cos(a0), 0, sin(a0)) * s, c + Vector3(cos(a1), 0, sin(a1)) * s, c - Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE)
	return st.commit()


func _rock() -> Mesh:
	var st := _new_st()
	_blob(st, Vector3(0, 0.25, 0), Vector3(1.3, 0.85, 1.0), 0.16, Color("#5d5a6c"), Color("#a39aa0"))
	_blob(st, Vector3(1.2, 0.1, 0.5), Vector3(0.75, 0.5, 0.7), 0.16, Color("#5d5a6c"), Color("#988f98"))
	return st.commit()


## Dry grass: a dozen leaning yellow blades.
func _tuft() -> Mesh:
	var st := _new_st()
	for k in 12:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var foot := d * rng.randf_range(0.05, 0.35)
		var tip := foot + d * rng.randf_range(0.2, 0.55) + Vector3.UP * rng.randf_range(0.8, 1.35)
		var w := d.cross(Vector3.UP) * 0.1
		for sg in [-1.0, 1.0]:
			tri(st, foot - w, foot + w, tip, foot - d * sg, Color("#b08a3e"), Color("#b08a3e"), Color("#f2cf6a"))
	return st.commit()


func _flower(petals: Color) -> Mesh:
	var st := _new_st()
	var under := Vector3(0, -1, 0)
	for f in 3:
		var o := Vector3(rng.randf_range(-0.9, 0.9), 0.14, rng.randf_range(-0.9, 0.9))
		for k in 5:
			var a := TAU * k / 5.0 + f
			var l := Vector3(cos(a - 0.5), 0, sin(a - 0.5)) * 0.26
			var r := Vector3(cos(a + 0.5), 0, sin(a + 0.5)) * 0.26
			tri(st, o, o + l, o + r, under, petals, petals, petals)
			tri(st, o + Vector3(0, 0.02, 0), o + l * 0.4 + Vector3(0, 0.02, 0), o + r * 0.4 + Vector3(0, 0.02, 0), under, Color("#e8a13a"), Color("#e8a13a"), Color("#e8a13a"))
	return st.commit()


func _bales() -> Mesh:
	var st := _new_st()
	var straw := Color("#c08f45")
	var top := Color("#e2b563")
	for b in [Vector3(-0.85, 0.45, 0), Vector3(0.85, 0.45, 0.1), Vector3(0.05, 1.3, 0.05)]:
		box(st, b, Vector3(0.78, 0, 0), Vector3(0, 0, 0.5), Vector3(0, 0.42, 0), straw, top)
	return st.commit()


func _plant() -> void:
	var t := world.track
	var cols: Array = world.theme.props
	var deep: Color = cols[0]
	var kinds := {
		"tree": [_tree(deep.darkened(0.25), cols[2]), _tree(deep.darkened(0.3), cols[1]), _tree(deep.darkened(0.2), cols[2].lerp(Color("#c9b04f"), 0.25))],
		"red": [_tree(Color("#7d2f3c"), Color("#e06a4e"))],
		"pine": [_conifer(Color("#1d4a4a"), Color("#3f8a68")), _conifer(Color("#1f5148"), Color("#4c9569"))],
		"rock": [_rock(), _rock()], "tuft": [_tuft(), _tuft()], "flower": [_flower(Color("#f6efe6")), _flower(Color("#eec3c9"))], "bale": [_bales()], "leaves": [_leaves(), _leaves()],
	}
	var spots := {}  # [kind, variant, cell] -> transforms
	var put := func(kind: String, p: Vector2, s: float) -> void:
		var key := [kind, rng.randi() % kinds[kind].size(), Vector2i((p / CELL).floor())]
		if not spots.has(key):
			spots[key] = []
		spots[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s)), View3D.v3(p, 0.0)))
	var avoid: Array = world.props_node().avoid
	var boards := World.CornerSigns.spots(t)
	var stand: Node2D = world.stand_node()
	var free := func(p: Vector2, r: float) -> bool:
		if avoid.any(func(z: Array) -> bool: return p.distance_to(z[0]) < z[1] + r + 1.0):
			return false
		if boards.any(func(q: Vector2) -> bool: return p.distance_to(q) < r + 2.5):
			return false
		return not (stand and p.distance_to(stand.position) < 38.0)
	var lamps: Array = world.night.lamps if world.night else []
	var woods := FastNoiseLite.new()
	woods.seed = 7
	woods.frequency = 0.017
	# woods: a loose grid, thick in some places and open in others
	var b := world.bounds.grow(REACH)
	var gap := 6.2
	var to_sun := -(world.theme.get("sun", View3D.SUN) as Vector2).normalized()
	for y in range(floori(b.position.y / gap), ceili(b.end.y / gap)):
		for x in range(floori(b.position.x / gap), ceili(b.end.x / gap)):
			var p := (Vector2(x, y) + Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.1, 0.9))) * gap
			# thicker just behind the barrier on the sun's side: those trees shade the road
			var shades := _off_road(p) < t.wall + 9.0 and _off_road(p + to_sun * 6.0) > _off_road(p) + 2.5
			if woods.get_noise_2dv(p) < (-0.5 if shades else -0.22) + rng.randf() * 0.2:
				continue
			var s := rng.randf_range(0.75, 1.2)
			var r := 3.6 * s
			if _off_road(p) < t.wall + 1.2 + r * 0.75 or not free.call(p, r):
				continue
			if lamps.any(func(l: Array) -> bool: return p.distance_to(l[0]) < r + 1.5):
				continue
			if _far(p) or _hides_road(p, 7.0 * s, r):
				continue
			var kind := "pine" if woods.get_noise_2dv(p + Vector2(900, 0)) > 0.12 else ("red" if rng.randf() < 0.1 else "tree")
			put.call(kind, p, s)
			if kind != "pine":
				put.call("leaves", p, s)
	# rocks with dry grass round them, bales by the barrier, flowers and tufts on the open grass
	for k in 420:
		var i := rng.randi() % t.n
		var sg := 1.0 if rng.randf() < 0.5 else -1.0
		if t.over[i] != 0:
			continue
		var out := (t.pos(i, sg) - t.pos(i, 0.0)).normalized()
		var p := t.pos(i, sg * (t.wall_at[i] + rng.randf_range(2.6, 13.0)))
		if _off_road(p) < t.wall + 2.0 or not free.call(p, 1.5):
			continue
		if k % 5 == 0:
			put.call("rock", p, rng.randf_range(0.8, 1.9))
			for q in 3:
				var o := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.8, 3.0)
				put.call("tuft", p + o, rng.randf_range(0.8, 1.3))
		elif k % 21 == 1:
			var e := t.pos(i, sg * (t.wall_at[i] + 2.3))
			if _off_road(e) > t.wall + 0.5:
				put.call("bale", e + out * 0.4, 1.0)
		elif k % 2 == 0:
			put.call("flower", p, rng.randf_range(0.8, 1.3))
		else:
			put.call("tuft", p, rng.randf_range(0.7, 1.2))
	# a few flowers on the grass inside the barriers: flat, nothing to hit
	for k in 130:
		var i := rng.randi() % t.n
		if t.over[i] == 0 and t.hgt[i] == 0.0 and t.wall_at[i] > t.half + 4.5:
			put.call("flower", t.pos(i, (1.0 if k % 2 else -1.0) * rng.randf_range(t.half + 3.0, t.wall_at[i] - 0.8)), rng.randf_range(0.6, 0.9))
	var mat := View3D.vcol_mat()
	var both := StandardMaterial3D.new()
	both.cull_mode = BaseMaterial3D.CULL_DISABLED
	for key in spots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[key[0]][key[1]]
		var xfs: Array = spots[key]
		# placed round the square's middle, so the renderer can tell when it is out of view
		var mid := View3D.v3((Vector2(key[2]) + Vector2(0.5, 0.5)) * CELL, 0.0)
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, Transform3D(xfs[k].basis, xfs[k].origin - mid))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = mid
		if key[0] in ["flower", "tree", "red"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif key[0] == "leaves":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mi.material_override = both
		view.add_child(mi)


## Too far from the road to be seen.
func _far(p: Vector2) -> bool:
	for q in _road:
		if absf(p.x - q.x) < REACH and absf(p.y - q.y) < REACH and p.distance_squared_to(q) < REACH * REACH:
			return false
	return true
