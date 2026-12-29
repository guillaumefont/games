class_name RobotView
extends Node3D
## One robot in 3D, put together from models/parts.glb. In the workshop it stands still; in a fight
## follow() moves it from the state of the simulation.

const LIB := preload("res://models/parts.glb")
const HIP := Vector3(0.8, -0.3, 0.0)
const KNEE := Vector3(0.9, -1.08, 0.1)

## How far a weapon jumps back when it fires, and how fast it returns.
const KICK := {"fusil": [0.14, 7.0], "pistolet": [0.12, 6.0], "taser": [0.05, 5.0], "scie": [0.0, 5.0], "pilon": [0.0, 2.6],
	"flammes": [0.0, 5.0], "minigun": [0.06, 14.0], "mitraillette": [0.07, 12.0], "roquettes": [0.2, 4.0], "canon": [0.45, 2.6],
	"rail": [0.4, 1.8], "mega": [0.1, 2.0]}

static var _meshes := {}
static var _glow: StandardMaterial3D
static var _metal: StandardMaterial3D
static var _plain: StandardMaterial3D

var build := {}
var parts := []          # same order as the build: body, head, arms, bottoms. {"nodes": [Node3D], "paint": material, "gone": bool}
var _ring: MeshInstance3D
var weapons := []        # same order as Sim.Robot.weapons: {"node", "type", "blade", "fx"}
var bottom: Node3D
var torso: Node3D
var _legs := []
var _arms := [null, null]       # the forearms, they shoot forward to punch
var _phase := 0.0
var _height := 1.0
var _hit := 0.0
var skin: StandardMaterial3D    # one for the whole robot
var own_paint := false          # workshop: one for each part, so that one can blink
var _last := Vector3.ZERO
var armour := Color.WHITE  # tint of the painted plates


static func mesh(id: String) -> Mesh:
	if _meshes.is_empty():
		var s := LIB.instantiate()
		for n in s.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(n.name)] = n.mesh
		s.free()
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.albedo_color = Color(1.25, 1.25, 1.25)
		_metal = StandardMaterial3D.new()
		_metal.vertex_color_use_as_albedo = true
		_metal.vertex_color_is_srgb = true
		_metal.metallic = 0.2
		_metal.roughness = 0.4
		_plain = paint()
	return _meshes[id]


static func paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.45
	return m


## A mesh node with the game's materials on its surfaces.
static func piece(id: String, parent: Node3D, at := Vector3.ZERO, p: StandardMaterial3D = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh(id)
	n.position = at
	n.set_meta("id", id)
	for i in n.mesh.get_surface_count():
		var name_ := n.mesh.surface_get_material(i).resource_name
		n.set_surface_override_material(i, _glow if name_ == "glow" else _metal if name_ == "metal" else (p if p else _plain))
	parent.add_child(n)
	return n


func setup(b: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	build = b.duplicate(true)
	skin = paint()
	skin.emission = Color(0.28, 0.28, 0.28)
	parts.clear()
	weapons.clear()
	_legs.clear()
	bottom = Node3D.new()
	torso = Node3D.new()
	add_child(bottom)
	add_child(torso)
	_height = Parts.base_height(b)
	bottom.position.y = _height
	torso.position.y = _height
	_arms = [null, null]
	if b.corps != "":
		_make_top(b)
	if b.bas != "":
		_make_bottom(b)
	for d in b.deco:
		_decorate(b, d)
	if not own_paint:
		# ten robots in a fight: what hides under the body or against it does without a shadow, phones draw much less
		for n in find_children("*", "MeshInstance3D", true, false):
			if String(n.get_meta("id", "")).get_slice("_", 0) in ["avant", "roue", "base", "support", "tibia", "ailes", "cornes", "pointes", "epauliere"]:
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_top(b: Dictionary) -> void:
	var body := _part("corps")
	body.nodes.append(piece("corps_" + b.corps, torso, Vector3.ZERO, body.paint))
	var head: Dictionary
	if b.tete != "":
		head = _part("tete")
		head.nodes.append(piece("tete_" + b.tete, torso, PartData.PORTS["cou_" + b.corps], head.paint))
	for i in 2:
		if b.bras[i] == "":
			continue
		var p := _part("bras_%d" % i)
		var side: String = "_g" if i == 0 else "_d"
		var arm := piece("bras_" + b.bras[i] + side, torso, Parts.shoulder(b, i), p.paint)
		_arms[i] = piece("avant_" + b.bras[i] + side, arm, Vector3.ZERO, p.paint)
		p.nodes.append(arm)
	# the same order as in the fight: the weapons, then the fists
	for place: String in Parts.weapon_places(b):
		var w := Parts.at(b, place)
		if w == "":
			continue
		var n: PackedStringArray = place.split("_")
		if n[0] == "torse":
			_weapon(w, body.nodes[0], Parts.port(b, place))
		elif n[0] == "arme":
			var m: String = "support_tete_" + b.tete
			_weapon(w, piece(m, head.nodes[0], Vector3.ZERO, head.paint), PartData.PORTS[m])
		else:
			# the first weapon of a big arm sits on the shoulder, the others on the forearm
			var i := int(n[1])
			var on: Node3D = _arms[i].get_parent() if b.bras[i] == "grand" and n[2] == "0" else _arms[i]
			_weapon(w, on, Parts.arm_port(b, i, int(n[2])))
		weapons[-1].place = place
	for i in 2:
		if b.bras[i] != "":
			weapons.append({"node": _arms[i], "type": "poing_" + b.bras[i], "kick": 0.0})


func _make_bottom(b: Dictionary) -> void:
	var base := piece("base_" + b.bas, bottom)
	for i in int(Parts.BAS[b.bas].nombre):
		var p := _part("bas")
		if i == 0 and own_paint:
			p.nodes.append(base)
		match b.bas:
			"jambes":
				var s := "d" if i == 0 else "g"
				var m := 1.0 if i == 0 else -1.0
				var hip := piece("cuisse_" + s, bottom, HIP * Vector3(m, 1, 1), p.paint)
				var knee := piece("tibia_" + s, hip, (KNEE - HIP) * Vector3(m, 1, 1), p.paint)
				p.nodes.append(hip)
				_legs.append({"node": hip, "knee": knee, "rest": hip.position, "part": p})
			"roues":
				var at := Sim.bottom_at("roues", i)
				var g := piece("garde_boue", bottom, Vector3(at.x, -0.7, at.z), p.paint)
				p.nodes.append(g)
				_legs.append({"node": g, "wheel": piece("roue", g, Vector3.ZERO, p.paint), "rest": g.position, "part": p})
			"pattes":
				var a := TAU * (i + 0.5) / 6.0
				var pivot := Node3D.new()
				bottom.add_child(pivot)
				pivot.rotation.y = a
				var leg := piece("patte", pivot, Vector3(0, -0.18, 0.93), p.paint)
				p.nodes.append(leg)
				_legs.append({"node": leg, "pivot": pivot, "a": a, "rest": leg.position, "part": p})


## Decorations hang on the part they belong to, so they move, punch and fly off with it.
func _decorate(b: Dictionary, d: String) -> void:
	var p := _part("deco_" + d)
	var add := func(id: String, on: Node3D, at := Vector3.ZERO) -> void:
		p.nodes.append(piece(id, on, at, p.paint))
	var body: Node3D = _node_of("corps")
	var head: Node3D = _node_of("tete")
	# the antenna is a smaller head, and its ears are lower
	var ear := Vector3(0, 0.64, 0) if b.tete == "casque" else Vector3(0, 0.36, 0)
	match d:
		"ailes":
			add.call("ailes_" + b.corps, body)
		"cornes":
			add.call("cornes", head, ear)
		"epaulieres":
			for i in 2:
				if b.bras[i] != "":
					add.call("epauliere_%s_%s" % [b.bras[i], "g" if i == 0 else "d"], _arms[i].get_parent())
		"pointes":
			for i in 2:
				if b.bras[i] == "":
					continue
				var id := "%s_%s" % [b.bras[i], "g" if i == 0 else "d"]
				# further out when a plate covers the shoulder
				var out_ := Vector3(-0.2 if i == 0 else 0.2, 0.12, 0) if "epaulieres" in b.deco else Vector3.ZERO
				add.call("pointes_bras_" + id, _arms[i].get_parent(), out_)
				add.call("pointes_poing_" + id, _arms[i])
			if head and b.armes.tete == "":
				add.call("pointes_tete", head, Vector3(0, 0.93 if b.tete == "casque" else 0.62, 0))
			for i in _legs.size():
				if b.bas == "roues":
					add.call("pointes_roue_" + ("d" if Sim.bottom_at("roues", i).x > 0 else "g"), _legs[i].node)
				elif b.bas == "jambes":
					add.call("pointes_roue_" + ("d" if i == 0 else "g"), _legs[i].node, Vector3(-0.12 if i == 0 else 0.12, -0.3, 0))


func _node_of(place: String) -> Node3D:
	for p in parts:
		if p.place == place:
			return p.nodes[0]
	return null


func _part(place: String) -> Dictionary:
	var p := {"place": place, "nodes": [], "paint": paint() if own_paint else skin, "gone": false}
	parts.append(p)
	return p


func _weapon(type: String, parent: Node3D, at: Vector3) -> void:
	if type == "":
		return
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	var gun := piece(type, pivot)
	var w := {"node": pivot, "type": type, "gun": gun, "blade": null, "fx": null, "head": null, "barrels": null, "kick": 0.0}
	if type == "pilon":
		w.head = piece("pilon_tete", gun)
	elif type == "minigun":
		w.barrels = piece("minigun_canons", gun, Vector3(0, 0.38, 0))
	elif type == "scie":
		w.blade = piece("lame", pivot, Vector3(0, 0.32, 0.62))
		w.fx = _sparks()
		w.fx.position = Vector3(0, 0.32, 1.05)
		pivot.add_child(w.fx)
	elif type == "flammes":
		w.fx = _flames()
		w.fx.position = Vector3(0, 0.3, 1.0)
		pivot.add_child(w.fx)
	# weapons are many and small: without their shadows a fight of ten robots draws a third less
	for n in pivot.find_children("*", "MeshInstance3D", true, false):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	weapons.append(w)


static func _ramp(a: Color, b: Color, c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, c)
	g.add_point(0.45, b)
	return g


static func puff_mesh(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	return m


static func _flames() -> CPUParticles3D:
	var f := CPUParticles3D.new()
	f.emitting = false
	f.amount = 36
	f.lifetime = 0.45
	f.mesh = puff_mesh(0.3)
	f.direction = Vector3(0, 0, 1)
	f.spread = 9.0
	f.gravity = Vector3(0, 1.5, 0)
	f.initial_velocity_min = 9.0
	f.initial_velocity_max = 11.5
	f.scale_amount_min = 0.8
	f.scale_amount_max = 1.4
	var c := Curve.new()
	c.add_point(Vector2(0, 0.25))
	c.add_point(Vector2(0.7, 1.2))
	c.add_point(Vector2(1, 0.3))
	f.scale_amount_curve = c
	f.color_ramp = _ramp(Color(1, 0.95, 0.6, 0.95), Color(1, 0.55, 0.12, 0.8), Color(0.75, 0.15, 0.05, 0.0))
	return f


static func _sparks() -> CPUParticles3D:
	var f := CPUParticles3D.new()
	f.emitting = false
	f.amount = 24
	f.lifetime = 0.35
	f.mesh = puff_mesh(0.05)
	f.direction = Vector3(0, 0.8, 0.4)
	f.spread = 50.0
	f.gravity = Vector3(0, -14, 0)
	f.initial_velocity_min = 4.0
	f.initial_velocity_max = 8.0
	f.color_ramp = _ramp(Color(1, 1, 0.8), Color(1, 0.75, 0.2), Color(1, 0.4, 0.1, 0))
	return f


## Moves the model to a robot of the fight.
func follow(r: Sim.Robot, sim: Sim, dt: float) -> void:
	if r.out:
		return   # its parts belong to the debris now
	var now := Vector3(r.pos.x, 0, r.pos.y)
	var travel := now - _last if _last != Vector3.ZERO else Vector3.ZERO
	_last = now
	position = now
	bottom.rotation.y = r.heading
	torso.rotation.y = r.torso
	var fwd := travel.dot(Vector3(sin(r.heading), 0, cos(r.heading)))
	_walk(fwd, travel.length(), dt)
	_tint(r, dt)
	for i in weapons.size():
		var w: Dictionary = weapons[i]
		var s := r.weapons[i]
		if Parts.is_fist(w.type):
			# out in a flash, back slowly
			w.kick = maxf(0.0, w.kick - dt * 3.2)
			w.node.position.z = 0.95 * w.kick * w.kick
			continue
		var on: bool = s.firing and not r.beaten
		var aim := Basis.IDENTITY
		if s.foe >= 0 and r.fire and not r.beaten:
			var from: Vector3 = w.node.global_position + Vector3(0, 0.3, 0)
			var to := sim.robots[s.foe].heart() - from
			var local: Vector3 = w.node.get_parent().global_basis.orthonormalized().inverse() * to
			if local.length() > 0.3 and absf(local.normalized().y) < 0.95:
				aim = Basis.looking_at(-local, Vector3.UP)
		w.node.basis = w.node.basis.orthonormalized().slerp(aim.orthonormalized(), minf(1.0, dt * 14.0))
		w.kick = maxf(0.0, w.kick - dt * KICK[w.type][1])
		if w.head:
			# out in a flash, back slowly
			w.head.position.z = 0.75 * w.kick * w.kick
		else:
			w.gun.position.z = -float(KICK[w.type][0]) * w.kick * w.kick
		if w.barrels:
			w.barrels.rotation.z = wrapf(w.barrels.rotation.z + s.spin * 28.0 * dt, 0.0, TAU)
		if w.blade:
			w.blade.rotate_x(dt * (32.0 if on else 3.0))
			w.fx.emitting = on and s.foe >= 0
		elif w.fx:
			w.fx.emitting = on


func _walk(fwd: float, dist: float, _dt: float) -> void:
	_phase += dist * {"pattes": 3.2, "roues": 1.0, "jambes": 1.5}[build.bas]
	var go := clampf(dist * 20.0, 0.0, 1.0)
	var bob := 0.0
	for i in _legs.size():
		var l: Dictionary = _legs[i]
		if l.part.gone or not is_instance_valid(l.node):
			continue   # a broken leg belongs to the debris now
		match build.bas:
			"jambes":
				var s := sin(_phase + (0.0 if i == 0 else PI)) * go * signf(fwd + 0.0001)
				l.node.rotation.x = -s * 0.45
				l.knee.rotation.x = maxf(0.0, cos(_phase + (0.0 if i == 0 else PI))) * 0.5 * go
				bob = absf(cos(_phase)) * 0.09 * go
			"roues":
				l.wheel.rotate_x(fwd / 0.53)
			"pattes":
				var t := _phase + (PI if i % 2 else 0.0)
				l.pivot.rotation.y = l.a + sin(t) * 0.22 * go
				l.node.rotation.x = -maxf(0.0, cos(t)) * 0.3 * go
				l.node.position = l.rest
				bob = absf(sin(_phase)) * 0.04 * go
	bottom.position.y = _height
	torso.position.y = _height + bob


## Darker as its life goes, orange while it burns, bright for an instant when it is hit.
func _tint(r: Sim.Robot, dt: float) -> void:
	var c := armour.lerp(armour * Color(0.42, 0.36, 0.34), (1.0 - r.life()) * 0.8)
	if r.burn > 0.0:
		c = c.lerp(Color(1.0, 0.45, 0.15), 0.35 + 0.15 * sin(r.burn * 30.0))
	_hit = maxf(0.0, _hit - dt)
	skin.albedo_color = c
	skin.emission_enabled = _hit > 0.0


## Coloured circle on the ground, to tell the robots apart at a glance.
func ring(c: Color) -> void:
	var n := MeshInstance3D.new()
	var t := TorusMesh.new()
	var r: float = Parts.CORPS[build.corps].rayon + 0.55
	t.inner_radius = r - 0.09
	t.outer_radius = r + 0.09
	t.rings = 40
	t.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	t.material = m
	n.mesh = t
	n.scale.y = 0.2
	n.position.y = 0.03
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_ring = n


## Destroyed: the circle goes, the parts fly off one by one.
func out() -> void:
	if _ring:
		_ring.hide()
	bottom.get_child(0).hide()


func kick(w: int) -> void:
	weapons[w].kick = 1.0


## The parts at a place of the build: what drops in, or what the finger lifts.
func parts_at(place: String) -> Array:
	return range(parts.size()).filter(func(i): return parts[i].place == place)


func weapon_at(place: String) -> Node3D:
	for w in weapons:
		if w.get("place", "") == place:
			return w.node
	return null


func hit() -> void:
	if _hit <= -0.0:
		_hit = 0.07


## Takes a broken part off the robot and returns its nodes, now children of `to`.
func detach(i: int, to: Node3D) -> Array:
	var p: Dictionary = parts[i]
	if p.gone:
		return []
	p.gone = true
	for n in p.nodes:
		for f in n.find_children("*", "CPUParticles3D", true, false):
			f.emitting = false
		n.reparent(to)
	return p.nodes


## Workshop: a new part drops in from above, a weapon pops up.
func drop_in(place: String) -> void:
	var gun := weapon_at(place)
	if gun:
		gun.scale = Vector3.ONE * 0.3
		create_tween().tween_property(gun, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in parts_at(place):
		_fall(i, 0.0)


func _fall(i: int, delay: float) -> void:
	for n in parts[i].nodes:
		var y: float = n.position.y
		n.position.y = y + 1.6
		n.visible = false
		var t := create_tween()
		t.tween_interval(delay + 0.001)
		t.tween_callback(func(): n.visible = true)
		t.tween_property(n, "position:y", y, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
