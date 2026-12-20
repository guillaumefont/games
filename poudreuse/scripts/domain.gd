class_name Domain
extends RefCounted
## The ski domain as data, in metres: x across the mountain (left -, right +), z down the
## mountain from the summit (0) to the village (LENGTH), height y up. Node-free, so the
## tests and the bot can use it without a scene.
##
## The terrain is a function (`height`), not a mesh: a long slope that steepens and eases
## (`_profile`), walls on both sides, bumps off-piste, and each piste a smooth groomed
## trough. Pistes are functions x = f(z), so the piste under a skier is one lookup.
##
## Discovery: each piste carries a challenge; completing it opens the pistes in `unlocks`.
## Only PISTES[0] is open at first. The pistes start side by side at START_Z, each behind a
## start gate: skiing through an open piste's gate starts its challenge (Guillaume,
## 2026-12-20: "choose the challenge by entering a slope, between two posts"). The lifts
## bring the skier back from the village to the summit plateau.

const WIDTH := 800.0
const LENGTH := 1400.0
const TOP := -80.0             # the summit plateau above the start gates (z < 0)
const SPAWN := Vector2(0.0, -70.0)   # where the lift drops the skier
const START_Z := 20.0          # every piste starts here, behind its start gate
const GATE_HALF := 17.0        # start gates are at most this wide either side
## Lifts (téléskis), straight up the side walls from the village to the summit: [x, z bottom, z top].
const LIFTS := [[-330.0, 1385.0, -60.0], [330.0, 1385.0, -60.0]]
const HALF := WIDTH * 0.5
const EDGE := 300.0            # flat across |x| < EDGE, then the side walls rise
const SUMMIT := 620.0          # height at z = 0
const STEP := 2.0              # piste centre lines are sampled every STEP metres of z
const TREE_CELL := 11.0        # one tree candidate per cell
const TREE_R := 0.7            # trunk radius for collisions
const TREE_CLEAR := 5.0        # trees keep this far outside a piste's edge

## Piste colours, as on French piste maps.
const LEVEL_COLOR := {
	"green": Color("3f9d4a"), "blue": Color("2f6fd0"),
	"red": Color("d63c36"), "black": Color("22262c"),
}

## The pistes. `points` are control points [z, x] of the centre line (smoothed),
## `width` the groomed width. Challenges:
##   gates:  pass at least `need` of the slalom gates (`count` of them, `gap` metres wide)
##   flakes: pick up at least `need` of the `count` snowflakes on the way down
##   time:   reach the finish in under `limit` seconds
const PISTES := [
	{"id": "marmottes", "name": "Les Marmottes", "level": "green", "width": 46.0,
		"points": [[20, -20], [200, -30], [420, 25], [640, -20], [880, 30], [1120, -15], [1370, 0]],
		"challenge": {"kind": "gates", "count": 10, "need": 8, "gap": 12.0},
		"unlocks": ["chamois", "edelweiss"]},
	{"id": "chamois", "name": "Le Chamois", "level": "blue", "width": 38.0,
		"points": [[20, -80], [180, -125], [400, -170], [620, -120], [860, -185], [1100, -140], [1370, -160]],
		"challenge": {"kind": "flakes", "count": 12, "need": 9},
		"unlocks": ["aigle"]},
	{"id": "edelweiss", "name": "L'Edelweiss", "level": "blue", "width": 38.0,
		"points": [[20, 95], [180, 130], [420, 160], [650, 120], [880, 190], [1120, 150], [1370, 160]],
		"challenge": {"kind": "time", "limit": 84.0},
		"unlocks": ["bouquetin"]},
	{"id": "aigle", "name": "L'Aigle", "level": "red", "width": 32.0,
		"points": [[20, -135], [240, -230], [460, -270], [680, -230], [900, -280], [1140, -240], [1370, -260]],
		"challenge": {"kind": "gates", "count": 14, "need": 11, "gap": 9.0},
		"unlocks": ["mur"]},
	{"id": "bouquetin", "name": "Le Bouquetin", "level": "red", "width": 32.0,
		"points": [[20, 150], [240, 230], [470, 275], [690, 230], [910, 280], [1150, 245], [1370, 260]],
		"challenge": {"kind": "flakes", "count": 14, "need": 11},
		"unlocks": ["mur"]},
	{"id": "mur", "name": "Le Mur", "level": "black", "width": 28.0,
		"points": [[20, 40], [140, 60], [300, 75], [470, 65], [580, 85], [700, 60], [840, 95], [980, 55], [1120, 90], [1250, 60], [1370, 80]],
		"challenge": {"kind": "time", "limit": 79.0},
		"unlocks": []},
]

var pistes: Array = []         # Array of Dictionaries, PISTES plus sampled centre lines
var _by_id := {}


func _init() -> void:
	for p in PISTES:
		var d: Dictionary = p.duplicate(true)
		d["z0"] = float(p.points[0][0])
		d["z1"] = float(p.points[-1][0])
		d["xs"] = _sample(p.points)
		d["color"] = LEVEL_COLOR[p.level]
		d["gates"] = []
		d["flakes"] = []
		pistes.append(d)
		_by_id[d.id] = d
	for d in pistes:
		_place_challenge(d)


func piste(id: String) -> Dictionary:
	return _by_id.get(id, {})


## Catmull-Rom through the control points, sampled every STEP m of z (control z need not be
## evenly spaced: the curve is parametrised per segment and resampled).
static func _sample(pts: Array) -> PackedFloat32Array:
	var dense: Array = []
	var n := pts.size()
	for i in n - 1:
		var p0: Vector2 = Vector2(pts[maxi(i - 1, 0)][0], pts[maxi(i - 1, 0)][1])
		var p1: Vector2 = Vector2(pts[i][0], pts[i][1])
		var p2: Vector2 = Vector2(pts[i + 1][0], pts[i + 1][1])
		var p3: Vector2 = Vector2(pts[mini(i + 2, n - 1)][0], pts[mini(i + 2, n - 1)][1])
		for k in 40:
			var t := k / 40.0
			dense.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	dense.append(Vector2(pts[-1][0], pts[-1][1]))
	var z0: float = pts[0][0]
	var z1: float = pts[-1][0]
	var out := PackedFloat32Array()
	var j := 0
	var z := z0
	while z <= z1 + 0.001:
		while j < dense.size() - 2 and dense[j + 1].x < z:
			j += 1
		var a: Vector2 = dense[j]
		var b: Vector2 = dense[j + 1]
		var t := 0.0 if b.x == a.x else clampf((z - a.x) / (b.x - a.x), 0.0, 1.0)
		out.append(lerpf(a.y, b.y, t))
		z += STEP
	return out


## Centre x of piste `p` at depth z (clamped to the piste's ends).
static func center_x(p: Dictionary, z: float) -> float:
	var xs: PackedFloat32Array = p.xs
	var f := clampf((z - float(p.z0)) / STEP, 0.0, xs.size() - 1.001)
	var i := int(f)
	return lerpf(xs[i], xs[i + 1], f - i)


## How much (0..1) the point is on piste `p`'s groomed snow, soft at the edges.
static func groom(p: Dictionary, x: float, z: float) -> float:
	var z0: float = p.z0
	var z1: float = p.z1
	if z < z0 - 20.0 or z > z1 + 20.0:
		return 0.0
	var hw: float = p.width * 0.5
	var d := absf(x - center_x(p, z))
	var g := 1.0 - smoothstep(hw, hw + 8.0, d)
	# round the top and bottom ends
	g *= smoothstep(z0 - 20.0, z0, z) * (1.0 - smoothstep(z1, z1 + 20.0, z))
	return g


## The most groomed piste value at (x, z), any piste (open or not).
func groom_any(x: float, z: float) -> float:
	var g := 0.0
	for p in pistes:
		g = maxf(g, groom(p, x, z))
	return g


## Long profile: about 8 deg near the summit, 27 deg at the steepest, easing at the village.
static func _profile(z: float) -> float:
	if z < 0.0:
		# the summit plateau: the slope eases from 27 deg at z 0 to about 11 deg at TOP
		return SUMMIT - 0.496 * z - 0.00185 * z * z
	return SUMMIT - (0.32 * z + 30.0 * sin(z / 170.0))


static func _bumps(x: float, z: float) -> float:
	return (2.6 * sin(x * 0.045 + z * 0.021) * cos(z * 0.037 - x * 0.012)
		+ 1.5 * sin(x * 0.11 + 1.3) * sin(z * 0.083 + 0.7)
		+ 0.7 * sin(x * 0.23 + z * 0.19))


func height(x: float, z: float) -> float:
	var e := maxf(absf(x) - EDGE, 0.0)
	var walls := e * e * 0.012
	var g := groom_any(x, z)
	return _profile(z) + walls + _bumps(x, z) * (1.0 - 0.8 * g) - 1.6 * g


## (dh/dx, dh/dz).
func grad(x: float, z: float) -> Vector2:
	var e := 0.5
	return Vector2(height(x + e, z) - height(x - e, z), height(x, z + e) - height(x, z - e)) / (2.0 * e)


func normal(x: float, z: float) -> Vector3:
	var g := grad(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## Deterministic hash in [0, 1).
static func rnd(i: int, j: int, k: int = 0) -> float:
	var h := (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777216.0


## The tree in grid cell (i, j), or Vector2.INF if none: one per cell at a jittered point,
## never on or near a piste, never on the start and finish areas.
func tree_at(i: int, j: int) -> Vector2:
	if rnd(i, j, 1) > 0.62:
		return Vector2.INF
	var x := (i + 0.15 + 0.7 * rnd(i, j, 2)) * TREE_CELL
	var z := (j + 0.15 + 0.7 * rnd(i, j, 3)) * TREE_CELL
	if absf(x) > HALF - 4.0 or z < 30.0 or z > LENGTH - 4.0:
		return Vector2.INF
	for l in LIFTS:
		if absf(x - l[0]) < 9.0:
			return Vector2.INF
	for p in pistes:
		var z0: float = p.z0
		var z1: float = p.z1
		if z > z0 - 25.0 and z < z1 + 25.0:
			var hw: float = p.width * 0.5 + TREE_CLEAR
			if absf(x - center_x(p, z)) < hw:
				return Vector2.INF
	return Vector2(x, z)


## The piste (open or not) whose centre line is nearest to (x, z).
func nearest_piste(x: float, z: float) -> Dictionary:
	var best: Dictionary = pistes[0]
	var bd := INF
	for p in pistes:
		var d := absf(x - center_x(p, z)) + maxf(float(p.z0) - z, 0.0) + maxf(z - float(p.z1), 0.0)
		if d < bd:
			bd = d
			best = p
	return best


## Half width of a piste's start gate.
static func gate_half(p: Dictionary) -> float:
	return minf(float(p.width) * 0.5, GATE_HALF)


## The piste whose start gate the move from a to b goes through, or {}.
func gate_crossed(a: Vector2, b: Vector2) -> Dictionary:
	if not (a.y < START_Z and b.y >= START_Z):
		return {}
	var x := lerpf(a.x, b.x, (START_Z - a.y) / (b.y - a.y))
	for p in pistes:
		if absf(x - center_x(p, START_Z)) <= gate_half(p):
			return p
	return {}


## Every tree, for the scene.
func trees() -> PackedVector2Array:
	var out := PackedVector2Array()
	var i0 := int(floor(-HALF / TREE_CELL))
	var i1 := int(ceil(HALF / TREE_CELL))
	for j in int(ceil(LENGTH / TREE_CELL)):
		for i in range(i0, i1):
			var t := tree_at(i, j)
			if t != Vector2.INF:
				out.append(t)
	return out


## The tree the point (x, z) touches within `r`, or Vector2.INF.
func tree_hit(x: float, z: float, r: float) -> Vector2:
	var ci := int(floor(x / TREE_CELL))
	var cj := int(floor(z / TREE_CELL))
	for dj in [-1, 0, 1]:
		for di in [-1, 0, 1]:
			var t := tree_at(ci + di, cj + dj)
			if t != Vector2.INF and t.distance_to(Vector2(x, z)) < r + TREE_R:
				return t
	return Vector2.INF


## Gates and snowflakes of a piste, placed from its centre line (deterministic).
func _place_challenge(p: Dictionary) -> void:
	var c: Dictionary = p.challenge
	var z0: float = p.z0 + 80.0
	var z1: float = p.z1 - 60.0
	match c.kind:
		"gates":
			var n: int = c.count
			for k in n:
				var z := lerpf(z0, z1, (k + 0.5) / n)
				var side := -1.0 if k % 2 == 0 else 1.0
				var off: float = side * (p.width * 0.5 - c.gap * 0.5 - 4.0) * 0.75
				p.gates.append(Vector3(center_x(p, z) + off, z, c.gap * 0.5))   # x, z, half gap
		"flakes":
			var n: int = c.count
			for k in n:
				var z := lerpf(z0, z1, (k + 0.5) / n)
				var off: float = sin(k * 1.9 + p.width) * (p.width * 0.5 - 5.0)
				p.flakes.append(Vector2(center_x(p, z) + off, z))
