extends SceneTree
## Pictures of the parts for the workshop cards, and the app icons. Needs a display:
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --fixed-fps 60 --script tools/thumbs.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://icons/pieces")
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ea")
	env.ambient_light_energy = 1.0
	env.background_energy_multiplier = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.light_energy = 0.7
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var shots := {"corps_petit": ["corps_petit"], "corps_moyen": ["corps_moyen"], "corps_grand": ["corps_grand"],
		"tete_casque": ["tete_casque"], "tete_antenne": ["tete_antenne"], "bras_petit": ["bras_petit_d", "avant_petit_d"],
		"bras_moyen": ["bras_moyen_d", "avant_moyen_d"], "bras_grand": ["bras_grand_d", "avant_grand_d"],
		"arme_fusil": ["fusil"], "arme_scie": ["scie", "lame"], "arme_flammes": ["flammes"], "arme_roquettes": ["roquettes"],
		"arme_pistolet": ["pistolet"], "arme_taser": ["taser"], "arme_pilon": ["pilon", "pilon_tete"], "arme_minigun": ["minigun", "minigun_canons"],
		"arme_mitraillette": ["mitraillette"], "arme_canon": ["canon"], "arme_rail": ["rail"], "arme_mega": ["mega"]}
	for k in shots:
		var n := Node3D.new()
		vp.add_child(n)
		for m in shots[k]:
			RobotView.piece(m, n, {"lame": Vector3(0, 0.32, 0.62), "minigun_canons": Vector3(0, 0.38, 0)}.get(m, Vector3.ZERO))
		n.rotation.y = -0.95 if k.begins_with("arme") else 0.5
		await snap(vp, cam, n, "res://icons/pieces/%s.png" % k, 256, 1.04 if k.begins_with("arme") or k.begins_with("tete") else {"petit": 1.5, "moyen": 1.25}.get(k.get_slice("_", 1), 1.04))
	for m in Parts.MODULES:
		var n := Node3D.new()
		vp.add_child(n)
		RobotView.piece("dos_" + m, n)
		n.rotation.y = PI - 0.6
		await snap(vp, cam, n, "res://icons/pieces/dos_%s.png" % m, 256, 1.04)
	for b in Parts.BAS:
		var v := RobotView.new()
		vp.add_child(v)
		v.setup(Parts.make("grand" if b == "jambes" else "petit", b, "antenne"))
		v.torso.free()
		v.rotation.y = 0.5
		await snap(vp, cam, v, "res://icons/pieces/bas_%s.png" % b, 256, 1.04)
	for d in Parts.DECOS:
		var v := RobotView.new()
		vp.add_child(v)
		v.setup(Parts.make("moyen", "roues", "casque", ["moyen", "moyen"], [], [d]))
		# only the decoration stays visible, on one side when it is small
		for n in v.find_children("*", "MeshInstance3D", true, false):
			if not String(n.get_meta("id", "")) in ["ailes_moyen", "cornes", "pointes_bras_moyen_d", "epauliere_moyen_d"]:
				n.mesh = null
		v.rotation.y = 0.5
		await snap(vp, cam, v, "res://icons/pieces/deco_%s.png" % d, 256, 1.04)
	var hero := Parts.make("moyen", "pattes", "antenne", ["moyen", "moyen"], ["roquettes", "minigun", "mitraillette", "scie"])
	for job in [["res://icons/fg.png", 432, 1.75], ["res://icons/solo.png", 512, 1.12]]:
		var v := RobotView.new()
		vp.add_child(v)
		v.setup(hero)
		v.rotation.y = 0.45
		await snap(vp, cam, v, job[0], job[1], job[2])
	quit()


func bounds(n: Node, to: Transform3D, pts: PackedVector3Array) -> void:
	if n is MeshInstance3D and n.mesh:
		var a: AABB = n.get_aabb()
		for i in 8:
			pts.append(to * n.global_transform * a.get_endpoint(i))
	for c in n.get_children():
		bounds(c, to, pts)


func snap(vp: SubViewport, cam: Camera3D, n: Node3D, path: String, px: int, margin: float) -> void:
	await process_frame
	cam.global_position = Vector3(0, 0, 0)
	cam.look_at(Vector3(0, -0.45, -1))
	var pts := PackedVector3Array()
	bounds(n, cam.global_transform.affine_inverse(), pts)
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * margin
	cam.global_position = cam.global_transform * Vector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z + 5.0)
	for i in 3:
		await process_frame
	var img := vp.get_texture().get_image()
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
	n.queue_free()
	await process_frame
