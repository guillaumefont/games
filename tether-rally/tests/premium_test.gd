extends SceneTree
# Premium low-poly look (scripts/premium.gd, preview branch):
# - every world's palette replaces only colours, and keeps every key the world already had
# - gradient() lightens a prop towards its top and keeps the glow alpha
# - pines and boulders are shaded with gradients (many distinct vertex colours, not flat fills),
#   snow sits on the upper faces and green below
# - props stay cheap: a pine under 600 triangles, a boulder under 120, a fallen tree under 160
# - fallen trunks are rare: at most one for every 15 standing trees (Guillaume: "much more trees
#   than fallen trunks"), and bridges in the snow are grey like its road
# - the snow road is grey with a slight blue tint, not the old periwinkle ("too blue", then
#   "slightly bluish")
const Themes = preload("res://scripts/themes.gd")
const Premium = preload("res://scripts/premium.gd")
const WorldView = preload("res://scripts/world_view.gd")
const TrackData = preload("res://scripts/track.gd")
const Defs = preload("res://scripts/track_defs.gd")

var bad := 0

func fail(msg: String) -> void:
	bad += 1
	printerr(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	for w in Themes.ORDER:
		var base := Themes.get_theme(w)
		var t := Premium.restyle(w, base)
		for k in base:
			if not t.has(k):
				fail("premium %s drops the key %s" % [w, k])
		if t["road"] == base["road"] or not t.has("rim"):
			fail("premium %s is not tuned" % w)
	var th := Premium.restyle("snow", Themes.get_theme("snow"))
	var rd: Color = th["road"]
	# a slight blue tint (Guillaume, 2026-11-23), never the old periwinkle (#4d5d82: +0.21)
	if rd.b - rd.r > 0.15 or rd.b - rd.r < 0.03:
		fail("snow road should be grey with a slight blue tint (%s)" % rd.to_html(false))
	# sand and rock (Guillaume, 2026-11-23): houses stand out from the ground, palms are
	# fronds on a curved trunk (not a ball on a stick), all within a phone budget
	for w in ["sand", "rock"]:
		var pt := Premium.restyle(w, Themes.get_theme(w))
		var g: Color = pt["ground"]
		var house: Color = pt["hut_roof"] if w == "rock" else pt["wall"]
		var dist := Vector3(house.r - g.r, house.g - g.g, house.b - g.b).length()
		if dist < 0.15:
			fail("%s houses blend into the ground (%s on %s)" % [w, house.to_html(false), g.to_html(false)])
	var st := Premium.restyle("sand", Themes.get_theme("sand"))
	var palm := Premium.palm(220.0, st, 5)
	var pv: PackedVector3Array = palm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var reach := 0.0
	for v in pv:
		reach = maxf(reach, Vector2(v.x, v.z).length())
	print("palm: %d triangles, crown reach %.2f" % [pv.size() / 3, reach])
	if pv.size() / 3 > 260:
		fail("palm: %d triangles (budget 260)" % (pv.size() / 3))
	if reach < 0.6:
		fail("palm: fronds too short (%.2f)" % reach)
	var adobe := WorldView._adobe_mesh(st["wall"], st["hut_roof"])
	if adobe.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3 > 160:
		fail("adobe house over its triangle budget")
	# the other worlds' props get gradients: the top of a gradient prop is lighter than its foot
	var flat := ArrayMesh.new()
	var tri := []
	tri.resize(Mesh.ARRAY_MAX)
	tri[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)])
	tri[Mesh.ARRAY_COLOR] = PackedColorArray([Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5, 0.5)])
	flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tri)
	var gc: PackedColorArray = Premium.gradient(flat, 100.0).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	if gc[2].r <= gc[0].r:
		fail("gradient: the top is not lighter than the foot")
	if absf(gc[2].a - 0.5) > 0.01:
		fail("gradient: lost the window glow alpha")
	for case in [["pine", Premium.pine(5, 230.0, 58.0, th, 23), 600], ["boulder", Premium.boulder(th, 5), 120], ["fallen tree", Premium.fallen_log(th, 7), 160]]:
		var m: ArrayMesh = case[1]
		var arr := m.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var tris := vs.size() / 3
		if tris > case[2]:
			fail("%s: %d triangles (budget %d)" % [case[0], tris, case[2]])
		var cols := {}
		for c in cs:
			cols[c.to_html(false)] = true
		if cols.size() < 12:
			fail("%s: only %d colours, reads as flat fills" % [case[0], cols.size()])
		# snow on top (the brightest of the highest vertices), none at the foot
		var top_y := -1e9; var low_y := 1e9
		for v in vs:
			top_y = maxf(top_y, v.y); low_y = minf(low_y, v.y)
		var top_lum := 0.0; var foot_lum := 0.0
		for i in vs.size():
			if vs[i].y > top_y - (top_y - low_y) * 0.08:
				top_lum = maxf(top_lum, cs[i].get_luminance())
			if vs[i].y < low_y + (top_y - low_y) * 0.05:
				foot_lum = maxf(foot_lum, cs[i].get_luminance())
		if case[0] == "fallen tree":   # lies on its side: no top or foot to compare
			print("%s: %d triangles, %d colours" % [case[0], tris, cols.size()])
			continue
		if top_lum < 0.8:
			fail("%s: no snow on top" % case[0])
		if foot_lum > 0.6:
			fail("%s: snow at the foot" % case[0])
		print("%s: %d triangles, %d colours" % [case[0], tris, cols.size()])
	var view := WorldView.new()
	root.add_child(view)
	await process_frame
	view.set_quality(2)
	var log_verts := WorldView.ao_vertex_count(Premium.fallen_log(th, 7))
	# the clean look draws its own smooth bush
	# "house roof": the gradient's tone variation was per triangle, so the two triangles of a flat
	# roof side differed and the roof showed its diagonal. One flat face, one tone.
	var hroof := Premium.gradient(WorldView._shack_mesh(Color("#8a5d3e"), Color("#b05a3c"), Color("#7a3a2a")), 110.0, 1.0, 1.0, 0.06)
	var rv: PackedVector3Array = hroof.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var rc: PackedColorArray = hroof.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var tone := {}
	for t in rv.size() / 3:
		var fn := (rv[t * 3 + 1] - rv[t * 3]).cross(rv[t * 3 + 2] - rv[t * 3]).normalized()
		var key := "%d,%d,%d,%d,%s" % [roundi(fn.x * 20.0), roundi(fn.y * 20.0), roundi(fn.z * 20.0), roundi(fn.dot(rv[t * 3]) * 200.0), rc[t * 3].to_html()[0]]
		var shade := rc[t * 3].v
		if tone.has(key) and absf(tone[key] - shade) > 0.004 and absf(rc[t * 3].h - tone[key + "h"]) < 0.01:
			fail("house roof: two triangles of one flat face have different tones (%.3f, %.3f)" % [tone[key], shade])
			break
		tone[key] = shade
		tone[key + "h"] = rc[t * 3].h
	var bush_verts := WorldView.ao_vertex_count(WorldView.cc_bush(30.0, Color.GREEN) if WorldView.proto_cc else WorldView._shrub_mesh(30.0, Color.GREEN))
	for w in ["forest", "snow"]:
		view.theme_override = w
		var tr := TrackData.new(Defs.TRACKS[0], "standard")
		for step in view.build_steps(tr):
			step.call()
		var logs := 0; var trees := 0; var bushes := 0
		for n in view.static_root.get_children():
			if n is MultiMeshInstance3D and not n.is_queued_for_deletion():
				var mm: MultiMesh = n.multimesh
				if WorldView.ao_vertex_count(mm.mesh) == log_verts:
					logs += mm.instance_count
				elif WorldView.ao_vertex_count(mm.mesh) == bush_verts:
					bushes += mm.instance_count
				elif n.material_override is ShaderMaterial and n.material_override.get_shader_parameter("sway") > 0.0:
					trees += mm.instance_count
		print("%s: %d trees, %d fallen trunks, %d bushes" % [w, trees, logs, bushes])
		if w == "forest":
			# premium forest: low bushes break up the open grass, but stay a garnish
			if bushes < 10 or bushes > trees:
				fail("forest: %d bushes for %d trees" % [bushes, trees])
			# roofs stand out from the grass instead of being green boxes
			var roof: Color = Premium.PALETTE["forest"]["roof"]
			if roof.g >= roof.r:
				fail("forest roofs are green, they blend into the grass (%s)" % roof.to_html(false))
		if logs * 15 > trees:
			fail("%s: too many fallen trunks (%d for %d trees)" % [w, logs, trees])
		if w == "snow":
			var dc: Color = view._deck_col(WorldView.COL_DECK).linear_to_srgb()
			if dc.b - dc.r > 0.15 or dc.r > dc.b:
				fail("snow bridge timber does not match the bluish-grey road (%s)" % dc.to_html(false))
	if bad == 0:
		print("premium_test: ok")
	else:
		printerr("premium_test: %d failure(s)" % bad)
	quit(1 if bad > 0 else 0)
