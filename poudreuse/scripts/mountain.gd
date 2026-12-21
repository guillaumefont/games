class_name Mountain
extends RefCounted
## A whole mountain range, on its own (Guillaume, 2026-12-21: "start building a mountain, forget the
## slopes for now"). Node-free and deterministic for a seed: `height(x, z)` and `rock(x, z)` are
## pure functions, so the viewer, the tests and later the game can all share them.
##
## The tile is SIZE metres square, centred on the origin; +z points down the valley (towards the
## viewer, as in the ski game), y is up, 1 unit = 1 metre. A crest with the main summit runs
## along the back, three spurs come down from it and frame four big basins (Guillaume,
## 2026-12-21: "expand so you can find a lot of places to put ski slopes"); the forest climbs
## from a flat valley with a village and a frozen lake at the front.

const SIZE := 8000.0
const HALF := SIZE * 0.5
const FLOOR := 40.0              # valley floor
const LAKE_LEVEL := 28.0
const TREE_LINE := 720.0         # firs thin out above this (with some noise)
const ROCK_STEEP := 0.64         # normal.y below this is bare rock (about 50 degrees)

## The range, as ridge lines: [[x, z, height, base radius], ...] chains. A ridge between two points
## sags in a saddle between them. The back crest carries the main summit; three spurs come down
## towards the valley and split the mountain into four big basins (bowls under the crest, long
## shoulders down the spurs): room for many pistes. Jittered per seed.
const CHAINS := [
	[[-3500, -3100, 2000, 2600], [-1900, -2900, 2400, 3000], [-300, -3100, 2800, 3300],
		[1400, -2800, 2300, 3000], [3100, -3100, 2100, 2600]],
	[[-1900, -2900, 2400, 3000], [-2300, -1000, 1800, 2400], [-2550, 900, 1250, 2100], [-2800, 2600, 600, 1500]],
	[[1400, -2800, 2300, 3000], [1950, -800, 1700, 2400], [2350, 1100, 1150, 2000], [2600, 2700, 550, 1400]],
	[[-300, -3100, 2800, 3300], [-150, -1200, 1650, 2300], [150, 900, 900, 1700], [250, 2300, 350, 1100]],
]
const SADDLE := 0.16             # a ridge sags this fraction of its lower end between two points

var seed := 1
## Ridge segments: [Vector2 a, Vector2 b, height a, height b, radius a, radius b, Rect2 reach].
var ridges: Array = []
## Peaks: [Vector2 position, height, radius], highest first (for clouds and the summit).
var peaks: Array = []
var lake := Vector3.ZERO         # x, z, radius
var village := Vector2.ZERO
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _soft: FastNoiseLite


func _init(s := 1) -> void:
	seed = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var moved := {}              # shared points move together
	for chain in CHAINS:
		var pts := []
		for c in chain:
			var key := "%d,%d" % [c[0], c[1]]
			if not moved.has(key):
				moved[key] = [Vector2(c[0] + rng.randf_range(-260, 260), c[1] + rng.randf_range(-220, 220)),
					c[2] * rng.randf_range(0.88, 1.08), c[3]]
				if c[2] > 1500:
					peaks.append(moved[key])
			pts.append(moved[key])
		for k in pts.size() - 1:
			var box := Rect2(pts[k][0], Vector2.ZERO).expand(pts[k + 1][0]).grow(maxf(pts[k][2], pts[k + 1][2]))
			ridges.append([pts[k][0], pts[k + 1][0], pts[k][1], pts[k + 1][1], pts[k][2], pts[k + 1][2], box])
	peaks.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	lake = Vector3(side * rng.randf_range(1100, 1600), rng.randf_range(3200, 3450), rng.randf_range(230, 300))
	village = Vector2(-side * rng.randf_range(500, 1100), rng.randf_range(3250, 3450))
	_warp = _noise(s, 1.0 / 1800.0, 3, FastNoiseLite.FRACTAL_FBM)
	_ridge = _noise(s + 1, 1.0 / 1300.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_soft = _noise(s + 2, 1.0 / 600.0, 3, FastNoiseLite.FRACTAL_FBM)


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
	# the whole range leans up towards the crest at the back
	var h := FLOOR + 900.0 * smoothstep(3500.0, -3800.0, z)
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
	# arêtes and couloirs, stronger the higher you go
	var r := _ridge.get_noise_2d(q.x, q.y)
	h += r * 260.0 * smoothstep(1300.0, 2300.0, h) + r * 60.0 * smoothstep(200.0, 900.0, h)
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
