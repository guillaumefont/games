class_name Skins
extends RefCounted
## What makes each ship style more than a paint job: ornaments on the hull, rails, yards and
## masts, and the shine of gold and emerald. Everything follows the hull's own lines
## (Models._half_w, _top, deck_y) and masts, so it fits every hull.

static var _mats := {}


## The material of a style's solid parts: null for the plain one.
static func shiny(L: Dictionary) -> Material:
	var f: String = L.get("finish", "")
	if f == "":
		return null
	if not _mats.has(f):
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = GEM if f == "gem" else METAL
		m.shader = sh
		_mats[f] = m
	return _mats[f]


## Vertex colours, a bright rim, light from within and glints that wander over the facets.
const GEM := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VIEW) < 0.0) n = -n;
	NORMAL = n;
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.0);
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float band = sin(dot(wn, vec3(5.0, 9.0, 7.0)) + dot(wp, vec3(0.7, 1.6, 0.9)) + TIME * 1.6);
	float glint = smoothstep(0.93, 1.0, band);
	ALBEDO = c * (0.75 + 0.35 * band * band);
	EMISSION = c * 0.3 + vec3(0.45, 1.0, 0.7) * (rim * 0.3 + glint * 0.55);
	ROUGHNESS = 0.12;
	SPECULAR = 0.9;
}
"""
const METAL := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sheen = smoothstep(0.9, 1.0, sin(wn.y * 5.0 + dot(wp, vec3(0.5, 1.1, 0.8)) + TIME * 1.2));
	ALBEDO = c;
	EMISSION = c * 0.26 + vec3(1.0, 0.85, 0.5) * (rim * 0.25 + sheen * 0.35);
	ROUGHNESS = 0.25;
	SPECULAR = 0.9;
}
"""


## Gold and emerald ships shine all over: the hull, and the sails too.
static func finish(hull: MeshInstance3D, sails: Array, L: Dictionary) -> void:
	var m := shiny(L)
	if m == null:
		return
	hull.material_override = m
	if not _mats.has("sail"):
		var sh := Shader.new()
		sh.code = Models.sail_shader().code.replace("ROUGHNESS = 1.0;", "ROUGHNESS = 0.2; SPECULAR = 0.8; EMISSION = ALBEDO * 0.22;")
		_mats["sail"] = sh
	for s: ShaderMaterial in sails:
		s.shader = _mats["sail"]


## The rail's top at z.
static func _rail(z: float, qd: bool) -> float:
	return Models._top(z) + 0.24 + (Models.QD_H if qd and z < -1.5 else 0.0)


## A point on the hull's side: s = -1 / 1, z along it, y above the waterline.
static func _side(s: int, z: float, y: float, out := 0.02) -> Vector3:
	return Vector3(s * (Models._half_w(z) + out), y, z)


static func extras(b: Models.Builder, gl: Models.Builder, skin: String, L: Dictionary, zs: Array, qd: bool) -> void:
	var p := Attacks.Pen.new(b, gl)
	var white := Color.html("fffaf0")
	var mi: int = 0 if zs.size() < 3 else 1
	var mz: float = zs[mi]          # the main mast, its top at 6
	var X := Vector3(PI / 2, 0, 0)
	var put := func(k: String, at: Vector3, size: float, rot := Vector3.ZERO) -> void:
		Attacks.held(p, k, L, at, size, rot)
	match skin:
		"glace":
			for s in [-1, 1]:
				for i in 13:
					var z := -2.6 + i * 0.42
					var h := 0.2 + Models.hash3(z, s, 1.0) * 0.28
					p.cyl(_side(s, z, Models._top(z) - 0.05 - h / 2), 0.07, 0.0, h, L.blade)
					p.ball(Vector3(s * Models._half_w(z) * 0.95, _rail(z, qd) + 0.03, z), 0.14, white, Vector3(1, 0.6, 1.7))
			for z in zs:
				p.ball(Vector3(0, 3.97, z + 0.14), 0.18, white, Vector3(6, 0.7, 1.2))
			for i in 5:
				p.crystal(Vector3((i - 2) * 0.12, 1.2, 3.3), 0.1, 0.9 - absf(i - 2) * 0.2, L.blade, Vector3(0.7, 0, -(i - 2) * 0.4))
			put.call("flake", Vector3(0, 6.55, mz), 0.42)
		"volcan":
			for s in [-1, 1]:
				for i in 7:
					var z := -2.4 + i * 0.78
					p.box(_side(s, z, 0.25 + Models.hash3(z, i, 5.0) * 0.35), Vector3(0.06, 0.09, 0.6), L.glow, Vector3(1.6 * (Models.hash3(i, z, 1.0) - 0.5), 0, 0), true)
				put.call("flame", Vector3(s * 0.62, Models.deck_y(2.2) + 0.32, 2.2), 0.24)
				put.call("flame", Vector3(s * 0.75, _rail(-2.75, qd) + 0.2, -2.75), 0.26)
				p.cyl(Vector3(s * 0.62, Models.deck_y(2.2) + 0.08, 2.2), 0.24, 0.13, 0.18, L.iron)
			put.call("lavabomb", Vector3(0, 6.2, mz), 0.38)
		"foret":
			for z in zs:
				for s in [-1, 1]:
					p.ball(Vector3(s * 1.25, 3.88, z + 0.14), 0.34, L.band.darkened(0.1 * (s + 1)))
					put.call("acorn", Vector3(s * 1.1, 3.5, z + 0.2), 0.15)
				for k in 7:
					put.call("leaf", Vector3(sin(k * 1.4) * 0.16, 1.4 + k * 0.4, z + cos(k * 1.4) * 0.16), 0.2, Vector3(0.6, k * 1.4, 0))
			for s in [-1, 1]:
				for i in 9:
					var z := -2.4 + i * 0.62
					p.ball(Vector3(s * Models._half_w(z) * 0.97, _rail(z, qd), z), 0.2, L.band.darkened(0.08 * (i % 3)))
					if i % 3 == 1:
						p.star(_side(s, z, _rail(z, qd) + 0.12, 0.08), 0.13, [Color.html("ff7a9c"), Color.html("ffe05a"), white][i / 3])
			# a leafy crown over the mast
			for i in 6:
				p.ball(Vector3(cos(i * 1.05) * 0.4, 6.1 + sin(i * 2.0) * 0.15, mz + sin(i * 1.05) * 0.4), 0.38, L.band.darkened(0.07 * (i % 3)))
		"magie":
			put.call("orb", Vector3(0, 6.8, mz), 0.46)
			for i in 5:
				var a := i * TAU / 5
				p.star(Vector3(cos(a) * 0.85, 6.5 + sin(a * 2) * 0.2, mz + sin(a) * 0.85), 0.17, L.emblem, true)
			for s in [-1, 1]:
				for i in 8:
					var z := -2.4 + i * 0.68
					var q := Attacks.Pen.new(b, gl, Transform3D(Basis(Vector3.UP, s * PI / 2), _side(s, z, Models._top(z) - 0.32, 0.04)))
					q.star(Vector3.ZERO, 0.15, L.emblem if i % 2 else L.glow, true)
			put.call("moon", Vector3(0, 2.05, 4.75), 0.3, Vector3(0, PI / 2, 0))
		"abysses":
			var corals := [L.band, Color.html("ffb05a"), Color.html("f060a8")]
			for s in [-1, 1]:
				for i in 8:
					var z := -2.5 + i * 0.72
					var y := 0.2 + Models.hash3(z, i, 9.0) * 0.4
					for k in 3:
						p.cyl(_side(s, z + (k - 1) * 0.1, y + 0.05 * k, 0.09), 0.05, 0.07, 0.32, corals[i % 3], Vector3((k - 1) * 0.6, 0, -s * 0.9))
					p.ball(_side(s, z + 0.32, y + 0.2, 0.0), 0.09, white)
				put.call("shell", Vector3(s * 0.75, _rail(-2.8, qd) + 0.15, -2.8), 0.26)
			for z in zs:
				for k in 5:
					p.box(Vector3(-1.1 + k * 0.55, 3.55, z + 0.2), Vector3(0.1, 0.5 + Models.hash3(k, z, 3.0) * 0.4, 0.05), Color.html("3cb87c"), Vector3(0, 0, 0.1 * (k - 2)))
			put.call("octopus", Vector3(0, 6.2, mz), 0.42)
		"festin":
			# sausages along the rails, cheeses on deck, a cake on the mast, tomatoes on the yards
			for s in [-1, 1]:
				for i in 8:
					var z := -2.3 + i * 0.66
					put.call("sausage", _side(s, z, Models._top(z) - 0.02 - 0.1 * (i % 2), 0.1), 0.24)
				put.call("slice", _side(s, 0.2, 0.42, 0.06), 0.34, Vector3(0, PI / 2, 0))
				put.call("slice", _side(s, -1.5, 0.42, 0.06), 0.3, Vector3(0, PI / 2, 0))
				p.cyl(Vector3(s * 0.7, Models.deck_y(-1.0) + 0.12, -1.0), 0.24, 0.24, 0.22, Color.html("ffcc3c"), Vector3.ZERO, false, 12)
			for z in zs:
				for s in [-1, 1]:
					put.call("tomato", Vector3(s * 1.4, 3.86, z + 0.14), 0.2)
			put.call("cake", Vector3(0, 6.35, mz), 0.45)
			p.ball(Vector3(0, 1.7, 4.0), 0.75, L.blade, Vector3(0.24, 0.24, 1.2), false, Vector3(-0.28, 0, 0))
		"cirque":
			# a striped big top over the crow's nest, bunting, balls and stars
			for i in 10:
				var a := i * TAU / 10
				p.ball(Vector3(cos(a) * 0.36, 5.05, mz + sin(a) * 0.36), 0.22, L.hull if i % 2 else white, Vector3(0.75, 1.6, 0.75), false, Vector3(sin(a) * 0.5, 0, -cos(a) * -0.5))
			p.cyl(Vector3(0, 5.55, mz), 0.03, 0.45, 0.65, L.band)
			p.ball(Vector3(0, 6.35, mz), 0.2, L.band)
			for s in [-1, 1]:
				for i in 11:
					var z := -2.6 + i * 0.52
					p.cyl(_side(s, z, _rail(z, qd) - 0.16, 0.06), 0.15, 0.0, 0.3, [L.trim, L.band, white][i % 3], Vector3.ZERO, false, 4)
				for i in 3:
					var q := Attacks.Pen.new(b, gl, Transform3D(Basis(Vector3.UP, s * PI / 2), _side(s, -1.7 + i * 1.5, 0.36, 0.05)))
					q.star(Vector3.ZERO, 0.24, L.band)
			for z in zs:
				for s in [-1, 1]:
					put.call("jball", Vector3(s * 1.42, 3.86, z + 0.14), 0.19)
			put.call("beachball", Vector3(0.6, Models.deck_y(2.1) + 0.27, 2.1), 0.27)
			p.ball(Vector3(0, 1.25, 3.55), 0.28, L.hull)
		"viking":
			# round shields along the rails, a dragon's head at the bow, its tail astern
			var paint := [L.flag, L.band, L.trim, white]
			for s in [-1, 1]:
				for i in 8:
					var z := -2.35 + i * 0.6
					var at := _side(s, z, Models._top(z) + 0.02, 0.06)
					p.cyl(at, 0.27, 0.27, 0.08, paint[i % 4], Vector3(0, 0, PI / 2), false, 12)
					p.ring(at, 0.25, 0.04, L.wood, Vector3(0, 0, PI / 2))
					p.ball(at + Vector3(s * 0.05, 0, 0), 0.08, L.iron)
			for i in 6:
				p.ball(Vector3(0, 1.15 + i * 0.27, 3.4 + sin(i * 0.6) * 0.28), 0.25 - i * 0.015, L.hull.darkened(0.06 * (i % 2)))
				p.cyl(Vector3(0, 1.25 + i * 0.27, 3.2 + sin(i * 0.6) * 0.28), 0.0, 0.08, 0.22, L.trim, Vector3(-1.0, 0, 0))
			p.ball(Vector3(0, 2.72, 3.72), 0.28, L.hull, Vector3(0.9, 0.85, 1.4))
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.17, 2.85, 3.75), 0.08, L.glow, Vector3.ONE, true)
				p.cyl(Vector3(s * 0.15, 2.98, 3.45), 0.0, 0.07, 0.3, L.trim, Vector3(-0.8, 0, -s * 0.3))
				p.cyl(Vector3(s * 0.09, 2.52, 3.98), 0.04, 0.0, 0.14, white)
			for i in 4:
				p.ball(Vector3(0, _rail(-2.9, qd) + 0.1 + i * 0.25, -2.95 - sin(i * 0.9) * 0.2), 0.2 - i * 0.035, L.hull)
			put.call("axe", Vector3(0, 6.3, mz), 0.42)
		"bonbon":
			# candy canes along the rails, icing that drips, lollipops for mastheads
			for s in [-1, 1]:
				for i in 10:
					var z := -2.6 + i * 0.6
					var h := 0.16 + 0.16 * (i % 2)
					p.ball(_side(s, z, Models._top(z) - 0.02 - h / 2, 0.01), 0.18, white, Vector3(0.45, 1.0 + h * 2.0, 1.0))
					if i % 2:
						for k in 4:
							p.cyl(Vector3(s * Models._half_w(z) * 0.95, _rail(z, qd) + k * 0.11, z), 0.06, 0.06, 0.11, L.blade if k % 2 else white)
						p.ball(Vector3(s * Models._half_w(z) * 0.95, _rail(z, qd) + 0.46, z), 0.12, [L.trim, L.glow, L.iron][i / 2 % 3])
				for i in 5:
					p.ball(_side(s, -2.0 + i * 1.0, 0.3, 0.02), 0.12, [L.trim, L.glow, L.blade, L.iron, white][i], Vector3(0.5, 1, 1))
			for z in zs:
				var top := 6.0 if z == mz else 5.4
				put.call("lolly", Vector3(0, top + 0.45, z), 0.45)
				for k in 8:
					p.ring(Vector3(0, 1.4 + k * 0.32, z), 0.12, 0.045, white, Vector3(0.35, 0, 0))
			put.call("cupcake", Vector3(0.6, Models.deck_y(2.2) + 0.25, 2.2), 0.26)
			put.call("donut", Vector3(0, 1.75, 4.2), 0.32, Vector3(-0.3, 0, 0))
		"pharaon":
			# a sun over the mast, obelisks astern, gold bands and scarabs, a sphinx at the bow
			put.call("sun", Vector3(0, 6.55, mz), 0.55)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.72, _rail(-2.75, qd) + 0.4, -2.75), 0.09, 0.15, 0.9, L.sail, Vector3.ZERO, false, 4)
				p.cyl(Vector3(s * 0.72, _rail(-2.75, qd) + 0.95, -2.75), 0.0, 0.1, 0.22, L.blade, Vector3.ZERO, false, 4)
				for i in 6:
					var z := -2.2 + i * 0.86
					if i % 2:
						put.call("scarab", _side(s, z, 0.38, 0.05), 0.2, Vector3(-PI / 2, 0, -s * PI / 2))
					else:
						p.cyl(_side(s, z, 0.38, 0.02), 0.17, 0.17, 0.08, L.blade, Vector3(0, 0, PI / 2), false, 12)
						p.ball(_side(s, z, 0.38, 0.06), 0.1, L.trim)
			for z in zs:
				for k in 5:
					p.ring(Vector3(0, 1.5 + k * 0.5, z), 0.12, 0.045, L.trim if k % 2 else L.band)
			p.ball(Vector3(0, 1.62, 3.5), 0.3, L.blade)
			p.box(Vector3(0, 1.5, 3.38), Vector3(0.66, 0.6, 0.22), L.band)
			for s in [-1, 1]:
				p.box(Vector3(s * 0.24, 1.42, 3.42), Vector3(0.09, 0.44, 0.25), L.blade)
				p.ball(Vector3(s * 0.1, 1.68, 3.77), 0.05, Color.html("2a2c50"))
			p.cyl(Vector3(0, 1.32, 3.74), 0.05, 0.03, 0.25, L.band)
		"samourai":
			# a curved roof over the stern, red lanterns on the yards, blossoms
			var ry := _rail(-2.2, qd) + 1.15
			for k in 2:
				var w := 1.15 - k * 0.45
				p.cyl(Vector3(0, ry + k * 0.38, -2.25), 0.3 - k * 0.15, w * 0.95, 0.32, L.hull, Vector3(0, PI / 4, 0), false, 4)
				for c in 4:
					var a := c * PI / 2 + PI / 4
					p.ball(Vector3(sin(a) * w * 0.94, ry + k * 0.38 - 0.08, -2.25 + cos(a) * w * 0.94), 0.11, L.trim)
			p.ball(Vector3(0, ry + 0.7, -2.25), 0.12, L.trim)
			for s in [-1, 1]:
				for z in [-1.75, -2.75]:
					p.cyl(Vector3(s * 0.6, ry - 0.6, z), 0.05, 0.05, 1.1, L.hull)
			for z in zs:
				for s in [-1, 1]:
					put.call("lantern", Vector3(s * 1.2, 3.5, z + 0.3), 0.24)
			for s in [-1, 1]:
				for i in 7:
					var z := -1.4 + i * 0.62
					var at := _side(s, z, 0.42 + 0.12 * sin(i * 2.0), 0.05)
					for k in 5:
						p.ball(at + Vector3(0, cos(k * TAU / 5), sin(k * TAU / 5)) * 0.1, 0.075, L.sail2, Vector3(0.5, 1, 1))
					p.ball(at + Vector3(s * 0.03, 0, 0), 0.05, L.trim)
			put.call("shuriken", Vector3(0, 6.5, mz), 0.38)
		"vapeur":
			# brass chimneys that smoke, turning wheels on the sides, pipes
			for s in [-1, 1]:
				var z := -1.05
				var y0 := Models.deck_y(z)
				p.cyl(Vector3(s * 0.62, y0 + 0.75, z), 0.17, 0.2, 1.5, L.iron)
				p.ring(Vector3(s * 0.62, y0 + 1.5, z), 0.18, 0.06, L.band)
				p.ring(Vector3(s * 0.62, y0 + 0.6, z), 0.19, 0.05, L.band)
				for k in 3:
					p.ball(Vector3(s * 0.62 + k * 0.05, y0 + 1.75 + k * 0.32, z - k * 0.22), 0.2 + k * 0.07, white)
				put.call("gear", _side(s, -0.45, 0.5, 0.12), 0.58, Vector3(0, PI / 2, 0))
				put.call("gear", _side(s, 0.75, 0.6, 0.1), 0.36, Vector3(0, PI / 2, 0.3))
				put.call("gear", _side(s, -1.75, 0.6, 0.1), 0.32, Vector3(0, PI / 2, 0.2))
				for i in 8:
					p.ball(_side(s, -2.6 + i * 0.7, Models._top(-2.6 + i * 0.7) - 0.18, 0.02), 0.06, L.band)
			put.call("coil", Vector3(0, 6.25, mz), 0.36)
			p.cyl(Vector3(0, 1.3, 3.6), 0.3, 0.06, 0.7, L.band, Vector3(-PI / 2 - 0.2, 0, 0))
			p.ball(Vector3(0, 1.36, 3.92), 0.24, L.glow, Vector3(1, 1, 0.5), true)
		"squelette":
			# ribs around the hull, a great skull at the bow, crossed bones on the yards
			for s in [-1, 1]:
				for i in 8:
					var z := -2.4 + i * 0.66
					var last := Vector3.ZERO
					for k in 5:
						var y := lerpf(0.05, Models._top(z) + 0.36, k / 4.0)
						var at := _side(s, z, y, 0.1 - absf(k - 2) * 0.03)
						if k:
							p.cyl((at + last) / 2, 0.085, 0.085, at.distance_to(last) + 0.05, L.band, Vector3(0, 0, -(at.x - last.x) / (at.y - last.y)))
						last = at
					p.ball(last, 0.12, L.band)
			put.call("skull", Vector3(0, 1.62, 3.45), 0.52)
			for z in zs:
				for s in [-1, 1]:
					put.call("bone", Vector3(s * 1.2, 3.88, z + 0.16), 0.38, Vector3(0, PI / 2, 0))
			put.call("skull", Vector3(0, 6.35, mz), 0.36)
		"fantome":
			# little ghosts around the masts, torn veils under the yards, green lights
			for i in 5:
				var a := i * TAU / 5
				put.call("ghost", Vector3(cos(a) * 0.95, 4.9 + sin(a * 2.0) * 0.5, mz + sin(a) * 0.95), 0.27, Vector3(0, -a, 0))
			for z in zs:
				for k in 6:
					var h := 0.3 + Models.hash3(k, z, 3.0) * 0.5
					p.cyl(Vector3(-1.15 + k * 0.46, 2.0 - h / 2, z + 0.16), 0.15, 0.0, h, L.sail, Vector3.ZERO, false, 4)
			for s in [-1, 1]:
				for i in 6:
					var z := -2.3 + i * 0.9
					put.call("wisp", Vector3(s * Models._half_w(z) * 0.95, _rail(z, qd) + 0.22, z), 0.17, Vector3(-PI / 2, 0, 0))
				for i in 6:
					p.ring(_side(s, -1.9 + i * 0.75, Models._top(-1.9 + i * 0.75) - 0.32, 0.03), 0.17, 0.04, L.iron, Vector3(0, 0, PI / 2 + 0.3 * (i % 2)))
			put.call("pumpkin", Vector3(0, 1.5, 3.5), 0.4)
			put.call("pumpkin", Vector3(0.6, Models.deck_y(2.0) + 0.2, 2.0), 0.24)
		"orage":
			# a storm over the masthead, lightning along the hull, rods at the ends of the yards
			for c in [[0, 0.1, 0, 0.55], [-0.6, 0, 0.1, 0.42], [0.62, 0, -0.1, 0.44], [0.2, 0.05, 0.5, 0.4], [-0.2, 0.05, -0.5, 0.4]]:
				p.ball(Vector3(c[0], 6.35 + c[1], mz + c[2]), c[3], Color.html("a4b4e4"))
			for s in [-1, 1]:
				put.call("zap", Vector3(s * 0.45, 5.6, mz), 0.42, X)
				for i in 4:
					put.call("bolt", _side(s, -1.9 + i * 1.25, 0.5, 0.06), 0.5, Vector3(0, 0, PI / 2))
			for z in zs:
				for s in [-1, 1]:
					p.cyl(Vector3(s * 1.42, 4.05, z + 0.14), 0.03, 0.05, 0.5, L.band)
					p.ball(Vector3(s * 1.42, 4.35, z + 0.14), 0.13, L.glow, Vector3.ONE, true)
			put.call("bolt", Vector3(0, 1.75, 4.1), 0.7, Vector3(-0.3, 0, 0))
		"cosmos":
			# planets round the mast, stars on the hull, rocket engines astern
			put.call("planet", Vector3(0, 6.55, mz), 0.42)
			for i in 3:
				var a := i * TAU / 3 + 0.5
				p.ball(Vector3(cos(a) * 1.05, 6.1 + i * 0.25, mz + sin(a) * 1.05), 0.17 + 0.04 * i, [L.glow, L.emblem, L.trail][i])
			for s in [-1, 1]:
				for i in 7:
					var z := -2.3 + i * 0.75
					var q := Attacks.Pen.new(b, gl, Transform3D(Basis(Vector3.UP, s * PI / 2), _side(s, z, 0.3 + 0.32 * Models.hash3(i, s, 4.0), 0.05)))
					q.star(Vector3.ZERO, 0.11 + 0.08 * (i % 2), L.emblem if i % 2 else white, true)
				p.cyl(Vector3(s * 0.55, 0.55, -3.05), 0.24, 0.32, 0.7, L.iron, X)
				p.cyl(Vector3(s * 0.55, 0.55, -3.65), 0.24, 0.0, 0.8, L.glow, X, true)
				p.box(Vector3(s * 1.05, 0.95, -2.7), Vector3(0.1, 0.75, 0.7), L.trim, Vector3(0.5, 0, -s * 0.5))
			for z in zs:
				for s in [-1, 1]:
					p.ball(Vector3(s * 1.42, 3.86, z + 0.14), 0.15, L.trim, Vector3.ONE, true)
			put.call("comet", Vector3(0, 1.95, 4.7), 0.36)
		"or":
			# a crown on the mast, heaps of coins on deck, rubies along the hull
			put.call("crown", Vector3(0, 6.4, mz), 0.55)
			for s in [-1, 1]:
				for i in 7:
					var z := -2.3 + i * 0.78
					p.ball(_side(s, z, 0.42, 0.02), 0.15, L.trim if i % 2 else Color.html("3c7cf0"), Vector3(0.5, 1, 1))
					p.ring(_side(s, z, 0.42, 0.03), 0.17, 0.045, L.band, Vector3(0, 0, PI / 2))
					p.ball(Vector3(s * Models._half_w(z) * 0.95, _rail(z, qd) + 0.08, z), 0.12, L.band)
				for i in 9:
					put.call("coin", Vector3(s * (0.55 + 0.14 * sin(i * 2.0)), Models.deck_y(2.1) + 0.05 + i * 0.035, 2.1 + 0.2 * cos(i * 2.6)), 0.15, Vector3(PI / 2 + 0.3 * sin(i), 0, 0.3 * cos(i)))
				put.call("ingot", Vector3(s * 0.7, Models.deck_y(-1.1) + 0.12, -1.1), 0.24)
			put.call("chest", Vector3(0, _rail(-2.75, qd) + 0.12, -2.65), 0.3, Vector3(0, PI, 0))
			for z in zs:
				for s in [-1, 1]:
					p.ball(Vector3(s * 1.42, 3.86, z + 0.14), 0.17, L.trim)
			put.call("star", Vector3(0, 1.95, 4.75), 0.32)
		"emeraude":
			# the whole ship is cut in emerald: crystals burst from the hull, the bow and the masts
			for s in [-1, 1]:
				for i in 9:
					var z := -2.6 + i * 0.6
					var h := 0.45 + 0.35 * Models.hash3(i, s, 6.0)
					p.crystal(_side(s, z, Models._top(z) - 0.15, -0.05), 0.14, h, L.hull.lightened(0.12 * (i % 3)), Vector3(0.25 * sin(i * 2.0), 0, -s * 0.75), i % 3 == 0)
					p.gem(_side(s, z + 0.3, 0.32, 0.02), 0.13, 0.12, L.glow, Vector3(0, 0, -s * PI / 2), true)
				for i in 3:
					p.crystal(Vector3(s * (0.35 + i * 0.25), _rail(-2.8, qd) - 0.1, -2.8), 0.15, 1.15 - i * 0.28, L.blade if i % 2 else L.hull, Vector3(-0.2, 0, -s * (0.1 + i * 0.22)))
			for i in 7:
				var d := i - 3
				p.crystal(Vector3(d * 0.09, 1.1, 3.25), 0.13, 1.35 - absf(d) * 0.24, L.blade if i % 2 else L.hull.lightened(0.15), Vector3(0.85, 0, -d * 0.24))
			for z in zs:
				var top := 6.0 if z == mz else 5.4
				for i in 5:
					var a := i * TAU / 5
					p.crystal(Vector3(cos(a) * 0.08, top - 0.15, z + sin(a) * 0.08), 0.09, 0.6, L.hull.lightened(0.2), Vector3(sin(a) * 0.6, 0, -cos(a) * 0.6))
				for s in [-1, 1]:
					put.call("emerald", Vector3(s * 1.42, 3.92, z + 0.14), 0.24)
			# the great emerald floating over the mast, small ones turning about it
			put.call("emerald", Vector3(0, 7.1, mz), 0.62)
			for i in 6:
				var a := i * TAU / 6
				p.gem(Vector3(cos(a) * 1.05, 6.8 + 0.15 * sin(a * 2.0), mz + sin(a) * 1.05), 0.13, 0.3, L.glow, Vector3.ZERO, true)
