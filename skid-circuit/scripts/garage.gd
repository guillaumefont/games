class_name Garage
extends RefCounted
## The garage: car models and paints. Looks only: every model drives the same, so a pick is about
## style, never about speed. The chosen paint also colours the race HUD (Guillaume, 2026-12-06).
## Cars are drawn in car space, in metres: +x is the nose, the body is Sim.CAR_LENGTH x CAR_WIDTH.

const MODELS := [
	{"id": "dart", "name": "Dart", "blurb": "The classic: round, quick, honest"},
	{"id": "wedge", "name": "Wedge", "blurb": "A doorstop nose and a flat deck"},
	{"id": "formula", "name": "Formula", "blurb": "Open wheels, front and rear wings"},
	{"id": "bubble", "name": "Bubble", "blurb": "Tiny, round and always smiling"},
	{"id": "muscle", "name": "Muscle", "blurb": "Long bonnet, twin stripes, loud"},
	{"id": "rally", "name": "Rally", "blurb": "Boxy, roof vent, light pod up front"},
	{"id": "proto", "name": "Proto", "blurb": "Endurance racer with a tail fin"},
	{"id": "pickup", "name": "Pickup", "blurb": "A cab, a bed, and no excuses"},
]

const PAINTS := [
	{"name": "Orange", "color": Color("#ff7a1a")},
	{"name": "Red", "color": Color("#e8323c")},
	{"name": "Yellow", "color": Color("#ffc93c")},
	{"name": "Lime", "color": Color("#8fd13f")},
	{"name": "Teal", "color": Color("#16c0b0")},
	{"name": "Blue", "color": Color("#2f7cf6")},
	{"name": "Purple", "color": Color("#9b5cf0")},
	{"name": "Pink", "color": Color("#ff5fa2")},
	{"name": "White", "color": Color("#f1f3f6")},
	{"name": "Black", "color": Color("#2a2d34")},
]


static func model_index() -> int:
	return clampi(int(Save.setting("car_model", 0)), 0, MODELS.size() - 1)


static func paint_index() -> int:
	return clampi(int(Save.setting("car_paint", 0)), 0, PAINTS.size() - 1)


static func paint() -> Color:
	return PAINTS[paint_index()].color


## The HUD and menu accent for a paint: white and black paints keep the orange.
static func accent_for(c: Color) -> Color:
	if c.s < 0.25:
		return PAINTS[0].color
	return c


# ---------------------------------------------------------------------------------------
# Drawing (Guillaume, 2026-12-06: "clean and smooth but not low poly"): every body is a curve
# (a few points, mirrored and rounded with Catmull-Rom), filled with soft shading that is lighter
# along the spine, with an antialiased edge, a glossy highlight and tinted glass.

## Per model, in metres, the left half of each shape from the nose round to the tail (y <= 0);
## the right half is mirrored. body; glass: the whole greenhouse; roof: the painted roof over it.
## wheels: [x, |y|, length, width]. open: wheels outside the body (drawn on top of the shadow).
const SHAPES := {
	"dart": {"body": [[2.15, 0], [2.1, -0.48], [1.92, -0.8], [1.45, -0.93], [0.5, -0.9], [-0.4, -0.86], [-1.35, -0.93], [-1.95, -0.86], [-2.15, -0.5], [-2.17, 0]],
		"glass": [[0.85, 0], [0.76, -0.58], [0.35, -0.72], [-0.75, -0.68], [-1.12, -0.52], [-1.18, 0]],
		"roof": [[0.42, 0], [0.36, -0.55], [-0.62, -0.53], [-0.8, 0]],
		"wheels": [[1.3, 0.86, 0.72, 0.3], [-1.32, 0.88, 0.74, 0.32]], "stripe": 1},
	"wedge": {"body": [[2.17, 0], [2.15, -0.28], [1.85, -0.72], [0.9, -0.93], [-1.6, -0.94], [-2.08, -0.86], [-2.15, -0.4], [-2.15, 0]],
		"glass": [[1.0, 0], [0.86, -0.62], [0.2, -0.74], [-0.55, -0.66], [-0.7, 0]],
		"roof": [[0.42, 0], [0.36, -0.55], [-0.4, -0.52], [-0.5, 0]],
		"wheels": [[1.25, 0.86, 0.72, 0.3], [-1.32, 0.9, 0.78, 0.34]], "slats": 1},
	"formula": {"body": [[2.17, 0], [2.0, -0.13], [1.0, -0.22], [0.35, -0.45], [-0.75, -0.62], [-1.55, -0.52], [-1.9, -0.3], [-1.95, 0]],
		"glass": [[0.25, 0], [0.15, -0.28], [-0.45, -0.3], [-0.6, 0]],
		"wheels": [[1.38, 0.78, 0.78, 0.34], [-1.38, 0.8, 0.82, 0.42]], "open": 1, "wings": 1},
	"bubble": {"body": [[1.75, 0], [1.7, -0.52], [1.32, -0.88], [0.0, -0.95], [-1.32, -0.88], [-1.7, -0.52], [-1.75, 0]],
		"glass": [[1.0, 0], [0.9, -0.62], [0.35, -0.8], [-0.7, -0.78], [-1.05, -0.55], [-1.12, 0]],
		"roof": [[0.55, 0], [0.45, -0.6], [-0.45, -0.62], [-0.72, 0]],
		"wheels": [[1.0, 0.82, 0.6, 0.3], [-1.0, 0.82, 0.6, 0.3]]},
	"muscle": {"body": [[2.17, 0], [2.14, -0.62], [1.92, -0.9], [-1.9, -0.93], [-2.14, -0.72], [-2.17, 0]],
		"glass": [[0.05, 0], [-0.05, -0.68], [-1.2, -0.66], [-1.45, 0]],
		"roof": [[-0.3, 0], [-0.35, -0.58], [-1.0, -0.56], [-1.12, 0]],
		"wheels": [[1.3, 0.9, 0.78, 0.34], [-1.35, 0.92, 0.8, 0.36]], "stripe": 2, "scoop": 1},
	"rally": {"body": [[2.12, 0], [2.1, -0.7], [1.88, -0.92], [-1.95, -0.93], [-2.12, -0.8], [-2.14, 0]],
		"glass": [[1.05, 0], [0.95, -0.74], [-1.6, -0.74], [-1.78, 0]],
		"roof": [[0.62, 0], [0.56, -0.64], [-1.38, -0.64], [-1.45, 0]],
		"wheels": [[1.22, 0.88, 0.76, 0.34], [-1.25, 0.88, 0.76, 0.34]], "stripe": 1, "pod": 1, "vent": 1},
	"proto": {"body": [[2.18, 0], [2.1, -0.45], [1.75, -0.95], [1.0, -0.95], [0.62, -0.7], [-0.62, -0.7], [-1.0, -0.95], [-1.9, -0.93], [-2.15, -0.6], [-2.17, 0]],
		"glass": [[0.85, 0], [0.65, -0.44], [-0.25, -0.48], [-0.6, 0]],
		"wheels": [[1.32, 0.82, 0.76, 0.32], [-1.32, 0.84, 0.76, 0.34]], "fin": 1, "roundel": 1},
	"pickup": {"body": [[2.15, 0], [2.13, -0.72], [1.95, -0.93], [-2.1, -0.93], [-2.15, -0.8], [-2.16, 0]],
		"glass": [[1.25, 0], [1.12, -0.76], [-0.05, -0.76], [-0.12, 0]],
		"roof": [[0.85, 0], [0.8, -0.68], [0.12, -0.68], [0.08, 0]],
		"wheels": [[1.3, 0.9, 0.8, 0.36], [-1.35, 0.92, 0.82, 0.38]], "bed": 1},
}

## The transform the car is drawn under (identity on the track; scaled and turned in a menu).
static var _base := Transform2D.IDENTITY
static var _cache := {}


## The half outline mirrored into a closed loop, rounded by Catmull-Rom.
static func _curve(half: Array, sub := 5) -> PackedVector2Array:
	var key := str(half.hash()) + ":" + str(sub)
	if _cache.has(key):
		return _cache[key]
	var raw: Array[Vector2] = []
	for p in half:
		raw.append(Vector2(p[0], p[1]))
	for i in range(half.size() - 2, 0, -1):
		raw.append(Vector2(half[i][0], -half[i][1]))
	var out := PackedVector2Array()
	var n := raw.size()
	for i in n:
		var p0 := raw[(i - 1 + n) % n]
		var p1 := raw[i]
		var p2 := raw[(i + 1) % n]
		var p3 := raw[(i + 2) % n]
		for k in sub:
			var t := float(k) / sub
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	_cache[key] = out
	return out


## A shape filled with soft shading: `mid` along the spine, `edge` at the rim; then a smooth edge.
static func _fill(ci: CanvasItem, pts: PackedVector2Array, mid: Color, edge: Color, line := true) -> void:
	var half := 0.01
	for p in pts:
		half = maxf(half, absf(p.y))
	var n := pts.size()
	var no_uv := PackedVector2Array()
	for i in n:
		# each rim segment joined to the spine below it: shading by distance from the spine
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var sa := Vector2(a.x, 0.0)
		var sb := Vector2(b.x, 0.0)
		var ca := edge.lerp(mid, pow(1.0 - absf(a.y) / half, 0.7))
		var cb := edge.lerp(mid, pow(1.0 - absf(b.y) / half, 0.7))
		ci.draw_primitive(PackedVector2Array([sa, a, b]), PackedColorArray([mid, ca, cb]), no_uv)
		ci.draw_primitive(PackedVector2Array([sa, b, sb]), PackedColorArray([mid, cb, mid]), no_uv)
	if line:
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, edge.darkened(0.1), 0.05, true)


static func _wheel(ci: CanvasItem, at: Vector2, ang: float, len: float, wid: float) -> void:
	ci.draw_set_transform_matrix(_base * Transform2D(ang, at))
	var r := Rect2(-len / 2, -wid / 2, len, wid)
	ci.draw_colored_polygon(World.round_rect_points(r, wid * 0.45), Color(0.07, 0.07, 0.08))
	ci.draw_colored_polygon(World.round_rect_points(r.grow(-wid * 0.18), wid * 0.3), Color(0.16, 0.16, 0.18))
	ci.draw_set_transform_matrix(_base)


static func _lamp(ci: CanvasItem, at: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 14:
		var a := k * TAU / 14
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, 0.03, true)


## Draws one car. `shadow_dir`: the shadow's offset in car space.
static func draw_car(ci: CanvasItem, model: int, col: Color, steer := 0.0, braking := false, shadow_dir := Vector2(0.45, 0.6), ghost := false) -> void:
	var id: String = MODELS[clampi(model, 0, MODELS.size() - 1)].id
	var sh: Dictionary = SHAPES[id]
	var body := _curve(sh.body)
	if ghost:
		ci.draw_colored_polygon(body, col)
		return
	var light := col.lightened(0.32)
	var dark := col.darkened(0.3)
	# soft shadow: the body, grown, in three faint layers
	for k in 3:
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2.ONE * (1.0 + k * 0.05), 0.0, shadow_dir))
		ci.draw_colored_polygon(body, Color(0, 0, 0, 0.13))
	ci.draw_set_transform_matrix(_base)
	# wheels (front ones steer)
	for w in sh.wheels:
		for side in [-1.0, 1.0]:
			_wheel(ci, Vector2(w[0], w[1] * side), steer if w[0] > 0 else 0.0, w[2], w[3])
	if sh.has("wings"):
		var fw := _curve([[2.2, 0], [2.18, -0.7], [2.05, -0.95], [1.85, -0.93], [1.88, 0]], 3)
		_fill(ci, fw, light, dark)
		var rw := _curve([[-1.75, 0], [-1.75, -0.8], [-2.15, -0.82], [-2.17, 0]], 3)
		_fill(ci, rw, col.darkened(0.15), dark)
	# body
	_fill(ci, body, light, dark)
	# a glossy highlight running along the left shoulder
	var hl := PackedVector2Array()
	for p in body:
		if p.y < 0 and absf(p.x) < 1.95:
			hl.append(Vector2(p.x, p.y * 0.72))
	if hl.size() > 2:
		ci.draw_polyline(hl, Color(1, 1, 1, 0.3), 0.09, true)
	# stripes
	if sh.get("stripe", 0) == 1:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(2.0, -0.14), Vector2(2.0, 0.14), Vector2(-2.04, 0.14), Vector2(-2.04, -0.14)]), Color(1, 1, 1, 0.95))
	elif sh.get("stripe", 0) == 2:
		for y in [-0.3, 0.3]:
			var st := PackedVector2Array([Vector2(2.04, y - 0.11), Vector2(2.04, y + 0.11), Vector2(-2.08, y + 0.11), Vector2(-2.08, y - 0.11)])
			ci.draw_colored_polygon(st, Color(1, 1, 1, 0.92))
	if sh.has("scoop"):
		_fill(ci, _curve([[1.6, 0], [1.58, -0.22], [0.9, -0.24], [0.85, 0]], 3), col.darkened(0.3), Color(0.08, 0.08, 0.1), true)
	if sh.has("bed"):
		_fill(ci, _curve([[-0.3, 0], [-0.3, -0.72], [-2.0, -0.72], [-2.02, 0]], 2), col.darkened(0.55), col.darkened(0.35), true)
		for x in [-0.75, -1.2, -1.65]:
			ci.draw_line(Vector2(x, -0.66), Vector2(x, 0.66), Color(0, 0, 0, 0.28), 0.06, true)
	if sh.has("slats"):
		for k in 4:
			var x := -1.25 - k * 0.2
			ci.draw_line(Vector2(x, -0.55), Vector2(x, 0.55), Color(0, 0, 0, 0.3), 0.07, true)
	# glass: deep blue, lighter at the windscreen, with a reflection streak
	var glass := _curve(sh.glass)
	_fill(ci, glass, Color("#3a4f6b"), Color("#141b26"))
	var gx := glass[0].x
	ci.draw_line(Vector2(gx - 0.12, -0.42), Vector2(gx - 0.32, 0.1), Color(1, 1, 1, 0.35), 0.08, true)
	if sh.has("roof"):
		_fill(ci, _curve(sh.roof), light.lightened(0.08), col.darkened(0.12))
		if sh.get("stripe", 0) == 1:
			var r0: Array = sh.roof
			ci.draw_colored_polygon(PackedVector2Array([Vector2(r0[0][0], -0.15), Vector2(r0[0][0], 0.15), Vector2(r0[r0.size() - 1][0], 0.15), Vector2(r0[r0.size() - 1][0], -0.15)]), Color(1, 1, 1, 0.95))
	if sh.has("open"):
		ci.draw_circle(Vector2(-0.18, 0), 0.19, Color.WHITE)  # helmet
		ci.draw_circle(Vector2(-0.12, 0), 0.08, Color("#ffd23f"))
	if sh.has("fin"):
		ci.draw_line(Vector2(-0.7, 0), Vector2(-2.1, 0), Color(1, 1, 1, 0.95), 0.12, true)
	if sh.has("roundel"):
		ci.draw_circle(Vector2(1.25, 0), 0.3, Color.WHITE)
		ci.draw_arc(Vector2(1.25, 0), 0.3, 0, TAU, 20, dark, 0.04, true)
	if sh.has("vent"):
		_fill(ci, _curve([[-0.2, 0], [-0.22, -0.22], [-0.65, -0.22], [-0.66, 0]], 2), Color(0.1, 0.1, 0.12), Color(0.05, 0.05, 0.06), true)
	# lamps
	var nose: float = sh.body[0][0]
	var tail: float = sh.body[sh.body.size() - 1][0]
	var head := Color("#fff4cf")
	if sh.has("pod"):
		for y in [-0.5, -0.17, 0.17, 0.5]:
			_lamp(ci, Vector2(nose - 0.12, y), 0.12, 0.12, head)
	elif not sh.has("open"):
		for side in [-1.0, 1.0]:
			_lamp(ci, Vector2(nose - 0.16, 0.6 * side), 0.09, 0.2, head)
	var tl := Color("#ff2a2a") if braking else Color("#8a1f1f")
	for side in [-1.0, 1.0]:
		_lamp(ci, Vector2(tail + 0.1, 0.6 * side), 0.07, 0.2, tl)
		if braking:
			ci.draw_circle(Vector2(tail - 0.3, 0.6 * side), 0.55, Color(1, 0.16, 0.16, 0.22))


## A car drawn in a menu: nose up, `px` pixels per metre, centred on `at`.
static func draw_preview(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color, steer := 0.0) -> void:
	_base = Transform2D(-PI / 2.0, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, steer, false, Vector2(-0.5, 0.4))  # shadow down-right on screen
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)
