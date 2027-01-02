class_name Stage
extends Node3D
## The table in 3D, built from Table's data and moved from the Sim each frame.
## Sim (x, y) in cm = 3D (x, height, -y): 1 unit is 1 cm, the player stands at +Z.
## Clean look like Guillaume's other games: flat soft colours, white light, crisp shapes.

static var CREAM: Color = CAFE.cream
static var PAPER: Color = CAFE.paper
static var GREEN: Color = CAFE.green
static var GREEN_DARK: Color = CAFE.green_dark
static var RED: Color = CAFE.red
static var AMBER: Color = CAFE.amber
const ZINC := Color("bcc2c8")
const WOOD := Color("a87650")
static var NAVY: Color = CAFE.navy
const COFFEE := Color("6b4430")
const CROISSANT := Color("e4a65b")
const WHITE := Color("fffdf8")
const LIP := Color("dfe3e6")      # the ramps' edges
const WIRE := Color("eef1f3")     # wireform rods
const VINYL := Color("26221f")    # the record
const GROOVE := Color("4a433d")
static var SAND: Color = CAFE.sand

var sim: Sim
var gen := false                 # a generated board (Board), not Le Zinc: no Le Zinc toys or art
var font: Font
var balls := {}                  # ball id -> Node3D
var flipper_nodes: Array[Node3D] = []
var bumper_mats: Array[StandardMaterial3D] = []
var bumper_skirts: Array[Node3D] = []
var pin_nodes: Array[Node3D] = []
var hole_mats: Array[StandardMaterial3D] = []    # the lamp round each hole of the floor (spec.holes)
var mill: Node3D                   # the turning sails (spec.mill)
var moles: Array[Node3D] = []       # the ones that come up out of the floor (spec.moles)
var zip_at := 0.0
var zipper: Node3D                 # the slider of the zip on the floor (spec.zip)
var spider: Node3D                 # it hangs over its web, higher than a ball (spec.web)
var spider_p := Vector2.ZERO
var cat: Node3D                    # spec.cat
var cat_pupils: Node3D
var cat_lids: Node3D
var cat_paws: Array[Node3D] = []
var cat_hit := 1.0                 # seconds since it last batted a ball
var throat: Node3D                 # spec.puff
var frog_lids: Node3D
var frog: Node3D
var ant: Node3D                    # spec.ants
var food_nodes: Array[Node3D] = []
var food_home: Array[Vector3] = []
var food_from := Vector3.ZERO      # a dropped piece flies back from here
var food_back := -1
var food_t := 1.0
var clock_hands: Array[Node3D] = []   # hour and minute hand (spec.clock)
var clock_shown := -1.0
var cuckoo: Node3D
var cuckoo_arm: Node3D
var dive_plank: Node3D             # the diving board (spec.dive): it bends and swings after a jump
var dive_splash: Node3D
var dive_swing := 0.0
var kangaroo: Node3D               # carries the ball up the table (spec.roo)
var sheep_nodes := []               # the walking bumpers (spec.sheep)
var whale: Node3D                 # over its block, higher than a ball (spec.whale)
var whale_spout: Node3D
var beaver: Node3D                 # on its lodge (spec.dam)
var beaver_tail: Node3D
var log_nodes := []
var water: Node3D
var foam_nodes := []
var stream_len := 0.0
var monkey: Node3D                 # on its vine (spec.vine)
var vine: Node3D
var banana_nodes := [[], []]
var plate_nodes: Array[Node3D] = []   # the plates going round (spec.belt)
var plate_up: Array[float] = []
var cat_paw: Node3D                # the cat on the counter waves it when a plate is taken
var cat_wave := 0.0
var duck: Node3D                   # the gliding rubber duck (spec.duck)
var cap_ball: MeshInstance3D       # the captive ball (spec.captive), the marks up its lane and the bell
var cap_marks: Array = []          # [material, colour off, colour lit] of each
var bell: Node3D
var pin_mats: Array = []           # [body, bands] of each pin
const PIN_WHITE := Color("fbf7ee")
var sling_mats: Array[StandardMaterial3D] = []
var drop_nodes: Array[Node3D] = []
var standup_nodes: Array[Node3D] = []
var bottle_nodes: Array[Node3D] = []
var spinner: Node3D
var spinner_angle := 0.0
var record: Node3D             # a record turning in the floor (spec.disc)
var wheel: Node3D              # board 3's switch wheel on top of the lift tower
var plunger: Node3D
var inserts := {}                # name -> [material, colour, glow material, centre, face node, glow node]
var _ball_mesh: SphereMesh
var _ball_mat: StandardMaterial3D
var _time := 0.0
var _mats := {}
var _flaps := []                 # one-way gates: [mesh, line, the way a ball passes] (_flap)
var _wall_ends := {}             # wall ends already drawn (wall())
var _shadows := {}              # ball id -> MeshInstance3D: a soft dark spot where the ball sits
var _shadow_mesh: QuadMesh
var _shadow_mat: StandardMaterial3D
var _glow_tex: GradientTexture2D
var kicker: Node3D               # the kickback's little plunger in the left outlane
var kicker_tip: StandardMaterial3D
var kicker_r: Node3D             # recessed kickbacks (spec "kickbacks": 2): the right one
var kick_flaps: Array = []       # [flap node, side] that open while a recessed kickback fires
var kick_marks: Array = []
var kick_dirs: Array = []        # inset kickbacks: how far each plunger head travels on a kick       # [material, side]: the chevron, lit while its kickback is
var espresso: Node3D             # sinks when the secret door opens
var door_hole: Node3D
var _door_open := false
var _bursts_seen := 0
var _flyers: Array = []          # [node, velocity, spin, life, is_steam]: coins and steam
var _coin_mesh: CylinderMesh
var _coin_mat: StandardMaterial3D
var _puff_mesh: SphereMesh
var playfield_mat: StandardMaterial3D
var baked := false               # the board's light map is on (tools/bake_light.gd)


func v3(p: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(p.x, h, -p.y)


# ---------------------------------------------------------------- the board's look
# Looks.ALL dresses each board: palette, materials by part, floor.png (the playfield's art) and
# tops.png (the printed blocks, slings and bottom corners), both mapped on the whole board, and
# env.hdr (what the metal and varnish mirror). The palette is static: the menus, the score display
# and the background follow the board on show.

const CAFE := {
	"cream": Color("f4eddc"), "paper": Color("fbf7ee"), "green": Color("3d7a63"), "green_dark": Color("2c5d4b"),
	"red": Color("d0583f"), "amber": Color("f0b44a"), "navy": Color("33415a"), "sand": Color("e4d6b9"),
}
const TOP_TONE := Color(0.84, 0.84, 0.84)   # top faces take the full sun: keep the art's own tones

var look := {}
var _tops: StandardMaterial3D


## The targets' faces, in turn. A look whose walls are dark names another first colour (`target`),
## or every third target would vanish into the wall behind it.
func _target_colours() -> Array:
	return [_look_colour("target", GREEN), RED, AMBER]


## Takes the look of the board `spec` (the café's own colours when it has none).
func _dress(spec: Dictionary) -> void:
	look = Looks.of(spec)
	var c := CAFE.duplicate()
	for k in look.get("palette", {}):
		c[k] = Color(look.palette[k])
	CREAM = c.cream
	PAPER = c.paper
	GREEN = c.green
	GREEN_DARK = c.green_dark
	RED = c.red
	AMBER = c.amber
	NAVY = c.navy
	SAND = c.sand


func _look_file(name: String) -> Texture2D:
	return load("%s%s_%s" % [Looks.DIR, sim.table.spec.id, name])


func _look_colour(key: String, usual: Color) -> Color:
	return Color(look[key]) if look.has(key) else usual


## The look's material for a part ("wall", "lip"...), or the usual one.
func part(name: String, usual: Material) -> Material:
	if look.is_empty():
		return usual
	var d: Dictionary = look.mats.get(name, Looks.SHARED.get(name, {}))
	if d.is_empty():
		return usual
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(Color(d.color), d.get("alpha", 1.0))
	m.roughness = d.get("rough", 0.35)
	m.metallic = d.get("metal", 0.0)
	m.metallic_specular = d.get("spec", 0.5)
	if m.albedo_color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[name] = m
	return m


## The part of the table a colour stands for, so a look can give it its own material.
func _part_of(c: Color) -> String:
	match c:
		GREEN: return "wall"
		GREEN_DARK: return "cabinet"
		WOOD: return "wood"
		ZINC: return "zinc"
		NAVY: return "drain"
		LIP: return "lip"
		WIRE: return "wire"
		VINYL: return "disc"
		GROOVE: return "groove"
	return ""


## The material of the printed plastics (one picture over the whole board), or the usual one.
func tops(usual: Material) -> Material:
	if look.is_empty():
		return usual
	if _tops == null:
		_tops = StandardMaterial3D.new()
		_tops.albedo_texture = _look_file("tops.png")
		_tops.albedo_color = TOP_TONE
		_tops.roughness = look.tops.rough
		_tops.metallic_specular = look.tops.spec
		_tops.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _tops


func setup(s: Sim) -> void:
	sim = s
	gen = not sim.table.spec.is_empty()
	_dress(sim.table.spec)
	font = load("res://fonts/Inter-Variable.ttf")
	_light()
	_cabinet()
	_decor()
	_playfield()
	_walls()
	_blocks()
	_slings()
	_bumpers()
	_pins()
	_holes()
	_flippers()
	_targets()
	_deck()
	_ramp()
	_toys()
	_kicker()
	_inserts()
	_apron()
	_covers()
	_ball_mesh = SphereMesh.new()
	_ball_mesh.radius = Table.BALL_R
	_ball_mesh.height = Table.BALL_R * 2.0
	_ball_mesh.radial_segments = 24
	_ball_mesh.rings = 12
	_ball_mat = StandardMaterial3D.new()
	_ball_mat.albedo_color = Color("c3c8cf")
	_ball_mat.metallic = 0.9
	_ball_mat.roughness = 0.14
	_ball_mat = part("ball", _ball_mat)
	_shadow_mesh = QuadMesh.new()
	_shadow_mesh.size = Vector2(Table.BALL_R * 3.4, Table.BALL_R * 3.4)
	_shadow_mesh.orientation = PlaneMesh.FACE_Y
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = radial(Color(0.12, 0.09, 0.06, 0.55), Color(0.12, 0.09, 0.06, 0.0))
	_shadow_mat.render_priority = -1
	_baked_light()
	_merge_fixed()
	_captive_lane()
	_duck()
	_moles()
	_zipper()
	_belt()
	_spider()
	_monkey()
	_beaver()
	_whale()
	_sheep()
	_kangaroo()
	_diving_board()
	_cuckoo_clock()
	_picnic()
	_frog()
	_cat()
	_mill()
	_palm_tree()
	_up_veil()


# ---------------------------------------------------------------- building helpers

## A round soft spot: inner colour in the middle fading to outer at the edge.
func radial(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func mat(c: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var own := part(_part_of(c), null)
	if own != null:
		return own
	var key := "%s %.2f %.2f" % [c.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.25
	_mats[key] = m
	return m


func own_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	m.metallic_specular = 0.25
	return m


func add_mesh(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func box(size: Vector3, pos: Vector3, m: Material, rot_y: float = 0.0, parent: Node3D = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := add_mesh(b, m, pos, parent)
	mi.rotation.y = rot_y
	return mi


func cyl(r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, seg: int = 24, parent: Node3D = self) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return add_mesh(c, m, pos + Vector3(0, h * 0.5, 0), parent)


## A wall between two table points with a rounded top (a half-round bead along it) and, with
## caps, round ends: no hard edges anywhere the eye lands.
func wall(a: Vector2, b: Vector2, thick: float, h: float, m: Material, base: float = 0.0, caps: bool = true) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var r := minf(thick * 0.5, h * 0.5)
	var body := h - r
	var mid := (a + b) * 0.5
	box(Vector3(l, body, thick), v3(mid, base + body * 0.5), m, atan2(d.y, d.x))
	var bead := CylinderMesh.new()
	bead.top_radius = r
	bead.bottom_radius = r
	bead.height = l
	bead.radial_segments = 12
	bead.rings = 1
	bead.cap_top = not caps
	bead.cap_bottom = not caps
	var bi := add_mesh(bead, m, v3(mid, base + body))
	bi.rotation = Vector3(0, atan2(d.y, d.x), PI / 2)
	if caps:
		for p in [a, b]:
			# walls in a row share their joints: one round end there is enough
			var key := [p.snapped(Vector2(0.001, 0.001)), r, base, body, m]
			if _wall_ends.has(key):
				continue
			_wall_ends[key] = true
			var post := cyl(r, r, body, v3(p, base), m, 12).mesh as CylinderMesh
			post.cap_top = false       # under the dome
			post.cap_bottom = false    # on the floor
			var sp := SphereMesh.new()
			sp.radius = r
			sp.height = r
			sp.is_hemisphere = true
			sp.radial_segments = 12
			sp.rings = 3
			add_mesh(sp, m, v3(p, base + body))


## A polygon with its corners rounded off by r (convex and concave corners alike).
func soft(poly: PackedVector2Array, r: float) -> PackedVector2Array:
	var shrunk := Geometry2D.offset_polygon(poly, -r, Geometry2D.JOIN_MITER)
	if shrunk.size() != 1:
		return poly     # nothing left, or a narrow neck cut it in two: draw it as it is
	var grown := Geometry2D.offset_polygon(shrunk[0], r, Geometry2D.JOIN_ROUND)
	if grown.is_empty():
		return poly
	var out := Geometry2D.offset_polygon(grown[0], r * 0.6, Geometry2D.JOIN_ROUND)
	out = Geometry2D.offset_polygon(out[0], -r * 0.6, Geometry2D.JOIN_ROUND)
	return out[0] if not out.is_empty() else grown[0]


## A flat polygon (table coords) extruded from y0 to y1, flat shaded.
func prism(poly: PackedVector2Array, y0: float, y1: float, m: Material, parent: Node3D = self) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var tri := Geometry2D.triangulate_polygon(poly)
	st.set_normal(Vector3.UP)
	for i in range(0, tri.size(), 3):
		# counter-clockwise in table coords is clockwise seen from above in 3D (z = -y)
		for k in [0, 2, 1]:
			var p := poly[tri[i + k]]
			st.set_uv(Vector2(p.x / Table.W, 1.0 - p.y / Table.TOP))
			st.add_vertex(Vector3(p.x, y1, -p.y))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		var n := Vector3(e.y, 0, e.x).normalized()
		st.set_normal(n)
		var A0 := Vector3(a.x, y0, -a.y)
		var A1 := Vector3(a.x, y1, -a.y)
		var B0 := Vector3(b.x, y0, -b.y)
		var B1 := Vector3(b.x, y1, -b.y)
		for v in [A0, A1, B1, A0, B1, B0]:
			st.set_uv(Vector2(v.x / Table.W, 1.0 + v.z / Table.TOP))
			st.add_vertex(v)
	return add_mesh(_built(st), m, Vector3.ZERO, parent)


## The mesh of a SurfaceTool, keeping its arrays at hand for _merge_fixed: reading them back
## from the GPU is slow on phones.
func _built(st: SurfaceTool) -> ArrayMesh:
	var arrays := st.commit_to_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta("arrays", arrays)
	return mesh


func label(text: String, p: Vector2, size: float, c: Color, rot: float = 0.0, h: float = 0.06, weight: int = 700) -> Label3D:
	var l := Label3D.new()
	l.text = text
	var fv := FontVariation.new()
	fv.base_font = font
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	l.font = fv
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.modulate = c
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.position = v3(p, h)
	l.rotation = Vector3(-PI / 2, rot, 0)
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(l)
	return l


func circle_poly(c: Vector2, r: float, n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


# ---------------------------------------------------------------- the table



func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-62), deg_to_rad(-25), 0)
	sun.light_energy = 0.42
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.35
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	var env := Environment.new()
	# no glow, flashers or light shows (Guillaume, 2026-12-09: "remove the light effects")
	env.background_mode = Environment.BG_COLOR
	env.background_color = CREAM
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.36
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("f7f1e4")
	sm.sky_horizon_color = Color("ffffff")
	sm.ground_bottom_color = Color("8d949c")
	sm.ground_horizon_color = Color("d6dadf")
	sky.sky_material = sm
	if not look.is_empty():
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = _look_file("env.hdr")
		sky.sky_material = pano
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------------------------------------------------------------- baked light
# Guillaume, 2026-12-19: "try baked lighting on the board". tools/bake_light.gd renders, once per
# board, the playfield's soft sun shadows and ambient occlusion from every fixed part (walls,
# blocks, ramps, posts, bumpers) into boards/light/<id>_<hash>.png. When the map matches the
# board, the playfield multiplies its art by it and the fixed parts stop casting live shadows:
# the sun's live shadow map then holds only what moves (balls, flippers, targets, kickbacks).
# A board changed since its bake has no matching file and keeps the live shadows: re-bake it.

const LIGHT_DIR := "res://boards/light/"
const LIGHT_LOW := 0.35          # parts lower than this (inserts, painted labels) cast nothing


## The light map's file for a board as it is now (its name changes with any change to the board).
static func light_path(spec: Dictionary) -> String:
	return LIGHT_DIR + "%s_%08x.png" % [str(spec.get("id", "")), str(spec).hash()]


## The parts that move, are swapped or sink during play: they keep their live shadows.
func moving_parts() -> Array:
	var out: Array = []
	out.append_array(flipper_nodes)
	out.append_array(bumper_skirts)
	out.append_array(pin_nodes)
	if duck != null:
		out.append(duck)
	for m in moles:
		out.append(m)
	if zipper != null:
		out.append(zipper)
	out.append_array(plate_nodes)
	if spider != null:
		out.append(spider)
	out.append_array(sheep_nodes)
	if palm != null:
		out.append(palm)
	if kangaroo != null:
		out.append(kangaroo)
	if cat != null:
		out.append_array([cat, cat_pupils, cat_lids] + cat_paws)
	if throat != null:
		out.append_array([throat, frog, frog_lids])
	if ant != null:
		out.append_array([ant] + food_nodes)
	if cuckoo != null:
		out.append_array([cuckoo, cuckoo_arm] + clock_hands)
	if dive_plank != null:
		out.append_array([dive_plank, dive_splash])
	if whale != null:
		out.append_array([whale, whale_spout])
	if beaver != null:
		out.append_array([beaver, beaver_tail, water])
		out.append_array(log_nodes + foam_nodes)
	if monkey != null:
		out.append(monkey)
		out.append(vine)
		out.append_array(banana_nodes[0] + banana_nodes[1])
	if cat_paw != null:
		out.append(cat_paw)
	if mill != null:
		out.append(mill)
	if cap_ball != null:
		out.append_array([cap_ball, bell])
	out.append_array(drop_nodes)
	out.append_array(standup_nodes)
	out.append_array(bottle_nodes)
	for k in kick_flaps:
		out.append(k[0])
	for e in stage_parts:
		out.append(e[0])
	out.append_array(toggle_nodes)
	for n in [record, spinner, plunger, kicker, kicker_r, espresso, door_hole, wheel, crate_stack]:
		if n != null:
			out.append(n)
	return out


## Every fixed part that shadows the playfield: [GeometryInstance3D, clear plastic?].
func fixed_casters() -> Array:
	var skip := {}
	for n in moving_parts():
		skip[n] = true
	var out: Array = []
	var todo: Array = get_children()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if skip.has(n) or n is Viewport or n.name == "Playfield":
			continue
		todo.append_array(n.get_children())
		var g := n as GeometryInstance3D
		if g == null or not g.visible:
			continue
		var box := g.global_transform * g.get_aabb()
		if box.end.y < LIGHT_LOW:
			continue
		var clear := false
		var m := g.material_override as BaseMaterial3D
		if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
			m = (g as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		if m != null and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			clear = true
		if g is Label3D:
			continue
		out.append([g, clear])
	return out


func _baked_light() -> void:
	if OS.get_environment("ZINC_NO_BAKE") != "":
		return    # screenshots of the live shadows, to compare
	var path := light_path(sim.table.spec)
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	playfield_mat.detail_enabled = true
	playfield_mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	playfield_mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	playfield_mat.detail_albedo = tex
	for c in fixed_casters():
		(c[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baked = true


# ---------------------------------------------------------------- fewer draw calls
# Guillaume, 2026-12-24: "the game is laggy". Each wall piece, post and tube was drawn on its own:
# 2,000 to 10,000 draw calls a frame, where a phone copes with a few hundred. Once the board is
# built, the opaque parts that never move against each other become one mesh per material.

## Each moving part (moving_parts) is its own group: its pieces merge only with each other.
func _merge_fixed() -> void:
	if OS.get_environment("ZINC_NO_MERGE") != "":
		return    # tools/bake_light.gd needs the parts one by one
	var roots := moving_parts()
	var stop := {}
	for n in roots:
		stop[n] = true
	for root: Node3D in [self] + roots:
		var groups := {}
		var todo: Array = [[root, Transform3D.IDENTITY]]
		while not todo.is_empty():
			var at: Array = todo.pop_back()
			for c in at[0].get_children():
				var n := c as Node3D
				if n == null or stop.has(n):
					continue
				var t: Transform3D = at[1] * n.transform
				todo.append([n, t])
				if _mergeable(n, t):
					var mi := n as MeshInstance3D
					var key := [mi.material_override, mi.cast_shadow]
					if not groups.has(key):
						groups[key] = []
					groups[key].append([mi, t])
		for key in groups:
			if groups[key].size() > 1:
				_merge(groups[key], key[0], key[1], root)


func _mergeable(n: Node3D, t: Transform3D) -> bool:
	var mi := n as MeshInstance3D
	if mi == null or mi.mesh == null or not mi.visible or mi.get_child_count() > 0 or mi.has_meta("crate"):
		return false
	if not (mi.mesh is PrimitiveMesh or mi.mesh.has_meta("arrays")):
		return false
	var m := mi.material_override as BaseMaterial3D
	if m != null and m.albedo_texture != null:
		return false    # printed plastics keep their texture coordinates
	# clear parts stay apart: they are sorted back to front
	if m == null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	# a squashed part's normals would need their own transform: there are only a few, leave them
	var s := t.basis.get_scale()
	return is_equal_approx(s.x, s.y) and is_equal_approx(s.y, s.z)


func _merge(parts: Array, m: Material, shadow: int, root: Node3D) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var t: Transform3D = p[1]
		var a: Array = mi.mesh.get_meta("arrays") if mi.mesh.has_meta("arrays") else (mi.mesh as PrimitiveMesh).get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var first := verts.size()
		verts.append_array(t * v)
		normals.append_array(Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		if a[Mesh.ARRAY_INDEX] == null:
			index.append_array(PackedInt32Array(range(first, first + v.size())))
		else:
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(first + i)
		mi.free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	add_mesh(mesh, m, Vector3.ZERO, root).cast_shadow = shadow as GeometryInstance3D.ShadowCastingSetting


func _cabinet() -> void:
	# The wooden body under the playfield and the green side rails.
	var body := PackedVector2Array()
	body.append(Vector2(-2.2, -9))
	for p in sim.table.rim(2.2):
		body.append(p)
	body.append(Vector2(Table.W + 2.2, -9))
	for piece in _cut(body):
		prism(piece, -3.0, -0.02, mat(GREEN_DARK))
	if sim.table.has_up:
		prism(sim.table.up_rim(2.2), -3.0, -0.02, mat(GREEN_DARK))
	if not sim.table.spec.get("frame", true):
		# no frame (Guillaume, 2026-12-12 on ENSEMBLE: "remove the board frame"): the outline is a
		# plain wall like the others, the ball's boundary and nothing more
		var edge := sim.table.rim(0.0, 40)
		var lo := Vector2(0.0, -9.0)
		_cut_wall(lo, Vector2(0.0, Table.ARC_C.y), 0.8, 2.6, mat(GREEN, 0.7))
		_cut_wall(Vector2(Table.W, -9.0), Vector2(Table.W, Table.ARC_C.y), 0.8, 2.6, mat(GREEN, 0.7))
		for e: PackedVector2Array in ([edge] if not sim.table.has_up else sim.table.rim_pieces(0.0, 40) + [sim.table.up_rim(0.0, 40)]):
			for i in e.size() - 1:
				_cut_wall(e[i], e[i + 1], 0.8, 2.6, mat(GREEN, 0.7))
		# the outline follows a cutout's edge (Guillaume, 2026-12-13: "the board cutout should follow
		# the new outline instead of disappearing"): the same wall along every edge inside the board
		var board := sim.table.shape()
		for cu in sim.table.spec.get("cutouts", []):
			var hole := PackedVector2Array()
			for q in cu.pts:
				hole.append(Board.v2(q))
			for i in hole.size():
				var a := hole[i]
				var b := hole[(i + 1) % hole.size()]
				var mid := (a + b) * 0.5
				if mid.x > 0.3 and Geometry2D.is_point_in_polygon(mid, board):
					wall(a, b, 0.8, 2.6, mat(GREEN, 0.7))
		return
	# side rails: a ring between the outline and 2.2 cm outside
	var rail_h := 4.2
	wall(Vector2(-1.1, -9), Vector2(-1.1, Table.ARC_C.y), 2.2, rail_h, mat(GREEN), 0.0, false)
	wall(Vector2(Table.W + 1.1, -9), Vector2(Table.W + 1.1, Table.ARC_C.y), 2.2, rail_h, mat(GREEN), 0.0, false)
	var arc := sim.table.rim(1.1, 40)
	for i in arc.size() - 1:
		var d := arc[i + 1] - arc[i]
		wall(arc[i] - d * 0.08, arc[i + 1] + d * 0.08, 2.2, rail_h, mat(GREEN), 0.0, false)
	# zinc trim on top of the rails
	wall(Vector2(-1.1, -9), Vector2(-1.1, Table.ARC_C.y), 2.4, 0.4, mat(ZINC, 0.35, 0.6), rail_h, false)
	wall(Vector2(Table.W + 1.1, -9), Vector2(Table.W + 1.1, Table.ARC_C.y), 2.4, 0.4, mat(ZINC, 0.35, 0.6), rail_h, false)
	for i in arc.size() - 1:
		var d := arc[i + 1] - arc[i]
		wall(arc[i] - d * 0.08, arc[i + 1] + d * 0.08, 2.4, 0.4, mat(ZINC, 0.35, 0.6), rail_h, false)
	# lockdown bar at the front
	box(Vector3(Table.W + 4.6, 3.0, 3.0), v3(Vector2(Table.W * 0.5, -10.2), 1.2), mat(ZINC, 0.35, 0.6))


# ---------------------------------------------------------------- the board's decoration

## The board's own decoration above its head (spec.decor), not the game's: each board can have
## its own, or none (Guillaume, 2026-12-15: the striped storefront awning left the top of the
## screen, "it should be a decoration linked to this pinball board, it may change from one to
## another"). Pure looks: nothing here is in the sim.
##   decor: {awning: {stripes: 14, colors: [red, paper], depth: 5}}
## awning: a café awning across the head of the cabinet, behind the board's top edge, sloping
## down toward the player and ending in scallops right at the edge.
const AWNING_BACK_H := 6.0     # cm above the board at the wall
const AWNING_FRONT_H := 3.5    # at the scalloped edge


static func awning(spec: Dictionary) -> Dictionary:
	var d: Variant = spec.get("decor", {})
	if not (d is Dictionary) or not d.has("awning"):
		return {}
	var a: Dictionary = d.awning if d.awning is Dictionary else {}
	return {"stripes": int(a.get("stripes", 14)), "depth": float(a.get("depth", 5.0)),
		"colors": a.get("colors", ["red", "paper"])}


## The farthest point the full view must show: the board's top edge, or its decoration's.
static func head_point(spec: Dictionary) -> Vector3:
	var aw := awning(spec)
	if aw.is_empty():
		return Vector3(Table.ARC_C.x, 2, -Table.L - 0.5)
	return Vector3(Table.W * 0.5, AWNING_BACK_H, -Table.L - float(aw.depth) - 0.3)


static func _decor_colour(c: Variant) -> Color:
	match str(c):
		"red": return RED
		"paper": return PAPER
		"cream": return CREAM
		"green": return GREEN
		"zinc": return ZINC
	return Color(str(c))


func _decor() -> void:
	var aw := awning(sim.table.spec)
	if aw.is_empty():
		return
	var n: int = maxi(2, aw.stripes)
	var x0 := -2.2
	var x1 := Table.W + 2.2
	var s := (x1 - x0) / n
	var r := s * 0.5
	var depth: float = aw.depth
	var front := Table.L + r             # the scallops' tips land on the board's top edge
	var back := front + depth
	var cols: Array = aw.colors
	# a point on the canvas: v = distance from the back edge along the table (past `depth` on the
	# scallops), on the slope from the back's height down to the front's
	var at := func(u: float, v: float) -> Vector3:
		var k := v / depth
		return Vector3(u, lerpf(AWNING_BACK_H, AWNING_FRONT_H, k), -(back - v))
	var slope := Vector3(0, depth, AWNING_BACK_H - AWNING_FRONT_H).normalized()
	for i in n:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(slope)
		var a := x0 + i * s
		var b := a + s
		var quad := [at.call(a, 0.0), at.call(b, 0.0), at.call(b, depth), at.call(a, depth)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(quad[k])
		# the scallop: a half disc past the front edge
		var c: Vector3 = at.call(a + r, depth)
		var m := 12
		for j in m:
			var t0 := PI * j / m
			var t1 := PI * (j + 1) / m
			st.add_vertex(c)
			st.add_vertex(at.call(a + r + cos(t0) * r, depth + sin(t0) * r))
			st.add_vertex(at.call(a + r + cos(t1) * r, depth + sin(t1) * r))
		var mt := own_mat(_decor_colour(cols[i % cols.size()]))
		mt.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mt
		mi.name = "Awning%d" % i
		add_child(mi)
	# the rail it hangs from, along the back
	var rail := CylinderMesh.new()
	rail.top_radius = 0.35
	rail.bottom_radius = 0.35
	rail.height = x1 - x0 + 1.0
	var ri := add_mesh(rail, mat(ZINC, 0.35, 0.6), Vector3((x0 + x1) * 0.5, AWNING_BACK_H, -back))
	ri.rotation.z = PI * 0.5


## Holes in the board (spec.cutouts; Guillaume, 2026-12-13: "removed from the board so we can see
## the background colour behind it"): `poly` minus every cutout, as one or more polygons.
func _cut(poly: PackedVector2Array) -> Array:
	var out: Array = [poly]
	for cu in sim.table.spec.get("cutouts", []):
		var hole := PackedVector2Array()
		for q in cu.pts:
			hole.append(Board.v2(q))
		var nxt: Array = []
		for p in out:
			var res := Geometry2D.clip_polygons(p, hole)
			if res.size() > 1:
				# a hole fully inside would come back as an outline + a clockwise hole: keep the
				# outlines only (cutouts are meant to open onto the board's edge)
				var outer := []
				for r in res:
					if not Geometry2D.is_polygon_clockwise(r):
						outer.append(r)
				if outer.size() < res.size():
					push_warning("cutout %s is inside the board: drawn closed" % cu.get("name", ""))
					nxt.append(p)
					continue
			nxt.append_array(res)
		out = nxt
	return out


## A wall drawn only where it doesn't cross a cutout (the frame-less board edge beside a hole).
func _cut_wall(a: Vector2, b: Vector2, w: float, h: float, m: Material) -> void:
	var cuts: Array = sim.table.spec.get("cutouts", [])
	if cuts.is_empty():
		wall(a, b, w, h, m)
		return
	var n := maxi(1, int(ceil(a.distance_to(b) / 0.5)))
	var run_start := -1
	for i in n + 1:
		var inside := false
		if i < n:
			var mid := a.lerp(b, (i + 0.5) / n)
			for cu in cuts:
				var hole := PackedVector2Array()
				for q in cu.pts:
					hole.append(Board.v2(q))
				if Geometry2D.is_point_in_polygon(mid, hole):
					inside = true
					break
		if not inside and i < n and run_start < 0:
			run_start = i
		elif (inside or i == n) and run_start >= 0:
			wall(a.lerp(b, float(run_start) / n), a.lerp(b, float(i) / n), w, h, m)
			run_start = -1


func _playfield() -> void:
	var m := StandardMaterial3D.new()
	playfield_mat = m
	m.albedo_color = TOP_TONE
	if look.is_empty():
		var vp := SubViewport.new()
		var px := 14.0
		vp.size = Vector2i(int(Table.W * px), int(Table.L * px))
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.disable_3d = true
		var art := PlayfieldArt.new()
		art.px = px
		art.spec = sim.table.spec
		art.font = font
		vp.add_child(art)
		add_child(vp)
		m.albedo_texture = vp.get_texture()
		m.albedo_texture_force_srgb = true    # the 2D viewport holds sRGB colours
		m.roughness = 0.75
		m.metallic_specular = 0.3
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		m.albedo_texture = _look_file("floor.png")
		m.roughness = look.floor.rough
		m.metallic_specular = look.floor.spec
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# the board, cut to the cabinet's outline, the art mapped on it
	var outline := sim.table.shape()
	outline[0] = Vector2(0, -9)
	outline[outline.size() - 1] = Vector2(Table.W, -9)
	if sim.table.has_up:
		outline = Geometry2D.merge_polygons(outline, sim.table.up_rim(0.0))[0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for piece: PackedVector2Array in _cut(outline):
		if Geometry2D.is_polygon_clockwise(piece):
			piece.reverse()
		var tri := Geometry2D.triangulate_polygon(piece)
		for i in range(0, tri.size(), 3):
			for k in [0, 2, 1]:
				var p := piece[tri[i + k]]
				st.set_uv(Vector2(p.x / Table.W, 1.0 - p.y / Table.TOP))
				st.add_vertex(Vector3(p.x, 0, -p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.name = "Playfield"
	add_child(mi)


## A one-way gate: the wall it stands on simply runs on, as high and as round on top, and sinks into
## the board for a ball that comes its way (Guillaume, 2027-01-01: backstops "smooth with the board design").
func _flap(line: PackedVector2Array, way: Vector2, m: Material) -> void:
	var r: float = minf(sim.table.wall_r, 0.25)
	if sim.table.has_up and absf(line[0].distance_to(Table.ARC_C) - Table.ARC_R) < 0.1 and absf(line[line.size() - 1].distance_to(Table.ARC_C) - Table.ARC_R) < 0.1:
		r = 0.4     # the flap that closes the arch is a piece of its wall, as thick as the rest
	var side := PackedVector2Array()       # the section: up one side, round the top, down the other
	side.append(Vector2(-r, 0.0))
	for i in 9:
		var a := PI - PI * i / 8.0
		side.append(Vector2(cos(a) * r, 2.6 - r + sin(a) * r))
	side.append(Vector2(r, 0.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := line.size()
	for i in n:
		var d := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		var o := d.orthogonal()
		for k in side.size():
			var out := Vector2(signf(side[k].x), 0.0)
			if k > 0 and k < side.size() - 1:
				out = (side[k] - Vector2(0.0, 2.6 - r)).normalized()
			st.set_normal(v3(o * out.x, out.y))
			st.add_vertex(v3(line[i] + o * side[k].x, side[k].y))
	var w := side.size()
	for i in n - 1:
		for k in w - 1:
			var q := i * w + k
			for v in [q, q + w, q + 1, q + 1, q + w, q + w + 1]:
				st.add_index(v)
	var mesh := st.commit()
	var two := m.duplicate() as StandardMaterial3D
	if two != null:
		two.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flap := add_mesh(mesh, two if two != null else m, Vector3.ZERO)
	flap.name = "flap%d" % _flaps.size()
	_flaps.append([flap, line, way])


func _flap_step(delta: float) -> void:
	for f in _flaps:
		var down := false
		var line: PackedVector2Array = f[1]
		for b in sim.balls:
			if b.layer != 0 or b.state != "play":
				continue
			for i in line.size() - 1:
				if b.p.distance_to(Geometry2D.get_closest_point_to_segment(b.p, line[i], line[i + 1])) < 2.6 and b.v.dot(f[2]) > 5.0:
					down = true
					break
		var node: MeshInstance3D = f[0]
		node.position.y = move_toward(node.position.y, -2.7 if down else 0.0, delta * (90.0 if down else 16.0))


func _walls() -> void:
	var white := mat(GREEN, 0.7)
	var rubber := mat(Color("f7f6f1"), 0.9)
	for s in sim.table.segs:
		if s.layer > 0 or s.hidden:
			continue     # ramp walls are drawn with their ramp; hidden blockers not at all
		match s.kind:
			"wall":
				if s.r > 0.0:
					wall(s.a, s.b, maxf(2.0 * sim.table.wall_r, s.r * 2.0), 2.6, white)
			"gate":
				if s.curve.is_empty():
					_flap(PackedVector2Array([s.a, s.b]), s.one_way, white)
				elif s.a == s.curve[0]:
					_flap(s.curve, s.one_way, white)
			"plunger":
				pass
			"toy", "espresso", "crate", "stagewall", "toggle", "rampside":
				pass
	for c in sim.table.circles:
		if c.kind == "post":
			cyl(c.r, c.r, 2.6, v3(c.c), rubber, 16)
			cyl(c.r * 0.55, c.r * 0.55, 0.5, v3(c.c, 2.6), mat(ZINC, 0.3, 0.7), 12)
	# shooter lane separator, taller, wood
	wall(Vector2(Table.PLAY_W, -9), Vector2(Table.PLAY_W, float(sim.table.spec.get("shooter_top", Table.ARC_C.y - 1.0))), 0.8, 3.2, mat(WOOD, 0.8))
	# plunger: rod, spring, knob below the front
	plunger = Node3D.new()
	add_child(plunger)
	var rod := cyl(0.45, 0.45, 12.0, Vector3.ZERO, mat(ZINC, 0.3, 0.8), 12, plunger)
	rod.rotation.x = PI / 2
	rod.position = Vector3(0, 1.35, 6.0)
	var tip := cyl(1.0, 1.0, 1.4, Vector3.ZERO, mat(RED), 16, plunger)
	tip.rotation.x = PI / 2
	tip.position = Vector3(0, 1.35, 0.7)
	var knob := cyl(1.5, 1.5, 2.2, Vector3.ZERO, mat(RED, 0.5), 20, plunger)
	knob.rotation.x = PI / 2
	knob.position = Vector3(0, 1.35, 13.0)
	plunger.position = v3(Vector2(Table.LANE_X, Table.PLUNGER_Y))
	# a sign up the shooter lane
	label("ZINC", Vector2(Table.LANE_X, 40.0), 2.2, _look_colour("sign", GREEN), PI / 2, 0.06, 800)
	if gen and sim.table.spec.get("mouth_plastics", true):
		# a generated board's ramp mouths: a green plastic over the back of each
		for r in sim.table.spec.get("ramps", []):
			if not r.get("roof", true):
				continue
			var c := Board.v2(r.mouth)
			var d := Board.v2(r.dir).normalized()
			var p := d.orthogonal()
			var hw: float = r.half + 0.9
			var a1 := c + d * (float(r.get("mouth_front", Board.MOUTH_FRONT)) - 0.6)
			prism(soft(PackedVector2Array([a1 - p * hw, a1 + p * hw, a1 + p * hw + d * 2.2, a1 + d * 3.6, a1 - p * hw + d * 2.2]), 0.6), 3.0, 3.25, mat(GREEN))


## La Cafetiere's glass tube (spec.lock): a clear tube along the stored balls' places, on top of
## the block behind the scoop, with a zinc ring at each end.
func _lock_tube() -> void:
	var sl: Array[Vector2] = sim.table.lock_slots
	if sl.size() < 2:
		return
	if sim.table.spec.get("lock", {}).get("chimney", false):
		_loco()
		return
	if sim.table.spec.get("lock", {}).get("cone", false):
		_cone()
		return
	if sim.table.spec.get("lock", {}).get("shell", false):
		_shell()
		return
	if sim.table.spec.get("lock", {}).get("bars", false):
		_xylo()
		return
	if sim.table.spec.get("lock", {}).get("nest", false):
		_hen()
		return
	if sim.table.lock_vertical:
		_lock_tube_upright()
		return
	var y := sim.table.lock_z + Table.BALL_R
	var pts: Array[Vector2] = []
	pts.append(sl[0] - (sl[1] - sl[0]).normalized() * 1.5)
	for i in sl.size() - 1:
		for k in 4:
			pts.append(sl[i].lerp(sl[i + 1], k / 4.0))
	pts.append(sl[-1])
	pts.append(sl[-1] + (sl[-1] - sl[-2]).normalized() * 1.5)
	var line := []
	for q in pts:
		line.append(v3(q, y))
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.8, 0.93, 1.0, 0.38)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	tube(line, Table.BALL_R + 0.25, g, 16)
	# zinc rings at the ends and between the places
	for q in [pts[0], pts[-1]]:
		var ring := TorusMesh.new()
		ring.inner_radius = Table.BALL_R + 0.15
		ring.outer_radius = Table.BALL_R + 0.45
		var n := add_mesh(ring, mat(ZINC, 0.3, 0.7), v3(q, y))
		var d := (pts[1] - pts[0]) if q == pts[0] else (pts[-1] - pts[-2])
		n.basis = Basis(Quaternion(Vector3.UP, Vector3(d.x, 0.0, -d.y).normalized()))


## La Cafetiere's upright tube (spec.lock.vertical; Guillaume, 2026-12-16: the ball "disappears
## into the hole downwards and shoots back up into a vertical tube", like the clear tubes on a
## barista bar): a glass tube standing on the block, a zinc collar at its foot, a zinc cap and a red
## knob on top, thin zinc rings marking each ball's place.
func _lock_tube_upright() -> void:
	var sl: Array[Vector2] = sim.table.lock_slots
	var c := Vector2.ZERO
	for q in sl:
		c += q
	c /= sl.size()
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.8, 0.93, 1.0, 0.32)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	var chrome := mat(ZINC, 0.15, 0.9)
	var r := Table.BALL_R + 0.25
	# Guillaume, 2026-12-17: "angle the cafetière tube so that we can see the balls": the tube leans
	# lock_tilt degrees toward lock_lean, through the balls' line (Sim._lock_place)
	var t := deg_to_rad(sim.table.lock_tilt)
	var ln := sim.table.lock_lean
	var axis := Vector3(ln.x * sin(t), cos(t), -ln.y * sin(t)).normalized()
	var foot := Node3D.new()
	add_child(foot)
	foot.position = v3(c, sim.table.lock_z) - axis * 0.95
	if t > 0.001:
		foot.basis = Basis(Quaternion(Vector3.UP, axis))
	var length := 0.95 + sl.size() * Table.BALL_R * 2.0 + 0.6
	var feed := sim.table.lock_feed
	if feed >= 0:
		# Guillaume, 2026-12-20: the tube reaches up to its rail; the balls leave by its open top
		length = sim.table.ramps[feed].pts[0].z + Table.BALL_R + 0.3 - (sim.table.lock_z - 0.95)
	cyl(r, r, length, Vector3.ZERO, g, 28, foot)
	cyl(r + 0.35, r + 0.45, 0.9, Vector3(0, -0.45, 0), chrome, 28, foot)
	if feed < 0:
		cyl(r + 0.35, r + 0.35, 0.5, Vector3(0, length, 0), chrome, 28, foot)
	else:
		var lip := TorusMesh.new()     # an open top: a zinc lip, the rail leaves over it
		lip.inner_radius = r - 0.05
		lip.outer_radius = r + 0.3
		add_mesh(lip, chrome, Vector3(0, length, 0), foot)
	if feed < 0:
		var knob := SphereMesh.new()
		knob.radius = 0.6
		knob.height = 1.2
		add_mesh(knob, mat(RED, 0.4), Vector3(0, length + 0.85, 0), foot)
	for q in sl.size():
		var ring := TorusMesh.new()
		ring.inner_radius = r - 0.02
		ring.outer_radius = r + 0.12
		add_mesh(ring, chrome, Vector3(0, 0.95 + (q + 1) * Table.BALL_R * 2.0, 0), foot)


var _hen_node: Node3D
var _hen_at := Vector3.ZERO
var _hen_t := 9.0
var _hen_locks := 0
var _egg_mat: StandardMaterial3D
var _egg_age := {}


## LA POULE's hen and her nest (spec.lock.nest), on the block left of the bumpers' way out. A stored
## ball lies in the straw as an egg (_process gives it its colour and shape) and the hen hops when
## she lays one; the eggs are steel balls again when they leave.
func _hen() -> void:
	var sl: Array[Vector2] = sim.table.lock_slots
	var c := (sl[0] + sl[1]) * 0.5
	var straw := mat(Color("e0b65c"), 0.9)
	var straw2 := mat(Color("c99a44"), 0.9)
	var turn := (sl[1] - sl[0]).angle()
	for k in 3:
		var ring := TorusMesh.new()
		ring.inner_radius = 1.55 + 0.12 * k
		ring.outer_radius = 2.35 + 0.16 * k
		var mi := add_mesh(ring, straw if k != 1 else straw2, v3(c, 3.15 + 0.42 * k))
		mi.rotation.y = turn
		mi.scale = Vector3(1.38, 1.0, 1.0)
	var bed := cyl(2.0, 2.0, 0.35, v3(c, 2.9), straw2, 28)
	bed.rotation.y = turn
	bed.scale = Vector3(1.38, 1.0, 1.0)
	_egg_mat = StandardMaterial3D.new()
	_egg_mat.albedo_color = Color("fff3e0")
	_egg_mat.roughness = 0.55
	_egg_mat.metallic_specular = 0.25
	# the hen: a round russet body, a small head, a red comb, looking at the player
	var n := Node3D.new()
	add_child(n)
	_hen_node = n
	_hen_at = v3(c + Vector2(-4.3, 2.3), 2.9)
	n.position = _hen_at
	n.rotation.y = 0.55
	n.scale = Vector3.ONE * 1.12
	var russet := mat(Color("c9743f"), 0.8)      # a russet hen: white eggs and white bumpers stand out beside her
	var dark := mat(Color("8f4a2a"), 0.8)
	var red := mat(Color("d2433a"), 0.5)
	var gold := mat(Color("f0a93c"), 0.5)
	var ball := func(r: float, at: Vector3, sc: Vector3, m: Material) -> MeshInstance3D:
		var sp := SphereMesh.new()
		sp.radius = r
		sp.height = r * 2.0
		sp.radial_segments = 24
		sp.rings = 12
		var q := add_mesh(sp, m, at, n)
		q.scale = sc
		return q
	ball.call(2.0, Vector3(0, 1.75, 0), Vector3(0.95, 0.88, 1.12), russet)
	for k in 3:                                                   # the tail
		var f: MeshInstance3D = ball.call(0.9, Vector3((k - 1) * 0.55, 3.0 + 0.25 * (1 - absi(k - 1)), -2.0), Vector3(0.45, 1.3, 0.6), dark)
		f.rotation = Vector3(-0.7, 0.0, (1 - k) * 0.35)
	for sx in [-1.0, 1.0]:
		ball.call(1.25, Vector3(sx * 1.55, 1.9, -0.15), Vector3(0.35, 0.72, 1.05), dark)
		ball.call(0.17, Vector3(sx * 0.62, 4.15, 2.05), Vector3.ONE, mat(Color("2a2422"), 0.3))
	ball.call(1.15, Vector3(0, 3.0, 1.15), Vector3(0.9, 1.15, 0.9), russet)
	ball.call(1.02, Vector3(0, 4.0, 1.5), Vector3.ONE, russet)
	for k in 3:
		ball.call(0.42, Vector3(0, 5.0 + 0.12 * (1 - absi(k - 1)), 2.0 - 0.52 * k), Vector3(0.55, 1.1, 0.9), red)
	ball.call(0.3, Vector3(0, 3.35, 2.45), Vector3(0.7, 1.3, 0.7), red)
	var beak := cyl(0.02, 0.34, 0.85, Vector3.ZERO, gold, 12, n)
	beak.rotation.x = PI * 0.5
	beak.position = Vector3(0, 3.95, 2.8)


## The hen hops and turns her head when an egg comes or the eggs leave; an egg grows into its place.
func _hen_step(delta: float) -> void:
	if sim.locks != _hen_locks:
		_hen_locks = sim.locks
		_hen_t = 0.0
	_hen_t += delta
	var u := clampf(_hen_t / 0.7, 0.0, 1.0)
	_hen_node.position = _hen_at + Vector3(0, absf(sin(u * TAU)) * 1.3 * (1.0 - u), 0)
	_hen_node.rotation.y = 0.55 + sin(u * TAU) * 0.25 * (1.0 - u) + sin(_time * 0.9) * 0.05


var _shell_lid: Node3D
var _shell_t := 9.0
var _shell_locks := 0
var _pearl_mat: StandardMaterial3D


## One valve of a scallop: a fan of ribs from its hinge (the origin) along +z, hollow side up (the lid: the same, hollow side down).
func _valve(size: float, depth: float, thick: float, lid: bool = false) -> ArrayMesh:
	const RIBS := 9
	const A := 54
	const U := 12
	const WIDE := 1.25            # half the fan's angle
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for face in 2:
		for i in U + 1:
			for k in A + 1:
				var u := i / float(U)
				var t := (k / float(A) * 2.0 - 1.0)
				var rib := cos(t * RIBS * PI)
				var r := size * u * (1.0 - 0.16 * t * t) * (1.0 + 0.035 * u * rib)
				var bowl := depth * (pow(u, 2.2) + 0.45 * t * t * u) - depth * 0.95 * sin(PI * minf(u * 0.9, 1.0)) * 0.55
				var y := bowl + 0.13 * u * rib - (thick if face == 1 else 0.0) * (1.0 - 0.75 * pow(u, 6.0))
				st.add_vertex(Vector3(r * sin(t * WIDE) * (-1.0 if lid else 1.0), -y if lid else y, r * cos(t * WIDE)))
		for i in U:
			for k in A:
				var q := face * (U + 1) * (A + 1) + i * (A + 1) + k
				var w := A + 1
				for v in ([q, q + w, q + 1, q + 1, q + w, q + w + 1] if face == 0 else [q, q + 1, q + w, q + 1, q + w + 1, q + w]):
					st.add_index(v)
	for k in A:                   # the rim between the two faces
		var a := U * (A + 1) + k
		var b := a + (U + 1) * (A + 1)
		for v in [a, b, a + 1, a + 1, b, b + 1]:
			st.add_index(v)
	st.generate_normals()
	return st.commit()


## LE LAGON's shell (spec.lock.shell): an open scallop on the island, its hinge at the back. A stored
## ball is a pearl in it (_process); the lid claps when one comes in or they all leave.
func _shell() -> void:
	var sl: Array[Vector2] = sim.table.lock_slots
	var c := (sl[0] + sl[1]) * 0.5
	var out := StandardMaterial3D.new()
	out.albedo_color = Color("f29a83")
	out.roughness = 0.5
	out.metallic_specular = 0.35
	out.cull_mode = BaseMaterial3D.CULL_DISABLED
	var n := Node3D.new()
	add_child(n)
	n.position = v3(c + Vector2(0, 2.5), sim.table.lock_z)
	add_mesh(_valve(5.3, 1.3, 0.3), out, Vector3.ZERO, n)
	_shell_lid = Node3D.new()
	n.add_child(_shell_lid)
	_shell_lid.position = Vector3(0, 0.0, 0.15)
	var inside := out.duplicate()
	inside.albedo_color = Color("fbd9cb")
	add_mesh(_valve(5.3, 1.3, 0.3, true), inside, Vector3.ZERO, _shell_lid)
	var knob := cyl(0.55, 0.55, 2.6, Vector3.ZERO, out, 16, n)
	knob.rotation.z = PI / 2
	_shell_lid.rotation.x = -SHELL_OPEN
	_pearl_mat = StandardMaterial3D.new()
	_pearl_mat.albedo_color = Color("f6e6ea")
	_pearl_mat.roughness = 0.16
	_pearl_mat.metallic = 0.25
	_pearl_mat.metallic_specular = 0.8
	_pearl_mat.rim_enabled = true
	_pearl_mat.rim = 0.35


const SHELL_OPEN := 1.75          # how far back the lid stands, from lying shut


func _shell_step(delta: float) -> void:
	if sim.locks != _shell_locks:
		_shell_locks = sim.locks
		_shell_t = 0.0
	_shell_t += delta
	var u := clampf(_shell_t / 0.8, 0.0, 1.0)
	_shell_lid.rotation.x = -SHELL_OPEN + 0.5 * sin(u * PI) * (1.0 - u * 0.4) + 0.02 * sin(_time * 1.3)


## LE XYLOPHONE (spec.lock.bars): one bar per target of the flush bank, lying on the block right behind it, long and low at
## the bottom, short and high at the top. A struck bar hops, and shines while its target is down (game.gd plays its note).
## The stored balls are the heads of two crossed mallets above them.
const BARS := ["d9776c", "e5a063", "e8cb72", "93b985", "6fb3ae", "7c9ccb", "a288c2"]
var _bar_nodes: Array[Node3D] = []
var _bar_mats: Array[StandardMaterial3D] = []
var _bar_ids: Array[int] = []
var _bar_t := PackedFloat32Array()
var _bar_down := PackedByteArray()


## Which bar (0 = the lowest on the board) a falling target rings, -1 for the targets that have none.
static func bar_of(table: Table, id: int) -> int:
	var first := 0
	for bank in table.spec.get("banks", []):
		var n := int(bank.count)
		if id < first + n:
			if not bank.get("flush", false):
				return -1
			var own: Array = table.segs.filter(func(s: Table.Seg) -> bool: return s.kind == "drop" and s.id >= first and s.id < first + n)
			own.sort_custom(func(s: Table.Seg, t: Table.Seg) -> bool: return s.a.y + s.b.y < t.a.y + t.b.y)
			for k in own.size():
				if own[k].id == id:
					return k
		first += n
	return -1


func _xylo() -> void:
	var z: float = sim.table.lock_z
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("b98350")
	wood.roughness = 0.6
	var steel := mat(ZINC, 0.3, 0.7)
	var mids: Array[Vector2] = []
	var back := Vector2.RIGHT
	for s in sim.table.segs:
		if s.kind != "drop" or bar_of(sim.table, s.id) < 0:
			continue
		var k := bar_of(sim.table, s.id)
		back = (s.b - s.a).normalized().orthogonal()
		if back.x < 0.0:
			back = -back
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(BARS[k])
		m.roughness = 0.35
		m.metallic_specular = 0.5
		m.emission = Color(BARS[k])
		m.emission_enabled = true
		m.emission_energy_multiplier = 0.0
		var n := Node3D.new()
		add_child(n)
		var c := (s.a + s.b) * 0.5 + back * 3.3
		mids.append(c)
		n.position = v3(c, z + 0.3)
		n.rotation.y = back.angle()
		var l := 4.1 - 0.17 * k
		var w := (s.b - s.a).length() - 0.4
		prism(soft(PackedVector2Array([Vector2(-l, -w) * 0.5, Vector2(l, -w) * 0.5, Vector2(l, w) * 0.5, Vector2(-l, w) * 0.5]), 0.45), 0.0, 0.5, m, n)
		for e in [-1.0, 1.0]:
			cyl(0.2, 0.24, 0.16, Vector3(e * (l * 0.5 - 0.65), 0.55, 0), steel, 12, n)
		_bar_nodes.append(n)
		_bar_mats.append(m)
		_bar_ids.append(s.id)
		_bar_t.append(9.0)
		_bar_down.append(0)
	# the two rails the bars lie on
	mids.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var up := (mids[-1] - mids[0]).normalized()
	for e in [-1.0, 1.0]:
		wall(mids[0] - up * 1.5 + back * e * 1.4, mids[-1] + up * 1.5 + back * e * 0.9, 0.45, 0.3, wood, z, false)
	# the mallets: two sticks that cross, each from the cup that waits for its ball
	var sl: Array[Vector2] = sim.table.lock_slots
	var top := (sl[0] + sl[1]) * 0.5 + Vector2(0, 6.9)
	for i in 2:
		var far := top + (top - sl[i]) * Vector2(0.75, 0.0)
		wall(sl[i], far, 0.5, 0.4, wood, z + (0.05 if i == 0 else 0.5), false)
		cyl(1.0, 1.15, 0.4, v3(sl[i], z + 0.2), steel, 24)


func _xylo_step(delta: float) -> void:
	for i in _bar_nodes.size():
		var down := int(sim.drops.has(_bar_ids[i]) and sim.drops[_bar_ids[i]])
		if down != _bar_down[i]:
			_bar_down[i] = down
			if down:
				_bar_t[i] = 0.0
		_bar_t[i] += delta
		var t := _bar_t[i]
		_bar_nodes[i].position.y = sim.table.lock_z + 0.3 + 0.55 * absf(sin(t * 16.0)) * exp(-t * 6.0)
		_bar_mats[i].emission_energy_multiplier = move_toward(_bar_mats[i].emission_energy_multiplier, 0.45 if down else 0.0, delta * 3.0)


const SCOOPS := ["e58aa0", "a9c78a", "f6e3b0"]      # strawberry, pistachio, vanilla
var _scoop_mats: Array[StandardMaterial3D] = []


## LE GLACIER's ice-cream cone (spec.lock.cone): it lies back on the block behind the hole, its tip
## toward the player. A stored ball comes up through it and sits on top as a scoop of ice cream
## (_process gives it its colour and size); it is a steel ball again when it leaves.
func _cone() -> void:
	var t := deg_to_rad(sim.table.lock_tilt)
	var ln := sim.table.lock_lean
	var axis := Vector3(ln.x * sin(t), cos(t), -ln.y * sin(t)).normalized()
	var n := Node3D.new()
	add_child(n)
	n.position = v3(sim._lock_centre(), sim.table.lock_z + Table.BALL_R)    # the first scoop's centre
	n.basis = Basis(Quaternion(Vector3.UP, axis))
	var wafer := mat(Color("d99a55"), 0.7)
	var deep := mat(Color("b97a3c"), 0.7)
	var l := 6.6
	var r := 1.75
	cyl(r, 0.25, l, Vector3(0, -l, 0), wafer, 28, n)
	cyl(r + 0.28, r + 0.18, 1.0, Vector3(0, -0.9, 0), wafer, 28, n)
	for q in [-0.95, 0.05]:
		var ring := TorusMesh.new()
		ring.inner_radius = r + 0.08
		ring.outer_radius = r + 0.4
		add_mesh(ring, deep, Vector3(0, q, 0), n)
	# the waffle: thin ridges winding down both ways
	for k in 8:
		for way in [-1.0, 1.0]:
			var line := []
			for i in 9:
				var u := i / 8.0
				var a: float = TAU * k / 8.0 + way * u * 1.5
				var rr := lerpf(r, 0.3, u) + 0.02
				line.append(n.transform * Vector3(cos(a) * rr, -1.0 - u * (l - 1.4), sin(a) * rr))
			tube(line, 0.07, deep, 4)
	# the stand: a chocolate foot and a ring that holds the cone
	var mid := n.transform * Vector3(0, -l * 0.55, 0)
	cyl(0.45, 0.6, maxf(mid.y - 2.9, 0.1), Vector3(mid.x, 2.9, mid.z), mat(WOOD), 16)
	cyl(1.9, 2.1, 0.45, Vector3(mid.x, 2.85, mid.z), mat(LIP), 28)
	for c in SCOOPS:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c)
		m.roughness = 0.75
		m.metallic_specular = 0.2
		_scoop_mats.append(m)


var _puffs: Array[MeshInstance3D] = []
var _smoke_at := Vector3.ZERO
var _smoke_t := 9.0
var _smoke_locks := 0


## LE TRAIN's locomotive (spec.lock.chimney; Guillaume, 2027-01-01: "make it so that the multiple
## balls [stack] up in a train chimney"): it stands on the island behind the hole, its front toward
## the player, and its glass chimney is the tube the stored balls stand in.
func _loco() -> void:
	var c := sim._lock_centre()
	var z := sim.table.lock_z
	var deck := 2.9
	var n := Node3D.new()
	add_child(n)
	n.position = v3(c, deck)        # local +z is toward the player
	var red := mat(Color("cf4b3a"), 0.45)
	var dark := mat(Color("1f3c41"), 0.5)
	var gold := mat(Color("e6ad45"), 0.35, 0.2)
	var r := 2.4                   # the boiler
	var h := 0.8 + r
	box(Vector3(4.9, 0.6, 11.0), Vector3(0, 0.5, -3.0), dark, 0.0, n)
	var boiler := cyl(r, r, 8.0, Vector3.ZERO, red, 28, n)
	boiler.rotation.x = PI * 0.5
	boiler.position = Vector3(0, h, -1.4)
	var nose := cyl(r + 0.12, r + 0.12, 0.7, Vector3.ZERO, dark, 28, n)
	nose.rotation.x = PI * 0.5
	nose.position = Vector3(0, h, 2.5)
	var eye := cyl(0.75, 0.75, 0.5, Vector3.ZERO, mat(Color("ffe9a8"), 0.3), 20, n)
	eye.rotation.x = PI * 0.5
	eye.position = Vector3(0, h + 0.35, 2.95)
	for q in [-2.0, -4.0]:
		var band := cyl(r + 0.1, r + 0.1, 0.4, Vector3.ZERO, gold, 28, n)
		band.rotation.x = PI * 0.5
		band.position = Vector3(0, h, q)
	# the cab and its roof
	box(Vector3(5.1, 5.2, 3.0), Vector3(0, 3.3, -6.6), red, 0.0, n)
	box(Vector3(5.8, 0.5, 4.0), Vector3(0, 6.1, -6.4), dark, 0.0, n)
	# wheels at the sides, the cow catcher in front
	for sx in [-1.0, 1.0]:
		for q in [1.2, -1.5, -6.4]:
			var wr := 1.25 if q < -6.0 else 1.05
			var w := cyl(wr, wr, 0.5, Vector3.ZERO, gold, 20, n)
			w.rotation.z = PI * 0.5
			w.position = Vector3(sx * 2.65, wr, q)
	prism(PackedVector2Array([Vector2(-2.5, -2.8), Vector2(2.5, -2.8), Vector2(1.0, -4.8), Vector2(-1.0, -4.8)]), 0.1, 1.0, red, n)
	# it leans back by lock_tilt, so that the player, high up in front, sees one ball above the other
	var foot := z - deck
	var t0 := deg_to_rad(sim.table.lock_tilt)
	var ln := sim.table.lock_lean
	var axis := Vector3(ln.x * sin(t0), cos(t0), -ln.y * sin(t0)).normalized()
	var stack := Node3D.new()
	n.add_child(stack)
	stack.position = Vector3(0, foot + Table.BALL_R, 0)
	if t0 > 0.001:
		stack.basis = Basis(Quaternion(Vector3.UP, axis))
	# the chimney: a dark foot on the boiler, clear glass round the balls, a flared open top
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.8, 0.93, 1.0, 0.24)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	var t := Table.BALL_R + 0.25
	var top := (sim.table.lock_slots.size() - 1) * Table.BALL_R * 2.0 - Table.BALL_R + 0.5
	cyl(t + 0.2, t + 0.55, 1.5, Vector3(0, -Table.BALL_R - 1.2, 0), dark, 28, stack)
	cyl(t, t, top + Table.BALL_R, Vector3(0, -Table.BALL_R, 0), g, 28, stack)
	var lip := CylinderMesh.new()
	lip.top_radius = t + 0.6
	lip.bottom_radius = t + 0.08
	lip.height = 1.0
	lip.cap_top = false
	lip.cap_bottom = false
	lip.radial_segments = 28
	var flare := dark.duplicate() as StandardMaterial3D
	flare.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_mesh(lip, flare, Vector3(0, top + 0.5, 0), stack)
	var rim := TorusMesh.new()
	rim.inner_radius = t + 0.45
	rim.outer_radius = t + 0.8
	add_mesh(rim, gold, Vector3(0, top + 1.0, 0), stack)
	_smoke_at = n.position + stack.position + axis * (top + 1.2)
	for k in 3:
		var puff := SphereMesh.new()
		puff.radius = 1.0
		puff.height = 2.0
		puff.radial_segments = 16
		puff.rings = 8
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("f7fbf6")
		m.roughness = 1.0
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := add_mesh(puff, m, _smoke_at)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_puffs.append(mi)


## Three puffs of smoke leave the chimney when a ball comes into it or the balls go out.
func _smoke_step(delta: float) -> void:
	if sim.locks != _smoke_locks:
		_smoke_locks = sim.locks
		_smoke_t = 0.0
	_smoke_t += delta
	for k in _puffs.size():
		var u := (_smoke_t - 0.28 * k) / 1.3
		var mi := _puffs[k]
		mi.visible = u > 0.0 and u < 1.0
		if mi.visible:
			mi.position = _smoke_at + Vector3(1.6 * u * u + 0.3 * k, 6.0 * u, -2.0 * u)
			mi.scale = Vector3.ONE * lerpf(0.6, 1.7, u)
			(mi.material_override as StandardMaterial3D).albedo_color.a = 0.85 * (1.0 - u * u)


## Solid islands (spec.blocks): wood blocks filling the dead space between parts, a standup
## bank's body in green.
func _blocks() -> void:
	for bl in sim.table.spec.get("blocks", []):
		var poly := PackedVector2Array()
		for q in bl.pts:
			poly.append(Board.v2(q))
		if bl.get("style", "") == "hidden":
			continue    # a sealed pocket nobody sees: solid for the ball, nothing drawn (Guillaume: geometry first)
		var bank: bool = bl.get("style", "") == "bank"
		# style "fill": a small filler between walls, drawn like the walls so it reads as one piece
		var fill: bool = bl.get("style", "") == "fill"
		var hgt := 2.4 if bank or fill else (1.0 if bl.get("low", false) else 2.9)
		hgt = float(bl.get("h", hgt))    # a taller block (board 3: the ramp block, its lift tower)
		var col := GREEN_DARK if bank else (GREEN if fill else WOOD)
		if bl.get("style", "") == "glass":
			# board 3's lift tower: clear, so the ball can be seen going up (Guillaume, 2026-12-20)
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.8, 0.93, 1.0, 0.3)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.05
			g.metallic_specular = 0.9
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			prism(poly, 0.0, hgt, g)
			continue
		prism(soft(poly, 0.4), 0.0, hgt, mat(col, 0.8) if bank or fill else tops(mat(col, 0.8)))
	_switch_wheel()
	_record()


## Board 3's switch: a three-arm zinc wheel turning on top of the lift tower; where its arms are
## when a ball comes up decides the rail (Sim.wheel_pick).
func _switch_wheel() -> void:
	for r in sim.table.ramps:
		if r.branch.size() < 2:
			continue
		var top: Vector3 = sim.lift_top(r)
		wheel = Node3D.new()
		add_child(wheel)
		wheel.position = v3(Vector2(top.x, top.y), top.z + 0.15)
		# a zinc ring round the top and three gold paddles inside it, turning round the ball
		var ring := TorusMesh.new()
		ring.inner_radius = 2.3
		ring.outer_radius = 2.6
		add_mesh(ring, mat(ZINC, 0.25, 0.8), Vector3(0, 0.1, 0), wheel)
		var gold := mat(Color("d6961e"), 0.4, 0.3)
		for k in 3:
			var arm := BoxMesh.new()
			arm.size = Vector3(1.0, 1.4, 0.3)
			var n := add_mesh(arm, gold, Vector3.ZERO, wheel)
			n.rotation.y = k * TAU / 3.0
			n.position = Vector3(cos(k * TAU / 3.0) * 1.8, 0.7, -sin(k * TAU / 3.0) * 1.8)
		return


## The record player (spec.disc): a vinyl record turning flush in the floor. A hair above the
## playfield so it draws over it; the ball rolls on it as on the wood.
func _record() -> void:
	if not sim.table.has_disc:
		return
	var r := sim.table.disc_r
	cyl(r + 0.35, r + 0.35, 0.04, v3(sim.table.disc, 0.02), mat(ZINC, 0.3, 0.7), 64)
	record = Node3D.new()
	add_child(record)
	record.position = v3(sim.table.disc, 0.05)
	cyl(r, r, 0.03, Vector3.ZERO, mat(VINYL, 0.35), 64, record)
	var groove := mat(GROOVE, 0.4)
	for k in 5:
		var ring := TorusMesh.new()
		ring.outer_radius = r * (0.9 - 0.11 * k)
		ring.inner_radius = ring.outer_radius - 0.07
		ring.rings = 64
		ring.ring_segments = 4
		add_mesh(ring, groove, Vector3(0, 0.025, 0), record).scale.y = 0.3
	cyl(r * 0.36, r * 0.36, 0.03, Vector3(0, 0.02, 0), mat(RED, 0.8), 40, record)
	# two cream marks on the label, or a round label would not show that it turns
	for k in 2:
		box(Vector3(r * 0.2, 0.02, r * 0.09), Vector3(r * (0.22 if k == 0 else -0.22), 0.045, 0), mat(CREAM, 0.8), 0.0, record)
	# and a shine that turns with it
	for k in 2:
		var sh := box(Vector3(r * 0.5, 0.02, 0.1), Vector3.ZERO, groove, 0.0, record)
		sh.rotation.y = PI * k + 0.8
		sh.position = Vector3(cos(PI * k + 0.8), 0, -sin(PI * k + 0.8)) * r * 0.66 + Vector3(0, 0.025, 0)
	cyl(0.18, 0.18, 0.04, Vector3(0, 0.05, 0), mat(ZINC, 0.3, 0.7), 16, record)


## Playfield plastics (spec.covers, tools/model/covers.py): smoked panels on posts over every
## place the ball can't reach, from the cabinet walls to the edge of the play area.
func _covers() -> void:
	var cv: Dictionary = sim.table.spec.get("covers", {})
	if cv.is_empty():
		return
	var res: float = cv.res
	var w := int(ceil(Table.W / res)) + 1
	var h := int(ceil(Table.L / res)) + 1
	# the covered cells as a mask, smoothed up 2x so the panels' edges come out round, then
	# coloured: smoked plastic inside, a green rim along the edge
	var mask := Image.create(w, h, false, Image.FORMAT_L8)
	mask.fill(Color(0, 0, 0))
	for run in cv.runs:
		for x in range(int(run[1]), int(run[2]) + 1):
			mask.set_pixel(x, h - 1 - int(run[0]), Color(1, 1, 1))
	mask.resize(w * 2, h * 2, Image.INTERPOLATE_CUBIC)
	var img := Image.create(w * 2, h * 2, false, Image.FORMAT_RGBA8)
	var fill := Color(0.28, 0.29, 0.34, 0.62)
	var rim := Color(0.24, 0.48, 0.39, 0.95)
	for y in h * 2:
		for x in w * 2:
			var a := mask.get_pixel(x, y).r
			if a > 0.6:
				img.set_pixel(x, y, fill)
			elif a > 0.22:
				img.set_pixel(x, y, rim)
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.roughness = 0.35
	var q := QuadMesh.new()
	q.size = Vector2(w * res, h * res)
	q.orientation = PlaneMesh.FACE_Y
	var z: float = cv.get("z", 4.6)
	add_mesh(q, m, Vector3(w * res * 0.5 - res * 0.5, z, -(h * res * 0.5 - res * 0.5)))


func _slings() -> void:
	for right in [false, true]:
		var m := func(p: Vector2) -> Vector2: return Table.mirror(p) if right else p
		var a: Vector2 = m.call(sim.table.sling_a)
		var b: Vector2 = m.call(sim.table.sling_b)
		var c: Vector2 = m.call(sim.table.sling_c)
		var tri := PackedVector2Array([a, b, c])
		# the rubber ring stretched round three posts, the wooden body inside it
		var ring := Geometry2D.offset_polygon(tri, 0.55, Geometry2D.JOIN_ROUND)[0]
		prism(ring, 0.25, 1.5, mat(Color("f7f6f1"), 0.9))
		prism(soft(tri, 0.5), 0.0, 1.9, mat(WHITE, 0.7))
		for p in tri:
			cyl(0.45, 0.45, 3.0, v3(p), mat(Color("f7f6f1"), 0.8), 16)
			cyl(0.3, 0.3, 0.25, v3(p, 3.3), mat(ZINC, 0.25, 0.8), 12)
		# coloured plastic on top, a little larger, all corners round
		var pm := own_mat(RED)
		pm.roughness = 0.4
		pm.metallic_specular = 0.6
		if not look.is_empty():
			pm = tops(pm).duplicate()
		sling_mats.append(pm)
		var big := Geometry2D.offset_polygon(tri, 1.0, Geometry2D.JOIN_ROUND)[0]
		prism(big, 3.0, 3.3, pm)
	# plastics over the lane guides' bottom and the ramp mouth
	if gen:
		return
	prism(soft(PackedVector2Array([Vector2(5.3, 69.5), Vector2(13.4, 69.5), Vector2(13.4, 71.6), Vector2(9.3, 72.6), Vector2(5.3, 71.6)]), 0.6), 3.0, 3.25, mat(GREEN))


## Bowling pins (spec.pins): a turned white pin with two red bands round its neck. Once hit it changes
## colours, red with white bands, and it rocks when the ball touches it.
func _pins() -> void:
	if not sim.table.spec.has("pins"):
		return
	# the outline of a pin: [height, radius]
	var side := [[0.0, 0.52], [0.25, 0.62], [1.3, 0.9], [1.9, 0.86], [2.7, 0.52], [3.15, 0.4], [3.6, 0.46], [3.95, 0.5], [4.25, 0.42], [4.45, 0.2], [4.5, 0.02]]
	for c in sim.table.circles:
		if c.kind != "pin":
			continue
		var n := Node3D.new()
		n.position = v3(c.c)
		add_child(n)
		pin_nodes.append(n)
		var body := own_mat(PIN_WHITE)
		body.roughness = 0.25
		var band := own_mat(RED)
		band.roughness = 0.35
		pin_mats.append([body, band])
		for k in side.size() - 1:
			cyl(side[k + 1][1], side[k][1], side[k + 1][0] - side[k][0], Vector3(0, side[k][0], 0), body, 28, n)
		cyl(0.5, 0.58, 0.2, Vector3(0, 2.66, 0), band, 28, n)
		cyl(0.44, 0.47, 0.2, Vector3(0, 3.02, 0), band, 28, n)


## Holes in the floor (spec.holes): a dark cup in a ring that lights once a ball has been in.
func _holes() -> void:
	for h in sim.table.spec.get("holes", []):
		var m := own_mat(PIN_WHITE)
		m.emission_enabled = true
		m.emission = AMBER
		m.emission_energy_multiplier = 0.0
		hole_mats.append(m)
		cyl(Sim.HOLE_R + 0.5, Sim.HOLE_R + 0.5, 0.08, v3(Board.v2(h.p), 0.0), m, 32)
		cyl(Sim.HOLE_R, Sim.HOLE_R, 0.1, v3(Board.v2(h.p), 0.02), mat(Color("2a2522")), 32)


## The mill (spec.mill): four arms round a post, each with a latticed sail lying flat above the balls' heads.
func _mill() -> void:
	if not sim.mill:
		return
	mill = Node3D.new()
	mill.position = v3(sim.mill_c)
	add_child(mill)
	var wood := own_mat(GREEN)
	wood.roughness = 0.5
	var cloth := own_mat(PIN_WHITE)
	cloth.roughness = 0.6
	cyl(0.75, 0.85, 3.3, Vector3.ZERO, wood, 28, mill)
	cyl(0.35, 0.75, 0.45, Vector3(0, 3.3, 0), mat(RED, 0.35), 28, mill)
	var R := sim.mill_r
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.y = k * PI * 0.5
		mill.add_child(arm)
		# the arm a ball hits, at its height
		var w := Sim.SAIL_R
		var bar := PackedVector2Array([Vector2(0, -w), Vector2(R, -w)])
		for i in 7:
			bar.append(Vector2(R, 0) + Vector2.from_angle(-PI * 0.5 + PI * (i + 1) / 8.0) * w)
		bar.append_array([Vector2(R, w), Vector2(0, w)])
		prism(bar, 0.5, 2.7, wood, arm)
		# the sail above it, cloth under a lattice
		prism(PackedVector2Array([Vector2(1.1, 0.1), Vector2(R + 0.2, 0.1), Vector2(R + 0.2, 1.7), Vector2(1.1, 1.5)]), 2.95, 3.05, cloth, arm)
		prism(PackedVector2Array([Vector2(0.4, -0.2), Vector2(R + 0.3, -0.2), Vector2(R + 0.3, 0.2), Vector2(0.4, 0.2)]), 2.9, 3.2, wood, arm)
		for i in 4:
			var x := 1.1 + (R - 0.9) * i / 3.0
			prism(PackedVector2Array([Vector2(x - 0.07, 0.1), Vector2(x + 0.07, 0.1), Vector2(x + 0.07, 1.65), Vector2(x - 0.07, 1.65)]), 3.04, 3.12, wood, arm)
		prism(PackedVector2Array([Vector2(1.1, 0.86), Vector2(R + 0.2, 0.9), Vector2(R + 0.2, 1.02), Vector2(1.1, 0.98)]), 3.04, 3.12, wood, arm)


## The gliding target (spec.duck): a yellow rubber duck that looks where it swims and rocks when hit.
func _duck() -> void:
	if not sim.duck:
		return
	duck = Node3D.new()
	add_child(duck)
	var yellow := own_mat(Color("ffcf33"))
	yellow.roughness = 0.3
	var beak := own_mat(Color("f07a1f"))
	beak.roughness = 0.35
	var eye := own_mat(Color("1b2233"))
	eye.roughness = 0.2
	var ball := func(pos: Vector3, size: Vector3, m: Material) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 28
		sp.rings = 14
		add_mesh(sp, m, pos, duck).scale = size
	# it swims along its own +x
	ball.call(Vector3(-0.1, 1.15, 0), Vector3(2.15, 1.25, 1.6), yellow)
	ball.call(Vector3(-1.9, 1.95, 0), Vector3(0.75, 0.5, 0.6), yellow)        # the tail, turned up
	ball.call(Vector3(0.95, 3.0, 0), Vector3(1.22, 1.2, 1.15), yellow)        # the head
	ball.call(Vector3(2.15, 2.8, 0), Vector3(0.65, 0.26, 0.55), beak)
	for z in [-1.0, 1.0]:
		ball.call(Vector3(1.5, 3.35, 0.82 * z), Vector3(0.22, 0.26, 0.2), eye)
		ball.call(Vector3(-0.35, 1.55, 1.3 * z), Vector3(1.1, 0.6, 0.42), yellow)   # a wing


## The moles (spec.moles): velvet, a pink nose, two front paws on the edge of the hole. They look at the player.
func _moles() -> void:
	var fur := own_mat(Color("5a4038"))
	var belly := own_mat(Color("7a5a4e"))
	var pink := own_mat(Color("f2a3a0"))
	pink.roughness = 0.4
	var black := own_mat(Color("1d1614"))
	black.roughness = 0.2
	var tooth := own_mat(Color("fffaf0"))
	for p in sim.moles:
		var n := Node3D.new()
		n.position = v3(p)
		add_child(n)
		moles.append(n)
		var ball := func(pos: Vector3, size: Vector3, m: Material) -> void:
			var sp := SphereMesh.new()
			sp.radius = 1.0
			sp.height = 2.0
			sp.radial_segments = 28
			sp.rings = 14
			add_mesh(sp, m, pos, n).scale = size
		# +z is towards the player
		cyl(1.55, 1.75, 2.1, Vector3.ZERO, fur, 32, n)
		ball.call(Vector3(0, 2.1, 0), Vector3(1.55, 1.6, 1.55), fur)
		ball.call(Vector3(0, 2.05, 0.95), Vector3(0.95, 0.75, 0.95), belly)      # the snout
		ball.call(Vector3(0, 2.4, 1.85), Vector3(0.42, 0.34, 0.34), pink)
		for x in [-1.0, 1.0]:
			ball.call(Vector3(0.62 * x, 3.1, 0.95), Vector3(0.2, 0.24, 0.2), black)
			ball.call(Vector3(1.25 * x, 0.75, 1.35), Vector3(0.55, 0.3, 0.5), pink)   # a paw
			prism(PackedVector2Array([Vector2(0.2 * x - 0.16, -1.9), Vector2(0.2 * x + 0.16, -1.9), Vector2(0.2 * x + 0.16, -1.7), Vector2(0.2 * x - 0.16, -1.7)]), 1.25, 1.75, tooth, n)


## The cat (spec.cat): it lies on the block behind the scoop, its bowl, follows the ball with its eyes, and sleeps after a blow.
func _cat() -> void:
	if not sim.cat:
		return
	var coat := own_mat(Color("34343e"))
	coat.roughness = 0.55
	var white := own_mat(Color("fffaf0"))
	var pink := own_mat(Color("f29aa8"))
	var iris := own_mat(Color("f2c832"))
	iris.roughness = 0.2
	var dark := own_mat(Color("16161c"))
	dark.roughness = 0.1
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 20
	sp.rings = 10
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.72
	cone.height = 1.5
	cone.radial_segments = 12
	var ear := func(pos: Vector3, k: float, m: Material, turn: Vector3) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(cone, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(Vector3(k, k, k * 0.6)), pos))
	var home := v3(Vector2(sim.table.scoop.x + 0.6, sim.table.scoop.y + 4.6), 3.0)
	var made := func(at: Vector3) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for m in parts:
			parts[m].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		parts.clear()
		var one := MeshInstance3D.new()
		one.mesh = mesh
		one.position = at
		add_child(one)
		return one
	ball.call(Vector3(0.2, 1.1, -2.4), Vector3(2.1, 1.3, 2.3), coat)               # body, chest, head
	ball.call(Vector3(0, 1.0, -0.6), Vector3(1.5, 1.0, 1.2), white)
	ball.call(Vector3(0, 2.1, 0.3), Vector3(1.95, 1.6, 1.55), coat)
	ball.call(Vector3(0, 1.75, 1.35), Vector3(0.95, 0.65, 0.65), white)
	ball.call(Vector3(0, 2.7, 1.3), Vector3(0.3, 0.9, 0.5), white, Vector3(-0.5, 0, 0))
	ball.call(Vector3(0, 2.1, 1.95), Vector3(0.25, 0.18, 0.16), pink)
	for x in [-1.0, 1.0]:
		ear.call(Vector3(1.25 * x, 3.7, -0.15), 1.0, coat, Vector3(0.1, 0, -0.3 * x))
		ear.call(Vector3(1.22 * x, 3.65, 0.08), 0.68, pink, Vector3(0.1, 0, -0.3 * x))
		ball.call(Vector3(0.85 * x, 2.75, 1.2), Vector3(0.6, 0.62, 0.5), iris)
		for k in 2:
			ball.call(Vector3(1.75 * x, 1.85 + 0.28 * k, 1.45), Vector3(0.85, 0.035, 0.035), white, Vector3(0, -0.25 * x, (0.12 - 0.3 * k) * -x))
	for k in 9:                                                                     # the tail, curled along its side
		var a := 0.5 + k * 0.33
		ball.call(Vector3(0.2 + cos(a) * 2.5, 0.45, -2.5 - sin(a) * 2.1), Vector3.ONE * 0.48, white if k == 8 else coat)
	cat = made.call(home)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.85 * x, 2.95, 1.55), Vector3(0.26, 0.44, 0.3), dark)
	cat_pupils = made.call(home)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.85 * x, 2.8, 1.24), Vector3(0.7, 0.74, 0.62), coat)
		ball.call(Vector3(0.85 * x, 2.66, 1.84), Vector3(0.48, 0.07, 0.07), pink)
	cat_lids = made.call(home)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0, 0, 0), Vector3(0.55, 0.5, 1.5), coat)
		ball.call(Vector3(0, 0, 1.3), Vector3(0.75, 0.6, 0.8), white)
		cat_paws.append(made.call(home + Vector3(1.5 * x, 0.5, 0.6)))


func _cat_moves(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var naps := sim.cat_nap > 0.0
	cat_hit = Sim.CAT_NAP - sim.cat_nap if naps else 9.0
	var home := v3(Vector2(sim.table.scoop.x + 0.6, sim.table.scoop.y + 4.6), 3.0)
	cat.scale = Vector3(1.0, 1.0 + (0.035 * sin(t * 1.8) if naps else 0.01 * sin(t * 3.0)), 1.0)
	cat_lids.visible = (naps and cat_hit > 0.5) or fmod(t, 3.7) < 0.12
	cat_pupils.visible = not cat_lids.visible
	var look := Vector2.DOWN
	if not sim.balls.is_empty():
		look = (sim.balls[0].p - Vector2(home.x, -home.z)).normalized()
	cat_pupils.position = cat_pupils.position.lerp(home + Vector3(look.x * 0.24, 0, -look.y * 0.1 - 0.06), 1.0 - exp(-10.0 * delta))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var out := 0.0
		if naps and side == sim.cat_side:
			out = sin(PI * clampf(cat_hit / 0.4, 0.0, 1.0))
		var rest := home + Vector3(1.5 * side, 0.5, 0.6)
		var far := v3(sim.cat_at + Vector2(side * 2.2, 0.8), 1.6)
		cat_paws[i].position = rest.lerp(far, out) + Vector3(0, 1.6 * out * (1.0 - out), 0)
		cat_paws[i].scale = Vector3(1.0, 1.0, 1.0 + 1.5 * out)


## The frog (spec.puff): it sits on the block and looks down the table; its throat is the bumper, a round bag that grows.
func _frog() -> void:
	if not sim.puff:
		return
	var skin := own_mat(Color("5fae4b"))
	skin.roughness = 0.35
	var deep := own_mat(Color("3f8a3c"))
	var belly := own_mat(Color("f6efb8"))
	var white := own_mat(Color("fffdf4"))
	var dark := own_mat(Color("2b2b33"))
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 24
	sp.rings = 12
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos))
	var made := func(at: Vector3) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for m in parts:
			parts[m].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		parts.clear()
		var one := MeshInstance3D.new()
		one.mesh = mesh
		one.position = at
		add_child(one)
		return one
	var home := v3(sim.puff_at + Vector2(0, 2.6), 3.0)
	ball.call(Vector3(0, 1.5, -1.6), Vector3(3.0, 1.7, 2.9), skin)          # body, head, belly
	ball.call(Vector3(0, 2.0, 0.6), Vector3(2.9, 1.5, 2.0), skin)
	ball.call(Vector3(0, 1.25, 0.95), Vector3(2.7, 1.15, 1.9), belly)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(2.75 * x, 1.0, -2.0), Vector3(1.0, 1.0, 2.0), deep, Vector3(0, 0.45 * x, 0))      # back legs
		ball.call(Vector3(3.3 * x, 0.35, -0.3), Vector3(0.6, 0.3, 1.1), skin, Vector3(0, -0.5 * x, 0))
		ball.call(Vector3(1.7 * x, 3.1, -0.1), Vector3(1.05, 1.05, 1.05), skin)                             # eyes
		ball.call(Vector3(1.75 * x, 3.55, 0.35), Vector3(0.82, 0.82, 0.82), white)
		ball.call(Vector3(1.72 * x, 3.95, 0.72), Vector3(0.46, 0.44, 0.44), dark)
		ball.call(Vector3(1.9 * x, 4.28, 0.78), Vector3(0.14, 0.14, 0.14), white)
		ball.call(Vector3(0.45 * x, 3.05, 1.75), Vector3(0.12, 0.08, 0.12), deep)                           # nostrils
	for q in [Vector3(-1.2, 3.05, -2.0), Vector3(0.9, 3.1, -1.7), Vector3(0.1, 3.0, -3.0)]:
		ball.call(q, Vector3(0.55, 0.2, 0.5), deep)
	frog = made.call(home)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(1.75 * x, 3.55, 0.35), Vector3(0.9, 0.9, 0.9), skin)
	frog_lids = made.call(home)
	frog_lids.visible = false
	var bag := own_mat(Color("fbf3a6"))
	bag.roughness = 0.2
	throat = add_mesh(sp, bag, v3(sim.puff_at, 1.6))


func _breathe() -> void:
	var t := Time.get_ticks_msec() * 0.001
	var r := sim.puff_r
	var full := (r - sim.puff_lo) / (sim.puff_hi - sim.puff_lo)
	var shake := 0.05 * sin(t * 45.0) if sim.puff_wait > 0.0 else 0.012 * sin(t * 2.2)
	throat.scale = Vector3(r * (1.0 + shake), 1.7 + 1.1 * full, r * (1.0 - shake))
	throat.position.y = 1.7 + 0.9 * full
	frog.scale = Vector3(1.0 + 0.04 * full, 1.0 + shake, 1.0)
	frog_lids.visible = sim.puff_wait > 0.0 or fmod(t, 4.3) < 0.13


## The picnic (spec.ants): a checked cloth with five good things on the block's roof, the ant, and its hole in the wall.
func _picnic() -> void:
	if not sim.ants:
		return
	var red := own_mat(Color("e0453a"))
	var cream := own_mat(Color("fff6e0"))
	var green := own_mat(Color("4f9a4a"))
	var gold := own_mat(Color("e8a848"))
	var brown := own_mat(Color("9a5a34"))
	var yellow := own_mat(Color("ffd24a"))
	var pink := own_mat(Color("f7a3b5"))
	var dark := own_mat(Color("3a2a2c"))
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 16
	sp.rings = 8
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos))
	var shape := func(mesh: Mesh, pos: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(mesh, 0, Transform3D(Basis.from_euler(turn), pos))
	var made := func() -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for m in parts:
			parts[m].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		parts.clear()
		var one := MeshInstance3D.new()
		one.mesh = mesh
		add_child(one)
		return one
	# the cloth, checked by a small picture of its own
	var block: PackedVector2Array = []
	for b in sim.table.spec.blocks:
		if b.name == "table":
			for p in b.pts:
				block.append(Board.v2(p))
	var mid := sim.ant_way[0]
	var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
	for x in 4:
		for y in 4:
			img.set_pixel(x, y, [Color("fffaf0"), Color("f29a90"), Color("dd4a3f")][int(x < 2) + int(y < 2)])
	var check := own_mat(Color.WHITE)
	check.albedo_texture = ImageTexture.create_from_image(img)
	check.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	check.roughness = 0.9
	var top := -INF
	var lo := INF
	var hi := -INF
	for p in block:
		top = maxf(top, p.y)
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	var peak := Vector2((lo + hi) * 0.5, top)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth := PackedVector2Array([Vector2(lo + 0.6, top - 8.6), Vector2(lo + 0.6, top - 5.7), Vector2(peak.x - 0.5, top - 0.8), Vector2(hi - 0.6, top - 5.8), Vector2(hi - 0.6, top - 8.6)])
	var tri := Geometry2D.triangulate_polygon(cloth)
	for k in range(0, tri.size(), 3):
		var t3 := [cloth[tri[k]], cloth[tri[k + 1]], cloth[tri[k + 2]]]
		if (t3[1] - t3[0]).cross(t3[2] - t3[0]) > 0.0:
			t3.reverse()
		for p: Vector2 in t3:
			st.set_normal(Vector3.UP)
			st.set_uv(p / 2.0)
			st.add_vertex(v3(p, 3.08))
	add_mesh(st.commit(), check, Vector3.ZERO)
	# five good things: a strawberry, cheese, a croissant, a cupcake, two cherries
	ball.call(Vector3(0, 0.95, 0), Vector3(0.95, 1.05, 0.95), red)
	ball.call(Vector3(0, 0.55, 0), Vector3(0.68, 0.6, 0.68), red)
	for k in 5:
		ball.call(Vector3(cos(TAU * k / 5.0) * 0.5, 1.9, sin(TAU * k / 5.0) * 0.5), Vector3(0.5, 0.12, 0.24), green, Vector3(0, -TAU * k / 5.0, 0))
	food_nodes.append(made.call())
	var wedge := PrismMesh.new()
	wedge.size = Vector3(2.5, 2.3, 1.3)
	shape.call(wedge, Vector3(0, 0.66, 0), yellow, Vector3(-PI / 2.0, 0, 0))
	for q in [Vector3(-0.4, 1.3, 0.5), Vector3(0.45, 1.3, 0.55), Vector3(0.05, 1.3, -0.3)]:
		ball.call(q, Vector3(0.24, 0.07, 0.24), gold)
	food_nodes.append(made.call())
	for k in 7:
		var t := (k - 3) / 3.0
		var r := 0.85 - 0.5 * absf(t)
		ball.call(Vector3(t * 1.45, 0.75, 0.7 * t * t), Vector3(0.42, r, r), gold if k % 2 == 0 else brown, Vector3(0, -0.8 * t, 0))
	food_nodes.append(made.call())
	var cup := CylinderMesh.new()
	cup.top_radius = 1.0
	cup.bottom_radius = 0.7
	cup.height = 1.0
	shape.call(cup, Vector3(0, 0.5, 0), brown)
	ball.call(Vector3(0, 1.15, 0), Vector3(1.1, 0.55, 1.1), pink)
	ball.call(Vector3(0, 1.6, 0), Vector3(0.75, 0.5, 0.75), pink)
	ball.call(Vector3(0, 2.15, 0), Vector3(0.32, 0.32, 0.32), red)
	food_nodes.append(made.call())
	for x in [-0.65, 0.65]:
		ball.call(Vector3(x, 0.68, 0.2), Vector3(0.68, 0.66, 0.68), red)
		ball.call(Vector3(x * 0.5, 1.6, -0.1), Vector3(0.09, 0.75, 0.09), green, Vector3(-0.3, 0, x * 0.75))
	ball.call(Vector3(0.35, 2.3, -0.35), Vector3(0.6, 0.1, 0.3), green, Vector3(0, 0.5, 0.2))
	food_nodes.append(made.call())
	for q in [Vector2(-3.7, -6.2), Vector2(-1.9, -3.6), Vector2(3.7, -7.0), Vector2(0.7, -2.6), Vector2(3.0, -4.9)]:
		food_home.append(v3(peak + q, 3.1))
	# the ant: three round parts, six legs, two feelers
	ball.call(Vector3(0, 0.95, -1.35), Vector3(0.85, 0.75, 1.0), dark)
	ball.call(Vector3(0, 0.85, 0.0), Vector3(0.55, 0.5, 0.65), dark)
	ball.call(Vector3(0, 1.1, 1.15), Vector3(0.75, 0.7, 0.68), dark)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.36 * x, 1.4, 1.62), Vector3(0.26, 0.28, 0.2), cream)
		ball.call(Vector3(0.36 * x, 1.42, 1.8), Vector3(0.12, 0.14, 0.08), dark)
		ball.call(Vector3(0.42 * x, 1.95, 1.5), Vector3(0.08, 0.5, 0.08), dark, Vector3(0.6, 0, -0.35 * x))
		ball.call(Vector3(0.6 * x, 2.35, 1.8), Vector3(0.16, 0.16, 0.16), red)
		for z in [-0.55, 0.05, 0.6]:
			ball.call(Vector3(0.95 * x, 0.55, z * 1.5), Vector3(0.62, 0.12, 0.12), dark, Vector3(0, -0.5 * z * x, -0.65 * x))
	ant = made.call()
	# its hole at the foot of the wall
	var last := sim.ant_way[-1]
	var dir := (sim.ant_way[-2] - last).normalized()
	for k in 2:
		var disc := CylinderMesh.new()
		disc.top_radius = 2.2 - 0.45 * k
		disc.bottom_radius = disc.top_radius
		disc.height = 2.4 + 0.2 * k
		add_mesh(disc, brown if k == 0 else dark, v3(last - dir * 1.6, 1.0)).rotation = Vector3(PI / 2.0, dir.angle() + PI / 2.0, 0)
	for q in [Vector3(0, 1.3, 2.4), Vector3(-1.9, 0.9, 1.7), Vector3(1.8, 0.8, 1.6)]:
		ball.call(v3(last - dir * 2.2, 2.9) + Vector3(0, 0, q.x), Vector3(1.0, q.y, q.z), brown)
	made.call()


func _ant_walk(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var at := sim.ant_p()
	var down := sim.ant_way[0].distance_to(sim.ant_way[1])
	var h := 3.1 * (1.0 - smoothstep(0.45, 1.0, sim.ant_s / down))
	ant.visible = sim.ant_go != 0
	var turn := Vector2(0, -1).angle_to(sim.ant_dir) + 0.12 * sin(t * 16.0)
	ant.rotation.y = lerp_angle(ant.rotation.y, turn, 1.0 - exp(-12.0 * delta))
	ant.position = v3(at, h + 0.08 * absf(sin(t * 20.0)))
	food_t = minf(1.0, food_t + delta / 0.6)
	var load := sim.food - 1
	for i in food_nodes.size():
		var n := food_nodes[i]
		n.visible = i < sim.food
		n.scale = Vector3.ONE
		if i == load and sim.ant_go == 1:
			n.position = ant.position + Vector3(0, 1.75, 0)
			food_from = n.position
			food_back = i
			food_t = 0.0
		elif i == food_back and food_t < 1.0:
			n.position = food_from.lerp(food_home[i], food_t) + Vector3(0, 20.0 * food_t * (1.0 - food_t), 0)
		else:
			n.position = food_home[i]


## The cuckoo clock (spec.clock): two hands that turn on the painted face, a small house on the block's roof, and the
## cuckoo on its arm behind a round door in the wall.
func _cuckoo_clock() -> void:
	if not sim.clock:
		return
	var face: Array = sim.table.spec.clock.face
	var red := own_mat(Color("d4503a"))
	var ink := own_mat(Color("2c2a2e"))
	var cream := own_mat(Color("fbf3e0"))
	var wood := own_mat(Color("8a5a3c"))
	var blue := own_mat(Color("4d9fd0"))
	var yellow := own_mat(Color("ffc53d"))
	var r: float = face[2]
	for k in 2:                                                   # a tapered hand with a round tail, just over the floor
		var hand := Node3D.new()
		hand.position = v3(Vector2(face[0], face[1]), 0.0)
		add_child(hand)
		clock_hands.append(hand)
		var l := r * (0.5 if k == 0 else 0.78)
		var w := 0.5 if k == 0 else 0.36
		prism(PackedVector2Array([Vector2(-w, -1.3), Vector2(w, -1.3), Vector2(w * 0.8, l - 1.0), Vector2(0, l), Vector2(-w * 0.8, l - 1.0)]), 0.02, 0.06 + 0.03 * k, ink if k == 0 else red, hand)
	var hub := CylinderMesh.new()
	hub.top_radius = 0.75
	hub.bottom_radius = 0.75
	hub.height = 0.12
	add_mesh(hub, red, v3(Vector2(face[0], face[1]), 0.08))
	# the door: a dark round hole with a wooden frame, on the wall where the arm comes out
	var dir := (sim.bird_at - sim.bird_in).normalized()
	var wall := sim.bird_in + dir * 1.05
	for k in 2:
		var disc := CylinderMesh.new()
		disc.top_radius = 1.65 - 0.35 * k
		disc.bottom_radius = disc.top_radius
		disc.height = 0.5 + 0.1 * k
		var n := add_mesh(disc, wood if k == 0 else ink, v3(wall, 1.7))
		n.rotation = Vector3(PI / 2.0, dir.angle() + PI / 2.0, 0)
	# a chalet on the roof of the block
	var at := v3(Vector2(sim.table.spec.clock.door[0] + 7.4, sim.table.spec.clock.door[1] + 6.6), 3.0)
	var house := Node3D.new()
	house.position = at
	add_child(house)
	var box := func(size: Vector3, pos: Vector3, m: Material, turn := 0.0) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		add_mesh(mesh, m, pos, house).rotation.z = turn
	box.call(Vector3(4.2, 2.2, 3.2), Vector3(0, 1.1, 0), cream)
	var gable := PrismMesh.new()
	gable.size = Vector3(4.2, 1.9, 3.2)
	add_mesh(gable, cream, Vector3(0, 3.15, 0), house)
	for x in [-1.0, 1.0]:
		box.call(Vector3(3.5, 0.3, 4.2), Vector3(1.28 * x, 3.35, 0), red, -0.735 * x)
		box.call(Vector3(0.5, 1.1, 0.14), Vector3(1.15 * x, 1.1, 1.65), red)     # shutters
	box.call(Vector3(1.3, 1.1, 0.1), Vector3(0, 1.1, 1.62), ink)
	box.call(Vector3(3.4, 0.3, 0.7), Vector3(0, 0.3, 1.85), wood)                 # a balcony
	# the arm and the bird
	cuckoo_arm = Node3D.new()
	add_child(cuckoo_arm)
	var rod := BoxMesh.new()
	rod.size = Vector3(0.5, 0.3, 1.0)
	add_mesh(rod, wood, Vector3(0, 0, -0.5), cuckoo_arm)
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 18
	sp.rings = 9
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos))
	ball.call(Vector3(0, 1.75, 0), Vector3(1.25, 1.2, 1.5), blue)
	ball.call(Vector3(0, 1.5, 0.45), Vector3(1.0, 0.95, 1.2), cream)
	ball.call(Vector3(0, 3.1, 0.55), Vector3(1.05, 1.0, 1.0), blue)
	ball.call(Vector3(0, 3.0, 1.65), Vector3(0.34, 0.26, 0.62), yellow)
	ball.call(Vector3(0, 4.15, 0.3), Vector3(0.2, 0.5, 0.42), red, Vector3(-0.4, 0, 0))     # a crest
	ball.call(Vector3(0, 2.1, -1.7), Vector3(0.6, 0.22, 1.1), blue, Vector3(0.45, 0, 0))    # the tail
	for x in [-1.0, 1.0]:
		ball.call(Vector3(1.2 * x, 1.95, -0.25), Vector3(0.3, 0.75, 1.15), red, Vector3(0.25, 0, 0))
		ball.call(Vector3(0.5 * x, 3.4, 1.3), Vector3(0.3, 0.32, 0.22), cream)
		ball.call(Vector3(0.52 * x, 3.42, 1.48), Vector3(0.15, 0.17, 0.1), ink)
	var mesh := ArrayMesh.new()
	for m in parts:
		parts[m].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var one := MeshInstance3D.new()
	one.mesh = mesh
	add_child(one)
	cuckoo = one


func _clockwork(delta: float) -> void:
	# the hands follow the clock without jumping, and never run backwards
	if clock_shown < 0.0 or clock_shown > sim.clock_min:
		clock_shown = sim.clock_min
	clock_shown = minf(sim.clock_min, lerpf(clock_shown, sim.clock_min, 1.0 - exp(-5.0 * delta)) + 2.0 * delta)
	clock_hands[0].rotation.y = -TAU * fposmod(clock_shown / 720.0, 1.0)
	clock_hands[1].rotation.y = -TAU * fposmod(clock_shown / 60.0, 1.0)
	var out := sim.bird
	var at := sim.bird_p()
	cuckoo.visible = out > 0.05
	cuckoo_arm.visible = cuckoo.visible
	var calls := absf(sin(sim.bird_time * 5.0)) if sim.bird_time > 0.0 else 0.0
	cuckoo.position = v3(at, 0.15)
	# it faces the player, a little towards the way it came out, and bows as it calls
	cuckoo.rotation = Vector3(0.28 * calls + 0.5 * sim.bird_flash, lerp_angle(0.0, (sim.bird_at - sim.bird_in).angle() + PI / 2.0, 0.45), 0)
	cuckoo.scale = Vector3.ONE * lerpf(0.5, 1.0, out)
	cuckoo_arm.position = v3(at, 1.5)
	cuckoo_arm.rotation.y = (sim.bird_at - sim.bird_in).angle() + PI / 2.0
	cuckoo_arm.scale.z = maxf(0.01, at.distance_to(sim.bird_in))


const DIVE_S0 := 1.4    # how far into the tower the ball is taken (tools/model: `at` lies this far behind its front)

## How high the board stands `s` cm behind the front of the tower: a steep chute up to its roof, then the long plank.
static func dive_h(s: float) -> float:
	return lerpf(0.05, 3.0, clampf((s + 0.5) / 3.3, 0.0, 1.0)) if s < 2.8 else 3.0 + (s - 2.8) * 0.3


## The diving board (spec.dive): a blue chute from the floor onto the tower and a springy white plank with a red end
## between two rails, over the tower's tip; and the splash, a crown of drops.
func _diving_board() -> void:
	if not sim.dive:
		return
	var blue := own_mat(Color("2b7fc0"))
	var white := own_mat(Color("fffaf0"))
	var red := own_mat(Color("d83a34"))
	var steel := own_mat(Color("dfe6ec"))
	steel.metallic = 0.7
	steel.roughness = 0.3
	var base := Node3D.new()
	base.position = v3(sim.dive_at - sim.dive_u * DIVE_S0, 0.0)
	base.rotation.y = sim.dive_u.angle() - PI / 2.0
	add_child(base)
	var run := DIVE_S0 + sim.dive_at.distance_to(sim.dive_tip)
	var box := func(s0: float, s1: float, wide: float, thick: float, m: Material, parent: Node3D, x := 0.0, up := 0.0) -> void:
		var h0 := dive_h(s0) + up
		var h1 := dive_h(s1) + up
		var mesh := BoxMesh.new()
		mesh.size = Vector3(wide, thick, Vector2(s1 - s0, h1 - h0).length())
		var n := add_mesh(mesh, m, Vector3(x, (h0 + h1) * 0.5 - thick * 0.5, -(s0 + s1) * 0.5), parent)
		n.rotation.x = atan2(h1 - h0, s1 - s0)
	box.call(-0.5, 2.8, 3.9, 0.3, blue, base)
	dive_plank = Node3D.new()
	dive_plank.position = Vector3(0, dive_h(2.8), -2.8)
	base.add_child(dive_plank)
	var on := Node3D.new()                          # so that the plank's own numbers stay those of the tower
	on.position = -dive_plank.position
	dive_plank.add_child(on)
	box.call(2.8, run + 1.0, 3.3, 0.32, white, on)
	box.call(run + 1.0, run + 1.9, 3.3, 0.33, red, on)
	for x in [-1.0, 1.0]:
		box.call(2.9, run - 1.6, 0.26, 0.26, steel, base, 1.95 * x, 1.7)
		for s in [3.0, run - 1.7]:
			var post := CylinderMesh.new()
			post.top_radius = 0.14
			post.bottom_radius = 0.14
			post.height = 2.2
			add_mesh(post, steel, Vector3(1.95 * x, dive_h(s) + 0.5, -s), base)
	var spray := own_mat(Color("f4fbff"))
	dive_splash = Node3D.new()
	dive_splash.visible = false
	add_child(dive_splash)
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 10
	sp.rings = 5
	var st := SurfaceTool.new()
	for i in 24:                                    # two crowns of drops, the inner one higher
		var t := TAU * (i % 12) / 12.0 + (0.0 if i < 12 else 0.26)
		var r := 2.6 if i < 12 else 1.5
		var size := 0.34 if i < 12 else 0.44
		st.append_from(sp, 0, Transform3D(Basis.from_scale(Vector3(size, size * 1.3, size)), Vector3(cos(t) * r, (1.4 if i < 12 else 2.6) + 0.5 * (i % 2), sin(t) * r)))
	add_mesh(st.commit(), spray, Vector3.ZERO, dive_splash)


## Every frame: the ball climbs the board, which bends under it and swings when it has jumped, and flies in an arc.
func _jump(delta: float) -> void:
	dive_swing = move_toward(dive_swing, 0.0, delta * 1.2)
	var bend := 0.0
	if sim.dive_ball != null and balls.has(sim.dive_ball.id):
		var n: Node3D = balls[sim.dive_ball.id]
		var top := dive_h(DIVE_S0 + sim.dive_at.distance_to(sim.dive_tip)) + Table.BALL_R
		if sim.dive_t < 1.0 or sim.dive_ring < 0:
			var s := DIVE_S0 + (sim.dive_ball.p - sim.dive_at).dot(sim.dive_u)
			bend = -0.09 * clampf((s - 4.0) / 5.0, 0.0, 1.0)
			n.position = v3(sim.dive_ball.p, dive_h(s) + Table.BALL_R + 12.0 * bend * clampf((s - 3.0) / 6.0, 0.0, 1.0))
			dive_swing = 1.0
		else:
			var u := clampf(sim.dive_t - 1.0, 0.0, 1.0)
			n.position = v3(sim.dive_ball.p, lerpf(top, Table.BALL_R * 0.3, u) + 26.0 * u * (1.0 - u))
	dive_plank.rotation.x = bend if bend != 0.0 else 0.1 * dive_swing * sin(dive_swing * 38.0)
	dive_splash.visible = sim.dive_flash > 0.0
	if dive_splash.visible:
		var t := 1.0 - sim.dive_flash
		dive_splash.position = v3(sim.dive_to, -3.0 + 14.0 * t * (1.0 - t))
		dive_splash.scale = Vector3(0.6 + 0.9 * t, 1.0, 0.6 + 0.9 * t)


## The kangaroo (spec.roo): upright on two big feet, with its tail on the ground behind it, a red scarf and a pouch
## the ball looks out of. One mesh, as the sheep.
func _kangaroo() -> void:
	if not sim.roo:
		return
	var fur := own_mat(Color("d98545"))
	var light := own_mat(Color("fbe6c8"))
	var dark := own_mat(Color("3a2a2e"))
	var red := own_mat(Color("d8403a"))
	var inner := own_mat(Color("8a4a34"))
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 18
	sp.rings = 9
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := Vector3.ZERO) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos))
	ball.call(Vector3(0, 2.0, -0.35), Vector3(1.6, 1.75, 1.45), fur)                       # haunches, chest, neck
	ball.call(Vector3(0, 3.7, -0.15), Vector3(1.08, 1.5, 0.95), fur)
	ball.call(Vector3(0, 3.75, 0.25), Vector3(0.75, 1.1, 0.72), light)
	ball.call(Vector3(0, 4.75, 0.1), Vector3(1.35, 0.42, 1.25), red)                        # the scarf
	ball.call(Vector3(0, 5.85, 0.25), Vector3(0.95, 0.92, 1.0), fur)                        # the head, its long nose
	ball.call(Vector3(0, 5.6, 1.15), Vector3(0.6, 0.5, 0.72), light)
	ball.call(Vector3(0, 5.8, 1.78), Vector3(0.27, 0.2, 0.18), dark)
	ball.call(Vector3(0, 2.0, 0.85), Vector3(1.28, 1.15, 0.75), light)                      # the pouch and its dark mouth
	ball.call(Vector3(0, 2.75, 0.95), Vector3(1.05, 0.34, 0.66), inner)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.55 * x, 7.1, -0.1), Vector3(0.34, 0.98, 0.24), fur, Vector3(0, 0, -0.28 * x))
		ball.call(Vector3(0.56 * x, 7.1, 0.08), Vector3(0.18, 0.7, 0.14), light, Vector3(0, 0, -0.28 * x))
		ball.call(Vector3(0.62 * x, 6.2, 0.86), Vector3(0.2, 0.25, 0.17), dark)
		ball.call(Vector3(1.1 * x, 3.9, 0.65), Vector3(0.28, 0.28, 0.85), fur, Vector3(0.5, 0.15 * x, 0))   # arms
		ball.call(Vector3(1.0 * x, 3.5, 1.4), Vector3(0.27, 0.27, 0.3), dark)
		ball.call(Vector3(1.35 * x, 1.45, 0.0), Vector3(0.68, 1.15, 1.1), fur)                 # thighs and long feet
		ball.call(Vector3(1.3 * x, 0.32, 1.0), Vector3(0.45, 0.32, 1.4), fur)
		ball.call(Vector3(1.3 * x, 0.3, 2.15), Vector3(0.36, 0.26, 0.34), dark)
	for k in 18:                                                                             # the tail
		var t := k / 17.0
		var r := lerpf(0.8, 0.24, t)
		ball.call(Vector3(0.9 * t * t, lerpf(1.35, r, sqrt(t)), -1.3 - 3.0 * t), Vector3(r, r, maxf(r, 0.45)), fur)
	var mesh := ArrayMesh.new()
	for m in parts:
		parts[m].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var one := MeshInstance3D.new()
	one.mesh = mesh
	add_child(one)
	kangaroo = one


## Every frame: a leap is an arc, high enough to clear the ramp, with a crouch at both ends; the ball rides in the
## pouch, then flies to its lane.
func _leap(delta: float) -> void:
	var i := mini(int(sim.roo_t), sim.roo_way.size() - 2)
	var a: Vector3 = sim.roo_way[i]
	var b: Vector3 = sim.roo_way[i + 1]
	var t := sim.roo_t - i
	var arc := 4.0 * t * (1.0 - t)
	var high := 11.0 if Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) > 13.0 else 5.5
	var h := lerpf(a.z, b.z, t) + high * arc
	var at := sim.roo_p()
	kangaroo.position = v3(at, h)
	# at home it faces the player; on its way it turns three quarters, so that the ball can still be seen
	var look := Vector2(0.15 * sin(Time.get_ticks_msec() * 0.0011), -1.0)
	if sim.roo_go in [1, 3]:
		look = Vector2((b.x - a.x) * (1.0 if sim.roo_go == 1 else -1.0), -5.0 if sim.roo_go == 1 else -9.0)
	kangaroo.rotation.y = lerp_angle(kangaroo.rotation.y, Vector2(0, -1).angle_to(look), 1.0 - exp(-9.0 * delta))
	var squat := maxf(0.0, 1.0 - arc * 4.0) * (1.0 if sim.roo_go in [1, 3] else 0.0)
	var breath := 0.012 * sin(Time.get_ticks_msec() * 0.003)
	kangaroo.scale = Vector3(1.0 + 0.1 * squat, 1.0 - 0.2 * squat + breath, 1.0 + 0.1 * squat)
	if sim.roo_ball != null and balls.has(sim.roo_ball.id):
		var n: Node3D = balls[sim.roo_ball.id]
		var pouch: Vector3 = kangaroo.transform * Vector3(0, 3.0, 1.0)
		if sim.roo_go == 2:
			var u := clampf(sim.roo_toss, 0.0, 1.0)
			n.position = pouch.lerp(v3(sim.roo_lane, Table.BALL_R), u) + Vector3(0, 16.0 * u * (1.0 - u), 0)
		else:
			n.position = pouch


## The sheep (spec.sheep): a ball of wool on four short legs, a dark face with sleepy eyes; the last one is black.
func _sheep() -> void:
	var dark := own_mat(Color("3a3340"))
	var pink := own_mat(Color("f2a7a7"))
	var white := own_mat(Color("fffdf8"))
	# a sheep is over thirty balls, drawn as one mesh with a surface for each colour, so four of them stay light to draw
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 16
	sp.rings = 8
	var parts := {}
	var ball := func(pos: Vector3, size: Vector3, m: Material, turn := 0.0) -> void:
		if not parts.has(m):
			parts[m] = SurfaceTool.new()
		parts[m].append_from(sp, 0, Transform3D(Basis(Vector3(0, 0, 1), turn) * Basis.from_scale(size), pos))
	for i in sim.sheep.size():
		var black: bool = i == sim.sheep.size() - 1
		var wool := own_mat(Color("4b4358") if black else Color("fbf6ec"))
		wool.roughness = 0.95
		var face := own_mat(Color("e9ddd0")) if black else dark
		parts.clear()
		ball.call(Vector3(0, 2.0, -0.1), Vector3(1.6, 1.35, 1.65), wool)
		for k in 9:                                                       # locks of wool all round and on top
			var t := TAU * k / 9.0
			ball.call(Vector3(cos(t) * 1.3, 1.75, sin(t) * 1.35 - 0.1), Vector3(0.68, 0.72, 0.68), wool)
		for k in 6:
			var t := TAU * k / 6.0 + 0.3
			ball.call(Vector3(cos(t) * 0.8, 2.85, sin(t) * 0.85 - 0.25), Vector3(0.66, 0.56, 0.66), wool)
		ball.call(Vector3(0, 3.15, -0.25), Vector3(0.7, 0.5, 0.7), wool)
		ball.call(Vector3(0, 2.55, 1.35), Vector3(0.72, 0.85, 0.72), face)
		ball.call(Vector3(0, 3.3, 1.05), Vector3(0.62, 0.42, 0.5), wool)
		ball.call(Vector3(0, 2.3, 1.98), Vector3(0.3, 0.18, 0.16), pink)
		for x in [-1.0, 1.0]:
			ball.call(Vector3(0.98 * x, 2.85, 1.15), Vector3(0.48, 0.2, 0.26), face, -0.35 * x)
			ball.call(Vector3(0.34 * x, 2.88, 1.88), Vector3(0.24, 0.24, 0.15), white)
			ball.call(Vector3(0.31 * x, 2.84, 2.02), Vector3(0.12, 0.13, 0.08), dark)
			for z in [-0.9, 0.85]:
				ball.call(Vector3(0.7 * x, 0.5, z), Vector3(0.27, 0.62, 0.27), face)
		var mesh := ArrayMesh.new()
		for m in parts:
			parts[m].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		var one := MeshInstance3D.new()
		one.mesh = mesh
		add_child(one)
		sheep_nodes.append(one)


## The whale (spec.whale), seen from above and heading for the player: its head over the mouth, which is a notch in
## the block below, its tail curled up behind, and the fountain that shows when it blows a ball out.
func _whale() -> void:
	if not sim.whale:
		return
	var at := sim.whale_mouth + Vector2(0, 3.2)
	var blue := own_mat(Color("27476e"))
	blue.roughness = 0.45
	var pale := own_mat(Color("f4f1e6"))
	var dark := own_mat(Color("15202e"))
	dark.roughness = 0.2
	var cheek := own_mat(Color("e8857a"))
	var spray := own_mat(Color("eefaff"))
	spray.roughness = 0.25
	var ball := func(pos: Vector3, size: Vector3, m: Material, parent: Node3D, turn := 0.0) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 32
		sp.rings = 16
		var n := add_mesh(sp, m, pos, parent)
		n.scale = size
		n.rotation.y = turn
	whale = Node3D.new()
	whale.position = v3(at)
	add_child(whale)
	ball.call(Vector3(0, 5.3, 0.9), Vector3(5.0, 2.3, 7.0), blue, whale)                       # the head, over the mouth
	ball.call(Vector3(-3.4, 4.9, -3.6), Vector3(6.2, 1.9, 3.7), blue, whale, -0.55)            # the body, turning to the tail
	ball.call(Vector3(-7.6, 5.0, -6.0), Vector3(3.2, 1.0, 1.5), blue, whale, -0.5)
	ball.call(Vector3(-10.1, 5.6, -8.0), Vector3(2.3, 0.45, 1.15), blue, whale, 0.15)            # the flukes
	ball.call(Vector3(-7.6, 5.6, -8.9), Vector3(1.15, 0.45, 2.1), blue, whale, -0.35)
	for side in [-1.0, 1.0]:
		ball.call(Vector3(4.15 * side, 5.9, 3.3), Vector3(0.85, 0.95, 0.95), pale, whale)       # eyes
		ball.call(Vector3(4.35 * side, 6.45, 3.65), Vector3(0.48, 0.52, 0.55), dark, whale)
		ball.call(Vector3(4.5 * side, 6.95, 3.5), Vector3(0.16, 0.12, 0.16), pale, whale)
		ball.call(Vector3(3.5 * side, 5.7, 5.3), Vector3(0.8, 0.5, 0.55), cheek, whale)
		ball.call(Vector3(5.4 * side, 4.4, -0.2), Vector3(1.9, 0.4, 1.05), blue, whale, 0.5 * side)  # fins
	ball.call(Vector3(0, 7.45, -1.6), Vector3(0.75, 0.2, 0.5), dark, whale)                     # the blowhole
	# the upper lip: a pale band round the front of the head
	for i in 15:
		var t := PI * (i + 0.5) / 15.0
		ball.call(Vector3(4.15 * cos(t), 4.1, 1.9 + 5.4 * sin(t)), Vector3(0.62, 0.5, 0.62), pale, whale)
	whale_spout = Node3D.new()
	whale_spout.position = v3(at + Vector2(0, 1.6), 7.4)
	add_child(whale_spout)
	for i in 6:
		ball.call(Vector3(0, 0.7 * i, 0), Vector3(0.42 + 0.05 * i, 0.55, 0.42 + 0.05 * i), spray, whale_spout)
	for i in 10:
		var t := TAU * i / 10.0
		ball.call(Vector3(cos(t) * 1.5, 4.5, sin(t) * 1.5), Vector3(0.62, 0.55, 0.62), spray, whale_spout)
		ball.call(Vector3(cos(t + 0.3) * 2.6, 3.5 - 0.5 * (i % 2), sin(t + 0.3) * 2.6), Vector3(0.38, 0.42, 0.38), spray, whale_spout)


## Where a point of the way (0 to 1) along the stream is.
func _along_stream(at: float) -> Vector2:
	var left := at * stream_len
	for i in sim.stream.size() - 1:
		var l := sim.stream[i].distance_to(sim.stream[i + 1])
		if left <= l:
			return sim.stream[i].lerp(sim.stream[i + 1], left / l)
		left -= l
	return sim.stream[-1]


## The dam (spec.dam): three logs one on the other, the lodge of sticks with the beaver on it, and the water, which
## shows only while it runs.
func _beaver() -> void:
	if not sim.dam:
		return
	var bark := own_mat(Color("8a5a3a"))
	var cut := own_mat(Color("f2d3a0"))
	var stick := own_mat(Color("6b4329"))
	var fur := own_mat(Color("74452a"))
	var belly := own_mat(Color("c08a5c"))
	var dark := own_mat(Color("2b1a12"))
	dark.roughness = 0.25
	var white := own_mat(Color("fffdf4"))
	var ball := func(pos: Vector3, size: Vector3, m: Material, parent: Node3D) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 24
		sp.rings = 12
		add_mesh(sp, m, pos, parent).scale = size
	var rod := func(a: Vector3, b: Vector3, r: float, m: Material, parent: Node3D) -> void:
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r
		c.height = a.distance_to(b)
		c.radial_segments = 16
		c.rings = 0
		var n := add_mesh(c, m, (a + b) / 2.0, parent)
		n.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	var u := (sim.dam_b - sim.dam_a).normalized()
	for i in Sim.LOGS:
		var one := Node3D.new()
		add_child(one)
		log_nodes.append(one)
		var slip: float = [0.0, 0.25, -0.1][i]
		var a := v3(sim.dam_a + u * slip, 0.68 + 1.15 * i)
		var b := v3(sim.dam_b + u * 0.9, 0.68 + 1.15 * i)
		var end := (b - a).normalized()
		rod.call(a, b, 0.68 - 0.05 * i, bark, one)
		rod.call(a - end * 0.04, a, 0.56 - 0.05 * i, cut, one)
		rod.call(a - end * 0.07, a, 0.26, bark, one)
	ball.call(v3(sim.lodge, 0.0), Vector3(2.1, 2.0, 2.1), stick, self)
	for i in 14:                                                               # the sticks it is built of
		var t := TAU * i / 14.0
		var out := Vector2.from_angle(t)
		rod.call(v3(sim.lodge + out * 2.05, 0.25), v3(sim.lodge + out.rotated(0.9 if i % 2 == 0 else -0.8) * 0.9, 1.95), 0.16, [bark, belly, cut][i % 3], self)
	beaver = Node3D.new()
	add_child(beaver)
	ball.call(Vector3(0, 0.95, 0.0), Vector3(1.05, 1.1, 0.95), fur, beaver)
	ball.call(Vector3(0, 0.95, 0.35), Vector3(0.72, 0.82, 0.7), belly, beaver)
	ball.call(Vector3(0, 2.35, 0.25), Vector3(0.98, 0.85, 0.88), fur, beaver)
	ball.call(Vector3(0, 2.2, 0.95), Vector3(0.58, 0.42, 0.42), belly, beaver)
	ball.call(Vector3(0, 2.5, 1.3), Vector3(0.24, 0.17, 0.16), dark, beaver)
	var teeth := BoxMesh.new()
	teeth.size = Vector3(0.4, 0.42, 0.12)
	add_mesh(teeth, white, Vector3(0, 1.83, 1.24), beaver)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.45 * x, 2.75, 0.88), Vector3(0.17, 0.2, 0.14), dark, beaver)
		ball.call(Vector3(0.72 * x, 3.05, -0.05), Vector3(0.28, 0.28, 0.18), fur, beaver)
		ball.call(Vector3(0.85 * x, 1.2, 0.6), Vector3(0.28, 0.5, 0.35), fur, beaver)
		ball.call(Vector3(0.55 * x, 0.15, 0.85), Vector3(0.38, 0.22, 0.5), dark, beaver)
	beaver_tail = Node3D.new()
	add_child(beaver_tail)
	ball.call(Vector3(1.0, 0.35, -0.9), Vector3(0.75, 0.16, 1.3), dark, beaver_tail)
	for i in sim.stream.size() - 1:
		stream_len += sim.stream[i].distance_to(sim.stream[i + 1])
	var bank := PackedVector2Array()
	var other := PackedVector2Array()
	for i in 49:
		var p := _along_stream(i / 48.0)
		var w := (_along_stream(minf(1.0, i / 48.0 + 0.02)) - _along_stream(maxf(0.0, i / 48.0 - 0.02))).orthogonal().normalized()
		var wide := (sim.stream_w - 0.25) * smoothstep(-0.08, 0.06, i / 48.0) * sqrt(maxf(0.02, 1.0 - pow(i / 48.0, 14.0)))
		bank.append(p + w * wide)
		other.append(p - w * wide)
	other.reverse()
	bank.append_array(other)
	water = Node3D.new()
	add_child(water)
	var wet := own_mat(Color(0.09, 0.47, 0.71, 0.72))
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.12
	prism(bank, 0.01, 0.05, wet, water)
	var froth := own_mat(Color("f4fbff"))
	for i in 12:
		var f := Node3D.new()
		add_child(f)
		foam_nodes.append(f)
		prism(PackedVector2Array([Vector2(-1.3, 0), Vector2(-0.7, 0.16), Vector2(0.8, 0.13), Vector2(1.3, 0), Vector2(0.8, -0.13), Vector2(-0.7, -0.16)]), 0.0, 0.02, froth, f)


## The monkey (spec.vine): a branch above the balls, the vine, the monkey with both hands on it, and a bunch of
## bananas just out of its reach on each side.
func _monkey() -> void:
	if not sim.vine:
		return
	var at := sim.vine_at
	var bark := own_mat(Color("7a5236"))
	var leaf := own_mat(Color("2f7d4f"))
	leaf.roughness = 0.6
	var fur := own_mat(Color("7b4a2d"))
	var skin := own_mat(Color("f4cda0"))
	var black := own_mat(Color("20140d"))
	black.roughness = 0.2
	var yellow := own_mat(Color("ffd33d"))
	yellow.roughness = 0.45
	var ball := func(pos: Vector3, size: Vector3, m: Material, parent: Node3D) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 24
		sp.rings = 12
		add_mesh(sp, m, pos, parent).scale = size
	prism(PackedVector2Array([at + Vector2(-5.6, 2.3), at + Vector2(-5.4, 1.5), at + Vector2(0.2, -0.5), at + Vector2(1.6, -0.5), at + Vector2(1.5, 0.3), at + Vector2(0.3, 0.55)]), 3.2, 3.6, bark)
	for k in [[Vector2(-5.2, 1.9), 2.9, 1.5], [Vector2(-5.0, 2.0), 1.7, 1.3], [Vector2(-5.3, 1.8), 4.1, 1.2], [Vector2(-2.6, 1.1), 1.3, 1.1], [Vector2(1.3, 0.0), 0.5, 1.1], [Vector2(1.3, -0.2), -0.7, 1.1]]:
		var tip: Vector2 = Vector2.from_angle(k[1]) * k[2] * 1.7
		var wide: Vector2 = tip.orthogonal() * 0.28
		prism(PackedVector2Array([at + k[0], at + k[0] + tip * 0.45 - wide, at + k[0] + tip, at + k[0] + tip * 0.45 + wide]), 3.55, 3.7, leaf)
	vine = Node3D.new()
	vine.position = v3(at)
	add_child(vine)
	prism(PackedVector2Array([Vector2(0, -0.13), Vector2(1, -0.13), Vector2(1, 0.13), Vector2(0, 0.13)]), 3.0, 3.2, leaf, vine)
	monkey = Node3D.new()
	add_child(monkey)
	# it hangs along the table: hands towards the branch (-z), feet towards the player
	ball.call(Vector3(0, 1.2, 0.75), Vector3(0.85, 0.85, 1.0), fur, monkey)
	ball.call(Vector3(0, 1.6, 0.8), Vector3(0.55, 0.6, 0.72), skin, monkey)
	ball.call(Vector3(0, 1.9, -0.5), Vector3(1.05, 0.95, 0.95), fur, monkey)
	ball.call(Vector3(0, 2.35, -0.25), Vector3(0.78, 0.6, 0.62), skin, monkey)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(1.02 * x, 2.2, -0.5), Vector3(0.4, 0.3, 0.42), skin, monkey)
		ball.call(Vector3(0.28 * x, 2.88, -0.42), Vector3(0.12, 0.1, 0.15), black, monkey)
		prism(PackedVector2Array([Vector2(0.95 * x, -0.55), Vector2(1.35 * x, -0.3), Vector2(1.5 * x, 0.7), Vector2(0.18 * x, 2.1), Vector2(-0.05 * x, 1.75), Vector2(1.0 * x, 0.65)]), 1.5, 2.0, fur, monkey)   # an arm, out past the ear and up to the vine
		ball.call(Vector3(0.75 * x, 0.9, 1.65), Vector3(0.3, 0.3, 0.55), fur, monkey)
		ball.call(Vector3(0.85 * x, 0.9, 2.1), Vector3(0.28, 0.25, 0.26), skin, monkey)
	ball.call(Vector3(0.0, 3.0, -1.95), Vector3(0.42, 0.3, 0.3), skin, monkey)                  # both hands on the vine
	prism(PackedVector2Array([Vector2(-0.4, 0.0), Vector2(0.0, -0.16), Vector2(0.4, 0.0), Vector2(0.3, 0.06), Vector2(0.0, -0.07), Vector2(-0.3, 0.06)]), 2.86, 2.95, black, monkey)
	for side in 2:
		var out := Vector2(0, -1).rotated(deg_to_rad(Sim.VINE_MAX) * (1.0 if side == 1 else -1.0))
		for i in Sim.BUNCH:
			var b := Node3D.new()
			b.position = v3(at + out * (sim.vine_len + 0.6) + out.orthogonal() * (i - 1) * 0.75, 3.0)
			b.rotation.y = out.angle() + (i - 1) * 0.3
			add_child(b)
			banana_nodes[side].append(b)
			var skin_of := PackedVector2Array()
			for k in 9:
				skin_of.append(Vector2(-1.1 + 2.2 * k / 8.0, 0.55 - 0.75 * sin(PI * k / 8.0)))
			for k in range(7, 0, -1):
				skin_of.append(Vector2(-1.1 + 2.2 * k / 8.0, 0.62 - 0.22 * sin(PI * k / 8.0)))
			prism(skin_of, 0.0, 0.4, yellow, b)
			ball.call(Vector3(-1.08, 0.2, -0.57), Vector3(0.14, 0.18, 0.14), bark, b)


## The web (spec.web): its threads are painted, the spider hangs over it. Eight legs, two big eyes, one sock.
func _spider() -> void:
	if not sim.web:
		return
	spider = Node3D.new()
	add_child(spider)
	spider_p = sim.web_c + Vector2(0, 0.6)
	spider.position = v3(spider_p, 2.9)
	var fur := own_mat(Color("3b2a3f"))
	fur.roughness = 0.6
	var leg := own_mat(Color("2b1e2f"))
	var white := own_mat(Color("fffaf0"))
	white.roughness = 0.3
	var black := own_mat(Color("17101a"))
	black.roughness = 0.2
	var sock := own_mat(RED)
	var ball := func(pos: Vector3, size: Vector3, m: Material) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 24
		sp.rings = 12
		add_mesh(sp, m, pos, spider).scale = size
	for x in [-1.0, 1.0]:
		for k in 4:
			var a := deg_to_rad(38.0 - 30.0 * k)
			var hip := Vector2(0.7 * x, 0.15 - 0.12 * k)
			var knee := hip + Vector2(x * cos(a), sin(a)) * 1.25
			var foot := knee + Vector2(x * cos(a * 1.7), sin(a * 1.7) - 0.45) * 0.95
			for seg in [[hip, knee, 0.55, leg], [knee, foot, 0.35, sock if k == 3 else leg]]:
				var side: Vector2 = (seg[1] - seg[0]).normalized().orthogonal() * 0.15
				prism(PackedVector2Array([seg[0] - side, seg[1] - side, seg[1] + side, seg[0] + side]), seg[2], seg[2] + 0.28, seg[3], spider)
			ball.call(v3(knee, 0.6), Vector3.ONE * 0.19, leg)
	ball.call(Vector3(0, 0.75, -0.75), Vector3(1.15, 0.95, 1.15), fur)        # +z is towards the player
	ball.call(Vector3(0, 0.85, 0.45), Vector3(0.85, 0.75, 0.75), fur)
	for x in [-1.0, 1.0]:
		ball.call(Vector3(0.36 * x, 1.3, 0.85), Vector3(0.34, 0.34, 0.28), white)
		ball.call(Vector3(0.33 * x, 1.38, 1.06), Vector3(0.16, 0.18, 0.12), black)


## The belt (spec.belt): an oval counter, plates of three colours on its edge, and a lucky cat in the middle.
func _belt() -> void:
	if not sim.belt:
		return
	var ring := func(inner: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 72:
			out.append(sim.belt_point(sim.belt_len * i / 72.0, inner))
		return out
	var wood := own_mat(Color("e9c48d"))
	wood.roughness = 0.5
	var steel := own_mat(Color("3a3236"))
	steel.roughness = 0.45
	var board := own_mat(Color("f3d9ae"))
	board.roughness = 0.6
	prism(ring.call(0.12), 0.0, 1.0, steel)
	prism(ring.call(0.0), 1.0, 2.2, wood)
	prism(ring.call(0.18), 2.2, 2.3, steel)          # the belt
	prism(ring.call(2.25), 2.3, 2.5, board)
	var ball := func(pos: Vector3, size: Vector3, m: Material, parent: Node3D) -> void:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 24
		sp.rings = 12
		add_mesh(sp, m, pos, parent).scale = size
	var rice := own_mat(Color("fffdf6"))
	var salmon := own_mat(Color("ff8a5c"))
	salmon.roughness = 0.4
	var nori := own_mat(Color("27302b"))
	var egg := own_mat(Color("ffd257"))
	var green := own_mat(Color("7fb552"))
	for i in sim.plates.size():
		var n := Node3D.new()
		add_child(n)
		plate_nodes.append(n)
		plate_up.append(1.0)
		var china := own_mat([Color("fffaf0"), Color("5aa7b8"), Color("86b85a")][i % 3])
		china.roughness = 0.25
		cyl(1.12, 0.75, 0.22, Vector3.ZERO, china, 32, n)
		match i % 3:
			0:       # salmon on rice
				ball.call(Vector3(0, 0.45, 0), Vector3(0.72, 0.34, 0.42), rice, n)
				ball.call(Vector3(0, 0.68, 0), Vector3(0.82, 0.24, 0.46), salmon, n)
			1:       # two rolls
				for x in [-0.42, 0.42]:
					cyl(0.38, 0.38, 0.55, Vector3(x, 0.22, 0), nori, 20, n)
					cyl(0.31, 0.31, 0.03, Vector3(x, 0.77, 0), rice, 20, n)
					cyl(0.14, 0.14, 0.03, Vector3(x, 0.8, 0), salmon if x < 0 else green, 12, n)
			2:       # egg with its band
				ball.call(Vector3(0, 0.45, 0), Vector3(0.72, 0.34, 0.42), rice, n)
				ball.call(Vector3(0, 0.7, 0), Vector3(0.78, 0.22, 0.44), egg, n)
				ball.call(Vector3(0, 0.58, 0), Vector3(0.18, 0.44, 0.52), nori, n)
	var cat := Node3D.new()
	cat.position = v3((sim.belt_a + sim.belt_b) * 0.5, 2.5)
	add_child(cat)
	var pink := own_mat(Color("f29a92"))
	var gold := own_mat(Color("f2b632"))
	gold.roughness = 0.3
	var red := own_mat(Color("d8453a"))
	ball.call(Vector3(0, 0.9, 0.1), Vector3(1.0, 1.1, 0.9), rice, cat)
	ball.call(Vector3(0, 2.35, 0.1), Vector3(1.02, 0.85, 0.85), rice, cat)
	cyl(0.72, 0.78, 0.22, Vector3(0, 1.6, 0.1), red, 24, cat)
	ball.call(Vector3(0, 1.45, 0.95), Vector3(0.24, 0.24, 0.2), gold, cat)
	for x in [-1.0, 1.0]:
		cyl(0.02, 0.36, 0.6, Vector3(0.58 * x, 2.85, 0.0), rice, 4, cat)
		ball.call(Vector3(0.38 * x, 2.55, 0.86), Vector3(0.12, 0.15, 0.1), nori, cat)
		ball.call(Vector3(0.62 * x, 2.25, 0.74), Vector3(0.16, 0.1, 0.1), pink, cat)
	ball.call(Vector3(0, 2.3, 0.95), Vector3(0.1, 0.07, 0.08), pink, cat)
	cat_paw = Node3D.new()
	cat_paw.position = v3((sim.belt_a + sim.belt_b) * 0.5, 2.5) + Vector3(1.0, 1.3, 0.2)
	add_child(cat_paw)
	ball.call(Vector3(0.1, 0.65, 0.1), Vector3(0.3, 0.85, 0.3), rice, cat_paw)
	ball.call(Vector3(0.1, 1.45, 0.2), Vector3(0.38, 0.34, 0.36), rice, cat_paw)


## The zip's slider (spec.zip): flat brass on the floor, balls roll over it. Its teeth are painted.
func _zipper() -> void:
	if sim.zip_time <= 0.0:
		return
	zipper = Node3D.new()
	add_child(zipper)
	var brass := own_mat(Color("e0b04a"))
	brass.roughness = 0.25
	brass.metallic = 0.6
	var dark := own_mat(Color("a87a26"))
	dark.roughness = 0.35
	dark.metallic = 0.5
	prism(PackedVector2Array([Vector2(-1.15, 1.2), Vector2(1.15, 1.2), Vector2(0.8, -1.1), Vector2(-0.8, -1.1)]), 0.02, 0.16, brass, zipper)
	prism(PackedVector2Array([Vector2(-0.28, 0.6), Vector2(0.28, 0.6), Vector2(0.28, -1.5), Vector2(-0.28, -1.5)]), 0.16, 0.24, dark, zipper)
	# the tab hangs down from it, with a hole at its end
	var tab := PackedVector2Array([Vector2(-0.55, -1.2), Vector2(0.55, -1.2)])
	for i in 9:
		tab.append(Vector2(0, -4.0) + Vector2.from_angle(-PI * i / 8.0) * 0.85)
	prism(tab, 0.17, 0.27, brass, zipper)
	cyl(0.36, 0.36, 0.02, Vector3(0, 0.27, 4.0), dark, 20, zipper)


## The captive ball's lane (spec.captive): a red ball at its foot, marks up the floor that light to
## the height of the last hit, and a brass bell over its end that swings when it is rung.
## From the big table, only the ramps' rails go on over its arch (Guillaume, 2027-01-01, on the second table sliced off by
## the score: "I don't like the way it's cut but it has to be cut", ramps and rails cut could work). A sheet of the
## background's colour, above the walls and under the rails, hides the second table up to the arch's outer edge; game.gd
## opens it as the camera goes up.
var veil: ShaderMaterial
const VEIL_H := 3.3


func _up_veil() -> void:
	if not sim.table.has_up:
		return
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
uniform vec3 tone : source_color;
uniform vec3 rim : source_color;
uniform vec3 arch;   // middle x, z and outer radius
uniform float wall;  // from here to the outer radius the cabinet's edge runs on round, over the second table's foot
uniform float shown = 1.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// where this line of sight meets the walls' tops and the cabinet's top, so that both edges lie true from any camera
	vec3 d = normalize(w - CAMERA_POSITION_WORLD);
	float r_wall = distance((w + d * ((2.0 - w.y) / d.y)).xz, arch.xy);
	float r_edge = distance((w - d * (w.y / d.y)).xz, arch.xy);
	float soft = fwidth(r_edge);
	ALBEDO = mix(rim, tone, smoothstep(arch.z - soft, arch.z + soft, r_edge));
	ALPHA = shown * smoothstep(wall - soft, wall + soft, r_wall);
}
"""
	veil = ShaderMaterial.new()
	veil.shader = sh
	veil.set_shader_parameter("tone", CREAM)
	veil.set_shader_parameter("arch", Vector3(Table.ARC_C.x, -Table.ARC_C.y, Table.ARC_R + 2.2))
	veil.set_shader_parameter("rim", (mat(GREEN).albedo_color * 1.4).clamp())     # as bright as the sunlit edge it goes on from
	veil.set_shader_parameter("wall", Table.ARC_R + 0.35)
	var pl := PlaneMesh.new()
	pl.size = Vector2(Table.W + 60.0, Table.TOP - Table.ARC_C.y + 20.0)
	var n := MeshInstance3D.new()
	n.mesh = pl
	n.material_override = veil
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = Vector3(Table.ARC_C.x, VEIL_H, -Table.ARC_C.y - pl.size.y * 0.5)
	add_child(n)


## How much of the second table the big one's view hides: 1 all of it, 0 nothing.
func veil_up(k: float) -> void:
	if veil != null:
		veil.set_shader_parameter("shown", k)


## A palm tree on its islet (spec.palm): a hit bends it over and shakes a coconut off.
var palm: Node3D
var palm_nuts: Array = []          # [node, its place in the crown, seconds since it fell (-1: still up)]
const PALM_H := 8.5


func _palm_tree() -> void:
	if not sim.table.spec.has("palm"):
		return
	var c := Board.v2(sim.table.spec.palm.c)
	var r: float = sim.table.spec.palm.r
	# the islet: a low round of sand with the walls' edge
	cyl(r - 0.05, r - 0.05, 2.35, v3(c), mat(GREEN, 0.7), 48)
	var rim := TorusMesh.new()
	rim.inner_radius = r - 0.5
	rim.outer_radius = r
	rim.rings = 48
	rim.ring_segments = 12
	add_mesh(rim, mat(GREEN, 0.7), v3(c, 2.35))
	var mound := SphereMesh.new()
	mound.radius = r - 0.3
	mound.height = 2.0 * mound.radius
	mound.is_hemisphere = true
	mound.radial_segments = 40
	mound.rings = 8
	var sand := own_mat(Color("f0dcae"))
	sand.roughness = 0.9
	add_mesh(mound, sand, v3(c, 2.35)).scale = Vector3(1, 0.24, 1)
	palm = Node3D.new()
	palm.position = v3(c, 2.7)
	add_child(palm)
	# the trunk: leaning a little, ringed
	var bark := own_mat(Color("b98a62"))
	bark.roughness = 0.8
	var lean := func(h: float) -> Vector3: return Vector3(0.9 * pow(h / PALM_H, 2.0), h, -0.5 * h / PALM_H)
	for k in 9:
		var a: Vector3 = lean.call(PALM_H * k / 9.0)
		var b: Vector3 = lean.call(PALM_H * (k + 1) / 9.0)
		var s := CylinderMesh.new()
		s.bottom_radius = lerpf(0.5, 0.3, k / 9.0)
		s.top_radius = s.bottom_radius + 0.08
		s.height = a.distance_to(b)
		s.radial_segments = 12
		s.rings = 0
		var n := add_mesh(s, bark, (a + b) * 0.5, palm)
		n.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	# the crown: arched leaves, two greens, and the coconuts on top of its heart where the player sees them
	var top: Vector3 = lean.call(PALM_H)
	var greens := [own_mat(Color("3f9a72")), own_mat(Color("57b184"))]
	for m in greens:
		m.roughness = 0.6
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 8:
		var leaf := add_mesh(_leaf(4.3 if k % 2 == 0 else 3.7), greens[k % 2], top, palm)
		leaf.rotation = Vector3(0, TAU * k / 8.0 + 0.2, 0)
	var husk := own_mat(Color("6d4a34"))
	husk.roughness = 0.55
	var ball := SphereMesh.new()
	ball.radius = 0.72
	ball.height = 1.44
	ball.radial_segments = 20
	ball.rings = 10
	var count: int = sim.table.spec.palm.nuts
	for k in count:
		var at := top + Vector3(cos(TAU * k / count + 0.5) * 0.85, 0.45, sin(TAU * k / count + 0.5) * 0.85)
		palm_nuts.append([add_mesh(ball, husk, at, palm), at, -1.0])


## One palm leaf along +x: it rises, bends over and comes to a point, folded along its middle.
func _leaf(l: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for i in n + 1:
		var u := i / float(n)
		var w := 0.85 * sin(PI * pow(u, 0.62)) + 0.04
		var y := 0.9 * sin(u * 2.6) * (1.0 - u * 0.2) - 1.5 * u * u
		for side in [-1.0, 0.0, 1.0]:
			st.add_vertex(Vector3(l * u, y - 0.28 * absf(side) * w, side * w))
	for i in n:
		for k in 2:
			var q := i * 3 + k
			for v in [q, q + 3, q + 1, q + 1, q + 3, q + 4]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()


func _palm_step(delta: float) -> void:
	var f := sim.palm_flash / 0.6
	palm.rotation = Vector3(0.10 * f * sin(f * 15.0) + 0.012 * sin(_time * 0.9), 0.0, 0.13 * f * cos(f * 15.0) * signf(f) + 0.012 * sin(_time * 1.1))
	for k in palm_nuts.size():
		var e: Array = palm_nuts[k]
		var n: Node3D = e[0]
		var up := k < sim.nuts
		if up:
			if e[2] >= 0.0:
				e[2] = -1.0
				n.scale = Vector3.ONE * 0.05       # a new one grows
			n.position = e[1]
			n.scale = n.scale.move_toward(Vector3.ONE, delta * 3.0)
			continue
		# off the crown in a small arc, onto the sand, where it is gone
		e[2] = maxf(e[2], 0.0) + delta
		var t := clampf(e[2] / 0.75, 0.0, 1.0)
		var out := Vector3(e[1].x, 0, e[1].z).normalized() * 2.6 * t
		n.position = Vector3(e[1].x, 0, e[1].z) + out + Vector3(0, maxf(0.2, e[1].y + 2.5 * t - 11.5 * t * t), 0)
		n.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.75, 1.0, t))


func _captive_lane() -> void:
	if not sim.cap:
		return
	var side := sim.cap_dir.orthogonal()
	for k in Sim.CAP_MARKS:
		var c := sim.cap_a + sim.cap_dir * sim.cap_len * (k + 1.0) / (Sim.CAP_MARKS + 1)
		var half := side * (0.55 + 0.14 * k)
		var up := sim.cap_dir * 0.3
		var m := own_mat(GREEN)
		m.emission_enabled = true
		m.emission = AMBER
		m.emission_energy_multiplier = 0.0
		cap_marks.append([m, GREEN, WHITE])
		prism(PackedVector2Array([c - half - up, c + half - up, c + half + up, c - half + up]), 0.02, 0.05, m)
	var bm := own_mat(Color(look.get("captive", RED.to_html(false))))
	bm.roughness = 0.2
	cap_ball = add_mesh(_ball_mesh, bm, v3(sim.cap_a, 0.0) + Vector3(0, Table.BALL_R, 0))
	bell = Node3D.new()
	bell.position = v3(sim.cap_a + sim.cap_dir * (sim.cap_len + 0.9), 3.3)
	add_child(bell)
	var brass := own_mat(Color("d9a441"))
	brass.metallic = 0.6
	brass.roughness = 0.25
	var prof := [[0.0, 2.0], [0.25, 1.9], [0.8, 1.55], [1.3, 0.95], [1.55, 0.3], [1.6, 0.05]]
	for k in prof.size() - 1:
		cyl(prof[k + 1][1], prof[k][1], prof[k + 1][0] - prof[k][0], Vector3(0, prof[k][0], 0), brass, 32, bell)
	cyl(0.3, 0.3, 0.35, Vector3(0, 1.55, 0), bm, 20, bell)


## Pop bumpers as on a real table: a plastic skirt on the wood, a lit body, the steel ring
## that snaps down when the ball touches it, and a domed cap with the café's cup on top.
func _bumpers() -> void:
	var R := Table.BUMPER_R
	var caps := [RED, GREEN, RED]
	var rings := [WHITE, Color("f3e7d0"), COFFEE]
	if not look.is_empty():
		caps = [Color(look.caps[0]), Color(look.caps[1]), Color(look.caps[0])]
		rings = look.rings.map(func(x): return Color(x))
	var spots: Array = Table.BUMPERS
	var radii := []
	if gen:
		spots = []
		for c in sim.table.circles:
			if c.kind == "bumper":
				spots.append(c.c)
				radii.append(c.r)
	for i in spots.size():
		var p: Vector2 = spots[i]
		var root := Node3D.new()
		root.position = v3(p)
		add_child(root)
		if i < radii.size() and radii[i] != R:
			# a big pop: the same bumper drawn larger all round
			root.scale = Vector3.ONE * (radii[i] / R)
		# skirt: a soft scalloped plastic flower on the wood
		var skirt := PackedVector2Array()
		for k in 64:
			var a := TAU * k / 64.0
			skirt.append(Vector2(cos(a), sin(a)) * (R + 0.95 + 0.25 * cos(a * 8.0)))
		prism(skirt, 0.0, 0.18, mat(WHITE, 0.5), root)
		cyl(R + 0.35, R + 0.45, 0.12, Vector3(0, 0.18, 0), mat(caps[i % caps.size()].darkened(0.1), 0.6), 40, root)
		# lit body
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color("fff6e4")
		bm.roughness = 0.35
		bm.emission_enabled = true
		bm.emission = AMBER
		bm.emission_energy_multiplier = 0.0
		bumper_mats.append(bm)
		cyl(R * 0.8, R * 0.86, 1.55, Vector3(0, 0.3, 0), bm, 40, root)
		# steel ring: the part the ball really hits, pulled down on a hit
		var ring := Node3D.new()
		root.add_child(ring)
		bumper_skirts.append(ring)
		var torus := TorusMesh.new()
		torus.inner_radius = R - 0.32
		torus.outer_radius = R
		torus.rings = 48
		torus.ring_segments = 12
		var tm := add_mesh(torus, mat(ZINC, 0.18, 0.9), Vector3(0, 1.25, 0), ring)
		tm.scale = Vector3(1, 0.9, 1)
		for k in 3:
			var a := TAU * k / 3.0 + 0.5
			cyl(0.12, 0.12, 1.0, Vector3(cos(a) * (R * 0.82), 0.3, sin(a) * (R * 0.82)), mat(ZINC, 0.3, 0.8), 6, ring)
		# cap: rounded edge, dome, and the cup from above
		var cm := own_mat(caps[i % caps.size()])
		cm.roughness = 0.35
		cm.metallic_specular = 0.6
		cyl(R * 0.98, R * 0.94, 0.55, Vector3(0, 1.85, 0), cm, 40, root)
		var rim := TorusMesh.new()
		rim.inner_radius = R * 0.9
		rim.outer_radius = R * 1.04
		rim.rings = 48
		rim.ring_segments = 10
		add_mesh(rim, cm, Vector3(0, 2.4, 0), root).scale = Vector3(1, 0.7, 1)
		var dome := SphereMesh.new()
		dome.radius = R * 0.92
		dome.height = R * 1.84
		dome.is_hemisphere = true
		dome.radial_segments = 40
		dome.rings = 10
		var dm := own_mat(caps[i % caps.size()].lightened(0.12))
		dm.roughness = 0.25
		dm.metallic_specular = 0.7
		var dn := add_mesh(dome, dm, Vector3(0, 2.4, 0), root)
		dn.scale = Vector3(1, 0.22, 1)
		var top := 2.4 + dome.get_aabb().end.y * 0.22
		# the cup from above, printed on the cap: white saucer, cup rim, coffee
		cyl(R * 0.6, R * 0.6, 0.05, Vector3(0, top - 0.04, 0), mat(rings[0], 0.4), 32, root)
		cyl(R * 0.42, R * 0.42, 0.08, Vector3(0, top - 0.03, 0), mat(rings[1], 0.4), 32, root)
		cyl(R * 0.32, R * 0.32, 0.1, Vector3(0, top - 0.03, 0), mat(rings[2], 0.4), 32, root)


func _flipper_poly(len: float, r1: float, r2: float) -> PackedVector2Array:
	# along +x from the pivot at the origin
	var pts := PackedVector2Array()
	var ang := asin((r1 - r2) / len)
	for i in 13:
		var a := PI / 2 + ang + (PI - 2 * ang) * i / 12.0
		pts.append(Vector2(cos(a), sin(a)) * r1)
	for i in 13:
		var a := -PI / 2 + ang + (PI - 2 * ang) * i / 12.0
		pts.append(Vector2(len, 0) + Vector2(cos(a), sin(a)) * r2)
	return pts


func _flippers() -> void:
	for f in sim.flippers:
		var n := Node3D.new()
		n.position = v3(f.pivot, sim.table.deck_z if f.layer == Table.DECK else 0.0)
		add_child(n)
		flipper_nodes.append(n)
		var body := _flipper_poly(f.len, Table.FLIP_R1 - 0.12, Table.FLIP_R2 - 0.12)
		var rub := _flipper_poly(f.len, Table.FLIP_R1, Table.FLIP_R2)
		prism(rub, 0.15, 1.45, mat(RED, 0.9), n)
		prism(body, 0.0, 1.9, mat(WHITE, 0.6), n)
		cyl(0.5, 0.5, 0.3, Vector3(0, 1.9, 0), mat(ZINC, 0.3, 0.7), 12, n)


func _targets() -> void:
	for s in sim.table.segs:
		if s.kind == "drop":
			var n := Node3D.new()
			n.position = v3((s.a + s.b) * 0.5)
			add_child(n)
			drop_nodes.append(n)
			if gen:
				n.rotation.y = (s.b - s.a).angle() - PI / 2.0
			var l := (s.b - s.a).length()
			if gen:
				# in the board's own target colours, a hair apart so a row reads as separate targets
				var tc := _target_colours()
				if sim.table.spec.get("lock", {}).get("bars", false):
					var k := bar_of(sim.table, s.id)
					tc = [Color(BARS[k])] if k >= 0 else [tc[0]]
				box(Vector3(0.6, 2.4, l - 0.35), Vector3(0, 1.2, 0), mat(tc[s.id % tc.size()], 0.7), 0.0, n)
			else:
				box(Vector3(0.7, 2.8, l), Vector3(0, 1.4, 0), mat(CROISSANT, 0.7), 0.0, n)
				box(Vector3(0.1, 1.2, l * 0.6), Vector3(-0.38, 1.6, 0), mat(WHITE, 0.7), 0.0, n)
		elif s.kind == "standup":
			var n := Node3D.new()
			n.position = v3((s.a + s.b) * 0.5)
			add_child(n)
			standup_nodes.append(n)
			var cols := _target_colours()
			if gen:
				n.rotation.y = (s.b - s.a).angle()   # flat on its wall: a leaning target was drawn mirrored
			box(Vector3((s.b - s.a).length() - 0.3, 2.2, 0.5), Vector3(0, 1.1, 0.0), mat(cols[s.id % cols.size()], 0.7), 0.0, n)
	if gen:
		_gen_targets()
		return
	# the menu board behind them: a chalk slate on a wooden frame
	prism(soft(PackedVector2Array(Table.BOARD), 0.5), 0.0, 2.8, mat(WOOD, 0.8))
	var slate := PackedVector2Array()
	var bc := Vector2(22.0, 81.4)
	for p in Table.BOARD:
		slate.append(bc + (p - bc) * 0.82)
	prism(soft(slate, 0.4), 2.8, 2.9, mat(Color("2f3a35"), 0.9))
	label("LA CARTE", Vector2(22.0, 81.3), 0.95, PAPER, 0.0, 2.95, 700)
	# drop target bank housing
	box(Vector3(1.0, 1.6, 11.6), v3(Vector2(Table.DROP_X + 1.0, 67.2), 0.8), mat(ZINC, 0.4, 0.6))
	# spinner across the orbit
	spinner = Node3D.new()
	spinner.position = v3(Vector2(Table.ORBIT_X * 0.5, Table.SPINNER_Y), 2.6)
	add_child(spinner)
	box(Vector3(Table.ORBIT_X - 0.4, 2.2, 0.12), Vector3(0, -1.1, 0), mat(ZINC, 0.25, 0.8), 0.0, spinner)
	box(Vector3(Table.ORBIT_X - 1.6, 1.0, 0.14), Vector3(0, -1.2, 0), mat(AMBER, 0.6), 0.0, spinner)
	wall(Vector2(0.2, Table.SPINNER_Y), Vector2(Table.ORBIT_X - 0.2, Table.SPINNER_Y), 0.3, 0.3, mat(ZINC, 0.3, 0.8), 2.6, false)
	# the till's saucer: a dark hole with a zinc rim
	cyl(Table.SCOOP_R + 0.9, Table.SCOOP_R + 0.9, 0.08, v3(Table.SCOOP, 0.0), mat(ZINC, 0.3, 0.7), 24)
	cyl(Table.SCOOP_R + 0.35, Table.SCOOP_R + 0.35, 0.1, v3(Table.SCOOP, 0.02), mat(Color("2a2522")), 24)


## The mezzanine: a wooden block standing on the playfield with a pale floor on top, green
## rails round its walls, its bottles and its painted names (Board: spec.deck).
func _deck() -> void:
	if sim.table.deck.is_empty():
		return
	var z := sim.table.deck_z
	var outline := soft(sim.table.deck_poly, 0.4)
	prism(outline, 0.0, z - 0.3, mat(WOOD, 0.8))
	prism(outline, z - 0.3, z, mat(SAND, 0.85))
	var d: Dictionary = sim.table.deck
	var rail := mat(GREEN, 0.7)
	for sg in sim.table.segs:
		if sg.layer != Table.DECK:
			continue
		match sg.kind:
			"wall":
				wall(sg.a, sg.b, 0.7, 2.0, rail, z)
			"bottle":
				var mid := (sg.a + sg.b) * 0.5
				var e := sg.b - sg.a
				box(Vector3(e.length() - 0.2, 1.8, 0.45), v3(mid, z + 0.9), mat(WHITE, 0.6), atan2(e.y, e.x))
				var bn := Node3D.new()
				bn.position = v3(mid, z)
				add_child(bn)
				bottle_nodes.append(bn)
				var glass := mat(Color("2e6b4a"), 0.25, 0.1)
				var n := (sg.b - sg.a).orthogonal().normalized()
				var back := -n * 0.9
				cyl(0.75, 0.75, 2.6, Vector3(back.x, 0, -back.y), glass, 14, bn)
				cyl(0.3, 0.7, 1.0, Vector3(back.x, 2.6, -back.y), glass, 14, bn)
				cyl(0.32, 0.32, 0.6, Vector3(back.x, 3.6, -back.y), mat(AMBER, 0.5), 10, bn)
	for lb in d.get("labels", []):
		label(lb.text, Board.v2(lb.p), lb.get("size", 0.9), GREEN, deg_to_rad(lb.get("deg", 0.0)), z + 0.06, 800)


## A generated board's target backs (wood, pointed behind the faces) and its saucer.
func _gen_targets() -> void:
	for t in sim.table.spec.get("banks", []) + sim.table.spec.get("standups", []):
		if t.get("line", false) or t.get("row", false) or t.get("flush", false) or t.get("gate", false):
			continue             # one behind another in a lane, or a block's own face right behind them
		var c := Board.v2(t.c)
		var n := Board.v2(t.n).normalized()
		var along := n.orthogonal()
		var half: float = t.w * t.get("count", 1) * 0.5
		var apex := c - n * (1.2 if t.has("count") else maxf(2.5, half * 0.8))
		prism(soft(PackedVector2Array([c - along * half - n * 0.4, apex, c + along * half - n * 0.4]), 0.4), 0.0, 2.4, mat(WOOD, 0.8))
	if sim.table.has_scoop:
		cyl(Table.SCOOP_R + 0.9, Table.SCOOP_R + 0.9, 0.08, v3(sim.table.scoop, 0.0), mat(ZINC, 0.3, 0.7), 24)
		cyl(Table.SCOOP_R + 0.35, Table.SCOOP_R + 0.35, 0.1, v3(sim.table.scoop, 0.02), mat(Color("2a2522")), 24)
	_lock_tube()
	# a described board's spinner: a zinc blade hanging from a wire across its lane
	for sd in sim.table.spec.get("sensors", []):
		if sd.kind != "spinner" or spinner != null:
			continue
		var a := Board.v2(sd.a)
		var b := Board.v2(sd.b)
		var w := (b - a).length()
		spinner = Node3D.new()
		spinner.position = v3((a + b) * 0.5, 2.9)
		spinner.rotation.y = (b - a).angle()
		add_child(spinner)
		box(Vector3(w - 0.6, 2.0, 0.12), Vector3(0, -1.0, 0), mat(ZINC, 0.25, 0.8), 0.0, spinner)
		box(Vector3(w - 1.6, 0.9, 0.14), Vector3(0, -1.1, 0), mat(AMBER, 0.6), 0.0, spinner)
		wall(a, b, 0.15, 0.15, mat(ZINC, 0.3, 0.8), 2.9, false)


func _ramp() -> void:
	for r in sim.table.ramps:
		var n := r.pts.size()
		var last := n - 1
		if r.draw_to > 0.0:
			last = _ramp_index(r, r.draw_to)
		if r.wire:
			_wire_ramp(r, 0, last)
		elif r.plastic_to > 0.0:
			var k := _ramp_index(r, r.plastic_to)
			_plastic_ramp(r, 0, mini(k, last))
			if k < last:
				# the rods start under the plastic's end, so that the two meet (no gap between them)
				_wire_ramp(r, _ramp_index(r, r.plastic_to - 1.6), last)
		else:
			_plastic_ramp(r, 0, last)


## The first centre point at or past distance d along a ramp.
func _ramp_index(r: Table.Ramp, d: float) -> int:
	for i in r.cum.size():
		if r.cum[i] >= d:
			return i
	return r.cum.size() - 1


## Where a ramp's edge runs: centre point i pushed sideways by the half-width (+ extra).
func _ramp_edge(r: Table.Ramp, i: int, side: float, extra: float, up: float) -> Vector3:
	var pts := r.pts
	var p := pts[i]
	var d: Vector3 = pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
	var n := Vector2(d.x, d.y).normalized().orthogonal()
	var o := n * side * (r.half_at(r.cum[i]) + extra)
	return Vector3(p.x + o.x, p.z + up, -(p.y + o.y))


## A round tube along a 3D polyline (wire rails, ramp lips).
func tube(line: Array, radius: float, m: Material, sides: int = 8) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in line.size():
		var p: Vector3 = line[i]
		var d: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		if side.length() < 0.1:
			side = Vector3.RIGHT
		var up := side.cross(d).normalized()
		var ring := []
		for k in sides:
			var a := TAU * k / sides
			var nrm := side * cos(a) + up * sin(a)
			ring.append([p + nrm * radius, nrm])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var quad = [rings[i][k], rings[i + 1][k2], rings[i + 1][k], rings[i][k], rings[i][k2], rings[i + 1][k2]]
			for v in quad:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	add_mesh(_built(st), m, Vector3.ZERO)


func _plastic_ramp(r: Table.Ramp, i0: int, i1: int) -> void:
	var pts := r.pts
	var floor_st := SurfaceTool.new()
	floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_h := 1.7
	var lips := [[], []]
	for i in range(i0, i1 + 1):
		var l := _ramp_edge(r, i, -1.0, 0.4, -0.25)
		var rr := _ramp_edge(r, i, 1.0, 0.4, -0.25)
		lips[0].append(l + Vector3(0, wall_h, 0))
		lips[1].append(rr + Vector3(0, wall_h, 0))
		if i > i0:
			var pl := _ramp_edge(r, i - 1, -1.0, 0.4, -0.25)
			var pr := _ramp_edge(r, i - 1, 1.0, 0.4, -0.25)
			floor_st.set_normal(Vector3.UP)
			for v in [pl, pr, rr, pl, rr, l]:
				floor_st.add_vertex(v)
			for pair in [[pl, l], [pr, rr]]:
				var a: Vector3 = pair[0]
				var b: Vector3 = pair[1]
				var up := Vector3(0, wall_h, 0)
				for v in [a, b, b + up, a, b + up, a + up]:
					wall_st.add_vertex(v)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.8, 0.72, 0.5)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.roughness = 0.3
	fm.metallic_specular = 0.6
	var wm := fm.duplicate()
	wm.albedo_color = Color(0.8, 0.92, 0.88, 0.42)
	for pair in [[floor_st, part("ramp", fm)], [wall_st, part("ramp_side", wm)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0].commit()
		mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# rounded zinc lips on the walls; no posts (Guillaume, 2026-12-12: "no support for ramps")
	for lip in lips:
		tube(lip, 0.22, mat(LIP, 0.35, 0.45))


const RING_R := 1.9          # a wire's end ring (Table.Ramp.ring): wide enough for the ball to drop through


## A wireform: two rods under the ball and nothing else (Guillaume, 2026-12-12: "simplify the
## design: no support for ramps, only two rods for rails").
func _wire_ramp(r: Table.Ramp, i0: int, i1: int) -> void:
	var m := mat(WIRE, 0.28, 0.55)
	var rails := [[], []]
	var ring := r.ring and i1 == r.pts.size() - 1
	if ring:
		# the rods stop on the ring's rim (Guillaume: "a round stop so that the ball can fall
		# through the round and lose its momentum")
		var e := r.pts[i1]
		while i1 > i0 + 1 and Vector2(r.pts[i1].x - e.x, r.pts[i1].y - e.y).length() < RING_R:
			i1 -= 1
		var t := TorusMesh.new()
		t.inner_radius = RING_R - 0.2
		t.outer_radius = RING_R + 0.2
		t.rings = 24
		t.ring_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = m
		mi.position = Vector3(e.x, e.z - Table.BALL_R * 0.55, -e.y)
		add_child(mi)
	# the rods stay parallel to the end: Table.Ramp.half_at narrows the last few cm, which drew
	# the rods closing in before the ring (Guillaume, 2026-12-15: "the two rails staying parallel
	# up until they touch the ring")
	var l := r.length()
	# a wire that follows a plastic climb is the same width all along, whatever half_at does under it:
	# the rods used to close in from 2.6 cm apart to 1 (Guillaume, 2026-12-31, ÉVENTAIL: "the rails
	# and ramps don't have their border parallel")
	var gap := (r.top_half if r.top_half > 0.0 else r.half) * 0.45
	for i in range(i0, i1 + 1):
		var keep := 0.0 if r.two_way else 0.4 * smoothstep(l - 7.0, l - 2.0, r.cum[i])
		var ex := gap - r.half_at(r.cum[i]) if i0 > 0 else keep - r.half * 0.55
		var low := Table.BALL_R * 0.55
		if i0 > 0:      # up against the plastic's floor where they meet it
			low = lerpf(0.5, low, smoothstep(r.cum[i0], r.cum[i0] + 4.0, r.cum[i]))
		rails[0].append(_ramp_edge(r, i, -1.0, ex, -low))
		rails[1].append(_ramp_edge(r, i, 1.0, ex, -low))
	if ring:
		# and end exactly on the ring's rim
		var e := r.pts[r.pts.size() - 1]
		var c := r.pts[i1]
		var u := Vector2(e.x - c.x, e.y - c.y).normalized()
		var o := gap if i0 > 0 else r.half * 0.45
		var back := sqrt(maxf(RING_R * RING_R - o * o, 0.0))
		for k in 2:
			var side := -1.0 if k == 0 else 1.0
			var q := Vector2(e.x, e.y) - u * back + u.orthogonal() * side * o
			rails[k].append(Vector3(q.x, e.z - Table.BALL_R * 0.55, -q.y))
	for rail in rails:
		tube(rail, 0.2, m, 8)


func _toys() -> void:
	if gen:
		_flyer_meshes()
		_kiosk()
		_crates()
		_stage_parts()
		return
	# The till: a brass cash register on a green counter.
	var till := PackedVector2Array(Table.TILL)
	till.append(Vector2(47.7, 100.6))
	prism(soft(till, 0.5), 0.0, 2.2, mat(GREEN))
	var body := PackedVector2Array([Vector2(42.6, 88.8), Vector2(47.2, 88.8), Vector2(47.2, 94.8), Vector2(42.6, 92.6)])
	prism(soft(body, 0.5), 2.2, 5.4, mat(CROISSANT, 0.5, 0.3))
	box(Vector3(4.2, 0.3, 1.8), v3(Vector2(44.9, 89.9), 5.5), mat(WHITE, 0.6))
	for k in 6:
		var kp := Vector2(43.4 + (k % 3) * 1.3, 89.6 + (k / 3) * 0.9)
		cyl(0.35, 0.35, 0.4, v3(kp, 5.5), mat(NAVY), 10)
	box(Vector3(3.6, 1.6, 0.25), v3(Vector2(44.9, 94.0), 6.6), mat(WHITE, 0.5))
	label("0,90", Vector2(44.9, 94.0) + Vector2(0, -0.14), 1.0, GREEN_DARK, 0.0, 7.0).rotation = Vector3(0, 0, 0)
	# The espresso machine: a zinc body, red dome, two groups and cups. It sinks into the table
	# when the secret door opens (Sim.door_t), over a dark trapdoor.
	var hole := PackedVector2Array([Vector2(3.6, 97.6), Vector2(9.8, 97.6), Vector2(9.8, 109.2), Vector2(3.6, 109.2)])
	door_hole = Node3D.new()
	add_child(door_hole)
	var rim := PackedVector2Array([Vector2(3.0, 97.0), Vector2(10.4, 97.0), Vector2(10.4, 109.8), Vector2(3.0, 109.8)])
	prism(soft(rim, 1.5), -0.05, 0.03, mat(Color("c9a25a"), 0.35, 0.7), door_hole)
	prism(soft(hole, 1.2), -0.05, 0.045, mat(Color("1d1714"), 0.95), door_hole)
	door_hole.visible = false
	espresso = Node3D.new()
	add_child(espresso)
	var esp := PackedVector2Array(Table.ESPRESSO)
	esp.remove_at(esp.size() - 1)
	prism(soft(esp, 0.6), 0.0, 4.6, mat(ZINC, 0.35, 0.55), espresso)
	cyl(1.3, 1.8, 1.4, v3(Vector2(6.7, 103.6), 4.6), mat(RED, 0.5), 24, espresso)
	cyl(0.5, 0.5, 0.7, v3(Vector2(6.7, 103.6), 6.2), mat(CROISSANT, 0.4, 0.4), 12, espresso)
	for gx in [5.6, 7.8]:
		cyl(0.55, 0.55, 1.2, v3(Vector2(gx, 99.6), 2.2), mat(NAVY, 0.5), 12, espresso)
		cyl(0.6, 0.45, 0.9, v3(Vector2(gx, 99.2), 0.0), mat(WHITE, 0.6), 12, espresso)
	_flyer_meshes()


## A generated board's newspaper kiosk: green panels, a red and cream striped roof, papers on
## its sides. It sinks into the table over the secret door like Le Zinc's espresso machine.
func _kiosk() -> void:
	for d in sim.table.spec.get("digital", []):
		if d.kind != "kiosk":
			continue
		var c := Board.v2(d.c)
		var r: float = d.r
		door_hole = Node3D.new()
		add_child(door_hole)
		var rim := Board.kiosk(c, r + 1.0)
		rim.remove_at(rim.size() - 1)
		var hole := Board.kiosk(c, r + 0.4)
		hole.remove_at(hole.size() - 1)
		prism(soft(rim, 0.8), -0.05, 0.03, mat(Color("c9a25a"), 0.35, 0.7), door_hole)
		prism(soft(hole, 0.6), -0.05, 0.045, mat(Color("1d1714"), 0.95), door_hole)
		door_hole.visible = false
		espresso = Node3D.new()
		add_child(espresso)
		var body := Board.kiosk(c, r)
		body.remove_at(body.size() - 1)
		prism(soft(body, 0.4), 0.0, 4.2, mat(GREEN, 0.7), espresso)
		# papers pinned round the sides
		for k in 6:
			var a := PI / 2.0 + (k + 0.5) * TAU / 6.0
			var p := c + Vector2(cos(a), sin(a)) * (r * 0.87 + 0.08)
			var paper := box(Vector3(1.6, 1.9, 0.08), v3(p, 2.0), mat(PAPER if k % 2 == 0 else Color("f3e7d0"), 0.8), 0.0, espresso)
			paper.rotation.y = a + PI / 2.0
		# striped roof and a finial
		for k in 12:
			var a0 := TAU * k / 12.0
			var tri := PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * (r + 0.7), c + Vector2(cos(a0 + TAU / 12.0), sin(a0 + TAU / 12.0)) * (r + 0.7)])
			prism(tri, 4.2, 4.5, mat(RED if k % 2 == 0 else CREAM, 0.6), espresso)
		cyl(0.3, r * 0.75, 1.6, v3(c, 4.5), mat(RED, 0.6), 12, espresso)
		cyl(0.35, 0.35, 0.5, v3(c, 6.1), mat(ZINC, 0.3, 0.7), 10, espresso)
		label("JOURNAUX", c + Vector2(0, -r - 1.6), 0.7, _look_colour("label", GREEN_DARK), 0.0, 0.08, 800)


## Coins and steam puffs, for la caisse's burst.
func _flyer_meshes() -> void:
	_coin_mesh = CylinderMesh.new()
	_coin_mesh.top_radius = 0.75
	_coin_mesh.bottom_radius = 0.75
	_coin_mesh.height = 0.16
	_coin_mesh.radial_segments = 16
	_coin_mat = mat(Color("e8b84a"), 0.3, 0.85)
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 1.0
	_puff_mesh.height = 2.0
	_puff_mesh.radial_segments = 12
	_puff_mesh.rings = 6


## The kickback: a small plunger standing in the left outlane, its tip red while lit; it shoots
## up when it fires.
func _kicker() -> void:
	if int(sim.table.spec.get("kickbacks", 1)) >= 2:
		_recessed_kickers()
		return
	# low in a slot in the outlane floor, so a ball rolls over it when it is not lit
	var base := Vector2(2.1, 19.6)
	box(Vector3(1.3, 0.06, 4.2), v3(base + Vector2(0, 1.5), 0.0), mat(Color("2a2522"), 0.9))
	kicker = Node3D.new()
	add_child(kicker)
	var rod := cyl(0.22, 0.22, 2.4, Vector3.ZERO, mat(ZINC, 0.25, 0.8), 10, kicker)
	rod.rotation.x = -PI / 2.0
	rod.position = v3(base + Vector2(0, 1.2), 0.3)
	kicker_tip = own_mat(RED)
	var tip := cyl(0.55, 0.55, 0.5, Vector3.ZERO, kicker_tip, 16, kicker)
	tip.rotation.x = -PI / 2.0
	tip.position = v3(base + Vector2(0, 2.65), 0.42)


## Height of a recessed kickback slot: 3 cm above where the outlane's bottom guide meets the side
## wall, so a steeper inlane (and its parallel outlane) doesn't bury the slot under the guide.
func _kick_y() -> float:
	var lw: Dictionary = sim.table.spec.get("lower", {})
	var cn: Array = lw.get("corner", [])
	if cn.size() > 1:
		return maxf(19.4, float(cn[1][1]) + 3.0)
	return 19.4


## Recessed kickbacks (Guillaume, 2026-12-12: "this style of plungers, recessed behind a flap",
## "two plungers, one for each outlane"): a dark slot in each outlane floor under a flush flap,
## a chevron painted above it that lights while it is lit; on a kick the flap swings up and the
## plunger head punches out of the slot.
func _recessed_kickers() -> void:
	if sim.table.kick_gate.size() == 2:
		_inset_kickers()
		return
	for side in [0, 1]:
		var base := Vector2(2.1, _kick_y())
		if side == 1:
			base = Table.mirror(base)
		# the slot and its zinc rim, flush with the floor
		box(Vector3(1.9, 0.05, 3.2), v3(base, 0.0), mat(ZINC, 0.35, 0.7))
		box(Vector3(1.4, 0.06, 2.7), v3(base, 0.01), mat(Color("1d1714"), 0.95))
		# the plunger head, hidden under the floor until it kicks
		var k := Node3D.new()
		add_child(k)
		var head := box(Vector3(1.2, 1.0, 0.5), Vector3.ZERO, mat(ZINC, 0.25, 0.8), 0.0, k)
		head.position = v3(base + Vector2(0, 1.0), -0.6)
		if side == 0:
			kicker = k
		else:
			kicker_r = k
		# the flap over the slot: hinged at its top edge, flush when closed
		var hinge := Node3D.new()
		hinge.position = v3(base + Vector2(0, 1.35), 0.04)
		add_child(hinge)
		var flap := box(Vector3(1.35, 0.06, 2.65), Vector3(0, 0, 1.32), mat(Color("3a3430"), 0.6, 0.3), 0.0, hinge)
		flap.name = "flap"
		kick_flaps.append([hinge, side])
		# a chevron pointing up the outlane
		var m := own_mat(Color(RED, 0.0))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := base + Vector2(0, 3.6)
		var chev := PackedVector2Array([c + Vector2(0, 1.0), c + Vector2(0.9, -0.2), c + Vector2(0.55, -0.5), c + Vector2(0, 0.25), c + Vector2(-0.55, -0.5), c + Vector2(-0.9, -0.2)])
		prism(chev, 0.0, 0.05, m)
		kick_marks.append([m, side])


## Kickbacks in an inset under each outlane (Guillaume, 2026-12-12: "remove the plunger from the
## lane and put it in an inset below the outlane, under a gate"): a dark pocket cut into the apron
## under the outlane's bottom guide, a zinc plunger in it, and a gate standing on the guide over
## it; on a kick the gate swings up and the head punches through to the outlane.
func _inset_kickers() -> void:
	for side in [0, 1]:
		var g0: Vector2 = sim.table.kick_gate[0]
		var g1: Vector2 = sim.table.kick_gate[1]
		if side == 1:
			g0 = Table.mirror(g0)
			g1 = Table.mirror(g1)
		var u := (g1 - g0).normalized()
		var below := Vector2(u.y, -u.x)
		if below.y > 0.0:
			below = -below
		var c := (g0 + g1) * 0.5
		var ln := g0.distance_to(g1)
		var r := atan2(u.y, u.x)
		# the pocket and its zinc rim, cut upright into the apron's top under the guide: the plunger
		# stands vertical (Guillaume, 2026-12-12: "outlane plungers should be vertical")
		# (Guillaume, 2026-12-14: "inside a small space delimited by the same teal border as the rest
		# of the board"): the pocket's top follows the guide, its sides and bottom are a teal rail
		var lo := minf(g0.x, g1.x) - 0.75
		var hi := maxf(g0.x, g1.x) + 0.55
		var on_guide := func(x: float) -> float: return g0.y + (x - g0.x) * u.y / u.x
		var bot := c.y - 3.6
		var pocket := PackedVector2Array([Vector2(lo, on_guide.call(lo)), Vector2(hi, on_guide.call(hi)), Vector2(hi, bot), Vector2(lo, bot)])
		# a light floor, not a black hole (Guillaume, 2026-12-15: "they currently have a black
		# background that's not very nice to see")
		prism(soft(pocket, 0.3), 0.0, 2.22, mat(SAND, 0.85))
		var rim := [Vector2(lo, on_guide.call(lo)), Vector2(lo, bot), Vector2(hi, bot), Vector2(hi, on_guide.call(hi))]
		for i in 3:
			wall(rim[i], rim[i + 1], sim.table.wall_r * 1.84, 0.35, mat(GREEN, 0.6), 2.0)
		# the plunger head at the bottom of the pocket, pointing straight up the outlane
		var k := Node3D.new()
		add_child(k)
		# drawn to be seen (Guillaume, 2026-12-15: the outlane plungers were "not visible enough")
		# a piston (Guillaume, 2026-12-16, picked from four designs): a zinc sleeve with a red
		# domed cap poking out toward the outlane
		var sleeve := cyl(0.55, 0.55, 1.5, v3(c + Vector2(0, -3.0), 2.85), mat(ZINC, 0.25, 0.85), 20, k)
		sleeve.rotation.x = PI / 2
		var cap := cyl(0.45, 0.45, 0.7, v3(c + Vector2(0, -2.0), 2.85), mat(RED, 0.4), 20, k)
		cap.rotation.x = PI / 2
		var dome := SphereMesh.new()
		dome.radius = 0.45
		dome.height = 0.9
		add_mesh(dome, mat(RED, 0.4), v3(c + Vector2(0, -1.65), 2.85), k)
		if side == 0:
			kicker = k
		else:
			kicker_r = k
		kick_dirs.append(v3(Vector2(0, 2.0), 0.0))
		# the gate in the guide's face: a plate hanging from a zinc hinge along its top edge
		var hinge := Node3D.new()
		hinge.position = v3(c, 2.2)
		hinge.rotation.y = r
		add_child(hinge)
		var gate := box(Vector3(ln + 0.1, 2.1, 0.16), Vector3(0, -1.05, 0), mat(Color("3a3430"), 0.6, 0.3), 0.0, hinge)
		gate.name = "gate"
		cyl(0.16, 0.16, ln + 0.5, Vector3.ZERO, mat(ZINC, 0.25, 0.8), 8, hinge).rotation.z = PI / 2
		kick_flaps.append([hinge, side])
		# a chevron up the outlane, lit while the kickback is
		var m := own_mat(Color(RED, 0.0))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var xc: float = sim.table.sep_top.x * 0.5
		var cc := Vector2(xc, c.y + 3.6)
		if side == 1:
			cc = Vector2(Table.mirror(Vector2(xc, 0)).x, c.y + 3.6)
		var chev := PackedVector2Array([cc + Vector2(0, 1.0), cc + Vector2(0.9, -0.2), cc + Vector2(0.55, -0.5), cc + Vector2(0, 0.25), cc + Vector2(-0.55, -0.5), cc + Vector2(-0.9, -0.2)])
		prism(chev, 0.0, 0.05, m)
		kick_marks.append([m, side])


## La caisse bursts: coins fly up out of the till and off the table.
func _burst() -> void:
	for i in 40:
		var n := add_mesh(_coin_mesh, _coin_mat, v3(sim.table.scoop, 1.0) if gen else v3(Vector2(44.9, 91.0), 5.8))
		var a := randf_range(-PI, PI)
		var v := Vector3(cos(a) * randf_range(8.0, 34.0) - 12.0, randf_range(45.0, 85.0), -sin(a) * randf_range(8.0, 30.0) + 18.0)
		_flyers.append([n, v, Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), 3.0, false])


## Steam when the machine sinks or rises.
func _steam() -> void:
	for i in 10:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1, 1, 1, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var z := sim.table.door_zone
		var n := add_mesh(_puff_mesh, m, v3(Vector2(randf_range(z.position.x + 1.0, z.end.x - 1.0), randf_range(z.position.y + 1.5, z.end.y - 1.5)), randf_range(0.5, 2.5)))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.scale = Vector3.ONE * randf_range(0.6, 1.2)
		_flyers.append([n, Vector3(randf_range(-2, 2), randf_range(5.0, 11.0), randf_range(-2, 2)), Vector3.ZERO, 1.6, true])


var stage_parts: Array = []     # [node, first seg, style, centre, was solid]
var toggle_nodes: Array = []


## A multi-stage board's moving parts: crate walls, the bar panel, guide walls, diverter flaps.
func _stage_parts() -> void:
	var k := 0
	for w in sim.table.spec.get("walls", []):
		var pts: Array = w.pts
		var style: String = w.get("style", "wall")
		var n := Node3D.new()
		add_child(n)
		var mid := Vector2.ZERO
		for q in pts:
			mid += Board.v2(q)
		mid /= pts.size()
		if style == "panel":
			var poly := PackedVector2Array()
			for q in pts.slice(0, pts.size() - 1):
				poly.append(Board.v2(q))
			prism(soft(poly, 0.5), 0.0, 2.6, mat(COFFEE, 0.75), n)
			prism(soft(poly, 0.5), 2.6, 3.0, mat(ZINC, 0.3, 0.7), n)
			var lb := Label3D.new()
			lb.text = "BAR"
			lb.font_size = 64
			lb.pixel_size = 0.012
			lb.modulate = CREAM
			lb.rotation.x = -PI / 2
			lb.position = v3(mid, 3.05)
			n.add_child(lb)
		else:
			for i in pts.size() - 1:
				var a := Board.v2(pts[i])
				var b := Board.v2(pts[i + 1])
				var d := b - a
				if style == "crates":
					var count := maxi(1, int(round(d.length() / 2.3)))
					for c in count:
						var p := a + d * (c + 0.5) / count
						for lvl in 2:
							var bx := box(Vector3(d.length() / count - 0.1, 1.5, 1.8), v3(p, 0.75 + lvl * 1.5),
								mat(WOOD if (c + lvl) % 2 == 0 else COFFEE, 0.85), atan2(d.y, d.x), n)
							bx.set_meta("crate", true)
				else:
					box(Vector3(d.length(), 2.2, 0.7), v3((a + b) * 0.5, 1.1), mat(GREEN, 0.7), atan2(d.y, d.x), n)
					for p in [a, b]:
						cyl(0.35, 0.35, 2.2, v3(p, 0.0), mat(GREEN, 0.7), 10, n)
		stage_parts.append([n, sim.table.stage_segs[k][0], style, mid, true])
		k += pts.size() - 1
	for tg in sim.table.toggles:
		var n := Node3D.new()
		n.position = v3(tg.pivot)
		add_child(n)
		var flap := box(Vector3(tg.len, 1.9, 0.55), Vector3(tg.len * 0.5, 0.95, 0), mat(AMBER, 0.5), 0.0, n)
		flap.position.x = tg.len * 0.5
		cyl(0.5, 0.5, 2.3, Vector3.ZERO, mat(ZINC, 0.3, 0.7), 12, n)
		n.rotation.y = tg.a
		toggle_nodes.append(n)


func _stage_watch(delta: float) -> void:
	for e in stage_parts:
		var n: Node3D = e[0]
		var solid: bool = e[1].active
		if e[2] == "crates":
			if e[4] and not solid:
				for c in n.get_children():
					if c is MeshInstance3D and c.has_meta("crate"):
						var a := randf_range(-PI, PI)
						var cp := add_mesh(c.mesh, c.material_override, c.global_position)
						cp.rotation = c.rotation
						_flyers.append([cp, Vector3(cos(a) * randf_range(10.0, 30.0), randf_range(50.0, 90.0), sin(a) * randf_range(10.0, 30.0)), Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10)), 2.5, false])
				_smoke(e[3], 3.0)
				n.visible = false
			elif not e[4] and solid:
				n.visible = true
				n.position.y = 14.0
			if n.visible and n.position.y > 0.0:
				n.position.y = maxf(0.0, n.position.y - delta * 30.0)
		else:
			# panels and guides sink into the table and rise back
			n.position.y = move_toward(n.position.y, 0.0 if solid else -3.2, delta * 6.0)
			n.visible = n.position.y > -3.1
			if e[4] != solid:
				_smoke(e[3], 2.0)
		e[4] = solid
	for i in toggle_nodes.size():
		var tg: Dictionary = sim.table.toggles[i]
		var want: float = tg.b if sim.toggle_b[i] else tg.a
		toggle_nodes[i].rotation.y = rotate_toward(toggle_nodes[i].rotation.y, want, delta * 14.0)
	# a flipper that rises out of the table for its stages
	if flipper_nodes.size() > 2 and not sim.table.upper.is_empty():
		var f: Sim.Flipper = sim.flippers[2]
		var n: Node3D = flipper_nodes[2]
		if f.pivot.x < -100.0:
			n.visible = false
			n.position.y = -2.5
		else:
			n.visible = true
			var p := v3(f.pivot)
			n.position = Vector3(p.x, move_toward(n.position.y, 0.0, delta * 3.0), p.z)


var crate_stack: Node3D = null
var _crates_were_up := true


## A generated board's stack of wine crates over the saucer: a diamond of crates two high with a
## few bottles on top.
func _crates() -> void:
	if not sim.table.has_crates:
		return
	var c := sim.table.crates_c
	var h := sim.table.crates_half
	crate_stack = Node3D.new()
	add_child(crate_stack)
	var wood := mat(WOOD, 0.85)
	var dark := mat(COFFEE, 0.85)
	var k := 0
	for e in 4:
		var a := Vector2(0, h).rotated(-e * PI / 2.0)
		var b := Vector2(0, h).rotated(-(e + 1) * PI / 2.0)
		for t in [0.25, 0.75]:
			var p: Vector2 = c + a.lerp(b, t)
			for lvl in 2:
				var bx := box(Vector3(2.3, 1.5, 1.7), v3(p, 0.75 + lvl * 1.5), wood if (k + lvl) % 2 == 0 else dark, -PI / 4.0 + e * PI / 2.0, crate_stack)
				bx.set_meta("crate", true)
			k += 1
	for i in 3:
		var bp := c + Vector2(-1.0 + i, 0.4 * (i % 2))
		cyl(0.35, 0.35, 2.2, v3(bp, 3.0), mat(GREEN_DARK, 0.2, 0.3), 10, crate_stack)
	label("CAISSES", c + Vector2(0, -h - 1.8), 0.7, COFFEE, 0.0, 0.08, 800)


## Blown up: the crates fly off the table in a puff of smoke; stacked again: they drop back in.
func _crates_watch(delta: float) -> void:
	if crate_stack == null:
		return
	if _crates_were_up and not sim.crates_up:
		for n in crate_stack.get_children():
			if n is MeshInstance3D and n.has_meta("crate"):
				var a := randf_range(-PI, PI)
				var cp := add_mesh(n.mesh, n.material_override, n.global_position)
				cp.rotation = n.rotation
				_flyers.append([cp, Vector3(cos(a) * randf_range(10.0, 30.0), randf_range(50.0, 90.0), sin(a) * randf_range(10.0, 30.0)), Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10)), 2.5, false])
		_smoke(sim.table.crates_c, sim.table.crates_half)
		crate_stack.visible = false
	elif not _crates_were_up and sim.crates_up:
		crate_stack.visible = true
		crate_stack.position.y = 14.0
	if crate_stack.visible and crate_stack.position.y > 0.0:
		crate_stack.position.y = maxf(0.0, crate_stack.position.y - delta * 30.0)
	_crates_were_up = sim.crates_up


func _smoke(c: Vector2, r: float) -> void:
	for i in 16:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.82, 0.78, 0.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var n := add_mesh(_puff_mesh, m, v3(c + Vector2(randf_range(-r, r), randf_range(-r, r)), randf_range(0.5, 3.0)))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.scale = Vector3.ONE * randf_range(1.0, 2.0)
		_flyers.append([n, Vector3(randf_range(-6, 6), randf_range(6.0, 14.0), randf_range(-6, 6)), Vector3.ZERO, 1.4, true])


var _was_down := []
var _was_lit := []
var _was_bottle := []
var _champagne_seen := 0


## Digital touch on a generated board (Guillaume: "objects fly off"): a drop target knocked down
## and a standup's first hit throw a copy of the target spinning off the table.
func _targets_fly() -> void:
	if _was_down.size() != sim.drops.size():
		_was_down = sim.drops.duplicate()
		_was_lit = sim.standups.duplicate()
	for i in mini(drop_nodes.size(), sim.drops.size()):
		if sim.drops[i] and not _was_down[i]:
			_fly_off(drop_nodes[i].global_position, _target_colours()[i % _target_colours().size()] if gen else CROISSANT)
	for i in mini(standup_nodes.size(), sim.standups.size()):
		if sim.standups[i] and not _was_lit[i]:
			_fly_off(standup_nodes[i].global_position, _target_colours()[i % 3])
	_was_down = sim.drops.duplicate()
	_was_lit = sim.standups.duplicate()
	# the mezzanine's bottles: a hit pops the cork; all three pour the champagne, the bottles fly
	if not bottle_nodes.is_empty():
		if _was_bottle.size() != sim.bottles.size():
			_was_bottle = sim.bottles.duplicate()
		for i in mini(bottle_nodes.size(), sim.bottles.size()):
			if sim.bottles[i] and not _was_bottle[i]:
				_fly_off(bottle_nodes[i].global_position + Vector3(0, 3.0, 0), AMBER)
		_was_bottle = sim.bottles.duplicate()
		var ch: int = sim.game_stats.get("champagne", 0)
		if ch > _champagne_seen:
			for bn in bottle_nodes:
				_fly_off(bn.global_position + Vector3(0, 1.5, 0), Color("2e6b4a"))
		_champagne_seen = ch


func _fly_off(at: Vector3, c: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 2.4, 2.4)
	var n := add_mesh(bm, mat(c, 0.6), at + Vector3(0, 1.4, 0))
	var a := randf_range(-PI, PI)
	_flyers.append([n, Vector3(cos(a) * 14.0, randf_range(55.0, 75.0), sin(a) * 14.0 - 10.0), Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8)), 2.2, false])


func _fly(delta: float) -> void:
	for i in range(_flyers.size() - 1, -1, -1):
		var f: Array = _flyers[i]
		var n: MeshInstance3D = f[0]
		f[3] -= delta
		if f[4]:
			n.position += f[1] * delta
			n.scale *= 1.0 + 1.1 * delta
			n.material_override.albedo_color.a = 0.55 * clampf(f[3] / 1.6, 0.0, 1.0)
		else:
			f[1].y -= 95.0 * delta
			n.position += f[1] * delta
			n.rotation += f[2] * delta
		if f[3] <= 0.0:
			n.queue_free()
			_flyers.remove_at(i)


func _apron() -> void:
	# under the upper flipper: a solid body with a rubber along its smooth face
	if sim.table.has_upper:
		prism(soft(Table.upper_body(), 0.4), 0.0, 2.2, mat(Color("ddd2ba"), 0.8))
		var face := []
		for p in Table.UBODY:
			face.append(Vector3(p.x, 2.2, -p.y))
		tube(face, 0.32, mat(GREEN, 0.6))
	# the bottom corners: solid, rising to a rounded edge along the curved guides
	for right in [false, true]:
		var poly := PackedVector2Array()
		for p in sim.table.corner:
			poly.append(Table.mirror(p) if right else p)
		poly.append(Table.mirror(Vector2(sim.table.drain_x, -1.0)) if right else Vector2(sim.table.drain_x, -1.0))
		poly.append(Table.mirror(Vector2(-0.1, -1.0)) if right else Vector2(-0.1, -1.0))
		prism(poly, 0.0, 2.2, tops(mat(Color("ddd2ba"), 0.8)))
		var line := []
		var gate: Array = sim.table.kick_gate
		for p in sim.table.corner:
			var q: Vector2 = Table.mirror(p) if right else p
			line.append(Vector3(q.x, 2.2, -q.y))
			if gate.size() == 2 and p.distance_to(gate[0]) < 0.01:
				tube(line, sim.table.wall_r * 0.92, mat(GREEN, 0.6))     # the rail stops at the kickback gate
				line = []
		tube(line, sim.table.wall_r * 0.92, mat(GREEN, 0.6))
	# no apron panel or instruction cards (Guillaume, 2026-12-09: "remove the bottom off-white
	# panel"): the table ends at the corner guides, with the drain between them
	prism(PackedVector2Array([Vector2(sim.table.drain_x, -1.0), Vector2(Table.PLAY_W - sim.table.drain_x, -1.0), Vector2(Table.PLAY_W - sim.table.drain_x, 5.5), Vector2(sim.table.drain_x, 5.5)]),
		-0.6, 0.02, part("drain", mat(NAVY, 0.9)))     # by name: on a dark floor NAVY is the same cream as the walls
	prism(PackedVector2Array([Vector2(sim.table.drain_x, -1.0), Vector2(Table.PLAY_W - sim.table.drain_x, -1.0), Vector2(Table.PLAY_W - sim.table.drain_x, 0.2), Vector2(sim.table.drain_x, 0.2)]),
		0.0, 2.2, mat(GREEN))


# ---------------------------------------------------------------- inserts (lamps)

func insert(name: String, poly: PackedVector2Array, c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.0)
	var face := prism(poly, 0.0, 0.05, m)
	# the bulb's glow spilling round the insert when lit
	var lo := poly[0]
	var hi := poly[0]
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	var ext := (hi - lo).length() * 1.25 + 1.2
	q.size = Vector2(ext, ext)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if _glow_tex == null:
		_glow_tex = radial(Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0))
	gm.albedo_texture = _glow_tex
	gm.albedo_color = Color(c, 0.0)
	var gi := add_mesh(q, gm, v3((lo + hi) * 0.5, 0.08))
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.visible = false
	gi.visible = false
	inserts[name] = [m, c, gm, (lo + hi) * 0.5, face, gi]


func arrow(c: Vector2, dir: float, size: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(0, 1.0), Vector2(-0.75, -0.2), Vector2(-0.32, -0.2), Vector2(-0.32, -1.0),
		Vector2(0.32, -1.0), Vector2(0.32, -0.2), Vector2(0.75, -0.2)])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p.rotated(dir) * size)
	return out


func _inserts() -> void:
	if gen:
		_gen_inserts()
		return
	for i in 4:
		var cx: float = (Table.LANE_GUIDES[i] + Table.LANE_GUIDES[i + 1]) * 0.5
		insert("lane%d" % i, circle_poly(Vector2(cx, 110.4), 1.3, 20), AMBER)
		label(Table.LANE_NAMES[i], Vector2(cx, 110.4), 1.7, _look_colour("label", GREEN_DARK), 0.0, 0.08, 800)
	for i in 4:
		var p := Vector2(18.75 + i * 3.5, 51.6)
		insert("mult%d" % i, circle_poly(p, 1.25, 20), AMBER)
		label("%dX" % (i + 2), p, 0.95, _look_colour("label", GREEN_DARK), 0.0, 0.08, 800)
	var names := ["EXPRESS", "CROISSANT", "CRÈME", "ADDITION"]
	for i in 4:
		var p := Vector2(16.5 + i * 5.0, 27.0)
		insert("order%d" % i, circle_poly(p, 1.5, 20), RED)
		label(names[i], p + Vector2(0, -2.4), 0.72, GREEN_DARK, 0.0, 0.06, 700)
	insert("again", circle_poly(Vector2(24.0, 9.6), 1.6, 24), RED)
	label("SHOOT\nAGAIN", Vector2(24.0, 9.6), 0.6, WHITE, 0.0, 0.08, 800)
	insert("kickback", arrow(Vector2(2.2, _kick_y() + 1.0), 0.0, 1.4), AMBER)
	insert("ramp", arrow(Vector2(9.25, 63.4), 0.0, 1.8), GREEN)
	insert("wire", arrow(Vector2((Table.WIRE_X0 + Table.WIRE_X1) * 0.5, Table.WIRE_Y0 + 1.4), 0.0, 1.6), AMBER)
	insert("jackpot", circle_poly(Vector2(9.25, 73.4), 1.2, 20), RED)
	label("JACKPOT", Vector2(9.25, 75.2), 0.62, GREEN_DARK, 0.0, 0.06, 800)
	insert("orbit", arrow(Vector2(2.3, 62.5), 0.0, 1.6), AMBER)
	insert("scoop", arrow(Vector2(37.6, 81.5), -0.5, 2.0), RED)
	for i in 3:
		insert("lock%d" % i, circle_poly(Vector2(35.2 - i * 1.6, 77.8 - i * 2.4), 0.8, 16), GREEN)
	insert("extra", circle_poly(Vector2(36.0, 86.2), 1.0, 16), AMBER)
	label("EB", Vector2(36.0, 86.2), 0.75, _look_colour("label", GREEN_DARK), 0.0, 0.08, 800)
	insert("drops", arrow(Vector2(40.6, 67.2), -PI / 2, 2.0), AMBER)
	for i in 3:
		var sx: float = (Table.STANDUPS[i][0].x + Table.STANDUPS[i][1].x) * 0.5
		insert("standup%d" % i, circle_poly(Vector2(sx, 77.0), 0.8, 16), [GREEN, RED, AMBER][i])


## A generated board's inserts: the top lanes, an arrow in front of each shot, the bonus
## multipliers, shoot again and the kickback.
func _gen_inserts() -> void:
	var spec: Dictionary = sim.table.spec
	if spec.has("lanes"):
		var g: Array = spec.lanes.guides
		# four lanes spell C A F E, three spell A F E
		var off := maxi(0, 4 - (g.size() - 1))
		for i in g.size() - 1:
			var cx: float = (g[i] + g[i + 1]) * 0.5
			insert("lane%d" % i, circle_poly(Vector2(cx, spec.lanes.y0 + 1.4), 1.3, 20), AMBER)
			label(Looks.word(spec)[i + off], Vector2(cx, spec.lanes.y0 + 1.4), 1.7, _look_colour("lane_letters", GREEN_DARK), 0.0, 0.08, 800)
	var ramps: Array = spec.get("ramps", [])
	for i in ramps.size():
		if ramps[i].get("fed", false):
			continue    # a rail out of a block: no mouth to shoot
		var c := Board.v2(ramps[i].mouth)
		var d := Board.v2(ramps[i].dir).normalized()
		# the arrows are back (Guillaume, 2026-12-15: the beacons were "not readable"); they still
		# show only while the shot is lit
		insert("ramp" if i == 0 else "wire", arrow(c - d * 7.5, -d.angle() + PI / 2, 1.7), GREEN if i == 0 else AMBER)
	for o in spec.get("orbits", []):
		var x: float = o.guide_x * 0.5 if o.side == "left" else (o.guide_x + Table.PLAY_W) * 0.5
		insert("orbit" if o.side == "left" else "orbit_r", arrow(Vector2(x, o.y0 + 6.0), 0.0, 1.4), AMBER)
	for i in spec.get("small_loop", []).size():
		var c := (Board.v2(spec.small_loop[i][0]) + Board.v2(spec.small_loop[i][1])) * 0.5
		insert("lap%d" % i, arrow(c, 0.0, 1.4), AMBER)
	if sim.table.has_scoop:
		var ins := sim.table.scoop + (sim.table.scoop_kick.normalized() * 4.2 if not sim.table.lock_slots.is_empty() else Vector2(0, -3.6))
		if sim.table.scoop_light != Vector2.INF:
			# ENSEMBLE, 2026-12-18: "the cafetière light is hidden" (under ramp 3's entrance)
			ins = sim.table.scoop_light
		insert("scoop", circle_poly(ins, 1.0, 16), RED)
	for i in 4:
		var p := Vector2(18.75 + i * 3.5, 31.4)
		insert("mult%d" % i, circle_poly(p, 1.25, 20), AMBER)
		label("%dX" % (i + 2), p, 0.95, _look_colour("label", GREEN_DARK), 0.0, 0.08, 800)
	insert("again", circle_poly(Vector2(24.0, 9.6), 1.6, 24), RED)
	label("SHOOT\nAGAIN", Vector2(24.0, 9.6), 0.6, WHITE, 0.0, 0.08, 800)
	insert("kickback", arrow(Vector2(2.2, _kick_y() + 1.0), 0.0, 1.4), AMBER)
	# a skill shot rollover (CARREFOUR: in the upper flipper's outlane): a star lit until the
	# ball's first hit
	for sd in spec.get("sensors", []):
		if sd.kind == "skillshot":
			var c := (Board.v2(sd.a) + Board.v2(sd.b)) * 0.5
			insert("skill", circle_poly(c + Vector2(0, -1.8), 1.0, 16), RED)


func lamp(name: String, on: bool, blink: bool = false) -> void:
	if not inserts.has(name):
		return     # not on this board
	var e: Array = inserts[name]
	var m: StandardMaterial3D = e[0]
	var c: Color = e[1]
	var lit := on and (not blink or fmod(_time, 0.5) < 0.3)
	# an unlit insert isn't there at all: lights show only when they're needed (Guillaume,
	# 2026-12-15: "unlike a real pinball, I don't want the light indication to show before they
	# are actually needed")
	if e[4].visible == lit:
		return
	e[4].visible = lit
	e[5].visible = lit
	if lit:
		m.albedo_color = c.lightened(0.18)
		(e[2] as StandardMaterial3D).albedo_color = Color(c.lightened(0.3), 0.4)


# ---------------------------------------------------------------- per frame

## How far the ball is onto a bare wire part of its ramp: 0 on a floor, 1 on the rods, faded over
## the first few cm where a plastic ramp turns into a wireform.
func _wire_bare(b: Sim.Ball) -> float:
	if b.layer <= 0 or b.layer > sim.table.ramps.size():
		return 0.0
	var r: Table.Ramp = sim.table.ramps[b.layer - 1]
	if r.plastic_to >= 0.0:
		return clampf((b.ramp_d - r.plastic_to) / 3.0, 0.0, 1.0)
	return 1.0 if r.wire else 0.0


func _process(delta: float) -> void:
	if sim == null:
		return
	_time += delta
	if not _flaps.is_empty():
		_flap_step(delta)
	if not _puffs.is_empty():
		_smoke_step(delta)
	if _hen_node != null:
		_hen_step(delta)
	if _shell_lid != null:
		_shell_step(delta)
	if not _bar_nodes.is_empty():
		_xylo_step(delta)
	# balls
	var seen := {}
	for b in sim.balls:
		if b.state == "gone":
			continue
		seen[b.id] = true
		var n: MeshInstance3D = balls.get(b.id)
		if n == null:
			n = add_mesh(_ball_mesh, _ball_mat, Vector3.ZERO)
			balls[b.id] = n
		var pos := v3(b.p, Table.BALL_R + b.z)
		var moved := pos - n.position
		n.position = pos
		if _hen_node != null:              # LA POULE: a ball in the nest is an egg
			var egg: bool = b.state == "locked" and b.hold < 0.0
			_egg_age[b.id] = minf(_egg_age.get(b.id, 0.0) + delta, 1.0) if egg else 0.0
			n.material_override = _egg_mat if egg else _ball_mat
			if egg:
				n.basis = Basis(Vector3.UP, 0.5 + 0.9 * (b.id % 3)) * Basis(Vector3.RIGHT, 1.15) * Basis.from_scale(Vector3(0.84, 1.1, 0.84) * smoothstep(0.0, 0.35, _egg_age[b.id] + 0.02))
			elif n.scale != Vector3.ONE:
				n.basis = Basis()
		if _pearl_mat != null:             # LE LAGON: a ball in the shell is a pearl
			n.material_override = _pearl_mat if b.state == "locked" and b.hold < 0.0 else _ball_mat
		if not _scoop_mats.is_empty():     # LE GLACIER: a ball on the cone is a scoop of ice cream
			var on: bool = b.in_tube and b.state == "locked"
			n.material_override = _scoop_mats[b.id % _scoop_mats.size()] if on else _ball_mat
			n.scale = Vector3.ONE * (1.28 if on else 1.0)
		var sh: MeshInstance3D = _shadows.get(b.id)
		if sh == null:
			sh = add_mesh(_shadow_mesh, _shadow_mat, Vector3.ZERO)
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_shadows[b.id] = sh
		# the contact spot only where the ball sits on a floor: on a wire rail there is nothing
		# under it but two rods, and a dark spot floating between them looks wrong (Guillaume,
		# 2026-12-14). The sun's shadow on the playfield is enough there.
		var bare := _wire_bare(b)
		sh.visible = bare < 1.0
		sh.transparency = bare
		sh.position = v3(b.p + Vector2(0.35, 0.25), b.z + 0.04)
		# roll: turn about the axis across the motion
		var dist := Vector2(moved.x, moved.z).length()
		if dist > 0.0001 and dist < 10.0:
			var axis := Vector3(moved.z, 0, -moved.x).normalized()
			n.rotate(axis, -dist / Table.BALL_R)
	for id in balls.keys():
		if not seen.has(id):
			balls[id].queue_free()
			balls.erase(id)
			if _shadows.has(id):
				_shadows[id].queue_free()
				_shadows.erase(id)
	# flippers
	for i in flipper_nodes.size():
		flipper_nodes[i].rotation.y = sim.flippers[i].angle()
	for i in pin_nodes.size():
		var f: float = sim.pin_flash[i] / 0.3
		pin_nodes[i].rotation.z = 0.22 * f * sin(f * 14.0)
		pin_mats[i][0].albedo_color = RED if sim.pins[i] else PIN_WHITE
		pin_mats[i][1].albedo_color = PIN_WHITE if sim.pins[i] else RED
	for i in hole_mats.size():
		hole_mats[i].albedo_color = RED if sim.holes[i] else PIN_WHITE
		hole_mats[i].emission_energy_multiplier = 0.25 if sim.holes[i] else 0.0
	if mill != null:
		mill.rotation.y = sim.mill_a
	for i in moles.size():
		# one comes up as the last goes down; a hit one goes down faster and squeezed
		var up := sim.mole_h if i == sim.mole or (sim.mole < 0 and i == sim.mole_last) else 0.0
		moles[i].visible = up > 0.0
		moles[i].position.y = lerpf(-3.9, 0.0, up)
		moles[i].scale.y = 0.75 if sim.mole < 0 and sim.mole_hit else 1.0
		moles[i].rotation.y = 0.5 * sin(sim.mole_t * 2.6) if i == sim.mole else 0.0
	for i in plate_nodes.size():
		var on: bool = sim.plates[i]
		if not on and plate_up[i] == 1.0:
			cat_wave = 1.2
		plate_up[i] = move_toward(plate_up[i], 1.0 if on else 0.0, delta * 4.0)
		var left := plate_up[i]
		plate_nodes[i].visible = left > 0.0
		plate_nodes[i].position = v3(sim.belt_point(sim.belt_s + i * sim.belt_len / sim.plates.size(), 1.2), 2.42 + (0.0 if on else 5.0 * (1.0 - left)))
		plate_nodes[i].scale = Vector3.ONE * maxf(left, 0.01)
	if palm != null:
		_palm_step(delta)
	if kangaroo != null:
		_leap(delta)
	if cat != null:
		_cat_moves(delta)
	if throat != null:
		_breathe()
	if ant != null:
		_ant_walk(delta)
	if cuckoo != null:
		_clockwork(delta)
	if dive_plank != null:
		_jump(delta)
	for i in sheep_nodes.size():
		var s: Dictionary = sim.sheep[i]
		var n: Node3D = sheep_nodes[i]
		var goes: bool = s.t < 1.0
		var hit: float = sim.bumper_flash[i] / 0.15
		n.position = v3(s.p, absf(sin(s.t * PI * 4.0)) * 0.35 if goes else 0.0)
		# it looks where it walks, and at the player when it stands
		var way: Vector2 = sim.sheep_at[s.to] - sim.sheep_at[s.from] if goes else Vector2(0.25 * (i % 3 - 1), -1.0)
		n.rotation.y = lerp_angle(n.rotation.y, Vector2(0, -1).angle_to(way), 0.18)
		n.scale = Vector3(1.0 + 0.14 * hit, 1.0 - 0.2 * hit, 1.0 + 0.14 * hit)
	if whale != null:
		# it swallows with a gulp, swells, and squeezes the ball out with a fountain
		var full := clampf(sim.whale_t / Sim.GULP, 0.0, 1.0) if sim.whale_ball != null else 0.0
		whale.scale = Vector3.ONE * (1.0 + 0.05 * full + 0.03 * sin(full * 16.0) * full)
		whale_spout.visible = sim.whale_t < 0.0
		if whale_spout.visible:
			var left := -sim.whale_t / Sim.SPOUT
			whale_spout.scale = Vector3(0.8 + 0.35 * (1.0 - left), 0.25 + 0.9 * sin(PI * sqrt(1.0 - left * 0.97)), 0.8 + 0.35 * (1.0 - left))
	if beaver != null:
		for i in log_nodes.size():
			log_nodes[i].visible = i < sim.logs
		var runs := sim.flow > 0.0
		water.visible = runs
		for i in foam_nodes.size():
			var f: Node3D = foam_nodes[i]
			f.visible = runs
			if runs:
				var at := fposmod(float(i) / foam_nodes.size() - sim.flow * 14.0 / stream_len, 1.0)
				var p := _along_stream(at)
				var q := _along_stream(minf(1.0, at + 0.02))
				f.position = v3(p + (q - p).orthogonal().normalized() * (fmod(i * 1.7, 3.0) - 1.5), 0.07)
				f.rotation.y = (q - p).angle()
				f.scale.x = smoothstep(0.0, 0.08, at) * smoothstep(1.0, 0.92, at) + 0.01
		# dry, it sits and keeps watch; when its dam is gone it jumps about and slaps its tail
		var hop := absf(sin(sim.flow * 7.0)) if runs else 0.0
		beaver.position = v3(sim.lodge, 1.75 + hop * 0.5)
		beaver_tail.position = v3(sim.lodge + Vector2(0.0, 1.0), 1.9)
		beaver_tail.rotation.x = hop * 0.7
	if monkey != null:
		var hang := sim.monkey_p - sim.vine_at
		monkey.position = v3(sim.monkey_p)
		monkey.rotation.y = Vector2(0, -1).angle_to(hang)
		vine.rotation.y = hang.angle()
		vine.scale.x = maxf(1.0, hang.length() - 1.5)
		for side in 2:
			for i in Sim.BUNCH:
				banana_nodes[side][i].visible = i < sim.bananas[side]
	if spider != null:
		# at home in the middle of the web; to a ball that sticks, down to it, and back
		var home := sim.web_c + Vector2(0, 0.6)
		var held := sim.web_ball != null
		var want := sim.web_p + Vector2(0, 1.3) if held else home
		spider_p = spider_p.move_toward(want, delta * (sim.web_r / (Sim.WEB_HOLD * 0.7) + 2.0))
		var there := held and spider_p.distance_to(want) < 0.1
		var walk := spider_p.distance_to(want) > 0.1
		var clock := Time.get_ticks_msec() * 0.001
		spider.position = v3(spider_p, 2.9 + (0.5 * absf(sin(clock * 14.0)) if there else 0.12 * sin(clock * 2.0)))
		spider.rotation.y = 0.18 * sin(clock * 22.0) if walk else 0.0
	if cat_paw != null:
		cat_wave = maxf(0.0, cat_wave - delta)
		cat_paw.rotation.x = 0.55 * sin(cat_wave * 18.0) * minf(1.0, cat_wave * 2.0)
	if zipper != null:
		# up at the top when the flippers zip together, then down as their time runs out
		var to := sim.zip_t / sim.zip_time
		zip_at = to if to < zip_at else move_toward(zip_at, to, delta * 4.0)
		zipper.position = v3(Board.v2(sim.table.spec.zip.b).lerp(Board.v2(sim.table.spec.zip.a), zip_at))
	for i in flipper_nodes.size():
		if i < 2 and sim.zip_time > 0.0:
			flipper_nodes[i].position = v3(sim.flippers[i].pivot)
	if duck != null:
		duck.position = v3(sim.duck_p)
		# turns round at each end, towards the player's side
		var way := clampf(sim.duck_v.x / 14.0, -1.0, 1.0)
		duck.rotation.y = lerp_angle(duck.rotation.y, -PI * 0.5 + way * PI * 0.42, 0.12)
		var hit := sim.duck_flash / 0.5
		duck.rotation.x = 0.3 * hit * sin(hit * 20.0)
	if cap_ball != null:
		cap_ball.position = v3(sim.cap_a + sim.cap_dir * sim.cap_s, 0.0) + Vector3(0, Table.BALL_R, 0)
		for k in cap_marks.size():
			var on := sim.cap_show > 0.0 and k < sim.cap_mark
			cap_marks[k][0].albedo_color = cap_marks[k][2 if on else 1]
			cap_marks[k][0].emission_energy_multiplier = 0.9 if on else 0.0
		var f := sim.bell_flash / 0.6
		bell.rotation.z = 0.3 * f * sin(f * 30.0)
	# bumpers flash, skirts dip
	for i in mini(bumper_mats.size(), sim.bumper_flash.size()):
		var f: float = sim.bumper_flash[i] / 0.15
		bumper_mats[i].emission_energy_multiplier = 1.6 * f
		bumper_skirts[i].position.y = -0.7 * f
	for i in 2:
		sling_mats[i].albedo_color = (RED if look.is_empty() else TOP_TONE).lerp(Color("ffd28a"), sim.sling_flash[i] / 0.12)
	# drop targets sink
	for i in drop_nodes.size():
		var target := -2.9 if sim.drops[i] else 0.0
		drop_nodes[i].position.y = move_toward(drop_nodes[i].position.y, target, delta * 40.0)
	spinner_angle += sim.spinner_spin * Sim.SPEED * delta
	if spinner != null:
		spinner.rotation.x = spinner_angle
	if record != null:
		record.rotation.y = sim.disc_a
	if wheel != null:
		wheel.rotation.y = sim.wheel_a
	plunger.position.z = -Table.PLUNGER_Y + 4.5 * _pull_shown
	# the kickback plunger: a quick stroke up the outlane, then back
	if kicker_r != null:
		for i in 2:
			var fl: float = clampf((sim.kick_flash if i == 0 else sim.kick_flash_r) / 0.25, 0.0, 1.0)
			var k: Node3D = kicker if i == 0 else kicker_r
			if kick_dirs.size() == 2:
				k.position = kick_dirs[i] * fl    # the head punches out of the inset, through the gate
				kick_flaps[i][0].rotation.x = (1.3 if i == 0 else -1.3) * fl
			else:
				k.position.y = 1.0 * fl          # the head punches up out of the slot
				k.position.z = -1.6 * fl
				kick_flaps[i][0].rotation.x = -1.2 * fl
			var lit: bool = sim.kickback if i == 0 else sim.kickback_r
			kick_marks[i][0].albedo_color = RED if lit else Color(RED, 0.0)
	else:
		kicker.position.z = -2.4 * clampf(sim.kick_flash / 0.25, 0.0, 1.0) * 1.0
		kicker_tip.albedo_color = RED if sim.kickback else Color("8d8a84")
	# the secret door and la caisse
	var bursts: int = sim.game_stats.get("burst", 0)
	if bursts > _bursts_seen:
		_burst()
	_bursts_seen = bursts
	var open := sim.door_t > 0.0 and sim.table.has_door
	if open != _door_open:
		_door_open = open
		_steam()
	if espresso != null:
		espresso.position.y = move_toward(espresso.position.y, -7.0 if open else 0.0, delta * (9.0 if open else 14.0))
		door_hole.visible = espresso.position.y < -0.2
	if gen:
		_targets_fly()
		_crates_watch(delta)
		_stage_watch(delta)
	_fly(delta)
	_lamps()


var _pull_shown := 0.0


func show_pull(p: float) -> void:
	_pull_shown = p


func _lamps() -> void:
	var play := sim.state == "play"
	for i in 4:
		lamp("lane%d" % i, sim.lanes[i] or sim.skill_lane == i, sim.skill_lane == i)
	for i in 4:
		lamp("mult%d" % i, sim.mult >= i + 2)
	for i in 4:
		lamp("order%d" % i, sim.orders_done[i] or sim.order == i or (play and sim.order < 0 and sim.order_next == i), sim.order == i or (sim.order < 0 and not sim.orders_done[i]))
	lamp("again", sim.extra_balls > 0 or sim.ball_save > 0.0 and play, sim.ball_save > 0.0 and sim.ball_save < 3.0)
	lamp("kickback", sim.kickback and play)
	lamp("skill", sim.skill_sensor and sim.skill_lane >= 0, true)
	lamp("ramp", play and (sim.multiball or sim.order == 2 or sim.combo > 0), true)
	lamp("wire", play and (sim.multiball or sim.order == 2 or sim.combo > 0), true)
	lamp("jackpot", sim.multiball, true)
	lamp("orbit", play and (sim.order == 3 or sim.combo > 0), true)
	lamp("orbit_r", play and sim.combo > 0, true)
	for i in 2:
		lamp("lap%d" % i, play and (sim.lap_t > 0.0 or sim.order == 3), true)
	lamp("scoop", play and (sim.lock_lit or sim.extra_ball_lit or sim.order < 0 or (not sim.table.lock_slots.is_empty() and not sim.multiball)), true)
	for i in 3:
		lamp("lock%d" % i, sim.locks > i or (sim.lock_lit and sim.locks == i), sim.lock_lit and sim.locks == i)
	lamp("extra", sim.extra_ball_lit, true)
	lamp("drops", play and (sim.order == 1 or not sim.lock_lit), sim.order == 1)
	for i in sim.standups.size():
		lamp("standup%d" % i, sim.standups[i])


# ---------------------------------------------------------------- playfield art

class PlayfieldArt extends Node2D:
	var px := 14.0
	var font: Font
	var spec: Dictionary = {}

	func P(x: float, y: float) -> Vector2:
		return Vector2(x * px, (Table.L - y) * px)

	func poly(pts: Array, c: Color) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(P(p.x, p.y))
		draw_colored_polygon(out, c)

	func disc(c: Vector2, r: float, col: Color) -> void:
		draw_circle(P(c.x, c.y), r * px, col)

	func text(s: String, c: Vector2, size: float, col: Color, weight: int = 700, spacing: float = 0.0) -> void:
		var fv := FontVariation.new()
		fv.base_font = font
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		fv.spacing_glyph = int(spacing * px)
		var fs := int(size * px)
		var w := fv.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(fv, P(c.x, c.y) + Vector2(-w * 0.5, fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _draw() -> void:
		if not spec.is_empty():
			_draw_gen()
			return
		var W := Table.W
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, Table.L) * px), Stage.CREAM)
		# café floor: soft checker tiles at the bottom
		var tile := 3.0
		for gx in int(W / tile) + 1:
			for gy in 12:
				if (gx + gy) % 2 == 0:
					var x0 := gx * tile
					var y0 := gy * tile
					poly([Vector2(x0, y0), Vector2(x0 + tile, y0), Vector2(x0 + tile, y0 + tile), Vector2(x0, y0 + tile)], Color("ede4d0"))
		# the green terrace under the bumpers, a soft rounded shape
		var terr := []
		for i in 40:
			var a := TAU * i / 40.0
			terr.append(Vector2(22.0, 98.0) + Vector2(cos(a) * 14.5, sin(a) * 11.5))
		poly(terr, Color("dfe9df"))
		for b in Table.BUMPERS:
			disc(b, 4.6, Color("cfe0d3"))
		# the awning over the top lanes: red and cream stripes, scalloped
		var arc_c := Table.ARC_C
		for i in 18:
			var x0 := 0.0 + i * 3.0
			if i % 2 == 1:
				continue
			poly([Vector2(x0, 114.5), Vector2(x0 + 3.0, 114.5), Vector2(x0 + 3.0, 129.0), Vector2(x0, 129.0)], Color("e9a08f"))
		for i in 18:
			var cx := 1.5 + i * 3.0
			disc(Vector2(cx, 114.5), 1.5, Color("e9a08f") if i % 2 == 0 else Stage.CREAM)
		# a marble café table in the middle with the name
		disc(Vector2(24.0, 40.2), 7.4, Color("d9d3c4"))
		disc(Vector2(24.0, 40.2), 7.05, Stage.PAPER)
		text("ZINC", Vector2(24.0, 41.6), 3.5, Stage.GREEN, 900, 0.4)
		text("CAFÉ · BAR · FLIPPER", Vector2(24.0, 37.8), 0.72, Stage.GREEN_DARK, 700, 0.12)
		# the steel bar top's lane up the middle
		poly([Vector2(Table.WIRE_X0, Table.WIRE_Y0 - 3.0), Vector2(Table.WIRE_X1, Table.WIRE_Y0 - 3.0), Vector2(Table.WIRE_X1, Table.WIRE_Y1), Vector2(Table.WIRE_X0, Table.WIRE_Y1)], Color("dde2e4"))
		text("LE ZINC", Vector2((Table.WIRE_X0 + Table.WIRE_X1) * 0.5, Table.WIRE_Y0 - 1.7), 0.75, Stage.GREEN_DARK, 800, 0.12)
		# shot lanes painted in soft colours
		poly([Vector2(0.0, 36.0), Vector2(Table.ORBIT_X, 36.0), Vector2(Table.ORBIT_X, 96.0), Vector2(0.0, 98.5)], Color("efe1c2"))
		poly([Vector2(Table.RAMP_X0, 60.5), Vector2(Table.RAMP_X1, 60.5), Vector2(Table.RAMP_X1, 83.0), Vector2(Table.RAMP_X0, 83.0)], Color("cfe3d8"))
		text("TICKET", Vector2(2.3, 84.0), 0.9, Color("b07a3c"), 800, 0.1)
		text("LE", Vector2(9.25, 68.1), 0.8, Stage.GREEN_DARK, 800, 0.1)
		text("COMPTOIR", Vector2(9.25, 66.9), 0.8, Stage.GREEN_DARK, 800, 0.05)
		text("LA CAISSE", Vector2(37.2, 89.6), 1.0, Stage.RED, 800, 0.1)
		text("CROISSANTS", Vector2(38.6, 76.4), 0.9, Color("b07a3c"), 800, 0.1)
		text("COMMANDES", Vector2(24.0, 30.2), 0.9, Stage.RED, 800, 0.2)
		text("BONUS", Vector2(24.0, 49.6), 0.8, Stage.GREEN_DARK, 800, 0.2)
		text("KICKBACK", Vector2(2.3, 17.9), 0.5, Color("b07a3c"), 800, 0.0)
		# shooter lane
		poly([Vector2(Table.PLAY_W, 0), Vector2(W, 0), Vector2(W, 102), Vector2(Table.PLAY_W, 102)], Color("efe6d2"))

	## A generated board's art, in Le Zinc's style: tiles at the foot, the terrace under the
	## cups, the awning over the top lanes, the board's name on a café table, painted shot lanes.
	func _draw_gen() -> void:
		var W := Table.W
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, Table.L) * px), Stage.CREAM)
		var tile := 3.0
		for gx in int(W / tile) + 1:
			for gy in 12:
				if (gx + gy) % 2 == 0:
					var x0 := gx * tile
					var y0 := gy * tile
					poly([Vector2(x0, y0), Vector2(x0 + tile, y0), Vector2(x0 + tile, y0 + tile), Vector2(x0, y0 + tile)], Color("ede4d0"))
		# painted floor lanes (a board drawn by hand)
		for band in spec.get("paint", []):
			var line := PackedVector2Array()
			for q in band.pts:
				line.append(P(q[0], q[1]))
			draw_polyline(line, Color(band.color), float(band.w) * px, true)
		var cups := []
		for b in spec.get("bumpers", []):
			cups.append(Vector2(b[0], b[1]))
		if not cups.is_empty():
			var mid := Vector2.ZERO
			for c in cups:
				mid += c
			mid /= cups.size()
			var terr := []
			for i in 40:
				var a := TAU * i / 40.0
				terr.append(mid + Vector2(cos(a) * 13.0, sin(a) * 10.5))
			poly(terr, Color("dfe9df"))
			for c in cups:
				disc(c, 4.6, Color("cfe0d3"))
		var y_awn: float = spec.lanes.y1 - 1.5 if spec.has("lanes") else 114.5
		for i in 18:
			if i % 2 == 1:
				continue
			var x0 := i * 3.0
			poly([Vector2(x0, y_awn), Vector2(x0 + 3.0, y_awn), Vector2(x0 + 3.0, 129.0), Vector2(x0, 129.0)], Color("e9a08f"))
		for i in 18:
			disc(Vector2(1.5 + i * 3.0, y_awn), 1.5, Color("e9a08f") if i % 2 == 0 else Stage.CREAM)
		# the orbit lanes
		for o in spec.get("orbits", []):
			var gx: float = o.guide_x
			if o.side == "left":
				poly([Vector2(0.0, o.y0 - 2.0), Vector2(gx, o.y0 - 2.0), Vector2(gx, o.y1), Vector2(0.0, o.y1 + 3.0)], Color("efe1c2"))
				text(o.get("name", "TICKET"), Vector2(gx * 0.5, o.y0 + 14.0), 0.85, Color("b07a3c"), 800, 0.1)
			else:
				poly([Vector2(gx, o.y0 - 2.0), Vector2(Table.PLAY_W, o.y0 - 2.0), Vector2(Table.PLAY_W, o.y1 + 3.0), Vector2(gx, o.y1)], Color("efe1c2"))
				text(o.get("name", "POURBOIRE"), Vector2((gx + Table.PLAY_W) * 0.5, o.y0 + 14.0), 0.62, Color("b07a3c"), 800, 0.0)
		# the ramp mouths, painted along the shot
		var names := ["NOISETTE", "ALLONGÉ"]
		var ramps: Array = spec.get("ramps", [])
		for i in ramps.size():
			if ramps[i].get("fed", false):
				continue
			var c := Vector2(ramps[i].mouth[0], ramps[i].mouth[1])
			var d := Vector2(ramps[i].dir[0], ramps[i].dir[1]).normalized()
			var p := d.orthogonal()
			var hw: float = ramps[i].half
			var a0 := c - d * 7.0
			var a1 := c + d * 5.0
			poly([a0 - p * hw, a0 + p * hw, a1 + p * hw, a1 - p * hw], Color("cfe3d8") if i == 0 else Color("dde2e4"))
			if spec.get("labels", true):
				text(ramps[i].get("name", names[i % 2]), c - d * 3.2, 0.72, Stage.GREEN_DARK, 800, 0.05)
		# the shot lines: an arrow painted in front of each shot of the fan (like a 90s table's)
		for ar in spec.get("arrows", []):
			var ap := Vector2(ar.p[0], ar.p[1])
			var ad := Vector2.from_angle(deg_to_rad(float(ar.deg)))
			var an := ad.orthogonal()
			poly([ap + ad * 2.4, ap - ad * 1.2 + an * 1.3, ap - ad * 0.4, ap - ad * 1.2 - an * 1.3], Color("e98a5a"))
			if ar.text != "":
				text(ar.text, ap - ad * 2.6, 0.5, Color("b07a3c"), 800, 0.0)
		if spec.has("scoop") and spec.get("labels", true):
			var sp := Vector2(spec.scoop.p[0], spec.scoop.p[1])
			var crated := false
			for d in spec.get("digital", []):
				crated = crated or d.kind == "crates"
			text("LA CAVE" if crated else "LA CAISSE", sp + Vector2(0, 4.4 if crated else 2.8), 0.85, Stage.RED, 800, 0.1)
		# a marble café table with the board's name
		var name: String = spec.get("name", "")
		var tc := Vector2(24.0, 40.0)
		disc(tc, 6.0, Color("d9d3c4"))
		disc(tc, 5.65, Stage.PAPER)
		var words := name.to_upper().split(" ")
		if words.size() >= 2:
			text(words[0], tc + Vector2(0, 2.3), 1.0, Stage.GREEN_DARK, 800, 0.2)
			text(" ".join(words.slice(1)), tc + Vector2(0, -0.4), 1.75, Stage.GREEN, 900, 0.12)
		else:
			text(name.to_upper(), tc, 1.75, Stage.GREEN, 900, 0.12)
		text("CAFÉ · BAR · FLIPPER", tc + Vector2(0, -3.3), 0.52, Stage.GREEN_DARK, 700, 0.08)
		text("BONUS", Vector2(24.0, 29.0), 0.8, Stage.GREEN_DARK, 800, 0.2)
		if spec.get("labels", true):
			text("KICKBACK", Vector2(2.3, 17.9), 0.5, Color("b07a3c"), 800, 0.0)
		poly([Vector2(Table.PLAY_W, 0), Vector2(W, 0), Vector2(W, 102), Vector2(Table.PLAY_W, 102)], Color("efe6d2"))
