class_name View3D
extends Node3D
## Draws the battle: terrain, water, decor, ore, units, buildings, effects, fog of war.

const GFX := preload("res://scripts/gfx.gd")
const Ground := preload("res://scripts/ground.gd")
const Nature := preload("res://scripts/nature.gd")

const T := 32
const PITCH := 0.95
## Radar (Guillaume 2026-11-27: "a radar mode by zooming out, to handle units in bulk"). Pinching out past Z_NEAR keeps
## pulling the camera back and tilting it toward top-down until the whole map fits at Z_MIN. Between Z_NEAR and Z_RADAR
## the 3D units give way to flat icons drawn by main.gd (`draw_radar`); below Z_RADAR it is all radar.
const Z_NEAR := 0.5
const Z_RADAR := 0.34
const Z_MIN := 0.13
## Where a match starts (2026-12-02 review: at 1.0 infantry were about 2 mm tall on a phone). Pinch still goes 0.13..2.4.
const Z_PLAY := 1.3
const PITCH_TOP := 1.35
var shake := 0.0   # hit feedback (2026-12-02): camera jolt from big blasts, set by kick(), decays in render()
var radar_on := false   # 3D units, trees and shadows are put away (set by render from radar_k)

var S: Sim
var cam_x := 1024.0
var cam_y := 1024.0
var cam_z := 1.0
var panel_px := 0.0  # width of the side panel covering the right of the screen (the left with panel_left)
var panel_left := false  # left-handed layout: the side panel is on the left
var under: MeshInstance3D   # dark ground plane under the map
var cine_fog := INF          # cine camera: how far the view runs before it leaves the map (the haze closes in there)
var cine_sky: Sky
var cine = null      # cutscene camera: {"yaw", "pitch"} in radians; cam_x/cam_y is the point looked at, cam_dist() the distance

var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var fog_img: Image
var fog_tex: ImageTexture
var world := Node3D.new()
var ents_root := Node3D.new()
var recs := {}
var ground_mi: MeshInstance3D   # the terrain (scripts/ground.gd)
var wrecks_n := {}   # Pact salvage: wreck id -> its burnt model
var burnt_mat: StandardMaterial3D
var decor := {}
var ore_mm: MultiMeshInstance3D
var ore_list: Array = []
var ore_t := 0.0
var scorches: Array = []
var scorch_mesh: Mesh
var scorch_mat: ShaderMaterial
var batches := {}
var tracers := MeshInstance3D.new()
var tracer_mesh := ImmediateMesh.new()
var ghost: Node3D = null
var ghost_type := ""
var ghost_tiles: Dictionary
var rally := Node3D.new()
var rally_line := MeshInstance3D.new()
var rally_mesh := ImmediateMesh.new()
var preview: Dictionary
var water_mat: ShaderMaterial
var frame_no := 0
var marks_root := Node3D.new()
var mark_mat: StandardMaterial3D
var beam_mat: StandardMaterial3D
var mark_key := ""

const PART_SHADER := """
shader_type spatial;
render_mode %s;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
global uniform vec2 af_map;
uniform vec4 tint : source_color = vec4(1.0);
uniform float use_fog = 1.0;
uniform float fog_floor = 0.0;   // clean look: fog of war veils, never blackens
void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = mix(1.0, mix(fog_floor, 1.0, texture(fog_tex, wp.xz / af_map).r), use_fog);
	ALBEDO = COLOR.rgb * tint.rgb * f;
	%s
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled, depth_draw_opaque;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
global uniform vec2 af_map;
// terrain height grid (HW x HH), for depth and shore foam. A float texture: phones often cannot filter those, which
// drew the water in squares, so the shader blends the four samples itself (bed()).
uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform vec2 hn = vec2(129.0);
uniform vec4 water_col : source_color = vec4(0.227, 0.525, 0.659, 0.84);
uniform float glow = 0.0;
uniform float fog_floor = 0.0;   // clean look: fog of war veils the water instead of blackening it
uniform float clean = 0.0;       // clean look: two calm tones (shallow, open) with a crisp foam line, little glare
uniform sampler2D reef_tex : filter_linear, repeat_disable;   // aurite reefs under the water (one texel a tile)
varying vec3 wpos;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w.x * 1.3 + TIME * 1.4) * 0.035 + cos(w.z * 1.1 - TIME * 1.1) * 0.035;
	wpos = w;
}
float bed_at(vec2 xz) {
	vec2 g = clamp(xz * 2.0, vec2(0.0), hn - 1.001);
	ivec2 i = ivec2(floor(g)); vec2 f = g - vec2(i);
	float a = texelFetch(height_tex, i, 0).r, b = texelFetch(height_tex, i + ivec2(1, 0), 0).r;
	float c = texelFetch(height_tex, i + ivec2(0, 1), 0).r, d = texelFetch(height_tex, i + ivec2(1, 1), 0).r;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
void fragment() {
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float f = mix(fog_floor, 1.0, texture(fog_tex, wpos.xz / af_map).r);
	// how much water lies over the terrain here: shallows are lighter, with foam at the shore
	float bed = bed_at(wpos.xz);
	float depth = clamp(wpos.y - bed, 0.0, 10.0);
	float deep = smoothstep(0.06, 0.34, depth);   // shallows (a hand of water over sand) read light, open water dark
	deep = mix(deep, smoothstep(0.16, 0.22, depth) * 0.85, clean);
	float wave = sin(wpos.x * 3.1 + wpos.z * 2.3 + TIME * 1.6) * 0.5 + 0.5;
	float foam = (1.0 - smoothstep(0.01, 0.06 + wave * 0.05, depth)) * (1.0 - glow);
	foam = mix(foam, (1.0 - smoothstep(0.035 + wave * 0.02, 0.045 + wave * 0.02, depth)) * (1.0 - glow), clean);
	vec3 col = mix(water_col.rgb * 1.35 + vec3(0.04, 0.06, 0.05), water_col.rgb * mix(0.62, 0.8, clean), deep);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * (1.0 - clean * 0.8);
	col = mix(col, vec3(0.75, 0.85, 0.9), fres * 0.25 * (1.0 - glow));
	col = mix(col, vec3(0.92, 0.95, 0.93), foam * 0.45);
	ALBEDO = col * f * (1.0 - glow * 0.5);
	EMISSION = water_col.rgb * glow * f * (0.75 + 0.25 * sin(TIME * 1.7 + wpos.x * 0.9 + wpos.z * 0.6)) * (1.0 + glow * (1.0 - deep) * 0.8);
	ALPHA = mix(mix(0.55, 1.0, deep) * water_col.a + foam * 0.3, 1.0, glow);
	// aurite reefs glow up through the water with a slow amber pulse
	float rf = texture(reef_tex, wpos.xz / af_map).r;
	EMISSION += vec3(1.0, 0.42, 0.06) * rf * f * (0.55 + 0.3 * sin(TIME * 1.6 + wpos.x * 0.7 + wpos.z * 0.9));
	ROUGHNESS = 0.2 + clean * 0.25 + glow * 0.6 + foam * 0.5;
	SPECULAR = mix(0.65, 0.35, clean) * f * (1.0 - glow) * (1.0 - foam);
}
"""

func _ready() -> void:
	fog_img = Image.create(Sim.MW, Sim.MH, false, Image.FORMAT_L8)
	fog_img.fill(Color(1, 1, 1))
	fog_tex = ImageTexture.create_from_image(fog_img)
	Models.init_materials(fog_tex)
	add_child(camera)
	camera.fov = 38; camera.near = 0.5; camera.far = 400
	camera.current = true
	sun.light_color = Color("fff0d8"); sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.04; sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.4
	sun.directional_shadow_blend_splits = false
	add_child(sun)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0f12")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aeb6be")
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("0b0f12")
	env.fog_density = 1.0
	env.fog_depth_curve = 1.0
	# filmic tone, a touch more colour and contrast, and bloom only on what really glows (lava, muzzle flashes, lamps)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_exposure = 1.1; env.tonemap_white = 6.0
	env.adjustment_enabled = true; env.adjustment_saturation = 1.05; env.adjustment_contrast = 1.07
	env.glow_enabled = true; env.glow_intensity = 0.55; env.glow_strength = 0.9; env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.9; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7: env.set_glow_level(i, 1.0 if i in [1, 2, 3] else 0.0)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# the GL fallback already renders darker and more saturated: no extra grading or bloom there
		env.adjustment_enabled = false; env.glow_enabled = false; env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if GFX.clean:   # nothing darkens the scene: a pale haze off the map edge instead of the black void
		env.background_color = Color("c9cfd1"); env.fog_light_color = Color("c9cfd1"); env.glow_intensity = 0.3
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	add_child(world); add_child(ents_root); add_child(marks_root)
	under = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(600, 600); under.mesh = pm
	var um := StandardMaterial3D.new(); um.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; um.albedo_color = Color("b9c0c2") if GFX.clean else Color("10161a"); under.material_override = um
	under.position = Vector3(Sim.MW / 2.0, -0.9, Sim.MH / 2.0); add_child(under)
	_init_batches()
	tracers.mesh = tracer_mesh
	var tm := StandardMaterial3D.new(); tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; tm.vertex_color_use_as_albedo = true
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; tm.no_depth_test = false
	tracers.material_override = tm; tracers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracers)
	# rally flag
	add_child(rally); rally.visible = false
	rally_line.mesh = rally_mesh; var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.albedo_color = Color("7fd68e"); rally_line.material_override = rm
	add_child(rally_line)
	var flag := Models.Builder.new(0, "vanguard")
	var fg := flag.grp(flag.root, "f")
	flag.cyl(Models.MAT.dark, .025, .025, .6, 4, 0, .3, 0, fg); flag.box(Models.unlit("7fd68e"), .25, .14, .02, .13, .52, 0, fg)
	rally.add_child(flag.finish())
	# ghost tiles / formation preview markers
	ghost_tiles = _batch(_flat_quad(0.92), _pmat("unshaded, cull_disabled, depth_draw_never", "ALPHA = 0.55;", false), 12)
	preview = _batch(_disc_mesh(7), _pmat("unshaded, cull_disabled, depth_draw_never", "ALPHA = 0.7;", false), 64)
	# scorch decals
	scorch_mesh = _disc_mesh(7)
	scorch_mat = _pmat("unshaded, cull_disabled, depth_draw_never", "ALPHA = %s;" % ("0.38" if GFX.clean else "0.6"), true)
	scorch_mat.set_shader_parameter("tint", Color("3b3129") if GFX.clean else Color("17120e"))

# ---------------- materials / batches ----------------
func _pmat(mode: String, extra: String, fog := true) -> ShaderMaterial:
	var sh := Shader.new(); sh.code = PART_SHADER % [mode, extra]
	var m := ShaderMaterial.new(); m.shader = sh
	m.set_shader_parameter("fog_tex", fog_tex); m.set_shader_parameter("use_fog", 1.0 if fog else 0.0)
	m.set_shader_parameter("fog_floor", 0.62 if GFX.clean else 0.0)
	return m

func _mesh_from(kind: String, prm := {}) -> ArrayMesh:
	var B := Models.Builder.new(0, "vanguard")
	B.add(kind, prm, Color(1, 1, 1, 1), B.root, Transform3D.IDENTITY)
	var b: Array = B.bufs[B.root]
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b[0]; arr[Mesh.ARRAY_NORMAL] = b[1]; arr[Mesh.ARRAY_COLOR] = b[2]
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	B.root.free()
	return am

func _flat_quad(s: float) -> ArrayMesh:
	var h := s / 2
	var v := PackedVector3Array([Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)])
	return _flat_mesh(v)

func _disc_mesh(n: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in n:
		var a0 := TAU * i / n; var a1 := TAU * (i + 1) / n
		v.append_array([Vector3.ZERO, Vector3(cos(a0), 0, sin(a0)), Vector3(cos(a1), 0, sin(a1))])
	return _flat_mesh(v)

func _ring_mesh(r0: float, n: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in n:
		var a0 := TAU * i / n; var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0); var p1 := Vector3(cos(a0), 0, sin(a0)); var p2 := Vector3(cos(a1), 0, sin(a1)); var p3 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		v.append_array([p0, p1, p2, p0, p2, p3])
	return _flat_mesh(v)

func _flat_mesh(v: PackedVector3Array) -> ArrayMesh:
	var n := PackedVector3Array(); var c := PackedColorArray()
	for i in v.size(): n.append(Vector3.UP); c.append(Color(1, 1, 1, 1))
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _batch(mesh: Mesh, mat: Material, cap: int, shadow := false) -> Dictionary:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh; mm.instance_count = cap; mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-10, -10, -10), Vector3(100, 60, 100))
	add_child(mi)
	var buf := PackedFloat32Array(); buf.resize(cap * 16)
	# Upload zeros once so the GPU buffer never holds uninitialised memory (some mobile GL drivers
	# otherwise draw garbage, huge stretched triangles), and hide the batch while it is empty.
	mm.buffer = buf; mi.visible = false
	return {"mm": mm, "mi": mi, "buf": buf, "n": 0, "cap": cap}

func _init_batches() -> void:
	var ico := _mesh_from("ico"); var box := _mesh_from("box"); var disc := _disc_mesh(7); var ring := _ring_mesh(0.82, 20)
	# round puffs whose rims fade out, so smoke reads soft and flashes and flames as glowing balls
	var puff: Mesh = Nature.puff()
	var smoke_a := "ALPHA = 0.62 * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.9);"
	var glow_a := "ALPHA = %s * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.3); ALBEDO *= 1.0 + 0.6 * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 6.0);"
	batches = {
		"smoke": _batch(puff, _pmat("diffuse_lambert_wrap, specular_disabled, depth_draw_never", smoke_a), 900),
		"spark": _batch(box, _pmat("unshaded", "", false), 600),
		"flash": _batch(puff, _pmat("unshaded, blend_add, depth_draw_never", glow_a % "0.95", false), 120),
		"ring": _batch(ring, _pmat("unshaded, cull_disabled, depth_draw_never", "ALPHA = 0.9;", false), 40),
		"body": _batch(disc, _pmat("unshaded, cull_disabled", ""), 120),
		"debris": _batch(box, _pmat("diffuse_lambert, specular_disabled", "", true), 240, true),
		"shell": _batch(ico, _pmat("unshaded", "", false), 120),
		"rocket": _batch(box, _pmat("unshaded", "", false), 120),
		"heal": _batch(box, _pmat("unshaded, depth_draw_never", "ALPHA = 0.9;", false), 80),
		"flame": _batch(puff, _pmat("unshaded, blend_add, depth_draw_never", glow_a % "0.9", false), 300),
		"missile": _batch(box, _pmat("unshaded", "", false), 60),
		"rift": _batch(ring, _pmat("unshaded, blend_add, cull_disabled, depth_draw_never", "ALPHA = 0.8;", false), 60),
		"gem": _batch(_mesh_from("oct"), _pmat("unshaded", "", false), 260),
		"shard": _batch(_mesh_from("oct"), _pmat("unshaded", "", false), 120),
		"field": _batch(_mesh_from("oct"), _pmat("unshaded", "", true), 420),
		"shadow": _batch(disc, _pmat("unshaded, cull_disabled, depth_draw_never", "ALPHA = %s;" % ("0.16" if GFX.clean else "0.28"), false), 80),
		"foam": _batch(_disc_mesh(20), _pmat("unshaded, blend_add, cull_disabled, depth_draw_never", "ALPHA = 0.5;"), 300),
		"bomb": _batch(ico, _pmat("unshaded", "", false), 60),
	}
	batches.shadow.mi.material_override.set_shader_parameter("tint", Color(0, 0, 0))
	batches.shell.mi.material_override.set_shader_parameter("tint", Color("ffe9a8"))
	batches.rocket.mi.material_override.set_shader_parameter("tint", Color("dadcd8"))
	batches.heal.mi.material_override.set_shader_parameter("tint", Color("8af5a4"))
	batches.missile.mi.material_override.set_shader_parameter("tint", Color("f2f2ee"))
	batches.bomb.mi.material_override.set_shader_parameter("tint", Color("3a3c3a"))
	batches.flash.mi.material_override.set_shader_parameter("tint", Color("ffc070"))
	batches.gem.mi.material_override.set_shader_parameter("tint", Color("ffd25a"))
	batches.shard.mi.material_override.set_shader_parameter("tint", Color("8dffad"))
	batches.field.mi.material_override.set_shader_parameter("tint", Color("8dffad"))

func _put(b: Dictionary, x: float, y: float, z: float, sx: float, sy: float, sz: float, rx := 0.0, ry := 0.0, rz := 0.0, col := Color(1, 1, 1, 1)) -> void:
	var n: int = b.n
	if n >= b.cap: return
	var buf: PackedFloat32Array = b.buf
	var o := n * 16
	if rx == 0.0 and ry == 0.0 and rz == 0.0:
		buf[o] = sx; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = x
		buf[o + 4] = 0; buf[o + 5] = sy; buf[o + 6] = 0; buf[o + 7] = y
		buf[o + 8] = 0; buf[o + 9] = 0; buf[o + 10] = sz; buf[o + 11] = z
	else:
		var bs := Basis.from_euler(Vector3(rx, ry, rz)) * Basis.from_scale(Vector3(sx, sy, sz))
		buf[o] = bs.x.x; buf[o + 1] = bs.y.x; buf[o + 2] = bs.z.x; buf[o + 3] = x
		buf[o + 4] = bs.x.y; buf[o + 5] = bs.y.y; buf[o + 6] = bs.z.y; buf[o + 7] = y
		buf[o + 8] = bs.x.z; buf[o + 9] = bs.y.z; buf[o + 10] = bs.z.z; buf[o + 11] = z
	buf[o + 12] = col.r; buf[o + 13] = col.g; buf[o + 14] = col.b; buf[o + 15] = col.a
	b.n = n + 1

func _flush(b: Dictionary) -> void:
	var mm: MultiMesh = b.mm; var mi: MultiMeshInstance3D = b.mi
	if b.n == 0:
		mi.visible = false; return
	mm.buffer = b.buf
	mm.visible_instance_count = b.n
	mi.visible = true
	b.n = 0

# ---------------- world ----------------
func build_world() -> void:
	for c in world.get_children(): c.queue_free()
	for id in recs: recs[id].n.queue_free()
	for id in wrecks_n: wrecks_n[id].queue_free()
	recs.clear(); scorches.clear(); wrecks_n.clear()
	radar_on = false; ents_root.visible = true
	fog_img = Image.create(Sim.MW, Sim.MH, false, Image.FORMAT_L8); fog_img.fill(Color(1, 1, 1)); fog_tex.set_image(fog_img)
	var TH: Dictionary = D.THEMES[S.theme]
	_apply_light(TH)
	ground_mi = Ground.build(S, fog_tex, Sim.MW, Sim.MH, Sim.HW, Sim.HH); world.add_child(ground_mi)
	var sd: int = S.seed
	# water
	var wm := PlaneMesh.new(); wm.size = Vector2(Sim.MW, Sim.MH); wm.subdivide_width = 40; wm.subdivide_depth = 40
	var water := MeshInstance3D.new(); water.mesh = wm; water.position = Vector3(Sim.MW / 2.0, -0.24, Sim.MH / 2.0)
	var wsh := Shader.new(); wsh.code = WATER_SHADER; water_mat = ShaderMaterial.new(); water_mat.shader = wsh; water_mat.set_shader_parameter("fog_tex", fog_tex); water_mat.set_shader_parameter("fog_floor", 0.62 if GFX.clean else 0.0); water_mat.set_shader_parameter("clean", 1.0 if GFX.clean else 0.0)
	var wc: Array = TH.water
	water_mat.set_shader_parameter("water_col", Color(wc[0], wc[1], wc[2], wc[3])); water_mat.set_shader_parameter("glow", 0.9 if TH.get("lava", false) else 0.0)
	var himg := Image.create_from_data(Sim.HW, Sim.HH, false, Image.FORMAT_RF, S.H.to_byte_array())
	water_mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(himg)); water_mat.set_shader_parameter("hn", Vector2(Sim.HW, Sim.HH))
	water.material_override = water_mat; water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(water)
	_build_decor(TH)
	# ore
	ore_list = []
	for i in Sim.MW * Sim.MH:
		if S.ore[i]: ore_list.append(i)
	var om: Mesh = Nature.crystals()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = om; mm.instance_count = max(1, ore_list.size() * 3)
	var zb := PackedFloat32Array(); zb.resize(mm.instance_count * 16); mm.buffer = zb; mm.visible_instance_count = 0
	ore_mm = MultiMeshInstance3D.new(); ore_mm.multimesh = mm; ore_mm.material_override = lit_mat(); world.add_child(ore_mm)
	refresh_decor(); upd_ore()
	mark_key = "-"

func lit_mat() -> Material:
	return Models.material

## Trees, rocks and bushes. Each tile draws its own from a hash of its place, so ground that changes mid-mission
## (Sim.change_terrain) moves only the decor where it changed.
func _build_decor(TH: Dictionary) -> void:
	for k in ["trunk", "crown", "rk", "bu"]:
		if decor.has(k) and is_instance_valid(decor[k]): decor[k].queue_free()
	var sd: int = S.seed
	var R := RandomNumberGenerator.new()
	var trees: Array = []; var rocks: Array = []; var bushes: Array = []
	var A := Vector2(S.e0) if S.e0 != null else Vector2(-99, -99)
	var tden: float = TH.tden; var bden: float = tden + TH.bden
	for ty in Sim.MH:
		for tx in Sim.MW:
			var i := ty * Sim.MW + tx; var t: int = S.terr[i]
			if S.ore[i]: continue
			R.seed = sd * 7919 + i * 31 + t
			var near := Vector2(tx, ty).distance_to(Vector2(S.p0)) < 6 or Vector2(tx, ty).distance_to(A) < 6
			if t == D.GRASS and not near:
				var r := R.randf()
				if r < tden: trees.append({"tx": tx, "ty": ty, "x": tx + .2 + R.randf() * .6, "z": ty + .2 + R.randf() * .6, "s": .75 + R.randf() * .6, "c": R.randf()})
				elif r < bden: bushes.append({"tx": tx, "ty": ty, "x": tx + R.randf(), "z": ty + R.randf(), "s": .12 + R.randf() * .1})
			elif t == D.ROCK and R.randf() < .18: rocks.append({"tx": tx, "ty": ty, "x": tx + R.randf(), "z": ty + R.randf(), "s": .18 + R.randf() * .25, "ry": R.randf() * 6})
			elif (t == D.DIRT or t == D.SAND) and R.randf() < .05: rocks.append({"tx": tx, "ty": ty, "x": tx + R.randf(), "z": ty + R.randf(), "s": .06 + R.randf() * .07, "ry": R.randf() * 6})
	var lit := Models.material
	# tiered firs, round crowns, chunky rocks and bushes (scripts/nature.gd); dead trees are bare sticks
	var crown_m: Mesh = _mesh_from("cone", {"seg": 5})
	if TH.trees in ["pine", "snowpine"]: crown_m = Nature.fir()
	elif TH.trees == "broad": crown_m = Nature.crown()
	decor = {"trees": trees, "rocks": rocks, "bushes": bushes, "mw": Sim.MW, "mh": Sim.MH,
		"trunk": _wbatch(_mesh_from("cyl", {"rt": .7, "seg": 5}), lit, trees.size()),
		"crown": _wbatch(crown_m, lit, trees.size() * 2),
		"rk": _wbatch(Nature.rock(), lit, rocks.size()),
		"bu": _wbatch(Nature.bush(), lit, bushes.size())}

## The ground changed under a running mission (Sim.change_terrain): new ground mesh, water depth and decor.
func rebuild_terrain() -> void:
	if ground_mi: ground_mi.queue_free()
	ground_mi = Ground.build(S, fog_tex, Sim.MW, Sim.MH, Sim.HW, Sim.HH); world.add_child(ground_mi)
	var himg := Image.create_from_data(Sim.HW, Sim.HH, false, Image.FORMAT_RF, S.H.to_byte_array())
	water_mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(himg))
	_build_decor(D.THEMES[S.theme])
	refresh_decor(); upd_ore()

func _apply_light(TH: Dictionary) -> void:
	var L: Dictionary = D.DUSK if S.dusk else TH
	GFX.light(sun, env, L, S.theme, GFX.mood_of(S.teams[0].fac if S.mission != null and S.teams.size() else null))

## Graphics level changed (pause menu): rebuild the materials, every model and the world at the new level.
func apply_gfx() -> void:
	Models.init_materials(fog_tex); Nature.reset()
	for k in batches: batches[k].mi.queue_free()
	_init_batches()
	if S and S.teams.size(): build_world()

## Objective rings with a light beam (reach, escort, hold, survive zones), coloured by who holds them.
func upd_marks() -> void:
	var ms: Array = S.marks()
	var key := str(ms)
	if key == mark_key: return
	mark_key = key
	for c in marks_root.get_children(): c.queue_free()
	if mark_mat == null:
		mark_mat = StandardMaterial3D.new(); mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mark_mat.vertex_color_use_as_albedo = true
		mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mark_mat.no_depth_test = false
		beam_mat = mark_mat.duplicate(); beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for m in ms:
		var col: Color = [Color("f0b93f"), Color("7fd68e"), Color("ff5a52"), Color("f0b93f")][m[3] + 1]
		var cx: float = m[0] + .5; var cz: float = m[1] + .5
		var ring := MeshInstance3D.new(); ring.mesh = _ring_mesh(0.9, 40); ring.material_override = mark_mat.duplicate()
		ring.material_override.albedo_color = Color(col, .85); ring.scale = Vector3(m[2], 1, m[2])
		ring.position = Vector3(cx, max(S.h_at(cx * T, cz * T), -0.1) + .06, cz); ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks_root.add_child(ring)
		var beam := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = .06; cm.bottom_radius = .16; cm.height = 3.0; cm.radial_segments = 8; cm.cap_top = false; cm.cap_bottom = false
		beam.mesh = cm; beam.material_override = beam_mat.duplicate(); beam.material_override.albedo_color = Color(col, .22)
		beam.position = ring.position + Vector3(0, 1.5, 0); beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks_root.add_child(beam)

func _wbatch(mesh: Mesh, mat: Material, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh; mm.instance_count = max(1, n)
	var zb := PackedFloat32Array(); zb.resize(mm.instance_count * 16); mm.buffer = zb
	mm.visible_instance_count = n
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat
	world.add_child(mi)
	return mi

func _xf(x: float, y: float, z: float, sx: float, sy: float, sz: float, rx := 0.0, ry := 0.0, rz := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(rx, ry, rz)) * Basis.from_scale(Vector3(sx, sy, sz)), Vector3(x, y, z))

func refresh_decor() -> void:
	if decor.is_empty() or decor.mw != Sim.MW or decor.mh != Sim.MH: return   # the last map's decor, before build_world
	if ground_mi: Ground.update_occ(ground_mi, S, Sim.MW, Sim.MH)
	var TH: Dictionary = D.THEMES[S.theme]
	var tc: Array = TH.tcol.map(func(h): return Color(h))
	var trunk_c := Color(TH.trunk).srgb_to_linear(); var rock_c := Color(TH.stone).srgb_to_linear(); var bush_c := Color(TH.bush).srgb_to_linear()
	var style: String = TH.trees; var snow_c := Color("e8eef2").srgb_to_linear()
	var tr: MultiMesh = decor.trunk.multimesh; var cr: MultiMesh = decor.crown.multimesh; var rk: MultiMesh = decor.rk.multimesh; var bu: MultiMesh = decor.bu.multimesh
	var k := 0
	for t in decor.trees:
		var s: float = 0.001 if S.bmap[t.ty * Sim.MW + t.tx] else t.s
		var y := S.h_at(t.x * T, t.z * T)
		var c: Color = tc[int(t.c * 4)].srgb_to_linear()
		if style != "broad": c = c.lerp(Color(0.32, 0.42, 0.2), 0.3)   # firs a little lighter, so tiers read from above
		elif c.get_luminance() < 0.06: c = c.lerp(Color(0.16, 0.24, 0.08), 0.45)   # very dark crowns (marsh) would read as holes
		if style in ["pine", "snowpine", "broad"]:
			var hide := _xf(t.x, y - 2.0, t.z, .001, .001, .001)
			if style == "broad":
				tr.set_instance_transform(k, _xf(t.x, y + .16 * s, t.z, .05 * s, .32 * s, .05 * s)); tr.set_instance_color(k, trunk_c)
				cr.set_instance_transform(k * 2, _xf(t.x, y, t.z, s * 1.05, s * 1.05, s * 1.05, 0, t.c * 6.0)); cr.set_instance_color(k * 2, c)
				cr.set_instance_transform(k * 2 + 1, hide)
			else:
				tr.set_instance_transform(k, _xf(t.x, y + .1 * s, t.z, .05 * s, .2 * s, .05 * s)); tr.set_instance_color(k, trunk_c)
				cr.set_instance_transform(k * 2, _xf(t.x, y, t.z, s * .95, s * (0.95 + t.c * .2), s * .95, 0, t.c * 6.0)); cr.set_instance_color(k * 2, c)
				if style == "snowpine":
					cr.set_instance_transform(k * 2 + 1, _xf(t.x, y + .52 * s, t.z, s * .5, s * .5, s * .5, 0, t.c * 6.0 + .3)); cr.set_instance_color(k * 2 + 1, snow_c)
				else: cr.set_instance_transform(k * 2 + 1, hide)
			k += 1
			continue
		# dead trees (ash): a bare trunk and two broken branches
		tr.set_instance_transform(k, _xf(t.x, y + .22 * s, t.z, .045 * s, .45 * s, .045 * s, (t.c - .5) * .2, 0, (t.c - .5) * .25)); tr.set_instance_color(k, trunk_c)
		cr.set_instance_transform(k * 2, _xf(t.x + .05 * s, y + .4 * s, t.z, .03 * s, .3 * s, .03 * s, 0, t.c * 6, .9)); cr.set_instance_color(k * 2, trunk_c)
		cr.set_instance_transform(k * 2 + 1, _xf(t.x - .04 * s, y + .5 * s, t.z, .025 * s, .25 * s, .025 * s, 0, t.c * 9, -.8)); cr.set_instance_color(k * 2 + 1, c)
		k += 1
	k = 0
	for t in decor.rocks:
		var s: float = 0.001 if S.bmap[t.ty * Sim.MW + t.tx] else t.s
		rk.set_instance_transform(k, _xf(t.x, S.h_at(t.x * T, t.z * T) + s * .3, t.z, s, s * .7, s, t.ry, t.ry * 2)); rk.set_instance_color(k, rock_c); k += 1
	k = 0
	for t in decor.bushes:
		var s: float = 0.001 if S.bmap[t.ty * Sim.MW + t.tx] else t.s
		bu.set_instance_transform(k, _xf(t.x, S.h_at(t.x * T, t.z * T) - s * .05, t.z, s * 1.1, s * .95, s * 1.1, 0, k))
		bu.set_instance_color(k, bush_c); k += 1

var reef_img: Image
var reef_tex: ImageTexture

## The reef map for the water shader: a tile glows while it holds living aurite under the water.
func upd_reefs() -> void:
	if water_mat == null: return
	if reef_img == null or reef_img.get_width() != Sim.MW or reef_img.get_height() != Sim.MH:
		reef_img = Image.create(Sim.MW, Sim.MH, false, Image.FORMAT_L8); reef_tex = ImageTexture.create_from_image(reef_img)
	water_mat.set_shader_parameter("reef_tex", reef_tex)
	reef_img.fill(Color(0, 0, 0))
	for i in ore_list:
		if S.ore[i] > 0 and S.terr[i] == D.WATER and not S.field_dead(i):
			reef_img.set_pixel(i % Sim.MW, i / Sim.MW, Color(1, 1, 1) * clampf(.4 + S.ore[i] / 500.0, .4, 1.0))
	reef_tex.update(reef_img)

func upd_ore() -> void:
	if ore_mm == null: return
	upd_reefs()
	var mm := ore_mm.multimesh; var n := 0; var gc := Color("f0a83a").srgb_to_linear(); gc.a = 0.85   # deep amber, glow mostly in the tips
	var dull := Color("8a8478").srgb_to_linear(); dull.a = 0.75   # tired crystal fades toward this; dead crystal is grey stumps
	for i in ore_list:
		var a: int = S.ore[i]
		var dead := S.field_dead(i)
		if (a == 0 and not dead) or S.vis[i] == 0: continue
		if dead: a = 60   # one small grey stub
		var c := dull if dead else gc.lerp(dull, (100 - S.vit[i]) / 140.0)
		var tx: int = i % Sim.MW; var ty: int = i / Sim.MW
		# a few crystal clusters per tile, bigger while the tile is rich; a dead tile keeps one grey stub
		var cnt := 1 if dead else mini(3, 1 + a / 170)
		for k in cnt:
			var h1 := Sim.hash2(tx, ty, k * 3 + 1); var h2 := Sim.hash2(tx, ty, k * 3 + 2); var h3 := Sim.hash2(tx, ty, k * 3 + 3)
			var x := tx + .2 + h1 * .6; var z := ty + .2 + h2 * .6
			var s: float = (.19 + h3 * .11 + min(1.0, a / 400.0) * .13) * (0.5 if dead else 1.0)
			mm.set_instance_transform(n, _xf(x, S.h_at(x * T, z * T), z, s, s * (1.0 + h1 * .3), s, (h1 - .5) * .2, h3 * 6, (h2 - .5) * .2))
			mm.set_instance_color(n, c); n += 1
	mm.visible_instance_count = n

func add_scorch(x: float, y: float, r: float) -> void:
	var m := MeshInstance3D.new(); m.mesh = scorch_mesh; m.material_override = scorch_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3(r / T * 1.1, 1, r / T); m.rotation.y = randf() * 6; m.position = Vector3(x / T, S.h_at(x, y) + .035, y / T)
	m.sorting_offset = -1
	world.add_child(m); scorches.append(m)
	if scorches.size() > 60: scorches.pop_front().queue_free()

func upd_fog() -> void:
	var data := PackedByteArray(); data.resize(Sim.MW * Sim.MH)
	var V := S.vis
	var L := S.lock
	for i in Sim.MW * Sim.MH: data[i] = 0 if L[i] else (255 if V[i] == 2 else (118 if V[i] == 1 else 14))
	fog_img.set_data(Sim.MW, Sim.MH, false, Image.FORMAT_L8, data)
	fog_tex.update(fog_img)

func fog_clear(on: bool) -> void:
	if on:
		fog_img.fill(Color(1, 1, 1)); fog_tex.update(fog_img)
	else: upd_fog()

# ---------------- camera ----------------
func cam_dist() -> float:
	return 19.0 / cam_z

## Cutscene look: low cameras see past the map, so the black void becomes the menus' dusk sky, with a haze to match.
func set_cine_look(on: bool) -> void:
	if on and cine_sky == null:
		var m := ProceduralSkyMaterial.new()
		m.sky_top_color = Color("0d0b0a"); m.sky_horizon_color = Color("5c2616"); m.sky_curve = 0.12
		m.ground_horizon_color = Color("3a1a10"); m.ground_bottom_color = Color("140b08"); m.ground_curve = 0.05
		m.sun_angle_max = 0.0; m.energy_multiplier = 1.0
		cine_sky = Sky.new(); cine_sky.sky_material = m; cine_sky.radiance_size = Sky.RADIANCE_SIZE_32
	var haze := Color("3a1a10") if on else (Color("c9cfd1") if GFX.clean else Color("0b0f12"))
	env.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR
	if on: env.sky = cine_sky
	env.fog_light_color = haze
	(under.material_override as StandardMaterial3D).albedo_color = haze if on else (Color("b9c0c2") if GFX.clean else Color("10161a"))

func clamp_cam() -> void:
	cam_z = clamp(cam_z, Z_MIN, 2.4)
	# zoomed far out, the view is drawn toward the middle of the map so the whole of it stays in sight
	# only the open part of the map (Sim.open_rect: regions that have not opened stay out of the frame)
	var o: Rect2i = S.open_rect if S and S.lock.size() else Rect2i(0, 0, Sim.MW, Sim.MH)
	var x0: float = o.position.x * T; var y0: float = o.position.y * T; var x1: float = o.end.x * T; var y1: float = o.end.y * T
	var mx: float = radar_pull() * maxf(0.0, (x1 - x0) / 2.0 - T * 4); var my: float = radar_pull() * maxf(0.0, (y1 - y0) / 2.0 - T * 4)
	cam_x = clamp(cam_x, minf(x0 + T + mx, (x0 + x1) / 2.0), maxf(x1 - T - mx, (x0 + x1) / 2.0))
	cam_y = clamp(cam_y, minf(y0 + T * 2 + my, (y0 + y1) / 2.0), maxf(y1 - T - my, (y0 + y1) / 2.0))

## 0 at Z_NEAR and closer, 1 at Z_MIN: how far into the radar zoom range the camera is (pitch, centring).
func radar_pull() -> float:
	if cine != null: return 0.0
	return clampf((Z_NEAR - cam_z) / (Z_NEAR - Z_MIN), 0.0, 1.0)

## 0 down to Z_NEAR, 1 from Z_RADAR on: how much of the radar look shows.
func radar_k() -> float:
	if cine != null: return 0.0
	return clampf((Z_NEAR - cam_z) / (Z_NEAR - Z_RADAR), 0.0, 1.0)

func update_cam() -> void:
	var d := cam_dist(); var fx := cam_x / T; var fz := cam_y / T
	if cine != null:
		# free orbit around the point looked at, which sits on the ground
		var gy: float = maxf(S.h_at(cam_x, cam_y), 0.0) if S != null and not S.H.is_empty() else 0.0
		var p: float = cine.pitch; var yw: float = cine.yaw
		camera.h_offset = 0.0
		# never show the edge of the map (Guillaume 2026-11-30): the ground near the subject must be on the map (the
		# camera slides inward when it is not), and the haze closes in before any line of sight leaves the map
		var edge_t := INF; var far_moved := 0.0
		var fit: bool = cine.get("fit", false)   # a view from above (the briefing's map): only the map in frame
		if cine.get("fixed", false):
			# a cutscene that framed its shot in advance (cine_fit along the whole move): placed exactly as given
			_cine_place(fx, fz, d, yw, p, float(cine.get("gy", NAN)))
			cine_fog = INF
		elif cine.get("strict", false):
			# framed live (a followed group, the news's battlefield): every pixel on the map, the correction eased in
			# the height looked at follows the ground slowly, so a hill or a cliff under the subject does not bob the camera
			var fr0 := Engine.get_process_frames()
			var g_now := _ground(fx + _fit_c.x, fz + _fit_c.y)
			if cine.get("cut", 0) != _fit_cut or _fit_frame < 0: _fit_gy = g_now
			elif fr0 != _fit_frame: _fit_gy = lerpf(_fit_gy, g_now, 1.0 - exp(-clampf(get_process_delta_time(), 0.0, 0.1) / GY_EASE))
			var f := cine_fit(fx, fz, d, yw, p, _fit_gy)
			var want := Vector3(f[0] - fx, f[1] - fz, f[2] - p)
			var fr := Engine.get_process_frames()
			if cine.get("cut", 0) != _fit_cut or _fit_frame < 0:
				_fit_cut = cine.get("cut", 0); _fit_c = want; _fit_v = Vector3.ZERO
			elif fr != _fit_frame:
				var dt := clampf(get_process_delta_time(), 0.0, 0.1)
				# critically damped: no step and no overshoot; when the frame needs more room it gets there quickly
				var w := 2.0 / FIT_EASE
				var x := w * dt; var ex := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
				var ch := _fit_c - want; var tmp := (_fit_v + ch * w) * dt
				_fit_v = (_fit_v - tmp * w) * ex
				_fit_c = want + (ch + tmp) * ex
			_fit_frame = fr
			fx += _fit_c.x; fz += _fit_c.y
			_cine_place(fx, fz, d, yw, p + _fit_c.z, _fit_gy)
			cine_fog = INF
		for it in (0 if cine.get("fixed", false) or cine.get("strict", false) else (40 if fit else 12)):
			camera.position = Vector3(fx + sin(yw) * cos(p) * d, gy + sin(p) * d, fz + cos(yw) * cos(p) * d)
			camera.look_at(Vector3(fx, gy, fz), Vector3.UP)
			var ev := _edge_view(d * 1.6 if not fit else 1e8)
			edge_t = ev[1]
			if fit:
				if ev[0] == Vector2.ZERO and edge_t == INF: break
				fx += ev[0].x * 0.5; fz += ev[0].y * 0.5
				if it % 2 == 1: d *= 0.95
				continue
			if ev[0] != Vector2.ZERO:
				fx += ev[0].x; fz += ev[0].y; continue
			# the haze must not swallow the subject: keep the first line of sight off the map well past it
			var want := d * 2.3
			if edge_t >= want or far_moved >= d * 0.45: break
			var step := minf((want - edge_t) * 0.6 + 0.3, d * 0.45 - far_moved)
			fx += ev[2].x * step; fz += ev[2].y * step; far_moved += step
		if cine.get("strict", false) or cine.get("fixed", false): pass   # the framing stays the camera's, not the caller's
		else:
			cam_x = fx * T; cam_y = fz * T; cam_z = 19.0 / d
			cine_fog = edge_t
	else:
		var pk := radar_pull(); var pitch: float = lerpf(PITCH, PITCH_TOP, pk * pk * (3.0 - 2.0 * pk))
		camera.position = Vector3(fx, sin(pitch) * d, fz + cos(pitch) * d)
		camera.look_at(Vector3(fx, 0, fz), Vector3.UP)
		if shake > 0.001:
			# a big blast nearby jolts the view a little (never in cutscenes); it dies away in a fraction of a second
			var tt := Time.get_ticks_msec() / 1000.0
			camera.position += Vector3(sin(tt * 61.0), sin(tt * 47.0 + 1.3) * 0.5, sin(tt * 53.0 + 2.1)) * shake * d * 0.012
		var vh := get_viewport().get_visible_rect().size.y
		camera.h_offset = (-1.0 if panel_left else 1.0) * panel_px / 2.0 * (2.0 * d * tan(deg_to_rad(camera.fov) / 2.0)) / max(1.0, vh)
	var cz := fz - d * .25
	sun.position = Vector3(fx - 12, 24, cz + 9)
	sun.look_at(Vector3(fx, 0, cz), Vector3.UP)
	sun.directional_shadow_max_distance = d * GFX.shadow_reach() + 6
	env.fog_depth_begin = d * 1.15; env.fog_depth_end = d * 2.8 + 12
	if cine != null and cine_fog < env.fog_depth_end:
		env.fog_depth_end = maxf(cine_fog, d * 1.8); env.fog_depth_begin = minf(env.fog_depth_begin, env.fog_depth_end * 0.6)

const FIT_EASE := 0.45     # seconds a live-framed shot takes to ease into the room it needs
const FIT_MARGIN := 1.5   # tiles kept between the frame and the map's edge
const GY_EASE := 1.2       # seconds a live-framed shot's eye height takes to follow the ground under its subject
var _fit_c := Vector3.ZERO; var _fit_v := Vector3.ZERO; var _fit_cut = 0; var _fit_frame := -1; var _fit_gy := 0.0

## The ground's height at (fx, fz) in tiles, never below the water.
func _ground(fx: float, fz: float) -> float:
	return maxf(S.h_at(fx * T, fz * T), 0.0) if S != null and not S.H.is_empty() else 0.0

## The cine camera on (fx, fz) seen from distance d, yaw and pitch (tiles, radians), looking at height gy there (the
## ground's own height when NAN; shots pass a smoothed height so the camera glides over hills instead of riding them).
func _cine_place(fx: float, fz: float, d: float, yw: float, p: float, gy := NAN) -> void:
	if is_nan(gy): gy = _ground(fx, fz)
	camera.h_offset = 0.0
	camera.position = Vector3(fx + sin(yw) * cos(p) * d, gy + sin(p) * d, fz + cos(yw) * cos(p) * d)
	camera.look_at(Vector3(fx, gy, fz), Vector3.UP)

## Frames a cine shot so that nothing but the map is ever in view (Guillaume 2026-12-01: never the edge of the map,
## not even hazed over): every line of sight must meet the ground FIT_MARGIN tiles inside the map. The point looked
## at slides inward when the near ground is off the map; when the far view runs off it (or into the sky), the camera
## tilts down a degree at a time. Returns [fx, fz, pitch], changed as little as that takes.
func cine_fit(fx: float, fz: float, d: float, yw: float, p: float, gy := NAN) -> Array:
	var slid := 0.0; var p_max := deg_to_rad(84.0)
	for it in 160:
		_cine_place(fx, fz, d, yw, p, gy)
		var r := _frame_off(d)
		if r[0] == Vector2.ZERO and not r[1]: break
		# the far view first, in small steps (the tilt then changes smoothly along a move), then the near ground
		if r[1] and p < p_max: p = minf(p + deg_to_rad(0.5), p_max)
		elif r[0] != Vector2.ZERO and slid < d * 0.9:
			var mv: Vector2 = r[0] * 0.7
			fx += mv.x; fz += mv.y; slid += mv.length()
		elif p < p_max: p = minf(p + deg_to_rad(0.5), p_max)
		else: break
	return [fx, fz, p]

## What keeps the frame off the map: [how far to slide so the near ground is on it, whether the far view leaves it].
func _frame_off(d: float) -> Array:
	var r := get_viewport().get_visible_rect()
	var lo := Vector2(FIT_MARGIN, FIT_MARGIN); var hi := Vector2(Sim.MW - FIT_MARGIN, Sim.MH - FIT_MARGIN)
	var push := Vector2.ZERO; var far := false
	for i in 9:
		for j in 9:
			var sp := r.position + r.size * Vector2(i / 8.0, j / 8.0)
			var o := camera.project_ray_origin(sp); var n := camera.project_ray_normal(sp)
			if n.y > -0.03: far = true; continue
			var t_hit := -o.y / n.y
			var g := o + n * t_hit
			if g.x >= lo.x and g.x <= hi.x and g.z >= lo.y and g.z <= hi.y: continue
			if t_hit > d * 2.2: far = true; continue
			if g.x < lo.x: push.x = maxf(push.x, lo.x - g.x)
			elif g.x > hi.x: push.x = minf(push.x, hi.x - g.x)
			if g.z < lo.y: push.y = maxf(push.y, lo.y - g.z)
			elif g.z > hi.y: push.y = minf(push.y, hi.y - g.z)
	return [push, far]

## The edge of the map against the cine camera: [how far to move the point looked at so the ground nearer than
## `near` is all on the map (zero when it is), how far the nearest line of sight runs before it leaves the map].
func _edge_view(near: float) -> Array:
	var r := get_viewport().get_visible_rect()
	var lo := Vector2(0.5, 0.5); var hi := Vector2(Sim.MW - 0.5, Sim.MH - 0.5)
	var push := Vector2.ZERO; var first := INF; var inward := Vector2.ZERO
	for i in 7:
		for j in 7:
			var sp := r.position + r.size * Vector2(i / 6.0, j / 6.0)
			var o := camera.project_ray_origin(sp); var n := camera.project_ray_normal(sp)
			var t_hit := (-o.y / n.y) if n.y < -1e-4 else 1e9
			# where this line of sight crosses the map's border (in plan), if before it meets the ground
			var t_out := 1e9; var nrm := Vector2.ZERO
			var h := Vector2(n.x, n.z)
			if h.length() > 1e-5:
				for ax in 2:
					var oc: float = o.x if ax == 0 else o.z; var dc: float = h.x if ax == 0 else h.y
					if absf(dc) < 1e-6: continue
					var bound: float = (hi.x if ax == 0 else hi.y) if dc > 0 else (lo.x if ax == 0 else lo.y)
					var tt := (bound - oc) / dc
					if tt > 0.0 and tt < t_out:
						t_out = tt
						nrm = (Vector2(-signf(dc), 0) if ax == 0 else Vector2(0, -signf(dc)))
			if t_hit >= 1e9: continue
			var g := o + n * t_hit
			var off := g.x < lo.x or g.x > hi.x or g.z < lo.y or g.z > hi.y
			if off and minf(t_out, t_hit) < first:
				first = minf(t_out, t_hit); inward = nrm
			if t_hit <= near:
				if g.x < lo.x: push.x = maxf(push.x, lo.x - g.x)
				elif g.x > hi.x: push.x = minf(push.x, hi.x - g.x)
				if g.z < lo.y: push.y = maxf(push.y, lo.y - g.z)
				elif g.z > hi.y: push.y = minf(push.y, hi.y - g.z)
	return [push * 1.05, first, inward]

## Window pixels per UI unit (stretch mode). Camera3D project/unproject already work in UI units.
func ui_scale() -> float:
	return get_viewport().get_stretch_transform().get_scale().x

func ray(sx: float, sy: float) -> Array:
	var p := Vector2(sx, sy)
	return [camera.project_ray_origin(p), camera.project_ray_normal(p)]

func s2w(sx: float, sy: float) -> Vector2:
	update_cam()
	var rr := ray(sx, sy); var o: Vector3 = rr[0]; var n: Vector3 = rr[1]
	if abs(n.y) < 1e-5: return Vector2(cam_x, cam_y)
	var t := -o.y / n.y
	if t < 0: return Vector2(cam_x, cam_y)
	var p := o + n * t
	return Vector2(p.x * T, p.z * T)

## Screen position of a world point, z < 0 when behind the camera.
func w2s(x: float, y: float, h: float) -> Vector3:
	var p := Vector3(x / T, h, y / T)
	if camera.is_position_behind(p): return Vector3(0, 0, -1)
	var s := camera.unproject_position(p)
	return Vector3(s.x, s.y, 1)

func view_rect() -> Rect2:
	var r := get_viewport().get_visible_rect()
	r.size.x -= panel_px
	if panel_left: r.position.x += panel_px
	return r

func on_screen(x: float, y: float, pad := 40.0) -> bool:
	var p := w2s(x, y, S.h_at(x, y))
	var r := view_rect().grow(pad)
	return p.z > 0 and r.has_point(Vector2(p.x, p.y))

func center_on(x: float, y: float) -> void:
	cam_x = x; cam_y = y; clamp_cam()

# ---------------- entities ----------------
func _mk_rec(e: Ent) -> Dictionary:
	var fac: String = S.teams[e.team].fac
	var n := Models.get_model(e.kind, e.type, e.team, fac, e.lv)
	ents_root.add_child(n)
	var r := {"n": n, "team": e.team, "f": 0, "lv": e.lv}
	for k in ["body", "tur", "flash", "legL", "legR", "orb", "cargo", "scoop", "tube", "spin", "blink", "arm", "tool", "lamp", "lamp2", "rot", "tr", "sel",
			"flag", "sock", "holo", "trolley", "door", "dl0", "dl1", "rune", "grow", "glow", "halo", "wingL", "wingR"]:
		var c := n.find_child(k, true, false)
		if c: r[k] = c
	if e.kind == "b":
		for pre in ["fan", "lt", "bl"]:
			var arr: Array = []
			for i in 8:
				var c := n.find_child("%s%d" % [pre, i], true, false)
				if c == null: break
				arr.append(c)
			if arr.size(): r[pre] = arr
		r.steam = n.get_meta("steam", PackedVector3Array()); r.stacks = n.get_meta("stacks", PackedVector3Array())
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	if aps.size(): r.ap = aps[0]; r.anim = ""
	var rots: Array = []
	for i in 4:
		var c := n.find_child("rot%d" % i, true, false)
		if c: rots.append(c)
	if rots.size(): r.rots = rots
	if e.type == "skyfall":
		r.doors = []; r.tips = []
		for i in 3:
			r.doors.append([n.find_child("doorL%d" % i, true, false), n.find_child("doorR%d" % i, true, false), [-.8, 0.0, .8][i]])
			r.tips.append(n.find_child("tip%d" % i, true, false))
	if e.kind == "b":
		n.position = Vector3(e.tx + e.w / 2.0, (D.SEA_Y if e.d.sea else S.h_at(e.x, e.y)), e.ty + e.h / 2.0)   # a sea structure stands on the water
	return r

func sync_ents(t: float) -> void:
	frame_no += 1
	for e in S.ents:
		if not e.alive: continue
		var r = recs.get(e.id)
		if r != null and (r.team != e.team or r.lv != e.lv):
			r.n.queue_free(); r = null
		if r == null:
			r = _mk_rec(e); recs[e.id] = r
		r.f = frame_no
		var vis: bool = (e.team == 0 or S.visible_to_player(e)) and e.intun <= 0
		r.n.visible = vis
		if not vis: continue
		r.sel.visible = e.sel
		_hit_flash(e, r)
		var n: Node3D = r.n
		if e.kind == "u":
			r.u = e
			var air: bool = e.d.air
			if not air and e.moving and frame_no % 3 == e.id % 3: _wake(e)
			var gy: float = S.h_at(e.x, e.y)
			if not air and e.d.mob > 0 and not (e.d.seafloor and gy < -0.3): gy = max(gy, -0.27) + ((0.08 + sin(t * 3 + e.id) * .015) if e.d.mob == 2 else 0.0)   # boats ride the water, hover craft float over anything
			if e.hop != null: gy += sin(PI * clamp(e.hop.t / e.hop.d, 0.0, 1.0)) * 1.5
			n.position = Vector3(e.x / T, (S.h_at(e.x, e.y) + S.lift(e) + (0.0 if e.d.fly == "jet" else sin(t * 2 + e.id) * .06)) if air else gy, e.y / T)
			n.rotation.y = -e.ang
			# a cloaked unit of the player's own shows as a pale ghost (the enemy's is simply not drawn)
			if (e.d.cloak > 0 or e.d.stealth > 0) and e.cloak != r.get("ghosted", false):
				r.ghosted = e.cloak
				if not r.has("um"): r.um = n.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return not r.sel.is_ancestor_of(mi))
				for mi in r.um: mi.material_override = Models._ghost_mat(Color(0.6, 0.95, 1.0, 0.35)) if e.cloak else null
			if air:
				if e.d.fly == "jet" or e.d.fly == "swoop":
					# a plane banks into its turns instead of tipping its nose like a rotor craft
					var da: float = wrapf(e.ang - r.get("pa", e.ang), -PI, PI); r.pa = e.ang
					r.bank = lerpf(r.get("bank", 0.0), clampf(da * 14.0, -0.75, 0.75), 0.15)
					r.body.rotation.x = r.bank; r.body.rotation.z = 0.0
				else: r.body.rotation.z = -.18 if e.moving else 0.0
				if r.has("rot"): r.rot.rotation.y = t * 25
				if r.has("tr"): r.tr.rotation.y = t * 30
				if r.has("rots"):
					for i in r.rots.size(): r.rots[i].rotation.y = t * (-30 if i % 2 else 30)
				r.sel.position.y = -S.lift(e) + .04
				if r.has("wingL"):
					r.wingL.rotation.x = sin(t * 18 + e.id) * .45; r.wingR.rotation.x = -r.wingL.rotation.x
			elif e.under: n.position.y -= .3   # a burrowing sapper: only its back shows above the dirt (Drowned Thralls sink out of sight)
			if r.has("halo"): r.halo.rotation.z = t * 1.5
			if r.has("orb"): r.orb.scale = Vector3.ONE * .08 * (1 + .15 * sin(t * 8 + e.id))
			if r.has("tur"): r.tur.rotation.y = -(e.tang - e.ang)
			if r.has("flash"): r.flash.visible = e.flash > 0
			if r.has("ap"):
				var want := "fire" if e.flash > 0 else ("walk" if e.moving else ("aim" if e.target != null and e.target.alive else "idle"))
				if not (r.ap as AnimationPlayer).has_animation(want): want = "idle"
				if want != r.anim:
					var ap: AnimationPlayer = r.ap
					if r.anim == "fire" and ap.is_playing() and want != "fire" and ap.current_animation_position < ap.current_animation_length * 0.8: pass
					else:
						ap.play(want, 0.12, 1.0 if want != "walk" else 1.0 + 0.1 * (e.id % 3))
						if want != "fire": ap.seek(fmod(e.id * 0.37, ap.current_animation_length), true)
						r.anim = want
			elif r.has("legL") and not air:
				var sw: float = sin(t * 14 + e.id) * .05 if e.moving else 0.0
				r.legL.position.x = sw; r.legR.position.x = -sw
				r.body.position.y = abs(sin(t * 14 + e.id)) * .025 if e.moving else 0.0
			elif not air: r.body.position.y = sin(t * 30 + e.id) * .006 if e.moving else 0.0
			if r.has("cargo"):
				var f: float = max(.01, e.load / D.HARV_CAP)
				r.cargo.scale.y = .2 * f; r.cargo.position.y = .35 + .1 * f
			if r.has("scoop"): r.scoop.position.y = .1 + sin(t * 20) * .03 if e.hs == "mine" else .1
			if e.d.get("harv", false) and (e.hs == "mine" or e.hs == "unload") and on_screen(e.x, e.y, 80):
				var ca: float = cos(e.ang); var sa: float = sin(e.ang); var gh: float = S.h_at(e.x, e.y)
				if e.hs == "mine" and randf() < .6:
					S.parts.append({"k": "gem", "x": e.x + ca * 20 + (randf() - .5) * 14, "y": e.y + sa * 20 + (randf() - .5) * 14, "bx": e.x - ca * 4, "by": e.y - sa * 4,
						"ah": gh + .05, "bh": gh + .62, "life": .5, "max": .5, "s": .065 + randf() * .04})
				elif e.hs == "unload" and e.ref != null and randf() < .6:
					S.parts.append({"k": "gem", "x": e.x - ca * 4 + (randf() - .5) * 8, "y": e.y - sa * 4, "bx": e.ref.x + (randf() - .5) * 8, "by": e.ref.y + T * .75,
						"ah": gh + .6, "bh": S.h_at(e.ref.x, e.ref.y) + .55, "life": .55, "max": .55, "s": .075 + randf() * .04})
			if r.has("tube"): r.tube.rotation.z = -.9 + (.15 if e.flash > 0 else 0.0)
		else:
			r.e = e
			_anim_build(e, r, t)
			if e.dark and e.team == 0 and (frame_no + e.id * 7) % 45 == 0:
				S.parts.append({"k": "spark", "x": e.x, "y": e.y, "vx": 0.0, "vy": 0.0, "life": .5, "max": .5, "c": Color("ff5a4a"), "s": 3.0, "h0": S.h_at(e.x, e.y) + D.BH[e.type] + .2})
			_anim_upgrade(e, r, t)
			_bld_idle(e, r, t)
			if r.has("tur"): r.tur.rotation.y = -e.tang
			if r.has("flash"): r.flash.visible = e.flash > 0
			if r.has("spin"): r.spin.rotation.y = t * ((.6 + e.ch / e.d.charge * 2.5) if e.d.sw else .9)
			if r.has("orb"):
				var c: float = e.ch / e.d.charge if e.d.sw else 1.0
				r.orb.scale = Vector3.ONE * ((.2 + .2 * c) if e.d.sw else .15) * (1 + .12 * sin(t * 7))
			if r.has("grow"):
				# garden crystals swell towards each harvest and sink back when it is gathered
				var g: float = clamp(e.gt / 4.0, 0.0, 1.0)
				r.grow.scale = Vector3(.85 + .15 * g, .55 + .45 * g, .85 + .15 * g)
				if r.has("glow"): r.glow.scale = Vector3.ONE * (1.0 + (.8 if t - e.unload_t < .4 else .15 * sin(t * 3)))
			if r.has("doors"):
				var o: float = 1.0 if e.rdy else max(0.0, (e.ch / D.BLD.skyfall.charge - .85) / .15)
				for dr in r.doors:
					dr[0].position.x = dr[2] - .15 - o * .3; dr[1].position.x = dr[2] + .15 + o * .3
				for tp in r.tips: tp.position.y = .3 + o * .25
			if r.has("blink"): r.blink.visible = sin(t * 4) > 0
			if r.has("arm"):
				r.arm.position.x = sin(t * 2.2) * .8 if e.busy else r.arm.position.x * .95
				r.tool.position.y = -.25 + sin(t * 9) * .05 if e.busy else -.2
				r.lamp.visible = not e.busy; r.lamp2.visible = e.busy
	var gone: Array = []
	for id in recs:
		var rec: Dictionary = recs[id]
		if rec.f == frame_no: continue
		# sold or destroyed buildings play their dismantle or collapse before the model goes
		if rec.has("e") and rec.e.end_kind != "" and _anim_end(rec, t):
			rec.n.visible = rec.e.team == 0 or rec.e.seen
			continue
		if rec.has("u") and _anim_sink(rec, t): continue
		gone.append(id)
	for id in gone:
		recs[id].n.queue_free(); recs.erase(id)

# ---------------- the sea: wakes, sinking ships (naval and air phase 8) ----------------
const SINK_T := 2.6
const WATER_Y := -0.24   # the water surface (D.SEA_Y is where a sea structure's base stands)

## True when the unit floats on open water or shallows (boats, and hover craft while they cross the sea).
func _afloat(e: Ent) -> bool:
	var tx := int(e.x / T); var ty := int(e.y / T)
	return Sim.inb(tx, ty) and S.wet(ty * Sim.MW + tx) and not e.d.seafloor and not e.d.air

## Foam behind a moving boat: a fading ring off the stern, and spray off the bow of the fast ones.
func _wake(e: Ent) -> void:
	if not _afloat(e) or not on_screen(e.x, e.y, 60): return
	var ca: float = cos(e.ang); var sa: float = sin(e.ang)
	var back: float = e.r * .9
	S.parts.append({"k": "foam", "x": e.x - ca * back + (randf() - .5) * 4, "y": e.y - sa * back + (randf() - .5) * 4, "life": 1.3, "max": 1.3, "s": e.r * .5, "len": 1.8, "rot": e.ang})
	if e.d.spd >= 3.0 and randf() < .5:
		var side := 1.0 if randf() < .5 else -1.0
		S.parts.append({"k": "smoke", "x": e.x + ca * e.r * .7 - sa * side * e.r * .4, "y": e.y + sa * e.r * .7 + ca * side * e.r * .4, "vx": -sa * side * 18, "vy": ca * side * 18,
			"life": .4, "max": .4, "s": 2.2, "c": Color8(236, 242, 246), "h0": WATER_Y + .05})

## A destroyed ship does not vanish: it lists, settles and goes under in a ring of foam. False once it is gone.
func _anim_sink(r: Dictionary, t: float) -> bool:
	var e: Ent = r.u
	if e.alive or e.d.air or not (S.mob(e) == 1 or S.mob(e) == 3) or not _afloat(e): return false
	if not r.has("sink_t"):
		if not r.n.visible: return false
		r.sink_t = t; r.y0 = r.n.position.y; r.tilt = Vector2(randf() - .5, randf() - .5).normalized() * .7
		r.sel.visible = false
	var age: float = t - r.sink_t
	if age >= SINK_T: return false
	var k: float = age / SINK_T
	r.n.position.y = r.y0 - (k * k) * (.35 + e.r / T * 1.3)
	r.n.rotation = Vector3(r.tilt.x * k, r.n.rotation.y, r.tilt.y * k)
	if frame_no % 4 == 0:
		S.parts.append({"k": "foam", "x": e.x + (randf() - .5) * e.r, "y": e.y + (randf() - .5) * e.r, "life": 1.4, "max": 1.4, "s": e.r * (.6 + k * .5)})
	if frame_no % 6 == 0 and k < .7:
		S.parts.append({"k": "smoke", "x": e.x, "y": e.y, "vx": (randf() - .5) * 10, "vy": (randf() - .5) * 10, "life": 1.2, "max": 1.2, "s": 5.0, "c": Color8(60, 56, 52), "h0": WATER_Y + .3})
	return true

# ---------------- building life: assemble, dismantle, collapse ----------------
const BUILD_T := 2.2
const DROP_T := 1.1
const SELL_T := 1.8
const DIE_T := 1.6

func _prep_life(e: Ent, r: Dictionary) -> void:
	var inv: Transform3D = (r.n as Node3D).global_transform.affine_inverse()
	var top := .2; var meshes: Array = []
	for mi in r.n.find_children("*", "MeshInstance3D", true, false):
		if r.sel.is_ancestor_of(mi): continue
		meshes.append(mi)
		var bb: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		top = max(top, bb.end.y)
	r.top = top; r.meshes = meshes
	r.scaf = Models.scaffold(e.w, e.h, top); r.scaf.visible = false; r.n.add_child(r.scaf)

func _cut_on(r: Dictionary) -> void:
	if not r.has("cutm"): r.cutm = Models.cut_material()
	r.cutm.set_shader_parameter("fog_on", Models.material.get_shader_parameter("fog_on"))
	for mi in r.meshes: mi.material_override = r.cutm

func _cut_off(r: Dictionary) -> void:
	for mi in r.meshes: mi.material_override = null
	r.scaf.visible = false; r.anim = ""

func _life_sparks(e: Ent, r: Dictionary, hgt: float) -> void:
	var gy: float = r.n.position.y
	for i in 3:
		if randf() > .55: continue
		var edge := randf() < .5
		var x: float = e.tx * T + ((0.0 if randf() < .5 else e.w * T) if edge else randf() * e.w * T)
		var y: float = e.ty * T + (randf() * e.h * T if edge else (0.0 if randf() < .5 else e.h * T))
		S.parts.append({"k": "spark", "x": x, "y": y, "vx": (randf() - .5) * 50, "vy": (randf() - .5) * 50, "life": .25 + randf() * .2, "max": .45,
			"c": Color("fff3c0") if randf() < .6 else Color("ffb648"), "s": 1.4, "h0": gy + hgt})

func _dust(e: Ent, n: int, c := Color8(196, 184, 156)) -> void:
	var R: float = max(e.w, e.h) * T * .55
	for i in n:
		var a := TAU * i / n
		S.parts.append({"k": "smoke", "x": e.x + cos(a) * R, "y": e.y + sin(a) * R, "vx": cos(a) * 34, "vy": sin(a) * 34, "life": .7, "max": .7, "s": 3.5, "c": c})

func _anim_build(e: Ent, r: Dictionary, t: float) -> void:
	var age: float = t - e.born
	if D.rule(S.fac_of(e.team), "place") == "signal":
		# a Vanguard prefab comes down from the sky and thumps into place
		if e.born < -5 or age >= DROP_T:
			if r.get("anim", "") == "drop":
				r.n.position.y = (D.SEA_Y if e.d.sea else S.h_at(e.x, e.y)); r.anim = ""; _dust(e, 14)
			return
		r.anim = "drop"
		r.n.position.y = (D.SEA_Y if e.d.sea else S.h_at(e.x, e.y)) + pow(1.0 - clamp(age / DROP_T, 0.0, 1.0), 2.0) * 7.0
		return
	if e.born < -5 or age >= BUILD_T:
		if r.get("anim", "") == "build": _cut_off(r)
		return
	if not r.has("top"): _prep_life(e, r)
	if r.get("anim", "") != "build": _cut_on(r); r.anim = "build"
	var p: float = clamp(age / BUILD_T, 0.0, 1.0)
	var gy: float = r.n.position.y
	var rise: float = 1.0 - pow(1.0 - p, 1.6)
	r.cutm.set_shader_parameter("cut_y", gy - 1.0 if age < 0 else gy + (r.top + .08) * rise)
	r.scaf.visible = age >= 0
	r.scaf.scale = Vector3(1, max(.001, clamp(age / .25, 0.0, 1.0) * clamp((BUILD_T - age) / .35, 0.0, 1.0)), 1)
	if age >= 0 and not r.get("dusted", false):
		r.dusted = true; _dust(e, 12)
	if age > 0 and frame_no % 2 == 0: _life_sparks(e, r, r.top * rise)

const UPG_REVEAL := 1.4

## Upgrades: scaffold and welding sparks round the building while it is upgraded, then the new model rises out of the
## old one (the cut seam sweeps up from half height).
func _anim_upgrade(e: Ent, r: Dictionary, t: float) -> void:
	var anim: String = r.get("anim", "")
	if anim == "build": return
	var age: float = t - e.up_t
	if e.lv > 1 and age < UPG_REVEAL:
		if not r.has("top"): _prep_life(e, r)
		if anim != "upg":
			_cut_on(r); r.anim = "upg"; _dust(e, 10, Color8(240, 200, 120))
		var p: float = clamp(age / UPG_REVEAL, 0.0, 1.0); var gy: float = r.n.position.y
		var k: float = 1.0 - pow(1.0 - p, 2.0)
		r.cutm.set_shader_parameter("cut_y", gy + (r.top + .08) * (.45 + .55 * k))
		r.scaf.visible = true; r.scaf.scale = Vector3(1, max(.001, clamp((UPG_REVEAL - age) / .4, 0.0, 1.0)), 1)
		if frame_no % 2 == 0: _life_sparks(e, r, r.top * (.45 + .55 * k))
		return
	if anim == "upg": _cut_off(r)
	if e.upg >= 0:
		if not r.has("top"): _prep_life(e, r)
		r.scaf.visible = true; r.scaf.scale = Vector3.ONE
		if frame_no % 4 == 0 and on_screen(e.x, e.y, 80): _life_sparks(e, r, r.top * (.3 + .6 * fmod(t * .7 + e.id * .13, 1.0)))
	elif r.has("scaf") and anim == "": r.scaf.visible = false

func _anim_end(r: Dictionary, t: float) -> bool:
	var e: Ent = r.e
	if not r.has("top"): _prep_life(e, r)
	var age: float = t - e.end_t
	r.sel.visible = false
	if e.end_kind == "sell":
		if age >= SELL_T: return false
		if r.get("anim", "") != "sell":
			_cut_on(r); r.anim = "sell"; _dust(e, 8, Color8(170, 160, 140))
		var p: float = age / SELL_T; var gy: float = r.n.position.y
		var down: float = clamp((p - .12) / .8, 0.0, 1.0)
		r.cutm.set_shader_parameter("cut_y", gy + (r.top + .08) * (1.0 - down * down * (3 - 2 * down)) - .02)
		r.scaf.visible = true
		r.scaf.scale = Vector3(1, max(.001, clamp(age / .2, 0.0, 1.0) * clamp((SELL_T - age) / .3, 0.0, 1.0)), 1)
		if frame_no % 2 == 0: _life_sparks(e, r, r.top * (1.0 - down))
		return true
	if age >= DIE_T: return false
	if not r.has("tilt"): r.tilt = Vector2(randf() - .5, randf() - .5) * .35
	var k: float = pow(age / DIE_T, 2)
	r.body.position.y = -r.top * .85 * k
	r.body.rotation = Vector3(r.tilt.x * k, 0, r.tilt.y * k)
	if frame_no % 3 == 0:
		S.parts.append({"k": "smoke", "x": e.tx * T + randf() * e.w * T, "y": e.ty * T + randf() * e.h * T, "vx": (randf() - .5) * 16, "vy": (randf() - .5) * 16,
			"life": 1.4, "max": 1.4, "s": 7.0, "c": Color8(60, 54, 48)})
	return true

## Idle life on a finished building: fans, lights, flag, crane, door, conveyor, smoke and steam, repair sparks.
func _bld_idle(e: Ent, r: Dictionary, t: float) -> void:
	if r.has("fan"):
		for f in r.fan: f.rotation.y = t * 9 + e.id
	var idle: bool = r.get("anim", "") == ""
	if r.has("lt"):
		for i in r.lt.size(): r.lt[i].visible = sin(t * 3.2 + i * PI + e.id) > -.2
	if r.has("flag"): r.flag.rotation.y = sin(t * 2.3 + e.id) * .35
	if r.has("sock"): r.sock.rotation.y = .6 + sin(t * 1.3 + e.id) * .4
	if r.has("holo"):
		r.holo.rotation.y = t * 1.4; r.holo.position.y = 1.15 + sin(t * 2) * .05
	if r.has("rune"): r.rune.rotation.y = -t * .5
	if r.has("trolley"): r.trolley.position.x = sin(t * .45 + e.id) * .75
	var unloading: bool = e.d.get("dock", false) and t - e.unload_t < .3
	if r.has("bl"):
		for i in r.bl.size():
			var q: float = fmod(t * 1.3 + i / 3.0, 1.0)
			r.bl[i].visible = unloading
			r.bl[i].position = Vector3(0, .3 + q * .38, .85 - q * .8)
	if r.has("door"):
		var dt: float = t - e.out_t
		var o: float = clamp(min(dt / .3, (2.2 - dt) / .4), 0.0, 1.0)
		r.door.position.y = .41 + o * .3; r.door.scale.y = max(.05, 1 - o * .9)
		for k in ["dl0", "dl1"]:
			if r.has(k): r[k].visible = sin(t * 14) > 0 if o > 0 else true
	if not idle: return
	if frame_no % 14 == e.id % 14 and on_screen(e.x, e.y, 120):
		var gy: float = r.n.position.y; var ox: float = r.n.position.x * T; var oz: float = r.n.position.z * T
		for v in r.steam:
			S.parts.append({"k": "smoke", "x": ox + v.x * T, "y": oz + v.z * T, "vx": 4.0, "vy": -2.0, "life": 1.4, "max": 1.4, "s": 3.2, "c": Color8(215, 222, 226), "h0": gy + v.y})
		if not e.d.get("dock", false) or unloading or randf() < .4:
			for v in r.stacks:
				S.parts.append({"k": "smoke", "x": ox + v.x * T, "y": oz + v.z * T, "vx": 5.0, "vy": -3.0, "life": 1.3, "max": 1.3, "s": 3.0, "c": Color8(105, 100, 94), "h0": gy + v.y})
	if e.type == "repair" and e.busy and r.has("arm") and frame_no % 2 == 0:
		var gy: float = r.n.position.y
		S.parts.append({"k": "spark", "x": (r.n.position.x + r.arm.position.x) * T, "y": (r.n.position.z + .07) * T, "vx": (randf() - .5) * 70, "vy": (randf() - .5) * 70,
			"life": .3, "max": .3, "c": Color("fff6c8") if randf() < .5 else Color("7fe0ff"), "s": 1.4, "h0": gy + .62})

# ---------------- particles & projectiles ----------------
func _top_at(x: float, y: float) -> float:
	var tx := int(x / T); var ty := int(y / T)
	if not Sim.inb(tx, ty): return .15
	var id: int = S.bmap[ty * Sim.MW + tx]
	if id and S.by_id.has(id): return D.BH[S.by_id[id].type] * .8
	return S.h_at(x, y) + .15

func draw_parts() -> void:
	var tm := tracer_mesh
	tm.clear_surfaces()
	var lines := 0
	var vr := view_rect().grow(120)
	tm.surface_begin(Mesh.PRIMITIVE_LINES)
	for p in S.parts:
		var f: float = p.life / p.max; var X: float = p.x / T; var Z: float = p.y / T
		var k: String = p.k
		if k != "tracer" and k != "ring" and k != "body" and k != "heal":
			var sp := w2s(p.x, p.y, .2)
			if sp.z < 0 or not vr.has_point(Vector2(sp.x, sp.y)): continue
		if not p.has("h0"): p.h0 = _top_at(p.x, p.y) if (k == "smoke" or k == "spark") else S.h_at(p.x, p.y)
		var h0: float = p.h0
		match k:
			"gem":
				var q: float = 1.0 - f; var gx: float = lerpf(p.x, p.bx, q); var gz: float = lerpf(p.y, p.by, q)
				var hh: float = lerpf(p.ah, p.bh, q) + sin(q * PI) * .35; var s: float = p.s * (1.0 if q < .85 else (1.0 - q) / .15)
				_put(batches.gem, gx / T, hh, gz / T, s, s * 1.6, s, 0, q * 9, 0)
			"smoke":
				var s: float = p.s / T * (1.8 - f) * 1.3; var c: Color = p.c * (.7 + f * .5)
				_put(batches.smoke, X, h0 + (1 - f) * (.5 + p.s * .08), Z, s, s * .8, s, p.life, p.life * 2, 0, c.srgb_to_linear())
			"spark":
				var s: float = p.s / T * 1.6
				_put(batches.spark, X, h0 + sin((1 - f) * PI) * .35, Z, s, s, s, 0, 0, 0, p.c)
			"flash":
				var s: float = p.s / T * (1.4 - f * .5) * 1.3 * sqrt(f)
				_put(batches.flash, X, h0 + .3, Z, s, s, s)
			"ring":
				var s := (4 + 14 * (1 - f)) / T * 1.3; var c: Color = p.c; c = Color(c.r * f, c.g * f, c.b * f)
				_put(batches.ring, X, S.h_at(p.x, p.y) + .05, Z, s, 1, s, 0, 0, 0, c)
			"body":
				var s: float = min(1.0, f * 3)
				_put(batches.body, X, h0 + .03, Z, .15 * s, 1, .09 * s, 0, p.rot, 0, p.c)
			"debris":
				_put(batches.debris, X, p.h + S.h_at(p.x, p.y), Z, p.s, p.s * .7, p.s, p.life * p.r0, p.life * 3, 0, Color(.2, .19, .18).srgb_to_linear())
			"heal":
				var y := h0 + .55 + (1 - f) * .4
				_put(batches.heal, X, y, Z, .03 * f, .12 * f, .03 * f); _put(batches.heal, X, y, Z, .12 * f, .03 * f, .03 * f)
			"tracer":
				if lines >= 400: continue
				var ha: float = p.ha; var hb: float = p.hb
				var c := Color(f * .45, f, f * .6) if p.c == 2 else Color(f, f * .92, f * (.9 if p.c else .6))
				tm.surface_set_color(c); tm.surface_add_vertex(Vector3(X, ha, Z))
				tm.surface_set_color(c); tm.surface_add_vertex(Vector3(p.x2 / T, hb, p.y2 / T)); lines += 1
			"arc":
				var ax := X; var ay: float = p.ha if p.ha != null else h0 + .5; var az := Z
				var bx: float = p.x2 / T; var by := S.h_at(p.x2, p.y2) + .3; var bz: float = p.y2 / T
				var R := RandomNumberGenerator.new(); R.seed = int(p.seed * 1000) + int(S.time * 20)
				var N := 6
				for q in range(1, N + 1):
					if lines >= 400: break
					var j := .18 if q < N else 0.0; var dv := float(N - q + 1)
					var nx := ax + (bx - ax) / dv + (R.randf() - .5) * j; var ny := ay + (by - ay) / dv + (R.randf() - .5) * j; var nz := az + (bz - az) / dv + (R.randf() - .5) * j
					var c := Color(f * .8, f * .6, f)
					tm.surface_set_color(c); tm.surface_add_vertex(Vector3(ax, ay, az)); tm.surface_set_color(c); tm.surface_add_vertex(Vector3(nx, ny, nz))
					lines += 1; ax = nx; ay = ny; az = nz
				_put(batches.flash, bx, by, bz, .12 * f, .12 * f, .12 * f)
			"flame":
				var s: float = p.s / T * (1.6 - f) * 1.2
				_put(batches.flame, X, h0 + .2 + (1 - f) * .25, Z, s, s, s, 0, 0, 0, Color(1, .35 + f * .45, .08 * f))
			"missile":
				var y: float = p.h + S.h_at(p.x, p.y)
				_put(batches.missile, X, y, Z, .06, .35, .06); _put(batches.flame, X, y + .3, Z, .08, .12, .08, 0, 0, 0, Color(1, .6, .2))
			"rift":
				var kk: float = p.f; var s := 3.4 * (1 - kk * .85) + .1; var gh := S.h_at(p.x, p.y)
				var gr: bool = p.get("g", false)
				_put(batches.rift, X, gh + .1 + kk * .5, Z, s, 1, s, 0, S.time * 3, 0, Color(.3 * f, f, .45 * f) if gr else Color(.6 * f, .4 * f, f))
				_put(batches.rift, X, gh + .3 + kk * 1.2, Z, s * .6, 1, s * .6, 0, -S.time * 4, 0, Color(.55 * f, f, .6 * f) if gr else Color(.8 * f, .5 * f, f))
			"foam":
				# a flat ring of foam on the water that spreads and fades (wakes, splashes, sinking ships)
				var s: float = p.s / T * (.6 + (1 - f) * .9); var c := Color(.5 * f, .55 * f, .58 * f)
				_put(batches.foam, X, WATER_Y + .08, Z, s * p.get("len", 1.0), 1, s, 0, -p.get("rot", 0.0), 0, c)
			"aura":
				var s: float = p.R / T * (.35 + .65 * (1 - f)); var c := Color(.12 * f, .5 * f, .22 * f)
				_put(batches.rift, X, S.h_at(p.x, p.y) + .06, Z, s, 1, s, 0, 0, 0, c)
	if lines == 0:
		tm.surface_set_color(Color(0, 0, 0)); tm.surface_add_vertex(Vector3.ZERO); tm.surface_add_vertex(Vector3.ZERO)
	tm.surface_end()
	for e in S.ents:
		if not e.alive or e.kind != "u" or not e.d.air or (e.team != 0 and not S.visible_to_player(e)): continue
		var s: float = e.r / T * 1.3
		_put(batches.shadow, e.x / T, S.h_at(e.x, e.y) + .03, e.y / T, s, 1, s)
	for p in S.proj:
		var X: float = p.x / T; var Z: float = p.y / T
		if p.w == "bomb":
			_put(batches.bomb, X, p.h, Z, .07, .07, .14, 0, -p.ang, 0)
		elif p.w == "geode":
			_put(batches.shard, X, p.h, Z, .09, .12, .09, p.h * 3, 0, 0)
		elif p.w == "spine":
			_put(batches.shard, X, p.h, Z, .2, .03, .03, 0, -p.ang, 0)
		elif p.w == "shell" or p.w == "arty" or p.w == "flak":
			var s := .07 if p.w == "arty" else .045
			_put(batches.shell, X, p.h, Z, s, s, s)
		else:
			_put(batches.rocket, X, p.h, Z, .16, .035, .035, 0, -p.ang, 0)
	# shard fields: crystals rise fast, then sink as the field runs out
	for fl in S.fields:
		var tx := int(fl.x / T); var ty := int(fl.y / T)
		if not Sim.inb(tx, ty) or S.vis[ty * Sim.MW + tx] == 0: continue
		var age: float = fl.max - fl.life
		var g: float = clamp(age / .3, 0.0, 1.0) * clamp(fl.life / 1.5, 0.0, 1.0)
		var n := int(fl.r / T * 9)
		for i in n:
			var a: float = fl.seed + i * 2.39996; var rr: float = fl.r * sqrt((i + .5) / n) * .9
			var x: float = fl.x + cos(a) * rr; var y: float = fl.y + sin(a) * rr
			var hh: float = (.13 + .12 * fmod(i * .618, 1.0)) * g
			if hh < .005: continue
			_put(batches.field, x / T, S.h_at(x, y) + hh * .7, y / T, hh * .5, hh, hh * .5, sin(a) * .35, a, cos(a) * .35, Color(.9 if i % 3 else .55, 1, .9 if i % 3 else .6))
	for k in batches: _flush(batches[k])

# ---------------- ghost, rally, formation preview ----------------
func upd_ghost(placing) -> void:
	if placing == null:
		if ghost: ghost.visible = false
		_flush(ghost_tiles); return
	if ghost == null or ghost_type != placing.type:
		if ghost: ghost.queue_free()
		ghost = Models.get_model("b", placing.type, 0, S.teams[0].fac); ghost_type = placing.type
		for c in ghost.find_children("*", "MeshInstance3D", true, false):
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s := ghost.find_child("sel", true, false)
		if s: s.queue_free()
		add_child(ghost)
	var d: Dictionary = D.BLD[placing.type]
	var ok := S.can_place(0, placing.type, placing.tx, placing.ty, false)
	ghost.visible = true; ghost.position = Vector3(placing.tx + d.w / 2.0, (D.SEA_Y if d.sea else .02), placing.ty + d.h / 2.0)
	for c in ghost.find_children("*", "MeshInstance3D", true, false): c.material_override = Models.ghost_ok if ok else Models.ghost_bad
	var okc := Color("7fd68e"); var bad := Color("ff5a52")
	for y in range(placing.ty, placing.ty + d.h):
		for x in range(placing.tx, placing.tx + d.w):
			var tok: bool = (S.inb(x, y) and S.wet(y * Sim.MW + x) and S.vis[y * Sim.MW + x] != 0 and S.bmap[y * Sim.MW + x] == 0) if d.sea else S.tile_ok(x, y)
			_put(ghost_tiles, x + .5, max(S.h_at(x * T + 16, y * T + 16), D.SEA_Y + .04) + .06, y + .5, 1, 1, 1, 0, 0, 0, okc if (tok and ok) else bad)
	_flush(ghost_tiles)

func upd_rally() -> void:
	var b: Ent = S.sel[0] if (S.sel.size() == 1 and S.sel[0].kind == "b") else null
	rally_mesh.clear_surfaces()
	if b == null or b.rally == null:
		rally.visible = false; return
	rally.visible = true
	var a := Vector3(b.x / T, D.BH[b.type] * .6, b.y / T); var e := Vector3(b.rally.x / T, S.h_at(b.rally.x, b.rally.y) + .1, b.rally.y / T)
	rally_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var L := a.distance_to(e); var n := int(L / .55)
	for i in n:
		rally_mesh.surface_add_vertex(a.lerp(e, i / float(n))); rally_mesh.surface_add_vertex(a.lerp(e, (i + .55) / float(n)))
	if n == 0: rally_mesh.surface_add_vertex(a); rally_mesh.surface_add_vertex(e)
	rally_mesh.surface_end()
	rally.position = Vector3(b.rally.x / T, S.h_at(b.rally.x, b.rally.y), b.rally.y / T)

## Formation drag preview: one marker per planned slot plus an arrow of markers along the facing.
func upd_preview(slots: Array, from, to) -> void:
	var c := Color("7fd68e")
	for sl in slots:
		_put(preview, sl.x + .5, S.h_at(sl.x * T + 16, sl.y * T + 16) + .05, sl.y + .5, .18, 1, .18, 0, 0, 0, c)
	if from != null and to != null:
		var a: Vector2 = from; var b: Vector2 = to; var L := a.distance_to(b) / T
		var n := int(L / .35)
		for i in n + 1:
			var p := a.lerp(b, i / float(max(1, n)))
			_put(preview, p.x / T, S.h_at(p.x, p.y) + .07, p.y / T, .07, 1, .07, 0, 0, 0, Color("f0b93f"))
	_flush(preview)

## Wrecks left by destroyed vehicles: the unit's own model, charred and slumped, smoking while it can still be revived.
func sync_wrecks() -> void:
	if burnt_mat == null:
		burnt_mat = StandardMaterial3D.new(); burnt_mat.vertex_color_use_as_albedo = true
		burnt_mat.albedo_color = Color(.34, .31, .29); burnt_mat.roughness = 1.0
	var live := {}
	for w in S.wrecks:
		live[w.id] = true
		var n: Node3D = wrecks_n.get(w.id)
		if n == null:
			n = Models.get_model("u", w.type, w.team, S.teams[w.team].fac)
			for k in ["sel", "flash"]:
				var c := n.find_child(k, true, false)
				if c: c.visible = false
			for mi in n.find_children("*", "MeshInstance3D", true, false): mi.material_override = burnt_mat
			n.position = Vector3(w.x / T, S.h_at(w.x, w.y) - .03, w.y / T)
			n.rotation = Vector3(.08, -w.ang, -.1); n.scale = Vector3(1, .8, 1)
			ents_root.add_child(n); wrecks_n[w.id] = n
		n.visible = S.vis[S.t_idx(w)] == 2
		if n.visible and w.intact >= D.WRECK.revive and frame_no % 9 == w.id % 9:
			S.parts.append({"k": "smoke", "x": w.x + randf() * 6 - 3, "y": w.y + randf() * 6 - 3, "vx": 3.0, "vy": -3.0, "life": 1.6, "max": 1.6, "s": 3.4, "c": Color8(70, 66, 62), "h0": S.h_at(w.x, w.y) + .25})
	for id in wrecks_n.keys():
		if not live.has(id): wrecks_n[id].queue_free(); wrecks_n.erase(id)

## Radar: the units become icons (main.gd draws them), and trees and shadows go too, which makes the whole-map view
## cheaper to draw than normal play.
func _radar_look(on: bool) -> void:
	if on == radar_on: return
	radar_on = on
	ents_root.visible = not on
	for k in ["trunk", "crown", "rk", "bu"]:
		if decor.has(k): decor[k].visible = not on
	sun.shadow_enabled = not on and GFX.level >= GFX.MEDIUM

## Hit feedback (2026-12-02 review: fights lacked a sense of impact): a unit or building that is hit glows white for an
## instant (an additive overlay on its meshes, only while it shows).
const HIT_FLASH := 0.09
static var _hit_mats := {}
static func hit_mat(a: float) -> ShaderMaterial:
	if not _hit_mats.has(a):
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;\nuniform float a = 0.5;\nvoid fragment() { ALBEDO = vec3(1.0, 0.93, 0.8) * a; }\n"
		var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("a", a)
		_hit_mats[a] = m
	return _hit_mats[a]

func _hit_flash(e: Ent, r: Dictionary) -> void:
	var on: bool = S.time - e.hurt_t < HIT_FLASH and S.time >= e.hurt_t
	if on == r.get("hf", false): return
	r.hf = on
	if not r.has("hm"):
		r.hm = r.n.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return not r.sel.is_ancestor_of(mi) and (not r.has("flash") or not r.flash.is_ancestor_of(mi)))
	var m: Material = (hit_mat(0.22 if e.kind == "b" else 0.55)) if on else null
	for mi in r.hm:
		if is_instance_valid(mi): (mi as GeometryInstance3D).material_overlay = m

## A camera jolt (0..1), kept for the strongest blast of the moment.
func kick(k: float) -> void:
	if cine != null or radar_on: return
	shake = maxf(shake, k)

func render(dt: float, placing, preview_slots: Array, pv_from, pv_to) -> void:
	shake = move_toward(shake, 0.0, dt * 3.5)
	update_cam()
	if S == null: return
	_radar_look(radar_k() >= 0.6)
	sync_ents(S.time); sync_wrecks(); draw_parts(); upd_marks(); upd_ghost(placing); upd_rally(); upd_preview(preview_slots, pv_from, pv_to)
	ore_t -= dt
	if ore_t <= 0: ore_t = .3; upd_ore()
