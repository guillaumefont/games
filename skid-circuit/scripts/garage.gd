class_name Garage
extends RefCounted
## The garage: car models and paints. Each model belongs to a class (Sim.CLASS_MODELS) with its own
## feel, and has its own ratings (acceleration, top speed, grip) that you can upgrade with credits. The chosen paint also colours the race HUD (Guillaume, 2026-12-06).
## Cars are drawn in car space, in metres: +x is the nose, the body is Sim.CAR_LENGTH x CAR_WIDTH.

## rating: acceleration, top speed and grip, 1 to 10 (Guillaume, 2026-12-07: "a very open garage with
## dozens of models, rated acceleration, top speed, grip"). 3 is the feel the game was tuned on (and
## what rivals drive); each point above it is a little more, applied over the car's class feel
## (Sim.rating_tuning). price: credits to buy it; 0 = a starter you own from the start ("You start
## with low rated cars and you buy the new ones, upgrade them"). secret: optional tuning merged over
## the class feel that no rating shows, an Easter egg to find (e.g. an old Formula car that keeps its
## grip on gravel, {"loose": 0.92}).
const MODELS := [
	{"id": "dart", "name": "Dart", "blurb": "Rear-engined track coupe, huge wing", "rating": {"acc": 6, "top": 6, "grip": 7}, "price": 12000},
	{"id": "wedge", "name": "Wedge", "blurb": "Sharp V12 wedge, engine on show", "rating": {"acc": 6, "top": 7, "grip": 5}, "price": 9000},
	{"id": "formula", "name": "Formula", "blurb": "Open wheels, halo, front and rear wings", "rating": {"acc": 6, "top": 6, "grip": 6}, "price": 10000},
	{"id": "bubble", "name": "Roadster", "blurb": "Open 60s V8 roadster, twin stripes", "rating": {"acc": 3, "top": 3, "grip": 3}, "price": 0},
	{"id": "muscle", "name": "Muscle", "blurb": "Long bonnet, twin stripes, chrome", "rating": {"acc": 3, "top": 3, "grip": 3}, "price": 0},
	{"id": "rally", "name": "Rally", "blurb": "Box arches, roof scoop, light pod", "rating": {"acc": 3, "top": 3, "grip": 3}, "price": 0},
	{"id": "proto", "name": "Proto", "blurb": "Endurance prototype with a shark fin", "rating": {"acc": 3, "top": 3, "grip": 3}, "price": 0},
	{"id": "pickup", "name": "Speedster", "blurb": "Open-top mid-engined hypercar", "rating": {"acc": 5, "top": 5, "grip": 4}, "price": 4000},
	# Formula cars from six eras, drawn from Guillaume's photos (2026-12-07: "two Formula Ones from
	# different eras because they're supposed to race each other"). Hidden strengths are Easter eggs.
	{"id": "f60", "name": "Cigar", "blurb": "1960s: skinny tyres, no wings", "rating": {"acc": 3, "top": 3, "grip": 3}, "price": 0,
		"secret": {"loose": 0.95, "grass_mu": 0.72, "grass_top": 24.0}},
	{"id": "f69", "name": "Stilts", "blurb": "1969: a wing on stilts", "rating": {"acc": 4, "top": 4, "grip": 4}, "price": 3000,
		"secret": {"grass_mu": 0.62, "grass_top": 21.0}},
	{"id": "f86", "name": "Turbo", "blurb": "1986: huge power, wide sidepods", "rating": {"acc": 7, "top": 7, "grip": 4}, "price": 8000},
	{"id": "f02", "name": "Screamer", "blurb": "2002: a V10 at full song", "rating": {"acc": 6, "top": 8, "grip": 6}, "price": 14000},
	{"id": "f20", "name": "Halo", "blurb": "2019: wide wings, the halo", "rating": {"acc": 6, "top": 7, "grip": 7}, "price": 16000},
	{"id": "f24", "name": "Groundforce", "blurb": "2024: sucked to the road", "rating": {"acc": 7, "top": 7, "grip": 8}, "price": 20000},
	# Rally cars from five eras, drawn from Guillaume's photos (2026-12-07).
	{"id": "r80", "name": "Brute", "blurb": "1980s: four-wheel drive, all the power", "rating": {"acc": 8, "top": 6, "grip": 3}, "price": 9000},
	{"id": "r90", "name": "Scoop", "blurb": "1990s: rally sedan, bonnet scoop", "rating": {"acc": 6, "top": 6, "grip": 6}, "price": 7000},
	{"id": "r00", "name": "Hatch", "blurb": "2000s: short hatch, roof wing", "rating": {"acc": 6, "top": 6, "grip": 7}, "price": 11000},
	{"id": "r10", "name": "Arches", "blurb": "2010s: wide arches, all grip", "rating": {"acc": 7, "top": 6, "grip": 8}, "price": 15000},
	{"id": "r20", "name": "Hybrid", "blurb": "2020: the big wing, the most of everything", "rating": {"acc": 8, "top": 7, "grip": 8}, "price": 20000},
]
const STATS := ["acc", "top", "grip"]
const STAT_NAMES := {"acc": "Acceleration", "top": "Top speed", "grip": "Grip"}
const MAX_UPGRADES := 3   # per rating, per car
const UPGRADE_COST := [1000, 2000, 3000]  # the 1st, 2nd and 3rd step of a rating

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


## Your car: the one you picked, if it's yours (a fresh save starts in the Roadster).
static func model_index() -> int:
	_migrate()
	var mi := clampi(int(Save.setting("car_model", STARTER)), 0, MODELS.size() - 1)
	return mi if owns(mi) else car_for_class(Sim.class_of(mi))


const STARTER := 3  # the Roadster


## Saves from before prices keep the car they had picked.
static func _migrate() -> void:
	var c := Save.cfg()
	if c.has_section_key("garage", "legacy"):
		return
	var had := c.has_section_key("settings", "car_model")
	Save.set_v("garage", "legacy", MODELS[clampi(int(Save.setting("car_model", 0)), 0, MODELS.size() - 1)].id if had else "")


## Credits earned and spent in the garage.
static func credits() -> int:
	return int(Save.get_v("garage", "credits", 0))


static func add_credits(n: int) -> void:
	Save.set_v("garage", "credits", maxi(0, credits() + n))


## Starters are always yours; so is the car picked before the garage had prices.
static func owns(mi: int) -> bool:
	if MODELS[mi].price == 0:
		return true
	return (Save.get_v("garage", "owned", []) as Array).has(MODELS[mi].id) or (Save.get_v("garage", "legacy", "") == MODELS[mi].id)


## Buys a car if you have the credits. Returns true if it is now yours.
static func buy(mi: int) -> bool:
	if owns(mi):
		return true
	if credits() < MODELS[mi].price:
		return false
	add_credits(-MODELS[mi].price)
	var o: Array = (Save.get_v("garage", "owned", []) as Array).duplicate()
	o.append(MODELS[mi].id)
	Save.set_v("garage", "owned", o)
	return true


## Upgrade steps bought on one rating of a car (0 to MAX_UPGRADES).
static func upgrades(mi: int, stat: String) -> int:
	return int((Save.get_v("garage", "up_" + MODELS[mi].id, {}) as Dictionary).get(stat, 0))


## Credits for the next step of a rating, or -1 when it is maxed.
static func upgrade_cost(mi: int, stat: String) -> int:
	var n := upgrades(mi, stat)
	return UPGRADE_COST[n] if n < MAX_UPGRADES else -1


static func upgrade(mi: int, stat: String) -> bool:
	var cost := upgrade_cost(mi, stat)
	if not owns(mi) or cost < 0 or credits() < cost:
		return false
	add_credits(-cost)
	var u: Dictionary = (Save.get_v("garage", "up_" + MODELS[mi].id, {}) as Dictionary).duplicate()
	u[stat] = int(u.get(stat, 0)) + 1
	Save.set_v("garage", "up_" + MODELS[mi].id, u)
	return true


## A car's ratings with its upgrades.
static func rating(mi: int) -> Dictionary:
	var r: Dictionary = MODELS[mi].rating.duplicate()
	for k in STATS:
		r[k] = mini(10, int(r[k]) + upgrades(mi, k))
	return r


## The car you race in a class: the one you drove there last if still yours, else your first one in it.
static func car_for_class(cls: String) -> int:
	var last := int(Save.setting("class_car_" + cls, -1))
	if last >= 0 and last < MODELS.size() and Sim.class_of(last) == cls and owns(last):
		return last
	for mi in Sim.CLASS_MODELS[cls]:
		if owns(mi):
			return mi
	return Sim.CLASS_MODELS[cls][0]


## Every car in garage order: class by class (as in Sim.CLASS_MODELS), cheapest first in a class.
static func browse_order() -> Array:
	var out := []
	for cls in Sim.CLASS_MODELS:
		var ms: Array = (Sim.CLASS_MODELS[cls] as Array).duplicate()
		ms.sort_custom(func(a, b): return MODELS[a].price < MODELS[b].price or (MODELS[a].price == MODELS[b].price and a < b))
		out.append_array(ms)
	for i in MODELS.size():
		if not out.has(i):
			out.append(i)
	return out


## Picks a car you own as yours (and as your car in its class).
static func choose(mi: int) -> void:
	Save.set_setting("car_model", mi)
	Save.set_setting("class_car_" + Sim.class_of(mi), mi)


## Credits for a race finish (1st to 6th), more on harder levels; a cup podium pays a bonus.
const RACE_PAY := [1000, 700, 500, 300, 200, 100]
const CUP_PAY := [0, 1000, 2000, 3000]  # by trophy: none, bronze, silver, gold
const LEVEL_PAY := {"easy": 1.0, "normal": 1.5, "pro": 2.0}


static func race_pay(place: int, level: String) -> int:
	if place < 1 or place > RACE_PAY.size():
		return 0
	return int(RACE_PAY[place - 1] * LEVEL_PAY.get(level, 1.0))


static func cup_pay(trophy: int, level: String) -> int:
	return int(CUP_PAY[clampi(trophy, 0, 3)] * LEVEL_PAY.get(level, 1.0))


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
