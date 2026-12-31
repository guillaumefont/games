class_name RiderBody
extends Node3D
## The rider, life size, on a snowboard, or on skis (`wear`): one skinned mesh of a person in race kit (padded trousers,
## jacket, a bib with their number, helmet and goggles) standing sideways on the board, left foot in
## front (`goofy`: the right). The mesh is made by `tools/rider_mesh.py` in the stance that `joints`
## gives at REST, into `assets/rider.bin`.
##
## `pose` reads the Rider each frame: a right turn is on the toes (hips and chest over the snow, a hand
## near it), a left turn on the heels (sitting back over the edge), the head always looks down the
## course. In the air they pull the board up under them; on a big one a hand goes down and holds it (the back
## hand on the toes' edge, or the front hand behind the heels), until the legs reach for the landing.
##
## The rig's axes: x to the rider's left hand side of the track, y up, z along the board.

const FILE := "res://assets/rider.bin"
const LODS := "res://assets/rider_lods.bin"
const BONES := ["pelvis", "torso", "head", "thigh_f", "thigh_b", "shin_f", "shin_b", "foot_f", "foot_b",
	"upper_f", "upper_b", "fore_f", "fore_b", "hand_f", "hand_b"]

const BOARD_TIP := Color("f7e04b")
const HELMETS := [Color("f4f5f7"), Color("23272e"), Color("f4f5f7"), Color("23272e")]
const JACKETS := [Color("2c3445"), Color("cfd4da"), Color("414b56"), Color("dad6cd")]
const PANTS := [Color("343b46"), Color("3a3f45"), Color("2f3a4a"), Color("474239")]

const THIGH := 0.44
const SHIN := 0.45
const SPINE := 0.5
const UPPER_ARM := 0.29
const FOREARM := 0.27
const STANCE := 0.27          # half the distance between the feet (m)
const ANKLE_Y := 0.17
const HALF_BOARD := 0.13      # half its width
const OPEN := 0.75            # how far the chest turns from sideways towards the nose (rad)
const FEET := [0.42, 0.10]    # and the feet: racers point both a little forward

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 bib : source_color;
uniform vec3 jacket : source_color;
uniform vec3 pants : source_color;
uniform vec3 helmet : source_color;
uniform sampler2D digits : filter_linear, repeat_disable;
uniform float number;
uniform float flip = 1.0;                 // -1 on a goofy rider, whose body is mirrored: the number is not
uniform float sunlit = 1.0;           // how much of the sun gets to them
uniform float flutter;              // how hard the wind pulls at the cloth
varying vec3 at;                    // the place on the body part, as it was made
varying float part;                 // what it belongs to
varying float shade;

void vertex() {
	at = vec3(UV, UV2.x);
	part = floor(COLOR.r * 15.0 + 0.5);
	shade = COLOR.g;
	if (part < 1.5) {
		VERTEX += NORMAL * sin(at.y * 23.0 + at.x * 17.0 + TIME * 31.0) * 0.005 * flutter;
	}
}

float line(float d, float w) { float e = fwidth(d) + 0.0005; return 1.0 - smoothstep(w - e, w + e, abs(d)); }
float below(float d) { float e = fwidth(d) + 0.0005; return 1.0 - smoothstep(-e, e, d); }

void fragment() {
	vec3 c = vec3(0.5);
	float rough = 0.85;
	float metal = 0.0;
	float p = floor(part + 0.5);
	if (p < 0.5) {                  // jacket, and the bib over it: at is in the chest's frame
		c = jacket;
		float body = UV2.y;           // 1 on the trunk, 0 on the sleeves
		float open = max(abs(at.x) - 0.168 + 0.05 * smoothstep(0.30, 0.46, at.y), at.y - 0.525);
		float vest = below(max(open, 0.03 - at.y)) * smoothstep(0.55, 0.65, body);
		vec3 b = bib;
		// the number, front and back
		float side = at.z > 0.0 ? 1.0 : -1.0;
		vec2 q = vec2(at.x * side * flip / 0.20 + 0.5, (0.44 - at.y) / 0.29);
		if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
			float ink = textureLod(digits, vec2((number + q.x) / 4.0, q.y), 0.0).r;
			b = mix(b, vec3(0.97), smoothstep(0.42, 0.58, ink));
		}
		b = mix(b, vec3(0.97), line(at.y - 0.055, 0.010));
		c = mix(c, b, vest);
		c = mix(c, c * 0.45, line(at.x, 0.005) * (1.0 - vest) * step(0.0, at.z) * step(0.5, body));
		c = mix(c, bib, line(at.y + 0.16, 0.016) * (1.0 - step(0.5, body)));      // a band round each sleeve
	} else if (p < 1.5) {           // trousers, in the frame of thigh or shin
		c = pants;
		c = mix(c, bib, line(at.z, 0.012) * step(0.0, at.x * UV2.y) * 0.9);
	} else if (p < 2.5) {           // boots
		c = mix(vec3(0.075, 0.08, 0.09), vec3(0.50, 0.52, 0.55), below(at.y + 0.075));
		c = mix(c, vec3(0.62), line(fract(at.y * 22.0) - 0.5, 0.12) * step(0.03, at.z) * step(-0.05, at.y));
		rough = 0.6;
	} else if (p < 3.5) {           // gloves
		c = mix(vec3(0.05, 0.055, 0.065), bib, below(at.y + 0.005) * 0.8);
	} else if (p < 4.5) {           // helmet, in the head's frame
		c = helmet;
		c = mix(c, bib, below(abs(at.x) - 0.022) * step(0.02, at.y));
		c *= 1.0 - 0.75 * below(abs(abs(at.x) - 0.055) - 0.009) * step(0.075, at.y) * below(abs(at.z + 0.01) - 0.055);     // vents
		c = mix(c, vec3(0.05), line(at.y - 0.005 + 0.10 * at.z, 0.017) * step(at.z, 0.07));     // the goggles' strap
		rough = 0.28;
	} else if (p < 5.5) {           // goggles: frame and lens
		float lens = below(length(vec2(at.x / 0.086, (at.y - 0.008) / 0.040)) - 1.0);
		c = mix(vec3(0.06), mix(vec3(0.95, 0.36, 0.10), vec3(0.35, 0.12, 0.42), smoothstep(-0.03, 0.045, at.y)), lens);
		rough = mix(0.6, 0.08, lens);
		metal = 0.35 * lens;
	} else if (p < 6.5) {           // face, with a neck warmer up to the mouth
		c = mix(vec3(0.80, 0.56, 0.44), vec3(0.07, 0.08, 0.10), below(at.y + 0.082));
		c = mix(c, vec3(0.60, 0.33, 0.29), line(at.y + 0.073, 0.004) * step(abs(at.x), 0.022) * step(0.06, at.z));
	} else {                        // bindings
		c = vec3(0.055, 0.06, 0.07);
		rough = 0.45;
	}
	c *= mix(0.42, 1.0, shade);
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	// light thrown back up by the snow
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = c * vec3(0.62, 0.74, 0.95) * (0.10 + 0.20 * clamp(-up.y * 0.7 + 0.3, 0.0, 1.0)) * shade;
}
void light() {          // in the shade of a hill or a wood the sun does not reach the rider either
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * sunlit * LIGHT_COLOR / PI;
}
"""

var seat := 0                             # which number and colours; set before it enters the tree
var jacket_color := Color("f2992b")       # the bib's
var board_color := Color("1fa7a0")

var goofy := false                        # right foot in front: the same rider, mirrored

var kit := Rider.BOARD
var folded := false                       # the wing, whatever the speed: on a lift
var _skis: Array[MeshInstance3D] = []     # the left and the right one,
var _poles: Array[MeshInstance3D] = []
var _wing: Wing
var _soar := 0.0                          # 0 on the snow .. 1 hanging under the wing

static var _mesh: ArrayMesh
static var _skin: Skin
static var _digits: ImageTexture
static var _shader: Shader

var _top: MeshInstance3D       # the board
var _rig: Node3D              # everything; rolls into the turn
var _sides: Node3D            # in it, turned round for a goofy rider
var _bones: Skeleton3D
var _mat: ShaderMaterial
var _squash := 0.0            # a landing's sink, fading
var _spring := 0.0            # a jump's stretch, fading
var _tuck := 0.0              # the board pulled up in the air
var _twist := 0.0             # the board swung round under the body to push along the flat (rad)
var _work := 0.0              # and how much of that movement there is
var _grab := 0.0              # a hand on the board
var _heel := false            # which
var _up := Vector3.UP
var _lean := 0.0
var _lean_v := 0.0
var _crouch := 0.0
var _fell := 0.0             # s since a fall
var _falls := 0              # the last fall it knows of
var _lost := []               # skis and poles that have come off: [mesh, place, turning, speed (m/s), spin (rad/s), at rest]
var _worn: Array[Transform3D] = [Transform3D(), Transform3D(), Transform3D(), Transform3D()]      # where they belong: skis, poles
var _rising := 1.0            # 0 lying .. 1 on their feet again
var _lay := Transform3D.IDENTITY      # how they lay, against the place they are at
var _lay_bones: Array[Transform3D] = []
var _over := 0.0             # and how far over they were (rad)
var grip := Vector3.INF       # the drag lift's pole, where a hand holds it: for the next `pose`
var pole := [Vector3.ZERO, Vector3.ZERO]      # and that pole's two ends
var _held := Vector3.INF      # the same, in the rig
var _pace := 0.0              # 0 slow .. 1 fast: how wide and low they ride
var _seated := false          # on a chair
var _t := 0.0


func _ready() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	_sides = Node3D.new()
	_rig.add_child(_sides)
	var top := MeshInstance3D.new()
	top.mesh = _board(board_color)
	var bm := StandardMaterial3D.new()
	bm.roughness = 0.3
	bm.vertex_color_use_as_albedo = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	top.material_override = bm
	top.layers |= Figure.LAYER
	_sides.add_child(top)
	_top = top
	_read()
	_bones = Skeleton3D.new()
	for b in BONES:
		_bones.add_bone(b)
	_sides.add_child(_bones)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.skin = _skin
	mi.custom_aabb = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 2.8, 2.4))
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("bib", jacket_color)
	_mat.set_shader_parameter("jacket", JACKETS[seat])
	_mat.set_shader_parameter("pants", PANTS[seat])
	_mat.set_shader_parameter("helmet", HELMETS[seat])
	_mat.set_shader_parameter("digits", _digits)
	_mat.set_shader_parameter("number", float(seat))
	mi.material_override = _mat
	mi.layers |= Figure.LAYER
	mi.lod_bias = 3.0 if seat == 1 else 1.0      # the player's own, always close by, is whole
	_bones.add_child(mi)
	mi.skeleton = NodePath("..")
	_joints()


## A snowboard, skis, or skis and a wing.
func wear(what: int) -> void:
	_pick_up()
	kit = what
	_posed = null
	if what != Rider.BOARD and _skis.is_empty():
		var bm := StandardMaterial3D.new()
		bm.roughness = 0.35
		bm.vertex_color_use_as_albedo = true
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in 4:
			var mi := MeshInstance3D.new()
			mi.mesh = _ski(board_color) if i < 2 else _pole()
			mi.material_override = bm
			mi.layers |= Figure.LAYER
			_sides.add_child(mi)
			(_skis if i < 2 else _poles).append(mi)
	if what == Rider.WING and _wing == null:
		_wing = Wing.new()
		add_child(_wing)
	_top.visible = what == Rider.BOARD
	for mi in _skis:
		mi.visible = what != Rider.BOARD
	for mi in _poles:
		mi.visible = what == Rider.SKIS
	if _wing:
		_wing.visible = false
	if _bones:
		_joints()


## How much of the sun gets to them, 0 .. 1.
func shine(much: float) -> void:
	_mat.set_shader_parameter("sunlit", much)


## The mesh as `tools/rider_mesh.py` wrote it: counts, the bones' rest places, then each array.
static func _read() -> void:
	if _mesh:
		return
	var d := FileAccess.get_file_as_bytes(FILE).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var n := d.decode_u32(0)
	var tris := d.decode_u32(4)
	var o := 8
	_skin = Skin.new()
	for b in BONES.size():
		var r: PackedFloat32Array = d.slice(o, o + 48).to_float32_array()
		o += 48
		_skin.add_bind(b, Transform3D(Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), Vector3(r[6], r[7], r[8]), Vector3(r[9], r[10], r[11])).affine_inverse())
	var place := PackedVector3Array()
	var normal := PackedVector3Array()
	var color := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	place.resize(n)
	normal.resize(n)
	color.resize(n)
	uv.resize(n)
	uv2.resize(n)
	var f := d.slice(o, o + n * 48).to_float32_array()
	o += n * 48
	for i in n:                    # place, normal, part, shade, where on the part
		var k := i * 12
		place[i] = Vector3(f[k], f[k + 1], f[k + 2])
		normal[i] = Vector3(f[k + 3], f[k + 4], f[k + 5])
		color[i] = Color(f[k + 6] / 15.0, f[k + 7], 0.0)
		uv[i] = Vector2(f[k + 8], f[k + 9])
		uv2[i] = Vector2(f[k + 10], f[k + 11])
	var bones := d.slice(o, o + n * 16).to_int32_array()
	o += n * 16
	var weights := d.slice(o, o + n * 16).to_float32_array()
	o += n * 16
	var index := d.slice(o, o + tris * 12).to_int32_array()
	o += tris * 12
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = place
	a[Mesh.ARRAY_NORMAL] = normal
	a[Mesh.ARRAY_COLOR] = color
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_INDEX] = index
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _lighter())
	var pic := Image.create_from_data(256, 96, false, Image.FORMAT_R8, d.slice(o, o + 256 * 96))
	_digits = ImageTexture.create_from_image(pic)
	_shader = Shader.new()
	_shader.code = SHADER


## Fewer corners from further off (`tools/rider_lods.gd`): the engine takes what is less than a dot off on the screen.
static func _lighter() -> Dictionary:
	var out := {}
	var d := FileAccess.get_file_as_bytes(LODS)
	if d.size() < 4:
		return out
	var o := 4
	for i in d.decode_u32(0):
		var n := d.decode_u32(o + 4)
		out[d.decode_float(o)] = d.slice(o + 8, o + 8 + n * 4).to_int32_array()
		o += 8 + n * 4
	return out


## The board: a stiff race board, 1.60 m, waisted, its nose turned up more than its tail.
static func _board(color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 48
	const HALF := 0.80
	const EDGE := Color("22303c")
	var rows := []
	for i in N + 1:
		var t := 2.0 * i / N - 1.0
		var end := smoothstep(0.74, 1.0, absf(t))
		var w := (HALF_BOARD + 0.012 - 0.022 * (1.0 - t * t)) * sqrt(maxf(1.0 - end * end, 0.0))
		var band := BOARD_TIP if absf(t) > 0.70 and absf(t) < 0.76 else (color.darkened(0.45) if absf(t) >= 0.76 else color)
		rows.append([t * HALF, maxf(w, 0.004), (0.13 if t > 0.0 else 0.08) * end * end, band])
	for i in N:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for y: float in [0.0, 0.014]:
			var p := [Vector3(-a[1], a[2] + y, a[0]), Vector3(a[1], a[2] + y, a[0]), Vector3(b[1], b[2] + y, b[0]), Vector3(-b[1], b[2] + y, b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(a[3] if y > 0.0 else EDGE)
				st.set_normal(Vector3.UP if y > 0.0 else Vector3.DOWN)
				st.add_vertex(p[k])
		for x: float in [-1.0, 1.0]:
			var p := [Vector3(x * a[1], a[2], a[0]), Vector3(x * a[1], a[2] + 0.014, a[0]), Vector3(x * b[1], b[2] + 0.014, b[0]), Vector3(x * b[1], b[2], b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(EDGE)
				st.set_normal(Vector3(x, 0, 0))
				st.add_vertex(p[k])
	return st.commit()


## A ski: 1.72 m, waisted, its tip turned up; (0, 0, 0) is the sole of the boot.
static func _ski(color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 28
	const EDGE := Color("22303c")
	var rows := []
	for i in N + 1:
		var t := 2.0 * i / N - 1.0
		var tip := smoothstep(0.76, 1.0, t)
		var tail := smoothstep(0.93, 1.0, -t)
		var w := (0.040 + 0.016 * t * t) * sqrt(maxf(1.0 - 0.96 * tip * tip, 0.0)) * (1.0 - 0.35 * tail)
		var band := BOARD_TIP if t > 0.52 and t < 0.62 or t < -0.72 and t > -0.78 else (color.darkened(0.45) if t >= 0.62 else color)
		rows.append([t * 0.86 + 0.05, w, 0.15 * tip * tip + 0.025 * tail, band])
	for i in N:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for y: float in [0.0, 0.018]:
			var p := [Vector3(-a[1], a[2] + y, a[0]), Vector3(a[1], a[2] + y, a[0]), Vector3(b[1], b[2] + y, b[0]), Vector3(-b[1], b[2] + y, b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(a[3] if y > 0.0 else EDGE)
				st.set_normal(Vector3.UP if y > 0.0 else Vector3.DOWN)
				st.add_vertex(p[k])
		for x: float in [-1.0, 1.0]:
			var p := [Vector3(x * a[1], a[2], a[0]), Vector3(x * a[1], a[2] + 0.018, a[0]), Vector3(x * b[1], b[2] + 0.018, b[0]), Vector3(x * b[1], b[2], b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(EDGE)
				st.set_normal(Vector3(x, 0, 0))
				st.add_vertex(p[k])
	# the binding, under heel and toe
	for z: float in [-0.17, 0.15]:
		for q: Array in [[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.BACK], [Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
			var half := Vector3(0.038, 0.028, 0.06)
			var c: Vector3 = Vector3(0, 0.04, z) + q[0] * half
			for v: Array in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
				st.set_color(Color("1a1d22"))
				st.set_normal(q[0])
				st.add_vertex(c + q[1] * half * v[0] + q[2] * half * v[1])
	return st.commit()


## A pole, hanging down from the hand.
static func _pole() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[0.08, -0.10, 0.019, Color("15181d")], [-0.10, -1.10, 0.0105, Color("c9ced6")], [-1.02, -1.035, 0.045, Color("15181d")]]:
		for k in 6:
			var a := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0))
			var b := Vector3(cos(TAU * (k + 1) / 6.0), 0, sin(TAU * (k + 1) / 6.0))
			for v: Array in [[a, 0], [b, 0], [b, 1], [a, 0], [b, 1], [a, 1]]:
				st.set_color(part[3])
				st.set_normal(v[0])
				st.add_vertex(v[0] * part[2] + Vector3(0, part[v[1]], 0))
	return st.commit()


## A limb's frame: from its joint `a`, y towards `b`, z towards the side it bends to.
static func _limb(a: Vector3, b: Vector3, bend: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var z := (bend - y * bend.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), a)


## Two-bone reach: the middle joint between `root` and `tip`, bending towards `bend`.
static func _ik(root: Vector3, tip: Vector3, l1: float, l2: float, bend: Vector3) -> Vector3:
	var d := clampf(root.distance_to(tip), 0.05, l1 + l2 - 0.005)
	var u := (tip - root).normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var side := (bend - u * bend.dot(u)).normalized()
	return root + u * a + side * h


func reset() -> void:
	_lean = 0.0
	_squash = 0.0
	_spring = 0.0
	_tuck = 0.0
	_grab = 0.0
	_twist = 0.0
	_work = 0.0
	_fell = 0.0
	_over = 0.0
	_soar = 0.0
	_rising = 1.0
	_pick_up()
	if _wing:
		_wing.full = 0.0


var _posed = null            # the stance it was last drawn in


func pose(r: Rider, at: Vector3, dt: float) -> void:
	_t += dt
	if _seated:
		_seated = false
		_top.transform = Transform3D.IDENTITY
	var n := r.normal()
	var over := r.pos.y - r.mountain.height(r.pos.x, r.pos.z)
	if r.air:
		# the board along the flight, and along the snow by the time it is near it
		var on := r.pos + r.vel * 0.25
		var way := r.vel.normalized()
		var flat := way.cross(Vector3.UP).normalized()
		n = flat.cross(way).normalized().lerp(r.mountain.normal(on.x, on.z), 1.0 - 0.6 * smoothstep(0.3, 1.6, over)).normalized()
		if r.flying:                          # hanging under it, swung a little by what it does
			n = flat.cross(way).normalized().lerp(Vector3.UP, 0.6).normalized()
	if grip.is_finite():                      # towed across a slope they stand on their edges and stay upright, or the pole is out of reach
		var aside := Vector3(cos(r.heading()), 0, sin(r.heading()))
		n = (n - aside * n.dot(aside) * 0.75).normalized()
	_soar = move_toward(_soar, 1.0 if r.flying else 0.0, dt * 3.0)
	_up = _up.lerp(n, 1.0 - exp(-(5.0 if r.air else 16.0) * dt)).normalized()
	var h := r.heading()
	at += _up * absf(r.sway) * 0.13 * r.steps                      # a step up at each swing of the legs
	var fwd := Vector3(sin(h), 0, -cos(h))
	fwd = (fwd - _up * fwd.dot(_up)).normalized()
	var right := fwd.cross(_up).normalized()     # x = -right, so +z looks along the board
	global_transform = Transform3D(Basis(-right, right.cross(fwd), fwd), at)
	if r.air:
		_over = wrapf(r.flip, -PI, PI)
	var turned := _over
	if not r.air:
		turned *= 1.0 - smoothstep(0.0, 0.25, _fell) if r.down > 0.0 else exp(-14.0 * dt)      # the rest of the way, flat on the snow
		if r.down <= 0.0:
			_over = turned
	if absf(turned) > 0.001:
		# head over heels about the middle of the body, across the way they fly
		var over_ := Vector3(cos(r.dir), 0, sin(r.dir))
		var mid := at + _up * 0.85
		global_transform = Transform3D(Basis(over_, -turned), Vector3.ZERO) * global_transform.translated(-mid)
		global_position += mid
	# tipped until the push of the snow holds the body up
	var want := atan2(r.side, Rider.G * maxf(r.load, 0.9)) * 0.92 + r.edge * 0.16
	if r.air:
		want = r.bank * 0.84 if r.flying else 0.0
	if r.flying:                              # hung under it like a weight on a string: late into a turn, and past the middle out of it
		_lean_v += ((clampf(want, -1.05, 1.05) - _lean) * 62.0 - _lean_v * 8.0) * dt
		_lean = clampf(_lean + _lean_v * dt, -0.98, 0.98)
	else:
		_lean_v = 0.0
		_lean = lerpf(_lean, clampf(want + r.sway * r.work * 0.20, -1.0, 1.02), 1.0 - exp(-(4.0 if r.air else 11.0) * dt))
	if r.landed > 0.0 and r.air_time > 0.2:
		_squash = clampf(r.landed / 9.0, 0.25, 1.0)
	if r.popped > 0.0:
		_spring = 1.0 if r.popped > 1.0 else 0.6
	_twist = r.wag() if kit == Rider.BOARD else r.sway * r.work
	_work = r.work
	_squash = maxf(_squash - dt * 2.2, 0.0)
	_spring = maxf(_spring - dt * 3.2, 0.0)
	var falling := r.air and r.vel.y < 0.0 and over < 1.1 and r.air_time > 0.3
	_tuck = move_toward(_tuck, 1.0 if r.air and r.air_time > 0.12 and not falling else 0.0, dt * (3.0 if r.air else 6.0))
	var hold := r.air and not r.flying and r.thrown and r.air_time > 0.22 and not falling and over > 0.7 and _spring < 0.4
	if hold and _grab == 0.0:
		_heel = not _heel
	_grab = move_toward(_grab, 1.0 if hold else 0.0, dt * (3.6 if hold else 5.0))
	# tall and easy when slow, lower and wider with the speed (Guillaume, 2026-12-29: "At low speed it's skis should be together
	# and going apart as the speed increases. Same with the surfer position from standing up to crouching a bit")
	var fast := smoothstep(0.90, 0.62, n.y) if grip.is_finite() else smoothstep(2.0, 17.0, r.speed)
	_pace = lerpf(_pace, fast, 1.0 - exp(-4.0 * dt))
	var want_c := lerpf(-0.12, 0.56, fast) + clampf((r.speed - 15.0) / 15.0, 0.0, 1.0) * 0.16 + clampf(r.load - 1.0, -0.6, 1.0) * 0.22 - r.released * 0.4
	want_c += r.press * 0.35
	# pushing along: low while the board comes through under them, tall at the end of each swing
	want_c += _work * (0.62 * (1.0 - minf(r.sway * r.sway * 1.3, 1.0)) - 0.34)
	if r.air:
		want_c = 0.92 if _spring < 0.6 else 0.15
		if falling:
			want_c = 0.38
		if r.flying:
			want_c = 0.2 + 0.4 * r.press
		if absf(r.flip_v) > 3.0:
			want_c = 1.0                                    # tucked up small to come round
	want_c = clampf(want_c + _squash * 0.6, -0.12, 1.1)
	_crouch = lerpf(_crouch, want_c, 1.0 - exp(-(16.0 if _squash > 0.0 or _spring > 0.0 or _work > 0.1 else 7.0) * dt))
	if r.falls != _falls:
		_falls = r.falls
		if r.down > 0.0 and r.shed and kit != Rider.BOARD:
			_let_go(r)
	if not _lost.is_empty():
		if r.down > 0.0:
			_slide_on(r.mountain, dt)
		elif _rising >= 1.0:
			_pick_up()
	if r.down > 0.0:
		_fell += dt
		if r.rolling:
			_roll(r, at)
			_keep_lying(at)
			_mat.set_shader_parameter("flutter", clampf(r.speed / 9.0, 0.0, 1.2))
			return
		var k := smoothstep(0.0, 0.28, _fell)             # over in a moment, then still
		_rig.rotation = Vector3(0.25, 0.5, 1.3) * k
		_rig.position.y = 0.3 * k
	else:
		_fell = 0.0
		_rig.rotation = Vector3(0, 0, _lean)
		_rig.position.y = (HALF_BOARD if kit == Rider.BOARD else 0.05) * absf(sin(_lean))     # it stands on its edge
	if _wing and kit == Rider.WING:
		_wing.pose(r, _lean, _rig.transform * (_bones.get_bone_pose(BONES.find("torso")) * Vector3(0, 0.46, 0)), folded, dt)
	if r.down > 0.0:
		_keep_lying(at)
	elif _rising < 1.0:
		_rising = minf(_rising + dt / 0.55, 1.0)
		var k := smoothstep(0.0, 1.0, _rising)
		global_transform = Transform3D(_lay.basis, at + _lay.origin).interpolate_with(global_transform * _rig.transform, k)
		_rig.transform = Transform3D.IDENTITY
	_held = _bones.to_local(grip) if grip.is_finite() else Vector3.INF
	grip = Vector3.INF
	if dt <= 0.0 and _posed == goofy:                # only moved on between two steps: the same pose
		return
	_posed = goofy
	_mat.set_shader_parameter("flutter", clampf(r.speed / 25.0, 0.0, 1.2))
	_mat.set_shader_parameter("flip", -1.0 if goofy and kit == Rider.BOARD else 1.0)
	_joints(clampf(r.speed / 20.0, 0.0, 1.0) if not r.air else 0.4)
	if r.down <= 0.0:
		for i in _lost.size():               # and step into the bindings as they stand up
			_lost[i][0].global_transform = Transform3D(_lost[i][2], _lost[i][1]).interpolate_with(_sides.global_transform * _worn[i], smoothstep(0.25, 1.0, _rising))
	if _rising < 1.0 and r.down <= 0.0 and _lay_bones.size() == BONES.size():
		for i in BONES.size():
			_bones.set_bone_pose(i, _lay_bones[i].interpolate_with(_bones.get_bone_pose(i), smoothstep(0.0, 1.0, _rising)))


# --- a fall

func _keep_lying(at: Vector3) -> void:
	_rising = 0.0
	var now := global_transform * _rig.transform
	_lay = Transform3D(now.basis, now.origin - at)
	_lay_bones.clear()
	for i in BONES.size():
		_lay_bones.append(_bones.get_bone_pose(i))


## Head over heels down the slope and round their own length as well, arms and legs flying, and flat on the snow in the end.
func _roll(r: Rider, at: Vector3) -> void:
	var n := r.normal()
	var way := (r.vel if r.speed > 0.3 else Vector3(sin(r.dir), 0, -cos(r.dir)))
	way = (way - n * way.dot(n)).normalized()
	var across := way.cross(n).normalized()
	var whole := r.roll / maxf(r._roll_all, 0.01)              # 0 .. 1 of all their rolling
	var odd := 1.0 if r.falls % 2 == 0 else -1.0
	var b := Basis(-across, n, way)                            # upright, looking down the slope
	b = Basis(across, -r.roll) * b                             # over forwards
	b = b * Basis(Vector3.UP, odd * PI * smoothstep(0.15, 1.0, whole))            # and round themselves: on their back at last
	b = Basis(n, odd * (0.35 * sin(r.roll * 0.9) + 0.9 * smoothstep(0.5, 1.0, whole))) * b      # it never goes straight
	var curl := smoothstep(0.0, 0.12, whole) * (1.0 - smoothstep(0.80, 1.0, whole))
	var high := lerpf(0.20, 0.42, curl) + 0.5 * absf(cos(r.roll)) * (1.0 - curl) + r.hop
	_rig.transform = Transform3D.IDENTITY
	var mid := Vector3(0, 0.62, 0)
	global_transform = Transform3D(b, at + n * high - b * mid)
	_sides.scale.x = -1.0 if goofy and kit == Rider.BOARD else 1.0
	var j := joints(lerpf(0.45, 0.95, curl), 0.25 * sin(r.roll) * curl, 0.0) if kit == Rider.BOARD else on_skis(lerpf(0.4, 0.9, curl), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	_flail(j, r.roll, curl)
	for i in BONES.size():
		_bones.set_bone_pose(i, j[BONES[i]])
	_posed = null
	if _lost.is_empty():
		_with(j)


## Arms thrown about, and the legs too once nothing holds them together. `at` is how far they have rolled, `much` 1 in the
## middle of it; at the end they stay as they fell.
func _flail(j: Dictionary, at: float, much: float) -> void:
	var tb: Basis = j.torso.basis
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var n: String = ["f", "b"][i]
		var shoulder: Vector3 = j["upper_" + n].origin
		var hand := shoulder + tb * Vector3(o * (0.40 + 0.08 * sin(at * 1.3 + i)), 0.16 + 0.34 * sin(at * 1.7 + 2.1 * i), 0.16 + 0.26 * cos(at * 1.4 + 1.3 * i))
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.01)
		var back := tb * Vector3(o * 0.3, -0.6, -0.7)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, back)
		j["upper_" + n] = _limb(shoulder, elbow, -back)
		j["fore_" + n] = _limb(elbow, hand, -back)
		j["hand_" + n] = Transform3D(j["fore_" + n].basis, hand)
		if kit == Rider.BOARD or _lost.is_empty():
			continue
		var pb: Basis = j.pelvis.basis
		var hip: Vector3 = j["thigh_" + n].origin
		var swing := sin(at * 1.5 + 2.6 * i)
		var foot := hip + pb * Vector3(o * (0.14 + 0.10 * much), -0.70 + 0.16 * much * cos(at * 1.9 + i), 0.12 + 0.34 * swing * lerpf(0.5, 1.0, much))
		foot = hip + (foot - hip).limit_length(THIGH + SHIN - 0.01)
		var out := pb * Vector3(o * 0.25, 0.0, 1.0)
		var knee := _ik(hip, foot, THIGH, SHIN, out)
		j["thigh_" + n] = _limb(hip, knee, out)
		j["shin_" + n] = _limb(knee, foot, out)
		var toe := pb * Basis(Vector3.RIGHT, 0.5 + 0.3 * swing)
		j["foot_" + n] = Transform3D(toe, foot)


## The bindings open: each ski and each pole goes its own way.
func _let_go(r: Rider) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = r.falls * 97 + seat
	var way := r.vel if r.vel.length() > 0.5 else Vector3(sin(r.dir), 0, -cos(r.dir))
	for mi: MeshInstance3D in _skis + _poles:
		var from := mi.global_transform
		mi.top_level = true
		mi.global_transform = from.orthonormalized()
		var ski := mi in _skis
		var aside := way.cross(Vector3.UP).normalized() * rng.randf_range(-2.6, 2.6)
		_lost.append([mi, from.origin, from.basis.orthonormalized(), way * rng.randf_range(0.55, 1.15) + aside + Vector3(0, rng.randf_range(1.8, 4.2), 0),
			Vector3(rng.randf_range(-7, 7), rng.randf_range(-5, 5), rng.randf_range(-7, 7)), false, ski])


## They fly, turn over, drop flat into the snow and slide a little; a ski further than a pole.
func _slide_on(m: Mountain, dt: float) -> void:
	for l: Array in _lost:
		var at: Vector3 = l[1]
		if not l[5]:
			var v: Vector3 = l[3]
			var ground := m.height(at.x, at.z) + 0.05
			if at.y > ground + 0.02:
				v.y -= Rider.G * dt
				var spin: Vector3 = l[4]
				l[2] = (Basis(spin.normalized(), spin.length() * dt) * l[2]).orthonormalized()
			else:
				var n := m.normal(at.x, at.z)
				v -= n * minf(v.dot(n), 0.0) * 1.25                      # it hardly bounces
				v = v.move_toward(Vector3.ZERO, (5.0 if l[6] else 11.0) * dt)
				# flat on the snow, pointing the way it did
				var on: Vector3 = l[2].z if l[6] else l[2].y
				on = (on - n * on.dot(n)).normalized()
				var flat := Basis(n.cross(on), n, on) if l[6] else Basis(on.cross(n), on, n)
				l[2] = l[2].slerp(flat.orthonormalized(), 1.0 - exp(-14.0 * dt)).orthonormalized()
				l[5] = v.length() < 0.15
			at += v * dt
			at.y = maxf(at.y, m.height(at.x, at.z) + 0.05)
			l[1] = at
			l[3] = v
		l[0].global_transform = Transform3D(l[2], at)


## Back on: once they stand, everything is where it belongs.
func _pick_up() -> void:
	for l: Array in _lost:
		l[0].top_level = false
	_lost.clear()
	_posed = null


## Sitting on a chairlift at `seat_`, facing the `way` it goes.
func sit(seat_: Vector3, way: Vector3, dt: float) -> void:
	_t += dt
	global_transform = Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), seat_)
	_up = Vector3.UP
	_rig.rotation = Vector3.ZERO
	_rig.position.y = 0.0
	_seated = true
	_posed = null
	_mat.set_shader_parameter("flutter", 0.2)
	_sides.scale.x = -1.0 if goofy and kit == Rider.BOARD else 1.0
	var j := sat(_t, 1 if not goofy else 0, kit != Rider.BOARD)
	_with(j)
	_top.transform = j.board
	for i in BONES.size():
		_bones.set_bone_pose(i, j[BONES[i]])


func _joints(busy := 0.0) -> void:
	if kit != Rider.BOARD:
		_sides.scale.x = 1.0
		var on := on_skis(_crouch, _lean, _tuck * (1.0 - _soar), _t, busy, _twist, _work, _soar, maxf(_pace, maxf(_tuck, _work)))
		_on_bar(on)
		for i in BONES.size():
			_bones.set_bone_pose(i, on[BONES[i]])
		_with(on)
		return
	_sides.scale.x = -1.0 if goofy else 1.0
	var j := joints(_crouch, -_lean if goofy else _lean, _tuck, _t, busy, smoothstep(0.0, 1.0, _grab) * (-1.0 if _heel else 1.0), -_twist if goofy else _twist, _work)
	_on_bar(j)
	for i in BONES.size():
		_bones.set_bone_pose(i, j[BONES[i]])


## The front hand (on skis the left one) on a drag lift's pole, both ski poles in the other.
func _on_bar(j: Dictionary) -> void:
	if not _held.is_finite():
		return
	var shoulder: Vector3 = j.upper_f.origin
	if _held.distance_to(shoulder) > UPPER_ARM + FOREARM - 0.03:      # chest high is too far off: where the pole is nearest
		_held = Geometry3D.get_closest_point_to_segment(shoulder, _bones.to_local(pole[0]), _bones.to_local(pole[1]))
	var hand := shoulder + (_held - shoulder).limit_length(UPPER_ARM + FOREARM - 0.01)
	var back := Vector3(0.5, -0.8, -0.4)
	var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, back)
	j.upper_f = _limb(shoulder, elbow, -back)
	j.fore_f = _limb(elbow, hand, -back)
	j.hand_f = Transform3D(j.fore_f.basis, hand)


## Skis under the boots, poles in the hands.
func _with(j: Dictionary) -> void:
	if kit == Rider.BOARD:
		return
	for i in 2:
		var foot: Transform3D = j[["foot_f", "foot_b"][i]]
		_worn[i] = foot * Transform3D(Basis.IDENTITY, Vector3(0, -ANKLE_Y, 0))
		var hand: Transform3D = j[["hand_b" if _held.is_finite() else "hand_f", "hand_b"][i]]
		var up: Vector3 = -(j["pole_b" if _held.is_finite() else ["pole_f", "pole_b"][i]] as Vector3).normalized()
		var x := up.cross(Vector3.BACK).normalized()
		_worn[i + 2] = Transform3D(Basis(x, up, x.cross(up)), hand.origin)
		if _lost.is_empty():
			_skis[i].transform = _worn[i]
			_poles[i].transform = _worn[i + 2]


## Where a joint is, in the world.
func joint(bone: String) -> Vector3:
	return _bones.to_global(_bones.get_bone_pose(BONES.find(bone)).origin)


## The whole body from a few numbers: how deep it crouches, its lean (+ over the toes), how far the
## board is pulled up in the air, how far a hand has gone to it (`grab`, + the back one, - the front one), and the small unrest of someone balancing at speed (`busy`).
## Pushing along the flat (`work`) the legs swing the board to `twist` (rad, + right) and the chest stays where it was, arms out.
static func joints(crouch: float, lean: float, tuck: float, t := 0.0, busy := 0.0, grab := 0.0, twist := 0.0, work := 0.0) -> Dictionary:
	var j := {}
	var c := crouch
	var toes := clampf(lean, 0.0, 1.0)          # right turn
	var heels := clampf(-lean, 0.0, 1.0)        # left turn
	var sway := (sin(t * 5.3) + 0.6 * sin(t * 8.9 + 1.0)) * busy
	# hips low; over the toes in a right turn, sat back over the heels in a left one
	var pelvis := Vector3(0.07 - 0.11 * toes + 0.20 * heels, 0.97 - 0.38 * c - 0.08 * heels, 0.03 - 0.05 * c)
	var held := absf(grab)
	pelvis = pelvis.lerp(Vector3(0.16, 0.50, -0.06 * signf(grab)), held)
	var away := twist / 0.42                    # -1 .. 1
	pelvis += Vector3(0.05 * away, 0.0, 0.05 * work - 0.09 * absf(away))
	var turned := Basis(Vector3.UP, -PI * 0.5 + OPEN * 0.55 + 0.6 * twist) * Basis.from_euler(Vector3(0.12 + 0.22 * c, 0, 0))
	j.pelvis = Transform3D(turned, pelvis)
	var names := ["f", "b"]
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var toe := Basis(Vector3.UP, -PI * 0.5 + FEET[i])
		var foot := Vector3(0.02, ANKLE_Y, o * STANCE)
		var hip := pelvis + turned * Vector3(o * 0.10, -0.05, 0)
		var out := Vector3(-1.0, 0.0, o * 0.32 + (0.22 if i == 0 else 0.10))
		var knee := _ik(hip, foot, THIGH, SHIN, out)
		j["thigh_" + names[i]] = _limb(hip, knee, out)
		j["shin_" + names[i]] = _limb(knee, foot, out)
		j["foot_" + names[i]] = Transform3D(toe, foot)
	# the chest bends forward, more when sitting back, and opens towards the nose
	var bend := 0.20 + 0.52 * c + 0.38 * heels - 0.12 * toes + 0.10 * tuck + 0.015 * sway
	bend = lerpf(bend, 1.12 if grab > 0.0 else 0.72, held)
	var tb := Basis(Vector3.UP, -PI * 0.5 + OPEN + 0.22 * heels - 0.15 * toes + 0.02 * sway + 1.45 * twist) * Basis.from_euler(Vector3(bend, 0, 0.02 * sway + 0.38 * grab))
	var chest := pelvis + tb * Vector3(0, SPINE, 0)
	j.torso = Transform3D(tb, pelvis)
	var neck := chest + tb * Vector3(0, 0.07, 0.015)
	# eyes down the course, into the turn, level against the lean
	var hb := Basis.from_euler(Vector3(0.10, -0.22 - 0.35 * lean + twist, -0.35 * lean))
	j.head = Transform3D(hb, neck + Vector3(0, 0.075, 0) + hb * Vector3(0, 0.085, 0.03))
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var shoulder := chest + tb * Vector3(o * 0.185, -0.035, 0)
		# hands low and in front, the front one leading; out in the air for balance; near the snow on the toes
		var hand := shoulder + tb * (Vector3(0.20, -0.36, 0.27) if i == 0 else Vector3(-0.25, -0.35, 0.18))
		hand += tb * Vector3(o * 0.10, 0.12, -0.04) * tuck
		hand += Vector3(-0.05, -0.14, 0) * toes + Vector3(-0.12, 0.08, 0) * heels + Vector3(0, 0.02 * sway * o, 0)
		# the arms go out and swing against the legs
		hand += tb * Vector3(o * (0.14 + 0.06 * o * away), 0.12 + 0.13 * o * away, 0.03) * work
		if i == 1 and grab > 0.0:
			hand = hand.lerp(Vector3(-0.15, 0.06, -0.05), held)
		elif i == 0 and grab < 0.0:
			hand = hand.lerp(Vector3(0.17, 0.06, 0.05), held)
		elif held > 0.0:                         # the other one thrown up and out
			hand += Vector3(0.05, 0.42, o * 0.12) * held
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.01)
		var back := tb * Vector3(o * 0.6, -0.25, -0.8)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, back)
		j["upper_" + names[i]] = _limb(shoulder, elbow, -back)
		j["fore_" + names[i]] = _limb(elbow, hand, -back)
		j["hand_" + names[i]] = Transform3D(j["fore_" + names[i]].basis, hand)
	return j


## The same on skis, looking the way they go: the left leg is `f`, the right one `b`. Leaning, both edges stay on the snow,
## the inner leg bent and a little ahead, the chest more upright than the legs. On the flat (`work`) they skate: the body
## goes from ski to ski (`away`, -1 left .. 1 right) and the other one pushes off, turned out. Under the wing (`soar`) the
## legs hang and the hands are up at its lines.
static func on_skis(crouch: float, lean: float, tuck: float, t: float, busy: float, away: float, work: float, soar: float, wide := 1.0) -> Dictionary:
	var j := {}
	var names := ["f", "b"]
	var tip := clampf(lean, -1.0, 1.0)
	var far := absf(tip)
	var sway := (sin(t * 5.3) + 0.6 * sin(t * 8.9 + 1.0)) * busy
	var pelvis := Vector3(0.05 * tip - 0.13 * away, 0.95 - 0.34 * crouch - 0.05 * far, -0.05 - 0.17 * crouch)
	pelvis = pelvis.lerp(Vector3(0, 0.84, -0.10), soar)
	var pb := Basis.from_euler(Vector3(lerpf(0.04, 0.15, wide) + 0.25 * crouch, 0.12 * tip, 0))
	j.pelvis = Transform3D(pb, pelvis)
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var push := clampf(-o * away, 0.0, 1.0)
		var x := o * (lerpf(0.07, 0.15, wide) + 0.05 * far + 0.36 * push)
		var up := 0.0 if soar > 0.0 else clampf(-x * tan(tip), -0.24, 0.24)
		var foot := Vector3(x, ANKLE_Y + up, 0.07 * tip * -o - 0.22 * push)
		foot += Vector3(-o * 0.02, 0.16, 0.02) * tuck
		foot = foot.lerp(Vector3(o * (0.11 + 0.05 * far), 0.10 + 0.02 * sin(t * 1.7 + o) + 0.13 * maxf(-o * tip, 0.0), 0.16 + 0.10 * far), soar)      # the inner ski drawn up
		var turned := Basis(Vector3.UP, o * (0.10 * work + 0.55 * push)) * Basis(Vector3.RIGHT, -0.16 * tuck - 0.12 * soar)
		var hip := pelvis + pb * Vector3(o * 0.10, -0.05, 0)
		var out := Vector3(o * 0.10 - 0.25 * tip, 0.0, 1.0)
		var knee := _ik(hip, foot, THIGH, SHIN, out)
		j["thigh_" + names[i]] = _limb(hip, knee, out)
		j["shin_" + names[i]] = _limb(knee, foot, out)
		j["foot_" + names[i]] = Transform3D(turned, foot)
	var bend := lerpf(0.10, 0.30, wide) + 0.62 * crouch + 0.012 * sway + 0.16 * work
	bend = lerpf(bend, 0.04, soar)
	var tb := Basis.from_euler(Vector3(bend, 0.22 * tip - 0.12 * away, -0.38 * tip * (1.0 - soar) + 0.012 * sway + 0.14 * away))
	j.torso = Transform3D(tb, pelvis)
	var chest := pelvis + tb * Vector3(0, SPINE, 0)
	var neck := chest + tb * Vector3(0, 0.07, 0.015)
	var hb := Basis.from_euler(Vector3(0.12, -0.25 * tip, -0.75 * tip * (1.0 - 0.4 * soar)))
	j.head = Transform3D(hb, neck + Vector3(0, 0.075, 0) + hb * Vector3(0, 0.085, 0.03))
	var reach := absf(away)
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var shoulder := chest + tb * Vector3(o * 0.185, -0.035, 0)
		# hands ahead and apart; out wide in the air; both forward and then back with every skating step
		var hand := shoulder + tb * Vector3(o * lerpf(0.10, 0.17, wide), lerpf(-0.33, -0.27, wide), lerpf(0.27, 0.34, wide))
		hand += tb * Vector3(o * 0.16, 0.16, -0.10) * tuck
		hand += Vector3(0, -0.05, 0.03) * maxf(-o * tip, 0.0) + Vector3(0, 0.02 * sway * o, 0)
		hand += Vector3(0, 0.10 - 0.12 * reach, 0.10 - 0.42 * reach) * work
		hand = hand.lerp(shoulder + Vector3(o * 0.16, 0.36, 0.12), soar)
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.01)
		var back := tb * Vector3(o * 0.9, -0.35, -0.5)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, back)
		j["upper_" + names[i]] = _limb(shoulder, elbow, -back)
		j["fore_" + names[i]] = _limb(elbow, hand, -back)
		j["hand_" + names[i]] = Transform3D(j["fore_" + names[i]].basis, hand)
		j["pole_" + names[i]] = Vector3(o * (0.16 + 0.25 * tuck), -0.62 + 0.20 * tuck - 0.25 * work, -0.75 + 0.25 * work * (1.0 - reach))
	return j


## The same for someone on a chairlift, with (0, 0, 0) on the seat and z the way it goes: back against the rest, thighs
## flat, the board hanging from the front foot alone with its nose a little down, the other foot loose beside it, a hand
## on the chair's side bar (`hold`: 0 the front one, 1 the back one) and the other in the lap.
static func sat(t: float, hold := 1, skis := false) -> Dictionary:
	var j := {}
	var names := ["f", "b"]
	var pelvis := Vector3(0, 0.13, 0.12)
	j.pelvis = Transform3D(Basis.from_euler(Vector3(-0.10, 0, 0)), pelvis)
	var tb := Basis.from_euler(Vector3(-0.06 + 0.01 * sin(t * 0.9), 0, 0.02 * sin(t * 0.7)))
	j.torso = Transform3D(tb, pelvis)
	var chest := pelvis + tb * Vector3(0, SPINE, 0)
	var hb := Basis.from_euler(Vector3(0.06, 0.25 * sin(t * 0.35), 0))      # having a look round
	j.head = Transform3D(hb, chest + tb * Vector3(0, 0.145, 0.015) + hb * Vector3(0, 0.085, 0.03))
	var swing := 0.05 * sin(t * 1.5)
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var hip := pelvis + Vector3(o * 0.10, -0.04, 0.0)
		var ankle := Vector3(o * 0.13, -0.31, 0.50 + swing if i == 0 else 0.42 - 0.6 * swing)
		var out := Vector3(o * 0.05, 0.9, 1.0)
		var knee := _ik(hip, ankle, THIGH, SHIN, out)
		j["thigh_" + names[i]] = _limb(hip, knee, out)
		j["shin_" + names[i]] = _limb(knee, ankle, out)
		j["pole_" + names[i]] = Vector3(o * 0.12, -0.8, 0.3)
		if skis:
			j["foot_" + names[i]] = Transform3D(Basis(Vector3.UP, o * 0.08) * Basis(Vector3.RIGHT, 0.22 + swing * o), ankle)
			j.board = Transform3D.IDENTITY
		elif i == 0:
			var turned := Basis(Vector3.UP, 0.75 + swing) * Basis(Vector3.RIGHT, 0.20 + swing)
			var rest := Transform3D(Basis(Vector3.UP, -PI * 0.5 + FEET[0]), Vector3(0.02, ANKLE_Y, STANCE))
			j.board = Transform3D(turned, ankle - turned * rest.origin)
			j.foot_f = j.board * rest
		else:
			j.foot_b = Transform3D(Basis(Vector3.UP, -0.15) * Basis(Vector3.RIGHT, 0.25), ankle)
		var shoulder := chest + tb * Vector3(o * 0.185, -0.035, 0)
		var hand := Vector3(o * 0.27, 0.42, 0.0) if i == hold else Vector3(o * 0.07, 0.24, 0.27)
		var back := Vector3(o * 0.6, -0.5, -0.6)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, back)
		j["upper_" + names[i]] = _limb(shoulder, elbow, -back)
		j["fore_" + names[i]] = _limb(elbow, hand, -back)
		j["hand_" + names[i]] = Transform3D(j["fore_" + names[i]].basis, hand)
	return j
