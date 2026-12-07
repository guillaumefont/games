class_name Icons
extends RefCounted
## Pictures for the buttons, drawn as vectors so they stay sharp at any size (Guillaume,
## 2026-12-06: pictures instead of text on the action buttons). draw(ci, kind, centre, radius, col)
## draws into any CanvasItem.

static func draw(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.11)
	var dark := Color(0, 0, 0, col.a * 0.35)
	match kind:
		"knife":
			# a fighting knife, point up and to the right
			var d := Vector2(1, -1).normalized()
			var n := d.orthogonal()
			var tip := c + d * r * 0.95
			var guard := c - d * r * 0.05
			ci.draw_colored_polygon(PackedVector2Array([tip, guard + n * r * 0.17, guard - n * r * 0.17]), col)
			ci.draw_line(guard + n * r * 0.32, guard - n * r * 0.32, col, w * 1.1)
			ci.draw_line(guard - d * r * 0.08, c - d * r * 0.72, col.darkened(0.35), w * 2.0)
			ci.draw_circle(c - d * r * 0.76, w * 0.9, col)
		"fire":
			# a scope reticle
			ci.draw_arc(c, r * 0.62, 0, TAU, 40, col, w)
			for k in 4:
				var d := Vector2.RIGHT.rotated(k * PI / 2)
				ci.draw_line(c + d * r * 0.2, c + d * r * 0.95, col, w)
			ci.draw_circle(c, w * 0.8, col)
		"throw":
			# a firecracker with a lit fuse
			var a := c + Vector2(-0.45, 0.45) * r
			var b := c + Vector2(0.2, -0.2) * r
			ci.draw_line(a, b, col, r * 0.36)
			ci.draw_line(b, b + Vector2(0.3, -0.1) * r, col.darkened(0.3), w * 0.7)
			_star(ci, b + Vector2(0.42, -0.2) * r, r * 0.28, col)
		"whistle":
			# sound going out
			ci.draw_circle(c + Vector2(-0.45, 0) * r, r * 0.18, col)
			for k in 3:
				ci.draw_arc(c + Vector2(-0.45, 0) * r, r * (0.42 + k * 0.28), -0.8, 0.8, 16, Color(col, 1.0 - k * 0.25), w)
		"mark":
			# an eye
			var pts := PackedVector2Array()
			for k in 25:
				var u := float(k) / 24.0 * TAU
				pts.append(c + Vector2(cos(u) * r * 0.85, sin(u) * r * 0.42 * (1.0 if u < PI else 1.0)))
			ci.draw_polyline(pts, col, w)
			ci.draw_circle(c, r * 0.3, col)
			ci.draw_circle(c, r * 0.12, dark)
		"flat":
			# a person lying down, arrow down
			ci.draw_line(c + Vector2(-0.7, 0.35) * r, c + Vector2(0.45, 0.35) * r, col, r * 0.2)
			ci.draw_circle(c + Vector2(0.68, 0.3) * r, r * 0.15, col)
			_arrow(ci, c + Vector2(0, -0.75) * r, c + Vector2(0, -0.02) * r, col, w)
		"stand":
			ci.draw_line(c + Vector2(0, 0.85) * r, c + Vector2(0, -0.2) * r, col, r * 0.2)
			ci.draw_circle(c + Vector2(0, -0.45) * r, r * 0.17, col)
			_arrow(ci, c + Vector2(0.55, 0.5) * r, c + Vector2(0.55, -0.55) * r, col, w)
		"vault":
			# a low wall and a hop over it
			ci.draw_rect(Rect2(c + Vector2(-0.22, 0.25) * r, Vector2(0.44, 0.55) * r), col)
			var arc := PackedVector2Array()
			for k in 13:
				var u := float(k) / 12.0
				arc.append(c + Vector2(lerpf(-0.8, 0.8, u), 0.15 - sin(u * PI) * 0.95) * r)
			ci.draw_polyline(arc, col, w)
			_arrow_head(ci, arc[arc.size() - 1], (arc[arc.size() - 1] - arc[arc.size() - 2]).normalized(), col, r * 0.22)
		"pickup", "drop", "hide":
			# a body over the shoulder (pickup), set down (drop), into a bush (hide)
			if kind == "hide":
				for k in 3:
					ci.draw_circle(c + Vector2(-0.35 + k * 0.35, -0.05 - (0.15 if k == 1 else 0.0)) * r, r * 0.3, col)
				ci.draw_line(c + Vector2(-0.75, 0.55) * r, c + Vector2(0.75, 0.55) * r, col, w)
			else:
				ci.draw_line(c + Vector2(-0.6, 0.2) * r, c + Vector2(0.45, 0.2) * r, col, r * 0.22)
				ci.draw_circle(c + Vector2(0.66, 0.15) * r, r * 0.15, col)
				if kind == "pickup":
					_arrow(ci, c + Vector2(0, -0.2) * r, c + Vector2(0, -0.9) * r, col, w)
				else:
					_arrow(ci, c + Vector2(0, -0.9) * r, c + Vector2(0, -0.2) * r, col, w)
		"climb", "down":
			# a ladder, arrow up or down
			for x in [-0.5, 0.0]:
				ci.draw_line(c + Vector2(x, -0.85) * r, c + Vector2(x, 0.85) * r, col, w)
			for k in 4:
				var y := -0.6 + k * 0.4
				ci.draw_line(c + Vector2(-0.5, y) * r, c + Vector2(0, y) * r, col, w)
			if kind == "climb":
				_arrow(ci, c + Vector2(0.5, 0.6) * r, c + Vector2(0.5, -0.7) * r, col, w)
			else:
				_arrow(ci, c + Vector2(0.5, -0.6) * r, c + Vector2(0.5, 0.7) * r, col, w)
		"cut", "cables":
			# wire cutters
			for s in [-1, 1]:
				var a := c + Vector2(s * 0.12, -0.15) * r
				ci.draw_line(a, a + Vector2(s * -0.25, -0.65) * r, col, w * 1.2)
				ci.draw_line(a, a + Vector2(s * 0.35, 0.95) * r, col, w * 1.8)
			ci.draw_circle(c + Vector2(0, -0.15) * r, w, col)
			if kind == "cables":
				ci.draw_polyline(PackedVector2Array([c + Vector2(0.45, -0.9) * r, c + Vector2(0.75, -0.45) * r, c + Vector2(0.5, -0.4) * r, c + Vector2(0.85, 0.05) * r]), col, w)
		"plant":
			# a charge with a fuse
			ci.draw_rect(Rect2(c + Vector2(-0.7, -0.1) * r, Vector2(1.1, 0.75) * r), col)
			ci.draw_line(c + Vector2(-0.4, -0.1) * r, c + Vector2(-0.4, 0.65) * r, dark, w)
			ci.draw_line(c + Vector2(0.05, -0.1) * r, c + Vector2(0.05, 0.65) * r, dark, w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(0.35, -0.1) * r, c + Vector2(0.55, -0.5) * r, c + Vector2(0.4, -0.75) * r]), col, w)
			_star(ci, c + Vector2(0.45, -0.82) * r, r * 0.2, col)
		"lay", "lift":
			ci.draw_arc(c + Vector2(0, 0.35) * r, r * 0.6, PI, TAU, 20, col, w * 1.5)
			ci.draw_line(c + Vector2(-0.62, 0.35) * r, c + Vector2(0.62, 0.35) * r, col, w * 1.5)
			if kind == "lift":
				_arrow(ci, c + Vector2(0, -0.15) * r, c + Vector2(0, -0.9) * r, col, w)
			else:
				_arrow(ci, c + Vector2(0, -0.9) * r, c + Vector2(0, -0.15) * r, col, w)
		"use":
			# a hand
			ci.draw_rect(Rect2(c + Vector2(-0.4, -0.05) * r, Vector2(0.75, 0.75) * r), col)
			for k in 4:
				ci.draw_line(c + Vector2(-0.3 + k * 0.2, 0.0) * r, c + Vector2(-0.3 + k * 0.2, -0.6 - (0.1 if k == 1 or k == 2 else 0.0)) * r, col, r * 0.15)
			ci.draw_line(c + Vector2(-0.4, 0.3) * r, c + Vector2(-0.7, 0.0) * r, col, r * 0.15)
		_:
			ci.draw_circle(c, r * 0.3, col)


static func _arrow(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	ci.draw_line(a, b, col, w)
	_arrow_head(ci, b, (b - a).normalized(), col, w * 2.6)


static func _arrow_head(ci: CanvasItem, tip: Vector2, d: Vector2, col: Color, s: float) -> void:
	var n := d.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([tip + d * s * 0.6, tip - d * s * 0.5 + n * s * 0.6, tip - d * s * 0.5 - n * s * 0.6]), col)


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		pts.append(c + Vector2.UP.rotated(k * PI / 5) * (r if k % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(pts, col)
