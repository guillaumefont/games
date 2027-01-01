extends SceneTree
## The whole game, headless: the drift tutorial, the menus, the garage, Score Attack and a drift
## race to their results, and an old save from before Skidit was drift only. The player's car
## drives itself.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func run_until(g: Game, cond: Callable, max_t: float) -> float:
	var t := 0.0
	while t < max_t and not cond.call():
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	return t


func _initialize() -> void:
	seed(7)
	Save.reset()
	var g: Game = load("res://scenes/main.tscn").instantiate()
	g.autoplay = true
	root.add_child(g)
	_g = g


var _g: Game
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var g := _g
	check(g.state == "menu" and g.hud.screen != null, "opens on the menu (first launch: the tutorial offer)")

	# the tutorial, driven by the autopilot: every step must be reachable
	g._on_action("tutorial", null)
	check(g.tut != null and g.hud.coach_card.visible == false, "tutorial starts")
	var steps_seen := {}
	var tt := 0.0
	while tt < 240.0 and g.state == "race":
		g._process(1.0 / 30.0)
		tt += 1.0 / 30.0
		steps_seen[g.tut.step] = true
	print("     tutorial steps reached: %s in %.0f s" % [str(steps_seen.keys()), tt])
	check(g.state == "results" and g.tut.done, "tutorial completed by the autopilot")
	check(Save.setting("tutorial_done", false), "tutorial remembered as done")
	g._on_action("menu", null)
	# drift only (Guillaume, 2026-12-12: "Remove"): the main menu is Race, Score Attack and the garage,
	# and the daily challenge (2027-01-01)
	var rows: Array = g._home_rows()
	check(rows.map(func(r): return r.title) == ["Race", "Score Attack", "Daily", "Garage"], "the main menu: %s" % str(rows.map(func(r): return r.title)))
	var shared := Tracks.ALL.filter(func(d): return not Tracks.dedicated(d))
	var dirt_only := Tracks.ALL.filter(func(d): return Tracks.dedicated(d) and Tracks.surface(d) == "gravel")
	check(shared.size() == 5 and dirt_only.size() >= 3 and Tracks.ALL.filter(func(d): return Tracks.surface(d) == "ice").size() >= 3 and Tracks.listed().size() == Tracks.ALL.size() * 2, "the five shared drift tracks, %d dirt-only and the ice ones, both ways round" % dirt_only.size())
	check(not Tracks.variants().has("timberflick-dirt") and Tracks.variants().has("timberflick-r") and Tracks.variants().has("mesa-dirt-r"), "a dirt-only track has no other version; the shared ones keep theirs")
	# a save from before (records, medals, ghosts, cup trophies, a level; old circuit ids) still loads
	Save.set_v("records", "pines", 61.0)
	Save.set_v("records", "driftpark", 58.0)
	Save.set_v("medals", "canyon/easy", true)
	Save.set_v("medals", "driftpark/pro", true)
	Save.set_v("ghosts", "driftpark", PackedVector3Array([Vector3(1, 2, 3)]))
	Save.set_v("cups", "club", 3)
	Save.set_v("cup_levels", "national/pro", 2)
	Save.set_setting("level", "pro")
	Save.flush()
	Save._cfg = null  # read it back from the file, as at launch
	g.show_menu()
	for k in ["drift", "drift_race"]:
		g._on_action("pick", k)
		check(g.hud.screen != null, "%s track picker opens with an old save" % k)
	g._on_action("menu", null)
	check(Tracks.by_id("pines").id == Tracks.ALL[0].id and g._home_rows().size() == 4, "an old circuit id from a save falls back to a drift track")
	for sec in ["records", "medals", "ghosts", "cups", "cup_levels"]:
		Save.cfg().erase_section(sec)
	# worlds (Guillaume, 2026-12-16: "pick the world first", then "quite tedious" to go between worlds):
	# Race / Score Attack open the track screen with the worlds as tabs; a world lists its own tracks,
	# and a track's car pick offers its world's two classes only, every car, to race or to buy
	var saved_model = Save.setting("car_model", 0)
	g._on_action("pick", "drift_race")
	check(g.hud.screen != null and g.hud.screen.find_children("*", "", true, false).filter(func(n): return n is Game.BigTab and Sim.WORLDS.has(n.key)).size() == 3, "the track screen has Tarmac, Dirt and Ice tabs")
	# reverse is an option on the circuit, not a circuit of its own (Guillaume, 2026-12-17)
	var n0 := Tracks.in_world(str(Save.setting("world", "tarmac"))).size()
	var tv := g.track_view
	g._on_action("way", ["drift_race", "reverse"])
	var ways: Array = g.hud.screen.find_children("*", "", true, false).filter(func(n): return n is Game.BigTab and n.key in ["forward", "reverse"])
	var cta: Array = g.hud.screen.find_children("*", "", true, false).filter(func(n): return n is Button and n.has_meta("cta"))
	check(ways.size() == 2 and ways[1].on and g.track_view == tv and Tracks.in_world(str(Save.setting("world", "tarmac"))).size() == n0, "a Forward / Reverse switch flips the shown circuit's way round, no new circuit")
	g._on_action("choose", ["drift_race", Tracks.way(Tracks.in_world(str(Save.setting("world", "tarmac")))[tv], true)])
	check(g.car_pick.id.ends_with("-r"), "the reverse way goes on to the car pick (%s)" % g.car_pick.id)
	g._on_action("way", ["drift_race", "forward"])
	g._on_action("pick", "drift_race")
	g._on_action("world", ["drift_race", "gravel"])
	check(Save.setting("world", "") == "gravel" and Tracks.in_world("gravel").size() == 8 and Tracks.in_world("gravel").has("mesa-dirt") and Tracks.in_world("gravel").has("moorsnake")
		and Tracks.in_world("tarmac").size() == 5 and not Tracks.in_world("tarmac").has("moorsnake") and Tracks.in_world("ice").size() == 3
		and not Tracks.in_world("tarmac").has("mesa-r") and Tracks.way("mesa-dirt", true) == "mesa-dirt-r" and Tracks.way("mesa-r", false) == "mesa", "each world lists its own tracks (%d / %d / %d)" % [Tracks.in_world("tarmac").size(), Tracks.in_world("gravel").size(), Tracks.in_world("ice").size()])
	for w in Sim.WORLDS:
		for id in Tracks.in_world(w):
			var d := Tracks.by_id(id)
			check(Tracks.surface(d) == w and g.cars_for(d).all(func(mi): return Sim.world_of(Sim.class_of(mi)) == w), "%s is on %s and offers %s cars only" % [id, w, w])
	var dirt_cars: Array = g.cars_for(Tracks.by_id("mesa-dirt-r"))
	check(dirt_cars.any(func(mi): return Sim.class_of(mi) == "rally") and dirt_cars.any(func(mi): return Sim.class_of(mi) == "buggy"), "a dirt track offers rally cars and buggies")
	check(dirt_cars.size() == Sim.CLASS_MODELS.rally.size() + Sim.CLASS_MODELS.buggy.size(), "the car pick lists every rally car and buggy, owned or not")
	g._on_action("choose", ["drift_race", "mesa-dirt-r"])
	check(g.car_pick.size() > 0, "two classes: the car pick opens")
	g._on_action("garage_class", "buggy")
	check(Sim.class_of(g.garage_view) == "buggy" and g.car_pick.size() > 0, "a class tab in the car pick jumps to the buggies")
	# buy a car on the spot: a dearer buggy, with the credits for it
	var to_buy: int = Sim.CLASS_MODELS.buggy[1]
	var cr0 := Garage.credits()
	Garage.add_credits(Garage.MODELS[to_buy].price)
	g._on_action("garage_model", 1)
	check(g.garage_view == to_buy and not Garage.owns(to_buy), "the next buggy is on sale in the car pick")
	g._on_action("garage_buy", null)
	check(Garage.owns(to_buy) and Garage.credits() == cr0 and g.car_pick.size() > 0, "bought in the car pick, still picking a car for the race")
	g._on_action("menu", null)
	g._on_action("car", ["drift", "mesa-dirt-r", Sim.CLASS_MODELS.buggy[0]])
	check(g.state == "race" and g.track_def.id == "mesa-dirt-r" and Tracks.surface(g.track_def) == "gravel" and Sim.class_of(g.player.model) == "buggy", "a buggy drifts the dirt version (%s)" % g.track_def.id)
	check(g.player.tun.loose < Sim.CLASSES.rally.loose and g.player.tun.top_k < 0.95, "a buggy is slipperier and slower than a rally car")
	g._on_action("quit", null)
	g._on_action("car", ["drift", "mesa", Sim.CLASS_MODELS.street[0]])
	check(g.state == "race" and g.track_def.id == "mesa" and Tracks.surface(g.track_def) == "tarmac", "a street car takes the tarmac (%s)" % g.track_def.id)
	g._on_action("quit", null)
	# a drift race is one class: a rally car races rally cars
	g._on_action("car", ["drift_race", "driftpark-dirt", Sim.CLASS_MODELS.rally[0]])
	var models := {}
	for c in g.race.cars:
		models[Sim.class_of(c.model)] = true
	check(models.keys() == ["rally"] and Tracks.surface(g.track_def) == "gravel", "a drift race in a rally car is all rally cars on dirt (%s on %s)" % [str(models.keys()), g.track_def.id])
	check(g.player.tun.get("loose", 0.0) > Sim.TUNING.loose, "the rally car grips the gravel better than a road car would")
	g._on_action("quit", null)
	# ice: studded ice cars and the ice-racing pickups
	var ice_d := Tracks.by_id("glacier-r")
	check(Tracks.dedicated(ice_d) and Tracks.surface(ice_d) == "ice" and Tracks.on_ground("glacier-r", "rally") == "glacier-r" and not Tracks.variants().has("glacier-dirt"),
		"an ice track has no dirt version and the car does not change its ground")
	check(not g.cars_for(Tracks.by_id("mesa")).any(func(mi): return Sim.world_of(Sim.class_of(mi)) == "ice"), "ice cars are not offered on the tarmac tracks")
	g._on_action("car", ["drift_race", "glacier-r", Sim.CLASS_MODELS.pickup[0]])
	models = {}
	for c in g.race.cars:
		models[Sim.class_of(c.model)] = true
	check(g.state == "race" and g.track_def.id == "glacier-r" and models.keys() == ["pickup"], "a drift race in a pickup is all pickups (%s on %s)" % [str(models.keys()), g.track_def.id])
	check(g.player.tun.get("ice", 0.0) > Sim.TUNING.ice and g.player.tun.ice < Sim.CLASSES.ice.ice, "pickups: studded, but heavier than the ice cars")
	g._on_action("quit", null)
	Save.set_setting("car_model", saved_model)
	# retired cars (the Formula, the old Rally) are never shown, and a save that had one picked gets a car of today
	for id in ["formula", "rally", "dart", "wedge", "proto", "pickup"]:
		var mi := Garage.MODELS.map(func(m): return m.id).find(id)
		Save.set_setting("car_model", mi)
		check(not Garage.browse_order().has(mi) and Garage.model_index() != mi and not Garage.MODELS[Garage.model_index()].get("retired", false),
			"the retired %s is gone from the garage" % id)
	check(not Sim.CLASSES.has("formula"), "no Formula class")
	Save.set_setting("car_model", saved_model)
	g._on_action("menu", null)

	# the garage: buy with credits (no upgrades since 2026-12-16), and the ratings reach the car on the road
	var kaiju := Garage.MODELS.map(func(m): return m.id).find("kaiju")
	Save.set_v("garage", "credits", 0)
	check(Garage.owns(Garage.STARTER) and not Garage.buy(kaiju), "starters are yours; no credits, no Kaiju")
	Garage.add_credits(Garage.MODELS[kaiju].price + 1000)
	check(Garage.buy(kaiju) and Garage.owns(kaiju) and Garage.credits() == 1000, "buying the Kaiju spends its price")
	for cls in Sim.CLASS_MODELS:
		var ms: Array = Sim.CLASS_MODELS[cls]
		var ok: bool = ms.size() >= 5 and Garage.MODELS[ms[0]].price == 0
		for k in range(1, ms.size()):
			var a: Dictionary = Garage.MODELS[ms[k - 1]]
			var b: Dictionary = Garage.MODELS[ms[k]]
			ok = ok and b.price > a.price and b.rating.pow + b.rating.ctl >= a.rating.pow + a.rating.ctl and not b.get("retired", false)
		check(ok, "%s: five or more cars, a free starter, each one dearer and stronger" % cls)
	# an old save: what it spent on upgrades and on the retired GTs comes back as credits
	var dart_i := Garage.MODELS.map(func(m): return m.id).find("dart")
	Save.set_v("garage", "up_dart", {"pow": 2, "ctl": 1})
	Save.set_v("garage", "owned", ["dart"])
	Save.set_v("garage", "credits", 500)
	Save.cfg().erase_section_key("garage", "worlds")
	Garage._migrate_worlds(Save.cfg())
	check(Garage.credits() == 500 + 1000 + 2000 + 1000 + Garage.MODELS[dart_i].price and Garage.owns(Garage.MODELS.map(func(m): return m.id).find("r10")), "an old save gets its upgrades and retired cars back as credits (%d) and keeps the Arches" % Garage.credits())
	Garage._migrate_worlds(Save.cfg())
	check(Garage.credits() == 500 + 4000 + Garage.MODELS[dart_i].price, "only once")
	Save.set_v("garage", "owned", ["kaiju"])
	Save.set_v("garage", "up_dart", {})
	Save.set_v("garage", "credits", 1000)
	# each drift rating moves the handling the way its name says (Sim.rating_tuning)
	var cr: Dictionary = Sim.CLASS_RATING.street
	var t0: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(t0, cr, "street")
	var tp: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(tp, {"pow": cr.pow + 3, "ang": cr.ang, "ctl": cr.ctl}, "street")
	var ta: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(ta, {"pow": cr.pow, "ang": cr.ang + 3, "ctl": cr.ctl}, "street")
	var tc: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(tc, {"pow": cr.pow, "ang": cr.ang, "ctl": cr.ctl + 3}, "street")
	check(is_equal_approx(t0.accel, Sim.TUNING.accel) and is_equal_approx(t0.drift_delay, Sim.TUNING.drift_delay), "a car rated as its class drives as the class is tuned")
	check(tp.accel > t0.accel and tp.top_k > t0.top_k, "Power: more pull and top speed")
	check(ta.spin > t0.spin and ta.slide < t0.slide and ta.catch < t0.catch, "Angle: a wider slide that lasts longer")
	check(tc.drift_delay < t0.drift_delay and tc.grip_g > t0.grip_g, "Control: breaks loose on demand, follows its nose")
	Garage.choose(kaiju)
	g.pick_class = ""
	g._on_action("drift_race", "driftpark")
	check(g.player.model == kaiju and g.player.tun.grip_g > g.race.tun.grip_g and g.player.tun.top_k > 1.0, "the Kaiju races with its ratings (grip %.2f vs %.2f)" % [g.player.tun.grip_g, g.race.tun.grip_g])
	var rival_st := true
	for c in g.race.cars:
		rival_st = rival_st and Sim.class_of(c.model) == "street"
	check(rival_st, "a drift race in a street car is against street cars")
	var c0 := Garage.credits()
	g.show_results()
	check(Garage.credits() > c0 and Garage.race_pay(1) > Garage.race_pay(4) and Garage.race_pay(4) > 0, "a drift race pays credits (%d)" % [Garage.credits() - c0])
	g._on_action("garage", null)
	check(g.hud.screen != null, "the garage opens")
	# browsing: every car once, class by class; the layout is the same for every car, owned or not
	var bo := Garage.browse_order()
	check(bo.size() == Garage.MODELS.filter(func(m): return not m.get("retired", false)).size() and Sim.class_of(bo[0]) == Sim.class_of(bo[1]), "the garage shows every car, class by class")
	g._on_action("garage_class", "rally")
	check(Sim.class_of(g.garage_view) == "rally", "a class chip jumps to that class")
	g._on_action("garage_class", "ice")
	check(Sim.world_of(Sim.class_of(g.garage_view)) == "ice", "a world chip jumps to that world")
	var dart := Garage.MODELS.map(func(m): return m.id).find("talon")
	var layouts := []
	for mi in [Garage.STARTER, dart]:
		g.garage_view = mi
		g.show_garage()
		# the screen's column: each row's height, top to bottom
		var ys := []
		var stack: Array[Node] = [g.hud.screen]
		while not stack.is_empty():
			var n: Node = stack.pop_front()
			if n is VBoxContainer and n.get_child_count() > 6:
				for c in n.get_children():
					ys.append(roundi((c as Control).get_combined_minimum_size().y))
				break
			stack.append_array(n.get_children())
		layouts.append(ys)
	check(not Garage.owns(dart) and layouts[0].size() > 6 and layouts[0] == layouts[1], "an owned car and one for sale have the same layout")
	Save.set_setting("car_model", saved_model)
	g._on_action("menu", null)
	for k in Sim.CLASS_MODELS:
		check(Sim.CLASS_NAMES.has(k) and Sim.CLASSES.has(k), "class %s has a name and a feel" % k)
	g._on_action("menu", null)

	# the touch wheel: a quarter turn of the finger round it steers 3/4 right; let go, it centres
	g.autoplay = false
	g._on_action("drift", "driftpark")
	var c: Vector2 = g.hud.wheel.centre()
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = c + Vector2(0, -100)
	g._input(ev)
	for k in 10:
		var a := -PI / 2.0 + (k + 1) * (PI / 2.0) / 10.0
		var dr := InputEventScreenDrag.new()
		dr.index = 0
		dr.position = c + Vector2(cos(a), sin(a)) * 100.0
		g._input(dr)
	g.race.time = 0.5
	g._process(1.0 / 30.0)
	check(g.player.in_analog and absf(g.player.in_steer - 1.0) < 0.02, "touch wheel: finger level with the hub on the right is full right (%.2f)" % g.player.in_steer)
	var top := InputEventScreenDrag.new()
	top.index = 0
	top.position = c + Vector2(3, -100)
	g._input(top)
	g._process(1.0 / 30.0)
	check(absf(g.player.in_steer) < 0.1, "positional: finger back on top is straight again (%.2f)" % g.player.in_steer)
	ev = ev.duplicate()
	ev.pressed = false
	g._input(ev)
	for k in 9:
		g._process(1.0 / 30.0)
	check(absf(g.player.in_steer) < 0.05, "let go: the wheel springs back (%.2f after 0.3 s)" % g.player.in_steer)
	# a hard wall knock: a short bump, then calm (the shake used to never stop)
	# (from a standstill on the start straight, so the steering test above can't knock it into another wall)
	g.player.idx = 0
	Sim.reset_car(g.race.track, g.player)
	g.player.hit = 1.0
	for k in 30:
		g._process(1.0 / 30.0)
	check(g.world.shake == 0.0 and g.player.hit == 0.0, "a wall knock's camera bump is over within a second")
	g.autoplay = true
	g._on_action("quit", null)

	# into a race from the car pick: the intro drives the car to its place, then the countdown
	for skipped in [false, true]:
		g._on_action("choose", ["drift_race", "harbourhook"])
		g._intro_from = {"at": Vector2(360, 440), "px": 90.0}
		g._on_action("car", ["drift_race", "harbourhook", Garage.model_index()])
		g._intro_from = {}
		var place := Sim.Car.new()
		Sim.place_on_grid(g.race.track, place, g.race.cars.find(g.player))
		var menu: Control = g.intro.curtain
		var mine: Array = g.world.view3d._cars.filter(func(e): return e[0] == g.player)[0]
		var most_roll := 0.0
		while g.intro.t < Intro.LEAVE_AT - 0.1:
			var till := g.intro.t + 0.1
			run_until(g, func(): return g.intro.t > till, 1.0)
			g.world.view3d._process(1.0 / 30.0)
			most_roll = maxf(most_roll, absf(mine[3].roll) + absf(mine[3].pitch))
		check(most_roll == 0.0 and mine[1].get_meta("menu", 0.0) == 1.0,
			"intro: the 3D car is level and in the flat car's colours while that fades over it")
		run_until(g, func(): return g.intro.t > 1.0, 3.0)
		var away := Vector2(g.player.x - place.x, g.player.y - place.y).length()
		check(g.state == "intro" and g.player.s > 10.0 and away > 20.0 and not g.hud.race_ui.visible, "intro: the car drives up to the grid (%.0f m to go)" % away)
		g.world.view3d._process(1.0 / 30.0)
		var odd := g.world.view3d.find_children("*", "CPUParticles3D", true, false) + g.world.view3d.find_children("*", "GPUParticles3D", true, false)
		check(g.world.view3d.env.sky == null and odd.is_empty(), "intro: no engine sky or 3D particles (green on a phone)")
		var intro := g.intro
		if skipped:
			var tap := InputEventScreenTouch.new()
			tap.pressed = true
			g._input(tap)
		else:
			run_until(g, func(): return g.state != "intro", 6.0)
		check(g.state == "race" and g.race.time < -2.9 and g.hud.race_ui.visible and Vector2(g.player.x - place.x, g.player.y - place.y).length() < 0.01 and g.player.s == 0.0,
			"intro %s: in its place for the countdown" % ("skipped by a tap" if skipped else "over"))
		run_until(g, func(): return g.race.time > 0.0, 6.0)
		check(g.intro == null and g.world.view3d.intro == null and (not is_instance_valid(menu) or menu.is_queued_for_deletion()), "intro: nothing of it is left at the start")
		# never nearer than the race's camera, never up to the horizon, once the 3D car shows
		g.world.view3d._process(1.0 / 30.0)
		var own := g.world.view3d.cam
		var car_at := Vector3(g.player.x, g.player.z + 0.6, g.player.y)
		var view := g.get_viewport().get_visible_rect().size
		var nearest := INF
		var highest := -INF
		for k in 38:
			intro.t = Intro.LEAVE_AT + 0.1 * k
			var p := intro.pose(own.transform, deg_to_rad(own.fov), view)
			var xf: Transform3D = p[0]
			nearest = minf(nearest, xf.origin.distance_to(car_at) / own.position.distance_to(car_at))
			highest = maxf(highest, rad_to_deg(asin((xf.basis * Vector3(0.0, tan(p[1] * 0.5), -1.0)).normalized().y)))
		check(nearest > 0.97 and highest < -8.0, "intro: the camera keeps its distance (%.2f of the race's) and looks down (%.0f deg at the top)" % [nearest, highest])
		g._on_action("quit", null)

	# the garage: models and paints; the paint goes on the car and colours the HUD
	Save.set_v("garage", "owned", ["kaiju", "box"])
	Garage.choose(Garage.STARTER)
	g._on_action("garage", null)
	g._on_action("garage_model", 1)
	g._on_action("garage_paint", 5)
	var box := Garage.MODELS.map(func(m): return m.id).find("box")
	check(Garage.model_index() == box and Ui.accent == Garage.PAINTS[5].color, "garage: model and paint saved, the HUD takes the paint")
	check(Garage.stripe_for(Garage.PAINTS[5].color) == Garage.PAINTS[5].color, "menu stripe: the car's paint")
	check(Garage.stripe_for(Garage.PAINTS[8].color) == Garage.STRIPE_DARK and Garage.stripe_for(Garage.PAINTS[9].color) == Garage.STRIPE_LIGHT,
		"menu stripe: dark grey behind a white car, light grey behind a black one")
	check(Ui.button_fill() == Garage.PAINTS[5].color and Ui.accent_on_page().h == Ui.accent.h, "menu buttons: the car's paint")
	for grey in [[8, Garage.STRIPE_DARK, Color.WHITE], [9, Garage.STRIPE_LIGHT, Home.INK]]:
		g._on_action("garage_paint", grey[0])
		check(Ui.button_fill() == grey[1] and Ui.on_button() == grey[2] and Ui.accent_mark().s < 0.25 and Ui.accent_on_page() == Ui.ink() and Ui.accent == Garage.PAINTS[0].color,
			"menu buttons: grey for a %s car, so are the marks; the race HUD stays orange" % Garage.PAINTS[grey[0]].name)
	g._on_action("garage_paint", 5)
	await process_frame
	var tapped := g.hud.root.get_viewport().gui_get_focus_owner()
	check(tapped is Button and tapped.get_theme_stylebox("focus") is StyleBoxEmpty, "garage: no leftover theme box round a tapped paint")
	g.pick_class = ""
	g._on_action("drift_race", "harbourhook")
	check(g.player.model == box and g.player.color == Garage.PAINTS[5].color, "the player races the chosen car")
	var clash := false
	for rc in g.race.cars:
		if not rc.is_player and not Sim.far_from(rc.color, g.player.color):
			clash = true
	check(not clash, "no rival wears the player's paint")
	g._on_action("quit", null)
	g._on_action("garage_model", -1)
	g._on_action("garage_paint", 0)

	# pause and resume
	g._on_action("drift", "harbourhook")
	g._on_action("pause", null)
	check(g.state == "pause", "pause")
	g._on_action("resume", null)
	check(g.state == "race", "resume")
	g._on_action("quit", null)

	# drift mode: the circuit list, then the car pick's Drift button straight into a two-lap run
	# (no level to pick); the autopilot drifts, scores, and the run ends on its results
	g._on_action("pick", "drift")
	g._on_action("choose", ["drift", "pinering"])
	if g.state == "menu":
		g._on_action("car", ["drift", "pinering", g.garage_view])
	check(g.state == "race" and g.drift != null and g.race.cars.size() == 1, "drift: alone on the circuit")
	var credits0 := Garage.credits()
	# the same drive every time, thinking on this core: the test runs far faster than the clock, so answers from
	# another core come late, and about one drive in three went off the road and ended on 0
	g._auto_rival = Drift.make_rival(3, 7)
	var was_aside := Drift.aside
	Drift.aside = false
	run_until(g, func(): return g.state == "results", 400.0)
	Drift.aside = was_aside
	check(g.state == "results" and g.drift.score > 0, "drift: two laps scored %d points (%s)" % [g.drift.score, Garage.MODELS[g.player.model].id])
	check(Save.drift_best("pinering") == g.drift.score and Garage.credits() >= credits0 + g.drift.score / 10, "drift: best score saved, credits paid")
	g._on_action("restart", null)
	check(g.state == "race" and g.drift != null and g.drift.score == 0, "drift: Drift again restarts a drift run")
	g._on_action("quit", null)
	check(g.drift == null or g.state == "menu", "drift: back to the menu")

	# the daily challenge: the same day gives everyone the same circuit, car and score
	var day0 := 20819
	var same := true
	var seen_ids := {}
	var seen_cars := {}
	var odd_days := []
	for day in range(day0, day0 + 365):
		var pk := Daily.pick(day)
		same = same and pk == Daily.pick(day)
		seen_ids[pk.id] = true
		seen_cars[pk.model] = true
		if not Game.cars_for(Tracks.by_id(pk.id)).has(pk.model) or Daily.pick(day + 3).id == pk.id or Daily.pick(day + 3).model == pk.model:
			odd_days.append(day)
	check(same and odd_days.is_empty() and seen_ids.size() == 32 and seen_cars.size() == Garage.browse_order().size(),
		"daily: a year goes through all %d circuits and %d cars, each car on its own ground, none twice running %s" % [seen_ids.size(), seen_cars.size(), str(odd_days)])
	check(absi(Daily.today() * 86400 - int(Time.get_unix_time_from_system()) - Time.get_time_zone_from_system().bias * 60) <= 86400, "daily: today is the phone's calendar day")
	# a day whose car isn't yours, so it is lent
	Save.set_v("garage", "owned", [])
	var lent := day0
	while Garage.owns(Daily.pick(lent).model):
		lent += 1
	Daily.day_override = lent
	var dc := Daily.pick(lent)
	g._on_action("menu", null)
	var my_car := Garage.model_index()
	g._on_action("daily", null)
	var shown: Array = g.hud.screen.find_children("*", "", true, false).filter(func(n): return n is Game.Carousel)
	check(g.hud.screen.has_meta("daily") and shown.size() == 1 and shown[0].models[2] == dc.model, "daily: its screen shows the day's car")
	g._on_action("daily_go", dc)
	check(g.state == "race" and g.battle == null and g.race.cars.size() == 1 and g.track_def.id == dc.id and g.player.model == dc.model and not Garage.owns(dc.model) and Garage.model_index() == my_car,
		"daily: alone in the lent %s on %s, your own car unchanged" % [Garage.MODELS[dc.model].id, dc.id])
	var sa_best := Save.drift_best(dc.id)
	var goal := Daily.target(dc)
	check(goal >= 2000 and goal < Drift.targets(g.track_def)[1] + 100, "daily: %d to beat, about a silver medal" % goal)
	var end_run := func(score: int) -> int:
		var had := Garage.credits()
		g.drift.score = score
		g.show_results()
		return Garage.credits() - had
	check(end_run.call(goal - 100) == (goal - 100) / 10 and not Daily.beaten(lent) and Daily.best(lent) == goal - 100, "daily: short of it, the score is kept and no prize paid")
	g._on_action("restart", null)
	check(g.state == "race" and g.track_def.id == dc.id and g.player.model == dc.model and g.drift.score == 0, "daily: Try again is the same challenge")
	check(end_run.call(goal) == goal / 10 + Daily.PRIZE and Daily.beaten(lent) and Daily.streak(lent) == 1, "daily: beaten, the prize paid")
	g._on_action("restart", null)
	check(end_run.call(goal + 500) == (goal + 500) / 10 and Daily.best(lent) == goal + 500, "daily: the prize is paid once a day")
	check(Save.drift_best(dc.id) == sa_best, "daily: Score Attack's best is left alone")
	g._on_action("menu", null)
	# the menu left open past midnight moves on by itself
	Daily.day_override = lent + 1
	run_until(g, func(): return g._shown_day == lent + 1, 3.0)
	check(g._shown_day == lent + 1 and g.hud.screen is Home, "daily: the open menu turns to the new day")
	check(Daily.best(lent + 1) == 0 and not Daily.beaten(lent + 1) and Daily.offer(Daily.pick(lent + 1), 99999) and Daily.streak(lent + 1) == 2, "daily: a new day starts afresh, two in a row")
	check(not Daily.offer(dc, 99999) and Daily.streak(lent + 1) == 2, "daily: turning the clock back earns nothing")
	check(Daily.streak(lent + 3) == 0 and Daily.offer(Daily.pick(lent + 3), 99999) and Daily.streak(lent + 3) == 1, "daily: a missed day starts the count again")
	Daily.day_override = -1
	g._on_action("drift", "pinering")
	check(g.daily.is_empty() and g.hud.daily_target == 0 and g.player.model == my_car, "daily: a Score Attack run afterwards is an ordinary one")
	g._on_action("quit", null)

	# drift race: three rivals who drift too, the most points wins; once the first car is home the
	# others lose points until they finish; the results rank by points
	g._on_action("pick", "drift_race")
	g._on_action("choose", ["drift_race", Tracks.listed()[0]])
	if g.state == "menu":
		g._on_action("car", ["drift_race", Tracks.listed()[0], g.garage_view])
	check(g.state == "race" and g.battle != null and g.race.cars.size() == Drift.RACE_RIVALS + 1, "drift race: %d rivals on the grid" % Drift.RACE_RIVALS)
	check(g.race.cars.all(func(c): return c.is_player or c.ai == null), "drift race: rivals drive as drifters, not the racing AI")
	run_until(g, func(): return g.state == "results", 400.0)
	var b: Drift.Battle = g.battle
	check(g.state == "results" and b.over, "drift race: ends on its results")
	var first: Sim.Car = g.race.finish_order[0]
	check(b.bled.get(first, 0) == 0, "drift race: the first home (%s) loses nothing" % first.name)
	var bled_any := g.race.cars.any(func(c): return b.bled.get(c, 0) > 0)
	check(bled_any, "drift race: the cars behind lose points to the clock")
	var scored := g.race.cars.filter(func(c): return not c.is_player and (b.scores[c] as Drift).raw > 500.0).size()
	check(scored == Drift.RACE_RIVALS, "drift race: every rival drifts and scores")
	var ord := b.order(g.race)
	check(b.total(ord[0]) >= b.total(ord[ord.size() - 1]), "drift race: results ranked by points")
	g._on_action("restart", null)
	check(g.state == "race" and g.battle != null and g.drift.score == 0, "drift race: Race again restarts it")
	g._on_action("quit", null)

	# the 3D view, the only race view (Guillaume, 2026-12-16: "Go full 3d"; 2026-12-21: "make 3d the only model")
	g.start_race(Tracks.by_id("harbourhook"), {"mode": "drift_race"})
	for k in 30:
		g._process(1.0 / 30.0)
		g.world.view3d._process(1.0 / 30.0)
	var v3: View3D = g.world.view3d
	check(v3.active and v3._cars.size() == g.race.cars.size(), "3D: on, a 3D car for each of the %d cars" % g.race.cars.size())
	check(g.get_viewport().canvas_cull_mask & View3D.WORLD_LAYER == 0 and v3.ground_vp.canvas_cull_mask & View3D.FLAT_ONLY == 0, "3D: the flat world goes to the ground picture, not the screen")
	var car_node: Node3D = v3._cars[0][1]
	var pc: Sim.Car = v3._cars[0][0]
	check(Vector2(car_node.position.x, car_node.position.z).distance_to(Vector2(pc.x, pc.y)) < 0.01, "3D: the cars follow the race")
	# the body leans to the outside of a bend, on wheels that stay flat, and settles upright after it
	for cls: String in Sim.CLASS_MODELS:
		var lc := Sim.Car.new()
		lc.model = Sim.CLASS_MODELS[cls][0]
		lc.vx = 25.0
		var ln := Node3D.new()
		var lean := View3D.Lean.new(lc, ln)
		for k in 60:  # turning right at 1 g
			lc.vy += Sim.G / 60.0
			lean.step(1.0 / 60.0)
		var in_bend := ln.transform.basis.y.z  # its roof, toward its right
		var held := lean.roll
		lean.step(0.0)  # the game paused
		var still := lean.roll == held
		for k in 180:
			lean.step(1.0 / 60.0)
		check(in_bend < -0.1 and still and absf(lean.roll) < 0.005, "3D: %s: the body leans out of the bend (%.0f deg) and comes back upright" % [cls, rad_to_deg(asin(-in_bend))])
		ln.free()
	var bad := []
	for k in Garage.MODELS.size():
		if Garage.MODELS[k].get("retired", false):
			continue
		var id: String = Garage.MODELS[k].id
		var made := View3D.make_car(k, Color.RED)
		var body := made.find_child("Body", true, false) as MeshInstance3D
		var wheels := made.find_children("Spin_*", "MeshInstance3D", true, false).size()
		var front: Array = made.get_meta("front")
		if not View3D.LIVERY.has(id) or body == null or body.mesh.get_surface_count() != 2 or wheels != 4 or front.has(null):
			bad.append(id)
		elif View3D.LIVERY[id].number[1] != 0.0 and not View3D.NUMBERS.has(View3D.LIVERY[id].number[0]):
			bad.append(id + " number")
		made.free()
	check(bad.is_empty(), "3D: every car has its model, four wheels, two that steer and a livery %s" % str(bad))
	g._on_action("quit", null)
	g._process(1.0 / 30.0)
	check(v3.is_queued_for_deletion() and not g.world.view3d.active, "3D: off behind the menus (the race's view goes with its circuit)")

	print("all checks passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
	return true
