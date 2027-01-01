extends SceneTree
## The real scene, driven by touches: build a robot, fight, come back to the workshop.

var fails := 0
var g: Game


func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok:
		fails += 1


func touch(at: Vector2, down: bool, index := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.position = root.get_final_transform() * at
	e.pressed = down
	e.index = index
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func drag(at: Vector2, index := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.position = root.get_final_transform() * at
	e.index = index
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Positions are in the game's own units, whatever the window size.
## A real tap in the middle of a button, so a button hidden under something else fails.
func tap(b: Control) -> void:
	await frames(2)
	var at := b.get_global_rect().get_center()
	touch(at, true)
	await frames(1)
	touch(at, false)
	await frames(2)


## Touches a place, drags to another and lets go. The part hangs a little above the finger.
func carry(from: Variant, to: Vector2) -> void:
	var a: Vector2 = from.get_global_rect().get_center() if from is Control else from
	var b := to - g.workshop._hand() + g.workshop._at
	await frames(2)
	touch(a, true)
	for i in 6:
		drag(a.lerp(b, (i + 1) / 6.0))
		await frames(1)
	touch(b, false)
	await frames(40)


func card(key: String) -> Control:
	return g.workshop._cards[key]


func middle() -> Vector2:
	return Vector2(330, 420)


func find(id: String) -> Control:
	return g.workshop.find_child(id, true, false)


## Parts whose transform is broken, or that are far bigger than any part can be.
func misshapen(n: Node) -> Array:
	var out := []
	if n is Node3D:
		var t: Transform3D = n.global_transform
		var s := t.basis.get_scale().abs()
		if not t.is_finite() or maxf(s.x, maxf(s.y, s.z)) > 1.8 or t.origin.length() > 70.0:
			out.append("%s %s" % [n.name, t])
	for c in n.get_children():
		out.append_array(misshapen(c))
	return out


func _initialize() -> void:
	DirAccess.remove_absolute(Game.SAVE)
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await frames(2)
	root.size = Vector2i(1600, 720)
	await frames(5)
	print("Models")
	var packed := []
	for id in RobotView._meshes:
		var m: ArrayMesh = RobotView._meshes[id]
		for i in m.get_surface_count():
			var raw := RenderingServer.mesh_get_surface(m.get_rid(), i)
			if m.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES or not raw.get("lods", []).is_empty() or m.shadow_mesh:
				packed.append(id)
	for n in g.arena.find_children("*", "MeshInstance3D", true, false):
		if n.mesh is ArrayMesh and n.mesh.resource_path.contains("arena.glb"):
			for i in n.mesh.get_surface_count():
				if n.mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES or n.mesh.shadow_mesh:
					packed.append(n.name)
	check(RobotView._meshes.size() > 20 and packed.is_empty(), "models are stored plain, see AGENTS.md %s" % [packed])
	print("Workshop")
	var w := g.workshop
	check(w.visible and g.build == Parts.empty() and g.stock.pieces.is_empty() and w._go.disabled, "the game opens on an empty workshop: nothing is given")
	await tap(w._go)
	check(g.sim == null, "no fight without a robot")
	await carry(card("bas_pattes"), middle())
	check(g.build.bas == "" and "Fabrique" in w._note.text, "a part that is not built cannot be dragged")
	await tap(find("construire_bas_pattes"))
	check(g.stock.fer == 6 and g.build.bas == "", "building does not mount anything")
	await tap(find("onglet_corps"))
	await tap(find("construire_corps_petit"))
	await carry(card("corps_petit"), middle())
	check(g.build.corps == "" and "pattes" in w._note.text, "no body without a bottom")
	await tap(find("onglet_bas"))
	await carry(card("bas_pattes"), middle())
	check(g.build.bas == "pattes" and Workshop.TABS[w.tab][0] == "corps", "dragged onto the canvas it goes on, and the next drawer opens")
	await carry(card("corps_petit"), middle())
	check(g.build.corps == "petit" and g.build.bras == ["", ""] and Workshop.TABS[w.tab][0] == "bras", "the body goes on, bare")
	for i in 2:
		await tap(find("construire_bras_petit"))
	await carry(card("bras_petit"), w._spot("bras_1"))
	check(g.build.bras == ["", "petit"], "an arm goes on the side where it is dropped")
	await carry(card("bras_petit"), w._spot("bras_0"))
	check(g.build.bras == ["petit", "petit"] and Workshop.TABS[w.tab][0] == "tete", "then the other one")
	await tap(find("onglet_bras"))
	await tap(find("construire_bras_petit"))
	check(g.stock.owned("bras_petit") == 2 and "2 de cuivre" in w._note.text, "no copper: it says what is missing")
	await tap(find("onglet_tete"))
	await tap(find("construire_tete_antenne"))
	await carry(card("tete_antenne"), middle())
	check(g.build.tete == "antenne" and Parts.weapons_of(g.build).is_empty(), "the head comes without a weapon")
	await tap(find("arme_fusil"))
	for i in 2:
		await tap(find("construire_arme_fusil"))
	check(Parts.weapons_of(g.build).is_empty() and g.stock.free_of("arme_fusil", g.build) == 2, "no weapon is ever put on for the player")
	await carry(card("arme_fusil"), w._spot("arme_2"))
	check(g.build.armes == ["", "", "fusil", ""], "a weapon goes exactly where it is dropped")
	await carry(card("arme_fusil"), Vector2(60, 200))
	check(g.stock.free_of("arme_fusil", g.build) == 1, "and nowhere when it is dropped beside the robot")
	await carry(card("arme_fusil"), w._spot("arme_1"))
	check(g.build.armes == ["", "fusil", "fusil", ""], "second one on the other shoulder")
	await carry(w._spot("arme_2"), w._spot("arme_0"))
	check(g.build.armes == ["fusil", "fusil", "", ""], "a weapon moves from one place to another")
	await carry(w._spot("arme_0"), Vector2(60, 200))
	check(g.build.armes == ["fusil", "fusil", "", ""], "let go beside the robot, it goes back")
	check(g.build == Parts.starter() and g.stock.fer == 2 and g.stock.cuivre == 0 and g.stock.cristal == 0, "the first materials make the first robot")
	await tap(find("arme_scie"))
	check(find("construire_arme_scie") == null and w._seen == "scie", "a locked weapon cannot be built")
	await carry(w._spot("arme_0"), find("arme_canon").get_global_rect().get_center())
	check(g.build.armes == ["", "fusil", "", ""] and g.stock.free_of("arme_fusil", g.build) == 1, "dragged off the robot, a weapon goes back to stock")
	await tap(find("arme_fusil"))
	await tap(find("demonter_arme_fusil"))
	check(g.stock.cristal == 1 and g.stock.owned("arme_fusil") == 1, "taken apart, it gives its crystal back")
	g.stock.gain({"fer": 80, "cuivre": 80, "cristal": 90})
	g.unlocked = 11
	w.unlocked = 11
	await tap(find("onglet_corps"))
	await tap(find("construire_corps_grand"))
	await carry(card("corps_grand"), middle())
	check(g.build.corps == "petit", "a big body does not go on insect legs")
	await tap(find("onglet_bas"))
	await tap(find("construire_bas_roues"))
	await carry(card("bas_roues"), middle())
	await tap(find("onglet_corps"))
	await carry(card("corps_grand"), middle())
	check(g.build.corps == "grand" and g.build.bras == ["petit", "petit"] and g.build.armes == ["", "fusil", "", ""], "a bigger body keeps the arms and the weapons")
	await tap(find("onglet_bas"))
	await tap(find("construire_bas_jambes"))
	await carry(card("bas_jambes"), middle())
	check(g.build.bas == "jambes" and g.stock.free_of("bas_roues", g.build) == 1, "mechanical legs take the place of the wheels")
	await tap(find("onglet_bras"))
	for i in 2:
		await tap(find("construire_bras_grand"))
		await carry(card("bras_grand"), w._spot("bras_%d" % i))
	check(g.build.bras == ["grand", "grand"] and g.stock.free_of("bras_petit", g.build) == 2, "two big arms take the place of the small ones")
	await tap(find("onglet_arme"))
	var where := Parts.weapon_places(g.build)
	check(where.size() == 4, "four places for weapons on the biggest robot")
	for i in where.size():
		var type: String = Parts.ORDRE[i + 1]
		await tap(find("arme_" + type))
		await tap(find("construire_arme_" + type))
		await carry(card("arme_" + type), w._spot(where[i]))
		check(Parts.at(g.build, where[i]) == type, "%s goes on %s" % [type, where[i]])
	check(g.arena.views[0].weapons.size() == 4, "the 3D robot has every weapon")
	await tap(find("onglet_dos"))
	await frames(30)
	check(cos(g.arena.spin) < 0.0, "the drawer of the modules shows the back of the robot")
	for m in Parts.MODULES:
		await tap(find("dos_" + m))
		await tap(find("construire_dos_" + m))
		await carry(card("dos_" + m), w._spot("dos"))
		check(g.build.dos == m and g.arena.views[0].parts_at("dos").size() == 1, "%s goes on the back" % m)
	check(g.stock.free_of("dos_saut", g.build) == 1, "only one at a time, the others wait in stock")
	await tap(find("onglet_deco"))
	await frames(30)
	for d in Parts.DECOS:
		await tap(find("construire_deco_" + d))
		check(find("construire_deco_" + d) == null and not d in g.build.deco, "%s: built once, not put on" % d)
		await carry(card("deco_" + d), middle())
		check(d in g.build.deco and not g.arena.views[0].parts_at("deco_" + d).is_empty(), "%s: dragged onto the robot" % d)
	await tap(find("enlever_deco_ailes"))
	check(not "ailes" in g.build.deco and g.stock.free_of("deco_ailes", g.build) == 1, "wings come off")
	await carry(card("deco_ailes"), middle())
	await tap(find("onglet_arme"))
	var all := Stock.parts_of(g.build)
	await carry(w._spot("bras_0") + Vector2(0, 0), w._spot("bras_1"))
	var now := Stock.parts_of(g.build)
	all.sort()
	now.sort()
	check(all == now, "moving something loses nothing")
	check(Parts.error(g.build) == "" and Stock.parts_of(g.build).all(func(k): return g.stock.free_of(k, g.build) >= 0), "the robot is valid and every part of it is owned")
	var turn := g.arena.spin
	await carry(Vector2(60, 300), Vector2(200, 300))
	check(g.arena.spin != turn, "dragging beside the robot turns it")
	g.unlocked = 0
	w.unlocked = 0
	w.build.merge(Parts.make("grand", "jambes", "casque", ["grand", "grand"], ["fusil", "scie", "fusil", "taser"], [], "saut"), true)
	g.stock.grant(g.build)
	w.refresh()
	var before := [g.stock.fer, g.stock.cuivre, g.stock.cristal]

	print("Fight")
	await tap(g.workshop._go)
	check(g.sim != null and g.hud.visible and not g.workshop.visible, "the button starts the fight")
	while g._count > 0.0:
		await process_frame
	for t in ["MultiMeshInstance3D", "CPUParticles3D", "GPUParticles3D"]:
		check(g.arena.find_children("*", t, true, false).is_empty(), "no %s: instanced drawing is suspected of covering the screen on a phone" % t)
	var size := g.hud.size
	var start := g.sim.robots[0].pos
	touch(Vector2(200, 500), true, 0)
	drag(Vector2(290, 500), 0)
	await frames(60)
	check(g.hud.stick.x > 0.9 and g.sim.robots[0].pos.x > start.x + 0.3, "the left joystick moves the robot to the right of the view")
	check(not g.sim.robots[0].fire and g.hud.yaw < PI and g.hud.yaw > PI - 1.5, "walking sideways turns the view a little, without firing")
	drag(Vector2(200, 410), 0)
	var c := g.hud._aim_rest()
	var yaw := g.hud.yaw
	touch(c, true, 1)
	drag(c + Vector2(-90, 0), 1)
	await frames(20)
	check(wrapf(g.hud.yaw - yaw, -PI, PI) > 0.5 and g.sim.robots[0].fire, "the right one turns the view to the left and fires, without any button")
	check(absf(angle_difference(g.sim.robots[0].torso, g.hud.yaw)) < 0.3 and absf(angle_difference(g.arena.yaw, g.hud.yaw)) < 0.06, "the robot and the camera turn with it")
	check(g.hud.move.normalized().dot(Sim.dir(g.hud.yaw)) > 0.99, "and up on the left joystick is always straight ahead")
	drag(c + Vector2(0, -90), 1)
	g.hud.yaw = PI
	await frames(10)
	check(absf(angle_difference(g.hud.yaw, PI)) < 0.25 and g.hud.fire, "pushed up, it fires straight ahead")
	touch(c + Vector2(0, -90), false, 1)
	await frames(2)
	touch(c, true, 1)
	await frames(2)
	check(not g.hud.fire, "a thumb resting on the aim stick does not fire")
	touch(c, false, 1)
	await frames(2)
	check(not g.hud.fire and g.hud.move.length() > 0.9, "letting go stops firing, not moving")
	touch(Vector2(200, 410), false, 0)
	await frames(2)
	check(g.hud.move == Vector2.ZERO, "letting go of the joystick stops it")
	var key := g.hud._module_at()
	touch(key, true, 1)
	await frames(8)
	touch(key, false, 1)
	check(g.sim.robots[0].y > 0.5 and not g.sim.robots[0].fire, "the button of the module makes the robot jump, without firing")
	for i in 120:
		await process_frame
	check(g.sim.robots[0].y == 0.0 and g.sim.robots[0].mod_cd > 0.0, "it comes down, and the module recharges")
	touch(key, true, 1)
	await frames(8)
	touch(key, false, 1)
	check(g.sim.robots[0].y == 0.0, "pressing again too soon does nothing")
	await tap(g.hud._pause)
	var t := g.sim.time
	await frames(10)
	check(g.hud.paused and g.sim.time == t, "pause stops the fight")
	g.hud.pause(false)
	for i in range(5, 10):
		g.sim._hurt(i, 99999, "test")
	for i in 400:
		await process_frame
		if g.sim == null:
			break
	check(g.workshop.visible and g.workshop._banner.visible and g.unlocked == 1 and g.opponent == 1, "a win unlocks the next opponent and comes back to the workshop")
	check([g.stock.fer - before[0], g.stock.cuivre - before[1], g.stock.cristal - before[2]] == [6, 2, 2] and g.workshop._banner_loot.visible, "a win brings the materials of the beaten robot")
	check(g.workshop._open("pistolet") and not g.workshop._open("scie") and g.workshop._banner_new.get_child_count() > 0, "and unlocks its weapon")
	await tap(g.workshop._go)
	while g._count > 0.0:
		await process_frame
	g.sim._hurt(0, 99999, "test")
	await frames(20)
	check(g.sim != null and not g.sim.over and g.arena.watched() in [1, 2, 3, 4], "without the player's robot the team goes on, and the camera follows it")
	for i in range(1, 5):
		g.sim._hurt(i, 99999, "test")
	await frames(20)
	touch(Vector2(600, 400), true)
	touch(Vector2(600, 400), false)
	for i in 110:
		await process_frame
		if g.sim == null:
			break
	check(g.workshop._banner.visible and g.workshop._banner_title.text == "Perdu" and g.unlocked == 1, "a defeat unlocks nothing")

	check(g.sim == null, "a touch skips the end of the fight")
	await tap(find("mode_zones"))
	await tap(g.workshop._go)
	while g._count > 0.0:
		await process_frame
	check(g.sim.zones.size() == 3 and g.arena._zones.size() == 3, "the other mode has the zones A, B and C")
	var old_view := g.arena.views[0]
	g.sim._hurt(0, 99999, "test")
	for i in int((Sim.BACK + 1.0) * 60):
		await process_frame
	check(not g.sim.robots[0].out and g.arena.views[0] != old_view and g.arena.views[0].visible and g.arena.watched() == 0, "there, the destroyed robot comes back and the camera with it")
	g.sim.score[1] = Sim.GOAL
	for i in 400:
		await process_frame
		if g.sim == null:
			break
	check(g.workshop._banner_title.text == "Perdu" and g.workshop._banner_text.text.contains("points") and g.unlocked == 1, "the points decide who wins")
	await tap(g.workshop.get_node("son"))
	check(Sfx.muted and AudioServer.is_bus_mute(0), "the sound can be turned off")
	await tap(g.workshop.get_node("son"))

	print("Saved robot")
	var saved: Dictionary = g.build.duplicate(true)
	g.free()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await frames(3)
	check(g.stock.owned("bas_jambes") == 1 and g.stock.fer == before[0] + 6, "parts and materials are kept")
	check(g.build == saved and g.unlocked == 1, "the robot and the opponents are kept")
	check(g.workshop.zones, "the mode too")
	g.free()
	var d2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE))
	d2.build.erase("deco")
	# and when weapons were on the torso, the arms and the head
	d2.build.armes = {"torse": ["fusil", "", "scie"], "tete": "", "bras": [["taser"], []]}
	var f2 := FileAccess.open(Game.SAVE, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d2))
	f2.close()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await frames(3)
	check(g.build.corps == saved.corps and g.build.armes == ["fusil", "scie", "taser", ""] and g.build.deco == [] and g.stock.owned("arme_fusil") >= 2, "a robot saved with the old places keeps its weapons")
	check(not Game._known({"corps": "vieux"}) and not Game._known(Parts.make("petit", "jambes", "casque")), "an unknown saved robot is ignored")
	for old in [
			[{"build": {"corps": "large", "bas": "jambes", "tete": "antenne", "bras": ["petit"], "armes": {"corps": "", "tete": "", "bras": ["scie"]}}, "opponent": 3, "unlocked": 3, "fights": 9}, "Mandibule"],
			[{"build": {"corps": "large", "bas": "jambes", "tete": "antenne", "bras": ["grand"], "armes": {"corps": "", "tete": "", "bras": ["boulons"]}}, "opponent": 2, "unlocked": 4, "fights": 9,
				"stock": {"fer": 3, "cuivre": 1, "cristal": 1, "pieces": {"corps_compact": 1, "corps_large": 1, "bas_pattes": 1, "bas_jambes": 1, "bras_grand": 1, "bras_petit": 2, "tete_antenne": 1, "arme_boulons": 1, "arme_fusil": 2, "zzz": 4}}}, "Mandibule"]]:
		g.free()
		var f := FileAccess.open(Game.SAVE, FileAccess.WRITE)
		f.store_string(JSON.stringify(old[0]))
		f.close()
		g = load("res://scenes/main.tscn").instantiate()
		root.add_child(g)
		await frames(3)
		check(Parts.opponents()[g.unlocked].nom == old[1] and g.build == Parts.empty() and g.workshop._banner.visible, "an old save keeps its opponents")
		if old[0].has("stock"):
			check([g.stock.fer, g.stock.cuivre, g.stock.cristal] == [39, 9, 8] and g.stock.pieces.is_empty(), "and its parts become materials again")
		else:
			check(g.stock.fer > 12 and g.stock.cristal > 4, "and gets the materials of its wins")

	print("Every opponent on screen")
	for i in Parts.opponents().size():
		g.workshop.opponent = i
		g.build = Parts.opponents()[Parts.opponents().size() - 1 - i].robot
		g.workshop.build = g.build
		g.start_fight()
		g._count = 0.0
		var me := Bot.new(0, 1.0)
		var bad := []
		for n in 3000:
			if g.sim == null or g.sim.over:
				break
			me.think(g.sim)
			for k in 6:
				for b in g.bots:
					b.think(g.sim)
				g.sim.step()
			g.arena.play(g.sim.events)
			g.sim.events.clear()
			await process_frame
			if bad.is_empty():
				for v in g.arena.views + [g.arena._fx]:
					bad.append_array(misshapen(v))
		check(g.sim != null and g.sim.over, "%s: whole fight shown" % Parts.opponents()[i].nom)
		check(bad.is_empty(), "%s: no misshapen part %s" % [Parts.opponents()[i].nom, bad])
		g.to_workshop()
	DirAccess.remove_absolute(Game.SAVE)
	print("play test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
