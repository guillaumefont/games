class_name OldLines
extends RefCounted
## The lines other people and animals have left on the mountain before today's ride. Nothing is stored
## but where they go: `reveal` draws the pieces that lie in a strip of the trail's picture as it comes in.

const ACROSS := 9                      # lines side by side on a run
const CELL := 32.0
const STEP := 1.4

var _runs := {}                        # cell -> [[place, way across, m from the top, half the run, seed, clumps], ..]
var _loose := {}                       # cell -> [[from, to, kind], ..]: off the runs, 0 a board, 1 paws


func setup(m: Mountain) -> void:
	for p: Dictionary in m.info.pistes:
		var s := 0.0
		for i in p.line.size() - 1:
			var a := Vector2(p.line[i][0], p.line[i][1])
			var b := Vector2(p.line[i + 1][0], p.line[i + 1][1])
			var n := maxi(roundi(a.distance_to(b) / STEP), 1)
			var way := (b - a).normalized().orthogonal()
			for k in n:
				_put(_runs, a.lerp(b, float(k) / n), [a.lerp(b, float(k) / n), way, s + k * STEP, p.half - 1.5, hash(p.name) % 97, p.clumps])
			s += n * STEP
	# down the open faces, each its own way
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 420:
		var at := Vector2(rng.randf_range(-1150, 800), rng.randf_range(-600, 1420))
		if i >= 300:                         # and in the east valley
			at.x = at.x * 0.45 + 1870.0
		if i % 3 == 0:
			_wander(m, at, 0.0, 1.0, 0.0, 1, rng)
			continue
		# friends go down together, one beside the other
		var phase := rng.randf_range(0, TAU)
		var long := rng.randf_range(16, 34)
		var much := rng.randf_range(0.35, 0.8)
		for k in rng.randi_range(1, 4):
			_wander(m, at + Vector2(k * 3.2, rng.randf_range(-6, 6)), phase + k * 0.3, long, much, 0, rng)


## Follows the slope from `at`, swinging from side to side; a fox goes across it instead.
func _wander(m: Mountain, at: Vector2, phase: float, long: float, much: float, kind: int, rng: RandomNumberGenerator) -> void:
	var step := STEP if kind == 0 else 0.9
	var heading := rng.randf_range(0, TAU)
	var s := 0.0
	for i in rng.randi_range(120, 360):
		var g := m.ground(at.x, at.y)
		if g.r > 0.35 or g.b > 0.5 or m.stands(at.x, at.y, 1.0) != Vector3.INF or not m.inside(at.x, at.y, 60.0):
			return
		var q := m.quick(at.x, at.y)
		var fall := -Vector2(q.x, q.z)
		if kind == 0:
			if fall.length() < 0.12:
				return
			# a board comes round, it doesn't turn on the spot
			var want := fall.angle() + much * sin(s * TAU / long + phase)
			heading = want if i == 0 else lerp_angle(heading, want, 0.22)
		else:
			heading += rng.randf_range(-0.12, 0.12)
		var to := at + Vector2.from_angle(heading) * step
		_put(_loose, at, [at, to, kind, i])
		at = to
		s += step


func _put(where: Dictionary, at: Vector2, what: Array) -> void:
	var c := Vector2i((at / CELL).floor())
	if not where.has(c):
		where[c] = []
	where[c].append(what)


## Side of the line `k` on a run, `s` m from its top.
static func _aside(k: int, s: float, half: float, seed_: int) -> float:
	var a := k * 2.4 + seed_
	var swing := sin(s * TAU / (38.0 + 9.0 * sin(a)) + a * 3.0) * (0.10 + 0.22 * absf(sin(a * 1.7)))
	return clampf((float(k) + 0.5) / ACROSS * 1.7 - 0.85 + swing + 0.18 * sin(s * 0.013 + a), -0.97, 0.97) * half


## Side of line `k` on a run that parts round clumps of trees: everybody goes round each on the side they come to it on, and stays there.
static func beside(k: int, s: float, half: float, seed_: int, clumps: Array) -> float:
	var x := _aside(k, s, half, seed_)
	for c: float in clumps:
		if absf(s - c) < 56.0:
			var side := -1.0 if _aside(k, c - 56.0, half, seed_) < 0.0 else 1.0
			return lerpf(x, side * (11.0 + absf(x) * 0.75), smoothstep(56.0, 24.0, absf(s - c)))
	return x


## Every piece that starts in `box` (m): `draw` takes from, to, width (m), tone.
func reveal(box: Rect2, draw: Callable) -> void:
	# and those that start just outside and reach in: the strip was wiped, their ends with it
	box = box.grow(STEP * 1.5 + 0.5)
	var lo := Vector2i((box.position / CELL).floor())
	var hi := Vector2i((box.end / CELL).floor())
	# a line starts up to a run's half width from the middle of the run, where it is filed
	for x in range(lo.x - 1, hi.x + 2):
		for y in range(lo.y - 1, hi.y + 2):
			var c := Vector2i(x, y)
			for r: Array in _runs.get(c, []):
				var p: Vector2 = r[0]
				if not box.grow(r[3] + (2.0 if r[5].is_empty() else 14.0)).has_point(p):
					continue
				var way: Vector2 = r[1]
				var on := way.orthogonal() * -STEP
				for k in ACROSS:
					# each comes and goes
					if r[2] < fposmod(k * 7.3 + r[4], 23.0) or sin(r[2] * 0.011 + k * 1.9 + r[4]) < -0.35:
						continue
					var a := p + way * beside(k, r[2], r[3], r[4], r[5])
					if box.has_point(a):
						var b := p + on + way * beside(k, r[2] + STEP, r[3], r[4], r[5])
						draw.call(a, b, 0.62, 0.035)
						draw.call(a - (b - a) * 0.4, b, 0.24, -0.075)      # over the seam with the last piece
			for l: Array in _loose.get(c, []):
				if box.has_point(l[0]):
					if l[2] == 0:
						draw.call(l[0], l[1], 0.95, 0.07)
						draw.call(l[0] - (l[1] - l[0]) * 0.4, l[1], 0.40, -0.13)
					elif l[3] % 9 != 8:
						var at: Vector2 = l[0]
						var off: Vector2 = (l[1] - at).orthogonal() * (0.16 if l[3] % 2 else -0.16)
						draw.call(at + off, at + off + (l[1] - at) * 0.28, 0.24, -0.14)
