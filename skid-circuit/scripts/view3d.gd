class_name View3D
extends Node3D
## The race in 3D (Guillaume, 2026-12-16: "Go full 3d", after the tilted camera showed how flat
## everything was). Settings > Camera > 3D. The camera is the tilted camera's: World.update_camera
## still frames the flat map as before (the same view he liked), and this camera is the
## perspective camera that sees exactly that patch of ground from above and behind the car
## (see _place_camera). The road surface, kerbs, lines, skid marks, dirt and dust stay the flat
## pictures they always were: World's ground is drawn into a texture (ground_vp, sharing the
## game's 2D world) laid on the 3D ground. Everything that stands up is built in 3D here: the
## cars (from their designs: tools/cars/shapes3d.py -> CarShapes), tyre walls, bridges, trees,
## rocks, the grandstand and its crowd, the people at the corners, corner boards, clipping
## posts, lamp posts. Real shadows from one sun, where the 2D shadows always fell.
##
## World's 2D nodes that this replaces are on the FLAT_ONLY visibility layer: the ground texture
## leaves them out. With any other camera this node is hidden and costs nothing.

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
static var _car_meshes := {}  # model id -> [body ArrayMesh, wheel spots]
static var _wheel_mesh: ArrayMesh
static var _car_shader: Shader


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
			for m in _car_mats(node):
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
## the tilted camera warped it (tilt.gdshader): depth over the bottom row's is r = World.TILT_R at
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
			for m in _car_mats(node):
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
# Cars: each built from its design (CarShapes), its picture laid over the top

## Body proportions by class: [sill, waist, roof, nose drop, wheel radius] (metres).
const CLASS_3D := {
	"street": [0.2, 0.78, 1.32, 0.16, 0.32],
	"muscle": [0.22, 0.82, 1.3, 0.1, 0.34],
	"rally": [0.26, 0.86, 1.42, 0.14, 0.33],
	"buggy": [0.32, 0.72, 1.05, 0.1, 0.34],
	"ice": [0.26, 0.86, 1.42, 0.14, 0.33],
	"pickup": [0.38, 1.02, 1.82, 0.12, 0.4],
}


static func make_car(model: int, col: Color) -> Node3D:
	var m: Dictionary = Garage.MODELS[clampi(model, 0, Garage.MODELS.size() - 1)]
	var id: String = m.id
	if use_models and ResourceLoader.exists(MODELLED % id):
		return _make_modelled(id, col)
	if not _car_meshes.has(id):
		_car_meshes[id] = build_car_mesh(id, Sim.class_of(model))
	var built: Array = _car_meshes[id]
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = built[0]
	var mat := ShaderMaterial.new()
	mat.shader = car_shader()
	mat.set_shader_parameter("tex", Garage.texture(model, false))
	mat.set_shader_parameter("mask", Garage.texture(model, true))
	mat.set_shader_parameter("ao_tex", Garage.ao(model))
	mat.set_shader_parameter("paint", Color(col, 1.0))
	body.set_surface_override_material(0, mat)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#1c2530")
	glass.roughness = 0.15
	glass.metallic_specular = 0.9
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	if built[0].get_surface_count() > 1:
		body.set_surface_override_material(1, glass)
	root.add_child(body)
	var front: Array[Node3D] = []
	if _wheel_mesh == null:
		_wheel_mesh = _build_wheel()
	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.vertex_color_use_as_albedo = true
	tyre_mat.roughness = 0.9
	for w in built[1]:
		var wn := MeshInstance3D.new()
		wn.mesh = _wheel_mesh
		wn.material_override = tyre_mat
		wn.scale = Vector3(w[2], w[2], w[3])  # radius, radius, width
		var pivot := Node3D.new()
		pivot.position = Vector3(w[0], w[2], w[1])
		pivot.add_child(wn)
		if w[1] < 0.0:
			wn.rotation.y = PI  # hub caps outward
		root.add_child(pivot)
		if w[0] > 0.0:
			front.append(pivot)
	root.set_meta("front", front)
	return root


## A car's materials that the night lights: the body's car shader, or every surface of a modelled car.
static func _car_mats(car: Node3D) -> Array:
	if car.has_meta("mats"):
		return car.get_meta("mats")
	for n in car.get_children():
		if n is MeshInstance3D:
			return [(n as MeshInstance3D).get_surface_override_material(0)]
	return []


# ---------------------------------------------------------------------------------------
# Modelled cars (Guillaume, 2026-12-21: "I want the 3D models to be very detailed but smooth"):
# a real model from tools/cars/model3d.py (cars/models/<id>.glb) in place of the body extruded from
# the plan. One smooth body with its detail as geometry, ambient occlusion baked in its vertex
# colours, and its own wheels (wheel_fl, wheel_fr, wheel_rl, wheel_rr). Its materials are named
# after what they are; the paint takes the car's colour, the rest keep the model's own.

const MODELLED := "res://cars/models/%s.glb"
# material name -> [colour, roughness, specular, glows by day (lamps)]
const MODEL_MATS := {
	"paint": [Color(), 0.85, 0.2, 0.0],  # the car's colour, a touch deeper (PAINT_K)
	"glass": [Color("#1a222c"), 0.12, 0.7, 0.0],
	"trim": [Color("#17191c"), 0.75, 0.25, 0.0],
	"well": [Color("#0b0b0c"), 0.95, 0.0, 0.0],
	"lamp": [Color("#f4f6fa"), 0.15, 0.8, 0.45],
	"lamp_in": [Color("#b9c0c9"), 0.15, 0.8, 0.15],
	"tail": [Color("#c8141c"), 0.2, 0.6, 0.35],
	"chrome": [Color("#c4c8ce"), 0.25, 0.9, 0.0],
	"tyre": [Color("#1b1c1e"), 0.9, 0.1, 0.0],
	"rim": [Color("#a9aeb6"), 0.35, 0.7, 0.0],
	"disc": [Color("#55575b"), 0.5, 0.4, 0.0],
}
const PAINT_K := 0.86
static var _models := {}  # id -> PackedScene
static var use_models := true  # false: every car extruded from its plan (before/after probes)
static var _model_shader: Shader


static func _make_modelled(id: String, col: Color) -> Node3D:
	if not _models.has(id):
		_models[id] = load(MODELLED % id)
	var scene: Node3D = (_models[id] as PackedScene).instantiate()
	var root := Node3D.new()
	var mats := []
	var by_name := {}
	var front: Array[Node3D] = []
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var xf := mi.global_transform if mi.is_inside_tree() else _scene_xf(mi, scene)
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.transform = Transform3D.IDENTITY
		for k in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(k)
			var mname := src.resource_name if src else "paint"
			if not by_name.has(mname):
				by_name[mname] = _model_mat(mname, col)
				mats.append(by_name[mname])
			mi.set_surface_override_material(k, by_name[mname])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# every part hangs from a pivot at its own place, so a front wheel steers round its centre
		var pivot := Node3D.new()
		pivot.transform = Transform3D(Basis.IDENTITY, xf.origin)
		mi.transform = Transform3D(xf.basis, Vector3.ZERO)
		pivot.add_child(mi)
		root.add_child(pivot)
		if mi.name.begins_with("wheel_f"):
			front.append(pivot)
	scene.free()
	root.set_meta("front", front)
	root.set_meta("mats", mats)
	return root


## A node's transform relative to the scene root (the scene is not in the tree yet).
static func _scene_xf(n: Node3D, top: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _model_mat(mname: String, col: Color) -> ShaderMaterial:
	var d: Array = MODEL_MATS.get(mname, MODEL_MATS.trim)
	var m := ShaderMaterial.new()
	m.shader = model_shader()
	# the other cars' paint keeps ~85% of the picked colour (their picture's shading): match it
	m.set_shader_parameter("base", Color(col.r * PAINT_K, col.g * PAINT_K, col.b * PAINT_K) if mname == "paint" else d[0])
	m.set_shader_parameter("rough", d[1])
	m.set_shader_parameter("spec", d[2])
	m.set_shader_parameter("glow", d[3])
	m.resource_name = mname
	return m


static func model_shader() -> Shader:
	if _model_shader:
		return _model_shader
	_model_shader = Shader.new()
	_model_shader.code = """
shader_type spatial;
render_mode diffuse_lambert;
// A modelled car (View3D._make_modelled): flat colours, the model's baked ambient occlusion in its
// vertex colours, lit like the other cars (the sun-following day lift, the night's light map).
uniform vec4 base : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform float rough = 0.85;
uniform float spec = 0.2;
uniform float glow = 0.0;
uniform float day_lift = 0.8;
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
uniform vec3 night_u;
uniform vec3 night_v;
uniform vec3 sun_dir = vec3(-0.36, 0.8, -0.48);
varying vec3 v_wn;
varying vec2 luv;
varying float v_ao;
void vertex() {
	v_ao = COLOR.r;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	luv = vec2(dot(vec3(wp.xz, 1.0), night_u), dot(vec3(wp.xz, 1.0), night_v));
}
void fragment() {
	vec3 col = base.rgb;
	// the baked occlusion, toward a deeper colour rather than grey (as the other cars' paint)
	float ao = mix(0.3, 1.0, smoothstep(0.15, 0.95, v_ao));
	vec3 rich = col * col / max(max(col.r, max(col.g, col.b)), 0.01);
	col = mix(col, rich, clamp((1.0 - ao) * 0.9, 0.0, 1.0)) * mix(1.0, ao, 0.85);
	ALBEDO = col;
	float sunk = clamp(dot(normalize(v_wn), normalize(sun_dir)), 0.0, 1.0);
	if (night_on > 0.0) {
		EMISSION = ALBEDO * texture(night_tex, clamp(luv, vec2(0.0), vec2(1.0))).rgb * night_on + base.rgb * glow * 2.0;
	} else {
		EMISSION = ALBEDO * (day_lift * mix(0.3, 1.0, sunk) + glow);
	}
	ROUGHNESS = rough;
	SPECULAR = spec;
}
"""
	return _model_shader


static func car_shader() -> Shader:
	if _car_shader:
		return _car_shader
	_car_shader = Shader.new()
	_car_shader.code = """
shader_type spatial;
render_mode diffuse_lambert, cull_disabled;
// A car's 3D body wearing its own picture (shaders/car_paint.gdshader's tint): seen from above,
// the drawing is mapped straight down onto it; the sides take the colour just inside the edge, so
// lamps and paint run down them.
uniform sampler2D tex : filter_linear_mipmap;
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform float ref = 0.70;
uniform float depth = 0.6;
// at night a car catches the light of the night's light map (lamps, every car's headlights and
// its own glow; Night), as the ground does, read at the car's place on the map: the cars are lit
// by the circuit's lamps and each other's beams for the price of one texture lookup (Guillaume,
// 2026-12-16: "Cars too dark at night", and he expected the lamps and headlights to light them)
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
uniform vec3 night_u;  // map point (x, y, 1) -> the light map's u, v
uniform vec3 night_v;
// by day the sun and the white ambient leave the paint at about 80% of its picked colour, duller
// than the flat view and than the same car at night (Guillaume, 2026-12-17: "in daylight the car
// colours are quite dull while racing"): a share of the body's own colour shines, most where the
// sun hits it. A flat lift made the paint look "a bit flat" (2026-12-18); a clear-coat shine
// "looks fake", he asked for ambient occlusion and "no shininess": by day the body darkens softly
// where it meets its own edges and the cabin, and lower down the sides.
uniform float day_lift = 0.8;
uniform sampler2D ao_tex : filter_linear, hint_default_white;
uniform vec3 sun_dir = vec3(-0.36, 0.8, -0.48);  // toward the sun (View3D.SUN)
varying vec3 v_wn;
varying vec2 puv;
varying vec2 luv;
varying float v_side;
varying float v_h;
void vertex() {
	vec2 p = VERTEX.xz;
	float s = clamp(1.0 - abs(NORMAL.y), 0.0, 1.0);
	p -= normalize(NORMAL.xz + vec2(1e-5)) * 0.16 * s;
	puv = vec2(p.x / 5.0 + 0.5, p.y / 2.5 + 0.5);
	v_side = s;
	v_h = VERTEX.y;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	luv = vec2(dot(vec3(wp.xz, 1.0), night_u), dot(vec3(wp.xz, 1.0), night_v));
}
vec3 to_linear(vec3 c) { return pow(c, vec3(2.2)); }
void fragment() {
	vec4 c = texture(tex, puv);
	float m = texture(mask, puv).r;
	vec3 pc = pow(paint.rgb, vec3(1.0 / 2.2));  // the paint uniform arrives linear
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float s = mix(1.0, lum / ref, depth);
	vec3 base = pc * clamp(s, 0.0, 1.0);
	base = mix(base, vec3(1.0), clamp((s - 1.0) * 0.8, 0.0, 0.35));
	float hl = clamp((lum - 0.85) / 0.15, 0.0, 1.0);
	vec3 painted = mix(base, vec3(1.0), hl);
	vec3 col = mix(c.rgb, painted, m);
	if (c.a < 0.3) { col = mix(pc, vec3(0.1), 0.3); }
	// the sides: a dark trim strip in the picture would make a black wall of a bumper; keep it
	// mostly paint, lamps and light trim still show
	float lumc = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, pc * 0.75, v_side * (1.0 - m) * smoothstep(0.3, 0.08, lumc) * 0.75);
	// the sills are darker
	col *= mix(1.0, 0.55, v_side * (1.0 - smoothstep(0.15, 0.45, v_h)));
	vec3 n = normalize(v_wn);
	float sunk = clamp(dot(n, normalize(sun_dir)), 0.0, 1.0);
	if (night_on <= 0.0) {
		// baked ambient occlusion (Garage.ao): the body's edges and the paint round the glass
		float ao = mix(0.6, 1.0, smoothstep(0.3, 0.9, texture(ao_tex, puv).r));
		// the sides see less sky the lower they go
		ao *= mix(1.0, mix(0.7, 1.0, smoothstep(0.1, 0.6, v_h)), v_side);
		// toward a deeper, richer paint rather than grey (Guillaume, 2026-12-18: "un tout petit
		// peu grisâtre")
		float occ = (1.0 - ao) / 0.4;
		vec3 rich = col * col / max(max(col.r, max(col.g, col.b)), 0.01);
		col = mix(col, rich, clamp(occ * m * 0.65, 0.0, 1.0)) * mix(1.0, ao, 0.85);
	}
	ALBEDO = to_linear(col);
	if (night_on > 0.0) {
		EMISSION = ALBEDO * texture(night_tex, clamp(luv, vec2(0.0), vec2(1.0))).rgb * night_on;
	} else {
		// the lift follows the sun, so the shaded flanks stay darker than the lit top
		EMISSION = ALBEDO * day_lift * mix(0.3, 1.0, sunk);
	}
	ROUGHNESS = 0.85;  // matt paint, no shine (Guillaume, 2026-12-18)
	SPECULAR = 0.2;
}
"""
	return _car_shader


static func _pts(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(0, flat.size(), 2):
		out.append(Vector2(flat[k], flat[k + 1]))
	return out


## Every k-th point of a dense outline (the designs' curves have hundreds).
static func _thin(p: PackedVector2Array, keep: int) -> PackedVector2Array:
	if p.size() <= keep:
		return p
	var out := PackedVector2Array()
	var step := float(p.size()) / keep
	for k in keep:
		out.append(p[int(k * step)])
	return out


## Resampled to n points evenly along its length, starting from its frontmost point.
static func _resample(p: PackedVector2Array, n: int) -> PackedVector2Array:
	var start := 0
	for k in p.size():
		if p[k].x > p[start].x + 1e-4 or (absf(p[k].x - p[start].x) < 1e-4 and absf(p[k].y) < absf(p[start].y)):
			start = k
	var q := PackedVector2Array()
	for k in p.size():
		q.append(p[(start + k) % p.size()])
	q.append(q[0])
	var total := 0.0
	for k in q.size() - 1:
		total += q[k].distance_to(q[k + 1])
	var out := PackedVector2Array()
	var seg := 0
	var acc := 0.0
	for k in n:
		var want := total * k / n
		while seg < q.size() - 2 and acc + q[seg].distance_to(q[seg + 1]) < want:
			acc += q[seg].distance_to(q[seg + 1])
			seg += 1
		var l := q[seg].distance_to(q[seg + 1])
		out.append(q[seg].lerp(q[seg + 1], 0.0 if l < 1e-6 else (want - acc) / l))
	return out


static func _ccw(p: PackedVector2Array) -> PackedVector2Array:
	var a := 0.0
	for k in p.size():
		var q := p[(k + 1) % p.size()]
		a += p[k].x * q.y - q.x * p[k].y
	if a < 0.0:
		p.reverse()
	return p


## Outward normals of a polygon's corners (counter-clockwise in x, y).
static func _normals(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in p.size():
		var a := p[(k - 1 + p.size()) % p.size()]
		var b := p[(k + 1) % p.size()]
		var t := (b - a).normalized()
		out.append(Vector2(t.y, -t.x))
	return out


static func build_car_mesh(id: String, cls: String) -> Array:
	var sp: Dictionary = CarShapes.SHAPES.get(id, {})
	var dims: Array = CLASS_3D.get(cls, CLASS_3D.street)
	var sill: float = dims[0]
	var waist: float = dims[1]
	var roof_h: float = dims[2]
	var drop: float = dims[3]
	var wr: float = dims[4]
	var outline: PackedVector2Array
	if sp.has("outline"):
		outline = _ccw(_thin(_pts(sp.outline), 72))
	else:  # a retired car drawn before the designs: a rounded box
		outline = _ccw(PackedVector2Array(World.round_rect_points(Rect2(-2.2, -0.9, 4.4, 1.8), 0.4)))
	var xf := -INF
	var xr := INF
	var hw := 0.0
	for p in outline:
		xf = maxf(xf, p.x)
		xr = minf(xr, p.x)
		hw = maxf(hw, absf(p.y))
	var L := xf - xr
	var top_h := func(x: float) -> float:
		return waist - drop * smoothstep(xf - 0.32 * L, xf, x) - drop * 0.4 * smoothstep(xr + 0.12 * L, xr, x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nrm := _normals(outline)
	var n := outline.size()
	# rings round the body: tucked under at the sill, full width, a rounded shoulder, inset at the top
	var rings := []  # [points, heights (per point), normal tilt]
	var r_sill := PackedVector2Array()
	var r_low := PackedVector2Array()
	var r_sh := PackedVector2Array()
	var r_top := PackedVector2Array()
	for k in n:
		r_sill.append(outline[k] - nrm[k] * 0.06)
		r_low.append(outline[k])
		r_sh.append(outline[k] - nrm[k] * 0.02)
		r_top.append(outline[k] - nrm[k] * 0.1)
	var hs := func(_p: Vector2) -> float: return sill
	var hl := func(_p: Vector2) -> float: return sill + 0.1
	var hsh := func(p: Vector2) -> float: return top_h.call(p.x) - 0.1
	var ht := func(p: Vector2) -> float: return top_h.call(p.x)
	rings = [[r_sill, hs, -0.6], [r_low, hl, 0.0], [r_sh, hsh, 0.25], [r_top, ht, 1.1]]
	for ri in rings.size() - 1:
		var A: PackedVector2Array = rings[ri][0]
		var B: PackedVector2Array = rings[ri + 1][0]
		var ha: Callable = rings[ri][1]
		var hb: Callable = rings[ri + 1][1]
		var ta: float = rings[ri][2]
		var tb: float = rings[ri + 1][2]
		for k in n:
			var k2 := (k + 1) % n
			var na := Vector3(nrm[k].x * cos(ta), sin(ta), nrm[k].y * cos(ta)).normalized()
			var na2 := Vector3(nrm[k2].x * cos(ta), sin(ta), nrm[k2].y * cos(ta)).normalized()
			var nb := Vector3(nrm[k].x * cos(tb), sin(tb), nrm[k].y * cos(tb)).normalized()
			var nb2 := Vector3(nrm[k2].x * cos(tb), sin(tb), nrm[k2].y * cos(tb)).normalized()
			var a0 := v3(A[k], ha.call(A[k]))
			var a1 := v3(A[k2], ha.call(A[k2]))
			var b0 := v3(B[k], hb.call(B[k]))
			var b1 := v3(B[k2], hb.call(B[k2]))
			# counter-clockwise outline in x, z seen from above (y up) -> this order faces out
			for vn in [[a0, na], [b1, nb2], [a1, na2], [a0, na], [b0, nb], [b1, nb2]]:
				st.set_normal(vn[1])
				st.add_vertex(vn[0])
	# the top: the inset outline, triangulated, at the waist (lower toward the nose)
	var tri := _fan(r_top)
	var topc := _with_centre(r_top)
	var sillc := _with_centre(r_sill)
	for k in range(0, tri.size(), 3):
		for v in [tri[k], tri[k + 2], tri[k + 1]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v3(topc[v], ht.call(topc[v])))
	# the underside, so nothing shows through from a low angle
	for k in range(0, tri.size(), 3):
		for v in [tri[k], tri[k + 1], tri[k + 2]]:
			st.set_normal(Vector3.DOWN)
			st.add_vertex(v3(sillc[v], sill))
	# a wing on two posts
	if sp.has("wing"):
		var w: Array = sp.wing
		var x0: float = w[1]
		var x1: float = w[0]
		var whw: float = w[2]
		var wh: float = top_h.call(x0) + 0.32
		var wb := PackedVector2Array([Vector2(x0, -whw), Vector2(x1, -whw), Vector2(x1, whw), Vector2(x0, whw)])
		_box_mesh(st, wb, wh - 0.05, wh)
		for sg in [-0.55, 0.55]:
			var c := Vector2((x0 + x1) * 0.5, sg * whw)
			_box_mesh(st, PackedVector2Array([c + Vector2(-0.06, -0.03), c + Vector2(0.06, -0.03), c + Vector2(0.06, 0.03), c + Vector2(-0.06, 0.03)]), top_h.call(c.x) - 0.05, wh - 0.05)
	st.index()
	var mesh := st.commit()
	# the glasshouse: from the glass outline at the waist up to the roof (surface 1: glass), and
	# the roof itself in the body's material (its picture shows the roof)
	if sp.has("glass") and not sp.has("cockpit"):
		var g := _resample(_ccw(_pts(sp.glass)), 32)
		var rf: PackedVector2Array
		if sp.has("roof"):
			rf = _resample(_ccw(_pts(sp.roof)), 32)
		else:
			var cen := Vector2.ZERO
			for p in g:
				cen += p
			cen /= g.size()
			rf = PackedVector2Array()
			for p in g:
				rf.append(cen + (p - cen) * Vector2(0.55, 0.85))
		var gst := SurfaceTool.new()
		gst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var base: float = waist - 0.03
		for k in g.size():
			var k2 := (k + 1) % g.size()
			var a0 := v3(g[k], base)
			var a1 := v3(g[k2], base)
			var b0 := v3(rf[k], roof_h)
			var b1 := v3(rf[k2], roof_h)
			var nn := (b1 - a0).cross(a1 - a0).normalized()
			if nn.y < 0.0:
				nn = -nn
			for v in [a0, b1, a1, a0, b0, b1]:
				gst.set_normal(nn)
				gst.add_vertex(v)
		gst.commit(mesh)
		var rst := SurfaceTool.new()
		rst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rt := _fan(rf)
		var rfc := _with_centre(rf)
		for k in range(0, rt.size(), 3):
			for v in [rt[k], rt[k + 2], rt[k + 1]]:
				rst.set_normal(Vector3.UP)
				rst.add_vertex(v3(rfc[v], roof_h))
		# merge the roof into the body surface (same material): rebuild surface 0 with it
		var body_arr := mesh.surface_get_arrays(0)
		var roof_arr := rst.commit_to_arrays()
		var glass_arr := mesh.surface_get_arrays(1)
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _join(body_arr, roof_arr))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass_arr)
	elif sp.has("glass"):
		# an open car: just the windscreen, leaning back
		var g2 := _ccw(_pts(sp.glass))
		var gst2 := SurfaceTool.new()
		gst2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var fx := -INF
		for p in g2:
			fx = maxf(fx, p.x)
		var hy := 0.0
		for p in g2:
			hy = maxf(hy, absf(p.y))
		var a0 := Vector3(fx, waist, -hy)
		var a1 := Vector3(fx, waist, hy)
		var b0 := Vector3(fx - 0.22, waist + 0.3, -hy * 0.92)
		var b1 := Vector3(fx - 0.22, waist + 0.3, hy * 0.92)
		var nn2 := (a1 - a0).cross(b0 - a0).normalized()
		for v in [a0, b0, a1, a1, b0, b1]:
			gst2.set_normal(nn2 if nn2.x > 0.0 else -nn2)
			gst2.add_vertex(v)
		gst2.commit(mesh)
	# wheels: the design's own (buggies, pickups) or under the arches
	var wheels := []
	if sp.has("wheels"):
		for w in sp.wheels:
			var rad: float = w[2] * 0.5
			var wid: float = w[3]
			for sg in [-1.0, 1.0]:
				wheels.append([w[0], sg * w[1], rad, wid])
	else:
		var wid2 := 0.26
		for x in [xf - 0.21 * L, xr + 0.2 * L]:
			var half_at := 0.0
			for p in outline:
				if absf(p.x - x) < 0.25:
					half_at = maxf(half_at, absf(p.y))
			if half_at <= 0.0:
				half_at = hw
			for sg in [-1.0, 1.0]:
				wheels.append([x, sg * (half_at - wid2 * 0.5 - 0.03), wr, wid2])
	return [mesh, wheels]


## Triangles fanned from the polygon's centre (index p.size(): the caller appends the centre). The
## outlines are star-shaped round their middle, and this never fails on a pinched nose the way
## Geometry2D.triangulate_polygon can.
static func _fan(p: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in p.size():
		out.append_array([p.size(), k, (k + 1) % p.size()])
	return out


static func _with_centre(p: PackedVector2Array) -> PackedVector2Array:
	var c := Vector2.ZERO
	for q in p:
		c += q
	var out := p.duplicate()
	out.append(c / maxf(1.0, p.size()))
	return out


static func _join(a: Array, b: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var na: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ia: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var vb: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var nb: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
	if ia.is_empty():
		for k in va.size():
			ia.append(k)
	var base := va.size()
	var v := va.duplicate()
	v.append_array(vb)
	var nn := na.duplicate()
	nn.append_array(nb)
	var idx := ia.duplicate()
	for k in vb.size():
		idx.append(base + k)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = nn
	out[Mesh.ARRAY_INDEX] = idx
	return out


## A thin flat box over a footprint (a wing, a post), flat-shaded, in the body's material.
static func _box_mesh(st: SurfaceTool, fp: PackedVector2Array, h0: float, h1: float) -> void:
	fp = _ccw(fp)
	var tri := _fan(fp)
	var fpc := _with_centre(fp)
	for k in range(0, tri.size(), 3):
		for v in [tri[k], tri[k + 2], tri[k + 1]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v3(fpc[v], h1))
	for k in fp.size():
		var a := fp[k]
		var b := fp[(k + 1) % fp.size()]
		var e := (b - a).normalized()
		var nn := Vector3(e.y, 0.0, -e.x)
		for v in [v3(a, h0), v3(b, h1), v3(b, h0), v3(a, h0), v3(a, h1), v3(b, h1)]:
			st.set_normal(nn)
			st.add_vertex(v)


## A wheel of radius 1 and width 1 (scaled per car), axle along z: a dark tyre, a grey hub.
static func _build_wheel() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var tyre := Color("#1d1f22")
	var hub := Color("#8a9099")
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		var p0 := Vector2(cos(a0), sin(a0))
		var p1 := Vector2(cos(a1), sin(a1))
		var n := Vector3((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5, 0.0).normalized()
		st.set_color(tyre)
		st.set_normal(n)
		for v in [Vector3(p0.x, p0.y, -0.5), Vector3(p1.x, p1.y, 0.5), Vector3(p1.x, p1.y, -0.5), Vector3(p0.x, p0.y, -0.5), Vector3(p0.x, p0.y, 0.5), Vector3(p1.x, p1.y, 0.5)]:
			st.add_vertex(v)
		for side in [-1.0, 1.0]:
			st.set_normal(Vector3(0, 0, side))
			var c := hub if side > 0.0 else tyre
			st.set_color(tyre)
			var tri := [Vector3(0, 0, side * 0.5), Vector3(p0.x, p0.y, side * 0.5), Vector3(p1.x, p1.y, side * 0.5)]
			if side < 0.0:
				tri = [tri[0], tri[2], tri[1]]
			for v in tri:
				st.add_vertex(v)
			st.set_color(c)
			var hubt := [Vector3(0, 0, side * 0.51), Vector3(p0.x * 0.6, p0.y * 0.6, side * 0.51), Vector3(p1.x * 0.6, p1.y * 0.6, side * 0.51)]
			if side < 0.0:
				hubt = [hubt[0], hubt[2], hubt[1]]
			for v in hubt:
				st.add_vertex(v)
	return st.commit()
