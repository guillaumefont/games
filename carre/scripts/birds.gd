class_name Birds
extends MultiMeshInstance3D
## A few choughs wheeling over the slope ahead. The shader flies them: each on a circle of its own, flapping
## now and gliding then. When the rider has left them behind they are found further down.

const COUNT := 9
const LEFT := 190.0                   # m from the rider before they move on
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float t;
void vertex() {
	float a = INSTANCE_CUSTOM.x * 6.2832;
	float turn = t * (0.42 + 0.22 * INSTANCE_CUSTOM.y) + a;
	float r = 9.0 + 16.0 * INSTANCE_CUSTOM.y + 3.0 * sin(t * 0.31 + a * 3.0);
	vec3 mid = MODEL_MATRIX[3].xyz + vec3(sin(t * 0.09 + a) * 5.0, sin(t * 0.43 + a * 2.0) * 1.8 + 5.0 * INSTANCE_CUSTOM.z, cos(t * 0.07) * 6.0);
	vec3 out_ = vec3(cos(turn), 0.0, sin(turn));
	vec3 on = vec3(-out_.z, 0.0, out_.x);
	float glide = smoothstep(-0.2, 0.5, sin(t * 0.7 + a * 5.0));
	float beat = mix(sin(t * 15.0 + a * 7.0) * 0.75, 0.16, glide);
	float wing = abs(VERTEX.x);
	vec3 right = normalize(out_ + vec3(0.0, -0.45, 0.0));       // leaning into the circle
	vec3 up = cross(on, right) * -1.0;
	up *= sign(up.y);
	vec3 w = mid + out_ * r + right * VERTEX.x * cos(beat * wing) + up * wing * sin(beat) + on * VERTEX.z;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() { ALBEDO = vec3(0.07, 0.07, 0.10); }
"""

var _mat := ShaderMaterial.new()
var _at := Vector3.INF


func _ready() -> void:
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:              # a wing in two pieces, bent at the wrist
		for v: Vector3 in [Vector3(0, 0, 0.13), Vector3(s * 0.26, 0, 0.17), Vector3(0, 0, -0.10), Vector3(s * 0.26, 0, 0.17), Vector3(s * 0.26, 0, -0.06), Vector3(0, 0, -0.10),
				Vector3(s * 0.26, 0, 0.17), Vector3(s * 0.60, 0, -0.10), Vector3(s * 0.26, 0, -0.06)]:
			st.add_vertex(v)
	for v: Vector3 in [Vector3(-0.055, 0, 0.10), Vector3(0, 0, 0.30), Vector3(0.055, 0, 0.10), Vector3(-0.055, 0, 0.10), Vector3(0.055, 0, 0.10), Vector3(0, 0, -0.18),
			Vector3(0, 0, -0.08), Vector3(0.09, 0, -0.34), Vector3(-0.09, 0, -0.34)]:
		st.add_vertex(v)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = st.commit()
	multimesh.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_color(i, Color.WHITE)
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 0))
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))


## `on` is the rider, `way` where they are going.
func tick(t: float, m: Mountain, on: Vector3, way: Vector2) -> void:
	_mat.set_shader_parameter("t", fposmod(t, 3600.0))
	if _at == Vector3.INF or Vector2(on.x - _at.x, on.z - _at.z).length() > LEFT:
		var p := Vector2(on.x, on.z) + way.rotated(0.35 if fposmod(t, 2.0) < 1.0 else -0.35) * 120.0
		_at = Vector3(p.x, m.height(p.x, p.y) + 9.0, p.y)
		position = _at
