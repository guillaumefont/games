extends SceneTree
## Every menu scrolls with a finger dragged on its tiles (Guillaume, 2026-12-07: "I cannot scroll the
## track selection"). On a phone, Godot's ScrollContainer starts a drag from the press its children
## pass up to it, so a press on a tile must reach the scroll, a tap must still pick the tile, and the
## garage's car carousel keeps its own sideways swipe.

var fails := 0
var g: Game
var f := 0
var got := []
var left: Control
var step := 0
var screens := [
	["Garage", "garage", null],
	["Settings", "settings", null],
]


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	Save.reset()
	Save.set_setting("tutorial_done", true)
	g = load("res://scenes/main.tscn").instantiate()
	g.autoplay = true
	root.add_child(g)


func find(n: Node, cond: Callable) -> Array:
	var out := []
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_front()
		if cond.call(c):
			out.append(c)
		stack.append_array(c.get_children())
	return out


func press(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = p
	e.global_position = p
	root.push_input(e, true)


func _process(_d: float) -> bool:
	f += 1
	if f == 1:
		g.hud.animate_screens = false  # taps right after a screen opens; the stripes get their own check below
	if f < 3:
		return false
	if step < screens.size():
		var s: Array = screens[step]
		if f % 3 == 0:
			g._on_action(s[1], s[2])  # the screen is built; let a frame pass so it settles
			return false
		if f % 3 == 1:
			return false
		var sc: ScrollContainer = find(g.hud.screen, func(n): return n is ScrollContainer).front()
		var stops := find(sc, func(n): return n is Control and n != sc and n.mouse_filter == Control.MOUSE_FILTER_STOP and not n.has_meta("own_drag"))
		check(stops.is_empty(), "%s: nothing in the scroll swallows a finger drag (%s)" % [s[0], str(stops.map(func(n): return n.get_class()))])
		var r := sc.get_global_rect()
		var btns := find(sc, func(n): return n is Button and not n.disabled and r.encloses(n.get_global_rect()))
		if btns.is_empty():
			check(false, "%s: has a button to press" % s[0])
		else:
			got.clear()
			var cb := func(ev): got.append(ev)
			sc.gui_input.connect(cb)
			press(btns[0].get_global_rect().get_center(), true)
			check(got.size() == 1, "%s: a press on a tile reaches the scroll" % s[0])
			sc.gui_input.disconnect(cb)
			g._on_action("menu", null)  # drop the half-press
		step += 1
		f = 2
		return false
	# a tap still picks a circuit: the drift race list, a tap on the first circuit
	if step == screens.size():
		Save.set_setting("world", "tarmac")
		g._on_action("pick", "drift_race")
		step += 1
		return false
	if step == screens.size() + 1:
		step += 1
		return false
	if step == screens.size() + 2:
		# the track picker flips one circuit at a time (Guillaume, 2026-12-12): a tap on its right
		# side shows the next circuit, its big button opens what comes next
		var pick := find(g.hud.screen, func(n): return n.has_meta("own_drag"))
		check(pick.size() == 1 and pick[0].mouse_filter == Control.MOUSE_FILTER_STOP, "the track picker keeps its own swipe")
		var v0 := g.track_view
		var pr: Rect2 = pick[0].get_global_rect()
		press(Vector2(pr.end.x - 30.0, pr.get_center().y), true)
		press(Vector2(pr.end.x - 30.0, pr.get_center().y), false)
		check(g.track_view == (v0 + 1) % Tracks.in_world(str(Save.setting("world", "tarmac"))).size(), "a tap on the right flips to the next circuit (%d -> %d)" % [v0, g.track_view])
		# one flip at a time (Guillaume, 2026-12-14: flipping "happens too quickly"): a second tap while
		# the circuit is still gliding in does not skip on
		pick = find(g.hud.screen, func(n): return n.has_meta("own_drag"))
		pr = pick[0].get_global_rect()
		press(Vector2(pr.end.x - 30.0, pr.get_center().y), true)
		press(Vector2(pr.end.x - 30.0, pr.get_center().y), false)
		check(g.track_view == (v0 + 1) % Tracks.in_world(str(Save.setting("world", "tarmac"))).size(), "a second tap mid-glide does not skip a circuit (%d -> %d)" % [v0, g.track_view])
		var go := find(g.hud.screen, func(n): return n is Button and n.has_meta("cta"))
		var before := g.hud.screen
		press(go[0].get_global_rect().get_center(), true)
		press(go[0].get_global_rect().get_center(), false)
		check(g.hud.screen != before, "the Race button opens what comes next")
		# the garage carousel keeps its swipe
		g._on_action("garage", null)
		var car := find(g.hud.screen, func(n): return n.has_meta("own_drag"))
		check(car.size() == 1 and car[0].mouse_filter == Control.MOUSE_FILTER_STOP, "the garage car carousel keeps its own swipe")
		# the main menu (2026-12-08) fits the screen and does not scroll: a tap on a row picks it
		g._on_action("menu", null)
		step += 1
		return false
	if step == screens.size() + 3:
		var rows := find(g.hud.screen, func(n): return n is Home.Row)
		check(rows.size() == 3, "the main menu shows Race, Score Attack and the garage")
		if rows.size() > 0:
			var before := g.hud.screen
			press(rows[0].get_global_rect().get_center(), true)
			press(rows[0].get_global_rect().get_center(), false)
			check(g.hud.screen != before, "a tap on Race opens its track picker")
		# the stripes between screens (Wipe): the next screen is current at once, taps wait until the
		# stripes have met, the left screen is gone once they have
		g.hud.animate_screens = true
		left = g.hud.screen
		g._on_action("settings", null)
		check(g.hud.screen != left and is_instance_valid(left) and g.hud._wipe != null and g.hud._wipe.covering(), "leaving a screen starts the stripes over it")
		step += 1
		f = 100
		return false
	if step == screens.size() + 4:
		var now := g.hud.screen
		if f == 102:  # laid out, the stripes still closing
			var b: Button = find(now, func(n): return n is Button)[0]
			press(b.get_global_rect().get_center(), true)
			press(b.get_global_rect().get_center(), false)
			check(g.hud._wipe.covering() and g.hud.screen == now, "a tap before the stripes meet presses nothing unseen")
		if f < 1000 and is_instance_valid(g.hud._wipe):
			return false
		check(not is_instance_valid(left) and not is_instance_valid(g.hud._wipe), "the stripes part and the old screen is gone")
		g._on_action("garage", null)
		var w0 := g.hud._wipe
		g._on_action("menu", null)
		check(g.hud._wipe == w0 and w0.next == g.hud.screen, "changing again mid-move opens on the newest screen")
		g._on_action("garage", null)
		g.hud._end_wipe()
		g._on_action("garage_model", 1)
		check(not is_instance_valid(g.hud._wipe) or g.hud._wipe.is_queued_for_deletion(), "flipping cars runs no stripes")
		g.start_race(Tracks.ALL[0], {"mode": "drift"})
		g._pause()
		g._resume()
		check(g.hud._wipe == null and g.hud.screen == null, "resume clears the road at once")
		print("FAILED: %d" % fails if fails else "ALL PASSED")
		quit(1 if fails else 0)
		step += 1
	return false
