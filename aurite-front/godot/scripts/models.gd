class_name Models
extends RefCounted
## Low-poly models built from primitives, baked into one vertex-coloured mesh per moving part.
## Vertex colour alpha: 1 = lit, 0 = unlit (glow), in between = lit plus some glow.
## Premium look (see gfx.gd for the graphics levels): boxes get rounded edges, round cylinders shade smooth,
## and UV carries two baked darkenings: UV.x = crease shadow from nearby parts and the ground, UV.y = each part's
## soft bottom-to-top gradient. Meshes without UV (terrain, decor) read 0 and stay as they are.

const GFX := preload("res://scripts/gfx.gd")

static var material: ShaderMaterial
static var ghost_ok: StandardMaterial3D
static var ghost_bad: StandardMaterial3D
static var cache := {}
## Faction hull materials for units (see Builder.hull). Parts thinner than ACCENT_MAX keep the full team colour.
static var HULL := {"ashen": lit("4b4442"), "vanguard": lit("8894a0"), "choir": lit("5d594d")}
const ACCENT_MAX := 0.07
const PAINT_TOP := 0.45
const PAINT_SIDE := 0.15

const LIT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, %SPEC%;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
global uniform vec2 af_map;
uniform float fog_on = 1.0;
%LOOK%
void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = mix(1.0, texture(fog_tex, wp.xz / af_map).r, fog_on);
	float sh = look_shade(wp, normalize(wn), fog_on, TIME);
	ALBEDO = look_paint(COLOR.rgb, UV) * COLOR.a * f * sh;
	EMISSION = (COLOR.rgb * (1.0 - COLOR.a) + look_rim(NORMAL, VIEW, COLOR.rgb) * COLOR.a * fog_on) * f;
	look_spec(COLOR.a * f, ROUGHNESS, SPECULAR);
}
"""

## Same look as LIT_SHADER, but everything above cut_y (world height) is cut away and a hot seam glows at the cut.
## Used only while a building is being assembled or dismantled.
const CUT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, %SPEC%, cull_disabled;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
global uniform vec2 af_map;
uniform float fog_on = 1.0;
uniform float cut_y = 100.0;
%LOOK%
void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wp.y > cut_y) discard;
	float f = mix(1.0, texture(fog_tex, wp.xz / af_map).r, fog_on);
	float seam = 1.0 - smoothstep(0.0, 0.045, cut_y - wp.y);
	ALBEDO = mix(look_paint(COLOR.rgb, UV) * COLOR.a, vec3(0.0), seam * 0.6) * f * look_shade(wp, normalize(wn), fog_on, TIME);
	EMISSION = (COLOR.rgb * (1.0 - COLOR.a) + vec3(1.0, 0.5, 0.12) * seam * 0.85) * f;
	look_spec(COLOR.a * f, ROUGHNESS, SPECULAR);
}
"""
## Shared look for both lit shaders, pasted in place of %LOOK% (no include file, so nothing extra to export).
const LOOK := """
// Shared look for the lit low-poly materials (Models.LIT_SHADER and CUT_SHADER):
// hemisphere shading so faces turned down read darker, drifting cloud shadows, and a soft rim on silhouettes.
// `wn` is the world normal from vertex(); `amt` (fog_on) turns clouds and rim off for the build-menu icons.
varying vec3 wn;
void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
float look_shade(vec3 wp, vec3 n, float amt, float t) {
	float hemi = mix(0.74, 1.06, clamp(n.y * 0.5 + 0.5, 0.0, 1.0));
	vec2 q = wp.xz * 0.075 + vec2(t * 0.022, t * 0.013);
	float c = sin(q.x * 1.7 + sin(q.y * 1.3) * 1.6) * sin(q.y * 1.9 + sin(q.x * 0.8) * 1.4);
	float cloud = 1.0 - amt * 0.13 * smoothstep(-0.1, 0.8, c);
	return hemi * cloud;
}
vec3 look_rim(vec3 n_view, vec3 v_view, vec3 base) {
	float r = pow(1.0 - clamp(dot(n_view, v_view), 0.0, 1.0), 3.0);
	return (vec3(1.0, 0.86, 0.66) * 0.10 + base * 0.12) * r;
}
// premium look: baked crease shadow (uv.x) and part gradient (uv.y), and a soft sheen that lights rounded edges
vec3 look_paint(vec3 c, vec2 uv) {
	// calmer paint: a little less saturation and lifted blacks, so team colour and aurite are the strong accents
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, 0.95) * 0.97 + 0.012;
	return c * (1.0 - uv.x) * (1.0 - uv.y);
}
void look_spec(float lit, inout float rough, inout float spec) {
	rough = 0.55; spec = 0.34 * lit;
}
"""

static var cut_shader: Shader
static var fog_texture: Texture2D

## Shader source with the shared look functions filled in.
static func shader_code(src: String) -> String:
	if GFX.clean:
		return src.replace("%LOOK%", CLEAN_LOOK).replace("%SPEC%", "specular_schlick_ggx").replace("texture(fog_tex, wp.xz / af_map).r", "look_fog(texture(fog_tex, wp.xz / af_map).r)")
	return src.replace("%LOOK%", LOOK).replace("%SPEC%", "specular_schlick_ggx")

## Clean look (GFX.clean, after Tether Rally): no cloud drift or rim, a flatter hemisphere, fog of war only veils
## (never blackens) what is under it, and soft matte paint: a lighter crease shadow and part gradient, little shine.
const CLEAN_LOOK := """
varying vec3 wn;
void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
float look_fog(float f) { return mix(0.62, 1.0, f); }
float look_shade(vec3 wp, vec3 n, float amt, float t) {
	return mix(0.88, 1.02, clamp(n.y * 0.5 + 0.5, 0.0, 1.0));
}
vec3 look_rim(vec3 n_view, vec3 v_view, vec3 base) { return vec3(0.0); }
vec3 look_paint(vec3 c, vec2 uv) {
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, 0.93) * 0.92 + 0.05;
	return c * (1.0 - uv.x * 0.6) * (1.0 - uv.y * 0.6);
}
void look_spec(float lit, inout float rough, inout float spec) {
	rough = 0.8; spec = 0.16 * lit;
}
"""

static func cut_material() -> ShaderMaterial:
	if cut_shader == null:
		cut_shader = Shader.new(); cut_shader.code = shader_code(CUT_SHADER)
	var m := ShaderMaterial.new(); m.shader = cut_shader
	m.set_shader_parameter("fog_tex", fog_texture)
	m.set_shader_parameter("fog_on", material.get_shader_parameter("fog_on") if material.get_shader_parameter("fog_on") != null else 1.0)
	return m

## Builds the shared materials for the current graphics level. Call again after changing GFX.level: it also empties
## the model cache, since cached meshes were built for the old level.
static func init_materials(fog_tex: Texture2D) -> void:
	var sh := Shader.new(); sh.code = shader_code(LIT_SHADER)
	fog_texture = fog_tex; cut_shader = null; cache.clear(); _pal.clear()
	for f in CLEAN_HULL: HULL[f] = lit(CLEAN_HULL[f] if GFX.clean else {"ashen": "4b4442", "vanguard": "8894a0", "choir": "5d594d"}[f])
	material = ShaderMaterial.new(); material.shader = sh
	material.set_shader_parameter("fog_tex", fog_tex)
	ghost_ok = _ghost_mat(Color(0.5, 0.84, 0.56, 0.45))
	ghost_bad = _ghost_mat(Color(1, 0.35, 0.32, 0.5))

static func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.no_depth_test = false
	return m

# ---------------- colours ----------------
static func lit(hex: String, glow := 0.0) -> Color:
	var c := Color(hex).srgb_to_linear(); c.a = 1.0 - glow; return c
static func unlit(hex: String) -> Color:
	var c := Color(hex).srgb_to_linear(); c.a = 0.0; return c

static var MAT := {
	"conc": lit("6b7176"), "metal": lit("8d949a"), "metal2": lit("6f777d"), "dark": lit("2b2f31"), "tire": lit("1f2223"),
	"olive": lit("5f6b4a"), "olive2": lit("4c573a"), "gold": lit("d8b840"), "goldGlow": lit("f2c443", 0.25), "glass": lit("24343f"),
	"skin": lit("d6a079"), "white": lit("e6ebe8"), "green": unlit("6fe08a"), "harv": lit("c9a227"), "cyan": unlit("78ebff"),
	"redLight": unlit("ff4a42"), "wall": lit("7d8378"), "wall2": lit("656b61"), "rock": lit("8a8174"),
	"ashM": lit("4a4644"), "ashM2": lit("353231"), "iron": lit("756c64"), "rust": lit("8f5a3a"), "brick": lit("8a4e3a"), "timber": lit("7d6040"), "ashC": lit("55524f"), "arc": unlit("b88cff"), "orange": lit("d9772b"),
	"rotor": lit("1c1e1f"), "hmark": lit("e6e2d0"), "glowC": unlit("9ff3ff"),
	"heal": unlit("8af5a4"), "fire": unlit("ffa040"), "arcF": unlit("d9c2ff"), "flash": unlit("fff0a0"),
	"stone": lit("6a675a"), "stone2": lit("4b493f"), "earthC": lit("5c5547"), "moss": lit("46603a"), "earth": lit("6e5a42"), "robe": lit("343a31"),
	"cryst": lit("7dffa0", 0.55), "crystD": lit("3fbf68", 0.3), "glowG": unlit("8dffad"), "bone": lit("c9c2aa"),
	"winLit": lit("ffd890", 0.55), "sandbag": lit("a8946a"), "pipe": lit("7b868c"), "scaf": lit("d9a92e"), "stripe": lit("26292a"), "tank": lit("b8bdb8"),
}

## Premium palette (phase 5, faction polish): the near-black metals, pads and concrete are lifted so bases read as
## painted material instead of black holes, mostly for the Ashen Pact and the Choir's earth pads. Keys are MAT names.
const PREMIUM_PAL := {
	"dark": "43474c", "tire": "2b2e30", "rotor": "2b2e30", "stripe": "33373a", "metal2": "79818a", "conc": "7d8388",
	"ashM": "655d5a", "ashM2": "524b48", "ashC": "6c6763", "iron": "7d746b",
	"stone2": "5a584e", "earthC": "6c6556", "robe": "434a40", "glass": "2f4352",
}
## Clean look (GFX.clean): softer, lighter paints on top of PREMIUM_PAL, so bases and vehicles read as soft painted
## material, never near-black. Team colours and lights are left alone.
const CLEAN_PAL := {
	"dark": "5d636a", "tire": "3d4144", "rotor": "3d4144", "stripe": "4b5056", "metal": "a6adb2", "metal2": "8f979d",
	"conc": "9ca2a5", "ashM": "80776f", "ashM2": "6c635d", "ashC": "898279", "iron": "988e83", "stone2": "75725f",
	"earthC": "8a8170", "robe": "5e665a", "glass": "4d6878", "olive": "7a8762", "olive2": "687553", "wall": "989e93",
	"wall2": "83897e", "stone": "8a8774", "earth": "8d785b", "rust": "a46e4b", "brick": "a0614b", "timber": "977852",
}
const CLEAN_HULL := {"ashen": "6c625d", "vanguard": "9ba7b3", "choir": "7d7767"}
static var _pal := {}

## A MAT colour as the premium look draws it (the darkest paints are lifted).
static func pal(c: Color) -> Color:
	if _pal.is_empty():
		var P: Dictionary = PREMIUM_PAL.duplicate()
		if GFX.clean: P.merge(CLEAN_PAL, true)
		for k in P:
			var src: Color = MAT[k]; var dst := lit(P[k]); dst.a = src.a
			_pal[src] = dst
	return _pal.get(c, c)

# ---------------- geometry primitives (unit sized, centred) ----------------
static var _ico_v: Array = []
static var _ico_f: Array = []

static func _ico() -> void:
	if _ico_v.size(): return
	var t := (1.0 + sqrt(5.0)) / 2.0
	for v in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		_ico_v.append(Vector3(v[0], v[1], v[2]).normalized())
	_ico_f = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]

## Returns an array of triangles [a, b, c] in unit space plus an inside point for orientation.
static func prim_tris(kind: String, p: Dictionary = {}) -> Array:
	var tris: Array = []
	match kind:
		"box":
			var c := [Vector3(-.5, -.5, -.5), Vector3(.5, -.5, -.5), Vector3(.5, .5, -.5), Vector3(-.5, .5, -.5), Vector3(-.5, -.5, .5), Vector3(.5, -.5, .5), Vector3(.5, .5, .5), Vector3(-.5, .5, .5)]
			for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
				tris.append([c[f[0]], c[f[1]], c[f[2]]]); tris.append([c[f[0]], c[f[2]], c[f[3]]])
		"cyl":
			var rt: float = p.rt; var seg: int = p.seg
			for i in seg:
				var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
				var b0 := Vector3(sin(a0), -.5, cos(a0)); var b1 := Vector3(sin(a1), -.5, cos(a1))
				var t0 := Vector3(sin(a0) * rt, .5, cos(a0) * rt); var t1 := Vector3(sin(a1) * rt, .5, cos(a1) * rt)
				tris.append([b0, b1, t1]); tris.append([b0, t1, t0])
				if rt > 0.0001: tris.append([Vector3(0, .5, 0), t0, t1])
				tris.append([Vector3(0, -.5, 0), b0, b1])
		"cone":
			var seg: int = p.seg
			for i in seg:
				var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
				var b0 := Vector3(sin(a0), -.5, cos(a0)); var b1 := Vector3(sin(a1), -.5, cos(a1))
				tris.append([b0, b1, Vector3(0, .5, 0)]); tris.append([Vector3(0, -.5, 0), b0, b1])
		"ico":
			_ico()
			for f in _ico_f: tris.append([_ico_v[f[0]], _ico_v[f[1]], _ico_v[f[2]]])
		"oct":
			var v := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
			for a in [0, 1]:
				for b in [2, 3]:
					for c in [4, 5]: tris.append([v[a], v[b], v[c]])
		"prism":
			var v := [Vector3(-.5, 0, -.5), Vector3(-.5, 0, .5), Vector3(-.5, 1, 0), Vector3(.5, 0, -.5), Vector3(.5, 0, .5), Vector3(.5, 1, 0)]
			var ix := [0, 1, 2, 3, 5, 4, 1, 4, 5, 1, 5, 2, 0, 2, 5, 0, 5, 3, 0, 3, 4, 0, 4, 1]
			for i in range(0, ix.size(), 3): tris.append([v[ix[i]], v[ix[i + 1]], v[ix[i + 2]]])
	return tris

static func prim_center(kind: String) -> Vector3:
	return Vector3(0, 0.45, 0) if kind == "prism" else Vector3.ZERO

## Half-size of a primitive in unit space around prim_box_center: what the crease shadow bake treats it as.
static func prim_ext(kind: String) -> Vector3:
	match kind:
		"ico", "oct": return Vector3.ONE
		"cyl", "cone": return Vector3(1, .5, 1)
	return Vector3(.5, .5, .5)

static func prim_box_center(kind: String) -> Vector3:
	return Vector3(0, 0.5, 0) if kind == "prism" else Vector3.ZERO

## A unit box with rounded (chamfered) edges, c = chamfer per axis in unit space (at most 0.25).
## Triangles are [a, b, c, na, nb, nc]: each vertex keeps the normal of the face it sits on, so the chamfer strips
## shade like a smooth rounded edge and catch a thin highlight.
static func bevel_box(c: Vector3) -> Array:
	var out: Array = []
	var h := Vector3(.5, .5, .5); var i := h - c
	# vertex of corner (sx, sy, sz) lying on the face of axis ax
	var vx := func(sx: float, sy: float, sz: float, ax: int) -> Vector3:
		match ax:
			0: return Vector3(sx * h.x, sy * i.y, sz * i.z)
			1: return Vector3(sx * i.x, sy * h.y, sz * i.z)
		return Vector3(sx * i.x, sy * i.y, sz * h.z)
	var nx := func(sx: float, sy: float, sz: float, ax: int) -> Vector3:
		return [Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz)][ax]
	var S := [-1.0, 1.0]
	# six faces
	for ax in 3:
		for sg in S:
			var q: Array = []
			for uv in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var co := [0.0, 0.0, 0.0]; co[ax] = sg; co[(ax + 1) % 3] = uv[0]; co[(ax + 2) % 3] = uv[1]
				q.append(vx.call(co[0], co[1], co[2], ax))
			var n: Vector3 = nx.call(sg, sg, sg, ax)
			out.append([q[0], q[1], q[2], n, n, n]); out.append([q[0], q[2], q[3], n, n, n])
	# twelve edge strips, between the faces of axes a1 and a2, running along axis ax
	for ax in 3:
		var a1 := (ax + 1) % 3; var a2 := (ax + 2) % 3
		for s1 in S:
			for s2 in S:
				var co0 := [0.0, 0.0, 0.0]; co0[ax] = -1.0; co0[a1] = s1; co0[a2] = s2
				var co1 := co0.duplicate(); co1[ax] = 1.0
				var p0: Vector3 = vx.call(co0[0], co0[1], co0[2], a1); var p1: Vector3 = vx.call(co1[0], co1[1], co1[2], a1)
				var p2: Vector3 = vx.call(co1[0], co1[1], co1[2], a2); var p3: Vector3 = vx.call(co0[0], co0[1], co0[2], a2)
				var n1: Vector3 = nx.call(s1, s1, s1, a1); var n2: Vector3 = nx.call(s2, s2, s2, a2)
				out.append([p0, p1, p2, n1, n1, n2]); out.append([p0, p2, p3, n1, n2, n2])
	# eight corners
	for sx in S:
		for sy in S:
			for sz in S:
				out.append([vx.call(sx, sy, sz, 0), vx.call(sx, sy, sz, 1), vx.call(sx, sy, sz, 2), Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz)])
	return out

## Option A preview (soft people): a box of size sc with every edge rounded by r (world units), smooth normals,
## in unit space as [a, b, c, na, nb, nc]. n is given as S * world normal so Builder.add's inverse-transpose lands it right.
static func round_box(sc: Vector3, r: float, seg := 6) -> Array:
	var h := sc / 2.0; r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.98)
	var inner := h - Vector3(r, r, r)
	var pt := func(p: Vector3) -> Array:
		var q := Vector3(clampf(p.x, -inner.x, inner.x), clampf(p.y, -inner.y, inner.y), clampf(p.z, -inner.z, inner.z))
		var d := p - q
		var n := d.normalized() if d.length() > 1e-6 else p.normalized()
		var w := q + n * r
		return [w / sc, n * sc]
	var out: Array = []
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var grid: Array = []
			for i in seg + 1:
				var row: Array = []
				for j in seg + 1:
					var co := [0.0, 0.0, 0.0]; co[ax] = sg
					co[(ax + 1) % 3] = -1.0 + 2.0 * i / seg; co[(ax + 2) % 3] = -1.0 + 2.0 * j / seg
					row.append(pt.call(Vector3(co[0] * h.x, co[1] * h.y, co[2] * h.z)))
				grid.append(row)
			for i in seg:
				for j in seg:
					var a: Array = grid[i][j]; var b: Array = grid[i + 1][j]; var c: Array = grid[i + 1][j + 1]; var d: Array = grid[i][j + 1]
					out.append([a[0], b[0], c[0], a[1], b[1], c[1]]); out.append([a[0], c[0], d[0], a[1], c[1], d[1]])
	return out

## Option A preview: a smooth sphere (unit radius) with normals, for heads and rounded parts.
static func smooth_sphere(seg := 14) -> Array:
	var out: Array = []
	for i in seg:
		for j in seg * 2:
			var p := func(a: int, b: int) -> Vector3:
				var th := PI * a / seg; var ph := TAU * b / (seg * 2)
				return Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var a: Vector3 = p.call(i, j); var b: Vector3 = p.call(i + 1, j); var c: Vector3 = p.call(i + 1, j + 1); var d: Vector3 = p.call(i, j + 1)
			out.append([a, b, c, a, b, c]); out.append([a, c, d, a, c, d])
	return out

## A unit cylinder (bottom radius 1, top radius rt) with smooth sides and flat caps, as [a, b, c, na, nb, nc].
static func smooth_cyl(rt: float, seg: int) -> Array:
	var out: Array = []
	for k in seg:
		var a0 := TAU * k / seg; var a1 := TAU * (k + 1) / seg
		var b0 := Vector3(sin(a0), -.5, cos(a0)); var b1 := Vector3(sin(a1), -.5, cos(a1))
		var t0 := Vector3(sin(a0) * rt, .5, cos(a0) * rt); var t1 := Vector3(sin(a1) * rt, .5, cos(a1) * rt)
		var n0 := Vector3(sin(a0), 1.0 - rt, cos(a0)).normalized(); var n1 := Vector3(sin(a1), 1.0 - rt, cos(a1)).normalized()
		out.append([b0, b1, t1, n0, n1, n1]); out.append([b0, t1, t0, n0, n1, n0])
		if rt > 0.0001: out.append([Vector3(0, .5, 0), t0, t1, Vector3.UP, Vector3.UP, Vector3.UP])
		out.append([Vector3(0, -.5, 0), b0, b1, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
	return out

# ---------------- builder ----------------
class Builder:
	var root := Node3D.new()
	## Node3D -> [verts, normals, colours, uvs (crease shadow, gradient), prim index per vertex (-1 = none)]
	var bufs := {}
	## Every primitive added: [part node, transform in the part, kind]. The crease shadow bake reads it in finish().
	var prims: Array = []
	var team := 0
	var tm: Dictionary
	var P: Dictionary
	var nshadow := {}  # nodes that should not cast shadows
	## Units only: large team-coloured parts take the faction's hull material, tinted by the team colour
	## (roofs more than sides), so team colour reads as paint and markings rather than the whole body.
	var unit := false
	var hull: Color
	var soft := 0.0   # option A preview: > 0 rounds every box by this radius and makes balls smooth

	func _init(t: int, fac: String) -> void:
		team = t
		var tc: Dictionary = D.TEAMC[t]
		tm = {"col": Color(tc.col).srgb_to_linear(), "dk": Color(tc.dk).srgb_to_linear()}
		var M: Dictionary = Models.MAT
		if fac == "ashen": P = {"metal": M.ashM, "metal2": M.ashM2, "conc": M.ashC, "gear": M.ashM2}
		elif fac == "choir": P = {"metal": M.stone, "metal2": M.stone2, "conc": M.earthC, "gear": M.moss}
		else: P = {"metal": M.metal, "metal2": M.metal2, "conc": M.conc, "gear": M.olive2}
		hull = Models.HULL.get(fac, Models.HULL.vanguard)

	func grp(par: Node3D, nm: String, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> Node3D:
		var g := Node3D.new(); g.name = nm
		g.transform = Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos)
		par.add_child(g)
		return g

	func buf(par: Node3D) -> Array:
		if not bufs.has(par): bufs[par] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array()]
		return bufs[par]

	func add(kind: String, prm: Dictionary, col: Color, par: Node3D, xf: Transform3D) -> void:
		var b: Array = buf(par)
		var ctr: Vector3 = xf * Models.prim_center(kind)
		var sc := xf.basis.get_scale()
		var smin := minf(sc.x, minf(sc.y, sc.z))
		var painted: bool = unit and col == tm.col and smin > Models.ACCENT_MAX
		col = Models.pal(col)
		# big team-coloured slabs on buildings (roofs, tanks) are toned toward the faction's metal, so the
		# base reads as painted metal with team colour, not as a field of pure red, blue or green
		if not unit and col == tm.col:
			var ss := [sc.x, sc.y, sc.z]; ss.sort()
			if ss[1] > 0.3: col = tm.col.lerp(P.metal, 0.35)
		# rounded boxes and smooth round cylinders; everything else stays faceted
		var tris: Array
		var bev := Models.GFX.bevel(smin)
		if soft > 0.0 and kind == "box":
			tris = Models.round_box(sc, soft)
		elif soft > 0.0 and kind == "ico":
			tris = Models.smooth_sphere()
		elif bev > 0.0 and kind == "box" and smin >= Models.GFX.bevel_min():
			tris = Models.bevel_box(Vector3(minf(bev / sc.x, .25), minf(bev / sc.y, .25), minf(bev / sc.z, .25)))
		elif bev > 0.0 and kind == "cyl" and int(prm.seg) >= Models.GFX.SMOOTH_SEG:
			tris = Models.smooth_cyl(prm.rt, maxi(prm.seg, Models.GFX.round_seg()))
		else:
			tris = Models.prim_tris(kind, prm)
		var nb := xf.basis.inverse().transposed()
		var pi := prims.size(); prims.append([par, xf, kind])
		# each part darkens softly towards its own bottom (tall parts more than flat ones)
		var y0 := INF; var y1 := -INF
		for tri in tris:
			for k in 3:
				var y: float = (xf * tri[k]).y; y0 = minf(y0, y); y1 = maxf(y1, y)
		var gk := 0.17 * clampf((y1 - y0) / 0.12, 0.0, 1.0) if y1 > y0 else 0.0
		for tri in tris:
			var a: Vector3 = xf * tri[0]; var bb: Vector3 = xf * tri[1]; var c: Vector3 = xf * tri[2]
			var n := (bb - a).cross(c - a)
			if n.length_squared() < 1e-12: continue
			n = n.normalized()
			var vn := [n, n, n]
			if tri.size() > 3:
				vn = [(nb * tri[3]).normalized(), (nb * tri[4]).normalized(), (nb * tri[5]).normalized()]
				if n.dot(vn[0] + vn[1] + vn[2]) < 0: n = -n; var tmp := bb; bb = c; c = tmp; var tn = vn[1]; vn[1] = vn[2]; vn[2] = tn
			elif n.dot((a + bb + c) / 3.0 - ctr) < 0:
				n = -n; var tmp := bb; bb = c; c = tmp; vn = [n, n, n]
			# Godot front faces are clockwise
			b[0].append(a); b[0].append(c); b[0].append(bb)
			b[1].append(vn[0]); b[1].append(vn[2]); b[1].append(vn[1])
			var fc := col
			if painted: fc = hull.lerp(tm.col, Models.PAINT_TOP if n.y > .6 else Models.PAINT_SIDE)
			for p in [a, c, bb]:
				b[2].append(fc); b[4].append(pi)
				b[3].append(Vector2(0, gk * (1.0 - (p.y - y0) / (y1 - y0)) if gk > 0.0 else 0.0))

	static func xf(sx: float, sy: float, sz: float, x: float, y: float, z: float, rot := Vector3.ZERO) -> Transform3D:
		return Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(sx, sy, sz)), Vector3(x, y, z))

	func box(c: Color, sx: float, sy: float, sz: float, x: float, y: float, z: float, par: Node3D, rot := Vector3.ZERO) -> void:
		add("box", {}, c, par, xf(sx, sy, sz, x, y, z, rot))
	func cyl(c: Color, rt: float, rb: float, h: float, seg: int, x: float, y: float, z: float, par: Node3D, rot := Vector3.ZERO) -> void:
		add("cyl", {"rt": rt / rb, "seg": seg}, c, par, xf(rb, h, rb, x, y, z, rot))
	func ico(c: Color, r: float, x: float, y: float, z: float, par: Node3D, sc := Vector3.ONE) -> void:
		add("ico", {}, c, par, xf(r * sc.x, r * sc.y, r * sc.z, x, y, z))
	func prism(c: Color, sx: float, sy: float, sz: float, x: float, y: float, z: float, par: Node3D) -> void:
		add("prism", {}, c, par, xf(sx, sy, sz, x, y, z))
	## A crystal: an octahedron with half-extents sx, sy, sz.
	func gem(c: Color, sx: float, sy: float, sz: float, x: float, y: float, z: float, par: Node3D, rot := Vector3.ZERO) -> void:
		add("oct", {}, c, par, xf(sx, sy, sz, x, y, z, rot))
	## A cluster of n crystals leaning out from (x, y, z), the tallest h high.
	func cluster(par: Node3D, x: float, y: float, z: float, n: int, h: float, sd: int, c := Color()) -> void:
		var col: Color = c if c != Color() else Models.MAT.cryst
		for k in n:
			var a := TAU * (k + sd * .37) / n + sd; var lean := .18 + .22 * fmod(k * .61 + sd * .3, 1.0)
			var hh := h * (1.0 - .45 * fmod(k * .37 + sd * .19, 1.0))
			var r := .045 * h / .4 + .01
			gem(col if k % 3 else Models.MAT.crystD, r, hh / 2, r, x + cos(a) * r * 1.2 + sin(lean) * cos(a) * hh * .25, y + hh * .42, z + sin(a) * r * 1.2 + sin(lean) * sin(a) * hh * .25, par, Vector3(sin(a) * lean, 0, -cos(a) * lean))
	func cone(c: Color, seg: int, sx: float, sy: float, sz: float, x: float, y: float, z: float, par: Node3D, rot := Vector3.ZERO) -> void:
		add("cone", {"seg": seg}, c, par, xf(sx, sy, sz, x, y, z, rot))
	func torus(c: Color, R: float, r: float, rs: int, ts: int, par: Node3D) -> void:
		var b: Array = buf(par)
		for j in ts:
			for i in rs:
				var pts: Array = []
				for q in [[j, i], [j + 1, i], [j + 1, i + 1], [j, i + 1]]:
					var u: float = TAU * q[0] / ts; var v: float = TAU * q[1] / rs
					pts.append(Vector3((R + r * cos(v)) * cos(u), (R + r * cos(v)) * sin(u), r * sin(v)))
				var um := TAU * (j + 0.5) / ts; var ctr := Vector3(R * cos(um), R * sin(um), 0)
				for tri in [[pts[0], pts[1], pts[2]], [pts[0], pts[2], pts[3]]]:
					var a: Vector3 = tri[0]; var bb: Vector3 = tri[1]; var cc: Vector3 = tri[2]
					var n := (bb - a).cross(cc - a).normalized()
					if n.dot((a + bb + cc) / 3.0 - ctr) < 0: n = -n; var tmp := bb; bb = cc; cc = tmp
					b[0].append(a); b[0].append(cc); b[0].append(bb)
					for k in 3: b[1].append(n); b[2].append(c); b[3].append(Vector2.ZERO); b[4].append(-1)

	## A single primitive that animates on its own: a named group at (x,y,z).
	func solo(nm: String, par: Node3D, x: float, y: float, z: float, rot := Vector3.ZERO) -> Node3D:
		return grp(par, nm, Vector3(x, y, z), rot)

	func flash_mesh(par: Node3D, x: float, y: float, z: float, s := 0.07, c := Color()) -> Node3D:
		var g := solo("flash", par, x, y, z)
		ico(c if c != Color() else Models.MAT.flash, s, 0, 0, 0, g)
		g.visible = false; nshadow[g] = true
		return g

	func rotor(par: Node3D, nm: String, x: float, y: float, z: float, ln: float, c = null, rot := Vector3.ZERO) -> Node3D:
		var g := grp(par, nm, Vector3(x, y, z), rot)
		var col: Color = c if c != null else Models.MAT.rotor
		box(col, ln, .012, .05, 0, 0, 0, g); box(col, .05, .012, ln, 0, 0, 0, g)
		nshadow[g] = true
		return g

	# ---- detail kit for buildings ----
	var nfan := 0
	var nlt := 0
	func pipe(c: Color, a: Vector3, b: Vector3, rad: float, par: Node3D) -> void:
		var dv := b - a; var L := dv.length()
		if L < 1e-4: return
		var dn := dv / L
		var rb := Basis.from_euler(Vector3(PI, 0, 0)) if dn.dot(Vector3.UP) < -0.999 else Basis(Quaternion(Vector3.UP, dn))
		var bs := rb * Basis.from_scale(Vector3(rad, L, rad))
		add("cyl", {"rt": 1.0, "seg": 6}, c, par, Transform3D(bs, (a + b) / 2))
	func rail(par: Node3D, pts: Array, y: float, hg: float) -> void:
		var c: Color = Models.MAT.pipe
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]; var b: Vector2 = pts[i + 1]
			pipe(c, Vector3(a.x, y + hg, a.y), Vector3(b.x, y + hg, b.y), .012, par)
			var n: int = max(1, roundi(a.distance_to(b) / .35))
			for k in n + 1:
				if k == n and i < pts.size() - 2: continue
				var q := a.lerp(b, float(k) / n)
				box(c, .025, hg, .025, q.x, y + hg / 2, q.y, par)
	func windows(par: Node3D, x0: float, x1: float, y: float, z: float, n: int, ws: float, hs: float, along_z := false) -> void:
		for k in n:
			var f := float(k) / (n - 1) if n > 1 else .5
			var p := lerpf(x0, x1, f)
			if along_z: box(Models.MAT.winLit, .02, hs, ws, z, y, p, par)
			else: box(Models.MAT.winLit, ws, hs, .02, p, y, z, par)
	func fan(par: Node3D, x: float, y: float, z: float, sz: float) -> void:
		box(Models.MAT.dark, sz, sz * .5, sz, x, y, z, par)
		var f := grp(par, "fan%d" % nfan, Vector3(x, y + sz * .26, z)); nfan += 1
		box(Models.MAT.metal2, sz * .85, .012, sz * .14, 0, 0, 0, f); box(Models.MAT.metal2, sz * .14, .012, sz * .85, 0, 0, 0, f)
	func lamp(par: Node3D, x: float, y: float, z: float, c: Color) -> void:
		var l := solo("lt%d" % nlt, par, x, y, z); nlt += 1
		ico(c, .035, 0, 0, 0, l); nshadow[l] = true
	func crate(par: Node3D, x: float, z: float, sz: float) -> void:
		box(Models.MAT.olive2, sz, sz, sz, x, .12 + sz / 2, z, par); box(Models.MAT.dark, sz * 1.02, sz * .12, sz * 1.02, x, .12 + sz * .55, z, par)
	func bags(par: Node3D, cx: float, cz: float, rad: float, a0: float, a1: float, n: int) -> void:
		for k in n:
			var a := lerpf(a0, a1, float(k) / (n - 1) if n > 1 else .5)
			box(Models.MAT.sandbag, .16, .08, .09, cx + cos(a) * rad, .16, cz + sin(a) * rad, par, Vector3(0, -a + PI / 2, 0))
			if k % 2 == 0: box(Models.MAT.sandbag, .15, .07, .085, cx + cos(a + .12) * rad, .235, cz + sin(a + .12) * rad, par, Vector3(0, -a + PI / 2, 0))
	func stripes(par: Node3D, x: float, z: float, ln: float, y: float, along_z := false) -> void:
		var n: int = max(2, roundi(ln / .14))
		for k in n:
			var f := (k + .5) / n - .5
			var c: Color = Models.MAT.stripe if k % 2 else Models.MAT.gold
			if along_z: box(c, .06, .012, ln / n, x, y, z + f * ln, par)
			else: box(c, ln / n, .012, .06, x + f * ln, y, z, par)

	## Transform from a part's space to the model root's space (parts are nested groups made by grp()).
	func to_root(n: Node) -> Transform3D:
		var t := Transform3D.IDENTITY
		while n != null and n != root:
			t = (n as Node3D).transform * t; n = n.get_parent()
		return t

	## Premium look: bake a soft shadow into each vertex from the parts around it and from the ground (UV.x).
	## Every primitive stands in as its bounding box; a grid keeps each vertex to the few boxes near it.
	func bake_creases() -> void:
		var occ: Array = []  # [T, T inverse, centre, half size, smallest size]
		var lo := Vector3(INF, INF, INF); var hi := -lo
		var ptr := {}
		for pr in prims:
			if not ptr.has(pr[0]): ptr[pr[0]] = to_root(pr[0])
			var T: Transform3D = ptr[pr[0]] * (pr[1] as Transform3D)
			var c0 := Models.prim_box_center(pr[2]); var e := Models.prim_ext(pr[2])
			var sz := T.basis.get_scale() * e * 2.0
			var bl := Vector3(INF, INF, INF); var bh := -bl
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					for sz2 in [-1, 1]:
						var w := T * (c0 + e * Vector3(sx, sy, sz2)); bl = bl.min(w); bh = bh.max(w)
			lo = lo.min(bl); hi = hi.max(bh)
			occ.append([T, T.affine_inverse(), c0, e, minf(sz.x, minf(sz.y, sz.z)), bl, bh])
		if occ.is_empty(): return
		var R := clampf(0.11 * maxf(hi.x - lo.x, hi.z - lo.z), 0.03, 0.2)
		var grid := {}
		for oi in occ.size():
			var o: Array = occ[oi]
			if o[4] < 0.01: continue  # wires and specks cast no crease shadow
			var a := ((o[5] as Vector3) - Vector3.ONE * R) / R; var z := ((o[6] as Vector3) + Vector3.ONE * R) / R
			for gx in range(floori(a.x), floori(z.x) + 1):
				for gy in range(floori(a.y), floori(z.y) + 1):
					for gz in range(floori(a.z), floori(z.z) + 1):
						var k := Vector3i(gx, gy, gz)
						if not grid.has(k): grid[k] = PackedInt32Array()
						grid[k].append(oi)
		var gh := R * 1.6
		for part in bufs:
			var b: Array = bufs[part]
			var PT := to_root(part)
			var memo := {}
			for vi in (b[0] as PackedVector3Array).size():
				var p: Vector3 = PT * (b[0][vi] as Vector3)
				var n: Vector3 = (PT.basis * (b[1][vi] as Vector3)).normalized()
				var own: int = b[4][vi]
				var mk := [p.snapped(Vector3.ONE * 0.001), n.snapped(Vector3.ONE * 0.05), own]
				if memo.has(mk): b[3][vi] = Vector2(memo[mk], b[3][vi].y); continue
				var o := 0.0
				var cell := Vector3i(floori(p.x / R), floori(p.y / R), floori(p.z / R))
				if grid.has(cell):
					for oi in grid[cell]:
						if oi == own: continue
						var oc: Array = occ[oi]
						var bl: Vector3 = oc[5]; var bh: Vector3 = oc[6]
						if p.x < bl.x - R or p.x > bh.x + R or p.y < bl.y - R or p.y > bh.y + R or p.z < bl.z - R or p.z > bh.z + R: continue
						var q: Vector3 = (oc[1] as Transform3D) * p - (oc[2] as Vector3)
						var e: Vector3 = oc[3]
						var cq := q.clamp(-e, e)
						if cq.is_equal_approx(q): o += 0.5; continue  # buried in another part
						var cw: Vector3 = (oc[0] as Transform3D) * (cq + (oc[2] as Vector3))
						var d := cw - p; var dist := d.length()
						if dist >= R: continue
						var w := 0.7 if dist < R * 0.06 else clampf(n.dot(d / dist), 0.0, 1.0)
						var fall := 1.0 - dist / R
						o += fall * fall * w * clampf(float(oc[4]) / R, 0.25, 1.0)
				if p.y < gh:
					var g := 1.0 - maxf(p.y, 0.0) / gh
					o += g * g * (0.35 if n.y > 0.5 else 0.6 + 0.4 * maxf(-n.y, 0.0))
				var dark := clampf(o * 0.42, 0.0, 0.5)
				memo[mk] = dark
				b[3][vi] = Vector2(dark, b[3][vi].y)

	func finish() -> Node3D:
		bake_creases()
		for n in bufs:
			var b: Array = bufs[n]
			var arr := []; arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = b[0]; arr[Mesh.ARRAY_NORMAL] = b[1]; arr[Mesh.ARRAY_COLOR] = b[2]
			arr[Mesh.ARRAY_TEX_UV] = b[3]
			var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(0, Models.material)
			var mi := MeshInstance3D.new(); mi.mesh = am; mi.name = "m"
			if nshadow.has(n): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(n as Node3D).add_child(mi)
		return root

# ---------------- models ----------------
static func get_model(kind: String, type: String, team: int, fac: String, lv := 1) -> Node3D:
	var key := kind + type + str(team) + fac + ("+%d" % lv if lv > 1 else "")
	if not cache.has(key):
		cache[key] = unit_model(type, team, fac, lv) if kind == "u" else bld_model(type, team, fac, lv)
	return cache[key].duplicate()

# ---------------- rigged infantry (preview: AF_PEOPLE=1) ----------------
## Smooth rigged soldiers built by tools/people (MakeHuman CC0 base) into art/people/u_<type>.glb: one skinned mesh,
## walk / idle / fire actions. Vertex alpha 0 marks team paint, 0.5 marks glow; the rest is plain colour.
const PEOPLE_UNIT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
global uniform vec2 af_map;
uniform float fog_on = 1.0;
uniform vec3 team_col : source_color;
%LOOK%
void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = mix(1.0, texture(fog_tex, wp.xz / af_map).r, fog_on);
	float team = 1.0 - step(0.25, COLOR.a);
	float gl = step(0.25, COLOR.a) * (1.0 - step(0.75, COLOR.a));
	vec3 c = mix(COLOR.rgb, team_col, team);
	ALBEDO = c * (1.0 - gl) * f * look_shade(wp, normalize(wn), fog_on, TIME);
	EMISSION = (c * gl * 1.6 + look_rim(NORMAL, VIEW, c) * (1.0 - gl) * fog_on * 1.6) * f;
	ROUGHNESS = 0.6; SPECULAR = 0.3;
}
"""
static var _pu_shader: Shader
static var _pu_mats := {}

## Preview branch: rigged people are on unless AF_PEOPLE=0 (AF_PEOPLE=soft shows option A in the briefings).
## Smooth rigged people (art/people, built by tools/people from the MakeHuman CC0 base) on Medium and High;
## Low keeps the light code-built figures. AF_PEOPLE=0 turns them off everywhere (tests, comparisons).
static func people_on() -> bool:
	return OS.get_environment("AF_PEOPLE") != "0" and OS.get_environment("AF_PEOPLE") != "soft" and GFX.level >= GFX.MEDIUM

static func people_unit(type: String) -> bool:
	return people_on() and ResourceLoader.exists("res://art/people/u_%s.glb" % type)

static func people_unit_mat(team: int, tcol: Color) -> ShaderMaterial:
	if not _pu_mats.has(team):
		if _pu_shader == null: _pu_shader = Shader.new(); _pu_shader.code = shader_code(PEOPLE_UNIT_SHADER)
		var m := ShaderMaterial.new(); m.shader = _pu_shader
		m.set_shader_parameter("fog_tex", fog_texture); m.set_shader_parameter("team_col", tcol)
		_pu_mats[team] = m
	return _pu_mats[team]

static func _people_body(B: Builder, b: Node3D, type: String) -> void:
	var inst: Node3D = (load("res://art/people/u_%s.glb" % type) as PackedScene).instantiate()
	var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	mi.material_override = people_unit_mat(B.team, B.tm.col)
	if OS.get_environment("AF_PDBG") == "1":
		var sm := StandardMaterial3D.new(); sm.vertex_color_use_as_albedo = true; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mi.material_override = sm
	var bb := mi.get_aabb()
	# height on the map (old figures: about 0.6): heroes and the Brute stand taller, the Burster crouches
	var h: float = {"brute": 0.72, "harrow": 0.78, "vey": 0.78, "cantor": 0.82, "sapper": 0.5, "keener": 0.66}.get(type, 0.62)
	var s: float = h / bb.size.y
	inst.scale = Vector3(s * 1.3, s, s * 1.3); inst.rotation.y = PI / 2; inst.position.y = -bb.position.y * s   # chunkier: reads at map zoom
	inst.name = "rig"; b.add_child(inst)
	var muzzle: Vector3 = {"brute": Vector3(.3, .3, .06), "thrall": Vector3(.22, .3, .05), "pyro": Vector3(.34, .3, .06),
		"lancer": Vector3(.36, .48, .07), "grenadier": Vector3(.32, .48, .07), "harrow": Vector3(.5, .44, .05), "vey": Vector3(.42, .44, .05),
		"ranger": Vector3(.44, .36, .05), "medic": Vector3(.22, .34, .05), "engineer": Vector3(.26, .34, .05), "scrapper": Vector3(.3, .34, .05),
		"keener": Vector3(.1, .4, 0), "sapper": Vector3(.18, .2, .04), "cantor": Vector3(.12, .9, .1)}.get(type, Vector3(.32, .36, .05))
	B.flash_mesh(b, muzzle.x, muzzle.y, muzzle.z, .06)

static func infantry(B: Builder, b: Node3D, type: String) -> void:
	var M := MAT; var tm := B.tm; var P := B.P
	b.scale = Vector3.ONE * 1.6
	if type == "boars":
		# Slag Boar: an armoured war boar, slag plates on its back, tusks and a glowing eye
		b.scale = Vector3.ONE * 1.5
		var lf := B.solo("legL", b, .1, .06, 0); B.box(M.dark, .04, .1, .04, 0, 0, -.05, lf); B.box(M.dark, .04, .1, .04, -.2, 0, .05, lf)
		var rf := B.solo("legR", b, .1, .06, 0); B.box(M.dark, .04, .1, .04, 0, 0, .05, rf); B.box(M.dark, .04, .1, .04, -.2, 0, -.05, rf)
		B.ico(M.rust, 1, 0, .16, 0, b, Vector3(.17, .09, .09)); B.ico(M.dark, 1, .15, .14, 0, b, Vector3(.07, .06, .06))
		for k in 3: B.box(M.iron if k % 2 else tm.col, .07, .03, .13, -.08 + k * .07, .25, 0, b, Vector3(0, 0, .2))
		for z in [-.04, .04]: B.box(M.bone, .06, .015, .015, .22, .12, z, b, Vector3(0, -z * 6, .5))
		B.box(M.fire, .01, .012, .012, .2, .17, .035, b); B.box(M.fire, .01, .012, .012, .2, .17, -.035, b)
		B.flash_mesh(b, .24, .12, 0, .05, M.fire)
		return
	if type == "knot":
		# Knot: four bodies grown into one heaving mass, heads and arms sticking out wherever they ended up, crystal through all of it
		b.scale = Vector3.ONE * 1.7
		var lf := B.solo("legL", b, 0, .07, 0); B.box(M.robe, .07, .14, .07, .1, 0, -.1, lf); B.box(M.robe, .07, .14, .07, -.12, 0, .1, lf)
		var rf := B.solo("legR", b, 0, .07, 0); B.box(M.robe, .07, .14, .07, .1, 0, .1, rf); B.box(M.robe, .07, .14, .07, -.12, 0, -.1, rf)
		B.ico(M.robe, 1, 0, .24, 0, b, Vector3(.22, .15, .19)); B.ico(tm.dk, 1, -.1, .32, .06, b, Vector3(.14, .12, .13)); B.ico(M.stone2, 1, .1, .3, -.08, b, Vector3(.13, .11, .12))
		for hd in [[.2, .36, .04], [.06, .45, -.1], [-.12, .46, .1], [-.2, .3, -.12]]:
			B.ico(M.bone, .05, hd[0], hd[1], hd[2], b); B.box(M.glowG, .012, .012, .04, hd[0] + .045, hd[1], hd[2], b)
		B.box(M.bone, .2, .03, .03, .22, .26, .14, b, Vector3(0, -.5, .3)); B.box(M.bone, .18, .03, .03, .2, .2, -.16, b, Vector3(0, .6, -.2))
		B.box(M.bone, .16, .03, .03, -.2, .34, .16, b, Vector3(0, 2.2, .5)); B.box(M.bone, .14, .03, .03, -.02, .44, .16, b, Vector3(.4, 1.2, 1.0))
		B.cluster(b, -.04, .38, 0, 5, .22, 3); B.cluster(b, .14, .28, .12, 3, .12, 6); B.cluster(b, -.18, .26, -.02, 3, .14, 9)
		B.flash_mesh(b, .3, .25, 0, .08, M.glowG)
		return
	if type == "wretch":
		# Wretch: what is left of a soldier, bent double, crystal breaking out of the back and one arm grown into a blade
		b.scale = Vector3.ONE * 1.55
		var lg0 := B.solo("legL", b, 0, .065, -.045); B.box(M.dark, .07, .13, .06, 0, 0, 0, lg0)
		var rg0 := B.solo("legR", b, 0, .065, .045); B.box(M.dark, .07, .13, .06, 0, 0, 0, rg0)
		B.box(M.olive2, .13, .14, .16, .04, .18, 0, b, Vector3(0, 0, -.5)); B.box(M.dark, .1, .03, .165, .0, .13, 0, b)
		B.ico(M.bone, .05, .13, .26, 0, b); B.box(M.glowG, .01, .012, .014, .175, .265, -.02, b); B.box(M.glowG, .01, .012, .014, .175, .265, .02, b)
		B.box(M.bone, .16, .025, .025, .14, .14, .1, b, Vector3(0, 0, -.7)); B.gem(M.cryst, .03, .12, .03, .12, .12, -.11, b, Vector3(0, 0, -2.0))
		B.cluster(b, -.02, .26, 0, 4, .16, 4)
		B.flash_mesh(b, .2, .12, 0, .04, M.glowG)
		return
	if type == "k9":
		# K9 Team: a lean war dog in a blue sensor vest, ears up
		b.scale = Vector3.ONE * 1.4
		var lf := B.solo("legL", b, .09, .07, 0); B.box(M.dark, .03, .13, .03, 0, 0, -.04, lf); B.box(M.dark, .03, .13, .03, -.2, 0, .04, lf)
		var rf := B.solo("legR", b, .09, .07, 0); B.box(M.dark, .03, .13, .03, 0, 0, .04, rf); B.box(M.dark, .03, .13, .03, -.2, 0, -.04, rf)
		B.box(M.olive2, .3, .09, .09, -.01, .17, 0, b); B.box(tm.col, .14, .1, .1, -.02, .175, 0, b); B.box(M.cyan, .03, .02, .06, -.02, .235, 0, b)
		B.box(M.olive2, .1, .08, .08, .17, .24, 0, b); B.box(M.dark, .07, .04, .05, .24, .225, 0, b)
		for z in [-.03, .03]: B.box(M.dark, .02, .05, .02, .15, .3, z, b)
		B.box(M.olive2, .1, .02, .02, -.19, .2, 0, b, Vector3(0, 0, .6))
		B.flash_mesh(b, .28, .22, 0, .04)
		return
	var lg := B.solo("legL", b, 0, .065, -.045); B.box(M.dark, .07, .13, .06, 0, 0, 0, lg)
	var rg := B.solo("legR", b, 0, .065, .045); B.box(M.dark, .07, .13, .06, 0, 0, 0, rg)
	var torso: Color = M.white if type == "medic" else tm.col
	B.box(torso, .12, .15, .17, 0, .2, 0, b); B.box(tm.dk, .125, .03, .175, 0, .135, 0, b)
	B.box(tm.col, .05, .1, .04, .01, .2, -.105, b); B.box(tm.col, .05, .1, .04, .01, .2, .105, b)
	var hollow := ["thrall", "sapper", "cantor", "keener"].has(type)
	B.ico(M.dark if type == "pyro" else (M.bone if hollow else M.skin), .055, .01, .32, 0, b)
	if hollow:
		# deep hood with two green eyes
		B.ico(M.robe, .068, -.012, .335, 0, b, Vector3(1, 1.05, 1)); B.box(M.glowG, .01, .014, .016, .058, .325, -.02, b); B.box(M.glowG, .01, .014, .016, .058, .325, .02, b)
	match type:
		"rifle":
			B.box(P.gear, .12, .045, .12, 0, .37, 0, b); B.box(P.gear, .07, .12, .13, -.09, .22, 0, b); B.box(M.dark, .24, .03, .03, .1, .22, .08, b); B.flash_mesh(b, .24, .22, .08, .06)
		"lancer":
			B.box(P.gear, .12, .045, .12, 0, .37, 0, b); B.cyl(P.gear, .045, .045, .4, 6, 0, .33, -.1, b, Vector3(0, 0, PI / 2)); B.box(M.dark, .05, .07, .06, .2, .33, -.1, b); B.box(M.dark, .04, .08, .03, .05, .27, -.1, b); B.flash_mesh(b, -.22, .33, -.1, .09)
		"medic":
			B.box(M.white, .12, .045, .12, 0, .37, 0, b); B.box(M.white, .09, .14, .13, -.1, .22, 0, b); B.box(M.green, .004, .09, .03, -.147, .23, 0, b); B.box(M.green, .004, .03, .09, -.147, .23, 0, b); B.box(M.green, .004, .02, .06, .07, .375, 0, b); B.flash_mesh(b, .08, .2, .1, .06, M.heal)
		"engineer":
			B.box(M.gold, .14, .045, .14, 0, .37, 0, b); B.box(M.gold, .1, .02, .16, .02, .355, 0, b); B.box(M.orange, .08, .07, .11, .02, .13, .14, b); B.box(M.metal, .03, .03, .16, .1, .2, -.1, b); B.flash_mesh(b, .12, .2, .12, .05)
		"jump":
			# Jump Trooper: white armour, a visor, a twin-thruster jump pack with blue burners
			B.box(M.white, .13, .06, .13, 0, .37, 0, b); B.box(M.cyan, .012, .025, .1, .066, .345, 0, b)
			B.box(M.white, .09, .17, .17, -.1, .25, 0, b)
			for z in [-.06, .06]: B.cyl(P.metal2, .03, .04, .12, 6, -.13, .16, z, b); B.cyl(M.cyan, .025, .025, .02, 6, -.13, .095, z, b)
			B.box(M.dark, .22, .035, .035, .1, .22, .08, b); B.flash_mesh(b, .23, .22, .08, .06)
		"ranger":
			B.box(M.olive2, .13, .06, .14, -.01, .37, 0, b); B.box(M.olive2, .1, .16, .18, -.03, .22, 0, b); B.box(M.dark, .36, .025, .025, .14, .23, .07, b); B.cyl(M.dark, .018, .018, .08, 5, .1, .26, .07, b, Vector3(0, 0, PI / 2)); B.flash_mesh(b, .33, .23, .07, .06)
		"vey":
			# hooded commando: long dark coat, orange scarf, arc carbine with a violet coil, glowing visor
			b.scale = Vector3.ONE * 1.95
			B.box(M.ashM2, .15, .12, .19, -.01, .13, 0, b); B.box(M.ashM2, .05, .2, .2, -.08, .16, 0, b)
			B.box(M.dark, .13, .07, .13, -.01, .36, 0, b); B.box(M.dark, .06, .05, .13, -.06, .4, 0, b); B.box(M.arcF, .015, .02, .1, .055, .325, 0, b)
			B.box(M.orange, .1, .04, .19, .0, .27, 0, b); B.box(M.orange, .08, .1, .03, -.07, .22, .09, b, Vector3(0, 0, .4))
			B.box(M.dark, .3, .04, .04, .12, .22, .08, b); B.cyl(M.arc, .025, .025, .07, 6, .2, .22, .08, b, Vector3(0, 0, PI / 2)); B.box(M.ashM, .06, .07, .05, .03, .2, .08, b)
			B.flash_mesh(b, .3, .22, .08, .08, M.arcF)
		"harrow":
			# marksman officer: olive cape, brass-trimmed beret, long rail rifle with a scope
			b.scale = Vector3.ONE * 1.95
			B.box(M.olive2, .05, .22, .22, -.085, .19, 0, b); B.box(M.olive, .14, .05, .2, -.01, .29, 0, b)
			B.box(tm.dk, .14, .035, .14, -.01, .38, 0, b); B.box(M.gold, .02, .03, .02, .05, .385, -.04, b); B.box(M.gold, .03, .025, .17, -.01, .265, 0, b)
			B.box(M.dark, .44, .03, .03, .15, .23, .08, b); B.box(M.metal2, .1, .035, .035, .04, .27, .08, b); B.cyl(M.cyan, .012, .012, .38, 5, .2, .245, .08, b, Vector3(0, 0, PI / 2))
			B.flash_mesh(b, .4, .23, .08, .07, M.glowC)
		"thrall":
			B.box(M.robe, .13, .06, .18, -.01, .1, 0, b)
			B.box(M.stone2, .24, .03, .03, .1, .22, .08, b); B.gem(M.cryst, .05, .018, .018, .25, .22, .08, b, Vector3(0, 0, PI / 2))
			B.flash_mesh(b, .3, .22, .08, .06, M.glowG)
		"keener":
			# Keener: a thin singer, throat and chest split open round a glowing crystal, a wide glass collar that throws the cry
			b.scale = Vector3.ONE * 1.75
			B.box(M.robe, .12, .12, .16, -.01, .08, 0, b); B.box(M.glowG, .012, .07, .05, .062, .225, 0, b)
			var kc := B.grp(b, "halo", Vector3(.0, .3, 0), Vector3(0, 0, -.5)); B.torus(M.cryst, .1, .012, 4, 10, kc); B.nshadow[kc] = true
			for z in [-.1, .1]: B.gem(M.cryst, .02, .09, .02, -.02, .36, z, b, Vector3(z * 4, 0, 0))
			B.gem(M.crystD, .025, .1, .025, -.06, .38, 0, b)
			B.flash_mesh(b, .1, .24, 0, .09, M.glowG)
		"sapper":
			b.scale = Vector3.ONE * 1.5
			B.box(M.earth, .1, .16, .15, -.11, .23, 0, b); B.cluster(b, -.12, .3, 0, 4, .14, 2)
			B.box(M.metal2, .03, .03, .2, .07, .14, .1, b, Vector3(0, 0, -.5)); B.box(M.metal, .08, .02, .07, .14, .06, .1, b)
			B.flash_mesh(b, .16, .12, 0, .08, M.glowG)
		"cantor":
			# the Cantor: long robe, a hood with a halo of crystal, a tall singing staff
			b.scale = Vector3.ONE * 1.95
			B.box(M.robe, .17, .2, .21, -.01, .12, 0, b); B.box(tm.col, .14, .05, .22, -.01, .27, 0, b); B.box(tm.dk, .05, .2, .2, -.09, .18, 0, b)
			B.box(M.bone, .02, .62, .02, .09, .3, .12, b); B.cluster(b, .09, .58, .12, 3, .08, 1)
			var orb := B.solo("orb", b, .09, .66, .12); B.ico(M.glowG, .35, 0, 0, 0, orb); orb.scale = Vector3.ONE * .08; B.nshadow[orb] = true
			var hl := B.grp(b, "halo", Vector3(-.05, .36, 0), Vector3(0, PI / 2, 0)); B.torus(M.cryst, .085, .01, 4, 10, hl); B.nshadow[hl] = true
			B.flash_mesh(b, .09, .66, .12, .09, M.glowG)
		"militia":
			# Pact militia: flat cap, a rag scarf, a long bolt rifle
			B.box(M.rust, .14, .025, .15, 0, .365, 0, b); B.box(M.dark, .11, .04, .11, 0, .385, 0, b); B.box(M.orange, .1, .035, .18, 0, .27, 0, b)
			B.box(M.iron, .06, .1, .1, -.09, .21, 0, b); B.box(M.dark, .3, .028, .028, .12, .22, .08, b); B.flash_mesh(b, .28, .22, .08, .06)
		"brute":
			# Rivet Brute: a big man in welded plate with a rivet gun
			b.scale = Vector3.ONE * 2.05
			B.box(M.iron, .17, .12, .22, 0, .22, 0, b); B.box(M.rust, .08, .06, .26, .0, .3, 0, b)
			B.box(M.rust, .13, .09, .13, 0, .37, 0, b); B.box(M.fire, .01, .012, .07, .066, .37, 0, b)
			B.box(M.iron, .07, .07, .07, 0, .3, -.14, b); B.box(M.iron, .07, .07, .07, 0, .3, .14, b)
			B.box(M.rust, .2, .06, .06, .1, .2, .1, b); B.cyl(M.dark, .025, .025, .08, 6, .22, .2, .1, b, Vector3(0, 0, PI / 2)); B.flash_mesh(b, .27, .2, .1, .07)
		"grenadier":
			# Pipe Grenadier: a bandolier of pipe bombs, goggles, a short launcher tube
			B.box(M.dark, .12, .045, .12, 0, .37, 0, b); B.box(M.orange, .02, .02, .1, .06, .335, 0, b)
			for k in 4: B.cyl(M.rust, .018, .018, .06, 5, .065, .17 + k * .03, -.06 + k * .04, b)
			B.cyl(M.iron, .035, .035, .26, 6, .06, .3, -.1, b, Vector3(0, 0, PI / 2 - .5)); B.flash_mesh(b, .17, .36, -.1, .08, M.fire)
		"scrapper":
			# Scrapper: a welder's mask, a scrap sack on the back, a long torch
			B.box(M.rust, .14, .1, .14, 0, .35, 0, b); B.box(M.dark, .02, .05, .1, .07, .34, 0, b)
			B.box(M.metal2, .1, .14, .15, -.12, .23, 0, b); B.box(M.gold, .04, .05, .04, -.15, .33, .05, b)
			B.box(M.dark, .22, .025, .025, .1, .2, .1, b); B.cyl(M.fire, .015, .015, .02, 5, .21, .2, .1, b, Vector3(0, 0, PI / 2)); B.flash_mesh(b, .22, .2, .1, .05, M.fire)
		"pyro":
			B.box(M.dark, .12, .05, .12, 0, .37, 0, b); B.box(M.dark, .03, .03, .05, .065, .32, 0, b); B.cyl(M.orange, .04, .04, .18, 6, -.11, .23, -.04, b); B.cyl(M.orange, .04, .04, .18, 6, -.11, .23, .04, b); B.box(M.dark, .2, .035, .035, .1, .2, .08, b); B.flash_mesh(b, .22, .2, .08, .08, M.fire)

## Soldiers are drawn this much bigger than their footprint (2026-12-02 review: about 2 mm tall on a phone). View only:
## the Sim's sizes, heights (D.UH, line of fire) and collision do not change.
const INF_VIS := 1.3

static func vis_k(type: String) -> float:
	return INF_VIS if D.UN.has(type) and D.UN[type].get("armor", "") == "inf" else 1.0

## How tall a unit is drawn (health bars, tap targets): D.UH times the soldiers' view scale.
static func uh(type: String) -> float:
	return D.UH.get(type, .5) * vis_k(type)

static func unit_model(type: String, team: int, fac: String, lv := 1) -> Node3D:
	var B := Builder.new(team, fac); var M := MAT; var tm := B.tm; var P := B.P
	B.unit = true
	var g := B.root
	var body := B.grp(g, "body", Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.25)
	var tracks := func(L: float, z: float, h: float) -> void:
		B.box(M.tire, L, h, .14, 0, .07, z, body); B.box(M.tire, L, h, .14, 0, .07, -z, body)
		for x in [-L / 2 + .08, L / 2 - .08]:
			for zz in [z, -z]: B.cyl(M.dark, .06, .06, .15, 6, x, .07, zz, body, Vector3(PI / 2, 0, 0))
	match type:
		"rifle", "lancer", "medic", "engineer", "ranger", "pyro", "vey", "harrow", "thrall", "sapper", "cantor", "keener", "wretch", "knot", "militia", "brute", "grenadier", "scrapper", "boars", "jump", "k9":
			if people_unit(type): _people_body(B, body, type)
			else: infantry(B, body, type)
		"skitter":
			# six-legged crystal crawler with a shard gun under its chin
			B.ico(tm.col, 1, 0, .2, 0, body, Vector3(.2, .075, .12)); B.ico(M.stone2, 1, .17, .2, 0, body, Vector3(.07, .055, .07))
			B.box(M.glowG, .01, .015, .05, .235, .22, 0, body)
			for k in 3: B.gem(M.cryst if k % 2 else M.crystD, .025, .07, .025, -.1 + k * .08, .3, 0, body, Vector3(0, 0, .35))
			for side in [["legL", .07], ["legR", -.07]]:
				var lg := B.solo(side[0], body, 0, .17, side[1])
				for x in [-.11, 0.0, .11]:
					B.box(M.stone2, .025, .025, .14, x, 0, sign(side[1]) * .07, lg, Vector3(-sign(side[1]) * .5, 0, 0))
					B.box(M.stone2, .022, .14, .022, x, -.07, sign(side[1]) * .14, lg)
			B.box(M.dark, .12, .025, .025, .26, .15, 0, body); B.flash_mesh(body, .33, .15, 0, .06, M.glowG)
		"seed":
			# a Garden's Seed: a heavy crystal pod that drifts low over the ground on a ring of glowing shards
			B.ico(M.stone2, 1, 0, .2, 0, body, Vector3(.14, .11, .14)); B.ico(tm.col, 1, 0, .27, 0, body, Vector3(.1, .06, .1))
			B.gem(M.cryst, .05, .2, .05, 0, .38, 0, body, Vector3.ZERO)
			for k in 3: B.gem(M.crystD if k % 2 else M.cryst, .03, .1, .03, cos(k * 2.1) * .1, .3, sin(k * 2.1) * .1, body, Vector3(sin(k * 2.1) * .5, 0, -cos(k * 2.1) * .5))
			B.box(M.glowG, .2, .01, .2, 0, .08, 0, body)
		"mantis":
			# tall glass mantis: long abdomen, raised thorax, a spine launcher held in its forelimbs
			B.ico(tm.dk, 1, -.2, .3, 0, body, Vector3(.2, .08, .11)); B.box(tm.col, .3, .1, .16, .02, .34, 0, body)
			B.ico(M.stone2, 1, .2, .42, 0, body, Vector3(.07, .06, .07)); B.box(M.glowG, .012, .02, .07, .27, .44, 0, body)
			for z in [-.06, .06]: B.gem(M.cryst, .02, .1, .02, -.06, .46, z, body, Vector3(z * 3, 0, .4))
			for side in [["legL", .08], ["legR", -.08]]:
				var lg := B.solo(side[0], body, 0, .28, side[1])
				for x in [-.14, .08]:
					B.box(M.stone2, .025, .025, .16, x, 0, sign(side[1]) * .08, lg, Vector3(-sign(side[1]) * .6, 0, 0))
					B.box(M.stone2, .022, .26, .022, x, -.13, sign(side[1]) * .16, lg)
			for z in [-.07, .07]:
				B.box(M.stone2, .2, .03, .03, .26, .36, z, body, Vector3(0, 0, -.3)); B.cyl(M.crystD, .03, .035, .18, 5, .36, .32, z, body, Vector3(0, 0, PI / 2))
			B.flash_mesh(body, .46, .32, 0, .08, M.glowG)
		"geode":
			# shelled beetle with a sling arm that hurls a geode
			B.ico(tm.col, 1, 0, .26, 0, body, Vector3(.3, .14, .22)); B.ico(tm.dk, 1, .24, .22, 0, body, Vector3(.09, .07, .1))
			B.box(M.glowG, .01, .02, .08, .325, .24, 0, body)
			for side in [["legL", .14], ["legR", -.14]]:
				var lg := B.solo(side[0], body, 0, .18, side[1])
				for x in [-.16, 0.0, .16]:
					B.box(M.stone2, .03, .03, .12, x, 0, sign(side[1]) * .05, lg, Vector3(-sign(side[1]) * .5, 0, 0))
					B.box(M.stone2, .026, .16, .026, x, -.08, sign(side[1]) * .1, lg)
			var t := B.grp(body, "tur", Vector3(-.06, .38, 0))
			B.cyl(M.stone2, .07, .09, .06, 6, 0, .02, 0, t)
			var tube := B.solo("tube", t, .02, .05, 0, Vector3(0, 0, -.9)); B.box(M.bone, .04, .4, .04, 0, .2, 0, tube); B.box(M.stone2, .1, .04, .1, 0, .4, 0, tube); B.gem(M.cryst, .06, .08, .06, 0, .47, 0, tube)
			B.cluster(body, -.12, .34, 0, 4, .12, 3)
			B.flash_mesh(t, .32, .37, 0, .1, M.glowG)
		"undertow":
			# Undertow: a glass eel the size of a boat, low in the water, a row of crystal fins and a jaw full of spines
			for k in 5:
				var sx := .13 - k * .018
				B.ico(tm.dk if k % 2 else tm.col, 1, .26 - k * .16, .1, sin(k * 1.3) * .04, body, Vector3(sx + .03, sx * .7, sx))
				if k > 0: B.gem(M.cryst if k % 2 else M.crystD, .02, .1 - k * .012, .05, .26 - k * .16, .2 - k * .015, sin(k * 1.3) * .04, body, Vector3(0, 0, .3))
			B.ico(M.stone2, 1, .42, .1, 0, body, Vector3(.1, .06, .08)); B.box(M.glowG, .012, .018, .11, .47, .13, 0, body)
			for z in [-.045, .045]: B.gem(M.bone, .09, .015, .015, .54, .07, z, body, Vector3(0, -z * 5, 1.57))
			B.gem(M.crystD, .08, .012, .1, -.44, .1, 0, body)
			B.flash_mesh(body, .56, .08, 0, .07, M.glowG)
		"carillon":
			# Carillon: a walking cathedral of fused singers. Four stone legs, a belfry of arches with a singing heart, a crown of glass
			for side in [["legL", .3], ["legR", -.3]]:
				var lg := B.solo(side[0], body, 0, .3, side[1])
				for x in [-.28, .28]:
					B.box(M.stone2, .1, .1, .22, x, 0, sign(side[1]) * .06, lg, Vector3(-sign(side[1]) * .5, 0, 0))
					B.box(M.stone, .11, .32, .11, x, -.14, sign(side[1]) * .14, lg); B.box(M.stone2, .16, .05, .18, x, -.28, sign(side[1]) * .14, lg)
			B.ico(M.robe, 1, 0, .38, 0, body, Vector3(.42, .16, .34)); B.cyl(tm.col, .4, .42, .05, 8, 0, .46, 0, body)
			B.cyl(M.stone, .3, .36, .3, 8, 0, .62, 0, body)
			for k in 6:
				var a := TAU * k / 6.0
				B.box(M.stone2, .06, .42, .06, cos(a) * .26, .98, sin(a) * .26, body)
				B.ico(M.bone, .04, cos(a) * .31, .7, sin(a) * .31, body); B.box(M.glowG, .012, .012, .03, cos(a) * .35, .7, sin(a) * .35, body, Vector3(0, -a, 0))
			B.cyl(M.stone, .34, .3, .08, 8, 0, 1.22, 0, body); B.cyl(tm.col, .31, .31, .03, 8, 0, 1.17, 0, body)
			var orb := B.solo("orb", body, 0, .95, 0); B.ico(M.glowG, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .14; B.nshadow[orb] = true
			B.gem(M.cryst, .09, .34, .09, 0, 1.42, 0, body)
			for k in 5:
				var a := TAU * k / 5.0 + .3
				B.gem(M.cryst if k % 2 else M.crystD, .04, .2, .04, cos(a) * .22, 1.32, sin(a) * .22, body, Vector3(sin(a) * .5, 0, -cos(a) * .5))
			B.cluster(body, -.3, .46, .18, 4, .2, 2); B.cluster(body, .28, .46, -.2, 3, .16, 5)
			B.flash_mesh(body, .0, .95, 0, .2, M.glowG)
		"moth":
			# glass-winged moth drone
			B.ico(tm.dk, 1, 0, 0, 0, body, Vector3(.14, .05, .055)); B.ico(tm.col, 1, .1, .01, 0, body, Vector3(.05, .045, .045)); B.box(M.glowG, .01, .015, .04, .15, .01, 0, body)
			for side in [["wingL", .04], ["wingR", -.04]]:
				var wg := B.grp(body, side[0], Vector3(0, .02, side[1]))
				B.gem(M.cryst, .09, .006, .14, 0, 0, sign(side[1]) * .14, wg); B.gem(M.crystD, .06, .005, .08, -.1, 0, sign(side[1]) * .1, wg)
			B.box(M.dark, .1, .02, .02, .1, -.05, 0, body); B.flash_mesh(body, .17, -.05, 0, .06, M.glowG)
		"deepmaw":
			# the Deepmaw: a huge burrowing beast, three plated segments, a crystal ridge down its back, crushing mandibles
			for k in 3:
				var sx := .24 - k * .03
				B.ico(tm.dk if k == 1 else tm.col, 1, .24 - k * .25, .28 - k * .02, 0, body, Vector3(sx, .15 - k * .015, .2 - k * .02))
				B.cluster(body, .24 - k * .25, .42 - k * .03, 0, 4 - k, .16 - k * .03, 3 + k)
			B.ico(M.stone2, 1, .44, .26, 0, body, Vector3(.1, .08, .12))
			B.box(M.glowG, .012, .025, .12, .53, .28, 0, body)
			for z in [-.07, .07]: B.box(M.bone, .16, .03, .03, .58, .2, z, body, Vector3(0, z * 6, -.2))
			for side in [["legL", .18], ["legR", -.18]]:
				var lg := B.solo(side[0], body, 0, .2, side[1])
				for x in [-.3, -.05, .2]:
					B.box(M.stone2, .04, .04, .14, x, 0, sign(side[1]) * .06, lg, Vector3(-sign(side[1]) * .5, 0, 0))
					B.box(M.stone2, .035, .2, .035, x, -.1, sign(side[1]) * .12, lg)
			var orb := B.solo("orb", body, -.02, .62, 0); B.ico(M.glowG, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .08; B.nshadow[orb] = true
			B.flash_mesh(body, .64, .2, 0, .12, M.glowG)
		"furnace":
			# Old Brann's arc tank: a smelter on tracks, twin chimneys, a furnace mouth and an arc horn on top
			tracks.call(.86, .28, .15)
			B.box(M.ashM2, .76, .18, .46, 0, .25, 0, body); B.box(tm.col, .78, .05, .48, 0, .35, 0, body); B.box(tm.dk, .16, .14, .48, .39, .24, 0, body)
			B.box(M.ashM, .4, .2, .34, -.08, .46, 0, body); B.box(M.fire, .02, .08, .18, .125, .44, 0, body); B.box(M.dark, .02, .02, .22, .126, .49, 0, body)
			for z in [-.11, .11]:
				B.cyl(M.ashM2, .05, .06, .34, 6, -.24, .62, z, body); B.cyl(M.fire, .04, .04, .02, 6, -.24, .8, z, body)
			B.cyl(M.metal2, .05, .07, .14, 6, .06, .62, 0, body)
			for k in 3: B.cyl(tm.col if k % 2 else M.metal, .1 - k * .02, .1 - k * .02, .03, 8, .06, .7 + k * .05, 0, body)
			var orb := B.solo("orb", body, .06, .86, 0); B.ico(M.arc, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .08; B.nshadow[orb] = true
			B.box(M.gold, .05, .05, .5, .42, .15, 0, body)
			B.flash_mesh(body, .06, .86, 0, .16, M.arcF)
		"saint":
			# Marshal Dace's command tank: long hull, twin long guns, brass trim, a banner pole and command antennas
			tracks.call(.92, .3, .17)
			B.box(tm.col, .82, .17, .48, 0, .26, 0, body); B.box(tm.dk, .16, .12, .48, .44, .22, 0, body); B.box(P.metal2, .84, .12, .07, 0, .24, .32, body); B.box(P.metal2, .84, .12, .07, 0, .24, -.32, body)
			B.box(M.gold, .84, .025, .02, 0, .33, .29, body); B.box(M.gold, .84, .025, .02, 0, .33, -.29, body)
			var t := B.grp(body, "tur", Vector3(-.08, .35, 0))
			B.box(tm.col, .42, .16, .38, 0, .08, 0, t); B.prism(tm.dk, .2, .1, .38, -.26, .06, 0, t); B.box(M.gold, .1, .03, .1, -.05, .18, 0, t)
			for z in [-.08, .08]:
				B.box(P.metal2, .56, .06, .06, .46, .09, z, t); B.box(M.dark, .08, .09, .09, .74, .09, z, t)
			B.box(M.dark, .012, .4, .012, -.18, .32, .14, t); B.box(M.dark, .012, .3, .012, -.2, .26, -.14, t)
			B.box(M.gold, .1, .07, .005, -.13, .46, .14, t); B.box(tm.col, .09, .06, .006, -.13, .45, .14, t)
			B.flash_mesh(t, .8, .09, 0, .13)
		"truck":
			# foundry truck: cab up front, canvas-covered cargo bed
			for w in [[.26, .17], [-.06, .17], [-.24, .17], [.26, -.17], [-.06, -.17], [-.24, -.17]]: B.cyl(M.tire, .09, .09, .08, 7, w[0], .09, w[1], body, Vector3(PI / 2, 0, 0))
			B.box(M.dark, .7, .06, .3, 0, .15, 0, body)
			B.box(tm.col, .2, .2, .3, .25, .27, 0, body); B.box(M.glass, .03, .09, .26, .355, .32, 0, body)
			B.box(M.sandbag, .44, .24, .32, -.12, .32, 0, body); B.box(tm.dk, .45, .03, .33, -.12, .45, 0, body)
		"buggy":
			# Hover Scout: a wedge on four lift pods, no wheels, a light gun on top
			B.prism(tm.col, .56, .1, .3, 0, .2, 0, body); B.box(tm.dk, .5, .05, .32, -.02, .13, 0, body); B.box(M.glass, .14, .07, .2, .08, .26, 0, body)
			for w in [[.2, .17], [-.2, .17], [.2, -.17], [-.2, -.17]]:
				B.cyl(P.metal2, .07, .08, .06, 7, w[0], .1, w[1], body); B.cyl(M.cyan, .05, .05, .015, 7, w[0], .065, w[1], body)
			var t := B.grp(body, "tur", Vector3(-.14, .27, 0))
			B.cyl(M.dark, .045, .055, .07, 6, 0, .035, 0, t); B.box(M.dark, .24, .03, .03, .12, .06, 0, t); B.flash_mesh(t, .26, .06, 0, .07)
		"raider":
			B.box(tm.col, .42, .07, .09, 0, .18, 0, body); B.box(M.ashM2, .18, .06, .1, -.05, .24, 0, body)
			B.cyl(M.tire, .1, .1, .05, 8, .2, .1, 0, body, Vector3(PI / 2, 0, 0)); B.cyl(M.tire, .11, .11, .06, 8, -.19, .11, 0, body, Vector3(PI / 2, 0, 0))
			B.box(M.dark, .03, .16, .03, .16, .24, 0, body); B.box(M.dark, .03, .03, .2, .14, .32, 0, body)
			B.box(tm.col, .08, .12, .1, -.03, .35, 0, body); B.ico(M.dark, .045, -.01, .45, 0, body); B.box(M.dark, .16, .025, .025, .2, .22, .06, body); B.flash_mesh(body, .3, .22, .06, .06)
		"tank":
			tracks.call(.68, .21, .13); B.box(tm.col, .58, .13, .34, 0, .2, 0, body); B.box(tm.dk, .12, .08, .34, .31, .17, 0, body); B.box(P.metal2, .6, .05, .08, 0, .2, .22, body); B.box(P.metal2, .6, .05, .08, 0, .2, -.22, body)
			var t := B.grp(body, "tur", Vector3(-.04, .27, 0))
			B.cyl(tm.col, .15, .19, .12, 6, 0, .06, 0, t); B.box(tm.dk, .1, .06, .2, -.15, .07, 0, t)
			B.box(P.metal2, .4, .055, .055, .26, .07, 0, t); B.box(M.dark, .07, .08, .08, .46, .07, 0, t); B.box(M.dark, .01, .25, .01, -.1, .22, .08, t); B.flash_mesh(t, .52, .07, 0, .1)
		"scorpion":
			tracks.call(.64, .19, .11); B.prism(tm.col, .6, .14, .36, 0, .13, 0, body); B.box(tm.dk, .6, .03, .37, 0, .13, 0, body); B.box(M.ashM2, .18, .06, .2, -.22, .25, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .24, 0))
			B.cone(tm.col, 6, .13, .1, .13, 0, .05, 0, t); B.box(M.dark, .46, .035, .035, .26, .06, 0, t); B.box(M.arc, .04, .04, .04, .5, .06, 0, t); B.flash_mesh(t, .52, .06, 0, .08)
			B.box(M.ashM2, .03, .24, .03, -.27, .36, 0, body, Vector3(0, 0, .5))
		"anvilf", "anvila":
			# Anvil Tank hull with a bolt-on kit: a flamer tank, or an arc coil
			tracks.call(.74, .24, .15); B.box(M.rust, .66, .16, .42, 0, .23, 0, body); B.box(tm.col, .68, .05, .44, 0, .33, 0, body); B.prism(M.iron, .2, .1, .42, .36, .2, 0, body)
			var t := B.grp(body, "tur", Vector3(-.04, .36, 0))
			B.box(M.iron, .32, .14, .3, 0, .07, 0, t); B.box(tm.dk, .1, .1, .3, -.2, .07, 0, t)
			if type == "anvilf":
				for z in [-.07, .07]: B.cyl(M.orange, .045, .045, .2, 6, -.08, .2, z, t)
				B.box(M.dark, .3, .05, .05, .26, .07, 0, t); B.box(M.rust, .06, .08, .08, .42, .07, 0, t); B.flash_mesh(t, .48, .07, 0, .12, M.fire)
			else:
				B.cyl(M.rust, .04, .07, .12, 6, .05, .2, 0, t)
				for k in 3: B.cyl(tm.col if k % 2 else M.metal, .1 - k * .02, .1 - k * .02, .025, 8, .05, .27 + k * .04, 0, t)
				var orb := B.solo("orb", t, .05, .42, 0); B.ico(M.arc, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .06; B.nshadow[orb] = true
				B.flash_mesh(t, .05, .42, 0, .11, M.arcF)
		"kettle":
			# Kettle Ram: a boiler on tracks behind a huge iron ram, puffing steam
			tracks.call(.78, .25, .15); B.box(M.rust, .6, .16, .42, -.05, .23, 0, body)
			B.cyl(M.iron, .17, .17, .52, 8, -.1, .42, 0, body, Vector3(0, 0, PI / 2)); B.cyl(tm.col, .175, .175, .06, 8, -.1, .42, 0, body, Vector3(0, 0, PI / 2))
			B.cyl(M.rust, .04, .05, .26, 6, -.28, .62, 0, body); B.cyl(M.fire, .035, .035, .02, 6, -.28, .76, 0, body)
			B.prism(M.metal2, .28, .26, .5, .4, .26, 0, body); B.box(M.dark, .06, .3, .52, .3, .26, 0, body)
			B.flash_mesh(body, .55, .26, 0, .1, M.fire)
		"howler":
			# Big Howler: a siege mortar the size of a chimney on a heavy tracked carriage
			tracks.call(.78, .26, .14); B.box(M.rust, .7, .14, .46, 0, .21, 0, body); B.box(tm.col, .72, .04, .48, 0, .29, 0, body)
			var t := B.grp(body, "tur", Vector3(-.08, .3, 0))
			B.box(M.iron, .34, .12, .36, 0, .05, 0, t)
			var tube := B.solo("tube", t, .08, .2, 0, Vector3(0, 0, -.8)); B.cyl(M.rust, .1, .13, .62, 8, 0, 0, 0, tube); B.cyl(tm.col, .14, .14, .05, 8, 0, -.18, 0, tube); B.cyl(M.dark, .11, .11, .04, 8, 0, .31, 0, tube)
			for z in [-.2, .2]: B.box(M.dark, .05, .2, .05, -.12, .1, z, t, Vector3(0, 0, .5))
			B.flash_mesh(t, .38, .46, 0, .16, M.fire)
		"jugg":
			# Foundry Juggernaut: a rolling foundry, four tracks, twin long guns, side flamers and three smokestacks
			for z in [-.36, .36]:
				B.box(M.tire, 1.1, .2, .18, 0, .1, z, body); B.box(M.tire, 1.1, .2, .18, 0, .1, z * 1.55, body)
			B.box(M.rust, 1.0, .26, .9, 0, .33, 0, body); B.box(tm.col, 1.02, .06, .92, 0, .48, 0, body); B.prism(M.iron, .26, .18, .9, .54, .3, 0, body)
			for k in 3:
				B.cyl(M.iron, .06, .08, .42, 6, -.38, .66, -.22 + k * .22, body); B.cyl(M.fire, .05, .05, .02, 6, -.38, .88, -.22 + k * .22, body)
			for z in [-.5, .5]:
				B.box(M.iron, .18, .1, .1, .32, .32, z, body); B.box(M.dark, .12, .04, .04, .45, .32, z, body)
			var t := B.grp(body, "tur", Vector3(.02, .52, 0))
			B.box(M.iron, .5, .2, .46, 0, .1, 0, t); B.prism(tm.dk, .22, .12, .46, -.34, .08, 0, t); B.box(M.fire, .02, .04, .2, .25, .14, 0, t)
			for z in [-.1, .1]:
				B.box(M.rust, .7, .08, .08, .55, .1, z, t); B.box(M.dark, .1, .11, .11, .9, .1, z, t)
			B.flash_mesh(t, .96, .1, 0, .16)
		"ironclad":
			# River Ironclad: a flat armoured hull, a squat mortar turret, twin stacks and bow flamers
			B.prism(M.iron, .95, .14, .46, 0, .1, 0, body); B.box(M.rust, .9, .1, .44, -.02, .17, 0, body); B.box(M.dark, .9, .03, .42, -.02, .225, 0, body); B.box(tm.col, .92, .04, .08, -.02, .24, 0, body)
			B.prism(M.rust, .24, .1, .42, .5, .14, 0, body)
			for z in [-.1, .1]:
				B.cyl(M.iron, .05, .06, .3, 6, -.3, .4, z, body); B.cyl(M.fire, .04, .04, .02, 6, -.3, .56, z, body)
			for z in [-.16, .16]: B.box(M.dark, .14, .04, .04, .5, .24, z, body)
			var t := B.grp(body, "tur", Vector3(.08, .28, 0))
			B.cyl(M.iron, .15, .18, .12, 8, 0, .05, 0, t)
			var tube := B.solo("tube", t, .02, .16, 0, Vector3(0, 0, -.9)); B.cyl(M.rust, .07, .09, .34, 7, 0, 0, 0, tube)
			B.flash_mesh(t, .2, .33, 0, .13, M.fire)
		"crawler":
			# Ore Crawler: a slow armoured hopper with a toothed scoop and a furnace glow inside
			tracks.call(.82, .28, .15)
			B.box(M.rust, .58, .24, .5, -.08, .26, 0, body); B.box(tm.col, .18, .26, .34, .3, .33, 0, body); B.box(M.fire, .02, .06, .22, .395, .36, 0, body)
			B.box(M.dark, .42, .03, .42, -.12, .39, 0, body)
			var cargo := B.solo("cargo", body, -.12, .4, 0); B.box(M.goldGlow, .38, 1, .38, 0, 0, 0, cargo)
			var scoop := B.solo("scoop", body, .46, .1, 0); B.box(M.iron, .1, .14, .56, 0, 0, 0, scoop)
			for k in 4: B.box(M.metal2, .05, .04, .04, .06, -.06, -.21 + k * .14, scoop)
		"gyro":
			# Gyro Hammer: an open-frame gyrocopter with a big gun slung under it
			B.box(M.rust, .42, .12, .16, 0, 0, 0, body); B.box(tm.col, .44, .04, .17, 0, .07, 0, body); B.box(M.dark, .1, .08, .12, .18, .04, 0, body)
			B.box(M.iron, .4, .04, .04, -.38, .02, 0, body); B.box(tm.dk, .03, .14, .1, -.58, .07, 0, body); B.rotor(body, "tr", -.6, .1, 0, .14, null, Vector3(0, 0, PI / 2))
			B.cyl(M.dark, .03, .03, .14, 5, 0, .12, 0, body); B.rotor(body, "rot", 0, .2, 0, .85)
			B.box(M.rust, .4, .06, .06, .12, -.1, 0, body); B.box(M.dark, .06, .08, .08, .33, -.1, 0, body); B.flash_mesh(body, .38, -.1, 0, .1)
		"zeppelin":
			# Ember Zeppelin: a patched gas bag over a gondola full of firebombs, a big pusher prop
			B.ico(M.sandbag, 1, 0, .22, 0, body, Vector3(.62, .22, .22)); B.ico(tm.col, 1, 0, .22, 0, body, Vector3(.5, .225, .1))
			for x in [-.3, 0.0, .3]: B.box(M.dark, .02, .46, .02, x, .22, 0, body)
			B.box(M.rust, .4, .1, .14, 0, -.06, 0, body); B.box(M.fire, .3, .02, .1, 0, -.115, 0, body)
			for z in [-.12, .12]: B.box(tm.dk, .12, .14, .02, -.56, .22, z, body)
			B.rotor(body, "tr", -.68, .22, 0, .24, null, Vector3(0, 0, PI / 2))
			B.flash_mesh(body, 0, -.14, 0, .14, M.fire)
		"bulwark":
			tracks.call(.82, .27, .16); B.box(tm.col, .72, .16, .44, 0, .24, 0, body); B.box(tm.dk, .14, .1, .44, .38, .2, 0, body); B.box(P.metal2, .74, .12, .06, 0, .22, .3, body); B.box(P.metal2, .74, .12, .06, 0, .22, -.3, body)
			var t := B.grp(body, "tur", Vector3(-.06, .32, 0))
			B.box(tm.col, .38, .15, .34, 0, .08, 0, t); B.box(tm.dk, .12, .12, .36, -.22, .08, 0, t)
			for z in [-.07, .07]:
				B.box(P.metal2, .46, .055, .055, .4, .09, z, t); B.box(M.dark, .07, .08, .08, .62, .09, z, t)
			B.flash_mesh(t, .68, .09, 0, .12)
		"arcc":
			tracks.call(.66, .22, .13); B.box(M.ashM2, .56, .14, .36, 0, .21, 0, body); B.box(tm.col, .58, .04, .38, 0, .29, 0, body)
			B.cyl(M.ashM, .09, .14, .16, 6, -.02, .37, 0, body)
			for k in 3: B.cyl(tm.col if k % 2 else M.metal, .16 - k * .03, .16 - k * .03, .04, 8, -.02, .47 + k * .08, 0, body)
			B.cyl(M.ashM, .03, .03, .22, 5, -.02, .62, 0, body)
			var orb := B.solo("orb", body, -.02, .76, 0); B.ico(M.arc, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .08; B.nshadow[orb] = true
			B.flash_mesh(body, -.02, .76, 0, .14, M.arcF)
		"arty":
			tracks.call(.62, .2, .12); B.box(tm.col, .6, .12, .36, 0, .18, 0, body); B.box(P.gear, .18, .1, .3, .22, .28, 0, body)
			var t := B.grp(body, "tur", Vector3(-.12, .26, 0))
			B.box(tm.dk, .24, .08, .26, 0, .04, 0, t)
			var tube := B.solo("tube", t, .12, .2, 0, Vector3(0, 0, -.9)); B.cyl(P.metal2, .06, .075, .5, 6, 0, 0, 0, tube)
			B.box(M.dark, .06, .1, .3, -.05, .08, 0, t); B.flash_mesh(t, .32, .37, 0, .1)
		"harv":
			tracks.call(.74, .26, .13)
			B.box(M.harv, .52, .22, .48, -.06, .24, 0, body); B.box(tm.col, .17, .24, .32, .28, .32, 0, body); B.box(M.glass, .02, .08, .26, .37, .37, 0, body)
			B.box(M.dark, .38, .03, .38, -.1, .36, 0, body)
			var cargo := B.solo("cargo", body, -.1, .37, 0); B.box(M.goldGlow, .34, 1, .34, 0, 0, 0, cargo)
			var scoop := B.solo("scoop", body, .42, .1, 0); B.box(M.metal, .08, .12, .52, 0, 0, 0, scoop)
		"railtank":
			# Railtank: a long low hull and a rail gun as long as the tank, with blue coils down the barrel
			tracks.call(.76, .22, .12); B.box(tm.col, .68, .1, .36, 0, .19, 0, body); B.prism(tm.dk, .2, .08, .36, .36, .18, 0, body); B.box(P.metal2, .7, .04, .08, 0, .19, .23, body); B.box(P.metal2, .7, .04, .08, 0, .19, -.23, body)
			var t := B.grp(body, "tur", Vector3(-.1, .25, 0))
			B.box(tm.col, .3, .1, .26, 0, .05, 0, t); B.box(M.white, .22, .03, .2, -.02, .11, 0, t)
			B.box(P.metal2, .74, .04, .03, .42, .07, .035, t); B.box(P.metal2, .74, .04, .03, .42, .07, -.035, t)
			for k in 5: B.box(M.cyan, .03, .055, .1, .16 + k * .13, .07, 0, t)
			B.flash_mesh(t, .82, .07, 0, .1, M.glowC)
		"walker":
			# Sentinel Walker: a tall two-legged machine, a white armoured pod, twin lasers
			var l1 := B.solo("legL", body, 0, 0, -.2); var l2 := B.solo("legR", body, 0, 0, .2)
			for lg in [l1, l2]:
				B.box(P.metal2, .1, .34, .1, .05, .5, 0, lg, Vector3(0, 0, .35)); B.box(P.metal, .09, .36, .09, .03, .2, 0, lg, Vector3(0, 0, -.3)); B.box(M.dark, .26, .05, .16, .04, .03, 0, lg)
				B.cyl(M.cyan, .04, .04, .11, 6, -.01, .36, 0, lg, Vector3(PI / 2, 0, 0))
			var t := B.grp(body, "tur", Vector3(0, .66, 0))
			B.box(tm.col, .42, .2, .34, 0, .1, 0, t); B.prism(M.white, .44, .1, .36, 0, .24, 0, t); B.box(M.glass, .04, .08, .22, .21, .12, 0, t); B.box(tm.dk, .14, .14, .3, -.26, .1, 0, t)
			for z in [-.22, .22]:
				B.box(P.metal2, .16, .1, .08, .06, .1, z, t); B.cyl(M.cyan, .022, .022, .34, 6, .3, .1, z, t, Vector3(0, 0, PI / 2))
			B.flash_mesh(t, .5, .1, .22, .08, M.glowC)
		"hydrofoil":
			# Hydrofoil Monitor: a slim white hull riding high on two foils, a rail gun forward
			B.prism(M.white, .8, .09, .22, 0, .17, 0, body); B.box(tm.col, .5, .06, .2, -.08, .23, 0, body); B.box(M.glass, .12, .06, .16, .06, .28, 0, body)
			for x in [-.28, .26]:
				B.box(P.metal2, .04, .14, .03, x, .08, .14, body); B.box(P.metal2, .04, .14, .03, x, .08, -.14, body); B.box(M.cyan, .1, .015, .4, x, .02, 0, body)
			var t := B.grp(body, "tur", Vector3(.2, .28, 0))
			B.cyl(tm.col, .08, .1, .07, 6, 0, .035, 0, t); B.box(P.metal2, .5, .03, .03, .26, .06, 0, t); B.box(M.cyan, .3, .02, .045, .26, .06, 0, t); B.flash_mesh(t, .54, .06, 0, .09, M.glowC)
		"spotter":
			# Spotter Drone: a small disc with one big blue eye underneath
			B.cyl(M.white, .16, .2, .05, 8, 0, 0, 0, body); B.cyl(tm.col, .1, .12, .04, 8, 0, .04, 0, body); B.ico(M.cyan, .06, .06, -.05, 0, body)
			B.box(M.dark, .01, .14, .01, -.1, .1, 0, body); B.rotor(body, "rot", 0, .08, 0, .5)
		"hornets":
			# Hornet Drone: a palm-sized dart with two rotors and a needle gun
			B.prism(tm.col, .2, .04, .09, 0, 0, 0, body); B.box(M.cyan, .03, .02, .05, .06, .02, 0, body); B.box(M.dark, .12, .015, .015, .12, -.02, 0, body)
			B.rotor(body, "rot0", 0, .04, .09, .16, tm.dk); B.rotor(body, "rot1", 0, .04, -.09, .16, tm.dk); B.flash_mesh(body, .2, -.02, 0, .04)
		"dropship", "pk_wing", "kite":
			# Kite Dropship: a broad lifting body on four tilt fans with a cargo pod slung under it
			B.box(tm.col, .7, .12, .34, 0, .02, 0, body); B.prism(M.white, .3, .1, .34, .42, .02, 0, body); B.box(M.glass, .08, .06, .26, .46, .07, 0, body); B.box(tm.dk, .2, .16, .1, -.38, .1, 0, body)
			var i := 0
			for xz in [[.26, .34], [.26, -.34], [-.26, .34], [-.26, -.34]]:
				B.box(P.metal2, .08, .04, .2, xz[0], .03, xz[1] * .75, body); B.cyl(P.metal2, .13, .13, .05, 8, xz[0], .03, xz[1], body)
				B.rotor(body, "rot%d" % i, xz[0], .07, xz[1], .24, tm.dk); i += 1
			B.box(M.olive2, .4, .16, .24, 0, -.14, 0, body); B.box(M.gold, .42, .03, .26, 0, -.14, 0, body)
		"pk_strike":
			# a package: crates on a pallet (only ever seen as a build button)
			B.box(M.olive2, .3, .26, .3, -.14, .15, 0, body); B.box(M.olive2, .24, .2, .24, .18, .12, .05, body); B.box(M.gold, .32, .03, .32, -.14, .2, 0, body); B.box(tm.col, .26, .03, .26, .18, .16, .05, body)
		"skyhawk":
			B.box(tm.col, .5, .14, .17, 0, 0, 0, body); B.box(M.glass, .14, .1, .15, .25, -.01, 0, body); B.box(tm.dk, .5, .04, .18, 0, -.07, 0, body)
			B.box(tm.col, .42, .05, .05, -.42, .03, 0, body); B.box(tm.dk, .03, .14, .1, -.62, .07, 0, body); B.rotor(body, "tr", -.62, .07, .06, .16, null, Vector3(PI / 2, 0, 0))
			B.box(M.dark, .06, .03, .5, 0, -.02, 0, body)
			for z in [-.24, .24]: B.cyl(M.dark, .03, .03, .16, 6, 0, -.05, z, body, Vector3(0, 0, PI / 2))
			for z in [-.09, .09]: B.box(M.dark, .42, .02, .02, 0, -.16, z, body)
			B.box(M.dark, .06, .12, .06, 0, .12, 0, body)
			B.rotor(body, "rot", 0, .19, 0, .95); B.flash_mesh(body, .12, -.05, .24, .08)
		# ---- naval and air, phase 4: the Choir's sea and sky
		"leviathan":
			# Leviathan: a crystal-backed whale that was once a ship's crew, its maw glowing green, seams of glass along its flanks
			for k in 6:
				var sx: float = .3 - abs(k - 1.5) * .045
				B.ico(tm.dk if k % 2 else M.stone2, 1, .7 - k * .3, .1, 0, body, Vector3(sx + .05, sx * .55, sx * .9))
			B.ico(M.glowG, 1, .9, .1, 0, body, Vector3(.06, .05, .12)); B.box(M.bone, .14, .02, .2, .86, .02, 0, body)
			B.cluster(body, .2, .25, 0, 7, .6, 5); B.cluster(body, -.3, .22, .06, 5, .45, 9); B.cluster(body, -.75, .15, -.05, 3, .3, 2)
			B.box(M.stone2, .14, .03, .42, -.95, .1, 0, body); B.box(tm.dk, .1, .02, .3, -.86, .11, 0, body)
			B.flash_mesh(body, 1.0, .1, 0, .15, M.glowG)
		"shrike":
			# Shrike: once a gull, now glass: swept crystal wings and a glowing throat
			B.ico(M.stone2, 1, 0, 0, 0, body, Vector3(.1, .04, .04)); B.gem(M.glowG, .03, .03, .03, .1, 0, 0, body)
			for z in [-1, 1]: B.gem(M.cryst, .08, .02, .2, -.02, .02, z * .12, body, Vector3(0, z * .5, 0))
			B.gem(M.crystD, .08, .02, .05, -.12, 0, 0, body)
		"bloat":
			# Bloat: a drifting bladder of crystal milk, spikes on top, tendrils hanging under it
			B.ico(M.bone, 1, 0, .2, 0, body, Vector3(.28, .24, .28)); B.ico(M.glowG, 1, 0, .2, 0, body, Vector3(.2, .25, .2))
			B.cluster(body, 0, .38, 0, 5, .25, 7)
			for k in 5: B.box(M.stone2, .02, .3, .02, cos(k * 1.26) * .14, -.08, sin(k * 1.26) * .14, body, Vector3(sin(k) * .2, 0, cos(k) * .2))
		# ---- naval and air, phase 3: the Vanguard's fleet and jets
		"aegis":
			# Aegis Cruiser: a long white hull, a stepped bridge, two rail turrets, point lasers and a shield mast
			B.prism(M.white, 1.7, .16, .5, 0, .12, 0, body); B.box(P.metal2, 1.5, .1, .46, -.1, .22, 0, body); B.box(tm.col, 1.52, .03, .1, -.1, .28, .2, body); B.box(tm.col, 1.52, .03, .1, -.1, .28, -.2, body)
			B.box(M.white, .46, .2, .34, -.2, .37, 0, body); B.box(M.white, .3, .14, .26, -.24, .53, 0, body); B.box(M.glass, .04, .08, .24, .05, .5, 0, body)
			B.cyl(P.metal2, .03, .03, .5, 6, -.36, .8, 0, body); var ring := B.grp(body, "spin", Vector3(-.36, 1.0, 0)); B.torus(M.cyan, .13, .02, 4, 12, ring)
			for z in [-.17, .17]: B.ico(M.white, .06, -.55, .33, z, body); B.box(M.cyan, .1, .02, .02, -.48, .35, z, body)
			for tp in [[.45, "tur"], [-.72, "tur2"]]:
				var t := B.grp(body, tp[1], Vector3(tp[0], .3, 0), Vector3(0, 0 if tp[0] > 0 else PI, 0))
				B.cyl(tm.col, .12, .14, .08, 8, 0, .04, 0, t); B.box(M.white, .2, .07, .2, .02, .1, 0, t)
				for z in [-.04, .04]: B.box(P.metal2, .5, .03, .03, .3, .1, z, t)
				B.box(M.cyan, .3, .02, .05, .28, .1, 0, t)
			B.flash_mesh(body, 1.0, .4, 0, .12, M.glowC)
		"manta":
			# Manta Hover-Lander: a wide flat hover skirt, a ramp in the bow, two big ducted fans aft
			B.cyl(M.dark, .36, .4, .1, 10, 0, .06, 0, body)
			B.box(tm.col, .62, .12, .46, 0, .17, 0, body); B.prism(M.white, .22, .1, .46, .36, .16, 0, body); B.box(M.glass, .1, .05, .16, .14, .26, .12, body)
			for z in [-.14, .14]:
				B.cyl(P.metal2, .12, .12, .05, 10, -.34, .3, z, body, Vector3(0, 0, PI / 2)); B.rotor(body, "rot%d" % int(z > 0), -.34, .3, z, .2, tm.dk, Vector3(0, 0, PI / 2))
			B.box(M.gold, .64, .02, .48, 0, .11, 0, body)
		"lance":
			# Lance Interceptor: a needle-nosed delta jet with missiles under the wings and a blue exhaust
			B.prism(tm.col, .5, .06, .12, .05, 0, 0, body); B.box(M.white, .34, .05, .1, -.15, 0, 0, body); B.box(M.glass, .1, .04, .06, .12, .04, 0, body)
			B.box(tm.dk, .2, .015, .5, -.12, -.01, 0, body); B.box(tm.dk, .1, .015, .62, -.18, -.01, 0, body)
			for z in [-1, 1]: B.box(M.white, .14, .02, .02, -.08, -.04, z * .2, body)
			B.box(tm.dk, .1, .1, .015, -.3, .06, 0, body); B.box(M.glowC, .03, .04, .06, -.33, 0, 0, body)
			B.flash_mesh(body, .3, 0, 0, .05)
		"talon":
			# Talon Strike Bomber: a black flying wing, a single cyan seam, the bomb bay glowing open
			B.prism(M.dark, .5, .05, 1.1, 0, 0, 0, body); B.prism(tm.dk, .34, .08, .3, .06, .03, 0, body)
			for z in [-1, 1]: B.box(M.dark, .12, .03, .2, -.22, 0, z * .42, body)
			B.box(M.cyan, .02, .015, .8, .1, .03, 0, body); B.box(M.fire, .14, .01, .1, -.05, -.03, 0, body)
		# ---- naval and air, phase 2: the Pact's iron navy and its Hauler
		"dread":
			# Dreadnought: a towering iron hull, three twin-gun turrets, a bridge tower, two great stacks and flak tubs
			B.prism(M.iron, 2.0, .22, .62, 0, .14, 0, body); B.box(M.rust, 1.8, .14, .6, -.1, .28, 0, body); B.box(M.dark, 1.8, .03, .56, -.1, .36, 0, body); B.box(tm.col, 1.82, .05, .06, -.1, .37, .3, body); B.box(tm.col, 1.82, .05, .06, -.1, .37, -.3, body)
			B.box(M.iron, .36, .34, .36, -.08, .55, 0, body); B.box(M.rust, .26, .18, .3, -.1, .8, 0, body); B.box(M.winLit, .02, .04, .24, .03, .82, 0, body); B.cyl(M.dark, .02, .02, .3, 5, -.12, 1.03, 0, body)
			for x in [-.45, -.65]: B.cyl(M.iron, .08, .1, .5, 7, x, .6, 0, body); B.cyl(M.fire, .065, .065, .02, 7, x, .86, 0, body)
			for z in [-.26, .26]:
				B.cyl(M.iron, .06, .07, .06, 6, -.3, .42, z, body)
				for k in 2: B.box(M.dark, .14, .02, .02, -.24, .46, z + (k - .5) * .04, body, Vector3(0, 0, .6))
			for tp in [[.7, "tur", 0.0], [.36, "tur2", 0.0], [-.92, "tur3", PI]]:
				var t := B.grp(body, tp[1], Vector3(tp[0], .4 + (.1 if tp[1] == "tur2" else 0.0), 0), Vector3(0, tp[2], 0))
				B.cyl(M.iron, .15, .17, .1, 8, 0, .05, 0, t); B.box(M.rust, .26, .1, .24, .02, .12, 0, t)
				for z in [-.05, .05]: B.cyl(M.dark, .03, .035, .4, 6, .3, .13, z, t, Vector3(0, 0, PI / 2))
			B.flash_mesh(body, 1.1, .55, 0, .2, M.fire)
		"flakb":
			# Flak Barge: a squat armoured raft carrying a quad flak mount behind a shield
			B.prism(M.iron, .64, .12, .32, 0, .08, 0, body); B.box(M.rust, .54, .06, .3, -.04, .17, 0, body); B.box(tm.col, .56, .03, .06, -.04, .21, 0, body)
			var t := B.grp(body, "tur", Vector3(.02, .24, 0))
			B.cyl(M.iron, .1, .12, .06, 6, 0, .03, 0, t); B.box(M.rust, .04, .14, .22, .1, .1, 0, t)
			for z in [-.06, -.02, .02, .06]: B.box(M.dark, .26, .02, .02, .12, .16, z, t, Vector3(0, 0, .7))
			B.flash_mesh(t, .22, .3, 0, .08)
		"barge":
			# Landing Barge: a blunt steel box with a bow ramp, an open well and a tank riding inside
			B.box(M.iron, .9, .16, .5, 0, .1, 0, body); B.box(M.rust, .9, .08, .06, 0, .22, .22, body); B.box(M.rust, .9, .08, .06, 0, .22, -.22, body)
			B.box(M.rust, .06, .2, .5, .46, .2, 0, body, Vector3(0, 0, -.25)); B.box(tm.col, .08, .03, .52, .48, .3, 0, body)
			B.box(M.iron, .18, .2, .5, -.4, .3, 0, body); B.box(M.winLit, .02, .04, .3, -.3, .34, 0, body); B.cyl(M.iron, .04, .05, .2, 6, -.45, .5, .12, body)
			B.box(M.ashM2, .4, .1, .26, .06, .24, 0, body); B.box(tm.dk, .2, .08, .18, .04, .32, 0, body); B.box(M.dark, .26, .03, .03, .26, .33, 0, body)
		"dredger":
			# Dredger: a slow hull with a bucket chain over the bow, scraping aurite off the reef
			B.box(M.iron, .8, .16, .42, 0, .1, 0, body); B.box(M.rust, .3, .24, .38, -.24, .3, 0, body); B.box(tm.col, .32, .04, .4, -.24, .44, 0, body); B.cyl(M.iron, .04, .05, .24, 6, -.32, .55, 0, body)
			B.box(M.dark, .36, .04, .32, .1, .2, 0, body); var cargo := B.solo("cargo", body, .1, .22, 0); B.box(M.goldGlow, .3, .08, .28, 0, 0, 0, cargo)
			B.box(M.iron, .6, .04, .04, .4, .2, .08, body, Vector3(0, 0, -.7)); B.box(M.iron, .6, .04, .04, .4, .2, -.08, body, Vector3(0, 0, -.7))
			for k in 4: B.box(M.rust, .06, .05, .12, .24 + k * .1, .38 - k * .1, 0, body)
		"mudskip":
			# Mudskipper: an amphibious tank, a boat-bowed hull on tracks, a snorkel and a short howitzer
			tracks.call(.66, .22, .12)
			B.prism(M.ashM2, .7, .14, .4, .02, .22, 0, body); B.box(tm.col, .5, .04, .38, -.06, .3, 0, body); B.cyl(M.dark, .03, .03, .3, 5, -.24, .45, .14, body)
			var t := B.grp(body, "tur", Vector3(-.04, .32, 0))
			B.cyl(M.ashM, .13, .15, .1, 7, 0, .05, 0, t); B.cyl(M.dark, .045, .05, .3, 6, .2, .07, 0, t, Vector3(0, 0, PI / 2))
			B.flash_mesh(t, .37, .07, 0, .1)
		"hauler":
			# Hauler Zeppelin: a long ribbed gas bag over a crane gondola, a tank slung in chains below
			B.ico(M.sandbag, 1, 0, .3, 0, body, Vector3(.85, .26, .26)); B.ico(tm.col, 1, 0, .3, 0, body, Vector3(.7, .265, .08))
			for x in [-.45, -.15, .15, .45]: B.box(M.dark, .02, .54, .02, x, .3, 0, body)
			B.box(M.rust, .6, .1, .2, 0, -.02, 0, body); B.box(M.winLit, .5, .03, .02, 0, 0, .1, body)
			for z in [-.14, .14]: B.box(tm.dk, .16, .18, .02, -.8, .3, z, body)
			B.rotor(body, "tr", -.92, .3, 0, .3, null, Vector3(0, 0, PI / 2))
			for xz in [[-.15, -.08], [.15, -.08], [-.15, .08], [.15, .08]]: B.box(M.dark, .01, .2, .01, xz[0], -.16, xz[1], body)
			B.box(M.ashM2, .36, .1, .22, 0, -.3, 0, body); B.box(tm.dk, .18, .07, .14, 0, -.22, 0, body)
		"wasp":
			B.ico(tm.col, 1, 0, 0, 0, body, Vector3(.15, .07, .12)); B.box(M.ashM2, .12, .04, .08, .06, -.06, 0, body); B.box(M.arc, .03, .03, .06, .13, 0, 0, body)
			var i := 0
			for xz in [[.17, .17], [.17, -.17], [-.17, .17], [-.17, -.17]]:
				B.box(M.ashM2, .03, .025, .26, xz[0] / 2, 0, xz[1] / 2, body, Vector3(0, atan2(xz[0], xz[1]), 0))
				B.cyl(M.ashM2, .03, .03, .05, 6, xz[0], .02, xz[1], body)
				B.rotor(body, "rot%d" % i, xz[0], .05, xz[1], .18, tm.dk); i += 1
			B.box(M.dark, .14, .025, .025, .1, -.08, 0, body); B.flash_mesh(body, .2, -.08, 0, .06)
	body.scale *= vis_k(type)
	if type == "dread" or type == "aegis" or type == "leviathan": body.scale *= 1.5   # a capital ship towers over the river boats
	elif type in ["barge", "dredger", "hauler", "manta"]: body.scale *= 1.2
	# selection ring
	var r: float = D.UN[type].r / 32.0 * 1.45
	var ring := B.grp(g, "sel", Vector3(0, .035, 0)); ring.visible = false
	_ring(B, ring, r * 0.82, r, Color(0.5, 0.84, 0.56, 0))
	B.nshadow[ring] = true
	if lv > 1:
		# a mutated Choir form: crystal has broken out along its back
		var k: float = D.UH.get(type, .5) / body.scale.x
		B.cluster(body, -.08 * k * 2.0, k * .62, 0, 5, k * .7, 11); B.cluster(body, .04, k * .5, k * .22, 3, k * .4, 4)
	return B.finish()

static func _ring(B: Builder, par: Node3D, r0: float, r1: float, c: Color) -> void:
	var b: Array = B.buf(par); var n := 20
	for i in n:
		var a0 := TAU * i / n; var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0); var p1 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var p2 := Vector3(cos(a1) * r1, 0, sin(a1) * r1); var p3 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		for tri in [[p0, p1, p2], [p0, p2, p3]]:
			# facing up, clockwise seen from above
			var a: Vector3 = tri[0]; var bb: Vector3 = tri[1]; var cc: Vector3 = tri[2]
			if (bb - a).cross(cc - a).y < 0: var tmp := bb; bb = cc; cc = tmp
			b[0].append(a); b[0].append(cc); b[0].append(bb)
			for k in 3: b[1].append(Vector3.UP); b[2].append(c); b[3].append(Vector2.ZERO); b[4].append(-1)

static func bld_model(type: String, team: int, fac: String, lv := 1) -> Node3D:
	var B := Builder.new(team, fac); var M := MAT; var tm := B.tm; var P := B.P
	var g := B.root
	var body := B.grp(g, "body")
	var d: Dictionary = D.BLD[type]; var w: float = d.w; var h: float = d.h
	if type != "wall" and type != "helipad" and type != "thorn" and not d.sea: B.box(P.conc, w - .1, .12, h - .1, 0, .06, 0, body)
	var own: bool = fac == "choir" and type == "hq"
	if own:
		# the Choir's Yard is the old shaft the miners never left: a timber headframe over the pit, swallowed by one great bloom of crystal
		B.ico(M.earth, 1, 0, .2, -.1, body, Vector3(1.3, .5, 1.15)); B.ico(M.moss, 1, -.6, .42, -.5, body, Vector3(.5, .25, .45)); B.cyl(M.earthC, 1.36, 1.4, .05, 8, 0, .14, 0, body); B.torus(tm.col, 1.3, .035, 4, 16, B.grp(body, "band", Vector3(0, .17, 0)))
		B.box(M.dark, .7, .5, .4, .1, .35, .85, body)
		for x in [-.3, .5]: B.box(M.olive2, .09, .6, .09, x, .42, 1.02, body)
		B.box(M.olive2, 1.0, .09, .11, .1, .74, 1.02, body); B.box(tm.col, .5, .08, .02, .1, .74, 1.085, body)
		for c in [[-.25, -.1], [.75, -.1], [-.25, .6], [.75, .6]]:
			B.pipe(M.olive2, Vector3(c[0], .4, c[1]), Vector3(.25 + (c[0] - .25) * .25, 1.75, .25 + (c[1] - .25) * .25), .05, body)
		B.box(M.olive2, .5, .06, .5, .25, 1.75, .25, body); B.box(M.olive2, .7, .05, .06, .25, 1.2, -.02, body); B.box(M.olive2, .7, .05, .06, .25, 1.2, .52, body)
		var wh := B.grp(body, "wheel", Vector3(.25, 1.95, .25), Vector3(0, 0, PI / 2)); B.torus(M.stone2, .2, .03, 4, 10, wh)
		B.cluster(body, -.55, .45, -.45, 7, 1.5, 3); B.cluster(body, .7, .4, -.6, 5, .8, 8); B.cluster(body, -.95, .3, .35, 4, .6, 5); B.cluster(body, .25, .5, .25, 4, .9, 12)
		var hrt := B.solo("heart", body, .1, .3, .88); B.ico(M.glowG, .16, 0, 0, 0, hrt); B.nshadow[hrt] = true
	match ("" if own else type):
		"hq":
			B.box(P.metal, 2.3, .85, 1.5, -.15, .55, -.55, body); B.box(tm.col, 2.32, .1, 1.52, -.15, .86, -.55, body)
			B.box(P.metal2, 1.1, .5, 1.0, -.5, 1.2, -.6, body); B.box(M.glass, 1.12, .1, .7, -.5, 1.28, -.55, body)
			B.cyl(M.dark, .05, .05, .55, 5, .85, 1.2, -.8, body)
			var dish := B.grp(body, "spin", Vector3(.85, 1.5, -.8)); B.cone(P.metal, 6, .36, .14, .36, .05, 0, 0, dish, Vector3(0, 0, -1.2))
			B.box(M.dark, 1.6, .03, .8, 0, .135, .85, body)
			for x in [-.5, 0, .5]: B.box(M.gold, .36, .035, .1, x, .14, .85, body, Vector3(0, .6, 0))
			var bl := B.solo("blink", body, -1.05, 1.47, -.15); B.ico(M.redLight, .06, 0, 0, 0, bl); B.nshadow[bl] = true
		"power":
			B.cyl(P.metal, .3, .42, 1.0, 7, -.4, .62, -.35, body); B.cyl(M.cyan, .3, .3, .05, 7, -.4, 1.13, -.35, body)
			B.cyl(P.metal, .26, .36, .8, 7, .42, .52, .4, body); B.cyl(M.cyan, .26, .26, .05, 7, .42, .93, .4, body)
			B.box(P.metal2, .5, .38, .6, .45, .31, -.45, body); B.box(tm.col, .52, .07, .62, .45, .46, -.45, body); B.box(M.dark, .4, .3, .3, -.4, .27, .45, body)
		"refinery":
			B.box(P.metal, 1.5, .8, 1.4, -.6, .5, -.6, body); B.box(tm.col, 1.52, .1, 1.42, -.6, .84, -.6, body)
			B.cyl(P.metal2, .55, .55, 1.0, 8, .8, .6, -.6, body); B.ico(M.goldGlow, 1, .8, 1.1, -.6, body, Vector3(.55, .32, .55))
			B.box(M.dark, .5, .12, .12, .2, .7, -.6, body)
			B.box(M.gold, 1.1, .04, .7, 0, .14, .95, body)
			for x in [-.35, 0, .35]: B.box(M.dark, .12, .046, .7, x, .142, .95, body)
		"barracks":
			B.box(M.olive, 1.6, .5, 1.3, 0, .37, -.1, body); B.prism(P.gear, 1.7, .42, 1.42, 0, .62, -.1, body); B.box(tm.col, 1.62, .07, 1.32, 0, .6, -.1, body)
			B.box(M.dark, .42, .33, .05, 0, .29, .56, body)
		"factory":
			B.box(P.metal, 2.6, .85, 1.9, 0, .52, -.35, body); B.box(tm.col, 2.62, .09, 1.92, 0, .9, -.35, body)
			for z in [-1.0, -.35, .3]: B.prism(P.metal2, 2.6, .32, .62, 0, .94, z, body)
			B.box(M.dark, 1.4, .62, .05, 0, .41, .61, body)
			for k in 5: B.box(M.gold, .1, .62, .06, -.56 + k * .28, .41, .62, body)
			B.box(M.dark, 1.4, .03, .6, 0, .135, 1.1, body)
		"sigmast":
			# Signal Mast: a thin lattice mast, three dishes, a light on top
			B.box(P.metal2, .5, .2, .5, 0, .22, 0, body); B.box(tm.col, .52, .05, .52, 0, .3, 0, body)
			B.cyl(P.metal, .04, .07, 1.7, 5, 0, 1.15, 0, body)
			for k in 3: B.box(M.dark, .3 - k * .06, .02, .02, 0, .8 + k * .4, 0, body, Vector3(0, k * 1.05, 0))
			for k in 3: B.cone(M.white, 6, .16, .08, .16, cos(k * 2.1) * .12, 1.25 + k * .22, sin(k * 2.1) * .12, body, Vector3(sin(k * 2.1) * 1.3, 0, -cos(k * 2.1) * 1.3))
			var bl := B.solo("blink", body, 0, 2.06, 0); B.ico(M.cyan, .06, 0, 0, 0, bl); B.nshadow[bl] = true
		"drill":
			# Deep Drill: a derrick over the bore, a pump house and a tank that fills with aurite
			B.box(P.metal, .7, .5, .8, -.5, .37, -.3, body); B.box(tm.col, .72, .07, .82, -.5, .63, -.3, body)
			B.cyl(M.tank, .3, .3, .7, 8, -.5, .47, .5, body); B.cyl(M.goldGlow, .26, .26, .04, 8, -.5, .84, .5, body)
			for xz in [[.15, -.35], [.85, -.35], [.15, .35], [.85, .35]]: B.pipe(P.metal2, Vector3(xz[0], .12, xz[1]), Vector3(.5 + (xz[0] - .5) * .25, 1.5, xz[1] * .25), .03, body)
			B.box(P.metal2, .5, .04, .5, .5, .75, 0, body); B.box(M.dark, .22, .1, .22, .5, 1.52, 0, body)
			var bit := B.solo("spin", body, .5, .62, 0); B.cyl(M.dark, .05, .05, 1.0, 6, 0, 0, 0, bit); B.cone(M.gold, 6, .1, .16, .1, 0, -.52, 0, bit, Vector3(PI, 0, 0))
			B.pipe(M.pipe, Vector3(.4, .2, 0), Vector3(-.2, .2, .5), .04, body)
		"lz":
			# Landing Zone: a marked pad, corner lights, a small control hut
			B.box(M.dark, 2.6, .04, 2.6, 0, .14, 0, body)
			var hg := B.grp(body, "h", Vector3(0, .165, 0))
			B.torus(M.hmark, .95, .04, 4, 20, B.grp(hg, "ring", Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			B.box(M.hmark, .1, .012, .8, -.3, 0, 0, hg); B.box(M.hmark, .1, .012, .8, .3, 0, 0, hg); B.box(M.hmark, .6, .012, .1, 0, 0, 0, hg)
			for xz in [[-1.2, -1.2], [1.2, -1.2], [-1.2, 1.2], [1.2, 1.2]]: B.lamp(body, xz[0], .2, xz[1], M.cyan)
			B.box(P.metal, .5, .4, .5, -1.05, .34, -1.05, body); B.box(tm.col, .52, .06, .52, -1.05, .56, -1.05, body); B.box(M.dark, .02, .5, .02, -1.2, .8, -1.2, body)
			B.stripes(body, 0, 1.25, 2.4, .165); B.stripes(body, 0, -1.25, 2.4, .165)
		"uplink":
			# Uplink: a big dish that tracks the sky over a low bunker
			B.box(P.metal, 1.5, .5, 1.2, 0, .37, -.1, body); B.box(tm.col, 1.52, .07, 1.22, 0, .62, -.1, body); B.box(M.glass, .8, .12, .02, 0, .42, .51, body)
			B.cyl(P.metal2, .1, .14, .6, 6, .2, .95, -.1, body)
			var dish := B.grp(body, "spin", Vector3(.2, 1.35, -.1)); B.cone(M.white, 8, 1.1, .3, 1.1, .1, .1, 0, dish, Vector3(0, 0, -1.0)); B.box(M.dark, .5, .02, .02, .28, .3, 0, dish, Vector3(0, 0, .57)); B.ico(M.cyan, .06, .5, .46, 0, dish)
			var bl := B.solo("blink", body, -.6, .75, -.5); B.ico(M.cyan, .05, 0, 0, 0, bl); B.nshadow[bl] = true
		"sentry":
			# Auto-Sentry: a slim white turret with twin guns and one blue eye
			B.cyl(P.metal, .22, .32, .3, 6, 0, .25, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .42, 0))
			B.box(M.white, .3, .16, .24, 0, .08, 0, t); B.box(tm.col, .12, .17, .25, -.1, .08, 0, t); B.box(M.cyan, .02, .05, .08, .155, .1, 0, t)
			for z in [-.15, .15]: B.box(M.dark, .34, .045, .045, .2, .07, z, t)
			B.flash_mesh(t, .4, .07, .15, .08)
		"pdl":
			# Point-Defence Laser: a ball mount with a long lens
			B.cyl(P.metal, .24, .34, .34, 6, 0, .27, 0, body); B.box(tm.col, .5, .05, .5, 0, .14, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .5, 0))
			B.ico(M.white, .19, 0, .08, 0, t); B.cyl(P.metal2, .05, .07, .4, 6, .2, .22, 0, t, Vector3(0, 0, -1.0)); B.cyl(M.cyan, .045, .045, .03, 6, .37, .33, 0, t, Vector3(0, 0, -1.0))
			B.flash_mesh(t, .42, .36, 0, .09, M.glowC)
		"dome":
			# Shield Dome: a ring of emitters round a glowing core
			B.cyl(P.metal, .5, .62, .34, 8, 0, .29, 0, body); B.cyl(tm.col, .52, .52, .05, 8, 0, .48, 0, body)
			for k in 6: B.box(P.metal2, .08, .5, .08, cos(k * TAU / 6) * .72, .37, sin(k * TAU / 6) * .72, body); 
			for k in 6: B.ico(M.cyan, .05, cos(k * TAU / 6) * .72, .66, sin(k * TAU / 6) * .72, body)
			var orb := B.solo("blink", body, 0, .72, 0); B.ico(M.glowC, .2, 0, 0, 0, orb); B.nshadow[orb] = true
			B.ico(M.cyan, .16, 0, .72, 0, body)
		"turret":
			B.cyl(P.metal, .3, .38, .32, 6, 0, .26, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .42, 0))
			B.cyl(tm.col, .2, .23, .16, 6, 0, .08, 0, t); B.box(M.dark, .42, .07, .07, .26, .09, 0, t); B.flash_mesh(t, .5, .09, 0, .1)
		"flak":
			B.cyl(P.metal, .32, .4, .3, 6, 0, .25, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .42, 0))
			B.box(tm.col, .3, .16, .3, 0, .08, 0, t)
			for z in [-.08, .08]: B.box(M.dark, .42, .05, .05, .18, .24, z, t, Vector3(0, 0, .75))
			B.flash_mesh(t, .34, .4, 0, .1)
		"repair":
			B.box(M.dark, 2.3, .03, 2.0, 0, .135, .15, body)
			for x in [-1.05, 1.05]:
				B.box(P.metal2, .16, 1.0, .16, x, .6, -.6, body); B.box(P.metal2, .16, 1.0, .16, x, .6, .75, body)
			B.box(P.metal, 2.3, .14, .18, 0, 1.08, -.6, body); B.box(P.metal, 2.3, .14, .18, 0, 1.08, .75, body); B.box(tm.col, 2.32, .06, .2, 0, 1.16, -.6, body)
			var arm := B.grp(body, "arm", Vector3(0, 1.0, .07)); B.box(P.metal2, .16, .1, 1.4, 0, 0, 0, arm)
			var tool := B.solo("tool", arm, 0, -.2, 0); B.box(M.dark, .1, .3, .1, 0, 0, 0, tool)
			var l1 := B.solo("lamp", body, 1.05, 1.2, -.6); B.ico(M.green, .07, 0, 0, 0, l1); B.nshadow[l1] = true
			var l2 := B.solo("lamp2", body, 1.05, 1.2, -.6); B.ico(M.goldGlow, .07, 0, 0, 0, l2); l2.visible = false; B.nshadow[l2] = true
			for x in [-.7, 0, .7]: B.box(M.gold, .4, .035, .08, x, .14, 1.05, body, Vector3(0, .5, 0))
		"thorn":
			# Thornglass: a hedge of crystal blades grown out of the ground
			B.cyl(M.earthC, .4, .46, .08, 6, 0, .04, 0, body)
			B.cluster(body, 0, .06, 0, 6, .62, 3); B.cluster(body, .22, .05, .2, 4, .42, 7); B.cluster(body, -.24, .05, -.18, 4, .46, 1); B.cluster(body, -.2, .05, .24, 3, .34, 5); B.cluster(body, .24, .05, -.22, 3, .36, 9)
		"wall":
			B.box(M.wall, .86, .48, .86, 0, .24, 0, body); B.box(M.wall2, .92, .07, .92, 0, .03, 0, body)
			for xz in [[-.27, -.27], [.27, -.27], [-.27, .27], [.27, .27]]: B.box(M.wall2, .22, .12, .22, xz[0], .53, xz[1], body)
		"comms":
			B.box(P.metal2, .8, .45, .6, -.4, .34, .35, body); B.box(tm.col, .82, .06, .62, -.4, .5, .35, body)
			for xz in [[.25, -.45], [.65, -.45], [.25, -.05], [.65, -.05]]:
				var x: float = xz[0]; var z: float = xz[1]
				B.box(P.metal, .05, 1.9, .05, x + (.08 if x < .45 else -.08), 1.05, z + (.08 if z < -.2 else -.08), body, Vector3(0, 0, -.06 if x < .45 else .06))
			for k in 4: B.box(P.metal, .42, .04, .42, .45, .45 + k * .42, -.25, body)
			var dish := B.grp(body, "spin", Vector3(.45, 2.0, -.25)); B.cone(P.metal, 6, .42, .16, .42, .1, 0, 0, dish, Vector3(0, 0, -1.3)); B.box(M.dark, .18, .03, .03, .2, 0, 0, dish)
			B.cone(P.metal, 6, .3, .12, .3, -.4, .75, .35, body, Vector3(0, 0, 1.1))
			var bl := B.solo("blink", body, .45, 2.2, -.25); B.ico(M.redLight, .05, 0, 0, 0, bl); B.nshadow[bl] = true
		"helipad":
			B.box(P.conc, 1.9, .08, 1.9, 0, .04, 0, body); B.box(M.dark, 1.6, .02, 1.6, 0, .09, 0, body)
			B.box(M.hmark, .12, .025, .7, -.25, .1, 0, body); B.box(M.hmark, .12, .025, .7, .25, .1, 0, body); B.box(M.hmark, .5, .025, .1, 0, .1, 0, body)
			for xz in [[-.85, -.85], [.85, -.85], [-.85, .85], [.85, .85]]: B.ico(M.green, .05, xz[0], .12, xz[1], body)
			B.box(P.metal2, .4, .35, .35, .72, .25, -.72, body); B.box(tm.col, .42, .05, .37, .72, .42, -.72, body)
		"tech":
			B.box(P.metal, 1.7, .55, 1.0, 0, .38, .3, body); B.box(tm.col, 1.72, .06, 1.02, 0, .63, .3, body)
			for k in 4: B.box(M.glowC, .22, .06, .02, -.6 + k * .4, .45, .81, body)
			B.ico(M.glass, .62, -.15, .42, -.35, body); B.box(P.metal2, .4, .7, .4, .55, .45, -.45, body)
			var bl := B.solo("blink", body, .55, .85, -.45); B.ico(M.cyan, .06, 0, 0, 0, bl)
		"kiln":
			# Furnace: a squat brick kiln with a glowing mouth and a tall stack
			B.cyl(M.brick, .55, .65, .7, 8, -.1, .47, -.1, body); B.cyl(tm.col, .57, .57, .06, 8, -.1, .8, -.1, body)
			B.box(M.fire, .3, .22, .05, -.1, .32, .5, body); B.box(M.dark, .4, .05, .07, -.1, .45, .5, body)
			B.cyl(M.rust, .13, .16, 1.1, 6, .5, .7, -.5, body); B.cyl(M.fire, .11, .11, .02, 6, .5, 1.26, -.5, body)
			B.box(M.sandbag, .4, .18, .3, .5, .21, .45, body)
		"hearth":
			# Hearth: a smoky longhouse with a fire pit out front
			B.box(M.timber, 1.0, .36, .8, 0, .3, -.05, body); B.prism(tm.col, 1.05, .3, .86, 0, .62, -.05, body)
			B.box(M.dark, .24, .24, .04, 0, .24, .36, body); B.cyl(M.iron, .1, .12, .4, 6, .3, .85, -.25, body)
			B.cyl(M.dark, .14, .16, .05, 8, -.3, .15, .4, body); B.cone(M.fire, 6, .08, .14, .08, -.3, .23, .4, body)
		"smelter":
			# Smelter: a blast furnace tower, an ore hopper and a slag spout
			B.box(M.iron, 1.4, .7, 1.3, -.6, .45, -.6, body); B.box(tm.col, 1.42, .08, 1.32, -.6, .82, -.6, body)
			B.cyl(M.rust, .4, .5, 1.3, 8, .75, .75, -.6, body); B.cyl(M.fire, .34, .34, .04, 8, .75, 1.41, -.6, body)
			B.box(M.dark, .5, .16, .16, .15, .7, -.6, body)
			B.box(M.gold, 1.1, .04, .7, 0, .14, .95, body)
			for x in [-.35, 0, .35]: B.box(M.dark, .12, .046, .7, x, .142, .95, body)
			B.box(M.fire, .1, .04, .3, 1.1, .2, -.1, body)
		"muster":
			# Muster Hall: a rough timber and sheet-iron hall with a big roll door and a horn
			B.box(M.timber, 1.6, .55, 1.3, 0, .4, -.1, body); B.prism(M.iron, 1.7, .4, 1.42, 0, .68, -.1, body); B.box(tm.col, 1.62, .07, 1.32, 0, .66, -.1, body)
			B.box(M.dark, .52, .36, .05, 0, .3, .56, body); B.cone(M.gold, 6, .08, .2, .08, .6, .95, -.5, body, Vector3(0, 0, -PI / 2))
		"workshop":
			# Workshop: a sooty shed with a gantry crane and bolt-on kits on racks
			B.box(M.iron, 2.6, .8, 1.9, 0, .5, -.35, body); B.box(tm.col, 2.62, .09, 1.92, 0, .86, -.35, body)
			for z in [-1.0, -.35, .3]: B.prism(M.rust, 2.6, .3, .62, 0, .92, z, body)
			B.box(M.dark, 1.4, .62, .05, 0, .41, .61, body)
			for x in [-1.25, 1.25]: B.box(M.dark, .08, 1.3, .08, x, .7, .9, body)
			B.box(M.dark, 2.6, .08, .08, 0, 1.33, .9, body)
			for k in 3: B.cyl(M.orange, .08, .08, .3, 6, -1.0 + k * .2, .3, -1.25, body)
			B.box(M.dark, 1.4, .03, .6, 0, .135, 1.1, body)
		"works":
			# Old Works: a pre-war foundry hall, saw-tooth roof, arc coils on the gable
			B.box(M.brick, 1.8, .75, 1.6, 0, .5, 0, body); B.box(tm.col, 1.82, .08, 1.62, 0, .88, 0, body)
			for z in [-.55, 0, .55]: B.prism(M.iron, 1.8, .26, .5, 0, .99, z, body)
			for x in [-.6, .6]:
				B.cyl(M.iron, .06, .08, .5, 6, x, 1.25, .6, body)
				for k in 2: B.cyl(tm.col if k else M.metal, .1, .1, .03, 8, x, 1.3 + k * .12, .6, body)
			B.box(M.fire, .5, .06, .02, 0, .4, .81, body)
		"mast":
			# Mooring Mast: a lattice tower with a docking ring at the top and a winch house
			for xz in [[-.5, -.5], [.5, -.5], [-.5, .5], [.5, .5]]: B.box(M.rust, .07, 2.0, .07, xz[0] * .7, 1.05, xz[1] * .7, body)
			for y in [.5, 1.1, 1.7]: B.box(M.dark, .76, .04, .76, 0, y, 0, body)
			B.cyl(tm.col, .3, .3, .1, 8, 0, 2.08, 0, body); B.cyl(M.fire, .05, .05, .12, 6, 0, 2.2, 0, body)
			B.box(M.iron, .5, .3, .4, .55, .27, .5, body)
		"slipway":
			# Slipway: a sloped launch ramp on timber piles, a gantry crane and a winch shed
			B.box(M.timber, 1.6, .1, 1.7, 0, .16, 0, body, Vector3(-.12, 0, 0)); B.box(M.dark, .1, .06, 1.7, -.5, .23, 0, body, Vector3(-.12, 0, 0)); B.box(M.dark, .1, .06, 1.7, .5, .23, 0, body, Vector3(-.12, 0, 0))
			for x in [-.75, .75]: B.box(M.rust, .08, 1.1, .08, x, .6, -.3, body)
			B.box(M.rust, 1.6, .08, .1, 0, 1.15, -.3, body); B.box(tm.col, .3, .14, .16, .2, 1.08, -.3, body); B.box(M.dark, .02, .4, .02, .2, .85, -.3, body)
			B.box(M.iron, .5, .35, .4, -.55, .3, -.65, body); B.box(tm.col, .52, .05, .42, -.55, .49, -.65, body)
		"seafort":
			# Sea Fort: a squat round tower of riveted iron standing in the shallows, one heavy gun on top
			body.scale = Vector3(1.7, 1.7, 1.7)
			B.cyl(M.ashC, .5, .58, .5, 10, 0, .1, 0, body); B.cyl(M.iron, .52, .52, .06, 10, 0, .38, 0, body); B.cyl(tm.col, .53, .53, .04, 10, 0, .3, 0, body)
			for k in 6: B.box(M.winLit, .02, .05, .08, cos(k * 1.05) * .5, .24, sin(k * 1.05) * .5, body, Vector3(0, -k * 1.05, 0))
			var t := B.grp(body, "tur", Vector3(0, .45, 0))
			B.cyl(M.rust, .24, .28, .14, 8, 0, .07, 0, t); B.cyl(M.dark, .05, .06, .55, 6, .4, .1, 0, t, Vector3(0, 0, PI / 2))
			B.flash_mesh(t, .7, .1, 0, .14, M.fire)
		"rig":
			# Offshore Drill Rig: a platform on four legs over a sea reef, a derrick and a glowing drill string
			for xz in [[-.4, -.4], [-.4, .4], [.4, -.4], [.4, .4]]: B.cyl(P.metal2, .07, .08, .7, 6, xz[0], .1, xz[1], body)
			B.box(P.metal, 1.05, .1, 1.05, 0, .45, 0, body); B.box(tm.col, 1.07, .04, 1.07, 0, .51, 0, body)
			B.box(M.white, .36, .26, .3, -.25, .65, -.25, body); B.box(M.glass, .3, .06, .02, -.25, .7, -.09, body)
			for xz in [[.05, .05], [.05, .45], [.45, .05], [.45, .45]]: B.pipe(P.metal2, Vector3(xz[0], .52, xz[1]), Vector3(.25, 1.5, .25), .025, body)
			B.box(M.gold, .05, .9, .05, .25, .4, .25, body); B.ico(M.cyan, .05, .25, 1.52, .25, body)
			B.box(M.olive2, .3, .03, .3, .3, .54, -.3, body); B.box(M.white, .22, .01, .22, .3, .56, -.3, body)
			body.scale = Vector3(1.5, 1.5, 1.5)
		"seapad":
			# Sea Pad: a floating deck on four pontoons, a landing circle in Signal blue, guide lights and a mooring crane
			for xz in [[-1.0, -1.0], [1.0, -1.0], [-1.0, 1.0], [1.0, 1.0]]: B.cyl(P.metal2, .32, .36, .3, 8, xz[0], -.02, xz[1], body)
			B.box(P.metal, 2.8, .1, 2.8, 0, .18, 0, body); B.box(tm.col, 2.84, .04, 2.84, 0, .13, 0, body)
			B.torus(M.white, .95, .045, 4, 24, B.grp(body, "ring", Vector3(0, .24, 0)))
			B.box(M.white, .12, .015, .7, -.22, .245, 0, body); B.box(M.white, .12, .015, .7, .22, .245, 0, body); B.box(M.white, .44, .015, .12, 0, .245, 0, body)
			for k in 8: B.ico(M.cyan, .045, cos(k * PI / 4) * 1.25, .27, sin(k * PI / 4) * 1.25, body)
			B.box(M.white, .1, .7, .1, 1.2, .55, -1.2, body); B.box(P.metal2, .7, .06, .08, .9, .9, -1.2, body)
		"reefg":
			# Reef Garden: a ring of crystal grown up out of the sea on a living reef, humming green
			B.cyl(M.stone2, .6, .7, .2, 9, 0, 0, 0, body); B.cyl(M.moss, .5, .6, .06, 9, 0, .12, 0, body)
			B.cluster(body, 0, .14, 0, 9, 1.1, 21); B.cluster(body, .4, .12, .3, 4, .5, 3); B.cluster(body, -.4, .12, -.2, 4, .6, 8)
			var hrt := B.solo("heart", body, 0, .4, 0); B.ico(M.glowG, .14, 0, 0, 0, hrt)
			body.scale = Vector3(1.4, 1.4, 1.4)
		"pontoon":
			# Pontoon Bridge: a timber deck on a row of iron floats, rope rails, a red marker post
			for x in [-.6, 0, .6]: B.cyl(M.iron, .17, .17, 1.8, 8, x, -.02, 0, body, Vector3(PI / 2, 0, 0))
			B.box(M.timber, 1.9, .06, 1.92, 0, .14, 0, body)
			for z in [-.6, -.2, .2, .6]: B.box(M.dark, 1.9, .015, .02, 0, .175, z, body)
			for x in [-.92, .92]:
				B.box(M.rust, .04, .04, 1.9, x, .26, 0, body)
				for z in [-.85, 0, .85]: B.box(M.dark, .03, .14, .03, x, .2, z, body)
			B.box(tm.col, .05, .3, .05, .92, .32, .92, body)
		"hammer":
			# Hammer Gun: a sandbagged emplacement with a short fat cannon
			B.cyl(M.sandbag, .5, .55, .22, 8, 0, .23, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .4, 0))
			B.box(M.iron, .38, .2, .36, 0, .05, 0, t); B.box(tm.col, .4, .04, .38, 0, .16, 0, t)
			B.cyl(M.rust, .09, .1, .44, 7, .3, .06, 0, t, Vector3(0, 0, PI / 2)); B.box(M.dark, .1, .14, .14, .52, .06, 0, t)
			B.flash_mesh(t, .6, .06, 0, .15)
		"bastion":
			B.cyl(P.metal, .85, .95, .45, 8, 0, .32, 0, body); B.box(tm.col, 1.72, .06, .3, 0, .56, 0, body)
			var t := B.grp(body, "tur", Vector3(0, .6, 0))
			B.box(tm.col, .62, .3, .56, 0, .15, 0, t); B.box(tm.dk, .2, .22, .58, -.36, .13, 0, t)
			B.box(P.metal2, .9, .1, .1, .72, .17, 0, t); B.box(M.dark, .14, .14, .14, 1.15, .17, 0, t); B.flash_mesh(t, 1.25, .17, 0, .16)
		"pylon":
			B.cyl(P.metal, .25, .38, .3, 6, 0, .25, 0, body); B.cyl(M.ashM2, .1, .18, 1.2, 6, 0, .95, 0, body)
			for k in 4: B.cyl(tm.col if k % 2 else M.ashM, .2 - k * .03, .2 - k * .03, .05, 8, 0, .6 + k * .28, 0, body)
			var orb := B.solo("orb", body, 0, 1.72, 0); B.ico(M.arc, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .15; B.nshadow[orb] = true
			B.flash_mesh(body, 0, 1.72, 0, .24, M.arcF)
		"skyfall":
			B.box(P.metal, 2.6, .55, 2.4, 0, .38, -.1, body); B.box(tm.col, 2.62, .06, 2.42, 0, .62, -.1, body)
			var i := 0
			for x in [-.8, 0.0, .8]:
				B.box(M.dark, .6, .04, 1.4, x, .66, -.2, body)
				var dl := B.solo("doorL%d" % i, body, x - .15, .69, -.2); B.box(P.metal2, .3, .06, 1.4, 0, 0, 0, dl)
				var dr := B.solo("doorR%d" % i, body, x + .15, .69, -.2); B.box(P.metal2, .3, .06, 1.4, 0, 0, 0, dr)
				var tip := B.grp(body, "tip%d" % i, Vector3(x, .3, -.2)); B.cyl(M.white, .12, .12, .5, 6, 0, .25, 0, tip); B.cone(tm.col, 6, .12, .25, .12, 0, .62, 0, tip)
				i += 1
			B.box(M.dark, 1.6, .03, .5, 0, .135, 1.05, body)
		"garden":
			# a ring of standing stones round a bed of growing aurite crystal
			for k in 8:
				var a := TAU * k / 8.0 + .2
				B.box(M.stone if k % 2 else M.stone2, .16, .3 + .12 * (k % 3), .12, cos(a) * .72, .25, sin(a) * .72, body, Vector3(0, -a, 0))
			B.cyl(M.earth, .6, .66, .1, 8, 0, .16, 0, body); B.cyl(tm.col, .66, .67, .03, 8, 0, .14, 0, body)
			var gw := B.solo("grow", body, 0, .2, 0)
			B.cluster(gw, 0, 0, 0, 6, .95, 1); B.cluster(gw, .32, 0, .22, 4, .5, 4); B.cluster(gw, -.3, 0, -.2, 4, .55, 7); B.cluster(gw, -.25, 0, .3, 3, .4, 2)
			var pool := B.solo("glow", body, 0, .23, 0); B.cyl(M.glowG, .22, .22, .01, 8, 0, 0, 0, pool); B.nshadow[pool] = true
		"burrow":
			# an earth mound over a timbered tunnel mouth, crystals breaking through the top
			B.ico(M.earth, 1, 0, .1, -.08, body, Vector3(.82, .42, .7)); B.ico(M.moss, 1, -.2, .26, -.25, body, Vector3(.35, .2, .3))
			B.box(M.dark, .48, .32, .3, 0, .22, .5, body)
			for x in [-.28, .28]: B.box(M.olive2, .07, .4, .07, x, .3, .64, body)
			B.box(M.olive2, .66, .07, .09, 0, .52, .64, body); B.box(tm.col, .3, .06, .02, 0, .52, .69, body)
			B.cluster(body, .25, .38, -.25, 4, .32, 5); B.cluster(body, -.35, .3, .1, 3, .22, 2)
		"spire":
			# rough stone needle with a crown of crystal that turns to face its target
			B.cyl(M.stone2, .14, .26, .9, 6, 0, .55, 0, body); B.cyl(tm.col, .17, .17, .05, 6, 0, .72, 0, body)
			for k in 4:
				var a := TAU * k / 4.0 + .4
				B.box(M.stone, .16, .14 + .06 * (k % 2), .14, cos(a) * .3, .19, sin(a) * .3, body, Vector3(0, a, 0))
			var t := B.grp(body, "tur", Vector3(0, 1.05, 0))
			B.gem(M.cryst, .08, .2, .08, 0, .1, 0, t)
			for k in 3:
				var a := TAU * k / 3.0
				B.gem(M.crystD, .04, .12, .04, cos(a) * .1, .02, sin(a) * .1, t, Vector3(sin(a) * .7, 0, -cos(a) * .7))
			B.gem(M.cryst, .16, .035, .035, .16, .06, 0, t)
			B.flash_mesh(t, .34, .06, 0, .12, M.glowG)
		"chorus":
			# six crystal tines round a floating heart that swells as the chorus charges
			B.cyl(M.stone2, 1.25, 1.35, .22, 8, 0, .2, 0, body); B.cyl(tm.col, 1.34, 1.36, .05, 8, 0, .15, 0, body)
			for k in 6:
				var a := TAU * k / 6.0
				var x := cos(a) * 1.0; var z := sin(a) * 1.0
				B.box(M.stone, .22, .3, .22, x, .45, z, body, Vector3(0, -a, 0))
				for o in [-.05, .05]: B.gem(M.cryst if k % 2 else M.crystD, .05, .55, .05, x + -sin(a) * o, 1.1, z + cos(a) * o, body)
			var ring := B.grp(body, "spin", Vector3(0, 1.2, 0))
			for k in 8:
				var a := TAU * k / 8.0
				B.gem(M.cryst, .05, .1, .05, cos(a) * .55, 0, sin(a) * .55, ring)
			var orb := B.solo("orb", body, 0, 1.2, 0); B.ico(M.glowG, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .32; B.nshadow[orb] = true
		"rift":
			B.box(M.ashM2, 2.4, .3, 2.4, 0, .25, 0, body)
			for x in [-1, 1]: B.box(M.ashM, .3, 1.3, .5, x * 1.05, .9, 0, body)
			var ring := B.grp(body, "spin", Vector3(0, 1.25, 0))
			B.torus(tm.col, .9, .14, 5, 12, ring); B.torus(M.ashM, .72, .06, 4, 10, ring)
			var orb := B.solo("orb", body, 0, 1.25, 0); B.ico(M.arc, 1, 0, 0, 0, orb); orb.scale = Vector3.ONE * .32; B.nshadow[orb] = true
	if not own and not ["wall", "thorn", "turret", "flak", "pylon", "helipad", "spire", "burrow", "garden"].has(type):
		B.cyl(M.dark, .025, .025, .5, 4, -w / 2 + .18, .37, -h / 2 + .18, body); B.box(tm.col, .24, .14, .02, -w / 2 + .31, .55, -h / 2 + .18, body)
	if fac == "choir" and not ["garden", "burrow", "spire", "chorus", "wall", "thorn"].has(type):
		# the Choir's yards are overgrown: crystal clusters at the corners and moss on the slabs
		var k := 0
		for c in [[-1, -1], [1, 1], [1, -1]]:
			if w < 2 and k > 0: break
			B.cluster(body, c[0] * (w / 2.0 - .2), .1, c[1] * (h / 2.0 - .2), 3 + k % 2, .28 + .1 * k, k + type.length())
			k += 1
		B.box(M.moss, w * .35, .02, h * .25, -w * .2, .125, h * .25, body)
	if not own: _detail(B, type, body, g)
	if lv > 1: _upgraded(B, type, body, g, lv)
	# selection outline
	var sel := B.grp(g, "sel", Vector3(0, .16, 0)); sel.visible = false; B.nshadow[sel] = true
	var gc := Color(0.5, 0.84, 0.56, 0); var hw := w / 2 + .06; var hh := h / 2 + .06
	B.box(gc, hw * 2, .02, .04, 0, 0, -hh, sel); B.box(gc, hw * 2, .02, .04, 0, 0, hh, sel)
	B.box(gc, .04, .02, hh * 2, -hw, 0, 0, sel); B.box(gc, .04, .02, hh * 2, hw, 0, 0, sel)
	return B.finish()


## Extra low-poly detail layered on each base building (windows, rails, pipes, fans, lamps, sandbags, crane, flag).
## Animated parts are named groups: fan<i>, lt<i>, flag, sock, holo, trolley, door, dl0/dl1, glow, bl0..bl2.
## Smoke and steam vents are stored as metadata ("steam", "stacks") in model space.
static func _detail(B: Builder, type: String, body: Node3D, root: Node3D) -> void:
	var M := MAT; var tm := B.tm; var P := B.P
	var steam := PackedVector3Array(); var stacks := PackedVector3Array()
	match type:
		"hq":
			B.windows(body, -1.1, .8, .62, .21, 6, .18, .14); B.windows(body, -1.15, 0.0, .62, -1.31, 4, .18, .14)
			B.box(M.dark, .42, .42, .04, -.15, .33, .22, body); B.box(tm.col, .6, .04, .22, -.15, .58, .32, body); B.lamp(body, -.15, .52, .24, M.goldGlow)
			B.rail(body, [Vector2(1.0, .18), Vector2(1.0, -1.28), Vector2(.1, -1.28)], .9, .12)
			B.rail(body, [Vector2(-1.28, -1.28), Vector2(-1.28, .18), Vector2(1.0, .18)], .9, .12)
			B.fan(body, .55, .98, -.95, .24); B.fan(body, .2, .98, -.95, .24)
			B.cyl(M.dark, .025, .035, .95, 5, -1.12, 1.4, -1.12, body)
			for y in [1.55, 1.7]: B.box(P.metal, .3, .02, .02, -1.12, y, -1.12, body)
			B.lamp(body, -1.12, 1.9, -1.12, M.redLight)
			B.pipe(M.pipe, Vector3(-1.3, .3, -1.0), Vector3(-1.3, .3, .1), .04, body); B.pipe(M.pipe, Vector3(-1.3, .3, .1), Vector3(-1.3, .12, .1), .04, body)
			B.crate(body, 1.15, .3, .2); B.crate(body, 1.2, .05, .16); B.crate(body, .98, .42, .14)
			for z in [.55, 1.15]: B.stripes(body, 0, z, 1.6, .15)
		"power":
			for t in [[-.4, -.35, .36, .62], [.42, .4, .31, .52]]:
				B.cyl(tm.col, t[2] + .01, t[2] + .01, .05, 7, t[0], t[3], t[1], body); B.cyl(M.pipe, t[2] + .06, t[2] + .06, .025, 7, t[0], t[3] + .28, t[1], body)
				steam.append(Vector3(t[0], t[3] + .62, t[1]))
			B.pipe(M.pipe, Vector3(-.15, .3, -.35), Vector3(.25, .3, -.45), .05, body); B.pipe(M.pipe, Vector3(.42, .2, .15), Vector3(.42, .2, -.25), .05, body)
			for x in [.3, .45, .6]:
				B.cyl(M.white, .025, .04, .14, 6, x, .57, -.45, body); B.ico(M.dark, .03, x, .66, -.45, body)
			B.fan(body, -.4, .43, .45, .28); B.lamp(body, .7, .55, -.7, M.redLight)
			B.stripes(body, 0, .9, 1.8, .125); B.stripes(body, -.9, 0, 1.8, .125, true)
		"refinery":
			B.windows(body, -1.2, -.05, .55, .11, 4, .16, .12)
			B.box(M.dark, .34, .04, .9, 0, .42, .45, body, Vector3(.42, 0, 0))
			for x in [-.2, .2]: B.box(P.metal2, .04, .06, .95, x, .46, .45, body, Vector3(.42, 0, 0))
			for k in 3:
				var bl := B.solo("bl%d" % k, body, 0, .5, .45); B.ico(M.goldGlow, .05, 0, 0, 0, bl, Vector3(1, .7, 1)); bl.visible = false; B.nshadow[bl] = true
			B.cone(M.metal2, 6, .3, .28, .3, 0, .42, .85, body, Vector3(PI, 0, 0))
			for x in [-.25, .25]: B.box(M.dark, .04, .25, .04, x, .25, .85, body)
			for k in 6: B.box(M.dark, .02, .02, .1, 1.32, .2 + k * .15, -.6, body)
			for z in [-.66, -.54]: B.box(M.dark, .02, .9, .02, 1.33, .6, z, body)
			for y in [.35, .85]: B.cyl(tm.col, .565, .565, .04, 8, .8, y, -.6, body)
			B.pipe(M.pipe, Vector3(.25, .75, -.45), Vector3(.15, .75, -.45), .05, body); B.pipe(M.pipe, Vector3(.3, .3, -.2), Vector3(.3, .3, .2), .04, body)
			B.cyl(P.metal2, .09, .11, .7, 6, -1.1, 1.15, -1.05, body); B.cyl(M.dark, .1, .1, .04, 6, -1.1, 1.5, -1.05, body); stacks.append(Vector3(-1.1, 1.55, -1.05))
			B.lamp(body, .3, .18, 1.3, M.goldGlow); B.lamp(body, -.3, .18, 1.3, M.goldGlow)
		"barracks":
			B.windows(body, -.6, .6, .42, .555, 2, .2, .13); B.windows(body, -.5, .3, .42, -.8, 2, .16, .13, true); B.windows(body, -.5, .3, .42, .8, 2, .16, .13, true)
			B.lamp(body, 0, .5, .6, M.goldGlow); B.bags(body, 0, .66, .35, .35, 2.8, 7)
			B.cyl(M.dark, .015, .015, 1.1, 4, .78, .67, .78, body)
			var fl := B.grp(body, "flag", Vector3(.78, 1.14, .78)); B.box(tm.col, .32, .16, .012, .17, 0, 0, fl); B.box(tm.dk, .32, .04, .014, .17, -.05, 0, fl)
			B.cyl(P.metal2, .05, .06, .35, 5, -.5, .95, -.4, body); stacks.append(Vector3(-.5, 1.15, -.4))
			B.crate(body, -.75, .75, .16); B.crate(body, -.55, .8, .13)
		"factory":
			var dr := B.solo("door", body, 0, .41, .635); B.box(P.metal2, 1.36, .6, .035, 0, 0, 0, dr)
			for k in 5: B.box(M.dark, 1.36, .012, .04, 0, -.24 + k * .12, .01, dr)
			var l0 := B.solo("dl0", body, -.78, .68, .64); B.ico(M.goldGlow, .035, 0, 0, 0, l0); B.nshadow[l0] = true
			var l1 := B.solo("dl1", body, .78, .68, .64); B.ico(M.goldGlow, .035, 0, 0, 0, l1); B.nshadow[l1] = true
			for x in [-.9, -.55]:
				B.cyl(P.metal2, .08, .1, .65, 6, x, 1.3, -1.1, body); stacks.append(Vector3(x, 1.65, -1.1))
			for x in [.3, .75]: B.fan(body, x, 1.1, -.75, .26)
			B.windows(body, -1.31, .3, .6, -1.2, 4, .16, .12, true)
			var gy := 1.15
			for x in [-.85, .85]: B.box(M.scaf, .07, gy, .07, x, gy / 2 + .12, 1.38, body)
			B.box(M.scaf, 1.82, .08, .08, 0, gy + .12, 1.38, body)
			var tr := B.grp(body, "trolley", Vector3(0, gy + .08, 1.38)); B.box(M.dark, .16, .08, .14, 0, 0, 0, tr); B.box(M.dark, .01, .4, .01, 0, -.22, 0, tr); B.box(M.gold, .1, .04, .1, 0, -.42, 0, tr)
			B.stripes(body, 0, 1.42, 1.6, .142)
		"turret", "flak":
			B.bags(body, 0, 0, .44, 0, TAU * .92, 10); B.crate(body, .36, .36, .12)
		"bastion":
			B.bags(body, 0, 0, 1.0, .3, TAU * .85, 16); B.crate(body, .8, .8, .14); B.crate(body, -.82, .78, .12); B.lamp(body, 0, .62, .88, M.redLight)
		"repair":
			for x in [-1.25, 1.25]:
				B.box(M.olive2, .18, .4, .5, x, .32, .15, body); B.box(M.gold, .19, .03, .51, x, .4, .15, body)
			B.pipe(M.dark, Vector3(-1.15, .2, .4), Vector3(-.6, .15, .9), .02, body); B.pipe(M.dark, Vector3(1.15, .2, .4), Vector3(.6, .15, .9), .02, body)
			B.lamp(body, -1.05, 1.2, .75, M.goldGlow); B.lamp(body, 1.05, 1.2, .75, M.goldGlow)
			B.stripes(body, -1.1, .15, 1.9, .15, true); B.stripes(body, 1.1, .15, 1.9, .15, true)
		"comms":
			B.windows(body, -.7, -.1, .36, .66, 3, .12, .1); B.fan(body, -.6, .6, .25, .2)
			for a in [-.4, .4]: B.pipe(M.dark, Vector3(.45, 1.9, -.25), Vector3(.45 + a * 1.4, .15, -.25 + (.3 if a > 0 else -.3)), .008, body)
		"helipad":
			B.cyl(M.dark, .015, .015, .6, 4, -.82, .4, .82, body)
			var ws := B.grp(body, "sock", Vector3(-.82, .66, .82)); B.cone(M.gold, 6, .06, .28, .06, .15, 0, 0, ws, Vector3(0, 0, PI / 2))
			B.cyl(M.tank, .16, .16, .28, 8, .72, .22, .72, body); B.cyl(M.redLight, .165, .165, .04, 8, .72, .26, .72, body)
			B.pipe(M.dark, Vector3(.6, .15, .6), Vector3(.3, .1, .3), .015, body)
		"tech":
			var hl := B.grp(body, "holo", Vector3(-.15, 1.15, -.35)); B.nshadow[hl] = true
			var hr := B.grp(hl, "holoring", Vector3.ZERO, Vector3(PI / 2, 0, 0)); B.torus(M.cyan, .32, .025, 4, 14, hr); B.nshadow[hr] = true
			B.ico(M.cyan, .07, 0, 0, 0, hl)
			B.cyl(M.dark, .015, .02, .6, 4, .55, 1.1, -.45, body); B.fan(body, .4, .7, .6, .22); B.fan(body, -.4, .7, .6, .22)
			B.windows(body, -.7, .7, .4, .81, 4, .2, .1)
		"skyfall":
			B.rail(body, [Vector2(-1.25, .95), Vector2(-1.25, -1.25), Vector2(1.25, -1.25), Vector2(1.25, .95)], .66, .1)
			B.box(P.metal2, .5, .4, .4, 1.05, .85, .85, body); B.windows(body, .9, 1.2, .88, 1.06, 2, .1, .1)
			B.lamp(body, -1.2, .85, -1.2, M.redLight); B.lamp(body, 1.2, .85, -1.2, M.redLight)
		"rift":
			for x in [-1, 1]: B.pipe(M.arc, Vector3(x * 1.05, 1.5, 0), Vector3(x * .35, 1.25, 0), .03, body)
			var rn := B.grp(body, "rune", Vector3(0, .41, 0)); _ring(B, rn, .78, .95, M.cyan); B.nshadow[rn] = true
		"pylon":
			for k in 3:
				var a := k * TAU / 3
				B.pipe(M.dark, Vector3(cos(a) * .3, .12, sin(a) * .3), Vector3(cos(a) * .08, .5, sin(a) * .08), .015, body)
	if steam.size(): root.set_meta("steam", steam)
	if stacks.size(): root.set_meta("stacks", stacks)

## What an upgrade adds on top of the base model: taller stacks, extra tanks, armour, more barrels, a gold trim band
## round the slab so an upgraded building reads at a glance. Spinning parts go in a group named "spin".
static func _upgraded(B: Builder, type: String, body: Node3D, root: Node3D, lv := 2) -> void:
	var M := MAT; var tm := B.tm; var P := B.P
	var d: Dictionary = D.BLD[type]; var w: float = d.w; var h: float = d.h
	if w > 1:
		var trim: Color = M.cryst if D.BLD[type].grow else M.gold   # a Garden's ages are grown, not gilded
		for z in [-h / 2 + .06, h / 2 - .06]: B.box(trim, w - .14, .035, .05, 0, .13, z, body)
		for x in [-w / 2 + .06, w / 2 - .06]: B.box(trim, .05, .035, h - .14, x, .13, 0, body)
	match type:
		"power":
			# Super Reactor: both cooling towers raised, a caged fusion core between them, spinning containment ring
			var steam := PackedVector3Array()
			for t in [[-.4, -.35, .3, 1.12], [.42, .4, .26, .92]]:
				B.cyl(P.metal2, t[2] * .9, t[2], .42, 7, t[0], t[3] + .21, t[1], body)
				B.cyl(tm.col, t[2] * .92, t[2] * .92, .06, 7, t[0], t[3] + .1, t[1], body)
				B.cyl(M.cyan, t[2] * .9, t[2] * .9, .05, 7, t[0], t[3] + .44, t[1], body)
				steam.append(Vector3(t[0], t[3] + .6, t[1]))
			root.set_meta("steam", steam)
			B.cyl(P.metal, .2, .24, .32, 8, .02, .28, .02, body)
			B.ico(M.cyan, .19, .02, .62, .02, body)
			for k in 4:
				var a := TAU * k / 4.0 + PI / 4
				B.box(M.dark, .03, .5, .03, .02 + cos(a) * .22, .6, .02 + sin(a) * .22, body)
			var sp := B.grp(body, "spin", Vector3(.02, .62, .02))
			var rg := B.grp(sp, "ring", Vector3.ZERO, Vector3(PI / 2, 0, 0)); B.torus(M.cyan, .3, .025, 4, 12, rg); B.nshadow[sp] = true
			B.lamp(body, -.4, 1.62, -.35, M.redLight); B.lamp(body, .42, 1.42, .4, M.redLight)
		"refinery":
			# Deep Refinery: a drill derrick on the roof and two extra holding tanks out front
			for k in 4:
				var a := TAU * k / 4.0 + PI / 4
				B.pipe(P.metal2, Vector3(-.6 + cos(a) * .35, .9, -.6 + sin(a) * .35), Vector3(-.6, 1.75, -.6), .025, body)
			B.box(tm.col, .14, .1, .14, -.6, 1.75, -.6, body); B.cyl(M.dark, .03, .03, .9, 4, -.6, 1.3, -.6, body)
			for x in [-1.05, 1.05]:
				B.cyl(P.metal2, .26, .28, .45, 8, x, .35, .78, body); B.ico(M.goldGlow, .24, x, .58, .78, body, Vector3(1, .45, 1))
				B.cyl(tm.col, .285, .285, .04, 8, x, .3, .78, body)
				B.pipe(M.pipe, Vector3(x, .25, .5), Vector3(x * .55, .25, .2), .03, body)
			B.lamp(body, -.6, 1.85, -.6, M.redLight)
		"garden":
			# Bloom Garden: four tall crystal spires at the corners and a ring of floating shards over the bed
			for c in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
				B.cluster(body, c[0] * .78, .1, c[1] * .78, 4, .75, c[0] * 2 + c[1] + 5)
			var sp := B.grp(body, "spin", Vector3(0, 1.3, 0)); B.nshadow[sp] = true
			for k in 6:
				var a := TAU * k / 6.0
				B.gem(M.cryst if k % 2 else M.crystD, .05, .12, .05, cos(a) * .45, 0, sin(a) * .45, sp)
			if lv > 2:
				# Cathedral Garden: four stone ribs lean in over the bed and carry one great crystal, with a second ring of shards
				for k in 4:
					var a := TAU * k / 4.0 + PI / 4
					B.pipe(M.stone, Vector3(cos(a) * .9, .1, sin(a) * .9), Vector3(cos(a) * .5, 1.3, sin(a) * .5), .07, body)
					B.pipe(M.stone2, Vector3(cos(a) * .5, 1.3, sin(a) * .5), Vector3(cos(a) * .12, 1.85, sin(a) * .12), .05, body)
					B.gem(M.crystD, .05, .2, .05, cos(a) * .5, 1.42, sin(a) * .5, body)
				B.gem(M.cryst, .16, .5, .16, 0, 2.1, 0, body); B.cyl(tm.col, .2, .2, .04, 6, 0, 1.86, 0, body)
				var hl := B.grp(body, "halo", Vector3(0, 2.2, 0)); B.torus(M.glowG, .34, .015, 4, 14, hl); B.nshadow[hl] = true
		"barracks":
			# Drill Hall: an armoured upper floor with a searchlight and a lookout mast
			B.box(P.metal2, .9, .28, .7, -.2, .98, -.2, body); B.box(tm.col, .92, .05, .72, -.2, .96, -.2, body)
			B.windows(body, -.55, .15, 1.0, .155, 3, .14, .08)
			B.cyl(M.dark, .02, .025, .8, 4, .35, 1.4, -.45, body); B.box(P.metal, .26, .03, .26, .35, 1.8, -.45, body)
			B.lamp(body, .35, 1.86, -.45, M.goldGlow)
			B.bags(body, 0, -.1, .95, PI + .3, TAU - .3, 6)
		"factory":
			# Heavy Works: a second assembly deck, a gantry crane over the roof and two more stacks
			B.box(P.metal2, 1.3, .38, .9, .55, 1.32, -.75, body); B.box(tm.col, 1.32, .05, .92, .55, 1.38, -.75, body)
			B.windows(body, .05, 1.05, 1.32, -.29, 4, .16, .1)
			for x in [-1.35, 1.35]: B.box(M.scaf, .07, 1.5, .07, x, .87, -1.35, body)
			B.box(M.scaf, 2.75, .08, .1, 0, 1.62, -1.35, body)
			B.box(M.gold, .2, .14, .2, -.4, 1.52, -1.35, body); B.box(M.dark, .015, .35, .015, -.4, 1.3, -1.35, body)
			var stacks: PackedVector3Array = root.get_meta("stacks", PackedVector3Array())
			for x in [-1.25, 1.2]:
				B.cyl(P.metal2, .09, .11, .85, 6, x, 1.4, -.2, body); stacks.append(Vector3(x, 1.85, -.2))
			root.set_meta("stacks", stacks)
		"turret":
			# Heavy Sentry: twin barrels, an armoured mantlet, concrete collar
			var t := body.find_child("tur", true, false) as Node3D
			B.cyl(P.conc, .42, .46, .12, 6, 0, .1, 0, body)
			B.box(tm.dk, .3, .12, .3, -.02, .2, 0, t); B.box(M.gold, .31, .025, .31, -.02, .27, 0, t)
			for z in [-.07, .07]: B.box(M.dark, .48, .06, .06, .3, .1, z, t)
		"flak":
			# Flak Battery: a third barrel pair and a spinning search radar
			var t := body.find_child("tur", true, false) as Node3D
			for z in [-.16, .16]: B.box(M.dark, .42, .05, .05, .18, .24, z, t, Vector3(0, 0, .75))
			B.box(tm.dk, .34, .06, .38, 0, .18, 0, t)
			B.cyl(M.dark, .015, .015, .3, 4, -.2, .62, -.2, body)
			var sp := B.grp(body, "spin", Vector3(-.2, .8, -.2)); B.box(P.metal, .3, .12, .03, 0, 0, 0, sp); B.nshadow[sp] = true
	B.lamp(body, w / 2 - .12, .2, h / 2 - .12, M.goldGlow)

## Yellow scaffold around a footprint, shown while a building is assembled or dismantled.
static func scaffold(w: int, h: int, top: float) -> Node3D:
	var key := "scaf%d_%d_%d" % [w, h, int(top * 10)]
	if not cache.has(key):
		var B := Builder.new(0, "vanguard"); var c: Color = MAT.scaf
		var g := B.grp(B.root, "scaf"); B.nshadow[g] = true
		var hw := w / 2.0 + .05; var hh := h / 2.0 + .05; var H := top + .12
		for p in [[-hw, -hh], [hw, -hh], [-hw, hh], [hw, hh], [0, -hh], [0, hh], [-hw, 0], [hw, 0]]: B.box(c, .035, H, .035, p[0], H / 2, p[1], g)
		var y := .35
		while y < H:
			B.box(c, hw * 2, .025, .025, 0, y, -hh, g); B.box(c, hw * 2, .025, .025, 0, y, hh, g)
			B.box(c, .025, .025, hh * 2, -hw, y, 0, g); B.box(c, .025, .025, hh * 2, hw, y, 0, g)
			y += .35
		y = .7
		while y < H:
			B.box(c, sqrt(hw * hw * 4 + .35 * .35), .02, .02, 0, y - .17, hh, g, Vector3(0, 0, atan2(.35, hw * 2)))
			y += .7
		cache[key] = B.finish()
	return cache[key].duplicate()
