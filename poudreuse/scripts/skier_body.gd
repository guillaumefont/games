class_name SkierBody
extends Node3D
## The skier, life size (Guillaume, on build 1015: "I want the skier to look like a realistic
## skier"): a person about 1.8 m tall with a helmet and goggles, a ski jacket, dark ski pants,
## gloves, boots, two skis and two poles, jointed at the hips, knees, shoulders and elbows. Each
## frame `pose` sets the joints from the Skier's state: skis on the snow and edged into the turn,
## knees and hips flexing with speed, the whole body inclined into the turn while the upper body
## stays quieter (angulation), hands forward, a pole plant when a turn begins, a skating stride on
## the flat (`stride`), and snow spraying off the outside ski when carving ("I want to feel the
## snow when I'm turning"). After a crash it tumbles.

const JACKET := Color("c8332b")
const JACKET_TRIM := Color("f4f1ea")
const PANTS := Color("2a2f38")
const HELMET := Color("f5f6f8")
const GOGGLES := Color("ff8a1e")
const SKIN := Color("e7b48f")
const GLOVES := Color("1b1d22")
const BOOTS := Color("3a4250")
const SKI_TOP := Color("eef0f3")
const SKI_TIP := Color("d0372e")
const POLE := Color("b9c0c8")

const THIGH := 0.44
const SHIN := 0.45
const SPINE := 0.5
const UPPER_ARM := 0.29
const FOREARM := 0.28
const POLE_LEN := 1.18
const FEET := 0.11            # half the stance width (m)
const ANKLE_Y := 0.14

var _rig: Node3D              # everything; rolls into the turn
var _parts := {}              # name -> MeshInstance3D
var _skis: Array[Node3D] = []
var _spray: CPUParticles3D
var _was_air := false
var _squash := 0.0            # a landing's sink, fading
var _lean := 0.0
var _crouch := 0.0
var _tumble := 0.0
var _last_steer := 0.0
var _plant := [0.0, 0.0]      # per side (0 left, 1 right): pole plant, 1 -> 0
var _stride_t := 0.0
var _stride_side := 0.0
var _t := 0.0


func _ready() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var jacket := _mat(JACKET, 0.75)
	var pants := _mat(PANTS, 0.85)
	for side in ["l", "r"]:
		var ski := Node3D.new()
		_rig.add_child(ski)
		_skis.append(ski)
		_box(ski, Vector3(0.085, 0.022, 1.66), Vector3(0, 0.011, 0.02), _mat(SKI_TOP, 0.35))
		_box(ski, Vector3(0.085, 0.024, 0.2), Vector3(0, 0.035, 0.9), _mat(SKI_TIP, 0.35), Vector3(-0.35, 0, 0))
		_box(ski, Vector3(0.086, 0.012, 0.3), Vector3(0, 0.028, -0.78), _mat(SKI_TIP, 0.35))
		_box(ski, Vector3(0.12, 0.2, 0.3), Vector3(0, 0.12, 0.0), _mat(BOOTS, 0.5))       # boot
		_box(ski, Vector3(0.1, 0.05, 0.18), Vector3(0, 0.035, 0.0), _mat(Color("2b2b2b"), 0.4))  # binding
		_parts["thigh_" + side] = _capsule(0.085, THIGH, pants)
		_parts["shin_" + side] = _capsule(0.07, SHIN, pants)
		_parts["upper_" + side] = _capsule(0.06, UPPER_ARM, jacket)
		_parts["fore_" + side] = _capsule(0.052, FOREARM, jacket)
		_parts["hand_" + side] = _sphere(0.055, _mat(GLOVES, 0.6))
		_parts["pole_" + side] = _cylinder(0.011, POLE_LEN, _mat(POLE, 0.3, 0.6))
		_parts["basket_" + side] = _cylinder(0.05, 0.012, _mat(GLOVES, 0.6))
	_parts["pelvis"] = _capsule(0.15, 0.36, pants)
	_parts["torso"] = _capsule(0.17, SPINE + 0.12, jacket)
	_parts["trim"] = _capsule(0.172, 0.06, _mat(JACKET_TRIM, 0.7))
	_parts["collar"] = _capsule(0.09, 0.14, _mat(Color("1f2329"), 0.8))
	_parts["face"] = _sphere(0.1, _mat(SKIN, 0.8))
	_parts["helmet"] = _sphere(0.128, _mat(HELMET, 0.25))
	_parts["goggles"] = _boxmesh(Vector3(0.2, 0.075, 0.06), _mat(GOGGLES, 0.1, 0.7))
	_parts["strap"] = _boxmesh(Vector3(0.255, 0.035, 0.2), _mat(Color("202020"), 0.8))
	_spray = CPUParticles3D.new()
	_spray.amount = 140
	_spray.lifetime = 0.7
	_spray.emitting = false
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.05, 0.02, 0.5)
	_spray.direction = Vector3(1, 1.2, -0.6)
	_spray.spread = 28.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 4.0
	_spray.gravity = Vector3(0, -6, 0)
	_spray.damping_min = 1.5
	_spray.damping_max = 3.0
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	_spray.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.85)
	m.albedo_texture = World.soft_disc()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	q.material = m
	_spray.mesh = q
	_spray.position = Vector3(0, 0.05, -0.3)
	_rig.add_child(_spray)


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


## A skating push: the leg on the other side pushes out and back.
func stride(side: float) -> void:
	_stride_t = 1.0
	_stride_side = side


func pose(s: Skier, dt: float) -> void:
	_t += dt
	var d := s.dir()
	var p := Vector3(s.pos.x, s.height(), s.pos.y)
	if not s.air and not s.crashed():
		p.y -= s.depth * 0.4                     # the skis sink into soft snow
	var n: Vector3 = s.domain.normal(s.pos.x, s.pos.y)
	var fwd := Vector3(d.x, 0, d.y)
	fwd = (fwd - n * fwd.dot(n)).normalized()
	var right := fwd.cross(n).normalized()       # Basis: x = -right so that +z looks along fwd
	global_transform = Transform3D(Basis(-right, n, fwd), p)
	var carve := clampf(s.speed / 14.0, 0.15, 1.0)
	var want := s.steer * 0.5 * carve
	_lean = lerpf(_lean, want, 1.0 - exp(-7.0 * dt))
	# an athletic stance even when slow (knees and ankles bent, Guillaume on build 1017: "my
	# skier is straight up"), lower with speed, tucked in the air, sinking on a landing
	if s.air:
		_was_air = true
	elif _was_air:
		_was_air = false
		_squash = clampf(s.last_impact / 8.0, 0.3, 1.0)
	_squash = maxf(_squash - dt * 2.5, 0.0)
	var want_c := 0.3 + clampf(s.speed / 26.0, 0.0, 1.0) * 0.3 + absf(_lean) * 0.35
	if s.air:
		want_c = 0.75
	want_c = clampf(want_c + _squash * 0.5, 0.0, 1.1)
	_crouch = lerpf(_crouch, want_c, 1.0 - exp(-(12.0 if _squash > 0.0 else 5.0) * dt))
	# a new turn: plant the inside pole
	if signf(s.steer) != signf(_last_steer) and absf(s.steer) > 0.3:
		_plant[0 if s.steer < 0.0 else 1] = 1.0
	_last_steer = s.steer if absf(s.steer) > 0.3 else _last_steer
	for i in 2:
		_plant[i] = maxf(_plant[i] - dt * 2.2, 0.0)
	_stride_t = maxf(_stride_t - dt * 2.4, 0.0)
	if s.crashed():
		_tumble += dt * 9.0
		_rig.rotation = Vector3(sin(_tumble) * 0.6, _tumble * 0.7, 1.2)
		_rig.position.y = 0.25
	else:
		_tumble = 0.0
		_rig.rotation = Vector3(0, 0, _lean)
		_rig.position.y = 0.0
	_joints(s)
	# snow thrown off the skis: in a carve or a skid to the outside, and fast through powder a
	# plume kicked up behind both skis
	var bite := maxf(absf(s.steer) * smoothstep(4.0, 20.0, s.speed), minf(s.skid, 1.0))
	var plume := smoothstep(0.12, 0.3, s.depth) * smoothstep(5.0, 15.0, s.speed)
	_spray.emitting = ((bite > 0.15 or plume > 0.2) and not s.air) or s.crashed()
	_spray.initial_velocity_max = 2.0 + 5.0 * maxf(bite, plume * 0.6)
	_spray.initial_velocity_min = 1.0 + 2.0 * bite
	var out := signf(s.steer) if bite > 0.15 else 0.0     # the outside of a right turn is the skier's left (+x)
	_spray.position = Vector3(out * (FEET + 0.08), 0.05, -0.35)
	_spray.direction = Vector3(out, 1.1 + plume, -0.7 - plume)


func _joints(s: Skier) -> void:
	var c := _crouch
	var sway := 0.0
	var feet := [Vector3(FEET, ANKLE_Y, 0.0), Vector3(-FEET, ANKLE_Y, 0.0)]   # left (+x), right
	var yaw := [0.0, 0.0]
	if _stride_t > 0.0:
		# skating: the leg opposite the tapped side pushes out and back, its ski splayed
		var k := 0 if _stride_side > 0.0 else 1
		var o := 1.0 if k == 0 else -1.0
		var w := sin(_stride_t * PI)
		feet[k] += Vector3(o * 0.28 * w, 0.06 * w, -0.25 * w)
		yaw[k] = o * 0.35 * w
		yaw[1 - k] = -o * 0.12 * w
		sway = -o * 0.12 * w
	elif s.speed < 3.0:
		yaw = [0.12, -0.12]           # slow: skis in a gentle V
	for i in 2:
		_skis[i].position = Vector3(feet[i].x, feet[i].y - ANKLE_Y, feet[i].z)
		_skis[i].rotation = Vector3(0, yaw[i], 0)
	# hips low and back with speed, shifted into the turn (angulation)
	var pelvis := Vector3(sway - _lean * 0.18, 0.93 - 0.3 * c, -0.05 - 0.12 * c)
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
