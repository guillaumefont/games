class_name Snow
extends Node3D
## The snow: the track's grid drawn by a shader, and a "dent map" the board presses into it.
##
## The dent map is a square of snow (`SPAN` m at `CELL` m) that travels with the rider: heights
## above or below the untouched surface, wrapped round like a tile so nothing is ever copied. Each
## step presses the board into it and heaps the pushed snow on the sides, more to the
## outside of a turn. A fine mesh round the rider (`_near`) moves with the dents; the light on them
## comes from the map itself, so the trace stays smooth.

const CELL := 0.05
const N := 512
const SPAN := CELL * N
const NEAR := Vector2(44.0, 44.0)      # the fine mesh (m), at 0.25 m
const NEAR_AHEAD := 7.0                # how far its middle lies ahead of the rider

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform highp sampler2D hmap : filter_nearest, repeat_disable;        // the mountain's height, 24 bits
uniform sampler2D lit_map : filter_linear_mipmap_anisotropic, repeat_disable;     // slopes, sun, sky
uniform sampler2D ground_map : filter_linear_mipmap_anisotropic, repeat_disable;  // rock, powder, groomed, ice
uniform highp vec2 m_origin;
uniform vec2 m_size;
uniform float m_low;
uniform highp sampler2D heights : filter_nearest, repeat_disable;     // the cross's own finer grid
uniform sampler2D shade : filter_linear, repeat_disable;
uniform sampler2D dents : filter_linear, repeat_enable;
uniform sampler2D tracks : filter_linear, repeat_enable;              // older lines, coarser and wider
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D woods : filter_linear, repeat_disable;     // where forest stands, 32 m
uniform vec3 woods_at;
uniform highp vec2 origin;
uniform vec2 size;
uniform highp vec2 rider;
uniform highp vec2 eye;
uniform highp vec4 near;            // the fine mesh's corner and size
uniform float span;
uniform float cell;
uniform float track_span;
uniform bool fine;
varying highp vec3 at;
varying float dist;
varying float sunny;

highp float mh(ivec2 i) {
	vec3 b = texelFetch(hmap, i, 0).rgb * 255.0;
	return dot(floor(b + 0.5), vec3(0.00390625, 1.0, 256.0));
}

// the mountain, as Mountain._wide: a quadratic spline over its 2 m cells
highp float wide(highp vec2 p) {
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

bool on_cross(highp vec2 p) {
	highp vec2 q = p - origin;
	return q.x > 2.0 && q.y > 2.0 && q.x < size.x - 3.0 && q.y < size.y - 3.0;
}

highp float ground(highp vec2 p) {
	if (!on_cross(p)) {
		return wide(p);
	}
	float past = texelFetch(shade, ivec2(p - origin + 0.5), 0).b;
	if (past > JOIN_B) {
		return wide(p);
	}
	highp vec2 f = p - origin;
	ivec2 i = ivec2(f);
	f -= vec2(i);
	highp float a = mix(texelFetch(heights, i, 0).r, texelFetch(heights, i + ivec2(1, 0), 0).r, f.x);
	highp float b = mix(texelFetch(heights, i + ivec2(0, 1), 0).r, texelFetch(heights, i + ivec2(1, 1), 0).r, f.x);
	highp float y = mix(a, b, f.y);
	return past < JOIN_A ? y : mix(y, wide(p), smoothstep(JOIN_A, JOIN_B, past));
}

float seen(highp vec2 p) {
	vec2 d = abs(p - rider);
	return 1.0 - smoothstep(span * 0.42, span * 0.48, max(d.x, d.y));
}

float dent(highp vec2 p) {
	return texture(dents, p / span).r;
}

void vertex() {
	highp vec3 w;
	if (fine) {
		w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		highp float h = ground(w.xz);
		// the rim meets the 2 m tiles
		vec2 q = (w.xz - near.xy) / near.zw;
		float rim = smoothstep(0.0, 0.08, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
		highp vec2 c = floor(w.xz / 2.0) * 2.0;
		vec2 f = (w.xz - c) / 2.0;
		if (rim < 1.0) {
			highp float coarse = mix(mix(ground(c), ground(c + vec2(2.0, 0.0)), f.x),
					mix(ground(c + vec2(0.0, 2.0)), ground(c + vec2(2.0, 2.0)), f.x), f.y);
			h = mix(coarse, h, rim);
		}
		float o = 0.09;
		float d = (dent(w.xz + vec2(o, o)) + dent(w.xz + vec2(-o, o)) + dent(w.xz + vec2(o, -o)) + dent(w.xz + vec2(-o, -o))) * 0.25;
		w.y = h + d * seen(w.xz) * rim;
	} else {
		// a block of 16 x 16 cells; towards its far edge every other line of points slides onto the next
		// one, so it has become the coarser block it touches there
		highp float c = MODEL_MATRIX[0].x;
		highp vec2 p = MODEL_MATRIX[3].xz + VERTEX.xz * c;
		float k = clamp((distance(p, eye) / (REACH * c * 0.5) - 0.72) / 0.24, 0.0, 1.0);
		p -= fract(VERTEX.xz * 0.5) * 2.0 * c * k;
		w = vec3(p.x, ground(p), p.y);
	}
	at = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	dist = length((VIEW_MATRIX * vec4(at, 1.0)).xyz);
}

void fragment() {
	if (!fine) {
		vec2 q = (at.xz - near.xy) / near.zw;
		if (min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)) > 0.012) {
			discard;
		}
	}
	vec2 muv = ((at.xz - m_origin) * 0.5 + 0.5) / m_size;
	vec4 lm = texture(lit_map, muv);
	vec4 gm = texture(ground_map, muv);
	vec2 e2 = lm.rg * 2.0 - 1.0;
	vec2 g = e2 / max(1.0 - abs(e2), 0.08);
	vec4 s = vec4(0.0, 0.0, 40.0, 0.0);
	if (on_cross(at.xz)) {
		s = texture(shade, (at.xz - origin + 0.5) / size);
		g = mix(s.rg, g, smoothstep(JOIN_A, JOIN_B, s.b));
	}
	float steep = length(g);
	float near_by = 1.0 - smoothstep(12.0, 75.0, dist);
	vec2 a1 = texture(grain, at.xz * vec2(0.075, 0.10)).rg - 0.5;
	vec2 a2 = texture(grain, at.zx * vec2(0.31, 0.27)).rg - 0.5;
	vec2 a3 = texture(grain, at.xz * vec2(0.017, 0.021)).rg - 0.5;
	vec2 a4 = texture(grain, at.zx * vec2(0.0043, 0.0051)).rg - 0.5;

	// bare rock: its edge broken up by the noise, snow holding on its ledges
	vec2 wall = vec2(at.x * 0.8 + at.z * 0.6, at.y);
	vec2 r1 = texture(grain, wall * vec2(0.021, 0.047)).rg - 0.5;
	vec2 r2 = texture(grain, wall.yx * vec2(0.17, 0.09)).rg - 0.5;
	float layer = texture(grain, vec2(at.y * 0.031 + r1.x * 0.05, wall.x * 0.0021)).g - 0.5;
	float rock = smoothstep(0.40, mix(0.66, 0.56, smoothstep(8.0, 60.0, dist)), gm.r + ((a3.x + r1.x) * 0.5 + a1.y * 0.35 + layer * 0.55) * mix(1.0, 0.45, smoothstep(500.0, 2200.0, dist))) * step(0.03, gm.r);

	float cut = 0.0;
	float heap = 0.0;
	float v = seen(at.xz);
	if (fine && v > 0.0) {
		float e = cell;
		float l = dent(at.xz - vec2(e, 0.0));
		float r = dent(at.xz + vec2(e, 0.0));
		float t = dent(at.xz - vec2(0.0, e));
		float b = dent(at.xz + vec2(0.0, e));
		g += vec2(r - l, b - t) / (2.0 * e) * v;
		float mid = (l + r + t + b) * 0.25 * v;
		cut = clamp(-mid * mix(8.0, 3.4, clamp(-mid * 5.0, 0.0, 1.0)), 0.0, 1.0);
		heap = clamp(mid * 7.0, 0.0, 1.0);
	}
	vec2 rd = abs(at.xz - rider);
	float old = (1.0 - v) * (1.0 - smoothstep(track_span * 0.38, track_span * 0.47, max(rd.x, rd.y)));
	if (old > 0.0) {
		vec2 tuv = at.xz / track_span;
		float e = 0.7 / 1024.0;
		float l = texture(tracks, tuv - vec2(e, 0.0)).r;
		float r = texture(tracks, tuv + vec2(e, 0.0)).r;
		float t = texture(tracks, tuv - vec2(0.0, e)).r;
		float b = texture(tracks, tuv + vec2(0.0, e)).r;
		g += vec2(r - l, b - t) * 2.6 * old;
		float mid = (l + r + t + b) * 0.25 - TRACK_ZERO;
		cut = max(cut, clamp(-mid * 3.2, 0.0, 1.0) * old);
	}

	float lane = 1.0 - smoothstep(0.5, 4.0, s.b);
	float groomed = max(lane, gm.b);
	float lake = smoothstep(0.84, 0.95, gm.a);
	float ice = gm.a * (1.0 - lake);
	// wind ripples and soft lumps, fading with distance; rougher where the snow was thrown
	g += ((a4 * 0.15 + a3 * 0.13) + a1 * (0.02 + 0.06 * near_by)) * mix(1.0, 0.18, max(groomed, lake)) + a2 * (0.10 + 0.9 * heap) * near_by;
	g += (r1 * 1.1 + r2 * (1.0 - smoothstep(40.0, 260.0, dist))) * rock * mix(0.45, 1.0, smoothstep(8.0, 45.0, dist));
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	vec3 snow = vec3(0.83, 0.835, 0.85);
	// the groomer's fine ribs: along the cross's lane, and down the slope on the runs
	float ribs = 0.5 + 0.5 * sin(s.b * 6.2832 / 0.26);
	snow *= 1.0 - 0.075 * ribs * lane * (1.0 - smoothstep(8.0, 26.0, dist)) * (1.0 - max(cut, heap));
	vec2 fall = steep > 0.02 ? normalize(e2 + 1e-5) : vec2(0.0, 1.0);
	float comb_at = dot(at.xz, vec2(0.966, 0.259)) / 0.13;
	float comb = 0.5 + 0.5 * sin(comb_at * 6.2832);
	snow *= 1.0 - 0.055 * comb * gm.b * (1.0 - lane) * (1.0 - smoothstep(0.08, 0.30, fwidth(comb_at))) * (1.0 - max(cut, heap));
	snow *= 1.0 - 0.01 * groomed;
	float edge = 1.0 - smoothstep(0.10, 0.18 + dist * 0.004, abs(s.b + 0.25));
	snow = mix(snow, vec3(0.20, 0.42, 0.86), edge * 0.8);
	snow = mix(snow, vec3(0.56, 0.69, 0.90), cut * mix(0.62, 0.42, gm.g));     // light goes blue inside a trench
	snow = mix(snow, vec3(0.88, 0.90, 0.93), heap * 0.8);
	snow = mix(snow, vec3(0.16, 0.38, 0.85), max(s.a, 0.0) * 0.75);     // blue dye on the lips
	float ledge = (1.0 - smoothstep(0.12, 0.22 + dist * 0.004, abs(s.b - LEDGE))) * clamp(-s.a * 1.5, 0.0, 1.0);
	snow = mix(snow, vec3(0.90, 0.30, 0.16), ledge * 0.85);   // red along the ledges you can jump over
	snow = mix(snow, vec3(0.70, 0.79, 0.90), ice * 0.55);     // wind-scoured, hard and blue
	float crack = smoothstep(0.20, 0.0, abs(a3.x * 1.0 + a1.y * 0.12)) * 0.5;
	vec3 pond = mix(vec3(0.33, 0.50, 0.62), vec3(0.62, 0.74, 0.82), crack);
	snow = mix(snow, pond, lake * smoothstep(-0.16, 0.10, a3.y + a4.x * 1.4) * (1.0 - heap));
	vec3 stone = mix(vec3(0.235, 0.215, 0.215), vec3(0.42, 0.375, 0.34), clamp(0.5 + layer * 1.6 + r2.x * 0.8, 0.0, 1.0));
	stone = mix(stone, vec3(0.50, 0.42, 0.33), smoothstep(0.05, 0.3, r1.y) * 0.35);
	// across the valley a wood is dark ground between the trees
	float forest = smoothstep(0.25, 0.75, texture(woods, (at.xz - woods_at.xy) / woods_at.z).r + a3.x * 0.5);
	snow = mix(snow, vec3(0.20, 0.31, 0.33), forest * 0.72 * smoothstep(500.0, 1500.0, dist) * (1.0 - groomed));
	ALBEDO = mix(snow, stone, rock);
	ROUGHNESS = mix(0.9, 0.35, max(lake, ice * 0.6));
	SPECULAR = mix(0.25, 0.5, lake);
	// the far shadows and the open sky were worked out beforehand
	sunny = lm.b * (1.0 - 0.45 * rock * smoothstep(0.1, -0.25, r2.y + r1.y));
	// the sky lights what leans back to it more than what faces the slope opposite
	AO = mix(lm.a, 1.0, 0.12) * clamp(0.62 + 0.42 * dot(n, vec3(0.45, 0.80, 0.40)), 0.45, 1.1);
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	// snow lets light through: the shade starts late and is blue
	float d = dot(NORMAL, LIGHT);
	float l = clamp((d + 0.12) / 1.12, 0.0, 1.0);
	l *= 1.25 - 0.45 * l;                 // a bank square to the sun keeps its shape
	DIFFUSE_LIGHT += l * ATTENUATION * sunny * LIGHT_COLOR * 0.84 / PI;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), 120.0) * smoothstep(0.8, 0.3, ROUGHNESS) * 0.7 * ATTENUATION * sunny * LIGHT_COLOR;
}
"""

const REACH := 230.0                   # the finest blocks (2 m cells) go this far, each coarser size twice as far
const BLOCK := 32.0
const LEVELS := 5
const TIP := 0.8                       # a line in the snow starts and ends in a point this long

var mountain: Mountain
var trail: Trail
var _mesh: ArrayMesh
var _pool: Array[RID] = []             # one instance per block on screen, reused from frame to frame
var _holds: Array[Vector3] = []        # where each of them stands: x, size of a cell, z
var _shown := 0
var _bounds: Array[PackedVector2Array] = []      # lowest and highest of every block, per level
var _planes: Array[Plane] = []
var _from := Vector2.ZERO
var ahead := Vector2(0, -1)            # the way the camera looks: the fine mesh lies mostly there
var course: Course
var _far_mat: ShaderMaterial
var _near_mat: ShaderMaterial
var _near: MeshInstance3D
var _dents := PackedFloat32Array()
var _bytes: Image
var _tex: ImageTexture
var _cell := Vector2i(1 << 30, 0)      # the map's middle, in cells
var _last := {}                        # rider -> where their trench ended
var _way := {}                         # rider -> which way it was going, none before its first piece
var _dirty := true
var _lumps := FastNoiseLite.new()


func setup(c: Course, m: Mountain) -> void:
	course = c
	mountain = m
	_lumps.seed = 3
	_lumps.frequency = 0.9
	trail = Trail.new()
	add_child(trail)
	var ht := ImageTexture.create_from_image(Image.create_from_data(c.nx, c.nz, false, Image.FORMAT_RF, c.heights.to_byte_array()))
	var st := ImageTexture.create_from_image(Image.create_from_data(c.nx, c.nz, false, Image.FORMAT_RGBAH, c.shade))
	_dents.resize(N * N)
	_bytes = Image.create_from_data(N, N, false, Image.FORMAT_RF, _dents.to_byte_array())
	_bytes.convert(Image.FORMAT_RH)
	_tex = ImageTexture.create_from_image(_bytes)
	var sh := Shader.new()
	sh.code = SHADER.replace("LEDGE", "%.2f" % (Course.RIM - 0.2)).replace("JOIN_A", "%.1f" % Mountain.JOIN.x).replace("JOIN_B", "%.1f" % Mountain.JOIN.y) \
		.replace("REACH", "%.1f" % REACH).replace("TRACK_ZERO", "%.3f" % Trail.ZERO)
	var lit := m.light_map
	lit.generate_mipmaps()
	var gr := m.ground_map
	gr.generate_mipmaps()
	var maps := {"heights": ht, "shade": st, "hmap": ImageTexture.create_from_image(m.height_map),
		"lit_map": ImageTexture.create_from_image(lit), "ground_map": ImageTexture.create_from_image(gr)}
	_far_mat = _material(sh, maps, false)
	_near_mat = _material(sh, maps, true)
	_make_blocks()
	var fine := PlaneMesh.new()
	fine.size = NEAR
	fine.subdivide_width = int(NEAR.x * 4.0) - 1
	fine.subdivide_depth = int(NEAR.y * 4.0) - 1
	_near = MeshInstance3D.new()
	_near.mesh = fine
	_near.material_override = _near_mat
	_near.custom_aabb = AABB(Vector3(-NEAR.x, -2000, -NEAR.y), Vector3(NEAR.x * 2, 4000, NEAR.y * 2))
	_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_near)


## The mountain is drawn in blocks of 16 x 16 cells, from 2 m cells near the camera to 32 m ones far off:
## one mesh, moved about, the shader lifts it to the ground. Each block is an instance of its own and not
## an entry in a MultiMesh: on Guillaume's phone a MultiMesh filled anew every frame kept showing its first
## contents, so the ground was missing wherever the first view had not looked.
func _make_blocks() -> void:
	var place := PackedVector3Array()
	var index := PackedInt32Array()
	for j in 17:
		for i in 17:
			place.append(Vector3(i, 0, j))
	for j in 16:
		for i in 16:
			var k := j * 17 + i
			index.append_array([k, k + 1, k + 17, k + 1, k + 18, k + 17])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = place
	a[Mesh.ARRAY_INDEX] = index
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_mesh.surface_set_material(0, _far_mat)
	var f := FileAccess.get_file_as_bytes(Mountain.DIR + "bounds.bin").to_float32_array()
	var w := mountain.size.x / 16
	var d := mountain.size.y / 16
	var here := PackedVector2Array()
	for i in w * d:
		here.append(Vector2(f[i * 2] - 2.0, f[i * 2 + 1] + 2.0))
	_bounds.append(here)
	for l in range(1, LEVELS):
		var up := PackedVector2Array()
		for j in range(0, d, 2):
			for i in range(0, w, 2):
				var q := Vector2(INF, -INF)
				for k in [j * w + i, j * w + i + 1, (j + 1) * w + i, (j + 1) * w + i + 1]:
					q = Vector2(minf(q.x, here[k].x), maxf(q.y, here[k].y))
				up.append(q)
		w /= 2
		d /= 2
		_bounds.append(up)
		here = up


func _exit_tree() -> void:
	for r in _pool:
		RenderingServer.free_rid(r)
	_pool.clear()
	_holds.clear()
	_shown = 0


## Chooses the blocks for this camera.
func look(cam: Camera3D) -> void:
	_from = Vector2(cam.global_position.x, cam.global_position.z)
	_planes = cam.get_frustum()
	var before := _shown
	_shown = 0
	var w := mountain.size.x / 16 >> (LEVELS - 1)
	var d := mountain.size.y / 16 >> (LEVELS - 1)
	for j in d:
		for i in w:
			_choose(LEVELS - 1, i, j)
	for i in range(_shown, before):
		RenderingServer.instance_set_visible(_pool[i], false)
	for i in range(before, _shown):
		RenderingServer.instance_set_visible(_pool[i], true)
	for m in [_near_mat, _far_mat]:
		m.set_shader_parameter("eye", _from)


func _choose(level: int, i: int, j: int) -> void:
	var s := BLOCK * (1 << level)
	var x := mountain.origin.x + i * s
	var z := mountain.origin.y + j * s
	var y: Vector2 = _bounds[level][j * (mountain.size.x / 16 >> level) + i]
	for p in _planes:                    # wholly outside one side of the view?
		var n := p.normal
		if n.x * (x if n.x > 0.0 else x + s) + n.y * (y.x if n.y > 0.0 else y.y) + n.z * (z if n.z > 0.0 else z + s) > p.d:
			return
	if level > 0:
		var dx := maxf(maxf(x - _from.x, _from.x - x - s), 0.0)
		var dz := maxf(maxf(z - _from.y, _from.y - z - s), 0.0)
		var r := REACH * (1 << (level - 1))
		if dx * dx + dz * dz < r * r:
			for k in 4:
				_choose(level - 1, i * 2 + (k & 1), j * 2 + (k >> 1))
			return
	var c := s / 16.0
	if _shown == _pool.size():
		var r := RenderingServer.instance_create2(_mesh.get_rid(), get_world_3d().scenario)
		RenderingServer.instance_set_custom_aabb(r, AABB(Vector3(0, -3000, 0), Vector3(16, 6000, 16)))
		RenderingServer.instance_geometry_set_cast_shadows_setting(r, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		RenderingServer.instance_set_visible(r, false)
		_pool.append(r)
		_holds.append(Vector3.INF)
	var here := Vector3(x, c, z)
	if _holds[_shown] != here:
		_holds[_shown] = here
		RenderingServer.instance_set_transform(_pool[_shown], Transform3D(Basis.from_scale(Vector3(c, 1.0, c)), Vector3(x, 0, z)))
	_shown += 1


## Is this place on the mountain in one of the blocks being drawn?
func covers(x: float, z: float) -> bool:
	for i in _shown:
		var b := _holds[i]
		if x >= b.x and z >= b.z and x <= b.x + 16.0 * b.y and z <= b.z + 16.0 * b.y:
			return true
	return false


func _material(sh: Shader, maps: Dictionary, fine: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in maps:
		m.set_shader_parameter(k, maps[k])
	m.set_shader_parameter("m_origin", mountain.origin)
	m.set_shader_parameter("m_size", Vector2(mountain.size))
	m.set_shader_parameter("m_low", mountain.low)
	m.set_shader_parameter("woods", _woods(mountain))
	var far: Dictionary = mountain.info.far
	m.set_shader_parameter("woods_at", Vector3(far.x0 - far.cell * 0.5, far.z0 - far.cell * 0.5, far.n * far.cell))
	m.set_shader_parameter("tracks", trail.get_texture())
	m.set_shader_parameter("track_span", Trail.SPAN)
	m.set_shader_parameter("dents", _tex)
	m.set_shader_parameter("grain", _grain())
	m.set_shader_parameter("origin", Vector2(course.x0, course.z0))
	m.set_shader_parameter("size", Vector2(course.nx, course.nz))
	m.set_shader_parameter("span", SPAN)
	m.set_shader_parameter("cell", CELL)
	m.set_shader_parameter("fine", fine)
	return m


static var _woods_tex: ImageTexture


## How thick the forest stands, 32 m a dot: the real trees on the mountain, the painted woods beyond.
static func _woods(m: Mountain) -> ImageTexture:
	if _woods_tex == null:
		var b := FileAccess.get_file_as_bytes(Mountain.DIR + "far.bin")
		var n := int(sqrt(b.size() / 4))
		var out := PackedByteArray()
		out.resize(n * n)
		for i in n * n:
			var p := Vector2(m.info.far.x0 + (i % n) * 32.0, m.info.far.z0 + (i / n) * 32.0)
			out[i] = 0 if m.inside(p.x, p.y, 0.0) else b[i * 4 + 2]
		for i in range(0, m.firs.size(), 3):
			var k := roundi((m.firs[i + 1] - m.info.far.z0) / 32.0) * n + roundi((m.firs[i] - m.info.far.x0) / 32.0)
			out[k] = mini(out[k] + 13, 255)
		_woods_tex = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_R8, out))
	return _woods_tex


static var _grain_tex: ImageTexture


## A tiling field of soft slopes (red, green), made once.
static func _grain() -> ImageTexture:
	if _grain_tex:
		return _grain_tex
	# the noise laid over itself one tile on, so it tiles; kept in floats, or the slopes come out in stripes
	var f := FastNoiseLite.new()
	f.seed = 5
	f.frequency = 0.036
	f.fractal_octaves = 3
	const M := 256
	var h := PackedFloat32Array()
	h.resize(M * M)
	for y in M:
		var b := smoothstep(0.0, 1.0, float(y) / M)
		for x in M:
			var a := smoothstep(0.0, 1.0, float(x) / M)
			var w := [(1.0 - a) * (1.0 - b), a * (1.0 - b), (1.0 - a) * b, a * b]
			var sum := 0.0
			for k in 4:
				sum += f.get_noise_2d(x - M * (k & 1), y - M * (k >> 1)) * w[k]
			h[y * M + x] = sum / sqrt(w[0] * w[0] + w[1] * w[1] + w[2] * w[2] + w[3] * w[3])
	var data := PackedByteArray()
	data.resize(M * M * 4)
	for y in M:
		for x in M:
			var c := h[y * M + x]
			data.encode_half((y * M + x) * 4, 0.5 + clampf((h[y * M + (x + 1) % M] - c) * 14.0, -0.5, 0.5))
			data.encode_half((y * M + x) * 4 + 2, 0.5 + clampf((h[((y + 1) % M) * M + x] - c) * 14.0, -0.5, 0.5))
	var out := Image.create_from_data(M, M, false, Image.FORMAT_RGH, data)
	out.generate_mipmaps()
	_grain_tex = ImageTexture.create_from_image(out)
	return _grain_tex


func reset() -> void:
	_dents.fill(0.0)
	_cell = Vector2i(1 << 30, 0)
	_last.clear()
	_way.clear()
	_dirty = true
	if trail:
		trail.wipe()


## Depth pressed at a point (m, down is negative): for tests.
func dent_at(x: float, z: float) -> float:
	return _dents[posmod(floori(z / CELL), N) * N + posmod(floori(x / CELL), N)]


## One physics step: move the map with the rider and press the board in. The map stays round `eye`
## (the player); others only leave their mark while they are on it.
func press(r: Rider, eye: Rider = null) -> void:
	var here := Vector2(r.pos.x, r.pos.z)
	if eye == null:
		_follow(Vector2i(floori(here.x / CELL), floori(here.y / CELL)))
	else:
		var far := maxf(absf(r.pos.x - eye.pos.x), absf(r.pos.z - eye.pos.z))
		if far > SPAN * 0.5 - 2.0:
			_last.erase(r)
			_way.erase(r)
			return
	if r.air:
		if _last.has(r) and _way.has(r):
			_trench(_last[r], _last[r] + _way[r] * TIP, r, true)
		_last.erase(r)
		_way.erase(r)
		return
	var last: Vector2 = _last.get(r, here)
	if last.distance_to(here) > 3.0:
		last = here
	if last.distance_to(here) < CELL * 0.5:
		_last[r] = last
		return
	var way := (here - last).normalized()
	if not _way.has(r):
		_trench(last, last - way * TIP, r, true)
	_way[r] = way
	_trench(last, here, r)
	trail.line(r, here)
	_last[r] = here


func _follow(c: Vector2i) -> void:
	if _cell.x == 1 << 30 or absi(c.x - _cell.x) >= N or absi(c.y - _cell.y) >= N:
		_dents.fill(0.0)
		_cell = c
		_dirty = true
		return
	if c != _cell:
		_dirty = true          # also in the air, or old trenches show up ahead
	# the cells that come in at one edge are the ones that went out at the other: fresh snow
	var step := Vector2i(signi(c.x - _cell.x), signi(c.y - _cell.y))
	while _cell.x != c.x:
		_cell.x += step.x
		var col := posmod(_cell.x + step.x * N / 2, N)
		for j in N:
			_dents[j * N + col] = 0.0
	while _cell.y != c.y:
		_cell.y += step.y
		var row := posmod(_cell.y + step.y * N / 2, N) * N
		for i in N:
			_dents[row + i] = 0.0


## The snow's cross-section behind the board at `o` metres outwards (the outside of the turn is +).
## On the lane's thin layer an arc draws one clean line, cut by the edge (`tip` 0 flat .. 1 on edge);
## a flat board leaves a faint wide print and a slide scrapes a band. In deep snow (`soft` 1) it is a
## single trench.
static func profile(o: float, half: float, deep: float, heap: float, soft: float, slide: float, tip: float) -> float:
	var a := absf(o)
	if a >= half:
		var w := 0.10 + heap * lerpf(1.6, 1.1, soft) + 0.2 * soft
		var q := (a - half) / w
		return heap * sin(PI * pow(q, 0.7)) * (1.0 if o > 0.0 else 0.4) if q < 1.0 else 0.0
	var trench := -deep * smoothstep(half, half * (0.7 if o < 0.0 else 0.35), a)
	# steep on the inside of the turn, where the edge stands, a ramp on the outside
	var line := 1.0 - (-o / 0.11 if o < 0.0 else o / lerpf(0.15, 0.19, tip))
	var print_ := smoothstep(half, half - 0.05, a) * 0.32
	var lines := -deep * maxf(smoothstep(0.0, 0.85, line) * tip, print_ * (1.0 - 0.6 * tip))
	var band := -deep * 0.75 * smoothstep(half, half - 0.1, a)
	return lerpf(lerpf(lines, band, slide), trench, soft)


## Presses the board in from `a` to `b`; the piece that `ends` a line narrows to nothing at `b`.
func _trench(a: Vector2, b: Vector2, r: Rider, ends := false) -> void:
	var out := -signf(r.side) if absf(r.side) > 0.5 else 1.0      # pushed right = turning right: outside is left
	var bite := clampf(absf(r.side) / Rider.GRIP, 0.0, 1.0)
	var slide := clampf(absf(r.slip) / 0.5, 0.0, 1.0)
	var pace := smoothstep(2.0, 12.0, r.speed)
	var depth := r.depth()
	var soft := smoothstep(0.14, 0.4, depth)
	var deep := depth * lerpf(0.45, 0.85, clampf(r.load * 0.5, 0.0, 1.0)) * (1.0 - 0.35 * slide * soft) * lerpf(1.0, 0.62, soft)
	var tip := smoothstep(0.08, 0.4, bite)
	deep *= lerpf(1.0 + 0.35 * tip, 1.0, soft)
	var half := lerpf(0.19, 0.27, soft) + 0.10 * bite * soft + 0.62 * slide
	var heap := (0.07 + 0.17 * bite + 0.12 * slide) * lerpf(0.5, 1.0, pace) * lerpf(0.26, 1.0, soft)
	if r.down > 0.0:
		half = 0.8
		heap = lerpf(0.06, 0.25, soft)
		slide = 1.0
	var t := b - a
	var len := t.length()
	t /= len
	var right := Vector2(-t.y, t.x)                # x right, y = z (down the hill is -z)
	var reach := half + 0.3 + heap * 1.6 + CELL * 2.0
	var lo := a.min(b) - Vector2(reach, reach)
	var hi := a.max(b) + Vector2(reach, reach)
	for j in range(floori(lo.y / CELL), ceili(hi.y / CELL)):
		var z := (j + 0.5) * CELL
		var row := posmod(j, N) * N
		for i in range(floori(lo.x / CELL), ceili(hi.x / CELL)):
			var x := (i + 0.5) * CELL
			var dx := x - a.x
			var dz := z - a.y
			var along := dx * t.x + dz * t.y
			if along < -CELL or along > len:
				continue
			var o := (dx * right.x + dz * right.y) * out
			if absf(o) > reach:
				continue
			var k_end := 1.0
			if ends:
				k_end = sqrt(maxf(1.0 - pow(maxf(along, 0.0) / len, 2.0), 0.0))
				if k_end < 0.05:
					continue
			var y := profile(o / k_end, half, deep, heap, soft, slide, tip) * k_end
			if y == 0.0:
				continue
			var k := row + posmod(i, N)
			var old := _dents[k]
			if y < 0.0:
				if y < old:
					_dents[k] = y
			else:
				y *= 0.75 + 0.6 * _lumps.get_noise_2d(x * 1.6, z * 1.6)      # thrown snow is lumpy
				if old < -0.03:
					y = old * 0.6 + y * 0.5                      # spills into an older trench
				if y > old:
					_dents[k] = y
	_dirty = true


## Once per drawn frame.
func draw(at: Vector3) -> void:
	var c := Vector2(snappedf(at.x + ahead.x * NEAR_AHEAD, 2.0), snappedf(at.z + ahead.y * NEAR_AHEAD, 2.0))
	trail.draw_new(Vector2(at.x, at.z))
	_near.position = Vector3(c.x, 0, c.y)
	var rect := Vector4(c.x - NEAR.x * 0.5, c.y - NEAR.y * 0.5, NEAR.x, NEAR.y)
	for m in [_near_mat, _far_mat]:
		m.set_shader_parameter("near", rect)
		m.set_shader_parameter("rider", Vector2(at.x, at.z))
	if _dirty:
		_dirty = false
		_bytes = Image.create_from_data(N, N, false, Image.FORMAT_RF, _dents.to_byte_array())
		_bytes.convert(Image.FORMAT_RH)
		_tex.update(_bytes)
