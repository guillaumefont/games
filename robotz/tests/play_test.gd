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


func find(id: String) -> Control:
	return g.workshop.find_child(id, true, false)


## Parts whose transform is broken, or that are far bigger than any part can be.
func misshapen(n: Node) -> Array:
	var out := []
	if n is Node3D:
		var t: Transform3D = n.global_transform
		var s := t.basis.get_scale().abs()
		if not t.is_finite() or maxf(s.x, maxf(s.y, s.z)) > 1.8 or t.origin.length() > 60.0:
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
	check(RobotView._meshes.size() > 20 and packed.is_empty(), "models are stored plain, see AGENTS.md %s" % [packed])
	print("Workshop")
	check(g.workshop.visible and Parts.error(g.build) == "", "the game opens on the workshop with a valid robot")
	await tap(find("construire_corps_large"))
	check(g.build.corps == "compact" and g.stock.owned("corps_large") == 0 and "6 de fer" in g.workshop._note.text, "no iron: the large body is not built, and the game says what is missing")
	g.stock.gain({"fer": 34})
	await tap(g.workshop._tabs[1])
	await tap(find("construire_bas_jambes"))
	check(g.stock.fer == 14 and g.build.bas == "pattes" and g.stock.owned("bas_jambes") == 1, "legs built for later stay in stock")
	await tap(g.workshop._tabs[0])
	await tap(find("construire_corps_large"))
	check(g.build.corps == "large" and g.build.bas == "jambes" and g.stock.fer == 8, "large body: the insect legs become the legs in stock")
	await tap(g.workshop._tabs[1])
	await tap(find("bas_pattes"))
	check(g.build.bas == "jambes", "insect legs are refused under a large body")
	await tap(find("construire_bas_roues"))
	check(g.build.bas == "roues" and g.stock.fer == 0, "wheels are built and go on at once")
	await tap(find("bas_jambes"))
	check(g.build.bas == "jambes", "mechanical legs go back on for free")
	await tap(g.workshop._tabs[2])
	await tap(find("retirer_0"))
	g.stock.gain({"cuivre": 5, "cristal": 9})
	await tap(find("construire_bras_grand"))
	check(g.build.bras == ["petit", "grand"] and g.stock.cuivre == 1 and g.build.armes.bras == ["fusil", "fusil"], "an arm is taken off and a big one built")
	await tap(find("bras_petit"))
	check(g.build.bras.size() == 2, "no arm without free points")
	await tap(g.workshop._tabs[3])
	await tap(find("construire_tete_casque"))
	check(g.build.tete == "casque" and g.stock.cristal == 7, "the head changes")
	await tap(g.workshop._tabs[4])
	await tap(find("place_0"))
	await tap(find("arme_roquettes"))
	check(g.build.armes.bras[0] == "fusil", "rockets are refused on a small arm")
	await tap(find("place_1"))
	await tap(find("arme_roquettes"))
	await tap(find("construire_arme_roquettes"))
	check(g.build.armes.bras[1] == "roquettes" and g.stock.cristal == 3, "rockets go on the big arm")
	check(g.stock.free_of("arme_fusil", g.build) == 1, "the gun it replaces goes back to stock")
	await tap(find("place_corps"))
	await tap(find("arme_flammes"))
	await tap(find("construire_arme_flammes"))
	await tap(find("place_tete"))
	await tap(find("arme_flammes"))
	check(g.build.armes.corps == "flammes" and g.build.armes.tete == "" and g.stock.cristal == 0, "flames on the body, not on the head")
	await tap(find("construire_arme_flammes"))
	check(g.stock.owned("arme_flammes") == 1, "no crystal, no second flamethrower")
	check(Parts.error(g.build) == "", "the robot is still valid")
	check(g.arena.views[0].parts.size() == 2 + 2 + 2 and g.arena.views[0].weapons.size() == 3, "the 3D robot has every part")
	for w in Parts.ARMES:
		g.stock.pieces["arme_" + w] = 9
	for w in Parts.ARMES:
		await tap(find("place_1"))
		await tap(find("arme_" + w))
		check(g.build.armes.bras[1] == w, "%s goes on the big arm" % w)
	await tap(find("sans_arme"))
	check(g.build.armes.bras[1] == "", "a weapon can be taken off")
	await tap(find("arme_scie"))
	var before := [g.stock.fer, g.stock.cuivre, g.stock.cristal]

	print("Fight")
	await tap(g.workshop._go)
	check(g.sim != null and g.hud.visible and not g.workshop.visible, "the button starts the fight")
	while g._count > 0.0:
		await process_frame
	var size := g.hud.size
	var start := g.sim.robots[0].pos
	touch(Vector2(200, 500), true, 0)
	drag(Vector2(290, 500), 0)
	var c := g.hud._aim_rest()
	touch(c, true, 1)
	drag(c + Vector2(-90, 0), 1)
	await frames(60)
	check(g.hud.move.x > 0.9 and g.sim.robots[0].pos.x > start.x + 0.3, "the left joystick moves the robot to the right")
	check(g.hud.aim.x < -0.9 and absf(angle_difference(g.sim.robots[0].torso, -PI / 2)) < 0.05, "the right one aims to the left at the same time")
	check(not g.sim.robots[0].fire, "aiming never fires by itself")
	touch(c + Vector2(-90, 0), false, 1)
	await frames(2)
	touch(g.hud.button_at(-1), true, 1)
	await frames(2)
	check(g.sim.robots[0].fire and g.sim.robots[0].chosen == -1 and g.hud.aim.x < -0.9, "TIRER fires every weapon, where the player aimed last")
	drag(g.hud.button_at(-1) + Vector2(0, -90), 1)
	await frames(2)
	check(g.hud.aim.y < -0.9 and g.hud.fire, "sliding from the button aims too")
	touch(g.hud.button_at(-1), false, 1)
	await frames(2)
	check(not g.hud.fire and g.hud.move.x > 0.9, "letting go stops firing, not moving")
	check(g.hud._groups.size() == 3, "one button for each kind of weapon")
	touch(g.hud.button_at(1), true, 1)
	await frames(2)
	check(g.sim.robots[0].fire and g.sim.robots[0].chosen == 2, "the button of a weapon fires only that one")
	touch(g.hud.button_at(1), false, 1)
	await frames(2)
	touch(Vector2(290, 500), false, 0)
	await frames(2)
	check(g.hud.move == Vector2.ZERO, "letting go of the joystick stops it")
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
	check([g.stock.fer - before[0], g.stock.cuivre - before[1], g.stock.cristal - before[2]] == [6, 1, 2] and g.workshop._banner_loot.visible, "a win brings the materials of the beaten robot")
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
	await tap(g.workshop.get_node("son"))
	check(Sfx.muted and AudioServer.is_bus_mute(0), "the sound can be turned off")
	await tap(g.workshop.get_node("son"))

	print("Saved robot")
	var saved: Dictionary = g.build.duplicate(true)
	g.free()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await frames(3)
	check(g.stock.owned("bas_jambes") == 1 and g.stock.fer == 6, "parts and materials are kept")
	check(g.build == saved and g.unlocked == 1, "the robot and the opponents are kept")
	check(not Game._known({"corps": "vieux"}), "an unknown saved robot is ignored")
	g.free()
	var old := Parts.make("large", "jambes", "antenne", ["petit", "petit", "petit"], ["flammes", "scie", "fusil"], "roquettes", "fusil")
	var f := FileAccess.open(Game.SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"build": old, "opponent": 3, "unlocked": 3, "fights": 9}))
	f.close()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await frames(3)
	check(g.build == old and Parts.opponents()[g.unlocked].nom == "Mandibule", "a save of the first version keeps its robot and its opponent")
	check(g.stock.owned("bas_jambes") == 1 and g.stock.owned("bas_pattes") == 1 and g.stock.fer > 15, "and gets the parts of that robot, the first ones and the materials of its wins")

	print("Every opponent on screen")
	for i in Parts.opponents().size():
		g.workshop.opponent = i
		g.build = Parts.opponents()[Parts.opponents().size() - 1 - i].robot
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
