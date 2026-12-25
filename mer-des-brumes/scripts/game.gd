class_name Game
extends Node3D
## Mer des Brumes: sail the archipelago, fight broadsides, dig up treasure, upgrade at the port.
## Ported from the web prototype (web/index.html). The rules are in rules.gd, the models in
## models.gd and the interface in hud.gd. Tests set `driven = true` and call step() themselves.

const CAM_FOV := 38.0
const SAVE_EVERY := 4.0

class Boat:
	extends RefCounted
	var node: Node3D
	var is_player := false
	var h := 0.0
	var v := 0.0
	var hp := 100.0
	var max_hp := 100.0
	var st := {}
	var rl := {}          # battery -> seconds until loaded
	var name := ""
	var lvl := 1
	var hk := "chaloupe"
	var offline := false
	var coins := 0
	var aggro_cd := 0.0
	var state := "wander"  # wander, attack, defend, sink
	var tgt := Vector2.INF
	var sink_t := 0.0
	var arcs: Node3D
	var wake_t := 0.0
	var skin := "classique"
	var ai_t := 0.0
	var ai_h := 0.0
	var ai_s := 0.0
	var up := {}
	var fighters := []     # its crew and captain, for a boarding
	var kind := "pirate"   # pirate, corsaire (the king's) or marchand (Rules.FLEET)
	var foe: Boat = null   # another ship it fights (corsairs hunt pirates; pirates fight back)

	func pos() -> Vector3:
		return node.position

	func xz() -> Vector2:
		return Vector2(node.position.x, node.position.z)

	func view() -> Dictionary:
		return {"x": node.position.x, "z": node.position.z, "h": h, "v": v}


var s: Dictionary
var rng := RandomNumberGenerator.new()
var driven := false
var save_path := Rules.SAVE_PATH
var time := 0.0
var P := Boat.new()
var alive := true
var throttle := 0.0
var last_input := -99.0
var auto_flee := false
## Connected = the game is in front of the player. Only a disconnected player's ship defends
## itself (manoeuvres and fires on its own); a connected player aims every volley with the
## green stick.
var connected := true
var away_fight := false
var respawn_t := -1.0
var enemies: Array[Boat] = []
var spawn_timers: Array[float] = []
var combat := {}          # {e: Boat, mode: pending|fight|flee, t, no_ammo}
var treasure := {}        # {pos: Vector3, node, gold}
var hunt: Hunt = null     # the hidden island and its boss, while a big map is followed
var balls := []
var parts := []
var isles: Array = []
var tower_t := 0.0
var save_t := 0.0
var name_idx := 0
## keyboard (or a test's) input: turn left / right, more / less sail
var kb := {"l": false, "r": false, "f": false, "b": false}

var camera: Camera3D
var sun: DirectionalLight3D
var sea: MeshInstance3D
var port_deco: MeshInstance3D
var hud: Hud
var cam_off := Vector3(0, 62, 50)

var _ball_mesh := Models.ball(0.28, 6, 3)
var _puff_mesh := Models.ball(1.0, 5, 3)
var _chip_mesh := Models.box(1, 1, 1)
var _foam_mesh := Models.foam_mesh()
var gulls: Node3D
var _lit := {}
var aim_mark: Node3D
var hook_mark: Node3D
var _hook_line: MeshInstance3D
var _hook_im: ImmediateMesh
## The grapple lands where the purple stick says: its direction AND its reach (2026-12-12),
## from HOOK_MIN to the grapple's length. It catches a ship whose hull is under the ring.
const HOOK_MIN := 3.0
const HOOK_RING := 1.3
const HOOK_CATCH := HIT_R + 0.8
## The men who cross the grapple's rope at a boarding: {n, fi, t, from: Boat, to: Boat, spot}
var boarders := []
## Muskets, pistols and grenades fired across from deck to deck (show only): {n, from, to, t, dur, arc, k}
var shots := []
## How close the camera has come in (1 = sailing; less in a fight, least at a boarding).
var cam_zoom := 1.0
const HOOK_PURPLE := Color8(0xa0, 0x5c, 0xe0)
## Grapples in flight: {n, rope, from: Boat, to: Vector3, boat, t, dur}
var hooks := []
var hook_cd := 0.0
var _rope: MeshInstance3D
var _clash_t := 0.0
var _aim_line: MeshInstance3D
const AIM_RED := Color8(0xe2, 0x3b, 0x2e)
## How far the red line reaches when nothing is in the way (lost in the fog: "infinite").
const LINE_LEN := 220.0
## A ship's size for the red line and for balls landing on it.
const HIT_R := 3.0


## The boss is bigger than a ship.
static func hit_r(e: Boat) -> float:
	return 4.6 if e.kind == "boss" else HIT_R


## Ball flight: seconds per metre and a fixed part (faster balls, flatter arc).
const BALL_SPM := 1.0 / 120.0
const BALL_T0 := 0.06
const BALL_ARC := 1.2


func _ready() -> void:
	rng.randomize()
	s = Rules.load_game(save_path)
	_build_world()
	rebuild_player()
	P.node.position = Rules.DOCK
	P.hp = P.max_hp
	for k in Rules.FLEET:
		for i in Rules.FLEET[k]:
			spawn_enemy(true, k)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	_on_resize()
	get_viewport().size_changed.connect(_on_resize)
	camera.position = Rules.DOCK + cam_off
	_aim_camera()
	if s.hunt:
		_start_hunt()
	hud.toast("Vous partez avec %s pièces et %d cartes au trésor." % [Rules.fmt(s.coins), s.maps])


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Models.FOG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(0xb8, 0xc8, 0xc6)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Models.FOG
	env.fog_density = 1.0
	env.fog_depth_begin = 75.0
	env.fog_depth_end = 185.0
	env.fog_depth_curve = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color8(0xff, 0xf0, 0xda)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)
	sun.look_at_from_position(Vector3(-40, 85, 25), Vector3.ZERO, Vector3.UP)
	camera = Camera3D.new()
	camera.fov = CAM_FOV
	camera.near = 0.5
	camera.far = 500.0
	add_child(camera)
	sea = Models.sea()
	add_child(sea)
	isles = Rules.islands()
	for i in isles.size():
		var isl: Dictionary = isles[i]
		var node := Models.island(isl.x, isl.z, isl.r, i == 0, isl.get("pa", NAN) if isl.port != "" else (isl.get("da", NAN) if isl.deco != "" else NAN))
		var dress := Isles.dress(isl, i == 0)
		node.add_child(dress)
		isl["node"] = dress
		add_child(node)
	rebuild_port()
	_build_aim_mark()
	_build_gulls()


## Gulls: a few circle over the port and the islands, a few follow the ship.
func _build_gulls() -> void:
	gulls = Node3D.new()
	add_child(gulls)
	for i in 10:
		var gl := Models.gull()
		var isl: Dictionary = isles[(i / 2) % 4]
		gl.set_meta("c", Vector3(isl.x, 0, isl.z) if i >= 4 else Vector3.INF)
		gl.set_meta("r", 6.0 + (i % 3) * 3.0 if i >= 4 else 7.0 + i * 2.5)
		gl.set_meta("y", 11.0 + (i % 4) * 2.0)
		gl.set_meta("w", (0.35 + (i % 3) * 0.08) * (1 if i % 2 else -1))
		gl.set_meta("ph", i * 1.7)
		gulls.add_child(gl)


func _update_gulls(t: float) -> void:
	var pp := P.pos()
	for gl: Node3D in gulls.get_children():
		var c: Vector3 = gl.get_meta("c")
		if not c.is_finite():
			c = Vector3(pp.x, 0, pp.z) - Vector3(sin(P.h), 0, cos(P.h)) * 4.0
		var r: float = gl.get_meta("r")
		var w: float = gl.get_meta("w")
		var ph: float = gl.get_meta("ph")
		var a := t * w + ph
		var y: float = gl.get_meta("y") + sin(t * 0.7 + ph) * 1.2
		gl.position = c + Vector3(cos(a) * r, y, sin(a) * r)
		# flying along the circle, banking into the turn
		var dir := Vector3(-sin(a), 0, cos(a)) * signf(w)
		gl.rotation = Vector3(0, atan2(dir.x, dir.z), -signf(w) * 0.35)
		var flap := sin(t * 7.0 + ph) * 0.55 if sin(t * 0.5 + ph) > -0.3 else 0.12
		gl.get_node("L").rotation.z = -flap
		gl.get_node("R").rotation.z = flap


## Animals, flags and windmills move on the islands near the ship.
func _update_isles() -> void:
	var pp := P.xz()
	for isl in isles:
		var n: Node3D = isl.get("node")
		if n and pp.distance_to(Vector2(isl.x, isl.z)) < 110.0 + float(isl.r):
			Isles.animate(n, time)


## The aim on the water: a red line from the ship that runs on until it meets a ship or an
## island (no ring on the target).
func _build_aim_mark() -> void:
	aim_mark = Node3D.new()
	aim_mark.visible = false
	add_child(aim_mark)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.08, 1.0)
	_aim_line = Models.instance(bm, Models.flat_mat(AIM_RED, 0.9), false)
	aim_mark.add_child(_aim_line)
	# the purple grapple line, the same way
	hook_mark = Node3D.new()
	hook_mark.visible = false
	add_child(hook_mark)
	# the grapple's aim: a dashed curve through the air and a small ring where it lands
	_hook_im = ImmediateMesh.new()
	_hook_line = Models.instance(_hook_im, Models.flat_mat(HOOK_PURPLE, 0.9), false)
	hook_mark.add_child(_hook_line)
	# the rope between two ships at a boarding (and behind a flying grapple)
	var rm := BoxMesh.new()
	rm.size = Vector3(0.12, 0.12, 1.0)
	_rope = Models.instance(rm, _lit_mat(Color8(0x6b, 0x55, 0x3c)), false)
	_rope.visible = false
	add_child(_rope)


func _on_resize() -> void:
	var sz := get_viewport().get_visible_rect().size
	cam_off = Vector3(0, 62, 50) if sz.x < sz.y else Vector3(0, 46, 38)


func rebuild_port() -> void:
	if port_deco:
		port_deco.queue_free()
	port_deco = Models.port_deco(s.base.defense, s.base.coffre)
	add_child(port_deco)


func pstats() -> Dictionary:
	return Rules.player_stats(s)


func rebuild_player() -> void:
	var old := P.node
	P.node = Models.ship(Models.player_cfg(s))
	P.is_player = true
	P.name = "Vous"
	P.st = pstats()
	P.max_hp = P.st.max_hp
	P.hp = minf(P.hp, P.max_hp)
	if old:
		P.node.position = old.position
		P.node.rotation = old.rotation
		old.queue_free()
	add_child(P.node)
	P.arcs = Models.arcs(P.st)
	P.node.add_child(P.arcs)


## The kind of ship the sea lacks most (Rules.FLEET), for the next one to sail out.
func missing_kind() -> String:
	var best := "pirate"
	var gap := 0
	for k in Rules.FLEET:
		var n := 0
		for e in enemies:
			if e.kind == k and e.state != "sink":
				n += 1
		if Rules.FLEET[k] - n > gap:
			gap = Rules.FLEET[k] - n
			best = k
	return best


## A ship of `kind` sails out of one of its ports (pirates: online players may attack you,
## offline ones only defend; corsairs hunt pirates; merchants carry gold from port to port).
func spawn_enemy(far: bool, kind := "") -> Boat:
	if kind == "":
		kind = missing_kind()
	var x := 0.0
	var z := 0.0
	var h := rng.randf() * TAU
	var ports := Rules.ports_of(isles, kind)
	if not ports.is_empty():
		var pick: Dictionary = ports[rng.randi() % ports.size()]
		if far and P.node:
			for isl in ports:
				if Rules.port_mouth(isl).distance_to(P.xz()) > Rules.port_mouth(pick).distance_to(P.xz()):
					pick = isl
		var m := Rules.port_mouth(pick) + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		x = m.x
		z = m.y
		var pa: float = pick.get("pa", 0.0)
		h = atan2(cos(pa), sin(pa))   # bow out to sea
	else:
		for t in 50:
			var a := rng.randf() * TAU
			var d := rng.randf_range(70, Rules.WORLD_R - 15)
			x = cos(a) * d
			z = sin(a) * d
			var clear := true
			for i in isles:
				if Vector2(i.x - x, i.z - z).length() <= i.r + 6:
					clear = false
			if clear and (not far or P.node == null or Vector2(P.node.position.x - x, P.node.position.z - z).length() > 90):
				break
	var e := Boat.new()
	e.kind = kind
	match kind:
		"corsaire":
			e.lvl = clampi(2 + int(rng.randf() * rng.randf() * 4), 1, 5)
		"marchand":
			e.lvl = 1 + int(rng.randf() * 5)
		_:
			e.lvl = 1 + int(rng.randf() * rng.randf() * 5)
			e.offline = rng.randf() < 0.45
	var bd := Rules.npc_build(kind, e.lvl, rng)
	e.hk = bd.hull
	e.st = bd.st
	e.up = bd.up
	e.fighters = Rules.fighters(bd.crew, int(bd.up.get("capitaine", 0)))
	var colors := {}
	match kind:
		"corsaire":
			e.skin = "royal"
		"marchand":
			e.skin = "negoce"
		_:
			# other players show off their styles; the rest sail dark wood and grey canvas
			var dark := Color8(0x1d, 0x1f, 0x21)
			colors = {"hull": Color8(0x4f, 0x3a, 0x2c), "band": Color8(0x2a, 0x26, 0x22),
				"sail": Color8(0x9b, 0x9a, 0x92) if e.offline else Color8(0x3c, 0x42, 0x46), "sail2": Color8(0x8e, 0x8d, 0x86) if e.offline else Color8(0x34, 0x3a, 0x3e), "trim": dark, "flag": dark}
			if e.lvl >= 2 and rng.randf() < 0.4:
				e.skin = Rules.SKINS[rng.randi_range(1, Rules.SKINS.size() - 1)].k
				colors = {}
	var cfg := Models.ship_cfg(e.hk, bd.up, Models.crew_kinds(bd.crew), colors, e.skin, bool(e.st.hook))
	cfg.cargo = kind == "marchand"
	# the guns it really has (a merchant carries few)
	cfg.side = e.st.side
	cfg.bow = e.st.bow
	cfg.stern = e.st.stern
	e.node = Models.ship(cfg)
	e.node.position = Vector3(x, 0, z)
	add_child(e.node)
	var names: Array = Rules.SHIP_NAMES.get(kind, Rules.NAMES)
	e.name = names[name_idx % names.size()]
	name_idx += 1
	e.h = h
	e.max_hp = e.st.max_hp
	e.hp = e.max_hp
	e.coins = bd.coins
	e.aggro_cd = rng.randf_range(8, 20)
	enemies.append(e)
	return e


## Where a ship heads next: merchants sail from port to port, the others roam.
func _wander_target(e: Boat) -> Vector2:
	if e.kind == "marchand":
		var stops := []
		for isl in isles:
			if isl.get("port", "") != "" and Rules.port_mouth(isl).distance_to(e.xz()) > 40:
				stops.append(Rules.port_mouth(isl))
		if stops:
			return stops[rng.randi() % stops.size()]
	var a := rng.randf() * TAU
	var r := rng.randf_range(60, Rules.WORLD_R - 20)
	return Vector2(cos(a) * r, sin(a) * r)


## A corsair looks for a pirate to hunt nearby (not one already fighting you).
func _prey_for(e: Boat) -> Boat:
	var best: Boat = null
	var bd := 40.0
	for o in enemies:
		if o == e or o.kind != "pirate" or not afloat(o) or (combat and combat.e == o):
			continue
		var d := o.xz().distance_to(e.xz())
		if d < bd:
			bd = d
			best = o
	return best


## A ship that can still fight (not sinking, not a prize, still at sea).
func afloat(b: Boat) -> bool:
	return b != null and (b.is_player or (enemies.has(b) and b.state != "sink" and b.state != "taken"))


# ---------------------------------------------------------------- effects

func _lit_mat(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _lit.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_lit[k] = m
	return _lit[k]


func _part(m: Mesh, c: Color, p: Vector3, sc: Vector3, vel: Vector3, life: float, grow: float, grav: float, spin := 0.0) -> void:
	var mi := Models.instance(m, _lit_mat(c), false)
	mi.position = p
	mi.scale = sc
	add_child(mi)
	parts.append({"n": mi, "vel": vel, "life": life, "max": life, "grow": grow, "grav": grav, "spin": spin, "sc": sc})


func puff(p: Vector3, c: Color, n: int, size: float, spread: float, up: float, life: float) -> void:
	for i in n:
		_part(_puff_mesh, c, p, Vector3.ONE * size * rng.randf_range(0.6, 1.2),
			Vector3(rng.randf_range(-spread, spread), rng.randf_range(up * 0.5, up), rng.randf_range(-spread, spread)), life, 1.6, 0)


func debris(p: Vector3, n: int) -> void:
	for i in n:
		_part(_chip_mesh, Color8(0x7a, 0x56, 0x36), p, Vector3(0.5, 0.15, 0.2),
			Vector3(rng.randf_range(-4, 4), rng.randf_range(3, 7), rng.randf_range(-4, 4)), 1.1, 0, 14, rng.randf_range(-8, 8))


func splash(p: Vector3) -> void:
	for i in 6:
		_part(_puff_mesh, Color8(0xee, 0xf3, 0xf2), Vector3(p.x, 0.3, p.z), Vector3.ONE * 0.35,
			Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(4, 7), rng.randf_range(-1.5, 1.5)), 0.8, 0.3, 12)


func ripple(p: Vector3) -> void:
	for i in 3:
		_part(_puff_mesh, Color8(0xee, 0xf3, 0xf2), Vector3(p.x, 0.15, p.z), Vector3.ONE * 0.16,
			Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(1.2, 2.2), rng.randf_range(-0.6, 0.6)), 0.45, 0.4, 8)


## A flat patch of foam on the water that spreads and fades away.
func wake(p: Vector3, vel: Vector3, size: float) -> void:
	var mi := Models.instance(_foam_mesh, Models.flat_mat(Color8(0xf1, 0xf5, 0xf3), 0.55), false)
	mi.position = Vector3(p.x, Rules.wave(p.x, p.z, time) * 0.8 + 0.12, p.z)
	mi.rotation.y = rng.randf() * TAU
	mi.scale = Vector3.ONE * size
	add_child(mi)
	parts.append({"n": mi, "vel": vel, "life": 1.6, "max": 1.6, "grow": 0.9, "grav": 0.0, "spin": 0.0, "sc": mi.scale, "flat": true})


func _update_parts(dt: float) -> void:
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		p.life -= dt
		if p.life <= 0:
			p.n.queue_free()
			parts.remove_at(i)
			continue
		p.vel.y -= p.grav * dt
		p.n.position += p.vel * dt
		if p.get("flat", false):
			p.vel *= 1.0 - dt * 1.5
		if p.grow:
			p.sc *= 1.0 + p.grow * dt
		if p.spin:
			p.n.rotation.x += p.spin * dt
		# low poly puffs shrink away instead of fading (no transparency to sort)
		p.n.scale = p.sc * minf(1.0, p.life / p.max / 0.4)


# ---------------------------------------------------------------- cannon fire

## A volley of n balls from `from` (the battery's side when `ang` is given) at the target,
## leading it, along an arc.
## With `at`, the balls fall around that point instead (the player's aimed shots).
## `mouths`: where the balls leave (each gun of the battery, see gun_mouths); `home`: each ball
## keeps flying at the target ship wherever it goes (the player's aimed shots).
func fire(from: Vector3, target: Boat, n: int, dmg: float, by_player: bool, ang := NAN, at := Vector3.INF, mouths := [], home := false, src: Boat = null) -> void:
	var sx := from.x + (0.0 if is_nan(ang) else sin(ang) * 1.5)
	var sz := from.z + (0.0 if is_nan(ang) else cos(ang) * 1.5)
	var aimed := at.is_finite()
	var tp := at if aimed else target.pos()
	var tv := Vector3.ZERO if aimed else Vector3(sin(target.h), 0, cos(target.h)) * target.v
	var spread := 0.0 if aimed else 1.8
	for i in n:
		var start: Vector3 = Vector3(sx, 1.4, sz) if mouths.is_empty() else mouths[i % mouths.size()]
		var dur := Vector2(tp.x - start.x, tp.z - start.z).length() * BALL_SPM + BALL_T0
		var to := Vector3(tp.x + tv.x * dur * 0.85 + rng.randf_range(-spread, spread), 0, tp.z + tv.z * dur * 0.85 + rng.randf_range(-spread, spread))
		var mi := _ball_node(by_player)
		mi.visible = false
		add_child(mi)
		balls.append({"n": mi, "from": start, "to": to, "t": -i * 0.05, "dur": dur, "dmg": dmg, "target": target, "by_player": by_player, "home": home, "src": src})
		puff(start, Color8(0xd8, 0xdc, 0xd9), 2, 0.45, 1.0, 1.2, 0.9)


## Where the guns of a battery are in the world, a little out from the hull (their muzzles).
func gun_mouths(me: Boat, k: String) -> Array:
	var hk: String = s.ship if me.is_player else me.hk
	var sc: Vector3 = Rules.HULLS[hk].scale
	var out := []
	var bas := Basis(Vector3.UP, me.h)
	var outward := {"bab": Vector3(1, 0, 0), "tri": Vector3(-1, 0, 0), "av": Vector3(0, 0, 1), "ar": Vector3(0, 0, -1)}
	for g in Models.gun_spots(me.st, k):
		var local: Vector3 = g * sc + outward[k] * 0.45
		out.append(me.pos() + bas * local)
	return out


## A cannonball in the player's style: snowballs, fireballs, giant acorns, magic orbs...
func _ball_node(by_player: bool) -> MeshInstance3D:
	var L := Looks.of(str(s.get("skin", "classique")) if by_player else "classique")
	var m: Material = Models.flat_mat(L.ball) if L.ball_glow else _lit_mat(L.ball)
	var mi := Models.instance(_ball_mesh, m)
	mi.scale = Vector3.ONE * float(L.ball_size)
	return mi


## Fires every loaded battery that has the foe in its arc. `ammo` (player only) pays a ball
## per volley. Returns the batteries that bear on the foe.
func shoot_batteries(me: Boat, foe: Boat, dt: float, ammo := Callable()) -> Array:
	for k in me.rl:
		me.rl[k] -= dt
	var mp := me.pos()
	var fp := foe.pos()
	var bearing := []
	if Vector2(fp.x - mp.x, fp.z - mp.z).length() > me.st.range:
		return bearing
	var rel := Rules.rel_bearing(mp.x, mp.z, me.h, fp.x, fp.z)
	for b in Rules.in_arcs(Rules.batteries(me.st), rel):
		bearing.append(b.k)
		if me.rl.get(b.k, 0.0) > 0:
			continue
		if ammo.is_valid() and not ammo.call():
			continue
		fire(mp, foe, b.n, me.st.dmg, me.is_player, me.h + b.c, Vector3.INF, gun_mouths(me, b.k), false, me)
		me.rl[b.k] = me.st.reload
	return bearing


## The player can aim while connected, alive, at sea and fighting.
func can_aim() -> bool:
	return connected and alive and not hud.port_open() and combat and combat.e.state != "sink" and not combat.has("board")


## The purple grapple stick shows with the green one.
## Only once the grapple is bought (Rules.buy_hook).
func can_grapple() -> bool:
	return can_aim() and combat.e.kind != "boss" and bool(P.st.get("hook", false))


func hooking() -> bool:
	return hud.hook_active and hud.hook_mag > Hud.AIM_DEAD and can_grapple()


## Where the ray from (o) along (d) first enters a circle (c, r), or INF.
static func _ray_circle(o: Vector2, d: Vector2, c: Vector2, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var q := oc.length_squared() - r * r
	if q <= 0:
		return 0.0
	var disc := b * b - q
	if b > 0 or disc < 0:
		return INF
	return -b - sqrt(disc)


## The boss while it swims under the water: neither the red line nor the balls find it.
func _under(e: Boat) -> bool:
	return e.kind == "boss" and hunt != null and hunt.hidden()


## The red line: from the ship in the green stick's direction until the first ship or island.
## {dist, point, boat (or null), isle (bool)}; nothing in the way: dist = LINE_LEN.
func aim_ray(dir := Vector2.INF) -> Dictionary:
	var o := P.xz()
	var d := (hud.aim_vec if dir == Vector2.INF else dir).normalized()
	var best := {"dist": LINE_LEN, "boat": null, "isle": false}
	if d == Vector2.ZERO:
		d = Vector2(sin(P.h), cos(P.h))
	for e in enemies:
		if e.state == "sink" or e.state == "taken" or _under(e):
			continue
		var t := _ray_circle(o, d, e.xz(), hit_r(e))
		if t < best.dist:
			best = {"dist": t, "boat": e, "isle": false}
	for isl in isles:
		var t := _ray_circle(o, d, Vector2(isl.x, isl.z), float(isl.r))
		if t < best.dist:
			best = {"dist": t, "boat": null, "isle": true}
	var p := o + d * float(best.dist)
	best.point = Vector3(p.x, 0, p.y)
	return best


## Where the balls will fall: on what the red line meets (or at the guns' range when it
## meets nothing).
func aim_point() -> Vector3:
	var r := aim_ray()
	if r.boat == null and not r.isle:
		var pp := P.pos()
		var d := hud.aim_vec.normalized()
		var rg: float = P.st.range
		return Vector3(pp.x + d.x * rg, 0, pp.z + d.y * rg)
	if r.boat:
		# the balls go for the middle of the ship the line touches
		var bp: Vector3 = r.boat.pos()
		return Vector3(bp.x, 0, bp.z)
	return r.point


func on_island(p: Vector3) -> bool:
	for isl in isles:
		if Vector2(p.x - isl.x, p.z - isl.z).length() < float(isl.r):
			return true
	return false


func aiming() -> bool:
	return hud.aim_active and hud.aim_mag > Hud.AIM_DEAD and can_aim()


## The batteries that bear on the aimed point (the ones that will fire on release).
func aim_batteries() -> Array:
	var pp := P.pos()
	var at := aim_point()
	return Rules.in_arcs(Rules.batteries(P.st), Rules.rel_bearing(pp.x, pp.z, P.h, at.x, at.z))


## The green stick was released: every loaded battery that bears on the aimed point fires
## there. Returns how many volleys left.
func fire_aimed() -> int:
	if not can_aim():
		return 0
	var ray := aim_ray()
	var foe: Boat = ray.boat if ray.boat else combat.e
	var at := aim_point()
	if (ray.boat or ray.isle) and float(ray.dist) > float(P.st.range):
		hud.toast("Trop loin pour les canons (%d m) : approchez-vous." % int(P.st.range))
		return 0
	# any bearing: the loaded battery facing closest to the aim fires
	var pp := P.pos()
	var rel := Rules.rel_bearing(pp.x, pp.z, P.h, at.x, at.z)
	var best := {}
	for b in Rules.batteries(P.st):
		if P.rl.get(b.k, 0.0) > 0:
			continue
		if best.is_empty() or absf(Rules.wrap_a(rel - b.c)) < absf(Rules.wrap_a(rel - best.c)):
			best = b
	if best.is_empty():
		hud.toast("Les canons rechargent…")
		return 0
	if not _pay_ball():
		return 0
	fire(pp, foe, best.n, P.st.dmg, true, P.h + best.c, at, gun_mouths(P, best.k), ray.boat != null)
	P.rl[best.k] = P.st.reload
	var n := 1
	if n > 0 and combat.mode == "pending":
		combat.mode = "fight"
		hud.hide_prompt()
	return n


func _update_aim_mark() -> void:
	var on := aiming()
	aim_mark.visible = on
	if not on:
		return
	var pp := P.pos()
	var ray := aim_ray()
	var end: Vector3 = ray.point
	var len := maxf(0.1, Vector2(end.x - pp.x, end.z - pp.z).length())
	_aim_line.position = Vector3((pp.x + end.x) / 2, 0.6, (pp.z + end.z) / 2)
	_aim_line.rotation = Vector3(0, atan2(end.x - pp.x, end.z - pp.z), 0)
	_aim_line.scale = Vector3(1, 1, len)
	# no ring on the target (Guillaume, 2026-11-27): the line fades when it can't fire there
	var hit: bool = ray.boat != null or ray.isle
	var ready: bool = s.balls > 0 and (not hit or float(ray.dist) <= float(P.st.range))
	_aim_line.material_override = Models.flat_mat(AIM_RED, 0.9 if ready else 0.35)


## How far the grapple will fly: the purple stick's reach, from HOOK_MIN to the grapple's length.
func hook_dist() -> float:
	var k := clampf((hud.hook_mag - Hud.AIM_DEAD) / (1.0 - Hud.AIM_DEAD), 0.0, 1.0)
	return lerpf(HOOK_MIN, float(P.st.grapple), k)


## Where the grapple will land, and the ship it would catch there (or null).
func hook_target() -> Dictionary:
	var d := hud.hook_vec.normalized()
	var pp := P.pos()
	var dist := hook_dist()
	var at := Vector3(pp.x + d.x * dist, 0, pp.z + d.y * dist)
	var best: Boat = null
	var bd := HOOK_CATCH
	for e in enemies:
		if not afloat(e) or e.kind == "boss":
			continue
		var dd := e.xz().distance_to(Vector2(at.x, at.z))
		if dd < bd:
			bd = dd
			best = e
	return {"at": at, "dist": dist, "boat": best}


## The grapple's flight: from the deck, up through the air, down at `to`.
static func hook_arc(from: Vector3, to: Vector3, k: float) -> Vector3:
	var p := from.lerp(to, k)
	var dist := Vector2(to.x - from.x, to.z - from.z).length()
	p.y = lerpf(1.6, 0.7, k) + sin(PI * k) * (1.2 + dist * 0.22)
	return p


## The purple aim: a dashed curve from the ship to a small ring on the water where the grapple
## will land; bright when a ship is under the ring, faded otherwise.
func _update_hook_mark() -> void:
	var on := hooking()
	hook_mark.visible = on
	if not on:
		return
	var pp := P.pos()
	var ht := hook_target()
	var to: Vector3 = ht.at
	_hook_im.clear_surfaces()
	_hook_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var dir := Vector3(to.x - pp.x, 0, to.z - pp.z).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * 0.2
	var n := 18
	for i in n:
		if i % 2:
			continue
		var a := hook_arc(pp, to, float(i) / n)
		var b := hook_arc(pp, to, float(i + 1) / n)
		_quad(a - side, a + side, b + side, b - side)
	var ring_y := 0.65
	var m := 24
	for i in m:
		var a0 := TAU * i / m
		var a1 := TAU * (i + 1) / m
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		var c := Vector3(to.x, ring_y, to.z)
		_quad(c + o0 * HOOK_RING, c + o0 * (HOOK_RING + 0.28), c + o1 * (HOOK_RING + 0.28), c + o1 * HOOK_RING)
	_hook_im.surface_end()
	_hook_line.material_override = Models.flat_mat(HOOK_PURPLE, 0.9 if ht.boat != null else 0.35)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		_hook_im.surface_add_vertex(v)


## The purple stick was released: the grapple flies to the ring. If a ship is under it,
## it catches and the boarding starts.
func throw_grapple() -> bool:
	if not can_grapple():
		return false
	if hook_cd > 0 or not hooks.is_empty():
		hud.toast("Le grappin n'est pas encore prêt.")
		return false
	var ht := hook_target()
	var hit: Boat = ht.boat
	var pp := P.pos()
	var to: Vector3 = hit.pos() * Vector3(1, 0, 1) if hit else ht.at
	var mi := Models.instance(_ball_mesh, _lit_mat(Color8(0x3a, 0x3a, 0x40)))
	add_child(mi)
	var dist := Vector2(to.x - pp.x, to.z - pp.z).length()
	hooks.append({"n": mi, "from": pp, "to": to, "boat": hit, "t": 0.0, "dur": dist / 32.0 + 0.1})
	hook_cd = 2.0
	if not hit:
		var ray := aim_ray(hud.hook_vec)
		if ray.boat and float(ray.dist) > float(P.st.grapple):
			hud.toast("Trop loin pour le grappin (%d m) : approchez-vous." % int(P.st.grapple))
	return hit != null


func _update_hooks(dt: float) -> void:
	hook_cd = maxf(0, hook_cd - dt)
	for i in range(hooks.size() - 1, -1, -1):
		var h: Dictionary = hooks[i]
		h.t += dt
		var k := minf(1.0, h.t / h.dur)
		var from := P.pos()
		var p := hook_arc(from, h.to, k)
		h.n.position = p
		_set_rope(from + Vector3(0, 1.4, 0), p)
		if k >= 1:
			h.n.queue_free()
			hooks.remove_at(i)
			_rope.visible = false
			var b: Boat = h.boat
			if b and alive and enemies.has(b) and b.state != "sink" and b.state != "taken" and b.xz().distance_to(P.xz()) <= float(P.st.grapple) + 4:
				start_boarding(b, true)
			else:
				splash(h.to)
				hud.toast("Le grappin tombe à l'eau.")


func _set_rope(a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	_rope.visible = len > 0.2
	if not _rope.visible:
		return
	_rope.position = (a + b) / 2
	_rope.look_at_from_position(_rope.position, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	_rope.scale = Vector3(1, 1, len)


# ---------------------------------------------------------------- boarding

## Grappled: the two ships are pulled side by side, guns fall silent, and the crews and
## captains fight until one side has nobody left standing.
func start_boarding(e: Boat, by_player: bool) -> void:
	if combat.is_empty() or combat.e != e:
		if combat:
			end_combat()
		start_combat(e, "fight")
	combat.mode = "fight"
	combat.board = {"mine": Rules.fighters(s.crew, int(s.up.capitaine)), "theirs": e.fighters, "by": by_player}
	hud.hide_prompt()
	hud.cancel_sticks()
	auto_flee = false
	throttle = 0
	hud.toast("À l'abordage ! Votre équipage saute sur %s." % e.name if by_player else "%s vous aborde ! Votre équipage se défend." % e.name, "bad" if not by_player else "")
	_send_boarders(P if by_player else e, e if by_player else P, combat.board.mine if by_player else combat.board.theirs)


# ---------------------------------------------------------------- the men who cross

const CROSS_T := 1.5      # seconds to walk the rope
const BOARDERS_MAX := 6


## The swordsmen of the side that threw the grapple walk across its rope, one after the
## other, and fight on the other deck (2026-12-12). Pistols and muskets stay and shoot.
func _send_boarders(from: Boat, to: Boat, fl: Array) -> void:
	_clear_boarders()
	var picks := []
	for i in fl.size():
		if fl[i].k == "sabre" and fl[i].hp > 0:
			picks.append(i)
	if picks.is_empty():
		for i in fl.size():
			if fl[i].k != "capitaine" and fl[i].hp > 0:
				picks.append(i)
		picks = picks.slice(0, 3)
	picks = picks.slice(0, BOARDERS_MAX)
	var skin := str(s.skin) if from.is_player else from.skin
	for j in picks.size():
		var fi: int = picks[j]
		var n := Crew.sailor(fl[fi].k, skin, fi, j * 1.3)
		n.scale = Vector3.ONE * Crew.SIZE
		add_child(n)
		var lz := -1.6 + 3.2 * (j + 0.5) / picks.size()
		boarders.append({"n": n, "fi": fi, "t": -j * 0.35, "from": from, "to": to, "fl": fl, "lz": lz, "ph": j * 1.3, "spark": 0.0})
		n.position = from.pos() + Vector3(0, 1.3, 0)


func _clear_boarders() -> void:
	for bd in boarders:
		bd.n.queue_free()
		var b: Boat = bd.from
		if b and b.node and is_instance_valid(b.node):
			for m: Node3D in b.node.get_meta("men", []):
				m.visible = true
	boarders.clear()


func boarded(b: Boat, fi: int) -> bool:
	for bd in boarders:
		if bd.from == b and bd.fi == fi:
			return true
	return false


## How many boarders stand on the other deck (they have crossed the rope).
func boarders_across() -> int:
	var n := 0
	for bd in boarders:
		if bd.t > CROSS_T:
			n += 1
	return n


func _update_boarders(dt: float) -> void:
	for bd in boarders:
		bd.t += dt
		var n: Node3D = bd.n
		var A: Boat = bd.from
		var D: Boat = bd.to
		var arm: Node3D = n.get_child(1)
		var a0 := A.pos() + Vector3(0, 1.3, 0)
		var d0 := D.pos() + Vector3(0, 1.3, 0)
		var right := Vector3(cos(D.h), 0, -sin(D.h))
		var near_side := signf((A.pos() - D.pos()).dot(right))
		var spot := D.pos() + Basis(Vector3.UP, D.h) * Vector3(near_side * 0.35, 1.22, bd.lz)
		var tt: float = time + bd.ph
		if bd.fl[bd.fi].hp <= 0:
			# fallen where he fought (or into the sea from the rope)
			if bd.t < CROSS_T:
				n.position.y -= dt * 4.0
			n.rotation = Vector3(-PI / 2 * 0.92, n.rotation.y, 0)
			arm.rotation = Vector3(-0.4, 0, 0)
			continue
		if bd.t < 0:
			n.position = a0
			n.rotation = Vector3(0, atan2(d0.x - a0.x, d0.z - a0.z), 0)
			arm.rotation = Vector3(-2.6 + sin(tt * 5.0) * 0.3, 0, 0)
		elif bd.t < CROSS_T:
			# along the rope, arms out for balance, the blade forward
			var k: float = bd.t / CROSS_T
			var p := a0.lerp(d0, k)
			p.y += 0.12 + absf(sin(tt * 9.0)) * 0.08 - sin(PI * k) * 0.25
			p = p.lerp(spot, smoothstep(0.75, 1.0, k))
			n.position = p
			n.rotation = Vector3(0, atan2(d0.x - a0.x, d0.z - a0.z), sin(tt * 4.0) * 0.18)
			arm.rotation = Vector3(-1.7 + sin(tt * 6.0) * 0.25, 0, 0)
		else:
			# on their deck: duel the nearest man still standing
			var target := D.pos()
			var bdist := 99.0
			for m: Node3D in D.node.get_meta("men", []):
				var fi: int = m.get_meta("fi")
				var dl: Array = combat.board.theirs if D == combat.get("e") else combat.board.mine
				if fi < dl.size() and dl[fi].hp <= 0:
					continue
				var dd := m.global_position.distance_to(spot)
				if dd < bdist:
					bdist = dd
					target = m.global_position
			var lunge := Vector3(target.x - spot.x, 0, target.z - spot.z).normalized()
			n.position = spot + lunge * (0.18 + sin(tt * 2.0) * 0.12) + Vector3(0, absf(sin(tt * 4.5)) * 0.1, 0)
			n.rotation = Vector3(0, atan2(lunge.x, lunge.z), 0)
			var sw := sin(tt * 9.0)
			arm.rotation = Vector3(-2.9 + (sw * 0.5 + 0.5) * 2.3, 0, 0)
			# steel on steel: a spark at the end of each stroke
			if sw > 0.92 and bd.spark <= 0:
				bd.spark = 0.4
				var tip := n.position + lunge * 0.55 + Vector3(0, 0.9, 0)
				_part(_puff_mesh, Color8(0xff, 0xe8, 0xa0), tip, Vector3.ONE * 0.12, Vector3(rng.randf_range(-1, 1), 1.5, rng.randf_range(-1, 1)), 0.25, 0.5, 4)
			bd.spark -= dt


# ---------------------------------------------------------------- muskets and grenades

const SHOT_RANGE := 40.0
const BOMB_RANGE := 22.0
## How many shots and bombs the crews have fired (for tests).
var shot_count := {"balle": 0, "grenade": 0}


## At the top of each kick of a pistol or musket, a ball flies to the other deck; at the end
## of each throw, a grenade arcs over and bursts. To be seen (the zoomed camera): the damage
## stays in the guns and the melee.
func _crew_fire(b: Boat, men: Array, foe: Boat, t: float, mode: String) -> void:
	var fierce := 1.0 if mode == "fight" else 1.8
	var d := b.xz().distance_to(foe.xz())
	for n: Node3D in men:
		if not n.visible:
			continue
		var k: String = n.get_meta("kind")
		if k != "pistolet" and k != "fusil" and k != "grenade":
			continue
		var fi: int = n.get_meta("fi")
		var fl: Array = []
		if combat.has("board"):
			fl = combat.board.mine if b.is_player else combat.board.theirs
		if fi < fl.size() and fl[fi].hp <= 0:
			continue
		var tt: float = t + float(n.get_meta("ph"))
		var cyc: int
		if k == "grenade":
			cyc = floori(tt * 0.55 * fierce - 0.7)
		else:
			cyc = floori((tt * 1.6 * fierce - PI / 2) / TAU)
		var last: int = n.get_meta("cyc", cyc)
		n.set_meta("cyc", cyc)
		if cyc == last:
			continue
		var to := foe.pos() + Vector3(rng.randf_range(-0.8, 0.8), 1.4, rng.randf_range(-0.8, 0.8)).rotated(Vector3.UP, foe.h) * Vector3(1, 1, 1)
		if k == "grenade":
			# no bombs onto a deck where the swords are out
			if d > BOMB_RANGE or combat.has("board"):
				continue
			var from := n.global_transform * Vector3(0.2, 1.2, 0.2)
			var mi := Models.instance(_ball_mesh, _lit_mat(Color8(0x1e, 0x20, 0x22)), false)
			mi.scale = Vector3.ONE * 0.8
			add_child(mi)
			shots.append({"n": mi, "from": from, "to": to, "t": 0.0, "dur": 0.55 + d * 0.025, "arc": 1.5 + d * 0.12, "k": "grenade"})
			shot_count.grenade += 1
		else:
			if d > SHOT_RANGE:
				continue
			var from := n.global_transform * Vector3(0.2, 0.75, 0.75 if k == "fusil" else 0.45)
			# a streak of light (a musket ball seen in flight)
			var mi := Models.instance(_ball_mesh, Models.flat_mat(Color8(0xff, 0xe6, 0x9a)), false)
			mi.scale = Vector3(0.5, 0.5, 2.4)
			add_child(mi)
			mi.look_at_from_position(from, to, Vector3.UP)
			shots.append({"n": mi, "from": from, "to": to, "t": 0.0, "dur": 0.08 + d / 70.0, "arc": 0.15, "k": "balle"})
			shot_count.balle += 1
			puff(from, Color8(0xee, 0xee, 0xe8), 2, 0.22, 0.4, 0.8, 0.6)


func _update_shots(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var sh: Dictionary = shots[i]
		sh.t += dt
		var k := minf(1.0, sh.t / sh.dur)
		var p: Vector3 = sh.from.lerp(sh.to, k)
		p.y += sin(PI * k) * sh.arc
		sh.n.position = p
		if sh.k == "grenade":
			sh.n.rotation.x += dt * 9.0
			if rng.randf() < 0.5:
				_part(_puff_mesh, Color8(0xff, 0xa8, 0x3a), p + Vector3(0, 0.15, 0), Vector3.ONE * 0.08, Vector3.ZERO, 0.2, 0, 0)
		if k >= 1:
			sh.n.queue_free()
			shots.remove_at(i)
			if sh.k == "grenade":
				# the burst: a flash of fire, then smoke and splinters
				_part(_puff_mesh, Color8(0xff, 0xc0, 0x50), sh.to, Vector3.ONE * 0.4, Vector3(0, 1, 0), 0.25, 2.0, 0)
				puff(sh.to, Color8(0xff, 0x8a, 0x3a), 4, 0.4, 2.0, 2.0, 0.5)
				puff(sh.to, Color8(0x5c, 0x5f, 0x5d), 4, 0.5, 1.2, 1.6, 1.1)
				debris(sh.to, 3)
			else:
				_part(_puff_mesh, Color8(0xd8, 0xc8, 0xa8), sh.to, Vector3.ONE * 0.12, Vector3(0, 1.2, 0), 0.35, 0.8, 0)


func _update_boarding(e: Boat, dt: float) -> void:
	var bd: Dictionary = combat.board
	# pull the foe alongside, parallel to us
	var side := Vector3(cos(P.h), 0, -sin(P.h))
	var off := e.pos() - P.pos()
	if off.dot(side) < 0:
		side = -side
	var want := P.pos() + side * (HIT_R * 1.6)
	e.node.position.x = lerpf(e.node.position.x, want.x, 1 - exp(-3 * dt))
	e.node.position.z = lerpf(e.node.position.z, want.z, 1 - exp(-3 * dt))
	e.h += clampf(Rules.wrap_a(P.h - e.h), -dt, dt)
	e.v = 0
	_set_rope(P.pos() + Vector3(0, 1.4, 0), e.pos() + Vector3(0, 1.4, 0))
	_update_boarders(dt)
	Rules.melee(bd.mine, bd.theirs, dt)
	_clash_t -= dt
	if _clash_t <= 0:
		_clash_t = 0.5
		# over the deck where the swords cross (the rope stays clear to be seen)
		var mid := e.pos() if bd.by else P.pos()
		# our side's blows in our style's colours (powder snow, embers, leaves, sparks...)
		var col: Color = Looks.of(str(s.skin)).trail if rng.randf() < 0.6 else Color8(0xe8, 0xe2, 0xd0)
		puff(Vector3(mid.x + rng.randf_range(-1.2, 1.2), 2.0, mid.z + rng.randf_range(-1.2, 1.2)), col, 2, 0.22, 0.6, 1.0, 0.5)
	if Rules.alive_count(bd.theirs) == 0:
		boarding_won(e)
	elif Rules.alive_count(bd.mine) == 0:
		boarding_lost(e)


## Cutting the ropes ends the boarding (the guns can speak again).
func cut_ropes() -> void:
	if combat.has("board"):
		var bd: Dictionary = combat.board
		s.crew = Rules.survivors(bd.mine)
		combat.erase("board")
		_clear_boarders()
		_rope.visible = false
		hook_cd = 4.0
		rebuild_player()
		hud.toast("On coupe les cordes !")


## Everybody over there is down: the ship is yours. Its treasure counts twice; keep the ship
## or send it down.
func boarding_won(e: Boat) -> void:
	var bd: Dictionary = combat.board
	s.crew = Rules.survivors(bd.mine)
	combat = {}
	_clear_boarders()
	_hide_arcs()
	_rope.visible = false
	e.state = "taken"
	e.v = 0
	s.stats.boarded += 1
	var gold := e.coins * 2
	s.coins += gold
	var map := rng.randf() < minf(1.0, Rules.npc_map_chance(e.kind, e.lvl) * 2)
	if map:
		s.maps += 1
	rebuild_player()
	save()
	var hk := e.hk
	var mine: String = Rules.HULLS[s.ship].name
	var theirs: String = Rules.HULLS[hk].name
	hud.show_prompt("%s est à vous !" % e.name, "Trésor ×2 : +%s pièces%s. Prendre ce bateau (%s) ? Vous laisserez le vôtre (%s)." % [
		Rules.fmt(gold), " et une carte au trésor" if map else "", theirs, mine], [
		["Prendre le bateau", keep_prize.bind(e), true],
		["Le couler", sink_prize.bind(e), false]])
	hud.toast("Abordage réussi ! +%s pièces" % Rules.fmt(gold), "gold")


func keep_prize(e: Boat) -> void:
	if e.state != "taken":
		return
	var hp := e.hp
	var ratio := clampf(e.hp / e.max_hp, 0.3, 1.0)
	Rules.take_hull(s, e.hk, e.up)
	P.node.position = e.node.position
	P.h = e.h
	P.node.rotation.y = e.h
	rebuild_player()
	P.hp = maxf(hp, P.max_hp * ratio)
	e.node.queue_free()
	enemies.erase(e)
	spawn_timers.append(15.0)
	hud.hide_prompt()
	save()
	hud.toast("Vous naviguez sur %s, votre nouveau %s." % [e.name, Rules.HULLS[e.hk].name], "gold")


func sink_prize(e: Boat) -> void:
	if e.state != "taken":
		return
	e.state = "sink"
	e.sink_t = 0
	debris(Vector3(e.pos().x, 1, e.pos().z), 14)
	spawn_timers.append(15.0)
	hud.hide_prompt()


## Our whole crew and captain fell: the ship is lost.
func boarding_lost(e: Boat) -> void:
	s.crew = Rules.survivors(combat.board.mine)
	combat.erase("board")
	_clear_boarders()
	_rope.visible = false
	rebuild_player()
	hud.toast("%s a vaincu tout votre équipage." % e.name, "bad")
	player_defeated()


## Leaving the game (app in the background, window left) disconnects the player: from then
## on the ship defends itself. Coming back hands the guns back.
func set_connected(on: bool) -> void:
	if on == connected:
		return
	connected = on
	if not on:
		hud.cancel_sticks()
		away_fight = not combat.is_empty()
		if combat and combat.mode == "pending":
			combat.mode = "fight"
			hud.hide_prompt()
	elif hud:
		if combat or away_fight:
			hud.toast("De retour ! Votre bateau s'est défendu seul pendant votre absence.")
		away_fight = false


func ai_maneuver(me: Boat, foe: Boat, dt: float, agg: float) -> float:
	me.ai_t -= dt
	if me.ai_t <= 0:
		me.ai_t = 0.25
		var r := Rules.ai_choose(me.view(), me.st, foe.view(), foe.st, agg, isles)
		me.ai_h = r[0]
		me.ai_s = r[1]
	me.h += clampf(Rules.wrap_a(me.ai_h - me.h), -me.st.turn * dt, me.st.turn * dt)
	return me.ai_s


func _update_balls(dt: float) -> void:
	for i in range(balls.size() - 1, -1, -1):
		var b: Dictionary = balls[i]
		b.t += dt
		if b.t < 0:
			continue
		b.n.visible = true
		if b.get("home", false):
			var ht: Boat = b.target
			if ht.state != "sink" and enemies.has(ht):
				b.to = Vector3(ht.pos().x, 0, ht.pos().z)
		var k := minf(1.0, b.t / b.dur)
		var p: Vector3 = b.from.lerp(b.to, k)
		p.y = lerpf(b.from.y, 1.2, k) + sin(PI * k) * BALL_ARC
		b.n.position = p
		if k >= 1:
			b.n.queue_free()
			balls.remove_at(i)
			var t: Boat = b.target
			var tp := t.pos()
			var up := alive if t.is_player else (t.state != "sink" and enemies.has(t))
			if up and not _under(t) and Vector2(tp.x - b.to.x, tp.z - b.to.z).length() < hit_r(t) + 0.4:
				hurt(t, b.dmg, b.by_player, b.get("src"))
				debris(Vector3(tp.x, 1.2, tp.z), 5)
				puff(Vector3(tp.x, 1.5, tp.z), Color8(0x5c, 0x5f, 0x5d), 3, 0.5, 1, 1.5, 1)
			else:
				if on_island(b.to):
					puff(Vector3(b.to.x, 1.2, b.to.z), Color8(0xc9, 0xbf, 0xa4), 4, 0.6, 1.2, 1.4, 1.0)
				else:
					splash(b.to)


# ---------------------------------------------------------------- combat

func hurt(t: Boat, d: float, by_player: bool, src: Boat = null) -> void:
	if t.is_player:
		if not alive:
			return
		P.hp -= d
		hud.flash()
		if P.hp <= 0:
			player_defeated()
	else:
		if t.state == "sink" or t.state == "taken":
			return
		t.hp -= d
		if t.offline and by_player and t.state == "wander":
			t.state = "defend"
		# shot by another ship (a corsair): it turns and fights back
		if src and not src.is_player and src != t and t.foe == null and t.kind != "marchand":
			t.foe = src
		if t.hp <= 0:
			enemy_defeated(t, by_player)


func start_combat(e: Boat, mode: String) -> void:
	combat = {"e": e, "mode": mode, "t": 6.0, "no_ammo": false}
	if e.arcs == null:
		e.arcs = Models.arcs(e.st)
		e.node.add_child(e.arcs)
	e.arcs.visible = true
	P.arcs.visible = false   # the player's guns fire any way now: no arcs to show
	auto_flee = false
	last_input = time
	e.state = "defend" if e.offline or e.kind == "marchand" else "attack"
	e.foe = null
	if mode == "pending":
		var n: int = e.st.side
		var title := "%s vous attaque !" % e.name
		if e.kind == "corsaire":
			title = "%s, corsaire du roi, vous prend en chasse !" % e.name
		hud.show_prompt(title, "%s, %d canon%s par côté. Visez avec le joystick vert pour tirer." % [
			Rules.HULLS[e.hk].name, n, "s" if n > 1 else ""])
	else:
		hud.hide_prompt()
	if e.kind == "boss":
		hud.toast("%s garde le trésor ! Bougez et sortez des cercles rouges." % e.name, "bad")
	elif mode == "fight":
		hud.toast("À l'attaque de %s ! Le marchand fuit avec sa cargaison." % e.name if e.kind == "marchand" else "À l'attaque de %s !" % e.name)


func _hide_arcs() -> void:
	P.arcs.visible = false
	if combat and combat.e.arcs:
		combat.e.arcs.visible = false


func end_combat(msg := "", kind := "") -> void:
	_hide_arcs()
	if combat:
		var e: Boat = combat.e
		if e.state != "sink":
			e.state = "wander"
			e.aggro_cd = 5.0 if e.kind == "boss" else 35.0
			e.tgt = Vector2.INF
	combat = {}
	hud.hide_prompt()
	if msg != "":
		hud.toast(msg, kind)


func on_fight() -> void:
	if combat:
		combat.mode = "fight"
		auto_flee = false
		last_input = time
		hud.hide_prompt()
		hud.toast("Riposte ! Visez avec le joystick vert.")


func on_flee() -> void:
	if combat:
		combat.mode = "flee"
		auto_flee = true
		hud.hide_prompt()
		hud.toast("On fuit ! Le joystick vert vise encore.")


func enemy_defeated(e: Boat, by_player := true) -> void:
	e.state = "sink"
	e.sink_t = 0
	if combat and combat.e == e:
		_hide_arcs()
		combat = {}
		hud.hide_prompt()
	if e.kind == "boss":
		hunt.beaten()
		return
	spawn_timers.append(15.0)
	debris(Vector3(e.pos().x, 1, e.pos().z), 14)
	if not by_player:
		# sunk by a corsair (or a pirate): its gold goes down with it
		if e.xz().distance_to(P.xz()) < 90:
			hud.toast("%s coule sous les boulets d'un autre navire." % e.name)
		return
	s.stats.sunk += 1
	s.coins += e.coins
	# the wreck may hold a treasure map, more often on big ships
	var map := rng.randf() < Rules.npc_map_chance(e.kind, e.lvl)
	if map:
		s.maps += 1
	save()
	hud.toast("%s coule. +%s pièces%s" % [e.name, Rules.fmt(e.coins), " et une carte au trésor !" if map else ""], "gold")


func player_defeated() -> void:
	alive = false
	var lost := Rules.defeat_loss(s)
	if combat:
		combat.e.coins += lost
	end_combat()
	hud.toast("Votre bateau a coulé. %s pièces perdues. Le coffre du port est intact." % Rules.fmt(lost), "bad")
	debris(Vector3(P.pos().x, 1, P.pos().z), 14)
	respawn_t = 2.6


func _respawn() -> void:
	P.node.position = Rules.DOCK
	P.h = 0
	P.v = 0
	throttle = 0
	P.hp = P.max_hp
	alive = true
	P.node.get_meta("body").rotation = Vector3.ZERO
	save()


# ---------------------------------------------------------------- treasure

func use_map() -> void:
	if treasure:
		hud.toast("Une carte est déjà en cours : suivez la flèche dorée.")
		return
	if s.maps <= 0:
		hud.toast("Plus de cartes au trésor.")
		return
	s.maps -= 1
	save()
	# never on the hidden island: it goes back to the mist
	var where := isles.slice(1).filter(func(i): return not i.has("hunt"))
	var isl: Dictionary = where[rng.randi() % where.size()]
	var a := rng.randf() * TAU
	var p := Vector3(isl.x + cos(a) * (isl.r + 3.5), 0, isl.z + sin(a) * (isl.r + 3.5))
	var g := Models.treasure()
	g.position = p
	add_child(g)
	treasure = {"pos": p, "node": g, "gold": rng.randi_range(300, 800)}
	hud.toast("La carte indique une île. Suivez la flèche dorée.")


func _collect_treasure() -> void:
	s.coins += treasure.gold
	s.stats.treasures += 1
	var big := Rules.finds_big_map(s)
	if big:
		s.bigmaps += 1
	save()
	hud.toast("Trésor trouvé ! +%s pièces%s" % [Rules.fmt(treasure.gold), " et une grande carte !" if big else ""], "gold")
	puff(treasure.pos + Vector3(0, 1, 0), Color8(0xe0, 0xb4, 0x5a), 10, 0.4, 2.5, 4, 1.4)
	treasure.node.queue_free()
	treasure = {}


## A big map: a hidden island, its boss, its big treasure (hunt.gd).
func use_big_map() -> void:
	if s.hunt:
		hud.toast("Une grande carte est déjà en cours : suivez la flèche violette.")
		return
	if s.bigmaps <= 0:
		return
	if hunt:
		hunt.remove()   # the last island, not yet gone
	s.bigmaps -= 1
	var p := Rules.hunt_spot(isles, P.xz(), rng)
	s.hunt = {"x": p.x, "z": p.y, "won": false}
	save()
	_start_hunt()
	hud.toast("La grande carte montre une île cachée. Suivez la flèche violette, canons prêts !")


func _start_hunt() -> void:
	hunt = Hunt.new()
	hunt.setup(self)
	add_child(hunt)


# ---------------------------------------------------------------- port

func in_base() -> bool:
	return P.xz().length() < Rules.BASE_ZONE


func open_port() -> void:
	P.v = 0
	throttle = 0
	hud.open_port()
	# feats done at sea unlock new ship styles when you come home
	var fresh := Rules.unlock_skins(s)
	if fresh.size():
		save()
		hud.refresh_port()
		var names := []
		for sk in fresh:
			names.append(sk.name)
		hud.toast("Nouveau style débloqué : %s ! Voyez le Chantier." % ", ".join(names), "gold")


## After buying something at the port: rebuild what shows it, and save.
func after_purchase(what: String) -> void:
	match what:
		"hull":
			P.hp = pstats().max_hp
			P.max_hp = P.hp
			rebuild_player()
		"coque":
			rebuild_player()
			P.hp = P.max_hp
		"base":
			rebuild_port()
		"ship":
			rebuild_player()
	save()


func reset_game() -> void:
	if hunt:
		hunt.remove()
	s = Rules.fresh()
	P.hp = pstats().max_hp
	rebuild_player()
	P.hp = P.max_hp
	rebuild_port()
	if treasure:
		treasure.node.queue_free()
		treasure = {}
	save()
	hud.toast("Nouvelle partie")


func save() -> void:
	Rules.save_game(s, save_path)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if s:
			save()
		if what != NOTIFICATION_WM_CLOSE_REQUEST and hud:
			set_connected(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if hud:
			set_connected(true)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud and hud.port_open():
			hud.close_port()
		else:
			save()
			get_tree().quit()


# ---------------------------------------------------------------- movement

func steer_to(b: Boat, tx: float, tz: float, dt: float, max_speed: float, turn: float) -> float:
	var p := b.pos()
	var diff := Rules.wrap_a(atan2(tx - p.x, tz - p.z) - b.h)
	b.h += clampf(diff, -turn * dt, turn * dt)
	return max_speed * 0.45 if absf(diff) > 1.3 else max_speed


func move_boat(b: Boat, target: float, dt: float) -> void:
	b.v += clampf(target - b.v, -4 * dt, 3 * dt)
	var p := b.node.position
	p.x += sin(b.h) * b.v * dt
	p.z += cos(b.h) * b.v * dt
	for i in isles:
		var d := Vector2(p.x - i.x, p.z - i.z)
		var mn: float = i.r + 2.4
		if d.length() < mn:
			d = d.normalized() * mn
			p.x = i.x + d.x
			p.z = i.z + d.y
			b.v *= 0.9
	var dc := Vector2(p.x, p.z).length()
	if dc > Rules.WORLD_R:
		p.x *= Rules.WORLD_R / dc
		p.z *= Rules.WORLD_R / dc
	b.node.position = p


func anim_boat(b: Boat, t: float, dt: float) -> void:
	var p := b.node.position
	p.y = Rules.wave(p.x, p.z, t) * 0.8 - 0.05
	b.node.position = p
	b.node.rotation.y = b.h
	var body: Node3D = b.node.get_meta("body")
	if b.state != "sink" and (not b.is_player or alive):
		body.rotation.z = sin(t * 1.3 + p.x * 0.1) * 0.05
		body.rotation.x = cos(t * 1.1 + p.z * 0.1) * 0.03
	var near := b.is_player or Vector2(p.x - P.pos().x, p.z - P.pos().z).length() < 80
	if not near:
		return
	# the wake: foam at the bow and astern, more the faster she goes
	var sp := absf(b.v)
	if sp > 0.6 and b.state != "sink":
		b.wake_t -= dt * (0.6 + sp * 0.25)
		if b.wake_t <= 0:
			b.wake_t = 0.12
			var sc: Vector3 = Rules.HULLS[b.hk if not b.is_player else s.ship].scale
			var fw := Vector3(sin(b.h), 0, cos(b.h))
			var rt := Vector3(cos(b.h), 0, -sin(b.h))
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			wake(p + fw * 3.2 * sc.z + rt * side * 0.5 * sc.x, rt * side * 1.2, 0.5 + sp * 0.03)
			wake(p - fw * 3.0 * sc.z + rt * rng.randf_range(-0.7, 0.7) * sc.x, -fw * 0.6, 0.65 + sp * 0.04)
	# sails fill more the faster the ship goes
	Models.billow(b.node, 0.18 + minf(0.5, sp * 0.05), t)
	_anim_crew(b, t)


## The men on deck: at work while sailing, at the rail facing the foe in a fight, in the
## melee at a boarding (where the fallen lie on deck).
func _anim_crew(b: Boat, t: float) -> void:
	var men: Array = b.node.get_meta("men", [])
	if men.is_empty():
		return
	var mode := "sail"
	var look := 0.0
	var fighters := []
	var foe: Boat = null
	if combat and combat.e.state != "sink":
		if b.is_player:
			foe = combat.e
		elif combat.e == b:
			foe = P
	if foe and alive:
		var fp := foe.pos()
		look = Rules.rel_bearing(b.pos().x, b.pos().z, b.h, fp.x, fp.z)
		mode = "fight" if combat.mode != "pending" else "sail"
		if combat.has("board"):
			mode = "board"
			fighters = combat.board.mine if b.is_player else combat.board.theirs
	elif b.state == "taken":
		fighters = b.fighters
	Crew.animate(men, t, mode, look, fighters)
	if not boarders.is_empty():
		for n: Node3D in men:
			n.visible = not boarded(b, int(n.get_meta("fi")))
	if foe and alive and mode != "sail":
		_crew_fire(b, men, foe, t, mode)


# ---------------------------------------------------------------- the loop

func _process(delta: float) -> void:
	if driven:
		return
	kb.l = Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	kb.r = Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	kb.f = Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	kb.b = Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	if hud.port_open():
		kb = {"l": false, "r": false, "f": false, "b": false}
	step(minf(delta, 0.05))


func step(dt: float) -> void:
	time += dt
	var st := pstats()
	P.st = st
	var pp := P.pos()
	var paused := hud.port_open()
	var near_base := in_base()

	# the player
	var joy_mag: float = hud.joy_mag
	var using_joy := hud.joy_active and joy_mag > 0.12 and not paused
	var using_kb: bool = kb.l or kb.r or kb.f or kb.b
	if using_joy or using_kb:
		last_input = time
		auto_flee = false
	var foe: Boat = combat.e if combat and combat.e.state != "sink" else null
	var boarding: bool = combat.has("board")
	if alive:
		if boarding:
			throttle = 0
		elif using_kb:
			if kb.l:
				P.h += st.turn * dt
			if kb.r:
				P.h -= st.turn * dt
			if kb.f:
				throttle = minf(1, throttle + 0.7 * dt)
			if kb.b:
				throttle = maxf(0, throttle - 0.7 * dt)
		elif using_joy:
			# screen: up = north (-z), right = +x; the stick's reach sets the speed
			var want := atan2(hud.joy_vec.x, hud.joy_vec.y)
			P.h += clampf(Rules.wrap_a(want - P.h), -st.turn * dt, st.turn * dt)
			throttle = clampf((joy_mag - 0.12) / 0.88, 0, 1)
		elif foe and auto_flee:
			var ep := foe.pos()
			var want := atan2(pp.x - ep.x, pp.z - ep.z)
			P.h += clampf(Rules.wrap_a(want - P.h), -st.turn * dt, st.turn * dt)
			throttle = 1
		elif foe and not connected:
			# away from the game: the ship manoeuvres by itself (never while connected)
			throttle = ai_maneuver(P, foe, dt, 1) / st.speed
		move_boat(P, 0.0 if paused else st.speed * throttle, dt)
		if near_base and not combat:
			P.hp = minf(st.max_hp, P.hp + 12 * dt)
		anim_boat(P, time, dt)
	else:
		P.node.position.y -= dt
		P.node.get_meta("body").rotation.z += dt * 0.5
		respawn_t -= dt
		if respawn_t <= 0:
			_respawn()
	pp = P.pos()

	# the player's guns: each battery fires when the foe is in its arc
	if combat and alive and foe and boarding:
		_update_boarding(foe, dt)
	elif combat and alive and foe:
		var e := foe
		var ep := e.pos()
		var d := Vector2(ep.x - pp.x, ep.z - pp.z).length()
		if combat.mode == "pending":
			combat.t -= dt
			if combat.t <= 0:
				combat.mode = "fight"
				hud.hide_prompt()
				hud.toast("À vous de tirer : visez avec le joystick vert.")
		if not connected and combat.mode != "pending":
			# away from the game: the ship fires by itself
			var bearing := shoot_batteries(P, e, dt, _pay_ball)
			Models.set_arcs(P.arcs, bearing, Color8(0xf3, 0xf6, 0xf3))
		else:
			# connected: the guns only reload; the player fires them with the green stick
			for k in P.rl:
				P.rl[k] -= dt
			var bearing := []
			if aiming():
				for b in aim_batteries():
					bearing.append(b.k)
				Models.set_arcs(P.arcs, bearing, Color8(0x5f, 0xd0, 0x6a))
			else:
				for b in Rules.in_arcs(Rules.batteries(st), Rules.rel_bearing(pp.x, pp.z, P.h, ep.x, ep.z)):
					if d <= st.range:
						bearing.append(b.k)
				Models.set_arcs(P.arcs, bearing, Color8(0xf3, 0xf6, 0xf3))
		if combat and combat.mode == "flee" and d > 48:
			end_combat("Vous avez semé %s." % e.name)
		elif combat and not e.offline and near_base and s.base.defense > 0:
			end_combat("%s renonce : vos tours le tiennent à distance." % e.name)
		elif combat and (e.offline or e.kind == "marchand" or e.kind == "boss") and d > 60:
			end_combat("%s est loin, le combat s'arrête." % e.name)

	if hunt:
		hunt.update(dt)

	# enemies
	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		var ep := e.pos()
		if e.state == "taken":
			# a prize waiting for your choice: it lies still
			move_boat(e, 0, dt)
			anim_boat(e, time, dt)
			continue
		if e.state == "sink":
			e.sink_t += dt
			e.node.position.y -= dt * (3.6 if e.kind == "boss" else 1.1)
			e.node.get_meta("body").rotation.z += dt * 0.35
			if e.sink_t > 3.2:
				e.node.queue_free()
				enemies.remove_at(i)
			continue
		if e.kind == "boss":
			continue   # hunt.gd moves it
		var d := Vector2(ep.x - pp.x, ep.z - pp.z).length()
		var target := 0.0
		e.aggro_cd -= dt
		var fighting: bool = combat and combat.e == e and alive
		if fighting and combat.has("board"):
			target = 0.0
		elif fighting and e.kind == "marchand":
			# a merchant runs for it, its stern gun barking
			var away := e.xz() + (e.xz() - P.xz()).normalized() * 30.0
			target = steer_to(e, away.x, away.y, dt, e.st.speed, e.st.turn)
			if combat.mode != "pending":
				var bearing := shoot_batteries(e, P, dt)
				Models.set_arcs(e.arcs, bearing, Models.RUST)
		elif fighting:
			target = ai_maneuver(e, P, dt, 0.6 if e.offline else 1.0)
			if combat.mode != "pending" or not e.offline:
				var bearing := shoot_batteries(e, P, dt)
				Models.set_arcs(e.arcs, bearing, Models.RUST)
			# an attacker close enough throws its grapple (never one that only defends)
			if not e.offline and bool(e.st.get("hook", false)) and combat.mode != "pending" and hooks.is_empty() and d < float(e.st.grapple) and rng.randf() < dt * 0.3:
				start_boarding(e, false)
		elif afloat(e.foe) and e.foe != P and e.xz().distance_to(e.foe.xz()) < 70:
			# a fight between two other ships (a corsair and a pirate)
			e.state = "wander"
			target = ai_maneuver(e, e.foe, dt, 1.0)
			shoot_batteries(e, e.foe, dt)
		else:
			e.state = "wander"
			e.foe = null
			if e.tgt == Vector2.INF or e.tgt.distance_to(e.xz()) < 4 or e.xz().length() < 45:
				e.tgt = _wander_target(e)
			# a corsair that spots you (away from your port) comes after you
			if e.kind == "corsaire" and e.aggro_cd <= 0 and alive and not combat and d < 45 and P.xz().length() > 45:
				e.tgt = P.xz()
			target = steer_to(e, e.tgt.x, e.tgt.y, dt, e.st.speed * (0.35 if e.offline else 0.55), e.st.turn * 0.7)
			var hunts := e.kind == "corsaire" or (e.kind == "pirate" and not e.offline)
			if e.kind == "corsaire" and e.aggro_cd <= 0:
				var prey := _prey_for(e)
				if prey:
					e.foe = prey
					prey.foe = e
			if hunts and e.foe == null and not combat and alive and not paused and d < (30 if e.kind == "corsaire" else 26) and e.aggro_cd <= 0 and P.xz().length() > 45 and rng.randf() < dt * (0.4 if e.kind == "corsaire" else 0.25):
				start_combat(e, "pending")
		move_boat(e, target, dt)
		# ships don't sail through each other
		var dx := e.xz() - P.xz()
		var mind: float = 2.4 * (Rules.HULLS[e.hk].scale.z + Rules.HULLS[s.ship].scale.z)
		if dx.length() < mind and alive:
			dx = (dx if dx.length() > 0.001 else Vector2(1, 0)).normalized() * mind
			e.node.position.x = pp.x + dx.x
			e.node.position.z = pp.z + dx.y
		anim_boat(e, time, dt)

	for i in range(spawn_timers.size() - 1, -1, -1):
		spawn_timers[i] -= dt
		if spawn_timers[i] <= 0:
			spawn_timers.remove_at(i)
			spawn_enemy(true)

	# the port's towers
	if s.base.defense > 0:
		tower_t -= dt
		if tower_t <= 0:
			for e in enemies:
				if e.state != "sink" and e.state != "taken" and e.xz().length() < 40:
					fire(Vector3(0, 8, -6), e, s.base.defense, 6, true)
					tower_t = 2.2
					break

	if treasure:
		treasure.node.rotation.y += dt * 0.6
		if alive and Vector2(treasure.pos.x - pp.x, treasure.pos.z - pp.z).length() < 5.5:
			_collect_treasure()

	_update_balls(dt)
	_update_shots(dt)
	if not boarders.is_empty() and not combat.has("board"):
		_clear_boarders()
	_update_parts(dt)
	_update_gulls(time)
	_update_isles()
	_update_aim_mark()
	_update_hook_mark()
	_update_hooks(dt)
	hud.set_actions(_actions(paused, near_base))

	# camera, sea: in a fight the camera comes in on both ships, closest at a boarding, so the
	# shots, the grenades and the sword strokes can be seen (2026-12-12)
	var focus := Vector3(pp.x, 0, pp.z)
	var zoom := 1.0
	foe = combat.e if combat and combat.e.state != "sink" else null
	if foe and alive and not paused:
		var fp := foe.pos()
		var fd := Vector2(fp.x - pp.x, fp.z - pp.z).length()
		if combat.has("board") or (fd < 70.0 and combat.mode != "pending"):
			# both ships on screen, as close as that allows
			focus = (focus + Vector3(fp.x, 0, fp.z)) / 2
			zoom = fit_zoom(absf(fp.x - pp.x), absf(fp.z - pp.z), ZOOM_BOARD if combat.has("board") else ZOOM_FIGHT)
	cam_zoom = lerpf(cam_zoom, zoom, 1 - exp(-2.0 * dt))
	var cam_t := focus + cam_off * cam_zoom
	camera.position = camera.position.lerp(cam_t, 1 - exp(-4 * dt))
	_aim_camera()
	var stp := 360.0 / 54.0
	sea.position = Vector3(roundf(camera.position.x / stp) * stp, 0, roundf((camera.position.z - cam_off.z * cam_zoom) / stp) * stp)
	(sea.material_override as ShaderMaterial).set_shader_parameter("t", time)
	hud.update(dt)
	save_t += dt
	if save_t > SAVE_EVERY:
		save_t = 0
		save()


const ZOOM_FIGHT := 0.4
const ZOOM_BOARD := 0.3


## The least zoom (1 = sailing height) that keeps two ships dx apart across the screen and dz
## apart up it in view, with a margin; never closer than `least`.
func fit_zoom(dx: float, dz: float, least: float) -> float:
	var sz := get_viewport().get_visible_rect().size
	var aspect := sz.x / maxf(1.0, sz.y)
	var dist := cam_off.length()
	var half_v := tan(deg_to_rad(CAM_FOV / 2))
	var tilt := sin(atan2(cam_off.y, cam_off.z))
	var zx := (dx / 2 + 3.5) / (dist * half_v * aspect)
	var zz := (dz / 2 + 6.0) / (dist * half_v / tilt)
	return clampf(maxf(maxf(zx, zz), least), least, 1.0)

func _aim_camera() -> void:
	camera.look_at(camera.position - cam_off * cam_zoom, Vector3.UP)


func _pay_ball() -> bool:
	if s.balls > 0:
		s.balls -= 1
		return true
	if not combat.no_ammo:
		combat.no_ammo = true
		hud.toast("Plus de boulets ! Achetez-en au port.", "bad")
	return false


## The context buttons at the bottom of the screen.
func _actions(paused: bool, near_base: bool) -> Array:
	var acts := []
	if paused or not alive:
		return acts
	if not combat:
		var best: Boat = null
		var bd := 28.0
		for e in enemies:
			if e.state == "sink" or e.state == "taken" or e.kind == "boss":
				continue
			var dd := e.xz().distance_to(P.xz())
			if dd < bd:
				bd = dd
				best = e
		if best:
			acts.append({"label": "Attaquer %s" % best.name, "primary": true, "fn": start_combat.bind(best, "fight")})
		if near_base:
			acts.append({"label": "Entrer au port", "primary": best == null, "fn": open_port})
		acts.append({"label": "Carte au trésor (%d)" % s.maps, "disabled": s.maps <= 0 or not treasure.is_empty(), "fn": use_map})
		if s.bigmaps > 0 and not s.hunt:
			acts.append({"label": "Grande carte (%d)" % s.bigmaps, "fn": use_big_map})
	elif combat.has("board"):
		acts.append({"label": "Couper les cordes", "fn": cut_ropes})
	elif combat.mode == "fight":
		acts.append({"label": "Fuir", "fn": func(): combat.mode = "flee"; auto_flee = true; hud.toast("On fuit !")})
	elif combat.mode == "flee":
		acts.append({"label": "Faire face", "primary": true, "fn": func(): combat.mode = "fight"; auto_flee = false; last_input = time})
	return acts


# ---------------------------------------------------------------- updates

## The running build (stamped by CI) and, after a quiet check of update.json, a newer one.
var new_build := 0


func build_id() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if v != "" else "de développement"


func check_update() -> void:
	var url: String = ProjectSettings.get_setting("mer_des_brumes/update_url", "")
	if url == "":
		return
	var http := HTTPRequest.new()
	http.timeout = 5
	add_child(http)
	if http.request(url + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		http.queue_free()
		return
	var r: Array = await http.request_completed
	http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	var have := int(ProjectSettings.get_setting("mer_des_brumes/build", 0))
	var running := build_id()
	if d is Dictionary and int(d.get("build", 0)) > have and not running.begins_with("b%d" % int(d.get("build", 0))):
		new_build = int(d.build)
		if hud:
			hud.refresh_port()


## Restarts the game so the launch check loads the newest build.
func refresh_game() -> void:
	save()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		OS.set_restart_on_exit(true)
		get_tree().quit()
