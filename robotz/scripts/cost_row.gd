class_name CostRow
extends Control
## Materials with their icons: iron bar, copper coil, crystal. Used for prices, stock and winnings.

const COLORS := {"fer": Color("b7c4d8"), "cuivre": Color("ff9a5c"), "cristal": Color("63f0ff")}

var amounts := {}
var short_ := {}          # materials that are missing: shown in orange
var text := 20
var sign_ := ""


static func make(a: Dictionary, size_ := 20, missing := {}, plus := "") -> CostRow:
	var c := CostRow.new()
	c.text = size_
	c.sign_ = plus
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.show_amounts(a, missing)
	return c


func show_amounts(a: Dictionary, missing := {}) -> void:
	amounts = a
	short_ = missing
	custom_minimum_size = Vector2(_draw_row(false), text * 1.5)
	queue_redraw()


func _draw() -> void:
	_draw_row(true)


func _draw_row(on: bool) -> float:
	var x := 0.0
	var h := text * 1.5
	for m in Stock.MATIERES:
		if not amounts.has(m):
			continue
		if on:
			icon(self, m, Vector2(x + text * 0.55, h / 2), text * 0.55)
		x += text * 1.3
		var s := sign_ + str(int(amounts[m]))
		if on:
			draw_string(Ui.bold(), Vector2(x, h / 2 + text * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, text, Ui.ORANGE if short_.has(m) else Ui.WHITE)
		x += Ui.bold().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, text).x + text * 0.75
	return maxf(0.0, x - text * 0.75)


static func icon(on: CanvasItem, m: String, c: Vector2, r: float) -> void:
	var k: Color = COLORS[m]
	match m:
		"fer":
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.6, -0.55) * r, c + Vector2(0.6, -0.55) * r, c + Vector2(0.75, 0) * r, c + Vector2(-0.75, 0) * r]), k.lightened(0.35))
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.75, 0) * r, c + Vector2(0.75, 0) * r, c + Vector2(1.0, 0.65) * r, c + Vector2(-1.0, 0.65) * r]), k.darkened(0.12))
		"cuivre":
			on.draw_circle(c, r * 0.68, k, false, r * 0.42, true)
			on.draw_arc(c, r * 0.68, -2.6, -0.9, 8, k.lightened(0.5), r * 0.16, true)
		"cristal":
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -1) * r, c + Vector2(0.62, -0.25) * r, c + Vector2(0, 1) * r]), k.darkened(0.25))
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -1) * r, c + Vector2(0, 1) * r, c + Vector2(-0.62, -0.25) * r]), k.lightened(0.3))
