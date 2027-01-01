class_name Stock
extends RefCounted
## What the player owns: materials won in fights, and the parts built with them. Parts are never bought and
## never lost (Guillaume's rule). Keys are the prefix and the name: "corps_large", "bras_petit", "arme_scie"...

const MATIERES := ["fer", "cuivre", "cristal"]
## The prices, Guillaume's order of size: iron for bottoms and bodies (mechanical legs far above the rest), copper for
## arms, crystal for heads and weapons (as much as the weapon's strength).
const FER := {"bas_pattes": 6, "bas_roues": 8, "bas_jambes": 20, "corps_petit": 4, "corps_moyen": 8, "corps_grand": 14}
const CUIVRE := {"petit": 2, "moyen": 4, "grand": 7}
const TETE := 2
## Modules for the back: two sizes, by how far they take the robot (Claude's choice).
const MODULE := {"cuivre": 2, "cristal": 1}
const MODULE_GROS := {"cuivre": 3, "cristal": 2}
const DECOS := {"epaulieres": {"fer": 4}, "ailes": {"cuivre": 3}, "cornes": {"cuivre": 2}, "pointes": {"fer": 3}}
## Nothing is given: these materials are just enough for a first simple robot, on legs or on wheels
## (validated 2026-12-29).
const DEPART := {"fer": 12, "cuivre": 4, "cristal": 4}
## Prices of the parts before 2026-12-29, paid back to the players who had them.
const AVANT := {"bas_pattes": {"fer": 6}, "bas_roues": {"fer": 8}, "bas_jambes": {"fer": 20}, "corps_compact": {"fer": 4}, "corps_large": {"fer": 6},
	"bras_petit": {"cuivre": 2}, "bras_moyen": {"cuivre": 3}, "bras_grand": {"cuivre": 4}, "tete_casque": {"cristal": 2}, "tete_antenne": {"cristal": 2},
	"arme_boulons": {"cristal": 3}}

var fer := 0
var cuivre := 0
var cristal := 0
var pieces := {}


static func cost(key: String) -> Dictionary:
	var name_ := key.get_slice("_", 1)
	if FER.has(key):
		return {"fer": FER[key]}
	if key.begins_with("bras_"):
		return {"cuivre": CUIVRE[name_]}
	if key.begins_with("tete_"):
		return {"cristal": TETE}
	if key.begins_with("dos_"):
		return MODULE_GROS if float(Parts.MODULES[name_].poids) > 1.0 else MODULE
	if key.begins_with("deco_"):
		return DECOS[name_]
	return {"cristal": int(Parts.ARMES[name_].force)}


## Every part of a robot, one entry each.
static func parts_of(b: Dictionary) -> Array:
	var out := []
	for k in ["bas", "corps", "tete", "dos"]:
		if b[k] != "":
			out.append(k + "_" + b[k])
	for a in b.bras:
		if a != "":
			out.append("bras_" + a)
	for w in Parts.weapons_of(b):
		out.append("arme_" + w)
	for d in b.deco:
		out.append("deco_" + d)
	return out


## What beating a robot brings: half the materials of its own parts, rounded up. Decorations do not count.
static func loot(b: Dictionary) -> Dictionary:
	var out := {"fer": 0, "cuivre": 0, "cristal": 0}
	for k in parts_of(b):
		if k.begins_with("deco_"):
			continue
		var c := cost(k)
		for m in c:
			out[m] += c[m]
	for m in out:
		out[m] = ceili(out[m] / 2.0)
	return out


static func exists(key: String) -> bool:
	var n := key.get_slice("_", 1)
	return {"corps": Parts.CORPS, "bas": Parts.BAS, "tete": Parts.TETES, "bras": Parts.BRAS, "arme": Parts.ARMES, "deco": Parts.DECOS, "dos": Parts.MODULES}.get(key.get_slice("_", 0), {}).has(n)


func owned(key: String) -> int:
	return int(pieces.get(key, 0))


## Copies that are not on the robot.
func free_of(key: String, b: Dictionary) -> int:
	return owned(key) - parts_of(b).count(key)


func gain(m: Dictionary) -> void:
	for k in m:
		set(k, int(get(k)) + int(m[k]))


## What is missing to build a part, {} when there is enough.
func missing(key: String) -> Dictionary:
	var out := {}
	var c := cost(key)
	for m in c:
		if int(get(m)) < int(c[m]):
			out[m] = int(c[m]) - int(get(m))
	return out


func build_part(key: String) -> bool:
	if not missing(key).is_empty():
		return false
	var c := cost(key)
	for m in c:
		set(m, int(get(m)) - int(c[m]))
	pieces[key] = owned(key) + 1
	return true


## Turns a spare part back into all of its materials, so nobody can get stuck without a robot.
func recycle(key: String, b: Dictionary) -> bool:
	if free_of(key, b) <= 0:
		return false
	pieces[key] = owned(key) - 1
	gain(cost(key))
	return true


static func start() -> Stock:
	var s := Stock.new()
	s.gain(DEPART)
	return s


## A save from before every part had to be built: all its parts become materials again.
static func from_old(d: Dictionary) -> Stock:
	var s := Stock.new()
	for m in MATIERES:
		s.set(m, maxi(0, int(d.get(m, 0))))
	var p = d.get("pieces", {})
	if p is Dictionary:
		for k in p:
			var key := str(k)
			var c: Dictionary = AVANT.get(key, cost(key) if exists(key) else {})
			for i in clampi(int(p[k]), 0, 99):
				s.gain(c)
	for m in DEPART:
		s.set(m, maxi(int(s.get(m)), int(DEPART[m])))
	return s


## Makes sure the player owns the parts of this robot.
func grant(b: Dictionary) -> void:
	var need := parts_of(b)
	for k in need:
		pieces[k] = maxi(owned(k), need.count(k))


func to_dict() -> Dictionary:
	return {"fer": fer, "cuivre": cuivre, "cristal": cristal, "pieces": pieces}


static func from_dict(d: Dictionary) -> Stock:
	var s := Stock.new()
	for m in MATIERES:
		s.set(m, maxi(0, int(d.get(m, 0))))
	var p = d.get("pieces", {})
	if p is Dictionary:
		for k in p:
			if exists(str(k)):
				s.pieces[str(k)] = maxi(0, int(p[k]))
	return s
