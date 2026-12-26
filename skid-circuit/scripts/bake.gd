class_name Bake
extends RefCounted
## A circuit's baked light (Guillaume, 2026-12-24: "I want you to bake landscape lighting to make it beautiful").
## tools/light/bake.py traces the light round the real scenery once and for all; the game only reads pictures:
## light/<circuit>_sun.webp   how much sun reaches the ground: soft shadows, softer the higher what casts them,
##                            and the lie of the land beside the road
## light/<circuit>_sky.webp   the light from the sky and off everything round it, as a share of open sky's
##                            (coloured: green under the leaves, warm beside sunlit earth), brightness SKY_TOP = 1
## light/<theme>_kinds.png    how open each corner of the scenery's shapes is (Scenery._shapes)
## A circuit with no pictures (one being drawn) falls back to the plain sun.

const DIR := "res://light/"
const EDGE := 50.0  # m round the centreline's bounds that the pictures cover
const SKY_TOP := 1.6
const SUNLIGHT := Vector3(1.16, 1.02, 0.8)  # the sun's colour: warm, against the shade's cool one

var id := ""
var rect := Rect2()
var sun_tex: Texture2D
var sky_tex: Texture2D

## The shaders' side of it, shared by the ground and what stands on it.
const LIGHT := """
uniform sampler2D sun_tex : filter_linear, repeat_disable;
uniform sampler2D sky_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 bake_rect;  // the map's corner and size
uniform vec3 shade = vec3(0.5);  // the share of a colour that open shade keeps (linear)
uniform vec3 night_light = vec3(0.2, 0.24, 0.4);  // what a colour keeps at night with no lamp near
uniform vec3 sunlight = vec3(1.0);  // the sun's colour
const float SKY_TOP = 1.6;
float baked_edge(vec2 uv) {
	vec2 e = smoothstep(vec2(0.0), vec2(0.03), uv) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - uv);
	return e.x * e.y;
}
float baked_sun(vec2 at) {
	vec2 uv = (at - bake_rect.xy) / bake_rect.zw;
	return mix(1.0, texture(sun_tex, uv).r * 1.25, baked_edge(uv));
}
vec3 baked_sky(vec2 at, float lod) {
	vec2 uv = (at - bake_rect.xy) / bake_rect.zw;
	vec3 s = textureLod(sky_tex, uv, lod).rgb;
	return mix(vec3(1.0), s * s * SKY_TOP, baked_edge(uv));
}
// all the light on flat ground: the shade's colour from the sky, and a warm sun
vec3 day_light(vec3 sky, float sun) {
	return shade * sky + (1.0 - shade) * sunlight * sun;
}
// Light is worked out linear. The phones' and the web's renderer (gl_compatibility) does its sums on colours as
// they are on the screen, so there each share of light is taken to the screen's scale first.
vec3 share(vec3 light) {
	return OUTPUT_IS_SRGB ? pow(max(light, vec3(0.0)), vec3(1.0 / 2.2)) : light;
}
"""

## Clouds passing over: one soft noise picture sliding across the map (World.theme "clouds": how much sun they take).
const CLOUD := """
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
uniform float clouds = 0.0;
uniform vec3 shade_tint = vec3(1.0);  // full shade against full sun (linear), for what has no baked light of its own
vec3 dimmed(float sun) {
	vec3 left = mix(shade_tint, vec3(1.0), sun);
	return OUTPUT_IS_SRGB ? pow(left, vec3(1.0 / 2.2)) : left;
}
float cloud_sun(vec2 at) {
	if (clouds <= 0.0) {
		return 1.0;
	}
	return 1.0 - clouds * smoothstep(0.5, 0.68, textureLod(cloud_tex, at / 260.0 - TIME * vec2(0.017, 0.011), 0.0).r);
}
"""

const LAND := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// What stands round the road: its own colours, lit by the sun as before and by the baked light round it.
""" + LIGHT + CLOUD + """
uniform vec3 ground_col : source_color;  // what the light coming up from below has touched
uniform float night_on = 0.0;
varying vec3 at;
varying float up;
varying float lit;
uniform vec2 sunward = vec2(0.0);  // on the map, toward the sun
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	// Clouds, and the trees' shade on what is low: the ground's, read a step toward the sun, clear of the thing's own
	// shadow. Only cars and people cast live shadows (View3D._share_sun). The corners are enough for both.
	lit = cloud_sun(at.xz) * mix(min(baked_sun(at.xz + sunward * 1.2), 1.0), 1.0, smoothstep(2.0, 4.5, at.y));
}
void fragment() {
	vec3 c = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float open = COLOR.a;
	// the ground's light round its foot, open sky at the top of the trees
	vec3 sky = mix(baked_sky(at.xz, 2.0), vec3(1.0), clamp(at.y / 7.0, 0.0, 1.0));
	vec3 low = ground_col * 1.3 + 0.12;
	vec3 amb = sky * mix(low, vec3(1.12), 0.5 + 0.5 * up);
	// deep in the leaves light has been through more of them: darker and richer
	vec3 deep = mix(c * c / max(dot(c, vec3(0.33)), 0.02), c, 0.55 + 0.45 * open);
	c = mix(deep, c, open);
	amb *= open;
	ALBEDO = night_on > 0.5 ? vec3(0.0) : c * sunlight * lit * mix(0.7, mix(1.35, 0.95, max(c.r, max(c.g, c.b))), open);  // snow would burn out
	EMISSION = c * (night_on > 0.5 ? night_light * share(amb) : share(amb * shade));
	AO = 0.0;  // the scene's own ambient light: the baked light stands in for it
	ROUGHNESS = 1.0;
}
"""

static var _land_shader: Shader


## The baked light of a circuit, or null.
static func of(def: Dictionary) -> Bake:
	var path: String = DIR + def.id
	if OS.get_cmdline_user_args().has("--unbaked") or not ResourceLoader.exists(path + "_sun.webp"):
		return null
	var b := Bake.new()
	b.id = def.id
	b.sun_tex = load(path + "_sun.webp")
	b.sky_tex = load(path + "_sky.webp")
	return b


## The part of the map the pictures cover.
static func area(bounds: Rect2) -> Rect2:
	return bounds.grow(EDGE)


func set_params(m: ShaderMaterial, w: World) -> void:
	var r := area(w.bounds)
	m.set_shader_parameter("sun_tex", sun_tex)
	m.set_shader_parameter("sky_tex", sky_tex)
	m.set_shader_parameter("bake_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	var s: Color = w.theme.shade
	var a := Night.AMBIENT
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		a = a.srgb_to_linear()
	m.set_shader_parameter("night_light", Vector3(a.r, a.g, a.b))
	m.set_shader_parameter("sunlight", w.theme.get("sunlight", SUNLIGHT))
	set_clouds(m, w)
	m.set_shader_parameter("shade", Vector3(s.r, s.g, s.b))


## What the warm sun makes of a colour on open flat ground, for the roads the bake doesn't cover (a bridge's).
func sun_tint(w: World) -> Vector3:
	var s: Color = w.theme.shade
	var sunny: Vector3 = w.theme.get("sunlight", SUNLIGHT)
	var out := Vector3(s.r, s.g, s.b) + (Vector3.ONE - Vector3(s.r, s.g, s.b)) * sunny
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		for k in 3:
			out[k] = pow(out[k], 1.0 / 2.2)
	return out


## CLOUD's side of it; by night there are none.
func set_clouds(m: ShaderMaterial, w: World) -> void:
	if w.night or not w.theme.has("clouds"):
		return
	m.set_shader_parameter("clouds", w.theme.clouds)
	m.set_shader_parameter("cloud_tex", View3D.noise_tex(256, 0.018))
	m.set_shader_parameter("shade_tint", shade_tint(w))


## What is left of a sunlit colour in full shade (linear).
func shade_tint(w: World) -> Vector3:
	var s: Color = w.theme.shade
	var dim := Vector3(s.r, s.g, s.b)
	var sunny: Vector3 = w.theme.get("sunlight", SUNLIGHT)
	return dim / (dim + (Vector3.ONE - dim) * sunny)


## A car stands in the light of the road under it, shade, clouds and all (shaders/car_body.gdshader). `b` is null
## on a circuit with no bake: plain sun and shade there.
static func set_car(m: ShaderMaterial, w: World, b: Bake) -> void:
	var s: Color = w.theme.get("shade", Color(0.5, 0.5, 0.5))
	m.set_shader_parameter("shade", Vector3(s.r, s.g, s.b))
	m.set_shader_parameter("sun_throw", w.theme.get("sun", View3D.SUN))
	var road := Color(w.theme.road).srgb_to_linear()
	var back := Vector3(road.r, road.g, road.b) * 1.5 + Vector3.ONE * 0.1
	m.set_shader_parameter("bounce", back)
	if b == null:
		return
	m.set_shader_parameter("sunlight", w.theme.get("sunlight", SUNLIGHT))
	b.set_clouds(m, w)
	var r := area(w.bounds)
	m.set_shader_parameter("sun_tex", b.sun_tex)
	m.set_shader_parameter("sky_tex", b.sky_tex)
	m.set_shader_parameter("bake_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.set_shader_parameter("baked", 1.0)


func land_material(w: World) -> ShaderMaterial:
	if _land_shader == null:
		_land_shader = Shader.new()
		_land_shader.code = LAND
	var m := ShaderMaterial.new()
	m.shader = _land_shader
	set_params(m, w)
	m.set_shader_parameter("ground_col", w.theme.grass)
	m.set_shader_parameter("sunward", -(w.theme.get("sun", View3D.SUN) as Vector2).normalized())
	if w.night:
		m.set_shader_parameter("night_on", 1.0)
	return m


## A kind's meshes with their baked openness in the vertices' alpha. The picture's first row says where each
## kind starts (see bake.py); one that no longer fits its shapes is left out.
static func shade_kind(theme: String, kind: String, meshes: Array) -> Array:
	var path := DIR + theme + "_kinds.png"
	if not ResourceLoader.exists(path):
		return meshes
	var data := (load(path) as Image).get_data()
	var n := 0
	for m: Mesh in meshes:
		n += m.surface_get_array_len(0)
	var at := _find_kind(data, kind, n)
	if at < 0:
		push_warning("Bake: no shading for %s %s: run tools/light/bake.py" % [theme, kind])
		return meshes
	var out := []
	for m: Mesh in meshes:
		var a := m.surface_get_arrays(0)
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for k in cols.size():
			cols[k].a = data[at + k] / 255.0
		at += cols.size()
		a[Mesh.ARRAY_COLOR] = cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.append(am)
	return out


## Blocks one after the other: the kind's name (12 bytes, zero padded), its length (4 bytes), its values.
static func _find_kind(data: PackedByteArray, kind: String, n: int) -> int:
	var at := 0
	while at + 16 <= data.size() and data[at] != 0:
		var size := data.decode_u32(at + 12)
		if data.slice(at, at + 12).get_string_from_ascii() == kind:
			return at + 16 if size == n else -1
		at += 16 + size
	return -1
