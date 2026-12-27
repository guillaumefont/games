class_name Flakes
extends MultiMeshInstance3D
## Snow in the air: a box of flakes that goes with the camera, each wrapped round to the other side as it drifts
## out. They are placed once and the shader moves them, so they cost nothing but their few dots. Thin most of the
## day, and now and then a shower.

const COUNT := 420
const BOX := Vector3(34, 22, 34)
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform highp vec3 eye;
uniform highp vec3 blown;           // how far the wind has carried them
uniform vec3 box;
uniform float much;
uniform vec3 tint;
varying float fade;
void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	highp vec3 p = MODEL_MATRIX[3].xyz * box + blown * (0.8 + 0.4 * seed);
	p += vec3(sin(blown.y * 0.9 + seed * 40.0), 0.0, cos(blown.y * 0.7 + seed * 31.0)) * 0.35;
	p = eye + (fract((p - eye) / box + 0.5) - 0.5) * box;
	vec4 v = VIEW_MATRIX * vec4(p, 1.0);
	float size = 0.022 + 0.022 * INSTANCE_CUSTOM.y;
	fade = step(INSTANCE_CUSTOM.z, much) * smoothstep(1.5, 5.0, -v.z) * smoothstep(17.0, 10.0, length(p - eye)) * 0.8;
	v.xy += VERTEX.xy * size * step(0.01, fade);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	ALBEDO = tint;
	ALPHA = fade * smoothstep(0.5, 0.15, length(UV - 0.5));
}
"""

var _mat := ShaderMaterial.new()
var _blown := Vector3.ZERO


func _ready() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("box", BOX)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), float(i) / COUNT, 0))
		multimesh.set_instance_color(i, Color.WHITE)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))


## `t` s since the start: how hard it snows, 0 .. 1.
static func shower(t: float) -> float:
	return 0.16 + 0.84 * smoothstep(0.55, 0.95, sin(t * 0.019 + 4.6) * 0.7 + 0.3 * sin(t * 0.0071))


func tick(dt: float, eye: Vector3, t: float, c: Color) -> void:
	_blown += Vector3(0.9 + 0.5 * sin(t * 0.21), -1.15, 0.5 + 0.4 * sin(t * 0.13)) * dt
	_mat.set_shader_parameter("eye", eye)
	_mat.set_shader_parameter("blown", _blown)
	_mat.set_shader_parameter("much", shower(t))
	_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
