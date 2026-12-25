class_name Rules
extends RefCounted
## The game's rules and numbers, ported from the web prototype (web/index.html). Pure: no nodes,
## so tests can check them directly. Angles: heading h = 0 faces +z, the forward vector is
## (sin h, cos h), and a mesh shows heading h with rotation.y = h.

const SAVE_PATH := "user://save.json"
const WORLD_R := 250.0
const BASE_R := 15.0
const BASE_ZONE := 36.0
const DOCK := Vector3(0, 0, 27)
const ISLAND_SEED := 20261117
const BALL_COST := 60      # 20 cannonballs
const BALL_PACK := 20

const CREW := [
	{"k": "sabre", "name": "Hommes au sabre", "desc": "Corps à corps à l'abordage", "cost": 40, "power": 1.0, "color": Color8(0xc9, 0xb5, 0x9a)},
	{"k": "pistolet", "name": "Hommes au pistolet", "desc": "Tir à courte portée", "cost": 90, "power": 1.9, "color": Color8(0x8a, 0x6a, 0x52)},
	{"k": "fusil", "name": "Hommes au fusil", "desc": "Tir plus précis, plus fort", "cost": 160, "power": 2.8, "color": Color8(0x56, 0x63, 0x6f)},
	{"k": "grenade", "name": "Grenadiers", "desc": "Gros dégâts sur le pont ennemi", "cost": 300, "power": 4.5, "color": Color8(0x6e, 0x46, 0x46)},
]

## Each hull has its own upgrade limits (caps): past them you buy a new hull.
## Eight ships that each fight in their own way (2026-12-25), cheapest first. `pro` / `con` are
## shown at the shipyard, `tip` when one attacks you. Optional fields (defaults in ship_stats):
## range (the player's; the AI's guns reach AI_RANGE_K of it), min_range (no shot closer),
## dmg and reload (times the usual ones), armor (share of each blow that gets through),
## ram (damage per knot when its bow strikes), ideal (the distance its AI likes to fight at).
const HULL_ORDER := ["chaloupe", "sloop", "brick", "fregate", "bombarde", "corvette", "tortue", "galion"]
## Every hull sails from the start; "voiles" adds sails (a jib, then topsails), drawn on the ship.
const HULLS := {
	"chaloupe": {"name": "Chaloupe", "desc": "Le bateau de départ : petit, une seule voile, un canon de chaque côté.", "price": 0, "hp": 100, "speed": 7.0, "turn": 1.9, "side": 1, "bow": 0, "stern": 0, "crew": 6, "scale": Vector3(1, 1, 1), "masts": 1,
		"pro": "ne coûte rien, tourne bien", "con": "peu de coque, peu de canons", "tip": "Petit et peu armé.",
		"caps": {"voiles": 2, "canons": 1, "coque": 2, "capitaine": 1, "grappin": 1}},
	"sloop": {"name": "Sloop", "desc": "Fin et rapide, il tourne vite. Peu de canons sur les côtés, mais un canon à l'avant.", "price": 3500, "hp": 150, "speed": 10.0, "turn": 2.4, "side": 2, "bow": 1, "stern": 0, "crew": 8, "scale": Vector3(0.82, 1, 1.25), "masts": 1,
		"pro": "le plus agile, tourne sur place", "con": "coque fine", "tip": "Rapide mais fragile : tirez dès qu'il approche.",
		"caps": {"voiles": 3, "canons": 1, "coque": 2, "capitaine": 2, "grappin": 1}},
	"fregate": {"name": "Frégate", "desc": "Plus lente et lourde à tourner, mais bien armée, avec un canon avant et un canon arrière.", "price": 5000, "hp": 240, "speed": 7.5, "turn": 1.3, "side": 3, "bow": 1, "stern": 1, "crew": 12, "scale": Vector3(1.25, 1.15, 1.35), "masts": 2,
		"pro": "des canons de tous les côtés", "con": "ne brille nulle part, tourne mal", "tip": "Armée partout : ne restez pas sur son flanc.",
		"caps": {"voiles": 3, "canons": 3, "coque": 4, "capitaine": 3, "grappin": 2}},
	"brick": {"name": "Brick à éperon", "desc": "Foncez dedans ! Son éperon de fer défonce les coques, mais ses canons ne portent pas loin.", "price": 4500, "hp": 190, "speed": 10.5, "turn": 1.6, "side": 2, "bow": 0, "stern": 0, "crew": 10, "scale": Vector3(1.1, 1.05, 1.3), "masts": 2,
		"range": 26.0, "ram": 4.5, "ideal": 2.0,
		"pro": "le plus rapide, éventre à l'éperon", "con": "ses canons portent deux fois moins loin", "tip": "Il fonce pour vous éperonner : évitez sa proue !",
		"caps": {"voiles": 3, "canons": 1, "coque": 3, "capitaine": 2, "grappin": 2}},
	"bombarde": {"name": "Bombarde", "desc": "Deux gros mortiers qui tirent de très loin. De trop près, ils ne peuvent plus tirer du tout.", "price": 5500, "hp": 200, "speed": 6.0, "turn": 1.2, "side": 2, "bow": 0, "stern": 0, "crew": 9, "scale": Vector3(1.45, 1.1, 1.15), "masts": 1,
		"range": 70.0, "min_range": 12.0, "dmg": 3.0, "reload": 1.4, "ideal": 24.0,
		"pro": "porte plus loin que tous les autres", "con": "très lente, sans défense à moins de 12 m", "tip": "Elle tire de loin : collez-la, elle ne pourra plus tirer !",
		"caps": {"voiles": 2, "canons": 2, "coque": 2, "capitaine": 2, "grappin": 2}},
	"corvette": {"name": "Corvette", "desc": "Des canons partout sur une coque en papier : elle frappe fort, mais ne tient pas longtemps.", "price": 6000, "hp": 130, "speed": 8.5, "turn": 1.7, "side": 5, "bow": 0, "stern": 0, "crew": 9, "scale": Vector3(1.0, 1.0, 1.4), "masts": 3,
		"pro": "la bordée d'un galion, bien plus vite", "con": "coule en quelques coups, rien devant ni derrière", "tip": "Grosse bordée, coque en papier : frappez le premier.",
		"caps": {"voiles": 3, "canons": 2, "coque": 1, "capitaine": 3, "grappin": 2}},
	"tortue": {"name": "Tortue", "desc": "Une carapace de fer : chaque boulet lui fait un tiers de dégâts en moins. Très peu de canons.", "price": 7500, "hp": 270, "speed": 6.0, "turn": 1.2, "side": 2, "bow": 0, "stern": 0, "crew": 16, "scale": Vector3(1.65, 1.15, 1.2), "masts": 1,
		"armor": 0.65,
		"pro": "blindée, gros équipage pour l'abordage", "con": "lente et très peu armée", "tip": "Blindée mais peu armée : restez loin de son grappin.",
		"caps": {"voiles": 3, "canons": 1, "coque": 4, "capitaine": 3, "grappin": 3}},
	"galion": {"name": "Galion", "desc": "Une forteresse flottante : très lent, très armé, canons avant et arrière.", "price": 14000, "hp": 380, "speed": 6.5, "turn": 0.95, "side": 5, "bow": 2, "stern": 2, "crew": 18, "scale": Vector3(1.5, 1.3, 1.6), "masts": 3,
		"pro": "la plus grosse bordée du jeu", "con": "très lent, tourne très mal, très cher", "tip": "Énorme bordée, mais il tourne mal : passez derrière lui.",
		"caps": {"voiles": 4, "canons": 3, "coque": 5, "capitaine": 4, "grappin": 3}},
}

## The grapple is bought once, with coins, and stays with you from hull to hull.
const HOOK_COST := 900
## Rowers were dropped (2026-11-27): old saves get back what they paid for them.
const OLD_ROWERS := {"base": 150, "step": 200}

const UPS := [
	{"k": "voiles", "name": "Voiles", "desc": "Une voile de plus : +1,6 nœud", "base": 400, "step": 450},
	{"k": "canons", "name": "Canons", "desc": "Un canon de plus de chaque côté", "base": 300, "step": 300},
	{"k": "coque", "name": "Coque renforcée", "desc": "+40 points de coque", "base": 200, "step": 250},
	{"k": "capitaine", "name": "Meilleur capitaine", "desc": "+3 places d'équipage, +10 % de dégâts, tourne plus vite", "base": 600, "step": 600},
	{"k": "grappin", "name": "Grappin plus long", "desc": "Le grappin va 4 m plus loin", "base": 700, "step": 600, "req": "Achetez d'abord le grappin (onglet Équipage)"},
]

const BASE_UPS := [
	{"k": "defense", "name": "Tours de défense", "desc": "Des canons qui tirent sur les ennemis près du port", "max": 3, "base": 600, "step": 700},
	{"k": "coffre", "name": "Coffre plus grand", "desc": "+3 000 pièces de place", "max": 6, "base": 400, "step": 500},
]

const NAMES := ["La Mouette Noire", "Le Requin Gris", "La Veuve Salée", "Le Corbeau", "La Brume Rouge", "L'Écume",
	"Le Vieux Loup", "La Dent de Fer", "Le Goéland", "La Sirène Grise"]


## Ship styles: the look of the hull, the sails, the crew, their weapons and the balls. They are
## never bought: each one unlocks by itself at the port once its feat is done (Rules.unlock_skins).
const SKINS := [
	{"k": "classique", "name": "Classique", "desc": "Le bois, la toile et la poudre noire.", "hint": ""},
	{"k": "foret", "name": "Forêt", "desc": "Coque moussue, voiles de feuilles, glands géants et épines.", "hint": "Déterrez un trésor", "need": {"treasures": 1}},
	{"k": "glace", "name": "Glace", "desc": "Coque gelée, boulets de neige, éclats de glace, grêle et poudreuse.", "hint": "Coulez 3 navires", "need": {"sunk": 3}},
	{"k": "magie", "name": "Magie", "desc": "Bois d'améthyste, orbes magiques, baguettes et sortilèges.", "hint": "Gagnez 2 abordages", "need": {"boarded": 2}},
	{"k": "abysses", "name": "Abysses", "desc": "Bateau englouti, voiles d'algues, corail et perles noires.", "hint": "Naviguez sur une frégate ou un galion", "need": {"hulls": ["fregate", "galion"]}},
	{"k": "volcan", "name": "Volcan", "desc": "Coque de basalte, voiles de braise, boules de feu et lames de lave.", "hint": "Coulez 10 navires", "need": {"sunk": 10}},
]


static func fresh() -> Dictionary:
	return {
		"coins": 2000, "vault": 0, "maps": 10, "balls": 40, "ship": "chaloupe", "hook": false,
		"up": {"voiles": 0, "canons": 0, "coque": 0, "capitaine": 0, "grappin": 0},
		"crew": {"sabre": 4, "pistolet": 0, "fusil": 0, "grenade": 0},
		"base": {"defense": 0, "coffre": 1},
		"stats": {"sunk": 0, "boarded": 0, "treasures": 0},
		"skin": "classique", "skins": ["classique"],
	}


## A saved game (any older shape) made safe: missing fields filled, unknown hull reset,
## upgrades clamped to the hull's caps, and the dropped diamonds paid back as coins.
static func migrate(raw) -> Dictionary:
	var s := fresh()
	if not (raw is Dictionary):
		return s
	for k in ["coins", "vault", "maps", "balls"]:
		if raw.has(k):
			s[k] = maxi(0, int(raw[k]))
	if raw.has("ship") and HULLS.has(str(raw.ship)):
		s.ship = str(raw.ship)
	for group in ["up", "crew", "base", "stats"]:
		if raw.get(group) is Dictionary:
			for k in s[group]:
				if raw[group].has(k):
					s[group][k] = maxi(0, int(raw[group][k]))
	var caps: Dictionary = HULLS[s.ship].caps
	for k in s.up:
		s.up[k] = mini(s.up[k], caps.get(k, 0))
	for u in BASE_UPS:
		s.base[u.k] = clampi(s.base[u.k], 0 if u.k == "defense" else 1, u.max)
	if raw.has("diamonds"):
		s.vault += int(raw.diamonds) * 100
	# the grapple used to come free with the "grappin" upgrade: such saves keep it
	if raw.has("hook"):
		s.hook = bool(raw.hook)
	elif raw.get("up") is Dictionary and int(raw.up.get("grappin", 0)) > 0:
		s.hook = true
	# rowers are gone: their price comes back as coins
	if raw.get("up") is Dictionary:
		for i in clampi(int(raw.up.get("rameurs", 0)), 0, 5):
			s.coins += OLD_ROWERS.base + OLD_ROWERS.step * i
	if raw.get("skins") is Array:
		for k in raw.skins:
			if skin(str(k)).k == str(k) and not s.skins.has(str(k)):
				s.skins.append(str(k))
	if raw.has("skin") and s.skins.has(str(raw.skin)):
		s.skin = str(raw.skin)
	return s


static func load_game(path := SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return fresh()
	return migrate(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func save_game(s: Dictionary, path := SAVE_PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(s))


static func up_cost(k: String, level: int) -> int:
	for u in UPS:
		if u.k == k:
			return u.base + u.step * level
	for u in BASE_UPS:
		if u.k == k:
			return u.base + u.step * level
	return 0


static func crew_count(s: Dictionary) -> int:
	var n := 0
	for c in CREW:
		n += int(s.crew[c.k])
	return n


static func crew_power(s: Dictionary) -> float:
	var p := 0.0
	for c in CREW:
		p += int(s.crew[c.k]) * float(c.power)
	return p


static func vault_cap(s: Dictionary) -> int:
	return int(s.base.coffre) * 3000


static func ship_stats(hk: String, up: Dictionary, crew_pow: float, hook := true) -> Dictionary:
	var H: Dictionary = HULLS[hk]
	var capt := 1.0 + 0.1 * int(up.get("capitaine", 0))
	return {
		"hull": hk,
		"speed": float(H.speed) + int(up.get("voiles", 0)) * 1.6,
		"turn": float(H.turn) * (1.0 + 0.06 * int(up.get("capitaine", 0))),
		"max_hp": int(H.hp) + int(up.get("coque", 0)) * 40,
		"side": int(H.side) + int(up.get("canons", 0)), "bow": int(H.bow), "stern": int(H.stern),
		"dmg": 7.0 * capt * float(H.get("dmg", 1.0)), "reload": 3.0 * float(H.get("reload", 1.0)),
		"range": float(H.get("range", PLAYER_RANGE)) * AI_RANGE_K,
		"min_range": float(H.get("min_range", 0.0)), "armor": float(H.get("armor", 1.0)),
		"ram": float(H.get("ram", 0.0)), "ideal": float(H.get("ideal", 13.0)),
		"crew_cap": int(H.crew) + int(up.get("capitaine", 0)) * 3,
		"board": 6.0 + int(up.get("grappin", 0)) * 3.0,
		"hook": hook,
		"grapple": 10.0 + int(up.get("grappin", 0)) * 4.0,
		"crew_dps": crew_pow * 0.55 * capt,
	}


## The player's guns reach further than the AI's (aimed shots, any bearing).
## This is the usual reach; a hull may have its own ("range").
const PLAYER_RANGE := 50.0
const AI_RANGE_K := 24.0 / PLAYER_RANGE

static func player_stats(s: Dictionary) -> Dictionary:
	var st := ship_stats(s.ship, s.up, crew_power(s), bool(s.hook))
	st.range = float(HULLS[s.ship].get("range", PLAYER_RANGE))
	return st


## Broadsides to port (bab) and starboard (tri), plus bow (av) and stern (ar) chasers.
## c is the battery's bearing from the bow, half its half-angle.
static func batteries(st: Dictionary) -> Array:
	# mortars turn: between them the two sides cover every bearing
	var half := PI / 2 if st.get("min_range", 0.0) > 0 else 0.75
	var b := [{"k": "bab", "c": PI / 2, "half": half, "n": st.side}, {"k": "tri", "c": -PI / 2, "half": half, "n": st.side}]
	if st.bow > 0:
		b.append({"k": "av", "c": 0.0, "half": 0.35, "n": st.bow})
	if st.stern > 0:
		b.append({"k": "ar", "c": PI, "half": 0.35, "n": st.stern})
	return b


static func wrap_a(a: float) -> float:
	return wrapf(a, -PI, PI)


static func in_arcs(bats: Array, rel: float) -> Array:
	var out := []
	for b in bats:
		if absf(wrap_a(rel - b.c)) <= b.half:
			out.append(b)
	return out


static func guns_in_arcs(bats: Array, rel: float) -> int:
	var n := 0
	for b in in_arcs(bats, rel):
		n += int(b.n)
	return n


## Bearing of (tx, tz) seen from (x, z) heading h, relative to the bow, in -PI..PI.
static func rel_bearing(x: float, z: float, h: float, tx: float, tz: float) -> float:
	return wrap_a(atan2(tx - x, tz - z) - h)


## Pays from the coins on board first, then the port's coffre.
static func spend(s: Dictionary, n: int) -> bool:
	if s.coins + s.vault < n:
		return false
	var a := mini(s.coins, n)
	s.coins -= a
	s.vault -= n - a
	return true


static func can_upgrade(s: Dictionary, k: String) -> bool:
	var caps: Dictionary = HULLS[s.ship].caps
	if s.up[k] >= caps.get(k, 0):
		return false
	if k == "grappin" and not s.hook:
		return false
	return s.coins + s.vault >= up_cost(k, s.up[k])


static func buy_upgrade(s: Dictionary, k: String) -> bool:
	if not can_upgrade(s, k):
		return false
	spend(s, up_cost(k, s.up[k]))
	s.up[k] += 1
	return true


## A new hull starts with no upgrades; crew beyond its places is put ashore.
static func buy_hull(s: Dictionary, hk: String) -> bool:
	if hk == s.ship or not HULLS.has(hk) or not spend(s, HULLS[hk].price):
		return false
	s.ship = hk
	for k in s.up:
		s.up[k] = 0
	var over := crew_count(s) - int(player_stats(s).crew_cap)
	for c in CREW:
		var n := mini(over, int(s.crew[c.k]))
		if n > 0:
			s.crew[c.k] -= n
			over -= n
	return true


## Buys the grapple (once): from then on the purple stick shows in a fight.
static func buy_hook(s: Dictionary) -> bool:
	if s.hook or not spend(s, HOOK_COST):
		return false
	s.hook = true
	return true


static func skin(k: String) -> Dictionary:
	for sk in SKINS:
		if sk.k == k:
			return sk
	return SKINS[0]


static func skin_ready(s: Dictionary, sk: Dictionary) -> bool:
	var need: Dictionary = sk.get("need", {})
	for k in need:
		if k == "hulls":
			if not need.hulls.has(s.ship):
				return false
		elif int(s.stats.get(k, 0)) < int(need[k]):
			return false
	return true


## Back at the port: every style whose feat is done unlocks. Returns the new ones.
static func unlock_skins(s: Dictionary) -> Array:
	var out := []
	for sk in SKINS:
		if not s.skins.has(sk.k) and skin_ready(s, sk):
			s.skins.append(sk.k)
			out.append(sk)
	return out


static func set_skin(s: Dictionary, k: String) -> bool:
	if not s.skins.has(k):
		return false
	s.skin = k
	return true


static func hire(s: Dictionary, k: String) -> bool:
	for c in CREW:
		if c.k == k and crew_count(s) < int(player_stats(s).crew_cap) and spend(s, c.cost):
			s.crew[k] += 1
			return true
	return false


static func buy_base(s: Dictionary, k: String) -> bool:
	for u in BASE_UPS:
		if u.k == k and s.base[k] < u.max and spend(s, up_cost(k, s.base[k])):
			s.base[k] += 1
			return true
	return false


static func deposit(s: Dictionary) -> int:
	var n := mini(s.coins, vault_cap(s) - int(s.vault))
	n = maxi(n, 0)
	s.coins -= n
	s.vault += n
	return n


static func withdraw(s: Dictionary, n := 500) -> int:
	n = mini(n, s.vault)
	s.vault -= n
	s.coins += n
	return n


## Hulls shown in the shipyard: the starting boat only while you still sail it.
static func yard_list(s: Dictionary) -> Array:
	var out := []
	for k in HULL_ORDER:
		if k != "chaloupe" or k == s.ship:
			out.append(k)
	return out


## Losing a fight costs half the coins on board; the coffre is safe.
static func defeat_loss(s: Dictionary) -> int:
	var lost := int(s.coins) / 2
	s.coins -= lost
	return lost


## The hulls the pirates and the corsairs sail at each level 1..5 (several, so that two foes
## of the same strength don't fight alike).
const PIRATE_HULLS := [["chaloupe"], ["chaloupe", "sloop"], ["sloop", "brick", "corvette"], ["fregate", "tortue", "bombarde"], ["galion", "tortue", "corvette"]]
const CORSAIR_HULLS := [["sloop"], ["sloop", "brick"], ["fregate", "corvette"], ["fregate", "tortue", "bombarde"], ["galion", "brick"]]

static func pick_hull(pool: Array, rng: RandomNumberGenerator) -> String:
	return pool[rng.randi() % pool.size()] if rng else pool[0]


## An enemy of level 1..5: its hull (drawn with `rng`, else the first) and how far it is upgraded.
static func enemy_build(lvl: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var hk := pick_hull(PIRATE_HULLS[lvl - 1], rng)
	var f: float = [0.0, 0.7, 0.4, 0.5, 0.3][lvl - 1]
	var up := {}
	var caps: Dictionary = HULLS[hk].caps
	for k in caps:
		up[k] = roundi(caps[k] * f)
	var st := ship_stats(hk, up, lvl * 2.2, lvl >= 2)
	st.dmg *= 0.85
	st.speed *= 0.92
	return {"hull": hk, "up": up, "st": st}


# ---------------------------------------------------------------- boarding

const CREW_HP := 10.0
const CAPT_HP := 24.0

## The men who fight at a boarding: the crew (counts by kind) then the captain, who falls last.
static func fighters(crew: Dictionary, capt: int) -> Array:
	var out := []
	for c in CREW:
		for i in int(crew.get(c.k, 0)):
			out.append({"k": c.k, "power": float(c.power), "hp": CREW_HP, "max": CREW_HP})
	var ch := CAPT_HP + capt * 6.0
	out.append({"k": "capitaine", "power": 2.0 + capt * 0.8, "hp": ch, "max": ch})
	return out


static func alive_count(f: Array) -> int:
	var n := 0
	for m in f:
		if m.hp > 0:
			n += 1
	return n


static func fight_power(f: Array) -> float:
	var p := 0.0
	for m in f:
		if m.hp > 0:
			p += m.power
	return p


## One moment of the melee: each side strikes with all its living men at once; the blows
## fall on the other side's crew first and on its captain last.
static func melee(a: Array, b: Array, dt: float) -> void:
	var da := fight_power(a) * dt
	var db := fight_power(b) * dt
	_strike(b, da)
	_strike(a, db)


static func _strike(f: Array, dmg: float) -> void:
	for m in f:
		if dmg <= 0:
			return
		if m.hp <= 0:
			continue
		var d := minf(dmg, m.hp)
		m.hp -= d
		dmg -= d


## The crew left after a boarding (the dead are gone for good).
static func survivors(f: Array) -> Dictionary:
	var out := {}
	for c in CREW:
		out[c.k] = 0
	for m in f:
		if m.hp > 0 and out.has(m.k):
			out[m.k] += 1
	return out


## Taking a ship: you sail it with its upgrades; crew beyond its places is put ashore.
static func take_hull(s: Dictionary, hk: String, up: Dictionary) -> void:
	s.ship = hk
	for k in s.up:
		s.up[k] = mini(int(up.get(k, 0)), int(HULLS[hk].caps.get(k, 0)))
	var over := crew_count(s) - int(player_stats(s).crew_cap)
	for c in CREW:
		var n := mini(over, int(s.crew[c.k]))
		if n > 0:
			s.crew[c.k] -= n
			over -= n


## A sunk ship sometimes carries a treasure map, more often a big one.
static func map_chance(lvl: int) -> float:
	return 0.2 + 0.1 * lvl


## The archipelago, always the same: the port island at the centre and 18 more, big ones
## (2026-12-12: bigger islands, more to see on them).
const ISLE_R := [8.0, 20.0]

static func islands() -> Array:
	var sd := ISLAND_SEED
	var out := [{"x": 0.0, "z": 0.0, "r": BASE_R, "port": "", "deco": ""}]
	var tries := 0
	while out.size() < 19 and tries < 2000:
		tries += 1
		sd = (sd * 16807) % 2147483647
		var a := (sd - 1) / 2147483646.0 * TAU
		sd = (sd * 16807) % 2147483647
		var d := 60.0 + (sd - 1) / 2147483646.0 * (WORLD_R - 80.0)
		sd = (sd * 16807) % 2147483647
		var r: float = ISLE_R[0] + (sd - 1) / 2147483646.0 * (ISLE_R[1] - ISLE_R[0])
		var x := cos(a) * d
		var z := sin(a) * d
		var ok := true
		for i in out:
			if Vector2(i.x - x, i.z - z).length() <= i.r + r + 22.0:
				ok = false
				break
		if ok:
			out.append({"x": x, "z": z, "r": r, "port": "", "deco": ""})
	# the biggest islands have a port of their own: pirates, the king's corsairs, merchants.
	# Ships of that kind sail out of them. Others get a watchtower, a windmill or a fort
	# (decoration only for now: nothing there fires).
	var order := range(1, out.size())
	order.sort_custom(func(i, j): return out[i].r > out[j].r)
	for n in order.size():
		var isl: Dictionary = out[order[n]]
		if n < PORTS.size():
			isl.port = PORTS[n]
		else:
			isl.deco = DECOS[n % DECOS.size()]
		# the side the jetty faces: toward the open sea in the middle of the map
		isl["pa"] = atan2(-isl.z, -isl.x)
		# a landmark stands on the far side, its own clearing in the trees
		isl["da"] = isl.pa + PI
	return out


## Which port each of the biggest islands holds, biggest first.
const PORTS := ["pirate", "corsaire", "marchand", "pirate", "marchand", "corsaire", "marchand"]
const DECOS := ["tour", "moulin", "", "fort", "tour", "", "moulin", "phare"]
const PORT_NAMES := {"pirate": "Repaire pirate", "corsaire": "Port royal", "marchand": "Comptoir marchand"}


## Where a ship leaves a port island: off the end of its jetty.
static func port_mouth(isl: Dictionary) -> Vector2:
	var pa: float = isl.get("pa", 0.0)
	return Vector2(isl.x, isl.z) + Vector2(cos(pa), sin(pa)) * (float(isl.r) + 9.0)


static func ports_of(isles: Array, kind: String) -> Array:
	var out := []
	for isl in isles:
		if isl.get("port", "") == kind:
			out.append(isl)
	return out


# ---------------------------------------------------------------- the three kinds of ships

## Ships at sea (2026-12-12): pirates (other players: attack or only defend), the king's
## corsairs (warriors who hunt pirates: you and the other pirates) and merchants (rich, nearly
## unarmed, they flee). Each kind sails out of its own ports.
const FLEET := {"pirate": 6, "corsaire": 2, "marchand": 3}
const KIND_NAMES := {"pirate": "Pirate", "corsaire": "Corsaire du roi", "marchand": "Marchand"}
const SHIP_NAMES := {
	"corsaire": ["Le Fier", "La Royale", "L'Intrépide", "Le Lys d'Argent", "La Couronne", "Le Vigilant"],
	"marchand": ["La Belle Cargaison", "Le Bon Négoce", "La Fortune", "Le Pélican", "La Douce Épice", "Le Comptoir"],
}


## A ship of `kind` and level 1..5: hull, upgrades, stats, crew (counts by kind) and how many
## coins it carries; `rng` varies the crew and coins.
static func npc_build(kind: String, lvl: int, rng: RandomNumberGenerator) -> Dictionary:
	var bd: Dictionary
	var crew := {}
	var coins := 0
	match kind:
		"corsaire":
			var hk := pick_hull(CORSAIR_HULLS[lvl - 1], rng)
			var f: float = [0.5, 0.8, 0.5, 0.8, 0.5][lvl - 1]
			var up := {}
			for k in HULLS[hk].caps:
				up[k] = roundi(HULLS[hk].caps[k] * f)
			# warriors only: sabres and muskets, many of them
			crew = {"sabre": 2 + lvl, "fusil": 1 + lvl}
			var st := ship_stats(hk, up, crew_power({"crew": _full(crew)}), true)
			st.dmg *= 0.9
			st.speed *= 0.95
			bd = {"hull": hk, "up": up, "st": st}
			coins = 40 * lvl + rng.randi_range(0, 80)
		"marchand":
			var hk: String = ["sloop", "fregate", "fregate", "galion", "galion"][lvl - 1]
			crew = {"sabre": rng.randi_range(2, 3)}
			var st := ship_stats(hk, {}, 1.0, false)
			# nearly unarmed: one gun a side and one astern to cover its flight
			st.side = 1
			st.bow = 0
			st.stern = 1
			st.dmg *= 0.5
			st.speed *= 0.8
			bd = {"hull": hk, "up": {}, "st": st}
			coins = 900 + 450 * lvl + rng.randi_range(0, 600)
		_:
			bd = enemy_build(lvl, rng)
			for i in 2 + lvl * 2:
				var c: Dictionary = CREW[mini(3, int(rng.randf() * lvl))]
				crew[c.k] = int(crew.get(c.k, 0)) + 1
			coins = 140 * lvl + rng.randi_range(0, 220)
	bd.crew = crew
	bd.coins = coins
	return bd


static func _full(crew: Dictionary) -> Dictionary:
	var out := {}
	for c in CREW:
		out[c.k] = int(crew.get(c.k, 0))
	return out


## A sunk ship sometimes carries a treasure map, more often a big one, often a merchant.
static func npc_map_chance(kind: String, lvl: int) -> float:
	return map_chance(lvl) + (0.25 if kind == "marchand" else 0.0)


static func wave(x: float, z: float, t: float) -> float:
	return sin(x * 0.13 + t * 0.9) * 0.3 + cos(z * 0.11 + t * 0.7) * 0.3 + sin((x + z) * 0.07 + t * 1.3) * 0.16


## The pilot: looks 1.6 s ahead at headings around its own and speed choices, and picks the one
## that keeps its guns on the foe and itself out of the foe's arcs, away from islands.
## Returns [heading, speed].
static func ai_choose(me: Dictionary, st: Dictionary, foe: Dictionary, fst: Dictionary, agg: float, isles: Array) -> Array:
	var T := 1.6
	# a ram goes in bow first, then draws off to strike again
	var ram: bool = st.ram > 0 and me.get("ram_ready", true)
	var ideal: float = 18.0 if st.ram > 0 and not ram else st.ideal
	var fx: float = foe.x + sin(foe.h) * foe.v * T
	var fz: float = foe.z + cos(foe.h) * foe.v * T
	var my_b := batteries(st)
	var foe_b := batteries(fst)
	var best := -1e9
	var res := [me.h, 0.0]
	for spd in [0.5, 1.0]:
		for i in range(-4, 5):
			var h: float = me.h + i * 0.35
			var sp: float = st.speed * agg * spd
			var nx: float = me.x + sin(h) * sp * T
			var nz: float = me.z + cos(h) * sp * T
			var d := Vector2(fx - nx, fz - nz).length()
			var s := -absf(d - ideal) * (0.8 if st.min_range > 0 else 0.25) - absi(i) * 0.05
			if ram:
				s += 5.0 * cos(rel_bearing(nx, nz, h, fx, fz)) + sp * 0.3
			if d < st.range and d >= st.min_range:
				s += guns_in_arcs(my_b, rel_bearing(nx, nz, h, fx, fz)) * 2.0
			if d < fst.range and d >= fst.min_range:
				s -= guns_in_arcs(foe_b, rel_bearing(fx, fz, foe.h, nx, nz)) * 2.2
			if d < 5.0 and not ram:
				s -= 6.0
			for isl in isles:
				if Vector2(isl.x - nx, isl.z - nz).length() < isl.r + 4.0:
					s -= 20.0
			if s > best:
				best = s
				res = [h, sp]
	return res


static func fmt(n) -> String:
	var s := str(int(floor(n)))
	var neg := s.begins_with("-")
	if neg:
		s = s.substr(1)
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if neg else "") + s + out
