class_name Arena
extends Node3D
## The 3D world: arena, light, camera, the robots and everything that flies. It shows a Sim, it never decides.

const PUFFS := 72
const STREAKS := 24
const FLASH := {"fusil": 0.28, "pistolet": 0.22, "minigun": 0.22, "mitraillette": 0.24, "roquettes": 0.5, "canon": 0.8}
const LASER := Color(0.35, 0.95, 1.0)
const LEAD := Color(0.66, 0.65, 0.66)   # Guillaume wants shots in their real colour: grey bullets, grey rockets
const HAZE := Color("bfe2f2")
const SMOKE := Color(0.25, 0.27, 0.32)

var cam: Camera3D
var views: Array[RobotView] = []
var sim: Sim
var shake := 0.0
var in_fight := false
var spin := 0.4              # workshop: angle of the robot, dragged by the player
var _shots := {}
var _old_paint := []
var _debris := []
var yaw := PI                # way the camera looks, given by the joysticks
var watch := 0               # team mate to look at once the player is out
var _fx: Node3D
var _stand: Node3D
var _look := Vector3(0, 2, 0)
var _from := Vector3(0, 4, 9)
var _shot_meshes := {}
var _rocket_paint: StandardMaterial3D
var _streaks := []
var _next_streak := 0
var _streak_mesh: CylinderMesh
var _beams := {}             # held beams: "robot/weapon" -> [glow, core]
var _smoke_t := 0.0
var _wreck := []             # destroyed robots with parts still to blow up, last ones first
var _over := 0.0
var _cut := true             # the next view does not glide from the last one
var _sky: MeshInstance3D
var _side := INF             # from which side the winner is shown, INF before it is chosen
var _eye := Vector3.ZERO     # follows the robot, smoothly when it is thrown or vanishes
var _things := {}            # beacons and springboards on the ground, cables
var _near := 1.0             # the camera comes closer when a wall stands behind the robot
var _zones := []             # of the zones mode: {"ring", "wall", "disc"} materials
var _puffs := []
var _next_puff := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = HAZE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bcd3ee")
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = HAZE
	env.fog_density = 0.0022
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 38, 0)
	sun.light_color = Color(1, 0.94, 0.84)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.shadow_blur = 1.4
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 42
	cam.far = 900.0
	add_child(cam)
	_ground()
	_fx = Node3D.new()
	add_child(_fx)
	_make_puffs()
	_make_streaks()
	_rocket_paint = StandardMaterial3D.new()
	_rocket_paint.albedo_color = Color(0.56, 0.58, 0.61)
	_rocket_paint.roughness = 0.5
	_shot_meshes = {"fusil": _pill(0.09, 0.5, LEAD), "minigun": _pill(0.07, 0.42, LEAD),
		"pistolet": _pill(0.07, 1.5, LASER), "mitraillette": _pill(0.07, 0.36, LEAD), "canon": _pill(0.3, 0.6, Color(0.16, 0.18, 0.24))}


static func _pill(r: float, h: float, c: Color) -> Mesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 2
	m.material = _flat(c)
	return m


static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


## The platform in the sky: models/arena.glb (tools/models/arena.py) inside a painted dome.
func _ground() -> void:
	var s: Node3D = preload("res://models/arena.glb").instantiate()
	var floor_ := RobotView.paint()
	floor_.albedo_texture = preload("res://textures/tole.png")
	floor_.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	floor_.roughness = 0.75
	var shared := RobotView.paint()
	shared.roughness = 0.6
	RobotView.mesh("roue")    # makes the shared materials
	for n: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		for i in n.mesh.get_surface_count():
			var name_ := n.mesh.surface_get_material(i).resource_name
			n.set_surface_override_material(i, RobotView._glow if name_ == "glow" else floor_ if name_ == "floor" else shared)
		if not String(n.name).begins_with("abris"):
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	_make_sky()
	_stand = Node3D.new()
	add_child(_stand)


## The dome goes with the camera. textures/ciel.jpg covers from 70 degrees up to 50 down (tools/sky.py).
func _make_sky() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 48
	var rows := [[90.0, 0.0]]
	for i in 13:
		rows.append([70.0 - i * 10.0, i / 12.0])
	rows.append([-90.0, 1.0])
	for i in seg:
		for k in rows.size() - 1:
			for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var a: float = TAU * (i + q[0]) / seg
				var up := deg_to_rad(rows[k + q[1]][0])
				st.set_uv(Vector2(float(i + q[0]) / seg, clampf(rows[k + q[1]][1], 0.001, 0.999)))
				st.add_vertex(Vector3(sin(a) * cos(up), sin(up), cos(a) * cos(up)) * 600.0)
	var m := _flat(Color.WHITE)
	m.albedo_texture = preload("res://textures/ciel.jpg")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	st.set_material(m)
	_sky = MeshInstance3D.new()
	_sky.mesh = st.commit()
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sky)


# ---------------------------------------------------------------- workshop

func show_robot(b: Dictionary, dropped := []) -> void:
	_cut = _cut or in_fight
	in_fight = false
	sim = null
	_clear()
	var v := RobotView.new()
	v.own_paint = true
	add_child(v)
	v.setup(b)
	views.append(v)
	for place in dropped:
		v.drop_in(place)


func _clear() -> void:
	# the materials outlive their robot by one turn: freed with it, they leave the renderer with a missing material
	_old_paint.clear()
	for v in views:
		_old_paint.append([v.skin, v.parts.map(func(p): return p.paint)])
		v.queue_free()
	views.clear()
	for n in _fx.get_children():
		n.queue_free()
	for p in _puffs:
		if p.tween:
			p.tween.kill()
		p.node.hide()
	for p in _streaks:
		if p.tween:
			p.tween.kill()
		p.node.hide()
	for k in _beams:
		for n in _beams[k]:
			n.hide()
	_shots.clear()
	_things.clear()
	_debris.clear()


# ---------------------------------------------------------------- fight

func start(s: Sim) -> void:
	_clear()
	sim = s
	in_fight = true
	_over = 0.0
	_cut = true
	_near = 1.0
	_side = INF
	yaw = PI
	watch = 0
	_wreck.clear()
	for r in s.robots:
		views.append(_view(r))
	_zones.clear()
	for z in s.zones:
		var at := Vector3(z.pos.x, 0, z.pos.y)
		var ring := TorusMesh.new()
		ring.inner_radius = Sim.ZONE_R - 0.28
		ring.outer_radius = Sim.ZONE_R
		ring.rings = 48
		ring.ring_segments = 4
		var wall := CylinderMesh.new()
		wall.top_radius = Sim.ZONE_R - 0.14
		wall.bottom_radius = Sim.ZONE_R - 0.14
		wall.height = 1.1
		wall.radial_segments = 48
		wall.rings = 0
		wall.cap_top = false
		wall.cap_bottom = false
		var disc := CylinderMesh.new()
		disc.top_radius = Sim.ZONE_R - 0.2
		disc.bottom_radius = disc.top_radius
		disc.height = 0.02
		disc.radial_segments = 48
		disc.rings = 0
		var paints := {"ring": _flat(Color.WHITE), "wall": _flat(Color.WHITE), "disc": _flat(Color.WHITE)}
		paints.wall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paints.disc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paints.wall.cull_mode = BaseMaterial3D.CULL_DISABLED
		for k in paints:
			var n := MeshInstance3D.new()
			n.mesh = {"ring": ring, "wall": wall, "disc": disc}[k]
			n.material_override = paints[k]
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.position = at + Vector3(0, {"ring": 0.1, "wall": 0.6, "disc": 0.06}[k], 0)
			n.scale.y = 0.5 if k == "ring" else 1.0
			_fx.add_child(n)
		_zones.append(paints)


## The robot of a fight, at its place in the scene.
func _view(r: Sim.Robot) -> RobotView:
	var v := RobotView.new()
	add_child(v)
	v.setup(r.build)
	# the opponents' plates are red, the team mates' blue
	v.armour = Color.WHITE if r.id == 0 else Color(0.5, 0.72, 1.0) if r.team == 0 else Color(0.95, 0.34, 0.27)
	v.ring(Color("22e6ff") if r.id == 0 else Color("3f8cff") if r.team == 0 else Color("ff4a2a"))
	v.follow(r, sim, 0.001)
	return v


## Shows the events of the last steps; Game plays the sounds from the same list.
func play(events: Array) -> void:
	for e in events:
		match e.t:
			"tir":
				views[e.robot].kick(e.w)
				var flash: float = FLASH[e.arme]
				_puff(e.pos + e.dir * (0.5 + flash), flash, LASER if e.arme == "pistolet" else Color(0.95, 0.95, 0.93, 0.85), 0.07)
				if e.arme == "canon":
					_quake(e.pos, 0.22)
					for i in 3:
						_puff(e.pos + e.dir * (1.0 + i * 0.4), 0.35, Color(0.85, 0.87, 0.92, 0.6), 0.5)
			"frappe":
				views[e.robot].kick(e.w)
				_puff(e.pos, 0.7, Color(0.95, 0.95, 0.93), 0.1)
				_quake(e.pos, 0.3)
			"eclair":
				views[e.robot].kick(e.w)
				_bolt(e.pos, e.fin)
			"perce":
				views[e.robot].kick(e.w)
				_streak(e.pos, e.fin, 0.16, Color(0.75, 1.0, 1.0), 0.18)
				_streak(e.pos, e.fin, 0.4, Color(LASER, 0.45), 0.45)
				_puff(e.pos, 0.7, LASER, 0.12)
				_puff(e.fin, 0.8, LASER, 0.2)
				_quake(e.pos, 0.4)
			"rayon":
				views[e.robot].kick(e.w)
			"touche":
				views[e.robot].hit()
			"impact":
				if e.arme == "roquettes":
					_explosion(e.pos, 1.7)
				elif e.arme == "canon":
					_explosion(e.pos, 0.9)
				elif e.touche:
					_puff(e.pos, 0.25, Color(0.95, 0.95, 0.95), 0.1)
				else:
					_puff(e.pos, 0.2, Color(0.8, 0.85, 0.9), 0.15)
			"module":
				for i in 4:
					_puff(e.pos + Vector3(sin(i * 1.6) * 1.1, 0.4, cos(i * 1.6) * 1.1), 0.45, Color(0.9, 0.93, 0.97, 0.6), 0.4)
			"teleport":
				for at in [e.pos, e.fin]:
					_puff(at, 1.5, Color(LASER, 0.7), 0.3)
					_streak(at - Vector3(0, 1.5, 0), at + Vector3(0, 6, 0), 0.7, Color(LASER, 0.5), 0.35)
			"atterrit", "rebond":
				for i in 6:
					_puff(e.pos + Vector3(sin(i * 1.05) * 1.5, 0.15, cos(i * 1.05) * 1.5), 0.5, Color(0.8, 0.82, 0.85, 0.55), 0.45)
				_quake(e.pos, 0.18)
			"mort":
				_blow_up(e.robot)
			"retour":
				_bring_back(e.robot)
			"zone":
				if e.team >= 0:
					var c := Hud.MATE if e.team == 0 else Hud.FOE
					var at := Vector3(sim.zones[e.zone].pos.x, 0, sim.zones[e.zone].pos.y)
					_streak(at, at + Vector3(0, 14, 0), 1.2, Color(c, 0.55), 0.7)


func _break(who: int, i: int) -> void:
	var nodes := views[who].detach(i, _fx)
	for n in nodes:
		var out: Vector3 = n.global_position - views[who].position
		out.y = 0
		_debris.append({"life": 5.0, "node": n, "vel": out.normalized() * 3.5 + Vector3(0, 6.5, 0), "rot": Vector3(3.1, 1.3, -2.4), "up": true})
		_explosion(n.global_position, 1.0)
	_quake(views[who].position, 0.3)


## A destroyed robot comes apart: arms and legs one after the other, then the head, then the body.
func _blow_up(who: int) -> void:
	var left := []
	for i in [0, 1] + range(2, views[who].parts.size()):
		if not views[who].parts[i].gone:
			left.append(i)
	_wreck.append({"who": who, "left": left, "t": 0.25})
	views[who].out()


## Zones mode: a new view for a robot that returns.
func _bring_back(who: int) -> void:
	_wreck = _wreck.filter(func(w): return w.who != who)
	var v := views[who]
	_old_paint.append([v.skin, v.parts.map(func(p): return p.paint)])
	v.queue_free()
	var r := sim.robots[who]
	views[who] = _view(r)
	var at := Vector3(r.pos.x, 0, r.pos.y)
	_streak(at, at + Vector3(0, 9, 0), 1.0, Color(LASER, 0.5), 0.5)
	if who == 0:
		_cut = true


## Puffs come from a fixed pool: making and freeing a mesh for each one, dozens a second, is a load phone
## graphics drivers handle badly.
func _puff(at: Vector3, r: float, c: Color, life: float) -> void:
	var p: Dictionary = _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	if p.tween:
		p.tween.kill()
	var n: MeshInstance3D = p.node
	n.material_override.albedo_color = c
	n.position = at
	n.scale = Vector3.ONE * r
	n.visible = true
	p.tween = n.create_tween().set_parallel()
	p.tween.tween_property(n, "scale", Vector3.ONE * r * 1.7, life)
	p.tween.tween_property(n.material_override, "albedo_color:a", 0.0, life)
	p.tween.chain().tween_callback(n.hide)


func _make_puffs() -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 10
	m.rings = 5
	for i in PUFFS:
		var n := MeshInstance3D.new()
		n.mesh = m
		n.material_override = _flat(Color.WHITE)
		n.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		add_child(n)
		_puffs.append({"node": n, "tween": null})


## A straight flash between two points.
func _streak(a: Vector3, b: Vector3, r: float, c: Color, life: float) -> void:
	var p: Dictionary = _streaks[_next_streak]
	_next_streak = (_next_streak + 1) % STREAKS
	if p.tween:
		p.tween.kill()
	_stretch(p.node, a, b, r)
	p.node.material_override.albedo_color = c
	p.tween = p.node.create_tween()
	p.tween.tween_property(p.node.material_override, "albedo_color:a", 0.0, life)
	p.tween.tween_callback(p.node.hide)


static func _stretch(n: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.01)
	var y := d / l
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
	n.transform = Transform3D(Basis(x * r, y * l, x.cross(y) * r), (a + b) / 2)
	n.visible = true


## The taser: a broken line, always the same shapes in turn.
func _bolt(a: Vector3, b: Vector3) -> void:
	var from := a
	for i in 5:
		var k := (i + 1) / 5.0
		var to := a.lerp(b, k)
		if i < 4:
			var q := _next_streak * 2.4
			to += Vector3(sin(q), cos(q * 1.7), sin(q * 2.3)) * 0.35
		_streak(from, to, 0.05, Color(0.85, 0.95, 1.0), 0.16)
		from = to
	_puff(b, 0.35, Color(0.7, 0.9, 1.0), 0.14)


func _bar_node() -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = _streak_mesh
	n.material_override = _flat(Color.WHITE)
	n.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	add_child(n)
	return n


func _make_streaks() -> void:
	_streak_mesh = CylinderMesh.new()
	_streak_mesh.top_radius = 1.0
	_streak_mesh.bottom_radius = 1.0
	_streak_mesh.height = 1.0
	_streak_mesh.radial_segments = 8
	_streak_mesh.rings = 1
	for i in STREAKS:
		_streaks.append({"node": _bar_node(), "tween": null})


## The mega laser, drawn for as long as it is held.
func _hold_beams(smoke: bool) -> void:
	for i in sim.robots.size():
		for wi in sim.robots[i].weapons.size():
			var w := sim.robots[i].weapons[wi]
			if w.type != "mega":
				continue
			var key := i * 10 + wi
			if not _beams.has(key):
				_beams[key] = [_bar_node(), _bar_node()]
			var on := w.beam > 0.0 and not sim.over
			for n in _beams[key]:
				n.visible = on
			if on:
				var from: Vector3 = views[i].weapons[wi].node.global_transform * Vector3(0, 0.55, 1.3) * RobotView.GUN[sim.robots[i].build.corps]
				var beat := 1.0 + 0.18 * sin(sim.time * 60.0)
				_stretch(_beams[key][0], from, w.end, 0.3 * beat)
				_stretch(_beams[key][1], from, w.end, 0.14)
				_beams[key][0].material_override.albedo_color = Color(LASER, 0.45)
				if smoke:
					_puff(w.end, 0.35 * beat, Color(0.8, 1.0, 1.0, 0.9), 0.16)


func _explosion(at: Vector3, size: float) -> void:
	_puff(at, size * 0.55, Color(1, 0.95, 0.7), 0.14)
	_puff(at, size * 0.8, Color(1, 0.5, 0.12, 0.85), 0.28)
	for i in 5:
		var a := TAU * i / 5.0
		_puff(at + Vector3(sin(a), 0.35, cos(a)) * size * 0.5, size * 0.38, Color(0.28, 0.3, 0.36, 0.7), 0.55)
	_quake(at, 0.16 * size)


## Shakes the screen, less for what happens far from where it looks.
func _quake(at: Vector3, k: float) -> void:
	shake = maxf(shake, k * clampf(1.4 - _look.distance_to(at) / 16.0, 0.0, 1.0))


func _process(dt: float) -> void:
	shake = maxf(0.0, shake - dt * 1.2)
	if in_fight and sim:
		_fight(dt)
	elif views.size() > 0:
		views[0].rotation.y = spin
	_camera(dt)


func _fight(dt: float) -> void:
	if sim.over:
		_over += dt
	for w in _wreck:
		w.t -= dt
		if w.t <= 0.0 and not w.left.is_empty():
			_break(w.who, w.left.pop_back())
			w.t = 0.06 if w.left.size() > 1 else 0.2
			if w.left.is_empty():
				_explosion(views[w.who].position + Vector3(0, 1.0, 0), 2.4)
	for i in views.size():
		views[i].follow(sim.robots[i], sim, dt)
	var seen := {}
	_smoke_t += dt
	var smoke := _smoke_t > 0.045
	if smoke:
		_smoke_t = 0.0
	for s in sim.shots:
		seen[s.id] = true
		var n: Node3D = _shots.get(s.id)
		if n == null:
			n = Node3D.new()
			_fx.add_child(n)
			if s.type == "roquettes":
				var grey := RobotView.piece("roquette", n)
				grey.scale = Vector3.ONE * 1.6
				grey.material_override = _rocket_paint
			else:
				var b := MeshInstance3D.new()
				b.mesh = _shot_meshes[s.type]
				b.rotation.x = PI / 2
				b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.add_child(b)
			_shots[s.id] = n
		n.position = s.pos
		n.basis = Basis.looking_at(-s.vel.normalized(), Vector3.UP if absf(s.vel.normalized().y) < 0.95 else Vector3.RIGHT)
		if smoke and s.type in ["roquettes", "canon"]:
			_puff(s.pos - s.vel.normalized() * 0.7, 0.2, Color(0.9, 0.92, 0.95, 0.7), 0.45)
	for id in _shots.keys():
		if not seen.has(id):
			_shots[id].queue_free()
			_shots.erase(id)
	_debris = _debris.filter(func(d): return d.life > 0.0)
	for d in _debris:
		# wrecks sink into the floor after a while: ten robots leave many parts
		d.life -= dt
		if d.life < 0.6:
			d.node.position.y -= dt * 2.0
			if d.life <= 0.0:
				d.node.queue_free()
			continue
		if not d.up:
			continue
		d.vel.y -= 18.0 * dt
		d.node.position += d.vel * dt
		d.node.rotate_x(d.rot.x * dt)
		d.node.rotate_z(d.rot.z * dt)
		if d.node.position.y < 0.35 and d.vel.y < 0.0:
			d.node.position.y = 0.35
			d.vel = Vector3(d.vel.x * 0.4, -d.vel.y * 0.3, d.vel.z * 0.4)
			d.rot *= 0.4
			if d.vel.length() < 1.2:
				d.up = false
	for k in _zones.size():
		var c := Hud.zone_color(sim.zones[k])
		_zones[k].ring.albedo_color = c
		_zones[k].disc.albedo_color = Color(c * Color(0.6, 0.6, 0.6), 0.62)
		_zones[k].wall.albedo_color = Color(c, 0.3 if sim.zones[k].fought() and fmod(sim.time, 0.5) < 0.25 else 0.16)
	_hold_beams(smoke)
	_modules(smoke)
	# smoke from robots in a bad way, but none in front of the last close view
	if smoke and not sim.over:
		for r in sim.robots:
			if not r.out and r.life() < 0.35 and fmod(sim.time, 0.3) < 0.08:
				_puff(r.heart() + Vector3(0, 0.8, 0), 0.4, Color(SMOKE, 0.5), 0.9)


## Where the reticle goes: [point, true when a weapon can hit an opponent from here].
func target() -> Array:
	var me := sim.robots[0]
	for w in me.weapons:
		if w.foe >= 0:
			return [sim.robots[w.foe].heart(), true]
	var f := Sim.dir(yaw)
	return [Vector3(me.pos.x + f.x * 17.0, 2.0 + _eye.y * 0.9, me.pos.y + f.y * 17.0), false]


## What the movement modules leave around: exhaust, cable, beacon, springboards.
func _modules(smoke: bool) -> void:
	var now := {}
	for r in sim.robots:
		if r.out or r.module == "":
			continue
		if smoke and r.mod_t > 0.0 and r.module in ["jetpack", "turbo", "ruee", "esquive", "coussin"]:
			var back := Sim.dir(r.torso) * -1.3
			var at := Vector3(r.pos.x + back.x, r.y + r.base_h() + 0.9, r.pos.y + back.y)
			if r.module == "coussin":
				_puff(Vector3(r.pos.x, r.y + 0.15, r.pos.y), 0.9, Color(0.85, 0.95, 1.0, 0.5), 0.4)
			else:
				_puff(at, 0.34, Color(1.0, 0.72, 0.25, 0.9), 0.16)
				_puff(at - Vector3(0, 0.5, 0), 0.3, Color(0.85, 0.87, 0.9, 0.5), 0.4)
		if r.on("balise"):
			now["balise%d" % r.id] = ["balise_sol", r.mod_to]
		if r.on("grappin"):
			now["crochet%d" % r.id] = ["crochet", r.mod_to]
			_streak(r.heart() + Vector3(0, 1.2, 0), r.mod_to, 0.045, Color(0.16, 0.17, 0.2), 0.05)
	for p in sim.pads:
		now["tremplin%s" % p.pos] = ["tremplin_sol", Vector3(p.pos.x, 0, p.pos.y)]
	for k in now:
		if not _things.has(k):
			_things[k] = RobotView.piece(now[k][0], _fx)
		_things[k].position = now[k][1]
	for k in _things.keys():
		if not now.has(k):
			_things[k].queue_free()
			_things.erase(k)


## Who the camera follows: the player's robot, then a team mate still up once it is destroyed.
func watched() -> int:
	if sim.over and sim.winner >= 0 and (sim.robots[0].out or sim.winner != 0):
		for r in sim.robots:
			if r.team == sim.winner and not r.out:
				return r.id
	if not sim.robots[0].out or sim.over:
		return 0
	var mates := sim.robots.filter(func(r): return r.team == 0 and not r.out)
	return mates[watch % mates.size()].id if not mates.is_empty() else 0


## Where the last view of the winner is taken from: 9.5 m away, from its face or the nearest side without a wall between,
## over the walls when there is none.
func _clear_view(r: Sim.Robot) -> Vector3:
	var face := r.torso - 0.35
	if _side == INF:
		_side = 0.0
		for k in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6]:
			if range(4).all(func(q): return not Sim.blocked(r.pos, r.pos + Sim.dir(face + k * 0.5 + q * 0.25) * 9.5, 0.6)):
				_side = k * 0.5
				break
	var p := r.pos + Sim.dir(face + _side + 0.3 * (_over - 0.9)) * 9.5
	return Vector3(p.x, r.y + (10.5 if Sim.blocked(r.pos, p, 0.3) and r.y < 1.0 else 4.4), p.y)


## Behind the robot and over its head, closer when a wall stands there. Puts the camera at once: the view must
## turn with the thumb.
func _behind(r: Sim.Robot, dt: float) -> void:
	var f := Sim.dir(yaw)
	var at := Vector3(r.pos.x, r.y, r.pos.y)
	_eye = at if _cut else at + (_eye - at) * exp(-dt * 13.0)
	var pos := Vector2(_eye.x, _eye.z)
	var high := _eye.y + r.top + 3.1
	var back := 5.0 + r.top * 0.5
	var free := 1.0
	var to := pos - f * (back + 0.5)
	for i in Sim.walls.size():
		var t := Sim.enters(pos, to, Sim.walls[i].grow(0.35))
		if t < free and Sim.height(i) + 0.3 > lerpf(_eye.y + r.top, high, t):
			free = t
	_near = minf(_near, free) if free < _near else move_toward(_near, free, dt * 1.5)
	back *= maxf(_near, 0.25)
	high += (1.0 - _near) * 1.6
	_from = Vector3(pos.x - f.x * back, high, pos.y - f.y * back)
	_look = Vector3(pos.x + f.x * 14.0, 2.4 + _eye.y * 0.85, pos.y + f.y * 14.0)
	for i in views.size():
		if i != r.id and not sim.robots[i].out:
			views[i].visible = Vector2(_from.x, _from.z).distance_to(sim.robots[i].pos) > sim.robots[i].r + 1.3


func _camera(dt: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var look: Vector3
	var from: Vector3
	var speed := 5.0
	cam.fov = 42.0
	if in_fight and sim:
		var r := sim.robots[watched()]
		cam.fov = 58.0
		if sim.over and _over > 0.9 and sim.winner >= 0:
			# comes round to the face of the winner
			look = Vector3(r.pos.x, r.y + 2.0, r.pos.y)
			from = _clear_view(r)
			speed = 3.0
			# nobody between the camera and the winner
			for i in views.size():
				var p := sim.robots[i].pos
				var near := Geometry2D.get_closest_point_to_segment(p, Vector2(from.x, from.z), r.pos)
				views[i].visible = i == r.id or sim.robots[i].out or near.distance_to(p) > 2.4
		else:
			if r.id != 0:
				yaw = lerp_angle(yaw, r.torso, 1.0 - exp(-dt * 3.0))
			_behind(r, dt)
			look = _look
			from = _from
	else:
		# the robot stands in the free space left of the panel
		var h := 2.6
		if views.size() > 0:
			var b := views[0].build
			h = (Parts.base_height(b) + (float(Parts.CORPS[b.corps].hauteur) if b.corps != "" else 1.4)) * 0.62 + 0.3
		var dist := 11.4
		var half := dist * tan(deg_to_rad(cam.fov / 2)) * aspect
		var shift := half * (580.0 / size.x)
		look = Vector3(shift, h - 0.55, 0)
		from = Vector3(shift, h + 2.2, dist)
	var k := 1.0 if _cut else 1.0 - exp(-dt * speed)
	_cut = false
	_look = _look.lerp(look, k)
	_from = _from.lerp(from, k)
	var j := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.11), 0) * shake * 0.35
	cam.position = _from + j
	cam.look_at(_look + j)
	_sky.position = cam.position
