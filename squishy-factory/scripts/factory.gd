class_name Factory
extends Node3D
## What the factory is built of: the stations of the production line, one after the other along x, and the
## shop where the customers order. A station that is won joins the line, which gets longer.

## needs: the option that brings it ("": there from the start, null: not made yet);
## floor: its own colour, on its wall, its sign and its button
const SHOPS := [
	{"id": "vats", "name": "Slime", "needs": "", "floor": "ff6fae"},
	{"id": "colors", "name": "Couleurs", "needs": "", "floor": "ffd23e"},
	{"id": "mixer", "name": "Mélange", "needs": "", "floor": "35cfc6"},
	{"id": "glitter", "name": "Paillettes", "needs": "glitter", "floor": "a07cff"},
	{"id": "moulds", "name": "Moulage", "needs": "cat", "floor": "ff9a4d"},
	{"id": "paint", "name": "Peinture", "needs": "cat", "floor": "6f9bff"},
	{"id": "dumplings", "name": "Dumplings", "needs": "dum", "floor": "e6b06c"},
	{"id": "charms", "name": "Charms", "needs": "strass", "floor": "f2557f"},
	{"id": "wax", "name": "Cire", "needs": "wax", "floor": "86d65a"},
	{"id": "gel", "name": "Gel et eau", "needs": null, "floor": "55aaff"},
]
## Two ways to begin, on each side of the start: slime to the right, foam to the left. Both end with a customer.
const LINES := {"slime": ["vats", "colors", "mixer", "glitter", "dumplings", "charms", "wax"], "foam": ["moulds", "paint", "charms", "wax"]}
const STEP := 7.0              # from one station to the next
const LOW := 1.15              # the low walls of the shop
const COUNTER := Vector3(-.6, 0, 6.2)
const ME := ["ef4d7f", "d8562f", "ffd3b5", "tails"]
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
	l.shaded = false
	_in.add_child(l)


func squishy(spec: Dictionary, at: Vector3, k: float, turn := 0.0) -> Squishy:
	var s := Squishy.new(spec)
	s.scale *= k
	s.position = at + Vector3(0, s.lift * k, 0)
	s.rotation.y = turn
	_in.add_child(s)
	return s


static func shop(id: String) -> Dictionary:
	for s in SHOPS:
		if s.id == id:
			return s
	if id == "start":
		return {"id": id, "name": "Départ", "needs": "cat", "floor": "8d6bf0"}
	return {"id": id, "name": "Client", "needs": "", "floor": "ffa0cf"}


## The lines with the stations won: their walls, machines and signs, over the belt. Returns where each one is along x.
## Until foam is won there is only the slime line, from 0. Then the start is at 0; what both lines have is "foam_..."
## on the foam side. "press", where the customer waits, is the last.
func build_line(open: Dictionary) -> Dictionary:
	_empty()
	var where := {}
	var two: bool = open.has("moulds")
	if two:
		where.start = 0.0
		_station(shop("start"), 0)
	for line in LINES if two else {"slime": 0}:
		var x := STEP * int(two)
		for id in LINES[line] + ["press"]:
			if id != "press" and not open.has(id):
				continue
			var at := x if line == "slime" else -x
			where["foam_" + id if where.has(id) else id] = at
			_station(shop(id), at)
			x += STEP
	return where


func _station(s: Dictionary, x: float) -> void:
	var c := Color(s.floor)
	var g := Node3D.new()
	g.position.x = x
	add_child(g)
	_in = g
	if s.id == "start":
		_start()
		bake(g)
		return
	box(Vector3(STEP - .1, 9, .3), Vector3(0, 3.4, -4.6), c.lerp(Color.WHITE, .12), .6, .06)
	box(Vector3(STEP - .1, .9, .4), Vector3(0, .1, -4.45), c.darkened(.15), .6, .06)
	tube(.16, .16, 9, Vector3(-STEP / 2, 3.4, -4.3), CREAM)
	if s.id == "press":
		_jars()
		return
	_sign(s, Vector3(0, 5.3, -4.1))
	if s.id != "wax":
		var m := Node3D.new()
		m.position = Vector3(0, -.15, -3.3)
		m.rotation.y = 0.0 if s.id in ["glitter", "charms", "moulds", "paint"] else PI / 2 if s.id == "dumplings" else -PI / 2
		g.add_child(m)
		_in = m
		call("_" + s.id)
	bake(g)


## Where the two lines begin: foam goes to the left, slime to the right.
func _start() -> void:
	for x in [-1, 1]:
		var c := Color(shop("moulds" if x < 0 else "vats").floor)
		var half := STEP / 2
		box(Vector3(half, 9, .3), Vector3(x * half / 2, 3.4, -4.6), c.lerp(Color.WHITE, .12), .6, .06)
		box(Vector3(half, .9, .4), Vector3(x * half / 2, .1, -4.45), c.darkened(.15), .6, .06)
		# an arrow of lights towards the line
		for k in 3:
			for y in [-1, 1]:
				var a := box(Vector3(.62, .2, .14), Vector3(x * (.95 + k * .62), 3.75 + y * .19, -4.3), Color.WHITE if k == 1 else Color("ffe45c"), .3, .06)
				a.rotation.z = -x * y * .75
	tube(.16, .16, 9, Vector3(0, 3.4, -4.3), CREAM)
	# foam in its can, and what it makes
	tube(.42, .42, 1.5, Vector3(-2.3, .9, -2.9), Color("ff9a4d"), .25)
	tube(.43, .43, .3, Vector3(-2.3, .9, -2.9), Color.WHITE, .3)
	tube(.16, .4, .22, Vector3(-2.3, 1.75, -2.9), Color("dfe3ee"), .2)
	box(Vector3(.3, .3, .5), Vector3(-2.3, 1.98, -2.78), Color("12bdb5"), .3, .1)
	for b in [[-1.55, .3, .34], [-1.15, .26, .27], [-1.4, .62, .26]]:
		ball(b[2], Vector3(b[0], b[1], -2.7), Color("fffaf3"), Vector3(1.1, .85, 1), .8)
	squishy(Game.plain({}, "cat", "orange"), Vector3(-1.45, 0, 0), .8, .2)
	# slime in its tank
	tube(.55, .6, .4, Vector3(2.2, .3, -2.9), Color("8d6bf0"))
	tube(.5, .5, 1.1, Vector3(2.2, 1.0, -2.9), Color("ff7fb6"), .15)
	tube(.56, .56, .14, Vector3(2.2, 1.65, -2.9), Color("ffe45c"))
	ball(.3, Vector3(2.2, 1.7, -2.9), Color("ffe45c"), Vector3(1, .5, 1))
	ball(.42, Vector3(1.25, .26, -2.7), Color("ff7fb6"), Vector3(1.2, .5, 1), .1)
	squishy(Game.plain({}), Vector3(1.45, 0, 0), .8, -.2)


## Shelves of finished slimes, behind the customer.
func _jars() -> void:
	var hexes := Rules.COLORS.keys()
	for r in 2:
		box(Vector3(STEP - .4, .12, .9), Vector3(0, 2.5 + r * 1.75, -4.0), Color.WHITE, .5, .04)
		for i in 7:
			var at := Vector3(-2.7 + i * .9, 2.87 + r * 1.75, -3.95)
			tube(.3, .28, .62, at, Rules.color(hexes[(i * 3 + r * 2) % 7]), .15)
			tube(.33, .33, .14, at + Vector3(0, .37, 0), Color("ffe45c") if i % 2 else Color.WHITE)


func _empty() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_in = self


## The shop alone, seen from above.
func build_shop() -> void:
	_empty()
	box(Vector3(14.4, .5, 8.6), Vector3(0, -.3, 7.9), Color("7a5bd0"), .7, .2)
	box(Vector3(13.4, .14, 3.4), Vector3(0, .02, 5.9), Color("fff6ee"), .7, .06)
	box(Vector3(24, 9, .3), Vector3(0, 4.5, 4.1), Color("ff9ccb"))
	for i in 12:
		box(Vector3(.9, 9, .04), Vector3(-11 + i * 2, 4.5, 4.27), Color("ffaad4"), .7, .02)
	var hexes := Rules.COLORS.keys()
	for r in 2:
		box(Vector3(9.4, .14, .8), Vector3(0, 4.3 + r * 1.9, 4.6), Color.WHITE, .5, .04)
		for i in 9:
			var at := Vector3(-4.0 + i, 4.74 + r * 1.9, 4.65)
			tube(.34, .3, .72, at, Rules.color(hexes[(i * 3 + r * 2) % 7]), .15)
			tube(.37, .37, .15, at + Vector3(0, .42, 0), Color("ffe45c") if i % 2 else Color.WHITE)
	# the street
	box(Vector3(24, .3, 5), Vector3(0, -.35, 14.2), Color("d9a9cc"), .8, .05)
	for i in 9:
		box(Vector3(.05, .02, 4.6), Vector3(-9.6 + i * 2.4, -.19, 14.2), Color("c48db8"), .8, .01)
	box(Vector3(24, .3, .5), Vector3(0, -.3, 16.8), Color.WHITE, .7, .08)
	box(Vector3(24, .1, 14), Vector3(0, -.5, 24), Color("8d6bf0"), .9, .04)
	for i in 6:
		box(Vector3(1.5, .02, .3), Vector3(-7.5 + i * 3, -.44, 20.6), Color("c9b2f0"), .8, .01)
	for x in [-6.75, 6.75]:
		box(Vector3(.3, 1.6, 7.4), Vector3(x, .8, 7.8), Color("ff9ccb"))
		box(Vector3(.42, .16, 7.5), Vector3(x, 1.6, 7.8), CREAM)
	# the end of the line comes through the wall with what is ready
	box(Vector3(2.9, 1.9, .4), Vector3(4.4, 1.3, 4.15), Color("4b3a63"), .8, .1)
	box(Vector3(2.4, .5, 2.2), Vector3(4.4, .5, 5.2), Color("8d6bf0"), .5, .1)
	box(Vector3(2.0, .1, 2.2), Vector3(4.4, .78, 5.25), Color("4b3a63"), .8, .05)
	squishy(Game.plain({"color": "menthe"}), Vector3(4.4, .85, 5.3), .5)
	var sign_ := Node3D.new()
	sign_.position = Vector3(-1.4, 2.5, 4.4)
	sign_.rotation.x = -.5
	add_child(sign_)
	_in = sign_
	box(Vector3(6.6, 1.2, .16), Vector3.ZERO, Color.WHITE, .5, .1)
	words("Squishy Factory", Vector3(0, 0, .1), .72)
	_in = self
	_boutique()
	bake(self)
	_page = Looks.node(round_box(Vector3(.74, .03, .92), .015), Looks.plain(Color("fffdf6"), .7), Vector3(.37, 0, 0), true)
	_spine = Node3D.new()
	_spine.position = Vector3(4.1, 1.13, 9.0)
	_spine.rotation.x = .45
	var leaf := Node3D.new()
	leaf.add_child(_page)
	_spine.add_child(leaf)
	add_child(_spine)


var _page: Node3D
var _spine: Node3D
var _now := 0.0


## Someone turns the catalogue's pages.
func animate(dt: float, reading: bool) -> void:
	_now += dt
	var turn := fmod(_now, .62) / .5
	_spine.visible = reading and turn < 1
	_spine.get_child(0).rotation.z = lerpf(.16, PI - .16, smoothstep(0.0, 1.0, minf(turn, 1)))


## Melts every plain mesh under a node into a few big ones, or a phone would draw hundreds of things.
func bake(root: Node3D) -> void:
	var groups := {}
	for o in root.find_children("*", "MeshInstance3D", true, false):
		var m := o.material_override as StandardMaterial3D
		if m == null:
			continue
		var key := [snappedf(m.roughness, .15), snappedf(m.albedo_color.a, .05), o.cast_shadow]
		if not groups.has(key):
			groups[key] = {"st": SurfaceTool.new(), "colors": [], "m": m}
		var x := Transform3D.IDENTITY
		var n: Node = o
		while n != root:
			x = n.transform * x
			n = n.get_parent()
		groups[key].st.append_from(o.mesh, 0, x)
		groups[key].colors.append([o.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), m.albedo_color])
		o.get_parent().remove_child(o)
		o.free()
	for key in groups:
		var g: Dictionary = groups[key]
		var a: Array = g.st.commit_to_arrays()
		var all := PackedColorArray()
		for c in g.colors:
			var part := PackedColorArray()
			part.resize(c[0])
			part.fill(Color(c[1], 1))
			all.append_array(part)
		a[Mesh.ARRAY_COLOR] = all
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var m := Looks.plain(Color.WHITE, key[0], key[1])
		m.vertex_color_use_as_albedo = true
		var o := Looks.node(mesh, m)
		o.cast_shadow = key[2]
		root.add_child(o)


func _low(at: Vector3, s: Vector2, c := Color("ffb4d8")) -> void:
	box(Vector3(s.x, LOW, s.y), at + Vector3(0, LOW / 2, 0), c)
	box(Vector3(s.x + .08, .12, s.y + .1), at + Vector3(0, LOW, 0), CREAM)


## A station's big sign: its emblem in a white round, then its name.
func _sign(s: Dictionary, at: Vector3) -> void:
	var g := Node3D.new()
	var w := 5.4
	g.position = at
	_in.add_child(g)
	var was := _in
	_in = g
	box(Vector3(w + .2, 1.6, .14), Vector3(0, 0, -.04), CREAM, .5, .07)
	box(Vector3(w, 1.4, .2), Vector3.ZERO, Color(s.floor).darkened(.12), .5, .1)
	var x := -w / 2 + .8
	tube(.6, .6, .1, Vector3(x, 0, .1), Color.WHITE).rotation.x = PI / 2
	var e := Node3D.new()
	e.position = Vector3(x, 0, .2)
	e.scale = Vector3.ONE * 1.35
	g.add_child(e)
	_in = e
	_emblem(s.id)
	_in = g
	words(s.name, Vector3(.65, 0, .13), minf(.95, (w - 1.9) / (.53 * s.name.length())), INK if s.id in ["colors", "wax", "dumplings"] else Color.WHITE)
	_in = was


## A little picture of what one does there, flat, about .6 wide.
func _emblem(id: String) -> void:
	match id:
		"vats":
			tube(.2, .2, .34, Vector3(0, -.05, 0), Color("ff4f9d"), .2)
			tube(.24, .24, .1, Vector3(0, .17, 0), Color("ffc400"))
			ball(.07, Vector3(-.08, .02, .18), Color.WHITE)
		"colors":
			for i in 3:
				ball(.15, Vector3(cos(TAU * i / 3 + PI / 2), sin(TAU * i / 3 + PI / 2), 0) * .17, Color(["ff3d5a", "2f8dff", "ffc400"][i]), Vector3(1, 1, .5))
		"mixer":
			for a in [[.3, 0, PI], [.2, PI, TAU], [.1, 0, PI]]:
				var o := Looks.node(Looks.arc(a[0], .05, a[1], a[2]), Looks.plain(Color("ff4f9d") if a[0] != .2 else Color("12bdb5"), .4), Vector3(-.1 if a[0] == .2 else 0.0, 0, 0))
				_in.add_child(o)
		"glitter":
			for k in [[Vector3(-.06, -.04, 0), .3], [Vector3(.2, .2, 0), .14]]:
				ball(k[1], k[0], Color("ffc400"), Vector3(.22, 1, .3))
				ball(k[1], k[0], Color("ffc400"), Vector3(1, .22, .3))
				ball(k[1] * .42, k[0], Color("ffc400"), Vector3(1, 1, .5))
		"moulds": _cat(Vector3(0, -.24, 0), Color("ff9a4d"), .78)
		"charms":
			for x in [-1, 1]:
				ball(.17, Vector3(x * .17, 0, 0), Color("f2557f"), Vector3(1, .85, .5)).rotation.z = x * .4
			ball(.09, Vector3(0, 0, .06), Color("c2185b"))
		"paint":
			tube(.05, .05, .34, Vector3(.1, .1, 0), Color("c98f5a")).rotation.z = -.8
			ball(.1, Vector3(-.1, -.08, 0), Color("ff3d5a"), Vector3(1, 1.5, 1)).rotation.z = -.8
			ball(.07, Vector3(.16, -.17, 0), Color("ffc400"))
		"dumplings":
			ball(.29, Vector3(0, -.06, 0), Color("f6cf98"), Vector3(1.05, .72, .5))
			for i in 5:
				ball(.075, Vector3((i - 2) * .115, .13 - absf(i - 2) * .035, .02), Color("e6a45a"))
			for x in [-1, 1]:
				ball(.035, Vector3(x * .1, -.07, .15), INK)
		"wax":
			tube(.13, .15, .3, Vector3(0, -.14, 0), Color("ffe2a0"))
			ball(.11, Vector3(0, .13, 0), Color("ff8a1f"), Vector3(.8, 1.4, .8))
			ball(.05, Vector3(0, .1, .09), Color("ffe45c"), Vector3(1, 1.5, 1))
		"gel":
			ball(.19, Vector3(0, -.07, 0), Color("3b9bff"))
			tube(0, .165, .28, Vector3(0, .16, 0), Color("3b9bff"))
			ball(.05, Vector3(-.07, -.03, .18), Color.WHITE)


# ---- the machines ----

func _bench(size: Vector3, at: Vector3, top: Color, legs := CREAM) -> void:
	box(Vector3(size.x - .12, size.y - .1, size.z - .12), at + Vector3(0, size.y / 2, 0), legs)
	box(Vector3(size.x, .14, size.z), at + Vector3(0, size.y, 0), top, .4)


## Three glass tanks of slime, fed by pipes, over a trough.
func _vats() -> void:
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
func _colors() -> void:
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
func _mixer() -> void:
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
func _glitter() -> void:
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
func _moulds() -> void:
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


## An easel with a portrait, pots of paint and brushes.
func _paint() -> void:
	_bench(Vector3(3.6, .7, .9), Vector3(0, .05, -.5), Color.WHITE, Color("6f9bff"))
	for x in [-.75, .75]:
		tube(.06, .06, 2.4, Vector3(x, 1.6, -1.05), Color("c98f5a")).rotation.x = -.12
	box(Vector3(1.9, 1.5, .12), Vector3(0, 1.75, -.92), CREAM, .7, .05).rotation.x = -.12
	ball(.5, Vector3(0, 1.75, -.86), Color("ff9ccb"), Vector3(1.15, .95, .12), .7)
	for x in [-1, 1]:
		ball(.07, Vector3(x * .2, 1.8, -.76), INK)
		ball(.09, Vector3(x * .36, 1.64, -.77), Color("ff5f8f"), Vector3(1.2, .8, .4))
	_in.add_child(Looks.node(Looks.arc(.1, .03, PI, TAU, 14, 8), Looks.plain(INK), Vector3(0, 1.7, -.77)))
	for i in 5:
		var x := -1.45 + i * .72
		var c := Color(["ff3d5a", "ffc400", "2f8dff", "3a0f3d", "ffffff"][i])
		tube(.24, .2, .34, Vector3(x, .95, -.35), Color.WHITE, .3)
		tube(.2, .2, .04, Vector3(x, 1.12, -.35), c, .1)
		var b := tube(.035, .035, .6, Vector3(x + .1, 1.35, -.38), Color("c98f5a"))
		b.rotation.z = -.35


## A cabinet of little drawers, trays of gems, bows and hearts.
func _charms() -> void:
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
func _dumplings() -> void:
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
func _wax() -> void:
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
func _gel() -> void:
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


# ---- the shop ----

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
