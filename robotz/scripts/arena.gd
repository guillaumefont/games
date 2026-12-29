class_name Arena
extends Node3D
## The 3D world: arena, light, camera, the robots and everything that flies. It shows a Sim, it never decides.

const PUFFS := 72
const STREAKS := 24
const FLASH := {"fusil": 0.28, "pistolet": 0.22, "minigun": 0.22, "boulons": 0.6, "roquettes": 0.5, "canon": 0.8}
const LASER := Color(0.35, 0.95, 1.0)
const SMOKE := Color(0.25, 0.27, 0.32)

var cam: Camera3D
var views: Array[RobotView] = []
var sim: Sim
var shake := 0.0
var in_fight := false
var spin := 0.4              # workshop: angle of the robot, dragged by the player
var _shots := {}
var _debris := []
var _marker: MeshInstance3D
var _fx: Node3D
var _stand: Node3D
var _look := Vector3(0, 2, 0)
var _from := Vector3(0, 4, 9)
var _shot_meshes := {}
var _streaks := []
var _next_streak := 0
var _streak_mesh: CylinderMesh
var _beams := {}             # held beams: "robot/weapon" -> [glow, core]
var _smoke_t := 0.0
var _puffs := []
var _next_puff := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fa3bd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c3d2ea")
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Color("8fa3bd")
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color(1, 0.95, 0.88)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.shadow_blur = 1.4
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 42
	add_child(cam)
	_ground()
	_fx = Node3D.new()
	add_child(_fx)
	_make_puffs()
	_make_streaks()
	_marker = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.9, 1.9)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _reticle()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	q.material = m
	_marker.mesh = q
	_marker.visible = false
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)
	_shot_meshes = {"fusil": _pill(0.09, 0.7, Color(1.0, 0.85, 0.35)), "minigun": _pill(0.06, 0.6, Color(1.0, 0.72, 0.25)),
		"pistolet": _pill(0.07, 1.5, LASER), "boulons": _pill(0.1, 0.24, Color(0.92, 0.94, 1.0)), "canon": _pill(0.3, 0.6, Color(0.16, 0.18, 0.24))}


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


static func _reticle() -> Texture2D:
	var img := Image.create(96, 96, true, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var p := Vector2(x - 47.5, y - 47.5)
			var d := p.length()
			var a := clampf(2.8 - absf(d - 36.0), 0.0, 1.0)
			if absf(p.x) > 14 and absf(p.y) > 14:
				a = 0.0
			a = maxf(a, clampf(5.0 - d, 0.0, 1.0))
			var edge := clampf(5.5 - absf(d - 36.0), 0.0, 1.0) if absf(p.x) <= 17 or absf(p.y) <= 17 else 0.0
			edge = maxf(edge, clampf(8.0 - d, 0.0, 1.0))
			img.set_pixel(x, y, Color(Ui.NAVY.lerp(Color.WHITE, a), maxf(a, edge * 0.85)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _slab(r: float, h: float, y: float, c: Color, seg := 48) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.85
	m.material = mat
	n.mesh = m
	n.position.y = y - h / 2
	add_child(n)
	return n


func _ring(r: float, w: float, y: float, c: Color) -> void:
	var n := MeshInstance3D.new()
	var m := TorusMesh.new()
	m.inner_radius = r - w
	m.outer_radius = r + w
	m.rings = 64
	m.ring_segments = 4
	m.material = _flat(c)
	n.mesh = m
	n.scale.y = 0.15
	n.position.y = y
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


func _ground() -> void:
	_slab(70, 1, -1.2, Color("7286a3"), 32)
	_slab(Sim.ARENA + 1.6, 1.4, -0.02, Color("4b5a75"))
	_slab(Sim.ARENA + 0.4, 0.5, 0.0, Color("7f91ad"))
	_ring(4.0, 0.05, 0.01, Color("9fb2cd"))
	_ring(9.4, 0.04, 0.01, Color("93a7c4"))
	_ring(Sim.ARENA - 0.2, 0.07, 0.02, Color("22c4dd"))
	# joints between the floor plates
	var bars := MultiMesh.new()
	bars.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.01, 9.2)
	box.material = _flat(Color("93a7c4"))
	bars.mesh = box
	bars.instance_count = 12
	for i in 12:
		var a := TAU * i / 12.0 + PI / 12
		bars.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * 8.9 + Vector3(0, 0.005, 0)))
	var bn := MultiMeshInstance3D.new()
	bn.multimesh = bars
	bn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bn)
	var shared := RobotView.paint()
	for p in Sim.PILLARS:
		RobotView.piece("pilier", self, Vector3(p.x, 0, p.y), shared)
	var count := 30
	for i in count:
		var a := TAU * i / count
		var w := RobotView.piece("mur", self, Vector3(sin(a), 0, cos(a)) * (Sim.ARENA + 0.75), shared)
		w.rotation.y = a + PI
		# the walls in front of the camera would hide the robots
		if cos(a) > 0.35:
			w.scale.y = 0.45
	_stand = Node3D.new()
	add_child(_stand)


# ---------------------------------------------------------------- workshop

func show_robot(b: Dictionary, dropped := []) -> void:
	in_fight = false
	sim = null
	_clear()
	var v := RobotView.new()
	add_child(v)
	v.setup(b)
	views.append(v)
	for i in dropped.size():
		v.drop_in(dropped[i], i * 0.12)


func _clear() -> void:
	for v in views:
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
	_debris.clear()
	_marker.visible = false


# ---------------------------------------------------------------- fight

func start(s: Sim) -> void:
	_clear()
	sim = s
	in_fight = true
	for r in s.robots:
		var v := RobotView.new()
		add_child(v)
		v.setup(r.build)
		if views.size() == 1:
			v.armour = Color(0.86, 0.45, 0.4)   # the opponent's plates are red
		v.ring(Color("22e6ff") if views.is_empty() else Color("ff4a2a"))
		views.append(v)
		v.follow(r, r, 0.001)


## Shows the events of the last steps; Game plays the sounds from the same list.
func play(events: Array) -> void:
	for e in events:
		match e.t:
			"tir":
				views[e.robot].kick(e.w)
				var flash: float = FLASH[e.arme]
				_puff(e.pos + e.dir * (0.5 + flash), flash, LASER if e.arme == "pistolet" else Color(1, 0.8, 0.35), 0.08)
				if e.arme == "canon":
					shake = maxf(shake, 0.22)
					for i in 3:
						_puff(e.pos + e.dir * (1.0 + i * 0.4), 0.35, Color(0.85, 0.87, 0.92, 0.6), 0.5)
			"frappe":
				views[e.robot].kick(e.w)
				_puff(e.pos, 0.7, Color(1, 0.95, 0.75), 0.1)
				shake = maxf(shake, 0.3)
			"eclair":
				views[e.robot].kick(e.w)
				_bolt(e.pos, e.fin)
			"perce":
				views[e.robot].kick(e.w)
				_streak(e.pos, e.fin, 0.16, Color(0.75, 1.0, 1.0), 0.18)
				_streak(e.pos, e.fin, 0.4, Color(LASER, 0.45), 0.45)
				_puff(e.pos, 0.7, LASER, 0.12)
				_puff(e.fin, 0.8, LASER, 0.2)
				shake = maxf(shake, 0.4)
			"rayon":
				views[e.robot].kick(e.w)
			"touche":
				views[e.robot].hit(e.piece)
			"impact":
				if e.arme == "roquettes":
					_explosion(e.pos, 1.7)
				elif e.arme == "canon":
					_explosion(e.pos, 0.9)
				elif e.touche:
					_puff(e.pos, 0.25, Color(1, 0.9, 0.6), 0.1)
				else:
					_puff(e.pos, 0.2, Color(0.8, 0.85, 0.9), 0.15)
			"casse":
				_break(e.robot, e.piece)
			"chute":
				shake = 0.45
				for i in 6:
					var a := TAU * i / 6.0
					_puff(views[e.robot].position + Vector3(sin(a) * 1.5, 0.3, cos(a) * 1.5), 0.6, Color(0.75, 0.8, 0.87), 0.5)


func _break(who: int, i: int) -> void:
	var nodes := views[who].detach(i, _fx)
	for n in nodes:
		var out: Vector3 = n.global_position - views[who].position
		out.y = 0
		_debris.append({"node": n, "vel": out.normalized() * 3.5 + Vector3(0, 6.5, 0), "rot": Vector3(3.1, 1.3, -2.4), "up": true})
		_explosion(n.global_position, 1.0)
	shake = maxf(shake, 0.3)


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
	for i in 2:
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
				var from: Vector3 = views[i].weapons[wi].node.global_transform * Vector3(0, 0.55, 1.3)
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
	shake = maxf(shake, 0.16 * size)


func _process(dt: float) -> void:
	shake = maxf(0.0, shake - dt * 1.2)
	if in_fight and sim:
		_fight(dt)
	elif views.size() > 0:
		views[0].rotation.y = spin
	_camera(dt)


func _fight(dt: float) -> void:
	for i in 2:
		views[i].follow(sim.robots[i], sim.robots[1 - i], dt)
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
				RobotView.piece("roquette", n).scale = Vector3.ONE * 1.6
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
	for d in _debris:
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
	_hold_beams(smoke)
	# smoke from robots in a bad way
	if smoke:
		for r in sim.robots:
			if r.body().hp < r.body().max_hp * 0.35 and fmod(sim.time, 0.3) < 0.08:
				_puff(r.world(r.body()) + Vector3(0, 0.8, 0), 0.4, Color(SMOKE, 0.5), 0.9)
	_marker.visible = false
	if not sim.over:
		for w in sim.robots[0].weapons:
			if w.target >= 0:
				_marker.visible = true
				var e := sim.robots[1]
				_marker.position = e.world(e.parts[w.target])
				_marker.scale = Vector3.ONE * (1.0 + 0.08 * sin(sim.time * 12.0))
				break


func _camera(dt: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var look: Vector3
	var from: Vector3
	if in_fight and sim:
		var a := sim.robots[0].pos
		var b := sim.robots[1].pos
		var mid := a.lerp(b, 0.45)
		var d := (a - b).abs()
		var need := maxf(d.x / aspect * 1.25, d.y * 1.15)
		var dist := clampf(13.5 + need * 0.95, 17.0, 32.0)
		# a little above the middle, so the far robot stays below the health bars
		look = Vector3(mid.x, 1.2, mid.y - dist * 0.055)
		from = look + Vector3(0, 0.8, 0.62).normalized() * dist
	else:
		# the robot stands in the free space left of the panel
		var h := 2.6
		if views.size() > 0:
			h = (Parts.BAS[views[0].build.bas].hauteur + Parts.CORPS[views[0].build.corps].hauteur) * 0.62 + 0.5
		var dist := 10.5
		var half := dist * tan(deg_to_rad(cam.fov / 2)) * aspect
		var shift := half * (580.0 / size.x)
		look = Vector3(shift, h, 0)
		from = Vector3(shift, h + 3.0, dist)
	var k := 1.0 - exp(-dt * 5.0)
	_look = _look.lerp(look, k)
	_from = _from.lerp(from, k)
	var j := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.11), 0) * shake * 0.5
	cam.position = _from + j
	cam.look_at(_look + j)
