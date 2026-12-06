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


## kind: "wren", "keeper", "fuse", "guard", "officer". Proportions of a 1.78 m adult: legs with
## knees, arms with elbows, a tapered chest, cloth with a woven texture, and each one's kit.
func build(kind: String) -> void:
	var cloth := Color(0.36, 0.38, 0.31)     # guards: grey-green wool
	var trousers := Color(0.30, 0.32, 0.27)
	var kit := Color(0.20, 0.17, 0.13)       # leather
	match kind:
		"wren": cloth = Color(0.15, 0.18, 0.22); trousers = Color(0.13, 0.15, 0.17); kit = Color(0.10, 0.10, 0.10)
		"keeper": cloth = Color(0.38, 0.37, 0.25); trousers = Color(0.30, 0.29, 0.21); kit = Color(0.25, 0.20, 0.14)
		"fuse": cloth = Color(0.44, 0.38, 0.26); trousers = Color(0.33, 0.29, 0.21); kit = Color(0.24, 0.19, 0.13)
		"officer": cloth = Color(0.33, 0.33, 0.29); trousers = Color(0.20, 0.20, 0.19); kit = Color(0.12, 0.09, 0.07)
	var mc := Looks.surf(cloth, "grain", 0.35, 0.95, 0.8)
	var mt := Looks.surf(trousers, "grain", 0.35, 0.95, 0.8)
	var mk := Looks.surf(kit, "grain", 0.3, 0.6, 0.4)
	var ms := Looks.surf(SKIN.darkened(0.25 if kind == "wren" else 0.0), "grain", 0.2, 0.7, 0.2)
	var boot := Looks.surf(Color(0.09, 0.08, 0.07), "grain", 0.3, 0.45, 0.3)
	var metal := Looks.surf(Color(0.14, 0.14, 0.15), "grain", 0.3, 0.35, 0.2)
	var wood := Looks.surf(Color(0.33, 0.21, 0.12), "fibre", 0.4, 0.6, 0.4)
	hips = Node3D.new()
	hips.position = Vector3(0, 0.94, 0)
	add_child(hips)
	hips.add_child(part(_squash(cylinder(0.15, 0.16, 0.22, 12), 0.7), mt, Vector3(0, 0.02, 0)))
	torso = Node3D.new()
	torso.position = Vector3(0, 0.1, 0)
	hips.add_child(torso)
	torso.add_child(part(_squash(cylinder(0.20, 0.15, 0.5, 12), 0.62), mc, Vector3(0, 0.27, 0)))   # chest to waist
	torso.add_child(part(_squash(sphere(0.2, 12), 0.6), mc, Vector3(0, 0.48, 0)))                  # shoulders
	torso.add_child(part(cylinder(0.055, 0.06, 0.1, 8), ms, Vector3(0, 0.62, 0)))                   # neck
	torso.add_child(part(_squash(cylinder(0.165, 0.165, 0.06, 12), 0.66), mk, Vector3(0, 0.04, 0)))  # belt
	torso.add_child(part(box(Vector3(0.05, 0.04, 0.02)), metal, Vector3(0, 0.04, -0.11)))          # buckle
	head = Node3D.new()
	head.position = Vector3(0, 0.76, 0)
	torso.add_child(head)
	var skull := part(sphere(0.105, 12), ms)
	skull.scale = Vector3(0.92, 1.08, 1.0)
	head.add_child(skull)
	head.add_child(part(box(Vector3(0.03, 0.04, 0.03)), ms, Vector3(0, -0.01, -0.105)))   # nose
	match kind:
		"guard":
			# steel helmet with a short brim and chin strap; pouches, a bedroll on a pack
			var helm := part(_squash(sphere(0.135, 12), 0.75), Looks.surf(Color(0.30, 0.33, 0.28), "grain", 0.3, 0.5, 0.4), Vector3(0, 0.04, 0.005))
			head.add_child(helm)
			head.add_child(part(cylinder(0.15, 0.15, 0.015, 14), helm.material_override, Vector3(0, 0.0, 0.01)))
			for x in [-0.08, 0.08]:
				torso.add_child(part(box(Vector3(0.09, 0.1, 0.05)), mk, Vector3(x, 0.08, -0.12)))
			torso.add_child(part(box(Vector3(0.3, 0.3, 0.12)), mk, Vector3(0, 0.33, 0.16)))
			var roll := part(cylinder(0.06, 0.06, 0.34, 10), Looks.surf(Color(0.35, 0.33, 0.27), "grain", 0.3), Vector3(0, 0.52, 0.17))
			roll.rotation.z = PI / 2
			torso.add_child(roll)
			torso.add_child(part(cylinder(0.04, 0.04, 0.14, 8), Looks.surf(Color(0.25, 0.28, 0.22), "grain", 0.3), Vector3(0.16, -0.02, 0.06)))   # canteen
		"officer":
			# peaked cap, long coat, holster
			head.add_child(part(cylinder(0.13, 0.11, 0.07, 14), mc, Vector3(0, 0.1, 0)))
			head.add_child(part(_squash(cylinder(0.14, 0.14, 0.012, 14), 1.0), boot, Vector3(0, 0.06, -0.06)))
			torso.add_child(part(_squash(cylinder(0.17, 0.25, 0.7, 12), 0.72), mc, Vector3(0, -0.22, 0)))
			torso.add_child(part(box(Vector3(0.06, 0.12, 0.1)), mk, Vector3(0.17, 0.0, 0.02)))
		"wren":
			# wool cap, sweater, webbing, the knife's sheath
			head.add_child(part(_squash(sphere(0.115, 12), 0.85), Looks.surf(Color(0.08, 0.09, 0.1), "grain", 0.2), Vector3(0, 0.035, 0.01)))
			for x in [-0.07, 0.07]:
				var strap := part(box(Vector3(0.035, 0.5, 0.015)), mk, Vector3(x, 0.32, -0.12))
				torso.add_child(strap)
			torso.add_child(part(box(Vector3(0.04, 0.2, 0.05)), mk, Vector3(-0.15, -0.06, 0.0)))
		"keeper":
			# a hooded scrim scarf over the shoulders, a bush hat, a long coat
			head.add_child(part(cylinder(0.1, 0.115, 0.08, 12), mc, Vector3(0, 0.08, 0)))
			head.add_child(part(cylinder(0.2, 0.2, 0.014, 16), mc, Vector3(0, 0.05, 0)))
			var scrim := part(_squash(sphere(0.24, 10), 0.6), Looks.surf(Color(0.32, 0.33, 0.22), "pebbles", 0.25, 0.95, 1.2), Vector3(0, 0.5, 0.02))
			scrim.scale.y = 0.45
			torso.add_child(scrim)
			torso.add_child(part(_squash(cylinder(0.17, 0.23, 0.55, 12), 0.7), mc, Vector3(0, -0.16, 0)))
		"fuse":
			# a cap, a big pack with a coil of wire, tool roll
			head.add_child(part(_squash(sphere(0.112, 12), 0.7), Looks.surf(Color(0.30, 0.27, 0.2), "grain", 0.2), Vector3(0, 0.05, 0)))
			head.add_child(part(box(Vector3(0.14, 0.012, 0.09)), Looks.surf(Color(0.30, 0.27, 0.2), "grain", 0.2), Vector3(0, 0.05, -0.12)))
			torso.add_child(part(box(Vector3(0.34, 0.42, 0.2)), Looks.surf(Color(0.36, 0.32, 0.22), "grain", 0.3, 0.9, 0.6), Vector3(0, 0.3, 0.19)))
			var coil := TorusMesh.new()
			coil.inner_radius = 0.07
			coil.outer_radius = 0.12
			coil.rings = 14
			coil.ring_segments = 6
			var c := part(coil, Looks.surf(Color(0.55, 0.3, 0.15), "grain", 0.2, 0.5, 0.2), Vector3(0, 0.36, 0.31))
			c.rotation.x = PI / 2
			torso.add_child(c)
			torso.add_child(part(box(Vector3(0.12, 0.08, 0.06)), mk, Vector3(0.12, 0.0, -0.1)))
	leg_l = _jointed(Vector3(-0.09, -0.02, 0), 0.075, 0.062, 0.44, 0.44, mt)
	leg_r = _jointed(Vector3(0.09, -0.02, 0), 0.075, 0.062, 0.44, 0.44, mt)
	hips.add_child(leg_l)
	hips.add_child(leg_r)
	for leg in [leg_l, leg_r]:
		var shin: Node3D = leg.get_meta("lower")
		shin.add_child(part(box(Vector3(0.1, 0.09, 0.25)), boot, Vector3(0, -0.43, -0.05)))
		shin.add_child(part(cylinder(0.068, 0.07, 0.16, 8), boot, Vector3(0, -0.34, 0)))
	arm_l = _jointed(Vector3(-0.22, 0.5, 0), 0.055, 0.047, 0.3, 0.29, mc)
	arm_r = _jointed(Vector3(0.22, 0.5, 0), 0.055, 0.047, 0.3, 0.29, mc)
	torso.add_child(arm_l)
	torso.add_child(arm_r)
	for arm in [arm_l, arm_r]:
		(arm.get_meta("lower") as Node3D).add_child(part(sphere(0.045, 8), ms, Vector3(0, -0.31, 0)))
	if kind in ["guard", "officer", "keeper"]:
		# a bolt rifle: wooden stock and fore-end, steel barrel and bolt; Keeper's has a scope
		gun = Node3D.new()
		gun.position = Vector3(0.1, 0.4, -0.2)
		torso.add_child(gun)
		var long := 1.15 if kind == "keeper" else 1.0
		gun.add_child(part(box(Vector3(0.045, 0.09, long * 0.62)), wood, Vector3(0, -0.01, -long * 0.1)))
		gun.add_child(part(cylinder(0.012, 0.012, long * 0.45, 6), metal, Vector3(0, 0.02, -long * 0.6)))
		gun.get_child(-1).rotation.x = PI / 2
		gun.add_child(part(box(Vector3(0.05, 0.05, 0.14)), metal, Vector3(0, 0.04, -long * 0.22)))
		if kind == "keeper":
			gun.add_child(part(cylinder(0.022, 0.026, 0.3, 10), metal, Vector3(0, 0.09, -0.3)))
			gun.get_child(-1).rotation.x = PI / 2
	if kind == "wren":
		gun = Node3D.new()
		gun.position = Vector3(0.0, -0.3, -0.04)
		(arm_r.get_meta("lower") as Node3D).add_child(gun)
		gun.add_child(part(box(Vector3(0.012, 0.035, 0.2)), Looks.surf(Color(0.75, 0.77, 0.8), "grain", 0.2, 0.15, 0.1), Vector3(0, 0, -0.12)))
		gun.add_child(part(box(Vector3(0.03, 0.035, 0.1)), mk, Vector3(0, 0, 0.0)))


static func _squash(m: Mesh, z: float) -> Mesh:
	# the mesh is scaled by the part's node instead; kept for readability where depth differs
	m.set_meta("depth", z)
	return m


static func part(mesh: Mesh, m: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	if mesh.has_meta("depth"):
		mi.scale = Vector3(1, 1, float(mesh.get_meta("depth")))
	return mi


## A limb with a joint halfway: the returned pivot is the hip or shoulder; meta "lower" is the
## knee or elbow pivot.
func _jointed(at: Vector3, r0: float, r1: float, l0: float, l1: float, m: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	pivot.add_child(part(cylinder(r0 * 0.85, r0, l0, 8), m, Vector3(0, -l0 / 2.0, 0)))
	var lower := Node3D.new()
	lower.position = Vector3(0, -l0, 0)
	pivot.add_child(lower)
	lower.add_child(part(sphere(r1 * 1.05, 8), m))
	lower.add_child(part(cylinder(r1 * 0.8, r1, l1, 8), m, Vector3(0, -l1 / 2.0, 0)))
	pivot.set_meta("lower", lower)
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
	_lower(leg_l).rotation = Vector3(-maxf(0.0, -sin(phase - 0.6)) * 1.1 * stride - crouch * 1.1, 0, 0)
	_lower(leg_r).rotation = Vector3(-maxf(0.0, sin(phase - 0.6)) * 1.1 * stride - crouch * 1.1, 0, 0)
	if aim:
		arm_l.rotation = Vector3(1.2, 0, 0.45)
		_lower(arm_l).rotation = Vector3(0.5, 0, 0)
		arm_r.rotation = Vector3(0.9, 0, -0.15)
		_lower(arm_r).rotation = Vector3(0.9, 0, 0)
	else:
		arm_l.rotation = Vector3(-sw * 0.8, 0, 0.1)
		arm_r.rotation = Vector3(sw * 0.8 + (0.35 if gun != null else 0.0), 0, -0.1)
		_lower(arm_l).rotation = Vector3(0.25 + maxf(0.0, -sw) * 0.5, 0, 0)
		_lower(arm_r).rotation = Vector3(0.25 + maxf(0.0, sw) * 0.5 + (0.6 if gun != null else 0.0), 0, 0)


func _lower(limb: Node3D) -> Node3D:
	return limb.get_meta("lower")


## Lying on the ground: face down (flat) or on the back (dead).
func lie(dead: bool) -> void:
	for l in [leg_l, leg_r, arm_l, arm_r]:
		_lower(l).rotation = Vector3.ZERO
	hips.position = Vector3(0, 0.14, 0)
	hips.rotation = Vector3(PI / 2 * (-1.0 if dead else 1.0), 0, 0)
	torso.rotation = Vector3.ZERO
	leg_l.rotation = Vector3(0, 0, 0.12)
	leg_r.rotation = Vector3(0, 0, -0.12)
	arm_l.rotation = Vector3(0, 0, 0.5 if dead else 2.6)
	arm_r.rotation = Vector3(0, 0, -0.5 if dead else -2.6)


## Over someone's shoulder.
func carried() -> void:
	for l in [leg_l, leg_r, arm_l, arm_r]:
		_lower(l).rotation = Vector3(0.3, 0, 0)
	hips.position = Vector3(0, 0, 0)
	hips.rotation = Vector3(PI / 2, 0, 0)
	torso.rotation = Vector3.ZERO
	arm_l.rotation = Vector3(0.3, 0, 0)
	arm_r.rotation = Vector3(0.3, 0, 0)
	leg_l.rotation = Vector3(0.4, 0, 0)
	leg_r.rotation = Vector3(0.4, 0, 0)
