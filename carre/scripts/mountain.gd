class_name Mountain
extends RefCounted
## The whole mountain: a 4 x 4 km tile you can ride anywhere, 1100 m from the summit to the village,
## drawn by hand in `tools/mountain/plan.py` and worked on by water, wind
## and snow in `tools/mountain/bake.py`; this class reads what came out (`assets/mountain/`).

const DIR := "res://assets/mountain/"
const TREE_CELL := 8.0

var info := {}
var size := Vector2i.ZERO            # cells
var cell := 2.0
var low := 0.0
var origin := Vector2.ZERO           # world place of the first cell
const NET_CELL := 16.0

var height_map: Image                # 24 bits of height, 4 mm a step
var light_map: Image                 # slope x, slope z, light thrown back by other slopes, open sky
var sun_map: Image                   # where the sun gets to, 1 m a dot: the shadows of hills, trees and houses
var _areas := {}
## How high whoever asks is, where one run goes over another (`Spans`): up on the deck its height is what counts, below it the
## ground's. Set before each rider's step; LOW, the ground, for everything else.
var level := LOW
const LOW := -1.0e9
var _decks := {}                      # cell -> [deck, segment] for each stretch of a deck over it
var ground_map: Image                # bare rock, powder, groomed, ice (over 0.9: the lake)
var pictures := {}
const PAVED_CELL := 8.0             # m, more than half a road and half a piece of it (3 m)
var _paved := {}                     # cell -> [from, to, from, to ..] of the pieces of road in it
var _nets := {}                      # cell -> the stretches of net that cross it: [from, to, how hard a hit throws a rider down (m/s)]
var firs := PackedFloat32Array()     # x, z, height
var _h := PackedByteArray()
var _g := PackedByteArray()
var _stand := {}                     # cell -> what stands there: Vector3(x, z, radius), + 1000 on the radius for something solid


func _init() -> void:
	info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "mountain.json"))
	size = Vector2i(int(info.nx), int(info.nz))
	cell = info.cell
	low = info.low
	origin = Vector2(info.x0, info.z0)
	# all unpacked at the same time, where there are threads: half of a phone's wait at the start
	var wanted := {"height": Image.FORMAT_RGB8, "light": Image.FORMAT_RGBA8, "sun": Image.FORMAT_R8, "ground": Image.FORMAT_RGBA8,
		"sun_fine": Image.FORMAT_R8, "paint": Image.FORMAT_RGBA8}      # (these two are the snow's)
	var at_work := {}
	for name: String in wanted:
		pictures[name] = Image.new()
		if OS.has_feature("web"):
			_unpack(pictures[name], name, wanted[name])
		else:
			at_work[name] = WorkerThreadPool.add_task(_unpack.bind(pictures[name], name, wanted[name]))
	for name: String in at_work:
		WorkerThreadPool.wait_for_task_completion(at_work[name])
	height_map = pictures.height
	light_map = pictures.light
	sun_map = pictures.sun
	ground_map = pictures.ground
	_h = height_map.get_data()
	_h.append(0)                     # so the last cell can be read as 32 bits
	_g = ground_map.get_data()
	for d: Dictionary in info.get("decks", []):
		var wide: float = maxf(absf(d.cols[0][0]), absf(d.cols[-1][0]))
		for i in d.line.size() - 1:
			var a := Vector2(d.line[i][0], d.line[i][1])
			for x in range(floori((a.x - wide - 4.0) / NET_CELL), floori((a.x + wide + 4.0) / NET_CELL) + 1):
				for y in range(floori((a.y - wide - 4.0) / NET_CELL), floori((a.y + wide + 4.0) / NET_CELL) + 1):
					_decks.get_or_add(Vector2i(x, y), []).append([d, i])
	for r: Dictionary in info.get("roads", []):
		_pave(r.line)
	for l: Array in info.get("streets", []):
		_pave(l)
	firs = FileAccess.get_file_as_bytes(DIR + "things.bin").to_float32_array()
	for i in range(0, firs.size(), 3):
		_put(firs[i], firs[i + 1], 0.16 + firs[i + 2] * 0.014)
	for q: Array in info.get("houses", []):      # the village: a square one as one round thing, a long one as three
		var r: float = minf(q[3], q[5]) * 0.5
		for k: float in ([-1.0, 0.0, 1.0] if q[5] > q[3] * 1.6 else [0.0]):
			var on_: float = k * (q[5] * 0.5 - r)
			_put(q[0] + sin(q[2]) * on_, q[1] + cos(q[2]) * on_, 1000.0 + r)
	var hung: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "nets.json"))      # see tools/nets.gd
	info.nets = hung.bends + hung.edges
	for kind: Array in [[hung.bends, 2.2], [hung.edges, 5.0]]:       # who misses a bend is down; along an edge a brush with it is not a fall
		for net: Array in kind[0]:
			fence(PackedVector2Array(net.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))), kind[1])


static func _picture(name: String, format: int) -> Image:
	var im := Image.new()
	_unpack(im, name, format)
	return im


static func _unpack(im: Image, name: String, format: int) -> void:
	im.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + name + ".bin"))
	im.convert(format)


func _put(x: float, z: float, r: float) -> void:
	var k := Vector2i(floori(x / TREE_CELL), floori(z / TREE_CELL))
	if not _stand.has(k):
		_stand[k] = PackedVector3Array()
	_stand[k].append(Vector3(x, z, r))


## Smooth between the cells (a quadratic spline), so a board rolls over them without a rattle.
func _wide(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / cell, 1.0, size.x - 2.51)
	var fz := clampf((z - origin.y) / cell, 1.0, size.y - 2.51)
	var i := int(fx + 0.5)
	var j := int(fz + 0.5)
	fx -= i
	fz -= j
	var a0 := 0.5 * (0.5 - fx) * (0.5 - fx)
	var a2 := 0.5 * (0.5 + fx) * (0.5 + fx)
	var a1 := 1.0 - a0 - a2
	var b0 := 0.5 * (0.5 - fz) * (0.5 - fz)
	var b2 := 0.5 * (0.5 + fz) * (0.5 + fz)
	var w := size.x * 3
	var k := (j - 1) * w + (i - 1) * 3
	var y0 := (_h.decode_u32(k) & 0xffffff) * a0 + (_h.decode_u32(k + 3) & 0xffffff) * a1 + (_h.decode_u32(k + 6) & 0xffffff) * a2
	k += w
	var y1 := (_h.decode_u32(k) & 0xffffff) * a0 + (_h.decode_u32(k + 3) & 0xffffff) * a1 + (_h.decode_u32(k + 6) & 0xffffff) * a2
	k += w
	var y2 := (_h.decode_u32(k) & 0xffffff) * a0 + (_h.decode_u32(k + 3) & 0xffffff) * a1 + (_h.decode_u32(k + 6) & 0xffffff) * a2
	return low + (y0 * b0 + y1 * (1.0 - b0 - b2) + y2 * b2) / 256.0


## 0 .. 1: how much sun there is.
func sunny(x: float, z: float) -> float:
	var p := Vector2i((Vector2(x, z) - origin).round()).clamp(Vector2i.ZERO, size * 2 - Vector2i.ONE)
	return sun_map.get_pixelv(p).r


func height(x: float, z: float) -> float:
	if level > LOW:
		var y := deck_at(x, z)
		if level > y - 3.5:                  # (never true of NAN)
			return y
	return _wide(x, z)


## The deck over a place: [it, how far along (its points), how far aside (m)], or [] for none.
func deck_over(x: float, z: float) -> Array:
	var here = _decks.get(Vector2i(floori(x / NET_CELL), floori(z / NET_CELL)))
	if here:
		for e: Array in here:
			var a: Array = e[0].line[e[1]]
			var b: Array = e[0].line[e[1] + 1]
			var dx: float = b[0] - a[0]
			var dz: float = b[1] - a[1]
			var t: float = ((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz)
			if t < -0.12 or t > 1.12 or t < 0.0 and e[1] == 0 or t > 1.0 and e[1] == e[0].line.size() - 2:
				continue
			var aside: float = (x - a[0] - dx * t) * lerpf(a[3], b[3], t) + (z - a[1] - dz * t) * lerpf(a[4], b[4], t)
			if aside >= e[0].cols[0][0] and aside <= e[0].cols[-1][0]:
				return [e[0], e[1] + t, aside]
	return []


## Its height there, NAN where there is none.
func deck_at(x: float, z: float) -> float:
	var on_ := deck_over(x, z)
	if on_.is_empty():
		return NAN
	var d: Dictionary = on_[0]
	var i := mini(int(on_[1]), d.line.size() - 2)
	var y: float = lerpf(d.line[i][2], d.line[i + 1][2], on_[1] - i)
	for k in d.cols.size() - 1:
		if on_[2] <= d.cols[k + 1][0] or k == d.cols.size() - 2:
			return y + lerpf(d.cols[k][1], d.cols[k + 1][1], (on_[2] - d.cols[k][0]) / (d.cols[k + 1][0] - d.cols[k][0]))
	return y


## 0 .. 1: how much somebody at `p` is under one of them, or about to be, coming down the run below: for the camera, which has to come
## down before they are out of its sight and stay there till it is out itself.
func under(p: Vector3) -> float:
	var most := 0.0
	for d: Dictionary in info.get("decks", []):
		var x: float = p.x - d.at[0]
		var z: float = p.z - d.at[1]
		var on_: float = x * d.at[2] + z * d.at[3]
		var deep: float = d.deep
		if absf(on_) > deep + 70.0 or absf(x * d.at[3] - z * d.at[2]) > d.half + 8.0:
			continue
		var roof: float = d.line[d.line.size() / 2][2]
		if p.y > roof - 2.0 + 0.6 * maxf(-on_, 0.0):          # up on it, or in the air over it
			continue
		most = maxf(most, smoothstep(-deep - 48.0, -deep - 10.0, on_) * smoothstep(deep + 56.0, deep + 28.0, on_))
	return most


func normal(x: float, z: float) -> Vector3:
	const E := 0.9
	return Vector3(height(x - E, z) - height(x + E, z), 2.0 * E, height(x, z - E) - height(x, z + E)).normalized()


## What the snow is here: x bare rock, y powder, z groomed, w ice; 0 .. 1 each.
func ground(x: float, z: float) -> Color:
	if level > LOW and level > deck_at(x, z) - 3.5:
		return Color(0, 0, 1, 0)
	var i := clampi(roundi((x - origin.x) / cell), 0, size.x - 1)
	var j := clampi(roundi((z - origin.y) / cell), 0, size.y - 1)
	var k := (j * size.x + i) * 4
	return Color(_g[k] / 255.0, _g[k + 1] / 255.0, _g[k + 2] / 255.0, _g[k + 3] / 255.0)


## Files the pieces of a road that lie on the snow, not those that go under a run.
func _pave(l: Array) -> void:
	for i in l.size() - 1:
		if l[i].size() > 3 and int(l[i][3]) == 2:
			continue
		var a := Vector2(l[i][0], l[i][1])
		var b := Vector2(l[i + 1][0], l[i + 1][1])
		_paved.get_or_add(Vector2i(((a + b) * 0.5 / PAVED_CELL).floor()), PackedVector2Array()).append_array([a, b])


## How much of what lies underfoot is tarmac, 0 .. 1: as `paint.py` and the snow's shader draw it.
func tarmac(x: float, z: float) -> float:
	if level > LOW and level > deck_at(x, z) - 3.5:
		return 0.0
	var p := Vector2(x, z)
	var c := Vector2i((p / PAVED_CELL).floor())
	var least := 99.0
	for i in range(-1, 2):
		for j in range(-1, 2):
			var here = _paved.get(c + Vector2i(i, j))
			if here:
				for k in range(0, here.size(), 2):
					least = minf(least, Geometry2D.get_closest_point_to_segment(p, here[k], here[k + 1]).distance_squared_to(p))
	return smoothstep(-0.35, 0.45, Roads.HALF - sqrt(least))


## A tree, a house or a net within `r` of a point: (x, z, radius), or INF for none. What is solid has 1000 added to its
## radius.
func stands(x: float, z: float, r: float) -> Vector3:
	var c := Vector2i(floori(x / TREE_CELL), floori(z / TREE_CELL))
	var best := Vector3.INF
	var least := r
	for i in range(-1, 2):
		for j in range(-1, 2):
			var here = _stand.get(c + Vector2i(i, j))
			if here:
				for t: Vector3 in here:
					var far := fmod(t.z, 1000.0) + r
					var d := (t.x - x) * (t.x - x) + (t.y - z) * (t.y - z)
					if d < far * far and sqrt(d) - far + r < least:
						least = sqrt(d) - far + r
						best = t
	return best


## The part of the mountain with a character of its own that a point lies in, null for none (`AREAS` in plan.py).
func area(x: float, z: float) -> Variant:
	var cell_ := Vector2i(floori(x / 16.0), floori(z / 16.0))      # to the nearest 16 m: a wood asks for every tree
	if not _areas.has(cell_):
		_areas[cell_] = _area_at(Vector2(cell_) * 16.0 + Vector2(8, 8))
	return _areas[cell_]


func _area_at(p: Vector2) -> Variant:
	for a: Dictionary in info.areas:
		for i in range(1, a.line.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, Vector2(a.line[i - 1][0], a.line[i - 1][1]), Vector2(a.line[i][0], a.line[i][1]))
			if q.distance_squared_to(p) < a.reach * a.reach:
				return a
	return null


func inside(x: float, z: float, edge := 40.0) -> bool:
	return x > origin.x + edge and z > origin.y + edge and x < origin.x + size.x * cell - edge and z < origin.y + size.y * cell - edge


## On the snow at a point.
func on(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


## The slope (x, z) and the height (y) at the nearest cell, carried on to the point: rough but cheap, for snow
## in its hundreds.
func quick(x: float, z: float) -> Vector3:
	var i := clampi(roundi((x - origin.x) / cell), 1, size.x - 2)
	var j := clampi(roundi((z - origin.y) / cell), 1, size.y - 2)
	var k := (j * size.x + i) * 3
	var w := size.x * 3
	var gx := ((_h.decode_u32(k + 3) & 0xffffff) - (_h.decode_u32(k - 3) & 0xffffff)) / 1024.0
	var gz := ((_h.decode_u32(k + w) & 0xffffff) - (_h.decode_u32(k - w) & 0xffffff)) / 1024.0
	var y := low + (_h.decode_u32(k) & 0xffffff) / 256.0
	return Vector3(gx, y + gx * (x - origin.x - i * cell) + gz * (z - origin.y - j * cell), gz)


## Something solid people have built.
func block(x: float, z: float, r: float) -> void:
	_put(x, z, r)


## Is there anything on this side of a place that a net should keep people from? Nets stand nowhere else (Guillaume,
## 2026-12-29: "nets should not go everywhere. Only when there is a precipice or danger"): a drop too steep to ride
## within 26 m, bare rock within 12, or crevasses within 24.
func danger(p: Vector2, out: Vector2) -> bool:
	for far: float in [4.0, 8.0, 12.0]:
		if ground(p.x + out.x * far, p.y + out.y * far).r > 0.5:
			return true
	for far: float in [12.0, 18.0, 24.0]:
		if ground(p.x + out.x * far, p.y + out.y * far).a > 0.3 and _area_at(p + out * far) != null and _area_at(p + out * far).kind == "ice":
			return true
	var from := height(p.x, p.y)
	for far: float in [6.0, 12.0, 18.0, 26.0]:
		var to := height(p.x + out.x * far, p.y + out.y * far)
		var over := 6.0 if far < 20.0 else 8.0
		if from - to > over * 0.95:
			return true
		from = to
	return false


## Does the ground break away on this side of a place, out of sight and too steep to ride? The edges of all runs have a
## net there, whatever their colour (Guillaume, 2026-12-29: "From the start there are none on the right of the ruisseau").
func abyss(p: Vector2, out: Vector2) -> bool:
	var h := []
	for k in 13:                             # every 3 m, 36 m out
		h.append(height(p.x + out.x * k * 3.0, p.y + out.y * k * 3.0) - height(p.x, p.y))
	for k in 9:
		if h[k] > 2.0:                       # a bank in between holds them
			return false
		if h[k] - h[k + 2] > 8.4 and h[k + 4] < -15.0:                   # 55 degrees, and on down
			return true
		var q := p + out * k * 3.0
		if k > 0 and k < 6 and h[k] < -1.5 and h[k + 3] < h[k] - 7.0 and ground(q.x, q.y).r > 0.5:       # or down over rock
			return true
	return false


## What a net along these places keeps of itself: where there is danger outside, and a post or two beyond. In
## rolls of 15 to 27 m with a gap after each ("Even between net segments there can be gaps").
func needed(net: PackedVector2Array, out: PackedVector2Array, only_abyss := false) -> Array[PackedVector2Array]:
	var bad := []
	for i in net.size():
		bad.append(abyss(net[i], out[i]) if only_abyss else danger(net[i], out[i]))
	var kept: Array[PackedVector2Array] = []
	var one := PackedVector2Array()
	for i in net.size() + 1:
		if one.size() > 3 and i < net.size() - 3:
			var long := one[0].distance_to(one[-1])
			if long > 15.0 + 12.0 * fposmod(sin(one[0].x * 3.7 + one[0].y * 9.1) * 91.7, 1.0):
				kept.append(one)
				one = PackedVector2Array()
		if i < net.size() and range(maxi(i - 2, 0), mini(i + 3, net.size())).any(func(k: int) -> bool: return bad[k]):
			one.append(net[i])
			continue
		if one.size() > 3:
			kept.append(one)
		one = PackedVector2Array()
	return kept


## A net to be caught in.
func fence(net: PackedVector2Array, hard: float) -> void:
	for i in net.size() - 1:
		var one := [net[i], net[i + 1], hard]
		var a := Vector2i((net[i].min(net[i + 1]) / NET_CELL).floor())
		var b := Vector2i((net[i].max(net[i + 1]) / NET_CELL).floor())
		for x in range(a.x, b.x + 1):
			for y in range(a.y, b.y + 1):
				_nets.get_or_add(Vector2i(x, y), []).append(one)


## The stretch of net crossed on the way from `a` to `b`, [] for none.
func net_across(a: Vector2, b: Vector2) -> Array:
	for p: Vector2 in [b, a]:
		for one: Array in _nets.get(Vector2i((p / NET_CELL).floor()), []):
			if Geometry2D.segment_intersects_segment(a, b, one[0], one[1]) != null:
				return one
	return []
