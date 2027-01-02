class_name BigGate
extends MeshInstance3D
## The gate that comes next in a challenge, marked over the real flags by a flare of smoke in its colour beside each of them;
## once ridden through a last burst, and gone. Plainly not a thing on the mountain, open in the middle (Guillaume, 2026-12-31:
## "Keep the physical as is. I want a virtual highlight"; of four looks tried on the phone, "Keep the smoke").
## One mesh for every gate and one draw: the shader does the moving.

const UP := 1.5                       # s, until it stands at its full height
const GONE := 0.9                     # s, to go
const PUFFS := 30                     # on each side, born again and again
const BURST := 16
const HUES := [Color("e8202c"), Color("1460f0")]      # red and blue in turn like the flags, but livelier
## VERTEX: on a ball round nothing; CUSTOM0: which flare (-1, 1), which puff, and 1 for the last burst's.
const SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform float up = 0.0;               // s since it stood up
uniform float gone = -1.0;            // s since it was ridden through
uniform vec3 way = vec3(0.0, 0.0, 1.0);
uniform vec3 across = vec3(1.0, 0.0, 0.0);
uniform float tall = 9.0;             // m, from the snow to its top
uniform float size = 1.0;
uniform vec3 feet[2];                 // where it meets the snow, left and right
uniform vec3 hue = vec3(1.0);
varying vec3 tone;

float chance(float a) {
	return fract(sin(a) * 4375.85);
}

vec3 lit(vec3 c, vec3 n) {
	float l = dot(normalize(n), vec3(-0.349, 0.799, 0.489));
	return l > 0.0 ? mix(c, vec3(1.0), 0.34 * l) : c * (1.0 + 0.38 * l);
}

void vertex() {
	vec3 off = across * CUSTOM0.x;
	float k = CUSTOM0.y;
	vec3 p = feet[CUSTOM0.x < 0.0 ? 0 : 1];
	float r = 0.0;
	float pale = 0.0;
	if (CUSTOM0.z < 0.5) {
		float life = 1.5;
		float born = life * k / 30.0;
		float turn = floor((up - born) / life);
		float u = fract((up - born) / life);
		float h = chance(k * 12.9 + turn * 7.1 + CUSTOM0.x * 3.3);
		float h2 = chance(k * 78.2 + turn * 3.7 + CUSTOM0.x);
		if (up > born && (gone < 0.0 || born + turn * life < up - gone)) {      // no more of them once ridden through
			p.y += tall * 1.1 * (1.0 - pow(1.0 - u, 1.7));
			p += off * (0.4 + 2.6 * u * u + (h - 0.5) * 2.2 * u) + way * ((h2 - 0.5) * 2.6 * u);
			r = size * mix(0.45, 1.75, pow(u, 0.6)) * (1.0 - smoothstep(0.62, 1.0, u)) * (0.8 + 0.4 * h);
			pale = 0.75 * u * u;
			if (gone >= 0.0) {
				p += (off * 5.0 + way * 6.0) * gone;
				r *= clamp((0.9 - gone) / 0.3, 0.0, 1.0);
			}
		}
	} else if (gone >= 0.0) {
		float u = min(gone / 0.9, 1.0);
		float h = chance(k * 12.9 + CUSTOM0.x);
		float h2 = chance(k * 78.2 + CUSTOM0.x);
		vec3 d = normalize(off * (h - 0.35) * 1.6 + vec3(0.0, 0.4 + h2, 0.0) + way * (0.6 + h));
		p += vec3(0.0, 1.0, 0.0) + d * 9.0 * (1.0 - pow(1.0 - u, 2.0));
		r = size * 1.1 * (1.0 - u) * (0.7 + h2 * 0.6);
		pale = u * 0.6;
	}
	VERTEX = p + VERTEX * r;
	tone = lit(mix(hue, vec3(0.984, 0.973, 0.949), pale), NORMAL);
}

void fragment() {
	ALBEDO = tone;
}
"""

static var _shader: Shader
static var _smoke: Mesh

var _up := 0.0
var _gone := -1.0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_meta("moves", true)
	custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
		_smoke = _puffs()
	mesh = _smoke
	material_override = ShaderMaterial.new()
	material_override.shader = _shader


## `gate`: [x, z, and which way through it]; `half`: from its middle to its flags; `turn`: red (0) or blue.
func stand(m: Mountain, gate: Array, half: float, turn: int) -> void:
	var slalom := half < 7.0
	var at := Vector2(gate[0], gate[1])
	var out := Vector2(-gate[3], gate[2])
	var reach := half + (1.6 if slalom else 2.6)
	var feet: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		var q := at + out * s * reach
		feet.append(m.on(q.x, q.y))
	var highest := -INF
	var roof := INF
	for k in range(-6, 7):
		var q := at + out * reach * k / 6.0
		var snow := m.height(q.x, q.y)
		highest = maxf(highest, snow)
		var deck := m.deck_at(q.x, q.y)
		if not is_nan(deck) and deck > snow + 2.5:        # below a bridge or in a tunnel
			roof = minf(roof, deck - 1.5)
	var level := minf(highest + (6.9 if slalom else 8.9), roof)
	var size := 0.85 if slalom else 1.0
	position = Vector3(at.x, level, at.y)
	for s in 2:
		feet[s] -= position + Vector3(0, 0.3, 0)
	var mat: ShaderMaterial = material_override
	mat.set_shader_parameter("way", Vector3(gate[2], 0, gate[3]))
	mat.set_shader_parameter("across", Vector3(out.x, 0, out.y))
	mat.set_shader_parameter("tall", -minf(feet[0].y, feet[1].y))
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("feet", PackedVector3Array(feet))
	mat.set_shader_parameter("hue", Vector3(HUES[turn].r, HUES[turn].g, HUES[turn].b))
	visible = true
	_up = 0.0
	_gone = -1.0
	tick(0.0)


## It has been ridden through.
func go() -> void:
	if _gone < 0.0:
		_gone = 0.0


## Whether all of it stands.
func whole() -> bool:
	return visible and _up >= UP and _gone < 0.0


func tick(dt: float) -> void:
	if not visible:
		return
	_up += dt
	if _gone >= 0.0:
		_gone += dt
		visible = _gone < GONE
	material_override.set_shader_parameter("up", _up)
	material_override.set_shader_parameter("gone", _gone)


static func _puffs() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for s: float in [-1.0, 1.0]:
		for k in PUFFS + BURST:
			st.set_custom(0, Color(s, k if k < PUFFS else k - PUFFS, 0.0 if k < PUFFS else 1.0, 0))
			_puff(st, k * 2.4)
	return st.commit()


## A ball of a few flat faces.
static func _puff(st: SurfaceTool, turn: float) -> void:
	var on := func(i: int, j: int) -> Vector3:
		var a := PI * i / 4.0
		var b := TAU * (j + 0.5 * (i % 2)) / 7.0 + turn
		return Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
	for i in 4:
		for j in 7:
			var q: Array[Vector3] = [on.call(i, j), on.call(i, j + 1), on.call(i + 1, j + 1), on.call(i + 1, j)]
			st.set_normal((q[0] + q[1] + q[2] + q[3]).normalized())
			for k: int in ([0, 3, 2] if i == 0 else [0, 2, 1] if i == 3 else [0, 2, 1, 0, 3, 2]):
				st.add_vertex(q[k])
