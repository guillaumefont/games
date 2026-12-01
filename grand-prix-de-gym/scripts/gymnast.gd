class_name Gymnast
extends Node3D
## The 3D gymnast. Built from simple shapes (no imported model).
## `body` is placed exactly where the routine says (from GymEvent.pose()); every joint then chases
## its target angle through a damped spring, so limbs lag, overshoot and settle; a hard landing
## kicks the knees, hips and spine; a fall hands the body to a small Verlet ragdoll.
## Body frame: origin = the hands when the arms are raised, body along -y, face toward +x.

const S3 := 0.01            ## logical px -> metres for the side-view apparatus
const SF := 0.014           ## floor square units -> metres
const RAG_NAMES := ["head", "neck", "shL", "shR", "elL", "elR", "hdL", "hdR", "pelvis", "hipL", "hipR", "knL", "knR", "ftL", "ftR"]
const RAG_STIFF := [["shL", "pelvis"], ["shR", "pelvis"], ["shL", "hipL"], ["shR", "hipR"], ["shL", "hipR"], ["shR", "hipL"],
	["neck", "hipL"], ["neck", "hipR"], ["head", "shL"], ["head", "shR"]]

var body := Node3D.new()
var spin := Node3D.new()
var hips := Node3D.new()
var chest := Node3D.new()
var neck := Node3D.new()
var pony := Node3D.new()
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var legs: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var marks := {}
var suit_mat: StandardMaterial3D
var rag := Node3D.new()
var rag_bones: Array = []           ## [a index, b index, MeshInstance3D]
var rag_joints: Array[MeshInstance3D] = []
var rag_head: MeshInstance3D
var rag_hair: MeshInstance3D

## ground(x, z, previous_y) -> floor height in metres under that point (mats, beam top...)
var ground: Callable = func(_x: float, _z: float, _py: float) -> float: return 0.0

var joints := {}                    ## spring state per joint: {x, v}
var mark_pos: Array[Vector3] = []
var mark_prev: Array[Vector3] = []
var prev_feet_y := NAN
var prev_vy := 0.0
var ragdoll := {}                   ## {p: Array[Vector3], q: Array[Vector3], cons: Array}
var t := 0.0
var lift := 0.0                     ## how far the body was raised so the feet stay on top of the floor
var pike := 0.0                     ## extra hip bend on the bars so the feet clear the mat

const FOOT_C := Vector3(0.024, -0.012, 0.0)       ## the foot's centre in the ankle's space
const FOOT_R := Vector3(0.042, 0.0128, 0.0192)    ## the foot's radii (sphere 0.04 scaled)


static func x3(x: float) -> float:
	return (x - 400.0) * S3


static func y3(y: float) -> float:
	return (Rules.GROUND - y) * S3


func _init() -> void:
	name = "Gymnast"
	add_child(body)
	body.add_child(spin)
	rag.visible = false
	rag.top_level = true
	add_child(rag)
	_build()


func set_color(c: Color) -> void:
	suit_mat.albedo_color = c


# ------------------------------------------------------------------ model

static func mat(c: String, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.roughness = rough
	m.metallic = metal
	return m


static func sphere(r: float, seg := 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = 2.0 * r
	s.radial_segments = seg
	s.rings = maxi(6, seg / 2)
	return s


static func cyl(r_top: float, r_bottom: float, h: float, seg := 14) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func put(m: Mesh, material: Material, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_order = EULER_ORDER_XYZ
	parent.add_child(n)
	return n


## tapered limb hanging from its pivot: r0 at the joint, r1 at the far end
static func limb(length: float, r0: float, r1: float, m: Material, parent: Node3D) -> void:
	put(cyl(r0, r1, length), m, parent, Vector3(0, -length / 2.0, 0))
	put(sphere(r0, 12), m, parent)


func _build() -> void:
	var skin := mat("#f0c09a", 0.55)
	var hair := mat("#4a2c16", 0.75)
	suit_mat = mat("#ff4f9a", 0.28, 0.25)
	var eye_w := mat("#ffffff", 0.3)
	var eye := mat("#2a1a10", 0.2)
	var lip := mat("#d9737a", 0.5)
	var scrunch := mat("#ffffff", 0.6)

	# pelvis and legs (thigh, calf, ankle with a foot that points)
	hips = joint(spin, Vector3(0, -0.48, 0))
	marks.pelvis = hips
	put(sphere(0.068), suit_mat, hips, Vector3(0, -0.01, 0)).scale = Vector3(0.78, 0.95, 1.0)
	for i in 2:
		var z := 0.045 if i == 0 else -0.045
		var s := "L" if i == 0 else "R"
		var th := joint(hips, Vector3(0, -0.02, z))
		limb(0.16, 0.046, 0.031, skin, th)
		var kn := joint(th, Vector3(0, -0.16, 0))
		put(sphere(0.031, 12), skin, kn)
		put(cyl(0.034, 0.018, 0.15), skin, kn, Vector3(0, -0.075, 0))
		var an := joint(kn, Vector3(0, -0.15, 0))
		put(sphere(0.04, 12), skin, an, Vector3(0.024, -0.012, 0)).scale = Vector3(1.05, 0.32, 0.48)
		legs.append(th)
		knees.append(kn)
		ankles.append(an)
		marks["hip" + s] = th
		marks["kn" + s] = kn
		marks["ft" + s] = an

	# upper body bends at the waist; head and arms ride on it
	chest = joint(spin, Vector3(0, -0.44, 0))
	put(cyl(0.074, 0.055, 0.2), suit_mat, chest, Vector3(0, 0.1, 0)).scale = Vector3(0.72, 1, 1)
	put(sphere(0.07), suit_mat, chest, Vector3(0, 0.19, 0)).scale = Vector3(0.72, 0.55, 1.05)
	for z: float in [0.07, -0.07]:
		put(sphere(0.04, 12), suit_mat, chest, Vector3(0, 0.212, z))
	neck = joint(chest, Vector3(0, 0.235, 0))
	marks.neck = neck
	put(cyl(0.019, 0.022, 0.06, 10), skin, neck, Vector3(0, 0.025, 0))
	put(sphere(0.06, 22), skin, neck, Vector3(0.004, 0.105, 0)).scale = Vector3(1.0, 1.13, 0.88)
	for z: float in [-0.022, 0.022]:
		put(sphere(0.011, 10), eye_w, neck, Vector3(0.05, 0.112, z)).scale = Vector3(0.5, 1, 1)
		put(sphere(0.0062, 8), eye, neck, Vector3(0.0555, 0.112, z))
	put(cyl(0.0, 0.008, 0.02, 8), skin, neck, Vector3(0.061, 0.097, 0)).rotation.z = -PI / 2.0
	var mouth := BoxMesh.new()
	mouth.size = Vector3(0.004, 0.004, 0.018)
	put(mouth, lip, neck, Vector3(0.056, 0.078, 0))
	for z: float in [-0.054, 0.054]:
		put(sphere(0.012, 8), skin, neck, Vector3(-0.002, 0.103, z)).scale = Vector3(0.6, 1, 0.4)
	var cap := SphereMesh.new()
	cap.radius = 0.066
	cap.height = 0.066
	cap.is_hemisphere = true
	cap.radial_segments = 22
	cap.rings = 8
	put(cap, hair, neck, Vector3(-0.006, 0.112, 0)).rotation.z = 0.55
	marks.head = joint(neck, Vector3(0, 0.105, 0))
	pony = joint(neck, Vector3(-0.058, 0.165, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.011
	ring.outer_radius = 0.023
	put(ring, scrunch, pony).rotation.z = PI / 2.0
	put(cyl(0.022, 0.006, 0.13, 8), hair, pony, Vector3(0, -0.07, 0))

	# long-sleeved leotard arms
	for i in 2:
		var z := 0.085 if i == 0 else -0.085
		var s := "L" if i == 0 else "R"
		var sh := joint(chest, Vector3(0, 0.212, z))
		limb(0.11, 0.026, 0.02, suit_mat, sh)
		var el := joint(sh, Vector3(0, -0.11, 0))
		limb(0.10, 0.02, 0.015, suit_mat, el)
		put(sphere(0.02, 10), skin, el, Vector3(0, -0.117, 0)).scale = Vector3(0.55, 1.35, 1)
		arms.append(sh)
		elbows.append(el)
		marks["sh" + s] = sh
		marks["el" + s] = el
		marks["hd" + s] = joint(el, Vector3(0, -0.10, 0))

	# ragdoll body (used when she falls)
	var bones := [["neck", "pelvis", 0.068, suit_mat], ["shL", "shR", 0.045, suit_mat], ["hipL", "hipR", 0.05, suit_mat],
		["shL", "elL", 0.024, suit_mat], ["elL", "hdL", 0.018, suit_mat], ["shR", "elR", 0.024, suit_mat], ["elR", "hdR", 0.018, suit_mat],
		["hipL", "knL", 0.036, skin], ["knL", "ftL", 0.029, skin], ["hipR", "knR", 0.036, skin], ["knR", "ftR", 0.029, skin],
		["neck", "head", 0.024, skin]]
	for b: Array in bones:
		var mi := put(cyl(b[2], b[2], 1.0, 10), b[3], rag)
		rag_bones.append([RAG_NAMES.find(b[0]), RAG_NAMES.find(b[1]), mi])
	for i in RAG_NAMES.size():
		rag_joints.append(put(sphere(0.03, 8), skin, rag))
	rag_head = put(sphere(0.07), skin, rag)
	var hcap := SphereMesh.new()
	hcap.radius = 0.074
	hcap.height = 0.074
	hcap.is_hemisphere = true
	rag_hair = put(hcap, hair, rag)


# ------------------------------------------------------------------ springs

func sp(key: String, target: float, k: float, dt: float, damp := 0.6) -> float:
	if not joints.has(key):
		joints[key] = {"x": target, "v": 0.0}
	var j: Dictionary = joints[key]
	var c := 2.0 * sqrt(k) * damp
	j.v += (k * (target - j.x) - c * j.v) * dt
	j.x += j.v * dt
	return j.x


func kick(key: String, dv: float) -> void:
	if joints.has(key):
		joints[key].v += dv


func record_marks() -> void:
	mark_prev = mark_pos.duplicate()
	mark_pos.clear()
	for n: String in RAG_NAMES:
		mark_pos.append((marks[n] as Node3D).global_position)


func pelvis_pos() -> Vector3:
	if not ragdoll.is_empty():
		return ragdoll.p[RAG_NAMES.find("pelvis")]
	return hips.global_position


# ------------------------------------------------------------------ pose

## Places the body for this frame. p comes from GymEvent.pose() (or a menu pose).
func apply(p: Dictionary, dt: float) -> void:
	t += dt
	dt = clampf(dt, 1.0 / 240.0, 1.0 / 30.0)
	if p.type == "ragdoll":
		if ragdoll.is_empty():
			_start_ragdoll(p.get("push", Vector3.ZERO))
		_step_ragdoll(dt)
		return
	if not ragdoll.is_empty():
		ragdoll = {}
		rag.visible = false
		joints.clear()
		prev_feet_y = NAN
	body.visible = true

	# 1) where the body is: exact, straight from the routine
	var q := Quaternion.IDENTITY
	var c := Vector3.ZERO
	var off_y := 0.0
	var grounded := false
	match p.type:
		"hands":
			q = Quaternion(Vector3.BACK, -p.a)
			c = Vector3(x3(p.x), y3(p.y), 0)
		"center":
			q = Quaternion(Vector3.UP, p.get("yaw", 0.0)) * Quaternion(Vector3.BACK, -p.a)
			c = Vector3(x3(p.x), y3(p.y), 0)
			off_y = -0.40
			grounded = cos(p.a) > 0.995 and c.y - 0.40 <= ground.call(c.x, 0.0, 9.0) + 0.03
		"feet":
			q = Quaternion(Vector3.UP, p.get("yaw", 0.0)) * Quaternion(Vector3.BACK, -p.get("lean", 0.0))
			c = Vector3(x3(p.x), y3(p.y), 0)
			off_y = -0.81
			grounded = true
		"floor":
			var pos: Vector2 = p.pos
			q = Quaternion(Vector3.UP, -p.yaw) * Quaternion(Vector3.BACK, -p.flip) * Quaternion(Vector3.RIGHT, p.roll)
			c = Vector3((pos.x - FloorEvent.FC.x) * SF, 0.41 + p.h, (pos.y - FloorEvent.FC.y) * SF)
			off_y = -0.40
			grounded = p.h <= 0.005 and p.flip == 0.0 and p.roll == 0.0

	# 2) hard landing: the feet were falling fast and just stopped
	var feet_y := c.y + off_y
	if not is_nan(prev_feet_y):
		var vy := (feet_y - prev_feet_y) / dt
		if grounded and prev_vy < -1.0 and vy > -0.3:
			var imp := clampf(-prev_vy / 4.0, 0.35, 1.2)
			for i in 2:
				kick("k%d" % i, -22.0 * imp)
				kick("l%d" % i, 13.0 * imp)
				kick("aZ%d" % i, -6.0 * imp)
			kick("sp", -9.0 * imp)
			kick("nk", -7.0 * imp)
		prev_vy = vy
	prev_feet_y = feet_y

	# 3) target angles: real gym shapes (pointed toes, split leap, straddle, arch, crossed arms, salute)
	var air: bool = not grounded and p.type != "hands"
	var toe := -1.15 if (air or p.type == "hands") else 0.0
	var a_z := [PI, PI]
	var a_x := [0.0, 0.0]
	var el := [0.08, 0.08]
	var lg := [0.0, 0.0]
	var lx := [0.0, 0.0]
	var kn := [0.0, 0.0]
	var an := [toe, toe]
	var spine := 0.035 * sin(t * 2.2)
	var k_arm := 170.0
	if p.type == "hands":
		var th: float = -p.a
		k_arm = 700.0
		el = [0.0, 0.0]
		lg = [0.3 * sin(th), 0.3 * sin(th)]
		kn = [-0.1 * maxf(0.0, cos(th)), -0.1 * maxf(0.0, cos(th))]
	if (p.type == "center" or p.type == "floor") and not grounded:
		spine = 0.1
		lg = [-0.06, -0.06]
	if p.get("salute", false):
		a_x = [-0.45, 0.45]
		a_z = [PI - 0.15, PI - 0.15]
		spine = 0.12
	if p.get("tuck", false):
		lg = [1.95, 1.95]
		kn = [-2.35, -2.35]
		a_z = [0.9, 0.9]
		el = [0.6, 0.6]
		spine = -0.45
		an = [-1.1, -1.1]
	if p.has("split"):
		var s: float = p.split
		lg = [1.4 * s, -1.05 * s]
		kn = [0.0, 0.0]
		a_x = [-0.55, 0.55]
		a_z = [PI - 0.35, PI - 0.35]
		spine = 0.1
	if p.get("straddle", false):
		lx = [0.75, -0.75]
		a_x = [-0.3, 0.3]
	if p.get("arch", false):
		spine = 0.55
		lg = [-0.3, -0.3]
		a_z = [PI + 0.2, PI + 0.2]
	if p.get("cross", false):
		a_z = [0.9, 0.9]
		a_x = [0.65, -0.65]
		el = [1.9, 1.9]
		spine = 0.04
		lg = [0.0, 0.0]
	if p.get("crown", false):
		a_z = [PI - 0.1, PI - 0.1]
		a_x = [-0.25, 0.25]
		el = [0.6, 0.6]
		lg = [0.18, -0.1]
		an = [-1.0, -1.0]
	# the beam's jumps, each with its own shape (Guillaume, 2026-12-01: "entre saut de chat et
	# saut de biche, le mouvement semble très similaire")
	if p.has("group"):
		# saut groupé: both knees pulled up to the chest, arms reaching up and forward
		var g: float = p.group
		lg = [1.9 * g, 1.9 * g]
		kn = [-2.3 * g, -2.3 * g]
		a_z = [PI - 0.5 * g, PI - 0.5 * g]
		a_x = [-0.15, 0.15]
		el = [0.1, 0.1]
		spine = -0.25 * g
		an = [-1.1, -1.1]
	if p.has("stag"):
		# saut de biche: front knee bent with the foot tucked under it, back leg long behind,
		# one arm up, the other out to the side
		var s: float = p.stag
		lg = [1.35 * s, -1.1 * s]
		kn = [-1.95 * s, 0.0]
		a_z = [PI - 0.25, PI / 2.0 * (1.0 - s)]
		a_x = [-0.15, (PI / 2.0 - 0.1) * s]
		el = [0.15, 0.15]
		spine = 0.18 * s
		an = [-1.1, -1.1]
	if p.has("cat"):
		# saut de chat: one knee comes up in front, then the other, arms raised in front
		var c2: Array = p.cat
		lg = [1.7 * float(c2[0]), 1.7 * float(c2[1])]
		kn = [-2.2 * float(c2[0]), -2.2 * float(c2[1])]
		a_z = [PI - 0.65, PI - 0.65]
		a_x = [-0.2, 0.2]
		el = [0.35, 0.35]
		spine = 0.05
		an = [-1.1, -1.1]
	if p.get("passe", false):
		# pirouette: the free foot up at the other knee
		lg[1] = 0.75
		lx[1] = -0.55
		kn[1] = -2.2
		an[1] = -1.1
	if p.get("pike", false):
		# salto carpé: legs straight, folded at the hips, hands reaching for the shins
		lg = [2.3, 2.3]
		kn = [0.0, 0.0]
		a_z = [1.5, 1.5]
		a_x = [0.0, 0.0]
		el = [0.1, 0.1]
		spine = -0.5
		an = [-1.1, -1.1]
	if p.type == "feet":
		var ph: float = t * (9.0 + float(p.get("speed", 0.0)) / 40.0 if p.get("run", false) else 6.0)
		var s1 := sin(ph)
		if p.get("run", false):
			lg = [0.85 * s1, -0.85 * s1]
			kn = [-maxf(0.0, -s1) * 1.3 - 0.15, -maxf(0.0, s1) * 1.3 - 0.15]
			an = [-0.5 - 0.3 * maxf(0.0, -s1), -0.5 - 0.3 * maxf(0.0, s1)]
			spine = -0.22
		elif p.get("walk", false):
			lg = [0.35 * s1, -0.35 * s1]
			kn = [-maxf(0.0, -s1) * 0.35, -maxf(0.0, s1) * 0.35]
			an = [-0.5, -0.5]
			spine = 0.06
		match p.get("arms", ""):
			"swing":
				a_z = [-0.95 * s1, 0.95 * s1]
				el = [1.4, 1.4]
				a_x = [0.0, 0.0]
			"down":
				a_z = [0.15, 0.15]
				el = [0.25, 0.25]
			"side":
				a_z = [0.0, 0.0]
				a_x = [-PI / 2.0 + 0.1, PI / 2.0 - 0.1]
				el = [0.15, 0.15]
	if p.type == "floor" and p.get("arms", "") == "dance":
		var w: float = p.get("wave", 0.0)
		a_z = [0.4 + 0.3 * w, 0.4 - 0.3 * w]
		a_x = [-0.9 - 0.4 * w, 0.9 - 0.4 * w]
		spine = 0.12 * w
		el = [0.5, 0.5]
		an = [-0.4, -0.4]

	# 4) springs
	var d_arm := 1.0 if k_arm > 300.0 else 0.55
	for i in 2:
		arms[i].rotation = Vector3(sp("aX%d" % i, a_x[i], k_arm, dt, d_arm), 0, sp("aZ%d" % i, a_z[i], k_arm, dt, d_arm))
		elbows[i].rotation.z = sp("e%d" % i, el[i], 150.0, dt, 0.5)
		legs[i].rotation = Vector3(sp("lx%d" % i, lx[i], 230.0, dt, 0.6), 0, sp("l%d" % i, lg[i], 230.0, dt, 0.55))
		knees[i].rotation.z = sp("k%d" % i, kn[i], 250.0, dt, 0.55)
		ankles[i].rotation.z = sp("an%d" % i, an[i], 260.0, dt, 0.7)
	chest.rotation.z = sp("sp", spine, 130.0, dt, 0.5)
	neck.rotation.z = sp("nk", 0.0, 70.0, dt, 0.32)
	spin.rotation = Vector3(0, p.get("twist", 0.0) * TAU, 0)

	# 5) keep the feet on the floor when the knees bend
	if grounded:
		var l := (legs[0].rotation.z + legs[1].rotation.z) / 2.0
		var k := (knees[0].rotation.z + knees[1].rotation.z) / 2.0
		c.y -= maxf(0.0, 0.31 - (0.16 * cos(l) + 0.15 * cos(l + k)))
	var off := q * Vector3(0, off_y, 0)
	body.quaternion = q
	body.position = c - off

	# 5b) never through the floor: feet on top of the mats, the beam, the floor (Guillaume, 2026-11-30:
	# "les pieds qui s'enfoncent dans le sol, notamment les tapis")
	var ref_y := sole_y() + 0.15     # where the routine puts the feet: tells the beam from the mat under it
	if p.type == "hands":
		# hanging from a bar, the body can't move: she lifts her legs (hips bend) instead
		var want := 0.0
		var d := foot_depth(ref_y)
		if d > 0.0:
			var dir := 1.0
			var best := INF
			for sgn: float in [1.0, -1.0]:
				_turn_legs(sgn * 0.1)
				var dd := foot_depth(ref_y)
				_turn_legs(-sgn * 0.1)
				if dd < best:
					best = dd
					dir = sgn
			while d > 0.0 and absf(want) < 1.6:
				want += dir * 0.08
				_turn_legs(dir * 0.08)
				d = foot_depth(ref_y)
			_turn_legs(-want)
		pike = want if (absf(want) > absf(pike) or want * pike < 0.0) else lerpf(pike, want, 1.0 - exp(-dt * 8.0))
		_turn_legs(pike)
		lift = 0.0
	else:
		var d := foot_depth(ref_y)
		var want := d if grounded else maxf(0.0, d)
		# up at once (never sink), down gently (stepping off a mat)
		lift = want if want > lift else lerpf(lift, want, 1.0 - exp(-dt * 10.0))
		lift = clampf(lift, -0.1, 0.3)
		body.position.y = c.y - off.y + lift

	# 6) ponytail swings toward the real "down"
	var dn: Vector3 = neck.global_basis.inverse() * Vector3.DOWN
	var target := atan2(dn.x, -dn.y)
	if joints.has("pz"):
		var jx: float = joints.pz.x
		target = jx + wrapf(target - jx, -PI, PI)
	pony.rotation.z = clampf(sp("pz", target, 45.0, dt, 0.18), -2.8, 2.8)
	if absf(joints.pz.x) > 2.8:
		joints.pz.x = clampf(joints.pz.x, -2.8, 2.8)
		joints.pz.v *= -0.3

	record_marks()


func _turn_legs(a: float) -> void:
	for i in 2:
		legs[i].rotation.z += a


## The lowest point of each foot (its sole, or its tip when the toes point).
func soles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for an: Node3D in ankles:
		var xf := an.global_transform
		var cen := xf * FOOT_C
		var b := xf.basis
		cen.y -= sqrt(pow(FOOT_R.x * b.x.y, 2) + pow(FOOT_R.y * b.y.y, 2) + pow(FOOT_R.z * b.z.y, 2))
		out.append(cen)
	return out


func sole_y() -> float:
	var s := soles()
	return minf(s[0].y, s[1].y)


## How deep the lowest foot is under whatever is beneath it (mat, beam, floor); < 0 above it.
## ref_y: where the routine puts the feet, so a foot just under the beam's top still counts as on it.
func foot_depth(ref_y: float) -> float:
	var worst := -INF
	for f: Vector3 in soles():
		worst = maxf(worst, float(ground.call(f.x, f.z, ref_y)) - f.y)
	return worst


# ------------------------------------------------------------------ ragdoll

func _start_ragdoll(push: Vector3) -> void:
	if mark_pos.is_empty():
		record_marks()
	var prev: Array[Vector3] = mark_prev if mark_prev.size() == mark_pos.size() else mark_pos
	var pel: Vector3 = mark_pos[RAG_NAMES.find("pelvis")]
	var ps: Array[Vector3] = []
	var qs: Array[Vector3] = []
	for i in mark_pos.size():
		ps.append(mark_pos[i])
		var h := maxf(0.0, mark_pos[i].y - pel.y + 0.2)
		qs.append(prev[i] - push * (0.4 + h) / 60.0)
	var cons: Array = []
	for b: Array in rag_bones:
		cons.append([b[0], b[1], ps[b[0]].distance_to(ps[b[1]])])
	for pair: Array in RAG_STIFF:
		var a := RAG_NAMES.find(pair[0])
		var b2 := RAG_NAMES.find(pair[1])
		cons.append([a, b2, ps[a].distance_to(ps[b2])])
	ragdoll = {"p": ps, "q": qs, "cons": cons}
	body.visible = false
	rag.visible = true


func _step_ragdoll(dt: float) -> void:
	var ps: Array[Vector3] = ragdoll.p
	var qs: Array[Vector3] = ragdoll.q
	var n := 3
	var h := dt / n
	for _s in n:
		for i in ps.size():
			var v := (ps[i] - qs[i]) * 0.995
			qs[i] = ps[i]
			ps[i] = ps[i] + v + Vector3(0, -9.8 * h * h, 0)
		for _it in 8:
			for c: Array in ragdoll.cons:
				var a: Vector3 = ps[c[0]]
				var b: Vector3 = ps[c[1]]
				var d := b - a
				var l := maxf(d.length(), 1e-6)
				var f: float = (l - c[2]) / l * 0.5
				ps[c[0]] = a + d * f
				ps[c[1]] = b - d * f
			for i in ps.size():
				var gy: float = ground.call(ps[i].x, ps[i].z, qs[i].y) + 0.03
				if ps[i].y < gy:
					ps[i].y = gy
					qs[i].x = ps[i].x - (ps[i].x - qs[i].x) * 0.55
					qs[i].z = ps[i].z - (ps[i].z - qs[i].z) * 0.55
	for b: Array in rag_bones:
		var a: Vector3 = ps[b[0]]
		var e: Vector3 = ps[b[1]]
		var mi: MeshInstance3D = b[2]
		var d := e - a
		var l := maxf(d.length(), 1e-4)
		mi.position = a + d * 0.5
		mi.basis = Basis(Quaternion(Vector3.UP, d / l)) if d.normalized().dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
		mi.scale = Vector3(1, l, 1)
	for i in ps.size():
		rag_joints[i].position = ps[i]
	var head: Vector3 = ps[0]
	var nk: Vector3 = ps[1]
	rag_head.position = head
	rag_hair.position = head
	var dir := (head - nk).normalized()
	if dir.dot(Vector3.UP) > -0.999:
		rag_hair.basis = Basis(Quaternion(Vector3.UP, dir))
