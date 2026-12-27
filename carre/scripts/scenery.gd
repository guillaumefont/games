class_name Scenery
extends Node3D
## The light, the sky and the mountains all round.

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

var air: Environment
var _sky: ShaderMaterial
var _far := Node3D.new()


func setup(m: Mountain) -> void:
	_light()
	_far_country(m)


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
