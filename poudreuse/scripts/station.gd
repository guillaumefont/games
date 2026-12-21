class_name Station
extends RefCounted
## The whole ski station as terrain a Skier can roam (Guillaume, 2026-12-21: "I want to roam in
## the station, all slopes available, and challenge starts when I cross flags"). The Mountain's
## snow everywhere, groomed along every piste of the Resort: HALF_W metres either side of its line
## the run is flat across and smooth along (resampled every SAMPLE m on the real mountain,
## smoothed over ~150 m, climbing at most MAX_RISE where the skier skates),
## blending back into the mountain over EDGE m; where pistes meet, the nearest one's snow wins.
## Firs from the Mountain's forest, one candidate per TREE_CELL m, never on a piste or under a
## lift. Same duck-typed API as Domain for the Skier: height, grad, normal, tree_hit, bounds,
## stand_up_point. Node-free; `near`, `height` and `tree_compute` are safe on worker threads.

const HALF_W := 16.0             # groomed half width (m)
const EDGE := 30.0               # blend from a piste's edge back into the mountain (m)
const SAMPLE := 4.0              # spacing of a piste's samples (m)
const SMOOTH := 75.0             # the groomed profile is averaged over +- this (m)
const MAX_RISE := 0.03           # groomed snow climbs at most this much per metre (skated)
const PIN := 90.0                # meeting an earlier piste's snow is eased over this (m)
const CELL := 50.0               # spatial hash of the samples (m)
const TREE_CELL := 9.0
const TREE_CLEAR := 6.0          # no fir within this of a piste's edge
const LIFT_CLEAR := 9.0          # nor this close under a lift's line
const TRUNK := 0.7               # collision radius of a fir (m)
const START_AT := 24.0           # the start flags stand this far down a piste (m)
const FINISH_AT := 14.0          # the finish this far before its end (m)
const ROLL := 22.0               # rollers across the steep pistes: wavelength (m)
const ROLLS := [0.0, 0.3, 0.75, 1.15]   # their height by level (green, blue, red, black, m)
const POWDER := 0.32             # depth of the soft snow off the pistes (m); the pistes are packed
const PACKED := 0.05
const PLATFORM := 30.0           # every lift station stands on a flat platform this wide (radius, m)
const PLATFORM_EDGE := 45.0      # blending back into the snow round it (m)

var mountain: Mountain
var resort: Resort
var lines: Array = []            # per piste: {pts: PackedVector2Array, gy, along: PackedFloat32Array, length}
var _hash := {}                  # Vector2i -> PackedInt32Array of piste << 16 | sample
var _trees := {}                 # Vector2i -> Vector2 (x, z) or Vector2.INF
var _rolls: FastNoiseLite        # off-piste snow: rolls and mounds at the skier's scale
var platforms: Array = []        # [Vector2 (x, z), height] of every station
var starts := PackedFloat32Array()   # per piste: where its start flags stand (m along it)


func _init(m: Mountain, r: Resort) -> void:
	mountain = m
	resort = r
	_rolls = FastNoiseLite.new()
	_rolls.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rolls.seed = m.seed * 31 + 5
	_rolls.frequency = 1.0 / 55.0
	_rolls.fractal_octaves = 2
	for name in r.stations:
		var at: Vector3 = r.stations[name]
		platforms.append([Vector2(at.x, at.z), at.y])
	# one piste after the other, each hashed once laid, so the next ones meet its snow
	for k in r.pistes.size():
		var line := _line(r.pistes[k].path)
		lines.append(line)
		var pts: PackedVector2Array = line.pts
		for i in pts.size():
			var c := Vector2i(floori(pts[i].x / CELL), floori(pts[i].y / CELL))
			if not _hash.has(c):
				_hash[c] = PackedInt32Array()
			_hash[c].append((k << 16) | i)
	# pistes leaving one station share their first metres: each one's flags stand where it
	# has gone its own way (no other piste's line within a piste's width), so no two overlap
	for k in lines.size():
		var line: Dictionary = lines[k]
		var along: PackedFloat32Array = line.along
		# (or, never on its own, where it is furthest from the others)
		var at := START_AT
		var most := -1.0
		for i in along.size():
			if along[i] < START_AT:
				continue
			if along[i] > line.length * 0.85:
				break
			var gap := INF
			for o in near_all(line.pts[i].x, line.pts[i].y):
				if o[0] != k:
					gap = minf(gap, o[1])
			if gap >= HALF_W * 2.0 + 4.0:
				at = along[i]
				break
			if gap > most:
				most = gap
				at = along[i]
		starts.append(at)
	# rollers (Guillaume on build 1016: "descending a slope requires no skill"): the steep
	# parts of the blue, red and black pistes roll in waves across the run, higher the harder
	# the piste; taken too fast they throw the skier in the air, and a bad landing is a fall
	for k in lines.size():
		var line: Dictionary = lines[k]
		var gy: PackedFloat32Array = line.gy
		var along: PackedFloat32Array = line.along
		var n := gy.size()
		var amp := PackedFloat32Array()
		amp.resize(n)
		var top: float = ROLLS[r.pistes[k].level]
		for i in n:
			var a := maxi(i - 5, 0)
			var b := mini(i + 5, n - 1)
			var grade := (gy[a] - gy[b]) / maxf(along[b] - along[a], 1.0)
			var ends := smoothstep(30.0, 70.0, along[i]) * smoothstep(30.0, 70.0, line.length - along[i])
			# never so high that a roll climbs (a slow skier is never trapped in a trough),
			# and only where the piste runs on its own (not where it shares snow with another)
			var alone := 1.0
			for o in near_all(line.pts[i].x, line.pts[i].y):
				if o[0] != k:
					alone = minf(alone, smoothstep(HALF_W * 2.0, HALF_W * 2.0 + EDGE, o[1]))
			amp[i] = minf(top, 0.8 * grade * ROLL / TAU) * smoothstep(0.13, 0.3, grade) * ends * alone
		line["rolls"] = amp


## A piste's line resampled evenly, with its groomed profile and distance along.
func _line(path: PackedVector3Array) -> Dictionary:
	var pts := PackedVector2Array()
	var prev := Vector2(path[0].x, path[0].z)
	pts.append(prev)
	var carry := 0.0
	for k in range(1, path.size()):
		var q := Vector2(path[k].x, path[k].z)
		var seg := prev.distance_to(q)
		var t := SAMPLE - carry
		while t <= seg:
			pts.append(prev.lerp(q, t / seg))
			t += SAMPLE
		carry = seg - (t - SAMPLE)
		prev = q
	if pts[pts.size() - 1].distance_to(prev) > 0.5:
		pts.append(prev)
	# a line that climbs into its end station (the network's paths may) ends at its low point
	var n := pts.size()
	var low := n - 1
	var low_h := INF
	for k in range(n / 2, n):
		var h := mountain.height(pts[k].x, pts[k].y)
		if h < low_h:
			low_h = h
			low = k
	if mountain.height(pts[n - 1].x, pts[n - 1].y) - low_h > 4.0 and low > n * 0.6:
		pts = pts.slice(0, low + 1)
		n = pts.size()
	var along := PackedFloat32Array()
	along.resize(n)
	for k in range(1, n):
		along[k] = along[k - 1] + pts[k].distance_to(pts[k - 1])
	var raw := PackedFloat32Array()
	raw.resize(n)
	for k in n:
		raw[k] = mountain.height(pts[k].x, pts[k].y)
	# averaged along, and never climbing more than MAX_RISE (a groomed run doesn't climb; a bump
	# in the way is cut through)
	var half := int(SMOOTH / SAMPLE)
	var gy := PackedFloat32Array()
	gy.resize(n)
	for k in n:
		var sum := 0.0
		var cnt := 0
		for j in range(maxi(k - half, 0), mini(k + half, n - 1) + 1):
			sum += raw[j]
			cnt += 1
		gy[k] = raw[0] if k == 0 else sum / cnt
		if k > 0:
			gy[k] = minf(gy[k], gy[k - 1] + MAX_RISE * (along[k] - along[k - 1]))
	# through a station it runs on the station's flat platform (eased in over twice the
	# platform's edge, so a piste arriving a little high or low has no step in it)
	var ease := PLATFORM_EDGE * 2.0
	for k in n:
		for pl in platforms:
			var d: float = pts[k].distance_to(pl[0])
			if d < PLATFORM + ease:
				gy[k] = lerpf(gy[k], pl[1], 1.0 - smoothstep(PLATFORM, PLATFORM + ease, d))
	# where it runs on or across a piste laid before, it meets that one's snow: the difference
	# is eased in over PIN m either side, so crossings and shared stretches agree
	var pin_i := PackedInt32Array()
	var pin_d := PackedFloat32Array()
	for k in n:
		for o in near_all(pts[k].x, pts[k].y):
			if o[1] < HALF_W * 0.75:
				pin_i.append(k)
				pin_d.append(o[2] - gy[k])
				break
	if not pin_i.is_empty():
		var fixed := gy.duplicate()
		for k in n:
			var wsum := 0.0
			var csum := 0.0
			var reach := 0.0
			for q in pin_i.size():
				var t := 1.0 - absf(along[k] - along[pin_i[q]]) / PIN
				if t <= 0.0:
					continue
				var w := t * t
				wsum += w
				csum += w * pin_d[q]
				reach = maxf(reach, t)
			if wsum > 0.0:
				fixed[k] = gy[k] + csum / wsum * smoothstep(0.0, 1.0, reach)
		gy = fixed
	return {"pts": pts, "gy": gy, "along": along, "length": along[n - 1]}


## Every piste whose line passes within ~CELL m: [[piste, distance, groomed height, along], ...].
func near_all(x: float, z: float) -> Array:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	var p := Vector2(x, z)
	var best := {}                   # piste -> [d2, sample]
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var list = _hash.get(c + Vector2i(di, dj))
			if list == null:
				continue
			for code in list:
				var k: int = code >> 16
				var i: int = code & 0xffff
				var pts: PackedVector2Array = lines[k].pts
				var d := pts[i].distance_squared_to(p)
				if not best.has(k) or d < best[k][0]:
					best[k] = [d, i]
	var out := []
	for k in best:
		var line: Dictionary = lines[k]
		var pts: PackedVector2Array = line.pts
		var gy: PackedFloat32Array = line.gy
		var along: PackedFloat32Array = line.along
		var bi: int = best[k][1]
		var r := [k, sqrt(best[k][0]), gy[bi], along[bi]]
		for i in [bi - 1, bi]:
			if i < 0 or i + 1 >= pts.size():
				continue
			var a := pts[i]
			var ab := pts[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			if d < r[1]:
				r = [k, d, lerpf(gy[i], gy[i + 1], t), lerpf(along[i], along[i + 1], t)]
		if line.has("rolls"):
			var amp: float = line.rolls[bi]
			if amp > 0.0:
				# waves across the run, a little skewed so they don't look ruled
				var ph: float = r[3] / ROLL + 0.35 * sin(x * 0.083 + z * 0.061)
				r[2] += amp * sin(TAU * ph)
		out.append(r)
	return out


## The nearest piste within ~CELL m: [piste, distance, groomed height, along], or [-1, INF, 0, 0].
func near(x: float, z: float) -> Array:
	var out := [-1, INF, 0.0, 0.0]
	for r in near_all(x, z):
		if r[1] < out[1]:
			out = r
	return out


## Piste k only: [distance, along] (any distance; brute force past the hash).
func on_piste(k: int, at: Vector2) -> Array:
	for r in near_all(at.x, at.y):
		if r[0] == k:
			return [r[1], r[3]]
	var line: Dictionary = lines[k]
	var pts: PackedVector2Array = line.pts
	var bd := INF
	var bi := 0
	for i in pts.size():
		var d := pts[i].distance_squared_to(at)
		if d < bd:
			bd = d
			bi = i
	return [sqrt(bd), line.along[bi]]


## How much of the snow at (x, z) is piste (1 on it, 0 off it) and the groomed height there.
## Where pistes come close, the nearest line's snow dominates (weights fall with the square of
## the distance), so each run keeps its own level and their meeting stays smooth.
func groom(x: float, z: float) -> Vector2:
	var wmax := 0.0
	var wsum := 0.0
	var hsum := 0.0
	for r in near_all(x, z):
		var d: float = r[1]
		if d >= HALF_W + EDGE:
			continue
		var core := 1.0 - smoothstep(HALF_W, HALF_W + EDGE, d)
		wmax = maxf(wmax, core)
		var w := core / ((d + 2.0) * (d + 2.0))
		wsum += w
		hsum += w * r[2]
	if wsum <= 0.0:
		return Vector2(0.0, 0.0)
	return Vector2(wmax, hsum / wsum)


## The snow off the pistes: the mountain with rolls and mounds a few metres high (Guillaume's
## reference shot, 2026-12-21: open snow to ski anywhere, with rolls and mounds at the skier's
## scale), flattened where the mountain is flat (the village, the valley floor).
func snow(x: float, z: float) -> float:
	var h := mountain.height(x, z)
	var r := _rolls.get_noise_2d(x, z)
	# soft mounds: the positive lobes rounded up, the rest gentle
	var mound := smoothstep(0.05, 0.7, r) * 7.0 + r * 2.0
	var flat := smoothstep(Mountain.FLOOR + 20.0, Mountain.FLOOR + 120.0, h)
	if Vector2(x, z).distance_to(mountain.village) < Mountain.VILLAGE_RADIUS * 1.1:
		flat = 0.0
	return h + mound * flat


## The highest rollers on piste k between `along` and `ahead` m further down it.
func rolls_ahead(k: int, along: float, ahead: float) -> float:
	var line: Dictionary = lines[k]
	var amp: PackedFloat32Array = line.rolls
	var i0 := clampi(int(along / SAMPLE), 0, amp.size() - 1)
	var i1 := clampi(int((along + ahead) / SAMPLE), 0, amp.size() - 1)
	var top := 0.0
	for i in range(i0, i1 + 1):
		top = maxf(top, amp[i])
	return top


## How deep the skis sink at (x, z): packed on the pistes, soft powder off them (Guillaume on
## build 1016: "I want to feel the thickness of the snow").
func depth(x: float, z: float) -> float:
	return lerpf(POWDER, PACKED, groom(x, z).x)


func height(x: float, z: float) -> float:
	var g := groom(x, z)
	if g.x >= 1.0:
		return g.y
	var base := snow(x, z)
	# the stations' platforms: flat snow round each lift station (the pistes keep their own line)
	for pl in platforms:
		var d: float = Vector2(x, z).distance_to(pl[0])
		if d < PLATFORM + PLATFORM_EDGE:
			base = lerpf(base, pl[1], 1.0 - smoothstep(PLATFORM, PLATFORM + PLATFORM_EDGE, d))
	if g.x <= 0.0:
		return base
	return lerpf(base, g.y, g.x)


func grad(x: float, z: float) -> Vector2:
	var e := 0.5
	return Vector2(height(x + e, z) - height(x - e, z), height(x, z + e) - height(x, z - e)) / (2.0 * e)


func normal(x: float, z: float) -> Vector3:
	var g := grad(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## The fir in tree cell (i, j), or Vector2.INF (cached; main thread).
func tree_at(i: int, j: int) -> Vector2:
	var key := Vector2i(i, j)
	if _trees.has(key):
		return _trees[key]
	var t := tree_compute(i, j)
	_trees[key] = t
	return t


## Same as `tree_at` without the cache (safe on worker threads); `remember` fills the cache.
func tree_compute(i: int, j: int) -> Vector2:
	var x := (i + 0.2 + 0.6 * Mountain.rnd(i, j, 21)) * TREE_CELL
	var z := (j + 0.2 + 0.6 * Mountain.rnd(i, j, 22)) * TREE_CELL
	if near(x, z)[1] <= HALF_W + TREE_CLEAR:
		return Vector2.INF
	var p := Vector2(x, z)
	for pl in platforms:
		if p.distance_to(pl[0]) < PLATFORM + 10.0:
			return Vector2.INF
	for l in resort.lifts:
		var a := Vector2(l.a.x, l.a.z)
		var b := Vector2(l.b.x, l.b.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < LIFT_CLEAR:
			return Vector2.INF
	var f := mountain.forest(x, z, mountain.height(x, z), mountain.normal(x, z, 6.0))
	if Mountain.rnd(i, j, 23) < f * 0.8:
		return p
	return Vector2.INF


func remember(i: int, j: int, t: Vector2) -> void:
	_trees[Vector2i(i, j)] = t


## The tree the skier at (x, z) runs into, or Vector2.INF.
func tree_hit(x: float, z: float, r: float) -> Vector2:
	var i := floori(x / TREE_CELL)
	var j := floori(z / TREE_CELL)
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var t := tree_at(i + di, j + dj)
			if t != Vector2.INF and t.distance_to(Vector2(x, z)) < r + TRUNK:
				return t
	return Vector2.INF


func bounds() -> Rect2:
	return Rect2(-Mountain.HALF + 20.0, -Mountain.HALF + 20.0, Mountain.SIZE - 40.0, Mountain.SIZE - 40.0)


## A fallen skier stands up where they are, or on the nearest piste if they fell in the trees.
func stand_up_point(at: Vector2) -> Vector2:
	if tree_hit(at.x, at.y, 2.5) == Vector2.INF:
		return at
	var bd := INF
	var best := at
	for line in lines:
		for q in line.pts:
			var d: float = q.distance_squared_to(at)
			if d < bd:
				bd = d
				best = q
	return best


## Piste k's point at `s` m along its line, and its direction there.
func point(k: int, s: float) -> Vector2:
	var line: Dictionary = lines[k]
	var along: PackedFloat32Array = line.along
	var i := clampi(along.bsearch(s), 0, along.size() - 1)
	return line.pts[i]


func direction(k: int, s: float) -> Vector2:
	var line: Dictionary = lines[k]
	var along: PackedFloat32Array = line.along
	var pts: PackedVector2Array = line.pts
	var i := clampi(along.bsearch(s), 1, pts.size() - 2)
	return (pts[i + 1] - pts[i - 1]).normalized()


## The start flags of piste k: [left post, right post] (x, z), across its line where it starts
## on its own (`starts`).
func start_gate(k: int) -> Array:
	var p := point(k, starts[k])
	var d := direction(k, starts[k])
	var side := Vector2(d.y, -d.x) * (HALF_W + 1.0)
	return [p + side, p - side]


## The piste whose start flags the move a -> b went through, downhill, or -1.
func crossed_start(a: Vector2, b: Vector2) -> int:
	var found := -1
	var best := INF
	for r in near_all(b.x, b.y):
		var k: int = r[0]
		if absf(r[3] - starts[k]) > 30.0 or r[1] >= best:
			continue
		var g := start_gate(k)
		if Geometry2D.segment_intersects_segment(a, b, g[0], g[1]) != null and (b - a).dot(direction(k, starts[k])) > 0.0:
			found = k
			best = r[1]
	return found


## True once the skier at `at` is past piste k's finish, on its snow.
func finished(k: int, at: Vector2) -> bool:
	var o := on_piste(k, at)
	return o[0] < HALF_W + EDGE and o[1] >= lines[k].length - FINISH_AT


## Where piste k's finish is, and its direction.
func finish_point(k: int) -> Vector2:
	return point(k, lines[k].length - FINISH_AT)


## For the follower bot: the point `ahead` m further down piste k than the one nearest `at`.
func ahead_of(k: int, at: Vector2, ahead: float) -> Vector2:
	return point(k, on_piste(k, at)[1] + ahead)
