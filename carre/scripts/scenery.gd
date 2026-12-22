class_name Scenery
extends Node3D
## Everything that stands beside the track: snowy firs, marker wands, the start and the finish,
## and the light.

const SKY := """
shader_type sky;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float wave(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
float ridge(float a, float seed, float jag) {
	float x = a * 7.0 + seed;
	return wave(x) * 0.55 + wave(x * 2.3) * 0.27 + wave(x * 6.1) * 0.12 * jag + wave(x * 15.0) * 0.05 * jag;
}
void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	vec3 c = mix(vec3(0.80, 0.89, 0.97), vec3(0.22, 0.48, 0.83), pow(clamp(up * 1.5, 0.0, 1.0), 0.6));
	float s = max(dot(d, sun_dir), 0.0);
	c += vec3(1.0, 0.86, 0.62) * (pow(s, 9.0) * 0.22 + pow(s, 900.0) * 3.0);
	float a = atan(d.x, -d.z);
	// two far ranges, pale with distance
	float r2 = ridge(a, 40.0, 1.0) * 0.30 - 0.03;
	if (up < r2) {
		float k = clamp((r2 - up) * 6.0, 0.0, 1.0);
		vec3 snow = mix(vec3(0.93, 0.95, 0.99), vec3(0.60, 0.74, 0.92), step(0.5, wave(a * 60.0 + up * 45.0)) * 0.55);
		c = mix(snow, vec3(0.80, 0.89, 0.97), 0.35 + 0.65 * k);
	}
	float r1 = ridge(a, 11.0, 0.7) * 0.18 - 0.05;
	if (up < r1) {
		float k = clamp((r1 - up) * 8.0, 0.0, 1.0);
		vec3 wood = mix(vec3(0.56, 0.70, 0.84), vec3(0.72, 0.83, 0.94), step(0.55, wave(a * 90.0 - up * 70.0)));
		c = mix(wood, vec3(0.80, 0.89, 0.97), 0.25 + 0.75 * k);
	}
	COLOR = c;
}
"""
const HAZE := Color(0.80, 0.89, 0.97)
const SUN := Vector3(-0.72, 0.42, -0.30)      # towards the sun: low, ahead on the left
const BLOCK := 90.0

var course: Course


func setup(c: Course) -> void:
	course = c
	_light()
	_firs()
	_wands()
	_arch(Course.DROP_IN - 1.5, "", Color("26384f"), 4.5)
	_arch(c.finish, "FINISH", Color("e0523a"), 11.0)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(SUN, Vector3.ZERO)
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.light_energy = 0.77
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
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.50, 0.68, 1.0)
	e.ambient_light_energy = 0.4
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled = true
	e.fog_light_color = HAZE
	e.fog_density = 0.0034
	e.fog_sky_affect = 0.0
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)


## A fir about 1 m tall (scaled per tree): ragged skirts of branches, snow lying on them.
static func _fir() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color("1f4a45")
	var dark := Color("14332f")
	var snow := Color(0.90, 0.94, 1.0)
	var bark := Color("4a382e")
	for i in 5:
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		var p := [Vector3(cos(a) * 0.022, -0.05, sin(a) * 0.022), Vector3(cos(b) * 0.022, -0.05, sin(b) * 0.022)]
		for v: Vector3 in [p[0], Vector3(p[0].x, 0.25, p[0].z), p[1], p[1], Vector3(p[0].x, 0.25, p[0].z), Vector3(p[1].x, 0.25, p[1].z)]:
			st.set_color(bark)
			st.set_normal(Vector3(v.x, 0, v.z).normalized())
			st.add_vertex(v)
	const TIERS := 6
	const TIPS := 9
	for t in TIERS:
		var f := float(t) / TIERS
		var y0 := 0.10 + 0.74 * f
		var r := 0.21 * pow(1.0 - f, 0.8) + 0.02
		var top := y0 + 0.27 - 0.08 * f
		for i in TIPS:
			var off := t * 0.9
			var a := TAU * i / TIPS + off
			var mid := a + TAU * 0.5 / TIPS
			var b := a + TAU / TIPS
			var droop := 0.03 * (1.0 - f) + 0.008 * sin(i * 5.1 + t)
			var va := Vector3(cos(a) * r * 0.62, y0 + 0.035, sin(a) * r * 0.62)
			var vb := Vector3(cos(b) * r * 0.62, y0 + 0.035, sin(b) * r * 0.62)
			var tip := Vector3(cos(mid) * r, y0 - droop, sin(mid) * r)
			var peak := Vector3(0, top, 0)
			var half_a := peak.lerp(va, 0.62)
			var half_b := peak.lerp(vb, 0.62)
			var out := Vector3(cos(mid), 0.75, sin(mid)).normalized()
			for tri in [[peak, half_a, half_b, green, green], [half_a, va, tip, green, snow], [half_a, tip, half_b, green, snow], [half_b, tip, vb, green, snow]]:
				for k in 3:
					var v: Vector3 = tri[k]
					var tipness := smoothstep(0.35, 1.0, Vector2(v.x, v.z).length() / r)
					st.set_color((tri[3] as Color).lerp(tri[4], tipness * 0.95))
					st.set_normal((out + Vector3(v.x, 0, v.z).normalized() * 0.5).normalized())
					st.add_vertex(v)
			for v: Vector3 in [va, Vector3(0, y0 + 0.05, 0), tip, tip, Vector3(0, y0 + 0.05, 0), vb]:
				st.set_color(dark)
				st.set_normal(Vector3.DOWN)
				st.add_vertex(v)
	return st.commit()


func _firs() -> void:
	var mesh := _fir()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blocks := {}
	for t in course.trees:
		var k := floori(t.z / BLOCK)
		if not blocks.has(k):
			blocks[k] = []
		blocks[k].append(t)
	for k in blocks:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = blocks[k].size()
		var at := Vector3(0, 0, 0)
		for t: Vector4 in blocks[k]:
			at += Vector3(t.x, t.y, t.z) / blocks[k].size()
		for i in blocks[k].size():
			var t: Vector4 = blocks[k][i]
			var wide := t.w * (1.0 + 0.25 * sin(t.x * 3.1))
			var b := Basis(Vector3.UP, t.x * 7.0).scaled(Vector3(wide, t.w, wide))
			mm.set_instance_transform(i, Transform3D(b, Vector3(t.x, t.y, t.z) - at))
			mm.set_instance_color(i, Color.WHITE.darkened(0.12 + 0.12 * sin(t.z * 1.7)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.position = at
		mi.visibility_range_end = 520.0
		add_child(mi)


## Thin orange wands along both sides: they show where the track goes and how fast it passes.
func _wands() -> void:
	var stick := CylinderMesh.new()
	stick.top_radius = 0.02
	stick.bottom_radius = 0.025
	stick.height = 1.7
	stick.radial_segments = 6
	stick.rings = 1
	var flag := BoxMesh.new()
	flag.size = Vector3(0.34, 0.22, 0.02)
	var at := []
	var s := 14.0
	while s < course.finish + 40.0:
		var c := course.centre(s)
		var h := course.at(course.ch, s)
		for side: float in [-1.0, 1.0]:
			var u: float = side * (course.at(course.cw, s) + 1.2)
			var x := c.x + cos(h) * u
			var z := c.z + sin(h) * u
			at.append(Transform3D(Basis(Vector3.UP, -h), Vector3(x, course.height(x, z), z)))
		s += 14.0
	for part in [[stick, Color("d9782a"), 0.75], [flag, Color("ee5a24"), 1.45]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = at.size()
		for i in at.size():
			var o: Transform3D = at[i]
			mm.set_instance_transform(i, o.translated_local(Vector3(0.17 if part[0] == flag else 0.0, part[2], 0)))
		var m := StandardMaterial3D.new()
		m.albedo_color = part[1]
		m.emission_enabled = true
		m.emission = part[1]
		m.emission_energy_multiplier = 0.45
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		add_child(mi)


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
	var tall := 6.2 if text != "" else 1.2
	for side: float in [-1.0, 1.0]:
		var x: float = side * half
		var foot := course.height(c.x + cos(h) * x, c.z + sin(h) * x) - root.position.y
		var post := MeshInstance3D.new()
		var b := CylinderMesh.new()
		b.top_radius = 0.22 if text != "" else 0.09
		b.bottom_radius = b.top_radius
		b.height = tall - foot + 1.0
		post.mesh = b
		post.material_override = m
		post.position = Vector3(x, foot - 1.0 + b.height * 0.5, 0)
		root.add_child(post)
	if text == "":
		return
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
