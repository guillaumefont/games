class_name Scenery
extends RefCounted
## A circuit's surroundings (Harbour Hook first, 2026-12-23. Guillaume, after a first pass with only new
## light: "We are still very far from the style of the other game, please keep iterating", the other game
## being Circuit Superstars. Then, 2026-12-24: "I like the harbor hook. Design. Please generalize it to all
## the circuits"). Everything is built here in code, original shapes: barriers, woods, rocks and what grows
## between them, each theme with its own LANDS entry. All but the barriers are MultiMeshes in squares of CELL
## metres, so only the ones in view are drawn.

const CELL := 48.0
const RAIL_H := 1.15
const REACH := 46.0  # how far from the road anything is planted: past that it is never seen
const FAR := 1e6
# the race camera at racing speed (View3D._place_camera, World.update_camera): metres behind the car, up
const EYE_BACK := 36.0
const EYE_H := 62.0

## What stands round each theme's circuits.
## rail: "beams" (two rails on posts) or "stones" (a dry stone wall). beam: [face, top], post: the posts'
##   colour, capped: snow lying on the rail. A stone wall takes its stones from `beam`.
## stacks: the tyre stacks' two colours.
## woods: what grows in the grove patches and what grows in the others, kind -> share. thin: 0 = dense woods,
##   up = fewer. Kinds are built in _kinds().
## rocks: what stands in the open with a ring of `ring` round it. strew: small things between them.
## under: the undergrowth, kind -> share: it fills the ground the trees leave, right up to the barrier
##   (Guillaume, 2026-12-24: "How about denser vegetation"). green: its colours. bare: up = more open ground.
## prop: beside the barrier now and then. inside: flat things on the grass inside the barriers.
## bank: a ridge of snow behind the barrier.
const LANDS := {
	"harbour": {"rail": "beams", "beam": [Color("#a9a6bd"), Color("#d5d0dc")], "post": Color("#7c3f36"), "stacks": [Color("#ece6df"), Color("#2f7d58")],
		"woods": [{"tree": 0.9, "red": 0.1}, {"pine": 1.0}], "rocks": "rock", "ring": "tuft", "strew": ["flower", "tuft"], "prop": "bale", "inside": "flower",
		"under": {"shrub": 0.42, "blades": 0.4, "fern": 0.18}, "green": [Color("#28603f"), Color("#79ad55")], "bare": 0.0},
	"pines": {"rail": "beams", "beam": [Color("#a7b0c0"), Color("#d6dbe4")], "post": Color("#5c4438"), "stacks": [Color("#ece6df"), Color("#3069a8")],
		"woods": [{"pine": 0.94, "gold": 0.06}, {"pine": 0.62, "gold": 0.38}], "rocks": "rock", "ring": "fern", "strew": ["fern", "flower"], "prop": "logs", "inside": "flower",
		"under": {"fern": 0.42, "shrub": 0.3, "blades": 0.2, "pine": 0.08}, "green": [Color("#30623a"), Color("#8aa850")], "bare": 0.0},
	"desert": {"rail": "beams", "beam": [Color("#c9b7ac"), Color("#efe0d0")], "post": Color("#8a4a34"), "stacks": [Color("#f3e8d8"), Color("#d9772b")],
		"woods": [{"acacia": 0.45, "cactus": 0.35, "scrub": 0.2}, {"mesa": 0.3, "cactus": 0.35, "scrub": 0.35}], "thin": 0.1, "rocks": "rock", "ring": "tuft", "strew": ["scrub", "tuft"], "prop": "bale", "inside": "tuft",
		"under": {"shrub": 0.4, "blades": 0.38, "agave": 0.22}, "green": [Color("#66703f"), Color("#b3b069")], "bare": 0.12},
	"forest": {"rail": "beams", "beam": [Color("#8a5a3c"), Color("#b98558")], "post": Color("#5a3a2c"), "stacks": [Color("#ece6df"), Color("#c8892f")],
		"woods": [{"pine": 0.8, "tree": 0.2}, {"tree": 0.5, "red": 0.3, "gold": 0.2}], "rocks": "rock", "ring": "fern", "strew": ["fern", "tuft"], "prop": "logs", "inside": "fern",
		"under": {"fern": 0.46, "shrub": 0.34, "blades": 0.12, "pine": 0.08}, "green": [Color("#24512f"), Color("#6c9a45")], "bare": -0.05},
	"quarry": {"rail": "beams", "beam": [Color("#9a6242"), Color("#cd9362")], "post": Color("#5f3528"), "stacks": [Color("#f3e8d8"), Color("#3c6f86")],
		"woods": [{"mesa": 0.55, "scrub": 0.3, "acacia": 0.15}, {"acacia": 0.35, "scrub": 0.4, "mesa": 0.25}], "thin": 0.16, "rocks": "rock", "ring": "scrub", "strew": ["scrub", "tuft"], "prop": "logs", "inside": "tuft",
		"under": {"shrub": 0.42, "blades": 0.4, "agave": 0.18}, "green": [Color("#6b6538"), Color("#b9a355")], "bare": 0.12},
	"heath": {"rail": "stones", "beam": [Color("#837d86"), Color("#aaa2a4")], "post": Color("#5c5a62"), "stacks": [Color("#ece6df"), Color("#8a4c8c")],
		"woods": [{"heather": 0.86, "tree": 0.14}, {"heather": 0.5, "tree": 0.25, "gold": 0.25}], "thin": 0.04, "rocks": "rock", "ring": "heather", "strew": ["heather", "tuft"], "prop": "bale", "inside": "tuft",
		"under": {"heath": 0.55, "blades": 0.3, "shrub": 0.15}, "green": [Color("#525a30"), Color("#98984f")], "bare": -0.05},
	"snow": {"rail": "beams", "beam": [Color("#c8453c"), Color("#e2685a")], "post": Color("#5c4a4a"), "capped": true, "stacks": [Color("#f2efec"), Color("#c0392b")], "bank": true,
		"woods": [{"pine": 1.0}, {"pine": 0.7, "bare": 0.3}], "rocks": "rock", "ring": "tuft", "strew": ["mound", "tuft"], "prop": "logs",
		"under": {"blades": 0.4, "shrub": 0.36, "pine": 0.24}, "green": [Color("#3b5f50"), Color("#e6eef5")], "bare": 0.14},
	"lake": {"rail": "beams", "beam": [Color("#2f6fae"), Color("#5a9ad2")], "post": Color("#54474e"), "capped": true, "stacks": [Color("#f2efec"), Color("#2f6fae")], "bank": true,
		"woods": [{"pine": 0.85, "bare": 0.15}, {"bare": 0.45, "pine": 0.55}], "thin": 0.08, "rocks": "rock", "ring": "tuft", "strew": ["mound", "tuft"], "prop": "logs",
		"under": {"blades": 0.45, "shrub": 0.33, "pine": 0.22}, "green": [Color("#3b5f50"), Color("#e6eef5")], "bare": 0.16},
	"glacier": {"rail": "beams", "beam": [Color("#d8493a"), Color("#ee7560")], "post": Color("#4d5566"), "capped": true, "stacks": [Color("#f2efec"), Color("#e2682f")], "bank": true,
		"woods": [{"ice": 0.75, "crag": 0.25}, {"crag": 0.6, "ice": 0.4}], "thin": 0.1, "rocks": "crag", "ring": "mound", "strew": ["mound", "ice_bit"],
		"under": {"blades": 0.6, "shrub": 0.25, "pine": 0.15}, "green": [Color("#466a66"), Color("#e6eef5")], "bare": 0.34},
}

var world: World
var land: Dictionary
var view: View3D
var rng := RandomNumberGenerator.new()
var _road: PackedVector2Array = []  # the centreline every few metres
var _dir: PackedVector2Array = []
var _near := {}  # cells of NEAR metres -> distance to the centreline, close to the road only
const NEAR := 3.0
var _wide := {}  # the same out to REACH, in cells of WIDE_CELL metres
const WIDE_CELL := 6.0


static func build(v: View3D) -> void:
	var s := Scenery.new()
	s.view = v
	s.world = v.world
	s.rng.seed = hash(v.world.track.def.id) + 41
	s.land = LANDS.get(v.world.track.def.get("theme", "pines"), LANDS.pines)
	s._map_road()
	s._barriers()
	s._tyre_stacks()
	s._plant()


## Distance to the centreline on a coarse grid: planting asks for it thousands of times.
func _map_road() -> void:
	var t := world.track
	var step := maxi(1, roundi(6.0 / t.ds))
	var r := ceili((t.wall + 9.0) / NEAR)
	var r2 := ceili(REACH / WIDE_CELL)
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
		c = Vector2i((p / WIDE_CELL).floor())
		for y in range(c.y - r2, c.y + r2 + 1):
			for x in range(c.x - r2, c.x + r2 + 1):
				var k := Vector2i(x, y)
				var d := p.distance_to((Vector2(k) + Vector2(0.5, 0.5)) * WIDE_CELL)
				if d < _wide.get(k, FAR):
					_wide[k] = d


func _off_road(p: Vector2) -> float:
	return _near.get(Vector2i((p / NEAR).floor()), FAR)


## Whether something r metres round and h up at p would cover road in the race camera's picture.
func _hides_road(p: Vector2, h: float, r: float) -> bool:
	var t := world.track
	# it leans out over the ground by h / (EYE_H - h) of its distance from the eye, under 125 m: far back it can't
	if _wide.get(Vector2i((p / WIDE_CELL).floor()), FAR) > t.half + r + 125.0 * h / (EYE_H - h) + WIDE_CELL:
		return false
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

## The barrier: two beams on posts, or a dry stone wall. Its face stands on the walls' line. On a bridge or a
## jump View3D builds the railings; into an ice tunnel the barrier goes down with the road.
func _barriers() -> void:
	var t := world.track
	var st := _new_st()
	var face: Color = land.beam[0]
	var bright: Color = land.beam[1]
	var wood: Color = land.post
	var capped: bool = land.get("capped", false)
	var snow := Color("#f7fafd")
	var step := maxi(1, roundi((3.0 if land.rail == "stones" else 2.2) / t.ds))
	for sg in [-1.0, 1.0]:
		var run := 0.0
		for i in range(0, t.n, step):
			var j := mini(i + step, t.n) % t.n
			if t.over[i] != 0 or t.over[j] != 0 or (not t.dips and (t.hgt[i] != 0.0 or t.hgt[j] != 0.0)):
				continue
			var ha := t.hgt[i]
			var hb := t.hgt[j]
			var a := t.pos(i, sg * t.wall_at[i])
			var b := t.pos(j, sg * t.wall_at[j])
			var oa := (t.pos(i, sg) - t.pos(i, 0.0)).normalized()
			var ob := (t.pos(j, sg) - t.pos(j, 0.0)).normalized()
			if land.rail == "stones":
				_stones(st, a, b, oa, ob)
				continue
			for h: Vector2 in [Vector2(0.3, 0.58), Vector2(0.76, 1.04)]:
				var f0 := View3D.v3(a, ha + h.x)
				var f1 := View3D.v3(b, hb + h.x)
				var g0 := View3D.v3(a + oa * 0.05, ha + h.y)
				var g1 := View3D.v3(b + ob * 0.05, hb + h.y)
				var t0 := View3D.v3(a + oa * 0.46, ha + h.y)
				var t1 := View3D.v3(b + ob * 0.46, hb + h.y)
				var k0 := View3D.v3(a + oa * 0.46, ha + h.x)
				var k1 := View3D.v3(b + ob * 0.46, hb + h.x)
				var mid := (f0 + t1) * 0.5
				for q in [[f0, f1, g1, g0, face], [g0, g1, t1, t0, bright], [t0, t1, k1, k0, face]]:
					tri(st, q[0], q[1], q[2], mid, q[4], q[4], q[4])
					tri(st, q[0], q[2], q[3], mid, q[4], q[4], q[4])
			if capped:
				# snow lying along the top, a little wider than the beam's top
				var top := Vector3(0, 0.13, 0)
				var c := [View3D.v3(a - oa * 0.0, ha + 1.04), View3D.v3(b, hb + 1.04), View3D.v3(b + ob * 0.6, hb + 1.04), View3D.v3(a + oa * 0.6, ha + 1.04)]
				var u := [c[0] + top + View3D.v3(oa * 0.14, 0.0), c[1] + top + View3D.v3(ob * 0.14, 0.0), c[2] + top - View3D.v3(ob * 0.1, 0.0), c[3] + top - View3D.v3(oa * 0.1, 0.0)]
				var mid: Vector3 = (c[0] + c[2]) * 0.5
				for q in [[c[0], c[1], u[1], u[0]], [u[0], u[1], u[2], u[3]], [u[3], u[2], c[2], c[3]]]:
					tri(st, q[0], q[1], q[2], mid, snow, snow, snow)
					tri(st, q[0], q[2], q[3], mid, snow, snow, snow)
			run += a.distance_to(b)
			if run >= 4.2:
				run = 0.0
				var al := View3D.v3((b - a).normalized() * 0.24, 0.0)
				box(st, View3D.v3(b + ob * 0.66, hb + RAIL_H * 0.5), al, View3D.v3(ob * 0.24, 0.0), Vector3(0, RAIL_H * 0.5, 0), wood, wood.lightened(0.16))
	view._mesh_node(st, view.land_mat())


## One stretch of dry stone wall: a course of uneven blocks and a row of capstones.
func _stones(st: SurfaceTool, a: Vector2, b: Vector2, oa: Vector2, ob: Vector2) -> void:
	var out := (oa + ob).normalized()
	for row: Vector3 in [Vector3(0.0, 0.76, 2), Vector3(0.76, 1.08, 3)]:
		var n := int(row.z)
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			var c: Color = (land.beam[0] as Color).lerp(land.beam[1], rng.randf()).darkened(rng.randf() * 0.12)
			box(st, View3D.v3(p + out * rng.randf_range(0.42, 0.5), (row.x + row.y) * 0.5), View3D.v3((b - a) * 0.49 / n, 0.0), View3D.v3(out * 0.42, 0.0),
				Vector3(0, (row.y - row.x) * 0.5 + rng.randf_range(-0.02, 0.05), 0), c.darkened(0.12), c)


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
			var col: Color = land.stacks[(n / 2) % 2]
			for q in 2:
				box(st, View3D.v3(p + out * 0.0, 0.32 + q * 0.62), View3D.v3(al * 0.95, 0.0), View3D.v3(out * (0.62 - q * 0.06), 0.0), Vector3(0, 0.28, 0), col.darkened(0.12), col)
	view._mesh_node(st, view.land_mat())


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


## A shaggy conifer: skirts of drooping points, wide at the bottom, snow lying on them if `snowy`. 10 m tall.
func _conifer(low: Color, high: Color, snowy := false) -> Mesh:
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
			if snowy and rng.randf() < 0.86:
				# a patch of snow on the bough, its lower edge short of the bough's tip
				var up := Vector3(0, 0.07, 0)
				var s0 := top.lerp((l + rr) * 0.5, 0.12) + up
				var s1 := top.lerp(tip, rng.randf_range(0.66, 0.84)) + up
				tri(st, s0, top.lerp(l, 0.72) + up, s1, core, Color("#ffffff"), Color("#dfeaf6"), Color("#eef4fa"))
				tri(st, s0, s1, top.lerp(rr, 0.72) + up, core, Color("#ffffff"), Color("#eef4fa"), Color("#dfeaf6"))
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


func _rock(low: Color, high: Color, snowy := false) -> Mesh:
	var st := _new_st()
	_blob(st, Vector3(0, 0.25, 0), Vector3(1.3, 0.85, 1.0), 0.16, low, high)
	_blob(st, Vector3(1.2, 0.1, 0.5), Vector3(0.75, 0.5, 0.7), 0.16, low, high.darkened(0.08))
	if snowy:
		_blob(st, Vector3(0, 0.75, 0), Vector3(1.05, 0.5, 0.8), 0.1, Color("#d5e2ef"), Color("#fbfdff"))
		_blob(st, Vector3(1.2, 0.4, 0.5), Vector3(0.55, 0.3, 0.5), 0.1, Color("#d5e2ef"), Color("#fbfdff"))
	return st.commit()


## A many-sided pillar through `rings` ([radius, height]), wobbling, each band in its own colour.
func _pillar(st: SurfaceTool, at: Vector3, rings: Array, cols: Array, sides: int, rough: float) -> void:
	var pts := []
	var turn := rng.randf() * TAU
	var wob := []
	for k in sides:
		wob.append(1.0 + rng.randf_range(-rough, rough))
	for g in rings:
		var ring := []
		for k in sides:
			var a := turn + TAU * k / sides
			ring.append(at + Vector3(cos(a) * g[0] * wob[k], g[1], sin(a) * g[0] * wob[k]))
		pts.append(ring)
	for q in rings.size() - 1:
		var mid := at + Vector3(0, (rings[q][1] + rings[q + 1][1]) * 0.5, 0)
		var inside := mid - Vector3(0, absf(rings[q + 1][0] - rings[q][0]) * 2.0, 0)
		for k in sides:
			var j := (k + 1) % sides
			var c: Color = cols[mini(q, cols.size() - 1)]
			tri(st, pts[q][k], pts[q][j], pts[q + 1][j], inside, c, c, c)
			tri(st, pts[q][k], pts[q + 1][j], pts[q + 1][k], inside, c, c, c)
	var last: Array = pts[-1]
	var c: Color = cols[-1]
	for k in range(1, sides - 1):
		tri(st, last[0], last[k], last[k + 1], at, c, c, c)


## A stack of sandstone: worn bands, a flat top, a smaller one leaning on it.
func _mesa(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	var mid := low.lerp(high, 0.5)
	_pillar(st, Vector3.ZERO, [[3.3, -0.2], [2.9, 1.0], [2.5, 1.2], [2.5, 2.6], [2.75, 2.8], [2.4, 4.0], [2.1, 4.3]], [low, high, mid, high, low.lerp(high, 0.3), high.lightened(0.12)], 9, 0.16)
	_pillar(st, Vector3(2.6, 0, 1.3), [[1.7, -0.2], [1.5, 0.9], [1.3, 1.1], [1.3, 2.0], [1.0, 2.3]], [low, high, mid, high.lightened(0.08)], 7, 0.16)
	return st.commit()


## A tall ribbed cactus with two or three arms.
func _cactus(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	var limb := func(at: Vector3, r: float, h: float) -> void:
		_pillar(st, at, [[r * 0.9, 0.0], [r, h * 0.5], [r * 0.95, h * 0.85], [r * 0.6, h]], [low, low.lerp(high, 0.45), high], 8, 0.0)
	limb.call(Vector3.ZERO, 0.62, 5.6)
	for k in 2 + rng.randi() % 2:
		var a := TAU * k / 3.0 + rng.randf_range(-0.4, 0.4)
		var d := Vector3(cos(a), 0, sin(a))
		var y := rng.randf_range(1.7, 2.9)
		box(st, d * 0.95 + Vector3(0, y, 0), d * 0.6, d.cross(Vector3.UP) * 0.3, Vector3(0, 0.3, 0), low, low.lerp(high, 0.5))
		limb.call(d * 1.5 + Vector3(0, y - 0.3, 0), 0.42, rng.randf_range(1.6, 2.5))
	return st.commit()


## A flat-topped thorn tree: broad thin pads of leaves on a forked trunk.
func _acacia(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	var bark := Color("#6a4038")
	for k in 4:
		var a := TAU * k / 4.0 + rng.randf_range(-0.4, 0.4)
		var head := Vector3(cos(a) * 1.9, rng.randf_range(4.6, 5.5), sin(a) * 1.9)
		var w := Vector3(-sin(a), 0, cos(a)) * 0.24
		tri(st, -w, w, head, Vector3(0, 9, 0), bark, bark, bark)
		tri(st, -w, w, head, Vector3(0, -9, 0), bark, bark, bark)
		var r := rng.randf_range(1.9, 2.6)
		_blob(st, head, Vector3(r, 0.7, r), 0.16, low, high)
		for q in 22:
			var d := Vector3(rng.randfn(), rng.randf_range(0.0, 0.9), rng.randfn()).normalized()
			_spray(st, head + d * Vector3(r, 0.7, r) * 0.95, d, rng.randf_range(0.4, 0.75), low.lerp(high, clampf(d.y * 0.7 + 0.4, 0.0, 1.0)))
	return st.commit()


## A bare winter tree: forked branches with a little snow in them.
func _bare() -> Mesh:
	var st := _new_st()
	var bark := Color("#5d4a50")
	var limb := func(a: Vector3, b: Vector3, r: float) -> void:
		var d := (b - a).normalized()
		var u := d.cross(Vector3(0.3, 0.1, 1.0)).normalized()
		var v := d.cross(u)
		var o := [u, (-u + v * 1.7) * 0.5, (-u - v * 1.7) * 0.5]
		for k in 3:
			var c := bark.lightened(0.1 * k)
			tri(st, a + o[k] * r, a + o[(k + 1) % 3] * r, b, (a + b) * 0.5, c, c, c)
	limb.call(Vector3.ZERO, Vector3(0, 7.5, 0), 0.4)
	for k in 9:
		var a := 2.4 * k + rng.randf_range(-0.3, 0.3)
		var foot := Vector3(0, 2.2 + k * 0.45, 0)
		var d := Vector3(cos(a), rng.randf_range(0.5, 0.9), sin(a))
		var tip := foot + d * (3.2 - k * 0.2)
		limb.call(foot, tip, 0.2)
		for sg in [-1.0, 1.0]:
			var from := foot.lerp(tip, 0.45)
			limb.call(from, from + (d + d.cross(Vector3.UP) * sg * 0.9).normalized() * 1.5, 0.12)
		_blob(st, foot.lerp(tip, 0.5) + Vector3(0, 0.12, 0), Vector3(0.3, 0.12, 0.3), 0.1, Color("#e4edf6"), Color.WHITE)
	return st.commit()


## Blue ice standing up in shards (r metres round), or a broken-off lump of it.
func _ice(tall: bool) -> Mesh:
	var st := _new_st()
	for k in (6 if tall else 2):
		var a := TAU * k / 6.0 + rng.randf_range(-0.3, 0.3)
		var out := 0.0 if k == 0 else rng.randf_range(1.0, 1.9)
		var h := (rng.randf_range(1.6, 3.2) + (2.2 if k == 0 else 0.0)) if tall else rng.randf_range(0.35, 0.7)
		var r := (rng.randf_range(0.7, 1.1) + (0.4 if k == 0 else 0.0)) if tall else 0.4
		_pillar(st, Vector3(cos(a), 0, sin(a)) * out * (1.0 if tall else 0.3), [[r, -0.2], [r * 0.85, h * 0.62], [r * 0.18, h]], [Color("#6fb3d6"), Color("#d6eefa")], 5, 0.14)
	return st.commit()


## A soft heap of snow.
func _mound(r: Vector3) -> Mesh:
	var st := _new_st()
	_blob(st, Vector3.ZERO, r, 0.08, Color("#cfdcec"), Color("#fdfeff"))
	_blob(st, Vector3(r.x * 0.7, 0, r.z * 0.3), r * 0.7, 0.08, Color("#cfdcec"), Color("#fdfeff"))
	return st.commit()


## A low bush: a few shaggy balls close to the ground (scrub, heather).
func _bush(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf_range(-0.4, 0.4)
		var c := Vector3(cos(a) * 0.65, 0.35, sin(a) * 0.65)
		var r := rng.randf_range(0.65, 0.95)
		_blob(st, c, Vector3(r, r * 0.75, r), 0.14, low, high)
		for q in 9:
			var d := Vector3(rng.randfn(), rng.randf_range(0.0, 1.4), rng.randfn()).normalized()
			_spray(st, c + d * r * Vector3(1, 0.75, 1) * 0.95, d, rng.randf_range(0.2, 0.34), low.lerp(high, 0.4 + d.y * 0.6))
	return st.commit()


## The undergrowth's bush: two shaggy balls, a fifth of a scrub bush's corners, for there are thousands.
func _shrub(low: Color, high: Color) -> Mesh:
	var st := _new_st()
	for c: Array in [[Vector3(0, 0.45, 0), 0.95], [Vector3(0.85, 0.3, 0.35), 0.65]]:
		var r: float = c[1]
		var tint := func(y: float) -> Color: return low.lerp(high, clampf(y, 0.0, 1.0))
		for k in 7:
			var a0 := TAU * k / 7.0
			var a1 := TAU * (k + 1) / 7.0
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var top: Vector3 = c[0] + Vector3(0, r * 0.75, 0)
			var w := [c[0] + d0 * r - Vector3(0, r * 0.3, 0), c[0] + d1 * r - Vector3(0, r * 0.3, 0), c[0] + d1 * r * 0.75 + Vector3(0, r * 0.45, 0), c[0] + d0 * r * 0.75 + Vector3(0, r * 0.45, 0)]
			tri(st, w[0], w[1], w[2], c[0], low, low, tint.call(0.6))
			tri(st, w[0], w[2], w[3], c[0], low, tint.call(0.6), tint.call(0.6))
			tri(st, w[3], w[2], top, c[0], tint.call(0.6), tint.call(0.6), high)
		for k in 11:
			var d := Vector3(rng.randfn(), rng.randf_range(0.1, 1.3), rng.randfn()).normalized()
			_spray(st, c[0] + d * r * Vector3(0.95, 0.7, 0.95), d, rng.randf_range(0.3, 0.5), tint.call(0.3 + d.y * 0.7))
	return st.commit()


## A rosette of broad pointed leaves.
func _agave() -> Mesh:
	var st := _new_st()
	var low := Color("#4d7360")
	var high := Color("#a3c49a")
	for ring: Vector3 in [Vector3(1.0, 0.35, 8), Vector3(0.6, 0.85, 6)]:  # reach, height, leaves
		for k in int(ring.z):
			var a := TAU * (k + ring.x) / ring.z + rng.randf_range(-0.15, 0.15)
			var d := Vector3(cos(a), 0, sin(a))
			var w := d.cross(Vector3.UP) * 0.17
			var mid := d * ring.x * 0.5 + Vector3(0, ring.y * 0.7, 0)
			var tip := d * ring.x * rng.randf_range(0.9, 1.15) + Vector3(0, ring.y, 0)
			tri(st, Vector3(0, 0.05, 0), mid - w, mid + w, Vector3(0, -2, 0), low, high, high.darkened(0.1))
			tri(st, mid - w, tip, mid + w, Vector3(0, -2, 0), high, high.lightened(0.15), high.darkened(0.1))
	return st.commit()


## Cut trunks piled by the road.
func _logs(snowy: bool) -> Mesh:
	var st := _new_st()
	for at in [Vector2(-0.62, 0.32), Vector2(0.0, 0.32), Vector2(0.62, 0.32), Vector2(-0.31, 0.86), Vector2(0.31, 0.86), Vector2(0.0, 1.4)]:
		var top: bool = at.y > 0.8
		var col := Color("#f2f6fa") if snowy and top else Color("#7a4d38").lightened(rng.randf() * 0.12)
		for k in 6:
			var p := []
			for q in [[k, -1.0], [k + 1, -1.0], [k + 1, 1.0], [k, 1.0]]:
				var a: float = TAU * q[0] / 6.0
				p.append(Vector3(at.x + cos(a) * 0.32, at.y + sin(a) * 0.32, q[1] * 1.7))
			var core := Vector3(at.x, at.y, 0)
			tri(st, p[0], p[1], p[2], core, col, col, col)
			tri(st, p[0], p[2], p[3], core, col, col, col)
			for sg in [0, 3]:
				var o: Vector3 = p[sg]
				var n: Vector3 = p[1 if sg == 0 else 2]
				tri(st, o, n, Vector3(at.x, at.y, o.z), core, Color("#d9ab75"), Color("#d9ab75"), Color("#e8c08c"))
	return st.commit()


## Dry grass, or a fern: leaning blades.
func _tuft(low: Color, high: Color, blades := 12, wide := 0.1) -> Mesh:
	var st := _new_st()
	for k in blades:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var foot := d * rng.randf_range(0.05, 0.35)
		var tip := foot + d * rng.randf_range(0.2, 0.55) + Vector3.UP * rng.randf_range(0.8, 1.35)
		var w := d.cross(Vector3.UP) * wide
		for sg in [-1.0, 1.0]:
			tri(st, foot - w, foot + w, tip, foot - d * sg, low, low, high)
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


const SHADY := ["tree", "red", "gold"]  # kinds whose shadow is `leaves`, not their own solid crown
# too low to shade anything but the ground, and that is baked
const LOW := ["shrub", "heath", "blades", "agave", "fern", "tuft", "scrub", "heather", "mound", "bank", "ice_bit"]
const TALL := {"tree": 7.0, "red": 7.0, "gold": 7.0, "pine": 7.0, "acacia": 6.0, "cactus": 5.6, "mesa": 4.5, "bare": 7.0, "ice": 5.0, "crag": 4.0}  # m, at scale 1
const WIDE := {"scrub": 1.6, "heather": 1.6, "cactus": 1.8, "mesa": 4.4, "ice": 2.8, "crag": 3.6}  # m round, at scale 1; 3.6 for the rest


## The meshes of one kind, each vertex's alpha its baked share of open air (Bake.shade_kind). Their shapes come
## from the theme and the kind alone, so one bake serves every circuit of the theme.
func _shapes(kind: String) -> Array:
	var spots_rng := rng
	rng = RandomNumberGenerator.new()
	rng.seed = hash("%s %s" % [_theme_id(), kind])
	var out := _kinds(kind)
	rng = spots_rng
	if kind != "leaves":
		out = Bake.shade_kind(_theme_id(), kind, out)
	return out


func _theme_id() -> String:
	return world.track.def.get("theme", "pines")


## The meshes of one kind, in this theme's colours.
func _kinds(kind: String) -> Array:
	var cols: Array = world.theme.props
	var deep: Color = cols[0]
	var snowy: bool = land.get("capped", false)
	match kind:
		"tree": return [_tree(deep.darkened(0.25), cols[2]), _tree(deep.darkened(0.3), cols[1]), _tree(deep.darkened(0.2), cols[2].lerp(Color("#c9b04f"), 0.25))]
		"red": return [_tree(Color("#7d2f3c"), Color("#e06a4e"))]
		"gold": return [_tree(Color("#8a5a2c"), Color("#eebb50")), _tree(Color("#7d6a2c"), Color("#d2c257"))]
		"pine": return [_conifer(Color("#1d4a4a"), Color("#3f8a68"), snowy), _conifer(Color("#1f5148"), Color("#4c9569"), snowy)]
		"acacia": return [_acacia(Color("#4f5a30"), Color("#a3a457")), _acacia(Color("#565a34"), Color("#b5a75a"))]
		"cactus": return [_cactus(Color("#2f6b4c"), Color("#6fa863")), _cactus(Color("#35704a"), Color("#7bb06a"))]
		"mesa": return [_mesa(deep, cols[2]), _mesa(cols[2].darkened(0.3), cols[1].lightened(0.14))]
		"bare": return [_bare(), _bare()]
		"ice": return [_ice(true), _ice(true)]
		"ice_bit": return [_ice(false), _ice(false)]
		"crag": return [_crag(), _crag()]
		"rock": return [_rock(world.theme.stone[0], world.theme.stone[1], snowy), _rock(world.theme.stone[0], world.theme.stone[1], snowy)]
		"mound": return [_mound(Vector3(1.3, 0.5, 1.0)), _mound(Vector3(1.0, 0.4, 1.1))]
		"bank": return [_mound(Vector3(1.7, 0.95, 1.25)), _mound(Vector3(1.5, 0.8, 1.2)), _mound(Vector3(1.8, 1.05, 1.1))]
		"scrub": return [_bush(Color("#6a6034"), Color("#b3a557")), _bush(Color("#6c5530"), Color("#c09a4c"))]
		"heather": return [_bush(Color("#5b3a63"), Color("#b472b0")), _bush(Color("#63405f"), Color("#c98bb8")), _bush(Color("#4d5434"), Color("#8f9551"))]
		"fern": return [_tuft(Color("#2f6a3c"), Color("#7fb657"), 14, 0.16), _tuft(Color("#356b38"), Color("#9abf5c"), 14, 0.16)]
		"shrub": return [_shrub(land.green[0], land.green[1])]
		"heath": return [_shrub(Color("#5b3a63"), Color("#bd7ab6"))]
		"blades": return [_tuft((land.green[0] as Color).lerp(land.green[1], 0.25), (land.green[1] as Color).lightened(0.1), 11, 0.09)]
		"agave": return [_agave()]
		"tuft": return [_tuft(Color("#b08a3e"), Color("#f2cf6a")), _tuft(Color("#b08a3e"), Color("#f2cf6a"))]
		"flower": return [_flower(Color("#f6efe6")), _flower(Color("#eec3c9"))]
		"bale": return [_bales()]
		"logs": return [_logs(snowy)]
		"leaves": return [_leaves(), _leaves()]
	push_error("Scenery: no kind " + kind)
	return []


## Dark rock breaking through the ice, snow on its shoulders.
func _crag() -> Mesh:
	var st := _new_st()
	var low: Color = world.theme.stone[0]
	var high: Color = world.theme.stone[1]
	_pillar(st, Vector3.ZERO, [[2.6, -0.3], [2.0, 1.4], [1.5, 2.6], [0.5, 3.8]], [low, low.lerp(high, 0.5), high], 7, 0.2)
	_pillar(st, Vector3(1.9, 0, 1.1), [[1.5, -0.3], [1.1, 1.1], [0.3, 2.1]], [low, high], 6, 0.2)
	for p in [[Vector3(0, 0, 0), 3.1], [Vector3(0.3, -0.05, 0.5), 2.4], [Vector3(1.9, 0, 1.1), 1.5]]:
		_blob(st, p[0] + Vector3(0, p[1], 0), Vector3(0.95, 0.5, 0.85), 0.14, Color("#d5e2ef"), Color("#fbfdff"))
	_blob(st, Vector3(-1.6, 0.1, 0.8), Vector3(1.4, 0.6, 1.2), 0.1, Color("#cfdcec"), Color("#fdfeff"))
	return st.commit()


func _pick(shares: Dictionary) -> String:
	var r := rng.randf()
	for k in shares:
		r -= shares[k]
		if r < 0.0:
			return k
	return shares.keys()[0]


## The kind whose patch this is: noise n shared out as `shares` says.
func _patch(shares: Dictionary, n: float) -> String:
	var u := clampf(n * 1.1 + 0.5, 0.0, 0.999)
	for k in shares:
		u -= shares[k]
		if u < 0.0:
			return k
	return shares.keys()[0]


func _plant() -> void:
	var t := world.track
	var kinds := {}
	var spots := {}  # [kind, variant, cell] -> transforms
	var put := func(kind: String, p: Vector2, s: float, there := true) -> void:
		if not kinds.has(kind):
			kinds[kind] = _shapes(kind)
		var key := [kind, rng.randi() % kinds[kind].size(), Vector2i((p / CELL).floor())]
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s)), View3D.v3(p, 0.0))
		if not there:
			return
		if not spots.has(key):
			spots[key] = []
		spots[key].append(xf)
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
	var gap := 5.0
	var thin: float = land.get("thin", 0.0)
	var to_sun := -(world.theme.get("sun", View3D.SUN) as Vector2).normalized()
	for y in range(floori(b.position.y / gap), ceili(b.end.y / gap)):
		for x in range(floori(b.position.x / gap), ceili(b.end.x / gap)):
			var p := (Vector2(x, y) + Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.1, 0.9))) * gap
			# thicker just behind the barrier on the sun's side: those trees shade the road
			var shades := _off_road(p) < t.wall + 9.0 and _off_road(p + to_sun * 6.0) > _off_road(p) + 2.5
			if woods.get_noise_2dv(p) < (-0.7 if shades else -0.42) + thin * (1.0 if shades else 2.0) + rng.randf() * 0.2:
				continue
			var kind := _pick(land.woods[1 if woods.get_noise_2dv(p + Vector2(900, 0)) > 0.12 else 0])
			var s := rng.randf_range(0.75, 1.2)
			var r: float = WIDE.get(kind, 3.6) * s
			if _off_road(p) < t.wall + 1.2 + r * 0.75 or not free.call(p, r):
				continue
			if _far(p) or _hides_road(p, TALL.get(kind, 1.3) * s, r):
				continue
			# a lamp takes a tree's place at night, and the rest of the woods stay where the day has them
			# (their light is baked: Bake)
			var there := not lamps.any(func(l: Array) -> bool: return p.distance_to(l[0]) < r + 1.5)
			put.call(kind, p, s, there)
			if kind in SHADY:
				put.call("leaves", p, s, there)
	# the undergrowth: patches of it wherever there is no road, no crowd and no board
	var patches := FastNoiseLite.new()
	patches.seed = 19
	patches.frequency = 0.045
	var fine := 2.5
	for y in range(floori(b.position.y / fine), ceili(b.end.y / fine)):
		for x in range(floori(b.position.x / fine), ceili(b.end.x / fine)):
			var cell := (Vector2(x, y) + Vector2(0.5, 0.5)) * fine
			var off := _wide.get(Vector2i((cell / WIDE_CELL).floor()), FAR) as float
			if off > REACH - 10.0 or off < t.wall - 5.0:
				continue
			var p := cell + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * fine
			if _off_road(p) < t.wall + 1.9 or patches.get_noise_2dv(p) < -0.24 + float(land.bare) + rng.randf() * 0.3:
				continue
			# one kind mostly keeps to its own patch
			var kind := _pick(land.under) if rng.randf() < 0.45 else _patch(land.under, patches.get_noise_2dv(p * 0.6 + Vector2(500, 0)))
			if kind == "pine" and _off_road(p) < t.wall + 3.5:
				kind = "blades"
			if free.call(p, 1.0):
				put.call(kind, p, rng.randf_range(0.18, 0.34) if kind == "pine" else rng.randf_range(0.75, 1.35))
	# rocks with something growing round them, a pile by the barrier now and then, small things between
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
			var big := rng.randf_range(0.8, 1.9) if land.rocks == "rock" else rng.randf_range(0.45, 0.7)
			put.call(land.rocks, p, big)
			for q in 3:
				var o := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.8, 3.0)
				put.call(land.ring, p + o, rng.randf_range(0.8, 1.3))
		elif k % 21 == 1:
			var e := t.pos(i, sg * (t.wall_at[i] + 2.3))
			if land.has("prop") and not land.has("bank") and _off_road(e) > t.wall + 0.5:
				put.call(land.prop, e + out * 0.4, 1.0)
		elif k % 2 == 0:
			put.call(land.strew[0], p, rng.randf_range(0.8, 1.3))
		else:
			put.call(land.strew[1], p, rng.randf_range(0.7, 1.2))
	if land.has("bank"):
		# snow ploughed up behind the barrier
		var step := maxi(1, roundi(2.3 / t.ds))
		for sg in [-1.0, 1.0]:
			for i in range(0, t.n, step):
				if t.over[i] != 0 or t.hgt[i] != 0.0:
					continue
				var p := t.pos(i, sg * (t.wall_at[i] + rng.randf_range(2.0, 2.7)))
				if _off_road(p) > t.wall + 0.3 and free.call(p, 0.3):
					put.call("bank", p, rng.randf_range(0.75, 1.15))
	# a few flowers or blades on the grass inside the barriers: low, nothing to hit
	for k in (380 if land.has("inside") else 0):
		var i := rng.randi() % t.n
		if t.over[i] == 0 and t.hgt[i] == 0.0 and t.wall_at[i] > t.half + 4.5:
			var low := k % 3 != 0  # two of three: short grass
			put.call("blades" if low else land.inside, t.pos(i, (1.0 if k % 2 else -1.0) * rng.randf_range(t.half + 3.0, t.wall_at[i] - 0.8)), rng.randf_range(0.35, 0.6) if low else rng.randf_range(0.6, 0.9))
	view.planted = _fingerprint(spots)
	var mat := view.land_mat()
	var both := StandardMaterial3D.new()
	both.cull_mode = BaseMaterial3D.CULL_DISABLED
	# with the ground's shade baked, a crown's live shadow (on its neighbours, the barrier, the cars) is one plain ball
	var ball_st := _new_st()
	_blob(ball_st, Vector3(0, 6.1, 0), Vector3(3.1, 2.3, 3.1), 0.05, Color.WHITE, Color.WHITE)
	var ball := ball_st.commit()
	for key in spots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[key[0]][key[1]] if not (view.bake and key[0] == "leaves") else ball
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
		mi.set_meta("kind", key[0])
		if key[0] == "flower" or key[0] in SHADY or (view.bake and key[0] in LOW):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif key[0] == "leaves":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mi.material_override = both
		view.add_child(mi)


## A number for what the baked light depends on: the road, the sun, and what stands where by day. Each bake
## notes it (tools/light/scenes.json), and tests/light_test.gd says when a circuit has moved on from its bake.
func _fingerprint(spots: Dictionary) -> int:
	var t := world.track
	var parts := PackedStringArray([str(world.theme.get("sun")), str(land.rail)])
	for i in range(0, t.n, 8):
		parts.append("%.0f %.0f %.1f %d" % [t.x[i], t.y[i], t.wall_at[i], t.over[i]])
	for key in spots:
		parts.append("%s %d %d" % [key[0], key[1], spots[key].size()])
		for xf: Transform3D in spots[key]:
			parts.append("%.0f %.0f %.1f" % [xf.origin.x, xf.origin.z, xf.basis.y.y])
	return hash("\n".join(parts))


## Too far from the road to be seen.
func _far(p: Vector2) -> bool:
	return _wide.get(Vector2i((p / WIDE_CELL).floor()), FAR) > REACH
