class_name Routine
extends RefCounted
## The routine the player puts together before performing it ("sa combinaison"). Guillaume,
## 2027-01-02: see all the moves, put them in order, then do them; in competition too, where the moves
## she picks make the difficulty. A routine is a list of keys of the apparatus's table in Rules, in
## order; on the bars and the beam the last one is always the dismount.
## Used by ComposePanel (the screen) and given to the events by Game.make_event().

const HOW := "Mets les figures que tu veux dans l'ordre que tu veux, puis fais ta combinaison. Toutes les figures sont ouvertes."
const TRAINING := -1                ## in place of a level: every move, more places, no target
const TRAINING_SLOTS := {"vault": 5, "bars": 8, "floor": 8, "beam": 8}
const START := {"vault": ["salto"], "bars": ["tour", "sortie"], "floor": ["rondade", "salto"], "beam": ["saut", "sortie"]}


static func is_dismount(key: String) -> bool:
	return key.begins_with("sortie")


static func has_dismount(app: String) -> bool:
	return app in ["bars", "beam"]


## Every move the player can pick on an apparatus, the dismounts last. Not the beam's half-turns:
## the event adds them by itself when the routine needs several passes.
static func moves(app: String) -> Array:
	var out: Array = []
	var ends: Array = []
	for k: String in Rules.table(app):
		if k == "demitour":
			continue
		if has_dismount(app) and is_dismount(k):
			ends.append(k)
		else:
			out.append(k)
	return out + ends


## The level (0-based) from which a move can be picked in competition: the first that has it.
static func opens_at(app: String, key: String) -> int:
	var levels := Rules.levels_of(app)
	for i in levels.size():
		if key in levels[i]:
			return i
	return levels.size()


static func is_open(app: String, key: String, lv: int) -> bool:
	return lv == TRAINING or opens_at(app, key) <= lv


## How many figures fit, without the dismount: in competition one more than the level's own routine,
## so that she can aim higher but not pile up easy moves.
static func slots(app: String, lv: int) -> int:
	if lv == TRAINING:
		return TRAINING_SLOTS[app]
	return mini(Rules.levels_of(app)[lv].size() - (1 if has_dismount(app) else 0) + 1, TRAINING_SLOTS[app])


## The level's own routine: what competition starts from.
static func suggested(app: String, lv: int) -> Array:
	return (START[app] if lv == TRAINING else Rules.levels_of(app)[lv]).duplicate()


## A routine that can be performed out of anything (an old save): known and open moves only, not too
## many, one dismount at the end where there must be one.
static func clean(app: String, keys: Variant, lv: int) -> Array:
	var figures: Array = []
	var end := ""
	if keys is Array:
		for k: Variant in keys:
			if not (k is String and k in moves(app) and is_open(app, k, lv)):
				continue
			if has_dismount(app) and is_dismount(k):
				end = k
			elif figures.size() < slots(app, lv):
				figures.append(k)
	if has_dismount(app):
		figures.append(end if end != "" else str(suggested(app, lv)[-1]))
	return figures


## Is there something to perform? (A dismount alone is not a routine.)
static func ready(app: String, keys: Array) -> bool:
	return keys.size() >= (2 if has_dismount(app) else 1)


# ------------------------------------------------------------------ saves

## The last routine put together for this level (or the training), else the suggested one.
static func load_from(save: Dictionary, app: String, lv: int) -> Array:
	var d: Variant = save.routines.get(app if lv != TRAINING else "libre_" + app)
	if d is Dictionary and int(d.get("lv", -9)) == lv:
		return clean(app, d.get("keys"), lv)
	return suggested(app, lv)


static func store(save: Dictionary, app: String, lv: int, keys: Array) -> void:
	save.routines[app if lv != TRAINING else "libre_" + app] = {"lv": lv, "keys": keys.duplicate()}
