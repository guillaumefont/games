class_name Garage
extends RefCounted
## The garage: car models and paints. Each model belongs to a class (Sim.CLASS_MODELS: GT, Formula,
## Rally) with its own feel; within a class the cars drive the same, so a pick there is about style. The chosen paint also colours the race HUD (Guillaume, 2026-12-06).
## Cars are drawn in car space, in metres: +x is the nose, the body is Sim.CAR_LENGTH x CAR_WIDTH.

const MODELS := [
	{"id": "dart", "name": "Dart", "blurb": "Rear-engined track coupe, huge wing"},
	{"id": "wedge", "name": "Wedge", "blurb": "Sharp V12 wedge, engine on show"},
	{"id": "formula", "name": "Formula", "blurb": "Open wheels, halo, front and rear wings"},
	{"id": "bubble", "name": "Roadster", "blurb": "Open 60s V8 roadster, twin stripes"},
	{"id": "muscle", "name": "Muscle", "blurb": "Long bonnet, twin stripes, chrome"},
	{"id": "rally", "name": "Rally", "blurb": "Box arches, roof scoop, light pod"},
	{"id": "proto", "name": "Proto", "blurb": "Endurance prototype with a shark fin"},
	{"id": "pickup", "name": "Speedster", "blurb": "Open-top mid-engined hypercar"},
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
# Drawing (Guillaume, 2026-12-06: "Build them as very detailed 3d model, then project as a 2d
# image"), then, after the 3D models looked too basic: "Ok draw the top down 2d version". Each model
# is a top-down illustration (tools/cars/draw_cars.py, SVG drawn from real-car references) rendered to
# cars/<id>.png with a paint mask cars/<id>_mask.png; the car_paint shader tints the paint.

const SPRITE_M := Vector2(5.0, 2.5)  # metres covered by a car sprite (600x300 px at 120 px/m)
const SHADER := preload("res://shaders/car_paint.gdshader")

## The transform the car is drawn under (identity on the track; scaled and turned in a menu).
static var _base := Transform2D.IDENTITY
static var _tex := {}


static func texture(model: int, mask := false) -> Texture2D:
	var id: String = MODELS[clampi(model, 0, MODELS.size() - 1)].id
	var key := id + ("_mask" if mask else "")
	if not _tex.has(key):
		_tex[key] = load("res://cars/%s.png" % key)
	return _tex[key]


## Gives `ci` the paint shader (its own material, so every car keeps its paint).
static func _paint(ci: CanvasItem, model: int, col: Color) -> void:
	var m := ci.material as ShaderMaterial
	if m == null or m.shader != SHADER:
		m = ShaderMaterial.new()
		m.shader = SHADER
		ci.material = m
		ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.set_shader_parameter("mask", texture(model, true))
	m.set_shader_parameter("paint", col)


## Draws one car, nose along +x. `shadow_dir`: the shadow's offset in car space.
## `steer` is kept for callers; the rendered wheels point straight.
static func draw_car(ci: CanvasItem, model: int, col: Color, _steer := 0.0, braking := false, shadow_dir := Vector2(0.45, 0.6), ghost := false) -> void:
	_paint(ci, model, Color(col, 1.0))
	var tex := texture(model)
	var r := Rect2(-SPRITE_M / 2.0, SPRITE_M)
	if ghost:
		ci.draw_texture_rect(tex, r, false, Color(1, 1, 1, col.a))
		return
	# soft shadow: the car's own outline, black, in three widening layers
	for k in 3:
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2.ONE * (1.0 + k * 0.035), 0.0, shadow_dir))
		ci.draw_texture_rect(tex, r, false, Color(0, 0, 0, 0.16))
	ci.draw_set_transform_matrix(_base)
	ci.draw_texture_rect(tex, r, false)
	if braking:
		for side in [-1.0, 1.0]:
			ci.draw_circle(Vector2(-2.25, 0.6 * side), 0.5, Color(1, 0.16, 0.16, 0.22))
			ci.draw_circle(Vector2(-2.1, 0.6 * side), 0.16, Color(1, 0.3, 0.3, 0.8))


## A car drawn in a menu: nose up, `px` pixels per metre, centred on `at`.
static func draw_preview(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color, steer := 0.0) -> void:
	_base = Transform2D(-PI / 2.0, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, steer, false, Vector2(-0.5, 0.4))  # shadow down-right on screen
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)


## A small car in a menu tag: nose right, `px` pixels per metre, centred on `at`, no shadow.
static func draw_icon(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color) -> void:
	_base = Transform2D(0.0, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, 0.0, false, Vector2.ZERO, true)
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)
