class_name Figure
extends Node3D
## A low-poly person built from simple solids, with a procedural walk, crouch, aim, lying flat,
## dead and carried poses. Used for the squad and the guards. About 1.75 m tall; faces -Z.

const SKIN := Color(0.80, 0.62, 0.48)

var hips: Node3D
var torso: Node3D
var head: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var gun: Node3D
var phase := 0.0
var _last := Vector3.ZERO
var _speed := 0.0


static func mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func part(mesh: Mesh, m: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	return mi


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c


static func sphere(r: float, segs := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = segs / 2
	return s


static func cylinder(r_top: float, r_bot: float, h: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


## kind: "wren", "keeper", "fuse", "guard", "officer"
func build(kind: String) -> void:
	var cloth := Color(0.33, 0.36, 0.28)
	var trousers := Color(0.25, 0.27, 0.21)
	var accent := Color(0.40, 0.42, 0.33)
	match kind:
		"wren": cloth = Color(0.16, 0.20, 0.22); trousers = Color(0.12, 0.14, 0.15); accent = Color(0.25, 0.78, 0.70)
		"keeper": cloth = Color(0.42, 0.36, 0.24); trousers = Color(0.22, 0.20, 0.16); accent = Color(0.92, 0.75, 0.30)
		"fuse": cloth = Color(0.30, 0.25, 0.20); trousers = Color(0.20, 0.18, 0.15); accent = Color(0.95, 0.45, 0.22)
		"officer": cloth = Color(0.36, 0.29, 0.22); trousers = Color(0.20, 0.17, 0.14); accent = Color(0.75, 0.62, 0.30)
	var mc := mat(cloth)
	var mt := mat(trousers)
	var ma := mat(accent, 0.6)
	var ms := mat(SKIN, 0.7)
	var mdark := mat(Color(0.08, 0.08, 0.08), 0.5)
	hips = Node3D.new()
	hips.position = Vector3(0, 0.92, 0)
	add_child(hips)
	torso = Node3D.new()
	hips.add_child(torso)
	torso.add_child(part(box(Vector3(0.42, 0.56, 0.24)), mc, Vector3(0, 0.30, 0)))
	torso.add_child(part(box(Vector3(0.44, 0.10, 0.26)), mdark, Vector3(0, 0.04, 0)))   # belt
	head = Node3D.new()
	head.position = Vector3(0, 0.72, 0)
	torso.add_child(head)
	head.add_child(part(sphere(0.13), ms))
	match kind:
		"guard":
			head.add_child(part(cylinder(0.10, 0.19, 0.12, 12), mat(Color(0.30, 0.32, 0.26), 0.5), Vector3(0, 0.08, 0)))
		"officer":
			head.add_child(part(cylinder(0.15, 0.14, 0.09, 12), mc, Vector3(0, 0.12, 0)))
			head.add_child(part(box(Vector3(0.26, 0.02, 0.12)), mdark, Vector3(0, 0.08, -0.12)))
		"wren":
			head.add_child(part(sphere(0.14), mdark, Vector3(0, 0.04, 0.02)))   # knit cap
			torso.add_child(part(box(Vector3(0.30, 0.10, 0.28)), ma, Vector3(0, 0.60, 0)))   # scarf
		"keeper":
			head.add_child(part(cylinder(0.12, 0.13, 0.10, 12), mc, Vector3(0, 0.10, 0)))
			head.add_child(part(cylinder(0.24, 0.24, 0.02, 14), mc, Vector3(0, 0.06, 0)))   # brim
			torso.add_child(part(box(Vector3(0.46, 0.50, 0.28)), mc, Vector3(0, -0.12, 0)))  # long coat
			torso.add_child(part(box(Vector3(0.46, 0.06, 0.28)), ma, Vector3(0, 0.40, 0)))
		"fuse":
			head.add_child(part(sphere(0.145), ma, Vector3(0, 0.05, 0)))   # beanie
			torso.add_child(part(box(Vector3(0.36, 0.42, 0.22)), mat(Color(0.35, 0.30, 0.20)), Vector3(0, 0.32, 0.22)))   # pack
			torso.add_child(part(box(Vector3(0.20, 0.12, 0.10)), ma, Vector3(0, 0.50, 0.34)))
	leg_l = _limb(Vector3(-0.11, 0.0, 0), 0.085, 0.88, mt)
	leg_r = _limb(Vector3(0.11, 0.0, 0), 0.085, 0.88, mt)
	hips.add_child(leg_l)
	hips.add_child(leg_r)
	for leg in [leg_l, leg_r]:
		leg.add_child(part(box(Vector3(0.13, 0.08, 0.26)), mdark, Vector3(0, -0.86, -0.05)))   # boots
	arm_l = _limb(Vector3(-0.27, 0.54, 0), 0.065, 0.62, mc)
	arm_r = _limb(Vector3(0.27, 0.54, 0), 0.065, 0.62, mc)
	torso.add_child(arm_l)
	torso.add_child(arm_r)
	if kind in ["guard", "officer", "keeper"]:
		gun = Node3D.new()
		gun.position = Vector3(0.12, 0.38, -0.25)
		torso.add_child(gun)
		var long := 1.25 if kind == "keeper" else 0.95
		gun.add_child(part(box(Vector3(0.05, 0.07, long)), mat(Color(0.18, 0.13, 0.08), 0.6), Vector3(0, 0, -long * 0.3)))
		if kind == "keeper":
			gun.add_child(part(cylinder(0.03, 0.03, 0.22, 8), mdark, Vector3(0, 0.07, -0.25)))
			gun.get_child(-1).rotation.x = PI / 2
	if kind == "wren":
		gun = Node3D.new()
		gun.position = Vector3(0.0, -0.58, -0.08)
		arm_r.add_child(gun)
		gun.add_child(part(box(Vector3(0.025, 0.04, 0.26)), mat(Color(0.75, 0.78, 0.8), 0.2), Vector3(0, 0, -0.1)))


func _limb(at: Vector3, r: float, length: float, m: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	pivot.add_child(part(capsule(r, length), m, Vector3(0, -length / 2.0, 0)))
	return pivot


## Places the figure: ground position (x, z), facing (sim 2D vector), height.
func place(p: Vector2, facing: Vector2, y := 0.0) -> void:
	position = Vector3(p.x, y, p.y)
	if facing.length() > 0.01:
		rotation.y = atan2(-facing.x, -facing.y)


## Animates from how far it moved since last frame. crouch 0..1, aim: arms forward.
func animate(delta: float, crouch: float, aim: bool, run: bool) -> void:
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), 0.3)
	var stride := clampf(_speed / 3.0, 0.0, 1.0)
	phase += moved * (2.2 if run else 3.0)
	var sw := sin(phase) * (0.75 if run else 0.5) * stride
	rotation.x = 0.0
	rotation.z = 0.0
	hips.rotation = Vector3.ZERO
	hips.position = Vector3(0, 0.92 - crouch * 0.28 + absf(cos(phase)) * 0.04 * stride, 0)
	torso.rotation = Vector3(-0.15 * stride - crouch * 0.45 - (0.15 if run else 0.0), 0, 0)
	leg_l.rotation = Vector3(sw - crouch * 0.6, 0, 0)
	leg_r.rotation = Vector3(-sw - crouch * 0.6, 0, 0)
	if aim:
		arm_l.rotation = Vector3(1.35, 0, 0.35)
		arm_r.rotation = Vector3(1.45, 0, -0.1)
	else:
		arm_l.rotation = Vector3(-sw * 0.8, 0, 0.08)
		arm_r.rotation = Vector3(sw * 0.8 + (0.5 if gun != null else 0.0), 0, -0.08)


## Lying on the ground: face down (flat) or on the back (dead).
func lie(dead: bool) -> void:
	hips.position = Vector3(0, 0.14, 0)
	hips.rotation = Vector3(PI / 2 * (-1.0 if dead else 1.0), 0, 0)
	torso.rotation = Vector3.ZERO
	leg_l.rotation = Vector3(0, 0, 0.12)
	leg_r.rotation = Vector3(0, 0, -0.12)
	arm_l.rotation = Vector3(0, 0, 0.5 if dead else 2.6)
	arm_r.rotation = Vector3(0, 0, -0.5 if dead else -2.6)


## Over someone's shoulder.
func carried() -> void:
	hips.position = Vector3(0, 0, 0)
	hips.rotation = Vector3(PI / 2, 0, 0)
	torso.rotation = Vector3.ZERO
	arm_l.rotation = Vector3(0.3, 0, 0)
	arm_r.rotation = Vector3(0.3, 0, 0)
	leg_l.rotation = Vector3(0.4, 0, 0)
	leg_r.rotation = Vector3(0.4, 0, 0)
