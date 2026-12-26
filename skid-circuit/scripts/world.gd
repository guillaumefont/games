class_name World
extends Node2D
## The race seen from above: ground, track, scenery, skid marks, dirt, cars, particles, and the
## camera. Units are metres (the camera's zoom makes them pixels). The static track is built
## once as meshes; the skid marks are kept in chunks so only the newest one is redrawn.

## Each circuit's colours. "sand" is the bare strip beside the road, "wall" the menus' and bridges' accent,
## "kerb2" every other bend's kerb. "stone": rocks, dark and light. "sun": metres of shadow per metre of height,
## "shade": the share of each colour the shade keeps (linear; View3D._tint_shade), "glow": the sun's colour at
## the picture's edge. What stands round the road is in Scenery.LANDS.
const THEMES := {
	"harbour": {"grass": Color("#5d955c"), "grass2": Color("#528649"), "road": Color("#756680"), "props": [Color("#2f6b52"), Color("#458658"), Color("#6a9f58")], "wall": Color("#ee5c48"), "sand": Color("#935645"), "kind": "tree",
		"stone": [Color("#5d5a6c"), Color("#a39aa0")], "kerb2": Color("#2f8a5b"), "sun": Vector2(1.26, 1.68), "shade": Color(0.27, 0.25, 0.5)},
	"pines": {"grass": Color("#6f9a4c"), "grass2": Color("#648d43"), "road": Color("#626a80"), "props": [Color("#2f6a3c"), Color("#3a7a45"), Color("#7fa04c")], "wall": Color("#2e86de"), "sand": Color("#7d5b43"), "kind": "pine",
		"stone": [Color("#565f70"), Color("#9fa6ac")], "kerb2": Color("#2f6fb5"), "sun": Vector2(1.33, 1.61), "shade": Color(0.24, 0.27, 0.5)},
	"desert": {"grass": Color("#dfb87c"), "grass2": Color("#d2a96c"), "road": Color("#79656f"), "props": [Color("#a2583c"), Color("#bf7547"), Color("#d99c64")], "wall": Color("#f39c12"), "sand": Color("#b9774c"), "kind": "rock",
		"stone": [Color("#8c4d3a"), Color("#d99a6a")], "kerb2": Color("#1f8f93"), "sun": Vector2(1.33, 1.68), "shade": Color(0.36, 0.25, 0.42)},
	# rally stages (gravel): "dust" colours the clouds the cars throw up, "skid" the grooves they cut,
	# "green" how much grass grows on the road
	"forest": {"grass": Color("#557f3e"), "grass2": Color("#4d7638"), "road": Color("#a68559"), "props": [Color("#24533a"), Color("#3a7145"), Color("#6f9447")], "wall": Color("#e0b85c"), "sand": Color("#76543a"), "kind": "pine", "dust": Color(0.72, 0.6, 0.42), "skid": Color(0.42, 0.31, 0.19), "green": 1.0,
		"stone": [Color("#54565c"), Color("#9b9890")], "kerb2": Color("#d99a2b"), "sun": Vector2(1.26, 1.68), "shade": Color(0.26, 0.26, 0.45)},
	"quarry": {"grass": Color("#e0a974"), "grass2": Color("#d29a66"), "road": Color("#b0603c"), "props": [Color("#8c4432"), Color("#a9583c"), Color("#cf8254")], "wall": Color("#f2f0ea"), "sand": Color("#94492f"), "kind": "rock", "dust": Color(0.8, 0.5, 0.33), "skid": Color(0.45, 0.2, 0.12), "green": 0.0,
		"stone": [Color("#7a3f33"), Color("#cc835c")], "kerb2": Color("#2f7f92"), "sun": Vector2(1.33, 1.68), "shade": Color(0.36, 0.24, 0.4)},
	# frozen lakes (ice tracks): snow beside a pale blue sheet of ice; the studs cut white scratches and
	# a slide throws up a fine spray of snow and ice
	"lake": {"grass": Color("#dbe5ee"), "grass2": Color("#e4ecf2"), "road": Color("#94bfd6"), "props": [Color("#2c5a45"), Color("#356b52"), Color("#264d3c")], "wall": Color("#1f6fb2"), "sand": Color("#bdd0e0"), "kind": "pine", "dust": Color(0.94, 0.97, 1.0), "skid": Color(0.96, 0.99, 1.0, 0.7),
		"stone": [Color("#5a6274"), Color("#98a1ae")], "kerb2": Color("#2f6fae"), "sun": Vector2(1.33, 1.75), "shade": Color(0.36, 0.46, 0.72), "glow": Color(1.0, 0.8, 0.6)},
	"glacier": {"grass": Color("#d6e2ec"), "grass2": Color("#dde7ee"), "road": Color("#84b5d0"), "props": [Color("#7d8a96"), Color("#6c7884"), Color("#8e9aa5")], "wall": Color("#e2402f"), "sand": Color("#b4cbdc"), "kind": "rock", "dust": Color(0.94, 0.97, 1.0), "skid": Color(0.96, 0.99, 1.0, 0.7),
		"stone": [Color("#4f586b"), Color("#8b95a5")], "kerb2": Color("#2b87b8"), "sun": Vector2(1.33, 1.75), "shade": Color(0.33, 0.45, 0.74), "glow": Color(1.0, 0.8, 0.6)},
	# moorland for the dirt-only Moor Snake: olive heath, peaty track, heather clumps and grey stones
	"heath": {"grass": Color("#8c8a55"), "grass2": Color("#827f50"), "road": Color("#7f6048"), "props": [Color("#4c5a34"), Color("#687040"), Color("#98964f")], "wall": Color("#e8e2d0"), "sand": Color("#5a4636"), "kind": "tree", "dust": Color(0.62, 0.52, 0.4), "skid": Color(0.33, 0.24, 0.17), "green": 0.8,
		"stone": [Color("#5e5c68"), Color("#a8a3a4")], "kerb2": Color("#80488a"), "sun": Vector2(1.33, 1.68), "shade": Color(0.3, 0.27, 0.48)},
	"snow": {"grass": Color("#dce4ec"), "grass2": Color("#e3e9ee"), "road": Color("#686e85"), "props": [Color("#2c5a45"), Color("#356b52"), Color("#264d3c")], "wall": Color("#c0392b"), "sand": Color("#a9b5c6"), "kind": "pine", "snowy": true,
		"stone": [Color("#565d70"), Color("#979fae")], "kerb2": Color("#2f6fb5"), "sun": Vector2(1.33, 1.75), "shade": Color(0.36, 0.44, 0.7), "glow": Color(1.0, 0.8, 0.6)},
}

## Each circuit's own light, over its theme's (Guillaume, 2026-12-26, on Circuit Superstars' "athmespheric lighting":
## "What can we do in that regard that is cheap at runtime"; after Harbour Hook: "Yes, and every circuit").
## "sunlight": the sun's colour (Bake.SUNLIGHT), "shade" and "glow" as in THEMES, "clouds": how much sun a passing cloud
## takes; "canopy": the share of the lap in the shade of tall trees that only the bake sees, "casts": which kind
## (broad crowns over the road if not said; others stand beside it). Changed canopy, casts, shade or sun? Bake again.
const MOODS := {
	# desert sunset, gold morning; their dirt: hot dust, red dusk
	"driftpark": {"canopy": 0.45, "casts": "acacia", "clouds": 0.45, "sunlight": Vector3(1.42, 0.94, 0.62), "shade": Color(0.34, 0.2, 0.46), "glow": Color(1.0, 0.45, 0.28)},
	"mesa": {"canopy": 0.4, "casts": "acacia", "clouds": 0.5, "sunlight": Vector3(1.42, 1.08, 0.62), "shade": Color(0.32, 0.26, 0.48), "glow": Color(1.0, 0.7, 0.32)},
	"driftpark-dirt": {"canopy": 0.35, "casts": "acacia", "clouds": 0.4, "sunlight": Vector3(1.3, 1.1, 0.78), "shade": Color(0.38, 0.26, 0.38), "glow": Color(1.0, 0.74, 0.4)},
	"mesa-dirt": {"canopy": 0.4, "casts": "acacia", "clouds": 0.5, "sunlight": Vector3(1.36, 0.95, 0.72), "shade": Color(0.34, 0.2, 0.45), "glow": Color(1.0, 0.42, 0.28)},
	# storm clouds breaking up over the quarry, a windy sky over the moor
	"quarrysweep": {"canopy": 0.3, "casts": "acacia", "clouds": 0.75, "sunlight": Vector3(1.34, 1.12, 0.84), "shade": Color(0.3, 0.25, 0.44), "glow": Color(1.0, 0.72, 0.42)},
	"moorsnake": {"clouds": 0.8, "sunlight": Vector3(1.5, 1.16, 0.78), "shade": Color(0.27, 0.27, 0.52), "glow": Color(1.0, 0.76, 0.5)},
	# late afternoon at the harbour, fresh morning in the pines, low sun through the forests
	"harbourhook": {"canopy": 0.72, "clouds": 0.55, "sunlight": Vector3(1.62, 1.12, 0.74), "shade": Color(0.27, 0.225, 0.5), "glow": Color(1.0, 0.56, 0.3)},
	"pinering": {"canopy": 0.7, "casts": "pine", "clouds": 0.55, "sunlight": Vector3(1.48, 1.24, 0.86), "shade": Color(0.2, 0.28, 0.53), "glow": Color(1.0, 0.82, 0.54)},
	"harbourhook-dirt": {"canopy": 0.7, "clouds": 0.45, "sunlight": Vector3(1.6, 1.12, 0.66), "shade": Color(0.27, 0.24, 0.45), "glow": Color(1.0, 0.56, 0.3)},
	"pinering-dirt": {"canopy": 0.7, "casts": "pine", "clouds": 0.5, "sunlight": Vector3(1.55, 1.2, 0.66), "shade": Color(0.22, 0.27, 0.46), "glow": Color(1.0, 0.72, 0.36)},
	"snowsnake-dirt": {"canopy": 0.6, "clouds": 0.55, "sunlight": Vector3(1.42, 1.18, 0.82), "shade": Color(0.22, 0.28, 0.5), "glow": Color(1.0, 0.82, 0.56)},
	"timberflick": {"canopy": 0.8, "clouds": 0.35, "sunlight": Vector3(1.72, 1.26, 0.68), "shade": Color(0.21, 0.25, 0.43), "glow": Color(1.0, 0.72, 0.36)},
	# snow and ice: pink dawn, clear cold morning, broken cloud, polar sunset
	"snowsnake": {"canopy": 0.55, "casts": "pine", "clouds": 0.45, "sunlight": Vector3(1.27, 0.97, 0.88), "shade": Color(0.35, 0.38, 0.74), "glow": Color(1.0, 0.62, 0.58)},
	"frozenlake": {"canopy": 0.5, "casts": "pine", "clouds": 0.4, "sunlight": Vector3(1.2, 1.06, 0.86), "shade": Color(0.29, 0.42, 0.74), "glow": Color(1.0, 0.84, 0.6)},
	"glacier": {"clouds": 0.7, "sunlight": Vector3(1.18, 1.08, 0.96), "shade": Color(0.29, 0.44, 0.75), "glow": Color(0.95, 0.9, 0.8)},
	"polarring": {"canopy": 0.4, "casts": "pine", "clouds": 0.5, "sunlight": Vector3(1.32, 0.9, 0.78), "shade": Color(0.34, 0.35, 0.74), "glow": Color(1.0, 0.52, 0.45)},
}

signal landed(hardness: float)  # the followed car came down from a jump (0..1)

const SKID_CHUNK := 400
const SKID_CHUNKS := 18

var track: Sim.Track
var theme: Dictionary
var gravel := false  # a rally stage: dust behind every car, grooves instead of rubber
var ice := false  # a frozen lake: snow spray off a slide, white scratches instead of rubber
var race: Sim.Race
var bounds := Rect2()
var cam: Camera2D
## The race is always seen in 3D (Guillaume, 2026-12-21: "make 3d the only model"): the camera turns
## with the car, tipped forward so more road shows ahead, and View3D draws that view in perspective.
## The flat cameras (classic, look-ahead, north up) and the Camera setting are gone; git keeps them.
const TILT_R := 0.6  # depth of the screen's bottom row over its top row (see View3D._place_camera)
const TILT_CAR_Y := 0.68  # where the car sits down the tilted screen (0 top, 1 bottom)
var view3d: View3D
var zoom_mul := 1.0
var shake := 0.0
var kick := 0.0
var focus: Sim.Car  # the car the camera follows

var _ground: Node2D
var _props: Props
var _skid_nodes: Array[SkidChunk] = []
var _skid_cur := 0
var _skid_over: Array[SkidChunk] = []  # marks laid on bridges and jumps (drawn on the raised road)
var _skid_over_cur := 0
var _fx_over: Effects  # smoke and dust up there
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
	_skid_over.clear()
	_fx_over = null
	_deck = null
	_bridge_shadow = null
	_prev_wheels.clear()
	track = t
	theme = THEMES.get(t.def.get("theme", "pines"), THEMES.pines).merged(MOODS.get(t.def.id.trim_suffix("-r"), {}), true)
	gravel = t.def.get("surface", "tarmac") == "gravel"
	ice = t.def.get("surface", "tarmac") == "ice"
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
		_mark_colours(sk)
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
	props.visibility_layer = View3D.FLAT_ONLY
	add_child(props)
	_props = props
	_fx = Effects.new()
	_fx.dust_col = theme.get("dust", _fx.dust_col)
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var puff := GradientTexture2D.new()
	puff.gradient = fade
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	_fx.soft = puff
	add_child(_fx)
	if _deck:
		# what cars leave on a bridge or a jump lies on the raised road, not on the ground below
		for k in SKID_CHUNKS / 3:
			var so := SkidChunk.new()
			_mark_colours(so)
			_deck.add_child(so)
			_skid_over.append(so)
		_skid_over_cur = 0
		_fx_over = Effects.new()
		_fx_over.dust_col = theme.get("dust", _fx.dust_col)
		_fx_over.soft = _fx.soft
		_deck.add_child(_fx_over)
		_on_layer(_deck, View3D.DECK_LAYER)
	move_child(props, -1)  # canopies over everything on the ground
	night = null
	if Night.wanted():
		night = Night.new()
		night.visibility_layer = View3D.FLAT_ONLY  # its lamp posts stand up in the 3D view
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
	# the 3D view: every race is seen through it (off behind the menus)
	view3d = View3D.new()
	view3d.world = self
	add_child(view3d)
	visibility_layer = View3D.WORLD_LAYER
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
	for so in _skid_over:
		so.clear()
	_fx.parts.clear()
	if _fx_over:
		_fx_over.parts.clear()
	_prev_wheels.clear()
	for c in r.cars:
		var s := CarSprite.new()
		s.car = c
		s.visibility_layer = View3D.FLAT_ONLY
		add_child(s)
		move_child(s, _fx.get_index())
		_car_nodes.append(s)
	if night:
		night.set_cars(r.cars)
	if view3d:
		view3d.set_race(r)


# ---------------------------------------------------------------------------------------
# The static track

## Which level the road meshes being built are for: 0 the ground, 1 the bridges (-1 all).
var _layer := -1


func _mark_colours(c: SkidChunk) -> void:
	c.col = theme.get("skid", c.col)
	if gravel:
		c.lip = (theme.sun as Vector2).normalized() * 0.2
		c.lip_col = Color((theme.road as Color).lightened(0.3), 0.4)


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


## A strip along the tyre walls, from o1 to o2 metres outside them (they close in at a crossing).
func _wall_band(sg: float, o1: float, o2: float, col: Color) -> MeshInstance2D:
	var t := track
	var verts := PackedVector2Array()
	for i in t.n:
		if _layer >= 0 and t.over[i] != _layer:
			continue
		var j := (i + 1) % t.n
		var a1 := t.pos(i, sg * (t.wall_at[i] + o1))
		var a2 := t.pos(i, sg * (t.wall_at[i] + o2))
		var b1 := t.pos(j, sg * (t.wall_at[j] + o1))
		var b2 := t.pos(j, sg * (t.wall_at[j] + o2))
		verts.append_array([a1, a2, b2, a1, b2, b1])
	return _tri_mesh(verts, col)


func _tri_mesh(verts: PackedVector2Array, col: Color) -> MeshInstance2D:
	var mi := MeshInstance2D.new()
	if verts.is_empty():
		return mi
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = m
	mi.modulate = col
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
	# the ground level; the bridges are built after, over it
	_layer = 0
	# an earth verge along the road's edge, grass from there to the barrier (Scenery) and a dark line under
	# it, the road, kerbs on the bends, edge lines
	for sg in [-1.0, 1.0]:
		if not gravel:  # a dirt road frays into the grass by itself
			_ground.add_child(_band_mesh(sg * t.half, sg * (t.half + VERGE), func(_i): return th.sand))
		_ground.add_child(_wall_band(sg, 0.05, 0.75, th.grass.darkened(0.35)))
	_road_surface(_ground)
	_layer = 1
	if t.over.count(1) > 0:
		_build_bridges()
	_layer = -1
	_ground.add_child(StartLine.new_for(t))
	var signs := CornerSigns.new_for(t)
	signs.visibility_layer = View3D.FLAT_ONLY
	_ground.add_child(signs)
	var posts := ClipMarks.new_for(t)
	posts.visibility_layer = View3D.FLAT_ONLY
	_ground.add_child(posts)
	_stand = Stand.new_for(t, _rng)
	_stand.visibility_layer = View3D.FLAT_ONLY
	_ground.add_child(_stand)


## The raised road (Guillaume, 2026-12-23: the road crosses itself, a bridge on tarmac, a jump on
## dirt; Sim._find_bridges): its surface drawn flat from above, like the ground, on its own
## visibility layer. View3D lays that picture on the deck and builds everything that stands up. Behind
## the menus, seen flat, it is simply drawn over the road below, with a shadow as long as it is high.
var _stand: Stand
var _deck: Node2D
var _bridge_shadow: Node2D
const OVER_EDGE := 1.0  # m past the railing: the deck's edge


static func _on_layer(n: CanvasItem, layer: int) -> void:
	n.visibility_layer = layer
	for c in n.get_children():
		if c is CanvasItem:
			_on_layer(c, layer)


func _build_bridges() -> void:
	var t := track
	if t.dips:
		_build_ice_roof()
		return
	_bridge_shadow = Node2D.new()
	_bridge_shadow.z_index = 1
	var top := 0.0
	for v in t.hgt:
		top = maxf(top, v)
	var verts := PackedVector2Array()
	for i in t.n:
		var j := (i + 1) % t.n
		if t.over[i] != 1 or t.over[j] != 1:
			continue
		var oi := Vector2(1.8, 2.6) * t.hgt[i] / top
		var oj := Vector2(1.8, 2.6) * t.hgt[j] / top
		var wi := t.wall_at[i] + OVER_EDGE
		var wj := t.wall_at[j] + OVER_EDGE
		var a1 := t.pos(i, -wi) + oi
		var a2 := t.pos(i, wi) + oi
		var b1 := t.pos(j, -wj) + oj
		var b2 := t.pos(j, wj) + oj
		verts.append_array([a1, a2, b2, a1, b2, b1])
	_bridge_shadow.add_child(_tri_mesh(verts, Color(0, 0, 0, 0.22)))
	_on_layer(_bridge_shadow, View3D.FLAT_ONLY)
	add_child(_bridge_shadow)
	_deck = Node2D.new()
	_deck.z_index = 2
	for sg in [-1.0, 1.0]:
		var side: Color = theme.road.darkened(0.12) if t.jumps else Color("#8d939b")
		_deck.add_child(_wall_band(sg, t.half - t.wall_at[t.crossings[0][1]] - 0.1, OVER_EDGE, side))
	_road_surface(_deck)
	if t.jumps:
		_jump_deck()
	add_child(_deck)


## Ice: the road above runs level across the tunnel's roof (Sim._dip_road). Here the clear ice of the
## roof is painted for View3D to lay over the tunnel see-through, and flat, behind the menus, the
## tunnel is a blue shade over the road that dips.
func _build_ice_roof() -> void:
	var t := track
	var x: Array = t.crossings[0]
	var w := t.half + Sim.UNDER_WALL + 1.5
	var reach := roundi(Sim.tunnel_half(t, x[0], x[1]) / t.ds)
	var verts := PackedVector2Array()
	for m in range(-reach, reach):
		var i: int = (x[0] + m + t.n) % t.n
		var j := (i + 1) % t.n
		verts.append_array([t.pos(i, -w), t.pos(i, w), t.pos(j, w), t.pos(i, -w), t.pos(j, w), t.pos(j, -w)])
	_bridge_shadow = Node2D.new()
	_bridge_shadow.z_index = 1
	_bridge_shadow.add_child(_tri_mesh(verts, Color("#2b86b8", 0.45)))
	_on_layer(_bridge_shadow, View3D.FLAT_ONLY)
	add_child(_bridge_shadow)
	_deck = Node2D.new()
	_deck.z_index = 2
	var o := t.half + Sim.OVER_WALL + OVER_EDGE
	_deck.add_child(_band_mesh(-o, o, func(_i): return GLASS_ICE))
	# long white cracks and polished streaks: the whiter, the less see-through (View3D)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t.def.id.trim_suffix("-r")) + 7
	var cracks := PackedVector2Array()
	var streaks := PackedVector2Array()
	var over := []
	for i in t.n:
		if t.glass[i] == 1:
			over.append(i)
	var line := func(to: PackedVector2Array, a: Vector2, b: Vector2, half: float) -> void:
		var n := (b - a).orthogonal().normalized() * half
		to.append_array([a - n, a + n, b + n, a - n, b + n, b - n])
	for q in 11:
		var p := t.pos(over[rng.randi() % over.size()], rng.randf_range(-t.half, t.half))
		var a := rng.randf() * TAU
		for k in 5:
			a += rng.randf_range(-0.7, 0.7)
			var e := p + Vector2(cos(a), sin(a)) * rng.randf_range(1.2, 3.2)
			if Sim.locate(t, e.x, e.y, x[1], 40)[2] > t.half + 1.5 or t.glass[Sim.locate(t, e.x, e.y, x[1], 40)[0]] == 0:
				break
			line.call(cracks, p, e, lerpf(0.13, 0.04, k / 4.0))
			p = e
	for q in 16:
		var i: int = over[2 + rng.randi() % maxi(1, over.size() - 5)]
		var off := rng.randf_range(-t.half, t.half) * 0.9
		line.call(streaks, t.pos(i, off), t.pos((i + 1) % t.n, off + 0.4), rng.randf_range(0.1, 0.35))
	_deck.add_child(_tri_mesh(streaks, Color("#c4ecf8")))
	_deck.add_child(_tri_mesh(cracks, Color.WHITE))
	add_child(_deck)


const GLASS_ICE := Color("#8fd8f0")  # the clear ice of a tunnel's roof


## A dirt jump's own marks: a timber deck over the road below and a painted board across each lip,
## so the take-off reads from far away.
func _jump_deck() -> void:
	var t := track
	var planks := PackedVector2Array()
	var gaps := PackedVector2Array()
	var boards := PackedVector2Array()
	var stripes := PackedVector2Array()
	var top := 0.0
	for v in t.hgt:
		top = maxf(top, v)
	var up := func(i: int) -> bool: return t.hgt[(i + t.n) % t.n] >= top - 0.001
	# a patch of the deck between samples i and i + 1 (f0..f1 of the way), from o0 to o1 across
	var across := func(i: int, f0: float, f1: float, o0: float, o1: float) -> PackedVector2Array:
		var j := (i + 1) % t.n
		var a0 := t.pos(i, o0).lerp(t.pos(j, o0), f0)
		var a1 := t.pos(i, o1).lerp(t.pos(j, o1), f0)
		var b0 := t.pos(i, o0).lerp(t.pos(j, o0), f1)
		var b1 := t.pos(i, o1).lerp(t.pos(j, o1), f1)
		return PackedVector2Array([a0, a1, b1, a0, b1, b0])
	for i in t.n:
		if not up.call(i) or not up.call(i + 1):
			continue
		var o: float = t.wall_at[i] + OVER_EDGE
		planks.append_array(across.call(i, 0.0, 1.0, -o, o))
		for k in 3:
			gaps.append_array(across.call(i, k / 3.0, k / 3.0 + 0.07, -o, o))
		# the lips: the first and last metre of the deck
		for lip in [[not up.call(i - 1), 0.0, 0.5], [not up.call(i + 2), 0.5, 1.0]]:
			if lip[0]:
				boards.append_array(across.call(i, lip[1], lip[2], -t.half, t.half))
				var w := t.width / 10.0
				for q in 5:
					stripes.append_array(across.call(i, lip[1], lip[2], -t.half + q * 2.0 * w, -t.half + (q * 2.0 + 1.0) * w))
	_deck.add_child(_tri_mesh(planks, Color("#a47c4f")))
	_deck.add_child(_tri_mesh(gaps, Color("#7a5936")))
	_deck.add_child(_tri_mesh(boards, Color("#f4f4f0")))
	_deck.add_child(_tri_mesh(stripes, Color("#ff6a13")))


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
	if gravel:
		_dirt_road(parent)
	else:
		parent.add_child(_band_mesh(-t.half, t.half, always.call(th.road)))
	if ice:
		_ice_glaze(parent)
	if gravel:
		_dirt_tracks(parent)
	elif _layer == 0:
		_worn_marks(parent)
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


## Dirt stages: the whole road, from the grass on one side to the grass on the other, is one strip drawn by
## shaders/dirt_road.gdshader (Guillaume, 2026-12-25: "The dirt road could still be improved"; it was flat
## stripes with ruled edges, like a carpet): packed ground where cars drive, loose stones and earth where nobody
## does, and a ragged edge; the tracks on it are _dirt_tracks. It is lit in relief from the circuit's own sun, by
## shade of colour alone: the road stays matt. Looks only: grip is unchanged.
const DIRT_SHADER := preload("res://shaders/dirt_road.gdshader")
const DIRT_TEX := preload("res://ground/dirt.webp")
const DIRT_OUT := 4.5  # metres past the road's edge that the strip reaches: all grass by then
const DIRT_LOOP := 64.0  # the shader's patterns along the road repeat every so many metres
const DIRT_COLS := 6


func _dirt_road(parent: Node2D) -> void:
	var t := track
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var ph := float(hash(t.def.id.trim_suffix("-r")) % 1000)
	# whole loops round the lap, so nothing breaks at the start line
	var stretch := roundf(t.n * t.ds / DIRT_LOOP) * DIRT_LOOP / t.n
	# the packed ground leans to where cars drive, and wanders
	var mids := PackedFloat32Array()
	for i in t.n:
		var a := TAU * i / t.n
		mids.append(clampf(t.line_d[i] * 0.45 + sin(a * 9.0 + ph) * 0.7 + sin(a * 23.0 + ph * 2.0) * 0.35, -t.half * 0.6, t.half * 0.6))
	var wide := t.half + DIRT_OUT
	var corner := func(i: int, k: int, along: float) -> void:
		var o := lerpf(-wide, wide, float(k) / DIRT_COLS)
		verts.append(t.pos(i, o))
		uvs.append(Vector2(o, along * stretch))
		cols.append(Color(mids[i] / t.half * 0.5 + 0.5, 0.0, 0.0))
	for i in t.n:
		if _layer >= 0 and t.over[i] != _layer:
			if _layer == 1 or (t.over[(i + 1) % t.n] != 0 and t.over[(i - 1 + t.n) % t.n] != 0):
				continue  # the ground's road runs on a step under a jump's foot, so no gap shows
		var j := (i + 1) % t.n
		for k in DIRT_COLS:
			for c in [[i, k, i], [i, k + 1, i], [j, k + 1, i + 1], [i, k, i], [j, k + 1, i + 1], [j, k, i + 1]]:
				corner.call(c[0], c[1], c[2])
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance2D.new()
	mi.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = DIRT_SHADER
	mat.set_shader_parameter("dirt_tex", DIRT_TEX)
	mat.set_shader_parameter("clouds", View3D.noise_tex(256, 0.018))
	mat.set_shader_parameter("half_w", t.half)
	mat.set_shader_parameter("road", theme.road)
	mat.set_shader_parameter("earth", theme.sand)
	mat.set_shader_parameter("grass", theme.grass)
	mat.set_shader_parameter("stone", theme.stone[1])
	mat.set_shader_parameter("green", theme.get("green", 0.0))
	mat.set_shader_parameter("throw", (theme.sun as Vector2).normalized())
	mi.material = mat
	parent.add_child(mi)


## The tracks past cars left on a dirt road (Guillaume, 2026-12-25, about two ruts that ran all round the lap:
## "awkward. They should be scattered around the apex" as on tarmac, "more pronounced", and seen between the bends
## too; then "they should focus on apex but scatter in between"). Every past car has its own way round the whole
## lap: all of them close to each clipping post, and anywhere across the road between, so the tracks draw together
## at each apex and fan out and cross after it. Sliding, all four wheels cut a track of their own; straight on, the
## front ones run in the rear ones'. Each is a groove: a
## dark bed, and the wall that faces the sun lit. Seeded by the track id. Looks only.
const DIRT_PASSES := 7  # cars whose tracks run the whole lap
const DIRT_SLIDES := 5  # and more that only show for a stretch of each bend, round its clipping post
const TRACK_STEP := 2  # samples per piece of track


func _dirt_tracks(parent: Node2D) -> void:
	var t := track
	var n := t.n
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(t.def.id) + ":tracks")
	var dark := (theme.road as Color).lerp(theme.sand, 0.6).darkened(0.4)
	var pale := (theme.road as Color).lightened(0.3)
	var throw := (theme.sun as Vector2).normalized()
	var lim := t.half - 0.5
	var steps := n / TRACK_STEP
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for p in DIRT_PASSES + DIRT_SLIDES:
		var short := p >= DIRT_PASSES
		var shown := PackedFloat32Array()
		shown.resize(steps)
		shown.fill(0.0 if short else 1.0)
		# where this car was across the road at a few places round the lap: [sample, metres across]
		var knots := []
		var slide := PackedFloat32Array()  # how sideways it was, + to the right
		slide.resize(steps + 1)
		for z: Dictionary in Drift.zones(t):
			var dir: float = z.dir
			var into: int = (z.apex - z.start + n) % n
			var out: int = (z.end - z.apex + n) % n
			var early := roundi(rng.randf_range(6.0, 26.0) / t.ds)
			var late := roundi(rng.randf_range(6.0, 26.0) / t.ds)
			var miss := pow(rng.randf(), 1.5) * 2.6
			knots.append([z.apex - into - early, rng.randf_range(-0.85, 0.6) * dir * t.half])
			knots.append([z.apex + roundi(rng.randf_range(-7.0, 7.0) / t.ds), dir * (t.half - 1.3 - miss)])
			knots.append([z.apex + out + late, rng.randf_range(-0.85, 0.6) * dir * t.half])
			# a long bend is not one arc: the car drifts in and out along it
			for side in [-1, 1]:
				var q := roundi(rng.randf_range(22.0, 36.0) / t.ds)
				while q < (into if side < 0 else out):
					knots.append([z.apex + side * q, dir * rng.randf_range(-0.75, 0.75) * t.half])
					q += roundi(rng.randf_range(20.0, 36.0) / t.ds)
			if short:
				var mid: int = z.apex + roundi(rng.randf_range(-22.0, 18.0) / t.ds)
				var reach := roundi(rng.randf_range(11.0, 26.0) / t.ds)
				for q in range(-reach, reach + 1):
					shown[posmod(mid + q, n) / TRACK_STEP % steps] = minf(1.0, 2.0 * (1.0 - absf(q) / reach))
			var angle := rng.randf_range(0.6, 1.2) * dir
			for q in range(-into - early, out + late + 1):
				var k := posmod(z.apex + q, n) / TRACK_STEP
				var u := float(q + into + early) / (into + early + out + late)
				slide[k] = angle * minf(1.0, sin(u * PI) * 1.6)
		for k in 6:  # and somewhere on the straights
			knots.append([rng.randi() % n, rng.randf_range(-0.8, 0.8) * t.half])
		for k in knots:
			k[0] = posmod(k[0], n)
		var fixed := knots.slice(0, -6)
		var room := roundi(30.0 / t.ds)
		knots = fixed + knots.slice(-6).filter(func(k: Array) -> bool:
			return fixed.all(func(f: Array) -> bool: return absi(posmod(k[0] - f[0] + n / 2, n) - n / 2) > room))
		knots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var line := PackedFloat32Array()
		line.resize(steps + 1)
		for k in knots.size():
			var a: Array = knots[k]
			var b: Array = knots[(k + 1) % knots.size()]
			var gap := posmod(b[0] - a[0], n)
			for q in gap:
				if (a[0] + q) % n % TRACK_STEP == 0:
					line[(a[0] + q) % n / TRACK_STEP] = lerpf(a[1], b[1], smoothstep(0.0, 1.0, float(q) / gap))
		# no kinks where two knots fell close together
		for again in 3:
			var sharp := line.duplicate()
			var r := roundi(4.0 / t.ds / TRACK_STEP)
			for k in steps:
				var sum := 0.0
				for q in range(-r, r + 1):
					sum += sharp[posmod(k + q, steps)]
				line[k] = sum / (2 * r + 1)
		var depth := rng.randf_range(0.5, 1.0)
		var ph := rng.randf() * 100.0
		for wheel in 4:
			var front := wheel >= 2
			var side := -0.8 if wheel % 2 == 0 else 0.8
			var w := rng.randf_range(0.17, 0.25)
			var before := -1
			for k in steps + 1:
				var i := (k % steps) * TRACK_STEP
				var s := slide[k % steps]
				var sideways := minf(absf(s), 1.0)
				# worn away in places, deepest where it slid
				var a := shown[k % steps] * depth * (0.55 + 0.45 * sideways) * clampf(0.7 + 0.4 * sin(k * 0.13 + ph + wheel) + 0.3 * sin(k * 0.043 + ph * 1.7), 0.0, 1.0)
				if front:
					a *= smoothstep(0.25, 0.7, sideways) * 0.8
				if a < 0.02 or (_layer >= 0 and t.over[i] != _layer):
					before = -1
					continue
				var o := clampf(line[k % steps] + side + (s * 1.3 if front else 0.0), -lim, lim)
				# across the groove: its bed, and either side the wall, pale if it faces the sun
				var sun := t.nx[i] * throw.x + t.ny[i] * throw.y
				var at := verts.size()
				for e in [[-2.6, pale, 0.0], [-1.5, pale, 0.75 * maxf(0.0, -sun)], [-0.8, dark, 0.85], [0.8, dark, 0.85], [1.5, pale, 0.75 * maxf(0.0, sun)], [2.6, pale, 0.0]]:
					verts.append(t.pos(i, o + e[0] * w))
					cols.append(Color(e[1], e[2] * a))
				if before >= 0:
					for c in 5:
						idx.append_array([before + c, before + c + 1, at + c + 1, before + c, at + c + 1, at + c])
				before = at
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance2D.new()
	mi.mesh = m
	parent.add_child(mi)


## Ice tracks: a ploughed sheet of ice. Snow dusts its edges (whiter, fading into the banks), the
## middle is polished glassy and paler where the cars run, and a few long darker streaks of clear ice
## run along it. Soft-edged, one strip a few quads wide. Looks only: grip is the same everywhere.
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


## Old tyre marks laid down over the years, as on a real track (Guillaume, 2026-12-17: "not an
## Apex guide at all", "you have no guarantee that it's the best course", "not as defined as the
## tire tracks that you put when you play ... quite shaded because it has been worn out over the
## years"). Through every judged bend (Drift.zones, so they meet its clipping post) ten past
## slides, each with its own turn-in, apex distance from the post (a few clipped it, most did not),
## exit and angle, so they fan out and cross instead of drawing one line. Every mark is a soft strip,
## faint, broken up along its length; a wide rubbered haze sits under them. Rubber on tarmac,
## scratches on ice; dirt has its own (_dirt_tracks). Seeded by the track id: a track always wears the same marks.
## Looks only: the sim's grip ignores them.
const WORN_PASSES := 10
const WORN_STEP := 2  # samples per strip segment


func _worn_marks(parent: Node2D) -> void:
	var t := track
	var zl := Drift.zones(t)
	if zl.is_empty():
		return
	var N := t.n
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(t.def.get("id", "")) + ":worn")
	var col: Color = theme.get("skid", Color(0.09, 0.09, 0.1))
	var strength := 1.5
	if ice:
		strength = 1.7
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var lim := t.half - 0.35
	# one soft strip: offsets and alphas per sample along idx (each a list of the same length)
	var strip := func(idx: Array, off: Array, alpha: Array, half_w: float) -> void:
		for k in idx.size() - 1:
			var a0: float = alpha[k]
			var a1: float = alpha[k + 1]
			if a0 <= 0.003 and a1 <= 0.003:
				continue
			var i: int = idx[k]
			var j: int = idx[k + 1]
			if t.over[i] != 0 or t.over[j] != 0:
				continue
			var o0: float = off[k]
			var o1: float = off[k + 1]
			var ci := Color(col, a0)
			var cj := Color(col, a1)
			var ei := Color(col, 0.0)
			var ej := Color(col, 0.0)
			var m0 := t.pos(i, o0)
			var m1 := t.pos(j, o1)
			for sd in [-1.0, 1.0]:
				var e0 := t.pos(i, o0 + sd * half_w)
				var e1 := t.pos(j, o1 + sd * half_w)
				verts.append_array([m0, e0, e1, m0, e1, m1])
				cols.append_array([ci, ei, ej, ci, ej, cj])
	var span := func(a: int, b: int) -> int: return (b - a + N) % N
	for zd: Dictionary in zl:
		var dir: float = zd.dir
		var zlen: int = span.call(zd.start, zd.end)
		var lead := roundi(22.0 / t.ds)
		# the haze: a broad faint band of rubber where most cars slid, widest at the apex
		var hz_i := []
		var hz_o := []
		var hz_a := []
		var h0: int = (zd.start - lead + N) % N
		var hn: int = zlen + lead * 2
		for q in range(0, hn + 1, WORN_STEP):
			var i: int = (h0 + q) % N
			var f := float(q) / hn
			var to_apex := float(q - span.call(h0, zd.apex))
			var g := clampf(1.0 - absf(to_apex) / maxf(1.0, hn * 0.55), 0.0, 1.0)
			hz_i.append(i)
			hz_o.append(lerpf(-dir * (t.half - 3.0), dir * (t.half - 2.6), g * g * (3.0 - 2.0 * g)))
			hz_a.append(0.05 * strength * sin(f * PI) * (0.7 + 0.3 * sin(q * 0.11 + rng.randf() * 0.5)))
		strip.call(hz_i, hz_o, hz_a, 2.4)
		for p in WORN_PASSES:
			# this slide's own line: turn-in, apex and exit points with their offsets
			var in_at: int = (zd.start - roundi(lead * rng.randf_range(0.5, 1.4)) + N) % N
			var apex_at: int = (zd.apex + roundi(rng.randf_range(-6.0, 6.0) / t.ds) + N) % N
			var out_at: int = (zd.end + roundi(lead * rng.randf_range(0.4, 1.5))) % N
			var miss := pow(rng.randf(), 0.8) * minf(4.5, t.half * 0.7)  # metres off the post at the apex
			var o_in := -dir * (t.half - rng.randf_range(1.2, 4.5))
			var o_ap := dir * (t.half - 1.2 - miss)
			var o_out := -dir * (t.half - rng.randf_range(1.0, 5.0))
			var n_in: int = span.call(in_at, apex_at)
			var n_out: int = span.call(apex_at, out_at)
			if n_in > N / 2 or n_out > N / 2 or n_in + n_out < 4:
				continue
			var total: int = n_in + n_out
			var angle := rng.randf_range(0.6, 1.0)  # how sideways: spreads the front wheels' marks out
			var depth := rng.randf_range(0.35, 1.0) * strength  # how much rubber this one left
			var ph := rng.randf() * 100.0
			var idx := []
			var off := []
			var env := []
			var slide := []
			for q in range(0, total + 1, WORN_STEP):
				var i: int = (in_at + q) % N
				var o: float
				if q <= n_in:
					var f := float(q) / maxf(1.0, n_in)
					o = lerpf(o_in, o_ap, f * f * (3.0 - 2.0 * f))
				else:
					var f := float(q - n_in) / maxf(1.0, n_out)
					o = lerpf(o_ap, o_out, f * f * (3.0 - 2.0 * f))
				var u := float(q) / total
				idx.append(i)
				off.append(o)
				# fades in at the turn-in, strongest past the apex, worn away towards the exit
				var e := clampf(u / 0.25, 0.0, 1.0) * clampf((1.0 - u) / 0.35, 0.0, 1.0)
				# broken up: worn patches where the marks all but vanish
				var brk := 0.55 + 0.3 * sin(q * 0.23 + ph) + 0.25 * sin(q * 0.071 + ph * 1.7)
				env.append(e * clampf(brk, 0.0, 1.0))
				slide.append(sin(clampf(u, 0.0, 1.0) * PI))
			# rear wheels (two lines a track apart), then the fronts, swung out by the slide
			for wheel in 4:
				var side := -0.8 if wheel % 2 == 0 else 0.8
				var front := wheel >= 2
				var wo := []
				var wa := []
				for k in idx.size():
					var o: float = off[k] + side
					if front:
						o += dir * angle * 1.1 * float(slide[k])  # the tail swings out: the fronts run inside the rears
					wo.append(clampf(o, -lim, lim))
					var a: float = float(env[k]) * depth * (0.075 if not front else 0.045)
					if front:
						a *= float(slide[k])
					wa.append(a)
				strip.call(idx, wo, wa, rng.randf_range(0.22, 0.34))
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
const VERGE := 2.7  # metres of bare earth beside the road
func _kerb_mesh(o1: float, o2: float, kerb_on: PackedByteArray) -> MeshInstance2D:
	var t := track
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var om := (o1 + o2) / 2.0
	var run := 0.0  # metres along this run of kerb
	var own := false  # every other bend's kerb is red, the rest the theme's own colour
	for i in t.n:
		var j := (i + 1) % t.n
		if kerb_on[i] == 0 or (_layer >= 0 and t.over[i] != _layer):
			if run > 0.0:
				own = not own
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
			var col: Color = Color("#f2f0ea") if stripe % 2 == 0 else (theme.kerb2 if own else Color("#d63a2f"))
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
	if clip_guide and not (view3d and view3d.intro):  # no burst for the drive up to the grid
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
		if prev.size() == 2 and c.skid > 0.12 and c.surface != "grass":
			_add_skid(prev[0], wl, c.skid, c.level == 1)
			_add_skid(prev[1], wr, c.skid, c.level == 1)
		_prev_wheels[c] = PackedVector2Array([wl, wr])
		var fx: Effects = _fx_over if c.level == 1 and _fx_over else _fx
		if c.land > 0.0:
			_landing(c, fx)
		if c.air:
			c.hit = 0.0
			continue  # nothing touches the ground
		var spd := Vector2(c.vx, c.vy)
		if gravel:
			# gravel: every car trails dust, a slide throws up a cloud
			var sl := spd.length()
			if sl > 8.0 and _rng.randf() < 0.2 + c.skid * 0.45:
				var w := wl if _rng.randf() < 0.5 else wr
				fx.puff(w, -spd * 0.08 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 2.0, "dust", 0.55 + c.skid * 0.8 + sl / 80.0)
		elif ice:
			# ice: a slide throws a fine spray of snow and ice off the studs
			if c.skid > 0.25 and _rng.randf() < c.skid * 0.3:
				var w := wl if _rng.randf() < 0.5 else wr
				fx.puff(w, -spd * 0.05 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, "dust", 0.3 + c.skid * 0.45)
		elif c.skid > 0.35 and _rng.randf() < c.skid * 0.3:
			fx.puff(wl if _rng.randf() < 0.5 else wr, spd * 0.2, "smoke", 0.8 + c.skid)
		if gravel or ice:
			pass  # its dust is above
		elif c.surface == "grass" and spd.length() > 6.0 and _rng.randf() < 0.5:
			fx.puff(rear, -spd * 0.1 + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, "dust", 1.0)
		elif c.grip < 0.8 and spd.length() > 10.0 and _rng.randf() < 0.25:
			fx.puff(rear, -spd * 0.05, "dust", 0.6)  # dirt kicked up off the road
		if c.draft > 0.3 and c.is_player and _rng.randf() < c.draft * 0.6:
			var p := Vector2(c.x, c.y) + Vector2(ch, sh) * _rng.randf_range(2.0, 10.0) + Vector2(-sh, ch) * _rng.randf_range(-2.5, 2.5)
			fx.puff(p, -spd * 0.6, "streak", 1.0)
		if c.hit > 0.15:
			for k in int(6 * c.hit):
				fx.puff(Vector2(c.x, c.y) + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 3.0, Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 14.0, "spark", 1.0)
			if c == focus and c.hit > 0.3:
				shake = maxf(shake, (c.hit - 0.3) * 0.5)  # a short, small bump on a real knock
		c.hit = 0.0  # consumed: one burst per knock (it was never cleared, so the shake never stopped)
	_fx.step(dt)
	if _fx_over:
		_fx_over.step(dt)
	_crowd.watch(race.cars)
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


## Down from a jump: a burst of dust from the wheels, bigger the harder it lands, and a small bump
## of the camera for your own car.
func _landing(c: Sim.Car, fx: Effects) -> void:
	var k := clampf(c.land / 9.0, 0.0, 1.0)
	c.land = 0.0
	if k < 0.2:
		return
	var fwd := Vector2(c.vx, c.vy)
	for q in int(26 * k):
		var a := _rng.randf() * TAU
		var d := Vector2(cos(a), sin(a))
		fx.puff(Vector2(c.x, c.y) + d * 1.4, d * _rng.randf_range(2.0, 7.0) + fwd * 0.25, "dust", 0.6 + k * 0.9)
	if c == focus:
		shake = maxf(shake, k * 0.22)
		landed.emit(k)


func _add_skid(a: Vector2, b: Vector2, alpha: float, over := false) -> void:
	if over and not _skid_over.is_empty():
		var so := _skid_over[_skid_over_cur]
		if so.count() >= SKID_CHUNK:
			_skid_over_cur = (_skid_over_cur + 1) % _skid_over.size()
			so = _skid_over[_skid_over_cur]
			so.clear()
		so.add(a, b, alpha)
		return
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
	if view3d:
		view3d.set_active(true)
	# the faster you go the more road you see: the view widens with speed, so a sharp bend after
	# a straight shows up in time. The camera follows only the car (Guillaume, 2026-12-05:
	# a lean toward the road ahead felt weird)
	# zoomed in ~15% (Guillaume, 2026-12-07: "zoom in a bit more"), still widening with speed
	var span: float = (12.0 + spd * 0.5 + kick * 6.0) * zoom_mul
	span *= 0.8 + 0.2 / maxf(0.5, minf(view.x, view.y) / maxf(view.x, view.y))
	# tilted: the picture is magnified where the car sits, so take in that much more around it
	# and the car keeps its size
	var tz := _tilt_depth(TILT_CAR_Y)
	span /= tz
	var cur_span: float = minf(view.x, view.y) / cam.zoom.x
	var new_span := cur_span + (span - cur_span) * (1.0 - exp(-dt * 2.0))
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / new_span)
	var dir := atan2(p.vy, p.vx) if spd > 3.0 else p.h
	var tall := new_span * view.y / minf(view.x, view.y)  # the screen's height, in metres
	# the camera centre goes where the tilted car row lands in the flat picture
	var la := (1.0 - (tz - TILT_R) / (1.0 - TILT_R) - 0.5) * tall
	var target := Vector2(p.x, p.y) + Vector2(cos(dir), sin(dir)) * la
	cam.position = cam.position.lerp(target, 1.0 - exp(-dt * 6.0))
	var want := dir + PI / 2.0
	cam.rotation += Sim.wrap_angle(want - cam.rotation) * (1.0 - exp(-dt * 4.0))
	shake = maxf(0.0, shake - dt * 4.0)
	kick = maxf(0.0, kick - dt * 1.2)
	cam.offset = Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * shake * 1.6 if shake > 0.0 else Vector2.ZERO


## Depth (1 at the top row, TILT_R at the bottom) of the tilted screen's row at oy (0 top, 1 bottom).
func _tilt_depth(oy: float) -> float:
	return 1.0 / lerpf(1.0, 1.0 / TILT_R, oy)


func snap_camera() -> void:
	if focus == null:
		return
	cam.position = Vector2(focus.x, focus.y) + Vector2(cos(focus.h), sin(focus.h)) * 18.0
	cam.rotation = focus.h + PI / 2.0
	cam.zoom = Vector2.ONE * 12.0


## The camera where it will have settled behind a car at rest.
func settle_camera(view: Vector2) -> void:
	snap_camera()
	for k in 120:
		update_camera(0.05, view)


## Attract mode behind the menus: glide along the racing line.
func fly(t_sec: float, dt: float, view: Vector2) -> void:
	var i := int(t_sec * 18.0 / track.ds) % track.n
	cam.position = cam.position.lerp(Vector2(track.lx[i], track.ly[i]), minf(1.0, dt * 1.5))
	cam.rotation = 0.0
	cam.zoom = Vector2.ONE * (minf(view.x, view.y) / 90.0)
	if view3d:
		view3d.set_active(false)
	_fx.step(dt)
	if _crowd:
		_crowd.watch([])


## For the 3D view: the scenery the 2D world placed.
func props_node() -> Props:
	return _props if _props and is_instance_valid(_props) else null


func stand_node() -> Stand:
	return _stand if _stand and is_instance_valid(_stand) else null


func crowd_node() -> Crowd:
	return _crowd if _crowd and is_instance_valid(_crowd) else null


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
	var lip := Vector2.ZERO  # on dirt the tyres cut a groove: its far wall, this way (the way shadows fall), catches the sun
	var lip_col := Color.WHITE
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
		cols.append(Color(col, 0.12 + alpha * 0.3 if lip == Vector2.ZERO else 0.45 + alpha * 0.45))
		queue_redraw()

	func _draw() -> void:
		if pts.size() < 2:
			return
		if lip != Vector2.ZERO:
			draw_set_transform(lip)
			draw_multiline(pts, lip_col, 0.42)
			draw_set_transform(Vector2.ZERO)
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

	func sync() -> void:
		position = Vector2(car.x, car.y)
		rotation = car.h
		queue_redraw()

	func _draw() -> void:
		var braking := car.drifting != 0 or car.throttle < 0.5
		Garage.draw_car(self, car.model, car.color, car.steer, braking, Vector2(0.45, 0.6).rotated(-rotation), false, false)
		if car.is_player:
			draw_colored_polygon(PackedVector2Array([Vector2(-0.7, -0.38), Vector2(-1.1, 0), Vector2(-0.7, 0.38), Vector2(-0.88, 0)]), Color.WHITE)

	func _round_rect(r: Rect2, rad: float, col: Color) -> void:
		draw_colored_polygon(World.round_rect_points(r, rad), col)


class Effects:
	extends Node2D
	var dust_col := Color(0.59, 0.47, 0.27)
	var soft: Texture2D  # smoke and dust are soft puffs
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
				"smoke":  # thin and a little grey: thick white puffs made the road under them look wet
					var r: float = (1.0 + f * 3.4) * q[5]
					draw_texture_rect(soft, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.86, 0.83, 0.87, 0.4 * (1.0 - f) * (1.0 - f)))
				"dust":
					var r: float = (0.9 + f * 3.0) * q[5]
					draw_texture_rect(soft, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(dust_col, 0.8 * (1.0 - f)))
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

	## Flat, clean shapes: one flat shadow, the crown in one colour, one lighter flat disc on top.
	func _draw() -> void:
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
					if tr.over[i] == 1:
						continue  # no boards on a bridge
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
## striped post just off the inside edge at the apex (flat here; it stands up in the 3D view). The
## post alone marks the apex: its painted line along the edge went with the target and the arrow
## (Guillaume, 2026-12-17, see ClipGuide).
class ClipMarks:
	extends Node2D
	var t: Sim.Track

	static func new_for(tr: Sim.Track) -> ClipMarks:
		var m := ClipMarks.new()
		m.t = tr
		return m

	func _draw() -> void:
		for zd in Drift.zones(t):
			var a: int = zd.apex
			var dir: float = zd.dir
			# the post: a white ring round orange (it stands out on the kerb's red and white), a shadow
			var p := t.pos(a, dir * (t.half + 1.0))
			draw_circle(p + Vector2(0.4, 0.5), 1.2, Color(0, 0, 0, 0.28), true, -1.0, true)
			draw_circle(p, 1.2, Color("#1b1b1e"), true, -1.0, true)
			draw_circle(p, 1.0, Color("#f4f4f0"), true, -1.0, true)
			draw_circle(p, 0.75, Color("#ff6a13"), true, -1.0, true)
			draw_circle(p, 0.3, Color("#f4f4f0"), true, -1.0, true)


## Feedback at the clipping posts: passing close, the post bursts white (all the line marks) or
## orange (some). Nothing else marks the apex: an arrow on the screen's frame pointing at the next
## post and an orange target disc round it (2026-12-14) were removed on 2026-12-17 once the worn
## tyre marks laid on the tracks lead to the posts (Guillaume: "remove the arrow that points to the
## apex point. And remove the highlights around the apex points as well. Leave the barrel as a
## target, should be enough"). Never show the line to take.
class ClipGuide:
	extends Node2D
	var w: World
	var target := -1          # zone index whose post is next (-1: none)
	var _closest := INF       # the followed car's closest pass to the target so far
	var _bursts: Array = []   # [pos, age, colour]
	var _zones: Array = []

	static func new_for(world: World) -> ClipGuide:
		var g := ClipGuide.new()
		g.w = world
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
		for b in _bursts:
			var f: float = b[1] / 0.6
			var col: Color = b[2]
			draw_arc(b[0], Drift.CLIP_NEAR + f * 6.0, 0, TAU, 40, Color(col, 0.9 * (1.0 - f)), 0.9 * (1.0 - f) + 0.2, true)


class Stand:
	extends Node2D
	static func new_for(t: Sim.Track, _rng: RandomNumberGenerator) -> Stand:
		var s := Stand.new()
		var gi := roundi(30.0 / t.ds)
		s.position = t.pos(gi, -(t.wall + 9.0))
		s.rotation = t.heading(gi)
		return s

	## Flat and tidy: the grandstand's tiers (its spectators are World.Crowd), a white roof edge.
	func _draw() -> void:
		draw_rect(Rect2(-30 + 1.2, -4.5 + 1.6, 60, 9), Color(0, 0, 0, 0.18))
		draw_rect(Rect2(-30, -4.5, 60, 9), Color("#9aa1ab"))
		for row in ROWS:
			draw_rect(Rect2(-29.4, row_y(row) - 0.95, 58.8, 1.9), Color("#b4bac3") if row % 2 == 0 else Color("#a8aeb8"))
		draw_rect(Rect2(-30, -5.7, 60, 1.2), Color("#e9ecef"))

	const ROWS := 4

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
					_add(p, face + _rng.randf_range(-0.2, 0.2), 1.0)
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

	## [pos, facing, phase, look, seated, shirt] of everyone (the 3D view's crowd).
	func people() -> Array:
		return _people

	func _add(p: Vector2, facing: float, seated: float) -> void:
		_people.append([p, facing, _rng.randf(), _rng.randf(), seated, SHIRTS[_rng.randi() % SHIRTS.size()]])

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
			mm.set_instance_color(k, q[5])
			mm.set_instance_custom_data(k, Color(q[2], q[3], q[3], q[4]))
		_mm = MultiMeshInstance2D.new()
		_mm.visibility_layer = View3D.FLAT_ONLY
		_mm.multimesh = mm
		_mm.material = _mat
		add_child(_mm)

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
