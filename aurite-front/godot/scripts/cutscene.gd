extends Control
const Cutscenes := preload("res://scripts/cutscenes.gd")  # no class_name: an installed shell would not know a new global class
const StoryLines := preload("res://scripts/story_lines.gd")
## Plays a scene from Cutscenes over the live 3D view: letterbox bars, a subtitle line in the bottom bar,
## title cards, a place stamp, a Skip button and fades to black. It drives View3D's camera and runs the
## scene's actions on the sim; main.gd builds the world first and steps the sim while `active`.

var main  # main.gd
var U: UI
var V: View3D
var active := false     # a scene is playing (input blocked, HUD hidden)
var sc: Dictionary
var shots: Array = []
var si := -1            # current shot
var st := 0.0           # seconds into the current shot
var fired := {}         # actions already run in this shot
var cast := {}
var on_done: Callable
var cam := [32.0, 32.0, 19.0, 0.0, 40.0]   # x, y (tiles), dist, yaw°, pitch°
var shot_from: Array = []
var follow_at = null    # smoothed centre of a followed group (tiles)
const FIT_N := 16       # steps at which a shot's move is framed in advance
var fits: Array = []    # per shot: its framing [dx, dz, dpitch, height looked at] at FIT_N + 1 steps ([] = framed live)
var cuts := 0           # counts shots, so live framing starts afresh on each cut

var black := 1.0        # fade to black over everything
var leaving := false    # fading out at the end (or after Skip)
var bars := 0.0         # letterbox, 0 = gone, 1 = in

var bar_top: ColorRect
var bar_bot: ColorRect
var veil: ColorRect
var who_l: Label
var line_l: Label
var sub_box: VBoxContainer
var title_box: VBoxContainer
var title_eye: Label
var title_l: Label
var title_sub: Label
var place_l: Label
var skip_btn: Button
var sub_a := 0.0; var sub_to := 0.0
var title_a := 0.0; var title_to := 0.0
var place_a := 0.0; var place_to := 0.0
var film: ColorRect      # the newsreel's look over the view
var film_mat: ShaderMaterial
var card: Control        # a newsreel title card, drawn by _draw_card
var card_txt: Array = []
var card_a := 0.0; var card_to := 0.0
var voice: AudioStreamPlayer
var wait_f := -1   # while >= 0: the scene waits for this many frames drawn before it starts (see start)
var bed: AudioStreamPlayer
var cue: AudioStreamPlayer
var t_all := 0.0

const BAR := 0.13       # letterbox height, share of the screen
const FADE := 0.6
## A newsreel ("reel": true on the scene, the Campaign I prologue): an old film's look over the live view, title cards
## between the shots, a narrator ("voice": story line key on a shot, which sets the shot's length) and a projector.
const FILM_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float t = 0.0;
uniform float on = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	// gate weave: the frame drifts a hair, and jumps now and then
	float fr = floor(t * 18.0);
	uv += vec2(sin(t * 1.7) * 0.0012, (h(vec2(fr, 1.0)) - 0.5) * 0.0025 + step(0.985, h(vec2(fr, 7.0))) * 0.006);
	vec3 c = texture(screen_tex, uv).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 sep = vec3(l * 1.08, l * 0.96, l * 0.78);             // warm, faded monochrome
	sep = mix(sep, c * vec3(1.02, 0.95, 0.82), 0.22);          // a breath of the colour left
	sep = (sep - 0.5) * 1.18 + 0.5;                            // contrast
	sep *= 0.9 + 0.1 * h(vec2(fr, 3.0));                       // flicker
	float g = h(uv * vec2(911.0, 577.0) + fr * 1.37) - 0.5;    // grain
	sep += g * 0.09;
	// scratches and dust
	float sx = h(vec2(fr, 11.0));
	sep += step(0.93, h(vec2(fr, 5.0))) * smoothstep(0.0015, 0.0, abs(uv.x - sx)) * 0.35;
	float dust = step(0.9985, h(floor(uv * vec2(320.0, 180.0)) + fr));
	sep -= dust * 0.5;
	// vignette
	vec2 d = uv - 0.5;
	sep *= 1.0 - dot(d, d) * 1.5;
	COLOR = vec4(mix(c, sep, on), 1.0);
}
"""

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func build(ui: UI, view: View3D) -> void:
	U = ui; V = view
	film = ColorRect.new(); film.set_anchors_preset(Control.PRESET_FULL_RECT); film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film_mat = ShaderMaterial.new(); film_mat.shader = Shader.new(); film_mat.shader.code = FILM_SHADER; film.material = film_mat
	film.visible = false; add_child(film)
	card = Control.new(); card.set_anchors_preset(Control.PRESET_FULL_RECT); card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_card); card.visible = false; add_child(card)
	voice = AudioStreamPlayer.new(); voice.bus = "Voice"; voice.volume_db = -4.0; add_child(voice)
	bed = AudioStreamPlayer.new(); bed.bus = "Voice"; bed.volume_db = -10.0; add_child(bed)
	cue = AudioStreamPlayer.new(); cue.bus = "Voice"; cue.volume_db = -6.0; add_child(cue)
	bar_top = _rect(); bar_bot = _rect()
	title_box = VBoxContainer.new(); title_box.alignment = BoxContainer.ALIGNMENT_CENTER; title_box.add_theme_constant_override("separation", 2)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(title_box)
	title_eye = _lab(U.f_wide, 15, UI.W_BRASS); title_l = _lab(U.f_title, 46, UI.W_KHAKI); title_sub = _lab(U.f_wide, 16, UI.W_SAND)
	for l in [title_eye, title_l, title_sub]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75)); l.add_theme_constant_override("shadow_offset_y", 2)
		title_box.add_child(l)
	sub_box = VBoxContainer.new(); sub_box.alignment = BoxContainer.ALIGNMENT_CENTER; sub_box.add_theme_constant_override("separation", 0)
	sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(sub_box)
	who_l = _lab(U.f_wide, 13, UI.W_BRASS); line_l = _lab(U.f_body6, 21, UI.W_KHAKI)
	line_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_box.add_child(who_l); sub_box.add_child(line_l)
	place_l = _lab(U.f_wide, 13, UI.W_SAND); place_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; add_child(place_l)
	skip_btn = U.mkbtn("Skip  ››", skip, 96, 36, 13)
	add_child(skip_btn)
	veil = _rect(); veil.set_anchors_preset(Control.PRESET_FULL_RECT); veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)

func _rect() -> ColorRect:
	var r := ColorRect.new(); r.color = Color.BLACK; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(r)
	return r

func _lab(f: Font, size: int, col: Color) -> Label:
	var l := U.lbl("", f, size, col); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _bar_h() -> float:
	return clampf(size.y * BAR, 46.0, 90.0)

func _layout() -> void:
	var bh := _bar_h(); var w := size.x; var h := size.y
	var slide := (1.0 - bars) * bh
	bar_top.position = Vector2(0, -slide); bar_top.size = Vector2(w, bh)
	bar_bot.position = Vector2(0, h - bh + slide); bar_bot.size = Vector2(w, bh)
	var l := U.ins_l + 16; var r := U.ins_r + 16
	sub_box.position = Vector2(l, h - bh - 2 + slide); sub_box.size = Vector2(w - l - r, bh)
	sub_box.custom_minimum_size = Vector2(w - l - r, 0)
	title_box.position = Vector2(l, bh); title_box.size = Vector2(w - l - r, h - bh * 2)
	skip_btn.position = Vector2(w - r - skip_btn.size.x, (bh - skip_btn.size.y) / 2 - slide)
	place_l.position = Vector2(l, (bh - 18) / 2 - slide); place_l.size = Vector2(w * 0.6, 18)

## Starts a scene; main has already built its world. done runs under the black once it ends or is skipped.
func start(scene: Dictionary, cast_: Dictionary, done: Callable) -> void:
	sc = scene; cast = cast_; on_done = done
	# a narrated shot lasts as long as its line, plus a pause (a longer one after a line marked "hold")
	shots = []
	for s0 in scene.shots:
		var s1: Dictionary = s0.duplicate()
		if s1.has("voice"):
			var ln := StoryLines.line(s1.voice)
			s1.d = Cutscenes.shot_len(s1)
			# the line's text comes from the script; a speaker named on the shot keeps their name over it
			if not ln.is_empty(): s1.say = [s0.say[0] if s0.has("say") else "", ln.say]
		shots.append(s1)
	var reel: bool = scene.get("reel", false)
	film.visible = reel; t_all = 0.0
	bed.stop(); cue.stop(); voice.stop()
	# nothing plays and the clock holds until the scene's first frame has been drawn: main has just built its world,
	# and on a phone that first frame can take seconds, which used to leave the sound running over a frozen screen
	wait_f = Engine.get_frames_drawn() + 2
	active = true; leaving = false; visible = true; mouse_filter = Control.MOUSE_FILTER_STOP
	si = -1; black = 1.0; bars = 1.0; follow_at = null
	sub_a = 0; sub_to = 0; title_a = 0; title_to = 0; place_a = 0; place_to = 0
	who_l.text = ""; line_l.text = ""; place_l.text = ""
	skip_btn.visible = true; skip_btn.modulate.a = 0.0
	V.set_cine_look(true)
	if shots.size() and shots[0].has("cam"): cam = shots[0].cam.duplicate()
	_plan_fits()
	if shots.size() and shots[0].has("card"): card_txt = shots[0].card; card_a = 1.0   # the opening card is up from the first frame
	_next()
	_apply_cam()
	_layout()

## The scene is on screen: its sound starts (projector, sting, the first shot's line) and the clock runs.
func _shown() -> void:
	wait_f = -1
	if main: main.scene_shown()
	if leaving: return   # skipped before it showed: it ends silent
	var muted: bool = main != null and main.A.muted
	if sc.get("reel", false) and not muted:
		var pj := load("res://sfx/story/projector.ogg") as AudioStream
		if pj is AudioStreamOggVorbis: (pj as AudioStreamOggVorbis).loop = true
		if pj: bed.stream = pj; bed.play()
		var st: String = sc.get("sting", "")
		if st != "" and ResourceLoader.exists("res://sfx/story/%s.ogg" % st): cue.stream = load("res://sfx/story/%s.ogg" % st); cue.play()
	if si >= 0 and si < shots.size(): _say(shots[si])

func _say(s: Dictionary) -> void:
	voice.stop()
	if s.has("voice") and not (main and main.A.muted):
		var vs := load("res://voice/story/%s.ogg" % s.voice) as AudioStream if ResourceLoader.exists("res://voice/story/%s.ogg" % s.voice) else null
		if vs: voice.stream = vs; voice.play()

## Skip ends the scene, and before a mission everything else queued before the battle (main.skip_intro).
func skip() -> void:
	if active and not leaving:
		leaving = true; voice.stop()
		if main: main.skip_intro()

func _input(ev: InputEvent) -> void:
	if not active or leaving: return
	if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_ESCAPE or ev.keycode == KEY_SPACE):
		skip(); get_viewport().set_input_as_handled()

## Frames every shot's move in advance, while the scene fades in from black: no edge of the map in any frame
## (View3D.cine_fit), and the corrections follow the move smoothly instead of snapping in when the edge comes near.
## A followed group's shot cannot be known in advance: it is framed live, eased (View3D's "strict" cine).
func _plan_fits() -> void:
	fits = []
	var c: Array = cam.duplicate(); var live := false
	for s in shots:
		var from: Array = s.cam if s.has("cam") and not s.has("follow") else c
		var to: Array = s.get("to", s.get("cam", from)) if not s.has("follow") else from
		var fit: Array = []
		var live_now: bool = s.has("follow") or (live and not s.has("cam"))
		if not live_now:
			# first framed over the ground itself; then the heights under the move are smoothed into one gentle curve
			# (the camera must glide, not climb every hill and drop off every cliff it passes) and the move is framed
			# again at those heights
			var qs: Array = []; var hs: Array = []
			for k in FIT_N + 1:
				var q: Array = []
				for j in 5: q.append(lerpf(from[j], to[j], _ease(float(k) / FIT_N)))
				qs.append(q)
				var f: Array = V.cine_fit(q[0] + 0.5, q[1] + 0.5, maxf(1.0, q[2]), deg_to_rad(q[3]), deg_to_rad(q[4]))
				hs.append(V._ground(f[0], f[1]))
			hs = _smooth(hs)
			for k in FIT_N + 1:
				var q: Array = qs[k]
				var fx: float = q[0] + 0.5; var fz: float = q[1] + 0.5; var p := deg_to_rad(q[4])
				var f: Array = V.cine_fit(fx, fz, maxf(1.0, q[2]), deg_to_rad(q[3]), p, hs[k])
				fit.append(Vector4(f[0] - fx, f[1] - fz, f[2] - p, hs[k]))
		fits.append(fit)
		# after a followed shot, a shot that carries on from it is framed live too
		live = live_now
		c = to

## Heights along a move, smoothed hard: a Gaussian over about a third of the shot, the ends held.
static func _smooth(hs: Array) -> Array:
	var out: Array = []; var n := hs.size(); var sg := maxf(1.0, n / 3.0)
	for i in n:
		var a := 0.0; var w := 0.0
		for j in range(-n, n + 1):
			var k := clampi(i + j, 0, n - 1); var g := exp(-0.5 * j * j / (sg * sg))
			a += float(hs[k]) * g; w += g
		out.append(a / w)
	return out

## The framing at a point of the current shot (x, z, pitch corrections and the height looked at): a smooth curve
## through the planned steps.
func _fit_at(u: float) -> Vector4:
	var f: Array = fits[si] if si >= 0 and si < fits.size() else []
	if f.is_empty(): return Vector4.ZERO
	var x := clampf(u, 0.0, 1.0) * FIT_N; var i := mini(int(x), FIT_N - 1); var t := x - i
	var p0: Vector4 = f[maxi(i - 1, 0)]; var p1: Vector4 = f[i]; var p2: Vector4 = f[i + 1]; var p3: Vector4 = f[mini(i + 2, FIT_N)]
	return 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)

func _next() -> void:
	si += 1; st = 0.0; fired = {}; cuts += 1
	if si >= shots.size():
		leaving = true; return
	var s: Dictionary = shots[si]
	shot_from = s.cam.duplicate() if s.has("cam") and not s.has("follow") else cam.duplicate()
	if s.has("follow"):
		var c = Cutscenes.centre(cast, s.follow)
		follow_at = c / Sim.T if c != null else Vector2(cam[0], cam[1])
		shot_from = [follow_at.x, follow_at.y] + (s.cam.slice(2) if s.has("cam") else cam.slice(2))
	if s.has("say"):
		var w: String = s.say[0]
		who_l.text = Cutscenes.WHO.get(w, w).to_upper(); who_l.visible = who_l.text != ""
		line_l.text = s.say[1]; sub_to = 1.0
		if main and w != "" and not s.has("voice"): main.sfx("ack")
	else: sub_to = 0.0
	if s.has("title"):
		title_eye.text = s.title[0].to_upper(); title_l.text = s.title[1].to_upper(); title_sub.text = s.title[2].to_upper() if s.title.size() > 2 else ""
		title_eye.visible = title_eye.text != ""; title_sub.visible = title_sub.text != ""
		title_to = 1.0
	else: title_to = 0.0
	if s.has("place"):
		place_l.text = s.place.to_upper(); place_to = 1.0
	elif si > 0: place_to = 0.0
	if s.has("card"): card_txt = s.card; card_to = 1.0
	else: card_to = 0.0
	if wait_f < 0: _say(s)   # else _shown says it

static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

## Advances the scene. main calls it every frame while `active`, after stepping the sim.
func tick(dt: float) -> void:
	if not active: return
	if wait_f >= 0:
		if Engine.get_frames_drawn() < wait_f: dt = 0.0   # held black and silent until the first frame is out
		else: _shown()
	if leaving:
		black = minf(1.0, black + dt / FADE)
		sub_to = 0.0; title_to = 0.0
		if black >= 1.0: _finish(); return
	else:
		black = maxf(0.0, black - dt / FADE)
		st += dt
		var s: Dictionary = shots[si]
		for i in s.get("do", []).size():
			var a: Dictionary = s.do[i]
			if not fired.has(i) and st >= a.get("t", 0.0):
				fired[i] = true; Cutscenes.act(main.S, cast, a)
		# fade the subtitle out just before a shot ends, unless the next one carries on talking
		if st > s.d - 0.35: sub_to = 0.0
		if st >= s.d:
			_next()
			if leaving: s = {}
			else: s = shots[si]
		if not s.is_empty():
			var k := _ease(st / s.d)
			var to: Array = s.get("to", s.get("cam", shot_from))
			if s.has("follow"):
				var c = Cutscenes.centre(cast, s.follow)
				if c != null: follow_at = follow_at.lerp(c / Sim.T, minf(1.0, dt * 2.0))
				to = [follow_at.x, follow_at.y] + to.slice(2)
				shot_from = [follow_at.x, follow_at.y] + shot_from.slice(2)
			for j in 5: cam[j] = lerpf(shot_from[j], to[j], k)
	_apply_cam()
	skip_btn.modulate.a = minf(1.0, skip_btn.modulate.a + dt * 2.0)
	sub_a = move_toward(sub_a, sub_to, dt * 4.0); title_a = move_toward(title_a, title_to, dt * 1.6); place_a = move_toward(place_a, place_to, dt * 2.0)
	sub_box.modulate.a = sub_a; title_box.modulate.a = title_a; place_l.modulate.a = place_a
	t_all += dt
	card_a = move_toward(card_a, card_to, dt * 3.0)
	card.visible = card_a > 0.0
	if card.visible: card.queue_redraw()
	if film.visible: film_mat.set_shader_parameter("t", t_all)
	if leaving: bed.volume_db = linear_to_db(maxf(0.0001, 1.0 - black) * db_to_linear(-10.0))
	veil.color.a = black
	_layout()

## A newsreel title card: black, a double rule frame with corner marks, an eyebrow, the title, a line under it.
func _draw_card() -> void:
	var s := card.size; var a := card_a
	card.draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.025, 0.02, a))
	var ink := Color(0.93, 0.88, 0.76, a)
	var m := Vector2(s.x * 0.12, s.y * 0.2)
	var r := Rect2(m, s - m * 2.0)
	card.draw_rect(r, ink, false, 2.0)
	card.draw_rect(r.grow(-8.0), Color(ink, a * 0.6), false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		card.draw_circle(c, 5.0, ink)
	var tx: Array = card_txt
	if tx.size() > 0 and tx[0] != "": _card_txt(U.f_wide, str(tx[0]), r, 0.34, s.y * 0.032, Color(ink, a * 0.8))
	if tx.size() > 1: _card_txt(U.f_title, str(tx[1]), r, 0.56, s.y * 0.085, ink)
	card.draw_line(Vector2(s.x * 0.4, r.position.y + r.size.y * 0.64), Vector2(s.x * 0.6, r.position.y + r.size.y * 0.64), ink, 1.5)
	if tx.size() > 2 and tx[2] != "": _card_txt(U.f_wide, str(tx[2]), r, 0.76, s.y * 0.03, Color(ink, a * 0.8))

## A line of a title card, centred, shrunk until it fits inside the frame.
func _card_txt(f: Font, t: String, r: Rect2, y: float, fs: float, col: Color) -> void:
	t = t.to_upper()
	var sz := int(fs)
	while sz > 8 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > r.size.x * 0.88: sz -= 1
	card.draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * y), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, sz, col)

func _apply_cam() -> void:
	V.cam_x = cam[0] * Sim.T + 16; V.cam_y = cam[1] * Sim.T + 16; V.cam_z = 19.0 / maxf(1.0, cam[2])
	var f: Array = fits[si] if si >= 0 and si < fits.size() else []
	if f.is_empty():
		V.cine = {"yaw": deg_to_rad(cam[3]), "pitch": deg_to_rad(cam[4]), "strict": true, "cut": cuts}
	else:
		var c := _fit_at(st / maxf(0.01, float(shots[si].get("d", 1.0))))
		V.cam_x += c.x * Sim.T; V.cam_y += c.y * Sim.T
		V.cine = {"yaw": deg_to_rad(cam[3]), "pitch": deg_to_rad(cam[4]) + c.z, "fixed": true, "gy": c.w}

func _finish() -> void:
	active = false; leaving = false
	V.cine = null; V.set_cine_look(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_a = 0; title_a = 0; place_a = 0; sub_box.modulate.a = 0; title_box.modulate.a = 0; place_l.modulate.a = 0
	skip_btn.visible = false; bars = 0.0; _layout()
	film.visible = false; card.visible = false; card_a = 0.0; card_to = 0.0
	voice.stop(); bed.stop(); bed.volume_db = -10.0
	var cb := on_done
	on_done = Callable()
	if cb.is_valid(): cb.call()
	# the next view fades in from black, unless another scene has started
	if not active: set_process(true); _fade_in()

func _fade_in() -> void:
	while black > 0.0 and not active:
		await get_tree().process_frame
		black = maxf(0.0, black - get_process_delta_time() / FADE)
		veil.color.a = black
	if not active: visible = false
