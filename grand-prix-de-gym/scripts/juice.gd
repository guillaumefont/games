class_name Juice
extends Node3D
## What makes a good move feel good: slow motion and a closer camera at the top of the beautiful
## ones, ribbons behind her feet, stars, a puff of chalk on landings, and the crowd (jumps, photo flashes,
## applause, a cheer, an "oh" when she falls). It only watches the routine (GymEvent) and never
## changes its rules or its score. Guillaume, 2027-01-01.

const SLOW := 0.38                  ## game speed at the top of a beautiful move
const SLOW_MAX := 0.8               ## real seconds of slow motion per move, at most
const SLOW_FROM := 0.25             ## the part of the move that is slowed
const SLOW_TO := 0.72
const TRAIL := 18                   ## points in a ribbon
const STREAK_WORDS := [3, 5, 8]     ## clean moves in a row that get a word

var arena: Arena
var gymnast: Gymnast
var hud: Hud
var sounds := CrowdSounds.new()

var ev: GymEvent
var hype := 0.0                     ## how excited the crowd is, 0..1
var streak := 0
var zoom := 0.0                     ## 0..1: the camera comes closer
var shake := 0.0
var beautiful := false              ## the move in the air now is one of the beautiful ones
var slow_used := 0.0
var _idx := 0
var _e := 10.0
var _k := -1.0
var _done := false
var _phase := ""
var _clock := 0.0
var _flash_in := 0.0
var _stars: Array[CPUParticles3D] = []
var _next_star := 0
var _confetti: CPUParticles3D
var _puff: CPUParticles3D
var _flashes: Array[Dictionary] = []    ## {node, life}
var _pts: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _ribbon := ImmediateMesh.new()
var _ribbon_mat: StandardMaterial3D


func _ready() -> void:
	add_child(sounds)
	var star := _star_texture()
	for _i in 3:
		_stars.append(_particles(star, 0.16, 0.8, Vector3(0, -2.5, 0), ["#ffd23f", "#ffffff", "#ff8fc0"]))
	_confetti = _particles(null, 0.07, 2.6, Vector3(0, -1.6, 0), ["#ff4f9a", "#ffb81c", "#3b82f6", "#14b8a6", "#ffffff", "#8b5cf6"])
	_confetti.amount = 90
	_confetti.direction = Vector3.UP
	_confetti.spread = 60.0
	_confetti.initial_velocity_min = 1.5
	_confetti.initial_velocity_max = 3.6
	_confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_confetti.emission_box_extents = Vector3(1.1, 0.1, 0.4)
	# chalk: spreads flat around her feet
	_puff = _particles(_dot_texture(), 0.2, 0.5, Vector3(0, 0.15, 0), ["#ffffff"])
	_puff.amount = 18
	_puff.direction = Vector3.RIGHT
	_puff.flatness = 1.0
	_puff.initial_velocity_min = 0.5
	_puff.initial_velocity_max = 1.2
	for _i in 8:
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.9)
		var m := Arena.unshaded(Color(1, 1, 1, 0.95))
		m.albedo_texture = star
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.disable_fog = true
		var n := Gymnast.put(q, m, self)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		_flashes.append({"node": n, "life": 0.0})
	_ribbon_mat = Arena.unshaded(Color(1, 1, 1, 0.5))
	_ribbon_mat.vertex_color_use_as_albedo = true
	var r := MeshInstance3D.new()
	r.mesh = _ribbon
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(r)


func _particles(tex: Texture2D, size: float, life: float, grav: Vector3, colors: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := Arena.unshaded(Color(1, 1, 1, 0.99))
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	p.mesh = q
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 20
	p.lifetime = life
	p.gravity = grav
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.4
	p.angle_max = 180.0
	p.angular_velocity_min = -220.0
	p.angular_velocity_max = 220.0
	var pick := Gradient.new()
	pick.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	pick.offsets = PackedFloat32Array(range(colors.size()).map(func(i: int) -> float: return float(i) / colors.size()))
	pick.colors = PackedColorArray(colors.map(func(c: String) -> Color: return Color(c)))
	p.color_initial_ramp = pick
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static func _star_texture() -> ImageTexture:
	var n := 48
	var poly := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		poly.append(Vector2(cos(a), sin(a)) * (n * (0.48 if i % 2 == 0 else 0.22)) + Vector2(n, n) / 2.0)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly) else 0.0))
	return ImageTexture.create_from_image(img)


static func _dot_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, 0.55 * clampf(1.0 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Called when a routine starts (or with null when leaving for the menu).
func start(e: GymEvent) -> void:
	ev = e
	hype = 0.0
	streak = 0
	zoom = 0.0
	shake = 0.0
	beautiful = false
	slow_used = 0.0
	_idx = 0
	_e = e.e_score if e != null else 10.0
	_k = -1.0
	_done = false
	_phase = ""
	sounds.hush()
	_confetti.emitting = false


## The moves worth slowing down for: the hardest of the routine and its last one. In the vault only
## the last figure, so the flight keeps its pace.
static func is_beautiful(e: GymEvent, i: int) -> bool:
	if i < 0 or i >= e.cards.size():
		return false
	var top := 0.0
	var last := -1
	for j in e.cards.size():
		if float(e.cards[j].get("val", 0.0)) > 0.0:
			top = maxf(top, float(e.cards[j].val))
			last = j
	return i == last or (not e is VaultEvent and float(e.cards[i].get("val", 0.0)) >= top)


## The game speed wanted for the beauty of it (1 = normal).
func speed() -> float:
	if ev == null or not beautiful or not ev.can_slow() or slow_used >= SLOW_MAX:
		return 1.0
	var k := ev.air_k()
	return SLOW if k >= SLOW_FROM and k <= SLOW_TO else 1.0


## Each frame of a routine, after the routine's own update. dt is real time.
func watch(dt: float) -> void:
	if ev == null:
		return
	var at := gymnast.pelvis_pos()
	var lost := ev.e_score < _e - 0.001
	_e = ev.e_score
	while _idx < ev.cards.size() and _idx < ev.idx:
		var cd: Dictionary = ev.cards[_idx]
		if cd.done and not cd.missed:
			_move_done(_idx, not lost, at)
		_idx += 1
	if lost:
		streak = 0
		hype *= 0.5

	var k := ev.air_k()
	if speed() < 1.0:
		slow_used += dt
	var landed := ev.free and ev.phase == "landed" and _phase != "landed"
	_phase = ev.phase
	if ev.free and k >= 0.0 and (_k < 0.0 or k < _k):
		_free_move(at)
	if landed:
		puff(_feet(), 1.0)
		shake = 0.5
		sounds.play("land")
		sounds.play("applause", 0.5)
		excite(0.7)
	if k < 0.0 and _k >= 0.0:
		if not (landed or ev is VaultEvent or ev.fell or ev.is_done()):
			# back on the floor, the beam or the other bar
			puff(at if ev is BarsEvent else _feet(), 0.6)
			sounds.play("land", 0.35, 1.25)
		beautiful = false
	_k = k
	if ev.is_done() and not _done:
		_done = true
		_routine_done()


func _move_done(i: int, clean: bool, at: Vector3) -> void:
	slow_used = 0.0
	beautiful = clean and is_beautiful(ev, i)
	if ev.air_k() >= 0.0:
		sounds.play("whoosh", 0.9 if beautiful else 0.55, 1.0 if beautiful else 1.2)
	if not clean:
		return
	streak += 1
	var big := beautiful or streak in STREAK_WORDS
	excite(0.75 if big else 0.35)
	stars(at, 26 if big else 12)
	sounds.play("applause" if big else "clap", 0.55 if big else 0.6, randf_range(0.95, 1.05))
	if big:
		sounds.play("sparkle")
	if streak in STREAK_WORDS:
		hud.say("%d de suite !" % streak, Color("#8fd3ff"))


## Free training has no cards: each figure in the air gets its stars, the dismounts and the double
## saltos their slow motion. No streak and no fault there.
func _free_move(at: Vector3) -> void:
	slow_used = 0.0
	var fig: Dictionary = ev.get("anim")
	beautiful = ev.phase == "dismount" or fig.get("type", "") in ["dismount", "double"] or float(fig.get("turns", 1.0)) > 1.0
	stars(at, 26 if beautiful else 12)
	excite(0.6 if beautiful else 0.3)
	sounds.play("whoosh", 0.9 if beautiful else 0.55, 1.0 if beautiful else 1.2)
	sounds.play("clap", 0.4)


func _routine_done() -> void:
	beautiful = false
	if ev.fell or ev.fail != "":
		hype = 0.0
		sounds.play("oh")
		if ev.fell:
			shake = 1.0
			puff(_feet(), 1.0)
		return
	if not ev is FloorEvent:
		puff(_feet(), 1.0)
		shake = 0.5
		sounds.play("land")
	excite(1.0 if ev.e_score >= 8.0 else 0.5)
	sounds.play("applause", 1.0 if ev.e_score >= 8.0 else 0.5)
	if ev.e_score >= 9.999:
		hud.say("Sans faute !", Rules.GOLD)
		sounds.play("cheer")
		confetti(gymnast.pelvis_pos())


## The result: the hall celebrates a medal.
func medal(m: String) -> void:
	if m == "":
		return
	excite(1.0)
	if m == "or" and not _confetti.emitting:
		confetti(gymnast.pelvis_pos())
	sounds.play("cheer", 1.0 if m == "or" else 0.6)


func excite(v: float) -> void:
	hype = maxf(hype, v)


func stars(at: Vector3, n: int) -> void:
	var p := _stars[_next_star]
	_next_star = (_next_star + 1) % _stars.size()
	p.amount = n
	p.position = at
	p.restart()


func puff(at: Vector3, size: float) -> void:
	_puff.position = at + Vector3(0, 0.05, 0)
	_puff.scale_amount_min = size * 0.7
	_puff.scale_amount_max = size * 1.4
	_puff.restart()


func confetti(at: Vector3) -> void:
	_confetti.position = at + Vector3(0, 0.7, 0)
	_confetti.restart()


func _feet() -> Vector3:
	var p := gymnast.pelvis_pos()
	if gymnast.body.visible:
		p.y = gymnast.sole_y()
	return p


## Each frame, whatever the screen: the crowd, the flashes, the ribbons, the camera's easing.
func tick(dt: float, playing: bool, color: Color) -> void:
	_clock += dt
	hype = maxf(0.0, hype - dt * 0.38)
	arena.set_crowd(hype, _clock)
	_tick_flashes(dt)
	var want := 1.0 if playing and beautiful and ev != null and ev.air_k() >= 0.0 else 0.0
	zoom = lerpf(zoom, want, 1.0 - exp(-dt * (7.0 if want > 0.0 else 3.5)))
	shake = maxf(0.0, shake - dt * 3.0)
	_tick_ribbons(want > 0.0, color)


## After the game placed its camera: a little closer in a beautiful move, a small shake on landings.
func move_camera(cam: Camera3D) -> void:
	cam.fov *= 1.0 - 0.14 * zoom
	cam.v_offset += sin(_clock * 55.0) * 0.035 * shake * shake
	cam.h_offset = sin(_clock * 43.0) * 0.015 * shake * shake


func _tick_flashes(dt: float) -> void:
	_flash_in -= dt
	var fire := hype > 0.45 and _flash_in <= 0.0
	for f: Dictionary in _flashes:
		f.life -= dt
		if f.life <= 0.0 and fire:
			fire = false
			_flash_in = lerpf(0.3, 0.07, hype)
			f.life = 0.12
			f.node.position = arena.seats[randi() % arena.seats.size()] + Vector3(0, 0.2, 0.3)
		f.node.visible = f.life > 0.0
		f.node.scale = Vector3.ONE * clampf(f.life / 0.12, 0.2, 1.0)


func _tick_ribbons(on: bool, color: Color) -> void:
	var any := false
	for i in 2:
		if on and gymnast.body.visible:
			_pts[i].append((gymnast.marks.ftL if i == 0 else gymnast.marks.ftR).global_position)
			if _pts[i].size() > TRAIL:
				_pts[i].remove_at(0)
		elif not _pts[i].is_empty():
			_pts[i].remove_at(0)
		any = any or _pts[i].size() > 2
	_ribbon.clear_surfaces()
	if not any:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for pts: PackedVector3Array in _pts:
		if pts.size() < 3:
			continue
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _ribbon_mat)
		for j in pts.size():
			var along := pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]
			var side := along.cross(cam.global_position - pts[j]).normalized()
			var k := float(j) / (pts.size() - 1)
			_ribbon.surface_set_color(Color(color.lightened(0.35), 0.75 * k))
			_ribbon.surface_add_vertex(pts[j] + side * 0.05 * k)
			_ribbon.surface_set_color(Color(color.lightened(0.35), 0.75 * k))
			_ribbon.surface_add_vertex(pts[j] - side * 0.05 * k)
		_ribbon.surface_end()
