class_name Game
extends Node
## The scene: the Sim stepped at 60 Hz, the 3D table under the backglass, touches and keys,
## sounds, saves. Portrait first; on a wide window the table stays a portrait column.

const SAVE_PATH := "user://zinc.json"
const BACKGLASS_H := 128.0      # at 720 wide
const PULL_TIME := 0.9          # seconds of holding for a full plunger pull
const UP_TIME := 0.6            # seconds for the camera to go from one table to the other
const NUDGE_SLIDE := 70.0       # px up, quickly, to nudge

var sim: Sim
var stage: Stage
var cam: Camera3D
var view: SubViewportContainer
var vp: SubViewport
var backglass: Backglass
var bg: ColorRect                # behind everything, in the board's colour
var hud: Hud
var sfx: Sfx
var ui: Control
var save := {"high": [], "sound": true, "games": 0, "volume": 1.0, "music": 0.7, "buzz": true, "left": false, "shake": true, "board": Boards.DEFAULT}
var paused := false
var demo := false               # attract mode: the bot plays behind the title, silently
var demo_bot := Bot.new(11)
var autoplay := false           # tools/shots.gd: the bot plays a real game

var touches := {}               # index -> {side, pos, start, t0, plunger, nudged}
var keys := {"left": false, "right": false, "pull": false}
var pull := 0.0
var _pull_t := 0.0
var _nudge := Vector2.ZERO
var _spin_ticks := 0
var _spin_wait := 0.0
var _start_pending := false
var _clock := 0.0


func _ready() -> void:
	_load()
	if OS.get_environment("ZINC_BOARD") != "":
		save.board = OS.get_environment("ZINC_BOARD")   # screenshots of one board (tools/shots.gd)
	if not Boards.has(str(save.board)):
		save.board = Boards.DEFAULT   # Le Zinc and the older boards are gone (2026-12-12)
	_on_table = str(save.board)
	sim = Sim.new(int(Time.get_unix_time_from_system()) & 0xffff, Boards.spec(_on_table))
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	add_child(layer)
	bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	layer.add_child(ui)
	view = SubViewportContainer.new()
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(view)
	vp = SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_2X
	vp.handle_input_locally = false
	view.add_child(vp)
	_build_stage()
	cam = Camera3D.new()
	cam.fov = 34.0
	cam.near = 1.0
	cam.far = 600.0
	vp.add_child(cam)
	backglass = Backglass.new()
	backglass.sim = sim
	ui.add_child(backglass)
	backglass.pause_pressed.connect(_pause)
	hud = Hud.new()
	hud.sim = sim
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(hud)
	hud.play_pressed.connect(_play)
	hud.resume_pressed.connect(_resume)
	hud.quit_pressed.connect(_quit_game)
	hud.menu_pressed.connect(_show_menu)
	hud.back_pressed.connect(_menu_back)
	hud.option_changed.connect(_set_option)
	hud.update_pressed.connect(update_tap)
	hud.board_pressed.connect(_show_boards)
	hud.board_step.connect(_step_board)
	hud.board_play.connect(_play_board)
	hud.board_back.connect(_boards_back)
	sfx = Sfx.new()
	add_child(sfx)
	if not save.get("sound", true):
		save.volume = 0.0    # saves from before the volume setting
		save.sound = true
	_apply_options()
	_update_high()
	get_viewport().size_changed.connect(_layout)
	_layout()
	hud.show_title(_highs())
	_start_demo()


func _start_demo() -> void:
	demo = true
	demo_bot = Bot.new(11)
	backglass.demo = true
	hud.demo = true
	sim.start_game()


## The screen's bottom safe inset (gesture bar) in UI units. Phones only.
func _safe_bottom() -> float:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return 0.0
	var win := Vector2(DisplayServer.window_get_size())
	var v := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0.0 or v.y <= 0.0 or safe.size.y <= 0:
		return 0.0
	var wp := Vector2(DisplayServer.window_get_position())
	return clampf(wp.y + win.y - safe.end.y, 0.0, win.y * 0.08) * v.y / win.y


## The screen's top safe inset (notch, camera cutout, status bar) in UI units. Phones only;
## ZINC_NOTCH=<px> fakes one for screenshots.
func _safe_top() -> float:
	var fake := OS.get_environment("ZINC_NOTCH")
	if fake != "":
		return float(fake)
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return 0.0
	var win := Vector2(DisplayServer.window_get_size())
	var v := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0.0 or v.y <= 0.0 or safe.size.y <= 0:
		return 0.0
	var wp := Vector2(DisplayServer.window_get_position())
	return clampf(safe.position.y - wp.y, 0.0, win.y * 0.1) * v.y / win.y


func _layout() -> void:
	var s := ui.get_viewport_rect().size
	var col_w := minf(s.x, s.y * 0.62)
	var x0 := (s.x - col_w) * 0.5
	var bh := BACKGLASS_H * col_w / 720.0
	bh = clampf(bh, 96.0, s.y * 0.14)
	# Keep the score out of the notch (Guillaume, 2026-12-09): the awning grows over the cutout.
	var top := _safe_top()
	backglass.inset = top
	bh += top
	backglass.position = Vector2(x0, 0)
	backglass.size = Vector2(col_w, bh)
	view.position = Vector2(x0, bh)
	view.size = Vector2(col_w, s.y - bh)
	hud.table_rect = Rect2(view.position, view.size)
	hud.bottom_inset = _safe_bottom()
	_fit_camera.call_deferred()


## Three framings, all from the same pitch, blended as the ball moves (Guillaume chose a
## follow camera, 2026-12-09, so tables can be bigger and the ball bigger on screen):
## low: close, the table's full width at the flippers, the far end foreshortened;
## high: the same distance slid up the table until the top of the arch shows;
## full: pulled back until the whole table fits (title, multiball).
var _pose_low := Transform3D()
var _pose_high := Transform3D()
var _pose_full := Transform3D()
var _pose_up := Transform3D()   # the second table above the arch (spec.surface), if there is one
var _cam_up := 0.0         # 0 the big table .. 1 the second one
var _cam_t := 0.0          # 0 low .. 1 high
var _cam_full := 1.0       # 0 follow .. 1 full table
var _follow_on := false    # the table is long enough for the close look to help
const PLAY_PITCH := 76.0   # degrees: the play view, steeper than the whole-table view so the far end stays wide
var _follow_y0 := 42.0     # ball heights (cm up the table) where the view starts / ends sliding up
var _follow_y1 := 88.0


func _fit_camera() -> void:
	var size := Vector2(vp.size)
	if size.x < 2 or size.y < 2:
		return
	var aspect := size.x / size.y
	var pitch := deg_to_rad(lerpf(72.0, 54.0, clampf((aspect - 0.45) / 0.4, 0.0, 1.0)))
	var fwd := Vector3(0, -sin(pitch), -cos(pitch))
	# full: the playfield from just above the apron to the top of the arch, no strip left over
	# (Guillaume, 2026-12-09: "recover the space at the bottom"). On a tall screen the table is
	# fitted to its width, so the pitch is searched until the table also fills the height:
	# its bottom edge at the screen's bottom (above the gesture bar), the arch at the top.
	var bottom := size.y - _safe_bottom() * size.y / maxf(1.0, ui.get_viewport_rect().size.y)
	var low_pt := Vector3(Table.W * 0.5, 0, 1.0)
	# the whole-table view shows the board's decoration above its head too (the awning,
	# Stage.head_point); the play views stop at the board's own top edge (`edge_pt`), so a
	# decoration never makes the table scroll or shrink while playing
	var edge_pt := Vector3(Table.ARC_C.x, 2, -Table.L - 0.5)
	var top_pt := Stage.head_point(sim.table.spec) if sim != null else edge_pt
	var pts := [Vector3(-0.5, 2, 1.0), Vector3(Table.W + 0.5, 2, 1.0), Vector3(-0.5, 2, -Table.ARC_C.y),
		Vector3(Table.W + 0.5, 2, -Table.ARC_C.y), top_pt]
	var target := Vector3(Table.W * 0.5, 0, -Table.L * 0.47)
	var dist := 200.0
	var lo := deg_to_rad(40.0)
	var hi := deg_to_rad(89.0)
	for it in 22:
		pitch = (lo + hi) * 0.5
		fwd = Vector3(0, -sin(pitch), -cos(pitch))
		for round in 3:
			dist = _fit_distance(target, fwd, pts, size, true)
			target.z = _slide(target, fwd, dist, func() -> bool:
				return cam.unproject_position(low_pt).y < bottom)
		_aim(target, fwd, dist)
		# the arch above the screen: look less steeply (squashes the table); room above: steeper
		if cam.unproject_position(top_pt).y < size.y * 0.004:
			hi = pitch
		else:
			lo = pitch
	_aim(target, fwd, dist)
	_pose_full = cam.transform
	# play: the board across the full width of the screen, scrolling up and down with the ball
	# (Guillaume, 2026-12-09: "use the full width of the screen for the board, and move the
	# viewport up and down to follow the ball"). A steeper look than the full view, so the far
	# end isn't narrowed; low has the table's foot on the screen's bottom, high the arch on top.
	var lpitch := maxf(pitch, deg_to_rad(PLAY_PITCH))
	var lfwd := Vector3(0, -sin(lpitch), -cos(lpitch))
	var wide := [Vector3(-0.3, 2, 1.0), Vector3(Table.W + 0.3, 2, 1.0), Vector3(-0.3, 2, -40.0), Vector3(Table.W + 0.3, 2, -40.0)]
	var lt := Vector3(Table.W * 0.5, 0, -30.0)
	var ld := 120.0
	for round in 4:
		ld = _fit_distance(lt, lfwd, wide, size, true)
		lt.z = _slide(lt, lfwd, ld, func() -> bool:
			return cam.unproject_position(low_pt).y < bottom)
	_aim(lt, lfwd, ld)
	_pose_low = cam.transform
	# how far up the table the low view reaches: the view starts sliding before the ball gets there
	var seen := _table_y_at(size.y * 0.16)
	var ht := lt
	ht.z = _slide(lt, lfwd, ld, func() -> bool:
		return cam.unproject_position(edge_pt).y < size.y * 0.004)
	_aim(ht, lfwd, ld)
	_pose_high = cam.transform
	_follow_y0 = seen - 14.0
	_follow_y1 = maxf(_follow_y0 + 10.0, seen - 14.0 + (lt.z - ht.z))
	if ht.z > lt.z:
		_pose_high = _pose_low
	if sim != null and sim.table.has_up:
		# the second table across the full width of the screen, so nearer than the big one, its rounded edge whole
		var c := sim.table.up_c
		var r := sim.table.up_r + 2.5
		var uwide := [Vector3(c.x - r, 2, -Table.L - 8.0), Vector3(c.x + r, 2, -Table.L - 8.0), Vector3(c.x - r, 2, -c.y), Vector3(c.x + r, 2, -c.y)]
		var up_edge := Vector3(c.x, 2.6, -Table.TOP - 2.6)
		var ut := Vector3(c.x, 0, -(Table.L + Table.TOP) * 0.5)
		var ud := 100.0
		for round in 4:
			ud = _fit_distance(ut, lfwd, uwide, size, true)
			ut.z = _slide(ut, lfwd, ud, func() -> bool:
				return cam.unproject_position(up_edge).y < size.y * 0.012)
		_aim(ut, lfwd, ud)
		_pose_up = cam.transform
	# follow when the play view is really closer than the whole table
	_follow_on = lt.z - ht.z > 3.0
	_place_camera()


## Slides the aim along the table (z) by bisection until `below()` flips: returns the z where
## `below()` turns false (it must be true for small slides and false for large ones, or the reverse).
func _slide(target: Vector3, fwd: Vector3, dist: float, below: Callable) -> float:
	var a := target.z - 80.0
	var b := target.z + 80.0
	_aim(Vector3(target.x, target.y, a), fwd, dist)
	var at_a: bool = below.call()
	for i in 28:
		var m := (a + b) * 0.5
		_aim(Vector3(target.x, target.y, m), fwd, dist)
		if below.call() == at_a:
			a = m
		else:
			b = m
	return (a + b) * 0.5


func _process(delta: float) -> void:
	if sim != null and cam != null:
		_follow(delta)


## Blend the framings for the current play.
func _follow(delta: float) -> void:
	var want_t := 0.0
	var want_full := 1.0
	if sim.state == "play" and not demo:
		var live := 0
		var top := -100.0
		for b in sim.balls:
			if b.state != "gone" and b.state != "locked":
				live += 1
				top = maxf(top, b.p.y)
		want_full = 1.0 if live > 1 or not _follow_on else 0.0
		want_t = smoothstep(_follow_y0, _follow_y1, top) if live > 0 else 0.0
	var k := 1.0 - exp(-delta * 4.5)
	_cam_t = lerpf(_cam_t, want_t, k)
	_cam_full = lerpf(_cam_full, want_full, 1.0 - exp(-delta * 2.0))
	# up with a ball carried to the second table, back down with one that falls off it: a steady glide, no lag at the end
	_cam_up = move_toward(_cam_up, 1.0 if sim.state == "play" and sim.on_top() else 0.0, delta / UP_TIME)
	_place_camera()


func _place_camera() -> void:
	var follow := _pose_low.interpolate_with(_pose_high, _cam_t)
	var at := follow.interpolate_with(_pose_full, _cam_full)
	cam.transform = at.interpolate_with(_pose_up, smoothstep(0.0, 1.0, _cam_up)) if sim.table.has_up else at
	stage.veil_up(1.0 - smoothstep(0.0, 0.5, _cam_up))


## The table y (cm up the playfield) seen at a screen height, through the middle of the screen.
func _table_y_at(sy: float) -> float:
	var sp := Vector2(vp.size.x * 0.5, sy)
	var o := cam.project_ray_origin(sp)
	var n := cam.project_ray_normal(sp)
	if absf(n.y) < 1e-4:
		return Table.L
	var hit := o + n * (-o.y / n.y)
	return -hit.z


func _aim(target: Vector3, fwd: Vector3, dist: float) -> void:
	cam.position = target - fwd * dist
	cam.look_at(target, Vector3.UP)


func _fit_distance(target: Vector3, fwd: Vector3, pts: Array, size: Vector2, width_only := false) -> float:
	var lo := 40.0
	var hi := 900.0
	for i in 30:
		var d := (lo + hi) * 0.5
		_aim(target, fwd, d)
		var ok := true
		for p in pts:
			var sp := cam.unproject_position(p)
			if sp.x < 0.0 or sp.x > size.x or (not width_only and (sp.y < size.y * 0.005 or sp.y > size.y)):
				ok = false
				break
		if ok:
			hi = d
		else:
			lo = d
	return hi


# ---------------------------------------------------------------- input

func _input(e: InputEvent) -> void:
	if e is InputEventKey and not e.echo:
		_key(e)
		return
	if hud.menu_open() or paused:
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			if backglass.get_global_rect().has_point(p) and Rect2(backglass.global_position + backglass.pause_rect().position, backglass.pause_rect().size).grow(20).has_point(p):
				return
			var side := 0 if p.x < ui.get_viewport_rect().size.x * 0.5 else 1
			var plunger := side == (0 if save.left else 1) and sim.ball_on_plunger() != null and sim.state == "play"
			touches[e.index] = {"side": side, "start": p, "t0": _clock, "plunger": plunger, "nudged": false}
			if plunger:
				_pull_t = 0.0
		else:
			touches.erase(e.index)
	elif e is InputEventScreenDrag:
		var t: Dictionary = touches.get(e.index, {})
		if t.is_empty() or t.nudged:
			return
		var p: Vector2 = e.position
		if t.start.y - p.y > NUDGE_SLIDE and _clock - t.t0 < 0.35:
			t.nudged = true
			_nudge = Vector2(1.0, 0.7) if t.side == 0 else Vector2(-1.0, 0.7)
			if t.plunger:
				t.plunger = false


func _key(e: InputEventKey) -> void:
	var k := e.physical_keycode
	if k in [KEY_LEFT, KEY_Z, KEY_SHIFT] and (k != KEY_SHIFT or e.location != KEY_LOCATION_RIGHT):
		keys.left = e.pressed
	if k in [KEY_RIGHT, KEY_SLASH, KEY_M] or (k == KEY_SHIFT and e.location == KEY_LOCATION_RIGHT):
		keys.right = e.pressed
	if k in [KEY_DOWN, KEY_SPACE, KEY_ENTER]:
		keys.pull = e.pressed
		if e.pressed and hud.card_kind in ["title", "over"] and k != KEY_DOWN:
			_play()
		elif e.pressed and hud.card_kind == "boards" and k != KEY_DOWN:
			_play_board()
	if e.pressed and hud.card_kind == "boards" and k in [KEY_LEFT, KEY_RIGHT]:
		_step_board(-1 if k == KEY_LEFT else 1)
	if k == KEY_UP and e.pressed:
		_nudge = Vector2(0, 1.0)
	if k == KEY_ESCAPE and e.pressed:
		_back()


## The phone's back button (Guillaume, 2026-12-16: "I want the back button to open the pause
## menu"). quit_on_go_back is off, so it never closes the game: it does what Escape does.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


## Back (Escape or the phone's back button): in play it pauses; from the pause card it resumes;
## in the menu or the board picker it steps back one card.
func _back() -> void:
	if hud.card_kind == "menu":
		_menu_back()
	elif hud.card_kind == "boards":
		_boards_back()
	elif paused:
		_resume()
	elif sim.state == "play":
		_pause()


func current_input() -> Dictionary:
	var left: bool = keys.left
	var right: bool = keys.right
	var pulling: bool = keys.pull and sim.ball_on_plunger() != null
	for t in touches.values():
		if t.plunger:
			pulling = true
		elif t.side == 0:
			left = true
		else:
			right = true
	var input := {"left": left, "right": right, "pull": 0.0, "nudge": _nudge, "start": _start_pending}
	if pulling:
		_pull_t += 1.0 / Sim.HZ
		pull = minf(1.0, _pull_t / PULL_TIME)
		input.pull = maxf(pull, 0.03)
	else:
		_pull_t = 0.0
		pull = 0.0
	# a touch that pulled stops being a plunger touch once the ball has gone
	if not pulling:
		for t in touches.values():
			if t.plunger and sim.ball_on_plunger() == null:
				t.plunger = false
	_nudge = Vector2.ZERO
	_start_pending = false
	return input


# ---------------------------------------------------------------- loop

func _physics_process(_delta: float) -> void:
	_clock += 1.0 / Sim.HZ
	_music()
	if paused or demo:
		sfx.roll(0.0)
	if paused:
		return
	var was := sim.state
	var input := current_input()
	if demo or autoplay:
		input = demo_bot.input(sim)
		if demo and sim.state == "over":
			sim.start_game()
	sim.step(input)
	stage.show_pull(pull)
	hud.left_down = sim.flippers[0].held
	hud.right_down = sim.flippers[1].held
	hud.pull = pull
	hud.plunger_ready = sim.ball_on_plunger() != null and sim.state == "play"
	if demo:
		sim.events.clear()
		return
	_sounds()
	if was != "over" and sim.state == "over":
		_game_over()


## The café's band: the waltz on the title, menus and demo; the swing once a game is on
## (through the pause, quieter, and until the game-over card).
func _music() -> void:
	sfx.music("valse" if demo or sim.state == "over" else "swing", paused)


const BUZZ := {"bumper": 18, "pin": 12, "strike": 90, "hole": 20, "holes": 90, "duck": 20, "ducks": 90, "mole": 20, "moles": 90, "plate": 20, "meal": 90, "web": 20, "webthrow": 16, "webs": 90, "flock": 90, "bat": 28, "lives": 90, "puff": 26, "croak": 90, "ant": 24, "picnic": 90, "cuckoo": 30, "noon": 90, "board": 20, "splash": 40, "podium": 90, "pouch": 30, "hop": 14, "toss": 20, "leaps": 90, "gulp": 30, "spout": 40, "jonas": 90, "log": 30, "flood": 90, "ride": 60, "lodge": 14, "monkey": 20, "banana": 30, "feast": 90, "zip": 90, "gale": 90, "captive": 20, "bell": 90, "sling": 14, "drop": 16, "kickback": 30, "drained": 70, "tilt": 250, "warning": 60, "jackpot": 90, "multiball": 120, "flip_hit": 8}


## How hard the table jolts (camera, in cm) on heavy events: the ball has weight.
const SHAKE := {"bumper": 0.16, "strike": 0.3, "holes": 0.3, "ducks": 0.3, "moles": 0.3, "gale": 0.3, "bell": 0.3, "sling": 0.1, "kickback": 0.3, "plunge": 0.18, "drained": 0.12, "tilt": 0.6, "nudge": 0.45, "jackpot": 0.3, "multiball": 0.25, "eject": 0.15, "scoop": 0.12, "burst": 0.35, "door": 0.25}
var _shake := 0.0


func _roll_sound() -> void:
	var fastest := 0.0
	for b in sim.balls:
		if b.state == "play" and b.p.x < Table.PLAY_W:
			fastest = maxf(fastest, b.v.length() * Sim.SPEED)
	sfx.roll(fastest)
	# the jolt: a quick decaying wobble of the view
	if _shake > 0.001:
		var t := Time.get_ticks_msec() * 0.001
		cam.h_offset = sin(t * 71.0) * _shake
		cam.v_offset = cos(t * 53.0) * _shake * 0.7
		_shake *= 0.82
	elif cam.h_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		_shake = 0.0


func _sounds() -> void:
	for ev in sim.events:
		var kind: String = ev[0]
		if BUZZ.has(kind) and save.buzz and OS.has_feature("mobile"):
			Input.vibrate_handheld(BUZZ[kind], 0.5)
		if SHAKE.has(kind) and save.shake:
			_shake = maxf(_shake, SHAKE[kind])
		match kind:
			"rubber", "clack":
				sfx.play(kind, linear_to_db(clampf(ev[2] / 300.0, 0.15, 1.0)))
				if ev[2] > 160.0:
					sfx.play("thud", linear_to_db(clampf(ev[2] / 400.0, 0.2, 1.0)))
					if save.shake:
						_shake = maxf(_shake, clampf(ev[2] / 900.0, 0.0, 0.35))
			"flip_hit":
				sfx.play("thud", linear_to_db(clampf(ev[2] / 250.0, 0.3, 1.0)))
			"spinner":
				_spin_ticks += int(ev[2])
			"lane":
				sfx.play("chime_hi")
			"orbit", "loop", "carte":
				sfx.play("chime_mid")
			"bank":
				sfx.play("chime_lo")
			"pin":
				sfx.play("drop")
			"strike", "holes", "ducks", "nuts", "moles", "meal", "webs", "feast", "flood", "jonas", "flock", "leaps", "podium", "noon", "picnic", "croak", "lives", "gale", "zip":
				sfx.play("jackpot")
			"hole":
				sfx.play("scoop")
			"duck", "palm", "mole", "plate", "web", "monkey", "log", "lodge", "gulp", "pouch", "cuckoo", "ant", "puff", "bat":
				sfx.play("standup")
			"webthrow", "hop", "board", "stolen":
				sfx.play("drop")
			"banana", "surface", "plunge_down", "ride", "spout", "toss", "splash", "hour":
				sfx.play("lane")
			"sail":
				sfx.play("spin")
			"captive":
				sfx.play("chime_lo")
			"bell":
				sfx.play("order")
				sfx.play("jackpot")
			"ramp_enter":
				sfx.play("ramp")
			"ramp":
				sfx.play("chime_mid")
			"drained":
				sfx.play("drain")
			"extra_ball":
				sfx.play("knocker")
			"kickback", "search", "door_out":
				sfx.play("eject")
			"burst":
				sfx.play("jackpot")
			"door":
				sfx.play("knocker")
			"drop":
				# LE XYLOPHONE: a target rings its own bar
				var bar := Stage.bar_of(sim.table, int(ev[1])) if sim.table.spec.get("lock", {}).get("bars", false) else -1
				sfx.play("drop" if bar < 0 else "bar%d" % bar)
			"warning", "tilt", "flip", "unflip", "bumper", "sling", "standup", "scoop", "eject", "plunge", "saved", "skill", "cafe", "jackpot", "multiball", "lock", "order", "served", "game_over", "nudge":
				sfx.play(kind)
	_roll_sound()
	if _spin_ticks > 0:
		_spin_wait -= 1.0 / Sim.HZ
		if _spin_wait <= 0.0:
			sfx.play("spin")
			_spin_ticks -= 1
			_spin_wait = 0.045 + 0.01 * maxf(0.0, 8.0 - _spin_ticks)


# ---------------------------------------------------------------- flow

func _play() -> void:
	hud.close_card()
	backglass.clear_messages()
	touches.clear()
	demo = false
	backglass.demo = false
	hud.demo = false
	sim.start_game()
	save.games = int(save.get("games", 0)) + 1
	sfx.play("start")


func _pause() -> void:
	if sim.state != "play" or hud.menu_open():
		return
	paused = true
	touches.clear()
	_show_pause()


func _resume() -> void:
	paused = false
	hud.close_card()


func _show_pause() -> void:
	hud.show_pause()


# ---------------------------------------------------------------- menu

var _update_note := ""
var _checking := false
var _found := {}                 # a newer build the last check found, waiting for UPDATE
var _chime_t := -1.0


func _show_menu() -> void:
	var from := "pause" if paused else "title"
	hud.show_menu({
		"volume": float(save.volume), "music": float(save.get("music", 0.7)), "buzz": bool(save.buzz), "left": bool(save.left),
		"shake": bool(save.shake), "board": str(save.board),
		"show_buzz": OS.has_feature("mobile") or OS.get_environment("ZINC_PHONE") != "",
		"build": running_id(), "can_update": not OS.has_feature("store"), "note": _update_note,
		"update_label": "CHECKING…" if _checking else ("UPDATE TO BUILD %d" % int(_found.build) if not _found.is_empty() else "CHECK FOR UPDATES"),
	}, from)


## The 3D table for `sim`, replacing the one shown (the board picker swaps boards live).
func _build_stage() -> void:
	if stage != null:
		vp.remove_child(stage)
		stage.queue_free()
	stage = Stage.new()
	vp.add_child(stage)
	vp.move_child(stage, 0)
	stage.setup(sim)
	bg.color = Stage.CREAM           # setup dressed the board in its colours


# ---------------------------------------------------------------- board picker
# Guillaume, 2026-12-10: "choose boards while seeing them". The picker is a panel over the
# bottom of the screen (the lower third is the same on every board); above it the real table of
# the board on show, built live and played by the demo bot, so each board is seen as it plays.

var _shown_board := ""           # the board on show while the picker is open
var _on_table := ""              # the board the table is built on now


## Opens the picker on the board being played. From the pause card it ends that game first.
func _show_boards() -> void:
	if paused:
		paused = false
		backglass.clear_messages()
		_start_demo()
	_shown_board = str(save.board)
	_boards_card()


func _boards_card() -> void:
	var list := Boards.menu()
	var i := 0
	for j in list.size():
		if list[j].id == _shown_board:
			i = j
	hud.show_boards(list, i, _highs_of(_shown_board), str(save.board))


## Shows the next (+1) or previous (-1) board on the table.
func _step_board(d: int) -> void:
	if hud.card_kind != "boards":
		return
	var list := Boards.menu()
	var i := 0
	for j in list.size():
		if list[j].id == _shown_board:
			i = j
	_shown_board = list[posmod(i + d, list.size())].id
	_load_board(_shown_board)
	_boards_card()
	sfx.play("flip")


## Rebuilds the table on board `id` in place (no scene reload) and lets the bot play it.
func _load_board(id: String) -> void:
	if id == _on_table:
		return
	_on_table = id
	sim = Sim.new(int(Time.get_unix_time_from_system()) & 0xffff, Boards.spec(id))
	backglass.sim = sim
	hud.sim = sim
	_build_stage()
	backglass.clear_messages()
	backglass.high = int(_highs_of(id)[0]) if not _highs_of(id).is_empty() else 0
	backglass.highs = _highs_of(id).duplicate()
	touches.clear()
	_start_demo()


## PLAY: the board on show becomes the board, saved, and a game starts on it.
func _play_board() -> void:
	if hud.card_kind != "boards":
		return
	save.board = _shown_board
	_store()
	_update_high()
	_play()


## BACK: the board being played goes back on the table and the menu opens again.
func _boards_back() -> void:
	_load_board(str(save.board))
	_update_high()
	_show_menu()


func _menu_back() -> void:
	if hud.menu_from == "pause" and paused:
		_show_pause()
	else:
		hud.show_title(_highs())


func _set_option(key: String, value: Variant) -> void:
	save[key] = value
	_store()
	_apply_options()
	if key == "music":
		pass   # the music itself is the preview
	elif key == "volume":
		if value > 0.0 and _clock - _chime_t > 0.2:
			_chime_t = _clock
			sfx.play("chime_mid")  # hear the new level, without rebuilding the card under the finger
	else:
		_show_menu()


func _apply_options() -> void:
	var v := clampf(float(save.volume), 0.0, 1.0)
	sfx.muted = v <= 0.001
	sfx.music_level = clampf(float(save.get("music", 0.7)), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))
	hud.plunger_left = bool(save.left)


## The build running now, as CI stamped it ("b132 pr423 abc1234"), or "" for a dev build.
func running_id() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## The build number running now: a downloaded game pack's, else the APK's own.
static func running_build() -> int:
	var id := str(ProjectSettings.get_setting("application/config/version", ""))
	var n := id.get_slice(" ", 0).substr(1)
	var own := int(ProjectSettings.get_setting("zinc/build", 0))
	return maxi(own, int(n) if id.begins_with("b") and n.is_valid_int() else 0)


## The menu's update button: CHECK FOR UPDATES asks update.json (as boot.gd does at launch) and
## says what it found; only then does it become UPDATE TO BUILD n, which installs it.
func update_tap() -> void:
	if _checking:
		return
	if _found.is_empty():
		await check_update()
	else:
		install_update()


## Looks for a newer build and reports it; installs nothing (Guillaume, 2026-12-09: "check update").
func check_update() -> void:
	var base := str(ProjectSettings.get_setting("zinc/update_url", ""))
	var fallback := str(ProjectSettings.get_setting("zinc/update_fallback_url", ""))
	if base == "":
		_note("This build has no update source (built outside CI).")
		return
	_checking = true
	_note("Checking for updates…")
	_refresh_menu()
	var remote := await _fetch_update(base)
	if remote.is_empty() and fallback != "" and fallback != base:
		remote = await _fetch_update(fallback)
	_checking = false
	_found = {}
	if remote.is_empty():
		_note("Can't reach the update server. Check the connection and try again.")
	elif int(remote.get("build", 0)) <= running_build():
		_note("Up to date: build %d is the latest." % running_build())
	else:
		_found = remote
		_note("Build %d is available (you have %d)." % [int(remote.build), running_build()]
			+ ("" if OS.has_feature("web") or _same_shell(remote) else " It needs a new app download."))
	_refresh_menu()


## Installs what check_update found. A game pack for this app: restart, and the launch check
## downloads and loads it. A newer app (new shell): open the APK download. The web page reloads.
func install_update() -> void:
	var latest := int(_found.get("build", 0))
	if OS.has_feature("web"):
		_note("Reloading into build %d…" % latest)
		JavaScriptBridge.eval("location.reload()")
	elif _same_shell(_found):
		_note("Restarting to install build %d…" % latest)
		_store()
		await get_tree().create_timer(0.8).timeout
		OS.set_restart_on_exit(true)
		get_tree().quit()
	else:
		_note("Downloading build %d; open the file to install it." % latest)
		OS.shell_open(str(_found._base) + str(_found.get("apk", "zinc.apk")) + "?b=%d" % latest)


func _same_shell(remote: Dictionary) -> bool:
	var shell := str(ProjectSettings.get_setting("zinc/shell", ""))
	return shell != "" and str(remote.get("shell", "")) == shell


func _refresh_menu() -> void:
	if hud.card_kind == "menu":
		_show_menu()


func _note(t: String) -> void:
	_update_note = t
	hud.set_update_note(t)


## update.json from `base`, with `_base` added; {} on any failure. Same request as boot.gd.
func _fetch_update(base: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 6.0
	add_child(http)
	if http.request(base + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		http.queue_free()
		return {}
	var r: Array = await http.request_completed
	http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return {}
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not (d is Dictionary) or not d.has("build"):
		return {}
	d["_base"] = base
	return d


func _quit_game() -> void:
	paused = false
	hud.close_card()
	backglass.clear_messages()
	hud.show_title(_highs())
	_start_demo()


func _game_over() -> void:
	var highs: Array = _highs()
	var rank := 0
	while rank < highs.size() and int(highs[rank]) >= sim.score:
		rank += 1
	if rank < 5 and sim.score > 0:
		highs.insert(rank, sim.score)
		highs.resize(mini(highs.size(), 5))
	else:
		rank = -1
	save[_high_key()] = highs
	_store()
	_update_high()
	if sim.matched:
		sfx.play("knocker")
	get_tree().create_timer(1.6).timeout.connect(func():
		if sim.state == "over" and not demo:
			hud.show_over(sim.score, _highs(), rank, sim.match_no, sim.matched)
			_start_demo())


func _update_high() -> void:
	for b in Boards.menu():
		if b.id == str(save.board):
			hud.board_name = b.name
	backglass.high = int(_highs()[0]) if not _highs().is_empty() else 0
	backglass.highs = _highs().duplicate()


## Top scores are kept per board: Le Zinc's under "high", as before boards existed.
func _high_key() -> String:
	return "high" if str(save.board) == "zinc" else "high_" + str(save.board)


func _highs() -> Array:
	if not save.has(_high_key()):
		save[_high_key()] = []
	return save[_high_key()]


func _highs_of(id: String) -> Array:
	var v = save.get("high" if id == "zinc" else "high_" + id, [])
	return v if v is Array else []


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if d is Dictionary:
		for k in d:
			save[k] = d[k]


func _store() -> void:
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(save))
	f.close()
	DirAccess.rename_absolute(tmp, SAVE_PATH)
