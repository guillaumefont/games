class_name CosmeticIcon
extends Control
## A small preview of one unlock-track item: a ship, a trail curving into a ship, a palette's
## four moons, or a window on a sky theme.

var id := ""
var kind := ""
var locked := false
var _t := 0.0


func _init(id_in := "", kind_in := "") -> void:
	id = id_in
	kind = kind_in
	custom_minimum_size = Vector2(72, 44)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var a := 0.3 if locked else 1.0
	modulate = Color(1, 1, 1, a)
	match kind:
		"palette":
			var cols := Unlocks.palette(id)
			for i in cols.size():
				draw_circle(c + Vector2((i - 1.5) * 15.0, 0), 6.5, cols[i], true, -1.0, true)
		"trail":
			var pts := []
			for i in 24:
				var f := i / 23.0
				pts.append(c + Vector2(lerpf(-30.0, 22.0, f), sin(f * 3.0 + 0.6) * 9.0))
			Looks.draw_trail(self, id, pts, pts[-1], Unlocks.palette("palette_pastel"), _t)
			Looks.draw_ship(self, "ship_pebble", pts[-1], Vector2.RIGHT, _t)
		"ship":
			Looks.draw_ship(self, id, c, Vector2(1, -1).normalized(), _t)
		"sky":
			# a window on the sky: its gradient, a wisp of nebula in each colour and a far planet
			var sk := Unlocks.sky(id)
			var r := Rect2(c - Vector2(32, 19), Vector2(64, 38))
			draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
				PackedColorArray([sk.top, sk.top, sk.bottom, sk.bottom]))
			for i in 3:
				draw_circle(c + Vector2(-16.0 + i * 13.0, -3.0 + (i % 2) * 8.0), 9.0 - i * 1.5, Color(sk.nebula[i], 0.45), true, -1.0, true)
			draw_circle(c + Vector2(18, -7), 5.0, sk.planets[0].lerp(sk.top, 0.3), true, -1.0, true)
			for i in 5:
				var tw := 0.5 + 0.5 * sin(_t * 2.0 + i * 1.7)
				draw_circle(c + Vector2(-26.0 + i * 12.0, 13.0 - (i * 7) % 20), 0.9, Color(Looks.INK, 0.4 + 0.5 * tw), true, -1.0, true)
			draw_rect(r, Color(Looks.INK, 0.2), false, 1.0)
