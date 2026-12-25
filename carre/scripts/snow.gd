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
const NEAR := Vector2(30.0, 48.0)      # the fine mesh (m), at 0.25 m
const NEAR_BACK := 16.0                # of it behind the rider
const TILE := 48.0                     # the far snow's tiles, at 2 m

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform highp sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D shade : filter_linear, repeat_disable;
uniform sampler2D dents : filter_linear, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform highp vec2 origin;
uniform vec2 size;
uniform highp vec2 rider;
uniform highp vec4 near;            // the fine mesh's corner and size
uniform float span;
uniform float cell;
uniform bool fine;
varying highp vec3 at;
varying float dist;

highp float ground(highp vec2 p) {
	highp vec2 f = clamp(p - origin, vec2(0.0), size - 1.001);
	ivec2 i = ivec2(f);
	f -= vec2(i);
	highp float a = mix(texelFetch(heights, i, 0).r, texelFetch(heights, i + ivec2(1, 0), 0).r, f.x);
	highp float b = mix(texelFetch(heights, i + ivec2(0, 1), 0).r, texelFetch(heights, i + ivec2(1, 1), 0).r, f.x);
	return mix(a, b, f.y);
}

float seen(highp vec2 p) {
	vec2 d = abs(p - rider);
	return 1.0 - smoothstep(span * 0.42, span * 0.48, max(d.x, d.y));
}

float dent(highp vec2 p) {
	return texture(dents, p / span).r;
}

void vertex() {
	highp vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	highp float h = ground(w.xz);
	if (fine) {
		// the rim meets the 2 m tiles
		vec2 q = (w.xz - near.xy) / near.zw;
		float rim = smoothstep(0.0, 0.08, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
		highp vec2 c = floor(w.xz / 2.0) * 2.0;
		vec2 f = (w.xz - c) / 2.0;
		highp float coarse = mix(mix(ground(c), ground(c + vec2(2.0, 0.0)), f.x),
				mix(ground(c + vec2(0.0, 2.0)), ground(c + vec2(2.0, 2.0)), f.x), f.y);
		h = mix(coarse, h, rim);
		float o = 0.09;
		float d = (dent(w.xz + vec2(o, o)) + dent(w.xz + vec2(-o, o)) + dent(w.xz + vec2(o, -o)) + dent(w.xz + vec2(-o, -o))) * 0.25;
		h += d * seen(w.xz) * rim;
	}
	at = vec3(w.x, h, w.z);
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
	vec4 s = texture(shade, (at.xz - origin + 0.5) / size);
	vec2 g = s.rg;
	float cut = 0.0;
	float heap = 0.0;
	float v = seen(at.xz);
	if (v > 0.0) {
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
	// wind ripples and soft lumps, fading with distance; rougher where the snow was thrown
	float groomed = 1.0 - smoothstep(0.5, 4.0, s.b);
	float near_by = 1.0 - smoothstep(12.0, 75.0, dist);
	vec2 a1 = texture(grain, at.xz * vec2(0.055, 0.12)).rg - 0.5;
	vec2 a2 = texture(grain, at.zx * vec2(0.31, 0.27)).rg - 0.5;
	vec2 a3 = texture(grain, at.xz * vec2(0.017, 0.021)).rg - 0.5;
	g += (a3 * 0.26 + a1 * (0.10 + 0.20 * near_by)) * mix(1.0, 0.22, groomed) + a2 * (0.10 + 0.9 * heap) * near_by;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 snow = vec3(0.80, 0.835, 0.885);
	// the groomer's fine ribs along the lane, and its blue edge lines
	float ribs = 0.5 + 0.5 * sin(s.b * 6.2832 / 0.26);
	snow *= 1.0 - 0.075 * ribs * groomed * (1.0 - smoothstep(8.0, 26.0, dist)) * (1.0 - max(cut, heap));
	float edge = 1.0 - smoothstep(0.10, 0.18 + dist * 0.004, abs(s.b + 0.25));
	snow = mix(snow, vec3(0.20, 0.42, 0.86), edge * 0.8);
	snow = mix(snow, vec3(0.50, 0.66, 0.90), cut * 0.62);     // light goes blue inside a trench
	snow = mix(snow, vec3(0.88, 0.90, 0.93), heap * 0.8);
	snow = mix(snow, vec3(0.16, 0.38, 0.85), max(s.a, 0.0) * 0.75);     // blue dye on the lips
	float ledge = (1.0 - smoothstep(0.12, 0.22 + dist * 0.004, abs(s.b - LEDGE))) * clamp(-s.a * 1.5, 0.0, 1.0);
	snow = mix(snow, vec3(0.90, 0.30, 0.16), ledge * 0.85);   // red along the ledges you can jump over
	ALBEDO = snow;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}

void light() {
	// snow lets light through: the shade starts late and is blue
	float d = dot(NORMAL, LIGHT);
	float lit = clamp((d + 0.12) / 1.12, 0.0, 1.0);
	lit *= 1.25 - 0.45 * lit;                 // a bank square to the sun keeps its shape
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
}
"""

var course: Course
var _far_mat: ShaderMaterial
var _near_mat: ShaderMaterial
var _near: MeshInstance3D
var _dents := PackedFloat32Array()
var _bytes: Image
var _tex: ImageTexture
var _cell := Vector2i(1 << 30, 0)      # the map's middle, in cells
var _last := {}                        # rider -> where their trench ended
var _dirty := true
var _lumps := FastNoiseLite.new()


func setup(c: Course) -> void:
	course = c
	_lumps.seed = 3
	_lumps.frequency = 0.9
	var ht := ImageTexture.create_from_image(Image.create_from_data(c.nx, c.nz, false, Image.FORMAT_RF, c.heights.to_byte_array()))
	var st := ImageTexture.create_from_image(Image.create_from_data(c.nx, c.nz, false, Image.FORMAT_RGBAH, c.shade))
	_dents.resize(N * N)
	_bytes = Image.create_from_data(N, N, false, Image.FORMAT_RF, _dents.to_byte_array())
	_bytes.convert(Image.FORMAT_RH)
	_tex = ImageTexture.create_from_image(_bytes)
	var sh := Shader.new()
	sh.code = SHADER.replace("LEDGE", "%.2f" % (Course.RIM - 0.2))
	_far_mat = _material(sh, ht, st, false)
	_near_mat = _material(sh, ht, st, true)
	var tile := PlaneMesh.new()
	tile.size = Vector2(TILE, TILE)
	tile.subdivide_width = int(TILE / 2.0) - 1
	tile.subdivide_depth = int(TILE / 2.0) - 1
	for i in range(floori(c.x0 / TILE), ceili((c.x0 + c.nx) / TILE)):
		for j in range(floori(c.z0 / TILE), ceili((c.z0 + c.nz) / TILE)):
			var mi := MeshInstance3D.new()
			mi.mesh = tile
			mi.material_override = _far_mat
			mi.position = Vector3((i + 0.5) * TILE, 0, (j + 0.5) * TILE)
			var lo := INF
			var hi := -INF
			for a in 9:
				var y := c.height(mi.position.x + (a % 3 - 1) * TILE * 0.5, mi.position.z + (a / 3 - 1) * TILE * 0.5)
				lo = minf(lo, y)
				hi = maxf(hi, y)
			mi.custom_aabb = AABB(Vector3(-TILE * 0.5, lo - 12.0, -TILE * 0.5), Vector3(TILE, hi - lo + 24.0, TILE))
			add_child(mi)
	var fine := PlaneMesh.new()
	fine.size = NEAR
	fine.subdivide_width = int(NEAR.x * 4.0) - 1
	fine.subdivide_depth = int(NEAR.y * 4.0) - 1
	_near = MeshInstance3D.new()
	_near.mesh = fine
	_near.material_override = _near_mat
	_near.custom_aabb = AABB(Vector3(-20, -2000, -30), Vector3(40, 4000, 60))
	add_child(_near)


func _material(sh: Shader, ht: Texture2D, st: Texture2D, fine: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("heights", ht)
	m.set_shader_parameter("shade", st)
	m.set_shader_parameter("dents", _tex)
	m.set_shader_parameter("grain", _grain())
	m.set_shader_parameter("origin", Vector2(course.x0, course.z0))
	m.set_shader_parameter("size", Vector2(course.nx, course.nz))
	m.set_shader_parameter("span", SPAN)
	m.set_shader_parameter("cell", CELL)
	m.set_shader_parameter("fine", fine)
	return m


static var _grain_tex: ImageTexture


## A tiling field of soft slopes (red, green), made once.
static func _grain() -> ImageTexture:
	if _grain_tex:
		return _grain_tex
	# noise on a torus, so it tiles; kept in floats, or the slopes come out in stripes
	var f := FastNoiseLite.new()
	f.seed = 5
	f.frequency = 1.0
	f.fractal_octaves = 3
	const M := 256
	var h := PackedFloat32Array()
	h.resize(M * M)
	for y in M:
		var b := TAU * y / M
		for x in M:
			var a := TAU * x / M
			h[y * M + x] = f.get_noise_3d(cos(a) * 1.5 + 7.0, sin(a) * 1.5 + cos(b) * 1.5, sin(b) * 1.5 + 3.0)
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
	_dirty = true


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
			return
	if r.air:
		_last.erase(r)
		return
	var last: Vector2 = _last.get(r, here)
	if last.distance_to(here) > 3.0:
		last = here
	if last.distance_to(here) < CELL * 0.5:
		_last[r] = last
		return
	_trench(last, here, r)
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


func _trench(a: Vector2, b: Vector2, r: Rider) -> void:
	var out := -signf(r.side) if absf(r.side) > 0.5 else 1.0      # pushed right = turning right: outside is left
	var bite := clampf(absf(r.side) / Rider.GRIP, 0.0, 1.0)
	var slide := clampf(absf(r.slip) / 0.5, 0.0, 1.0)
	var pace := smoothstep(2.0, 12.0, r.speed)
	var depth := r.depth()
	var soft := smoothstep(0.14, 0.4, depth)
	var deep := depth * lerpf(0.45, 0.85, clampf(r.load * 0.5, 0.0, 1.0)) * (1.0 - 0.35 * slide * soft)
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
			var y := profile(o, half, deep, heap, soft, slide, tip)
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
	var c := Vector2(snappedf(at.x, 2.0), snappedf(at.z - NEAR.y * 0.5 + NEAR_BACK, 2.0))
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
