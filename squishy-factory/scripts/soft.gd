class_name Soft
extends RefCounted
## The soft part of a squishy: up to four fingers, each a dent that comes back slowly, and a springy
## squash. The deformation itself is done by shaders/soft.gdshaderinc.

var at := PackedVector4Array()
var towards := PackedVector4Array()
var held := [false, false, false, false]
var depth := [0.0, 0.0, 0.0, 0.0]
var pull := [0.0, 0.0, 0.0, 0.0]  # slime that sticks to the finger as it leaves: how high it still goes
var goal := [0.0, 0.0, 0.0, 0.0]
var motion := [0.0, 0.0, 0.0, 0.0]  # how far each dent went during the last update, along or across
var sink := 16.0                # how fast it gives way under the finger: slowly at first, then more, then less
var rise := 1.1                 # how slowly it comes back
var mats: Array[ShaderMaterial] = []
var _floor := 0.0
var _sq := 1.0
var _vs := 0.0
var _lean := 0.0
var _vl := 0.0
var _still := false
var _speed := [0.0, 0.0, 0.0, 0.0]
var _across := [0.0, 0.0, 0.0, 0.0]


func _init(ground: float) -> void:
	_floor = ground
	for i in 4:
		at.append(Vector4(9, 9, 9, 0))
		towards.append(Vector4(0, -1, 0, .4))


func add(m: ShaderMaterial) -> ShaderMaterial:
	mats.append(m)
	m.set_shader_parameter("ground", _floor)
	_send(m)
	return m


func press(p: Vector3, n: Vector3, wide := .42, deep := .55) -> int:
	var i := 0
	for k in range(1, 4):   # the free finger whose dent is the shallowest
		if (9.0 if held[k] else depth[k]) < (9.0 if held[i] else depth[i]):
			i = k
	at[i] = Vector4(p.x, p.y, p.z, depth[i])
	towards[i] = Vector4(-n.x, -n.y, -n.z, wide)
	held[i] = true
	pull[i] = 0.0
	_speed[i] = 0.0
	goal[i] = deep
	_still = false
	return i


func move(i: int, p: Vector3, n: Vector3) -> void:
	var a := at[i]
	_vl += clampf((p.x - a.x) * .8, -.2, .2)
	_across[i] += Vector3(p.x - a.x, p.y - a.y, p.z - a.z).length() * .25
	at[i] = a.lerp(Vector4(p.x, p.y, p.z, a.w), .5)
	towards[i] = towards[i].lerp(Vector4(-n.x, -n.y, -n.z, towards[i].w), .3)
	_still = false


func release(i: int) -> void:
	if held[i]:
		held[i] = false
		_vs += .6 * depth[i]


## The finger leaves and the slime sticks to it: a peak that falls back.
func stretch(i: int, high: float) -> void:
	release(i)
	pull[i] = high
	_still = false


func bounce(v := 2.0) -> void:
	_vs -= v
	_still = false


func shake(v: float) -> void:
	_vs += v
	_still = false


func update(dt: float) -> void:
	if _still:
		motion.fill(0.0)
		return
	var moving := false
	for i in 4:
		var was: float = depth[i]
		if held[i]:
			# a spring without any bounce
			var gap: float = depth[i] - goal[i]
			var k: float = (_speed[i] + sink * gap) * dt
			_speed[i] = (_speed[i] - sink * k) * exp(-sink * dt)
			depth[i] = goal[i] + (gap + k) * exp(-sink * dt)
		elif pull[i] > 0:
			depth[i] = move_toward(depth[i], -pull[i], dt * 4.5)
			if depth[i] == -pull[i]:
				pull[i] = 0.0
		elif depth[i] < 0:
			depth[i] = minf(0, depth[i] + dt * (.1 - depth[i] * 5))
		else:
			depth[i] = maxf(0, depth[i] - dt * (.12 + depth[i] * 1.6) / rise)
		at[i].w = depth[i]
		motion[i] = depth[i] - was + _across[i]
		_across[i] = 0.0
		moving = moving or held[i] or depth[i] != 0
	var n := maxi(1, ceili(dt / .012))
	var h := dt / n
	for k in n:
		_vs += (-(_sq - 1) * 160 - _vs * 9) * h
		_sq += _vs * h
		_vl += (-_lean * 130 - _vl * 7) * h
		_lean += _vl * h
	_sq = clampf(_sq, .55, 1.5)
	_lean = clampf(_lean, -.4, .4)
	_still = not moving and absf(_vs) + absf(_vl) + absf(_sq - 1) + absf(_lean) < .002
	for m in mats:
		_send(m)


func _send(m: ShaderMaterial) -> void:
	m.set_shader_parameter("dent_at", at)
	m.set_shader_parameter("dent_dir", towards)
	m.set_shader_parameter("squash", Vector3(1 / sqrt(_sq), _sq, _lean))
