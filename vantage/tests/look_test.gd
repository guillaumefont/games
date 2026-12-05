extends SceneTree
## The look (graphics pass): baked occlusion on the scenery (props darken towards their base,
## flat bits and open tops stay lit, soft contact shadows under what stands tall), the ground's
## liquids by world, and the vignette. Runs headless:
##   godot --headless --path . --script tests/look_test.gd

const SAVE := "user://test_look_save.json"

var fails := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


## The mean brightness of the vertices in a height band of a mesh.
func band(m: Mesh, y0: float, y1: float, want_up := false) -> float:
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var sum := 0.0
	var n := 0
	for i in vs.size():
		if vs[i].y < y0 or vs[i].y > y1:
			continue
		if want_up != (ns[i].y > 0.9) or (not want_up and ns[i].y < -0.5):
			continue   # the top face, or the walls (bottom faces left out)
		sum += cs[i].get_luminance()
		n += 1
	return sum / maxf(n, 1)


## The clean look (as Tether Rally's): flat colour under plain white light, no tone curve, bloom,
## rim, sheen or vignette; softer, paler colours; nothing that darkens the scene.
func clean_look(g: Game) -> void:
	print("clean look")
	check(Models.clean, "the clean look is the game's look (CLASSIC_LOOK=1 brings the old one back)")
	for theme in ["coast", "dunes", "city", "ice", "volcano"]:
		g.apply_theme(theme)
		check(g.env.tonemap_mode == Environment.TONE_MAPPER_LINEAR and not g.env.glow_enabled and g.env.adjustment_contrast == 1.0,
			"%s: a plain tone curve, no bloom, no extra contrast" % theme)
		check(g.env.ambient_light_color == Color(1, 1, 1) and g.sun.light_color == Color(1, 1, 1) and g.fill.light_energy == 0.0,
			"%s: plain white light, no tinted fill" % theme)
	check(not (g.get_node("vignette") as CanvasLayer).visible, "no vignette darkening the corners")
	var mt := Models.mat()
	check(not mt.rim_enabled and mt.metallic_specular == 0.0 and mt.roughness == 1.0, "models are flat shaded: no rim, no sheen")
	var c := Color8(0x3f, 0x77, 0x44)
	var sc := Models.soft(c)
	check(sc.v > c.v and sc.s < c.s and sc.s > c.s * 0.8 and absf(sc.h - c.h) < 0.01, "colours are softened: paler, a little less saturated, same hue")
	# nothing that darkens: baked model occlusion and hollows are gentler
	check(Models.CLEAN_AO < 1.0, "baked model occlusion is gentler")
	# clean lines on the land (Guillaume, 2026-12-04: "the landscape clean lines"): the ground's
	# colour bands are painted per pixel from a strip with hard steps, not blended between vertices
	for theme in ["coast", "dunes", "ice", "volcano"]:
		g.apply_theme(theme)
		check(Models.lut_on() and float(Models.ground_mat().get_shader_parameter("lut_on")) == 1.0, "%s: the ground paints its own colour bands" % theme)
		var img := Models.ground_lut().get_image()
		var blend := 0
		for x in range(1, img.get_width() - 1):
			var h := lerpf(Models.LUT_H.x, Models.LUT_H.y, (x + 0.5) / img.get_width())
			if h < 0.0:
				continue   # water keeps its depth gradient
			var a := img.get_pixel(x - 1, 0)
			var m := img.get_pixel(x, 0)
			var b := img.get_pixel(x + 1, 0)
			# a pixel between two different neighbours, unlike both, is a blend
			if not a.is_equal_approx(b) and not m.is_equal_approx(a) and not m.is_equal_approx(b):
				blend += 1
		check(blend == 0, "%s: land bands meet on a clean line (%d blended steps)" % [theme, blend])
		var land := Models.ground_chunk(g.noise, -40.0, Vector2(60, 30), 2.0, 0.0)
		var arr := land.surface_get_arrays(land.get_surface_count() - 1)
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var ok := true
		for i in cs.size():
			ok = ok and absf(cs[i].r - cs[i].b) < 0.01 and uv2[i].y > 5.0
		check(ok, "%s: the ground's vertices carry only shading and the shape height" % theme)
		# smooth curves (Guillaume, 2026-12-04: "lines are clean but too angular"): the chunk's
		# material reads its heights from a finer, cubic-smoothed map instead of across each cell
		var cm := Models.chunk_mat()
		var hm: Texture2D = cm.get_shader_parameter("hmap")
		var n: Vector2 = cm.get_shader_parameter("hmap_n")
		check(cm != Models.ground_mat() and float(cm.get_shader_parameter("hmap_on")) == 1.0 and hm != null
			and hm.get_width() == int(n.x) * Models.HMAP_UP and hm.get_height() == int(n.y) * Models.HMAP_UP,
			"%s: the chunk's edges follow smooth curves (heights upsampled %dx)" % [theme, Models.HMAP_UP])
	# canyon floors are one plain sand colour on one smooth line, with only the steep walls bare
	# (Guillaume, 2026-12-05: "restore the sand at the bottom but without the weird lumps"; before
	# that, 2026-12-04: "the lines have to go")
	for theme: String in ["coast", "dunes"]:
		g.apply_theme(theme)
		var sand := Models.ground_class([Models.FLOOR_SAND[theme], 1.0])
		var deep := 0
		var plain := 0
		for k in 30:
			var cm2 := Models.ground_chunk(g.noise, -k * 40.0, Vector2(64, 40), 2.0, 0.0)
			var a2 := cm2.surface_get_arrays(cm2.get_surface_count() - 1)
			var vv: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
			var cc: PackedColorArray = a2[Mesh.ARRAY_COLOR]
			var uu: PackedVector2Array = a2[Mesh.ARRAY_TEX_UV2]
			var nn: PackedVector3Array = a2[Mesh.ARRAY_NORMAL]
			for i in vv.size():
				if vv[i].y - Models.floor_y() < -2.0 and nn[i].y > 0.97 and (theme == "dunes" or uu[i].y - Models.LUT_OFS >= 0.0):
					deep += 1
					var cl := Models.ground_class([uu[i].y - Models.LUT_OFS, cc[i].a])
					if cl == sand:
						plain += 1
		check(deep > 100 and plain >= deep * 0.9, "%s: flat canyon floors are plain sand, no bands or lumps on them (%d of %d)" % [theme, plain, deep])
	# no stray specks (2026-12-05: "a little patch of water on the left, a sliver of grass on the right")
	g.apply_theme("coast")
	var grid := []
	for i in 7:
		var col := []
		for j in 7:
			col.append([0.2, 1.0])   # grass
		grid.append(col)
	grid[3][3] = [-0.3, 1.0]   # a lone pocket of water
	for j in 7:
		grid[5][j] = [0.6, 1.0]   # a sliver of another band, one vertex wide
	grid[1][1] = [0.2, 0.0]   # a speck of bare rock
	var cleaned := Models.despeck(grid)
	check(Models.ground_class(cleaned[3][3]) == Models.ground_class([0.2, 1.0]), "a lone pocket of water takes the grass around it")
	check(Models.ground_class(cleaned[5][3]) == Models.ground_class([0.2, 1.0]), "a sliver one vertex wide takes the band around it")
	check(Models.ground_class(cleaned[1][1]) != "rock", "a speck of bare rock goes")
	var edge := []
	for i in 7:
		var col := []
		for j in 7:
			col.append([0.2, 1.0] if i < 3 else [-0.3, 1.0])
		edge.append(col)
	var kept := Models.despeck(edge)
	check(Models.ground_class(kept[2][3]) != Models.ground_class(kept[3][3]), "a straight shore stays where it is")
	# trees as Tether Rally's (Guillaume, 2026-12-04: "take a similar tree model to what's in tether")
	for v in 4:
		var crown := Models.clean_part("round", v)
		var pine := Models.clean_part("conifer", v)
		var ups := {}
		for t: Array in crown:
			if int(t[4]) == 0:
				ups[Vector3i((t[3] as Vector3) * 20.0)] = true
		check(ups.size() >= 20 and crown.size() <= 300, "broadleaf %d: a gem-cut crown of flat facets (%d faces, %d triangles)" % [v, ups.size(), crown.size()])
		var tiers := {}
		for t: Array in pine:
			if int(t[4]) == 0:
				tiers[snappedf(float(t[5]), 0.01)] = true
		check(tiers.size() >= 4 and pine.size() <= 300, "pine %d: stacked paper tiers, one tone each (%d tones, %d triangles)" % [v, tiers.size(), pine.size()])
	var warm := 0
	for i in 200:
		if Models.clean_leaf(i / 200.0 + 0.0013) == Color("#d9b458"):
			warm += 1
	check(warm > 0 and warm < 40, "broadleaves in a few close greens and a rare warm one (%d of 200)" % warm)
	# simpler, rounder land (Guillaume, 2026-12-04: "keep on simplifying the landscape shapes")
	check(g.noise.fractal_octaves == 2, "the land keeps only its broad shapes (two noise octaves)")
	g.apply_theme("city")
	check(not Models.lut_on(), "the city keeps its own paving colours")
	check(g.noise.fractal_octaves == 3, "the city keeps its own ground under its streets")
	g.apply_theme("coast")


func occlusion() -> void:
	print("baked occlusion")
	var b := Models.Builder.new()
	Models.place(b, Vector3(0, 1.0, 0), 0.0)
	b.box(Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color.WHITE)
	var m := b.commit()
	var low := band(m, 1.0, 1.2)
	var high := band(m, 2.4, 2.65)
	check(low < high * 0.7, "a placed box's walls darken towards its base (%.2f at the base, %.2f up top)" % [low, high])
	check(band(m, 2.79, 2.81, true) > 0.95, "its top, open to the sky, stays lit")
	b = Models.Builder.new()
	Models.place(b, Vector3.ZERO, 0.0)
	b.prism(Vector3.ZERO, Models.ngon(1.0, 8), 0.0, 0.03, Color.WHITE)
	var spots := b.take_spots()
	var plain := Models.Builder.new()
	plain.xf = Transform3D(Basis.from_scale(Vector3(Models.PROP_SCALE, Models.PROP_V, Models.PROP_SCALE)), Vector3.ZERO)
	plain.prism(Vector3.ZERO, Models.ngon(1.0, 8), 0.0, 0.03, Color.WHITE)
	check(is_equal_approx(band(b.commit(), -1.0, 1.0), band(plain.commit(), -1.0, 1.0)) and spots.is_empty(), "a flat ring on the ground (foam, a path) is neither darkened nor shades the ground")
	b = Models.Builder.new()
	b.box(Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color.WHITE)
	m = b.commit()
	var plain_c := Color.WHITE.darkened(0.18)
	if Models.clean:
		plain_c = Models.soft(plain_c)
	check(absf(band(m, 0.0, 0.2) - plain_c.get_luminance()) < 0.01, "unplaced models (ships, bosses) are left alone")
	b = Models.Builder.new()
	Models.place(b, Vector3(4, 0, 2), 0.0)
	b.box(Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color.WHITE)
	b.xf = Transform3D.IDENTITY
	b.box(Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color.WHITE)
	spots = b.take_spots()
	check(spots.size() == 1 and (spots[0][0] as Vector3).is_equal_approx(Vector3(4, 0, 2)), "a new transform ends the placement: one footprint, at the prop")
	var blobs := Models.ao_blobs(spots, func(_x: float, _z: float) -> float: return 0.0)
	var aabb := blobs.get_aabb()
	check(aabb.size.x > 0.75 * 2.5 and aabb.position.y > 0.0, "the contact shadow spreads past the prop's footprint, just above the ground")


## The darkest vertex colour of a mesh, against the same mesh before baking.
func darkest(m: Mesh) -> float:
	var lo := 1.0
	for si in m.get_surface_count():
		var cs: PackedColorArray = m.surface_get_arrays(si)[Mesh.ARRAY_COLOR]
		for c in cs:
			lo = minf(lo, c.get_luminance())
	return lo


func model_ao() -> void:
	print("baked occlusion on models")
	# a post standing on a slab: the slab's top darkens round the post's foot, not out at its edge
	var b := Models.Builder.new()
	b.box(Vector3(0, -0.1, 0), Vector3(6, 0.2, 6), Color.WHITE)
	b.box(Vector3(0, 1.0, 0), Vector3(0.6, 2.0, 0.6), Color.WHITE)
	var m := Models.bake_ao(b.commit())
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var near := 1.0
	var far := 0.0
	for i in vs.size():
		if ns[i].y > 0.9 and absf(vs[i].y) < 0.01:
			var r := Vector2(vs[i].x, vs[i].z).length()
			if r < 0.6:
				near = minf(near, cs[i].get_luminance())
			elif r > 3.5:
				far = maxf(far, cs[i].get_luminance())
	check(near < far - 0.1, "a slab darkens at the foot of a post standing on it (%.2f there, %.2f at its edge)" % [near, far])
	var top := 0.0
	for i in vs.size():
		if vs[i].y > 1.99:
			top = maxf(top, cs[i].get_luminance())
	check(top > 0.95, "the post's top, open all round, stays as it was")
	var plain := Models.Builder.new()
	plain.box(Vector3(0, -0.1, 0), Vector3(6, 0.2, 6), Color.WHITE)
	var raw := plain.commit()
	check(is_equal_approx(darkest(Models.bake_ao(raw)), darkest(raw)), "a lone slab has nothing to shade it: barely touched")
	check(darkest(Models.midboss_hull("bastion")) > 0.04, "a cached boss hull is baked without going black")
	var gun := Capital.gun("twin", "goliath")
	var c := Models.contact("twin", gun)
	check(c != null and c.get_aabb().size.x > gun.get_aabb().size.x * 0.8 and absf(c.get_aabb().position.y - Models.AO_LIFT) < 0.01,
		"a deck gun's contact shadow is a flat disc about as wide as the gun")


func in_game() -> void:
	print("in the game")
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.save_path = SAVE
	g.driven = true
	root.add_child(g)
	await process_frame
	# the scenery casts its own outline into the shadow mask, no ovals (Guillaume, 2026-11-29)
	var with_cast := 0
	var ovals := 0
	for k in g.chunks:
		var cast: MeshInstance3D = g.chunks[k].get_node_or_null("cast")
		var block: MeshInstance3D = g.chunks[k].get_node_or_null("cast_block")
		if cast and block and cast.layers == Game.SHADOW_LAYER and block.layers == Game.SHADOW_LAYER:
			with_cast += 1
		if g.chunks[k].get_node_or_null("ao"):
			ovals += 1
	check(with_cast >= g.chunks.size() - 1, "the terrain chunks cast their scenery's shadows (%d of %d)" % [with_cast, g.chunks.size()])
	check(ovals == 0, "no oval blobs under the scenery (%d)" % ovals)
	# a 2 m post on flat ground casts a shadow lying on the ground, reaching away from the sun
	var post := Models.Builder.new()
	post.box(Vector3(0, 1.0, 0), Vector3(0.2, 2.0, 0.2), Color.WHITE)
	var flat := Models.scenery_cast(post.commit(), func(_x: float, _z: float) -> float: return 0.0)
	var bx := flat.get_aabb()
	check(bx.size.y < 0.01 and absf(bx.position.y - 0.1) < 0.01, "a post's shadow lies flat on the ground")
	check(bx.size.x > 2.0 * Models.sun_slide.x * Models.SCEN_LEAN * 0.9 + 0.1, "a post's shadow reaches out along the sun (%.2f m)" % bx.size.x)
	var gm: ShaderMaterial = Models.ground_mat()
	check(float(gm.get_shader_parameter("water")) > 0.5 and float(gm.get_shader_parameter("lava")) == 0.0, "the coast's sea is water")
	g.apply_theme("volcano")
	check(float(gm.get_shader_parameter("lava")) == 1.0 and float(gm.get_shader_parameter("water")) == 0.0, "the cinders' pools are lava")
	g.apply_theme("dunes")
	check(float(gm.get_shader_parameter("lava")) == 0.0 and float(gm.get_shader_parameter("water")) == 0.0, "the dunes' dry washes stay dry")
	check(gm.get_shader_parameter("rock_c") == Models.rock_col(0.0), "the dunes' cliffs turn to their own rock, laid by the ground shader")
	var nt: Texture2D = gm.get_shader_parameter("noise_tex")
	check(nt != null and nt.get_width() <= 128, "the ground's detail and cloud shadows read one small noise texture")
	var dt: float = gm.get_shader_parameter("detail")
	var cl: float = gm.get_shader_parameter("clouds")
	if Models.clean:
		check(dt == 0.0 and cl == 0.0, "clean look: the ground is flat colour, no mottle or cloud shadows")
	else:
		check(dt > 0.0 and dt <= 0.35 and cl > 0.0 and cl <= 0.25, "ground detail and cloud shadows stay faint, so foes read over them")
	g.trails.clear()
	for i in 40:
		g.ship.position += Vector3(0.05, 0, -0.2)
		g.trails.push(1.0 / 60.0)
	var tv: int = (g.trails.im.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if g.trails.im.get_surface_count() > 0 else 0
	check(tv > 0 and tv <= 2 * 6 * (Trails.POINTS - 1), "faint vapour trails off the wing tips, a small mesh (%d vertices)" % tv)
	g.ship.visible = false
	g.trails.push(1.0 / 60.0)
	check(g.trails.im.get_surface_count() == 0, "no trail while the ship is hidden")
	g.ship.visible = true
	clean_look(g)
	var v: CanvasLayer = g.get_node_or_null("vignette")
	check(v != null and (v.get_child(0) as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "a vignette over the view that lets touches through")
	g.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _initialize() -> void:
	print("Vantage look test")
	occlusion()
	model_ao()
	await in_game()
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
