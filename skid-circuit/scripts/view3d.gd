class_name View3D
extends Node3D
## The race in 3D (Guillaume, 2026-12-16: "Go full 3d", after the tilted camera showed how flat
## everything was). The only race view (2026-12-21). The camera is the tilted camera's: World.update_camera
## still frames the flat map as before (the same view he liked), and this camera is the
## perspective camera that sees exactly that patch of ground from above and behind the car
## (see _place_camera). The road surface, kerbs, lines, skid marks, dirt and dust stay the flat
## pictures they always were: World's ground is drawn into a texture (ground_vp, sharing the
## game's 2D world) laid on the 3D ground. Everything that stands up is built in 3D here: the
## cars (cars/models/*.glb), tyre walls, bridges, trees,
## rocks, the grandstand and its crowd, the people at the corners, corner boards, clipping
## posts, lamp posts. Real shadows from one sun, where the 2D shadows always fell.
##
## World's 2D nodes that this replaces are on the FLAT_ONLY visibility layer: the ground texture
## leaves them out. Behind the menus this node is hidden and costs nothing.

const FLAT_ONLY := 4  # visibility layer bit of the 2D nodes that are 3D here
const WORLD_LAYER := 2  # World's own visibility layer: off the screen while 3D shows
const DECK_LAYER := 8  # the raised road's surface: drawn into deck_vp, not on the ground
const GROUND_3D := 2  # the 3D layer of the ground sheet: it has a sun of its own (_build_ground_sun)
const CARS_3D := 4  # and of the cars, the only things whose shadow on the ground isn't baked
const DECK_ROOM := 0.9  # the raised road's picture is drawn at this scale, to take in a little more than the screen
const POST_H := 2.4
# the sun: where shadows fall on the map per metre of height (World's 2D shadows), and the 3D light
const SUN := Vector2(0.45, 0.6)
const AMBIENT := 0.6  # the share of the ground's colour that the shade keeps
# the sun: with AMBIENT, sunlit ground comes back at its 2D colour (0.6 + 0.55 x cos 37 deg). The
# phones' and the web's renderer (gl_compatibility) lights about pi times brighter: measured.
const SUN_ENERGY := 0.55
const SUN_COMPAT := 0.14

var world: World
var active := false
var intro: Intro  # the way into a race: it moves the camera until the race's own view takes over
var _sky: MeshInstance3D  # behind the intro's low camera; the race's never sees the horizon
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var ground_vp: SubViewport
var ground_mat: ShaderMaterial
var deck_vp: SubViewport  # the raised road's surface from above (circuits that cross themselves)
var _deck_mats: Array[ShaderMaterial] = []
var _deck_seen := 1.0  # the deck's opacity: see-through while the followed car is under it
var bake: Bake  # the circuit's baked light (null: none made for it, the sun does it all)
var ground_sun: DirectionalLight3D
var planted := 0  # Scenery._fingerprint of what stands here
var _land_mat: Material
var _built := false
var _cars: Array = []  # [Sim.Car, Node3D, front wheels: Array[Node3D], Lean]
var _race: Sim.Race
var _clock := Vector2.ZERO  # the race's and the intro's time at the last frame
var _crowd_mat: ShaderMaterial
var _guide_layer: Node
var _ground_sheet: MeshInstance3D
var _car_race: Sim.Race  # the race the 3D cars were built for
const CAR_SHADER := preload("res://shaders/car_body.gdshader")
const NUMBER_TEX := preload("res://cars/numbers.png")


func _ready() -> void:
	visible = false
	process_priority = 10  # after Game._process has moved the 2D camera
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.5
	cam.far = 1500.0
	add_child(cam)
	ground_vp = SubViewport.new()
	ground_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	ground_vp.canvas_cull_mask = 0xFFFFFFFF & ~FLAT_ONLY & ~DECK_LAYER
	ground_vp.disable_3d = true
	ground_vp.msaa_2d = Viewport.MSAA_2X
	ground_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(ground_vp)


func _exit_tree() -> void:
	if active:
		get_viewport().canvas_cull_mask = 0xFFFFFFFF


## Turn the 3D view on or off (World.update_camera every frame; off in the menus).
func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	if on and not _built:
		_build()
	visible = on
	if _air_layer:
		_air_layer.visible = on
	cam.current = on
	ground_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if deck_vp and not on:
		deck_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# the 2D world goes off the screen (it is drawn into the ground texture instead)
	get_viewport().canvas_cull_mask = (0xFFFFFFFF & ~WORLD_LAYER) if on else 0xFFFFFFFF
	if world.night:
		world.night.show_overlay(not on)
		# the clipping guide is drawn over the night overlay in 2D; in 3D it goes back on the ground
		var g := world.clip_guide
		if g and is_instance_valid(g):
			if on and g.get_parent() != world:
				_guide_layer = g.get_parent()
				g.reparent(world, false)
			elif not on and _guide_layer and g.get_parent() == world:
				g.reparent(_guide_layer, false)
	if on and _car_race != world.race:
		set_race(world.race)


func set_race(r: Sim.Race) -> void:
	_race = r
	if not _built:
		return
	_car_race = r
	for c in _cars:
		c[1].queue_free()
	_cars.clear()
	if r == null:
		return
	for c: Sim.Car in r.cars:
		var node := make_car(c.model, c.color)
		if world.night:
			for m: ShaderMaterial in node.get_meta("mats"):
				m.set_shader_parameter("night_tex", world.night.light_map())
				m.set_shader_parameter("night_on", 1.0)
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mi.layers |= CARS_3D
		add_child(node)
		_cars.append([c, node, node.get_meta("front"), Lean.new(c, node.find_child("Body", true, false))])
	_clock = Vector2(r.time, 0.0)
	# no real headlight at night: every car's beams are painted in the night's light map, which lights
	# the ground and the cars it reaches (Guillaume, 2026-12-16: "The lighting from my headlights can
	# be faked as well")


# ---------------------------------------------------------------------------------------
# Every frame, after the game moved the 2D camera: the camera, the ground's picture, the cars

func _process(_dt: float) -> void:
	if not active or not is_inside_tree():
		return
	var vp := get_viewport()
	var view := vp.get_visible_rect().size
	# the 2D camera's view of the map (what Camera2D will set this frame): a screen point s is the
	# map point centre + rotation * (s - middle) / zoom
	var c2 := world.cam
	var centre := c2.position + c2.offset.rotated(c2.rotation)
	var ct := (Transform2D(c2.rotation, Vector2.ONE / c2.zoom, 0.0, centre) * Transform2D(0.0, -view * 0.5)).affine_inverse()
	_place_camera(ct, view)
	if intro:
		view *= INTRO_FINE
		ct = _place_intro(view)
	elif near_vp:
		_end_intro()
	if world.night:
		world.night.picture = [ct, view] if intro else []
	if ground_vp.size != Vector2i(view):
		ground_vp.size = Vector2i(view)
	ground_vp.canvas_transform = ct
	_sync_cars(ct, view)
	if deck_vp:
		_sync_deck(ct, view)
	if _air:
		_sync_air(ct, view)
	if _crowd_mat and _race:
		var pts := PackedVector3Array()
		for k in mini(_race.cars.size(), 8):
			var c: Sim.Car = _race.cars[k]
			pts.append(Vector3(c.x, 0.0, c.y))
		_crowd_mat.set_shader_parameter("cars", pts)
		_crowd_mat.set_shader_parameter("car_n", pts.size())


## The perspective camera that sees the flat picture (the 2D camera's view of the map) exactly as
## the tilted camera warps it: depth over the bottom row's is r = World.TILT_R at
## the top. Solving the pinhole camera for that gives a pitch of acos((1 + r) / 2) from straight
## down, a vertical field of view of 2 atan(1/3) (r = 0.6), the nadir (0.5 + r/2) screen heights
## below the middle of the picture and a height of r sin(pitch) / (1 - r) screen heights.
func _place_camera(ct: Transform2D, view: Vector2) -> void:
	var inv := ct.affine_inverse()
	var mid := inv * (view * 0.5)
	var down := inv.basis_xform(Vector2(0.0, 1.0))
	var tall := down.length() * view.y  # the picture's height, metres
	down = down.normalized()
	var r := World.TILT_R
	var cp := (1.0 + r) * 0.5
	var sp := sqrt(1.0 - cp * cp)
	var nadir := mid + down * (0.5 + r * 0.5) * tall
	var eye := Vector3(nadir.x, tall * sp * r / (1.0 - r), nadir.y)
	# a symmetric frustum: the optical axis halves the angle between the top and bottom rows' rays
	var top := mid - down * tall * 0.5
	var bot := mid + down * tall * 0.5
	var a_top := (Vector3(top.x, 0.0, top.y) - eye).normalized()
	var a_bot := (Vector3(bot.x, 0.0, bot.y) - eye).normalized()
	cam.fov = rad_to_deg(a_top.angle_to(a_bot))
	cam.look_at_from_position(eye, eye + (a_top + a_bot).normalized(), Vector3.UP)
	_lay_ground(inv, view)


## The ground's sheet under a picture of the map (`inv`: from the picture to the map).
func _lay_ground(inv: Transform2D, view: Vector2) -> void:
	var mid := inv * (view * 0.5)
	if _ground_sheet:
		var ax := inv.basis_xform(Vector2(view.x, 0.0))
		var ay := inv.basis_xform(Vector2(0.0, view.y))
		_ground_sheet.transform = Transform3D(Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(ay.x, 0.0, ay.y)), Vector3(mid.x, 0.0, mid.y))


const NEAR_PX := 1440  # the fine picture round the car in the intro
const NEAR_M := 20.0  # and how much ground it takes in (m)
const INTRO_FINE := 1.5  # the whole picture is this much finer than a race's: it reaches much further
const INTRO_FAR := 160.0  # m: how far the ground's picture reaches there


## The intro's camera, and the picture of the map it needs: from low down the camera sees a long wedge of the
## ground, so the picture is the box round that wedge, square to the camera. Returns the map to that picture.
func _place_intro(pic: Vector2) -> Transform2D:
	var view := get_viewport().get_visible_rect().size
	var p := intro.pose(cam.transform, deg_to_rad(cam.fov), view)
	cam.transform = p[0]
	cam.fov = rad_to_deg(p[1])
	if near_vp == null:
		_begin_intro()
	_smoke_car()
	var eye := cam.position
	var tall := tan(p[1] * 0.5)
	var up := Vector2(cam.basis.y.x - cam.basis.z.x, cam.basis.y.z - cam.basis.z.z).normalized()  # up the screen, on the map
	var side := up.orthogonal()
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var ray := cam.basis * Vector3(c.x * tall * view.x / view.y, c.y * tall, -1.0)
		var flat := Vector2(ray.x, ray.z)
		var far := INTRO_FAR / maxf(flat.length(), 0.001)
		if ray.y < 0.0:
			far = minf(far, eye.y / -ray.y)
		var g := flat * far
		var q := Vector2(g.dot(side), g.dot(up))
		lo = lo.min(q)
		hi = hi.max(q)
	lo -= Vector2.ONE * 2.0
	hi += Vector2.ONE * 2.0
	# round the car and on toward the camera, the same again but finer
	var c := Vector2(intro.car.x, intro.car.y)
	var to_eye := Vector2(eye.x, eye.z) - c
	var m := c + to_eye.limit_length(NEAR_M * 0.2) - Vector2(eye.x, eye.z)
	m = Vector2(m.dot(side), m.dot(up))
	var nlo := lo.max(m - Vector2.ONE * NEAR_M * 0.5)
	var nhi := hi.min(m + Vector2.ONE * NEAR_M * 0.5)
	var box := func(a: Vector2, b: Vector2, size: Vector2) -> Transform2D:
		return Transform2D(-side * (b.x - a.x) / size.x, -up * (b.y - a.y) / size.y, Vector2(eye.x, eye.z) + side * b.x + up * b.y)
	var fine := Vector2.ONE * NEAR_PX
	var nt: Transform2D = (box.call(nlo, nhi, fine) as Transform2D).affine_inverse()
	near_vp.canvas_transform = nt
	ground_mat.set_shader_parameter("near_u", Vector3(nt.x.x, nt.y.x, nt.origin.x) / NEAR_PX)
	ground_mat.set_shader_parameter("near_v", Vector3(nt.x.y, nt.y.y, nt.origin.y) / NEAR_PX)
	var inv: Transform2D = box.call(lo, hi, pic)
	_lay_ground(inv, pic)
	return inv.affine_inverse()


var near_vp: SubViewport  # the fine picture of the ground round the car, only while the intro runs
var _smoke: Array[CPUParticles3D] = []
var _shadow_far := 0.0


func _begin_intro() -> void:
	near_vp = ground_vp.duplicate() as SubViewport
	near_vp.size = Vector2i(NEAR_PX, NEAR_PX)
	near_vp.world_2d = ground_vp.world_2d
	near_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(near_vp)
	ground_mat.set_shader_parameter("near_tex", near_vp.get_texture())
	ground_mat.set_shader_parameter("near_on", 1.0)
	_shadow_far = sun.directional_shadow_max_distance
	_show_sky()
	for k in 2:
		_smoke.append(_new_smoke())


func _end_intro() -> void:
	near_vp.queue_free()
	near_vp = null
	ground_mat.set_shader_parameter("near_on", 0.0)
	ground_mat.set_shader_parameter("near_tex", null)
	_sky.visible = false
	sun.directional_shadow_max_distance = _shadow_far
	for p in _smoke:
		p.queue_free()
	_smoke.clear()
	for e in _cars:
		for w: Node3D in e[1].find_children("Wheel_*", "", true, false):
			w.rotation = Vector3.ZERO


## Seen from beside it the car's smoke or dust has to stand up (the race's is flat on the ground, for a camera
## above): soft puffs off the rear tyres. And its wheels turn.
func _smoke_car() -> void:
	var c := intro.car
	sun.directional_shadow_max_distance = lerpf(minf(70.0, _shadow_far), _shadow_far, smoothstep(Intro.CLIMB_AT, Intro.DONE_AT, intro.t))
	var loose := world.gravel or world.ice
	for k in 2:
		var at := Vector2(c.x, c.y) + Vector2(-1.3, 0.75 if k else -0.75).rotated(c.h)
		_smoke[k].position = Vector3(at.x, c.z + 0.25, at.y)
		_smoke[k].emitting = c.skid > 0.3 or (loose and c.s > 6.0)
	for e in _cars:
		if e[0] == c:
			for w: Node3D in e[1].find_children("Wheel_*", "", true, false):
				w.rotation = Vector3(0.0, -c.steer * 0.45 if w in e[2] else 0.0, -fmod(intro.rolled() / 0.33, TAU))


func _new_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var col := Color(world.theme.get("dust", Color("#d8c9a8"))) if world.gravel or world.ice else Color("#e9e9ec")
	if world.night:
		col = Color(col.r * 0.3, col.g * 0.33, col.b * 0.45)
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(col, 0.0), Color(col, 0.34), Color(col, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	p.color_ramp = fade
	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 40
	p.lifetime = 1.0
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.3
	p.gravity = Vector3(0.0, 0.5, 0.0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.7
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.7))
	p.scale_amount_curve = grow
	add_child(p)
	return p


## A plain sky for the low camera: hazy at the horizon, the ground's colour under it. A painted ball round the
## camera, not the engine's Sky: on Guillaume's phone that came out solid green, over everything more than ~9 m
## away (2026-12-25). A ball is drawn like any other thing in the scene.
func _show_sky() -> void:
	if _sky == null:
		var dark := world.night != null
		var grass := Color(world.theme.grass)
		if dark:
			grass = grass * Night.AMBIENT
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 top : source_color;
uniform vec3 haze : source_color;
uniform vec3 ground : source_color;
varying vec3 dir;
void vertex() {
	dir = VERTEX;
}
void fragment() {
	float up = normalize(dir).y;
	ALBEDO = up < 0.0 ? ground : mix(haze, top, 1.0 - pow(1.0 - min(up, 1.0), 5.0));
}
"""
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("top", Color("#0b1026") if dark else Color("#6fa9d8"))
		m.set_shader_parameter("haze", Color("#232c4c") if dark else Color("#dbe8ee"))
		m.set_shader_parameter("ground", Color(grass, 1.0))
		var ball := SphereMesh.new()
		ball.radius = SKY_M
		ball.height = SKY_M * 2.0
		ball.radial_segments = 24
		ball.rings = 12
		_sky = MeshInstance3D.new()
		_sky.mesh = ball
		_sky.material_override = m
		_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sky)
	_sky.visible = true
	_sky.position = cam.position


const SKY_M := 1000.0  # past everything on the map, inside the camera's far plane


func _sync_cars(ct: Transform2D, view: Vector2) -> void:
	# a map point's place in the night's light map: the 2D camera's view of it, over the screen size
	var nu := Vector3(ct.x.x, ct.y.x, ct.origin.x) / view.x
	var nv := Vector3(ct.x.y, ct.y.y, ct.origin.y) / view.y
	# the race's own time (the intro's before it), so the bodies hold still while the game is paused
	var clock := Vector2(_race.time if _race else 0.0, intro.t if intro else 0.0)
	var dt := clampf(maxf(clock.x - _clock.x, clock.y - _clock.y), 0.0, 0.1)
	_clock = clock
	for e in _cars:
		var c: Sim.Car = e[0]
		var node: Node3D = e[1]
		(e[3] as Lean).step(dt)
		node.position = Vector3(c.x, c.z, c.y)
		# nose up a ramp, down the other side, and following its arc over a jump
		var pitch := atan2(c.vz, maxf(c.s, 8.0)) * cos(c.h - c.va) if c.z != 0.0 else 0.0
		node.rotation = Vector3(0.0, -c.h, lerp_angle(node.rotation.z, pitch, 1.0 - exp(-get_process_delta_time() * 14.0)))
		# in the air it looms a little toward the camera, so a jump reads from above
		var lift := c.z - _race.track.height(c.idx, c.x, c.y) if c.air and _race else 0.0
		node.scale = Vector3.ONE * (1.0 + 0.07 * clampf(lift, 0.0, 4.0))
		if world.night:
			for m: ShaderMaterial in node.get_meta("mats"):
				m.set_shader_parameter("night_u", nu)
				m.set_shader_parameter("night_v", nv)
		for wn: Node3D in e[2]:
			wn.rotation.y = -c.steer * 0.45


## A car's body on its springs (Guillaume, 2026-12-25: "now that we are full 3d the car could have some
## visible rolling"). Looks only: it reads how the car's speed and path change and leans the body to the
## outside of the bend, tail down as it pulls, nose down as it slows. The wheels stay flat on the road.
## More than a real car's lean, or nobody would see it from the race's camera.
class Lean:
	# per class: degrees of roll for 1 g sideways, the springs' speed (rad/s; slower wallows more), and
	# how far the body lifts as it rolls (m from the middle): its low side sinks by less than the high
	# side rises, so the tyres don't come through it (a buggy's mudguards and a pickup's bed sit right on them)
	const CLASSES := {
		"street": [10.0, 12.0, 0.7], "muscle": [12.0, 10.0, 0.7], "rally": [13.0, 11.0, 0.7],
		"buggy": [15.0, 10.0, 0.9], "ice": [13.0, 11.0, 0.7], "pickup": [17.0, 7.5, 0.8],
	}
	const MOST := 1.2  # g: no harder than this counts (a knock on a wall is far more)
	const SETTLE := 0.45  # under 1: it swings a little past its angle, then comes to rest
	const PITCH := 0.3  # nose up and down, as a share of the roll
	const AXIS := 0.3  # m: the height it rolls about

	var car: Sim.Car
	var body: Node3D
	var roll := 0.0  # rad, + = down on its right
	var pitch := 0.0  # rad, + = nose up
	var _roll_v := 0.0
	var _pitch_v := 0.0
	var _vel := Vector2.ZERO
	var _per_g: float
	var _speed: float
	var _lift: float

	func _init(c: Sim.Car, b: Node3D) -> void:
		car = c
		body = b
		_vel = Vector2(c.vx, c.vy)
		var k: Array = CLASSES.get(Sim.class_of(c.model), CLASSES.street)
		_per_g = deg_to_rad(k[0])
		_speed = k[1]
		_lift = k[2]

	func step(dt: float) -> void:
		if dt <= 0.0:
			return
		var vel := Vector2(car.vx, car.vy)
		# what pushes the car, in g: x forward, y to its right
		var push := ((vel - _vel) / (dt * Sim.G)).rotated(-car.h).limit_length(MOST)
		_vel = vel
		var n := ceili(dt * 120.0)
		var h := dt / n
		for k in n:
			_roll_v += ((-push.y * _per_g - roll) * _speed - 2.0 * SETTLE * _roll_v) * _speed * h
			roll += _roll_v * h
			_pitch_v += ((push.x * _per_g * PITCH - pitch) * _speed - 2.0 * SETTLE * _pitch_v) * _speed * h
			pitch += _pitch_v * h
		var b := Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, roll)
		var axis := Vector3(0.0, AXIS, 0.0)
		body.transform = Transform3D(b, axis - b * axis + Vector3(0.0, absf(sin(roll)) * _lift, 0.0))


# ---------------------------------------------------------------------------------------
# Building the scene (once, the first time the 3D view shows on this track)

func _build() -> void:
	_built = true
	var t := world.track
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(world.theme.grass).darkened(0.6) if world.night else world.theme.grass
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var night := world.night != null
	var throw: Vector2 = SUN if night else world.theme.get("sun", SUN)
	env.ambient_light_color = Night.AMBIENT if night else Color.WHITE
	env.ambient_light_energy = 1.0 if night else AMBIENT
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam.environment = env
	sun = DirectionalLight3D.new()
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	sun.directional_shadow_max_distance = 220.0
	sun.light_energy = 0.0 if night else SUN_ENERGY * (SUN_COMPAT if compat else 1.0)
	if world.theme.has("shade") and not night:
		_tint_shade(world.theme.shade, throw, compat)
		sun.directional_shadow_max_distance = 160.0  # just past the picture's far edge: finer shadow edges
		sun.directional_shadow_fade_start = 0.95
	sun.shadow_enabled = not night
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.5
	sun.visible = not night
	# light travelling down and toward +x, +y on the map: a metre of height throws SUN of shadow
	var d := Vector3(throw.x, -1.0, throw.y).normalized()
	sun.look_at_from_position(Vector3.ZERO, d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	add_child(sun)
	bake = Bake.of(t.def)
	_build_ground()
	if bake and not night:
		_build_ground_sun(d)
	Scenery.build(self)
	_build_air()
	if t.dips and not t.crossings.is_empty():
		_build_tunnel()
	elif t.over.count(1) > 0:
		_build_bridges()
	_build_stand_and_crowd()
	_build_track_furniture()
	if night:
		_build_lamps()


## Coloured shade: each colour keeps its share of `shade` (linear) out of the sun, and the sun brings only
## what the shade lacks, so sunlit ground still comes back at its 2D colour.
func _tint_shade(shade: Color, throw: Vector2, compat: bool) -> void:
	env.ambient_light_color = shade.linear_to_srgb()
	env.ambient_light_energy = 1.0
	var lit := Color(1.0 - shade.r, 1.0 - shade.g, 1.0 - shade.b)
	if compat:
		# the phones' and the web's renderer adds the sun to the picture after gamma, not before
		for k in 3:
			lit[k] = pow(1.0 - pow(shade[k], 1.0 / 2.2), 2.2) * 1.2
	var most := maxf(lit.r, maxf(lit.g, lit.b))
	sun.light_color = Color(lit.r / most, lit.g / most, lit.b / most).linear_to_srgb()
	sun.light_energy = most * sqrt(1.0 + throw.length_squared())  # a low sun spreads over more ground


## The ground's own sun. Its shade is baked (Bake), so all this light is asked for is the cars' shadows.
func _build_ground_sun(d: Vector3) -> void:
	sun.light_cull_mask = 0xFFFFFFFF & ~GROUND_3D
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL  # no more shadow passes in all than one sun took
	ground_sun = DirectionalLight3D.new()
	ground_sun.light_cull_mask = GROUND_3D
	ground_sun.shadow_caster_mask = CARS_3D
	ground_sun.light_energy = 1.0 / absf(d.y)  # sunlit ground takes ALBEDO as it is
	ground_sun.shadow_enabled = true
	ground_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	ground_sun.directional_shadow_max_distance = sun.directional_shadow_max_distance
	ground_sun.directional_shadow_fade_start = 0.95
	ground_sun.shadow_blur = 1.5
	add_child(ground_sun)
	ground_sun.look_at_from_position(Vector3.ZERO, d, Vector3.UP)


## What the scenery is painted with: its own colours in the circuit's baked light, or plain without one.
func land_mat() -> Material:
	if _land_mat == null:
		_land_mat = vcol_mat() if bake == null else bake.land_material(world)
	return _land_mat


## The ground's texture, shared by the ground, the raised road and an ice tunnel's floor. The ground is not one
## flat colour: broad soft patches and a fine grain, strong on the grass, faint on the road. No bright stones
## in the tarmac: they twinkled as you drove and read as shine (Guillaume, 2026-12-24: "I think that the tarmac
## is too shiny").
const RICH_GROUND := """
uniform sampler2D patches : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 road_col : source_color;
uniform vec2 broad_amp = vec2(0.26, 0.07);  // how much lighter and darker: beside the road, on it
uniform vec2 fine_amp = vec2(0.1, 0.05);
vec3 rich_ground(vec3 c, vec2 map) {
	float road = 1.0 - smoothstep(0.03, 0.12, distance(c, road_col));
	float broad = texture(patches, map / 70.0).r * 0.6 + texture(patches, map / 19.0).r * 0.4;
	float fine = texture(grain, map / 26.0).r;
	c *= 1.0 + (broad * 2.0 - 1.0) * mix(broad_amp.x, broad_amp.y, road);
	c *= 1.0 + (fine * 2.0 - 1.0) * mix(fine_amp.x, fine_amp.y, road);
	return c;
}
"""


func _rich_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("road_col", world.theme.road)
	m.set_shader_parameter("patches", noise_tex(256, 0.018))
	m.set_shader_parameter("grain", noise_tex(256, 0.0))
	if world.ice:
		m.set_shader_parameter("broad_amp", Vector2(0.07, 0.05))  # snow and ice: clean
		m.set_shader_parameter("fine_amp", Vector2(0.02, 0.02))
	elif world.gravel:
		m.set_shader_parameter("broad_amp", Vector2(0.24, 0.2))
		m.set_shader_parameter("fine_amp", Vector2(0.1, 0.12))
	elif world.theme.has("snowy"):
		m.set_shader_parameter("broad_amp", Vector2(0.07, 0.07))
		m.set_shader_parameter("fine_amp", Vector2(0.02, 0.05))


func _build_ground() -> void:
	ground_vp.world_2d = get_viewport().world_2d
	var sh := Shader.new()
	var pit := world.track.dips and not world.track.crossings.is_empty()
	sh.code = ("#define PIT\n" if pit else "") + ("#define BAKED\n" if bake else "") + """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#ifdef PIT
// the ground is open where the road dips into an ice tunnel (its floor is laid by _build_tunnel)
uniform vec2 pit_at;
uniform vec2 pit_along;
uniform vec2 pit_half;  // along, across
#endif
""" + RICH_GROUND + """
varying vec2 map;
#ifdef BAKED
""" + Bake.LIGHT + """
#endif
void vertex() {
	map = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
// The flat world (World drawn into ground_vp) laid on the ground: one sheet exactly under the
// 2D camera's picture of the map, its corners the picture's corners.
uniform sampler2D ground_tex : source_color, filter_linear;
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
// the intro looks from close by: a second, finer picture of the ground round the car (_place_intro)
uniform sampler2D near_tex : source_color, filter_linear;
uniform vec3 near_u;
uniform vec3 near_v;
uniform float near_on = 0.0;
void fragment() {
#ifdef PIT
	vec2 at = map - pit_at;
	if (abs(dot(at, pit_along)) < pit_half.x && abs(dot(at, vec2(-pit_along.y, pit_along.x))) < pit_half.y) {
		discard;
	}
#endif
	vec3 c = texture(ground_tex, UV).rgb;
	if (near_on > 0.5) {
		vec2 n = vec2(dot(near_u, vec3(map, 1.0)), dot(near_v, vec3(map, 1.0)));
		vec2 rim = smoothstep(vec2(0.0), vec2(0.06), n) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - n);
		c = mix(c, texture(near_tex, clamp(n, 0.0, 1.0)).rgb, rim.x * rim.y);
	}
	c = rich_ground(c, map);
	// at night the 2D night's light map (the same view of the map) lights it
#ifdef BAKED
	vec3 sky = baked_sky(map, 0.0);
	AO = 0.0;  // the scene's own ambient light: the baked light stands in for it
	if (night_on > 0.5) {
		ALBEDO = vec3(0.0);
		// the moon stands where the sun does by day: the same shadows, faint, under the lamps and headlights
		vec3 lamps = texture(night_tex, UV).rgb * share(vec3(mix(1.0, min(dot(sky, vec3(0.3, 0.5, 0.2)), 1.1), 0.75)));
		EMISSION = c * max(lamps + night_light * (0.55 * baked_sun(map) - 0.3), vec3(0.0));
	} else {
		vec3 dim = share(shade * sky);
		EMISSION = c * dim;
		ALBEDO = c * (share(day_light(sky, baked_sun(map))) - dim);  // what the sun has to bring
	}
#else
	ALBEDO = c * (1.0 - night_on);
	EMISSION = c * texture(night_tex, UV).rgb * night_on;
#endif
	ROUGHNESS = 1.0;
}
"""
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = sh
	ground_mat.set_shader_parameter("ground_tex", ground_vp.get_texture())
	_rich_params(ground_mat)
	if bake:
		bake.set_params(ground_mat, world)
	if world.night:
		ground_mat.set_shader_parameter("night_tex", world.night.light_map())
		ground_mat.set_shader_parameter("night_on", 1.0)
	if pit:
		var t := world.track
		var lo: int = t.crossings[0][0]
		var ends := _dip_ends(t)
		ground_mat.set_shader_parameter("pit_at", (t.pos(ends.x) + t.pos(ends.y)) * 0.5)
		ground_mat.set_shader_parameter("pit_along", Vector2(t.tx[lo], t.ty[lo]))
		ground_mat.set_shader_parameter("pit_half", Vector2(t.pos(ends.x).distance_to(t.pos(ends.y)) * 0.5, t.half + Sim.UNDER_WALL + PIT_EDGE))
	# one sheet under the picture, moved and sized to it every frame (_place_camera)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	var gi := MeshInstance3D.new()
	gi.mesh = pm
	gi.layers = GROUND_3D if bake else 1
	_ground_sheet = gi
	gi.material_override = ground_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)


## A tiling grey picture: soft clouds at `freq`, or every pixel its own grey (0).
static func noise_tex(size: int, freq: float) -> ImageTexture:
	var img: Image
	if freq > 0.0:
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = freq
		n.fractal_octaves = 3
		img = n.get_seamless_image(size, size)
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var px := PackedByteArray()
		px.resize(size * size)
		for k in px.size():
			px[k] = rng.randi() & 255
		img = Image.create_from_data(size, size, false, Image.FORMAT_L8, px)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The air over the whole picture, under the HUD: the corners sink into the shade's indigo, and by day a little
## of the sun's colour (theme "glow") comes in at the edge on its side. No shafts across the road: they slid
## over it as you turned, and read as shine.
var _air: ShaderMaterial
var _air_layer: CanvasLayer


func _build_air() -> void:
	_air_layer = CanvasLayer.new()
	_air_layer.layer = 2
	_air_layer.visible = active
	add_child(_air_layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_air = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
uniform vec2 sunward = vec2(0.0, -1.0);  // on the screen, toward the sun
uniform float day = 1.0;
uniform vec3 glow : source_color = vec3(1.0, 0.66, 0.36);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.75, 1.75, length(p * vec2(0.85, 1.0)));
	vec3 dark = vec3(0.09, 0.06, 0.2);
	float a = edge * 0.5;
	vec3 warm = glow * smoothstep(0.55, 1.5, dot(p, sunward)) * 0.14 * day;
	COLOR = vec4(dark * a + warm, a);
}
"""
	_air.shader = sh
	_air.set_shader_parameter("glow", world.theme.get("glow", Color(1.0, 0.66, 0.36)))
	_air.set_shader_parameter("day", 0.0 if world.night else 1.0)
	rect.material = _air
	_air_layer.add_child(rect)


func _sync_air(ct: Transform2D, view: Vector2) -> void:
	var throw: Vector2 = world.theme.get("sun", SUN)
	var s := ct.basis_xform(-throw).normalized()
	_air.set_shader_parameter("sunward", s)


## A material that takes its colour from the vertices: the low-poly scenery.
static func vcol_mat(emit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _mesh_node(st: SurfaceTool, mat: Material, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func v3(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, h, p.y)


## One flat-shaded quad (a, b, c, d in order round it), facing whichever way its corners say.
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		n = (c - a).cross(d - a)
	n = n.normalized()
	st.set_color(col)
	st.set_normal(n)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


## A box along a strip: from p0 to p1 (one side of its footprint) out to q0, q1, from h0 to h1.
static func slab(st: SurfaceTool, p0: Vector2, p1: Vector2, q0: Vector2, q1: Vector2, h0: float, h1: float, top: Color, side: Color, ends := false) -> void:
	quad(st, v3(p0, h1), v3(p1, h1), v3(q1, h1), v3(q0, h1), top)
	quad(st, v3(p0, h0), v3(p1, h0), v3(p1, h1), v3(p0, h1), side)
	quad(st, v3(q1, h0), v3(q0, h0), v3(q0, h1), v3(q1, h1), side)
	if ends:
		quad(st, v3(q0, h0), v3(p0, h0), v3(p0, h1), v3(q0, h1), side)
		quad(st, v3(p1, h0), v3(q1, h0), v3(q1, h1), v3(p1, h1), side)


## A solid of revolution round p (rings of [radius, height], lowest first), flat-shaded facets.
static func lathe(st: SurfaceTool, p: Vector2, rings: Array, col: Color, segs: int, turn := 0.0, base := 0.0) -> void:
	for k in rings.size() - 1:
		var r0: float = rings[k][0]
		var h0: float = rings[k][1] + base
		var r1: float = rings[k + 1][0]
		var h1: float = rings[k + 1][1] + base
		for s in segs:
			var a0 := turn + TAU * s / segs
			var a1 := turn + TAU * (s + 1) / segs
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			var p00 := v3(p + d0 * r0, h0)
			var p10 := v3(p + d1 * r0, h0)
			var p11 := v3(p + d1 * r1, h1)
			var p01 := v3(p + d0 * r1, h1)
			if r1 < 0.001:
				var n := (p10 - p00).cross(p01 - p00).normalized()
				st.set_color(col)
				st.set_normal(-n if n.y < 0.0 and h1 > h0 else n)
				for v in [p00, p01, p10]:
					st.add_vertex(v)
			else:
				var n2 := (p01 - p00).cross(p10 - p00).normalized()
				st.set_color(col)
				st.set_normal(n2 if n2.dot(Vector3(d0.x + d1.x, 0, d0.y + d1.y)) >= -0.01 or h1 < h0 else -n2)
				for v in [p00, p01, p11, p00, p11, p10]:
					st.add_vertex(v)
	# close the top if the last ring has a radius (a cylinder's cap)
	var last: Array = rings[rings.size() - 1]
	if last[0] > 0.001:
		var hc: float = last[1] + base
		for s in segs:
			var a0 := turn + TAU * s / segs
			var a1 := turn + TAU * (s + 1) / segs
			st.set_color(col)
			st.set_normal(Vector3.UP)
			for v in [v3(p, hc), v3(p + Vector2(cos(a1), sin(a1)) * last[0], hc), v3(p + Vector2(cos(a0), sin(a0)) * last[0], hc)]:
				st.add_vertex(v)


const PIT_EDGE := 1.6  # m from the tyre wall's face to the ice walls of the cutting


## The samples where the road starts to dip and is level again.
static func _dip_ends(t: Sim.Track) -> Vector2i:
	var a: int = t.crossings[0][0]
	var b := a
	while t.hgt[a] < -0.02:
		a = (a - 1 + t.n) % t.n
	while t.hgt[b] < -0.02:
		b = (b + 1) % t.n
	return Vector2i(a, b)


## The frozen tunnel (Guillaume, 2026-12-23: "it dips below", with see-through ice): the road below in
## a cutting with walls of blue ice, under a vault of clear ice that the road above runs across. The
## ice is always see-through, more so while the car you follow is under it, so the road is never lost.
func _build_tunnel() -> void:
	var t := world.track
	_new_deck_vp()
	var lo: int = t.crossings[0][0]
	var up: int = t.crossings[0][1]
	var w := t.half + Sim.UNDER_WALL + PIT_EDGE
	var ends := _dip_ends(t)
	var floor_st := SurfaceTool.new()
	floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ice := SurfaceTool.new()
	ice.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clear := SurfaceTool.new()
	clear.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deep := Color("#2f7fae")
	var pale := Color("#bfe6f3")
	var snow := Color("#f6fbfe")
	var i := ends.x
	while i != ends.y:
		var j := (i + 1) % t.n
		var hi := minf(t.hgt[i], 0.0)
		var hj := minf(t.hgt[j], 0.0)
		quad(floor_st, v3(t.pos(i, -w), hi), v3(t.pos(j, -w), hj), v3(t.pos(j, w), hj), v3(t.pos(i, w), hi), Color.WHITE)
		for sg in [-1.0, 1.0]:
			var a := t.pos(i, sg * w)
			var b := t.pos(j, sg * w)
			# layers of ice, deep blue at the floor, with a bank of snow along the top
			for k in 4:
				var f0 := 1.0 - k / 4.0
				var f1 := 1.0 - (k + 1) / 4.0
				var col := deep.lerp(pale, clampf(1.0 + (hi * (f0 + f1) * 0.5) / Sim.DIP_H, 0.0, 1.0))
				if (i / 2) % 2 == 0:
					col = col.lightened(0.07)
				quad(ice, v3(a, hi * f0), v3(b, hj * f0), v3(b, hj * f1), v3(a, hi * f1), col)
			var bank := 0.55 * smoothstep(0.0, 1.5, -hi)
			var bank_j := 0.55 * smoothstep(0.0, 1.5, -hj)
			var a1 := t.pos(i, sg * (w + 1.4))
			var b1 := t.pos(j, sg * (w + 1.4))
			if t.over[Sim.locate(t, a.x, a.y, up, 60)[0]] == 1 and absf(Sim.locate(t, a.x, a.y, up, 60)[1]) < t.half + Sim.OVER_WALL + World.OVER_EDGE + 1.0:
				continue  # the road above crosses here
			quad(clear, v3(a, 0.0), v3(b, 0.0), v3(b, bank_j), v3(a, bank), Color(snow.darkened(0.12), 0.98))
			quad(clear, v3(a, bank), v3(b, bank_j), v3(b1, 0.0), v3(a1, 0.0), Color(snow.darkened(0.03), 0.98))
		i = j
	# the vault: clear ice either side of the road above, from its railing out to the tunnel's mouth
	var at := t.pos(lo).lerp(t.pos(up), 0.5)
	var along := Vector2(t.tx[lo], t.ty[lo])
	var across := Vector2(t.nx[lo], t.ny[lo])
	var over_d := Vector2(t.tx[up], t.ty[up])
	var o := t.half + Sim.OVER_WALL + World.OVER_EDGE
	var mouth := Sim.tunnel_half(t, lo, up)
	var vault := func(v: float) -> float: return 1.5 * (1.0 - v * v / (w * w))
	const STRIPS := 10
	for side in [-1.0, 1.0]:
		# where a line along the tunnel, v across it, leaves the road above
		var from := func(v: float) -> float:
			return (side * o * signf(along.cross(over_d)) - v * across.cross(over_d)) / along.cross(over_d)
		for q in STRIPS:
			var v0 := lerpf(-w, w, float(q) / STRIPS)
			var v1 := lerpf(-w, w, (q + 1.0) / STRIPS)
			var g := func(u: float, v: float, lift: float) -> Vector3: return v3(at + along * u + across * v, vault.call(v) + lift)
			var c0: float = from.call(v0)
			var c1: float = from.call(v1)
			var tint := Color("#8fd8f0") if q % 2 == 0 else Color("#a6e2f5")
			quad(clear, g.call(c0, v0, 0.0), g.call(side * mouth, v0, 0.0), g.call(side * mouth, v1, 0.0), g.call(c1, v1, 0.0), tint)
			# ribs of white ice, and a thick snowy one at the mouth
			for rib in [[mouth - 1.3, mouth + 0.1, 0.35, 0.95], [mouth - 5.2, mouth - 4.8, 0.05, 0.6]]:
				var u0: float = side * rib[0]
				var u1: float = side * rib[1]
				if u0 * side < maxf(c0 * side, c1 * side) + 0.5:
					continue
				var rc := Color(snow, rib[3])
				var h: float = rib[2]
				quad(clear, g.call(u0, v0, h), g.call(u1, v0, h), g.call(u1, v1, h), g.call(u0, v1, h), rc)
				if rib[2] > 0.2:
					# the mouth's face, hanging down in icicles
					var tip := -1.1 if q % 2 == 0 else -0.5
					quad(clear, g.call(u1, v0, h), g.call(u1, v1, h), g.call(u1, lerpf(v0, v1, 0.6), tip), g.call(u1, lerpf(v0, v1, 0.4), tip), Color(pale, 0.9))
	# the road above: its clear ice (the picture World paints on DECK_LAYER) between two ice kerbs
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in t.n:
		if t.glass[k] != 1:
			continue
		var j := (k + 1) % t.n
		quad(road, v3(t.pos(k, -o), 0.04), v3(t.pos(k, o), 0.04), v3(t.pos(j, o), 0.04), v3(t.pos(j, -o), 0.04), Color(1, 1, 1, 0.0))
		for sg in [-1.0, 1.0]:
			var block := Color(snow if (k / 2) % 2 == 0 else Color("#7cc9e6"), 0.98)
			var in0 := t.pos(k, sg * (o - 0.9))
			var in1 := t.pos(j, sg * (o - 0.9))
			var out0 := t.pos(k, sg * o)
			var out1 := t.pos(j, sg * o)
			quad(clear, v3(out0, -0.5), v3(out1, -0.5), v3(out1, 0.8), v3(out0, 0.8), Color(block.darkened(0.25), 0.98))
			quad(clear, v3(in0, 0.0), v3(in1, 0.0), v3(in1, 0.8), v3(in0, 0.8), Color(block.darkened(0.15), 0.98))
			quad(clear, v3(in0, 0.8), v3(in1, 0.8), v3(out1, 0.8), v3(out0, 0.8), block)
	var im := vcol_mat()
	im.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_node(ice, im)
	_deck_mats.clear()
	_floor_mat = _ice_mat(floor_st, "FLOOR", -2)
	_floor_mat.set_shader_parameter("pic", ground_vp.get_texture())
	_rich_params(_floor_mat)
	if bake and not world.night:
		_floor_mat.set_shader_parameter("sun_tint", bake.sun_tint(world))
	_deck_mats.append(_ice_mat(clear, "VAULT", 1))
	_deck_mats.append(_ice_mat(road, "ROAD", 0))
	_deck_mats[1].set_shader_parameter("pic", deck_vp.get_texture())


var _floor_mat: ShaderMaterial  # an ice tunnel's floor


func _ice_mat(st: SurfaceTool, kind: String, order: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ice_shader(kind)
	m.render_priority = order
	if world.night:
		m.set_shader_parameter("night_tex", world.night.light_map())
		m.set_shader_parameter("night_on", 1.0)
	_mesh_node(st, m, false)
	return m


## An ice tunnel's shaders: FLOOR the road that dips (the ground's own picture, bluer the deeper),
## ROAD the clear ice the road above crosses (its cracks and scratches whiter and less see-through),
## VAULT the rest of the roof (vertex colours; alpha under 1 = that solid, 1 = clear ice).
static func _ice_shader(kind: String) -> Shader:
	if _deck_shaders.has(kind):
		return _deck_shaders[kind]
	var sh := Shader.new()
	_deck_shaders[kind] = sh
	sh.code = "#define %s\n" % kind + """
shader_type spatial;
#ifdef FLOOR
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#else
render_mode unshaded, cull_disabled, depth_draw_never;
#endif
#ifdef FLOOR
""" + RICH_GROUND + """
#endif
uniform sampler2D pic : source_color, filter_linear;
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
uniform float seen = 1.0;
uniform vec3 sun_tint = vec3(1.0);
uniform vec3 deck_u;  // map point (x, y, 1) -> the picture's u, v
uniform vec3 deck_v;
uniform vec3 night_u;
uniform vec3 night_v;
varying vec3 at;
varying float deep;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = vec3(w.xz, 1.0);
	deep = clamp(-w.y / 4.6, 0.0, 1.0);
}
void fragment() {
	vec2 nuv = clamp(vec2(dot(at, night_u), dot(at, night_v)), vec2(0.0), vec2(1.0));
	vec3 l = mix(vec3(1.0), texture(night_tex, nuv).rgb, night_on);
	vec3 c = pow(COLOR.rgb, vec3(2.2));
#ifndef VAULT
	vec3 p = texture(pic, clamp(vec2(dot(at, deck_u), dot(at, deck_v)), vec2(0.0), vec2(1.0))).rgb;
#endif
#ifdef FLOOR
	c = rich_ground(p, at.xy) * sun_tint * mix(vec3(1.0), vec3(0.62, 0.86, 1.0), deep);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // lit as the ground is
	ALBEDO = c * (1.0 - night_on);
	EMISSION = c * l * night_on;
#endif
#ifdef ROAD
	float white = smoothstep(0.45, 0.95, min(p.r, min(p.g, p.b)));
	ALBEDO = p * l;
	ALPHA = mix(0.42 * seen, 0.95, white);
#endif
#ifdef VAULT
	ALBEDO = c * l;
	ALPHA = COLOR.a < 0.99 ? COLOR.a * mix(0.6, 1.0, seen) : 0.4 * seen;
#endif
}
"""
	return sh


func _new_deck_vp() -> void:
	deck_vp = SubViewport.new()
	deck_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	deck_vp.canvas_cull_mask = 1 | WORLD_LAYER | DECK_LAYER
	deck_vp.disable_3d = true
	deck_vp.transparent_bg = true
	deck_vp.msaa_2d = Viewport.MSAA_2X
	deck_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	deck_vp.world_2d = get_viewport().world_2d
	add_child(deck_vp)


## The raised road where the circuit crosses itself: its surface (deck_vp's picture of it, so tyre
## marks, ruts and dust are on it as on the ground) laid at the road's height, on a concrete bridge
## or a dirt jump's banks and timber. The deck turns see-through while you are under it (_sync_deck).
func _build_bridges() -> void:
	var t := world.track
	_new_deck_vp()
	var top := 0.0
	for v in t.hgt:
		top = maxf(top, v)
	var concrete := Color("#8d939b")
	var earth: Color = (world.theme.road as Color).darkened(0.08)
	var timber := Color("#8a6640")
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flat := func(i: int) -> bool: return t.hgt[(i + t.n) % t.n] >= top - 0.001
	for i in t.n:
		var j := (i + 1) % t.n
		if t.over[i] != 1:
			continue
		var hi := t.hgt[i]
		var hj := t.hgt[j]
		var oi := t.wall_at[i] + World.OVER_EDGE
		var oj := t.wall_at[j] + World.OVER_EDGE
		var deck: bool = flat.call(i) and flat.call(j)
		# how far it turns see-through: the deck and the ramps' upper ends (vertex alpha)
		var ci := Color(1, 1, 1, smoothstep(0.5, 0.95, hi / top))
		var cj := Color(1, 1, 1, smoothstep(0.5, 0.95, hj / top))
		var l0 := v3(t.pos(i, -oi), hi + 0.03)
		var r0 := v3(t.pos(i, oi), hi + 0.03)
		var l1 := v3(t.pos(j, -oj), hj + 0.03)
		var r1 := v3(t.pos(j, oj), hj + 0.03)
		var up := (r0 - l0).cross(l1 - l0).normalized()
		road.set_normal(up if up.y > 0.0 else -up)
		for q in [[l0, ci], [r0, ci], [r1, cj], [l0, ci], [r1, cj], [l1, cj]]:
			road.set_color(q[1])
			road.add_vertex(q[0])
		var side: Color = timber if t.jumps and deck else (earth if t.jumps else concrete.darkened(0.15))
		side.a = (ci.a + cj.a) * 0.5
		for sg in [-1.0, 1.0]:
			var a := t.pos(i, sg * oi)
			var b := t.pos(j, sg * oj)
			# the side: a beam where the road below passes, down to the ground on the ramps (earth
			# banks slope out, a bridge's walls stand straight)
			var bi := hi - 0.7 if deck else 0.0
			var bj := hj - 0.7 if deck else 0.0
			var lean := 0.7 if t.jumps and not deck else 0.0
			quad(st, v3(a, hi), v3(b, hj), v3(t.pos(j, sg * (oj + hj * lean)), bj), v3(t.pos(i, sg * (oi + hi * lean)), bi), side)
			# the railing: a low timber beam on a jump, a wall with a light top on a bridge
			var rail_h := 0.45 if t.jumps else 0.9
			var rail := Color(timber.lightened(0.15) if t.jumps else Color("#c9ced4"), side.a)
			var ai := t.pos(i, sg * (oi - 0.45))
			var aj := t.pos(j, sg * (oj - 0.45))
			quad(st, v3(ai, hi), v3(aj, hj), v3(aj, hj + rail_h), v3(ai, hi + rail_h), rail.darkened(0.12))
			quad(st, v3(a, hi), v3(b, hj), v3(b, hj + rail_h), v3(a, hi + rail_h), rail.darkened(0.2))
			var cap: Color = rail.lightened(0.12) if t.jumps or (i / 2) % 2 == 0 else Color(world.theme.wall, side.a)
			quad(st, v3(ai, hi + rail_h), v3(aj, hj + rail_h), v3(b, hj + rail_h), v3(a, hi + rail_h), cap)
		if not deck:
			continue
		# the end walls of the opening, facing the road that passes under
		for k in [[i, not flat.call(i - 1)], [j, not flat.call(j + 1)]]:
			if not k[1]:
				continue
			var o: float = t.wall_at[k[0]] + World.OVER_EDGE
			var c0 := t.pos(k[0], -o)
			var c1 := t.pos(k[0], o)
			quad(st, v3(c0, 0.0), v3(c1, 0.0), v3(c1, top), v3(c0, top), Color((timber if t.jumps else concrete).darkened(0.35), 0.0))
			if t.jumps:
				# a flag either side of the lip
				for sg in [-1.0, 1.0]:
					var p := t.pos(k[0], sg * (o + 0.3))
					lathe(st, p, [[0.09, 0.0], [0.09, top + 3.2]], Color(0.96, 0.96, 0.94, 0.0), 5)
					var f := Vector2(t.tx[k[0]], t.ty[k[0]])
					quad(st, v3(p, top + 3.1), v3(p + f * 1.7, top + 2.65), v3(p + f * 1.7, top + 2.55), v3(p, top + 2.1), Color("#ff6a13", 0.0))
	_deck_mats.clear()
	for m in [[road, true], [st, false]]:
		var mat := ShaderMaterial.new()
		mat.shader = _deck_shader(false)
		_rich_params(mat)
		if bake and not world.night:
			mat.set_shader_parameter("sun_tint", bake.sun_tint(world))
		mat.set_shader_parameter("pictured", 1.0 if m[1] else 0.0)
		if m[1]:
			mat.set_shader_parameter("deck_tex", deck_vp.get_texture())
		else:
			mat.render_priority = 1  # after the surface: what the deck hides stays hidden when it fades
		if world.night:
			mat.set_shader_parameter("night_tex", world.night.light_map())
			mat.set_shader_parameter("night_on", 1.0)
		_deck_mats.append(mat)
		var mi := _mesh_node(m[0], mat, false)
		# its shadow on the road below, whatever the deck's opacity
		var sh := MeshInstance3D.new()
		sh.mesh = mi.mesh
		var sm := StandardMaterial3D.new()
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sh.material_override = sm
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		sh.position.y = -0.4  # clear of the surface, or it would shade itself
		add_child(sh)


static var _deck_shaders := {}


## The raised road's shader: solid, taking the sun and the cars' shadows as the ground does, or
## see-through (the phones' renderer gives a see-through surface no sunlight: it shows its plain
## colours, which is what sunlit ground comes back as).
static func _deck_shader(clear: bool) -> Shader:
	if _deck_shaders.has(clear):
		return _deck_shaders[clear]
	var sh := Shader.new()
	_deck_shaders[clear] = sh
	sh.code = ("#define CLEAR\n" if clear else "") + """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, depth_draw_always;
// The raised road: its surface is deck_vp's picture of it from above, the rest is vertex colours.
// Vertex alpha says how much of it turns see-through while you drive under it.
""" + RICH_GROUND + """
uniform sampler2D deck_tex : source_color, filter_linear;
uniform sampler2D night_tex : filter_linear;
uniform float pictured = 0.0;
uniform vec3 sun_tint = vec3(1.0);  // the baked ground's warm sunlight, so the road up here matches
uniform float night_on = 0.0;
uniform float seen = 1.0;
uniform vec3 deck_u;  // map point (x, y, 1) -> the picture's u, v
uniform vec3 deck_v;
uniform vec3 night_u;
uniform vec3 night_v;
varying vec3 at;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = vec3(w.xz, 1.0);
}
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (pictured > 0.5) {
		c = texture(deck_tex, vec2(dot(at, deck_u), dot(at, deck_v))).rgb;
		c = rich_ground(c, at.xy);
	}
	vec2 nuv = clamp(vec2(dot(at, night_u), dot(at, night_v)), vec2(0.0), vec2(1.0));
	vec3 l = mix(vec3(1.0), texture(night_tex, nuv).rgb, night_on);
	c *= sun_tint;
	ROUGHNESS = 1.0;
	NORMAL *= dot(NORMAL, VIEW) < 0.0 ? -1.0 : 1.0;  // lit on the side you see, however its corners run
#ifdef CLEAR
	ALBEDO = vec3(0.0);
	EMISSION = c * l;
	ALPHA = mix(1.0, seen, COLOR.a);
#else
	ALBEDO = c * (1.0 - night_on);
	EMISSION = c * l * night_on;
#endif
}
"""
	return sh


## Every frame: the raised road's picture (only while some of it is in view) and its opacity,
## see-through while the car you follow passes under it.
func _sync_deck(ct: Transform2D, view: Vector2) -> void:
	var t := world.track
	var c := world.focus
	var near := false
	var under := false
	if c:
		for x in t.crossings:
			var d := Vector2(c.x, c.y).distance_to(t.pos(x[1]))
			near = near or d < 170.0
			under = under or (c.level == 0 and d < t.half * 2.0 + 14.0)
	deck_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	if deck_vp.size != Vector2i(view):
		deck_vp.size = Vector2i(view)
	_deck_seen = move_toward(_deck_seen, (0.6 if t.dips else 0.22) if under else 1.0, get_process_delta_time() * 4.0)
	# a raised point can sit just outside the ground's picture (low on the screen): a little wider
	var dt := Transform2D(0.0, Vector2.ONE * DECK_ROOM, 0.0, view * 0.5 * (1.0 - DECK_ROOM)) * ct
	deck_vp.canvas_transform = dt
	var nu := Vector3(ct.x.x, ct.y.x, ct.origin.x) / view.x
	var nv := Vector3(ct.x.y, ct.y.y, ct.origin.y) / view.y
	if _floor_mat:
		for k in ["deck_u", "night_u"]:
			_floor_mat.set_shader_parameter(k, nu)
		for k in ["deck_v", "night_v"]:
			_floor_mat.set_shader_parameter(k, nv)
	var sh := _deck_shader(_deck_seen < 1.0) if not t.dips else null
	for m in _deck_mats:
		if sh and m.shader != sh:
			m.shader = sh
		m.set_shader_parameter("seen", _deck_seen)
		m.set_shader_parameter("deck_u", Vector3(dt.x.x, dt.y.x, dt.origin.x) / view.x)
		m.set_shader_parameter("deck_v", Vector3(dt.x.y, dt.y.y, dt.origin.y) / view.y)
		m.set_shader_parameter("night_u", nu)
		m.set_shader_parameter("night_v", nv)


func _build_stand_and_crowd() -> void:
	var stand: Node2D = world.stand_node()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if stand:
		var xf := stand.transform
		var body := Color("#9aa1ab")
		var top := row_h(0) + 0.6
		var P := func(x: float, y: float) -> Vector2: return xf * Vector2(x, y)
		# the back wall and roof edge
		slab(st, P.call(-30, -5.7), P.call(30, -5.7), P.call(-30, -4.5), P.call(30, -4.5), 0.0, top, Color("#e9ecef"), body.darkened(0.2), true)
		for row in World.Stand.ROWS:
			var y0 := World.Stand.row_y(row) - 1.05 if row > 0 else -4.5
			var y1 := World.Stand.row_y(row) + 1.05 if row < World.Stand.ROWS - 1 else 4.5
			var h := row_h(row)
			slab(st, P.call(-30, y0), P.call(30, y0), P.call(-30, y1), P.call(30, y1), 0.0, h, body, body.darkened(0.12), true)
			var s0 := World.Stand.row_y(row) - 0.95
			var s1 := World.Stand.row_y(row) + 0.95
			quad(st, v3(P.call(-29.4, s0), h + 0.01), v3(P.call(29.4, s0), h + 0.01), v3(P.call(29.4, s1), h + 0.01), v3(P.call(-29.4, s1), h + 0.01),
				Color("#b4bac3") if row % 2 == 0 else Color("#a8aeb8"))
		var m := vcol_mat()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mesh_node(st, m)
	# the people: one MultiMesh, a simple figure each (body, head), bobbing and jumping as cars pass
	var crowd = world.crowd_node()
	if crowd == null or crowd.people().is_empty():
		return
	# two MultiMeshes: the shirts (instance colour) and the rest of the figure (legs, head)
	var shirt_st := SurfaceTool.new()
	shirt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	lathe(shirt_st, Vector2.ZERO, [[0.22, 0.75], [0.26, 1.2], [0.2, 1.42], [0.0, 1.45]], Color.WHITE, 7)
	var rest_st := SurfaceTool.new()
	rest_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	lathe(rest_st, Vector2.ZERO, [[0.16, 0.0], [0.16, 0.75]], Color(0.2, 0.22, 0.28), 6)
	lathe(rest_st, Vector2.ZERO, [[0.0, 1.45], [0.15, 1.5], [0.16, 1.62], [0.11, 1.75], [0.0, 1.8]], Color(0.95, 0.78, 0.62), 7)
	var people: Array = crowd.people()
	var inv := stand.transform.affine_inverse() if stand else Transform2D.IDENTITY
	var xfs: Array[Transform3D] = []
	for q in people:
		var p: Vector2 = q[0]
		var seat := 0.0
		if q[4] > 0.5 and stand:
			var ly: float = (inv * p).y
			var best := 0
			for row in World.Stand.ROWS:
				if absf(World.Stand.row_y(row) - ly) < absf(World.Stand.row_y(best) - ly):
					best = row
			seat = row_h(best) - 0.55  # sitting: the legs fold away
		xfs.append(Transform3D(Basis(Vector3.UP, -float(q[1])).scaled(Vector3.ONE * 1.15), Vector3(p.x, seat, p.y)))
	_crowd_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Spectators: they bob, and jump when a car comes near (as the 2D crowd did). The colour is the
// vertex colour times the instance's (the shirt; white for the rest of the figure).
uniform vec3 cars[8];
uniform int car_n = 0;
varying vec3 v_col;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dmin = 1e6;
	for (int k = 0; k < 8; k++) {
		if (k >= car_n) { break; }
		dmin = min(dmin, length(cars[k].xz - c.xz));
	}
	float ph = hash(c.xz) * 6.2832;
	float seated = step(0.2, c.y);
	float ex = 1.0 - smoothstep(6.0, 32.0, dmin);
	float jump = abs(sin(TIME * (6.5 + 2.0 * fract(ph * 7.0)) + ph)) * ex * (1.0 - 0.6 * seated);
	VERTEX.y += 0.05 * sin(TIME * 2.2 + ph) + jump * 0.45;
	v_col = COLOR.rgb;
}
void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
}
"""
	_crowd_mat.shader = sh
	for part in [[shirt_st, true], [rest_st, false]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = part[1]
		mm.mesh = part[0].commit()
		mm.instance_count = people.size()
		for k in people.size():
			mm.set_instance_transform(k, xfs[k])
			if part[1]:
				mm.set_instance_color(k, people[k][5])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _crowd_mat
		mi.layers |= CARS_3D  # they move: their shadows aren't baked either
		add_child(mi)


## A tier's height in the grandstand: the back row is the highest.
static func row_h(row: int) -> float:
	return 0.9 + (World.Stand.ROWS - 1 - row) * 0.75


## The corner boards stand up facing the cars coming; the clipping posts are real posts.
func _build_track_furniture() -> void:
	var t := world.track
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bd in World.CornerSigns.boards(t):
		var i: int = bd[0]
		var p: Vector2 = bd[1]
		var b: int = bd[2]
		var f := Vector2(cos(t.heading(i)), sin(t.heading(i)))
		var s := Vector2(-f.y, f.x)
		var w := 1.2
		var h0 := 0.8
		var h1 := 3.2
		var leg := Color("#5d636b")
		for sg in [-0.8, 0.8]:
			var lp: Vector2 = p + s * sg
			slab(st, lp - f * 0.06 - s * 0.06, lp - f * 0.06 + s * 0.06, lp + f * 0.06 - s * 0.06, lp + f * 0.06 + s * 0.06, 0.0, h0, leg, leg, true)
		# the board, its face toward the oncoming cars (-f), its back grey
		var bl := p - s * w
		var br := p + s * w
		slab(st, bl - f * 0.08, br - f * 0.08, bl + f * 0.08, br + f * 0.08, h0, h1, Color("#f4f4f0"), Color("#f4f4f0"), true)
		quad(st, v3(br + f * 0.09, h0), v3(bl + f * 0.09, h0), v3(bl + f * 0.09, h1), v3(br + f * 0.09, h1), Color("#9aa1ab"))
		var n := b + 1
		for k in n:
			var c := (float(k) - (n - 1) * 0.5) * 0.62
			var a0 := p + s * (c - 0.17) - f * 0.09
			var a1 := p + s * (c + 0.17) - f * 0.09
			quad(st, v3(a0, h0 + 0.3), v3(a1, h0 + 0.3), v3(a1, h1 - 0.3), v3(a0, h1 - 0.3), Color("#1b1b1e"))
	# clipping posts: striped orange and white, the white ring round orange on top
	for zd in Drift.zones(t):
		var p := t.pos(zd.apex, zd.dir * (t.half + 1.0))
		for k in 4:
			lathe(st, p, [[0.55, POST_H * k / 4.0], [0.55, POST_H * (k + 1) / 4.0]], Color("#ff6a13") if k % 2 == 0 else Color("#f4f4f0"), 16)
		lathe(st, p, [[0.4, POST_H], [0.4, POST_H + 0.02]], Color("#f4f4f0"), 16)
	var m := vcol_mat()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_node(st, m)


func _build_lamps() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in world.night.lamps:
		var post: Vector2 = l[0]
		var head: Vector2 = l[1]
		lathe(st, post, [[0.22, 0.0], [0.16, 7.0]], Color("#4a5059"), 6)
		var d := (head - post)
		var s := Vector2(-d.y, d.x).normalized() * 0.1
		slab(st, post - s, head - s, post + s, head + s, 6.9, 7.1, Color("#3c4148"), Color("#3c4148"), true)
		var hs := Vector2(-d.y, d.x).normalized() * 0.4
		var hf := d.normalized() * 0.7
		quad(glow, v3(head - hf - hs, 6.85), v3(head - hf + hs, 6.85), v3(head + hf + hs, 6.85), v3(head + hf - hs, 6.85), Color("#fff4dc"))
	_mesh_node(st, vcol_mat())
	var g := _mesh_node(glow, vcol_mat(true), false)
	(g.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED


# ---------------------------------------------------------------------------------------
# Cars: their 3D models, in your paint

## Every car's livery, painted by the car shader: `stripes` [the inner and outer edge of a pair of
## stripes either side of the middle] (metres; [0, x] = one broad stripe), and a race number in a
## white roundel [number, x, radius] seen from above. Guillaume, 2026-12-21: "bold racing stripes and
## number roundels". The numbers come from cars/numbers.png (tools/cars/race_numbers.py: the cell order
## is NUMBERS).
const LIVERY := {
	"notch": {"stripes": [0.0, 0.0], "number": [27, -0.32, 0.26]},
	"box": {"stripes": [0.0, 0.2], "number": [30, 1.2, 0.3]},
	"slide": {"stripes": [0.07, 0.24], "number": [90, -0.2, 0.33]},
	"rotor": {"stripes": [0.0, 0.0], "number": [13, -0.2, 0.33]},
	"kaiju": {"stripes": [0.07, 0.24], "number": [88, 1.72, 0.25]},
	"bubble": {"stripes": [0.07, 0.22], "number": [8, -1.35, 0.3]},
	"muscle": {"stripes": [0.08, 0.26], "number": [0, 0.0, 0.0]},
	"fastback": {"stripes": [0.07, 0.3], "number": [65, -0.35, 0.33]},
	"brute": {"stripes": [0.0, 0.3], "number": [0, 0.0, 0.0]},
	"outlaw": {"stripes": [0.1, 0.2], "number": [71, -0.52, 0.27]},
	"pocket": {"stripes": [0.0, 0.0], "number": [22, -0.5, 0.32]},
	"r10": {"stripes": [0.07, 0.2], "number": [12, -0.35, 0.32]},
	"ridge": {"stripes": [0.0, 0.0], "number": [31, -0.5, 0.33]},
	"storm": {"stripes": [0.0, 0.2], "number": [4, -0.85, 0.3]},
	"r20": {"stripes": [0.07, 0.24], "number": [7, 1.3, 0.3]},
	"dune": {"stripes": [0.0, 0.0], "number": [10, -1.2, 0.24]},
	"scamp": {"stripes": [0.0, 0.0], "number": [5, 0.72, 0.2]},
	"rail": {"stripes": [0.0, 0.0], "number": [9, 0.62, 0.17]},
	"stinger": {"stripes": [0.0, 0.0], "number": [14, -0.35, 0.22]},
	"talon": {"stripes": [0.0, 0.0], "number": [1, 0.95, 0.17]},
	"frost": {"stripes": [0.0, 0.0], "number": [3, -0.6, 0.32]},
	"sleet": {"stripes": [0.07, 0.2], "number": [6, -0.35, 0.3]},
	"fjord": {"stripes": [0.0, 0.0], "number": [21, -0.25, 0.33]},
	"taiga": {"stripes": [0.0, 0.0], "number": [17, 1.45, 0.3]},
	"aurora": {"stripes": [0.07, 0.24], "number": [11, 1.4, 0.3]},
	"mule": {"stripes": [0.0, 0.0], "number": [2, 0.1, 0.3]},
	"ranch": {"stripes": [0.1, 0.24], "number": [42, 0.1, 0.33]},
	"hauler": {"stripes": [0.0, 0.0], "number": [18, 0.0, 0.36]},
	"yeti": {"stripes": [0.0, 0.0], "number": [77, -0.12, 0.3]},
	"mammoth": {"stripes": [0.08, 0.28], "number": [99, 1.55, 0.32]},
}
const NUMBERS := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 17, 18, 21, 22, 27, 30, 31, 42, 65, 71, 77, 88, 90, 99]
const NUMBER_GRID := Vector2(6, 5)


## A car of the garage in a paint: its model (cars/models/<id>.glb, made by
## tools/cars/prepare_models.py). Its paint, stripes and number are the shader's. Meta: `front`, the
## two steered wheels; `mats`, every material (the night's light map goes to each).
static func make_car(model: int, col: Color) -> Node3D:
	var id: String = Garage.MODELS[clampi(model, 0, Garage.MODELS.size() - 1)].id
	if not LIVERY.has(id):  # a retired car: no model, never raced
		id = Garage.MODELS[Garage.STARTER].id
	var root: Node3D = (load("res://cars/models/%s.glb" % id) as PackedScene).instantiate()
	var paint := ShaderMaterial.new()
	paint.shader = CAR_SHADER
	paint.set_shader_parameter("paint", Color(col, 1.0))
	paint.set_shader_parameter("painted", 1.0)
	paint.set_shader_parameter("stripe_col", stripe_for(col))
	var lv: Dictionary = LIVERY[id]
	paint.set_shader_parameter("stripes", Vector2(lv.stripes[0], lv.stripes[1]))
	var cell := NUMBERS.find(lv.number[0])
	paint.set_shader_parameter("number_at", Vector2(lv.number[1], lv.number[2]))
	paint.set_shader_parameter("number_cell", Vector2(cell % int(NUMBER_GRID.x), cell / int(NUMBER_GRID.x)))
	paint.set_shader_parameter("numbers", NUMBER_TEX)
	var details := ShaderMaterial.new()
	details.shader = CAR_SHADER
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			mi.set_surface_override_material(k, paint if mi.mesh.surface_get_material(k).resource_name == "Paint" else details)
	var front: Array[Node3D] = [root.find_child("Wheel_FL", true, false), root.find_child("Wheel_FR", true, false)]
	root.set_meta("front", front)
	root.set_meta("mats", [paint, details])
	return root


## White stripes, dark ones on the light paints.
static func stripe_for(col: Color) -> Color:
	return Color("#23262d") if col.get_luminance() > 0.6 else Color("#f6f4ec")
