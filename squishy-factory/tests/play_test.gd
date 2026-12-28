extends SceneTree
## Plays the real scene with a finger: a whole rush of slime pots along the production line, then the machines
## that work alone, a rich dumpling, a foam cat, the wax, the shelf, the clock running out, the vibration.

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


## The things of the trays that can be seen.
func shown() -> Array:
	var all := []
	for j in g.jobs:
		all += j.things().filter(func(x): return x.visible)
	return all


## Lets time go until something is true.
func until(done: Callable, most := 12.0) -> bool:
	for i in int(most / .04):
		if done.call():
			await process_frame
			return true
		g.tick(.04)
	await process_frame
	return done.call()


## Waits until the belt has stopped at a station.
func at(id: String, what := "") -> void:
	check(await until(func(): return g.view == id and g._ride.is_empty() and g._swap <= 0), what if what else "the belt goes on to " + id)


## Taps a station in the little line.
func jump(id: String) -> void:
	await press("to_" + id)
	await at(id, "a tap leads to " + id)


## Makes the chosen order with the hints only, up to the customer.
func follow(o: Dictionary, most := 60) -> void:
	for step in most:
		if g.view == "press" and g._ride.is_empty():
			return
		if g._ride or g._auto >= 0 or g._dip >= 0 or g.view in ["shop", "press"]:
			await run(.3)
			continue
		var h := g.hud.hint_for(o)
		if h == "pour":
			await hold("pour", 1.65)
		elif h:
			await press(h)
		elif g.view == "paint":
			await draw_face()
		elif g.piece:
			await squeeze(on_screen(g.piece.global_position + Vector3(-.3 + .12 * (step % 6), .1, .4)), .1)
		elif g.view == "moulds":
			if g.mould.stage == "pull":
				await rub(on_screen(g.mould.global_position + Vector3(0, .7, 0)), func(): return g.piece != null)
			else:
				await run(.5)
		elif g.view == "dumplings":
			if g.table.stage == "roll":
				await rub(on_screen(g.table.global_position), func(): return g.table.stage == "fill")
			else:
				await pleat()
		elif g.bowl.pouring():
			await fill_bowl()
		elif g.view == "mixer":
			await rub(on_screen(g.bowl.global_position), func(): return g.bowl.mix >= 1)
		else:
			await rub(on_screen(g.bowl.global_position), func(): return g.bowl.spread >= 1)


func hold(key: String, time: float) -> void:
	var b: Button = g.hud._marks[key]
	b.button_down.emit()
	await run(time)
	b.button_up.emit()
	await process_frame


func pleat() -> void:
	await run(.3)
	if g.table == null:   # already shut
		return
	var dots := g.table._dots.duplicate()
	if dots.is_empty():   # already closing
		return
	finger(on_screen(dots[0].global_position), true)
	for d in dots:
		slide(on_screen(d.global_position))
	finger(Vector2.ZERO, false)
	await run(.2)


## Two eyes and a smile, with the finger.
func draw_face() -> void:
	var o := g.piece.global_position
	for x in [-.3, .3]:
		await squeeze(on_screen(o + Vector3(x, .2, .6)), .1)
	finger(on_screen(o + Vector3(-.2, -.1, .6)), true)
	for i in 9:
		slide(on_screen(o + Vector3(-.2 + i * .05, -.1 - .1 * sin(i * PI / 8), .6)))
	finger(Vector2.ZERO, false)
	await run(.1)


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
	await press("vibration")
	for kind in Feel.KINDS:
		await press("feel_" + kind)
		await run(4)
		c = on_screen(g.pet.global_position)
		buzz.clear()
		finger(c, true)
		await run(1.6)
		var force: Array = buzz[0][2]
		var top := force.find(force.max())
		check(buzz.size() == 1 and buzz[0][0] == "curve", "%s: a press is one vibration, without a seam" % kind)
		check(force[0] < force[top] * .5 and force[-1] < force[top] * .15 and top > 3, "it swells, then fades as the squishy gets compact, in %d ms" % buzz[0][1])
		if kind != "paste":
			check(range(1, force.size()).all(func(k): return absf(force[k] - force[k - 1]) < .1), "without any leap")
		for k in 12:
			slide(c + Vector2(6 * k, 0))
			await run(.05)
		check(buzz.size() > 2, "a finger that moves is felt again")
		finger(c, false)
		await run(.05)
		check(buzz[-1][0] == "stop", "silence as soon as it leaves")
		buzz.clear()
		await run(2)
		check(buzz.is_empty(), "nothing while the squishy takes its shape again")
	var curve := Feel.curve_of(g.pet.soft, 0)
	check(Feel.yes(1) == true and Feel.yes(0) == false and Feel.yes(true) == true and Feel.yes(null) == null, "a Java yes is read as a yes")
	var grains := Feel.pulses(curve)
	check(grains.size() > 12 and grains.all(func(x): return x[0] > 0) and grains[1][0] > 0 and grains[-2][0] > grains[grains.size() / 4 / 2 * 2 + 1][0], "grains without the phone's help: short pulses, then further apart")
	var cuts := Feel.cuts(curve.map(func(f): return [20, f]))
	check(cuts[0] == 0 and cuts.size() == curve.size() * 2 + 1 and cuts.all(func(x): return x >= 0) and cuts.max() <= 20, "a motor with one strength gets it dosed by short cuts")
	await press("feel_wave")
	await press("feel_ok")
	check(g.save.feel == "wave" and g.hud._marks.has("version"), "the chosen one is kept")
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

	# a whole rush
	g.hud.map()
	g.hud.brief(0)
	g.rush(0)
	await run(.5)
	check(g.view == "shop" and g.active.is_empty() and g.left == g.total, "rush 1 starts in the shop, the clock waits")
	check(g.stage.where.keys() == ["vats", "colors", "mixer", "press"], "the line is short at first")
	check(await until(func(): return g.shop.reader() != {}), "a customer leafs through the catalogue")
	check(await until(func(): return g.active.size() == 1), "then orders")
	await at("vats", "and the line starts")
	for k in 3:
		check(await until(func(): return g.order() != null and g.view == "vats"), "order %d" % (k + 1))
		await follow(g.order())
		check(g.view == "press", "pot %d reaches the customer" % (k + 1))
		await run(.5)
		await squeeze(on_screen(g.pet.global_position + Vector3(0, .1, 0)), .4)
		await run(1.6)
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
	check(g.colors().size() == Rules.COLORS.size() and g.has("wax") and g.jobs.size() == 3, "casual opens every option, with three trays")
	check(g.stage.where.size() == 14, "and every station made so far, on two lines")
	await at("start")
	check(g.refusal("wax") != "" and g.refusal("mixer") != "" and g.refusal("glitter") != "", "a station with nothing to do there says why")

	# a tray each: the mixer works on one while another is on the belt
	for c2 in ["bleu", "orange"]:
		await at("start")
		await press("go_slime")
		await at("vats")
		check(not g.hud._marks.has("to_moulds") and g.hud._marks.has("to_mixer"), "the slime line shows its own stations only")
		await press("base_clear")
		await run(.5)
		check(g.bowl.poured == 0 and g.bowl.pouring(), "nothing pours before the finger")
		await fill_bowl()
		check(g.bowl.poured == 1, "slime pours under the finger")
		await at("colors")
		await press("color_" + c2)
		await fill_bowl()
		await at("mixer")
		await press("park")
		check(g.job.busy() and g.refusal("glitter") != "", "the mixer works alone, its tray stays there")
		if c2 == "bleu":
			await press("other")
	check(g.sel == 1 and g.jobs[0].busy() and g.jobs[1].busy(), "two trays, two mixers")
	check(shown() == [g.bowl], "only the chosen tray is on the belt")
	check(await until(func(): return g.jobs[0].ready, 20), "a card says when its tray is ready")
	check(g.jobs[0].bowl.mix == 1 and not g.jobs[0].bowl.kept, "mixed even all over")
	g.pick(0)
	await at("glitter", "a tap on the card takes it back, and the belt goes on")
	check(g.bowl.fill.color == "bleu" and g.jobs[1].bowl.fill.color == "orange" and shown() == [g.bowl], "each tray keeps its own slime")
	g.pick(1)
	check(await until(func(): return g.sel == 1 and g._swap <= 0), "back to the other")
	await at("glitter")
	check(g.bowl.fill.color == "orange" and g.jobs[0].at == "glitter", "the first one waits where it was left")

	# a rich mini dumpling
	await press("glitter")
	await press("beads")
	check(not g.finished(), "the bits must go in first")
	await rub(on_screen(g.bowl.global_position), func(): return g.bowl.spread >= 1)
	await press("next")
	await at("dumplings")
	await press("type_mini")
	await press("skin_clear")
	await rub(on_screen(g.table.global_position), func(): return g.table.stage == "fill")
	check(g.table.stage == "fill", "the dough is rolled")
	await press("stock_0")
	check(g.stock.size() == 1 and g.bowl.fill.base == null, "the slime of the tray becomes a filling")
	await hold("pour", 1.65)
	check(Rules.fill_score(g.table.amount) == 1, "filled right")
	await press("fold")
	await pleat()
	await at("charms")
	check(g.piece != null and g.table == null, "pleated shut, on its plate")
	for i in 5:
		await squeeze(on_screen(g.piece.global_position + Vector3(-.3 + i * .15, .2, .4)), .1)
	check(g.piece.spec.strass.size() == 5, "five rhinestones")
	await press("next")
	await at("wax")
	await press("wax")
	await at("press")
	check(g.pet.wax_on, "on the pedestal, wax whole")
	await squeeze(on_screen(g.pet.global_position), 2.5)
	check(not g.pet.wax_on, "the wax cracks when pressed")
	g.keep()
	g.hud.shelf()
	await run(.1)
	check(g.save.shelf.size() == 1 and g.save.shelf[0].type == "mini", "kept on the shelf")
	var kept := Squishy.new(JSON.parse_string(JSON.stringify(g.save.shelf[0])))
	check(kept.wax_on and kept.spec.strass.size() == 5, "a kept squishy comes back whole, wax included")
	kept.free()
	g.hud._close_page()

	# a foam cat out of its mould, with a bow
	await press("again")
	await at("start")
	finger(Vector2(80, 400), true)
	finger(Vector2(80, 400), false)
	await at("moulds", "touching the foam side leads to its moulds at once")
	check(g.stage.cart < 0 and not g.hud._marks.has("to_vats") and g.hud._marks.has("to_paint"), "the foam line is the other way, with its own stations")
	await press("mould_star")
	await press("mould_cat")
	await press("foam_menthe")
	await hold("pour", 1.65)
	await press("heat")
	var baking := g.sel
	await press("other")
	check(await until(func(): return g.sel != baking and g._swap <= 0) and g.jobs[baking].busy(), "the oven works alone")
	check(await until(func(): return g.jobs[baking].ready), "the foam rises")
	g.pick(baking)
	await at("moulds")
	await rub(on_screen(g.mould.global_position + Vector3(0, .7, 0)), func(): return g.piece != null)
	check(g.piece != null and g.piece.spec.type == "cat" and Rules.care(g.piece.spec) == 1, "the cat comes out of its mould")
	await at("paint")
	check(not g.finished(), "it has no face yet")
	await press("pen_cheek")
	await press("pen_ink")
	await draw_face()
	check(g.piece.spec.paint.size() == 3 and g.piece.paint._image.get_used_rect().has_area(), "a finger draws its face")
	await press("next")
	await at("charms")
	await press("deco_bow")
	await squeeze(on_screen(g.piece.global_position + Vector3(-.2, .3, .5)), .1)
	check(g.piece.spec.charm != null and g.piece.spec.charm.kind == "bow", "with a bow")
	kept = Squishy.new(JSON.parse_string(JSON.stringify(g.piece.spec)))
	check(kept._charm != null and kept.paint.strokes.size() == 3, "the bow and the face are kept too")
	kept.free()

	# rich orders can be made by following the hints
	g.save.rush = 14
	for want in [{"type": "star", "fill": {"base": "foam", "color": "lilas", "glitter": false, "beads": false}, "skin": {"color": "lilas", "clear": false}, "strass": true, "charm": "crown", "wax": true},
		{"type": "dum", "fill": {"base": "butter", "color": "bleu", "glitter": false, "beads": true}, "skin": {"color": "rose", "clear": false}, "strass": false, "charm": null, "wax": true}]:
		g.rush(14)
		g.shop.open([want], 0)
		g.queue = []
		await until(func(): return g.active.size() == 1)
		await follow(want)
		check(g.view == "press" and g.pet and Rules.matches(g.pet.spec, want), "made by the hints: " + ", ".join(Rules.words(want)))

	# wrong orders and time
	g.save.rush = 14
	g.rush(14)
	await until(func(): return g.active.size() == 3)
	var wrong := Squishy.new(Game.plain({"base": "butter", "color": "rouge" if g.active[0].fill.color != "rouge" else "rose"}, "pot"))
	if not g.active.any(func(o): return Rules.matches(wrong.spec, o)):
		check(not g.serve(wrong), "a wrong squishy is refused")
	wrong.free()
	var mine := g.job
	check(g.serve(Squishy.new(Rules.spec_of(g.active[2]))) and g.job == mine and g.sel > 0, "made for one, right for another: the trays change customers")
	g.pause(true)
	var t := g.left
	await run(1)
	check(g.left == t, "the clock stops during a pause")
	g.pause(false)
	g.left = .1
	await run(.3)
	check(g.over and g.save.rush == 14 and g.jobs.size() == g.active.size(), "time runs out")
	g.home()
	await run(.2)
	DirAccess.remove_absolute(path)
	print("play test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
