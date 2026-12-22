class_name Course
extends RefCounted
## The one track, drawn by hand as a list of pieces (`PIECES`) with bumps set on it (`FEATURES`):
## a gully in deep snow with banked turns, rollers, jumps and an open powder field.
##
## x across (right +), y up, -z down the hill. Along the track: `s` metres from the top, `u`
## metres to the right of the centre line.
##
## The shape is worked out by `tools/bake.gd` into `assets/course.bin` (a 1 m grid), so the game
## loads at once; run it again after any change here (`tests/course_test.gd` checks it was).

const FILE := "res://assets/course.bin"
const VERSION := 3
const DROP_IN := 10.0         # where the rider waits (s)

## [length m, turn deg (right +), slope deg, half width m]
const PIECES := [
	[45.0, 0.0, 21.0, 9.0],      # the drop in
	[75.0, 0.0, 14.0, 9.0],      # three rollers
	[80.0, 42.0, 16.0, 9.0],
	[115.0, -88.0, 17.0, 9.0],   # first big bank
	[115.0, 90.0, 17.0, 9.0],
	[75.0, -44.0, 16.0, 9.0],
	[105.0, 0.0, 18.0, 10.0],    # first jump
	[185.0, 0.0, 20.0, 17.0],    # the powder field: waves to link turns on
	[85.0, -46.0, 17.0, 10.0],
	[125.0, 94.0, 18.0, 9.0],    # the big bowl
	[80.0, -48.0, 16.0, 9.0],
	[85.0, 0.0, 15.0, 9.0],      # rollers again
	[70.0, 34.0, 22.0, 9.0],     # steep and tight
	[85.0, -66.0, 20.0, 9.0],
	[70.0, 32.0, 18.0, 9.0],
	[120.0, 0.0, 18.0, 10.0],    # the big jump
	[50.0, 0.0, 10.0, 12.0],     # finish
	[110.0, 0.0, 3.0, 14.0],     # run-out
]
const FINISH_PIECE := 16      # the finish line stands at this piece's start + 25 m

## [kind, s from the start of piece, piece, height m, length m]
const FEATURES := [
	["roll", 12.0, 1, 0.75, 19.0], ["roll", 33.0, 1, 0.85, 19.0], ["roll", 54.0, 1, 0.9, 19.0],
	["kick", 28.0, 6, 1.5, 17.0],
	["roll", 8.0, 11, 0.9, 20.0], ["roll", 30.0, 11, 1.0, 20.0], ["roll", 52.0, 11, 1.0, 20.0],
	["kick", 34.0, 15, 2.3, 20.0],
]
const FIELD_PIECE := 7
const FIELD_WAVE := 46.0      # one left + right of the field's waves (m)

var finish := 0.0
var length := 0.0
var cx := PackedFloat32Array()    # centre line, one point per metre
var cz := PackedFloat32Array()
var cy := PackedFloat32Array()
var ch := PackedFloat32Array()    # heading (rad, right +)
var ck := PackedFloat32Array()    # curvature (rad/m)
var cw := PackedFloat32Array()    # half width
var _bump: Array = []             # [kind, s0, height, length]
var _field := Vector2.ZERO        # s range of the powder field

# the baked grid
var x0 := 0
var z0 := 0                       # the grid's lowest z (the bottom of the hill)
var nx := 0
var nz := 0
var heights := PackedFloat32Array()
var shade := PackedByteArray()    # RGBA half: dh/dx, dh/dz, 1 on the track, blue dye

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
	return hash([VERSION, PIECES, FEATURES, FIELD_WAVE])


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
			var k: float = deg_to_rad(piece[1]) / n * (1.0 - cos(TAU * (i + 0.5) / n))
			cx.append(p.x)
			cy.append(p.y)
			cz.append(p.z)
			ch.append(h)
			ck.append(k)
			cw.append(width)
			slope += (tan(deg_to_rad(piece[2])) - slope) * 0.07
			width += (piece[3] - width) * 0.06
			h += k
			p += Vector3(sin(h), -slope, -cos(h))
	length = cx.size() - 1.0
	finish = starts[FINISH_PIECE] + 25.0
	_field = Vector2(starts[FIELD_PIECE], starts[FIELD_PIECE] + PIECES[FIELD_PIECE][0])
	for f in FEATURES:
		_bump.append([f[0], starts[f[2]] + f[1], f[3], f[4]])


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


## The height the bumps add on the track's bed at s, u.
func bumps(s: float, u: float) -> float:
	var y := 0.0
	for b in _bump:
		var t: float = (s - b[1]) / b[3]
		if b[0] == "roll":
			if t > 0.0 and t < 1.0:
				y += b[2] * (0.5 - 0.5 * cos(TAU * t))
		elif t > 0.0 and t <= 1.0:
			y += b[2] * t * t                      # the kicker, steepest at its lip
		elif t > 1.0:
			y += b[2] * (1.0 - smoothstep(0.0, 5.0, s - b[1] - b[3]))
	if s > _field.x and s < _field.y:
		# hollows and shoulders left and right in turn: a turn goes round each
		var fade := smoothstep(0.0, 25.0, s - _field.x) * smoothstep(0.0, 25.0, _field.y - s)
		y += 1.25 * fade * sin(TAU * (s - _field.x) / FIELD_WAVE) * sin(clampf(u / 11.0, -1.0, 1.0) * PI * 0.5)
	return y


## Metres to the next kicker's lip.
func lip_in(s: float) -> float:
	for b in _bump:
		if b[0] == "kick" and b[1] + b[3] > s:
			return b[1] + b[3] - s
	return INF


func _raw(s: float, u: float, x: float, z: float) -> float:
	var w := at(cw, s)
	var a := absf(u)
	var k := at(ck, s)
	var y := at(cy, s)
	if s >= length:
		var back := Vector2(x - at(cx, s), z - at(cz, s)).length()
		y -= maxf(back - a, 0.0) * 0.03
	# a banked turn: the snow curls up towards the outside
	var bank := clampf(absf(k) * 34.0, 0.0, 1.0) * 0.8
	var out := -u * signf(k)
	var q := clampf(out + 0.45 * w, 0.0, 1.45 * w + 2.0)
	var berm := bank * q * q / (2.9 * w)
	if out > w + 2.0:
		berm *= exp(-pow((out - w - 2.0) / 9.0, 2.0))
	y += berm
	# the gully's sides and the hill beyond
	var off := maxf(a - w * 0.75, 0.0)
	y += 11.0 * (1.0 - exp(-pow(off / 24.0, 2.0)))
	var wild := smoothstep(0.0, 16.0, a - w - 1.0)
	y += _noise.get_noise_2d(x / 38.0, z / 38.0) * 5.5 * wild
	y += _noise.get_noise_2d(x / 9.0 + 50.0, z / 9.0) * (0.12 + 1.0 * wild)
	return y + bumps(s, u) * (1.0 - smoothstep(w, w + 7.0, a))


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
		for i in nx:
			var x := float(x0 + i)
			var r := locate(x, z, guess)
			su[j * nx + i] = r
			heights[j * nx + i] = _raw(r.x, r.y, x, z)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var gx := (heights[j * nx + mini(i + 1, nx - 1)] - heights[j * nx + maxi(i - 1, 0)]) * 0.5
			var gz := (heights[mini(j + 1, nz - 1) * nx + i] - heights[maxi(j - 1, 0) * nx + i]) * 0.5
			var r := su[k]
			var on := 1.0 - smoothstep(-1.0, 5.0, absf(r.y) - at(cw, r.x))
			var dye := 0.0
			for b in _bump:
				if b[0] == "kick" and absf(r.y) < at(cw, r.x) - 1.0:
					dye = maxf(dye, 1.0 - smoothstep(0.4, 1.3, absf(r.x - b[1] - b[3] + 1.0)))
			for c in 4:
				shade.encode_half(k * 8 + c * 2, [gx, gz, on, dye][c])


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


## The snow's upward direction, read over a ski's length so small steps don't rattle.
func normal(x: float, z: float) -> Vector3:
	const E := 0.8
	return Vector3(height(x - E, z) - height(x + E, z), 2.0 * E, height(x, z - E) - height(x, z + E)).normalized()


func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s := -20.0
	while s < length + 40.0:
		s += 1.6
		for side: float in [-1.0, 1.0]:
			var q := clampf(s, 0.0, length)
			var far := pow(rng.randf(), 0.8)
			var u: float = side * (at(cw, q) + 9.0 + far * 52.0)
			if rng.randf() < 0.12 or (s > length - 60.0 and absf(u) < 40.0):
				continue
			var h := at(ch, q)
			var along := s - q + rng.randf_range(-1.0, 1.0)
			var x := at(cx, q) + cos(h) * u + sin(h) * along
			var z := at(cz, q) + sin(h) * u - cos(h) * along
			var r := locate(x, z, q)
			if absf(r.y) < at(cw, r.x) + 8.0:      # the inside of a bend can land back on the track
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
