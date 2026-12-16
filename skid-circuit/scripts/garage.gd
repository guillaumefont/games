class_name Garage
extends RefCounted
## The garage: car models and paints. Each model belongs to a class (Sim.CLASS_MODELS) with its own
## feel, and has its own ratings (power, angle, control) that you can upgrade with credits. The chosen paint also colours the race HUD (Guillaume, 2026-12-06).
## Cars are drawn in car space, in metres: +x is the nose, the body is Sim.CAR_LENGTH x CAR_WIDTH.

## rating: power, angle and control, 1 to 10 (Guillaume, 2026-12-07: "a very open garage with
## dozens of models, rated..."; 2026-12-12 the ratings were made for drifting, see
## Sim.rating_tuning). The numbers compare across classes: each class's own feel has a rating
## (Sim.CLASS_RATING) and a car is applied as the difference from it. price: credits to buy it; 0 = a starter you own from the start ("You start
## with low rated cars and you buy the new ones, upgrade them"). secret: optional tuning merged over
## the class feel that no rating shows, an Easter egg to find (e.g. an old Formula car that keeps its
## grip on gravel, {"loose": 0.92}). retired: no longer in the game (see below).
const MODELS := [
	{"id": "dart", "name": "Dart", "blurb": "Rear-engined track coupe, huge wing", "rating": {"pow": 7, "ang": 6, "ctl": 6}, "price": 12000},
	{"id": "wedge", "name": "Wedge", "blurb": "Sharp V12 wedge, engine on show", "rating": {"pow": 7, "ang": 6, "ctl": 4}, "price": 9000},
	# retired (Guillaume, 2026-12-07: "Remove F1 class and old rally cars", "F1 cars don't skid"): kept
	# in the list so saved car numbers still point at the right cars, but never shown or raced.
	{"id": "formula", "name": "Formula", "blurb": "Open wheels, halo, front and rear wings", "rating": {"pow": 6, "ang": 2, "ctl": 7}, "price": 10000, "retired": true},
	{"id": "bubble", "name": "Roadster", "blurb": "Open 60s V8 roadster, twin stripes", "rating": {"pow": 4, "ang": 6, "ctl": 2}, "price": 0},
	{"id": "muscle", "name": "Muscle", "blurb": "Long bonnet, twin stripes, chrome", "rating": {"pow": 5, "ang": 5, "ctl": 2}, "price": 0},
	{"id": "rally", "name": "Rally", "blurb": "Box arches, roof scoop, light pod", "rating": {"pow": 3, "ang": 6, "ctl": 5}, "price": 0, "retired": true},
	{"id": "proto", "name": "Proto", "blurb": "Endurance prototype with a shark fin", "rating": {"pow": 3, "ang": 3, "ctl": 4}, "price": 0},
	{"id": "pickup", "name": "Speedster", "blurb": "Open-top mid-engined hypercar", "rating": {"pow": 5, "ang": 4, "ctl": 4}, "price": 4000},
	# Rally cars drawn from Guillaume's photos (2026-12-07); he kept only the recent ones ("I don't
	# want to play old ones"): the 2010s car is the rally starter.
	{"id": "r10", "name": "Arches", "blurb": "2010s: wide arches, short and nimble", "rating": {"pow": 4, "ang": 6, "ctl": 5}, "price": 0},
	{"id": "r20", "name": "Hybrid", "blurb": "2020: the big wing, the most of everything", "rating": {"pow": 7, "ang": 7, "ctl": 6}, "price": 12000},
	# Ice cars (Guillaume, 2026-12-15: "develop dedicated cars as well ... not yet for ice"): studded
	# tyres, four-wheel drive, raced on the ice tracks only. Frost is the ice starter.
	{"id": "frost", "name": "Frost", "blurb": "Studded hatch, roof lights, snow flaps", "rating": {"pow": 3, "ang": 6, "ctl": 4}, "price": 0},
	{"id": "fjord", "name": "Fjord", "blurb": "Four-wheel-drive saloon on long studs", "rating": {"pow": 5, "ang": 6, "ctl": 6}, "price": 6000},
	{"id": "aurora", "name": "Aurora", "blurb": "Wide ice racer, swollen arches, big wing", "rating": {"pow": 7, "ang": 8, "ctl": 6}, "price": 13000},
]
const STATS := ["pow", "ang", "ctl"]
const STAT_NAMES := {"pow": "Power", "ang": "Angle", "ctl": "Control"}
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


## Your car: the one you picked, if it's yours (a fresh save starts in the Proto).
static func model_index() -> int:
	_migrate()
	var mi := clampi(int(Save.setting("car_model", STARTER)), 0, MODELS.size() - 1)
	if MODELS[mi].get("retired", false):
		return car_for_class("rally" if MODELS[mi].id == "rally" else "gt")
	return mi if owns(mi) else car_for_class(Sim.class_of(mi))


const STARTER := 6  # the Proto (the GT starter)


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
	return int(_ups(mi).get(stat, 0))


## A car's bought upgrades. Saves from the racing ratings (acceleration, top speed, grip; replaced
## 2026-12-12) keep every step: the bigger of acceleration and top speed becomes Power, the other
## Angle, grip becomes Control.
static func _ups(mi: int) -> Dictionary:
	var key: String = "up_" + MODELS[mi].id
	var u: Dictionary = Save.get_v("garage", key, {})
	if u.has("acc") or u.has("top") or u.has("grip"):
		var a := int(u.get("acc", 0))
		var t := int(u.get("top", 0))
		u = {"pow": maxi(a, t), "ang": mini(a, t), "ctl": int(u.get("grip", 0))}
		Save.set_v("garage", key, u)
	return u


## Credits for the next step of a rating, or -1 when it is maxed.
static func upgrade_cost(mi: int, stat: String) -> int:
	var n := upgrades(mi, stat)
	return UPGRADE_COST[n] if n < MAX_UPGRADES else -1


static func upgrade(mi: int, stat: String) -> bool:
	var cost := upgrade_cost(mi, stat)
	if not owns(mi) or cost < 0 or credits() < cost:
		return false
	add_credits(-cost)
	var u: Dictionary = _ups(mi).duplicate()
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
		if not out.has(i) and not MODELS[i].get("retired", false):
			out.append(i)
	return out


## Picks a car you own as yours (and as your car in its class).
static func choose(mi: int) -> void:
	Save.set_setting("car_model", mi)
	Save.set_setting("class_car_" + Sim.class_of(mi), mi)


## Credits for a drift race finish, by place (the Medium rates of the old races, which drift
## races paid). Score Attack pays by score and medals (Game._drift_results).
const RACE_PAY := [1500, 1050, 750, 450]


static func race_pay(place: int) -> int:
	if place < 1 or place > RACE_PAY.size():
		return 0
	return RACE_PAY[place - 1]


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

const SPRITE_M := Vector2(5.0, 2.5)  # metres covered by a car sprite (1200x600 px at 240 px/m)
const SHADER := preload("res://shaders/car_paint.gdshader")

## The transform the car is drawn under (identity on the track; scaled and turned in a menu).
static var _base := Transform2D.IDENTITY
static var _tex := {}


static func texture(model: int, mask := false, show := false) -> Texture2D:
	var id: String = MODELS[clampi(model, 0, MODELS.size() - 1)].id
	var key := id + ("_mask" if mask else ("_show" if show else ""))
	if not _tex.has(key):
		var path := "res://cars/%s.png" % key
		_tex[key] = load(path) if ResourceLoader.exists(path) else texture(model, mask)
	return _tex[key]


## A soft blurred shadow of the car's shape (black, the sprite's alpha blurred), padded by
## SHADOW_PAD on every side. Made once per model.
const SHADOW_PAD := 0.25  # of the sprite's size, each side
static func shadow(model: int) -> Texture2D:
	var key := "%d_shadow" % model
	if not _tex.has(key):
		var img := texture(model).get_image()
		if img == null or img.is_empty():  # no renderer (headless tests)
			_tex[key] = PlaceholderTexture2D.new()
			return _tex[key]
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width() / 8
		var h := img.get_height() / 8
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
		var pw := int(w * SHADOW_PAD)
		var ph := int(h * SHADOW_PAD)
		var out := Image.create(w + pw * 2, h + ph * 2, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				out.set_pixel(x + pw, y + ph, Color(0, 0, 0, img.get_pixel(x, y).a))
		# blur: shrink and grow back twice
		for k in 2:
			var ow := out.get_width()
			var oh := out.get_height()
			out.resize(maxi(4, ow / 3), maxi(4, oh / 3), Image.INTERPOLATE_BILINEAR)
			out.resize(ow, oh, Image.INTERPOLATE_CUBIC)
		_tex[key] = ImageTexture.create_from_image(out)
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
## `clean`: the menu showroom's version (Guillaume, 2026-12-08: the car's "fine dark line" contour
## did not match the clean page): the sprite without hairline edges, over one soft blurred shadow.
static func draw_car(ci: CanvasItem, model: int, col: Color, _steer := 0.0, braking := false, shadow_dir := Vector2(0.45, 0.6), ghost := false, clean := false) -> void:
	_paint(ci, model, Color(col, 1.0))
	var tex := texture(model, false, clean)
	var r := Rect2(-SPRITE_M / 2.0, SPRITE_M)
	if ghost:
		ci.draw_texture_rect(tex, r, false, Color(1, 1, 1, col.a))
		return
	if clean:
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, shadow_dir))
		ci.draw_texture_rect(shadow(model), r.grow_individual(SPRITE_M.x * SHADOW_PAD, SPRITE_M.y * SHADOW_PAD, SPRITE_M.x * SHADOW_PAD, SPRITE_M.y * SHADOW_PAD), false, Color(0, 0, 0, 0.42))  # black: the paint shader multiplies by it
		ci.draw_set_transform_matrix(_base)
		ci.draw_texture_rect(tex, r, false)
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


## The tilted camera's 2.5D car (World.CarSprite): its shadow on the ground, then its body's
## sides as the car's outline stacked in darker copies up to the waist, the drawing itself on top
## at the roof. `lift` gives the transform for a height in metres (the camera's perspective).
const BODY_H := 1.5
const BODY_LAYERS := 12


static func draw_car_lifted(ci: CanvasItem, model: int, col: Color, braking: bool, shadow_dir: Vector2, lift: Callable) -> void:
	_paint(ci, model, Color(col, 1.0))
	var tex := texture(model, false)
	var r := Rect2(-SPRITE_M / 2.0, SPRITE_M)
	for k in 3:
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2.ONE * (1.0 + k * 0.035), 0.0, shadow_dir * 1.2))
		ci.draw_texture_rect(tex, r, false, Color(0, 0, 0, 0.16))
	for k in BODY_LAYERS:
		var f := float(k) / BODY_LAYERS
		ci.draw_set_transform_matrix(_base * lift.call(BODY_H * f) * Transform2D(0.0, Vector2.ONE * (0.97 + 0.03 * f), 0.0, Vector2.ZERO))
		var g := 0.3 + 0.32 * f
		ci.draw_texture_rect(tex, r, false, Color(g, g, g * 1.05))
	var roof: Transform2D = lift.call(BODY_H)
	ci.draw_set_transform_matrix(_base * roof)
	ci.draw_texture_rect(tex, r, false)
	if braking:
		for side in [-1.0, 1.0]:
			ci.draw_circle(Vector2(-2.25, 0.6 * side), 0.5, Color(1, 0.16, 0.16, 0.22))
			ci.draw_circle(Vector2(-2.1, 0.6 * side), 0.16, Color(1, 0.3, 0.3, 0.8))
	ci.draw_set_transform_matrix(_base)


## A car drawn in a menu: nose up, `px` pixels per metre, centred on `at`.
static func draw_preview(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color, steer := 0.0, rot := -PI / 2.0) -> void:
	_base = Transform2D(rot, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, steer, false, Vector2(0.05, 0.22).rotated(-rot), false, true)  # shadow just below on screen
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)


## A small car in a menu tag: nose right, `px` pixels per metre, centred on `at`, no shadow.
static func draw_icon(ci: CanvasItem, at: Vector2, px: float, model: int, col: Color) -> void:
	_base = Transform2D(0.0, Vector2.ONE * px, 0.0, at)
	ci.draw_set_transform_matrix(_base)
	draw_car(ci, model, col, 0.0, false, Vector2.ZERO, true)
	_base = Transform2D.IDENTITY
	ci.draw_set_transform_matrix(_base)
