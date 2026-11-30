class_name Game
extends Node3D
## Main scene: menu -> routine -> result. Owns the arena, the gymnast, the camera, the music and the HUD,
## turns taps and swipes (or arrow keys) into the routine's gestures.

const SAVE_PATH := "user://grand_prix_de_gym.json"
const SWIPE := 30.0                 ## logical units a finger must travel to count as a swipe

var save := {}
var app := "vault"
var level := 0
var ev: GymEvent
var state := "menu"
var t := 0.0
var arena: Arena
var gymnast: Gymnast
var camera := Camera3D.new()
var music: Music
var hud: Hud
var cam_pos := Vector3(0, 2, 6)
var cam_look := Vector3(0, 1, 0)
var _cam_set := false
var _down := {}                     ## finger: {pos, used}
var time_scale := 1.0               ## < 1 during slow motion


func _ready() -> void:
	get_tree().root.size_changed.connect(_fit_window)
	_fit_window()
	save = Rules.load_game(SAVE_PATH)
	arena = Arena.new()
	add_child(arena)
	gymnast = Gymnast.new()
	gymnast.ground = func(x: float, z: float, py: float) -> float: return arena.ground_y(_kind(), x, z, py)
	add_child(gymnast)
	camera.fov = 40.0
	camera.near = 0.05
	camera.far = 80.0
	add_child(camera)
	camera.make_current()
	music = Music.new()
	add_child(music)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	hud.start_pressed.connect(begin)
	hud.again_pressed.connect(begin)
	hud.next_pressed.connect(func() -> void:
		level = mini(level + 1, Rules.levels_of(app).size() - 1)
		begin())
	hud.menu_pressed.connect(to_menu)
	hud.sound_pressed.connect(func() -> void:
		music.set_enabled(not music.enabled)
		hud.set_sound(music.enabled)
		if music.enabled and state == "play" and ev != null:
			music.start_song(ev.kind, (ev as FloorEvent).beat if ev is FloorEvent else 0.0))
	hud.choice_changed.connect(_on_choice)
	hud.update_pressed.connect(refresh_game)
	hud.update_check_pressed.connect(version_tap)
	to_menu()
	check_update()


## The game is made for portrait (720 x 1280). In a landscape window (a computer's browser) the
## buttons and texts keep the same size by switching the base size to 1280 x 640.
func _fit_window() -> void:
	var win := get_tree().root
	var sz := win.size
	win.content_scale_size = Vector2i(1280, 640) if sz.x > sz.y else Vector2i(720, 1280)


func _kind() -> String:
	return ev.kind if ev != null else app


static func make_event(kind: String, lv: int, difficulty: int) -> GymEvent:
	match kind:
		"vault": return VaultEvent.new(lv, difficulty)
		"bars": return BarsEvent.new(lv, difficulty)
		"floor": return FloorEvent.new(lv, difficulty)
	return BeamEvent.new(lv, difficulty)


func _on_choice(what: String, value: Variant) -> void:
	match what:
		"app":
			app = value
			level = MenuScreen.level_of(save, app)
		"name":
			save.name = value
		"diff":
			save.diff = value
		"color":
			save.color = value
	Rules.save_game(save, SAVE_PATH)
	hud.show_menu(save, app, level)


func begin() -> void:
	t = 0.0
	ev = make_event(app, level, int(save.diff))
	time_scale = 1.0
	state = "play"
	hud.show_play()
	music.start_song(ev.kind, (ev as FloorEvent).beat if ev is FloorEvent else 0.0)


func to_menu() -> void:
	music.stop_song()
	state = "menu"
	ev = null
	hud.show_menu(save, app, level)


func show_result() -> void:
	state = "result"
	music.stop_song()
	var tot := ev.total()
	var medal := "" if ev.fail != "" else Rules.medal(tot, ev.best_d + 10.0)
	var n := Rules.levels_of(app).size()
	var opens := Rules.unlocks(app, level, tot, ev.fail != "")
	if opens:
		save.unlocked[app] = maxi(int(save.unlocked[app]), level + 2)
	if ev.fail == "":
		var best: Array = save.best[app]
		while best.size() <= level:
			best.append(0.0)
		if best[level] == null or float(best[level]) < tot:
			best[level] = snappedf(tot, 0.001)
	Rules.save_game(save, SAVE_PATH)
	var title := "Essai raté" if ev.fail != "" else ("Chute… mais on continue !" if ev.fell else ("Bravo !" if medal != "" else "Pas mal !"))
	var medal_text: String = ev.fail if ev.fail != "" else ({"or": "Médaille d'or", "argent": "Médaille d'argent", "bronze": "Médaille de bronze"}.get(medal, "Pour une médaille : moins d'erreurs de rythme."))
	var medal_col: Color = {"or": Color("#d99a00"), "argent": Color("#7d8aa8"), "bronze": Color("#b06a2c")}.get(medal, Hud.MUTED)
	var can_next: bool = level + 1 < n and int(save.unlocked[app]) >= level + 2
	var goal := ""
	if level + 1 < n:
		var need := Rules.target(app, level)
		if opens:
			goal = "Niveau %d débloqué !" % (level + 2)
		elif int(save.unlocked[app]) >= level + 2:
			goal = "Niveau %d déjà ouvert (objectif %s)" % [level + 2, Rules.fmt1(need)]
		else:
			goal = "Il te faut %s pour débloquer le niveau %d." % [Rules.fmt1(need), level + 2]
	hud.show_result(title, "—" if ev.fail != "" else Rules.fmt(tot),
		"" if ev.fail != "" else "Difficulté " + Rules.fmt(ev.d_score),
		"" if ev.fail != "" else "Exécution " + Rules.fmt(ev.e_score),
		medal_text, medal_col, ev.notes, can_next, goal, opens)
	if medal != "":
		music.sfx("fanfare")


func _process(dt: float) -> void:
	t += dt
	if state == "play" and ev != null:
		if ev is FloorEvent:
			(ev as FloorEvent).music_clock = music.song_time() if music.song else -1.0
		# slow motion right when a gesture is due (eases in and out; the floor keeps the music's tempo)
		var want: float = Rules.DIFFS[ev.diff].slowmo if ev.in_window() else 1.0
		time_scale = lerpf(time_scale, want, 1.0 - exp(-dt * 12.0))
		ev.update(dt * time_scale)
		for s: Dictionary in ev.said:
			hud.say(s.text, s.color)
		ev.said.clear()
		for s: String in ev.sounds:
			music.sfx(s)
		ev.sounds.clear()
		if ev.is_done() and ev.result_in <= 0.0:
			show_result()
	var kind := _kind()
	arena.show_only(kind)
	arena.update(ev, t)
	gymnast.set_color(Color(save.color))
	gymnast.apply(ev.pose() if ev != null else _menu_pose(), dt * (time_scale if state == "play" else 1.0))
	if state == "menu":
		# the badge's photo: a close-up of the gymnast
		var p := gymnast.pelvis_pos()
		hud.menu.photo_cam.look_at_from_position(p + Vector3(0.8, 0.5, 1.25), p + Vector3(0, 0.32, 0))
	_update_camera(dt, kind)
	hud.tick(dt)


func _menu_pose() -> Dictionary:
	match app:
		"floor":
			return {"type": "floor", "pos": FloorEvent.PATH[0], "yaw": -0.8, "flip": 0.0, "roll": 0.0, "twist": 0.0, "h": 0.0, "arms": "dance", "wave": sin(t * 3.0)}
		"bars":
			return {"type": "hands", "x": BarsEvent.LOW.x, "y": BarsEvent.LOW.y, "a": -sin(t * 1.5) * 0.5}
		"beam":
			return {"type": "feet", "x": 200.0, "y": BeamEvent.BEAM_Y, "arms": "side"}
	return {"type": "feet", "x": 120.0, "y": Rules.GROUND, "arms": "side"}


func _update_camera(dt: float, kind: String) -> void:
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(1.0, vp.y)
	var pos: Vector3
	var look: Vector3
	if aspect < 1.0:
		_portrait_camera(aspect, kind)
		pos = _want_pos
		look = _want_look
	else:
		camera.fov = 40.0
		var far := maxf(1.0, 1.9 / aspect)
		match kind:
			"floor":
				pos = Vector3(0, 3.9 * far, 4.6 * far)
				look = Vector3(0, 0, 0.35)
			"bars":
				var o := 0.0 if ev != null else sin(t * 0.3) * 1.2
				pos = Vector3(0.6 + o, 1.6, 4.6 * far)
				look = Vector3(0.2, 1.05, 0)
			_:
				var p := gymnast.pelvis_pos()
				var tx := clampf(p.x, -2.6 if kind == "vault" else -2.2, 2.8 if kind == "vault" else 3.4)
				var up := maxf(0.0, p.y - 0.9)
				# high in the air (vault flight, dismounts) the camera rises and looks at her
				pos = Vector3(tx - 0.7, 1.7 + up * 0.9, 4.2 * far + up * 0.5)
				look = Vector3(tx + 0.2, maxf(0.8, p.y - 0.15), 0)
				if ev == null:
					pos.x += sin(t * 0.3) * 1.2
	if not _cam_set:
		cam_pos = pos
		cam_look = look
		_cam_set = true
	var k := 1.0 - exp(-dt * 4.0)
	cam_pos = cam_pos.lerp(pos, k)
	cam_look = cam_look.lerp(look, k)
	camera.look_at_from_position(cam_pos, cam_look, Vector3.UP)


# ------------------------------------------------------------------ updates

## Set after a quiet check of update.json finds a newer build than the one running.
var new_build := 0
var version_note := ""              ## shown after the version in the menu: "recherche…", "à jour"...


## The launch check (scripts/boot.gd) already updated the game if it could; this one runs
## from the menu, so a build published while the game was open still gets offered.
## Store builds (feature tag "store") never look: only the store may update them.
## Returns false when it could not look (no update address, store build, offline).
func check_update() -> bool:
	var url: String = ProjectSettings.get_setting("grand_prix_de_gym/update_url", "")
	if url == "" or OS.has_feature("store"):
		return false
	var http := HTTPRequest.new()
	http.timeout = 5
	add_child(http)
	if http.request(url + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		http.queue_free()
		return false
	var r: Array = await http.request_completed
	http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return false
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	var have := int(ProjectSettings.get_setting("grand_prix_de_gym/build", 0))
	var running := str(ProjectSettings.get_setting("application/config/version", ""))
	if d is Dictionary and int(d.get("build", 0)) > have and not running.begins_with("b%d" % int(d.get("build", 0))):
		new_build = int(d.build)
		if state == "menu":
			hud.show_menu(save, app, level)
	return true


## The menu's "Chercher une mise à jour" button (Guillaume, 2026-11-30): restarts into a newer
## build if one is known, else looks now and says what it found.
func version_tap() -> void:
	if new_build > 0:
		refresh_game()
		return
	version_note = "recherche…"
	if state == "menu":
		hud.show_menu(save, app, level)
	var ok := await check_update()
	version_note = "" if new_build > 0 else ("c'est la dernière version" if ok else "pas de connexion")
	if state == "menu":
		hud.show_menu(save, app, level)
	if new_build > 0:
		refresh_game()


## Restarts the game so the launch check loads the newest build.
func refresh_game() -> void:
	Rules.save_game(save, SAVE_PATH)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		OS.set_restart_on_exit(true)
		get_tree().quit()


# ------------------------------------------------------------------ portrait camera

## Portrait (the game's normal way, on a phone): a taller lens, and the camera stays closer to her
## and follows her on every apparatus, since the screen is narrow. She sits a little above the middle
## of the screen: the score boxes are at the top, the cards at the bottom.
## dist(hw) is how far the camera must be to see hw metres either side of what it looks at.
var _want_pos := Vector3.ZERO
var _want_look := Vector3.ZERO


func _portrait_camera(aspect: float, kind: String) -> void:
	camera.fov = 58.0
	var half_tan := tan(deg_to_rad(camera.fov) / 2.0)
	var dist := func(hw: float) -> float: return hw / (aspect * half_tan)
	var p := gymnast.pelvis_pos()
	var sway := sin(t * 0.3) * 0.5 if ev == null else 0.0
	match kind:
		"floor":
			# from above at an angle, the whole square across the screen
			var d: float = dist.call(2.25)
			_want_pos = Vector3(sway, d * 0.82, d * 0.55 + 0.35)
			_want_look = Vector3(0, 0, 0.35)
		"bars":
			# both bars in view; follows her a little, and to the mat for the dismount
			var tx := clampf(p.x, 0.0, 1.9)
			var up := maxf(0.0, p.y - 1.9)
			_want_pos = Vector3(tx + 0.1 + sway, 1.5 + up * 0.6, dist.call(1.75) + up * 0.4)
			_want_look = Vector3(tx, 1.35 + up * 0.5, 0)
		_:
			# vault: a little ahead of her (she runs to the right); beam: on her (there and back)
			var ahead := 0.25 if kind == "vault" else 0.0
			var tx := clampf(p.x, -2.6 if kind == "vault" else -2.4, 2.8 if kind == "vault" else 3.4)
			var up := maxf(0.0, p.y - 0.9)
			# high in the air (vault flight, dismounts) the camera rises and looks at her
			_want_pos = Vector3(tx - 0.2 + sway, 1.4 + up * 0.8, dist.call(1.4) + up * 0.3)
			_want_look = Vector3(tx + ahead, maxf(0.75, p.y - 0.25), 0)


# ------------------------------------------------------------------ input

func _notification(what: int) -> void:
	# Android back button: from a routine back to the menu, from the menu out of the app
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == "menu" and hud.menu.help_open():
			hud.menu.close_help()
		elif state == "menu":
			get_tree().quit()
		else:
			to_menu()



func _unhandled_input(event: InputEvent) -> void:
	if state != "play" or ev == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down = {"pos": event.position, "used": false}
		elif not _down.is_empty():
			if not _down.used:
				ev.tap(hud.to_logical(event.position).x)
			_down = {}
	elif event is InputEventMouseMotion and not _down.is_empty() and not _down.used:
		var scale: float = hud.frame()[1]
		var d: Vector2 = (event.position - _down.pos) / scale
		if d.length() > SWIPE:
			_down.used = true
			if absf(d.x) > absf(d.y):
				ev.gesture("R" if d.x > 0.0 else "L")
			else:
				ev.gesture("D" if d.y > 0.0 else "U")
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_UP: ev.gesture("U")
			KEY_DOWN: ev.gesture("D")
			KEY_LEFT: ev.gesture("L")
			KEY_RIGHT: ev.gesture("R")
			KEY_SPACE, KEY_ENTER: ev.tap(400.0)
			KEY_ESCAPE: to_menu()
