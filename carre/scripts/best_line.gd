class_name BestLine
extends MeshInstance3D
## The rider's own best run of a challenge, as wisps of white smoke that fly it at the pace it was ridden (Guillaume, 2026-12-31: "like a
## ghost. But keep the ribbon only, not the bird", "Random erratic swirl, transparent like smoke", white). It goes by the clock of the race, seconds for missed gates included, so it
## is as far ahead as the gaps at the gates say. Its tail is where they were at this moment of it, the rest the way they took
## from there: level with their best, it shows the line to come instead of trailing behind them like a scarf. One mesh and one draw: its places go to the shader.

const POINTS := 96                    # along it, one a step
const AHEAD := 96.0 / 60.0            # s, from its tail to its head
const EVERY := 0.2                    # s, between two places kept of a run
const HIGH := 1.3                     # m, over the snow
const WISPS := 3
const SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, blend_mix, depth_draw_never;
uniform vec4 trail[96];               // place, and when; the newest first
uniform vec3 rider;
uniform float show = 1.0;
varying float side;
varying float age;                    // 0 at its head .. 1 at its tail
varying vec2 grain;

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(12.99, 78.23))) * 4375.85);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(chance(i), chance(i + vec2(1.0, 0.0)), f.x), mix(chance(i + vec2(0.0, 1.0)), chance(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 lifted(int k) {                  // it climbs towards its head, to be seen over the next lip of the run
	return trail[k].xyz + vec3(0.0, 4.2 * smoothstep(0.0, 0.7, 1.0 - float(k) / 95.0), 0.0);
}

vec3 curled(int k, float wisp) {      // no two curls alike: they tighten, open and turn back, and go on doing so as it hangs there
	k = clamp(k, 0, 95);
	vec3 d = lifted(max(k - 3, 0)) - lifted(min(k + 3, 95));
	vec3 out_ = cross(d, vec3(0.0, 1.0, 0.0));
	float l = length(out_);
	if (l < 0.001) {
		return lifted(k);
	}
	out_ /= l;
	vec3 top = normalize(cross(out_, d));
	float w = trail[k].w;
	float now = trail[0].w;
	float a = 7.0 * w + 3.4 * sin(w * 2.3 + wisp * 2.1 + now * 0.5) + 2.6 * sin(w * 4.1 - wisp * 1.7) + wisp * 2.2;
	float r = 0.15 + (0.75 + 0.45 * wisp) * noise(vec2(w * 2.6 + wisp * 9.0, now * 0.7));
	r *= smoothstep(0.0, 0.35, float(k) / 95.0) * 0.75 + 0.25;
	vec3 drift = (vec3(noise(vec2(w * 1.7, wisp * 5.0)), noise(vec2(w * 1.9, wisp * 5.0 + 20.0)), noise(vec2(w * 1.5, wisp * 5.0 + 40.0))) - 0.5) * 1.6;
	return lifted(k) + (out_ * cos(a) + top * sin(a)) * r + drift;
}

void vertex() {                       // UV: which of its points, and which side; UV2: which wisp
	int k = int(UV.x + 0.5);
	vec3 at = curled(k, UV2.x);
	vec3 d = curled(k - 1, UV2.x) - curled(k + 1, UV2.x);
	vec3 eye = at - CAMERA_POSITION_WORLD;
	vec3 x = cross(d, eye);
	float l = length(x);
	x = l > 0.001 ? x / l : vec3(0.0);
	age = UV.x / 95.0;
	side = UV.y;
	grain = vec2(trail[k].w * 7.0 + UV2.x * 13.0, UV.y * 1.6);
	float wide = clamp(length(eye) * 0.0120, 0.28, 1.2) * mix(0.35, 1.0, smoothstep(0.0, 0.5, age));      // it spreads behind its head
	wide *= (0.55 + 0.9 * noise(vec2(trail[k].w * 3.1, UV2.x * 7.0))) * (1.0 - 0.22 * UV2.x);
	wide *= smoothstep(1.2, 4.5, distance(at, rider));                  // never over the rider
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at + x * UV.y * wide, 1.0)).xyz;
}

void fragment() {                     // white, on snow it is told by its shaded side
	float soft = 1.0 - side * side;
	float thick = 0.45 + 0.75 * noise(grain);
	ALBEDO = mix(vec3(0.50, 0.60, 0.80), vec3(1.0), smoothstep(-0.75, 0.25, side));
	ALPHA = clamp(soft * thick * 0.85, 0.0, 0.8) * smoothstep(0.0, 0.05, age) * smoothstep(1.0, 0.65, age) * show;
}
"""

var line := PackedVector4Array()      # where they were (x, y, z), and the clock (w)
var _trail := PackedVector4Array()
var _clock := 0.0
var _k := 0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_meta("moves", true)
	custom_aabb = AABB(Vector3.ONE * -90.0, Vector3.ONE * 180.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in WISPS * (POINTS - 1):
		var k := n % (POINTS - 1)
		st.set_uv2(Vector2(n / (POINTS - 1), 0))
		for c: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1)]:
			st.set_uv(Vector2(k + c.x, c.y))
			st.add_vertex(Vector3.ZERO)
	mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADER
	m.render_priority = 2
	material_override = m


## Off with the clock at 0. No best run yet: nothing to show.
func fly(best: PackedVector4Array) -> void:
	line = best
	visible = line.size() > 3
	_clock = 0.0
	_k = 0
	_trail.clear()
	if visible:
		for k in POINTS:
			_trail.append(_at(maxf(AHEAD - k / 60.0, 0.0)))


func stop() -> void:
	visible = false


func tick(clock: float, dt: float, rider: Vector3) -> void:
	if not visible:
		return
	_clock = minf(clock, _clock + dt * 5.0)              # the seconds for a missed gate: it draws ahead, it does not leap
	var over := _clock + AHEAD - line[-1].w
	if over > AHEAD:
		visible = false
		return
	var now := _at(_clock + AHEAD)
	for k in range(POINTS - 1, 0, -1):
		_trail[k] = _trail[k - 1]
	_trail[0] = now
	position = Vector3(now.x, now.y, now.z)
	var m: ShaderMaterial = material_override
	m.set_shader_parameter("trail", _trail)
	m.set_shader_parameter("rider", rider)
	m.set_shader_parameter("show", clampf(1.0 - over / AHEAD, 0.0, 1.0))


func _at(clock: float) -> Vector4:
	var p := place(clock)
	return Vector4(p.x, p.y + HIGH + 0.25 * sin(clock * 4.0), p.z, clock)


## Where they were at a time of that run; past its end straight on.
func place(at: float) -> Vector3:
	var last := line.size() - 1
	if line[_k].w > at:
		_k = 0
	while _k < last - 1 and line[_k + 1].w <= at:
		_k += 1
	var a := line[_k]
	var b := line[_k + 1]
	var u := (at - a.w) / maxf(b.w - a.w, 0.001)
	if u > 1.0 or u < 0.0:
		var q := a.lerp(b, u)
		return Vector3(q.x, q.y, q.z)
	var from := Vector3(a.x, a.y, a.z)
	var to := Vector3(b.x, b.y, b.z)
	if _k == 0 or _k + 2 > last:
		return from.lerp(to, u)
	var c := line[_k - 1]
	var d := line[_k + 2]
	return from.cubic_interpolate_in_time(to, Vector3(c.x, c.y, c.z), Vector3(d.x, d.y, d.z), u, b.w - a.w, c.w - a.w, d.w - a.w)
