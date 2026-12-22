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
const BRIDGE_TOP := 5.0  # m: a bridge deck's height at the top of its ramps
const WALL_H := 1.0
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
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var ground_vp: SubViewport
var ground_mat: ShaderMaterial
var _built := false
var _cars: Array = []  # [Sim.Car, Node3D, front wheels: Array[Node3D]]
var _race: Sim.Race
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
	ground_vp.canvas_cull_mask = 0xFFFFFFFF & ~FLAT_ONLY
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
	cam.current = on
	ground_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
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
		add_child(node)
		_cars.append([c, node, node.get_meta("front")])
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
	if ground_vp.size != Vector2i(view):
		ground_vp.size = Vector2i(view)
	# the 2D camera's view of the map (what Camera2D will set this frame): a screen point s is the
	# map point centre + rotation * (s - middle) / zoom
	var c2 := world.cam
	var centre := c2.position + c2.offset.rotated(c2.rotation)
	var ct := (Transform2D(c2.rotation, Vector2.ONE / c2.zoom, 0.0, centre) * Transform2D(0.0, -view * 0.5)).affine_inverse()
	ground_vp.canvas_transform = ct
	_place_camera(ct, view)
	_sync_cars(ct, view)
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
	if _ground_sheet:
		var ax := inv.basis_xform(Vector2(view.x, 0.0))
		var ay := inv.basis_xform(Vector2(0.0, view.y))
		_ground_sheet.transform = Transform3D(Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(ay.x, 0.0, ay.y)), Vector3(mid.x, 0.0, mid.y))


func _sync_cars(ct: Transform2D, view: Vector2) -> void:
	# a map point's place in the night's light map: the 2D camera's view of it, over the screen size
	var nu := Vector3(ct.x.x, ct.y.x, ct.origin.x) / view.x
	var nv := Vector3(ct.x.y, ct.y.y, ct.origin.y) / view.y
	for e in _cars:
		var c: Sim.Car = e[0]
		var node: Node3D = e[1]
		var y := 0.0
		if c.level == 1 and world.bridge_hgt.size() > c.idx:
			y = world.bridge_hgt[c.idx] * BRIDGE_TOP
		node.position = Vector3(c.x, y, c.y)
		node.rotation = Vector3(0.0, -c.h, 0.0)
		if world.night:
			for m: ShaderMaterial in node.get_meta("mats"):
				m.set_shader_parameter("night_u", nu)
				m.set_shader_parameter("night_v", nv)
		for wn: Node3D in e[2]:
			wn.rotation.y = -c.steer * 0.45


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
	env.ambient_light_color = Night.AMBIENT if night else Color.WHITE
	env.ambient_light_energy = 1.0 if night else AMBIENT
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam.environment = env
	sun = DirectionalLight3D.new()
	sun.light_energy = 0.0 if night else SUN_ENERGY * (SUN_COMPAT if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0)
	sun.shadow_enabled = not night
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.shadow_blur = 1.5
	sun.visible = not night
	# light travelling down and toward +x, +y on the map: a metre of height throws SUN of shadow
	var d := Vector3(SUN.x, -1.0, SUN.y).normalized()
	sun.look_at_from_position(Vector3.ZERO, d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	add_child(sun)
	_build_ground()
	_build_walls()
	if t.over.count(1) > 0:
		_build_bridges()
	_build_scenery()
	_build_stand_and_crowd()
	_build_track_furniture()
	if night:
		_build_lamps()


func _build_ground() -> void:
	ground_vp.world_2d = get_viewport().world_2d
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The flat world (World drawn into ground_vp) laid on the ground: one sheet exactly under the
// 2D camera's picture of the map, its corners the picture's corners.
uniform sampler2D ground_tex : source_color, filter_linear;
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
void fragment() {
	vec3 c = texture(ground_tex, UV).rgb;
	// at night the 2D night's light map (the same view of the map) has lit it already
	c *= mix(vec3(1.0), texture(night_tex, UV).rgb, night_on);
	ALBEDO = c * (1.0 - night_on);
	EMISSION = c * night_on;
	ROUGHNESS = 1.0;
}
"""
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = sh
	ground_mat.set_shader_parameter("ground_tex", ground_vp.get_texture())
	if world.night:
		ground_mat.set_shader_parameter("night_tex", world.night.light_map())
		ground_mat.set_shader_parameter("night_on", 1.0)
	# one sheet under the picture, moved and sized to it every frame (_place_camera)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	var gi := MeshInstance3D.new()
	gi.mesh = pm
	_ground_sheet = gi
	gi.material_override = ground_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)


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


func _build_walls() -> void:
	var t := world.track
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tyre := Color("#2b2e33")
	var stripe: Color = world.theme.wall
	for sg in [-1.0, 1.0]:
		for i in t.n:
			var j := (i + 1) % t.n
			if t.over[i] != 0 or t.over[j] != 0:
				continue
			var o0: float = sg * t.wall
			var o1: float = sg * (t.wall + 1.5)
			var a0 := t.pos(i, o0)
			var b0 := t.pos(j, o0)
			var a1 := t.pos(i, o1)
			var b1 := t.pos(j, o1)
			# keep the strip's winding the same on both sides
			if sg < 0.0:
				slab(st, b0, a0, b1, a1, 0.0, WALL_H, tyre, tyre)
			else:
				slab(st, a0, b0, a1, b1, 0.0, WALL_H, tyre, tyre)
			# the stripe: along the top and round the road-side face
			var s0 := t.pos(i, sg * (t.wall + 0.55))
			var s1 := t.pos(j, sg * (t.wall + 0.55))
			var u0 := t.pos(i, sg * (t.wall + 0.9))
			var u1 := t.pos(j, sg * (t.wall + 0.9))
			var hs := WALL_H + 0.01
			if sg < 0.0:
				quad(st, v3(s1, hs), v3(s0, hs), v3(u0, hs), v3(u1, hs), stripe)
				quad(st, v3(b0 + (b0 - b1) * 0.0, WALL_H * 0.4), v3(a0, WALL_H * 0.4), v3(a0, WALL_H * 0.7), v3(b0, WALL_H * 0.7), stripe)
			else:
				quad(st, v3(s0, hs), v3(s1, hs), v3(u1, hs), v3(u0, hs), stripe)
				quad(st, v3(a0, WALL_H * 0.4), v3(b0, WALL_H * 0.4), v3(b0, WALL_H * 0.7), v3(a0, WALL_H * 0.7), stripe)
	var m := vcol_mat()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_node(st, m)


func _build_bridges() -> void:
	var t := world.track
	var hg := world.bridge_hgt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road: Color = world.theme.road
	var edge := Color("#8d939b")
	var rail := Color("#c9ced4")
	var o := t.wall + 1.0
	for i in t.n:
		var j := (i + 1) % t.n
		if t.over[i] != 1 or t.over[j] != 1:
			continue
		var hi := hg[i] * BRIDGE_TOP
		var hj := hg[j] * BRIDGE_TOP
		var l0 := t.pos(i, -o)
		var r0 := t.pos(i, o)
		var l1 := t.pos(j, -o)
		var r1 := t.pos(j, o)
		# the deck: concrete edges, the road between its lines, a thick underside
		quad(st, Vector3(l0.x, hi, l0.y), Vector3(r0.x, hi, r0.y), Vector3(r1.x, hj, r1.y), Vector3(l1.x, hj, l1.y), edge)
		var rl0 := t.pos(i, -t.half)
		var rr0 := t.pos(i, t.half)
		var rl1 := t.pos(j, -t.half)
		var rr1 := t.pos(j, t.half)
		quad(st, Vector3(rl0.x, hi + 0.02, rl0.y), Vector3(rr0.x, hi + 0.02, rr0.y), Vector3(rr1.x, hj + 0.02, rr1.y), Vector3(rl1.x, hj + 0.02, rl1.y), road)
		for sg in [-1.0, 1.0]:
			var e0 := t.pos(i, sg * (t.half - 0.35))
			var e1 := t.pos(j, sg * (t.half - 0.35))
			var f0 := t.pos(i, sg * (t.half - 0.15))
			var f1 := t.pos(j, sg * (t.half - 0.15))
			quad(st, Vector3(e0.x, hi + 0.03, e0.y), Vector3(f0.x, hi + 0.03, f0.y), Vector3(f1.x, hj + 0.03, f1.y), Vector3(e1.x, hj + 0.03, e1.y), Color("#f4f4f0"))
		# sides and railings
		for sg in [-1.0, 1.0]:
			var a := t.pos(i, sg * o)
			var b := t.pos(j, sg * o)
			quad(st, Vector3(a.x, hi - 0.7, a.y), Vector3(b.x, hj - 0.7, b.y), Vector3(b.x, hj, b.y), Vector3(a.x, hi, a.y), edge.darkened(0.2))
			var ai := t.pos(i, sg * (o - 0.35))
			var bi := t.pos(j, sg * (o - 0.35))
			quad(st, Vector3(ai.x, hi, ai.y), Vector3(bi.x, hj, bi.y), Vector3(bi.x, hj + 0.9, bi.y), Vector3(ai.x, hi + 0.9, ai.y), rail)
			quad(st, Vector3(ai.x, hi + 0.9, ai.y), Vector3(bi.x, hj + 0.9, bi.y), Vector3(b.x, hj + 0.9, b.y), Vector3(a.x, hi + 0.9, a.y), rail.lightened(0.1))
		quad(st, Vector3(l0.x, hi - 0.7, l0.y), Vector3(l1.x, hj - 0.7, l1.y), Vector3(r1.x, hj - 0.7, r1.y), Vector3(r0.x, hi - 0.7, r0.y), edge.darkened(0.35))
		# piers every 12 m where the deck is up
		if hi > 2.0 and int(i * t.ds) % 12 == 0 and int(j * t.ds) % 12 != 0:
			for sg in [-0.6, 0.6]:
				var c := t.pos(i, sg * o)
				lathe(st, c, [[0.6, 0.0], [0.6, hi - 0.7]], Color("#a7adb5"), 8)
	var m := vcol_mat()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_node(st, m)


## Trees, pines, rocks and heather where World.Props put them.
func _build_scenery() -> void:
	var props: Node = world.props_node()
	if props == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kind: String = world.theme.kind
	var low: float = world.theme.get("prop_h", 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(world.track.def.id) + 13
	var trunk_col := Color("#5b4532")
	for it in props.items:
		var p: Vector2 = it[0]
		var r: float = it[1]
		var col: Color = it[2]
		var turn := rng.randf() * TAU
		if kind == "rock" or (low < 0.5 and col.s < 0.15):
			var vr := r * rng.randf_range(0.55, 0.8)
			lathe(st, p, [[r, -0.2], [r * 0.86, vr * 0.5], [r * 0.5, vr * 0.92], [0.0, vr]], col, 7, turn)
		elif kind == "pine" and low >= 0.5:
			var base := 0.9
			var ht := r * rng.randf_range(2.4, 3.0)
			var tier := (ht - base) / 2.2
			lathe(st, p, [[0.28, 0.0], [0.24, base + 0.4]], trunk_col, 5, turn)
			for k in 3:
				var b := base + k * tier * 0.6
				lathe(st, p, [[r * (1.0 - 0.24 * k), b], [r * (0.42 - 0.1 * k), b + tier * 0.75], [0.0, b + tier]], col.lightened(0.05 * k), 9, turn + k)
		else:
			var hb := (1.6 + r * 0.35) * low
			var vr2 := r * 0.95 * (low if low < 0.5 else 1.0)
			var hc := hb + vr2 * 0.5
			var rings := []
			for a in [-0.55, 0.0, 0.5, 0.95, 1.3, PI / 2.0]:
				rings.append([r * cos(a), hc + vr2 * sin(a)])
			if low >= 0.5:
				lathe(st, p, [[0.32, 0.0], [0.28, hb + 0.4]], trunk_col, 5, turn)
			lathe(st, p, rings, col, 11, turn)
	_mesh_node(st, vcol_mat())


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
