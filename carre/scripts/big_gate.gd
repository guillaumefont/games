class_name BigGate
extends MeshInstance3D
## The gate that comes next in a challenge, marked over the real flags by something plainly not a thing on the mountain, open in
## the middle (Guillaume, 2026-12-31: "Keep the physical as is. I want a virtual highlight", "You can think outside the box").
## Four looks to choose from on the map ("Can you build 4 as a settings option ?", "4 of them I mean"): blocks that jump into an
## arch and burst apart once ridden through; a paper bird whose trail draws the arch (`GateBird`); two striped poles that bow over
## the gate and whip outward; a flare of smoke by each flag. No glow: neon was "ugly".
## One mesh and one draw each: the shader does the moving.

enum {BLOCKS, BIRD, POLES, SMOKE}

const NAMES := ["BLOCKS", "BIRD", "POLES", "SMOKE"]
const UP := 0.7                       # s, until it stands
const GONE := 0.9                     # s, to go
const COUNT := 17                     # blocks
const THICK := 1.35                   # m, of a block
const PUFFS := 30                     # on each side, born again and again
const BURST := 16
const HUES := [Color("e8202c"), Color("1460f0")]      # red and blue in turn like the flags, but livelier
const PALE := Color("fbf8f2")
const COMMON := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
uniform float up = 0.0;               // s since it stood up
uniform float gone = -1.0;            // s since it was ridden through
uniform vec3 way = vec3(0.0, 0.0, 1.0);
uniform vec3 across = vec3(1.0, 0.0, 0.0);
uniform float tall = 9.0;             // m, from the snow to its top
uniform float size = 1.0;
uniform vec3 feet[2];                 // where it meets the snow, left and right
uniform vec3 hue = vec3(1.0);
varying vec3 tone;

float back(float t) {
	t = clamp(t, 0.0, 1.0) - 1.0;
	return 1.0 + 2.7 * t * t * t + 1.7 * t * t;
}

float chance(float a) {
	return fract(sin(a) * 4375.85);
}

vec3 lit(vec3 c, vec3 n) {
	float l = dot(normalize(n), vec3(-0.349, 0.799, 0.489));
	return l > 0.0 ? mix(c, vec3(1.0), 0.34 * l) : c * (1.0 + 0.38 * l);
}

void fragment() {
	ALBEDO = tone;
}
"""
## CUSTOM0: the block's middle, and how far from its foot (0) to its top (1); CUSTOM1: outward, and its own chance.
const OF_BLOCKS := """
void vertex() {
	vec3 mid = CUSTOM0.xyz;
	float late = CUSTOM0.w;
	vec3 off = CUSTOM1.xyz;
	float h = CUSTOM1.w;
	vec3 v = VERTEX - mid;
	float t = (up - late * 0.42) / 0.28;
	float s = t > 0.0 ? back(t) : 0.0;
	if (gone >= 0.0) {
		vec3 axis = normalize(vec3(h, 1.0 - h, 0.4));
		float a = gone * (4.0 + 6.0 * h);
		v = v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
		mid += (off * (6.0 + 5.0 * h) + way * (7.0 + 6.0 * h)) * gone;
		mid.y += 2.5 * gone - 9.0 * gone * gone;
		s *= clamp(1.0 - (gone - 0.15) / 0.7, 0.0, 1.0);
	} else {
		mid += off * 0.10 * sin(up * 3.0 - late * 5.0);
		mid.y -= (1.0 - min(s, 1.0)) * 2.0;
	}
	VERTEX = mid + v * s;
	tone = COLOR.rgb;
}
"""
## CUSTOM0: which pole (-1, 1); how far up it (0 .. 1), and where round it. Black is for the gate's colour.
const OF_POLES := """
void vertex() {
	vec3 inward = -across * CUSTOM0.x;
	float u = CUSTOM0.y;
	float grow = back(up / 0.45);
	float bend = 1.55 + 0.05 * sin(up * 2.4 - CUSTOM0.x) - 0.5 * exp(-up * 3.5) * cos(up * 11.0);
	if (gone >= 0.0) {
		bend = 1.55 - 3.0 * (1.0 - exp(-gone * 9.0) * cos(gone * 12.0));
		bend = mix(bend, 0.0, clamp((gone - 0.3) / 0.4, 0.0, 1.0));
		grow = clamp(1.0 - (gone - 0.35) / 0.4, 0.0, 1.0);
	}
	vec3 p = feet[CUSTOM0.x < 0.0 ? 0 : 1];
	for (int k = 0; k < 10; k++) {
		float q = u * (float(k) + 0.5) / 10.0;
		float a = bend * (0.9 * q * q + 0.1 * q);
		p += (vec3(0.0, cos(a), 0.0) + inward * sin(a)) * tall * 1.45 * grow * u / 10.0;
	}
	float a = bend * (0.9 * u * u + 0.1 * u);
	vec3 n = (inward * cos(a) - vec3(0.0, sin(a), 0.0)) * CUSTOM0.z + way * CUSTOM0.w;
	VERTEX = p + n * mix(0.72, 0.20, u) * size * min(grow, 1.0);
	tone = lit(COLOR.r < 0.001 ? hue : COLOR.rgb, n);
}
"""
## VERTEX: on a ball round nothing; CUSTOM0: which flare (-1, 1), which puff, and 1 for the last burst's.
const OF_SMOKE := """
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
"""

static var _made := {}
static var _meshes := {}                # the poles and the smoke are the same at every gate

var low := 0.0                        # under the bar, over the highest snow of the way through
var look := BLOCKS
var hue := 0
var arc: Array[Vector3] = []          # from the snow on one side to the snow on the other, from `position`
var along: Array[float] = []          # m, up to each of its points
var way := Vector3.BACK
var _up := 0.0
var _gone := -1.0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_meta("moves", true)
	custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	material_override = ShaderMaterial.new()


static func shader(which: int, code: String) -> Shader:
	if not _made.has(which):
		_made[which] = Shader.new()
		_made[which].code = COMMON + code
	return _made[which]


## `gate`: [x, z, and which way through it]; `half`: from its middle to its flags; `turn`: red (0) or blue.
func stand(m: Mountain, gate: Array, half: float, turn: int, as_: int) -> void:
	look = as_
	hue = turn
	var slalom := half < 7.0
	var at := Vector2(gate[0], gate[1])
	way = Vector3(gate[2], 0, gate[3])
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
	low = level - highest - THICK * size * 0.5
	position = Vector3(at.x, level, at.y)
	for s in 2:
		feet[s] -= position + Vector3(0, 0.3, 0)
	arc.clear()                                              # round-shouldered
	along.assign([0.0])
	for k in 201:
		var a := PI * (1.0 - k / 200.0)
		var x := signf(cos(a)) * pow(absf(cos(a)), 0.72)
		arc.append(Vector3(out.x * reach * x, lerpf(feet[0].y, feet[1].y, x * 0.5 + 0.5) * (1.0 - pow(maxf(sin(a), 0.0), 0.72)), out.y * reach * x))
		if k > 0:
			along.append(along[-1] + arc[k - 1].distance_to(arc[k]))
	mesh = null                                              # the bird has its own
	if look != BIRD:
		if look == BLOCKS:
			mesh = _blocks(feet[0].y, size)
		else:
			if not _meshes.has(look):
				_meshes[look] = _poles() if look == POLES else _smoke()
			mesh = _meshes[look]
		var mat: ShaderMaterial = material_override
		mat.shader = shader(look, [OF_BLOCKS, "", OF_POLES, OF_SMOKE][look])
		mat.set_shader_parameter("way", way)
		mat.set_shader_parameter("across", Vector3(out.x, 0, out.y))
		mat.set_shader_parameter("tall", -minf(feet[0].y, feet[1].y))
		mat.set_shader_parameter("size", size)
		mat.set_shader_parameter("feet", PackedVector3Array(feet))
		mat.set_shader_parameter("hue", Vector3(HUES[hue].r, HUES[hue].g, HUES[hue].b))
	visible = true
	_up = 0.0
	_gone = -1.0
	tick(0.0)


## The place `s` (0 .. 1) of the way along it, on the mountain.
func over(s: float) -> Vector3:
	var want := clampf(s, 0.0, 1.0) * along[-1]
	var k := clampi(along.bsearch(want), 1, 200)
	return position + arc[k - 1].lerp(arc[k], (want - along[k - 1]) / maxf(along[k] - along[k - 1], 0.001))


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
	if look == BIRD:
		return
	material_override.set_shader_parameter("up", _up)
	material_override.set_shader_parameter("gone", _gone)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st


func _blocks(foot: float, size: float) -> Mesh:
	var st := _begin()
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var long_ := along[-1] / COUNT
	for n in COUNT:
		var s := (n + 0.5) / COUNT
		var mid := over(s) - position
		var d := (over(s + 0.01) - over(s - 0.01)).normalized()
		var off := d.cross(way).normalized()
		if off.dot(mid - Vector3(0, foot, 0)) < 0.0:
			off = -off
		st.set_custom(0, Color(mid.x, mid.y, mid.z, minf(s, 1.0 - s) * 2.0))
		st.set_custom(1, Color(off.x, off.y, off.z, absf(fmod(sin(n * 12.9 + 3.0) * 43758.5, 1.0))))
		_block(st, mid, Basis(d * long_ * 0.8, off * THICK * size, d.cross(off).normalized() * THICK * size), PALE if n % 4 == 2 else HUES[hue])
	return st.commit()


## Six faces, each in its own shade as the sun would have it.
static func _block(st: SurfaceTool, mid: Vector3, b: Basis, color: Color) -> void:
	var sun := Vector3(-0.35, 0.80, 0.49).normalized()
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u := Vector3(n.y, n.z, n.x)
		var v := n.cross(u)
		var l := (b * n).normalized().dot(sun)
		st.set_color(color.lerp(Color.WHITE, 0.34 * l) if l > 0.0 else color.darkened(-0.38 * l))
		for q: Vector3 in [-u - v, u + v, u - v, -u - v, v - u, u + v]:
			st.add_vertex(mid + b * ((n + q) * 0.5))


static func _poles() -> Mesh:
	const N := 27
	var st := _begin()
	for s: float in [-1.0, 1.0]:
		for k in N:
			st.set_color(PALE if (k / 3) % 3 == 2 else Color.BLACK)
			for q in 8:
				for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
					var t := TAU * (q + c.y) / 8.0
					st.set_custom(0, Color(s, float(k + c.x) / N, cos(t), sin(t)))
					st.add_vertex(Vector3.ZERO)
	return st.commit()


static func _smoke() -> Mesh:
	var st := _begin()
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
			for k: int in ([0, 2, 3] if i == 0 else [0, 1, 2] if i == 3 else [0, 1, 2, 0, 2, 3]):
				st.add_vertex(q[k])
