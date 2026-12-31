class_name GateBird
extends MeshInstance3D
## A bird folded from paper that flies ahead from gate to gate; the trail behind it draws the arch in the air (`BigGate.BIRD`).
## One mesh and one draw: the trail's places go to the shader.

const POINTS := 70                    # of its trail, one a step
const HOP := 0.62                     # s, from a gate to the next
const BIG := 1.7
const CODE := """
uniform vec4 trail[70];               // place and colour, the newest first
uniform vec3 at;
uniform vec3 ahead = vec3(0.0, 0.0, 1.0);
uniform vec3 hues[2];
uniform float flap = 0.0;
uniform float show = 1.0;

void vertex() {                       // CUSTOM0: 1 for the trail, which of its points, which side; else how much it goes with the flap
	vec3 p;
	if (CUSTOM0.x > 0.5) {
		int k = int(CUSTOM0.y + 0.5);
		vec3 d = trail[max(k - 1, 0)].xyz - trail[min(k + 1, 69)].xyz;
		vec3 eye = trail[k].xyz - CAMERA_POSITION_WORLD;
		vec3 x = cross(d, eye);
		float l = length(x);
		x = l > 0.001 ? x / l : vec3(0.0);
		float u = CUSTOM0.y / 69.0;
		p = trail[k].xyz + x * CUSTOM0.z * clamp(length(eye) * 0.0085, 0.22, 0.85) * pow(1.0 - u, 0.6) * smoothstep(0.0, 0.08, u + 0.02) * show;
		tone = trail[k].w < 0.5 ? hues[0] : hues[1];
	} else {
		vec3 right = normalize(cross(ahead, vec3(0.0, 1.0, 0.0)));
		vec3 top = cross(right, ahead);
		vec3 v = VERTEX;
		v.y += CUSTOM0.y * flap;
		p = at + (right * v.x + top * v.y + ahead * v.z) * show;
		vec3 n = NORMAL;
		n.x -= CUSTOM0.z * flap;       // a wing leans as it beats
		n = right * n.x + top * n.y + ahead * n.z;
		tone = lit(COLOR.r < 0.0001 ? (trail[0].w < 0.5 ? hues[0] : hues[1]) : COLOR.rgb, n.y < 0.0 ? -n : n);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}
"""

var _t := 0.0
var _since := 0.0                     # s since it left for this gate
var _off := -1.0                      # s since the last gate of all
var _trail := PackedVector4Array()
var _now := Vector3.ZERO


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_meta("moves", true)
	custom_aabb = AABB(Vector3.ONE * -90.0, Vector3.ONE * 180.0)


func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	for k in POINTS - 1:
		for c: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1)]:
			st.set_custom(0, Color(1, k + c.x, c.y, 0))
			st.add_vertex(Vector3.ZERO)
	var pale := BigGate.PALE
	for s: float in [-1.0, 1.0]:
		var nose := Vector3(0, 0.12, 1.5)
		var side := Vector3(s * 0.28, 0, 0.3)
		var back := Vector3(0, 0.30, -0.2)
		_fold(st, nose, side, back, pale)
		_fold(st, nose, side, Vector3(0, -0.28, 0.1), pale.darkened(0.22))
		_fold(st, side, back, Vector3(0, 0.05, -1.3), pale.darkened(0.06))
		_fold(st, Vector3(0, 0.05, -1.1), Vector3(s * 0.55, 0.1, -2.0), Vector3(0, 0.12, -1.7), Color.BLACK)      # black: the gate's colour
		var front := Vector3(s * 1.25, 0.1, 0.35)
		var rear := Vector3(s * 1.15, 0.0, -0.55)
		_fold(st, Vector3(s * 0.1, 0.18, 0.75), front, rear, pale, [0.0, 0.75, 0.70], s)
		_fold(st, Vector3(s * 0.1, 0.18, 0.75), rear, Vector3(s * 0.1, 0.12, -0.6), pale.darkened(0.08), [0.0, 0.70, 0.0], s)
		_fold(st, front, Vector3(s * 2.7, -0.15, -0.45), rear, Color.BLACK, [0.75, 1.1, 0.70], s * 0.5)
	mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = BigGate.shader(BigGate.BIRD, CODE)
	m.set_shader_parameter("hues", PackedVector3Array(BigGate.HUES.map(func(c: Color) -> Vector3: return Vector3(c.r, c.g, c.b))))
	material_override = m


static func _fold(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, beat := [0.0, 0.0, 0.0], lean := 0.0) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n if n.y > 0.0 else -n)
	st.set_color(color)
	for k in 3:
		st.set_custom(0, Color(0, beat[k] * BIG, lean * 0.6, 0))
		st.add_vertex([a, b, c][k] * BIG)


## To the gate that comes next; to none: away.
func to(first: bool) -> void:
	_off = -1.0
	_since = HOP if first else 0.0
	if first:
		_trail.clear()
	visible = true


func leave() -> void:
	if visible and _off < 0.0:
		_off = 0.0


func tick(dt: float, gate: BigGate, last: BigGate) -> void:
	if not visible:
		return
	_t += dt
	_since += dt
	var was := _now
	if _off >= 0.0:
		_off += dt
		_now += (last.way * 26.0 + Vector3(0, 12, 0)) * dt
		if _off > BigGate.GONE:
			visible = false
			return
	else:
		_now = _round(gate)
		if _since < HOP:
			var u := smoothstep(0.0, 1.0, _since / HOP)
			_now = _round(last).lerp(_now, u) + Vector3(0, 5.0 * sin(PI * u), 0)
	if _trail.is_empty():
		_trail.resize(POINTS)
		_trail.fill(Vector4(_now.x, _now.y, _now.z, gate.hue))
		was = _now - gate.way * 0.1
	for k in range(POINTS - 1, 0, -1):
		_trail[k] = _trail[k - 1]
	_trail[0] = Vector4(_now.x, _now.y, _now.z, gate.hue if _off < 0.0 else last.hue)
	position = _now
	var m: ShaderMaterial = material_override
	m.set_shader_parameter("trail", _trail)
	m.set_shader_parameter("at", _now)
	if _now.distance_squared_to(was) > 1e-6:
		m.set_shader_parameter("ahead", (_now - was).normalized())
	m.set_shader_parameter("flap", 0.75 * sin(_t * 13.0))
	m.set_shader_parameter("show", clampf((BigGate.GONE - _off) / 0.4, 0.0, 1.0))


## Where it is on its rounds over a gate.
func _round(g: BigGate) -> Vector3:
	var a := _t * 3.7
	return g.over(0.5 + 0.44 * sin(a)) + g.way * 2.6 * cos(a) + Vector3(0, 1.0 + 0.7 * absf(cos(a)), 0)
