class_name Sim
extends RefCounted
## The whole game state of one run, stepped at a fixed 60 Hz. No nodes, no randomness, no
## wall clock: the same inputs on the same ticks always give the same run, so times compare
## fairly and replays/ghosts stay possible (Sim.log records every input).
##
## Input arrives through act() (switch, aim, release, tap, ...) and the continuous move stick and
## context hold, all applied at the start of the next tick.

const DT := 1.0 / 60.0

# --- squad (design doc numbers, to tune)
const SNEAK := 2.2
const RUN := 4.5
const SAPPER_SLOW := 0.85
const CARRY_SLOW := 0.6
const SNEAK_RING := 0.55        # stick length below which you sneak
const RUN_HEARD := 6.0
const RADIUS := 0.35
const LUNGE := 2.0
const LUNGE_TIME := 0.15
const LUNGE_REACH := 2.6
const LUNGE_COOLDOWN := 3.0
const TAKEDOWN_LOCK := 0.4
const WHISTLE_HEARD := 8.0
const AIM_MAX := 30.0
const AIM_SNAP_DEG := 4.0
const AIM_SETTLE := 0.6
const AIM_BLOCK := 4.0
const RIFLE_HEARD := 12.0
const BULLETS := 4
const OVERWATCH_DEG := 20.0
const MARK_TIME := 20.0
const MARK_AHEAD := 10.0
const THROW_MAX := 10.0
const THROW_FLIGHT := 0.5
const BANG_HEARD := 10.0
const FIRECRACKERS := 3
const FLAT_HIDDEN := 5.0
const CRAWL := 0.9              # m/s lying flat: silent, unseen beyond FLAT_HIDDEN
const GO_REPATH := 0.5
const MINE_TRIGGER := 0.7
const MINE_BLAST := 2.2

# --- guards
const WALK := 1.4
const CHASE := 3.0
const SPRINT := 4.0
const CONE_DEG := 90.0
const NEAR := 7.0
const FAR := 14.0
const FAR_DARK := 9.0
const NEAR_FILL := 0.4
const FAR_FILL := 1.5
const FAR_FILL_LOW := 3.0
const METER_DECAY := 0.3
const LOOK_AROUND := 6.0
const SHOUT_WINDOW := 1.5
const OFFICER_WINDOW := 0.8
const SHOUT_HEARD := 15.0
const FIRE_EVERY := 1.2
const CALM_DOWN := 30.0
const WARY := 1.2
const MEET_WAIT := 10.0
const PULL_TIME := 4.0
const REPAIR_TIME := 20.0
const FUSE_TIME := 30.0
const BLAST := 10.0
const TRUCK_DELAY := 40.0

enum { CALM, SUSPICIOUS, STARTLED, ALERT, DEAD }
const STATE_NAMES := ["calm", "suspicious", "startled", "alert", "dead"]

const WREN := 0
const KEEPER := 1
const FUSE := 2
const NAMES := ["Wren", "Keeper", "Fuse"]
const ROLES := ["knife man", "sniper", "sapper"]


class Agent:
	var idx := 0
	var pos := Vector2.ZERO
	var facing := Vector2.UP
	var hp := 2
	var alive := true
	var aboard := false
	var running := false
	var moving := false
	var flat := false             # lying down (anyone): crawls, unseen beyond FLAT_HIDDEN
	var perch := false            # Keeper on the lighthouse
	var carrying := -1            # Wren: guard index of the body
	var carrying_mine := false    # Fuse
	var lock := 0.0               # can't act (takedown, vault)
	var cooldown := 0.0           # Wren's lunge
	var dash := Vector2.ZERO
	var dash_t := 0.0
	var ammo := 0
	var aiming := false
	var aim_dir := Vector2.UP
	var aim_len := 0.0
	var aim_snap := -1            # Keeper: snapped guard
	var aim_settle := 0.0
	var aim_blocked := false
	var overwatch := false
	var ow_dir := Vector2.UP
	var hold_kind := ""
	var hold_t := 0.0
	var hold_need := 1.0
	var whistle_cd := 0.0
	var benched := false          # not in this mission's squad
	var use_on := false           # a tap on USE: the action runs until done (moving cancels)
	var auto_target := -1         # Keeper: the guard a tap on FIRE locked on; fires when steady
	# a thing touched on screen: walk there by himself and do it (moving the stick cancels)
	var go_kind := ""
	var go_target: Variant = null
	var go_to := Vector2.ZERO
	var go_path := PackedVector2Array()
	var go_repath := 0.0
	var go_stuck := 0.0

	func wounded() -> bool:
		return hp == 1

	func in_play() -> bool:
		return alive and not aboard and not benched


class Guard:
	var idx := 0
	var id := ""
	var name := ""
	var kind := ""                # sentry, patrol, officer, reinforcement
	var pos := Vector2.ZERO
	var facing := Vector2.DOWN
	var state := 0
	var meter := 0.0
	var meter_agent := -1
	var wary := false
	# routine
	var post := Vector2.ZERO
	var beat := []
	var beat_i := 0
	var beat_t := 0.0
	var route := []
	var route_i := 0
	var wait_t := 0.0
	var speed := WALK
	var partner := -1
	var meet_wait := -1.0         # waiting at the meeting point for the partner
	# moving
	var path := PackedVector2Array()
	var path_speed := WALK
	# reactions
	var point := Vector2.ZERO     # where he goes to look / last seen squad
	var look_t := 0.0
	var startle_t := 0.0
	var startle_len := 0.0
	var startle_agent := -1
	var startle_cause := ""
	var alert_t := 0.0
	var fire_t := 0.0
	var siren_runner := false
	var pull_charge := false
	var pull_t := 0.0
	var repairing := false
	var repair_t := 0.0
	var marked_t := 0.0
	var arrived := false          # reinforcements: at their post
	# body
	var body_hidden := false
	var body_carried := false
	var body_found := false


var mission: Dictionary
var agents: Array[Agent] = []
var guards: Array[Guard] = []
var active := WREN
var tick := 0
var started := false
var clock := 0.0                # run time, from the first move or action
var result := ""                # "", "won", "failed"
var fail_reason := ""

var fences := []                # [Rect2, centre, open]
var mines := []                 # [pos, armed]
var lights_on := true
var charge_planted := false
var charge_pos := Vector2.ZERO
var charge_t := 0.0
var mast_down := false
var alarm := false
var alarm_before_mast := false
var truck_t := -1.0
var truck_arrived := false
var crackers := []              # [from, to, t]
var events := []                # this tick's events for sound and effects: [kind, pos]
var log := []                   # [tick, action...]
var tape := []                  # every step's input [move, holding, actions]: replays and ghosts

# continuous input, set by the controls before each step
var move := Vector2.ZERO
var holding := false
var _queue := []

# measures (design doc: what the build should measure)
var switches := 0
var switch_delays := []         # seconds from a switch to the first input to the new character
var _switch_at := -1.0
var saves := 0                  # startled guards silenced inside the shout window
var misses := 0                 # startled guards who shouted
var takedowns := 0
var bodies_found := 0
var bullets_used := 0
var wrong_actions := 0          # an action the active character can't do there

var _nav: PackedVector2Array
var _nav_adj := []


func _init(mission_id := "raid") -> void:
	mission = Missions.get_mission(mission_id)
	var squad: Array = mission.squad
	for i in 3:
		var a := Agent.new()
		a.idx = i
		var k := squad.find(i)
		a.benched = k < 0
		a.pos = mission.starts[k] if k >= 0 else Vector2(-50, -50)
		a.facing = Vector2.UP
		a.ammo = BULLETS if i == KEEPER else (FIRECRACKERS if i == FUSE else 0)
		agents.append(a)
	active = squad[0]
	var gi := 0
	for d in mission.get("guards", Level.guards()):
		var g := Guard.new()
		g.idx = gi
		gi += 1
		g.id = d.id
		g.name = d.name
		g.kind = d.kind
		if d.has("post"):
			g.post = d.post
			g.pos = d.post
			g.beat = d.beat
			g.facing = d.beat[0][0]
		else:
			g.route = d.route
			g.speed = d.speed
			g.pos = d.route[0][0]
			g.wait_t = d.route[0][1]
			g.facing = d.route[0][2] if d.route[0][2] != Vector2.ZERO else Vector2.UP
			g.partner = d.get("partner", -1)
		guards.append(g)
	for s in Level.fence_segments():
		fences.append([s[0], s[1], false])
	for m in Level.MINES:
		mines.append([m, true])
	_build_nav()


# ======================================================================= input

## Queues an action for the next tick. Kinds: switch(i), aim(dir, len), release, cancel, tap,
## and the one-tap actions: knife (Wren), fire (Keeper), use (whatever is in reach).
func act(kind: String, a: Variant = null, b: Variant = null) -> void:
	_queue.append([kind, a, b])


## Plays one recorded step of a tape (see `tape`).
func step_from(rec: Array) -> void:
	move = rec[0]
	holding = rec[1]
	for q in rec[2]:
		_queue.append(q)
	step()


func _apply(q: Array) -> void:
	var kind: String = q[0]
	log.append([tick, kind, q[1], q[2]])
	if kind == "switch":
		_switch(int(q[1]))
		return
	var a := agents[active]
	if not a.in_play():
		return
	match kind:
		"aim":
			_first_input()
			a.auto_target = -1
			_aim(a, q[1], float(q[2]))
		"release":
			_first_input()
			_release(a)
		"cancel":
			a.aiming = false
			a.auto_target = -1
		"knife":
			_first_input()
			_go_stop(a)
			_knife(a)
		"fire":
			_first_input()
			_fire_tap(a)
		"use":
			_first_input()
			if a.use_on:
				a.use_on = false
			elif context(a).is_empty():
				wrong_actions += 1
			else:
				a.use_on = true
		"tap":
			_first_input()
			_tap(a)
		"prone":
			_first_input()
			_prone(a)
		"touch":
			_first_input()
			_touch(a, str(q[1]), q[2])


func _first_input() -> void:
	started = true
	if _switch_at >= 0.0:
		switch_delays.append(clock - _switch_at)
		_switch_at = -1.0


func _switch(i: int) -> void:
	if i == active or i < 0 or i >= agents.size() or not agents[i].in_play():
		return
	var old := agents[active]
	# the one you leave stops where he is and keeps his stance; an aim in progress is kept as
	# Keeper's overwatch
	if old.idx == KEEPER and old.aiming and not old.aim_blocked and old.ammo > 0:
		old.overwatch = true
		old.ow_dir = old.aim_dir
	old.aiming = false
	old.auto_target = -1
	if not old.use_on:
		old.hold_kind = ""
		old.hold_t = 0.0
	old.running = false
	old.moving = false
	active = i
	switches += 1
	_switch_at = clock
	events.append(["switch", agents[i].pos])


func next_in_play(from: int) -> int:
	for k in range(1, agents.size() + 1):
		var j := (from + k) % agents.size()
		if agents[j].in_play():
			return j
	return -1


# ======================================================================= step

func step() -> void:
	events.clear()
	tape.append([move, holding, _queue.duplicate(true)])
	for q in _queue:
		_apply(q)
	_queue.clear()
	if result != "":
		return
	if move.length() > 0.15 or holding:
		if not started or _switch_at >= 0.0:
			_first_input()
	if not started:
		return   # the world waits for the first touch: patrols run on a clock from there
	tick += 1
	clock += DT
	for a in agents:
		_agent_step(a)
	for c in crackers.duplicate():
		c[2] += DT
		if c[2] >= THROW_FLIGHT:
			crackers.erase(c)
			events.append(["bang", c[1]])
			noise(c[1], BANG_HEARD, false)
	for g in guards:
		if g.state != DEAD:
			_senses(g)
	for g in guards:
		if g.state != DEAD:
			_behave(g)
	_overwatch()
	_mines()
	_mast()
	_goal()


# ======================================================================= squad

func _agent_step(a: Agent) -> void:
	if not a.in_play():
		return
	a.cooldown = maxf(0.0, a.cooldown - DT)
	a.whistle_cd = maxf(0.0, a.whistle_cd - DT)
	if a.carrying >= 0:
		guards[a.carrying].pos = a.pos - a.facing * 0.5
	if a.dash_t > 0.0:
		a.dash_t -= DT
		_slide(a, a.dash * (LUNGE / LUNGE_TIME) * DT)
		return
	if a.lock > 0.0:
		a.lock -= DT
		return
	var is_active := a.idx == active
	# moving
	a.moving = false
	a.running = false
	var stick := move if is_active else Vector2.ZERO
	if stick.length() > 0.15:
		_go_stop(a)
	elif a.go_kind != "":
		_go_step(a)
	if stick.length() > 0.15 and a.flat and not a.perch:
		# crawling: slow and silent
		a.facing = stick.normalized()
		var before := a.pos
		_slide(a, a.facing * CRAWL * DT)
		a.moving = a.pos.distance_to(before) > 0.0005
	elif stick.length() > 0.15 and not a.perch:
		if a.idx == KEEPER:
			a.overwatch = false
		var dir := stick.normalized()
		var run := stick.length() > SNEAK_RING and not a.wounded() and a.carrying < 0
		var sp := RUN if run else SNEAK * clampf(stick.length() / SNEAK_RING, 0.45, 1.0)
		if a.idx == FUSE:
			sp *= SAPPER_SLOW
		if a.carrying >= 0:
			sp *= CARRY_SLOW
		if a.idx == WREN and _in_hedge(a.pos):
			sp *= 0.5
		a.facing = dir
		var before := a.pos
		_slide(a, dir * sp * DT)
		a.moving = a.pos.distance_to(before) > 0.0005
		a.running = run and a.moving
		if a.running:
			noise(a.pos, RUN_HEARD, false)
	# Keeper's aim
	if a.aiming and a.idx == KEEPER:
		a.aim_blocked = _guard_within(a.pos, AIM_BLOCK)
		if a.aim_blocked or a.moving:
			a.aim_settle = 0.0
		else:
			a.aim_settle += DT
	# Keeper locked on by a tap: follows the guard, fires once steady
	if a.idx == KEEPER and a.auto_target >= 0:
		var g := guards[a.auto_target]
		if g.state == DEAD or a.moving or not a.aiming or not los(a.pos, g.pos, a.perch) or a.pos.distance_to(g.pos) > AIM_MAX:
			a.auto_target = -1
			a.aiming = false
		else:
			_aim(a, g.pos - a.pos, a.pos.distance_to(g.pos) / AIM_MAX)
			if a.aim_settle >= AIM_SETTLE and not a.aim_blocked:
				a.aiming = false
				a.auto_target = -1
				_fire(a, g.idx, g.pos)
	# context: held (keyboard, tapes) or started by a tap; moving cancels a tapped one
	if a.moving and a.go_kind == "":
		a.use_on = false
	var ctx := context(a) if (is_active and holding) or a.use_on else {}
	if ctx.is_empty():
		a.use_on = false
		a.hold_kind = ""
		a.hold_t = 0.0
	else:
		if a.hold_kind != ctx.kind:
			if a.flat:
				_stand(a)
			a.hold_kind = ctx.kind
			a.hold_t = 0.0
			a.hold_need = ctx.need
		a.hold_t += DT
		if a.hold_t >= a.hold_need:
			_do_context(a, ctx)
			a.hold_kind = ""
			a.hold_t = 0.0
			a.use_on = false
			holding = false   # one hold, one action


func _slide(a: Agent, d: Vector2) -> void:
	var p := a.pos
	var nx := Vector2(p.x + d.x, p.y)
	if _free(a, nx):
		p = nx
	var ny := Vector2(p.x, p.y + d.y)
	if _free(a, ny):
		p = ny
	a.pos = p


func _free(a: Agent, p: Vector2) -> bool:
	var inside := false
	for w in Level.WALKABLE:
		if (w as Rect2).grow(-RADIUS).has_point(p):
			inside = true
			break
	if not inside:
		return false
	for o in Level.OBSTACLES:
		var k: String = o[0]
		if k == "hedge" and a.idx == WREN:
			continue
		if _circle_rect(p, RADIUS, o[1]):
			return false
	for f in fences:
		if not f[2] and _circle_rect(p, RADIUS, f[0]):
			return false
	if p.distance_to(Level.MAST) < 0.6:
		return false
	return true


static func _circle_rect(p: Vector2, r: float, rect: Rect2) -> bool:
	var c := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
	return c.distance_squared_to(p) < r * r


func _in_hedge(p: Vector2) -> bool:
	for o in Level.OBSTACLES:
		if o[0] == "hedge" and _circle_rect(p, RADIUS, o[1]):
			return true
	return false


## Cover hides a sneaking squad member from far sight.
func in_cover(p: Vector2) -> bool:
	for r in Level.GRASS + Level.SHORE_ROCKS:
		if (r as Rect2).has_point(p):
			return true
	for o in Level.OBSTACLES:
		if o[0] == "hedge" and (o[1] as Rect2).grow(0.8).has_point(p):
			return true
	for b in Level.BUSHES:
		if p.distance_to(b) < Level.BUSH_RADIUS + 0.3:
			return true
	return false


func lit(p: Vector2) -> bool:
	if not lights_on:
		return false
	for l in Level.LAMPS:
		if p.distance_to(l[0]) < l[1]:
			return true
	return false


func _guard_within(p: Vector2, r: float) -> bool:
	for g in guards:
		if g.state != DEAD and g.pos.distance_to(p) < r:
			return true
	return false


# ----------------------------------------------------------------------- actions

func _aim(a: Agent, dir: Vector2, length: float) -> void:
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	if a.idx == KEEPER:
		a.overwatch = false
		if a.ammo <= 0:
			if not a.aiming:
				wrong_actions += 1
			a.aiming = false
			return
		var l := clampf(length, 0.0, 1.0) * AIM_MAX
		var snap := -1
		var best := deg_to_rad(AIM_SNAP_DEG)
		for g in guards:
			if g.state == DEAD:
				continue
			var to := g.pos - a.pos
			var d := to.length()
			if d > l + 2.0 or d > AIM_MAX or not los(a.pos, g.pos, a.perch):
				continue
			var ang := absf(dir.angle_to(to))
			if ang < best:
				best = ang
				snap = g.idx
		if snap >= 0:
			dir = (guards[snap].pos - a.pos).normalized()
			l = a.pos.distance_to(guards[snap].pos)
		var moved := not a.aiming or a.aim_snap != snap or absf(a.aim_dir.angle_to(dir)) > deg_to_rad(1.5) or absf(a.aim_len - l) > 1.5
		if snap >= 0 and a.aim_snap == snap:
			moved = false   # following a walking target is "holding still"
		a.aim_snap = snap
		a.aim_dir = dir
		a.aim_len = l
		a.aim_blocked = _guard_within(a.pos, AIM_BLOCK)
		if moved:
			a.aim_settle = 0.0
		a.aiming = true
		a.facing = dir
	elif a.idx == FUSE:
		if a.flat and a.ammo > 0:
			_stand(a)
		if a.ammo <= 0:
			if not a.aiming:
				wrong_actions += 1
			a.aiming = false
			return
		a.aim_dir = dir
		a.aim_len = clampf(length, 0.15, 1.0) * THROW_MAX
		a.aiming = true
	else:
		a.aim_dir = dir
		a.aim_len = LUNGE
		a.aiming = true


func _release(a: Agent) -> void:
	if not a.aiming:
		return
	a.aiming = false
	match a.idx:
		WREN:
			if a.cooldown > 0.0 or a.lock > 0.0 or a.dash_t > 0.0 or a.carrying >= 0:
				wrong_actions += 1
				return
			a.cooldown = LUNGE_COOLDOWN
			a.facing = a.aim_dir
			var lt := lunge_target(a, a.aim_dir)
			var tgt: int = lt[0]
			if lt[1] == "fumble":
				var g := guards[tgt]
				events.append(["fumble", g.pos])
				if mission.alarm_fails:
					_fail("He saw you coming: take guards from behind")
				_shout(g)   # a takedown from the front fails: he shouts at once
			elif lt[1] == "takedown":
				var g := guards[tgt]
				a.pos = g.pos - (g.pos - a.pos).normalized() * 0.7
				a.lock = TAKEDOWN_LOCK
				_kill(g, "takedown")
				takedowns += 1
				events.append(["takedown", g.pos])
				return
			a.dash = a.aim_dir
			a.dash_t = LUNGE_TIME
			events.append(["lunge", a.pos])
		KEEPER:
			if a.aim_blocked or a.ammo <= 0:
				wrong_actions += 1
				return
			_fire(a, a.aim_snap if a.aim_settle >= AIM_SETTLE else -1, a.pos + a.aim_dir * a.aim_len)
		FUSE:
			if a.ammo <= 0:
				return
			a.ammo -= 1
			var to := a.pos + a.aim_dir * a.aim_len
			crackers.append([a.pos, to, 0.0])
			events.append(["throw", a.pos])


## One tap on KNIFE: Wren goes for the guard in reach (one he can take down first), else lunges
## straight ahead.
func _knife(a: Agent) -> void:
	if a.idx != WREN:
		return
	if a.flat:
		_stand(a)
	var best := -1
	var score := 1e9
	for g in guards:
		if g.state == DEAD:
			continue
		var to := g.pos - a.pos
		var d := to.length()
		var ang := absf(a.facing.angle_to(to))
		if d > LUNGE_REACH + 0.3 or ang > deg_to_rad(110.0):
			continue
		var sc := ang + d * 0.3 + (0.0 if lunge_target(a, to.normalized())[1] == "takedown" else 2.0)
		if sc < score:
			score = sc
			best = g.idx
	var dir := a.facing if best < 0 else (guards[best].pos - a.pos).normalized()
	a.facing = dir
	a.aim_dir = dir
	a.aim_len = LUNGE
	a.aiming = true
	_release(a)


## Guards Keeper could shoot now, nearest to where he faces first.
func fire_targets(a: Agent) -> Array:
	var out := []
	for g in guards:
		if g.state == DEAD or a.pos.distance_to(g.pos) > AIM_MAX or not los(a.pos, g.pos, a.perch):
			continue
		out.append([absf(a.facing.angle_to(g.pos - a.pos)), g.idx])
	out.sort()
	return out.map(func(x): return x[1])


## One tap on FIRE: Keeper locks on the guard he faces most (a second tap: the next one) and
## fires by himself once his aim is steady. Moving or switching away cancels.
func _fire_tap(a: Agent) -> void:
	if a.idx != KEEPER:
		return
	if a.ammo <= 0:
		wrong_actions += 1
		return
	var ts := fire_targets(a)
	if ts.is_empty():
		wrong_actions += 1
		return
	var pick: int = ts[0]
	if a.auto_target >= 0 and ts.has(a.auto_target):
		# the next guard round from the current one
		var cur := guards[a.auto_target].pos - a.pos
		var best := 10.0
		for i in ts:
			if i == a.auto_target:
				continue
			var ang := fposmod(cur.angle_to(guards[i].pos - a.pos), TAU)
			if ang < best:
				best = ang
				pick = i
	_lock_on(a, pick)


func _lock_on(a: Agent, pick: int) -> void:
	a.overwatch = false
	a.auto_target = pick
	a.aim_settle = 0.0
	var g := guards[pick]
	_aim(a, g.pos - a.pos, a.pos.distance_to(g.pos) / AIM_MAX)


## Lie down or get up (anyone). Not while carrying a body or up the lighthouse.
func _prone(a: Agent) -> void:
	if not a.flat and (a.carrying >= 0 or a.perch):
		wrong_actions += 1
		return
	a.flat = not a.flat
	a.aiming = false
	events.append(["flat" if a.flat else "up", a.pos])


func _stand(a: Agent) -> void:
	a.flat = false
	events.append(["up", a.pos])


# ----------------------------------------------------------------- touching things on screen

## What the character can be sent to by touching it on screen: [{kind, pos, h, id}].
## pos is where it is drawn (metres), h its height above ground for the marker.
func touch_targets(a: Agent) -> Array:
	var out := []
	if not a.in_play():
		return out
	match a.idx:
		WREN:
			if a.carrying >= 0:
				for b in Level.BUSHES:
					out.append({"kind": "hide", "pos": b, "h": 1.2, "id": b})
				out.append({"kind": "hide", "pos": Vector2(39.1, 24.1), "h": 1.2, "id": Vector2(39.1, 24.1)})
			else:
				for g in guards:
					if g.state != DEAD:
						out.append({"kind": "knife", "pos": g.pos, "h": 1.0, "id": g.idx})
					elif not g.body_hidden and not g.body_carried:
						out.append({"kind": "pickup", "pos": g.pos, "h": 0.3, "id": g.idx})
			for i in Level.OBSTACLES.size():
				var o = Level.OBSTACLES[i]
				if o[0] == "lowwall":
					var r: Rect2 = o[1]
					out.append({"kind": "vault", "pos": _clamp_rect(a.pos, r), "h": 0.6, "id": i})
		KEEPER:
			if a.ammo > 0:
				for i in fire_targets(a):
					out.append({"kind": "fire", "pos": guards[i].pos, "h": 1.0, "id": i})
			if a.perch:
				out.append({"kind": "down", "pos": Level.LIGHTHOUSE_STAIR, "h": 2.0, "id": 0})
			else:
				out.append({"kind": "climb", "pos": Level.PERCH, "h": 5.0, "id": 0})
		FUSE:
			if not charge_planted and not mast_down:
				out.append({"kind": "plant", "pos": Level.MAST, "h": 3.0, "id": 0})
			if lights_on and mission.id == "raid":
				out.append({"kind": "cables", "pos": Level.GENERATOR_SPOT, "h": 0.8, "id": 0})
			for i in fences.size():
				if not fences[i][2]:
					out.append({"kind": "cut", "pos": fences[i][1], "h": 1.0, "id": i})
			for i in mines.size():
				if mines[i][1]:
					out.append({"kind": "lift", "pos": mines[i][0], "h": 0.2, "id": i})
	return out


## A spot `gap` metres out from a thin wall or fence at `at`, on the side of `from`.
static func _beside(r: Rect2, at: Vector2, from: Vector2, gap: float) -> Vector2:
	var c := r.get_center()
	if r.size.x > r.size.y:
		var side := -1.0 if from.y < c.y else 1.0
		return Vector2(at.x, c.y + side * (r.size.y / 2.0 + gap))
	var side := -1.0 if from.x < c.x else 1.0
	return Vector2(c.x + side * (r.size.x / 2.0 + gap), at.y)


static func _clamp_rect(p: Vector2, r: Rect2) -> Vector2:
	return Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))


## A thing was touched: do it now if in reach, else walk there quietly and do it on arrival.
func _touch(a: Agent, kind: String, id: Variant) -> void:
	var ok := false
	for t in touch_targets(a):
		if t.kind == kind and t.id == id:
			ok = true
	if not ok:
		wrong_actions += 1
		return
	a.auto_target = -1
	a.aiming = false
	match kind:
		"fire":
			_go_stop(a)
			_lock_on(a, int(id))
			return
		"down":
			_go_stop(a)
			a.use_on = true
			return
	a.go_kind = kind
	a.go_target = id
	a.go_path = PackedVector2Array()
	a.go_repath = 0.0
	a.go_stuck = 0.0
	if _go_arrived(a):
		_go_do(a)


func _go_stop(a: Agent) -> void:
	if a.go_kind != "":
		a.go_kind = ""
		a.go_path = PackedVector2Array()
		a.use_on = false


## Where the touched thing is approached from, for the current position.
func _go_spot(a: Agent) -> Vector2:
	match a.go_kind:
		"knife", "pickup":
			return guards[int(a.go_target)].pos
		"hide":
			var b: Vector2 = a.go_target
			return b + (a.pos - b).normalized() * (Level.BUSH_RADIUS + 0.5) if a.pos.distance_to(b) > 0.1 else b
		"vault":
			var r: Rect2 = Level.OBSTACLES[int(a.go_target)][1]
			return _beside(r, _clamp_rect(a.pos, r), a.pos, 0.7)
		"climb":
			return Level.LIGHTHOUSE_STAIR
		"plant":
			return Level.MAST + (a.pos - Level.MAST).normalized() * 1.9
		"cables":
			return Level.GENERATOR_SPOT
		"cut":
			var r: Rect2 = fences[int(a.go_target)][0]
			return _beside(r, r.get_center(), a.pos, 0.6)
		"lift":
			return mines[int(a.go_target)][0]
	return a.pos


func _go_arrived(a: Agent) -> bool:
	match a.go_kind:
		"knife":
			var g := guards[int(a.go_target)]
			return g.pos.distance_to(a.pos) < LUNGE_REACH * 0.8
		"hide":
			return _hide_spot(a.pos)
	var c := context(a)
	if c.is_empty():
		return false
	if c.kind != a.go_kind:
		return false
	if a.go_kind in ["pickup", "lift", "cut"]:
		return int(c.target) == int(a.go_target)
	return true


func _go_do(a: Agent) -> void:
	var kind := a.go_kind
	a.go_kind = ""
	a.go_path = PackedVector2Array()
	if kind == "knife":
		var g := guards[int(a.go_target)]
		a.facing = (g.pos - a.pos).normalized()
		_knife(a)
	else:
		a.use_on = true


## A step of walking to a touched thing: quietly, by the guards' paths, crawling if lying.
func _go_step(a: Agent) -> void:
	if a.go_kind == "knife" or a.go_kind == "pickup":
		var g := guards[int(a.go_target)]
		if (a.go_kind == "knife") != (g.state != DEAD) or g.body_carried or g.body_hidden:
			_go_stop(a)
			return
	if a.lock > 0.0 or a.dash_t > 0.0 or a.perch:
		return
	if _go_arrived(a):
		_go_do(a)
		return
	a.go_repath -= DT
	if a.go_path.is_empty() or a.go_repath <= 0.0:
		a.go_path = nav_path(a.pos, _go_spot(a), RADIUS + 0.15)
		a.go_repath = GO_REPATH
	if a.go_path.is_empty():
		_go_stop(a)
		return
	var to := a.go_path[0] - a.pos
	if to.length() < 0.15:
		a.go_path.remove_at(0)
		if a.go_path.is_empty():
			# there: face the thing and try it once, else give up
			var at := _go_spot(a)
			if a.go_kind == "vault" or a.go_kind == "cut":
				var r: Rect2 = Level.OBSTACLES[int(a.go_target)][1] if a.go_kind == "vault" else fences[int(a.go_target)][0]
				at = _clamp_rect(a.pos, r)
			if at.distance_to(a.pos) > 0.01:
				a.facing = (at - a.pos).normalized()
			if _go_arrived(a):
				_go_do(a)
			else:
				_go_stop(a)
		return
	var sp := CRAWL if a.flat else SNEAK * 0.8
	if not a.flat:
		if a.idx == FUSE:
			sp *= SAPPER_SLOW
		if a.carrying >= 0:
			sp *= CARRY_SLOW
		if a.idx == WREN and _in_hedge(a.pos):
			sp *= 0.5
	a.facing = to.normalized()
	var before := a.pos
	_slide(a, to.normalized() * minf(sp * DT, to.length()))
	a.moving = a.pos.distance_to(before) > 0.0005
	if a.pos.distance_to(before) < sp * DT * 0.25:
		a.go_stuck += DT
		if a.go_stuck > 1.0:
			_go_stop(a)
			events.append(["stuck", a.pos])
	else:
		a.go_stuck = 0.0


## What Wren's lunge in `dir` would do: [guard index or -1, "takedown" | "fumble" | "none"].
## A guard shooting at him can't be taken down; one facing him (not startled) shouts at once.
func lunge_target(a: Agent, dir: Vector2) -> Array:
	var tgt := -1
	var best := LUNGE_REACH
	for g in guards:
		if g.state == DEAD:
			continue
		var to := g.pos - a.pos
		if to.length() < best and absf(dir.angle_to(to)) < deg_to_rad(40.0):
			best = to.length()
			tgt = g.idx
	if tgt < 0:
		return [-1, "none"]
	var g := guards[tgt]
	if g.state == ALERT:
		return [-1, "none"]
	var sees_him := absf(g.facing.angle_to(a.pos - g.pos)) < deg_to_rad(50.0)
	if g.state != STARTLED and sees_him:
		return [tgt, "fumble"]
	return [tgt, "takedown"]


func _fire(a: Agent, target: int, at: Vector2) -> void:
	a.ammo -= 1
	bullets_used += 1
	a.aim_settle = 0.0
	events.append(["shot", a.pos])
	var impact := at
	if target >= 0:
		var g := guards[target]
		impact = g.pos
		_kill(g, "shot")
		events.append(["hit", impact])
	else:
		events.append(["miss", impact])
	noise(impact, RIFLE_HEARD, false)


func _tap(a: Agent) -> void:
	match a.idx:
		WREN:
			if a.whistle_cd > 0.0:
				return
			a.whistle_cd = 1.0
			events.append(["whistle", a.pos])
			noise(a.pos, WHISTLE_HEARD, true)
		KEEPER:
			# the guard nearest to where he faces, that he can see
			var best := -1
			var ba := PI + 0.1
			for g in guards:
				if g.state == DEAD or g.pos.distance_to(a.pos) > AIM_MAX or not los(a.pos, g.pos, a.perch):
					continue
				var ang := absf(a.facing.angle_to(g.pos - a.pos))
				if ang < ba:
					ba = ang
					best = g.idx
			if best >= 0:
				guards[best].marked_t = MARK_TIME
				events.append(["mark", guards[best].pos])
			else:
				wrong_actions += 1
		FUSE:
			_prone(a)


## The context action available to `a` here, or {}: {kind, need (seconds), label, target}.
func context(a: Agent) -> Dictionary:
	if not a.in_play() or a.lock > 0.0 or a.dash_t > 0.0:
		return {}
	match a.idx:
		WREN:
			if a.carrying >= 0:
				return {"kind": "drop", "need": 0.3, "label": "Hide body" if _hide_spot(a.pos) else "Drop body"}
			# facing a low wall: vault (before a body lying there)
			var wall := {}
			for o in Level.OBSTACLES:
				if o[0] == "lowwall" and _circle_rect(a.pos, 1.0, o[1]):
					wall = {"kind": "vault", "need": 0.3, "label": "Vault", "target": o[1]}
					var r: Rect2 = o[1]
					var to := Vector2(0, r.get_center().y - a.pos.y) if r.size.x > r.size.y else Vector2(r.get_center().x - a.pos.x, 0)
					if a.facing.dot(to.normalized()) > 0.3:
						return wall
			for g in guards:
				if g.state == DEAD and not g.body_hidden and g.pos.distance_to(a.pos) < 1.3:
					return {"kind": "pickup", "need": 0.5, "label": "Pick up body", "target": g.idx}
			if not wall.is_empty():
				return wall
		KEEPER:
			if a.perch:
				return {"kind": "down", "need": 0.6, "label": "Climb down"}
			if a.pos.distance_to(Level.LIGHTHOUSE_STAIR) < 1.4:
				return {"kind": "climb", "need": 1.0, "label": "Climb up"}
		FUSE:
			if not charge_planted and not mast_down and a.pos.distance_to(Level.MAST) < 2.4:
				return {"kind": "plant", "need": 2.0, "label": "Plant charge"}
			if lights_on and a.pos.distance_to(Level.GENERATOR_SPOT) < 1.3:
				return {"kind": "cables", "need": 3.0, "label": "Cut cables"}
			if a.carrying_mine:
				return {"kind": "lay", "need": 1.0, "label": "Lay mine"}
			for i in mines.size():
				if mines[i][1] and a.pos.distance_to(mines[i][0]) < 1.2:
					return {"kind": "lift", "need": 2.0, "label": "Lift mine", "target": i}
			var near := -1
			for i in fences.size():
				if not fences[i][2] and _circle_rect(a.pos, 0.9, fences[i][0]):
					if near < 0 or a.pos.distance_to(fences[i][1]) < a.pos.distance_to(fences[near][1]):
						near = i
			if near >= 0:
				return {"kind": "cut", "need": 1.5, "label": "Cut fence", "target": near}
	return {}


func _do_context(a: Agent, c: Dictionary) -> void:
	_first_input()
	match c.kind:
		"drop":
			var g := guards[a.carrying]
			g.body_carried = false
			g.pos = a.pos + a.facing * 0.6
			g.body_hidden = _hide_spot(a.pos)
			a.carrying = -1
			events.append(["hide" if g.body_hidden else "drop", g.pos])
		"pickup":
			a.carrying = c.target
			guards[c.target].body_carried = true
			a.aiming = false
		"vault":
			var r: Rect2 = c.target
			var other := a.pos
			if r.size.x > r.size.y:
				other.y = r.get_center().y + (r.size.y / 2.0 + RADIUS + 0.2) * (-1.0 if a.pos.y > r.get_center().y else 1.0)
			else:
				other.x = r.get_center().x + (r.size.x / 2.0 + RADIUS + 0.2) * (-1.0 if a.pos.x > r.get_center().x else 1.0)
			if _free(a, other):
				a.pos = other
				a.lock = 0.15
				events.append(["vault", a.pos])
		"climb":
			a.perch = true
			a.pos = Level.PERCH
			events.append(["climb", a.pos])
		"down":
			a.perch = false
			a.pos = Level.LIGHTHOUSE_STAIR
		"plant":
			charge_planted = true
			charge_pos = a.pos.lerp(Level.MAST, 0.5)
			charge_t = FUSE_TIME
			events.append(["plant", charge_pos])
		"cables":
			lights_on = false
			events.append(["lights_out", Level.GENERATOR_SPOT])
			for g in guards:
				if g.state in [CALM, SUSPICIOUS]:
					if g.kind == "officer":
						g.repairing = true
						g.repair_t = 0.0
						g.state = CALM
						_go(g, Level.GENERATOR_SPOT + Vector2(0.6, 0.4), WALK)
					elif g.id == "G3":
						_suspicious(g, Level.GENERATOR_SPOT + Vector2(1.5, 0.8))
		"lift":
			mines[c.target][1] = false
			mines.remove_at(c.target)
			a.carrying_mine = true
		"lay":
			mines.append([a.pos + a.facing * 0.9, true])
			a.carrying_mine = false
			events.append(["lay", a.pos])
		"cut":
			fences[c.target][2] = true
			events.append(["cut", fences[c.target][1]])


func _hide_spot(p: Vector2) -> bool:
	for b in Level.BUSHES:
		if p.distance_to(b) < Level.BUSH_RADIUS + 0.9:
			return true
	if Rect2(37.8, 22.8, 2.6, 2.6).has_point(p):   # the crates
		return true
	# the sea: within 1.2 m of the land's edge
	var land: Rect2 = Level.WALKABLE[0]
	if not land.grow(-1.2).has_point(p):
		return true
	return false


# ======================================================================= guards

func _kill(g: Guard, how: String) -> void:
	if g.state == STARTLED:
		saves += 1
		events.append(["save", g.pos])
	g.state = DEAD
	g.meter = 0.0
	g.path = PackedVector2Array()
	g.siren_runner = false
	g.pull_charge = false


## Who among the squad `g` can see, and how fast his meter fills. Returns [agent, rate].
func _sight(g: Guard) -> Array:
	var w := WARY if g.wary else 1.0
	var near := NEAR * w
	var far := (FAR if lights_on else FAR_DARK) * w
	var best := -1
	var rate := 0.0
	for a in agents:
		if not a.in_play():
			continue
		var to := a.pos - g.pos
		var d := to.length()
		if d > far or d < 0.01:
			continue
		if absf(g.facing.angle_to(to)) > deg_to_rad(CONE_DEG / 2.0):
			continue
		if a.perch and d > near:
			continue   # dark, high up
		if not los(g.pos, a.pos, a.perch):
			continue
		var low := a.idx != active or not a.running   # idle characters keep low
		if a.flat and d > FLAT_HIDDEN:
			continue
		if low and d > near and in_cover(a.pos):
			continue
		var r := 1.0 / NEAR_FILL if (d <= near or lit(a.pos)) else 1.0 / (FAR_FILL_LOW if low else FAR_FILL)
		if r > rate:
			rate = r
			best = a.idx
	return [best, rate]


func can_see_point(g: Guard, p: Vector2, max_d: float) -> bool:
	var to := p - g.pos
	if to.length() > max_d:
		return false
	if to.length() > 0.3 and absf(g.facing.angle_to(to)) > deg_to_rad(CONE_DEG / 2.0):
		return false
	return los(g.pos, p, false)


func _senses(g: Guard) -> void:
	g.marked_t = maxf(0.0, g.marked_t - DT)
	if g.state == STARTLED:
		return
	var s := _sight(g)
	var who: int = s[0]
	if g.state == ALERT:
		if who >= 0:
			g.point = agents[who].pos
			g.alert_t = 0.0
			g.facing = (g.point - g.pos).normalized()
			g.fire_t -= DT
			if g.fire_t <= 0.0:
				g.fire_t = FIRE_EVERY
				_hit(agents[who], g)
		else:
			g.fire_t = maxf(g.fire_t, 0.3)
		return
	if who >= 0:
		g.meter = minf(1.0, g.meter + float(s[1]) * DT)
		g.meter_agent = who
		if g.meter >= 1.0:
			_startle(g, agents[who].pos, who, "squad")
			return
		if g.meter >= 0.5 and (g.state == CALM or g.point.distance_to(agents[who].pos) > 2.0):
			_suspicious(g, agents[who].pos)
	else:
		g.meter = maxf(0.0, g.meter - METER_DECAY * DT)
		if g.meter == 0.0:
			g.meter_agent = -1
	# bodies and the charge
	var far := (FAR if lights_on else FAR_DARK) * (WARY if g.wary else 1.0)
	for o in guards:
		if o.state == DEAD and not o.body_hidden and not o.body_found and not o.body_carried and can_see_point(g, o.pos, far):
			o.body_found = true
			bodies_found += 1
			_startle(g, o.pos, -1, "body")
			return
	if charge_planted and not mast_down and can_see_point(g, charge_pos, NEAR):
		_startle(g, charge_pos, -1, "charge")


func _startle(g: Guard, at: Vector2, who: int, cause: String) -> void:
	if g.state == STARTLED or g.state == ALERT or g.state == DEAD:
		return
	g.state = STARTLED
	g.startle_len = OFFICER_WINDOW if g.kind == "officer" else SHOUT_WINDOW
	g.startle_t = g.startle_len
	g.startle_agent = who
	g.startle_cause = cause
	g.point = at
	g.path = PackedVector2Array()
	if (at - g.pos).length() > 0.1:
		g.facing = (at - g.pos).normalized()
	events.append(["startle", g.pos])


func _suspicious(g: Guard, at: Vector2) -> void:
	if g.state == DEAD or g.state == STARTLED or g.state == ALERT:
		return
	g.state = SUSPICIOUS
	g.point = at
	g.look_t = 0.0
	g.repairing = false if g.kind != "officer" else g.repairing
	_go(g, at, WALK)


## Every living calm or suspicious guard within `r` goes to look (`nearest_only`: the one nearest).
func noise(at: Vector2, r: float, nearest_only: bool) -> void:
	var best: Guard = null
	for g in guards:
		if g.state in [CALM, SUSPICIOUS] and g.pos.distance_to(at) <= r:
			if nearest_only:
				if best == null or g.pos.distance_to(at) < best.pos.distance_to(at):
					best = g
			elif g.state == CALM or g.point.distance_to(at) > 1.5:
				_suspicious(g, at)
	if best != null:
		_suspicious(best, at)


func _shout(g: Guard) -> void:
	if g.state == STARTLED:
		misses += 1
	var cause := g.startle_cause
	g.state = ALERT
	g.alert_t = 0.0
	g.fire_t = 0.5
	g.meter = 1.0
	events.append(["shout", g.pos])
	if mission.alarm_fails:
		_fail("A guard spotted you and shouted" if cause != "" else "A guard raised the alarm")
		return
	if g.point == Vector2.ZERO:
		g.point = g.pos
	var heard: Array[Guard] = [g]
	for o in guards:
		if o != g and o.state != DEAD and o.state != ALERT and o.pos.distance_to(g.pos) <= SHOUT_HEARD:
			if o.state == STARTLED:
				misses += 1   # counted as a miss: the window closed with a shout
			o.state = ALERT
			o.alert_t = 0.0
			o.fire_t = 0.8
			o.point = g.point
			o.repairing = false
			heard.append(o)
	if cause == "charge":
		g.pull_charge = true
		g.pull_t = 0.0
		_go(g, charge_pos, CHASE)
	if alarm:
		return
	# the guard nearest the siren runs to it (the officer always goes himself)
	var runner: Guard = null
	if g.kind == "officer" and not g.pull_charge:
		runner = g
	else:
		for o in heard:
			if o.pull_charge:
				continue
			if runner == null or o.pos.distance_to(Level.SIREN) < runner.pos.distance_to(Level.SIREN):
				runner = o
	if runner != null:
		for o in guards:
			o.siren_runner = false
		runner.siren_runner = true
		_go(runner, Level.SIREN, SPRINT)


func _hit(a: Agent, by: Guard) -> void:
	a.hp -= 1
	events.append(["shot", by.pos])
	events.append(["wound", a.pos])
	if a.hp <= 0:
		_die(a, "%s was shot" % NAMES[a.idx])


func _die(a: Agent, why: String) -> void:
	if not a.alive:
		return
	a.alive = false
	if a.carrying >= 0:
		guards[a.carrying].body_carried = false
		a.carrying = -1
	events.append(["death", a.pos])
	_fail(why)


func _fail(why: String) -> void:
	if result != "":
		return
	result = "failed"
	fail_reason = why
	events.append(["failed", Vector2.ZERO])


func _sound_alarm() -> void:
	if alarm:
		return
	alarm = true
	if not mast_down:
		alarm_before_mast = true
	truck_t = TRUCK_DELAY
	events.append(["siren", Level.SIREN])


func _behave(g: Guard) -> void:
	match g.state:
		STARTLED:
			g.startle_t -= DT
			if g.startle_t <= 0.0:
				_shout(g)
		ALERT:
			if g.siren_runner:
				if _walk(g):
					g.siren_runner = false
					_sound_alarm()
				return
			if g.pull_charge:
				if not charge_planted:
					g.pull_charge = false
				elif _walk(g):
					g.pull_t += DT
					if g.pull_t >= PULL_TIME:
						charge_planted = false
						g.pull_charge = false
						events.append(["pulled", charge_pos])
						_fail("A guard pulled the charge")
				return
			g.alert_t += DT
			if g.alert_t >= CALM_DOWN:
				g.state = CALM
				g.wary = true
				g.meter = 0.0
				_resume(g)
				return
			if g.path.is_empty() and g.pos.distance_to(g.point) > 1.0:
				_go(g, g.point, CHASE)
			if not _walk(g) and not g.path.is_empty():
				g.facing = (g.path[0] - g.pos).normalized() if g.path[0] != g.pos else g.facing
			elif g.path.is_empty():
				g.facing = g.facing.rotated(DT * 1.2)   # looking around
		SUSPICIOUS:
			if g.path.is_empty() or _walk(g):
				g.look_t += DT
				g.facing = Vector2.from_angle(g.facing.angle() + DT * 1.4 * (1.0 if int(g.look_t / 2.0) % 2 == 0 else -1.0))
				if g.look_t >= LOOK_AROUND:
					g.state = CALM
					g.meter = 0.0
					_resume(g)
		CALM:
			_routine(g)


## Back to the post or route after looking or chasing.
func _resume(g: Guard) -> void:
	g.meet_wait = -1.0
	if g.repairing:
		_go(g, Level.GENERATOR_SPOT + Vector2(0.6, 0.4), WALK)
	elif g.kind == "sentry" or (g.kind == "reinforcement"):
		_go(g, g.post, WALK)
	elif not g.route.is_empty():
		_go(g, g.route[g.route_i][0], g.speed)
		g.wait_t = 0.0


func _routine(g: Guard) -> void:
	if not g.path.is_empty():
		if not _walk(g):
			return
		if g.repairing:
			g.repair_t = 0.0
	if g.repairing:
		g.repair_t += DT
		g.facing = Vector2.LEFT
		if g.repair_t >= REPAIR_TIME:
			g.repairing = false
			lights_on = true
			events.append(["lights_on", Level.GENERATOR_SPOT])
			_resume(g)
		return
	if g.kind == "sentry" or g.kind == "reinforcement":
		if g.pos.distance_to(g.post) > 0.3:
			_go(g, g.post, WALK)
			return
		if g.beat.is_empty():
			return
		g.beat_t += DT
		if g.beat_t >= float(g.beat[g.beat_i][1]):
			g.beat_t = 0.0
			g.beat_i = (g.beat_i + 1) % g.beat.size()
		var want: Vector2 = g.beat[g.beat_i][0]
		g.facing = Vector2.from_angle(rotate_toward(g.facing.angle(), want.angle(), DT * 4.0))
		return
	# patrollers and the officer: wait at the waypoint, then walk to the next
	var wp: Array = g.route[g.route_i]
	if g.pos.distance_to(wp[0]) > 0.2:
		_go(g, wp[0], g.speed)
		return
	if wp[2] != Vector2.ZERO:
		g.facing = Vector2.from_angle(rotate_toward(g.facing.angle(), (wp[2] as Vector2).angle(), DT * 4.0))
	# the courtyard pair wait for each other at the lamppost
	if g.partner >= 0 and g.route_i == 0:
		var p := guards[g.partner]
		var there := p.state != DEAD and p.pos.distance_to(wp[0]) < 1.0
		if not there:
			if g.meet_wait < 0.0:
				g.meet_wait = 0.0
			g.meet_wait += DT
			if g.meet_wait >= MEET_WAIT:
				g.meet_wait = -1.0
				_suspicious(g, p.pos)   # he goes to look for the missing one
			return
		g.meet_wait = -1.0
	g.wait_t -= DT
	if g.wait_t > 0.0:
		return
	g.route_i = (g.route_i + 1) % g.route.size()
	g.wait_t = float(g.route[g.route_i][1])
	_go(g, g.route[g.route_i][0], g.speed)


## Walks the current path; returns true once at the end.
func _walk(g: Guard) -> bool:
	if g.path.is_empty():
		return true
	var budget := g.path_speed * DT
	while budget > 0.0 and not g.path.is_empty():
		var to := g.path[0] - g.pos
		var d := to.length()
		if d > 0.001:
			g.facing = to / d
		if d <= budget:
			g.pos = g.path[0]
			g.path.remove_at(0)
			budget -= d
		else:
			g.pos += to / d * budget
			budget = 0.0
	return g.path.is_empty()


func _go(g: Guard, to: Vector2, sp: float) -> void:
	g.path = nav_path(g.pos, to)
	g.path_speed = sp


func _overwatch() -> void:
	var k := agents[KEEPER]
	if not k.in_play() or not k.overwatch or k.ammo <= 0:
		return
	for g in guards:
		if g.state != STARTLED:
			continue
		var to := g.pos - k.pos
		if to.length() <= AIM_MAX and absf(k.ow_dir.angle_to(to)) <= deg_to_rad(OVERWATCH_DEG / 2.0) and los(k.pos, g.pos, k.perch):
			k.overwatch = false
			_fire(k, g.idx, g.pos)
			events.append(["overwatch", g.pos])
			return


func _mines() -> void:
	for m in mines.duplicate():
		if not m[1]:
			continue
		var p: Vector2 = m[0]
		var boom := false
		for a in agents:
			if a.in_play() and a.idx != FUSE and a.pos.distance_to(p) < MINE_TRIGGER:
				boom = true
		for g in guards:
			if g.state != DEAD and g.pos.distance_to(p) < MINE_TRIGGER:
				boom = true
		if not boom:
			continue
		mines.erase(m)
		events.append(["boom", p])
		for g in guards:
			if g.state != DEAD and g.pos.distance_to(p) < MINE_BLAST:
				_kill(g, "mine")
		for a in agents:
			if a.in_play() and a.pos.distance_to(p) < MINE_BLAST:
				_die(a, "%s stepped on a mine" % NAMES[a.idx] if a.idx != FUSE else "Fuse was caught by a mine")
		noise(p, 20.0, false)


func _mast() -> void:
	if charge_planted and not mast_down:
		charge_t -= DT
		if charge_t <= 0.0:
			mast_down = true
			charge_planted = false
			events.append(["blast", Level.MAST])
			for a in agents:
				if a.in_play() and a.pos.distance_to(Level.MAST) < BLAST:
					_die(a, "%s was too close to the mast" % NAMES[a.idx])
			for g in guards:
				if g.state != DEAD and g.pos.distance_to(Level.MAST) < BLAST:
					_kill(g, "blast")
			_sound_alarm()
			for g in guards:
				if g.state != DEAD:
					g.state = ALERT
					g.alert_t = 0.0
					g.siren_runner = false
					g.point = Level.MAST + Vector2(0, 8)
					_go(g, g.point, CHASE)
	if truck_t > 0.0:
		truck_t -= DT
		if truck_t <= 0.0 and not truck_arrived:
			truck_arrived = true
			events.append(["truck", Level.TRUCK_STOP])
			for i in Level.REINFORCEMENT_POSTS.size():
				var g := Guard.new()
				g.idx = guards.size()
				g.id = "R%d" % (i + 1)
				g.name = "reinforcement"
				g.kind = "reinforcement"
				g.pos = Level.TRUCK_STOP + Vector2(i * 0.8 - 1.2, 0)
				g.post = Level.REINFORCEMENT_POSTS[i]
				g.wary = true
				g.beat = [[Vector2.UP, 3.0], [Vector2.RIGHT, 3.0], [Vector2.DOWN, 3.0], [Vector2.LEFT, 3.0]]
				g.beat_i = i % 4
				guards.append(g)
				_go(g, g.post, CHASE)


func _goal() -> void:
	if result != "":
		return
	match mission.goal:
		"boat":
			_boat()
			return
		"mast":
			if not mast_down:
				return
		"clear", "reach":
			for g in guards:
				if g.state != DEAD:
					return
			if mission.goal == "reach" and agents[active].pos.distance_to(mission.flag) > 1.6:
				return
	result = "won"
	events.append(["won", agents[active].pos])


func _boat() -> void:
	if not mast_down:
		return
	for a in agents:
		if a.in_play() and a.pos.distance_to(Level.BOARD_POINT) < Level.BOARD_RADIUS:
			a.aboard = true
			if a.carrying >= 0:
				guards[a.carrying].body_carried = false
				a.carrying = -1
			events.append(["aboard", a.pos])
			if a.idx == active:
				var n := next_in_play(active)
				if n >= 0:
					active = n
	for a in agents:
		if not a.aboard and not a.benched:
			return
	result = "won"
	events.append(["won", Level.BOAT])


# ======================================================================= geometry

## Line of sight: buildings block it. From or to the lighthouse top nothing does.
func los(a: Vector2, b: Vector2, high := false) -> bool:
	if high:
		return true
	for o in Level.OBSTACLES:
		if o[0] == "building" and seg_rect(a, b, o[1]):
			return false
	return true


static func seg_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false


func _nav_blocked(a: Vector2, b: Vector2, margin := 0.3) -> bool:
	for o in Level.OBSTACLES:
		if o[0] in ["building", "rock", "hedge"] and seg_rect(a, b, (o[1] as Rect2).grow(margin)):
			return true
	for f in fences:
		if f[2] and margin > 0.3:
			continue   # the squad goes through a cut panel (guards keep their old paths)
		if seg_rect(a, b, (f[0] as Rect2).grow(0.2)):
			return true
	return false


func _build_nav() -> void:
	_nav = PackedVector2Array(Level.NAV)
	_nav_adj = []
	for i in _nav.size():
		var row := []
		for j in _nav.size():
			if i != j and not _nav_blocked(_nav[i], _nav[j]):
				row.append(j)
		_nav_adj.append(row)


## Shortest path for a guard (straight if clear, else through the corner points). Deterministic.
func nav_path(from: Vector2, to: Vector2, margin := 0.3) -> PackedVector2Array:
	if not _nav_blocked(from, to, margin):
		return PackedVector2Array([to])
	var n := _nav.size()
	var dist := []
	var prev := []
	dist.resize(n + 1)
	prev.resize(n + 1)
	var done := []
	done.resize(n + 1)
	for i in n + 1:
		dist[i] = INF
		prev[i] = -1
		done[i] = false
	for i in n:
		if not _nav_blocked(from, _nav[i], margin):
			dist[i] = from.distance_to(_nav[i])
	while true:
		var u := -1
		for i in n + 1:
			if not done[i] and dist[i] < INF and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0 or u == n:
			break
		done[u] = true
		for v in _nav_adj[u]:
			var nd: float = dist[u] + _nav[u].distance_to(_nav[v])
			if nd < dist[v]:
				dist[v] = nd
				prev[v] = u
		if not _nav_blocked(_nav[u], to, margin):
			var nd2: float = dist[u] + _nav[u].distance_to(to)
			if nd2 < dist[n]:
				dist[n] = nd2
				prev[n] = u
	if prev[n] < 0:
		return PackedVector2Array([to])   # no route: walk straight (should not happen)
	var out := PackedVector2Array([to])
	var k: int = prev[n]
	while k >= 0:
		out.insert(0, _nav[k])
		k = prev[k]
	return out


# ======================================================================= for the view

## The squad member's danger for the portraits: [level, ring]. level 0 calm, 1 suspicious
## (amber), 2 seen (red, ring = what is left of the shout window, 0..1).
func danger(i: int) -> Array:
	var level := 0
	var ring := 0.0
	for g in guards:
		if g.state == STARTLED and g.startle_agent == i:
			level = 2
			ring = maxf(ring, g.startle_t / g.startle_len)
		elif g.state == ALERT and g.point.distance_to(agents[i].pos) < 3.0 and _sight(g)[0] == i:
			level = 2
			ring = maxf(ring, 0.0)
		elif level < 1 and g.meter_agent == i and g.meter > 0.0:
			level = 1
	return [level, ring]


## Where a marked guard will walk in the next MARK_AHEAD seconds (a straight read of his route).
func route_ahead(g: Guard) -> PackedVector2Array:
	var out := PackedVector2Array([g.pos])
	if g.route.is_empty():
		return out
	var left := MARK_AHEAD * g.speed
	var p := g.pos
	var pts := Array(g.path)
	var i := g.route_i
	for k in 12:
		if pts.is_empty():
			i = (i + 1) % g.route.size()
			pts = [g.route[i][0]]
		var q: Vector2 = pts.pop_front()
		var d := p.distance_to(q)
		if d >= left:
			out.append(p + (q - p).normalized() * left)
			break
		out.append(q)
		left -= d
		p = q
	return out


## The run's summary tags and measures.
func summary() -> Dictionary:
	var mins := maxf(clock / 60.0, 1.0 / 60.0)
	var delay := 0.0
	for d in switch_delays:
		delay += d
	return {
		"mission": mission.id,
		"time": clock,
		"result": result,
		"silent": not alarm_before_mast,
		"takedowns": takedowns,
		"bodies_found": bodies_found,
		"bullets": bullets_used,
		"switches": switches,
		"switches_per_min": switches / mins,
		"switch_to_input": delay / switch_delays.size() if switch_delays.size() > 0 else 0.0,
		"saves": saves,
		"misses": misses,
		"wrong_actions": wrong_actions,
	}


## A hash of everything that moves, for determinism tests.
func digest() -> int:
	var parts := [tick, active, result]
	for a in agents:
		parts.append([snappedf(a.pos.x, 0.0001), snappedf(a.pos.y, 0.0001), a.hp, a.ammo, a.aboard])
	for g in guards:
		parts.append([g.id, snappedf(g.pos.x, 0.0001), snappedf(g.pos.y, 0.0001), g.state, snappedf(g.meter, 0.001)])
	return hash(str(parts))
