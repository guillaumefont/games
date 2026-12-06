class_name Medals
extends Control
## Three medals for a circuit, one per level: bronze (Easy), silver (Medium), gold (Hard).
## Won ones are solid; the others are faint rings.

const LEVELS := ["easy", "normal", "pro"]
const NAMES := {"easy": "Easy", "normal": "Medium", "pro": "Hard"}
const METAL := {"easy": "bronze", "normal": "silver", "pro": "gold"}
const COLORS := {"easy": Color("#d08a4e"), "normal": Color("#d9dde3"), "pro": Color("#ffc93c")}

var track_id := ""
var only := ""  # draw just this level's medal


static func make(id: String, level := "", d := 22.0) -> Medals:
	var m := Medals.new()
	m.track_id = id
	m.only = level
	var n := 1 if level != "" else 3
	m.custom_minimum_size = Vector2(n * d + (n - 1) * 6.0, d)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _draw() -> void:
	var lv: Array = [only] if only != "" else LEVELS
	var d := size.y
	for k in lv.size():
		var l: String = lv[k]
		var c := Vector2(d / 2.0 + k * (d + 6.0), d / 2.0)
		var col: Color = COLORS[l]
		if Save.medal(track_id, l):
			draw_circle(c + Vector2(0, 1.5), d / 2.0, Color(0, 0, 0, 0.35))
			draw_circle(c, d / 2.0, col)
			draw_circle(c, d / 2.0 - 4.0, col.lightened(0.25))
			draw_arc(c, d / 2.0 - 4.0, 0, TAU, 24, col.darkened(0.25), 1.5, true)
		else:
			draw_arc(c, d / 2.0 - 1.5, 0, TAU, 24, Color(col, 0.45), 2.0, true)
