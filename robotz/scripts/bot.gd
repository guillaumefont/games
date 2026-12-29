class_name Bot
extends RefCounted
## Drives a robot of the fight. Deterministic: it only looks at the fight and at its own clock.

var me := 1
var level := 1.0      # 0 = slow and hesitant, 1 = reacts at once
var _wait := 0.0
var _side := 1.0
var _move := Vector2.ZERO
var _fire := false
var _t := 0.0


func _init(who: int, lvl: float) -> void:
	me = who
	level = lvl
	_side = 1.0 if who == 0 else -1.0


## Distance the robot wants to keep: close if its strongest weapon still working is a close one.
func wanted_gap(sim: Sim) -> float:
	var far := 0.0
	var near := 0.0
	var reach := 0.0
	for w in sim.robots[me].weapons:
		if not sim.robots[me].parts[w.part].alive():
			continue
		var s: Dictionary = Parts.ARMES[w.type]
		if s.genre in Parts.PRES:
			near += s.force
			reach = maxf(reach, s.portee) if reach == 0.0 else minf(reach, s.portee)
		else:
			far += s.force
	return reach * 0.6 if near * 1.4 >= far and near > 0.0 else 6.0


func think(sim: Sim) -> void:
	var r := sim.robots[me]
	_t += Sim.DT
	_wait -= Sim.DT
	if _wait <= 0.0:
		_wait = lerpf(0.5, 0.1, level)
		_decide(sim)
	r.move = _move
	r.fire = _fire


func _decide(sim: Sim) -> void:
	var r := sim.robots[me]
	var e := sim.robots[1 - me]
	var to := e.pos - r.pos
	var n := to.normalized()
	var g := sim.gap()
	var want := wanted_gap(sim)
	# changes side now and then, more often when it is good
	if fmod(_t, lerpf(5.0, 2.6, level)) < 0.12 and _t > 1.0:
		_side = -_side
	var side := Vector2(-n.y, n.x) * _side
	var push := clampf((g - want) / 2.0, -1.0, 1.0)
	var m := n * push + side * (1.0 - 0.6 * absf(push))
	# steps aside from a rocket
	if level >= 0.45:
		for s in sim.shots:
			if s.owner != me and s.type in ["roquettes", "canon"]:
				var rel := r.pos - Vector2(s.pos.x, s.pos.z)
				var v := Vector2(s.vel.x, s.vel.z).normalized()
				if rel.length() < 7.0 and rel.dot(v) > 0.0:
					var perp := Vector2(-v.y, v.x)
					m += perp * (1.0 if rel.dot(perp) >= 0.0 else -1.0) * 1.8 * level
	# goes round pillars and away from the wall
	for p in Sim.PILLARS:
		var q: Vector2 = r.pos - p
		var free := q.length() - Sim.PILLAR_R - r.r
		if free < 1.6 and m.dot(q) < 0.0:
			var t := Vector2(-q.y, q.x).normalized()
			m = t * signf(t.dot(m) + 0.001) + q.normalized() * 0.35
	if r.pos.length() > Sim.ARENA - r.r - 1.5 and m.dot(r.pos) > 0.0:
		m = m - r.pos.normalized() * m.dot(r.pos.normalized()) * 1.4
		if m.length() < 0.3:
			_side = -_side
	_move = m.limit_length(1.0) * lerpf(0.6, 1.0, level)
	_fire = g < 14.0 and (level > 0.5 or fmod(_t, 2.4) < lerpf(1.2, 2.2, level * 2.0))
