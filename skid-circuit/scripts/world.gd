class_name World
extends Node2D
## The race seen from above: ground, track, scenery, skid marks, dirt, cars, particles, and the
## camera. Units are metres (the camera's zoom makes them pixels). The static track is built
## once as meshes; the skid marks are kept in chunks so only the newest one is redrawn.

const THEMES := {
	"harbour": {"grass": Color("#86b35f"), "grass2": Color("#7aa755"), "road": Color("#4b5058"), "props": [Color("#3f7d3a"), Color("#4f8f45"), Color("#5d9b4c")], "wall": Color("#d8473a"), "sand": Color("#d9c9a0"), "kind": "tree"},
	"pines": {"grass": Color("#73a052"), "grass2": Color("#689649"), "road": Color("#474b52"), "props": [Color("#2f6a3c"), Color("#3a7a45"), Color("#24583a")], "wall": Color("#2e86de"), "sand": Color("#cdbb8f"), "kind": "pine"},
	"desert": {"grass": Color("#dcc38c"), "grass2": Color("#d2b87f"), "road": Color("#5a5652"), "props": [Color("#a7794e"), Color("#8f6a46"), Color("#b88a5a")], "wall": Color("#f39c12"), "sand": Color("#e6d3a3"), "kind": "rock"},
	# rally stages (gravel): "dust" colours the clouds the cars throw up, "skid" the grooves they cut
	"forest": {"grass": Color("#557f3e"), "grass2": Color("#4d7638"), "road": Color("#a68559"), "props": [Color("#24533a"), Color("#2c6142"), Color("#1d4730")], "wall": Color("#e0b85c"), "sand": Color("#8d6c47"), "kind": "pine", "dust": Color(0.72, 0.6, 0.42), "skid": Color(0.42, 0.31, 0.19)},
	"quarry": {"grass": Color("#e2b07c"), "grass2": Color("#d9a571"), "road": Color("#b0603c"), "props": [Color("#8c4a32"), Color("#9e5a3c"), Color("#7a3f2b")], "wall": Color("#f2f0ea"), "sand": Color("#c98a5a"), "kind": "rock", "dust": Color(0.8, 0.5, 0.33), "skid": Color(0.45, 0.2, 0.12)},
	# frozen lakes (ice tracks): snow beside a pale blue sheet of ice; the studs cut white scratches and
	# a slide throws up a fine spray of snow and ice
	"lake": {"grass": Color("#eef3f7"), "grass2": Color("#e4ecf2"), "road": Color("#9fc7db"), "props": [Color("#2c5a45"), Color("#356b52"), Color("#264d3c")], "wall": Color("#1f6fb2"), "sand": Color("#dbe6ee"), "kind": "pine", "dust": Color(0.94, 0.97, 1.0), "skid": Color(0.96, 0.99, 1.0, 0.7)},
	"glacier": {"grass": Color("#e9f0f5"), "grass2": Color("#dde7ee"), "road": Color("#8fbfd6"), "props": [Color("#7d8a96"), Color("#6c7884"), Color("#8e9aa5")], "wall": Color("#e2402f"), "sand": Color("#d3e0ea"), "kind": "rock", "dust": Color(0.94, 0.97, 1.0), "skid": Color(0.96, 0.99, 1.0, 0.7)},
	# moorland for the dirt-only Moor Snake: olive heath, peaty track, heather clumps and grey stones
	"heath": {"grass": Color("#8c8a58"), "grass2": Color("#827f50"), "road": Color("#7a5d43"), "props": [Color("#7d4f7a"), Color("#8e5b88"), Color("#6c6a64")], "wall": Color("#e8e2d0"), "sand": Color("#6b5a44"), "kind": "tree", "prop_h": 0.35, "dust": Color(0.62, 0.52, 0.4), "skid": Color(0.33, 0.24, 0.17)},
	"snow": {"grass": Color("#eef2f5"), "grass2": Color("#e3e9ee"), "road": Color("#565c66"), "props": [Color("#2c5a45"), Color("#356b52"), Color("#264d3c")], "wall": Color("#c0392b"), "sand": Color("#d5dde4"), "kind": "pine"},
}

## The sun's direction on the map (where shadows fall, per metre of height) and the light it
## shades the sides of things with (from the top left, as the cars' shadows always were).
const SUN := Vector2(0.45, 0.6)
const LIGHT := Vector3(-0.45, -0.6, 0.9)

const SKID_CHUNK := 400
const SKID_CHUNKS := 18

var track: Sim.Track
var theme: Dictionary
var gravel := false  # a rally stage: dust behind every car, grooves instead of rubber
var ice := false  # a frozen lake: snow spray off a slide, white scratches instead of rubber
var race: Sim.Race
var bounds := Rect2()
var cam: Camera2D
## "chase": turns with the car (the default); "tilt": the same, tipped forward so more road
## shows ahead; "ahead": turns with the road a little ahead, car lower on screen; "map": north up
## (Guillaume, 2026-12-16: "can't see the shape of the upcoming curve", tilt and look-ahead to try)
var cam_mode := "chase"
const CAM_MODES := ["chase", "tilt", "ahead", "map"]
const TILT_R := 0.6  # depth of the screen's bottom row over its top row (see tilt.gdshader)
const TILT_CAR_Y := 0.68  # where the car sits down the tilted screen (0 top, 1 bottom)
var _tilt_layer: CanvasLayer
## 2.5D under the tilt (lift.gdshader): the perspective camera the tilted picture is taken from,
## `lift_cam` metres above `lift_nadir`; 0 with the straight-down cameras (everything flat).
var lift_mat: ShaderMaterial
var lift_nadir := Vector2.ZERO
var lift_cam := 0.0
var _props: Props
var zoom_mul := 1.0
var shake := 0.0
var kick := 0.0
var focus: Sim.Car  # the car the camera follows

var _ground: Node2D
var _skid_nodes: Array[SkidChunk] = []
var _skid_cur := 0
var _dirt_node: DirtLayer
var _car_nodes: Array[CarSprite] = []
var _fx: Effects
var _crowd: Crowd
var clip_guide: ClipGuide  # the next clipping point, shown ahead of the followed car
var night: Night  # null by day
var _prev_wheels := {}  # car -> PackedVector2Array(left, right)
var _rng := RandomNumberGenerator.new()


func setup(t: Sim.Track) -> void:
	for c in get_children():
		if c != cam:  # the camera is kept: freeing it left the next track without one
			c.queue_free()
	_car_nodes.clear()
	_skid_nodes.clear()
	_deck = null
	_bridge_shadow = null
	_under = PackedByteArray()
	_prev_wheels.clear()
	track = t
	theme = THEMES.get(t.def.get("theme", "pines"), THEMES.pines)
	gravel = t.def.get("surface", "tarmac") == "gravel"
	ice = t.def.get("surface", "tarmac") == "ice"
	_rng.seed = hash(t.def.id)
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for i in t.n:
		minp = minp.min(Vector2(t.x[i], t.y[i]))
		maxp = maxp.max(Vector2(t.x[i], t.y[i]))
	bounds = Rect2(minp, maxp - minp)
	lift_mat = ShaderMaterial.new()
	lift_mat.shader = preload("res://shaders/lift.gdshader")
	lift_cam = 0.0
	_ground = Node2D.new()
	add_child(_ground)
	_build_ground()
	for k in SKID_CHUNKS:
		var sk := SkidChunk.new()
		sk.col = theme.get("skid", sk.col)
		add_child(sk)
		_skid_nodes.append(sk)
	_skid_cur = 0
	_dirt_node = DirtLayer.new()
	_dirt_node.track = t
	add_child(_dirt_node)
	clip_guide = ClipGuide.new_for(self)
	add_child(clip_guide)
	_crowd = Crowd.new()
	_crowd.build(t, gravel or ice, _stand)
	add_child(_crowd)
	move_child(_crowd, _ground.get_index() + 1)  # on the ground, under the skid marks and cars
	var props := Props.new()
	props.world = self
	props.avoid = _crowd.zones
	add_child(props)
	_props = props
	_fx = Effects.new()
	_fx.dust_col = theme.get("dust", _fx.dust_col)
	add_child(_fx)
	move_child(props, -1)  # canopies over everything on the ground
	night = null
	if Night.wanted():
		night = Night.new()
		night.build(self)
		add_child(night)
		# the clipping guide stays bright at night: drawn over the night's darkness (which would
		# turn its orange to a dull brown), still following the camera
		var over := CanvasLayer.new()
		over.layer = 2
		over.follow_viewport_enabled = true
		add_child(over)
		clip_guide.reparent(over, false)
	if cam == null:
		cam = Camera2D.new()
		cam.ignore_rotation = false
	# the tilt: the world as drawn so far (ground, cars, night, clip guide) re-projected, under
	# the screen-space arrows (layer 4) and the HUD (layer 5)
	_tilt_layer = CanvasLayer.new()
	_tilt_layer.layer = 3
	var warp := ColorRect.new()
	warp.set_anchors_preset(Control.PRESET_FULL_RECT)
	warp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/tilt.gdshader")
	mat.set_shader_parameter("near_ratio", TILT_R)
	warp.material = mat
	_tilt_layer.add_child(warp)
	_tilt_layer.visible = false
	add_child(_tilt_layer)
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
	if night:
		night.set_cars(r.cars)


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
	# grass: one flat colour over the whole map (Guillaume, 2026-12-06: "very clean with flat
	# colors and clean edges"; it was a texture with mown stripes and speckle)
	var grass := Polygon2D.new()
	var r := bounds.grow(260.0)
	grass.polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	grass.color = theme.grass
	_ground.add_child(grass)
	var always := func(c: Color) -> Callable: return func(_i): return c
	# the ground level; the bridges are built after, over it
	_layer = 0
	# sand run-off just inside the walls, the tyre walls, the road, kerbs on the bends, edge lines
	for sg in [-1.0, 1.0]:
		_ground.add_child(_band_mesh(sg * (t.wall - 1.6), sg * t.wall, always.call(th.sand)))
	_road_surface(_ground)
	_ground.add_child(_wall_mesh())
	_layer = 1
	if t.over.count(1) > 0:
		_build_bridges()
	_layer = -1
	_ground.add_child(StartLine.new_for(t))
	_ground.add_child(CornerSigns.new_for(t))
	var clips := ClipMarks.new_for(t)
	clips.add_child(clips.posts(lift_mat))
	_ground.add_child(clips)
	_stand = Stand.new_for(t, _rng)
	_stand.add_child(_stand.mesh(lift_mat))
	_ground.add_child(_stand)


## The tyre walls, with height: a dark top with a stripe of the circuit's colour (all you see
## from straight above, as before), and the faces, which only show under the tilted camera
## (lift.gdshader): the stripe runs along the road-side face too. A soft shadow on the ground.
const WALL_H := 1.6


func _wall_mesh() -> MeshInstance2D:
	var t := track
	var lm := LiftMesh.new()
	var stripe: Color = theme.wall
	var top := Color("#2b2e33")
	var face := Color("#1d2024")
	var sun := SUN * WALL_H * 0.9
	var segs := []  # [a_in, b_in, a_out, b_out, a_s1, b_s1, a_s2, b_s2, road side]
	for i in t.n:
		var j := (i + 1) % t.n
		if t.over[i] != 0 or t.over[j] != 0:
			continue
		for sg in [-1.0, 1.0]:
			segs.append([t.pos(i, sg * t.wall), t.pos(j, sg * t.wall), t.pos(i, sg * (t.wall + 1.5)), t.pos(j, sg * (t.wall + 1.5)),
				t.pos(i, sg * (t.wall + 0.55)), t.pos(j, sg * (t.wall + 0.55)), t.pos(i, sg * (t.wall + 0.9)), t.pos(j, sg * (t.wall + 0.9))])
	for g in segs:
		lm.quad(g[0] + sun, g[1] + sun, g[3] + sun, g[2] + sun, 0.0, 0.0, 0.0, 0.0, Color(0, 0, 0, 0.16))
	for g in segs:
		# faces: tyres, the stripe across the middle of the road-side one
		lm.quad(g[2], g[3], g[3], g[2], 0.0, 0.0, WALL_H, WALL_H, face)
		var hs := [0.0, WALL_H * 0.38, WALL_H * 0.68, WALL_H]
		for k in 3:
			lm.quad(g[0], g[1], g[1], g[0], hs[k], hs[k], hs[k + 1], hs[k + 1], stripe.darkened(0.12) if k == 1 else face)
	for g in segs:
		lm.quad(g[0], g[1], g[3], g[2], WALL_H, WALL_H, WALL_H, WALL_H, top)
		lm.quad(g[4], g[5], g[7], g[6], WALL_H, WALL_H, WALL_H, WALL_H, stripe)
	return lm.node(lift_mat)


## Bridges: a shadow on whatever is below, a concrete deck with railings where the tyre walls
## would be, and the road on top. Cars on a bridge are drawn above it.
## The shadow follows the bridge's height: none where the ramps meet the ground, longest at the
## top (Guillaume found the old constant band "weird", 2026-12-06). The deck turns see-through
## while you drive under it.
var _stand: Stand
var _deck: Node2D
var _bridge_shadow: Node2D
var _under := PackedByteArray()  # samples of the ground road that pass under a bridge
const BRIDGE_RAMP := 18.0  # metres from the ground to full height


func _build_bridges() -> void:
	var t := track
	var always := func(c: Color) -> Callable: return func(_i): return c
	# height along each run of bridge: 0 at the ends, 1 after BRIDGE_RAMP metres
	var hgt := PackedFloat32Array()
	hgt.resize(t.n)
	var ramp_n := maxi(1, roundi(BRIDGE_RAMP / t.ds))
	for i in t.n:
		if t.over[i] != 1:
			continue
		var d := ramp_n
		for k in range(1, ramp_n + 1):
			if t.over[(i + k) % t.n] != 1 or t.over[(i - k + t.n) % t.n] != 1:
				d = k - 1
				break
		hgt[i] = smoothstep(0.0, 1.0, float(d) / ramp_n)
	_bridge_shadow = Node2D.new()
	_bridge_shadow.z_index = 1
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var o := t.wall + 1.0
	for i in t.n:
		var j := (i + 1) % t.n
		if t.over[i] != 1 or t.over[j] != 1:
			continue
		# two layers: a soft wide one and the core, offset down-right with the height
		for layer in [[1.0, 0.12], [0.0, 0.2]]:
			var grow: float = layer[0]
			var oi := Vector2(1.8, 2.6) * hgt[i]
			var oj := Vector2(1.8, 2.6) * hgt[j]
			var a1 := t.pos(i, -o - grow) + oi
			var a2 := t.pos(i, o + grow) + oi
			var b1 := t.pos(j, -o - grow) + oj
			var b2 := t.pos(j, o + grow) + oj
			verts.append_array([a1, a2, b2, a1, b2, b1])
			var ca := Color(0, 0, 0, layer[1] * hgt[i])
			var cb := Color(0, 0, 0, layer[1] * hgt[j])
			cols.append_array([ca, ca, cb, ca, cb, cb])
	if not verts.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance2D.new()
		mi.mesh = m
		_bridge_shadow.add_child(mi)
	add_child(_bridge_shadow)
	_deck = CanvasGroup.new()  # faded as one picture, not layer by layer
	_deck.z_index = 2
	_deck.add_child(_band_mesh(-t.wall - 1.0, t.wall + 1.0, always.call(Color("#8d939b"))))
	for sg in [-1.0, 1.0]:
		_deck.add_child(_band_mesh(sg * t.wall, sg * (t.wall + 1.0), func(i): return Color("#c9ced4") if (i / 2) % 2 == 0 else Color("#b3b9c1")))
		_deck.add_child(_band_mesh(sg * (t.wall + 0.7), sg * (t.wall + 1.0), always.call(Color("#5d636b"))))
	_road_surface(_deck)
	add_child(_deck)
	# where the ground road runs under a deck: around each crossing, as wide as the deck
	_under.resize(t.n)
	_under.fill(0)
	for c in t.crossings:
		var lo: int = c[0]
		var hi: int = c[1]
		var cross := absf(sin(t.heading(lo) - t.heading(hi)))
		var k := roundi((t.wall + 3.0) / maxf(cross, 0.35) / t.ds) + 2
		for m in range(-k, k + 1):
			_under[(lo + m + t.n) % t.n] = 1


## See-through bridges: fade the deck (and its shadow) while the followed car is under one.
func _fade_bridges(dt: float) -> void:
	if _deck == null or not is_instance_valid(_deck):
		return
	var below := focus != null and focus.level == 0 and _under.size() > focus.idx and _under[focus.idx] == 1
	var a := move_toward(_deck.modulate.a, 0.3 if below else 1.0, dt * 4.0)
	_deck.modulate.a = a
	_bridge_shadow.modulate.a = a


## The road itself, for the level being built: tarmac, kerbs on the bends, edge lines. No racing
## line is drawn (Guillaume, 2026-12-06: "remove the race line").
func _road_surface(parent: Node2D) -> void:
	var t := track
	var th := theme
	var always := func(c: Color) -> Callable: return func(_i): return c
	if t.apron > 0.0:
		# a drift track's paved run-off: the same tarmac, a shade paler, out to its own edge line
		var ap: Color = th.road.lerp(Color(0.62, 0.62, 0.6), 0.22)
		parent.add_child(_band_mesh(-(t.half + t.apron), t.half + t.apron, always.call(ap)))
		for sg in [-1.0, 1.0]:
			parent.add_child(_band_mesh(sg * (t.half + t.apron - 0.5), sg * (t.half + t.apron - 0.2), always.call(Color(1, 0.82, 0.2, 0.8))))
	parent.add_child(_band_mesh(-t.half, t.half, always.call(th.road)))
	if gravel:
		_dirt_ruts(parent)
	elif ice:
		_ice_glaze(parent)
	for sg in [-1, 1]:
		# kerbs only on the inside of the bends (Guillaume, 2026-12-06)
		var kerb_on := PackedByteArray()
		kerb_on.resize(t.n)
		for i in t.n:
			kerb_on[i] = 1 if t.kerb_side[i] == sg else 0
		parent.add_child(_kerb_mesh(sg * t.half, sg * (t.half + 1.4), kerb_on))
		if gravel or ice:
			continue  # a gravel road or a ploughed lake has no painted edge
		parent.add_child(_band_mesh(sg * (t.half - 0.6), sg * (t.half - 0.3), always.call(Color(1, 1, 1, 0.75))))


## Dirt stages: two worn wheel ruts along the road (Guillaume, 2026-12-07: "change the dirt
## layout to have two tire tracks"). Packed darker ruts, a grassy crown between them and loose,
## grassier verges, drawn as one soft-edged strip over the gravel. Everything is a fraction of
## the road's half width, so it follows the road through bends and scales with its width. The
## ruts weave a little and fade in and out along the stage so they read as worn, not painted.
## Looks only: grip is unchanged.
const RUT_PROFILE := [
	# [offset / half width, kind, strength]: kind 0 = verge/crown tint, 1 = rut
	[-1.0, 0, 0.8], [-0.88, 0, 0.45], [-0.7, 0, 0.0], [-0.5, 1, 0.0], [-0.44, 1, 1.0],
	[-0.22, 1, 1.0], [-0.16, 1, 0.0], [-0.16, 0, 0.0], [-0.07, 0, 0.8], [0.07, 0, 0.8],
	[0.16, 0, 0.0], [0.16, 1, 0.0], [0.22, 1, 1.0], [0.44, 1, 1.0], [0.5, 1, 0.0],
	[0.7, 0, 0.0], [0.88, 0, 0.45], [1.0, 0, 0.8],
]


func _dirt_ruts(parent: Node2D) -> void:
	var t := track
	var road: Color = theme.road
	var rut := road.darkened(0.32)
	var tint := road.lerp(theme.grass, 0.7)
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var ph := float(hash(t.def.id) % 1000)
	# per sample: sideways weave (metres) and how worn the ruts are (0.55..1)
	var weave := PackedFloat32Array()
	var wear := PackedFloat32Array()
	weave.resize(t.n)
	wear.resize(t.n)
	for i in t.n:
		var s := i * t.ds
		weave[i] = sin(s / 23.0 + ph) * 0.25 + sin(s / 9.0 + ph * 2.0) * 0.1
		wear[i] = 0.78 + sin(s / 31.0 + ph * 3.0) * 0.14 + sin(s / 7.0 + ph) * 0.08
	for i in t.n:
		if _layer >= 0 and t.over[i] != _layer:
			continue
		var j := (i + 1) % t.n
		for k in RUT_PROFILE.size() - 1:
			var p0: Array = RUT_PROFILE[k]
			var p1: Array = RUT_PROFILE[k + 1]
			if p0[1] != p1[1] or (p0[2] == 0.0 and p1[2] == 0.0):
				continue
			var ruts: bool = p0[1] == 1
			var base: Color = rut if ruts else tint
			var amax := 0.9 if ruts else 0.7
			# the ruts weave, the edges stay on the road edge
			var w0: float = weave[i] if ruts or absf(p0[0]) < 0.5 else 0.0
			var w1: float = weave[j] if ruts or absf(p0[0]) < 0.5 else 0.0
			var a0 := t.pos(i, p0[0] * t.half + w0)
			var a1 := t.pos(i, p1[0] * t.half + w0)
			var b0 := t.pos(j, p0[0] * t.half + w1)
			var b1 := t.pos(j, p1[0] * t.half + w1)
			var fi := wear[i] if ruts else 1.0
			var fj := wear[j] if ruts else 1.0
			var ca0 := Color(base, amax * p0[2] * fi)
			var ca1 := Color(base, amax * p1[2] * fi)
			var cb0 := Color(base, amax * p0[2] * fj)
			var cb1 := Color(base, amax * p1[2] * fj)
			verts.append_array([a0, a1, b1, a0, b1, b0])
			cols.append_array([ca0, ca1, cb1, ca0, cb1, cb0])
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance2D.new()
	mi.mesh = m
	parent.add_child(mi)


## Ice tracks: a ploughed sheet of ice. Snow dusts its edges (whiter, fading into the banks), the
## middle is polished glassy and paler where the cars run, and a few long darker streaks of clear ice
## run along it. Soft-edged, one strip like the dirt ruts. Looks only: grip is the same everywhere.
const ICE_PROFILE := [
	# [offset / half width, colour (0 snow, 1 polish, 2 clear ice), strength]
	[-1.0, 0, 0.85], [-0.86, 0, 0.35], [-0.7, 0, 0.0],
	[-0.5, 1, 0.0], [-0.25, 1, 0.55], [0.1, 1, 0.55], [0.4, 1, 0.0],
	[0.7, 0, 0.0], [0.86, 0, 0.35], [1.0, 0, 0.85],
]
const ICE_STREAKS := [[-0.62, 0.05], [-0.1, 0.03], [0.48, 0.04]]  # [offset, half width] / half width


func _ice_glaze(parent: Node2D) -> void:
	var t := track
	var road: Color = theme.road
	var snow: Color = theme.grass
	var polish := road.lerp(Color(1, 1, 1), 0.35)
	var clear := road.darkened(0.18)
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var ph := float(hash(t.def.id) % 1000)
	var quad := func(i: int, j: int, o0: float, o1: float, c0i: Color, c1i: Color, c0j: Color, c1j: Color, wi: float, wj: float) -> void:
		var a0 := t.pos(i, o0 * t.half + wi)
		var a1 := t.pos(i, o1 * t.half + wi)
		var b0 := t.pos(j, o0 * t.half + wj)
		var b1 := t.pos(j, o1 * t.half + wj)
		verts.append_array([a0, a1, b1, a0, b1, b0])
		cols.append_array([c0i, c1i, c1j, c0i, c1j, c0j])
	for i in t.n:
		if _layer >= 0 and t.over[i] != _layer:
			continue
		var j := (i + 1) % t.n
		var si := i * t.ds
		var sj := si + t.ds
		for k in ICE_PROFILE.size() - 1:
			var p0: Array = ICE_PROFILE[k]
			var p1: Array = ICE_PROFILE[k + 1]
			if p0[1] != p1[1] or (p0[2] == 0.0 and p1[2] == 0.0):
				continue
			var base: Color = snow if p0[1] == 0 else polish
			# the snow on the edges comes and goes in drifts; the polish follows the cars' line
			var fi := 1.0
			var fj := 1.0
			if p0[1] == 0:
				fi = 0.75 + 0.25 * sin(si / 13.0 + ph + p0[0] * 5.0)
				fj = 0.75 + 0.25 * sin(sj / 13.0 + ph + p0[0] * 5.0)
			var wi := 0.0 if p0[1] == 0 else t.line_d[i] * 0.5
			var wj := 0.0 if p0[1] == 0 else t.line_d[j] * 0.5
			quad.call(i, j, p0[0], p1[0], Color(base, p0[2] * fi), Color(base, p1[2] * fi), Color(base, p0[2] * fj), Color(base, p1[2] * fj), wi, wj)
		# long streaks of clear (darker) ice, fading in and out
		for sk: Array in ICE_STREAKS:
			var ai := maxf(0.0, sin(si / 37.0 + ph * 1.7 + sk[0] * 9.0)) * 0.5
			var aj := maxf(0.0, sin(sj / 37.0 + ph * 1.7 + sk[0] * 9.0)) * 0.5
			if ai <= 0.0 and aj <= 0.0:
				continue
			var wi2 := sin(si / 19.0 + ph) * 0.6
			var wj2 := sin(sj / 19.0 + ph) * 0.6
			var o0: float = sk[0] - sk[1]
			var o1: float = sk[0] + sk[1]
			quad.call(i, j, o0, sk[0], Color(clear, 0.0), Color(clear, ai), Color(clear, 0.0), Color(clear, aj), wi2, wj2)
			quad.call(i, j, sk[0], o1, Color(clear, ai), Color(clear, 0.0), Color(clear, aj), Color(clear, 0.0), wi2, wj2)
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance2D.new()
	mi.mesh = m
	parent.add_child(mi)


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


# ---------------------------------------------------------------------------------------
# Per frame: effects from the simulation, then the camera

func tick_effects(dt: float) -> void:
	if clip_guide:
		clip_guide.tick(dt)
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
		if gravel and c.level == 0:
			# gravel: every car trails dust, a slide throws up a cloud
			var sl := spd.length()
			if sl > 8.0 and _rng.randf() < 0.2 + c.skid * 0.45:
				var w := wl if _rng.randf() < 0.5 else wr
				_fx.puff(w, -spd * 0.08 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 2.0, "dust", 0.55 + c.skid * 0.8 + sl / 80.0)
		elif ice and c.level == 0:
			# ice: a slide throws a fine spray of snow and ice off the studs
			if c.skid > 0.25 and _rng.randf() < c.skid * 0.3:
				var w := wl if _rng.randf() < 0.5 else wr
				_fx.puff(w, -spd * 0.05 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, "dust", 0.3 + c.skid * 0.45)
		elif c.skid > 0.35 and _rng.randf() < c.skid * 0.3:
			_fx.puff(wl if _rng.randf() < 0.5 else wr, spd * 0.2, "smoke", 0.8 + c.skid)
		if gravel or ice:
			pass  # its dust is above
		elif c.surface == "grass" and spd.length() > 6.0 and _rng.randf() < 0.5:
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
	_crowd.watch(race.cars)
	_fade_bridges(dt)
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
	var chase := cam_mode != "map"
	var tilt := cam_mode == "tilt"
	var ahead := cam_mode == "ahead"
	if _tilt_layer:
		_tilt_layer.visible = tilt
	# the faster you go the more road you see: the view widens with speed, so a sharp bend after
	# a straight shows up in time. The classic camera follows only the car (Guillaume, 2026-12-05:
	# a lean toward the road ahead felt weird)
	# zoomed in ~15% (Guillaume, 2026-12-07: "zoom in a bit more"), still widening with speed
	var span: float = (12.0 + spd * 0.5 + kick * 6.0) * (1.0 if chase else 1.25) * zoom_mul
	span *= 0.8 + 0.2 / maxf(0.5, minf(view.x, view.y) / maxf(view.x, view.y))
	# tilted: the picture is magnified where the car sits, so take in that much more around it
	# and the car keeps its size
	var tz := _tilt_depth(TILT_CAR_Y)
	if tilt:
		span /= tz
	var cur_span: float = minf(view.x, view.y) / cam.zoom.x
	var new_span := cur_span + (span - cur_span) * (1.0 - exp(-dt * 2.0))
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / new_span)
	var dir := atan2(p.vy, p.vx) if spd > 3.0 else p.h
	if ahead:
		dir = _road_aim(p, spd, dir)
	var tall := new_span * view.y / minf(view.x, view.y)  # the screen's height, in metres
	# portrait: the car sits a little below the middle, clear of the thumb on the wheel
	# (Guillaume, 2026-12-05: at 80% down the thumb hid it); landscape: lower, seeing far ahead
	var portrait := tall > new_span * 1.05
	var la: float
	if tilt:
		# the camera centre goes where the tilted car row lands in the flat picture
		la = (1.0 - (tz - TILT_R) / (1.0 - TILT_R) - 0.5) * tall
	elif ahead:
		la = minf(14.0 + spd * 0.8, tall * (0.22 if portrait else 0.3))
	elif chase:
		la = minf(10.0 + spd * (0.6 if portrait else 0.45), tall * (0.1 if portrait else 0.28))
	else:
		la = minf(1.0, spd / 45.0) * 0.55 * spd
	var target := Vector2(p.x, p.y) + Vector2(cos(dir), sin(dir)) * la
	cam.position = cam.position.lerp(target, 1.0 - exp(-dt * (4.0 if ahead else 6.0)))
	var want := dir + PI / 2.0 if chase else 0.0
	cam.rotation += Sim.wrap_angle(want - cam.rotation) * (1.0 - exp(-dt * (2.5 if ahead else 4.0)))
	shake = maxf(0.0, shake - dt * 4.0)
	kick = maxf(0.0, kick - dt * 1.2)
	cam.offset = Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * shake * 1.6 if shake > 0.0 else Vector2.ZERO
	_update_lift(tilt, view)


## The camera the tilted picture is taken from (tilt.gdshader): its flat picture is the ground
## seen by a perspective camera whose nadir lies (0.5 + r/2) screen heights below the middle of
## the screen and that stands r * sin(pitch) / (1 - r) screen heights up, cos(pitch) = (1 + r) / 2.
## Everything with height (walls, trees, stands, people, cars) is drawn as that camera sees it.
func _update_lift(on: bool, view: Vector2) -> void:
	if on:
		var tall := view.y / cam.zoom.y
		var down := Vector2(0.0, 1.0).rotated(cam.rotation)
		lift_nadir = cam.get_screen_center_position() + down * (0.5 + TILT_R * 0.5) * tall
		var cp := (1.0 + TILT_R) * 0.5
		lift_cam = tall * sqrt(1.0 - cp * cp) * TILT_R / (1.0 - TILT_R)
	else:
		lift_cam = 0.0
	if lift_mat:
		lift_mat.set_shader_parameter("nadir", lift_nadir)
		lift_mat.set_shader_parameter("cam_h", lift_cam)
	if _crowd:
		_crowd.lift(lift_nadir, lift_cam)
	if _props and is_instance_valid(_props):
		_props.set_lifted(lift_cam > 0.0)


## Depth (1 at the top row, TILT_R at the bottom) of the tilted screen's row at oy (0 top, 1 bottom).
func _tilt_depth(oy: float) -> float:
	return 1.0 / lerpf(1.0, 1.0 / TILT_R, oy)


## Look-ahead: the direction to the road a little way ahead (averaged over three points along the
## centreline), so a bend turns into view before the car gets there. Falls back to the car's
## heading when it is far off the road (spun, on the grass).
func _road_aim(p: Sim.Car, spd: float, fallback: float) -> float:
	var t := track
	if t == null or t.n == 0 or absf(p.off) > t.wall:
		return fallback
	var reach := 16.0 + spd * 0.7
	var sum := Vector2.ZERO
	for f in [0.5, 1.0, 1.5]:
		var k := (p.idx + int(reach * f / t.ds)) % t.n
		var d := Vector2(t.x[k] - p.x, t.y[k] - p.y)
		if d.length() > 0.1:
			sum += d.normalized()
	# keep a share of the car's own travel, so the view never swings far from where it is going
	sum += Vector2(cos(fallback), sin(fallback)) * 0.75
	return sum.angle() if sum.length() > 0.1 else fallback


func snap_camera() -> void:
	if focus == null:
		return
	cam.position = Vector2(focus.x, focus.y) + Vector2(cos(focus.h), sin(focus.h)) * 18.0
	cam.rotation = focus.h + PI / 2.0 if cam_mode != "map" else 0.0
	cam.zoom = Vector2.ONE * 12.0


## Attract mode behind the menus: glide along the racing line.
func fly(t_sec: float, dt: float, view: Vector2) -> void:
	var i := int(t_sec * 18.0 / track.ds) % track.n
	cam.position = cam.position.lerp(Vector2(track.lx[i], track.ly[i]), minf(1.0, dt * 1.5))
	cam.rotation = 0.0
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / 90.0)
	_fx.step(dt)
	if _crowd:
		_crowd.watch([])


func crowd_zones() -> Array:
	return _crowd.zones if _crowd else []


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
	var col := Color(0.11, 0.11, 0.12)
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
		cols.append(Color(col, 0.12 + alpha * 0.3))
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


## Triangles with a height at every corner (UV.y), drawn with World.lift_mat: flat from straight
## above, standing up under the tilted camera.
class LiftMesh:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	func tri(a: Vector2, b: Vector2, d: Vector2, ha: float, hb: float, hd: float, col: Color) -> void:
		v.append_array([a, b, d])
		c.append_array([col, col, col])
		uv.append_array([Vector2(0, ha), Vector2(0, hb), Vector2(0, hd)])

	func quad(a: Vector2, b: Vector2, d: Vector2, e: Vector2, ha: float, hb: float, hd: float, he: float, col: Color) -> void:
		tri(a, b, d, ha, hb, hd, col)
		tri(a, d, e, ha, hd, he, col)

	## A flat disc on the ground or at a height.
	func disc(p: Vector2, r: float, h: float, col: Color, segs := 16) -> void:
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			tri(p, p + Vector2(cos(a0), sin(a0)) * r, p + Vector2(cos(a1), sin(a1)) * r, h, h, h, col)

	## A solid of revolution round p, from its lowest ring up: rings are [radius, height]. Each
	## facet is shaded by its slope against the light (flat colours, low-poly).
	func lathe(p: Vector2, rings: Array, col: Color, segs: int, turn := 0.0) -> void:
		for k in rings.size() - 1:
			var r0: float = rings[k][0]
			var h0: float = rings[k][1]
			var r1: float = rings[k + 1][0]
			var h1: float = rings[k + 1][1]
			for sg in segs:
				var a0 := turn + TAU * sg / segs
				var a1 := turn + TAU * (sg + 1) / segs
				var am := (a0 + a1) * 0.5
				# the facet's normal: outward, tipped up by how fast it narrows
				var n := Vector3(cos(am) * (h1 - h0), sin(am) * (h1 - h0), r0 - r1).normalized()
				if (h1 - h0) < 0.0:
					n = -n
				var lit := maxf(0.0, n.dot(World.LIGHT.normalized()))
				var shade := col.darkened(0.42 - lit * 0.42) if lit < 1.0 else col
				if n.z > 0.92:
					shade = shade.lightened(0.06)
				var d0 := Vector2(cos(a0), sin(a0))
				var d1 := Vector2(cos(a1), sin(a1))
				quad(p + d0 * r0, p + d1 * r0, p + d1 * r1, p + d0 * r1, h0, h0, h1, h1, shade)

	func node(mat: Material) -> MeshInstance2D:
		var mi := MeshInstance2D.new()
		mi.material = mat
		if v.is_empty():
			return mi
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mi.mesh = m
		return mi


class CarSprite:
	extends Node2D
	var car: Sim.Car
	var _va := INF
	var lean := 0.0  # metres the body sways sideways over its shadow (tall cars: Sim.CLASSES roll)

	func sync() -> void:
		position = Vector2(car.x, car.y)
		rotation = car.h
		# body lean (Guillaume, 2026-12-16: the ice pickups are tall and wallowy, they lean): the
		# body swings to the outside of the turn, by the cornering force, and settles slowly
		var roll: float = car.tun.get("roll", 0.0) if not car.tun.is_empty() else 0.0
		if roll > 0.0:
			var dt := get_process_delta_time()
			if _va != INF and dt > 0.0:
				var lat := car.s * Sim.wrap_angle(car.va - _va) / dt / Sim.G  # in g, + = turning right
				lean = lerpf(lean, -clampf(lat, -1.2, 1.2) * 0.2 * roll, clampf(dt * 4.0, 0.0, 1.0))
			_va = car.va
		queue_redraw()

	func _draw() -> void:
		var braking := car.drifting != 0 or car.throttle < 0.5
		var w := get_parent() as World
		if w and w.lift_cam > 0.0:
			Garage.draw_car_lifted(self, car.model, car.color, braking, World.SUN.rotated(-rotation), _lift.bind(w))
		else:
			Garage.draw_car(self, car.model, car.color, car.steer, braking, World.SUN.rotated(-rotation), false, false, lean)
		if car.is_player:
			if w and w.lift_cam > 0.0:
				draw_set_transform_matrix(_lift(Garage.BODY_H, w))
			draw_colored_polygon(PackedVector2Array([Vector2(-0.7, -0.38), Vector2(-1.1, 0), Vector2(-0.7, 0.38), Vector2(-0.88, 0)]), Color.WHITE)
			draw_set_transform_matrix(Transform2D.IDENTITY)

	## Where the car's outline h metres up is drawn under the tilted camera, in its own frame.
	func _lift(h: float, w: World) -> Transform2D:
		var s := w.lift_cam / maxf(w.lift_cam - h, 1.0)
		return Transform2D(0.0, Vector2(s, s), 0.0, (position - w.lift_nadir).rotated(-rotation) * (s - 1.0))

	func _round_rect(r: Rect2, rad: float, col: Color) -> void:
		draw_colored_polygon(World.round_rect_points(r, rad), col)


class Effects:
	extends Node2D
	var dust_col := Color(0.59, 0.47, 0.27)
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
					draw_circle(p, (0.6 + f * 2.2) * q[5], Color(dust_col, 0.4 * (1.0 - f)))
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
	var avoid: Array = []  # [centre, radius]: where the spectators stand, no trees there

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
			if avoid.any(func(z): return p.distance_to(z[0]) < z[1] + r):
				continue
			var cols: Array = world.theme.props
			items.append([p, r, cols[rng.randi() % cols.size()]])

	var _mesh: MeshInstance2D
	var _lifted := false

	## Under the tilted camera the trees, bushes and rocks stand up (a low-poly mesh, built the
	## first time); from straight above they stay the flat discs.
	func set_lifted(on: bool) -> void:
		if on == _lifted:
			return
		_lifted = on
		if on and _mesh == null:
			_mesh = _build_mesh()
			add_child(_mesh)
		if _mesh:
			_mesh.visible = on
		queue_redraw()

	func _build_mesh() -> MeshInstance2D:
		var lm := LiftMesh.new()
		var kind: String = world.theme.kind
		var low: float = world.theme.get("prop_h", 1.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(world.track.def.id) + 13
		var shapes := []  # [centre, tiers (each a list of [radius, height] rings), colour, sides, turn, trunk height, shadow height]
		for it in items:
			var p: Vector2 = it[0]
			var r: float = it[1]
			var col: Color = it[2]
			var turn := rng.randf() * TAU
			var rings := []
			var trunk := 0.0
			if kind == "rock" or low < 0.5 and col.s < 0.15:
				var vr := r * rng.randf_range(0.55, 0.8)
				rings = [[r, 0.0], [r * 0.86, vr * 0.5], [r * 0.5, vr * 0.92], [0.0, vr]]
				shapes.append([p, [rings], col, 7, turn, 0.0, vr * 0.5])
				continue
			if kind == "pine" and low >= 0.5:
				var base := 0.9
				var ht := r * rng.randf_range(2.4, 3.0)
				var tier := (ht - base) / 2.2
				for k in 3:
					var b := base + k * tier * 0.6
					rings.append([[r * (1.0 - 0.24 * k), b], [r * (0.42 - 0.1 * k), b + tier * 0.75], [0.0, b + tier]])
				shapes.append([p, rings, col, 9, turn, base + 0.3, ht * 0.5])
				continue
			# a broadleaf crown (heather and bushes: low and wide, no trunk)
			var hb := (1.6 + r * 0.35) * low
			var vr2 := r * 0.95 * (low if low < 0.5 else 1.0)
			var hc := hb + vr2 * 0.5
			for a in [-0.55, 0.0, 0.5, 0.95, 1.3, PI / 2.0]:
				rings.append([r * cos(a), hc + vr2 * sin(a)])
			trunk = hb + 0.4 if low >= 0.5 else 0.0
			shapes.append([p, [rings], col, 11, turn, trunk, hc])
		# shadows first, all on the ground, then each shape from its trunk up
		for sh in shapes:
			var r: float = sh[1][0][0][0]  # the lowest ring of the first tier
			lm.disc(sh[0] + World.SUN * sh[6] * 0.7, r, 0.0, Color(0, 0, 0, 0.16), 14)
		for sh in shapes:
			var p: Vector2 = sh[0]
			var tr: float = sh[5]
			if tr > 0.0:
				lm.lathe(p, [[0.32, 0.0], [0.3, tr]], Color("#5b4532"), 5, sh[4])
			for tier in sh[1]:
				lm.lathe(p, tier, sh[2], sh[3], sh[4])
		return lm.node(world.lift_mat)

	## Flat, clean shapes: one flat shadow, the crown in one colour, one lighter flat disc on top.
	func _draw() -> void:
		if _lifted:
			return
		for it in items:
			var p: Vector2 = it[0]
			var r: float = it[1]
			draw_circle(p + Vector2(r * 0.3, r * 0.4), r, Color(0, 0, 0, 0.16), true, -1.0, true)
		for it in items:
			var p: Vector2 = it[0]
			var r: float = it[1]
			draw_circle(p, r, it[2], true, -1.0, true)
			draw_circle(p - Vector2(r, r) * 0.18, r * 0.55, Color(it[2]).lightened(0.14), true, -1.0, true)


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

	## Where the boards stand: [sample, position, stripes].
	static func boards(tr: Sim.Track) -> Array:
		var out := []
		for k in tr.corners:
			var entry: int = k[0]
			var dir: float = k[2]
			var grade: int = k[4]
			var side := -dir * (tr.wall + 3.2)  # the outside of the bend, behind the tyre wall
			if grade >= 2:
				for b in 3:
					var i := (entry - roundi((30.0 + 30.0 * b) / tr.ds) + tr.n) % tr.n
					if Sim.locate(tr, tr.pos(i, side).x, tr.pos(i, side).y)[2] > tr.wall + 1.5:  # not on another stretch
						out.append([i, tr.pos(i, side), b])
		return out

	static func spots(tr: Sim.Track) -> Array[Vector2]:
		var out: Array[Vector2] = []
		for bd in boards(tr):
			out.append(bd[1])
		return out

	func _draw() -> void:
		for bd in boards(t):
			var i: int = bd[0]
			var b: int = bd[2]
			draw_set_transform(bd[1], t.heading(i), Vector2.ONE * 1.6)
			draw_rect(Rect2(-0.7 + 0.25, -1.3 + 0.3, 1.4, 2.6), Color(0, 0, 0, 0.25))
			draw_rect(Rect2(-0.7, -1.3, 1.4, 2.6), Color("#f4f4f0"))
			for st in b + 1:
				draw_rect(Rect2(-0.55 + st * 0.4, -1.1, 0.22, 2.2), Color("#1b1b1e"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The clipping points of the judged bends (Drift.zones), as in a real drift competition: a
## striped post just off the inside edge at the apex, and a short painted line along the edge
## either side of it, the stretch a car passing close to the post earns its line marks on.
class ClipMarks:
	extends Node2D
	var t: Sim.Track

	static func new_for(tr: Sim.Track) -> ClipMarks:
		var m := ClipMarks.new()
		m.t = tr
		return m

	func _draw() -> void:
		var reach := roundi(Drift.CLIP_NEAR * 3.0 / t.ds)
		for zd in Drift.zones(t):
			var a: int = zd.apex
			var dir: float = zd.dir
			# the painted clipping line, just inside the road edge, fading out at its ends
			for k in range(-reach, reach):
				var i := (a + k + t.n) % t.n
				var i2 := (i + 1) % t.n
				var fade := 1.0 - absf(k + 0.5) / reach
				var col := Color(1, 1, 1, 0.75 * fade) if ((k + reach) / 3) % 2 == 0 else Color(1, 0.42, 0.07, 0.85 * fade)
				draw_line(t.pos(i, dir * (t.half - 0.5)), t.pos(i2, dir * (t.half - 0.5)), col, 0.7)

	## The posts: a white ring round orange (it stands out on the kerb's red and white), a shadow.
	## A real post with height: from straight above only its top shows, as it always did; under
	## the tilted camera it stands up, striped orange and white.
	func posts(mat: Material) -> MeshInstance2D:
		var lm := LiftMesh.new()
		const H := 1.8
		var spots := []
		for zd in Drift.zones(t):
			spots.append(t.pos(zd.apex, zd.dir * (t.half + 1.0)))
		for p in spots:
			lm.disc(p + World.SUN * 0.9, 1.2, 0.0, Color(0, 0, 0, 0.28), 20)
		for p in spots:
			for k in 4:
				var h0 := H * k / 4.0
				var h1 := H * (k + 1) / 4.0
				lm.lathe(p, [[1.2, h0], [1.2, h1]], Color("#ff6a13") if k % 2 == 0 else Color("#f4f4f0"), 20)
			lm.disc(p, 1.2, H, Color("#1b1b1e"), 20)
			lm.disc(p, 1.0, H, Color("#f4f4f0"), 20)
			lm.disc(p, 0.75, H, Color("#ff6a13"), 20)
			lm.disc(p, 0.3, H, Color("#f4f4f0"), 20)
		return lm.node(mat)


## The NEXT clipping point, shown well before the bend (Guillaume, 2026-12-14: "when entering a
## corner, I don't know if there's going to be an apex point to hit"). For the bend the followed
## car comes to next:
##  - from GUIDE_LEAD metres before the apex, an orange arrow on the frame of the screen points at
##    its post (EdgeArrow), growing and brightening as the apex nears, gone once the post is on
##    screen. The direction only, never the line to take (a dotted line along Drift.drift_line was
##    tried first: "That makes it too easy. Just point the direction of the incoming apex point,
##    don't show the trajectory"; then an arrow beside the car, which he wanted "on the frame of
##    the screen" with "some kind of effect that gives an indication of distance"). A bend without
##    a post gets no arrow;
##  - an orange target at the post, the size of the full-marks distance (Drift.CLIP_NEAR), steady;
##  - passing close: the target bursts white (all the line marks) or orange (some).
## All of it is on the ground, nothing on the screen's HUD.
class ClipGuide:
	extends Node2D
	const GUIDE_LEAD := 160.0  # m before the apex the pointer shows
	var w: World
	var target := -1          # zone index whose post is next (-1: none)
	var _closest := INF       # the followed car's closest pass to the target so far
	var _bursts: Array = []   # [pos, age, colour]
	var _t := 0.0
	var _zones: Array = []

	var _edge: EdgeArrow

	static func new_for(world: World) -> ClipGuide:
		var g := ClipGuide.new()
		g.w = world
		var layer := CanvasLayer.new()  # screen space, under the HUD (layer 5)
		layer.layer = 4
		g.add_child(layer)
		g._edge = EdgeArrow.new()
		layer.add_child(g._edge)
		g._zones = Drift.zones(world.track)
		return g

	## The zone whose apex the car at sample i comes to next (still before it, or in a later bend).
	static func next_zone(t: Sim.Track, zl: Array, i: int) -> int:
		var best := -1
		var best_d := t.n + 1
		for zi in zl.size():
			var d: int = (int(zl[zi].apex) - i + t.n) % t.n
			if d < best_d:
				best_d = d
				best = zi
		return best

	func tick(dt: float) -> void:
		_t += dt
		var c: Sim.Car = w.focus
		var t: Sim.Track = w.track
		if c == null or t == null or _zones.is_empty() or w.race == null:
			if target >= 0 or not _bursts.is_empty():
				target = -1
				_bursts.clear()
				queue_redraw()
			return
		# a few samples of grace past the apex, so a car level with the post still has it as target
		var grace := roundi(4.0 / t.ds)
		var nz := next_zone(t, _zones, (c.idx - grace + t.n) % t.n)
		if target >= 0:
			_closest = minf(_closest, Vector2(c.x, c.y).distance_to(_zones[target].clip))
		if nz != target:
			if target >= 0 and _closest < Drift.CLIP_FAR:
				var full := _closest <= Drift.CLIP_NEAR
				_bursts.append([_zones[target].clip, 0.0, Color.WHITE if full else Ui.accent])
			target = nz
			_closest = INF
		for b in _bursts:
			b[1] += dt
		_bursts = _bursts.filter(func(b): return b[1] < 0.6)
		queue_redraw()

	func _draw() -> void:
		var t: Sim.Track = w.track
		var c: Sim.Car = w.focus
		for b in _bursts:
			var f: float = b[1] / 0.6
			var col: Color = b[2]
			draw_arc(b[0], Drift.CLIP_NEAR + f * 6.0, 0, TAU, 40, Color(col, 0.9 * (1.0 - f)), 0.9 * (1.0 - f) + 0.2, true)
		if target < 0 or c == null:
			_edge.hide_it()
			return
		var zd: Dictionary = _zones[target]
		var apex: int = zd.apex
		var to_apex: int = (apex - c.idx + t.n) % t.n
		if to_apex > t.n / 2:
			to_apex = 0  # level with the post (the grace above)
		var cp: Vector2 = zd.clip
		_edge.show_for(cp, Vector2(c.x, c.y), to_apex * t.ds, GUIDE_LEAD)
		# the target: a steady orange disc and ring round the post, the full-marks distance, plainer
		# far off and stronger as the apex nears (no pulsing: Guillaume, 2026-12-14)
		var near := clampf(1.0 - (to_apex * t.ds - 15.0) / (GUIDE_LEAD + 30.0), 0.35, 1.0)
		draw_circle(cp, Drift.CLIP_NEAR, Color(Ui.accent, 0.3 * near), true, -1.0, true)
		draw_arc(cp, Drift.CLIP_NEAR, 0, TAU, 40, Color(Ui.accent, 0.95 * near), 0.45, true)


## The arrow on the screen's frame pointing at the next clipping post (see ClipGuide). It sits
## where the line from the car to the post leaves the screen (the frame's top runs under the HUD's
## top row, so it never hides behind the speed or the map), kept off the rounded corners, and
## points along that line. Distance: from far (GUIDE_LEAD along the road) to near it grows from
## 0.75x to 1.3x and goes from half see-through to solid orange. Hidden while the post itself is on
## screen (its target takes over).
class EdgeArrow:
	extends Node2D
	const EDGE := 26.0     # px from the screen's edge to the arrow's tip
	const CORNER := 130.0  # px kept clear at each corner (rounded screens)
	const SIZE := 48.0     # px, the arrow's length at 1x
	const TOP_BAND := 300.0  # px at the top kept for the HUD (speed, score, map): the frame starts under it
	var _show := false
	var _at := Vector2.ZERO
	var _dir := Vector2.UP
	var _k := 0.0          # 0 far .. 1 near
	var _a := 0.0          # opacity

	func hide_it() -> void:
		if _show:
			_show = false
			queue_redraw()

	func show_for(post: Vector2, car: Vector2, along: float, lead: float) -> void:
		var xf := get_viewport().get_canvas_transform()
		var view := get_viewport().get_visible_rect().size
		var sp := xf * post
		var sc := xf * car
		var ins := Ui.safe_insets(get_viewport())
		var top := TOP_BAND + ins.x
		var r := Rect2(Vector2(EDGE, top), view - Vector2(EDGE * 2.0, top + EDGE + ins.y))
		var fade_in := clampf((lead - along) / 15.0, 0.0, 1.0)
		if fade_in <= 0.0 or r.has_point(sp) or (sp - sc).length() < 1.0:
			hide_it()
			return
		# where the car-to-post line leaves the frame
		var d := (sp - sc).normalized()
		var tmax := INF
		if d.x > 0.0: tmax = minf(tmax, (r.end.x - sc.x) / d.x)
		if d.x < 0.0: tmax = minf(tmax, (r.position.x - sc.x) / d.x)
		if d.y > 0.0: tmax = minf(tmax, (r.end.y - sc.y) / d.y)
		if d.y < 0.0: tmax = minf(tmax, (r.position.y - sc.y) / d.y)
		var p := sc + d * maxf(tmax, 0.0)
		# off the corners: slide along the edge it is on
		var on_side := absf(p.x - r.position.x) < 0.5 or absf(p.x - r.end.x) < 0.5
		if on_side:
			p.y = clampf(p.y, r.position.y + CORNER, r.end.y - CORNER)
		else:
			p.x = clampf(p.x, r.position.x + CORNER, r.end.x - CORNER)
		_at = p
		_dir = (sp - p).normalized()
		_k = clampf(1.0 - along / lead, 0.0, 1.0)
		_a = fade_in * lerpf(0.55, 1.0, _k)
		_show = true
		queue_redraw()

	func _draw() -> void:
		if not _show:
			return
		var s := SIZE * lerpf(0.75, 1.3, _k)
		var f := _dir
		var sd := Vector2(-f.y, f.x)
		var tip := _at
		var pts := PackedVector2Array([tip, tip - f * s + sd * s * 0.62, tip - f * s * 0.62, tip - f * s - sd * s * 0.62])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(2, 3))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.3 * _a))
		# a white rim so it reads on the orange kerbs and sand too
		var rim := PackedVector2Array(pts)
		rim.append(pts[0])
		draw_colored_polygon(pts, Color(Ui.accent, _a))
		draw_polyline(rim, Color(1, 1, 1, 0.9 * _a), 3.0, true)


class Stand:
	extends Node2D
	static func new_for(t: Sim.Track, _rng: RandomNumberGenerator) -> Stand:
		var s := Stand.new()
		var gi := roundi(30.0 / t.ds)
		s.position = t.pos(gi, -(t.wall + 9.0))
		s.rotation = t.heading(gi)
		return s

	## Flat and tidy from above: the grandstand's tiers (its spectators are World.Crowd), a white
	## roof edge. The tiers step up away from the road, which shows under the tilted camera.
	func mesh(mat: Material) -> MeshInstance2D:
		var lm := LiftMesh.new()
		var q := func(x0: float, y0: float, x1: float, y1: float) -> Array:
			return [transform * Vector2(x0, y0), transform * Vector2(x1, y0), transform * Vector2(x1, y1), transform * Vector2(x0, y1)]
		var top := row_h(0) + 0.6
		var off := World.SUN.rotated(-rotation) * top * 0.6
		var sh: Array = q.call(-30 + off.x, -5.7 + off.y, 30 + off.x, 4.5 + off.y)
		lm.quad(sh[0], sh[1], sh[2], sh[3], 0, 0, 0, 0, Color(0, 0, 0, 0.18))
		var body := Color("#9aa1ab")
		var side := body.darkened(0.25)
		# the back wall and the two ends, up to each tier
		var b: Array = q.call(-30, -5.7, 30, -5.7)
		lm.quad(b[0], b[1], b[1], b[0], 0, 0, top, top, side)
		for row in ROWS:
			var y0 := row_y(row) - 1.05 if row > 0 else -5.7
			var y1 := row_y(row) + 1.05 if row < ROWS - 1 else 4.5
			for x in [-30.0, 30.0]:
				var e: Array = q.call(x, y0, x, y1)
				lm.quad(e[0], e[3], e[3], e[0], 0, 0, row_h(row), row_h(row), side)
			# the riser in front of this tier, down to the next one (or the ground)
			var r: Array = q.call(-30, y1, 30, y1)
			var below := row_h(row + 1) if row < ROWS - 1 else 0.0
			lm.quad(r[0], r[1], r[1], r[0], below, below, row_h(row), row_h(row), body.darkened(0.12))
		for row in ROWS:
			var h := row_h(row)
			var y0 := row_y(row) - 1.05 if row > 0 else -4.5
			var y1 := row_y(row) + 1.05 if row < ROWS - 1 else 4.5
			var a: Array = q.call(-30, y0, 30, y1)
			lm.quad(a[0], a[1], a[2], a[3], h, h, h, h, body)
			var seat: Array = q.call(-29.4, row_y(row) - 0.95, 29.4, row_y(row) + 0.95)
			lm.quad(seat[0], seat[1], seat[2], seat[3], h, h, h, h, Color("#b4bac3") if row % 2 == 0 else Color("#a8aeb8"))
		# the white roof edge along the back, a little higher
		var rf: Array = q.call(-30, -5.7, 30, -4.5)
		lm.quad(rf[0], rf[1], rf[1], rf[0], top - 0.6, top - 0.6, top, top, Color("#c9ced4"))
		lm.quad(rf[0], rf[1], rf[2], rf[3], top, top, top, top, Color("#e9ecef"))
		var mi := lm.node(mat)
		mi.transform = transform.affine_inverse()  # the corners above are already on the map
		return mi

	const ROWS := 4

	## A tier's height above the ground: the back row is the highest.
	static func row_h(row: int) -> float:
		return 0.9 + (ROWS - 1 - row) * 0.75

	## A row's middle, across the stand (+y: toward the road).
	static func row_y(row: int) -> float:
		return -3.3 + row * 2.1


## The spectators (Guillaume, 2026-12-07: "Put round living people in the public"): round people
## seen from above, filling the grandstand and standing in groups behind a fence on the outside of
## the big corners, where the cars slide toward them. They are alive: they bob and look around, and
## turn, jump and wave as a car comes by (`shaders/spectator.gdshader`). One MultiMesh: the whole
## crowd is a single draw, animated on the GPU; the game only hands it the cars' positions.
class Crowd:
	extends Node2D
	const HALF := 1.5  # the quad each person is drawn on: half its size, metres
	const SHIRTS := [Color("#e74c3c"), Color("#f1c40f"), Color("#3498db"), Color("#f4f4f0"), Color("#2ecc71"),
		Color("#9b59b6"), Color("#ff7f2a"), Color("#ff5fa2"), Color("#1abc9c"), Color("#2c3e50"), Color("#e84393")]
	const MAX_GROUPS := 7

	var t: Sim.Track
	var gravel := false
	var zones: Array = []  # [centre, radius] of each group and the stand: kept clear of trees
	var fences: Array[PackedVector2Array] = []
	var _people: Array = []  # [pos, facing, phase, look, seated, shirt]
	var _signs: Array[Vector2] = []  # the corner boards: nobody stands on them
	var _rng := RandomNumberGenerator.new()
	var _mm: MultiMeshInstance2D
	var _cars := PackedVector2Array()
	static var _mat: ShaderMaterial

	func build(tr: Sim.Track, on_gravel: bool, stand: Node2D) -> void:
		t = tr
		gravel = on_gravel
		_rng.seed = hash(tr.def.id) + 11
		if stand:
			_fill_stand(stand)
		_signs = CornerSigns.spots(t)
		var near_start := roundi(70.0 / t.ds)
		var picks: Array = t.corners.duplicate()
		picks.sort_custom(func(a, b): return a[4] > b[4] or (a[4] == b[4] and a[3] < b[3]))
		var taken: Array[int] = []
		for k in picks:
			if taken.size() >= MAX_GROUPS:
				break
			var apex: int = k[1]
			if _gap(apex, 0) < near_start or taken.any(func(o): return _gap(apex, o) < roundi(60.0 / t.ds)):
				continue
			taken.append(apex)
			var grade: int = k[4]
			var n := (18 + grade * 8) + (8 if gravel else 0)
			_group(apex, -float(k[2]), 18.0 + grade * 4.0, 4.5 if gravel else 3.5, n)
		_make_mesh()

	## Samples between two indices, round the loop.
	func _gap(a: int, b: int) -> int:
		var d := absi(a - b)
		return mini(d, t.n - d)

	func _fill_stand(stand: Node2D) -> void:
		var xf := stand.transform
		var face := stand.rotation + PI / 2.0  # the stand's +y looks at the road
		for row in Stand.ROWS:
			var x := -28.8
			while x < 28.8:
				if _rng.randf() > 0.1:  # a few empty seats
					var p := xf * Vector2(x + _rng.randf_range(-0.08, 0.08), Stand.row_y(row) + _rng.randf_range(-0.12, 0.12))
					_add(p, face + _rng.randf_range(-0.2, 0.2), 1.0, Stand.row_h(row))
				x += 1.4
		zones.append([xf * Vector2.ZERO, 32.0])

	## A loose group on one side of the road round sample i0: `len` metres along it, `depth`
	## deep, behind a fence (tape on a rally stage).
	func _group(i0: int, side: float, len: float, depth: float, count: int) -> void:
		var front := t.wall + 3.4
		var centre := t.pos(i0, side * (front + depth * 0.5))
		var reach := len * 0.5 + depth + 2.0
		# the road elsewhere on a track that folds back near here
		var foreign := PackedVector2Array()
		var own := roundi((reach + t.wall * 2.0 + 12.0) / t.ds)
		for i in t.n:
			if _gap(i, i0) > own and t.pos(i).distance_to(centre) < reach + t.wall + 4.0:
				foreign.append(t.pos(i))
		var clear := func(p: Vector2) -> bool:
			for f in foreign:
				if f.distance_to(p) < t.wall + 2.5:
					return false
			return true
		var placed: Array[Vector2] = []
		for attempt in count * 5:
			if placed.size() >= count:
				break
			var along := _rng.randf_range(-len * 0.5, len * 0.5)
			var i := (i0 + roundi(along / t.ds) + t.n) % t.n
			var off := front + depth * pow(_rng.randf(), 1.6)  # thicker at the fence
			var p := t.pos(i, side * off) + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 0.4
			if not clear.call(p) or placed.any(func(o): return o.distance_to(p) < 1.3) or _signs.any(func(o): return o.distance_to(p) < 4.5):
				continue
			placed.append(p)
			_add(p, (t.pos(i) - p).angle() + _rng.randf_range(-0.35, 0.35), 0.0)
		if placed.is_empty():
			return
		zones.append([centre, reach])
		# the fence: from end to end of the group, a little before the front row
		var line := PackedVector2Array()
		var a := roundi((-len * 0.5 - 2.0) / t.ds)
		var b := roundi((len * 0.5 + 2.0) / t.ds)
		for s in range(a, b + 1):
			var p := t.pos((i0 + s + t.n) % t.n, side * (front - 1.0))
			if clear.call(p) and not _signs.any(func(o): return o.distance_to(p) < 2.5):
				line.append(p)
			elif line.size() > 1:
				fences.append(line)
				line = PackedVector2Array()
			else:
				line.clear()
		if line.size() > 1:
			fences.append(line)

	## seat: the height they sit at in the stand (0 standing on the ground).
	func _add(p: Vector2, facing: float, seated: float, seat := 0.0) -> void:
		_people.append([p, facing, _rng.randf(), _rng.randf(), seated, SHIRTS[_rng.randi() % SHIRTS.size()], seat])

	func _make_mesh() -> void:
		if _people.is_empty():
			return
		if _mat == null:
			_mat = ShaderMaterial.new()
			_mat.shader = load("res://shaders/spectator.gdshader")
		var quad := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-HALF, -HALF), Vector2(HALF, -HALF), Vector2(HALF, HALF), Vector2(-HALF, HALF)])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = _people.size()
		for k in _people.size():
			var q: Array = _people[k]
			mm.set_instance_transform_2d(k, Transform2D(q[1], q[0]))
			mm.set_instance_color(k, Color(q[5], q[6] / 10.0))  # alpha: the seat's height / 10 (spectator.gdshader)
			mm.set_instance_custom_data(k, Color(q[2], q[3], q[3], q[4]))
		_mm = MultiMeshInstance2D.new()
		_mm.multimesh = mm
		_mm.material = _mat
		add_child(_mm)

	## The tilted camera (World._update_lift): people stand up from the ground and the stand.
	func lift(nadir: Vector2, cam_h: float) -> void:
		if _mat == null:
			return
		_mat.set_shader_parameter("nadir", global_transform * nadir)
		_mat.set_shader_parameter("cam_h", cam_h)

	## Where the cars are, for the people to watch (every frame: one shader parameter).
	func watch(cars: Array) -> void:
		if _mat == null:
			return
		_cars.resize(mini(cars.size(), 8))
		for k in _cars.size():
			var c: Sim.Car = cars[k]
			_cars[k] = global_transform * Vector2(c.x, c.y)
		_mat.set_shader_parameter("cars", _cars)
		_mat.set_shader_parameter("car_n", _cars.size())

	func _draw() -> void:
		for f in fences:
			if gravel:
				# rally tape, red and white
				for k in f.size() - 1:
					draw_line(f[k], f[k + 1], Color("#e23b2e") if k % 2 == 0 else Color("#f4f4f0"), 0.16)
			else:
				draw_polyline(f, Color(0, 0, 0, 0.18), 0.5)
				draw_polyline(f, Color("#f4f4f0"), 0.22)
				for k in range(0, f.size(), 3):
					draw_circle(f[k], 0.2, Color("#5d636b"))
