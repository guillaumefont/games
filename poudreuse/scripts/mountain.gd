class_name Mountain
extends RefCounted
## A whole mountain range, on its own (Guillaume, 2026-12-21: "start building a mountain, forget the
## slopes for now"). Node-free and deterministic for a seed: `height(x, z)` and `rock(x, z)` are
## pure functions, so the viewer, the tests and later the game can all share them.
##
## The tile is SIZE metres square, centred on the origin; y is up, 1 unit = 1 metre. It is a
## cirque (Guillaume, 2026-12-21: "a mountain cirque, with mountains all around", after "expand so
## you can find a lot of places to put ski slopes"): a ring of peaks all round, the highest at the
## back (-z), spurs reaching in from the ring and splitting its inner side into big bowls, and a
## basin in the middle with the village, a frozen lake and the forest.

const SIZE := 10000.0
const HALF := SIZE * 0.5
const FLOOR := 40.0              # valley floor
const LAKE_LEVEL := 28.0
const TREE_LINE := 950.0         # firs thin out above this (with some noise)
const ROCK_STEEP := 0.64         # normal.y below this is bare rock (about 50 degrees)

const RING := 3700.0             # radius of the crest all round
const RING_PEAKS := 9            # summits on the crest
const COLS := 3                  # low passes in the crest, towards the next valleys
const SPURS := 4                 # ridges reaching in from the crest towards the basin
const BASIN := 1300.0            # the flat middle (radius)
const SADDLE := 0.16             # a ridge sags this fraction of its lower end between two points

var seed := 1
## Ridge segments: [Vector2 a, Vector2 b, height a, height b, radius a, radius b, Rect2 reach].
var ridges: Array = []
## Peaks: [Vector2 position, height, radius], highest first (for clouds and the summit).
var peaks: Array = []
var lake := Vector3.ZERO         # x, z, radius
## The passes in the crest (x, height, z): where a skier will cross into the next valley.
var cols: Array[Vector3] = []
var village := Vector2.ZERO
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _soft: FastNoiseLite


func _init(s := 1) -> void:
	seed = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	# the crest: a closed ring, a little squarer than a circle so the corners are mountains too
	var ring := []
	var main := rng.randi_range(-1, 1)          # the main summit sits at the back, give or take
	for k in RING_PEAKS:
		var dir := _ring_dir(k + rng.randf_range(-0.15, 0.15), RING_PEAKS)
		var hgt := rng.randf_range(1900.0, 2450.0)
		if k == posmod(main, RING_PEAKS):
			hgt = rng.randf_range(2850.0, 3050.0)
		var pt := [dir * _ring_radius(dir) * rng.randf_range(0.94, 1.03), hgt, rng.randf_range(2500.0, 2800.0)]
		ring.append(pt)
		peaks.append(pt)
	# cols: a few of the crest's gaps dip to a pass (one to the front, one each side, give or take)
	var col_gaps := []
	var start := RING_PEAKS / 2 - 1 + rng.randi_range(0, 1)
	for c in COLS:
		col_gaps.append(posmod(start + c * RING_PEAKS / COLS, RING_PEAKS))
	for k in RING_PEAKS:
		var a: Array = ring[k]
		var b: Array = ring[(k + 1) % RING_PEAKS]
		if k in col_gaps:
			var dir := _ring_dir(k + 0.5, RING_PEAKS)
			var col := [dir * _ring_radius(dir), rng.randf_range(1050.0, 1250.0), 1900.0]
			cols.append(Vector3(col[0].x, col[1], col[0].y))
			_add_ridge(a, col)
			_add_ridge(col, b)
		else:
			_add_ridge(a, b)
	# spurs: from crest summits evenly round the ring, reaching in and splitting it into bowls
	var first := rng.randi_range(0, 1)
	for k in SPURS:
		var from: Array = ring[(first + k * RING_PEAKS / SPURS) % RING_PEAKS]
		var dir := -(from[0] as Vector2).normalized().rotated(rng.randf_range(-0.2, 0.2))
		var mid := [from[0] + dir * rng.randf_range(800.0, 1000.0), from[1] * rng.randf_range(0.6, 0.68), 1800.0]
		var tip := [mid[0] + dir * rng.randf_range(600.0, 800.0), from[1] * rng.randf_range(0.28, 0.34), 1200.0]
		_add_ridge(from, mid)
		_add_ridge(mid, tip)
	peaks.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	# the village near the middle, the lake beside it
	var va := rng.randf() * TAU
	village = Vector2(cos(va), sin(va)) * rng.randf_range(100.0, 300.0)
	var la := va + PI + rng.randf_range(-0.8, 0.8)
	lake = Vector3(cos(la) * rng.randf_range(900.0, 1100.0), sin(la) * rng.randf_range(900.0, 1100.0), rng.randf_range(230, 300))
	_warp = _noise(s, 1.0 / 1800.0, 3, FastNoiseLite.FRACTAL_FBM)
	_ridge = _noise(s + 1, 1.0 / 1300.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_soft = _noise(s + 2, 1.0 / 600.0, 3, FastNoiseLite.FRACTAL_FBM)


static func _ring_dir(k: float, n: int) -> Vector2:
	var ang := TAU * k / n
	return Vector2(sin(ang), -cos(ang))      # k = 0 is straight back (-z)


static func _ring_radius(dir: Vector2) -> float:
	return RING * (0.4 / maxf(absf(dir.x), absf(dir.y)) + 0.6)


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
	# the cirque's floor rises gently from the basin towards the crest
	var h := FLOOR + 600.0 * smoothstep(BASIN, RING + 300.0, q.length())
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
		h = _smax(h, top * (0.72 * u + 0.28 * pow(u, 4.0)), 160.0)
	# a gentle way over every col: a broad trough down both sides (into the cirque and out to the
	# next valley), so the pass is skiable and never blocked by a spur
	for c in cols:
		var p := Vector2(c.x, c.z)
		var d := p.normalized()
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
	var dv := Vector2(x, z).distance_to(village)
	h = lerpf(h, FLOOR + 4.0, 1.0 - smoothstep(260.0, 700.0, dv))
	# the lake bowl
	var dl := Vector2(x, z).distance_to(Vector2(lake.x, lake.y))
	h = lerpf(h, LAKE_LEVEL - 8.0, 1.0 - smoothstep(lake.z - 40.0, lake.z + 420.0, dl))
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
	if Vector2(x, z).distance_to(village) < 360.0:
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
