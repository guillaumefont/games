class_name Job
extends RefCounted
## One tray: everything that belongs to one order (in casual mode, to one of three trays). Only the chosen tray is on the
## belt; the machines of the others go on out of sight, and their cards tell how far they are.

var at := "vats"               # the station where it is
var foam := false              # on the foam line
var bowl: Bowl
var table: Table
var mould: Mould
var piece: Squishy             # the squishy, out of its mould or pleated shut
var turning := -1.0            # seconds in the mixer, or -1
var ready := false             # a machine has finished while one looked elsewhere


## A machine is working on it.
func busy() -> bool:
	return turning >= 0 or (mould != null and mould.stage == "heat")


func progress() -> float:
	return minf(1, turning / Game.TURN if turning >= 0 else mould.heat / Mould.HEAT if mould else 0.0)


## Nothing on it yet.
func blank() -> bool:
	return piece == null and bowl.fill.base == null and (table == null or table.stage == "skin") and (mould == null or mould.amount < .02)


## What it looks like from afar, for its card.
func color() -> Color:
	if piece:
		return Color.WHITE if piece.spec.skin.clear else Rules.color(piece.spec.skin.color)
	if mould and mould.color:
		return Rules.color(mould.color)
	if bowl.fill.base != null:
		return bowl.now_color()
	return Rules.color(table.skin.color) if table and table.skin and table.skin.color else Color("f1e4ee")


func things() -> Array:
	return [bowl, table, mould, piece].filter(func(x): return x != null)


func clear() -> void:
	for x in things():
		x.queue_free()
	bowl = null
	table = null
	mould = null
	piece = null
