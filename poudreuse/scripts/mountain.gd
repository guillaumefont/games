class_name Mountain
extends RefCounted
## A whole mountain range, on its own (Guillaume, 2026-12-21: "start building a mountain, forget the
## slopes for now"). Node-free and deterministic for a seed: `height(x, z)` and `rock(x, z)` are
## pure functions, so the viewer, the tests and later the game can all share them.
##
## The tile is SIZE metres square, centred on the origin; y is up, 1 unit = 1 metre. It is the
## head of a valley (Guillaume, 2026-12-21: "a mountain cirque, with mountains all around", then
## "too circular, it's supposed to be the end of a valley, with a valley entrance"): a horseshoe
## crest round the back (-z) and down both sides, the main summit at the back, spurs reaching
## into the valley and splitting its sides into bowls, the village on the cirque floor at the foot
## of the slopes (Guillaume: "at the bottom, there should be a village"), and the valley running
## out to its entrance at the front (+z) past a frozen lake. Cols in
## the crest lead over to the next valleys ("you will be able to cross a mountain to go into the
## next valley").

const SIZE := 10000.0
const HALF := SIZE * 0.5
const FLOOR := 40.0              # valley floor
const TREE_LINE := 950.0         # firs thin out above this (with some noise)
const ROCK_STEEP := 0.64         # normal.y below this is bare rock (about 50 degrees)

## The crest, a horseshoe from the front left, round the back, to the front right:
## [x, z, height, base radius]. Jittered per seed; index MAIN is the main summit.
const CREST := [
	[-2000, 5300, 1250, 1500], [-2500, 3300, 1550, 1800], [-2800, 1400, 1900, 2100],
	[-3000, -500, 1950, 2900], [-2600, -2400, 2050, 3000], [-1300, -3500, 2200, 3100],
	[250, -3800, 2500, 3200], [1800, -3300, 2100, 3100], [2900, -1900, 2000, 3000],
	[3050, 0, 1900, 2900], [2850, 1800, 1850, 2100], [2550, 3500, 1500, 1800], [2000, 5300, 1250, 1500],
]
const MAIN := 6
const COL_GAPS := [2, 6, 9]      # crest gaps (k to k+1) that dip to a pass: left side, back, right side
const SPUR_ROOTS := [3, 5, 8, 10]   # crest summits a spur reaches in from
const CIRQUE := Vector2(0, -1400)  # the middle of the cirque floor
const SADDLE := 0.16             # a ridge sags this fraction of its lower end between two points

var seed := 1
## Ridge segments: [Vector2 a, Vector2 b, height a, height b, radius a, radius b, Rect2 reach].
var ridges: Array = []
## Peaks: [Vector2 position, height, radius], highest first (for clouds and the summit).
var peaks: Array = []
var lake := Vector3.ZERO         # x, z, radius
var lake_level := 28.0           # its water line
## The passes in the crest (x, height, z): where a skier will cross into the next valley.
var cols: Array[Vector3] = []
var village := Vector2.ZERO
var village_level := 0.0         # the village's ground
const VILLAGE_RADIUS := 650.0    # the flat for the village and the lifts' bottom stations
## Outward direction of each col (over the crest, away from this valley).
var col_dirs: Array[Vector2] = []
## The valley's middle line, cirque to entrance (three points, z increasing).
var axis: Array = []
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _soft: FastNoiseLite


func _init(s := 1) -> void:
	seed = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var crest := []
	for k in CREST.size():
		var c: Array = CREST[k]
		var pt := [Vector2(c[0] + rng.randf_range(-250, 250), c[1] + rng.randf_range(-250, 250)),
			c[2] * rng.randf_range(0.9, 1.06), c[3]]
		crest.append(pt)
		if c[2] > 1600:
			peaks.append(pt)
	# the valley's middle line: from the cirque out to the entrance, with a gentle bend
	var bend := rng.randf_range(-350.0, 350.0)
	axis = [CIRQUE, Vector2(bend, 1500), Vector2(-bend * 0.4, HALF + 400)]
	for k in CREST.size() - 1:
		var a: Array = crest[k]
		var b: Array = crest[k + 1]
		if k in COL_GAPS:
			var mid: Vector2 = (a[0] + b[0]) * 0.5
			var col := [mid, clampf(minf(a[1], b[1]) * rng.randf_range(0.46, 0.54), 950.0, 1250.0), 1800.0]
			var out := (mid - _axis_point(maxf(mid.y, CIRQUE.y))).normalized()
			cols.append(Vector3(mid.x, col[1], mid.y))
			col_dirs.append(out)
			_add_ridge(a, col)
			_add_ridge(col, b)
		else:
			_add_ridge(a, b)
	# spurs: from crest summits into the valley, leaning down-valley
	for k in SPUR_ROOTS:
		var from: Array = crest[k]
		var p: Vector2 = from[0]
		var dir := (_axis_point(p.y + 900.0) - p).normalized().rotated(rng.randf_range(-0.2, 0.2))
		var mid := [p + dir * rng.randf_range(800.0, 1000.0), from[1] * rng.randf_range(0.6, 0.68), 1700.0]
		var tip := [mid[0] + dir * rng.randf_range(600.0, 800.0), from[1] * rng.randf_range(0.3, 0.36), 1150.0]
		_add_ridge(from, mid)
		_add_ridge(mid, tip)
	peaks.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	# the village on the cirque floor at the foot of the slopes, the lake down the valley
	var lz := rng.randf_range(1800.0, 2600.0)
	lake = Vector3(_axis_point(lz).x + rng.randf_range(-300.0, 300.0), lz, rng.randf_range(230, 300))
	var vz := CIRQUE.y + rng.randf_range(900.0, 1100.0)
	village = Vector2(_axis_point(vz).x + rng.randf_range(-150.0, 150.0), vz)
	_warp = _noise(s, 1.0 / 1800.0, 3, FastNoiseLite.FRACTAL_FBM)
	_ridge = _noise(s + 1, 1.0 / 1300.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_soft = _noise(s + 2, 1.0 / 600.0, 3, FastNoiseLite.FRACTAL_FBM)
	# the lake sits a little below the valley floor where it lies, the village on the floor
	var r := lake.z
	lake.z = -1000.0             # no bowl and no village square while measuring the floor
	village_level = -INF
	lake_level = height(lake.x, lake.y) - 6.0
	village_level = height(village.x, village.y)
	lake.z = r


## The valley's middle line at z (x on it).
func _axis_point(z: float) -> Vector2:
	if z <= axis[1].y:
		var t := clampf((z - axis[0].y) / (axis[1].y - axis[0].y), 0.0, 1.0)
		return Vector2(lerpf(axis[0].x, axis[1].x, smoothstep(0.0, 1.0, t)), z)
	var t2 := clampf((z - axis[1].y) / (axis[2].y - axis[1].y), 0.0, 1.0)
	return Vector2(lerpf(axis[1].x, axis[2].x, smoothstep(0.0, 1.0, t2)), z)


func _add_ridge(a: Array, b: Array) -> void:
	var box := Rect2(a[0], Vector2.ZERO).expand(b[0]).grow(maxf(a[2], b[2]))
	ridges.append([a[0], b[0], a[1], b[1], a[2], b[2], box])


static func _noise(s: int, f: float, octaves: int, fractal: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = f
	n.fractal_type = fractal
	n.fractal_octaves = octaves
	return n


## Ground height at (x, z).
func height(x: float, z: float) -> float:
	var q := Vector2(x, z) + 300.0 * Vector2(_warp.get_noise_2d(x, z), _warp.get_noise_2d(x + 5000.0, z - 3000.0))
	# the valley floor: falls gently from the cirque to the entrance, rises towards the sides
	var off := absf(q.x - _axis_point(q.y).x)
	var behind := maxf(CIRQUE.y - q.y, 0.0)    # the cirque's back wall curls round
	var h := FLOOR + 160.0 * smoothstep(HALF, CIRQUE.y, q.y) + 550.0 * smoothstep(700.0, 3200.0, sqrt(off * off + behind * behind))
	for r in ridges:
		var box: Rect2 = r[6]
		if not box.has_point(q):
			continue             # too far from this ridge to be on its flanks
		var a: Vector2 = r[0]
		var ab: Vector2 = r[1] - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var top := lerpf(r[2], r[3], t) - SADDLE * minf(r[2], r[3]) * 4.0 * t * (1.0 - t)
		var u := 1.0 - q.distance_to(a + ab * t) / lerpf(r[4], r[5], t)
		if u <= 0.0:
			continue
		# long steady ski slopes (the linear part, 15-30 deg) under a steep, sharp crest
		h = _smax(h, top * (0.34 * u + 0.66 * pow(u, 3.4)), 160.0)
	# a gentle way over every col: a broad trough down both sides (into the cirque and out to the
	# next valley), so the pass is skiable and never blocked by a spur
	for ci in cols.size():
		var c := cols[ci]
		var p := Vector2(c.x, c.z)
		var d := col_dirs[ci]
		var along := (q - p).dot(d)
		var across := absf((q - p).dot(Vector2(-d.y, d.x)))
		var w := (1.0 - smoothstep(180.0, 520.0, across)) * (1.0 - smoothstep(1300.0, 1800.0, absf(along)))
		if w > 0.0:
			var trough := c.y - 0.36 * absf(along) + 0.0006 * across * across
			h = lerpf(h, minf(h, trough), w)
	# arêtes and couloirs, stronger the higher you go
	var r := _ridge.get_noise_2d(q.x, q.y)
	h += r * 200.0 * smoothstep(1500.0, 2400.0, h) + r * 50.0 * smoothstep(200.0, 900.0, h)
	h += _soft.get_noise_2d(x, z) * 35.0 * smoothstep(0.0, 600.0, h)
	# the valley floor, gently rolling
	var ground := FLOOR + 14.0 * _soft.get_noise_2d(x * 0.5, z * 0.5)
	h = _smax(h, ground, 90.0)
	# flat ground for the village
	if village_level > -INF:
		var dv := Vector2(x, z).distance_to(village)
		h = lerpf(h, village_level, 1.0 - smoothstep(VILLAGE_RADIUS * 0.6, VILLAGE_RADIUS * 1.3, dv))
	# the lake bowl
	var dl := Vector2(x, z).distance_to(Vector2(lake.x, lake.y))
	h = lerpf(h, lake_level - 8.0, 1.0 - smoothstep(lake.z - 40.0, lake.z + 420.0, dl))
	return h


## Surface normal from central differences (e metres apart).
func normal(x: float, z: float, e := 8.0) -> Vector3:
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## How bare the rock is at height y with this normal, 0 (snow) to 1 (rock): steep faces high up.
static func rockiness(y: float, n: Vector3) -> float:
	return (1.0 - smoothstep(ROCK_STEEP - 0.06, ROCK_STEEP + 0.04, n.y)) * smoothstep(350.0, 700.0, y)


## Which piste colour a slope with this normal suits: 0 green, 1 blue, 2 red, 3 black, -1 none
## (too flat to glide or too steep to ski). Bands in degrees: 6-17, 17-24, 24-31, 31-40.
static func piste_level(n: Vector3) -> int:
	var deg := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	if deg < 6.0 or deg >= 40.0:
		return -1
	if deg < 17.0:
		return 0
	if deg < 24.0:
		return 1
	if deg < 31.0:
		return 2
	return 3


## Forest density at (x, z) for ground height h and normal n, 0 to 1.
func forest(x: float, z: float, h: float, n: Vector3) -> float:
	var line := TREE_LINE + 140.0 * _soft.get_noise_2d(x * 1.3 + 900.0, z * 1.3)
	var f := 1.0 - smoothstep(line - 160.0, line, h)
	f *= smoothstep(0.8, 0.88, n.y)
	# clearings and stands
	f *= smoothstep(-0.15, 0.25, _soft.get_noise_2d(x * 2.2 - 300.0, z * 2.2 + 700.0))
	if Vector2(x, z).distance_to(village) < VILLAGE_RADIUS * 0.8:
		f = 0.0
	if Vector2(x, z).distance_to(Vector2(lake.x, lake.y)) < lake.z + 50.0:
		f = 0.0
	return f


## The main summit's height and where it is.
func summit() -> Vector3:
	var best := Vector3(0, -INF, 0)
	var p: Vector2 = peaks[0][0]
	for dz in range(-300, 301, 20):
		for dx in range(-300, 301, 20):
			var y := height(p.x + dx, p.y + dz)
			if y > best.y:
				best = Vector3(p.x + dx, y, p.y + dz)
	return best


## Smooth maximum (polynomial, blend width k).
static func _smax(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(a, b, h) + k * h * (1.0 - h)


## Deterministic 0..1 hash of a grid cell.
static func rnd(i: int, j: int, salt: int) -> float:
	var n := i * 374761393 + j * 668265263 + salt * 2147483647
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0
