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
# Drawing

static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), col)


static func _rr(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	ci.draw_colored_polygon(World.round_rect_points(r, rad), col)


## The transform the car is drawn under (identity on the track; scaled and turned in a menu).
static var _base := Transform2D.IDENTITY


static func _wheel(ci: CanvasItem, at: Vector2, ang: float, len := 0.76, wid := 0.34, col := Color(0.09, 0.09, 0.1)) -> void:
	ci.draw_set_transform_matrix(_base * Transform2D(ang, at))
	ci.draw_rect(Rect2(-len / 2, -wid / 2, len, wid), col)
	ci.draw_set_transform_matrix(_base)


static func _glass(ci: CanvasItem, pts: Array) -> void:
	_poly(ci, pts, Color("#1e2733"))
	# a glint on the front left corner of the glass
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	_poly(ci, [a, a.lerp(b, 0.42), a.lerp(pts[pts.size() - 1], 0.45)], Color(0.63, 0.78, 1.0, 0.35))


static func _lights(ci: CanvasItem, front: float, rear: float, half: float, braking: bool) -> void:
	ci.draw_rect(Rect2(front - 0.2, -half, 0.16, 0.34), Color("#fff6d0"))
	ci.draw_rect(Rect2(front - 0.2, half - 0.34, 0.16, 0.34), Color("#fff6d0"))
	var tail := Color("#ff2a2a") if braking else Color("#7a1d1d")
	ci.draw_rect(Rect2(rear + 0.02, -half, 0.15, 0.38), tail)
	ci.draw_rect(Rect2(rear + 0.02, half - 0.38, 0.15, 0.38), tail)
	if braking:
		ci.draw_circle(Vector2(rear - 0.3, -half + 0.2), 0.6, Color(1, 0.16, 0.16, 0.25))
		ci.draw_circle(Vector2(rear - 0.3, half - 0.2), 0.6, Color(1, 0.16, 0.16, 0.25))


## Draws one car. `shadow_dir`: the shadow's offset in car space (rotate the world offset into it).
static func draw_car(ci: CanvasItem, model: int, col: Color, steer := 0.0, braking := false, shadow_dir := Vector2(0.45, 0.6), ghost := false) -> void:
	var L := Sim.CAR_LENGTH
	var W := Sim.CAR_WIDTH
	var f := L / 2  # the nose
	var r := -L / 2  # the tail
	var h := W / 2
	var id: String = MODELS[clampi(model, 0, MODELS.size() - 1)].id
	if ghost:
		_rr(ci, Rect2(r, -h + 0.08, L, W - 0.16), 0.65, col)
		return
	var dark := col.darkened(0.28)
	var light := col.lightened(0.25)
	var tyre := Color(0.09, 0.09, 0.1)
	# shadow
	ci.draw_set_transform_matrix(_base * Transform2D(0.0, shadow_dir))
	_rr(ci, Rect2(r, -h, L, W), 0.7, Color(0, 0, 0, 0.28))
	ci.draw_set_transform_matrix(_base)
	match id:
		"dart":
			for w in [[1.25, -0.88, steer], [1.25, 0.88, steer], [-1.3, -0.9, 0.0], [-1.3, 0.9, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2])
			_rr(ci, Rect2(r, -h + 0.08, L, W - 0.16), 0.65, col)
			ci.draw_rect(Rect2(r + 0.4, h - 0.42, L - 0.8, 0.3), Color(0, 0, 0, 0.16))
			ci.draw_rect(Rect2(r + 0.4, -h + 0.12, L - 0.8, 0.26), Color(1, 1, 1, 0.18))
			ci.draw_rect(Rect2(r + 0.2, -0.16, L - 0.4, 0.32), Color(1, 1, 1, 0.85))
			_glass(ci, [Vector2(0.75, -0.66), Vector2(0.75, 0.66), Vector2(-0.55, 0.6), Vector2(-0.55, -0.6)])
			_lights(ci, f, r, 0.78, braking)
		"wedge":
			for w in [[1.2, -0.86, steer], [1.2, 0.86, steer], [-1.3, -0.92, 0.0], [-1.3, 0.92, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2])
			_poly(ci, [Vector2(f, -0.35), Vector2(f, 0.35), Vector2(0.9, h - 0.04), Vector2(r, h - 0.04), Vector2(r, -h + 0.04), Vector2(0.9, -h + 0.04)], col)
			_poly(ci, [Vector2(f, -0.35), Vector2(f, 0.35), Vector2(0.9, 0.5), Vector2(0.9, -0.5)], light)
			_glass(ci, [Vector2(0.55, -0.62), Vector2(0.55, 0.62), Vector2(-0.6, 0.7), Vector2(-0.6, -0.7)])
			ci.draw_rect(Rect2(r + 0.1, -h + 0.04, 0.5, W - 0.08), dark)  # engine deck
			for k in 3:
				ci.draw_rect(Rect2(r + 0.75 + k * 0.22, -0.55, 0.1, 1.1), Color(0, 0, 0, 0.3))
			ci.draw_rect(Rect2(f - 0.3, -0.33, 0.12, 0.66), Color("#fff6d0"))
			var tl := Color("#ff2a2a") if braking else Color("#7a1d1d")
			ci.draw_rect(Rect2(r + 0.02, -h + 0.1, 0.12, W - 0.2), tl)
		"formula":
			# exposed wheels, slim body, wings
			for w in [[1.35, -0.78, steer], [1.35, 0.78, steer], [-1.35, -0.8, 0.0], [-1.35, 0.8, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.8, 0.42 if w[0] < 0 else 0.34, tyre)
			ci.draw_rect(Rect2(f - 0.35, -h + 0.05, 0.3, W - 0.1), col)  # front wing
			ci.draw_rect(Rect2(f - 0.35, -h + 0.05, 0.3, 0.12), Color.WHITE)
			ci.draw_rect(Rect2(f - 0.35, h - 0.17, 0.3, 0.12), Color.WHITE)
			_poly(ci, [Vector2(f - 0.1, -0.12), Vector2(f - 0.1, 0.12), Vector2(0.4, 0.34), Vector2(-0.4, 0.62), Vector2(-1.7, 0.45), Vector2(-1.7, -0.45), Vector2(-0.4, -0.62), Vector2(0.4, -0.34)], col)
			ci.draw_rect(Rect2(-0.9, -0.62, 0.9, 0.12), dark)
			ci.draw_rect(Rect2(-0.9, 0.5, 0.9, 0.12), dark)
			ci.draw_circle(Vector2(-0.15, 0), 0.3, Color("#1e2733"))  # cockpit
			ci.draw_circle(Vector2(-0.12, 0), 0.17, Color.WHITE)  # helmet
			ci.draw_rect(Rect2(r + 0.02, -h + 0.18, 0.42, W - 0.36), dark)  # rear wing
			ci.draw_rect(Rect2(r + 0.02, -0.1, 0.12, 0.2), Color("#ff2a2a") if braking else Color("#7a1d1d"))
			ci.draw_line(Vector2(f - 0.4, 0), Vector2(-1.5, 0), Color(1, 1, 1, 0.8), 0.14)
		"bubble":
			for w in [[0.95, -0.82, steer], [0.95, 0.82, steer], [-1.0, -0.82, 0.0], [-1.0, 0.82, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.62, 0.32)
			_rr(ci, Rect2(r + 0.5, -h + 0.04, L - 1.0, W - 0.08), 0.9, col)
			ci.draw_circle(Vector2(-0.1, 0), 0.72, light)  # domed roof
			ci.draw_circle(Vector2(-0.1, 0), 0.55, col)
			_glass(ci, [Vector2(0.7, -0.6), Vector2(0.7, 0.6), Vector2(0.3, 0.7), Vector2(0.3, -0.7)])
			ci.draw_circle(Vector2(f - 0.62, -0.58), 0.17, Color("#fff6d0"))
			ci.draw_circle(Vector2(f - 0.62, 0.58), 0.17, Color("#fff6d0"))
			var bt := Color("#ff2a2a") if braking else Color("#7a1d1d")
			ci.draw_circle(Vector2(r + 0.6, -0.6), 0.14, bt)
			ci.draw_circle(Vector2(r + 0.6, 0.6), 0.14, bt)
		"muscle":
			for w in [[1.3, -0.9, steer], [1.3, 0.9, steer], [-1.35, -0.94, 0.0], [-1.35, 0.94, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.8, 0.4)
			_rr(ci, Rect2(r, -h + 0.04, L, W - 0.08), 0.35, col)
			for y in [-0.42, 0.18]:
				ci.draw_rect(Rect2(r + 0.05, y, L - 0.1, 0.24), Color(1, 1, 1, 0.9))
			ci.draw_rect(Rect2(1.0, -0.3, 0.6, 0.6), dark)  # bonnet scoop
			_glass(ci, [Vector2(0.15, -0.72), Vector2(0.15, 0.72), Vector2(-0.95, 0.66), Vector2(-0.95, -0.66)])
			ci.draw_rect(Rect2(r + 0.05, -h + 0.08, 0.28, W - 0.16), dark)  # spoiler
			_lights(ci, f, r, 0.82, braking)
		"rally":
			for w in [[1.2, -0.9, steer], [1.2, 0.9, steer], [-1.25, -0.9, 0.0], [-1.25, 0.9, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.78, 0.38)
			_rr(ci, Rect2(r + 0.1, -h + 0.06, L - 0.2, W - 0.12), 0.25, col)
			ci.draw_rect(Rect2(-0.95, -0.72, 1.6, 1.44), light)  # roof
			ci.draw_rect(Rect2(-0.55, -0.22, 0.4, 0.44), Color(0, 0, 0, 0.45))  # roof vent
			ci.draw_rect(Rect2(r + 0.1, -0.06, L - 0.2, 0.12), Color.WHITE)
			_glass(ci, [Vector2(1.0, -0.72), Vector2(1.0, 0.72), Vector2(0.65, 0.72), Vector2(0.65, -0.72)])
			ci.draw_rect(Rect2(f - 0.16, -0.75, 0.22, 1.5), Color(0.1, 0.1, 0.1))  # light pod
			for y in [-0.52, -0.17, 0.17, 0.52]:
				ci.draw_circle(Vector2(f - 0.05, y), 0.14, Color("#fff6d0"))
			var rt := Color("#ff2a2a") if braking else Color("#7a1d1d")
			ci.draw_rect(Rect2(r + 0.12, -0.8, 0.14, 0.34), rt)
			ci.draw_rect(Rect2(r + 0.12, 0.46, 0.14, 0.34), rt)
			ci.draw_rect(Rect2(-1.6, -h - 0.02, 0.16, 0.18), Color(0.1, 0.1, 0.1))  # mud flaps
			ci.draw_rect(Rect2(-1.6, h - 0.16, 0.16, 0.18), Color(0.1, 0.1, 0.1))
		"proto":
			for w in [[1.3, -0.82, steer], [1.3, 0.82, steer], [-1.3, -0.84, 0.0], [-1.3, 0.84, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.78, 0.36)
			# low body with bulging wheel arches
			_poly(ci, [Vector2(f, -0.5), Vector2(f, 0.5), Vector2(1.6, h), Vector2(0.9, h), Vector2(0.5, 0.7), Vector2(-0.7, 0.7), Vector2(-1.0, h), Vector2(r, h - 0.1), Vector2(r, -h + 0.1), Vector2(-1.0, -h), Vector2(-0.7, -0.7), Vector2(0.5, -0.7), Vector2(0.9, -h), Vector2(1.6, -h)], col)
			_poly(ci, [Vector2(f, -0.5), Vector2(f, 0.5), Vector2(1.5, 0.3), Vector2(1.5, -0.3)], dark)
			_glass(ci, [Vector2(0.6, -0.42), Vector2(0.6, 0.42), Vector2(-0.3, 0.46), Vector2(-0.3, -0.46)])
			ci.draw_rect(Rect2(-1.8, -0.06, 1.5, 0.12), Color.WHITE)  # tail fin
			ci.draw_rect(Rect2(r + 0.02, -h + 0.12, 0.32, W - 0.24), dark)
			ci.draw_circle(Vector2(0.9, 0), 0.32, Color.WHITE)  # race number roundel
			ci.draw_rect(Rect2(f - 0.25, -0.44, 0.14, 0.26), Color("#fff6d0"))
			ci.draw_rect(Rect2(f - 0.25, 0.18, 0.14, 0.26), Color("#fff6d0"))
			ci.draw_rect(Rect2(r + 0.03, -0.62, 0.12, 0.3), Color("#ff2a2a") if braking else Color("#7a1d1d"))
			ci.draw_rect(Rect2(r + 0.03, 0.32, 0.12, 0.3), Color("#ff2a2a") if braking else Color("#7a1d1d"))
		"pickup":
			for w in [[1.3, -0.9, steer], [1.3, 0.9, steer], [-1.35, -0.92, 0.0], [-1.35, 0.92, 0.0]]:
				_wheel(ci, Vector2(w[0], w[1]), w[2], 0.82, 0.4)
			_rr(ci, Rect2(r, -h + 0.04, L, W - 0.08), 0.3, col)
			ci.draw_rect(Rect2(r + 0.15, -h + 0.2, 1.9, W - 0.4), dark)  # bed
			for y in [-0.45, 0.0, 0.45]:
				ci.draw_rect(Rect2(r + 0.2, y - 0.04, 1.8, 0.08), Color(0, 0, 0, 0.25))
			ci.draw_rect(Rect2(-0.3, -0.78, 1.1, 1.56), light)  # cab roof
			_glass(ci, [Vector2(1.1, -0.74), Vector2(1.1, 0.74), Vector2(0.8, 0.74), Vector2(0.8, -0.74)])
			ci.draw_rect(Rect2(f - 0.12, -0.6, 0.12, 1.2), Color(0.75, 0.77, 0.8))  # grille bar
			_lights(ci, f, r, 0.84, braking)


## A car drawn in a menu: nose up, `px` pixels per metre, centred on `at`.
static func draw_preview(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color, steer := 0.0) -> void:
	_base = Transform2D(-PI / 2.0, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, steer, false, Vector2(-0.5, 0.4))  # shadow down-right on screen
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)
