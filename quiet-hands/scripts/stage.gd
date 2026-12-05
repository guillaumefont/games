class_name Stage
extends Node3D
## The level in 3D, built from Level's data, and everyone on it, driven by the Sim.
## Sim (x, y) metres map to 3D (x, 0, y): north is -Z, the camera looks north from the south.
## Night on a headland: moonlight with shadows, warm lamps, a moving sea, tall grass in the wind.
## All shapes are procedural (no imported models).

const SQUAD_COLORS := [Color(0.33, 0.88, 0.80), Color(0.98, 0.80, 0.36), Color(1.0, 0.50, 0.32)]
const PERCH_H := 9.2
const SEA_Y := -1.6
const CONE_CALM := Color(1.0, 0.95, 0.70)
const CONE_SUSP := Color(1.0, 0.70, 0.20)
const CONE_ALERT := Color(1.0, 0.25, 0.20)

var sim: Sim
var t := 0.0
var squad: Array[Figure] = []
var guard_figs: Array[Figure] = []
var fence_wires: Array[Node3D] = []
var lamp_lights: Array[OmniLight3D] = []
var lamp_bulbs: Array[MeshInstance3D] = []
var mast: Node3D
var mast_wreck: Node3D
var mast_light: OmniLight3D
var siren_light: OmniLight3D
var gen_light: MeshInstance3D
var window_mat: StandardMaterial3D
var boat: Node3D
var rowboat: Node3D
var mine_pool: Array[Node3D] = []
var charge: Node3D
var flag: Node3D             # a training's goal marker
var cones: MeshInstance3D
var overlay: MeshInstance3D
var flash_lights: Array[OmniLight3D] = []
var _flash_i := 0
var rings := []          # [pos, radius, age, color]
var fire: OmniLight3D
var fades := []          # [Rect2, height, mats, alpha]: buildings that fade when someone is behind

var _cone_mat: StandardMaterial3D
var _over_mat: StandardMaterial3D


func _ready() -> void:
	_environment()
	_ground()
	_sea()
	_vegetation()
	_structures()
	_fence()
	_mast()
	_props()
	_cones_and_overlay()
	for i in 3:
		var f := Figure.new()
		f.build(["wren", "keeper", "fuse"][i])
		add_child(f)
		squad.append(f)
	for i in 4:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.75, 0.45)
		l.omni_range = 9.0
		l.light_energy = 0.0
		add_child(l)
		flash_lights.append(l)


func bind(s: Sim) -> void:
	sim = s
	rings.clear()
	if flag == null:
		flag = Node3D.new()
		add_child(flag)
		put(Figure.cylinder(0.05, 0.05, 2.6), mat(Color(0.8, 0.8, 0.8)), Vector3(0, 1.3, 0), flag)
		put(Figure.box(Vector3(0.9, 0.55, 0.05)), glow(Color(1.0, 0.8, 0.25), 1.5), Vector3(0.47, 2.25, 0), flag)
	flag.visible = s.mission.goal == "reach"
	if flag.visible:
		flag.position = v3(s.mission.flag)
	for f in guard_figs:   # a mission has its own guards (and the officer's figure differs)
		f.queue_free()
	guard_figs.clear()


# ======================================================================= helpers

static func mat(c: Color, rough := 0.9) -> StandardMaterial3D:
	return Figure.mat(c, rough)


static func glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func put(mesh: Mesh, m: Material, at: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := Figure.part(mesh, m, at)
	parent.add_child(mi)
	return mi


static func v3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## A deterministic pseudo-random number from an integer (no RNG state needed for scenery).
static func hashf(i: int) -> float:
	var x := (i * 374761393 + 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return float(x % 10000) / 10000.0


# ======================================================================= world

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.50, 0.68)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.09, 0.14)
	env.fog_density = 0.004
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.72, 0.78, 0.92)
	moon.light_energy = 0.75
	moon.rotation_degrees = Vector3(-52, -35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)


## The ground: one texture painted from the level data (grass, tracks, shingle, meadow), on the
## land's footprint, with cliffs down to the sea around it.
func _ground() -> void:
	var ppm := 8
	var w := int(Level.SIZE.x * ppm)
	var h := int(Level.SIZE.y * ppm)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.08
	var track_pts := [Vector2(55, 37), Vector2(47, 31), Vector2(46, 22), Vector2(41, 15.5), Vector2(33, 15.8)]
	var track2 := [Vector2(33, 28.5), Vector2(42, 29.5), Vector2(47, 31)]
	for py in h:
		for px in w:
			var p := Vector2((px + 0.5) / ppm, (py + 0.5) / ppm)
			var n := noise.get_noise_2d(p.x * 3.0, p.y * 3.0)
			var c := Color(0.16, 0.21, 0.13).lerp(Color(0.20, 0.25, 0.14), n * 0.5 + 0.5)
			if Rect2(40.5, 6, 12, 14).has_point(p):
				c = Color(0.20, 0.24, 0.13).lerp(Color(0.24, 0.27, 0.15), n * 0.5 + 0.5)
			if Rect2(22, 2, 18, 12).has_point(p):
				c = Color(0.22, 0.22, 0.18).lerp(Color(0.26, 0.25, 0.20), n * 0.5 + 0.5)   # trodden compound
			if absf(p.x - 5.0) < 1.0 + n * 0.3 and p.y > 7 and p.y < 34:
				c = Color(0.30, 0.26, 0.19)
			if _near_poly(p, track_pts, 1.3 + n * 0.2) or _near_poly(p, track2, 1.1):
				c = Color(0.33, 0.28, 0.20).lerp(Color(0.27, 0.23, 0.17), n * 0.5 + 0.5)
			if Rect2(23, 18, 14, 10).has_point(p):
				c = Color(0.30, 0.27, 0.22).lerp(Color(0.26, 0.24, 0.20), n * 0.5 + 0.5)   # courtyard
			if (Level.SHORE_ROCKS[1] as Rect2).has_point(p) or p.y > 36.6:
				c = Color(0.38, 0.37, 0.34).lerp(Color(0.30, 0.30, 0.29), n * 0.5 + 0.5)  # shingle
			for r in Level.GRASS:
				if (r as Rect2).has_point(p):
					c = Color(0.13, 0.22, 0.11)
			img.set_pixel(px, py, c)
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 1.0
	var pm := PlaneMesh.new()
	pm.size = Level.SIZE
	put(pm, m, Vector3(Level.SIZE.x / 2, 0, Level.SIZE.y / 2))
	# cliffs: rough rock walls down to the sea on every side
	var rock := mat(Color(0.26, 0.24, 0.21))
	var depth := -SEA_Y + 0.6
	for side in 4:
		var horiz := side < 2
		var length := Level.SIZE.x if horiz else Level.SIZE.y
		var n := int(length / 2.0)
		for i in n:
			var u := (i + 0.5) / n * length
			var jitter := hashf(side * 100 + i)
			var sz := Vector3(2.2 + jitter, depth + jitter * 0.4, 1.2 + jitter)
			var at := Vector3(u, -depth / 2 + 0.05, -0.5 + jitter * 0.3) if side == 0 else Vector3(u, -depth / 2 + 0.05, Level.SIZE.y + 0.5 - jitter * 0.3)
			if not horiz:
				sz = Vector3(sz.z, sz.y, sz.x)
				at = Vector3(-0.5 + jitter * 0.3 if side == 2 else Level.SIZE.x + 0.5 - jitter * 0.3, -depth / 2 + 0.05, u)
			var b := put(Figure.box(sz), rock, at)
			b.rotation = Vector3((hashf(side * 50 + i) - 0.5) * 0.25, (jitter - 0.5) * 0.5, (hashf(side * 70 + i) - 0.5) * 0.25)
	# the jetty on its posts
	var j: Rect2 = Level.WALKABLE[1]
	var wood := mat(Color(0.36, 0.27, 0.18))
	put(Figure.box(Vector3(j.size.x, 0.18, j.size.y + 1.0)), wood, Vector3(j.get_center().x, -0.09, j.get_center().y + 0.5))
	for i in 5:
		for s in [-1, 1]:
			put(Figure.cylinder(0.12, 0.12, 2.4, 8), mat(Color(0.25, 0.19, 0.13)), Vector3(j.get_center().x + s * (j.size.x / 2 - 0.15), -1.2, j.position.y + 0.5 + i * 1.25))


static func _near_poly(p: Vector2, pts: Array, r: float) -> bool:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < r:
			return true
	return false


func _sea() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.02, 0.06, 0.11);
uniform vec3 crest : source_color = vec3(0.10, 0.18, 0.26);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wpos.x * 0.35 + TIME * 0.9) * 0.10 + cos(wpos.z * 0.45 + TIME * 0.7) * 0.08;
	VERTEX.y += w;
}
void fragment() {
	float n = sin(wpos.x * 1.3 + TIME * 1.1) * cos(wpos.z * 1.1 - TIME * 0.8);
	float m = sin(wpos.x * 0.4 - wpos.z * 0.6 + TIME * 0.5);
	ALBEDO = mix(deep, crest, clamp(n * 0.5 + m * 0.3, 0.0, 1.0) * 0.5);
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	NORMAL = normalize(NORMAL + vec3(n * 0.12, 0.0, m * 0.10));
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(220, 180)
	pm.subdivide_width = 110
	pm.subdivide_depth = 90
	put(pm, m, Vector3(30, SEA_Y, 20))


## Tall grass (blades in the wind), hedges and bushes (clumps of leaves), shore rocks.
func _vegetation() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
varying float h;
varying vec3 tint;
void vertex() {
	h = VERTEX.y;
	tint = COLOR.rgb;
	vec3 o = MODEL_MATRIX[3].xyz;
	VERTEX.x += sin(TIME * 1.6 + o.x * 0.6 + o.z * 0.3) * 0.12 * h;
	VERTEX.z += cos(TIME * 1.2 + o.x * 0.3) * 0.06 * h;
}
void fragment() {
	ALBEDO = tint * mix(0.45, 1.15, h);
	ROUGHNESS = 0.9;
}
"""
	var gm := ShaderMaterial.new()
	gm.shader = sh
	var blade := _blade_mesh()
	var xf := []
	for r in Level.GRASS:
		var rr: Rect2 = r
		var n := int(rr.size.x * rr.size.y * 5.0)
		for i in n:
			var p := rr.position + Vector2(hashf(i * 3 + int(rr.position.x * 17)) * rr.size.x, hashf(i * 7 + 1 + int(rr.position.y * 13)) * rr.size.y)
			xf.append([p, hashf(i * 11), 0.7 + hashf(i * 5) * 0.6])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade
	mm.instance_count = xf.size()
	for i in xf.size():
		var b := Basis(Vector3.UP, xf[i][1] * TAU).scaled(Vector3(1, xf[i][2], 1))
		mm.set_instance_transform(i, Transform3D(b, v3(xf[i][0])))
		mm.set_instance_color(i, Color(0.20, 0.36, 0.17).lerp(Color(0.32, 0.40, 0.18), hashf(i * 13)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = gm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# hedges and bushes: clumps of low-poly leaf balls
	var leaves := []
	for o in Level.OBSTACLES:
		if o[0] != "hedge":
			continue
		var r: Rect2 = o[1]
		var n := int(r.size.x * r.size.y * 2.2) + 4
		for i in n:
			var p := r.position + Vector2(hashf(i * 3 + int(r.position.y)) * r.size.x, hashf(i * 5 + 2 + int(r.position.x)) * r.size.y)
			leaves.append([v3(p, 0.5 + hashf(i) * 0.7), 0.55 + hashf(i * 9) * 0.25])
	for b in Level.BUSHES:
		for i in 7:
			var a := i * 0.9
			var p: Vector2 = b + Vector2(cos(a), sin(a)) * Level.BUSH_RADIUS * 0.55 * hashf(i + int(b.x))
			leaves.append([v3(p, 0.45 + hashf(i * 3 + int(b.y)) * 0.5), 0.55 + hashf(i * 7) * 0.25])
	var lm := MultiMesh.new()
	lm.transform_format = MultiMesh.TRANSFORM_3D
	lm.use_colors = true
	lm.mesh = Figure.sphere(1.0, 8)
	lm.instance_count = leaves.size()
	for i in leaves.size():
		lm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * leaves[i][1]), leaves[i][0]))
		lm.set_instance_color(i, Color(0.10, 0.24, 0.12).lerp(Color(0.16, 0.30, 0.13), hashf(i * 17)))
	var lmi := MultiMeshInstance3D.new()
	lmi.multimesh = lm
	var leaf_mat := mat(Color.WHITE, 0.95)
	leaf_mat.vertex_color_use_as_albedo = true
	lmi.material_override = leaf_mat
	add_child(lmi)
	# shore rocks: scattered stones
	var stones := []
	for r in Level.SHORE_ROCKS:
		var rr: Rect2 = r
		var n := int(rr.size.x * rr.size.y * 0.5)
		for i in n:
			var p := rr.position + Vector2(hashf(i * 19 + 3) * rr.size.x, hashf(i * 23 + 5) * rr.size.y)
			stones.append([p, 0.15 + hashf(i * 29) * 0.4, hashf(i * 31)])
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.use_colors = true
	sm.mesh = Figure.sphere(1.0, 6)
	sm.instance_count = stones.size()
	for i in stones.size():
		var s: float = stones[i][1]
		var b := Basis(Vector3.UP, stones[i][2] * TAU).scaled(Vector3(s * 1.3, s * 0.7, s))
		sm.set_instance_transform(i, Transform3D(b, v3(stones[i][0], s * 0.2)))
		sm.set_instance_color(i, Color(0.36, 0.36, 0.37).lerp(Color(0.46, 0.45, 0.42), hashf(i * 37)))
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = sm
	smi.material_override = leaf_mat
	add_child(smi)


func _blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0, sin(a)) * 0.07
		var off := Vector3(hashf(k + 40) - 0.5, 0, hashf(k + 50) - 0.5) * 0.25
		st.add_vertex(off - d)
		st.add_vertex(off + d)
		st.add_vertex(off + Vector3(0.03, 0.75, 0.02))
	st.generate_normals()
	return st.commit()


func _structures() -> void:
	var stone := mat(Color(0.46, 0.44, 0.40))
	var plaster := mat(Color(0.55, 0.52, 0.46))
	var roof := mat(Color(0.30, 0.22, 0.20))
	var wood := mat(Color(0.40, 0.30, 0.20))
	window_mat = glow(Color(1.0, 0.70, 0.35), 0.7)
	for o in Level.OBSTACLES:
		var r: Rect2 = o[1]
		var c := r.get_center()
		match o[0]:
			"lowwall":
				put(Figure.box(Vector3(r.size.x, 0.8, r.size.y)), stone, v3(c, 0.4))
				for i in int(r.size.x / 0.6 + r.size.y / 0.6):
					var u := (i + 0.5) / (r.size.x / 0.6 + r.size.y / 0.6)
					var p := r.position + r.size * Vector2(u if r.size.x > r.size.y else 0.5, 0.5 if r.size.x > r.size.y else u)
					put(Figure.box(Vector3(0.5, 0.18, r.size.y + 0.06) if r.size.x > r.size.y else Vector3(r.size.x + 0.06, 0.18, 0.5)), mat(Color(0.40, 0.38, 0.35)), v3(p, 0.84 + hashf(i) * 0.05))
			"rock":
				if r.position.x > 44 and r.position.x < 48.5 and r.position.y > 22:
					_sandbags(r)
				elif r.position.x > 38 and r.position.x < 40 and r.position.y > 23:
					for i in 3:
						put(Figure.box(Vector3(0.7, 0.7, 0.7)), wood, v3(r.position + Vector2(0.35 + (i % 2) * 0.7, 0.35 + (i / 2) * 0.7), 0.35))
					put(Figure.box(Vector3(0.7, 0.7, 0.7)), wood, v3(r.position + Vector2(0.7, 0.7), 1.05))
				else:
					var b := put(Figure.sphere(1.0, 7), mat(Color(0.34, 0.34, 0.35)), v3(c, 0.2))
					b.scale = Vector3(r.size.x * 0.62, 0.9, r.size.y * 0.7)
			"building":
				var g := Node3D.new()
				add_child(g)
				var h := 0.0
				if r.position.x > 50:
					_lighthouse(r, g)
					h = PERCH_H + 2.0
				elif r.size.x > 5:
					_barracks(r, plaster, roof, wood, g)
					h = 4.8
				else:
					_hut(r, stone, roof, g)
					h = 2.6
				_register_fade(g, r, h)


func _register_fade(g: Node3D, r: Rect2, h: float) -> void:
	var mats := []
	for mi in g.get_children():
		if mi is MeshInstance3D and mi.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = mi.material_override.duplicate()
			mi.material_override = m
			mats.append(m)
	fades.append([r, h, mats, 1.0])


func _barracks(r: Rect2, walls: Material, roof: Material, wood: Material, g: Node3D) -> void:
	var c := r.get_center()
	var h := 3.0
	put(Figure.box(Vector3(r.size.x, h, r.size.y)), walls, v3(c, h / 2), g)
	var pr := PrismMesh.new()
	pr.size = Vector3(r.size.y + 0.6, 1.8, r.size.x + 0.6)
	var ro := put(pr, roof, v3(c, h + 0.9), g)
	ro.rotation.y = PI / 2
	# chimney, door, windows (lit from inside)
	put(Figure.box(Vector3(0.6, 1.4, 0.6)), mat(Color(0.35, 0.30, 0.28)), v3(r.position + Vector2(2, 1.2), h + 1.5), g)
	put(Figure.box(Vector3(1.1, 2.1, 0.08)), wood, v3(Vector2(Level.OFFICER_DOOR.x, r.position.y - 0.02), 1.05))
	for i in 4:
		var x := r.position.x + 1.6 + i * 2.3
		if absf(x - Level.OFFICER_DOOR.x) < 1.0:
			continue
		put(Figure.box(Vector3(0.8, 0.8, 0.06)), window_mat, Vector3(x, 1.7, r.position.y - 0.03))
		put(Figure.box(Vector3(0.8, 0.8, 0.06)), window_mat, Vector3(x, 1.7, r.end.y + 0.03))


func _hut(r: Rect2, walls: Material, roof: Material, g: Node3D) -> void:
	var c := r.get_center()
	put(Figure.box(Vector3(r.size.x, 2.4, r.size.y)), walls, v3(c, 1.2), g)
	put(Figure.box(Vector3(r.size.x + 0.4, 0.15, r.size.y + 0.4)), roof, v3(c, 2.5), g)
	# the generator on the east wall, its warning lamp
	var gs := Level.GENERATOR_SPOT
	put(Figure.box(Vector3(0.7, 1.0, 1.4)), mat(Color(0.35, 0.40, 0.30), 0.6), v3(gs + Vector2(-0.45, 0), 0.5))
	gen_light = put(Figure.sphere(0.08, 8), glow(Color(1.0, 0.85, 0.2), 3.0), v3(gs + Vector2(-0.45, -0.5), 1.1))
	for k in 3:
		put(Figure.cylinder(0.025, 0.025, 2.0, 6), mat(Color(0.1, 0.1, 0.1)), v3(gs + Vector2(-0.2, -0.3 + k * 0.3), 1.0))


func _lighthouse(r: Rect2, g: Node3D) -> void:
	var c := r.get_center()
	var white := mat(Color(0.78, 0.76, 0.70))
	var red := mat(Color(0.55, 0.16, 0.14))
	put(Figure.cylinder(r.size.x * 0.42, r.size.x * 0.5, PERCH_H, 16), white, v3(c, PERCH_H / 2), g)
	for k in 3:
		put(Figure.cylinder(r.size.x * 0.455 - k * 0.02, r.size.x * 0.47 - k * 0.02, 0.8, 16), red, v3(c, 1.6 + k * 2.6), g)
	put(Figure.cylinder(r.size.x * 0.62, r.size.x * 0.62, 0.15, 16), mat(Color(0.2, 0.2, 0.22)), v3(c, PERCH_H + 0.05))   # gallery
	put(Figure.cylinder(0.75, 0.75, 1.3, 12), glow(Color(0.25, 0.30, 0.32), 0.3), v3(c, PERCH_H + 0.8))   # dead lamp room
	put(Figure.cylinder(0.1, 0.95, 0.7, 12), red, v3(c, PERCH_H + 1.8))
	# the door by the stair
	put(Figure.box(Vector3(0.9, 1.9, 0.1)), mat(Color(0.25, 0.18, 0.12)), v3(Level.LIGHTHOUSE_STAIR + Vector2(0, -0.95), 0.95))


func _sandbags(r: Rect2) -> void:
	var bag := mat(Color(0.48, 0.42, 0.30))
	var horiz := r.size.x > r.size.y
	var n := int((r.size.x if horiz else r.size.y) / 0.55)
	for row in 2:
		for i in n:
			var u := (i + 0.5 + row * 0.5) / n
			if u > 1.0:
				continue
			var p := r.position + Vector2(u * r.size.x, r.size.y / 2) if horiz else r.position + Vector2(r.size.x / 2, u * r.size.y)
			var b := put(Figure.capsule(0.2, 0.62), bag, v3(p, 0.2 + row * 0.34))
			b.rotation = Vector3(0, 0, PI / 2) if horiz else Vector3(PI / 2, 0, 0)
	if horiz and r.position.y < 23:
		# the machine gun on its tripod
		var gp := Vector2(46, 24.0)
		put(Figure.box(Vector3(0.12, 0.14, 1.2)), mat(Color(0.12, 0.12, 0.12), 0.4), v3(gp, 0.95))


func _fence() -> void:
	var post := mat(Color(0.30, 0.27, 0.22))
	var wire := mat(Color(0.36, 0.37, 0.38), 0.5)
	for f in Level.fence_segments():
		var r: Rect2 = f[0]
		var horiz := r.size.x > r.size.y
		var a := r.position + Vector2(0.12, 0.12)
		var b := r.end - Vector2(0.12, 0.12)
		put(Figure.cylinder(0.05, 0.06, 1.9, 6), post, v3(a, 0.95))
		var node := Node3D.new()
		add_child(node)
		var length := a.distance_to(b)
		for k in 3:
			var size := Vector3(length, 0.02, 0.02) if horiz else Vector3(0.02, 0.02, length)
			put(Figure.box(size), wire, v3((a + b) / 2, 0.5 + k * 0.6), node)
		# diagonal mesh hint
		var d := put(Figure.box(Vector3(length * 1.2, 0.015, 0.015) if horiz else Vector3(0.015, 0.015, length * 1.2)), wire, v3((a + b) / 2, 1.0), node)
		d.rotation = Vector3(0, 0, 0.75) if horiz else Vector3(0.75, 0, 0)
		fence_wires.append(node)
	for x in [30.0, 32.6]:
		put(Figure.cylinder(0.09, 0.1, 2.4, 8), post, Vector3(x, 1.2, 14))


func _mast() -> void:
	put(Figure.cylinder(Level.MAST_RADIUS, Level.MAST_RADIUS + 0.2, 0.5, 20), mat(Color(0.38, 0.38, 0.40)), v3(Level.MAST, 0.25))
	mast = Node3D.new()
	mast.position = v3(Level.MAST, 0.5)
	add_child(mast)
	var steel := mat(Color(0.42, 0.40, 0.38), 0.55)
	var hgt := 15.0
	var base := 1.0
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var from := Vector3(corner.x * base, 0, corner.y * base)
		var to := Vector3(corner.x * 0.12, hgt, corner.y * 0.12)
		_strut(mast, from, to, 0.05, steel)
	for k in 8:
		var y0 := k * hgt / 8.0
		var y1 := (k + 1) * hgt / 8.0
		var w0 := lerpf(base, 0.12, y0 / hgt)
		var w1 := lerpf(base, 0.12, y1 / hgt)
		for s in 4:
			var a := Vector2(-1, -1).rotated(s * PI / 2)
			var b := Vector2(-1, -1).rotated((s + 1) * PI / 2)
			_strut(mast, Vector3(a.x * w0, y0, a.y * w0), Vector3(b.x * w1, y1, b.y * w1), 0.02, steel)
			_strut(mast, Vector3(a.x * w1, y1, a.y * w1), Vector3(b.x * w1, y1, b.y * w1), 0.02, steel)
	put(Figure.box(Vector3(0.6, 0.6, 0.3)), mat(Color(0.5, 0.5, 0.52)), Vector3(0, hgt * 0.8, -0.3), mast)   # antenna dish
	put(Figure.sphere(0.14, 8), glow(Color(1, 0.1, 0.05), 4.0), Vector3(0, hgt + 0.1, 0), mast)
	mast_light = OmniLight3D.new()
	mast_light.light_color = Color(1, 0.15, 0.1)
	mast_light.omni_range = 7.0
	mast_light.position = Vector3(0, hgt, 0)
	mast.add_child(mast_light)
	# the wreck shown after the blast
	mast_wreck = Node3D.new()
	mast_wreck.position = v3(Level.MAST, 0.5)
	mast_wreck.visible = false
	add_child(mast_wreck)
	for k in 6:
		var a := k * 1.1
		var p := Vector3(cos(a), 0.2, sin(a)) * (0.6 + hashf(k) * 1.6)
		var s := put(Figure.box(Vector3(0.08, 0.08, 2.5 + hashf(k + 9) * 3.0)), mat(Color(0.25, 0.22, 0.2)), p, mast_wreck)
		s.rotation = Vector3(hashf(k + 3) * 0.6, a, hashf(k + 5) * 0.5)
	fire = OmniLight3D.new()
	fire.light_color = Color(1.0, 0.5, 0.15)
	fire.omni_range = 12.0
	fire.position = Vector3(0, 1.5, 0)
	mast_wreck.add_child(fire)


func _strut(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var len := a.distance_to(b)
	var mi := Figure.part(Figure.box(Vector3(r, len, r)), m, (a + b) / 2)
	parent.add_child(mi)
	var up := (b - a).normalized()
	var axis := Vector3.UP.cross(up)
	if axis.length() > 0.0001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up))


func _props() -> void:
	# lamps on their posts
	for l in Level.LAMPS:
		var p: Vector2 = l[0]
		put(Figure.cylinder(0.06, 0.08, 3.6, 8), mat(Color(0.18, 0.18, 0.2)), v3(p, 1.8))
		lamp_bulbs.append(put(Figure.sphere(0.2, 10), glow(Color(1.0, 0.85, 0.55), 4.0), v3(p, 3.6)))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.78, 0.48)
		light.omni_range = float(l[1]) + 2.5
		light.light_energy = 2.2
		light.position = v3(p, 3.4)
		add_child(light)
		lamp_lights.append(light)
	# the siren on its pole
	put(Figure.cylinder(0.06, 0.08, 4.0, 8), mat(Color(0.3, 0.3, 0.32)), v3(Level.SIREN, 2.0))
	var horn := put(Figure.cylinder(0.25, 0.08, 0.5, 10), mat(Color(0.5, 0.48, 0.42), 0.5), v3(Level.SIREN, 3.9))
	horn.rotation.x = PI / 2
	siren_light = OmniLight3D.new()
	siren_light.light_color = Color(1, 0.15, 0.1)
	siren_light.omni_range = 10.0
	siren_light.light_energy = 0.0
	siren_light.position = v3(Level.SIREN, 4.3)
	add_child(siren_light)
	# boats
	boat = _boat(Vector3(3.6, 1.2, 1.6), Color(0.30, 0.36, 0.40), true)
	boat.position = v3(Level.BOAT, SEA_Y + 0.35)
	rowboat = _boat(Vector3(2.4, 0.6, 1.1), Color(0.40, 0.30, 0.20), false)
	rowboat.position = v3(Level.ROWBOAT + Vector2(0, 0.9), SEA_Y + 0.4)
	rowboat.rotation.y = 0.5
	# the truck's stop: a few oil drums
	for i in 3:
		put(Figure.cylinder(0.3, 0.3, 0.9, 10), mat(Color(0.28, 0.30, 0.22)), v3(Level.TRUCK_STOP + Vector2(3.5 + i * 0.65, -1.4), 0.45))
	# mines and the charge
	for i in 8:
		var m := Node3D.new()
		put(Figure.cylinder(0.24, 0.26, 0.08, 12), mat(Color(0.25, 0.26, 0.22), 0.5), Vector3(0, 0.04, 0), m)
		put(Figure.cylinder(0.05, 0.05, 0.05, 8), glow(Color(1, 0.2, 0.1), 2.0), Vector3(0, 0.1, 0), m)
		add_child(m)
		mine_pool.append(m)
	charge = Node3D.new()
	put(Figure.box(Vector3(0.45, 0.3, 0.3)), mat(Color(0.55, 0.25, 0.12)), Vector3(0, 0.15, 0), charge)
	put(Figure.sphere(0.05, 8), glow(Color(1, 0.15, 0.1), 5.0), Vector3(0, 0.35, 0), charge)
	add_child(charge)


func _boat(size: Vector3, c: Color, cabin: bool) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var hull := mat(c, 0.7)
	put(Figure.box(Vector3(size.x, size.y * 0.6, size.z)), hull, Vector3(0, size.y * 0.3, 0), n)
	var bow := PrismMesh.new()
	bow.size = Vector3(size.z, size.y * 0.6, 1.0)
	var b := put(bow, hull, Vector3(size.x / 2 + 0.5, size.y * 0.3, 0), n)
	b.rotation = Vector3(0, PI / 2, PI / 2)
	b.rotation = Vector3(-PI / 2, 0, -PI / 2)
	if cabin:
		put(Figure.box(Vector3(1.2, 1.0, size.z * 0.8)), mat(Color(0.6, 0.58, 0.5)), Vector3(-0.6, size.y * 0.6 + 0.5, 0), n)
		put(Figure.box(Vector3(0.5, 0.35, 0.05)), window_mat if window_mat else glow(Color(1, 0.8, 0.4)), Vector3(-0.6, size.y * 0.6 + 0.65, size.z * 0.41), n)
	return n


func _cones_and_overlay() -> void:
	_cone_mat = StandardMaterial3D.new()
	_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_mat.vertex_color_use_as_albedo = true
	_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone_mat.no_depth_test = false
	_over_mat = _cone_mat.duplicate()
	_over_mat.no_depth_test = true
	_over_mat.render_priority = 2
	cones = MeshInstance3D.new()
	cones.mesh = ImmediateMesh.new()
	cones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cones)
	overlay = MeshInstance3D.new()
	overlay.mesh = ImmediateMesh.new()
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(overlay)


# ======================================================================= per frame

func on_event(kind: String, p: Vector2) -> void:
	match kind:
		"whistle": rings.append([p, Sim.WHISTLE_HEARD, 0.0, Color(0.5, 0.9, 1.0)])
		"bang": rings.append([p, Sim.BANG_HEARD, 0.0, Color(1.0, 0.7, 0.3)]); _flash(p, 1.0, 6.0)
		"shot": _flash(p, 0.6, 3.0)
		"miss", "hit": rings.append([p, Sim.RIFLE_HEARD, 0.0, Color(1, 1, 1, 0.7)])
		"shout": rings.append([p, Sim.SHOUT_HEARD, 0.0, Color(1.0, 0.25, 0.2)])
		"boom": _flash(p, 2.0, 12.0); rings.append([p, 20.0, 0.0, Color(1, 0.5, 0.2)])
		"blast": _flash(p, 3.0, 30.0)


func _flash(p: Vector2, h: float, energy: float) -> void:
	var l := flash_lights[_flash_i]
	_flash_i = (_flash_i + 1) % flash_lights.size()
	l.position = v3(p, h)
	l.light_energy = energy


func _process(delta: float) -> void:
	if sim == null:
		return
	t += delta
	for l in flash_lights:
		l.light_energy = maxf(0.0, l.light_energy - delta * 30.0)
	for r in rings.duplicate():
		r[2] += delta
		if r[2] > 0.8:
			rings.erase(r)
	_sync_world()
	_sync_fades(delta)
	_sync_people(delta)
	_draw_cones()
	_draw_overlay()


func _sync_world() -> void:
	for i in fence_wires.size():
		fence_wires[i].visible = not sim.fences[i][2]
	for i in lamp_lights.size():
		lamp_lights[i].visible = sim.lights_on
		lamp_bulbs[i].visible = sim.lights_on
	window_mat.emission_energy_multiplier = 0.7 if sim.lights_on else 0.05
	if gen_light:
		gen_light.visible = sim.lights_on
	mast.visible = not sim.mast_down
	mast_wreck.visible = sim.mast_down
	mast_light.light_energy = 1.5 if fmod(t, 1.0) < 0.5 else 0.0
	fire.light_energy = 2.5 + sin(t * 17.0) * 0.6 + sin(t * 7.0) * 0.5
	siren_light.light_energy = (4.0 if fmod(t, 0.6) < 0.3 else 0.5) if sim.alarm else 0.0
	boat.position.y = SEA_Y + 0.35 + sin(t * 1.1) * 0.08
	boat.rotation.z = sin(t * 0.9) * 0.03
	rowboat.position.y = SEA_Y + 0.4 + sin(t * 1.3 + 1.0) * 0.06
	for i in mine_pool.size():
		mine_pool[i].visible = i < sim.mines.size()
		if i < sim.mines.size():
			mine_pool[i].position = v3(sim.mines[i][0])
	charge.visible = sim.charge_planted
	if sim.charge_planted:
		charge.position = v3(sim.charge_pos, 0.5)


## A building fades out while one of the squad or a guard is behind it (the camera looks north).
func _sync_fades(delta: float) -> void:
	var pts := []
	for a in sim.agents:
		if a.in_play() and not a.perch:
			pts.append(a.pos)
	for g in sim.guards:
		if g.state != Sim.DEAD:
			pts.append(g.pos)
	for f in fades:
		var r: Rect2 = f[0]
		var behind := Rect2(r.position.x - 0.8, r.position.y - f[1] * 0.68 - 0.8, r.size.x + 1.6, f[1] * 0.68 + 0.8 + r.size.y * 0.5)
		var hide := false
		for p in pts:
			if behind.has_point(p):
				hide = true
				break
		var want := 0.28 if hide else 1.0
		f[3] = move_toward(f[3], want, delta * 4.0)
		for m in f[2]:
			var sm: StandardMaterial3D = m
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if f[3] < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
			sm.albedo_color.a = f[3]


func _sync_people(delta: float) -> void:
	for a in sim.agents:
		var f := squad[a.idx]
		f.visible = a.alive and not a.aboard and not a.benched
		if a.benched:
			continue
		if not a.alive:
			f.visible = true
			f.place(a.pos, a.facing)
			f.lie(true)
			continue
		if a.aboard:
			continue
		f.place(a.pos, a.aim_dir if a.aiming else a.facing, PERCH_H + 0.1 if a.perch else 0.0)
		if a.flat:
			f.lie(false)
			continue
		var low := a.idx != sim.active or not a.running
		f.animate(delta, 0.0 if a.running else (0.55 if low and a.moving else 0.35), a.aiming and a.idx == Sim.KEEPER or a.overwatch, a.running)
	while guard_figs.size() < sim.guards.size():
		var g := sim.guards[guard_figs.size()]
		var f := Figure.new()
		f.build("officer" if g.kind == "officer" else "guard")
		add_child(f)
		guard_figs.append(f)
	for i in guard_figs.size():
		var f := guard_figs[i]
		if i >= sim.guards.size():
			f.visible = false
			continue
		var g := sim.guards[i]
		f.visible = not g.body_hidden
		if g.state == Sim.DEAD:
			if g.body_carried:
				var w := sim.agents[Sim.WREN]
				f.place(w.pos, w.facing.orthogonal(), 1.45)
				f.carried()
			else:
				f.place(g.pos, g.facing)
				f.lie(true)
			continue
		f.place(g.pos, g.facing)
		f.animate(delta, 0.0, g.state == Sim.ALERT or g.state == Sim.STARTLED, g.state == Sim.ALERT and not g.path.is_empty())


# ----------------------------------------------------------------------- cones and marks

func _draw_cones() -> void:
	var im: ImmediateMesh = cones.mesh
	im.clear_surfaces()
	var any := false
	for g in sim.guards:
		if g.state == Sim.DEAD:
			continue
		if not any:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _cone_mat)
			any = true
		var col := CONE_CALM
		var a := 0.16
		match g.state:
			Sim.SUSPICIOUS: col = CONE_SUSP; a = 0.22
			Sim.STARTLED: col = CONE_ALERT; a = 0.30
			Sim.ALERT: col = CONE_ALERT; a = 0.24
		var wv := Sim.WARY if g.wary else 1.0
		var far := (Sim.FAR if sim.lights_on else Sim.FAR_DARK) * wv
		var near := Sim.NEAR * wv
		_cone(im, g.pos, g.facing, near, far, Color(col, a * 0.45), 0.05)
		_cone(im, g.pos, g.facing, 0.0, near, Color(col, a), 0.06)
	if any:
		im.surface_end()


func _cone(im: ImmediateMesh, p: Vector2, facing: Vector2, r0: float, r1: float, c: Color, y: float) -> void:
	var n := 18
	var half := deg_to_rad(Sim.CONE_DEG / 2.0)
	var prev_in := Vector3.ZERO
	var prev_out := Vector3.ZERO
	for i in n + 1:
		var d := facing.rotated(-half + 2.0 * half * i / n)
		var reach := _ray(p, d, r1)
		var pin := v3(p + d * minf(r0, reach), y)
		var pout := v3(p + d * reach, y)
		if i > 0:
			var c0 := Color(c, c.a * 0.9)
			var c1 := Color(c, c.a * (0.55 if r0 > 0 else 1.0))
			im.surface_set_color(c0); im.surface_add_vertex(prev_in)
			im.surface_set_color(c1); im.surface_add_vertex(prev_out)
			im.surface_set_color(c1); im.surface_add_vertex(pout)
			im.surface_set_color(c0); im.surface_add_vertex(prev_in)
			im.surface_set_color(c1); im.surface_add_vertex(pout)
			im.surface_set_color(c0); im.surface_add_vertex(pin)
		prev_in = pin
		prev_out = pout


func _ray(p: Vector2, d: Vector2, r: float) -> float:
	var best := r
	var q := p + d * r
	for o in Level.OBSTACLES:
		if o[0] != "building":
			continue
		var rect: Rect2 = o[1]
		var c := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		for i in 4:
			var hit = Geometry2D.segment_intersects_segment(p, q, c[i], c[(i + 1) % 4])
			if hit != null:
				best = minf(best, p.distance_to(hit))
	return best


## Flat ribbons and rings: aims, rings under the squad, noise, marked routes, overwatch, blast
## radius, the boat's boarding circle. Drawn over everything so they stay readable.
func _draw_overlay() -> void:
	var im: ImmediateMesh = overlay.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _over_mat)
	_tri_dummy(im)
	for a in sim.agents:
		if not a.in_play():
			continue
		var c: Color = SQUAD_COLORS[a.idx]
		var y := PERCH_H + 0.15 if a.perch else 0.04
		_ring(im, a.pos, 0.5, 0.62, Color(c, 0.9), y)
		if a.idx == sim.active:
			_ring(im, a.pos, 0.72, 0.8 + 0.04 * sin(t * 6.0), Color(1, 1, 1, 0.85), y)
		if a.hold_kind != "":
			_arc(im, a.pos, 0.95, 1.08, -PI / 2, -PI / 2 + TAU * a.hold_t / a.hold_need, Color(1, 1, 1, 0.95), y)
		_aim(im, a, c)
	var k := sim.agents[Sim.KEEPER]
	if k.in_play() and k.overwatch:
		var half := deg_to_rad(Sim.OVERWATCH_DEG / 2.0)
		var y := 0.07
		var o := v3(k.pos, y)
		for i in 8:
			var d0 := k.ow_dir.rotated(-half + 2.0 * half * i / 8.0)
			var d1 := k.ow_dir.rotated(-half + 2.0 * half * (i + 1) / 8.0)
			_tri(im, o, v3(k.pos + d0 * Sim.AIM_MAX, y), v3(k.pos + d1 * Sim.AIM_MAX, y), Color(SQUAD_COLORS[1], 0.13))
	for g in sim.guards:
		if g.marked_t > 0.0 and g.state != Sim.DEAD:
			var path := sim.route_ahead(g)
			for i in path.size() - 1:
				_dashes(im, path[i], path[i + 1], 0.12, Color(1, 0.85, 0.4, 0.85))
			_ring(im, g.pos, 0.6, 0.72, Color(1, 0.85, 0.4, 0.9), 0.05)
	for r in rings:
		var u: float = r[2] / 0.8
		var rad: float = r[1] * (0.3 + 0.7 * u)
		_ring(im, r[0], rad - 0.15, rad, Color(r[3], (1.0 - u) * 0.8), 0.08)
	if sim.charge_planted:
		_ring(im, Level.MAST, Sim.BLAST - 0.15, Sim.BLAST, Color(1, 0.3, 0.2, 0.55 + 0.3 * sin(t * 8.0)), 0.08)
	if sim.mast_down:
		_ring(im, Level.BOARD_POINT, Level.BOARD_RADIUS - 0.15, Level.BOARD_RADIUS, Color(0.4, 1.0, 0.6, 0.6 + 0.3 * sin(t * 4.0)), 0.1)
	im.surface_end()


func _aim(im: ImmediateMesh, a: Sim.Agent, c: Color) -> void:
	if not a.aiming:
		return
	match a.idx:
		Sim.WREN:
			_ribbon(im, a.pos, a.pos + a.aim_dir * Sim.LUNGE, 0.12, Color(c, 0.9), 0.06)
			_disc(im, a.pos + a.aim_dir * Sim.LUNGE, 0.18, c, 0.06)
		Sim.KEEPER:
			var e := a.pos + a.aim_dir * a.aim_len
			var y0 := PERCH_H + 1.4 if a.perch else 1.4
			if a.aim_blocked:
				_ribbon3(im, v3(a.pos, y0), v3(e, 1.2), 0.05, Color(1, 0.3, 0.2, 0.6))
				return
			var s := clampf(a.aim_settle / Sim.AIM_SETTLE, 0.0, 1.0)
			_ribbon3(im, v3(a.pos, y0), v3(e, 1.2), 0.04 + 0.05 * s, Color(c, 0.35 + 0.6 * s))
			var rr := lerpf(1.1, 0.4, s)
			_ring(im, e, rr - 0.08, rr, Color(1, 1, 1, 0.8) if s < 1.0 else Color(1, 0.3, 0.2), 0.08)
		Sim.FUSE:
			var to := a.pos + a.aim_dir * a.aim_len
			var prev := v3(a.pos, 1.2)
			for i in range(1, 17):
				var u := i / 16.0
				var p := v3(a.pos.lerp(to, u), 1.2 * (1.0 - u) + sin(u * PI) * a.aim_len * 0.3)
				_ribbon3(im, prev, p, 0.07, Color(c, 0.9))
				prev = p
			_ring(im, to, Sim.BANG_HEARD - 0.12, Sim.BANG_HEARD, Color(c, 0.45), 0.07)
			_disc(im, to, 0.3, c, 0.07)


# ----- immediate-mesh primitives (all flat, facing up)

func _tri_dummy(im: ImmediateMesh) -> void:
	# a surface needs at least one triangle
	_tri(im, Vector3.ZERO, Vector3(0.001, 0, 0), Vector3(0, 0, 0.001), Color(0, 0, 0, 0))


func _tri(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	im.surface_set_color(col); im.surface_add_vertex(a)
	im.surface_set_color(col); im.surface_add_vertex(b)
	im.surface_set_color(col); im.surface_add_vertex(c)


func _quad(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(im, a, b, c, col)
	_tri(im, a, c, d, col)


func _ring(im: ImmediateMesh, p: Vector2, r0: float, r1: float, col: Color, y: float) -> void:
	_arc(im, p, r0, r1, 0.0, TAU, col, y)


func _arc(im: ImmediateMesh, p: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color, y: float) -> void:
	var n := maxi(8, int(absf(a1 - a0) * r1 * 3.0))
	n = mini(n, 96)
	for i in n:
		var u0 := lerpf(a0, a1, float(i) / n)
		var u1 := lerpf(a0, a1, float(i + 1) / n)
		var d0 := Vector2.from_angle(u0)
		var d1 := Vector2.from_angle(u1)
		_quad(im, v3(p + d0 * r0, y), v3(p + d0 * r1, y), v3(p + d1 * r1, y), v3(p + d1 * r0, y), col)


func _disc(im: ImmediateMesh, p: Vector2, r: float, col: Color, y: float) -> void:
	for i in 12:
		_tri(im, v3(p, y), v3(p + Vector2.from_angle(i * TAU / 12) * r, y), v3(p + Vector2.from_angle((i + 1) * TAU / 12) * r, y), col)


func _ribbon(im: ImmediateMesh, a: Vector2, b: Vector2, w: float, col: Color, y: float) -> void:
	_ribbon3(im, v3(a, y), v3(b, y), w, col)


func _ribbon3(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length() < 0.001:
		return
	var n := d.normalized().orthogonal() * w
	var o := Vector3(n.x, 0, n.y)
	_quad(im, a - o, a + o, b + o, b - o, col)


func _dashes(im: ImmediateMesh, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var n := int(a.distance_to(b) / 0.6)
	for k in n:
		if k % 2 == 0:
			_ribbon(im, a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), w, col, 0.06)
