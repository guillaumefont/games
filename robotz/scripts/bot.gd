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
var _use := false
var foe := -1         # who it is after
var zone := -1        # zones mode: where it goes


func _init(who: int, lvl: float) -> void:
	me = who
	level = lvl
	_side = 1.0 if who % 2 == 0 else -1.0


## Distance the robot wants to keep: close if its strongest weapon still working is a close one.
func wanted_gap(sim: Sim) -> float:
	var far := 0.0
	var near := 0.0
	var reach := 0.0
	for w in sim.robots[me].weapons:
		var s: Dictionary = Parts.spec(w.type)
		if s.genre in Parts.PRES:
			near += s.force
			reach = maxf(reach, s.portee) if reach == 0.0 else minf(reach, s.portee)
		else:
			far += s.force
	return reach * 0.6 if near * 1.4 >= far and near > 0.0 else 6.0


func think(sim: Sim) -> void:
	var r := sim.robots[me]
	if r.out:
		return
	_t += Sim.DT
	_wait -= Sim.DT
	if _wait <= 0.0:
		_wait = lerpf(0.5, 0.1, level)
		_decide(sim)
	r.move = _move
	r.fire = _fire
	r.use = _use
	_use = false
	r.aim = sim.robots[foe].pos - r.pos if foe >= 0 and _fire else Vector2.ZERO


## The nearest opponent, but it does not change its mind for a small difference. A weak one attracts it.
func _choose(sim: Sim) -> int:
	var best := -1
	var score := INF
	for e in sim.enemies(me):
		var d := sim.gap(me, e.id) + e.life() * 4.0 - (5.0 if e.id == foe else 0.0) + (9.0 if Sim.hidden(sim.robots[me], e) else 0.0)
		if d < score:
			score = d
			best = e.id
	return best


## The zone to go to: near, not ours yet or attacked, and not the one where the others of the team already go.
func _post(sim: Sim) -> int:
	var r := sim.robots[me]
	var best := -1
	var score := INF
	for k in sim.zones.size():
		var z := sim.zones[k]
		var d := r.pos.distance_to(z.pos) - (4.0 if k == zone else 0.0)
		if z.team == r.team and z.near[1 - r.team] == 0:
			d += 22.0
		for o in sim.robots:
			if o.id != me and o.team == r.team and not o.out and o.pos.distance_to(z.pos) < Sim.ZONE_R + 2.0:
				d += 11.0
		if d < score:
			score = d
			best = k
	return best


func _decide(sim: Sim) -> void:
	var r := sim.robots[me]
	foe = _choose(sim)
	zone = _post(sim)
	if foe < 0 and zone >= 0:
		_move = (sim.way(r.pos, sim.zones[zone].pos) - r.pos).limit_length(1.0)
		_fire = false
		return
	if foe < 0:
		_move = Vector2.ZERO
		_fire = false
		return
	var e := sim.robots[foe]
	var to := e.pos - r.pos
	var n := to.normalized()
	var g := sim.gap(me, foe)
	var want := wanted_gap(sim)
	# changes side now and then, more often when it is good
	if fmod(_t, lerpf(5.0, 2.6, level)) < 0.12 and _t > 1.0:
		_side = -_side
	var hidden := Sim.hidden(r, e)
	if hidden or g > want + 4.0:
		n = (sim.way(r.pos, e.pos) - r.pos).normalized()
	var side := Vector2(-n.y, n.x) * _side
	var push := 1.0 if hidden else clampf((g - want) / 2.0, -1.0, 1.0)
	var m := n * push + side * (1.0 - 0.6 * absf(push) if g < 14.0 and not hidden else 0.0)
	if zone >= 0:
		# the zone first, the opponent from there
		var z := sim.zones[zone]
		var d := r.pos.distance_to(z.pos)
		if d > Sim.ZONE_R * 0.65:
			m = (sim.way(r.pos, z.pos) - r.pos).normalized() * 1.6 + m * (0.25 if d > Sim.ZONE_R else 0.5)
	# keeps away from its team mates, so they do not walk in one heap
	for o in sim.robots:
		if o.id != me and o.team == r.team and not o.out:
			var away := r.pos - o.pos
			if away.length() < 5.5:
				m += away.normalized() * (1.0 - away.length() / 5.5) * 1.2
	# steps aside from a rocket
	if level >= 0.45:
		for s in sim.shots:
			if sim.robots[s.owner].team != r.team and s.type in ["roquettes", "canon"]:
				var rel := r.pos - Vector2(s.pos.x, s.pos.z)
				var v := Vector2(s.vel.x, s.vel.z).normalized()
				if rel.length() < 7.0 and rel.dot(v) > 0.0:
					var perp := Vector2(-v.y, v.x)
					if r.module == "esquive" and level >= 0.3:
						_use = true
					m += perp * (1.0 if rel.dot(perp) >= 0.0 else -1.0) * 1.8 * level
	# slides along walls and the edge instead of pushing against them
	for w in Sim.walls:
		var q: Vector2 = r.pos - r.pos.clamp(w.position, w.end)
		var free := q.length() - r.r
		if free < 0.9 and m.dot(q) < 0.0:
			var t := Vector2(-q.y, q.x).normalized()
			var way := t.dot(m)
			m = t * (signf(way) if absf(way) > 0.15 else _side) + q.normalized() * 0.25
	for k in 2:
		var edge: float = [Sim.WIDE, Sim.LONG][k] - r.r - 1.2
		if absf(r.pos[k]) > edge and m[k] * r.pos[k] > 0.0:
			m[k] = -signf(r.pos[k]) * 0.3
			if absf(m[1 - k]) < 0.3:
				_side = -_side
	_move = m.limit_length(1.0) * lerpf(0.6, 1.0, level)
	_fire = g < 18.0 and not hidden and (level > 0.5 or fmod(_t, 2.4) < lerpf(1.2, 2.2, level * 2.0))
	# modules take it closer, over or round what stands between
	if r.module != "" and r.mod_cd <= 0.0 and r.mod_t <= 0.0 and r.y <= 0.0 and _move.length() > 0.4:
		var far := g > want + 7.0 or hidden
		_use = _use or far and r.module in ["saut", "ruee", "turbo", "coussin", "jetpack", "planeur", "teleport"] and fmod(_t, 6.0) < lerpf(0.4, 3.0, level)
