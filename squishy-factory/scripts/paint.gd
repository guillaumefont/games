class_name Paint
extends RefCounted
## What a finger draws on the front of a squishy: strokes kept in its spec, and the picture its skin shows.
## A stroke is [pen, x, y, x, y, ...], places on the squishy seen from the front.

## colour and radius of each pen
const PENS := {"ink": ["3a0f3d", .075], "white": ["ffffff", .05], "cheek": ["ff7fa8", .15], "red": ["e8274b", .075], "blue": ["2f8dff", .075], "gold": ["ffc400", .075]}
const SIZE := 256
const SCALE := .36             # as in shaders/body.gdshaderinc
const NEED := 3                # strokes that make a face: two eyes and a mouth
const MOST := 60
static var _brushes := {}

var strokes: Array
var texture: ImageTexture
var _image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)


func _init(all: Array) -> void:
	strokes = all
	texture = ImageTexture.create_from_image(_image)
	for s in strokes:
		for i in range(1, s.size() - 1, 2):
			_line(s[0], Vector2(s[maxi(1, i - 2)], s[maxi(2, i - 1)]), Vector2(s[i], s[i + 1]))
	_show()


## The colours are sent multiplied by their alpha, or the smoothed edge of a stroke would shine.
func _show() -> void:
	var im: Image = _image.duplicate()
	im.premultiply_alpha()
	texture.update(im)


static func _brush(pen: String) -> Image:
	if not _brushes.has(pen):
		var r: float = PENS[pen][1] * SCALE * SIZE
		var n := ceili(r) * 2 + 2
		var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				im.set_pixel(x, y, Color(PENS[pen][0], clampf(r - Vector2(x + .5 - n / 2.0, y + .5 - n / 2.0).length() + .5, 0, 1)))
		_brushes[pen] = im
	return _brushes[pen]


func _line(pen: String, a: Vector2, b: Vector2) -> void:
	var im := _brush(pen)
	var n := maxi(1, ceili(a.distance_to(b) / (PENS[pen][1] * .35)))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		_image.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(Vector2(.5 + p.x * SCALE, .5 - p.y * SCALE) * SIZE) - im.get_size() / 2)


func start(pen: String, p: Vector2) -> void:
	if strokes.size() >= MOST:
		return
	strokes.append([pen, snappedf(p.x, .01), snappedf(p.y, .01)])
	_line(pen, p, p)
	_show()


## The finger goes on drawing.
func go(p: Vector2) -> void:
	if strokes.is_empty():
		return
	var s: Array = strokes[-1]
	var was := Vector2(s[-2], s[-1])
	if was.distance_to(p) < .025 or s.size() > 400:
		return
	s.append_array([snappedf(p.x, .01), snappedf(p.y, .01)])
	_line(s[0], was, p)
	_show()


func clear() -> void:
	strokes.clear()
	_image.fill(Color(0, 0, 0, 0))
	_show()
