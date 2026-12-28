class_name Rules
extends RefCounted
## Every rule and number of the game, without any drawing (tests/rules_test.gd).
##
## A squishy (spec) is a combination of options:
##   { type: "pot" | "dum" | "mini", fill: { base, color, glitter, beads },
##     skin: { color, clear }, strass: [directions], wax }      (skin, strass, wax: dumplings only)
## An order has the same shape with strass true or false, and fill.color null when the customer
## leaves it to you.

const COLORS := {
	"rose": {"name": "Rose", "hex": "ff7fb6"}, "jaune": {"name": "Jaune", "hex": "ffd23e"},
	"bleu": {"name": "Bleu", "hex": "4fa8ff"}, "menthe": {"name": "Menthe", "hex": "4fdcae"},
	"lilas": {"name": "Lilas", "hex": "b48cff"}, "rouge": {"name": "Rouge", "hex": "f2414f"},
	"orange": {"name": "Orange", "hex": "ff9340"},
}
const BASES := {"glossy": "Brillant", "clear": "Transparent", "butter": "Butter"}
const TYPES := {"pot": "Slime en pot", "dum": "Dumpling", "mini": "Mini dumpling"}
const STRASS_MIN := 5

## Every option of this version, in the order the inventory shows them.
## rush: the rush that gives it (0: from the start).
const OPTIONS: Array[Dictionary] = [
	{"id": "pot", "group": "Formes", "name": "Pot", "rush": 0},
	{"id": "dum", "group": "Formes", "name": "Dumpling", "rush": 5, "tip": "Le slime devient une garniture : étale la peau, garnis, plisse."},
	{"id": "mini", "group": "Formes", "name": "Mini dumpling", "rush": 6, "tip": "Un petit dumpling tout rond, avec moins de plis."},
	{"id": "glossy", "group": "Textures", "name": "Brillant", "rush": 0},
	{"id": "clear", "group": "Textures", "name": "Transparent", "rush": 1, "tip": "Une nouvelle base : on voit au travers."},
	{"id": "butter", "group": "Textures", "name": "Butter", "rush": 4, "tip": "Une base à l'argile souple, douce et mate."},
	{"id": "glitter", "group": "Ajouts", "name": "Paillettes", "rush": 2, "tip": "À saupoudrer dans n'importe quel slime."},
	{"id": "beads", "group": "Ajouts", "name": "Billes crunchy", "rush": 3, "tip": "Elles craquent sous les doigts."},
	{"id": "skinclear", "group": "Peau et déco", "name": "Peau translucide", "rush": 7, "tip": "Elle laisse voir la garniture."},
	{"id": "strass", "group": "Peau et déco", "name": "Strass", "rush": 8, "tip": "À poser un par un, au moins cinq."},
	{"id": "wax", "group": "Peau et déco", "name": "Croûte de cire", "rush": 9, "tip": "Elle craque la première fois qu'on presse."},
	{"id": "rose", "group": "Couleurs", "name": "Rose", "rush": 0},
	{"id": "jaune", "group": "Couleurs", "name": "Jaune", "rush": 0},
	{"id": "bleu", "group": "Couleurs", "name": "Bleu", "rush": 0},
	{"id": "menthe", "group": "Couleurs", "name": "Menthe", "rush": 5},
	{"id": "lilas", "group": "Couleurs", "name": "Lilas", "rush": 5},
	{"id": "rouge", "group": "Couleurs", "name": "Rouge", "rush": 10},
	{"id": "orange", "group": "Couleurs", "name": "Orange", "rush": 10},
]
const GROUPS := ["Formes", "Textures", "Ajouts", "Couleurs", "Peau et déco"]

## max: how many options an order can combine beside its colour. rich: how often it uses each open one.
## Finishing rush n gives the options marked rush: n.
const RUSHES: Array[Dictionary] = [
	{"orders": 3, "time": 150.0, "max": 0, "rich": 0.0}, {"orders": 3, "time": 135.0, "max": 1, "rich": .3},
	{"orders": 4, "time": 180.0, "max": 2, "rich": .4}, {"orders": 4, "time": 170.0, "max": 2, "rich": .45},
	{"orders": 6, "time": 240.0, "max": 3, "rich": .55}, {"orders": 3, "time": 210.0, "max": 2, "rich": .3},
	{"orders": 4, "time": 270.0, "max": 3, "rich": .35}, {"orders": 4, "time": 270.0, "max": 4, "rich": .45},
	{"orders": 5, "time": 330.0, "max": 5, "rich": .5}, {"orders": 6, "time": 380.0, "max": 6, "rich": .6},
]
const CHAPTERS := [["Slime", 0], ["Dumplings", 5]]
const LATER := ["Boules", "Mousse lente", "Mochis et tabas", "Chefs-d'œuvre"]

## Care: the amount of filling aimed at, and how far from it is still perfect.
const FILL := .7
const FILL_GOOD := .09
const PERFECT := .97


static func new_save() -> Dictionary:
	return {"v": 1, "rush": 0, "stars": [], "is_new": [], "shelf": [], "mute": false}


static func option(id: String) -> Dictionary:
	for o in OPTIONS:
		if o.id == id:
			return o
	return {}


static func is_open(id: String, rush: int) -> bool:
	return option(id).rush <= rush


static func open_colors(rush: int) -> Array:
	return COLORS.keys().filter(func(c): return is_open(c, rush))


## What finishing rush n gives, n counted from 1.
static func won_by(n: int) -> Array:
	return OPTIONS.filter(func(o): return o.rush == n) if n > 0 else []


## The workshops open after `rush` rushes, or all of them: {id: true}.
static func open_shops(rush: int, all := false) -> Dictionary:
	var out := {}
	for s in Factory.SHOPS:
		if s.needs != null and (s.needs == "" or all or is_open(s.needs, rush)):
			out[s.id] = true
	return out


## What the closed workshops say: the rush that opens them.
static func shop_labels() -> Dictionary:
	var out := {}
	for s in Factory.SHOPS:
		if s.needs:
			out[s.id] = "Rush %d" % option(s.needs).rush
	return out


static func color(id: String) -> Color:
	return Color(COLORS[id].hex)


static func strass_count(s) -> int:
	if s is Array:
		return s.size()
	return STRASS_MIN if s is bool and s else int(s) if s != null else 0


## How many options a squishy combines, its colours left out.
static func extras(o: Dictionary) -> int:
	var n := int(o.fill.base != "glossy") + int(o.fill.glitter) + int(o.fill.beads) + int(o.type != "pot")
	if o.type != "pot":
		n += int(o.skin.clear) + int(strass_count(o.strass) > 0) + int(o.wax)
	return n


static func _dumpling(o: Dictionary, t: String) -> void:
	o.type = "dum" if t == "pot" else t
	if not o.has("skin"):
		o.skin = {"color": null, "clear": false}
		o.strass = false
		o.wax = false


static func _use(o: Dictionary, id: String) -> void:
	match id:
		"clear", "butter": o.fill.base = id
		"glitter", "beads": o.fill[id] = true
		"dum", "mini": _dumpling(o, id)
		"skinclear":
			_dumpling(o, o.type)
			o.skin.clear = true
		"strass", "wax":
			_dumpling(o, o.type)
			o[id] = true


static func _pick(a: Array, rng: RandomNumberGenerator):
	return a[rng.randi_range(0, a.size() - 1)]


static func make_order(n: int, rng: RandomNumberGenerator, must := "") -> Dictionary:
	var r := RUSHES[n]
	var cols := open_colors(n)
	var o := {"type": "pot", "fill": {"base": "glossy", "color": _pick(cols, rng), "glitter": false, "beads": false}}
	_use(o, must)
	# From the dumpling on, most orders are dumplings.
	if is_open("dum", n) and o.type == "pot" and rng.randf() < .7 and extras(o) < r.max:
		_use(o, "mini" if is_open("mini", n) and rng.randf() < .35 else "dum")
	var ids := ["clear", "butter", "glitter", "beads"]
	if o.type != "pot":
		ids += ["skinclear", "strass", "wax"]
	ids = ids.filter(func(i): return is_open(i, n))
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = ids[i]
		ids[i] = ids[j]
		ids[j] = t
	for id in ids:
		if id != must and not (BASES.has(id) and o.fill.base != "glossy") and extras(o) < r.max and rng.randf() < r.rich:
			_use(o, id)
	if o.type != "pot" and not o.skin.clear:
		o.skin.color = _pick(cols, rng)
		if n < 7:
			o.fill.color = null   # hidden under the skin: customers only start to care in the later rushes
	return o


static func make_orders(n: int, rng: RandomNumberGenerator) -> Array:
	var news := won_by(n).filter(func(o): return o.group != "Couleurs").map(func(o): return o.id)
	var out := []
	for i in int(RUSHES[n].orders):
		var o := {}
		for k in 12:
			# The rush starts with what was just won, and it comes back in about half of the orders.
			o = make_order(n, rng, _pick(news, rng) if news and i % 2 == 0 else "")
			if out.is_empty() or JSON.stringify(o) != JSON.stringify(out[-1]):
				break
		out.append(o)
	return out


## The order once made, for pictures.
static func spec_of(o: Dictionary) -> Dictionary:
	var s := o.duplicate(true)
	if s.fill.color == null:
		s.fill.color = "rose"
	if s.type != "pot":
		s.strass = 7 if o.strass else 0
	return s


static func _low(id: String) -> String:
	return COLORS[id].name.to_lower()


## The options of an order in words, for the order card.
static func words(o: Dictionary) -> Array:
	var w := []
	if o.type != "pot":
		w.append("peau translucide" if o.skin.clear else "peau " + _low(o.skin.color))
	w.append("slime " + BASES[o.fill.base].to_lower() + (" " + _low(o.fill.color) if o.fill.color != null else ""))
	if o.fill.glitter:
		w.append("paillettes")
	if o.fill.beads:
		w.append("billes")
	if o.type != "pot" and o.strass:
		w.append("strass")
	if o.type != "pot" and o.wax:
		w.append("croûte de cire")
	return w


## What is wrong with this squishy for this order: one short sentence each, empty when it is right.
static func faults(spec: Dictionary, order: Dictionary) -> Array:
	var f: Dictionary = spec.fill
	var g: Dictionary = order.fill
	var out := []
	if spec.type != order.type:
		return ["Il faut : %s." % TYPES[order.type].to_lower()]
	if f.base != g.base:
		out.append("Il faut du slime %s." % BASES[g.base].to_lower())
	if g.color != null and f.color != g.color:
		out.append("Il faut du slime %s." % _low(g.color))
	if f.glitter != g.glitter:
		out.append("Il manque les paillettes." if g.glitter else "Il y a des paillettes en trop.")
	if f.beads != g.beads:
		out.append("Il manque les billes." if g.beads else "Il y a des billes en trop.")
	if order.type == "pot":
		return out
	if spec.skin.clear != order.skin.clear:
		out.append("Il faut une peau translucide." if order.skin.clear else "Il faut une peau colorée.")
	elif not order.skin.clear and spec.skin.color != order.skin.color:
		out.append("Il faut une peau %s." % _low(order.skin.color))
	var n := strass_count(spec.strass)
	if order.strass and n < STRASS_MIN:
		out.append("Il faut au moins %d strass." % STRASS_MIN)
	if not order.strass and n > 0:
		out.append("Il y a des strass en trop.")
	if spec.wax != order.wax:
		out.append("Il manque la croûte de cire." if order.wax else "Il y a de la cire en trop.")
	return out


static func matches(spec: Dictionary, order: Dictionary) -> bool:
	return faults(spec, order).is_empty()


## Is this slime the right filling for this order?
static func fill_fits(f: Dictionary, order: Dictionary) -> bool:
	return order.type != "pot" and matches({"type": order.type, "fill": f, "skin": order.skin, "strass": order.strass, "wax": order.wax}, order)


static func fill_score(x: float) -> float:
	return maxf(0, 1 - maxf(0, absf(x - FILL) - FILL_GOOD) / .3)


## Care, 0 to 1. mix: how well kneaded; fill: amount put in.
static func care(spec: Dictionary) -> float:
	var q: Dictionary = spec.get("q", {})
	var mix := minf(1, q.get("mix", 1.0))
	if spec.type == "pot":
		return .4 + .6 * mix
	return .2 + .25 * mix + .55 * fill_score(q.get("fill", FILL))


## One star for finishing, one for care, one for speed.
static func rush_stars(cares: Array, left: float, total: float) -> int:
	return 1 + int(cares.reduce(func(a, b): return a + b, 0.0) / cares.size() >= .9) + int(left / total >= .25)
