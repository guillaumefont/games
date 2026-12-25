class_name Boss
extends RefCounted
## The sea boss's models: the Kraken, its tentacles, its ink, the red warning circles and the big
## chest it guards. Round, smooth shapes and bright colours, unlike the faceted low poly of
## models.gd. A tentacle is one mesh bent in the vertex shader (Boss.pose).

const SKIN := Color8(0x9a, 0x45, 0xd6)
const SKIN_ANGRY := Color8(0xd8, 0x3a, 0x6e)
const BELLY := Color8(0xf4, 0xb6, 0xd8)
const INK := Color8(0x3a, 0x1c, 0x5e)
const WARN := Color8(0xf0, 0x3a, 0x2e)
const GOLD := Color8(0xff, 0xc8, 0x3a)

static var _shader: Shader
static var _tube: ArrayMesh


static func smooth_mat(c: Color, rough := 0.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _ball(parent: Node3D, p: Vector3, sc: Vector3, m: Material, shadows := true) -> MeshInstance3D:
	var mi := Models.instance(Models.ball(1.0, 24, 12), m, shadows)
	mi.position = p
	mi.scale = sc
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- tentacles

## Bends a straight tube in the plane of its local y (up) and z (outward): `lean` is the angle at
## the root, `curl` what it gains up to the tip (0 = up, PI/2 = flat on the water).
static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
uniform float len = 6.0;
uniform float lean = 0.1;
uniform float curl = 1.2;
uniform float sway = 0.25;
uniform float phase = 0.0;
uniform vec3 skin : source_color = vec3(0.6, 0.27, 0.84);
uniform vec3 belly : source_color = vec3(0.96, 0.71, 0.85);
varying float under;
float ang(float u) {
	return lean + curl * u * u + sin(u * 4.0 - phase) * sway * u;
}
void vertex() {
	float u = UV.y;
	vec2 p = vec2(0.0);
	for (int i = 0; i < 12; i++) {
		float a = ang(u * (float(i) + 0.5) / 12.0);
		p += vec2(cos(a), sin(a)) * len * u / 12.0;
	}
	float a = ang(u);
	vec3 t = vec3(0.0, cos(a), sin(a));
	vec3 n = vec3(0.0, -sin(a), cos(a));
	VERTEX = vec3(VERTEX.x, p.x, p.y) + n * VERTEX.z;
	under = NORMAL.z;
	NORMAL = normalize(vec3(NORMAL.x, 0.0, 0.0) + n * NORMAL.z + t * 0.12);
}
void fragment() {
	float b = smoothstep(0.35, 0.55, under);
	// two rows of suckers along the inside
	vec2 c = vec2(abs(UV.x - 0.25) * 14.0 - 0.75, fract(UV.y * 11.0) - 0.5);
	float s = 1.0 - smoothstep(0.24, 0.34, length(c));
	ALBEDO = mix(mix(skin, belly, b), skin * 0.75, s * b);
	ROUGHNESS = 0.4;
}
"""
	return _shader


## The tube: radius 1 at the root tapering to a round tip; UV.x runs around it (0.25 = outward,
## +z), UV.y from root to tip.
static func _tube_mesh() -> ArrayMesh:
	if _tube:
		return _tube
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 14
	var along := 22
	for j in along + 1:
		var u := float(j) / along
		var r := (1.0 - 0.82 * u) * sqrt(maxf(0.0, 1.0 - pow(u, 14.0)))
		for i in around + 1:
			var a := TAU * i / around
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.set_uv(Vector2(float(i) / around, u))
			st.add_vertex(Vector3(cos(a) * r, 0, sin(a) * r))
	for j in along:
		for i in around:
			var q := j * (around + 1) + i
			for k in [q, q + 1, q + around + 1, q + 1, q + around + 2, q + around + 1]:
				st.add_index(k)
	_tube = st.commit()
	return _tube


static func tentacle(length: float, radius: float) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = shader()
	m.set_shader_parameter("len", length)
	m.set_shader_parameter("skin", SKIN)
	m.set_shader_parameter("belly", BELLY)
	var mi := Models.instance(_tube_mesh(), m)
	mi.scale = Vector3(radius, 1, radius)
	# the shader moves the vertices far from the mesh's own box
	mi.custom_aabb = AABB(Vector3(-length, -length, -length), Vector3.ONE * length * 2)
	return mi


static func pose(t: MeshInstance3D, lean: float, curl: float, phase: float, sway := 0.25) -> void:
	var m := t.material_override as ShaderMaterial
	m.set_shader_parameter("lean", lean)
	m.set_shader_parameter("curl", curl)
	m.set_shader_parameter("phase", phase)
	m.set_shader_parameter("sway", sway)


# ---------------------------------------------------------------- the Kraken

## The Kraken faces +z. Metas: body (tilts when it sinks), men (none), arms, skin (material), lids.
static func kraken() -> Node3D:
	var g := Node3D.new()
	var body := Node3D.new()
	g.add_child(body)
	var skin := smooth_mat(SKIN)
	var spot := smooth_mat(SKIN.darkened(0.22))
	var white := smooth_mat(Color8(0xff, 0xf6, 0xd8), 0.2)
	var dark := smooth_mat(Color8(0x1c, 0x12, 0x2a), 0.15)
	# the big round head, leaning back, and the cheeks around the eyes
	_ball(body, Vector3(0, 4.6, -1.0), Vector3(2.7, 3.5, 2.8), skin).rotation.x = -0.3
	_ball(body, Vector3(0, 1.7, 0.2), Vector3(2.5, 2.0, 2.4), skin)
	for sp in [Vector3(-1.2, 6.9, 0.0), Vector3(0.9, 7.4, -0.3), Vector3(1.9, 5.9, 0.4), Vector3(-2.1, 5.3, 0.4), Vector3(0.1, 6.2, 1.25)]:
		_ball(body, sp, Vector3(0.5, 0.45, 0.4), spot, false)
	var lids := []
	for sx in [-1.0, 1.0]:
		_ball(body, Vector3(1.25 * sx, 2.9, 1.75), Vector3(0.95, 1.0, 0.8), white)
		_ball(body, Vector3(1.15 * sx, 2.85, 2.4), Vector3(0.42, 0.55, 0.28), dark, false)
		_ball(body, Vector3(1.0 * sx, 3.1, 2.62), Vector3(0.14, 0.16, 0.1), white, false)
		# a heavy, cross eyelid
		var lid := _ball(body, Vector3(1.25 * sx, 3.55, 1.8), Vector3(1.12, 0.5, 0.95), skin)
		lid.rotation.z = 0.38 * sx
		lids.append(lid)
	var arms := []
	for i in 7:
		# around the head, with the front left open for the eyes
		var a := PI * 0.27 + (TAU - PI * 0.54) * i / 6.0
		var t := tentacle(6.4 + (i % 2) * 1.0, 0.8)
		t.position = Vector3(sin(a) * 2.7, -1.2, cos(a) * 2.7)
		t.rotation.y = a
		body.add_child(t)
		arms.append(t)
	g.set_meta("body", body)
	g.set_meta("men", [])
	g.set_meta("arms", arms)
	g.set_meta("skin", skin)
	g.set_meta("lids", lids)
	return g


static func animate(g: Node3D, t: float, angry: bool) -> void:
	var arms: Array = g.get_meta("arms")
	for i in arms.size():
		var sp := 3.4 if angry else 2.0
		pose(arms[i], 0.35 + sin(t * 0.9 + i * 2.1) * 0.15, 1.5 + sin(t * 1.2 + i * 1.7) * 0.9, t * sp + i * 1.3, 0.45)
	var body: Node3D = g.get_meta("body")
	var b := sin(t * 1.8) * 0.035
	body.scale = Vector3(1 + b, 1 - b, 1 + b)
	body.rotation = Vector3(sin(t * 0.8) * 0.05, 0, sin(t * 1.1) * 0.06)


## Below half its hull the Kraken turns red.
static func set_angry(g: Node3D, on: bool) -> void:
	var c := SKIN_ANGRY if on else SKIN
	(g.get_meta("skin") as StandardMaterial3D).albedo_color = c
	for a: MeshInstance3D in g.get_meta("arms"):
		(a.material_override as ShaderMaterial).set_shader_parameter("skin", c)


# ---------------------------------------------------------------- warnings, ink, chest

## The red circle where a blow will land (radius 1, scale it); its "fill" child grows until then.
static func warning() -> Node3D:
	var g := Node3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	ring.rings = 36
	ring.ring_segments = 4
	var r := Models.instance(ring, Models.flat_mat(WARN, 0.95), false)
	r.scale.y = 0.2
	g.add_child(r)
	var disc := Models.cyl(1.0, 1.0, 0.02, 36)
	g.add_child(Models.instance(disc, Models.flat_mat(WARN, 0.25), false))
	var fill := Models.instance(disc, Models.flat_mat(WARN, 0.4), false)
	fill.name = "fill"
	fill.position.y = 0.04
	g.add_child(fill)
	return g


static func ink() -> MeshInstance3D:
	var mi := Models.instance(Models.ball(0.9, 16, 8), smooth_mat(INK, 0.15))
	return mi


## A big round-lidded chest overflowing with gold, facing +z. The "beam" child is the golden light
## shown once it can be taken.
static func chest() -> Node3D:
	var g := Node3D.new()
	var wood := smooth_mat(Color8(0xa8, 0x5c, 0x2c), 0.6)
	var gold := smooth_mat(GOLD, 0.25)
	var base := Models.instance(Models.box(3.2, 1.5, 2.0), wood)
	base.position.y = 0.75
	g.add_child(base)
	# the lid, half a barrel, open towards the back
	var lid := Node3D.new()
	lid.position = Vector3(0, 1.5, -1.0)
	lid.rotation.x = -0.75
	g.add_child(lid)
	var barrel := Models.instance(Models.cyl(1.0, 1.0, 3.2, 24), wood)
	barrel.rotation.z = PI / 2
	barrel.position = Vector3(0, 0.1, 1.0)
	barrel.scale = Vector3(0.8, 1, 1)
	lid.add_child(barrel)
	for x in [-1.35, 0.0, 1.35]:
		var band := Models.instance(Models.box(0.34, 1.6, 2.12), gold)
		band.position = Vector3(x, 0.77, 0)
		g.add_child(band)
		var hoop := Models.instance(Models.cyl(1.06, 1.06, 0.34, 24), gold)
		hoop.rotation.z = PI / 2
		hoop.position = Vector3(x, 0.1, 1.0)
		hoop.scale = Vector3(0.8, 1, 1)
		lid.add_child(hoop)
	_ball(g, Vector3(0, 1.45, 0.1), Vector3(1.4, 0.75, 0.9), gold)
	for p in [Vector3(-0.8, 1.9, 0.5), Vector3(0.5, 2.05, 0.4), Vector3(0.95, 1.8, 0.7), Vector3(-0.2, 1.95, 0.8), Vector3(-2.1, 0.3, 0.8), Vector3(2.2, 0.3, 0.6)]:
		var coin := Models.instance(Models.cyl(0.36, 0.36, 0.12, 16), gold)
		coin.position = p
		coin.rotation = Vector3(p.x * 2.0, 0, 0.5 + p.z)
		g.add_child(coin)
	var tube := Models.cyl(1.6, 1.6, 34, 20)
	tube.cap_top = false
	tube.cap_bottom = false
	var beam := Models.instance(tube, Models.flat_mat(GOLD, 0.25), false)
	beam.name = "beam"
	beam.position.y = 17
	beam.visible = false
	g.add_child(beam)
	return g
