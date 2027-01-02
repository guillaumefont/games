class_name Cornices
extends Node3D
## Snow that the wind has built out over an edge (Guillaume, 2026-12-29: "real corniches"): `bake.py` makes the step in the ground and
## writes down its lip (`info.edges`), and what hangs over it is this: a rounded roll of snow, thick in some places and thin in
## others, with its own shade under it. The ground cannot overhang. Riders go over it as if it were not there: they
## are in the air by then.

## Out from the lip and up (m), along the way of the slope, for a cornice of full size.
const SHAPE := [Vector2(-1.1, -0.10), Vector2(-0.45, 0.02), Vector2(0.45, 0.10), Vector2(1.25, 0.0), Vector2(1.9, -0.32), Vector2(2.0, -0.72),
	Vector2(1.5, -1.02), Vector2(0.7, -1.4), Vector2(0.1, -2.0), Vector2(-0.4, -3.0)]
const STEP := 1.0

const LOOK := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 sun_light = vec3(0.7);
uniform vec3 shade_light = vec3(0.4);
uniform vec3 sun_thrown = vec3(0.7);
uniform vec4 mist;
uniform vec3 to_sun;
uniform sampler2D lit_map : filter_linear, repeat_disable;
uniform vec4 m_rect;                  // where the mountain begins, 1 / its size
varying vec3 tone;
varying vec3 at;                      // and COLOR.b: groomed and ridden, a bridge's deck; UV there is across and along it (m)
varying float deck;
SUMS
void vertex() {
	vec3 c = to_light(vec3(0.83, 0.835, 0.85));
	at = VERTEX;
	deck = COLOR.b;
	vec4 lm = textureLod(lit_map, (VERTEX.xz - m_rect.xy) * m_rect.zw, 0.0);
	float open = 0.98 * 1.25 * lm.a * COLOR.g * clamp(0.36 + 0.74 * dot(NORMAL, vec3(0.45, 0.80, 0.40)), 0.30, 1.12);
	float l = clamp((dot(NORMAL, to_sun) + 0.03) * 1.12, 0.0, 1.0);
	l *= 1.12 - 0.22 * l;
	float air = 1.0 - exp(-length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * mist.a);
	tone = both(mix(c * shade_light * open + to_light(vec3(0.83, 0.835, 0.85) * sun_thrown * lm.b * 0.8), mist.rgb, air), c * sun_light * l * COLOR.r * 0.84 * (1.0 - air));
}
void fragment() {
	float comb_at = dot(at.xz, vec2(0.966, 0.259)) / 0.13;
	float worn = 0.055 * (0.5 + 0.5 * sin(comb_at * 6.2832)) * (1.0 - smoothstep(0.08, 0.30, fwidth(comb_at)));
	for (int i = 0; i < 4; i++) {         // where others have gone over it
		float k = float(i);
		float d = abs(UV.x - (k - 1.5) * 3.1 - (1.4 + 0.5 * k) * sin(UV.y * (0.10 + 0.017 * k) + k * 2.3));
		worn += 0.05 * (1.0 - smoothstep(0.03, 0.10 + fwidth(UV.x), d));
	}
	ALBEDO = tone * mix(vec3(1.0), vec3(1.0 - worn * 1.2, 1.0 - worn, 1.0 - worn * 0.5), deck);
	FOG = vec4(0.0);
}
"""

var look := ShaderMaterial.new()


func setup(m: Mountain) -> void:
	look.shader = Shader.new()
	look.shader.code = LOOK.replace("SUMS", Scenery.SUMS)
	look.set_shader_parameter("m_rect", Vector4(m.origin.x - 1.0, m.origin.y - 1.0, 0.5 / m.size.x, 0.5 / m.size.y))
	for e: Dictionary in m.info.edges:           # each by itself: only those in the picture are drawn
		if e.kind != "cornice":
			continue
		var all := []
		all.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var faces := PackedInt32Array()
		_roll(m, e.line, points, normals, colors, faces)
		all[Mesh.ARRAY_VERTEX] = points
		all[Mesh.ARRAY_NORMAL] = normals
		all[Mesh.ARRAY_COLOR] = colors
		all[Mesh.ARRAY_INDEX] = faces
		var mi := MeshInstance3D.new()
		mi.mesh = ArrayMesh.new()
		(mi.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
		mi.material_override = look
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _roll(m: Mountain, line: Array, points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, faces: PackedInt32Array) -> void:
	# along the lip in even steps, a curve through its points
	var curve := Curve2D.new()
	for i in line.size():                                  # (evened out: the bake finds each point by itself)
		var a := Vector2(line[maxi(i - 1, 0)][0], line[maxi(i - 1, 0)][1])
		var b := Vector2(line[mini(i + 1, line.size() - 1)][0], line[mini(i + 1, line.size() - 1)][1])
		curve.add_point((a + b) / 4.0 + Vector2(line[i][0], line[i][1]) / 2.0, (a - b) / 6.0, (b - a) / 6.0)
	var long := curve.get_baked_length()
	var n := maxi(int(long / STEP), 2)
	var first := points.size()
	var wide := SHAPE.size()
	var seed_ := float(hash(line[0]) % 100)
	for i in n + 1:
		var s := long * i / n
		var p := curve.sample_baked(s)
		var q := curve.sample_baked(minf(s + 1.0, long)) - curve.sample_baked(maxf(s - 1.0, 0.0))
		var out := q.normalized().orthogonal()
		var down := Vector2(line[clampi(int(float(i) / n * (line.size() - 1)), 0, line.size() - 1)][2], line[clampi(int(float(i) / n * (line.size() - 1)), 0, line.size() - 1)][3])
		if out.dot(down) < 0.0:
			out = -out
		# thick and thin, and nothing at its ends
		var much := (0.75 + 0.28 * sin(s * 0.21 + seed_) + 0.20 * sin(s * 0.53 + seed_ * 1.7) + 0.08 * sin(s * 1.9)) * smoothstep(0.0, 14.0, minf(s, long - s))
		var lip := m.height(p.x, p.y)
		var lit := m.sunny(p.x - out.x * 1.5, p.y - out.y * 1.5)
		for k in wide:
			var o: Vector2 = SHAPE[k] * Vector2(1.0 if k > 0 else 1.0, 1.0)
			var at := p + out * o.x * (much if o.x > 0.0 else 1.0)
			var y: float
			if k <= 1:                                     # its back lies on the snow
				y = m.height(at.x, at.y) + o.y
			else:
				y = lip + o.y * (much if o.y > -0.9 else maxf(much, 0.6))
			points.append(Vector3(at.x, y, at.y))
			normals.append(Vector3.ZERO)
			var under := smoothstep(4.5, 8.0, float(k))
			colors.append(Color(lit * (1.0 - under), 1.0 - 0.42 * under, 0.0))
			if i > 0 and k > 0:
				var d := first + i * wide + k
				faces.append_array([d - wide - 1, d - wide, d, d - wide - 1, d, d - 1])
	for f in range(0, faces.size(), 3):
		if faces[f] < first:
			continue
		var a := points[faces[f]]
		var w := (points[faces[f + 2]] - a).cross(points[faces[f + 1]] - a)
		for c in 3:
			normals[faces[f + c]] += w
	for i in range(first, points.size()):
		normals[i] = normals[i].normalized()
	# whichever way round the line runs, its top looks up
	if normals[first + (n / 2) * wide + 2].y < 0.0:
		for i in range(first, points.size()):
			normals[i] = -normals[i]
