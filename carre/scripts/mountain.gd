class_name Mountain
extends Course
## The whole mountain: a 3 x 4 km tile you can ride anywhere, 1400 m from the summit to the village,
## with the cross course built into it. Drawn by hand in `tools/mountain/plan.py` and worked on by water, wind
## and snow in `tools/mountain/bake.py`; this class reads what came out (`assets/mountain/`).
##
## It answers the same questions as a Course (height, normal), so a Rider, the snow and the body work on
## it unchanged. Within the cross's nets the course's own 1 m grid is the truth, blended in over a few metres.

const DIR := "res://assets/mountain/"
const JOIN := Vector2(9.0, 13.0)     # metres past the lane: the course's grid gives way to the mountain's
const TREE_CELL := 8.0

var cross: Course
var info := {}
var size := Vector2i.ZERO            # cells
var cell := 2.0
var low := 0.0
var origin := Vector2.ZERO           # world place of the first cell
var height_map: Image                # 24 bits of height, 4 mm a step
var light_map: Image                 # slope x, slope z, sun, open sky
var ground_map: Image                # bare rock, powder, groomed, ice (over 0.9: the lake)
var firs := PackedFloat32Array()     # x, z, height
var rocks := PackedFloat32Array()    # x, z, size
var _h := PackedByteArray()
var _g := PackedByteArray()
var _stand := {}                     # cell -> what stands there: Vector3(x, z, radius), + 1000 on the radius for a rock


func _init(c: Course) -> void:
	super(false)
	cross = c
	info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "mountain.json"))
	size = Vector2i(int(info.nx), int(info.nz))
	cell = info.cell
	low = info.low
	origin = Vector2(info.x0, info.z0)
	height_map = _picture("height", Image.FORMAT_RGB8)
	light_map = _picture("light", Image.FORMAT_RGBA8)
	ground_map = _picture("ground", Image.FORMAT_RGBA8)
	_h = height_map.get_data()
	_h.append(0)                     # so the last cell can be read as 32 bits
	_g = ground_map.get_data()
	var f := FileAccess.get_file_as_bytes(DIR + "things.bin").to_float32_array()
	firs = f.slice(0, int(info.trees) * 3)
	rocks = f.slice(int(info.trees) * 3)
	for i in range(0, firs.size(), 3):
		_put(firs[i], firs[i + 1], 0.16 + firs[i + 2] * 0.014)
	for i in range(0, rocks.size(), 3):
		_put(rocks[i], rocks[i + 1], 1000.0 + rocks[i + 2] * 0.62)


static func _picture(name: String, format: int) -> Image:
	var im := Image.new()
	im.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + name + ".bin"))
	im.convert(format)
	return im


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


func height(x: float, z: float) -> float:
	if x > cross.x0 + 2 and z > cross.z0 + 2 and x < cross.x0 + cross.nx - 3 and z < cross.z0 + cross.nz - 3:
		var p := cross.past(x, z)
		if p < JOIN.x:
			return cross.height(x, z)
		if p < JOIN.y:
			return lerpf(cross.height(x, z), _wide(x, z), smoothstep(JOIN.x, JOIN.y, p))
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


## A tree or a rock within `r` of a point: (x, z, radius), or INF for none. A rock's radius has 1000 added.
func stands(x: float, z: float, r: float) -> Vector3:
	var c := Vector2i(floori(x / TREE_CELL), floori(z / TREE_CELL))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var here = _stand.get(c + Vector2i(i, j))
			if here:
				for t: Vector3 in here:
					var far := fmod(t.z, 1000.0) + r
					if (t.x - x) * (t.x - x) + (t.y - z) * (t.y - z) < far * far:
						return t
	return Vector3.INF


func inside(x: float, z: float, edge := 40.0) -> bool:
	return x > origin.x + edge and z > origin.y + edge and x < origin.x + size.x * cell - edge and z < origin.y + size.y * cell - edge


## On the snow at a point.
func on(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


# A Course's questions that only make sense on the built lane.

func roller_at(_s: float) -> int:
	return -1


func bumps(_s: float) -> float:
	return 0.0


func bank(_s: float) -> float:
	return 0.0


func locate(_x: float, _z: float, s: float) -> Vector2:
	return Vector2(s, 0.0)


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
