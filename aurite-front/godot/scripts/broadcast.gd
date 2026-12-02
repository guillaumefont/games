extends Control
## News broadcasts and briefings (story overhaul phase 4). Each episode opens on a news segment (Meridian News, the
## Valley Wire, or in Campaign III the humans' broadcasts overheard through the aurite) and then a briefing by the
## campaign's commander. The words come from aurite-front/story/*.md through tools/story_av.py (scripts/story_data.gd).
##
## The faces are AI portraits (art/story/<who>.png, a blink frame beside each) animated live by PORTRAIT_SHADER:
## the jaw follows each line's mouth track (LIPS, 25 steps a second), the eyes blink, the head sways. The voices are
## pre-rendered Kokoro clips in res://voice/story/<key>.ogg. Live animation instead of video files keeps the app small.
##
## Tap: next line. Skip: ends the whole reel. Esc/Space: skip.

const StoryData := preload("res://scripts/story_data.gd")
const S3 := preload("res://scripts/story3d.gd")
const FPS := 25.0
const GAP := 0.45          # silence after each line
const FADE := 0.5
const CARD := 3.2          # the card between the news and the briefing
const IDENT := 3.6         # the station's ident before the news
const ESTAB := 2.8         # the briefing room before the first word
## Pauses after a line (believable cutscenes): inside a thought, between beats, after a line that should land.
const GAP_IN := 0.22
const GAP_BEAT := 0.7
const GAP_HOLD := 1.25
const GAP_DEAD := 2.6     # dead air: the pirate set goes silent (someone at the door, a line it is not allowed to read)

## Who has a face on screen, and how each programme looks.
const FACE := {"ROE": "roe", "QUILL": "quill", "DACE": "dace", "BRANN": "brann", "CANTOR": "cantor"}
const LOOK := {
	"meridian": {"bg": [Color("0b1830"), Color("1b3260")], "ink": Color("ebf2ff"), "acc": Color("d6b054"), "bar": Color("0a183a"),
		"name": "MERIDIAN", "sub": "NEWS", "tag": "MERIDIAN NEWS  ·  LIVE", "jam": 0.04, "tint": Color(1, 1, 1)},
	"wire": {"bg": [Color("1a120a"), Color("3a2412")], "ink": Color("f3e2c2"), "acc": Color("e0782e"), "bar": Color("2a1708"),
		"name": "VALLEY", "sub": "WIRE", "tag": "VALLEY WIRE  ·  PIRATE SIGNAL", "jam": 0.32, "tint": Color(1.05, 0.95, 0.82)},
	"overheard": {"bg": [Color("0c0714"), Color("1d1230")], "ink": Color("e4dcff"), "acc": Color("9f7cff"), "bar": Color("140c22"),
		"name": "", "sub": "", "tag": "OVERHEARD", "jam": 0.62, "tint": Color(0.86, 0.8, 1.1)},
	"dace": {"bg": [Color("0d151f"), Color("1c2c3c")], "ink": Color("e2ecf5"), "acc": Color("7fb6e6"), "bar": Color("0c1723"),
		"name": "DIRECTORATE", "sub": "COMMAND", "tag": "SECURE CHANNEL", "jam": 0.05, "tint": Color(0.95, 1.0, 1.05)},
	"brann": {"bg": [Color("170d07"), Color("33190b")], "ink": Color("f5dfc4"), "acc": Color("e8742c"), "bar": Color("200f06"),
		"name": "PACT", "sub": "FIELD RADIO", "tag": "FIELD RADIO", "jam": 0.18, "tint": Color(1.06, 0.96, 0.86)},
	"cantor": {"bg": [Color("08060f"), Color("1a1030")], "ink": Color("e8e0ff"), "acc": Color("b48cff"), "bar": Color("120a20"),
		"name": "", "sub": "", "tag": "THE SONG", "jam": 0.3, "tint": Color(0.9, 0.84, 1.12)},
}

const PORTRAIT_SHADER := """
shader_type canvas_item;
// One AI portrait made to speak: the jaw drops below the lip line with the voice, a dark mouth and the upper teeth show
// in the gap, the blink frame is mixed in over the eyes. Coordinates are pixels of the 512 portrait.
uniform sampler2D blink_tex : filter_linear;
uniform float open_px = 0.0;
uniform float blink = 0.0;
uniform vec2 mouth = vec2(256.0, 220.0);
uniform float mouth_w = 30.0;
uniform float jaw = 262.0;
uniform vec4 eyes = vec4(195.0, 138.0, 325.0, 166.0);
uniform vec3 inside = vec3(0.24, 0.11, 0.12);
uniform float edge = 0.1;      // fade into the set at the sides and the top
uniform float ghost = 0.0;     // overheard: the picture comes and goes
void fragment() {
	vec2 p = UV * 512.0;
	float d = open_px;
	float fx = clamp(1.0 - pow((p.x - mouth.x) / (mouth_w * 1.6), 2.0), 0.0, 1.0);
	float below = smoothstep(mouth.y - 3.0, mouth.y + 3.0, p.y);
	float fy = clamp((jaw + 18.0 - p.y) / (jaw + 18.0 - mouth.y), 0.0, 1.0);
	float dy = d * fx * below * fy;
	vec2 q = vec2(p.x, p.y - dy) / 512.0;
	vec4 c = texture(TEXTURE, q);
	vec2 ec = (eyes.xy + eyes.zw) * 0.5; vec2 er = (eyes.zw - eyes.xy) * 0.5;
	float em = 1.0 - smoothstep(0.75, 1.15, length((p - ec) / er));
	c.rgb = mix(c.rgb, texture(blink_tex, q).rgb, em * blink);
	if (d > 0.6) {
		vec2 mc = vec2(mouth.x, mouth.y + d * 0.5); vec2 mr = vec2(mouth_w * 0.8, max(1.0, d * 0.5));
		float mm = 1.0 - smoothstep(0.8, 1.05, length((p - mc) / mr));
		c.rgb = mix(c.rgb, inside, mm * 0.92);
		vec2 tc = vec2(mouth.x, mouth.y + 1.0); vec2 tr = vec2(mouth_w * 0.62, max(1.0, min(d, 8.0) * 0.3));
		float tm = (1.0 - smoothstep(0.8, 1.05, length((p - tc) / tr))) * step(tc.y, p.y);
		c.rgb = mix(c.rgb, vec3(0.85, 0.82, 0.78), tm * 0.6);
	}
	float a = smoothstep(0.0, edge, UV.x) * smoothstep(0.0, edge, 1.0 - UV.x) * smoothstep(0.0, edge * 0.8, UV.y);
	a *= 1.0 - ghost * (0.5 + 0.5 * sin(TIME * 2.3 + UV.y * 9.0)) * 0.6;
	COLOR = vec4(c.rgb, c.a * a);
}
"""

const CRT_SHADER := """
shader_type canvas_item;
// The screen the programme is watched on: scan lines, a little chroma split, grain, and jamming (tearing bands,
// rolling, snow) that grows with `jam`.
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float jam = 0.05;
uniform vec3 tint = vec3(1.0);
uniform float burst = 0.0;     // a moment of full static (a channel change)
float h(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h2(vec2 v) { return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	float row = floor(UV.y * 90.0);
	float tear = step(1.0 - jam * 0.09, h(row + floor(t * 9.0) * 7.0));
	uv.x += tear * (h(row * 3.1 + t) - 0.5) * 0.04 * jam;
	uv.x += sin(UV.y * 40.0 + t * 3.0) * 0.0012 * jam;
	float roll = fract(t * 0.21) ;
	float rb = smoothstep(0.0, 0.03, abs(UV.y - roll)) ;
	vec3 c;
	float sp = 0.0016 + jam * 0.004;
	c.r = texture(screen, uv + vec2(sp, 0.0)).r;
	c.g = texture(screen, uv).g;
	c.b = texture(screen, uv - vec2(sp, 0.0)).b;
	c *= tint;
	float sl = mod(FRAGCOORD.y, 3.0) < 1.0 ? 0.86 : 1.0;
	c *= sl;
	float n = h2(UV * vec2(431.0, 297.0) + fract(t * 17.0) * 91.0);
	float snow = clamp(jam * 0.35 + burst, 0.0, 1.0);
	c = mix(c, vec3(n), snow * (0.35 + 0.65 * burst));
	c += (n - 0.5) * 0.05;
	c *= mix(0.82, 1.0, rb * jam + (1.0 - jam));
	vec2 v = UV - 0.5;
	c *= 1.0 - dot(v, v) * 0.9;
	COLOR = vec4(c, 1.0);
}
"""

var main
var U
var active := false
var lines: Array = []        # [{who, say, key, look, head, ticker, src, map, seg}]
var li := -1
var lt := 0.0                # seconds into the current line
var line_len := 1.0
var gap := GAP             # the pause after this line
var beat := -1             # the current beat (one camera) of a formatted segment, see reel_of
var beat_t := 0.0          # seconds into it
var beat_len := 1.0        # its expected length
var shown := {}            # briefing map: what has been revealed so far ("land", "posts", "g1"..., "route") -> time
var cue: AudioStreamPlayer # idents and stings
var bed: AudioStreamPlayer # the news's music bed, the briefing room's tone
var bed_to := 0.0          # its target volume (linear), faded toward
var track := ""
var on_done: Callable
var leaving := false
var black := 1.0
var burst := 0.0
var look := "meridian"
var who := ""
var blink_t := 2.0
var blink_a := 0.0
var open_s := 0.0
var tick_x := 0.0
var t_all := 0.0

var tv: Control              # the programme (studio, panels, lower third), drawn by _draw_tv
var face: TextureRect
var face_mat: ShaderMaterial
var clip: VideoStreamPlayer  # the line's lip-synced clip (video/story/<key>.ogv) over the still portrait
var clip_mat: ShaderMaterial
var has_clip := false
var crt: ColorRect
var crt_mat: ShaderMaterial
var over: Control            # lower third and ticker, over the face
var sub_who: Label
var sub_line: Label
var skip_btn: Button
var veil: ColorRect
var voice: AudioStreamPlayer
var tex := {}
var drop_s := 0.0   # Campaign III: how far the overheard signal has dropped out (0 to 1)
var wait_f := -1    # while >= 0: the line's sound waits for this many frames drawn (a new set was just built), see _next
var fresh := false  # _next built a set or a person: its first frame may take a while to draw
## 3D story scenes (phase 1: the Meridian news): the studio and its anchor in their own world, and the battlefield
## cut-aways, which show the game's own view (main stages a fight on the episode's map, see main.stage_footage).
const SET3D := ["meridian", "wire", "overheard", "dace", "brann", "cantor"]
var stage: SubViewportContainer
var stage_vp: SubViewport
var stage_cam: Camera3D
var set3d := {}               # set id -> {"root", "set": set dict, "people": {id: person}, "who": person}
var cur_set := ""
var shot := ""                # "" (the portraits), "studio" or "field"
var cam_a := "mid"
var cam_b := "mid"
var plan: Array = [[0.0, ""]]  # this line's shots, see _plan
var away_i := 0               # cut-aways so far (each films from its own side)
var away_t := 0.0
var bg: ColorRect

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func build(ui) -> void:
	U = ui
	bg = ColorRect.new(); bg.color = Color.BLACK; bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	tv = Control.new(); tv.mouse_filter = Control.MOUSE_FILTER_IGNORE; tv.clip_contents = true; add_child(tv)
	tv.draw.connect(_draw_tv)
	stage = SubViewportContainer.new(); stage.stretch = true; stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.set_anchors_preset(Control.PRESET_FULL_RECT); stage.visible = false; tv.add_child(stage)
	stage_vp = SubViewport.new(); stage_vp.own_world_3d = true; stage_vp.msaa_3d = Viewport.MSAA_4X
	stage_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; stage.add_child(stage_vp)
	stage_cam = Camera3D.new(); stage_vp.add_child(stage_cam)
	face = TextureRect.new(); face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; face.stretch_mode = TextureRect.STRETCH_SCALE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_mat = ShaderMaterial.new(); face_mat.shader = Shader.new(); face_mat.shader.code = PORTRAIT_SHADER; face.material = face_mat
	tv.add_child(face)
	clip = VideoStreamPlayer.new(); clip.expand = true; clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.set_anchors_preset(Control.PRESET_FULL_RECT); clip.volume_db = -80.0
	clip_mat = ShaderMaterial.new(); clip_mat.shader = face_mat.shader; clip.material = clip_mat
	face.add_child(clip)
	over = Control.new(); over.mouse_filter = Control.MOUSE_FILTER_IGNORE; over.set_anchors_preset(Control.PRESET_FULL_RECT); tv.add_child(over)
	over.draw.connect(_draw_over)
	crt = ColorRect.new(); crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crt_mat = ShaderMaterial.new(); crt_mat.shader = Shader.new(); crt_mat.shader.code = CRT_SHADER; crt.material = crt_mat
	add_child(crt)
	sub_who = U.lbl("", U.f_wide, 15, Color("d9a441")); sub_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; add_child(sub_who)
	sub_line = U.lbl("", U.f_body6, 25, Color("d8cba3")); sub_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(sub_line)
	skip_btn = U.mkbtn("Skip  ››", skip, 96, 36, 13); add_child(skip_btn)
	veil = ColorRect.new(); veil.color = Color.BLACK; veil.set_anchors_preset(Control.PRESET_FULL_RECT); veil.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(veil)
	voice = AudioStreamPlayer.new(); voice.bus = "Voice"; voice.volume_db = -4.0; add_child(voice)
	cue = AudioStreamPlayer.new(); cue.bus = "Voice"; cue.volume_db = -6.0; add_child(cue)
	bed = AudioStreamPlayer.new(); bed.bus = "Voice"; bed.volume_db = -80.0; add_child(bed)
	resized.connect(_layout)

# ---------------- data ----------------
static func episode(id: String) -> Dictionary:
	for c in StoryData.SCRIPT.get("camps", []):
		for e in c.eps:
			if e.id == id: return e
	return {}

func has_ep(id: String) -> bool:
	return not episode(id).is_empty()

static func speaker(w: String) -> String:
	return StoryData.SCRIPT.get("names", {}).get(w, w.capitalize())

## The lines of an episode's segments of these kinds ("news", "brief"), each with how it is shown.
static func reel_of(ep_id: String, kinds: Array) -> Array:
	var e := episode(ep_id)
	var out: Array = []
	var camp3: bool = ep_id.begins_with("III-")
	for s in e.get("segs", []):
		if not kinds.has(s.kind): continue
		for ln in s.lines:
			var l: Dictionary = ln.duplicate()
			l.seg = s.kind; l.head = s.get("headline", ""); l.ticker = s.get("ticker", []); l.src = s.get("src", ""); l.map = s.get("map", "")
			l.title = e.get("title", ""); l.place = e.get("place", ""); l.ep = ep_id
			l.decay = clampf((int(ep_id.get_slice("-", 1)) - 1) / 7.0, 0.0, 1.0) if camp3 else 0.0
			if s.kind == "news":
				# Campaign II's street voices call in to the Wire, and are shown in its look
				l.look = "overheard" if camp3 else ("meridian" if l.who in ["ROE", "MARR"] else ("wire" if l.who == "QUILL" or ep_id.begins_with("II-") else "overheard"))
				# when the Wire cuts into Meridian, its own banner replaces Meridian's headline
				if l.look == "wire" and s.has("wire"): l.head = s.wire
			else:
				l.look = {"DACE": "dace", "BRANN": "brann", "CANTOR": "cantor"}.get(l.who, "dace" if ep_id.begins_with("I-") else ("brann" if ep_id.begins_with("II-") else "cantor"))
			# the news ends, plainly, before the briefing begins: a card between them (Guillaume 2026-11-30: the
			# two must not run into each other)
			if out.size() and out[-1].seg != l.seg and not out[-1].get("card", false):
				var cd := l.duplicate(); cd.card = true; cd.who = ""; cd.say = ""; cd.key = ""; cd.from = out[-1].look
				cd.outro = out[-1].get("fmt", false)
				out.append(cd)
			_format(out, l, s, e)
			out.append(l)
		# the briefing ends on the operation's objectives, held until the player taps
		if s.kind == "brief" and out.size() and out[-1].get("fmt", false):
			var gl: Dictionary = {}
			for g in e.get("segs", []):
				if g.kind == "goals": gl = g
			if gl.size():
				var oc: Dictionary = out[-1].duplicate(); oc.erase("hold"); oc.erase("beat"); oc.erase("show")
				oc.goals = gl.get("notes", []); oc.who = ""; oc.say = ""; oc.key = ""; oc.first = false
				out.append(oc)
	return out

## The broadcast conventions (believable cutscenes, 2026-12-01), for segments written for them (a news with an edition
## or a clock, a briefing with a room): the news opens on its station's ident, the briefing on its room; each speaker's
## first line carries their name, and lines are grouped into beats (a beat holds one camera; a new one starts on a
## "beat" tag, a new speaker, or a cut between the studio and the battlefield).
static func _format(out: Array, l: Dictionary, s: Dictionary, e: Dictionary) -> void:
	var fmt: bool = (s.kind == "news" and (s.has("edition") or s.has("clock"))) or (s.kind == "brief" and (s.has("room") or s.has("op")))
	if not fmt: return
	l.fmt = true; l.edition = s.get("edition", ""); l.clock = s.get("clock", ""); l.room = s.get("room", ""); l.op = s.get("op", "")
	var prev: Dictionary = out[-1] if out.size() else {}
	var opening: bool = prev.is_empty() or prev.seg != l.seg or prev.get("card", false)
	# a cold open (quality pass, 2026-12-02): the news starts on the field report, and its ident comes after
	var cold_end: bool = s.kind == "news" and not l.get("cold", false) and not prev.is_empty() and prev.get("cold", false) and prev.seg == l.seg
	if opening and s.kind == "news" and l.get("cold", false): opening = false
	elif cold_end: opening = true
	if opening:
		# the ident (news) or the room (briefing) before the first word
		var pre := l.duplicate(); pre.who = ""; pre.say = ""; pre.key = ""; pre.beat_i = 0; pre.first = false
		if s.kind == "news": pre.ident = true
		else: pre.estab = true
		out.append(pre); prev = pre
	elif s.kind == "news" and prev.get("look", "") != l.look and l.look == "wire" and prev.get("look", "") == "meridian":
		# the Valley Wire cuts into Meridian's signal: its own ident, mid-programme
		var cut := l.duplicate(); cut.who = ""; cut.say = ""; cut.key = ""; cut.first = false; cut.ident = true
		cut.edition = "CUTTING IN"; cut.clock = ""; cut.beat_i = int(prev.get("beat_i", 0)) + 1
		out.append(cut); prev = cut
	var seen := {}
	for q in out:
		if q.get("seg", "") == l.seg and q.get("fmt", false) and q.get("who", "") != "": seen[q.who] = true
	l.first = not seen.has(l.who)
	var shot_of := func(x: Dictionary) -> String: return "field" if x.get("field", false) else ("map" if x.get("show", "") != "" else "studio")
	var new_beat: bool = opening or l.get("beat", false) or prev.get("who", "") != l.who or shot_of.call(prev) != shot_of.call(l)
	l.beat_i = int(prev.get("beat_i", 0)) + (1 if new_beat else 0)

# ---------------- playing ----------------
## Plays an episode's news and briefing (or the given kinds), then calls done.
func play(ep_id: String, done: Callable, kinds := ["news", "brief"]) -> void:
	lines = reel_of(ep_id, kinds)
	on_done = done
	if lines.is_empty() or (main and main.headless): done.call(); return
	active = true; leaving = false; visible = true; mouse_filter = Control.MOUSE_FILTER_STOP
	black = 1.0; li = -1; t_all = 0.0; wait_f = -1; tick_x = 0.0; look = ""; beat = -1; shown = {}; bed_to = 0.0
	skip_btn.visible = true
	_next()
	_layout()

## Skip ends the news and briefing, and before a mission the intro scene after them too (main.skip_intro).
func skip() -> void:
	if active and not leaving:
		leaving = true; voice.stop(); clip.stop(); cue.stop(); bed_to = 0.0
		if main: main.skip_intro()

func _gui_input(ev: InputEvent) -> void:
	if not active or leaving: return
	if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
		_next(); accept_event()

func _input(ev: InputEvent) -> void:
	if not active or leaving: return
	if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_ESCAPE or ev.keycode == KEY_SPACE):
		skip(); get_viewport().set_input_as_handled()

func _res(path: String) -> Resource:
	if not tex.has(path): tex[path] = load(path) if ResourceLoader.exists(path) else null
	return tex[path]

func _tex(path: String) -> Texture2D:
	return _res(path) as Texture2D

func _next() -> void:
	li += 1; lt = 0.0
	if li >= lines.size(): leaving = true; voice.stop(); bed_to = 0.0; return
	var l: Dictionary = lines[li]
	clip.stop(); has_clip = false; clip.visible = false
	if l.get("show", "") != "":
		for w in str(l.show).split(" ", false): shown[w] = t_all
	if l.look != look or l.who != who:
		if look != "" and (l.look != look or l.seg == "news"): burst = 1.0 if l.look != look else 0.45
		look = l.look; who = l.who
		var f: String = FACE.get(who, "")
		var t := _tex("res://art/story/%s.png" % f) if f != "" else null
		face.visible = t != null
		if t:
			face.texture = t
			face_mat.set_shader_parameter("blink_tex", _tex("res://art/story/%s_blink.png" % f))
			var fc: Dictionary = StoryData.FACES.get(f, {})
			if fc.size():
				face_mat.set_shader_parameter("mouth", Vector2(fc.mouth[0], fc.mouth[1]))
				face_mat.set_shader_parameter("mouth_w", float(fc.mouth_w)); face_mat.set_shader_parameter("jaw", float(fc.jaw))
				face_mat.set_shader_parameter("eyes", Vector4(fc.eyes[0], fc.eyes[1], fc.eyes[2], fc.eyes[3]))
		face_mat.set_shader_parameter("ghost", 1.0 if look == "overheard" else 0.0)
		clip_mat.set_shader_parameter("ghost", 1.0 if look == "overheard" else 0.0)
		var L: Dictionary = LOOK[look]
		crt_mat.set_shader_parameter("jam", L.jam); crt_mat.set_shader_parameter("tint", Vector3(L.tint.r, L.tint.g, L.tint.b))
		_layout()
	if l.get("fmt", false) and int(l.get("beat_i", 0)) != beat:
		beat = int(l.beat_i); beat_t = 0.0; beat_len = 0.0
		var j := li
		while j < lines.size() and lines[j].get("fmt", false) and int(lines[j].get("beat_i", -1)) == beat:
			var q: Dictionary = lines[j]
			var ql := IDENT if q.get("ident", false) else (ESTAB if q.get("estab", false) else float(StoryData.LIPS.get(q.key, {}).get("len", 2.0)))
			beat_len += ql + _gap_after(j); j += 1
		_beat_cams(l)
	_pick_shot(l)
	var lp: Dictionary = StoryData.LIPS.get(l.key, {})
	track = lp.get("o", ""); line_len = float(lp.get("len", maxf(1.6, l.say.length() * 0.07)))
	if l.get("card", false): line_len = CARD
	if l.get("ident", false): line_len = IDENT
	if l.get("estab", false): line_len = ESTAB
	if l.has("goals"): line_len = 5.0 if _auto() else INF   # the objectives wait for a tap
	gap = _gap_after(li)
	voice.stop()
	# the programme's first line, and any line that just built a set or a person, wait for their picture to be drawn
	# before they make a sound (on a phone that first frame can take seconds; the sound used to run on over it)
	if li == 0 or fresh: wait_f = Engine.get_frames_drawn() + 2
	else: _start_line()
	fresh = false
	sub_who.text = speaker(l.who).to_upper() if l.who != "" else ""; sub_line.text = l.say
	tv.queue_redraw(); over.queue_redraw()

## The line's sound and moving picture: its sting and bed, the voice, the lip-synced clip.
func _start_line() -> void:
	wait_f = -1
	if leaving or li < 0 or li >= lines.size(): return
	var l: Dictionary = lines[li]
	_sound(l)
	var st := _res("res://voice/story/%s.ogg" % l.key) as AudioStream if l.key != "" else null
	voice.stop()
	if st and not (main and main.A.muted): voice.stream = st; voice.play()
	# the lip-synced clip when there is one (its own blinks and sway); the live-animated portrait otherwise
	var vs := _res("res://video/story/%s.ogv" % l.key) as VideoStream if face.visible else null
	clip.stop(); has_clip = vs != null
	if has_clip: clip.stream = vs; clip.play()
	clip.visible = has_clip

## The pause after line j: short inside a thought, longer before a new beat, long after a line marked "hold".
func _gap_after(j: int) -> float:
	var l: Dictionary = lines[j]
	if not l.get("fmt", false): return GAP
	if l.get("ident", false) or l.get("estab", false) or l.has("goals"): return 0.0
	if l.get("dead", false): return GAP_DEAD
	if l.get("hold", false): return GAP_HOLD
	if j + 1 >= lines.size() or lines[j + 1].get("card", false): return GAP_BEAT
	return GAP_BEAT if int(lines[j + 1].get("beat_i", 0)) != int(l.get("beat_i", 0)) else GAP_IN

## Recording or testing: nothing waits for a tap.
func _auto() -> bool:
	return OS.get_environment("AF_SHOT") != "" or (main != null and main.headless)

func _stream(n: String) -> AudioStream:
	return _res("res://sfx/story/%s.ogg" % n) as AudioStream

## The programme's sound under the words: the ident's sting, the news's bed, the room's tone; the outro sting on the
## card that ends a formatted news.
func _sound(l: Dictionary) -> void:
	var muted: bool = main != null and main.A.muted
	var sting := ""
	if l.get("ident", false): sting = l.look + "_ident"
	elif l.get("card", false) and l.get("outro", false): sting = str(l.get("from", "")) + "_outro"
	var st := _stream(sting) if sting != "" else null
	if st and not muted: cue.stream = st; cue.play()
	var want := ""
	if l.get("fmt", false) and not l.get("card", false):
		want = (l.look + "_bed") if l.seg == "news" else (l.look + "_room")
	var bs := _stream(want) if want != "" else null
	if bs == null: bed_to = 0.0; return
	if bed.stream != bs:
		if bs is AudioStreamOggVorbis: (bs as AudioStreamOggVorbis).loop = true
		bed.stream = bs; bed.volume_db = -40.0
		if not muted: bed.play()
	# the bed comes in under the anchor once the ident has played; the room is there from the first frame
	bed_to = 0.0 if l.get("ident", false) else (0.75 if l.seg == "news" else 1.0)

## Which shots this line holds, as [[from (fraction of the line), shot], ...]. A segment opens and closes on its
## speaker; between, news cuts to the fight staged on the episode's map ("field") and briefings to the tactical map
## ("map"), with the speaker again after every two cut-aways. Short segments cut inside their lines.
func _plan(j: int, n: int, away: String) -> Array:
	if away == "": return [[0.0, "studio"]]
	if n == 1: return [[0.0, "studio"], [0.35, away], [0.78, "studio"]]
	if j == 0: return [[0.0, "studio"], [0.5, away]] if n == 2 else [[0.0, "studio"]]
	if j == n - 1: return [[0.0, away], [0.55, "studio"]] if n == 2 else [[0.0, "studio"]]
	return [[0.0, "studio" if (j - 1) % 3 == 2 else away]]

func _pick_shot(l: Dictionary) -> void:
	plan = [[0.0, ""]]
	if l.get("card", false):
		plan = [[0.0, "card"]]
		_set_shot("card")
		face.visible = false; clip.visible = false
		return
	if l.get("ident", false):
		plan = [[0.0, "ident"]]; _set_shot("ident"); face.visible = false; clip.visible = false
		return
	if SET3D.has(look) and l.get("fmt", false):
		cur_set = S3.set_for(look, l.who)
		_build_set(cur_set)
		var staged: bool = main != null and not main.footage.is_empty()
		var sh := "studio"
		if staged and l.get("field", false): sh = "field"
		if staged and (l.get("show", "") != "" or l.has("goals")): sh = "map"
		plan = [[0.0, sh]]
		for k in set3d: set3d[k].root.visible = k == cur_set
		_who3d(l.who if l.who != "" else _seg_speaker(li))
		face.visible = false; clip.visible = false
		_set_shot(sh)
		return
	if SET3D.has(look):
		cur_set = S3.set_for(look, l.who)
		_build_set(cur_set)
		var i0 := li; while i0 > 0 and lines[i0 - 1].look == look and not lines[i0 - 1].get("card", false): i0 -= 1
		var i1 := li; while i1 < lines.size() - 1 and lines[i1 + 1].look == look and not lines[i1 + 1].get("card", false): i1 += 1
		var j := li - i0; var n := i1 - i0 + 1
		var staged: bool = main != null and not main.footage.is_empty()
		plan = _plan(j, n, ("field" if l.seg == "news" else "map") if staged else "")
		cam_a = "wide" if j == 0 else ("close" if j % 2 == 0 and j < n - 1 else "mid")
		cam_b = "mid" if j == 0 else cam_a
		for k in set3d: set3d[k].root.visible = k == cur_set
		_who3d(l.who)
		face.visible = false; clip.visible = false
	_set_shot(plan[0][1])

## Who speaks in the segment around line j (the room before the first word shows its speaker already seated).
func _seg_speaker(j: int) -> String:
	for k in range(j, lines.size()):
		if lines[k].seg != lines[j].seg: break
		if lines[k].who != "": return lines[k].who
	return ""

## A new beat's camera, from cam_a moving to cam_b over the beat: the room opens wide, the first words come in at mid,
## then the beats alternate close and mid; the last beat (the sign-off, the dismissal) pulls back.
func _beat_cams(l: Dictionary) -> void:
	var last := true
	for k in range(li + 1, lines.size()):
		if lines[k].seg != l.seg or lines[k].get("card", false): break
		if lines[k].get("who", "") != "" and not lines[k].get("field", false) and lines[k].get("show", "") == "": last = false; break
	if l.get("estab", false): cam_a = "wide"; cam_b = "wide"
	elif beat <= 1: cam_a = "wide"; cam_b = "mid"
	elif last: cam_a = "mid"; cam_b = "wide"
	else:
		# the middle beats: an angle picked per episode and beat (seeded, so a replay cuts the same way), never the
		# one just used; grave beats go low or tight, the rest mix close, mid and the three-quarter side
		var grave: bool = l.get("hold", false) or l.get("dead", false) or l.get("who", "") == "CANTOR"
		var pool: Array = ["low", "tight", "close"] if grave else ["close", "mid", "side", "close", "low"]
		var h := hash(str(l.get("key", "")) + ":" + str(beat))   # the line key names the episode
		var pick: String = pool[absi(h) % pool.size()]
		if pick == cam_a: pick = pool[(absi(h) + 1) % pool.size()]
		if pick == cam_a: pick = "mid" if cam_a != "mid" else "close"
		cam_a = pick
		# a slow move toward the next angle in, never a jump: side drifts to close, low rises to mid
		cam_b = {"side": "close", "low": "mid", "tight": "tight", "close": "close", "mid": "close"}.get(pick, pick)

func _set_shot(to: String) -> void:
	if to == shot: return
	if shot != "" and to != "": burst = maxf(burst, 0.35)
	if to == "field" or to == "map": away_i += 1; away_t = 0.0
	shot = to
	stage.visible = shot == "studio"
	stage_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shot == "studio" else SubViewport.UPDATE_DISABLED
	face.visible = face.visible and shot == ""
	clip.visible = clip.visible and shot == ""
	bg.visible = not _away()
	tv.queue_redraw(); queue_redraw()

func _away() -> bool:
	return shot == "field" or shot == "map"

## The programme's set (built once) and its people, built as they first speak.
func _build_set(k: String) -> void:
	if set3d.has(k): return
	var st: Dictionary = S3.set_of(k)
	var w := Node3D.new(); w.add_child(st.root); S3.lights(w, st.get("key", Color("fff1dc")), st.get("rim", Color("6ea8ff")), st.get("env", {}))
	stage_vp.add_child(w); fresh = true
	set3d[k] = {"root": w, "set": st, "people": {}, "who": {}}

func _who3d(w: String) -> void:
	var S: Dictionary = set3d[cur_set]
	var id := S3.person_id(w)
	if not S.people.has(id):
		var p := S3.person(id)
		S.root.add_child(p.root); fresh = true
		p.root.position = S.set.anchor; p.root.scale = Vector3.ONE * float(S.set.scale)
		S.people[id] = p
	for k in S.people: S.people[k].root.visible = k == id
	S.who = S.people[id]

## Black around the programme while the game's own view shows through it (battlefield and map shots).
func _draw() -> void:
	if not _away() or tv == null: return
	var r := Rect2(tv.position, tv.size)
	draw_rect(Rect2(0, 0, size.x, r.position.y), Color.BLACK); draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), Color.BLACK)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), Color.BLACK); draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), Color.BLACK)

func _tick3d(dt: float) -> void:
	if shot == "" or shot == "card" or shot == "ident": return
	var fmt: bool = _line().get("fmt", false)
	var f := lt / maxf(0.5, line_len)
	var want: String = plan[0][1]
	for pk in plan:
		if f >= pk[0]: want = pk[1]
	_set_shot(want)
	away_t += dt
	# formatted news: the battlefield report cuts to a new angle every few seconds, as real footage does
	if fmt and shot == "field" and away_t > 2.7: away_i += 1; away_t = 0.0; burst = maxf(burst, 0.2)
	if shot == "field" and main: main.footage_cam(away_i, away_t, dt)
	if shot == "map" and main: main.map_cam(away_i, away_t, dt)
	if not set3d.has(cur_set): return
	var S: Dictionary = set3d[cur_set]
	# Campaign III hears the humans through the crystal: the picture flickers and drifts
	if look == "overheard":
		var fl := 0.86 + 0.12 * sin(t_all * 23.0) * sin(t_all * 3.1) + (0.14 if randf() < 0.04 else 0.0)
		stage.modulate = Color(0.9, 0.88, 1.08, clampf(fl, 0.4, 1.0))
	else: stage.modulate = Color.WHITE
	if shot == "studio": S3.face_camera(S.who, stage_cam.global_position, dt)   # they talk to us, into the lens
	S.who.mood = _mood(_line())
	S3.animate(S.who, open_s, clampf(blink_a * 1.6, 0.0, 1.0), t_all, lt < line_len)
	if shot != "studio": return
	var A: Array = S.set.cams[cam_a]; var B: Array = S.set.cams[cam_b]
	var k := smoothstep(0.0, 1.0, clampf((beat_t / maxf(1.0, beat_len)) if fmt else (lt / maxf(1.0, line_len)), 0.0, 1.0))
	var tgt: Vector3 = (A[1] as Vector3).lerp(B[1], k)
	var eye: Vector3 = (A[0] as Vector3).lerp(B[0], k)
	eye = eye.lerp(tgt, 0.06 * k)   # a slow push in
	stage_cam.position = eye; stage_cam.look_at(tgt); stage_cam.fov = lerpf(A[2], B[2], k); stage_cam.current = true

## How a speaker's face reads the line: grave (held, dead air, or a CANTOR line), ask (a question), warm (a sign-off).
func _mood(l: Dictionary) -> String:
	if l.is_empty(): return ""
	var say: String = l.get("say", "")
	if l.get("end", false): return "warm" if look != "overheard" else ""
	if l.get("hold", false) or l.get("dead", false) or l.get("who", "") == "CANTOR": return "grave"
	if say.ends_with("?"): return "ask"
	return ""

func _process(dt: float) -> void:
	if not active: return
	dt = minf(dt, 0.1)   # a long frame (a set built) never skips a line
	if wait_f >= 0:
		if Engine.get_frames_drawn() < wait_f: dt = 0.0   # held, silent, until the new picture is out
		else:
			_start_line()
			if main: main.scene_shown()
	t_all += dt
	if leaving:
		black = minf(1.0, black + dt / FADE)
		if black >= 1.0: _finish(); return
	else:
		black = maxf(0.0, black - dt / FADE)
		var lt0 := lt
		lt += dt
		beat_t += dt
		# the Wire's dead air: a knock at Quill's door, half a second into the silence
		var dl: Dictionary = lines[li] if li >= 0 and li < lines.size() else {}
		if dl.get("dead", false) and look == "wire" and lt0 < line_len + 0.5 and lt >= line_len + 0.5 and not (main and main.A.muted):
			var kn := _stream("wire_knock")
			if kn: cue.stream = kn; cue.play()
		if lt >= line_len + gap: _next()
	# Campaign III: the signal drops out under the voice
	var drop := _dropout()
	drop_s = lerpf(drop_s, drop, minf(1.0, dt * 30.0))
	voice.volume_db = lerpf(-4.0, -30.0, drop_s)
	# mouth: the line's track at the voice's position (or the clock when muted)
	var pos := voice.get_playback_position() if voice.playing else lt
	var k := int(pos * FPS)
	var o := 0.0
	if lt < line_len and k < track.length(): o = float(track.unicode_at(k) - 48) / 9.0
	open_s = lerpf(open_s, o, minf(1.0, dt * 22.0))
	if has_clip and not clip.is_playing(): has_clip = false; clip.visible = false   # back to the still between lines
	face.self_modulate.a = 0.0 if has_clip else 1.0
	face_mat.set_shader_parameter("open_px", 0.0 if has_clip else open_s * 15.0)
	blink_t -= dt
	if blink_t <= 0.0: blink_a = 1.0; blink_t = randf_range(2.4, 4.8)
	blink_a = maxf(0.0, blink_a - dt * 7.0)
	face_mat.set_shader_parameter("blink", clampf(blink_a * 1.6, 0.0, 1.0))
	# the head sways and breathes; a little nod on loud syllables
	var ang := 0.8 * sin(t_all * 0.9) + 0.4 * sin(t_all * 2.3)
	face.pivot_offset = Vector2(face.size.x * 0.5, face.size.y * 0.8)
	var clips := ResourceLoader.exists("res://video/story/%s.ogv" % _line().get("key", ""))
	if clips: ang = 0.0   # clips sway on their own and start and end still
	face.rotation = deg_to_rad(ang); face.scale = Vector2.ONE * (1.0 if clips else 1.0 + 0.006 * sin(t_all * 0.6) + open_s * 0.004)
	var bv := db_to_linear(bed.volume_db) if bed.playing else 0.0
	bv = move_toward(bv, bed_to * (1.0 - black), dt * 0.8)
	if bed.playing:
		bed.volume_db = linear_to_db(maxf(bv, 0.0001))
		if bv <= 0.0001 and bed_to == 0.0: bed.stop(); bed.stream = null
	burst = maxf(0.0, burst - dt * 2.5)
	crt_mat.set_shader_parameter("burst", burst)
	tick_x += dt * 60.0
	_tick3d(dt)
	over.queue_redraw()
	veil.color.a = black
	sub_who.modulate.a = 1.0 - black; sub_line.modulate.a = 1.0 - black

func _finish() -> void:
	active = false; leaving = false; visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	voice.stop(); clip.stop(); cue.stop(); bed.stop(); bed.stream = null
	shot = ""; stage.visible = false; stage_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; bg.visible = true; away_i = 0
	var cb := on_done; on_done = Callable()
	if cb.is_valid(): cb.call()

# ---------------- layout and drawing ----------------
func _layout() -> void:
	var w := size.x; var h := size.y
	if w <= 0: return
	var l: float = (U.ins_l if U else 0.0) + 16.0; var r: float = (U.ins_r if U else 0.0) + 16.0
	var sub_h := clampf(h * 0.19, 72.0, 130.0)
	var avail := Vector2(w - l - r, h - sub_h - 18.0)
	var tw := minf(avail.x, avail.y * 16.0 / 9.0); var th := tw * 9.0 / 16.0
	tv.position = Vector2(l + (avail.x - tw) * 0.5, 10.0 + (avail.y - th) * 0.5); tv.size = Vector2(tw, th)
	crt.position = tv.position; crt.size = tv.size
	var fs := th * 0.93
	if look in ["meridian", "wire", "overheard"]:
		face.position = Vector2(tw * 0.06, th - fs); face.size = Vector2(fs, fs)
	else:
		face.position = Vector2(tw * 0.03, th * 0.1); face.size = Vector2(th * 0.8, th * 0.8)
	face_mat.set_shader_parameter("edge", 0.1)
	sub_who.position = Vector2(l, h - sub_h); sub_who.size = Vector2(w - l - r, 18)
	sub_line.position = Vector2(l, h - sub_h + 20); sub_line.size = Vector2(w - l - r, sub_h - 24)
	skip_btn.position = Vector2(w - r - skip_btn.size.x, 10)
	tv.queue_redraw(); over.queue_redraw(); queue_redraw()

func _L() -> Dictionary:
	return LOOK.get(look, LOOK.meridian)

func _line() -> Dictionary:
	return lines[li] if li >= 0 and li < lines.size() else {}

func _draw_tv() -> void:
	var L := _L(); var s := tv.size
	if shot != "": return
	# backdrop: a vertical gradient
	var n := 24
	for i in n:
		var c: Color = L.bg[0].lerp(L.bg[1], float(i) / n)
		tv.draw_rect(Rect2(0, s.y * i / n, s.x, s.y / n + 1), c)
	var ln := _line()
	if look in ["meridian", "wire"]:
		# the station panel on the right
		var p := Rect2(s.x * 0.62, s.y * 0.13, s.x * 0.33, s.y * 0.42)
		tv.draw_rect(p, L.bar.lightened(0.04)); tv.draw_rect(p, L.acc.darkened(0.2), false, 2.0)
		_txt(tv, U.f_title, L.name, p.position + Vector2(0, p.size.y * 0.42), p.size.x, s.y * 0.085, L.ink)
		_txt(tv, U.f_wide, L.sub, p.position + Vector2(0, p.size.y * 0.62), p.size.x, s.y * 0.05, L.acc)
		tv.draw_line(p.position + Vector2(p.size.x * 0.12, p.size.y * 0.72), p.position + Vector2(p.size.x * 0.88, p.size.y * 0.72), L.acc, 2.0)
		_txt(tv, U.f_wide, ln.get("place", "").to_upper(), p.position + Vector2(0, p.size.y * 0.86), p.size.x, s.y * 0.026, L.ink.darkened(0.25))
	elif look == "overheard":
		_txt(tv, U.f_wide, "SIGNAL THROUGH THE CRYSTAL", Vector2(s.x * 0.55, s.y * 0.2), s.x * 0.42, s.y * 0.03, L.acc)
		_txt(tv, U.f_body6, ln.get("src", ""), Vector2(s.x * 0.55, s.y * 0.27), s.x * 0.42, s.y * 0.03, L.ink.darkened(0.3))
	else:
		# briefing: the commander's channel on the left, the tactical map on the right
		var m := Rect2(s.x * 0.44, s.y * 0.1, s.x * 0.53, s.y * 0.8)
		tv.draw_rect(m, L.bar)
		var g := 12
		for i in g + 1:
			var x := m.position.x + m.size.x * i / g; var y := m.position.y + m.size.y * i / g
			tv.draw_line(Vector2(x, m.position.y), Vector2(x, m.end.y), Color(L.acc, 0.12), 1.0)
			tv.draw_line(Vector2(m.position.x, y), Vector2(m.end.x, y), Color(L.acc, 0.12), 1.0)
		_terrain(m, L, ln)
		tv.draw_rect(m, Color(L.acc, 0.6), false, 2.0)
		_txt(tv, U.f_wide, ("MAP  ·  " + ln.get("map", "")).to_upper(), m.position + Vector2(10, -8), m.size.x, s.y * 0.028, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(tv, U.f_wide, L.tag, Vector2(s.x * 0.03, s.y * 0.075), s.x * 0.4, s.y * 0.028, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(tv, U.f_title, ln.get("title", "").to_upper(), Vector2(s.x * 0.03, s.y * 0.97), s.x * 0.4, s.y * 0.05, L.ink, HORIZONTAL_ALIGNMENT_LEFT)

## A made-up relief for the map panel, steady for an episode: contour blobs and a few marks that ping.
func _terrain(m: Rect2, L: Dictionary, ln: Dictionary) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(ln.get("ep", ""))
	for i in 7:
		var c := m.position + Vector2(rng.randf_range(0.15, 0.85) * m.size.x, rng.randf_range(0.2, 0.8) * m.size.y)
		var r0 := rng.randf_range(0.06, 0.16) * m.size.y
		for k in 4:
			var pts := PackedVector2Array()
			var rr := r0 * (1.0 - k * 0.22)
			for a in 25:
				var t := TAU * a / 24.0
				pts.append(c + Vector2(cos(t), sin(t) * 0.75) * rr * (1.0 + 0.18 * sin(t * 3.0 + i)))
			tv.draw_polyline(pts, Color(L.acc, 0.22 + k * 0.08), 1.0)
	for i in 3:
		var p := m.position + Vector2(rng.randf_range(0.1, 0.9) * m.size.x, rng.randf_range(0.15, 0.85) * m.size.y)
		var ph := fmod(t_all * 0.8 + i * 0.33, 1.0)
		tv.draw_arc(p, 4.0 + ph * 22.0, 0, TAU, 24, Color(L.acc, 1.0 - ph), 2.0)
		tv.draw_circle(p, 4.0, L.acc)

func _draw_over() -> void:
	var L := _L(); var s := over.size; var ln := _line()
	if shot == "card":
		_draw_card(s, ln)
		return
	if shot == "ident":
		_draw_ident(s, ln)
		return
	if look in ["dace", "brann", "cantor"] and shot != "":
		_draw_brief3d(L, s, ln)
		return
	if look in ["dace", "brann", "cantor"]:
		# a sweep across the map panel
		var m := Rect2(s.x * 0.44, s.y * 0.1, s.x * 0.53, s.y * 0.8)
		var x := m.position.x + fmod(t_all * 0.18, 1.0) * m.size.x
		over.draw_rect(Rect2(x - 30, m.position.y, 30, m.size.y), Color(L.acc, 0.06))
		over.draw_line(Vector2(x, m.position.y), Vector2(x, m.end.y), Color(L.acc, 0.5), 2.0)
		return
	if look == "overheard" and drop_s > 0.05:
		for i in 40:
			var y := absf(fmod(sin(i * 7.31 + floor(t_all * 30.0) * 19.7) * 9137.13, 1.0)) * s.y
			over.draw_rect(Rect2(0, y, s.x, 2.0 + 6.0 * absf(sin(i * 1.7))), Color(L.ink, 0.25 * drop_s))
		over.draw_rect(Rect2(Vector2.ZERO, s), Color(L.bg[0], 0.55 * drop_s))
		_txt(over, U.f_wide, "SIGNAL LOST", Vector2(0, s.y * 0.5), s.x, s.y * 0.035, Color(L.acc, drop_s))
	if look == "overheard" and shot != "":
		_txt(over, U.f_wide, "OVERHEARD  ·  SIGNAL THROUGH THE CRYSTAL", Vector2(s.x * 0.035, s.y * 0.085), s.x * 0.7, s.y * 0.03, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(over, U.f_body6, ln.get("src", ""), Vector2(s.x * 0.035, s.y * 0.13), s.x * 0.7, s.y * 0.028, L.ink.darkened(0.2), HORIZONTAL_ALIGNMENT_LEFT)
		var wy := s.y * 0.9; var wp := PackedVector2Array()
		for i in 96:
			var a := open_s * s.y * 0.05 * sin(i * 0.9 + t_all * 30.0) * (0.4 + 0.6 * sin(i * 0.31 + t_all * 3.0))
			wp.append(Vector2(s.x * (0.05 + 0.9 * i / 95.0), wy + a))
		over.draw_polyline(wp, Color(L.acc, 0.85), 2.0)
		return
	if look == "overheard":
		# a waveform of the voice
		var mid := s.y * 0.62; var pts := PackedVector2Array()
		for i in 64:
			var a := open_s * s.y * 0.08 * sin(i * 0.9 + t_all * 30.0) * (0.4 + 0.6 * sin(i * 0.31 + t_all * 3.0))
			pts.append(Vector2(s.x * (0.55 + 0.4 * i / 63.0), mid + a))
		over.draw_polyline(pts, Color(L.acc, 0.85), 2.0)
		return
	if shot == "field":
		_txt(over, U.f_wide, "LIVE  ·  " + str(ln.get("place", "")).get_slice(",", 0).to_upper(), Vector2(s.x * 0.035, s.y * 0.085), s.x * 0.5, s.y * 0.032, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	if shot == "field" and ln.get("fmt", false) and ln.who != "" and ln.who != "ROE":
		_draw_radio(s, L, ln)
	# lower third: the speaker's name on their first line (formatted news), the headline after
	var y := s.y * 0.75; var hh := s.y * 0.115
	over.draw_rect(Rect2(0, y, s.x, hh), Color(L.bar, 0.94))
	over.draw_rect(Rect2(0, y, s.x * 0.012, hh), L.acc)
	var tag_w := s.x * 0.22
	over.draw_rect(Rect2(s.x * 0.03, y - s.y * 0.04, tag_w, s.y * 0.04), Color("b41e24") if look == "meridian" else L.acc.darkened(0.3))
	_txt(over, U.f_wide, L.tag, Vector2(s.x * 0.03, y - s.y * 0.009), tag_w, s.y * 0.026, Color.WHITE)
	if ln.get("fmt", false) and ln.get("first", false):
		var a := clampf(lt * 3.0, 0.0, 1.0)
		_txt(over, U.f_title, speaker(ln.who).to_upper(), Vector2(s.x * 0.035, y + hh * 0.56), s.x * 0.6, s.y * 0.055, Color(L.ink, a), HORIZONTAL_ALIGNMENT_LEFT)
		_txt(over, U.f_wide, _role(ln.who).to_upper(), Vector2(s.x * 0.035, y + hh * 0.88), s.x * 0.6, s.y * 0.026, Color(L.acc, a), HORIZONTAL_ALIGNMENT_LEFT)
	else:
		_txt(over, U.f_title, ln.get("head", ""), Vector2(s.x * 0.035, y + hh * 0.7), s.x * 0.9, s.y * 0.06, L.ink, HORIZONTAL_ALIGNMENT_LEFT)
	if ln.get("fmt", false):
		var ed := " · ".join([ln.get("edition", ""), ln.get("clock", "")].filter(func(x): return x != ""))
		_txt(over, U.f_wide, ed, Vector2(s.x * 0.6, s.y * 0.135), s.x * 0.37, s.y * 0.024, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	# ticker
	var ty := y + hh + s.y * 0.01; var th := s.y * 0.058
	over.draw_rect(Rect2(0, ty, s.x, th), L.acc)
	var items: Array = ln.get("ticker", [])
	if items.is_empty(): items = [ln.get("place", "")]
	var text := "   •   ".join(items) + "   •   "
	var fs := int(s.y * 0.036)
	var tw: float = U.f_body6.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw > 1.0:
		var x0 := -fmod(tick_x, tw)
		while x0 < s.x:
			over.draw_string(U.f_body6, Vector2(x0, ty + th * 0.72), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, L.bar)
			x0 += tw
	# live bug
	over.draw_circle(Vector2(s.x * 0.88, s.y * 0.07), s.y * 0.013, Color("dc2828") if fmod(t_all, 1.2) < 0.8 else Color("5a1010"))
	_txt(over, U.f_wide, "LIVE" if look == "meridian" else "ON AIR", Vector2(s.x * 0.9, s.y * 0.082), s.x * 0.1, s.y * 0.03, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)

static func _role(w: String) -> String:
	return StoryData.SCRIPT.get("roles", {}).get(w, "")

## The station's ident before a formatted news: the name builds itself out of light over the programme's colours,
## the edition comes up under it, then a flash into the studio.
func _draw_ident(s: Vector2, ln: Dictionary) -> void:
	var L := _L()
	var k := clampf(lt / IDENT, 0.0, 1.0)
	if look == "wire": _draw_wire_ident(s, ln, L, k); return
	if look == "overheard": _draw_tune_ident(s, ln, L, k); return
	var n := 24
	for i in n:
		over.draw_rect(Rect2(0, s.y * i / n, s.x, s.y / n + 1), L.bg[0].lerp(L.bg[1], float(i) / n))
	var c := Vector2(s.x * 0.5, s.y * 0.42); var R := s.y * 0.2
	# a globe of meridians turning, drawn in the accent, growing in
	var g := smoothstep(0.0, 0.35, k)
	for i in 7:
		var ph := fmod(t_all * 0.25 + i / 7.0, 1.0)
		var w := R * cos(ph * PI - PI * 0.5) * g
		var pts := PackedVector2Array()
		for a in 33: pts.append(c + Vector2(sin(TAU * a / 32.0) * w, cos(TAU * a / 32.0) * R * g))
		over.draw_polyline(pts, Color(L.acc, 0.18 + 0.25 * absf(sin(ph * PI))), 1.5)
	over.draw_arc(c, R * g, 0, TAU, 64, Color(L.acc, 0.9), 3.0)
	for j in 3:
		var yy := c.y + R * g * (j - 1) * 0.5
		var hw := sqrt(maxf(0.0, (R * g) ** 2 - (yy - c.y) ** 2))
		over.draw_line(Vector2(c.x - hw, yy), Vector2(c.x + hw, yy), Color(L.acc, 0.35), 1.0)
	# the name sweeps in from a bright line
	var a1 := smoothstep(0.25, 0.45, k)
	var wipe := s.x * 0.5 * smoothstep(0.2, 0.5, k)
	over.draw_line(Vector2(s.x * 0.5 - wipe, s.y * 0.7), Vector2(s.x * 0.5 + wipe, s.y * 0.7), L.acc, 3.0)
	_txt(over, U.f_title, L.name, Vector2(0, s.y * 0.66), s.x, s.y * 0.13, Color(L.ink, a1))
	_txt(over, U.f_wide, " ".join(Array(L.sub.split(""))), Vector2(0, s.y * 0.79), s.x, s.y * 0.05, Color(L.acc, a1))
	var a2 := smoothstep(0.5, 0.65, k) * (1.0 - smoothstep(0.92, 1.0, k))
	var ed := " · ".join([ln.get("edition", ""), ln.get("clock", "")].filter(func(x): return x != ""))
	_txt(over, U.f_wide, ed, Vector2(0, s.y * 0.89), s.x, s.y * 0.032, Color(L.ink, a2 * 0.85))
	# a flash into the studio at the end
	var fl := smoothstep(0.9, 1.0, k)
	if fl > 0.0: over.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, fl * 0.6))

## The Valley Wire's ident: no studio budget. Static rolls, a hand-painted mast throws its rings out, the name is
## stencilled on crooked, and the frame shakes as if someone holds the camera.
func _draw_wire_ident(s: Vector2, ln: Dictionary, L: Dictionary, k: float) -> void:
	var n := 18
	for i in n:
		over.draw_rect(Rect2(0, s.y * i / n, s.x, s.y / n + 1), L.bg[0].lerp(L.bg[1], float(i) / n))
	var shake := Vector2(sin(t_all * 23.0) * 2.5, cos(t_all * 17.0) * 2.0) * (1.0 - smoothstep(0.6, 1.0, k))
	# static before the signal locks, rolling bars after
	var st := 1.0 - smoothstep(0.05, 0.3, k)
	for i in 70:
		var y := fmod(sin(i * 12.9898 + floor(t_all * 24.0) * 78.233) * 43758.5453, 1.0)
		y = absf(y) * s.y
		over.draw_rect(Rect2(0, y, s.x, 1.0 + 2.0 * absf(sin(i * 3.1))), Color(L.ink, 0.05 + 0.35 * st))
	var roll := fmod(t_all * 0.35, 1.0) * s.y
	over.draw_rect(Rect2(0, roll, s.x, s.y * 0.06), Color(L.ink, 0.04))
	# the mast: a lattice tower, its rings going out in the accent
	var g := smoothstep(0.15, 0.4, k)
	var base := Vector2(s.x * 0.5, s.y * 0.6) + shake; var top := base + Vector2(0, -s.y * 0.38 * g)
	var w := s.y * 0.06
	over.draw_line(base + Vector2(-w, 0), top, L.acc, 3.0); over.draw_line(base + Vector2(w, 0), top, L.acc, 3.0)
	for j in 5:
		var f := (j + 1) / 6.0
		var p1 := (base + Vector2(-w, 0)).lerp(top, f); var p2 := (base + Vector2(w, 0)).lerp(top, f)
		over.draw_line(p1, p2, Color(L.acc, 0.8), 1.5)
		if j < 4: over.draw_line(p1, (base + Vector2(w, 0)).lerp(top, (j + 2) / 6.0), Color(L.acc, 0.5), 1.0)
	for r in 3:
		var ph := fmod(t_all * 0.8 + r / 3.0, 1.0)
		over.draw_arc(top, s.y * (0.04 + ph * 0.22), -PI * 0.85, -PI * 0.15, 24, Color(L.acc, g * (1.0 - ph) * 0.9), 2.0)
	over.draw_circle(top, 4.0 * g, L.ink)
	# the name, stencilled at a slight tilt
	var a1 := smoothstep(0.3, 0.5, k)
	over.draw_set_transform(Vector2(s.x * 0.5, s.y * 0.71) + shake, -0.03, Vector2.ONE)
	_txt(over, U.f_title, "VALLEY WIRE", Vector2(-s.x * 0.5, -s.y * 0.04), s.x, s.y * 0.12, Color(L.ink, a1))
	over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_txt(over, U.f_wide, "F R E E   R A D I O   O F   T H E   S A B L E", Vector2(0, s.y * 0.8) + shake, s.x, s.y * 0.035, Color(L.acc, a1))
	var a2 := smoothstep(0.5, 0.65, k) * (1.0 - smoothstep(0.92, 1.0, k))
	var ed := " · ".join([ln.get("edition", ""), ln.get("clock", "")].filter(func(x): return x != ""))
	_txt(over, U.f_wide, ed, Vector2(0, s.y * 0.89), s.x, s.y * 0.032, Color(L.ink, a2 * 0.85))
	# a hard cut into the set, no flash
	if k > 0.96: over.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, (k - 0.96) * 25.0))

## Campaign III's ident: nobody broadcasts to the Choir. A dial sweeps through static and locks onto a human voice;
## the later the episode, the longer it hunts and the worse it holds.
func _draw_tune_ident(s: Vector2, ln: Dictionary, L: Dictionary, k: float) -> void:
	over.draw_rect(Rect2(Vector2.ZERO, s), L.bg[0])
	var dec := float(ln.get("decay", 0.0))
	for i in 90:
		var y := absf(fmod(sin(i * 12.9898 + floor(t_all * 24.0) * 78.233) * 43758.5453, 1.0)) * s.y
		over.draw_rect(Rect2(0, y, s.x, 1.0 + 2.0 * absf(sin(i * 3.1))), Color(L.ink, 0.04 + 0.12 * (1.0 - smoothstep(0.5, 0.7, k)) + 0.06 * dec))
	# the dial: a scale of frequencies and a needle hunting along it
	var r := Rect2(s.x * 0.15, s.y * 0.42, s.x * 0.7, s.y * 0.12)
	over.draw_rect(r, Color(L.bar, 0.9)); over.draw_rect(r, Color(L.acc, 0.6), false, 1.5)
	for i in 41:
		var x := r.position.x + r.size.x * i / 40.0
		over.draw_line(Vector2(x, r.end.y), Vector2(x, r.end.y - r.size.y * (0.45 if i % 5 == 0 else 0.2)), Color(L.ink, 0.5), 1.0)
	var lock := smoothstep(0.35, 0.6, k)
	var hunt := 0.5 + 0.42 * sin(t_all * 2.3) * sin(t_all * 0.7 + 1.0)
	var at := lerpf(hunt, 0.62, lock) + (sin(t_all * 31.0) * 0.004 * dec)
	var nx := r.position.x + r.size.x * at
	over.draw_line(Vector2(nx, r.position.y - s.y * 0.03), Vector2(nx, r.end.y + s.y * 0.03), L.acc, 3.0)
	over.draw_circle(Vector2(nx, r.position.y - s.y * 0.03), 4.0, L.acc)
	# what it caught
	var a := smoothstep(0.5, 0.7, k) * (1.0 - smoothstep(0.93, 1.0, k))
	var flick := 1.0 - (0.6 if dec > 0.0 and fmod(t_all * 7.3, 1.0) < 0.15 * dec else 0.0)
	_txt(over, U.f_wide, "S I G N A L", Vector2(0, s.y * 0.33), s.x, s.y * 0.03, Color(L.acc, smoothstep(0.1, 0.3, k) * 0.8))
	_txt(over, U.f_title, str(ln.get("edition", "")).to_upper(), Vector2(0, s.y * 0.68), s.x, s.y * 0.07, Color(L.ink, a * flick))
	_txt(over, U.f_wide, str(ln.get("clock", "")), Vector2(0, s.y * 0.75), s.x, s.y * 0.03, Color(L.acc, a * 0.8))

## Campaign III's breakdown: the overheard voice and picture drop out, more often each episode.
func _dropout() -> float:
	if look != "overheard" or li < 0 or li >= lines.size(): return 0.0
	var dec := float(lines[li].get("decay", 0.0))
	if dec <= 0.0 or lt >= line_len: return 0.0
	# a slow gate: a few drops per line, longer and more frequent as the signal decays
	var g := sin(t_all * 1.7 + 0.5) * sin(t_all * 0.63 + 2.0) * sin(t_all * 3.9)
	return 1.0 if g > 0.62 - 0.4 * dec else 0.0

## A reporter heard by radio over the battlefield footage: a box with their call, a live level meter and "BY RADIO".
func _draw_radio(s: Vector2, L: Dictionary, ln: Dictionary) -> void:
	var r := Rect2(s.x * 0.69, s.y * 0.18, s.x * 0.27, s.y * 0.24)
	over.draw_rect(r, Color(L.bar, 0.88)); over.draw_rect(r, Color(L.acc, 0.9), false, 2.0)
	over.draw_rect(Rect2(r.position, Vector2(r.size.x, s.y * 0.045)), Color("b41e24") if look == "meridian" else L.acc.darkened(0.3))
	_txt(over, U.f_wide, "ON THE LINE" if look == "wire" else "BY RADIO", r.position + Vector2(0, s.y * 0.034), r.size.x, s.y * 0.026, Color.WHITE)
	_txt(over, U.f_title, speaker(ln.who).to_upper(), r.position + Vector2(0, r.size.y * 0.5), r.size.x, s.y * 0.045, L.ink)
	# a level meter of the voice
	var bars := 18; var bw := r.size.x * 0.8 / bars
	for i in bars:
		var v := open_s * (0.4 + 0.6 * absf(sin(i * 1.7 + t_all * 9.0))) * (1.0 - absf(i - bars * 0.5) / bars)
		var h := maxf(2.0, v * r.size.y * 0.32)
		var x := r.position.x + r.size.x * 0.1 + i * bw
		over.draw_rect(Rect2(x, r.end.y - s.y * 0.03 - h, bw * 0.6, h), Color(L.acc, 0.9))

## Between the news and the briefing: the broadcast signs off, then the briefing's own title comes up.
func _draw_card(s: Vector2, ln: Dictionary) -> void:
	var F: Dictionary = LOOK.get(ln.get("from", ""), LOOK.meridian); var L := _L()
	over.draw_rect(Rect2(Vector2.ZERO, s), Color.BLACK)
	var k := clampf(lt / CARD, 0.0, 1.0)
	var a1 := clampf(1.0 - absf(k - 0.22) / 0.2, 0.0, 1.0)          # "end of broadcast", first
	var a2 := clampf((k - 0.42) / 0.14, 0.0, 1.0) * clampf((1.0 - k) / 0.1, 0.0, 1.0)   # then the briefing's title
	if a1 > 0.0:
		var nm: String = (F.name + "  " + F.sub).strip_edges()
		_txt(over, U.f_wide, nm if nm != "" else "SIGNAL", Vector2(0, s.y * 0.44), s.x, s.y * 0.04, Color(F.acc, a1))
		_txt(over, U.f_title, "END OF BROADCAST" if ln.get("from", "") != "overheard" else "SIGNAL LOST", Vector2(0, s.y * 0.56), s.x, s.y * 0.075, Color(F.ink, a1))
	if a2 > 0.0:
		_txt(over, U.f_wide, L.tag, Vector2(0, s.y * 0.36), s.x, s.y * 0.035, Color(L.acc, a2))
		_txt(over, U.f_title, "BRIEFING", Vector2(0, s.y * 0.5), s.x, s.y * 0.1, Color(L.ink, a2))
		over.draw_line(Vector2(s.x * 0.35, s.y * 0.56), Vector2(s.x * 0.65, s.y * 0.56), Color(L.acc, a2), 2.0)
		_txt(over, U.f_wide, (speaker(_brief_who()) + "  ·  " + str(ln.get("title", ""))).to_upper(), Vector2(0, s.y * 0.64), s.x, s.y * 0.035, Color(L.ink, a2 * 0.85))

func _brief_who() -> String:
	return lines[li + 1].who if li + 1 < lines.size() else ""

## Briefing in 3D: the channel's tag and the episode over the commander; on the tactical map, the plan drawn over
## the real ground: our landing, the enemy's posts, the objectives in order and the arrows joining them, which
## draw themselves as the briefing goes on.
func _draw_brief3d(L: Dictionary, s: Vector2, ln: Dictionary) -> void:
	var fmt: bool = ln.get("fmt", false)
	if fmt and ln.get("estab", false):
		_draw_estab(L, s, ln)
		return
	_txt(over, U.f_wide, L.tag, Vector2(s.x * 0.035, s.y * 0.085), s.x * 0.4, s.y * 0.03, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
	if shot == "studio" and fmt:
		var y := s.y * 0.8; var hh := s.y * 0.1
		over.draw_rect(Rect2(0, y, s.x * 0.5, hh), Color(L.bar, 0.9))
		over.draw_rect(Rect2(0, y, s.x * 0.008, hh), L.acc)
		var top: String = speaker(ln.who) if ln.get("first", false) else str(ln.get("op", ln.get("title", "")))
		var low: String = _role(ln.who) if ln.get("first", false) else str(ln.get("place", "")).get_slice(",", 0)
		_txt(over, U.f_title, top.to_upper(), Vector2(s.x * 0.03, y + hh * 0.6), s.x * 0.45, s.y * 0.05, L.ink, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(over, U.f_wide, low.to_upper(), Vector2(s.x * 0.03, y + hh * 0.9), s.x * 0.45, s.y * 0.022, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
		return
	if shot == "studio":
		var y := s.y * 0.8; var hh := s.y * 0.1
		over.draw_rect(Rect2(0, y, s.x * 0.5, hh), Color(L.bar, 0.9))
		over.draw_rect(Rect2(0, y, s.x * 0.008, hh), L.acc)
		_txt(over, U.f_title, ln.get("title", "").to_upper(), Vector2(s.x * 0.03, y + hh * 0.62), s.x * 0.45, s.y * 0.05, L.ink, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(over, U.f_wide, str(ln.get("place", "")).get_slice(",", 0).to_upper(), Vector2(s.x * 0.03, y + hh * 0.92), s.x * 0.45, s.y * 0.022, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
		return
	if not main or main.footage.is_empty(): return
	var V = main.V
	var o: Vector2 = tv.position
	var fp: Dictionary = main.footage
	# a blue wash and a grid, so the ground reads as a plan
	over.draw_rect(Rect2(Vector2.ZERO, s), Color(L.bar, 0.2))   # light: the map must read on a phone
	var g := 14
	for i in g + 1:
		over.draw_line(Vector2(s.x * i / g, 0), Vector2(s.x * i / g, s.y), Color(L.acc, 0.1), 1.0)
		over.draw_line(Vector2(0, s.y * i / g), Vector2(s.x, s.y * i / g), Color(L.acc, 0.1), 1.0)
	var at := func(t: Vector2) -> Vector2:
		var q: Vector3 = V.w2s(t.x * 32 + 16, t.y * 32 + 16, maxf(main.S.h_at(t.x * 32 + 16, t.y * 32 + 16), 0.0))
		return Vector2(q.x, q.y) - o
	var fs := s.y * 0.036
	# where we start
	var p0: Vector2 = at.call(Vector2(fp.marks.p0))
	var a0 := _shown(ln, "land")
	if a0 > 0.0:
		# the landing may lie just outside the framed map (the map never shows its edge): an arrow at the frame's edge
		var m := s.y * 0.07
		var pc := p0.clamp(Vector2(m, m), s - Vector2(m, m * 1.6))
		var pop := 1.0 + (1.0 - a0) * 1.5
		over.draw_circle(pc, s.y * 0.024, Color("4d9cff", a0)); over.draw_arc(pc, s.y * 0.04 * pop, 0, TAU, 24, Color("4d9cff", a0), 2.0)
		if pc.distance_to(p0) > 2.0:
			var dv := (p0 - pc).normalized(); var nv := Vector2(-dv.y, dv.x); var tip := pc + dv * s.y * 0.05
			over.draw_colored_polygon(PackedVector2Array([tip, tip - dv * s.y * 0.02 + nv * s.y * 0.014, tip - dv * s.y * 0.02 - nv * s.y * 0.014]), Color("4d9cff", a0))
		_txt(over, U.f_wide, "US", pc + Vector2(-60, -s.y * 0.055), 120, fs, Color("cfe4ff", a0))
		p0 = pc
	# the enemy's posts
	var ap := _shown(ln, "posts")
	for e in (fp.marks.posts if ap > 0.0 else []):
		var q: Vector2 = at.call(Vector2(e.at[0], e.at[1]))
		var ph := fmod(t_all * 0.7 + e.at[0] * 0.13, 1.0)
		over.draw_arc(q, 8.0 + ph * 30.0, 0, TAU, 24, Color(1, 0.3, 0.25, 1.0 - ph), 2.5)
		var d := s.y * 0.024
		d *= 1.0 + (1.0 - ap) * 1.2
		over.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -d), q + Vector2(d, 0), q + Vector2(0, d), q + Vector2(-d, 0)]), Color("ff4a3a", ap))
	# objectives in order, with the route drawn up to the current point of the briefing
	var route: Array = [p0]
	var k := 1
	for gl in fp.marks.goals:
		var q: Vector2 = at.call(gl.at)
		route.append(q)
		if _shown(ln, "g%d" % k) <= 0.0: k += 1; continue
		for gp in gl.pts:
			if gl.pts.size() > 1: over.draw_arc(at.call(gp), s.y * 0.03, 0, TAU, 24, Color(L.acc, 0.8), 2.0)
		over.draw_arc(q, s.y * 0.058, 0, TAU, 32, L.acc, 4.0)
		_txt(over, U.f_title, str(k), q + Vector2(-30, -s.y * 0.07), 60, s.y * 0.06, L.acc)
		_txt(over, U.f_wide, str(gl.label).to_upper(), q + Vector2(-160, s.y * 0.105), 320, fs, L.ink)
		k += 1
	var prog := clampf(float(away_i - 1) + away_t / 2.5, 0.0, float(route.size() - 1))
	for i in route.size() - 1:
		var f := clampf(prog - i, 0.0, 1.0)
		if fmt: f = _route_part(ln, i)
		if f <= 0.0: break
		var a: Vector2 = route[i]; var b: Vector2 = a.lerp(route[i + 1], f)
		over.draw_line(a, b, Color(L.acc, 0.9), 5.0)
		if f >= 1.0 or f > 0.05:
			var dirv := (b - a).normalized(); var nv := Vector2(-dirv.y, dirv.x)
			var hs := s.y * 0.032
			over.draw_colored_polygon(PackedVector2Array([b, b - dirv * hs + nv * hs * 0.6, b - dirv * hs - nv * hs * 0.6]), L.acc)
	_txt(over, U.f_wide, ("MAP  ·  " + ln.get("map", "")).to_upper(), Vector2(s.x * 0.035, s.y * 0.95), s.x * 0.6, s.y * 0.034, L.acc, HORIZONTAL_ALIGNMENT_LEFT)
	if ln.has("goals"): _draw_goals(L, s, ln)

## How far the briefing has revealed a mark on the tactical map, 0 (not yet) to 1, popping in over 0.4 s. Unformatted
## briefings and the objectives card show everything.
func _shown(ln: Dictionary, w: String) -> float:
	if not ln.get("fmt", false) or ln.has("goals") or shown.has("all"): return 1.0
	var t := -1.0
	for k in [w, "goals" if w.begins_with("g") else "", "route" if w.begins_with("g") else ""]:
		if k != "" and shown.has(k): t = float(shown[k]) if t < 0.0 else minf(t, float(shown[k]))
	return 0.0 if t < 0.0 else clampf((t_all - t) * 2.5, 0.0, 1.0)

## The arrow from mark i to mark i + 1 draws itself over a second from when goal i + 1 is named.
func _route_part(ln: Dictionary, i: int) -> float:
	if ln.has("goals") or shown.has("all"): return 1.0
	var t := -1.0
	for k in ["g%d" % (i + 1), "route"]:
		if shown.has(k): t = float(shown[k]) if t < 0.0 else minf(t, float(shown[k]))
	return 0.0 if t < 0.0 else clampf((t_all - t - 0.3) / 1.0, 0.0, 1.0)

## The briefing room before the first word: where and when, typed out, then the operation's name.
func _draw_estab(L: Dictionary, s: Vector2, ln: Dictionary) -> void:
	if look == "cantor":
		# no room and no caption: only the crystal and the hum, and her words for what comes
		var ca := smoothstep(0.6, 1.8, lt) * (0.55 + 0.15 * sin(t_all * 2.0))
		_txt(over, U.f_wide, " ".join(Array(str(ln.get("op", "")).to_lower().split(""))), Vector2(0, s.y * 0.52), s.x, s.y * 0.04, Color(L.acc, ca))
		return
	var room: String = str(ln.get("room", "")).to_upper()
	var n := int(clampf((lt - 0.3) / 1.3, 0.0, 1.0) * room.length())
	var x := s.x * 0.04; var y := s.y * 0.12
	over.draw_rect(Rect2(x - s.x * 0.012, y - s.y * 0.05, s.x * 0.008, s.y * 0.13), L.acc)
	_txt(over, U.f_wide, room.substr(0, n) + ("_" if n < room.length() and fmod(t_all, 0.5) < 0.25 else ""), Vector2(x, y), s.x * 0.9, s.y * 0.035, L.ink, HORIZONTAL_ALIGNMENT_LEFT)
	var a := clampf((lt - 1.7) * 2.0, 0.0, 1.0)
	_txt(over, U.f_title, str(ln.get("op", "")).to_upper(), Vector2(x, y + s.y * 0.07), s.x * 0.9, s.y * 0.05, Color(L.acc, a), HORIZONTAL_ALIGNMENT_LEFT)

## The briefing's last card, over the whole plan: the operation and its objectives, numbered, until the player taps.
func _draw_goals(L: Dictionary, s: Vector2, ln: Dictionary) -> void:
	var a := clampf(lt * 2.0, 0.0, 1.0)
	var items: Array = ln.goals
	var r := Rect2(s.x * 0.04, s.y * 0.16, s.x * 0.44, s.y * (0.2 + 0.085 * items.size()))
	over.draw_rect(r, Color(L.bar, 0.9 * a)); over.draw_rect(Rect2(r.position, Vector2(s.x * 0.008, r.size.y)), Color(L.acc, a))
	_txt(over, U.f_wide, "THE SONG ASKS" if look == "cantor" else "OBJECTIVES", r.position + Vector2(s.x * 0.03, s.y * 0.06), r.size.x, s.y * 0.026, Color(L.acc, a), HORIZONTAL_ALIGNMENT_LEFT)
	_txt(over, U.f_title, str(ln.get("op", "")).to_upper(), r.position + Vector2(s.x * 0.03, s.y * 0.125), r.size.x * 0.92, s.y * 0.055, Color(L.ink, a), HORIZONTAL_ALIGNMENT_LEFT)
	for i in items.size():
		var ai := clampf((lt - 0.3 - i * 0.35) * 3.0, 0.0, 1.0)
		var y := r.position.y + s.y * (0.21 + 0.085 * i)
		_txt(over, U.f_title, str(i + 1), Vector2(r.position.x + s.x * 0.03, y), s.x * 0.04, s.y * 0.045, Color(L.acc, ai), HORIZONTAL_ALIGNMENT_LEFT)
		_txt(over, U.f_body6, str(items[i]), Vector2(r.position.x + s.x * 0.075, y), r.size.x * 0.82, s.y * 0.036, Color(L.ink, ai), HORIZONTAL_ALIGNMENT_LEFT)
	if not _auto() and lt > 1.2:
		var b := 0.55 + 0.45 * sin(t_all * 4.0)
		_txt(over, U.f_wide, "TAP TO BEGIN", Vector2(0, s.y * 0.93), s.x, s.y * 0.03, Color(L.ink, b))

func _txt(c: CanvasItem, f: Font, t: String, pos: Vector2, w: float, fs: float, col: Color, al := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	if t == "": return
	var size_ := maxi(8, int(fs))
	while size_ > 8 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > w * 0.94: size_ -= 1   # shrink to fit
	c.draw_string(f, pos, t, al, w, size_, col)
