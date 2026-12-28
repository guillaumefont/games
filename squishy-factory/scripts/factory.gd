class_name Factory
extends Node3D
## The factory seen from above, its front cut away: a big hall, nine workshops around it, the shop in
## front. An order goes round clockwise: up the left side, along the back, down the right side, and
## out at the counter. A workshop that is not won yet waits under dust sheets.

const LOW := 1.15              # walls between workshops
const HIGH := 2.7              # outer walls
## name, rush that opens it, where (centre of the floor), size of the floor, floor colour
const SHOPS := [
	{"id": "vats", "name": "Slime", "rush": 0, "at": Vector2(-4.7, 5.2), "size": Vector2(3.6, 4.2), "floor": "ff9ccb"},
	{"id": "colors", "name": "Couleurs", "rush": 0, "at": Vector2(-4.7, .9), "size": Vector2(3.6, 4.2), "floor": "ffd95a"},
	{"id": "mixer", "name": "Mélange", "rush": 0, "at": Vector2(-4.7, -3.4), "size": Vector2(3.6, 4.2), "floor": "7fdcd6"},
	{"id": "glitter", "name": "Paillettes", "rush": 2, "at": Vector2(-4.35, -7.6), "size": Vector2(4.3, 4.0), "floor": "b9a4ff"},
	{"id": "moulds", "name": "Moulage", "rush": 5, "at": Vector2(0, -7.6), "size": Vector2(4.2, 4.0), "floor": "ffb27a"},
	{"id": "charms", "name": "Charms", "rush": 7, "at": Vector2(4.35, -7.6), "size": Vector2(4.3, 4.0), "floor": "ff9ccb"},
	{"id": "dumplings", "name": "Dumplings", "rush": 10, "at": Vector2(4.7, -3.4), "size": Vector2(3.6, 4.2), "floor": "ffd95a"},
	{"id": "wax", "name": "Cire", "rush": 12, "at": Vector2(4.7, .9), "size": Vector2(3.6, 4.2), "floor": "b9a4ff"},
	{"id": "gel", "name": "Gel et eau", "rush": 15, "at": Vector2(4.7, 5.2), "size": Vector2(3.6, 4.2), "floor": "8cc8ff"},
]
const INK := Color("3a0f3d")
const CREAM := Color("fff1e2")
static var _round := {}
var _in: Node3D                # what the helpers build into


## A box with soft edges.
static func round_box(s: Vector3, r := .08) -> ArrayMesh:
	r = minf(r, minf(s.x, minf(s.y, s.z)) / 2)
	var key := "%s %s" % [s, r]
	if _round.has(key):
		return _round[key]
	var around := []
	for q in 4:
		for a in [1, 25, 45, 65, 89]:
			around.append(deg_to_rad(q * 90 + a))
	var down := [0, 1, 25, 45, 65, 89, 91, 115, 135, 155, 179, 180].map(func(d): return deg_to_rad(d))
	var half := s / 2 - Vector3.ONE * r
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	for t in down:
		for i in around.size() + 1:
			var a: float = around[i % around.size()]
			var d := Vector3(-cos(a) * sin(t), cos(t), sin(a) * sin(t))
			var pole: bool = t == 0 or t == down[-1]
			p.append(Vector3(0 if pole else signf(d.x), signf(d.y), 0 if pole else signf(d.z)) * half + d * r)
			n.append(d)
	_round[key] = Looks.build(p, n, Shapes.indices(around.size(), down.size() - 1))
	return _round[key]


func box(size: Vector3, at: Vector3, c: Color, rough := .55, r := .08) -> MeshInstance3D:
	var o := Looks.node(round_box(size, r), Looks.plain(c, rough), at, true)
	_in.add_child(o)
	return o


func tube(top: float, bottom: float, h: float, at: Vector3, c: Color, rough := .4, alpha := 1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 32
	m.rings = 1
	var o := Looks.node(m, Looks.plain(c, rough, alpha), at, alpha == 1)
	_in.add_child(o)
	return o


func ball(r: float, at: Vector3, c: Color, s := Vector3.ONE, rough := .3) -> MeshInstance3D:
	var o := Looks.node(Looks.sphere(r), Looks.plain(c, rough), at, true)
	o.scale = s
	_in.add_child(o)
	return o


func ring(r: float, t: float, at: Vector3, c: Color, flat := true) -> MeshInstance3D:
	var o := Looks.node(Looks.arc(r, t), Looks.plain(c, .35), at, true)
	if flat:
		o.rotation.x = PI / 2
	_in.add_child(o)
	return o


## A pipe through several points, with round elbows.
func pipe(points: Array, r: float, c: Color) -> void:
	for i in points.size():
		ball(r * 1.25 if i in [0, points.size() - 1] else r, points[i], c)
		if i:
			var a: Vector3 = points[i - 1]
			var b: Vector3 = points[i]
			var o := tube(r, r, a.distance_to(b), (a + b) / 2, c, .35)
			var y := (b - a).normalized()
			var x := y.cross(Vector3.FORWARD if absf(y.z) < .9 else Vector3.RIGHT).normalized()
			o.basis = Basis(x, y, x.cross(y))


func words(t: String, at: Vector3, size: float, c := INK) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = Ui.BOLD
	l.font_size = 96
	l.outline_size = 0
	l.pixel_size = size / 96
	l.modulate = c
	l.position = at
	l.rotation.x = -.6
	l.shaded = false
	_in.add_child(l)


func squishy(spec: Dictionary, at: Vector3, k: float, turn := 0.0) -> Squishy:
	var s := Squishy.new(spec)
	s.scale *= k
	s.position = at + Vector3(0, s.lift * k, 0)
	s.rotation.y = turn
	_in.add_child(s)
	return s


## Draws the factory with the workshops open at a given rush.
func build(rush: int) -> void:
	_in = self
	_shell()
	for s in SHOPS:
		var g := Node3D.new()
		g.position = Vector3(s.at.x, 0, s.at.y)
		add_child(g)
		_in = g
		var open: bool = s.rush <= rush
		var side: int = 0 if absf(s.at.y + 7.6) < .1 else signi(int(s.at.x))   # which wall it leans on: -1 left, 1 right, 0 back
		box(Vector3(s.size.x, .12, s.size.y), Vector3(0, .02, 0), Color(s.floor) if open else Color("a99bb8"), .7, .05)
		if open:
			call("_" + s.id, side)
		else:
			_asleep(s)
		_sign(s, open, side)
	_in = self
	_hall()
	_boutique()


func _shell() -> void:
	# the ground, the hall's tiles, outer walls with windows
	box(Vector3(14.4, .5, 21.8), Vector3(0, -.3, .9), Color("7a5bd0"), .7, .2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = round_box(Vector3(1.12, .1, 1.12), .04)
	mm.instance_count = 5 * 12
	for i in 60:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3((i % 5 - 2) * 1.16, .02, -4.95 + (i / 5) * 1.16)))
		mm.set_instance_color(i, Color("fff6ee" if (i % 5 + i / 5) % 2 else "ffd3e4").srgb_to_linear())
	var m := Looks.plain(Color.WHITE, .5)
	m.vertex_color_use_as_albedo = true
	var tiles := MultiMeshInstance3D.new()
	tiles.multimesh = mm
	tiles.material_override = m
	add_child(tiles)
	var wall := Color("ff9ccb")
	box(Vector3(13.6, HIGH, .3), Vector3(0, HIGH / 2, -9.8), wall)
	for x in [-6.75, 6.75]:
		box(Vector3(.3, HIGH, 17.4), Vector3(x, HIGH / 2, -1.2), wall)
		box(Vector3(.42, .16, 17.6), Vector3(x, HIGH, -1.2), CREAM)
	box(Vector3(13.8, .16, .42), Vector3(0, HIGH, -9.8), CREAM)
	for x in [-4.35, 0, 4.35]:
		box(Vector3(2.5, 1.0, .12), Vector3(x, 1.95, -9.62), Color("d8f4ff"), .1)
		for k in 3:
			box(Vector3(.08, 1.05, .16), Vector3(x + (k - 1) * .82, 1.95, -9.6), CREAM)
	# low walls between the workshops, with a cream top
	for x in [-1, 1]:
		for z in [7.35, 3.05, -1.25, -5.55]:
			_low(Vector3(x * 4.75, 0, z), Vector2(3.7, .22))
		_low(Vector3(x * 2.15, 0, -8.1), Vector2(.22, 3.1))


func _low(at: Vector3, s: Vector2) -> void:
	box(Vector3(s.x, LOW, s.y), at + Vector3(0, LOW / 2, 0), Color("ffb4d8"))
	box(Vector3(s.x + .08, .12, s.y + .1), at + Vector3(0, LOW, 0), CREAM)


## The workshop's name over its entrance, on two posts.
func _sign(s: Dictionary, open: bool, side: int) -> void:
	var at := Vector3(-side * (s.size.x / 2 - .95), 0, -s.size.y / 2 + .1) if side else Vector3(0, 0, -s.size.y / 2 + .42)
	var t: String = s.name if open else "Rush %d" % s.rush
	var w := .55 + t.length() * .215
	var y := 1.75 if side else 2.62
	if side:
		at.x = 0
	for x in [-w / 2 + .25, w / 2 - .25]:
		tube(.05, .05, y, at + Vector3(x, y / 2, 0), Color("ffffff"))
	var b := box(Vector3(w, .62, .14), at + Vector3(0, y, .02), Color("fff") if open else Color("8d7a9c"), .5, .07)
	b.rotation.x = -.6
	words(t, at + Vector3(0, y + .045, .1), .4, INK if open else Color.WHITE)


## Not won yet: machines under dust sheets, crates, a chain.
func _asleep(s: Dictionary) -> void:
	var sheet := Color("d9cfe4")
	for b in [[Vector3(1.5, 1.2, 1.3), Vector3(-.55, 0, -.5)], [Vector3(1.0, .8, 1.0), Vector3(.95, 0, -.75)]]:
		box(b[0], b[1] + Vector3(0, b[0].y / 2, 0), sheet, .95, .32)
		for k in 7:   # the hem falls in folds
			for z in [-1, 1]:
				ball(.17, b[1] + Vector3((k / 6.0 - .5) * b[0].x, .13, z * b[0].z / 2), sheet, Vector3(1, .9, .7), .95)
	for c in [[.8, .75, 0.2], [.8, .75, .2]].slice(0, 1):
		box(Vector3(.8, .7, .75), Vector3(.75, .4, .85), Color("c98f5a"), .8, .05)
		box(Vector3(.84, .1, .79), Vector3(.75, .62, .85), Color("a8713f"), .8, .03)


# ---- the nine workshops; side: the wall behind (-1 left, 1 right, 0 back) ----

func _bench(size: Vector3, at: Vector3, top: Color, legs := CREAM) -> void:
	box(Vector3(size.x - .12, size.y - .1, size.z - .12), at + Vector3(0, size.y / 2, 0), legs)
	box(Vector3(size.x, .14, size.z), at + Vector3(0, size.y, 0), top, .4)


## Three glass tanks of slime, fed by pipes, over a trough.
func _vats(_side: int) -> void:
	var cols := ["ff7fb6", "bfeaf5", "ffe9a8"]
	for i in 3:
		var z := -1.25 + i * 1.22
		tube(.5, .56, .4, Vector3(-1.05, .28, z), Color("8d6bf0"))
		tube(.44, .44, 1.0, Vector3(-1.05, .95, z), Color(cols[i]), .15)
		tube(.5, .5, 1.35, Vector3(-1.05, 1.12, z), Color.WHITE, .05, .22)
		tube(.54, .54, .14, Vector3(-1.05, 1.82, z), Color("ffe45c"))
		ball(.3, Vector3(-1.05, 1.86, z), Color("ffe45c"), Vector3(1, .5, 1))
		pipe([Vector3(-1.05, 1.95, z), Vector3(-1.05, 2.35, z), Vector3(-1.85, 2.35, z)], .09, Color("12bdb5"))
		pipe([Vector3(-.55, .55, z), Vector3(-.1, .55, z), Vector3(-.1, .42, z)], .08, Color("ef4d7f"))
		ring(.13, .035, Vector3(-.35, .72, z), Color("ef4d7f"))
	box(Vector3(.62, .3, 3.6), Vector3(.05, .2, 0), Color.WHITE, .25, .1)
	box(Vector3(.46, .1, 3.4), Vector3(.05, .34, 0), Color("ff7fb6"), .12, .05)
	ball(.3, Vector3(1.05, .3, -1.1), Color("ff7fb6"), Vector3(1.1, .55, 1), .1)


## Bottles of colour on the wall, and a carousel of taps.
func _colors(_side: int) -> void:
	var c: Array = Rules.COLORS.keys()
	for r in 2:
		box(Vector3(.5, .1, 3.5), Vector3(-1.45, .95 + r * .8, 0), Color.WHITE, .4, .04)
		for i in 7:
			var z := -1.5 + i * .5
			tube(.16, .18, .42, Vector3(-1.42, 1.22 + r * .8, z), Rules.color(c[(i + r * 3) % 7]), .15)
			tube(.07, .1, .14, Vector3(-1.42, 1.5 + r * .8, z), Color.WHITE)
	tube(.85, .95, .5, Vector3(.35, .3, .1), Color("8d6bf0"))
	tube(.95, .95, .12, Vector3(.35, .6, .1), Color.WHITE)
	tube(.12, .12, 1.4, Vector3(.35, 1.2, .1), Color("ffe45c"))
	ball(.22, Vector3(.35, 1.95, .1), Color("ffe45c"))
	for i in 7:
		var a := TAU * i / 7
		var p := Vector3(.35 + cos(a) * .66, 0, .1 + sin(a) * .66)
		tube(.24, .2, .44, p + Vector3(0, .86, 0), Color.WHITE, .3)
		tube(.2, .2, .06, p + Vector3(0, 1.08, 0), Rules.color(c[i]), .1)


## The big mixer: a bowl of marbled slime under a whisk.
func _mixer(_side: int) -> void:
	box(Vector3(2.1, .5, 2.2), Vector3(-.45, .3, 0), Color("ef4d7f"), .4, .14)
	box(Vector3(.62, 2.0, .8), Vector3(-1.2, 1.4, 0), Color("ef4d7f"), .4, .2)
	box(Vector3(1.9, .62, .82), Vector3(-.5, 2.35, 0), Color("ef4d7f"), .4, .25)
	tube(.13, .13, .7, Vector3(.05, 1.85, 0), Color("dfe3ee"), .2)
	for i in 6:
		var w := ring(.34, .035, Vector3(.05, 1.4, 0), Color("dfe3ee"), false)
		w.rotation.y = i * PI / 6
	tube(.92, .6, .62, Vector3(.05, .86, 0), Color.WHITE, .2)
	ring(.92, .06, Vector3(.05, 1.18, 0), Color("ffe45c"))
	var soft := Soft.new(-.44)
	var slime := Looks.node(Shapes.mesh("bowl"), Looks.slime(soft, "glossy", Color("fff"), Color("ff5da2"), .35), Vector3(.05, 1.08, 0))
	slime.scale = Vector3(.66, .4, .66)
	_in.add_child(slime)
	for i in 3:
		ball(.09, Vector3(-1.0 + i * .28, .62, .98), Color(["ffe45c", "12bdb5", "ffffff"][i]))
	_bench(Vector3(1.0, .75, .8), Vector3(.9, .05, -1.45), Color("ffe45c"))


## Hoppers full of glitter and beads.
func _glitter(_side: int) -> void:
	var cols := ["ffe45c", "ff5d9e", "57d6ff", "a274ff"]
	_bench(Vector3(3.7, .7, .9), Vector3(0, .05, -.85), Color.WHITE, Color("8d6bf0"))
	for i in 4:
		var x := -1.35 + i * .9
		tube(.36, .36, .8, Vector3(x, 1.75, -1.15), Color(cols[i]), .3)
		tube(.4, .4, 1.0, Vector3(x, 1.82, -1.15), Color.WHITE, .05, .25)
		tube(.4, .08, .4, Vector3(x, 1.14, -1.15), Color("ffe45c"))
		tube(.42, .42, .1, Vector3(x, 2.33, -1.15), Color("ef4d7f"))
		for k in 16:
			ball(.055, Vector3(x + randf_range(-.28, .28), .84, -.72 + randf_range(-.16, .16)), Color(Looks.BEADS[(k + i) % 6]))
	for i in 3:
		tube(.32, .26, .4, Vector3(-1.2 + i * 1.0, .28, .75), Color(cols[i + 1]), .3)
		for k in 14:
			var a := randf() * TAU
			ball(.07, Vector3(-1.2 + i * 1.0 + cos(a) * randf() * .24, .5, .75 + sin(a) * randf() * .24), Color(Looks.BEADS[k % 6]))


## A press over a moving belt of cat moulds, and the oven where the foam rises.
func _moulds(_side: int) -> void:
	box(Vector3(3.8, .5, .95), Vector3(0, .3, .25), Color("8d6bf0"), .5, .12)
	box(Vector3(3.9, .14, .8), Vector3(0, .6, .25), Color("4b3a63"), .8, .06)
	for i in 9:
		tube(.09, .09, .84, Vector3(-1.75 + i * .44, .54, .25), Color("dfe3ee"), .3).rotation.x = PI / 2
	box(Vector3(1.4, 1.75, 1.2), Vector3(-1.1, .95, -1.1), Color("ff9340"), .4, .18)
	box(Vector3(.85, .6, .1), Vector3(-1.1, 1.05, -.48), Color("ffe9a8"), .2, .08)
	pipe([Vector3(-1.1, 1.8, -1.2), Vector3(-1.1, 2.75, -1.2)], .14, Color("dfe3ee"))
	box(Vector3(.3, 1.9, .3), Vector3(.55, 1.0, -.55), Color("12bdb5"), .4)
	box(Vector3(.3, 1.9, .3), Vector3(1.6, 1.0, -.55), Color("12bdb5"), .4)
	box(Vector3(1.45, .5, 1.1), Vector3(1.08, 2.0, -.2), Color("12bdb5"), .4, .14)
	tube(.13, .13, .5, Vector3(1.08, 1.62, .2), Color("dfe3ee"), .2)
	box(Vector3(.8, .2, .66), Vector3(1.08, 1.36, .2), Color("ffe45c"), .4)
	for i in 3:
		_cat(Vector3(-1.35 + i * 1.02, .68, .25), Color(["ffb963", "ff9ccb", "b48cff"][i]), .8)


## A little foam cat.
func _cat(at: Vector3, c: Color, k: float) -> void:
	ball(.32 * k, at + Vector3(0, .26 * k, 0), c, Vector3(1.1, .9, .95), .8)
	for x in [-1, 1]:
		var e := tube(.0, .13 * k, .22 * k, at + Vector3(x * .2 * k, .56 * k, 0), c, .8)
		e.rotation.z = -x * .3
		ball(.04 * k, at + Vector3(x * .11 * k, .3 * k, .29 * k), INK)


## A cabinet of little drawers, trays of gems, bows and hearts.
func _charms(_side: int) -> void:
	box(Vector3(3.4, 1.7, .6), Vector3(0, .9, -1.35), Color.WHITE, .5, .1)
	for r in 3:
		for i in 6:
			box(Vector3(.46, .4, .1), Vector3(-1.32 + i * .53, .45 + r * .5, -1.03), Color(["ff9ccb", "ffe45c", "8fdcff", "c3adff"][(i + r) % 4]), .5, .05)
			ball(.05, Vector3(-1.32 + i * .53, .45 + r * .5, -.96), Color("ffffff"))
	_bench(Vector3(3.0, .75, 1.0), Vector3(0, .05, .35), Color("ffe45c"), Color("ef4d7f"))
	for i in 3:
		box(Vector3(.8, .1, .7), Vector3(-1.0 + i * 1.0, .9, .35), Color.WHITE, .4, .05)
		for k in 9:
			var at := Vector3(-1.0 + i * 1.0 + (k % 3 - 1) * .22, 1.0, .35 + (k / 3 - 1) * .19)
			var c := Color(Looks.GEMS[(k + i) % 5])
			if i == 0:
				var g := Looks.node(Looks._gem(), Looks.plain(c, .08), at)
				g.scale = Vector3.ONE * 1.1
				g.rotation.x = -1.0
				_in.add_child(g)
			elif i == 1:
				for x in [-1, 1]:
					ball(.06, at + Vector3(x * .045, .02, 0), c)
				ball(.055, at + Vector3(0, -.01, .06), c)
			else:
				ball(.07, at + Vector3(-.05, 0, 0), c, Vector3(1, .8, .6))
				ball(.07, at + Vector3(.05, 0, 0), c, Vector3(1, .8, .6))
				ball(.035, at + Vector3(0, .02, .03), Color.WHITE)


## A wooden table with a rolling pin, and steaming baskets.
func _dumplings(_side: int) -> void:
	_bench(Vector3(1.6, .8, 2.9), Vector3(-.15, .05, .2), Color("f0c890"), Color("c98f5a"))
	tube(.5, .5, .05, Vector3(-.2, .95, .85), CREAM, .8)
	var pin := tube(.11, .11, .9, Vector3(-.2, 1.08, .8), Color("c98f5a"), .6)
	pin.rotation = Vector3(PI / 2, .9, 0)
	squishy(Game.plain({}, "dum", "rose"), Vector3(-.2, .92, -.15), .33, -.2)
	squishy(Game.plain({}, "mini", "menthe"), Vector3(-.2, .92, -.85), .34, -.2)
	for i in 3:
		tube(.42, .42, .28, Vector3(1.15, .22 + i * .32, -1.0), Color("e0ac6c"), .7)
		ring(.42, .035, Vector3(1.15, .36 + i * .32, -1.0), Color("a8713f"))
	ball(.4, Vector3(1.15, 1.05, -1.0), Color("f0c890"), Vector3(1, .35, 1), .7)
	for i in 3:
		ball(.16 + i * .05, Vector3(1.15 + (i % 2) * .15, 1.45 + i * .3, -1.0), Color.WHITE, Vector3.ONE, .9)


## A cauldron of melted wax, and dipped squishies drying on a rail.
func _wax(_side: int) -> void:
	tube(.95, 1.05, .4, Vector3(.2, .26, .35), Color("4b3a63"))
	for i in 9:
		var a := TAU * i / 9
		tube(.0, .11, .3, Vector3(.2 + cos(a) * .85, .3, .35 + sin(a) * .85), Color("ff9340"), .5)
	tube(.92, .72, .8, Vector3(.2, .86, .35), Color("8d6bf0"), .3)
	ring(.92, .09, Vector3(.2, 1.26, .35), Color("ffe45c"))
	tube(.86, .86, .06, Vector3(.2, 1.2, .35), Color("fff0d2"), .1)
	for b in [[-.2, .5, .15], [.5, .1, .1], [.3, .75, .12]]:
		ball(b[2], Vector3(.2 + b[0], 1.24, .1 + b[1]), Color("fff8e8"), Vector3(1, .6, 1), .1)
	for x in [-1.2, 1.45]:
		tube(.06, .06, 1.9, Vector3(x, .98, -1.35), Color("dfe3ee"), .3)
	var rail := tube(.05, .05, 2.75, Vector3(.12, 1.9, -1.35), Color("dfe3ee"), .3)
	rail.rotation.z = PI / 2
	for i in 3:
		var c := Color(["ff9ccb", "8ce6cc", "ffe08a"][i])
		tube(.02, .02, .5, Vector3(-.7 + i * .82, 1.65, -1.35), Color("dfe3ee"))
		ball(.29, Vector3(-.7 + i * .82, 1.2, -1.35), c.lerp(Color.WHITE, .4), Vector3(1.1, .85, 1), .12)


## Aquariums of gel and water beads.
func _gel(_side: int) -> void:
	for i in 2:
		var z := -1.05 + i * 1.75
		var c := Color(["57b6ff", "b48cff"][i])
		box(Vector3(1.0, .4, 1.4), Vector3(1.0, .25, z), Color.WHITE)
		box(Vector3(.84, .85, 1.24), Vector3(1.0, .9, z), c, .1, .06)
		tube(.0, .0, .01, Vector3(1.0, .9, z), c)
		var g := Looks.node(round_box(Vector3(.96, 1.25, 1.36), .08), Looks.plain(Color.WHITE, .05, .2), Vector3(1.0, 1.08, z))
		_in.add_child(g)
		box(Vector3(1.02, .1, 1.42), Vector3(1.0, 1.74, z), Color("ffe45c"))
		for k in 12:
			ball(.09, Vector3(.55, .62 + randf() * .6, z + randf_range(-.5, .5)), Color(Looks.BEADS[k % 6]), Vector3.ONE, .1)
		pipe([Vector3(1.0, 1.8, z), Vector3(1.0, 2.3, z), Vector3(1.8, 2.3, z)], .09, Color("ef4d7f"))
	_bench(Vector3(.9, .75, 2.0), Vector3(-.65, .05, -.6), Color("ffe45c"))
	for i in 3:
		ball(.27, Vector3(-.65, 1.1, -1.2 + i * .6), Color(["57b6ff", "ff7fb6", "4fdcae"][i]), Vector3.ONE, .05)


# ---- the hall and the shop ----

func _hall() -> void:
	# a round rug with the factory's emblem in the middle, trolley and plants
	tube(1.65, 1.65, .06, Vector3(0, .1, .6), Color("8d6bf0"), .8)
	tube(1.45, 1.45, .06, Vector3(0, .115, .6), Color("ffe45c"), .8)
	squishy(Game.plain({}, "dum", "lilas"), Vector3(0, .15, .3), .62)
	for p in [Vector3(-2.35, 0, -5.0), Vector3(2.35, 0, -5.0)]:
		tube(.28, .2, .42, p + Vector3(0, .25, 0), Color("ef4d7f"))
		for i in 6:
			var a := TAU * i / 6
			ball(.24, p + Vector3(cos(a) * .2, .68 + .1 * (i % 2), sin(a) * .2), Color("3fbf7f"), Vector3(.8, 1.2, .8), .7)


func person(look: Array, at: Vector3, turn: float, k := .62) -> Node3D:
	var o := Stage.peg(look)
	o.position = at + Vector3(0, .66 * k + .08, 0)
	o.scale = Vector3.ONE * k
	o.rotation.y = turn
	add_child(o)
	return o


func _boutique() -> void:
	box(Vector3(13.4, .14, 3.9), Vector3(0, .02, 9.55), Color("ffd34d"), .7, .06)
	# the counter, between the hall and the shop
	for x in [-1, 1]:
		_low(Vector3(x * 5.6, 0, 7.55), Vector2(2.2, .24))
	box(Vector3(6.6, 1.0, .9), Vector3(-.6, .55, 7.75), Color("ef4d7f"), .5, .12)
	box(Vector3(6.9, .16, 1.15), Vector3(-.6, 1.1, 7.75), CREAM, .35, .07)
	for i in 6:
		box(Vector3(.55, .7, .06), Vector3(-3.35 + i * 1.1, .55, 8.21), Color("ff9ccb"), .5, .05)
	box(Vector3(.8, .5, .55), Vector3(-3.1, 1.42, 7.7), Color("12bdb5"), .4)
	box(Vector3(.6, .3, .08), Vector3(-3.1, 1.75, 7.6), Color("d8f4ff"), .1).rotation.x = -.3
	squishy(Game.plain({"color": "bleu"}), Vector3(-1.9, 1.18, 7.75), .36)
	squishy(Game.plain({"base": "clear", "color": "rose", "beads": true}), Vector3(-1.05, 1.18, 7.75), .36)
	squishy(Game.plain({"color": "menthe"}), Vector3(-.2, 1.18, 7.75), .36)
	# order tickets on a line
	for x in [.55, 2.5]:
		tube(.04, .04, 1.1, Vector3(x, 1.7, 7.75), Color.WHITE)
	tube(.03, .03, 1.95, Vector3(1.52, 2.2, 7.75), Color.WHITE).rotation.z = PI / 2
	for i in 3:
		box(Vector3(.46, .62, .05), Vector3(.95 + i * .58, 1.86, 7.78), Color.WHITE, .6, .03)
		ball(.13, Vector3(.95 + i * .58, 1.92, 7.83), Color(["ff7fb6", "4fa8ff", "ffd23e"][i]), Vector3(1.1, .8, .4))
	# the catalogue on its stand
	tube(.09, .09, .9, Vector3(4.1, .5, 9.0), Color("a8713f"))
	tube(.4, .45, .1, Vector3(4.1, .12, 9.0), Color("a8713f"))
	for x in [-1, 1]:
		var b := box(Vector3(.78, .07, .95), Vector3(4.1 + x * .37, 1.08, 9.0), Color("fffdf6"), .7, .03)
		b.rotation = Vector3(.45, 0, x * .16)
		for k in 4:
			var d := ball(.12, Vector3(4.1 + x * .37 + (k % 2 - .5) * .32, 1.18 + (.5 - k / 2) * .16, 8.86 + (k / 2) * .36), Color(["ff7fb6", "4fdcae", "ffd23e", "b48cff"][(k + (x + 1)) % 4]), Vector3(1, .5, 1))
			d.rotation.x = .45
	# front of the shop, cut low, with its door mat
	for x in [-1, 1]:
		box(Vector3(4.6, .5, .24), Vector3(x * 4.5, .28, 11.45), Color("ff9ccb"))
		box(Vector3(4.7, .1, .34), Vector3(x * 4.5, .54, 11.45), CREAM)
	box(Vector3(3.0, .08, 1.0), Vector3(0, .1, 11.2), Color("12bdb5"), .9, .04)
	for x in [-1.75, 1.75]:
		tube(.24, .18, .36, Vector3(x * 1.25, .26, 10.9), Color.WHITE)
		ball(.36, Vector3(x * 1.25, .72, 10.9), Color("3fbf7f"), Vector3(1, 1.1, 1), .7)
