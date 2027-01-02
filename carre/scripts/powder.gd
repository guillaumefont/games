class_name Powder
extends MultiMeshInstance3D
## Flying snow. Each puff is given its start, speed and birth once; the shader does the rest
## (drag, fall, growing, fading), so hundreds cost next to nothing.

var count := 2200
var thick := 0.5                      # how much a soft cloud hides
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float now;
uniform float thick;
uniform vec3 tint = vec3(1.0);
uniform sampler2D puff : filter_linear_mipmap, repeat_disable;
varying float fade;
varying vec2 up;
void vertex() {
	// custom: velocity xyz, birth. colour: size, life, softness, seed
	float t = now - INSTANCE_CUSTOM.w;
	float life = COLOR.g * 3.0;
	float k = t / life;
	vec3 p = MODEL_MATRIX[3].xyz;
	float drag = 1.0 + 3.0 * COLOR.b;
	p += INSTANCE_CUSTOM.xyz * (1.0 - exp(-drag * t)) / drag;
	p.y -= mix(4.9, 0.7, COLOR.b) * t * t;
	float size = COLOR.r * 2.0 * mix(1.0, 1.0 + 2.2 * sqrt(max(k, 0.0)), COLOR.b);
	if (k < 0.0 || k >= 1.0) { size = 0.0; }
	fade = (1.0 - k) * smoothstep(0.0, 0.06, k) * mix(0.95, thick, COLOR.b);
	float a = COLOR.a * 6.28 + t * (COLOR.a - 0.5) * 2.0;
	vec2 c = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size;
	up = c / max(size, 0.001);
	vec4 v = VIEW_MATRIX * vec4(p, 1.0);
	v.xy += c;
	v.xyz *= 1.0 - clamp(size * 0.9 / max(-v.z, 1.0), 0.0, 0.5);     // drawn a little nearer, so the snow doesn't cut them
	// (scaled, so they keep their size on the picture)
	fade *= smoothstep(0.6, 2.5 + size, -v.z);          // never a white screen
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	// lit from the upper left like everything else, blue underneath
	float lit = clamp(0.62 + dot(up, vec2(-0.75, 0.75)), 0.0, 1.0);
	ALBEDO = mix(vec3(0.83, 0.88, 0.97), vec3(1.0, 0.985, 0.96), lit) * mix(vec3(1.0), tint, 0.35 + 0.65 * lit);
	ALPHA = texture(puff, UV).r * fade;
}
"""

var now := 0.0
var _next := 0
var _mat := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("puff", _puff())
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = count
	_mat.set_shader_parameter("thick", thick)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))
	clear()


static func _puff() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = 0.06
	var im := Image.create_empty(64, 64, false, Image.FORMAT_L8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var a := smoothstep(1.0, 0.0, d + n.get_noise_2d(x, y) * 0.10)
			im.set_pixel(x, y, Color(a, a, a))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func clear() -> void:
	for i in count:
		multimesh.set_instance_custom_data(i, Color(0, 0, 0, -100))
		multimesh.set_instance_color(i, Color(0, 0.1, 0, 0))


## `soft` 0: clods that fly and drop, 1: a cloud that hangs.
func puff(at: Vector3, v: Vector3, size: float, life: float, soft: float) -> void:
	multimesh.set_instance_transform(_next, Transform3D(Basis.IDENTITY, at))
	multimesh.set_instance_custom_data(_next, Color(v.x, v.y, v.z, now))
	multimesh.set_instance_color(_next, Color(size * 0.5, life / 3.0, soft, _rng.randf()))
	_next = (_next + 1) % count


func burst(at: Vector3, v: Vector3, n: int, spread: float, size: float, life: float, soft: float) -> void:
	for i in n:
		var d := Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.8, _rng.randfn()) * spread
		puff(at + d * 0.06, v + d, size * _rng.randf_range(0.6, 1.4), life * _rng.randf_range(0.6, 1.2), soft)


func colour(c: Color) -> void:
	_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))


var _owed := {}               # rider -> puffs still to throw


func tick(dt: float) -> void:
	now += dt
	_mat.set_shader_parameter("now", now)


## What the board throws this step (`much` 0 .. 1 of it).
func from(r: Rider, dt: float, much := 1.0) -> void:
	if r.tarmac > 0.5 and not r.air:          # there is none on a road
		return
	var n := r.normal()
	var f := Vector3(sin(r.dir), 0, -cos(r.dir))
	f = (f - n * f.dot(n)).normalized()
	var right := f.cross(n)
	if r.landed > 1.5:
		var k := clampf(r.landed / 9.0, 0.2, 1.0)
		burst(r.pos, r.vel * 0.55 + n * 2.0 * k, int(40 * k), 3.0 * k, 0.45, 0.9, 0.9)
		burst(r.pos, r.vel * 0.5 + n * 3.5 * k, int(30 * k), 2.4 * k, 0.09, 0.9, 0.0)
	if r.skated != 0.0:                       # brushed aside by the tail
		burst(r.pos - f * 0.6 - right * 0.3 * r.skated, r.vel * 0.5 - right * 1.6 * r.skated + n * 0.7, 6, 0.7, 0.22, 0.6, 0.7)
	if r.popped > 0.0:
		burst(r.pos, r.vel * 0.4 + n * 1.5, 14, 1.2, 0.35, 0.8, 0.9)
	if r.netted > 2.0:
		burst(r.pos, r.vel * 0.4 + n * 2.0, 24, 2.0, 0.4, 0.9, 0.8)
	if r.released > 0.15:
		burst(r.pos, r.vel * 0.45 + n * 2.5 * r.released, int(26 * r.released), 1.6, 0.4, 0.9, 0.85)
	if r.air:
		return
	if r.down > 0.0 and r.speed < 1.0:
		return
	if r.down > 0.0:
		if randf() < (0.35 if r.rolling else 1.0):       # not so much that it hides them
			burst(r.pos + n * 0.2 - r.vel * 0.08, r.vel * 0.45 + n * 1.2, 2, 1.5, 0.35, 0.9, 0.7)
		return
	var pace := smoothstep(3.0, 20.0, r.speed)
	var bite := clampf(absf(r.side) / Rider.GRIP, 0.0, 1.3)
	var slide := clampf(absf(r.slip) / 0.5, 0.0, 1.0)
	var out := -signf(r.side)
	var thin := smoothstep(0.35, 0.12, r.depth())      # less of a cloud, more of a spray, off the runs
	var owed: float = _owed.get(r, 0.0) + (1.6 + 13.0 * bite * bite + 9.0 * slide) * pace * dt * 60.0 * much
	_owed[r] = fmod(owed, 1.0)
	for i in int(owed):
		var hard := _rng.randf() < 0.30
		var push := (1.0 + 5.8 * bite + 3.6 * slide) * pace
		var at := r.pos + right * (out * _rng.randf_range(0.1, 0.4) if bite > 0.12 else _rng.randf_range(-0.3, 0.3)) \
			+ f * _rng.randf_range(-0.7, 0.5) - f * r.speed * dt * _rng.randf()
		var v := f * r.speed * _rng.randf_range(0.35, 0.75) + right * out * push * _rng.randf_range(0.4, 1.0) * smoothstep(0.05, 0.3, bite) \
			+ n * (0.8 + push * _rng.randf_range(0.3, 0.95))
		if hard:
			puff(at, v * 1.1, _rng.randf_range(0.05, 0.16), _rng.randf_range(0.5, 1.0), 0.0)
		else:
			# a curtain: many small soft ones thrown the same way off the edge, opening as they rise
			puff(at, v * 1.25, _rng.randf_range(0.10, 0.26) * (0.7 + 0.7 * bite) * (1.0 - 0.3 * thin), _rng.randf_range(0.35, 0.95), _rng.randf_range(0.6, 0.95))
