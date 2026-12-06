class_name World
extends Node2D
## The race seen from above: ground, track, scenery, skid marks, dirt, cars, particles, and the
## camera. Units are metres (the camera's zoom makes them pixels). The static track is built
## once as meshes; the skid marks are kept in chunks so only the newest one is redrawn.

const THEMES := {
	"harbour": {"grass": Color("#86b35f"), "grass2": Color("#7aa755"), "road": Color("#4b5058"), "props": [Color("#3f7d3a"), Color("#4f8f45"), Color("#5d9b4c")], "wall": Color("#d8473a"), "sand": Color("#d9c9a0"), "kind": "tree"},
	"pines": {"grass": Color("#73a052"), "grass2": Color("#689649"), "road": Color("#474b52"), "props": [Color("#2f6a3c"), Color("#3a7a45"), Color("#24583a")], "wall": Color("#2e86de"), "sand": Color("#cdbb8f"), "kind": "pine"},
	"desert": {"grass": Color("#dcc38c"), "grass2": Color("#d2b87f"), "road": Color("#5a5652"), "props": [Color("#a7794e"), Color("#8f6a46"), Color("#b88a5a")], "wall": Color("#f39c12"), "sand": Color("#e6d3a3"), "kind": "rock"},
	"snow": {"grass": Color("#eef2f5"), "grass2": Color("#e3e9ee"), "road": Color("#565c66"), "props": [Color("#2c5a45"), Color("#356b52"), Color("#264d3c")], "wall": Color("#c0392b"), "sand": Color("#d5dde4"), "kind": "pine"},
}

const SKID_CHUNK := 400
const SKID_CHUNKS := 18

var track: Sim.Track
var theme: Dictionary
var race: Sim.Race
var bounds := Rect2()
var cam: Camera2D
var cam_mode := "chase"  # "chase": turns with the car; "map": north up
var zoom_mul := 1.0
var shake := 0.0
var kick := 0.0
var focus: Sim.Car  # the car the camera follows
var ghost_pose := Vector3.ZERO  # x, y, heading; z = INF: none
var ghost_on := false

var _ground: Node2D
var _skid_nodes: Array[SkidChunk] = []
var _skid_cur := 0
var _dirt_node: DirtLayer
var _car_nodes: Array[CarSprite] = []
var _ghost: CarSprite
var _fx: Effects
var _prev_wheels := {}  # car -> PackedVector2Array(left, right)
var _rng := RandomNumberGenerator.new()


func setup(t: Sim.Track) -> void:
	for c in get_children():
		if c != cam:  # the camera is kept: freeing it left the next track without one
			c.queue_free()
	_car_nodes.clear()
	_skid_nodes.clear()
	_prev_wheels.clear()
	track = t
	theme = THEMES.get(t.def.get("theme", "pines"), THEMES.pines)
	_rng.seed = hash(t.def.id)
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for i in t.n:
		minp = minp.min(Vector2(t.x[i], t.y[i]))
		maxp = maxp.max(Vector2(t.x[i], t.y[i]))
	bounds = Rect2(minp, maxp - minp)
	_ground = Node2D.new()
	add_child(_ground)
	_build_ground()
	for k in SKID_CHUNKS:
		var sk := SkidChunk.new()
		add_child(sk)
		_skid_nodes.append(sk)
	_skid_cur = 0
	_dirt_node = DirtLayer.new()
	_dirt_node.track = t
	add_child(_dirt_node)
	_ghost = CarSprite.new()
	_ghost.ghost = true
	_ghost.visible = false
	add_child(_ghost)
	var props := Props.new()
	props.world = self
	add_child(props)
	_fx = Effects.new()
	add_child(_fx)
	move_child(props, -1)  # canopies over everything on the ground
	if cam == null:
		cam = Camera2D.new()
		cam.ignore_rotation = false
	if cam.get_parent():
		cam.get_parent().remove_child(cam)
	add_child(cam)
	cam.make_current()


func set_race(r: Sim.Race) -> void:
	race = r
	for n in _car_nodes:
		n.queue_free()
	_car_nodes.clear()
	for k in SKID_CHUNKS:
		_skid_nodes[k].clear()
	_fx.parts.clear()
	_prev_wheels.clear()
	for c in r.cars:
		var s := CarSprite.new()
		s.car = c
		add_child(s)
		move_child(s, _fx.get_index())
		_car_nodes.append(s)


# ---------------------------------------------------------------------------------------
# The static track

## Which level the road meshes being built are for: 0 the ground, 1 the bridges (-1 all).
var _layer := -1


func _band_mesh(o1: float, o2: float, color_at: Callable, step := 1) -> MeshInstance2D:
	var t := track
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(0, t.n, step):
		if _layer >= 0 and t.over[i] != _layer:
			continue
		var j := (i + step) % t.n
		var a1 := t.pos(i, o1)
		var a2 := t.pos(i, o2)
		var b1 := t.pos(j, o1)
		var b2 := t.pos(j, o2)
		var col: Color = color_at.call(i)
		if col.a <= 0.0:
			continue
		verts.append_array([a1, a2, b2, a1, b2, b1])
		for k in 6:
			cols.append(col)
	var mi := MeshInstance2D.new()
	if verts.is_empty():
		return mi
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = m
	return mi


func _build_ground() -> void:
	var t := track
	var th := theme
	# grass: a tiled texture with mown stripes and speckle, over the whole map
	var grass := Sprite2D.new()
	grass.texture = _grass_texture()
	grass.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grass.region_enabled = true
	var pad := 260.0
	var r := bounds.grow(pad)
	grass.centered = false
	grass.position = r.position
	grass.scale = Vector2(0.25, 0.25)  # 4 texels per metre
	grass.region_rect = Rect2(Vector2.ZERO, r.size * 4.0)
	_ground.add_child(grass)
	var always := func(c: Color) -> Callable: return func(_i): return c
	# the ground level; the bridges are built after, over it
	_layer = 0
	# sand run-off just inside the walls, the tyre walls, the road, kerbs on the bends, edge lines
	for sg in [-1.0, 1.0]:
		_ground.add_child(_band_mesh(sg * (t.wall - 1.6), sg * t.wall, always.call(th.sand)))
		_ground.add_child(_band_mesh(sg * t.wall, sg * (t.wall + 1.5), func(i): return Color("#1f2125") if (i / 1) % 2 == 0 else Color("#3a3d43")))
		_ground.add_child(_band_mesh(sg * (t.wall + 0.55), sg * (t.wall + 0.9), always.call(th.wall)))
	_road_surface(_ground)
	_layer = 1
	if t.over.count(1) > 0:
		_build_bridges()
	_layer = -1
	_ground.add_child(StartLine.new_for(t))
	_ground.add_child(CornerSigns.new_for(t))
	_ground.add_child(Stand.new_for(t, _rng))


## Bridges: a shadow on whatever is below, a concrete deck with railings where the tyre walls
## would be, and the road on top. Cars on a bridge are drawn above it.
func _build_bridges() -> void:
	var t := track
	var always := func(c: Color) -> Callable: return func(_i): return c
	var shadow := Node2D.new()
	shadow.z_index = 1
	shadow.position = Vector2(1.6, 2.4)
	shadow.add_child(_band_mesh(-t.wall - 1.0, t.wall + 1.0, always.call(Color(0, 0, 0, 0.32))))
	add_child(shadow)
	var deck := Node2D.new()
	deck.z_index = 2
	deck.add_child(_band_mesh(-t.wall - 1.0, t.wall + 1.0, always.call(Color("#8d939b"))))
	for sg in [-1.0, 1.0]:
		deck.add_child(_band_mesh(sg * t.wall, sg * (t.wall + 1.0), func(i): return Color("#c9ced4") if (i / 2) % 2 == 0 else Color("#b3b9c1")))
		deck.add_child(_band_mesh(sg * (t.wall + 0.7), sg * (t.wall + 1.0), always.call(Color("#5d636b"))))
	_road_surface(deck)
	add_child(deck)


## The road itself, for the level being built: tarmac, kerbs on the bends, edge lines. No racing
## line is drawn (Guillaume, 2026-12-06: "remove the race line").
func _road_surface(parent: Node2D) -> void:
	var t := track
	var th := theme
	var always := func(c: Color) -> Callable: return func(_i): return c
	parent.add_child(_band_mesh(-t.half, t.half, always.call(th.road)))
	var kerb_on := PackedByteArray()
	kerb_on.resize(t.n)
	for i in t.n:
		var m := 0.0
		for k in range(-6, 7):
			m = maxf(m, absf(t.curv[(i + k + t.n) % t.n]))
		kerb_on[i] = 1 if m > 0.012 else 0
	for sg in [-1.0, 1.0]:
		parent.add_child(_kerb_mesh(sg * t.half, sg * (t.half + 1.4), kerb_on))
		parent.add_child(_band_mesh(sg * (t.half - 0.6), sg * (t.half - 0.3), always.call(Color(1, 1, 1, 0.75))))


## Kerbs: red and white stripes all the same length, measured along the kerb itself (so they
## don't stretch on the outside of a bend and squash on the inside; Guillaume, 2026-12-06).
const KERB_STRIPE := 2.2
func _kerb_mesh(o1: float, o2: float, kerb_on: PackedByteArray) -> MeshInstance2D:
	var t := track
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var om := (o1 + o2) / 2.0
	var run := 0.0  # metres along this run of kerb
	for i in t.n:
		var j := (i + 1) % t.n
		if kerb_on[i] == 0 or (_layer >= 0 and t.over[i] != _layer):
			run = 0.0
			continue
		var seg := t.pos(i, om).distance_to(t.pos(j, om))
		if seg <= 0.0001:
			continue
		var f0 := 0.0
		while f0 < 1.0:
			var stripe := floori(run / KERB_STRIPE + 1e-6)
			var left := maxf(0.05, (stripe + 1) * KERB_STRIPE - run)  # metres to the end of this stripe
			var f1 := minf(1.0, f0 + left / seg)
			var a1 := t.pos(i, o1).lerp(t.pos(j, o1), f0)
			var a2 := t.pos(i, o2).lerp(t.pos(j, o2), f0)
			var b1 := t.pos(i, o1).lerp(t.pos(j, o1), f1)
			var b2 := t.pos(i, o2).lerp(t.pos(j, o2), f1)
			verts.append_array([a1, a2, b2, a1, b2, b1])
			var col := Color("#f2f0ea") if stripe % 2 == 0 else Color("#d63a2f")
			for k in 6:
				cols.append(col)
			run += (f1 - f0) * seg
			f0 = f1
	var mi := MeshInstance2D.new()
	if verts.is_empty():
		return mi
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = m
	return mi


func _grass_texture() -> ImageTexture:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(theme.grass)
	if theme.kind != "rock":
		for x in s:
			if (x / 32) % 2 == 1:
				for y in s:
					img.set_pixel(x, y, theme.grass2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for n in 900:
		var c: Color = Color(0, 0, 0, 0.06) if rng.randf() < 0.5 else Color(1, 1, 1, 0.07)
		var cx := rng.randi_range(0, s - 1)
		var cy := rng.randi_range(0, s - 1)
		var rad := rng.randi_range(1, 3)
		for dx in range(-rad, rad + 1):
			for dy in range(-rad, rad + 1):
				if dx * dx + dy * dy <= rad * rad:
					var px := (cx + dx + s) % s
					var py := (cy + dy + s) % s
					img.set_pixel(px, py, img.get_pixel(px, py).blend(c))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------------------
# Per frame: effects from the simulation, then the camera

func tick_effects(dt: float) -> void:
	if race == null:
		return
	for c in race.cars:
		var ch := cos(c.h)
		var sh := sin(c.h)
		var rear := Vector2(c.x - ch * 1.3, c.y - sh * 1.3)
		var side := Vector2(-sh, ch) * 0.78
		var wl := rear - side
		var wr := rear + side
		var prev: PackedVector2Array = _prev_wheels.get(c, PackedVector2Array())
		if prev.size() == 2 and c.skid > 0.12 and c.surface != "grass" and c.level == 0:
			_add_skid(prev[0], wl, c.skid)
			_add_skid(prev[1], wr, c.skid)
		_prev_wheels[c] = PackedVector2Array([wl, wr])
		var spd := Vector2(c.vx, c.vy)
		if c.skid > 0.35 and _rng.randf() < c.skid * 0.3:
			_fx.puff(wl if _rng.randf() < 0.5 else wr, spd * 0.2, "smoke", 0.8 + c.skid)
		if c.surface == "grass" and spd.length() > 6.0 and _rng.randf() < 0.5:
			_fx.puff(rear, -spd * 0.1 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, "dust", 1.0)
		elif c.grip < 0.8 and spd.length() > 10.0 and _rng.randf() < 0.25:
			_fx.puff(rear, -spd * 0.05, "dust", 0.6)  # dirt kicked up off the road
		if c.draft > 0.3 and c.is_player and _rng.randf() < c.draft * 0.6:
			var p := Vector2(c.x, c.y) + Vector2(ch, sh) * _rng.randf_range(2.0, 10.0) + Vector2(-sh, ch) * _rng.randf_range(-2.5, 2.5)
			_fx.puff(p, -spd * 0.6, "streak", 1.0)
		if c.hit > 0.15:
			for k in int(6 * c.hit):
				_fx.puff(Vector2(c.x, c.y) + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 14.0, "spark", 1.0)
			if c == focus and c.hit > 0.3:
				shake = maxf(shake, (c.hit - 0.3) * 0.5)  # a short, small bump on a real knock
		c.hit = 0.0  # consumed: one burst per knock (it was never cleared, so the shake never stopped)
	_fx.step(dt)
	if track.dirt_version != _dirt_node.version:
		_dirt_node.version = track.dirt_version
		_dirt_node.queue_redraw()
	_dirt_node.fade_t += dt
	if _dirt_node.fade_t > 1.0:  # dirt wears away under the tyres: redraw now and then
		_dirt_node.fade_t = 0.0
		_dirt_node.queue_redraw()
	for n in _car_nodes:
		n.sync()
		n.z_index = 3 if n.car.level == 1 else 0
	if ghost_on and ghost_pose.z != INF:
		_ghost.visible = true
		_ghost.position = Vector2(ghost_pose.x, ghost_pose.y)
		_ghost.rotation = ghost_pose.z
	else:
		_ghost.visible = false


func _add_skid(a: Vector2, b: Vector2, alpha: float) -> void:
	var sk := _skid_nodes[_skid_cur]
	if sk.count() >= SKID_CHUNK:
		_skid_cur = (_skid_cur + 1) % SKID_CHUNKS
		sk = _skid_nodes[_skid_cur]
		sk.clear()
	sk.add(a, b, alpha)


func update_camera(dt: float, view: Vector2) -> void:
	if focus == null:
		return
	var p := focus
	var spd := Vector2(p.vx, p.vy).length()
	var chase := cam_mode == "chase"
	# the faster you go the more road you see: the view widens with speed, so a sharp bend after
	# a straight shows up in time. The camera follows only the car (Guillaume, 2026-12-05: a lean
	# toward the road ahead felt weird)
	var span: float = (21.0 + spd * 0.9 + kick * 9.0) * (1.0 if chase else 1.25) * zoom_mul
	span *= 0.8 + 0.2 / maxf(0.5, minf(view.x, view.y) / maxf(view.x, view.y))
	var cur_span: float = minf(view.x, view.y) / cam.zoom.x
	var new_span := cur_span + (span - cur_span) * (1.0 - exp(-dt * 2.0))
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / new_span)
	var dir := atan2(p.vy, p.vx) if spd > 3.0 else p.h
	var tall := new_span * view.y / minf(view.x, view.y)  # the screen's height, in metres
	# portrait: the car sits a little below the middle, clear of the thumb on the wheel
	# (Guillaume, 2026-12-05: at 80% down the thumb hid it); landscape: lower, seeing far ahead
	var portrait := tall > new_span * 1.05
	var la := minf(10.0 + spd * (0.6 if portrait else 0.45), tall * (0.1 if portrait else 0.28)) if chase else minf(1.0, spd / 45.0) * 0.55 * spd
	var target := Vector2(p.x, p.y) + Vector2(cos(dir), sin(dir)) * la
	cam.position = cam.position.lerp(target, 1.0 - exp(-dt * 6.0))
	var want := dir + PI / 2.0 if chase else 0.0
	cam.rotation += Sim.wrap_angle(want - cam.rotation) * (1.0 - exp(-dt * 4.0))
	shake = maxf(0.0, shake - dt * 4.0)
	kick = maxf(0.0, kick - dt * 1.2)
	cam.offset = Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * shake * 1.6 if shake > 0.0 else Vector2.ZERO


func snap_camera() -> void:
	if focus == null:
		return
	cam.position = Vector2(focus.x, focus.y) + Vector2(cos(focus.h), sin(focus.h)) * 18.0
	cam.rotation = focus.h + PI / 2.0 if cam_mode == "chase" else 0.0
	cam.zoom = Vector2.ONE * 12.0


## Attract mode behind the menus: glide along the racing line.
func fly(t_sec: float, dt: float, view: Vector2) -> void:
	var i := int(t_sec * 18.0 / track.ds) % track.n
	cam.position = cam.position.lerp(Vector2(track.lx[i], track.ly[i]), minf(1.0, dt * 1.5))
	cam.rotation = 0.0
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / 90.0)
	_fx.step(dt)


static var _rr_cache := {}


## The outline of a rounded rectangle, as a polygon (cached: cars all share a few shapes).
static func round_rect_points(r: Rect2, rad: float) -> PackedVector2Array:
	var key := [r, rad]
	if _rr_cache.has(key):
		return _rr_cache[key]
	var pts := PackedVector2Array()
	var corners := [[r.end.x - rad, r.position.y + rad, -PI / 2], [r.end.x - rad, r.end.y - rad, 0.0],
		[r.position.x + rad, r.end.y - rad, PI / 2], [r.position.x + rad, r.position.y + rad, PI]]
	for c in corners:
		for k in 5:
			var a: float = c[2] + k * (PI / 2) / 4.0
			pts.append(Vector2(c[0] + cos(a) * rad, c[1] + sin(a) * rad))
	_rr_cache[key] = pts
	return pts


# ---------------------------------------------------------------------------------------
# Small drawing nodes

class SkidChunk:
	extends Node2D
	var pts := PackedVector2Array()
	var cols := PackedColorArray()

	func count() -> int:
		return pts.size() / 2

	func clear() -> void:
		pts.clear()
		cols.clear()
		queue_redraw()

	func add(a: Vector2, b: Vector2, alpha: float) -> void:
		pts.append(a)
		pts.append(b)
		cols.append(Color(0.11, 0.11, 0.12, 0.12 + alpha * 0.3))
		queue_redraw()

	func _draw() -> void:
		if pts.size() >= 2:
			draw_multiline_colors(pts, cols, 0.42)


class DirtLayer:
	extends Node2D
	var track: Sim.Track
	var version := -1
	var fade_t := 0.0

	func _draw() -> void:
		var t := track
		if t == null:
			return
		for i in t.n:
			for l in t.lanes:
				var d := t.dirt[i * t.lanes + l]
				if d < 0.05:
					continue
				var off := -t.half - 1.4 + (l + 0.5) * 2.0
				var p := t.pos(i, off)
				var seed_v := float((i * 31 + l * 17) % 97) / 97.0
				draw_circle(p + Vector2(seed_v - 0.5, 0.5 - seed_v) * 1.4, 0.7 + d * 0.9, Color(0.45, 0.35, 0.22, 0.25 + d * 0.45))
				draw_circle(p + Vector2(0.6 - seed_v, seed_v - 0.3) * 1.6, 0.35 + d * 0.5, Color(0.38, 0.29, 0.18, 0.2 + d * 0.4))


class CarSprite:
	extends Node2D
	var car: Sim.Car
	var ghost := false

	func sync() -> void:
		position = Vector2(car.x, car.y)
		rotation = car.h
		queue_redraw()

	func _draw() -> void:
		var L := Sim.CAR_LENGTH
		var W := Sim.CAR_WIDTH
		var col := Color(1, 1, 1, 0.38) if ghost else car.color
		var steer := 0.0 if ghost else car.steer
		if not ghost:
			draw_set_transform(Vector2(0.45, 0.6).rotated(-rotation), 0.0, Vector2.ONE)
			_round_rect(Rect2(-L / 2, -W / 2, L, W), 0.7, Color(0, 0, 0, 0.28))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# wheels
		var tyre := Color(0.09, 0.09, 0.1, col.a if ghost else 1.0)
		for w in [[1.25, -0.88, steer], [1.25, 0.88, steer], [-1.3, -0.9, 0.0], [-1.3, 0.9, 0.0]]:
			draw_set_transform(Vector2(w[0], w[1]), w[2], Vector2.ONE)
			draw_rect(Rect2(-0.38, -0.17, 0.76, 0.34), tyre)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_round_rect(Rect2(-L / 2, -W / 2 + 0.08, L, W - 0.16), 0.65, col)
		if ghost:
			return
		draw_rect(Rect2(-L / 2 + 0.4, W / 2 - 0.42, L - 0.8, 0.3), Color(0, 0, 0, 0.16))
		draw_rect(Rect2(-L / 2 + 0.4, -W / 2 + 0.12, L - 0.8, 0.26), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(-L / 2 + 0.2, -0.16, L - 0.4, 0.32), Color(1, 1, 1, 0.85))
		draw_colored_polygon(PackedVector2Array([Vector2(0.75, -0.66), Vector2(0.75, 0.66), Vector2(-0.55, 0.6), Vector2(-0.55, -0.6)]), Color("#1e2733"))
		draw_colored_polygon(PackedVector2Array([Vector2(0.75, -0.66), Vector2(0.75, -0.1), Vector2(0.2, -0.62)]), Color(0.63, 0.78, 1.0, 0.35))
		draw_rect(Rect2(L / 2 - 0.22, -0.78, 0.18, 0.36), Color("#fff6d0"))
		draw_rect(Rect2(L / 2 - 0.22, 0.42, 0.18, 0.36), Color("#fff6d0"))
		var braking := car.drifting != 0 or car.throttle < 0.5
		var tail := Color("#ff2a2a") if braking else Color("#7a1d1d")
		draw_rect(Rect2(-L / 2 + 0.02, -0.8, 0.16, 0.42), tail)
		draw_rect(Rect2(-L / 2 + 0.02, 0.38, 0.16, 0.42), tail)
		if braking:
			draw_circle(Vector2(-L / 2 - 0.3, -0.6), 0.6, Color(1, 0.16, 0.16, 0.25))
			draw_circle(Vector2(-L / 2 - 0.3, 0.6), 0.6, Color(1, 0.16, 0.16, 0.25))
		if car.is_player:
			draw_colored_polygon(PackedVector2Array([Vector2(-0.7, -0.38), Vector2(-1.1, 0), Vector2(-0.7, 0.38), Vector2(-0.88, 0)]), Color.WHITE)

	func _round_rect(r: Rect2, rad: float, col: Color) -> void:
		draw_colored_polygon(World.round_rect_points(r, rad), col)


class Effects:
	extends Node2D
	var parts: Array = []  # [pos, vel, kind, t, life, size]

	func puff(p: Vector2, v: Vector2, kind: String, size: float) -> void:
		if parts.size() > 400:
			return
		var life := 0.35 if kind == "spark" else (0.9 if kind == "dust" else (0.25 if kind == "streak" else 1.3))
		parts.append([p, v, kind, 0.0, life, size])

	func step(dt: float) -> void:
		for i in range(parts.size() - 1, -1, -1):
			var q: Array = parts[i]
			q[3] += dt
			q[0] += q[1] * dt
			q[1] *= 1.0 - dt * 2.0
			if q[3] > q[4]:
				parts.remove_at(i)
		queue_redraw()

	func _draw() -> void:
		for q in parts:
			var f: float = q[3] / q[4]
			var p: Vector2 = q[0]
			match q[2]:
				"smoke":
					draw_circle(p, (0.6 + f * 2.2) * q[5], Color(0.92, 0.92, 0.92, 0.16 * (1.0 - f) * (1.0 - f)))
				"dust":
					draw_circle(p, (0.6 + f * 2.2) * q[5], Color(0.59, 0.47, 0.27, 0.4 * (1.0 - f)))
				"flame":
					draw_circle(p, 0.5 + f * 0.8, Color(1.0, (180.0 - f * 120.0) / 255.0, 0.24, 0.8 * (1.0 - f)))
				"streak":
					draw_line(p, p - q[1].normalized() * 3.0, Color(1, 1, 1, 0.35 * (1.0 - f)), 0.12)
				_:
					draw_circle(p, 0.18, Color(1.0, 0.86, 0.47, 1.0 - f))


class Props:
	extends Node2D
	var world: World
	var items: Array = []  # [pos, radius, color]

	func _ready() -> void:
		var t := world.track
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(t.def.id) + 7
		var b := world.bounds.grow(90.0)
		var kind: String = world.theme.kind
		for n in 900:
			if items.size() >= 340:
				break
			var p := Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))
			var l := Sim.locate(t, p.x, p.y)
			if l[2] < t.wall + 4.0 + rng.randf() * 6.0:
				continue
			var r := (0.8 + rng.randf() * 1.8) if kind == "rock" else (2.0 + rng.randf() * 2.6)
			var cols: Array = world.theme.props
			items.append([p, r, cols[rng.randi() % cols.size()]])

	func _draw() -> void:
		var kind: String = world.theme.kind
		for it in items:
			var p: Vector2 = it[0]
			var r: float = it[1]
			draw_circle(p + Vector2(r * 0.35, r * 0.45), r, Color(0, 0, 0, 0.18))
			draw_circle(p, r, it[2])
			if kind == "pine":
				draw_circle(p, r * 0.62, Color(it[2]).lightened(0.12))
				draw_circle(p, r * 0.28, Color(it[2]).lightened(0.25))
			else:
				draw_circle(p - Vector2(r, r) * 0.3, r * 0.55, Color(1, 1, 1, 0.12))


class StartLine:
	extends Node2D
	var t: Sim.Track

	static func new_for(tr: Sim.Track) -> StartLine:
		var s := StartLine.new()
		s.t = tr
		return s

	func _draw() -> void:
		var h := t.heading(0)
		draw_set_transform(Vector2(t.x[0], t.y[0]), h, Vector2.ONE)
		var n := roundi(t.width)
		for r in 2:
			for k in n:
				draw_rect(Rect2(-r - 0.5, -t.half + k, 1.0, 1.0), Color("#1b1b1e") if (r + k) % 2 else Color("#f4f4f0"))
		for s in 6:
			var i := Sim.grid_index(t, s)
			draw_set_transform(t.pos(i, Sim.grid_side(s)), t.heading(i), Vector2.ONE)
			var c := Color(1, 1, 1, 0.6)
			draw_line(Vector2(2.8, -1.4), Vector2(2.8, 1.4), c, 0.22)
			draw_line(Vector2(2.8, -1.4), Vector2(1.6, -1.4), c, 0.22)
			draw_line(Vector2(2.8, 1.4), Vector2(1.6, 1.4), c, 0.22)


## Signs for the corners you can't take flat out, so they can be read from far away:
## countdown boards (3, 2, 1 stripes) on the outside before the slower ones. (Red chevrons
## round the bends were removed: Guillaume found them useless, 2026-12-05.)
class CornerSigns:
	extends Node2D
	var t: Sim.Track

	static func new_for(tr: Sim.Track) -> CornerSigns:
		var s := CornerSigns.new()
		s.t = tr
		return s

	func _draw() -> void:
		for k in t.corners:
			var entry: int = k[0]
			var dir: float = k[2]
			var grade: int = k[4]
			var side := -dir * (t.wall + 3.2)  # the outside of the bend, behind the tyre wall
			if grade >= 2:
				for b in 3:
					var i := (entry - roundi((30.0 + 30.0 * b) / t.ds) + t.n) % t.n
					if not _clear(t.pos(i, side)):
						continue
					draw_set_transform(t.pos(i, side), t.heading(i), Vector2.ONE * 1.6)
					draw_rect(Rect2(-0.7 + 0.25, -1.3 + 0.3, 1.4, 2.6), Color(0, 0, 0, 0.25))
					draw_rect(Rect2(-0.7, -1.3, 1.4, 2.6), Color("#f4f4f0"))
					for st in b + 1:
						draw_rect(Rect2(-0.55 + st * 0.4, -1.1, 0.22, 2.2), Color("#1b1b1e"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## Not on another stretch of the road (tracks that fold back on themselves).
	func _clear(p: Vector2) -> bool:
		return Sim.locate(t, p.x, p.y)[2] > t.wall + 1.5


class Stand:
	extends Node2D
	var crowd: Array = []
	const CROWD := [Color("#e74c3c"), Color("#f1c40f"), Color("#3498db"), Color("#ecf0f1"), Color("#2ecc71"), Color("#9b59b6")]

	static func new_for(t: Sim.Track, rng: RandomNumberGenerator) -> Stand:
		var s := Stand.new()
		var gi := roundi(30.0 / t.ds)
		s.position = t.pos(gi, -(t.wall + 9.0))
		s.rotation = t.heading(gi)
		for i in 260:
			s.crowd.append([Vector2(rng.randf() * 60.0 - 30.0, rng.randf() * 7.0 - 3.5), CROWD[rng.randi() % 6]])
		return s

	func _draw() -> void:
		draw_rect(Rect2(-30 + 1.2, -4.5 + 1.6, 60, 9), Color(0, 0, 0, 0.22))
		draw_rect(Rect2(-30, -4.5, 60, 9), Color("#9aa1ab"))
		for r in 4:
			draw_rect(Rect2(-30, -4.5 + r * 2.25, 60, 0.3), Color("#80868f"))
		for c in crowd:
			draw_rect(Rect2(c[0] - Vector2(0.3, 0.3), Vector2(0.6, 0.6)), c[1])
		draw_rect(Rect2(-30, -5.7, 60, 1.2), Color("#e9ecef"))
