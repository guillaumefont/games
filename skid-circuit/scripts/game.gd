class_name Game
extends Node2D
## Skidit: menus, the two drift modes (Race and Score Attack) and input. Skidit is a drift game
## only since 2026-12-12 (Guillaume: "Remove" the races, cups and time trial; git history keeps
## them). The rules of driving live in sim.gd and of scoring in drift.gd; this file runs them,
## reads the controls and shows the screens.
##
## Command line (after --): --autoplay (the player's car drives itself), --track=<id>,
## --mode=drift|drift_race, --tutorial, --theme=light|dark, --touch (show the touch steering wheel), --shot=<png> --shot-at=<seconds>: save a screenshot and quit.

var world: World
var hud: Hud
var sfx: Sfx

var state := "menu"  # menu, intro, race, pause, results
var intro: Intro = null  # the way into a race, until the race's own camera has taken over
var _intro_from := {}  # the car pick's car on the screen: the next start_race opens with the intro
var race: Sim.Race
var player: Sim.Car
var track_def: Dictionary
var _tracks := {}  # id -> built Sim.Track
var _maps := {}  # id -> centre line, for menu maps
var _menu_t := 0.0
var _after_finish := -1.0
var _beeps := 0

var pick_class := ""  # the class of the car picked for this run ("" = your car's)
var car_pick := {}  # picking the car for a race in the garage view: {kind, id}; empty in the real garage
var garage_view := -1  # the car shown in the garage (may be one you don't own yet)

# the player's drift scoring (Drift)
var drift: Drift = null
# a drift race (rivals on the same scoring, the most points wins), or null; `drift` is then the player's
var battle: Drift.Battle = null
var _auto_rival: Drift.Rival = null  # --autoplay drives like a rival

# the daily challenge being driven (Daily.pick), or empty
var daily := {}
var _shown_day := -1  # the day the menu on the screen was made for

# the tutorial in progress, or null
var tut: Tutorial = null

# input
var invert := false
var touch_seen := false
var _touch_id := -1
var _wheel := 0.0  # the wheel's angle (radians); springs back when let go

# command line
var autoplay := false
var _shot := ""
var _shot_at := 6.0
var _shot_when := ""
var _shot_timer := 0.0


func _exit_tree() -> void:
	Drift.settle()


func _ready() -> void:
	Drift.aside = OS.has_feature("threads")
	world = World.new()
	add_child(world)
	world.landed.connect(func(k: float): sfx.shot("thump", 0.4 + 0.6 * k))
	hud = Hud.new()
	add_child(hud)
	hud.action.connect(_press)
	sfx = Sfx.new()
	add_child(sfx)
	invert = Save.setting("invert", false)
	Ui.accent = Garage.accent_for(Garage.paint())
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	autoplay = autoplay or args.has("autoplay")
	touch_seen = args.has("touch")
	_shot = args.get("shot", "")
	_shot_at = float(args.get("shot-at", "6"))
	_shot_when = args.get("shot-when", "")  # "under": as soon as the followed car is under a see-through bridge; "air": in mid jump
	if args.has("theme"):  # screenshots: --theme=light|dark|auto (saved, like the Settings row)
		Save.set_setting("theme", args.theme)
	if args.has("day"):  # another day's challenge
		Daily.day_override = int(args.day)
	if args.has("car"):
		Save.set_setting("car_model", int(args.car))
	if args.has("paint"):
		Save.set_setting("car_paint", int(args.paint))
	Ui.accent = Garage.accent_for(Garage.paint())
	check_update()
	if args.has("note"):  # screenshots: --note=<text> on the menu's version line
		version_note = args.note
	if args.has("new_build"):  # screenshots: --new_build=<n> offers that update
		new_build = int(args.new_build)
	if args.has("tutorial"):
		start_tutorial()
	elif args.has("track"):
		start_race(Tracks.by_id(args.track), {"mode": args.get("mode", "drift")})
	else:
		show_menu()
		# preview a menu straight away (screenshots): --screen=drift|drift_race (--view=<id>)|drift_results|drift_race_results|cars|garage|settings|pause
		match args.get("screen", ""):
			"drift", "drift_race":  # --world=tarmac|gravel|ice, --view=<circuit id> to show that circuit in the picker
				Save.set_setting("world", args.get("world", "tarmac"))
				var view: String = args.get("view", "")
				Save.set_setting("reverse", view.ends_with("-r"))
				track_view = maxi(0, Tracks.in_world(args.get("world", "tarmac")).find(Tracks.way(view, false)))
				show_tracks(args.screen)
			"worlds": _on_action("pick", "drift_race")
			"drift_race_results":  # a drift race run to the end by the drivers in one go
				start_race(Tracks.ALL[0], {"mode": "drift_race"})
				player.ai = null
				var me := Drift.make_rival(3)
				for i in 30 * 400:
					Drift.drive_rivals(battle, race)
					Drift.drive(player, me, race.track, race.cars, race.time)
					battle.step(race, 1.0 / 30.0, Sim.step_race(race, 1.0 / 30.0))
					if battle.over:
						break
				world.race = null
				show_results()
			"settings": show_settings()
			"daily": show_daily()
			"daily_results":  # a made-up run, --score=<n>
				_on_action("daily_go", Daily.pick(Daily.today()))
				drift.score = int(args.get("score", "9240"))
				drift.judged = 16
				drift.score_sum = 16 * 71
				drift.links = 5
				drift.lost = 1
				drift.penalties = 300
				show_results()
			"garage":  # --car=<model id> to show that car, --focus=<n> as show_garage's
				garage_view = Garage.MODELS.map(func(m): return m.id).find(args.get("car", ""))
				show_garage(int(args.get("focus", "-1")))
			"cars": _on_action("choose", ["drift_race", Tracks.ALL[0].id])
			"pause":
				start_race(Tracks.ALL[0], {"mode": "drift_race"})
				_pause()
			"drift_results":  # a made-up drift run's results
				start_race(Tracks.ALL[0], {"mode": "drift"})
				drift.score = 12840
				drift.best_corner = 2140
				drift.judged = 16
				drift.score_sum = 16 * 71
				drift.links = 5
				drift.best_streak = 3
				drift.drift_time = 61.0
				drift.lost = 1
				drift.penalties = 300
				show_results()


## A circuit's outline for a menu map. Only the centre line: building every circuit in full for its
## map made the track menu take seconds to open (Guillaume, 2026-12-07).
func map_line(def: Dictionary) -> PackedVector2Array:
	if not _maps.has(def.id):
		_maps[def.id] = Sim.centre_line(def)
	return _maps[def.id]


func built(def: Dictionary) -> Sim.Track:
	if not _tracks.has(def.id):
		_tracks[def.id] = Sim.build_track(def)
	var t: Sim.Track = _tracks[def.id]
	t.dirt.fill(0.0)
	return t


# ---------------------------------------------------------------------------------------
# Races

## opts: mode ("drift": Score Attack, alone; "drift_race": against drifting rivals), car_class,
## daily (a Daily.pick: Score Attack's rules in the day's car).
func start_race(def: Dictionary, opts := {}) -> void:
	_drop_intro()
	_auto_rival = null  # a fresh autopilot each run (it keeps its own clock and plan)
	track_def = def
	sfx.gravel = def.get("surface", "tarmac") == "gravel"
	sfx.ice = def.get("surface", "tarmac") == "ice"
	var t := built(def)
	if world.track != t:
		world.setup(t)
	var mode: String = opts.get("mode", "drift")
	var ro := {"mode": mode}
	drift = null
	battle = null
	if mode == "drift_race":
		# rivals who drift too, on the same scoring as Score Attack (Drift.battle)
		ro.rivals = Drift.RACE_RIVALS
		ro.player_slot = 2
		ro.laps = Drift.RACE_LAPS
	else:
		# Score Attack: alone, two laps
		ro.rivals = 0
		ro.player_slot = 0
		ro.laps = Drift.LAPS
		drift = Drift.new(t)
	ro.player_color = Garage.paint()
	ro.player_model = Garage.model_index()
	# the car picked for the run: yours if it is of that class, else your car in that class
	if opts.has("car_class"):
		ro.car_class = opts.car_class
		if Sim.class_of(ro.player_model) != opts.car_class:
			ro.player_model = Garage.car_for_class(opts.car_class)
	daily = opts.get("daily", {})
	if not daily.is_empty():
		ro.player_model = daily.model  # lent for the day, yours or not
	ro.player_rating = Garage.rating(ro.player_model)
	if Garage.MODELS[ro.player_model].has("secret"):
		ro.player_secret = Garage.MODELS[ro.player_model].secret
	hud.refresh_accent()
	race = Sim.make_race(t, ro)
	for c in race.cars:
		if c.is_player:
			player = c
	if mode == "drift_race":
		battle = Drift.battle(race)
		drift = battle.scores[player]
	sfx.music(Sim.class_of(player.model), true)  # each class has its own race music
	world.set_race(race)
	world.focus = player
	world.snap_camera()
	_after_finish = -1.0
	_beeps = 0
	var curtain := hud.screen
	if _intro_from.is_empty():
		Stripe.forget()
		hud.clear_screen()
	hud.coach("", "", 0, 0)
	hud.race_ui.visible = true
	hud.set_touch(touch_seen)
	hud.drift = drift
	hud.battle = battle
	hud.daily_target = Daily.target(daily) if not daily.is_empty() else 0
	hud._layout()  # a drift race's bigger gap line moves the bend readout down
	hud.drift_target = _drift_next_target() if not battle else 0
	var sub := "Slide to score · link slides · keep off walls and grass"
	if battle:
		sub = "Most points wins · once someone finishes, the rest lose points"
	elif not daily.is_empty():
		sub = "%s · %s to beat" % [Garage.MODELS[daily.model].name, _thousands(hud.daily_target)]
	if _intro_from.is_empty():
		hud.flash(def.name, sub, 2.4, true)
		state = "race"
		return
	# the intro: the race waits, its HUD hidden, until the car is in its place (_run_intro)
	world.settle_camera(get_viewport().get_visible_rect().size)
	intro = Intro.new(race, player, _intro_from)
	_intro_from = {}
	hud.flash("", "", 0.0)
	hud.race_ui.visible = false
	hud.screen = null  # the menu is the intro's now: it fades over the circuit
	intro.curtain = curtain
	intro.stage = curtain.find_child("Stage", true, false)
	intro.title = hud.intro_title(def.name, sub)
	world.view3d.intro = intro
	state = "intro"


## The intro's turn each frame: the car's way to the grid, then only the camera's to the race's view.
func _run_intro(dt: float) -> void:
	if intro == null:
		return
	intro.update(dt)
	if state == "intro" and intro.stopped():
		_to_the_grid()
	if intro.done():
		_drop_intro()


## The car is in its place: the countdown.
func _to_the_grid() -> void:
	state = "race"
	race.time = -3.05
	hud.race_ui.visible = true
	hud.race_ui.modulate.a = 0.0
	create_tween().tween_property(hud.race_ui, "modulate:a", 1.0, 0.35)


## A tap or a key: straight to the countdown.
func _skip_intro() -> void:
	if intro == null or intro.t < 0.3:
		return  # still the tap that started it
	_drop_intro()
	_to_the_grid()


func _drop_intro() -> void:
	if intro == null:
		return
	intro.finish()
	intro = null
	if world.view3d:
		world.view3d.intro = null


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	var view := get_viewport().get_visible_rect().size
	if _shot != "":
		_shot_timer += dt
		var ready := _shot_timer >= _shot_at
		if _shot_when == "under":
			ready = world.view3d != null and world.view3d._deck_seen <= 0.25
		elif _shot_when == "air":  # the player's car well into a jump
			ready = player != null and player.air and player.air_t > 0.45
		if ready:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_shot)
			print("shot saved: ", _shot)
			if world.view3d and world.view3d.active:  # the 3D view's ground picture beside it
				world.view3d.ground_vp.get_texture().get_image().save_png(_shot.get_basename() + "_ground.png")
			get_tree().quit()
			_shot = ""
	match state:
		"menu":
			_menu_t += dt
			# left open past midnight (a phone's app often is): on to the new day's challenge
			if _shown_day >= 0 and fmod(_menu_t, 1.0) < dt and Daily.today() != _shown_day:
				if hud.screen is Home:
					show_menu()
				elif hud.screen and hud.screen.has_meta("daily"):
					show_daily()
			if world.track:
				world.fly(_menu_t, dt, view)
			sfx.update(null, [], false)
		"intro":
			_run_intro(dt)
			world.tick_effects(dt)
			sfx.update(player, race.cars.filter(func(c): return c != player), true)
		"race", "results":
			_run_intro(dt)
			_read_input()
			if battle:
				Drift.drive_rivals(battle, race)
			var events := Sim.step_race(race, dt)
			if battle:
				var was_over := battle.over
				var was_first := battle.first_at
				for ce in battle.step(race, dt, events):
					if ce[0] == player:
						_on_drift(ce[1])
				if was_first < 0.0 and battle.first_at >= 0.0 and not player.finished:
					var home: Sim.Car = race.finish_order[0]
					hud.flash("%s is home" % home.name, "You're losing %d points a second: finish!" % Drift.BLEED, 2.0, true)
					sfx.shot("whoosh", 0.8)
				if battle.over and not was_over and state == "race":
					_after_finish = maxf(_after_finish, 0.0)
			elif drift and player.lap >= 1 and not player.finished and race.time > 0.0:
				for e in drift.step(player, dt):
					_on_drift(e)
			for e in events:
				_on_event(e)
			_countdown()
			if tut:
				tut.update(dt)
			world.tick_effects(dt)
			world.update_camera(dt, view)
			var order := Sim.standings(race)
			if battle:
				order = battle.order(race)
				for k in order.size():
					order[k].place = k + 1
			hud.update_race(race, player, order, dt)
			if _touch_id < 0:
				_wheel *= exp(-dt * 14.0)  # spring back to centre
				if absf(_wheel) < 0.01:
					_wheel = 0.0
			hud.wheel.angle = _wheel if _touch_id >= 0 or _wheel != 0.0 else player.in_steer * Hud.TouchWheel.LOCK * 0.5
			hud.wheel.active = _touch_id >= 0
			hud.wheel.slide_from = Sim.gk(race.tun if player.tun.is_empty() else player.tun, "wheel_from", Sim.ground_of(race.track.def))
			hud.wheel.queue_redraw()
			var others := race.cars.filter(func(c): return c != player)
			sfx.update(player, others, state == "race")
			if _after_finish >= 0.0:
				_after_finish += dt
				if _after_finish > 2.5 and state == "race" and (battle == null or battle.over):
					show_results()
		"pause":
			sfx.update(null, [], false)


func _countdown() -> void:
	var t := race.time
	var k := 3 - int(ceil(-t)) + 1 if t < 0.0 else 4  # 1, 2, 3 at -3, -2, -1; 4 at go
	if t > -3.0 and k > _beeps and _beeps < 4:
		_beeps = k
		if k < 4:
			hud.flash(str(4 - k), "", 0.9)
			sfx.shot("beep", 0.8)
		else:
			hud.flash("GO!", "", 0.8)
			sfx.shot("go", 1.0)


func _on_event(e: Dictionary) -> void:
	var c: Sim.Car = e.car
	if c != player or tut:  # the tutorial ends on its own, and its run is not scored
		return
	if e.type == "lap":
		if not tut and c.lap == race.laps and not c.finished:
			hud.flash("Final lap", "%s points so far" % _thousands(drift.score), 1.4, true)
	elif e.type == "finish" and battle:
		# banked by the battle already; the first home loses nothing, the rest bled on the way
		var bled: int = battle.bled.get(player, 0)
		hud.flash("Home first!" if e.place == 1 else "Home %s" % Hud.ordinal(e.place),
			"No points lost" if bled == 0 else "-%s for the time" % _thousands(bled), 2.5)
		sfx.shot("win" if e.place == 1 else "whoosh", 1.0)
		player.ai = Sim.make_ai(0.85)  # cruise round while the others finish
		_after_finish = 0.0
	elif e.type == "finish":
		for b in drift.bank():
			_on_drift(b)
		var best := Save.drift_best(track_def.id) if daily.is_empty() else Daily.best(daily.day)
		hud.flash(_thousands(drift.score), "New best!" if drift.score > best else "Best %s" % _thousands(best), 2.5)
		sfx.shot("win", 1.0)
		player.ai = Sim.make_ai(0.85)
		_after_finish = 0.0


## Drift scoring events: a bend entered still in the drift (linked), a bend judged, off the track.
func _on_drift(e: Dictionary) -> void:
	match e.type:
		"link":
			sfx.shot("beep", 0.5)
			hud.drift_pop("LINK")
		"judge":
			if e.off:
				return  # already said: OFF TRACK
			var bits := ["+" + _thousands(e.points)]
			if e.linked:
				bits.append("linked" if e.streak < 2 else "%d linked" % e.streak)
			hud.drift_bank("%s  %d" % [Drift.praise(e.score), e.score], "  ·  ".join(bits), e.score < 45)
			sfx.shot("win" if e.score >= 80 else "beep", 0.45 if e.score >= 80 else 0.7)
			var tg := _drift_next_target()
			if tg != hud.drift_target:
				hud.drift_target = tg
		"lost":
			var pen: int = e.get("penalty", 0)
			hud.drift_bank("OFF TRACK", "bend scores 0" + (("  ·  -%s" % _thousands(pen)) if pen > 0 else ""), true)
			sfx.shot("whoosh", 0.8)


## The next drift medal to beat on this circuit (0 when gold is already beaten this run).
func _drift_next_target() -> int:
	var have := maxi(Save.drift_best(track_def.id), drift.score if drift else 0)
	for v in Drift.targets(track_def):
		if have < v:
			return v
	return 0


# ---------------------------------------------------------------------------------------
# Input: steering only. Keys, a gamepad, or a finger sliding anywhere on the screen.

func _read_input() -> void:
	if player.ai != null:
		return
	if autoplay:
		# the autopilot drifts like a rival, in Score Attack too (the old keyboard bot,
		# Drift.bot_key, barely stayed on the road once the cars drifted more, 2026-12-16)
		if _auto_rival == null:
			_auto_rival = Drift.make_rival(3)
		Drift.drive(player, _auto_rival, race.track, race.cars, race.time)
		return
	var left := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	var analog := NAN
	if _touch_id >= 0 or _wheel != 0.0:
		var w := _wheel / Hud.TouchWheel.LOCK
		analog = -w if invert else w
	for j in Input.get_connected_joypads():
		var ax := Input.get_joy_axis(j, JOY_AXIS_LEFT_X)
		if absf(ax) > 0.15:
			analog = ax
		left = left or Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_LEFT)
		right = right or Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_RIGHT)
	var digital := (1.0 if right else 0.0) - (1.0 if left else 0.0)
	if state != "race":
		digital = 0.0
		analog = NAN
	if digital != 0.0 or is_nan(analog):
		player.in_steer = digital
		player.in_analog = false
	else:
		player.in_steer = clampf(analog, -1.0, 1.0)
		player.in_analog = true


## The wheel is positional (Guillaume, 2026-12-05): its angle is where the finger is round
## its centre, straight up = straight ahead, so the middle is always the same place. Right on
## the hub (too jumpy there) it keeps its angle.
func _wheel_to(pos: Vector2) -> void:
	var d := pos - hud.wheel.centre()
	if d.length() < hud.wheel.size.x * 0.12:
		return
	_wheel = clampf(Sim.wrap_angle(d.angle() + PI / 2.0), -Hud.TouchWheel.LOCK, Hud.TouchWheel.LOCK)


func _input(e: InputEvent) -> void:
	if state == "intro" and ((e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed()):
		if e is InputEventScreenTouch and not touch_seen:
			touch_seen = true
			hud.set_touch(true)
		_skip_intro()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		if not touch_seen:
			touch_seen = true
			if state == "race":
				hud.set_touch(true)
		if e.pressed and _touch_id < 0 and state == "race":
			if hud.pause_btn.get_global_rect().has_point(e.position):
				return
			_touch_id = e.index
			_wheel_to(e.position)
		elif not e.pressed and e.index == _touch_id:
			_touch_id = -1
	elif e is InputEventScreenDrag and e.index == _touch_id:
		_wheel_to(e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE, KEY_P:
				_back()
			KEY_M:
				sfx.toggle_mute()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and state in ["intro", "race"]:
		if state == "intro":
			_drop_intro()
			_to_the_grid()
		_pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED and state == "menu":
		check_update()  # the app may have sat in the background while a new build came out
		if world.track and (world.night != null) != Night.wanted():
			world.setup(world.track)  # the phone went into (or out of) dark mode meanwhile


func _back() -> void:
	match state:
		"intro":
			_skip_intro()
		"race":
			_pause()
		"pause":
			_resume()
		"results":
			_on_action("results_next", null)
		"menu":
			if hud.screen and hud.screen.has_meta("sub"):
				show_menu()


# ---------------------------------------------------------------------------------------
# Screens

## A button press. On the way to a circuit the car on the screen drives off first (DriveOff), and the next
## screen comes once it is gone; on the way to a race it stays, and the circuit comes to it (Intro).
var drive_off := true


func _press(act: String, arg: Variant) -> void:
	if (act == "car" or act == "daily_go") and drive_off:
		_into_the_race(act, arg)
		return
	var leaves := act == "garage_race" or (act in ["pick", "daily"] and hud.screen is Home)
	var d: DriveOff = _car_leaving() if leaves and drive_off else null
	if d == null:
		_on_action(act, arg)
		return
	var from := hud.screen
	# one press is enough: the screen takes no more
	from.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	from.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	d.done.connect(func():
		if hud.screen == from:  # not left meanwhile (the phone's back button)
			_on_action(act, arg))
	from.add_child(d)
	sfx.shot("whoosh", 0.9)


## From the car pick into the race: everything but the car goes, then the circuit appears around it (Intro).
func _into_the_race(act: String, arg: Variant) -> void:
	var from := hud.screen
	var pose := _car_pose()
	if from == null or pose.is_empty():
		_on_action(act, arg)
		return
	from.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	from.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	for c in from.find_children("*", "Control", true, false):
		if c is Carousel:
			c.release()
	hud.stripe.gust()
	sfx.shot("whoosh", 0.9)
	var tw := from.create_tween().set_parallel()
	for c in from.get_children():
		if c is Control and not (c is Home.Backdrop or c is Stripe or c.name == "Stage"):
			tw.tween_property(c, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(func():
		if hud.screen == from:  # not left meanwhile (the phone's back button)
			_intro_from = pose
			_on_action(act, arg)
			_intro_from = {})


## The current screen's car as it is drawn right now (Carousel.pose); empty if it shows none.
func _car_pose() -> Dictionary:
	if hud.screen is Home:
		return (hud.screen as Home).pose()
	if hud.screen:
		for c in hud.screen.find_children("*", "Control", true, false):
			if c is Carousel and not c.models.is_empty():
				return c.pose()
	return {}


## The current screen's car, ready to drive off; null if it shows none.
func _car_leaving() -> DriveOff:
	var d := DriveOff.new()
	var view := get_viewport().get_visible_rect().size
	d.reach = view.x * 1.3
	d.dir = Vector2.RIGHT.rotated(_car_pose().get("rot", 0.0))
	if hud.screen is Home:
		d.car = (hud.screen as Home).art
		d.car.set_process(false)  # it keeps the angle it has
		(hud.screen as Home).gust()
	else:
		for c in hud.screen.find_children("*", "Control", true, false):
			if c is Carousel and not c.models.is_empty():
				d.car = c.release()
		hud.stripe.gust()
	if d.car == null:
		d.free()
		return null
	return d


func _on_action(act: String, arg: Variant) -> void:
	sfx.shot("beep", 0.3)
	match act:
		"pause":
			_pause()
		"resume":
			_resume()
		"restart":
			if tut:
				start_tutorial()
			else:
				start_race(track_def, _opts_now())
		"tutorial":
			start_tutorial()
		"skip_tutorial":
			Save.set_setting("tutorial_done", true)
			tut = null
			show_menu()
		"quit":
			tut = null
			show_menu()
		"menu":
			car_pick = {}
			show_menu()
		"pick":
			car_pick = {}
			if state != "menu":
				show_menu()  # from the end of the tutorial
			# straight to the tracks of the world you raced last (Guillaume, 2026-12-16: going between
			# worlds and classes was "quite tedious"): the worlds are tabs on that screen
			if not Sim.WORLDS.has(str(Save.setting("world", ""))):
				Save.set_setting("world", Sim.world_of(Sim.class_of(Garage.model_index())))
			track_slide = 0.0
			show_tracks(arg)
		"world":
			# a world tab on the track screen: its tracks at once, then its cars
			if Save.setting("world", "tarmac") != arg[1]:
				track_view = 0
				track_rush = true
			Save.set_setting("world", arg[1])
			show_tracks(arg[0])
		"way":
			# forward or reverse on the shown circuit (Guillaume, 2026-12-17: reverse is "an option
			# instead of a completely separate track"); remembered for the next circuits
			Save.set_setting("reverse", arg[1] == "reverse")
			show_tracks(arg[0])
		"tracks":
			car_pick = {}
			show_tracks(arg)
		"choose":
			# the garage view (Guillaume, 2026-12-07: "choose the car by seeing it like in the
			# garage") with every car of the world's two classes, yours and those on sale
			# (2026-12-16: "when you choose a car, you can buy them as well")
			car_pick = {"kind": arg[0], "id": arg[1]}
			var cars := cars_for(Tracks.by_id(arg[1]))
			garage_drive_in = true
			garage_view = Garage.model_index() if cars.has(Garage.model_index()) else cars[0]
			show_garage()
			sfx.rev(garage_view)
		"car":
			car_pick = {}
			if Garage.owns(arg[2]):
				Garage.choose(arg[2])  # the car picked to race becomes your car
			pick_class = Sim.class_of(arg[2])
			# the car picks the ground (Guillaume, 2026-12-12: road or dirt "is now implied by the car
			# choice"): rally cars drive the dirt version, every other car the tarmac one
			_on_action(arg[0], Tracks.on_ground(arg[1], pick_class))
		"garage_race":
			Save.set_setting("world", Sim.world_of(Sim.class_of(garage_view)))
			track_view = 0
			show_tracks("drift_race")
		"drift", "drift_race":
			tut = null
			start_race(Tracks.by_id(arg), _pick_opts({"mode": act}))
		"daily":
			car_pick = {}
			garage_drive_in = true
			show_daily()
			sfx.rev(Daily.pick(_shown_day).model)
		"daily_go":
			tut = null
			start_race(Tracks.by_id(arg.id), {"mode": "drift", "daily": arg})
		"settings":
			show_settings()
		"garage":
			car_pick = {}
			garage_from = _car_pose()
			garage_view = Garage.model_index()
			show_garage()
			sfx.rev(garage_view)
		"garage_model":
			# browse every car, class by class; one you own becomes yours as you land on it
			var order := _garage_order()
			garage_view = order[posmod(order.find(garage_view) + int(arg), order.size())]
			if Garage.owns(garage_view):
				Garage.choose(garage_view)
			garage_slide = float(signi(int(arg)))
			show_garage()
			sfx.rev(garage_view)  # hear each car's engine as you browse
		"garage_class":
			# a class, or a world: your car in its first class
			var order := _garage_order()
			var c := str(arg)
			if Sim.WORLDS.has(c):
				var w := c
				c = Sim.WORLDS[w][0]
				if Sim.world_of(Sim.class_of(garage_view)) == w:
					c = Sim.class_of(garage_view)
			var to := Garage.car_for_class(c)
			if not order.has(to) and order.any(func(x): return Sim.class_of(x) == c):
				to = order.filter(func(x): return Sim.class_of(x) == c).front()
			if not order.has(to):
				return
			garage_slide = float(signi(order.find(to) - order.find(garage_view)))
			garage_rush = true
			garage_view = to
			if Garage.owns(to):
				Garage.choose(to)
			show_garage()
			sfx.rev(garage_view)
		"garage_buy":
			var price: int = Garage.MODELS[garage_view].price
			if Garage.buy(garage_view):
				Garage.choose(garage_view)
				if car_pick.is_empty():
					garage_msg = "Yours! Race it in %s" % Sim.WORLD_NAMES[Sim.world_of(Sim.class_of(garage_view))]
				else:
					garage_msg = "Yours! Race it here"
			else:
				garage_msg = "%s more credits: race and score" % _thousands(price - Garage.credits())
			show_garage(-2)
		"garage_paint":
			Save.set_setting("car_paint", int(arg))
			Ui.accent = Garage.accent_for(Garage.paint())
			hud.refresh_accent()
			show_garage(2 + int(arg))
		"invert":
			invert = not invert
			Save.set_setting("invert", invert)
			show_settings()
		"mute":
			sfx.toggle_mute()
			show_settings()
		"night":
			var order := ["auto", "on", "off"]
			Save.set_setting("night", order[(order.find(Save.setting("night", "auto")) + 1) % order.size()])
			if world.track and state == "menu":
				world.setup(world.track)  # the circuit behind the menu turns at once
			show_settings()
		"music":
			sfx.toggle_music()
			show_settings()
		"theme":
			var order := ["auto", "light", "dark"]
			Save.set_setting("theme", order[(order.find(str(Save.setting("theme", "auto"))) + 1) % order.size()])
			show_settings()
		"version":
			version_tap()
		"update":
			refresh_game()
		"results_next":
			show_menu()


func _opts_now() -> Dictionary:
	if not daily.is_empty():
		return {"mode": "drift", "daily": daily}
	return _pick_opts({"mode": race.mode})


## A run is driven in the class of the car picked for it (when one was).
func _pick_opts(o: Dictionary) -> Dictionary:
	if pick_class != "":
		o.car_class = pick_class
	return o


func _pause() -> void:
	if state != "race":
		return
	state = "pause"
	_touch_id = -1
	var v := hud.open_screen("Paused", track_def.name)
	hud.go_button(hud.actions(), "Resume", "resume")
	hud.tile(v, "Restart", "Back to the start", "restart")
	if tut:
		hud.tile(v, "Skip tutorial", "Straight to the menu", "skip_tutorial")
	hud.tile(v, "Quit to menu", "Leave this run", "quit")
	hud.focus_first()


func _resume() -> void:
	if state != "pause":
		return
	hud.clear_screen()
	state = "race"


func show_menu() -> void:
	_drop_intro()
	state = "menu"
	sfx.music("menu")
	hud.race_ui.visible = false
	if world.track == null or (race != null and world.race == race):
		world.setup(built(Tracks.ALL[0]))
		world.race = null
	race = null
	tut = null
	if not Save.setting("tutorial_offered", false):
		Save.set_setting("tutorial_offered", true)
		var w := hud.open_screen("Welcome to Skidit", "You only steer: the car does the gas. Two minutes to learn to drift?", 520)
		hud.back_button("Skip", "menu")
		hud.go_button(hud.actions(), "Start the tutorial", "tutorial")
		hud.focus_first()
		return
	# the full-screen menu (Guillaume, 2026-12-08): "Livery" in light mode, "Carbon livery" in dark mode
	var shown := _car_pose()
	hud.clear_screen()
	var h := Home.new()
	h.dark = Home.is_dark()
	h.carbon = Home.is_carbon()
	h.credits = Garage.credits()
	h.model = Garage.model_index()
	h.paint = Garage.paint()
	if shown.get("model", -1) == h.model:
		h.from = shown  # the garage's car goes back to its place
	h.rows = _home_rows()
	_shown_day = Daily.today()
	var build: String = ProjectSettings.get_setting("application/config/version", "")
	if new_build > 0:
		h.build_text = "UPDATE TO BUILD %d" % new_build
		h.build_act = "update"
		h.build_hot = true
	elif not OS.has_feature("store"):
		# say when the launch update went wrong, so a stuck build can be told apart from an old one
		var st := str(ProjectSettings.get_setting("skid_circuit/update_status", ""))
		var note := version_note
		if note == "" and (st.begins_with("pack download failed") or st.begins_with("offline")):
			note = "update failed · retry"
		# the commit is left off: the line sits beside SETTINGS and must stay short
		var short := RegEx.create_from_string(" [0-9a-f]{7}$").sub(build, "")
		h.build_text = "build %s%s" % [short if short != "" else "dev", (" · " + note) if note != "" else ""]
	h.picked.connect(func(act, arg): hud.action.emit(act, arg))
	hud.screen = h
	hud.root.add_child(h)
	hud.focus_first()


## The main menu: the two drift modes, the daily challenge and the garage, each with one line of where you are in it
## (Guillaume, 2026-12-12: drift only, so Race and Score Attack sit on the main menu itself).
func _home_rows() -> Array:
	var rows := []
	var wins := 0
	var best := 0
	var best_id := ""
	for id in Tracks.variants():
		wins += Save.drift_wins(id)
		var b := Save.drift_best(id)
		if b > best:
			best = b
			best_id = id
	rows.append({"title": "Race", "sub": "%d drifting rivals · most points wins%s" % [Drift.RACE_RIVALS, (" · %d won" % wins) if wins > 0 else ""], "act": "pick", "arg": "drift_race"})
	rows.append({"title": "Score Attack", "sub": ("Alone · best %s" % _thousands(best)) if best > 0 else "Alone · %d laps · beat the medals" % Drift.LAPS, "act": "pick", "arg": "drift", "medals": best_id})
	var c := Daily.pick(Daily.today())
	var row := Daily.streak(c.day)
	var in_row := (" · %d in a row" % row) if row > 1 else ""
	rows.append({"title": "Daily", "sub": ("Beaten · best %s" % _thousands(Daily.best(c.day)) if Daily.beaten(c.day)
		else "%s on %s" % [Garage.MODELS[c.model].name, Tracks.by_id(c.id).name]) + in_row, "act": "daily"})
	var mi := Garage.model_index()
	var owned := 0
	for i in Garage.MODELS.size():
		if Garage.owns(i) and not Garage.MODELS[i].get("retired", false):
			owned += 1
	rows.append({"title": "Garage", "sub": "%s · %s · %d cars" % [Garage.MODELS[mi].name, Sim.CLASS_NAMES.get(Sim.class_of(mi), "Street"), owned], "act": "garage"})
	return rows


func show_tracks(kind: String) -> void:
	var titles := {"drift": "Score Attack", "drift_race": "Race"}
	var subs := {"drift_race": "Three rivals · two laps · most drift points wins · %d a second off once a car is home" % Drift.BLEED,
		"drift": "Alone · two laps · every bend judged out of 100 · link slides for +50%"}
	var v := hud.open_screen(titles[kind], subs[kind], 620, true)
	hud.screen.set_meta("sub", true)
	# the worlds as big tabs: one tap to another world's tracks (Guillaume, 2026-12-16)
	v.add_child(_tabs(Sim.WORLDS.keys(), str(Save.setting("world", "tarmac")), func(w): _on_action("world", [kind, w]), 46))
	# one big circuit at a time, flipped by a swipe or the arrows like the garage's cars (Guillaume,
	# 2026-12-12: "switch the race choice UX from list to flipping from one track to another"). No
	# road/dirt choice (it "is now implied by the car choice"): best, medals and scores shown are those
	# of the ground your current car drives.
	var world := str(Save.setting("world", "tarmac"))
	var list := Tracks.in_world(world)
	track_view = posmod(track_view, list.size())
	var rev := bool(Save.setting("reverse", false))
	var menu: String = Tracks.way(list[track_view], rev)
	var id := menu
	var d := Tracks.by_id(id)
	var pick := Carousel.new()
	for k in range(-2, 3):
		pick.maps.append(map_line(Tracks.by_id(Tracks.way(list[posmod(track_view + k, list.size())], rev))))
	pick.off = track_slide
	track_slide = 0.0
	pick.dots = list.size()
	pick.dot_i = track_view
	pick.dot_col = Ui.accent_mark()
	pick.custom_minimum_size = Vector2(0, 380)
	pick.step.connect(func(dir: int, off: float):
		track_view = posmod(track_view + dir, list.size())
		track_slide = off + dir
		track_rush = true
		show_tracks(kind))
	v.add_child(_spacer())
	v.add_child(pick)
	_hero_band(pick, track_rush)
	track_rush = false
	var nl := Ui.shadow_label(hud.label(Tracks.by_id(list[track_view]).name, 38, true))  # the switch below says which way
	nl.add_theme_font_override("font", Ui.italic())
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.clip_text = true
	nl.custom_minimum_size.x = 1
	v.add_child(nl)
	var bl := Ui.shadow_label(hud.label(d.blurb, 16, false, Color(1, 1, 1, 0.85)))
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.custom_minimum_size.x = 1
	v.add_child(bl)
	# which way round: an option on the circuit, not a circuit of its own (Guillaume, 2026-12-17)
	var ways := _tabs(["forward", "reverse"], "reverse" if rev else "forward", func(w): _on_action("way", [kind, w]), 24)
	ways.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(ways)
	# one line of your record here, always there so nothing moves from track to track
	var line := ""
	if kind == "drift":
		var db := Save.drift_best(id)
		var tg := Drift.targets(d)
		var n := Drift.medals(d, db)
		line = ("best %s" % _thousands(db)) if db > 0 else "no score yet"
		line += ("  ·  next medal %s" % _thousands(tg[n])) if n < 3 else "  ·  all three medals"
	else:
		var w := Save.drift_wins(id)
		line = ("won %d" % w) if w > 0 else "not won yet"
	var rl := Ui.shadow_label(hud.label(line, 18, true))
	rl.add_theme_font_override("font", Ui.italic_med())
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.clip_text = true
	rl.custom_minimum_size.x = 1
	v.add_child(rl)
	var mr := CenterContainer.new()
	mr.custom_minimum_size = Vector2(0, 40)
	if kind == "drift":
		mr.add_child(Medals.drift(d, 30.0))
	v.add_child(mr)
	v.add_child(_spacer())
	hud.back_button("Back", "menu")
	hud.go_button(hud.actions(), {"drift": "Drift", "drift_race": "Race"}[kind], "choose", [kind, menu])
	hud.focus_first()


## The daily challenge (Daily): the day's circuit and the day's car, nothing to choose, and the score to beat.
func show_daily() -> void:
	_shown_day = Daily.today()
	var c := Daily.pick(_shown_day)
	var d := Tracks.by_id(c.id)
	var m: Dictionary = Garage.MODELS[c.model]
	var v := hud.open_screen("Daily", "Same circuit and car for everyone  ·  next in %s" % Daily.left(), 560, true)
	hud.screen.set_meta("sub", true)
	hud.screen.set_meta("daily", true)
	var line := func(text: String, size: int, font: Font, a := 1.0) -> Label:
		var l := Ui.shadow_label(hud.label(text, size, true, Color(1, 1, 1, a)))
		l.add_theme_font_override("font", font)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 1
		v.add_child(l)
		return l
	v.add_child(_spacer())
	var map := MapSlot.new()
	map.pts = map_line(d)
	map.custom_minimum_size = Vector2(0, 290)
	v.add_child(map)
	line.call(d.name, 34, Ui.italic())
	v.add_child(_spacer())
	var car := Carousel.new()
	car.fixed = true
	for k in 5:
		car.models.append(c.model)
	car.paint = Garage.paint()
	car.stage = _car_stage()
	car.drive_in = garage_drive_in
	garage_drive_in = false
	car.custom_minimum_size = Vector2(0, 240)
	_hero_band(car)
	v.add_child(car)
	line.call(m.name, 34, Ui.italic())
	line.call("%s%s" % [Ui.class_name_of(Sim.class_of(c.model)), "" if Garage.owns(c.model) else "  ·  lent to you for the day"], 16, Ui.italic_med(), 0.85)
	v.add_child(_spacer())
	line.call("SCORE TO BEAT", 16, Ui.italic(), 0.85)
	line.call(_thousands(Daily.target(c)), 64, Ui.italic())
	var best := Daily.best(c.day)
	var row := Daily.streak(c.day)
	var said := "Beat it for %s credits" % _thousands(Daily.PRIZE)
	if Daily.beaten(c.day):
		said = "Beaten  ·  your best %s" % _thousands(best)
	elif best > 0:
		said = "Your best %s  ·  %s credits if you beat it" % [_thousands(best), _thousands(Daily.PRIZE)]
	if row > 1:
		said += "  ·  %d in a row" % row
	line.call(said, 18, Ui.italic_med())
	v.add_child(_spacer())
	hud.back_button("Back", "menu")
	hud.go_button(hud.actions(), "Drift", "daily_go", c)
	hud.focus_first()


## The cars' own layer on the open screen, over the stripe and under the text (Carousel.stage).
func _car_stage() -> Control:
	var st := Control.new()
	st.name = "Stage"
	st.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.screen.add_child(st)
	hud.screen.move_child(st, hud.stripe.get_index() + 1)
	return st


## The cars of a circuit's car pick: every car of the classes that drive there (garage order), yours
## to race and the others to buy on the spot (Guillaume, 2026-12-16). A circuit is driven by its
## world's two classes (Sim.WORLDS): the menus list each ground's version of a shared track in its own world.
static func cars_for(d: Dictionary) -> Array:
	var classes := Sim.track_classes(d)
	return Garage.browse_order().filter(func(mi): return classes.has(Sim.class_of(mi)))


## The garage (Guillaume, 2026-12-07: "a very open garage", "You start with low rate cars and you
## buy the new ones, upgrade them"), then: "scroll from one car to the other, show the rating for each
## of the characteristics, show the upgrade options, and the associated cost". Swipe the big car (or
## tap its sides, or press left/right) to go car to car, class by class; the class chips jump to a
## class. Every car shows the same layout whether you own it or not ("it depends on whether you have
## bought the car already or not, which makes no sense"): only the values and the bottom action change.
## focus: -1 the car, 2+ a paint swatch, 10+ an upgrade, -2 the buy button.
var track_view := 0  # the circuit shown in the track picker (index in Tracks.in_world())
var track_slide := 0.0  # where it slides in from, as garage_slide
var garage_slide := 0.0  # where the shown car slides in from, in car slots (+1 = from the right)
var garage_from := {}  # the main menu's car as the garage opens: it carries over (Carousel.from)
var garage_drive_in := false  # the car pick opens: the car drives in
var garage_rush := false  # the wind behind the car gusts as a new one comes in
var track_rush := false  # and behind the circuit
var garage_msg := ""  # a one-line answer under the ratings (e.g. "1 000 more credits")


## The cars the garage swipes through: every car, or when picking a car for a race only your cars
## that race on that circuit.
func _garage_order() -> Array:
	return cars_for(Tracks.by_id(car_pick.id)) if not car_pick.is_empty() else Garage.browse_order()


func show_garage(focus := -1) -> void:
	var order := _garage_order()
	if not order.has(garage_view):
		garage_view = Garage.model_index()
	var mi := garage_view
	var own := Garage.owns(mi)
	var cls := Sim.class_of(mi)
	# the balance, and how to earn more (Guillaume: "how am I supposed to get more credits?")
	var v: VBoxContainer
	if car_pick.is_empty():
		v = hud.open_screen("Garage", "%s credits  ·  every race and Score Attack run pays, medals pay more" % _thousands(Garage.credits()), 560, true)
	else:
		v = hud.open_screen(Tracks.by_id(car_pick.id).name, "Pick your car or buy one  ·  %s credits" % _thousands(Garage.credits()), 560, true)
	hud.screen.set_meta("sub", true)
	var m: Dictionary = Garage.MODELS[mi]
	var focus_btn: Control = null
	# the garage's worlds as big tabs, as on the track screen; a tap jumps to your car there
	if car_pick.is_empty():
		v.add_child(_tabs(Sim.WORLDS.keys(), Sim.world_of(cls), func(w): _on_action("garage_class", w), 46))
	# the car, big and side on; the cars before and after it only slide in while you swipe
	var car := Carousel.new()
	var at := order.find(mi)
	for d in range(-2, 3):
		car.models.append(order[posmod(at + d, order.size())])
	car.paint = Garage.paint()
	car.stage = _car_stage()
	car.off = garage_slide
	garage_slide = 0.0
	car.from = garage_from
	car.drive_in = garage_drive_in
	garage_from = {}
	garage_drive_in = false
	var in_cls: Array = order.filter(func(x): return Sim.class_of(x) == cls)
	car.dots = in_cls.size()
	car.dot_i = in_cls.find(mi)
	car.dot_col = Ui.class_color(cls)
	car.custom_minimum_size = Vector2(0, 300)
	car.step.connect(func(dir: int, off: float): _garage_step(dir, off))
	_hero_band(car, garage_rush)
	garage_rush = false
	# the screen's spare height is shared out above the car and above the ratings: the car with its
	# name floats in the middle, the ratings, paints and the action settle at the bottom by the thumb
	# (Guillaume, 2026-12-08: it "sits on the top of the screen", "the layout doesn't feel natural")
	v.add_child(_spacer())
	v.add_child(car)
	if focus == -1:
		focus_btn = car
	# name, class, blurb: one line each, so nothing below moves from car to car
	var nl := Ui.shadow_label(hud.label(m.name, 38, true))
	nl.add_theme_font_override("font", Ui.italic())
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.clip_text = true
	v.add_child(nl)
	# the world's two classes, the shown car's lit: one tap to the other class (2026-12-16)
	var wc: Array = Sim.WORLDS[Sim.world_of(cls)]
	var ct := _tabs(wc, cls, func(c): _on_action("garage_class", c), 26)
	ct.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ct)
	var bl := Ui.shadow_label(hud.label(m.blurb, 15, false, Color(1, 1, 1, 0.8)))
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bl.clip_text = true
	bl.custom_minimum_size.x = 1
	v.add_child(bl)
	v.add_child(_spacer())
	# ratings: one bar each, the car's own (no upgrades since 2026-12-16: better cars instead)
	var rt := Garage.rating(mi)
	for k in Garage.STATS.size():
		var stat: String = Garage.STATS[k]
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		v.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		var sl := Ui.shadow_label(hud.label(Garage.STAT_NAMES[stat].to_upper(), 15, true))
		sl.add_theme_font_override("font", Ui.italic())
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(sl)
		var nv := Ui.shadow_label(hud.label(str(rt[stat]), 19, true))
		nv.add_theme_font_override("font", Ui.italic())
		head.add_child(nv)
		var bar := RatingBar.new()
		bar.value = rt[stat]
		bar.base = rt[stat]
		bar.custom_minimum_size = Vector2(0, 22)
		col.add_child(bar)
	# one line for what happens next: always there, so the layout holds
	var line := garage_msg
	garage_msg = ""
	if line == "":
		var in_class: Array = Sim.CLASS_MODELS.get(cls, [])
		var step := "%s %d of %d" % [Sim.CLASS_NAMES.get(cls, cls), in_class.find(mi) + 1, in_class.size()]
		if own:
			line = "Your car  ·  " + step
		elif Garage.credits() >= m.price:
			line = "Buy it to race it  ·  " + step
		else:
			line = "%s more credits: race and score" % _thousands(m.price - Garage.credits())
	var ml := Ui.shadow_label(hud.label(line, 16, false, Color(1, 1, 1, 0.9)))
	ml.add_theme_font_override("font", Ui.italic_med())
	ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ml.clip_text = true
	ml.custom_minimum_size.x = 1
	v.add_child(ml)
	var pl := Ui.shadow_label(hud.label("PAINT · %s" % Garage.PAINTS[Garage.paint_index()].name.to_upper(), 16, true, Color(1, 1, 1, 0.85)))
	pl.add_theme_font_override("font", Ui.italic())
	v.add_child(pl)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	for i in Garage.PAINTS.size():
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = Garage.PAINTS[i].name
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:  # the swatch draws its own ring
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var sw := Swatch.new()
		sw.color = Garage.PAINTS[i].color
		sw.chosen = i == Garage.paint_index()
		b.add_child(sw)
		b.focus_entered.connect(sw.queue_redraw)
		b.focus_exited.connect(sw.queue_redraw)
		b.pressed.connect(_on_action.bind("garage_paint", i))
		g.add_child(b)
		if focus == 2 + i:
			focus_btn = b
	# the action: the same row for every car. Back / Done on the left, the big block on the right
	# under a right thumb (Guillaume, 2026-12-09): Race / Drift, or in the garage Race for your car
	# (to the drift race circuits) and Buy for one on sale
	var ar := hud.actions()
	if not car_pick.is_empty():
		hud.back_button("Back", "tracks", car_pick.kind)
		if own:
			hud.go_button(ar, "Drift" if car_pick.kind == "drift" else "Race", "car", [car_pick.kind, car_pick.id, mi])
		else:
			hud.go_button(ar, "Buy · %s" % _thousands(m.price), "garage_buy", null, Garage.credits() >= m.price)
	else:
		hud.back_button("Done", "menu")
		if own:
			hud.go_button(ar, "Race", "garage_race")
		else:
			var bb := hud.go_button(ar, "Buy · %s" % _thousands(m.price), "garage_buy", null, Garage.credits() >= m.price)
			if focus == -2:
				focus_btn = bb
	if focus_btn:
		focus_btn.grab_focus.call_deferred()
	else:
		hud.focus_first()


## A row of big tabs (the worlds, or a world's two classes): the picked one solid with a bar in its
## colour under it, the others outlined, like the main menu's numbers. on_pick(key) on a tap.
func _tabs(keys: Array, on: String, on_pick: Callable, fs: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	for key in keys:
		var t := BigTab.new()
		t.key = key
		t.on = key == on
		t.fs = fs
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL if fs > 30 else Control.SIZE_FILL
		t.pressed.connect(func(): if not t.on: on_pick.call(key))
		row.add_child(t)
	return row


## The main menu's stripe and wind behind a screen's hero (the circuit or the car), across the whole
## screen. rush: the wind gusts, as when a new circuit or car flips in.
func _hero_band(anchor: Control, rush := false) -> void:
	hud.stripe.anchor = anchor
	if rush:
		hud.stripe.gust()


## Empty room that takes a share of a column's spare height.
static func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Moves the garage one car along (dir -1/+1) from a swipe left `off` slots off centre.
func _garage_step(dir: int, off: float) -> void:
	_on_action("garage_model", dir)
	garage_slide = off + dir
	garage_rush = true
	show_garage()


## 12400 -> "12 400"
static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## A rating as ten slanted blocks: the car's own in the paint colour (edged when it is pale on the page), upgrades in the page's ink,
## the upgrades still on offer outlined, the rest faint. Colours keep their contrast with the page in
## both palettes and for every paint (a yellow or white car on the light page was unreadable).
class RatingBar:
	extends Control
	var value := 0
	var base := 0
	var room := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var n := 10
		var gap := 4.0
		var w := (size.x - gap * (n - 1)) / n
		var k := size.y * 0.3
		var acc := Ui.accent_mark()
		var grey := Ui.button_fill() != Garage.paint()  # a white or black car
		var fill := acc if grey else Ui.accent
		var pale := Ui.contrast(fill, Ui.page()) < 3.0  # a yellow paint on the light page
		for i in n:
			var r := Rect2(Vector2(i * (w + gap), 0), Vector2(w, size.y))
			var col := Ui.ink(0.12)
			if i < base:
				col = fill
			elif i < value:
				col = Ui.ink()
			draw_colored_polygon(Ui.slant(r, k), col)
			if i < base and pale:  # the paint itself, edged so it holds on the page
				var e := Ui.slant(r, k)
				e.append(e[0])
				draw_polyline(e, Ui.ink(0.75), 1.5, true)
			if i >= value and i < value + room:
				var o := Ui.slant(r.grow(-1.0), k)
				o.append(o[0])
				draw_polyline(o, acc, 2.0, true)


## A class chip in the garage: the class colour, filled when it is the shown car's class.
## One big tab: a world or a class name in the main menu's spaced bold type.
class BigTab:
	extends Button
	var key := ""
	var on := false
	var fs := 46
	var _font: Font

	func _ready() -> void:
		flat = true
		for st in ["focus", "normal", "hover", "pressed", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_font = Home._spaced(preload("res://fonts/ChakraPetch-Bold.ttf"), fs * 0.1)
		custom_minimum_size = Vector2(_font.get_string_size(_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * 0.9, fs * 1.55)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _text() -> String:
		if key in ["forward", "reverse"]:
			return key.to_upper()
		return (Sim.WORLD_NAMES[key] if Sim.WORLD_NAMES.has(key) else Ui.class_name_of(key)).to_upper()

	func _col() -> Color:
		if key in ["forward", "reverse"]:
			return Ui.accent_mark()
		return Ui.WORLD_COLORS[key] if Ui.WORLD_COLORS.has(key) else Ui.class_color(key)

	func _draw() -> void:
		var t := _text()
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - w) / 2.0
		var y := fs * 1.0
		var ink := Ui.ink()
		if on:
			draw_string(_font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
			var bh := maxf(4.0, fs * 0.12)
			var k := bh * 1.5
			draw_colored_polygon(Ui.slant(Rect2(x, y + fs * 0.22, w, bh), k), _col())
		else:
			draw_string_outline(_font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(fs * 0.05)), Color(ink, 0.8))
		if has_focus() and not on:
			draw_rect(Rect2(x, y + fs * 0.22, w, 2.0), Color(ink, 0.5))


## The garage's showroom: the car big in the middle, side on (nose right). Guillaume, 2026-12-08:
## "I would like the selected car to be horizontal. Hide the other two": the cars before and after it
## are off screen and only slide in while you swipe. Drag it sideways (or flick, tap a side, press
## left/right) to step car to car; it follows the finger and glides into place. step(dir, off) asks
## for the next car (dir +1) or the previous. Guillaume, 2026-12-14: flipping "happens too quickly":
## one car per swipe, a slower eased glide, a real swipe needed (a third of the way, or a clear flick
## the same way), and no second step until the last one has mostly landed.
class Carousel:
	extends Control
	signal step(dir: int, off: float)
	var models: Array = []  # the cars two before to two after the shown one
	var maps: Array = []  # or circuit maps (centre lines), two before to two after: the track picker
	var paint := Color.WHITE
	var off := 0.0  # slide, in car slots (+ = cars moved right)
	var dots := 0
	var dot_i := 0
	var dot_col := Color.WHITE
	var _drag := false
	var _x0 := 0.0
	var _off0 := 0.0
	var _moved := 0.0
	var _vel := 0.0
	var _glide_from := 0.0  # where the eased glide back to centre started
	var _glide_t := 1.0  # its progress, 0..1 (1 = settled)
	var _cars: Array = []
	const GLIDE_S := 0.5  # a flip's glide into place, seconds
	const SNAP_S := 0.3  # a drag let go short of a flip, back to centre
	const STEP_GAP_MS := 420  # one flip at a time: no new step until the last has landed
	static var _last_step_ms := -100000
	var _top: Control
	var px := 40.0  # the car's pixels per metre
	var stage: Control  # the cars' own layer under the screen's text, so a moving car is never cut off
	# As the screen opens (Guillaume, 2026-12-24: "a very slight turn from the home menu"): the main menu's
	# car carries on from its pose there (`from`), or, in the car pick, the car that left for the circuit
	# drives in (`drive_in`). In step with the Stripe under it. Flips only slide: a car at rest points right.
	var from := {}
	var drive_in := false
	var fixed := false  # one car to look at (the daily challenge): no arrows, no swipe
	var _enter_t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_meta("own_drag", true)  # sideways swipes step the cars; menus leave it its drag
		focus_mode = Control.FOCUS_ALL
		if fixed:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			focus_mode = Control.FOCUS_NONE
		clip_contents = true
		# each car its own node: the paint shader is per canvas item
		for mi in models:
			var c := CarSlot.new()
			c.model = mi
			c.paint = paint
			stage.add_child(c)
			_cars.append(c)
		if stage:
			stage.draw.connect(func(): _pool(stage, get_global_rect().get_center() - stage.global_position))
		for pts in maps:
			var m := MapSlot.new()
			m.pts = pts
			add_child(m)
			_cars.append(m)
		_top = Overlay.new()
		_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_top)
		focus_entered.connect(_top.queue_redraw)
		focus_exited.connect(_top.queue_redraw)
		_glide(off)
		_place()

	func slot() -> float:
		return size.x

	func _process(dt: float) -> void:
		if not _drag and off != 0.0:
			var dur := GLIDE_S if absf(_glide_from) > 0.5 else SNAP_S
			_glide_t = minf(1.0, _glide_t + dt / dur)
			var u := 1.0 - _glide_t
			off = _glide_from * u * u  # ease out: a smooth start, a long soft landing
			if _glide_t >= 1.0:
				off = 0.0
		if size.x > 0.0:
			_enter_t = minf(1.0, _enter_t + minf(dt, 1.0 / 30.0) / Stripe.MOVE_S)
		_place()

	## The shown car, left where it is for DriveOff to move.
	func release() -> Control:
		set_process(false)
		return _cars[2]

	## Where the shown car is and how it is drawn, for the main menu's car to carry on from.
	func pose() -> Dictionary:
		if size.x <= 0.0:
			return {}  # not laid out yet
		var c: CarSlot = _cars[2]
		return {"model": c.model, "at": c.global_position + c.size / 2.0, "rot": c.rot, "px": c.px}

	func _glide(start: float) -> void:
		_glide_from = start
		_glide_t = 0.0

	func _place() -> void:
		# side on, leaving room for the arrows at the sides
		var big := minf((size.x - 170.0) / Sim.CAR_LENGTH, size.y * 0.62 / Sim.CAR_WIDTH)
		px = big
		for i in _cars.size():
			var c: Control = _cars[i]
			var d := float(i - 2) + off
			c.size = size
			c.position = Vector2(d * slot(), 0.0)
			c.modulate.a = 1.0 - smoothstep(0.35, 0.95, absf(d))
			if c is CarSlot:
				c.px = big
				var at := get_global_rect().get_center() + Vector2(d * slot(), 0.0)
				var u := pow(1.0 - _enter_t, 3.0)  # what is left of the way in
				c.rot = 0.0
				if i == 2 and drive_in:
					at.x -= u * get_viewport_rect().size.x
				elif i == 2 and not from.is_empty():
					at = at.lerp(from.at, u)
					c.rot = from.rot * u
					c.px = lerpf(big, from.px, u)
				c.global_position = at - size / 2.0
				c.modulate.a = 1.0 - smoothstep(0.75, 1.0, absf(d))  # off a phone's screen by then; on a wide one it fades
			c.visible = absf(d) < 1.0
			c.queue_redraw()
		queue_redraw()
		if stage:
			stage.queue_redraw()
		if _top:
			_top.queue_redraw()

	func _draw() -> void:
		if stage == null:
			_pool(self, size / 2.0)

	## A soft pool of light under the car, no drawn rim (Guillaume, 2026-12-08: lines around the
	## car clash with the clean page); it fades out smoothly and sets the car off in both palettes.
	func _pool(on: Control, at: Vector2) -> void:
		var c := at + Vector2(0, 6)
		var rx := minf(size.x * 0.5 - 40.0, size.y * 1.6)
		var ry := minf(size.y * 0.34, rx * 0.3)
		for k in 14:
			var f := 1.0 - k * 0.06
			on.draw_colored_polygon(_ellipse(c, rx * f, ry * f), Ui.ink(0.012 if Home.is_dark() else 0.008))

	static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var p := PackedVector2Array()
		for i in 96:
			var t := TAU * i / 96.0
			p.append(c + Vector2(cos(t) * rx, sin(t) * ry))
		return p

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = true
				_x0 = e.position.x
				_off0 = off
				_moved = 0.0
				_vel = 0.0
			elif _drag:
				_drag = false
				_glide(off)
				if _moved < 14.0:
					if e.position.x < size.x * 0.3:
						_go(-1)
					elif e.position.x > size.x * 0.7:
						_go(1)
				elif off < -0.33 or (off < -0.08 and _vel < -1100.0):
					_go(1)
				elif off > 0.33 or (off > 0.08 and _vel > 1100.0):
					_go(-1)
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			_moved = maxf(_moved, absf(e.position.x - _x0))
			_vel = e.velocity.x
			off = clampf(_off0 + (e.position.x - _x0) / slot(), -1.0, 1.0)
			accept_event()
		elif e.is_action_pressed("ui_left"):
			_go(-1)
			accept_event()
		elif e.is_action_pressed("ui_right"):
			_go(1)
			accept_event()

	func _go(dir: int) -> void:
		var now := Time.get_ticks_msec()
		if now - _last_step_ms < STEP_GAP_MS:
			return  # the last car is still gliding in: one car per swipe
		_last_step_ms = now
		step.emit(dir, off)

	## Arrows at the sides and the class's dots, over the cars.
	class Overlay:
		extends Control

		func _ready() -> void:
			mouse_filter = Control.MOUSE_FILTER_IGNORE

		func _draw() -> void:
			var p := get_parent() as Carousel
			if p.fixed:
				return
			var y := size.y * 0.5
			var a := 1.0 if p.has_focus() else 0.85
			for side in [-1.0, 1.0]:
				var x: float = size.x * 0.5 + side * (size.x * 0.5 - 22.0)
				var pts := PackedVector2Array([Vector2(x - side * 10, y - 22), Vector2(x + side * 6, y), Vector2(x - side * 10, y + 22)])
				var sh := PackedVector2Array()
				for q in pts:
					sh.append(q + Vector2(2, 3))
				draw_polyline(sh, Color(0, 0, 0, 0.4), 7.0, true)
				draw_polyline(pts, Ui.ink(a), 6.0, true)
			if p.dots > 1:
				var gap := 18.0
				var x0 := size.x * 0.5 - gap * (p.dots - 1) * 0.5
				for i in p.dots:
					# just under the car (the row can be much taller than the car)
					var c := Vector2(x0 + gap * i, size.y - 9.0 if not p.maps.is_empty() else minf(size.y - 9.0, size.y * 0.5 + p.px * Sim.CAR_WIDTH * 0.5 + 34.0))
					draw_circle(c + Vector2(1, 2), 5.0, Color(0, 0, 0, 0.35))
					draw_circle(c, 5.0 if i == p.dot_i else 4.0, p.dot_col if i == p.dot_i else Ui.ink(0.85))


## One circuit in the track picker: its map, big, the start marked in the accent.
class MapSlot:
	extends Control
	var pts := PackedVector2Array()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if pts.size() < 3:
			return
		var lo := pts[0]
		var hi := pts[0]
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var span := hi - lo
		# room for the arrows at the sides and the dots below
		var box := Vector2(size.x - 150.0, size.y - 60.0)
		var sc := minf(box.x / maxf(span.x, 1.0), box.y / maxf(span.y, 1.0))
		var o := (size - Vector2(0, 24) - span * sc) / 2.0
		var line := PackedVector2Array()
		for i in range(0, pts.size(), 2):
			line.append((pts[i] - lo) * sc + o)
		line.append(line[0])
		var sh := PackedVector2Array()
		for p in line:
			sh.append(p + Vector2(2, 4))
		draw_polyline(sh, Color(0, 0, 0, 0.35), 15.0, true)
		draw_polyline(line, Ui.ink(), 11.0, true)
		# the start: a chequered-flag dot in the accent, and an arrow for the way round
		var dir := (line[1] - line[0]).normalized()
		draw_circle(line[0], 11.0, Ui.accent_mark())
		var tip := line[0] + dir * 30.0
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([tip + dir * 12.0, tip + side * 10.0, tip - side * 10.0]), Ui.accent_mark())


## One car in the showroom, from above, side on, nose right (turned by `rot` on its way from the main menu).
class CarSlot:
	extends Control
	var model := 0
	var paint := Color.WHITE
	var px := 40.0
	var rot := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Garage.draw_preview(self, size / 2.0, px, model, paint, rot)


## A paint swatch: a slanted chip of the colour, ringed when chosen.
class Swatch:
	extends Control
	var color := Color.WHITE
	var chosen := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var r := Rect2(Vector2(4, 6), size - Vector2(8, 12))
		var k := r.size.y * 0.3
		draw_colored_polygon(Ui.slant(Rect2(r.position + Vector2(3, 4), r.size), k), Color(0, 0, 0, 0.35))
		draw_colored_polygon(Ui.slant(r, k), color)
		draw_colored_polygon(Ui.slant(Rect2(r.position + Vector2(k * 0.5, 0), Vector2(r.size.x - k, r.size.y * 0.4)), k * 0.4), Color(1, 1, 1, 0.18))
		var p := (get_parent() as Button)
		if chosen or (p and p.has_focus()):
			var o := Ui.slant(r.grow(4), k)
			o.append(o[0])
			draw_polyline(o, Color.WHITE, 3.0 if chosen else 2.0, true)


func show_settings() -> void:
	var v := hud.open_screen("Settings", "", 560)
	hud.screen.set_meta("sub", true)
	hud.button(v, "Touch wheel: %s" % ("inverted" if invert else "normal"), "invert")
	hud.note(v, "Turn the wheel at the bottom: put a finger on it (or anywhere) and turn it round.", 15)
	hud.button(v, "Sound: %s" % ("off" if sfx.muted else "on"), "mute")
	hud.button(v, "Music: %s" % ("off" if not sfx.music_on else "on"), "music")
	var th := str(Save.setting("theme", "auto"))
	hud.button(v, "Menu look: %s" % {"auto": "follows the phone", "light": "light", "dark": "dark"}.get(th, th), "theme")
	hud.button(v, "Night circuits: %s" % {"auto": "with dark mode", "on": "always", "off": "never"}.get(Save.setting("night", "auto"), "with dark mode"), "night")
	hud.note(v, "Keys: arrows or A/D steer · P pause · M sound", 15)
	hud.back_button("Back", "menu")
	hud.focus_first()


func show_results() -> void:
	state = "results"
	if battle:
		_drift_race_results()
		return
	if not daily.is_empty():
		_daily_results()
		return
	_drift_results()


## The end of a drift race: everyone by points, what the clock took off each, credits by place.
func _drift_race_results() -> void:
	if not battle.over:  # left early: the rest of the field is settled as it stands
		battle.over = true
		for c in race.cars:
			(battle.scores[c] as Drift).bank()
	var order := battle.order(race)
	var place := order.find(player) + 1
	var pay := Garage.race_pay(place) + clampi(drift.score / 20, 0, 1500)
	Garage.add_credits(pay)
	if place == 1:
		Save.offer_drift_win(track_def.id)
	var v := hud.open_screen("%s place" % Hud.ordinal(place), "%s · most points wins" % track_def.name, 600)
	var pl := Ui.shadow_label(hud.label("+%s credits  ·  %s in the bank" % [_thousands(pay), _thousands(Garage.credits())], 22, true, Ui.accent_on_page()))
	pl.add_theme_font_override("font", Ui.italic())
	v.add_child(pl)
	hud.gap(v, 6)
	_board_row(v, ["", "Driver", "Drift", "Time", "Points"], Color(1, 1, 1, 0.55), 15, false)
	for i in order.size():
		var c: Sim.Car = order[i]
		var d: Drift = battle.scores[c]
		var bled: int = battle.bled.get(c, 0)
		var home := ("-%s" % _thousands(bled)) if bled > 0 else "-"
		if not c.finished:
			home = "DNF " + home
		_board_row(v, [str(i + 1), c.name, _thousands(d.score + bled), home, _thousands(d.score)],
			Ui.accent_on_page() if c.is_player else Color.WHITE, 24, c.is_player)
	hud.note(v, "First home loses nothing. After that, every car still racing loses %d points a second." % Drift.BLEED, 15)
	var a := hud.actions()
	hud.back_button("Menu", "menu")
	hud.go_button(a, "Race again", "restart")
	hud.focus_first()


## The end of a drift run: the score, the medals it reached, credits, and how it was made.
func _drift_results() -> void:
	var before := Save.drift_best(track_def.id)
	var rec := Save.offer_drift(track_def.id, drift.score)
	var had := Drift.medals(track_def, before)
	var got := Drift.medals(track_def, drift.score)
	var pay := mini(3000, drift.score / 10)
	if got > had:
		pay += [0, 500, 1000, 2000][got] - [0, 500, 1000, 2000][had]
	Garage.add_credits(pay)
	var sub: String = track_def.name
	if got > had:
		sub = "%s medal on %s!" % [["", "Bronze", "Silver", "Gold"][got], track_def.name]
	elif rec:
		sub = "New best on %s!" % track_def.name
	var v := hud.open_screen(_thousands(drift.score), sub, 600)
	var ml := HBoxContainer.new()
	ml.alignment = BoxContainer.ALIGNMENT_CENTER
	ml.add_child(Medals.drift(track_def, 34.0, drift.score))
	v.add_child(ml)
	if pay > 0:
		var pl := Ui.shadow_label(hud.label("+%s credits  ·  %s in the bank" % [_thousands(pay), _thousands(Garage.credits())], 22, true, Ui.accent_on_page()))
		pl.add_theme_font_override("font", Ui.italic())
		v.add_child(pl)
	hud.gap(v, 6)
	var tg := Drift.targets(track_def)
	var rows := [
		["Score", _thousands(drift.score)],
		["Best before", _thousands(before) if before > 0 else "-"],
		["Average corner", ("%d / 100" % drift.average()) if drift.judged > 0 else "-"],
		["Best corner", _thousands(drift.best_corner)],
		["Corners linked", ("%d of %d" % [drift.links, drift.judged]) if drift.judged > 0 else "-"],
		["Time sliding", "%.0f s" % drift.drift_time],
		["Penalties", ("-" + _thousands(drift.penalties)) if drift.penalties > 0 else "-"],
		["Bronze · silver · gold", "%s · %s · %s" % [_thousands(tg[0]), _thousands(tg[1]), _thousands(tg[2])]],
	]
	for r in rows:
		_board_row(v, ["", r[0], r[1]], Ui.accent_on_page() if r[0] == "Score" else Color.WHITE, 22, r[0] == "Score")
	var a := hud.actions()
	hud.back_button("Menu", "menu")
	hud.go_button(a, "Drift again", "restart")
	hud.focus_first()


## The end of a daily challenge run: beaten or how far off, the day's prize, and how it was made.
func _daily_results() -> void:
	var goal := Daily.target(daily)
	var before := Daily.best(daily.day)
	var won := Daily.offer(daily, drift.score)
	var pay := mini(3000, maxi(0, drift.score / 10)) + (Daily.PRIZE if won else 0)
	Garage.add_credits(pay)
	var sub := "%s short of %s" % [_thousands(goal - drift.score), _thousands(goal)]
	if won:
		var row := Daily.streak(daily.day)
		sub = "Daily challenge beaten" + (", %d in a row!" % row if row > 1 else "!")
	elif drift.score >= goal:
		sub = "New best today!" if drift.score > before else "Beaten again"
	var v := hud.open_screen(_thousands(drift.score), sub, 600)
	if pay > 0:
		var pl := Ui.shadow_label(hud.label("+%s credits  ·  %s in the bank" % [_thousands(pay), _thousands(Garage.credits())], 22, true, Ui.accent_on_page()))
		pl.add_theme_font_override("font", Ui.italic())
		v.add_child(pl)
	hud.gap(v, 6)
	for r in [
		["Score", _thousands(drift.score)],
		["Score to beat", _thousands(goal)],
		["Your best before", _thousands(before) if before > 0 else "-"],
		["Average corner", ("%d / 100" % drift.average()) if drift.judged > 0 else "-"],
		["Corners linked", ("%d of %d" % [drift.links, drift.judged]) if drift.judged > 0 else "-"],
		["Penalties", ("-" + _thousands(drift.penalties)) if drift.penalties > 0 else "-"],
		["Circuit", track_def.name],
		["Car", Garage.MODELS[daily.model].name],
	]:
		_board_row(v, ["", r[0], r[1]], Ui.accent_on_page() if r[0] == "Score" else Color.WHITE, 22, r[0] == "Score")
	var a := hud.actions()
	hud.back_button("Menu", "menu")
	hud.go_button(a, "Drift again" if Daily.beaten(daily.day) else "Try again", "restart")
	hud.focus_first()


## One line of a results or standings board across the column: the place, the name filling the
## middle, the numbers right-aligned; a thin rule under it.
func _board_row(v: VBoxContainer, cells: Array, col: Color, size: int, bold: bool) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	r.custom_minimum_size.y = 26 if size < 20 else 46
	for i in cells.size():
		var l := hud.label(cells[i], size, bold or i == 0, col)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 0:
			l.custom_minimum_size.x = 34
		elif i == 1:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			l.custom_minimum_size.x = 118
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(l)
	v.add_child(r)
	if size >= 20:
		var rule := ColorRect.new()
		rule.color = Color(Ui.ink(), 0.12)
		rule.custom_minimum_size.y = 1
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(rule)


# ---------------------------------------------------------------------------------------
# Updates (like the other games): scripts/boot.gd updates at launch; this looks again from the
# menu, so a build published while the game is open is offered too.

## Set when update.json names a newer build than the one running.
var new_build := 0
var version_note := ""


## Returns false when it could not look (no update address, store build, offline); then
## `update_error` says why, for the version line.
var update_error := ""


func check_update() -> bool:
	var url: String = ProjectSettings.get_setting("skid_circuit/update_url", "")
	if url == "" or OS.has_feature("store"):
		update_error = "no update address"
		return false
	# A PR build's preview is deleted when the PR closes: its update.json then answers 404, so
	# follow main like the launch check does (boot.gd).
	var r: Array = []
	for base in update_bases(url, ProjectSettings.get_setting("skid_circuit/update_fallback_url", "")):
		# a phone on mobile data can be slow to answer: wait longer, and try twice
		for attempt in 2:
			var http := HTTPRequest.new()
			http.timeout = 15
			add_child(http)
			if http.request(base + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
				http.queue_free()
				update_error = "could not start the request"
				continue
			r = await http.request_completed
			http.queue_free()
			if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
				break
			update_error = ("error %d" % r[1]) if r[0] == HTTPRequest.RESULT_SUCCESS else _http_error(r[0])
			var gone: bool = r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 404
			r = []
			if gone:
				break  # no point asking a deleted preview twice
		if not r.is_empty():
			break
	if r.is_empty():
		return false
	update_error = ""
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	var have := int(ProjectSettings.get_setting("skid_circuit/build", 0))
	var running := str(ProjectSettings.get_setting("application/config/version", ""))
	if d is Dictionary and int(d.get("build", 0)) > have and not running.begins_with("b%d" % int(d.get("build", 0))):
		new_build = int(d.build)
		if state == "menu" and hud.screen and not hud.screen.has_meta("sub"):
			show_menu()
	return true


## Where the menu looks for update.json: the build's own address, then main's for a PR build.
static func update_bases(url: String, fallback: String) -> Array:
	return [url] if fallback == "" or fallback == url else [url, fallback]


static func _http_error(code: int) -> String:
	match code:
		HTTPRequest.RESULT_CANT_RESOLVE: return "no internet"
		HTTPRequest.RESULT_CANT_CONNECT: return "no internet"
		HTTPRequest.RESULT_TIMEOUT: return "timed out"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "secure connection failed"
		HTTPRequest.RESULT_CONNECTION_ERROR: return "connection dropped"
	return "network error %d" % code


## The menu's version line: restarts into a newer build if one is known, else looks now.
func version_tap() -> void:
	if new_build > 0:
		refresh_game()
		return
	version_note = "checking…"
	show_menu()
	var ok := await check_update()
	version_note = "" if new_build > 0 else ("latest version" if ok else "%s · retry" % update_error)
	if state == "menu":
		show_menu()


## Restarts the game so the launch check loads the newest build.
func refresh_game() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		OS.set_restart_on_exit(true)
		get_tree().quit()


# ---------------------------------------------------------------------------------------
# Tutorial

func start_tutorial() -> void:
	tut = null
	start_race(Tracks.by_id(Tutorial.TRACK), {"mode": "drift"})
	tut = Tutorial.new(self)
	race.time = -1.5  # a short countdown
	_beeps = 2
	hud.flash("Tutorial", "", 1.2, true)


func tutorial_done() -> void:
	Save.set_setting("tutorial_done", true)
	state = "results"
	var v := hud.open_screen("You're ready", "Hold a turn to slide, link slides to multiply, keep off the walls and the grass. Score Attack is waiting.", 520)
	hud.back_button("Menu", "menu")
	hud.go_button(hud.actions(), "Score Attack", "pick", "drift")
	hud.focus_first()
