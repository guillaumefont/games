class_name Sim
extends RefCounted
## The fight between two teams, with no node and no randomness: same builds and same inputs give the same fight.
## No time limit. Two modes: destroy every robot of the other team, or hold the zones A, B and C, where a destroyed robot
## comes back after a while and the first team with enough points wins. Robot 0 is the player's.
## A robot has one life for all of it: no part breaks or falls off before the end.
## Ground plane is Vector2(x, z); heights are y. Angle a faces Vector2(sin a, cos a), like the models (+Z).

const DT := 1.0 / 60.0
## The platform: half its width (x) and half its length (z).
const WIDE := 24.0
const LONG := 42.0
## What gives cover: [middle x, middle z, half width, half depth, height, look]. Each one also stands on the other half,
## turned half a turn, so both teams have the same ground. Between robots on the ground a wall stops
## every shot, however low it is; its height counts once the shooter or its target is up in the air or on a wall.
const HALF := [[-13.0, 10.0, 3.1, 2.7, 5.2, "stack"], [13.0, 13.5, 2.7, 6.1, 5.2, "stack"], [0.0, 16.0, 4.6, 1.35, 3.4, "barrier"],
	[-19.6, 25.0, 2.7, 3.1, 7.8, "stack"], [17.5, 29.0, 3.1, 2.7, 5.2, "stack"], [8.5, 20.5, 1.7, 1.7, 4.6, "tank"],
	[-20.5, 4.5, 1.7, 3.1, 5.2, "stack"], [10.0, 2.5, 1.35, 3.0, 3.4, "barrier"], [-9.0, 20.5, 1.7, 1.7, 3.0, "crate"]]
## Free ground for the capture zones: A, B and C.
const ZONES := [Vector2(0, 27), Vector2(0, 0), Vector2(0, -27)]
const ZONE_R := 5.0
const GOAL := 150.0          # points to win: one a second for each zone held
const TAKE := 3.0            # seconds for one robot to take a free zone, twice that from the other team
const BACK := 6.0            # seconds before a destroyed robot is back, in the zones mode
const SAFE := 2.0            # seconds during which nothing hurts it then
static var walls: Array[Rect2] = _walls()
static var _grid: AStarGrid2D
const GRAVITY := 22.0
const STEP := 0.6            # a robot this little under the top of a wall gets onto it
const PAD_R := 1.7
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
	var back := 0.0           # zones mode: seconds before it returns
	var safe := 0.0           # just back: nothing hurts it
	var home := Vector2.ZERO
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
	var y := 0.0              # height of its feet
	var vy := 0.0
	var leap := Vector2.ZERO  # speed in a jump, until it lands
	var module := ""          # on its back
	var use := false          # input: switch the module on
	var mod_t := 0.0          # seconds it still works
	var mod_cd := 0.0         # seconds before it can be used again
	var mod_dir := Vector2.ZERO
	var mod_from := Vector3.ZERO
	var mod_to := Vector3.ZERO   # end of the hook, or the beacon
	var push := Vector2.ZERO  # knock-back, fades out
	var r := 1.35
	var top_speed := 5.0
	var turn := 4.0
	var rate := 1.0
	var strength := 1.0       # of its arms, on the damage of its weapons
	func base_h() -> float: return Parts.BAS[build.bas].hauteur
	## Where weapons aim: the middle of the body.
	func heart() -> Vector3: return Vector3(pos.x, y + base_h() + float(Parts.CORPS[build.corps].hauteur) * 0.5, pos.y)
	func on(what: String) -> bool: return module == what and mod_t > 0.0
	## Carried by its module: it gives way to the others instead of pushing them.
	func carried() -> bool: return leap != Vector2.ZERO or mod_t > 0.0 and module in ["esquive", "ruee", "turbo", "coussin", "grappin", "jetpack", "planeur"]
	func life() -> float: return maxf(0.0, hp / max_hp)
	func muzzle(w: Weapon) -> Vector3:
		return _spin(w.at + Vector3(0, y + base_h(), 0), torso)
	func _spin(v: Vector3, a: float) -> Vector3:
		var q := v.rotated(Vector3.UP, a)
		return Vector3(pos.x + q.x, q.y, pos.y + q.z)

class Zone:
	var pos := Vector2.ZERO
	var team := -1            # who holds it, -1 for nobody
	var own := 0.0            # 1 all for team 0, -1 all for team 1
	var near := [0, 0]        # robots of each team in it
	## Two opponents in it: nobody takes it.
	func fought() -> bool: return near[0] > 0 and near[1] > 0

class Shot:
	var owner := 0
	var type := ""
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 0.0
	var id := 0
	var high := false         # can pass over walls

var robots: Array[Robot] = []
var shots: Array[Shot] = []
var pads := []         # springboards on the ground: {"pos", "team", "t"}
var zones: Array[Zone] = []   # empty when the aim is to destroy the other team
var score := [0.0, 0.0]
var time := 0.0
var over := false
var winner := -1       # team 0 or 1, or -1 for a draw
var events := []       # what happened since the view last cleared it
var _next := 1


## a and b: one robot, or the list of the robots of a team.
func _init(a: Variant, b: Variant, with_zones := false) -> void:
	var teams := [a if a is Array else [a], b if b is Array else [b]]
	for t in 2:
		var side := 1.0 if t == 0 else -1.0
		for i in teams[t].size():
			# the first one in the middle, the others beside it
			var x: float = [0.0, -7.0, 7.0, -14.0, 14.0][i]
			var r := _robot(teams[t][i], Vector2(x, side * (34.0 + absf(x) * 0.15)), PI if t == 0 else 0.0)
			r.id = robots.size()
			r.team = t
			r.home = r.pos
			robots.append(r)
	if with_zones:
		for p in ZONES:
			var z := Zone.new()
			z.pos = p
			zones.append(z)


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
	r.module = b.dos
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


static func height(i: int) -> float:
	return HALF[i % HALF.size()][4]


## The part of a segment inside a wall, from 0 to 1. Above 1 when it misses it.
static func across(a: Vector2, b: Vector2, wall: Rect2) -> Vector2:
	var d := b - a
	var from := 0.0
	var to := 1.0
	for k in 2:
		if absf(d[k]) < 0.00001:
			if a[k] < wall.position[k] or a[k] > wall.end[k]:
				return Vector2(2, 2)
			continue
		var t0 := (wall.position[k] - a[k]) / d[k]
		var t1 := (wall.end[k] - a[k]) / d[k]
		from = maxf(from, minf(t0, t1))
		to = minf(to, maxf(t0, t1))
	return Vector2(from, to) if from <= to else Vector2(2, 2)


static func enters(a: Vector2, b: Vector2, wall: Rect2) -> float:
	return across(a, b, wall).x


## True when a wall stands between two points on the ground.
static func blocked(a: Vector2, b: Vector2, room := 0.0) -> bool:
	for w in walls:
		if enters(a, b, w.grow(room)) <= 1.0:
			return true
	return false


## The same between two robots, one of them maybe in the air or on a container.
static func hidden(a: Robot, b: Robot) -> bool:
	if a.y < 0.5 and b.y < 0.5:
		return blocked(a.pos, b.pos)
	var ya := a.y + a.top * 0.7
	var yb := b.heart().y
	for i in walls.size():
		var t := across(a.pos, b.pos, walls[i])
		if t.x <= 1.0 and minf(lerpf(ya, yb, t.x), lerpf(ya, yb, t.y)) < height(i):
			return true
	return false


## True when a wall stops a shot at this point.
static func stops(p: Vector3, high: bool) -> bool:
	for i in walls.size():
		if walls[i].has_point(Vector2(p.x, p.z)) and (not high or p.y < height(i)):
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
		var g := gap(i, e.id) + maxf(0.0, absf(e.y - r.y) - 1.5)
		var off := off_aim(r, e)
		if g > spec.portee or off > wide:
			continue
		if spec.genre != "contact" and hidden(r, e):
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
			_module(i)
			_move(i)
	_separate()
	_springs()
	for i in n:
		if not robots[i].out:
			_rise(i)
	for i in n:
		if not robots[i].out:
			_shoot(i)
	_fly()
	for i in n:
		if not robots[i].out:
			_burn(i)
	_hold()
	_check_end()


func _move(i: int) -> void:
	var r := robots[i]
	var want := r.move.limit_length(1.0)
	var bas: Dictionary = Parts.BAS[r.build.bas]
	var top := r.top_speed
	r.slow = maxf(0.0, r.slow - DT)
	if r.on("turbo"):
		# a straight line that only bends a little
		if want.length() > 0.1:
			r.mod_dir = dir(angle_of(r.mod_dir) + clampf(wrapf(angle_of(want) - angle_of(r.mod_dir), -PI, PI), -0.9 * DT, 0.9 * DT))
		want = r.mod_dir
		top = maxf(top * 2.1, 10.0)
	elif r.on("coussin"):
		top = maxf(top * 1.9, 9.5)
	elif r.on("jetpack"):
		top = maxf(top * 1.2, 6.5)
	elif r.on("planeur"):
		top = 9.5
		if want.length() < 0.2:
			want = r.mod_dir
	top *= r.brake * (r.slow_to if r.slow > 0.0 else 1.0)
	if r.leap != Vector2.ZERO or r.on("esquive") or r.on("ruee") or r.on("turbo"):
		# thrown: nothing but the module decides
		if r.leap != Vector2.ZERO:
			r.leap = r.leap.move_toward(want * r.leap.length(), 6.0 * DT)
			r.vel = r.leap
		else:
			r.vel = r.vel.move_toward(r.mod_dir * (top if r.module == "turbo" else 21.0), 160.0 * DT)
	elif r.on("grappin"):
		r.vel = Vector2.ZERO
	elif r.on("coussin") or r.on("jetpack") or r.on("planeur"):
		r.vel = r.vel.move_toward(want * top, (15.0 if r.module == "coussin" else 18.0) * DT)
		if want.length() > 0.1:
			r.heading += clampf(wrapf(angle_of(want) - r.heading, -PI, PI), -4.0 * DT, 4.0 * DT)
	elif r.build.bas == "roues":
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


## Switches the module on, and makes it work.
func _module(i: int) -> void:
	var r := robots[i]
	var use := r.use
	r.use = false
	if r.module == "":
		return
	var spec: Dictionary = Parts.MODULES[r.module]
	r.mod_cd = maxf(0.0, r.mod_cd - DT)
	if r.mod_t > 0.0:
		r.mod_t = maxf(0.0, r.mod_t - DT)
		if r.module == "balise" and use:
			_jump_to(i, Vector2(r.mod_to.x, r.mod_to.z), r.mod_to.y)
			r.mod_t = 0.0
		elif r.module == "grappin":
			# the height goes first, so that it comes over the edge
			var all := r.mod_from.distance_to(r.mod_to)
			var k := minf(1.0, 1.0 - (r.mod_t - float(spec.duree) + all / 24.0) / (all / 24.0))
			var p := Vector2(r.mod_from.x, r.mod_from.z).lerp(Vector2(r.mod_to.x, r.mod_to.z), k)
			r.pos = p
			r.y = lerpf(r.mod_from.y, r.mod_to.y, minf(1.0, k * 1.4))
			r.vy = 0.0
			if k >= 1.0:
				r.mod_t = 0.0
		elif r.module == "planeur" and r.y <= 0.0 and r.vy <= 0.0:
			r.mod_t = 0.0
		if r.mod_t <= 0.0:
			r.mod_cd = spec.recharge
			if r.module in ["esquive", "ruee"]:
				r.vel = r.vel.limit_length(r.top_speed)
		return
	if not use or r.mod_cd > 0.0:
		return
	var ahead := r.move.normalized() if r.move.length() > 0.1 else dir(r.torso)
	r.mod_dir = ahead
	match r.module:
		"saut":
			_launch_robot(r, ahead, 16.5, 10.0)
		"esquive":
			# to the side it walks to, else the side of its number
			var side := Vector2(-dir(r.torso).y, dir(r.torso).x)
			r.mod_dir = side * (signf(side.dot(r.move)) if absf(side.dot(r.move)) > 0.1 else 1.0 if i % 2 == 0 else -1.0)
		"planeur":
			r.vy = 10.5
		"grappin":
			var to := _hook(r, spec.portee)
			if to == Vector3.INF:
				events.append({"t": "refus", "robot": i})
				return
			r.mod_from = Vector3(r.pos.x, r.y, r.pos.y)
			r.mod_to = to
		"teleport":
			var to := _landing(r, ahead, spec.portee)
			if to == r.pos:
				events.append({"t": "refus", "robot": i})
				return
			_jump_to(i, to, 0.0)
		"balise":
			r.mod_to = Vector3(r.pos.x, r.y, r.pos.y)
		"tremplin":
			var at := r.pos + dir(r.torso) * (r.r + PAD_R + 0.4)
			if not _free(at, PAD_R):
				at = r.pos
			pads.append({"pos": at, "team": r.team, "t": spec.duree})
	events.append({"t": "module", "robot": i, "quoi": r.module, "pos": Vector3(r.pos.x, r.y, r.pos.y), "fin": r.mod_to})
	r.mod_t = spec.duree if r.module != "tremplin" else 0.0
	if r.mod_t <= 0.0:
		r.mod_cd = spec.recharge


static func _launch_robot(r: Robot, way_: Vector2, up: float, speed: float) -> void:
	r.vy = up
	r.leap = way_ * speed


func _jump_to(i: int, to: Vector2, y: float) -> void:
	var r := robots[i]
	events.append({"t": "teleport", "robot": i, "pos": r.heart(), "fin": Vector3(to.x, y + 1.5, to.y)})
	r.pos = to
	r.y = y
	r.vy = 0.0
	r.vel = Vector2.ZERO
	r.leap = Vector2.ZERO


static func _free(p: Vector2, room: float) -> bool:
	return absf(p.x) < WIDE - room and absf(p.y) < LONG - room and not walls.any(func(w): return w.grow(room * 0.8).has_point(p))


## The furthest free place on the ground, straight ahead.
func _landing(r: Robot, way_: Vector2, reach: float) -> Vector2:
	var d := reach
	while d > 3.0:
		if _free(r.pos + way_ * d, r.r):
			return r.pos + way_ * d
		d -= 0.5
	return r.pos


## What the hook meets where the robot aims: the top of a wall, or the edge of the platform. INF when there is nothing.
func _hook(r: Robot, reach: float) -> Vector3:
	var d := dir(r.torso)
	var end := r.pos + d * reach
	var near := 2.0
	var which := -1
	for i in walls.size():
		var t := enters(r.pos, end, walls[i])
		if t < near and height(i) > r.y + 0.5:
			near = t
			which = i
	if which >= 0 and near * reach > 2.5:
		var w := walls[which]
		var room := Vector2(minf(1.5, w.size.x / 2.0), minf(1.5, w.size.y / 2.0))
		var at := (r.pos + d * near * reach).clamp(w.position + room, w.end - room)
		return Vector3(at.x, height(which) + 0.05, at.y)
	var half := Vector2(WIDE - r.r, LONG - r.r)
	var edge := minf((half.x - r.pos.x * signf(d.x)) / maxf(absf(d.x), 0.0001), (half.y - r.pos.y * signf(d.y)) / maxf(absf(d.y), 0.0001))
	if which < 0 and edge <= reach and edge > 4.0:
		return Vector3(r.pos.x + d.x * edge, 0.0, r.pos.y + d.y * edge)
	return Vector3.INF


## Springboards throw the robots of the team that laid them.
func _springs() -> void:
	for p in pads:
		p.t -= DT
		for r in robots:
			if r.team == p.team and not r.out and r.y < 0.2 and r.vy <= 0.0 and r.mod_t <= 0.0 and r.pos.distance_to(p.pos) < PAD_R and r.move.length() > 0.1:
				_launch_robot(r, r.move.normalized(), 15.5, 11.0)
				events.append({"t": "rebond", "robot": r.id, "pos": Vector3(p.pos.x, 0, p.pos.y)})
	pads = pads.filter(func(p): return p.t > 0.0)


## Height of the ground under a robot: the platform, or the wall it stands on.
func _ground(r: Robot) -> float:
	var h := 0.0
	for i in walls.size():
		if walls[i].has_point(r.pos) and (r.y > height(i) - STEP or _climbs(r)):
			h = maxf(h, height(i))
	return h


static func _climbs(r: Robot) -> bool:
	return r.module == "semelles" and (r.mod_t > 0.0 or r.y > 0.3)


func _rise(i: int) -> void:
	var r := robots[i]
	if r.on("grappin"):
		return
	var ground := _ground(r)
	if r.y < ground:
		r.y = minf(ground, r.y + 9.0 * DT)     # climbs
		r.vy = 0.0
		return
	if r.on("jetpack"):
		r.vy = move_toward(r.vy, clampf((6.6 - r.y) * 3.0, -4.0, 8.0), 34.0 * DT)
	elif r.y > ground or r.vy > 0.0:
		r.vy -= GRAVITY * DT
		if r.on("planeur"):
			r.vy = maxf(r.vy, -1.6)
	r.y += r.vy * DT
	if r.y <= ground and r.vy <= 0.0:
		if r.vy < -5.0:
			events.append({"t": "atterrit", "robot": i, "pos": Vector3(r.pos.x, ground, r.pos.y)})
		r.y = ground
		r.vy = 0.0
		if r.leap != Vector2.ZERO:
			r.leap = Vector2.ZERO
			r.vel = r.vel.limit_length(r.top_speed)


func _separate() -> void:
	for i in robots.size():
		for j in range(i + 1, robots.size()):
			var a := robots[i]
			var b := robots[j]
			if a.out or b.out or absf(a.y - b.y) > 2.5:
				continue
			var d := b.pos - a.pos
			var over_by := a.r + b.r - d.length()
			if over_by > 0.0:
				var n := d.normalized() if d.length() > 0.01 else Vector2(0, 1)
				var wa := Parts.weight(a.build)
				var wb := Parts.weight(b.build)
				if a.carried() != b.carried():
					wa = 0.0 if a.carried() else 1.0
					wb = 1.0 - wa
				a.pos -= n * over_by * wb / (wa + wb)
				b.pos += n * over_by * wa / (wa + wb)
	for r in robots:
		for i in walls.size():
			var w := walls[i]
			if r.y > height(i) - STEP or _climbs(r) or r.on("grappin"):
				continue
			var was := r.pos
			var near := r.pos.clamp(w.position, w.end)
			var q := r.pos - near
			if near == r.pos:
				# pushed inside: out by the nearest side
				var outs := [Vector2(w.position.x - r.pos.x, 0), Vector2(w.end.x - r.pos.x, 0), Vector2(0, w.position.y - r.pos.y), Vector2(0, w.end.y - r.pos.y)]
				outs.sort_custom(func(x, y): return x.length() < y.length())
				r.pos += outs[0] + outs[0].normalized() * r.r * 0.8
			elif q.length() < r.r * 0.8:
				r.pos = near + q.normalized() * r.r * 0.8
			if r.y > 0.0:
				r.pos = was.move_toward(r.pos, 14.0 * DT)   # slides down the side of a wall, without a jolt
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
func ray_end(from: Vector3, d: Vector3, reach: float, high := false) -> Vector3:
	var n := int(reach / 0.25)
	for k in n:
		var q := from + d * 0.25 * (k + 1)
		if q.y <= 0.05 or stops(q, high):
			return q
	return from + d * reach


## True when the walls do not count as endless in height for this shot.
func _high(i: int, w: Weapon) -> bool:
	return robots[i].y > 0.5 or w.foe >= 0 and robots[w.foe].y > 0.5


## True when a segment touches a robot: an upright post as wide as its body.
func touches(e: Robot, a: Vector3, b: Vector3, extra: float) -> bool:
	var post := Geometry3D.get_closest_points_between_segments(a, b, Vector3(e.pos.x, e.y + 0.5, e.pos.y), Vector3(e.pos.x, e.y + e.top, e.pos.y))
	return post[0].distance_to(post[1]) <= e.r * 0.85 + extra


## The opponents that a segment crosses, nearest first.
func _crossed(i: int, a: Vector3, b: Vector3, extra: float) -> Array[Robot]:
	var out := enemies(i).filter(func(e): return touches(e, a, b, extra))
	out.sort_custom(func(x, y): return a.distance_squared_to(x.heart()) < a.distance_squared_to(y.heart()))
	return out


func _pierce(i: int, w: Weapon, wi: int, spec: Dictionary) -> void:
	var from := robots[i].muzzle(w)
	var end := ray_end(from, _line(i, w), float(spec.portee) + 4.0, _high(i, w))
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
	w.end = ray_end(from, _line(i, w), float(spec.portee) + 4.0, _high(i, w))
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
	s.high = _high(i, w)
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
		var stop := e != null or s.life <= 0.0 or b.y <= 0.05 or stops(b, s.high)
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
				if o != e and dist < spec.souffle and absf(o.heart().y - b.y) < 3.5:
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
	if r.out or over or r.safe > 0.0:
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
	r.back = BACK
	r.beaten = true
	r.fire = false
	r.vel = Vector2.ZERO
	for w in r.weapons:
		w.beam = 0.0
		w.firing = false
		w.foe = -1
	events.append({"t": "mort", "robot": who, "de": from})


## The zones: who takes them, what they bring, and the destroyed robots that come back.
func _hold() -> void:
	if zones.is_empty():
		return
	for r in robots:
		r.safe = maxf(0.0, r.safe - DT)
		if r.out:
			r.back -= DT
			if r.back <= 0.0:
				_return(r)
	for k in zones.size():
		var z := zones[k]
		z.near = [0, 0]
		for r in robots:
			if not r.out and r.pos.distance_to(z.pos) < ZONE_R:
				z.near[r.team] += 1
		if (z.near[0] > 0) != (z.near[1] > 0):
			var t := 0 if z.near[0] > 0 else 1
			var side := 1.0 if t == 0 else -1.0
			# two robots go faster than one, more than two do not
			z.own = move_toward(z.own, side, DT / TAKE * (1.0 if z.near[t] == 1 else 1.5))
			if z.team == 1 - t and z.own * side >= 0.0:
				z.team = -1
				events.append({"t": "zone", "zone": k, "team": -1, "de": 1 - t})
			if z.own == side and z.team != t:
				z.team = t
				events.append({"t": "zone", "zone": k, "team": t})
		elif z.near[0] == 0:
			# left alone, it goes back to whoever holds it
			z.own = move_toward(z.own, [1.0, -1.0, 0.0][z.team], DT / TAKE * 0.5)
		if z.team >= 0:
			score[z.team] = minf(GOAL, score[z.team] + DT)


func _return(r: Robot) -> void:
	r.out = false
	r.beaten = false
	r.hp = r.max_hp
	r.safe = SAFE
	r.pos = r.home
	r.heading = PI if r.team == 0 else 0.0
	r.torso = r.heading
	r.vel = Vector2.ZERO
	r.push = Vector2.ZERO
	r.leap = Vector2.ZERO
	r.y = 0.0
	r.vy = 0.0
	r.burn = 0.0
	r.slow = 0.0
	r.mod_t = 0.0
	r.mod_cd = 0.0
	for w in r.weapons:
		w.cd = 0.0
		w.spin = 0.0
	events.append({"t": "retour", "robot": r.id})


func _check_end() -> void:
	if not zones.is_empty():
		if score.max() >= GOAL:
			_finish(0 if score[0] > score[1] else 1 if score[1] > score[0] else -1)
		return
	var left := [0, 0]
	for r in robots:
		left[r.team] += 0 if r.out else 1
	if left[0] > 0 and left[1] > 0:
		return
	_finish(0 if left[0] > 0 else 1 if left[1] > 0 else -1)


func _finish(who: int) -> void:
	winner = who
	over = true
	# the winners are all there at the end
	if not zones.is_empty():
		for r in robots:
			if r.out and r.team == who:
				_return(r)
	for r in robots:
		r.beaten = true
	events.append({"t": "fin"})
