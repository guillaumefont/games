class_name Parts
## The parts of a robot, their numbers and the building rules. No node here: the workshop, the fight and
## the tests all read this file.
##
## A build is a Dictionary:
##   {"corps": "compact", "bas": "pattes", "tete": "antenne", "bras": ["petit", "petit"],
##    "armes": {"corps": "", "tete": "", "bras": ["fusil", "fusil"]}}

const BAS := {
	"pattes": {"nom": "6 pattes", "piece": "patte", "info": "Tourne d’un coup, résiste bien", "poids": 4.0, "pv": 120.0, "nombre": 6,
		"vitesse": 5.4, "accel": 40.0, "charge": 17.0, "hauteur": 0.6},
	"roues": {"nom": "4 roues", "piece": "roue", "info": "Le plus rapide, mais tourne large", "poids": 5.0, "pv": 170.0, "nombre": 4,
		"vitesse": 7.4, "accel": 11.0, "charge": 24.0, "hauteur": 1.25},
	"jambes": {"nom": "2 jambes", "piece": "jambe", "info": "Lent, porte les armes lourdes", "poids": 8.0, "pv": 465.0, "nombre": 2,
		"vitesse": 4.6, "accel": 16.0, "charge": 38.0, "hauteur": 2.1},
}
## Share of the parts' strength that counts in a fight: it sets how long fights last.
const LIFE := 0.6

const CORPS := {
	"compact": {"nom": "Compact", "info": "Solide et léger, 4 points pour les bras", "poids": 5.0, "pv": 920.0,
		"points": 4, "bas": ["pattes", "roues"], "hauteur": 1.35, "rayon": 1.35},
	"large": {"nom": "Large", "info": "Fragile et lourd, 6 points pour les bras", "poids": 9.0, "pv": 830.0,
		"points": 6, "bas": ["roues", "jambes"], "hauteur": 1.65, "rayon": 1.6},
}
const TETES := {
	"casque": {"nom": "Casque", "info": "Solide mais lourde", "poids": 2.0, "pv": 500.0, "rythme": 1.0},
	"antenne": {"nom": "Antenne", "info": "Fragile, tire 15 % plus vite", "poids": 1.0, "pv": 285.0, "rythme": 1.15},
}
const BRAS := {
	"petit": {"nom": "Petit bras", "info": "Léger, armes de force 1 à 3", "poids": 1.5, "pv": 145.0, "points": 2, "force": 3},
	"moyen": {"nom": "Bras moyen", "info": "Solide, armes de force 1 à 3", "poids": 3.0, "pv": 260.0, "points": 3, "force": 3},
	"grand": {"nom": "Grand bras", "info": "Le plus solide, toutes les armes", "poids": 5.0, "pv": 385.0, "points": 4, "force": 5},
}
## The twelve weapons Guillaume validated, weakest first.
## genre: "balle" (a shot), "gerbe" (a spray of shots), "roquette" (a shot that explodes), "contact", "cone",
## "arc" (instant, close), "perce" (instant, goes through) or "rayon" (a beam held for `tenue` seconds).
## rythme = seconds between two shots; lancement = seconds to spin up; pousse and recul are speeds.
const ARMES := {
	"fusil": {"nom": "Fusil", "court": "Fusil", "info": "Balles une par une, sans s’arrêter", "force": 1, "poids": 1.0, "genre": "balle",
		"degats": 6.5, "rythme": 0.36, "portee": 11.0, "vitesse": 26.0},
	"pistolet": {"nom": "Pistolet laser", "court": "Pistolet", "info": "Petit tir précis, de très loin", "force": 1, "poids": 1.0, "genre": "balle",
		"degats": 10.6, "rythme": 0.62, "portee": 16.0, "vitesse": 48.0},
	"taser": {"nom": "Taser", "court": "Taser", "info": "De près, ralentit l’adversaire", "force": 1, "poids": 1.0, "genre": "arc",
		"degats": 24.0, "rythme": 0.75, "portee": 5.0, "vitesse": 0.0, "ralentit": 0.4},
	"scie": {"nom": "Scie circulaire", "court": "Scie", "info": "Au contact, abîme tant qu’elle touche", "force": 2, "poids": 2.0, "genre": "contact",
		"degats": 19.0, "rythme": 0.1, "portee": 1.8, "vitesse": 0.0},
	"pilon": {"nom": "Marteau-pilon", "court": "Pilon", "info": "Au contact, repousse l’adversaire", "force": 3, "poids": 4.0, "genre": "contact",
		"degats": 92.0, "rythme": 0.95, "portee": 2.2, "vitesse": 0.0, "pousse": 9.0},
	"flammes": {"nom": "Lance-flammes", "court": "Flammes", "info": "De près, continue de brûler", "force": 3, "poids": 3.5, "genre": "cone",
		"degats": 2.6, "rythme": 0.1, "portee": 4.4, "vitesse": 0.0, "brulure": 7.0, "duree": 2.5},
	"minigun": {"nom": "Minigun", "court": "Minigun", "info": "Rafale, après un temps de lancement", "force": 3, "poids": 4.0, "genre": "balle",
		"degats": 1.75, "rythme": 0.08, "portee": 11.0, "vitesse": 30.0, "lancement": 0.8},
	"boulons": {"nom": "Fusil à boulons", "court": "Boulons", "info": "Gerbe qui touche plusieurs pièces", "force": 3, "poids": 3.5, "genre": "gerbe",
		"degats": 6.0, "rythme": 1.1, "portee": 6.0, "vitesse": 24.0},
	"roquettes": {"nom": "Lance-roquettes", "court": "Roquettes", "info": "Explose, mais roquette lente", "force": 4, "poids": 6.0, "genre": "roquette",
		"degats": 57.0, "rythme": 1.9, "portee": 15.0, "vitesse": 12.0, "souffle": 2.0},
	"canon": {"nom": "Canon", "court": "Canon", "info": "Gros boulet, et gros recul", "force": 4, "poids": 7.0, "genre": "balle",
		"degats": 52.0, "rythme": 2.2, "portee": 15.0, "vitesse": 19.0, "recul": 6.0, "pousse": 4.0},
	"rail": {"nom": "Canon électrique", "court": "Électrique", "info": "Traverse tout, très long à recharger", "force": 5, "poids": 8.0, "genre": "perce",
		"degats": 79.0, "rythme": 3.6, "portee": 18.0, "vitesse": 0.0, "recul": 3.0},
	"mega": {"nom": "Méga-laser", "court": "Méga-laser", "info": "Rayon continu, ralentit celui qui tire", "force": 5, "poids": 9.0, "genre": "rayon",
		"degats": 5.7, "rythme": 0.1, "portee": 15.0, "vitesse": 0.0, "tenue": 1.6, "repos": 2.4, "frein": 0.45},
}
## Weapons that only work close to the opponent.
const PRES := ["contact", "cone", "arc", "gerbe"]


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
static func set_body(b: Dictionary, corps: String, bas := "roues") -> String:
	var notes := []
	b.corps = corps
	if not (b.bas in CORPS[corps].bas):
		b.bas = bas
		notes.append("bas remplacé par %s" % BAS[bas].nom.to_lower())
	var before: int = b.bras.size()
	while points_used(b) > int(CORPS[corps].points):
		b.bras.pop_back()
		b.armes.bras.pop_back()
	if b.bras.size() < before:
		notes.append("bras en trop retirés")
	return ", ".join(notes)


static func add_arm(b: Dictionary, type: String, weapon := "fusil") -> bool:
	if points_used(b) + int(BRAS[type].points) > int(CORPS[b.corps].points):
		return false
	b.bras.append(type)
	b.armes.bras.append(weapon)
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


## Life of a robot: one number for all of its parts.
static func solidity(b: Dictionary) -> float:
	var n: float = CORPS[b.corps].pv + TETES[b.tete].pv + BAS[b.bas].pv * BAS[b.bas].nombre
	for a in b.bras:
		n += BRAS[a].pv
	return roundf(n * LIFE)


static func speed(b: Dictionary) -> float:
	return BAS[b.bas].vitesse * speed_factor(weight(b), BAS[b.bas].charge)


## How fast the weapons fire: they share the robot's power, so each one beyond two slows them all a little.
## Without this a robot covered in weapons ends every fight in a few seconds.
static func rhythm(b: Dictionary) -> float:
	return TETES[b.tete].rythme * sharing(b)


static func sharing(b: Dictionary) -> float:
	return 1.0 / (1.0 + 0.2 * maxi(0, weapons_of(b).size() - 2))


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
		{"nom": "Étincelle", "niveau": 0.25, "robot": make("compact", "pattes", "antenne", ["petit", "petit"], ["taser", "pistolet"], "pistolet")},
		{"nom": "Braise", "niveau": 0.35, "robot": make("compact", "roues", "casque", ["moyen"], ["flammes"], "", "fusil")},
		{"nom": "Mandibule", "niveau": 0.45, "robot": make("compact", "pattes", "casque", ["petit", "petit"], ["scie", "flammes"], "scie")},
		{"nom": "Artificier", "niveau": 0.5, "robot": make("compact", "roues", "casque", ["grand"], ["roquettes"], "", "fusil")},
		{"nom": "Rivet", "niveau": 0.6, "robot": make("compact", "roues", "casque", ["petit", "petit"], ["boulons", "boulons"])},
		{"nom": "Mistral", "niveau": 0.7, "robot": make("large", "roues", "antenne", ["petit", "petit", "petit"], ["fusil", "minigun", "fusil"], "fusil")},
		{"nom": "Enclume", "niveau": 0.75, "robot": make("compact", "roues", "casque", ["grand"], ["pilon"], "canon", "taser")},
		{"nom": "Goliath", "niveau": 0.85, "robot": make("large", "jambes", "casque", ["grand", "petit"], ["roquettes", "flammes"], "roquettes", "fusil")},
		{"nom": "Titan", "niveau": 0.95, "robot": make("large", "jambes", "casque", ["moyen", "moyen"], ["minigun", "minigun"], "canon", "fusil")},
		{"nom": "Zénith", "niveau": 1.0, "robot": make("large", "jambes", "casque", ["grand", "petit"], ["mega", "minigun"], "rail", "pistolet")},
	]


## Fight number i, five against five: opponent i leads every other robot below it, the player's team gets the
## ones between them. In the first fights, small rifle robots fill the teams.
static func teams(i: int) -> Dictionary:
	var all := opponents()
	var out := {"foes": [], "allies": []}
	var spares := {"foes": ["Vis", "Écrou", "Rondelle", "Clou"], "allies": ["Pince", "Ressort", "Piston", "Levier"]}
	for t in out:
		for n in (5 if t == "foes" else 4):
			var k := i - n * 2 - (1 if t == "allies" else 0)
			if k >= 0:
				out[t].append(all[k])
			else:
				out[t].append({"nom": spares[t].pop_front(), "niveau": 0.0 if t == "foes" else 0.3, "robot": make("compact", "pattes", "antenne", ["petit"], ["fusil"])})
	return out


## The eight opponents of the first version, in their order: saves from it only hold a number.
const ANCIENS := ["Boulon", "Cisaille", "Braise", "Mandibule", "Artificier", "Mistral", "Goliath", "Titan"]


static func opponent_index(nom: String) -> int:
	var all := opponents()
	for i in all.size():
		if all[i].nom == nom:
			return i
	return 0
