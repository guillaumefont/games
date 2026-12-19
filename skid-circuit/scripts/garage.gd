class_name Garage
extends RefCounted
## The garage: car models and paints. Each model belongs to a class (Sim.CLASS_MODELS) with its own
## feel, and has its own ratings (power, angle, control); better cars cost more credits. The chosen paint also colours the race HUD (Guillaume, 2026-12-06).
## Cars are drawn in car space, in metres: +x is the nose, the body is Sim.CAR_LENGTH x CAR_WIDTH.

## rating: power, angle and control, 1 to 10 (Guillaume, 2026-12-07: "a very open garage with
## dozens of models, rated..."; 2026-12-12 the ratings were made for drifting, see
## Sim.rating_tuning). The numbers compare across classes: each class's own feel has a rating
## (Sim.CLASS_RATING) and a car is applied as the difference from it. price: credits to buy it; 0 = a starter you own from the start ("You start
## with low rated cars and you buy the new ones, upgrade them"). secret: optional tuning merged over
## the class feel that no rating shows, an Easter egg to find (e.g. an old Formula car that keeps its
## grip on gravel, {"loose": 0.92}). retired: no longer in the game (see below).
const MODELS := [
	{"id": "dart", "name": "Dart", "blurb": "Rear-engined track coupe, huge wing", "rating": {"pow": 7, "ang": 6, "ctl": 6}, "price": 12000, "retired": true},
	{"id": "wedge", "name": "Wedge", "blurb": "Sharp V12 wedge, engine on show", "rating": {"pow": 7, "ang": 6, "ctl": 4}, "price": 9000, "retired": true},
	# retired (Guillaume, 2026-12-07: "Remove F1 class and old rally cars", "F1 cars don't skid"): kept
	# in the list so saved car numbers still point at the right cars, but never shown or raced.
	{"id": "formula", "name": "Formula", "blurb": "Open wheels, halo, front and rear wings", "rating": {"pow": 6, "ang": 2, "ctl": 7}, "price": 10000, "retired": true},
	{"id": "bubble", "name": "Roadster", "blurb": "Open 60s V8 roadster, twin stripes", "rating": {"pow": 4, "ang": 6, "ctl": 3}, "price": 2500},
	{"id": "muscle", "name": "Muscle", "blurb": "Long bonnet, twin stripes, chrome", "rating": {"pow": 5, "ang": 5, "ctl": 2}, "price": 0},
	{"id": "rally", "name": "Rally", "blurb": "Box arches, roof scoop, light pod", "rating": {"pow": 3, "ang": 6, "ctl": 5}, "price": 0, "retired": true},
	{"id": "proto", "name": "Proto", "blurb": "Endurance prototype with a shark fin", "rating": {"pow": 3, "ang": 3, "ctl": 4}, "price": 0, "retired": true},
	{"id": "pickup", "name": "Speedster", "blurb": "Open-top mid-engined hypercar", "rating": {"pow": 5, "ang": 4, "ctl": 4}, "price": 4000, "retired": true},
	# Rally cars drawn from Guillaume's photos (2026-12-07); he kept only the recent ones ("I don't
	# want to play old ones"): the 2010s car is the rally starter.
	{"id": "r10", "name": "Arches", "blurb": "Wide arches, short and nimble", "rating": {"pow": 4, "ang": 6, "ctl": 5}, "price": 2500},
	{"id": "r20", "name": "Hybrid", "blurb": "The big wing, the most of everything", "rating": {"pow": 8, "ang": 7, "ctl": 7}, "price": 14000},
	# Ice cars (Guillaume, 2026-12-15: "develop dedicated cars as well ... not yet for ice"): studded
	# tyres, four-wheel drive, raced on the ice tracks only. Frost is the ice starter.
	{"id": "frost", "name": "Frost", "blurb": "Studded hatch, roof lights, snow flaps", "rating": {"pow": 3, "ang": 6, "ctl": 4}, "price": 0},
	{"id": "fjord", "name": "Fjord", "blurb": "Four-wheel-drive saloon on long studs", "rating": {"pow": 5, "ang": 6, "ctl": 6}, "price": 6000},
	{"id": "aurora", "name": "Aurora", "blurb": "Wide ice racer, swollen arches, big wing", "rating": {"pow": 8, "ang": 8, "ctl": 7}, "price": 14000},
	# 2026-12-16 (Guillaume, worlds: two classes a world, "more cars per class with progressive
	# ratings, unlocked along the way" instead of upgrades). Original designs (tools/cars/design.py).
	# Street drift (tarmac, the serious class): front-engined rear-drive coupes and saloons.
	{"id": "notch", "name": "Notch", "blurb": "Light 80s hatch coupe, lamp lids", "rating": {"pow": 2, "ang": 4, "ctl": 6}, "price": 0},
	{"id": "box", "name": "Box", "blurb": "Square 80s saloon, a little boot lip", "rating": {"pow": 3, "ang": 5, "ctl": 6}, "price": 2500},
	{"id": "slide", "name": "Slide", "blurb": "Smooth 90s coupe, duck-tail wing", "rating": {"pow": 5, "ang": 6, "ctl": 6}, "price": 5500},
	{"id": "rotor", "name": "Rotor", "blurb": "Curvy rotary coupe, light and eager", "rating": {"pow": 6, "ang": 7, "ctl": 6}, "price": 9000},
	{"id": "kaiju", "name": "Kaiju", "blurb": "Wide-body turbo six, the tall wing", "rating": {"pow": 8, "ang": 8, "ctl": 7}, "price": 14000},
	# Muscle (tarmac, the playful class): big power, little grip
	{"id": "fastback", "name": "Fastback", "blurb": "Long 60s fastback, stripes over the roof", "rating": {"pow": 6, "ang": 6, "ctl": 3}, "price": 5500},
	{"id": "brute", "name": "Brute", "blurb": "Modern muscle on wide arches, scooped", "rating": {"pow": 7, "ang": 7, "ctl": 3}, "price": 9000},
	{"id": "outlaw", "name": "Outlaw", "blurb": "A blower through the bonnet, fat rear", "rating": {"pow": 9, "ang": 8, "ctl": 3}, "price": 14000},
	# Rally (dirt, the serious class)
	{"id": "pocket", "name": "Pocket", "blurb": "Small rally hatch, light pod, mud flaps", "rating": {"pow": 3, "ang": 5, "ctl": 5}, "price": 0},
	{"id": "ridge", "name": "Ridge", "blurb": "Rally crossover, big arches, vented bonnet", "rating": {"pow": 5, "ang": 6, "ctl": 6}, "price": 5500},
	{"id": "storm", "name": "Storm", "blurb": "Wide four-wheel-drive hatch, two scoops", "rating": {"pow": 6, "ang": 7, "ctl": 6}, "price": 9000},
	# Buggies (dirt, the playful class): slower, very slippery
	{"id": "dune", "name": "Dune", "blurb": "Classic beach buggy, spare on the nose", "rating": {"pow": 2, "ang": 7, "ctl": 2}, "price": 0},
	{"id": "scamp", "name": "Scamp", "blurb": "Kit buggy, roll hoop, spot lamps", "rating": {"pow": 3, "ang": 7, "ctl": 3}, "price": 2500},
	{"id": "rail", "name": "Rail", "blurb": "Sand rail: all frame, wheels on long arms", "rating": {"pow": 4, "ang": 8, "ctl": 4}, "price": 5500},
	{"id": "stinger", "name": "Stinger", "blurb": "Angular autocross buggy, short wing", "rating": {"pow": 5, "ang": 7, "ctl": 5}, "price": 9000},
	{"id": "talon", "name": "Talon", "blurb": "Super Buggy: low, wide, the big flat wing", "rating": {"pow": 7, "ang": 6, "ctl": 7}, "price": 14000},
	# Ice (the serious class): studded tyres
	{"id": "sleet", "name": "Sleet", "blurb": "Small studded coupe, light bar", "rating": {"pow": 4, "ang": 6, "ctl": 5}, "price": 2500},
	{"id": "taiga", "name": "Taiga", "blurb": "Long studded estate, roof box", "rating": {"pow": 6, "ang": 7, "ctl": 6}, "price": 9000},
	# Ice-racing pickups (ice, the playful class): tall, heavy, slow, wallowy
	{"id": "mule", "name": "Mule", "blurb": "Little old pickup, ribbed bed", "rating": {"pow": 2, "ang": 7, "ctl": 2}, "price": 0},
	{"id": "ranch", "name": "Ranch", "blurb": "Full-size pickup, sport bar, spare", "rating": {"pow": 3, "ang": 7, "ctl": 3}, "price": 2500},
	{"id": "hauler", "name": "Hauler", "blurb": "Crew cab, covered bed, bull bar", "rating": {"pow": 4, "ang": 8, "ctl": 3}, "price": 5500},
	{"id": "yeti", "name": "Yeti", "blurb": "Lifted, huge flares, a cage in the bed", "rating": {"pow": 5, "ang": 8, "ctl": 4}, "price": 9000},
	{"id": "mammoth", "name": "Mammoth", "blurb": "Ice-racing truck, flat deck, wing on stilts", "rating": {"pow": 7, "ang": 8, "ctl": 5}, "price": 14000},
]
const STATS := ["pow", "ang", "ctl"]
const STAT_NAMES := {"pow": "Power", "ang": "Angle", "ctl": "Control"}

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
		return car_for_class("rally" if MODELS[mi].id == "rally" else "street")
	return mi if owns(mi) else car_for_class(Sim.class_of(mi))


const STARTER := 13  # the Notch (the street starter)


## Saves from before prices keep the car they had picked.
static func _migrate() -> void:
	var c := Save.cfg()
	_migrate_worlds(c)
	if c.has_section_key("garage", "legacy"):
		return
	var had := c.has_section_key("settings", "car_model")
	Save.set_v("garage", "legacy", MODELS[clampi(int(Save.setting("car_model", 0)), 0, MODELS.size() - 1)].id if had else "")


## The worlds update (2026-12-16): upgrades scrapped and the supercar GTs retired. A save from before
## gets back every credit it spent on upgrades and on the retired cars it bought, and keeps the
## Roadster and the Arches, which were free starters then.
static func _migrate_worlds(c: ConfigFile) -> void:
	if c.has_section_key("garage", "worlds"):
		return
	Save.set_v("garage", "worlds", true)
	var old_save := c.has_section_key("settings", "car_model") or c.has_section("garage") and c.get_section_keys("garage").size() > 1
	if not old_save:
		return
	var back := 0
	var owned: Array = (Save.get_v("garage", "owned", []) as Array).duplicate()
	for m in MODELS:
		back += _spent_on_upgrades(m.id)
		if m.get("retired", false) and owned.has(m.id):
			back += int(m.price)
	for id in ["bubble", "r10"]:
		if not owned.has(id):
			owned.append(id)
	Save.set_v("garage", "owned", owned)
	Save.set_v("garage", "credits", credits() + back)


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


## A car's ratings. No upgrades since 2026-12-16 (Guillaume: scrap them, more cars per class with
## progressive ratings instead); what saves had spent on them was refunded (_migrate).
static func rating(mi: int) -> Dictionary:
	return MODELS[mi].rating.duplicate()


## Credits spent on a car's upgrades before they were scrapped (old saves; the steps cost
## UPGRADE_COST each). Racing-rating saves (acc/top/grip) counted every step too.
const UPGRADE_COST := [1000, 2000, 3000]
static func _spent_on_upgrades(id: String) -> int:
	var u: Dictionary = Save.get_v("garage", "up_" + id, {})
	var n := 0
	for k in u:
		for step in mini(int(u[k]), UPGRADE_COST.size()):
			n += UPGRADE_COST[step]
	return n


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


## Baked ambient occlusion for the 3D car (Guillaume, 2026-12-18: "bake in some ambient
## occlusion", "no shininess"): from the car's picture, how much open, light body lies round each
## point, blurred: low by the body's edges and round the glass and dark gaps, which stand proud of
## or sink into the paint. White = open sky. Made once per model.
static func ao(model: int) -> Texture2D:
	var key := "%d_ao" % model
	if not _tex.has(key):
		var img := texture(model).get_image()
		if img == null or img.is_empty():  # no renderer (headless tests)
			_tex[key] = PlaceholderTexture2D.new()
			return _tex[key]
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width() / 10
		var h := img.get_height() / 10
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
		# what is not open body: off the car, the glass, dark gaps
		var f := PackedFloat32Array()
		f.resize(w * h)
		for y in h:
			for x in w:
				var c := img.get_pixel(x, y)
				var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				f[y * w + x] = 1.0 - c.a * smoothstep(0.08, 0.3, lum)
		# thin lines and slots (vents, numbers, shut lines) don't shade: an opening (shrink the
		# closed parts, grow them back) keeps only the broad ones
		f = _ao_pass(f, w, h, 2, 0)
		f = _ao_pass(f, w, h, 2, 1)
		# then soften: what lies close shades most
		for k in 2:
			f = _ao_pass(f, w, h, 4, 2)
		var out := Image.create(w, h, false, Image.FORMAT_L8)
		for y in h:
			for x in w:
				var v := 1.0 - f[y * w + x]
				out.set_pixel(x, y, Color(v, v, v))
		_tex[key] = ImageTexture.create_from_image(out)
	return _tex[key]


## One pass over a w x h field, along x then y, `r` cells each way: 0 = min, 1 = max, 2 = mean.
static func _ao_pass(f: PackedFloat32Array, w: int, h: int, r: int, op: int) -> PackedFloat32Array:
	var g := f
	for axis in 2:
		var src := g
		g = PackedFloat32Array()
		g.resize(w * h)
		for y in h:
			for x in w:
				var acc := 0.0 if op == 2 else (INF if op == 0 else -INF)
				for d in range(-r, r + 1):
					var xx := clampi(x + d, 0, w - 1) if axis == 0 else x
					var yy := clampi(y + d, 0, h - 1) if axis == 1 else y
					var v := src[yy * w + xx]
					if op == 0:
						acc = minf(acc, v)
					elif op == 1:
						acc = maxf(acc, v)
					else:
						acc += v
				g[y * w + x] = acc / (2 * r + 1) if op == 2 else acc
	return g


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


## Gives the car drawn on `ci` the baked ambient occlusion of the 3D race cars (`k` 0 = none).
static func shade_ao(ci: CanvasItem, model: int, k := 1.0) -> void:
	var m := ci.material as ShaderMaterial
	if m:
		m.set_shader_parameter("ao_tex", ao(model))
		m.set_shader_parameter("ao_k", k)


## Draws one car, nose along +x. `shadow_dir`: the shadow's offset in car space.
## `steer` is kept for callers; the rendered wheels point straight.
## `clean`: the menu showroom's version (Guillaume, 2026-12-08: the car's "fine dark line" contour
## did not match the clean page): the sprite without hairline edges, over one soft blurred shadow.
## `lean`: metres the body sits sideways of its shadow (a tall car leaning in a turn).
static func draw_car(ci: CanvasItem, model: int, col: Color, _steer := 0.0, braking := false, shadow_dir := Vector2(0.45, 0.6), ghost := false, clean := false, lean := 0.0) -> void:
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
	ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(0.0, lean)))
	ci.draw_texture_rect(tex, r, false)
	if braking:
		for side in [-1.0, 1.0]:
			ci.draw_circle(Vector2(-2.25, 0.6 * side), 0.5, Color(1, 0.16, 0.16, 0.22))
			ci.draw_circle(Vector2(-2.1, 0.6 * side), 0.16, Color(1, 0.3, 0.3, 0.8))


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
