class_name Game
extends Node2D
## Skidit: menus, races, the championship, time trials and input. The rules of driving
## live in sim.gd; this file runs them, reads the controls and shows the screens.
##
## Command line (after --): --autoplay (the player's car drives itself), --track=<id>,
## --mode=race|trial|drift|drift_race, --tutorial, --theme=light|dark, --touch (show the touch steering wheel), --shot=<png> --shot-at=<seconds>: save a screenshot and quit.

var world: World
var hud: Hud
var sfx: Sfx

var state := "menu"  # menu, race, pause, results
var race: Sim.Race
var player: Sim.Car
var track_def: Dictionary
var _tracks := {}  # id -> built Sim.Track
var _maps := {}  # id -> centre line, for menu maps
var _menu_t := 0.0
var _after_finish := -1.0
var _beeps := 0
var _final_lap_said := false

# the championship in progress: {cup, round, points: {name: pts}}
var cup_run := {}
## The level of the race being driven: "easy", "normal" (Medium) or "pro" (Hard). Picked for each
## race; winning on it earns that circuit's medal.
var race_level := "easy"
var pick_class := ""  # the class picked for a quick race or time trial ("" = the usual)
var car_pick := {}  # picking the car for a race in the garage view: {kind, id}; empty in the real garage
var garage_view := -1  # the car shown in the garage (may be one you don't own yet)

# drift mode's scoring (Drift), or null in other races
var drift: Drift = null
# a drift race (rivals on the same scoring, the most points wins), or null; `drift` is then the player's
var battle: Drift.Battle = null
var _auto_rival: Drift.Rival = null  # --autoplay in a drift race drives like a rival

# the tutorial in progress, or null
var tut: Tutorial = null

# time trial: this lap's poses at 20 Hz, and the ghost to race
var _rec := PackedVector3Array()
var _rec_t := 0.0
var _ghost := PackedVector3Array()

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


func _ready() -> void:
	world = World.new()
	add_child(world)
	hud = Hud.new()
	add_child(hud)
	hud.action.connect(_on_action)
	sfx = Sfx.new()
	add_child(sfx)
	invert = Save.setting("invert", false)
	Ui.accent = Garage.accent_for(Garage.paint())
	world.cam_mode = Save.setting("camera", "chase")
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	autoplay = autoplay or args.has("autoplay")
	touch_seen = args.has("touch")
	_shot = args.get("shot", "")
	_shot_at = float(args.get("shot-at", "6"))
	_shot_when = args.get("shot-when", "")  # "under": as soon as the followed car is under a faded bridge
	if args.has("theme"):  # screenshots: --theme=light|dark|auto (saved, like the Settings row)
		Save.set_setting("theme", args.theme)
	if args.has("car"):
		Save.set_setting("car_model", int(args.car))
	if args.has("paint"):
		Save.set_setting("car_paint", int(args.paint))
	Ui.accent = Garage.accent_for(Garage.paint())
	race_level = args.get("level", Save.setting("level", Save.setting("handling", "easy")))
	check_update()
	if args.has("tutorial"):
		start_tutorial()
	elif args.has("track"):
		start_race(Tracks.by_id(args.track), {"mode": args.get("mode", "race"), "rivals": 0 if args.get("mode", "") == "trial" else 5})
		if autoplay and battle:
			_auto_rival = Drift.make_rival(3)
	else:
		show_menu()
		# preview a menu straight away (screenshots): --screen=cups|quick|trial|drift|drift_results|levels|cars|settings
		match args.get("screen", ""):
			"cups": show_cups()
			"quick", "trial", "drift", "drift_race": show_tracks(args.screen)
			"drift_modes": show_drift_modes()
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
			"levels": show_levels("quick", Tracks.ALL[0].id)
			"settings": show_settings()
			"garage":  # --car=<model id> to show that car
				garage_view = Garage.MODELS.map(func(m): return m.id).find(args.get("car", ""))
				show_garage()
			"cars": _on_action("choose", ["quick", Tracks.ALL[0].id])
			"pause":
				start_race(Tracks.ALL[0], {"mode": "race", "rivals": 5})
				_pause()
			"drift_results":  # a made-up drift run's results
				start_race(Tracks.ALL[0], {"mode": "drift"})
				drift.score = 12840
				drift.best_chain = 5120
				drift.drift_time = 61.0
				drift.lost = 4
				show_results()
			"results", "cup_results", "standings", "final":
				if args.screen != "results":
					cup_run = {"cup": 0, "round": 0, "points": {}, "level": race_level}
					if args.screen == "final":
						cup_run.round = Cups.ALL[0].tracks.size() - 1
				_shot_race()
				show_results()
				if args.screen == "standings" or args.screen == "final":
					_cup_next()


## Screenshots of the end-of-race screens: a one-lap race driven to the end by the AI, in one go.
func _shot_race() -> void:
	start_race(Tracks.ALL[0], {"mode": "race", "rivals": 5, "laps": 1})
	player.ai = Sim.make_ai(0.95)
	for i in 30 * 600:
		Sim.step_race(race, 1.0 / 30.0)
		if race.cars.all(func(c): return c.finished):
			break
	world.race = null


## A circuit's outline for a menu map. Only the centre line: building every circuit in full for its
## map made the Quick race menu take seconds to open (Guillaume, 2026-12-07).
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

## opts: mode ("race" / "trial"), rivals, skill, laps.
func start_race(def: Dictionary, opts := {}) -> void:
	track_def = def
	sfx.gravel = def.get("surface", "tarmac") == "gravel"
	var t := built(def)
	if world.track != t:
		world.setup(t)
	var mode: String = opts.get("mode", "race")
	var ro := {"mode": mode, "rivals": opts.get("rivals", 5), "skill": opts.get("skill", 0.9),
		"laps": opts.get("laps", 99 if mode == "trial" else def.get("laps", 3))}
	if mode == "trial":
		ro.player_slot = 0
	ro.tuning = Sim.HANDLING.get("easy" if tut else race_level, {})
	drift = null
	battle = null
	if mode == "drift_race":
		# rivals who drift too, on the same scoring and feel as Score Attack (Drift.battle)
		ro.rivals = Drift.RACE_RIVALS
		ro.player_slot = 2
		ro.laps = Drift.RACE_LAPS
		ro.tuning = Sim.HANDLING[Drift.LEVEL].duplicate()
		ro.tuning.merge(Drift.TUNING, true)
	if mode == "drift":
		# alone, two laps, the Medium feel with the power kept on in a slide (Drift.TUNING)
		ro.rivals = 0
		ro.player_slot = 0
		ro.laps = Drift.LAPS
		ro.tuning = Sim.HANDLING[Drift.LEVEL].duplicate()
		ro.tuning.merge(Drift.TUNING, true)
		drift = Drift.new(t.half)
	ro.player_color = Garage.paint()
	ro.player_model = Garage.model_index()
	# a cup is raced in its class of car: yours if it fits, else your car in that class
	if opts.has("car_class"):
		ro.car_class = opts.car_class
		if Sim.class_of(ro.player_model) != opts.car_class:
			ro.player_model = Garage.car_for_class(opts.car_class)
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
	if autoplay and not drift:
		player.ai = Sim.make_ai(0.92)
	world.set_race(race)
	world.focus = player
	world.snap_camera()
	_ghost = Save.ghost(def.id) if mode == "trial" else PackedVector3Array()
	world.ghost_on = not _ghost.is_empty()
	world.ghost_pose = Vector3(0, 0, INF)
	_rec.clear()
	_rec_t = 0.0
	_after_finish = -1.0
	_beeps = 0
	_final_lap_said = false
	hud.clear_screen()
	hud.coach("", "", 0, 0)
	hud.race_ui.visible = true
	hud.set_touch(touch_seen)
	hud.drift = drift
	hud.battle = battle
	hud.drift_target = _drift_next_target() if drift and not battle else 0
	var sub: String = "Time trial: beat your ghost" if mode == "trial" else _race_sub()
	if drift:
		sub = "Slide to score · link slides · keep off walls and grass"
	if battle:
		sub = "Most points wins · once someone finishes, the rest lose points"
	hud.flash(def.name, sub, 2.4, true)
	state = "race"


func _race_sub() -> String:
	if cup_run.is_empty():
		return "%d laps · steer only, the car does the gas" % race.laps
	var cup: Dictionary = Cups.ALL[cup_run.cup]
	return "%s · race %d of %d" % [cup.name, cup_run.round + 1, cup.tracks.size()]


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	var view := get_viewport().get_visible_rect().size
	if _shot != "":
		_shot_timer += dt
		var ready := _shot_timer >= _shot_at
		if _shot_when == "under":
			ready = world._deck != null and is_instance_valid(world._deck) and world._deck.modulate.a <= 0.31
		if ready:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_shot)
			print("shot saved: ", _shot)
			get_tree().quit()
			_shot = ""
	match state:
		"menu":
			_menu_t += dt
			if world.track:
				world.fly(_menu_t, dt, view)
			sfx.update(null, [], false)
		"race", "results":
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
			_ghost_step(dt)
			if tut:
				tut.update(dt)
			world.tick_effects(dt)
			world.update_camera(dt, view)
			var order := Sim.standings(race)
			if battle:
				order = battle.order(race)
				for k in order.size():
					order[k].place = k + 1
			hud.update_race(race, player, order, Save.best_lap(track_def.id), dt)
			if _touch_id < 0:
				_wheel *= exp(-dt * 14.0)  # spring back to centre
				if absf(_wheel) < 0.01:
					_wheel = 0.0
			hud.wheel.angle = _wheel if _touch_id >= 0 or _wheel != 0.0 else player.in_steer * Hud.TouchWheel.LOCK * 0.5
			hud.wheel.active = _touch_id >= 0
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
	if c != player:
		return
	if e.type == "lap":
		var rec := Save.offer_lap(track_def.id, e.time) if not drift else false
		if tut:
			pass
		elif drift:
			if c.lap == race.laps:
				hud.flash("Final lap", "%s points so far" % _thousands(drift.score), 1.4, true)
		elif race.mode == "trial":
			if rec or _ghost.is_empty():
				Save.set_ghost(track_def.id, _rec.duplicate())
				_ghost = _rec.duplicate()
				world.ghost_on = true
			hud.flash(Hud.fmt(e.time), "New record!" if rec else "Record %s" % Hud.fmt(Save.best_lap(track_def.id)), 1.6, true)
		elif not c.finished:
			if c.lap == race.laps and not _final_lap_said:
				_final_lap_said = true
				hud.flash("Final lap", "Lap %s%s" % [Hud.fmt(e.time), "  · new record!" if rec else ""], 1.6, true)
			else:
				hud.flash(Hud.fmt(e.time), "New record!" if rec else "", 1.2, true)
		if rec:
			sfx.shot("win", 0.6)
		_rec = PackedVector3Array()
		_rec_t = 0.0
	elif e.type == "finish" and battle:
		# banked by the battle already; the first home loses nothing, the rest bled on the way
		var bled: int = battle.bled.get(player, 0)
		hud.flash("Home first!" if e.place == 1 else "Home %s" % Hud.ordinal(e.place),
			"No points lost" if bled == 0 else "-%s for the time" % _thousands(bled), 2.5)
		sfx.shot("win" if e.place == 1 else "whoosh", 1.0)
		player.ai = Sim.make_ai(0.85)
		_after_finish = 0.0
	elif e.type == "finish" and drift:
		for b in drift.bank():
			_on_drift(b)
		var best := Save.drift_best(track_def.id)
		hud.flash(_thousands(drift.score), "New best!" if drift.score > best else "Best %s" % _thousands(best), 2.5)
		sfx.shot("win", 1.0)
		player.ai = Sim.make_ai(0.85)
		_after_finish = 0.0
	elif e.type == "finish":
		var sub := "Finished!" if e.place > 1 else "You win!"
		if e.place == 1 and race.mode == "race" and not tut and Save.award_medal(track_def.id, race_level):
			sub = "%s medal: %s won on %s!" % [Medals.METAL[race_level].capitalize(), track_def.name, Medals.NAMES[race_level]]
		hud.flash(Hud.ordinal(e.place), sub, 2.5)
		sfx.shot("win" if e.place <= 3 else "whoosh", 1.0)
		player.ai = Sim.make_ai(0.85)  # cruise round while the others finish
		_after_finish = 0.0


## Drift scoring events: a slide linked into the chain, a chain banked, a chain lost.
func _on_drift(e: Dictionary) -> void:
	match e.type:
		"link":
			sfx.shot("beep", 0.5)
			hud.drift_pop("x%d" % e.mult)
		"bank":
			hud.drift_bank(Drift.praise(e.points), "+" + _thousands(e.points))
			sfx.shot("win" if e.points >= 1500 else "beep", 0.45 if e.points >= 1500 else 0.7)
			var tg := _drift_next_target()
			if tg != hud.drift_target:
				hud.drift_target = tg
		"lost":
			var word := "WALL" if e.why == "wall" else "OFF TRACK"
			var pen: int = e.get("penalty", 0)
			var kept: int = e.get("kept", 0)
			hud.drift_bank(word, ("+%s at x1" % _thousands(kept)) if kept > 0 else ("-%s" % _thousands(pen) if pen > 0 else ""), true)
			sfx.shot("whoosh", 0.8)


## The next drift medal to beat on this circuit (0 when gold is already beaten this run).
func _drift_next_target() -> int:
	var have := maxi(Save.drift_best(track_def.id), drift.score if drift else 0)
	for v in Drift.targets(track_def):
		if have < v:
			return v
	return 0


## Records the player's lap at 20 Hz and moves the ghost along its best lap.
func _ghost_step(dt: float) -> void:
	if race.mode != "trial" or tut != null or race.time < 0.0 or player.lap < 1:
		return
	var lt := race.time - player.lap_start
	_rec_t += dt
	if _rec_t >= 0.05:
		_rec_t -= 0.05
		_rec.append(Vector3(player.x, player.y, player.h))
	if _ghost.size() > 1:
		var f := lt / 0.05
		var i := int(f)
		if i + 1 < _ghost.size():
			var a := _ghost[i]
			var b := _ghost[i + 1]
			var w := f - i
			world.ghost_pose = Vector3(lerpf(a.x, b.x, w), lerpf(a.y, b.y, w), a.z + Sim.wrap_angle(b.z - a.z) * w)
		else:
			world.ghost_pose = Vector3(0, 0, INF)


# ---------------------------------------------------------------------------------------
# Input: steering only. Keys, a gamepad, or a finger sliding anywhere on the screen.

func _read_input() -> void:
	if player.ai != null:
		return
	if autoplay and battle:
		if _auto_rival == null:
			_auto_rival = Drift.make_rival(3)
		Drift.drive(player, _auto_rival, race.track, race.cars, race.time)
		return
	if autoplay and drift:
		player.in_steer = Drift.bot_key(race.track, player)  # the autopilot drifts
		player.in_analog = false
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
			KEY_C:
				_toggle_camera()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == "race":
		_pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED and state == "menu":
		check_update()  # the app may have sat in the background while a new build came out
		if world.track and (world.night != null) != Night.wanted():
			world.setup(world.track)  # the phone went into (or out of) dark mode meanwhile


func _back() -> void:
	match state:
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
			cup_run = {}
			tut = null
			show_menu()
		"menu":
			car_pick = {}
			show_menu()
		"cups":
			if state != "menu":
				show_menu()
			show_cups()
		"cup":
			tut = null
			cup_run = {"cup": arg, "round": 0, "points": {}, "level": race_level}
			_cup_race()
		"pick":
			car_pick = {}
			show_tracks(arg)
		"choose":
			if arg[0] == "cup":
				pick_class = ""
				show_levels(arg[0], arg[1])
			else:
				var cars := cars_for(Tracks.by_id(arg[1]))
				if cars.size() > 1:
					# the garage, showing only your cars that race here (Guillaume, 2026-12-07:
					# "choose the car by seeing it like in the garage")
					car_pick = {"kind": arg[0], "id": arg[1]}
					garage_view = Garage.model_index() if cars.has(Garage.model_index()) else cars[0]
					show_garage()
				else:
					_on_action("car", [arg[0], arg[1], cars[0]])
		"car":
			car_pick = {}
			if Garage.owns(arg[2]):
				Garage.choose(arg[2])  # the car picked to race becomes your car
			pick_class = Sim.class_of(arg[2])
			# the car picks the ground (Guillaume, 2026-12-12: road or dirt "is now implied by the car
			# choice"): rally cars drive the dirt version, every other car the tarmac one
			var on := Tracks.on_ground(arg[1], pick_class)
			if arg[0] == "drift" or arg[0] == "drift_race":
				_on_action(arg[0], on)  # no level to pick: drift is scored in points
			else:
				show_levels(arg[0], on)
		"level":
			race_level = arg[2]
			Save.set_setting("level", race_level)
			_on_action(arg[0], arg[1])
		"garage_race":
			show_tracks("quick")
		"quick":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), _pick_opts({"mode": "race", "skill": _skill_for(arg)}))
		"trial":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), _pick_opts({"mode": "trial", "rivals": 0}))
		"drift":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), _pick_opts({"mode": "drift", "rivals": 0}))
		"drift_race":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), _pick_opts({"mode": "drift_race"}))
		"drift_modes":
			car_pick = {}
			show_drift_modes()
		"settings":
			show_settings()
		"garage":
			car_pick = {}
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
			var order := _garage_order()
			var to := Garage.car_for_class(str(arg))
			if not order.has(to):
				to = order.filter(func(x): return Sim.class_of(x) == str(arg)).front()
			garage_slide = float(signi(order.find(to) - order.find(garage_view)))
			garage_view = to
			if Garage.owns(to):
				Garage.choose(to)
			show_garage()
			sfx.rev(garage_view)
		"garage_buy":
			var price: int = Garage.MODELS[garage_view].price
			if Garage.buy(garage_view):
				Garage.choose(garage_view)
				garage_msg = "Yours! Upgrade it with the chips above"
			else:
				garage_msg = "%s more credits: win races and cups" % _thousands(price - Garage.credits())
			show_garage(-2)
		"garage_up":
			var stat := str(arg)
			var cost := Garage.upgrade_cost(garage_view, stat)
			if not Garage.owns(garage_view):
				garage_msg = "Buy the %s first to upgrade it" % Garage.MODELS[garage_view].name
			elif cost < 0:
				garage_msg = "%s is maxed out" % Garage.STAT_NAMES[stat]
			elif not Garage.upgrade(garage_view, stat):
				garage_msg = "%s more credits for that upgrade" % _thousands(cost - Garage.credits())
			show_garage(10 + Garage.STATS.find(stat))
		"garage_paint":
			Save.set_setting("car_paint", int(arg))
			Ui.accent = Garage.accent_for(Garage.paint())
			hud.refresh_accent()
			show_garage(2 + int(arg))
		"invert":
			invert = not invert
			Save.set_setting("invert", invert)
			show_settings()
		"camera":
			_toggle_camera()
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
			if not cup_run.is_empty():
				_cup_next()
			else:
				show_menu()


func _opts_now() -> Dictionary:
	if race.mode == "drift":
		return _pick_opts({"mode": "drift", "rivals": 0})
	if race.mode == "drift_race":
		return _pick_opts({"mode": "drift_race"})
	if race.mode == "trial":
		return _pick_opts({"mode": "trial", "rivals": 0})
	if not cup_run.is_empty():
		return {"mode": "race", "skill": Cups.ALL[cup_run.cup].skill, "car_class": Cups.car_class(cup_run.cup)}
	return _pick_opts({"mode": "race", "skill": _skill_for(track_def.id)})


## A quick race or time trial is run in the class picked for it (when one was).
func _pick_opts(o: Dictionary) -> Dictionary:
	if pick_class != "":
		o.car_class = pick_class
	return o


## Quick races use the skill of the cup the track belongs to.
func _skill_for(id: String) -> float:
	for cup in Cups.ALL:
		if cup.tracks.has(id):
			return cup.skill
	return 0.9


func _toggle_camera() -> void:
	world.cam_mode = "map" if world.cam_mode == "chase" else "chase"
	Save.set_setting("camera", world.cam_mode)


func _pause() -> void:
	if state != "race":
		return
	state = "pause"
	_touch_id = -1
	var v := hud.open_screen("Paused", track_def.name)
	hud.go_button(hud.actions(), "Resume", "resume")
	hud.tile(v, "Restart", "Back to the grid" + (", the championship goes on" if not cup_run.is_empty() else ""), "restart")
	if tut:
		hud.tile(v, "Skip tutorial", "Straight to the menu", "skip_tutorial")
	hud.tile(v, "Quit to menu", "Leave this race", "quit")
	hud.focus_first()


func _resume() -> void:
	if state != "pause":
		return
	hud.clear_screen()
	state = "race"


func show_menu() -> void:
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
		var w := hud.open_screen("Welcome to Skidit", "You only steer: the car does the gas. Two minutes to learn the drift and the slipstream?", 520)
		hud.back_button("Skip", "menu")
		hud.go_button(hud.actions(), "Start the tutorial", "tutorial")
		hud.focus_first()
		return
	# the full-screen menu (Guillaume, 2026-12-08): "Livery" in light mode, "Carbon livery" in dark mode
	hud.clear_screen()
	var h := Home.new()
	h.dark = Home.is_dark()
	h.carbon = Home.is_carbon()
	h.credits = Garage.credits()
	h.model = Garage.model_index()
	h.paint = Garage.paint()
	h.rows = _home_rows()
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
			note = "update failed · tap to retry"
		h.build_text = "build %s%s" % [build if build != "" else "dev", (" · " + note) if note != "" else ""]
	h.picked.connect(func(act, arg): hud.action.emit(act, arg))
	hud.screen = h
	hud.root.add_child(h)
	hud.focus_first()


## The main menu's five modes, each with one line of where you are in it.
func _home_rows() -> Array:
	var rows := []
	# the championship: the first open cup not yet finished on the podium at your level
	var next := 0
	for i in Cups.ALL.size():
		if Cups.unlocked(i, race_level) and Save.cup_trophy(Cups.ALL[i].id, race_level) < 1:
			next = i
			break
	var cup: Dictionary = Cups.ALL[next]
	rows.append({"title": "Championship", "sub": "Next: %s" % cup.name, "act": "cups", "medals": cup.id})
	rows.append({"title": "Quick race", "sub": "%d circuits · 5 rivals" % Cups.open_tracks().size(), "act": "pick", "arg": "quick"})
	var best := 0.0
	var best_name := ""
	for id in Tracks.variants():
		var b := Save.best_lap(id)
		if b > 0.0 and (best == 0.0 or b < best):
			best = b
			best_name = Tracks.by_id(id).name
	rows.append({"title": "Time trial", "sub": ("Best lap %s · %s" % [Hud.fmt(best), best_name]) if best > 0.0 else "Just you and your ghost", "act": "pick", "arg": "trial"})
	# drift, first (Guillaume, 2026-12-12: drift is the main act): Race or Score Attack
	var dbest := 0
	var dname := ""
	for id in Tracks.variants():
		var d := Tracks.by_id(id)
		var b := Save.drift_best(id)
		if b > dbest:
			dbest = b
			dname = d.name
	rows.insert(0, {"title": "Drift", "sub": ("Race or Score Attack · best %s" % _thousands(dbest)) if dbest > 0 else "Race rivals for points, or Score Attack", "act": "drift_modes"})
	var mi := Garage.model_index()
	var owned := 0
	for i in Garage.MODELS.size():
		if Garage.owns(i) and not Garage.MODELS[i].get("retired", false):
			owned += 1
	rows.append({"title": "Garage", "sub": "%s · %s class · %d cars" % [Garage.MODELS[mi].name, Sim.CLASS_NAMES.get(Sim.class_of(mi), "GT"), owned], "act": "garage"})
	return rows


func show_cups() -> void:
	var v := hud.open_screen("Championship", "Points 10, 8, 6, 4, 2, 1. Finish a cup on the podium to open the next one at the same level.", 620)
	hud.screen.set_meta("sub", true)
	for i in Cups.ALL.size():
		var cup: Dictionary = Cups.ALL[i]
		var open := Cups.unlocked(i)
		var names := ", ".join(cup.tracks.map(func(id): return Tracks.by_id(id).name))
		var sub: String = ("%s\n%s" % [cup.blurb, names]) if open else "Finish %s on the podium to open" % Cups.ALL[Cups.gate(i)].name
		var t := hud.tile(v, cup.name, sub, "choose", ["cup", i], i == 0, open)
		t.extra.add_child(Medals.make_cup(cup.id, 30.0))
		_class_tag(t, Cups.car_class(i))
	hud.back_button("Back", "menu")
	hud.focus_first()


func show_tracks(kind: String) -> void:
	var titles := {"quick": "Quick race", "trial": "Time trial", "drift": "Score Attack", "drift_race": "Drift race"}
	var subs := {"quick": "Five rivals. Win on Easy, Medium and Hard for each circuit's three medals.",
		"trial": "Just you and your ghost. Your best lap is saved.",
		"drift_race": "Three rivals, two laps, drift scoring. The most points wins, not the first home: but once a car finishes, every car still racing loses %d points a second." % Drift.BLEED,
		"drift": "Two laps, alone. Hold a turn to slide: angle and speed score. Link slides to multiply. Leaving the track or a wall puts the multiplier back to x1."}
	var v := hud.open_screen(titles[kind], subs[kind], 620)
	hud.screen.set_meta("sub", true)
	# one big circuit at a time, flipped by a swipe or the arrows like the garage's cars (Guillaume,
	# 2026-12-12: "switch the race choice UX from list to flipping from one track to another"). No
	# road/dirt choice (it "is now implied by the car choice"): best, medals and scores shown are those
	# of the ground your current car drives.
	var list := Tracks.listed()
	track_view = posmod(track_view, list.size())
	var menu: String = list[track_view]
	var ground := Sim.class_of(Garage.model_index())
	var id := Tracks.on_ground(menu, ground)
	var d := Tracks.by_id(id)
	var pick := Carousel.new()
	for k in range(-2, 3):
		pick.maps.append(map_line(Tracks.by_id(list[posmod(track_view + k, list.size())])))
	pick.off = track_slide
	track_slide = 0.0
	pick.dots = list.size()
	pick.dot_i = track_view
	pick.dot_col = Ui.accent_mark()
	pick.custom_minimum_size = Vector2(0, 400)
	pick.step.connect(func(dir: int, off: float):
		track_view = posmod(track_view + dir, list.size())
		track_slide = off + dir
		show_tracks(kind))
	v.add_child(_spacer())
	v.add_child(pick)
	var nl := Ui.shadow_label(hud.label(Tracks.by_id(menu).name, 38, true))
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
	# one line of your record here, always there so nothing moves from track to track
	var best := Save.best_lap(id)
	var line: String = "%d laps  ·  %s" % [d.laps, ("best lap " + Hud.fmt(best)) if best > 0.0 else "no lap yet"]
	if kind == "drift":
		var db := Save.drift_best(id)
		var tg := Drift.targets(d)
		var n := Drift.medals(d, db)
		line = ("best %s" % _thousands(db)) if db > 0 else "no score yet"
		line += ("  ·  next medal %s" % _thousands(tg[n])) if n < 3 else "  ·  all three medals"
	elif kind == "drift_race":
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
	if kind == "quick":
		mr.add_child(Medals.make(id, "", 30.0))
	elif kind == "drift":
		mr.add_child(Medals.drift(d, 30.0))
	v.add_child(mr)
	v.add_child(_spacer())
	hud.back_button("Back", "drift_modes" if kind.begins_with("drift") else "menu")
	hud.go_button(hud.actions(), {"quick": "Race", "trial": "Drive", "drift": "Drift", "drift_race": "Race"}[kind], "choose", [kind, menu])
	hud.focus_first()


## Drift (Guillaume, 2026-12-12: drift is the main act of the game): race rivals on drift
## points, or Score Attack (the drift mode as it was: alone, for medals).
func show_drift_modes() -> void:
	state = "menu"
	var v := hud.open_screen("Drift", "Hold a turn to slide. Link slides to multiply.", 620)
	hud.screen.set_meta("sub", true)
	# two big live cards, not a text list (Guillaume, 2026-12-12: "This menu is boring")
	var wins := 0
	var best := 0
	var golds := 0
	for id in Tracks.variants():
		wins += Save.drift_wins(id)
		var b := Save.drift_best(id)
		best = maxi(best, b)
		if b > 0 and Drift.medals(Tracks.by_id(id), b) == 3:
			golds += 1
	_drift_card(v, "drift_race", "Race", "3 rivals · most points wins", ("%d won" % wins) if wins > 0 else "Finish first: the rest bleed points")
	_drift_card(v, "drift", "Score Attack", "Alone · 2 laps · beat the medals", ("best %s" % _thousands(best)) if best > 0 else "No score yet", golds if best > 0 else 0)
	hud.back_button("Back", "menu")
	hud.focus_first()


func _drift_card(v: VBoxContainer, kind: String, title: String, line: String, stat: String, medals := -1) -> void:
	var b := hud.button(v, "", "pick", kind)
	b.custom_minimum_size.y = 300
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for ch in b.get_children():
		if ch is Ui.Chip:
			ch.visible = false
	var card := DriftCard.new()
	card.mode = kind
	card.title = title
	card.line = line
	card.stat = stat
	card.medals = medals
	card.font_title = Ui.italic()
	card.font_text = Home._spaced(hud.font_med, 0.5)
	b.add_child(card)


## Every class of car that races on a circuit: its own class, and the class of each cup that runs it
## (Guillaume, 2026-12-07: "GT and F1 share the circuits but do not compete against each other").
static func track_classes(d: Dictionary) -> Array:
	var out := [Sim.track_class(d)]
	var sim: Script = Sim
	if sim.get_script_method_list().any(func(m): return m.name == "track_classes"):
		for c in sim.call("track_classes", d):
			if not out.has(c):
				out.append(c)
	for i in Cups.ALL.size():
		if Cups.ALL[i].tracks.has(d.id) and not out.has(Cups.car_class(i)):
			out.append(Cups.car_class(i))
	return out


## Puts the tag of a car class under a menu tile's title: which cars race there.
func _class_tag(t: Dictionary, cls: String) -> void:
	_class_tags(t, [cls])


func _class_tags(t: Dictionary, classes: Array) -> void:
	_tags(t, classes.map(func(c): return Ui.ClassTag.new(c)))


func _tags(t: Dictionary, tags: Array) -> void:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_top", 3)
	m.add_theme_constant_override("margin_bottom", 4)
	var r := HBoxContainer.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_constant_override("separation", 6)
	for tag in tags:
		r.add_child(tag)
	m.add_child(r)
	var col: Node = t.title.get_parent()
	col.add_child(m)
	col.move_child(m, t.title.get_index() + 1)


## The cars you can race on a circuit: those you own in the classes that race there (garage order),
## or the class's own car when you have none of them. A circuit as the menus list it (tarmac) is raced
## by every class: rally cars take its dirt version.
static func cars_for(d: Dictionary) -> Array:
	var classes := track_classes(d)
	if d.id == Tracks.menu_id(d.id):
		for c in track_classes(Tracks.dirt(d)):
			if not classes.has(c):
				classes.append(c)
	var out: Array = Garage.browse_order().filter(func(mi): return Garage.owns(mi) and classes.has(Sim.class_of(mi)))
	if out.is_empty():
		out = classes.map(func(c): return Garage.car_for_class(c))
	return out


## Pick the level of a race: Easy, Medium or Hard, each with its medal colour.
## kind: "quick", "trial" or "cup" (arg: track id, or cup index).
func show_levels(kind: String, arg: Variant) -> void:
	var title: String = Cups.ALL[arg].name if kind == "cup" else Tracks.by_id(arg).name
	var sub: String = {"quick": "Win the race to take this circuit's medal.",
		"cup": "Finish on the podium to take the cup's medal and open the next cup at that level.",
		"trial": "Just you and your ghost: no medal here."}[kind]
	var v := hud.open_screen(title, sub, 560)
	hud.screen.set_meta("sub", true)
	var blurb := {"easy": "Slower, a little more grip", "normal": "Faster, less grip", "pro": "Full speed, real grip limits"}
	var last: String = Save.setting("level", "easy")
	for l: String in Medals.LEVELS:
		var open := kind != "cup" or Cups.unlocked(arg, l)
		var won := false
		if kind == "quick":
			won = Save.medal(arg, l)
		elif kind == "cup":
			won = Save.cup_trophy(Cups.ALL[arg].id, l) >= 1
		var line: String = blurb[l] if open else "Finish %s on the podium at %s first" % [Cups.ALL[Cups.gate(arg)].name, Medals.NAMES[l]]
		var t := hud.tile(v, Medals.NAMES[l], line, "level", [kind, arg, l], false, open, 22.0)
		if kind != "trial":
			t.lead.add_child(Medals.disc(l, won, 42.0))
		if l == last and open:
			t.button.grab_focus.call_deferred()  # the level raced last
	hud.back_button("Back", "menu")
	if not Cups.unlocked(arg, last) if kind == "cup" else false:
		hud.focus_first()


## The garage (Guillaume, 2026-12-07: "a very open garage", "You start with low rate cars and you
## buy the new ones, upgrade them"), then: "scroll from one car to the other, show the rating for each
## of the characteristics, show the upgrade options, and the associated cost". Swipe the big car (or
## tap its sides, or press left/right) to go car to car, class by class; the class chips jump to a
## class. Every car shows the same layout whether you own it or not ("it depends on whether you have
## bought the car already or not, which makes no sense"): only the values and the bottom action change.
## focus: -1 the car, 2+ a paint swatch, 10+ an upgrade, -2 the buy button.
var track_view := 0  # the circuit shown in the track picker (index in Tracks.listed())
var track_slide := 0.0  # where it slides in from, as garage_slide
var garage_slide := 0.0  # where the shown car slides in from, in car slots (+1 = from the right)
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
		v = hud.open_screen("Garage", "%s credits  ·  every race finish pays, cups pay more, Hard pays double" % _thousands(Garage.credits()), 560)
	else:
		v = hud.open_screen(Tracks.by_id(car_pick.id).name, "Pick your car: swipe through yours that race here  ·  %s credits" % _thousands(Garage.credits()), 560)
	hud.screen.set_meta("sub", true)
	var m: Dictionary = Garage.MODELS[mi]
	var focus_btn: Control = null
	# the classes: a chip each, the shown car's class filled; a tap jumps to your car in that class
	var cr := hud.row(v, 8)
	for c in Sim.CLASS_MODELS:
		if not order.any(func(x): return Sim.class_of(x) == c):
			continue
		var cb := ClassChip.new()
		cb.cls = c
		cb.on = c == cls
		cb.custom_minimum_size = Vector2(0, 42)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(_on_action.bind("garage_class", c))
		cr.add_child(cb)
	# the car, big and side on; the cars before and after it only slide in while you swipe
	var car := Carousel.new()
	var at := order.find(mi)
	for d in range(-2, 3):
		car.models.append(order[posmod(at + d, order.size())])
	car.paint = Garage.paint()
	car.off = garage_slide
	garage_slide = 0.0
	var in_cls: Array = order.filter(func(x): return Sim.class_of(x) == cls)
	car.dots = in_cls.size()
	car.dot_i = in_cls.find(mi)
	car.dot_col = Ui.class_color(cls)
	car.custom_minimum_size = Vector2(0, 300)
	car.step.connect(func(dir: int, off: float): _garage_step(dir, off))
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
	var ct := Ui.ClassTag.new(cls, " class")
	ct.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ct)
	var bl := Ui.shadow_label(hud.label(m.blurb, 15, false, Color(1, 1, 1, 0.8)))
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bl.clip_text = true
	bl.custom_minimum_size.x = 1
	v.add_child(bl)
	v.add_child(_spacer())
	# ratings: the bar shows the car's own (accent), bought upgrades (white) and the upgrades still
	# on offer (outlined); the chip on the right is the next upgrade and its price
	var base: Dictionary = m.rating
	var rt := Garage.rating(mi)
	for k in Garage.STATS.size():
		var stat: String = Garage.STATS[k]
		var sr := hud.row(v, 14)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		sr.add_child(col)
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
		bar.base = base[stat]
		bar.room = Garage.MAX_UPGRADES - Garage.upgrades(mi, stat)
		bar.custom_minimum_size = Vector2(0, 22)
		col.add_child(bar)
		var cost := Garage.upgrade_cost(mi, stat)
		var ub := hud.button(sr, ("+1 · %s" % _thousands(cost)) if cost >= 0 else "MAX", "garage_up", stat, own and cost >= 0 and Garage.credits() >= cost)
		ub.custom_minimum_size = Vector2(156, 56)
		ub.alignment = HORIZONTAL_ALIGNMENT_CENTER
		ub.add_theme_font_size_override("font_size", 21)
		if focus == 10 + k:
			focus_btn = ub
	# one line for what happens next: always there, so the layout holds
	var line := garage_msg
	garage_msg = ""
	if line == "":
		var ups := 0
		for s in Garage.STATS:
			ups += Garage.upgrades(mi, s)
		if own:
			line = "Your car  ·  %d of %d upgrades" % [ups, Garage.MAX_UPGRADES * Garage.STATS.size()]
		elif Garage.credits() >= m.price:
			line = "Buy it to race it and upgrade it"
		else:
			line = "%s more credits: win races and cups" % _thousands(m.price - Garage.credits())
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
	# under a right thumb (Guillaume, 2026-12-09): Race, or in the garage Race for your car (to the
	# Quick race circuits) and Buy for one on sale
	var ar := hud.actions()
	if not car_pick.is_empty():
		hud.back_button("Back", "pick", car_pick.kind)
		hud.go_button(ar, "Drift" if car_pick.kind == "drift" else "Race", "car", [car_pick.kind, car_pick.id, mi])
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
		var pale := Ui.contrast(Ui.accent, Ui.page()) < 3.0  # a yellow or white paint on the light page
		for i in n:
			var r := Rect2(Vector2(i * (w + gap), 0), Vector2(w, size.y))
			var col := Ui.ink(0.12)
			if i < base:
				col = Ui.accent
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
class ClassChip:
	extends Button
	var cls := "gt"
	var on := false

	func _ready() -> void:
		flat = true
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := size.y * 0.3
		var c := Ui.class_color(cls)
		draw_colored_polygon(Ui.slant(Rect2(r.position + Vector2(3, 3), r.size), k), Color(0, 0, 0, 0.3))
		draw_colored_polygon(Ui.slant(r, k), c if on else Color(0.05, 0.055, 0.07, 0.85))
		if not on:
			draw_colored_polygon(PackedVector2Array([Vector2(k, 0), Vector2(k + 6, 0), Vector2(6, r.size.y), Vector2(0, r.size.y)]), c)
		var f := Ui.italic()
		var fs := 17
		var t := Ui.class_name_of(cls).to_upper()
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y := (size.y + f.get_ascent(fs) - f.get_descent(fs)) / 2.0
		draw_string(f, Vector2((size.x - w) / 2.0 + 3, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if has_focus():
			var p := Ui.slant(r.grow(3), k)
			p.append(p[0])
			draw_polyline(p, Color.WHITE, 2.0, true)


## The garage's showroom: the car big in the middle, side on (nose right). Guillaume, 2026-12-08:
## "I would like the selected car to be horizontal. Hide the other two": the cars before and after it
## are off screen and only slide in while you swipe. Drag it sideways (or flick, tap a side, press
## left/right) to step car to car; it follows the finger and glides into place. step(dir, off) asks
## for the next car (dir +1) or the previous.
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
	var _cars: Array = []
	var _top: Control
	var px := 40.0  # the car's pixels per metre

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_meta("own_drag", true)  # sideways swipes step the cars; menus leave it its drag
		focus_mode = Control.FOCUS_ALL
		clip_contents = true
		# each car its own node: the paint shader is per canvas item
		for mi in models:
			var c := CarSlot.new()
			c.model = mi
			c.paint = paint
			add_child(c)
			_cars.append(c)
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
		_place()

	func slot() -> float:
		return size.x

	func _process(dt: float) -> void:
		if not _drag and off != 0.0:
			off = lerpf(off, 0.0, 1.0 - exp(-dt * 12.0))
			if absf(off) < 0.002:
				off = 0.0
		_place()

	func _place() -> void:
		# side on, leaving room for the arrows at the sides
		var big := minf((size.x - 170.0) / Sim.CAR_LENGTH, size.y * 0.62 / Sim.CAR_WIDTH)
		px = big
		for i in _cars.size():
			var c: Control = _cars[i]
			var d := float(i - 2) + off
			if c is CarSlot:
				c.px = big
			c.size = size
			c.position = Vector2(d * slot(), 0.0)
			c.modulate.a = 1.0 - smoothstep(0.35, 0.95, absf(d))
			c.visible = absf(d) < 0.95
			c.queue_redraw()
		queue_redraw()
		if _top:
			_top.queue_redraw()

	func _draw() -> void:
		# a soft pool of light under the car, no drawn rim (Guillaume, 2026-12-08: lines around the
		# car clash with the clean page); it fades out smoothly and sets the car off in both palettes
		var c := size / 2.0 + Vector2(0, 6)
		var rx := minf(size.x * 0.5 - 40.0, size.y * 1.6)
		var ry := minf(size.y * 0.34, rx * 0.3)
		for k in 14:
			var f := 1.0 - k * 0.06
			draw_colored_polygon(_ellipse(c, rx * f, ry * f), Ui.ink(0.012 if Home.is_dark() else 0.008))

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
				if _moved < 14.0:
					if e.position.x < size.x * 0.3:
						_go(-1)
					elif e.position.x > size.x * 0.7:
						_go(1)
				elif off < -0.2 or _vel < -500.0:
					_go(1)
				elif off > 0.2 or _vel > 500.0:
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
		step.emit(dir, off)

	## Arrows at the sides and the class's dots, over the cars.
	class Overlay:
		extends Control

		func _ready() -> void:
			mouse_filter = Control.MOUSE_FILTER_IGNORE

		func _draw() -> void:
			var p := get_parent() as Carousel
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


## One car in the showroom, side on, nose right.
class CarSlot:
	extends Control
	var model := 0
	var paint := Color.WHITE
	var px := 40.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Garage.draw_preview(self, size / 2.0, px, model, paint, 0.0, 0.0)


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
	hud.button(v, "Camera: %s" % ("turns with the car" if world.cam_mode == "chase" else "north up"), "camera")
	hud.button(v, "Sound: %s" % ("off" if sfx.muted else "on"), "mute")
	hud.button(v, "Music: %s" % ("off" if not sfx.music_on else "on"), "music")
	var th := str(Save.setting("theme", "auto"))
	hud.button(v, "Menu look: %s" % {"auto": "follows the phone", "light": "light", "dark": "dark"}.get(th, th), "theme")
	hud.button(v, "Night circuits: %s" % {"auto": "with dark mode", "on": "always", "off": "never"}.get(Save.setting("night", "auto"), "with dark mode"), "night")
	hud.note(v, "Keys: arrows or A/D steer · P pause · C camera · M sound", 15)
	hud.back_button("Back", "menu")
	hud.focus_first()


func show_results() -> void:
	state = "results"
	if battle:
		_drift_race_results()
		return
	if drift:
		_drift_results()
		return
	var order := Sim.standings(race)
	var cup_line := ""
	if not cup_run.is_empty():
		for c in order:
			cup_run.points[c.name] = cup_run.points.get(c.name, 0) + Cups.points_for(c.place)
		var cup: Dictionary = Cups.ALL[cup_run.cup]
		cup_line = "%s · race %d of %d" % [cup.name, cup_run.round + 1, cup.tracks.size()]
	# credits for the finish (not in the tutorial or a time trial)
	var pay := 0
	if race.mode == "race" and not tut:
		pay = Garage.race_pay(player.place, race_level)
		Garage.add_credits(pay)
	var v := hud.open_screen("%s place" % Hud.ordinal(player.place), cup_line if cup_line != "" else track_def.name, 600)
	if pay > 0:
		var pl := Ui.shadow_label(hud.label("+%s credits  ·  %s in the bank" % [_thousands(pay), _thousands(Garage.credits())], 22, true, Ui.accent_on_page()))
		pl.add_theme_font_override("font", Ui.italic())
		v.add_child(pl)
	hud.gap(v, 6)
	_board_row(v, ["", "Driver", "Time", "Best lap" if cup_run.is_empty() else "Points"], Color(1, 1, 1, 0.55), 15, false)
	var win_t: float = order[0].finish_time
	for c in order:
		var tt := Hud.fmt(c.finish_time) if c == order[0] else ("+%.2f" % (c.finish_time - win_t) if c.finished else "running")
		_board_row(v, [str(c.place), c.name, tt, Hud.fmt(c.best_lap) if cup_run.is_empty() else "+%d" % Cups.points_for(c.place)],
			Ui.accent_on_page() if c.is_player else Color.WHITE, 24, c.is_player)
	var r := hud.actions()
	if cup_run.is_empty():
		hud.back_button("Menu", "menu")
		hud.go_button(r, "Race again", "restart")
	else:
		var last: bool = cup_run.round + 1 >= Cups.ALL[cup_run.cup].tracks.size()
		hud.go_button(r, "Final standings" if last else "Next race", "results_next")
	hud.focus_first()


## The end of a drift race: everyone by points, what the clock took off each, credits by place.
func _drift_race_results() -> void:
	if not battle.over:  # left early: the rest of the field is settled as it stands
		battle.over = true
		for c in race.cars:
			(battle.scores[c] as Drift).bank()
	var order := battle.order(race)
	var place := order.find(player) + 1
	var pay := Garage.race_pay(place, Drift.LEVEL) + clampi(drift.score / 20, 0, 1500)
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
		["Biggest chain", _thousands(drift.best_chain)],
		["Time sliding", "%.0f s" % drift.drift_time],
		["Chains lost", str(drift.lost)],
		["Penalties", ("-" + _thousands(drift.penalties)) if drift.penalties > 0 else "-"],
		["Bronze · silver · gold", "%s · %s · %s" % [_thousands(tg[0]), _thousands(tg[1]), _thousands(tg[2])]],
	]
	for r in rows:
		_board_row(v, ["", r[0], r[1]], Ui.accent_on_page() if r[0] == "Score" else Color.WHITE, 22, r[0] == "Score")
	var a := hud.actions()
	hud.back_button("Menu", "menu")
	hud.go_button(a, "Drift again", "restart")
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


func _cup_race() -> void:
	var cup: Dictionary = Cups.ALL[cup_run.cup]
	start_race(Tracks.by_id(cup.tracks[cup_run.round]), {"mode": "race", "skill": cup.skill, "car_class": Cups.car_class(cup_run.cup)})


func _cup_next() -> void:
	var cup: Dictionary = Cups.ALL[cup_run.cup]
	if cup_run.round + 1 < cup.tracks.size():
		cup_run.round += 1
		_show_standings(false)
	else:
		_show_standings(true)


func _show_standings(final: bool) -> void:
	state = "menu"
	hud.race_ui.visible = false
	var cup: Dictionary = Cups.ALL[cup_run.cup]
	var names: Array = cup_run.points.keys()
	names.sort_custom(func(a, b): return cup_run.points[a] > cup_run.points[b])
	var place := names.find("You") + 1
	var title := "Standings"
	var sub := "Next: %s" % Tracks.by_id(cup.tracks[cup_run.round]).name
	if final:
		var tr := Cups.trophy_for(place)
		var lvl: String = cup_run.get("level", "easy")
		Save.offer_cup_trophy(cup.id, lvl, tr)
		var bonus := Garage.cup_pay(tr, lvl)
		Garage.add_credits(bonus)
		title = ["%s place" % Hud.ordinal(place), "3rd overall!", "2nd overall!", "Champion!"][tr]
		sub = "%s complete." % cup.name + (" Next cup open on %s." % Medals.NAMES[lvl] if tr >= 1 and Cups.opens_next(cup_run.cup) else "")
		if tr == 0 and Cups.opens_next(cup_run.cup):
			sub += " Finish in the top 3 to open the next cup."
		if bonus > 0:
			sub += " Podium bonus: +%s credits." % _thousands(bonus)
	var v := hud.open_screen(title, sub, 480)
	hud.gap(v, 6)
	for k in names.size():
		var n: String = names[k]
		_board_row(v, [str(k + 1), n, "%d pts" % cup_run.points[n]], Ui.accent_on_page() if n == "You" else Color.WHITE, 24, n == "You")
	if final:
		cup_run = {}
		hud.go_button(hud.actions(), "Championship", "cups")
	else:
		var b := hud.go_button(hud.actions(), "Start race %d" % (cup_run.round + 1), "noop")
		b.pressed.connect(_cup_race)
	hud.focus_first()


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
	# a phone on mobile data can be slow to answer: wait longer, and try twice
	var r: Array = []
	for attempt in 2:
		var http := HTTPRequest.new()
		http.timeout = 15
		add_child(http)
		if http.request(url + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
			http.queue_free()
			update_error = "could not start the request"
			continue
		r = await http.request_completed
		http.queue_free()
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			break
		update_error = ("server answered %d" % r[1]) if r[0] == HTTPRequest.RESULT_SUCCESS else _http_error(r[0])
		r = []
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


static func _http_error(code: int) -> String:
	match code:
		HTTPRequest.RESULT_CANT_RESOLVE: return "no internet (name lookup failed)"
		HTTPRequest.RESULT_CANT_CONNECT: return "no internet (can't connect)"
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
	version_note = "" if new_build > 0 else ("latest version" if ok else "couldn't check: %s · tap to retry" % update_error)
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
	cup_run = {}
	tut = null
	start_race(Tracks.by_id(Tutorial.TRACK), {"mode": "trial", "rivals": 0})
	tut = Tutorial.new(self)
	race.time = -1.5  # a short countdown
	_beeps = 2
	world.ghost_on = false
	_ghost = PackedVector3Array()
	hud.flash("Tutorial", "", 1.2, true)


func tutorial_done() -> void:
	Save.set_setting("tutorial_done", true)
	state = "results"
	var v := hud.open_screen("You're ready", "Drift is your brake, the slipstream is free speed, and dirt on the road slides. The Club Cup is waiting.", 520)
	hud.back_button("Menu", "menu")
	hud.go_button(hud.actions(), "Championship", "cups")
	hud.focus_first()
