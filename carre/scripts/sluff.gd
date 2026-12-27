class_name Sluff
extends RefCounted
## The loose snow a hard turn sets going on a steep slope: small streams that run down beside the rider,
## leave their track and die out where it flattens.

const MOST := 36
const RUB := 0.50                    # slopes under about 27 degrees do not let it run
const LAST := 4.5                    # s

var _at := PackedVector3Array()
var _v := PackedVector2Array()
var _age := PackedFloat32Array()


func clear() -> void:
	_at.clear()
	_v.clear()
	_age.clear()


## Snow pushed off at `at`, going `v`.
func start(at: Vector3, v: Vector2) -> void:
	if _at.size() < MOST:
		_at.append(at)
		_v.append(v)
		_age.append(0.0)


func step(dt: float, m: Mountain, trail: Trail, powder: Powder) -> void:
	for i in range(_at.size() - 1, -1, -1):
		var p := _at[i]
		var q := m.quick(p.x, p.z)
		var s2 := q.x * q.x + q.z * q.z
		var v := _v[i] - Vector2(q.x, q.z) * (Rider.G / (1.0 + s2) * dt)
		var l := v.length()
		v *= maxf(l - (RUB * Rider.G / sqrt(1.0 + s2) + 0.02 * l * l) * dt, 0.0) / maxf(l, 0.001)
		var to := Vector3(p.x + v.x * dt, 0.0, p.z + v.y * dt)
		_age[i] += dt
		if v.length() < 0.6 or _age[i] > LAST or m.ground(to.x, to.z).r > 0.6:
			_at.remove_at(i)
			_v.remove_at(i)
			_age.remove_at(i)
			continue
		to.y = m.height(to.x, to.z)
		_v[i] = v
		_at[i] = to
		if randf() < 0.30:
			trail.scrape(Vector2(to.x, to.z) - v * 0.25, Vector2(to.x, to.z), randf_range(0.18, 0.42), randf_range(-0.07, 0.05))
		if randf() < 0.30:
			powder.puff(to + Vector3(0, 0.1, 0), Vector3(v.x, 0.5 + randf(), v.y), randf_range(0.18, 0.45), randf_range(0.4, 0.8), 0.75)
