class_name RiderBody
extends Node3D
## The rider, life size: a jointed person (from Poudreuse's skier) with fat freeride skis and a
## small backpack. `pose` reads the Rider each frame: the body tips into the turn as far as the
## push of the snow holds it, the outside leg long and the inside one folded, the upper body
## quieter than the legs; springs up on a jump, tucks in the air, sinks on a landing.

const JACKET := Color("f2992b")
const JACKET_TRIM := Color("fbe7c4")
const PANTS := Color("26384f")
const HELMET := Color("f5f6f8")
const GOGGLES := Color("e0523a")
const SKIN := Color("e7b48f")
const GLOVES := Color("1b1d22")
const BOOTS := Color("3a4250")
const SKI_TOP := Color("1fa7a0")
const SKI_TIP := Color("f7e04b")
const POLE := Color("8d96a0")
const PACK := Color("24566b")

const THIGH := 0.44
const SHIN := 0.45
const SPINE := 0.5
const UPPER_ARM := 0.29
const FOREARM := 0.28
const POLE_LEN := 1.18
const FEET := 0.13            # half the stance width (m)
const ANKLE_Y := 0.14

var _rig: Node3D              # everything; rolls into the turn
var _parts := {}              # name -> MeshInstance3D
var _skis: Array[Node3D] = []
var _squash := 0.0            # a landing's sink, fading
var _spring := 0.0            # a jump's stretch, fading
var _up := Vector3.UP
var _lean := 0.0
var _crouch := 0.0
var _tumble := 0.0
var _last_steer := 0.0
var _plant := [0.0, 0.0]      # per side (0 left, 1 right): pole plant, 1 -> 0


func _ready() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var jacket := _mat(JACKET, 0.75)
	var pants := _mat(PANTS, 0.85)
	for side in ["l", "r"]:
		var ski := Node3D.new()
		_rig.add_child(ski)
		_skis.append(ski)
		_box(ski, Vector3(0.115, 0.022, 1.7), Vector3(0, 0.011, 0.02), _mat(SKI_TOP, 0.35))
		_box(ski, Vector3(0.115, 0.022, 0.26), Vector3(0, 0.05, 0.96), _mat(SKI_TIP, 0.35), Vector3(-0.35, 0, 0))
		_box(ski, Vector3(0.116, 0.012, 0.3), Vector3(0, 0.028, -0.78), _mat(SKI_TIP, 0.35))
		_box(ski, Vector3(0.12, 0.2, 0.3), Vector3(0, 0.12, 0.0), _mat(BOOTS, 0.5))       # boot
		_box(ski, Vector3(0.1, 0.05, 0.18), Vector3(0, 0.035, 0.0), _mat(Color("2b2b2b"), 0.4))  # binding
		_parts["thigh_" + side] = _capsule(0.1, THIGH, pants)
		_parts["shin_" + side] = _capsule(0.088, SHIN, pants)
		_parts["upper_" + side] = _capsule(0.072, UPPER_ARM, jacket)
		_parts["fore_" + side] = _capsule(0.062, FOREARM, jacket)
		_parts["hand_" + side] = _sphere(0.055, _mat(GLOVES, 0.6))
		_parts["pole_" + side] = _cylinder(0.011, POLE_LEN, _mat(POLE, 0.3, 0.6))
		_parts["basket_" + side] = _cylinder(0.05, 0.012, _mat(GLOVES, 0.6))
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


func _cylinder(r: float, length: float, m: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = length
	c.radial_segments = 8
	return _inst(c, m)


func _inst(mesh: Mesh, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	(parent if parent else _rig).add_child(mi)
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
	_tumble = 0.0


func pose(r: Rider, at: Vector3, dt: float) -> void:
	var n := r.normal()
	_up = _up.lerp(Vector3.UP.lerp(n, 0.5).normalized() if r.air else n, 1.0 - exp(-(3.0 if r.air else 16.0) * dt)).normalized()
	var h := r.heading()
	var fwd := Vector3(sin(h), 0, -cos(h))
	fwd = (fwd - _up * fwd.dot(_up)).normalized()
	var right := fwd.cross(_up).normalized()     # x = -right, so +z looks along the skis
	if r.air:
		fwd = fwd.rotated(right, clampf(r.vel.y * 0.012, -0.22, 0.1))
	global_transform = Transform3D(Basis(-right, right.cross(fwd), fwd), at)
	# tipped until the push of the snow holds the body up
	var want := atan2(r.side, Rider.G * maxf(r.load, 0.9)) * 0.9 + r.edge * 0.14
	if r.air:
		want = 0.0
	_lean = lerpf(_lean, clampf(want, -0.98, 0.98), 1.0 - exp(-(4.0 if r.air else 12.0) * dt))
	if r.landed > 0.0 and r.air_time > 0.2:
		_squash = clampf(r.landed / 9.0, 0.25, 1.0)
	if r.popped > 0.0:
		_spring = 1.0
	_squash = maxf(_squash - dt * 2.2, 0.0)
	_spring = maxf(_spring - dt * 3.2, 0.0)
	var want_c := 0.42 + clampf(r.speed / 28.0, 0.0, 1.0) * 0.22 + clampf(r.load - 1.0, -0.6, 1.0) * 0.22 - r.released * 0.4
	if r.air:
		want_c = 0.85 if _spring < 0.45 else 0.0
	want_c = clampf(want_c + _squash * 0.6, 0.0, 1.1)
	_crouch = lerpf(_crouch, want_c, 1.0 - exp(-(16.0 if _squash > 0.0 or _spring > 0.0 else 7.0) * dt))
	# a new turn: plant the inside pole
	if signf(r.edge) != signf(_last_steer) and absf(r.edge) > 0.25 and not r.air:
		_plant[0 if r.edge < 0.0 else 1] = 1.0
	_last_steer = r.edge if absf(r.edge) > 0.25 else _last_steer
	for i in 2:
		_plant[i] = maxf(_plant[i] - dt * 2.6, 0.0)
	if r.down > 0.0:
		_tumble += dt * 9.0
		_rig.rotation = Vector3(sin(_tumble) * 0.6, _tumble * 0.7, 1.2)
		_rig.position.y = 0.35
	else:
		_tumble = 0.0
		_rig.rotation = Vector3(0, 0, _lean)
		_rig.position.y = 0.0
	_joints(r)


func _joints(r: Rider) -> void:
	var c := _crouch
	# both skis on the snow however far the body tips: outside leg long, inside leg folded
	var fold := clampf(tan(_lean), -1.4, 1.4) * FEET
	var lead := 0.09 * _lean                     # the inside ski runs a little ahead
	var feet := [Vector3(FEET, ANKLE_Y - fold, -lead), Vector3(-FEET, ANKLE_Y + fold, lead)]   # left (+x), right
	var yaw := [0.12, -0.12] if r.speed < 1.0 and r.time > 0.0 else [0.0, 0.0]
	for i in 2:
		_skis[i].position = Vector3(feet[i].x, feet[i].y - ANKLE_Y, feet[i].z)
		_skis[i].rotation = Vector3(0, yaw[i], 0)
	# hips low and back with speed, shifted into the turn (angulation)
	var pelvis := Vector3(-_lean * 0.02, 0.94 - 0.34 * c, -0.06 - 0.14 * c)
	var hips := [pelvis + Vector3(0.1, -0.04, 0), pelvis + Vector3(-0.1, -0.04, 0)]
	var names := ["l", "r"]
	for i in 2:
		var knee := _ik(hips[i], feet[i], THIGH, SHIN, Vector3(0, 0, 1))
		_span(_parts["thigh_" + names[i]], hips[i], knee)
		_span(_parts["shin_" + names[i]], knee, feet[i] + Vector3(0, 0.04, 0))
	_parts["pelvis"].transform = Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), pelvis)
	# the upper body leans forward with the crouch and stays quieter than the legs
	var tb := Basis.from_euler(Vector3(0.3 + 0.45 * c, 0.0, -_lean * 0.55))
	var chest := pelvis + tb * Vector3(0, SPINE, 0)
	_parts["torso"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.03, 0))
	_parts["trim"].transform = Transform3D(tb, pelvis + tb * Vector3(0, SPINE * 0.62, 0))
	_parts["pack"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.12, -0.24))
	_parts["flap"].transform = Transform3D(tb, (pelvis + chest) * 0.5 + tb * Vector3(0, 0.29, -0.23))
	var neck := chest + tb * Vector3(0, 0.12, 0.02)
	_parts["collar"].transform = Transform3D(tb, neck)
	var hb := tb * Basis.from_euler(Vector3(-(0.3 + 0.45 * c) * 0.8, 0, _lean * 0.3))   # eyes ahead
	var head := neck + hb * Vector3(0, 0.15, 0.02)
	_parts["face"].transform = Transform3D(hb, head)
	_parts["helmet"].transform = Transform3D(hb, head + hb * Vector3(0, 0.035, -0.015))
	_parts["goggles"].transform = Transform3D(hb, head + hb * Vector3(0, 0.02, 0.1))
	_parts["strap"].transform = Transform3D(hb, head + hb * Vector3(0, 0.02, -0.005))
	for i in 2:
		var o := 1.0 if i == 0 else -1.0
		var shoulder := chest + tb * Vector3(o * 0.2, -0.02, 0)
		var plant: float = _plant[i]
		var hand := chest + tb * Vector3(o * 0.3, -0.36 + 0.08 * plant, 0.36 + 0.12 * plant)
		var elbow := _ik(shoulder, hand, UPPER_ARM, FOREARM, tb * Vector3(o * 0.6, -0.3, -1.0))
		_span(_parts["upper_" + names[i]], shoulder, elbow)
		_span(_parts["fore_" + names[i]], elbow, hand)
		_parts["hand_" + names[i]].position = hand
		# poles trail behind, the planted one reaches forward to the snow
		var back := Vector3(o * 0.06, -0.78, -0.62).normalized()
		var reach := Vector3(o * 0.12, -0.95, 0.3).normalized()
		var pd := back.lerp(reach, sin(plant * PI)).normalized()
		var tip := hand + pd * POLE_LEN
		_span(_parts["pole_" + names[i]], hand + pd * 0.06, tip)
		_parts["basket_" + names[i]].transform = Transform3D(Basis.IDENTITY, tip - pd * 0.09)
