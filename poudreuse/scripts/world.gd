class_name World
extends Node3D
## The 3D mountain built from the Domain: terrain chunks, fir trees, piste edge poles, the
## summit station and the village, sky, sun and fog, and cloud banks over the pistes that
## are still closed (they lift when a piste opens). The current run's gates and snowflakes
## live in `course` (rebuilt by `set_course`).
##
## Clean look: flat soft colours, white sun with soft ambient, no bloom. 1 unit = 1 metre.

const GRID := 5.0               # terrain vertex spacing
const CHUNK_ROWS := 40          # terrain rows per chunk (200 m)
const TREE_BAND := 100.0        # trees are batched per band of z
const VIEW := 330.0             # trees and poles beyond this are not drawn (fog hides them)

const SNOW := Color(0.82, 0.87, 0.95)
const GROOMED := Color(0.99, 0.995, 1.0)
const FIR := Color(0.16, 0.36, 0.29)
const FIR_DARK := Color(0.11, 0.27, 0.22)
const TRUNK := Color(0.36, 0.25, 0.18)
const GATE_COLORS := [Color("d63c36"), Color("2f6fd0")]
const FLAKE := Color(0.1, 0.55, 1.0)

var domain: Domain
var course: Node3D
var clouds := {}                # piste id -> Node3D of cloud quads
var _gates: Array = []          # Node3D per gate
var _flakes: Array = []         # Node3D per snowflake
static var _disc: Texture2D
var _fade := {}                 # piste id -> seconds left of the cloud lift


func build(d: Domain, progress: Progress) -> void:
	domain = d
	_environment()
	_terrain()
	_trees()
	_poles()
	_stations()
	for p in d.pistes:
		if not progress.is_open(p.id):
			_cloud_bank(p)
	course = Node3D.new()
	course.name = "Course"
	add_child(course)


func _process(dt: float) -> void:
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
	sm.sky_top_color = Color(0.36, 0.58, 0.86)
	sm.sky_horizon_color = Color(0.82, 0.89, 0.97)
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
	env.fog_light_color = Color(0.84, 0.9, 0.98)
	env.fog_density = 1.0
	env.fog_depth_begin = 90.0
	env.fog_depth_end = VIEW
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.light_energy = 0.65
	sun.rotation_degrees = Vector3(-38.0, 150.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = 1.5
	add_child(sun)


func _terrain() -> void:
	var nx := int(Domain.WIDTH / GRID) + 1
	var nz := int(Domain.LENGTH / GRID) + 1
	var h := PackedFloat32Array()
	var gr := PackedFloat32Array()
	h.resize(nx * nz)
	gr.resize(nx * nz)
	for j in nz:
		for i in nx:
			var x := -Domain.HALF + i * GRID
			var z := j * GRID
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
				verts.append(Vector3(-Domain.HALF + i * GRID, h[k], j * GRID))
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
			var g := 0.91 + 0.09 * smoothstep(0.25, 0.7, v) - 0.025 * Domain.rnd(x, y, 11)
			img.set_pixel(x, y, Color(g * 0.98, g * 0.99, g))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func fir_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 1.4, 0.32, TRUNK, 6)
	var tiers := [[1.0, 4.2, 2.2], [2.6, 5.8, 1.7], [4.2, 7.6, 1.15]]
	for t in tiers.size():
		var c: Color = FIR if t % 2 == 0 else FIR_DARK
		_cone(st, tiers[t][0], tiers[t][1], tiers[t][2], c, 9)
	# a cap of snow on the tip
	_cone(st, 6.6, 7.7, 0.5, Color(0.96, 0.97, 1.0), 9)
	st.generate_normals()
	return st.commit()


static func _cone(st: SurfaceTool, y0: float, y1: float, r: float, c: Color, n: int) -> void:
	st.set_color(c)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
		st.add_vertex(p0)
		st.add_vertex(Vector3(0, y1, 0))
		st.add_vertex(p1)
		st.add_vertex(p1)
		st.add_vertex(Vector3(0, y0, 0))
		st.add_vertex(p0)


func _trees() -> void:
	var mesh := fir_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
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


## Piste edge poles every 25 m on both sides, in the piste's colour with an orange tip
## band, as on real French pistes.
func _poles() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 1.6, 0.06, Color.WHITE, 6)
	var pole := st.commit()
	for p in domain.pistes:
		var pts: Array = []
		var z: float = p.z0 + 10.0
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
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.0, 1.6)), pts[k]))
			mm.set_instance_color(k, p.color)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color.WHITE
		var mi := MultiMeshInstance3D.new()
		mi.name = "Poles_" + str(p.id)
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = VIEW
		add_child(mi)


## The summit station at the top and a few chalets in the village at the bottom.
func _stations() -> void:
	_chalet(Vector3(-95, 0, 8), Vector3(14, 6, 9), 0.0)    # the lift's top station
	_chalet(Vector3(95, 0, 10), Vector3(9, 4.5, 8), 0.3)
	var spots := [[-120, 1392], [-60, 1395], [40, 1392], [110, 1396], [200, 1390], [-210, 1393], [320, 1388], [-320, 1390]]
	for k in spots.size():
		_chalet(Vector3(spots[k][0], 0, spots[k][1]), Vector3(10 + k % 3 * 2, 5, 8), k * 0.4)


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
	body.material_override = _flat(Color(0.55, 0.38, 0.26))
	n.add_child(body)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(size.x + 1.6, size.y * 0.6, size.z + 1.6)
	roof.mesh = pm
	roof.position.y = size.y + size.y * 0.3
	roof.material_override = _flat(Color(0.97, 0.98, 1.0))
	n.add_child(roof)


static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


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


## Big soft cloud billboards lying along a closed piste.
func _cloud_bank(p: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "Clouds_" + str(p.id)
	add_child(n)
	clouds[p.id] = n
	var z: float = p.z0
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


## Gates, snowflakes and the start and finish banners of the run on piste `p`.
func set_course(p: Dictionary) -> void:
	for c in course.get_children():
		c.queue_free()
	_gates.clear()
	_flakes.clear()
	for k in p.gates.size():
		var g: Vector3 = p.gates[k]
		_gates.append(_gate(g, GATE_COLORS[k % 2]))
	for f in p.flakes:
		_flakes.append(_flake(f))
	_banner(p, float(p.z0) + 2.0, "START")
	_banner(p, float(p.z1), "FINISH")


func _gate(g: Vector3, c: Color) -> Node3D:
	var n := Node3D.new()
	course.add_child(n)
	for side in [-1.0, 1.0]:
		var x: float = g.x + side * g.z
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.05
		cm.height = 2.2
		pole.mesh = cm
		pole.position = Vector3(x, domain.height(x, g.y) + 1.1, g.y)
		pole.material_override = _flat(c)
		n.add_child(pole)
		var flag := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.9, 0.7, 0.02)
		flag.mesh = fm
		flag.position = pole.position + Vector3(-side * 0.45, 0.55, 0)
		var fmat := _flat(c)
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		flag.material_override = fmat
		n.add_child(flag)
	return n


func _flake(f: Vector2) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(f.x, domain.height(f.x, f.y) + 1.7, f.y)
	course.add_child(n)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = FLAKE
	mat.emission_enabled = true
	mat.emission = FLAKE
	mat.emission_energy_multiplier = 0.6
	mat.disable_fog = true
	for k in 3:
		var arm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.2, 0.24, 0.16)
		arm.mesh = bm
		arm.rotation.z = k * PI / 3.0
		arm.material_override = mat
		n.add_child(arm)
	return n


func _banner(p: Dictionary, z: float, text: String) -> void:
	var cx := Domain.center_x(p, z)
	var hw: float = float(p.width) * 0.5
	var y := domain.height(cx, z)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.4, 5.0, 0.4)
		post.mesh = bm
		var x: float = cx + side * hw * 0.6
		post.position = Vector3(x, domain.height(x, z) + 2.5, z)
		post.material_override = _flat(Color(0.12, 0.23, 0.34))
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		course.add_child(post)
	var band := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(hw * 1.2 + 0.4, 1.4, 0.2)
	band.mesh = b
	band.position = Vector3(cx, y + 5.0, z)
	band.material_override = _flat(p.color)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	course.add_child(band)
	var label := Label3D.new()
	label.text = text
	label.font_size = 160
	label.pixel_size = 0.008
	label.modulate = Color.WHITE
	label.outline_size = 0
	label.position = band.position + Vector3(0, 0, -0.12)
	label.rotation.y = PI
	course.add_child(label)
	var back := label.duplicate()
	back.position = band.position + Vector3(0, 0, 0.12)
	back.rotation.y = 0.0
	course.add_child(back)


## Gate k passed (green poles) or missed (grey); a snowflake taken disappears.
func mark_gate(k: int, ok: bool) -> void:
	if k < _gates.size():
		for c in _gates[k].get_children():
			c.material_override.albedo_color = Color("3f9d4a") if ok else Color(0.6, 0.62, 0.66)


func take_flake(k: int) -> void:
	if k < _flakes.size():
		_flakes[k].visible = false


func spin_flakes(t: float) -> void:
	for k in _flakes.size():
		_flakes[k].rotation.y = t * 2.0 + k
