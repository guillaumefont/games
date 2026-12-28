extends SceneTree
## Plays the real scene with a finger: a whole rush of slime pots, then a rich dumpling in casual mode,
## the wax, the shelf, the clock running out, the phone's vibration.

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
		slide(c + Vector2(cos(i * .7), sin(i * .7)) * 45)
		g.tick(.03)
		if done.call():
			break
	finger(c, false)
	await run(.2)


## Where a point of the world is on the screen.
func on_screen(p: Vector3) -> Vector2:
	var s := g.stage
	var v := s.cam.global_transform.affine_inverse() * p
	var k := s.eye.distance_to(s.look) / -v.z * s.px
	return Vector2(root.get_visible_rect().size.x / 2 + v.x * k, s.cy - v.y * k)


func press(key: String) -> void:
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

	# a whole rush
	g.hud.map()
	g.hud.brief(0)
	g.rush(0)
	await run(.5)
	check(g.active.size() == 3 and g.table == null, "rush 1: three orders, only the bowl")
	for k in 3:
		for step in 8:
			var h := g.hud.hint_for(g.order())
			if h == "":
				await rub(on_screen(g.bowl.global_position), func(): return g.bowl.mix >= 1)
			else:
				await press(h)
			if g.view == "press":
				break
		check(g.view == "press", "pot %d reaches the customer" % (k + 1))
		await run(.8)
		await squeeze(on_screen(g.pet.global_position + Vector3(0, .1, 0)), .4)
		await run(1.4)
	check(g.over and g.save.rush == 1 and int(g.save.stars[0]) == 3, "rush 1 won with 3 stars")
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
	for b in ["base_clear", "color_orange", "glitter", "beads"]:
		await press(b)
	await rub(on_screen(g.bowl.global_position), func(): return g.bowl.mix >= 1)
	await press("reserve")
	await press("tab_table")
	await run(1)
	await press("type_mini")
	await press("skin_clear")
	await rub(on_screen(g.table.global_position), func(): return g.table.stage == "fill")
	check(g.table.stage == "fill", "the dough is rolled")
	await press("stock_0")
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
	check(g.table.stage == "deco", "pleated shut")
	for i in 5:
		var p := on_screen(g.table.sq.global_position + Vector3(-.3 + i * .15, .2, .4))
		await squeeze(p, .1)
	check(g.table.sq.spec.strass.size() == 5, "five rhinestones")
	await press("wax")
	check(g.table.sq.wax_on, "waxed")
	await press("serve")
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

	# wrong orders and time
	g.save.rush = 9
	g.rush(9)
	await run(.2)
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
	check(g.over and g.save.rush == 9, "time runs out")
	g.home()
	await run(.2)
	DirAccess.remove_absolute(path)
	print("play test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
