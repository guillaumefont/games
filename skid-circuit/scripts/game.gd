class_name Game
extends Node2D
## Skidit: menus, races, the championship, time trials and input. The rules of driving
## live in sim.gd; this file runs them, reads the controls and shows the screens.
##
## Command line (after --): --autoplay (the player's car drives itself), --track=<id>,
## --mode=race|trial, --tutorial, --touch (show the touch steering wheel), --shot=<png> --shot-at=<seconds>: save a screenshot and quit.

var world: World
var hud: Hud
var sfx: Sfx

var state := "menu"  # menu, race, pause, results
var race: Sim.Race
var player: Sim.Car
var track_def: Dictionary
var _tracks := {}  # id -> built Sim.Track
var _menu_t := 0.0
var _after_finish := -1.0
var _beeps := 0
var _final_lap_said := false

# the championship in progress: {cup, round, points: {name: pts}}
var cup_run := {}
## The level of the race being driven: "easy", "normal" (Medium) or "pro" (Hard). Picked for each
## race; winning on it earns that circuit's medal.
var race_level := "easy"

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
	world.cam_mode = Save.setting("camera", "chase")
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	autoplay = autoplay or args.has("autoplay")
	touch_seen = args.has("touch")
	_shot = args.get("shot", "")
	_shot_at = float(args.get("shot-at", "6"))
	race_level = args.get("level", Save.setting("level", Save.setting("handling", "easy")))
	check_update()
	if args.has("tutorial"):
		start_tutorial()
	elif args.has("track"):
		start_race(Tracks.by_id(args.track), {"mode": args.get("mode", "race"), "rivals": 0 if args.get("mode", "") == "trial" else 5})
	else:
		show_menu()
		# preview a menu straight away (screenshots): --screen=cups|quick|trial|levels|settings
		match args.get("screen", ""):
			"cups": show_cups()
			"quick", "trial": show_tracks(args.screen)
			"levels": show_levels("quick", Tracks.ALL[0].id)
			"settings": show_settings()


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
	var t := built(def)
	if world.track != t:
		world.setup(t)
	var mode: String = opts.get("mode", "race")
	var ro := {"mode": mode, "rivals": opts.get("rivals", 5), "skill": opts.get("skill", 0.9),
		"laps": opts.get("laps", 99 if mode == "trial" else def.get("laps", 3))}
	if mode == "trial":
		ro.player_slot = 0
	ro.tuning = Sim.HANDLING.get("easy" if tut else race_level, {})
	race = Sim.make_race(t, ro)
	for c in race.cars:
		if c.is_player:
			player = c
	if autoplay:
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
	hud.flash(def.name, "Time trial: beat your ghost" if mode == "trial" else _race_sub(), 2.2, true)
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
		if _shot_timer >= _shot_at:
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
			var events := Sim.step_race(race, dt)
			for e in events:
				_on_event(e)
			_countdown()
			_ghost_step(dt)
			if tut:
				tut.update(dt)
			world.tick_effects(dt)
			world.update_camera(dt, view)
			var order := Sim.standings(race)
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
				if _after_finish > 2.5 and state == "race":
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
		var rec := Save.offer_lap(track_def.id, e.time)
		if tut:
			pass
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
	elif e.type == "finish":
		var sub := "Finished!" if e.place > 1 else "You win!"
		if e.place == 1 and race.mode == "race" and not tut and Save.award_medal(track_def.id, race_level):
			sub = "%s medal: %s won on %s!" % [Medals.METAL[race_level].capitalize(), track_def.name, Medals.NAMES[race_level]]
		hud.flash(Hud.ordinal(e.place), sub, 2.5)
		sfx.shot("win" if e.place <= 3 else "whoosh", 1.0)
		player.ai = Sim.make_ai(0.85)  # cruise round while the others finish
		_after_finish = 0.0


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
			show_menu()
		"cups":
			if state != "menu":
				show_menu()
			show_cups()
		"cup":
			tut = null
			cup_run = {"cup": arg, "round": 0, "points": {}}
			_cup_race()
		"pick":
			show_tracks(arg)
		"choose":
			show_levels(arg[0], arg[1])
		"level":
			race_level = arg[2]
			Save.set_setting("level", race_level)
			_on_action(arg[0], arg[1])
		"quick":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), {"mode": "race", "skill": _skill_for(arg)})
		"trial":
			tut = null
			cup_run = {}
			start_race(Tracks.by_id(arg), {"mode": "trial", "rivals": 0})
		"settings":
			show_settings()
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
	if race.mode == "trial":
		return {"mode": "trial", "rivals": 0}
	if not cup_run.is_empty():
		return {"mode": "race", "skill": Cups.ALL[cup_run.cup].skill}
	return {"mode": "race", "skill": _skill_for(track_def.id)}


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
	hud.button(v, "Resume", "resume", null, true)
	hud.button(v, "Restart", "restart")
	if tut:
		hud.button(v, "Skip tutorial", "skip_tutorial")
	if not cup_run.is_empty():
		hud.note(v, "Restarting keeps the championship going.", 15)
	hud.button(v, "Quit to menu", "quit")
	hud.focus_first()


func _resume() -> void:
	if state != "pause":
		return
	hud.clear_screen()
	state = "race"


func show_menu() -> void:
	state = "menu"
	hud.race_ui.visible = false
	if world.track == null or (race != null and world.race == race):
		world.setup(built(Tracks.ALL[0]))
		world.race = null
	race = null
	tut = null
	if not Save.setting("tutorial_offered", false):
		Save.set_setting("tutorial_offered", true)
		var w := hud.open_screen("Welcome to Skidit", "You only steer: the car does the gas. Two minutes to learn the drift and the slipstream?", 520)
		hud.button(w, "Start the tutorial", "tutorial", null, true)
		hud.button(w, "Skip", "menu")
		hud.focus_first()
		return
	var v := hud.open_screen("SKIDIT", "Steer only: the car does the gas. Hold a turn to slide into the bends. Draft behind rivals, stay off the grass.", 560)
	hud.button(v, "Championship", "cups", null, true)
	hud.button(v, "Quick race", "pick", "quick")
	hud.button(v, "Time trial", "pick", "trial")
	hud.button(v, "Tutorial" + ("" if Save.setting("tutorial_done", false) else "  · start here"), "tutorial")
	hud.button(v, "Settings", "settings")
	var build: String = ProjectSettings.get_setting("application/config/version", "")
	if new_build > 0:
		hud.button(v, "Update to build %d" % new_build, "update", null, true)
	elif not OS.has_feature("store"):
		# say when the launch update went wrong, so a stuck build can be told apart from an old one
		var st := str(ProjectSettings.get_setting("skid_circuit/update_status", ""))
		var note := version_note
		if note == "" and (st.begins_with("pack download failed") or st.begins_with("offline")):
			note = "last update check: " + st.get_slice(" |", 0) + " · tap to retry"
		var vb := hud.button(v, "%s · %s" % [build if build != "" else "dev", note if note != "" else "check for updates"], "version")
		vb.add_theme_font_size_override("font_size", 14)
		vb.flat = true
	hud.focus_first()


func show_cups() -> void:
	var v := hud.open_screen("Championship", "Points for every race: 10, 8, 6, 4, 2, 1. Finish a cup on the podium to open the next one.", 620)
	hud.screen.set_meta("sub", true)
	for i in Cups.ALL.size():
		var cup: Dictionary = Cups.ALL[i]
		var open := Cups.unlocked(i)
		var tr := Save.trophy(cup.id)
		var medal: String = ["", "  · bronze", "  · silver", "  · gold"][tr]
		var b := hud.button(v, "%s%s" % [cup.name, medal] if open else "%s  (locked)" % cup.name, "choose", ["cup", i], i == 0, open)
		b.tooltip_text = cup.blurb
		var names := ", ".join(cup.tracks.map(func(id): return Tracks.by_id(id).name))
		hud.note(v, ("%s · %s" % [cup.blurb, names]) if open else "Finish %s in the top 3" % Cups.ALL[i - 1].name, 14)
	hud.button(v, "Back", "menu")
	hud.focus_first()


func show_tracks(kind: String) -> void:
	var v := hud.open_screen("Quick race" if kind == "quick" else "Time trial",
		"Five rivals, three laps. Win on Easy, Medium and Hard for each circuit's bronze, silver and gold." if kind == "quick" else "Just you and your ghost. Your best lap is saved.", 620)
	hud.screen.set_meta("sub", true)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for id in Cups.open_tracks():
		var d := Tracks.by_id(id)
		var best := Save.best_lap(id)
		var b := hud.button(grid, "%s\n%s" % [d.name, ("best " + Hud.fmt(best)) if best > 0.0 else d.blurb], "choose", [kind, id])
		b.custom_minimum_size = Vector2(0, 0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 18)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var m := Medals.make(id, "", 18.0)
		b.add_child(m)
		b.resized.connect(func(): m.position = Vector2(b.size.x - m.custom_minimum_size.x - 12, 9))  # beside the name, above the blurb
	if Cups.open_tracks().size() < 13:
		hud.note(v, "More tracks open as you win cups.", 14)
	hud.button(v, "Back", "menu")
	hud.focus_first()


## Pick the level of a race: Easy, Medium or Hard, each with its medal for the circuit.
## kind: "quick", "trial" or "cup" (arg: track id, or cup index).
func show_levels(kind: String, arg: Variant) -> void:
	var title: String = Cups.ALL[arg].name if kind == "cup" else Tracks.by_id(arg).name
	var sub: String = {"quick": "Win the race to take this circuit's medal.",
		"cup": "Win a race of the cup to take that circuit's medal.",
		"trial": "Just you and your ghost: no medal here."}[kind]
	var v := hud.open_screen(title, sub, 520)
	hud.screen.set_meta("sub", true)
	var blurb := {"easy": "Slower, a little more grip.", "normal": "Faster, less grip.", "pro": "Full speed, real grip limits."}
	var last: String = Save.setting("level", "easy")
	for l: String in Medals.LEVELS:
		var won: bool = kind == "quick" and Save.medal(arg, l)
		var tag := "" if kind == "trial" else ("  · %s %s" % [Medals.METAL[l], "won" if won else "medal"])
		var b := hud.button(v, Medals.NAMES[l] + tag, "level", [kind, arg, l], l == last)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if kind == "quick":
			var m := Medals.make(arg, l, 26.0)
			b.add_child(m)
			b.resized.connect(func(): m.position = Vector2(b.size.x - 26.0 - 14.0, (b.size.y - 26.0) / 2.0))
		hud.note(v, blurb[l], 14)
	hud.button(v, "Back", "menu")
	hud.focus_first()


func show_settings() -> void:
	var v := hud.open_screen("Settings", "", 520)
	hud.screen.set_meta("sub", true)
	hud.button(v, "Touch wheel: %s" % ("inverted" if invert else "normal"), "invert")
	hud.note(v, "Turn the wheel at the bottom: put a finger on it (or anywhere) and turn it round.", 14)
	hud.button(v, "Camera: %s" % ("turns with the car" if world.cam_mode == "chase" else "north up"), "camera")
	hud.button(v, "Sound: %s" % ("off" if sfx.muted else "on"), "mute")
	hud.note(v, "Keys: arrows or A/D steer · P pause · C camera · M sound", 14)
	hud.button(v, "Back", "menu")
	hud.focus_first()


func show_results() -> void:
	state = "results"
	var order := Sim.standings(race)
	var cup_line := ""
	if not cup_run.is_empty():
		for c in order:
			cup_run.points[c.name] = cup_run.points.get(c.name, 0) + Cups.points_for(c.place)
		var cup: Dictionary = Cups.ALL[cup_run.cup]
		cup_line = "%s · race %d of %d" % [cup.name, cup_run.round + 1, cup.tracks.size()]
	var v := hud.open_screen("%s place" % Hud.ordinal(player.place), cup_line if cup_line != "" else track_def.name, 600)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 22)
	v.add_child(g)
	for h in ["", "Driver", "Time", "Best lap" if cup_run.is_empty() else "Points"]:
		g.add_child(hud.label(h, 14, false, Color(1, 1, 1, 0.55)))
	var win_t: float = order[0].finish_time
	for c in order:
		var col := Hud.HOT if c.is_player else Color.WHITE
		g.add_child(hud.label(str(c.place), 20, true, col))
		g.add_child(hud.label(c.name, 20, c.is_player, col))
		var tt := Hud.fmt(c.finish_time) if c == order[0] else ("+%.2f" % (c.finish_time - win_t) if c.finished else "running")
		g.add_child(hud.label(tt, 20, false, col))
		g.add_child(hud.label(Hud.fmt(c.best_lap) if cup_run.is_empty() else "+%d" % Cups.points_for(c.place), 20, false, col))
	var r := hud.row(v)
	if cup_run.is_empty():
		hud.button(r, "Race again", "restart", null, true)
		hud.button(r, "Menu", "menu")
	else:
		var last: bool = cup_run.round + 1 >= Cups.ALL[cup_run.cup].tracks.size()
		hud.button(r, "Final standings" if last else "Next race", "results_next", null, true)
	hud.focus_first()


func _cup_race() -> void:
	var cup: Dictionary = Cups.ALL[cup_run.cup]
	start_race(Tracks.by_id(cup.tracks[cup_run.round]), {"mode": "race", "skill": cup.skill})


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
		Save.offer_trophy(cup.id, tr)
		title = ["%s place" % Hud.ordinal(place), "Bronze!", "Silver!", "Gold!"][tr]
		sub = "%s complete." % cup.name + (" Next cup unlocked." if tr >= 1 and cup_run.cup + 1 < Cups.ALL.size() else "")
		if tr == 0:
			sub += " Finish in the top 3 to open the next cup."
	var v := hud.open_screen(title, sub, 480)
	for k in names.size():
		var n: String = names[k]
		var r := HBoxContainer.new()
		var col := Hud.HOT if n == "You" else Color.WHITE
		var l := hud.label("%d. %s" % [k + 1, n], 22, n == "You", col)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		r.add_child(hud.label("%d pts" % cup_run.points[n], 22, true, col))
		v.add_child(r)
	if final:
		cup_run = {}
		hud.button(v, "Menu", "cups", null, true)
	else:
		var b := hud.button(v, "Start race %d" % (cup_run.round + 1), "noop", null, true)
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
	hud.button(v, "Championship", "cups", null, true)
	hud.button(v, "Menu", "menu")
	hud.focus_first()
