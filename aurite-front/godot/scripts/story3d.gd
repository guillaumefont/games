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
	"brann": {"skin": "c99a7c", "hair": ["d8d4cc", "bald"], "coat": "4a3426", "shirt": "6c4a34", "acc": "e8742c", "kind": "apron", "beard": "d8d4cc"},
	"vey": {"skin": "e3b897", "hair": ["a8342a", "short"], "coat": "3a2a24", "shirt": "5a2a22", "acc": "e0782e", "kind": "field"},
	"cantor": {"skin": "c9c2aa", "hair": ["343a31", "hood"], "coat": "343a31", "shirt": "2a2e28", "acc": "8dffad", "kind": "robe"},
}

# ---------------- people, rigged (preview: AF_PEOPLE=1) ----------------
## Smooth rigged speakers (tools/people, MakeHuman CC0 base): one skinned mesh with face shapes open / wide / round / blink,
## a cut-down skeleton posed at the desk. Built in Blender by script into art/people/<who>.glb.
const PEOPLE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// vertex colour (linear), soft wrap light for skin and cloth, a gentle rim so they separate from dark sets
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.62;
	SPECULAR = 0.3;
	RIM = 0.35; RIM_TINT = 0.4;
}
"""
static var _pmat: ShaderMaterial

static func people_mat() -> ShaderMaterial:
	if _pmat == null:
		_pmat = ShaderMaterial.new(); _pmat.shader = Shader.new(); _pmat.shader.code = PEOPLE_SHADER
	return _pmat

static func has_rigged(who: String) -> bool:
	return Models.people_on() and ResourceLoader.exists("res://art/people/%s.glb" % who)

static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls): return n
	for k in n.get_children():
		var r := _find(k, cls)
		if r: return r
	return null

static func person_rigged(who: String) -> Dictionary:
	var inst: Node3D = (load("res://art/people/%s.glb" % who) as PackedScene).instantiate()
	var sk: Skeleton3D = _find(inst, "Skeleton3D"); var mi: MeshInstance3D = _find(inst, "MeshInstance3D")
	mi.material_override = people_mat()
	var root := Node3D.new(); root.add_child(inst)
	# metres, waist (spine03) to the old figure's waist at y 0, a touch larger so the head reads like the old one
	var waist: Vector3 = sk.get_bone_global_rest(sk.find_bone("spine03")).origin
	inst.scale = Vector3.ONE * 1.3; inst.position = -waist * 1.3 + Vector3(0, 0.0, -0.06)
	var shapes := {}
	for nm in ["open", "wide", "round", "blink", "brow_up", "frown", "smile"]: shapes[nm] = mi.find_blend_shape_by_name(nm)
	var bones := {}
	for nm in ["head", "neck02", "spine05", "eye.L", "eye.R", "upperarm01.L", "upperarm01.R", "lowerarm01.L", "lowerarm01.R"]:
		bones[nm] = sk.find_bone(nm)
	sk.set_bone_pose_scale(bones.head, Vector3.ONE * 1.12)   # a slightly heroic head, like the old figures
	return {"root": root, "rigged": true, "sk": sk, "mesh": mi, "shapes": shapes, "bones": bones}

## Rigged speaker: the voice opens the jaw and shapes the lips, the head drifts and nods, eyes glance, hands gesture.
static func animate_rigged(p: Dictionary, open: float, blink: float, t: float, talk: bool) -> void:
	var sk: Skeleton3D = p.sk; var mi: MeshInstance3D = p.mesh; var S: Dictionary = p.shapes; var Bn: Dictionary = p.bones
	var o := clampf(open, 0.0, 1.0)
	mi.set_blend_shape_value(S.open, o * 0.85)
	mi.set_blend_shape_value(S.wide, o * (0.5 + 0.5 * sin(t * 5.3)) * 0.8 if talk else 0.15)
	mi.set_blend_shape_value(S.round, o * maxf(0.0, sin(t * 3.7 + 1.0)) * 0.7 if talk else 0.0)
	mi.set_blend_shape_value(S.blink, clampf(blink, 0.0, 1.0))
	# the line's mood (set by the broadcast): grave lines frown and lean in, questions lift the brows, sign-offs smile and
	# sit back; on plain lines the brows rise on the loud syllables. Eased so a face never snaps.
	var md: String = p.get("mood", "")
	var want := Vector3(0.0, 0.0, 0.0)   # brow_up, frown, smile
	if md == "grave": want = Vector3(0.0, 0.75, 0.0)
	elif md == "ask": want = Vector3(0.85, 0.0, 0.0)
	elif md == "warm": want = Vector3(0.25, 0.0, 0.6)
	if talk and md != "grave": want.x = maxf(want.x, clampf((o - 0.45) * 2.2, 0.0, 1.0) * 0.9)
	var fx: Vector3 = p.get("fx", Vector3.ZERO)
	fx = fx.lerp(want, 0.12); p.fx = fx
	for i in 3:
		var sh: int = S.get(["brow_up", "frown", "smile"][i], -1)
		if sh >= 0: mi.set_blend_shape_value(sh, fx[i])
	var lean: float = p.get("lean", 0.0)
	lean = lerpf(lean, 0.08 if md == "grave" else (-0.04 if md == "warm" else 0.0), 0.04); p.lean = lean
	var nod := o * 0.05 if talk else 0.0
	# a speaker addressing the camera ("gaze": its yaw in the figure's own frame, see face_camera) holds it: the head
	# turns to it and only drifts a little, the eyes stay on the lens
	var gz: float = p.get("gaze", 0.0); var sway := 0.3 if p.has("gaze") else 1.0
	_turn(sk, Bn.head, Vector3(0.05 * sin(t * 0.7) + nod, gz * 0.6 + sway * (0.13 * sin(t * 0.33) + 0.05 * sin(t * 1.1)), 0.03 * sin(t * 0.5)))
	_turn(sk, Bn.neck02, Vector3(0.02 * sin(t * 0.5), gz * 0.4 + sway * 0.05 * sin(t * 0.33), 0.0))
	_turn(sk, Bn.spine05, Vector3(0.015 * sin(t * 0.9) + lean, 0.0, 0.01 * sin(t * 0.4)))   # breathing, leaning in or back
	var gx := (0.25 * sin(t * 0.23) + 0.1 * sin(t * 0.71)) * (0.15 if p.has("gaze") else 1.0)
	for e in ["eye.L", "eye.R"]: _turn(sk, Bn[e], Vector3(0.03 * sin(t * 0.4), gx * 0.25, 0.0))
	var k := 0
	for sd in ["L", "R"]:
		# a beat gesture with the loud syllables, larger and two-handed on grave lines
		var amp := 0.38 if md == "grave" else 0.3
		var g := (amp * maxf(0.0, sin(t * 1.3 + k * 2.0)) * o) if talk else 0.0
		_turn(sk, Bn["upperarm01." + sd], Vector3(-g * 0.5, 0.0, 0.0))
		_turn(sk, Bn["lowerarm01." + sd], Vector3(-g * 1.4, 0.0, 0.0))
		k += 1

## Turns a seated speaker toward the camera: the body a quarter of the way (they stay at their desk), the rest by the
## head and neck in animate. Call every frame before animate.
static func face_camera(p: Dictionary, cam: Vector3, dt: float) -> void:
	var r: Node3D = p.root
	var d := cam - r.global_position
	var want := atan2(d.x, d.z) - (r.get_parent() as Node3D).global_rotation.y if r.get_parent() is Node3D else atan2(d.x, d.z)
	var body := lerp_angle(r.rotation.y, want * 0.35, minf(1.0, dt * 3.0))
	r.rotation.y = body
	p.gaze = lerp_angle(float(p.get("gaze", 0.0)), wrapf(want - body, -PI, PI), minf(1.0, dt * 4.0))

static func _turn(sk: Skeleton3D, b: int, e: Vector3) -> void:
	if b < 0: return
	sk.set_bone_pose_rotation(b, Quaternion.from_euler(e) * sk.get_bone_rest(b).basis.get_rotation_quaternion())

## Builds a seated (or standing) speaker from the waist up, facing +Z. Returns the root and the moving parts.
static func person(who: String) -> Dictionary:
	if has_rigged(who): return person_rigged(who)
	var L: Dictionary = LOOKS.get(who, LOOKS.roe)
	var B = Models.Builder.new(0, "vanguard")
	if OS.get_environment("AF_PEOPLE") == "soft": B.soft = 0.045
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
			B.ico(c("343a31"), 1, 0, .16, -.05, head, Vector3(.135, .155, .13)); B.box(c("343a31"), .24, .05, .08, 0, .25, .06, head)
			B.box(c("343a31"), .04, .2, .1, -.115, .12, .04, head); B.box(c("343a31"), .04, .2, .1, .115, .12, .04, head)
	if L.get("cap", false):
		B.cyl(coat, .12, .12, .04, 10, 0, .23, 0, head); B.box(dark, .2, .012, .1, 0, .215, .1, head); B.box(acc, .05, .03, .01, 0, .245, .12, head)
	head.scale = Vector3.ONE * 1.25
	var root3 := bake(B)
	return {"root": root3, "head": head, "lids": lids, "mouth": mouth, "chin": chin, "arms": arms}

## Moves a person: open 0..1 (the voice), blink 0..1, t the clock, talk (true while speaking).
static func animate(p: Dictionary, open: float, blink: float, t: float, talk: bool) -> void:
	if p.has("rigged"): animate_rigged(p, open, blink, t, talk); return
	var h: Node3D = p.head
	var nod := open * 0.06 if talk else 0.0
	var gz: float = p.get("gaze", 0.0); var sway := 0.3 if p.has("gaze") else 1.0
	h.rotation = Vector3(0.04 * sin(t * 0.7) + nod, gz + sway * (0.12 * sin(t * 0.33) + 0.05 * sin(t * 1.1)), 0.03 * sin(t * 0.5))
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
	for x in [-3.2, -2.2, .65, 3.45]:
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
	var scr := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(2.6, 1.8); scr.mesh = qm
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color("1b3a74")
	scr.material_override = sm; scr.position = Vector3(2.05, 1.75, -3.12); root.add_child(scr)
	var lab := Label3D.new(); lab.text = "MERIDIAN"; lab.font_size = 200; lab.pixel_size = .0026; lab.modulate = Color("ebf2ff")
	lab.position = Vector3(2.05, 1.95, -3.1); lab.outline_size = 0; lab.shaded = false; root.add_child(lab)
	var lab2 := Label3D.new(); lab2.text = "N E W S"; lab2.font_size = 110; lab2.pixel_size = .0026; lab2.modulate = Color("d6b054")
	lab2.position = Vector3(2.05, 1.47, -3.1); lab2.outline_size = 0; lab2.shaded = false; root.add_child(lab2)
	return {"root": root, "anchor": Vector3(0, .52, -.48), "scale": 1.4,
		"cams": {"mid": [Vector3(.75, 1.4, 2.1), Vector3(.62, 1.12, -.45), 34.0], "close": [Vector3(.05, 1.52, 1.3), Vector3(.42, 1.36, -.45), 34.0],
			"wide": [Vector3(-.6, 1.65, 3.6), Vector3(.6, 1.1, -1.2), 42.0]}}

## Which set a line plays in: its programme's, or for Campaign III's overheard broadcasts, the speaker's own.
static func set_for(look: String, who: String) -> String:
	if look == "overheard":
		return {"ROE": "meridian", "QUILL": "wire", "DACE": "dace", "HARROW": "dace", "BRANN": "brann", "CANTOR": "cantor"}.get(who, "wire")
	return look

## A set, built, with its extra camera setups.
static func set_of(id: String) -> Dictionary:
	var st: Dictionary
	match id:
		"dace": st = command_room()
		"wire": st = wire_room()
		"brann": st = field_tent()
		"cantor": st = crater()
		_: st = meridian()
	more_cams(st.cams)
	return st

## Three more setups from a set's own close shot, so an episode is not cut from the same three angles every time:
## "side" (three-quarters from the speaker's left), "low" (a little below the eyes, looking up: weight, menace) and
## "tight" (eyes and mouth fill the frame, for the lines that land).
static func more_cams(cams: Dictionary) -> void:
	var ce: Vector3 = cams.close[0]; var ct: Vector3 = cams.close[1]
	var head := ct.y + .02
	if not cams.has("side"): cams.side = [Vector3(-.95, head + .12, 1.25), Vector3(-.28, head - .1, -.45), 34.0]
	if not cams.has("low"): cams.low = [Vector3(.55, head - .32, 1.35), Vector3(.3, head + .02, -.45), 36.0]
	if not cams.has("tight"): cams.tight = [Vector3(ce.x * .5, head + .04, .62), Vector3(ct.x * .5 - .02, head + .02, -.45), 30.0]

## The Valley Wire: a pirate station in a back room. Brick, a radio set, a bulb on a wire, papers pinned up.
static func wire_room() -> Dictionary:
	var B = Models.Builder.new(0, "vanguard")
	var r: Node3D = B.root
	var brick := c("6e3b2a"); var brick2 := c("5a3022"); var wood := c("6b4a2e"); var wood2 := c("4a3220"); var metal := c("5d6266")
	var paper := c("e6dcc0"); var orange := c("e0782e", 0.6)
	B.box(c("2a1f18"), 9, .05, 7, 0, -.025, -1.5, r)
	B.box(brick2, 9, 4, .1, 0, 2, -3.2, r)
	for row in 26:
		var off := 0.0 if row % 2 == 0 else .2
		for k in 22:
			B.box(brick if (row * 7 + k * 3) % 5 else brick.darkened(.15), .36, .13, .03, -4.2 + off + k * .4, .08 + row * .15, -3.14, r)
	B.box(c("3a2a20"), 1.2, 4, 3, -4.2, 2, -1.8, r); B.box(c("3a2a20"), 1.2, 4, 3, 4.2, 2, -1.8, r)
	# pinned papers and a hand-painted sign
	for k in 5: B.box(paper, .32, .42, .01, 1.0 + k * .45 - (k % 2) * .1, 2.0 + (k % 3) * .25, -3.1, r, Vector3(0, 0, (k - 2) * .06))
	B.box(wood2, 1.8, .4, .04, -1.6, 2.6, -3.1, r)
	# the table and the radio set on it
	B.box(wood, 2.0, .06, .9, 0, .76, .05, r)
	for x in [-.9, .9]:
		for z in [-.35, .45]: B.box(wood2, .06, .76, .06, x, .38, z, r)
	B.box(metal, .7, .36, .32, .6, .97, -.15, r); B.box(c("1c1d20"), .6, .14, .01, .6, 1.02, .015, r)
	for k in 3: B.cyl(c("c9a227"), .03, .03, .02, 8, .4 + k * .14, .9, .02, r, Vector3(PI / 2, 0, 0))
	B.box(orange, .2, .06, .005, .7, 1.03, .021, r)
	B.box(c("2b2f31"), .02, .26, .02, -.3, .9, .1, r); B.cyl(c("2b2f31"), .05, .05, .1, 10, -.3, 1.06, .1, r)   # the microphone
	B.box(paper, .25, .004, .33, -.6, .795, .15, r, Vector3(0, .3, 0))
	B.cyl(c("7a5a3a"), .05, .045, .12, 8, -.8, .84, -.1, r)                   # a mug
	# the bulb on its wire
	B.box(c("1c1d20"), .01, 1.0, .01, -.2, 3.0, .2, r); B.ico(c("ffd890", 0.9), 1, -.2, 2.45, .2, r, Vector3(.06, .08, .06))
	var root := bake(B)
	return {"root": root, "anchor": Vector3(-.1, .5, -.5), "scale": 1.4, "key": Color("ffd8a0"), "rim": Color("e0782e"),
		"env": {"bg": Color("0d0806"), "amb": Color("4a3a30")},
		"cams": {"mid": [Vector3(.6, 1.45, 2.0), Vector3(.5, 1.12, -.45), 34.0], "close": [Vector3(.35, 1.42, 1.0), Vector3(.2, 1.22, -.45), 34.0],
			"wide": [Vector3(-.9, 1.7, 3.5), Vector3(.5, 1.1, -1.2), 42.0]}}

## The Pact's field tent: canvas sloping in, a lantern, a crate for a table with a map weighted down by tools.
static func field_tent() -> Dictionary:
	var B = Models.Builder.new(0, "ashen")
	var r: Node3D = B.root
	var canvas := c("7a6a4c"); var canvas2 := c("5e5038"); var wood := c("7d6040"); var iron := c("4a4644"); var orange := c("e8742c")
	B.box(c("3a2e20"), 9, .05, 7, 0, -.025, -1.5, r)
	B.box(canvas2, 9, 4, .1, 0, 2, -3.2, r)
	B.box(canvas, 9, .1, 4, 0, 3.0, -1.6, r, Vector3(-.35, 0, 0))             # the roof slope
	B.box(canvas, 4, 4, .1, -3.2, 2, -1.8, r, Vector3(0, .5, 0)); B.box(canvas, 4, 4, .1, 3.2, 2, -1.8, r, Vector3(0, -.5, 0))
	for x in [-1.8, 0.0, 1.8]: B.box(wood, .1, 3.6, .1, x, 1.8, -3.05, r)     # poles
	for k in 6: B.box(canvas2.darkened(.1), .02, 3.6, .02, -2.5 + k, 1.8, -3.13, r)
	# a Pact banner: orange cloth with an iron bar
	B.box(orange, .8, 1.3, .02, 1.0, 1.95, -3.1, r); B.box(iron, .9, .06, .06, 1.0, 2.62, -3.08, r)
	B.box(c("2a1d14"), .3, .3, .025, 1.0, 2.0, -3.085, r, Vector3(0, 0, .785))
	# crates and the map on them
	B.box(wood, 1.9, .8, .85, 0, .4, .05, r)
	for k in 4: B.box(wood.darkened(.2), 1.92, .04, .87, 0, .1 + k * .2, .05, r)
	B.box(c("d9c9a6"), 1.3, .01, .65, 0, .805, .05, r)
	for k in 5: B.box(c("8a5a3a"), .5 - k * .06, .004, .01, -.3 + k * .12, .812, -.1 + k * .07, r, Vector3(0, k * .4, 0))
	B.box(c("b0242a", 0.4), .05, .02, .05, .3, .82, .1, r); B.box(c("b0242a", 0.4), .05, .02, .05, -.2, .82, -.05, r)
	B.box(iron, .3, .05, .06, .5, .83, .25, r, Vector3(0, .5, 0)); B.box(iron, .06, .03, .25, -.5, .83, .2, r)   # spanner, chisel
	# the lantern hanging from the ridge pole
	B.box(iron, .01, .6, .01, .5, 3.0, .3, r); B.box(iron, .16, .03, .16, .5, 2.68, .3, r)
	B.box(c("ffb347", 0.85), .12, .18, .12, .5, 2.56, .3, r); B.box(iron, .16, .03, .16, .5, 2.45, .3, r)
	var root := bake(B)
	return {"root": root, "anchor": Vector3(-.05, .58, -.48), "scale": 1.4, "key": Color("ffe2bf"), "rim": Color("e8742c"),
		"env": {"bg": Color("0f0a06"), "amb": Color("7a6450"), "face": 0.9},
		"cams": {"mid": [Vector3(.65, 1.55, 2.1), Vector3(.5, 1.2, -.45), 34.0], "close": [Vector3(.35, 1.55, 1.05), Vector3(.2, 1.32, -.45), 34.0],
			"wide": [Vector3(-.8, 1.9, 3.6), Vector3(.5, 1.2, -1.2), 42.0]}}

## The crater where the Cantor speaks: dark rock, aurite growing in spires, the song's green light from below.
static func crater() -> Dictionary:
	var B = Models.Builder.new(0, "choir")
	var r: Node3D = B.root
	var rock := c("2a2824"); var rock2 := c("1d1c19"); var crys := c("7dffa0", 0.55); var crysD := c("3fbf68", 0.3)
	B.box(rock2, 12, .05, 9, 0, -.025, -2, r)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for k in 14:
		var a := -1.4 + k * .22
		var d := 4.2 + rng.randf() * .8
		B.ico(rock if k % 2 else rock2, 1, sin(a) * d, rng.randf_range(.6, 1.6), -cos(a) * d + .3, r, Vector3(1.1, rng.randf_range(1.2, 2.4), .9))
	# aurite spires, near and far
	for k in 11:
		var x := rng.randf_range(-3.2, 3.2); var z := rng.randf_range(-3.4, -1.6)
		var h := rng.randf_range(.4, 1.3)
		if absf(x) < 1.0 and z > -2.6: x += signf(x + .01) * 1.2
		B.gem(crys if k % 3 else crysD, .09 + h * .06, h, .09 + h * .06, x, h * .5, z, r, Vector3(rng.randf_range(-.3, .3), 0, rng.randf_range(-.3, .3)))
	for k in 5: B.gem(crys, .05, .25, .05, -.9 + k * .45, .12, .5 + (k % 2) * .2, r, Vector3(0, 0, (k - 2) * .2))
	# a stone the Cantor stands at
	B.box(rock, .9, .7, .6, 0, .35, .1, r, Vector3(0, .1, 0)); B.gem(crysD, .06, .12, .06, .2, .78, .15, r)
	var root := bake(B)
	return {"root": root, "anchor": Vector3(0, .62, -.45), "scale": 1.4, "key": Color("b8ffd0"), "rim": Color("8dffad"),
		"env": {"bg": Color("07100b"), "amb": Color("4a7a5a"), "face": 1.3},
		"cams": {"mid": [Vector3(.6, 1.5, 2.1), Vector3(.45, 1.24, -.45), 34.0], "close": [Vector3(.3, 1.5, 1.05), Vector3(.15, 1.36, -.45), 34.0],
			"wide": [Vector3(-.9, 1.9, 3.7), Vector3(.45, 1.2, -1.3), 44.0]}}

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
		"env": {"bg": Color("06090d"), "amb": Color("5c6a7c")},
		"cams": {"mid": [Vector3(.65, 1.75, 2.2), Vector3(.5, 1.38, -.45), 34.0], "close": [Vector3(.35, 1.72, 1.05), Vector3(.2, 1.5, -.45), 34.0],
			"wide": [Vector3(-.8, 2.1, 3.7), Vector3(.5, 1.3, -1.0), 42.0]}}

## Lights and sky for a set: a key, a fill and a rim.
static func lights(par: Node3D, key := Color("fff1dc"), rim := Color("6ea8ff"), ev := {}) -> void:
	var k := DirectionalLight3D.new(); k.light_color = key; k.light_energy = 1.1; k.shadow_enabled = true
	k.rotation_degrees = Vector3(-38, 28, 0); par.add_child(k)
	var f := OmniLight3D.new(); f.light_color = Color("cfdcff"); f.light_energy = 0.7; f.omni_range = 6.0; f.position = Vector3(-1.6, 1.8, 1.4); par.add_child(f)
	# a soft light from the lens side, so a face reads even in the darkest rooms (crater, tent) on a phone
	var fc := OmniLight3D.new(); fc.light_color = key; fc.light_energy = ev.get("face", 0.55); fc.omni_range = 3.2; fc.position = Vector3(.5, 1.7, 1.6); par.add_child(fc)
	var r := OmniLight3D.new(); r.light_color = rim; r.light_energy = 1.6; r.omni_range = 4.0; r.position = Vector3(.8, 2.1, -1.6); par.add_child(r)
	var we := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = ev.get("bg", Color("05080f"))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = ev.get("amb", Color("3a4a66")); env.ambient_light_energy = 0.8   # phones show dark rooms darker still
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true; env.glow_intensity = 0.6; env.glow_bloom = 0.08
	we.environment = env; par.add_child(we)
