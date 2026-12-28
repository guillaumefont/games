class_name Stage
extends Node3D
## Two sets, one shown at a time, and the camera: the shop seen from above, and the production line, whose
## stations stand side by side along x behind a belt. The camera rides along with what is being made.

## p: camera, l: what it looks at, w and h: what must fit in the free part of the screen.
const VIEWS := {
	"bowl": {"p": Vector3(0, 5.6, 4.4), "l": Vector3(0, .45, 0), "w": 3.9, "h": 3.4},
	"table": {"p": Vector3(0, 6.6, 3.5), "l": Vector3(0, .1, 0), "w": 4.5, "h": 4.3},
	"deco": {"p": Vector3(0, 3, 6.2), "l": Vector3(0, .65, 0), "w": 3.5, "h": 2.9},
	"press": {"p": Vector3(0, 2.6, 6.8), "l": Vector3(0, 1.45, 0), "w": 4.0, "h": 4.1},
	"wax": {"p": Vector3(0, 4.6, 6.6), "l": Vector3(0, 1.25, 0), "w": 4.6, "h": 4.4},
	"mould": {"p": Vector3(0, 3.4, 6.6), "l": Vector3(0, 1.1, 0), "w": 3.8, "h": 3.6},
	"shop": {"p": Vector3(0, 30, 33), "l": Vector3(0, .4, 7.9), "w": 10.4, "h": 8.0},
	"start": {"p": Vector3(0, 3.6, 8.5), "l": Vector3(0, 1.5, -.6), "w": 5.6, "h": 4.8},
	"way": {"p": Vector3(0, 4.4, 13), "l": Vector3(0, 2.0, 0), "w": 8.2, "h": 8.0},
	"home": {"p": Vector3(0, 1.9, 7), "l": Vector3(0, 1, 0), "w": 3.9, "h": 3.0},
}
const FOLK := [["12bdb5", "7a3b1f", "ffd9b8", "bun"], ["ffe45c", "2a1720", "c98a5e", "curls"], ["ef4d7f", "f0b040", "ffe2c8", "bob"],
	["4f8dff", "3a1f16", "8d5a3b", "cap"], ["8d6bf0", "d8562f", "ffd3b5", "tails"], ["ff9d2e", "e9e3ee", "f4c7a2", "bun"]]
static var studio: Sky

var cam := Camera3D.new()
var eye := Vector3(0, 2, 7)
var look := Vector3(0, 1, 0)
var px := 100.0               # screen points per unit at the place looked at
var cy := 300.0               # screen height of that place
var jump := true
var client: Node3D
var close := Node3D.new()      # the close view: whatever is worked on is added here
var floor_set := Node3D.new()  # the shop: the character and the customers
var factory := Factory.new()   # the shop's walls
var line := Factory.new()      # the stations
var where := {}                # station -> where it is along x
var foam := false              # which line the camera is on, for the stations that both have
var cart := 0.0                # where the thing being made is
var on_floor := false
var _belt := ShaderMaterial.new()
var _plate: Node3D
var _pot: Node3D
var _bowl: Node3D
var _near := Vector3(0, 2, 7)
var _aim := Vector3(0, 1, 0)
var _wide := 4.0
var _high := 4.0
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
	factory.build_shop()
	close.add_child(line)
	add_child(floor_set)
	show_floor(false)
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.near = .5
	cam.far = 120
	_room()
	lay({})


func show_floor(on: bool) -> void:
	on_floor = on
	close.visible = not on
	floor_set.visible = on
	jump = true
	_env.background_color = Color("ff8fc4") if on else Color("ff9bca")
	_env.ambient_light_energy = .62 if on else .5
	_sun.directional_shadow_max_distance = 90 if on else 24
	_sun.look_at_from_position(Vector3(-5, 12, 7) if on else Vector3(-3, 7, 4), Vector3.ZERO)


## Builds the line with the stations won.
func lay(open: Dictionary) -> void:
	where = line.build_line(open)


func x_of(id: String) -> float:
	return where.get("foam_" + id if foam and where.has("foam_" + id) else id, 0.0)


func _box(size: Vector3, m: Material, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	close.add_child(Looks.node(b, m, at))


## What stands where: the bowl, the plate under a squishy, the pot of wax. Things pop up and shrink away.
func set_out(bowl: bool, plate: bool, pot: bool, dt: float) -> void:
	_belt.set_shader_parameter("run", cart)
	for x in [[_bowl, bowl], [_plate, plate], [_pot, pot]]:
		var k := move_toward(x[0].scale.x, 1.0 if x[1] else .001, dt * 6)
		x[0].scale = Vector3.ONE * k
		x[0].visible = k > .01
	_bowl.position.x = cart
	_plate.position.x = cart
	_pot.position.x = x_of("wax")


static func _cylinder(top: float, bottom: float, h: float, sides := 64) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


func _room() -> void:
	_box(Vector3(160, 1, 12), Looks.plain(Color("8f6be6"), .55), Vector3(20, -.62, 1.0))
	var belt := BoxMesh.new()
	belt.size = Vector3(160, .24, 4.3)
	_belt.shader = preload("res://shaders/belt.gdshader")
	close.add_child(Looks.node(belt, _belt, Vector3(20, -.12, .15)))
	for z in [-2.1, 2.4]:
		_box(Vector3(160, .26, .22), Looks.plain(Color("ffe45c"), .4), Vector3(20, -.06, z))
	_plate = Node3D.new()
	_pot = Node3D.new()
	close.add_child(_plate)
	close.add_child(_pot)
	# the bowl: a profile turned round
	var pts := [[0, .1], [.7, .1], [1.15, .28], [1.5, .72], [1.62, 1.12], [1.7, 1.16], [1.66, 1.04], [1.5, .55], [1.1, .12], [.75, 0], [0, 0]].map(func(p): return Vector2(p[0], p[1]))
	var outline := []
	for i in pts.size() - 1:
		for k in 5:
			outline.append(pts[i].cubic_interpolate(pts[i + 1], pts[maxi(0, i - 1)], pts[mini(pts.size() - 1, i + 2)], k / 5.0))
	outline.append(pts[-1])
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	for j in outline.size():
		var t: Vector2 = outline[mini(j + 1, outline.size() - 1)] - outline[maxi(j - 1, 0)]
		for i in 65:
			var r := Vector3(-cos(TAU * i / 64), 0, sin(TAU * i / 64))
			p.append(r * maxf(0, outline[j].x) + Vector3(0, outline[j].y, 0))
			n.append((r * -t.y + Vector3(0, t.x, 0)).normalized())
	var bm := Looks.plain(Color("f3e8f0"), .25)
	_bowl = Looks.node(Looks.build(p, n, Shapes.indices(64, outline.size() - 1)), bm, Vector3.ZERO, true)
	close.add_child(_bowl)
	# the plate a squishy rides on
	_plate.add_child(Looks.node(_cylinder(1.7, 1.85, .3), Looks.plain(Color("c9b2f0"), .45), Vector3(0, .15, 0), true))
	var ring := Looks.node(Looks.arc(1.72, .06, 0, TAU, 64), Looks.plain(Color("ffe45c"), .35), Vector3(0, .28, 0))
	ring.rotation.x = PI / 2
	_plate.add_child(ring)
	# the pot of melted wax
	var pot := _cylinder(1.95, 1.6, 1.0)
	pot.cap_top = false
	_pot.add_child(Looks.node(pot, Looks.plain(Color("8d6bf0"), .3), Vector3(0, .5, 0), true))
	_pot.add_child(Looks.node(_cylinder(1.86, 1.86, .06), Looks.plain(Color("f3dcae"), .08), Vector3(0, .96, 0)))
	var lip := Looks.node(Looks.arc(1.95, .11, 0, TAU, 64), Looks.plain(Color("ffe45c"), .3), Vector3(0, 1.0, 0), true)
	lip.rotation.x = PI / 2
	_pot.add_child(lip)


## A round wooden-peg customer. i < 0: nobody.
func set_client(i: int) -> void:
	if client:
		client.queue_free()
		client = null
	if i < 0:
		return
	client = peg(FOLK[i % FOLK.size()])
	_eyes = client.get_meta("eyes")
	client.position = Vector3(x_of("press"), 1.15, -2.7)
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
## away: 0 at a station, 1 halfway to the next, where the camera stands back.
func frame(view: String, screen: Vector2, top: float, bottom: float, dt: float, away := 0.0) -> void:
	var v: Dictionary = VIEWS[view]
	var at := Vector3(0.0 if view == "shop" else cart, 0, 0)
	var k := 1.0 if jump else 1 - exp(-dt * 7)
	var far: Dictionary = VIEWS.way
	_near = _near.lerp(v.p, k)
	_aim = _aim.lerp(v.l, k)
	_wide += (v.w - _wide) * k
	_high += (v.h - _high) * k
	jump = false
	eye = at + _near.lerp(far.p, away)
	look = at + _aim.lerp(far.l, away)
	px = minf(minf(screen.x / lerpf(_wide, far.w, away), maxf(120, bottom - top) / lerpf(_high, far.h, away)), 230)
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
