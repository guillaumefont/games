class_name Stage
extends Node3D
## Two sets, one shown at a time, and the camera: the factory seen from above, and the close view of a
## workshop, a long counter with a place for the bowl, the board, the squishy to decorate, the wax and the
## customer. dress() gives the close view the colours and the machine of the workshop one is in.

const X := {"bowl": 0.0, "table": 9.0, "press": 18.0, "home": 18.0, "deco": 27.0, "wax": 36.0, "mould": 45.0, "floor": 0.0}
## p: camera, l: what it looks at, w and h: what must fit in the free part of the screen.
const VIEWS := {
	"bowl": {"p": Vector3(0, 5.6, 4.4), "l": Vector3(0, .45, 0), "w": 3.9, "h": 3.4},
	"table": {"p": Vector3(0, 6.6, 3.5), "l": Vector3(0, .1, 0), "w": 4.5, "h": 4.3},
	"deco": {"p": Vector3(0, 3, 6.2), "l": Vector3(0, .65, 0), "w": 3.5, "h": 2.9},
	"press": {"p": Vector3(0, 2.6, 6.8), "l": Vector3(0, 1.45, 0), "w": 4.0, "h": 4.1},
	"wax": {"p": Vector3(0, 4.6, 6.6), "l": Vector3(0, 1.25, 0), "w": 4.6, "h": 4.4},
	"mould": {"p": Vector3(0, 3.4, 6.6), "l": Vector3(0, 1.1, 0), "w": 3.8, "h": 3.6},
	"floor": {"p": Vector3(0, 30, 24), "l": Vector3(0, 0, 0), "w": 10.6, "h": 9.0},
	"home": {"p": Vector3(0, 1.9, 7), "l": Vector3(0, 1, 0), "w": 3.9, "h": 3.0},
}
const FOLK := [["12bdb5", "7a3b1f", "ffd9b8", "bun"], ["ffe45c", "2a1720", "c98a5e", "curls"], ["ef4d7f", "f0b040", "ffe2c8", "bob"],
	["4f8dff", "3a1f16", "8d5a3b", "cap"], ["8d6bf0", "d8562f", "ffd3b5", "tails"], ["ff9d2e", "e9e3ee", "f4c7a2", "bun"]]
static var studio: Sky

var cam := Camera3D.new()
var eye := Vector3(18, 2, 7)
var look := Vector3(18, 1, 0)
var px := 100.0               # screen points per unit at the place looked at
var cy := 300.0               # screen height of that place
var jump := true
var client: Node3D
var close := Node3D.new()      # the close view: whatever is worked on is added here
var floor_set := Node3D.new()  # the factory, the character and the customers
var factory := Factory.new()
var on_floor := false
var near := ""                 # floor: the workshop the camera flies to
var follow := Vector3.ZERO     # floor: the character, whom the camera follows
var _wall: StandardMaterial3D
var _counter: StandardMaterial3D
var _machine: Node3D
var _dressed := "-"
var _env: Environment
var _eyes := []
var _sun := DirectionalLight3D.new()


static func environment(ambient: float) -> Environment:
	if studio == null:
		studio = Sky.new()
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/studio.gdshader")
		studio.sky_material = m
		studio.radiance_size = Sky.RADIANCE_SIZE_128
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("ff9bca")
	e.sky = studio
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = ambient
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	return e


func _ready() -> void:
	var we := WorldEnvironment.new()
	_env = environment(.5)
	we.environment = _env
	add_child(we)
	_sun.light_color = Color("fff4e6")
	_sun.light_energy = .5
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.0
	_sun.shadow_opacity = .55
	_sun.shadow_normal_bias = 2.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun)
	add_child(close)
	floor_set.add_child(factory)
	add_child(floor_set)
	show_floor(false)
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.near = .5
	cam.far = 120
	_room()


func show_floor(on: bool) -> void:
	on_floor = on
	close.visible = not on
	floor_set.visible = on
	jump = true
	near = ""
	_env.background_color = Color("ff8fc4") if on else Color("ff9bca")
	_env.ambient_light_energy = .62 if on else .5
	_sun.directional_shadow_max_distance = 90 if on else 14
	_sun.look_at_from_position(Vector3(-5, 12, 7) if on else Vector3(-3, 7, 4), Vector3.ZERO)


## The close view of a workshop ("" for the shop): its colours, its machine in the back.
func dress(id: String) -> void:
	if id == _dressed:
		return
	_dressed = id
	if _machine:
		_machine.queue_free()
		_machine = null
	var c := Color(Factory.shop(id).floor) if id else Color("ffa0cf")
	_wall.albedo_color = c.lerp(Color.WHITE, .1)
	_counter.albedo_color = Color("8f6be6") if id in ["", "vats", "mixer", "charms", "dumplings"] else Color("e0609a")
	if id == "" or id == "wax":
		return
	_machine = Factory.machine(id)
	var back: bool = id in ["glitter", "charms", "moulds"]
	_machine.position = Vector3(X[{"dumplings": "table", "charms": "deco", "moulds": "mould"}.get(id, "bowl")], 0, -3.1)
	_machine.rotation.y = 0.0 if back else PI / 2 if id == "dumplings" else -PI / 2
	close.add_child(_machine)


func _box(size: Vector3, m: Material, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	close.add_child(Looks.node(b, m, at))


func _tiles() -> StandardMaterial3D:
	var im := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var inside := func(x: float, y: float, r: Rect2, c: float) -> float:
		var q := (Vector2(x + .5, y + .5) - r.get_center()).abs() - r.size / 2 + Vector2(c, c)
		return clampf(.5 - (Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0) - c), 0, 1)
	for y in 128:
		for x in 128:
			var c := Color("ffffff").lerp(Color("eedbe6"), inside.call(x, y, Rect2(4, 4, 120, 120), 14))
			im.set_pixel(x, y, c.lerp(Color("f8ecf2"), inside.call(x, y, Rect2(10, 9, 108, 40), 12)))
	im.generate_mipmaps()
	var m := Looks.plain(Color.WHITE, .5)
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(100, 12, 1)
	return m


static func _cylinder(top: float, bottom: float, h: float, sides := 64) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


func _room() -> void:
	_counter = Looks.plain(Color("8f6be6"), .55)
	_box(Vector3(100, 1, 11), _counter, Vector3(24, -.5, 1.5))
	_box(Vector3(100, .22, .3), Looks.plain(Color("ffe45c"), .4), Vector3(24, -.1, 7.1))
	var wall := QuadMesh.new()
	wall.size = Vector2(100, 12)
	_wall = _tiles()
	close.add_child(Looks.node(wall, _wall, Vector3(24, 4.4, -4.2)))
	# shelves of slime jars
	var hexes := Rules.COLORS.keys()
	for part in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _cylinder(.32, .32, .14, 20) if part else _cylinder(.3, .28, .62, 20)
		mm.instance_count = 66
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 66:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(-5 + (i % 33) * .86 + (rng.randf() - .5) * .1, (2.5 if i < 33 else 4.25) + (.73 if part else .36), -3.7)))
			var c := (Color.WHITE if i % 2 else Color("ffe45c")) if part else Rules.color(hexes[(i * 5 + (i >> 3)) % 7])
			mm.set_instance_color(i, c)
		var m := Looks.plain(Color.WHITE, .4 if part else .15)
		m.vertex_color_use_as_albedo = true
		var o := MultiMeshInstance3D.new()
		o.multimesh = mm
		o.material_override = m
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		close.add_child(o)
	for y in [2.5, 4.25]:
		_box(Vector3(60, .12, .9), Looks.plain(Color.WHITE, .5), Vector3(9, y, -3.75))
	# the bowl: a profile turned round
	var pts := [[0, .1], [.7, .1], [1.15, .28], [1.5, .72], [1.62, 1.12], [1.7, 1.16], [1.66, 1.04], [1.5, .55], [1.1, .12], [.75, 0], [0, 0]].map(func(p): return Vector2(p[0], p[1]))
	var line := []
	for i in pts.size() - 1:
		for k in 5:
			line.append(pts[i].cubic_interpolate(pts[i + 1], pts[maxi(0, i - 1)], pts[mini(pts.size() - 1, i + 2)], k / 5.0))
	line.append(pts[-1])
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	for j in line.size():
		var t: Vector2 = line[mini(j + 1, line.size() - 1)] - line[maxi(j - 1, 0)]
		for i in 65:
			var r := Vector3(-cos(TAU * i / 64), 0, sin(TAU * i / 64))
			p.append(r * maxf(0, line[j].x) + Vector3(0, line[j].y, 0))
			n.append((r * -t.y + Vector3(0, t.x, 0)).normalized())
	var bm := Looks.plain(Color("f3e8f0"), .25)
	close.add_child(Looks.node(Looks.build(p, n, Shapes.indices(64, line.size() - 1)), bm, Vector3(X.bowl, 0, 0), true))
	# rolling board and pedestal
	close.add_child(Looks.node(_cylinder(2.15, 2.15, .12), Looks.plain(Color("d99f5c"), .7), Vector3(X.table, .06, 0), true))
	for x in [X.press, X.deco, X.mould]:
		close.add_child(Looks.node(_cylinder(1.7, 1.85, .3), Looks.plain(Color("eee2ec"), .35), Vector3(x, .15, 0), true))
		var ring := Looks.node(Looks.arc(1.72, .06, 0, TAU, 64), Looks.plain(Color("ffe45c"), .35), Vector3(x, .28, 0))
		ring.rotation.x = PI / 2
		close.add_child(ring)
	# the pot of melted wax
	var pot := _cylinder(1.95, 1.6, 1.0)
	pot.cap_top = false
	close.add_child(Looks.node(pot, Looks.plain(Color("8d6bf0"), .3), Vector3(X.wax, .5, 0), true))
	close.add_child(Looks.node(_cylinder(1.86, 1.86, .06), Looks.plain(Color("f3dcae"), .08), Vector3(X.wax, .96, 0)))
	var lip := Looks.node(Looks.arc(1.95, .11, 0, TAU, 64), Looks.plain(Color("ffe45c"), .3), Vector3(X.wax, 1.0, 0), true)
	lip.rotation.x = PI / 2
	close.add_child(lip)


## A round wooden-peg customer. i < 0: nobody.
func set_client(i: int) -> void:
	if client:
		client.queue_free()
		client = null
	if i < 0:
		return
	client = peg(FOLK[i % FOLK.size()])
	_eyes = client.get_meta("eyes")
	client.position = Vector3(X.press, 1.15, -2.1)
	client.scale = Vector3.ONE * 1.15
	close.add_child(client)


## look: clothes, hair, skin, hair style.
static func peg(f: Array) -> Node3D:
	var g := Node3D.new()
	var hair := Looks.plain(Color(f[1]), .7)
	var ball := func(r: float, m: Material, at: Vector3, s := Vector3.ONE) -> Node3D:
		var o := Looks.node(Looks.sphere(r), m, at)
		o.scale = s
		g.add_child(o)
		return o
	var body := CapsuleMesh.new()
	body.radius = .62
	body.height = 2.14
	g.add_child(Looks.node(body, Looks.plain(Color(f[0]), .6), Vector3(0, .2, 0)))
	ball.call(.66, Looks.plain(Color(f[2]), .6), Vector3(0, 1.62, 0))
	ball.call(.7, hair, Vector3(0, 1.74, -.1), Vector3(1, .95, .95)).rotation.x = -.3
	match f[3]:
		"bun": ball.call(.3, hair, Vector3(0, 2.55, -.1))
		"curls":
			for k in 9:
				ball.call(.24, hair, Vector3(cos(k * .7) * .62, 1.95 + sin(k * .7) * .35, -.12))
		"bob":
			for x in [-.6, .6]:
				ball.call(.3, hair, Vector3(x, 1.45, -.08), Vector3(.7, 1.4, 1))
		"tails":
			for x in [-.82, .82]:
				ball.call(.27, hair, Vector3(x, 1.75, -.1))
		"cap":
			var red := Looks.plain(Color("ef4d7f"), .6)
			ball.call(.71, red, Vector3(0, 1.86, -.06), Vector3(1.02, .85, 1.02))
			var peak := Looks.node(_cylinder(.5, .5, .06, 28), red, Vector3(0, 1.98, .45))
			peak.rotation.x = .2
			g.add_child(peak)
	var ink := Looks.plain(Looks.INK, .2)
	var cheek := Looks.plain(Color("ff7f9c"), .8, .6)
	var eyes := []
	for x in [-1, 1]:
		eyes.append(ball.call(.075, ink, Vector3(.22 * x, 1.6, .62), Vector3(1, 1.3, .6)))
		ball.call(.1, cheek, Vector3(.36 * x, 1.44, .55), Vector3(1.2, .7, .4))
	g.add_child(Looks.node(Looks.arc(.1, .024, PI, TAU, 16, 8), ink, Vector3(0, 1.46, .63)))
	g.set_meta("eyes", eyes)
	return g


func animate_client(now: float, joy: float) -> void:
	if client == null:
		return
	client.position.y = 1.15 + (absf(sin(now * 11)) * .5 if joy > 0 else sin(now * 2) * .03)
	client.rotation.z = sin(now * 11) * .09 if joy > 0 else 0.0
	for e in _eyes:
		e.scale.y = .35 if joy > 0 else .15 if fmod(now, 3.4) < .12 else 1.3


## Keeps the place in the part of the screen the panels leave free (from top to bottom).
func frame(view: String, screen: Vector2, top: float, bottom: float, dt: float) -> void:
	var v: Dictionary = VIEWS[view]
	var at := Vector3(X[view], 0, 0)
	if view == "floor":
		at = Vector3(clampf(follow.x, -1.55, 1.55), 0, clampf(follow.z, -2.2, 4.0))
	if view == "floor" and near:
		var s := Factory.shop(near)
		at = Vector3(s.at.x, 0, s.at.y)
		v = {"p": Vector3(0, 13, 10.7), "l": Vector3(0, .8, 0), "w": 4.6, "h": 4.6}
	var k := 1.0 if jump else 1 - exp(-dt * 7)
	jump = false
	eye = eye.lerp(at + v.p, k)
	look = look.lerp(at + v.l, k)
	px += (minf(minf(screen.x / v.w, maxf(120, bottom - top) / v.h), 230) - px) * k
	cy += ((top + bottom) / 2 - cy) * k
	cam.look_at_from_position(eye, look)
	# the lens is shifted rather than the camera turned, so the place stays straight
	cam.size = cam.near * screen.y / px / eye.distance_to(look)
	cam.frustum_offset = Vector2(0, (cy - screen.y / 2) / screen.y * cam.size)


## Where a point of the world is on the screen.
func spot(p: Vector3, screen: Vector2) -> Vector2:
	var v := cam.global_transform.affine_inverse() * p
	var k := eye.distance_to(look) / -v.z * px
	return Vector2(screen.x / 2 + v.x * k, cy - v.y * k)


## The ray under a point of the screen: [from, direction].
func ray(at: Vector2, screen: Vector2) -> Array:
	var d := Vector3((at.x - screen.x / 2) / px, (cy - at.y) / px, -eye.distance_to(look))
	return [cam.global_position, (cam.global_basis * d).normalized()]
