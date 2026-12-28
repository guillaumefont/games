extends SceneTree
## Plays the real scene with a finger: a whole rush of slime pots made by walking from workshop to workshop,
## then a rich dumpling in casual mode, the wax, the shelf, the clock running out, the phone's vibration.

var fails := 0
var g: Game


func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	fails += int(not ok)


func run(seconds: float) -> void:
	for i in ceili(seconds / .04):
		g.tick(.04)
	await process_frame


func finger(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = at
	e.pressed = down
	root.push_input(e, true)


func slide(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = at
	root.push_input(e, true)


## Rubs around a place of the screen until `done` says so.
func rub(c: Vector2, done: Callable) -> void:
	finger(c, true)
	for i in 400:
		slide(c + Vector2(cos(i * .7), sin(i * .7) * .8) * (45 + 40 * sin(i * .11)))
		g.tick(.03)
		if done.call():
			break
	finger(c, false)
	await run(.2)


## Where a point of the world is on the screen.
func on_screen(p: Vector3) -> Vector2:
	return g.stage.spot(p, root.get_visible_rect().size)


## Lets time go until something is true.
func until(done: Callable, most := 12.0) -> bool:
	for i in int(most / .04):
		if done.call():
			await process_frame
			return true
		g.tick(.04)
	await process_frame
	return done.call()


## Drives the character with the joystick into a workshop, or to the counter.
func walk_to(id: String) -> void:
	if g.view != "floor":
		await press("done")
		await until(func(): return g.view == "floor" and g._swap <= 0)
	var rest := g.hud._stick.position
	finger(rest, true)
	var there := func(): return g.view == ("press" if id == "counter" else id) and g._swap <= 0
	for i in 400:
		if g._swap > 0 or g.view != "floor":
			break
		var by := Factory.door(id) - g.me.position
		var to := (by + Factory.inward(id) * .6).normalized()
		var side := Factory.RUG - g.me.position
		if side.length() < 1.6 and side.dot(by) > 0 and by.length() > 1.2:   # round the statue
			to = Vector3(-side.z, 0, side.x).normalized()
			to *= 1 if to.dot(by) > 0 else -1
		slide(rest + Vector2(to.x, to.z) * 60)
		g.tick(.04)
	finger(Vector2.ZERO, false)
	check(await until(there), "the joystick leads to " + id)


## Holds a finger on the bowl until it is full.
func fill_bowl() -> void:
	var c := on_screen(g.bowl.global_position)
	finger(c, true)
	for i in 200:
		slide(c + Vector2(cos(i * .2), sin(i * .2)) * 50)
		g.tick(.04)
		if not g.bowl.pouring():
			break
	finger(c, false)
	await run(.3)


func press(key: String) -> void:
	if fails > 3:   # lost: the rest would only repeat it
		quit(1)
	var b: Button = g.hud._marks.get(key)
	check(b != null and not b.disabled, "button " + key)
	if b:
		b.pressed.emit()
	await run(.1)


func squeeze(at: Vector2, time: float) -> void:
	finger(at, true)
	await run(time)
	finger(at, false)


func _initialize() -> void:
	print("Squishy Factory play test")
	var path := "user://play_test.json"
	DirAccess.remove_absolute(path)
	ProjectSettings.set_setting("application/config/version", "b1004 pr662 abc1234")
	g = load("res://scenes/main.tscn").instantiate()
	g.save_path = path
	root.add_child(g)
	await process_frame
	await run(.5)

	# home: the squishy is felt through the phone
	var buzz := []
	g.feel.log_to = buzz
	var c := on_screen(g.pet.global_position)
	await squeeze(c, .5)
	check(buzz.size() > 2, "pressing the home squishy vibrates (%d pulses)" % buzz.size())
	var sunk := buzz.size()
	await run(1)
	check(buzz.size() > sunk + 3, "and it vibrates while it rises back")
	var last: float = buzz[-1][1]
	check(last < buzz[sunk][1], "more and more softly")
	check(buzz.all(func(b): return b[0] >= 30 and b[1] >= .5), "every beat is long and strong enough for a hand to notice")
	await run(4)
	var quiet := buzz.size()
	await run(1)
	check(buzz.size() == quiet, "then the motor rests")

	# the version number: a tap looks for an update
	check(Game.running_build() == 1004, "the running build is read from the version")
	var steps := [{}, {"build": 1004, "shell": "a"}, {"build": 1005, "shell": "a"}, {"build": 1005, "shell": "b"}].map(
		func(r): return Game.update_step(r, 1004, "a"))
	check(steps == ["offline", "same", "pack", "apk"], "offline, up to date, restart or new app: %s" % [steps])
	await press("version")
	check(g.hud._toast.visible, "tapping it answers")

	# the hall
	var ids := Factory.SHOPS.map(func(x): return x.id) + ["counter"]
	check(ids.all(func(a): return ids.all(func(b): return a == b or Factory.door(a).distance_to(Factory.door(b)) > Factory.DOOR * 2)), "no two mats overlap")
	check(ids.all(func(a): return Factory.inside(Factory.door(a)) == Factory.door(a) and Factory.entered(Factory.door(a), Factory.inward(a)) == a and Factory.entered(Factory.door(a), -Factory.inward(a)) == ""), "every mat is within reach, and lets one in only when heading in")
	check(Factory.inside(Factory.RUG + Vector3(.2, 0, 0)).distance_to(Factory.RUG) >= Factory.STATUE, "nobody walks through the statue")

	# a whole rush
	g.hud.map()
	g.hud.brief(0)
	g.rush(0)
	await run(.5)
	check(g.view == "floor" and g.active.is_empty() and g.left == g.total, "rush 1 starts on the factory floor, the clock waits")
	check(g.refusal("dumplings") != "" and g.refusal("colors") != "", "closed workshops, and colours without slime, are refused")
	check(await until(func(): return g.shop.reader() != {}), "a customer leafs through the catalogue")
	check(await until(func(): return g.active.size() == 1), "then orders")
	check(await until(func(): return g.active.size() == 3), "three customers in the shop")
	for k in 3:
		await until(func(): return g.order() != null)
		for step in 14:
			if g.view == "press":
				break
			if g.view == "floor":
				if g.next_shop():
					await walk_to(g.next_shop())
				else:
					await run(.5)
				continue
			var h := g.hud.hint_for(g.order())
			if h == "" and g.bowl.pouring():
				await fill_bowl()
			elif h == "":
				await rub(on_screen(g.bowl.global_position), func(): return g.bowl.mix >= 1)
			else:
				await press(h)
				await until(func(): return g._swap <= 0)
		check(g.view == "press", "pot %d reaches the customer" % (k + 1))
		await run(.8)
		await squeeze(on_screen(g.pet.global_position + Vector3(0, .1, 0)), .4)
		await run(2)
	check(g.over and g.save.rush == 1 and int(g.save.stars[0]) == 3, "rush 1 won with 3 stars, %d s left of %d" % [g.left, g.total])
	check(g.save.is_new == ["clear"], "the transparent base is won")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(saved is Dictionary and int(saved.rush) == 1, "and saved")
	g.hud.reveal(Rules.won_by(1))
	g.hud.inventory()
	await run(.1)

	# casual: everything is open
	g.casual()
	await run(.5)
	check(g.colors().size() == Rules.COLORS.size() and g.has("wax") and g.table != null, "casual opens every option")
	check(["glitter", "charms", "dumplings", "wax"].all(func(i): return g._built.has(i)), "and their workshops")
	await walk_to("vats")
	await press("base_clear")
	await run(.5)
	check(g.bowl.poured == 0 and g.bowl.pouring(), "nothing pours before the finger")
	await fill_bowl()
	check(g.bowl.poured == 1, "slime pours under the finger")
	await walk_to("colors")
	await press("color_orange")
	await fill_bowl()
	await walk_to("mixer")
	await rub(on_screen(g.bowl.global_position), func(): return g.bowl.mix >= 1)
	check(g.bowl.mix == 1, "mixed with the finger")

	# the mixer works alone
	g.throw_away()
	await until(func(): return g.view == "floor" and g._swap <= 0)
	for c2 in ["bleu", "orange"]:
		await walk_to("vats")
		await press("base_clear")
		await fill_bowl()
		await walk_to("colors")
		await press("color_" + c2)
		await fill_bowl()
		await walk_to("mixer")
		if c2 == "bleu":
			await press("park")
			await until(func(): return g.view == "floor" and g._swap <= 0)
			check(g.bowl.fill.base == null and g.parked != null, "the bowl stays in the mixer, the tray is free")
	check(await until(func(): return g.turning >= Game.TURN, 20), "it turns while one makes another slime")
	check(g.parked.mix == 1 and not g.parked.kept, "and makes it even all over")
	await press("park")
	check(g.bowl.fill.color == "bleu" and g.parked.fill.color == "orange", "the two bowls change places")
	await run(Game.TURN)
	g.throw_away()
	await until(func(): return g.view == "floor" and g._swap <= 0)
	await walk_to("mixer")
	check(g.bowl.fill.color == "orange" and g.parked == null, "one takes the other bowl back")
	await walk_to("glitter")
	await press("glitter")
	await press("beads")
	await rub(on_screen(g.bowl.global_position), func(): return g.bowl.spread >= 1)
	check(g.bowl.spread == 1, "the bits go in")
	await walk_to("dumplings")
	await press("type_mini")
	await press("skin_clear")
	await rub(on_screen(g.table.global_position), func(): return g.table.stage == "fill")
	check(g.table.stage == "fill", "the dough is rolled")
	await press("stock_0")
	check(g.stock.size() == 1 and g.bowl.fill.base == null, "the slime of the tray becomes a filling")
	var pour: Button = g.hud._marks.pour
	pour.button_down.emit()
	await run(1.65)
	pour.button_up.emit()
	await process_frame
	check(Rules.fill_score(g.table.amount) == 1, "filled right")
	await press("fold")
	await run(.3)
	var dots := g.table._dots.duplicate()
	finger(on_screen(dots[0].global_position), true)
	for d in dots:
		slide(on_screen(d.global_position))
	finger(Vector2.ZERO, false)
	await run(1.5)
	check(g.piece != null and g.table.stage == "skin", "pleated shut, on the tray")
	await walk_to("charms")
	for i in 5:
		var p := on_screen(g.piece.global_position + Vector3(-.3 + i * .15, .2, .4))
		await squeeze(p, .1)
	check(g.piece.spec.strass.size() == 5, "five rhinestones")
	await walk_to("wax")
	await press("wax")
	await run(1.7)
	check(g.piece.wax_on, "waxed")
	await walk_to("counter")
	await run(1)
	check(g.view == "press" and g.pet.wax_on, "on the pedestal, wax whole")
	await squeeze(on_screen(g.pet.global_position), 2.5)
	check(not g.pet.wax_on, "the wax cracks when pressed")
	g.keep()
	g.hud.shelf()
	await run(.1)
	check(g.save.shelf.size() == 1 and g.save.shelf[0].type == "mini", "kept on the shelf")
	var again := Squishy.new(JSON.parse_string(JSON.stringify(g.save.shelf[0])))
	check(again.wax_on and again.spec.strass.size() == 5, "a kept squishy comes back whole, wax included")
	again.free()

	# a foam cat out of its mould, with a bow
	g.hud._close_page()
	g.leave()
	await until(func(): return g.view == "floor" and g._swap <= 0)
	await walk_to("moulds")
	await press("mould_star")
	await press("mould_cat")
	await press("foam_menthe")
	pour = g.hud._marks.pour
	pour.button_down.emit()
	await run(1.65)
	pour.button_up.emit()
	await process_frame
	await press("heat")
	await press("done")
	await until(func(): return g.view == "floor" and g._swap <= 0)
	check(g.alone().has("moulds"), "the oven works alone")
	check(await until(func(): return g.mould.stage == "pull"), "the foam rises")
	await walk_to("moulds")
	await rub(on_screen(g.mould.global_position + Vector3(0, .7, 0)), func(): return g.piece != null)
	check(g.piece != null and g.piece.spec.type == "cat" and Rules.care(g.piece.spec) == 1, "the cat comes out of its mould")
	await walk_to("charms")
	await press("deco_bow")
	await squeeze(on_screen(g.piece.global_position + Vector3(-.2, .3, .5)), .1)
	check(g.piece.spec.charm != null and g.piece.spec.charm.kind == "bow", "with a bow")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(g.piece.spec))
	again = Squishy.new(kept)
	check(again._charm != null, "the bow is kept too")
	again.free()

	# every order of the last rush can be made by following the hints
	g.save.rush = 14
	g.rush(14)
	for want in [{"type": "star", "fill": {"base": "foam", "color": "lilas", "glitter": false, "beads": false}, "skin": {"color": "lilas", "clear": false}, "strass": true, "charm": "crown", "wax": true}]:
		g.shop.open([want], 0)
		await until(func(): return g.active.size() == 1)
		for step in 40:
			if g.view == "press":
				break
			if g.view == "floor":
				if g.next_shop():
					await walk_to(g.next_shop())
				else:
					await run(.5)
				continue
			var h := g.hud.hint_for(want)
			if h == "pour":
				g.hud._marks.pour.button_down.emit()
				await run(1.65)
				g.hud._marks.pour.button_up.emit()
				await process_frame
			elif h != "":
				await press(h)
				await until(func(): return g._swap <= 0 and g._dip < 0)
			elif g.view == "moulds":
				if g.mould.stage == "pull":
					await rub(on_screen(g.mould.global_position + Vector3(0, .7, 0)), func(): return g.piece != null)
				else:
					await run(.5)
			else:
				await squeeze(on_screen(g.piece.global_position + Vector3(-.3 + .12 * (step % 6), .1, .4)), .1)
		check(g.view == "press" and Rules.matches(g.pet.spec, want), "a waxed star with rhinestones and a crown, by the hints")

	# wrong orders and time
	g.save.rush = 14
	g.rush(14)
	await until(func(): return g.active.size() == 3)
	var wrong := Squishy.new(Game.plain({"base": "butter", "color": "rouge" if g.active[0].fill.color != "rouge" else "rose"}, "pot"))
	if not g.active.any(func(o): return Rules.matches(wrong.spec, o)):
		check(not g.serve(wrong), "a wrong squishy is refused")
	wrong.free()
	g.pause(true)
	var t := g.left
	await run(1)
	check(g.left == t, "the clock stops during a pause")
	g.pause(false)
	g.left = .1
	await run(.3)
	check(g.over and g.save.rush == 14, "time runs out")
	g.home()
	await run(.2)
	DirAccess.remove_absolute(path)
	print("play test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
