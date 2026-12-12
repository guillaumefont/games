extends SceneTree
## The whole game, headless: menus, a quick race to the results, a time trial lap that saves
## a ghost, and a championship through to its trophy. The player's car drives itself.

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
	check(Cups.open_tracks() == Tracks.listed() and Tracks.ALL.size() == 5, "every drift track is open from the start, and only those (%d)" % Tracks.ALL.size())
	check(Cups.ALL.all(func(c): return c.tracks.all(func(id): return Tracks.variants().has(id))), "every cup runs on the drift tracks")
	# a save from before (records, medals, ghosts on the removed circuits) still loads: old ids are ignored
	Save.set_v("records", "pines", 61.0)
	Save.set_v("medals", "canyon/easy", true)
	check(Tracks.by_id("pines").id == Tracks.ALL[0].id and g._home_rows().size() == 5, "an old circuit id from a save falls back to a drift track")
	Save.cfg().erase_section_key("records", "pines")
	Save.cfg().erase_section_key("medals", "canyon/easy")
	# no road/dirt choice: the car picks the ground (rally cars the dirt version, the rest tarmac)
	var keep_model = Save.setting("car_model", 0)
	Save.set_setting("car_model", Sim.CLASS_MODELS.rally[0])
	g._on_action("pick", "quick")
	g._on_action("choose", ["quick", "mesa-r"])
	if g.state == "menu" and g.car_pick.size() > 0:
		check(g.cars_for(Tracks.by_id("mesa-r")).any(func(mi): return Sim.class_of(mi) == "rally") and g.cars_for(Tracks.by_id("mesa-r")).any(func(mi): return Sim.class_of(mi) == "gt"), "every class can pick a circuit")
	g._on_action("menu", null)
	g._on_action("car", ["drift", "mesa-r", Sim.CLASS_MODELS.rally[0]])
	check(g.state == "race" and g.track_def.id == "mesa-dirt-r" and Tracks.surface(g.track_def) == "gravel", "a rally car takes the dirt version (%s)" % g.track_def.id)
	g._on_action("quit", null)
	g._on_action("car", ["drift", "mesa", Sim.CLASS_MODELS.gt[0]])
	check(g.state == "race" and g.track_def.id == "mesa" and Tracks.surface(g.track_def) == "tarmac", "a GT car takes the tarmac one (%s)" % g.track_def.id)
	g._on_action("quit", null)
	Save.set_setting("car_model", keep_model)
	# the Rally Cup (a trial of car classes): rally cars only, yours swapped in if you drive another
	var ri := Cups.ALL.map(func(c): return c.id).find("rally")
	g.cup_run = {"cup": ri, "round": 0, "points": {}, "level": g.race_level}
	g._cup_race()
	var models := {}
	for c in g.race.cars:
		models[Sim.class_of(c.model)] = true
	check(models.keys() == ["rally"] and Sim.track_class(g.track_def) == "rally", "a Rally Cup race is all rally cars on a rally stage (%s on %s)" % [str(models.keys()), g.track_def.name])
	var rp: Sim.Car = g.player
	check(rp.tun.get("loose", 0.0) > Sim.TUNING.loose, "the rally car grips the gravel better than a GT car would")
	# the GT series: the Club Cup is raced in GT cars only, even if you picked a rally car
	var saved_model = Save.setting("car_model", 0)
	Save.set_setting("car_model", Sim.CLASS_MODELS.rally[0])
	g.cup_run = {"cup": 0, "round": 0, "points": {}, "level": g.race_level}
	g._cup_race()
	var gt := {}
	for c in g.race.cars:
		gt[Sim.class_of(c.model)] = true
	check(gt.keys() == ["gt"] and Sim.track_class(g.track_def) == "gt", "a Club Cup race is all GT cars (%s on %s)" % [str(gt.keys()), g.track_def.name])
	# retired cars (the Formula, the old Rally) are never shown, and a save that had one picked gets a car of today
	for id in ["formula", "rally"]:
		var mi := Garage.MODELS.map(func(m): return m.id).find(id)
		Save.set_setting("car_model", mi)
		check(not Garage.browse_order().has(mi) and Garage.model_index() != mi and not Garage.MODELS[Garage.model_index()].get("retired", false),
			"the retired %s is gone from the garage" % id)
	check(not Sim.CLASSES.has("formula") and not Cups.ALL.any(func(c): return c.get("class", "") == "formula"), "no Formula class or cup")
	Save.set_setting("car_model", saved_model)
	g.cup_run = {}
	g._on_action("menu", null)

	# the open garage: buy with credits, upgrade, and the ratings reach the car on the road
	var wedge := Garage.MODELS.map(func(m): return m.id).find("wedge")
	Save.set_v("garage", "credits", 0)
	check(Garage.owns(Garage.STARTER) and not Garage.buy(wedge), "starters are yours; no credits, no Wedge")
	Garage.add_credits(Garage.MODELS[wedge].price + 1000)
	check(Garage.buy(wedge) and Garage.owns(wedge) and Garage.credits() == 1000, "buying the Wedge spends its price")
	check(Garage.upgrade(wedge, "ctl") and Garage.rating(wedge).ctl == Garage.MODELS[wedge].rating.ctl + 1 and Garage.credits() == 0, "one Control upgrade")
	check(not Garage.upgrade(wedge, "ctl"), "no credits, no upgrade")
	# upgrades bought on the old racing ratings carry over, step for step
	var dart_i := Garage.MODELS.map(func(m): return m.id).find("dart")
	Save.set_v("garage", "up_dart", {"acc": 2, "top": 1, "grip": 3})
	check(Garage.upgrades(dart_i, "pow") == 2 and Garage.upgrades(dart_i, "ang") == 1 and Garage.upgrades(dart_i, "ctl") == 3, "old acceleration/top speed/grip upgrades become Power, Angle, Control")
	Save.set_v("garage", "up_dart", {})
	# each drift rating moves the handling the way its name says (Sim.rating_tuning)
	var cr: Dictionary = Sim.CLASS_RATING.gt
	var t0: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(t0, cr, "gt")
	var tp: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(tp, {"pow": cr.pow + 3, "ang": cr.ang, "ctl": cr.ctl}, "gt")
	var ta: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(ta, {"pow": cr.pow, "ang": cr.ang + 3, "ctl": cr.ctl}, "gt")
	var tc: Dictionary = Sim.TUNING.duplicate()
	Sim.rating_tuning(tc, {"pow": cr.pow, "ang": cr.ang, "ctl": cr.ctl + 3}, "gt")
	check(is_equal_approx(t0.accel, Sim.TUNING.accel) and is_equal_approx(t0.drift_delay, Sim.TUNING.drift_delay), "a car rated as its class drives as the class is tuned")
	check(tp.accel > t0.accel and tp.top_k > t0.top_k, "Power: more pull and top speed")
	check(ta.spin > t0.spin and ta.slide < t0.slide and ta.catch < t0.catch, "Angle: a wider slide that lasts longer")
	check(tc.drift_delay < t0.drift_delay and tc.grip_g > t0.grip_g, "Control: breaks loose on demand, follows its nose")
	Garage.choose(wedge)
	g._on_action("quick", "driftpark")
	check(g.player.model == wedge and g.player.tun.grip_g > g.race.tun.grip_g and g.player.tun.top_k > 1.0, "the Wedge races with its ratings (grip %.2f vs %.2f)" % [g.player.tun.grip_g, g.race.tun.grip_g])
	var rival_gt := true
	for c in g.race.cars:
		rival_gt = rival_gt and Sim.class_of(c.model) == "gt"
	check(rival_gt, "a quick race in a GT car is against GT cars")
	var c0 := Garage.credits()
	g.show_results()
	check(Garage.credits() == c0 + Garage.race_pay(g.player.place, g.race_level) and Garage.race_pay(g.player.place, g.race_level) > 0, "a race finish pays credits (%d for P%d)" % [Garage.credits() - c0, g.player.place])
	g._on_action("garage", null)
	check(g.hud.screen != null, "the garage opens")
	# browsing: every car once, class by class; the layout is the same for every car, owned or not
	var bo := Garage.browse_order()
	check(bo.size() == Garage.MODELS.filter(func(m): return not m.get("retired", false)).size() and Sim.class_of(bo[0]) == Sim.class_of(bo[1]), "the garage shows every car, class by class")
	g._on_action("garage_class", "rally")
	check(Sim.class_of(g.garage_view) == "rally", "a class chip jumps to that class")
	var dart := Garage.MODELS.map(func(m): return m.id).find("dart")
	var layouts := []
	for mi in [Garage.STARTER, dart]:
		g.garage_view = mi
		g.show_garage()
		# the screen's column: each row's height, top to bottom
		var ys := []
		var stack: Array[Node] = [g.hud.screen]
		while not stack.is_empty():
			var n: Node = stack.pop_front()
			if n is VBoxContainer and n.get_child_count() > 8:
				for c in n.get_children():
					ys.append(roundi((c as Control).get_combined_minimum_size().y))
				break
			stack.append_array(n.get_children())
		layouts.append(ys)
	check(not Garage.owns(dart) and layouts[0].size() > 8 and layouts[0] == layouts[1], "an owned car and one for sale have the same layout")
	Save.set_setting("car_model", saved_model)
	g._on_action("menu", null)
	for k in Sim.CLASS_MODELS:
		check(Sim.CLASS_NAMES.has(k) and Sim.CLASSES.has(k), "class %s has a name and a feel" % k)
	g.cup_run = {}
	g._on_action("menu", null)

	# the touch wheel: a quarter turn of the finger round it steers 3/4 right; let go, it centres
	g.autoplay = false
	g._on_action("quick", "driftpark")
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

	# quick race to the results screen
	g._on_action("quick", "driftpark")
	check(g.state == "race" and g.race.cars.size() == 6, "quick race: six cars on the grid")
	var t := run_until(g, func(): return g.state == "results", 400.0)
	check(g.state == "results", "quick race finishes (%.0f s)" % t)
	check(g.player.finished and g.player.place >= 1, "player placed %d" % g.player.place)
	check(Save.best_lap("driftpark") > 0.0, "lap record saved: %s" % Hud.fmt(Save.best_lap("driftpark")))
	g._on_action("results_next", null)
	check(g.state == "menu", "back to the menu")

	# levels and medals: each circuit has a bronze (Easy), silver (Medium) and gold (Hard) medal
	g._on_action("choose", ["quick", "driftpark"])
	check(g.hud.screen != null and g.state == "menu", "picking a circuit asks for the level")
	g._on_action("level", ["quick", "driftpark", "pro"])
	check(g.state == "race" and g.race_level == "pro" and is_equal_approx(g.race.tun.top, Sim.TUNING.top), "Hard races at full speed")
	g._on_action("quit", null)
	check(not Save.medal("harbourhook", "pro") and Save.award_medal("harbourhook", "pro") and Save.medal("harbourhook", "pro") and not Save.award_medal("harbourhook", "pro"),
		"a medal is won once and kept")
	g._on_action("level", ["quick", "driftpark", "easy"])
	g._on_action("quit", null)

	# the garage: models and paints; the paint goes on the car and colours the HUD
	g._on_action("garage", null)
	g._on_action("garage_model", 1)
	g._on_action("garage_paint", 5)
	check(Garage.model_index() == 1 and Ui.accent == Garage.PAINTS[5].color, "garage: model and paint saved, the HUD takes the paint")
	g._on_action("quick", "harbourhook")
	check(g.player.model == 1 and g.player.color == Garage.PAINTS[5].color, "the player races the chosen car")
	var clash := false
	for rc in g.race.cars:
		if not rc.is_player and not Sim.far_from(rc.color, g.player.color):
			clash = true
	check(not clash, "no rival wears the player's paint")
	g._on_action("quit", null)
	g._on_action("garage_model", -1)
	g._on_action("garage_paint", 0)

	# cups open per level: the next cup's Hard needs the cup before finished on Hard
	check(not Cups.unlocked(1, "pro") and not Cups.unlocked(1, "easy"), "National Cup shut at first")
	Save.offer_cup_trophy("club", "pro", 2)
	check(Cups.unlocked(1, "pro") and not Cups.unlocked(1, "easy") and Cups.unlocked(1), "Club Cup on Hard opens the National Cup on Hard only")
	Save.offer_trophy("club", 1)
	check(Cups.unlocked(1, "easy") and not Cups.unlocked(1, "normal"), "a cup finished before levels counts as Easy")
	Save.reset()
	Save.set_setting("tutorial_done", true)
	for k in ["cups", "quick", "trial", "drift"]:
		g._on_action("menu", null)
		g._on_action("cups" if k == "cups" else "pick", null if k == "cups" else k)
	g._on_action("choose", ["cup", 1])
	g._on_action("menu", null)

	# time trial: two laps, a ghost appears
	g._on_action("trial", "harbourhook")
	run_until(g, func(): return g.player.lap >= 3, 300.0)
	check(Save.ghost("harbourhook").size() > 100, "ghost saved (%d poses)" % Save.ghost("harbourhook").size())
	check(g.world.ghost_on, "ghost shown on the next lap")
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
	run_until(g, func(): return g.state == "results", 400.0)
	check(g.state == "results" and g.drift.score > 0, "drift: two laps scored %d points" % g.drift.score)
	check(Save.drift_best("pinering") == g.drift.score and Garage.credits() >= credits0 + g.drift.score / 10, "drift: best score saved, credits paid")
	g._on_action("restart", null)
	check(g.state == "race" and g.drift != null and g.drift.score == 0, "drift: Drift again restarts a drift run")
	g._on_action("quit", null)
	check(g.drift == null or g.state == "menu", "drift: back to the menu")

	# drift race: three rivals who drift too, the most points wins; once the first car is home the
	# others lose points until they finish; the results rank by points
	g._on_action("drift_modes", null)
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

	# the Club Cup, start to trophy
	g._on_action("cup", 0)
	for r in 3:
		run_until(g, func(): return g.state == "results", 400.0)
		check(g.state == "results", "cup race %d finished, %s" % [r + 1, Hud.ordinal(g.player.place)])
		g._on_action("results_next", null)
		if r < 2:
			g._cup_race()
	var tr := Save.cup_trophy("club", g.race_level)
	print("     club cup trophy: %d, points %s" % [tr, str(g.cup_run)])
	check(g.state == "menu" and g.cup_run.is_empty(), "cup ends on the final standings")
	if tr >= 1:
		check(Cups.unlocked(1, g.race_level) and Cups.unlocked(Cups.ALL.map(func(c): return c.id).find("muscle"), g.race_level), "the National Cup opens (and the Muscle Cup)")
	print("all checks passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
	return true
