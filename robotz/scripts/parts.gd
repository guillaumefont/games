class_name Parts
## The parts of a robot, their numbers and the building rules. No node here: the workshop, the fight and
## the tests all read this file.
##
## A build is a Dictionary:
##   {"corps": "compact", "bas": "pattes", "tete": "antenne", "bras": ["petit", "petit"],
##    "armes": {"corps": "", "tete": "", "bras": ["fusil", "fusil"]}}

const BAS := {
	"pattes": {"nom": "6 pattes", "info": "Tourne d’un coup, résiste bien", "poids": 4.0, "pv": 80.0, "nombre": 6,
		"vitesse": 5.4, "accel": 40.0, "charge": 17.0, "hauteur": 0.6},
	"roues": {"nom": "4 roues", "info": "Le plus rapide, mais tourne large", "poids": 5.0, "pv": 115.0, "nombre": 4,
		"vitesse": 7.4, "accel": 11.0, "charge": 24.0, "hauteur": 1.25},
	"jambes": {"nom": "2 jambes", "info": "Lent, porte les armes lourdes", "poids": 8.0, "pv": 310.0, "nombre": 2,
		"vitesse": 4.6, "accel": 16.0, "charge": 38.0, "hauteur": 2.1},
}
const CORPS := {
	"compact": {"nom": "Compact", "info": "Solide et léger, 4 points pour les bras", "poids": 5.0, "pv": 525.0,
		"points": 4, "bas": ["pattes", "roues"], "hauteur": 1.35, "rayon": 1.35},
	"large": {"nom": "Large", "info": "Fragile et lourd, 6 points pour les bras", "poids": 9.0, "pv": 405.0,
		"points": 6, "bas": ["roues", "jambes"], "hauteur": 1.65, "rayon": 1.6},
}
const TETES := {
	"casque": {"nom": "Casque", "info": "Solide mais lourde", "poids": 2.0, "pv": 285.0, "rythme": 1.0},
	"antenne": {"nom": "Antenne", "info": "Fragile, tire 15 % plus vite", "poids": 1.0, "pv": 160.0, "rythme": 1.15},
}
const BRAS := {
	"petit": {"nom": "Petit bras", "info": "Léger, armes de force 1 à 3", "poids": 1.5, "pv": 110.0, "points": 2, "force": 3},
	"moyen": {"nom": "Bras moyen", "info": "Solide, armes de force 1 à 3", "poids": 3.0, "pv": 200.0, "points": 3, "force": 3},
	"grand": {"nom": "Grand bras", "info": "Le plus solide, toutes les armes", "poids": 5.0, "pv": 295.0, "points": 4, "force": 5},
}
## genre: "balle", "contact", "cone" or "roquette". rythme = seconds between two shots.
const ARMES := {
	"fusil": {"nom": "Fusil", "info": "Balles une par une, sans s’arrêter", "force": 1, "poids": 1.0, "genre": "balle",
		"degats": 3.6, "rythme": 0.36, "portee": 11.0, "vitesse": 26.0},
	"scie": {"nom": "Scie circulaire", "info": "Au contact, abîme tant qu’elle touche", "force": 2, "poids": 2.0, "genre": "contact",
		"degats": 10.0, "rythme": 0.1, "portee": 1.6, "vitesse": 0.0},
	"flammes": {"nom": "Lance-flammes", "info": "De près, continue de brûler", "force": 3, "poids": 3.5, "genre": "cone",
		"degats": 2.2, "rythme": 0.1, "portee": 3.6, "vitesse": 0.0, "brulure": 7.0, "duree": 2.5},
	"roquettes": {"nom": "Lance-roquettes", "info": "Explose, mais roquette lente", "force": 4, "poids": 6.0, "genre": "roquette",
		"degats": 48.0, "rythme": 1.9, "portee": 15.0, "vitesse": 9.5, "souffle": 2.0},
}


static func points_used(b: Dictionary) -> int:
	var n := 0
	for a in b.bras:
		n += int(BRAS[a].points)
	return n


## The strongest weapon a place can hold. place: "corps", "tete" or an arm type.
static func max_force(place: String) -> int:
	if place == "corps":
		return 5
	if place == "tete":
		return 2
	return int(BRAS[place].force)


static func weapon_fits(weapon: String, place: String) -> bool:
	return weapon == "" or int(ARMES[weapon].force) <= max_force(place)


static func weapons_of(b: Dictionary) -> Array:
	var out := []
	for w in [b.armes.corps, b.armes.tete] + b.armes.bras:
		if w != "":
			out.append(w)
	return out


## Why a build breaks the rules, or "" when it is fine.
static func error(b: Dictionary) -> String:
	if not (b.bas in CORPS[b.corps].bas):
		return "Ce bas ne va pas sous ce corps."
	if points_used(b) > int(CORPS[b.corps].points):
		return "Pas assez de points de fixation pour ces bras."
	if b.armes.bras.size() != b.bras.size():
		return "Une arme par bras."
	if not weapon_fits(b.armes.corps, "corps") or not weapon_fits(b.armes.tete, "tete"):
		return "Cette arme est trop forte pour cet endroit."
	for i in b.bras.size():
		if not weapon_fits(b.armes.bras[i], b.bras[i]):
			return "Cette arme demande un grand bras."
	if weapons_of(b).is_empty():
		return "Il faut au moins une arme."
	return ""


## Changes the body and drops whatever no longer fits. Returns what was changed, in words.
static func set_body(b: Dictionary, corps: String) -> String:
	var notes := []
	b.corps = corps
	if not (b.bas in CORPS[corps].bas):
		b.bas = "roues"
		notes.append("bas remplacé par 4 roues")
	var before: int = b.bras.size()
	while points_used(b) > int(CORPS[corps].points):
		b.bras.pop_back()
		b.armes.bras.pop_back()
	if b.bras.size() < before:
		notes.append("bras en trop retirés")
	return ", ".join(notes)


static func add_arm(b: Dictionary, type: String) -> bool:
	if points_used(b) + int(BRAS[type].points) > int(CORPS[b.corps].points):
		return false
	b.bras.append(type)
	b.armes.bras.append("fusil")
	return true


static func remove_arm(b: Dictionary, i: int) -> void:
	b.bras.remove_at(i)
	b.armes.bras.remove_at(i)


static func weight(b: Dictionary) -> float:
	var p: float = CORPS[b.corps].poids + TETES[b.tete].poids
	for a in b.bras:
		p += BRAS[a].poids
	for w in weapons_of(b):
		p += ARMES[w].poids
	return p


## 1 up to 60 % of what the bottom can carry, 0.7 at the limit, then it drops fast.
static func speed_factor(load_: float, limit: float) -> float:
	var r := load_ / limit
	if r <= 0.6:
		return 1.0
	if r <= 1.0:
		return lerpf(1.0, 0.7, (r - 0.6) / 0.4)
	return maxf(0.3, 0.7 - (r - 1.0) * 1.2)


static func speed(b: Dictionary) -> float:
	return BAS[b.bas].vitesse * speed_factor(weight(b), BAS[b.bas].charge)


## Which arm model goes on which side, big arms first: "g" (left of the model), "d" or "h" (over the back).
static func arm_sides(b: Dictionary) -> Array:
	var order := range(b.bras.size())
	order.sort_custom(func(i, j):
		var pi: int = BRAS[b.bras[i]].points
		var pj: int = BRAS[b.bras[j]].points
		return pi > pj or (pi == pj and i < j))
	var out := []
	out.resize(b.bras.size())
	for n in order.size():
		out[order[n]] = ["g", "d", "h"][n]
	return out


## Where the weapon of an arm sits, from the centre of the top of the body.
static func arm_model(b: Dictionary, i: int) -> String:
	return "bras_%s_%s_%s" % [b.corps, b.bras[i], arm_sides(b)[i]]


static func body_mount(b: Dictionary) -> String:
	var w: String = b.armes.corps
	return "" if w == "" else ("support_haut_" if int(ARMES[w].force) >= 4 else "support_avant_") + b.corps


static func make(corps: String, bas: String, tete: String, bras: Array, armes: Array, sur_corps := "", sur_tete := "") -> Dictionary:
	return {"corps": corps, "bas": bas, "tete": tete, "bras": bras.duplicate(),
		"armes": {"corps": sur_corps, "tete": sur_tete, "bras": armes.duplicate()}}


static func starter() -> Dictionary:
	return make("compact", "pattes", "antenne", ["petit", "petit"], ["fusil", "fusil"])


## The computer's robots, from easiest to hardest. niveau goes from 0 (slow to react) to 1.
static func opponents() -> Array:
	return [
		{"nom": "Boulon", "niveau": 0.0, "robot": make("compact", "roues", "antenne", ["petit"], ["fusil"])},
		{"nom": "Cisaille", "niveau": 0.15, "robot": make("compact", "pattes", "antenne", ["petit", "petit"], ["scie", "fusil"])},
		{"nom": "Braise", "niveau": 0.3, "robot": make("compact", "roues", "casque", ["moyen"], ["flammes"], "", "fusil")},
		{"nom": "Mandibule", "niveau": 0.45, "robot": make("compact", "pattes", "casque", ["petit", "petit"], ["scie", "flammes"], "scie")},
		{"nom": "Artificier", "niveau": 0.55, "robot": make("compact", "roues", "casque", ["grand"], ["roquettes"], "", "fusil")},
		{"nom": "Mistral", "niveau": 0.7, "robot": make("large", "roues", "antenne", ["petit", "petit", "petit"], ["fusil", "fusil", "fusil"], "fusil")},
		{"nom": "Goliath", "niveau": 0.85, "robot": make("large", "jambes", "casque", ["grand", "petit"], ["roquettes", "flammes"], "roquettes", "fusil")},
		{"nom": "Titan", "niveau": 1.0, "robot": make("large", "jambes", "casque", ["moyen", "moyen"], ["flammes", "scie"], "roquettes", "fusil")},
	]
