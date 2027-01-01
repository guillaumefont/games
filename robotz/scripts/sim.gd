class_name Sim
extends RefCounted
## The fight between two teams, with no node and no randomness: same builds and same inputs give the same fight.
## No time limit: it ends when every robot of a team is destroyed. Robot 0 is the player's.
## A robot has one life for all of it: no part breaks or falls off before the end.
## Ground plane is Vector2(x, z); heights are y. Angle a faces Vector2(sin a, cos a), like the models (+Z).

const DT := 1.0 / 60.0
## The platform: half its width (x) and half its length (z).
const WIDE := 24.0
const LONG := 42.0
## What gives cover: [middle x, middle z, half width, half depth, height, look]. Each one also stands on the other half,
## turned half a turn, so both teams have the same ground. The height is for the eye: everything stops shots.
const HALF := [[-13.0, 10.0, 3.1, 2.7, 5.2, "stack"], [13.0, 13.5, 2.7, 6.1, 5.2, "stack"], [0.0, 16.0, 4.6, 1.35, 3.4, "barrier"],
	[-19.6, 25.0, 2.7, 3.1, 7.8, "stack"], [17.5, 29.0, 3.1, 2.7, 5.2, "stack"], [8.5, 20.5, 1.7, 1.7, 4.6, "tank"],
	[-20.5, 4.5, 1.7, 3.1, 5.2, "stack"], [10.0, 2.5, 1.35, 3.0, 3.4, "barrier"], [-9.0, 20.5, 1.7, 1.7, 3.0, "crate"]]
## Free ground for the capture zones of the mode to come: A, B and C.
const ZONES := [Vector2(0, 27), Vector2(0, 0), Vector2(0, -27)]
const ZONE_R := 5.0
static var walls: Array[Rect2] = _walls()
static var _grid: AStarGrid2D
const CELL := 1.5
## Aim assist: how far beside an opponent the aim can be and still hit it (radians). The player aims.
const ASSIST := 0.14

class Weapon:
	var type := ""
	var at := Vector3.ZERO # from the robot's centre, bottom height not included
	var cd := 0.0
	var firing := false
	var foe := -1          # robot it can hit from here, -1 when none
	var spin := 0.0        # 0..1, weapons with a `lancement`
	var beam := 0.0        # seconds of beam left
	var end := Vector3.ZERO  # where the beam stops

class Robot:
	var id := 0
	var team := 0
	var out := false          # destroyed
	var build := {}
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var heading := 0.0
	var torso := 0.0
	var hp := 0.0
	var max_hp := 0.0
	var top := 3.0            # height of its head
	var burn := 0.0           # seconds left
	var burn_dps := 0.0
	var burn_by := -1         # robot that set it on fire
	var weapons: Array[Weapon] = []
	var move := Vector2.ZERO  # input, length 0..1
	var aim := Vector2.ZERO   # input: where to point the weapons, zero to follow the way it goes
	var fire := false         # input
	var chosen := -1          # input: one bit for each weapon that fires, -1 for all
	var beaten := false       # the fight is over: it stops firing
	var slow := 0.0           # seconds left, after a taser
	var slow_to := 1.0
	var brake := 1.0          # its own beam slows it down
	var push := Vector2.ZERO  # knock-back, fades out
	var r := 1.35
	var top_speed := 5.0
	var turn := 4.0
	var rate := 1.0
	var strength := 1.0       # of its arms, on the damage of its weapons
	func base_h() -> float: return Parts.BAS[build.bas].hauteur
	## Where weapons aim: the middle of the body.
	func heart() -> Vector3: return Vector3(pos.x, base_h() + float(Parts.CORPS[build.corps].hauteur) * 0.5, pos.y)
	func life() -> float: return maxf(0.0, hp / max_hp)
	func muzzle(w: Weapon) -> Vector3:
		return _spin(w.at + Vector3(0, base_h(), 0), torso)
	func _spin(v: Vector3, a: float) -> Vector3:
		var q := v.rotated(Vector3.UP, a)
		return Vector3(pos.x + q.x, q.y, pos.y + q.z)

class Shot:
	var owner := 0
	var type := ""
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 0.0
	var id := 0

var robots: Array[Robot] = []
var shots: Array[Shot] = []
var time := 0.0
var over := false
var winner := -1       # team 0 or 1, or -1 for a draw
var events := []       # what happened since the view last cleared it
var _next := 1


## a and b: one robot, or the list of the robots of a team.
func _init(a: Variant, b: Variant) -> void:
	var teams := [a if a is Array else [a], b if b is Array else [b]]
	for t in 2:
		var side := 1.0 if t == 0 else -1.0
		for i in teams[t].size():
			# the first one in the middle, the others beside it
			var x: float = [0.0, -7.0, 7.0, -14.0, 14.0][i]
			var r := _robot(teams[t][i], Vector2(x, side * (34.0 + absf(x) * 0.15)), PI if t == 0 else 0.0)
			r.id = robots.size()
			r.team = t
			robots.append(r)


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
	r.turn = {"pattes": 4.6, "roues": 3.4, "jambes": 3.0}[b.bas] * sqrt(f) * 1.7
	r.rate = Parts.rhythm(b)
	r.strength = Parts.strength(b)
	var h: float = corps.hauteur
	r.max_hp = Parts.solidity(b)
	r.hp = r.max_hp
	r.top = bas.hauteur + h + 0.9
	for place in Parts.weapon_places(b):
		if Parts.at(b, place) != "":
			_weapon(r, Parts.at(b, place), Parts.port(b, place) + Vector3(0, 0.3, 0))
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


func _weapon(r: Robot, type: String, at: Vector3) -> void:
	var w := Weapon.new()
	w.type = type
	w.at = at
	w.cd = 0.15 * r.weapons.size()   # so the guns do not all fire on the same frame
	r.weapons.append(w)


static func dir(a: float) -> Vector2:
	return Vector2(sin(a), cos(a))


static func angle_of(v: Vector2) -> float:
	return atan2(v.x, v.y)


static func _walls() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for side in [1.0, -1.0]:
		for h in HALF:
			out.append(Rect2(h[0] * side - h[2], h[1] * side - h[3], h[2] * 2.0, h[3] * 2.0))
	return out


## Where a segment enters a wall, 0 to 1, or 2 when it misses it.
static func enters(a: Vector2, b: Vector2, wall: Rect2) -> float:
	var d := b - a
	var from := 0.0
	var to := 1.0
	for k in 2:
		if absf(d[k]) < 0.00001:
			if a[k] < wall.position[k] or a[k] > wall.end[k]:
				return 2.0
			continue
		var t0 := (wall.position[k] - a[k]) / d[k]
		var t1 := (wall.end[k] - a[k]) / d[k]
		from = maxf(from, minf(t0, t1))
		to = minf(to, maxf(t0, t1))
	return from if from <= to else 2.0


## True when a wall stands between two points on the ground.
static func blocked(a: Vector2, b: Vector2, room := 0.0) -> bool:
	for w in walls:
		if enters(a, b, w.grow(room)) <= 1.0:
			return true
	return false


static func in_wall(p: Vector2) -> bool:
	for w in walls:
		if w.has_point(p):
			return true
	return false


## The next point to walk to on the way from a to b, round the walls.
static func way(a: Vector2, b: Vector2) -> Vector2:
	if not blocked(a, b, 1.5):
		return b
	if _grid == null:
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(-int(WIDE / CELL), -int(LONG / CELL), int(WIDE / CELL) * 2 + 1, int(LONG / CELL) * 2 + 1)
		_grid.cell_size = Vector2(CELL, CELL)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		for x in range(_grid.region.position.x, _grid.region.end.x):
			for y in range(_grid.region.position.y, _grid.region.end.y):
				var p := Vector2(x, y) * CELL
				if absf(p.x) > WIDE - 1.3 or absf(p.y) > LONG - 1.3 or walls.any(func(w): return w.grow(1.4).has_point(p)):
					_grid.set_point_solid(Vector2i(x, y))
	var path := _grid.get_point_path(_open(a), _open(b))
	if path.size() < 2:
		return b
	var to := path[1]
	for k in range(2, mini(path.size(), 14)):
		if blocked(a, path[k], 1.2):
			break
		to = path[k]
	return to


## The nearest free square of the grid.
static func _open(p: Vector2) -> Vector2i:
	var c := Vector2i((p / CELL).round()).clamp(_grid.region.position, _grid.region.end - Vector2i.ONE)
	var best := c
	var near := INF
	for x in range(-3, 4):
		for y in range(-3, 4):
			var q := c + Vector2i(x, y)
			if _grid.is_in_boundsv(q) and not _grid.is_point_solid(q) and p.distance_to(Vector2(q) * CELL) < near:
				near = p.distance_to(Vector2(q) * CELL)
				best = q
	return best


func gap(i := 0, j := 1) -> float:
	return robots[i].pos.distance_to(robots[j].pos) - robots[i].r - robots[j].r


func enemies(i: int) -> Array[Robot]:
	return robots.filter(func(r): return r.team != robots[i].team and not r.out)


## How far the aim of a robot is from the edge of another one (radians), 0 when it points at it.
func off_aim(r: Robot, e: Robot) -> float:
	var to := e.pos - r.pos
	return maxf(0.0, absf(wrapf(angle_of(to) - r.torso, -PI, PI)) - atan2(e.r * 0.8, maxf(to.length(), 0.1)))


## The opponent a weapon would hit now, or -1: in reach and in front of it, the best aimed at first.
func find_foe(i: int, spec: Dictionary) -> int:
	var r := robots[i]
	var wide: float = {"contact": 0.75, "cone": 0.35, "arc": 0.35}.get(spec.genre, ASSIST)
	var best := -1
	var score := INF
	for e in enemies(i):
		var g := gap(i, e.id)
		var off := off_aim(r, e)
		if g > spec.portee or off > wide:
			continue
		if spec.genre != "contact" and blocked(r.pos, e.pos):
			continue
		if off + g * 0.02 < score:
			score = off + g * 0.02
			best = e.id
	return best


func step() -> void:
	if over:
		return
	time += DT
	var n := robots.size()
	for i in n:
		if not robots[i].out:
			_move(i)
	_separate()
	for i in n:
		if not robots[i].out:
			_shoot(i)
	_fly()
	for i in n:
		if not robots[i].out:
			_burn(i)
	_check_end()


func _move(i: int) -> void:
	var r := robots[i]
	var want := r.move.limit_length(1.0)
	var bas: Dictionary = Parts.BAS[r.build.bas]
	var top := r.top_speed
	r.slow = maxf(0.0, r.slow - DT)
	top *= r.brake * (r.slow_to if r.slow > 0.0 else 1.0)
	if r.build.bas == "roues":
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
	# the torso points where the player aims, or follows the way the robot goes
	var aim := r.torso
	if r.aim.length() > 0.1:
		aim = angle_of(r.aim)
	elif r.fire:
		pass
	elif want.length() > 0.1:
		aim = angle_of(want)
	r.torso = wrapf(r.torso + clampf(wrapf(aim - r.torso, -PI, PI), -r.turn * DT, r.turn * DT), -PI, PI)


func _separate() -> void:
	for i in robots.size():
		for j in range(i + 1, robots.size()):
			var a := robots[i]
			var b := robots[j]
			if a.out or b.out:
				continue
			var d := b.pos - a.pos
			var over_by := a.r + b.r - d.length()
			if over_by > 0.0:
				var n := d.normalized() if d.length() > 0.01 else Vector2(0, 1)
				var wa := Parts.weight(a.build)
				var wb := Parts.weight(b.build)
				a.pos -= n * over_by * wb / (wa + wb)
				b.pos += n * over_by * wa / (wa + wb)
	for r in robots:
		for w in walls:
			var near := r.pos.clamp(w.position, w.end)
			var q := r.pos - near
			if near == r.pos:
				# pushed inside: out by the nearest side
				var outs := [Vector2(w.position.x - r.pos.x, 0), Vector2(w.end.x - r.pos.x, 0), Vector2(0, w.position.y - r.pos.y), Vector2(0, w.end.y - r.pos.y)]
				outs.sort_custom(func(x, y): return x.length() < y.length())
				r.pos += outs[0] + outs[0].normalized() * r.r * 0.8
			elif q.length() < r.r * 0.8:
				r.pos = near + q.normalized() * r.r * 0.8
		r.pos = r.pos.clamp(-Vector2(WIDE - r.r, LONG - r.r), Vector2(WIDE - r.r, LONG - r.r))


func _shoot(i: int) -> void:
	var r := robots[i]
	r.brake = 1.0
	for wi in r.weapons.size():
		var w := r.weapons[wi]
		var spec: Dictionary = Parts.spec(w.type)
		w.cd = maxf(0.0, w.cd - DT * r.rate)
		w.firing = false
		w.foe = -1
		var fire := r.fire and bool(r.chosen >> wi & 1)
		if spec.has("lancement"):
			w.spin = clampf(w.spin + (DT / float(spec.lancement) if fire else -DT * 1.5), 0.0, 1.0)
		w.foe = find_foe(i, spec)
		var in_reach := w.foe >= 0
		var e: Robot = robots[w.foe] if in_reach else null
		if w.beam > 0.0:
			_beam(i, w, wi, spec)
			continue
		if not fire:
			continue
		w.firing = true
		if w.cd > 0.0 or w.spin < 1.0 and spec.has("lancement"):
			continue
		match spec.genre:
			"contact":
				# the hammer waits for something to hit, the saw just turns
				if not in_reach and w.type == "pilon":
					continue
				w.cd += spec.rythme
				if in_reach:
					if spec.has("pousse"):
						events.append({"t": "frappe", "robot": i, "arme": w.type, "w": wi, "pos": e.heart()})
						e.push += (e.pos - r.pos).normalized() * spec.pousse * 12.0 / (6.0 + Parts.weight(e.build) * 0.5)
					_hurt(w.foe, spec.degats, w.type, i)
			"cone":
				w.cd += spec.rythme
				if in_reach:
					_hurt(w.foe, spec.degats, "feu", i)
					e.burn = spec.duree
					e.burn_by = i
					e.burn_dps = spec.brulure
			"arc":
				if not in_reach:
					continue
				w.cd += spec.rythme
				e.slow = 1.0
				e.slow_to = spec.ralentit
				events.append({"t": "eclair", "robot": i, "arme": w.type, "w": wi, "pos": r.muzzle(w), "fin": e.heart()})
				_hurt(w.foe, spec.degats, w.type, i)
			"perce":
				w.cd += spec.rythme
				_pierce(i, w, wi, spec)
			"rayon":
				w.cd += spec.repos + spec.tenue
				w.beam = spec.tenue
				events.append({"t": "rayon", "robot": i, "arme": w.type, "w": wi, "pos": r.muzzle(w)})
			_:
				w.cd += spec.rythme
				var side := 0.0
				if spec.has("ecart"):
					# always the same little pattern, there is no luck
					side = float(spec.ecart) * [0.0, 1.0, -0.6, 0.5, -1.0][_next % 5]
				_launch(i, w, wi, spec, side)
		if spec.has("recul"):
			r.push -= dir(r.torso) * float(spec.recul)


## Where a shot goes: towards the target, or without one where the robot aims, down to chest height at the
## end of its reach.
func _line(i: int, w: Weapon) -> Vector3:
	var r := robots[i]
	if w.foe >= 0:
		return (robots[w.foe].heart() - r.muzzle(w)).normalized()
	return _ahead(r, w)


func _ahead(r: Robot, w: Weapon) -> Vector3:
	var reach: float = Parts.spec(w.type).portee
	return Vector3(sin(r.torso) * reach, minf(0.0, 1.6 - r.muzzle(w).y), cos(r.torso) * reach).normalized()


## First wall (as high as needed, so it always gives cover) or ground a ray meets.
func ray_end(from: Vector3, d: Vector3, reach: float) -> Vector3:
	var n := int(reach / 0.25)
	for k in n:
		var q := from + d * 0.25 * (k + 1)
		var g := Vector2(q.x, q.z)
		if q.y <= 0.05 or in_wall(g):
			return q
	return from + d * reach


## True when a segment touches a robot: an upright post as wide as its body.
func touches(e: Robot, a: Vector3, b: Vector3, extra: float) -> bool:
	var post := Geometry3D.get_closest_points_between_segments(a, b, Vector3(e.pos.x, 0.5, e.pos.y), Vector3(e.pos.x, e.top, e.pos.y))
	return post[0].distance_to(post[1]) <= e.r * 0.85 + extra


## The opponents that a segment crosses, nearest first.
func _crossed(i: int, a: Vector3, b: Vector3, extra: float) -> Array[Robot]:
	var out := enemies(i).filter(func(e): return touches(e, a, b, extra))
	out.sort_custom(func(x, y): return a.distance_squared_to(x.heart()) < a.distance_squared_to(y.heart()))
	return out


func _pierce(i: int, w: Weapon, wi: int, spec: Dictionary) -> void:
	var from := robots[i].muzzle(w)
	var end := ray_end(from, _line(i, w), float(spec.portee) + 4.0)
	var hits := _crossed(i, from, end, 0.2)
	events.append({"t": "perce", "robot": i, "arme": w.type, "w": wi, "pos": from, "fin": end, "touche": not hits.is_empty()})
	for e in hits:
		_hurt(e.id, spec.degats, w.type, i)


func _beam(i: int, w: Weapon, _wi: int, spec: Dictionary) -> void:
	var before := int(w.beam / float(spec.rythme))
	w.beam = maxf(0.0, w.beam - DT)
	w.firing = true
	robots[i].brake = spec.frein
	var from := robots[i].muzzle(w)
	w.end = ray_end(from, _line(i, w), float(spec.portee) + 4.0)
	var on := _crossed(i, from, w.end, 0.0)
	if on.is_empty():
		return
	w.end = on[0].heart()
	if int(w.beam / float(spec.rythme)) != before:
		_hurt(on[0].id, spec.degats, w.type, i)


## side turns the shot away from its target (radians).
func _launch(i: int, w: Weapon, wi: int, spec: Dictionary, side := 0.0) -> void:
	var r := robots[i]
	var s := Shot.new()
	s.owner = i
	s.type = w.type
	s.pos = r.muzzle(w)
	s.id = _next
	_next += 1
	var d := _ahead(r, w)
	if w.foe >= 0:
		var e := robots[w.foe]
		var at := e.heart()
		# the assist leads a moving target, but not fully: a robot that keeps moving is harder to hit
		var lead := s.pos.distance_to(at) / float(spec.vitesse) * 0.75
		at += Vector3(e.vel.x, 0, e.vel.y) * lead
		d = (at - s.pos).normalized()
	if side != 0.0:
		d = d.rotated(Vector3.UP, side)
	s.vel = d * spec.vitesse
	s.life = (float(spec.portee) + (2.0 if spec.has("ecart") else 5.0)) / float(spec.vitesse)
	shots.append(s)
	events.append({"t": "tir", "robot": i, "arme": w.type, "w": wi, "pos": s.pos, "dir": d})


func _fly() -> void:
	var kept: Array[Shot] = []
	for s in shots:
		var a := s.pos
		var b := a + s.vel * DT
		s.life -= DT
		var e: Robot = null
		var best := INF
		for o in enemies(s.owner):
			var d := Vector2(b.x, b.z).distance_to(o.pos)
			if d < o.r + 2.0 and d < best and touches(o, a, b, 0.15 if s.type == "roquettes" else 0.05):
				best = d
				e = o
		var stop := e != null or s.life <= 0.0 or b.y <= 0.05 or in_wall(Vector2(b.x, b.z))
		s.pos = b
		if not stop:
			kept.append(s)
			continue
		var spec: Dictionary = Parts.spec(s.type)
		if e:
			_hurt(e.id, spec.degats, s.type, s.owner)
			if spec.has("pousse"):
				e.push += Vector2(s.vel.x, s.vel.z).normalized() * float(spec.pousse)
		if spec.genre == "roquette":
			for o in enemies(s.owner):
				var dist := maxf(0.0, Vector2(b.x, b.z).distance_to(o.pos) - o.r)
				if o != e and dist < spec.souffle:
					_hurt(o.id, spec.degats * 0.7 * (1.0 - dist / spec.souffle * 0.5), "souffle", s.owner)
		events.append({"t": "impact", "arme": s.type, "pos": b, "touche": e != null, "id": s.id})
	shots = kept


func _burn(i: int) -> void:
	var r := robots[i]
	if r.burn > 0.0:
		r.burn -= DT
		_hurt(i, r.burn_dps * DT, "brulure", r.burn_by)


func _hurt(who: int, amount: float, by: String, from := -1) -> void:
	var r := robots[who]
	if r.out or over:
		return
	if from >= 0:
		amount *= robots[from].strength
	r.hp -= amount
	if by != "brulure":
		events.append({"t": "touche", "robot": who, "par": by, "degats": amount, "de": from})
	if r.hp > 0.0:
		return
	r.hp = 0.0
	r.out = true
	r.beaten = true
	r.fire = false
	r.vel = Vector2.ZERO
	for w in r.weapons:
		w.beam = 0.0
		w.firing = false
		w.foe = -1
	events.append({"t": "mort", "robot": who, "de": from})


func _check_end() -> void:
	var left := [0, 0]
	for r in robots:
		left[r.team] += 0 if r.out else 1
	if left[0] > 0 and left[1] > 0:
		return
	winner = 0 if left[0] > 0 else 1 if left[1] > 0 else -1
	over = true
	for r in robots:
		r.beaten = true
	events.append({"t": "fin"})
