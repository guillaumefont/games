class_name Course
extends RefCounted
## The one track, a snowboard cross course (Guillaume, 2026-12-22: "the snowboard cross track, with
## slanted turns, bumps, but in very organized track"): a groomed lane built on the hill, wound
## across it in steep banked turns, with rollers, tabletops and one big jump between them.
## Drawn by hand as a list of pieces (`PIECES`) with bumps set on it (`FEATURES`).
##
## x across (right +), y up, -z down the hill. Along the track: `s` metres from the top, `u`
## metres to the right of the centre line. The track always runs down in z (heading under 60 deg).
##
## The shape is worked out by `tools/bake.gd` into `assets/course.bin` (a 1 m grid), so the game
## loads at once; run it again after any change here (`tests/course_test.gd` checks it was).

const FILE := "res://assets/course.bin"
const VERSION := 13
const DROP_IN := 10.0         # where the rider waits (s)
const RIM := 2.2              # the banks go on this far past the lane's edge, to a flat rim
const NET := 3.4              # the nets stand this far past it
const DECK := 3.0             # and this much further behind a bank's ledge, to leave room to jump out over it
const BANK := 1.0             # steepness of a full bank at its top (1 = 45 deg)

## Widths are those of a real cross track: four riders abreast, 8 to 9 m, wider only at the gate and the
## finish (FIS course guidelines: about 8 m on the jumps; Guillaume, 2026-12-24: "real track width").
## [length m, turn deg (right +), the hill's own slope there (deg), half width m]
const PIECES := [
	[42.0, 0.0, 23.0, 5.0],      # 0 the start ramp
	[62.0, 0.0, 17.0, 4.4],      # 1 three rollers
	[42.0, 50.0, 18.0, 4.6],     # 2 bank 1
	[34.0, 0.0, 19.0, 4.0],      # 3 one roller
	[62.0, -100.0, 19.0, 4.6],   # 4 bank 2
	[46.0, 0.0, 19.0, 4.0],      # 5 a small tabletop
	[62.0, 100.0, 19.0, 4.6],    # 6 bank 3
	[30.0, 0.0, 19.0, 4.0],      # 7
	[42.0, -50.0, 18.0, 4.6],    # 8 bank 4
	[108.0, 0.0, 18.0, 4.2],     # 9 the first real jump, then two rollers
	[40.0, -50.0, 18.0, 4.6],    # 10 bank 5
	[42.0, 0.0, 19.0, 4.0],      # 11 two rollers
	[58.0, 100.0, 20.0, 4.6],    # 12 bank 6
	[46.0, 0.0, 19.0, 4.0],      # 13 a small tabletop
	[58.0, -100.0, 20.0, 4.6],   # 14 bank 7
	[28.0, 0.0, 19.0, 4.0],      # 15
	[40.0, 50.0, 18.0, 4.6],     # 16 bank 8
	[92.0, 0.0, 15.0, 4.2],      # 17 the rhythm: four rollers
	[34.0, 38.0, 18.0, 4.2],     # 18 the esses
	[50.0, -76.0, 18.0, 4.4],    # 19
	[34.0, 38.0, 18.0, 4.2],     # 20
	[118.0, 0.0, 20.0, 4.5],     # 21 the big jump
	[45.0, 0.0, 12.0, 6.0],      # 22 finish
	[100.0, 0.0, 4.0, 10.0],     # 23 run-out
]
const FINISH_PIECE := 22      # the finish line stands at this piece's start + 20 m

## ["roll", piece, m from its start, height, length] or
## ["table", piece, m from its start, height, length up, along the top, down]
const FEATURES := [
	["roll", 1, 4.0, 0.9, 17.0], ["roll", 1, 23.0, 1.0, 17.0], ["roll", 1, 42.0, 1.0, 17.0],
	["roll", 3, 8.0, 0.8, 18.0],
	["table", 5, 7.0, 0.85, 9.0, 6.0, 17.0],
	["table", 9, 12.0, 1.35, 10.0, 10.0, 26.0], ["roll", 9, 66.0, 0.9, 18.0], ["roll", 9, 86.0, 0.9, 18.0],
	["roll", 11, 3.0, 0.8, 17.0], ["roll", 11, 21.0, 0.8, 17.0],
	["table", 13, 7.0, 0.85, 9.0, 6.0, 17.0],
	["roll", 17, 6.0, 0.9, 19.0], ["roll", 17, 26.0, 1.0, 19.0], ["roll", 17, 46.0, 1.0, 19.0], ["roll", 17, 66.0, 1.0, 19.0],
	["table", 21, 22.0, 2.1, 14.0, 16.0, 30.0],
]

var finish := 0.0
var length := 0.0
var cx := PackedFloat32Array()    # centre line, one point per metre
var cz := PackedFloat32Array()
var cy := PackedFloat32Array()
var ch := PackedFloat32Array()    # heading (rad, right +)
var ck := PackedFloat32Array()    # curvature (rad/m)
var cw := PackedFloat32Array()    # half width
var _bump: Array = []             # FEATURES with [1] = metres from the top

# the baked grid
var x0 := 0
var z0 := 0                       # the grid's lowest z (the bottom of the hill)
var nx := 0
var nz := 0
var heights := PackedFloat32Array()
var shade := PackedByteArray()    # RGBA half: dh/dx, dh/dz, metres past the lane's edge (- inside), blue dye (- by a ledge)

var trees: Array[Vector4] = []    # x, y, z, height
var _cells := {}
var _noise := FastNoiseLite.new()


func _init(load_grid := true) -> void:
	_noise.seed = 7
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_line()
	if load_grid:
		_read()
		_plant()


## Everything the grid depends on, to know when it has to be baked again.
static func stamp() -> int:
	return hash([VERSION, PIECES, FEATURES, RIM, BANK, NET, DECK])


func _line() -> void:
	var p := Vector3.ZERO
	var h := 0.0
	var starts := []
	var slope := tan(deg_to_rad(PIECES[0][2]))
	var width: float = PIECES[0][3]
	for piece in PIECES:
		starts.append(float(cx.size()))
		var n := int(piece[0])
		for i in n:
			var k: float = deg_to_rad(piece[1]) / n * _arc((i + 0.5) / n)
			cx.append(p.x)
			cy.append(p.y)
			cz.append(p.z)
			ch.append(h)
			ck.append(k)
			cw.append(width)
			slope += (tan(deg_to_rad(piece[2])) - slope) * 0.07
			width += (piece[3] - width) * 0.06
			h += k
			p += Vector3(sin(h), -slope * cos(h), -cos(h))      # the lane lies on the hill
	length = cx.size() - 1.0
	finish = starts[FINISH_PIECE] + 20.0
	for f in FEATURES:
		var b: Array = f.duplicate()
		b[1] = starts[f[1]] + f[2]
		b.remove_at(2)
		_bump.append(b)                  # [kind, s, height, lengths ...]


## A bend's curvature along it, 1 on average: eased in and out, round in the middle.
static func _arc(t: float) -> float:
	return smoothstep(0.0, 0.32, t) * smoothstep(0.0, 0.32, 1.0 - t) / 0.68


func at(a: PackedFloat32Array, s: float) -> float:
	var q := clampf(s, 0.0, length - 0.001)
	var i := int(q)
	return lerpf(a[i], a[i + 1], q - i)


## The centre line's point at s (y is the track's own height, without the bumps).
func centre(s: float) -> Vector3:
	return Vector3(at(cx, s), at(cy, s), at(cz, s))


## (s, u) of a point, searching from a nearby `s`.
func locate(x: float, z: float, s: float) -> Vector2:
	var u := 0.0
	for i in 5:
		var h := at(ch, s)
		var dx := x - at(cx, s)
		var dz := z - at(cz, s)
		var along := dx * sin(h) - dz * cos(h)
		u = dx * cos(h) + dz * sin(h)
		if s <= 0.0 and along < 0.0 or s >= length and along > 0.0:
			break
		var step := along / clampf(1.0 - u * at(ck, s), 0.35, 3.0)
		s = clampf(s + clampf(step, -30.0, 30.0), 0.0, length)
		if absf(step) < 0.02:
			break
	return Vector2(s, u)


## The height the bumps add on the lane at s.
func bumps(s: float) -> float:
	var y := 0.0
	for b in _bump:
		var d: float = s - b[1]
		if d <= 0.0:
			continue
		if b[0] == "roll":
			if d < b[3]:
				y += b[2] * (0.5 - 0.5 * cos(TAU * d / b[3]))
		elif d <= b[3]:
			y += b[2] * _kick(d / b[3])
		elif d <= b[3] + b[4]:
			y += b[2] * (1.0 - 0.12 * sin(PI * (d - b[3]) / b[4]))
		else:
			y += b[2] * (1.0 - _slope((d - b[3] - b[4]) / b[5]))
	return y


## A kicker's side view, 0 .. 1: a hollow that turns the board up, then a straight ramp to the lip,
## so the flight is the way the snow points and nothing else.
static func _kick(t: float) -> float:
	const HOLLOW := 0.7
	return (t * t if t < HOLLOW else HOLLOW * (2.0 * t - HOLLOW)) / (HOLLOW * (2.0 - HOLLOW))


## A landing's, 0 .. 1: a round knuckle, one straight slope to come down on, and eased out at its foot.
static func _slope(t: float) -> float:
	const KNUCKLE := 0.15
	const FOOT := 0.35
	const TOP := 1.0 - KNUCKLE * 0.5 - FOOT * 0.5
	if t >= 1.0:
		return 1.0
	if t < KNUCKLE:
		return t * t / (2.0 * KNUCKLE) / TOP
	if t > 1.0 - FOOT:
		return 1.0 - (1.0 - t) * (1.0 - t) / (2.0 * FOOT) / TOP
	return (t - KNUCKLE * 0.5) / TOP


## How steeply the bumps rise (+) or fall (-) along the lane at s.
func bump_slope(s: float) -> float:
	return bumps(s + 0.5) - bumps(s - 0.5)


## Which bump of `_bump` is a roller under s, or -1. The dip before the next one belongs to it.
func roller_at(s: float) -> int:
	for i in _bump.size():
		var b: Array = _bump[i]
		if b[0] == "roll" and s >= b[1] - 1.0 and s < b[1] + b[3] + 1.0:
			return i
	return -1


## Is this the back of a roller, where pressing pays?
func presses(s: float) -> bool:
	for b in _bump:
		if b[0] == "roll" and s >= b[1] + b[3] * 0.5 and s <= b[1] + b[3] * 0.95:
			return true
	return false


## Metres to the next real jump's lip.
func lip_in(s: float) -> float:
	for b in _bump:
		if b[0] == "table" and b[2] > 1.2 and b[1] + b[3] > s:
			return b[1] + b[3] - s
	return INF


## 0 .. 1: how banked the lane is at s.
func bank(s: float) -> float:
	return clampf(absf(at(ck, s)) * 27.0, 0.0, 1.0)


## The side a bank rises on at s: -1 left, +1 right.
func outside(s: float) -> float:
	return -signf(at(ck, s))


## How far from the centre line the net stands on this side (-1, +1).
func net(s: float, side: float) -> float:
	return at(cw, s) + NET + (DECK * bank(s) if side == outside(s) else 0.0)


## The built lane's surface at s, u.
func _lane(s: float, u: float) -> float:
	var w := at(cw, s)
	var a := absf(u)
	var steep := bank(s)
	# a slanted turn: from the lane's inner third the snow rises, ever steeper, to a flat rim
	var full := 1.4 * w + RIM
	var q := clampf(-u * signf(at(ck, s)) + 0.4 * w, 0.0, full)
	var y := at(cy, s) + BANK * steep * q * q / (2.0 * full)
	# on the straights and inside the bends, a low shoulder
	var out := -u * signf(at(ck, s)) > 0.0
	y += 0.9 * smoothstep(w - 0.5, w + RIM, a) * (1.0 - steep if out else 1.0)
	return y + bumps(s) * (1.0 - smoothstep(w + 0.3, w + 2.0, a))      # built on the lane: they end with it


func _raw(s: float, u: float, x: float, z: float, hill: float) -> float:
	var past := absf(u) - at(cw, s)
	var off := maxf(past - 6.0, 0.0)
	var wild := smoothstep(4.0, 16.0, past)
	var y := hill - 0.5 + 12.0 * (1.0 - exp(-pow(off / 34.0, 2.0)))
	y += _noise.get_noise_2d(x / 38.0, z / 38.0) * 4.5 * wild + _noise.get_noise_2d(x / 9.0 + 50.0, z / 9.0) * wild
	if past > 12.0:
		return y
	return lerpf(_lane(s, u), y, smoothstep(net(s, signf(u)) - at(cw, s) + 0.4, 11.5, past))


## (s, u) of the nearest point of the whole track around row `guess`.
func _nearest(x: float, z: float, guess: float) -> Vector2:
	var best := Vector2(guess, INF)
	for d: float in [0.0, -35.0, 35.0, -75.0, 75.0]:
		var r := locate(x, z, clampf(guess + d, 0.0, length))
		var c := centre(r.x)
		var far := Vector2(x - c.x, z - c.z).length()
		if far < absf(best.y):
			best = Vector2(r.x, far * (1.0 if r.y >= 0.0 else -1.0))
	return best


## Works the grid out (slow: only the bake tool and its test).
func bake() -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in cx.size():
		lo = lo.min(Vector2(cx[i], cz[i]))
		hi = hi.max(Vector2(cx[i], cz[i]))
	x0 = int(floor(lo.x)) - 80
	z0 = int(floor(lo.y)) - 60
	nx = int(ceil(hi.x)) + 80 - x0 + 1
	nz = int(ceil(hi.y)) + 50 - z0 + 1
	heights.resize(nx * nz)
	shade.resize(nx * nz * 8)
	var su := PackedVector2Array()
	su.resize(nx * nz)
	var guess := 0.0
	for j in range(nz - 1, -1, -1):
		var z := float(z0 + j)
		while guess < length and at(cz, guess) > z:
			guess += 1.0
		var hill := at(cy, guess)
		for i in nx:
			var x := float(x0 + i)
			var r := _nearest(x, z, guess)
			su[j * nx + i] = r
			heights[j * nx + i] = _raw(r.x, r.y, x, z, hill)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var gx := (heights[j * nx + mini(i + 1, nx - 1)] - heights[j * nx + maxi(i - 1, 0)]) * 0.5
			var gz := (heights[mini(j + 1, nz - 1) * nx + i] - heights[maxi(j - 1, 0) * nx + i]) * 0.5
			var r := su[k]
			var past := clampf(absf(r.y) - at(cw, r.x), -20.0, 40.0)
			# blue lines across: at every lip and landing edge
			var dye := 0.0
			for b in _bump:
				if b[0] == "table" and past < 0.0:
					dye = maxf(dye, 1.0 - smoothstep(0.3, 1.1, absf(r.x - b[1] - b[3] + 0.8)))
					dye = maxf(dye, 0.8 - smoothstep(0.2, 0.9, absf(r.x - b[1] - b[3] - b[4])))
				if b[0] == "table" and past < 0.0:            # and two up the ramp, to judge it by
					for d: float in [3.0, 5.0]:
						dye = maxf(dye, 0.5 * (1.0 - smoothstep(0.1, 0.7, absf(r.x - b[1] - b[3] + d))))
				# the back of every roller is blue, from its top to its foot: press there
				if b[0] == "roll" and past < 0.0:
					var q: float = r.x - b[1] - b[3] * 0.5
					dye = maxf(dye, 0.8 * (1.0 - smoothstep(0.2, 0.9, absf(q))))
					dye = maxf(dye, 0.42 * smoothstep(-0.5, 0.3, q) * (1.0 - smoothstep(b[3] * 0.40, b[3] * 0.48, q)))
			# and, as a negative dye, the ledge of the banks
			if signf(r.y) == outside(r.x):
				dye -= smoothstep(0.35, 0.6, bank(r.x)) * (1.0 - smoothstep(2.0, 5.0, absf(past - RIM)))
			for c in 4:
				shade.encode_half(k * 8 + c * 2, [gx, gz, past, dye][c])


func write(path := FILE) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	for v in [stamp(), x0, z0, nx, nz]:
		f.store_64(v)
	f.store_buffer(heights.to_byte_array())
	f.store_buffer(shade)
	f.close()


func _read() -> void:
	var f := FileAccess.open_compressed(FILE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null or f.get_64() != stamp():
		push_warning("course.bin is out of date: run tools/bake.gd")
		bake()
		return
	x0 = f.get_64()
	z0 = f.get_64()
	nx = f.get_64()
	nz = f.get_64()
	heights = f.get_buffer(nx * nz * 4).to_float32_array()
	shade = f.get_buffer(nx * nz * 8)


func height(x: float, z: float) -> float:
	var fx := clampf(x - x0, 0.0, nx - 1.001)
	var fz := clampf(z - z0, 0.0, nz - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * nx + i
	fx -= i
	return lerpf(lerpf(heights[k], heights[k + 1], fx), lerpf(heights[k + nx], heights[k + nx + 1], fx), fz - j)


## The snow's upward direction, read over the board's length so small steps don't rattle.
func normal(x: float, z: float) -> Vector3:
	const E := 0.8
	return Vector3(height(x - E, z) - height(x + E, z), 2.0 * E, height(x, z - E) - height(x, z + E)).normalized()


## Metres past the lane's edge (- on it), from the grid.
func past(x: float, z: float) -> float:
	var i := clampi(roundi(x - x0), 0, nx - 1)
	var j := clampi(roundi(z - z0), 0, nz - 1)
	return shade.decode_half((j * nx + i) * 8 + 4)


func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s := -20.0
	while s < length + 40.0:
		s += 1.6
		for side: float in [-1.0, 1.0]:
			var q := clampf(s, 0.0, length)
			var far := pow(rng.randf(), 0.8)
			var u: float = side * (at(cw, q) + 13.0 + far * 55.0)
			if rng.randf() < 0.12 or (s > length - 60.0 and absf(u) < 40.0):
				continue
			var h := at(ch, q)
			var along := s - q + rng.randf_range(-1.0, 1.0)
			var x := at(cx, q) + cos(h) * u + sin(h) * along
			var z := at(cz, q) + sin(h) * u - cos(h) * along
			if past(x, z) < 12.0:                  # the inside of a bend can land back on the track
				continue
			var tall := rng.randf_range(6.0, 14.0)
			var t := Vector4(x, height(x, z), z, tall)
			var cell := Vector2i(floori(x / 6.0), floori(z / 6.0))
			var crowded := false
			for o in _cells.get(cell, []):
				crowded = crowded or Vector2(o.x - x, o.z - z).length() < 3.0
			if crowded:
				continue
			trees.append(t)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(t)


func hits_tree(x: float, z: float) -> bool:
	var c := Vector2i(floori(x / 6.0), floori(z / 6.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for t: Vector4 in _cells.get(c + Vector2i(i, j), []):
				if Vector2(t.x - x, t.z - z).length_squared() < 0.36:
					return true
	return false
