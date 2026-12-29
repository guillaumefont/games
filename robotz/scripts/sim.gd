class_name Sim
extends RefCounted
## The fight, with no node and no randomness: same builds and same inputs give the same fight.
## Ground plane is Vector2(x, z); heights are y. Angle a faces Vector2(sin a, cos a), like the models (+Z).

const DT := 1.0 / 60.0
const TIME_LIMIT := 60.0
const ARENA := 14.0
const PILLARS := [Vector2(6.2, 4.6), Vector2(-6.2, 4.6), Vector2(6.2, -4.6), Vector2(-6.2, -4.6)]
const PILLAR_R := 1.25
const PILLAR_H := 2.5
## Aim assist: it corrects shots at anything this close to where the robot faces (radians).
const ASSIST := 0.9
const FALL_TIME := 0.9
const FALLEN_H := 0.25

class Part:
	var id := ""           # "corps", "tete", "bras" or "bas"
	var index := 0
	var hp := 0.0
	var max_hp := 0.0
	var at := Vector3.ZERO # from the robot's centre: arms, body, head turn with the torso, the bottom with the heading
	var r := 0.5
	var burn := 0.0        # seconds left
	var burn_dps := 0.0
	func alive() -> bool: return hp > 0.0

class Weapon:
	var type := ""
	var part := 0          # index of the part that holds it
	var at := Vector3.ZERO # from the robot's centre, bottom height not included
	var cd := 0.0
	var firing := false
	var target := -1
	var spin := 0.0        # 0..1, weapons with a `lancement`
	var beam := 0.0        # seconds of beam left
	var end := Vector3.ZERO  # where the beam stops

class Robot:
	var build := {}
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var heading := 0.0
	var torso := 0.0
	var parts: Array[Part] = []
	var weapons: Array[Weapon] = []
	var move := Vector2.ZERO  # input, length 0..1
	var fire := false         # input
	var fallen := false
	var beaten := false       # the fight is over: it stops firing
	var stun := 0.0
	var slow := 0.0           # seconds left, after a taser
	var slow_to := 1.0
	var brake := 1.0          # its own beam slows it down
	var push := Vector2.ZERO  # knock-back, fades out
	var r := 1.35
	var top_speed := 5.0
	var turn := 4.0
	var rate := 1.0
	func base_h() -> float: return FALLEN_H if fallen else float(Parts.BAS[build.bas].hauteur)
	func body() -> Part: return parts[0]
	func head() -> Part: return parts[1]
	func world(p: Part) -> Vector3:
		if p.id == "bas":
			return _spin(p.at, heading)
		return _spin(p.at + Vector3(0, base_h(), 0), torso)
	func muzzle(w: Weapon) -> Vector3:
		return _spin(w.at + Vector3(0, base_h(), 0), torso)
	func _spin(v: Vector3, a: float) -> Vector3:
		var q := v.rotated(Vector3.UP, a)
		return Vector3(pos.x + q.x, q.y, pos.y + q.z)
	func health() -> float:
		var a := 0.0
		var b := 0.0
		for p in parts:
			a += maxf(p.hp, 0.0)
			b += p.max_hp
		return a / b
	func lost_legs() -> int:
		var n := 0
		for p in parts:
			if p.id == "bas" and not p.alive():
				n += 1
		return n

class Shot:
	var owner := 0
	var type := ""
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 0.0
	var id := 0
	var target := -1   # part the aim assist chose

var robots: Array[Robot] = []
var shots: Array[Shot] = []
var time := 0.0
var over := false
var winner := -1       # 0, 1, or -1 for a draw
var cause := ""        # "tete", "corps" or "temps"
var events := []       # what happened since the view last cleared it
var _next := 1


func _init(a: Dictionary, b: Dictionary) -> void:
	robots = [_robot(a, Vector2(0, 9), PI), _robot(b, Vector2(0, -9), 0.0)]


func _robot(b: Dictionary, pos: Vector2, facing: float) -> Robot:
	var r := Robot.new()
	r.build = b.duplicate(true)
	r.pos = pos
	r.heading = facing
	r.torso = facing
	var corps: Dictionary = Parts.CORPS[b.corps]
	var bas: Dictionary = Parts.BAS[b.bas]
	var f := Parts.speed_factor(Parts.weight(b), bas.charge)
	r.r = corps.rayon
	r.top_speed = bas.vitesse * f
	r.turn = {"pattes": 4.6, "roues": 3.4, "jambes": 3.0}[b.bas] * sqrt(f)
	r.rate = Parts.rhythm(b)
	var h: float = corps.hauteur
	_part(r, "corps", 0, corps.pv, Vector3(0, h * 0.55, 0), 0.95 if b.corps == "compact" else 1.2)
	_part(r, "tete", 0, Parts.TETES[b.tete].pv, Vector3(0, h + 0.5, 0), 0.5)
	for i in b.bras.size():
		var port: Vector3 = PartData.PORTS[Parts.arm_model(b, i)] + Vector3(0, h + 0.03, 0)
		_part(r, "bras", i, Parts.BRAS[b.bras[i]].pv, port + Vector3(0, -0.2, -0.15), 0.55)
		_weapon(r, b.armes.bras[i], 2 + i, port)
	if b.armes.corps != "":
		var mount := Parts.body_mount(b)
		_weapon(r, b.armes.corps, 0, PartData.PORTS[mount])
	if b.armes.tete != "":
		_weapon(r, b.armes.tete, 1, PartData.PORTS["support_tete_" + b.tete] + Vector3(0, h + 0.03, 0))
	for i in int(bas.nombre):
		_part(r, "bas", i, bas.pv, bottom_at(b.bas, i), 0.55 if b.bas != "pattes" else 0.4)
	return r


## Middle of one leg or wheel, from the robot's centre on the ground.
static func bottom_at(bas: String, i: int) -> Vector3:
	match bas:
		"jambes":
			return Vector3(0.9 if i == 0 else -0.9, 1.0, 0)
		"roues":
			return Vector3(0.98 if i % 2 == 0 else -0.98, 0.55, 0.72 if i < 2 else -0.72)
	var a := TAU * (i + 0.5) / 6.0
	return Vector3(sin(a) * 1.5, 0.45, cos(a) * 1.5)


func _part(r: Robot, id: String, index: int, hp: float, at: Vector3, radius: float) -> void:
	var p := Part.new()
	p.id = id
	p.index = index
	p.hp = hp
	p.max_hp = hp
	p.at = at
	p.r = radius
	r.parts.append(p)


func _weapon(r: Robot, type: String, part: int, at: Vector3) -> void:
	if type == "":
		return
	var w := Weapon.new()
	w.type = type
	w.part = part
	w.at = at + Vector3(0, 0.3, 0)
	w.cd = 0.15 * r.weapons.size()   # so the guns do not all fire on the same frame
	r.weapons.append(w)


static func dir(a: float) -> Vector2:
	return Vector2(sin(a), cos(a))


static func angle_of(v: Vector2) -> float:
	return atan2(v.x, v.y)


## The part an attacker hits from where it stands: the body (or the bottom, for close weapons) from the
## front, the arm from its side, the head from behind.
func target_part(me: int, type: String) -> int:
	var a := robots[me]
	var d := robots[1 - me]
	var rel := wrapf(angle_of(a.pos - d.pos) - d.torso, -PI, PI)
	var close: bool = Parts.ARMES[type].genre in ["contact", "cone", "arc"]
	if absf(rel) > 1.95:
		return 1
	if absf(rel) > 0.7:
		var side := signf(rel)
		for i in d.parts.size():
			var p := d.parts[i]
			if p.id == "bras" and p.alive() and signf(p.at.x) == side:
				return i
	if (close or absf(rel) > 0.7) and not d.fallen:
		var leg := _nearest_leg(d, a.pos)
		if leg >= 0:
			return leg
	return 0


func _nearest_leg(d: Robot, from: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in d.parts.size():
		var p := d.parts[i]
		if p.id == "bas" and p.alive():
			var w := d.world(p)
			var q := Vector2(w.x, w.z).distance_squared_to(from)
			if q < bd:
				bd = q
				best = i
	return best


## True when a pillar stands between two points on the ground.
func blocked(a: Vector2, b: Vector2) -> bool:
	for p in PILLARS:
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < PILLAR_R:
			return true
	return false


func gap() -> float:
	return robots[0].pos.distance_to(robots[1].pos) - robots[0].r - robots[1].r


func step() -> void:
	if over:
		return
	time += DT
	for i in 2:
		_move(i)
	_separate()
	for i in 2:
		_shoot(i)
	_fly()
	for i in 2:
		_burn(i)
	_check_end()


func _move(i: int) -> void:
	var r := robots[i]
	r.stun = maxf(0.0, r.stun - DT)
	var want := r.move.limit_length(1.0) if r.stun == 0.0 else Vector2.ZERO
	var bas: Dictionary = Parts.BAS[r.build.bas]
	var top := r.top_speed * (1.0 - 0.1 * r.lost_legs())
	if r.fallen:
		top = 1.3
	r.slow = maxf(0.0, r.slow - DT)
	top *= r.brake * (r.slow_to if r.slow > 0.0 else 1.0)
	if r.build.bas == "roues" and not r.fallen:
		# wheels only roll forward: the robot has to turn round
		var v := r.vel.dot(dir(r.heading))
		if want.length() > 0.1:
			var off := wrapf(angle_of(want) - r.heading, -PI, PI)
			r.heading += clampf(off, -3.6 * DT, 3.6 * DT)
			v = move_toward(v, want.length() * top * clampf(1.15 - absf(off) / 2.2, 0.25, 1.0), bas.accel * DT)
		else:
			v = move_toward(v, 0.0, bas.accel * 1.3 * DT)
		r.vel = dir(r.heading) * v
	else:
		r.vel = r.vel.move_toward(want * top, bas.accel * DT)
		if want.length() > 0.1:
			r.heading += clampf(wrapf(angle_of(want) - r.heading, -PI, PI), -7.0 * DT, 7.0 * DT)
	r.pos += (r.vel + r.push) * DT
	r.push = r.push.move_toward(Vector2.ZERO, 26.0 * DT)
	# the torso follows the way the robot goes, or the opponent while the fire button is held
	var to := robots[1 - i].pos - r.pos
	var aim := r.torso
	if r.fire:
		aim = angle_of(to)
	elif want.length() > 0.1:
		aim = angle_of(want)
	if r.stun == 0.0:
		r.torso = wrapf(r.torso + clampf(wrapf(aim - r.torso, -PI, PI), -r.turn * DT, r.turn * DT), -PI, PI)


func _separate() -> void:
	var a := robots[0]
	var b := robots[1]
	var d := b.pos - a.pos
	var over_by := a.r + b.r - d.length()
	if over_by > 0.0:
		var n := d.normalized() if d.length() > 0.01 else Vector2(0, 1)
		var wa := Parts.weight(a.build)
		var wb := Parts.weight(b.build)
		a.pos -= n * over_by * wb / (wa + wb)
		b.pos += n * over_by * wa / (wa + wb)
	for r in robots:
		for p in PILLARS:
			var q: Vector2 = r.pos - p
			var m := PILLAR_R + r.r * 0.8
			if q.length() < m:
				r.pos = p + (q.normalized() if q.length() > 0.01 else Vector2(1, 0)) * m
		r.pos = r.pos.limit_length(ARENA - r.r)


func _shoot(i: int) -> void:
	var r := robots[i]
	var e := robots[1 - i]
	var off := absf(wrapf(angle_of(e.pos - r.pos) - r.torso, -PI, PI))
	r.brake = 1.0
	for wi in r.weapons.size():
		var w := r.weapons[wi]
		var spec: Dictionary = Parts.ARMES[w.type]
		w.cd = maxf(0.0, w.cd - DT * r.rate)
		w.firing = false
		w.target = -1
		var able := r.parts[w.part].alive() and r.stun == 0.0
		if spec.has("lancement"):
			w.spin = clampf(w.spin + (DT / float(spec.lancement) if able and r.fire else -DT * 1.5), 0.0, 1.0)
		if not able:
			w.beam = 0.0
			continue
		var in_reach := false
		match spec.genre:
			"contact":
				in_reach = gap() <= spec.portee and off < 1.1
			"cone", "arc":
				in_reach = gap() <= spec.portee and off < 0.6 and not blocked(r.pos, e.pos)
			_:
				in_reach = off < ASSIST and gap() <= spec.portee
		if in_reach:
			w.target = target_part(i, w.type)
		if w.beam > 0.0:
			_beam(i, w, wi, spec)
			continue
		if not r.fire:
			continue
		w.firing = true
		if w.cd > 0.0 or w.spin < 1.0 and spec.has("lancement"):
			continue
		match spec.genre:
			"contact":
				# the hammer waits for something to hit, the saw just turns
				if not in_reach and spec.has("pousse"):
					continue
				w.cd += spec.rythme
				if in_reach:
					if spec.has("pousse"):
						events.append({"t": "frappe", "robot": i, "arme": w.type, "w": wi, "pos": e.world(e.parts[w.target])})
						e.push += (e.pos - r.pos).normalized() * spec.pousse * 12.0 / (6.0 + Parts.weight(e.build) * 0.5)
					_hurt(1 - i, w.target, spec.degats, w.type)
			"cone":
				w.cd += spec.rythme
				if in_reach:
					_hurt(1 - i, w.target, spec.degats, "feu")
					_hurt(1 - i, 0, spec.degats * 0.5, "feu")
					var p := e.parts[w.target]
					p.burn = spec.duree
					p.burn_dps = spec.brulure
			"arc":
				if not in_reach:
					continue
				w.cd += spec.rythme
				e.slow = 1.0
				e.slow_to = spec.ralentit
				events.append({"t": "eclair", "robot": i, "arme": w.type, "w": wi, "pos": r.muzzle(w), "fin": e.world(e.parts[w.target])})
				_hurt(1 - i, w.target, spec.degats, w.type)
			"perce":
				w.cd += spec.rythme
				_pierce(i, w, wi, spec)
			"rayon":
				w.cd += spec.repos + spec.tenue
				w.beam = spec.tenue
				events.append({"t": "rayon", "robot": i, "arme": w.type, "w": wi, "pos": r.muzzle(w)})
			"gerbe":
				w.cd += spec.rythme
				for n in 7:
					_launch(i, w, wi, spec, (n - 3) * 0.085, [0.0, 0.05, -0.04][n % 3])
			_:
				w.cd += spec.rythme
				_launch(i, w, wi, spec)
		if spec.has("recul"):
			r.push -= dir(r.torso) * float(spec.recul)


## Where an instant shot goes: towards the target, or straight ahead without one.
func _line(i: int, w: Weapon) -> Vector3:
	var r := robots[i]
	if w.target >= 0:
		return (robots[1 - i].world(robots[1 - i].parts[w.target]) - r.muzzle(w)).normalized()
	return Vector3(sin(r.torso), 0, cos(r.torso))


## First pillar, wall or ground a ray meets.
func ray_end(from: Vector3, d: Vector3, reach: float) -> Vector3:
	var n := int(reach / 0.25)
	for k in n:
		var q := from + d * 0.25 * (k + 1)
		var g := Vector2(q.x, q.z)
		if q.y <= 0.05 or g.length() > ARENA + 0.5:
			return q
		if q.y < PILLAR_H:
			for p in PILLARS:
				if g.distance_to(p) < PILLAR_R:
					return q
	return from + d * reach


## Parts of a robot that a segment crosses, nearest first.
func _crossed(e: Robot, a: Vector3, b: Vector3, extra: float) -> Array:
	var out := []
	for k in e.parts.size():
		if not e.parts[k].alive():
			continue
		var c := e.world(e.parts[k])
		if Geometry3D.get_closest_point_to_segment(c, a, b).distance_to(c) <= e.parts[k].r + extra:
			out.append(k)
	out.sort_custom(func(x, y): return a.distance_squared_to(e.world(e.parts[x])) < a.distance_squared_to(e.world(e.parts[y])))
	return out


func _pierce(i: int, w: Weapon, wi: int, spec: Dictionary) -> void:
	var from := robots[i].muzzle(w)
	var end := ray_end(from, _line(i, w), float(spec.portee) + 4.0)
	var hits := _crossed(robots[1 - i], from, end, 0.45)
	events.append({"t": "perce", "robot": i, "arme": w.type, "w": wi, "pos": from, "fin": end, "touche": not hits.is_empty()})
	for k in hits:
		_hurt(1 - i, k, float(spec.degats) * (1.0 if k == w.target else 0.4), w.type)


func _beam(i: int, w: Weapon, _wi: int, spec: Dictionary) -> void:
	var before := int(w.beam / float(spec.rythme))
	w.beam = maxf(0.0, w.beam - DT)
	w.firing = true
	robots[i].brake = spec.frein
	var e := robots[1 - i]
	var from := robots[i].muzzle(w)
	w.end = ray_end(from, _line(i, w), float(spec.portee) + 4.0)
	var hit := -1
	var on := _crossed(e, from, w.end, 0.1)
	if w.target in on:
		hit = w.target
	elif not on.is_empty():
		hit = on[0]
	if hit >= 0:
		w.end = e.world(e.parts[hit])
		if int(w.beam / float(spec.rythme)) != before:
			_hurt(1 - i, hit, spec.degats, w.type)


## side and up turn the shot away from its target, for a spray.
func _launch(i: int, w: Weapon, wi: int, spec: Dictionary, side := 0.0, up := 0.0) -> void:
	var r := robots[i]
	var e := robots[1 - i]
	var s := Shot.new()
	s.owner = i
	s.type = w.type
	s.pos = r.muzzle(w)
	s.id = _next
	s.target = w.target if side == 0.0 else -1
	_next += 1
	var d := Vector3(sin(r.torso), 0, cos(r.torso))
	if w.target >= 0:
		var at := e.world(e.parts[w.target])
		# the assist leads a moving target, but not fully: a robot that keeps moving is harder to hit
		var lead := s.pos.distance_to(at) / float(spec.vitesse) * 0.75
		at += Vector3(e.vel.x, 0, e.vel.y) * lead
		d = (at - s.pos).normalized()
	if side != 0.0:
		d = (d.rotated(Vector3.UP, side) + Vector3(0, up, 0)).normalized()
	s.vel = d * spec.vitesse
	s.life = (float(spec.portee) + (5.0 if side == 0.0 and spec.genre != "gerbe" else 2.5)) / float(spec.vitesse)
	shots.append(s)
	if side == 0.0:
		events.append({"t": "tir", "robot": i, "arme": w.type, "w": wi, "pos": s.pos, "dir": d})


func _fly() -> void:
	var kept: Array[Shot] = []
	for s in shots:
		var a := s.pos
		var b := a + s.vel * DT
		s.life -= DT
		var e := robots[1 - s.owner]
		var hit := -1
		var best := INF
		var on_target := _still_on_target(s, e)
		for i in e.parts.size():
			var p := e.parts[i]
			if not p.alive() or (on_target and i != s.target):
				continue
			var c := e.world(p)
			var rad := p.r + (0.15 if s.type == "roquettes" else 0.05)
			var q := Geometry3D.get_closest_point_to_segment(c, a, b)
			if q.distance_to(c) <= rad and a.distance_to(q) < best:
				best = a.distance_to(q)
				hit = i
		var stop := hit >= 0 or s.life <= 0.0 or b.y <= 0.05 or Vector2(b.x, b.z).length() > ARENA + 0.6
		if not stop and b.y < PILLAR_H:
			for p in PILLARS:
				if Vector2(b.x, b.z).distance_to(p) < PILLAR_R:
					stop = true
		s.pos = b
		if not stop:
			kept.append(s)
			continue
		var spec: Dictionary = Parts.ARMES[s.type]
		if hit >= 0:
			_hurt(1 - s.owner, hit, spec.degats, s.type)
			if spec.has("pousse"):
				e.push += Vector2(s.vel.x, s.vel.z).normalized() * float(spec.pousse)
		if spec.genre == "roquette":
			for i in e.parts.size():
				if i != hit and e.parts[i].alive():
					var dist := e.world(e.parts[i]).distance_to(b)
					if dist < spec.souffle:
						_hurt(1 - s.owner, i, spec.degats * 0.35 * (1.0 - dist / spec.souffle * 0.5), "souffle")
		events.append({"t": "impact", "arme": s.type, "pos": b, "touche": hit >= 0, "id": s.id})
	shots = kept


## A shot that is still heading for the part the assist chose is not stopped by the parts in front of it.
## If the target moved away, the shot hits whatever it meets.
func _still_on_target(s: Shot, e: Robot) -> bool:
	if s.target < 0 or not e.parts[s.target].alive():
		return false
	var to := e.world(e.parts[s.target]) - s.pos
	var n := s.vel.normalized()
	return to.dot(n) > 0.0 and (to - n * to.dot(n)).length() <= e.parts[s.target].r


func _burn(i: int) -> void:
	for pi in robots[i].parts.size():
		var p := robots[i].parts[pi]
		if p.burn > 0.0 and p.alive():
			p.burn -= DT
			_hurt(i, pi, p.burn_dps * DT, "brulure")


func _hurt(who: int, pi: int, amount: float, by: String) -> void:
	var r := robots[who]
	var p := r.parts[pi]
	if not p.alive() or over:
		return
	p.hp -= amount
	if by != "brulure":
		events.append({"t": "touche", "robot": who, "piece": pi, "par": by, "degats": amount})
	if p.alive():
		return
	p.hp = 0.0
	events.append({"t": "casse", "robot": who, "piece": pi})
	if p.id == "bas" and not r.fallen and r.lost_legs() * 2 >= int(Parts.BAS[r.build.bas].nombre):
		r.fallen = true
		r.stun = FALL_TIME
		events.append({"t": "chute", "robot": who})


func _check_end() -> void:
	var down := [false, false]
	for i in 2:
		down[i] = not robots[i].body().alive() or not robots[i].head().alive()
	if down[0] or down[1]:
		over = true
		winner = -1 if down[0] and down[1] else (1 if down[0] else 0)
		var loser := robots[0 if down[0] else 1]
		cause = "tete" if not loser.head().alive() else "corps"
	elif time >= TIME_LIMIT:
		over = true
		cause = "temps"
		var d := robots[0].health() - robots[1].health()
		winner = -1 if absf(d) < 0.001 else (0 if d > 0.0 else 1)
	if over:
		for r in robots:
			r.beaten = true
		events.append({"t": "fin"})
