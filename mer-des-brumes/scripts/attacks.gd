class_name Attacks
extends RefCounted
## What each ship style fires, throws and swings (2026-12-25, Guillaume: "que chaque attaque des
## personnages soit vraiment différente"): its cannonballs, pistol and musket shots, grenades,
## blades, the weapons in the men's hands and how each of them bursts. Looks only: damage,
## range and speed are the same in every style.
##
## Shapes are about one unit in radius, pointing to +z; `shape` draws them with the style's
## colours (Looks) and `node` gives one ready to fly.

## ball / pistolet / fusil / grenade: [shape, size, motion, trail shape or ""].
## Motions: tumble, spin (flat, like a shuriken), face (points where it goes), wobble (upright).
## arms: the weapon each shooter holds, [form, top shape] (forms: pistol, staff, bow, tube, hand).
## blade: the swordsmen's and the captain's. burst / hit: BURSTS (big, small).
const K := {
	"classique": {"ball": ["iron", 0.42, "tumble", "smoke"], "pistolet": ["lead", 0.2, "face", ""], "fusil": ["streak", 0.3, "face", ""],
		"grenade": ["grenade", 0.32, "tumble", "spark"], "arms": {"pistolet": ["pistol", ""], "fusil": ["musket", ""]}, "blade": "steel", "burst": "fire", "hit": "sparks"},
	"foret": {"ball": ["acorn", 0.5, "tumble", "leaf"], "pistolet": ["berry", 0.24, "tumble", ""], "fusil": ["arrow", 0.5, "face", "leaf"],
		"grenade": ["hive", 0.4, "tumble", "bee"], "arms": {"pistolet": ["sling", "berry"], "fusil": ["bow", ""]}, "blade": "thorn", "burst": "leaves", "hit": "leaf"},
	"glace": {"ball": ["snowball", 0.55, "tumble", "flake"], "pistolet": ["shard", 0.32, "face", "flake"], "fusil": ["flake", 0.4, "spin", "flake"],
		"grenade": ["snowman", 0.42, "wobble", "flake"], "arms": {"pistolet": ["pistol", "shard"], "fusil": ["staff", "flake"]}, "blade": "shard", "burst": "frost", "hit": "flake"},
	"magie": {"ball": ["orb", 0.5, "spin", "star"], "pistolet": ["star", 0.3, "spin", "sparkle"], "fusil": ["moon", 0.42, "spin", "sparkle"],
		"grenade": ["flask", 0.42, "tumble", "sparkle"], "arms": {"pistolet": ["wand", "star"], "fusil": ["staff", "moon"]}, "blade": "magic", "burst": "spell", "hit": "star"},
	"abysses": {"ball": ["pearl", 0.5, "tumble", "bubble"], "pistolet": ["bubble", 0.3, "wobble", ""], "fusil": ["fish", 0.42, "face", "bubble"],
		"grenade": ["octopus", 0.42, "wobble", "bubble"], "arms": {"pistolet": ["hand", "shell"], "fusil": ["trident", ""]}, "blade": "coral", "burst": "water", "hit": "bubble"},
	"volcan": {"ball": ["meteor", 0.55, "face", "flame"], "pistolet": ["ember", 0.24, "face", "flame"], "fusil": ["flame", 0.42, "face", "ember"],
		"grenade": ["lavabomb", 0.42, "wobble", "ember"], "arms": {"pistolet": ["wand", "flame"], "fusil": ["tube", "ember"]}, "blade": "lava", "burst": "lava", "hit": "ember"},
	"festin": {"ball": ["melon", 0.52, "tumble", ""], "pistolet": ["tomato", 0.26, "tumble", ""], "fusil": ["sausage", 0.36, "face", ""],
		"grenade": ["cake", 0.42, "wobble", ""], "arms": {"pistolet": ["pistol", "tomato"], "fusil": ["fork", ""]}, "blade": "baguette", "burst": "juice", "hit": "slice"},
	"cirque": {"ball": ["beachball", 0.55, "tumble", "confetti"], "pistolet": ["jball", 0.24, "tumble", "confetti"], "fusil": ["hoop", 0.4, "spin", "confetti"],
		"grenade": ["pie", 0.42, "tumble", ""], "arms": {"pistolet": ["pistol", "jball"], "fusil": ["tube", "hoop"]}, "blade": "club", "burst": "confetti", "hit": "confetti"},
	"viking": {"ball": ["rune", 0.52, "tumble", "smoke"], "pistolet": ["axe", 0.42, "tumble", ""], "fusil": ["spear", 0.7, "face", ""],
		"grenade": ["barrel", 0.4, "tumble", "foam"], "arms": {"pistolet": ["hand", "axe"], "fusil": ["hand", "spear"]}, "blade": "axe", "burst": "mead", "hit": "sparks"},
	"bonbon": {"ball": ["gumball", 0.55, "tumble", "sprinkle"], "pistolet": ["bean", 0.26, "tumble", ""], "fusil": ["donut", 0.34, "spin", "sprinkle"],
		"grenade": ["cupcake", 0.42, "wobble", "sprinkle"], "arms": {"pistolet": ["pistol", "bean"], "fusil": ["staff", "lolly"]}, "blade": "cane", "burst": "sugar", "hit": "sprinkle"},
	"pharaon": {"ball": ["sun", 0.5, "spin", "sparkle"], "pistolet": ["scarab", 0.28, "face", ""], "fusil": ["ray", 0.55, "face", "sparkle"],
		"grenade": ["urn", 0.42, "tumble", "sand"], "arms": {"pistolet": ["wand", "scarab"], "fusil": ["staff", "ankh"]}, "blade": "khopesh", "burst": "sand", "hit": "sandhit"},
	"samourai": {"ball": ["lantern", 0.5, "wobble", "petal"], "pistolet": ["shuriken", 0.34, "spin", ""], "fusil": ["arrow", 0.55, "face", "petal"],
		"grenade": ["rocket", 0.42, "face", "spark"], "arms": {"pistolet": ["hand", "shuriken"], "fusil": ["bow", ""]}, "blade": "katana", "burst": "fireworks", "hit": "petal"},
	"vapeur": {"ball": ["gear", 0.5, "tumble", "smoke"], "pistolet": ["rivet", 0.24, "face", "smoke"], "fusil": ["zap", 0.5, "face", ""],
		"grenade": ["clockbomb", 0.4, "tumble", "smoke"], "arms": {"pistolet": ["pistol", "gear"], "fusil": ["staff", "coil"]}, "blade": "drill", "burst": "gears", "hit": "gear"},
	"squelette": {"ball": ["skull", 0.5, "face", "wisp"], "pistolet": ["tooth", 0.24, "tumble", ""], "fusil": ["bone", 0.42, "tumble", ""],
		"grenade": ["skullbomb", 0.42, "tumble", "wisp"], "arms": {"pistolet": ["pistol", "skull"], "fusil": ["staff", "skull"]}, "blade": "femur", "burst": "bones", "hit": "bone"},
	"fantome": {"ball": ["ghost", 0.55, "face", "wisp"], "pistolet": ["wisp", 0.28, "face", "wisp"], "fusil": ["ghost", 0.3, "face", "wisp"],
		"grenade": ["pumpkin", 0.42, "tumble", "wisp"], "arms": {"pistolet": ["wand", "wisp"], "fusil": ["staff", "cage"]}, "blade": "scythe", "burst": "souls", "hit": "wisp"},
	"orage": {"ball": ["cloud", 0.5, "wobble", "zap"], "pistolet": ["zap", 0.36, "face", ""], "fusil": ["bolt", 0.55, "face", "zap"],
		"grenade": ["stormjar", 0.42, "tumble", "zap"], "arms": {"pistolet": ["wand", "zap"], "fusil": ["staff", "bolt"]}, "blade": "bolt", "burst": "thunder", "hit": "zap"},
	"cosmos": {"ball": ["planet", 0.45, "spin", "star"], "pistolet": ["laser", 0.34, "face", ""], "fusil": ["comet", 0.36, "face", "sparkle"],
		"grenade": ["blackhole", 0.42, "spin", "sparkle"], "arms": {"pistolet": ["pistol", "ring"], "fusil": ["tube", "star"]}, "blade": "laser", "burst": "galaxy", "hit": "star"},
	"or": {"ball": ["nugget", 0.5, "tumble", "coin"], "pistolet": ["coin", 0.26, "tumble", "sparkle"], "fusil": ["ingot", 0.34, "face", "sparkle"],
		"grenade": ["chest", 0.42, "tumble", "coin"], "arms": {"pistolet": ["pistol", "coin"], "fusil": ["staff", "crown"]}, "blade": "gold", "burst": "treasure", "hit": "coin"},
	"emeraude": {"ball": ["emerald", 0.6, "spin", "sparkle"], "pistolet": ["emerald", 0.28, "spin", "sparkle"], "fusil": ["crystal", 0.6, "face", "sparkle"],
		"grenade": ["geode", 0.45, "tumble", "sparkle"], "arms": {"pistolet": ["pistol", "emerald"], "fusil": ["staff", "emerald"]}, "blade": "gem", "burst": "crystals", "hit": "emerald"},
}

## A burst is a list of [shape, how many, size, spread, up, life, grow, gravity, spin]
## (a spread of 0 stays in place; "ring" and "flash" swell).
const BURSTS := {
	"fire": [["flash", 1, 0.45, 0, 0, 0.25, 4, 0, 0], ["flame", 6, 0.3, 3, 4, 0.55, 0, 5, 6], ["smoke", 5, 0.4, 1.4, 2, 1.0, 1.2, 0, 0]],
	"leaves": [["ring", 1, 0.4, 0, 0, 0.35, 6, 0, 0], ["leaf", 12, 0.28, 3.6, 5, 1.2, 0, 5, 7], ["bee", 4, 0.16, 4, 3, 1.2, 0, 0, 0]],
	"frost": [["ring", 1, 0.4, 0, 0, 0.35, 6, 0, 0], ["shard", 7, 0.36, 3.5, 5, 0.9, 0, 9, 8], ["flake", 6, 0.25, 2.5, 3, 1.3, 0, 1.5, 3], ["snowball", 3, 0.35, 1, 1.5, 0.9, 1, 0, 0]],
	"spell": [["ring", 1, 0.4, 0, 0, 0.45, 7, 0, 0], ["star", 9, 0.26, 3.5, 5, 1.1, 0, 3, 6], ["moon", 3, 0.3, 2, 4, 1.1, 0, 1, 5], ["orb", 1, 0.3, 0, 1, 0.5, 3, 0, 0]],
	"water": [["ring", 1, 0.4, 0, 0, 0.4, 6, 0, 0], ["bubble", 11, 0.26, 2.4, 4, 1.3, 0.3, -1, 0], ["fish", 3, 0.28, 3, 7, 1.1, 0, 12, 9]],
	"lava": [["flash", 1, 0.5, 0, 0, 0.3, 4, 0, 0], ["flame", 6, 0.42, 1.2, 5, 0.7, 0.4, 0, 0], ["ember", 9, 0.2, 4.5, 7, 1.0, 0, 12, 8], ["smoke", 3, 0.5, 1, 2, 1.1, 1, 0, 0]],
	"juice": [["splat", 1, 0.5, 0, 0, 0.6, 2.5, 0, 0], ["slice", 7, 0.34, 3.5, 6, 1.0, 0, 11, 9], ["tomato", 4, 0.18, 3, 5, 0.9, 0, 11, 6]],
	"confetti": [["flash", 1, 0.4, 0, 0, 0.2, 4, 0, 0], ["confetti", 9, 0.22, 4, 7, 1.4, 0, 6, 10], ["confetti2", 9, 0.22, 4, 6, 1.4, 0, 6, 10], ["jball", 3, 0.2, 3, 7, 1.0, 0, 12, 4]],
	"mead": [["ring", 1, 0.4, 0, 0, 0.35, 6, 0, 0], ["foam", 8, 0.35, 2.4, 3.5, 0.9, 0.5, 4, 0], ["plank", 7, 0.32, 4, 6, 1.0, 0, 12, 9]],
	"sugar": [["ring", 1, 0.4, 0, 0, 0.35, 6, 0, 0], ["sprinkle", 14, 0.24, 4, 6, 1.1, 0, 8, 10], ["bean", 5, 0.2, 3, 6, 1.0, 0, 11, 6], ["foam", 3, 0.4, 1, 1.5, 0.9, 1, 0, 0]],
	"sand": [["ring", 1, 0.4, 0, 0, 0.4, 6, 0, 0], ["sand", 9, 0.42, 1.8, 4, 1.1, 0.9, 0, 0], ["scarab", 5, 0.2, 4, 4, 1.0, 0, 6, 0], ["sun", 1, 0.4, 0, 2, 0.6, 2, 0, 0]],
	"fireworks": [["flash", 1, 0.5, 0, 0, 0.25, 4, 0, 0], ["fwred", 8, 0.17, 5.5, 6, 0.9, 0, 5, 0], ["fwgold", 8, 0.17, 4.5, 8, 1.0, 0, 5, 0], ["petal", 8, 0.22, 2.4, 3, 1.5, 0, 2, 4]],
	"gears": [["flash", 1, 0.4, 0, 0, 0.2, 4, 0, 0], ["gear", 6, 0.26, 4, 6, 1.0, 0, 11, 10], ["zap", 4, 0.4, 2, 2, 0.3, 0, 0, 12], ["steam", 7, 0.4, 1.5, 3, 1.1, 1.2, 0, 0]],
	"bones": [["ring", 1, 0.4, 0, 0, 0.35, 6, 0, 0], ["bone", 8, 0.3, 4, 6, 1.1, 0, 11, 10], ["wisp", 5, 0.32, 1.4, 3, 0.9, 0.3, 0, 0], ["skull", 1, 0.35, 0.5, 6, 1.0, 0, 9, 5]],
	"souls": [["ring", 1, 0.4, 0, 0, 0.5, 6, 0, 0], ["ghost", 5, 0.32, 1.8, 3.5, 1.5, 0.2, -1, 0], ["wisp", 8, 0.26, 2.6, 2.5, 1.0, 0, 0, 0]],
	"thunder": [["skybolt", 1, 1.0, 0, 0, 0.32, 0, 0, 0], ["flash", 1, 0.5, 0, 0, 0.25, 5, 0, 0], ["zap", 8, 0.42, 4.5, 3, 0.45, 0, 0, 14], ["cloud", 3, 0.4, 1.2, 1.8, 1.1, 0.6, 0, 0]],
	"galaxy": [["ring", 1, 0.5, 0, 0, 0.7, 5, 0, 0], ["void", 1, 1.3, 0, 0, 0.7, -2.5, 0, 0], ["star", 10, 0.22, 4, 4, 1.2, 0, 0, 5], ["planet", 2, 0.2, 2.5, 5, 1.1, 0, 7, 3]],
	"treasure": [["flash", 1, 0.5, 0, 0, 0.25, 4, 0, 0], ["coin", 14, 0.22, 4, 8, 1.3, 0, 12, 11], ["ruby", 4, 0.2, 3, 7, 1.2, 0, 12, 6], ["sparkle", 5, 0.25, 2, 3, 0.9, 0, 0, 5]],
	"crystals": [["ring", 1, 0.5, 0, 0, 0.5, 7, 0, 0], ["flash", 1, 0.5, 0, 0, 0.3, 4, 0, 0], ["crystal", 7, 0.5, 0.35, 0.3, 1.1, 0.2, 0, 0], ["emerald", 9, 0.26, 4.5, 7, 1.3, 0, 11, 9], ["sparkle", 8, 0.26, 3, 4, 1.1, 0, 0, 6]],
	# the small ones: a shot that lands, blades that meet
	"sparks": [["spark", 3, 0.14, 1.8, 2.4, 0.4, 0, 6, 0]],
	"leaf": [["leaf", 3, 0.2, 1.4, 2, 0.6, 0, 4, 6]],
	"flake": [["flake", 3, 0.2, 1.2, 1.8, 0.6, 0, 2, 4]],
	"star": [["star", 3, 0.18, 1.4, 2, 0.6, 0, 2, 6]],
	"bubble": [["bubble", 3, 0.18, 1, 1.6, 0.7, 0, -1, 0]],
	"ember": [["ember", 3, 0.16, 1.6, 2.6, 0.5, 0, 6, 6]],
	"slice": [["slice", 2, 0.22, 1.4, 2.4, 0.6, 0, 7, 7]],
	"confetti_s": [["confetti", 3, 0.16, 1.4, 2.4, 0.7, 0, 4, 8], ["confetti2", 2, 0.16, 1.4, 2.4, 0.7, 0, 4, 8]],
	"sprinkle": [["sprinkle", 4, 0.18, 1.6, 2.4, 0.6, 0, 6, 8]],
	"sandhit": [["sand", 3, 0.2, 1, 1.6, 0.6, 0.6, 0, 0]],
	"petal": [["petal", 4, 0.18, 1.4, 1.8, 0.8, 0, 2, 4]],
	"gear": [["gear", 2, 0.17, 1.6, 2.6, 0.6, 0, 7, 9], ["spark", 2, 0.12, 1.8, 2, 0.35, 0, 5, 0]],
	"bone": [["bone", 2, 0.2, 1.6, 2.6, 0.6, 0, 7, 9]],
	"wisp": [["wisp", 3, 0.18, 1, 1.8, 0.6, 0, 0, 0]],
	"zap": [["zap", 3, 0.24, 1.8, 1.8, 0.3, 0, 0, 12]],
	"coin": [["coin", 3, 0.17, 1.6, 2.8, 0.7, 0, 7, 9]],
	"emerald": [["emerald", 3, 0.18, 1.6, 2.8, 0.7, 0, 7, 8], ["sparkle", 2, 0.16, 1, 1.4, 0.5, 0, 0, 5]],
}

static var _meshes := {}


static func of(skin: String) -> Dictionary:
	return K.get(skin, K.classique)


## The small burst of a style.
static func hit_of(skin: String) -> Array:
	var h: String = of(skin).hit
	return BURSTS.get(h + "_s", BURSTS[h])


# ---------------------------------------------------------------- drawing

## Draws solids into a mesh, or into the glowing one, under a base transform.
class Pen:
	var b: Models.Builder
	var gl: Models.Builder
	var xf := Transform3D.IDENTITY

	func _init(b_: Models.Builder, gl_: Models.Builder, xf_ := Transform3D.IDENTITY) -> void:
		b = b_
		gl = gl_
		xf = xf_

	func put(m: PrimitiveMesh, x: Transform3D, col: Color, glow := false) -> void:
		(gl if glow else b).prim(m, xf * x, col)

	func ball(p: Vector3, r: float, col: Color, sc := Vector3.ONE, glow := false, rot := Vector3.ZERO) -> void:
		put(Models.ball(r, 9, 6), Transform3D(Basis.from_euler(rot) * Basis.from_scale(sc), p), col, glow)

	func box(p: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO, glow := false) -> void:
		put(Models.box(size.x, size.y, size.z), Models.at(p.x, p.y, p.z, rot), col, glow)

	func cyl(p: Vector3, rt: float, rb: float, h: float, col: Color, rot := Vector3.ZERO, glow := false, segs := 9) -> void:
		put(Models.cyl(rt, rb, h, segs), Models.at(p.x, p.y, p.z, rot), col, glow)

	func ring(p: Vector3, r: float, th: float, col: Color, rot := Vector3.ZERO, glow := false) -> void:
		var t := TorusMesh.new()
		t.inner_radius = r - th
		t.outer_radius = r + th
		t.rings = 14
		t.ring_segments = 6
		put(t, Models.at(p.x, p.y, p.z, rot), col, glow)

	## A cut gem: a flat table on top, a point below, straight edges.
	func gem(p: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO, glow := false, segs := 6) -> void:
		var bas := Basis.from_euler(rot)
		put(Models.cyl(r * 0.62, r, h * 0.35, segs), Transform3D(bas, p + bas * Vector3(0, h * 0.325, 0)), col.lightened(0.25), glow)
		put(Models.cyl(r, r * 0.08, h * 0.65, segs), Transform3D(bas, p + bas * Vector3(0, -h * 0.175, 0)), col, glow)

	## A crystal: a prism with a pointed end, along +y from p.
	func crystal(p: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO, glow := false) -> void:
		var bas := Basis.from_euler(rot)
		put(Models.cyl(r, r * 0.8, h * 0.65, 6), Transform3D(bas, p + bas * Vector3(0, h * 0.325, 0)), col, glow)
		put(Models.cyl(0.0, r, h * 0.35, 6), Transform3D(bas, p + bas * Vector3(0, h * 0.825, 0)), col.lightened(0.3), glow)

	## A thick star of n points facing +z.
	func star(p: Vector3, r: float, col: Color, glow := false, n := 5, inner := 0.48, th := 0.3) -> void:
		var B := gl if glow else b
		var x := xf * Transform3D(Basis.IDENTITY, p)
		var f := x * Vector3(0, 0, r * th)
		var k := x * Vector3(0, 0, -r * th)
		for i in n * 2:
			var a0 := i * PI / n + PI / 2
			var a1 := (i + 1) * PI / n + PI / 2
			var r0 := r if i % 2 == 0 else r * inner
			var r1 := r * inner if i % 2 == 0 else r
			var p0 := x * Vector3(cos(a0) * r0, sin(a0) * r0, 0)
			var p1 := x * Vector3(cos(a1) * r1, sin(a1) * r1, 0)
			var c := col if i % 2 else col.lightened(0.18)
			B.tri(f, p0, p1, c)
			B.tri(k, p1, p0, c.darkened(0.12))

	## A zigzag of lightning along z, from -l to l.
	func bolt(l: float, th: float, col: Color, glow := true) -> void:
		var pts := [Vector3(0, 0, -l), Vector3(0.3 * l, 0.22 * l, -0.3 * l), Vector3(-0.22 * l, -0.18 * l, 0.05 * l), Vector3(0.2 * l, 0.16 * l, 0.4 * l), Vector3(0, 0, l)]
		for i in pts.size() - 1:
			var d: Vector3 = pts[i + 1] - pts[i]
			put(Models.box(th * (1.3 - i * 0.22), th * 0.7, d.length() * 1.15), Transform3D(Basis.looking_at(d, Vector3.UP), (pts[i] + pts[i + 1]) / 2), col, glow)


static func eyes(p: Pen, z: float, y: float, dx: float, r: float, col: Color, glow := false) -> void:
	for s in [-1, 1]:
		p.ball(Vector3(s * dx, y, z), r, col, Vector3(1, 1.25, 0.6), glow)


## Draws the shape `k` in the colours of the look L.
static func shape(p: Pen, k: String, L: Dictionary) -> void:
	var X := Vector3(PI / 2, 0, 0)   # lays a cylinder along z
	var dark := Color.html("3a3350")
	var white := Color.html("fffaf0")
	match k:
		# powder and iron
		"iron":
			p.ball(Vector3.ZERO, 1.0, L.iron)
			p.ball(Vector3(-0.35, 0.45, 0.45), 0.42, L.iron.lightened(0.35))
		"lead":
			p.ball(Vector3.ZERO, 0.8, Color.html("ffe08a"), Vector3(1, 1, 1.9), true)
		"streak":
			p.ball(Vector3.ZERO, 0.5, Color.html("fff0b0"), Vector3(1, 1, 3.6), true)
		"grenade":
			p.ball(Vector3.ZERO, 1.0, L.iron)
			p.cyl(Vector3(0, 1.0, 0), 0.34, 0.34, 0.4, L.band)
			p.cyl(Vector3(0.1, 1.35, 0), 0.1, 0.1, 0.5, L.wood, Vector3(0, 0, -0.4))
			p.ball(Vector3(0.22, 1.65, 0), 0.26, L.glow, Vector3.ONE, true)
		"spark", "sparkle":
			p.star(Vector3.ZERO, 0.9, L.glow, true, 4, 0.3)
		"smoke":
			p.ball(Vector3.ZERO, 0.8, Color.html("cfd6da"))
		"steam":
			p.ball(Vector3.ZERO, 0.8, white)
		"flash":
			p.ball(Vector3.ZERO, 1.0, L.glow.lightened(0.35), Vector3.ONE, true)
		"ring":
			p.ring(Vector3.ZERO, 1.0, 0.13, L.glow, Vector3.ZERO, true)
		"plank":
			p.box(Vector3.ZERO, Vector3(0.5, 0.25, 1.7), L.deck)
		# forest
		"acorn":
			p.ball(Vector3(0, -0.15, 0), 0.85, Color.html("d08a3c"), Vector3(1, 1.15, 1))
			p.cyl(Vector3(0, -1.15, 0), 0.16, 0.02, 0.35, Color.html("8a5a28"))
			p.ball(Vector3(0, 0.42, 0), 0.98, Color.html("7a5228"), Vector3(1, 0.55, 1))
			p.cyl(Vector3(0, 1.1, 0), 0.12, 0.16, 0.5, Color.html("5a8a34"))
		"berry":
			p.ball(Vector3.ZERO, 0.9, Color.html("e83a5c"))
			p.star(Vector3(0, 0.6, 0.55), 0.5, L.band)
		"arrow":
			p.cyl(Vector3.ZERO, 0.1, 0.1, 2.0, L.wood, X, false, 6)
			p.cyl(Vector3(0, 0, 1.15), 0.0, 0.3, 0.6, L.blade, X, false, 5)
			for a in 3:
				p.box(Vector3(0, 0, -0.85), Vector3(0.08, 0.62, 0.5), L.band, Vector3(0, 0, a * PI / 3))
		"leaf":
			p.ball(Vector3.ZERO, 0.9, L.band, Vector3(0.55, 0.16, 1))
			p.box(Vector3(0, 0.12, 0), Vector3(0.1, 0.1, 1.7), L.band.darkened(0.25))
		"bee":
			p.ball(Vector3.ZERO, 0.8, Color.html("ffcc2c"), Vector3(0.8, 0.8, 1.15))
			p.cyl(Vector3(0, 0, 0.1), 0.68, 0.68, 0.28, dark, X)
			eyes(p, 0.75, 0.2, 0.28, 0.14, dark)
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.6, 0.65, -0.1), 0.45, white, Vector3(1, 0.25, 0.6), false, Vector3(0, 0, s * 0.5))
		"hive":
			for i in 4:
				p.ball(Vector3(0, -0.6 + i * 0.42, 0), [0.72, 0.95, 0.85, 0.55][i], Color.html("f4b83c") if i % 2 else Color.html("e09a28"), Vector3(1, 0.5, 1))
			p.ball(Vector3(0, -0.2, 0.85), 0.26, Color.html("6a4020"))
			p.cyl(Vector3(0, 1.05, 0), 0.1, 0.14, 0.4, L.wood)
		# ice
		"snowball":
			p.ball(Vector3.ZERO, 1.0, white)
			for i in 5:
				p.ball(Vector3(cos(i * 1.3) * 0.6, sin(i * 2.1) * 0.6, sin(i * 1.3) * 0.6), 0.46, Color.html("e4f4ff"))
		"shard":
			p.crystal(Vector3(0, 0, -1), 0.38, 2.2, L.blade, X)
			p.crystal(Vector3(0.2, 0.1, -0.9), 0.24, 1.3, white, X + Vector3(-0.3, 0.3, 0))
		"flake":
			for a in 3:
				p.box(Vector3.ZERO, Vector3(0.22, 2.0, 0.22), white, Vector3(0, 0, a * PI / 3))
			for a in 6:
				p.ball(Vector3(sin(a * PI / 3), cos(a * PI / 3), 0) * 0.95, 0.24, L.band)
			p.ball(Vector3.ZERO, 0.36, L.glow, Vector3.ONE, true)
		"snowman":
			p.ball(Vector3(0, -0.4, 0), 0.85, white)
			p.ball(Vector3(0, 0.6, 0), 0.6, white)
			p.cyl(Vector3(0, 0.6, 0.75), 0.0, 0.14, 0.55, Color.html("ff8a2c"), X)
			eyes(p, 0.52, 0.8, 0.22, 0.1, dark)
			p.ring(Vector3(0, 0.15, 0), 0.52, 0.14, Color.html("e8404a"))
			p.cyl(Vector3(0, 1.12, 0), 0.6, 0.6, 0.1, dark)
			p.cyl(Vector3(0, 1.4, 0), 0.38, 0.38, 0.5, dark)
		# magic
		"orb":
			p.ball(Vector3.ZERO, 0.75, L.glow, Vector3.ONE, true)
			p.ball(Vector3(-0.22, 0.28, 0.42), 0.3, white, Vector3.ONE, true)
			p.ring(Vector3.ZERO, 1.15, 0.1, L.emblem, Vector3(0.5, 0, 0.3), true)
			p.ring(Vector3.ZERO, 1.05, 0.08, L.trim, Vector3(-0.9, 0.4, 0.8), true)
		"star":
			p.star(Vector3.ZERO, 1.1, L.emblem, true)
		"moon":
			for i in 9:
				var a := lerpf(-1.9, 1.9, i / 8.0)
				p.ball(Vector3(-cos(a) * 0.75 + 0.2, sin(a) * 0.85, 0), 0.36 * (1.0 - absf(i - 4) / 5.2) + 0.05, L.emblem, Vector3.ONE, true)
			p.star(Vector3(0.4, 0.1, 0), 0.42, L.glow, true)
		"flask":
			p.ball(Vector3(0, -0.25, 0), 0.9, L.glow, Vector3.ONE, true)
			p.ball(Vector3(-0.4, 0.0, 0.62), 0.24, white, Vector3.ONE, true)
			p.cyl(Vector3(0, 0.8, 0), 0.28, 0.34, 0.75, Color.html("e8dcff"))
			p.ring(Vector3(0, 0.62, 0), 0.34, 0.1, L.emblem)
			p.cyl(Vector3(0, 1.3, 0), 0.32, 0.26, 0.35, Color.html("c88a50"))
			p.star(Vector3(0, -0.25, 0.85), 0.4, L.emblem, true)
		# the deep
		"pearl":
			p.ball(Vector3(0, 0.05, 0.1), 0.72, white)
			for s in [-1, 1]:
				for i in 5:
					var a := (i - 2) * 0.42
					p.ball(Vector3(sin(a) * 0.55, s * 0.5, cos(a) * 0.45), 0.55, L.band.lightened(0.12 * (i % 2)), Vector3(0.6, 0.32, 1), false, Vector3(-s * 0.5, a, 0))
		"bubble":
			p.ball(Vector3.ZERO, 0.85, Color.html("8cf0f4"))
			p.ball(Vector3(-0.35, 0.4, 0.5), 0.26, white, Vector3.ONE, true)
		"shell":
			for i in 5:
				p.cyl(Vector3((i - 2) * 0.3, 0.1 - absf(i - 2) * 0.12, 0), 0.26, 0.08, 1.7, L.band.lightened(0.18 * (i % 2)), Vector3(0, 0, -(i - 2) * 0.3))
		"fish":
			p.ball(Vector3.ZERO, 0.8, L.trim, Vector3(0.6, 0.85, 1.25))
			p.cyl(Vector3(0, 0, 0.15), 0.6, 0.6, 0.25, white, X)
			for s in [-1, 1]:
				p.ball(Vector3(0, s * 0.35, -1.25), 0.42, L.trim.lightened(0.2), Vector3(0.3, 1, 0.8), false, Vector3(s * 0.7, 0, 0))
				p.ball(Vector3(s * 0.42, 0.25, 0.6), 0.2, white)
				p.ball(Vector3(s * 0.52, 0.27, 0.7), 0.11, dark)
		"octopus":
			var pu := Color.html("b45ce0")
			p.ball(Vector3(0, 0.3, 0), 0.85, pu, Vector3(1, 1.1, 1))
			for a in 8:
				var d := Vector3(cos(a * PI / 4), 0, sin(a * PI / 4))
				p.ball(d * 0.7 + Vector3(0, -0.5, 0), 0.32, pu, Vector3(1, 0.8, 1))
				p.ball(d * 1.05 + Vector3(0, -0.7, 0), 0.22, pu.lightened(0.25))
			eyes(p, 0.78, 0.4, 0.32, 0.24, white)
			eyes(p, 0.94, 0.38, 0.32, 0.12, dark)
		# lava
		"meteor":
			p.ball(Vector3(0, 0, 0.2), 0.85, L.hull)
			for i in 6:
				p.ball(Vector3(cos(i * 1.05) * 0.62, sin(i * 1.05) * 0.62, 0.55), 0.28, L.band, Vector3.ONE, true)
			for i in 5:
				p.cyl(Vector3(cos(i * 1.26) * 0.38, sin(i * 1.26) * 0.38, -0.95), 0.0, 0.42, 1.3, L.glow if i % 2 else L.band, Vector3(-PI / 2, 0, 0), true)
			p.cyl(Vector3(0, 0, -1.2), 0.0, 0.4, 1.7, Color.html("ffe45a"), Vector3(-PI / 2, 0, 0), true)
		"ember":
			p.ball(Vector3.ZERO, 0.75, L.glow, Vector3.ONE, true)
			p.ball(Vector3(0, 0, 0.3), 0.48, Color.html("ffe45a"), Vector3.ONE, true)
		"flame":
			p.ball(Vector3(0, -0.3, 0), 0.7, L.band if L.k == "volcan" else Color.html("ff7a24"), Vector3.ONE, true)
			p.cyl(Vector3(0, 0.55, 0), 0.0, 0.62, 1.2, L.band if L.k == "volcan" else Color.html("ff7a24"), Vector3.ZERO, true)
			p.ball(Vector3(0, -0.3, 0.3), 0.48, Color.html("ffd84a"), Vector3(1, 1.3, 1), true)
		"lavabomb":
			# a little volcano, about to blow
			p.cyl(Vector3(0, -0.2, 0), 0.42, 1.0, 1.3, L.hull)
			p.ring(Vector3(0, 0.42, 0), 0.4, 0.14, L.band, Vector3.ZERO, true)
			p.ball(Vector3(0, 0.55, 0), 0.38, L.glow, Vector3.ONE, true)
			for i in 4:
				var a := i * PI / 2 + 0.4
				p.ball(Vector3(cos(a) * 0.68, 0.0, sin(a) * 0.68), 0.2, L.glow, Vector3(1, 2.6, 1), true, Vector3(sin(a) * 0.45, 0, -cos(a) * -0.45))
			for i in 3:
				p.ball(Vector3((i - 1) * 0.35, 1.05 + (i % 2) * 0.3, 0), 0.17, Color.html("ffd84a"), Vector3.ONE, true)
		# the feast
		"melon":
			p.ball(Vector3.ZERO, 1.0, Color.html("4cb848"), Vector3(1, 1, 1.12))
			for i in 6:
				p.ring(Vector3.ZERO, 0.98, 0.07, Color.html("246c34"), Vector3(PI / 2, i * PI / 6, 0))
			p.cyl(Vector3(0, 1.05, 0), 0.08, 0.1, 0.35, Color.html("8a6a34"))
		"slice":
			p.cyl(Vector3.ZERO, 1.0, 1.0, 0.32, Color.html("4cb848"), Vector3(PI / 2, 0, 0), false, 12)
			p.cyl(Vector3(0, 0.0, 0), 0.82, 0.82, 0.42, Color.html("ff4a5c"), Vector3(PI / 2, 0, 0), false, 12)
			for i in 5:
				p.ball(Vector3(cos(i * 1.26) * 0.45, sin(i * 1.26) * 0.45, 0.2), 0.11, dark)
		"tomato":
			p.ball(Vector3.ZERO, 0.95, Color.html("f0382c"), Vector3(1.08, 0.9, 1.08))
			p.star(Vector3(0, 0.55, 0.62), 0.45, Color.html("4cb848"))
			p.cyl(Vector3(0, 0.95, 0), 0.08, 0.1, 0.3, Color.html("4c9838"))
		"sausage":
			p.cyl(Vector3.ZERO, 0.48, 0.48, 1.7, Color.html("d8603c"), X)
			for s in [-1, 1]:
				p.ball(Vector3(0, 0, s * 0.85), 0.48, Color.html("d8603c"))
				p.ball(Vector3(0, 0, s * 1.32), 0.15, Color.html("f0a070"))
			for i in 4:
				p.ball(Vector3([-0.15, 0.15][i % 2], 0.46, -0.6 + i * 0.4), 0.15, Color.html("ffd23c"), Vector3(1.2, 0.6, 1.5))
		"cake":
			p.cyl(Vector3(0, -0.4, 0), 1.0, 1.0, 0.75, Color.html("f4c480"))
			p.cyl(Vector3(0, 0.05, 0), 1.04, 1.04, 0.25, Color.html("ff8cb0"))
			p.cyl(Vector3(0, 0.45, 0), 0.65, 0.65, 0.6, white)
			for i in 6:
				p.ball(Vector3(cos(i * PI / 3) * 0.85, 0.25, sin(i * PI / 3) * 0.85), 0.17, white)
			p.cyl(Vector3(0, 0.98, 0), 0.1, 0.1, 0.55, Color.html("4cc0e8"))
			p.ball(Vector3(0, 1.4, 0), 0.2, L.glow, Vector3(1, 1.4, 1), true)
		"splat":
			for i in 8:
				var a := i * PI / 4
				p.ball(Vector3(cos(a) * 0.7, 0, sin(a) * 0.7), 0.3 + 0.12 * (i % 2), Color.html("ff4a5c"), Vector3(1, 0.4, 1))
			p.ball(Vector3.ZERO, 0.8, Color.html("ff6a74"), Vector3(1, 0.4, 1))
		# the circus
		"beachball":
			p.ball(Vector3.ZERO, 0.97, white)
			for i in 6:
				var a := i * PI / 3
				if i % 2:
					p.ball(Vector3(cos(a) * 0.2, 0, sin(a) * 0.2), 0.88, [L.hull, L.trim, L.band][i / 2], Vector3(0.62, 1.06, 0.92), false, Vector3(0, -a + PI / 2, 0))
			for s in [-1, 1]:
				p.ball(Vector3(0, s * 0.92, 0), 0.24, L.band, Vector3(1, 0.6, 1))
		"jball":
			p.ball(Vector3.ZERO, 0.9, L.trim)
			p.star(Vector3(0, 0, 0.72), 0.5, L.band)
			p.ring(Vector3.ZERO, 0.88, 0.12, white)
		"hoop":
			p.ring(Vector3.ZERO, 0.85, 0.2, L.hull, X)
			for i in 6:
				var a := i * PI / 3
				p.cyl(Vector3(cos(a) * 0.85, sin(a) * 0.85, 0), 0.0, 0.26, 0.6, L.glow if i % 2 else L.band, Vector3(0, 0, a - PI / 2), true)
		"pie":
			p.cyl(Vector3(0, -0.35, 0), 1.05, 0.75, 0.5, Color.html("e8b060"))
			p.ball(Vector3(0, 0.05, 0), 0.92, white, Vector3(1, 0.55, 1))
			p.ball(Vector3(0, 0.45, 0), 0.5, white, Vector3(1, 0.7, 1))
			p.ball(Vector3(0, 0.85, 0), 0.24, L.hull)
		"confetti":
			p.box(Vector3.ZERO, Vector3(1.2, 0.2, 0.8), L.band)
		"confetti2":
			p.box(Vector3.ZERO, Vector3(1.2, 0.2, 0.8), L.trim)
		# the north
		"rune":
			for i in 5:
				p.ball(Vector3(cos(i * 1.26) * 0.25, sin(i * 2.3) * 0.25, sin(i * 1.26) * 0.25), 0.82, Color.html("8c98a8").lightened(0.05 * i), Vector3(1, 0.9, 1))
			for s in [-1, 1]:
				p.box(Vector3(-0.15, 0, s * 1.0), Vector3(0.14, 1.0, 0.16), Color.html("6cd8ff"), Vector3.ZERO, true)
				p.box(Vector3(0.12, 0.25, s * 1.0), Vector3(0.14, 0.6, 0.16), Color.html("6cd8ff"), Vector3(0, 0, 0.8), true)
		"axe":
			p.cyl(Vector3(0, -0.1, 0), 0.12, 0.14, 2.0, L.wood)
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.42, 0.6, 0), 0.52, L.blade, Vector3(0.75, 1.1, 0.24))
			p.cyl(Vector3(0, 0.6, 0), 0.22, 0.22, 0.6, L.trim)
		"spear":
			p.cyl(Vector3.ZERO, 0.08, 0.08, 2.4, L.wood, X, false, 6)
			p.cyl(Vector3(0, 0, 1.4), 0.0, 0.26, 0.7, L.blade, X, false, 5)
			p.ring(Vector3(0, 0, 1.02), 0.14, 0.07, L.trim, X)
			p.box(Vector3(0, -0.2, 0.85), Vector3(0.06, 0.4, 0.3), L.flag)
		"barrel":
			p.cyl(Vector3(0, 0.42, 0), 0.62, 0.86, 0.85, L.hull)
			p.cyl(Vector3(0, -0.42, 0), 0.86, 0.62, 0.85, L.hull)
			for y in [-0.45, 0.45]:
				p.ring(Vector3(0, y, 0), 0.78, 0.09, L.iron)
			p.ball(Vector3(0, 0.88, 0), 0.55, white, Vector3(1, 0.5, 1))
			p.ball(Vector3(0.35, 1.0, 0.2), 0.26, white)
		"foam":
			p.ball(Vector3.ZERO, 0.8, white)
		# sweets
		"gumball":
			p.ball(Vector3.ZERO, 0.92, L.blade)
			for i in 3:
				p.ring(Vector3.ZERO, 0.9, 0.12, white, Vector3(0.5, 0, i * PI / 3))
			for s in [-1, 1]:
				p.cyl(Vector3(s * 1.2, 0, 0), 0.5, 0.05, 0.6, L.trim, Vector3(0, 0, -s * PI / 2))
		"bean":
			p.ball(Vector3(0, 0, 0.35), 0.62, L.trim)
			p.ball(Vector3(0, 0.12, -0.35), 0.62, L.trim)
			p.ball(Vector3(-0.2, 0.42, 0.35), 0.2, white)
		"donut":
			p.ring(Vector3.ZERO, 0.75, 0.4, Color.html("e8a858"), X)
			p.ring(Vector3(0, 0, 0.14), 0.75, 0.36, L.hull, X)
			for i in 7:
				p.ball(Vector3(cos(i * 0.9) * 0.75, sin(i * 0.9) * 0.75, 0.48), 0.12, [L.trim, L.glow, white][i % 3])
		"lolly":
			p.cyl(Vector3.ZERO, 1.0, 1.0, 0.35, L.blade, X, false, 14)
			p.ring(Vector3(0, 0, 0.16), 0.72, 0.1, white, X)
			p.ring(Vector3(0, 0, 0.16), 0.36, 0.1, white, X)
		"cupcake":
			p.cyl(Vector3(0, -0.5, 0), 0.8, 0.55, 0.85, L.trim)
			p.ball(Vector3(0, 0.05, 0), 0.88, L.hull, Vector3(1, 0.5, 1))
			p.ball(Vector3(0, 0.42, 0), 0.62, L.sail2, Vector3(1, 0.55, 1))
			p.ball(Vector3(0, 0.75, 0), 0.36, white, Vector3(1, 0.7, 1))
			p.ball(Vector3(0, 1.08, 0), 0.24, Color.html("e8304a"))
		"sprinkle":
			p.cyl(Vector3.ZERO, 0.26, 0.26, 1.4, L.trim, X)
		# the pyramids
		"sun":
			p.cyl(Vector3.ZERO, 0.68, 0.68, 0.36, L.emblem, X, true, 14)
			p.cyl(Vector3.ZERO, 0.42, 0.42, 0.5, L.trim, X)
			for a in 8:
				p.cyl(Vector3(sin(a * PI / 4), cos(a * PI / 4), 0) * 0.98, 0.0, 0.24, 0.55, L.glow, Vector3(0, 0, -a * PI / 4), true)
		"scarab":
			p.ball(Vector3(0, 0, -0.1), 0.85, L.trim, Vector3(0.95, 0.6, 1.1))
			p.ball(Vector3(0, 0.05, 0.85), 0.42, L.blade)
			p.box(Vector3(0, 0.48, -0.2), Vector3(0.12, 0.12, 1.3), L.blade)
			for s in [-1, 1]:
				for i in 3:
					p.box(Vector3(s * 0.95, -0.15, -0.55 + i * 0.5), Vector3(0.55, 0.12, 0.14), L.blade, Vector3(0, s * (i - 1) * -0.4, 0))
		"ray":
			p.cyl(Vector3.ZERO, 0.05, 0.36, 2.4, L.glow, X, true)
			for i in 3:
				p.ring(Vector3(0, 0, -0.7 + i * 0.55), 0.55 - i * 0.12, 0.09, L.emblem, X, true)
		"ankh":
			p.ring(Vector3(0, 0.55, 0), 0.4, 0.14, L.blade, X)
			p.cyl(Vector3(0, -0.4, 0), 0.14, 0.18, 1.2, L.blade)
			p.cyl(Vector3(0, 0.05, 0), 0.14, 0.14, 1.1, L.blade, Vector3(0, 0, PI / 2))
		"urn":
			p.cyl(Vector3(0, -0.3, 0), 0.85, 0.5, 1.2, L.sail)
			p.ring(Vector3(0, -0.1, 0), 0.76, 0.1, L.band)
			p.ring(Vector3(0, -0.45, 0), 0.68, 0.09, L.trim)
			p.ball(Vector3(0, 0.5, 0), 0.65, L.blade)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.36, 1.1, 0), 0.0, 0.18, 0.6, L.blade)
				p.box(Vector3(s * 0.62, 0.3, 0), Vector3(0.16, 0.9, 0.5), L.band)
			eyes(p, 0.6, 0.6, 0.25, 0.1, dark)
		"sand":
			p.ball(Vector3.ZERO, 0.8, L.trail)
		# the rising sun
		"lantern":
			p.ball(Vector3.ZERO, 0.9, L.hull.lightened(0.12), Vector3(1, 0.95, 1), true)
			for i in 3:
				p.ring(Vector3(0, (i - 1) * 0.42, 0), [0.8, 0.92, 0.8][i], 0.06, L.trim)
			for s in [-1, 1]:
				p.cyl(Vector3(0, s * 0.9, 0), 0.4, 0.4, 0.2, L.band)
			p.cyl(Vector3(0, -1.3, 0), 0.06, 0.16, 0.6, L.trim)
		"shuriken":
			p.star(Vector3.ZERO, 1.15, L.blade, false, 4, 0.32, 0.18)
			p.ring(Vector3.ZERO, 0.26, 0.1, L.hull, X)
		"rocket":
			p.cyl(Vector3.ZERO, 0.42, 0.42, 1.5, L.hull, X)
			p.cyl(Vector3(0, 0, 1.1), 0.0, 0.58, 0.8, L.trim, X)
			p.ring(Vector3(0, 0, 0.3), 0.42, 0.09, L.trim, X)
			p.ring(Vector3(0, 0, -0.4), 0.42, 0.09, L.trim, X)
			p.cyl(Vector3(0.36, -0.3, -0.9), 0.07, 0.07, 2.0, L.deck, X)
			p.ball(Vector3(0, 0, -0.95), 0.36, L.glow, Vector3(1, 1, 1.5), true)
		"petal":
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.25, 0, 0), 0.75, L.sail2, Vector3(0.6, 0.16, 1), false, Vector3(0, s * 0.35, 0))
		"fwred":
			p.ball(Vector3.ZERO, 0.8, Color.html("ff4a6c"), Vector3.ONE, true)
		"fwgold":
			p.ball(Vector3.ZERO, 0.8, Color.html("ffe04a"), Vector3.ONE, true)
		# steam and brass
		"gear":
			p.cyl(Vector3.ZERO, 0.78, 0.78, 0.4, L.band, X, false, 14)
			for a in 8:
				p.box(Vector3(cos(a * PI / 4), sin(a * PI / 4), 0) * 0.88, Vector3(0.42, 0.32, 0.4), L.band, Vector3(0, 0, a * PI / 4))
			p.cyl(Vector3.ZERO, 0.42, 0.42, 0.5, L.hull, X)
			p.cyl(Vector3.ZERO, 0.18, 0.18, 0.6, L.glow, X, true)
		"rivet":
			p.cyl(Vector3(0, 0, 0.1), 0.3, 0.3, 1.5, L.iron, X)
			p.ball(Vector3(0, 0, 0.85), 0.6, L.band, Vector3(1, 1, 0.7))
		"zap", "bolt":
			p.bolt(1.1, 0.34 if k == "zap" else 0.44, L.glow)
		"coil":
			for i in 4:
				p.ring(Vector3(0, -0.7 + i * 0.4, 0), 0.5 - i * 0.07, 0.12, L.band)
			p.ball(Vector3(0, 0.95, 0), 0.42, L.glow, Vector3.ONE, true)
		"clockbomb":
			p.ball(Vector3.ZERO, 0.92, L.hull)
			p.cyl(Vector3(0, 0, 0.72), 0.62, 0.62, 0.3, white, X, false, 14)
			p.ring(Vector3(0, 0, 0.86), 0.62, 0.1, L.band, X)
			p.box(Vector3(0, 0.18, 0.92), Vector3(0.1, 0.42, 0.08), dark)
			p.box(Vector3(0.14, 0, 0.92), Vector3(0.34, 0.1, 0.08), dark)
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.5, 0.95, 0), 0.32, L.band, Vector3(1, 0.7, 1))
			p.cyl(Vector3(0, 1.1, 0), 0.08, 0.08, 0.4, L.iron)
		# bones
		"skull":
			p.ball(Vector3(0, 0.15, 0), 0.85, L.band)
			p.box(Vector3(0, -0.6, 0.25), Vector3(0.85, 0.5, 0.8), L.band)
			eyes(p, 0.66, 0.12, 0.32, 0.26, L.flag)
			eyes(p, 0.8, 0.12, 0.32, 0.12, L.glow, true)
			p.ball(Vector3(0, -0.22, 0.82), 0.11, L.flag)
			for i in 3:
				p.box(Vector3((i - 1) * 0.24, -0.68, 0.66), Vector3(0.06, 0.3, 0.06), L.flag)
		"bone":
			p.cyl(Vector3.ZERO, 0.22, 0.22, 1.6, L.band, X)
			for s in [-1, 1]:
				for d in [-1, 1]:
					p.ball(Vector3(d * 0.24, 0, s * 0.88), 0.33, L.band)
		"tooth":
			p.ball(Vector3(0, 0, 0.25), 0.6, L.band)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.28, 0, -0.45), 0.02, 0.28, 0.9, L.band, Vector3(-PI / 2, 0, 0))
		"skullbomb":
			shape(p, "skull", L)
			p.cyl(Vector3(0, 1.1, 0), 0.24, 0.3, 0.45, white)
			p.ball(Vector3(0, 1.52, 0), 0.26, L.glow, Vector3(1, 1.5, 1), true)
			for s in [-1, 1]:
				p.cyl(Vector3(0, -0.75, -0.4), 0.12, 0.12, 2.2, L.band.darkened(0.1), Vector3(0, 0, s * 1.1))
		# ghosts
		"ghost":
			p.ball(Vector3(0, 0.2, 0.25), 0.8, L.band, Vector3.ONE, true)
			for i in 4:
				p.ball(Vector3(sin(i * 1.7) * 0.16, 0.02 - i * 0.08, -0.3 - i * 0.42), 0.68 - i * 0.15, L.sail2, Vector3.ONE, true)
			eyes(p, 0.92, 0.32, 0.3, 0.17, dark, true)
			p.ball(Vector3(0, -0.05, 0.98), 0.16, dark, Vector3(1, 1.3, 0.6), true)
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.78, 0.0, 0.45), 0.24, L.band, Vector3.ONE, true)
		"wisp":
			p.ball(Vector3(0, 0, 0.2), 0.62, L.glow, Vector3.ONE, true)
			p.cyl(Vector3(0, 0, -0.6), 0.0, 0.55, 1.2, L.glow, Vector3(-PI / 2, 0, 0), true)
			p.ball(Vector3(0, 0, 0.42), 0.36, white, Vector3.ONE, true)
		"cage":
			p.ball(Vector3.ZERO, 0.55, L.glow, Vector3.ONE, true)
			for i in 4:
				p.ring(Vector3.ZERO, 0.8, 0.08, L.iron, Vector3(PI / 2, i * PI / 4, 0))
		"pumpkin":
			var o := Color.html("ff8c28")
			for i in 6:
				p.ball(Vector3(cos(i * PI / 3) * 0.35, 0, sin(i * PI / 3) * 0.35), 0.72, o.lightened(0.07 * (i % 2)), Vector3(1, 1.05, 1))
			p.cyl(Vector3(0, 0.95, 0), 0.12, 0.2, 0.5, Color.html("4c9c50"), Vector3(0, 0, 0.25))
			eyes(p, 0.98, 0.22, 0.32, 0.17, L.glow, true)
			for i in 4:
				p.box(Vector3(-0.36 + i * 0.24, -0.26 + absf(i - 1.5) * 0.08, 1.0), Vector3(0.2, 0.17, 0.16), L.glow, Vector3(0, 0, 0.6), true)
		# the storm
		"cloud":
			for c in [[0, 0.15, 0.0, 0.75], [-0.7, -0.1, 0.0, 0.52], [0.7, -0.1, 0.0, 0.55], [0.3, 0.1, 0.45, 0.5], [-0.35, 0.05, -0.4, 0.5]]:
				p.ball(Vector3(c[0], c[1], c[2]), c[3], Color.html("c8d4f4"))
			for s in [-1, 1]:
				var q := Pen.new(p.b, p.gl, p.xf * Models.at(s * 0.35, -0.85, 0, Vector3(PI / 2, 0, 0), Vector3.ONE * 0.5))
				q.bolt(1.0, 0.4, L.glow)
		"stormjar":
			p.cyl(Vector3(0, -0.15, 0), 0.78, 0.78, 1.4, Color.html("a8c4f8"))
			p.cyl(Vector3(0, 0.75, 0), 0.6, 0.78, 0.35, Color.html("a8c4f8"))
			p.cyl(Vector3(0, 1.05, 0), 0.66, 0.66, 0.3, L.hull)
			for i in 3:
				var q := Pen.new(p.b, p.gl, p.xf * Transform3D(Basis(Vector3.UP, i * TAU / 3) * Basis.from_euler(Vector3(PI / 2, 0, 0)) * Basis.from_scale(Vector3.ONE * 0.6), Vector3(sin(i * TAU / 3), 0, cos(i * TAU / 3)) * 0.8 + Vector3(0, -0.15, 0)))
				q.bolt(1.0, 0.36, L.glow)
		"skybolt":
			var q := Pen.new(p.b, p.gl, p.xf * Models.at(0, 6.5, 0, Vector3(PI / 2, 0, 0)))
			q.bolt(6.5, 0.55, L.glow)
			q.bolt(6.6, 0.25, white)
		# space
		"planet":
			p.ball(Vector3.ZERO, 0.85, L.trim)
			p.ring(Vector3.ZERO, 0.8, 0.1, L.trim.lightened(0.35))
			p.ball(Vector3(0.3, 0.4, 0.55), 0.26, L.trim.darkened(0.2))
			p.ring(Vector3.ZERO, 1.4, 0.15, L.emblem, Vector3(0.45, 0, 0.25), true)
		"laser":
			p.cyl(Vector3.ZERO, 0.24, 0.24, 2.2, L.glow, X, true)
			p.cyl(Vector3.ZERO, 0.12, 0.12, 2.5, white, X, true)
		"comet":
			p.ball(Vector3(0, 0, 0.4), 0.72, L.emblem, Vector3.ONE, true)
			for i in 3:
				p.cyl(Vector3((i - 1) * 0.32, 0, -0.9), 0.0, 0.34, 2.0 - absf(i - 1) * 0.7, [L.trim, L.glow, L.trail][i], Vector3(-PI / 2, 0, 0), true)
		"blackhole":
			p.ball(Vector3.ZERO, 0.72, Color.html("1c1440"))
			p.ring(Vector3.ZERO, 1.0, 0.18, L.trim, Vector3(0.35, 0, 0.2), true)
			p.ring(Vector3.ZERO, 1.35, 0.1, L.glow, Vector3(0.35, 0, 0.2), true)
			for i in 4:
				p.star(Vector3(cos(i * 1.6) * 1.2, 0.4 * sin(i * 2.0), sin(i * 1.6) * 1.2), 0.2, L.emblem, true)
		"void":
			p.ball(Vector3.ZERO, 1.0, Color.html("1c1440"))
		# riches
		"nugget":
			for i in 6:
				p.ball(Vector3(cos(i * 1.05) * 0.4, sin(i * 2.2) * 0.35, sin(i * 1.05) * 0.4), 0.66, L.hull.lightened(0.09 * (i % 3)))
			p.star(Vector3(0.3, 0.55, 0.85), 0.42, white, true, 4, 0.25)
		"coin":
			p.cyl(Vector3.ZERO, 0.95, 0.95, 0.3, L.hull if L.k == "or" else Color.html("ffc22e"), X, false, 14)
			p.ring(Vector3.ZERO, 0.85, 0.13, Color.html("ffe88a"), X)
			p.star(Vector3(0, 0, 0.1), 0.5, Color.html("fff2b0"))
		"ingot":
			for i in 3:
				p.box(Vector3(0, -0.25 + i * 0.24, 0), Vector3(1.1 - i * 0.18, 0.26, 2.0 - i * 0.2), L.hull.lightened(0.14 * i))
		"chest":
			p.box(Vector3(0, -0.3, 0), Vector3(1.7, 0.9, 1.2), Color.html("b0642e"))
			p.cyl(Vector3(0, 0.15, 0), 0.6, 0.6, 1.7, Color.html("c87838"), Vector3(0, 0, PI / 2))
			for x in [-0.6, 0.6]:
				p.box(Vector3(x, -0.3, 0), Vector3(0.22, 0.98, 1.28), L.hull)
				p.ring(Vector3(x, 0.15, 0), 0.58, 0.1, L.hull, Vector3(0, 0, PI / 2))
			p.box(Vector3(0, 0.05, 0.64), Vector3(0.36, 0.42, 0.2), L.glow)
		"crown":
			p.cyl(Vector3(0, -0.25, 0), 0.8, 0.72, 0.5, L.hull)
			for i in 6:
				var a := i * PI / 3
				p.cyl(Vector3(cos(a) * 0.72, 0.35, sin(a) * 0.72), 0.02, 0.24, 0.75, L.hull)
				p.ball(Vector3(cos(a) * 0.74, 0.78, sin(a) * 0.74), 0.15, L.trim)
			p.ball(Vector3(0, -0.2, 0.78), 0.2, L.trim)
		"ruby":
			p.gem(Vector3.ZERO, 0.85, 1.4, L.trim)
		# emerald
		"emerald":
			p.gem(Vector3(0, 0.1, 0), 0.95, 1.7, L.hull.lightened(0.12), Vector3.ZERO, false, 8)
			p.gem(Vector3(0, 0.16, 0), 0.62, 1.72, L.glow, Vector3(0, 0.4, 0), true, 8)
		"crystal":
			p.crystal(Vector3(0, 0, -1), 0.36, 2.3, L.hull.lightened(0.15), X)
			p.crystal(Vector3(0.28, 0, -0.95), 0.24, 1.3, L.blade, X + Vector3(0, 0.25, 0))
			p.crystal(Vector3(-0.26, 0.12, -0.95), 0.2, 1.1, L.glow, X + Vector3(-0.1, -0.25, 0), true)
		"geode":
			p.ball(Vector3(0, -0.15, 0), 0.95, Color.html("9cb0b8"), Vector3(1, 0.85, 1))
			for i in 7:
				var a := i * TAU / 6
				var d := Vector3(cos(a), 0, sin(a)) if i < 6 else Vector3.ZERO
				p.crystal(d * 0.42 + Vector3(0, 0.3, 0), 0.24, 1.0 if i < 6 else 1.4, L.hull if i % 2 else L.glow, Vector3(d.z * 0.5, 0, -d.x * 0.5), i % 2 == 0)
		_:
			p.ball(Vector3.ZERO, 1.0, L.iron)


## A mesh of the solid parts and, as a second surface, the glowing ones.
static func fuse(b: Models.Builder, gl: Models.Builder, m: Material = null) -> ArrayMesh:
	var out: ArrayMesh = b.commit() if b.n > 0 else ArrayMesh.new()
	if b.n > 0:
		out.surface_set_material(0, m if m else Models.mat())
	if gl.n > 0:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, gl.commit().surface_get_arrays(0))
		out.surface_set_material(out.get_surface_count() - 1, Models.glow_mat())
	return out


static func mesh(k: String, skin: String) -> ArrayMesh:
	var L := Looks.of(skin)
	var key: String = k + "/" + L.k
	if not _meshes.has(key):
		var b := Models.Builder.new()
		var gl := Models.Builder.new()
		shape(Pen.new(b, gl), k, L)
		_meshes[key] = fuse(b, gl, Skins.shiny(L))
	return _meshes[key]


## One shape ready to fly, `size` its radius.
static func node(k: String, skin: String, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(k, skin)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * size
	return mi


## A ball, shot or grenade of a style (what = ball, pistolet, fusil or grenade).
static func projectile(skin: String, what: String) -> MeshInstance3D:
	var a: Array = of(skin)[what]
	var mi := node(a[0], skin, a[1])
	mi.set_meta("motion", a[2])
	mi.set_meta("trail", a[3])
	mi.set_meta("tr", 0.0)
	return mi


## Turns a projectile on its way (`dir`: where it goes; `t`: seconds since it left).
static func turn(n: Node3D, dir: Vector3, t: float) -> void:
	var sc := n.scale
	var yaw := atan2(dir.x, dir.z)
	match n.get_meta("motion", "tumble"):
		"face":
			n.rotation = Vector3(-atan2(dir.y, Vector2(dir.x, dir.z).length()), yaw, 0)
		"spin":
			n.rotation = Vector3(0.25, t * 14.0, 0)
		"wobble":
			n.rotation = Vector3(sin(t * 9.0) * 0.3, yaw, cos(t * 7.0) * 0.3)
		_:
			n.rotation = Vector3(t * 11.0, yaw, 0)
	n.scale = sc


# ---------------------------------------------------------------- in the men's hands

## The weapon carried on along the right arm (it hangs from the shoulder: down is forward once
## the arm is raised). Returns the arm's own mesh for this style.
static func weapon(p: Pen, kind: String, L: Dictionary) -> void:
	var A := of(L.k)
	match kind:
		"sabre":
			blade(p, A.blade, L, 1.0)
		"capitaine":
			blade(p, A.blade, L, 1.2)
		"grenade":
			held(p, A.grenade[0], L, Vector3(0, -0.5, 0.03), 0.17)
		_:
			var w: Array = A.arms[kind]
			_gun(p, w[0], w[1], L)


static func held(p: Pen, k: String, L: Dictionary, at: Vector3, size: float, rot := Vector3.ZERO) -> void:
	shape(Pen.new(p.b, p.gl, p.xf * Models.at(at.x, at.y, at.z, rot, Vector3.ONE * size)), k, L)


static func _gun(p: Pen, form: String, top: String, L: Dictionary) -> void:
	var down := Vector3(PI / 2, 0, 0)   # shapes point +z: turned to point along the arm
	match form:
		"pistol":
			p.box(Vector3(0, -0.36, -0.03), Vector3(0.08, 0.1, 0.16), L.musket)
			p.cyl(Vector3(0, -0.52, 0.03), 0.055, 0.05, 0.28, L.pistol)
			p.cyl(Vector3(0, -0.67, 0.03), 0.05, 0.08, 0.06, L.band)
			if top != "":
				held(p, top, L, Vector3(0, -0.5, 0.12), 0.09)
		"musket":
			p.box(Vector3(0, -0.18, 0.02), Vector3(0.09, 0.24, 0.12), L.musket)
			p.cyl(Vector3(0, -0.55, 0.03), 0.055, 0.055, 0.6, L.musket)
			p.cyl(Vector3(0, -0.95, 0.03), 0.04, 0.04, 0.4, L.pistol)
			p.cyl(Vector3(0, -1.16, 0.03), 0.045, 0.085, 0.08, L.band)
		"tube":
			p.cyl(Vector3(0, -0.55, 0.05), 0.09, 0.12, 0.8, L.hull)
			for y in [-0.3, -0.62, -0.94]:
				p.ring(Vector3(0, y, 0.05), 0.11, 0.035, L.band)
			held(p, top, L, Vector3(0, -1.0, 0.05), 0.12, down)
		"wand":
			p.cyl(Vector3(0, -0.52, 0), 0.035, 0.045, 0.4, L.wood)
			held(p, top, L, Vector3(0, -0.82, 0), 0.14)
		"staff":
			p.cyl(Vector3(0, -0.5, 0.02), 0.04, 0.045, 1.0, L.wood)
			p.ring(Vector3(0, -0.94, 0.02), 0.06, 0.03, L.band)
			held(p, top, L, Vector3(0, -1.16, 0.02), 0.2)
		"hand":
			held(p, top, L, Vector3(0, -0.52, 0.02), 0.42 if top == "spear" else 0.2, down if top == "spear" else Vector3(PI, 0, 0))
		"sling":
			p.cyl(Vector3(0, -0.45, 0), 0.04, 0.045, 0.24, L.wood)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.08, -0.64, 0), 0.035, 0.035, 0.24, L.wood, Vector3(0, 0, s * 0.6))
			held(p, top, L, Vector3(0, -0.68, 0), 0.07)
		"fork":
			p.cyl(Vector3(0, -0.5, 0.02), 0.04, 0.05, 0.9, L.iron)
			p.box(Vector3(0, -0.96, 0.02), Vector3(0.3, 0.07, 0.06), L.iron)
			for s in [-1, 0, 1]:
				p.cyl(Vector3(s * 0.12, -1.12, 0.02), 0.03, 0.015, 0.3, L.iron)
			held(p, "sausage", L, Vector3(0, -1.2, 0.02), 0.12)
		"trident":
			p.cyl(Vector3(0, -0.5, 0.02), 0.04, 0.045, 1.0, L.wood)
			p.box(Vector3(0, -1.0, 0.02), Vector3(0.34, 0.06, 0.06), L.emblem)
			for s in [-1, 0, 1]:
				p.cyl(Vector3(s * 0.15, -1.16, 0.02), 0.05, 0.0, 0.32, L.emblem)
		"bow":
			var n := 6
			for i in n:
				var a0 := lerpf(-1.1, 1.1, float(i) / n)
				var a1 := lerpf(-1.1, 1.1, float(i + 1) / n)
				var q0 := Vector3(sin(a0) * 0.5, -0.2 - cos(a0) * 0.42, 0)
				var q1 := Vector3(sin(a1) * 0.5, -0.2 - cos(a1) * 0.42, 0)
				p.put(Models.box(0.055, 0.055, q0.distance_to(q1) * 1.1), Transform3D(Basis.looking_at(q1 - q0, Vector3.BACK), (q0 + q1) / 2), L.trim)
			p.box(Vector3(0, -0.39, 0), Vector3(0.88, 0.02, 0.02), Color.html("fffaf0"))
			held(p, "arrow", L, Vector3(0, -0.6, 0), 0.24, down)


## The blade of a style, `s` its length (the captain's is longer).
static func blade(p: Pen, k: String, L: Dictionary, s: float) -> void:
	var c: Color = L.blade
	var gold := Color.html("ffcc3c")
	var guard := k in ["steel", "katana", "gold", "gem", "lava", "bolt", "khopesh"]
	if guard:
		p.box(Vector3(0, -0.39, 0), Vector3(0.2, 0.05, 0.09), L.trim if k != "steel" else gold)
	match k:
		"steel", "gold":
			p.box(Vector3(0, -0.4 - 0.2 * s, 0.02), Vector3(0.05, 0.42 * s, 0.1), c)
			p.box(Vector3(0, -0.4 - 0.48 * s, 0.05), Vector3(0.045, 0.2 * s, 0.08), c.lightened(0.2), Vector3(0.3, 0, 0))
			if k == "gold":
				p.ball(Vector3(0, -0.39, 0.06), 0.05, L.trim)
		"shard":
			p.crystal(Vector3(0, -0.36, 0), 0.08, 0.62 * s, c, Vector3(PI, 0, 0))
			p.crystal(Vector3(0.05, -0.38, 0.02), 0.05, 0.34 * s, Color.html("ffffff"), Vector3(PI, 0, 0.35))
		"thorn":
			p.cyl(Vector3(0, -0.4 - 0.28 * s, 0), 0.07, 0.01, 0.56 * s, c)
			for i in 3:
				p.cyl(Vector3([0.07, -0.07, 0.06][i], -0.48 - i * 0.12, 0), 0.0, 0.035, 0.12, L.band, Vector3(0, 0, [-1.2, 1.2, -1.2][i]))
			p.ball(Vector3(0, -0.4, 0.04), 0.07, L.band)
		"magic":
			p.cyl(Vector3(0, -0.4, 0), 0.05, 0.05, 0.12, L.emblem)
			p.cyl(Vector3(0, -0.45 - 0.26 * s, 0), 0.055, 0.02, 0.52 * s, L.glow, Vector3.ZERO, true)
			p.star(Vector3(0, -0.45, 0.04), 0.12, L.emblem, true)
			for i in 2:
				p.ring(Vector3(0, -0.58 - i * 0.17, 0), 0.1 - i * 0.02, 0.02, L.emblem, Vector3(0.3, 0, 0.2), true)
		"coral":
			p.cyl(Vector3(0, -0.4 - 0.27 * s, 0), 0.05, 0.035, 0.54 * s, c)
			for i in 4:
				var d: float = [-1.0, 1.0][i % 2]
				p.cyl(Vector3(d * 0.08, -0.5 - i * 0.11, 0), 0.035, 0.025, 0.2, c.lightened(0.1), Vector3(0, 0, d * 0.8))
				p.ball(Vector3(d * 0.15, -0.57 - i * 0.11, 0), 0.045, c.lightened(0.25))
		"lava":
			p.box(Vector3(0, -0.4 - 0.27 * s, 0), Vector3(0.06, 0.55 * s, 0.13), L.hull)
			p.box(Vector3(0, -0.4 - 0.27 * s, 0), Vector3(0.075, 0.48 * s, 0.06), L.glow, Vector3.ZERO, true)
			p.ball(Vector3(0, -0.42 - 0.56 * s, 0), 0.065, L.glow, Vector3(1, 1.6, 1), true)
		"baguette":
			p.ball(Vector3(0, -0.38 - 0.28 * s, 0), 0.32 * s, c, Vector3(0.3, 1.15, 0.3))
			for i in 4:
				p.box(Vector3(0, -0.46 - i * 0.11 * s, 0.085), Vector3(0.13, 0.03, 0.04), Color.html("fff0c0"), Vector3(0, 0, 0.5))
		"club":
			p.cyl(Vector3(0, -0.45, 0), 0.05, 0.035, 0.2, Color.html("fffaf0"))
			p.ball(Vector3(0, -0.75, 0), 0.13 * s, L.hull, Vector3(1, 1.8, 1))
			p.ring(Vector3(0, -0.75, 0), 0.115 * s, 0.03, L.band)
			p.ball(Vector3(0, -0.98, 0), 0.07, L.trim)
		"axe":
			held(p, "axe", L, Vector3(0, -0.6, 0), 0.3 * s, Vector3(PI, PI / 2, 0))
		"cane":
			for i in 5:
				p.cyl(Vector3(0, -0.4 - i * 0.1 * s, 0), 0.05, 0.05, 0.1 * s, c if i % 2 else Color.html("ffffff"))
			for i in 5:
				var a := i * PI / 4
				p.ball(Vector3(0, -0.42 - 0.48 * s - sin(a) * 0.1, 0.1 - cos(a) * 0.1), 0.055, c if i % 2 else Color.html("ffffff"))
		"khopesh":
			p.cyl(Vector3(0, -0.5, 0), 0.035, 0.035, 0.2, c)
			for i in 6:
				var a := i * 0.42 - 0.3
				p.ball(Vector3(0, -0.6 - sin(a) * 0.17 * s - i * 0.03, 0.13 - cos(a) * 0.15), 0.07, c, Vector3(0.6, 1.2, 1))
		"katana":
			for i in 5:
				p.box(Vector3(0, -0.46 - i * 0.12 * s, 0.01 * i * i * 0.6), Vector3(0.045, 0.14 * s, 0.075), c, Vector3(-0.05 * i, 0, 0))
			p.cyl(Vector3(0, -0.34, 0), 0.04, 0.04, 0.14, L.hull)
		"drill":
			p.cyl(Vector3(0, -0.45, 0), 0.12, 0.1, 0.16, L.hull)
			p.cyl(Vector3(0, -0.53 - 0.2 * s, 0), 0.11, 0.01, 0.4 * s, L.iron)
			for i in 3:
				p.ring(Vector3(0, -0.56 - i * 0.1 * s, 0), 0.105 - i * 0.027, 0.022, L.band, Vector3(0.25, 0, 0))
		"femur":
			held(p, "bone", L, Vector3(0, -0.66, 0), 0.3 * s, Vector3(PI / 2, 0, 0))
		"scythe":
			p.cyl(Vector3(0, -0.6, 0), 0.03, 0.03, 0.7, L.wood)
			for i in 5:
				var a := i * 0.32
				p.ball(Vector3(0, -0.95 + (1.0 - cos(a)) * 0.24, 0.04 + sin(a) * 0.36 * s), 0.09 - i * 0.012, L.glow, Vector3(0.5, 0.9, 1.3), true)
		"bolt":
			var q := Pen.new(p.b, p.gl, p.xf * Models.at(0, -0.72, 0, Vector3(PI / 2, PI / 2, 0), Vector3.ONE * 0.36 * s))
			q.bolt(1.0, 0.36, L.glow)
		"laser":
			p.cyl(Vector3(0, -0.42, 0), 0.05, 0.05, 0.16, L.iron)
			p.cyl(Vector3(0, -0.52 - 0.26 * s, 0), 0.045, 0.045, 0.54 * s, L.trim, Vector3.ZERO, true)
			p.cyl(Vector3(0, -0.52 - 0.26 * s, 0), 0.025, 0.025, 0.58 * s, Color.html("fff0fa"), Vector3.ZERO, true)
		"gem":
			p.crystal(Vector3(0, -0.38, 0), 0.085, 0.7 * s, c, Vector3(PI, 0, 0))
			p.crystal(Vector3(0, -0.38, 0.03), 0.045, 0.6 * s, L.glow, Vector3(PI, 0, 0), true)
			p.gem(Vector3(0, -0.38, 0.06), 0.07, 0.1, L.emblem, Vector3(PI / 2, 0, 0))


## The hats of the new styles (Crew draws the older ones). `big` for the captain's.
static func hat(b: Models.Builder, k: String, main: Color, acc: Color, L: Dictionary, big := false) -> void:
	# hats have no glow of their own: both pens draw into the same mesh
	var p := Pen.new(b, b, Models.at(0, 1.0, 0, Vector3.ZERO, Vector3.ONE * (1.25 if big else 1.0)))
	var white := Color.html("fffaf0")
	match k:
		"chef":
			p.cyl(Vector3(0, 0.03, 0), 0.13, 0.12, 0.12, acc)
			for i in 5:
				p.ball(Vector3(cos(i * 1.26) * 0.08, 0.16, sin(i * 1.26) * 0.08), 0.1, acc.lightened(0.1))
		"clown":
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.13, -0.02, -0.02), 0.09, L.trim if main != L.trim else L.hull)
			p.cyl(Vector3(0, 0.13, 0), 0.01, 0.1, 0.26, acc)
			p.ball(Vector3(0, 0.27, 0), 0.05, white)
			p.ball(Vector3(0, -0.09, 0.13), 0.045, L.hull)
		"horns":
			p.ball(Vector3(0, 0, 0), 0.135, acc, Vector3(1, 0.8, 1))
			p.ring(Vector3(0, -0.02, 0), 0.13, 0.025, L.trim)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.17, 0.05, 0), 0.03, 0.05, 0.1, white, Vector3(0, 0, -s * 1.2))
				p.cyl(Vector3(s * 0.22, 0.13, 0), 0.0, 0.035, 0.14, white, Vector3(0, 0, -s * 0.2))
			p.ball(Vector3(0, -0.17, 0.08), 0.1, Color.html("f0943c"), Vector3(1, 1, 0.7))
		"candy":
			p.ball(Vector3(0, 0.02, 0), 0.135, acc, Vector3(1, 0.7, 1))
			p.ball(Vector3(0, 0.12, 0), 0.09, white, Vector3(1, 0.7, 1))
			p.ball(Vector3(0, 0.19, 0), 0.045, L.blade)
		"nemes":
			p.ball(Vector3(0, 0, -0.01), 0.14, acc, Vector3(1, 0.75, 1))
			for s in [-1, 1]:
				p.box(Vector3(s * 0.13, -0.13, 0.0), Vector3(0.06, 0.24, 0.12), acc, Vector3(0, 0, s * 0.15))
				p.box(Vector3(s * 0.135, -0.13, 0.0), Vector3(0.065, 0.05, 0.125), L.blade if acc != L.blade else L.band, Vector3(0, 0, s * 0.15))
			p.ball(Vector3(0, 0.04, 0.13), 0.035, L.blade)
		"kasa":
			p.cyl(Vector3(0, 0.06, 0), 0.01, 0.25, 0.16, acc, Vector3.ZERO, false, 12)
			p.ball(Vector3(0, 0.14, 0), 0.03, L.hull)
		"goggles":
			p.cyl(Vector3(0, 0.0, 0), 0.19, 0.19, 0.03, acc)
			p.cyl(Vector3(0, 0.11, 0), 0.13, 0.11, 0.2, acc)
			p.ring(Vector3(0, 0.03, 0), 0.115, 0.02, L.band)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.055, 0.06, 0.12), 0.05, 0.05, 0.05, L.band, Vector3(PI / 2, 0, 0))
				p.cyl(Vector3(s * 0.055, 0.06, 0.13), 0.033, 0.033, 0.05, L.glow, Vector3(PI / 2, 0, 0))
		"skull":
			# a bandana over the skull, hollow eyes
			p.ball(Vector3(0, 0.02, -0.01), 0.13, acc, Vector3(1, 0.55, 1))
			p.box(Vector3(0.05, -0.05, -0.14), Vector3(0.05, 0.14, 0.04), acc, Vector3(0.5, 0, 0.3))
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.045, -0.06, 0.1), 0.036, L.flag)
		"sheet":
			p.ball(Vector3(0, -0.02, -0.01), 0.15, acc, Vector3(1, 1.05, 0.95))
			for s in [-1, 1]:
				p.ball(Vector3(s * 0.05, -0.03, 0.125), 0.032, L.iron.darkened(0.5), Vector3(1, 1.4, 0.6))
			p.cyl(Vector3(0.03, 0.17, -0.04), 0.0, 0.07, 0.14, acc, Vector3(-0.4, 0, -0.3))
		"storm":
			for c in [[0, 0.1, 0.12], [-0.12, 0.06, 0.085], [0.12, 0.06, 0.09], [0.04, 0.08, 0.09]]:
				p.ball(Vector3(c[0], c[1], 0.0 if c[0] != 0.04 else 0.09), c[2], acc)
			p.star(Vector3(0, 0.08, 0.15), 0.07, L.blade, false, 4, 0.35)
		"bubble":
			p.ring(Vector3(0, -0.17, 0), 0.13, 0.035, acc)
			for s in [-1, 1]:
				p.cyl(Vector3(s * 0.07, 0.1, 0), 0.02, 0.02, 0.16, main, Vector3(0, 0, -s * 0.4))
				p.ball(Vector3(s * 0.11, 0.19, 0), 0.045, acc)
			p.ball(Vector3(0, -0.02, -0.03), 0.135, main, Vector3(1, 0.9, 0.95))
		"crown":
			p.ball(Vector3(0, -0.01, -0.01), 0.12, main, Vector3(1, 0.6, 1))
			p.cyl(Vector3(0, 0.04, 0), 0.14, 0.13, 0.08, acc)
			for i in 6:
				p.cyl(Vector3(cos(i * PI / 3) * 0.125, 0.12, sin(i * PI / 3) * 0.125), 0.0, 0.04, 0.1, acc)
			p.ball(Vector3(0, 0.04, 0.135), 0.03, L.trim)
		"gem":
			p.cyl(Vector3(0, 0.0, 0), 0.135, 0.13, 0.07, acc)
			for i in 5:
				var a := i * TAU / 5 + PI / 2
				p.crystal(Vector3(cos(a) * 0.1, 0.02, sin(a) * 0.1), 0.04, 0.22 if i == 0 else 0.15, L.blade if i % 2 else L.glow, Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35))
