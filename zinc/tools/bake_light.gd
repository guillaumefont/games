extends SceneTree
## Bakes a board's playfield light into boards/light/<id>_<hash>.png (Stage._baked_light).
##   xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --path . --script tools/bake_light.gd -- [board id] [px per cm]
## Re-run it after any change to the board (the file name follows the board, so a stale map is
## simply not found and the game keeps its live shadows), then `godot --headless --path . --import`.
##
## How: the board is built as in the game, the playfield is seen from straight above by an
## orthographic camera, and every fixed part (Stage.fixed_casters) casts shadows without being
## drawn. A white playfield then shows only how much light reaches it from one direction. That is
## rendered for many directions and averaged:
##   sun: a small disc of directions round the game's sun (a soft-edged sun shadow),
##   sky: directions over the whole sky, more of them high up (cosine-weighted: ambient occlusion).
## Clear plastic ramps let part of the light through: each is baked with and without them.
## The map is light / light with nothing on the board, in the sun and sky shares of the game's
## lighting, so open playfield stays at 1 and the art keeps its tones there.

const SUN_SAMPLES := 16
const SKY_SAMPLES := 96
const SUN_SPREAD := 3.0          # degrees: the sun's disc. Guillaume, 2026-12-19: the first bake (5 deg + blur) was "too diffused"; of three options he picked this one
const SKY_MIN := 12.0             # degrees above the playfield for the lowest sky direction
const CLEAR_PASS := 0.55         # light through clear plastic
const SKY_SHARE := 0.5           # ambient (sky) part of the light on the playfield; the sun the rest
const AO_FLOOR := 0.0            # nothing darker than this
const SUN_BLUR := 0              # px: crisp sun edges
const SKY_BLUR := 3              # px: the sky light is soft anyway
const AO_STRENGTH := 0.35        # how much of the sky occlusion shows (Guillaume: "much more ambient lighting")

var id := Boards.DEFAULT
var px := 8.0
var frame := 0
var vp: SubViewport
var stage: Stage
var sun: DirectionalLight3D
var casters: Array = []
var jobs: Array = []             # [kind, direction toward the light, with clear plastic?]
var job := -1
var wait := 0
var sums := {}                   # "sun_all" ... -> PackedFloat32Array
var counts := {}
var w := 0
var h := 0


func _initialize() -> void:
	OS.set_environment("ZINC_NO_BAKE", "1")    # build the board without its old map
	OS.set_environment("ZINC_NO_MERGE", "1")   # and its parts one by one


func _build() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		id = a[0]
	if a.size() > 1:
		px = float(a[1])
	var spec := Boards.spec(id)
	if spec.is_empty():
		printerr("no board ", id)
		quit(1)
		return
	var sim := Sim.new(1, spec)
	w = int(Table.W * px)
	h = int(Table.TOP * px)
	RenderingServer.directional_shadow_atlas_set_size(8192, true)
	vp = SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	stage = Stage.new()
	vp.add_child(stage)
	stage.setup(sim)
	# only our light
	for n in stage.get_children():
		if n is DirectionalLight3D or n is WorldEnvironment:
			n.queue_free()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_opacity = 1.0
	sun.shadow_blur = 0.6
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 200.0
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = Table.TOP
	cam.near = 1.0
	cam.far = 400.0
	cam.position = Vector3(Table.W / 2.0, 200.0, -Table.TOP / 2.0)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	vp.add_child(cam)
	cam.make_current()
	# the playfield in white, lit only by the shadowed light
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, specular_disabled;
void fragment() { ALBEDO = vec3(1.0); }
void light() { DIFFUSE_LIGHT += vec3(ATTENUATION); }
"""
	var fm := ShaderMaterial.new()
	fm.shader = sh
	(stage.find_child("Playfield", false, false) as MeshInstance3D).material_override = fm
	# directions
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var game_sun := Basis.from_euler(Vector3(deg_to_rad(-62), deg_to_rad(-25), 0)).z    # toward the sun
	for clear in [false, true]:
		for i in SUN_SAMPLES:
			# a disc of directions round the sun, evenly spread (golden angle)
			var r := sqrt((i + 0.5) / SUN_SAMPLES) * deg_to_rad(SUN_SPREAD)
			var t := i * 2.39996
			var u := game_sun.cross(Vector3.UP).normalized()
			var v := u.cross(game_sun)
			var d := game_sun * cos(r) + (u * cos(t) + v * sin(t)) * sin(r)
			jobs.append(["sun", d.normalized(), clear])
		var lo := sin(deg_to_rad(SKY_MIN))
		for i in SKY_SAMPLES:
			# cosine-weighted hemisphere, stratified (Fibonacci), above SKY_MIN
			var u := (i + 0.5) / SKY_SAMPLES
			var sin_el := sqrt(lerpf(lo * lo, 1.0, u))
			var az := i * 2.39996
			var c := sqrt(1.0 - sin_el * sin_el)
			jobs.append(["sky", Vector3(c * cos(az), sin_el, c * sin(az)), clear])
	casters = stage.fixed_casters()
	# nothing else is drawn: labels, inserts, lamps and what moves
	var keep := {}
	for c in casters:
		keep[c[0]] = true
	var todo: Array = stage.get_children()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n is GeometryInstance3D and not keep.has(n) and n.name != "Playfield":
			n.visible = false
	print("bake ", id, ": ", w, "x", h, " px, ", casters.size(), " fixed parts, ", jobs.size(), " renders")


## ref: nothing casts (how much light the bare playfield gets from this direction).
func _set_pass(clear: bool, ref: bool) -> void:
	for c in casters:
		var g: GeometryInstance3D = c[0]
		g.visible = not ref and (clear or not c[1])
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


var ref_img := PackedFloat32Array()
var phase := 0                   # 0: the bare playfield, 1: with the parts


func _process(_d: float) -> bool:
	frame += 1
	if frame == 1:
		_build()
	if frame < 4:
		return false
	if wait > 0:
		wait -= 1
		if wait == 0:
			_grab()
		return false
	if phase == 0:
		job += 1
		if job >= jobs.size():
			_finish()
			return true
	var j: Array = jobs[job]
	_set_pass(j[2], phase == 0)
	var d: Vector3 = j[1]
	sun.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD), Vector3(Table.W / 2.0, 0, -Table.TOP / 2.0))
	wait = 3
	return false


func _grab() -> void:
	var j: Array = jobs[job]
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.srgb_to_linear()
	img.convert(Image.FORMAT_RF)
	var f := img.get_data().to_float32_array()
	if phase == 0:
		ref_img = f
		phase = 1
		return
	phase = 0
	var key := "%s_%s" % [j[0], "all" if j[2] else "opaque"]
	if not sums.has(key):
		var z := PackedFloat32Array()
		z.resize(f.size())
		sums[key] = z
		counts[key] = 0
	var s: PackedFloat32Array = sums[key]
	for i in f.size():
		s[i] += f[i] / ref_img[i] if ref_img[i] > 0.01 else 1.0
	sums[key] = s
	counts[key] += 1
	if job % 16 == 0:
		print("  ", job, "/", jobs.size())


func _vis(kind: String) -> PackedFloat32Array:
	var op: PackedFloat32Array = sums[kind + "_opaque"]
	var al: PackedFloat32Array = sums[kind + "_all"]
	var n := float(counts[kind + "_opaque"])
	var out := PackedFloat32Array()
	out.resize(op.size())
	for i in op.size():
		var o := op[i] / n
		var a := al[i] / n
		out[i] = clampf(o - (o - a) * (1.0 - CLEAR_PASS), 0.0, 1.0)
	return out


## A box blur along x then y, r pixels each way (twice in a row is close to a gaussian).
func _blur(src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	if r <= 0:
		return src
	var tmp := PackedFloat32Array()
	tmp.resize(src.size())
	var out := PackedFloat32Array()
	out.resize(src.size())
	for pass_ in 2:
		var a: PackedFloat32Array = src if pass_ == 0 else tmp
		var b: PackedFloat32Array = tmp if pass_ == 0 else out
		var n := w if pass_ == 0 else h
		var lines := h if pass_ == 0 else w
		for l in lines:
			for i in n:
				var sum := 0.0
				var c := 0
				for o in range(-r, r + 1):
					var q := i + o
					if q < 0 or q >= n:
						continue
					sum += a[l * w + q] if pass_ == 0 else a[q * w + l]
					c += 1
				if pass_ == 0:
					b[l * w + i] = sum / c
				else:
					b[i * w + l] = sum / c
	return out


func _finish() -> void:
	# smooth out the shadow maps' texel steps: a little on the sun's edges, more on the sky
	var s := _blur(_blur(_vis("sun"), SUN_BLUR), SUN_BLUR)
	var k := _blur(_blur(_vis("sky"), SKY_BLUR), SKY_BLUR)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var i := y * w + x
			var v := maxf(AO_FLOOR, (1.0 - SKY_SHARE) * s[i] + SKY_SHARE * (1.0 - AO_STRENGTH * (1.0 - k[i])))
			img.set_pixel(x, y, Color(v, v, v).linear_to_srgb())
	if OS.get_environment("BAKE_DEBUG") != "":
		for pair in [["sun", s], ["sky", k]]:
			var d := Image.create(w, h, false, Image.FORMAT_RGB8)
			for i in w * h:
				var v: float = pair[1][i]
				d.set_pixel(i % w, i / w, Color(v, v, v))
			d.save_png(OS.get_environment("BAKE_DEBUG") + "_" + pair[0] + ".png")
	var dir := ProjectSettings.globalize_path(Stage.LIGHT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		if f.begins_with(id + "_"):
			DirAccess.remove_absolute(dir + f)
	var path := ProjectSettings.globalize_path(Stage.light_path(Boards.spec(id)))
	img.save_png(path)
	print("wrote ", path)
	quit()
