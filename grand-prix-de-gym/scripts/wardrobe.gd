class_name Wardrobe
extends RefCounted
## What she can wear and how it is won. Every level gives stars for its best medal (bronze 1, argent 2,
## or 3); the stars are never spent, and each item opens at a number of stars. They are counted from
## the saved scores, so nothing more is stored and old saves get theirs at once.
## Also paints the leotards (tiling textures, mapped on whatever mesh uses Gymnast.suit_mat).

const STARS := {"": 0, "bronze": 1, "argent": 2, "or": 3}

## kind "outfit" or "hair" (also the key in the save). `need`: stars. Opening a level takes at least
## silver (Rules.target), so the whole game played once gives 72 stars: keep every `need` below that.
## scale: pattern repeats per metre. own: the pattern has its own colours (the leotard colour is ignored).
const ITEMS := [
	{"kind": "outfit", "id": "uni", "name": "Uni", "need": 0},
	{"kind": "outfit", "id": "rayures", "name": "Rayures", "need": 2, "scale": 16.0},
	{"kind": "outfit", "id": "pois", "name": "Pois", "need": 9, "scale": 13.0},
	{"kind": "outfit", "id": "etoiles", "name": "Étoiles", "need": 14, "scale": 10.0},
	{"kind": "outfit", "id": "arcenciel", "name": "Arc-en-ciel", "need": 27, "scale": 5.0, "own": true},
	{"kind": "outfit", "id": "panthere", "name": "Panthère", "need": 35, "scale": 8.0},
	{"kind": "outfit", "id": "galaxie", "name": "Galaxie", "need": 44, "scale": 5.0, "own": true},
	{"kind": "outfit", "id": "or", "name": "Or", "need": 66, "scale": 20.0, "own": true},
	{"kind": "hair", "id": "chouchou", "name": "Chouchou", "need": 0},
	{"kind": "hair", "id": "noeud", "name": "Nœud", "need": 5},
	{"kind": "hair", "id": "fleur", "name": "Fleur", "need": 20},
	{"kind": "hair", "id": "couronne", "name": "Couronne", "need": 54},
]
const TEX := 96                     ## pixels of a pattern tile

static var _tex := {}


static func items(kind: String) -> Array:
	return ITEMS.filter(func(i: Dictionary) -> bool: return i.kind == kind)


## The item, or the first of its kind when the save names one that does not exist.
static func item(kind: String, id: String) -> Dictionary:
	var all := items(kind)
	for i: Dictionary in all:
		if i.id == id:
			return i
	return all[0]


# ------------------------------------------------------------------ stars

static func level_stars(s: Dictionary, app: String, lv: int) -> int:
	var best: Array = s.best[app]
	if lv >= best.size() or best[lv] == null or float(best[lv]) <= 0.0:
		return 0
	return STARS[Rules.medal(float(best[lv]), Rules.max_d(app, lv) + 10.0)]


static func stars(s: Dictionary) -> int:
	var n := 0
	for a: Dictionary in Rules.APPS:
		for lv in Rules.levels_of(a.id).size():
			n += level_stars(s, a.id, lv)
	return n


static func is_open(s: Dictionary, it: Dictionary) -> bool:
	return stars(s) >= int(it.need)


## Items opened by going from `before` stars to `after`, cheapest first.
static func opened(before: int, after: int) -> Array:
	var out := ITEMS.filter(func(i: Dictionary) -> bool: return i.need > before and i.need <= after)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.need < b.need)
	return out


## The next item to win, {} when she has them all.
static func next_item(n: int) -> Dictionary:
	var left := opened(n, 1000)
	return {} if left.is_empty() else left[0]


static func stars_text(n: int) -> String:
	return "%d étoile%s" % [n, "s" if n > 1 else ""]


## "Encore 3 étoiles pour : Nœud"
static func goal_text(n: int, it: Dictionary) -> String:
	return "Tu as tout gagné, championne !" if it.is_empty() else "Encore %s pour : %s" % [stars_text(int(it.need) - n), it.name]


# ------------------------------------------------------------------ on the gymnast

## Dresses her from the save. Cheap when nothing changed, so it can be called every frame.
static func dress(g: Gymnast, s: Dictionary) -> void:
	var look := "%s|%s|%s" % [s.outfit, s.color, s.hair]
	if g.get_meta("look", "") == look:
		return
	g.set_meta("look", look)
	var it := item("outfit", s.outfit)
	var tex := texture(it.id, Color(s.color))
	var m := g.suit_mat
	m.albedo_texture = tex
	m.albedo_color = Color.WHITE if tex != null else Color(s.color)
	m.uv1_triplanar = tex != null
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * float(it.get("scale", 1.0))
	_hair(g, item("hair", s.hair).id)


## Hair accessories ride on the ponytail's knot (bow, flower) or on the head (crown).
static func _hair(g: Gymnast, id: String) -> void:
	for p: Node3D in [g.pony, g.neck]:
		var old := p.get_node_or_null("Accessory")
		if old != null:
			p.remove_child(old)
			old.free()
	if id == "chouchou":
		return
	var n := Node3D.new()
	n.name = "Accessory"
	match id:
		"noeud":
			g.pony.add_child(n)
			n.position = Vector3(-0.012, 0.014, 0)
			var pink := Gymnast.mat("#ff4f9a", 0.4)
			for side: float in [-1.0, 1.0]:
				# a loop and a hanging tail on each side of the knot
				var loop := Gymnast.put(Gymnast.cyl(0.03, 0.007, 0.055, 12), pink, n, Vector3(0, 0.006, side * 0.033))
				loop.rotation.x = side * PI / 2.0
				loop.scale = Vector3(0.45, 1, 1)
				var tail := Gymnast.put(Gymnast.cyl(0.006, 0.013, 0.06, 8), pink, n, Vector3(-0.006, -0.028, side * 0.02))
				tail.rotation.x = -side * 0.45
				tail.scale = Vector3(0.4, 1, 1)
			Gymnast.put(Gymnast.sphere(0.012, 10), pink, n)
		"fleur":
			g.neck.add_child(n)
			n.position = Vector3(0.0, 0.15, 0.05)
			n.rotation = Vector3(-0.45, 0.35, 0)
			var petal := Gymnast.mat("#ffffff", 0.5)
			for i in 5:
				var a := i * TAU / 5.0
				Gymnast.put(Gymnast.sphere(0.0135, 10), petal, n, Vector3(cos(a), sin(a), 0) * 0.017).scale = Vector3(1, 1, 0.45)
			Gymnast.put(Gymnast.sphere(0.01, 10), Gymnast.mat("#ffb81c", 0.5), n, Vector3(0, 0, 0.005))
		"couronne":
			g.neck.add_child(n)
			n.position = Vector3(0.006, 0.168, 0)
			n.rotation.z = -0.12
			var gold := Gymnast.mat("#ffc928", 0.3, 0.3)
			var band := TorusMesh.new()
			band.inner_radius = 0.036
			band.outer_radius = 0.045
			Gymnast.put(band, gold, n)
			for i in 8:
				var a := i * TAU / 8.0
				var at := Vector3(cos(a) * 0.041, 0.016, sin(a) * 0.041)
				Gymnast.put(Gymnast.cyl(0.0, 0.01, 0.032, 6), gold, n, at)
				Gymnast.put(Gymnast.sphere(0.0055, 8), Gymnast.mat("#ff4f9a", 0.2), n, at + Vector3(0, 0.017, 0))


# ------------------------------------------------------------------ leotard patterns

## A tiling picture of the leotard's cloth, null for the plain one.
static func texture(id: String, c: Color) -> Texture2D:
	if id == "uni":
		return null
	var key: String = id if item("outfit", id).get("own", false) else id + c.to_html()
	if not _tex.has(key):
		var img := Image.create_empty(TEX, TEX, false, Image.FORMAT_RGB8)
		for y in TEX:
			for x in TEX:
				img.set_pixel(x, y, _cloth(id, c, Vector2(x + 0.5, y + 0.5) / TEX))
		img.generate_mipmaps()
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


## Distance on a tile whose opposite sides touch.
static func _wrap(a: Vector2, b: Vector2) -> Vector2:
	var d := a - b
	return d - d.round()


## Colour of the cloth at p (0..1 on both axes, tiling).
static func _cloth(id: String, c: Color, p: Vector2) -> Color:
	var light := c.lerp(Color.WHITE, 0.88)
	match id:
		"rayures":
			return light if p.y < 0.4 else c
		"pois":
			var d := minf(_wrap(p, Vector2(0.25, 0.25)).length(), _wrap(p, Vector2(0.75, 0.75)).length())
			return light if d < 0.17 else c
		"etoiles":
			for o: Vector2 in [Vector2(0.25, 0.25), Vector2(0.75, 0.75)]:
				if Geometry2D.is_point_in_polygon(_wrap(p, o), star_points(Vector2.ZERO, 0.24)):
					return Color("#fff3b8")
			return c
		"arcenciel":
			return Color.from_hsv(floorf(p.y * 7.0) / 7.0, 0.72, 1.0)
		"panthere":
			# dark broken rings with a deeper heart, scattered
			var out := c.lerp(Color.WHITE, 0.25)
			for i in 9:
				var o := Vector2(fposmod(i * 0.618 + 0.1, 1.0), (i + 0.5) / 9.0)
				var v := _wrap(p, o)
				var r := v.length() * (1.0 + 0.18 * sin(v.angle() * 3.0 + i))
				if r < 0.075:
					out = c.darkened(0.25)
				elif r < 0.125 and sin(v.angle() * 2.0 + i * 1.7) > -0.75:
					out = Color("#2a1630")
			return out
		"galaxie":
			var q := p * TAU
			var k := 0.5 + 0.25 * sin(q.x + 1.5 * sin(q.y)) + 0.25 * sin(2.0 * q.y + cos(q.x))
			var out := Color("#1a1250").lerp(Color("#8a2fc9"), k)
			for i in 22:
				var o := Vector2(fposmod(i * 0.618, 1.0), fposmod(i * 0.381 + 0.07 * (i % 5), 1.0))
				if _wrap(p, o).length() < (0.026 if i % 4 == 0 else 0.014):
					return Color.WHITE
			return out
		"or":
			# round sequins catching the light differently
			var cell := (p * 4.0).floor()
			var v := p * 4.0 - cell - Vector2(0.5, 0.5)
			var shine := fposmod(sin(cell.x * 12.9 + cell.y * 78.2) * 43.7, 1.0)
			return Color("#f5b301").lerp(Color("#fff0a0"), shine) if v.length() < 0.46 else Color("#c98a00")
	return c


# ------------------------------------------------------------------ drawing

static func star_points(at: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		out.append(at + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (r if i % 2 == 0 else r * 0.48))
	return out


static func draw_star(ci: CanvasItem, at: Vector2, r: float, on := true) -> void:
	ci.draw_colored_polygon(star_points(at, r), Color("#d99a00") if on else Color("#b9c3dc"))
	ci.draw_colored_polygon(star_points(at, r * 0.72), Color("#ffd23f") if on else Color("#e3e9f6"))


## Stars in a row (the three stars of a level, or one next to a number).
class StarRow extends Control:
	var count := 1
	var lit := 1

	func _init(c := 1, l := 1, h := 40.0) -> void:
		count = c
		lit = l
		custom_minimum_size = Vector2(h * 1.15 * c, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := custom_minimum_size.y
		var x0 := (size.x - custom_minimum_size.x) / 2.0
		for i in count:
			Wardrobe.draw_star(self, Vector2(x0 + h * 1.15 * (i + 0.5), size.y / 2.0 + h * 0.03), h * 0.5, i < lit)
