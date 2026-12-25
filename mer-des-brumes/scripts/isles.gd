class_name Isles
extends RefCounted
## What stands and lives on the islands (2026-12-12): ports of the three kinds of ships
## (a pirate den, a royal fort, a merchants' trading post), watchtowers, windmills, old forts
## and lighthouses, and animals (goats, crabs, turtles, parrots). Decoration only: nothing
## here fires or blocks; ships of a port's kind sail out of it (Game.spawn_enemy).
## Island frame: (cos a, sin a) * d in (x, z); the grass top is near y = 2.6, the beach 1.45.

const GRASS_Y := 2.62
const BEACH_Y := 1.45
const STONE := Color8(0xc4, 0xc8, 0xd4)
const STONE_D := Color8(0x94, 0x9a, 0xb0)
const WOOD := Color8(0x6b, 0x50, 0x38)
const PLANK := Color8(0x8c, 0x6a, 0x48)
const FLAGS := {
	"pirate": [Color8(0x22, 0x22, 0x24), Color8(0xf0, 0xec, 0xe2)],
	"corsaire": [Color8(0xf6, 0xf3, 0xea), Color8(0xd2, 0xa8, 0x48)],
	"marchand": [Color8(0x3f, 0x74, 0x5c), Color8(0xe0, 0xb4, 0x5a)],
	"tour": [Color8(0x34, 0x5a, 0x9a), Color8(0xf6, 0xf3, 0xea)],
}


## The node with everything that stands on island `isl` (in the island's frame). Its meta:
## "animals" (nodes Isles.animate moves), "flags" (flag materials), "spin" (windmill sails).
static func dress(isl: Dictionary, home := false) -> Node3D:
	var g := Node3D.new()
	g.name = "Dress"
	var r: float = isl.r
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(isl.x) * 37 + absf(isl.z) * 91 + r * 13)
	var b := Models.Builder.new()
	var gl := Models.Builder.new()
	var flags := []
	var spin := []
	var pa: float = isl.get("pa", 0.0)
	var kind: String = isl.get("port", "")
	if kind != "" and not home:
		_jetty(b, r, pa)
		match kind:
			"pirate":
				_pirate_den(b, gl, r, pa, rng)
			"corsaire":
				_royal_fort(b, r, pa)
			"marchand":
				_trading_post(b, r, pa, rng)
		var fp := _pt(pa + 0.35, r * 0.62, GRASS_Y)
		flags.append(_flag(g, b, fp, 5.5, kind))
	var deco: String = isl.get("deco", "")
	var da: float = isl.get("da", pa + PI)
	var dd: float = {"phare": 0.78, "fort": 0.5}.get(deco, 0.56)
	g.set_meta("spot", _pt(pa, r * 0.4, 0) if kind != "" else _pt(da, r * dd, 0))
	match deco:
		"tour":
			var p := _pt(da, r * dd, GRASS_Y)
			_tower(b, p)
			flags.append(_flag(g, b, p + Vector3(0, 6.4, 0), 1.6, "tour"))
		"moulin":
			spin.append(_windmill(g, b, _pt(da, r * dd, GRASS_Y), da))
		"fort":
			_old_fort(b, _pt(da, r * dd, GRASS_Y), rng)
		"phare":
			_lighthouse(b, gl, _pt(da, r * dd, BEACH_Y))
	# flowers in the grass
	var flower := [Color8(0xe8, 0x6a, 0x8a), Color8(0xf0, 0xd8, 0x5a), Color8(0xf4, 0xf0, 0xe6), Color8(0xb0, 0x7a, 0xd8)]
	for i in int(r * 1.2):
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(0.1, 0.58)
		if kind != "" and absf(wrapf(a - pa, -PI, PI)) < 0.9:
			continue
		var p := _pt(a, d, Models.ground_y(d, r, home) + 0.08)
		b.prim(Models.ball(0.2, 5, 3), Models.at(p.x, p.y, p.z), flower[i % flower.size()])
	if b.n > 0:
		g.add_child(Models.instance(b.commit()))
	if gl.n > 0:
		g.add_child(Models.instance(gl.commit(), Models.glow_mat(), false))
	# animals
	var animals := []
	if not home:
		for i in maxi(1, int(r / 5.0)):
			var a := rng.randf() * TAU
			if kind != "" and absf(wrapf(a - pa, -PI, PI)) < 1.0:
				a += PI
			animals.append(_add_animal(g, goat(), _pt(a, r * rng.randf_range(0.48, 0.56), GRASS_Y), "goat", rng))
		for i in 2 + rng.randi() % 3:
			animals.append(_add_animal(g, crab(), _pt(rng.randf() * TAU, r * 0.86, BEACH_Y - 0.05), "crab", rng))
		if rng.randf() < 0.7:
			animals.append(_add_animal(g, turtle(), _pt(rng.randf() * TAU, r * 0.84, BEACH_Y - 0.05), "turtle", rng))
		if r > 11:
			for i in 2:
				animals.append(_add_animal(g, parrot(i), Vector3(0, 7.5 + i * 1.5, 0), "parrot", rng))
	g.set_meta("animals", animals)
	g.set_meta("flags", flags)
	g.set_meta("spin", spin)
	return g


static func _pt(a: float, d: float, y: float) -> Vector3:
	return Vector3(cos(a) * d, y, sin(a) * d)


## Yaw that turns a model's +z toward direction a (in the island frame).
static func _yaw(a: float) -> float:
	return atan2(cos(a), sin(a))


# ---------------------------------------------------------------- ports

static func _jetty(b: Models.Builder, r: float, pa: float) -> void:
	var y := _yaw(pa)
	var d := r * 0.8
	var i := 0
	while d < r + 8.0:
		var p := _pt(pa, d, 1.1)
		b.prim(Models.box(2.8, 0.25, 1.5), Models.at(p.x, p.y, p.z, Vector3(0, y, 0)), PLANK.darkened(0.06 * (i % 2)))
		if i % 3 == 1:
			for sd in [-1.3, 1.3]:
				var q: Vector3 = p + Vector3(cos(pa + PI / 2), 0, sin(pa + PI / 2)) * sd
				b.prim(Models.cyl(0.17, 0.17, 2.6, 5), Models.at(q.x, 0.2, q.z), WOOD)
		d += 1.55
		i += 1


## Ragged shacks with dark roofs, barrels, a fire, a skull on a pike.
static func _pirate_den(b: Models.Builder, gl: Models.Builder, r: float, pa: float, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var a := pa + (k - 1) * 0.5
		var p := _pt(a, r * 0.5, GRASS_Y)
		var yy := _yaw(a) + rng.randf_range(-0.3, 0.3)
		b.prim(Models.box(2.6, 1.7, 2.2), Models.at(p.x, p.y + 0.85, p.z, Vector3(0, yy, 0.04)), Color8(0x6a, 0x58, 0x46))
		b.prim(Models.cyl(0.0, 2.1, 1.3, 4), Models.at(p.x, p.y + 2.3, p.z, Vector3(0.06, yy + PI / 4, 0)), Color8(0x3a, 0x32, 0x2c))
		b.prim(Models.box(0.6, 1.0, 0.08), Models.at(p.x + cos(a) * 1.12, p.y + 0.5, p.z + sin(a) * 1.12, Vector3(0, yy, 0)), Color8(0x2a, 0x22, 0x1c))
	for k in 5:
		var p := _pt(pa + 0.55 + k * 0.08, r * 0.78, BEACH_Y)
		b.prim(Models.cyl(0.3, 0.3, 0.7, 7), Models.at(p.x, p.y + 0.35, p.z), Color8(0x8a, 0x5e, 0x36))
	var f := _pt(pa - 0.6, r * 0.62, GRASS_Y)
	for k in 6:
		b.prim(Models.box(0.12, 0.12, 0.9), Models.at(f.x, f.y + 0.1, f.z, Vector3(0, k * PI / 3, 0)), WOOD)
	gl.prim(Models.cyl(0.0, 0.45, 0.9, 5), Models.at(f.x, f.y + 0.5, f.z), Color8(0xff, 0x9a, 0x3a))
	var s := _pt(pa - 0.25, r * 0.7, GRASS_Y)
	b.prim(Models.cyl(0.06, 0.06, 2.4, 4), Models.at(s.x, s.y + 1.2, s.z), WOOD)
	b.prim(Models.ball(0.28, 6, 4), Models.at(s.x, s.y + 2.5, s.z), Color8(0xee, 0xea, 0xdc))


## A square stone fort with corner towers and guns looking out to sea (they never fire).
static func _royal_fort(b: Models.Builder, r: float, pa: float) -> void:
	var c := _pt(pa, r * 0.42, GRASS_Y)
	var yy := _yaw(pa)
	var bas := Basis(Vector3.UP, yy)
	var hw := 3.6
	b.prim(Models.box(hw * 2, 0.3, hw * 2), Models.at(c.x, c.y + 0.1, c.z, Vector3(0, yy, 0)), STONE_D)
	for side in 4:
		var n := bas * Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		var mid := c + n * hw
		b.prim(Models.box(hw * 2, 1.8, 0.6), Models.at(mid.x, c.y + 0.9, mid.z, Vector3(0, yy + side * PI / 2, 0)), STONE)
		for k in 5:
			var t := bas * Vector3(-hw + 0.8 + k * 1.6, 0, 0).rotated(Vector3.UP, side * PI / 2)
			var q := mid + t
			b.prim(Models.box(0.6, 0.4, 0.62), Models.at(q.x, c.y + 2.0, q.z, Vector3(0, yy + side * PI / 2, 0)), STONE.lightened(0.05))
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			var q := c + bas * Vector3(cx * hw, 0, cz * hw)
			b.prim(Models.cyl(1.0, 1.15, 3.0, 8), Models.at(q.x, c.y + 1.5, q.z), STONE)
			b.prim(Models.cyl(0.0, 1.25, 1.1, 8), Models.at(q.x, c.y + 3.55, q.z), Color8(0x34, 0x4a, 0x7a))
	# the keep and its guns facing the sea
	b.prim(Models.box(2.6, 3.2, 2.6), Models.at(c.x, c.y + 1.6, c.z, Vector3(0, yy, 0)), STONE.darkened(0.05))
	b.prim(Models.cyl(0.0, 2.2, 1.4, 4), Models.at(c.x, c.y + 3.9, c.z, Vector3(0, yy + PI / 4, 0)), Color8(0x34, 0x4a, 0x7a))
	for k in 3:
		var q := c + bas * Vector3(-1.6 + k * 1.6, 0, hw + 0.4)
		b.prim(Models.cyl(0.13, 0.17, 1.0, 6), Models.at(q.x, c.y + 1.6, q.z, Vector3(PI / 2, yy, 0)), Models.IRON)


## Warehouses, market stalls under striped awnings, crates on the quay, a crane.
static func _trading_post(b: Models.Builder, r: float, pa: float, rng: RandomNumberGenerator) -> void:
	var awn := [Color8(0xc8, 0x5a, 0x3a), Color8(0x3f, 0x74, 0x5c), Color8(0xd8, 0xa8, 0x48), Color8(0x4a, 0x6a, 0x9a)]
	for k in 2:
		var a := pa + (k * 2 - 1) * 0.42
		var p := _pt(a, r * 0.48, GRASS_Y)
		var yy := _yaw(a)
		b.prim(Models.box(4.2, 2.2, 2.6), Models.at(p.x, p.y + 1.1, p.z, Vector3(0, yy + PI / 2, 0)), Color8(0xd8, 0xc8, 0xa8))
		var bw := Basis(Vector3.UP, yy + PI / 2)
		for sd in [-1, 1]:
			var q: Vector3 = p + bw * Vector3(0, 2.55, sd * 0.68)
			b.prim(Models.box(4.5, 0.2, 1.75), Models.at(q.x, q.y, q.z, Vector3(sd * 0.55, yy + PI / 2, 0)), Color8(0x9a, 0x4a, 0x34).darkened(0.08 * (sd + 1)))
		b.prim(Models.box(1.2, 1.4, 0.1), Models.at(p.x + cos(a) * 1.32, p.y + 0.7, p.z + sin(a) * 1.32, Vector3(0, yy, 0)), Color8(0x4a, 0x36, 0x28))
	for k in 4:
		var a := pa + (k - 1.5) * 0.22
		var p := _pt(a, r * 0.66, GRASS_Y)
		var yy := _yaw(a)
		for cx in [-0.6, 0.6]:
			for cz in [-0.5, 0.5]:
				var q := p + Basis(Vector3.UP, yy) * Vector3(cx, 0, cz)
				b.prim(Models.box(0.08, 1.4, 0.08), Models.at(q.x, q.y + 0.7, q.z), WOOD)
		b.prim(Models.box(1.5, 0.1, 1.3), Models.at(p.x, p.y + 1.45, p.z, Vector3(0.25, yy, 0)), awn[k % awn.size()])
		b.prim(Models.box(1.2, 0.5, 0.6), Models.at(p.x, p.y + 0.4, p.z, Vector3(0, yy, 0)), PLANK)
		b.prim(Models.ball(0.16, 5, 3), Models.at(p.x, p.y + 0.75, p.z), [Color8(0xe0, 0x8a, 0x3a), Color8(0xc8, 0x3a, 0x3a), Color8(0xe8, 0xd0, 0x5a)][k % 3])
	for k in 6:
		var p := _pt(pa + rng.randf_range(-0.12, 0.12), r * 0.86 + k * 0.9, 1.25)
		b.prim(Models.box(0.8, 0.7, 0.8), Models.at(p.x + rng.randf_range(-0.6, 0.6), p.y + 0.35, p.z, Vector3(0, rng.randf() * 3, 0)), Color8(0x9a, 0x74, 0x48).darkened(0.08 * (k % 2)))
	var cr := _pt(pa - 0.18, r * 0.9, 1.25)
	b.prim(Models.box(0.3, 4.0, 0.3), Models.at(cr.x, cr.y + 2.0, cr.z), WOOD)
	var tip := cr + Vector3(cos(pa) * 2.6, 4.1, sin(pa) * 2.6)
	Models.beam(b, cr + Vector3(0, 3.9, 0), tip, 0.2, WOOD)
	Models.beam(b, tip, tip - Vector3(0, 2.2, 0), 0.04, Color8(0x4a, 0x3c, 0x2e))
	b.prim(Models.box(0.6, 0.5, 0.6), Models.at(tip.x, tip.y - 2.4, tip.z), Color8(0x9a, 0x74, 0x48))


## A flagpole and a waving flag of `kind`'s colours; returns the flag's material.
static func _flag(g: Node3D, b: Models.Builder, p: Vector3, h: float, kind: String) -> ShaderMaterial:
	b.prim(Models.cyl(0.08, 0.11, h, 5), Models.at(p.x, p.y + h / 2, p.z), WOOD)
	var fm := ShaderMaterial.new()
	fm.shader = Models.flag_shader()
	var cols: Array = FLAGS[kind]
	var f := Models.instance(Models.flag_mesh(cols[0], cols[1]), fm, false)
	f.position = p + Vector3(0, h - 0.1, 0)
	f.scale = Vector3.ONE * (3.0 if h > 3 else 1.6)
	g.add_child(f)
	return fm


# ---------------------------------------------------------------- landmarks

static func _tower(b: Models.Builder, p: Vector3) -> void:
	b.prim(Models.cyl(1.2, 1.5, 5.5, 8), Models.at(p.x, p.y + 2.75, p.z), STONE)
	b.prim(Models.cyl(1.55, 1.55, 0.5, 8), Models.at(p.x, p.y + 5.6, p.z), STONE_D)
	for k in 8:
		var a := k * TAU / 8
		b.prim(Models.box(0.5, 0.5, 0.4), Models.at(p.x + cos(a) * 1.4, p.y + 6.1, p.z + sin(a) * 1.4, Vector3(0, -a, 0)), STONE)
	b.prim(Models.box(0.5, 0.9, 0.1), Models.at(p.x, p.y + 0.45, p.z + 1.45), Color8(0x4a, 0x36, 0x28))
	for k in 3:
		var a := k * 2.1
		b.prim(Models.box(0.25, 0.5, 0.1), Models.at(p.x + cos(a) * 1.3, p.y + 3.5, p.z + sin(a) * 1.3, Vector3(0, -a + PI / 2, 0)), Color8(0x2a, 0x2a, 0x2c))


## A windmill: a stone body, a roof cap and four sails on a hub that turns (returned).
static func _windmill(g: Node3D, b: Models.Builder, p: Vector3, a: float) -> Node3D:
	b.prim(Models.cyl(1.0, 1.5, 4.2, 8), Models.at(p.x, p.y + 2.1, p.z), Color8(0xe4, 0xdc, 0xc8))
	b.prim(Models.cyl(0.0, 1.3, 1.4, 8), Models.at(p.x, p.y + 4.9, p.z), Color8(0x7a, 0x45, 0x36))
	b.prim(Models.box(0.6, 1.0, 0.1), Models.at(p.x + cos(a) * 1.4, p.y + 0.5, p.z + sin(a) * 1.4, Vector3(0, _yaw(a), 0)), Color8(0x4a, 0x36, 0x28))
	var hub := Node3D.new()
	hub.position = p + Vector3(cos(a) * 1.25, 4.0, sin(a) * 1.25)
	hub.rotation.y = _yaw(a)
	var sb := Models.Builder.new()
	sb.prim(Models.cyl(0.18, 0.18, 0.4, 6), Models.at(0, 0, 0, Vector3(PI / 2, 0, 0)), WOOD)
	for k in 4:
		var rot := Vector3(0, 0, k * PI / 2)
		var bas := Basis.from_euler(rot)
		sb.prim(Models.box(0.12, 3.2, 0.08), Transform3D(bas, bas * Vector3(0, 1.6, 0.1)), WOOD)
		sb.prim(Models.box(0.7, 2.4, 0.04), Transform3D(bas, bas * Vector3(0.42, 1.9, 0.12)), Color8(0xee, 0xe6, 0xd2))
	hub.add_child(Models.instance(sb.commit(), Models.mat(true)))
	g.add_child(hub)
	return hub


## An old fort in ruins: broken walls in a ring, a fallen gun.
static func _old_fort(b: Models.Builder, p: Vector3, rng: RandomNumberGenerator) -> void:
	for k in 8:
		if k == 3:
			continue
		var a := k * TAU / 8
		var h := rng.randf_range(0.6, 2.2)
		b.prim(Models.box(2.6, h, 0.7), Models.at(p.x + cos(a) * 3.2, p.y + h / 2, p.z + sin(a) * 3.2, Vector3(0, -a + PI / 2, 0)), STONE.darkened(rng.randf() * 0.12))
	b.prim(Models.cyl(1.1, 1.3, 2.6, 7), Models.at(p.x, p.y + 1.3, p.z), STONE_D)
	b.prim(Models.cyl(0.13, 0.17, 1.1, 6), Models.at(p.x + 1.8, p.y + 0.2, p.z - 1.0, Vector3(PI / 2, 0.7, 0.2)), Models.IRON)


static func _lighthouse(b: Models.Builder, gl: Models.Builder, p: Vector3) -> void:
	b.prim(Models.cyl(0.9, 1.3, 7.0, 8), Models.at(p.x, p.y + 3.5, p.z), Color8(0xee, 0xea, 0xe0))
	for k in 3:
		var yk := 1.5 + k * 2.2
		var rk := 1.3 - 0.4 * yk / 7.0 + 0.06
		b.prim(Models.cyl(rk - 0.05, rk + 0.03, 0.7, 8), Models.at(p.x, p.y + yk, p.z), Color8(0xb4, 0x53, 0x2f))
	b.prim(Models.cyl(1.2, 1.2, 0.25, 8), Models.at(p.x, p.y + 7.1, p.z), Color8(0x3a, 0x3c, 0x3e))
	b.prim(Models.cyl(0.0, 1.0, 1.0, 8), Models.at(p.x, p.y + 8.6, p.z), Color8(0x3a, 0x3c, 0x3e))
	gl.prim(Models.ball(0.6, 6, 3), Models.at(p.x, p.y + 7.7, p.z), Color8(0xff, 0xe0, 0x9a))


# ---------------------------------------------------------------- animals

static func _add_animal(g: Node3D, n: Node3D, p: Vector3, kind: String, rng: RandomNumberGenerator) -> Node3D:
	n.position = p
	n.rotation.y = rng.randf() * TAU
	n.set_meta("kind", kind)
	n.set_meta("home", p)
	n.set_meta("ph", rng.randf() * TAU)
	n.set_meta("yaw", n.rotation.y)
	g.add_child(n)
	return n


## A goat: white body on four legs, a head (pivot "Head") that grazes, small horns.
static func goat() -> Node3D:
	var g := Node3D.new()
	var b := Models.Builder.new()
	var wool := Color8(0xee, 0xea, 0xe0)
	b.prim(Models.box(0.5, 0.45, 0.95), Models.at(0, 0.7, 0), wool)
	for cx in [-0.17, 0.17]:
		for cz in [-0.33, 0.33]:
			b.prim(Models.box(0.1, 0.48, 0.1), Models.at(cx, 0.24, cz), Color8(0x5a, 0x4a, 0x3c))
	b.prim(Models.box(0.08, 0.2, 0.08), Models.at(0, 0.95, -0.48, Vector3(-0.6, 0, 0)), wool)
	g.add_child(Models.instance(b.commit(), null, false))
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.85, 0.42)
	var hb := Models.Builder.new()
	hb.prim(Models.box(0.26, 0.28, 0.4), Models.at(0, 0.05, 0.2), wool)
	hb.prim(Models.box(0.1, 0.16, 0.06), Models.at(0, -0.14, 0.34), Color8(0xd8, 0xd2, 0xc4))
	for sx in [-1, 1]:
		hb.prim(Models.cyl(0.0, 0.05, 0.3, 4), Models.at(sx * 0.08, 0.28, 0.08, Vector3(-0.6, 0, sx * 0.2)), Color8(0x6a, 0x5a, 0x48))
		hb.prim(Models.box(0.04, 0.04, 0.04), Models.at(sx * 0.1, 0.1, 0.36), Color8(0x1a, 0x18, 0x18))
	head.add_child(Models.instance(hb.commit(), null, false))
	g.add_child(head)
	g.scale = Vector3.ONE * 1.5
	return g


## A red crab with two claws: it scuttles sideways on the beach.
static func crab() -> Node3D:
	var g := Node3D.new()
	var b := Models.Builder.new()
	var red := Color8(0xd0, 0x4a, 0x2e)
	b.prim(Models.ball(0.32, 6, 3), Models.at(0, 0.18, 0, Vector3.ZERO, Vector3(1.2, 0.5, 0.9)), red)
	for sx in [-1, 1]:
		b.prim(Models.ball(0.13, 5, 3), Models.at(sx * 0.3, 0.2, 0.32), red.lightened(0.1))
		b.prim(Models.box(0.05, 0.12, 0.05), Models.at(sx * 0.1, 0.34, 0.2), red)
		b.prim(Models.ball(0.04, 4, 2), Models.at(sx * 0.1, 0.42, 0.2), Color8(0x1a, 0x18, 0x18))
		for k in 3:
			b.prim(Models.box(0.3, 0.04, 0.04), Models.at(sx * 0.42, 0.1, -0.15 + k * 0.14, Vector3(0, 0, sx * -0.5)), red.darkened(0.15))
	g.add_child(Models.instance(b.commit(), null, false))
	g.scale = Vector3.ONE * 1.4
	return g


## A sea turtle crawling slowly up and down the beach.
static func turtle() -> Node3D:
	var g := Node3D.new()
	var b := Models.Builder.new()
	b.prim(Models.ball(0.55, 7, 3), Models.at(0, 0.15, 0, Vector3.ZERO, Vector3(1, 0.45, 1.2)), Color8(0x5a, 0x7a, 0x4a))
	b.prim(Models.ball(0.18, 5, 3), Models.at(0, 0.18, 0.72), Color8(0x8a, 0xa0, 0x6a))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.prim(Models.box(0.35, 0.05, 0.16), Models.at(sx * 0.5, 0.08, sz * 0.4, Vector3(0, sx * sz * 0.5, 0)), Color8(0x8a, 0xa0, 0x6a))
	g.add_child(Models.instance(b.commit(), null, false))
	g.scale = Vector3.ONE * 1.3
	return g


## A parrot: a bright bird with wings that flap (pivots "L" and "R"), like the gulls.
static func parrot(i: int) -> Node3D:
	var cols: Array = [[Color8(0xd8, 0x3a, 0x2e), Color8(0x3a, 0x6a, 0xc8), Color8(0xf0, 0xc8, 0x3a)],
		[Color8(0x3a, 0xa8, 0x5a), Color8(0xf0, 0xc8, 0x3a), Color8(0x3a, 0x6a, 0xc8)]][i % 2]
	var g := Node3D.new()
	var b := Models.Builder.new()
	b.prim(Models.cyl(0.12, 0.17, 0.7, 5), Models.at(0, 0, 0, Vector3(PI / 2, 0, 0)), cols[0])
	b.prim(Models.ball(0.15, 5, 3), Models.at(0, 0.08, 0.4), cols[0])
	b.prim(Models.cyl(0.0, 0.06, 0.16, 4), Models.at(0, 0.03, 0.56, Vector3(PI / 2 + 0.4, 0, 0)), Color8(0xe8, 0xe0, 0xc8))
	b.prim(Models.box(0.16, 0.03, 0.55), Models.at(0, -0.02, -0.55), cols[1])
	g.add_child(Models.instance(b.commit(), null, false))
	for sd in [-1, 1]:
		var w := Models.Builder.new()
		w.tri(Vector3.ZERO, Vector3(sd * 0.6, 0, 0.1), Vector3(sd * 0.6, 0, -0.22), cols[0])
		w.tri(Vector3(sd * 0.6, 0, 0.1), Vector3(sd * 1.0, 0, -0.12), Vector3(sd * 0.6, 0, -0.22), cols[1])
		w.tri(Vector3.ZERO, Vector3(sd * 0.6, 0, -0.22), Vector3(0, 0, -0.28), cols[2])
		var piv := Node3D.new()
		piv.name = "L" if sd < 0 else "R"
		piv.position = Vector3(sd * 0.1, 0.05, 0.05)
		piv.add_child(Models.instance(w.commit(), Models.mat(true), false))
		g.add_child(piv)
	g.scale = Vector3.ONE * 0.9
	return g


## Moves what lives on an island (its Dress node) and turns its windmill, at time t.
static func animate(dress: Node3D, t: float) -> void:
	for m in dress.get_meta("flags", []):
		m.set_shader_parameter("t", t)
	for hub: Node3D in dress.get_meta("spin", []):
		hub.rotation.z = t * 0.9
	for n: Node3D in dress.get_meta("animals", []):
		var ph: float = n.get_meta("ph")
		var home: Vector3 = n.get_meta("home")
		var yaw: float = n.get_meta("yaw")
		var tt := t + ph
		match str(n.get_meta("kind")):
			"goat":
				# grazes, then ambles a few steps and back
				var walk := sin(tt * 0.25)
				var head: Node3D = n.get_node("Head")
				if walk > 0.5:
					var k := sin(tt * 0.5) * 1.2
					n.position = home + Vector3(sin(yaw), 0, cos(yaw)) * k + Vector3(0, absf(sin(tt * 6.0)) * 0.06, 0)
					n.rotation.y = yaw if cos(tt * 0.5) > 0 else yaw + PI
					head.rotation.x = 0.0
				else:
					head.rotation.x = 0.7 + sin(tt * 3.0) * 0.15
			"crab":
				var k := sin(tt * 0.7)
				var side := Vector3(cos(yaw), 0, -sin(yaw))
				n.position = home + side * k * 1.6
				n.rotation.z = sin(tt * 14.0) * 0.08
			"turtle":
				var k := sin(tt * 0.12)
				n.position = home + Vector3(sin(yaw), 0, cos(yaw)) * k * 1.2
				n.rotation.y = yaw if cos(tt * 0.12) > 0 else yaw + PI
			"parrot":
				var a := tt * 0.6
				var rr := 6.0 + sin(ph) * 2.0
				n.position = Vector3(cos(a) * rr, home.y + sin(tt * 0.8) * 0.8, sin(a) * rr)
				var dir := Vector3(-sin(a), 0, cos(a))
				n.rotation = Vector3(0, atan2(dir.x, dir.z), -0.3)
				var flap := sin(tt * 9.0) * 0.6
				n.get_node("L").rotation.z = -flap
				n.get_node("R").rotation.z = flap
