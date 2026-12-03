extends SceneTree
# The clean look: flat colour, crisp lines and smooth, flat-paned vehicles.
#   godot --headless --path . --script tests/clean_look_test.gd
const TrackData = preload("res://scripts/track.gd")
const Defs = preload("res://scripts/track_defs.gd")
const WorldView = preload("res://scripts/world_view.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
const Themes = preload("res://scripts/themes.gd")

var bad := 0
func fail(m: String) -> void:
	bad += 1
	print(m)

func _initialize() -> void:
	if not WorldView.proto_cc:
		fail("the clean look should be the game's look")
	var view := WorldView.new()
	root.add_child(view)
	await process_frame
	for theme in Themes.ORDER:
		view.theme_override = theme
		var tr := TrackData.new(Defs.TRACKS[8], "standard")
		for step in view.build_steps(tr):
			step.call()
		# flat neutral light: no tone curve, bloom or tint
		var env: Environment = view.env
		if env.tonemap_mode != Environment.TONE_MAPPER_LINEAR or env.glow_enabled:
			fail("%s: the clean look wants a plain tone curve and no bloom" % theme)
		if env.ambient_light_color != Color(1, 1, 1) or view.light.light_color != Color(1, 1, 1):
			fail("%s: the light should be neutral white" % theme)
		if view.light.shadow_blur > 0.0:
			fail("%s: shadows should have a crisp edge" % theme)
		# soft palette: a run-off colour for the band beside the lane, a road darker than the land
		if not view.th.has("runoff"):
			fail("%s: no run-off colour" % theme)
		if (view.th["road"] as Color).v >= (view.th["ground"] as Color).v:
			fail("%s: the road should be darker than the land" % theme)
		# the "broken line" case: the drawn road is a curve, with no visible corner between slices
		var smp: Array = view._road_samples()
		var worst := 0.0
		for k in smp.size():
			var a: Vector2 = smp[k]["n"]
			var b: Vector2 = smp[(k + 1) % smp.size()]["n"]
			worst = maxf(worst, absf(a.angle_to(b)))
		if rad_to_deg(worst) > 4.0:
			fail("%s: the road turns %.1f degrees between two slices (corners would show)" % [theme, rad_to_deg(worst)])
		# and it stays on the driven track
		var off := 0.0
		for q in smp:
			off = maxf(off, (q["c"] as Vector2).distance_to(tr.point_at(q["s"])["pos"]))
		if off > 3.0:
			fail("%s: the drawn road strays %.1f units from the driven one" % [theme, off])
	# every vehicle: smooth shell, flat glass, within the phone budget
	for it in Cosmetics.BODIES:
		var lk := Cosmetics.look("signal", "none", "hemp", it["id"])
		var car: Node3D = view._make_car(lk["color"], false, lk)
		var st := { "tris": 0, "draws": 0, "glass": 0 }
		_walk(car, st)
		if st["tris"] > 6500 or st["draws"] > 40:
			fail("vehicle %s: %d triangles in %d draws (budget 6500 / 40)" % [it["id"], st["tris"], st["draws"]])
		if st["glass"] == 0 and not (it["id"] in ["buggy", "crawler"]):   # those two are open, with no screen
			fail("vehicle %s: no glass" % it["id"])
		car.free()
	print("clean_look_test: ok" if bad == 0 else "clean_look_test: %d failure(s)" % bad)
	quit(1 if bad > 0 else 0)

func _walk(n: Node, st: Dictionary) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			st["draws"] += 1
			var a := mi.mesh.surface_get_arrays(si)
			var idx = a[Mesh.ARRAY_INDEX]
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			st["tris"] += (idx.size() if idx != null and idx.size() > 0 else v.size()) / 3
		var m := mi.get_active_material(0) as ShaderMaterial
		if m != null and m.get_shader_parameter("body") == WorldView.CC_GLASS:
			st["glass"] += 1
	for c in n.get_children():
		_walk(c, st)
