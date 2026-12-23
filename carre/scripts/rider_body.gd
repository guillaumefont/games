class_name RiderBody
extends Node3D
## The rider, life size, on a snowboard (Guillaume, 2026-12-22: "Switch to snowboard"): a jointed
## person standing sideways, left foot in front, so they face the right of the track (`goofy`: the other way round). `pose` reads
## the Rider each frame: a right turn is on the toes (hips and chest over the snow, a hand near it),
## a left turn is on the heels (sitting back over the edge), the head always looks down the course.
## They spring up on a jump, tuck and grab the board in a long one, and sink on a landing.
##
## The rig's axes: x to the rider's left hand side of the track, y up, z along the board.

const JACKET_TRIM := Color("fbe7c4")
const PANTS := Color("26384f")
const HELMET := Color("f5f6f8")
const GOGGLES := Color("e0523a")
const SKIN := Color("e7b48f")
const GLOVES := Color("1b1d22")
const BOOTS := Color("3a4250")
const BOARD_TIP := Color("f7e04b")
const PACK := Color("24566b")

const THIGH := 0.44
const SHIN := 0.45
const SPINE := 0.5
const UPPER_ARM := 0.29
const FOREARM := 0.28
const STANCE := 0.27          # half the distance between the feet (m)
const ANKLE_Y := 0.17
const HALF_BOARD := 0.14      # half its width
const OPEN := 0.60            # how far the chest turns from sideways towards the nose (rad)

var jacket_color := Color("f2992b")      # set before it enters the tree
var board_color := Color("1fa7a0")

var goofy := false                        # right foot in front: the same rider, mirrored

var _rig: Node3D              # everything; rolls into the turn
var _sides: Node3D            # in it, turned round for a goofy rider
var _parts := {}              # name -> MeshInstance3D
var _squash := 0.0            # a landing's sink, fading
var _spring := 0.0            # a jump's stretch, fading
var _grab := 0.0
var _up := Vector3.UP
var _lean := 0.0
var _crouch := 0.0
var _tumble := 0.0


func _ready() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	_sides = Node3D.new()
	_rig.add_child(_sides)
	var jacket := _mat(jacket_color, 0.75)
	var pants := _mat(PANTS, 0.85)
	var top := MeshInstance3D.new()
	top.mesh = _board(board_color)
	var bm := _mat(Color.WHITE, 0.35)
	bm.vertex_color_use_as_albedo = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	top.material_override = bm
	_sides.add_child(top)
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var foot := Node3D.new()
		foot.position = Vector3(0, 0.03, o * STANCE)
		foot.rotation.y = -PI * 0.5 + (0.30 if i == 0 else -0.10)     # duck stance, toes to the right
		_sides.add_child(foot)
		_box(foot, Vector3(0.12, 0.2, 0.29), Vector3(0, 0.12, 0.0), _mat(BOOTS, 0.5))
		_box(foot, Vector3(0.16, 0.04, 0.24), Vector3(0, 0.02, 0.0), _mat(Color("2b2b2b"), 0.4))
		_box(foot, Vector3(0.14, 0.24, 0.03), Vector3(0, 0.17, -0.16), _mat(Color("2b2b2b"), 0.4))
	for side in ["f", "b"]:       # front, back
		_parts["thigh_" + side] = _capsule(0.1, THIGH, pants)
		_parts["shin_" + side] = _capsule(0.088, SHIN, pants)
		_parts["upper_" + side] = _capsule(0.072, UPPER_ARM, jacket)
		_parts["fore_" + side] = _capsule(0.062, FOREARM, jacket)
		_parts["hand_" + side] = _sphere(0.06, _mat(GLOVES, 0.6))
	_parts["pelvis"] = _capsule(0.15, 0.36, pants)
	_parts["torso"] = _capsule(0.19, SPINE + 0.08, jacket)
	_parts["trim"] = _capsule(0.194, 0.05, _mat(JACKET_TRIM, 0.7))
	_parts["pack"] = _boxmesh(Vector3(0.26, 0.4, 0.15), _mat(PACK, 0.8))
	_parts["flap"] = _boxmesh(Vector3(0.27, 0.1, 0.17), _mat(JACKET_TRIM, 0.8))
	_parts["collar"] = _capsule(0.09, 0.14, _mat(Color("1f2329"), 0.8))
	_parts["face"] = _sphere(0.1, _mat(SKIN, 0.8))
	_parts["helmet"] = _sphere(0.128, _mat(HELMET, 0.25))
	_parts["goggles"] = _boxmesh(Vector3(0.2, 0.075, 0.06), _mat(GOGGLES, 0.1, 0.7))
	_parts["strap"] = _boxmesh(Vector3(0.255, 0.035, 0.2), _mat(Color("202020"), 0.8))


## The board: 1.58 m, waisted, round nose and tail turned up, a bright stripe at each end.
static func _board(color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 32
	const HALF := 0.79
	var rows := []
	for i in N + 1:
		var t := 2.0 * i / N - 1.0
		var end := smoothstep(0.72, 1.0, absf(t))
		var w := (HALF_BOARD - 0.02 * (1.0 - t * t)) * sqrt(maxf(1.0 - end * end, 0.0))
		rows.append([t * HALF, maxf(w, 0.004), 0.17 * end * end, BOARD_TIP if absf(t) > 0.7 and absf(t) < 0.92 else color])
	for i in N:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for y: float in [0.0, 0.028]:
			var p := [Vector3(-a[1], a[2] + y, a[0]), Vector3(a[1], a[2] + y, a[0]), Vector3(b[1], b[2] + y, b[0]), Vector3(-b[1], b[2] + y, b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(a[3] if y > 0.0 else Color("22303c"))
				st.set_normal(Vector3.UP if y > 0.0 else Vector3.DOWN)
				st.add_vertex(p[k])
		for x: float in [-1.0, 1.0]:
			var p := [Vector3(x * a[1], a[2], a[0]), Vector3(x * a[1], a[2] + 0.028, a[0]), Vector3(x * b[1], b[2] + 0.028, b[0]), Vector3(x * b[1], b[2], b[0])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color("22303c"))
				st.set_normal(Vector3(x, 0, 0))
				st.add_vertex(p[k])
	return st.commit()


static func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, size: Vector3, at: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := _boxmesh(size, m, parent)
	mi.position = at
	mi.rotation = rot
	return mi


func _boxmesh(size: Vector3, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _inst(b, m, parent)


func _capsule(r: float, length: float, m: Material) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = length + 2.0 * r
	c.radial_segments = 16
	c.rings = 6
	return _inst(c, m)


func _sphere(r: float, m: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = 2.0 * r
	s.radial_segments = 16
	s.rings = 8
	return _inst(s, m)


func _inst(mesh: Mesh, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	(parent if parent else _sides).add_child(mi)
	return mi


## A limb between two joints (its mesh's y axis along a -> b).
static func _span(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y) * -1.0), (a + b) * 0.5)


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
	_grab = 0.0
	_tumble = 0.0


func pose(r: Rider, at: Vector3, dt: float) -> void:
	var n := r.normal()
	_up = _up.lerp(Vector3.UP.lerp(n, 0.5).normalized() if r.air else n, 1.0 - exp(-(3.0 if r.air else 16.0) * dt)).normalized()
	var h := r.heading()
	var fwd := Vector3(sin(h), 0, -cos(h))
	fwd = (fwd - _up * fwd.dot(_up)).normalized()
	var right := fwd.cross(_up).normalized()     # x = -right, so +z looks along the board
	if r.air:
		fwd = fwd.rotated(right, clampf(r.vel.y * 0.012, -0.22, 0.1))
	global_transform = Transform3D(Basis(-right, right.cross(fwd), fwd), at)
	# tipped until the push of the snow holds the body up
	var want := atan2(r.side, Rider.G * maxf(r.load, 0.9)) * 0.92 + r.edge * 0.16
	if r.air:
		want = 0.0
	_lean = lerpf(_lean, clampf(want, -1.0, 1.02), 1.0 - exp(-(4.0 if r.air else 11.0) * dt))
	if r.landed > 0.0 and r.air_time > 0.2:
		_squash = clampf(r.landed / 9.0, 0.25, 1.0)
	if r.popped > 0.0:
		_spring = 1.0
	_squash = maxf(_squash - dt * 2.2, 0.0)
	_spring = maxf(_spring - dt * 3.2, 0.0)
	_grab = move_toward(_grab, 1.0 if r.air and r.air_time > 0.45 and r.vel.y > -7.0 else 0.0, dt * 4.0)
	var want_c := 0.45 + clampf(r.speed / 28.0, 0.0, 1.0) * 0.2 + clampf(r.load - 1.0, -0.6, 1.0) * 0.22 - r.released * 0.4
	want_c += r.press * 0.4
	if r.air:
		want_c = 0.85 if _spring < 0.45 else 0.0
	want_c = clampf(want_c + _squash * 0.6, 0.0, 1.1)
	_crouch = lerpf(_crouch, want_c, 1.0 - exp(-(16.0 if _squash > 0.0 or _spring > 0.0 else 7.0) * dt))
	if r.down > 0.0:
		_tumble += dt * 9.0 * clampf(r.speed * 0.4, 0.0, 1.0)      # lies still once stopped
		_rig.rotation = Vector3(sin(_tumble) * 0.6, _tumble * 0.7, 1.2)
		_rig.position.y = 0.35
	else:
		_tumble = 0.0
		_rig.rotation = Vector3(0, 0, _lean)
		_rig.position.y = HALF_BOARD * absf(sin(_lean))     # it stands on its edge
	_joints()


func _joints() -> void:
	_sides.scale.x = -1.0 if goofy else 1.0
	var lean := -_lean if goofy else _lean
	var c := maxf(_crouch, _grab * 1.05)
	var toes := clampf(lean, 0.0, 1.0)          # right turn
	var heels := clampf(-lean, 0.0, 1.0)        # left turn
	# hips low; over the toes in a right turn, sat back over the heels in a left one
	var pelvis := Vector3(0.05 - 0.10 * toes + 0.20 * heels + 0.05 * _grab, 0.95 - 0.36 * c - 0.10 * heels - 0.10 * _grab, -0.03 - 0.04 * c)
	var turned := Basis(Vector3.UP, -PI * 0.5 + OPEN * 0.5)
	var names := ["f", "b"]
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var foot := Vector3(0.01, ANKLE_Y, o * STANCE)
		var hip := pelvis + turned * Vector3(o * 0.11, -0.04, 0)
		var knee := _ik(hip, foot, THIGH, SHIN, Vector3(-1.0, 0.0, o * 0.45))
		_span(_parts["thigh_" + names[i]], hip, knee)
		_span(_parts["shin_" + names[i]], knee, foot + Vector3(0, 0.04, 0))
	_parts["pelvis"].transform = Transform3D(turned * Basis(Vector3(0, 0, 1), PI * 0.5), pelvis)
	# the chest bends forward, more when sitting back or grabbing, and opens towards the nose
	var bend := 0.22 + 0.42 * c + 0.45 * heels - 0.10 * toes + 0.55 * _grab
	var tb := Basis(Vector3.UP, -PI * 0.5 + OPEN + 0.25 * heels - 0.15 * toes) * Basis.from_euler(Vector3(bend, 0, 0))
	var chest := pelvis + tb * Vector3(0, SPINE, 0)
	_parts["torso"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.03, 0))
	_parts["trim"].transform = Transform3D(tb, pelvis + tb * Vector3(0, SPINE * 0.62, 0))
	_parts["pack"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.12, -0.24))
	_parts["flap"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.29, -0.23))
	var neck := chest + tb * Vector3(0, 0.12, 0.02)
	_parts["collar"].transform = Transform3D(tb, neck)
	# eyes down the course, into the turn, level against the lean
	var hb := Basis.from_euler(Vector3(0.12, -0.25 - 0.35 * lean, -0.35 * lean))
	var head := neck + hb * Vector3(0, 0.15, 0.02)
	_parts["face"].transform = Transform3D(hb, head)
	_parts["helmet"].transform = Transform3D(hb, head + hb * Vector3(0, 0.035, -0.015))
	_parts["goggles"].transform = Transform3D(hb, head + hb * Vector3(0, 0.02, 0.1))
	_parts["strap"].transform = Transform3D(hb, head + hb * Vector3(0, 0.02, -0.005))
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var shoulder := chest + tb * Vector3(o * 0.2, -0.02, 0)
		# arms out for balance, the front one leading; low over the snow on the toes
		var hand := shoulder + tb * (Vector3(0.34, -0.22, 0.26) if i == 0 else Vector3(-0.34, -0.26, 0.12))
		hand += Vector3(-0.06, -0.16, 0) * toes + Vector3(-0.12, 0.10, 0) * heels
		if i == 1:
			hand = hand.lerp(Vector3(-HALF_BOARD - 0.02, 0.08, -0.02), _grab)
		var reach := hand - shoulder
		hand = shoulder + reach.limit_length(UPPER_ARM + FOREARM - 0.01)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, tb * Vector3(o * 0.5, -0.4, -0.8))
		_span(_parts["upper_" + names[i]], shoulder, elbow)
		_span(_parts["fore_" + names[i]], elbow, hand)
		_parts["hand_" + names[i]].position = hand
