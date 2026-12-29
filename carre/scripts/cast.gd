class_name Cast
extends Node3D
## Shadows of what moves, without the sun casting any (with its shadows on, a phone draws all the snow twice): a flat picture
## of the thing as the sun sees it goes along with it, laid on the snow where the sun's ray through it comes down.
## `Resort` has one for the chairs (Guillaume, 2026-12-28: "it's a bit weird without it"); this node is the one for the
## other riders ("Les skiers n'ont plus d'ombre non plus", 2026-12-29). Each has a mesh of its own: a MultiMesh given new
## places every frame keeps its first ones on Guillaume's phone, and theirs began with no shadow at all.

const LAID := """
shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float along;
uniform float gap = 1.0;
uniform float hang;               // m from the picture's middle up to where it hangs from, or down to its feet
uniform highp sampler2D hmap : filter_nearest, repeat_disable;
uniform sampler2D sun_map : filter_linear, repeat_disable;
uniform highp vec2 m_origin;
uniform vec2 m_size;
uniform float m_low;
uniform vec3 to_sun;
uniform sampler2D cut_out : filter_linear, repeat_disable;
uniform vec3 flat_x;             // the cut-out's own plane: sideways, and up, both square to the sun
uniform vec3 flat_y;
uniform vec3 sun_light;
uniform vec3 shade_light;
varying float much;
LIGHT_SUMS
highp float mh(ivec2 i) {
	vec3 b = texelFetch(hmap, clamp(i, ivec2(0), ivec2(m_size) - 1), 0).rgb * 255.0;
	return dot(floor(b + 0.5), vec3(0.00390625, 1.0, 256.0));
}
highp float snow(highp vec2 p) {                 // as in Snow: a quadratic spline over its 2 m cells
	highp vec2 f = clamp((p - m_origin) * 0.5, vec2(1.0), m_size - 2.51);
	ivec2 i = ivec2(f + 0.5);
	f -= vec2(i);
	highp vec2 a = 0.5 * (0.5 - f) * (0.5 - f);
	highp vec2 c = 0.5 * (0.5 + f) * (0.5 + f);
	highp vec2 b = 1.0 - a - c;
	highp float y0 = mh(i + ivec2(-1, -1)) * a.x + mh(i + ivec2(0, -1)) * b.x + mh(i + ivec2(1, -1)) * c.x;
	highp float y1 = mh(i + ivec2(-1, 0)) * a.x + mh(i) * b.x + mh(i + ivec2(1, 0)) * c.x;
	highp float y2 = mh(i + ivec2(-1, 1)) * a.x + mh(i + ivec2(0, 1)) * b.x + mh(i + ivec2(1, 1)) * c.x;
	return m_low + y0 * a.y + y1 * b.y + y2 * c.y;
}
void vertex() {
#ifdef CHAIR
	float k = along / gap;
	highp vec3 at = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * k + vec3(0.0, INSTANCE_CUSTOM.w * (1.0 - abs(2.0 * k - 1.0)), 0.0);
	float there = 1.0;
	float middle = 2.2;
#else
	// somebody standing or riding: which picture of them, and how dark
	highp vec3 at = MODEL_MATRIX[3].xyz;
	float turned = floor(MODEL_MATRIX[0].x - 0.5);        // both sent as the node's size, see `put`
	UV = (UV + vec2(mod(turned, 4.0), floor(turned / 4.0))) / 4.0;
	float there = MODEL_MATRIX[1].y - 1.0;
	float middle = -1.0;
#endif
	float off = distance(at, CAMERA_POSITION_WORLD);
	much = 0.0;
	highp vec3 w = vec3(0.0, -9000.0, 0.0);
	if (off < 150.0 && there > 0.0) {
		// down the sun's ray, first in long steps, then between the last two
		highp vec3 p = at - vec3(0.0, middle, 0.0);
		float far = 0.0;
		float step_ = 3.0;
		float over = p.y - snow(p.xz);
		for (int i = 0; i < 16; i++) {
			highp vec3 q = p - to_sun * (far + step_);
			float now = q.y - m_low - mh(ivec2((q.xz - m_origin) * 0.5 + 0.5));
			if (now <= 0.0) {
				far += step_ * clamp(over / max(over - now, 0.01), 0.0, 1.0);
				break;
			}
			over = now;
			far += step_;
		}
		highp vec3 mid = p - to_sun * far;
		mid.y = snow(mid.xz);
		vec3 n = normalize(vec3(mid.y - snow(mid.xz + vec2(1.0, 0.0)), 1.0, mid.y - snow(mid.xz + vec2(0.0, 1.0))));
		highp vec3 v = at + flat_x * VERTEX.x + flat_y * (VERTEX.z - hang);
		w = v - to_sun * (dot(v - mid, n) / max(dot(to_sun, n), 0.12));
		w.y = snow(w.xz) + 0.07;
		w += normalize(CAMERA_POSITION_WORLD - w) * 0.25;       // clear of the snow's fine shape
		vec2 uv = ((mid.xz - m_origin) * 0.5 + 0.5) / m_size;
		much = there * textureLod(sun_map, uv, 0.0).r * smoothstep(150.0, 110.0, off) * smoothstep(0.12, 0.3, dot(to_sun, n)) * step(far, 47.0);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	// what is left of the light on snow without the sun
	vec3 low = to_screen(shade_light * 0.62);
	vec3 rest = low / min(low + to_screen(sun_light * 0.42), vec3(1.0));
	ALBEDO = mix(vec3(1.0), rest, much * 0.9 * texture(cut_out, UV).r);
}
"""

const WIDE := 2.8                     # m a rider's picture is wide
const FEET := 0.3                     # how far up it they stand
const WAYS := 16                      # pictures of them, turned a little more each time

static var _shaders := {}


static func paint(cut: String, hang: float) -> ShaderMaterial:
	if not _shaders.has(cut):
		var sh := Shader.new()
		sh.code = "#define %s\n%s" % [cut, LAID.replace("LIGHT_SUMS", Scenery.SUMS)]
		_shaders[cut] = sh
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[cut]
	mat.set_shader_parameter("hang", hang)
	var s := Scenery.SUN.normalized()
	var x := Vector3.UP.cross(s).normalized()
	mat.set_shader_parameter("flat_x", x)
	mat.set_shader_parameter("flat_y", s.cross(x))
	return mat


## Things as the sun sees them, `all` of [mesh, way it looks], `wide` m each, their (0, 0, 0) that far `up` the picture:
## how dark, edges softened. One, or sixteen in rows of four.
static func picture(all: Array, wide: float, up: float) -> ImageTexture:
	const N := 128
	var s := Scenery.SUN.normalized()
	var x := Vector3.UP.cross(s).normalized()
	var y := s.cross(x)
	var row := 1 if all.size() == 1 else 4
	var out := Image.create_empty(N / 2 * row, N / 2 * row, false, Image.FORMAT_R8)
	for k in all.size():
		var way: Vector3 = all[k][1]
		var turn := Basis(Vector3.UP.cross(way), Vector3.UP, way)
		var im := Image.create_empty(N, N, false, Image.FORMAT_R8)
		var f: PackedVector3Array = all[k][0].get_faces()
		var p := PackedVector2Array()
		for v in f:
			v = turn * v
			p.append((Vector2(v.dot(x), v.dot(y)) / wide + Vector2(0.5, up)) * N)
		for i in range(0, p.size(), 3):
			Shades.fill(im, p[i], p[i + 1], p[i + 2], Color.WHITE)
		im.resize(N / 2, N / 2, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i(0, 0, N / 2, N / 2), Vector2i(k % row, k / row) * N / 2)
	return ImageTexture.create_from_image(out)


var paint_: ShaderMaterial
var _each: Array[MeshInstance3D] = []


func setup(many: int) -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * WIDE
	sheet.subdivide_width = 1
	sheet.subdivide_depth = 2
	var someone := Crowd.person(1, true)
	var all := []
	for k in WAYS:
		all.append([someone, Vector3.BACK.rotated(Vector3.UP, TAU * k / WAYS)])
	paint_ = paint("RIDER", WIDE * (FEET - 0.5))
	paint_.set_shader_parameter("cut_out", picture(all, WIDE, FEET))
	for i in many:
		var mi := MeshInstance3D.new()
		mi.mesh = sheet
		mi.material_override = paint_
		mi.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))      # as far as a shadow falls
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_each.append(mi)


## Rider `i` stands at `at`, turned by `yaw` from +z; `much` 0 for none.
func put(i: int, at: Vector3, yaw: float, much := 1.0) -> void:
	var mi := _each[i]
	mi.visible = much > 0.0
	if mi.visible:
		mi.transform = Transform3D(Basis.from_scale(Vector3(1.0 + posmod(roundi(yaw / TAU * WAYS), WAYS), 1.0 + much, 1.0)), at)
