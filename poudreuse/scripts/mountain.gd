class_name Mountain
extends RefCounted
## A whole mountain, on its own (Guillaume, 2026-12-21: "start building a mountain, forget the
## slopes for now"). Node-free and deterministic for a seed: `height(x, z)` and `rock(x, z)` are
## pure functions, so the viewer, the tests and later the game can all share them.
##
## The tile is SIZE metres square, centred on the origin; +z points down the valley (towards the
## viewer, as in the ski game), y is up, 1 unit = 1 metre. The main peak stands at the back,
## two shoulders frame it, broad snow bowls fall from it between ridges, the forest climbs from
## a flat valley with a village and a frozen lake at the front.

const SIZE := 4000.0
const HALF := SIZE * 0.5
const FLOOR := 40.0              # valley floor
const LAKE_LEVEL := 28.0
const TREE_LINE := 720.0         # firs thin out above this (with some noise)
const ROCK_STEEP := 0.64         # normal.y below this is bare rock (about 50 degrees)

var seed := 1
## Peaks: [Vector2 position, height, radius]. The first is the main summit.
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
	peaks = [
		[Vector2(rng.randf_range(-260, 260), rng.randf_range(-900, -700)), rng.randf_range(2250, 2450), 2500.0],
		[Vector2(rng.randf_range(-1500, -1150), rng.randf_range(-1250, -850)), rng.randf_range(1350, 1550), 1500.0],
		[Vector2(rng.randf_range(1150, 1500), rng.randf_range(-1150, -700)), rng.randf_range(1250, 1450), 1450.0],
		[Vector2(rng.randf_range(-500, 500), rng.randf_range(-1950, -1750)), rng.randf_range(1500, 1700), 1300.0],
	]
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	lake = Vector3(side * rng.randf_range(650, 950), rng.randf_range(1400, 1550), rng.randf_range(190, 240))
	village = Vector2(-side * rng.randf_range(250, 550), rng.randf_range(1450, 1600))
	_warp = _noise(s, 1.0 / 1400.0, 3, FastNoiseLite.FRACTAL_FBM)
	_ridge = _noise(s + 1, 1.0 / 1100.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_soft = _noise(s + 2, 1.0 / 500.0, 3, FastNoiseLite.FRACTAL_FBM)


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
	var q := Vector2(x, z) + 220.0 * Vector2(_warp.get_noise_2d(x, z), _warp.get_noise_2d(x + 5000.0, z - 3000.0))
	var h := 0.0
	for pk in peaks:
		var t := clampf(1.0 - q.distance_to(pk[0]) / pk[2], 0.0, 1.0)
		# a steady ski slope (the linear part, ~20 deg on the main peak) under a steep, sharp top
		h = _smax(h, pk[1] * (0.5 * t + 0.5 * pow(t, 2.6)), 160.0)
	# arêtes and couloirs, stronger the higher you go
	var r := _ridge.get_noise_2d(q.x, q.y)
	h += r * 260.0 * smoothstep(300.0, 1500.0, h)
	h += _soft.get_noise_2d(x, z) * 35.0 * smoothstep(0.0, 600.0, h)
	# the valley floor, gently rolling
	var ground := FLOOR + 14.0 * _soft.get_noise_2d(x * 0.5, z * 0.5)
	h = _smax(h, ground, 90.0)
	# flat ground for the village
	var dv := Vector2(x, z).distance_to(village)
	h = lerpf(h, FLOOR + 4.0, 1.0 - smoothstep(200.0, 650.0, dv))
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


## Forest density at (x, z) for ground height h and normal n, 0 to 1.
func forest(x: float, z: float, h: float, n: Vector3) -> float:
	var line := TREE_LINE + 140.0 * _soft.get_noise_2d(x * 1.3 + 900.0, z * 1.3)
	var f := 1.0 - smoothstep(line - 160.0, line, h)
	f *= smoothstep(0.8, 0.88, n.y)
	# clearings and stands
	f *= smoothstep(-0.15, 0.25, _soft.get_noise_2d(x * 2.2 - 300.0, z * 2.2 + 700.0))
	if Vector2(x, z).distance_to(village) < 320.0:
		f = 0.0
	if Vector2(x, z).distance_to(Vector2(lake.x, lake.y)) < lake.z + 50.0:
		f = 0.0
	return f


## The main summit's height and where it is.
func summit() -> Vector3:
	var best := Vector3(0, -INF, 0)
	var p: Vector2 = peaks[0][0]
	for dz in range(-200, 201, 20):
		for dx in range(-200, 201, 20):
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
