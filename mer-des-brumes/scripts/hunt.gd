class_name Hunt
extends Node3D
## The hunt a big map starts (2026-12-25): a hidden island that rises out of the mist when you come
## near, the Kraken that guards it, and the big treasure behind. The boss is a Game.Boat of kind
## "boss" in game.enemies, so aiming, cannonballs and its hull bar work as for a ship; its moves and
## blows are here. Each blow shows a red circle first: sail out of it. The place is saved
## (`s.hunt`) until the chest is taken; being sunk or fleeing lets you come back, the boss healed.

const REVEAL := 78.0       # how near the island shows
const WAKE := 40.0         # how near (from its island) the boss attacks
const LEASH := 34.0        # how far from its island the boss swims
const RISE_T := 3.0
const TAKE := 9.0          # how near the chest you take it
const BODY_R := 7.0        # ships can't sail through the boss
const ZONE_Y := 0.75

var game: Game
var at := Vector2.ZERO
var isl := {}              # its entry in game.isles, once shown
var land: Node3D
var chest: Node3D
var chest_at := Vector2.ZERO
var boss: Game.Boat
var build := {}
var shown_t := -1.0        # seconds since the island showed (-1: still hidden)
var done := false          # chest taken: the island goes back to the mist once you are far
var angry := false
var dive := {}             # {t, dur, to: Vector2} while it swims under the water
var zones := []            # blows on their way: {k, n, p, r, t, dur, dmg, arm|ball, from}
var next_t := 0.0
var blows := 0


func setup(g: Game) -> void:
	game = g
	at = Vector2(g.s.hunt.x, g.s.hunt.z)


func won() -> bool:
	return bool(game.s.hunt.get("won", false))


## Where the purple arrow points, and what it says.
func goal() -> Vector3:
	var p := chest_at if won() and shown_t >= 0 else at
	return Vector3(p.x, 0, p.y)


func goal_name() -> String:
	return "Gros trésor" if won() else "Île cachée"


func update(dt: float) -> void:
	var d := game.P.xz().distance_to(at)
	if shown_t < 0:
		if d < REVEAL:
			_show()
		return
	if shown_t < RISE_T:
		shown_t += dt
		land.position.y = lerpf(-13.0, 0.0, smoothstep(0.0, RISE_T, shown_t))
		if game.rng.randf() < dt * 14.0:
			var a := game.rng.randf() * TAU
			var r: float = Rules.HUNT_R * 1.1
			game.puff(Vector3(at.x + cos(a) * r, 0.8, at.y + sin(a) * r), Color8(0xe6, 0xee, 0xee), 1, 1.6, 1.0, 1.2, 1.6)
	if done:
		if d > 115:
			remove()
		return
	if won():
		chest.get_node("beam").visible = true
		if game.alive and game.P.xz().distance_to(chest_at) < TAKE:
			_take_chest()
	else:
		_update_boss(dt)
	_update_zones(dt)


func _show() -> void:
	shown_t = 0.0
	var a := (game.P.xz() - at).angle()
	land = Models.island(at.x, at.y, Rules.HUNT_R, false, a)
	land.position.y = -13.0
	add_child(land)
	chest = Boss.chest()
	var out := Vector2(cos(a), sin(a))
	chest.position = Vector3(out.x, 0, out.y) * Rules.HUNT_R * 0.84 + Vector3(0, 1.4, 0)
	chest.rotation.y = atan2(out.x, out.y)
	land.add_child(chest)
	chest_at = at + out * Rules.HUNT_R * 0.84
	isl = {"x": at.x, "z": at.y, "r": Rules.HUNT_R, "port": "", "deco": "", "hunt": true}
	game.isles.append(isl)
	if not won():
		_spawn_boss(at + out * (Rules.HUNT_R + 9.0))
	game.hud.toast("Une île sort de la brume…")


## The island (and its boss) go away.
func remove() -> void:
	_clear_zones()
	game.isles.erase(isl)
	if boss and game.enemies.has(boss):
		if game.combat and game.combat.e == boss:
			game.end_combat()
		game.enemies.erase(boss)
		boss.node.queue_free()
	boss = null
	if game.hunt == self:
		game.hunt = null
	queue_free()


# ---------------------------------------------------------------- the boss

func _spawn_boss(p: Vector2) -> void:
	var b := Game.Boat.new()
	b.kind = "boss"
	b.name = "Le Kraken"
	b.node = Boss.kraken()
	b.node.position = Vector3(p.x, 0, p.y)
	b.arcs = Node3D.new()
	b.node.add_child(b.arcs)
	b.st = {"speed": 6.0, "turn": 1.6, "side": 0, "bow": 0, "stern": 0, "range": 0.0, "hook": false, "max_hp": 100, "grapple": 0.0}
	b.h = atan2(game.P.xz().x - p.x, game.P.xz().y - p.y)
	b.node.rotation.y = b.h
	game.add_child(b.node)
	game.enemies.append(b)
	boss = b
	_size_boss()


## Its strength follows the hull you sail, so every ship can win and upgrades help.
func _size_boss() -> void:
	build = Rules.boss_build(game.s.ship, int(game.s.stats.boss))
	boss.max_hp = build.hp
	boss.hp = boss.max_hp
	boss.st.max_hp = build.hp
	_set_angry(false)


func _set_angry(on: bool) -> void:
	angry = on
	Boss.set_angry(boss.node, on)


func fighting() -> bool:
	return game.combat and game.combat.e == boss and game.alive


## Under water: nothing can hit it.
func hidden() -> bool:
	return not dive.is_empty()


func _update_boss(dt: float) -> void:
	if boss == null or boss.state == "sink":
		return
	var pp := game.P.xz()
	boss.aggro_cd -= dt
	if not fighting():
		_clear_zones()
		dive = {}
		if boss.hp < boss.max_hp or angry:
			_size_boss()
		if game.alive and game.combat.is_empty() and not game.hud.port_open() and shown_t >= RISE_T and boss.aggro_cd <= 0 and pp.distance_to(at) < WAKE:
			_size_boss()
			next_t = 2.0
			blows = 0
			game.start_combat(boss, "fight")
	var speed := 0.0
	var fw := pp - boss.xz()
	if fighting():
		if not angry and boss.hp < boss.max_hp * 0.5:
			_set_angry(true)
			game.hud.toast("Le Kraken est furieux !", "bad")
		boss.h += clampf(Rules.wrap_a(atan2(fw.x, fw.y) - boss.h), -boss.st.turn * dt, boss.st.turn * dt)
		if fw.length() > 17.0:
			speed = boss.st.speed * (1.25 if angry else 1.0)
		if dive.is_empty():
			next_t -= dt
			if next_t <= 0:
				_strike()
	else:
		# back beside its chest
		var home := at + (chest_at - at).normalized() * (Rules.HUNT_R + 9.0)
		if home.distance_to(boss.xz()) > 2.0:
			speed = game.steer_to(boss, home.x, home.y, dt, 4.0, 1.6)
		else:
			boss.h += clampf(Rules.wrap_a(atan2(fw.x, fw.y) - boss.h), -dt, dt)
	if not dive.is_empty():
		_update_dive(dt)
	else:
		game.move_boat(boss, speed, dt)
		_hold_near()
		boss.node.position.y = move_toward(boss.node.position.y, Rules.wave(boss.xz().x, boss.xz().y, game.time) * 0.5, dt * 9.0)
		# ships don't sail through it
		if game.alive:
			var off := pp - boss.xz()
			if off.length() < BODY_R:
				off = (off if off.length() > 0.01 else Vector2(1, 0)).normalized() * BODY_R
				boss.node.position.x = pp.x - off.x
				boss.node.position.z = pp.y - off.y
	boss.node.rotation.y = boss.h
	if pp.distance_to(boss.xz()) < 110:
		Boss.animate(boss.node, game.time, angry)


func _hold_near() -> void:
	var off := boss.xz() - at
	if off.length() > LEASH:
		off = off.normalized() * LEASH
		boss.node.position.x = at.x + off.x
		boss.node.position.z = at.y + off.y


## Where the player's ship will be in `t` seconds if it holds its course: a turn, a brake or a
## burst of speed dodges the blow.
func _lead(t: float) -> Vector2:
	return game.P.xz() + Vector2(sin(game.P.h), cos(game.P.h)) * game.P.v * t


## The next blow: tentacles, a burst of ink, or (one in four, or when you are far) a dive.
func _strike() -> void:
	blows += 1
	next_t = 2.6 if angry else 3.4
	var far := game.P.xz().distance_to(boss.xz()) > 30.0
	if blows % 4 == 0 or far:
		_dive()
	elif blows % 2 == 1:
		_slam(_lead(1.6), 1.6)
		if angry:
			# a second tentacle cuts off one side
			var side := Vector2(cos(game.P.h), -sin(game.P.h)) * (7.0 if game.rng.randf() < 0.5 else -7.0)
			_slam(_lead(2.1) + side, 2.1)
	else:
		for i in (5 if angry else 3):
			var t := 1.5 + i * 0.3
			var j := Vector2.from_angle(game.rng.randf() * TAU) * (0.0 if i == 0 else game.rng.randf_range(2.0, 6.0))
			_spit(_lead(t) + j, t)


func _zone(k: String, p: Vector2, r: float, dur: float, dmg: float) -> Dictionary:
	var n := Boss.warning()
	n.position = Vector3(p.x, ZONE_Y, p.y)
	n.scale = Vector3(r, 1, r)
	add_child(n)
	var z := {"k": k, "n": n, "p": p, "r": r, "t": 0.0, "dur": dur, "dmg": dmg}
	zones.append(z)
	return z


## A great tentacle rises beside the circle and falls across it.
func _slam(p: Vector2, dur: float) -> void:
	var z := _zone("slam", p, 4.2, dur, build.slam)
	var dir := (p - boss.xz()).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(0, 1)
	var arm := Boss.tentacle(10.0, 1.25)
	if angry:
		(arm.material_override as ShaderMaterial).set_shader_parameter("skin", Boss.SKIN_ANGRY)
	arm.position = Vector3(p.x - dir.x * 5.0, -9.0, p.y - dir.y * 5.0)
	arm.rotation.y = atan2(dir.x, dir.y)
	add_child(arm)
	z.arm = arm


func _spit(p: Vector2, dur: float) -> void:
	var z := _zone("ink", p, 2.8, dur, build.ink)
	z.ball = Boss.ink()
	z.from = boss.pos() + Vector3(0, 3.5, 0) + Vector3(sin(boss.h), 0, cos(boss.h)) * 2.5
	z.ball.position = z.from
	add_child(z.ball)


## It goes under and comes up where you are heading.
func _dive() -> void:
	var p := _lead(1.9)
	if p.distance_to(at) > LEASH:
		p = at + (p - at).normalized() * LEASH
	# never up through the beach
	if p.distance_to(at) < Rules.HUNT_R + 6.0:
		p = at + (p - at).normalized() * (Rules.HUNT_R + 6.0)
	dive = {"t": 0.0, "dur": 2.2, "to": p}
	_zone("dive", p, 6.0, 2.2, build.dive)
	game.splash(boss.pos())


func _update_dive(dt: float) -> void:
	dive.t += dt
	var n := boss.node
	if dive.t < 0.9:
		n.position.y = lerpf(0.0, -14.0, smoothstep(0.0, 0.9, dive.t))
	else:
		n.position = Vector3(dive.to.x, lerpf(-14.0, 0.0, smoothstep(dive.dur - 0.45, dive.dur, dive.t)), dive.to.y)
	if dive.t >= dive.dur:
		dive = {}
		boss.v = 0


func _update_zones(dt: float) -> void:
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		z.t += dt
		var k: float = z.t / z.dur
		if k < 1.0:
			var f := maxf(0.02, k)
			z.n.get_node("fill").scale = Vector3(f, 1, f)
			if z.has("ball"):
				var to := Vector3(z.p.x, 0.5, z.p.y)
				z.ball.position = z.from.lerp(to, k) + Vector3(0, sin(PI * k) * 9.0, 0)
			if z.has("arm"):
				# up out of the water, a wind-up backwards, then down hard
				z.arm.position.y = lerpf(-9.0, -0.8, smoothstep(0.0, 0.45, k))
				var fall := smoothstep(0.86, 1.0, k)
				Boss.pose(z.arm, lerpf(-0.12 - 0.2 * k, 1.25, fall), lerpf(-0.7, 0.35, fall), game.time * 4.0, lerpf(0.3, 0.02, fall))
		elif not z.get("hit", false):
			z.hit = true
			z.n.visible = false
			_land(z)
		if k >= 1.0:
			# the tentacle lies a moment, then slips back under
			if z.has("arm"):
				z.arm.position.y = lerpf(-0.8, -9.0, smoothstep(0.25, 0.9, z.t - z.dur))
			if not z.has("arm") or z.t > z.dur + 0.9:
				_free_zone(z)
				zones.remove_at(i)
				continue


func _land(z: Dictionary) -> void:
	var p := Vector3(z.p.x, 0.4, z.p.y)
	if z.k == "ink":
		game.puff(p, Boss.INK, 5, 0.7, 3.0, 3.0, 0.8)
	else:
		for j in 6:
			var a := TAU * j / 6.0
			game.splash(p + Vector3(cos(a), 0, sin(a)) * float(z.r) * 0.7)
		game.puff(p, Color8(0xee, 0xf3, 0xf2), 6, 0.8, 4.0, 3.0, 0.8)
	if fighting() and game.P.xz().distance_to(z.p) < float(z.r) + 0.8:
		game.debris(game.P.pos() + Vector3(0, 1.2, 0), 7)
		game.hurt(game.P, z.dmg, false, boss)


func _free_zone(z: Dictionary) -> void:
	z.n.queue_free()
	for k in ["arm", "ball"]:
		if z.has(k):
			z[k].queue_free()


func _clear_zones() -> void:
	for z in zones:
		_free_zone(z)
	zones.clear()


## Its hull is down: called by Game.enemy_defeated.
func beaten() -> void:
	_clear_zones()
	dive = {}
	game.s.hunt.won = true
	game.s.stats.boss += 1
	# what it took from you when it sank you comes back
	game.s.coins += boss.coins
	game.save()
	game.puff(boss.pos() + Vector3(0, 2, 0), Boss.INK, 14, 1.2, 5.0, 5.0, 1.6)
	game.hud.toast("Le Kraken est vaincu ! Le coffre est à vous : approchez-vous de la lumière dorée.", "gold")


func _take_chest() -> void:
	var gold := Rules.hunt_gold(game.s.ship)
	game.s.coins += gold
	game.s.hunt = {}
	game.save()
	done = true
	chest.visible = false
	game.puff(Vector3(chest_at.x, 3, chest_at.y), Boss.GOLD, 24, 0.5, 4.5, 7.0, 1.8)
	game.hud.toast("Gros trésor ! +%s pièces" % Rules.fmt(gold), "gold")
