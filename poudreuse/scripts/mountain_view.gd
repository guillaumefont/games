class_name MountainView
extends Node3D
## The mountain on its own, as a toy diorama on a plinth (the home screen for now, while the
## slopes wait: Guillaume, 2026-12-21). Drag to turn around it, drag up/down to tilt, pinch (or
## the mouse wheel) to zoom; it turns slowly by itself when left alone. NEW MOUNTAIN rolls another
## seed; SKI ZONES tints every slope by the piste colour it suits (`Mountain.piste_level`), to
## spot where pistes could go; SKI drops you in the station to roam it on skis (`Ride`).
##
## Look: smooth snow with blue shade, bare rock in warm toy colours on the steep faces, fat firs
## up to the tree line, a village of bright chalets and a frozen lake in the valley, cotton clouds
## round the summit, the tile cut out like a cake (snow, earth, rock layers) at the sides.

const GRID := 25.0               # terrain vertex spacing (m)
const BOTTOM := -520.0
const TREE_CELL := 32.0          # one fir candidate per cell, jittered          # bottom of the plinth
const SNOW := Color(0.8, 0.85, 0.94)
const SNOW_SHADE := Color(0.62, 0.72, 0.9)
const ROCK := [Color("8a7a8c"), Color("a08d84"), Color("75687e")]
const FOREST_FLOOR := Color(0.74, 0.8, 0.9)
const LAKE := Color("7fd3e0")
const FIR := Color(0.13, 0.6, 0.42)
const FIR_DARK := Color(0.07, 0.46, 0.34)
const TRUNK := Color(0.6, 0.35, 0.2)
const CHALET_WALLS := [Color("e8453c"), Color("f2b632"), Color("2f79e6"), Color("3fb06a"), Color("f07f3c")]
const ZONES := [Color("3fb06a"), Color("2f79e6"), Color("e8453c"), Color("1d2733")]   # green blue red black
const LAYERS := [                # the plinth's cut: [depth below the surface, colour]
	[16.0, Color(0.93, 0.95, 1.0)],
	[60.0, Color("7a5238")],
	[110.0, Color("a8765a")],
	[170.0, Color("8c6a62")],
	[240.0, Color("b08a6e")],
	[1e9, Color("6f5a5e")],
]

var mountain: Mountain
var seed := 1
var cam: Camera3D
var yaw := 0.25                  # radians round the mountain
var pitch := 0.42               # radians above the horizon
var dist := 12000.0
var target := Vector3(0, 500, -500)
var zones := false               # SKI ZONES: slopes tinted by the piste colour they suit
var show_pistes := true          # PISTES: the station's pistes and lifts, ski-map style
var resort: Resort
var _resort_node: Node3D
var _pistes_btn: Button
var idle := 0.0                  # seconds since the last touch (it turns by itself after 3 s)
var _scene: Node3D               # everything built from the seed
var _touches := {}               # index -> position
var _pinch := 0.0
var _ui: Control
var _title: Label
var _info: Label
var _build: Label
var _update: Button
var _update_note: Label
var updater: Updater
var _terrain_mi: MeshInstance3D
var _zones_mi: MeshInstance3D
var _zones_btn: Button
var _h := PackedFloat32Array()   # the height grid of the current mountain
var _n := 0                      # vertices per side
var _rows := []                  # per-row results of the worker threads
var ride: Ride                   # skiing a piste (SKI IT), or null on the map
var _sun: DirectionalLight3D
var _env: Environment


func _ready() -> void:
	_environment()
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 62.0
	cam.near = 5.0
	cam.far = 60000.0
	add_child(cam)
	_build_ui()
	updater = Updater.new()
	updater.name = "Updater"
	add_child(updater)
	updater.changed.connect(_on_update_changed)
	generate(seed)
	_place_camera()


## Builds the mountain for a seed (drops the previous one).
func generate(s: int) -> void:
	seed = s
	if _scene:
		remove_child(_scene)
		_scene.queue_free()
	mountain = Mountain.new(s)
	_scene = Node3D.new()
	_scene.name = "Mountain"
	add_child(_scene)
	var h := _heights()
	_h = h
	_terrain(h)
	_plinth(h)
	_lake()
	_trees()
	_village()
	_cols()
	_clouds()
	_resort_layer()
	var top := mountain.summit()
	_info.text = "Mountain #%d  ·  summit %d m  ·  %d pistes  ·  %d lifts" % [s, int(top.y - Mountain.FLOOR), resort.pistes.size(), resort.lifts.size()]
	set_zones(zones)


## Shows or hides the station's pistes and lifts.
func set_pistes(on: bool) -> void:
	show_pistes = on
	if _resort_node:
		_resort_node.visible = on
	if _pistes_btn:
		_pistes_btn.text = "HIDE PISTES" if on else "PISTES"


## Shows or hides the ski zones tint.
func set_zones(on: bool) -> void:
	zones = on
	if _terrain_mi:
		_terrain_mi.visible = not on
		_zones_mi.visible = on
	if _zones_btn:
		_zones_btn.text = "HIDE SKI ZONES" if on else "SKI ZONES"
	if _ui and _ui.has_node("Legend"):
		_ui.get_node("Legend").visible = on


## The height grid, row by row on all cores (a phone has several; this is most of the build).
func _heights() -> PackedFloat32Array:
	var n := int(Mountain.SIZE / GRID) + 1
	_n = n
	_rows.resize(n)
	var task := WorkerThreadPool.add_group_task(_height_row, n, -1, true, "mountain heights")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var h := PackedFloat32Array()
	for row in _rows:
		h.append_array(row)
	_rows.clear()
	return h


func _height_row(j: int) -> void:
	var row := PackedFloat32Array()
	row.resize(_n)
	for i in _n:
		row[i] = mountain.height(-Mountain.HALF + i * GRID, -Mountain.HALF + j * GRID)
	_rows[j] = row


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.58, 0.95)
	sm.sky_horizon_color = Color(0.8, 0.9, 1.0)
	sm.ground_horizon_color = Color(0.8, 0.9, 1.0)
	sm.ground_bottom_color = Color(0.62, 0.74, 0.92)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.72, 1.0)
	env.ambient_light_energy = 0.18
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.82, 0.9, 1.0)
	env.fog_density = 0.35
	env.fog_depth_begin = 10000.0
	env.fog_depth_end = 32000.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 0.5
	sun.rotation_degrees = Vector3(-48.0, -40.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 24000.0
	sun.shadow_bias = 0.6
	sun.shadow_normal_bias = 2.0
	sun.shadow_blur = 1.5
	add_child(sun)
	_sun = sun


func _terrain(h: PackedFloat32Array) -> void:
	var n := _n
	_rows.resize(n)
	var task := WorkerThreadPool.add_group_task(_colour_row, n, -1, true, "mountain colours")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var zcols := PackedColorArray()
	var idx := PackedInt32Array()
	for row in _rows:
		verts.append_array(row[0])
		norms.append_array(row[1])
		cols.append_array(row[2])
		zcols.append_array(row[3])
	_rows.clear()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.metallic_specular = 0.2
	_terrain_mi = _mesh_node("Terrain", arr, mat)
	arr[Mesh.ARRAY_COLOR] = zcols
	_zones_mi = _mesh_node("SkiZones", arr, mat)


## One row of the terrain: [vertices, normals, colours, ski zone colours].
func _colour_row(j: int) -> void:
	var n := _n
	var h := _h
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var zcols := PackedColorArray()
	verts.resize(n)
	norms.resize(n)
	cols.resize(n)
	zcols.resize(n)
	for i in n:
		var k := j * n + i
		var x := -Mountain.HALF + i * GRID
		var z := -Mountain.HALF + j * GRID
		verts[i] = Vector3(x, h[k], z)
		var hl := h[j * n + maxi(i - 1, 0)]
		var hr := h[j * n + mini(i + 1, n - 1)]
		var hu := h[maxi(j - 1, 0) * n + i]
		var hd := h[mini(j + 1, n - 1) * n + i]
		var nrm := Vector3(hl - hr, 2.0 * GRID, hu - hd).normalized()
		norms[i] = nrm
		cols[i] = _ground_colour(x, z, h[k], nrm, (hl + hr + hu + hd) * 0.25 - h[k])
		# zones read the slope over ~120 m, as a piste would, not every bump
		var e := 3
		var wide := Vector3(h[j * n + maxi(i - e, 0)] - h[j * n + mini(i + e, n - 1)], 2.0 * GRID * e,
			h[maxi(j - e, 0) * n + i] - h[mini(j + e, n - 1) * n + i]).normalized()
		var lv := Mountain.piste_level(wide)
		var plain := lv < 0 or h[k] < Mountain.FLOOR + 80.0 or Mountain.rockiness(h[k], nrm) > 0.5
		zcols[i] = cols[i] if plain else cols[i].lerp(ZONES[lv], 0.6)
	_rows[j] = [verts, norms, cols, zcols]


func _mesh_node(name_: String, arr: Array, mat: Material) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = m
	mi.material_override = mat
	_scene.add_child(mi)
	return mi


func _ground_colour(x: float, z: float, y: float, nrm: Vector3, dip: float) -> Color:
	# snow, bluer in the hollows (couloirs read from afar)
	var c := SNOW.lerp(SNOW_SHADE, clampf(dip / 25.0, 0.0, 0.55))
	# rock on the steep faces, in toy strata by height
	var rk := Mountain.rockiness(y, nrm)
	if rk > 0.0:
		var band := int(floor((y + 30.0 * sin(x * 0.002 + z * 0.0013)) / 70.0))
		var r: Color = ROCK[posmod(band, ROCK.size())]
		c = c.lerp(r, rk)
	# a touch of shade under the forest
	var f := mountain.forest(x, z, y, nrm)
	c = c.lerp(FOREST_FLOOR, f * 0.5)
	return c


## The cut sides of the tile, in layers that follow the surface like a cake.
func _plinth(h: PackedFloat32Array) -> void:
	var n := int(Mountain.SIZE / GRID) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# each side: the edge's grid indices in order, and its outward normal
	var sides := [
		[func(t: int) -> int: return t, Vector3(0, 0, -1)],                       # back (j = 0)
		[func(t: int) -> int: return (n - 1) * n + (n - 1 - t), Vector3(0, 0, 1)],  # front
		[func(t: int) -> int: return (n - 1 - t) * n, Vector3(-1, 0, 0)],          # left
		[func(t: int) -> int: return t * n + (n - 1), Vector3(1, 0, 0)],           # right
	]
	var light := {Vector3(0, 0, -1): 0.62, Vector3(0, 0, 1): 0.95, Vector3(-1, 0, 0): 0.72, Vector3(1, 0, 0): 0.85}
	for side in sides:
		var at: Callable = side[0]
		var nrm: Vector3 = side[1]
		var lit: float = light[nrm]
		st.set_normal(nrm)
		for t in n - 1:
			var a := _grid_point(at.call(t), n, h)
			var b := _grid_point(at.call(t + 1), n, h)
			var top_a := a.y
			var top_b := b.y
			for layer in LAYERS:
				var lo_a := maxf(a.y - layer[0], BOTTOM)
				var lo_b := maxf(b.y - layer[0], BOTTOM)
				if top_a > lo_a or top_b > lo_b:
					st.set_color((layer[1] as Color) * Color(lit, lit, lit))
					_quad(st, Vector3(a.x, top_a, a.z), Vector3(b.x, top_b, b.z),
						Vector3(b.x, lo_b, b.z), Vector3(a.x, lo_a, a.z), nrm)
				top_a = lo_a
				top_b = lo_b
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # toy cut: flat colours, lit per side
	var mi := MeshInstance3D.new()
	mi.name = "Plinth"
	mi.mesh = st.commit()
	mi.material_override = mat
	_scene.add_child(mi)


func _grid_point(k: int, n: int, h: PackedFloat32Array) -> Vector3:
	return Vector3(-Mountain.HALF + (k % n) * GRID, h[k], -Mountain.HALF + (k / n) * GRID)


## A quad a-b-c-d, wound to face `nrm`.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3) -> void:
	var face := (b - a).cross(d - a)
	if face.dot(nrm) < 0.0:
		for v in [a, b, c, a, c, d]:
			st.add_vertex(v)
	else:
		for v in [a, d, c, a, c, b]:
			st.add_vertex(v)


func _lake() -> void:
	var l := mountain.lake
	var mesh := CylinderMesh.new()
	mesh.top_radius = l.z + 30.0
	mesh.bottom_radius = l.z + 30.0
	mesh.height = 4.0
	mesh.radial_segments = 48
	var mat := StandardMaterial3D.new()
	mat.albedo_color = LAKE
	mat.roughness = 0.15
	mat.metallic_specular = 0.8
	var mi := MeshInstance3D.new()
	mi.name = "Lake"
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(l.x, mountain.lake_level, l.y)
	_scene.add_child(mi)


## Toy firs on a 26 m grid, jittered, where the forest is dense enough; bigger in the valley.
func _trees() -> void:
	var cells := int(Mountain.SIZE / TREE_CELL)
	_rows.resize(cells)
	var task := WorkerThreadPool.add_group_task(_tree_row, cells, -1, true, "mountain trees")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var xforms: Array[Transform3D] = []
	for row in _rows:
		xforms.append_array(row)
	_rows.clear()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _fir_mesh()
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Firs"
	mi.multimesh = mm
	var mat := World.toy(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	_scene.add_child(mi)


## One row of tree cells: the firs' transforms.
func _tree_row(j: int) -> void:
	var out: Array[Transform3D] = []
	for i in int(Mountain.SIZE / TREE_CELL):
		var x := -Mountain.HALF + (i + Mountain.rnd(i, j, 1)) * TREE_CELL
		var z := -Mountain.HALF + (j + Mountain.rnd(i, j, 2)) * TREE_CELL
		var y := grid_height(x, z)
		var nrm := grid_normal(x, z)
		var f := mountain.forest(x, z, y, nrm)
		if f <= 0.0 or Mountain.rnd(i, j, 3) > f * 0.95:
			continue
		var s := lerpf(2.6, 4.0, Mountain.rnd(i, j, 4)) * lerpf(1.0, 0.7, smoothstep(200.0, 800.0, y))
		var b := Basis(Vector3.UP, Mountain.rnd(i, j, 5) * TAU).scaled(Vector3(s, s, s))
		out.append(Transform3D(b, Vector3(x, y - 1.0, z)))
	_rows[j] = out


## Height from the built grid (bilinear): what the eye sees, and much cheaper than `height`.
func grid_height(x: float, z: float) -> float:
	var gx := clampf((x + Mountain.HALF) / GRID, 0.0, _n - 1.001)
	var gz := clampf((z + Mountain.HALF) / GRID, 0.0, _n - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var a := lerpf(_h[j * _n + i], _h[j * _n + i + 1], fx)
	var b := lerpf(_h[(j + 1) * _n + i], _h[(j + 1) * _n + i + 1], fx)
	return lerpf(a, b, fz)


func grid_normal(x: float, z: float) -> Vector3:
	var e := GRID
	return Vector3(grid_height(x - e, z) - grid_height(x + e, z), 2.0 * e,
		grid_height(x, z - e) - grid_height(x, z + e)).normalized()


## A light fir for the far view: stem, three cones, a snowy tip (about 70 triangles).
static func _fir_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	World._cone(st, 0.0, 1.5, 0.45, TRUNK, 6, 0.45)
	var tiers := [[1.0, 4.4, 2.6], [2.8, 6.2, 2.0], [4.6, 8.0, 1.4]]
	for t in tiers.size():
		World._cone(st, tiers[t][0], tiers[t][1], tiers[t][2], FIR if t % 2 == 0 else FIR_DARK, 7)
	World._cone(st, 7.0, 8.2, 0.65, Color(0.97, 0.98, 1.0), 7)
	st.index()
	st.generate_normals()
	return st.commit()


## Bright chalets round a little square, with a church, at the foot of the mountain.
func _village() -> void:
	var v := mountain.village
	var root := Node3D.new()
	root.name = "Village"
	_scene.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 31 + 7
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < 70 and tries < 1500:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * Mountain.VILLAGE_RADIUS * 0.75 + 40.0
		var p := v + Vector2(cos(a), sin(a)) * r
		var ok := true
		for q in placed:
			if q.distance_to(p) < 70.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var size := Vector3(rng.randf_range(30, 46), rng.randf_range(20, 30), rng.randf_range(34, 50))
		_chalet(root, Vector3(p.x, mountain.height(p.x, p.y), p.y), size, rng.randf_range(-0.3, 0.3),
			CHALET_WALLS[rng.randi() % CHALET_WALLS.size()])
	# the church in the middle
	var y := mountain.height(v.x, v.y)
	_chalet(root, Vector3(v.x, y, v.y), Vector3(44, 34, 66), 0.0, Color(0.96, 0.94, 0.88))
	var tower := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(20, 70, 20)
	tower.mesh = box
	tower.material_override = World.toy(Color(0.96, 0.94, 0.88))
	tower.position = Vector3(v.x, y + 35.0, v.y + 40.0)
	root.add_child(tower)
	var spire := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 15.0
	cone.height = 36.0
	cone.radial_segments = 8
	spire.mesh = cone
	spire.material_override = World.toy(Color("e8453c"))
	spire.position = Vector3(v.x, y + 88.0, v.y + 40.0)
	root.add_child(spire)


func _chalet(root: Node3D, at: Vector3, size: Vector3, yaw_: float, wall: Color) -> void:
	var house := Node3D.new()
	house.position = at
	house.rotation.y = yaw_
	root.add_child(house)
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	body.mesh = box
	body.material_override = World.toy(wall)
	body.position.y = size.y * 0.5 - 1.0
	house.add_child(body)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(size.x + 5.0, size.y * 0.6, size.z + 5.0)
	roof.mesh = prism
	roof.material_override = World.toy(Color(0.97, 0.98, 1.0))
	roof.position.y = size.y - 1.0 + size.y * 0.3
	house.add_child(roof)


## A tall orange flag on every col: the way over to the next valley.
func _cols() -> void:
	var root := Node3D.new()
	root.name = "Cols"
	_scene.add_child(root)
	for c in mountain.cols:
		var post := World.knob_post(150.0, 9.0, Color("f07f3c"), Color("f2b632"))
		post.scale = Vector3.ONE
		post.position = Vector3(c.x, grid_height(c.x, c.z) - 2.0, c.z)
		root.add_child(post)
		var flag := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(110.0, 60.0, 4.0)
		flag.mesh = box
		flag.material_override = World.toy(Color("f07f3c"))
		flag.position = post.position + Vector3(0.0, 115.0, 0.0)
		flag.rotation.y = atan2(c.x, c.z) + PI * 0.5
		flag.position += Vector3(cos(flag.rotation.y), 0.0, -sin(flag.rotation.y)) * 55.0
		root.add_child(flag)


## The station drawn like a piste map: each piste a ribbon in its colour on the snow with its
## number, each lift a dark cable on pylons between two yellow stations.
func _resort_layer() -> void:
	resort = Resort.new(mountain)
	_resort_node = Node3D.new()
	_resort_node.name = "Resort"
	_resort_node.visible = show_pistes
	_scene.add_child(_resort_node)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var num := 0
	for p in resort.pistes:
		num += 1
		var path: PackedVector3Array = p.path
		var c: Color = ZONES[p.level]
		st.set_color(c)
		var pts := PackedVector3Array()
		for k in range(0, path.size(), 3):
			pts.append(path[k])
		pts.append(path[path.size() - 1])
		var half := 26.0
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for k in pts.size():
			var a := pts[maxi(k - 1, 0)]
			var b := pts[mini(k + 1, pts.size() - 1)]
			var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * half
			var l := pts[k] + side
			var r := pts[k] - side
			l.y = grid_height(l.x, l.z) + 5.0
			r.y = grid_height(r.x, r.z) + 5.0
			if k > 0:
				for v in [prev_l, l, prev_r, prev_r, l, r]:
					st.add_vertex(v)
			prev_l = l
			prev_r = r
		var lab := Label3D.new()
		lab.text = str(num)
		lab.font = UI.font(800)
		lab.font_size = 40
		lab.outline_size = 14
		lab.modulate = c.lightened(0.1) if p.level < 3 else Color("1d2733")
		lab.outline_modulate = Color.WHITE
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.fixed_size = true
		lab.pixel_size = 0.0009
		lab.no_depth_test = true
		var at := path[mini(path.size() / 3, path.size() - 1)]
		lab.position = Vector3(at.x, grid_height(at.x, at.z) + 40.0, at.z)
		_resort_node.add_child(lab)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Pistes"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_resort_node.add_child(mi)
	for l in resort.lifts:
		_lift(l)


func _lift(l: Dictionary) -> void:
	var a: Vector3 = l.a
	var b: Vector3 = l.b
	var up := 45.0
	var cable := MeshInstance3D.new()
	var box := BoxMesh.new()
	var span := (b - a)
	box.size = Vector3(14.0, 14.0, span.length())
	cable.mesh = box
	cable.material_override = World.toy(Color("1d2733"))
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (a + b) * 0.5 + Vector3(0, up, 0)
	cable.look_at_from_position(mid, b + Vector3(0, up, 0), Vector3.UP)
	_resort_node.add_child(cable)
	var pylons := int(span.length() / 260.0)
	for k in range(1, pylons + 1):
		var p := a.lerp(b, float(k) / (pylons + 1))
		var g := grid_height(p.x, p.z)
		var top := p.y + up
		if top - g < 8.0:
			continue
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 7.0
		cyl.bottom_radius = 9.0
		cyl.height = top - g
		cyl.radial_segments = 6
		post.mesh = cyl
		post.material_override = World.toy(Color("f2b632"))
		post.position = Vector3(p.x, (g + top) * 0.5, p.z)
		_resort_node.add_child(post)
	for end in [a, b]:
		var stn := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(80, 50, 80)
		stn.mesh = sb
		stn.material_override = World.toy(Color("f2b632") if l.kind != "gondola" else Color("e8453c"))
		stn.position = end + Vector3(0, 25, 0)
		_resort_node.add_child(stn)


## Cotton clouds: clusters of soft white balls hanging round the summit and the shoulders.
func _clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 17 + 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.62, 0.75)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 16
	ball.rings = 8
	var root := Node3D.new()
	root.name = "Clouds"
	_scene.add_child(root)
	for k in 6:
		var pk: Array = mountain.peaks[k % mountain.peaks.size()]
		var a := rng.randf() * TAU
		var c := Vector3(pk[0].x + cos(a) * 700.0, pk[1] * rng.randf_range(0.55, 0.75), pk[0].y + sin(a) * 500.0 + 300.0)
		for b in 6:
			var mi := MeshInstance3D.new()
			mi.mesh = ball
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var r := rng.randf_range(70.0, 130.0)
			mi.scale = Vector3(r * 1.3, r * 0.8, r)
			mi.position = c + Vector3((b - 2.5) * 95.0, rng.randf_range(-20.0, 30.0), rng.randf_range(-60.0, 60.0))
			root.add_child(mi)


# --- camera and touches -------------------------------------------------------------------

func _process(dt: float) -> void:
	if ride:
		return
	idle += dt
	if idle > 3.0:
		yaw += dt * 0.06
	_place_camera()


func _place_camera() -> void:
	pitch = clampf(pitch, 0.08, 1.35)
	dist = clampf(dist, 900.0, 20000.0)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = target + off
	cam.look_at(target, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if ride:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch = _spread()
		idle = 0.0
	elif e is InputEventScreenDrag:
		if not _touches.has(e.index):
			return
		_touches[e.index] = e.position
		idle = 0.0
		if _touches.size() >= 2:
			var s := _spread()
			if _pinch > 0.0 and s > 0.0:
				dist *= _pinch / s
			_pinch = s
		else:
			yaw -= e.relative.x * 0.006
			pitch += e.relative.y * 0.004
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist *= 0.9
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist /= 0.9
		idle = 0.0


## SKI: into the station, at the top of the village's gondola (the map stays built underneath).
func ski() -> void:
	if ride:
		return
	_info.text = "Taking the gondola…"
	await get_tree().process_frame
	await get_tree().process_frame
	ride = Ride.new(self)
	ride.name = "Ride"
	ride.ended.connect(end_ride)
	_ride_look(true)
	add_child(ride)


## Back from a ride to the map.
func end_ride() -> void:
	if not ride:
		return
	remove_child(ride)
	ride.queue_free()
	ride = null
	_ride_look(false)
	cam.make_current()
	_info.text = "Mountain #%d  ·  summit %d m  ·  %d pistes  ·  %d lifts" % [seed, int(mountain.summit().y - Mountain.FLOOR), resort.pistes.size(), resort.lifts.size()]


## While riding: the map's layers that are drawn at map scale hide, the light and haze come in
## to ski scale (shadows round the skier, the far mountain in blue haze).
func _ride_look(on: bool) -> void:
	_ui.visible = not on
	for n in ["Terrain", "SkiZones", "Firs", "Plinth", "Resort", "Clouds"]:
		var node := _scene.get_node_or_null(n)
		if node:
			node.visible = not on if n != "SkiZones" else (zones and not on)
	if not on:
		_terrain_mi.visible = not zones
	_env.fog_depth_begin = 250.0 if on else 10000.0
	_env.fog_depth_end = 4500.0 if on else 32000.0
	_env.fog_density = 0.85 if on else 0.35
	_env.ambient_light_energy = 0.2 if on else 0.18
	# riding: a warm low sun from the side, long blue shadows behind the mounds (Guillaume's
	# reference shot, 2026-12-21)
	_sun.rotation_degrees = Vector3(-27.0, -110.0, 0.0) if on else Vector3(-48.0, -40.0, 0.0)
	_sun.light_color = Color(1.0, 0.88, 0.72) if on else Color(1.0, 0.96, 0.88)
	_sun.light_energy = 0.62 if on else 0.5
	_sun.shadow_opacity = 0.6 if on else 1.0
	_env.ambient_light_color = Color(0.55, 0.68, 1.0) if on else Color(0.6, 0.72, 1.0)
	_sun.directional_shadow_max_distance = 180.0 if on else 24000.0
	_sun.shadow_bias = 0.1 if on else 0.6
	_sun.shadow_normal_bias = 1.5 if on else 2.0


func _spread() -> float:
	if _touches.size() < 2:
		return 0.0
	var p: Array = _touches.values()
	return (p[0] as Vector2).distance_to(p[1])


# --- 2D overlay ---------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_title = UI.label("THE MOUNTAIN", 44, 800)
	_ui.add_child(_title)
	_info = UI.label("", 22, 500, UI.SOFT)
	_ui.add_child(_info)
	var hint := UI.label("Drag to turn · pinch to zoom", 22, 500, UI.SOFT)
	hint.name = "Hint"
	_ui.add_child(hint)
	var again := UI.button("NEW MOUNTAIN", false)
	again.name = "NewMountain"
	again.pressed.connect(_on_new)
	_ui.add_child(again)
	_pistes_btn = UI.button("HIDE PISTES", false)
	_pistes_btn.name = "Pistes"
	_pistes_btn.custom_minimum_size = Vector2(0, 72)
	_pistes_btn.add_theme_font_size_override("font_size", 24)
	_pistes_btn.pressed.connect(func() -> void: set_pistes(not show_pistes))
	_ui.add_child(_pistes_btn)
	_zones_btn = UI.button("SKI ZONES", false)
	_zones_btn.name = "Zones"
	_zones_btn.custom_minimum_size = Vector2(0, 72)
	_zones_btn.add_theme_font_size_override("font_size", 24)
	_zones_btn.pressed.connect(func() -> void: set_zones(not zones))
	_ui.add_child(_zones_btn)
	var legend := HBoxContainer.new()
	legend.name = "Legend"
	legend.add_theme_constant_override("separation", 18)
	legend.visible = false
	for k in 4:
		var l := UI.label(["Green", "Blue", "Red", "Black"][k], 24, 800, Color.WHITE)
		var p := PanelContainer.new()
		var sb := UI.box(ZONES[k], 20)
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		p.add_theme_stylebox_override("panel", sb)
		p.add_child(l)
		legend.add_child(p)
	_ui.add_child(legend)
	var go := UI.button("SKI")
	go.name = "Ski"
	go.pressed.connect(ski)
	_ui.add_child(go)
	_build = UI.label(UI.build_name(str(ProjectSettings.get_setting("application/config/version", ""))), 20, 500, UI.SOFT)
	_ui.add_child(_build)
	_update = UI.button("CHECK FOR UPDATES", false)
	_update.name = "Update"
	_update.custom_minimum_size = Vector2(0, 64)
	_update.add_theme_font_size_override("font_size", 22)
	_update.visible = Updater.available()
	_update.pressed.connect(_on_update)
	_ui.add_child(_update)
	_update_note = UI.label("", 20, 500, UI.SOFT)
	_ui.add_child(_update_note)
	_ui.resized.connect(_layout)
	_layout.call_deferred()


func _layout() -> void:
	var s := _ui.size
	var top := float(DisplayServer.get_display_safe_area().position.y) if OS.has_feature("mobile") else 0.0
	_title.position = Vector2(36, top + 40)
	_info.position = Vector2(38, top + 104)
	var hint: Label = _ui.get_node("Hint")
	hint.position = Vector2(38, top + 140)
	_zones_btn.size = _zones_btn.get_combined_minimum_size()
	_zones_btn.position = Vector2(s.x - 36 - _zones_btn.size.x, s.y - 330)
	_pistes_btn.size = _pistes_btn.get_combined_minimum_size()
	_pistes_btn.position = Vector2(s.x - 36 - _pistes_btn.size.x, s.y - 420)
	var legend: Control = _ui.get_node("Legend")
	legend.size = legend.get_combined_minimum_size()
	legend.position = Vector2(36, s.y - 318)
	var again: Button = _ui.get_node("NewMountain")
	var ski: Button = _ui.get_node("Ski")
	var w := (s.x - 36 * 2 - 20) * 0.5
	again.size = Vector2(w, 96)
	ski.size = Vector2(w, 96)
	again.position = Vector2(36, s.y - 230)
	ski.position = Vector2(36 + w + 20, s.y - 230)
	_build.position = Vector2(38, s.y - 84)
	_update.size = _update.get_combined_minimum_size()
	_update.position = Vector2(s.x - 36 - _update.size.x, s.y - 100)
	_update_note.position = Vector2(38, s.y - 56)


## NEW MOUNTAIN: says so first (building takes a second or two on a phone), then builds.
func _on_new() -> void:
	_info.text = "Building mountain #%d…" % (seed + 1)
	await get_tree().process_frame
	await get_tree().process_frame
	generate(seed + 1)


func _on_update() -> void:
	updater.tap()


func _on_update_changed() -> void:
	_update.text = updater.label()
	_update_note.text = updater.note
