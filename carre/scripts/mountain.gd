class_name Mountain
extends RefCounted
## The whole mountain: a 3 x 4 km tile you can ride anywhere, 1400 m from the summit to the village,
## drawn by hand in `tools/mountain/plan.py` and worked on by water, wind
## and snow in `tools/mountain/bake.py`; this class reads what came out (`assets/mountain/`).

const DIR := "res://assets/mountain/"
const TREE_CELL := 8.0

var info := {}
var size := Vector2i.ZERO            # cells
var cell := 2.0
var low := 0.0
var origin := Vector2.ZERO           # world place of the first cell
const NET := 2000.0

var height_map: Image                # 24 bits of height, 4 mm a step
var light_map: Image                 # slope x, slope z, light thrown back by other slopes, open sky
var sun_map: Image                   # where the sun gets to, 1 m a dot: the shadows of hills, trees and houses
var _areas := {}
var ground_map: Image                # bare rock, powder, groomed, ice (over 0.9: the lake)
var pictures := {}
var firs := PackedFloat32Array()     # x, z, height
var _h := PackedByteArray()
var _g := PackedByteArray()
var _stand := {}                     # cell -> what stands there: Vector3(x, z, radius), + 1000 on the radius for something solid, + NET for a net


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
	firs = FileAccess.get_file_as_bytes(DIR + "things.bin").to_float32_array()
	for i in range(0, firs.size(), 3):
		_put(firs[i], firs[i + 1], 0.16 + firs[i + 2] * 0.014)
	for net: Array in info.nets:         # as good as a row of soft posts
		for i in net.size() - 1:
			var a := Vector2(net[i][0], net[i][1])
			var b := Vector2(net[i + 1][0], net[i + 1][1])
			var n := maxi(ceili(a.distance_to(b)), 1)
			for k in n:
				var p := a.lerp(b, (k + 0.5) / n)
				_put(p.x, p.y, NET + 0.45)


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
	return _wide(x, z)


func normal(x: float, z: float) -> Vector3:
	const E := 0.9
	return Vector3(height(x - E, z) - height(x + E, z), 2.0 * E, height(x, z - E) - height(x, z + E)).normalized()


## What the snow is here: x bare rock, y powder, z groomed, w ice; 0 .. 1 each.
func ground(x: float, z: float) -> Color:
	var i := clampi(roundi((x - origin.x) / cell), 0, size.x - 1)
	var j := clampi(roundi((z - origin.y) / cell), 0, size.y - 1)
	var k := (j * size.x + i) * 4
	return Color(_g[k] / 255.0, _g[k + 1] / 255.0, _g[k + 2] / 255.0, _g[k + 3] / 255.0)


## A tree, a house or a net within `r` of a point: (x, z, radius), or INF for none. What is solid has 1000 added to its
## radius, a net `NET`.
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
					if d < far * far and sqrt(d) - far + r < least:      # the nearest: of a net's many posts, the one ridden into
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
