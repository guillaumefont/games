extends SceneTree
const Premium = preload("res://scripts/premium.gd")
# The clean look: flat colour, crisp lines and smooth, flat-paned vehicles.
#   godot --headless --path . --script tests/clean_look_test.gd
const TrackData = preload("res://scripts/track.gd")
const Defs = preload("res://scripts/track_defs.gd")
const WorldView = preload("res://scripts/world_view.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
const Themes = preload("res://scripts/themes.gd")
const UI = preload("res://scripts/ui.gd")
const Medals = preload("res://scripts/medals.gd")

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
		# "black barriers" (Guillaume, 2026-12-04: "Black barriers aren't the nicest"; he picked the
		# world colour): the walls along a raised road take the world's run-off colour, all three
		# faces light, and none of them the road's dark grey
		var rc: Array = view.rail_cols()
		var run: Color = view.th["runoff"]
		if not (rc[1] as Color).is_equal_approx(run.srgb_to_linear()):
			fail("%s: black barriers: the wall top is not the world's run-off colour" % theme)
		for c: Color in rc:
			if c.linear_to_srgb().get_luminance() < 0.5:
				fail("%s: black barriers: a wall face is dark (%s)" % [theme, c.linear_to_srgb().to_html(false)])
		# flat neutral light: no tone curve, bloom or tint
		var env: Environment = view.env
		if env.tonemap_mode != Environment.TONE_MAPPER_LINEAR or env.glow_enabled:
			fail("%s: the clean look wants a plain tone curve and no bloom" % theme)
		if not WorldView.proto_cs and (env.ambient_light_color != Color(1, 1, 1) or view.light.light_color != Color(1, 1, 1)):
			fail("%s: the light should be neutral white" % theme)
		if not WorldView.proto_cs and view.light.shadow_blur > 0.0:
			fail("%s: shadows should have a crisp edge" % theme)
		# the circuit look (Guillaume, 2026-12-24): near-white light (nothing darker), mown grass,
		# grit on the lane, a grandstand by the start, and no kerb stripes or tyre walls ("Leave the
		# tire piles and the kerb stripes out")
		if WorldView.proto_cs:
			for c: Color in [env.ambient_light_color, view.light.light_color]:
				if minf(c.r, minf(c.g, c.b)) < 0.9:
					fail("%s: circuit look: the light is tinted too far from white (%s)" % [theme, c.to_html(false)])
			if view.cs_mown() <= 0.0:
				fail("%s: circuit look: no mown stripes in the grass" % theme)
			if float(view._road_mat().get_shader_parameter("cs")) != 1.0:
				fail("%s: circuit look: the lane has no grit" % theme)
			if view.has_method("_cs_tyre_walls"):
				fail("tyre walls are back")
			# matte paint (Guillaume, 2026-12-24, after glossy paint shipped: "I prefer matte"): no sun
			# highlight or sheen on the cars
			var pc := WorldView.cc_paint(Color.RED, Color.WHITE).shader.code
			if "SPECULAR_LIGHT" in pc or "gloss" in pc:
				fail("car paint is glossy again (wanted matte)")
			var stands := 0
			for n in view.static_root.find_children("*", "MeshInstance3D", true, false):
				if n.has_meta("grandstand") and not n.is_queued_for_deletion():
					stands += 1
					var gp := Vector2(n.global_position.x, n.global_position.z) / WorldView.U
					if float(tr.nearest_raw(gp)["d"]) < WorldView.HW + WorldView.KERB_W:
						fail("%s: circuit look: the grandstand stands on the road" % theme)
			if stands != 1:
				fail("%s: circuit look: %d grandstands by the start (want 1)" % [theme, stands])
		# the depth pass (Guillaume, 2026-12-25: "Keep the esthetics but bring in the complexity: more
		# defined car models, richer environment, baked gi"): a baked light map under the props shades the
		# ground and the lane, the relief is lit, and the open land has props in it
		if WorldView.proto_gi:
			if view._gi_occ.size() < 50:
				fail("%s: baked GI: only %d occluders" % [theme, view._gi_occ.size()])
			for m: ShaderMaterial in [view._ao_mat, view._road_mat()]:
				if m.get_shader_parameter("gi_tex") == null or float(m.get_shader_parameter("gi_on")) != 1.0:
					fail("%s: baked GI: a surface doesn't read the light map" % theme)
			var gimg: Image = view._gi_tex.get_image()
			var lo := 1.0
			for py in range(0, gimg.get_height(), 7):
				for px in range(0, gimg.get_width(), 7):
					lo = minf(lo, gimg.get_pixel(px, py).get_luminance())
			if lo > 0.97:
				fail("%s: baked GI: the light map shades nothing" % theme)
			if lo < 0.3:
				fail("%s: baked GI: the light map gets too dark (%.2f): nothing should darken the scene" % [theme, lo])
			if float(view._ao_mat.get_shader_parameter("relief")) <= 0.0:
				fail("%s: baked GI: the relief is not lit" % theme)
		# landscape detail (Guillaume, 2026-12-26, on the baked GI: "I want more landscape detail to
		# really feel it"): lighter patches in the land on both sides of the bank's edge, never darker
		# than the ground; knolls rising soon past the bank; small things in the bends near the road
		if WorldView.proto_land:
			for m: ShaderMaterial in [view._ao_mat, view._road_mat()]:
				if float(m.get_shader_parameter("land_on")) != 1.0:
					fail("%s: landscape: a ground surface has no land patches" % theme)
			var pcol: Color = view.land_patch_col(view.th["ground"])
			if pcol.get_luminance() < (view.th["ground"] as Color).get_luminance():
				fail("%s: landscape: the land patches are darker than the ground" % theme)
			var knolls := 0
			for k in view._ter.size():
				var dd: float = view._ter_d[k]
				if dd > WorldView.TER_FLAT + WorldView.KNOLL_RAMP and dd < WorldView.TER_FLAT + 60.0 + WorldView.KNOLL_RAMP and absf(view._ter[k]) > 6.0:
					knolls += 1
			if knolls < 10:
				fail("%s: landscape: the land right past the bank is flat (%d raised spots)" % [theme, knolls])
			if WorldView.proto_gi:
				var near := 0
				var clear := WorldView.HW + WorldView.KERB_W + WorldView.RAIL_W + WorldView.BANK_OUT
				for o in view._gi_occ:
					var op := Vector2((o[0] as Vector3).x, (o[0] as Vector3).z)
					var od := float(tr.nearest_raw(op)["d"])
					var by_tower := false   # the towers themselves stand by the road
					for a in tr.anchors:
						by_tower = by_tower or op.distance_to(a.pos) < 60.0
					if od < clear and float(o[1]) < 60.0 and not by_tower:
						fail("%s: landscape: a small prop sits on the road's verge (%.0f from the centre line)" % [theme, od])
						break
					if od < clear + 400.0:
						near += 1
				if near < 60:
					fail("%s: landscape: only %d props near the road" % [theme, near])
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
	# scenery: uneven faceted trees and stone stacks (cacti are smooth) in a few tones, cheap enough for a phone
	for theme in WorldView.CC_SCENERY:
		view.theme_override = theme
		view.th = Themes.get_theme(theme)
		var kit: Dictionary = view._prop_kit()
		view._cc_scenery(kit)
		for key in ["a_var", "b_var"]:
			if not kit.has(key):
				continue   # this world keeps one of its earlier props (the sand world's palm)
			var share := 0
			for v in kit[key]:
				share += int(v[1])
				var arr: Array = (v[0] as ArrayMesh).surface_get_arrays(0)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				if vs.size() / 3 > 600:
					fail("%s %s: a tree of %d triangles (budget 600)" % [theme, key, vs.size() / 3])
				# irregular, not a turned shape (Guillaume: "the blobs should not be round and
				# symmetrical but faceted at random"): flat facets, and the points of the upper
				# half sit at many different distances from the trunk
				var flat := 0
				for t in vs.size() / 3:
					if ns[t * 3].distance_to(ns[t * 3 + 1]) < 0.01 and ns[t * 3].distance_to(ns[t * 3 + 2]) < 0.01:
						flat += 1
				var top := 0.0
				for q: Vector3 in vs:
					top = maxf(top, q.y)
				var radii := {}
				for q: Vector3 in vs:
					if q.y > top * 0.5:
						radii[snappedf(Vector2(q.x, q.z).length(), 0.02)] = true
				if theme != "sand" and (flat * 10 < vs.size() / 3 * 6 or radii.size() < 4):   # mild irregularity is wanted, a turned shape is not
					fail("%s %s: the shape is too regular (%d of %d triangles are flat facets, %d distinct radii)" % [theme, key, flat, vs.size() / 3, radii.size()])
			# no two tones share a shape
			if kit[key].size() > 1 and (kit[key][0][0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == (kit[key][1][0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] and theme != "sand":
				fail("%s %s: every tone has the same shape" % [theme, key])
			if share != 100:
				fail("%s %s: colour shares add up to %d%%" % [theme, key, share])
	# leafy crowns are gem-cut (Guillaume: facets "closer to regular shapes", "not rectangular,
	# but mostly convex"): the mass is convex, so no point of it lies outside any of its facets,
	# its facets are many-sided (more corners than a box has), and two seeds give two shapes
	var shapes := []
	for seed_ in [3, 9]:
		var gst := SurfaceTool.new()
		gst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		WorldView._cc_gem(gst, Vector3.ZERO, 50.0, 0.8, Color.GREEN, rng, 16)
		var garr := gst.commit().surface_get_arrays(0)
		var gv: PackedVector3Array = garr[Mesh.ARRAY_VERTEX]
		var gn: PackedVector3Array = garr[Mesh.ARRAY_NORMAL]
		shapes.append(gv)
		var faces := {}
		var out := 0.0
		for t in gv.size() / 3:
			var fn := (gv[t * 3 + 1] - gv[t * 3]).cross(gv[t * 3 + 2] - gv[t * 3]).normalized()
			if fn.dot(gn[t * 3]) < 0.0:
				fn = -fn
			faces[gn[t * 3].snappedf(0.001)] = faces.get(gn[t * 3].snappedf(0.001), 0) + 1
			for q in gv:
				out = maxf(out, (q - gv[t * 3]).dot(fn))
		if out > 0.002:
			fail("gem crown (seed %d): not convex, a point sticks %.3f m out of a facet" % [seed_, out])
		var many := 0
		for k in faces:
			if faces[k] >= 3:   # a facet of 3+ triangles has 5+ corners
				many += 1
		if faces.size() < 12 or many * 2 < faces.size():
			fail("gem crown (seed %d): %d facets, %d of them with five or more corners" % [seed_, faces.size(), many])
	if shapes[0] == shapes[1]:
		fail("gem crown: two seeds made the same shape")
	# tether towers: few plain parts (Guillaume: "towers are ugly"), and the reel keeps one amber
	# pointer so its turning can be seen
	var reel := Node3D.new()
	view._cc_reel(reel, 21.0)
	var amber := 0
	for ch in reel.get_children():
		var mm: Material = (ch as MeshInstance3D).get_active_material(0)
		if mm is StandardMaterial3D and (mm as StandardMaterial3D).albedo_color.is_equal_approx(WorldView.COL_POST):
			amber += 1
	if reel.get_child_count() > 5 or amber != 1:
		fail("tower reel: %d parts, %d amber pointers (want at most 5 parts and one pointer)" % [reel.get_child_count(), amber])
	reel.free()
	var tw := Node3D.new()
	view._cc_tower(tw, true, 32.0, 0.0, 90.0)
	if tw.get_child_count() > 4:
		fail("tower: %d parts (want at most 4)" % tw.get_child_count())
	tw.free()
	# every vehicle: smooth shell, flat glass, within the phone budget
	for it in Cosmetics.BODIES:
		var lk := Cosmetics.look("signal", "none", "hemp", it["id"])
		var car: Node3D = view._make_car(lk["color"], false, lk)
		var st := { "tris": 0, "draws": 0, "glass": 0 }
		_walk(car, st)
		# the vehicles modelled from a brief (art/cars) get more triangles but far fewer draws
		var budget := 9000 if it["id"] in WorldView.MODELLED else 6500
		if st["tris"] > budget or st["draws"] > 40:
			fail("vehicle %s: %d triangles in %d draws (budget %d / 40)" % [it["id"], st["tris"], st["draws"], budget])
		if st["glass"] == 0 and not (it["id"] in ["buggy", "crawler"]):   # those two are open, with no screen
			fail("vehicle %s: no glass" % it["id"])
		# defined vehicles: the trucks' bodies are cut round their wheels (arches), and the pickup has a bed
		if WorldView.proto_def and it["id"] in ["pickup", "monster"]:
			var s: Array = [0.0, 9.0, 31.0, 37.0, 37.5, 33.5, 37.0, 34.5, 3.0, 33.5, 9.0]
			var ar: Array = WorldView._def_arches(s.duplicate(), [0.0], 16.0, 16.0, 18.0, 1.5)
			if float(ar[10]) <= float(s[1]) or float(ar[9]) >= float(s[5]):
				fail("defined vehicles: no wheel arch over a wheel")
		car.free()
	print("clean_look_test: ok" if bad == 0 else "clean_look_test: %d failure(s)" % bad)
	# "paper pine" (Guillaume, 2026-12-04, of a paper-craft tree: "I like this shape for the pine
	# trees"): a conifer is tiers of flat panels meeting at folds. Every panel is one flat tone and
	# each tier's hem rises and falls around the tree.
	var pine: ArrayMesh = WorldView.cc_conifer(4, 235.0, 58.0, Color("#4c8f7c"), Color("#6b4a3a"), null, 5)
	var pa := pine.surface_get_arrays(0)
	var pv: PackedVector3Array = pa[Mesh.ARRAY_VERTEX]
	var pn: PackedVector3Array = pa[Mesh.ARRAY_NORMAL]
	var pc: PackedColorArray = pa[Mesh.ARRAY_COLOR]
	var panels := {}   # plane -> colour
	var mixed := 0
	var tones := {}
	var level := 0
	for i in range(0, pv.size(), 3):
		var nn := pn[i]
		if nn.y < 0.05 or nn.y > 0.9:
			continue   # undersides, the trunk's end
		# "edge go up and down" (Guillaume, 2026-12-04: "the edge is still flat and you shade the
		# triangle, but I don't want a triangle shade. I want the edge to go up and down when going
		# around the tree"): a panel is one triangle from the tier's tip to a slanting hem edge
		var ys := [pv[i].y, pv[i + 1].y, pv[i + 2].y]
		ys.sort()
		if ys[1] - ys[0] < (ys[2] - ys[0]) * 0.08:
			level += 1
		var key := "%d,%d,%d,%d" % [roundi(nn.x * 50), roundi(nn.y * 50), roundi(nn.z * 50), roundi(nn.dot(pv[i]) * 400)]
		if panels.has(key) and not (panels[key] as Color).is_equal_approx(pc[i]):
			mixed += 1
		panels[key] = pc[i]
		tones[pc[i].to_html()] = true
	if mixed > 0:
		fail("paper pine: %d panels carry more than one tone" % mixed)
	if panels.size() < 5 * 10:
		fail("paper pine: only %d flat panels (5 tiers of 10 wanted)" % panels.size())
	# "faces to have some width" (Guillaume, 2026-12-04: "I want the faces to have some width as
	# well, now it looks empty behind"): the hem's high points keep their reach instead of pulling
	# in towards the trunk, so the lowest tier's hem is nearly as wide all the way round
	var lo := INF
	for v in pv:
		lo = minf(lo, v.y) if v.y > 235.0 * 0.05 * WorldView.U else lo
	var rmin := INF
	var rmax := 0.0
	var band := 235.0 * 0.12 * WorldView.U
	for i in pv.size():
		if pn[i].y >= 0.05 and pn[i].y <= 0.9 and pv[i].y < lo + band:
			var rad := Vector2(pv[i].x, pv[i].z).length()
			rmin = minf(rmin, rad)
			rmax = maxf(rmax, rad)
	if rmin < rmax * 0.85:
		fail("faces to have some width: the hem pulls in to %.0f%% of its reach" % (100.0 * rmin / rmax))
	if level > 0:
		fail("edge go up and down: %d panels end on a level hem" % level)
	# "shape them like so" (Guillaume, 2026-12-04: "I don't want to shade the pine trees so they look the
	# reference"): no painted pattern, a tier is one tone (5 tiers and the trunk at most)
	if tones.size() > 6:
		fail("paper pine: the panels are painted in a pattern (%d tones)" % tones.size())
	if pv.size() / 3 > 320:
		fail("paper pine: %d triangles (320 at most)" % (pv.size() / 3))

	# the artwork's facet shading never reaches the game: the scenery shader's `shade` is 0 unless
	# the art tool's ART_SHADE asks for it (the "world cards" case)
	if OS.get_environment("ART_SHADE") == "":
		var pm: ShaderMaterial = Premium.prop_mat(Color.WHITE)
		if float(pm.get_shader_parameter("shade")) != 0.0:
			fail("scenery facet shading is on in the game")
		if not pm.shader.code.contains("uniform float shade = 0.0"):
			fail("scenery shader lost its shade amount")

	# the garage stage in the clean look (the Garage case, 2026-12-06): it still had a near-black
	# post, a plinth darkened by 42% and the old trees drawn plain white
	for theme in Themes.ORDER:
		view.theme_override = theme
		view.showroom(Cosmetics.look("amber", "none", "car", ""), theme)
		for mi in _meshes(view.showroom_rig):
			var c = _colour(mi)
			if c != null and (c as Color).get_luminance() < 0.25:
				fail("%s garage: a near-black part on the stage (%s)" % [theme, (c as Color).to_html(false)])
		for mi in _meshes(view.showroom_land):
			if mi.mesh is ArrayMesh and mi.material_override == null:
				fail("%s garage: scenery drawn without its material (plain white)" % theme)
	# the race screen in the roadbook's paper (Guillaume, 2026-12-13): cream cards with ink text,
	# no dark boxes; light colours used as text on it (silver, Pivot teal, gold) are deepened
	if UI.H_PANEL.get_luminance() < 0.8 or UI.H_FG.get_luminance() > 0.2:
		fail("race screen: the HUD cards are not cream with ink text")
	for col: Color in Medals.COLORS:
		if UI.hud_ink(col).get_luminance() > 0.45:
			fail("race screen: medal colour %s unreadable on cream" % col.to_html(false))
	quit(1 if bad > 0 else 0)

func _meshes(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
	return out

# the flat colour of a plain part (a cylinder or box), null for anything else
func _colour(mi: MeshInstance3D):
	if not (mi.mesh is CylinderMesh):
		return null
	var m = mi.get_active_material(0)
	if m is StandardMaterial3D:
		return (m as StandardMaterial3D).albedo_color
	return null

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
