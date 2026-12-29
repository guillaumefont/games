class_name Scenery
extends Node3D
## The light, the sky and the mountains all round.

const SKY := """
shader_type sky;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 low = vec3(0.80, 0.85, 0.92);
uniform vec3 high = vec3(0.24, 0.42, 0.70);
uniform vec3 glow = vec3(1.0, 0.86, 0.62);
uniform bool table = false;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float wave(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	vec3 c = mix(low * 1.04, high, pow(clamp(up * 4.5, 0.0, 1.0), 0.8));
	float s = max(dot(d, sun_dir), 0.0);
	c += glow * (pow(s, 9.0) * 0.26 + pow(s, 900.0) * 3.0);
	// thin high cloud, and haze low down where the far country ends
	vec2 p = d.xz / max(up + 0.12, 0.05);
	float cl = wave(p.x * 0.9 + 3.0 + wave(p.y * 1.7) * 1.6) * 0.6 + wave(p.y * 2.6 - p.x * 1.1) * 0.4;
	c = mix(c, mix(low, vec3(1.0), 0.6), smoothstep(0.52, 0.95, cl) * 0.38 * smoothstep(0.02, 0.3, up));
	c = mix(low, c, smoothstep(-0.03, 0.07, up));
	if (table) {          // behind the map's model: plain paper, lighter where the light falls
		c = mix(vec3(0.70, 0.78, 0.88), vec3(0.87, 0.91, 0.96), smoothstep(0.0, 1.0, SCREEN_UV.y));
	}
	COLOR = c;
}
"""
const FOG := 0.00066
## The day, from first light to dusk: the sun's colour and strength, the shade's, the haze the valley sinks into
## and the top of the sky. Where the sun stands never changes (the long shadows are baked), only what it is like.
const DAY := [
	{"sun": Color(1.0, 0.85, 0.60), "power": 0.74, "shade": Color(0.62, 0.73, 1.0), "fill": 0.74, "haze": Color(0.82, 0.79, 0.85), "high": Color(0.46, 0.55, 0.78)},
	{"sun": Color(1.0, 0.88, 0.64), "power": 0.70, "shade": Color(0.67, 0.75, 1.0), "fill": 0.74, "haze": Color(0.78, 0.84, 0.93), "high": Color(0.30, 0.49, 0.77)},
	{"sun": Color(1.0, 0.92, 0.72), "power": 0.70, "shade": Color(0.69, 0.77, 1.0), "fill": 0.74, "haze": Color(0.73, 0.85, 0.97), "high": Color(0.24, 0.46, 0.77)},
	{"sun": Color(1.0, 0.80, 0.52), "power": 0.75, "shade": Color(0.67, 0.74, 1.0), "fill": 0.70, "haze": Color(0.93, 0.83, 0.77), "high": Color(0.58, 0.62, 0.82)},
	{"sun": Color(1.0, 0.82, 0.58), "power": 0.73, "shade": Color(0.59, 0.70, 1.0), "fill": 0.70, "haze": Color(0.78, 0.73, 0.83), "high": Color(0.36, 0.42, 0.68)},
]
## For the shaders of snow and trees, which work out their own light. The sky's light and the sun's are added as the screen
## shows them, not as light: that is how the phones' renderer added the sun while it still cast shadows in a pass
## of its own, and every colour on the mountain was chosen like that.
const SUMS := """
vec3 to_screen(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}
vec3 to_light(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}
vec3 both(vec3 low, vec3 high) {
	vec3 s = to_screen(low) + to_screen(high);
	// like film: the brightest tones close up instead of running into plain white. Each colour by itself, so that
	// snow in full sun goes to white, not to sand
	return min(s, 0.80 + 0.18 * (1.0 - exp(-max(s - 0.80, vec3(0.0)) / 0.18)));
}
"""
const OTHERS := 2.6                    # the sun is this much stronger on what the engine lights itself, to match

const SUN := Vector3(-0.70, 0.53, -0.50)      # towards the sun: low, ahead on the left going down to the south; bake.py has the same

var air: Environment
var _mist := 0.0
var _plain := false                           # the map: no air at all
var hour := -1.0                              # 0 first light .. 1 dusk
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _hills: ShaderMaterial
var _far := Node3D.new()
var power := 1.0


func setup(m: Mountain) -> void:
	_light()
	_far_country(m)
	day(0.2)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	_sun = sun
	sun.look_at_from_position(SUN, Vector3.ZERO)
	sun.shadow_enabled = false            # or a phone draws the whole mountain once more: see figure.gd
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
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled = true
	e.fog_density = FOG
	e.fog_sky_affect = 0.0
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = e
	air = e
	add_child(we)


## What the light is like at `h`: 0 first light, a half midday, 1 dusk.
func day(h: float) -> void:
	if absf(h - hour) < 0.0004:
		return
	hour = h
	var k := clampf(h, 0.0, 1.0) * (DAY.size() - 1)
	var a: Dictionary = DAY[mini(int(k), DAY.size() - 2)]
	var b: Dictionary = DAY[mini(int(k), DAY.size() - 2) + 1]
	var t := smoothstep(0.0, 1.0, k - mini(int(k), DAY.size() - 2))
	var haze: Color = a.haze.lerp(b.haze, t)
	_sun.light_color = a.sun.lerp(b.sun, t)
	power = lerpf(a.power, b.power, t)
	_sun.light_energy = power * OTHERS
	air.ambient_light_color = a.shade.lerp(b.shade, t)
	air.ambient_light_energy = lerpf(a.fill, b.fill, t)
	air.fog_light_color = haze
	_sky.set_shader_parameter("low", Vector3(haze.r, haze.g, haze.b))
	var high: Color = a.high.lerp(b.high, t)
	_sky.set_shader_parameter("high", Vector3(high.r, high.g, high.b))
	_sky.set_shader_parameter("glow", Vector3(_sun.light_color.r, _sun.light_color.g, _sun.light_color.b))
	_hills.set_shader_parameter("haze", Vector3(haze.r, haze.g, haze.b))
	var c := sunlight()
	_hills.set_shader_parameter("sun", Vector3(c.r, c.g, c.b))
	c = air.ambient_light_color * air.ambient_light_energy
	_hills.set_shader_parameter("sky", Vector3(c.r, c.g, c.b))


## The sun's colour and strength together.
func sunlight() -> Color:
	return _sun.light_color * power


## Tells a shader that works out its own light what the hour and the air are like.
func shine(m: ShaderMaterial) -> void:
	var put := func(k: String, c: Color, much: float) -> void:
		m.set_shader_parameter(k, Vector3(c.r, c.g, c.b) * much)
	put.call("sun_light", _sun.light_color.srgb_to_linear(), power)
	put.call("shade_light", air.ambient_light_color.srgb_to_linear(), air.ambient_light_energy)
	put.call("sun_thrown", _sun.light_color, power)
	var c := air.fog_light_color.srgb_to_linear()
	m.set_shader_parameter("mist", Vector4(c.r, c.g, c.b, air.fog_density))
	m.set_shader_parameter("to_sun", SUN.normalized())


## How thick the air is here: 0 clear, 1 a wood full of mist.
func mist(k: float) -> void:
	_mist = k
	air.fog_density = 0.0 if _plain else FOG * (1.0 + 6.5 * k)


## What thrown snow and other things that make their own light are tinted with, so they belong to the hour.
func tint(sunny: float) -> Color:
	return (air.ambient_light_color * 0.94).lerp(Color(1.08, 1.08, 1.08).lerp(_sun.light_color, 0.16), sunny)


const FAR_SHADER := """
shader_type spatial;
render_mode cull_back, unshaded, shadows_disabled, fog_disabled;
uniform sampler2D map : filter_nearest, repeat_disable;
uniform sampler2D light : filter_linear_mipmap, repeat_disable;      // sun, sky, rock, forest: baked, one look a pixel
uniform float x0;
uniform float cell;
uniform float n;
uniform vec3 haze;
uniform vec3 sun;
uniform vec3 sky;
varying highp vec3 at;
varying vec2 uv;
varying float lost;
highp float h(ivec2 i) {
	vec4 b = floor(texelFetch(map, clamp(i, ivec2(0), ivec2(int(n) - 1)), 0) * 255.0 + 0.5);
	return (b.r + b.g * 256.0) / 16.0 - 1000.0;
}
void vertex() {
	highp vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 i = ivec2((w.xz - x0) / cell + 0.5);
	// along the edge of a part every other point lies on the line between its neighbours, for the part beyond it may be coarser
	ivec2 odd = ivec2(i.x % 2, i.y % 2) * ivec2(i.y % PART == 0 ? 1 : 0, i.x % PART == 0 ? 1 : 0);
	float y = 0.5 * (h(i - odd) + h(i + odd));
	// under the mountain itself it stays out of sight
	vec2 in_ = vec2(min(w.x - INNER_X0, INNER_X1 - w.x), min(w.z - INNER_Z0, INNER_Z1 - w.z));
	y -= 90.0 * smoothstep(0.0, 64.0, min(in_.x, in_.y)) + 3.0 * step(-40.0, min(in_.x, in_.y));
	at = vec3(w.x, y, w.z);
	uv = ((w.xz - x0) / cell + 0.5) / n;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	// they are only the backdrop: paler than the mountain underfoot
	lost = mix(0.46, 0.66, smoothstep(900.0, 7000.0, length(at - CAMERA_POSITION_WORLD)));
	lost = mix(lost, 0.92, smoothstep(100.0, -620.0, y) * 0.5);      // thickest down in the valley
}
void fragment() {
	vec4 l = texture(light, uv);
	vec3 c = mix(vec3(0.72, 0.745, 0.80), vec3(0.27, 0.245, 0.25), 0.86 * smoothstep(0.25, 0.75, l.b));
	c = mix(c, vec3(0.13, 0.22, 0.23), smoothstep(0.30, 0.62, l.a) * 0.76);
	c *= (sun * l.r + sky * l.g) * 1.25;
	ALBEDO = mix(c, haze * vec3(0.93, 0.95, 0.98), lost);
}
"""


## The mountains all round, 12 km of them: only to look at. In 32 m steps where they meet the mountain and in 64 m
## ones beyond, their light baked with the rest, so they cost next to nothing (Guillaume, 2026-12-28).
func _far_country(m: Mountain) -> void:
	var f: Dictionary = m.info.far
	var n := int(f.n)
	const PARTS := 8
	var sh := Shader.new()
	sh.code = FAR_SHADER.replace("PART", str(n / PARTS)).replace("INNER_X0", "%.1f" % m.origin.x).replace("INNER_Z0", "%.1f" % m.origin.y) \
		.replace("INNER_X1", "%.1f" % (m.origin.x + m.size.x * m.cell)).replace("INNER_Z1", "%.1f" % (m.origin.y + m.size.y * m.cell))
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_hills = mat
	mat.set_shader_parameter("map", ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, FileAccess.get_file_as_bytes(Mountain.DIR + "far.bin"))))
	var lit := Mountain._picture("far_light", Image.FORMAT_RGBA8)
	lit.generate_mipmaps()
	mat.set_shader_parameter("light", ImageTexture.create_from_image(lit))
	mat.set_shader_parameter("x0", float(f.x0))
	mat.set_shader_parameter("cell", float(f.cell))
	mat.set_shader_parameter("n", float(n))
	var side: float = (n - 1) * f.cell / PARTS
	side = n / PARTS * float(f.cell)
	var tiles: Array[PlaneMesh] = []
	for step in [1, 2]:
		var tile := PlaneMesh.new()
		tile.size = Vector2(side, side)
		tile.subdivide_width = n / PARTS / step - 1
		tile.subdivide_depth = n / PARTS / step - 1
		tiles.append(tile)
	var inner := Rect2(m.origin, m.size * m.cell).grow(-64.0)
	for i in PARTS:
		for j in PARTS:
			if inner.encloses(Rect2(f.x0 + i * side, f.z0 + j * side, side, side)):
				continue                     # under the mountain itself
			var by := inner.grow(80.0).intersects(Rect2(f.x0 + i * side, f.z0 + j * side, side, side))
			var mi := MeshInstance3D.new()
			mi.mesh = tiles[0 if by else 1]
			mi.material_override = mat
			mi.position = Vector3(f.x0 + (i + 0.5) * side, 0, f.z0 + (j + 0.5) * side)
			mi.custom_aabb = AABB(Vector3(-side * 0.5, -1100, -side * 0.5), Vector3(side, 3000, side))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_far.add_child(mi)
	add_child(_far)


## For the map: the mountain alone, in clear air, or back among the others.
func model(on: bool) -> void:
	_plain = on
	_far.visible = not on
	_sky.set_shader_parameter("table", on)
	mist(_mist)
