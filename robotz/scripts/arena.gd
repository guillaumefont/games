class_name Arena
extends Node3D
## The 3D world: arena, light, camera, the robots and everything that flies. It shows a Sim, it never decides.

const PUFFS := 72
const STREAKS := 24
const FLASH := {"fusil": 0.28, "pistolet": 0.22, "minigun": 0.22, "mitraillette": 0.24, "roquettes": 0.5, "canon": 0.8}
const LASER := Color(0.35, 0.95, 1.0)
const LEAD := Color(0.66, 0.65, 0.66)   # Guillaume wants shots in their real colour: grey bullets, grey rockets
const SKY := Color("1b2745")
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
var _marker: MeshInstance3D
var _aim_line: MeshInstance3D
var aiming := false          # the player holds the aim stick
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
var _crowd := []
var _cheer := 0.0            # the crowd jumps
var _wreck := []             # destroyed robots with parts still to blow up, last ones first
var _over := 0.0
var _ahead := Vector2.ZERO
var _puffs := []
var _next_puff := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c3d2ea")
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = SKY
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color(1, 0.95, 0.88)
	sun.light_energy = 0.68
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
	_make_aim_line()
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
	_slab(110, 1, -1.2, Color("1c2844"), 32)
	_slab(Sim.ARENA + 1.6, 1.4, -0.02, Color("2b3956"))
	_floor()
	_stands()
	# greyer than the robots, which must be the brightest things on the floor
	var shared := RobotView.paint()
	shared.albedo_color = Color(0.6, 0.67, 0.8)
	var at := []
	for p in Sim.PILLARS:
		at.append(Transform3D(Basis.IDENTITY, Vector3(p.x, 0, p.y)))
	_many("pilier", at, shared)
	at = []
	var count := roundi(30.0 * (Sim.ARENA + 0.75) / 14.75)
	for i in count:
		var a := TAU * i / count
		# the walls in front of the camera would hide the robots
		var b := Basis(Vector3.UP, a + PI).scaled_local(Vector3(1, 0.45 if cos(a) > 0.35 else 1.0, 1))
		at.append(Transform3D(b, Vector3(sin(a), 0, cos(a)) * (Sim.ARENA + 0.75)))
	_many("mur", at, shared)
	_stand = Node3D.new()
	add_child(_stand)


## The same model in many places, in one draw call for each of its materials.
func _many(id: String, at: Array, paint: StandardMaterial3D) -> void:
	var one := RobotView.piece(id, self, Vector3.ZERO, paint)
	var mesh: ArrayMesh = one.mesh.duplicate()
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, one.get_surface_override_material(i))
	one.free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)


## A flat ring of floor whose texture goes round it `turns` times.
func _floor_ring(r0: float, r1: float, turns: int, tex: Texture2D, high := 1.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 128
	for i in seg:
		for q in [[r0, 0], [r1, 0], [r0, 1], [r0, 1], [r1, 0], [r1, 1]]:
			var k: float = float(i + q[1]) / seg
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(k * turns, 0.0 if q[0] == r0 else high))
			st.add_vertex(Vector3(sin(TAU * k), 0, cos(TAU * k)) * q[0])
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	st.set_material(m)
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


## The floor: a middle disc, rings of plates and a hazard band along the wall. textures/sol.png is one quarter of it (tools/floor.py), mirrored on the other three.
func _floor() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plates := preload("res://textures/plaques.png")
	_floor_ring(13.8, 19.3, 9, plates, 0.5)
	_floor_ring(19.3, 24.8, 12, plates, 0.5)
	_floor_ring(24.8, 30.3, 15, plates, 0.5)
	_floor_ring(30.3, Sim.ARENA - 0.75, 18, plates, 0.5)
	_floor_ring(Sim.ARENA - 0.75, Sim.ARENA + 0.4, 200, preload("res://textures/bande.png"))
	_ring(24.8, 0.07, 0.02, Color("28d6ee"))
	var r := 14.4       # half the side of the texture, in metres
	var seg := 64
	for i in seg:
		for a in [-1.0, TAU * i / seg, TAU * (i + 1) / seg]:
			var v := Vector3.ZERO if a < 0.0 else Vector3(sin(a), 0, cos(a)) * 13.8
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(absf(v.x), absf(v.z)) / r)
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://textures/sol.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.texture_repeat = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	st.set_material(m)
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


## Tiers around the arena, with a crowd that jumps when something breaks, and light masts.
func _stands() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tiers := 5
	var edge := Sim.ARENA + 3.0
	var line := [Vector2(edge, -1.0), Vector2(edge, 0.9)]
	for t in tiers:
		var y := 0.9 + t * 0.85
		line.append(Vector2(edge + 1.5 + t * 1.5, y))
		line.append(Vector2(edge + 1.5 + t * 1.5, y + 0.85))
	var seg := 72
	for i in seg:
		var a := Basis(Vector3.UP, TAU * i / seg)
		var b := Basis(Vector3.UP, TAU * (i + 1) / seg)
		for k in line.size() - 1:
			var p := Vector3(0, line[k].y, line[k].x)
			var q := Vector3(0, line[k + 1].y, line[k + 1].x)
			for v in [a * p, a * q, b * p, b * p, a * q, b * q]:
				st.add_vertex(v)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("34446a")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	st.set_material(m)
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tints := [Color("e8edf6"), Color("ff7a30"), Color("4a6fb0"), Color("9fb2cd"), Color("2fd3ea"), Color("5b6a88")]
	# one spectator: shoulders and a head
	var man := SurfaceTool.new()
	for part in [[Vector3(0.62, 0.6, 0.42), 0.3], [Vector3(0.34, 0.34, 0.34), 0.8]]:
		var bx := BoxMesh.new()
		bx.size = part[0]
		man.append_from(bx, 0, Transform3D(Basis.IDENTITY, Vector3(0, part[1], 0)))
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.vertex_color_is_srgb = true
	bm.roughness = 1.0
	man.set_material(bm)
	var body := man.commit()
	var seats := []
	for t in tiers:
		var r := edge + 0.8 + t * 1.5
		var n_ := int(TAU * r / 1.15)
		for i in n_:
			if rng.randf() < 0.66:
				var a := TAU * i / n_ + rng.randf_range(-0.008, 0.008)
				seats.append(Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * r, 0.9 + t * 0.85, cos(a) * r)))
	for g in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = body
		mm.instance_count = (seats.size() - g + 2) / 3
		for i in mm.instance_count:
			mm.set_instance_transform(i, seats[i * 3 + g])
			mm.set_instance_color(i, tints[rng.randi() % tints.size()].darkened(rng.randf_range(0.15, 0.5)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_crowd.append(mi)
	var lamp := _flat(Color(1.0, 0.97, 0.88))
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color("22304f")
	for i in 10:
		var a := TAU * (i + 0.5) / 10.0
		var mast := Node3D.new()
		mast.position = Vector3(sin(a), 0, cos(a)) * (Sim.ARENA + 12.0)
		mast.rotation.y = a + PI
		add_child(mast)
		for part in [[Vector3(0.5, 12, 0.5), Vector3(0, 5, 0), pole], [Vector3(4.4, 1.9, 0.4), Vector3(0, 11.5, 0), pole],
				[Vector3(1.1, 0.6, 0.1), Vector3(-1.35, 11.95, 0.25), lamp], [Vector3(1.1, 0.6, 0.1), Vector3(0, 11.95, 0.25), lamp], [Vector3(1.1, 0.6, 0.1), Vector3(1.35, 11.95, 0.25), lamp],
				[Vector3(1.1, 0.6, 0.1), Vector3(-1.35, 11.1, 0.25), lamp], [Vector3(1.1, 0.6, 0.1), Vector3(0, 11.1, 0.25), lamp], [Vector3(1.1, 0.6, 0.1), Vector3(1.35, 11.1, 0.25), lamp]]:
			var bx := BoxMesh.new()
			bx.size = part[0]
			bx.material = part[2]
			var mn := MeshInstance3D.new()
			mn.mesh = bx
			mn.position = part[1]
			mn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mast.add_child(mn)


# ---------------------------------------------------------------- workshop

func show_robot(b: Dictionary, dropped := []) -> void:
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
	_debris.clear()
	_marker.visible = false
	_aim_line.visible = false


# ---------------------------------------------------------------- fight

func start(s: Sim) -> void:
	_clear()
	sim = s
	in_fight = true
	_over = 0.0
	_ahead = Vector2.ZERO
	watch = 0
	_wreck.clear()
	for r in s.robots:
		var v := RobotView.new()
		add_child(v)
		v.setup(r.build)
		# the opponents' plates are red, the team mates' blue
		v.armour = Color.WHITE if r.id == 0 else Color(0.55, 0.78, 1.0) if r.team == 0 else Color(0.86, 0.45, 0.4)
		v.ring(Color("22e6ff") if r.id == 0 else Color("3f8cff") if r.team == 0 else Color("ff4a2a"))
		views.append(v)
		v.follow(r, s, 0.001)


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
				var big: bool = not Parts.is_fist(e.arme)
				_puff(e.pos, 0.7 if big else 0.45, Color(0.95, 0.95, 0.93), 0.1)
				_quake(e.pos, 0.3 if big else 0.14)
			"poing":
				views[e.robot].kick(e.w)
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
			"mort":
				_cheer = maxf(_cheer, 1.6)
				_blow_up(e.robot)
			"fin":
				_cheer = 3.0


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
	_quake(at, 0.16 * size)


## Shakes the screen, less for what happens far from where it looks.
func _quake(at: Vector3, k: float) -> void:
	shake = maxf(shake, k * clampf(1.4 - _look.distance_to(at) / 16.0, 0.0, 1.0))


func _process(dt: float) -> void:
	shake = maxf(0.0, shake - dt * 1.2)
	_cheer = maxf(0.0, _cheer - dt)
	for i in _crowd.size():
		var beat := Time.get_ticks_msec() * (0.0105 + 0.001 * i) + i * 2.1
		_crowd[i].position.y = absf(sin(beat)) * (0.06 + 0.5 * minf(1.0, _cheer))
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
	_hold_beams(smoke)
	# smoke from robots in a bad way, but none in front of the last close view
	if smoke and not sim.over:
		for r in sim.robots:
			if not r.out and r.life() < 0.35 and fmod(sim.time, 0.3) < 0.08:
				_puff(r.heart() + Vector3(0, 0.8, 0), 0.4, Color(SMOKE, 0.5), 0.9)
	_marker.visible = false
	_aim_line.visible = false
	var me := sim.robots[0]
	if sim.over or me.out:
		return
	var reach := 0.0
	for i in me.weapons.size():
		var w := me.weapons[i]
		if (me.fire and not me.chosen >> i & 1):
			continue
		reach = maxf(reach, Parts.spec(w.type).portee)
		if w.foe >= 0 and not _marker.visible:
			_marker.visible = true
			var e := sim.robots[w.foe]
			_marker.position = e.heart()
			_marker.scale = Vector3.ONE * (1.0 + 0.08 * sin(sim.time * 12.0))
	if aiming and reach > 0.0:
		_aim_line.visible = true
		_aim_line.position = Vector3(me.pos.x, 0.06, me.pos.y)
		_aim_line.rotation.y = me.torso
		_aim_line.scale = Vector3(1, 1, me.r + reach)
		_aim_line.material_override.albedo_color = Color("ff6a1f") if me.fire else Color("22e6ff")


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


## The way the player aims, on the ground: a strip that fades out at the end of the reach.
func _make_aim_line() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in [[-0.09, 0.0, 0.0], [0.09, 0.0, 0.0], [-0.22, 1.0, 0.7], [-0.22, 1.0, 0.7], [0.09, 0.0, 0.0], [0.22, 1.0, 0.7]]:
		st.set_color(Color(1, 1, 1, 0.55 - q[2] * 0.55))
		st.add_vertex(Vector3(q[0], 0, q[1]))
	_aim_line = MeshInstance3D.new()
	_aim_line.mesh = st.commit()
	var m := _flat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aim_line.material_override = m
	_aim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_line.visible = false
	add_child(_aim_line)


## Where the last view of the winner is taken from: 9.5 m away, or nearer the middle when that is outside
## the arena, and above a pillar rather than in it.
func _clear_view(at: Vector2, turn: float) -> Vector3:
	var p := at + Vector2(sin(turn), cos(turn)) * 9.5
	p = p.limit_length(Sim.ARENA - 1.0)
	var up := 5.0
	for q in Sim.PILLARS:
		var c := Geometry2D.get_closest_point_to_segment(q, at, p)
		up = maxf(up, lerpf(8.0, 5.0, clampf(c.distance_to(q) - Sim.PILLAR_R, 0.0, 1.5) / 1.5))
	return Vector3(p.x, up, p.y)


func _camera(dt: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var look: Vector3
	var from: Vector3
	if in_fight and sim:
		var r := sim.robots[watched()]
		# looks ahead, where the robot aims or shoots
		var ahead := r.aim.limit_length(1.0) * 4.5 if r.aim.length() > 0.1 else r.vel * 0.5
		_ahead = _ahead.lerp(ahead, 1.0 - exp(-dt * 2.5))
		var mid := r.pos + _ahead
		var dist := 28.0
		# a little above the middle, so the far robot stays below the health bars
		if sim.over and _over > 0.9 and sim.winner >= 0:
			# comes closer to the winner and turns round it
			var w := r
			var turn := w.torso - 0.35 + 0.3 * (_over - 0.9)   # its face first
			_look = _look.lerp(Vector3(w.pos.x, 2.0, w.pos.y), 1.0 - exp(-dt * 3.0))
			_from = _from.lerp(_clear_view(w.pos, turn), 1.0 - exp(-dt * 3.0))
			cam.position = _from
			cam.look_at(_look)
			return
		# and a little to the right: the buttons cover that side
		look = Vector3(mid.x + 2.0, 1.2, mid.y + dist * 0.02)
		from = look + Vector3(0, 0.8, 0.62).normalized() * dist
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
	var k := 1.0 - exp(-dt * 5.0)
	_look = _look.lerp(look, k)
	_from = _from.lerp(from, k)
	var j := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.11), 0) * shake * 0.5
	cam.position = _from + j
	cam.look_at(_look + j)
