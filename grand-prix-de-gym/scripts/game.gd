class_name Game
extends Node3D
## Main scene: menu -> routine -> result. Owns the arena, the gymnast, the camera, the music and the HUD,
## turns taps and swipes (or arrow keys) into the routine's gestures.

const SAVE_PATH := "user://grand_prix_de_gym.json"
const SWIPE := 30.0                 ## logical units a finger must travel to count as a swipe

var save := {}
var app := "vault"
var level := 0
var training := false               ## the routine on now is for training: nothing is saved
var routine: Array = []             ## the moves the player put together ([]: the level's own)
var ev: GymEvent
var state := "menu"
var t := 0.0
var arena: Arena
var gymnast: Gymnast
var camera := Camera3D.new()
var music: Music
var hud: Hud
var juice := Juice.new()            ## slow motion on beautiful moves, crowd, stars, hall sounds
var cam_pos := Vector3(0, 2, 6)
var cam_look := Vector3(0, 1, 0)
var _cam_set := false
var time_scale := 1.0               ## < 1 during slow motion
## The line the finger is drawing (screen pixels), drawn on screen by the HUD.
var stroke := PackedVector2Array()
var drawing := false
var stroke_used := false            ## the gesture of this line was already sent
var stroke_t := 0.0
var stroke_col := Color.WHITE       ## turns green or red once the gesture is judged
## Finished lines fading out: {pts, col, life}.
var trails: Array[Dictionary] = []
var air := 0.0                      ## 0 on the apparatus, 1 high in the air (camera follow)
const TRAIL_LIFE := 0.45
const STROKE_MAX := 2.5             ## seconds: a shape drawn longer than that no longer holds the timing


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
	juice.arena = arena
	juice.gymnast = gymnast
	juice.hud = hud
	add_child(juice)
	hud.start_pressed.connect(compose)
	hud.compose_pressed.connect(func() -> void: compose(training))
	hud.again_pressed.connect(begin)
	hud.training_pressed.connect(func(kind: String) -> void:
		if kind != "":
			app = kind
			level = MenuScreen.level_of(save, app)
		compose(true))
	hud.compose.changed.connect(func(keys: Array) -> void:
		Routine.store(save, app, hud.compose.lv, keys)
		Rules.save_game(save, SAVE_PATH))
	hud.compose.go_pressed.connect(func() -> void:
		routine = hud.compose.keys.duplicate()
		begin())
	hud.next_pressed.connect(func() -> void:
		level = mini(level + 1, Rules.levels_of(app).size() - 1)
		compose())
	hud.menu_pressed.connect(to_menu)
	hud.sound_pressed.connect(func() -> void:
		music.set_enabled(not music.enabled)
		juice.sounds.set_enabled(music.enabled)
		hud.set_sound(music.enabled)
		if music.enabled and state == "play" and ev != null:
			music.start_song(ev.song(), ev.beat))
	hud.choice_changed.connect(_on_choice)
	hud.wardrobe_pressed.connect(func() -> void:
		to_menu()
		hud.menu.wardrobe.open())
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
	if state == "menu" and hud.menu.wardrobe.visible:
		return "vault"              # the run-up: nothing stands between her and the mirror's camera
	return ev.kind if ev != null else app


static func make_event(kind: String, lv: int, difficulty: int, moves: Array = []) -> GymEvent:
	match kind:
		"vault": return VaultEvent.new(lv, difficulty, moves)
		"bars": return BarsEvent.new(lv, difficulty, moves)
		"floor": return FloorEvent.new(lv, difficulty, moves)
	return BeamEvent.new(lv, difficulty, moves)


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
		"outfit", "hair", "seen_stars":
			save[what] = value
	Rules.save_game(save, SAVE_PATH)
	hud.show_menu(save, app, level)


## Before an event: the player puts her routine together, for the level or (free) for training.
## Guillaume, 2027-01-02.
func compose(free := false) -> void:
	music.stop_song()
	state = "compose"
	ev = null
	training = free
	juice.start(null)
	gymnast.restart()
	var lv := Routine.TRAINING if free else level
	hud.show_compose(app, lv, Routine.load_from(save, app, lv))


## Performs the routine put together (the level's own if there is none).
func begin() -> void:
	# in training a longer routine goes a little slower, like the higher levels
	var lv := clampi(routine.size() - 1, 0, Rules.levels_of(app).size() - 1) if training else level
	ev = make_event(app, lv, int(save.diff), routine)
	t = 0.0
	time_scale = 1.0
	drawing = false
	stroke = PackedVector2Array()
	trails.clear()
	state = "play"
	hud.show_play()
	juice.start(ev)
	gymnast.restart()
	music.start_song(ev.song(), ev.beat)


func to_menu() -> void:
	music.stop_song()
	state = "menu"
	ev = null
	training = false
	routine = []
	juice.start(null)
	gymnast.restart()
	hud.show_menu(save, app, level)


func show_result() -> void:
	state = "result"
	music.stop_song()
	var tot := ev.total()
	# in competition the medal is for the level: an easier routine makes it harder to get
	var full := (ev.best_d if training else Rules.max_d(app, level)) + 10.0
	var medal := "" if ev.fail != "" else Rules.medal(tot, full)
	var n := Rules.levels_of(app).size()
	var opens := not training and Rules.unlocks(app, level, tot, ev.fail != "")
	var stars_before := Wardrobe.stars(save)
	if opens:
		save.unlocked[app] = maxi(int(save.unlocked[app]), level + 2)
	if ev.fail == "" and not training:
		var best: Array = save.best[app]
		while best.size() <= level:
			best.append(0.0)
		if best[level] == null or float(best[level]) < tot:
			best[level] = snappedf(tot, 0.001)
	Rules.save_game(save, SAVE_PATH)
	var title := "Essai raté" if ev.fail != "" else ("Chute… mais on continue !" if ev.fell else ("Bravo !" if medal != "" else "Pas mal !"))
	var medal_text: String = ev.fail if ev.fail != "" else ({"or": "Médaille d'or", "argent": "Médaille d'argent", "bronze": "Médaille de bronze"}.get(medal, 
		"Pour une médaille : une combinaison plus difficile." if ev.best_d < full - 10.05 else "Pour une médaille : moins d'erreurs de rythme."))
	var medal_col: Color = {"or": Color("#d99a00"), "argent": Color("#7d8aa8"), "bronze": Color("#b06a2c")}.get(medal, Hud.MUTED)
	var can_next: bool = not training and level + 1 < n and int(save.unlocked[app]) >= level + 2
	var goal := ""
	if not training and level + 1 < n:
		var need := Rules.target(app, level)
		if opens:
			goal = "Niveau %d débloqué !" % (level + 2)
			var figs := Rules.new_figures(app, level + 1)
			if not figs.is_empty():
				goal += "\nNouvelle figure : " + ", ".join(figs)
		elif int(save.unlocked[app]) >= level + 2:
			goal = "Niveau %d déjà ouvert (objectif %s)" % [level + 2, Rules.fmt1(need)]
		else:
			goal = "Il te faut %s pour débloquer le niveau %d." % [Rules.fmt1(need), level + 2]
	var rhythm := PackedStringArray()
	if ev.fail == "":
		rhythm.append("En rythme : %d parfait%s sur %d" % [ev.perfects, "s" if ev.perfects > 1 else "", ev.timed_cards()])
	hud.show_result(title, "—" if ev.fail != "" else Rules.fmt(tot),
		"" if ev.fail != "" else "Difficulté " + Rules.fmt(ev.d_score),
		"" if ev.fail != "" else "Exécution " + Rules.fmt(ev.e_score),
		medal_text, medal_col, rhythm + ev.notes, can_next, goal, opens,
		{} if training else {"lit": Wardrobe.STARS[medal], "before": stars_before, "now": Wardrobe.stars(save)})
	if medal != "":
		music.sfx("fanfare")
	juice.medal(medal)


func _process(dt: float) -> void:
	t += dt
	if state == "play" and ev != null:
		ev.music_clock = music.song_time() if music.song and ev.musical() else -1.0
		# slow motion on the vault's springboard (eases in and out); never in the music, which keeps its tempo
		var want: float = Rules.DIFFS[ev.diff].slowmo if ev.in_window() else 1.0
		want = minf(want, juice.speed())
		time_scale = lerpf(time_scale, want, 1.0 - exp(-dt * 12.0))
		if ev.musical() and not ev.can_slow():
			time_scale = 1.0
		ev.update(dt * time_scale)
		if ev.song_cue:
			ev.song_cue = false
			if music.song:
				music.start_song(ev.kind, ev.beat)
		music.layer = 2 if ev.streak >= 4 else (1 if ev.streak >= 2 else 0)
		for s: Dictionary in ev.said:
			hud.say(s.text, s.color)
		ev.said.clear()
		for s: String in ev.sounds:
			music.sfx(s)
		ev.sounds.clear()
		juice.watch(dt)
		if ev.is_done() and ev.result_in <= 0.0:
			show_result()
	var kind := _kind()
	arena.show_only(kind)
	arena.update(ev, t)
	Wardrobe.dress(gymnast, save)
	gymnast.apply(ev.pose() if ev != null else _menu_pose(), dt * (time_scale if state == "play" else 1.0))
	if state == "menu":
		# the badge's photo: a close-up of the gymnast
		var p := gymnast.pelvis_pos()
		hud.menu.photo_cam.look_at_from_position(p + Vector3(0.8, 0.5, 1.25), p + Vector3(0, 0.32, 0))
		if hud.menu.wardrobe.visible:
			hud.menu.wardrobe.film(p, dt)
	juice.tick(dt, state == "play", Color(save.color))
	_update_camera(dt, kind)
	juice.move_camera(camera)
	_tick_strokes(dt)
	hud.tick(dt)


func _tick_strokes(dt: float) -> void:
	if drawing:
		stroke_t += dt
		if stroke_t > STROKE_MAX and ev != null and ev.stroke_in:
			ev.stroke_end()
	var keep: Array[Dictionary] = []
	for tr: Dictionary in trails:
		tr.life -= dt
		if tr.life > 0.0:
			keep.append(tr)
	trails = keep


func _menu_pose() -> Dictionary:
	if hud.menu.wardrobe.visible:
		return Moves.still(Moves.shape("side"), Gymnast.x3(120.0), 0.0, 0.0)
	match app:
		"floor":
			return Moves.still(Moves.mix(Moves.shape("danceL"), Moves.shape("danceR"), 0.5 + 0.5 * sin(t * 3.0)),
				-FloorEvent.CORNER, FloorEvent.CORNER, 0.8)
		"bars":
			return {"type": "bar", "x": Gymnast.x3(BarsEvent.LOW.x), "y": Gymnast.y3(BarsEvent.LOW.y),
				"pitch": rad_to_deg(sin(t * 1.5) * 0.5), "twist": 0.0, "j": Moves.shape("giant"), "grip": [true, true]}
		"beam":
			return Moves.still(Moves.shape("side"), Gymnast.x3(200.0), 0.0, 0.0)
	return Moves.still(Moves.shape("side"), Gymnast.x3(120.0), 0.0, 0.0)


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
				pos = Vector3(_bars_side() + o, 1.6, 4.6 * far)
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
	# in the air the camera follows her a little: it looks toward her, rises and comes closer
	var flying := 0.0
	if ev != null and state == "play":
		if gymnast.airborne or (ev is BarsEvent and (ev as BarsEvent).phase in ["fly", "dismount"]):
			flying = 1.0
	air = lerpf(air, flying, 1.0 - exp(-dt * 3.0))
	if air > 0.01:
		var p := gymnast.pelvis_pos()
		if kind == "floor":
			# seen from above: just lean toward her and look up a little as she flies
			var tf := (p - look) * 0.6 * air
			look += tf
			pos += Vector3(tf.x * 0.4, tf.y * 0.7, 0.0)
		else:
			var follow := 0.5 if kind == "bars" else 0.35
			var to := (p - look) * follow * air
			look += to
			pos += Vector3(to.x, to.y * 0.8, 0.0)
			pos = pos.lerp(look, 0.15 * air)
	if not _cam_set:
		cam_pos = pos
		cam_look = look
		_cam_set = true
	var k := 1.0 - exp(-dt * (4.0 + 2.0 * air))
	cam_pos = cam_pos.lerp(pos, k)
	cam_look = cam_look.lerp(look, k)
	camera.look_at_from_position(cam_pos, cam_look, Vector3.UP)
	# putting a routine together on a phone: she stands higher on the screen, clear of the cards
	camera.v_offset = -0.45 if state == "compose" and aspect < 1.0 else 0.0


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


## The bars are seen from a little to the right of the one she is on: right in front of it, the near
## post hides the bar and her hands (Guillaume, 2027-01-02: "a strange way to hold on to a bar").
func _bars_side() -> float:
	var b := ev as BarsEvent
	return Gymnast.x3((b.bar_pos() if b != null else BarsEvent.LOW).x) + 1.7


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
			_want_pos = Vector3(maxf(tx + 0.1, _bars_side()) + sway, 1.5 + up * 0.6, dist.call(1.75) + up * 0.4)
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
		elif state == "menu" and hud.menu.wardrobe.visible:
			hud.menu.wardrobe.close()
		elif state == "menu":
			get_tree().quit()
		else:
			to_menu()



func _unhandled_input(event: InputEvent) -> void:
	if state != "play" or ev == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			drawing = true
			stroke = PackedVector2Array([event.position])
			stroke_used = false
			stroke_t = 0.0
			stroke_col = Color.WHITE
			ev.stroke_begin()
		elif drawing:
			_finish_stroke()
	elif event is InputEventMouseMotion and drawing:
		if stroke[-1].distance_to(event.position) > 2.0:
			stroke.append(event.position)
		if not stroke_used:
			_read_stroke(false)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_UP: _send("U")
			KEY_DOWN: _send("D")
			KEY_LEFT: _send("L")
			KEY_RIGHT: _send("R")
			KEY_O: _send("shape_o")
			KEY_U: _send("shape_u")
			KEY_L: _send("shape_l")
			KEY_J: _send("shape_j")
			KEY_Z, KEY_W: _send("shape_z")
			KEY_SPACE, KEY_ENTER: ev.tap(400.0)
			KEY_ESCAPE: to_menu()


## The line in the 800 x 400 logical space (where sizes are measured).
func _logical_stroke() -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in stroke:
		out.append(hud.to_logical(p))
	return out


## Reads the line drawn so far. A swipe is sent as soon as the finger has travelled far enough,
## unless a shape is expected: then the shape is sent as soon as it is recognised, and when the
## finger lifts whatever the line looks like (a wrong gesture costs points as usual).
func _read_stroke(final: bool) -> void:
	var want: String = str(ev.current().get("dir", ""))
	var pts := _logical_stroke()
	if Gestures.is_shape(want):
		if Gestures.matches(pts, want, final):
			_send(want)
		elif final and Gestures.size_of(pts) >= SWIPE:
			var c := Gestures.classify(pts)
			_send(c if c != "" else "?")
		return
	var d := pts[-1] - pts[0]
	if d.length() > SWIPE:
		_send(("R" if d.x > 0.0 else "L") if absf(d.x) > absf(d.y) else ("D" if d.y > 0.0 else "U"))


func _finish_stroke() -> void:
	drawing = false
	if not stroke_used:
		if Gestures.size_of(_logical_stroke()) < SWIPE * 0.6:
			ev.tap(hud.to_logical(stroke[-1]).x)
			stroke = PackedVector2Array()
		else:
			_read_stroke(true)
	ev.stroke_end()
	if stroke.size() > 1:
		trails.append({"pts": stroke, "col": stroke_col, "life": TRAIL_LIFE})
	stroke = PackedVector2Array()


## Sends a gesture to the routine and colours the line: green when it counted, red when not.
func _send(dir: String) -> void:
	stroke_used = true
	var before := ev.idx
	var e := ev.e_score
	var was_armed := ev.armed
	ev.input(dir)
	if ev.idx > before or (ev.armed and not was_armed):
		stroke_col = Rules.GOOD
	elif ev.e_score < e:
		stroke_col = Rules.BAD
