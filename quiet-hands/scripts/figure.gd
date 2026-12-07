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
	head.add_child(part(box(Vector3(0.03, 0.045, 0.035)), ms, Vector3(0, -0.012, -0.105)))   # nose
	# eyes, brows, mouth, ears: seen on the portraits
	var eye := Looks.surf(Color(0.93, 0.92, 0.88), "grain", 0.1, 0.3, 0.0)
	var iris := Looks.surf(Color(0.12, 0.1, 0.09), "grain", 0.1, 0.2, 0.0)
	var hair := Looks.surf(Color(0.12, 0.09, 0.07) if kind != "keeper" else Color(0.35, 0.27, 0.18), "fibre", 0.1, 0.9, 0.2)
	for x in [-0.038, 0.038]:
		head.add_child(part(sphere(0.016, 8), eye, Vector3(x, 0.02, -0.093)))
		head.add_child(part(sphere(0.009, 6), iris, Vector3(x, 0.02, -0.106)))
		head.add_child(part(box(Vector3(0.04, 0.009, 0.012)), hair, Vector3(x, 0.047, -0.1)))
		head.add_child(part(_squash(sphere(0.022, 8), 0.5), ms, Vector3(x * 2.55, 0.0, 0.0)))
	head.add_child(part(box(Vector3(0.045, 0.008, 0.01)), Looks.surf(Color(0.45, 0.25, 0.22), "grain", 0.1, 0.5, 0.0), Vector3(0, -0.05, -0.098)))
	if kind == "guard" or kind == "officer":
		head.add_child(part(box(Vector3(0.06, 0.012, 0.012)), hair, Vector3(0, -0.035, -0.1)))   # moustache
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


## Places the figure: ground position (x, z), facing (sim 2D vector), height. The body turns
## toward the facing smoothly (in animate); lying and carried poses snap.
func place(p: Vector2, facing: Vector2, y := 0.0) -> void:
	position = Vector3(p.x, y, p.y)
	if facing.length() > 0.01:
		_yaw = atan2(-facing.x, -facing.y)
		if not _placed:
			rotation.y = _yaw
			_placed = true


var _yaw := 0.0
var _placed := false
var _t := 0.0
var _gesture := ""
var _gesture_t := 9.0
var _lie_p := 0.0             # 0 standing .. 1 lying (a fall plays between)
var _seed := 0.0


## A one-off move on top of the walk: stab, shoot, throw, vault, whistle, point, startle, hit.
func gesture(kind: String) -> void:
	_gesture = kind
	_gesture_t = 0.0


const GESTURE_LEN := {"stab": 0.42, "shoot": 0.32, "throw": 0.55, "vault": 0.45, "whistle": 0.6,
	"point": 0.7, "startle": 0.6, "hit": 0.35}


## Animates from how far it moved since last frame. crouch 0..1, aim: rifle up, run, work:
## kneeling with hands busy (cutting, planting, climbing).
func animate(delta: float, crouch: float, aim: bool, run: bool, work := false) -> void:
	_t += delta
	if _seed == 0.0:
		_seed = fmod(position.x * 1.37 + position.z * 0.71, 6.28) + 0.01
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, delta * 12.0))
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), 0.3)
	var stride := clampf(_speed / (4.0 if run else 2.2), 0.0, 1.0)
	phase += moved * (2.1 if run else 3.2)
	var sw := sin(phase) * (0.85 if run else 0.5) * stride
	_lie_p = 0.0
	rotation.x = 0.0
	rotation.z = 0.0
	var breathe := sin(_t * 1.7 + _seed) * (1.0 - stride)
	if work:
		crouch = 0.9
	# legs: thighs forward and knees back when low; knees lift on the forward swing
	var low := crouch * 0.75
	hips.rotation = Vector3(0, sin(phase) * 0.12 * stride, 0)
	hips.position = Vector3(0, 0.94 - low * 0.38 + absf(cos(phase)) * (0.07 if run else 0.03) * stride, 0)
	leg_l.rotation = Vector3(sw + low * 0.9, 0, 0)
	leg_r.rotation = Vector3(-sw + low * 0.9, 0, 0)
	_lower(leg_l).rotation = Vector3(-low * 1.7 - maxf(0.0, sin(phase + 1.2)) * (1.3 if run else 0.8) * stride, 0, 0)
	_lower(leg_r).rotation = Vector3(-low * 1.7 - maxf(0.0, -sin(phase + 1.2)) * (1.3 if run else 0.8) * stride, 0, 0)
	# body: lean into a run, hunch when sneaking, counter-turn the shoulders, breathe
	torso.rotation = Vector3(-0.08 * stride - crouch * 0.42 - (0.28 if run else 0.0) + breathe * 0.015, -sin(phase) * 0.18 * stride, 0)
	head.rotation = Vector3(crouch * 0.35 + (0.2 if run else 0.0), sin(_t * 0.4 + _seed) * 0.25 * (1.0 - stride) * (0.0 if aim else 1.0), 0)
	if aim:
		arm_l.rotation = Vector3(1.25, 0, 0.42)
		_lower(arm_l).rotation = Vector3(0.45, 0, 0)
		arm_r.rotation = Vector3(0.95, 0, -0.18)
		_lower(arm_r).rotation = Vector3(0.95, 0, 0)
		head.rotation.x = 0.1
	elif work:
		var busy := sin(_t * 9.0) * 0.18
		arm_l.rotation = Vector3(1.1 + busy, 0, 0.2)
		arm_r.rotation = Vector3(1.0 - busy, 0, -0.2)
		_lower(arm_l).rotation = Vector3(0.9, 0, 0)
		_lower(arm_r).rotation = Vector3(0.9, 0, 0)
		head.rotation.x = 0.5
	else:
		var carry := 0.35 if gun != null else 0.0
		arm_l.rotation = Vector3(-sw * 0.9 + crouch * 0.4, 0, 0.1 + breathe * 0.02)
		arm_r.rotation = Vector3(sw * 0.9 + carry + crouch * 0.3, 0, -0.1 - breathe * 0.02)
		_lower(arm_l).rotation = Vector3(0.2 + (0.9 if run else 0.25) * (0.5 + 0.5 * maxf(0.0, -sin(phase))) * maxf(stride, 0.3), 0, 0)
		_lower(arm_r).rotation = Vector3(0.2 + (0.9 if run else 0.25) * (0.5 + 0.5 * maxf(0.0, sin(phase))) * maxf(stride, 0.3) + carry * 1.6, 0, 0)
	_apply_gesture(delta)


func _apply_gesture(delta: float) -> void:
	if _gesture == "":
		return
	_gesture_t += delta
	var length: float = GESTURE_LEN.get(_gesture, 0.4)
	var u := _gesture_t / length
	if u >= 1.0:
		_gesture = ""
		return
	var k := sin(u * PI)               # 0 -> 1 -> 0
	match _gesture:
		"stab":
			# a lunge and a thrust: step in low, right arm drives forward, left arm grabs
			var thrust := clampf(u * 2.5, 0.0, 1.0) * (1.0 - clampf((u - 0.6) * 2.5, 0.0, 1.0))
			torso.rotation.x -= 0.45 * k
			hips.position.y -= 0.12 * k
			leg_l.rotation.x += 0.6 * k
			leg_r.rotation.x -= 0.5 * k
			arm_r.rotation = Vector3(1.6 * thrust - 0.4 * (1.0 - thrust), 0, -0.1)
			_lower(arm_r).rotation = Vector3(0.2, 0, 0)
			arm_l.rotation = Vector3(1.4 * k, 0, 0.2)
			_lower(arm_l).rotation = Vector3(0.6 * k, 0, 0)
		"shoot":
			# recoil: the shoulder kicks back, the muzzle climbs
			var kick := exp(-u * 8.0)
			torso.rotation.x += 0.18 * kick
			arm_r.rotation.x += 0.3 * kick
			arm_l.rotation.x += 0.3 * kick
		"throw":
			# wind up behind the head, whip over the top
			var arm := -2.4 + 3.8 * smoothstep(0.35, 0.75, u) if u > 0.2 else -2.4 * u / 0.2
			arm_r.rotation = Vector3(arm, 0, -0.2)
			_lower(arm_r).rotation = Vector3(0.6 * (1.0 - k), 0, 0)
			torso.rotation.x -= 0.25 * smoothstep(0.35, 0.8, u)
			torso.rotation.y += 0.35 * (1.0 - u)
			arm_l.rotation.x += 0.8 * k
		"vault":
			# a hop with the legs tucked and a hand on the wall
			hips.position.y += 0.45 * k
			leg_l.rotation.x += 1.2 * k
			leg_r.rotation.x += 0.9 * k
			_lower(leg_l).rotation.x -= 1.4 * k
			_lower(leg_r).rotation.x -= 1.2 * k
			arm_l.rotation = Vector3(0.8 * k, 0, 0.3)
			torso.rotation.x -= 0.3 * k
		"whistle":
			arm_l.rotation = Vector3(2.2 * k, 0, 0.4)
			_lower(arm_l).rotation = Vector3(2.0 * k, 0, 0)
			head.rotation.x -= 0.2 * k
		"point":
			arm_l.rotation = Vector3(1.5 * k, 0, 0.1)
			_lower(arm_l).rotation = Vector3(0.0, 0, 0)
		"startle":
			# a jolt back, arms up, head snaps round
			torso.rotation.x += 0.35 * k
			hips.position.y += 0.06 * k
			arm_l.rotation.x += 1.0 * k
			arm_r.rotation.x += 0.6 * k
			head.rotation.y += 0.4 * sin(u * 12.0) * k
		"hit":
			torso.rotation.x += 0.5 * k
			torso.rotation.z += 0.25 * k
			head.rotation.x += 0.4 * k


func _lower(limb: Node3D) -> Node3D:
	return limb.get_meta("lower")


## Lying on the ground: face down (flat) or on the back (dead). A body falls over 0.5 s
## (knees give first), someone lying down goes down over 0.35 s.
func lie(dead: bool, delta := 1.0) -> void:
	rotation.y = _yaw
	_lie_p = minf(1.0, _lie_p + delta / (0.5 if dead else 0.35))
	var p := _lie_p
	var e := p * p * (3.0 - 2.0 * p)
	for l in [leg_l, leg_r, arm_l, arm_r]:
		_lower(l).rotation = Vector3.ZERO
	var buckle := sin(minf(p * 1.6, 1.0) * PI) * (1.0 - e)
	hips.position = Vector3(0, lerpf(0.94, 0.14, e) - buckle * 0.2, 0)
	hips.rotation = Vector3(PI / 2 * (-1.0 if dead else 1.0) * e, 0, 0)
	torso.rotation = Vector3(0.5 * buckle * (1.0 if dead else -1.0), 0, 0)
	head.rotation = Vector3.ZERO
	leg_l.rotation = Vector3(0.6 * buckle, 0, 0.12 * e)
	leg_r.rotation = Vector3(0.4 * buckle, 0, -0.12 * e)
	_lower(leg_l).rotation = Vector3(-1.2 * buckle, 0, 0)
	_lower(leg_r).rotation = Vector3(-1.0 * buckle, 0, 0)
	arm_l.rotation = Vector3(0.8 * buckle, 0, (0.5 if dead else 2.6) * e)
	arm_r.rotation = Vector3(0.8 * buckle, 0, -(0.5 if dead else 2.6) * e)
	if dead and p >= 1.0:
		_lower(arm_l).rotation = Vector3(0.4, 0, 0)
		_lower(leg_r).rotation = Vector3(-0.5, 0, 0)
	# crawling: elbows and knees in turn, hips rolling, head up looking ahead
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	if dead or delta <= 0.0:
		return
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), 0.3)
	var stride := clampf(_speed / 0.8, 0.0, 1.0) * e
	phase += moved * 7.0
	var sw := sin(phase) * stride
	hips.rotation.z = sw * 0.12
	hips.rotation.y = sw * 0.08
	head.rotation = Vector3(-0.6 * e, sw * 0.1, 0)
	arm_l.rotation.z = 2.6 * e + 0.45 * sw
	arm_r.rotation.z = -2.6 * e + 0.45 * sw
	_lower(arm_l).rotation = Vector3(0, 0, -0.9 * maxf(0.0, -sw))
	_lower(arm_r).rotation = Vector3(0, 0, 0.9 * maxf(0.0, sw))
	leg_l.rotation = Vector3(0, 0, 0.12 * e + 0.5 * maxf(0.0, sw))
	leg_r.rotation = Vector3(0, 0, -0.12 * e - 0.5 * maxf(0.0, -sw))
	_lower(leg_l).rotation = Vector3(-1.1 * maxf(0.0, sw), 0, 0)
	_lower(leg_r).rotation = Vector3(-1.1 * maxf(0.0, -sw), 0, 0)


## Over someone's shoulder.
func carried() -> void:
	_lie_p = 1.0
	rotation.y = _yaw
	for l in [leg_l, leg_r, arm_l, arm_r]:
		_lower(l).rotation = Vector3(0.3, 0, 0)
	hips.position = Vector3(0, 0, 0)
	hips.rotation = Vector3(PI / 2, 0, 0)
	torso.rotation = Vector3.ZERO
	arm_l.rotation = Vector3(0.3, 0, 0)
	arm_r.rotation = Vector3(0.3, 0, 0)
	leg_l.rotation = Vector3(0.4, 0, 0)
	leg_r.rotation = Vector3(0.4, 0, 0)
