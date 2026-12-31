extends SceneTree
## The cars' shadows, step 1 of 2: every 3D model flattened onto the ground along many rays of light, one picture
## a ray. tools/cars/shadows.py averages them into the soft shadows the game uses, and runs this:
##   python3 tools/cars/shadows.py [id ...]
## Run it again after a change to a model (prepare_models.py), then commit cars/shadows/.
## godot --path . --rendering-method gl_compatibility --script tools/cars/shadows.gd -- <out dir> [id ...]

## Flattened along `ray` (metres on the ground per metre of height) and laid in its own cell of the sheet.
const FLATTEN := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform mat4 part;  // where this part sits on the car
uniform vec2 metres;  // a cell's
uniform ivec2 grid;
uniform float wide;  // a cell's pixels aren't square: how much to stretch it
varying vec2 off;
void vertex() {
	// INSTANCE_CUSTOM: the ray, then the middle of the cell's picture in the car's space
	vec3 w = (part * vec4(VERTEX, 1.0)).xyz;
	off = w.xz + INSTANCE_CUSTOM.xy * max(w.y, 0.0) - INSTANCE_CUSTOM.zw;
	vec2 cell = (vec2(ivec2(INSTANCE_ID % grid.x, INSTANCE_ID / grid.x)) + 0.5 - vec2(grid) * 0.5) * metres;
	VERTEX = vec3((off.x + cell.x) * wide, 0.0, off.y + cell.y);
}
void fragment() {
	if (abs(off.x) > metres.x * 0.5 || abs(off.y) > metres.y * 0.5) {
		discard;
	}
	ALBEDO = vec3(1.0);
}
"""

var vp: SubViewport
var cam: Camera3D
var flatten := Shader.new()


func _init() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	get_root().add_child(vp)
	await process_frame  # in the tree from here
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam = Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 0), Vector3.ZERO, Vector3(0, 0, -1))
	cam.current = true
	flatten.code = FLATTEN
	var args := OS.get_cmdline_user_args()
	var ids := args.slice(1)
	for k in Garage.MODELS.size():
		var id: String = Garage.MODELS[k].id
		if not View3D.LIVERY.has(id) or not (ids.is_empty() or ids.has(id)):
			continue
		var car := View3D.make_car(k, Color.WHITE)
		vp.add_child(car)
		var parts := []  # [mesh, transform]
		for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
			parts.append([mi.mesh, mi.global_transform])
		var box := CarShadow.box(car)
		car.free()
		var out := args[0] + "/" + id
		# the menus': the light at the main menu's angle, at the garage's, then the sky from all round
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for part in 3:
			var rays := []
			for n in 64 if part < 2 else 256:
				rays.append(_sun(CarShadow.menu_ray(part == 0), CarShadow.MENU_SOFT, n, 64) if part < 2 else _sky(n, 256))
			# the sky's is soft all over: half the size, more rays
			await _sheet(parts, rays, [], CarShadow.MENU_M, Vector2i(CarShadow.MENU_PX) / (1 if part < 2 else 2), 8 if part < 2 else 16, "%s_menu%d.png" % [out, part], rng)
		# the races': all the ways round the sun can be from the car's nose, then the sky
		var rays := []
		var middles := []
		for a in CarShadow.ANGLES:
			var dir := Vector2.from_angle(PI * a / (CarShadow.ANGLES - 1))
			for n in 32:
				rays.append(_sun(dir * CarShadow.THROW, CarShadow.SOFT, n, 32))
				middles.append(CarShadow.middle(box, dir))
		for n in 32 * 5:
			rays.append(_sky(n, 32 * 5))
			middles.append(Vector2.ZERO)
		await _sheet(parts, rays, middles, CarShadow.tile_m(box), Vector2i(CarShadow.TILE), 32, out + "_race.png", rng)
		print(id, " ", box)
	quit()


## Ray `n` of a round sun: `soft` metres of blur either side per metre of height.
func _sun(ray: Vector2, soft: float, n: int, of: int) -> Vector2:
	return ray + Vector2.from_angle(n * 2.39996) * soft * sqrt((n + 0.5) / of)


## Ray `n` of the whole sky, as much of each as flat ground takes in.
func _sky(n: int, of: int) -> Vector2:
	var r := sqrt((n + 0.5) / of)
	return Vector2.from_angle(n * 2.39996) * r / sqrt(1.0 - r * r)


func _sheet(parts: Array, rays: Array, middles: Array, metres: Vector2, px: Vector2i, cols: int, path: String, rng: RandomNumberGenerator) -> void:
	var rows := ceili(rays.size() / float(cols))
	vp.size = Vector2i(px.x * cols, px.y * rows)
	cam.size = metres.y * rows
	var data := PackedColorArray()
	for n in rays.size():
		# each a fraction of a pixel off, so the average has smooth edges
		var jitter := Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * metres / Vector2(px)
		var m: Vector2 = (middles[n] if not middles.is_empty() else Vector2.ZERO) + jitter
		data.append(Color(rays[n].x, rays[n].y, m.x, m.y))
	var made := []
	for p in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = p[0]
		mm.instance_count = rays.size()
		for n in rays.size():
			mm.set_instance_transform(n, Transform3D.IDENTITY)
			mm.set_instance_custom_data(n, data[n])
		var mat := ShaderMaterial.new()
		mat.shader = flatten
		mat.set_shader_parameter("part", Projection(p[1]))
		mat.set_shader_parameter("metres", metres)
		mat.set_shader_parameter("grid", Vector2i(cols, rows))
		mat.set_shader_parameter("wide", Vector2(px).aspect() / metres.aspect())
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.custom_aabb = AABB(-Vector3.ONE * 1e4, Vector3.ONE * 2e4)
		vp.add_child(mi)
		made.append(mi)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_L8)
	img.save_png(path)
	for mi in made:
		mi.free()
