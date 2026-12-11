class_name Medals
extends Control
## Three medals for a circuit, one per level: bronze (Easy), silver (Medium), gold (Hard).
## Won ones are solid and shiny; the others are dim discs of the same colour.

const LEVELS := ["easy", "normal", "pro"]
const NAMES := {"easy": "Easy", "normal": "Medium", "pro": "Hard"}
const METAL := {"easy": "bronze", "normal": "silver", "pro": "gold"}
const COLORS := {"easy": Color("#d08a4e"), "normal": Color("#d9dde3"), "pro": Color("#ffc93c")}

var track_id := ""
var only := ""  # draw just this level's medal
var won: Callable  # level -> bool


static func make(id: String, level := "", d := 22.0) -> Medals:
	var m := Medals.new()
	m.track_id = id
	m.only = level
	m.won = func(l: String) -> bool: return Save.medal(id, l)
	var n := 1 if level != "" else 3
	m.custom_minimum_size = Vector2(n * d + (n - 1) * 6.0, d)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.size_flags_horizontal = Control.SIZE_SHRINK_END
	return m


## A cup's three medals: completed on the podium at each level.
static func make_cup(cup_id: String, d := 22.0) -> Medals:
	var m := make("", "", d)
	m.won = func(l: String) -> bool: return Save.cup_trophy(cup_id, l) >= 1
	return m


## A circuit's three drift medals: its best drift score (or `score`) against the bronze, silver and
## gold targets (Drift.targets).
static func drift(def: Dictionary, d := 22.0, score := -1) -> Medals:
	var m := make("", "", d)
	var id: String = def.id
	m.won = func(l: String) -> bool:
		var have := maxi(Save.drift_best(id), score)
		return Drift.medals(def, have) > LEVELS.find(l)
	return m


## One medal of a level's colour, shown won or not.
static func disc(level: String, is_won: bool, d := 26.0) -> Medals:
	var m := make("", level, d)
	m.won = func(_l: String) -> bool: return is_won
	return m


func _draw() -> void:
	var lv: Array = [only] if only != "" else LEVELS
	var d := custom_minimum_size.y  # containers may stretch the control: keep the medals round
	var y0 := (size.y - d) / 2.0
	for k in lv.size():
		var l: String = lv[k]
		var c := Vector2(d / 2.0 + k * (d + 6.0), y0 + d / 2.0)
		var col: Color = COLORS[l]
		if won.call(l):
			draw_circle(c + Vector2(0, 1.5), d / 2.0, Color(0, 0, 0, 0.35))
			draw_circle(c, d / 2.0, col.darkened(0.15))
			draw_circle(c, d / 2.0 - maxf(2.5, d * 0.14), col)
			draw_arc(c, d / 2.0 - maxf(2.5, d * 0.14), 0, TAU, 24, col.lightened(0.4), 1.2, true)
			# a shine across the top left
			draw_arc(c, d * 0.24, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.75), maxf(1.5, d * 0.08), true)
		else:
			# not won yet: the medal's colour, dimmed, so bronze, silver and gold still read
			draw_circle(c, d / 2.0 - 1.0, Color(col, 0.22))
			if not Home.is_dark():  # on the light page the dim disc needs an edge to show
				draw_arc(c, d / 2.0 - 1.5, 0, TAU, 24, col.darkened(0.25), 1.5, true)
			draw_arc(c, d / 2.0 - 1.5, 0, TAU, 24, Color(col, 0.7), 2.0, true)
