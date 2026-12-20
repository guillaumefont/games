class_name World
extends Node3D
## The 3D mountain built from the Domain: terrain chunks, fir trees, piste edge poles, the
## start gates at the top of every piste (open: in the piste's colour; closed: grey and roped
## off), the lifts up the sides, the summit station and the village, sky, sun and fog, and
## cloud banks over the pistes that are still closed (they lift when a piste opens). The
## current run's slalom gates and finish live in `course` (rebuilt by `set_course`).
##
## Toy look (Guillaume, 2026-12-20: "the whole field a bit like a toy"): chunky rounded
## shapes, bright saturated colours, glossy plastic materials (`toy`), round knobs on posts,
## lollipop firs, a toy-figure skier. No bloom or light effects. 1 unit = 1 metre.

const GRID := 5.0               # terrain vertex spacing
const CHUNK_ROWS := 40          # terrain rows per chunk (200 m)
const TREE_BAND := 100.0        # trees are batched per band of z
const VIEW := 330.0             # trees and poles beyond this are not drawn (fog hides them)

const SNOW := Color(0.8, 0.85, 0.95)
const GROOMED := Color(0.9, 0.93, 0.98)
const FIR := Color(0.13, 0.62, 0.42)
const FIR_DARK := Color(0.08, 0.5, 0.36)
const TRUNK := Color(0.62, 0.36, 0.2)
const GATE_COLORS := [Color("e8453c"), Color("2f79e6")]
const CLOSED := Color(0.62, 0.66, 0.72)
const LIFT := Color("f2b632")
const CHALET_WALLS := [Color("e8453c"), Color("f2b632"), Color("2f79e6"), Color("3fb06a"), Color("f07f3c")]

var domain: Domain
var course: Node3D
var clouds := {}                # piste id -> Node3D of cloud quads
var _gates: Array = []          # Node3D per gate
static var _disc: Texture2D
var _fade := {}                 # piste id -> seconds left of the cloud lift
var _starts: Node3D             # the start gates (rebuilt by `refresh`)
var _chairs: MultiMeshInstance3D
var _lift_t := 0.0


func build(d: Domain, progress: Progress) -> void:
	domain = d
	_environment()
	_terrain()
	_trees()
	_poles()
	_stations()
	_lifts()
	_features()
	_starts = Node3D.new()
	_starts.name = "StartGates"
	add_child(_starts)
	refresh(progress)
	for p in d.pistes:
		if not progress.is_open(p.id):
			_cloud_bank(p)
	course = Node3D.new()
	course.name = "Course"
	add_child(course)


func _process(dt: float) -> void:
	_move_chairs(dt)
	for id in _fade.keys():
		_fade[id] -= dt
		var n: Node3D = clouds.get(id)
		var a := clampf(_fade[id] / 2.5, 0.0, 1.0)
		if n:
			for c in n.get_children():
				c.material_override.albedo_color.a = 0.92 * a
				c.position.y += dt * 6.0
		if _fade[id] <= 0.0:
			if n:
				n.queue_free()
			clouds.erase(id)
			_fade.erase(id)


## Lifts the clouds over a piste that just opened (`now` skips the animation).
func reveal(id: String, now := false) -> void:
	if not clouds.has(id):
		return
	if now:
		clouds[id].queue_free()
		clouds.erase(id)
	else:
		_fade[id] = 2.5


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.25, 0.55, 0.95)
	sm.sky_horizon_color = Color(0.75, 0.87, 1.0)
	sm.ground_horizon_color = Color(0.82, 0.89, 0.97)
	sm.ground_bottom_color = Color(0.7, 0.78, 0.88)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.8, 0.95)
	env.ambient_light_energy = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.8, 0.89, 1.0)
	env.fog_density = 1.0
	env.fog_depth_begin = 110.0
	env.fog_depth_end = VIEW
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.light_energy = 0.58
	sun.rotation_degrees = Vector3(-40.0, -70.0, 0.0)   # from the side: slopes and bumps get shading
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = 1.5
	add_child(sun)


func _terrain() -> void:
	var nx := int(Domain.WIDTH / GRID) + 1
	var nz := int((Domain.LENGTH - Domain.TOP) / GRID) + 1
	var h := PackedFloat32Array()
	var gr := PackedFloat32Array()
	h.resize(nx * nz)
	gr.resize(nx * nz)
	for j in nz:
		for i in nx:
			var x := -Domain.HALF + i * GRID
			var z := Domain.TOP + j * GRID
			h[j * nx + i] = domain.height(x, z)
			gr[j * nx + i] = domain.groom_any(x, z)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	# soft blotches in world space (8 m tiles): they stream past and show speed on white snow
	mat.albedo_texture = snow_texture()
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.125, 0.125, 0.125)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var j0 := 0
	while j0 < nz - 1:
		var j1 := mini(j0 + CHUNK_ROWS, nz - 1)
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for j in range(j0, j1 + 1):
			for i in nx:
				var k := j * nx + i
				verts.append(Vector3(-Domain.HALF + i * GRID, h[k], Domain.TOP + j * GRID))
				var hl := h[j * nx + maxi(i - 1, 0)]
				var hr := h[j * nx + mini(i + 1, nx - 1)]
				var hu := h[maxi(j - 1, 0) * nx + i]
				var hd := h[mini(j + 1, nz - 1) * nx + i]
				norms.append(Vector3(hl - hr, 2.0 * GRID, hu - hd).normalized())
				var c := SNOW.lerp(GROOMED, gr[k])
				# a faint blue in the hollows reads the relief on white snow
				var dip := clampf((hl + hr + hu + hd) * 0.25 - h[k], -0.6, 0.6)
				cols.append(c.darkened(maxf(dip, 0.0) * 0.08))
		var w := nx
		for j in j1 - j0:
			for i in nx - 1:
				var a := j * w + i
				idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Terrain%d" % (j0 / CHUNK_ROWS)
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		j0 = j1


static func snow_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	noise.seed = 7
	var img := noise.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var v := img.get_pixel(x, y).r
			# mostly white, faint blue-grey blotches, fine grain
			var g := 0.95 + 0.05 * smoothstep(0.3, 0.7, v) - 0.03 * Domain.rnd(x, y, 11)
			img.set_pixel(x, y, Color(g * 0.98, g * 0.99, g))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A toy fir: a red-brown stem and three fat glossy cones with a snowy tip, smooth shaded.
static func fir_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 1.5, 0.42, TRUNK, 8, 0.42)
	var tiers := [[0.9, 4.0, 2.5], [2.5, 5.6, 1.95], [4.1, 7.3, 1.35]]
	for t in tiers.size():
		var c: Color = FIR if t % 2 == 0 else FIR_DARK
		_cone(st, tiers[t][0], tiers[t][1], tiers[t][2], c, 10)
	_cone(st, 6.4, 7.45, 0.6, Color(0.97, 0.98, 1.0), 10)
	st.index()
	st.generate_normals()
	return st.commit()


## A cone (or a cylinder when r_top > 0) with a flat bottom.
static func _cone(st: SurfaceTool, y0: float, y1: float, r: float, c: Color, n: int, r_top := 0.0) -> void:
	st.set_color(c)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
		var q0 := Vector3(cos(a0) * r_top, y1, sin(a0) * r_top)
		var q1 := Vector3(cos(a1) * r_top, y1, sin(a1) * r_top)
		st.add_vertex(p0)
		st.add_vertex(q0)
		st.add_vertex(p1)
		if r_top > 0.0:
			st.add_vertex(p1)
			st.add_vertex(q0)
			st.add_vertex(q1)
		st.add_vertex(p1)
		st.add_vertex(Vector3(0, y0, 0))
		st.add_vertex(p0)


## Glossy toy plastic.
static func toy(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.38
	m.metallic_specular = 0.6
	return m


func _trees() -> void:
	var mesh := fir_mesh()
	var mat := toy(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	var bands := {}
	for t in domain.trees():
		var b := int(t.y / TREE_BAND)
		if not bands.has(b):
			bands[b] = []
		bands[b].append(t)
	for b in bands:
		var list: Array = bands[b]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for k in list.size():
			var t: Vector2 = list[k]
			var s := 0.8 + 0.6 * Domain.rnd(int(t.x * 7.0), int(t.y * 7.0), 5)
			var basis := Basis(Vector3.UP, TAU * Domain.rnd(int(t.x), int(t.y), 6)).scaled(Vector3(s, s, s))
			mm.set_instance_transform(k, Transform3D(basis, Vector3(t.x, domain.height(t.x, t.y) - 0.3, t.y)))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Trees%d" % b
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = VIEW + TREE_BAND
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## A post with a round knob on top, like a toy's (origin at its foot).
static func knob_post(height: float, radius: float, c: Color, knob: Color) -> Node3D:
	var n := Node3D.new()
	var post := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	post.mesh = cm
	post.position.y = height * 0.5
	post.material_override = toy(c)
	n.add_child(post)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius * 2.0
	sm.height = radius * 4.0
	sm.radial_segments = 16
	sm.rings = 8
	ball.mesh = sm
	ball.position.y = height + radius
	ball.material_override = toy(knob)
	n.add_child(ball)
	return n


## Piste edge poles every 25 m on both sides, in the piste's colour with a round knob.
func _poles() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 1.8, 0.1, Color.WHITE, 8, 0.1)
	_cone(st, 1.8, 2.25, 0.24, Color.WHITE, 8, 0.0)
	_cone(st, 1.8, 1.55, 0.24, Color.WHITE, 8, 0.0)
	st.index()
	st.generate_normals()
	var pole := st.commit()
	for p in domain.pistes:
		var pts: Array = []
		var z: float = p.z0 + 25.0
		while z < float(p.z1) - 5.0:
			for side in [-1.0, 1.0]:
				var x: float = Domain.center_x(p, z) + side * (float(p.width) * 0.5 + 1.0)
				pts.append(Vector3(x, domain.height(x, z), z))
			z += 25.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = pole
		mm.instance_count = pts.size()
		for k in pts.size():
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, pts[k]))
			mm.set_instance_color(k, p.color)
		var mat := toy(Color.WHITE)
		mat.vertex_color_use_as_albedo = true
		var mi := MultiMeshInstance3D.new()
		mi.name = "Poles_" + str(p.id)
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = VIEW
		add_child(mi)


## Jumps: an orange post either side of the lip and a blue line painted across it; moguls:
## a sign post with a bump pictogram colour (orange knob) at their start.
func _features() -> void:
	for p in domain.pistes:
		for zj in p.get("jumps", []):
			var z: float = zj
			var cx := Domain.center_x(p, z)
			var hw: float = float(p.width) * 0.5
			for side in [-1.0, 1.0]:
				var x: float = cx + side * (hw - 1.0)
				var post := knob_post(2.2, 0.12, Color("f07f3c"), Color("f07f3c"))
				post.position = Vector3(x, domain.height(x, z), z)
				add_child(post)
			var line := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(hw * 2.0 - 2.0, 0.06, 0.6)
			line.mesh = bm
			line.position = Vector3(cx, domain.height(cx, z - 0.4) + 0.02, z - 0.4)
			line.material_override = toy(Color("2f79e6"))
			add_child(line)
		for m in p.get("moguls", []):
			var z: float = m[0]
			var cx := Domain.center_x(p, z)
			for side in [-1.0, 1.0]:
				var x: float = cx + side * (float(p.width) * 0.5 + 1.5)
				var post := knob_post(2.6, 0.12, Color("f2b632"), Color("22262c"))
				post.position = Vector3(x, domain.height(x, z), z)
				add_child(post)


## The summit station by the lifts' top and a few chalets in the village at the bottom.
func _stations() -> void:
	_chalet(Vector3(-205, 0, -62), Vector3(14, 6, 9), 0.0)
	_chalet(Vector3(205, 0, -62), Vector3(12, 5, 9), 0.0)
	var spots := [[-120, 1392], [-60, 1395], [40, 1392], [110, 1396], [200, 1390], [-210, 1393], [270, 1388], [-270, 1390]]
	for k in spots.size():
		_chalet(Vector3(spots[k][0], 0, spots[k][1]), Vector3(10 + k % 3 * 2, 5, 8), (k % 3 - 1) * 0.25)


func _chalet(at: Vector3, size: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = Vector3(at.x, domain.height(at.x, at.z) - 0.5, at.z)
	n.rotation.y = yaw
	add_child(n)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	body.mesh = bm
	body.position.y = size.y * 0.5
	var k := int(absf(at.x) + at.z) % CHALET_WALLS.size()
	body.material_override = toy(CHALET_WALLS[k])
	n.add_child(body)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(size.x + 1.6, size.y * 0.7, size.z + 1.6)
	roof.mesh = pm
	roof.position.y = size.y + size.y * 0.35
	roof.material_override = toy(Color(0.98, 0.99, 1.0))
	n.add_child(roof)
	for side in [-1.0, 1.0]:
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(1.6, 1.6, 0.2)
		win.mesh = wm
		win.position = Vector3(side * size.x * 0.25, size.y * 0.55, -size.z * 0.5 - 0.05)
		win.material_override = toy(Color(0.98, 0.92, 0.6))
		n.add_child(win)


## The lifts: yellow pylons every 60 m up the side walls, a cable, and chairs that run up
## (and down) it; a station at each end.
func _lifts() -> void:
	var chair := _chair_mesh()
	var count := 0
	for l in Domain.LIFTS:
		count += int((float(l[1]) - float(l[2])) / 40.0) * 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = chair
	mm.instance_count = count
	_chairs = MultiMeshInstance3D.new()
	_chairs.name = "Chairs"
	_chairs.multimesh = mm
	_chairs.material_override = toy(Color.WHITE)
	_chairs.material_override.vertex_color_use_as_albedo = true
	add_child(_chairs)
	for l in Domain.LIFTS:
		var x: float = l[0]
		var z: float = l[1]
		while z >= float(l[2]) - 0.1:
			var post := knob_post(10.0, 0.35, LIFT, Color("e8453c"))
			post.position = Vector3(x, domain.height(x, z) - 0.2, z)
			add_child(post)
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(5.0, 0.4, 0.4)
			bar.mesh = bm
			bar.position = Vector3(0, 9.4, 0)
			bar.material_override = toy(LIFT)
			post.add_child(bar)
			z -= 60.0
		for side in [-1.0, 1.0]:
			var steps := 24
			for k in steps:
				var p0 := cable_point(l, float(k) / steps, side)
				var p1 := cable_point(l, float(k + 1) / steps, side)
				var seg := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.06
				cm.bottom_radius = 0.06
				cm.height = p0.distance_to(p1)
				cm.radial_segments = 6
				seg.mesh = cm
				seg.material_override = toy(Color(0.25, 0.27, 0.3))
				seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(seg)
				seg.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (p1 - p0).normalized())), (p0 + p1) * 0.5)
		for end in [float(l[1]), float(l[2])]:
			_chalet(Vector3(x + signf(x) * 10.0, 0, end + (8.0 if end > 0 else -8.0)), Vector3(10, 5, 8), 0.0)


## A point on a lift's cable: t 0 at the village, 1 at the summit; side -1 the way up
## (inner cable), +1 the way down. Pylons hold it at 9.5 m; it sags a little between them.
func cable_point(l: Array, t: float, side: float) -> Vector3:
	var z := lerpf(float(l[1]), float(l[2]), t)
	var x: float = float(l[0]) - signf(l[0]) * side * 2.3
	var span := fposmod(float(l[1]) - z, 60.0) / 60.0
	var sag := 1.2 * 4.0 * span * (1.0 - span)
	return Vector3(x, domain.height(float(l[0]), z) + 9.3 - sag, z)


static func _chair_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, -2.6, 0.0, 0.06, Color(0.25, 0.27, 0.3), 6, 0.06)    # hanger
	_cone(st, -3.0, -2.6, 0.75, Color("e8453c"), 12, 0.75)        # round seat
	st.index()
	st.generate_normals()
	return st.commit()


func _move_chairs(dt: float) -> void:
	if _chairs == null:
		return
	_lift_t += dt
	var mm := _chairs.multimesh
	var k := 0
	for l in Domain.LIFTS:
		var n := int((float(l[1]) - float(l[2])) / 40.0)
		var length := float(l[1]) - float(l[2])
		for side in [-1.0, 1.0]:
			for i in n:
				if k >= mm.instance_count:
					return
				var t := fposmod(i / float(n) + _lift_t * 4.0 / length * (1.0 if side < 0 else -1.0), 1.0)
				mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, cable_point(l, t, side)))
				k += 1


static func soft_disc() -> Texture2D:
	if _disc == null:
		_disc = _make_disc()
	return _disc


static func _make_disc() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	return ImageTexture.create_from_image(img)


## Start gates at the top of every piste: open ones in the piste's colour with its name and
## challenge on the banner; closed ones grey with a red and white rope across.
func refresh(progress: Progress) -> void:
	for c in _starts.get_children():
		c.queue_free()
	for p in domain.pistes:
		_start_gate(p, progress.is_open(p.id), progress.done.has(p.id))


func _start_gate(p: Dictionary, open: bool, done: bool) -> void:
	var z := Domain.START_Z
	var cx := Domain.center_x(p, z)
	var hw := Domain.gate_half(p)
	var col: Color = p.color if open else CLOSED
	var n := Node3D.new()
	n.name = "Start_" + str(p.id)
	_starts.add_child(n)
	for side in [-1.0, 1.0]:
		var x: float = cx + side * hw
		var post := knob_post(6.0, 0.45, col, Color.WHITE if open else CLOSED.lightened(0.3))
		post.position = Vector3(x, domain.height(x, z) - 0.2, z)
		n.add_child(post)
	var y := maxf(domain.height(cx - hw, z), domain.height(cx + hw, z))
	var band := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(hw * 2.0, 2.2, 0.35)
	band.mesh = b
	band.position = Vector3(cx, y + 5.2, z)
	band.material_override = toy(col)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(band)
	var title := str(p.name).to_upper() + ("  ✓" if done else "")
	var sub := _short(p) if open else "CLOSED"
	for face in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = title + "\n" + sub
		l.font = UI.font(800)
		l.font_size = 120
		l.pixel_size = 0.0085
		l.line_spacing = -16
		l.modulate = Color.WHITE
		l.outline_size = 0
		l.position = band.position + Vector3(0, 0, face * 0.2)
		l.rotation.y = PI if face < 0 else 0.0
		n.add_child(l)
	if not open:
		# a striped rope between the posts
		var stripes := 10
		for k in stripes:
			var seg := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.12
			cm.bottom_radius = 0.12
			cm.height = hw * 2.0 / stripes
			seg.mesh = cm
			seg.rotation.z = PI * 0.5
			var x0 := cx - hw + (k + 0.5) * hw * 2.0 / stripes
			seg.position = Vector3(x0, domain.height(x0, z) + 1.1, z)
			seg.material_override = toy(Color("e8453c") if k % 2 == 0 else Color.WHITE)
			n.add_child(seg)


static func _short(p: Dictionary) -> String:
	var c: Dictionary = p.challenge
	var n: int = p.gates.size()
	var race := str(Domain.DISCIPLINES[c.race].name).to_upper()
	match c.rule:
		"count":
			return "%s  %d / %d GATES" % [race, int(c.need_n), n]
		"penalty":
			return "%s  UNDER %s" % [race, Run.clock(float(c.limit))]
		"clean":
			return "%s  NO MISS" % race
		"time":
			return "%s  UNDER %s" % [race, Run.clock(float(c.limit))]
	return ""


## Big soft cloud billboards lying along a closed piste.
func _cloud_bank(p: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "Clouds_" + str(p.id)
	add_child(n)
	clouds[p.id] = n
	var z: float = p.z0 + 45.0   # the roped start gate stays in sight
	var k := 0
	while z <= float(p.z1):
		var x := Domain.center_x(p, z) + (Domain.rnd(k, 3, 9) - 0.5) * 30.0
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		var s := 70.0 + 40.0 * Domain.rnd(k, 4, 9)
		qm.size = Vector2(s, s * 0.6)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.albedo_texture = soft_disc()
		m.albedo_color = Color(0.97, 0.98, 1.0, 0.92)
		m.disable_fog = true
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = Vector3(x, domain.height(x, z) + s * 0.22, z)
		n.add_child(q)
		z += 45.0
		k += 1


## Slalom gates and the finish of the run on piste `p` (nothing for a free ride: {}).
func set_course(p: Dictionary) -> void:
	for c in course.get_children():
		c.queue_free()
	_gates.clear()
	if p.is_empty():
		return
	for k in p.gates.size():
		var g: Vector3 = p.gates[k]
		_gates.append(_gate(g, GATE_COLORS[k % 2]))
	_finish(p)


func _gate(g: Vector3, c: Color) -> Node3D:
	var n := Node3D.new()
	course.add_child(n)
	for side in [-1.0, 1.0]:
		var x: float = g.x + side * g.z
		var pole := knob_post(2.4, 0.09, c, c)
		pole.position = Vector3(x, domain.height(x, g.y), g.y)
		n.add_child(pole)
		var flag := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(1.0, 0.8, 0.06)
		flag.mesh = fm
		flag.position = pole.position + Vector3(-side * 0.5, 1.75, 0)
		flag.material_override = toy(c)
		n.add_child(flag)
	return n


func _finish(p: Dictionary) -> void:
	var z: float = p.z1
	var cx := Domain.center_x(p, z)
	var hw: float = float(p.width) * 0.5 * 0.6
	var y := domain.height(cx, z)
	for side in [-1.0, 1.0]:
		var x: float = cx + side * hw
		var post := knob_post(5.5, 0.4, UI.INK, Color.WHITE)
		post.position = Vector3(x, domain.height(x, z) - 0.2, z)
		course.add_child(post)
	var band := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(hw * 2.0, 1.6, 0.3)
	band.mesh = b
	band.position = Vector3(cx, y + 5.0, z)
	band.material_override = toy(p.color)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	course.add_child(band)
	var l := Label3D.new()
	l.text = "FINISH"
	l.font = UI.font(800)
	l.font_size = 160
	l.pixel_size = 0.008
	l.outline_size = 0
	l.position = band.position + Vector3(0, 0, -0.18)
	l.rotation.y = PI
	course.add_child(l)


## Gate k passed (green poles) or missed (grey).
func mark_gate(k: int, ok: bool) -> void:
	if k < _gates.size():
		for c in _gates[k].get_children():
			var c3 := Color("3fb06a") if ok else CLOSED
			if c is MeshInstance3D:
				c.material_override.albedo_color = c3
			else:
				for m in c.get_children():
					m.material_override.albedo_color = c3
