class_name Stock
extends RefCounted
## What the player owns: materials won in fights, and the parts built with them. Parts are never bought and
## never lost (Guillaume's rule). Keys are the prefix and the name: "corps_large", "bras_petit", "arme_scie"...

const MATIERES := ["fer", "cuivre", "cristal"]
## The prices of the validated plan: iron for bottoms and bodies, one copper per attachment point of an arm,
## crystal for heads and weapons (as much as the weapon's strength).
const FER := {"bas_pattes": 6, "bas_roues": 8, "bas_jambes": 20, "corps_compact": 4, "corps_large": 6}
const TETE := 2

var fer := 0
var cuivre := 0
var cristal := 0
var pieces := {}


static func cost(key: String) -> Dictionary:
	var name_ := key.get_slice("_", 1)
	if FER.has(key):
		return {"fer": FER[key]}
	if key.begins_with("bras_"):
		return {"cuivre": int(Parts.BRAS[name_].points)}
	if key.begins_with("tete_"):
		return {"cristal": TETE}
	return {"cristal": int(Parts.ARMES[name_].force)}


## Every part of a robot, one entry each.
static func parts_of(b: Dictionary) -> Array:
	var out := ["corps_" + b.corps, "bas_" + b.bas, "tete_" + b.tete]
	for a in b.bras:
		out.append("bras_" + a)
	for w in Parts.weapons_of(b):
		out.append("arme_" + w)
	return out


## What beating a robot brings: half the materials of its own parts, rounded up.
static func loot(b: Dictionary) -> Dictionary:
	var out := {"fer": 0, "cuivre": 0, "cristal": 0}
	for k in parts_of(b):
		var c := cost(k)
		for m in c:
			out[m] += c[m]
	for m in out:
		out[m] = ceili(out[m] / 2.0)
	return out


static func exists(key: String) -> bool:
	var n := key.get_slice("_", 1)
	return {"corps": Parts.CORPS, "bas": Parts.BAS, "tete": Parts.TETES, "bras": Parts.BRAS, "arme": Parts.ARMES}.get(key.get_slice("_", 0), {}).has(n)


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
