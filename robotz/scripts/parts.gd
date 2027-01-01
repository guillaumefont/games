class_name Parts
## The parts of a robot, their numbers and the building rules. No node here: the workshop, the fight and
## the tests all read this file.
##
## A build is a Dictionary, "" where nothing is mounted yet:
##   {"bas": "pattes", "corps": "petit", "tete": "antenne", "bras": ["petit", ""], "armes": ["fusil", "", "", ""], "deco": [], "dos": ""}
## Places have a name: "bas", "corps", "tete", "bras_0", "bras_1" for parts, "dos" for the movement module on the back, "arme_0" to "arme_3" for weapons: on top of
## the shoulders, then a little below them (Guillaume, 2027-01-01). Even numbers are on the -X side.

const BAS := {
	"pattes": {"nom": "6 pattes", "piece": "patte", "info": "Tourne d’un coup, résiste bien", "poids": 4.0, "pv": 120.0, "nombre": 6,
		"vitesse": 5.4, "accel": 40.0, "charge": 19.0, "hauteur": 0.6},
	"roues": {"nom": "4 roues", "piece": "roue", "info": "Le plus rapide, mais tourne large", "poids": 5.0, "pv": 170.0, "nombre": 4,
		"vitesse": 7.4, "accel": 11.0, "charge": 30.0, "hauteur": 1.25},
	"jambes": {"nom": "2 jambes", "piece": "jambe", "info": "Lent, porte les armes lourdes", "poids": 8.0, "pv": 465.0, "nombre": 2,
		"vitesse": 4.6, "accel": 16.0, "charge": 46.0, "hauteur": 2.1},
}
## Share of the parts' strength that counts in a fight: it sets how long fights last.
const LIFE := 0.6

## Every robot has the same four places for weapons.
const PLACES := ["arme_0", "arme_1", "arme_2", "arme_3"]
## Guillaume's three bodies: they come bare. `bras` is the biggest arm it takes on each side. The bottoms of the medium
## one are Claude's choice.
const CORPS := {
	"petit": {"nom": "Petit corps", "info": "Prend 2 petits bras et 4 armes", "poids": 4.0, "pv": 900.0,
		"bras": 1, "bas": ["pattes", "roues"], "hauteur": 1.22, "rayon": 1.25},
	"moyen": {"nom": "Corps moyen", "info": "Prend 2 bras moyens et 4 armes", "poids": 6.5, "pv": 1250.0,
		"bras": 2, "bas": ["pattes", "roues", "jambes"], "hauteur": 1.45, "rayon": 1.4},
	"grand": {"nom": "Grand corps", "info": "Prend 2 gros bras et 4 armes", "poids": 10.0, "pv": 1650.0,
		"bras": 3, "bas": ["roues", "jambes"], "hauteur": 1.75, "rayon": 1.65},
}
const TETES := {
	"casque": {"nom": "Casque", "info": "Solide mais lourde", "poids": 2.0, "pv": 500.0, "rythme": 1.0},
	"antenne": {"nom": "Antenne", "info": "Fragile, tire 15 % plus vite", "poids": 1.0, "pv": 285.0, "rythme": 1.15},
}
## Arms carry no weapon (Guillaume, 2027-01-01). The bigger they are the harder the robot hits, his rule of 2026-12-29:
## `force` is added to the damage of every weapon, for each arm.
const BRAS := {
	"petit": {"nom": "Petit bras", "info": "Léger", "poids": 1.5, "pv": 150.0, "taille": 1, "force": 0.03},
	"moyen": {"nom": "Bras moyen", "info": "Solide", "poids": 3.0, "pv": 280.0, "taille": 2, "force": 0.06},
	"grand": {"nom": "Gros bras", "info": "Le plus puissant, mais lourd", "poids": 5.0, "pv": 450.0, "taille": 3, "force": 0.1},
}
## Weapons in the order they unlock: the first one at the start, then one for each new team
## beaten: the one its leader carries.
const ORDRE := ["fusil", "pistolet", "scie", "taser", "flammes", "mitraillette", "roquettes", "pilon", "minigun", "canon", "rail", "mega"]
## The twelve weapons Guillaume validated, weakest first. The submachine gun replaced the bolt gun (2026-12-29).
## genre: "balle" (a shot), "roquette" (a shot that explodes), "contact", "cone",
## "arc" (instant, close), "perce" (instant, goes through) or "rayon" (a beam held for `tenue` seconds).
## rythme = seconds between two shots; lancement = seconds to spin up; pousse and recul are speeds.
const ARMES := {
	"fusil": {"nom": "Fusil", "court": "Fusil", "info": "Balles une par une, sans s’arrêter", "force": 1, "poids": 1.0, "genre": "balle",
		"degats": 5.6, "rythme": 0.36, "portee": 11.0, "vitesse": 26.0},
	"pistolet": {"nom": "Pistolet laser", "court": "Pistolet", "info": "Petit tir précis, de très loin", "force": 1, "poids": 1.0, "genre": "balle",
		"degats": 9.8, "rythme": 0.62, "portee": 16.0, "vitesse": 48.0},
	"taser": {"nom": "Taser", "court": "Taser", "info": "De près, ralentit l’adversaire", "force": 1, "poids": 1.0, "genre": "arc",
		"degats": 12.5, "rythme": 0.75, "portee": 5.0, "vitesse": 0.0, "ralentit": 0.4},
	"scie": {"nom": "Scie circulaire", "court": "Scie", "info": "Au contact, abîme tant qu’elle touche", "force": 2, "poids": 2.0, "genre": "contact",
		"degats": 26, "rythme": 0.1, "portee": 1.8, "vitesse": 0.0},
	"mitraillette": {"nom": "Mitraillette", "court": "Mitraill.", "info": "Rafale rapide, de près", "force": 2, "poids": 2.0, "genre": "balle",
		"degats": 1.9, "rythme": 0.1, "portee": 8.0, "vitesse": 30.0, "ecart": 0.05},
	"pilon": {"nom": "Marteau-pilon", "court": "Pilon", "info": "Au contact, repousse l’adversaire", "force": 3, "poids": 4.0, "genre": "contact",
		"degats": 135, "rythme": 0.95, "portee": 2.2, "vitesse": 0.0, "pousse": 9.0},
	"flammes": {"nom": "Lance-flammes", "court": "Flammes", "info": "De près, continue de brûler", "force": 3, "poids": 3.5, "genre": "cone",
		"degats": 3.0, "rythme": 0.1, "portee": 4.4, "vitesse": 0.0, "brulure": 7.0, "duree": 2.5},
	"minigun": {"nom": "Minigun", "court": "Minigun", "info": "Rafale, après un temps de lancement", "force": 3, "poids": 4.0, "genre": "balle",
		"degats": 2.1, "rythme": 0.08, "portee": 11.0, "vitesse": 30.0, "lancement": 0.8},
	"roquettes": {"nom": "Lance-roquettes", "court": "Roquettes", "info": "Explose, mais roquette lente", "force": 4, "poids": 6.0, "genre": "roquette",
		"degats": 81, "rythme": 1.9, "portee": 15.0, "vitesse": 15, "souffle": 2.0},
	"canon": {"nom": "Canon", "court": "Canon", "info": "Gros boulet, et gros recul", "force": 4, "poids": 7.0, "genre": "balle",
		"degats": 58, "rythme": 2.2, "portee": 15.0, "vitesse": 19.0, "recul": 6.0, "pousse": 4.0},
	"rail": {"nom": "Canon électrique", "court": "Électrique", "info": "Traverse tout, très long à recharger", "force": 5, "poids": 8.0, "genre": "perce",
		"degats": 90, "rythme": 3.6, "portee": 18.0, "vitesse": 0.0, "recul": 3.0},
	"mega": {"nom": "Méga-laser", "court": "Méga-laser", "info": "Rayon continu, ralentit celui qui tire", "force": 5, "poids": 9.0, "genre": "rayon",
		"degats": 7.2, "rythme": 0.1, "portee": 15.0, "vitesse": 0.0, "tenue": 1.6, "repos": 2.4, "frein": 0.45},
}
## Movement modules for the back, one on a robot (Guillaume, 2027-01-01): switched on with one button, for a few seconds, then it
## has to recharge. None of them touches an opponent in any way. duree and recharge are in seconds.
const MODULES := {
	"saut": {"nom": "Grand saut", "court": "Saut", "info": "Bondit haut et loin, jusque sur les conteneurs", "poids": 1.0, "duree": 0.0, "recharge": 5.0},
	"esquive": {"nom": "Propulseurs latéraux", "court": "Esquive", "info": "Esquive éclair sur le côté", "poids": 1.0, "duree": 0.3, "recharge": 3.5},
	"ruee": {"nom": "Ruée", "court": "Ruée", "info": "Accélération très courte vers l’avant", "poids": 1.0, "duree": 0.5, "recharge": 5.0},
	"turbo": {"nom": "Turbo", "court": "Turbo", "info": "Pointe de vitesse en ligne droite", "poids": 1.0, "duree": 2.0, "recharge": 7.0},
	"coussin": {"nom": "Coussin d’air", "court": "Coussin", "info": "Glisse vite, mais tourne moins bien", "poids": 1.0, "duree": 2.5, "recharge": 8.0},
	"grappin": {"nom": "Lance-grappin", "court": "Grappin", "info": "S’accroche au décor visé et t’y tire", "poids": 1.0, "duree": 2.0, "recharge": 6.0, "portee": 26.0},
	"jetpack": {"nom": "Jetpack", "court": "Jetpack", "info": "Monte et vole quelques secondes", "poids": 2.0, "duree": 3.0, "recharge": 9.0},
	"planeur": {"nom": "Ailes de planeur", "court": "Planeur", "info": "Saute et plane, loin si tu pars de haut", "poids": 1.0, "duree": 3.5, "recharge": 7.0},
	"semelles": {"nom": "Semelles magnétiques", "court": "Semelles", "info": "Grimpe sur les conteneurs", "poids": 1.0, "duree": 3.0, "recharge": 7.0},
	"teleport": {"nom": "Téléporteur", "court": "Téléport", "info": "Réapparaît un peu plus loin", "poids": 2.0, "duree": 0.0, "recharge": 7.0, "portee": 11.0},
	"balise": {"nom": "Balise de retour", "court": "Balise", "info": "Pose-la, puis reviens dessus d’un coup", "poids": 1.0, "duree": 12.0, "recharge": 9.0},
	"tremplin": {"nom": "Tremplin", "court": "Tremplin", "info": "Posé au sol, lance toute ton équipe", "poids": 1.0, "duree": 10.0, "recharge": 12.0},
}
## Decorations Guillaume chose on images (2026-12-29). They weigh nothing and change nothing in a fight. One of each on a robot.
## `sur` is what has to be on the robot first.
const DECOS := {
	"epaulieres": {"nom": "Épaulières", "info": "Grosses plaques sur les épaules", "sur": "bras"},
	"ailes": {"nom": "Ailes", "info": "Deux grandes ailes dans le dos", "sur": "corps"},
	"cornes": {"nom": "Cornes", "info": "De chaque côté de la tête", "sur": "tete"},
	"pointes": {"nom": "Pointes", "info": "Sur les bras, la tête et les roues", "sur": "corps"},
}
## Weapons that only work close to the opponent.
const PRES := ["contact", "cone", "arc"]


static func spec(type: String) -> Dictionary:
	return ARMES[type]


# ---------------------------------------------------------------- places

## Every place for a weapon on this robot, filled or not.
static func weapon_places(b: Dictionary) -> Array:
	return [] if b.corps == "" else PLACES.duplicate()


## What is at a place: a part or a weapon, "" when empty.
static func at(b: Dictionary, place: String) -> String:
	var n := place.split("_")
	match n[0]:
		"bas", "corps", "tete", "dos":
			return b[n[0]]
		"bras":
			return b.bras[int(n[1])]
		"arme":
			return b.armes[int(n[1])]
	return n[1] if n[1] in b.deco else ""


## Puts something at a place without checking the rules, and drops what no longer fits.
static func put(b: Dictionary, place: String, what: String) -> void:
	var n := place.split("_")
	match n[0]:
		"bas", "corps", "tete", "dos":
			b[n[0]] = what
		"bras":
			b.bras[int(n[1])] = what
		"arme":
			b.armes[int(n[1])] = what
		"deco":
			b.deco.erase(n[1])
			if what != "":
				b.deco.append(what)
	_tidy(b)


static func _tidy(b: Dictionary) -> void:
	if b.bas == "":
		b.corps = ""
	if b.corps == "":
		b.tete = ""
		b.bras = ["", ""]
		b.armes.fill("")
		b.dos = ""
	for i in 2:
		if b.bras[i] != "" and int(BRAS[b.bras[i]].taille) > int(CORPS[b.corps].bras):
			b.bras[i] = ""
	b.deco = b.deco.filter(func(d): return _holds(b, d))


## True when the robot has what a decoration goes on.
static func _holds(b: Dictionary, deco: String) -> bool:
	var on: String = DECOS[deco].sur
	return b.bras != ["", ""] if on == "bras" else b[on] != ""


## Where a part of the stock can go now. key: "bas_roues", "arme_scie"... Empty when nowhere: see why_not().
static func places_for(b: Dictionary, key: String) -> Array:
	var kind := key.get_slice("_", 0)
	if kind == "arme":
		return weapon_places(b)
	if why_not(b, key) != "":
		return []
	return ["bras_0", "bras_1"] if kind == "bras" else [key] if kind == "deco" else [kind]


static func why_not(b: Dictionary, key: String) -> String:
	var name_ := key.get_slice("_", 1)
	match key.get_slice("_", 0):
		"bas":
			if b.corps != "" and not name_ in CORPS[b.corps].bas:
				return "Le %s ne va pas sur %s." % [CORPS[b.corps].nom.to_lower(), BAS[name_].nom.to_lower()]
		"corps":
			if b.bas == "":
				return "Pose d’abord des pattes, des roues ou des jambes."
			if not b.bas in CORPS[name_].bas:
				return "Le %s ne va pas sur %s." % [CORPS[name_].nom.to_lower(), BAS[b.bas].nom.to_lower()]
		"tete":
			if b.corps == "":
				return "Pose d’abord un corps."
		"bras":
			if b.corps == "":
				return "Pose d’abord un corps."
			if int(BRAS[name_].taille) > int(CORPS[b.corps].bras):
				return "Ce bras est trop gros pour le %s." % CORPS[b.corps].nom.to_lower()
		"arme", "dos":
			if b.corps == "":
				return "Pose d’abord un corps."
		"deco":
			if not _holds(b, name_):
				return {"bras": "Pose d’abord un bras.", "corps": "Pose d’abord un corps.", "tete": "Pose d’abord une tête."}[DECOS[name_].sur]
	return ""


## Middle of a place, from the robot's centre on the ground, before it turns.
static func spot(b: Dictionary, place: String) -> Vector3:
	var h := base_height(b)
	var n := place.split("_")
	var tall: float = CORPS[b.corps].hauteur if b.corps != "" else 1.2
	match n[0]:
		"bas":
			return Vector3(0, h * 0.45, 0)
		"corps":
			return Vector3(0, h + tall * 0.55, 0)
		"tete":
			return Vector3(0, h + tall + 0.5, 0)
		"dos":
			return Vector3(0, h, 0) + PartData.PORTS["dos_" + b.corps] if b.corps != "" else Vector3(0, h + 0.8, -1)
		"bras":
			return Vector3(0, h, 0) + shoulder(b, int(n[1])) + Vector3((-0.3 if n[1] == "0" else 0.3), -0.4, 0.2)
		"deco":
			var wide: float = CORPS[b.corps].rayon if b.corps != "" else 1.25
			match n[1]:
				"ailes":
					return Vector3(wide * 1.15, h + tall + 0.9, -wide)
				"cornes":
					return Vector3(-0.95, h + tall + 0.95, 0)
				"epaulieres":
					return Vector3(0, h + 0.35, 0) + shoulder(b, 0 if b.bras[0] != "" else 1)
			return Vector3(0, h + tall * 0.75, wide * 0.8)
	return Vector3(0, h, 0) + port(b, place)


static func base_height(b: Dictionary) -> float:
	return BAS[b.bas].hauteur if b.bas != "" else 0.6


static func shoulder(b: Dictionary, i: int) -> Vector3:
	var p: Vector3 = PartData.PORTS["epaule_" + b.corps]
	return p * Vector3(-1 if i == 0 else 1, 1, 1)


## The socket of a weapon, from the centre of the underside of the body.
static func port(b: Dictionary, place: String) -> Vector3:
	var n := place.split("_")
	return PartData.PORTS["arme_%s_%s" % [b.corps, n[1]]]


## The weapons mounted.
static func weapons_of(b: Dictionary) -> Array:
	return weapon_places(b).map(func(p): return at(b, p)).filter(func(w): return w != "")


## Why this robot cannot fight yet, or "" when it can.
static func error(b: Dictionary) -> String:
	for p in ["bas", "corps", "tete"]:
		if b[p] == "":
			return {"bas": "Commence par des pattes ou des roues.", "corps": "Il manque un corps.", "tete": "Il manque une tête."}[p]
	if not b.bas in CORPS[b.corps].bas:
		return "Ce bas ne va pas sous ce corps."
	for i in 2:
		if b.bras[i] != "" and int(BRAS[b.bras[i]].taille) > int(CORPS[b.corps].bras):
			return "Ce bras est trop gros pour ce corps."
	if weapons_of(b).is_empty():
		return "Il faut au moins une arme."
	return ""


static func weight(b: Dictionary) -> float:
	var p := 0.0
	if b.corps != "":
		p += CORPS[b.corps].poids
	if b.tete != "":
		p += TETES[b.tete].poids
	for a in b.bras:
		if a != "":
			p += BRAS[a].poids
	for w in weapons_of(b):
		p += ARMES[w].poids
	if b.dos != "":
		p += MODULES[b.dos].poids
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
	var n := 0.0
	if b.bas != "":
		n += BAS[b.bas].pv * BAS[b.bas].nombre
	if b.corps != "":
		n += CORPS[b.corps].pv
	if b.tete != "":
		n += TETES[b.tete].pv
	for a in b.bras:
		if a != "":
			n += BRAS[a].pv
	return roundf(n * LIFE)


## What the arms add to the damage of the weapons.
static func strength(b: Dictionary) -> float:
	var n := 1.0
	for a in b.bras:
		if a != "":
			n += BRAS[a].force
	return n


static func speed(b: Dictionary) -> float:
	return 0.0 if b.bas == "" else BAS[b.bas].vitesse * speed_factor(weight(b), BAS[b.bas].charge)


## How fast the weapons fire: they share the robot's power, so each one beyond two slows them all a little.
## Without this a robot covered in weapons ends every fight in a few seconds.
static func rhythm(b: Dictionary) -> float:
	return TETES[b.tete].rythme * sharing(b)


static func sharing(b: Dictionary) -> float:
	return 1.0 / (1.0 + 0.2 * maxi(0, weapons_of(b).size() - 2))


## armes: the weapons of the four places, in order. The last ones can be left out.
static func make(corps: String, bas: String, tete: String, bras := ["", ""], armes := [], deco := [], dos := "") -> Dictionary:
	var b := {"corps": corps, "bas": bas, "tete": tete, "bras": bras.duplicate(), "armes": armes.duplicate(), "deco": deco.duplicate(), "dos": dos}
	while b.armes.size() < PLACES.size():
		b.armes.append("")
	_tidy(b)
	return b


static func empty() -> Dictionary:
	return make("", "", "")


## What the materials of the start are for: the simplest robot that can fight.
static func starter() -> Dictionary:
	return make("petit", "pattes", "antenne", ["petit", "petit"], ["fusil", "fusil"])


## The computer's robots, from easiest to hardest. niveau goes from 0 (slow to react) to 1.
static func opponents() -> Array:
	return [
		{"nom": "Boulon", "niveau": 0.0, "robot": make("petit", "roues", "antenne", ["petit", "petit"], ["pistolet"])},
		{"nom": "Cisaille", "niveau": 0.15, "robot": make("petit", "pattes", "antenne", ["petit", "petit"], ["fusil", "", "", "scie"])},
		{"nom": "Étincelle", "niveau": 0.25, "robot": make("petit", "pattes", "antenne", ["petit", "petit"], ["pistolet", "pistolet", "taser"])},
		{"nom": "Braise", "niveau": 0.35, "robot": make("moyen", "roues", "casque", ["moyen", "petit"], ["fusil", "fusil", "flammes"], [], "esquive")},
		{"nom": "Mandibule", "niveau": 0.45, "robot": make("moyen", "pattes", "casque", ["moyen", "petit"], ["mitraillette", "", "scie", "scie"], ["cornes"], "ruee")},
		{"nom": "Artificier", "niveau": 0.5, "robot": make("moyen", "roues", "casque", ["moyen", "moyen"], ["roquettes", "", "fusil", "fusil"], [], "saut")},
		{"nom": "Rivet", "niveau": 0.6, "robot": make("moyen", "roues", "casque", ["moyen", "moyen"], ["mitraillette", "mitraillette", "pilon", "pistolet"], [], "turbo")},
		{"nom": "Mistral", "niveau": 0.7, "robot": make("moyen", "jambes", "antenne", ["moyen", "moyen"], ["minigun", "fusil", "fusil", "minigun"], [], "jetpack")},
		{"nom": "Enclume", "niveau": 0.75, "robot": make("grand", "roues", "casque", ["grand", "moyen"], ["canon", "", "pilon", "taser"], [], "coussin")},
		{"nom": "Goliath", "niveau": 0.85, "robot": make("grand", "jambes", "casque", ["grand", "grand"], ["rail", "", "flammes", "mitraillette"], ["epaulieres"], "saut")},
		{"nom": "Titan", "niveau": 0.95, "robot": make("grand", "jambes", "casque", ["grand", "grand"], ["mega", "", "mitraillette", "minigun"], ["epaulieres", "pointes"], "esquive")},
		{"nom": "Zénith", "niveau": 1.0, "robot": make("grand", "jambes", "casque", ["grand", "grand"], ["mega", "rail", "pistolet", "minigun"], ["ailes", "cornes"], "jetpack")},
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
				# team mates are a little slower than when they are opponents: the player has to make the difference
				if t == "allies":
					all[k].niveau = maxf(0.2, all[k].niveau - 0.15)
				out[t].append(all[k])
			else:
				out[t].append({"nom": spares[t].pop_front(), "niveau": 0.0 if t == "foes" else 0.3, "robot": make("petit", "pattes", "antenne", ["petit", "petit"], ["fusil"])})
	return out


## The eight opponents of the first version, in their order: saves from it only hold a number.
const ANCIENS := ["Boulon", "Cisaille", "Braise", "Mandibule", "Artificier", "Mistral", "Goliath", "Titan"]


static func opponent_index(nom: String) -> int:
	var all := opponents()
	for i in all.size():
		if all[i].nom == nom:
			return i
	return 0
