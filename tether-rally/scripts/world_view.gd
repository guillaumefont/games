# The 3D view. Builds the track meshes from TrackData and mirrors the race state
# (cars, tethers, spinning towers, posts, gems, effects) every frame.
# World mapping: prototype (x, y) with height h -> Vector3(x, h, y) * U.
extends Node3D

const TrackData = preload("res://scripts/track.gd")
const Themes = preload("res://scripts/themes.gd")
const Race = preload("res://scripts/race.gd")
const TrackObjects = preload("res://scripts/track_objects.gd")
const Premium = preload("res://scripts/premium.gd")
# "Premium low-poly" look (scripts/premium.gd): curated palettes, gradient-shaded props,
# soft rim light, swaying trees, sparkling snow. On by default on this preview branch.
static var premium := true

const U := 0.01
# Model detail. 1 = the game (light enough for phones). 2 = artwork renders
# (tools/gen_loading_art.gd): rounded, bevelled car and tower parts and twice the facets
# on every round shape, same shapes and sizes.
static var detail := 1
const HW := TrackData.HW
const GAP := TrackData.GAP
const ROAD_Y := 1.0          # road surface lift above ground, world units
const KERB_W := 16.0
const RAIL_W := 12.0
const RAIL_H := 26.0
const TOWER_H := 90.0
const RAMP_LEN := 130.0
const RAMP_H := 28.0
const FOV := 40.0
const PITCH := deg_to_rad(68.0)   # fairly top-down so lines through bends are easy to judge

const COL_INFIELD := Color("#c9d6e0")   # snow
const COL_CHALK := Color("#ece6d8")
const COL_KERB := Color("#d4452f")     # obstacle posts
const BANK_OUT := 70.0    # the bank's outer slope, rolling down into the ground
const BANK_RELIEF := 0.25 # how much the outer slope's tilt shows in its lighting
const BANK_FACE_TOP := 0.3  # bank colour left at the top of the inner face (rest is ground)
const COL_DECK := Color("#7a5a3a")
const COL_DECK_LIGHT := Color("#a07a50")
const COL_POST := Color("#f2b134")
const COL_TOWER := Color("#2a2f36")
const COL_ICE := Color("#bfe6f5")
const COL_ROPE := Color("#c9a66b")
const COL_GEM := Color("#7fe3d0")

var track: TrackData
var th: Dictionary = Themes.get_theme("snow")   # the look of the current track
var theme_override := ""   # forces a theme (previews); otherwise the track's own
var env: Environment
var static_root: Node3D
var dyn_root: Node3D
var camera: Camera3D
var light: DirectionalLight3D

var tower_nodes := {}      # anchor (curve) index -> {spinner, rings: [MeshInstance3D, MeshInstance3D]}
var boost_mat: StandardMaterial3D   # the boost strips' chevrons (their glow pulses)
var rotor_h := PackedFloat32Array()  # rotor height of each curve (world units)
var car_nodes: Array = []  # per car: {root, body, tether, marker}
var ghost_node: Node3D
var gold_node: Node3D   # the Gold medal ghost (scripts/gold_ghosts.gd), beside the player's own
var ideal_node: MeshInstance3D   # the ideal line: the Gold lap drawn on the road (one run)
const COL_GOLD_GHOST := Color("#f2c84a")
var post_nodes: Array = []
var gem_nodes: Array = []

# effects
var parts: Array = []      # {p: Vector3, v: Vector3, life, col}
const SPARK_MAX := 240
var spark_pool: Array = []
var spark_mats := {}
var skid_mm: MultiMeshInstance3D
var skid_mat: ShaderMaterial
var skid_next := 0
var skid_count := 0
const SKID_MAX := 2400
var fx_time := 0.0
var shake := 0.0

# camera state (world units, prototype space)
var cam_t := Vector3.ZERO     # target (x, h, y)
var cam_aim := Vector3.ZERO   # where the view is heading, smoothed (see follow_step)
var cam_vis := 1450.0         # visible height in world units
var menu_cover_px := 0.0      # screen pixels on the left hidden by the menu panel
var _vert_mat: StandardMaterial3D
var grade_tex: GradientTexture1D

# Light and colour grade (_apply_light). The sun sits lower than straight overhead so
# trees, towers and cars throw longer shadows that show the land's shape.
const SUN_PITCH := -42.0
const SUN_YAW := -35.0
const PREMIUM_SUN_PITCH := -33.0
const SUN_ENERGY := 1.45
const AMBIENT_ENERGY := 0.48
const SKY_TINT := 0.4       # how far the ambient leans from the world colour to its sky
const EXPOSURE := 1.0
const GRADE_SAT := 1.18
const GRADE_CONTRAST := 1.1
const AMBIENT_ENERGY_COMPAT := 0.62
const GRADE_SAT_COMPAT := 1.05
const GRADE_SHADE := 0.10   # how much the shadows lean to the world's "shade" colour
const GRADE_GLINT := 0.6    # how much the highlights lean to its "glint" colour

func _ready() -> void:
	if "--look=classic" in OS.get_cmdline_user_args():
		premium = false
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.5
	camera.far = 400.0
	add_child(camera)
	camera.current = true

	light = DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(SUN_PITCH), deg_to_rad(SUN_YAW), 0)
	light.light_energy = SUN_ENERGY
	light.light_color = Color("#fff3e4")
	light.shadow_enabled = true
	if premium:
		# a lower, warmer sun: longer shadows that model the land and the props
		light.rotation = Vector3(deg_to_rad(PREMIUM_SUN_PITCH), deg_to_rad(SUN_YAW), 0)
		light.shadow_blur = 1.6
	# one shadow map, not cascades: the camera looks almost straight down, so all the ground
	# it sees is at about the same distance and splits would only spend pixels on empty air
	light.directional_shadow_max_distance = 60.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(light)

	env = Environment.new()
	# Warm sun, cool sky light: the ambient (all a shadow gets) leans to the world's sky
	# colour and is dimmer, the sun is brighter, so lit and shaded sides part clearly.
	# The grade is set on once here and only its colours change per world (_apply_light):
	# switching adjustments or other modes on later would pick other shader versions
	# mid-game (the "finish line stutter").
	env.background_mode = Environment.BG_COLOR
	env.background_color = COL_INFIELD.darkened(0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# the browser's Compatibility renderer already draws darker and harder than the phones'
	# Mobile one: it keeps the old ambient and no extra contrast, or the road goes black
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	env.ambient_light_energy = AMBIENT_ENERGY_COMPAT if compat else AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if proto_cc else Environment.TONE_MAPPER_FILMIC   # set once: a later switch recompiles shaders
	env.tonemap_exposure = EXPOSURE
	# colour grade per world: tinted shadows, warm highlights, a little more saturation
	env.adjustment_enabled = true
	env.adjustment_saturation = GRADE_SAT_COMPAT if compat else GRADE_SAT
	env.adjustment_contrast = 1.0 if compat else GRADE_CONTRAST
	grade_tex = GradientTexture1D.new()
	grade_tex.width = 128
	grade_tex.gradient = Gradient.new()
	env.adjustment_color_correction = grade_tex
	# fog stays switched on with zero density: only the low cinematic shots thicken it
	# (_cine_fog). Turning fog on or off picks other shader versions for every material, so
	# flipping it at the finish compiled them all mid-race: the finish line stutter.
	env.fog_enabled = true
	env.fog_density = 0.0
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = not proto_cc      # soft bloom on the emissive rotors and gems
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.3  # high enough that sunlit snow does not bloom
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_vert_mat = StandardMaterial3D.new()
	_vert_mat.vertex_color_use_as_albedo = true
	_vert_mat.roughness = 0.92
	_vert_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	static_root = Node3D.new()
	add_child(static_root)
	dyn_root = Node3D.new()
	add_child(dyn_root)

static func w3(p: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(p.x * U, h * U, p.y * U)

static func mat(c: Color, unshaded := false, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func box(size: Vector3, c: Color, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if detail > 1 or premium:
		mi.mesh = bevel_box(size, mat(c))
		mi.position = pos * U
		return mi
	var bm := BoxMesh.new()
	bm.size = size * U
	bm.material = mat(c)
	mi.mesh = bm
	mi.position = pos * U
	return mi

static func cyl(r: float, h: float, c: Color, pos := Vector3.ZERO, r_bottom := -1.0, segs := 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * U
	cm.bottom_radius = (r if r_bottom < 0.0 else r_bottom) * U
	cm.height = h * U
	cm.radial_segments = segs * 3 if detail > 1 and segs != 4 else segs
	cm.rings = 1
	cm.material = mat(c)
	mi.mesh = cm
	mi.position = pos * U
	return mi

# ---------------------------------------------------------------- track build
func build(tr: TrackData) -> void:
	for step in build_steps(tr):
		step.call()

# The build cut into a few steps so a loading screen can draw its bar between them.
func build_steps(tr: TrackData) -> Array:
	return [func(): _clear(tr), _build_ground, func(): _build_road(); _build_drifts(); _build_underpasses(), _build_scenery,
		func(): _build_jumps(); _build_boosts(); _build_start(); _build_towers(),
		func(): _build_posts(); _build_gems(); _build_fx(); _build_weather(); _ao_commit()]

func _clear(tr: TrackData) -> void:
	track = tr
	var th_name := theme_override if theme_override != "" else String(tr.def.get("theme", "snow"))
	th = Themes.get_theme(th_name)
	if premium:
		th = Premium.restyle(th_name, th)
	if proto_cc:
		th = cc_soften(th)
	_apply_light()
	for ch in static_root.get_children():
		ch.queue_free()
	for ch in dyn_root.get_children():
		ch.queue_free()
	tower_nodes.clear()
	if proto_gi:
		var gcol: Color = th["ground"]
		var m := maxf(gcol.r, maxf(gcol.g, gcol.b))
		var hue := Color(gcol.r / m, gcol.g / m, gcol.b / m)
		gi_bounce = Color(0.8, 0.8, 0.82).lerp(Color(hue.r, hue.g, hue.b) * 0.92, 0.45)
		Premium.gi_bounce = gi_bounce
		gi_road = Color(0.78, 0.77, 0.76)
		Premium.gi_on = 1.0
	_gi_occ.clear()
	_gi_rec = false
	boost_mat = null
	car_nodes.clear()
	post_nodes.clear()
	gem_nodes.clear()
	ghost_node = null
	gold_node = null
	ideal_node = null
	parts.clear()

# The world's sky light, sun and colour grade (theme keys "sky", "shade", "glint").
# the clean look: every world colour a little paler and less saturated, the road plain
static func cc_soften(t: Dictionary) -> Dictionary:
	var o := t.duplicate(true)
	var soft := func(c: Color, ks: float, kv: float) -> Color:
		return Color.from_hsv(c.h, c.s * ks, kv + c.v * (1.0 - kv), c.a)
	for key in o.keys():
		var v = o[key]
		if v is Color and not (key in ["gap_mid", "sun", "ambient"]):
			o[key] = soft.call(v, 0.8, 0.1)
		elif v is Array:
			for i in (v as Array).size():
				if v[i] is Color:
					v[i] = soft.call(v[i], 0.8, 0.1)
	# few flat colours with clear steps between them: a dark plain lane, a pale run-off
	# band beside it, the ground one even colour
	var road: Color = t["road"]
	var ground: Color = soft.call(t["ground"], 0.85, 0.12)
	o["road"] = Color.from_hsv(road.h, minf(road.s, 0.5) * 0.45, 0.36)
	if proto_cs:
		ground = Color.from_hsv(t["ground"].h, minf(1.0, t["ground"].s * 1.12), 0.06 + t["ground"].v * 0.98)
		o["road"] = Color.from_hsv(0.6, 0.06, 0.42)
	o["ground"] = ground
	o["ground_dots"] = ground
	o["verge"] = Color.from_hsv(ground.h, ground.s * 0.5, minf(1.0, ground.v * 1.12 + 0.08))
	o["bank_face"] = o["verge"]
	o["edge"] = o["verge"]
	o["runoff"] = { "snow": Color("#c3d3e2"), "forest": Color("#dcc79a"), "sand": Color("#cfa06c"), "rock": Color("#d6c49c") }.get(String(t.get("kit", "")), Color("#dcc79a"))
	if proto_cs:   # gravel traps: a warmer, slightly deeper gravel beige
		o["runoff"] = { "snow": Color("#d2dde8"), "forest": Color("#e2cc98"), "sand": Color("#e6c38c"), "rock": Color("#d9c59a") }.get(String(t.get("kit", "")), Color("#e2cc98"))
	o["verge"] = o["runoff"]
	o["bank_face"] = o["runoff"]
	o["bank_h"] = float(t["bank_h"]) * 0.15
	o["bank_jag"] = 0.0
	o["patch_amt"] = 0.0
	return o

func _apply_light() -> void:
	if proto_cc:
		# flat light: a high sun for short crisp shadows, an even near-white ambient, no
		# tone curve, bloom or extra contrast, so every surface shows its own flat colour
		light.light_energy = 0.55 * cc_gain()
		light.rotation = Vector3(deg_to_rad(-62.0), deg_to_rad(SUN_YAW), 0)
		light.shadow_opacity = 0.5
		light.shadow_blur = 0.0
		env.ambient_light_energy = 0.58 * cc_gain()
		env.adjustment_contrast = 1.0
		env.adjustment_saturation = 1.0
		env.glow_enabled = false
		env.background_color = th["ground"]
		env.ambient_light_color = Color(1, 1, 1)
		light.light_color = Color(1, 1, 1)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0), Color(1, 1, 1)])
		grade_tex.gradient = g
		if proto_cs:
			# a sunny afternoon: a lower, slightly warm sun for longer soft shadows, a cool sky fill,
			# a touch more colour. Same overall brightness (nothing gets darker).
			light.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(SUN_YAW), 0)
			light.light_color = Color("#fff6e8")
			light.light_energy = 0.6 * cc_gain()
			light.shadow_opacity = 0.42
			light.shadow_blur = 0.8
			env.ambient_light_color = Color("#f2f6ff")
			env.adjustment_saturation = 1.12
		return
	var amb: Color = th["ambient"]
	var sky: Color = th.get("sky", Color("#7fa6d6"))
	env.background_color = (th["ground"] as Color).darkened(0.1)
	# the ambient leans to the sky's colour (cool shadows); the road and its dashes are lit
	# by the ambient alone (their winding), so its brightness is tuned with them in mind
	env.ambient_light_color = amb.lerp(sky, SKY_TINT)
	light.light_color = th["sun"]
	grade_tex.gradient = grade_curve(th.get("shade", Color(0.2, 0.25, 0.35)), th.get("glint", Color(1, 0.95, 0.88)))

# The colour grade as a per-channel curve (the Environment's colour correction reads each of
# red, green and blue through it): the darks lean towards `shade`, the highlights towards
# `glint`, the middle stays neutral.
static func grade_curve(shade: Color, glint: Color) -> Gradient:
	var g := Gradient.new()
	var lo := Color(0.0, 0.0, 0.0).lerp(shade, GRADE_SHADE * 0.6)
	var dark := Color(0.22, 0.22, 0.22).lerp(shade, GRADE_SHADE)
	var mid := Color(0.5, 0.5, 0.5)
	var hi := Color(0.82, 0.82, 0.82).lerp(glint * 0.82, GRADE_GLINT)
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 0.82, 1.0])
	g.colors = PackedColorArray([lo, dark, mid, hi, Color(1, 1, 1).lerp(glint, GRADE_GLINT * 0.5)])
	return g

func _build_ground() -> void:
	_build_relief()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 base_col : source_color;
uniform vec3 dot_col : source_color;
uniform vec3 far_col : source_color;
uniform vec3 near_col : source_color;
uniform sampler2D ao_tex : filter_linear, repeat_disable;
uniform vec4 ao_rect;   // world xz of the AO map's corner, then its size
uniform vec3 ao_col : source_color;
uniform float fancy = 0.0;   // premium look: sun glints in the snow (no per-pixel noise: phones)
uniform float glints = 0.0;
uniform float clean = 0.0;
uniform float mown = 0.0;   // circuit look: mown stripes in the grass
uniform sampler2D gi_tex : source_color, filter_linear, repeat_disable;
uniform vec4 gi_rect;
uniform float gi_on = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float relief = 0.0;   // baked GI: the land's rolls lit by the sun and the sky, hollows a touch shaded
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float stripes(vec2 p) {
	float e = dot(p, vec2(0.7071, 0.7071)) / 2.2;
	float fw = fwidth(e);
	float f = fract(e);
	return smoothstep(0.5 - fw, 0.5 + fw, f) * (1.0 - smoothstep(1.0 - fw, 1.0, f));
}
void fragment() {
	// soft wind-blown drifts plus a faint sparkle
	float n = vnoise(wp.xz * 0.35) * 0.65 + vnoise(wp.xz * 1.3) * 0.35;
	float d = smoothstep(0.4, 0.8, n) + step(0.985, hash(floor(wp.xz * 9.0))) * 0.25;
	// soft gradient: lighter towards the bottom-centre of the screen, darker at the far edge
	vec2 uv = SCREEN_UV;
	float v = clamp(uv.y * 0.9 + 0.1, 0.0, 1.0);
	vec3 grad = mix(far_col, near_col, v);
	float vig = smoothstep(0.95, 0.25, length((uv - vec2(0.5, 0.62)) * vec2(1.0, 1.25)));
	vec3 c = mix(base_col * 0.72, grad, 0.35 + 0.65 * vig);
	// relief: hollows a little shaded, tops a touch brighter (level ground, height 0,
	// stays exactly as the road shader's bank slope draws it)
	c *= 1.0 + clamp(wp.y * 0.12, -0.26, 0.08);
	c = mix(c, c + (dot_col - base_col), d);
	vec3 gnw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (clean > 0.0) {   // clean look: one flat colour, lit as level ground whatever its slope
		c = base_col;
		if (relief > 0.0) {
			float lit = clamp(dot(gnw, sun_dir), 0.0, 1.0) / max(sun_dir.y, 0.05);
			float sky = 0.5 + 0.5 * gnw.y;
			c *= mix(1.0, clamp(lit * 0.7 + sky * 0.3 + 0.04, 0.8, 1.22), relief) * mix(1.0, COLOR.r, relief * 0.35);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		c *= 1.0 + mown * (stripes(wp.xz) * 0.16 - 0.07);
	}
	// baked ambient occlusion: the floor of hollows (vertex colour) and the ground right
	// under trees, rocks, huts and towers (ao_tex), darkened towards the world's shade
	float ao = COLOR.r * texture(ao_tex, (wp.xz - ao_rect.xy) / ao_rect.zw).r;
	ALBEDO = c * mix(ao_col, vec3(1.0), clean > 0.0 ? 1.0 : ao);
	if (gi_on > 0.0) {
		ALBEDO *= texture(gi_tex, (wp.xz - gi_rect.xy) / gi_rect.zw).rgb;
	}
	ROUGHNESS = 1.0;
	if (clean > 0.0) { SPECULAR = 0.0; }
	if (fancy > 0.0) {
		// glints: a few snow crystals catch the sun and twinkle as the view moves
		vec2 cell = floor(wp.xz * 12.0);
		float hs = hash(cell);
		float tw = step(0.992, hs) * pow(max(0.0, sin(TIME * 1.7 + hs * 517.0 + dot(CAMERA_POSITION_WORLD.xz, vec2(2.3, 1.7)))), 6.0);
		vec2 f = fract(wp.xz * 12.0) - 0.5;
		tw *= smoothstep(0.3, 0.0, length(f));
		EMISSION = vec3(1.0, 0.97, 0.9) * tw * 2.2 * glints * ao;
	}
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var gc: Color = th["ground"]
	sm.set_shader_parameter("base_col", gc)
	sm.set_shader_parameter("dot_col", th["ground_dots"])
	sm.set_shader_parameter("far_col", gc.darkened(0.25))
	sm.set_shader_parameter("near_col", gc.lightened(0.12))
	sm.set_shader_parameter("fancy", 1.0 if premium and th.has("rim") else 0.0)
	sm.set_shader_parameter("clean", 1.0 if proto_cc else 0.0)
	sm.set_shader_parameter("mown", cs_mown())
	if proto_gi:
		sm.set_shader_parameter("relief", 0.65)
		sm.set_shader_parameter("sun_dir", light.transform.basis.z.normalized())
	sm.set_shader_parameter("glints", 1.0 if th["weather"] == "snow" and quality >= 2 else 0.0)
	_ao_begin(sm)
	var mi := MeshInstance3D.new()
	mi.mesh = _relief_mesh()
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(mi)

# ---------------------------------------------------------------- landscape relief
# The land around the track is not flat: gentle rolls everywhere, plus scattered
# hollows and mounds, some shallow, some deep. Purely visual. Everything is derived
# from the track data (road path, towers, start), so new layouts get their own relief:
# the ground stays level (height 0) under the road and its banks and round each tower's
# foot, then the relief grows in quickly over TER_RAMP, so the banks' outer slope still
# meets level ground exactly as before. Extra hollows and mounds are scattered right
# beside the road (between hairpins, inside loops). Far out it levels off again.
const TER_MARGIN := 2400.0   # relief reaches this far past the track bounds
const TER_FLAT := 8.0        # extra level ground past the foot of the bank
const TER_RAMP := 170.0      # distance over which the relief grows to full height
const TER_EDGE := 500.0      # fade back to level ground at the outer border
const TER_COARSE := 40.0     # cell of the distance-to-track field
const TER_LIGHT := 1.7       # slope exaggeration in the lighting
var _ter_org := Vector2.ZERO # prototype-space corner of the height grid
var _ter_cell := 50.0
var _ter_w := 0              # vertices per row
var _ter_h := 0              # rows
var _ter := PackedFloat32Array()   # height (world units) per grid vertex
var _ter_d := PackedFloat32Array() # how far each grid vertex is past the level zone (road, towers)

# Ground height at a prototype-space point (0 off the relief grid).
func ground_h(p: Vector2) -> float:
	if _ter_w < 2:
		return 0.0
	var fx := (p.x - _ter_org.x) / _ter_cell
	var fy := (p.y - _ter_org.y) / _ter_cell
	if fx < 0.0 or fy < 0.0 or fx >= _ter_w - 1 or fy >= _ter_h - 1:
		return 0.0
	var ix := int(fx); var iy := int(fy)
	var tx := fx - ix; var ty := fy - iy
	var k := iy * _ter_w + ix
	return lerpf(lerpf(_ter[k], _ter[k + 1], tx), lerpf(_ter[k + _ter_w], _ter[k + _ter_w + 1], tx), ty)

# Lowest ground under a square footprint (a hut sits into the slope, never floats).
func ground_low(p: Vector2, r: float) -> float:
	var h := ground_h(p)
	for o in [Vector2(r, r), Vector2(-r, r), Vector2(r, -r), Vector2(-r, -r)]:
		h = minf(h, ground_h(p + o))
	return h

func _build_relief() -> void:
	var R := track.bounds.grow(TER_MARGIN)
	# Low graphics: a coarser grid (about a fifth of the triangles)
	_ter_cell = [100.0, 65.0, 50.0][quality]
	_ter_org = R.position
	_ter_w = ceili(R.size.x / _ter_cell) + 1
	_ter_h = ceili(R.size.y / _ter_cell) + 1
	# 1. how far each spot is past the zones that must stay level
	var far := TER_FLAT + TER_RAMP
	var cw := ceili(R.size.x / TER_COARSE) + 2
	var ch := ceili(R.size.y / TER_COARSE) + 2
	var dist := PackedFloat32Array()
	dist.resize(cw * ch)
	dist.fill(far)
	var stamp := func(p: Vector2, r: float) -> void:
		var reach := r + far
		var x0 := maxi(0, floori((p.x - reach - R.position.x) / TER_COARSE))
		var x1 := mini(cw - 1, ceili((p.x + reach - R.position.x) / TER_COARSE))
		var y0 := maxi(0, floori((p.y - reach - R.position.y) / TER_COARSE))
		var y1 := mini(ch - 1, ceili((p.y + reach - R.position.y) / TER_COARSE))
		for gy in range(y0, y1 + 1):
			var row := gy * cw
			var dy := R.position.y + gy * TER_COARSE - p.y
			for gx in range(x0, x1 + 1):
				var dx := R.position.x + gx * TER_COARSE - p.x
				var d := sqrt(dx * dx + dy * dy) - r
				if d < dist[row + gx]:
					dist[row + gx] = d
	var road_r := HW + KERB_W + RAIL_W + BANK_OUT * (2.3 if proto_cc else 1.0) + 6.0   # the foot of the bank
	var s := 0.0
	while s < track.L:
		stamp.call(track.point_at(s)["pos"], road_r)
		s += 40.0
	for a in track.anchors:
		stamp.call(a.pos, 90.0)   # the tower's foot
	# 2. the relief itself: rolling noise whose strength wanders, plus hollows and mounds
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(track.def.get("name", ""))) + 31
	var roll := FastNoiseLite.new()
	roll.seed = rng.randi()
	roll.frequency = 1.0 / 1100.0
	roll.fractal_octaves = 3
	var calm := FastNoiseLite.new()
	calm.seed = rng.randi()
	calm.frequency = 1.0 / 2600.0
	calm.fractal_type = FastNoiseLite.FRACTAL_NONE
	var relief: float = th.get("relief", 1.0)
	_ter = PackedFloat32Array()
	_ter.resize(_ter_w * _ter_h)
	_ter_d = PackedFloat32Array()
	_ter_d.resize(_ter_w * _ter_h)
	for gy in _ter_h:
		for gx in _ter_w:
			var x := R.position.x + gx * _ter_cell
			var y := R.position.y + gy * _ter_cell
			var amp := lerpf(15.0, 110.0, smoothstep(-0.35, 0.45, calm.get_noise_2d(x, y)))
			_ter[gy * _ter_w + gx] = roll.get_noise_2d(x, y) * amp
	# hollows (a bit more often) and mounds: mostly shallow, about a third deep
	var blobs: Array = []   # [centre, radius, height, deep]
	var n_blobs := int(R.get_area() / (650.0 * 650.0))
	for k in n_blobs:
		var c := Vector2(R.position.x + rng.randf() * R.size.x, R.position.y + rng.randf() * R.size.y)
		var deep := rng.randf() < 0.35
		var r := rng.randf_range(260.0, 620.0) if deep else rng.randf_range(150.0, 420.0)
		var h := rng.randf_range(120.0, 260.0) if deep else rng.randf_range(25.0, 70.0)
		if rng.randf() < 0.6:
			h = -h
		blobs.append([c, r, h, deep])
	# more of them close to the road: beside every bend and between the hairpins
	var n_near := int(track.L / 320.0)
	for k in n_near:
		var q := track.point_at(rng.randf() * track.L)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var r := rng.randf_range(110.0, 300.0)
		var c: Vector2 = q["pos"] + TrackData.perp(q["dir"]) * side * (road_r + rng.randf_range(0.4, 1.2) * r)
		var deep := rng.randf() < 0.45
		var h := rng.randf_range(70.0, 180.0) if deep else rng.randf_range(20.0, 60.0)
		if rng.randf() < 0.55:
			h = -h
		blobs.append([c, r, h, deep])
	for bl in blobs:
		var c: Vector2 = bl[0]; var r: float = bl[1]; var h: float = bl[2]; var deep: bool = bl[3]
		var x0 := maxi(0, floori((c.x - r - R.position.x) / _ter_cell))
		var x1 := mini(_ter_w - 1, ceili((c.x + r - R.position.x) / _ter_cell))
		var y0 := maxi(0, floori((c.y - r - R.position.y) / _ter_cell))
		var y1 := mini(_ter_h - 1, ceili((c.y + r - R.position.y) / _ter_cell))
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var t := Vector2(R.position.x + gx * _ter_cell, R.position.y + gy * _ter_cell).distance_to(c) / r
				if t < 1.0:
					# deep ones are bowls with steeper sides, shallow ones soft swells
					var f := smoothstep(1.0, 0.15, t) if deep else (1.0 - t * t) * (1.0 - t * t)
					_ter[gy * _ter_w + gx] += h * f
	# 3. level near the track and at the outer border
	for gy in _ter_h:
		var y := gy * _ter_cell
		for gx in _ter_w:
			var x := gx * _ter_cell
			var fx := x / TER_COARSE; var fy := y / TER_COARSE
			var ix := mini(int(fx), cw - 2); var iy := mini(int(fy), ch - 2)
			var tx := fx - ix; var ty := fy - iy
			var k := iy * cw + ix
			var d := lerpf(lerpf(dist[k], dist[k + 1], tx), lerpf(dist[k + cw], dist[k + cw + 1], tx), ty)
			var m := smoothstep(TER_FLAT, TER_FLAT + TER_RAMP, d)
			var edge := minf(minf(x, R.size.x - x), minf(y, R.size.y - y))
			m *= smoothstep(0.0, TER_EDGE, edge)
			_ter[gy * _ter_w + gx] *= m * relief
			_ter_d[gy * _ter_w + gx] = d
	if proto_land:
		_land_knolls(R, rng, road_r, relief)

# Landscape detail (Guillaume, 2026-12-26, on the baked GI: "I want more landscape detail to really
# feel it"): low knolls and dips right beside the road, inside the bends and between the hairpins,
# where the race camera looks. The main relief only grows in TER_RAMP past the bank, so that land
# was flat; these rise much sooner (KNOLL_RAMP) and are small enough to stay out of the way.
const KNOLL_RAMP := 45.0
func _land_knolls(R: Rect2, rng: RandomNumberGenerator, road_r: float, relief: float) -> void:
	var kr := RandomNumberGenerator.new()
	kr.seed = rng.seed + 5
	var n := int(track.L / 150.0)
	for k in n:
		var q := track.point_at(kr.randf() * track.L)
		var side := 1.0 if kr.randf() < 0.5 else -1.0
		var r := kr.randf_range(80.0, 190.0)
		var c: Vector2 = q["pos"] + TrackData.perp(q["dir"]) * side * (road_r + 20.0 + kr.randf_range(0.5, 1.1) * r)
		var h := kr.randf_range(24.0, 60.0) * (r / 140.0)
		if kr.randf() < 0.25:
			h = -h * 0.6   # a few shallow dips among the knolls
		var x0 := maxi(0, floori((c.x - r - R.position.x) / _ter_cell))
		var x1 := mini(_ter_w - 1, ceili((c.x + r - R.position.x) / _ter_cell))
		var y0 := maxi(0, floori((c.y - r - R.position.y) / _ter_cell))
		var y1 := mini(_ter_h - 1, ceili((c.y + r - R.position.y) / _ter_cell))
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var i := gy * _ter_w + gx
				var t := Vector2(R.position.x + gx * _ter_cell, R.position.y + gy * _ter_cell).distance_to(c) / r
				if t < 1.0:
					var f := (1.0 - t * t) * (1.0 - t * t)
					_ter[i] += h * f * relief * smoothstep(TER_FLAT, TER_FLAT + KNOLL_RAMP, _ter_d[i])

# The relief grid plus a level apron reaching far past it on every side.
func _relief_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(_ter_w * _ter_h)
	nrms.resize(_ter_w * _ter_h)
	for gy in _ter_h:
		for gx in _ter_w:
			var k := gy * _ter_w + gx
			verts[k] = Vector3(_ter_org.x + gx * _ter_cell, _ter[k], _ter_org.y + gy * _ter_cell) * U
			var hx := _ter[k + 1 if gx + 1 < _ter_w else k] - _ter[k - 1 if gx > 0 else k]
			var hy := _ter[k + _ter_w if gy + 1 < _ter_h else k] - _ter[k - _ter_w if gy > 0 else k]
			# slopes lit a little steeper than they are, so the relief reads from the
			# high camera
			nrms[k] = Vector3(-hx * TER_LIGHT, 2.0 * _ter_cell, -hy * TER_LIGHT).normalized()
	# clockwise seen from above (Godot's front face)
	for gy in _ter_h - 1:
		for gx in _ter_w - 1:
			var k := gy * _ter_w + gx
			idx.append_array([k, k + 1, k + _ter_w, k + 1, k + _ter_w + 1, k + _ter_w])
	var apron := 9000.0
	var x0 := _ter_org.x; var y0 := _ter_org.y
	var x1 := _ter_org.x + (_ter_w - 1) * _ter_cell; var y1 := _ter_org.y + (_ter_h - 1) * _ter_cell
	for r in [[x0 - apron, y0 - apron, x1 + apron, y0], [x0 - apron, y1, x1 + apron, y1 + apron],
			[x0 - apron, y0, x0, y1], [x1, y0, x1 + apron, y1]]:
		var b := verts.size()
		verts.append_array([Vector3(r[0], 0, r[1]) * U, Vector3(r[2], 0, r[1]) * U, Vector3(r[0], 0, r[3]) * U, Vector3(r[2], 0, r[3]) * U])
		nrms.append_array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var cav := _cavity()
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(Color.WHITE)
	for k in cav.size():
		cols[k] = Color(cav[k], cav[k], cav[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

# ---------------------------------------------------------------- baked ambient occlusion
# The Mobile renderer has no SSAO, and the world is built at load, so its occlusion is
# baked then: a small greyscale map over the land, darkened round the foot of every tree,
# rock, hut and tower (contact shadow), plus the relief's own hollows as vertex colours.
# Everything is known once the track is built, so it costs one texture read per pixel.
const AO_CELL := 12.0       # world units per AO map pixel
const AO_STRENGTH := 0.55   # how dark full occlusion gets (towards the world's shade colour)
var _ao_vals := PackedFloat32Array()
var _ao_w := 0
var _ao_h := 0
var _ao_org := Vector2.ZERO
var _ao_mat: ShaderMaterial
var _ao_tex: ImageTexture

func _ao_begin(sm: ShaderMaterial) -> void:
	_ao_mat = sm
	var R := track.bounds.grow(TER_MARGIN)
	_ao_org = R.position
	_ao_w = ceili(R.size.x / AO_CELL) + 1
	_ao_h = ceili(R.size.y / AO_CELL) + 1
	_ao_vals = PackedFloat32Array()
	_ao_vals.resize(_ao_w * _ao_h)
	_ao_vals.fill(1.0)
	sm.set_shader_parameter("ao_col", ao_tint(th.get("shade", Color(0.2, 0.25, 0.35))))
	sm.set_shader_parameter("ao_rect", Vector4(R.position.x * U, R.position.y * U, _ao_w * AO_CELL * U, _ao_h * AO_CELL * U))
	# towers stand in the infield: a soft dark ring at each one's foot
	var seen := {}
	for a in track.anchors:
		if seen.has(a.home):
			continue
		seen[a.home] = true
		ao_stamp(a.pos, 95.0, 0.55)

# What full occlusion multiplies the ground by: darker, and leaning to the hue of the
# world's shade colour (bluish in the snow, plum in the dunes) rather than plain grey.
static func ao_tint(shade: Color) -> Color:
	var m := maxf(shade.r, maxf(shade.g, shade.b))
	var hue := Color(shade.r / m, shade.g / m, shade.b / m) if m > 0.0 else Color.WHITE
	var k := 1.0 - AO_STRENGTH
	return Color(k * lerpf(1.0, hue.r, 0.35), k * lerpf(1.0, hue.g, 0.35), k * lerpf(1.0, hue.b, 0.35))

# Darken the AO map round a point (prototype units): full strength `k` at the centre,
# fading out over radius `r`.
func ao_stamp(p: Vector2, r: float, k: float) -> void:
	if _ao_w == 0:
		return
	var x0 := maxi(0, floori((p.x - r - _ao_org.x) / AO_CELL))
	var x1 := mini(_ao_w - 1, ceili((p.x + r - _ao_org.x) / AO_CELL))
	var y0 := maxi(0, floori((p.y - r - _ao_org.y) / AO_CELL))
	var y1 := mini(_ao_h - 1, ceili((p.y + r - _ao_org.y) / AO_CELL))
	var inv := 1.0 / (r * r)
	for gy in range(y0, y1 + 1):
		var dy := _ao_org.y + (gy + 0.5) * AO_CELL - p.y
		var row := gy * _ao_w
		for gx in range(x0, x1 + 1):
			var dx := _ao_org.x + (gx + 0.5) * AO_CELL - p.x
			var t := (dx * dx + dy * dy) * inv
			if t < 1.0:
				var f := (1.0 - t) * (1.0 - t)
				_ao_vals[row + gx] *= 1.0 - k * f

# ---------------------------------------------------------------- baked GI
# Every prop is an occluder: a ball the size of its bounds, coloured with its average colour. Each one
# is stamped into the light map round its foot as the light it takes from the sky (a sphere's analytic
# occlusion of the ground, r^2 h / (d^2 + h^2)^1.5) and gives back as bounce (its own colour), so the
# ground under a tree turns a soft cool green and beside a red hut a little warm. The map multiplies the
# ground, the sand and the lane. Stamps are images blended natively (fast enough while loading).
const GI_CELL := 16.0
const GI_K := 1.3          # occlusion strength
const GI_MAX := 0.7       # darkest a stamp gets at its centre (alpha)
const GI_SKY := Color(0.66, 0.72, 0.84)   # light left under full occlusion: the cool sky fill
const GI_BLEED := 0.32     # how much of the occluder's own colour the shade takes
var _gi_rec := false
static var gi_bounce := Color(1, 1, 1)   # the ground's hue as it lights the lower faces (1 = none)
static var gi_road := Color(1, 1, 1)     # the same off the lane, for the cars
var _gi_occ: Array = []    # [Vector3 centre (prototype units), radius, Color]
var _gi_cols := {}         # mesh -> average colour
var _gi_stamps := {}
var _gi_tex: ImageTexture
var _gi_rect := Vector4.ZERO

func _gi_add_mesh(mesh: Mesh, xforms: Array) -> void:
	var ab := mesh.get_aabb()
	if not _gi_cols.has(mesh):
		var col := Color(0.5, 0.5, 0.5)
		if mesh is ArrayMesh and mesh.get_surface_count() > 0:
			var cs = (mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if cs is PackedColorArray and cs.size() > 0:
				var sum := Vector3.ZERO
				var step_ := maxi(1, cs.size() / 64)
				var n := 0
				for i in range(0, cs.size(), step_):
					sum += Vector3(cs[i].r, cs[i].g, cs[i].b)
					n += 1
				sum /= n
				col = Color(sum.x, sum.y, sum.z)
		_gi_cols[mesh] = col
	for xf: Transform3D in xforms:
		var c := xf * ab.get_center()
		var sz := xf.basis.get_scale() * ab.size
		var r := (sz.x + sz.z) * 0.25
		_gi_occ.append([c / U, maxf(r, sz.y * 0.3) / U, _gi_cols[mesh]])

func gi_occlude(p: Vector2, y: float, r: float, col: Color) -> void:
	if proto_gi:
		_gi_occ.append([Vector3(p.x, y, p.y), r, col])

func _gi_stamp(r: float, h: float, col: Color) -> Image:
	var rb := snappedf(r, 8.0)
	var hb := snappedf(h, 8.0)
	col = Color(snappedf(col.r, 0.125), snappedf(col.g, 0.125), snappedf(col.b, 0.125))   # fewer stamps to draw
	var key := "%d/%d/%s" % [rb, hb, col.to_html(false)]
	if _gi_stamps.has(key):
		return _gi_stamps[key]
	var hh := maxf(hb, rb * 0.6)
	# reach: where the occlusion falls to 1.5 %
	var reach := sqrt(pow(GI_K * rb * rb * hh / 0.015, 2.0 / 3.0) - hh * hh) if GI_K * rb * rb / (hh * hh) > 0.015 else rb
	var n := clampi(ceili(minf(reach, rb * 3.2 + hh) / GI_CELL), 1, 40)
	var sz := n * 2 + 1
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var m := maxf(col.r, maxf(col.g, col.b))
	var hue := Color(col.r / m, col.g / m, col.b / m) if m > 0.01 else Color.WHITE
	var tint := GI_SKY.lerp(Color(GI_SKY.r * hue.r, GI_SKY.g * hue.g, GI_SKY.b * hue.b).lightened(0.12), GI_BLEED)
	for y in sz:
		for x in sz:
			var d2 := (pow(x - n, 2.0) + pow(y - n, 2.0)) * GI_CELL * GI_CELL
			var occ := GI_K * rb * rb * hh / pow(d2 + hh * hh, 1.5)
			img.set_pixel(x, y, Color(tint, clampf(occ, 0.0, GI_MAX) * smoothstep(float(n), float(n) - 1.5, sqrt(d2) / GI_CELL)))
	_gi_stamps[key] = img
	return img

func _gi_commit() -> void:
	var R := track.bounds.grow(TER_MARGIN)
	var w := ceili(R.size.x / GI_CELL) + 1
	var h := ceili(R.size.y / GI_CELL) + 1
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	# the towers, the grandstand and the gantry posts are occluders too
	var seen := {}
	for a in track.anchors:
		if not seen.has(a.home):
			seen[a.home] = true
			_gi_occ.append([Vector3(a.pos.x, 45.0, a.pos.y), 38.0, th.get("tower", Color("#8a8f96"))])
	for o in _gi_occ:
		var c: Vector3 = o[0]
		var y := c.y - ground_h(Vector2(c.x, c.z))
		var st := _gi_stamp(float(o[1]), y, o[2])
		var n := (st.get_width() - 1) / 2
		var px := roundi((c.x - R.position.x) / GI_CELL) - n
		var py := roundi((c.z - R.position.y) / GI_CELL) - n
		img.blend_rect(st, Rect2i(0, 0, st.get_width(), st.get_height()), Vector2i(px, py))
	_gi_tex = ImageTexture.create_from_image(img)
	_gi_rect = Vector4(R.position.x * U, R.position.y * U, w * GI_CELL * U, h * GI_CELL * U)
	for m: ShaderMaterial in [_ao_mat, _road_m]:
		if m != null:
			m.set_shader_parameter("gi_tex", _gi_tex)
			m.set_shader_parameter("gi_rect", _gi_rect)
			m.set_shader_parameter("gi_on", 1.0)

func _ao_commit() -> void:
	if proto_gi:
		_gi_commit()
	if _ao_mat == null or _ao_w == 0:
		return
	var bytes := PackedByteArray()
	bytes.resize(_ao_vals.size())
	for k in _ao_vals.size():
		bytes[k] = int(clampf(_ao_vals[k], 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(_ao_w, _ao_h, false, Image.FORMAT_L8, bytes)
	_ao_tex = ImageTexture.create_from_image(img)
	_ao_mat.set_shader_parameter("ao_tex", _ao_tex)

# AO value (0 dark .. 1 open) at a prototype-space point, as the ground shader reads it.
func ao_at(p: Vector2) -> float:
	var gx := floori((p.x - _ao_org.x) / AO_CELL)
	var gy := floori((p.y - _ao_org.y) / AO_CELL)
	if _ao_w == 0 or gx < 0 or gy < 0 or gx >= _ao_w or gy >= _ao_h:
		return 1.0
	return _ao_vals[gy * _ao_w + gx]

# The relief's hollows: each grid vertex lower than its surroundings gets darker (0..1 per
# vertex, 1 = open). Compares the height with a blurred copy of the grid.
func _cavity() -> PackedFloat32Array:
	var n := _ter_w * _ter_h
	var out := PackedFloat32Array()
	out.resize(n)
	out.fill(1.0)
	if _ter_w < 3 or _ter_h < 3:
		return out
	var rad := maxi(1, int(round(220.0 / _ter_cell)))
	# separable box blur
	var tmp := PackedFloat32Array()
	tmp.resize(n)
	for gy in _ter_h:
		for gx in _ter_w:
			var sum := 0.0; var cnt := 0
			for o in range(-rad, rad + 1):
				var x := clampi(gx + o, 0, _ter_w - 1)
				sum += _ter[gy * _ter_w + x]; cnt += 1
			tmp[gy * _ter_w + gx] = sum / cnt
	for gy in _ter_h:
		for gx in _ter_w:
			var sum := 0.0; var cnt := 0
			for o in range(-rad, rad + 1):
				var y := clampi(gy + o, 0, _ter_h - 1)
				sum += tmp[y * _ter_w + gx]; cnt += 1
			var k := gy * _ter_w + gx
			var d := _ter[k] - sum / cnt   # negative in a hollow
			out[k] = clampf(1.0 + d / 120.0, 0.72, 1.0)
	return out

# Bake a soft darkening into a prop's vertex colours towards its foot (where it meets the
# ground), so trees, rocks and huts sit in the land instead of floating on it.
static func base_ao(mesh: ArrayMesh, reach: float, foot := 0.55) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		if cs.size() != vs.size():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			continue
		for k in vs.size():
			var f := lerpf(foot, 1.0, smoothstep(0.0, reach * U, vs[k].y))
			var c := cs[k]
			cs[k] = Color(c.r * f, c.g * f, c.b * f, c.a)
		arr[Mesh.ARRAY_COLOR] = cs
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

class Strip:
	var st := SurfaceTool.new()
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Godot draws clockwise triangles as front faces, and lights a back face (cull is
	# off) with its normal flipped, so each quad is wound to face its own normal
	static func _order(a: Vector3, b: Vector3, d: Vector3, nrm: Vector3) -> Array:
		return [0, 2, 1, 0, 3, 2] if (b - a).cross(d - a).dot(nrm) > 0.0 else [0, 1, 2, 0, 2, 3]
	# quad with its own colour and normal at each corner (smooth shading); a colour's
	# alpha below 1 blends that corner into the ground's own shading (1 - alpha)
	func quad_smooth(v: Array, cols: Array, nrms: Array) -> void:
		var avg: Vector3 = nrms[0] + nrms[1] + nrms[2] + nrms[3]
		for k in _order(v[0], v[1], v[3], avg):
			st.set_color(cols[k])
			st.set_normal(nrms[k])
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v[k])
	# quad a-b-c-d (in order round the edge), flat normal pointing towards `hint`
	# uv.x = 1 marks the asphalt (the road shader adds ice and snowy edges there),
	# uv.y = side of the lane (+1 / -1)
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, hint: Vector3, road := false, flat := false) -> void:
		var nrm := (b - a).cross(d - a)
		if nrm.length_squared() < 1e-12:
			nrm = (c - b).cross(a - b)
		nrm = nrm.normalized()
		if nrm.dot(hint) < 0.0:
			nrm = -nrm
		st.set_color(col)
		st.set_normal(nrm)
		var uvs := [Vector2(1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(1, -1)] if road else [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		# the asphalt and its dashes (`flat`) keep their old back-facing winding: their
		# dark, matt look and the theme road colours were tuned with it
		for k in ([0, 1, 2, 0, 2, 3] if road or flat else _order(a, b, d, nrm)):
			st.set_uv(uvs[k])
			st.add_vertex([a, b, c, d][k])

func _road_samples() -> Array:
	# uniform samples plus exact jump-gap boundaries
	var ss: Array[float] = []
	var N := ceili(track.L / 20.0)
	for k in N:
		ss.append(track.L * k / N)
	for j in track.jumps:
		ss.append(fposmod(j["s"], track.L))
		ss.append(fposmod(j["s"] + GAP, track.L))
	ss.sort()
	var out: Array = []
	for s in ss:
		var q := track.point_at(s)
		var a := track.point_at(s - 10.0)["pos"] as Vector2
		var b := track.point_at(s + 10.0)["pos"] as Vector2
		var t := (b - a).normalized()
		out.append({ "s": s, "c": q["pos"], "n": TrackData.perp(t), "h": track.height_at(s), "i": q["i"] })
	if proto_cc:
		return _smooth_samples(out)
	return out

# Clean look: the drawn road follows a smooth curve through the track's points, with more
# slices the tighter the bend, so its edges and lines are curves, never a chain of straight bits.
func _smooth_samples(src: Array) -> Array:
	var cnt := src.size()
	for k in cnt:
		var turn := 0.0
		for o in range(-5, 6):
			var n0: Vector2 = src[posmod(k + o, cnt)]["n"]
			var n1: Vector2 = src[posmod(k + o + 1, cnt)]["n"]
			turn += n0.angle_to(n1)
		src[k]["bend"] = turn
	var out: Array = []
	for k in cnt:
		var A: Dictionary = src[k]
		var B: Dictionary = src[(k + 1) % cnt]
		var p0: Vector2 = src[posmod(k - 1, cnt)]["c"]
		var p1: Vector2 = A["c"]
		var p2: Vector2 = B["c"]
		var p3: Vector2 = src[(k + 2) % cnt]["c"]
		var sb: float = B["s"] if k + 1 < cnt else track.L
		var ang := absf((p1 - p0).angle_to(p2 - p1)) + absf((p2 - p1).angle_to(p3 - p2))
		var sub := clampi(ceili(rad_to_deg(ang) * 0.5 / 1.2), 1, 8)
		for j in sub:
			var t := float(j) / sub
			var t2 := t * t
			var t3 := t2 * t
			var c := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			var d := 0.5 * ((-p0 + p2) + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * 2.0 * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * 3.0 * t2)
			out.append({ "s": lerpf(A["s"], sb, t), "c": c, "n": TrackData.perp(d.normalized()), "h": lerpf(A["h"], B["h"], t),
				"i": A["i"], "bend": lerpf(A["bend"], B["bend"], t) })
	return out

func _in_gap(s: float) -> bool:
	for j in track.jumps:
		if fposmod(s - j["s"], track.L) < GAP:
			return true
	return false

func _near_bridge_center(p: Vector2, m: float) -> bool:
	for B in track.bridges:
		if p.distance_to(B["c"]) < m:
			return true
	return false

func _build_road() -> void:
	var smp := _road_samples()
	var road := Strip.new()
	var up := Vector3.UP
	var cnt := smp.size()
	var pillar_acc := 0.0
	_wins = _window_spans()
	# clean look: which stretches are bends (they get kerbs), widened so a kerb runs unbroken
	var bend: Array = []
	for k in (0 if proto_cc else cnt):
		var turn := 0.0
		for o in range(-5, 6):
			var n0: Vector2 = smp[posmod(k + o, cnt)]["n"]
			var n1: Vector2 = smp[posmod(k + o + 1, cnt)]["n"]
			turn += n0.angle_to(n1)
		bend.append(turn)   # signed: which way the road turns over about 200 units
	if proto_cc:
		for k in cnt:
			bend.append(smp[k]["bend"])
	# clean look: the sand's outer edge, per side, relaxed into one flowing curve (a plain offset
	# of the road kinks and folds on the inside of a tight bend)
	var sand_edge := { 1.0: [], -1.0: [] }
	if proto_cc:
		for side: float in [1.0, -1.0]:
			var E: Array = []
			for k in cnt:
				var outer := clampf(bend[k] * side * 1.6, -0.35, 1.0)
				var w := HW + KERB_W + RAIL_W + BANK_OUT * (0.75 + 1.5 * maxf(outer, 0.0) + 0.5 * minf(outer, 0.0))
				E.append((smp[k]["c"] as Vector2) + (smp[k]["n"] as Vector2) * w * side)
			for pass_i in 60:
				var F: Array = []
				for k in cnt:
					F.append(((E[posmod(k - 1, cnt)] as Vector2) + (E[k] as Vector2) * 2.0 + (E[(k + 1) % cnt] as Vector2)) * 0.25)
				E = F
			sand_edge[side] = E
	var win_st: SurfaceTool = null
	if not _wins.is_empty():
		win_st = SurfaceTool.new()
		win_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in cnt:
		var A: Dictionary = smp[k]
		var B: Dictionary = smp[(k + 1) % cnt]
		var sa: float = A["s"]
		var sb: float = B["s"] if k + 1 < cnt else track.L
		var smid := (sa + sb) * 0.5
		if _in_gap(smid):
			continue
		var ca: Vector2 = A["c"]; var cb: Vector2 = B["c"]
		var na: Vector2 = A["n"]; var nb: Vector2 = B["n"]
		var ha: float = A["h"] + ROAD_Y; var hb: float = B["h"] + ROAD_Y
		var P := func(c: Vector2, n: Vector2, off: float, h: float) -> Vector3:
			return w3(c + n * off, h)
		var win := _in_window(smid)
		if not win.is_empty():
			# see-through deck: its own mesh, uv = (s, offset), uv2.x = -1..1 along the window
			var wl: float = (win[1] - win[0]) * 0.5
			var ua := (fposmod(sa - win[2] + track.L * 0.5, track.L) - track.L * 0.5) / wl
			var ub := (fposmod(sb - win[2] + track.L * 0.5, track.L) - track.L * 0.5) / wl
			var ow := HW + KERB_W
			for v in [[ca, na, ow, ha, sa, ua], [cb, nb, ow, hb, sb, ub], [cb, nb, -ow, hb, sb, ub], [ca, na, ow, ha, sa, ua], [cb, nb, -ow, hb, sb, ub], [ca, na, -ow, ha, sa, ua]]:
				win_st.set_normal(Vector3.UP)
				win_st.set_uv(Vector2(v[4], v[2]))
				win_st.set_uv2(Vector2(v[5], signf(v[2])))
				win_st.add_vertex(P.call(v[0], v[1], v[2], v[3] + 0.3))
		# asphalt
		if win.is_empty(): road.quad(P.call(ca, na, HW, ha), P.call(cb, nb, HW, hb), P.call(cb, nb, -HW, hb), P.call(ca, na, -HW, ha), th["road"], up, true)
		# centre dashes (40 on, 50 off)
		if fposmod(smid, 90.0) < 40.0 and win.is_empty():
			road.quad(P.call(ca, na, 2.5, ha + 0.4), P.call(cb, nb, 2.5, hb + 0.4), P.call(cb, nb, -2.5, hb + 0.4), P.call(ca, na, -2.5, ha + 0.4), (th["road"] as Color).lightened(0.16) if proto_cc else Color(COL_CHALK, 1.0).darkened(0.55), up, false, true)
		var elevated: bool = A["h"] > 2.0 or B["h"] > 2.0
		for side: float in [1.0, -1.0]:
			var o0 := HW * side
			var o1 := (HW + KERB_W) * side
			var o2 := (HW + KERB_W + RAIL_W) * side
			var out_hint := Vector3(na.x * side, 0, na.y * side)
			# verge: a strip of packed, blue-shaded snow right at the lane edge
			var vcol: Color = th["verge"]
			var okerb := o1
			var kerb_y := 0.6
			if proto_cc and OS.get_environment("PROTO_KERBS") != "" and absf(bend[k]) > 0.38:
				# a bend: bold red and white kerb blocks, wider than the verge
				vcol = Color("#dd4a3d") if int(floor(smid / 60.0)) % 2 == 0 else Color("#f6f3ec")
				okerb = (HW + 30.0) * side
				kerb_y = minf(th["bank_h"], 6.0) + 0.8
			if win.is_empty(): road.quad(P.call(ca, na, o0, ha + 0.6), P.call(cb, nb, o0, hb + 0.6), P.call(cb, nb, okerb, hb + kerb_y), P.call(ca, na, okerb, ha + kerb_y), vcol, up)
			if elevated:
				# bridge: wooden rail with snow lying on top
				var rh := RAIL_H + 10.0
				var rc := rail_cols()   # inner face, top, outer face
				road.quad(P.call(ca, na, o1, ha), P.call(cb, nb, o1, hb), P.call(cb, nb, o1, hb + rh), P.call(ca, na, o1, ha + rh), rc[0], -out_hint)
				road.quad(P.call(ca, na, o1, ha + rh), P.call(cb, nb, o1, hb + rh), P.call(cb, nb, o2, hb + rh), P.call(ca, na, o2, ha + rh), rc[1], up)
				road.quad(P.call(ca, na, o2, ha - 22.0), P.call(cb, nb, o2, hb - 22.0), P.call(cb, nb, o2, hb + rh), P.call(ca, na, o2, ha + rh), rc[2], out_hint)
			else:
				# snowbank: a steep shaded inner face, a rounded white crest and a long
				# gentle slope out into the snowfield
				var jag: float = th["bank_jag"]
				var bh: float = th["bank_h"] * (0.92 + 0.08 * sin(smid * 0.021 + side) + jag * 0.18 * sin(smid * 0.11 + side * 2.0) * sin(smid * 0.037))
				var ob := (HW + KERB_W + 5.0) * side
				var oc := (HW + KERB_W + RAIL_W) * side
				var oo := (HW + KERB_W + RAIL_W + BANK_OUT) * side
				var sand_on := proto_cc
				var oo_b := oo
				if sand_on:
					# clean look: a run-off of sand beside the lane, widest round the outside of a bend
					var outer := clampf(bend[k] * side * 1.6, -0.35, 1.0)
					oo = (HW + KERB_W + RAIL_W + BANK_OUT * (0.75 + 1.5 * maxf(outer, 0.0) + 0.5 * minf(outer, 0.0))) * side
					var outer_b := clampf(bend[(k + 1) % bend.size()] * side * 1.6, -0.35, 1.0)
					oo_b = (HW + KERB_W + RAIL_W + BANK_OUT * (0.75 + 1.5 * maxf(outer_b, 0.0) + 0.5 * minf(outer_b, 0.0))) * side
				# The bank is the landscape itself rising up beside the road: crest and
				# outer slope are drawn with the ground's own shading (vertex alpha 0),
				# so there is no colour change at all between landscape and bank. Only
				# the inner face keeps the theme's bank colour, fading into the ground
				# towards the crest.
				var face_lo: Color = th["bank_face"]
				var face_hi := Color(face_lo, BANK_FACE_TOP)
				var nf := (-out_hint + up * 0.4).normalized()
				var nf_hi := (-out_hint * 0.5 + up).normalized()
				road.quad_smooth([P.call(ca, na, o1, ha), P.call(cb, nb, o1, hb), P.call(cb, nb, ob, hb + bh), P.call(ca, na, ob, ha + bh)],
					[face_lo, face_lo, face_hi, face_hi], [nf, nf, nf_hi, nf_hi])
				var gnd := Color(face_lo, 0.0)
				if sand_on:
					gnd = Color(th["runoff"], 1.0)
					face_lo = gnd
					face_hi = gnd
					road.quad_smooth([P.call(ca, na, o1, ha), P.call(cb, nb, o1, hb), P.call(cb, nb, ob, hb + bh), P.call(ca, na, ob, ha + bh)],
						[gnd, gnd, gnd, gnd], [up, up, up, up])
				road.quad_smooth([P.call(ca, na, ob, ha + bh), P.call(cb, nb, ob, hb + bh), P.call(cb, nb, oc, hb + bh), P.call(ca, na, oc, ha + bh)],
					[gnd, gnd, gnd, gnd], [up, up, up, up])
				# outer slope: an S-shaped roll from the crest down to the ground. Its
				# light only hints at the shape (BANK_RELIEF), so the sunny and shady
				# sides never read as a band; at the foot it is level and lit exactly
				# like the ground plane it meets.
				var segs := 6
				var wide := absf(oo - oc)
				for m in segs:
					var t0 := float(m) / segs
					var t1 := float(m + 1) / segs
					var vs: Array = []
					var ns: Array = []
					for corner in [[ca, na, ha, t0, oo, k], [cb, nb, hb, t0, oo_b, (k + 1) % cnt], [cb, nb, hb, t1, oo_b, (k + 1) % cnt], [ca, na, ha, t1, oo, k]]:
						var t: float = corner[3]
						var nn: Vector2 = corner[1]
						var hh: float = bh * 0.5 * (1.0 + cos(PI * t))
						var base: float = corner[2] * (1.0 - t)   # meets the ground (height 0) at the foot
						if sand_on:   # the sand lies just above the ground to its very edge: one clean curve
							hh = maxf(hh, 2.5)
						if sand_on:
							vs.append(w3(((corner[0] as Vector2) + nn * oc).lerp(sand_edge[side][corner[5]], t), base + hh))
						else:
							vs.append(P.call(corner[0], nn, lerpf(oc, corner[4], t), base + hh))
						var slope := bh * PI * 0.5 * sin(PI * t) / wide * BANK_RELIEF
						ns.append((Vector3(nn.x * side, 0, nn.y * side) * slope + up).normalized())
					if sand_on:   # the sand's outer edge melts into the ground over the last stretch
						var c0 := Color(gnd, 1.0)   # the sand ends on a clean edge
						road.quad_smooth(vs, [c0, c0, c0, c0], ns)
					else:
						road.quad_smooth(vs, [gnd, gnd, gnd, gnd], ns)
		if elevated:
			# deck underside
			var oo := HW + KERB_W + RAIL_W
			if win.is_empty(): road.quad(P.call(ca, na, oo, ha - 22.0), P.call(cb, nb, oo, hb - 22.0), P.call(cb, nb, -oo, hb - 22.0), P.call(ca, na, -oo, ha - 22.0), _deck_col(COL_DECK).darkened(0.3), -up)
			pillar_acc += sb - sa
			if pillar_acc > 260.0 and A["h"] > 70.0 and not _near_bridge_center(ca, HW * 2.4):
				pillar_acc = 0.0
				for side: float in [1.0, -1.0]:
					var pp: Vector2 = ca + na * (HW - 20.0) * side
					var pil := box(Vector3(26, A["h"] - 20.0, 26), _deck_col(COL_DECK), Vector3(pp.x, (A["h"] - 20.0) / 2.0, pp.y))
					static_root.add_child(pil)
		else:
			pillar_acc = 260.0
	if win_st != null:
		var wm := MeshInstance3D.new()
		wm.set_meta("deck_window", true)
		wm.mesh = win_st.commit()
		wm.material_override = _window_mat(String(th["kit"]))
		if th["kit"] == "snow":
			wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # clear ice: no shadow
		static_root.add_child(wm)
	var mi := MeshInstance3D.new()
	mi.mesh = road.st.commit()
	mi.material_override = _road_mat()
	# the banks are low and soft: their own shadow only drew a dark, striped band
	# along the outer slope
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(mi)

# ---------------------------------------------------------------- underpasses
# Where the road passes under a bridge (Guillaume, 2026-11-13): the stretch of deck right
# above the lane below is a see-through section in the world's own material (clear ice,
# timber planks, a carved lattice, a steel grating), so a car underneath never vanishes.
# Visual only: the deck drives exactly the same.

# one entry per bridge, in prototype units: crossing point, both directions, heights
func _crossings() -> Array:
	var out: Array = []
	if track == null:
		return out
	for B in track.bridges:
		var a: int = B["under"]
		var b: int = (int(B["from"]) + posmod(int(B["to"]) - int(B["from"]), track.n) / 2) % track.n
		var su := track.s_of(a, 0.5)
		var sd := track.s_of(b, 0.5)
		if track.height_at(su) > track.height_at(sd):
			var t := su; su = sd; sd = t
			a = b
		var pu := track.point_at(su)
		var pd := track.point_at(sd)
		var du: Vector2 = pu["dir"]
		var dd: Vector2 = pd["dir"]
		var cu: Vector2 = pu["pos"]
		var den := du.cross(dd)
		var c := cu
		if absf(den) > 0.2:
			c = cu + du * ((Vector2(pd["pos"]) - cu).cross(dd) / den)
		out.append({ "a": a, "c": c, "du": du, "dd": dd, "sin": maxf(0.4, absf(den)),
			"hu": track.height_at(su), "hd": track.height_at(sd), "sd": sd + (c - Vector2(pd["pos"])).dot(dd) })
	return out

# stretches of deck [s0, s1, s mid] shown as a see-through section: walk the deck round each
# crossing and keep every bit of it that lies over the lane below (a bent deck or a slanted
# crossing covers more road than a straight cross-section would)
var _wins: Array = []
func _window_spans() -> Array:
	var out: Array = []
	for X in _crossings():
		var a: int = X["a"]
		var lo := INF
		var hi := -INF
		var sv: float = X["sd"] - 1400.0
		while sv < X["sd"] + 1400.0:
			if absf(track.height_at(sv) - X["hu"]) > 60.0:
				var q := track.point_at(sv)
				var nrm := TrackData.perp(q["dir"])
				for off in range(-196, 197, 49):
					if _lane_dist(a, Vector2(q["pos"]) + nrm * off) < HW + 6.0:
						lo = minf(lo, sv)
						hi = maxf(hi, sv)
						break
			sv += 20.0
		if hi >= lo:
			out.append([lo - 25.0, hi + 25.0, (lo + hi) * 0.5])
	return out

# distance from p to the road's centre line near point index a
func _lane_dist(a: int, p: Vector2) -> float:
	var best := INF
	for k in range(a - 12, a + 13):
		var i := posmod(k, track.n)
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, track.P[i], track.P[(i + 1) % track.n]).distance_to(p))
	return best

func _in_window(sv: float) -> Array:
	for w in _wins:
		var d := fposmod(sv - w[2] + track.L * 0.5, track.L) - track.L * 0.5
		if absf(d) < (w[1] - w[0]) * 0.5:
			return w
	return []

# point on the plane of a crossing: alpha along the deck, beta along the under road
static func _xp(X: Dictionary, al: float, be: float) -> Vector2:
	return X["c"] + X["dd"] * al + X["du"] * be

func _build_underpasses() -> void:
	for X in _crossings():
		_under_shade(X, 0.3)

# a dark wash on the lane below, fading out towards both sides of the deck
func _under_shade(X: Dictionary, amt: float) -> void:
	var sn: float = X["sin"]
	var a0 := (HW + KERB_W + 4.0) / sn
	var b0 := (HW + KERB_W + RAIL_W + 30.0) / sn
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y: float = X["hu"] + ROAD_Y + 0.9
	var N := 8
	for j in N:
		var t0 := -1.0 + 2.0 * j / N
		var t1 := -1.0 + 2.0 * (j + 1) / N
		var f0 := amt * clampf((1.0 - absf(t0)) * 2.2, 0.0, 1.0)
		var f1 := amt * clampf((1.0 - absf(t1)) * 2.2, 0.0, 1.0)
		var q := [[-1.0, t0, f0], [1.0, t0, f0], [1.0, t1, f1], [-1.0, t0, f0], [1.0, t1, f1], [-1.0, t1, f1]]
		for v in q:
			st.set_color(Color(0.02, 0.03, 0.06, v[2]))
			st.add_vertex(w3(_xp(X, a0 * v[0], b0 * v[1]), y))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(mi)

const WINDOW_LOOK := {
	# frame, bars (or ice tint), bars 2
	"snow":   [Color("#e8f3f9"), Color("#9fd4ea"), Color("#ffffff")],
	"forest": [Color("#4a3322"), Color("#8a6040"), Color("#74502f")],
	"sand":   [Color("#a8743f"), Color("#d9aa6c"), Color("#c4945a")],
	"rock":   [Color("#3b4046"), Color("#6c737b"), Color("#575e66")],
}
# The walls along a raised road, as [inner face, top, outer face]. In the clean look they take
# the world's run-off colour, never the road's dark grey (Guillaume, 2026-12-04: "Black barriers
# aren't the nicest"; he picked the world colour over a white wall and a low wall).
func rail_cols() -> Array:
	if proto_cc and th.has("runoff"):
		var base: Color = th["runoff"]
		# these quads take vertex colours as they are, so hand them over already linear
		return [base.darkened(0.1).srgb_to_linear(), base.srgb_to_linear(), base.darkened(0.18).srgb_to_linear()]
	return [_deck_col(COL_DECK_LIGHT).darkened(0.12),
		_deck_col(COL_DECK_LIGHT).lightened(0.1) if premium and th.has("rim") else th["rail_top"],
		_deck_col(COL_DECK_LIGHT).darkened(0.25)]

# bridge timber: in the premium look bridges are grey like the road (Guillaume, 2026-11-22)
func _deck_col(wood: Color) -> Color:
	if not (premium and th.has("rim")):
		return wood
	# these quads take vertex colours as they are (unlike the lit lane, which linearises
	# them), so pass the road's grey already linear to land on the same tone
	var g: Color = th["road"]
	return (g.lightened(0.12) if wood == COL_DECK_LIGHT else g.darkened(0.1)).srgb_to_linear()

func _window_mat(kind: String) -> ShaderMaterial:
	var lk: Array = WINDOW_LOOK.get(kind, WINDOW_LOOK["rock"])
	if premium and th.has("rim"):
		var g: Color = th["road"]
		lk = [g.darkened(0.2), g.lightened(0.2), g.lightened(0.06)] if kind != "snow" else [Color("#eef0f2"), Color("#c4cad2"), Color("#ffffff")]
	var sh := Shader.new()
	var ice := kind == "snow"
	sh.code = """
shader_type spatial;
render_mode cull_disabled%s;
uniform vec3 frame_col : source_color;
uniform vec3 bar_col : source_color;
uniform vec3 bar2_col : source_color;
uniform int kind = 0;
uniform float kind_gap = 0.3;
uniform float kind_bevel = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 q = UV;     // units: along the deck, across the deck
	float fr = step(0.93, abs(UV2.x));   // a beam across the deck at both ends of the window
	vec3 c = bar_col;
	float m = 1.0;
	float rough = 0.8;
	if (kind == 0) {
		// clear ice: pale blue, frosted towards the frame, a few cracks
		float edge = smoothstep(0.6, 0.93, max(abs(UV2.x), abs(UV.y) / 196.0));
		// a few long cracks: thin lines along the zero sets of two slow wobbly functions
		float f1 = sin(q.x * 0.011 + sin(q.y * 0.02) * 1.6) * 60.0 + q.y * 0.6;
		float f2 = sin(q.y * 0.03 + q.x * 0.004) * 50.0 - q.x * 0.35;
		float crack = 1.0 - smoothstep(0.6, 1.4, abs(fract(f1 / 140.0 + 0.5) - 0.5) * 140.0);
		crack = max(crack, 1.0 - smoothstep(0.6, 1.4, abs(fract(f2 / 170.0 + 0.5) - 0.5) * 170.0));
		c = mix(bar_col, bar2_col, max(edge * 0.8, crack));
		m = 0.22 + edge * 0.55 + crack * 0.5;
		rough = 0.05;
	} else if (kind == 1) {
		// timber boardwalk: planks across the deck with gaps between
		float f = fract(q.x / 30.0);
		m = step(kind_gap, f);
		c = mix(bar_col, bar2_col, hash(vec2(floor(q.x / 30.0), 3.0)));
		// premium: rounded plank edges, a little darker, so each board reads as timber
		c *= 1.0 - kind_bevel * (1.0 - smoothstep(kind_gap, kind_gap + 0.14, f) * smoothstep(1.0, 0.88, f));
	} else if (kind == 2) {
		// carved sandstone lattice
		float u = fract((q.x + q.y) / 34.0);
		float v = fract((q.x - q.y) / 34.0);
		m = max(step(u, 0.2), step(v, 0.2));
		c = mix(bar_col, bar2_col, step(u, 0.2));
	} else {
		// steel grating
		float u = fract(q.x / 20.0);
		float v = fract(q.y / 20.0);
		m = max(step(u, 0.2), step(v, 0.14));
		c = mix(bar_col, bar2_col, step(u, 0.2));
		rough = 0.45;
	}
	if (fr > 0.5) { c = frame_col; m = 1.0; }
	ALBEDO = c;
	ROUGHNESS = rough;
	%s
}
""" % ([", depth_draw_always", "ALPHA = m;"] if ice else ["", "ALPHA = m; ALPHA_SCISSOR_THRESHOLD = 0.5;"])
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("frame_col", lk[0])
	m.set_shader_parameter("bar_col", lk[1])
	m.set_shader_parameter("bar2_col", lk[2])
	m.set_shader_parameter("kind", ["snow", "forest", "sand", "rock"].find(kind))
	if premium and th.has("rim") and kind == "forest":
		m.set_shader_parameter("kind_gap", 0.18)   # wider boards, narrow gaps
		m.set_shader_parameter("kind_bevel", 0.3)
	return m

# Loose stuff heaped along both lane edges, half on the verge and half spilling onto
# the lane, so a car rubbing the edge visibly ploughs into it: fresh powder, forest
# undergrowth, scree or soft sand. Purely visual (the edge penalty is in race.gd).
func _build_drifts() -> void:
	if proto_cc:
		return   # clean look: no loose heaps along the lane
	var meshes := _drift_meshes()
	var lots: Array = [[], []]
	# a heap never rises above the bank behind it: whatever reaches past the inner
	# face stays buried in the bank instead of drawing a line along its crest
	var cap: float = th["bank_h"] * 0.8
	var tops := [(meshes[0] as Mesh).get_aabb().end.y / U, (meshes[1] as Mesh).get_aabb().end.y / U]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(track.def.get("name", ""))) + 7
	var s := 0.0
	while s < track.L:
		var here := s
		s += 16.0 + rng.randf() * 12.0
		if track.height_at(here) > 2.0 or _near_jump(here):
			continue
		var q := track.point_at(here)
		var t: Vector2 = q["dir"]
		var n := TrackData.perp(t)
		var h := track.height_at(here) + ROAD_Y
		for side: float in [1.0, -1.0]:
			var off := HW + 6.0 + rng.randf() * 10.0
			var p: Vector2 = q["pos"] + n * off * side + t * (rng.randf() - 0.5) * 6.0
			var yaw := -t.angle() + (rng.randf() - 0.5) * 0.5
			var sc := Vector3(1.7 + rng.randf() * 1.0, 1.2 + rng.randf() * 0.8, 1.25 + rng.randf() * 0.4)
			var which := 0 if rng.randf() < 0.65 else 1
			sc.y = minf(sc.y, cap / maxf(tops[which], 1.0))
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(sc), w3(p, h))
			lots[which].append(xf)
	_multi(meshes[0], lots[0])
	_multi(meshes[1], lots[1])

func _near_jump(s: float) -> bool:
	for j in track.jumps:
		var d := fposmod(s - j["s"] + RAMP_LEN + 20.0, track.L)
		if d < RAMP_LEN + GAP + 60.0:
			return true
	return false

# two drift pieces per theme, built about 32 long (x, along the road) and 30 deep
func _drift_meshes() -> Array:
	var a: Color = th["drift_a"]
	var b: Color = th["drift_b"]
	var m1 := SurfaceTool.new()
	var m2 := SurfaceTool.new()
	m1.begin(Mesh.PRIMITIVE_TRIANGLES)
	m2.begin(Mesh.PRIMITIVE_TRIANGLES)
	match String(th["drift"]):
		"brush":
			# low leafy clumps with a little bracken, and a heap of leaf litter and mud
			_band(m1, 0.0, 4.0, 16.0, 15.0, 6, b.darkened(0.15))
			_blob(m1, 7.0, 11.0, a, 0.3, Vector3(-5, 0, 2))
			_blob(m1, 6.0, 8.0, a.lightened(0.1), 1.1, Vector3(7, 0, -3))
			_blob(m1, 4.0, 6.0, a.darkened(0.12), 0.6, Vector3(1, 0, 8))
			_band(m2, 0.0, 3.5, 17.0, 12.0, 7, b.darkened(0.1))
			_band(m2, 3.5, 6.0, 12.0, 0.0, 7, b, 0.4)
			_blob(m2, 4.0, 5.0, a, 0.2, Vector3(-8, 0, -4))
			_blob(m2, 3.5, 4.0, Color("#b0782e"), 0.9, Vector3(7, 0, 5))
		"scree":
			# a scatter of angular stones, and a heap of gravel with a few big ones
			for k in 4:
				var o := Vector3(cos(k * 2.3) * 9.0, 0, sin(k * 1.7) * 8.0)
				var r := 8.0 - k * 1.2
				var c := a.darkened(0.06 * k) if k % 2 == 0 else b.lightened(0.05 * k)
				_band(m1, 0.0, r * 0.7, r, r * 0.65, 5, c, k * 0.9, o)
				_band(m1, r * 0.7, r * 1.0, r * 0.65, 0.0, 5, c.lightened(0.12), k * 0.9, o)
			_band(m2, 0.0, 4.0, 16.0, 11.0, 6, b)
			_band(m2, 4.0, 6.5, 11.0, 0.0, 6, b.lightened(0.08), 0.5)
			for k in 3:
				var o := Vector3(cos(k * 2.1 + 1.0) * 9.0, 2.0, sin(k * 2.1 + 1.0) * 7.0)
				_band(m2, 0.0, 6.0, 6.0 - k, 3.5 - k * 0.5, 5, a.darkened(0.05 * k), k, o)
				_band(m2, 6.0, 8.0, 3.5 - k * 0.5, 0.0, 5, a.lightened(0.1), k, o)
		"sand":
			# a soft drift with a sharp lit crest, and a lower rippled tongue
			_band(m1, 0.0, 3.0, 17.0, 14.0, 8, b)
			_band(m1, 3.0, 7.0, 14.0, 7.0, 8, a, 0.2)
			_band(m1, 7.0, 8.5, 7.0, 0.0, 8, a.lightened(0.08), 0.2)
			_band(m2, 0.0, 2.5, 16.0, 13.0, 7, b.lightened(0.05))
			_band(m2, 2.5, 4.5, 13.0, 0.0, 7, a, 0.3)
			_band(m2, 0.0, 3.5, 7.0, 0.0, 6, a.lightened(0.06), 0.0, Vector3(-11, 0, 6))
		_:
			# fresh powder: a fat soft mound, and a pair of smaller lumps
			_band(m1, 0.0, 3.0, 17.0, 16.0, 7, b)
			_band(m1, 3.0, 7.0, 16.0, 10.0, 7, b.lerp(a, 0.55), 0.2)
			_band(m1, 7.0, 10.0, 10.0, 0.0, 7, a, 0.2)
			_blob(m1, 6.0, 7.0, a, 0.7, Vector3(10, 0, -6))
			_blob(m1, 5.0, 6.0, b.lerp(a, 0.7), 1.3, Vector3(-11, 0, 5))
			_band(m2, 0.0, 2.5, 12.0, 11.0, 7, b)
			_band(m2, 2.5, 7.0, 11.0, 0.0, 7, a, 0.4)
			_band(m2, 0.0, 2.0, 9.0, 8.0, 7, b, 0.0, Vector3(13, 0, 6))
			_band(m2, 2.0, 6.0, 8.0, 0.0, 7, a.darkened(0.02), 0.0, Vector3(13, 0, 6))
	return [m1.commit(), m2.commit()]

# Icy asphalt: glossy ice patches from a cheap value noise, and a ragged band of loose
# snow (dirt, gravel, sand) creeping in from both edges where the edge costs speed.
var _road_m: ShaderMaterial
func _road_mat() -> ShaderMaterial:
	if _road_m == null:
		_make_road_mat()
	for k in ["patch", "streak", "edge"]:
		_road_m.set_shader_parameter(k + "_col", th[k])
	for k in ["patch_amt", "patch_rough", "road_rough"]:
		_road_m.set_shader_parameter(k, th[k])
	var gc: Color = th["ground"]
	_road_m.set_shader_parameter("base_col", gc)
	_road_m.set_shader_parameter("dot_col", th["ground_dots"])
	_road_m.set_shader_parameter("far_col", gc.darkened(0.25))
	_road_m.set_shader_parameter("near_col", gc.lightened(0.12))
	_road_m.set_shader_parameter("fancy", 1.0 if premium and th.has("rim") else 0.0)
	_road_m.set_shader_parameter("gamma", Premium.gamma())
	_road_m.set_shader_parameter("clean", 1.0 if proto_cc else 0.0)
	_road_m.set_shader_parameter("cs", 1.0 if proto_cs else 0.0)
	_road_m.set_shader_parameter("runoff_col", th.get("runoff", Color.BLACK))
	return _road_m

# how strongly the grass shows mown stripes (circuit look), per world
func cs_mown() -> float:
	if not proto_cs:
		return 0.0
	return { "forest": 1.0, "snow": 0.45, "sand": 0.3, "rock": 0.6 }.get(String(th.get("kit", "")), 0.6)

func _make_road_mat() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 patch_col : source_color;
uniform vec3 streak_col : source_color;
uniform vec3 edge_col : source_color;
uniform float patch_amt = 0.5;
uniform float patch_rough = 0.25;
uniform float road_rough = 0.8;
uniform vec3 base_col : source_color;
uniform vec3 dot_col : source_color;
uniform vec3 far_col : source_color;
uniform vec3 near_col : source_color;
uniform float fancy = 0.0;   // premium look: the lane is lit by the sun, with packed tyre ruts
uniform float gamma = 2.2;
uniform float clean = 0.0;   // clean look: a plain lane with a crisp painted edge line
uniform vec3 line_col : source_color = vec3(0.95, 0.94, 0.9);
uniform float cs = 0.0;     // circuit look: speckled asphalt and gravel
uniform float mown = 0.0;
uniform vec3 runoff_col : source_color;
uniform sampler2D gi_tex : source_color, filter_linear, repeat_disable;
uniform vec4 gi_rect;
uniform float gi_on = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.9;
	if (clean > 0.0) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		c = pow(c, vec3(gamma));
	}
	if (cs > 0.0) {
		// fine grit: asphalt aggregate on the lane, loose stones in the gravel traps
		float h = hash(floor(wp.xz * 28.0));
		float h2 = hash(floor(wp.xz * 9.0) + 17.0);
		if (UV.x > 0.5) {
			c *= 0.95 + 0.07 * h + 0.03 * h2;
			rough = 0.55;
		} else if (distance(c, pow(runoff_col, vec3(gamma))) < 0.06) {
			c *= 0.9 + 0.14 * h + 0.06 * h2;
		}
	}
	if (UV.x > 0.5 && clean > 0.0) {
		float e = abs(UV.y);
		float fw = fwidth(e) * 0.75;
		float ln = smoothstep(0.84 - fw, 0.84 + fw, e) * 1.0;
		c = mix(c, line_col, ln);
		rough = cs > 0.0 ? mix(0.55, 1.0, ln) : 1.0;
	} else if (UV.x > 0.5 && fancy > 0.0) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		c = pow(c, vec3(gamma));   // vertex colours are sRGB; the lit lane needs them linear
		// two packed ruts per lane where the wheels run: darker, smoother, glossier
		float u = abs(UV.y) + (vnoise(wp.xz * 0.7) - 0.5) * 0.06;
		float rut = smoothstep(0.1, 0.0, abs(u - 0.32)) + smoothstep(0.1, 0.0, abs(u - 0.62)) * 0.7;
		c = mix(c, c * 0.86, rut * fancy);
		// loose snow ridged between the ruts and along the crown
		float crown = smoothstep(0.2, 0.0, u) * 0.8;
		c = mix(c, edge_col, crown * 0.18 * fancy);
	}
	if (UV.x > 0.5 && clean == 0.0) {
		vec2 q = wp.xz;
		float n = vnoise(q * 0.6) * 0.7 + vnoise(q * 2.0) * 0.3;
		float ice = smoothstep(0.52, 0.66, n);
		// long polished streaks inside the patches
		float streak = smoothstep(0.7, 0.95, vnoise(vec2(q.x * 3.0 + q.y * 0.4, q.y * 3.0 - q.x * 0.4)));
		c = mix(c, patch_col, ice * patch_amt);
		c = mix(c, streak_col, ice * streak * 0.25);
		// ragged band of loose stuff: a lumpy inner border plus flecks scattered
		// further in, so the edge reads as rough ground rather than a painted line
		float edge = abs(UV.y) + (vnoise(q * 0.9) - 0.5) * 0.10 + (vnoise(q * 4.0) - 0.5) * 0.10;
		float snow = smoothstep(0.84, 0.9, edge);
		float fleck = smoothstep(0.62, 0.72, vnoise(q * 7.0)) * smoothstep(0.66, 0.86, abs(UV.y));
		snow = max(snow, fleck * 0.85);
		c = mix(c, edge_col, snow);
		rough = mix(mix(road_rough, patch_rough, ice), 0.95, snow);
		// baked occlusion: the lane darkens a little into the gutter under its banks
		c *= 1.0 - 0.16 * smoothstep(0.86, 1.0, abs(UV.y));
	}
	// the bank's outer slope fades into the ground: same colour formula as the ground plane
	float g = 1.0 - COLOR.a;
	if (clean > 0.0) {   // a hard edge where the sand ends, one pixel of smoothing
		float fg = max(fwidth(g), 0.0001);
		g = smoothstep(0.5 - fg, 0.5 + fg, g);
	}
	if (g > 0.0) {
		float n = vnoise(wp.xz * 0.35) * 0.65 + vnoise(wp.xz * 1.3) * 0.35;
		float dd = smoothstep(0.4, 0.8, n) + step(0.985, hash(floor(wp.xz * 9.0))) * 0.25;
		vec2 uv = SCREEN_UV;
		float v = clamp(uv.y * 0.9 + 0.1, 0.0, 1.0);
		vec3 grad = mix(far_col, near_col, v);
		float vig = smoothstep(0.95, 0.25, length((uv - vec2(0.5, 0.62)) * vec2(1.0, 1.25)));
		vec3 gc = mix(base_col * 0.72, grad, 0.35 + 0.65 * vig);
		gc = mix(gc, gc + (dot_col - base_col), dd);
		if (clean > 0.0) {
			gc = base_col;
		}
		c = mix(c, gc, g);
		rough = mix(rough, 1.0, g);
	}
	if (gi_on > 0.0) {
		c *= texture(gi_tex, (wp.xz - gi_rect.xy) / gi_rect.zw).rgb;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = (0.5 - 0.25 * fancy) * (cs > 0.0 && UV.x > 0.5 ? 0.6 : 1.0);
}
"""
	_road_m = ShaderMaterial.new()
	_road_m.shader = sh

# ---------------------------------------------------------------- winter scenery
# Low-poly snowy pines, shacks and rocks, all instanced (one draw call per kind) and
# placed off the road from a seeded generator so each track always looks the same.
const SCN_CELL := 40.0
const SCN_MARGIN := 2000.0
const COL_PINE := Color("#2f5a4a")
const COL_PINE_DARK := Color("#244538")
const COL_SNOW := Color("#eef3f7")
const COL_TRUNK := Color("#5b4636")
const COL_WOOD := Color("#7d5a3e")
const COL_ROCK := Color("#7d8791")

# one flat-shaded cone frustum band, `sides` faces
static func _band(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, sides: int, col: Color, rot := 0.0, off := Vector3.ZERO) -> void:
	if detail > 1 and sides >= 5:
		sides *= 2
	for k in sides:
		var a0 := rot + TAU * k / sides
		var a1 := rot + TAU * (k + 1) / sides
		var p0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var p2 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var p3 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var nrm := (p1 - p0).cross(p3 - p0) if r1 > 0.001 else (p1 - p0).cross(p2 - p0)
		nrm = -nrm.normalized()
		if nrm.dot(Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))) < 0.0:
			nrm = -nrm
		st.set_color(col)
		st.set_normal(nrm)
		for v in [p0, p1, p2, p0, p2, p3]:
			st.add_vertex((v + off) * U)

# a pine: trunk and stacked tiers, each tier green below and snow-capped on top
static func _pine_mesh(tiers: int, h: float, r: float, snowy := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, 0.0, h * 0.2, r * 0.16, r * 0.13, 5, COL_TRUNK)
	var y := h * 0.14
	var th := (h - y) / tiers * 1.35
	for t in tiers:
		var rr := r * (1.0 - 0.22 * t)
		var y_top := y + th
		var rot := 0.5 * t
		var snow_y := y + th * 0.55
		var r_mid := rr * 0.45
		var green := COL_PINE if t % 2 == 0 else COL_PINE_DARK
		if snowy:
			_band(st, y, snow_y, rr, r_mid, 7, green, rot)
			_band(st, snow_y - 0.01, y_top, r_mid * 1.06, 0.0, 7, COL_SNOW, rot)
			# a white snow rim on the lower edge of each tier
			_band(st, y + th * 0.02, y - th * 0.06, rr * 0.9, rr * 1.04, 7, COL_SNOW.darkened(0.05), rot)
		else:
			_band(st, y, y_top, rr, 0.0, 7, green.lightened(0.08), rot)
		y += th * 0.62
	return st.commit()

# a log shack: walls, snow-laden gable roof, door, window, chimney. Long side along x.
static func _shack_mesh(wood := COL_WOOD, roof_top := COL_SNOW, shingle := Color("#6e3f2c")) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := 70.0; var hz := 50.0; var wall := 55.0; var ridge := 100.0; var eave := 14.0
	var faces := func(pts: Array, col: Color) -> void:
		var a: Vector3 = pts[0]; var b: Vector3 = pts[1]; var c: Vector3 = pts[2]
		var nrm := (b - a).cross(c - a).normalized()
		st.set_color(col)
		st.set_normal(nrm)
		for k in range(1, pts.size() - 1):
			for v in [pts[0], pts[k], pts[k + 1]]:
				st.add_vertex(v * U)
	# walls (counter-clockwise seen from outside)
	faces.call([Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, wall, hz), Vector3(-hx, wall, hz)], wood)
	faces.call([Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), Vector3(-hx, wall, -hz), Vector3(hx, wall, -hz)], wood.darkened(0.15))
	faces.call([Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3(hx, wall, -hz), Vector3(hx, ridge - 4, 0), Vector3(hx, wall, hz)], wood.darkened(0.08))
	faces.call([Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(-hx, wall, hz), Vector3(-hx, ridge - 4, 0), Vector3(-hx, wall, -hz)], wood.darkened(0.2))
	# door and window on the front
	faces.call([Vector3(-20, 0, hz + 0.5), Vector3(4, 0, hz + 0.5), Vector3(4, 38, hz + 0.5), Vector3(-20, 38, hz + 0.5)], Color("#a8342a"))
	faces.call([Vector3(22, 22, hz + 0.5), Vector3(48, 22, hz + 0.5), Vector3(48, 42, hz + 0.5), Vector3(22, 42, hz + 0.5)], Color("#ffd98a", 0.5 if premium else 1.0))
	# roof: snow on top, dark wood edge under the eaves
	var ex := hx + eave; var ez := hz + eave
	for side: float in [1.0, -1.0]:
		var lo := Vector3(0, wall - 8, ez * side)
		var mid := lo.lerp(Vector3(0, ridge, 0), 0.3)
		var x0 := -ex * side; var x1 := ex * side
		# bare shingles along the eave, snow above
		faces.call([Vector3(x0, lo.y, lo.z), Vector3(x1, lo.y, lo.z), Vector3(x1, mid.y, mid.z), Vector3(x0, mid.y, mid.z)], shingle)
		faces.call([Vector3(x0, mid.y + 0.5, mid.z), Vector3(x1, mid.y + 0.5, mid.z), Vector3(x1, ridge + 1, 0), Vector3(x0, ridge + 1, 0)], roof_top)
		faces.call([Vector3(x1, lo.y - 6, lo.z), Vector3(x0, lo.y - 6, lo.z), Vector3(x0, lo.y, lo.z), Vector3(x1, lo.y, lo.z)], Color("#3b281c"))
	# chimney with a snow cap
	_band(st, wall + 20, ridge + 22, 9.0, 9.0, 4, Color("#6b6f75"), PI / 4)
	_band(st, ridge + 22, ridge + 26, 11.0, 0.0, 4, roof_top, PI / 4)
	return st.commit()

# a snow-topped boulder: a squashed low-poly dome
static func _rock_mesh(stone := COL_ROCK, top := COL_SNOW) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, -4.0, 16.0, 40.0, 33.0, 5, stone)
	_band(st, 16.0, 28.0, 33.0, 16.0, 5, stone.lightened(0.12), 0.3)
	_band(st, 27.0, 33.0, 17.0, 0.0, 5, top, 0.3)
	return st.commit()

# a faceted ball (three bands), for leafy crowns and shrubs
static func _blob(st: SurfaceTool, cy: float, r: float, col: Color, rot := 0.0, off := Vector3.ZERO) -> void:
	_band(st, cy - r, cy - r * 0.35, r * 0.25, r * 0.95, 6, col.darkened(0.1), rot, off)
	_band(st, cy - r * 0.35, cy + r * 0.35, r * 0.95, r * 0.85, 6, col, rot + 0.5, off)
	_band(st, cy + r * 0.35, cy + r, r * 0.85, 0.0, 6, col.lightened(0.08), rot + 0.5, off)

const COL_LEAF := Color("#4f8a3a")
const COL_LEAF_DARK := Color("#3d7030")
const COL_MOSS := Color("#5c8a3a")

# forest: a round broadleaf tree, two or three leafy balls on a trunk
static func _leafy_mesh(h: float, r: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, 0.0, h * 0.45, r * 0.16, r * 0.12, 5, COL_TRUNK)
	_blob(st, h * 0.55, r, col)
	_blob(st, h * 0.78, r * 0.7, col.lightened(0.06), 0.8, Vector3(r * 0.25, 0, -r * 0.2))
	return st.commit()

# rock: a stack of tilted stone slabs narrowing to a flat top
# premium sand: a whitewashed adobe house, flat roof with a raised parapet round a sunken
# terrace, a little teal dome on one corner, a dark door and a warm window
static func _adobe_mesh(wall: Color, trim: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, 0.0, 58.0, 72.0, 70.0, 4, wall, PI / 4)
	# parapet: outer wall up, a lighter lip, inner face down to the terrace
	_band(st, 58.0, 66.0, 70.0, 70.0, 4, wall.lightened(0.04), PI / 4)
	_band(st, 66.0, 66.0, 70.0, 60.0, 4, wall.lightened(0.12), PI / 4)
	_band(st, 66.0, 61.0, 60.0, 60.0, 4, wall.darkened(0.12), PI / 4)
	_band(st, 61.0, 61.0, 60.0, 0.0, 4, wall.darkened(0.06), PI / 4)
	# terracotta band under the parapet
	_band(st, 52.0, 58.5, 71.0, 71.0, 4, trim, PI / 4)
	# a small dome on a drum in one corner of the terrace
	var d := Vector3(-22, 0, -20)
	_band(st, 61.0, 70.0, 16.0, 16.0, 6, wall.lightened(0.06), 0.0, d)
	_band(st, 70.0, 78.0, 16.0, 12.0, 6, Color("#3f8a9a"), 0.0, d)
	_band(st, 78.0, 84.0, 12.0, 0.0, 6, Color("#3f8a9a").lightened(0.12), 0.0, d)
	_band(st, 0.0, 36.0, 10.0, 10.0, 4, Color("#2f5f6a"), PI / 4, Vector3(-14, 0, 47))
	_band(st, 30.0, 44.0, 8.0, 8.0, 4, Color("#ffd98a"), PI / 4, Vector3(24, 0, 47))
	return st.commit()

static func _spire_mesh(h: float, r: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.0
	var rr := r
	for k in 4:
		var hh := h * (0.34 - k * 0.05)
		var c := col.lightened(0.05 * k) if k % 2 == 0 else col.darkened(0.08)
		var o := Vector3(sin(k * 2.1) * r * 0.12, 0, cos(k * 1.7) * r * 0.12)
		_band(st, y, y + hh, rr, rr * 0.82, 6, c, k * 0.7, o)
		_band(st, y + hh, y + hh + 0.5, rr * 0.82, 0.0, 6, c.lightened(0.1), k * 0.7, o)
		y += hh
		rr *= 0.74
	return st.commit()

static func _shrub_mesh(r: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blob(st, r * 0.6, r, col)
	_blob(st, r * 0.5, r * 0.7, col.darkened(0.1), 1.0, Vector3(r * 0.7, 0, r * 0.3))
	return st.commit()

# sand: a saguaro-style cactus, a trunk with two bent arms
static func _cactus_mesh(h: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := h * 0.09
	_band(st, 0.0, h, r, r * 0.9, 6, col)
	_band(st, h, h + r * 0.7, r * 0.9, 0.0, 6, col.lightened(0.08))
	for side: float in [1.0, -1.0]:
		var ay := h * (0.4 if side > 0 else 0.55)
		var ax := r * 2.1 * side
		var ar := r * 0.65
		# the elbow and the upright part of the arm
		_band(st, ay - ar, ay + ar, ar, ar, 6, col.darkened(0.05), 0.0, Vector3(ax * 0.6, 0, 0))
		_band(st, ay, ay + h * 0.32, ar, ar * 0.9, 6, col, 0.0, Vector3(ax, 0, 0))
		_band(st, ay + h * 0.32, ay + h * 0.32 + ar * 0.7, ar * 0.9, 0.0, 6, col.lightened(0.08), 0.0, Vector3(ax, 0, 0))
	return st.commit()

# sand: a palm with a leaning trunk and a crown of drooping fronds
static func _palm_mesh(h: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 5
	for k in segs:
		var y0 := h * k / segs
		var lean := Vector3(pow(float(k) / segs, 2.0) * h * 0.18, 0, 0)
		_band(st, y0, y0 + h / segs, 8.0 - k * 0.6, 7.4 - k * 0.6, 5, Color("#8a6a48").darkened(0.08 * (k % 2)), k * 0.4, lean)
	var top := Vector3(h * 0.18, 0, 0)
	_band(st, h - 6.0, h + 10.0, 50.0, 0.0, 7, col, 0.2, top)
	_band(st, h - 14.0, h - 4.0, 62.0, 46.0, 7, col.darkened(0.15), 0.65, top)
	return st.commit()

# a flat-roofed hut (adobe or dry stone), door on the front (+z)
static func _hut_mesh(wall: Color, roof: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, 0.0, 58.0, 72.0, 70.0, 4, wall, PI / 4)
	_band(st, 58.0, 66.0, 76.0, 76.0, 4, roof, PI / 4)
	_band(st, 66.0, 66.5, 76.0, 0.0, 4, roof.lightened(0.08), PI / 4)
	# door and a small window as thin dark slabs on the front wall
	_band(st, 0.0, 36.0, 10.0, 10.0, 4, Color("#3b281c"), PI / 4, Vector3(-14, 0, 47))
	_band(st, 30.0, 44.0, 8.0, 8.0, 4, Color("#ffd98a"), PI / 4, Vector3(24, 0, 47))
	return st.commit()

# instances go into ~16 m tiles so the camera only draws (and shadows) the nearby ones
func _multi(mesh: Mesh, xforms: Array, m: Material = null) -> void:
	if _gi_rec:
		_gi_add_mesh(mesh, xforms)
	var tiles := {}
	for xf: Transform3D in xforms:
		var key := Vector2i(floori(xf.origin.x / 16.0), floori(xf.origin.z / 16.0))
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append(xf)
	for key in tiles:
		_multi_tile(mesh, tiles[key], m)

func _multi_tile(mesh: Mesh, xforms: Array, m: Material = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m if m != null else _vert_mat
	static_root.add_child(mi)

# Premium look: houses, trees and rocks drawn at a believable size next to the cars (a car
# was as big as a house), and fewer of them (Guillaume, 2026-11-22)
const DECOR_BIG := 1.7

func _build_scenery() -> void:
	var big := DECOR_BIG if premium and th.has("rim") else 1.0
	var b := track.bounds.grow(SCN_MARGIN)
	var gw := ceili(b.size.x / SCN_CELL)
	var gh := ceili(b.size.y / SCN_CELL)
	# occupancy: 1 = keep clear (road, rails, tower infields), 2 = taken by a prop
	var occ := PackedByteArray()
	occ.resize(gw * gh)
	var mark := func(p: Vector2, r: float, v: int) -> void:
		var x0 := maxi(0, floori((p.x - r - b.position.x) / SCN_CELL))
		var x1 := mini(gw - 1, floori((p.x + r - b.position.x) / SCN_CELL))
		var y0 := maxi(0, floori((p.y - r - b.position.y) / SCN_CELL))
		var y1 := mini(gh - 1, floori((p.y + r - b.position.y) / SCN_CELL))
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var cc := b.position + Vector2(gx + 0.5, gy + 0.5) * SCN_CELL
				if cc.distance_squared_to(p) <= r * r and occ[gy * gw + gx] < v:
					occ[gy * gw + gx] = v
	var free := func(p: Vector2) -> bool:
		var gx := floori((p.x - b.position.x) / SCN_CELL)
		var gy := floori((p.y - b.position.y) / SCN_CELL)
		return gx >= 0 and gy >= 0 and gx < gw and gy < gh and occ[gy * gw + gx] == 0
	var clear_r := HW + KERB_W + RAIL_W + BANK_OUT + 10.0
	var s := 0.0
	while s < track.L:
		mark.call(track.point_at(s)["pos"], clear_r, 1)
		s += 30.0
	for a in track.anchors:
		mark.call(a.pos, TrackData.TURN_R + TrackData.WIDEN + 10.0, 1)   # keep the infield under the tethers clear
	var q0 := track.point_at(track.start_s)
	mark.call(q0["pos"], 680.0 if proto_cs else 320.0, 1)   # (circuit look: room for the grandstand)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(track.def.get("name", "")))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.0011
	var pines_a: Array = []
	var pines_b: Array = []
	var shacks: Array = []
	var rocks: Array = []
	var logs: Array = []
	var bushes: Array = []
	var basis_for := func(yaw: float, sc: float) -> Basis:
		return Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc)

	_gi_rec = proto_gi
	var kit := _prop_kit()
	for k in ["a", "b", "hut", "rock"]:
		kit[k] = base_ao(kit[k], 45.0)
	if proto_cc:
		_cc_scenery(kit)
	# huts first, a few along the outside of the road, facing it
	var n_shacks := clampi(int(track.L / 2600.0), 2, 6)
	var tries := 0
	while shacks.size() < n_shacks and tries < 60:
		tries += 1
		var q := track.point_at(rng.randf() * track.L)
		var nrm := TrackData.perp(q["dir"]) * (1.0 if rng.randf() < 0.5 else -1.0)
		var p: Vector2 = q["pos"] + nrm * (clear_r + 130.0 * big + rng.randf() * 120.0)
		var ok := true
		for o in [Vector2.ZERO, Vector2(120, 0) * big, Vector2(-120, 0) * big, Vector2(0, 120) * big, Vector2(0, -120) * big]:
			if not free.call(p + o):
				ok = false
		if not ok:
			continue
		mark.call(p, 170.0 * big, 2)
		ao_stamp(p, 150.0 * big, 0.5)
		# front (+z) faces the road
		var yaw := -(-nrm).angle() + PI / 2
		shacks.append(Transform3D(basis_for.call(yaw, 1.35 * big), w3(p, ground_low(p, 90.0 * big))))

	# forest: jittered grid, kept where the noise says "woods", thinner far out
	var step := 120.0 * sqrt(big) if premium else 120.0   # bigger props, fewer of them
	var y := b.position.y
	while y < b.end.y:
		var x := b.position.x
		while x < b.end.x:
			var p := Vector2(x + rng.randf() * step, y + rng.randf() * step)
			x += step
			if not free.call(p):
				continue
			var n := noise.get_noise_2d(p.x, p.y)
			var r := rng.randf()
			# fallen trees (premium): at the edge of the woods and among the rocks, picked by a
			# hash of the spot so the other props keep their places
			var hs := absi(hash(Vector2i(int(p.x), int(p.y)))) % 1000
			var log_here := kit.has("log") and ((n > 0.05 and n < 0.25 and hs < 18) or (n <= 0.05 and hs < 3))
			if log_here and r < kit["density"] + maxf(n, 0.0) + 0.1:
				var yaw := float(hs) * 0.37
				var dir := Vector2(cos(yaw), -sin(yaw))
				if free.call(p + dir * 110.0 * big) and free.call(p - dir * 110.0 * big):
					var ls := (1.1 + float(hs % 7) * 0.06) * big
					logs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ls), w3(p, ground_h(p) - 3.0)))
					ao_stamp(p, 70.0 * ls, 0.5)
					for o in [-110.0 * big, 0.0, 110.0 * big]:
						mark.call(p + dir * o, 40.0, 2)
					continue
			# big props must clear the road with their whole crown, not just their trunk
			if big > 1.0 and not (free.call(p + Vector2(32, 0) * big) and free.call(p - Vector2(32, 0) * big) and free.call(p + Vector2(0, 32) * big) and free.call(p - Vector2(0, 32) * big)):
				continue
			if n > 0.05 and r < kit["density"] + n:
				var sc := (0.75 + rng.randf() * 0.6) * big
				var xf := Transform3D(basis_for.call(rng.randf() * TAU, sc), w3(p, ground_h(p) - 3.0))
				var pick_a := rng.randf() < 0.6
				# Low graphics: about half the trees (the same rng draws either way, so the
				# woods keep their shape at every setting)
				if quality > 0 or (int(p.x * 0.37) + int(p.y * 0.53)) % 2 == 0:
					(pines_a if pick_a else pines_b).append(xf)
					ao_stamp(p, 95.0 * sc, 0.6)
				mark.call(p, 30.0 * sc, 2)
			elif r < kit["rocks"]:
				var rs := (0.6 + rng.randf() * 0.8) * big
				rocks.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rs * 1.4, rs, rs * 0.85)), w3(p, ground_h(p) - 4.0)))
				ao_stamp(p, 60.0 * rs, 0.45)
				mark.call(p, 40.0 * big, 2)
			elif kit.has("bush") and quality > 0 and n > -0.3 and hs % 5 == 0:
				# premium forest: low bushes at the edge of the woods, so open grass isn't bare
				var bs := (0.8 + float(hs % 11) * 0.05) * big
				bushes.append(Transform3D(Basis(Vector3.UP, float(hs) * 0.61).scaled(Vector3.ONE * bs), w3(p, ground_h(p) - 3.0)))
				ao_stamp(p, 45.0 * bs, 0.45)
		y += step
	if proto_env:
		# groups in the open land beside the road: one tree, a few bushes (or stones) round it
		var vr := RandomNumberGenerator.new()
		vr.seed = rng.seed + 77
		var tb := track.bounds.grow(500.0)
		var gstep := 240.0
		var gy2 := tb.position.y
		while gy2 < tb.end.y:
			var gx2 := tb.position.x
			while gx2 < tb.end.x:
				var c := Vector2(gx2 + vr.randf() * gstep, gy2 + vr.randf() * gstep)
				gx2 += gstep
				var roll := vr.randf()
				var dr := float(track.nearest_raw(c)["d"])
				# worlds without bushes (stones only) get fewer groups, so the land doesn't turn busy
				if roll > (0.7 if kit.has("bush") else 0.3) or dr < clear_r + 40.0 or dr > clear_r + 560.0:
					continue
				var bits: Array = [[c, "tree", (0.55 + vr.randf() * 0.3) * big]]
				var nb := 2 + vr.randi() % 3
				for i in nb:
					var a := vr.randf() * TAU
					var off := (55.0 + vr.randf() * 45.0) * big
					bits.append([c + Vector2(cos(a), sin(a)) * off, "bush" if kit.has("bush") and vr.randf() < 0.7 else "rock", (0.45 + vr.randf() * 0.35) * big])
				var ok := true
				for bt in bits:
					if not free.call(bt[0]):
						ok = false
				if not ok:
					continue
				for bt in bits:
					var bp: Vector2 = bt[0]
					var sc: float = bt[2]
					match bt[1]:
						"tree":
							(pines_a if vr.randf() < 0.5 else pines_b).append(Transform3D(basis_for.call(vr.randf() * TAU, sc), w3(bp, ground_h(bp) - 3.0)))
							mark.call(bp, 40.0 * sc, 2)
						"bush":
							bushes.append(Transform3D(Basis(Vector3.UP, vr.randf() * TAU).scaled(Vector3.ONE * sc), w3(bp, ground_h(bp) - 3.0)))
							mark.call(bp, 30.0 * sc, 2)
						"rock":
							rocks.append(Transform3D(Basis(Vector3.UP, vr.randf() * TAU).scaled(Vector3(sc * 1.3, sc * 0.8, sc)), w3(bp, ground_h(bp) - 4.0)))
							mark.call(bp, 30.0 * sc, 2)
			gy2 += gstep
	if proto_land and quality > 0:
		# small things close to the road, inside the bends: what the race camera sees most
		var sr := RandomNumberGenerator.new()
		sr.seed = rng.seed + 131
		var picks: Array = { "forest": ["bush", "bush", "stones", "young"], "snow": ["young", "stones", "stones"],
			"sand": ["young", "stones"], "rock": ["heather", "stones", "stones"] }.get(String(th.get("kit", "")), ["stones"])
		# these are low, so unlike trees they may sit in a tower's infield (under the tethers),
		# just not right by its foot, by the start, or on another prop
		var start_r := 680.0 if proto_cs else 320.0
		var low_ok := func(p: Vector2) -> bool:
			var gx := floori((p.x - b.position.x) / SCN_CELL)
			var gy := floori((p.y - b.position.y) / SCN_CELL)
			if gx < 0 or gy < 0 or gx >= gw or gy >= gh or occ[gy * gw + gx] == 2 or p.distance_to(q0["pos"]) < start_r:
				return false
			for a in track.anchors:
				if p.distance_to(a.pos) < 130.0:
					return false
			return true
		var tb2 := track.bounds.grow(400.0)
		var st2 := 115.0
		var yy := tb2.position.y
		while yy < tb2.end.y:
			var xx := tb2.position.x
			while xx < tb2.end.x:
				var c := Vector2(xx + sr.randf() * st2, yy + sr.randf() * st2)
				xx += st2
				var what: String = picks[sr.randi() % picks.size()]
				var roll := sr.randf()
				# worlds without bushes (stones and cacti) get fewer, as with the groups, so the sand doesn't turn busy
				if roll > (0.65 if kit.has("bush") else 0.4) or not low_ok.call(c):
					continue
				var dr := float(track.nearest_raw(c)["d"])
				if dr < clear_r + 12.0 or dr > clear_r + 380.0:
					continue
				match what:
					"bush":
						if not kit.has("bush"):
							continue
						var bs := (0.5 + sr.randf() * 0.35) * big
						bushes.append(Transform3D(Basis(Vector3.UP, sr.randf() * TAU).scaled(Vector3.ONE * bs), w3(c, ground_h(c) - 3.0)))
						mark.call(c, 30.0 * bs, 2)
					"heather":
						var hs2 := (0.7 + sr.randf() * 0.4) * big
						pines_b.append(Transform3D(basis_for.call(sr.randf() * TAU, hs2), w3(c, ground_h(c) - 3.0)))
						mark.call(c, 30.0 * hs2, 2)
					"young":
						if not free.call(c):   # a young tree is too tall for a tower's infield
							continue
						var ys := (0.38 + sr.randf() * 0.17) * big
						(pines_a if sr.randf() < 0.5 or String(th.get("kit", "")) == "sand" else pines_b).append(Transform3D(basis_for.call(sr.randf() * TAU, ys), w3(c, ground_h(c) - 3.0)))
						mark.call(c, 40.0 * ys, 2)
					"stones":
						if dr < clear_r + 45.0:   # room for the outer stones too
							continue
						# two or three stones lying together, the biggest in the middle
						var n3 := 2 + sr.randi() % 2
						for i in n3:
							var a := sr.randf() * TAU
							var sp: Vector2 = c + (Vector2(cos(a), sin(a)) * (14.0 + sr.randf() * 16.0) * big if i > 0 else Vector2.ZERO)
							var ss := (0.42 - 0.1 * i + sr.randf() * 0.1) * big
							rocks.append(Transform3D(Basis(Vector3.UP, sr.randf() * TAU).scaled(Vector3(ss * 1.3, ss * 0.75, ss)), w3(sp, ground_h(sp) - 3.0)))
						mark.call(c, 40.0 * big, 2)
			yy += st2
	for key in ["a", "b"]:
		var list: Array = pines_a if key == "a" else pines_b
		var vars: Array = kit.get(key + "_var", [])
		if vars.is_empty():
			_multi(kit[key], list, kit.get("mat_" + key))
			continue
		# colour variants of the same tree ([mesh, share in %]), dealt by a hash of the spot
		var lots: Array = []
		for v in vars:
			lots.append([])
		for xf: Transform3D in list:
			var roll := absi(hash(Vector2i(int(xf.origin.x * 100.0), int(xf.origin.z * 100.0)))) % 100
			var pick := 0
			while pick < vars.size() - 1 and roll >= int(vars[pick][1]):
				roll -= int(vars[pick][1])
				pick += 1
			lots[pick].append(xf)
		for k in vars.size():
			if not lots[k].is_empty():
				_multi(vars[k][0], lots[k], kit.get("mat_" + key))
	_multi(kit["hut"], shacks, kit.get("mat"))
	_multi(kit["rock"], rocks, kit.get("mat"))
	if not logs.is_empty():
		_multi(kit["log"], logs, kit.get("mat"))
	if not bushes.is_empty():
		_multi(kit["bush"], bushes, kit.get("mat_bush", kit.get("mat")))
	if premium and quality >= 2 and kit.has("chimney"):
		for xf: Transform3D in shacks:
			dyn_root.add_child(Premium.smoke(xf * (kit["chimney"] as Vector3)))

# ---------------------------------------------------------------- clean-look scenery
# Simple shapes in a few calm tones (Guillaume, 2026-12-03: the clean look, with "some inspiration
# from the esthetics of art of rally"): each kind of tree in two or three close tones plus a rare
# warm one, so the woods read as soft masses of colour. The shapes keep their irregularities (his
# words: "the blobs should not be round and symmetrical but faceted at random"): leafy masses,
# boulders and bushes are gem-cut (`_cc_gem`: convex, with flat, fairly even, many-sided facets;
# his words again: "closer to regular shapes", "not rectangular, but mostly convex"), conifer
# skirts and stone stacks are near-regular rings of flat facets, a different shape per tone.
# Only trunks, cacti and the towers are smooth.
const CC_SIDES := 14

# A surface of revolution with smooth shading. prof: Vector2(radius, height) from the bottom up;
# cols: one colour per span between two profile points (crisp colour bands). Spans meeting at a
# sharp corner keep their own normals (a tier's edge stays crisp), the others blend.
static func _lathe(st: SurfaceTool, prof: Array, cols: Array, off := Vector3.ZERO, sides := CC_SIDES) -> void:
	var sn: Array = []   # each span's normal in (radial, up)
	for i in prof.size() - 1:
		var d: Vector2 = prof[i + 1] - prof[i]
		sn.append(Vector2(d.y, -d.x).normalized())
	for i in prof.size() - 1:
		var n0: Vector2 = sn[i]
		var n1: Vector2 = sn[i]
		if i > 0 and (sn[i - 1] as Vector2).dot(sn[i]) > 0.6:
			n0 = ((sn[i - 1] as Vector2) + sn[i]).normalized()
		if i < sn.size() - 1 and (sn[i + 1] as Vector2).dot(sn[i]) > 0.6:
			n1 = ((sn[i + 1] as Vector2) + sn[i]).normalized()
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		st.set_color(cols[i])
		for k in sides:
			var d0 := Vector2(cos(TAU * k / sides), sin(TAU * k / sides))
			var d1 := Vector2(cos(TAU * (k + 1) / sides), sin(TAU * (k + 1) / sides))
			var q := []
			if a.x > 0.001:
				q.append_array([[a, d0, n0], [a, d1, n0], [b, d1, n1]])
			if b.x > 0.001:
				q.append_array([[a, d0, n0], [b, d1, n1], [b, d0, n1]])
			for v in q:
				var pr: Vector2 = v[0]
				var dr: Vector2 = v[1]
				var nr: Vector2 = v[2]
				st.set_normal(Vector3(dr.x * nr.x, nr.y, dr.y * nr.x).normalized())
				st.add_vertex((Vector3(dr.x * pr.x, pr.y, dr.y * pr.x) + off) * U)

# Flat facets between rings of points (each ring: the same number of Vector3, going round the
# axis). A ring whose points all coincide makes a tip. cols: one colour per band; a band's
# facets vary a touch in tone (vary), so no two catch the light alike.
static func _facets(st: SurfaceTool, rings: Array, cols: Array, rng: RandomNumberGenerator, vary := 0.05) -> void:
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var n := r0.size()
		var mid := Vector3.ZERO
		for v: Vector3 in r0:
			mid += v / n
		for k in n:
			var k1 := (k + 1) % n
			for tri in [[r0[k], r0[k1], r1[k1]], [r0[k], r1[k1], r1[k]]]:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var nrm := (b - a).cross(c - a)
				if nrm.length_squared() < 0.0001:
					continue
				nrm = nrm.normalized()
				var out := (a + b + c) / 3.0 - mid
				if nrm.dot(Vector3(out.x, 0.0, out.z)) < 0.0 or (absf(nrm.y) > 0.98 and nrm.y * (r1[0].y - r0[0].y) < 0.0):
					nrm = -nrm
				var col: Color = cols[i]
				var t := rng.randf_range(-vary, vary)
				st.set_color(col.lightened(t) if t > 0.0 else col.darkened(-t))
				st.set_normal(nrm)
				for v: Vector3 in tri:
					st.add_vertex(v * U)

# a ring of `sides` points round `c` at radius r, each pushed in or out and turned a little
static func _rough_ring(c: Vector3, r: float, sides: int, rng: RandomNumberGenerator, rough: float, rot := 0.0, turn := 0.22) -> Array:
	var out: Array = []
	for k in sides:
		var a := rot + TAU * (k + rng.randf_range(-turn, turn)) / sides
		var rr := r * (1.0 + rng.randf_range(-rough, rough))
		out.append(c + Vector3(cos(a) * rr, rng.randf_range(-rough, rough) * r * 0.25, sin(a) * rr))
	return out

# A leafy mass cut like a gem: a convex volume of flat, mostly even, many-sided facets (Guillaume:
# facets "closer to regular shapes", "not rectangular, but mostly convex"). It is what is left of
# a ball after n flat cuts spread evenly round it, each a little off its place and depth, so no two
# masses match and none is a symmetrical ball. ky flattens it; floor_y (if set) cuts it off flat.
static func _cc_gem(st: SurfaceTool, c: Vector3, r: float, ky: float, col: Color, rng: RandomNumberGenerator, n := 16, rough := 0.1, floor_y := -INF) -> void:
	var nrm: Array = []
	var dist: Array = []
	var spin := rng.randf() * TAU
	for k in n:
		var y := 1.0 - 2.0 * (k + 0.5) / n
		var rad := sqrt(1.0 - y * y)
		var a := spin + k * 2.39996
		var d := Vector3(cos(a) * rad, y, sin(a) * rad) + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * rough
		nrm.append(d.normalized())
		dist.append(r * (1.0 + rng.randf_range(-rough, rough) * 0.6))
	if floor_y > -INF:
		nrm.append(Vector3.DOWN)
		dist.append(-floor_y / ky)
	for i in nrm.size():
		var ni: Vector3 = nrm[i]
		var u := ni.cross(Vector3.UP if absf(ni.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := ni.cross(u)
		var o: Vector3 = ni * float(dist[i])
		var poly: Array = [o + (u + v) * r * 4.0, o + (v - u) * r * 4.0, o - (u + v) * r * 4.0, o + (u - v) * r * 4.0]
		for j in nrm.size():
			if j == i or poly.size() < 3:
				continue
			var nj: Vector3 = nrm[j]
			var dj: float = dist[j]
			var cut: Array = []
			for q in poly.size():
				var a: Vector3 = poly[q]
				var b: Vector3 = poly[(q + 1) % poly.size()]
				var da := a.dot(nj) - dj
				var db := b.dot(nj) - dj
				if da <= 0.0:
					cut.append(a)
				if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
					cut.append(a.lerp(b, da / (da - db)))
			poly = cut
		if poly.size() < 3:
			continue
		var fn := Vector3(ni.x, ni.y / ky, ni.z).normalized()
		var tone := fn.y * 0.1 + rng.randf_range(-0.025, 0.025)
		st.set_color(col.lightened(tone) if tone > 0.0 else col.darkened(-tone))
		st.set_normal(fn)
		for q in range(1, poly.size() - 1):
			var tri := [poly[0], poly[q], poly[q + 1]]
			var w := ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3))
			if w.dot(ni) > 0.0:
				tri = [poly[0], poly[q + 1], poly[q]]
			for p: Vector3 in tri:
				st.add_vertex((c + Vector3(p.x, p.y * ky, p.z)) * U)

# a broadleaf tree: a short trunk under a gem-cut crown with a smaller one set off to a side
static func cc_round_tree(h: float, r: float, leaf: Color, trunk: Color, seed_ := 1) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_lathe(st, [Vector2(r * 0.17, 0.0), Vector2(r * 0.12, h * 0.5)], [trunk], Vector3.ZERO, 6)
	_cc_gem(st, Vector3(0, h * 0.6, 0), r, 0.82, leaf, rng, 18)
	var a := rng.randf() * TAU
	var d := r * rng.randf_range(0.45, 0.6)
	_cc_gem(st, Vector3(cos(a) * d, h * rng.randf_range(0.72, 0.84), sin(a) * d), r * rng.randf_range(0.55, 0.66), 0.88, leaf, rng, 12)
	return st.commit()

# a conifer: tiers stacked on a trunk, each an uneven skirt of flat facets with a crisp lower
# edge; `cap` (snow) lies on the upper part of every tier, its line ragged
static func cc_conifer(tiers: int, h: float, r: float, leaf: Color, trunk: Color, cap = null, seed_ := 1) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_lathe(st, [Vector2(r * 0.15, 0.0), Vector2(r * 0.11, h * 0.25)], [trunk], Vector3.ZERO, 6)
	# Folded paper skirts (Guillaume, 2026-12-04, of a paper-craft tree: "I like this shape for the
	# pine trees", then "I don't want to shade the pine trees so they look the reference, I want you
	# to shape them like so"): the shape is all in the geometry, one tone per tier, no painted
	# pattern. A wide tree of stacked paper cones: each tier is a skirt of eight flat panels meeting
	# at crisp folds, flaring well past the tier above and tucked under it, its hem cut in a
	# scallop so the folds droop into points. Lower tiers are taller and wider.
	# The hem is a real wave (Guillaume, 2026-12-04: "I want the edge to go up and down when going
	# around the tree", not a level rim with shaded triangles): its points sit low and high in
	# turn, on the tier's own cone, so every panel is one flat triangle from the tier's tip down
	# to a slanting edge. Nothing is cut into a panel and no underside shows from above.
	var sides := 10
	var n_t := tiers + 1
	var y0 := h * 0.1
	var lean := Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.03, 0.03)) * r
	var turn0 := rng.randf() * TAU
	var wsum := 0.0
	for t in n_t:
		wsum += lerpf(1.25, 0.8, float(t) / (n_t - 1))
	var y := y0
	for t in n_t:
		var f := float(t) / (n_t - 1)
		var step := (h - y0) * 0.86 * lerpf(1.25, 0.8, f) / wsum   # rise to the next hem
		var tall := step * 1.7                                      # the tier's own height
		var rr := r * 1.3 * lerpf(1.0, 0.3, f)
		var last := t == n_t - 1
		var axis := lean * t
		var apex := axis + lean + Vector3(0, h if last else y + tall, 0)
		var rot := turn0 + (TAU / sides) * 0.5 * t + rng.randf_range(-0.1, 0.1)
		# Each tier is a full skirt: a narrow ring near its top and a wide hem whose points keep
		# their reach and only move up and down, so the faces stay wide all the way down and the
		# tier below fills the view behind a raised edge (Guillaume, 2026-12-04: "I want the faces
		# to have some width as well, now it looks empty behind").
		var hem: Array = []
		var top: Array = []
		for k in sides:
			var a := rot + TAU * k / sides
			var out := Vector3(cos(a), 0, sin(a))
			var wave := -tall * 0.12 if k % 2 == 0 else tall * rng.randf_range(0.1, 0.14)
			hem.append(axis + out * rr * rng.randf_range(0.97, 1.03) * (1.0 if k % 2 == 0 else 0.93) + Vector3(0, y + wave, 0))
			top.append(apex if last else axis + lean + out * rr * 0.16 + Vector3(0, y + tall, 0))
		var inner := axis + Vector3(0, y - tall * 0.2, 0)
		var tone := leaf.lightened(0.03 * t)
		for k in sides:
			var c0: Vector3 = hem[k]
			var c1: Vector3 = hem[(k + 1) % sides]
			var t0: Vector3 = top[k]
			var t1: Vector3 = top[(k + 1) % sides]
			var away := (c0 + c1) * 0.5 - axis
			away.y = 0.0
			if cap != null:
				# snow lies on the upper part of each face, its edge following the wave
				var s0 := c0.lerp(t0, 0.5)
				var s1 := c1.lerp(t1, 0.5)
				_cc_panel(st, [c0, c1, s1, s0], tone, away)
				_cc_panel(st, [s0, s1, t1, t0] if not last else [s0, s1, apex], cap as Color, away)
			else:
				_cc_panel(st, [c0, c1, t1, t0] if not last else [c0, c1, apex], tone, away)
			# the underside closes the skirt in the tier's own tone, so the tree is solid from any side
			_cc_panel(st, [c1, c0, inner], tone.darkened(0.08), Vector3.DOWN)
		y += step
	return st.commit()

# one flat panel (a fan from its first point) in one tone, lit as the flat face it is
static func _cc_panel(st: SurfaceTool, pts: Array, col: Color, away: Vector3) -> void:
	var a: Vector3 = pts[0]
	var nrm := Vector3.ZERO
	for k in range(1, pts.size() - 1):
		nrm += ((pts[k] as Vector3) - a).cross((pts[k + 1] as Vector3) - a)
	if nrm.length_squared() < 0.0001:
		return
	nrm = nrm.normalized()
	if nrm.dot(away) < 0.0:
		nrm = -nrm   # `away` says which side is the outside
	for k in range(1, pts.size() - 1):
		for v: Vector3 in [a, pts[k], pts[k + 1]]:
			st.set_color(col)
			st.set_normal(nrm)
			st.add_vertex(v * U)

# a boulder: a low gem-cut stone sitting flat on the ground (the instance stretches it)
static func cc_boulder(stone: Color, top: Color, seed_ := 5) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_cc_gem(st, Vector3(0, 6, 0), 40.0, 0.62, stone.lerp(top, 0.35), rng, 13, 0.12, -10.0)
	return st.commit()

static func cc_bush(r: float, leaf: Color, seed_ := 3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_cc_gem(st, Vector3(0, r * 0.3, 0), r, 0.78, leaf, rng, 12, 0.1, -r * 0.4)
	_cc_gem(st, Vector3(r * 0.8, r * 0.2, r * 0.3), r * 0.64, 0.78, leaf, rng, 10, 0.1, -r * 0.3)
	return st.commit()

# a smooth tube along a path, closed by a rounded tip at its last point
static func _tube(st: SurfaceTool, pts: Array, r: float, col: Color, sides := 9) -> void:
	var path: Array = pts.duplicate()
	var last: Vector3 = path[path.size() - 1]
	var dir_end: Vector3 = (last - (path[path.size() - 2] as Vector3)).normalized()
	var rad: Array = []
	for k in path.size():
		rad.append(r)
	rad[rad.size() - 1] = r * 0.9
	path.append(last + dir_end * r * 0.55)
	rad.append(r * 0.6)
	path.append(last + dir_end * r * 0.8)
	rad.append(0.0)
	var rings: Array = []
	var side := Vector3(0, 0, 1)
	for k in path.size():
		var t: Vector3 = ((path[mini(k + 1, path.size() - 1)] as Vector3) - (path[maxi(k - 1, 0)] as Vector3)).normalized()
		var u := side.cross(t).normalized()
		var ring: Array = []
		for j in sides:
			var a := TAU * j / sides
			var n := u * cos(a) + side * sin(a)
			ring.append([(path[k] as Vector3) + n * float(rad[k]), n if k < path.size() - 2 else (n * 0.6 + t * 0.8).normalized()])
		rings.append(ring)
	st.set_color(col)
	for k in rings.size() - 1:
		for j in sides:
			var j1 := (j + 1) % sides
			var q := [rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k][j], rings[k + 1][j1], rings[k + 1][j]]
			for v in q:
				st.set_normal(v[1])
				st.add_vertex((v[0] as Vector3) * U)

# sand: a cactus, a round-topped column with two arms that bend up out of it
static func cc_cactus(h: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := h * 0.1
	var hi := col.lightened(0.1)
	_lathe(st, [Vector2(r, 0.0), Vector2(r, h - r), Vector2(r * 0.87, h - r * 0.5), Vector2(r * 0.5, h - r * 0.13), Vector2(0.0, h)],
		[col, col, hi, hi], Vector3.ZERO, 10)
	for sd: float in [1.0, -1.0]:
		var ay := h * (0.38 if sd > 0 else 0.52)
		var ax := r * 2.3 * sd
		var ar := r * 0.66
		_tube(st, [Vector3(0, ay, 0), Vector3(ax * 0.6, ay, 0), Vector3(ax * 0.9, ay + ar * 0.5, 0), Vector3(ax, ay + ar * 1.5, 0), Vector3(ax, ay + h * 0.3, 0)], ar, col)
	return st.commit()

# rock: a stack of worn stone slabs, each an uneven drum with a flat lit top, set a little askew
static func cc_stack(h: float, r: float, col: Color, seed_ := 1) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var y := 0.0
	var rr := r
	for k in 4:
		var hh := h * (0.34 - k * 0.05) * rng.randf_range(0.85, 1.15)
		var c := col.lightened(0.04 * k)
		var o := Vector3(rng.randf_range(-0.14, 0.14) * r, 0, rng.randf_range(-0.14, 0.14) * r)
		var sides := 6 + rng.randi() % 2
		var lo := _rough_ring(o + Vector3(0, y, 0), rr, sides, rng, 0.05, k * 0.8, 0.1)
		var hi_: Array = []
		var cen: Array = []
		for p: Vector3 in lo:
			hi_.append(Vector3(o.x + (p.x - o.x) * 0.9, y + hh, o.z + (p.z - o.z) * 0.9))
			cen.append(o + Vector3(0, y + hh, 0))
		_facets(st, [lo, hi_, cen], [c, c.lightened(0.14)], rng, 0.04)
		y += hh
		rr *= 0.74
	return st.commit()

# The clean look's trees, rocks and bushes for the worlds that have them (the kit keeps its huts,
# logs, densities and materials). "a_var" / "b_var": [mesh, share in %] colour variants.
const CC_SCENERY := {
	"forest": {
		"round": [[Color("#4f8a3f"), 46], [Color("#629a45"), 34], [Color("#86ad4c"), 12], [Color("#d9b458"), 8]],
		"conifer": [[Color("#2f6b55"), 60], [Color("#3c7a5c"), 40]],
		"trunk": Color("#7a5a44"), "stone": Color("#8d9189"), "stone_top": Color("#a9ad9f"), "bush": Color("#5c9443"),
	},
	"snow": {
		"conifer": [[Color("#2c6660"), 50], [Color("#316c64"), 50]], "conifer_b": [[Color("#3a7a6c"), 50], [Color("#35736a"), 50]],
		"trunk": Color("#7a5a4a"), "cap": Color("#fbfcfd"), "stone": Color("#8b93a8"), "stone_top": Color("#f4f6f9"),
	},
	"sand": {
		"cactus": [[Color("#5a9070"), 55], [Color("#6fa27a"), 45]],
		"stone": Color("#c98a5e"), "stone_top": Color("#e2ae80"),
	},
	"rock": {
		"stack": [[Color("#7c7f86"), 50], [Color("#8a8a88"), 38], [Color("#9a8676"), 12]],
		"heather": [[Color("#9a78ac"), 45], [Color("#b488b0"), 25], [Color("#7d9460"), 30]],
		"stone": Color("#76797a"), "stone_top": Color("#9a9d98"),
	},
}
func _cc_scenery(kit: Dictionary) -> void:
	var name := String(th["props"])
	if not CC_SCENERY.has(name):
		return
	var S: Dictionary = CC_SCENERY[name]
	var ao := func(m: ArrayMesh) -> ArrayMesh: return base_ao(m, 45.0, 0.8)
	var a: Array = []
	var b: Array = []
	match name:
		"forest":
			for v in S["round"]:
				a.append([ao.call(cc_round_tree(165.0, 54.0, v[0], S["trunk"], 11 + a.size() * 7)), v[1]])
			for v in S["conifer"]:
				b.append([ao.call(cc_conifer(3, 215.0, 54.0, v[0], S["trunk"], null, 5 + b.size() * 3)), v[1]])
			kit["bush"] = base_ao(cc_bush(30.0, S["bush"]), 30.0, 0.85)
		"snow":
			for v in S["conifer"]:
				a.append([ao.call(cc_conifer(3, 165.0, 50.0, v[0], S["trunk"], S["cap"], 11 + a.size() * 7)), v[1]])
			for v in S["conifer_b"]:
				b.append([ao.call(cc_conifer(4, 235.0, 58.0, v[0], S["trunk"], S["cap"], 5 + b.size() * 3)), v[1]])
		"sand":
			for v in S["cactus"]:
				a.append([ao.call(cc_cactus(140.0, v[0])), v[1]])
		"rock":
			for v in S["stack"]:
				a.append([ao.call(cc_stack(250.0, 58.0, v[0], 3 + a.size() * 5)), v[1]])
			for v in S["heather"]:
				b.append([base_ao(cc_bush(26.0, v[0], 3 + b.size()), 30.0, 0.85), v[1]])
	for pair in [["a", a], ["b", b]]:
		if not (pair[1] as Array).is_empty():
			kit[pair[0]] = pair[1][0][0]
			kit[pair[0] + "_var"] = pair[1]
	kit["rock"] = ao.call(cc_boulder(S["stone"], S["stone_top"]))

# the scenery of each theme: two kinds of "tree", a hut, a rock, and how dense
func _prop_kit() -> Dictionary:
	if premium and th.has("rim") and String(th["props"]) != "snow":
		return _premium_kit()
	match String(th["props"]):
		"forest":
			return { "a": _leafy_mesh(170.0, 52.0, COL_LEAF), "b": _pine_mesh(4, 210.0, 56.0, false),
				"hut": _shack_mesh(COL_WOOD, COL_MOSS, Color("#4a3a2a")), "rock": _rock_mesh(COL_ROCK, COL_MOSS),
				"density": 0.6, "rocks": 0.04 }
		"rock":
			return { "a": _spire_mesh(260.0, 60.0, Color("#6a6b6a")), "b": _shrub_mesh(26.0, Color("#6f8a48")),
				"hut": _hut_mesh(Color("#8a8a84"), Color("#4f5258")), "rock": _rock_mesh(Color("#7d8078"), Color("#6f8a48")),
				"density": 0.12, "rocks": 0.11 }
		"sand":
			return { "a": _cactus_mesh(140.0, Color("#5f8f4a")), "b": _palm_mesh(220.0, Color("#5f9a3e")),
				"hut": _hut_mesh(Color("#d9a874"), Color("#b98858")), "rock": _rock_mesh(Color("#c08a58"), Color("#d9a874")),
				"density": 0.06, "rocks": 0.05 }
	if premium and th.has("pine"):
		var rim: Color = th["rim"]
		return { "a": Premium.pine(4, 160.0, 50.0, th, 11), "b": Premium.pine(5, 230.0, 58.0, th, 23),
			"hut": _shack_mesh(th["wood"], th["roof"], th["shingle"]), "rock": Premium.boulder(th, 5),
			"mat_a": Premium.prop_mat(rim, 0.05, 1.6), "mat_b": Premium.prop_mat(rim, 0.06, 2.3),
			"mat": Premium.prop_mat(rim), "chimney": Vector3(0, 128, 0) * U,
			"log": base_ao(Premium.fallen_log(th, 7), 20.0, 0.7), "density": 0.35, "rocks": 0.035 }
	return { "a": _pine_mesh(3, 150.0, 48.0), "b": _pine_mesh(4, 210.0, 56.0),
		"hut": _shack_mesh(), "rock": _rock_mesh(), "density": 0.35, "rocks": 0.035 }

# the premium look of the forest, sand and rock worlds: the same shapes in the world's
# curated colours, gradient-shaded, with a sky rim light, and the trees swaying
func _premium_kit() -> Dictionary:
	var rim: Color = th["rim"]
	var G := Premium.gradient
	var still := Premium.prop_mat(rim)
	match String(th["props"]):
		"forest":
			return { "a": G.call(_leafy_mesh(170.0, 52.0, th["leaf"]), 220.0, 0.7, 1.0), "b": G.call(_pine_mesh(4, 210.0, 56.0, false), 230.0),
				"hut": G.call(_shack_mesh(th["wood"], th["roof"], th["shingle"]), 110.0, 0.8, 1.08),
				"rock": G.call(_rock_mesh(th["stone"][0], th["moss"]), 34.0),
				"mat_a": Premium.prop_mat(rim, 0.06, 2.0), "mat_b": Premium.prop_mat(rim, 0.06, 2.3), "mat": still,
				"chimney": Vector3(0, 128, 0) * U, "log": base_ao(Premium.fallen_log(th, 7), 20.0, 0.7), "density": 0.6, "rocks": 0.04,
				"bush": base_ao(G.call(_shrub_mesh(30.0, th["leaf_b"].lightened(0.06)), 40.0, 0.7, 1.12), 30.0, 0.7),
				"mat_bush": Premium.prop_mat(rim, 0.03, 0.5) }
		"rock":
			return { "a": G.call(_spire_mesh(260.0, 60.0, th["spire"]), 260.0, 0.65, 1.15, 0.1), "b": G.call(_shrub_mesh(26.0, th["heather"]), 40.0),
				"hut": G.call(_shack_mesh(th["wall"], th["hut_roof"], th["hut_roof"].darkened(0.25)), 110.0, 0.8, 1.08),
				"chimney": Vector3(0, 128, 0) * U,
				"rock": G.call(_rock_mesh(th["stone"][0], th["moss"]), 34.0, 0.65, 1.15, 0.1),
				"mat_a": still, "mat_b": Premium.prop_mat(rim, 0.03, 0.4), "mat": still,
				"log": base_ao(Premium.fallen_log(th, 7), 20.0, 0.7), "density": 0.12, "rocks": 0.11 }
		_:
			return { "a": G.call(_cactus_mesh(140.0, th["cactus"]), 160.0), "b": G.call(Premium.palm(220.0, th, 5), 240.0, 0.75, 1.05),
				"hut": G.call(_adobe_mesh(th["wall"], th["hut_roof"]), 80.0, 0.85, 1.05),
				"rock": G.call(_rock_mesh(th["stone"][0], th["stone"][1]), 34.0, 0.65, 1.15, 0.1),
				"mat_a": still, "mat_b": Premium.prop_mat(rim, 0.08, 2.4), "mat": still,
				"log": base_ao(Premium.fallen_log(th, 7), 20.0, 0.7), "density": 0.06, "rocks": 0.05 }

# Graphics quality (Settings "quality"): 0 Low, 1 Medium, 2 High.
#   Low:    3D drawn at 70% resolution, no shadows, glow, weather, MSAA or release wind, half the trees
#   Medium: 3D at 85% resolution, shadows (2048 map, soft edges), glow, weather, 2x MSAA
#   High:   full resolution, everything on, sharper and softer shadows (4096 map)
# The UI is always drawn at full resolution. Tree count changes on the next track load.
var quality := 2
var effects_on := true
# Low draws without shadows or MSAA, so every material needs other shader versions than
# Medium and High; the first frame drawn in a new set compiles them all (a ~1-2 s freeze).
# _drawn_sets remembers which sets this run has drawn, so main can cover that first switch.
var _drawn_sets := {}
static func shader_set(q: int) -> int:
	return 0 if q <= 0 else 1
func quality_compiles(q: int) -> bool:
	return not _drawn_sets.has(shader_set(q))
func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	_drawn_sets[shader_set(quality)] = true
	effects_on = quality > 0
	var sh := shadow_setup(quality)
	light.shadow_enabled = sh["on"]
	env.glow_enabled = quality > 0 and not proto_cc
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.7, 0.85, 1.0][quality]
	vp.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
	if sh["on"]:
		RenderingServer.directional_shadow_atlas_set_size(4096 if proto_cc else sh["map"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD if proto_cc else sh["filter"])
	if proto_cc and quality > 0:
		vp.msaa_3d = Viewport.MSAA_4X   # clean look: hard shadow edges, smoother outlines

# Shadow map per quality: its size in pixels and the edge filter. Hard (unfiltered) edges
# showed every shadow-map pixel as a stair step, so Medium and High both filter them.
# Set at run time, not in project.godot, so installed apps keep their APK.
static func shadow_setup(q: int) -> Dictionary:
	match q:
		0: return { "on": false, "map": 2048, "filter": RenderingServer.SHADOW_QUALITY_HARD }
		1: return { "on": true, "map": 2048, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW }
		_: return { "on": true, "map": 4096, "filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM }

# How far from the camera the sun's shadows reach, for a camera `dist` metres from what it
# looks at. The shadow map covers that range, so the shorter it is the sharper the shadows.
# The gameplay camera's farthest visible ground is ~1.2x dist deep (top corners of the screen,
# 20:9 or narrower); 1.5x leaves room for land below the road. Low cinematic shots see far
# into the distance, so they blend up to 2.2x (cine weight w).
# The range moves in fixed steps (x1.25) and only steps down once it is clearly too big: a
# range that changed every frame (the camera eases its zoom) resized the shadow pixels each
# frame, so shadow edges crawled and flickered while racing.
const SHADOW_STEP := 1.25
const SHADOW_MIN := 20.0
const SHADOW_MAX := 200.0
static func shadow_range(dist: float, w: float, current: float) -> float:
	var need := clampf(dist * lerpf(1.5, 2.2, w), SHADOW_MIN, SHADOW_MAX)
	if need <= current and need >= current / SHADOW_STEP * 0.95:
		return current
	var n := ceilf(log(need / SHADOW_MIN) / log(SHADOW_STEP) - 0.001)
	return minf(SHADOW_MIN * pow(SHADOW_STEP, maxf(n, 0.0)), SHADOW_MAX)

# Release feel: a GOOD or PERFECT release sends a light gust of wind past the car (thin
# streaks along its sides and over the roof, left hanging so the car pulls away from them; not
# on Low graphics) and opens the view a little. A release with no grade gets neither: letting
# go adds no speed (a simulation, not an arcade racer), so the effects reward the line, they
# don't sell a speed kick (Guillaume, 2026-12-12: "only on GOOD and PERFECT, softer").
const WIND_MAX := 48
const WIND_LIFE := 0.32
# wind strength by release grade (Race.release_grade); no grade, no wind
const WIND_BY_GRADE := { "": 0.0, "good": 0.6, "perfect": 0.9 }
# the view widens for a moment (a wider lens, the camera pulled in a little so the car keeps
# its size). Camera only, so it costs nothing to draw; eased out by the cinematic shots.
const WIDEN_DEG := 4.5
const WIDEN_BY_GRADE := { "": 0.0, "good": 0.6, "perfect": 1.0 }
const WIDEN_RISE := 0.07     # s to open up
const WIDEN_FALL := 0.5      # s (time constant) to settle back
const WIDEN_KEEP := 0.7      # how much of the car's size the pull-in keeps (1 = all)
var widen := 0.0             # strength of the last release's widening, 0..1
var widen_t := 9.0           # seconds since it
var wind := {}
var _wind_pool: Array = []
var _wind_mats: Array = []     # a few alpha steps, shared (no per-instance colours, see _build_fx)
var _winds: Array = []         # {p: Vector3, dir: Vector3, len, life}
var _wind_acc := {}            # human -> fractional streaks owed
func kick_release(human: int, grade := "") -> void:
	if WIND_BY_GRADE.get(grade, 0.0) <= 0.0:
		return   # no grade: nothing
	wind[human] = maxf(float(wind.get(human, 0.0)), WIND_BY_GRADE[grade])
	widen = WIDEN_BY_GRADE.get(grade, 0.0)
	widen_t = 0.0

# extra field of view (degrees) t seconds after a release of strength k
static func widen_deg(k: float, t: float) -> float:
	if k <= 0.0 or t < 0.0:
		return 0.0
	return WIDEN_DEG * k * (1.0 - exp(-t / WIDEN_RISE * 3.0)) * exp(-t / WIDEN_FALL)

# the node of car k (race.cars order): the release grade rides over it
func car_node(k: int) -> Node3D:
	return car_nodes[k]["root"] if k >= 0 and k < car_nodes.size() else null

# streaks in the air right now (demo screenshots)
func wind_count() -> int:
	return _winds.size()

func _build_wind() -> void:
	_wind_pool.clear()
	_winds.clear()
	if _wind_mats.is_empty():
		for k in 5:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.93, 0.97, 1.0, 0.16 * (k + 1))
			m.no_depth_test = false
			_wind_mats.append(m)
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	for k in WIND_MAX:
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dyn_root.add_child(mi)
		_wind_pool.append(mi)

# called per human car from sync: new streaks while its wind lasts
func _wind_car(c, y: float, dt: float) -> void:
	var a: float = wind.get(c.human, 0.0)
	if a <= 0.0:
		return
	a *= exp(-2.2 * dt)
	wind[c.human] = a if a > 0.03 else 0.0
	var spd: float = c.vel.length()
	if quality == 0 or spd < 150.0 or c.air > 0.0 or c.fall > 0.0:
		return
	var owed: float = _wind_acc.get(c.human, 0.0) + dt * 70.0 * a
	var fwd: Vector2 = c.vel / spd
	var side := Vector2(-fwd.y, fwd.x)
	while owed >= 1.0:
		owed -= 1.0
		if _winds.size() >= WIND_MAX:
			_winds.pop_front()
		# along either flank or just over the roof, from the nose back
		var lat := (randf() * 2.0 - 1.0) * 34.0
		var up := 6.0 + randf() * 22.0 if absf(lat) > 22.0 else 26.0 + randf() * 8.0
		var p2: Vector2 = c.pos + side * lat + fwd * (randf() * 40.0 - 10.0)
		_winds.append({ "p": w3(p2, y + ROAD_Y + up), "dir": Vector3(fwd.x, 0, fwd.y),
			"len": (45.0 + randf() * 50.0) * clampf(spd / 600.0, 0.6, 1.3), "life": WIND_LIFE, "a": a })
	_wind_acc[c.human] = owed

func _update_wind(dt: float) -> void:
	var alive: Array = []
	for w in _winds:
		w["life"] -= dt
		if w["life"] > 0.0:
			alive.append(w)
	_winds = alive
	for k in _wind_pool.size():
		var mi: MeshInstance3D = _wind_pool[k]
		if k >= _winds.size():
			mi.visible = false
			continue
		var w: Dictionary = _winds[k]
		var t: float = w["life"] / WIND_LIFE              # 1 when born, 0 when gone
		var fade := sin(t * PI) * float(w["a"])          # in and out
		mi.material_override = _wind_mats[clampi(int(fade * 5.0), 0, 4)]
		var d: Vector3 = w["dir"]
		var len: float = float(w["len"]) * (0.5 + 0.5 * (1.0 - t)) * U   # stretches as it trails
		var b := Basis.looking_at(d, Vector3.UP) * Basis.from_scale(Vector3(3.0 * U, 1.5 * U, len))
		mi.transform = Transform3D(b, Vector3(w["p"]) - d * len * 0.5)
		mi.visible = fade > 0.03

# light weather round the camera focus, one CPU particle system of tiny quads:
# snowfall, falling leaves, drifting dust or blowing sand
var snowfall: CPUParticles3D
func _build_weather() -> void:
	snowfall = CPUParticles3D.new()
	if proto_cc:
		snowfall.visible = false   # clean look: nothing drifting over the picture
	var kind := String(th["weather"])
	var col := Color(1, 1, 1, 0.85)
	var size := 0.1
	snowfall.amount = 150
	snowfall.lifetime = 4.5
	snowfall.direction = Vector3(0.35, -1.0, 0.15)
	snowfall.spread = 12.0
	snowfall.initial_velocity_min = 0.9
	snowfall.initial_velocity_max = 1.5
	snowfall.gravity = Vector3(0, -0.3, 0)
	match kind:
		"leaves":
			snowfall.amount = 45
			snowfall.lifetime = 6.0
			snowfall.direction = Vector3(0.5, -1.0, 0.2)
			snowfall.spread = 30.0
			snowfall.initial_velocity_min = 0.5
			snowfall.initial_velocity_max = 0.9
			snowfall.gravity = Vector3(0.1, -0.15, 0)
			size = 0.16
			var g := Gradient.new()
			g.set_color(0, Color("#d98a2b"))
			g.set_color(1, Color("#e8c34a"))
			g.add_point(0.5, Color("#9cb84a"))
			snowfall.color_initial_ramp = g
			col = Color(1, 1, 1, 1)
		"dust":
			snowfall.amount = 40
			snowfall.lifetime = 5.0
			snowfall.direction = Vector3(1.0, -0.15, 0.2)
			snowfall.initial_velocity_min = 0.6
			snowfall.initial_velocity_max = 1.1
			snowfall.gravity = Vector3(0, -0.05, 0)
			col = Color("#e8dccb", 0.55)
			size = 0.12
		"sand":
			snowfall.amount = 120
			snowfall.lifetime = 2.5
			snowfall.direction = Vector3(1.0, -0.08, 0.3)
			snowfall.spread = 6.0
			snowfall.initial_velocity_min = 3.0
			snowfall.initial_velocity_max = 4.5
			snowfall.gravity = Vector3(0, -0.2, 0)
			col = Color("#f3dcaa", 0.6)
			size = 0.07
	snowfall.preprocess = snowfall.lifetime
	snowfall.local_coords = false
	snowfall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snowfall.emission_box_extents = Vector3(14, 0.2, 9)
	snowfall.scale_amount_min = 0.6
	snowfall.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (0.6 if kind == "leaves" else 1.0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if premium and kind != "snow" and kind != "leaves":
		m.albedo_texture = Premium.soft_dot()   # soft round motes instead of squares
	if premium and kind == "snow":
		# soft round flakes of mixed sizes, falling slower, a few big ones close to the eye
		m.albedo_texture = Premium.soft_dot()
		q.size = Vector2(0.11, 0.11)
		snowfall.amount = 130
		snowfall.initial_velocity_min = 0.5
		snowfall.initial_velocity_max = 1.0
		snowfall.scale_amount_min = 0.3
		snowfall.scale_amount_max = 1.3
		snowfall.lifetime = 6.0
		snowfall.preprocess = 6.0
	if premium and kind == "leaves":
		# leaf-shaped, tumbling as they fall
		m.albedo_texture = Premium.leaf_tex()
		q.size = Vector2(0.13, 0.2)
		snowfall.angle_min = 0.0
		snowfall.angle_max = 360.0
		snowfall.angular_velocity_min = -90.0
		snowfall.angular_velocity_max = 90.0
		snowfall.scale_amount_min = 0.7
		snowfall.scale_amount_max = 1.2
	q.material = m
	snowfall.mesh = q
	snowfall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dyn_root.add_child(snowfall)

func _build_jumps() -> void:
	for j in track.jumps:
		var s0: float = j["s"]
		var st := Strip.new()
		var up := Vector3.UP
		# an icy crevasse under the gap, with glowing ice lips either side
		var steps := 6
		for k in steps:
			var sa := s0 + GAP * k / steps
			var sb := s0 + GAP * (k + 1) / steps
			var qa := track.point_at(sa); var qb := track.point_at(sb)
			var na := TrackData.perp(qa["dir"]); var nb := TrackData.perp(qb["dir"])
			var w := HW + KERB_W + RAIL_W
			st.quad(w3(qa["pos"] + na * w, 0.6), w3(qb["pos"] + nb * w, 0.6), w3(qb["pos"] - nb * w, 0.6), w3(qa["pos"] - na * w, 0.6), (th["gap_edge"] as Color).lerp(th["gap_mid"], 0.5 - 0.5 * cos(TAU * (k + 0.5) / steps)), up)
		for edge in [s0, s0 + GAP]:
			var q := track.point_at(edge)
			var n := TrackData.perp(q["dir"]) as Vector2
			var d: Vector2 = q["dir"]
			var h := track.height_at(edge) + ROAD_Y
			var w := HW + KERB_W
			st.quad(w3(q["pos"] + n * w - d * 8, h + 1), w3(q["pos"] + n * w + d * 8, h + 1), w3(q["pos"] - n * w + d * 8, h + 1), w3(q["pos"] - n * w - d * 8, h + 1), th["lip"], up)
		# packed-snow kicker with ice-blue chevrons
		var rs := 8
		for k in rs:
			var sa := s0 - RAMP_LEN + RAMP_LEN * k / rs
			var sb := s0 - RAMP_LEN + RAMP_LEN * (k + 1) / rs
			var qa := track.point_at(sa); var qb := track.point_at(sb)
			var na := TrackData.perp(qa["dir"]); var nb := TrackData.perp(qb["dir"])
			var ha := track.height_at(sa) + ROAD_Y + RAMP_H * float(k) / rs
			var hb := track.height_at(sb) + ROAD_Y + RAMP_H * float(k + 1) / rs
			var col: Color = th["ramp_a"] if k % 2 == 0 else th["ramp_b"]
			st.quad(w3(qa["pos"] + na * HW, ha), w3(qb["pos"] + nb * HW, hb), w3(qb["pos"] - nb * HW, hb), w3(qa["pos"] - na * HW, ha), col, up)
		var q_end := track.point_at(s0)
		var ne := TrackData.perp(q_end["dir"]) as Vector2
		var he := track.height_at(s0) + ROAD_Y
		st.quad(w3(q_end["pos"] + ne * HW, he), w3(q_end["pos"] + ne * HW, he + RAMP_H), w3(q_end["pos"] - ne * HW, he + RAMP_H), w3(q_end["pos"] - ne * HW, he), th["bank_face"], -Vector3(q_end["dir"].x, 0, q_end["dir"].y))
		var mi := MeshInstance3D.new()
		mi.mesh = st.st.commit()
		mi.material_override = _vert_mat
		static_root.add_child(mi)

# Boost strips: a dark plate a touch above the road with a row of glowing chevrons
# pointing the way to go. One mesh for all the plates and one for all the chevrons.
const BOOST_CHEVRONS := 3
func _build_boosts() -> void:
	if track.boosts.is_empty():
		return
	var plate := Strip.new()
	var chev := Strip.new()
	var up := Vector3.UP
	var pcol: Color = (th["road"] as Color).darkened(0.45)
	var ccol: Color = COL_CHALK
	for b in track.boosts:
		var s0: float = b["s"]
		var ln: float = b["len"]
		var off: float = b["off"]
		var hw: float = b["w"] / 2.0
		var at := func(u: float, v: float, lift: float) -> Vector3:
			var q := track.point_at(s0 + u)
			return w3(q["pos"] + TrackData.perp(q["dir"]) * (off + v), track.height_at(s0 + u) + ROAD_Y + lift)
		var steps := 4
		for k in steps:
			var ua := ln * k / steps
			var ub := ln * (k + 1) / steps
			plate.quad(at.call(ua, hw, 0.9), at.call(ub, hw, 0.9), at.call(ub, -hw, 0.9), at.call(ua, -hw, 0.9), pcol, up)
		# chevrons: two slanted bars meeting at the tip, pointing along the road
		var cl := ln / BOOST_CHEVRONS
		for k in BOOST_CHEVRONS:
			var w := hw * 0.72
			var u0 := cl * k + (cl - w * 0.8) * 0.5   # legs' back end
			var tip := u0 + w * 0.8
			var th_ := cl * 0.32
			for sd: float in [1.0, -1.0]:
				chev.quad(at.call(u0, sd * w, 1.4), at.call(u0 + th_, sd * w, 1.4), at.call(tip + th_, 0.0, 1.4), at.call(tip, 0.0, 1.4), ccol, up)
	var pm := MeshInstance3D.new()
	pm.mesh = plate.st.commit()
	pm.material_override = _vert_mat
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(pm)
	boost_mat = mat(Color.WHITE, false, 0.0)
	boost_mat.vertex_color_use_as_albedo = true
	boost_mat.emission_enabled = true
	boost_mat.emission = (th["lip"] as Color).lerp(COL_CHALK, 0.5)
	boost_mat.emission_energy_multiplier = 0.8
	var cm := MeshInstance3D.new()
	cm.mesh = chev.st.commit()
	cm.material_override = boost_mat
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(cm)

func _checker_tex(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for x in w:
		for y in h:
			img.set_pixel(x, y, COL_CHALK if (x + y) % 2 else Color("#151515"))
	return ImageTexture.create_from_image(img)

func _build_start() -> void:
	var q := track.point_at(track.start_s)
	var d: Vector2 = q["dir"]
	var h := track.height_at(track.start_s) + ROAD_Y + 0.8
	var cell := HW / 8.0
	var m := StandardMaterial3D.new()
	m.albedo_texture = _checker_tex(2, 16)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.8
	var qm := QuadMesh.new()
	qm.size = Vector2(cell * 2, HW * 2) * U
	qm.orientation = PlaneMesh.FACE_Y
	qm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.position = w3(q["pos"], h)
	mi.rotation.y = -d.angle()
	static_root.add_child(mi)
	# start gantry
	var g := Node3D.new()
	g.position = w3(q["pos"], track.height_at(track.start_s))
	g.rotation.y = -d.angle()
	var span := HW + KERB_W + RAIL_W + 14.0
	var gcol: Color = th.get("gantry", COL_TOWER)
	var old_detail := detail
	if premium:
		detail = 2   # bevelled posts and beam
	for side: float in [1.0, -1.0]:
		g.add_child(box(Vector3(14, 190, 14), gcol, Vector3(0, 95, span * side)))
		if premium:
			# a snow-capped stone footing for each post
			g.add_child(box(Vector3(30, 16, 30), th.get("stone", [COL_ROCK])[0], Vector3(0, 8, span * side)))
			g.add_child(box(Vector3(32, 5, 32), th["cap"], Vector3(0, 18, span * side)))
	var beam := box(Vector3(20, 34, span * 2 + 14), gcol, Vector3(0, 190, 0))
	detail = old_detail
	if premium:
		g.add_child(box(Vector3(24, 6, span * 2 + 18), th["cap"], Vector3(0, 209, 0)))
	g.add_child(beam)
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = _checker_tex(16, 2)
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for face in [1.0, -1.0]:
		var bq := QuadMesh.new()
		bq.size = Vector2(span * 2, 28) * U
		bq.material = bm
		var bqi := MeshInstance3D.new()
		bqi.mesh = bq
		bqi.position = Vector3(11 * face, 190, 0) * U
		bqi.rotation.y = PI / 2 * face
		g.add_child(bqi)
	static_root.add_child(g)
	if proto_cs:
		_cs_grandstand(span)

# circuit look: a grandstand full of fans beside the start line
static func _cs_box(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz * 0.5
	var faces := [[Vector3.UP, Vector3(1, 0, 0), Vector3(0, 0, 1)], [Vector3.DOWN, Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, 1, 0)], [Vector3.LEFT, Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3.BACK, Vector3(0, 1, 0), Vector3(1, 0, 0)], [Vector3.FORWARD, Vector3(1, 0, 0), Vector3(0, 1, 0)]]
	for f in faces:
		var n: Vector3 = f[0]
		var a: Vector3 = f[1]
		var b: Vector3 = f[2]
		var o := c + n * h
		var ea := a * h
		var eb := b * h
		var q := [o - ea - eb, o + ea - eb, o + ea + eb, o - ea + eb]
		var tone := col if n.y > 0.5 else col.darkened(0.12)
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(tone)
			st.set_normal(n)
			st.add_vertex((q[k] as Vector3) * U)

func _cs_grandstand(span: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shirts := [Color("#e8483f"), Color("#f2c84a"), Color("#3f8fd8"), Color("#f6f3ec"), Color("#4fb06a"), Color("#f08a3c"), Color("#c45ab0"), Color("#2e4a7a")]
	var z0 := 0.0
	var L := 460.0
	var concrete := Color("#d9d6cf")
	# front wall with a sponsor band, then five stepped tiers of seats
	_cs_box(st, Vector3(0, 9, z0), Vector3(L, 18, 6), Color("#f6f3ec"))
	_cs_box(st, Vector3(0, 12, z0 - 3.5), Vector3(L, 7, 1), Color("#2e4a7a"))
	for t in 5:
		var zt := z0 + 6.0 + t * 22.0
		var yt := 14.0 + t * 14.0
		_cs_box(st, Vector3(0, yt * 0.5, zt + 11.0), Vector3(L, yt, 22), concrete.darkened(0.04 * (t % 2)))
		var x := -L * 0.5 + 6.0
		while x < L * 0.5 - 6.0:
			if rng.randf() < 0.86:
				var col: Color = shirts[rng.randi() % shirts.size()]
				_cs_box(st, Vector3(x + rng.randf_range(-1.0, 1.0), yt + 5.0, zt + 9.0), Vector3(6, 10, 6), col)
				_cs_box(st, Vector3(x, yt + 11.5, zt + 9.0), Vector3(4, 3, 4), Color("#e9c29c") if rng.randf() < 0.7 else Color("#8a5a3c"))
			x += 9.0
	# back wall
	var zb := z0 + 6.0 + 5 * 22.0
	_cs_box(st, Vector3(0, 46, zb + 3.0), Vector3(L + 8, 92, 6), Color("#2e4a7a"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _vert_mat
	# find a spot near the start, facing the road, whose whole footprint stays clear of the road
	# and the towers
	var q := track.point_at(track.start_s)
	var d: Vector2 = q["dir"]
	var nrm := TrackData.perp(d)
	var clear := HW + KERB_W + RAIL_W + 90.0
	for shift: float in [0.0, -250.0, 250.0, -500.0, 500.0, -800.0, 800.0]:
		for side: float in [1.0, -1.0]:
			var base: Vector2 = q["pos"] + d * shift + nrm * side * (span + 120.0)
			var ok := true
			for zz: float in [0.0, 60.0, 120.0]:
				for xx: float in [-L * 0.5, -L * 0.25, 0.0, L * 0.25, L * 0.5]:
					var p: Vector2 = base + d * xx + nrm * side * zz
					if float(track.nearest_raw(p)["d"]) < clear:
						ok = false
					for a in track.anchors:
						if a.pos.distance_to(p) < TrackData.TURN_R:
							ok = false
			if ok:
				var away: Vector2 = nrm * side   # the stand's local +z runs away from the road
				mi.transform = Transform3D(Basis(Vector3(d.x, 0, d.y), Vector3.UP, Vector3(away.x, 0, away.y)), w3(base, 0.0))
				mi.set_meta("grandstand", true)
				var xx := -L * 0.5 + 40.0
				while xx < L * 0.5:
					var gp: Vector2 = base + d * xx + away * 60.0
					gi_occlude(gp, 50.0, 62.0, concrete)
					xx += 70.0
				static_root.add_child(mi)
				return

# One rotor per curve, at the height of its (flat) bend. A tower that carries two curves
# shows both rotors stacked: the lower one wide, the upper one narrower, each turning
# with its own curve.
func _build_towers() -> void:
	rotor_h.resize(track.anchors.size())
	var homes := {}
	for idx in track.anchors.size():
		var h: int = track.anchors[idx].home
		if not homes.has(h):
			homes[h] = []
		homes[h].append(idx)
	for h in homes:
		var curves: Array = homes[h]
		# lower bend first; on the same level the wider curve goes below
		curves.sort_custom(func(x, y):
			var lx: int = track.arc_level[x]; var ly: int = track.arc_level[y]
			if lx != ly: return lx < ly
			return track.anchors[x].r > track.anchors[y].r)
		var a0: TrackData.Anchor = track.anchors[h]
		var t := Node3D.new()
		t.position = w3(a0.pos, 0.0)
		var y_prev := 0.0
		for m in curves.size():
			var idx: int = curves[m]
			var road_h: float = track.arc_level[idx] * TrackData.LEVEL_H
			var y := maxf(road_h + TOWER_H, y_prev + 70.0)
			rotor_h[idx] = y
			var wide := 1.0 if m == 0 else 0.68
			# six-sided slate column up to this rotor, narrowing above the first one,
			# with a drift of snow round its foot
			var col_r := 32.0 * wide
			if proto_cc:
				_cc_tower(t, m == 0, col_r, y_prev, y)
			else:
				if m == 0:
					t.add_child(cyl(52, 12, th["foot"], Vector3(0, 6, 0), 66, 12))
				t.add_child(cyl(col_r, y - y_prev, th["column"], Vector3(0, y_prev + (y - y_prev) / 2.0, 0), col_r + (6.0 if m == 0 else 2.0), 6))
				# snow cap with a ring of icicles under its lip
				t.add_child(cyl(col_r + 7.0, 9, th["cap"], Vector3(0, y + 3.5, 0), col_r + 9.0, 6))
			for k in (6 if th["icicles"] and not proto_cc else 0):
				var an := TAU * (k + 0.5) / 6.0
				var ln := 12.0 + 7.0 * float((k * 5 + m) % 3)
				var rr := (col_r + 6.0) * 0.92
				var ic := cyl(3.2, ln, COL_ICE, Vector3(cos(an) * rr, y - 1.0 - ln / 2.0, sin(an) * rr), 0.0, 5)
				ic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				t.add_child(ic)
			var spinner := Node3D.new()
			spinner.position = Vector3(0, y + 8, 0) * U
			# a wooden capstan that winds the tether: rope coiled round a drum, four
			# handles to show which way it turns (one lit amber), snow on the top
			var dr := 21.0 * wide
			if proto_cc:
				_cc_reel(spinner, dr)
			else:
				spinner.add_child(cyl(dr, 18, COL_WOOD, Vector3(0, 9, 0), dr + 2.0, 12))
				for b in 3:
					spinner.add_child(cyl(dr + 1.5, 3, COL_ROPE, Vector3(0, 4.0 + b * 4.5, 0), dr + 1.5, 12))
				spinner.add_child(cyl(dr + 3.0, 3, COL_WOOD.darkened(0.45), Vector3(0, 19.5, 0), dr + 3.0, 12))
				for k in 4:
					var arm := Node3D.new()
					arm.rotation.y = TAU * k / 4.0
					var reach := 36.0 * wide
					arm.add_child(box(Vector3(reach - dr + 4.0, 5, 5), COL_WOOD.darkened(0.15), Vector3((reach + dr) * 0.5, 16, 0)))
					var tip := box(Vector3(11, 10, 11) if k == 0 else Vector3(8, 8, 8), COL_POST if k == 0 else th["hub"], Vector3(reach, 16, 0))
					if k == 0:
						tip.set_surface_override_material(0, mat(COL_POST, false, 0.6))
					arm.add_child(tip)
					spinner.add_child(arm)
				spinner.add_child(cyl(dr * 0.4, 4, th["hub"], Vector3(0, 22.5, 0), dr * 0.62, 10))
			t.add_child(spinner)
			var rings: Array = []
			for r in 2:
				var tm := TorusMesh.new()
				tm.inner_radius = (40.0 * wide + 6.0 + r * 10.0) * U
				tm.outer_radius = (45.0 * wide + 6.0 + r * 10.0) * U
				tm.rings = 32
				tm.ring_segments = 6
				var ri := MeshInstance3D.new()
				ri.mesh = tm
				ri.position = Vector3(0, y + 8, 0) * U
				ri.visible = false
				ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				t.add_child(ri)
				rings.append(ri)
			tower_nodes[idx] = { "spinner": spinner, "rings": rings }
			y_prev = y + 8.0
		static_root.add_child(t)

# Clean-look tether tower: a round tapered column on a pale plinth, a pale collar under the reel.
# Few parts, each one flat colour, so from the race camera it reads as a neat set of rings.
const CC_PALE := Color("#f4efe2")
func _cc_tower(t: Node3D, first: bool, col_r: float, y0: float, y1: float) -> void:
	var col: Color = th["column"]
	if first:
		t.add_child(cyl(50, 9, col.lerp(CC_PALE, 0.6), Vector3(0, 4.5, 0), 58, 28))
	var h := y1 - y0
	t.add_child(cyl(col_r * 0.84, h, col, Vector3(0, y0 + h / 2.0, 0), col_r + (5.0 if first else 0.0), 22))
	# one band of the world's own colour under the collar
	t.add_child(cyl(col_r * 0.86 + 1.0, 7, th["hub"], Vector3(0, y1 - 14.0, 0), col_r * 0.88 + 1.0, 22))
	t.add_child(cyl(col_r + 6.0, 6, CC_PALE, Vector3(0, y1 + 3.0, 0), col_r + 3.0, 26))

# its reel (turns with the tether): a drum of coiled rope under a pale lid, and on the lid one
# amber pointer from the hub to the rim, which shows the reel turning
func _cc_reel(spinner: Node3D, dr: float) -> void:
	spinner.add_child(cyl(dr, 15, COL_ROPE, Vector3(0, 7.5, 0), dr, 20))
	var lid := cyl(dr + 8.0, 5, CC_PALE, Vector3(0, 17.5, 0), dr + 8.0, 26)
	lid.set_surface_override_material(0, mat(CC_PALE, false, 0.3))
	spinner.add_child(lid)
	var hand := box(Vector3(dr + 6.0, 3.5, 7.0), COL_POST, Vector3((dr + 6.0) * 0.5, 21.0, 0))
	hand.set_surface_override_material(0, mat(COL_POST, false, 0.6))
	spinner.add_child(hand)
	spinner.add_child(cyl(dr * 0.38, 5, CC_DARK, Vector3(0, 21.5, 0), dr * 0.42, 16))

func _build_posts() -> void:
	# the world's own obstacle (snowman, toadstool, jar, cairn): same 32 footprint everywhere
	var pm := TrackObjects.post_mesh(String(th.get("post", "")), quality == 0)
	for o in track.obstacles:
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.material_override = _vert_mat
		p.position = w3(o["pos"], 0.0)
		p.rotation.y = -Vector2(o["pos"]).angle() * 3.0   # vary which way each one faces
		static_root.add_child(p)
		post_nodes.append(p)

func _build_gems() -> void:
	# the world's own gem, unshaded with its facets baked in so it glows like before
	var gm := StandardMaterial3D.new()
	gm.vertex_color_use_as_albedo = true
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := TrackObjects.gem_mesh(String(th.get("gem", "")), quality == 0)
	for g in track.tokens:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var h := track.height_at(g["s"])
		mi.position = w3(g["pos"], h + 34.0)
		mi.set_meta("base_y", mi.position.y)
		dyn_root.add_child(mi)
		gem_nodes.append(mi)

func _build_fx() -> void:
	# sparks: a small pool of plain boxes with one shared unshaded material per colour
	# (no per-instance colours, which some mobile GPUs rendered as a stray green cube)
	spark_pool.clear()
	spark_mats.clear()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(7, 7, 7) * U
	for k in SPARK_MAX:
		var mi := MeshInstance3D.new()
		mi.mesh = pbox
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dyn_root.add_child(mi)
		spark_pool.append(mi)
	_build_wind()

	skid_mm = MultiMeshInstance3D.new()
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(14, 14) * U
	q.orientation = PlaneMesh.FACE_Y
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float now;
varying float a;
void vertex() { a = clamp(INSTANCE_CUSTOM.y - (now - INSTANCE_CUSTOM.x) * 0.05, 0.0, 1.0); }
void fragment() { ALBEDO = vec3(0.04, 0.05, 0.06); ALPHA = a * %s; }
""" % ("0.4" if proto_cc else "1.0")
	skid_mat = ShaderMaterial.new()
	skid_mat.shader = sh
	q.material = skid_mat
	sm.mesh = q
	sm.instance_count = SKID_MAX
	sm.visible_instance_count = 0
	skid_mm.multimesh = sm
	skid_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skid_next = 0
	skid_count = 0
	dyn_root.add_child(skid_mm)

# ---------------------------------------------------------------- cars
# glossy toy-car paint: low roughness, a clear coat and a rim light so the body reads
# as shaded rather than flat
static func paint(c: Color, rough := 0.32) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.05
	m.metallic_specular = 0.6
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	m.clearcoat_enabled = true
	m.clearcoat = 0.6
	m.clearcoat_roughness = 0.2
	return m

static var proto_round := OS.get_environment("PROTO_ROUND") != ""
static var car_building := false
static var proto_shape := OS.get_environment("PROTO_SHAPE") != ""
# The clean look (flat colour, crisp lines, smooth car bodies) is the game's look. CLASSIC_LOOK=1 in the
# environment brings the previous one back for comparison shots.
static var proto_cc := OS.get_environment("CLASSIC_LOOK") == ""
# The circuit look (Guillaume, 2026-12-24, inspired by Circuit Superstars) on top of the clean look:
# richer colours, mown grass, grey asphalt with grit, gravel run-off, a grandstand by the start. He left
# the kerb stripes and tyre walls out, and kept the car paint matte ("I prefer matte"). NO_CIRCUIT_LOOK=1 turns it off for comparison shots.
static var proto_cs := proto_cc and OS.get_environment("NO_CIRCUIT_LOOK") == ""
# Depth pass (Guillaume, 2026-12-25: "Keep the esthetics but bring in the complexity: more defined car
# models, richer environment, baked gi"; on the previews: "Ok go for it").
# Baked GI: when a track loads, every prop's sky occlusion and colour bounce is stamped into a light map
# under it (ground, sand and lane), the land's relief is lit by sun and sky, the cars' baked AO shows in
# their paint and the props' lower faces catch the ground's colour. NO_GI=1 turns it off for comparisons.
static var proto_gi := proto_cc and OS.get_environment("NO_GI") == ""
# Defined vehicles: bodies built from sections with a crisp shoulder crease, a tucked sill, fenders that
# stand above the bonnet, wheel arches cut round the tyres, a real pickup bed, and wheels with a rounded
# tyre, a rim lip, a dished face and a hub. NO_DEF=1 turns it off.
static var proto_def := proto_cc and OS.get_environment("NO_DEF") == ""
# Richer environment: small composed groups (a tree, bushes, a stone) in the open land the race camera
# sees between the bends. NO_ENV=1 turns it off.
static var proto_env := proto_cc and OS.get_environment("NO_ENV") == ""
# Landscape detail (Guillaume, 2026-12-26, on the baked GI: "I see it but I want more landscape detail to
# really feel it"): knolls and dips right beside the road and small things
# (bushes, stone clusters, young trees) scattered in the bends, so the light has something to fall on.
# The land keeps one even colour: lighter patches were tried and he found them weird ("Soil color change
# is weird"). NO_LAND=1 turns it off.
static var proto_land := proto_env and OS.get_environment("NO_LAND") == ""

static func pbox(size: Vector3, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if proto_round and car_building:
		mi.mesh = round_box(size, m)
		mi.position = pos * U
		return mi
	if detail > 1 or premium:   # premium: every panel gets softened, light-catching edges
		mi.mesh = bevel_box(size, m)
		mi.position = pos * U
		return mi
	var bm := BoxMesh.new()
	bm.size = size * U
	bm.material = m
	mi.mesh = bm
	mi.position = pos * U
	return mi

# A box with round edges and corners, smooth shaded: a cube grid whose points are pushed
# onto a sphere of radius r round the shrunken inner box.
static func round_box(size: Vector3, m: Material) -> ArrayMesh:
	var h := size * 0.5
	var mn := minf(minf(h.x, h.y), h.z)
	var r := minf(mn * 0.6, 7.0)
	var sg := 3 if mn > 4.0 else (2 if mn > 1.5 else 1)
	var lines: Array = []
	for i in 3:
		var L: Array = []
		for k in sg + 1:
			L.append(-h[i] + r * k / float(sg))
		for k in sg + 1:
			L.append(h[i] - r + r * k / float(sg))
		lines.append(L)
	var inner := h - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(p: Vector3, fn: Vector3) -> void:
		var c := p.clamp(-inner, inner)
		var d := p - c
		var nn := fn if d.length() < 0.0001 else d.normalized()
		st.set_normal(nn)
		st.add_vertex((c + nn * r if d.length() >= 0.0001 else p) * U)
	for ax in 3:
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		for sd: float in [-1.0, 1.0]:
			var fn := Vector3(); fn[ax] = sd
			var A: Array = lines[a1]
			var B: Array = lines[a2]
			for i in A.size() - 1:
				if is_equal_approx(A[i], A[i + 1]):
					continue
				for j in B.size() - 1:
					if is_equal_approx(B[j], B[j + 1]):
						continue
					var q: Array = []
					for c: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
						var p := Vector3(); p[ax] = sd * h[ax]; p[a1] = A[int(c.x)]; p[a2] = B[int(c.y)]
						q.append(p)
					var nrm: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
					if nrm.dot(fn) < 0.0:
						q.reverse()
					for t in [[0, 1, 2], [0, 2, 3]]:
						for v in t:
							put.call(q[v], fn)
	st.set_material(m)
	return st.commit()

# A box with chamfered edges and corners (detail 2): six inset faces, twelve edge strips,
# eight corner triangles. `size` in world units like pbox.
static func bevel_box(size: Vector3, m: Material) -> ArrayMesh:
	var h := size * 0.5
	var e := minf(minf(minf(h.x, h.y), h.z) * 0.4, 4.0)
	# the point of corner (sx, sy, sz) that lies on the face across `axis`
	var pt := func(sg: Vector3, axis: int) -> Vector3:
		var v := Vector3()
		for i in 3:
			v[i] = sg[i] * (h[i] if i == axis else h[i] - e)
		return v * U
	var faces: Array = []
	var signs: Array = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				signs.append(Vector3(sx, sy, sz))
	for i in 3:
		var j := (i + 1) % 3
		var k := (i + 2) % 3
		for si: float in [-1.0, 1.0]:
			# main face across axis i
			var q: Array = []
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var sg := Vector3()
				sg[i] = si; sg[j] = c.x; sg[k] = c.y
				q.append(pt.call(sg, i))
			faces.append(q)
			# edge strips between face i and face j
			for sj: float in [-1.0, 1.0]:
				var a := Vector3(); a[i] = si; a[j] = sj; a[k] = 1.0
				var b := Vector3(); b[i] = si; b[j] = sj; b[k] = -1.0
				faces.append([pt.call(a, i), pt.call(a, j), pt.call(b, j), pt.call(b, i)])
	for sg: Vector3 in signs:
		faces.append([pt.call(sg, 0), pt.call(sg, 1), pt.call(sg, 2)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in faces:
		var ctr := Vector3()
		for v: Vector3 in f:
			ctr += v
		ctr /= f.size()
		var nrm: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
		if nrm.dot(ctr) > 0.0:
			f.reverse()
			nrm = -nrm
		st.set_normal(-nrm)
		for t in range(1, f.size() - 1):
			for v in [f[0], f[t], f[t + 1]]:
				st.add_vertex(v)
	st.set_material(m)
	return st.commit()
# a polygon with each corner cut to a curve of about radius r
static func rounded(poly: PackedVector2Array, r: float, segs := 4, radii := PackedFloat32Array()) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var p := poly[i]
		if i < radii.size():   # per-corner cut, overrides r
			r = radii[i]
		var a := p + (poly[(i + n - 1) % n] - p).normalized() * r
		var b := p + (poly[(i + 1) % n] - p).normalized() * r
		for k in segs + 1:   # quadratic curve a -> p -> b
			var t := float(k) / segs
			out.append(a.lerp(p, t).lerp(p.lerp(b, t), t))
	return out

# a prism: a side profile (x, y) extruded across the car (z), centred on z = 0
static func pprism(profile: PackedVector2Array, depth: float, m: Material) -> MeshInstance3D:
	if proto_round and car_building:
		var minr := INF
		for i in profile.size():
			minr = minf(minr, profile[i].distance_to(profile[(i + 1) % profile.size()]))
		return soft_prism(rounded(profile, minf(6.0, minr * 0.35), 3), depth, minf(7.0, depth * 0.2), m, 3, true)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # flat faces
	var hz := depth * 0.5
	var n := profile.size()
	for side: float in [1.0, -1.0]:   # the two flat sides
		for i in range(1, n - 1):
			var tri := [profile[0], profile[i], profile[i + 1]]
			if side > 0.0:
				tri.reverse()
			for v: Vector2 in tri:
				st.add_vertex(Vector3(v.x, v.y, hz * side) * U)
	for i in n:   # the faces around the profile
		var a := profile[i]
		var b := profile[(i + 1) % n]
		for v: Vector3 in [Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, hz), Vector3(b.x, b.y, -hz),
				Vector3(a.x, a.y, -hz), Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz)]:
			st.add_vertex(v * U)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	return mi

# A side profile (x, y) extruded across the car (z) with its long edges rounded off
# (radius r), smooth shaded: the artwork's car panels (detail 2).
static func soft_prism(profile: PackedVector2Array, depth: float, r: float, m: Material, segs := 3, smooth := true) -> MeshInstance3D:
	var P := profile.duplicate()
	var n := P.size()
	var area := 0.0
	for i in n:
		area += P[i].cross(P[(i + 1) % n])
	if area < 0.0:
		P.reverse()
	var nrm := PackedVector2Array()
	var ctr2 := Vector2()
	for i in n:
		var e1 := P[i] - P[(i + n - 1) % n]
		var e2 := P[(i + 1) % n] - P[i]
		nrm.append((Vector2(e1.y, -e1.x).normalized() + Vector2(e2.y, -e2.x).normalized()).normalized())
		ctr2 += P[i] / n
	var hz := depth * 0.5
	var rr := minf(r, hz * 0.9)
	var rings: Array = []
	var ring_at := func(side: float, th: float) -> Array:
		var inset := rr * (1.0 - cos(th))
		var z := side * ((hz - rr) + rr * sin(th))
		var ring: Array = []
		for i in n:
			var q := P[i] - nrm[i] * inset
			ring.append(Vector3(q.x, q.y, z))
		return ring
	for k in range(segs, -1, -1):
		rings.append(ring_at.call(-1.0, PI * 0.5 * k / segs))
	for k in range(0, segs + 1):
		rings.append(ring_at.call(1.0, PI * 0.5 * k / segs))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not smooth:
		st.set_smooth_group(-1)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		if (b - a).cross(c - a).dot(out) > 0.0:
			var t := b; b = c; c = t
		for v: Vector3 in [a, b, c]:
			st.add_vertex(v * U)
	var ctr := Vector3(ctr2.x, ctr2.y, 0.0)
	for j in rings.size() - 1:
		var r0: Array = rings[j]
		var r1: Array = rings[j + 1]
		for i in n:
			var a: Vector3 = r0[i]; var b: Vector3 = r0[(i + 1) % n]
			var c: Vector3 = r1[(i + 1) % n]; var d: Vector3 = r1[i]
			var mid := (a + c) * 0.5
			var o := Vector3(mid.x - ctr.x, mid.y - ctr.y, 0.0).normalized() + Vector3(0, 0, mid.z / maxf(hz, 0.01)) * 0.5
			if proto_shape:   # concave profiles (arch cut-outs): face out from the edge itself
				var e := P[(i + 1) % n] - P[i]
				o = Vector3(e.y, -e.x, 0.0).normalized() + Vector3(0, 0, mid.z / maxf(hz, 0.01)) * 0.5
			tri.call(a, b, c, o)
			tri.call(a, c, d, o)
	# caps: triangulate the profile itself (the inset ring can pinch at tight corners,
	# which makes triangulate_polygon give up) and reuse the indices on the ring
	var idx := Geometry2D.triangulate_polygon(P)
	for cap in [rings[0], rings[rings.size() - 1]]:
		var zc: float = cap[0].z
		for t in range(0, idx.size(), 3):
			tri.call(cap[idx[t]], cap[idx[t + 1]], cap[idx[t + 2]], Vector3(0, 0, signf(zc)))
	if smooth:
		st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	return mi

# a short cylinder along the car's x (lamps) or z (wheel parts) axis
static func pcyl(r: float, h: float, m: Material, pos: Vector3, axis := "z", segs := 32) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * U; cm.bottom_radius = r * U; cm.height = h * U
	cm.radial_segments = segs; cm.rings = 1
	cm.material = m
	mi.mesh = cm
	mi.position = pos * U
	if axis == "z":
		mi.rotation.x = PI / 2
	else:
		mi.rotation.z = PI / 2
	return mi

var _blob_tex: Texture2D

func _blob_shadow() -> MeshInstance3D:
	if _blob_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.55))
		g.set_color(1, Color(0, 0, 0, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_blob_tex = gt
	var m := StandardMaterial3D.new()
	m.albedo_texture = _blob_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(175, 115) * U
	q.orientation = PlaneMesh.FACE_Y
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(0, 1.2, 0) * U
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------------------------------------------------------------- garage
# The garage stage: one car on a snowy (or the theme's) plinth, tethered to a short post,
# turning slowly, photographed out in its own world (its ground and a ring of the world's
# trees, cacti or spires behind). Lives in its own SubViewport; no track is built.
var showroom_rig: Node3D
var showroom_land: Node3D

func showroom(look: Dictionary, theme: String) -> void:
	th = Themes.get_theme(theme)
	if showroom_rig:
		showroom_rig.queue_free()
	if showroom_land:
		showroom_land.queue_free()
	var ground0: Color = th["ground"]
	_apply_light()
	env.background_mode = Environment.BG_COLOR   # the backdrop stays a plain studio colour
	env.background_color = ground0.lerp(th["ambient"], 0.35)
	env.glow_enabled = false   # in a small SubViewport the glow washes the whole frame
	light.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	var rig := Node3D.new()
	dyn_root.add_child(rig)
	showroom_rig = rig
	var ground: Color = th["ground"]
	# a pale plinth, like the towers' (it was the ground darkened by 42% on snow and sand, a
	# dark disc under the car; Guillaume dislikes anything that darkens the scene)
	var plinth := ground.lerp(CC_PALE, 0.45) if proto_cc else (ground.darkened(0.12) if ground.get_luminance() < 0.6 else ground.darkened(0.42))
	rig.add_child(cyl(205, 8, plinth, Vector3(0, -4.5, -102), 215.0, 48))
	# the land round the plinth: the world's ground, darker spots, and its scenery behind
	var land := Node3D.new()
	dyn_root.add_child(land)
	showroom_land = land
	land.add_child(cyl(4000, 6, ground, Vector3(0, -9, -102), -1.0, 48))
	# the world's own scenery, as on its tracks: the clean look's trees and their materials
	# (without them the garage drew the old trees, plain white)
	var kit := _prop_kit()
	if proto_cc:
		_cc_scenery(kit)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 26:
		var a := deg_to_rad(-170.0 + 160.0 * k / 25.0) + rng.randf_range(-0.05, 0.05)   # the far half, behind the car
		var r := rng.randf_range(300.0, 620.0)
		var p := Vector2(cos(a), sin(a)) * r + Vector2(0, -102)
		if k % 3 == 0:
			land.add_child(cyl(rng.randf_range(40, 90), 4, th["ground_dots"], Vector3(p.x, -6.5, p.y), -1.0, 10))
		var mi := MeshInstance3D.new()
		var which := "a" if rng.randf() < 0.65 else "b"
		var vars: Array = kit.get(which + "_var", [])
		mi.mesh = vars[k % vars.size()][0] if vars.size() else kit[which]
		mi.material_override = kit.get("mat_" + which, _vert_mat)
		var sc := rng.randf_range(0.45, 0.75)
		mi.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), w3(p, -6.0))
		land.add_child(mi)
	var car := _make_car(look["color"], false, look)
	rig.add_child(car)
	# the rope: from the car's roof out to a little capstan post on the plinth
	if proto_cc:
		# a short tether tower as on the tracks (it was a near-black post with a brown cap)
		var tw := Node3D.new()
		tw.position = Vector3(0, 0, -205) * U
		rig.add_child(tw)
		var col: Color = th["column"]
		tw.add_child(cyl(10, 52, col, Vector3(0, 26, 0), 12, 22))
		tw.add_child(cyl(10.5, 5, th["hub"], Vector3(0, 46, 0), 10.8, 22))
		tw.add_child(cyl(15, 4, CC_PALE, Vector3(0, 54, 0), 13, 26))
		var reel := Node3D.new()
		reel.position = Vector3(0, 56, 0) * U
		_cc_reel(reel, 9.0)
		tw.add_child(reel)
	else:
		rig.add_child(cyl(12, 70, Color("#2a2f36"), Vector3(0, 35, -205), -1.0, 12))
		rig.add_child(cyl(16, 10, Color("#6b4a2e"), Vector3(0, 66, -205), -1.0, 12))
	var rope := cyl(2.6, 180, look.get("rope", look["color"]), Vector3(0, 62, -112), -1.0, 8)
	rope.set_surface_override_material(0, mat(look.get("rope", look["color"]), true))
	rope.rotation.x = PI / 2
	rig.add_child(rope)
	# turn round the middle of the rope
	rig.position = Vector3(0, 0, -1.02)
	for ch in rig.get_children():
		ch.position.z += 1.02
	camera.fov = 34
	camera.position = Vector3(0, 2.3, 3.2)
	camera.look_at(Vector3(0, 0.1, -1.02))
	rig.rotation.y = showroom_turn

var showroom_turn := 0.9

func turn_showroom(dt: float) -> void:
	showroom_turn = fmod(showroom_turn + dt * 0.35, TAU)
	if showroom_rig:
		showroom_rig.rotation.y = showroom_turn

# a paint finish (Cosmetics): gloss is the plain toy-car paint
static func finish_paint(c: Color, finish: String) -> Material:
	var m := paint(c)
	match finish:
		"metallic":
			m.metallic = 0.55; m.roughness = 0.3; m.metallic_specular = 0.8
			m.albedo_color = c.lightened(0.08)
		"matte":
			m.roughness = 0.85; m.clearcoat_enabled = false; m.rim = 0.15; m.metallic_specular = 0.3
		"pearl":
			m.roughness = 0.22; m.clearcoat = 1.0; m.rim = 0.7; m.rim_tint = 0.1
		"chrome":
			return chrome_paint(c)
		"neon":
			m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 0.55
			m.roughness = 0.25
	return m

# Chrome without reflection probes (cheap on phones): the reflected view ray picks a
# colour from a made-up studio sky (bright top, a hard dark horizon line, dim ground), so
# the panels get the sharp light/dark bands that read as a mirror finish.
static var _chrome_shader: Shader
static func chrome_paint(c: Color) -> ShaderMaterial:
	if _chrome_shader == null:
		_chrome_shader = Shader.new()
		_chrome_shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 tint : source_color;
void fragment() {
	vec3 r = reflect(-VIEW, NORMAL);
	vec3 rw = (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz;
	float y = rw.y;
	vec3 sky = mix(vec3(0.62, 0.70, 0.80), vec3(1.0, 1.0, 1.0), smoothstep(0.05, 0.7, y));
	vec3 gnd = mix(vec3(0.42, 0.40, 0.40), vec3(0.16, 0.16, 0.17), smoothstep(0.0, -0.6, y));
	vec3 env = mix(gnd, sky, smoothstep(-0.02, 0.03, y));
	env = mix(env, vec3(0.05), (1.0 - smoothstep(0.0, 0.06, abs(y - 0.02))) * 0.8);
	ALBEDO = vec3(0.0);
	EMISSION = env * tint * 0.95;
	METALLIC = 1.0;
	ROUGHNESS = 0.15;
	SPECULAR = 0.8;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _chrome_shader
	m.set_shader_parameter("tint", c)
	return m

func _make_car(col: Color, ghost := false, look := {}, ghost_col := COL_CHALK) -> Node3D:
	car_building = true
	var root := Node3D.new()
	var chassis := Node3D.new()   # follows the road slope
	root.add_child(chassis)
	var body := Node3D.new()      # sprung: pitch, roll, heave
	chassis.add_child(body)
	var parts_list: Array = []
	if ghost:
		var gc := Color(ghost_col, 0.35)
		parts_list.append(box(Vector3(130, 26, 74), gc, Vector3(0, 24, 0)))
		parts_list.append(box(Vector3(46, 20, 56), Color(COL_INFIELD, 0.35), Vector3(-4, 46, 0)))
	else:
		chassis.add_child(_blob_shadow())
	if not ghost:
		var finish := String(look.get("finish", "gloss"))
		var top := finish_paint(col, finish)
		var low: Material = finish_paint(col.darkened(0.38), "matte" if finish == "matte" else "gloss")
		if finish != "matte":
			(low as StandardMaterial3D).roughness = 0.5
		var glass: Material = paint(Color("#1a2330"), 0.08)
		(glass as StandardMaterial3D).metallic = 0.4
		if OS.get_environment("PROTO_GLASS") != "":
			glass = proto_glass()
		var steel := paint(Color("#9aa3ad"), 0.3)
		steel.metallic = 0.6
		var k := { "top": top, "low": low, "glass": glass, "dark": paint(Color("#1d2229"), 0.6),
			"steel": steel, "lamp": mat(Color("#fff4c8"), true), "tail": mat(Color("#ff4a3a"), false, 1.2) }
		var vid := body_id(look, String(th["kit"]))
		root.set_meta("vid", vid)
		_wheels_seen.clear()
		_cc_stripes = String(look.get("livery", "none")) == "stripes" or OS.get_environment("PROTO_STRIPES") != ""
		_cc_accent = soft_col(look.get("accent", Color("#f6f3ec"))) if look.has("accent") else Color("#f6f3ec")
		var lay := _vehicle(vid, chassis, parts_list, k)
		if OS.get_environment("PROTO_BODY") != "":
			_proto_details(vid, chassis, parts_list, k)
		var n_body := parts_list.size()
		_livery(parts_list, look, col, lay)
		for i in range(n_body, parts_list.size()):
			parts_list[i].set_meta("no_ao", true)   # livery decals: not in the baked AO
		if detail == 1 and ao_on:
			for p in parts_list:
				body.add_child(p)
			parts_list.clear()
			apply_ao(vid, root)
	for p in parts_list:
		if ghost:
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(p)
	root.set_meta("body", body)
	root.set_meta("chassis", chassis)
	car_building = false
	return root

# ---------------------------------------------------------------- baked ambient occlusion
# Each vehicle's own parts shade each other and the road under it (logs in a bed, wheel
# arches, the underside of a cab). tools/bake_car_ao.gd ray traces that once per vehicle
# and per vertex into art/car_ao.res; here it becomes vertex colours multiplied into the paint,
# so it costs nothing per frame. Game models only (detail 1). After changing a vehicle's
# parts, rerun the bake (tests/car_ao_test.gd fails until then).
static var ao_on := true
const AO_PATH := "res://art/car_ao.res"
static var _ao_data: Dictionary
static var _ao_meshes := {}   # "body/part" -> ArrayMesh with the AO colours, shared by every car

# the parts the AO covers, in a fixed order: [MeshInstance3D, transform from the car root].
# Big boxes get a few subdivisions so the shading has vertices to live on.
static func ao_parts(car: Node3D) -> Array:
	var out: Array = []
	_ao_walk(car, Transform3D.IDENTITY, out, true)
	return out

static func _ao_walk(n: Node, xf: Transform3D, out: Array, is_root := false) -> void:
	if n.has_meta("no_ao"):
		return
	var t := xf if is_root else xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and not ((n as MeshInstance3D).mesh is QuadMesh):
		var mi := n as MeshInstance3D
		if mi.mesh is BoxMesh:
			var bm := mi.mesh as BoxMesh
			bm.subdivide_width = clampi(int(bm.size.x / 0.08), 0, 8)
			bm.subdivide_height = clampi(int(bm.size.y / 0.08), 0, 8)
			bm.subdivide_depth = clampi(int(bm.size.z / 0.08), 0, 8)
		out.append([mi, t])
	for ch in n.get_children():
		if ch is Node3D:
			_ao_walk(ch, t, out)

static func ao_vertex_count(m: Mesh) -> int:
	var n := 0
	for si in m.get_surface_count():
		n += (m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return n

static func ao_data() -> Dictionary:
	if _ao_data.is_empty():
		_ao_data = {}
		if ResourceLoader.exists(AO_PATH):
			var r := load(AO_PATH)
			if r != null and r.has_meta("ao"):
				_ao_data = r.get_meta("ao")
	return _ao_data

# returns how many parts got their AO (a part whose vertex count no longer matches the bake
# is left plain)
static func apply_ao(id: String, car: Node3D) -> int:
	var data: Array = ao_data().get(id, [])
	var parts := ao_parts(car)
	var done := 0
	for i in mini(parts.size(), data.size()):
		var mi: MeshInstance3D = parts[i][0]
		var src := mi.mesh
		var key := "%s/%d" % [id, i]
		var vals: PackedByteArray = data[i]
		var am: ArrayMesh = _ao_meshes.get(key)
		if am == null:
			if ao_vertex_count(src) != vals.size():
				continue
			am = ArrayMesh.new()
			var o := 0
			for si in src.get_surface_count():
				var arr := src.surface_get_arrays(si)
				var nv := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var cols := PackedColorArray()
				cols.resize(nv)
				for v in nv:
					var a := vals[o + v] / 255.0
					cols[v] = Color(a, a, a)
				o += nv
				arr[Mesh.ARRAY_COLOR] = cols
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			_ao_meshes[key] = am
		var mats: Array = []
		for si in src.get_surface_count():
			mats.append(mi.get_surface_override_material(si) if mi.get_surface_override_material(si) else src.surface_get_material(si))
		mi.mesh = am
		for si in mats.size():
			var m: Material = mats[si]
			if m is StandardMaterial3D:
				(m as StandardMaterial3D).vertex_color_use_as_albedo = true
			mi.set_surface_override_material(si, m)
		if mi.material_override is StandardMaterial3D:
			(mi.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
		done += 1
	return done

# ---------------------------------------------------------------- vehicles
# Each world drives its own kind of vehicle, three to pick from in the Garage (Cosmetics
# BODIES); the first of each world is its default and what the rivals drive. Units as the
# rest of the car: about 128 long (x -60..68, nose +x), y up from the road, z across.
# Each builder returns where a livery can go (see _livery):
#   "side"  [x0, x1, y0, y1, z]   a flat panel on both flanks (at +z and -z)
#   "tops"  [[x0, x1, y at x0, y at x1, width], ...]   flat or sloped upper faces
#   "main"  the top that carries the number roundel, "front" the one the chequers cross
#   "door"  [x, y, r] (optional) where the side roundel goes
const BODIES := ["sled", "snowcat", "van", "pickup", "jeep", "hauler",
	"buggy", "rally", "bug", "monster", "crawler", "expedition"]
const BODY_DEFAULT := { "snow": "sled", "forest": "pickup", "sand": "buggy", "rock": "monster" }

# the vehicle a look drives in a world: an explicit "body" (the Garage stage), else the
# player's pick for that world ("bodies"), else the world's default
static func body_id(look: Dictionary, kit: String) -> String:
	var b := String(look.get("body", ""))
	if b == "":
		b = String(look.get("bodies", {}).get(kit, ""))
	return b if b in BODIES else String(BODY_DEFAULT.get(kit, "sled"))

func _vehicle(id: String, ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	if proto_cc and id in MODELLED and OS.get_environment("OLD_CARS") == "" and ResourceLoader.exists("res://art/cars/%s.glb" % id):
		return _modelled(id, ch, P, k)
	match id:
		"snowcat": return _v3_snowcat(ch, P, k) if proto_cc else _v_snowcat(ch, P, k)
		"van": return _v3_van(ch, P, k) if proto_cc else _v_van(ch, P, k)
		"pickup": return _v3_truck(ch, P, k, false) if proto_cc else (_v2_pickup(ch, P, k) if proto_shape else _v_pickup(ch, P, k))
		"jeep": return _v3_jeep(ch, P, k) if proto_cc else _v_jeep(ch, P, k)
		"hauler": return _v3_hauler(ch, P, k) if proto_cc else _v_hauler(ch, P, k)
		"buggy": return _v3_buggy(ch, P, k) if proto_cc else _v2_buggy(ch, P, k) if proto_shape else _v_buggy(ch, P, k)
		"rally": return _v3_rally(ch, P, k) if proto_cc else _v_rally(ch, P, k)
		"bug": return _v3_bug(ch, P, k) if proto_cc else _v_bug(ch, P, k)
		"monster": return _v3_truck(ch, P, k, true) if proto_cc else _v2_monster(ch, P, k) if proto_shape else _v_monster(ch, P, k)
		"crawler": return _v3_crawler(ch, P, k) if proto_cc else _v_crawler(ch, P, k)
		"expedition": return _v3_expedition(ch, P, k) if proto_cc else _v_expedition(ch, P, k)
	if proto_cc:
		return _v3_sled(ch, P, k)
	return _v2_sled(ch, P, k) if proto_shape else _v_sled(ch, P, k)

func _lamps(P: Array, k: Dictionary, x: float, y: float, zs: Array, size := Vector3(3, 6, 10), rear := false) -> void:
	for z: float in zs:
		P.append(pbox(size, k["tail"] if rear else k["lamp"], Vector3(x, y, z)))
		if OS.get_environment("PROTO_BODY") != "":
			var d := -1.0 if rear else 1.0
			P.append(pbox(Vector3(size.x, size.y + 3.0, size.z + 3.0), k["dark"], Vector3(x - d * 0.9, y, z)))
			if not rear:
				P.append(pbox(Vector3(1.0, size.y * 0.45, size.z * 0.45), mat(Color("#ffffff"), true), Vector3(x + d * (size.x * 0.5 + 0.3), y + size.y * 0.15, z - size.z * 0.15)))

func _four(ch: Node3D, xs: Array, z: float, r: float, w: float, tyre: Material, hub: Material) -> void:
	for x: float in xs:
		for s: float in [-1.0, 1.0]:
			_wheel(ch, x, z * s, r, w, tyre, hub)

# a log lying along the car, with its cut ends showing
func _log(P: Array, len_: float, r: float, pos: Vector3) -> void:
	var lg := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * U; cm.bottom_radius = r * U; cm.height = len_ * U
	cm.radial_segments = 8 if detail == 1 else 24; cm.rings = 1
	cm.material = paint(Color("#6b4a2e"), 0.85)
	lg.mesh = cm
	lg.position = pos * U
	lg.rotation.z = PI / 2
	P.append(lg)
	for e: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(1, r * 1.6, r * 1.6), paint(Color("#d8b47a"), 0.7), pos + Vector3(e * len_ * 0.5, 0, 0)))

# a square tube from a to b (roll cages, struts)
static func _bar(P: Array, a: Vector3, b: Vector3, t: float, m: Material) -> void:
	var mi := pbox(Vector3((b - a).length(), t, t), m, (a + b) * 0.5)
	var d := b - a
	mi.rotation = Vector3(0, -atan2(d.z, d.x), atan2(d.y, Vector2(d.x, d.z).length()))
	P.append(mi)

static func _ski(ch: Node3D, x: float, z: float, l: float, ski: Material) -> void:
	ch.add_child(pbox(Vector3(l, 3, 12), ski, Vector3(x, 1.5, z)))
	var tip := pbox(Vector3(12, 3, 12), ski, Vector3(x + l * 0.5 + 4, 5.0, z))
	tip.rotation.z = 0.6
	ch.add_child(tip)

# --- Snowfield
# snowmobile: two skis up front, one wide track behind, the rider's seat under a glass canopy
func _v_sled(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var ski := paint(Color("#e9eef2"), 0.4)
	for s: float in [1.0, -1.0]:
		_ski(ch, 44, 30.0 * s, 36, ski)
		_bar(P, Vector3(44, 3, 30.0 * s), Vector3(36, 22, 14.0 * s), 3.0, k["dark"])
	var prof := rounded(PackedVector2Array([Vector2(-60, 0), Vector2(-4, 0), Vector2(4, 14),
			Vector2(-64, 14)]), 4.0, 8)
	ch.add_child(pprism(prof, 40.0, paint(Color("#22262c"), 0.85)))
	_pod_lugs(ch, prof, -30.0, paint(Color("#59636e"), 0.7), 0.0, 40.0, 8)
	P.append(pprism(PackedVector2Array([Vector2(-62, 16), Vector2(20, 16), Vector2(66, 22),
			Vector2(58, 34), Vector2(-62, 34)]), 46.0, k["top"]))   # hull
	P.append(pbox(Vector3(84, 4, 48), k["low"], Vector3(-20, 18, 0)))   # running boards
	P.append(soft_prism(rounded(PackedVector2Array([Vector2(-48, 32), Vector2(30, 34),
			Vector2(10, 52), Vector2(-26, 54), Vector2(-46, 44)]), 5.0, 3), 36.0, 4.0, k["glass"], 2, false))
	P.append(pbox(Vector3(28, 2, 2), k["top"], Vector3(-8, 53.5, 0)))   # spine over the canopy
	P.append(pbox(Vector3(3, 5, 10), k["lamp"], Vector3(62, 28, 0)))
	P.append(pbox(Vector3(3, 4, 14), k["tail"], Vector3(-62.5, 26, 0)))
	return { "side": [-58, 40, 20, 33, 23], "tops": [[-62, -47, 34, 34, 44], [31, 57, 34, 34, 44]],
		"main": 1, "front": 1 }

# snowcat: a tall glass cabin on four crawler pods, beacon on the roof
func _v_snowcat(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_pods(ch, P, k)
	P.append(pbox(Vector3(124, 8, 58), k["low"], Vector3(4, 18, 0)))
	P.append(pbox(Vector3(124, 12, 62), k["top"], Vector3(4, 28, 0)))
	P.append(pprism(PackedVector2Array([Vector2(-44, 34), Vector2(46, 34), Vector2(38, 62),
			Vector2(-42, 62)]), 54.0, k["glass"]))
	P.append(pbox(Vector3(86, 4, 60), k["top"], Vector3(-2, 64, 0)))
	for px: float in [-42.0, 0.0, 41.0]:
		for pz: float in [-27.5, 27.5]:
			P.append(pbox(Vector3(4, 28, 3), k["top"], Vector3(px, 48, pz)))
	P.append(pbox(Vector3(8, 6, 8), mat(Color("#ff9a2a"), true), Vector3(-36, 69, 0)))   # beacon
	_lamps(P, k, 66.5, 28, [-20.0, 20.0])
	_lamps(P, k, -58.5, 28, [-20.0, 20.0], Vector3(3, 6, 10), true)
	return { "side": [-56, 64, 23, 33, 31],
		"tops": [[-58, -44, 34, 34, 60], [46, 66, 34, 34, 60], [-45, 41, 66, 66, 58]], "main": 2, "front": 1 }

# arctic van: a rounded box on crawler pods, skis on the roof rack
func _v_van(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_pods(ch, P, k)
	P.append(pbox(Vector3(124, 8, 58), k["low"], Vector3(4, 18, 0)))
	P.append(soft_prism(rounded(PackedVector2Array([Vector2(-60, 22), Vector2(66, 22),
			Vector2(66, 36), Vector2(44, 62), Vector2(-60, 62)]), 6.0, 3), 62.0, 2.0, k["top"], 2, false))
	P.append(pprism(PackedVector2Array([Vector2(48, 37), Vector2(64, 37), Vector2(46, 58),
			Vector2(40, 58)]), 56.0, k["glass"]))   # windscreen
	for wx: float in [-40.0, -14.0, 12.0]:
		for wz: float in [-31.2, 31.2]:
			P.append(pbox(Vector3(20, 12, 0.6), k["glass"], Vector3(wx, 48, wz)))
	for rz: float in [-21.0, 21.0]:
		P.append(pbox(Vector3(90, 3, 3), k["dark"], Vector3(-6, 64, rz)))
	for kz: float in [-19.0, -14.0, 14.0, 19.0]:
		P.append(pbox(Vector3(80, 2, 4), mat(Color("#e8503a")), Vector3(-6, 66.5, kz)))
	_lamps(P, k, 66.5, 30, [-20.0, 20.0])
	_lamps(P, k, -60.5, 40, [-20.0, 20.0], Vector3(3, 6, 8), true)
	return { "side": [-54, 60, 25, 40, 31], "tops": [[-53, 38, 62, 62, 56]], "main": 0, "front": 0 }

# triangular crawler pods at the four corners (snowcat, van), plus a dark lower front and a
# small steel plough under the nose
func _pods(ch: Node3D, P: Array, k: Dictionary) -> void:
	var tread := paint(Color("#22262c"), 0.85)
	var lug := paint(Color("#59636e"), 0.7)
	for px: float in POD_X:
		for side: float in [1.0, -1.0]:
			var z := POD_Z * side
			var prof := _pod_side(px, 3 if detail > 1 else 2)
			var pod: MeshInstance3D
			if detail > 1:
				pod = soft_prism(prof, POD_W, 2.0, tread, 3, false)
			else:
				pod = pprism(prof, POD_W, tread)
			pod.position.z = z * U
			ch.add_child(pod)
			_pod_lugs(ch, prof, px, lug, z)
			ch.add_child(pbox(Vector3(9, 9, 2), k["dark"], Vector3(px, 13, z + (POD_W * 0.5 + 1.0) * side)))   # hub
			ch.add_child(pbox(Vector3(8, 10, 8), k["dark"], Vector3(px, 19, z - 9.0 * side)))   # mount
	P.append(pbox(Vector3(24, 10, 50), k["dark"], Vector3(56, 15, 0)))
	var blade := pbox(Vector3(3, 13, 56), k["steel"], Vector3(71, 9, 0))
	blade.rotation.z = 0.35   # leans back, scoop forward
	P.append(blade)
	for bz in [-16.0, 16.0]:
		P.append(pbox(Vector3(8, 3, 3), k["dark"], Vector3(66, 12, bz)))

const POD_X := [-40.0, 42.0]
const POD_Z := 36.0
const POD_W := 14.0

# --- Pinewood
# pickup truck: bonnet, cab, and logs in the open bed
func _v_pickup(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-38.0, 40.0], 36.0, 18.0, 16.0, paint(Color("#1b1d1a"), 0.85), k["top"])
	P.append(pbox(Vector3(128, 8, 58), k["low"], Vector3(2, 20, 0)))
	P.append(pbox(Vector3(42, 12, 60), k["top"], Vector3(5, 30, 0)))   # cab sides
	P.append(pprism(PackedVector2Array([Vector2(26, 24), Vector2(68, 24), Vector2(68, 32),
			Vector2(26, 38)]), 60.0, k["top"]))   # bonnet
	P.append(pprism(PackedVector2Array([Vector2(-16, 36), Vector2(28, 36), Vector2(16, 58),
			Vector2(-14, 58)]), 54.0, k["glass"]))
	P.append(pbox(Vector3(32, 3, 56), k["top"], Vector3(1, 59, 0)))   # cab roof
	P.append(pbox(Vector3(46, 4, 60), k["top"], Vector3(-39, 26, 0)))   # bed floor, walls, tailgate
	for wz: float in [-28.5, 28.5]:
		P.append(pbox(Vector3(46, 14, 3), k["top"], Vector3(-39, 35, wz)))
	P.append(pbox(Vector3(3, 14, 60), k["top"], Vector3(-60.5, 35, 0)))
	for lz: float in [-15.0, 0.0, 15.0]:
		_log(P, 50.0, 7.0, Vector3(-36, 35, lz))
	_log(P, 46.0, 6.0, Vector3(-36, 46, -7.5))
	_log(P, 46.0, 6.0, Vector3(-36, 46, 7.5))
	P.append(pbox(Vector3(1.6, 6, 26), k["dark"], Vector3(68.2, 28, 0)))   # grille
	_lamps(P, k, 68.5, 28, [-21.0, 21.0], Vector3(3, 6, 10))
	_lamps(P, k, -62.5, 36, [-21.0, 21.0], Vector3(3, 6, 8), true)
	if OS.get_environment("PROTO_CLEAN") != "":
		# same parts, gently shaped: the nose narrows in plan, the cab leans in towards the roof
		for i in P.size():
			var mi = P[i]
			if not (mi is MeshInstance3D) or mi.position.y > 48.0 * U and mi.position.x < -20.0 * U:
				continue
			var px: float = mi.position.x / U
			var py: float = mi.position.y / U
			if py > 34.0 and px > -20.0 and px < 30.0:
				_taper(mi, 0, 0, 1.0, 36.0, 62.0, 0.84)
			elif px > 20.0:
				_taper(mi, 34.0, 70.0, 0.84)
	return { "side": [-60, 66, 24.5, 31.5, 30], "tops": [[27, 67, 37.86, 32.14, 56], [-15, 17, 60.5, 60.5, 54]],
		"main": 0, "front": 0, "door": [5, 30.5, 5.5] }

# open-top 4x4: flat bonnet, upright screen, roll bar, spare wheel on the tail
func _v_jeep(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var tyre := paint(Color("#1b1d1a"), 0.85)
	_four(ch, [-38.0, 40.0], 36.0, 18.0, 16.0, tyre, k["top"])
	for gx: float in [40.0, -38.0]:   # flat mudguards over the wheels
		for gz: float in [-30.0, 30.0]:
			P.append(pbox(Vector3(40, 3, 14), k["top"], Vector3(gx, 38, gz)))
	P.append(pbox(Vector3(124, 18, 48), k["top"], Vector3(4, 29, 0)))
	P.append(pbox(Vector3(124, 6, 50), k["low"], Vector3(4, 18, 0)))
	P.append(pbox(Vector3(4, 16, 46), k["glass"], Vector3(20, 46, 0)))   # upright screen
	for sz: float in [-23.0, 23.0]:
		P.append(pbox(Vector3(5, 18, 3), k["dark"], Vector3(20, 46, sz)))
	for cz: float in [-21.0, 21.0]:
		_bar(P, Vector3(-30, 38, cz), Vector3(-30, 62, cz), 3.0, k["dark"])
	_bar(P, Vector3(-30, 62, -21), Vector3(-30, 62, 21), 3.0, k["dark"])
	var seat := paint(Color("#2b3038"), 0.8)
	for sz: float in [-11.0, 11.0]:
		P.append(pbox(Vector3(5, 14, 14), seat, Vector3(-14, 44, sz)))
	var spare := Node3D.new()   # upright on the tail, facing back
	_wheel(spare, 0, 0, 14.0, 9.0, tyre, k["top"])
	spare.rotation.y = PI / 2
	spare.position = Vector3(-63, 20, 0) * U
	P.append(spare)
	P.append(pbox(Vector3(4, 10, 40), k["dark"], Vector3(66.5, 30, 0)))   # grille
	_lamps(P, k, 67, 32, [-17.0, 17.0], Vector3(4, 7, 7))
	_lamps(P, k, -58.5, 32, [-19.0, 19.0], Vector3(3, 5, 6), true)
	return { "side": [-56, 64, 22, 35, 24], "tops": [[23, 65, 38, 38, 40], [-57, -33, 38, 38, 40]],
		"main": 0, "front": 0 }

# timber hauler: a cab-over front and a long bed of logs between stakes
func _v_hauler(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var tyre := paint(Color("#1b1d1a"), 0.85)
	for wx: float in [-44.0, -24.0, 44.0]:
		for wz: float in [-34.0, 34.0]:
			_wheel(ch, wx, wz, 15.0, 14.0, tyre, k["top"])
	P.append(pbox(Vector3(130, 6, 44), k["dark"], Vector3(0, 20, 0)))   # frame
	P.append(pbox(Vector3(36, 40, 62), k["top"], Vector3(50, 42, 0)))   # cab
	P.append(pbox(Vector3(36, 6, 58), k["low"], Vector3(50, 19, 0)))
	P.append(pprism(PackedVector2Array([Vector2(56, 44), Vector2(68.5, 44), Vector2(68.5, 58),
			Vector2(58, 58)]), 56.0, k["glass"]))
	P.append(pbox(Vector3(10, 6, 50), k["dark"], Vector3(64, 26, 0)))   # bumper
	P.append(pbox(Vector3(84, 4, 60), k["dark"], Vector3(-22, 26, 0)))   # bed
	for sx: float in [-60.0, -36.0, -12.0, 12.0]:
		for sz: float in [-28.0, 28.0]:
			P.append(pbox(Vector3(3, 28, 3), k["dark"], Vector3(sx, 42, sz)))
	for lz: float in [-17.0, 0.0, 17.0]:
		_log(P, 84.0, 8.0, Vector3(-22, 36, lz))
	for lz: float in [-8.5, 8.5]:
		_log(P, 80.0, 8.0, Vector3(-22, 50, lz))
	P.append(pbox(Vector3(3, 4, 30), mat(Color("#ff9a2a"), true), Vector3(34, 64, 0)))   # beacon bar
	_lamps(P, k, 68.5, 34, [-22.0, 22.0])
	_lamps(P, k, -64, 28, [-24.0, 24.0], Vector3(3, 5, 8), true)
	return { "side": [33, 67, 26, 50, 31], "tops": [[33, 67, 62, 62, 60]], "main": 0, "front": 0 }

# --- Dunes
# open-top buggy: a narrow tub with two seats in a roll cage, engine out the back
func _v_buggy(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-40.0, 42.0], 38.0, 18.0, 24.0, paint(Color("#2a2622"), 0.9), paint(Color("#e9e2d4"), 0.4))
	P.append(pbox(Vector3(96, 8, 40), k["low"], Vector3(-2, 18, 0)))
	P.append(pbox(Vector3(70, 12, 44), k["top"], Vector3(-12, 28, 0)))   # tub
	P.append(pprism(PackedVector2Array([Vector2(23, 14), Vector2(66, 18), Vector2(66, 24),
			Vector2(23, 34)]), 44.0, k["top"]))   # nose
	var seat := paint(Color("#2b3038"), 0.8)
	for sz: float in [-10.0, 10.0]:
		P.append(pbox(Vector3(5, 16, 14), seat, Vector3(-14, 40, sz)))
		P.append(pbox(Vector3(12, 3, 14), seat, Vector3(-9, 35.5, sz)))
	for cz: float in [-19.0, 19.0]:   # roll cage: main hoop behind the seats, bars down to the dash
		_bar(P, Vector3(-22, 34, cz), Vector3(-22, 62, cz), 3.0, k["dark"])
		_bar(P, Vector3(-22, 62, cz), Vector3(14, 56, cz), 3.0, k["dark"])
		_bar(P, Vector3(14, 56, cz), Vector3(22, 34, cz), 3.0, k["dark"])
	_bar(P, Vector3(-22, 62, -19), Vector3(-22, 62, 19), 3.0, k["dark"])
	_bar(P, Vector3(14, 56, -19), Vector3(14, 56, 19), 3.0, k["dark"])
	P.append(pbox(Vector3(22, 12, 30), k["dark"], Vector3(-38, 39, 0)))   # engine
	for ez: float in [-8.0, 8.0]:
		_bar(P, Vector3(-46, 42, ez), Vector3(-56, 50, ez), 3.0, k["steel"])
	P.append(pbox(Vector3(2, 70, 2), k["dark"], Vector3(-48, 72, 16)))   # whip flag
	P.append(pbox(Vector3(18, 12, 1.5), k["top"], Vector3(-57, 100, 16)))   # flies off the back of the pole
	_lamps(P, k, 66.5, 21, [-13.0, 13.0], Vector3(3, 5, 8))
	_lamps(P, k, -47.5, 28, [-16.0, 16.0], Vector3(3, 4, 8), true)
	return { "side": [-46, 22, 23, 33, 22], "tops": [[-6, 23, 34, 34, 40], [24, 64, 33.77, 24.47, 40]],
		"main": 1, "front": 1 }

# desert rally truck: a tall cab-over, a cargo box with sand ladders, a roof scoop
func _v_rally(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-40.0, 42.0], 36.0, 20.0, 18.0, paint(Color("#2a2622"), 0.9), paint(Color("#e9e2d4"), 0.4))
	P.append(pbox(Vector3(124, 6, 48), k["dark"], Vector3(2, 24, 0)))
	P.append(soft_prism(rounded(PackedVector2Array([Vector2(16, 28), Vector2(68, 28), Vector2(68, 52),
			Vector2(56, 72), Vector2(16, 72)]), 4.0, 3), 62.0, 1.5, k["top"], 2, false))   # cab
	P.append(pprism(PackedVector2Array([Vector2(58, 54), Vector2(67.5, 54), Vector2(57, 70),
			Vector2(50, 70)]), 56.0, k["glass"]))
	P.append(pbox(Vector3(76, 32, 60), k["top"], Vector3(-24, 46, 0)))   # cargo box
	P.append(pbox(Vector3(76, 3, 61), k["low"], Vector3(-24, 31.5, 0)))
	P.append(pbox(Vector3(16, 8, 26), k["dark"], Vector3(26, 76, 0)))   # roof scoop
	for lz: float in [-18.0, 18.0]:   # sand ladders
		P.append(pbox(Vector3(60, 2, 12), mat(Color("#e8503a")), Vector3(-24, 63, lz)))
	_lamps(P, k, 68.5, 40, [-20.0, 0.0, 20.0])
	_lamps(P, k, -62.5, 40, [-22.0, 22.0], Vector3(3, 6, 8), true)
	return { "side": [-60, 12, 35, 59, 30], "tops": [[-61, 13, 62, 62, 60], [18, 54, 72, 72, 56]],
		"main": 0, "front": 1 }

# beach bug: a round little bubble car with a surfboard on the roof rack
func _v_bug(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-38.0, 40.0], 36.0, 17.0, 22.0, paint(Color("#2a2622"), 0.9), paint(Color("#e9e2d4"), 0.4))
	P.append(pprism(rounded(PackedVector2Array([Vector2(-58, 16), Vector2(64, 16), Vector2(66, 26),
			Vector2(40, 38), Vector2(20, 56), Vector2(-20, 58), Vector2(-50, 44), Vector2(-60, 28)]), 8.0, 4),
			58.0, k["top"]))
	P.append(pbox(Vector3(118, 5, 54), k["low"], Vector3(4, 16, 0)))
	P.append(pprism(PackedVector2Array([Vector2(-34, 40), Vector2(28, 40), Vector2(16, 54),
			Vector2(-18, 55)]), 60.0, k["glass"]))
	for rz: float in [-18.0, 18.0]:
		P.append(pbox(Vector3(44, 3, 3), k["dark"], Vector3(-2, 62, rz)))
	var board := soft_prism(rounded(PackedVector2Array([Vector2(-40, 0), Vector2(40, 0), Vector2(48, 2),
			Vector2(40, 4), Vector2(-40, 4)]), 1.5, 2), 18.0, 1.0, mat(Color("#2ab0c8")), 2, false)
	board.position = Vector3(0, 64, 0) * U
	P.append(board)
	_lamps(P, k, 62, 30, [-20.0, 20.0], Vector3(4, 8, 8))
	_lamps(P, k, -59, 30, [-18.0, 18.0], Vector3(3, 6, 8), true)
	return { "side": [-48, 40, 20, 36, 29], "tops": [[46, 60, 35.2, 28.8, 48]], "main": 0, "front": 0 }

# --- Highlands
# monster truck: huge tyres, the body lifted high on struts, light bar on the roof
func _v_monster(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-42.0, 46.0], 40.0, 26.0, 22.0, paint(Color("#1b1b1d"), 0.9), k["dark"])
	for wx: float in [-42.0, 46.0]:   # suspension struts
		for wz: float in [-24.0, 24.0]:
			_bar(P, Vector3(wx, 26, wz * 1.3), Vector3(wx + 6, 44, wz), 4.0, k["steel"])
	P.append(pbox(Vector3(80, 4, 36), k["dark"], Vector3(2, 26, 0)))   # frame
	P.append(pbox(Vector3(124, 6, 58), k["low"], Vector3(4, 44, 0)))
	P.append(pbox(Vector3(124, 12, 62), k["top"], Vector3(4, 53, 0)))
	P.append(pprism(PackedVector2Array([Vector2(-30, 58), Vector2(26, 58), Vector2(16, 76),
			Vector2(-28, 76)]), 54.0, k["glass"]))
	P.append(pbox(Vector3(46, 4, 58), k["top"], Vector3(-6, 78, 0)))   # roof
	P.append(pbox(Vector3(28, 6, 58), k["top"], Vector3(-44, 62, 0)))   # rear deck cover
	P.append(pbox(Vector3(5, 5, 50), k["dark"], Vector3(12, 82.5, 0)))   # light bar
	_lamps(P, k, 15, 82.5, [-18.0, -6.0, 6.0, 18.0], Vector3(3, 6, 8))
	P.append(pbox(Vector3(3, 4, 56), k["steel"], Vector3(69, 50, 0)))   # bull bar
	P.append(pbox(Vector3(3, 4, 56), k["steel"], Vector3(69, 38, 0)))
	for bz in [-24.0, 24.0]:
		P.append(pbox(Vector3(4, 16, 4), k["steel"], Vector3(69, 44, bz)))
	_lamps(P, k, 66.5, 53, [-20.0, 20.0])
	_lamps(P, k, -58.5, 53, [-20.0, 20.0], Vector3(3, 6, 10), true)
	return { "side": [-56, 64, 48, 58, 31],
		"tops": [[26, 66, 59, 59, 60], [-29, 17, 80, 80, 56], [-58, -30, 65, 65, 56]], "main": 0, "front": 0 }

# rock crawler: a bare tube frame on huge tyres, two seats, a winch on the nose
func _v_crawler(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-44.0, 46.0], 38.0, 24.0, 20.0, paint(Color("#1b1b1d"), 0.9), k["dark"])
	P.append(pbox(Vector3(100, 6, 34), k["low"], Vector3(0, 30, 0)))   # belly pan
	for cz: float in [-20.0, 20.0]:
		_bar(P, Vector3(-50, 34, cz), Vector3(56, 34, cz), 4.0, k["top"])
		_bar(P, Vector3(-30, 34, cz), Vector3(-26, 66, cz), 4.0, k["top"])
		_bar(P, Vector3(-26, 66, cz), Vector3(14, 64, cz), 4.0, k["top"])
		_bar(P, Vector3(14, 64, cz), Vector3(40, 36, cz), 4.0, k["top"])
		_bar(P, Vector3(-50, 34, cz), Vector3(-30, 54, cz), 4.0, k["top"])
		P.append(pbox(Vector3(56, 10, 2), k["top"], Vector3(-6, 40, 21.0 * signf(cz))))   # side panel
	_bar(P, Vector3(-26, 66, -20), Vector3(-26, 66, 20), 4.0, k["top"])
	_bar(P, Vector3(14, 64, -20), Vector3(14, 64, 20), 4.0, k["top"])
	P.append(pbox(Vector3(40, 2, 42), k["top"], Vector3(-6, 67, 0)))   # roof panel
	P.append(pbox(Vector3(22, 12, 26), k["dark"], Vector3(36, 40, 0)))   # engine
	P.append(pbox(Vector3(34, 3, 36), k["top"], Vector3(38, 47.5, 0)))   # bonnet over it
	var seat := paint(Color("#2b3038"), 0.8)
	for sz: float in [-9.0, 9.0]:
		P.append(pbox(Vector3(5, 16, 14), seat, Vector3(-16, 42, sz)))
	P.append(pbox(Vector3(8, 8, 20), k["steel"], Vector3(62, 36, 0)))   # winch
	P.append(pbox(Vector3(4, 4, 46), k["dark"], Vector3(16, 70, 0)))
	_lamps(P, k, 18.5, 70, [-15.0, -5.0, 5.0, 15.0], Vector3(3, 5, 7))
	_lamps(P, k, -52, 36, [-14.0, 14.0], Vector3(3, 5, 6), true)
	return { "side": [-32, 20, 36, 44, 22], "tops": [[22, 54, 49, 49, 34], [-25, 13, 68, 68, 40]],
		"main": 0, "front": 0 }

# six-wheel expedition truck: a cab and a boxy camper with a tent on the roof
func _v_expedition(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var tyre := paint(Color("#1b1b1d"), 0.9)
	for wx: float in [-46.0, -20.0, 46.0]:
		for wz: float in [-36.0, 36.0]:
			_wheel(ch, wx, wz, 18.0, 16.0, tyre, k["dark"])
	P.append(pbox(Vector3(130, 6, 46), k["dark"], Vector3(0, 24, 0)))
	P.append(pbox(Vector3(36, 30, 60), k["top"], Vector3(48, 42, 0)))   # cab
	P.append(pprism(PackedVector2Array([Vector2(52, 44), Vector2(66.5, 44), Vector2(62, 56),
			Vector2(52, 56)]), 54.0, k["glass"]))
	P.append(pbox(Vector3(80, 42, 62), k["top"], Vector3(-22, 48, 0)))   # camper
	for wx: float in [-44.0, -8.0]:
		for wz: float in [-31.3, 31.3]:
			P.append(pbox(Vector3(16, 10, 0.6), k["glass"], Vector3(wx, 56, wz)))
	P.append(pbox(Vector3(44, 8, 50), mat(Color("#3f6b3a")), Vector3(-24, 73, 0)))   # roof tent
	for ly: float in [34.0, 44.0, 54.0, 64.0]:
		P.append(pbox(Vector3(1.5, 2, 12), k["steel"], Vector3(-62.5, ly, 18)))
	P.append(pbox(Vector3(3, 4, 56), k["steel"], Vector3(68, 32, 0)))
	_lamps(P, k, 66.5, 36, [-20.0, 20.0])
	_lamps(P, k, -62.5, 34, [-24.0, 24.0], Vector3(3, 6, 8), true)
	return { "side": [-60, 16, 29, 49, 31],
		"tops": [[31, 65, 57, 57, 58], [-61, -47, 69, 69, 60], [-1, 17, 69, 69, 60]], "main": 0, "front": 0 }

# pod side: a triangle with a flat bottom and its peak over the axle, corners rounded
static func _pod_side(px: float, segs: int) -> PackedVector2Array:
	return rounded(PackedVector2Array([Vector2(px - 22, 0), Vector2(px + 22, 0), Vector2(px, 24)]),
			6.0, segs * 2, PackedFloat32Array([6.0, 6.0, 7.0]))

# tread stripes across a pod, each trimmed to the side profile so none pokes out
static func _pod_lugs(chassis: Node3D, prof: PackedVector2Array, px: float, lug: Material, z: float, w := POD_W, n := 5) -> void:
	for k in n:
		var lx := px - (n - 1) * 4.0 + k * 8.0
		var lo := INF
		var hi := -INF
		for i in prof.size():   # where the vertical line x = lx crosses the outline
			var a := prof[i]
			var b := prof[(i + 1) % prof.size()]
			if (a.x - lx) * (b.x - lx) <= 0.0 and a.x != b.x:
				var y := lerpf(a.y, b.y, (lx - a.x) / (b.x - a.x))
				lo = minf(lo, y)
				hi = maxf(hi, y)
		if hi - lo > 4.0:
			chassis.add_child(pbox(Vector3(3, hi - lo + 1.0, w + 1.0), lug, Vector3(lx, (lo + hi) * 0.5, z)))

# artwork wheel (detail 2): a tyre with rounded shoulders and tread blocks, a dished
# rim with five spokes and a hub cap on the outer face
func _wheel_hd(chassis: Node3D, x: float, z: float, r: float, w: float, tyre: Material, hub: Material) -> void:
	var c := Vector3(x, r, z)
	var out := signf(z) if z != 0.0 else 1.0
	var sh := minf(3.5, w * 0.2)
	chassis.add_child(pcyl(r, w - sh * 2.0, tyre, c, "z", 48))
	for s: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = (r - sh * 2.0) * U; tm.outer_radius = r * U
		tm.rings = 48; tm.ring_segments = 12
		tm.material = tyre
		mi.mesh = tm
		mi.position = (c + Vector3(0, 0, s * (w * 0.5 - sh))) * U
		mi.rotation.x = PI / 2
		chassis.add_child(mi)
	for k in 16:   # tread blocks round the tyre
		var an := TAU * k / 16.0
		var blk := pbox(Vector3(r * 0.22, 1.6, w - sh * 2.0 - 1.0), tyre, c + Vector3(cos(an), sin(an), 0) * (r + 0.3))
		blk.rotation.z = an + PI / 2
		chassis.add_child(blk)
	var face := c + Vector3(0, 0, out * (w * 0.5 - 0.6))
	chassis.add_child(pcyl(r * 0.64, 1.6, hub, face, "z", 40))
	chassis.add_child(pcyl(r * 0.5, 1.8, paint(Color("#15191f"), 0.6), face + Vector3(0, 0, out * 0.2), "z", 40))
	for k in 5:
		var an := TAU * k / 5.0
		var sp := pbox(Vector3(r * 0.46, 2.2, 1.6), hub, face + Vector3(cos(an), sin(an), 0) * r * 0.25 + Vector3(0, 0, out * 0.5))
		sp.rotation.z = an
		chassis.add_child(sp)
	chassis.add_child(pcyl(r * 0.16, 2.6, hub, face + Vector3(0, 0, out * 0.8), "z", 24))

# a wheel on the chassis: tyre plus a painted hub on the outer face
func _wheel(chassis: Node3D, x: float, z: float, r: float, w: float, tyre: Material, hub: Material) -> void:
	_wheels_seen.append([chassis, x, z, r, w])
	if OS.get_environment("PROTO_WHEEL") != "" and detail == 1:
		_wheel_mid(chassis, x, z, r, w, tyre, hub)
		return
	if detail > 1:
		_wheel_hd(chassis, x, z, r, w, tyre, hub)
		return
	for layer in 2:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var rr := r if layer == 0 else r * 0.5
		cm.top_radius = rr * U; cm.bottom_radius = rr * U
		cm.height = (w if layer == 0 else w + 2.0) * U
		cm.radial_segments = 14 if detail == 1 else 40; cm.rings = 1
		cm.material = tyre if layer == 0 else hub
		mi.mesh = cm
		mi.position = Vector3(x, r, z) * U
		mi.rotation.x = PI / 2
		chassis.add_child(mi)

func _wheel_mid(chassis: Node3D, x: float, z: float, r: float, w: float, tyre: Material, hub: Material) -> void:
	var c := Vector3(x, r, z)
	var out := signf(z) if z != 0.0 else 1.0
	var rub := paint(Color("#34383f"), 0.8)
	if hub is StandardMaterial3D and (hub as StandardMaterial3D).albedo_color.get_luminance() < 0.2:
		var st := paint(Color("#b4bcc6"), 0.3)
		st.metallic = 0.6
		hub = st
	var sh := minf(2.5, w * 0.18)
	chassis.add_child(pcyl(r, w - sh * 2.0, rub, c, "z", 16))
	chassis.add_child(pcyl(r - sh, w, rub, c, "z", 16))
	for k in (0 if OS.get_environment("PROTO_TREAD") == "0" else 10):
		var an := TAU * k / 10.0
		var blk := pbox(Vector3(r * 0.26, 1.4, w - sh * 2.0 - 1.0), rub, c + Vector3(cos(an), sin(an), 0) * (r + 0.2))
		blk.rotation.z = an + PI / 2
		chassis.add_child(blk)
	var face := c + Vector3(0, 0, out * (w * 0.5))
	chassis.add_child(pcyl(r * 0.66, 1.4, hub, face, "z", 16))
	chassis.add_child(pcyl(r * 0.52, 1.6, paint(Color("#20252c"), 0.6), face + Vector3(0, 0, out * 0.2), "z", 16))
	for k in 5:
		var an := TAU * k / 5.0 + 0.3
		var sp := pbox(Vector3(r * 0.5, r * 0.11, 1.4), hub, face + Vector3(cos(an), sin(an), 0) * r * 0.26 + Vector3(0, 0, out * 0.5))
		sp.rotation.z = an
		chassis.add_child(sp)
	chassis.add_child(pcyl(r * 0.15, 2.4, hub, face + Vector3(0, 0, out * 0.8), "z", 10))

var _wheels_seen: Array = []

# a fender flare: three slanted panels round the top of a wheel, on its outer half
func _arch(P: Array, x: float, z: float, r: float, w: float, m: Material) -> void:
	var sg := signf(z)
	var depth := w * 0.6 + 2.0
	var zc := z + sg * (w * 0.5 - depth * 0.5 + 1.5)
	var R := r + 3.0
	var angs := [170.0, 128.0, 52.0, 10.0]
	for i in 3:
		var a := Vector3(x + cos(deg_to_rad(angs[i])) * R, r + sin(deg_to_rad(angs[i])) * R, zc)
		var b := Vector3(x + cos(deg_to_rad(angs[i + 1])) * R, r + sin(deg_to_rad(angs[i + 1])) * R, zc)
		var seg := pbox(Vector3((b - a).length() + 2.5, 3.0, depth), m, (a + b) * 0.5)
		seg.rotation.z = atan2(b.y - a.y, b.x - a.x)
		P.append(seg)

func _bumper(P: Array, k: Dictionary, x: float, y: float, hw: float, h := 6.0) -> void:
	P.append(pbox(Vector3(5, h, hw * 2.0), k["steel"], Vector3(x, y, 0)))
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(8, h, 5), k["steel"], Vector3(x - signf(x) * 2.0, y, s * (hw - 2.0))))
	P.append(pbox(Vector3(5.4, 1.4, hw * 1.2), k["dark"], Vector3(x, y, 0)))

func _grille(P: Array, k: Dictionary, x: float, y: float, w: float, h: float) -> void:
	P.append(pbox(Vector3(1.6, h, w), k["dark"], Vector3(x, y, 0)))
	var n := maxi(2, int(h / 3.5))
	for i in n:
		P.append(pbox(Vector3(2.2, 1.0, w - 2.0), k["steel"], Vector3(x + 0.3, y - h * 0.5 + (i + 0.5) * h / n, 0)))

func _mirrors(P: Array, k: Dictionary, x: float, y: float, hw: float, m: Material) -> void:
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2, 1.5, 5), k["dark"], Vector3(x - 1, y - 1.5, s * (hw + 2.5))))
		P.append(pbox(Vector3(2.5, 4, 5), m, Vector3(x - 2, y + 1, s * (hw + 5.0))))

func _seams(P: Array, k: Dictionary, xs: Array, y0: float, y1: float, hw: float) -> void:
	for x: float in xs:
		for s: float in [-1.0, 1.0]:
			P.append(pbox(Vector3(0.8, y1 - y0, 0.6), k["dark"], Vector3(x, (y0 + y1) * 0.5, s * (hw + 0.2))))

func _proto_details(id: String, ch: Node3D, P: Array, k: Dictionary) -> void:
	var arches := ["pickup", "rally", "hauler", "expedition"]
	if id in arches:
		for wh: Array in _wheels_seen:
			if wh[0] == ch:
				_arch(P, wh[1], wh[2], wh[3], wh[4], k["low"])
	match id:
		"snowcat":
			_bumper(P, k, 68, 18, 30)
			_grille(P, k, 66.6, 28, 22, 8)
			_bumper(P, k, -60, 18, 30)
			_mirrors(P, k, 40, 48, 28, k["top"])
		"van":
			_bumper(P, k, 68, 18, 30)
			_grille(P, k, 66.6, 28, 22, 8)
			_bumper(P, k, -60, 18, 30)
			_mirrors(P, k, 44, 46, 29, k["top"])
		"pickup":
			_bumper(P, k, 70, 21, 29)
			_bumper(P, k, -62, 22, 29)
			_mirrors(P, k, 24, 40, 30, k["top"])
			_seams(P, k, [26.0, -16.0], 24.0, 36.0, 30.0)
		"jeep":
			_bumper(P, k, 68.5, 21, 25)
			_bumper(P, k, -59, 21, 25)
		"hauler":
			_grille(P, k, 68.2, 36, 30, 12)
			_bumper(P, k, -65, 24, 28)
			_mirrors(P, k, 64, 50, 31, k["top"])
		"rally":
			_bumper(P, k, 70, 30, 30)
			_grille(P, k, 68.2, 40, 24, 10)
			_bumper(P, k, -64, 30, 30)
			_mirrors(P, k, 58, 56, 31, k["top"])
		"bug":
			_bumper(P, k, 66, 18, 28, 5)
			_bumper(P, k, -61, 18, 28, 5)
			_seams(P, k, [22.0, -22.0], 18.0, 34.0, 29.0)
		"buggy":
			_bumper(P, k, -50, 22, 18)
		"monster":
			_grille(P, k, 66.6, 46, 26, 8)
			_bumper(P, k, -60, 44, 30)
			_mirrors(P, k, 22, 62, 31, k["top"])
			_seams(P, k, [26.0, -30.0], 47.0, 59.0, 31.0)
		"expedition":
			_grille(P, k, 66.6, 46, 26, 10)
			_bumper(P, k, -64, 30, 30)
			_mirrors(P, k, 62, 52, 30, k["top"])
		"crawler":
			_bumper(P, k, -54, 34, 20, 5)

static var _glass_shader: Shader
static func proto_glass() -> ShaderMaterial:
	if _glass_shader == null:
		_glass_shader = Shader.new()
		_glass_shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
void fragment() {
	vec3 r = reflect(-VIEW, NORMAL);
	vec3 rw = (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float y = rw.y;
	vec3 sky = mix(vec3(0.30, 0.45, 0.58), vec3(0.72, 0.85, 0.95), smoothstep(0.0, 0.8, y));
	vec3 gnd = vec3(0.16, 0.19, 0.23);
	vec3 env = mix(gnd, sky, smoothstep(-0.05, 0.1, y));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 base = vec3(0.10, 0.17, 0.24);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float band = smoothstep(0.82, 0.9, fract((wp.x + wp.z) * 2.2 + wp.y * 1.5)) * (1.0 - smoothstep(0.9, 0.98, fract((wp.x + wp.z) * 2.2 + wp.y * 1.5)));
	ALBEDO = base;
	EMISSION = env * (0.35 + 0.5 * fres) + vec3(band * 0.35);
	ROUGHNESS = 0.08;
	METALLIC = 0.2;
	SPECULAR = 0.9;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _glass_shader
	return m

# ---------------------------------------------------------------- liveries
# Thin painted panels laid just proud of the body, fitted to each vehicle's layout (the
# flat flanks and the tops its builder returns; see the vehicles above).

# a thin strip lying on a top face t, from x a to x b along it, centred across at z
static func _strip(t: Array, a: float, b: float, z: float, wz: float, m: Material, h := 0.6) -> MeshInstance3D:
	var s := (float(t[3]) - float(t[2])) / (float(t[1]) - float(t[0]))
	var ang := atan(s)
	var xm := (a + b) * 0.5
	var y := float(t[2]) + (xm - float(t[0])) * s
	var p := pbox(Vector3((b - a) / cos(ang), h, wz), m, Vector3(xm, y + h * 0.5 + 0.05, z))
	p.rotation.z = ang
	return p

static func _top_y(t: Array, x: float) -> float:
	return float(t[2]) + (x - float(t[0])) * (float(t[3]) - float(t[2])) / (float(t[1]) - float(t[0]))

static func _top_angle(t: Array) -> float:
	return atan((float(t[3]) - float(t[2])) / (float(t[1]) - float(t[0])))

func _livery(parts_list: Array, look: Dictionary, col: Color, lay: Dictionary) -> void:
	var lv := String(look.get("livery", "none"))
	if lv == "none" or lv == "":
		return
	if proto_cc and lv == "stripes":   # clean look: the twin stripes are painted on the shell itself
		return
	var ac: Color = look.get("accent", Color("#f4f1ea"))
	var am := finish_paint(ac, "gloss")
	var sd: Array = lay["side"]
	var tops: Array = lay["tops"]
	var mt: Array = tops[int(lay.get("main", 0))]
	var ft: Array = tops[int(lay.get("front", 0))]
	var x0 := float(sd[0])
	var x1 := float(sd[1])
	var y0 := float(sd[2])
	var y1 := float(sd[3])
	var zs := float(sd[4]) + 0.3
	var L := x1 - x0
	var H := y1 - y0
	var xm := (x0 + x1) * 0.5
	match lv:
		"stripes":   # two stripes nose to tail over every top
			for t: Array in tops:
				var w := float(t[4])
				var off := minf(7.5, w * 0.17)
				for z: float in [-off, off]:
					parts_list.append(_strip(t, float(t[0]) + 0.5, float(t[1]) - 0.5, z, minf(7.0, w * 0.14), am))
		"number":   # a roundel with a number on the main top and on both flanks
			var disc := mat(ac)
			var num := mat(col.darkened(0.2) if ac.get_luminance() > 0.5 else Color("#f4f1ea"))
			var tx := (float(mt[0]) + float(mt[1])) * 0.5
			var r := minf(12.0, minf(float(mt[1]) - float(mt[0]), float(mt[4])) * 0.4)
			var rn := _roundel(Vector3(tx, _top_y(mt, tx) + 0.1, 0), "y", r, disc, num)
			rn.rotation.z = _top_angle(mt)
			parts_list.append(rn)
			var door: Array = lay.get("door", [xm, (y0 + y1) * 0.5, minf(6.2, minf(H * 0.42, L * 0.2))])
			for side: float in [1.0, -1.0]:
				parts_list.append(_roundel(Vector3(door[0], door[1], (zs - 0.2) * side), "z" if side > 0 else "-z",
						float(door[2]), disc, num))
		"flash":   # speed lines down both flanks and a pair along the front top
			var th_ := clampf(H / 14.0, 0.6, 1.4)
			for side: float in [1.0, -1.0]:
				for ln: Array in [[0.78, 0.41, 0.75, 3.0], [0.62, 0.46, 0.46, 1.6], [0.42, 0.54, 0.25, 1.0]]:
					parts_list.append(pbox(Vector3(L * ln[0], ln[3] * th_, 0.6), am,
							Vector3(x0 + L * ln[1], y0 + H * ln[2], zs * side)))
			var fl := float(ft[1]) - float(ft[0])
			for z: float in [-1.0, 1.0]:
				parts_list.append(_strip(ft, float(ft[0]) + fl * 0.15, float(ft[1]) - fl * 0.1,
						z * (float(ft[4]) * 0.5 - 5.0), 3.0, am))
		"twotone":   # the upper half of the flanks and the other tops in the accent colour
			for i in tops.size():
				if i != int(lay.get("main", 0)):
					var t: Array = tops[i]
					parts_list.append(_strip(t, float(t[0]), float(t[1]), 0.0, float(t[4]) + 0.6, am))
			for side: float in [1.0, -1.0]:
				parts_list.append(pbox(Vector3(L, H * 0.45, 0.6), am, Vector3(xm, y1 - H * 0.225, zs * side)))
		"checker":   # a chequered band across the front of the front top
			var wht := finish_paint(Color("#f4f1ea"), "gloss")
			var blk := finish_paint(Color("#1d2229"), "gloss")
			var sq := float(ft[4]) / 8.0
			for r in 2:
				var b := float(ft[1]) - 1.0 - r * sq
				for c in 8:
					var z := -float(ft[4]) * 0.5 + (c + 0.5) * sq
					parts_list.append(_strip(ft, b - sq, b, z, sq, wht if (r + c) % 2 == 0 else blk))
		"bolt":   # a lightning bolt along each flank and one on the main top
			for side: float in [1.0, -1.0]:
				for q: PackedVector2Array in _bolt_quads():
					var mq := PackedVector2Array()
					for p in q:   # drawn for a flank x -56..58, y 25.5..34.5: fit it to this one
						mq.append(Vector2(x0 + 2.0 + (p.x + 56.0) / 114.0 * (L - 4.0), y0 + H * (0.1 + (p.y - 25.5) / 9.0 * 0.8)))
					var bp := pprism(mq, 0.6, am)
					bp.position.z = zs * side * U
					parts_list.append(bp)
			var tx := (float(mt[0]) + float(mt[1])) * 0.5
			var s := minf((float(mt[1]) - float(mt[0]) - 4.0) / 32.0, (float(mt[4]) - 6.0) / 18.0)
			var rb := _flat_bolt(am, clampf(s, 0.3, 1.4))
			rb.position = Vector3(tx, _top_y(mt, tx) + 0.4, 0) * U
			rb.rotation.z = _top_angle(mt)
			parts_list.append(rb)
		"glow":   # neon strips along the flanks' edges and down the main top
			var nc: Color = col if String(look.get("finish", "")) == "neon" else Color("#3ff2ff")
			var nm := mat(nc, true)
			nm.emission_enabled = true
			nm.emission = nc
			nm.emission_energy_multiplier = 2.0
			for side: float in [1.0, -1.0]:
				parts_list.append(pbox(Vector3(L, 1.2, 1.2), nm, Vector3(xm, y1 + 0.2, (zs - 0.2) * side)))
				parts_list.append(pbox(Vector3(L - 6.0, 1.6, 1.2), nm, Vector3(xm, y0 + 0.6, (zs + 0.2) * side)))
			parts_list.append(_strip(mt, float(mt[0]) + 1.0, float(mt[1]) - 1.0, 0.0, 1.4, nm, 1.0))

# a round badge with a number (Label3D) on top of it
func _roundel(pos: Vector3, facing: String, r: float, disc: Material, num: Material) -> Node3D:
	var n := Node3D.new()
	n.position = pos * U
	var d := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * U; cm.bottom_radius = r * U; cm.height = 0.8 * U
	cm.radial_segments = 24 if detail == 1 else 48; cm.rings = 1
	cm.material = disc
	d.mesh = cm
	n.add_child(d)
	var lb := Label3D.new()
	lb.text = "7"
	lb.font = load("res://fonts/Bungee-Regular.ttf")
	lb.font_size = 96
	lb.outline_size = 0
	lb.pixel_size = r * 1.25 * U / 96.0
	lb.modulate = (num as StandardMaterial3D).albedo_color
	lb.shaded = true
	lb.double_sided = false
	n.add_child(lb)
	match facing:   # the badge is built facing up (+y): turn it onto a door
		"y":   # on the deck: reads from behind the car
			lb.basis = Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
			lb.position = Vector3(0, 0.5 * U, 0)
		"z":
			d.rotation.x = PI / 2
			lb.position = Vector3(0, 0, 0.5 * U)
		"-z":
			d.rotation.x = PI / 2
			lb.rotation.y = PI
			lb.position = Vector3(0, 0, -0.5 * U)
	return n

# the side bolt as convex quads (pprism fans each profile), x along the car, y up
static func _bolt_quads() -> Array:
	return [
		PackedVector2Array([Vector2(-56, 34.5), Vector2(-6, 34.5), Vector2(-2, 30.5), Vector2(-56, 31.0)]),
		PackedVector2Array([Vector2(-6, 34.5), Vector2(2, 34.5), Vector2(8, 25.5), Vector2(0, 25.5)]),
		PackedVector2Array([Vector2(0, 25.5), Vector2(4, 30.0), Vector2(58, 27.5), Vector2(58, 25.5)]),
	]

# a bolt lying on the roof, pointing forward
func _flat_bolt(m: Material, s := 1.0) -> Node3D:
	var n := Node3D.new()
	for q: PackedVector2Array in [
			PackedVector2Array([Vector2(-24, -9), Vector2(-2, -3), Vector2(-2, 3), Vector2(-24, -5)]),
			PackedVector2Array([Vector2(-6, -3), Vector2(2, -3), Vector2(-2, 5), Vector2(-10, 5)]),
			PackedVector2Array([Vector2(-2, 3), Vector2(8, 5), Vector2(8, 9), Vector2(-2, 5)])]:
		# profile drawn in (x, z): build it as a thin prism then lay it flat
		var sq := PackedVector2Array()
		for v in q:
			sq.append((v + Vector2(8, 0)) * s)   # centred on the origin
		var p := pprism(sq, 0.6, m)
		p.rotation.x = PI / 2
		n.add_child(p)
	return n

# the AI rivals each wear a livery of their own so the field looks like a team grid
static func rival_look(c) -> Dictionary:
	var lv := { "Vesna": "stripes", "Okoro": "number", "Brandt": "flash" }
	var col: Color = c.color
	return { "livery": lv.get(c.name, "none"), "finish": "gloss",
		"accent": Color("#1d2229") if col.get_luminance() > 0.62 else Color("#f4f1ea") }

# looks: the cosmetic look of each human player's car (by player number); the AI rivals
# wear their own fixed liveries (RIVAL_LIVERIES by roster colour)
func setup_cars(race: Race, has_ghost: bool, looks := {}, has_gold := false) -> void:
	wind.clear()
	widen = 0.0
	_winds.clear()
	for cn in car_nodes:
		cn["root"].queue_free()
		cn["tether"].queue_free()
	car_nodes.clear()
	if ghost_node:
		ghost_node.queue_free()
		ghost_node = null
	if gold_node:
		gold_node.queue_free()
		gold_node = null
	for c in race.cars:
		var lk: Dictionary = looks.get(c.human, {}) if c.human >= 0 else rival_look(c)
		var root := _make_car(c.color, false, lk)
		dyn_root.add_child(root)
		var tm := CylinderMesh.new()
		tm.top_radius = 3.5 * U
		tm.bottom_radius = 3.5 * U
		tm.height = 1.0
		tm.radial_segments = 6
		tm.rings = 1
		tm.material = mat(lk.get("rope", c.color), true)
		var tether := MeshInstance3D.new()
		tether.mesh = tm
		tether.visible = false
		tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		dyn_root.add_child(tether)
		var marker: MeshInstance3D = null
		if c.human >= 0:
			marker = cyl(16, 26, c.color, Vector3(0, 120, 0), 0.0, 3)
			marker.set_surface_override_material(0, mat(c.color, true))
			marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(marker)
		car_nodes.append({ "root": root, "body": root.get_meta("body"), "chassis": root.get_meta("chassis"), "tether": tether, "marker": marker,
			"roll": 0.0, "roll_v": 0.0, "pitch": 0.0, "pitch_v": 0.0, "heave": 0.0, "heave_v": 0.0,
			"slope": 0.0, "was_air": false, "prev_vel": c.vel, "acc": Vector2.ZERO,
			"heft": heft(String(root.get_meta("vid", ""))) })
	if has_ghost:
		ghost_node = _make_car(COL_CHALK, true)
		ghost_node.visible = false
		dyn_root.add_child(ghost_node)
	if has_gold:
		gold_node = _make_car(COL_GOLD_GHOST, true, {}, COL_GOLD_GHOST)
		gold_node.visible = false
		gold_node.set_meta("gold_ghost", true)
		dyn_root.add_child(gold_node)

# The ideal line (docs/monetization.md): the Gold ghost's path as a pale gold ribbon on the
# road, with a mark where it hooks (gold) and lets go (chalk). Visual only, for one run.
func show_ideal_line(trace: Array, hooks: Array) -> void:
	clear_ideal_line()
	if trace.size() < 3 or track == null:
		return
	var im := ImmediateMesh.new()
	var m := mat(Color(COL_GOLD_GHOST, 0.5), true)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, m)
	var pts: Array = []
	for v in trace:
		var p := Vector2(v.x, v.y)
		var nr := track.nearest_raw(p)
		pts.append(w3(p, track.height_at(track.s_of(nr["i"], nr["t"])) + ROAD_Y + 3.0))
	var hw := 7.0 * U
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := b - a
		if d.length() < 0.0001:
			continue
		var side := Vector3(-d.z, 0, d.x).normalized() * hw
		for q in [a - side, a + side, b + side, a - side, b + side, b - side]:
			im.surface_add_vertex(q)
	im.surface_end()
	# marks where the rope is hooked and let go
	var mk := ImmediateMesh.new()
	var mm := mat(Color(1, 1, 1, 0.9), true)
	mm.vertex_color_use_as_albedo = true
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mk.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mm)
	var marks := 0
	for i in range(1, mini(hooks.size(), pts.size())):
		if hooks[i] == hooks[i - 1]:
			continue
		marks += 1
		var c: Vector3 = pts[i] + Vector3(0, 0.5 * U, 0)
		var col: Color = COL_GOLD_GHOST if hooks[i] else COL_CHALK
		var r := 16.0 * U
		for k in 12:
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			for q in [c, c + Vector3(cos(a0), 0, sin(a0)) * r, c + Vector3(cos(a1), 0, sin(a1)) * r]:
				mk.surface_set_color(col)
				mk.surface_add_vertex(q)
	if marks > 0:
		mk.surface_end()
	ideal_node = MeshInstance3D.new()
	ideal_node.mesh = im
	ideal_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ideal_node.set_meta("ideal_line", true)
	ideal_node.set_meta("marks", marks)
	if marks > 0:
		var mki := MeshInstance3D.new()
		mki.mesh = mk
		mki.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ideal_node.add_child(mki)
	dyn_root.add_child(ideal_node)

func clear_ideal_line() -> void:
	if ideal_node and is_instance_valid(ideal_node):
		ideal_node.queue_free()
	ideal_node = null

func car_height(race: Race, c) -> float:
	var base := track.height_at(c.s)
	if c.fall > 0.0:
		return base - (0.9 - c.fall) * 260.0
	if c.air > 0.0 and c.air_max > 0.0:
		var t: float = 1.0 - c.air / c.air_max
		return base + RAMP_H * (1.0 - t) + 70.0 * sin(PI * t)
	for j in track.jumps:  # rolling up the ramp
		var into := fposmod(c.s - j["s"], track.L) - track.L
		if into > -RAMP_LEN and into <= 0.0:
			return base + RAMP_H * (1.0 + into / RAMP_LEN)
	return base

# A ghost replays positions only, so it finds its own place on the road, like race.gd does
# for a car: from the segment it was on last frame (hint). A fresh ghost starts from segment 0,
# the start line (which lies by a bridge on Knot); a hint too far away falls back to a search of
# the whole track. Taking the nearest segment of the whole track every frame flipped between the
# deck and the lane below where the road crosses itself, so the ghosts jumped on and off the
# bridges (Guillaume, 2026-11-22).
static func ghost_road(tr: TrackData, p: Vector2, hint: int) -> Dictionary:
	var nr := tr.nearest(p, hint)
	return { "seg": nr["i"], "h": tr.height_at(tr.s_of(nr["i"], nr["t"])) }

# ---------------------------------------------------------------- per frame
func sync(race: Race, phase: String, ghost_sample, aims: Dictionary, dt: float, gold_sample = null) -> void:
	fx_time += dt
	# the boost chevrons pulse
	if boost_mat:
		boost_mat.emission_energy_multiplier = 0.6 + 0.6 * (0.5 + 0.5 * sin(fx_time * 7.0))
	# rotors
	for idx in tower_nodes:
		var tn: Dictionary = tower_nodes[idx]
		var a: TrackData.Anchor = track.anchors[idx]
		tn["spinner"].rotation.y = -a.spin
		for m in 2:
			tn["rings"][m].visible = false
	for idx in aims:
		var cols: Array = aims[idx]
		for m in mini(2, cols.size()):
			var ring: MeshInstance3D = tower_nodes[idx]["rings"][m]
			ring.visible = true
			if ring.get_meta("col", Color.BLACK) != cols[m]:
				ring.set_surface_override_material(0, mat(cols[m], true))
				ring.set_meta("col", cols[m])
	# posts
	for k in post_nodes.size():
		post_nodes[k].visible = not track.obstacles[k]["gone"]
	# gems: hidden once player 1 has them
	if race and race.cars.size():
		var me = race.cars[0]
		for k in gem_nodes.size():
			var g: MeshInstance3D = gem_nodes[k]
			g.visible = not me.got.has(k)
			g.rotation.y = fx_time * 1.8 + k
			g.position.y = g.get_meta("base_y") + sin(fx_time * 3.0 + k) * 0.06
	if race:
		for k in race.cars.size():
			var c = race.cars[k]
			var cn: Dictionary = car_nodes[k]
			var root: Node3D = cn["root"]
			var y := car_height(race, c)
			root.position = w3(c.pos, y + ROAD_Y)
			if c.human >= 0:
				_wind_car(c, y, dt)
			var spin: float = (0.9 - c.fall) * 3.0 if c.fall > 0.0 else 0.0
			root.rotation = Vector3(0, -(c.h + spin), 0)
			var sc := maxf(0.05, c.fall / 0.9) * 0.8 if c.fall > 0.0 else 1.0
			root.scale = Vector3.ONE * sc
			_suspension(c, cn, dt)
			_plough(c, cn, y, dt)
			if cn["marker"]:
				cn["marker"].visible = phase != "results"
				cn["marker"].position.y = (120.0 + sin(fx_time * 4.0) * 6.0) * U
			# tether: tower top to car
			var tether: MeshInstance3D = cn["tether"]
			if c.hook >= 0:
				var a: TrackData.Anchor = track.anchors[c.hook]
				var dir: Vector2 = (c.pos - a.pos).normalized()
				var from := w3(a.pos + dir * 20.0, rotor_h[c.hook] + 12.0)
				var to := w3(c.pos, y + ROAD_Y + 34.0)
				var mid := (from + to) * 0.5
				var len := from.distance_to(to)
				tether.visible = true
				var yax := (to - from).normalized()
				var xax := yax.cross(Vector3.FORWARD if absf(yax.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
				var zax := xax.cross(yax)
				tether.transform = Transform3D(Basis(xax, yax * len, zax), mid)
			else:
				tether.visible = false
		for pair in [[ghost_node, ghost_sample], [gold_node, gold_sample]]:
			var gn: Node3D = pair[0]
			var smp = pair[1]
			if gn == null:
				continue
			if smp != null and phase != "menu":
				gn.visible = true
				var gp := Vector2(smp.x, smp.y)
				var gr := ghost_road(track, gp, gn.get_meta("seg", 0))
				gn.set_meta("seg", gr["seg"])
				gn.position = w3(gp, gr["h"] + ROAD_Y)
				gn.rotation = Vector3(0, -smp.z, 0)
			else:
				gn.visible = false
				gn.set_meta("seg", 0)  # a ghost's lap starts on the start line, segment 0
	_update_fx(dt)
	_update_wind(dt)

# Things that first appear mid-race (the ghosts at the end of the first Time Trial lap, the
# rope on the first hook, sparks, the release wind) each need shader pipelines that no frame
# before has drawn. Drawing them for the first time compiled those pipelines on the spot: a
# frame frozen for a moment as the car crossed the finish line (Guillaume, 2026-12-26). So the
# loading screen draws one of each beside the player's car (prewarm), hidden behind the
# loading art, then puts them away again (prewarm_end) before the countdown shows the track.
var _warm_nodes: Array = []
func prewarm() -> void:
	prewarm_end()
	if car_nodes.is_empty() or not is_instance_valid(camera):
		return
	# a few metres in front of the lens (the cars only take their places on the first sync)
	var at: Vector3 = camera.global_position - camera.global_basis.z * 8.0
	var nodes: Array = []
	for gn in [ghost_node, gold_node]:
		if gn:
			gn.position = at
			nodes.append(gn)
	for cn in car_nodes:
		var t: MeshInstance3D = cn["tether"]
		t.transform = Transform3D(Basis.IDENTITY, at)
		nodes.append(t)
	if not spark_pool.is_empty():
		var sp: MeshInstance3D = spark_pool[0]
		if not spark_mats.has(COL_CHALK):
			spark_mats[COL_CHALK] = mat(COL_CHALK, true)
		sp.material_override = spark_mats[COL_CHALK]
		sp.position = at
		sp.scale = Vector3.ONE
		nodes.append(sp)
	if not _wind_pool.is_empty() and not _wind_mats.is_empty():
		var wm: MeshInstance3D = _wind_pool[0]
		wm.material_override = _wind_mats[2]
		wm.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.3), at)
		nodes.append(wm)
	for n in nodes:
		n.visible = true
	_warm_nodes = nodes

func prewarm_end() -> void:
	for n in _warm_nodes:
		if is_instance_valid(n):
			n.visible = false
	_warm_nodes = []

# Visual suspension (gameplay physics untouched). The chassis (wheels) follows the road
# slope; the body sits on springs above it: it rolls out of the swing and the drift, squats
# when accelerating, dives when slowed, and bounces on landings. Weight (Guillaume,
# 2026-12-27: "Give me weight to the cars") comes from each vehicle's own heft: a heavy
# one is sprung softer and slower, so its body takes a moment to lean into a bend, leans
# further, swings back past level when the rope lets go and settles over a couple of
# wobbles; a light one answers quickly and settles at once. Knocks (a wall, a post, the rope
# snapping taut) kick the body as a blow rather than a lean: the heavier the car, the
# smaller the kick but the longer it rings. The camera never follows any of this.
const SUSP_W := 8.6          # body natural frequency (rad/s) of a heft 1 vehicle
const SUSP_ZETA := 0.42      # damping ratio of a heft 1 vehicle: settles after one visible swing back
const ROLL_PER_ACC := 6.5e-5 # body roll (rad) per unit of side acceleration, before saturation
const PITCH_PER_ACC := 6.0e-5
const ROLL_MAX := 0.15       # the roll saturates smoothly towards this (no flat clamp)
const PITCH_MAX := 0.1
const ACC_SMOOTH := 0.05     # s: the body feels the forces through tyres and springs
const KICK_ACC := 4500.0     # frame accelerations beyond this are knocks, not leans
const KICK_ROLL := 0.0016    # roll rate (rad/s) per unit of knock speed change
const KICK_PITCH := 0.0012
const KICK_HEAVE := 0.18
# heft by vehicle: 1 is the pickup. Sets the spring (frequency ~ 1/sqrt(heft)), the
# damping (heavier floats a little more), how far it leans and how hard knocks kick it.
const HEFT := { "sled": 0.6, "buggy": 0.6, "bug": 0.7, "rally": 0.8, "jeep": 0.9, "pickup": 1.0,
	"van": 1.2, "crawler": 1.2, "monster": 1.3, "snowcat": 1.5, "hauler": 1.5, "expedition": 1.5 }

static func heft(vid: String) -> float:
	return float(HEFT.get(vid, 1.0))

func _spring(cn: Dictionary, key: String, target: float, dt: float) -> float:
	var m: float = cn.get("heft", 1.0)
	var w := SUSP_W / sqrt(m)
	var z := SUSP_ZETA * (1.15 - 0.15 * m)
	var x: float = cn[key]
	var v: float = cn[key + "_v"]
	# two half steps keep a stiff light car stable on a slow frame
	for i in 2:
		v += (w * w * (target - x) - 2.0 * z * w * v) * dt * 0.5
		x += v * dt * 0.5
	cn[key] = x
	cn[key + "_v"] = v
	return x

# a lean that grows with the force and eases into its limit
static func _soft(x: float, lim: float) -> float:
	return lim * tanh(x / lim)

func _suspension(c, cn: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	var body: Node3D = cn["body"]
	var chassis: Node3D = cn["chassis"]
	var m: float = cn.get("heft", 1.0)
	var hd := Vector2.from_angle(c.h)
	var side := TrackData.perp(hd)
	var dv: Vector2 = c.vel - cn["prev_vel"]
	cn["prev_vel"] = c.vel
	# split the frame's speed change into a steady force (the lean) and a knock (the kick)
	var acc := dv / dt
	var kick := Vector2.ZERO
	if acc.length() > KICK_ACC and c.fall <= 0.0:
		kick = dv - acc.limit_length(KICK_ACC) * dt
		acc = acc.limit_length(KICK_ACC)
	cn["acc"] = (cn["acc"] as Vector2).lerp(acc, 1.0 - exp(-dt / ACC_SMOOTH))
	var a_fwd: float = cn["acc"].dot(hd)
	var a_side: float = cn["acc"].dot(side)
	# road slope under the car, signed along the car's heading
	var dir_sign := 1.0
	var td: Vector2 = track.seg_dir[c.seg]
	if td.dot(hd) < 0.0:
		dir_sign = -1.0
	var dh := track.height_at(c.s + 45.0) - track.height_at(c.s - 45.0)
	var slope := atan2(dh * dir_sign, 90.0)
	if c.air > 0.0 and c.air_max > 0.0:
		slope = lerpf(0.2, -0.16, 1.0 - c.air / c.air_max)  # nose up off the ramp, down for the landing
	cn["slope"] = lerpf(cn["slope"], slope, minf(1.0, dt * 12.0))
	chassis.rotation = Vector3(0, 0, cn["slope"])
	# landings: the body drops onto its springs, deeper and longer the heavier it is
	var airborne: bool = c.air > 0.0
	if cn["was_air"] and not airborne:
		cn["heave_v"] -= 230.0 * sqrt(m)
		cn["pitch_v"] -= 1.4 * sqrt(m)
	cn["was_air"] = airborne
	if kick != Vector2.ZERO and not airborne:
		var ks := clampf(kick.length(), 0.0, 600.0) / kick.length() / sqrt(m)
		cn["roll_v"] -= kick.dot(side) * ks * KICK_ROLL
		cn["pitch_v"] += kick.dot(hd) * ks * KICK_PITCH
		cn["heave_v"] -= kick.length() * ks * KICK_HEAVE
	var lean := 0.75 + 0.25 * m
	var roll_t := _soft(-a_side * ROLL_PER_ACC * lean, ROLL_MAX * lean)
	var pitch_t := _soft(a_fwd * PITCH_PER_ACC * lean, PITCH_MAX * lean)
	if airborne:
		roll_t = 0.0
		pitch_t = 0.0
	var roll := clampf(_spring(cn, "roll", roll_t, dt), -0.3, 0.3)
	var pitch := clampf(_spring(cn, "pitch", pitch_t, dt), -0.2, 0.2)
	var heave := _spring(cn, "heave", 0.0, dt)
	cn["roll"] = roll
	cn["pitch"] = pitch
	body.rotation = Vector3(roll, 0, pitch)
	body.position = Vector3(0, clampf(heave, -10.0, 10.0) * U, 0)

# Rubbing the edge throws up whatever lies there (powder, leaves, grit, sand), a
# steady plume to the outside that grows with speed.
func _plough(c, cn: Dictionary, y: float, dt: float) -> void:
	var sp: float = c.vel.length()
	if c.scrape <= 0.0 or c.air > 0.0 or c.fall > 0.0 or sp < 60.0:
		cn["plough"] = 0.0
		return
	cn["plough"] = float(cn.get("plough", 0.0)) + dt * (16.0 + sp / 10.0)
	var nr := track.nearest(c.pos, c.seg)
	var nv: Vector2 = (c.pos - nr["p"]) / maxf(0.001, nr["d"])
	var fwd: Vector2 = c.vel / sp
	var cols: Array = th["spray"]
	while cn["plough"] >= 1.0:
		cn["plough"] -= 1.0
		var at: Vector2 = c.pos + nv * (TrackData.CR - 6.0) + fwd * (randf() - 0.3) * 40.0
		var v: Vector2 = nv * (60.0 + randf() * 200.0) + c.vel * (0.2 + randf() * 0.45) + fwd.orthogonal() * (randf() - 0.5) * 80.0
		var col: Color = cols[0] if randf() < 0.55 else cols[1]
		_spark(w3(at, y + ROAD_Y + 4.0 + randf() * 8.0), Vector3(v.x, 110.0 + randf() * 230.0, v.y) * U, 0.35 + randf() * 0.4, col, 2.2 + randf() * 2.0)

func handle_event(e: Dictionary) -> void:
	match e["t"]:
		"skid":
			var p: Vector2 = e["pos"]
			var h: float = e["h"]
			var y := track.height_at(e["s"]) + ROAD_Y + 0.5
			var side := Vector2(-sin(h), cos(h)) * 30.0
			for off in [side, -side]:
				var tf := Transform3D(Basis(Vector3.UP, -h), w3(p + off, y))
				skid_mm.multimesh.set_instance_transform(skid_next, tf)
				skid_mm.multimesh.set_instance_custom_data(skid_next, Color(fx_time, e["a"], 0, 0))
				skid_next = (skid_next + 1) % SKID_MAX
				skid_count = mini(SKID_MAX, skid_count + 1)
				skid_mm.multimesh.visible_instance_count = skid_count
		"wall":
			var p: Vector2 = e["pos"]
			var n: Vector2 = e["n"]
			var y := track.height_at(e["s"]) + 20.0
			for k in int(e["count"]):
				var v := Vector2(randf() - 0.5, randf() - 0.5) * 300.0 - n * 140.0
				_spark(w3(p, y), Vector3(v.x, 120 + randf() * 200, v.y) * U, 0.35 + randf() * 0.3, th["spray"][0] if k % 3 else th["spray"][1])
		"post":
			var p: Vector2 = e["pos"]
			var cv: Vector2 = e["vel"]
			for j in 22:
				var an := randf() * TAU
				var sp := 80.0 + randf() * 260.0
				var v := Vector2(cos(an), sin(an)) * sp + cv * 0.5
				_spark(w3(p + Vector2(cos(an), sin(an)) * 16.0, 30.0), Vector3(v.x, 150 + randf() * 250, v.y) * U, 0.4 + randf() * 0.4, _post_bits(j))
		"shake":
			shake = minf(10.0, maxf(shake, e["v"]))
		"boost":
			# a puff of the strip's glow kicked up behind the car
			var p: Vector2 = e["pos"]
			var cv: Vector2 = e["car"].vel
			var y := track.height_at(e["s"]) + ROAD_Y + 8.0
			for j in 10:
				var v := -cv * (0.15 + randf() * 0.2) + Vector2(randf() - 0.5, randf() - 0.5) * 160.0
				_spark(w3(p, y), Vector3(v.x, 60 + randf() * 120, v.y) * U, 0.3 + randf() * 0.25, th["lip"] if j % 2 else COL_CHALK)

func _post_bits(j: int) -> Color:
	var bits: Array = th.get("post_bits", [COL_KERB, COL_CHALK])
	return bits[j % 2]

func _spark(p: Vector3, v: Vector3, life: float, col: Color, sz := 1.0) -> void:
	if parts.size() >= SPARK_MAX:
		parts.pop_front()
	parts.append({ "p": p, "v": v, "life": life, "col": col, "sz": sz })

func _update_fx(dt: float) -> void:
	if skid_mat:
		skid_mat.set_shader_parameter("now", fx_time)
	if spark_pool.is_empty():
		return
	var alive: Array = []
	for p in parts:
		p["life"] -= dt
		if p["life"] <= 0.0:
			continue
		p["v"].y -= 9.0 * dt
		p["p"] += p["v"] * dt
		if p["p"].y < 0.01:
			p["p"].y = 0.01
			p["v"] *= 0.5
		alive.append(p)
	parts = alive
	for k in SPARK_MAX:
		var mi: MeshInstance3D = spark_pool[k]
		if k >= parts.size():
			mi.visible = false
			continue
		var p: Dictionary = parts[k]
		var col: Color = p["col"]
		if not spark_mats.has(col):
			spark_mats[col] = mat(col, true)
		mi.material_override = spark_mats[col]
		mi.position = p["p"]
		mi.scale = Vector3.ONE * maxf(0.05, minf(1.0, p["life"] * 2.5)) * float(p["sz"])
		mi.visible = true
	shake *= pow(0.02, dt)

# ---------------------------------------------------------------- camera
static var _shot_zoom := float(OS.get_environment("SHOT_ZOOM")) if OS.get_environment("SHOT_ZOOM") != "" else 1.0
const FRAME_EDGE := 120.0   # land shown past the circuit's bounds when the view is held on it
const FRAME_SAFE := 0.5     # the cars stay within this share of the half screen from its centre
const FRAME_KNEE := 260.0   # the view eases into its stops over this many units

# Where the gameplay view looks, for cars spanning mn..mx: centred on them in the middle of the
# circuit, but held inside the circuit's bounds `b` near its edges (Guillaume, 2026-12-03: "no need
# to show that much of the landscape outside of the circuit"). `half` is half the ground the screen
# shows. The cars never get closer to a screen edge than FRAME_SAFE allows.
static func frame_on_circuit(mn: Vector2, mx: Vector2, b: Rect2, half: Vector2) -> Vector2:
	var out := (mn + mx) * 0.5
	var g := b.grow(FRAME_EDGE)
	for ax in 2:
		var lo := g.position[ax] + half[ax]
		var hi := g.end[ax] - half[ax]
		var v: float = (lo + hi) * 0.5 if lo > hi else _ease_clamp(out[ax], lo, hi, FRAME_KNEE)
		var s_lo := mx[ax] - half[ax] * FRAME_SAFE
		var s_hi := mn[ax] + half[ax] * FRAME_SAFE
		if s_lo <= s_hi:
			# rounded corners here too: the view starts to follow a car a little before it must
			v = _ease_max(v, s_lo, FRAME_KNEE * 0.5)
			v = -_ease_max(-v, -s_hi, FRAME_KNEE * 0.5)
			v = clampf(v, s_lo, s_hi)
		else:
			v = out[ax]
		out[ax] = v
	return out

# The view's stops are eased, not hard (Guillaume, 2026-12-04: the camera "can be too wavy"): a
# hard clamp made the view stop dead and start again each time the car came near the circuit's
# edge, a jolt on every bend of a winding track. clamp() with its two corners rounded over `knee`
# units: it slows into a stop and never passes it.
static func _ease_clamp(x: float, lo: float, hi: float, knee: float) -> float:
	var m := minf(knee, (hi - lo) * 0.5)
	if m <= 0.001:
		return clampf(x, lo, hi)
	if x > hi - m:
		return hi - m * exp(-(x - (hi - m)) / m)
	if x < lo + m:
		return lo + m * exp(-((lo + m) - x) / m)
	return x

# max() with its corner rounded: never below either value, at most knee / 2 above them
static func _ease_max(a: float, b: float, knee: float) -> float:
	return 0.5 * (a + b + sqrt((a - b) * (a - b) + knee * knee))

# One step of the view following its target. Two eased stages in a row, so the view has no
# sudden change of speed when its target does (a car leaving a bend, a stop reached): the first
# smooths where to look, the second moves the camera there.
const FOLLOW_AIM := 6.0     # 1/s
const FOLLOW_MOVE := 14.0   # 1/s
static func follow_step(aim: Vector3, cam: Vector3, target: Vector3, dt: float) -> Array:
	aim = aim.lerp(target, 1.0 - exp(-FOLLOW_AIM * dt))
	cam = cam.lerp(aim, 1.0 - exp(-FOLLOW_MOVE * dt))
	return [aim, cam]

# Same framing rule as the prototype: about 1450 world units across the short side
# of the screen, zooming out to keep two local players in view.
func update_camera(race: Race, phase: String, dt: float, snap := false) -> void:
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(1.0, vp.y)
	var target: Vector3
	var vis: float
	var b := track.bounds
	if phase == "attract" and race != null and race.cars.size() > 0:
		# menu backdrop: drift along with an AI car, a little zoomed out
		var lead = race.cars[0]   # the quickest AI, so the view rarely loses the pack
		var p: Vector2 = lead.pos + lead.vel * 0.5
		target = Vector3(p.x, track.height_at(lead.s), p.y)
		vis = 1650.0 * vp.y / minf(vp.x, vp.y)
	elif phase == "menu" or race == null:
		# frame the track in the part of the screen the menu panel leaves free
		var free_w := maxf(200.0, vp.x - menu_cover_px)
		vis = maxf(b.size.y, b.size.x / (free_w / maxf(1.0, vp.y))) * 1.02
		var upp := vis / maxf(1.0, vp.y)
		target = Vector3(b.get_center().x - menu_cover_px * 0.5 * upp, 0, b.get_center().y)
	else:
		var hs: Array = []
		for c in race.cars:
			if c.human >= 0:
				hs.append(c)
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		var hy := 0.0
		for c in hs:
			var p: Vector2 = c.pos + c.vel * 0.35
			mn = mn.min(p)
			mx = mx.max(p)
			hy += track.height_at(c.s)
		hy /= maxf(1.0, hs.size())
		var mid := (mn + mx) * 0.5
		var short := minf(vp.x, vp.y)
		# the short side shows 1450 units (1550 in portrait, where the width is all you get)
		var base := (1550.0 if vp.y > vp.x else 1450.0) * vp.y / short
		var span := mx - mn + Vector2(500, 500)
		vis = maxf(base, maxf(span.y, span.x / aspect))
		vis = minf(vis, vp.y / 0.14)
		if _shot_zoom != 1.0:
			vis *= _shot_zoom   # screenshots only (SHOT_ZOOM): a wider view, to show the scenery
		# at the circuit's edge the view slides inward: the screen goes to the road, not the land beyond
		mid = frame_on_circuit(mn, mx, b, Vector2(vis * aspect, vis / sin(PITCH)) * 0.5)
		target = Vector3(mid.x, hy, mid.y)
	if snap or phase == "menu" or race == null:
		cam_t = cam_t.lerp(target, 1.0 if snap else 1.0 - exp(-3.7 * dt))
		cam_aim = cam_t
	else:
		var st := follow_step(cam_aim, cam_t, target, dt)
		cam_aim = st[0]
		cam_t = st[1]
	cam_vis = lerpf(cam_vis, vis, 1.0 if snap else 1.0 - exp(-3.7 * dt))
	var dist := cam_vis * U * 0.5 / tan(deg_to_rad(FOV) * 0.5) * 0.92
	var focus := Vector3(cam_t.x, cam_t.y, cam_t.z) * U
	var off := Vector3(0, sin(PITCH), cos(PITCH)) * dist
	var jitter := Vector3((randf() - 0.5), 0, (randf() - 0.5)) * shake * 2.0 * U
	if snowfall:
		snowfall.emitting = phase != "menu" and effects_on and not proto_cc
		snowfall.visible = snowfall.emitting
		snowfall.position = focus + Vector3(0, 5.0 if th["weather"] in ["snow", "leaves"] else 1.2, 0)
		snowfall.emission_box_extents = Vector3(cam_vis * U * 1.1, 0.2, cam_vis * U * 0.7)
	var eye := focus + off + jitter
	var look := focus + jitter
	# a cinematic shot takes over, blended in and out of the gameplay view
	var w := _cine_step(dt, snap)
	if w > 0.0:
		var pose := _cine_pose(dt)
		eye = eye.lerp(pose[0], w)
		look = look.lerp(pose[1], w)
		dist = lerpf(dist, eye.distance_to(look), w)
	_cine_fog(w)
	# release widening, gameplay view only
	widen_t += dt
	var wide := widen_deg(widen, widen_t) * (1.0 - w) if phase in ["race", "done"] and not snap else 0.0
	if wide > 0.01:
		var fov := FOV + wide
		var pull := tan(deg_to_rad(FOV) * 0.5) / tan(deg_to_rad(fov) * 0.5)
		eye = look + (eye - look) * lerpf(1.0, pull, WIDEN_KEEP)
		camera.fov = fov
	else:
		camera.fov = FOV
		widen = 0.0 if widen_t > 3.0 else widen
	camera.position = eye
	camera.look_at(look, Vector3.UP)
	light.directional_shadow_max_distance = shadow_range(dist, w, light.directional_shadow_max_distance)

# ---------------------------------------------------------------- cinematic shots
# Low-angle camera moves for the moments nobody is steering: the countdown, the finish and
# the results backdrop, and the tutorial's cards and frozen bends. While the player races,
# the camera stays the fairly top-down gameplay view above. main.gd picks the shot each
# frame with cine(); the camera eases between the two, so a shot can start or end anytime.
#   intro   countdown: low behind the car, a slow drift, then a rise into the gameplay view
#           right on GO (timed on the 3.2 s countdown)
#   finish  low chase cam close behind the car, which drives on by itself (a finish, and the
#           results backdrop)
#   win     lower and closer (a race won, a new record, the tutorial done)
#   card    tutorial card waiting for a tap: a showroom orbit round the car
#   freeze  tutorial bend frozen for HOLD / LET GO: low over the car's shoulder at the tower
const CINE_SHOTS := {
	# pitch (deg) from..to, distance (m) from..to, yaw (deg, 0 = in front of the nose,
	# 180 = behind) at the start, yaw speed (deg/s), ease in / out (s), look height (m)
	"intro":  { "pitch": [38.0, 48.0], "dist": [11.0, 13.0], "yaw": 155.0, "spin": 5.0, "in": 0.01, "out": 0.6, "lift": 0.18 },
	"finish": { "pitch": [32.0, 32.0], "dist": [12.0, 12.0], "yaw": 180.0, "spin": 0.0, "chase": 18.0, "in": 1.0, "out": 0.6, "lift": 0.2 },
	"win":    { "pitch": [29.0, 29.0], "dist": [10.5, 10.5], "yaw": 180.0, "spin": 0.0, "chase": 24.0, "in": 0.9, "out": 0.6, "lift": 0.18 },
	"card":   { "pitch": [16.0, 16.0], "dist": [5.6, 5.6], "yaw": 50.0, "spin": 10.0, "in": 1.0, "out": 0.7, "lift": 0.18, "mist": 1.0 },
	"freeze": { "pitch": [22.0, 22.0], "dist": [6.2, 6.2], "yaw": 160.0, "spin": 0.0, "in": 0.55, "out": 0.45, "lift": 0.0, "mist": 1.0 },
}
# No shot frames a car closer than this (m, eye to look point): closer in, the low-poly
# models stop reading as toys and the facets show (Guillaume, 2026-11-16). camera_test
# checks every shot against it.
const CINE_MIN_DIST := 5.5
const INTRO_HOLD := 1.0   # s the intro stays fully low before rising
const INTRO_RISE := 1.8   # s to blend into the gameplay view (GO comes 3.0 s in)

var cine_shot := ""        # current shot ("" = gameplay)
var cine_t := 0.0          # s since the shot began (real time: runs while the tutorial is frozen)
var cine_k := 0.0          # 0 = gameplay view .. 1 = the shot (eased when used)
var cine_car = null        # the Race car the shot frames
var cine_aim = null        # freeze: the tower (prototype space) to keep in frame
var cine_side := Vector2.ZERO  # where the car sits on screen (-1..1 of the half width / height)
var _cine_last := ""       # shot being blended out
var _cine_yaw := 0.0       # world yaw the orbit started from
var _chase_h := 0.0        # chase cam: smoothed heading it trails
var _cine_lift := 0.0      # m the eye is raised to see over the land / a tower (smoothed)

# Picks the shot; call every frame. car = the Race car to frame, aim = a point to look past.
func cine(shot: String, car = null, aim = null) -> void:
	if shot != "":
		cine_car = car
		cine_aim = aim
	if shot == cine_shot:
		return
	if shot != "":
		_cine_last = shot
		cine_t = 0.0
		_cine_yaw = car.h if car else 0.0
		_chase_h = car.vel.angle() if car and car.vel.length() > 50.0 else _cine_yaw
		# a shot that follows another one picks up from where the camera already is
		if cine_shot != "" and car and shot != "intro":
			_cine_yaw = _cine_cur_yaw() - deg_to_rad(CINE_SHOTS[shot]["yaw"])
	cine_shot = shot

# straight back to the gameplay view (menus, a new track)
func cine_reset() -> void:
	cine_shot = ""
	_cine_last = ""
	cine_car = null
	cine_k = 0.0
	_cine_lift = 0.0
	cine_side = Vector2.ZERO
	if env:
		env.fog_density = 0.0

func cine_active() -> bool:
	return cine_k > 0.001

func _cine_cur_yaw() -> float:
	var flat := Vector2(camera.position.x, camera.position.z) - Vector2(cine_car.pos.x, cine_car.pos.y) * U
	return flat.angle()

func _cine_step(dt: float, snap: bool) -> float:
	if cine_car == null or not is_instance_valid(camera):
		cine_k = 0.0
		return 0.0
	cine_t += dt
	var key := cine_shot if cine_shot != "" else _cine_last
	if key == "":
		cine_k = 0.0
		return 0.0
	var sh: Dictionary = CINE_SHOTS[key]
	if cine_shot == "intro":
		# scripted on the countdown clock rather than eased
		cine_k = 1.0 - clampf((cine_t - INTRO_HOLD) / INTRO_RISE, 0.0, 1.0)
	elif cine_shot != "":
		cine_k = 1.0 if snap else minf(1.0, cine_k + dt / float(sh["in"]))
	else:
		cine_k = 0.0 if snap else maxf(0.0, cine_k - dt / float(sh["out"]))
	return smoothstep(0.0, 1.0, cine_k)

# dt >= 0: a frame on screen (the lift over obstacles is smoothed); < 0: the raw pose (tests)
func _cine_pose(dt := -1.0) -> Array:
	var key := cine_shot if cine_shot != "" else _cine_last
	var sh: Dictionary = CINE_SHOTS[key]
	var c = cine_car
	var u := clampf(cine_t / (INTRO_HOLD + INTRO_RISE), 0.0, 1.0) if key == "intro" else 0.0
	u = smoothstep(0.0, 1.0, u)
	var pitch := deg_to_rad(lerpf(sh["pitch"][0], sh["pitch"][1], u))
	var d: float = lerpf(sh["dist"][0], sh["dist"][1], u)
	# portrait: the width is all you get, so step back to keep the car whole
	var vps := get_viewport().get_visible_rect().size
	d *= pow(maxf(1.0, vps.y / maxf(1.0, vps.x)), 0.75)
	d *= 1.0 + cine_side.length() * 0.7   # beside the results panel: a wider shot
	var turn := float(sh["spin"]) * cine_t
	if sh.has("chase"):
		# follow the car: behind it along where it is heading (smoothed on screen), a little
		# off to one side for a three-quarter view
		var head: float = c.vel.angle() if c.vel.length() > 50.0 else c.h
		if dt >= 0.0:
			_chase_h = lerp_angle(_chase_h, head, 1.0 - exp(-2.5 * dt))
			head = _chase_h
		_cine_yaw = head
		turn = float(sh["chase"])
	if sh.has("sweep"):
		# swing to and fro in front of the car instead of circling it: the hero side, and
		# the start gantry the car just passed stays behind it
		var amp: float = sh["sweep"]
		turn = amp * sin(turn / amp)
	var yaw := _cine_yaw + deg_to_rad(float(sh["yaw"]) + turn)
	var y: float = (track.height_at(c.last_s) + ROAD_Y + c.air) * U
	var car3 := Vector3(c.pos.x * U, y, c.pos.y * U)
	var look := car3 + Vector3(0, float(sh["lift"]), 0)
	if sh.has("chase"):
		look += Vector3(cos(_cine_yaw), 0, sin(_cine_yaw)) * 0.5   # a little room ahead of the car
	if key == "freeze" and cine_aim != null:
		# over the car's outside shoulder, the tower beyond it: look between the two
		var a: Vector2 = cine_aim
		var to_a: Vector2 = a - c.pos
		look = car3.lerp(Vector3(a.x * U, y, a.y * U), 0.35)
		yaw = to_a.angle() + PI + deg_to_rad(28.0) * (1.0 if to_a.cross(Vector2.from_angle(c.h)) > 0.0 else -1.0)
		d = maxf(d, to_a.length() * U * 1.3)
	var eye := look + Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * d
	# keep the land (hills, road banks, bridges) out of the lens: lift the eye until the
	# sight line clears it
	var lift := 0.0
	for f in [1.0, 0.8, 0.6, 0.45, 0.3]:
		var q := car3.lerp(eye, f)
		var need := _cine_floor(Vector2(q.x, q.z) / U) + 0.3 - q.y
		lift = maxf(lift, need / f)
	if dt >= 0.0:
		# on screen: rise quickly, settle back slowly, so passing a tower is a crane move, not a cut
		_cine_lift = lerpf(_cine_lift, lift, 1.0 - exp(-(7.0 if lift > _cine_lift else 1.2) * dt))
		lift = _cine_lift
	eye.y += lift
	# results backdrop: slide the car out from behind the panel (left in landscape, up in portrait)
	if cine_side != Vector2.ZERO:
		var fwd := (look - eye).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd)
		var half := tan(deg_to_rad(camera.fov) * 0.5) * eye.distance_to(look)
		var vp := get_viewport().get_visible_rect().size
		var asp := vp.x / maxf(1.0, vp.y)
		var shift := -right * cine_side.x * half * asp - up * cine_side.y * half
		eye += shift
		look += shift
	return [eye, look]

# Highest solid thing under a point (prototype space -> world metres): ground or road + rails.
func _cine_floor(p: Vector2) -> float:
	var h := ground_h(p)
	# every road nearby, not just the nearest: a bridge deck above the car's road counts too
	var cx := floori(p.x / TrackData.CELL)
	var cy := floori(p.y / TrackData.CELL)
	for gx in range(cx - 1, cx + 2):
		for gy in range(cy - 1, cy + 2):
			var key := Vector2i(gx, gy)
			if not track._grid.has(key):
				continue
			for i in track._grid[key]:
				var nr: Dictionary = track.seg_near(i, p, {})
				if nr["d"] < TrackData.HW + BANK_OUT:
					var sv: float = track.seg_s0[i] + nr["t"] * track.seg_len[i]
					h = maxf(h, track.height_at(sv) + ROAD_Y + (RAIL_H if nr["d"] > TrackData.HW - 10.0 else 0.0))
	# start gantry posts (the car often stops just past the line)
	var sq := track.point_at(track.start_s)
	var sd: Vector2 = sq["dir"]
	var span := HW + KERB_W + RAIL_W + 14.0
	for side in [1.0, -1.0]:
		if p.distance_squared_to(sq["pos"] + Vector2(-sd.y, sd.x) * span * side) < 45.0 * 45.0:
			h = maxf(h, track.height_at(track.start_s) + 230.0)
	# towers: see over the top rather than film the column
	for k in track.anchors.size():
		var a: TrackData.Anchor = track.anchors[k]
		if p.distance_squared_to(a.pos) < 80.0 * 80.0:
			var top: float = rotor_h[k] if rotor_h.size() == track.anchors.size() and rotor_h[k] > 0.0 \
				else track.arc_level[k] * TrackData.LEVEL_H + TOWER_H
			h = maxf(h, top + 30.0)
	return h * U

# Low shots see the edge of the world: fade the distance into the sky colour.
# Fog is never switched off, only thinned to nothing (see _ready): switching it would swap
# every material's shader version and stall a frame while they compile.
func _cine_fog(w: float) -> void:
	env.fog_light_color = env.background_color
	# only the low tutorial shots still need it: the start and finish cameras sit high enough
	# to keep the world's edge out of frame (Guillaume, 2026-12-04, asked what the mist was for)
	var key := cine_shot if cine_shot != "" else _cine_last
	var k: float = CINE_SHOTS[key].get("mist", 0.0) if CINE_SHOTS.has(key) else 0.0
	env.fog_density = 0.03 * w * k if w > 0.01 else 0.0


# ---------------------------------------------------------------- reshaped vehicles (prototype)
# Bodies drawn as side profiles with the wheel arches cut in, a hood line, raked glass, a
# narrower cab (tumblehome) and a nose that narrows in plan.

static func _arcp(cx: float, cy: float, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		out.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return out

static func _sp(prof: PackedVector2Array, depth: float, r: float, m: Material, z := 0.0) -> MeshInstance3D:
	var mi := soft_prism(prof, depth, r, m, 2, false)
	mi.position.z = z * U
	return mi

# reshape a part's vertices (in car units) and re-light it flat
static func _deform(mi: MeshInstance3D, f: Callable) -> MeshInstance3D:
	var src := mi.mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var a := src.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix = a[Mesh.ARRAY_INDEX]
	var order: Array = []
	if ix == null or (ix as PackedInt32Array).is_empty():
		order = range(vs.size())
	else:
		order = Array(ix)
	var ns = a[Mesh.ARRAY_NORMAL]
	var keep: bool = ns != null and (ns as PackedVector3Array).size() == vs.size()
	for i in order:
		if keep:
			st.set_normal(ns[i])
		st.add_vertex(f.call(vs[i] / U + mi.position / U) * U - mi.position)
	if not keep:
		st.generate_normals()
	st.set_material(src.surface_get_material(0))
	mi.mesh = st.commit()
	return mi

# narrow z towards the nose (from x0 to x1, down to k) and towards the top (y0..y1, to ky)
static func _taper(mi: MeshInstance3D, x0: float, x1: float, k: float, y0 := 0.0, y1 := 0.0, ky := 1.0) -> MeshInstance3D:
	return _deform(mi, func(v: Vector3) -> Vector3:
		var s := lerpf(1.0, k, smoothstep(x0, x1, v.x))
		if y1 > y0:
			s *= lerpf(1.0, ky, clampf((v.y - y0) / (y1 - y0), 0.0, 1.0))
		return Vector3(v.x, v.y, v.z * s))

# a fender flare: a ring segment over a wheel
func _flare(P: Array, x: float, cy: float, r: float, z: float, depth: float, m: Material, t := 4.0, a0 := 180.0, a1 := 0.0) -> void:
	var prof := _arcp(x, cy, r, a0, a1, 8)
	prof.append_array(_arcp(x, cy, r + t, a1, a0, 8))
	P.append(_sp(prof, depth, 1.5, m, z))

func _lamp_set(P: Array, k: Dictionary, x: float, y: float, z: float, w: float, h: float, rear := false) -> void:
	var d := -1.0 if rear else 1.0
	P.append(pbox(Vector3(2.0, h + 3.0, w + 3.0), k["dark"], Vector3(x - d * 0.6, y, z)))
	P.append(pbox(Vector3(2.0, h, w), k["tail"] if rear else k["lamp"], Vector3(x, y, z)))
	if not rear:
		P.append(pbox(Vector3(0.6, h * 0.4, w * 0.4), mat(Color("#ffffff"), true), Vector3(x + 1.1, y + h * 0.15, z - w * 0.15)))

# --- pickup: long hood, raked screen, cab narrower than the body, open bed, flared arches
func _v2_pickup(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-38.0, 40.0], 36.0, 18.0, 16.0, paint(Color("#1b1d1a"), 0.85), k["top"])
	var body := PackedVector2Array([Vector2(66, 13), Vector2(70, 18), Vector2(70.5, 27), Vector2(67, 32.5),
		Vector2(30, 36.5), Vector2(-13, 37.5), Vector2(-13, 27), Vector2(-61, 27), Vector2(-64, 30),
		Vector2(-64.5, 15), Vector2(-60, 13)])
	P.append(_taper(_sp(body, 58.0, 4.0, k["top"]), 30.0, 71.0, 0.86))
	P.append(pbox(Vector3(118, 3, 50), k["low"], Vector3(2, 12, 0)))   # sill under it
	# cab: windscreen base well back on the hood, a short flat roof, upright back
	var cab := _sp(rounded(PackedVector2Array([Vector2(30, 36), Vector2(8, 57), Vector2(-10, 57.5),
		Vector2(-13.5, 36)]), 3.0, 3, PackedFloat32Array([1.0, 5.0, 4.0, 1.0])), 54.0, 3.0, k["top"])
	P.append(_taper(cab, 0, 0, 1.0, 36.0, 58.0, 0.9))
	var ws := pbox(Vector3(30, 0.8, 46), k["glass"], Vector3(19, 46.5, 0) + Vector3(21, 22, 0).normalized() * 0.5)
	ws.rotation.z = atan2(21.0, -22.0)
	P.append(ws)
	for s: float in [-1.0, 1.0]:   # side windows split by the door pillar
		P.append(_sp(PackedVector2Array([Vector2(24, 39.5), Vector2(8.5, 54.5), Vector2(1, 54.5), Vector2(1, 39.5)]), 0.8, 0.2, k["glass"], s * 25.4))
		P.append(_sp(PackedVector2Array([Vector2(-2, 39.5), Vector2(-2, 54.5), Vector2(-9, 54.5), Vector2(-11, 39.5)]), 0.8, 0.2, k["glass"], s * 25.4))
		P.append(pbox(Vector3(0.6, 11, 0.5), k["dark"], Vector3(27, 30.5, s * 29.4)))   # door shut lines
		P.append(pbox(Vector3(0.6, 11, 0.5), k["dark"], Vector3(-12, 30.5, s * 29.4)))
		P.append(pbox(Vector3(4, 1, 0.5), k["dark"], Vector3(-4, 34, s * 29.6)))   # handle
		P.append(pbox(Vector3(2, 4, 6), k["top"], Vector3(27, 41, s * 29.5)))   # mirror
		_flare(P, -38, 18, 20, s * 36.0, 15.0, k["top"], 3.5)
		_flare(P, 40, 18, 20, s * 36.0, 15.0, k["top"], 3.5)
		P.append(pbox(Vector3(36, 2.5, 8), k["low"], Vector3(1, 17, s * 32.0)))   # step between the fenders
		# bed walls and tailgate
		P.append(pbox(Vector3(49, 12, 3), k["top"], Vector3(-38.5, 33, s * 27.5)))
	P.append(pbox(Vector3(46, 2, 54), k["low"], Vector3(-38, 28, 0)))   # bed floor
	P.append(pbox(Vector3(3, 12, 57), k["top"], Vector3(-62.5, 33, 0)))   # tailgate
	P.append(pbox(Vector3(0.6, 2, 50), k["dark"], Vector3(-64.2, 37, 0)))
	P.append(pbox(Vector3(2, 10, 54), k["top"], Vector3(-14.5, 32, 0)))   # cab back wall
	P.append(pbox(Vector3(0.8, 9, 34), k["glass"], Vector3(-14, 47, 0)))   # rear window
	for lz: float in [-14.0, 0.0, 14.0]:
		_log(P, 50.0, 7.0, Vector3(-36, 36, lz))
	_log(P, 46.0, 6.0, Vector3(-36, 47, -7.0))
	_log(P, 46.0, 6.0, Vector3(-36, 47, 7.0))
	# hood: a raised power bulge and a shut line
	P.append(_taper(_sp(PackedVector2Array([Vector2(64, 32.4), Vector2(34, 35.8), Vector2(34, 37.3), Vector2(60, 34.2)]), 20.0, 1.0, k["top"]), 0, 0, 1.0))
	# nose: grille between the lamps, bumpers
	P.append(pbox(Vector3(1.2, 7, 22), k["dark"], Vector3(70.3, 24, 0)))
	for gy: float in [21.5, 24.0, 26.5]:
		P.append(pbox(Vector3(1.4, 0.9, 20), k["steel"], Vector3(70.6, gy, 0)))
	_lamp_set(P, k, 70.4, 25, -19.0, 8.0, 5.0)
	_lamp_set(P, k, 70.4, 25, 19.0, 8.0, 5.0)
	P.append(_sp(rounded(PackedVector2Array([Vector2(66, 12), Vector2(74, 13), Vector2(74, 20), Vector2(68, 20.5)]), 1.5, 2), 58.0, 2.0, k["steel"]))
	P.append(_sp(rounded(PackedVector2Array([Vector2(-61, 12), Vector2(-68, 13), Vector2(-68, 19), Vector2(-62, 19.5)]), 1.5, 2), 58.0, 2.0, k["steel"]))
	_lamp_set(P, k, -64.8, 33, -24.0, 6.0, 8.0, true)
	_lamp_set(P, k, -64.8, 33, 24.0, 6.0, 8.0, true)
	return { "side": [-60, 66, 28, 35, 30.2], "tops": [[34, 64, 36.5, 33.4, 34], [-10, 8, 58.4, 58.4, 46]],
		"main": 0, "front": 0 }

# --- snowmobile: a pointed cowl over the skis, short smoked screen, long seat over the track
func _v2_sled(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var ski := paint(Color("#e9eef2"), 0.4)
	for s: float in [1.0, -1.0]:
		_ski(ch, 46, 30.0 * s, 40, ski)
		_bar(P, Vector3(46, 3, 30.0 * s), Vector3(38, 20, 14.0 * s), 3.0, k["steel"])
		_bar(P, Vector3(46, 3, 30.0 * s), Vector3(50, 20, 12.0 * s), 2.0, k["dark"])
	var prof := rounded(PackedVector2Array([Vector2(-60, 0), Vector2(-4, 0), Vector2(4, 14),
			Vector2(-64, 14)]), 4.0, 8)
	ch.add_child(pprism(prof, 40.0, paint(Color("#22262c"), 0.85)))
	_pod_lugs(ch, prof, -30.0, paint(Color("#59636e"), 0.7), 0.0, 40.0, 8)
	# lower hull: belly pan sweeping up into the nose, tunnel walls over the track
	var hull := rounded(PackedVector2Array([Vector2(-64, 15), Vector2(10, 15), Vector2(50, 18), Vector2(70, 24),
		Vector2(66, 28), Vector2(28, 30), Vector2(-64, 30)]), 3.0, 3, PackedFloat32Array([2, 6, 8, 3, 3, 4, 2]))
	P.append(_taper(_sp(hull, 46.0, 3.0, k["low"]), 0.0, 70.0, 0.45))
	# cowl: the painted upper body, rising from the nose to the screen
	var cowl := rounded(PackedVector2Array([Vector2(68, 26), Vector2(40, 38), Vector2(18, 40), Vector2(8, 30),
		Vector2(26, 28)]), 3.0, 3, PackedFloat32Array([3, 8, 4, 2, 2]))
	P.append(_taper(_sp(cowl, 44.0, 5.0, k["top"]), 0.0, 68.0, 0.4, 28.0, 40.0, 0.8))
	# side panels down the tunnel with a kick at the tail
	for s: float in [1.0, -1.0]:
		P.append(_sp(rounded(PackedVector2Array([Vector2(-62, 22), Vector2(14, 22), Vector2(10, 31), Vector2(-60, 31)]), 2.0, 2), 2.0, 0.5, k["top"], s * 23.2))
		P.append(pbox(Vector3(70, 1.5, 9), k["dark"], Vector3(-22, 20.5, s * 26.5)))   # running boards
		P.append(pbox(Vector3(4, 4, 4), k["dark"], Vector3(8, 47, s * 15.0)))   # grips
	# windscreen, smoked, raked back over the bars
	var ws := _sp(rounded(PackedVector2Array([Vector2(20, 39), Vector2(6, 54), Vector2(2, 54), Vector2(14, 39)]), 1.5, 2), 30.0, 0.4, k["glass"])
	P.append(_taper(ws, 0, 0, 1.0, 39.0, 54.0, 0.75))
	_bar(P, Vector3(10, 46, -16), Vector3(10, 46, 16), 2.0, k["steel"])   # handlebar
	_bar(P, Vector3(14, 38, 0), Vector3(10, 46, 0), 3.0, k["dark"])
	# seat: long and padded, a step up at the passenger end
	var seat := paint(Color("#2b3038"), 0.8)
	P.append(_sp(rounded(PackedVector2Array([Vector2(4, 30), Vector2(-52, 30), Vector2(-54, 40),
		Vector2(-36, 40), Vector2(-30, 37), Vector2(2, 37)]), 2.5, 3), 26.0, 4.0, seat))
	P.append(_sp(rounded(PackedVector2Array([Vector2(-56, 30), Vector2(-66, 30), Vector2(-66, 42), Vector2(-56, 42)]), 2.0, 2), 30.0, 1.0, k["steel"]))   # grab rail
	P.append(pbox(Vector3(6, 6, 22), k["dark"], Vector3(-61, 36, 0)))
	_lamp_set(P, k, -66.5, 25, 0.0, 16.0, 4.0, true)
	# headlight: one wide lamp in the nose, a slim pod each side
	var lamp := _sp(rounded(PackedVector2Array([Vector2(62, 27.5), Vector2(66, 25.8), Vector2(64, 28.8), Vector2(55, 31.5)]), 1.0, 2), 14.0, 1.0, k["lamp"])
	P.append(lamp)
	P.append(_sp(rounded(PackedVector2Array([Vector2(62, 26.5), Vector2(67, 24.4), Vector2(65, 29.8), Vector2(54, 32.5)]), 1.0, 2), 18.0, 1.0, k["dark"]))
	P.append(pbox(Vector3(30, 1, 2), k["dark"], Vector3(36, 34.5, 0)))   # cowl spine
	return { "side": [-58, 8, 23, 30, 24.3], "tops": [[-62, -54, 30, 30, 40], [40, 64, 37.5, 28.5, 24]],
		"main": 1, "front": 1 }

# --- buggy: a wedge nose that narrows to a point, a low tub, nerf bars, a tall cage
func _v2_buggy(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-40.0, 42.0], 38.0, 18.0, 24.0, paint(Color("#2a2622"), 0.9), paint(Color("#e9e2d4"), 0.4))
	var tub := rounded(PackedVector2Array([Vector2(-50, 16), Vector2(52, 16), Vector2(70, 22), Vector2(68, 25),
		Vector2(22, 34), Vector2(12, 34), Vector2(6, 30), Vector2(-24, 30), Vector2(-30, 36), Vector2(-52, 32)]),
		3.0, 3, PackedFloat32Array([3, 6, 3, 2, 4, 2, 3, 3, 4, 3]))
	P.append(_taper(_sp(tub, 42.0, 4.0, k["top"]), 10.0, 70.0, 0.55))
	P.append(_taper(_sp(rounded(PackedVector2Array([Vector2(-48, 14), Vector2(56, 14), Vector2(60, 18), Vector2(-50, 19)]), 1.5, 2), 46.0, 2.0, k["low"]), 10.0, 60.0, 0.6))
	var seat := paint(Color("#2b3038"), 0.8)
	for sz: float in [-10.0, 10.0]:   # bucket seats
		P.append(_sp(rounded(PackedVector2Array([Vector2(-4, 30), Vector2(-20, 30), Vector2(-24, 48), Vector2(-18, 48), Vector2(-14, 34), Vector2(-4, 34)]), 2.0, 2), 14.0, 3.0, seat, sz))
	for cz: float in [-19.0, 19.0]:   # roll cage, leaning in at the top
		var t := 16.0 * signf(cz)
		_bar(P, Vector3(-26, 34, cz), Vector3(-24, 62, t), 3.0, k["dark"])
		_bar(P, Vector3(-24, 62, t), Vector3(10, 58, t), 3.0, k["dark"])
		_bar(P, Vector3(10, 58, t), Vector3(20, 34, cz), 3.0, k["dark"])
		_bar(P, Vector3(-26, 34, cz), Vector3(-46, 33, cz * 0.8), 3.0, k["dark"])
		_bar(P, Vector3(-24, 62, t), Vector3(-46, 33, cz * 0.8), 3.0, k["dark"])
		# nerf bar along the side between the wheels
		_bar(P, Vector3(-20, 22, cz * 1.25), Vector3(22, 22, cz * 1.25), 2.5, k["steel"])
		_bar(P, Vector3(-20, 22, cz * 1.25), Vector3(-24, 20, cz * 0.95), 2.5, k["steel"])
		_bar(P, Vector3(22, 22, cz * 1.25), Vector3(26, 20, cz * 0.95), 2.5, k["steel"])
	_bar(P, Vector3(-24, 62, -16), Vector3(-24, 62, 16), 3.0, k["dark"])
	_bar(P, Vector3(10, 58, -16), Vector3(10, 58, 16), 3.0, k["dark"])
	_bar(P, Vector3(-24, 62, -16), Vector3(10, 58, 16), 2.5, k["dark"])
	for lz: float in [-8.0, 8.0]:   # spot lamps on the cage
		P.append(pcyl(3.5, 3.0, k["dark"], Vector3(11, 61, lz), "x", 10))
		P.append(pcyl(2.6, 3.4, k["lamp"], Vector3(11.4, 61, lz), "x", 10))
	P.append(pbox(Vector3(20, 12, 28), k["dark"], Vector3(-40, 40, 0)))   # engine
	P.append(pbox(Vector3(14, 3, 24), k["steel"], Vector3(-40, 47.5, 0)))
	for ez: float in [-8.0, 8.0]:
		_bar(P, Vector3(-48, 42, ez), Vector3(-58, 52, ez), 3.0, k["steel"])
	P.append(pbox(Vector3(2, 70, 2), k["dark"], Vector3(-48, 72, 16)))   # whip flag
	P.append(pbox(Vector3(18, 12, 1.5), k["top"], Vector3(-57, 100, 16)))
	_bar(P, Vector3(72, 18, -14), Vector3(72, 18, 14), 3.0, k["steel"])   # front tube bumper
	for bz: float in [-14.0, 14.0]:
		_bar(P, Vector3(72, 18, bz), Vector3(62, 22, bz * 0.7), 2.5, k["steel"])
	_lamp_set(P, k, 68.6, 23.6, -9.0, 6.0, 3.0)
	_lamp_set(P, k, 68.6, 23.6, 9.0, 6.0, 3.0)
	_lamp_set(P, k, -52.5, 26, -16.0, 6.0, 4.0, true)
	_lamp_set(P, k, -52.5, 26, 16.0, 6.0, 4.0, true)
	return { "side": [-46, 4, 20, 29, 21], "tops": [[-6, 23, 34, 34, 40], [24, 64, 33.6, 24.4, 30]],
		"main": 1, "front": 1 }

# --- monster truck: a short-bed pickup body lifted high over the tyres on a tube frame
func _v2_monster(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	_four(ch, [-42.0, 46.0], 40.0, 26.0, 22.0, paint(Color("#1b1b1d"), 0.9), k["dark"])
	for wx: float in [-42.0, 46.0]:   # suspension struts with springs
		for wz: float in [-24.0, 24.0]:
			_bar(P, Vector3(wx, 26, wz * 1.3), Vector3(wx + 6, 46, wz), 4.0, k["steel"])
			P.append(pcyl(3.6, 9.0, mat(Color("#ff9a2a")), Vector3(wx + 3, 36, wz * 1.15), "y", 8))
	P.append(pbox(Vector3(96, 5, 36), k["dark"], Vector3(2, 34, 0)))   # frame
	var y0 := 44.0
	var body := PackedVector2Array([Vector2(64, y0), Vector2(68, y0 + 4), Vector2(68.5, y0 + 12), Vector2(65, y0 + 16),
		Vector2(28, y0 + 19), Vector2(-14, y0 + 20), Vector2(-14, y0 + 12), Vector2(-56, y0 + 12), Vector2(-59, y0 + 15),
		Vector2(-59.5, y0 + 2), Vector2(-56, y0)])
	P.append(_taper(_sp(body, 60.0, 4.0, k["top"]), 30.0, 69.0, 0.86))
	var cab := _sp(rounded(PackedVector2Array([Vector2(28, y0 + 18.5), Vector2(8, y0 + 38), Vector2(-11, y0 + 38.5),
		Vector2(-14.5, y0 + 18.5)]), 3.0, 3, PackedFloat32Array([1.0, 5.0, 4.0, 1.0])), 54.0, 3.0, k["top"])
	P.append(_taper(cab, 0, 0, 1.0, y0 + 18.0, y0 + 39.0, 0.9))
	var ws := pbox(Vector3(27.5, 0.8, 46), k["glass"], Vector3(18, y0 + 28.2, 0) + Vector3(19.5, 20, 0).normalized() * 0.5)
	ws.rotation.z = atan2(19.5, -20.0)
	P.append(ws)
	for s: float in [-1.0, 1.0]:
		P.append(_sp(PackedVector2Array([Vector2(22.5, y0 + 21.5), Vector2(8.5, y0 + 35.5), Vector2(0, y0 + 35.5), Vector2(0, y0 + 21.5)]), 0.8, 0.2, k["glass"], s * 25.4))
		P.append(_sp(PackedVector2Array([Vector2(-3, y0 + 21.5), Vector2(-3, y0 + 35.5), Vector2(-10, y0 + 35.5), Vector2(-12, y0 + 21.5)]), 0.8, 0.2, k["glass"], s * 25.4))
		P.append(pbox(Vector3(0.6, 12, 0.5), k["dark"], Vector3(26, y0 + 10, s * 30.3)))
		P.append(pbox(Vector3(0.6, 12, 0.5), k["dark"], Vector3(-13, y0 + 10, s * 30.3)))
		P.append(pbox(Vector3(2, 4, 6), k["top"], Vector3(26, y0 + 23, s * 29.5)))
		_flare(P, -42, 26, 28, s * 36.0, 12.0, k["top"], 3.5, 150.0, 30.0)
		_flare(P, 46, 26, 28, s * 36.0, 12.0, k["top"], 3.5, 150.0, 30.0)
		P.append(pbox(Vector3(42, 12, 3), k["top"], Vector3(-35, y0 + 18, s * 28.5)))   # bed walls
	P.append(pbox(Vector3(2, 12, 57), k["top"], Vector3(-58, y0 + 18, 0)))
	P.append(pbox(Vector3(2, 10, 54), k["top"], Vector3(-15, y0 + 17, 0)))
	P.append(pbox(Vector3(0.8, 9, 34), k["glass"], Vector3(-15, y0 + 29, 0)))
	var spare := Node3D.new()   # spare tyre lying in the bed
	_wheel(spare, 0, 0, 14.0, 10.0, paint(Color("#1b1b1d"), 0.9), k["steel"])
	spare.rotation.x = PI / 2
	spare.position = Vector3(-36, y0 + 18, 0) * U
	P.append(spare)
	P.append(_taper(_sp(PackedVector2Array([Vector2(62, y0 + 16), Vector2(34, y0 + 18.6), Vector2(34, y0 + 22), Vector2(54, y0 + 19.5)]), 22.0, 1.0, k["dark"]), 0, 0, 1.0))   # hood scoop
	P.append(pbox(Vector3(5, 4, 50), k["dark"], Vector3(-4, y0 + 40.5, 0)))   # light bar
	for lz: float in [-18.0, -6.0, 6.0, 18.0]:
		_lamp_set(P, k, -1.0, y0 + 41, lz, 7.0, 4.0)
	P.append(pbox(Vector3(1.2, 8, 22), k["dark"], Vector3(68.6, y0 + 8, 0)))
	for gy: float in [-2.5, 0.0, 2.5]:
		P.append(pbox(Vector3(1.4, 1, 20), k["steel"], Vector3(68.9, y0 + 8 + gy, 0)))
	_lamp_set(P, k, 68.6, y0 + 9, -19.0, 8.0, 5.0)
	_lamp_set(P, k, 68.6, y0 + 9, 19.0, 8.0, 5.0)
	for by: float in [y0 - 2.0, y0 + 8.0]:   # bull bar
		_bar(P, Vector3(74, by, -26), Vector3(74, by, 26), 3.0, k["steel"])
	for bz: float in [-24.0, 24.0]:
		_bar(P, Vector3(74, y0 - 4, bz), Vector3(74, y0 + 10, bz), 3.0, k["steel"])
		_bar(P, Vector3(74, y0 - 2, bz), Vector3(64, y0 - 2, bz), 3.0, k["steel"])
	_lamp_set(P, k, -60, y0 + 12, -24.0, 6.0, 8.0, true)
	_lamp_set(P, k, -60, y0 + 12, 24.0, 6.0, 8.0, true)
	return { "side": [-55, 64, y0 + 4, y0 + 16, 30.2], "tops": [[34, 64, y0 + 18.5, y0 + 16.4, 34], [-10, 8, y0 + 39.4, y0 + 39.4, 46]],
		"main": 0, "front": 0 }


# ---------------------------------------------------------------- sculpted vehicles (prototype)
# Shapes drawn from above: a plan outline (x along the car, z across) lifted into a smooth
# slab with soft top and bottom edges, narrowing towards its top. Fenders swell over the
# wheels and the waist pinches between them, so the car reads from the race camera.

static func _mirror_half(half: PackedVector2Array) -> PackedVector2Array:
	var out := half.duplicate()
	for i in range(half.size() - 1, -1, -1):
		if absf(half[i].y) > 0.01:
			out.append(Vector2(half[i].x, -half[i].y))
	return out

static func _slab(plan: PackedVector2Array, y0: float, h: float, r: float, m: Material, top := 1.0) -> MeshInstance3D:
	var prof := PackedVector2Array()
	for v in plan:
		prof.append(Vector2(v.x, -v.y))
	var mi := soft_prism(prof, h, r, m, 3, true)
	if top != 1.0:   # narrow towards the top: local z is height here
		var cx := 0.0
		for v in plan:
			cx += v.x / plan.size()
		var src := mi.mesh
		var a := src.surface_get_arrays(0)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			var v: Vector3 = vs[i] / U
			var t := clampf((v.z + h * 0.5) / h, 0.0, 1.0)
			var k := lerpf(1.0, top, t * t)
			vs[i] = Vector3(cx + (v.x - cx) * k, v.y * k, v.z) * U
		a[Mesh.ARRAY_VERTEX] = vs
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.generate_normals()
		var am := st.commit()
		mi.mesh = am
	mi.rotation.x = -PI / 2
	mi.position.y = (y0 + h * 0.5) * U
	return mi

static func _rrect(x0: float, x1: float, hz: float, r: float, segs := 4) -> PackedVector2Array:
	return rounded(PackedVector2Array([Vector2(x1, -hz), Vector2(x1, hz), Vector2(x0, hz), Vector2(x0, -hz)]), r, segs)

static var _cc_glass: Material
func cc_glass() -> Material:
	if _cc_glass == null:
		var g := paint(Color("#3a4a66"), 0.12)
		g.metallic = 0.3
		g.rim = 0.6
		g.rim_tint = 0.2
		_cc_glass = g
	return _cc_glass

# A smooth shell lofted along the car: stations of [x, half width, y bottom, y top, squareness].
# Each cross-section is a superellipse (squareness 2 = oval, 4+ = rounded box); the stations
# are joined with a smooth curve and the ends closed.
static func _loft(stations: Array, m: Material, n := 20, sub := 4) -> MeshInstance3D:
	var rings: Array = []
	var cnt := stations.size()
	var samp := func(i: int, t: float) -> Array:
		var out: Array = []
		for c in 5:
			var p0: float = stations[maxi(i - 1, 0)][c]
			var p1: float = stations[i][c]
			var p2: float = stations[mini(i + 1, cnt - 1)][c]
			var p3: float = stations[mini(i + 2, cnt - 1)][c]
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
		return out
	var sts: Array = []
	for i in cnt - 1:
		for k in sub:
			sts.append(samp.call(i, float(k) / sub))
	sts.append(stations[cnt - 1])
	for s: Array in sts:
		var ring: Array = []
		var e: float = maxf(s[4], 1.5)
		var yc: float = (s[2] + s[3]) * 0.5
		var hh: float = maxf((s[3] - s[2]) * 0.5, 0.01)
		for j in n:
			var a := TAU * j / n
			var c := cos(a)
			var sn := sin(a)
			ring.append(Vector3(s[0], yc + hh * signf(sn) * pow(absf(sn), 2.0 / e), maxf(s[1], 0.01) * signf(c) * pow(absf(c), 2.0 / e)))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		if (b - a).cross(c - a).dot(out) > 0.0:
			var t := b; b = c; c = t
		for v: Vector3 in [a, b, c]:
			st.add_vertex(v * U)
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var cy: float = (sts[i][2] + sts[i][3]) * 0.5
		for j in n:
			var a: Vector3 = r0[j]; var b: Vector3 = r0[(j + 1) % n]
			var c: Vector3 = r1[(j + 1) % n]; var d: Vector3 = r1[j]
			var mid := (a + c) * 0.5
			var o := Vector3(0, mid.y - cy, mid.z)
			tri.call(a, b, c, o)
			tri.call(a, c, d, o)
	for e2 in [0, rings.size() - 1]:
		var ring: Array = rings[e2]
		var ctr := Vector3()
		for v: Vector3 in ring:
			ctr += v / n
		var dirx := -1.0 if (e2 == 0) == (sts[0][0] < sts[sts.size() - 1][0]) else 1.0
		for j in n:
			tri.call(ctr, ring[j], ring[(j + 1) % n], Vector3(dirx, 0, 0))
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	return mi

# a soft pebble: lamps, intakes
static func _pebble(size: Vector3, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5 * U; sm.height = 1.0 * U
	sm.radial_segments = 10; sm.rings = 5
	sm.material = m
	mi.mesh = sm
	mi.scale = size
	mi.position = pos * U
	return mi

# paint with twin stripes run down the middle of the car, drawn in the shader so they
# follow the curved body
static var _cc_shader: Shader
static func cc_paint(col: Color, stripe: Color, on := true, sill := -1000.0) -> ShaderMaterial:
	if _cc_shader == null:
		_cc_shader = Shader.new()
		_cc_shader.code = """
shader_type spatial;
uniform vec3 body : source_color;
uniform vec3 stripe : source_color;
uniform float on = 1.0;
uniform float u = 0.01;
uniform float sill = -10.0;
uniform float toon = 0.0;   // toon variant: one hard step between the sunlit and the shaded side
uniform float gain = 1.0;
uniform float ao = 0.0;   // baked GI: the car's baked occlusion (vertex colour) shows in the paint
uniform vec3 bounce : source_color = vec3(1.0);   // baked GI: the ground's colour bounced onto lower faces
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float z = abs(lp.z) / u;
	float s = smoothstep(2.6, 3.0, z) * (1.0 - smoothstep(8.0, 8.4, z)) * on;
	vec3 c = mix(body, stripe, s);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float tone = mix(0.86, 1.0, smoothstep(0.38, 0.5, nw.y));   // two flat tones: tops and sides
	tone *= mix(0.8, 1.0, smoothstep(sill - 0.004, sill + 0.004, lp.y));   // a darker sill band
	tone *= mix(1.0, mix(0.55, 1.0, COLOR.r), ao);
	c *= mix(vec3(1.0), bounce, (1.0 - smoothstep(-0.3, 0.75, nw.y)) * ao);
	if (toon > 0.0) {
		tone = mix(0.8, 1.0, smoothstep(sill - 0.004, sill + 0.004, lp.y));
	}
	ALBEDO = c * tone * (toon > 0.0 ? 0.9 : 0.5);
	EMISSION = c * tone * (toon > 0.0 ? 0.2 : 0.46) * gain;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	float band = toon > 0.0 ? smoothstep(0.02, 0.06, nl) * step(0.5, ATTENUATION) : clamp(nl, 0.0, 1.0) * ATTENUATION;
	float k = toon > 0.0 ? 0.58 : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * band * k / PI;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _cc_shader
	m.set_shader_parameter("body", col)
	m.set_shader_parameter("stripe", stripe)
	m.set_shader_parameter("on", 1.0 if on else 0.0)
	m.set_shader_parameter("u", U)
	m.set_shader_parameter("sill", sill * U)
	m.set_shader_parameter("gain", cc_glow(0))
	if proto_gi:
		m.set_shader_parameter("ao", 1.0)
		m.set_shader_parameter("bounce", gi_road)
	if OS.get_environment("PROTO_TOON") != "":
		m.set_shader_parameter("toon", 1.0)
		if on or sill > -999.0:   # car paint: a thin outline in a deeper shade of the body
			m.next_pass = cc_outline(col.darkened(0.38))
	return m

# The browser's Compatibility renderer shows the same sun and ambient light about 2.3 times brighter
# than the phones' Mobile one under the clean look's plain tone curve: the lights are scaled back.
static func cc_gain() -> float:
	return 0.44 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0

static func cc_glow(kind: int) -> float:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return 1.0
	var e := OS.get_environment("CC_EG")
	return float(e.split(",")[kind]) if e != "" else [1.6, 1.45][kind]

static var _cc_out: Shader
static func cc_outline(c: Color) -> ShaderMaterial:
	if _cc_out == null:
		_cc_out = Shader.new()
		_cc_out.code = """
shader_type spatial;
render_mode unshaded, cull_front;
uniform vec3 col : source_color;
uniform float grow = 0.045;
void vertex() { VERTEX += NORMAL * grow; }
void fragment() { ALBEDO = col; }
"""
	var m := ShaderMaterial.new()
	m.shader = _cc_out
	m.set_shader_parameter("col", c)
	return m

# a softer, slightly lighter take on a paint colour
static func soft_col(c: Color) -> Color:
	var o := Color.from_hsv(c.h, c.s * 0.72, minf(1.0, c.v * 1.02 + 0.04))
	return o.lerp(Color.WHITE, 0.08)

static func flat_mat(c: Color) -> ShaderMaterial:
	return cc_paint(c, c, false)

var _cc_stripes := false
var _cc_accent := Color("#f6f3ec")
const CC_GLASS := Color("#46546e")
const CC_DARK := Color("#4a5362")

func _cc_col(k: Dictionary) -> Color:
	return soft_col((k["top"] as StandardMaterial3D).albedo_color if k["top"] is StandardMaterial3D else Color("#f2b134"))

# pickup, and lifted on big tyres the monster truck: one smooth shell, widest over the wheels
# and pinched at the waist, a dark glasshouse with the painted roof set into it
func _v3_truck(ch: Node3D, P: Array, k: Dictionary, monster: bool) -> Dictionary:
	if proto_def:
		return _def_truck(ch, P, k, monster)
	var stripes := _cc_stripes
	var y := 30.0 if monster else 0.0
	var col := _cc_col(k)
	var body_m := cc_paint(col, _cc_accent, stripes, y + 15.0)
	if monster:
		_cc_wheels(ch, [-42.0, 46.0], 40.0, 26.0, 22.0)
		P.append(_loft([[-50.0, 14.0, 24.0, 40.0, 4.0], [0.0, 16.0, 22.0, 42.0, 4.0], [54.0, 14.0, 24.0, 40.0, 4.0]], flat_mat(CC_DARK), 12, 2))
	else:
		_cc_wheels(ch, [-38.0, 40.0], 34.0, 16.0, 13.0)
	# the body: flat bonnet and deck with square shoulders, only the nose and tail corners rounded off
	P.append(_loft([
		[-69.0, 30.0, y + 14.0, y + 33.0, 4.0], [-66.0, 35.5, y + 11.0, y + 36.0, 6.0], [-56.0, 37.0, y + 9.0, y + 37.0, 8.0],
		[-20.0, 36.0, y + 9.0, y + 37.0, 8.0], [20.0, 36.0, y + 9.0, y + 37.0, 8.0], [44.0, 37.0, y + 9.0, y + 36.0, 8.0],
		[60.0, 36.0, y + 9.5, y + 34.5, 7.0], [68.0, 33.0, y + 11.0, y + 32.0, 5.0], [72.0, 27.0, y + 14.0, y + 28.0, 3.6]], body_m, 28))
	_cc_cabin(P, Vector2(-18.0, 32.0), Vector2(-14.0, 15.0), y + 36.5, y + 55.0, 30.0, 25.5, col, stripes)
	P.append(_slab(_rrect(-62, -24, 28, 4), y + 36.6, 1.0, 0.3, flat_mat(Color("#5a4a40") if not monster else col.darkened(0.25))))
	if not monster:
		for lz: float in [-15.0, 0.0, 15.0]:
			_cc_log(P, -59.0, -26.0, 43.25, lz, Color("#9a6f4a"))
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2.0, 5.0, 11.0), flat_mat(Color("#fff6d8")), Vector3(70.6, y + 27.0, 22.0 * s)))
		P.append(pbox(Vector3(2.0, 6.0, 8.0), flat_mat(Color("#f0624f")), Vector3(-68.6, y + 27.0, 24.0 * s)))
	P.append(pbox(Vector3(2.0, 5.0, 26.0), flat_mat(CC_DARK), Vector3(71.4, y + 20.0, 0)))
	return { "side": [-58, 64, y + 16, y + 33, 37.2], "tops": [[36, 62, y + 36.4, y + 34.6, 40], [-12, 13, y + 57.6, y + 57.6, 36]],
		"main": 0, "front": 0 }

# ---- defined vehicles (proto_def)
# A body section, right half from the bottom centre to the top centre, as (z, y): a flat floor, a
# tucked-under sill, a crisp shoulder crease, a fender top, then the bonnet (or a bed floor) inside it.
# st: [x, y0 floor, ys shoulder, y1 centre top, yf fender top, wb floor half width, ws shoulder, wt fender, fw fender width]
static func _def_half(st: Array) -> Array:
	var y0: float = st[1]; var ys: float = st[2]; var y1: float = st[3]; var yf: float = st[4]
	var wb: float = st[5]; var ws: float = st[6]; var wt: float = st[7]; var fw: float = st[8]
	var wi: float = st[9] if st.size() > 9 else wb   # a wheel well: the floor stops at wi and the side
	var ya: float = maxf(st[10], y0) if st.size() > 10 else y0 # is cut up to ya (the arch)
	var pts := [Vector2(0, y0), Vector2(wi, y0), Vector2(wi, ya), Vector2(wb, ya), Vector2(ws, ys), Vector2(wt, yf), Vector2(maxf(wt - fw, 0.5), y1), Vector2(0, y1)]
	var round_ := [0.0, 0.0, 0.0, 0.45, 0.14, 0.4, 0.35, 0.0]
	var segs := [0, 1, 1, 3, 1, 3, 2, 0]
	var out: Array = [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]; var c: Vector2 = pts[i + 1]
		var t: float = round_[i]
		var p0 := b + (a - b) * t
		var p1 := b + (c - b) * t
		for k in segs[i] + 1:
			var u: float = float(k) / float(segs[i])
			out.append(p0.lerp(b, u).lerp(b.lerp(p1, u), u))
	out.append(pts[pts.size() - 1])
	return out

# a body lofted through sections; stations are Catmull-Rom'd every `dx`, `mod` may reshape each
# sampled station (arches, flares)
static func _def_loft(stations: Array, m: Material, dx := 3.0, mod := Callable()) -> MeshInstance3D:
	var cnt := stations.size()
	var xs0: float = stations[0][0]
	var xs1: float = stations[cnt - 1][0]
	var sts: Array = []
	var x := xs0
	while true:
		var i := 0
		while i < cnt - 2 and float(stations[i + 1][0]) < x:
			i += 1
		var a0: float = stations[i][0]
		var a1: float = stations[i + 1][0]
		var t := clampf((x - a0) / maxf(a1 - a0, 0.001), 0.0, 1.0)
		var s: Array = [x]
		for c in range(1, 11):
			var p0: float = stations[maxi(i - 1, 0)][c]
			var p1: float = stations[i][c]
			var p2: float = stations[i + 1][c]
			var p3: float = stations[mini(i + 2, cnt - 1)][c]
			var v := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
			s.append(clampf(v, minf(p1, p2) - absf(p2 - p1) * 0.15, maxf(p1, p2) + absf(p2 - p1) * 0.15))
		if mod.is_valid():
			s = mod.call(s)
		s[3] = minf(s[3], s[4])
		sts.append(s)
		if x >= xs1:
			break
		x = minf(x + dx, xs1)
	var rings: Array = []
	for s: Array in sts:
		var h := _def_half(s)
		var ring: Array = []
		for q: Vector2 in h:
			ring.append(Vector3(s[0], q.y, q.x))
		for k in range(h.size() - 2, 0, -1):
			var q: Vector2 = h[k]
			ring.append(Vector3(s[0], q.y, -q.x))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = rings[0].size()
	var add := func(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		if (b - a).cross(c - a).dot(out) > 0.0:   # Godot's front faces wind clockwise
			var tt := b; b = c; c = tt
		for v: Vector3 in [a, b, c]:
			st.add_vertex(v * U)
	# every ring runs the same way round, so one winding fits all: the floor's first span faces down
	var w0: Vector3 = rings[0][0]; var w1: Vector3 = rings[0][1]; var w2: Vector3 = rings[1][1]
	var flip: bool = (w1 - w0).cross(w2 - w0).y < 0.0
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for j in n:
			var a: Vector3 = r0[j]; var b: Vector3 = r0[(j + 1) % n]
			var c: Vector3 = r1[(j + 1) % n]; var d: Vector3 = r1[j]
			for v: Vector3 in ([a, c, b, a, d, c] if flip else [a, b, c, a, c, d]):
				st.add_vertex(v * U)
	st.index()
	st.generate_normals()
	# the end caps flat, with their own normals (sharing the sides' would shade them in streaks)
	var arr := st.commit_to_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for e in [0, rings.size() - 1]:
		var ring: Array = rings[e]
		var ctr := Vector3()
		for v: Vector3 in ring:
			ctr += v / n
		var dirx := -1.0 if e == 0 else 1.0
		var base := vs.size()
		vs.append(ctr * U)
		ns.append(Vector3(dirx, 0, 0))
		for v: Vector3 in ring:
			vs.append(v * U)
			ns.append(Vector3(dirx, 0, 0))
		for j2 in n:
			var b := base + 1 + j2
			var c := base + 1 + (j2 + 1) % n
			var cr := ((ring[j2] as Vector3) - ctr).cross((ring[(j2 + 1) % n] as Vector3) - ctr)
			if cr.x * dirx > 0.0:
				ix.append_array([base, c, b])
			else:
				ix.append_array([base, b, c])
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = m
	return mi

# wheel arches: the floor line lifts in an arch round each wheel and the flanks flare out over it
static func _def_arches(s: Array, wx: Array, wr: float, wy: float, rise: float, flare: float, wi := 26.0) -> Array:
	var o := s.duplicate()
	for x0: float in wx:
		var d := absf(float(s[0]) - x0)
		var ra := wr + 3.0
		if d < ra:
			# the arch: the side cut up round the tyre, the floor inside it stays where it is
			var ya := wy + rise * sqrt(1.0 - (d / ra) * (d / ra))
			if ya > float(o[1]):
				o[9] = minf(wi, float(o[5]))
				o[10] = minf(ya, float(o[2]) - 0.6)
		var f := clampf(1.0 - d / (ra + 10.0), 0.0, 1.0)
		f = f * f * (3.0 - 2.0 * f)
		o[5] = float(o[5]) + flare * f
		o[6] = float(o[6]) + flare * f
		o[7] = float(o[7]) + flare * 0.8 * f
		o[4] = float(o[4]) + 1.2 * f
	return o

# a wheel: a tyre with rounded shoulders and a rim (lip, dished face, hub) set into its outer face
func _def_wheels(ch: Node3D, xs: Array, z: float, r: float, w: float) -> void:
	var tyre := flat_mat(Color("#33363b"))
	var rim := flat_mat(Color("#dfe2e6"))
	var hw := w * 0.5
	var rr := r * 0.62
	var tm := SurfaceTool.new()
	tm.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sh := minf(r * 0.16, hw * 0.45)
	_lathe(tm, [Vector2(rr, -hw + 0.6), Vector2(r - sh, -hw), Vector2(r, -hw + sh * 1.2),
		Vector2(r, hw - sh * 1.2), Vector2(r - sh, hw), Vector2(rr, hw - 0.6)],
		[Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE], Vector3.ZERO, 16)
	var tmesh := tm.commit()
	var rmm := SurfaceTool.new()
	rmm.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lathe(rmm, [Vector2(rr + 0.4, hw - 0.9), Vector2(rr - 1.0, hw - 0.3), Vector2(rr - 2.8, hw - 1.8),
		Vector2(rr * 0.4, hw - 2.2), Vector2(0.0, hw - 0.7)],
		[Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE], Vector3.ZERO, 14)
	var rmesh := rmm.commit()
	for x: float in xs:
		for sd: float in [-1.0, 1.0]:
			for pm in [[tmesh, tyre], [rmesh, rim]]:
				var mi := MeshInstance3D.new()
				mi.mesh = pm[0]
				mi.material_override = pm[1]
				mi.position = Vector3(x, r, z * sd) * U
				mi.rotation.x = PI / 2 * sd
				ch.add_child(mi)

# A body shell from the clean look's loft stations ([x, half width, bottom, top, roundness]), rebuilt
# as defined sections: same proportions, with a crisp shoulder, a tucked sill and, over the wheels
# the builder last placed, arches cut round the tyres.
var _def_last_wheels: Array = []
func _body_loft(stations: Array, m: Material, n := 28, wheels := true) -> MeshInstance3D:
	if not proto_def:
		return _loft(stations, m, n)
	var S: Array = []
	for st: Array in stations:
		var w: float = st[1]; var yb: float = st[2]; var yt: float = st[3]; var e: float = st[4]
		var soft := clampf((8.0 - e) / 4.5, 0.0, 1.0)   # the clean look's rounder end stations stay rounder
		var h := yt - yb
		S.append([st[0], yb + h * 0.05, yt - minf(h * lerpf(0.38, 0.5, soft), 9.0 + 4.0 * soft), yt, yt + 0.4 * (1.0 - soft),
			w - 3.0 - 3.0 * soft, w, w - 2.5 - 2.5 * soft, 3.0, w - 3.0 - 3.0 * soft, -1000.0])
	var mod := Callable()
	if wheels and not _def_last_wheels.is_empty():
		var wx: Array = _def_last_wheels[0]
		var wz: float = _def_last_wheels[1]
		var wr: float = _def_last_wheels[2]
		var ww: float = _def_last_wheels[3]
		var x0: float = stations[0][0]
		var x1: float = stations[stations.size() - 1][0]
		var inside: Array = []
		for x: float in wx:
			if x > x0 - wr and x < x1 + wr:
				inside.append(x)
		mod = func(s: Array) -> Array: return _def_arches(s, inside, wr, wr, wr + 2.0, 1.2, wz - ww * 0.5 - 1.5)
	return _def_loft(S, m, 3.5, mod)

func _def_truck(ch: Node3D, P: Array, k: Dictionary, monster: bool) -> Dictionary:
	var stripes := _cc_stripes
	var y := 30.0 if monster else 0.0
	var col := _cc_col(k)
	var body_m := cc_paint(col, _cc_accent, stripes, y + 15.0)
	var wx := [-42.0, 46.0] if monster else [-38.0, 40.0]
	var wr := 26.0 if monster else 16.0
	if monster:
		_cc_wheels(ch, wx, 40.0, wr, 22.0)
		P.append(_loft([[-50.0, 14.0, 24.0, 40.0, 4.0], [0.0, 16.0, 22.0, 42.0, 4.0], [54.0, 14.0, 24.0, 40.0, 4.0]], flat_mat(CC_DARK), 12, 2))
	else:
		_cc_wheels(ch, wx, 34.0, wr, 13.0)
	var bed := not monster
	var fl := 28.0 if bed else 37.0   # the bed floor (the monster keeps a closed deck)
	# [x, floor, shoulder, centre top, fender top, floor w, shoulder w, fender w, fender band]
	var S := [
		[-70.0, y + 15.0, y + 29.5, y + 32.0, y + 32.0, 29.0, 32.0, 29.0, 3.0, 29.0, y + -1000.0],
		[-68.0, y + 11.0, y + 30.5, y + 36.0, y + 36.5, 32.0, 35.5, 33.0, 3.0, 32.0, y + -1000.0],
		[-65.0, y + 9.5, y + 31.0, y + 37.0, y + 37.5, 33.5, 37.0, 34.5, 3.0, 33.5, y + -1000.0],
		[-62.0, y + 9.0, y + 31.0, y + fl, y + 37.5, 33.5, 37.0, 34.5, 3.0, 33.5, y + -1000.0],
		[-26.0, y + 9.0, y + 31.0, y + fl, y + 37.5, 33.5, 37.0, 34.5, 3.0, 33.5, y + -1000.0],
		[-22.0, y + 9.0, y + 31.0, y + 37.0, y + 37.5, 33.5, 37.0, 34.5, 3.0, 33.5, y + -1000.0],
		[30.0, y + 9.0, y + 31.0, y + 36.5, y + 37.5, 33.5, 37.0, 34.5, 8.0, 33.5, y + -1000.0],
		[50.0, y + 9.0, y + 30.5, y + 35.5, y + 37.0, 33.5, 37.0, 34.5, 9.0, 33.5, y + -1000.0],
		[64.0, y + 10.5, y + 29.5, y + 33.5, y + 35.0, 32.5, 36.0, 33.0, 8.0, 32.5, y + -1000.0],
		[70.0, y + 13.0, y + 28.0, y + 30.0, y + 31.0, 29.5, 33.0, 29.5, 6.0, 29.5, y + -1000.0],
		[73.0, y + 16.0, y + 26.5, y + 27.0, y + 27.0, 25.0, 28.0, 24.0, 4.0, 25.0, y + -1000.0]]
	var rise := (wr + 2.0) if not monster else 6.0
	var wy := wr if not monster else y + 9.0
	var flare := 1.5 if not monster else 1.0
	P.append(_def_loft(S, body_m, 3.5, func(s: Array) -> Array: return _def_arches(s, wx, wr, wy, rise, flare)))
	_cc_cabin(P, Vector2(-18.0, 30.0), Vector2(-14.0, 14.0), y + 36.5, y + 55.0, 30.0, 25.5, col, stripes)
	if monster:
		P.append(_slab(_rrect(-62, -24, 28, 4), y + 37.1, 1.0, 0.3, flat_mat(col.darkened(0.25))))
	else:
		for lz: float in [-15.0, 0.0, 15.0]:
			_cc_log(P, -58.0, -28.0, y + fl + 8.2, lz, Color("#9a6f4a"))
		# the rear wheels' tubs rise inside the bed
		for sd: float in [-1.0, 1.0]:
			P.append(_loft([[-56.0, 3.2, y + fl - 2.0, y + 35.0, 3.0], [-50.0, 3.6, y + fl - 2.0, y + 35.5, 3.0], [-26.0, 3.6, y + fl - 2.0, y + 35.5, 3.0],
				[-20.0, 3.2, y + fl - 2.0, y + 35.0, 3.0]], body_m, 12, 2))
			(P[-1] as MeshInstance3D).position.z = 29.0 * sd * U
	# front: a dark grille set between the lamps, lamps in the corners; rear: tail lamps in the corners
	for sd: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2.0, 6.5, 10.0), flat_mat(Color("#fff6d8")), Vector3(71.2, y + 27.0, 19.0 * sd)))
		P.append(pbox(Vector3(2.0, 7.0, 6.0), flat_mat(Color("#f0624f")), Vector3(-69.6, y + 28.0, 26.0 * sd)))
	P.append(pbox(Vector3(2.0, 7.0, 26.0), flat_mat(CC_DARK), Vector3(71.8, y + 26.5, 0)))
	# a lower lip front and rear, a shade darker than the body
	var lip := flat_mat(col.darkened(0.22))
	P.append(_loft([[69.0, 30.0, y + 12.0, y + 17.0, 3.0], [74.5, 25.0, y + 13.0, y + 17.0, 3.0]], lip, 16, 1))
	P.append(_loft([[-72.0, 28.0, y + 12.0, y + 17.0, 3.0], [-67.0, 32.0, y + 12.0, y + 17.0, 3.0]], lip, 16, 1))
	return { "side": [-58, 64, y + 16, y + 33, 37.2], "tops": [[36, 62, y + 36.4, y + 34.6, 40], [-12, 13, y + 57.6, y + 57.6, 36]],
		"main": 0, "front": 0 }

# ---- modelled vehicles: built in Blender from a written brief (tools/cars/*.py, docs/car-briefs.md)
# and exported as art/cars/<id>.glb: one "body" mesh (sprung) and one "wheels" mesh (on the
# chassis), each with a surface per material. The surfaces are named for what they are and
# take the clean look's flat colours here; "paint" is the player's colour.
const MODELLED_DONE := ["pickup", "sled", "buggy", "monster", "snowcat", "van", "jeep", "hauler", "rally", "bug", "crawler", "expedition"]
# vehicles still in review join through PREVIEW_CARS=sled,... (previews only, never the game's default)
static var MODELLED: Array = MODELLED_DONE + Array(OS.get_environment("PREVIEW_CARS").split(",", false))
const MODEL_LAYOUT := {
	"pickup": { "side": [-60, 64, 16, 34, 35.2], "tops": [[30, 64, 39.3, 37.6, 40], [-17, 8, 61.0, 61.0, 38]], "main": 0, "front": 0, "sill": 15.0 },
	"sled": { "side": [-56, 2, 17, 26, 18.6], "tops": [[26, 56, 42.0, 34.5, 26]], "main": 0, "front": 0 },
	"buggy": { "side": [-12, 30, 14, 24, 22.6], "tops": [[20, 60, 29.5, 24.0, 22]], "main": 0, "front": 0 },
	"snowcat": { "side": [-56, 64, 29, 41, 27.2], "tops": [[34, 66, 44.8, 42.0, 44], [-26, 22, 70.2, 70.2, 34]], "main": 0, "front": 0, "sill": 31.0 },
	"van": { "side": [-56, 60, 29, 43, 27.7], "tops": [[-60, 30, 66.2, 66.2, 20]], "main": 0, "front": 0, "sill": 31.0 },
	"jeep": { "side": [-56, 26, 20, 34, 24.2], "tops": [[30, 66, 41.2, 41.2, 36]], "main": 0, "front": 0, "sill": 20.0 },
	"hauler": { "side": [32, 66, 16, 34, 26.2], "tops": [[34, 64, 60.2, 60.2, 44]], "main": 0, "front": 0, "sill": 16.0 },
	"rally": { "side": [-60, 62, 19, 38, 31.2], "tops": [[30, 58, 47.3, 47.1, 40], [-16, 6, 67.2, 67.2, 36]], "main": 0, "front": 0, "sill": 18.0 },
	"bug": { "side": [-56, 56, 18, 30, 30.2], "tops": [[30, 60, 36.0, 32.0, 36], [-24, 6, 57.2, 57.2, 30]], "main": 0, "front": 0, "sill": 18.0 },
	"crawler": { "side": [-44, 50, 28, 40, 21.2], "tops": [[20, 50, 44.2, 41.0, 30]], "main": 0, "front": 0, "sill": 28.0 },
	"expedition": { "side": [-62, 4, 40, 62, 29.2], "tops": [[38, 66, 45.2, 44.6, 40]], "main": 0, "front": 0, "sill": 30.0 },
	"monster": { "side": [-56, 62, 44, 58, 31.2], "tops": [[30, 64, 63.6, 62.6, 36], [-12, 9, 82.0, 82.0, 34]], "main": 0, "front": 0, "sill": 45.0 },
}
const MODEL_COLS := { "trim": Color("#4a5362"), "glass": Color("#46546e"), "lamp": Color("#fff6d8"),
	"tail": Color("#f0624f"), "tyre": Color("#33363b"), "rim": Color("#dfe2e6"), "wood": Color("#9a6f4a"),
	"woodend": Color("#e0bd85"), "seat": Color("#3d4450"), "ski": Color("#e9eef2"), "metal": Color("#b9c0c8"), "beacon": Color("#ffa94a"), "board": Color("#4cc0cc"), "canvas": Color("#6f9a63") }
static var _model_scenes := {}

func _modelled(id: String, ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var lay: Dictionary = MODEL_LAYOUT.get(id, {}).duplicate()
	var col := _cc_col(k)
	if not _model_scenes.has(id):
		# [mesh, material name, on the chassis?]; the meshes are shared by every car
		var got: Array = []
		var root: Node = (load("res://art/cars/%s.glb" % id) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			# one mesh per surface (the same draws as one mesh with many surfaces), so each
			# part wears its colour as a plain material override
			var src := mi.mesh as ArrayMesh
			for si in src.get_surface_count():
				var sm := src.surface_get_material(si)
				var one := ArrayMesh.new()
				one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(si))
				got.append([one, String(sm.resource_name) if sm else "paint", String(mi.name).begins_with("wheels")])
		root.free()
		_model_scenes[id] = got
	var mats := {}
	for part: Array in _model_scenes[id]:
		var nm := String(part[1])
		if not mats.has(nm):
			if nm == "paint":
				mats[nm] = cc_paint(col, _cc_accent, _cc_stripes, float(lay.get("sill", -1000.0)))
			elif nm == "paint_dark":
				mats[nm] = flat_mat(col.darkened(0.25))
			else:
				mats[nm] = flat_mat(MODEL_COLS.get(nm, CC_DARK))
		var node := MeshInstance3D.new()
		node.mesh = part[0]
		node.scale = Vector3.ONE * U
		node.material_override = mats[nm]
		if part[2]:
			ch.add_child(node)
		else:
			P.append(node)
	lay.erase("sill")
	return lay

# A car's cabin built the way cars are: flat panes of glass between four painted pillars, under a
# flat roof panel whose edge alone is eased. `base` and `top` are the x extents at the waist and roof.
func _cc_cabin(P: Array, base: Vector2, top: Vector2, y0: float, y1: float, wb: float, wt: float, col: Color, stripes: bool, pillar := 3.2, glass_y := -1000.0) -> void:
	# One painted piece: pillars, roof rails and roof are the same surface, so a pillar runs
	# straight into the roof with no lip or overhang; only the roof's edge is eased. The flat
	# panes are set into its faces.
	var ch := 1.6   # the eased roof edge
	var f := (y1 - ch - y0) / (y1 - y0)
	var b := [Vector3(base.x, y0, -wb), Vector3(base.y, y0, -wb), Vector3(base.y, y0, wb), Vector3(base.x, y0, wb)]
	var tt := [Vector3(top.x, y1, -wt), Vector3(top.y, y1, -wt), Vector3(top.y, y1, wt), Vector3(top.x, y1, wt)]
	var t: Array = []   # where the walls end and the eased edge begins
	var r: Array = []   # the flat of the roof
	var rc := Vector3((top.x + top.y) * 0.5, y1, 0)
	for i in 4:
		t.append((b[i] as Vector3).lerp(tt[i], f))
		var d: Vector3 = tt[i] - rc
		r.append(Vector3(tt[i].x - signf(d.x) * ch * 1.3, y1, tt[i].z - signf(d.z) * ch * 1.3))
	var ctr := Vector3((base.x + base.y) * 0.5, (y0 + y1) * 0.5, 0)
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
		var n := (p1 - p0).cross(p2 - p0)
		var vs := [p0, p1, p2, p0, p2, p3] if n.dot((p0 + p2) * 0.5 - ctr) < 0.0 else [p0, p2, p1, p0, p3, p2]
		for v: Vector3 in vs:
			st.add_vertex(v * U)
	for i in 4:
		var j := (i + 1) % 4
		quad.call(shell, b[i], b[j], t[j], t[i])
		quad.call(shell, b[i] + Vector3(0, -9.0, 0), b[j] + Vector3(0, -9.0, 0), b[j], b[i])   # the foot, sunk well into the body
		quad.call(shell, t[i], t[j], r[j], r[i])
		var n: Vector3 = ((b[j] - b[i]) as Vector3).cross(t[i] - b[i]).normalized()
		if n.dot(b[i] - ctr) < 0.0:
			n = -n
		var eb: Vector3 = ((b[j] - b[i]) as Vector3).normalized() * pillar
		var et: Vector3 = ((t[j] - t[i]) as Vector3).normalized() * pillar
		var o := n * 0.3
		# on a round body the painted piece runs down into the body while the panes start at the waist
		var g := clampf((glass_y - y0) / (y1 - ch - y0), 0.0, 0.8)
		var em := eb.lerp(et, g)
		quad.call(glass, (b[i] as Vector3).lerp(t[i], g) + em + o, (b[j] as Vector3).lerp(t[j], g) - em + o,
			(b[j] as Vector3).lerp(t[j], 0.9) - et + o, (b[i] as Vector3).lerp(t[i], 0.9) + et + o)
	shell.add_vertex(r[0] * U); shell.add_vertex(r[1] * U); shell.add_vertex(r[2] * U)
	shell.add_vertex(r[0] * U); shell.add_vertex(r[2] * U); shell.add_vertex(r[3] * U)
	shell.generate_normals()
	glass.generate_normals()
	var smi := MeshInstance3D.new()
	smi.mesh = shell.commit()
	smi.material_override = cc_paint(col, _cc_accent, stripes)
	P.append(smi)
	var gmi := MeshInstance3D.new()
	gmi.mesh = glass.commit()
	gmi.material_override = flat_mat(CC_GLASS)
	P.append(gmi)

# snowmobile: a slim shell that swells into the cowl and falls to a pointed nose
func _v3_sled(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var stripes := _cc_stripes
	var col := _cc_col(k)
	var ski := flat_mat(Color("#eef2f5"))
	var dark := flat_mat(Color("#4a5362"))
	for s: float in [1.0, -1.0]:
		ch.add_child(_loft([[24.0, 4.0, 0.0, 3.0, 4.0], [30.0, 6.0, 0.0, 3.0, 4.0], [62.0, 6.0, 0.0, 3.0, 4.0], [70.0, 5.0, 3.0, 6.5, 3.0], [74.0, 3.0, 7.0, 9.0, 3.0]], ski, 10, 2))
		(ch.get_child(ch.get_child_count() - 1) as Node3D).position.z = 30.0 * s * U
		_bar(P, Vector3(46, 3, 30.0 * s), Vector3(40, 22, 14.0 * s), 3.0, dark)
	ch.add_child(_loft([[-66.0, 16.0, 2.0, 12.0, 3.0], [-60.0, 20.0, 0.0, 16.0, 4.0], [-4.0, 20.0, 0.0, 16.0, 4.0], [4.0, 16.0, 4.0, 14.0, 3.0]], flat_mat(Color("#343a44")), 14, 2))
	P.append(_loft([
		[-68.0, 14.0, 20.0, 30.0, 3.2], [-62.0, 21.0, 15.0, 33.0, 4.4], [-30.0, 23.0, 14.0, 33.0, 4.6], [0.0, 23.5, 14.0, 35.0, 4.6],
		[22.0, 25.0, 14.0, 40.0, 4.0], [42.0, 22.0, 15.0, 36.0, 3.6], [60.0, 14.0, 17.0, 28.0, 3.0], [71.0, 7.0, 20.0, 25.0, 2.6]],
		cc_paint(col, Color("#f6f3ec"), stripes, 18.5), 24))
	P.append(_loft([[-58.0, 9.0, 31.0, 36.0, 3.0], [-52.0, 12.0, 30.0, 41.0, 3.6], [-34.0, 12.0, 30.0, 40.0, 3.6],
		[-26.0, 12.0, 30.0, 38.0, 3.6], [2.0, 12.0, 30.0, 39.0, 3.6], [8.0, 9.0, 32.0, 38.0, 3.0]], dark, 14, 3))
	P.append(_loft([[4.0, 10.0, 38.0, 42.0, 2.6], [9.0, 16.0, 34.0, 52.0, 3.2], [16.0, 17.0, 34.0, 50.0, 3.2],
		[26.0, 15.0, 36.0, 44.0, 2.8], [31.0, 10.0, 38.0, 41.0, 2.4]], flat_mat(Color("#46546e")), 16, 3))
	P.append(_pebble(Vector3(0.1, 0.04, 0.16), flat_mat(Color("#fff6d8")), Vector3(56.0, 29.5, 0)))
	P.append(_pebble(Vector3(0.05, 0.05, 0.2), flat_mat(Color("#f0624f")), Vector3(-67.0, 26.0, 0)))
	return { "side": [-58, 8, 23, 30, 24.3], "tops": [[-62, -54, 30, 30, 40], [40, 64, 37.5, 28.5, 24]],
		"main": 1, "front": 1 }

# buggy: a slim tub with a long nose between big open wheels, a roof panel on four posts
func _v3_buggy(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var stripes := _cc_stripes
	var col := _cc_col(k)
	var dark := flat_mat(Color("#4a5362"))
	_cc_wheels(ch, [-40.0, 42.0], 38.0, 18.0, 22.0)
	for wx: float in [-40.0, 42.0]:   # axles
		P.append(_loft([[wx, 3.0, 15.0, 21.0, 2.0], [wx + 0.5, 3.0, 15.0, 21.0, 2.0]], dark, 8, 1))
		(P[P.size() - 1] as Node3D).scale.z = 11.0
	P.append(_loft([
		[-58.0, 16.0, 20.0, 34.0, 3.2], [-52.0, 22.0, 15.0, 38.0, 4.2], [-34.0, 24.5, 13.0, 39.0, 4.6], [-10.0, 25.0, 13.0, 36.0, 4.6],
		[14.0, 24.0, 13.0, 36.0, 4.4], [36.0, 20.0, 14.0, 32.0, 4.0], [56.0, 16.0, 15.0, 27.0, 3.4], [70.0, 10.0, 17.0, 24.0, 2.8]],
		cc_paint(col, Color("#f6f3ec"), stripes, 17.5), 24))
	P.append(_slab(_rrect(-26, 16, 18, 8), 35.4, 1.2, 0.5, dark))   # cockpit well
	for sz: float in [-9.0, 9.0]:
		P.append(_loft([[-22.0, 5.0, 36.0, 40.0, 3.0], [-19.0, 7.0, 34.0, 48.0, 3.4], [-14.0, 7.0, 34.0, 47.0, 3.4], [-11.0, 5.0, 36.0, 40.0, 3.0]], flat_mat(Color("#5d6878")), 10, 2))
		(P[P.size() - 1] as Node3D).position.z = sz * U
	for px: float in [-26.0, 16.0]:
		for pz: float in [-17.0, 17.0]:
			_bar(P, Vector3(px, 34, pz * 1.1), Vector3(px + (4.0 if px < 0.0 else -8.0), 60.4, pz), 2.6, dark)
	P.append(_slab(_rrect(-27.0, 12.0, 20.0, 3.0), 58.6, 2.6, 0.9, cc_paint(col, _cc_accent, stripes)))
	P.append(_loft([[-54.0, 10.0, 38.0, 42.0, 3.0], [-50.0, 14.0, 37.0, 47.0, 4.0], [-34.0, 14.0, 37.0, 47.0, 4.0], [-30.0, 10.0, 38.0, 42.0, 3.0]], dark, 12, 2))   # engine cover
	for s: float in [-1.0, 1.0]:
		P.append(_pebble(Vector3(0.07, 0.035, 0.07), flat_mat(Color("#fff6d8")), Vector3(60.0, 26.4, 9.0 * s)))
		P.append(_pebble(Vector3(0.04, 0.05, 0.08), flat_mat(Color("#f0624f")), Vector3(-57.6, 28.0, 10.0 * s)))
	return { "side": [-46, 4, 20, 29, 21], "tops": [[-6, 23, 34, 34, 40], [24, 64, 33.6, 24.4, 30]],
		"main": 1, "front": 1 }

# plain wheels: a dark grey tyre and a pale hub, matte
func _cc_wheels(ch: Node3D, xs: Array, z: float, r: float, w: float) -> void:
	_def_last_wheels = [xs, z, r, w]
	if proto_def:
		_def_wheels(ch, xs, z, r, w)
		return
	var tyre := flat_mat(Color("#33363b"))
	var hub := flat_mat(Color("#e4e7ea"))
	for x: float in xs:
		for s: float in [-1.0, 1.0]:
			ch.add_child(pcyl(r, w, tyre, Vector3(x, r, z * s), "z", 20))
			ch.add_child(pcyl(r * 0.5, 1.2, hub, Vector3(x, r, (z + w * 0.5) * s), "z", 16))

# ---- the rest of the garage in the clean style: smooth shells, a dark glass band, flat colour

func _cc_put(P: Array, node: Node3D, z: float) -> void:
	node.position.z = z * U
	P.append(node)

func _cc_lamps(P: Array, fx: float, fy: float, fz: float, rx: float, ry: float, rz: float) -> void:
	for s: float in [-1.0, 1.0]:
		P.append(_pebble(Vector3(0.07, 0.05, 0.1), flat_mat(Color("#fff6d8")), Vector3(fx, fy, fz * s)))
		P.append(_pebble(Vector3(0.05, 0.06, 0.1), flat_mat(Color("#f0624f")), Vector3(rx, ry, rz * s)))

# four soft crawler tracks (snowcat, van)
func _cc_pods(ch: Node3D) -> void:
	var m := flat_mat(Color("#33363b"))
	for px: float in POD_X:
		for side: float in [1.0, -1.0]:
			var pod := _loft([[px - 25.0, 6.0, 0.0, 9.0, 3.0], [px - 20.0, 7.5, 0.0, 14.0, 3.6], [px, 7.5, 0.0, 24.0, 3.6],
				[px + 20.0, 7.5, 0.0, 14.0, 3.6], [px + 25.0, 6.0, 0.0, 9.0, 3.0]], m, 12, 3)
			pod.position.z = POD_Z * side * U
			ch.add_child(pod)

# snowcat: a tall glass cabin on four crawler tracks, a beacon on the roof
func _v3_snowcat(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	_cc_pods(ch)
	P.append(_body_loft([[-63.0, 26.0, 18.0, 31.0, 3.6], [-59.0, 30.5, 15.0, 34.0, 6.0], [-48.0, 31.0, 14.0, 35.0, 8.0], [0.0, 31.0, 14.0, 35.0, 8.0],
		[52.0, 31.0, 14.0, 35.0, 8.0], [66.0, 29.0, 15.0, 32.0, 6.0], [72.0, 23.0, 18.0, 28.0, 3.6]], cc_paint(col, _cc_accent, _cc_stripes, 19.0), 28, false))
	_cc_cabin(P, Vector2(-30.0, 46.0), Vector2(-27.0, 34.0), 34.5, 63.0, 27.0, 24.0, col, _cc_stripes)
	P.append(pbox(Vector3(7, 5, 7), flat_mat(Color("#ffa94a")), Vector3(-18.0, 68.0, 0)))   # beacon
	P.append(_slab(_rrect(-58, -34, 24, 3), 34.6, 1.0, 0.3, flat_mat(col.darkened(0.22))))   # rear deck
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2.0, 5.0, 10.0), flat_mat(Color("#fff6d8")), Vector3(70.2, 27.0, 19.0 * s)))
		P.append(pbox(Vector3(2.0, 5.0, 8.0), flat_mat(Color("#f0624f")), Vector3(-62.4, 27.0, 20.0 * s)))
	return { "side": [-56, 64, 20, 31, 31.2], "tops": [[-58, -34, 35.8, 35.8, 44], [48, 64, 35.2, 33.6, 46], [-25, 32, 65.4, 65.4, 44]],
		"main": 2, "front": 1 }

# arctic van: a long flat-sided box on crawler tracks, glass all round under a flat roof, skis on top
func _v3_van(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	_cc_pods(ch)
	P.append(_body_loft([[-65.0, 26.0, 19.0, 38.0, 3.6], [-61.0, 30.5, 15.0, 42.0, 6.0], [-50.0, 31.0, 14.0, 43.0, 8.0], [0.0, 31.0, 14.0, 43.0, 8.0],
		[50.0, 31.0, 14.0, 43.0, 8.0], [64.0, 29.5, 15.0, 40.0, 6.0], [71.0, 24.0, 18.0, 34.0, 3.6]], cc_paint(col, _cc_accent, false, 22.0), 28, false))
	_cc_cabin(P, Vector2(-58.0, 60.0), Vector2(-55.0, 44.0), 42.5, 62.0, 28.5, 26.0, col, _cc_stripes)
	for cz: float in [-28.0, 28.0]:   # door pillars
		for dx: float in [-18.0, 20.0]:   # flat strips lying on the glass, their ends inside the body and the roof
			var sp := pbox(Vector3(3.2, 20.0, 0.9), flat_mat(col), Vector3(dx, 51.0, cz * 0.966))
			sp.rotation.x = -signf(cz) * atan2(2.5, 19.5)
			P.append(sp)
	for kz: float in [-13.0, 13.0]:
		P.append(pbox(Vector3(78, 1.6, 5), flat_mat(Color("#f0624f")), Vector3(-8.0, 65.6, kz)))
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2.0, 5.0, 10.0), flat_mat(Color("#fff6d8")), Vector3(69.2, 30.0, 19.0 * s)))
		P.append(pbox(Vector3(2.0, 6.0, 7.0), flat_mat(Color("#f0624f")), Vector3(-64.4, 32.0, 20.0 * s)))
	return { "side": [-54, 58, 22, 40, 31.2], "tops": [[-50, 40, 64.4, 64.4, 20]], "main": 0, "front": 0 }

# flat lamp lenses set on the nose and tail
func _cc_lenses(P: Array, fx: float, fy: float, fz: float, rx: float, ry: float, rz: float) -> void:
	for s: float in [-1.0, 1.0]:
		P.append(pbox(Vector3(2.0, 5.0, 10.0), flat_mat(Color("#fff6d8")), Vector3(fx, fy, fz * s)))
		P.append(pbox(Vector3(2.0, 6.0, 7.0), flat_mat(Color("#f0624f")), Vector3(rx, ry, rz * s)))

# open 4x4: a square-shouldered tub, a flat upright screen in its frame, a roll hoop and a spare on the tail
func _v3_jeep(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	var dark := flat_mat(CC_DARK)
	var pm := flat_mat(col)
	_cc_wheels(ch, [-38.0, 40.0], 36.0, 18.0, 16.0)
	P.append(_body_loft([[-63.0, 24.0, 19.0, 36.0, 3.6], [-60.0, 28.0, 15.0, 39.0, 6.0], [-50.0, 29.0, 14.0, 40.0, 8.0], [0.0, 29.0, 14.0, 40.0, 8.0],
		[50.0, 29.0, 14.0, 40.0, 8.0], [64.0, 27.5, 15.0, 38.0, 6.0], [70.0, 23.0, 18.0, 33.0, 3.6]], cc_paint(col, _cc_accent, _cc_stripes, 20.0), 28))
	P.append(_slab(_rrect(-36, 14, 22, 4), 39.4, 1.0, 0.3, dark))   # cockpit well
	for sz: float in [-11.0, 11.0]:
		P.append(pbox(Vector3(6, 13, 15), flat_mat(Color("#5d6878")), Vector3(-16, 46, sz)))
	# the screen: one flat frame with square corners, the pane set inside it
	var frame := Node3D.new()
	frame.position = Vector3(22.5, 38.0, 0) * U
	frame.rotation.z = 0.14
	frame.add_child(pbox(Vector3(1.4, 18, 46), flat_mat(CC_GLASS), Vector3(0, 9.0, 0)))
	for cz: float in [-24.4, 24.4]:
		frame.add_child(pbox(Vector3(3.0, 21.0, 3.2), pm, Vector3(0, 9.5, cz)))
	frame.add_child(pbox(Vector3(3.0, 3.2, 52.0), pm, Vector3(0, 19.6, 0)))
	P.append(frame)
	# the roll hoop, built the same way
	for cz: float in [-24.4, 24.4]:
		P.append(pbox(Vector3(3.2, 22.0, 3.2), dark, Vector3(-34, 49.0, cz)))
	P.append(pbox(Vector3(3.2, 3.2, 52.0), dark, Vector3(-34, 60.0, 0)))
	P.append(pcyl(14.0, 9.0, flat_mat(Color("#33363b")), Vector3(-68.0, 30.0, 0), "x", 18))
	P.append(pcyl(7.0, 1.2, flat_mat(Color("#e4e7ea")), Vector3(-73.0, 30.0, 0), "x", 14))
	_cc_lenses(P, 68.6, 30.0, 18.0, -62.2, 31.0, 21.0)
	P.append(pbox(Vector3(2.0, 6.0, 22.0), dark, Vector3(69.6, 24.0, 0)))
	return { "side": [-54, 62, 22, 35, 29.2], "tops": [[26, 62, 40.4, 39.6, 40], [-58, -40, 40.4, 40.0, 40]],
		"main": 0, "front": 0 }

# timber hauler: a square cab-over with flat glass and a long bed of logs
func _v3_hauler(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	var dark := flat_mat(CC_DARK)
	_cc_wheels(ch, [-44.0, -22.0, 46.0], 34.0, 15.0, 14.0)
	P.append(pbox(Vector3(96, 9, 58), dark, Vector3(-20, 22, 0)))   # bed
	P.append(_body_loft([[27.0, 26.0, 20.0, 40.0, 4.0], [30.0, 30.5, 17.0, 43.0, 7.0], [40.0, 31.0, 16.0, 44.0, 8.0], [60.0, 31.0, 16.0, 44.0, 8.0],
		[68.0, 30.0, 17.0, 42.0, 6.0], [72.0, 26.0, 20.0, 38.0, 4.0]], cc_paint(col, _cc_accent, _cc_stripes, 24.0), 28))
	_cc_cabin(P, Vector2(31.0, 66.0), Vector2(33.0, 59.0), 43.5, 63.0, 28.0, 25.5, col, _cc_stripes)
	for lz: float in [-18.0, 0.0, 18.0]:
		_cc_log(P, -66.0, 23.0, 35.5, lz, Color("#9a6f4a"))
	for lz: float in [-9.0, 9.0]:
		_cc_log(P, -62.0, 19.0, 49.5, lz, Color("#a87b54"))
	for sx: float in [-58.0, 14.0]:
		for sz: float in [-28.0, 28.0]:
			P.append(pbox(Vector3(3, 26, 3), dark, Vector3(sx, 39, sz)))
	_cc_lenses(P, 71.6, 30.0, 21.0, -68.4, 22.0, 22.0)
	return { "side": [33, 62, 22, 40, 31.3], "tops": [[36, 60, 65.4, 65.4, 44]], "main": 0, "front": 0 }

# desert rally truck: a square cab with flat glass ahead of a flat-sided cargo box, sand ladders on top
func _v3_rally(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	_cc_wheels(ch, [-40.0, 42.0], 36.0, 20.0, 18.0)
	P.append(_body_loft([[-66.0, 26.0, 30.0, 60.0, 4.0], [-63.0, 30.0, 27.0, 63.0, 7.0], [-54.0, 30.5, 26.0, 64.0, 8.0], [0.0, 30.5, 26.0, 64.0, 8.0],
		[8.0, 30.0, 27.0, 63.0, 7.0], [11.0, 26.0, 30.0, 60.0, 4.0]], cc_paint(col, _cc_accent, false, 32.0), 28))
	P.append(_body_loft([[9.0, 26.0, 28.0, 46.0, 4.0], [12.0, 30.5, 25.0, 49.0, 7.0], [24.0, 31.0, 24.0, 50.0, 8.0], [56.0, 31.0, 24.0, 50.0, 8.0],
		[67.0, 30.0, 25.0, 47.0, 6.0], [72.0, 25.0, 28.0, 42.0, 4.0]], cc_paint(col, _cc_accent, _cc_stripes, 32.0), 28))
	_cc_cabin(P, Vector2(14.0, 64.0), Vector2(16.0, 54.0), 49.5, 70.0, 28.0, 25.5, col, _cc_stripes)
	P.append(pbox(Vector3(16, 6, 24), flat_mat(CC_DARK), Vector3(30, 75, 0)))   # roof scoop
	for lz: float in [-15.0, 15.0]:
		P.append(pbox(Vector3(56, 1.6, 11), flat_mat(Color("#f0624f")), Vector3(-26, 65.0, lz)))
	_cc_lenses(P, 71.2, 37.0, 20.0, -66.2, 40.0, 21.0)
	return { "side": [-58, 6, 34, 56, 30.7], "tops": [[-58, 4, 64.2, 64.2, 20], [18, 54, 72.4, 72.4, 40]],
		"main": 0, "front": 1 }

# beach bug: one round shell (the round one of the garage), flat glass in a small tapered cabin, a surfboard on top
func _v3_bug(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	_cc_wheels(ch, [-38.0, 40.0], 36.0, 17.0, 20.0)
	P.append(_loft([[-63.0, 16.0, 22.0, 32.0, 2.8], [-57.0, 25.0, 16.0, 40.0, 3.6], [-40.0, 29.0, 14.0, 45.0, 4.0], [-10.0, 30.0, 13.0, 46.0, 4.2],
		[20.0, 30.0, 13.0, 44.0, 4.2], [44.0, 28.5, 14.0, 38.0, 3.8], [60.0, 24.0, 15.0, 32.0, 3.2], [68.0, 15.0, 18.0, 27.0, 2.6]],
		cc_paint(col, _cc_accent, _cc_stripes, 19.0), 24))
	_cc_cabin(P, Vector2(-44.7, 38.6), Vector2(-28.0, 8.0), 36.0, 61.0, 26.0, 19.0, col, _cc_stripes, 3.2, 43.6)
	P.append(_loft([[-46.0, 2.0, 66.2, 67.2, 2.2], [-38.0, 8.0, 65.6, 67.8, 2.6], [-10.0, 9.5, 65.6, 67.8, 2.6], [26.0, 8.5, 65.6, 67.8, 2.6],
		[44.0, 3.0, 66.2, 67.4, 2.2]], flat_mat(Color("#62c3d0")), 12, 3))
	_cc_lamps(P, 61.0, 30.0, 18.0, -60.0, 32.0, 16.0)
	return { "side": [-48, 40, 20, 34, 29.6], "tops": [[42, 60, 40.4, 33.4, 34]], "main": 0, "front": 0 }

# rock crawler: a short tub slung high between huge tyres, a flat roof panel on four posts
func _v3_crawler(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	var dark := flat_mat(CC_DARK)
	_cc_wheels(ch, [-44.0, 46.0], 38.0, 24.0, 20.0)
	for wx: float in [-44.0, 46.0]:   # axles
		P.append(pbox(Vector3(6, 6, 60), dark, Vector3(wx, 24, 0)))
	P.append(_loft([[-58.0, 18.0, 33.0, 46.0, 3.6], [-55.0, 22.5, 29.0, 49.0, 6.0], [-44.0, 23.5, 28.0, 50.0, 8.0], [20.0, 23.5, 28.0, 50.0, 8.0],
		[46.0, 23.0, 28.0, 49.0, 7.0], [60.0, 21.0, 30.0, 46.0, 5.0], [66.0, 16.0, 33.0, 42.0, 3.4]], cc_paint(col, _cc_accent, _cc_stripes, 32.0), 28))
	P.append(_slab(_rrect(-32, 12, 17, 4), 49.4, 1.0, 0.3, dark))   # cockpit well
	for sz: float in [-9.0, 9.0]:
		P.append(pbox(Vector3(6, 13, 13), flat_mat(Color("#5d6878")), Vector3(-17, 56, sz)))
	for px: float in [-32.0, 14.0]:
		for pz: float in [-19.0, 19.0]:
			_bar(P, Vector3(px, 46, pz), Vector3(px + (4.0 if px < 0.0 else -6.0), 72.4, pz), 3.2, dark)
	P.append(_slab(_rrect(-31.0, 11.0, 21.5, 3.0), 70.6, 2.6, 0.9, cc_paint(col, _cc_accent, _cc_stripes)))
	P.append(pbox(Vector3(8, 8, 18), flat_mat(Color("#aeb6bf")), Vector3(66.0, 36.0, 0)))   # winch
	_cc_lenses(P, 64.6, 43.0, 13.0, -57.4, 41.0, 14.0)
	return { "side": [-32, 20, 34, 44, 23.8], "tops": [[20, 54, 50.4, 48.6, 30], [-28, 8, 73.4, 73.4, 34]],
		"main": 1, "front": 0 }

# six-wheel expedition truck: a square cab with flat glass, a flat-sided camper box and a tent on the roof
func _v3_expedition(ch: Node3D, P: Array, k: Dictionary) -> Dictionary:
	var col := _cc_col(k)
	_cc_wheels(ch, [-46.0, -20.0, 46.0], 36.0, 18.0, 16.0)
	P.append(_body_loft([[-68.0, 26.0, 28.0, 66.0, 4.0], [-65.0, 30.5, 25.0, 69.0, 7.0], [-56.0, 31.0, 24.0, 70.0, 8.0], [8.0, 31.0, 24.0, 70.0, 8.0],
		[16.0, 30.5, 25.0, 69.0, 7.0], [19.0, 26.0, 28.0, 66.0, 4.0]], cc_paint(col, _cc_accent, false, 31.0), 28))
	P.append(_body_loft([[17.0, 26.0, 26.0, 40.0, 4.0], [20.0, 30.0, 23.0, 43.0, 7.0], [30.0, 30.5, 22.0, 44.0, 8.0], [56.0, 30.5, 22.0, 44.0, 8.0],
		[67.0, 29.5, 23.0, 42.0, 6.0], [72.0, 25.0, 26.0, 37.0, 4.0]], cc_paint(col, _cc_accent, _cc_stripes, 31.0), 28))
	_cc_cabin(P, Vector2(21.0, 64.0), Vector2(22.0, 55.0), 43.5, 59.0, 27.5, 25.5, col, _cc_stripes)
	for wx: float in [-44.0, -8.0]:
		for wz: float in [-31.2, 31.2]:
			P.append(pbox(Vector3(18, 11, 0.8), flat_mat(CC_GLASS), Vector3(wx, 54, wz * (1.04 if proto_def else 1.0))))
	P.append(_slab(_rrect(-50.0, -2.0, 23.0, 4.0), 70.0, 7.0, 1.6, flat_mat(Color("#7fa878"))))   # roof tent
	_cc_lenses(P, 71.2, 33.0, 20.0, -68.2, 36.0, 22.0)
	return { "side": [-58, 12, 32, 50, 31.3], "tops": [[28, 56, 61.4, 61.4, 40], [-62, -52, 70.2, 70.2, 44], [2, 14, 70.2, 70.2, 44]],
		"main": 0, "front": 0 }


# a log: round bark, and a paler disc of fresh-cut wood on each end
func _cc_log(P: Array, x0: float, x1: float, yc: float, z: float, bark: Color, r := 8.0) -> void:
	_cc_put(P, _loft([[x0, r - 1.0, yc - r + 0.5, yc + r - 0.5, 2.0], [x0 + 1.0, r, yc - r, yc + r, 2.0], [x1 - 1.0, r, yc - r, yc + r, 2.0],
		[x1, r - 1.0, yc - r + 0.5, yc + r - 0.5, 2.0]], flat_mat(bark), 10, 1), z)
	for x: float in [x0 - 0.2, x1 + 0.2]:
		P.append(pcyl(r - 1.8, 1.0, flat_mat(Color("#ecd3a2")), Vector3(x, yc, z), "x", 14))
