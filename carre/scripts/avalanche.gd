class_name Avalanche
extends Node3D
## A slab breaking loose, and what follows: a few hundred lumps of snow that slide on the real slope with
## friction and drag, crowd and push each other along, and pile up where it flattens. Set off by hard
## turns and landings on steep, wind-loaded snow; it carries off whoever it catches.

const N := 380
const WIDE := 66.0                   # of the slab (m)
const LONG := 44.0
const CRACK := 55.0                  # m/s at which the break runs through it
const MU := Vector2(0.32, 0.09)      # friction of moving snow: where it is flat, and once it flows on a slope
const DRAG := 0.0036                 # and what holds its speed at 25 to 35 m/s
const CELL := 5.0
const LUMPS := 3                     # drawn for each one worked out
const LOAD := 1.1                    # how much strain a slope takes
const REST := 150.0                  # s before the same place can go again

var mountain: Mountain
var cloud := Powder.new()            # its own, of big billows
var trail: Trail                     # where it leaves the slope scraped
var active := false
var middle := Vector3.ZERO           # of what is still moving
var front := Vector3.ZERO            # its lowest part
var moving := 0
var strain := 0.0
var now := 0.0
var _at := PackedVector3Array()
var _v := PackedVector3Array()
var _wait := PackedFloat32Array()    # until the crack gets there, then -1; -2 once it lies still
var _size := PackedFloat32Array()
var _turn := PackedVector3Array()
var _cells := {}                     # cell -> Vector3(how many, vx, vz)
var _gone := []                      # [place, when] of the last ones
var _mesh: MultiMesh
var _odd := 0
var _rng := RandomNumberGenerator.new()


func setup(m: Mountain, t: Trail = null) -> void:
	mountain = m
	trail = t
	cloud.count = 1100
	cloud.thick = 0.85
	add_child(cloud)
	_rng.seed = 12
	_at.resize(N)
	_v.resize(N)
	_wait.resize(N)
	_size.resize(N)
	_turn.resize(N)
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.mesh = _lump()
	_mesh.instance_count = N * LUMPS
	_mesh.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.90, 0.92, 0.95)
	mat.emission_enabled = true           # snow is never dark
	mat.emission = Color(0.16, 0.19, 0.24)
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # it all happens inside a cloud
	mi.custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))
	add_child(mi)


static func _lump() -> ArrayMesh:
	var a := Woods._boulder(1, 20, 11)
	var d := a.surface_get_arrays(0)
	d[Mesh.ARRAY_COLOR] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d)
	return out


## Can this place slide? Steep enough to go, not so steep that nothing stays, and deep.
func loaded(p: Vector3) -> bool:
	var q := mountain.quick(p.x, p.z)
	var steep := Vector2(q.x, q.z).length()
	if steep < 0.50 or steep > 1.25 or p.y < -120.0 or mountain.ground(p.x, p.z).g < 0.40:
		return false
	for g in _gone:
		if now - g[1] < REST and g[0].distance_to(p) < 130.0:
			return false
	return true


## The rider's step on the slope; true when it has just let go.
func feel(r: Rider, dt: float) -> bool:
	now += dt
	strain = maxf(strain - 0.05 * dt, 0.0)
	if active or r.strain <= 0.0:
		return false
	if loaded(r.pos):
		strain += r.strain
		if strain > LOAD:
			release(r.pos)
			return true
	return false


## The break opens a little above `at`.
func release(at: Vector3, above := 12.0) -> void:
	var q := mountain.quick(at.x, at.z)
	var down := Vector2(-q.x, -q.z).normalized()
	var side := down.orthogonal()
	var from := Vector2(at.x, at.z) - down * above
	strain = 0.0
	active = true
	moving = N
	_gone.append([at, now])
	if _gone.size() > 6:
		_gone.pop_front()
	for i in N:
		var a := _rng.randf_range(-0.5, 0.5)
		var b := _rng.randf()
		# the crown curves down at its ends
		var p := from + side * a * WIDE + down * (b * LONG + a * a * 34.0)
		_at[i] = Vector3(p.x, mountain.quick(p.x, p.y).y, p.y)
		_v[i] = Vector3.ZERO
		_wait[i] = p.distance_to(Vector2(at.x, at.z)) / CRACK + b * 0.35
		_size[i] = 0.25 + 0.75 * pow(_rng.randf(), 2.2)
		_turn[i] = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
	_mesh.visible_instance_count = N * LUMPS
	_place(0, 1)


func clear() -> void:
	active = false
	moving = 0
	strain = 0.0
	_mesh.visible_instance_count = 0
	cloud.clear()


## One physics step; the lumps take turns, half of them each time.
func step(dt: float) -> void:
	cloud.tick(dt)
	if not active:
		return
	_odd = 1 - _odd
	if _odd == 0:
		_count()
	var h := dt * 2.0
	for i in range(_odd, N, 2):
		var w := _wait[i]
		if w < -1.5:
			continue
		if w > 0.0:
			_wait[i] = maxf(w - h, 0.0)
			if _wait[i] == 0.0:
				_wait[i] = -1.0
				_puff(i, 0.6)
			continue
		var p := _at[i]
		var q := mountain.quick(p.x, p.z)
		var s2 := q.x * q.x + q.z * q.z
		var v := _v[i]
		var fast := v.length()
		var ax := -q.x / (1.0 + s2) * 9.81
		var az := -q.z / (1.0 + s2) * 9.81
		var hold := lerpf(MU.x, MU.y, smoothstep(0.02, 0.10, s2)) * 9.81 / sqrt(1.0 + s2) + DRAG * fast * fast
		# crowded: pushed towards where there is room, and dragged along by the others
		var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		var here: Vector3 = _cells.get(c, Vector3.ZERO)
		if here.x > 3.0:
			var gx: float = _cells.get(c - Vector2i(1, 0), Vector3.ZERO).x - _cells.get(c + Vector2i(1, 0), Vector3.ZERO).x
			var gz: float = _cells.get(c - Vector2i(0, 1), Vector3.ZERO).x - _cells.get(c + Vector2i(0, 1), Vector3.ZERO).x
			ax += gx * 0.55 + (here.y / here.x - v.x) * 0.8
			az += gz * 0.55 + (here.z / here.x - v.z) * 0.8
		v.x += ax * h
		v.z += az * h
		var l := Vector2(v.x, v.z).length()
		if l > 0.001:
			var keep := maxf(l - hold * h, 0.0) / l
			v.x *= keep
			v.z *= keep
			l *= keep
		p.x += v.x * h
		p.z += v.z * h
		var g := mountain.quick(p.x, p.z).y
		# they bounce over the ground they roll on
		p.y = maxf(p.y + v.y * h, g)
		if p.y <= g + 0.01:
			v.y = q.x * v.x + q.z * v.z + _rng.randf() * minf(l * 0.10, 2.2)
		else:
			v.y -= 9.81 * h
		_at[i] = p
		_v[i] = v
		_turn[i] += Vector3(v.z, 0.0, -v.x) * h * 0.6 / _size[i]
		if l < 0.7 and s2 < 0.20 or not mountain.inside(p.x, p.z, 8.0):
			_wait[i] = -2.0
			_v[i] = Vector3.ZERO
			_at[i].y = g + here.x * 0.05
		elif _rng.randf() < clampf(l / 20.0, 0.0, 1.0) * (0.16 if p.y < front.y + 14.0 else 0.025):       # most of it rolls up at the front
			_puff(i, clampf(l / 22.0, 0.3, 1.0))
		elif trail and l > 3.0 and _rng.randf() < 0.12:
			var to := Vector2(p.x, p.z)
			trail.scrape(to - Vector2(v.x, v.z).limit_length(24.0) * 0.4, to, _rng.randf_range(0.25, 0.7), _rng.randf_range(-0.10, 0.06))
	_place(_odd, 2)


func _puff(i: int, k: float) -> void:
	cloud.puff(_at[i] + Vector3(0, 1.0, 0), _v[i] * 2.6 + Vector3(_rng.randfn() * 5.0, 3.0 + 9.0 * _rng.randf() * k, _rng.randfn() * 5.0),
		lerpf(2.2, 5.0, k * _rng.randf_range(0.6, 1.0)), lerpf(2.2, 4.6, k), 0.97)


func _place(from: int, by: int) -> void:
	for i in range(from, N, by):
		for k in LUMPS:
			if _wait[i] < 0.0:
				var s := _size[i] * (1.0 - 0.28 * k)
				var a := i * 2.4 + k * 3.0
				var off := Vector3(cos(a), 0.0, sin(a)) * k * 1.3
				var q := mountain.quick(_at[i].x, _at[i].z)
				off.y = q.x * off.x + q.z * off.z + s * 0.25
				_mesh.set_instance_transform(i * LUMPS + k, Transform3D(Basis.from_euler(_turn[i] + Vector3(k, k * 2.0, 0)).scaled(Vector3.ONE * s), _at[i] + off))
			else:
				_mesh.set_instance_transform(i * LUMPS + k, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), _at[i]))


func _count() -> void:
	_cells.clear()
	moving = 0
	var sum := Vector3.ZERO
	var low := Vector3(0, INF, 0)
	for i in N:
		if _wait[i] >= 0.0:
			moving += 1
			continue
		var p := _at[i]
		var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		var was: Vector3 = _cells.get(c, Vector3.ZERO)
		_cells[c] = was + Vector3(1.0, _v[i].x, _v[i].z)
		if _wait[i] > -1.5:
			moving += 1
			sum += p
			if p.y < low.y:
				low = p
	if sum != Vector3.ZERO:
		middle = sum / maxf(moving, 1.0)
		front = low
	if moving < 12:
		active = false


## How much of it is round this point, and its speed there.
func at(p: Vector3) -> Array:
	if not active:
		return [0.0, Vector3.ZERO]
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var t := Vector3.ZERO
	for i in range(-1, 2):
		for j in range(-1, 2):
			t += _cells.get(c + Vector2i(i, j), Vector3.ZERO) * (1.0 if i == 0 and j == 0 else 0.45)
	if t.x < 1.0:
		return [0.0, Vector3.ZERO]
	var v := Vector3(t.y / t.x, 0.0, t.z / t.x)
	return [clampf(t.x / 9.0, 0.0, 1.0) * smoothstep(1.0, 5.0, v.length()), v]
