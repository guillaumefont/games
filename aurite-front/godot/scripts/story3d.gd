extends RefCounted
## 3D story scenes (Guillaume 2026-11-29: "test the different scenarios with 3d models for now"): the news and briefing
## sets and their speakers, low-poly and built in code like the units (Models.Builder), shown in broadcast.gd's own
## SubViewport. A person is a dict of the parts that move: head (turns, nods), mouth and chin (follow the voice),
## lids (blink), arms (gesture). Preload it (no class_name: packs).

const STUDIO_SHADER := """
shader_type spatial;
render_mode diffuse_lambert;
// the unit look without the map's fog: vertex colour (alpha 1 lit, 0 glow), crease shadow in UV.x, gradient in UV.y
void fragment() {
	vec3 c = COLOR.rgb * (1.0 - UV.x) * mix(0.82, 1.0, UV.y);
	ALBEDO = c * COLOR.a;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 1.4;
	ROUGHNESS = 0.72;
	SPECULAR = 0.35;
}
"""

static var _mat: ShaderMaterial

static func mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new(); _mat.shader = Shader.new(); _mat.shader.code = STUDIO_SHADER
	return _mat

static func c(hex: String, glow := 0.0) -> Color:
	var k := Color(hex).srgb_to_linear(); k.a = 1.0 - glow; return k

## Bakes a builder and gives every mesh the studio material.
static func bake(B) -> Node3D:
	var root: Node3D = B.finish()
	_restyle(root)
	return root

static func _restyle(n: Node) -> void:
	if n is MeshInstance3D: (n as MeshInstance3D).material_override = mat()
	for k in n.get_children(): _restyle(k)

# ---------------- people ----------------
## How each speaker looks. skin, hair (colour, style), clothes (main, second, accent), build.
const LOOKS := {
	"roe": {"skin": "e2bba6", "hair": ["c9ccd1", "swept"], "coat": "2a3a5c", "shirt": "eef1f4", "acc": "b0242a", "kind": "suit"},
	"quill": {"skin": "c99273", "hair": ["5a3a24", "messy"], "coat": "6b4a2e", "shirt": "d9c9a6", "acc": "2c2420", "kind": "jumper", "specs": true},
	"dace": {"skin": "d4a17f", "hair": ["8d8f92", "crop"], "coat": "33404c", "shirt": "26303a", "acc": "d6b054", "kind": "uniform", "cap": true},
	"harrow": {"skin": "e0b08e", "hair": ["2a2420", "tied"], "coat": "4c573a", "shirt": "38412b", "acc": "7fb6e6", "kind": "field"},
	"brann": {"skin": "b9805f", "hair": ["d8d4cc", "bald"], "coat": "4a3426", "shirt": "6c4a34", "acc": "e8742c", "kind": "apron", "beard": "d8d4cc"},
	"vey": {"skin": "e3b897", "hair": ["a8342a", "short"], "coat": "3a2a24", "shirt": "5a2a22", "acc": "e0782e", "kind": "field"},
	"cantor": {"skin": "c9c2aa", "hair": ["343a31", "hood"], "coat": "343a31", "shirt": "2a2e28", "acc": "8dffad", "kind": "robe"},
}

## Builds a seated (or standing) speaker from the waist up, facing +Z. Returns the root and the moving parts.
static func person(who: String) -> Dictionary:
	var L: Dictionary = LOOKS.get(who, LOOKS.roe)
	var B = Models.Builder.new(0, "vanguard")
	var root: Node3D = B.root
	var skin := c(L.skin); var hair := c(L.hair[0]); var coat := c(L.coat); var shirt := c(L.shirt); var acc := c(L.acc)
	var dark := c("1c1d20"); var white := c("f2f2ee")
	var hood: bool = L.hair[1] == "hood"
	# torso (waist at y 0)
	B.box(coat, .38, .34, .23, 0, .2, 0, root)
	B.box(coat, .44, .12, .24, 0, .4, 0, root)                         # shoulders
	B.ico(coat, 1, -.22, .41, 0, root, Vector3(.07, .06, .09)); B.ico(coat, 1, .22, .41, 0, root, Vector3(.07, .06, .09))
	match L.kind:
		"suit":
			B.box(shirt, .13, .17, .02, 0, .37, .126, root)
			B.box(acc, .035, .2, .012, 0, .33, .138, root); B.box(acc, .05, .035, .014, 0, .43, .138, root)
			B.box(coat.darkened(.15), .06, .26, .015, -.09, .32, .13, root, Vector3(0, 0, .35)); B.box(coat.darkened(.15), .06, .26, .015, .09, .32, .13, root, Vector3(0, 0, -.35))
			B.box(white, .05, .012, .01, .14, .38, .132, root)                 # pocket square
		"jumper":
			B.box(shirt, .16, .06, .02, 0, .45, .128, root)                    # collar of the shirt underneath
			for k in 3: B.box(coat.darkened(.12), .45, .015, .255, 0, .08 + k * .1, 0, root)
		"uniform":
			B.box(shirt, .1, .08, .02, 0, .44, .128, root)
			for k in 4: B.box(acc, .018, .018, .012, .05, .2 + k * .065, .128, root)
			B.box(acc, .14, .025, .3, -.24, .48, 0, root); B.box(acc, .14, .025, .3, .24, .48, 0, root)   # epaulettes
			B.box(c("a8342a"), .06, .03, .012, -.12, .38, .128, root); B.box(c("2d6fb0"), .06, .03, .012, -.12, .345, .128, root)
		"field":
			B.box(shirt, .46, .1, .27, 0, .3, 0, root)                         # webbing belt across
			B.box(shirt.darkened(.2), .05, .36, .02, -.1, .26, .13, root, Vector3(0, 0, .5))
			B.box(acc, .04, .04, .012, .14, .4, .13, root)
		"apron":
			B.box(c("2a1d14"), .34, .36, .02, 0, .2, .128, root)
			B.box(c("2a1d14"), .03, .2, .02, -.12, .42, .128, root); B.box(c("2a1d14"), .03, .2, .02, .12, .42, .128, root)
		"robe":
			B.box(dark, .18, .26, .02, 0, .3, .126, root)
			B.box(acc, .01, .3, .01, -.08, .3, .135, root); B.box(acc, .01, .3, .01, .08, .3, .135, root)
	# arms: upper arm down from the shoulder, forearm forward onto the desk
	var arms := []
	for s in [-1, 1]:
		var a := B.solo("arm", root, s * .24, .41, 0)
		B.box(coat, .1, .24, .11, 0, -.11, 0, a)
		var f := B.solo("fore", a, 0, -.21, 0)
		B.box(coat, .09, .09, .28, 0, 0, .13, f)
		B.box(shirt if L.kind == "suit" else coat.darkened(.1), .085, .085, .03, 0, 0, .28, f)
		B.box(skin, .07, .05, .1, 0, -.005, .34, f)
		arms.append([a, f])
	# neck and head (pivot at the neck)
	B.cyl(skin, .05, .055, .07, 8, 0, .49, 0, root)
	var head := B.solo("head", root, 0, .51, 0)
	B.ico(skin, 1, 0, .12, 0, head, Vector3(.1, .12, .11))                 # skull and cheeks
	B.box(skin, .15, .045, .15, 0, .095, 0, head)                         # cheeks
	B.box(skin, .03, .055, .035, 0, .11, .105, head)                       # nose
	B.box(skin, .02, .04, .03, -.1, .12, 0, head); B.box(skin, .02, .04, .03, .1, .12, 0, head)   # ears
	for s in [-1, 1]:
		B.box(white, .036, .018, .01, s * .043, .14, .1, head)
		B.box(c("1b2433") if not hood else c("8dffad", 1.0), .014, .016, .012, s * .043, .14, .104, head)
		B.box(hair.darkened(.25) if not hood else dark, .045, .01, .012, s * .043, .165, .101, head, Vector3(0, 0, s * -.12))
	if L.get("specs", false):
		for s in [-1, 1]: B.box(dark, .05, .03, .006, s * .043, .14, .112, head)
		B.box(dark, .03, .006, .006, 0, .145, .112, head)
	var lids := B.solo("lids", head, 0, .15, .101)
	for s in [-1, 1]: B.box(skin.darkened(.06), .04, .022, .012, s * .043, -.011, .004, lids)
	var mouth := B.solo("mouth", head, 0, .062, .098)
	B.box(c("3a1416"), .055, .03, .012, 0, 0, 0, mouth); B.box(white, .045, .007, .013, 0, .011, 0, mouth)
	var chin := B.solo("chin", head, 0, .04, .02)
	B.box(skin, .1, .045, .1, 0, -.005, .03, chin)
	if L.has("beard"):
		B.box(c(L.beard), .13, .06, .05, 0, -.005, .065, chin); B.box(c(L.beard), .1, .015, .02, 0, .045, .1, head)
	# hair
	match L.hair[1]:
		"swept":
			B.ico(hair, 1, 0, .2, -.01, head, Vector3(.108, .065, .12)); B.box(hair, .2, .1, .06, 0, .15, -.09, head)
			B.ico(hair, 1, .02, .23, .05, head, Vector3(.09, .035, .07))
			B.box(hair, .02, .07, .08, -.1, .16, -.02, head); B.box(hair, .02, .07, .08, .1, .16, -.02, head)
		"messy":
			for k in 6: B.ico(hair, 1, -.07 + k * .028, .21 + (k % 2) * .015, -.01 + (k % 3) * .02, head, Vector3(.05, .045, .06))
			B.box(hair, .2, .12, .06, 0, .14, -.09, head)
		"crop":
			B.ico(hair, 1, 0, .19, -.015, head, Vector3(.104, .05, .112))
		"tied":
			B.ico(hair, 1, 0, .2, -.01, head, Vector3(.108, .06, .118)); B.box(hair, .2, .12, .05, 0, .14, -.09, head)
			B.ico(hair, 1, 0, .17, -.14, head, Vector3(.04, .04, .05))
		"short":
			B.ico(hair, 1, 0, .2, 0, head, Vector3(.11, .065, .12)); B.box(hair, .05, .05, .03, .06, .2, .1, head, Vector3(0, 0, .4))
		"bald":
			B.box(hair, .19, .05, .1, 0, .13, -.07, head)
		"hood":
			B.ico(c("343a31"), 1, 0, .15, -.02, head, Vector3(.14, .16, .14)); B.box(dark, .13, .14, .02, 0, .1, .11, head)
	if L.get("cap", false):
		B.cyl(coat, .12, .12, .04, 10, 0, .23, 0, head); B.box(dark, .2, .012, .1, 0, .215, .1, head); B.box(acc, .05, .03, .01, 0, .245, .12, head)
	head.scale = Vector3.ONE * 1.25
	var root3 := bake(B)
	return {"root": root3, "head": head, "lids": lids, "mouth": mouth, "chin": chin, "arms": arms}

## Moves a person: open 0..1 (the voice), blink 0..1, t the clock, talk (true while speaking).
static func animate(p: Dictionary, open: float, blink: float, t: float, talk: bool) -> void:
	var h: Node3D = p.head
	var nod := open * 0.06 if talk else 0.0
	h.rotation = Vector3(0.04 * sin(t * 0.7) + nod, 0.12 * sin(t * 0.33) + 0.05 * sin(t * 1.1), 0.03 * sin(t * 0.5))
	(p.mouth as Node3D).scale = Vector3(1.0 - open * 0.15, 0.15 + open * 1.3, 1.0)
	(p.chin as Node3D).position.y = 0.04 - open * 0.018
	(p.lids as Node3D).scale = Vector3(1.0, clampf(blink, 0.02, 1.0), 1.0)
	(p.lids as Node3D).visible = blink > 0.05
	var k := 0
	for a in p.arms:
		var s := -1.0 if k == 0 else 1.0
		var g := (0.18 * maxf(0.0, sin(t * 1.3 + k * 2.0)) * open) if talk else 0.0
		(a[0] as Node3D).rotation = Vector3(-0.15 - g * 0.6, 0, s * 0.08)
		(a[1] as Node3D).rotation = Vector3(0.05 - g, s * -0.2, 0)
		k += 1

# ---------------- sets ----------------
## The Meridian News studio: curved desk, screens, light columns. Returns {"root", "anchor" (where the anchor sits),
## "cams": {name: [eye, target, fov]}, "screen": the big screen's MeshInstance3D}.
static func meridian() -> Dictionary:
	var B = Models.Builder.new(0, "vanguard")
	var r: Node3D = B.root
	var navy := c("16233d"); var navy2 := c("0c1528"); var gold := c("d6b054"); var glow := c("5aa0ff", 0.85); var white := c("e8eef6")
	B.box(c("0a111f"), 9, .05, 7, 0, -.025, -1.5, r)                       # floor
	for k in 9: B.box(c("16233d", 0.1), .02, .002, 7, -4 + k, .002, -1.5, r)
	B.box(navy2, 9, 4, .1, 0, 2, -3.2, r)                                   # back wall
	B.box(navy, 1.2, 4, 3, -4.2, 2, -1.8, r); B.box(navy, 1.2, 4, 3, 4.2, 2, -1.8, r)
	# light columns and strips
	for x in [-3.2, -2.2, 2.2, 3.2]:
		B.box(navy, .3, 3.6, .3, x, 1.8, -3.0, r); B.box(glow, .06, 3.2, .02, x, 1.8, -2.84, r)
	for y in [.6, 3.4]: B.box(glow, 8, .03, .02, 0, y, -3.14, r)
	# desk: three slabs in an arc, gold trim, a glowing logo strip
	for i in 3:
		var a := (i - 1) * .42
		var px := sin(a) * 1.3; var pz := cos(a) * 1.3 - 1.3
		B.box(navy, 1.15, .74, .62, px, .37, pz, r, Vector3(0, a, 0))
		B.box(c("0e1a30"), 1.2, .04, .7, px, .76, pz - .02, r, Vector3(0, a, 0))
		B.box(gold, 1.15, .025, .01, px + sin(a) * .31, .66, pz + cos(a) * .31, r, Vector3(0, a, 0))
		B.box(glow, 1.0, .05, .01, px + sin(a) * .312, .45, pz + cos(a) * .312, r, Vector3(0, a, 0))
	B.box(white, .21, .004, .3, .25, .785, -.05, r, Vector3(0, .2, 0)); B.box(white, .21, .004, .3, .28, .79, -.07, r, Vector3(0, .05, 0))
	B.box(c("2b2f31"), .02, .2, .02, -.35, .87, .05, r)                       # desk microphone
	B.box(c("2b2f31"), .04, .04, .06, -.35, .97, .07, r)
	B.box(c("101820"), .3, .2, .02, .55, .87, -.12, r, Vector3(-.3, -.5, 0))   # monitor
	B.box(c("5aa0ff", .7), .27, .17, .005, .555, .875, -.108, r, Vector3(-.3, -.5, 0))
	# chair back
	B.box(c("0c0f14"), .5, .7, .08, 0, .95, -.62, r)
	var root := bake(B)
	# the big screen behind: a flat glowing panel with the station's name on it
	var scr := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(3.6, 2.0); scr.mesh = qm
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color("1b3a74")
	scr.material_override = sm; scr.position = Vector3(1.5, 1.75, -3.12); root.add_child(scr)
	var lab := Label3D.new(); lab.text = "MERIDIAN"; lab.font_size = 200; lab.pixel_size = .0034; lab.modulate = Color("ebf2ff")
	lab.position = Vector3(1.5, 1.95, -3.1); lab.outline_size = 0; lab.shaded = false; root.add_child(lab)
	var lab2 := Label3D.new(); lab2.text = "N E W S"; lab2.font_size = 110; lab2.pixel_size = .0034; lab2.modulate = Color("d6b054")
	lab2.position = Vector3(1.5, 1.47, -3.1); lab2.outline_size = 0; lab2.shaded = false; root.add_child(lab2)
	return {"root": root, "anchor": Vector3(0, .52, -.48), "scale": 1.4,
		"cams": {"mid": [Vector3(.75, 1.4, 2.1), Vector3(.62, 1.12, -.45), 34.0], "close": [Vector3(.42, 1.42, 1.0), Vector3(.3, 1.22, -.45), 34.0],
			"wide": [Vector3(-.6, 1.65, 3.6), Vector3(.6, 1.1, -1.2), 42.0]}}

## The set of a programme's look, built.
static func set_of(look: String) -> Dictionary:
	match look:
		"dace": return command_room()
	return meridian()

## Which figure speaks a line: the speaker's own when there is one.
static func person_id(who: String) -> String:
	var k := who.to_lower()
	return k if LOOKS.has(k) else "roe"

## The Directorate map room: steel walls, an emblem, wall plots and a glowing map table in front of the commander.
static func command_room() -> Dictionary:
	var B = Models.Builder.new(0, "vanguard")
	var r: Node3D = B.root
	var steel := c("2c3540"); var steel2 := c("212830"); var trim := c("4a5560"); var gold := c("d6b054")
	var blue := c("7fb6e6", 0.8); var amber := c("ffb347", 0.85)
	B.box(c("161b21"), 9, .05, 7, 0, -.025, -1.5, r)                        # floor
	B.box(steel2, 9, 4, .1, 0, 2, -3.2, r)                                   # back wall, panelled
	for k in 9: B.box(trim, .04, 3.6, .02, -4 + k, 1.9, -3.14, r)
	B.box(trim, 9, .06, .03, 0, 3.0, -3.13, r); B.box(trim, 9, .06, .03, 0, .5, -3.13, r)
	B.box(steel, 1.2, 4, 3, -4.2, 2, -1.8, r); B.box(steel, 1.2, 4, 3, 4.2, 2, -1.8, r)
	# the Directorate's emblem behind the commander: a gold ring and a chevron
	B.cyl(gold, .42, .42, .03, 20, -.1, 2.15, -3.12, r, Vector3(PI / 2, 0, 0))
	B.cyl(steel2, .36, .36, .035, 20, -.1, 2.15, -3.11, r, Vector3(PI / 2, 0, 0))
	B.box(gold, .4, .07, .04, -.22, 2.12, -3.09, r, Vector3(0, 0, .6)); B.box(gold, .4, .07, .04, .02, 2.12, -3.09, r, Vector3(0, 0, -.6))
	# wall plots: dark screens with amber and blue traces
	for sx in [1.4, 2.9]:
		B.box(c("0b1016"), 1.3, .9, .04, sx, 1.85, -3.1, r)
		for k in 5: B.box(amber if k % 2 == 0 else blue, .9 - k * .1, .015, .01, sx - .1 + k * .03, 1.6 + k * .12, -3.075, r, Vector3(0, 0, .15 - k * .08))
	B.box(c("0b1016"), 1.1, .7, .04, -2.3, 1.7, -3.1, r)
	for k in 6: B.box(blue, .015, .5, .01, -2.75 + k * .17, 1.7, -3.075, r)
	# the map table: a steel frame with a glowing plan on top
	B.box(steel, 2.2, .96, .9, 0, .48, .05, r)
	B.box(trim, 2.26, .05, .96, 0, .985, .05, r)
	B.box(c("2d6fb0", 0.55), 2.05, .012, .8, 0, 1.012, .05, r)
	for k in 9: B.box(c("9fd0ff", 0.7), .006, .004, .8, -.96 + k * .24, 1.02, .05, r)
	for k in 4: B.box(c("9fd0ff", 0.7), 2.05, .004, .006, 0, 1.02, -.3 + k * .23, r)
	B.box(c("ff4a3a", 0.3), .06, .03, .06, .55, 1.03, .2, r); B.box(c("ff4a3a", 0.3), .06, .03, .06, .8, 1.03, -.1, r)
	B.box(c("4d9cff", 0.3), .06, .03, .06, -.6, 1.03, .3, r)
	# ceiling lamp over the table
	B.box(c("ffe7b8", 0.9), 1.2, .03, .2, 0, 3.2, .1, r); B.box(steel2, 1.3, .08, .3, 0, 3.26, .1, r)
	var root := bake(B)
	return {"root": root, "anchor": Vector3(-.1, .78, -.48), "scale": 1.4, "key": Color("fff4e6"), "rim": Color("ffb347"),
		"env": {"bg": Color("06090d"), "amb": Color("4a5666")},
		"cams": {"mid": [Vector3(.65, 1.75, 2.2), Vector3(.5, 1.38, -.45), 34.0], "close": [Vector3(.35, 1.72, 1.05), Vector3(.2, 1.5, -.45), 34.0],
			"wide": [Vector3(-.8, 2.1, 3.7), Vector3(.5, 1.3, -1.0), 42.0]}}

## Lights and sky for a set: a key, a fill and a rim.
static func lights(par: Node3D, key := Color("fff1dc"), rim := Color("6ea8ff"), ev := {}) -> void:
	var k := DirectionalLight3D.new(); k.light_color = key; k.light_energy = 1.1; k.shadow_enabled = true
	k.rotation_degrees = Vector3(-38, 28, 0); par.add_child(k)
	var f := OmniLight3D.new(); f.light_color = Color("cfdcff"); f.light_energy = 0.7; f.omni_range = 6.0; f.position = Vector3(-1.6, 1.8, 1.4); par.add_child(f)
	var r := OmniLight3D.new(); r.light_color = rim; r.light_energy = 1.6; r.omni_range = 4.0; r.position = Vector3(.8, 2.1, -1.6); par.add_child(r)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = ev.get("bg", Color("05080f"))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = ev.get("amb", Color("3a4a66")); env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true; env.glow_intensity = 0.6; env.glow_bloom = 0.08
	we.environment = env; par.add_child(we)
