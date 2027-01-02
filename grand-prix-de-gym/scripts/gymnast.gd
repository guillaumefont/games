class_name Gymnast
extends Node3D
## The 3D gymnast. Built from simple shapes (no imported model).
## The routine (GymEvent.pose()) gives the joint angles (see Moves), how far the body is turned and
## where she is; here the joints chase those angles through springs, then the body is placed so that
## what holds her really holds her: the hands stay on the bar, the lowest foot or hand stays planted
## on the floor, and in the air her centre of mass flies along an arc and everything turns around it.
## A fall hands the body to a small Verlet ragdoll.
## Body frame: origin = the hands when the arms are raised, body along -y, face toward +x.

const S3 := 0.01            ## logical px -> metres for the side-view apparatus
const SF := 0.014           ## floor square units -> metres
const RAG_NAMES := ["head", "neck", "shL", "shR", "elL", "elR", "hdL", "hdR", "pelvis", "hipL", "hipR", "knL", "knR", "ftL", "ftR"]
const RAG_STIFF := [["shL", "pelvis"], ["shR", "pelvis"], ["shL", "hipL"], ["shR", "hipR"], ["shL", "hipR"], ["shR", "hipL"],
	["neck", "hipL"], ["neck", "hipR"], ["head", "shL"], ["head", "shR"]]

var body := Node3D.new()
var spin := Node3D.new()
var hips := Node3D.new()
var chest := Node3D.new()          ## lower back
var ribs := Node3D.new()           ## upper back: arms and head ride on it
var neck := Node3D.new()
var pony := Node3D.new()
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var hands: Array[MeshInstance3D] = []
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

var jx := PackedFloat32Array()      ## joint angles now (degrees, see Moves) and their speeds
var jv := PackedFloat32Array()
var mark_pos: Array[Vector3] = []
var mark_prev: Array[Vector3] = []
var ragdoll := {}                   ## {p: Array[Vector3], q: Array[Vector3], cons: Array}
var t := 0.0
var pike := 0.0                     ## extra hip bend on the bars so the feet clear the mat (radians)
var airborne := false               ## flying right now (the camera follows her)
var slip := Vector3.ZERO            ## how far she is from the routine's exact spot (melts away)
var placed := Vector3.ZERO          ## the body's position last frame
var _mode := ""                     ## what held her last frame: "F" (walking), "Fplant", "A", "bar"
var _low_y := 9.0                   ## lowest foot or hand last frame: tells the beam from the mat under it
var _plant := -1                    ## which foot or hand holds her (0, 1 feet; 2, 3 hands)
var _plant_at := Vector3.ZERO
var _off_h := 0.4                   ## height of her middle when she left the ground
var _flat := [1.0, 1.0]             ## 1: that foot is flat on the ground, 0: free
var _head_p := Vector3.INF
var _head_v := Vector3.ZERO
var _pony := 0.0
var _pony_v := 0.0

const GRIP := Vector3(0, -0.117, 0)               ## the middle of the hand in the elbow's space: on the bar
const HAND_OPEN := Vector3(0.55, 1.35, 1.0)
const HAND_FIST := Vector3(1.6, 1.5, 1.45)        ## closed around the bar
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
	put(cyl(0.062, 0.056, 0.1), suit_mat, chest, Vector3(0, 0.05, 0)).scale = Vector3(0.74, 1, 1)
	ribs = joint(chest, Vector3(0, 0.1, 0))
	put(sphere(0.0625), suit_mat, ribs).scale = Vector3(0.74, 0.9, 1)
	put(cyl(0.074, 0.062, 0.1), suit_mat, ribs, Vector3(0, 0.05, 0)).scale = Vector3(0.73, 1, 1)
	put(sphere(0.07), suit_mat, ribs, Vector3(0, 0.09, 0)).scale = Vector3(0.72, 0.55, 1.05)
	for z: float in [0.07, -0.07]:
		put(sphere(0.04, 12), suit_mat, ribs, Vector3(0, 0.112, z))
	neck = joint(ribs, Vector3(0, 0.135, 0))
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
		var sh := joint(ribs, Vector3(0, 0.112, z))
		limb(0.11, 0.026, 0.02, suit_mat, sh)
		var el := joint(sh, Vector3(0, -0.11, 0))
		limb(0.10, 0.02, 0.015, suit_mat, el)
		hands.append(put(sphere(0.02, 10), skin, el, GRIP))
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


# ------------------------------------------------------------------ joints

const SIDE := [1.0, -1.0]


## Moves the joints toward j (degrees). Stiff for the figures, softer when she just stands.
func _chase(j: PackedFloat32Array, k: float, damp: float, dt: float) -> void:
	if jx.size() != Moves.N:
		jx = j.duplicate()
		jv = PackedFloat32Array()
		jv.resize(Moves.N)
		return
	var c := 2.0 * sqrt(k) * damp
	var h := dt / 4.0
	for _s in 4:
		for i in Moves.N:
			jv[i] += (k * (j[i] - jx[i]) - c * jv[i]) * h
			jx[i] += jv[i] * h


func _set_joints() -> void:
	for i in 2:
		var sd: float = SIDE[i]
		arms[i].quaternion = Quaternion(Vector3.BACK, deg_to_rad(jx[Moves.AF + i])) \
			* Quaternion(Vector3.RIGHT, -sd * deg_to_rad(jx[Moves.AO + i])) \
			* Quaternion(Vector3.UP, sd * deg_to_rad(jx[Moves.AT + i]))
		elbows[i].rotation.z = deg_to_rad(maxf(0.0, jx[Moves.EL + i]))
		legs[i].quaternion = Quaternion(Vector3.BACK, deg_to_rad(jx[Moves.LF + i])) \
			* Quaternion(Vector3.RIGHT, -sd * deg_to_rad(jx[Moves.LO + i])) \
			* Quaternion(Vector3.UP, -sd * deg_to_rad(jx[Moves.LT + i]))
		knees[i].rotation.z = -deg_to_rad(maxf(0.0, jx[Moves.KN + i]))
	chest.rotation.z = deg_to_rad(jx[Moves.SP])
	ribs.rotation.z = deg_to_rad(jx[Moves.RI])
	neck.rotation.z = deg_to_rad(jx[Moves.HD])


## The feet: pointed in the air, flat on the ground (or on tiptoe) when they hold her.
func _set_feet() -> void:
	for i in 2:
		var toe := deg_to_rad(jx[Moves.TOE + i])
		var b := knees[i].global_basis
		var level := atan2(-b.x.y, b.y.y) if b.y.y > 0.1 else 0.0
		level = clampf(level, -0.9, 0.9)
		ankles[i].rotation.z = lerpf(0.0, level, _flat[i]) - toe


func record_marks() -> void:
	mark_prev = mark_pos.duplicate()
	mark_pos.clear()
	for n: String in RAG_NAMES:
		mark_pos.append((marks[n] as Node3D).global_position)


func pelvis_pos() -> Vector3:
	if not ragdoll.is_empty():
		return ragdoll.p[RAG_NAMES.find("pelvis")]
	return hips.global_position


## Her centre of mass: what flies along an arc, and what she turns around.
const MASS := {"head": 0.09, "neck": 0.24, "pelvis": 0.27, "knL": 0.1, "knR": 0.1, "ftL": 0.045, "ftR": 0.045,
	"elL": 0.035, "elR": 0.035, "hdL": 0.02, "hdR": 0.02}


func mass_centre() -> Vector3:
	var c := Vector3.ZERO
	for n: String in MASS:
		c += (marks[n] as Node3D).global_position * float(MASS[n])
	return c


# ------------------------------------------------------------------ pose

## Places the body for this frame. p comes from GymEvent.pose() (or a menu pose). Metres, degrees:
##   ground: x, z, yaw, pitch, twist, j, ph ("F" feet, "H" hands, "A" air + fu, apex, lh, land_y)
##   air: her centre of mass at x, y. bar: her hands at x, y. ragdoll: a fall.
func apply(p: Dictionary, dt: float) -> void:
	t += dt
	dt = clampf(dt, 1.0 / 240.0, 1.0 / 30.0)
	if p.type == "ragdoll":
		airborne = false
		if ragdoll.is_empty():
			_start_ragdoll(p.get("push", Vector3.ZERO))
		_step_ragdoll(dt)
		return
	if not ragdoll.is_empty():
		ragdoll = {}
		rag.visible = false
		jx.clear()
		slip = Vector3.ZERO
		_mode = ""
		_low_y = 9.0
		_head_p = Vector3.INF
	body.visible = true

	# 1) joints: close behind the routine, with a breath when she just stands
	var moving: bool = p.type != "ground" or p.get("plant", false)
	_chase(p.j, 1500.0 if moving else 420.0, 1.0 if moving else 0.8, dt)
	_set_joints()
	if not moving:
		ribs.rotation.z += 0.02 * sin(t * 2.2)

	# 2) how the whole body is turned
	body.quaternion = Quaternion(Vector3.UP, p.get("yaw", 0.0)) * Quaternion(Vector3.BACK, -deg_to_rad(p.pitch))
	spin.rotation = Vector3(0, deg_to_rad(p.twist), 0)
	_set_feet()

	# 3) what holds her
	var ph: String = p.ph if p.type == "ground" else ("bar" if p.type == "bar" else "A")
	airborne = ph == "A"
	match ph:
		"bar":
			_on_bar(Vector3(p.x, p.y, 0), p.get("hold", 0.5), dt)
		"A":
			_in_air(p, dt)
		_:
			_on_ground(p, dt)
	# the fingers close around the bar, not on the vault table nor on the hand that lets go
	for i in 2:
		var fist: bool = p.type == "bar" and p.get("grip", [false, false])[i]
		hands[i].scale = hands[i].scale.lerp(HAND_FIST if fist else HAND_OPEN, 1.0 - exp(-dt * 25.0))
	_mode = ph if ph in ["bar", "A"] else ("Fplant" if p.get("plant", false) else "F")
	placed = body.position
	var pts := contacts()
	_low_y = minf(minf(pts[0].y, pts[1].y), minf(pts[2].y, pts[3].y))
	for i in 2:
		var s := soles()[i]
		var high: float = s.y - float(ground.call(s.x, s.z, s.y + 0.1))
		var want := 1.0 if ph == "F" and high < 0.05 else 0.0
		_flat[i] = lerpf(_flat[i], want, 1.0 - exp(-dt * 30.0))
	_swing_pony(dt)
	record_marks()


## Hands on the bar (or the vault table): the body hangs from them or stands on them.
## right: how much the right hand holds her (0.5: both hands, 1: the left one is free).
func _on_bar(at: Vector3, right: float, dt: float) -> void:
	var l := elbows[0].global_transform * GRIP
	var r := elbows[1].global_transform * GRIP
	var held := l.lerp(r, right)
	held.z = (l.z + r.z) / 2.0          # she stays in the middle of the bar
	body.position += at - held
	# her feet must clear the mat (Guillaume, 2026-11-30): the body can't move, so the hips bend
	var want := 0.0
	var ref_y := sole_y() + 0.15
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
	_melt("bar", dt, 14.0)


## Flying: her centre of mass follows an arc, nothing else holds her.
func _in_air(p: Dictionary, dt: float) -> void:
	var c := mass_centre()
	var at: Vector3
	if p.type == "air":
		at = Vector3(p.x, p.y, 0)
	else:
		if _mode != "A":
			_off_h = (c - body.position + placed).y
		var land: float = p.get("land_y", ground.call(p.x, p.z, _off_h + 0.3)) + float(p.lh)
		var u: float = p.fu
		at = Vector3(p.x, lerpf(_off_h, land, u) + 4.0 * float(p.apex) * u * (1.0 - u), p.z)
	body.position += at - c
	_melt("A", dt, 9.0)
	var d := maxf(foot_depth(sole_y() + 0.15), 0.0)
	body.position.y += d


## She is put somewhere else (a new routine, another apparatus): on top of what is there, the beam
## and not the mat under it.
func restart() -> void:
	_low_y = 9.0


## On her feet or her hands: the lowest one rests on the floor and doesn't slide.
func _on_ground(p: Dictionary, dt: float) -> void:
	var planted: bool = p.get("plant", false)
	# in a figure her weight is over the routine's spot; standing or walking, her trunk is
	var o := mass_centre() if planted else body.to_global(Vector3(0, -0.44, 0))
	body.position += Vector3(p.x - o.x, 0.0, p.z - o.z)
	var pts := contacts()
	var up := -INF
	var low := 0
	for i in 4:
		var d: float = float(ground.call(pts[i].x, pts[i].z, _low_y + 0.15)) - pts[i].y
		if d > up:
			up = d
			low = i
	var y := body.position.y + up + float(p.get("hop", 0.0))
	body.position.y = y
	if planted and _mode == "Fplant" and low == _plant:
		# hold the foot or hand that carries her where it touched down
		var hold := _plant_at - contacts()[low]
		slip = Vector3(hold.x, slip.y * exp(-dt * 14.0), hold.z).limit_length(0.45)
		body.position += slip
	else:
		_melt("Fplant" if planted else "F", dt, 7.0)
		_plant = low
		_plant_at = contacts()[low]
	body.position.y = maxf(body.position.y, y)


## When what holds her changes, the body must not jump: keep the difference and let it melt away.
func _melt(mode: String, dt: float, rate: float) -> void:
	if _mode != "" and _mode != mode:
		slip = placed - body.position
		if slip.length() > 0.6:
			slip = Vector3.ZERO            # she starts again somewhere else
	slip *= exp(-dt * rate)
	body.position += slip


func _swing_pony(dt: float) -> void:
	# hair hangs toward the real "down", and is flung outward when her head turns fast
	var hp := neck.global_position
	if _head_p == Vector3.INF:
		_head_p = hp
		_head_v = Vector3.ZERO
	var v := (hp - _head_p) / dt
	var w := 1.0 - exp(-dt * 25.0)
	var nv := _head_v.lerp(v.limit_length(8.0), w)
	var acc := ((nv - _head_v) / dt).limit_length(40.0)
	_head_p = hp
	_head_v = nv
	var dn: Vector3 = neck.global_basis.inverse() * (Vector3.DOWN * 9.8 - acc * 0.35 - nv * 0.9)
	var target := atan2(dn.x, -dn.y)
	target = _pony + wrapf(target - _pony, -PI, PI)
	for _s in 2:
		_pony_v += (70.0 * (target - _pony) - 5.0 * _pony_v) * dt / 2.0
		_pony += _pony_v * dt / 2.0
	# not through her head or her back
	if _pony > 0.25 or _pony < -2.9:
		_pony = clampf(_pony, -2.9, 0.25)
		_pony_v *= -0.3
	pony.rotation.z = _pony


func _turn_legs(a: float) -> void:
	for i in 2:
		legs[i].quaternion = Quaternion(Vector3.BACK, a) * legs[i].quaternion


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


## What can hold her on the floor: both feet, then both hands.
func contacts() -> Array[Vector3]:
	var out := soles()
	for h: String in ["hdL", "hdR"]:
		out.append((marks[h] as Node3D).global_transform * Vector3(0, -0.02, 0) - Vector3(0, 0.018, 0))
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
