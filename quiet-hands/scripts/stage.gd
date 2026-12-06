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
	env.background_color = Color(0.02, 0.035, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.43, 0.60)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.10, 0.16)
	env.fog_density = 0.0035
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.88
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.70, 0.77, 0.95)
	moon.light_energy = 1.05
	moon.rotation_degrees = Vector3(-48, -38, 0)
	moon.shadow_enabled = true
	moon.shadow_blur = 1.6
	moon.shadow_bias = 0.04
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 55.0
	add_child(moon)


## The ground: a splat map painted from the level data (meadow, tall grass, dirt tracks, the
## trodden compound, shingle) blended in a shader with real-scale soil, pebble and grass detail.
func _ground() -> void:
	var ppm := 4
	var w := int(Level.SIZE.x * ppm)
	var h := int(Level.SIZE.y * ppm)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track_pts := [Vector2(55, 37), Vector2(47, 31), Vector2(46, 22), Vector2(41, 15.5), Vector2(33, 15.8)]
	var track2 := [Vector2(33, 28.5), Vector2(42, 29.5), Vector2(47, 31)]
	var path := [Vector2(5, 34), Vector2(5, 7.5)]
	for py in h:
		for px in w:
			var p := Vector2((px + 0.5) / ppm, (py + 0.5) / ppm)
			var dirt := maxf(1.0 - _poly_dist(p, track_pts) / 1.5, 1.0 - _poly_dist(p, track2) / 1.2)
			dirt = maxf(dirt, 1.0 - _poly_dist(p, path) / 1.1)
			var gravel := 0.0
			gravel = maxf(gravel, _rect_soft(p, Rect2(22, 2, 18, 12), 0.8) * 0.85)
			gravel = maxf(gravel, _rect_soft(p, Rect2(23.5, 18.5, 13, 8.5), 1.2))
			var shingle := maxf(_rect_soft(p, Rect2(0, 36.4, 60, 3), 0.6), _rect_soft(p, Level.SHORE_ROCKS[1], 0.8))
			shingle = maxf(shingle, _rect_soft(p, Level.SHORE_ROCKS[0], 0.6) * 0.6)
			var tall := 0.0
			for r in Level.GRASS:
				tall = maxf(tall, _rect_soft(p, r, 0.9))
			img.set_pixel(px, py, Color(clampf(dirt, 0, 1), gravel, shingle, tall))
	var splat := ImageTexture.create_from_image(img)
	var sh := Shader.new()
	sh.code = GROUND_CODE
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("splat", splat)
	m.set_shader_parameter("size", Level.SIZE)
	m.set_shader_parameter("soil", Looks.tex("soil"))
	m.set_shader_parameter("soil_n", Looks.tex("soil", true))
	m.set_shader_parameter("pebbles", Looks.tex("pebbles"))
	m.set_shader_parameter("pebbles_n", Looks.tex("pebbles", true))
	m.set_shader_parameter("grain", Looks.tex("grain"))
	var pm := PlaneMesh.new()
	pm.size = Level.SIZE
	put(pm, m, Vector3(Level.SIZE.x / 2, 0, Level.SIZE.y / 2))
	_cliffs()
	# the jetty: planks on a frame, on posts going down into the sea
	var j: Rect2 = Level.WALKABLE[1]
	var deck := Looks.pattern("planks", Color(0.42, 0.34, 0.25), 0.22)
	put(Figure.box(Vector3(j.size.x, 0.12, j.size.y + 1.0)), deck, Vector3(j.get_center().x, -0.06, j.get_center().y + 0.5))
	var post := Looks.surf(Color(0.30, 0.24, 0.18), "fibre", 1.2)
	for i in 5:
		for s in [-1, 1]:
			put(Figure.cylinder(0.11, 0.13, 2.6, 8), post, Vector3(j.get_center().x + s * (j.size.x / 2 - 0.12), -1.2, j.position.y + 0.5 + i * 1.25))
	for s in [-1, 1]:
		put(Figure.box(Vector3(0.12, 0.2, j.size.y + 1.0)), post, Vector3(j.get_center().x + s * (j.size.x / 2 - 0.06), -0.2, j.get_center().y + 0.5))


const GROUND_CODE := """
shader_type spatial;
uniform sampler2D splat : filter_linear;
uniform vec2 size;
uniform sampler2D soil : repeat_enable, filter_linear_mipmap;
uniform sampler2D soil_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D pebbles : repeat_enable, filter_linear_mipmap;
uniform sampler2D pebbles_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wpos.xz;
	vec4 s = texture(splat, uv / size);
	float big = texture(soil, uv * 0.025).r;
	float mid = texture(soil, uv * 0.11).r;
	float fine = texture(grain, uv * 0.9).r;
	// ragged edges between ground types
	float j = (mid - 0.8) * 1.6;
	float dirt = smoothstep(0.35, 0.65, s.r + j);
	float gravel = smoothstep(0.35, 0.65, s.g + j * 0.8);
	float shingle = smoothstep(0.30, 0.60, s.b + j * 0.6);
	float tall = smoothstep(0.3, 0.7, s.a + j * 0.5);
	float patch = texture(soil, uv * 0.012 + vec2(0.37, 0.11)).r;
	vec3 meadow = mix(vec3(0.16, 0.21, 0.10), vec3(0.24, 0.27, 0.13), smoothstep(0.65, 0.95, big));
	meadow = mix(meadow, vec3(0.30, 0.28, 0.17), smoothstep(0.86, 0.97, patch) * 0.7);   // dry patches
	meadow *= fine * mix(0.88, 1.06, mid);
	meadow = mix(meadow, meadow * vec3(0.75, 0.9, 0.7), tall);
	vec3 earth = mix(vec3(0.30, 0.24, 0.17), vec3(0.36, 0.30, 0.22), mid) * texture(soil, uv * 0.6).r;
	// wheel ruts: two darker lines along the tracks
	vec3 grav = vec3(0.36, 0.34, 0.30) * texture(pebbles, uv * 0.55).r * mix(0.85, 1.05, big);
	vec3 shing = vec3(0.36, 0.34, 0.31) * texture(pebbles, uv * 0.9).r * mix(0.8, 1.05, mid);
	vec3 c = meadow;
	c = mix(c, grav, gravel);
	c = mix(c, earth, dirt);
	c = mix(c, shing, shingle);
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.85, shingle);
	vec3 nm = mix(texture(soil_n, uv * 0.6).rgb, texture(pebbles_n, uv * 0.7).rgb, max(gravel, shingle));
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(0.6, 1.4, max(gravel, shingle));
}
"""


static func _poly_dist(p: Vector2, pts: Array) -> float:
	var best := 1e9
	for i in pts.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p))
	return best


## 1 inside the rect, fading to 0 over `soft` metres outside it.
static func _rect_soft(p: Vector2, r: Rect2, soft: float) -> float:
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dy := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
	return clampf(1.0 - Vector2(dx, dy).length() / soft, 0.0, 1.0)


## Rock cliffs all round the headland: a broken, leaning rock face from the grass edge down into
## the sea, then a skirt of fallen boulders at its foot.
func _cliffs() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.25
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 6
	var depth := -SEA_Y + 1.2
	# the perimeter as a loop, with its outward direction
	var loop := []
	var step := 0.7
	var corners := [Vector2(0, 0), Vector2(Level.SIZE.x, 0), Level.SIZE, Vector2(0, Level.SIZE.y)]
	var outs := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var n := int(a.distance_to(b) / step)
		for i in n:
			var p := a.lerp(b, float(i) / n)
			var o: Vector2 = outs[side]
			if i == 0:
				o = (outs[side] + outs[(side + 3) % 4]).normalized()
			loop.append([p, o])
	var grid := []
	for i in loop.size():
		var col := []
		var p: Vector2 = loop[i][0]
		var o: Vector2 = loop[i][1]
		for k in rows + 1:
			var u := float(k) / rows
			var y := -u * depth
			var lean := u * 0.9 + noise.get_noise_2d(i * 1.0, k * 2.0) * 0.55 * (1.0 if k > 0 else 0.0)
			var along := Vector2(-o.y, o.x) * noise.get_noise_2d(i * 1.7 + 50.0, k * 3.0) * 0.3 * (1.0 if k > 0 else 0.0)
			var q := p + o * (lean + (0.0 if k > 0 else 0.0)) + along
			col.append(Vector3(q.x, y + noise.get_noise_2d(i * 2.3, k * 5.0 + 9.0) * 0.25 * (1.0 if k > 0 else 0.0), q.y))
		grid.append(col)
	for i in grid.size():
		var c0: Array = grid[i]
		var c1: Array = grid[(i + 1) % grid.size()]
		for k in rows:
			st.add_vertex(c0[k]); st.add_vertex(c1[k + 1]); st.add_vertex(c1[k])
			st.add_vertex(c0[k]); st.add_vertex(c0[k + 1]); st.add_vertex(c1[k + 1])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Looks.surf(Color(0.40, 0.38, 0.35), "stone", 2.6, 0.95, 1.2)
	add_child(mi)
	# fallen boulders at the foot
	var rocks := []
	for i in range(0, loop.size(), 2):
		var p: Vector2 = loop[i][0]
		var o: Vector2 = loop[i][1]
		if p.x > 53 and p.x < 57.5 and p.y > 37:
			continue   # keep the jetty clear
		var q := p + o * (1.3 + hashf(i * 7) * 1.4)
		rocks.append([Vector3(q.x, SEA_Y + 0.1, q.y), 0.5 + hashf(i * 3) * 0.9, i])
	_scatter_rocks(rocks, Color(0.36, 0.35, 0.33))


## Boulders and stones: [position, size, seed] each, as a few faceted rock shapes.
func _scatter_rocks(list: Array, c: Color) -> void:
	var shapes := []
	for k in 4:
		shapes.append(rock_mesh(k + 3))
	var per := [[], [], [], []]
	for r in list:
		per[int(r[2]) % 4].append(r)
	for k in 4:
		if per[k].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = shapes[k]
		mm.instance_count = per[k].size()
		for i in per[k].size():
			var r: Array = per[k][i]
			var s: float = r[1]
			var b := Basis(Vector3.UP, hashf(int(r[2]) * 13) * TAU).scaled(Vector3(s * (0.9 + hashf(int(r[2])) * 0.5), s * (0.55 + hashf(int(r[2]) + 7) * 0.3), s))
			mm.set_instance_transform(i, Transform3D(b, r[0]))
			mm.set_instance_color(i, c.lerp(Color(c.r * 1.25, c.g * 1.22, c.b * 1.15), hashf(int(r[2]) * 5)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := Looks.own(Color.WHITE, "stone", 1.2, 0.95, 1.2)
		m.vertex_color_use_as_albedo = true
		mmi.material_override = m
		add_child(mmi)


## A faceted rock: a sphere pushed in and out by noise, flat shaded. About 1 m across.
static func rock_mesh(seed: int, segs := 9) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 1.4
	var sm := Figure.sphere(0.5, segs)
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var moved := PackedVector3Array()
	for v in verts:
		var d := 1.0 + noise.get_noise_3dv(v * 2.0) * 0.35
		var w := v * d
		if w.y < -0.15:
			w.y = -0.15 + (w.y + 0.15) * 0.3   # flatter underneath, sits on the ground
		moved.append(w)
	for i in range(0, idx.size(), 3):
		for k in 3:
			st.add_vertex(moved[idx[i + k]])
	st.generate_normals()
	return st.commit()


func _sea() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.015, 0.045, 0.08);
uniform vec3 crest : source_color = vec3(0.07, 0.14, 0.20);
uniform vec2 land_min = vec2(0.0);
uniform vec2 land_max = vec2(60.0, 38.0);
varying vec3 wpos;
float wave(vec2 p, vec2 d, float f, float s, float t) { return sin(dot(p, d) * f + t * s); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = wave(wpos.xz, vec2(0.8, 0.6), 0.45, 0.9, TIME) * 0.09 + wave(wpos.xz, vec2(-0.3, 1.0), 0.7, 1.2, TIME) * 0.05;
	VERTEX.y += w;
}
void fragment() {
	vec2 p = wpos.xz;
	float n = wave(p, vec2(0.8, 0.6), 2.1, 1.6, TIME) * 0.5 + wave(p, vec2(-0.5, 0.9), 3.3, 2.1, TIME) * 0.3 + wave(p, vec2(0.2, -1.0), 5.0, 2.6, TIME) * 0.2;
	// distance from the rocks: foam where the sea meets the cliffs
	vec2 q = max(land_min - p, p - land_max);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float foam = smoothstep(1.6, 0.3, d) * smoothstep(0.7, 1.0, sin(d * 6.0 - TIME * 1.5) * 0.5 + 0.5 + n * 0.3);
	ALBEDO = mix(mix(deep, crest, n * 0.25 + 0.3), vec3(0.32, 0.36, 0.38), clamp(foam, 0.0, 1.0) * 0.6);
	ROUGHNESS = mix(0.22, 0.7, foam);
	SPECULAR = 0.5;
	NORMAL = normalize(NORMAL + vec3(n * 0.05, 0.0, wave(p, vec2(1.0, 0.1), 2.7, 1.3, TIME) * 0.04));
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(220, 180)
	pm.subdivide_width = 110
	pm.subdivide_depth = 90
	put(pm, m, Vector3(30, SEA_Y, 20))


## Tall grass (blades in the wind) in the grass zones and sparse tufts over the meadow, hedges
## and bushes (dense clumps of foliage), stones on the shore.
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
	ALBEDO = tint * mix(0.6, 1.15, h);
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.15, 0.2, 0.08);
}
"""
	var gm := ShaderMaterial.new()
	gm.shader = sh
	var blade := _blade_mesh()
	var xf := []
	for r in Level.GRASS:
		var rr: Rect2 = r
		var n := int(rr.size.x * rr.size.y * 9.0)
		for i in n:
			var p := rr.position + Vector2(hashf(i * 3 + int(rr.position.x * 17)) * rr.size.x, hashf(i * 7 + 1 + int(rr.position.y * 13)) * rr.size.y)
			xf.append([p, hashf(i * 11), 0.75 + hashf(i * 5) * 0.65, Color(0.20, 0.30, 0.13).lerp(Color(0.34, 0.36, 0.17), hashf(i * 13))])
	# the meadow: short tufts, thinner near tracks and the compound
	var k := 0
	for i in int(Level.SIZE.x * Level.SIZE.y * 1.4):
		var p := Vector2(hashf(i * 41 + 9) * Level.SIZE.x, hashf(i * 43 + 3) * (Level.SIZE.y - 3.0))
		k += 1
		if Rect2(21, 1, 20, 14).has_point(p) or Rect2(23, 17.5, 14, 10).has_point(p) or _poly_dist(p, [Vector2(5, 34), Vector2(5, 7.5)]) < 1.3:
			continue
		var blocked := false
		for o in Level.OBSTACLES:
			if (o[1] as Rect2).grow(0.3).has_point(p):
				blocked = true
		if blocked:
			continue
		xf.append([p, hashf(i * 47), 0.3 + hashf(i * 53) * 0.25, Color(0.22, 0.28, 0.14).lerp(Color(0.32, 0.33, 0.17), hashf(i * 59))])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade
	mm.instance_count = xf.size()
	for i in xf.size():
		var b := Basis(Vector3.UP, xf[i][1] * TAU).scaled(Vector3(1, xf[i][2], 1))
		mm.set_instance_transform(i, Transform3D(b, v3(xf[i][0])))
		mm.set_instance_color(i, xf[i][3])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = gm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# hedges and bushes: dense clumps of foliage
	var leaves := []
	for o in Level.OBSTACLES:
		if o[0] != "hedge":
			continue
		var r: Rect2 = o[1]
		var n := int(r.size.x * r.size.y * 5.0) + 6
		for i in n:
			var p := r.position + Vector2(hashf(i * 3 + int(r.position.y)) * r.size.x, hashf(i * 5 + 2 + int(r.position.x)) * r.size.y)
			leaves.append([v3(p, 0.45 + hashf(i) * 0.85), 0.45 + hashf(i * 9) * 0.3, i])
	for b in Level.BUSHES:
		for i in 12:
			var a := i * 2.4
			var p: Vector2 = b + Vector2(cos(a), sin(a)) * Level.BUSH_RADIUS * 0.7 * sqrt(hashf(i + int(b.x)))
			leaves.append([v3(p, 0.35 + hashf(i * 3 + int(b.y)) * 0.7), 0.42 + hashf(i * 7) * 0.3, i + int(b.x * 7)])
	var shapes := [rock_mesh(21, 10), rock_mesh(22, 10), rock_mesh(23, 10)]
	var lm := Looks.own(Color.WHITE, "pebbles", 0.55, 0.95, 1.6)
	lm.vertex_color_use_as_albedo = true
	for s in 3:
		var mmf := MultiMesh.new()
		mmf.transform_format = MultiMesh.TRANSFORM_3D
		mmf.use_colors = true
		mmf.mesh = shapes[s]
		var mine := leaves.filter(func(l): return int(l[2]) % 3 == s)
		mmf.instance_count = mine.size()
		for i in mine.size():
			var sz: float = mine[i][1] * 2.0
			mmf.set_instance_transform(i, Transform3D(Basis(Vector3.UP, hashf(int(mine[i][2]) * 3) * TAU).scaled(Vector3(sz, sz * 0.85, sz)), mine[i][0]))
			mmf.set_instance_color(i, Color(0.11, 0.20, 0.09).lerp(Color(0.20, 0.27, 0.11), hashf(int(mine[i][2]) * 17)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mmf
		mi.material_override = lm
		add_child(mi)
	# stones on the shore and the cove
	var stones := []
	for r in Level.SHORE_ROCKS:
		var rr: Rect2 = r
		var n := int(rr.size.x * rr.size.y * 0.9)
		for i in n:
			var p := rr.position + Vector2(hashf(i * 19 + 3) * rr.size.x, hashf(i * 23 + 5) * rr.size.y)
			stones.append([v3(p, 0.02), 0.18 + pow(hashf(i * 29), 2.0) * 0.6, i])
	_scatter_rocks(stones, Color(0.36, 0.34, 0.31))


func _blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := k * TAU / 5.0 + hashf(k + 30)
		var d := Vector3(cos(a), 0, sin(a)) * 0.035
		var off := Vector3(hashf(k + 40) - 0.5, 0, hashf(k + 50) - 0.5) * 0.3
		var lean := Vector3(hashf(k + 60) - 0.5, 0, hashf(k + 70) - 0.5) * 0.35
		st.add_vertex(off - d)
		st.add_vertex(off + d)
		st.add_vertex(off + lean + Vector3(0, 0.55 + hashf(k + 80) * 0.35, 0))
	st.generate_normals()
	return st.commit()


func _structures() -> void:
	window_mat = Looks.lit_glass(Color(1.0, 0.66, 0.32), 1.4)
	var wall_stone := Looks.pattern("blocks", Color(0.47, 0.45, 0.41), 0.26, 0.95)
	var cap := Looks.surf(Color(0.44, 0.43, 0.40), "stone", 1.0, 0.95, 1.0)
	var crate := Looks.pattern("planks", Color(0.46, 0.37, 0.25), 0.16)
	for o in Level.OBSTACLES:
		var r: Rect2 = o[1]
		var c := r.get_center()
		match o[0]:
			"lowwall":
				# a dry-stone wall with a row of rough capstones
				put(Figure.box(Vector3(r.size.x, 0.78, r.size.y)), wall_stone, v3(c, 0.39))
				var long := maxf(r.size.x, r.size.y)
				var horiz := r.size.x > r.size.y
				for i in int(long / 0.42):
					var u := (i + 0.5) * 0.42
					var p := r.position + (Vector2(u, r.size.y / 2) if horiz else Vector2(r.size.x / 2, u))
					var s := put(rock_mesh(40 + i % 5, 7), cap, v3(p, 0.82))
					s.scale = Vector3(0.48, 0.22, 0.62) if horiz else Vector3(0.62, 0.22, 0.48)
					s.rotation.y = (hashf(i * 7 + int(r.position.y)) - 0.5) * 0.6
			"rock":
				if r.position.x > 44 and r.position.x < 48.5 and r.position.y > 22:
					_sandbags(r)
				elif r.position.x > 38 and r.position.x < 40 and r.position.y > 23:
					_crates(r, crate)
				else:
					var b := put(rock_mesh(int(r.position.x * 7 + r.position.y)), Looks.surf(Color(0.40, 0.39, 0.37), "stone", 1.5, 0.95, 1.2), v3(c, 0.05))
					b.scale = Vector3(r.size.x * 1.15, 1.1, r.size.y * 1.2)
			"building":
				var g := Node3D.new()
				add_child(g)
				var h := 0.0
				if r.position.x > 50:
					_lighthouse(r, g)
					h = PERCH_H + 2.0
				elif r.size.x > 5:
					_barracks(r, g)
					h = 5.2
				else:
					_hut(r, g)
					h = 2.8
				_register_fade(g, r, h)


## Every material under the building's node, made its own so it can fade.
func _register_fade(g: Node3D, r: Rect2, h: float) -> void:
	var mats := []
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var m: Material = mi.material_override
		if m is StandardMaterial3D:
			var sm: StandardMaterial3D = m.duplicate()
			mi.material_override = sm
			mats.append(sm)
		elif m is ShaderMaterial:
			var shm: ShaderMaterial = m.duplicate()
			mi.material_override = shm
			mats.append(shm)
	fades.append([r, h, mats, 1.0])


## A window: frame, sill, two shutters folded open, lit glass. `out` = outward direction.
func _window(at: Vector3, out: Vector3, g: Node3D, w := 0.8, h := 1.0) -> void:
	var frame := Looks.surf(Color(0.62, 0.60, 0.55), "grain", 1.0, 0.8, 0.3)
	var shutter := Looks.pattern("boards", Color(0.30, 0.36, 0.30), 0.12)
	var side := Vector3(-out.z, 0, out.x)
	var face := Basis.looking_at(-out)
	var glass := put(Figure.box(Vector3(w, h, 0.04)), window_mat, at + out * 0.01, g)
	glass.basis = face
	for k in 4:   # frame bars
		var horiz := k < 2
		var b := put(Figure.box(Vector3(w + 0.12, 0.07, 0.08) if horiz else Vector3(0.07, h + 0.12, 0.08)), frame, at + out * 0.04 + (Vector3(0, (k * 2 - 1) * h / 2, 0) if horiz else side * ((k - 2) * 2 - 1) * w / 2), g)
		b.basis = face
	var mull := put(Figure.box(Vector3(0.04, h, 0.05)), frame, at + out * 0.04, g)
	mull.basis = face
	var sill := put(Figure.box(Vector3(w + 0.25, 0.06, 0.2)), frame, at + out * 0.1 - Vector3(0, h / 2 + 0.05, 0), g)
	sill.basis = face
	for s in [-1, 1]:
		var sh := put(Figure.box(Vector3(w * 0.5, h + 0.05, 0.04)), shutter, at + side * s * (w * 0.75 + 0.02) + out * 0.06, g)
		sh.basis = face


func _barracks(r: Rect2, g: Node3D) -> void:
	var c := r.get_center()
	var h := 3.2
	var plaster := Looks.surf(Color(0.60, 0.57, 0.50), "grain", 1.6, 0.95, 0.5)
	var plinth := Looks.pattern("blocks", Color(0.42, 0.40, 0.37), 0.3, 0.95)
	var tiles := Looks.pattern("tiles", Color(0.46, 0.25, 0.18), 0.32, 0.8)
	var wood := Looks.pattern("planks", Color(0.33, 0.24, 0.16), 0.14)
	var brick := Looks.pattern("bricks", Color(0.45, 0.28, 0.22), 0.09)
	put(Figure.box(Vector3(r.size.x + 0.12, 0.55, r.size.y + 0.12)), plinth, v3(c, 0.275), g)
	put(Figure.box(Vector3(r.size.x, h - 0.55, r.size.y)), plaster, v3(c, 0.55 + (h - 0.55) / 2), g)
	# corner quoins
	for cx in [r.position.x, r.end.x]:
		for cy in [r.position.y, r.end.y]:
			for k in 5:
				put(Figure.box(Vector3(0.36 if k % 2 == 0 else 0.24, 0.5, 0.36 if k % 2 == 1 else 0.24)), plinth, Vector3(cx, 0.8 + k * 0.5, cy), g)
	# gable roof along x: two tiled slopes over the eaves, plastered gable ends, ridge, chimney
	var rise := 1.9
	var half := r.size.y / 2 + 0.45
	var slope_len := sqrt(half * half + rise * rise)
	var ang := atan2(rise, half)
	for s in [-1, 1]:
		var slab := put(Figure.box(Vector3(r.size.x + 0.7, 0.14, slope_len)), tiles, Vector3(c.x, h + rise / 2 - 0.02, c.y + s * half / 2), g)
		slab.rotation.x = s * ang
	var gable := PrismMesh.new()
	gable.size = Vector3(r.size.y, rise, r.size.x - 0.02)
	var gm := put(gable, plaster, Vector3(c.x, h + rise / 2, c.y), g)
	gm.rotation.y = PI / 2
	put(Figure.cylinder(0.11, 0.11, r.size.x + 0.7, 8), tiles, Vector3(c.x, h + rise + 0.04, c.y), g).rotation.z = PI / 2
	put(Figure.box(Vector3(0.65, 2.2, 0.65)), brick, Vector3(r.position.x + 2, h + 1.6, r.position.y + 1.4), g)
	put(Figure.box(Vector3(0.8, 0.1, 0.8)), plinth, Vector3(r.position.x + 2, h + 2.75, r.position.y + 1.4), g)
	put(Figure.box(Vector3(0.65, 2.2, 0.65)), brick, Vector3(r.end.x - 2.5, h + 1.6, r.end.y - 1.4), g)
	put(Figure.box(Vector3(0.8, 0.1, 0.8)), plinth, Vector3(r.end.x - 2.5, h + 2.75, r.end.y - 1.4), g)
	# gutters
	for s in [-1, 1]:
		put(Figure.cylinder(0.06, 0.06, r.size.x + 0.7, 6), Looks.surf(Color(0.30, 0.31, 0.32), "grain", 1.0, 0.5, 0.2), Vector3(c.x, h - 0.05, c.y + s * (half + 0.05)), g).rotation.z = PI / 2
	# the door (north side, to the courtyard) with its frame and step
	var door := Vector3(Level.OFFICER_DOOR.x, 0, r.position.y)
	put(Figure.box(Vector3(1.1, 2.15, 0.08)), wood, door + Vector3(0, 1.08, -0.03))
	put(Figure.box(Vector3(1.4, 0.15, 0.6)), plinth, door + Vector3(0, 0.07, -0.3))
	put(Figure.box(Vector3(1.35, 0.12, 0.14)), plinth, door + Vector3(0, 2.25, -0.05))
	put(Figure.sphere(0.12, 8), Looks.lit_glass(Color(1.0, 0.75, 0.45), 2.0), door + Vector3(0.8, 2.4, -0.12))
	for i in 4:
		var x := r.position.x + 1.4 + i * 2.4
		if absf(x - Level.OFFICER_DOOR.x) < 1.2:
			x += 1.3
		_window(Vector3(x, 1.75, r.position.y - 0.02), Vector3(0, 0, -1), g)
		_window(Vector3(x, 1.75, r.end.y + 0.02), Vector3(0, 0, 1), g)
	for s in [-1, 1]:
		_window(Vector3(c.x + s * (r.size.x / 2 + 0.02), 1.75, c.y), Vector3(s, 0, 0), g)


func _hut(r: Rect2, g: Node3D) -> void:
	var c := r.get_center()
	var brick := Looks.pattern("bricks", Color(0.50, 0.35, 0.28), 0.085)
	var iron := Looks.pattern("corrugated", Color(0.38, 0.36, 0.33), 0.12, 0.6)
	var wood := Looks.pattern("boards", Color(0.34, 0.27, 0.19), 0.12)
	put(Figure.box(Vector3(r.size.x, 2.5, r.size.y)), brick, v3(c, 1.25), g)
	var roof := put(Figure.box(Vector3(r.size.x + 0.5, 0.06, r.size.y + 0.6)), iron, v3(c, 2.62), g)
	roof.rotation.x = 0.12
	put(Figure.box(Vector3(0.9, 1.95, 0.06)), wood, Vector3(c.x - 0.4, 0.98, r.end.y + 0.03), g)
	_window(Vector3(r.position.x - 0.02, 1.6, c.y), Vector3(-1, 0, 0), g, 0.6, 0.6)
	# the generator against the east wall, cables up the wall, its warning lamp
	var gs := Level.GENERATOR_SPOT
	var metal := Looks.surf(Color(0.30, 0.36, 0.27), "grain", 0.8, 0.55, 0.4)
	put(Figure.box(Vector3(0.7, 0.9, 1.4)), metal, v3(gs + Vector2(-0.45, 0), 0.45))
	put(Figure.box(Vector3(0.74, 0.08, 1.44)), Looks.surf(Color(0.2, 0.2, 0.2), "grain", 0.5, 0.5, 0.2), v3(gs + Vector2(-0.45, 0), 0.92))
	put(Figure.cylinder(0.05, 0.05, 0.8, 8), Looks.surf(Color(0.25, 0.2, 0.18), "grain", 0.5, 0.4, 0.2), v3(gs + Vector2(-0.6, 0.5), 1.3))
	put(Figure.cylinder(0.18, 0.18, 0.5, 10), Looks.surf(Color(0.55, 0.15, 0.12), "grain", 0.5, 0.5, 0.3), v3(gs + Vector2(0.1, 0.9), 0.25))
	gen_light = put(Figure.sphere(0.07, 8), glow(Color(1.0, 0.85, 0.2), 3.0), v3(gs + Vector2(-0.45, -0.5), 1.0))
	for k in 3:
		put(Figure.cylinder(0.02, 0.02, 1.6, 6), mat(Color(0.08, 0.08, 0.08)), v3(gs + Vector2(-0.78, -0.3 + k * 0.25), 1.6))


func _lighthouse(r: Rect2, g: Node3D) -> void:
	var c := r.get_center()
	var white := Looks.surf(Color(0.80, 0.78, 0.72), "grain", 1.8, 0.9, 0.5)
	var red := Looks.surf(Color(0.58, 0.16, 0.13), "grain", 1.8, 0.85, 0.4)
	var iron := Looks.surf(Color(0.16, 0.17, 0.18), "grain", 0.6, 0.45, 0.3)
	var rb := r.size.x * 0.5
	var rt := r.size.x * 0.40
	put(Figure.cylinder(rb + 0.15, rb + 0.25, 0.5, 20), Looks.pattern("blocks", Color(0.45, 0.43, 0.40), 0.25), v3(c, 0.25), g)
	put(Figure.cylinder(rt, rb, PERCH_H, 20), white, v3(c, PERCH_H / 2), g)
	for k in 2:
		var y0 := 2.6 + k * 3.2
		var f := y0 / PERCH_H
		var rr := lerpf(rb, rt, f) + 0.012
		put(Figure.cylinder(rr - 0.03, rr, 1.0, 20), red, v3(c, y0), g)
	for k in 3:   # small windows up the tower
		var y := 2.0 + k * 2.6
		var rr := lerpf(rb, rt, y / PERCH_H)
		put(Figure.box(Vector3(0.28, 0.45, 0.06)), window_mat if k == 0 else glow(Color(0.08, 0.1, 0.12), 0.0), v3(c + Vector2(0, rr + 0.0), y), g)
	# the gallery: platform, railing posts and rail
	put(Figure.cylinder(rt + 0.55, rt + 0.45, 0.18, 24), iron, v3(c, PERCH_H + 0.05), g)
	for k in 20:
		var a := k * TAU / 20.0
		put(Figure.cylinder(0.025, 0.025, 0.95, 5), iron, v3(c + Vector2(cos(a), sin(a)) * (rt + 0.5), PERCH_H + 0.6), g)
	var rail := TorusMesh.new()
	rail.inner_radius = rt + 0.47
	rail.outer_radius = rt + 0.53
	rail.rings = 32
	rail.ring_segments = 6
	put(rail, iron, v3(c, PERCH_H + 1.08), g)
	# the lantern room: glazing between iron posts, red dome, finial
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.16, 0.18)
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	put(Figure.cylinder(0.78, 0.78, 1.3, 12), glass, v3(c, PERCH_H + 0.85), g)
	for k in 8:
		var a := k * TAU / 8.0
		put(Figure.box(Vector3(0.06, 1.35, 0.06)), iron, v3(c + Vector2(cos(a), sin(a)) * 0.79, PERCH_H + 0.85), g)
	put(Figure.cylinder(0.12, 0.98, 0.75, 16), red, v3(c, PERCH_H + 1.88), g)
	put(Figure.sphere(0.12, 8), iron, v3(c, PERCH_H + 2.32), g)
	# the door by the stair, its frame and step
	var door := Level.LIGHTHOUSE_STAIR + Vector2(0, -0.95)
	put(Figure.box(Vector3(0.95, 2.0, 0.1)), Looks.pattern("boards", Color(0.22, 0.28, 0.30), 0.11), v3(door, 1.0))
	put(Figure.box(Vector3(1.2, 0.14, 0.55)), Looks.pattern("blocks", Color(0.45, 0.43, 0.40), 0.25), v3(door + Vector2(0, 0.25), 0.07))


func _sandbags(r: Rect2) -> void:
	var bag := Looks.surf(Color(0.52, 0.46, 0.33), "fibre", 0.45, 0.95, 1.0)
	var horiz := r.size.x > r.size.y
	var long := r.size.x if horiz else r.size.y
	var n := int(long / 0.52)
	for row in 3:
		for i in n:
			var u := (i + 0.5 + (row % 2) * 0.5) / n
			if u > 1.0:
				continue
			var across := 0.0
			var p := r.position + Vector2(u * r.size.x, r.size.y / 2 + across) if horiz else r.position + Vector2(r.size.x / 2 + across, u * r.size.y)
			var b := put(Figure.sphere(0.5, 8), bag, v3(p, 0.13 + row * 0.24))
			var j := hashf(i * 7 + row * 31 + int(r.position.x * 3))
			b.scale = Vector3(0.56, 0.26, 0.36) if horiz else Vector3(0.36, 0.26, 0.56)
			b.rotation.y = (j - 0.5) * 0.25
	if horiz and r.position.y < 23:
		# the machine gun on its tripod, ammunition boxes
		var gp := Vector2(46, 23.9)
		var gun := Looks.surf(Color(0.12, 0.12, 0.12), "grain", 0.4, 0.4, 0.2)
		put(Figure.box(Vector3(0.12, 0.16, 1.1)), gun, v3(gp, 0.98))
		put(Figure.cylinder(0.025, 0.025, 0.7, 6), gun, v3(gp + Vector2(0, -0.8), 1.0)).rotation.x = PI / 2
		for k in 3:
			var a := k * TAU / 3.0
			var leg := put(Figure.cylinder(0.015, 0.015, 0.9, 5), gun, v3(gp + Vector2(cos(a), sin(a)) * 0.25, 0.5))
			leg.rotation = Vector3(sin(a) * 0.4, 0, -cos(a) * 0.4)
		for k in 2:
			put(Figure.box(Vector3(0.3, 0.2, 0.18)), Looks.surf(Color(0.30, 0.33, 0.22), "grain", 0.5, 0.7, 0.3), v3(gp + Vector2(0.8 + k * 0.34, 0.9), 0.1))


## Stacked supply crates with dark corner battens.
func _crates(r: Rect2, planks: Material) -> void:
	var batten := Looks.surf(Color(0.28, 0.22, 0.15), "fibre", 0.6, 0.9, 0.5)
	var spots := [[Vector2(0.35, 0.35), 0.0, 0.7], [Vector2(1.05, 0.35), 0.0, 0.7], [Vector2(0.35, 1.05), 0.0, 0.7], [Vector2(0.7, 0.7), 0.7, 0.62]]
	for s in spots:
		var p: Vector2 = r.position + s[0]
		var z: float = s[2]
		var y: float = s[1] + z / 2
		var bx := put(Figure.box(Vector3(z, z, z)), planks, v3(p, y))
		bx.rotation.y = (hashf(int(p.x * 10)) - 0.5) * 0.3
		for e in 4:
			var q := Vector2(-1 if e % 2 == 0 else 1, -1 if e < 2 else 1) * (z / 2 - 0.02)
			var b := put(Figure.box(Vector3(0.07, z + 0.01, 0.07)), batten, v3(p + q.rotated(-bx.rotation.y), y))
			b.rotation.y = bx.rotation.y


func _fence() -> void:
	var post := Looks.surf(Color(0.52, 0.51, 0.48), "stone", 0.8, 0.95, 0.6)
	var wire := Looks.surf(Color(0.40, 0.40, 0.41), "grain", 0.5, 0.45, 0.1)
	var mesh := StandardMaterial3D.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = vec2(wpos.x + wpos.z, wpos.y) * 7.0;
	vec2 a = abs(fract(vec2(p.x + p.y, p.x - p.y) * 0.5) - 0.5);
	float l = min(a.x, a.y);
	if (l > 0.07) { discard; }
	ALBEDO = vec3(0.42, 0.43, 0.44);
	ROUGHNESS = 0.4;
	METALLIC = 0.6;
}
"""
	var link := ShaderMaterial.new()
	link.shader = sh
	for f in Level.fence_segments():
		var r: Rect2 = f[0]
		var horiz := r.size.x > r.size.y
		var a := r.position + Vector2(0.12, 0.12)
		var b := r.end - Vector2(0.12, 0.12)
		put(Figure.box(Vector3(0.12, 2.1, 0.12)), post, v3(a, 1.05))
		var node := Node3D.new()
		add_child(node)
		var length := a.distance_to(b)
		var q := QuadMesh.new()
		q.size = Vector2(length, 1.75)
		var panel := put(q, link, v3((a + b) / 2, 0.95), node)
		panel.rotation.y = 0.0 if horiz else PI / 2
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in 3:   # tension wire and two strands of barbed wire on top
			var y: float = [0.1, 1.85, 2.05][k]
			var size := Vector3(length, 0.018, 0.018) if horiz else Vector3(0.018, 0.018, length)
			put(Figure.box(size), wire, v3((a + b) / 2, y), node)
		fence_wires.append(node)
	for x in [30.0, 32.6]:
		put(Figure.box(Vector3(0.25, 2.5, 0.25)), Looks.pattern("blocks", Color(0.47, 0.45, 0.41), 0.25), Vector3(x, 1.25, 14))
	put(Figure.box(Vector3(2.9, 0.12, 0.12)), Looks.surf(Color(0.6, 0.55, 0.3), "grain", 0.5, 0.6, 0.2), Vector3(31.3, 1.2, 13.7))   # the raised barrier


func _mast() -> void:
	put(Figure.cylinder(Level.MAST_RADIUS, Level.MAST_RADIUS + 0.2, 0.5, 20), Looks.surf(Color(0.50, 0.49, 0.46), "stone", 1.0, 0.95, 0.8), v3(Level.MAST, 0.25))
	mast = Node3D.new()
	mast.position = v3(Level.MAST, 0.5)
	add_child(mast)
	var steel := Looks.surf(Color(0.46, 0.42, 0.38), "grain", 0.5, 0.55, 0.3)
	var hgt := 15.0
	var base := 1.0
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var from := Vector3(corner.x * base, 0, corner.y * base)
		var to := Vector3(corner.x * 0.12, hgt, corner.y * 0.12)
		_strut(mast, from, to, 0.06, steel)
	for k in 10:
		var y0 := k * hgt / 10.0
		var y1 := (k + 1) * hgt / 10.0
		var w0 := lerpf(base, 0.12, y0 / hgt)
		var w1 := lerpf(base, 0.12, y1 / hgt)
		for s in 4:
			var a := Vector2(-1, -1).rotated(s * PI / 2)
			var b := Vector2(-1, -1).rotated((s + 1) * PI / 2)
			_strut(mast, Vector3(a.x * w0, y0, a.y * w0), Vector3(b.x * w1, y1, b.y * w1), 0.025, steel)
			_strut(mast, Vector3(b.x * w0, y0, b.y * w0), Vector3(a.x * w1, y1, a.y * w1), 0.025, steel)
			_strut(mast, Vector3(a.x * w1, y1, a.y * w1), Vector3(b.x * w1, y1, b.y * w1), 0.03, steel)
	# antennas, a dish, guy wires to the ground
	put(Figure.cylinder(0.3, 0.3, 0.08, 16), Looks.surf(Color(0.6, 0.6, 0.6), "grain", 0.5, 0.4, 0.2), Vector3(0, hgt * 0.75, -0.4), mast).rotation.x = PI / 2
	put(Figure.cylinder(0.03, 0.03, 3.0, 6), steel, Vector3(0, hgt + 1.5, 0), mast)
	for k in 4:
		var a := k * PI / 2 + PI / 4
		var foot := Vector3(cos(a), -0.45, sin(a)) * 5.5
		foot.y = -0.45
		_strut(mast, Vector3(0, hgt * 0.7, 0), foot, 0.012, Looks.surf(Color(0.3, 0.3, 0.3), "grain", 0.5, 0.4, 0.1))
	put(Figure.sphere(0.14, 8), glow(Color(1, 0.1, 0.05), 4.0), Vector3(0, hgt + 3.05, 0), mast)
	mast_light = OmniLight3D.new()
	mast_light.light_color = Color(1, 0.15, 0.1)
	mast_light.omni_range = 7.0
	mast_light.position = Vector3(0, hgt + 3.0, 0)
	mast.add_child(mast_light)
	# the wreck shown after the blast: twisted beams, a scorched patch
	mast_wreck = Node3D.new()
	mast_wreck.position = v3(Level.MAST, 0.5)
	mast_wreck.visible = false
	add_child(mast_wreck)
	var burnt := Looks.surf(Color(0.18, 0.15, 0.13), "grain", 0.5, 0.8, 0.4)
	for k in 9:
		var a := k * 0.8
		var p := Vector3(cos(a), 0.1, sin(a)) * (0.6 + hashf(k) * 2.4)
		var s := put(Figure.box(Vector3(0.07, 0.07, 2.0 + hashf(k + 9) * 3.5)), burnt, p, mast_wreck)
		s.rotation = Vector3(hashf(k + 3) * 0.5, a, hashf(k + 5) * 0.5)
	var scorch := put(Figure.cylinder(3.0, 3.0, 0.02, 20), Looks.surf(Color(0.08, 0.07, 0.06), "soil", 2.0, 1.0, 0.3), Vector3(0, -0.47, 0), mast_wreck)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var iron := Looks.surf(Color(0.17, 0.18, 0.19), "grain", 0.6, 0.5, 0.3)
	# lamps: a post with an arm and an enamel shade
	for l in Level.LAMPS:
		var p: Vector2 = l[0]
		put(Figure.cylinder(0.06, 0.09, 3.8, 8), iron, v3(p, 1.9))
		put(Figure.box(Vector3(0.05, 0.05, 0.7)), iron, v3(p + Vector2(0, 0.3), 3.75))
		put(Figure.cylinder(0.05, 0.28, 0.2, 12), Looks.surf(Color(0.25, 0.30, 0.26), "grain", 0.5, 0.4, 0.2), v3(p + Vector2(0, 0.62), 3.68))
		lamp_bulbs.append(put(Figure.sphere(0.1, 10), glow(Color(1.0, 0.85, 0.55), 6.0), v3(p + Vector2(0, 0.62), 3.56)))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.76, 0.45)
		light.omni_range = float(l[1]) + 3.0
		light.light_energy = 2.4
		light.omni_attenuation = 1.4
		light.position = v3(p + Vector2(0, 0.62), 3.3)
		add_child(light)
		lamp_lights.append(light)
	# the siren on its pole, a junction box
	put(Figure.cylinder(0.07, 0.1, 4.2, 8), Looks.pattern("boards", Color(0.30, 0.25, 0.19), 0.1), v3(Level.SIREN, 2.1))
	var horn := put(Figure.cylinder(0.26, 0.08, 0.55, 12), Looks.surf(Color(0.52, 0.50, 0.44), "grain", 0.5, 0.45, 0.2), v3(Level.SIREN + Vector2(0, -0.2), 4.0))
	horn.rotation.x = PI / 2
	put(Figure.box(Vector3(0.3, 0.4, 0.15)), iron, v3(Level.SIREN + Vector2(0, 0.1), 1.4))
	siren_light = OmniLight3D.new()
	siren_light.light_color = Color(1, 0.15, 0.1)
	siren_light.omni_range = 10.0
	siren_light.light_energy = 0.0
	siren_light.position = v3(Level.SIREN, 4.4)
	add_child(siren_light)
	# telegraph poles along the track, wires between them
	var poles := [Vector2(52.5, 33.5), Vector2(48.8, 27.0), Vector2(48.6, 19.5), Vector2(43.5, 13.6), Vector2(37.4, 15.0)]
	var pole_m := Looks.surf(Color(0.30, 0.24, 0.18), "fibre", 1.5, 0.95, 0.6)
	for i in poles.size():
		var p: Vector2 = poles[i]
		put(Figure.cylinder(0.09, 0.12, 6.0, 8), pole_m, v3(p, 3.0))
		put(Figure.box(Vector3(1.1, 0.08, 0.08)), pole_m, v3(p, 5.7))
		if i > 0:
			var q: Vector2 = poles[i - 1]
			for s in [-0.45, 0.45]:
				_strut(self, v3(q, 5.75) + Vector3(s, 0, 0), v3(p, 5.75) + Vector3(s, 0, 0), 0.012, mat(Color(0.1, 0.1, 0.1)))
	# boats: a fishing boat at the jetty, the squad's rowboat in the cove
	boat = _boat(Vector3(4.2, 1.2, 1.7), Color(0.26, 0.33, 0.38), true)
	boat.position = v3(Level.BOAT, SEA_Y + 0.35)
	rowboat = _boat(Vector3(2.6, 0.6, 1.1), Color(0.40, 0.31, 0.21), false)
	rowboat.position = v3(Level.ROWBOAT + Vector2(0, 0.9), SEA_Y + 0.4)
	rowboat.rotation.y = 0.5
	# the truck's stop: fuel drums, jerrycans
	var drum := Looks.surf(Color(0.30, 0.32, 0.24), "grain", 0.6, 0.6, 0.3)
	var ring := Looks.surf(Color(0.22, 0.23, 0.18), "grain", 0.6, 0.6, 0.3)
	for i in 4:
		var p := Level.TRUCK_STOP + Vector2(3.4 + (i % 2) * 0.62, -1.6 + (i / 2) * 0.62)
		put(Figure.cylinder(0.29, 0.29, 0.88, 14), drum, v3(p, 0.44))
		for k in 2:
			put(Figure.cylinder(0.3, 0.3, 0.04, 14), ring, v3(p, 0.25 + k * 0.4))
	for i in 3:
		put(Figure.box(Vector3(0.17, 0.35, 0.26)), Looks.surf(Color(0.33, 0.36, 0.24), "grain", 0.5, 0.6, 0.3), v3(Level.TRUCK_STOP + Vector2(4.8 + i * 0.2, -1.0), 0.18))
	# mines and the charge
	for i in 8:
		var m := Node3D.new()
		put(Figure.cylinder(0.22, 0.26, 0.08, 14), Looks.surf(Color(0.27, 0.28, 0.22), "grain", 0.3, 0.5, 0.3), Vector3(0, 0.04, 0), m)
		put(Figure.cylinder(0.05, 0.05, 0.05, 8), glow(Color(1, 0.2, 0.1), 2.0), Vector3(0, 0.1, 0), m)
		add_child(m)
		mine_pool.append(m)
	charge = Node3D.new()
	put(Figure.box(Vector3(0.45, 0.3, 0.3)), Looks.surf(Color(0.50, 0.30, 0.16), "grain", 0.4, 0.8, 0.3), Vector3(0, 0.15, 0), charge)
	put(Figure.sphere(0.05, 8), glow(Color(1, 0.15, 0.1), 5.0), Vector3(0, 0.35, 0), charge)
	add_child(charge)


func _boat(size: Vector3, c: Color, cabin: bool) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var hull := Looks.pattern("planks", c, 0.18, 0.7)
	var deck := Looks.pattern("planks", Color(0.40, 0.33, 0.24), 0.14)
	put(Figure.box(Vector3(size.x, size.y * 0.6, size.z)), hull, Vector3(0, size.y * 0.3, 0), n)
	put(Figure.box(Vector3(size.x - 0.1, 0.05, size.z - 0.12)), deck, Vector3(0, size.y * 0.6 + 0.02, 0), n)
	var bow := PrismMesh.new()
	bow.size = Vector3(size.z, size.y * 0.6, 1.0)
	var b := put(bow, hull, Vector3(size.x / 2 + 0.5, size.y * 0.3, 0), n)
	b.rotation = Vector3(-PI / 2, 0, -PI / 2)
	put(Figure.box(Vector3(size.x + 0.9, 0.06, size.z + 0.04)), Looks.surf(Color(0.65, 0.62, 0.55), "grain", 0.5, 0.7, 0.2), Vector3(0.45, size.y * 0.6, 0), n)
	if cabin:
		put(Figure.box(Vector3(1.3, 1.0, size.z * 0.8)), Looks.pattern("boards", Color(0.66, 0.63, 0.55), 0.1), Vector3(-0.7, size.y * 0.6 + 0.5, 0), n)
		put(Figure.box(Vector3(1.5, 0.08, size.z * 0.9)), Looks.surf(Color(0.3, 0.3, 0.3), "grain", 0.5, 0.6, 0.2), Vector3(-0.7, size.y * 0.6 + 1.04, 0), n)
		put(Figure.box(Vector3(0.5, 0.35, 0.05)), window_mat if window_mat else glow(Color(1, 0.8, 0.4)), Vector3(-0.6, size.y * 0.6 + 0.65, size.z * 0.41), n)
		put(Figure.cylinder(0.05, 0.06, 3.0, 6), Looks.surf(Color(0.4, 0.33, 0.25), "fibre", 1.0), Vector3(0.6, size.y * 0.6 + 1.5, 0), n)
	else:
		for k in 2:
			put(Figure.box(Vector3(0.15, 0.04, size.z - 0.1)), Looks.pattern("planks", Color(0.45, 0.36, 0.25), 0.1), Vector3(-0.5 + k * 0.9, size.y * 0.5, 0), n)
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
	_animate_event(kind, p)
	match kind:
		"whistle": rings.append([p, Sim.WHISTLE_HEARD, 0.0, Color(0.5, 0.9, 1.0)])
		"bang": rings.append([p, Sim.BANG_HEARD, 0.0, Color(1.0, 0.7, 0.3)]); _flash(p, 1.0, 6.0)
		"shot": _flash(p, 0.6, 3.0)
		"miss", "hit": rings.append([p, Sim.RIFLE_HEARD, 0.0, Color(1, 1, 1, 0.7)])
		"shout": rings.append([p, Sim.SHOUT_HEARD, 0.0, Color(1.0, 0.25, 0.2)])
		"boom": _flash(p, 2.0, 12.0); rings.append([p, 20.0, 0.0, Color(1, 0.5, 0.2)])
		"blast": _flash(p, 3.0, 30.0)


## Who did it (the figure nearest the event) plays the move.
func _animate_event(kind: String, p: Vector2) -> void:
	var g := ""
	match kind:
		"lunge", "takedown", "fumble": squad[Sim.WREN].gesture("stab"); return
		"throw": squad[Sim.FUSE].gesture("throw"); return
		"vault": squad[Sim.WREN].gesture("vault"); return
		"whistle": squad[Sim.WREN].gesture("whistle"); return
		"mark": squad[Sim.KEEPER].gesture("point"); return
		"wound": g = "hit"
		"shot": g = "shoot"
		"startle": g = "startle"
		_: return
	var best: Figure = null
	var bd := 2.0
	for f in squad + guard_figs:
		var d := Vector2(f.position.x, f.position.z).distance_to(p)
		if f.visible and d < bd:
			bd = d
			best = f
	if best != null:
		best.gesture(g)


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
	# guards only count near the one you drive: a guard behind a far house doesn't fade it
	var me := sim.agents[sim.active].pos
	for g in sim.guards:
		if g.state != Sim.DEAD and g.pos.distance_to(me) < 9.0:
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
			Looks.fade_to(m, f[3])


func _sync_people(delta: float) -> void:
	for a in sim.agents:
		var f := squad[a.idx]
		f.visible = a.alive and not a.aboard and not a.benched
		if a.benched:
			continue
		if not a.alive:
			f.visible = true
			f.place(a.pos, a.facing)
			f.lie(true, delta)
			continue
		if a.aboard:
			continue
		f.place(a.pos, a.aim_dir if a.aiming else a.facing, PERCH_H + 0.1 if a.perch else 0.0)
		if a.flat:
			f.lie(false, delta)
			continue
		var low := a.idx != sim.active or not a.running
		f.animate(delta, 0.0 if a.running else (0.55 if low and a.moving else 0.35), a.aiming and a.idx == Sim.KEEPER or a.overwatch, a.running, a.hold_kind != "" and a.hold_kind != "drop" and a.hold_kind != "down")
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
				f.lie(true, delta)
			continue
		f.place(g.pos, g.facing)
		f.animate(delta, 0.15 if g.state == Sim.SUSPICIOUS else 0.0, g.state == Sim.ALERT, g.state == Sim.ALERT and not g.path.is_empty() or g.siren_runner)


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
