class_name Mountain
extends RefCounted
## The mountain (Guillaume, 2026-12-21: "start building a mountain, forget the slopes for now";
## then "forget the randomly generated mountain. The mountain should be carefully hand drawn by
## you, so that it's always interesting, well structured, it's a static mountain"). One fixed
## mountain: every crest point, spur, col and the village are placed by hand below; only the fine
## texture (rock arêtes, rolls) comes from fixed noise. Node-free: `height(x, z)` is a pure
## function, so the viewer, the tests and the game all share it.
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

const SIZE := 14000.0
const HALF := SIZE * 0.5
const FLOOR := 40.0              # valley floor
const TREE_LINE := 1300.0         # firs thin out above this (with some noise)
const ROCK_STEEP := 0.64         # normal.y below this is bare rock (about 50 degrees)

## The crest, a horseshoe from the front left, round the back, to the front right:
## [x, z, height, base radius]. Jittered per seed; index MAIN is the main summit.
const CREST := [
	[-2800, 6500, 1500, 2100],
	[-3500, 4600, 1900, 2500],
	[-3900, 2000, 2300, 2900],
	[-4220, 40, 2500, 3400],
	[-4750, -1580, 2400, 3300],
	[-3310, -2740, 2800, 3500],
	[-3160, -4660, 2550, 3400],
	[-1670, -5260, 2600, 3400],
	[-760, -5090, 3000, 3600],
	[240, -6260, 3300, 3900],
	[1360, -5170, 2900, 3600],
	[2740, -4890, 2600, 3400],
	[3790, -3710, 2500, 3300],
	[3680, -2660, 2800, 3500],
	[4410, -1650, 2400, 3300],
	[4200, 20, 2500, 3400],
	[4300, 2200, 2300, 2900],
	[3900, 4700, 1900, 2500],
	[2800, 6500, 1500, 2100],
]
const MAIN := 9
const COL_GAPS := [1, 6, 16]      # crest gaps (k to k+1) that dip to a pass: left side, back, right side
const COL_HEIGHTS := [1300, 1950, 1300]
## Spurs: [crest summit, mid x, mid z, mid height (fraction of the summit's), tip x, tip z, tip
## height (fraction)]. They split the arc into sectors: the Marmottes on the left, the Chamois and
## Glacier at the back, the Bouquetins and Edelweiss on the right.
const SPURS := []
## The ski bowl round the village, drawn as terraces: [fraction of the way from the village to
## the crest, height above the village]. A green apron, a blue band, the mid-station bench, a long
## red band, the upper bench, the black faces, the top bench under the rock walls. Real stations
## step up like this; it leaves room for pistes that stop halfway and lifts that start on a bench.
const SKI_BANDS := [
	[0.19, 0.0], [0.31, 90.0], [0.44, 270.0], [0.52, 300.0], [0.70, 620.0], [0.77, 650.0],
	[0.90, 970.0], [0.95, 1000.0], [1.05, 1700.0],
]
## Spurs on the terraces: [from, to, height above the terraces at from, at to]; half width.
const SKI_SPURS := [
	[Vector2(-3380, -2780), Vector2(-2580, -2260), 550.0, 140.0],
	[Vector2(-2580, -2260), Vector2(-1970, -1870), 140.0, 10.0],
	[Vector2(-770, -5180), Vector2(-580, -4090), 550.0, 140.0],
	[Vector2(-580, -4090), Vector2(-440, -3280), 140.0, 10.0],
	[Vector2(1390, -5270), Vector2(1070, -4160), 550.0, 140.0],
	[Vector2(1070, -4160), Vector2(830, -3330), 140.0, 10.0],
	[Vector2(3750, -2700), Vector2(2880, -2200), 550.0, 140.0],
	[Vector2(2880, -2200), Vector2(2220, -1820), 140.0, 10.0],
]
const SPUR_WIDTH := 520.0
## Lobes (Guillaume, on build 1015: "the cirque is too regular, add lobes to a bigger cirque, so
## the landscape is not so monotonous"): combes scooped into the terraces, each a bowl of its own
## that opens down towards the village, with the spurs left standing between them. [angle round
## the arc (deg: 0 left, 90 back, 180 right), its middle as a fraction of the way to the crest,
## half length up the slope (m), half width (m), depth (m)]. Shallow enough at their lower lip
## (depth / length < 0.2) that a combe's floor always runs out downhill, never into a hollow.
const LOBES := [
	[14.0, 0.62, 1500.0, 900.0, 140.0], [56.0, 0.62, 1700.0, 1050.0, 170.0],
	[93.0, 0.64, 1900.0, 950.0, 190.0], [126.0, 0.62, 1600.0, 1000.0, 150.0],
	[166.0, 0.62, 1300.0, 800.0, 120.0],
]
const BEND := 280.0              # the valley's bend below the cirque
const VILLAGE := Vector2(40, -560)
const LAKE := Vector3(170, 3100, 330)
const STATIC := 1                # the fixed mountain's noise seed
const CIRQUE := Vector2(0, -1960)  # the middle of the cirque floor
const SADDLE := 0.16             # a ridge sags this fraction of its lower end between two points

## Seed of the fixed fine noise (the station's rolls and the firs use it too).
var seed := STATIC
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
const VILLAGE_RADIUS := 750.0    # the flat for the village and the lifts' bottom stations
## Outward direction of each col (over the crest, away from this valley).
var col_dirs: Array[Vector2] = []
## The valley's middle line, cirque to entrance (three points, z increasing).
var axis: Array = []
var _crest_r := PackedFloat32Array()  # village to crest, every 5 degrees
var _spur_lines: Array = SKI_SPURS
var _lobes: Array = []           # [middle, up-slope direction, half length, half width, depth]
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _soft: FastNoiseLite


func _init() -> void:
	var crest := []
	for k in CREST.size():
		var c: Array = CREST[k]
		var pt := [Vector2(c[0], c[1]), float(c[2]), float(c[3])]
		crest.append(pt)
		if c[2] > 2100:
			peaks.append(pt)
	axis = [CIRQUE, Vector2(BEND, 2100), Vector2(-BEND * 0.4, HALF + 400)]
	for k in CREST.size() - 1:
		var a: Array = crest[k]
		var b: Array = crest[k + 1]
		var gi := COL_GAPS.find(k)
		if gi >= 0:
			var mid: Vector2 = (a[0] + b[0]) * 0.5
			var col := [mid, float(COL_HEIGHTS[gi]), 2500.0]
			var out := (mid - _axis_point(maxf(mid.y, CIRQUE.y))).normalized()
			cols.append(Vector3(mid.x, col[1], mid.y))
			col_dirs.append(out)
			_add_ridge(a, col)
			_add_ridge(col, b)
		else:
			_add_ridge(a, b)
	# spurs, drawn by hand: from a crest summit into the valley, splitting the arc into sectors
	for sp in SPURS:
		var from: Array = crest[sp[0]]
		var mid := [Vector2(sp[1], sp[2]), from[1] * sp[3], 1700.0]
		var tip := [Vector2(sp[4], sp[5]), from[1] * sp[6], 1150.0]
		_add_ridge(from, mid)
		_add_ridge(mid, tip)
	_crest_r = _crest_distances(crest)
	for lb in LOBES:
		var ang := deg_to_rad(180.0 + lb[0])
		var dir := Vector2(cos(ang), sin(ang))
		var at: Vector2 = VILLAGE + dir * lb[1] * _crest_at(dir)
		_lobes.append([at, dir, lb[2], lb[3], lb[4]])
	peaks.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	lake = LAKE
	village = VILLAGE
	_warp = _noise(STATIC, 1.0 / 2500.0, 3, FastNoiseLite.FRACTAL_FBM)
	_ridge = _noise(STATIC + 1, 1.0 / 1800.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_soft = _noise(STATIC + 2, 1.0 / 600.0, 3, FastNoiseLite.FRACTAL_FBM)
	# the lake sits a little below the valley floor where it lies, the village on the floor
	var r := lake.z
	lake.z = -1000.0             # no bowl and no village square while measuring the floor
	village_level = -INF
	lake_level = height(lake.x, lake.y) - 6.0
	village_level = height(village.x, village.y)
	lake.z = r


## How far the crest stands from the village in direction d (from the village).
func _crest_at(d: Vector2) -> float:
	var ang := fposmod(atan2(d.y, d.x), TAU) / TAU * _crest_r.size()
	var i := int(ang) % _crest_r.size()
	return lerpf(_crest_r[i], _crest_r[(i + 1) % _crest_r.size()], ang - floorf(ang))


## How far the crest stands from the village, every 5 degrees round (far where no crest).
func _crest_distances(crest: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in 72:
		var dir := Vector2.from_angle(TAU * k / 72.0)
		var best := 1e6
		for c in crest.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(VILLAGE, VILLAGE + dir * 12000.0,
				crest[c][0], crest[c + 1][0])
			if hit != null:
				best = minf(best, VILLAGE.distance_to(hit))
		out.append(best)
	# smoothed round the arc (+-10 deg), so the terraces flow round the lobes instead of folding
	var smooth := PackedFloat32Array()
	for k in 72:
		var sum := 0.0
		var cnt := 0.0
		for j in range(-2, 3):
			var v := out[(k + j + 72) % 72]
			if v < 1e5:
				sum += v
				cnt += 1.0
		smooth.append(sum / cnt if cnt > 0.0 and out[k] < 1e5 else out[k])
	return smooth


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
	var q := Vector2(x, z) + 420.0 * Vector2(_warp.get_noise_2d(x, z), _warp.get_noise_2d(x + 5000.0, z - 3000.0))
	# the valley floor: falls gently from the cirque to the entrance, rises towards the sides
	var off := absf(q.x - _axis_point(q.y).x)
	var behind := maxf(CIRQUE.y - q.y, 0.0)    # the cirque's back wall curls round
	var h := FLOOR + 160.0 * smoothstep(HALF, CIRQUE.y, q.y) + 700.0 * smoothstep(980.0, 4480.0, sqrt(off * off + behind * behind))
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
		var w := (1.0 - smoothstep(250.0, 730.0, across)) * (1.0 - smoothstep(1800.0, 2500.0, absf(along)))
		if w > 0.0:
			var trough := c.y - 0.36 * absf(along) + 0.00045 * across * across
			h = lerpf(h, minf(h, trough), w)
	# the ski bowl, shaped by hand round the village (see SKI_BANDS)
	var bowl := Vector2.ZERO
	if village_level > -INF:
		bowl = _ski_bowl(q)
		h = lerpf(h, bowl.x, bowl.y)
	# arêtes and couloirs, stronger the higher you go
	var r := _ridge.get_noise_2d(q.x, q.y)
	h += r * 260.0 * smoothstep(1900.0, 3100.0, h) + r * 60.0 * smoothstep(250.0, 1200.0, h) * (1.0 - 0.7 * bowl.y)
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


## The station's ground at q: the terraces of SKI_BANDS round the village, scaled to the
## crest in that direction, with the spurs standing on them as ridges between the sectors.
## Returns (height, weight): the weight fades out on the open side and up at the crest.
func _ski_bowl(q: Vector2) -> Vector2:
	var d := q - village
	var w := 1.0 - smoothstep(-140.0, 980.0, d.y)
	if w <= 0.0:
		return Vector2.ZERO
	var r := d.length()
	var f := r / _crest_at(d)
	w *= 1.0 - smoothstep(0.93, 1.03, f)
	if w <= 0.0:
		return Vector2.ZERO
	var y := 0.0
	var prev: Array = SKI_BANDS[0]
	for k in range(1, SKI_BANDS.size()):
		var b: Array = SKI_BANDS[k]
		if f <= b[0]:
			y = lerpf(prev[1], b[1], clampf((f - prev[0]) / (b[0] - prev[0]), 0.0, 1.0))
			break
		y = b[1]
		prev = b
	# the lobes: combes scooped out of the terraces
	var scoop := 0.0
	for lb in _lobes:
		var o: Vector2 = q - lb[0]
		var along: float = o.dot(lb[1]) / lb[2]
		var across: float = o.dot(Vector2(-lb[1].y, lb[1].x)) / lb[3]
		var e := along * along + across * across
		if e < 1.0:
			scoop = maxf(scoop, lb[4] * (1.0 - e) * (1.0 - e))
	y -= scoop
	# the spurs: ridges standing on the terraces, highest at the crest end
	var ridge := 0.0
	for sp in _spur_lines:
		var a: Vector2 = sp[0]
		var ab: Vector2 = sp[1] - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var u := 1.0 - q.distance_to(a + ab * t) / SPUR_WIDTH
		if u > 0.0:
			ridge = maxf(ridge, lerpf(sp[2], sp[3], t) * u * u * (3.0 - 2.0 * u))
	return Vector2(village_level + y + ridge, w)


## Surface normal from central differences (e metres apart).
func normal(x: float, z: float, e := 8.0) -> Vector3:
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## How bare the rock is at height y with this normal, 0 (snow) to 1 (rock): steep faces high up.
static func rockiness(y: float, n: Vector3) -> float:
	return (1.0 - smoothstep(ROCK_STEEP - 0.06, ROCK_STEEP + 0.04, n.y)) * smoothstep(450.0, 900.0, y)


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
