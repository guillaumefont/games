class_name Looks
extends RefCounted
## Draws the cosmetics from the unlock track (ships and trails; palettes and skies are colours in Unlocks), for the game view and for the
## previews in the hangar. Looks only: nothing here may feed back into the sim.

const INK := Color("f3ecdf")
const SAND := Color("f2c879")
const CORAL := Color("ff8a6b")
const TEAL := Color("6fd6c5")
const PLUM := Color("b49cff")


## The ship at `pos`, heading along `dir` (a unit vector, or zero when unknown).
static func draw_ship(ci: CanvasItem, id: String, pos: Vector2, dir: Vector2, t: float) -> void:
	match id:
		"ship_dart":
			var d := dir if dir.length() > 0.01 else Vector2.UP
			var side := Vector2(-d.y, d.x)
			ci.draw_colored_polygon(PackedVector2Array([pos + d * 9.0, pos - d * 6.0 + side * 6.0,
				pos - d * 3.0, pos - d * 6.0 - side * 6.0]), INK)
		"ship_laurel":
			# the Cradle all-stars reward: a gold ship in a wreath of leaves
			ci.draw_circle(pos, 4.5, SAND, true, -1.0, true)
			for side in [-1.0, 1.0]:
				for i in 4:
					var a: float = PI / 2.0 + side * (0.55 + i * 0.5)
					var at := pos + Vector2(cos(a), sin(a)) * 8.5
					ci.draw_circle(at, 1.7, Color(SAND, 0.9), true, -1.0, true)
		"ship_lantern":
			# the Lantern all-stars reward: a pulsar's core that beats, in a lit ring
			var beat := 0.5 + 0.5 * sin(t * 5.0)
			ci.draw_circle(pos, 9.0 + beat * 2.0, Color(Color("b49cff"), 0.18 + 0.12 * beat), true, -1.0, true)
			ci.draw_arc(pos, 7.5, 0, TAU, 24, Color("b49cff"), 1.6, true)
			ci.draw_circle(pos, 3.6 + beat * 0.8, INK, true, -1.0, true)
		"ship_kite":
			# a diamond with a fluttering tail
			var d := dir if dir.length() > 0.01 else Vector2.UP
			var side := Vector2(-d.y, d.x)
			ci.draw_colored_polygon(PackedVector2Array([pos + d * 8.0, pos + side * 5.0, pos - d * 5.0,
				pos - side * 5.0]), CORAL)
			var tail := PackedVector2Array()
			for i in 6:
				tail.append(pos - d * (5.0 + i * 2.6) + side * sin(t * 10.0 - i * 1.1) * (0.6 + i * 0.5))
			ci.draw_polyline(tail, Color(SAND, 0.9), 1.2, true)
		"ship_orbiter":
			# a core with a little moon of its own going round it
			ci.draw_circle(pos, 4.5, TEAL, true, -1.0, true)
			ci.draw_arc(pos, 8.0, 0, TAU, 24, Color(INK, 0.25), 1.0, true)
			ci.draw_circle(pos + Vector2(cos(t * 4.0), sin(t * 4.0)) * 8.0, 1.9, INK, true, -1.0, true)
		"ship_swift":
			# a chevron
			var d := dir if dir.length() > 0.01 else Vector2.UP
			var side := Vector2(-d.y, d.x)
			ci.draw_colored_polygon(PackedVector2Array([pos + d * 9.0, pos - d * 6.0 + side * 7.0,
				pos - d * 2.0, pos - d * 6.0 - side * 7.0]), TEAL)
			ci.draw_line(pos + d * 6.0, pos - d * 1.0, INK, 1.4, true)
		"ship_beetle":
			# an oval shell with two wing cases that open in flight
			var d := dir if dir.length() > 0.01 else Vector2.UP
			var side := Vector2(-d.y, d.x)
			var open := 0.35 + 0.25 * sin(t * 6.0)
			for s: float in [-1.0, 1.0]:
				var w := (side * s).rotated(-s * open)
				ci.draw_colored_polygon(PackedVector2Array([pos + d * 4.0, pos + w * 7.0 - d * 2.0,
					pos - d * 6.0]), Color(PLUM, 0.9))
			ci.draw_circle(pos, 4.0, INK, true, -1.0, true)
		"ship_nova":
			# a spinning four-point star
			var pts := PackedVector2Array()
			for i in 8:
				var a := t * 2.0 + i * PI / 4.0
				pts.append(pos + Vector2(cos(a), sin(a)) * (9.0 if i % 2 == 0 else 3.2))
			ci.draw_colored_polygon(pts, SAND)
			ci.draw_circle(pos, 2.2, INK, true, -1.0, true)
		"ship_saucer":
			# a domed disc with blinking lights
			var disc := PackedVector2Array()
			for i in 20:
				var a := TAU * i / 20.0
				disc.append(pos + Vector2(cos(a) * 9.0, sin(a) * 3.8))
			ci.draw_colored_polygon(disc, Color("8aa0c8"))
			ci.draw_circle(pos - Vector2(0, 2.5), 3.8, Color(TEAL, 0.9), true, -1.0, true)
			for i in 3:
				var on := int(t * 6.0) % 3 == i
				ci.draw_circle(pos + Vector2((i - 1) * 5.0, 1.6), 1.1, SAND if on else Color(INK, 0.4), true, -1.0, true)
		"ship_moth":
			# soft wings that beat
			var d := dir if dir.length() > 0.01 else Vector2.UP
			var side := Vector2(-d.y, d.x)
			var beat := 0.55 + 0.45 * absf(sin(t * 7.0))
			for s: float in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([pos + d * 2.0, pos + side * s * 10.0 * beat + d * 4.0,
					pos + side * s * 8.0 * beat - d * 5.0, pos - d * 2.0]), Color(Color("d7c4ff"), 0.85))
			ci.draw_line(pos - d * 5.0, pos + d * 5.0, INK, 2.0, true)
		"ship_crown":
			# a gold crown of five points
			var pts := PackedVector2Array([pos + Vector2(-8, 5), pos + Vector2(-8, -3), pos + Vector2(-4, 1),
				pos + Vector2(0, -7), pos + Vector2(4, 1), pos + Vector2(8, -3), pos + Vector2(8, 5)])
			ci.draw_colored_polygon(pts, SAND)
			ci.draw_circle(pos + Vector2(0, -7), 1.4 + 0.4 * sin(t * 5.0), CORAL, true, -1.0, true)
			ci.draw_circle(pos + Vector2(0, 2), 1.5, TEAL, true, -1.0, true)
		"ship_apogee":
			# the end of the track: a bright core in two crossed orbits, a spark riding each
			ci.draw_circle(pos, 11.0, Color(SAND, 0.12), true, -1.0, true)
			for k in 2:
				var tilt := 0.6 if k == 0 else -0.6
				var orbit := PackedVector2Array()
				for i in 25:
					var a := TAU * i / 24.0
					orbit.append(pos + Vector2(cos(a) * 10.0, sin(a) * 3.6).rotated(tilt))
				ci.draw_polyline(orbit, Color(SAND, 0.7), 1.1, true)
				var b := t * (3.0 if k == 0 else -2.4)
				ci.draw_circle(pos + Vector2(cos(b) * 10.0, sin(b) * 3.6).rotated(tilt), 1.6, INK, true, -1.0, true)
			ci.draw_circle(pos, 4.2, INK, true, -1.0, true)
		"ship_halo":
			ci.draw_circle(pos, 4.0, INK, true, -1.0, true)
			ci.draw_arc(pos, 8.5 + sin(t * 3.0) * 0.8, 0, TAU, 28, SAND, 1.5, true)
		_:
			ci.draw_circle(pos, 5.5, INK, true, -1.0, true)


## The trail through `pts` (oldest first) up to `head`. `palette` gives the ribbon its colours.
static func draw_trail(ci: CanvasItem, id: String, pts: Array, head: Vector2, palette: Array, t: float) -> void:
	var n := pts.size()
	for i in range(2, n, 2):
		var f := float(i) / n
		var a: Vector2 = pts[i - 2]
		var b: Vector2 = head if i >= n - 2 else pts[i]
		match id:
			"trail_comet":
				ci.draw_line(a, b, Color(CORAL.lerp(SAND, f), f * 0.8), maxf(f * 8.0, 0.5), true)
			"trail_ribbon":
				var col: Color = palette[(i / 6) % palette.size()]
				ci.draw_line(a, b, Color(col, f * 0.85), maxf(f * 4.5, 0.8), true)
			"trail_eddy":
				# the Backwash all-stars reward: a teal wake that curls back on itself
				var d: Vector2 = (b - a)
				var side := Vector2(-d.y, d.x).normalized() if d.length() > 0.01 else Vector2.ZERO
				var curl := side * sin(i * 0.7 + t * 4.0) * 5.0 * f
				ci.draw_line(a, b, Color(TEAL, f * 0.6), maxf(f * 3.5, 0.5), true)
				ci.draw_circle(b + curl, 0.8 + 1.4 * f, Color(TEAL.lerp(INK, f), f * 0.9), true, -1.0, true)
			"trail_morse":
				# dots and dashes
				if (i / 2) % 3 != 2:
					var dash := (i / 6) % 2 == 0
					ci.draw_line(a, b if dash else a.lerp(b, 0.35), Color(SAND, f * 0.9), maxf(f * 3.5, 0.8), true)
			"trail_helix":
				# two strands winding round the path
				var d: Vector2 = (b - a)
				var side := Vector2(-d.y, d.x).normalized() if d.length() > 0.01 else Vector2.ZERO
				var w := sin(i * 0.5 - t * 6.0) * 4.0 * f
				ci.draw_circle(b + side * w, 0.6 + 1.3 * f, Color(CORAL, f), true, -1.0, true)
				ci.draw_circle(b - side * w, 0.6 + 1.3 * f, Color(TEAL, f), true, -1.0, true)
			"trail_flare":
				var flick := 0.8 + 0.2 * sin(t * 20.0 + i)
				ci.draw_line(a, b, Color(CORAL, f * 0.6), maxf(f * 9.0 * flick, 0.5), true)
				ci.draw_line(a, b, Color(SAND.lerp(INK, f), f), maxf(f * 3.5, 0.5), true)
			"trail_bubbles":
				if i % 6 == 0:
					var r := 1.0 + 3.0 * (1.0 - f) + 0.5 * sin(t * 4.0 + i)
					ci.draw_arc(b, r, 0, TAU, 14, Color(Color("8fe3ff"), f * 0.9), 1.0, true)
			"trail_bolt":
				# a jagged bolt that flickers
				var d: Vector2 = (b - a)
				var side := Vector2(-d.y, d.x).normalized() if d.length() > 0.01 else Vector2.ZERO
				var j := (1.0 if (i / 2 + int(t * 12.0)) % 2 == 0 else -1.0) * 3.0 * f
				ci.draw_line(a, b + side * j, Color(Color("cfe8ff"), f), maxf(f * 2.5, 0.6), true)
			"trail_prism":
				var col := Color.from_hsv(fposmod(i * 0.02 - t * 0.4, 1.0), 0.55, 1.0)
				ci.draw_line(a, b, Color(col, f * 0.85), maxf(f * 5.0, 0.6), true)
			"trail_pearls":
				ci.draw_line(a, b, Color(INK, f * 0.2), maxf(f * 1.5, 0.4), true)
				if i % 6 == 0:
					ci.draw_circle(b, 1.2 + 2.0 * f, Color(Color("f7f3e8"), f), true, -1.0, true)
					ci.draw_circle(b - Vector2(0.5, 0.5) * f, 0.6 * f, Color(1, 1, 1, f), true, -1.0, true)
			"trail_echo":
				# faint copies of the ship left behind
				ci.draw_line(a, b, Color(PLUM, f * 0.3), maxf(f * 2.0, 0.4), true)
				if i % 10 == 0 and i < n - 4:
					ci.draw_arc(b, 5.0, 0, TAU, 18, Color(PLUM, f * 0.7), 1.2, true)
					ci.draw_circle(b, 2.0, Color(INK, f * 0.5), true, -1.0, true)
			"trail_sparkle":
				ci.draw_line(a, b, Color(INK, f * 0.35), maxf(f * 2.5, 0.5), true)
				if i % 8 == 0:
					var tw := 0.5 + 0.5 * sin(t * 9.0 + i)
					ci.draw_circle(b, 1.2 + 1.6 * f * tw, Color(SAND, f), true, -1.0, true)
			_:
				ci.draw_line(a, b, Color(INK, f * 0.5), maxf(f * 5.0, 0.5), true)
