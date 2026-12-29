class_name RobotView
extends Node3D
## One robot in 3D, put together from models/parts.glb. In the workshop it stands still; in a fight
## follow() moves it from the state of the simulation.

const LIB := preload("res://models/parts.glb")
const HIP := Vector3(0.8, -0.3, 0.0)
const KNEE := Vector3(0.9, -1.08, 0.1)

## How far a weapon jumps back when it fires, and how fast it returns.
const KICK := {"fusil": [0.14, 7.0], "pistolet": [0.12, 6.0], "taser": [0.05, 5.0], "scie": [0.0, 5.0], "pilon": [0.0, 2.6],
	"flammes": [0.0, 5.0], "minigun": [0.06, 14.0], "boulons": [0.3, 4.0], "roquettes": [0.2, 4.0], "canon": [0.45, 2.6],
	"rail": [0.4, 1.8], "mega": [0.1, 2.0]}

static var _meshes := {}
static var _glow: StandardMaterial3D
static var _metal: StandardMaterial3D
static var _flash: StandardMaterial3D

var build := {}
var parts := []          # same order as Sim.Robot.parts: {"nodes": [Node3D], "paint": material, "flash": float}
var weapons := []        # same order as Sim.Robot.weapons: {"node", "type", "blade", "fx"}
var bottom: Node3D
var torso: Node3D
var _legs := []
var _phase := 0.0
var _height := 1.0
var _drop := 0.0
var _last := Vector3.ZERO
var armour := Color.WHITE  # tint of the painted plates
var blink := -1          # part shown blinking in the workshop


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
		_flash = StandardMaterial3D.new()
		_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash.albedo_color = Color(1, 1, 1, 0.6)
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
	for i in n.mesh.get_surface_count():
		var name_ := n.mesh.surface_get_material(i).resource_name
		n.set_surface_override_material(i, _glow if name_ == "glow" else _metal if name_ == "metal" else (p if p else paint()))
	parent.add_child(n)
	return n


func setup(b: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	build = b.duplicate(true)
	parts.clear()
	weapons.clear()
	_legs.clear()
	_drop = 0.0
	bottom = Node3D.new()
	torso = Node3D.new()
	add_child(bottom)
	add_child(torso)
	_height = Parts.BAS[b.bas].hauteur
	bottom.position.y = _height
	torso.position.y = _height
	var h: float = Parts.CORPS[b.corps].hauteur
	var body := _part()
	body.nodes.append(piece("corps_" + b.corps, torso, Vector3.ZERO, body.paint))
	var head := _part()
	var deck := Vector3(0, h + 0.03, 0)
	head.nodes.append(piece("tete_" + b.tete, torso, deck, head.paint))
	for i in b.bras.size():
		var p := _part()
		var model := Parts.arm_model(b, i)
		var n := piece(model, torso, deck, p.paint)
		p.nodes.append(n)
		_weapon(b.armes.bras[i], n, PartData.PORTS[model])
	var mount := Parts.body_mount(b)
	if mount != "":
		_weapon(b.armes.corps, piece(mount, body.nodes[0], Vector3.ZERO, body.paint), PartData.PORTS[mount])
	if b.armes.tete != "":
		var m: String = "support_tete_" + b.tete
		_weapon(b.armes.tete, piece(m, head.nodes[0], Vector3.ZERO, head.paint), PartData.PORTS[m])
	piece("base_" + b.bas, bottom)
	for i in int(Parts.BAS[b.bas].nombre):
		var p := _part()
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


func _part() -> Dictionary:
	var p := {"nodes": [], "paint": paint(), "flash": 0.0, "gone": false}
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
func follow(r: Sim.Robot, enemy: Sim.Robot, dt: float) -> void:
	var now := Vector3(r.pos.x, 0, r.pos.y)
	var travel := now - _last if _last != Vector3.ZERO else Vector3.ZERO
	_last = now
	position = now
	bottom.rotation.y = r.heading
	torso.rotation.y = r.torso
	var drop: float = Parts.BAS[r.build.bas].hauteur - r.base_h()
	_drop = move_toward(_drop, drop, dt * 7.0)
	var fwd := travel.dot(Vector3(sin(r.heading), 0, cos(r.heading)))
	_walk(fwd, travel.length(), dt)
	var tilt := 0.13 if r.fallen else 0.0
	torso.rotation.z = move_toward(torso.rotation.z, tilt, dt)
	for i in parts.size():
		_tint(parts[i], r.parts[i], dt)
	for i in weapons.size():
		var w: Dictionary = weapons[i]
		var s := r.weapons[i]
		if parts[s.part].gone:
			continue
		var on: bool = s.firing and r.parts[s.part].alive() and not r.beaten
		var aim := Basis.IDENTITY
		if s.target >= 0 and r.fire and not r.beaten:
			var from: Vector3 = w.node.global_position + Vector3(0, 0.3, 0)
			var to := enemy.world(enemy.parts[s.target]) - from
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
			w.fx.emitting = on and s.target >= 0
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
				var sit := _drop / 1.85
				l.node.rotation.x = -s * 0.45 - sit * 1.35
				l.knee.rotation.x = maxf(0.0, cos(_phase + (0.0 if i == 0 else PI))) * 0.5 * go + sit * 0.2
				bob = absf(cos(_phase)) * 0.09 * go
			"roues":
				l.wheel.rotate_x(fwd / 0.53)
				l.node.position = l.rest + Vector3(0, _drop, 0)
			"pattes":
				var t := _phase + (PI if i % 2 else 0.0)
				l.pivot.rotation.y = l.a + sin(t) * 0.22 * go
				l.node.rotation.x = -maxf(0.0, cos(t)) * 0.3 * go - _drop * 0.9
				l.node.position = l.rest + Vector3(0, _drop * 0.4, 0)
				bob = absf(sin(_phase)) * 0.04 * go
	bottom.position.y = _height - _drop
	torso.position.y = _height - _drop + bob


func _tint(v: Dictionary, p: Sim.Part, dt: float) -> void:
	if v.gone:
		return
	var wear := 1.0 - clampf(p.hp / p.max_hp, 0.0, 1.0)
	var c := armour.lerp(armour * Color(0.42, 0.36, 0.34), wear * 0.85)
	if p.burn > 0.0:
		c = c.lerp(Color(1.0, 0.45, 0.15), 0.35 + 0.15 * sin(p.burn * 30.0))
	v.paint.albedo_color = c
	v.flash = maxf(0.0, v.flash - dt)
	for n in v.nodes:
		_overlay(n, _flash if v.flash > 0.0 else null)


func _overlay(n: Node, m: Material) -> void:
	if n is MeshInstance3D and n.material_overlay != m:
		n.material_overlay = m
		for c in n.get_children():
			_overlay(c, m)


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


func kick(w: int) -> void:
	weapons[w].kick = 1.0


func hit(i: int) -> void:
	if not parts[i].gone and parts[i].flash <= 0.0:
		parts[i].flash = 0.07


## Takes a broken part off the robot and returns its nodes, now children of `to`.
func detach(i: int, to: Node3D) -> Array:
	var p: Dictionary = parts[i]
	if p.gone:
		return []
	p.gone = true
	for n in p.nodes:
		_overlay(n, null)
		for f in n.find_children("*", "CPUParticles3D", true, false):
			f.emitting = false
		n.reparent(to)
	return p.nodes


## Workshop: blinks one part, and drops a new part in from above.
func _process(_dt: float) -> void:
	if blink >= 0 and blink < parts.size():
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		parts[blink].paint.albedo_color = Color.WHITE.lerp(Color(1.0, 0.35, 0.1), k)


func drop_in(i: int, delay := 0.0) -> void:
	for n in parts[i].nodes:
		var y: float = n.position.y
		n.position.y = y + 2.2
		n.visible = false
		var t := create_tween()
		t.tween_interval(delay + 0.001)
		t.tween_callback(func(): n.visible = true)
		t.tween_property(n, "position:y", y, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
