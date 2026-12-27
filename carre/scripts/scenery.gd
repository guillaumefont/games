class_name Scenery
extends Node3D
## Everything that stands beside the track: snowy firs, nets, flag panels, the start and the finish,
## and the light.

const SKY := """
shader_type sky;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform bool table = false;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float wave(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	vec3 c = mix(vec3(0.84, 0.87, 0.92), vec3(0.24, 0.42, 0.70), pow(clamp(up * 1.5, 0.0, 1.0), 0.6));
	float s = max(dot(d, sun_dir), 0.0);
	c += vec3(1.0, 0.86, 0.62) * (pow(s, 9.0) * 0.22 + pow(s, 900.0) * 3.0);
	// thin high cloud, and haze low down where the far country ends
	vec2 p = d.xz / max(up + 0.12, 0.05);
	float cl = wave(p.x * 0.9 + 3.0 + wave(p.y * 1.7) * 1.6) * 0.6 + wave(p.y * 2.6 - p.x * 1.1) * 0.4;
	c = mix(c, vec3(0.95, 0.96, 0.98), smoothstep(0.52, 0.95, cl) * 0.38 * smoothstep(0.02, 0.3, up));
	c = mix(vec3(0.80, 0.85, 0.92), c, smoothstep(-0.02, 0.12, up));
	if (table) {          // behind the map's model: plain paper, lighter where the light falls
		c = mix(vec3(0.70, 0.78, 0.88), vec3(0.87, 0.91, 0.96), smoothstep(0.0, 1.0, SCREEN_UV.y));
	}
	COLOR = c;
}
"""
const HAZE := Color(0.77, 0.82, 0.90)
const FOG := 0.00030
const SUN := Vector3(-0.84, 0.47, -0.27)      # towards the sun: low, ahead on the left; bake.py has the same

var course: Course
var air: Environment
var _sky: ShaderMaterial
var _far := Node3D.new()
var _bar: Node3D              # the start gate's flap
var _drop: Tween


func setup(c: Course, m: Mountain) -> void:
	course = c
	_light()
	_far_country(m)
	_nets()
	_panels()
	_gate()
	_markers()
	_arch(c.finish, "FINISH", Color("e0523a"), 10.0)
	_only_near(self)


## The course's small things are not drawn from across the mountain.
func _only_near(n: Node) -> void:
	for k in n.get_children():
		if k == _far:
			continue
		if k is GeometryInstance3D and k.visibility_range_end == 0.0:
			k.visibility_range_end = 700.0
		_only_near(k)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(SUN, Vector3.ZERO)
	sun.light_color = Color(1.0, 0.88, 0.67)
	sun.light_energy = 1.14
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 3.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.2
	sun.directional_shadow_max_distance = 110.0
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("sun_dir", SUN.normalized())
	sky.sky_material = m
	_sky = m
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.47, 0.65, 1.0)
	e.ambient_light_energy = 0.60
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled = true
	e.fog_light_color = HAZE
	e.fog_density = FOG
	e.fog_sky_affect = 0.0
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = e
	air = e
	add_child(we)


const FAR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D map : filter_nearest, repeat_disable;
uniform float x0;
uniform float cell;
uniform float n;
varying highp vec3 at;
varying float sunny;
varying float woody;
varying vec3 up;
highp float h(ivec2 i) {
	vec4 b = floor(texelFetch(map, clamp(i, ivec2(0), ivec2(int(n) - 1)), 0) * 255.0 + 0.5);
	return (b.r + b.g * 256.0) / 16.0 - 1000.0;
}
void vertex() {
	highp vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 i = ivec2((w.xz - x0) / cell + 0.5);
	float y = h(i);
	// under the mountain itself it stays out of sight
	vec2 in_ = vec2(min(w.x - INNER_X0, INNER_X1 - w.x), min(w.z - INNER_Z0, INNER_Z1 - w.z));
	y -= 90.0 * smoothstep(0.0, 64.0, min(in_.x, in_.y)) + 3.0 * step(-40.0, min(in_.x, in_.y));
	up = normalize(vec3(h(i - ivec2(1, 0)) - h(i + ivec2(1, 0)), 2.0 * cell, h(i - ivec2(0, 1)) - h(i + ivec2(0, 1))));
	at = vec3(w.x, y, w.z);
	vec2 sw = texelFetch(map, clamp(i, ivec2(0), ivec2(int(n) - 1)), 0).ab;
	sunny = sw.x;
	woody = sw.y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	NORMAL = up;
}
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 a = texture(grain, at.xz * 0.0021).rg - 0.5;
	vec2 b = texture(grain, at.zx * 0.0009).rg - 0.5;
	vec2 c1 = texture(grain, at.xz * 0.0071 + b * 0.2).rg - 0.5;
	// ribs and gullies between the points of the coarse grid, on the steep faces above all
	float steep = smoothstep(0.96, 0.75, up.y);
	vec3 m = normalize(up + vec3(b.x * 1.5 + a.x * 0.8 + c1.x * 0.28, 0.0, b.y * 1.5 + a.y * 0.8 + c1.y * 0.28) * mix(0.35, 0.95, steep));
	NORMAL = normalize((VIEW_MATRIX * vec4(m, 0.0)).xyz);
	float rock = smoothstep(0.74, 0.62, m.y + c1.y * 0.12);
	float wood = smoothstep(0.35, 0.55, woody + a.x * 0.5 + c1.x * 0.25);
	vec3 c = mix(vec3(0.80, 0.82, 0.86), vec3(0.27, 0.245, 0.25), rock);
	ALBEDO = mix(c, vec3(0.13, 0.22, 0.23), wood * 0.85);
	// they are only the backdrop: paler than the mountain underfoot
	ALBEDO *= 0.80;
	EMISSION = vec3(0.66, 0.76, 0.92) * 0.14;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
	float d = clamp((dot(NORMAL, LIGHT) + 0.12) / 1.12, 0.0, 1.0);
	DIFFUSE_LIGHT += d * (1.25 - 0.45 * d) * sunny * LIGHT_COLOR / PI;
}
"""


## The mountains all round, 12 km of them in 32 m steps: only to look at.
func _far_country(m: Mountain) -> void:
	var f: Dictionary = m.info.far
	var n := int(f.n)
	var sh := Shader.new()
	sh.code = FAR_SHADER.replace("INNER_X0", "%.1f" % m.origin.x).replace("INNER_Z0", "%.1f" % m.origin.y) \
		.replace("INNER_X1", "%.1f" % (m.origin.x + m.size.x * m.cell)).replace("INNER_Z1", "%.1f" % (m.origin.y + m.size.y * m.cell))
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("map", ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(Mountain.DIR + "far.bin"))))
	mat.set_shader_parameter("grain", Snow._grain())
	mat.set_shader_parameter("x0", float(f.x0))
	mat.set_shader_parameter("cell", float(f.cell))
	mat.set_shader_parameter("n", float(n))
	const PARTS := 8
	var side: float = (n - 1) * f.cell / PARTS
	var tile := PlaneMesh.new()
	tile.size = Vector2(n / PARTS, n / PARTS) * f.cell
	tile.subdivide_width = n / PARTS - 1
	tile.subdivide_depth = n / PARTS - 1
	side = tile.size.x
	var inner := Rect2(m.origin, m.size * m.cell).grow(-64.0)
	for i in PARTS:
		for j in PARTS:
			if inner.encloses(Rect2(f.x0 + i * side, f.z0 + j * side, side, side)):
				continue                     # under the mountain itself
			var mi := MeshInstance3D.new()
			mi.mesh = tile
			mi.material_override = mat
			mi.position = Vector3(f.x0 + (i + 0.5) * side, 0, f.z0 + (j + 0.5) * side)
			mi.custom_aabb = AABB(Vector3(-side * 0.5, -1100, -side * 0.5), Vector3(side, 3000, side))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_far.add_child(mi)
	add_child(_far)


## For the map: the mountain alone, in clear air, or back among the others.
func model(on: bool) -> void:
	_far.visible = not on
	_sky.set_shader_parameter("table", on)
	air.fog_density = 0.0 if on else FOG


const NET_SHADER := """
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform vec3 color : source_color;
varying float dist;
void vertex() { dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	// a net close up, a tint further off; a solid band along its top
	vec2 q = abs(fract(UV * vec2(5.0, 5.0)) - 0.5);
	float mesh = smoothstep(0.38, 0.44, max(q.x, q.y));
	float a = mix(mesh, 0.42, smoothstep(6.0, 22.0, dist)) * 0.8;
	ALPHA = max(a, step(0.86, UV.y) * 0.95) * smoothstep(1.5, 4.0, dist);
	ALBEDO = color;
}
"""
const LEFT := Color("d8372f")
const RIGHT := Color("2257c5")


## Nets along both sides of the lane, red on the left and blue on the right, on short poles.
func _nets() -> void:
	var sh := Shader.new()
	sh.code = NET_SHADER
	var poles := []
	for side: float in [-1.0, 1.0]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("color", LEFT if side < 0.0 else RIGHT)
		var s := 4.0
		while s < course.finish + 30.0:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in 31:
				var q := s + i * 2.0
				var p := _beside(q, side * course.net(q, side))
				st.set_uv(Vector2(q / 1.2, 0))
				st.add_vertex(p - Vector3(0, 0.15, 0))
				st.set_uv(Vector2(q / 1.2, 1))
				st.add_vertex(p + Vector3(0, 1.15, 0))
				if i % 3 == 0 and i < 30:
					poles.append(p)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			s += 60.0
	var stick := CylinderMesh.new()
	stick.top_radius = 0.03
	stick.bottom_radius = 0.035
	stick.height = 1.7
	stick.radial_segments = 6
	stick.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stick
	mm.instance_count = poles.size()
	for i in poles.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, poles[i] + Vector3(0, 0.55, 0)))
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("e9edf2")
	var pi := MultiMeshInstance3D.new()
	pi.multimesh = mm
	pi.material_override = pm
	add_child(pi)


func _beside(s: float, u: float) -> Vector3:
	var c := course.centre(s)
	var h := course.at(course.ch, s)
	var x := c.x + cos(h) * u
	var z := c.z + sin(h) * u
	return Vector3(x, course.height(x, z), z)


## A flag panel on the inside of every bend: it shows where the next turn is. No rule attached.
func _panels() -> void:
	var s := 0.0
	for piece in Course.PIECES:
		if piece[1] != 0.0:
			var side := signf(piece[1])
			var mid: float = s + piece[0] * 0.5
			var color := LEFT if side < 0.0 else RIGHT
			for d: float in [-3.0, 0.0, 3.0]:
				var p := _beside(mid + d, side * (course.at(course.cw, mid) + 0.9))
				var root := Node3D.new()
				root.position = p
				root.rotation.y = -course.at(course.ch, mid + d)
				add_child(root)
				_block(root, Vector3(1.3, 0.75, 0.03), Vector3(0, 1.15, 0), color)
				for x: float in [-0.65, 0.65]:
					_block(root, Vector3(0.05, 1.9, 0.05), Vector3(x, 0.6, 0), Color("e9edf2"))
		s += piece[0]


func _block(root: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var b := BoxMesh.new()
	b.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true                 # the sun is behind most of them
	m.emission = color
	m.emission_energy_multiplier = 0.4
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	root.add_child(mi)


## Thin flexible poles along the lane's edges, on the straights and inside the bends: what is close
## and still is what shows how fast you go.
func _markers() -> void:
	for side: float in [-1.0, 1.0]:
		var at := []
		var s := 22.0
		while s < course.finish:
			if course.bank(s) < 0.15 or side != course.outside(s):
				at.append(_beside(s, side * (course.at(course.cw, s) + 0.35)))
			s += 7.0
		var stick := CylinderMesh.new()
		stick.top_radius = 0.035
		stick.bottom_radius = 0.035
		stick.height = 1.1
		stick.radial_segments = 6
		stick.rings = 1
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = stick
		mm.instance_count = at.size()
		for i in at.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i] + Vector3(0, 0.45, 0)))
		var m := StandardMaterial3D.new()
		m.albedo_color = LEFT if side < 0.0 else RIGHT
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		add_child(mi)


## The start gate: four padded stalls, one per rider (`Race.STALLS`).
func _gate() -> void:
	var s := Course.DROP_IN + 0.6
	var root := Node3D.new()
	root.position = _beside(s, 0.0)
	add_child(root)
	for u: float in [-4.4, -2.2, 0.0, 2.2, 4.4]:
		_block(root, Vector3(0.35, 1.2, 1.9), Vector3(u, 0.5, 0.2), LEFT if u < 0.0 else RIGHT)
		_block(root, Vector3(0.39, 0.16, 1.94), Vector3(u, 1.14, 0.2), Color.WHITE)


	_bar = Node3D.new()
	_bar.position = Vector3(0, -0.46, -1.15)       # on the ramp's snow, lower than the stalls
	root.add_child(_bar)
	for u: float in [-3.3, -1.1, 1.1, 3.3]:
		_block(_bar, Vector3(1.8, 0.62, 0.07), Vector3(u, 0.36, 0), Color("f7d23e"))


## The flap falls forward, and the race is on.
func drop_gate() -> void:
	_drop = create_tween()
	_drop.tween_property(_bar, "rotation:x", -PI * 0.5 - 0.40, 0.12).set_ease(Tween.EASE_IN)


func shut_gate() -> void:
	if _drop:
		_drop.kill()
	_bar.rotation.x = 0.0


func _arch(s: float, text: String, color: Color, half: float) -> void:
	var c := course.centre(s)
	var h := course.at(course.ch, s)
	var root := Node3D.new()
	root.position = Vector3(c.x, course.height(c.x, c.z), c.z)
	root.rotation.y = -h
	add_child(root)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED     # the sun is behind it
	var tall := 6.2
	for side: float in [-1.0, 1.0]:
		var x: float = side * half
		var foot := course.height(c.x + cos(h) * x, c.z + sin(h) * x) - root.position.y
		var post := MeshInstance3D.new()
		var b := CylinderMesh.new()
		b.top_radius = 0.22
		b.bottom_radius = b.top_radius
		b.height = tall - foot + 1.0
		post.mesh = b
		post.material_override = m
		post.position = Vector3(x, foot - 1.0 + b.height * 0.5, 0)
		root.add_child(post)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(half * 2.0 + 0.4, 1.7, 0.3)
	bar.mesh = bm
	bar.material_override = m
	bar.position.y = tall
	root.add_child(bar)
	var l := Label3D.new()
	l.text = text
	l.font = UI.font(800)
	l.font_size = 200
	l.pixel_size = 0.0068
	l.outline_size = 0
	l.modulate = Color.WHITE
	l.position = Vector3(0, tall, 0.17)
	root.add_child(l)
