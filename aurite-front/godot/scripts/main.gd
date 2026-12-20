extends Node
## Game shell: owns the simulation, the 3D view, the UI and audio; handles input and game flow.

const T := 32
const Cutscenes := preload("res://scripts/cutscenes.gd")  # no class_name: an installed shell would not know a new global class
const CutscenePlayer := preload("res://scripts/cutscene.gd")
const Broadcast := preload("res://scripts/broadcast.gd")   # news broadcasts and briefings (story overhaul phase 4)
const Loader := preload("res://scripts/loader.gd")         # the loading card between the briefing and the first scene
const Tutor := preload("res://scripts/tutorial.gd")   # in-campaign tutorial: unit cards, lessons, drills
const Squads := preload("res://scripts/squads.gd")  # squads on the bottom strip
const GFX := preload("res://scripts/gfx.gd")    # graphics level: Low, Medium, High
const Radar := preload("res://scripts/radar.gd")
const Orders := preload("res://scripts/orders.gd")   # voice orders: words -> orders (the phone hears, this reads)
const Radial := preload("res://scripts/radial.gd")   # the corner wheel and the structure rings  # radar mode: the whole map as icons when zoomed far out

var S: Sim
var V: View3D
var U: UI
var A: GameAudio
var paused := true
var placing = null  # {type, tx, ty, ldx, ldy}
var amove := false
var sw_aim := false
var rally_aim := false  # RALLY on a structure's ring: the next tap on the map is its rally point
var jump_aim := false   # JUMP pressed: the next tap is where the Jump Troopers land
var unload_aim := false # UNLOAD pressed: the next tap is where the picked transports set everyone down
var diff := "normal"
var sk_fac := "vanguard"
var sk_enemy := "random"
var sk_map := "crossing"   # skirmish map (Sim.SKIRMISH_MAPS or "random")
var last_opt := {"fac": "vanguard"}
var cur_tab := "inf"   # sub-tab of a producer that makes several kinds (Landing Zone, Garden)
var ctx_key := ""      # what the side panel shows now: "yard", "b<id>" (a building), "u" (units), "e<id>" (enemy)
var producers: Array = []   # building types with a top-bar chip this match, the Yard ("hq") first
var peek := false      # the panel is open only because the selection needs it (it was hidden)
var brief_i := 0
var camp_id := "vanguard"
var icons_for := ""
var headless := false
var cut: CutscenePlayer
var bc: Broadcast
var loader: Loader
var _starting := false        # a mission is being set up under the loading card (a second tap on Begin is ignored)
var _music_pending := false   # a scene's music waits for its first frame (see scene_shown)
var tut: Tutor
## One finger on open ground drags the map (Guillaume's pick, 2026-11-14). A drag that starts on one of your units is
## a swipe: every unit the finger passes over is picked (`paint`, Guillaume 2026-11-28: picking part of the army was
## so hard he played with ALL). No hold gestures: they were hidden, and a hold-drag with units selected gave a formation
## order instead of a box.
const BRUSH := 34.0        # a swipe picks units within this many UI units of the finger's path (a fingertip is ~30)
const BRUSH_RADAR := 18.0  # radar icons sit close together

# input state
var ptrs := {}
var gest = null
var keys := {}
var last_tap := {"id": 0, "t": 0}
var shown_cr := 0.0
var panel_t := 0.0
var rd := Radar.new()            # radar drawing and its squad badges (scripts/radar.gd)
var preview_slots: Array = []
var pv_from = null
var pv_to = null
var sq := Squads.new()           # squads on the bottom strip (scripts/squads.gd)
var vo := Orders.new()           # voice orders (scripts/orders.gd)
var vo_marks: Array = []         # named places of this map (crossings, high ground, ore fields)
var vo_names := {}               # spoken unit and building names of the player's army
var vo_card := {}                # the understood-order card on screen: what was heard, what it became, how to undo
var vo_last: Array = []          # ids of the units the last voice order went to ("the rest")
var vo_listen := false           # TALK held (or the typing box open): place names show on the map
var vo_live := ""                # words heard so far while TALK is held
var vo_tap = null                # world point tapped while TALK is held: "there"
var vo_box: LineEdit = null      # typed orders (desktop: Enter), the same path as speech
var sel_src := ""                # "all", "sq" or "new" while the selection is (part of) what a chip picked, else ""
var sel_set: Array = []          # what that chip picked
var sq_full_t := -99.0           # when the "five squads" warning last showed
var obj_t := 0.0                 # seconds the objective box stays open
var obj_gi := -1
const OBJ_SHOW := 8.0
const GHOST_LIFT := 70.0         # a building dragged from the menu shows this far above the finger

func _ready() -> void:
	headless = DisplayServer.get_name() == "headless"
	randomize()
	S = Sim.new(); S.host = self
	GFX.init_level(_load_prefs())
	V = View3D.new(); V.S = S; add_child(V)
	var layer := CanvasLayer.new(); add_child(layer)
	U = UI.new(); U.main = self; layer.add_child(U); U.build()
	A = GameAudio.new(); add_child(A)
	talk_init()
	U.on_voice = A.story_line
	A.voice_on = _load_prefs().get("voice", true); U.btn.voice.text = voice_label()
	cut = CutscenePlayer.new(); cut.main = self; layer.add_child(cut); cut.build(U, V)
	bc = Broadcast.new(); bc.main = self; layer.add_child(bc); bc.build(U)
	loader = Loader.new(); layer.add_child(loader); loader.build(U)   # over the scenes, so it hides their first build
	tut = Tutor.new(); tut.main = self; add_child(tut); tut.build()
	U.btn.gfx.text = gfx_label()
	U.set_panel(_load_prefs().get("panel", true))
	V.panel_px = U.panel_px()
	U.left_hand = _load_prefs().get("wheel", "left") == "left"; V.panel_left = U.left_hand; _hand_label()
	show_start()
	if not headless and OS.get_environment("AF_SHOT") == "": _boot_splash()
	if not headless: render_icons("vanguard")
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	if OS.get_environment("AF_SHOT") != "": _autotest(OS.get_environment("AF_SHOT"))

## Phone screens are dense: the 600-unit-tall UI would be only ~3 inches high and its text tiny.
## Scale the canvas so the UI keeps a readable physical size (about 180 UI units per inch), never
## smaller than the desktop layout. AF_DPI overrides the screen DPI for tests.
func _on_resize() -> void:
	var win := get_window()
	var dpi := float(OS.get_environment("AF_DPI")) if OS.get_environment("AF_DPI") != "" else float(DisplayServer.screen_get_dpi())
	var f := 1.0
	if dpi > 0 and (OS.has_feature("mobile") or OS.get_environment("AF_DPI") != ""):
		var h_in := float(min(win.size.x, win.size.y)) / dpi
		f = clampf(600.0 / (h_in * 180.0), 1.0, 1.5)
	if abs(win.content_scale_factor - f) > 0.01:
		win.content_scale_factor = f
	_apply_safe()

## Keep buttons and text clear of rounded screen corners and of a camera hole or notch.
## Uses the display's safe area (it flips sides when the phone turns round), never less than a
## corner margin on phones. AF_SAFE="left,top,right,bottom" (window pixels) simulates a cutout.
var safe_last := Rect2()
var safe_t := 0.0
func _apply_safe() -> void:
	var win := get_window()
	var k := V.ui_scale()
	if k <= 0: return
	var l := 0.0; var t := 0.0; var r := 0.0; var b := 0.0
	var phone := OS.has_feature("mobile") or OS.get_environment("AF_DPI") != ""
	if OS.get_environment("AF_SAFE") != "":
		var a := OS.get_environment("AF_SAFE").split(",")
		l = float(a[0]); t = float(a[1]); r = float(a[2]); b = float(a[3])
	elif OS.has_feature("mobile"):
		var sa := DisplayServer.get_display_safe_area()
		var wr := Rect2i(win.position, win.size)
		l = sa.position.x - wr.position.x; t = sa.position.y - wr.position.y
		r = wr.end.x - sa.end.x; b = wr.end.y - sa.end.y
	var ins := Rect2(maxf(l, 0) / k, maxf(t, 0) / k, maxf(r, 0) / k, maxf(b, 0) / k)
	if phone:  # rounded corners: a little room on every side, more on the short sides
		ins = Rect2(maxf(ins.position.x, 24), maxf(ins.position.y, 8), maxf(ins.size.x, 24), maxf(ins.size.y, 8))
	if ins == safe_last: return
	safe_last = ins
	U.set_insets(ins.position.x, ins.position.y, ins.size.x, ins.size.y)
	V.panel_px = U.panel_px()

## Hide or show the side panel (build menu and minimap) to free the screen; remembered between games.
func toggle_panel() -> void:
	var open := not U.panel_open
	if peek: open = false   # the panel was only peeking: the button puts it away
	peek = false
	_show_panel(open); sfx("click")
	var p := _load_prefs(); p.panel = open; _save_prefs(p)

func _show_panel(open: bool) -> void:
	if open == U.panel_open: return
	var anchor := V.view_rect().position + Vector2(100, V.view_rect().size.y / 2); var w := V.s2w(anchor.x, anchor.y)
	U.set_panel(open); V.panel_px = U.panel_px(); _fit_dock()
	var w2 := V.s2w(anchor.x, anchor.y)  # keep the map still on screen while the view widens
	V.cam_x += w.x - w2.x; V.cam_y += w.y - w2.y; V.clamp_cam()
	if U.panel_open: refresh_panel(true)
	else: _panel_alert()

func _load_prefs() -> Dictionary:
	if not FileAccess.file_exists("user://prefs.json"): return {}
	var f := FileAccess.open("user://prefs.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d if d is Dictionary else {}

func _save_prefs(p: Dictionary) -> void:
	var f := FileAccess.open("user://prefs.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(p))

## The kinds of producer this faction has: the Yard, then each building that trains units (Barracks, Landing Zone,
## Workshop, Slipway, Garden...), in the order of the old INF / VEH / AIR tabs.
var _prod_tech := -2   # the mission tech list's size when the producer shortcuts were last worked out

func _setup_producers() -> void:
	_prod_tech = _tech_size()
	producers = ["hq"]
	for cat in ["inf", "veh", "air"]:
		for t in D.CATS[cat]:
			if not S.avail(0, t): continue
			var bt := S.unit_from(0, t)
			if bt != "" and not producers.has(bt): producers.append(bt)
	U.set_producers(producers)

## Unit categories a building type trains (its sub-tabs), from what this faction can field.
func prod_cats(bt: String) -> Array:
	var out := []
	for cat in ["inf", "veh", "air"]:
		for t in D.CATS[cat]:
			if S.avail(0, t) and S.unit_from(0, t) == bt: out.append(cat); break
	return out

## The mission's tech list size (-1 when everything is allowed): a mission that unlocks tech as it goes (I-1 Landfall gives
## Barracks and the Landing Zone's units after the bunker falls) needs the producer shortcuts worked out again.
func _tech_size() -> int:
	return S.mission.tech.size() if S.mission and S.mission.tech != null else -1

## The top-bar chips: one per kind of producer you own (the Yard while it stands or anything is being built).
func _prod_chips(tm: Dictionary) -> void:
	if _tech_size() != _prod_tech: _setup_producers()   # tech unlocked mid-mission: new kinds of producer (2026-11-29 bug)
	var sb: Ent = S.sel[0] if (S.sel.size() == 1 and S.sel[0].kind == "b" and S.sel[0].team == 0) else null
	for bt in U.prod_chips:
		var pc = U.prod_chips[bt]
		pc.cat = ""; pc.type = ""; pc.prog = 0.0; pc.n = 0; pc.is_ready = false
		if bt == "hq":
			var q: Dictionary = tm.prod.bld
			pc.visible = S.count(0, "hq") > 0 or q.cur != ""
			if q.cur != "": pc.cat = "bld"; pc.type = q.cur; pc.prog = q.prog; pc.is_ready = q.ready; pc.n = 1
		else:
			pc.visible = S.count(0, bt) > 0
			for cat in ["inf", "veh", "air"]:
				var q: Dictionary = tm.prod[cat]
				var mine: Array = q.queue.filter(func(t): return S.unit_from(0, t) == bt)
				var cur_mine: bool = q.cur != "" and S.unit_from(0, q.cur) == bt
				if mine.is_empty() and not cur_mine: continue
				pc.n += mine.size() + (1 if cur_mine else 0)
				if pc.type == "": pc.cat = cat; pc.type = q.cur if cur_mine else mine[0]; pc.prog = q.prog if cur_mine else 0.0
		pc.lit = U.ring.docked == bt or (U.ring.docked == "" and sb != null and sb.type == bt)
		pc.loop = tm.get("loop", {}).get(bt, false)
		if pc.visible: pc.queue_redraw()

## A producer chip: place a ready building, else select that kind of building (again: the next one of that kind).
func prod_chip_tap(bt: String) -> void:
	var q: Dictionary = S.teams[0].prod.bld
	if bt == "hq" and q.ready: start_placing(q.cur); sfx("click"); return
	var own := S.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "b" and e.type == bt)
	sfx("click"); buzz(8)
	if own.is_empty():
		S.set_sel([]); return
	var i := 0
	if S.sel.size() == 1 and own.has(S.sel[0]): i = (own.find(S.sel[0]) + 1) % own.size()
	var b: Ent = own[i]
	S.set_sel([b])
	if not V.on_screen(b.x, b.y, -40): V.center_on(b.x, b.y)   # the map moves only to bring an off-screen one into view
	tut.ev("chip", bt)

## Hold a unit button: queue five of it.
func queue_many(cat: String, type: String, k: int) -> void:
	var q: Dictionary = S.teams[0].prod[cat]
	for i in k:
		var before: int = q.queue.size()
		click_item(cat, type)
		if q.queue.size() == before: break
	buzz(20)
	if k >= 5: tut.ev("queue5")

# ---------------- objective ----------------
func _obj_vis() -> void:
	var m: bool = S.mission != null and not S.teams.is_empty()
	U.obj_box.visible = m and obj_t > 0
	U.obj_btn.visible = m and obj_t <= 0

func show_objective() -> void:
	obj_t = OBJ_SHOW; _obj_vis(); sfx("click")

func hide_objective() -> void:
	obj_t = 0; _obj_vis()

# ---------------- squads ----------------
## A chip on the bottom strip: n > 0 a squad, 0 ALL, -1 NEW (units in no squad).
## Tap: select those units; tap again (already selected): centre the camera on them.
func squad_tap(n: int) -> void:
	if S.teams.is_empty(): return
	sq.prune(S)
	var units: Array
	if n > 0: units = sq.members(S, n)
	elif n == 0: units = S.ents.filter(func(e): return Squads.eligible(e) and not e.d.eng)
	else: units = sq.fresh(S)
	units = units.filter(func(e): return e.intun <= 0)
	if units.is_empty():
		toast("No units of yours in the field" if n == 0 else "Every unit is in a squad"); _squad_chips(); return
	var ids := units.map(func(e): return e.id); ids.sort()
	var cur := S.sel.map(func(e): return e.id); cur.sort()
	if ids == cur:
		var c := Vector2()
		for e in units: c += Vector2(e.x, e.y)
		c /= units.size(); V.center_on(c.x, c.y); sfx("click")
	else:
		sel_src = "sq" if n > 0 else ("all" if n == 0 else "new"); sel_set = units
		S.set_sel(units); sfx("click"); buzz(10)
		var on := units.any(func(e): return V.on_screen(e.x, e.y))
		if not on: V.center_on(units[0].x, units[0].y)
	if n > 0: tut.ev("group_recall", n - 1)
	elif n == 0: tut.ev("all_army")

## Radar: the squad badge under a screen point, or 0. An enemy icon right under the finger wins (badges sit where the
## fighting is), so it can still be attacked.
func _badge_under(p: Vector2, hit: Ent) -> int:
	if V.radar_k() < 0.5: return 0
	var n := rd.badge_at(p)
	if n > 0 and hit != null and hit.team != 0:
		var q := V.w2s(hit.x, hit.y, S.h_at(hit.x, hit.y))
		if Vector2(q.x, q.y).distance_to(p) < 10: return 0
	return n

## Radar: a squad badge was tapped. Like tapping one of your units, it picks that squad alone (Guillaume 2026-11-30:
## radar and map controls should behave the same). To pick several squads, swipe across their badges or icons.
func radar_badge(n: int) -> void:
	var mem := sq.members(S, n).filter(func(e): return e.intun <= 0)
	if mem.is_empty(): return
	S.set_sel(mem)
	sel_src = "sq"; sel_set = mem.duplicate()
	sfx("click"); buzz(8); _squad_chips(); update_cmd(); tut.ev("select", mem)

## The selection is a squad and fresh units wait: JOIN sends them to it.
func join_btn() -> void:
	var n := sq.matching(S, S.sel)
	var add := sq.fresh(S).filter(func(e): return e.intun <= 0)
	if n == 0 or add.is_empty(): return
	sq.join(S, n, add)
	var m := sq.members(S, n)
	var c := Vector2()
	for e in S.sel: c += Vector2(e.x, e.y)
	c /= max(1, S.sel.size())
	S.group_move(add, c.x, c.y, "move")
	sel_src = "sq"; sel_set = m
	S.set_sel(m.filter(func(e): return e.intun <= 0))
	toast("%d units join squad %d" % [add.size(), n]); sfx("ack"); buzz(12); _squad_chips()

## A type chip: keep only the selected units of that type.
func type_btn(t: String) -> void:
	var keep := S.sel.filter(func(e): return e.kind == "u" and e.type == t)
	if keep.is_empty(): return
	S.set_sel(keep); sfx("click"); buzz(8)

## Units of a selection that just got an order become (or stay) a squad.
func _squad_order(units: Array) -> void:
	if sel_src == "all": return
	var before := sq.matching(S, units)
	var n := sq.formed(S, units)
	if n == -1:
		if S.time - sq_full_t > 20: toast("Five squads already: order two together to merge them", "warn"); sq_full_t = S.time
	elif n > 0 and n != before:
		toast("Squad %d · %d units" % [n, sq.members(S, n).size()]); tut.ev("squad", n - 1)
	_squad_chips()

func _squad_chips() -> void:
	sq.prune(S)
	var lit := sq.matching(S, S.sel)
	for n in range(1, Squads.MAX + 1):
		var b = U.btn["sq%d" % n]
		var st := sq.status(S, n) if sq.find(n) != null else {}
		b.visible = not st.is_empty()
		b.set_state(st, lit == n)
	var all := S.ents.filter(func(e): return Squads.eligible(e) and not e.d.eng)
	U.btn.sq_all.visible = all.size() > 0
	U.btn.sq_all.set_state({"n": all.size()}, sel_src == "all" and S.sel.size() == all.size())
	var fr := sq.fresh(S)
	U.btn.sq_new.visible = fr.size() > 0
	U.btn.sq_new.set_state({"n": fr.size()}, sel_src == "new" and S.sel.size() == fr.size())

## LOOP for a kind of producer: it repeats its queue.
func toggle_loop(bt: String) -> void:
	if prod_cats(bt).is_empty(): return
	var lp: Dictionary = S.teams[0].get("loop", {}); S.teams[0].loop = lp
	lp[bt] = not lp.get(bt, false)
	toast(("Loop on: the %s repeats its queue" if lp[bt] else "Loop off: the %s stops after its queue") % D.BLD[bt].name)
	sfx("click"); refresh_panel(true); update_cmd()

## Structures that send what they make to a rally point.
func _rallies(b: Ent) -> bool:
	return b.d.get("door", false) or b.d.get("yard", false) or b.d.get("pad", false) or b.type == "mast"

## A short vibration on phones to confirm an order or a selection.
func buzz(ms: int) -> void:
	if OS.has_feature("mobile"): Input.vibrate_handheld(ms)

## While the panel is hidden its button lights up when a building is ready to place.
func _panel_alert() -> void:
	return   # no side panel to call out any more: the wheel hub says READY (radial controls, 2026-11-28)
	var ready: bool = not U.panel_open and S.teams.size() > 0 and S.teams[0].prod.bld.ready
	U.set_on(U.btn.panel, ready)
	if not U.panel_open:
		var t := "READY" if ready else "BUILD"
		if U.btn.panel.text != t: U.btn.panel.text = t; U.restyle(U.btn.panel)

# ---------------- host interface for the simulation ----------------
## A cutscene or broadcast footage runs on a cine sim: no HUD in it, so no toasts, radio, announcer or alert chimes
## (Guillaume 2026-11-30: no "units under attack" during the war scenes).
func _hud_quiet() -> bool:
	return S != null and S.cine

func toast(msg: String, kind := "") -> void:
	if _hud_quiet(): return
	U.toast(msg, kind)

func radio(who: String, line: String, warn := false, voice := "") -> void:
	if _hud_quiet(): return
	U.radio(who, line, warn, voice)

## The announcer (scripts/voice.gd): a spoken line for an event of the player's side. x, y: where it happens.
func say(key: String, x = null, y = null) -> void:
	if S == null or headless or _hud_quiet(): return
	A.say(key, Vector2(x, y) if x != null else null)

func sfx(n: String, x = null, y = null) -> void:
	if S == null or paused and n != "click": return
	if _hud_quiet() and n in ["alert", "ready", "siren", "place"]: return
	var big := n == "bigboom" or n == "siren" or n == "alert" or n == "ready"
	var pan := 0.0; var vol := 1.0
	if x != null:
		var p := V.w2s(x, y, S.h_at(x, y))
		var r := V.view_rect()
		var on := p.z > 0 and r.grow(40).has_point(Vector2(p.x, p.y))
		if not on and not big: return
		pan = (p.x / r.size.x * 2 - 1) * .8
		vol = max(.35, 1 - Vector2(p.x / r.size.x - .5, p.y / r.size.y - .5).length() * .9)
		if not on: vol = .4
	if n == "ack" and S.teams.size() and S.teams[0].fac != "vanguard": n = "ack_" + S.teams[0].fac
	# hit feedback: a blast in view jolts the camera a little (the louder, the harder)
	if x != null and vol > 0.45 and (n == "boom" or n == "bigboom"): V.kick((0.9 if n == "bigboom" else 0.4) * vol)
	A.play(n, pan, vol)

func on_world_changed() -> void:
	V.refresh_decor()

func on_sel_changed() -> void:
	if sel_src != "" and not S.sel.all(func(e): return sel_set.has(e)): sel_src = ""
	update_cmd()

func on_vision() -> void:
	V.upd_fog()

## An act break saved the battle (Sim.save_checkpoint).
func on_checkpoint(act_name: String) -> void:
	toast("Checkpoint: " + act_name, "gold")

## Defeat screen: back to the last act break instead of the mission start.
func retry_checkpoint() -> void:
	if not S.restore_checkpoint(): return
	U.show_overlay("")
	placing = null; amove = false; sw_aim = false; jump_aim = false; unload_aim = false; gest = null; ptrs.clear()
	sq.reset(); sel_src = ""; sel_set = []
	V.build_world(); S.update_vision()
	var hq = S.find_hq(0)
	var h = S._hero_alive(0)
	var c = hq if hq != null else h
	if c != null: V.center_on(c.x, c.y)
	_setup_producers(); ctx_key = ""; refresh_panel(true); update_cmd(); end_placing()
	paused = false; A.set_paused(false); A.music_start()
	toast("Back to the checkpoint: " + str(S.checkpoint.get("@act", "")), "gold")

## A mission trigger asks for a scene mid-mission ({"scene": id}). A "live" scene plays over the battle: the sim
## holds its AI, triggers and goals (S.hold), the player watches, then the camera and the HUD come back.
func play_scene(id: String) -> void:
	if headless or not Cutscenes.has(id) or cut.active or bc.active: return
	var sc := Cutscenes.scene(id)
	if not sc.get("live", false): return
	var back := [V.cam_x, V.cam_y, V.cam_z]
	placing = null; amove = false; sw_aim = false; jump_aim = false; unload_aim = false; gest = null; ptrs.clear()
	U.hud.visible = false; U.panel.visible = false
	S.hold = true
	cut.start(sc, Cutscenes.setup(S, sc), func():
		S.hold = false
		V.cam_x = back[0]; V.cam_y = back[1]; V.cam_z = back[2]; V.clamp_cam()
		U.hud.visible = true; U.panel.visible = true; V.panel_px = U.panel_px()
		ctx_key = ""; refresh_panel(true))

## A region opened (Sim.unlock_region): the fog lifts there at once.
func on_region(_id: String) -> void:
	V.upd_fog(); V.clamp_cam()

## The ground changed (Sim.change_terrain): redraw it.
func on_terrain() -> void:
	V.rebuild_terrain(); V.upd_fog(); vo_marks = Orders.landmarks(S, D)

func add_scorch(x: float, y: float, r: float) -> void:
	V.add_scorch(x, y, r)

func end_game(win: bool) -> void:
	var M = S.mission
	var en: String = D.FACS[S.teams[1].fac].name; var me: String = D.FACS[S.teams[0].fac].name
	U.btn.end_eye.text = (("Mission %d · %s %s" % [M.idx + 1, M.title, "complete" if win else "failed"]) if M else (en + " eliminated" if win else me + " base lost")).to_upper()
	U.btn.end_title.text = "VICTORY" if win else "DEFEAT"
	U.set_end_result(win)
	U.btn.end_why.text = S.end_why if (M and not win) else ""
	U.btn.end_why.visible = U.btn.end_why.text != ""
	U.set_debrief(M.get("debrief", {}).get("win" if win else "loss", []) if M else [])
	U.radio_q.clear()
	tut.stop()
	A.say("won" if win else "lost")
	if M and win: camp_save(M.camp, M.idx)
	var last: bool = M != null and M.idx == D.camp(M.camp).missions.size() - 1
	var sequel := _sequel(M.camp) if M else ""
	U.btn.next.visible = M != null and win and (not last or sequel != "")
	U.btn.next.text = ("BEGIN " + D.camp(sequel).name.to_upper()) if (last and sequel != "") else "NEXT MISSION"
	if last and win and sequel != "": toast("Campaign complete. %s is unlocked" % D.camp(sequel).name, "gold")
	U.btn.again.text = ("REPLAY" if win else "RETRY") if M else "PLAY AGAIN"
	U.btn.ckpt.visible = M != null and not win and S.has_checkpoint()
	if U.btn.ckpt.visible: U.btn.again.text = "FROM START"
	A.music_stop()
	U.set_end_stats([["Time", D.fmt(S.time)], ["Aurite mined", Sim._thousands(S.stats.mined)], ["Units trained", S.stats.built], ["Enemies destroyed", S.stats.killed], ["Losses", S.stats.lost]])
	get_tree().create_timer(1.2).timeout.connect(func(): U.show_overlay("end"))
	A.play("ready" if win else "alert")

# ---------------- game flow ----------------
## Progress per campaign: {"ashen": missions won, "vanguard": ...}. The old single-campaign save is ignored.
func _camp_file() -> Dictionary:
	if not FileAccess.file_exists("user://campaigns.json"): return {}
	var f := FileAccess.open("user://campaigns.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

func camp_prog(id: String) -> int:
	return int(_camp_file().get(id, 0))

func camp_save(id: String, i: int) -> void:
	var d := _camp_file()
	d[id] = max(int(d.get(id, 0)), i + 1)
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))

## The campaign that follows this one in the story, or "".
func _sequel(id: String) -> String:
	for i in D.CAMPAIGNS.size() - 1:
		if D.CAMPAIGNS[i].id == id: return D.CAMPAIGNS[i + 1].id
	return ""

## A campaign opens once the one before it is finished (unless it is "free").
func camp_open(id: String) -> bool:
	for i in range(1, D.CAMPAIGNS.size()):
		if D.CAMPAIGNS[i].id == id:
			if D.CAMPAIGNS[i].get("free", false): return true   # a side story: open from the start
			if camp_prog(id) > 0: return true   # already played (saves from before the story order changed)
			var prev: Dictionary = D.CAMPAIGNS[i - 1]
			return camp_open(prev.id) and camp_prog(prev.id) >= prev.missions.size()
	return true

## Opens the campaign screen scrolled to this campaign.
func pick_campaign(id: String) -> void:
	camp_id = id
	show_campaigns()

func _camp_rows() -> Array:
	return D.CAMPAIGNS.map(func(C): return {"C": C, "open": camp_open(C.id), "done": camp_prog(C.id)})

## The splash after the engine's plain boot screen: the title art in the player's story stage, then the menu.
func _boot_splash() -> void:
	U.build_splash(); U.set_stage(menu_stage()); U.show_overlay("splash")
	var o: Control = U.overlays.splash
	await get_tree().create_timer(1.8).timeout
	# fade onto the start menu, never onto the battlefield HUD behind the overlays
	if not o.visible: return
	U.overlays.start.visible = true
	var tw := create_tween(); tw.tween_property(o, "modulate:a", 0.0, 0.35)
	await tw.finished
	o.modulate.a = 1.0
	if U.overlays.splash.visible: U.show_overlay("start")

## Home-screen icon follows the menu stage (Android: launcher aliases switched by tools/android/IconSwap.java).
var _icon_stage := -1
func set_app_icon(st: int) -> void:
	if st == _icon_stage or OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"): return
	_icon_stage = st
	var sw = JavaClassWrapper.wrap("com.godot.game.IconSwap")
	if sw == null: return
	var ok = sw.apply(Engine.get_singleton("AndroidRuntime").getActivity(), st + 1)
	print("app icon stage ", st + 1, " ", ok)

## Menu art stage from the furthest point of the story the player has reached: grim once campaign III is open,
## cracked once campaign II reaches mission 5, pulpy before.
func menu_stage() -> int:
	if camp_open("choir"): return 2
	return 1 if camp_prog("vanguard") >= Campaign.CRACK or camp_prog("ashen") > 0 else 0

func show_start() -> void:
	tut.stop()
	U.set_stage(menu_stage())
	set_app_icon(menu_stage())
	if not camp_open(camp_id): camp_id = D.CAMPAIGNS[0].id
	# continue where the player is: the furthest open campaign that is not finished
	var cur: Dictionary = D.CAMPAIGNS[0]
	for C in D.CAMPAIGNS:
		if camp_open(C.id): cur = C
		if camp_open(C.id) and camp_prog(C.id) < C.missions.size(): cur = C; break
	camp_id = cur.id   # the Campaign tile opens the campaign list on the one the player is in
	var dn := mini(camp_prog(cur.id), cur.missions.size())
	var nxt: String = ("Next: " + cur.missions[dn].title) if dn < cur.missions.size() else "All won: replay any mission"
	U.set_camp_tile(nxt, "%s · %s  ·  %d of %d secured" % [cur.num, cur.name, dn, cur.missions.size()])
	U.set_camp_progress(cur.num, dn, cur.missions.size())
	U.show_overlay("start")
	paused = true
	A.music_for("menu"); A.music_start()

## Wipes campaign progress and watched cutscenes (the difficulty stays), back to the start of chapter I:
## the menu, the splash and the home screen icon follow on the next start screen.
func reset_progress() -> void:
	var d := {"_level": camp_level()}
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d)); f.close()
	camp_id = D.CAMPAIGNS[0].id
	U.set_stage(menu_stage())
	show_campaigns()
	U.toast("Progress reset")

## The start screen's Campaign tile: a new player (nothing played yet) goes straight to the first mission's briefing,
## everyone else to the campaign list.
func campaign_tile() -> void:
	var fresh := true
	for C in D.CAMPAIGNS:
		if camp_prog(C.id) > 0: fresh = false
	if fresh and not cine_seen(Cutscenes.opening_of(D.CAMPAIGNS[0].id)):
		camp_id = D.CAMPAIGNS[0].id; open_brief(0); return
	show_campaigns()

func show_campaigns() -> void:
	if not camp_open(camp_id): camp_id = D.CAMPAIGNS[0].id
	U.render_campaigns(_camp_rows(), camp_id)
	U.show_overlay("campaign")
	A.music_for("menu"); A.music_start()

func open_brief(i: int) -> void:
	brief_i = i
	var C := D.camp(camp_id)
	var m: Dictionary = C.missions[i]
	U.btn.br_eye.text = ("%s  //  Mission %d of %d" % [C.name, i + 1, C.missions.size()]).to_upper()
	U.btn.br_title.text = m.title.to_upper()
	U.btn.br_theatre.text = (m.theatre + "  ·  " + D.THEMES[m.map.theme].name).to_upper()
	U.btn.br_text.text = m.brief
	U.set_brief_heroes(m.heroes, C.fac)
	U.btn.br_obj.text = "\n".join(m.obj.map(func(o): return "•  " + o))
	U._seg_pick("level", camp_level())
	var ep: String = m.get("ep", "")
	U.btn.br_watch.visible = (ep != "" and cine_seen("ep:" + ep)) or cine_seen(Cutscenes.intro_of(camp_id, i))
	U.show_overlay("brief")

## Begin on the briefing: the campaign's opening the first time its first mission starts, then the episode's news and
## briefing and the mission's own intro, each only the first time (Retry and Begin again go straight to the battle;
## WATCH BRIEFING on the briefing plays them again, `story`). When the campaign's opening plays, it stands in for the
## episode's news (a new player's first start: prologue, briefing, battle). Skip on any of them goes straight to the
## battle (`intro_skip`, read by play_reel).
## The loading card goes up and is drawn first: building the scenes' worlds takes seconds on a phone, and without it
## the briefing just froze under the player's finger.
func begin_mission(story := false) -> void:
	if _starting: return
	_starting = true
	var C := D.camp(camp_id)
	if not headless:
		await loader.open("%s  //  Mission %d of %d" % [C.name, brief_i + 1, C.missions.size()], C.missions[brief_i].title)
	_starting = false
	var opt := {"mission": D.camp(camp_id).missions[brief_i], "level": camp_level()}
	A.music_for(D.camp(camp_id).fac); A.music_stop()   # the menu theme fades; the scenes and the mission start the campaign's
	intro_skip = false
	var plan := intro_plan(camp_id, brief_i, story)
	var ep: String = plan.ep
	if not headless:   # seen once begun, skipped or not: Retry goes straight to the battle
		if ep != "": _cine_mark("ep:" + ep)
		for r in plan.rest: _cine_mark(r)
	if ep != "" and bc.has_ep(ep) and not headless:
		# the campaign's opening, then the episode's news and briefing, then the mission's own intro
		play_reel(plan.first, func():
			if intro_skip: play(opt); return
			U.show_overlay(""); U.hud.visible = false; U.panel.visible = false
			stage_footage(ep)
			bc.play(ep, func():
				end_footage()
				U.hud.visible = true
				play_reel(plan.rest, func(): play(opt)), plan.kinds))
		return
	play_reel(plan.first + plan.rest, func(): play(opt))

## What plays before a mission: {"first": scenes before the broadcast (the campaign's opening), "ep": the episode
## ("" for none), "kinds": its parts, "rest": scenes after it (the mission's intro)}. Pure, for the tests.
func intro_plan(cid: String, i: int, story := false) -> Dictionary:
	var M: Dictionary = D.camp(cid).missions[i]
	var first: Array = []; var rest: Array = []
	var op := Cutscenes.opening_of(cid)
	if i == 0 and Cutscenes.has(op) and not cine_seen(op): first = Cutscenes.chain(op)
	var intro := Cutscenes.intro_of(cid, i)
	if Cutscenes.has(intro) and (story or not cine_seen(intro)): rest.append(intro)
	var ep: String = M.get("ep", "")
	if ep != "" and not story and cine_seen("ep:" + ep): ep = ""
	var kinds := ["brief"] if first.size() else ["news", "brief"]
	return {"first": first, "ep": ep, "kinds": kinds, "rest": rest}

## Skip on a cutscene or a broadcast before a mission: nothing else plays, the battle starts.
var intro_skip := false
func skip_intro() -> void:
	intro_skip = true

# ---------------- broadcast footage ----------------
## The news's battlefield shots (3D story scenes): a fight staged on the episode's own map, filmed by the game's view
## while the broadcast shows it through its screen. Empty when nothing is staged.
var footage := {}

func ep_mission(ep: String) -> Dictionary:
	for c in D.CAMPAIGNS:
		for m in c.missions:
			if m.get("ep", "") == ep: return m
	return {}

func stage_footage(ep: String) -> void:
	footage = {}
	var M := ep_mission(ep)
	if M.is_empty() or headless: return
	placing = null; amove = false; gest = null; ptrs.clear()
	S.new_game("normal", {"mission": M, "level": camp_level(), "cine": true, "bare": true})
	V.build_world(); V.panel_px = 0.0
	for R in S.regions.duplicate(): S.unlock_region(R.id)   # the whole ground shows, closed areas too
	# where: halfway from the player's landing toward the enemy (or the middle of the map), on open ground
	var a := Vector2(S.p0); var b: Vector2 = Vector2(S.e0) if S.e0 != null else Vector2(S.MW, S.MH) * 0.5
	var dir := (b - a).normalized() if b.distance_to(a) > 1.0 else Vector2.RIGHT
	var c := _open_tile(a.lerp(b, 0.5))
	var sides := [_open_tile(Vector2(c) - dir * 6.0), _open_tile(Vector2(c) + dir * 6.0)]
	var kinds := []
	for t in 2:
		var F: Dictionary = D.FACS.get(S.teams[t].fac, D.FACS.vanguard)
		var inf: Array = F.get("ai_inf", ["rifle"]); var veh: Array = F.get("ai_veh", [])
		kinds.append([[inf[0], 3], [inf[mini(1, inf.size() - 1)], 2]] + ([[veh[mini(1, veh.size() - 1)], 1]] if veh.size() else []))
	footage = {"c": c, "sides": sides, "kinds": kinds, "t": 0.0, "eye": Vector2(c), "units": [[], []], "marks": _plan_marks(M)}
	for t in 2: _footage_wave(t)
	S.update_vision()
	paused = false; A.set_paused(false)
	V.set_cine_look(true)
	footage_cam(0, 0.0, 1.0)

func _open_tile(p: Vector2) -> Vector2i:
	var q := Vector2i(clampi(int(p.x), 2, S.MW - 3), clampi(int(p.y), 2, S.MH - 3))
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := q + Vector2i(dx, dy)
				if S.passable(0, t.x, t.y) and S.passable(0, t.x + 1, t.y) and S.passable(0, t.x, t.y + 1): return t
	return q

## A side's squad walks in from its edge of the fight and attacks across it.
func _footage_wave(t: int) -> void:
	var sd: Vector2i = footage.sides[t]
	var us: Array = S.squad(t, footage.kinds[t], sd.x, sd.y)
	footage.units[t].append_array(us)
	var c: Vector2i = footage.c
	S.group_move(us, c.x * T + 16, c.y * T + 16, "amove")

func footage_tick(dt: float) -> void:
	footage.t += dt
	for t in 2:
		footage.units[t] = footage.units[t].filter(func(e): return e.alive)
		if footage.units[t].size() < 4 and fmod(footage.t, 3.0) < dt: _footage_wave(t)

## Films the fight: each battlefield shot (i) from its own side, drifting slowly, on the middle of the fighting.
func footage_cam(i: int, lt: float, dt: float) -> void:
	if footage.is_empty(): return
	var p := Vector2(); var n := 0
	for t in 2:
		for e in footage.units[t]:
			if e.alive: p += Vector2(e.x, e.y) / T; n += 1
	var at: Vector2 = p / n if n else Vector2(footage.c)
	footage.eye = (footage.eye as Vector2).lerp(at, minf(1.0, dt * 1.5))
	var dist := 6.5 + (i % 3) * 1.5 - lt * 0.15
	V.cam_x = footage.eye.x * T + 16; V.cam_y = footage.eye.y * T + 16; V.cam_z = 19.0 / maxf(1.0, dist)
	# look in toward the middle of the map, from a new angle each time, so open ground lies behind the fight
	var out: Vector2 = footage.eye - Vector2(S.MW, S.MH) * 0.5
	var base := rad_to_deg(atan2(out.x, out.y)) if out.length() > 3.0 else 35.0
	V.cine = {"yaw": deg_to_rad(base + [0.0, -40.0, 40.0][i % 3] + lt * 3.0), "pitch": deg_to_rad(30.0 + (i % 2) * 6.0), "strict": true, "cut": i}

## What the briefing's tactical map shows: where we start, the enemy's posts, and the objectives in order.
func _plan_marks(M: Dictionary) -> Dictionary:
	var posts: Array = []
	for pt in M.get("posts", []): posts.append({"at": pt.at, "tag": pt.get("tag", "")})
	if S.e0 != null: posts.append({"at": [S.e0.x, S.e0.y], "tag": "base"})
	var goals: Array = []
	for g in M.get("goals", []):
		var pts: Array = []
		if g.get("at") != null: pts.append(Vector2(g.at[0], g.at[1]))
		elif g.get("zones") != null and not g.zones.is_empty():
			for z in g.zones: pts.append(Vector2(z[0], z[1]))
		elif str(g.get("tag", "")) != "":
			for pt in posts:
				if pt.tag == g.tag: pts.append(Vector2(pt.at[0], pt.at[1]))
		elif g.get("k", "") == "kill" and S.e0 != null: pts.append(Vector2(S.e0))
		if pts.is_empty(): continue
		var m := Vector2()
		for q in pts: m += q
		goals.append({"at": m / pts.size(), "pts": pts, "label": g.get("label", g.get("tag", ""))})
	return {"p0": S.p0, "posts": posts, "goals": goals}

## The tactical map: the whole ground from high above, turning a little.
func map_cam(i: int, t: float, dt: float) -> void:
	if footage.is_empty(): return
	var mk: Dictionary = footage.marks
	var lo := Vector2(mk.p0); var hi := Vector2(mk.p0)
	for g in mk.goals:
		for q in g.pts: lo = lo.min(q); hi = hi.max(q)
	lo -= Vector2(5, 5); hi += Vector2(5, 7)
	var mid := (lo + hi) * 0.5
	var span := maxf(maxf(hi.x - lo.x, (hi.y - lo.y) * 1.78), 24.0)
	var dist := span * 1.0 + 4.0 - t * 0.3
	V.cam_x = mid.x * T + 16; V.cam_y = mid.y * T + 16; V.cam_z = 19.0 / maxf(1.0, dist)
	V.cine = {"yaw": deg_to_rad(-6.0 + (i % 2) * 12.0 + t * 1.2), "pitch": deg_to_rad(76.0), "fit": true}

func end_footage() -> void:
	if footage.is_empty(): return
	footage = {}
	V.cine = null; V.set_cine_look(false)

# ---------------- cutscenes ----------------
func cine_seen(id: String) -> bool:
	return (_camp_file().get("_seen", []) as Array).has(id)

func _cine_mark(id: String) -> void:
	var d := _camp_file(); var seen: Array = d.get("_seen", [])
	if seen.has(id): return
	seen.append(id); d["_seen"] = seen
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))

## Plays scenes one after the other (Skip ends only the current one), then calls done.
func play_reel(ids: Array, done: Callable) -> void:
	if ids.is_empty() or headless or intro_skip: done.call(); return
	start_cutscene(ids[0], func(): play_reel(ids.slice(1), done))

## Builds the scene's map and cast on the sim and hands the timeline to the cutscene player.
func start_cutscene(id: String, done: Callable) -> void:
	_cine_mark(id)
	var sc := Cutscenes.scene(id)
	var M: Dictionary = D.camp(sc.camp).missions[sc.map]
	A.music_for(D.camp(sc.camp).fac)   # the scene plays its campaign's music, not whatever played last
	placing = null; amove = false; sw_aim = false; jump_aim = false; unload_aim = false; gest = null; ptrs.clear()
	U.show_overlay(""); U.hud.visible = false; U.panel.visible = false
	S.new_game("normal", {"mission": M, "level": camp_level(), "cine": true, "bare": sc.get("bare", false)})
	V.build_world(); V.panel_px = 0.0
	for R in S.regions.duplicate(): S.unlock_region(R.id)   # a scene shows the whole ground: no darkened closed areas
	S.update_vision()
	paused = false; A.set_paused(false)
	_music_pending = true   # started by scene_shown, with the picture, not under the first frame's build
	cut.start(sc, Cutscenes.setup(S, sc), func():
		U.hud.visible = true; V.panel_px = U.panel_px()
		paused = true
		done.call())

## A scene's first frame is on screen (the cutscene player or the broadcast says so once it has been drawn): its sound
## starts now, and the loading card comes down.
func scene_shown() -> void:
	if _music_pending: _music_pending = false; A.music_start()
	loader.close()

## Replays a scene from the campaign screen, then comes back to it.
func watch_cutscene(id: String) -> void:
	if _starting: return
	intro_skip = false
	if not headless:
		_starting = true
		var sc := Cutscenes.scene(id)
		var nm := "Opening"
		for s in sc.get("shots", []):
			if s.has("title") and str(s.title[1]) != "": nm = s.title[1]; break
		await loader.open(D.camp(sc.camp).name, nm)
		_starting = false
	play_reel(Cutscenes.chain(id) if Cutscenes.has(id + "2") else [id], func(): A.music_stop(); show_campaigns())

## Campaign difficulty, kept with the campaign progress.
func camp_level() -> String:
	var l: String = str(_camp_file().get("_level", "normal"))
	return l if D.LEVELS.has(l) else "normal"

func set_camp_level(l: String) -> void:
	var d := _camp_file(); d["_level"] = l
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))

func next_mission() -> void:
	if brief_i >= D.camp(camp_id).missions.size() - 1 and _sequel(camp_id) != "":
		camp_id = _sequel(camp_id); open_brief(0); return
	open_brief(min(D.camp(camp_id).missions.size() - 1, brief_i + 1))

func play(opt: Dictionary) -> void:
	last_opt = opt
	intro_skip = false
	U.show_overlay("")
	new_game(opt.get("diff", diff), opt)
	paused = false
	if loader.visible: _close_loader_drawn()
	A.set_paused(false)

func new_game(d: String, opt: Dictionary) -> void:
	placing = null; amove = false; sw_aim = false; jump_aim = false; unload_aim = false; gest = null; ptrs.clear()
	sq.reset(); sel_src = ""; sel_set = []; sq_full_t = -99.0; obj_t = OBJ_SHOW; obj_gi = -1
	U.radio_q.clear(); U.radio_t = 0.0   # no radio from the last battle
	S.new_game(d, opt)
	diff = S.diff
	V.build_world()
	S.update_vision()
	V.cam_z = V.Z_PLAY
	V.center_on(S.p0.x * T + 16, (S.p0.y - 1) * T)
	if icons_for != S.teams[0].fac and not headless: render_icons(S.teams[0].fac)
	_setup_producers(); ctx_key = ""; peek = false; refresh_panel(true); update_cmd(); end_placing()
	_obj_vis()
	vo_setup()
	tut.start(S.mission)
	if S.mission: toast(S.mission.title, "gold")
	else:
		toast("Drag to move the map · swipe across your units to pick them", "gold")
		if Models.people_on() and not headless and OS.get_environment("AF_CROWD") == "1": _people_crowd()
		get_tree().create_timer(3.5).timeout.connect(func(): if S.time < 20 and not S.over: toast(("Grow a Garden beside the aurite: it earns, and it hatches your army" if S.lacks(0, "power") else "Build a " + D.BLD[S.tr_t(0, "power")].name + ", then a " + D.BLD[D.sub(S.teams[0].fac, "refinery")].name), "gold"))
	A.voice_start(S.teams[0].fac)
	A.music_for(S.teams[0].fac)   # campaign or skirmish: the army the player leads
	A.music_start()

func open_menu() -> void:
	if S.over: return
	paused = true; U.show_overlay("menu"); A.set_paused(true)

func resume() -> void:
	paused = false; U.show_overlay(""); A.set_paused(false)

func restart() -> void:
	play(last_opt)

func quit_to_menu() -> void:
	show_start()

func toggle_sound() -> void:
	A.muted = not A.muted; U.btn.sound.text = "SOUND: " + ("OFF" if A.muted else "ON")

func voice_label() -> String:
	return "VOICE: " + ("ON" if A.voice_on else "OFF")

## Pause menu: the announcer on or off, saved in prefs.
func toggle_voice() -> void:
	A.voice_on = not A.voice_on; U.btn.voice.text = voice_label()
	if not A.voice_on: A.voice.stop()
	var p := _load_prefs(); p.voice = A.voice_on; _save_prefs(p)

func gfx_label() -> String:
	return "GRAPHICS: " + GFX.NAMES[GFX.level].to_upper()

## Pause menu: next graphics level, saved in prefs, applied at once (materials, every model and the world rebuilt).
func cycle_gfx() -> void:
	GFX.level = GFX.next_level(GFX.level)
	var p := _load_prefs(); p.gfx = GFX.level; _save_prefs(p)
	U.btn.gfx.text = gfx_label()
	V.apply_gfx()
	if not headless: render_icons(icons_for)

func toggle_music() -> void:
	A.music_on = not A.music_on; U.btn.music.text = "MUSIC: " + ("ON" if A.music_on else "OFF")
	if A.music_on: A.music_start()
	else: A.music_stop()

func _notification(what: int) -> void:
	if cut and cut.active:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST: cut.skip()
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if tut.card_open: tut.close_card()
		elif U.overlays.units.visible: U.show_overlay(tut.man_back)
		elif U.overlays.menu.visible: resume()
		elif U.overlays.brief.visible: show_campaigns()
		elif U.overlays.manual.visible or U.overlays.campaign.visible or U.overlays.skirmish.visible: show_start()
		elif S.teams.size() and not S.over and not U.overlays.start.visible: open_menu()
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if S and S.teams.size() and not S.over and not paused and U.overlays.menu and not U.overlays.start.visible: open_menu()

# ---------------- panel ----------------
## A sub-tab of the selected producer (INF / VEH / AIR on a Landing Zone or a Garden).
func select_tab(cat: String) -> void:
	cur_tab = cat; ctx_key = ""; show_ctx(); sfx("click")

## The side panel follows the selection (Guillaume 2026-11-27: "build for workers, hire on barracks"):
## nothing selected or the Yard: structures · a producer: the units it makes · units: what they can do ·
## another building: its orders · an enemy: what it is. Items and tabs change only when the context does.
func show_ctx() -> void:
	if U == null or S.teams.is_empty(): return
	var sel: Array = S.sel.filter(func(e): return e.alive)
	var units: Array = sel.filter(func(e): return e.kind == "u" and e.team == 0)
	var b: Ent = null
	for e in sel:
		if e.kind == "b": b = e; break
	var key := "yard"; var cats := ["bld"]
	if not units.is_empty(): key = "u"; cats = []
	elif b != null and b.team != 0: key = "e%d" % b.id; cats = []
	elif sel.size() > 0 and b == null: key = "e%d" % sel[0].id; cats = []
	elif b != null and b.type != "hq":
		key = "b%d" % b.id; cats = prod_cats(b.type)
	if key != ctx_key:
		ctx_key = key
		if cats.size() > 1 and not cats.has(cur_tab): cur_tab = cats[0]
		var show: Array = cats if cats.size() <= 1 else [cur_tab]
		U.ctx_tabs.visible = cats.size() > 1
		for c in U.tabs:
			U.tabs[c].visible = cats.has(c); U.set_on(U.tabs[c], c == cur_tab)
		var bt: String = b.type if (b != null and key.begins_with("b")) else ""
		for k in U.items:
			var it = U.items[k]
			it.visible = show.has(it.cat) and S.avail(0, it.type) and (it.cat == "bld" or S.unit_from(0, it.type) == bt)
		U.grid_scroll.visible = not cats.is_empty()
		U.grid_scroll.scroll_vertical = 0
		refresh_panel(true)
	_ctx_head(key, b, units, sel)
	# a hidden panel peeks out while the selection has something in it to use
	U.ctx_box.visible = sel.size() > 0 and not U.type_btns.any(func(t): return t.visible)

## The panel header: what is selected, its health and one line about it.
func _ctx_head(key: String, b: Ent, units: Array, sel: Array) -> void:
	var kick := ""; var nm := ""; var sub := ""; var hp := -1.0
	if key == "yard":
		var hq := S.find_hq(0)
		var q: Dictionary = S.teams[0].prod.bld
		kick = "BUILD"; nm = D.BLD.hq.name.to_upper() if S.count(0, "hq") > 0 else "NO YARD"
		if hq != null and hq.type == "hq" and b != null: hp = hq.hp / hq.max_hp
		if q.ready: sub = D.BLD[q.cur].name + " is ready: drag it onto the map"
		elif q.cur != "": sub = "Building %s · %d%%" % [D.BLD[q.cur].name, int(q.prog * 100)]
		elif S.count(0, "hq") == 0: sub = "Without a Yard nothing new can be built"
		else: sub = "Tap a structure to start it"
	elif key == "u":
		var types := {}
		var tot := 0.0
		for u in units:
			types[u.type] = types.get(u.type, 0) + 1; tot += u.hp / u.max_hp
		hp = tot / units.size()
		kick = "SELECTED"
		if types.size() == 1:
			var d: Dictionary = units[0].d
			nm = d.name.to_upper() if units.size() == 1 else "%d × %s" % [units.size(), d.name.to_upper()]
		else: nm = "%d UNITS" % units.size()
		sub = sel_line(units[0]) if types.size() == 1 else ", ".join(types.keys().map(func(t): return "%s %d" % [D.UN[t].name, types[t]]))
	elif key.begins_with("e"):
		var e: Ent = sel[0] if b == null else b
		kick = "ENEMY" if e.team == 1 else ("NEUTRAL" if e.team > 1 else "ALLY")
		nm = e.d.name.replace(" ×4", "").to_upper(); hp = e.hp / e.max_hp
		sub = String(Tutor.TD.CARDS.get(e.type, {}).get("job", ""))
	else:
		var cats := prod_cats(b.type)
		kick = ("GROWS" if S.fac_of(0) == "choir" else ("DROPS" if b.type == "lz" else "TRAINS")) if not cats.is_empty() else "STRUCTURE"
		nm = b.d.name.replace(" ×4", "").to_upper(); hp = b.hp / b.max_hp
		sub = sel_line(b)
		if not cats.is_empty():
			var n := 0
			for c in cats: n += S.teams[0].prod[c].queue.filter(func(t): return S.unit_from(0, t) == b.type).size() + (1 if S.teams[0].prod[c].cur != "" and S.unit_from(0, S.teams[0].prod[c].cur) == b.type else 0)
			if n > 0: sub = "%d in queue · %s" % [n, sub]
			if S.teams[0].get("loop", {}).get(b.type, false): sub = "LOOP · " + sub
			var head: Array = cats.map(func(c): return S.teams[0].prod[c]).filter(func(q): return q.cur == "" and q.queue.size() > 0 and S.unit_from(0, q.queue[0]) == b.type)
			if head.any(func(q): return S.cap_full(0, q.queue[0])): sub = "UNIT CAP FULL · " + sub
	if U.ctx_kick.text != kick: U.ctx_kick.text = kick
	if U.ctx_name.text != nm:
		U.ctx_name.text = nm; U.ctx_name.add_theme_font_size_override("font_size", 15 if nm.length() <= 15 else (13 if nm.length() <= 18 else 11))
	if U.ctx_sub.text != sub: U.ctx_sub.text = sub
	U.ctx_sub.visible = sub != ""
	U.ctx_hp.visible = hp >= 0; U.ctx_hp.set_val(hp)

func click_item(cat: String, type: String) -> void:
	if S.teams.is_empty() or S.over: return
	var tm: Dictionary = S.teams[0]; var q: Dictionary = tm.prod[cat]; var d: Dictionary = D.def_of(type)
	if not S.has_req(0, d.req):
		toast("Requires " + " + ".join(S.req_of(0, d.req).map(func(r): return D.BLD[r].name)), "warn"); return
	if S.at_limit(0, type):
		toast(d.name + " is already in the field", "warn"); return
	if cat == "bld":
		if q.ready and q.cur == type: start_placing(type); return
		if q.cur != "":
			toast("Already building" if q.cur == type else "Busy building " + D.BLD[q.cur].name); return
		q.cur = type; q.prog = 0.0; q.paid = 0.0; q.ready = false; sfx("click"); tut.ev("order", type)
	else:
		if S.count(0, S.unit_from(0, type)) == 0:
			toast("Requires " + D.BLD[S.unit_from(0, type)].name, "warn"); return
		if q.queue.size() + (1 if q.cur != "" else 0) >= 9: return
		q.queue.append(type); sfx("click")
	refresh_panel(true)

func cancel_item(cat: String, type: String) -> void:
	if S.teams.is_empty(): return
	var tm: Dictionary = S.teams[0]; var q: Dictionary = tm.prod[cat]
	if cat == "bld":
		if q.cur == type:
			tm.credits += q.paid; q.cur = ""; q.prog = 0.0; q.paid = 0.0; q.ready = false
			if placing != null: end_placing()
			toast("Cancelled")
	else:
		var i: int = q.queue.rfind(type)
		if i >= 0: q.queue.remove_at(i)
		elif q.cur == type:
			tm.credits += q.paid; q.cur = ""; q.prog = 0.0; q.paid = 0.0
		toast("Cancelled")
	sfx("click"); refresh_panel(true)

func refresh_panel(_force := false) -> void:
	if S.teams.is_empty(): return
	var tm: Dictionary = S.teams[0]
	for k in U.items:
		var it = U.items[k]; var q: Dictionary = tm.prod[it.cat]; var d: Dictionary = D.def_of(it.type)
		var locked: bool = not S.has_req(0, d.req) or (it.cat != "bld" and S.count(0, S.unit_from(0, it.type)) == 0) or (d.lim > 0 and S.count(0, it.type) >= d.lim)
		var n := 0; var prog := 0.0; var ready := false
		if it.cat == "bld":
			if q.cur == it.type: prog = q.prog; ready = q.ready
		else:
			n = q.queue.count(it.type) + (1 if q.cur == it.type else 0)
			if q.cur == it.type: prog = q.prog
		# active from the moment it is ordered, even before any aurite is paid (prog still 0)
		var active: bool = q.cur == it.type or (it.cat != "bld" and q.cur == "" and q.queue.size() > 0 and q.queue[0] == it.type)
		it.locked = locked; it.n = n; it.prog = prog; it.is_ready = ready; it.active = active
		if it.visible: it.queue_redraw()
	for c in U.tabs:
		var q: Dictionary = tm.prod[c]
		U.tabs[c].get_meta("dot").visible = q.cur != "" or q.queue.size() > 0
	if ctx_key != "": show_ctx()
	var sw: Ent = null
	for e in S.ents:
		if e.alive and e.team == 0 and e.kind == "b" and e.d.sw: sw = e; break
	U.sw_box.visible = sw != null
	if sw:
		U.sw_name.text = sw.d.name.split(" ")[0].to_upper()
		U.sw_time.text = "READY" if sw.rdy else D.fmt(sw.d.charge - sw.ch)
	if S.mission: U.obj_l.text = S.obj_text() + tut.obj_extra()
	_obj_vis()
	_panel_alert()
	_prod_chips(tm)
	_squad_chips()

func hud_tick(dt: float) -> void:
	var tm: Dictionary = S.teams[0]
	shown_cr += (tm.credits - shown_cr) * min(1.0, dt * 8)
	if abs(tm.credits - shown_cr) < 1: shown_cr = tm.credits
	U.credits_l.text = Sim._thousands(int(shown_cr))
	U.power_l.text = "%d / %d" % [tm.pmade, tm.pused]
	var sp := S.surplus(0)  # Ashen: spare power speeds production and turrets
	if sp > 0.0: U.power_l.text += "  +%d%%" % int(round(sp * D.SURPLUS.prod * 100))
	var lp := S.low_power(0)
	U.power_bar.set_val(min(1.0, float(tm.pused) / tm.pmade if tm.pmade else 1.0), lp)
	U.power_l.add_theme_color_override("font_color", UI.C_BAD if lp else UI.C_FG)
	var pw := S.uses_power(0); var cm := S.cap_max(0); var cap_on: bool = D.rule(tm.fac, "cap")
	for c in U.power_parts: c.visible = pw
	var podf: bool = D.rule(tm.fac, "pods")
	# no base yet (cap 0, e.g. the first mission): no "8 / 0" in red, there is nothing to build against it
	for c in U.cap_parts: c.visible = podf or (cap_on and cm > 0)
	U.cap_parts[2].get_child(0).text = "PODS" if podf else "UNITS"
	if podf:
		var np := S.pods(0)
		U.cap_l.text = str(np)
		U.cap_l.add_theme_color_override("font_color", UI.C_BAD if np == 0 else UI.C_FG)
	elif cap_on:
		var cu := S.cap_used(0)
		U.cap_l.text = "%d / %d" % [cu, cm]
		U.cap_l.add_theme_color_override("font_color", UI.C_BAD if cu >= cm else UI.C_FG)
	if S.mission:
		if S.gi != obj_gi: obj_gi = S.gi; obj_t = OBJ_SHOW  # a new goal shows itself again
		if obj_t > 0:
			obj_t -= dt
			if obj_t <= 0: _obj_vis()
	panel_t -= dt
	if panel_t <= 0: panel_t = .12; refresh_panel(); _upg_btn(); _unit_btns()

# ---------------- placement ----------------
func start_placing(type: String) -> void:
	var d: Dictionary = D.BLD[type]; var vc := V.view_rect().get_center(); var c := V.s2w(vc.x, vc.y)
	var q: Dictionary = S.teams[0].prod.bld
	if d.kit and not q.left: q.left = d.kit
	placing = {"type": type, "tx": int(round(c.x / T - d.w / 2.0)), "ty": int(round(c.y / T - d.h / 2.0)), "ldx": 0, "ldy": 0}
	var best = null; var bd := 1e9
	for y in range(placing.ty - 8, placing.ty + 9):
		for x in range(placing.tx - 8, placing.tx + 9):
			if S.can_place(0, type, x, y, false):
				var dd: float = (x - placing.tx) * (x - placing.tx) + (y - placing.ty) * (y - placing.ty)
				if dd < bd: bd = dd; best = Vector2i(x, y)
	if best != null: placing.tx = best.x; placing.ty = best.y
	U.place_bar.visible = true; place_hint(); _fit_dock()
	tut.ev("placing")

## Drag a ready building out of the menu: it follows the finger, drawn GHOST_LIFT above it so the
## finger does not hide it, and is built where it is let go (if the spot is allowed).
func drag_build_start(type: String, p: Vector2) -> void:
	if placing == null or placing.type != type: start_placing(type)
	drag_build_move(p)

func _ghost_at(p: Vector2, lift: float) -> void:
	var w := V.s2w(p.x, p.y - lift); var d: Dictionary = D.BLD[placing.type]
	placing.tx = int(round(w.x / T - d.w / 2.0)); placing.ty = int(round(w.y / T - d.h / 2.0))

func drag_build_move(p: Vector2) -> void:
	if placing == null or not _in_view(p): return
	_ghost_at(p, GHOST_LIFT)

func drag_build_end(p: Vector2) -> void:
	if placing == null: return
	if not _in_view(p): return  # let go over the menu: stay in placing mode
	_ghost_at(p, GHOST_LIFT)
	if S.can_place(0, placing.type, placing.tx, placing.ty, false): confirm_place()
	else: toast("Can't build there · drag it or tap Build here", "warn")

func place_hint() -> void:
	var q: Dictionary = S.teams[0].prod.bld
	U.place_hint.text = ("Barrier: %d left · tap it to build" % q.left) if (placing != null and D.BLD[placing.type].kit) else "Drag to position · tap it to build"

func end_placing() -> void:
	placing = null; U.place_bar.visible = false; _fit_dock()

func confirm_place() -> void:
	if placing == null: return
	var q: Dictionary = S.teams[0].prod.bld
	if not S.can_place(0, placing.type, placing.tx, placing.ty, false):
		var pd: Dictionary = D.BLD[placing.type]
		if pd.onore: toast("A Deep Drill lands on an aurite field, inside Signal (the blue rings).", "warn")
		elif pd.shore: toast("It needs open water beside it.", "warn")
		elif pd.field: toast("A Garden roots beside living aurite, away from enemy buildings.", "warn")
		elif D.rule(S.fac_of(0), "place") == "hum": toast("Can't grow there. Stay inside the Hum (the green rings): a Garden carries it further.", "warn")
		elif D.rule(S.fac_of(0), "place") == "signal": toast("Can't land there. Stay inside Signal (the blue rings): a Signal Mast carries it further.", "warn")
		else: toast("Can't build there. Stay close to your base, off rock, water and aurite.", "warn")
		return
	var b := S.add_building(0, placing.type, placing.tx, placing.ty)
	S.clear_footprint(b)
	tut.ev("made", placing.type)
	for k in 8: S.parts.append({"k": "smoke", "x": b.tx * T + randf() * b.w * T, "y": (b.ty + b.h) * T - 4, "vx": (randf() - .5) * 30, "vy": -randf() * 10, "life": .8, "max": .8, "s": 5.0, "c": Color8(150, 140, 120)})
	sfx("place")
	if D.BLD[placing.type].kit:
		q.left -= 1
		if q.left > 0:
			var px: int = placing.tx; var py: int = placing.ty; var best = null; var bd := 1e9
			for dxy in [[1, 0], [0, 1], [-1, 0], [0, -1], [1, 1], [-1, 1], [1, -1], [-1, -1], [2, 0], [0, 2]]:
				if S.can_place(0, placing.type, px + dxy[0], py + dxy[1], false):
					var dd: float = dxy[0] * dxy[0] + dxy[1] * dxy[1] + (-1 if (placing.ldx == dxy[0] and placing.ldy == dxy[1]) else 0)
					if dd < bd: bd = dd; best = dxy
			if best != null:
				placing.tx = px + best[0]; placing.ty = py + best[1]; placing.ldx = best[0]; placing.ldy = best[1]
			place_hint(); refresh_panel(true); return
	q.cur = ""; q.ready = false; q.prog = 0.0; q.paid = 0.0; q.left = 0
	end_placing(); refresh_panel(true)

# ---------------- commands ----------------
## Pause menu: which side the buttons go (the other thumb keeps the map). Remembered between games.
func toggle_hand() -> void:
	U.left_hand = not U.left_hand; V.panel_left = U.left_hand
	U._place_hud(); V.panel_px = U.panel_px(); _hand_label(); sfx("click")
	var p := _load_prefs(); p.wheel = "left" if U.left_hand else "right"; _save_prefs(p)

func _hand_label() -> void:
	U.btn.hand.text = ("Wheel: left" if U.left_hand else "Wheel: right").to_upper()

func cmd_btn(k: String) -> void:
	match k:
		"sw":
			sw_aim = not sw_aim; sfx("click"); update_cmd()
			if sw_aim: tut.ev("aim")
		"amove":
			amove = not amove; update_cmd()
		"stop":
			for u in S.sel:
				if u.kind == "u":
					u.path = []; u.order = "none"; u.target = null; u.guard = Vector2(u.x, u.y); u.face = null; u.then = null
					if u.d.harv: u.hs = "idle"
		"desel": S.set_sel([])
		"hold", "nofire":
			var us := _my_units().filter(func(u): return u.d.dmg > 0)
			if us.is_empty(): return
			var on: bool = not us.all(func(u): return u.get(k))
			for u in us:
				u.set(k, on)
				if on and k == "hold": u.guard = Vector2(u.x, u.y)
				if on and k == "nofire" and u.auto: u.target = null; u.auto = false
			toast(("Holding ground: they fight only what is in reach" if on else "Free to chase again") if k == "hold" else ("Holding fire" if on else "Weapons free"))
			sfx("click"); update_cmd()
		"scatter":
			var us := _my_units()
			if us.is_empty(): return
			var c := Vector2()
			for u in us: c += Vector2(u.x, u.y)
			c /= us.size()
			for u in us:
				var dv := Vector2(u.x, u.y) - c
				if dv.length() < 4: dv = Vector2.from_angle(randf() * TAU)
				var to: Vector2 = Vector2(u.x, u.y) + dv.normalized().rotated(randf_range(-0.4, 0.4)) * T * randf_range(2.5, 3.5)
				S.group_move([u], clampf(to.x, T, D.WW - T), clampf(to.y, T, D.WH - T), "move")
			sfx("ack"); buzz(12); update_cmd()
		"home":
			var us := _my_units()
			var hq := S.find_hq(0)
			if us.is_empty() or hq == null: return
			var to: Vector2 = hq.rally if hq.rally != null else Vector2(hq.x, hq.y + T * 3)
			S.group_move(us, to.x, to.y, "move"); ring(to.x, to.y, Color("7fd68e"))
			sfx("ack"); buzz(12); update_cmd()
		"loop":
			var b: Ent = S.sel[0] if S.sel.size() else null
			if b == null or b.kind != "b" or b.team != 0 or prod_cats(b.type).is_empty(): return
			toggle_loop(b.type)
		"jump":
			jump_aim = not jump_aim; unload_aim = false; amove = false; sfx("click"); update_cmd()
		"unload":
			unload_aim = not unload_aim; jump_aim = false; amove = false; sfx("click"); update_cmd()
		"rally":
			rally_aim = not rally_aim; sfx("click"); update_cmd()
		"strip":
			var us := _my_units().filter(func(u): return u.d.get("scrap", false))
			if us.is_empty(): return
			var on: bool = not us.all(func(u): return u.strip)
			for u in us: u.strip = on
			toast("Strip every wreck for aurite" if on else "Revive wrecks that still hold together")
			sfx("click"); update_cmd()
		"fuse":
			var ids := S.sel.map(func(e): return e.id)
			var knot = S.fuse(0, S.sel)
			if knot == null: toast("Fusion needs %d Thralls" % D.HUM.fuse, "warn")
			else: sq.replace(ids.filter(func(i): return not S.ents.any(func(e): return e.id == i and e.alive)), knot); _squad_chips()
			update_cmd()
		"muster":
			if S.muster(0) == 0: toast("The Hearths have already answered this battle", "warn")
			update_cmd()
		"upgrade":
			var b: Ent = S.sel[0] if S.sel.size() else null
			if b == null or b.kind != "b" or b.team != 0: return
			if b.upg >= 0:
				S.cancel_upgrade(b); toast("Upgrade cancelled, aurite refunded"); sfx("click")
			else:
				var why := S.upg_block(b)
				if why != "": toast(why, "warn"); return
				S.start_upgrade(b); sfx("place")
				toast("Upgrading to " + D.UPG[b.type].name + ": " + D.UPG[b.type].say)
			update_cmd()
		"repair":
			var b: Ent = S.sel[0] if S.sel.size() else null
			if b == null or b.kind != "b": return
			if b.hp >= b.max_hp and not b.repairing: toast("Already at full strength"); return
			b.repairing = not b.repairing; sfx("click"); update_cmd()
		"sell":
			var b: Ent = S.sel[0] if S.sel.size() else null
			if b == null or b.kind != "b" or b.team != 0 or b.type == "hq": return
			var ref := S.sell(b)
			S.set_sel([]); toast("Sold for %d" % ref, "gold"); sfx("place"); refresh_panel(true)

## JOIN (the selection is a squad and fresh units wait) and the type chips of a mixed selection.
func _squad_cmd(units: Array) -> void:
	var n := sq.matching(S, S.sel) if units.size() == S.sel.size() else 0
	var fr := sq.fresh(S).size() if n else 0
	U.btn.join.visible = fr > 0
	if fr: U.btn.join.text = "JOIN +%d" % fr
	var by := {}; var order := []
	for u in units:
		if not by.has(u.type): by[u.type] = 0; order.append(u.type)
		by[u.type] += 1
	order.sort_custom(func(a, b): return by[a] > by[b])
	for i in U.type_btns.size():
		var b: Button = U.type_btns[i]
		b.visible = order.size() > 1 and i < order.size()
		if b.visible:
			var t: String = order[i]
			b.set_meta("type", t); b.text = "%d %s" % [by[t], String(D.UN[t].name).get_slice(" ", String(D.UN[t].name).get_slice_count(" ") - 1).to_upper()]   # count first: a long name clips, the count stays

func _my_units() -> Array:
	return S.sel.filter(func(e): return e.alive and e.kind == "u" and e.team == 0)

func update_cmd() -> void:
	if U == null: return
	var units: Array = S.sel.filter(func(e): return e.kind == "u")
	var combat := units.filter(func(u): return u.d.dmg > 0)
	U.btn.amove.visible = combat.size() > 0; U.btn.stop.visible = units.size() > 0; U.btn.desel.visible = S.sel.size() > 0
	var dt := ("%d PICKED" % units.size()) if units.size() > 1 else ""
	if U.btn.desel.text != dt: U.btn.desel.text = dt; U.restyle(U.btn.desel)
	var swb: Ent = null
	for e in S.ents:
		if e.alive and e.team == 0 and e.kind == "b" and e.rdy: swb = e; break
	U.btn.sw.visible = swb != null
	if swb: U.btn.sw.text = "PICK TARGET" if sw_aim else "LAUNCH " + swb.d.name.split(" ")[0].to_upper()
	var sb: Ent = S.sel[0] if (S.sel.size() == 1 and S.sel[0].kind == "b" and S.sel[0].team == 0) else null
	U.btn.repair.visible = sb != null; U.btn.sell.visible = sb != null and sb.type != "hq"
	if sb: U.set_on(U.btn.repair, sb.repairing)
	_upg_btn()
	if sb == null or not _rallies(sb): rally_aim = false
	U.btn.rally.visible = sb != null and _rallies(sb)
	U.set_on(U.btn.rally, rally_aim)
	U.btn.loop.visible = sb != null and not prod_cats(sb.type).is_empty()
	if U.btn.loop.visible: U.set_on(U.btn.loop, S.teams[0].get("loop", {}).get(sb.type, false))
	U.btn.muster.visible = sb != null and sb.d.get("muster", 0) > 0 and not S.teams[0].get("mustered", false)
	U.btn.fuse.visible = units.filter(func(u): return u.team == 0 and u.d.fuse != "").size() >= D.HUM.fuse
	_unit_btns()
	U.set_on(U.btn.amove, amove)
	_squad_cmd(units)
	show_ctx()
	_fit_dock()

## A hidden panel folds down to the dock, and goes away while the dock has nothing to show.
func _fit_dock() -> void:
	U.panel.visible = false
	var show: bool = placing == null
	U.wheel.visible = show; U.plates.visible = show

## Unit orders in the panel: stances for every army (Hold ground, Hold fire), Scatter, To base, then each army's own
## (Jump for Jump Troopers, Strip for Scrappers, Fuse for Thralls). A stance lights while every unit that fights has it.
func _unit_btns() -> void:
	var us := _my_units()
	var fighters := us.filter(func(u): return u.d.dmg > 0)
	for k in ["hold", "nofire"]:
		U.btn[k].visible = fighters.size() > 0
		U.set_on(U.btn[k], fighters.size() > 0 and fighters.all(func(u): return u.get(k)))
	U.btn.scatter.visible = us.size() > 0
	U.btn.home.visible = us.size() > 0 and S.find_hq(0) != null
	var jumpers := us.filter(func(u): return u.d.jump > 0)
	U.btn.jump.visible = jumpers.size() > 0
	if jumpers.size():
		var wait: float = jumpers.map(func(u): return u.jump_t - S.time).min()
		var cap := "JUMP" if wait <= 0 else "JUMP %ds" % ceili(wait)
		if U.btn.jump.cap != cap: U.btn.jump.cap = cap; U.btn.jump.queue_redraw()
		U.btn.jump.modulate.a = 1.0 if wait <= 0 else 0.55
	if jump_aim and jumpers.is_empty(): jump_aim = false
	U.set_on(U.btn.jump, jump_aim)
	# transports with someone aboard: UNLOAD (tap it, then where to set them down)
	var full := us.filter(func(u): return u.d.hold > 0 and u.pax.size() > 0)
	U.btn.unload.visible = full.size() > 0
	if full.size():
		var cap := "UNLOAD %d" % full.reduce(func(a, u): return a + u.pax.size(), 0)
		if U.btn.unload.cap != cap: U.btn.unload.cap = cap; U.btn.unload.queue_redraw()
	if unload_aim and full.is_empty(): unload_aim = false
	U.set_on(U.btn.unload, unload_aim)
	var scr := us.filter(func(u): return u.d.get("scrap", false))
	U.btn.strip.visible = scr.size() > 0
	U.set_on(U.btn.strip, scr.size() > 0 and scr.all(func(u): return u.strip))

## One line about a selected unit or building: what it does, or what is wrong with it. full: with its name first.
func sel_line(e: Ent, full := false) -> String:
	var d := e.d
	var nm: String = d.name.replace(" ×4", "")
	var t := ""
	if e.kind == "b":
		if e.team == 0 and not S.upg_def(e).is_empty():
			var u := S.upg_def(e)
			t = (("%d Pods · " % e.pods) if d.grow else "") + ("upgrading: " if e.upg >= 0 else "upgrade %d: " % u.cost) + u.say
		else: t = "RALLY on its ring sets where units gather" if (d.get("door", false) or d.get("yard", false) or d.get("pad", false) or e.type == "mast") else ("park vehicles beside it" if e.type == "repair" else "")
		if e.dorm: t = "DORMANT: too little living aurite near its Garden"
		elif d.grow and S.upg_def(e).is_empty(): t = "%d Pods · sings to the field around it" % e.pods
		elif d.thorn > 0: nm = "Thornglass"; t = "cuts infantry that touch it"
		elif e.dark: t = "NO SIGNAL: build a Signal Mast near it"
		elif e.dry: t = "field pumped dry: sell it and drill another"
		elif d.get("signal", 0.0) > 0 and S.fac_of(0) == "vanguard": t = "sends Signal %d tiles%s" % [int(d.signal), (", +%d Command" % d.capAdd) if e.type != "hq" else ""]
		elif d.get("dome", 0.0) > 0: t = "shield %d / %d over everything near it" % [int(e.sh), int(e.sh_max)]
	else:
		t = "tap aurite to mine" if d.harv else ("tap a wreck to revive or strip it" if d.get("scrap", false) else ("tap a building to capture or fix" if d.eng else ("heals nearby infantry" if d.heal else ("long range, blind up close" if d.minr > 0 else ("cloaks when it stands still" if d.cloak > 0 else ("jumps on long moves" if d.jump > 0 else ("sniffs out hidden units" if d.detect > 0 else ("what it sees takes +25%" if d.mark > 0 else ("slug goes through a whole line" if d.pierce else ("select %d and FUSE them into a Knot" % D.HUM.fuse if d.fuse != "" else ("its cry jams machines and drops shields" if d.cry > 0 else ("withers outside the Hum" if d.wither > 0 else ("mutated" if e.mut else ("mutates after %d kills" % D.HUM.mut if not d.mut.is_empty() else ""))))))))))))))
	if not full: return t
	return nm + (" · " + t if t != "" else "")

## The UPGRADE button of a selected building: its cost, its progress while it runs (tap again to cancel), dimmed while
## the requirement is missing (a tap says what is needed).
func _upg_btn() -> void:
	var b: Ent = S.sel[0] if (S.sel.size() == 1 and S.sel[0].kind == "b" and S.sel[0].team == 0) else null
	var u: Dictionary = S.upg_def(b) if b != null else {}
	U.btn.upgrade.visible = not u.is_empty()
	if u.is_empty(): return
	var cap: String = ("%d%% ✕" % int(b.upg * 100)) if b.upg >= 0 else "UPGRADE"
	if U.btn.upgrade.cap != cap: U.btn.upgrade.cap = cap; U.btn.upgrade.queue_redraw()
	U.set_on(U.btn.upgrade, b.upg >= 0)
	U.btn.upgrade.modulate.a = 0.55 if (b.upg < 0 and S.upg_block(b) != "") else 1.0

func ring(x: float, y: float, c: Color) -> void:
	S.parts.append({"k": "ring", "x": x, "y": y, "life": .5, "max": .5, "c": c})

# ---------------- picking ----------------
func pick(sx: float, sy: float, wx: float, wy: float) -> Ent:
	V.update_cam()
	var best: Ent = null; var bd := 1e9
	for e in S.ents:
		if not e.alive or e.kind != "u" or e.captive or e.intun > 0: continue
		if e.team != 0 and not S.visible_to_player(e): continue
		var h: float = S.h_at(e.x, e.y) + S.lift(e)
		var p := V.w2s(e.x, e.y, h + Models.uh(e.type) * .45)
		if p.z < 0: continue
		var q := V.w2s(e.x + T, e.y, h); var o := V.w2s(e.x, e.y, h); var ppt: float = abs(q.x - o.x)
		# generous: a fingertip is about 30 UI units wide, small infantry far less
		var rad: float = max(32.0, e.r / T * ppt * 1.8)
		if V.radar_on: rad = 14.0 if e.team == 0 else 20.0   # icons sit close together: tapping near your own should still order
		var dd := Vector2(p.x - sx, p.y - sy).length()
		if dd < rad and dd < bd: bd = dd; best = e
	if best: return best
	var rr := V.ray(sx, sy); var ro: Vector3 = rr[0]; var rn: Vector3 = rr[1]
	var bdist := 1e9; var bb: Ent = null
	for e in S.ents:
		if not e.alive or e.kind != "b" or not S.visible_to_player(e): continue
		var box := AABB(Vector3(e.tx, 0, e.ty), Vector3(e.w, D.BH[e.type], e.h))
		var hit = box.intersects_ray(ro, rn)
		if hit != null:
			var dd: float = (hit as Vector3).distance_to(ro)
			if dd < bdist: bdist = dd; bb = e
	if bb: return bb
	var tx := int(wx / T); var ty := int(wy / T)
	if not Sim.inb(tx, ty): return null
	var id: int = S.bmap[ty * D.MW + tx]
	if id and S.by_id.has(id):
		var b: Ent = S.by_id[id]
		if b.alive and S.visible_to_player(b): return b
	return null

func tap(sx: float, sy: float, right: bool) -> void:
	if S.teams.is_empty() or S.over: return
	var w := V.s2w(sx, sy); var wx := w.x; var wy := w.y
	if placing != null:
		var tx := int(floor(wx / T)); var ty := int(floor(wy / T)); var d: Dictionary = D.BLD[placing.type]
		if tx >= placing.tx and tx < placing.tx + d.w and ty >= placing.ty and ty < placing.ty + d.h: confirm_place()
		else:
			placing.tx = int(round(wx / T - d.w / 2.0)); placing.ty = int(round(wy / T - d.h / 2.0))
		return
	var hit := pick(sx, sy, wx, wy)
	if not right:
		var n := _badge_under(Vector2(sx, sy), hit)
		if n > 0: radar_badge(n); return
	if U.ring.docked != "" and not right:   # a tap outside a shortcut's menu closes it; on one of your structures it
		U.ring.toggle_dock(U.ring.docked)   # goes on to select it (its own half ring opens), else it does nothing more
		if hit == null or hit.team != 0 or hit.kind != "b": return
	var sel_u: Array = S.sel.filter(func(e): return e.kind == "u")
	if unload_aim and not right:
		unload_aim = false
		var nu := S.unload_order(sel_u.filter(func(u): return u.d.hold > 0), wx, wy)
		if nu > 0: ring(wx, wy, Color("7fd68e")); sfx("ack"); buzz(12)
		else: toast("Nowhere to land them there", "warn")
		update_cmd(); return
	if jump_aim and not right:
		jump_aim = false
		var n := 0
		for u in sel_u:
			if S.jump_to(u, wx, wy): n += 1
		if n > 0: ring(wx, wy, Color("7fd68e")); sfx("ack"); buzz(12); tut.ev("jump")
		else: toast("Jets still cooling down", "warn")
		update_cmd(); return
	if sw_aim and not right:
		var b: Ent = null
		for e in S.ents:
			if e.alive and e.team == 0 and e.kind == "b" and e.rdy: b = e; break
		sw_aim = false
		if b: S.launch_sw(b, wx, wy)
		update_cmd(); return
	if right:
		if sel_u.size(): command(hit, wx, wy, sel_u)
		else: S.set_sel([])
		return
	if hit != null and hit.team == 0:
		if hit.kind == "b" and hit.d.get("dock", false) and sel_u.any(func(u): return u.d.harv):
			for u in sel_u:
				if u.d.harv: u.hs = "ret"
			ring(hit.x, hit.y, Color("f0b93f")); return
		if hit.kind == "b" and hit.type == "repair" and sel_u.any(func(u): return u.d.armor != "inf"):
			S.group_move(sel_u.filter(func(u): return u.d.armor != "inf"), hit.x, hit.y, "move"); ring(hit.x, hit.y, Color("7fd68e")); sfx("click"); return
		if hit.kind == "b" and hit.hp < hit.max_hp and sel_u.any(func(u): return u.d.eng):
			S.eng_order(sel_u.filter(func(u): return u.d.eng), hit); ring(hit.x, hit.y, Color("7fd68e")); sfx("click"); return
		if hit.kind == "u" and hit.team == 0 and _board_tap(hit, sel_u): return
		if hit.kind == "u":
			var now := Time.get_ticks_msec()
			if last_tap.id == hit.id and now - last_tap.t < 380:
				# double-tap / double-click: every unit of that type on screen
				var same := S.ents.filter(func(e): return e.alive and e.kind == "u" and e.team == 0 and e.type == hit.type and V.on_screen(e.x, e.y))
				sel_src = ""; S.set_sel(same); last_tap.id = 0
				if same.size() > 1: toast("%d × %s" % [same.size(), hit.d.name])
				tut.ev("dbl")
			else:
				S.set_sel([hit]); last_tap = {"id": hit.id, "t": now}
			tut.ev("select", S.sel)
			buzz(8)
		else: S.set_sel([hit])
		sfx("click"); return
	if sel_u.size():
		command(hit, wx, wy, sel_u); return
	# a tap outside a structure's ring closes it (Guillaume 2026-11-28); its rally point is set through RALLY on the ring
	var sb: Ent = S.sel[0] if S.sel.size() else null
	if rally_aim and sb and sb.kind == "b" and _rallies(sb):
		rally_aim = false; sb.rally = Vector2(wx, wy); ring(wx, wy, Color("7fd68e")); sfx("click"); tut.ev("rally"); update_cmd(); return
	rally_aim = false
	S.set_sel([])

func command(hit: Ent, wx: float, wy: float, units: Array, face = null, width := 0.0) -> void:
	_squad_order(units)
	var combat := units.filter(func(u): return u.d.dmg > 0)
	var harvs := units.filter(func(u): return u.d.harv)
	var engs := units.filter(func(u): return u.d.eng)
	var others := units.filter(func(u): return u.d.dmg == 0 and not u.d.harv and not (u.d.eng and hit != null and hit.kind == "b" and hit.team != 0))
	var scr := units.filter(func(u): return u.d.scrap)
	var wk = S.wreck_at(wx, wy) if hit == null and scr.size() else null
	if wk != null:
		# Scrappers sent to a wreck: rebuild it while it holds together, otherwise strip it for aurite
		S.scrap_order(scr, wk); ring(wk.x, wk.y, Color("f0b93f")); sfx("click")
		toast("Reviving the " + D.UN[wk.type].name if (wk.intact >= D.WRECK.revive and not scr.all(func(u): return u.strip)) else "Stripping the wreck")
		units = units.filter(func(u): return not u.d.scrap)
		if units.is_empty(): update_cmd(); return
		combat = units.filter(func(u): return u.d.dmg > 0); harvs = units.filter(func(u): return u.d.harv); others = others.filter(func(u): return not u.d.scrap)
	if hit != null and hit.team != 0:
		if combat.size(): S.attack_order(combat, hit); ring(hit.x, hit.y, Color("ff5a52")); sfx("click")
		if hit.kind == "b" and engs.size(): S.eng_order(engs, hit); ring(hit.x, hit.y, Color("7fd68e")); sfx("click")
		if others.size(): S.group_move(others, hit.x, hit.y, "move")
		buzz(12); amove = false; update_cmd(); tut.ev("attack"); return
	var ti := clampi(int(wy / T), 0, D.MH - 1) * D.MW + clampi(int(wx / T), 0, D.MW - 1)
	if harvs.size() and S.ore[ti] > 0:
		for h in harvs: h.pref = ti; h.hs = "find"
		ring(wx, wy, Color("f0b93f"))
	elif harvs.size(): S.group_move(harvs, wx, wy, "move")
	if combat.size() or others.size():
		S.group_move(combat + others, wx, wy, "amove" if (amove and combat.size()) else "move", face, width)
		ring(wx, wy, Color("ff5a52") if amove else Color("7fd68e"))
		_no_way_across(combat + others, wx, wy)
	sfx("ack"); buzz(12); amove = false; update_cmd(); tut.ev("move")

## Transports (naval and air plan): with units picked, a tap on one of your transports sends them aboard; with only
## transports picked, a tap on one of your units fetches it. True when the tap was taken that way.
func _board_tap(hit: Ent, sel_u: Array) -> bool:
	if hit.d.hold > 0:
		var riders := sel_u.filter(func(u): return u != hit and S.bulk(u) > 0)
		if riders.is_empty(): return false
		var n := S.board_order(riders, hit)
		if n > 0:
			ring(hit.x, hit.y, Color("7fd68e")); sfx("ack"); buzz(12); toast("%d boarding the %s" % [n, hit.d.name])
		else: toast("No room aboard the " + hit.d.name, "warn")
		update_cmd(); return true
	var ts := sel_u.filter(func(u): return u.d.hold > 0)
	if ts.is_empty() or ts.size() != sel_u.size() or S.bulk(hit) <= 0: return false
	for t in ts:
		if S.board_order([hit], t) > 0:
			ring(hit.x, hit.y, Color("7fd68e")); sfx("ack"); buzz(12); toast(hit.d.name + " boarding the " + t.d.name)
			update_cmd(); return true
	toast("No room aboard", "warn"); update_cmd(); return true

## A move order that land units cannot walk to (water in the way): say so, and point at a transport if there is one.
func _no_way_across(units: Array, wx: float, wy: float) -> void:
	var gx := clampi(int(wx / T), 0, D.MW - 1); var gy := clampi(int(wy / T), 0, D.MH - 1)
	var gi := gy * D.MW + gx
	var walkers := units.filter(func(u): return not u.d.air and S.mob(u) == 0 and u.intun <= 0)
	var stuck := walkers.filter(func(u): return u.path.is_empty() or Vector2(u.path[-1].x - gx, u.path[-1].y - gy).length() > 4.0)
	if stuck.is_empty(): return
	if S.terr[gi] == D.ROCK: return   # a cliff tap: they go as near as they can, as before
	var t: Ent = null
	for e in S.ents:
		if e.alive and e.team == 0 and e.kind == "u" and e.d.hold > 0: t = e; break
	if S.terr[gi] == D.WATER and S.shal[gi] == 0 and stuck.size() == walkers.size():
		toast("They can't swim: " + (("tap the " + t.d.name + " to board it") if t != null else "pick a spot on land"), "warn"); return
	toast(("No way across: tap the " + t.d.name + " to board it") if t != null else "No way across from here: they need a transport", "warn")

func box_select(x0: float, y0: float, x1: float, y1: float) -> void:
	var us := _box_units(Vector2(x0, y0), Vector2(x1, y1))
	var cb := us.filter(func(u): return not u.d.harv)
	if cb.size(): us = cb
	sel_src = ""   # part of ALL or of a squad, picked by hand: its next order makes it a squad
	S.set_sel(us)
	if us.size(): sfx("click"); buzz(8); tut.ev("box"); tut.ev("select", us)

## A swipe that started on one of your units: every unit of yours within BRUSH of the finger's path from a to b is
## added to the pick, and the selection follows live (harvesters only when nothing else was swept).
func _paint(a: Vector2, b: Vector2, grew := false) -> void:
	V.update_cam()
	var rad := BRUSH_RADAR if V.radar_on else BRUSH
	for e in S.ents:
		if not e.alive or e.kind != "u" or e.team != 0 or e.captive or e.intun > 0 or gest.picked.has(e.id): continue
		var p3 := V.w2s(e.x, e.y, S.h_at(e.x, e.y) + S.lift(e) + (0.0 if V.radar_on else Models.uh(e.type) * .45))
		if p3.z < 0: continue
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p3.x, p3.y), a, b)
		if q.distance_to(Vector2(p3.x, p3.y)) < rad: gest.picked[e.id] = e; grew = true
	if V.radar_k() >= 0.5:
		# radar: sweeping over a squad's badge picks the whole squad
		for bd in rd.badges:
			var r: Rect2 = bd.rect
			var q := Geometry2D.get_closest_point_to_segment(r.get_center(), a, b)
			if not r.grow(4).has_point(q): continue
			for e in sq.members(S, bd.n):
				if e.intun <= 0 and not gest.picked.has(e.id): gest.picked[e.id] = e; grew = true
	if not grew: return
	var us: Array = gest.picked.values().filter(func(u): return u.alive)
	var cb := us.filter(func(u): return not u.d.harv)
	if cb.size(): us = cb
	sel_src = ""; S.set_sel(us); buzz(4)

func _box_units(a: Vector2, b: Vector2) -> Array:
	V.update_cam()
	var x0 := a.x; var y0 := a.y; var x1 := b.x; var y1 := b.y
	var r := Rect2(Vector2(min(x0, x1), min(y0, y1)), Vector2(abs(x1 - x0), abs(y1 - y0))).grow(6)
	return S.ents.filter(func(e):
		if not e.alive or e.kind != "u" or e.team != 0 or e.captive or e.intun > 0: return false
		var p := V.w2s(e.x, e.y, S.h_at(e.x, e.y) + .2 + S.lift(e))
		return p.z > 0 and r.has_point(Vector2(p.x, p.y)))

# ---------------- input ----------------
func _in_view(p: Vector2) -> bool:
	return V.view_rect().has_point(p)

func _unhandled_input(ev: InputEvent) -> void:
	if S.teams.is_empty() or paused or cut.active: return
	if ev is InputEventScreenTouch:
		if ev.pressed: _down(ev.index, ev.position, false, 0)
		else: _up(ev.index, ev.position, ev.canceled)
	elif ev is InputEventScreenDrag:
		_move(ev.index, ev.position)
	elif ev is InputEventMouseButton and ev.device != InputEvent.DEVICE_ID_EMULATION:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed: _zoom_at(ev.position, 1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.12)
			return
		if ev.pressed: _down(-1, ev.position, true, ev.button_index)
		else: _up(-1, ev.position, false)
	elif ev is InputEventMouseMotion and ev.device != InputEvent.DEVICE_ID_EMULATION:
		if ptrs.has(-1): _move(-1, ev.position)
		elif placing != null and _in_view(ev.position):
			var w := V.s2w(ev.position.x, ev.position.y); var d: Dictionary = D.BLD[placing.type]
			placing.tx = int(round(w.x / T - d.w / 2.0)); placing.ty = int(round(w.y / T - d.h / 2.0))
	elif ev is InputEventKey:
		var k: String = OS.get_keycode_string(ev.keycode).to_lower()
		keys[k] = ev.pressed
		if ev.pressed and not ev.echo and ev.keycode >= KEY_1 and ev.keycode <= KEY_5: squad_tap(ev.keycode - KEY_0)
		if ev.pressed and not ev.echo and (ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER): vo_type()
		if ev.pressed and ev.keycode == KEY_ESCAPE:
			if placing != null: end_placing()
			elif amove: amove = false; update_cmd()
			elif rally_aim: rally_aim = false; update_cmd()
			else: S.set_sel([])

func _zoom_at(p: Vector2, f: float) -> void:
	var w := V.s2w(p.x, p.y)
	V.cam_z *= f; V.clamp_cam()
	var w2 := V.s2w(p.x, p.y)
	V.cam_x += w.x - w2.x; V.cam_y += w.y - w2.y; V.clamp_cam()

func _down(id: int, p: Vector2, mouse: bool, button: int) -> void:
	if not _in_view(p): return
	if vo_card_tap(p): return
	if vo_listen and not mouse:
		vo_tap = V.s2w(p.x, p.y); ring(vo_tap.x, vo_tap.y, Color("8fd3ff")); return
	ptrs[id] = p
	if ptrs.size() == 2:
		var v := ptrs.values(); var a: Vector2 = v[0]; var b: Vector2 = v[1]
		var m := (a + b) / 2
		# the world point under the fingers' midpoint stays under it: moving both fingers pans the map;
		# spreading them zooms, but only past a dead zone so a two-finger pan does not drift the zoom
		gest = {"mode": "pinch", "d0": max(1.0, a.distance_to(b)), "z0": V.cam_z, "w": V.s2w(m.x, m.y), "zoom": false, "upd": {}}
		_clear_preview(); return
	if ptrs.size() > 2: return
	gest = {"mode": "pending", "s": p, "e": p, "l": p, "mouse": mouse, "btn": button, "t0": Time.get_ticks_msec()}
	if mouse and (button == MOUSE_BUTTON_MIDDLE or button == MOUSE_BUTTON_RIGHT): gest.mode = "rpending"
	elif not mouse and placing == null:
		# a finger that lands on one of your units swipes them up if it moves; elsewhere it drags the map
		var w := V.s2w(p.x, p.y); var h := pick(p.x, p.y, w.x, w.y)
		gest.own = h != null and h.team == 0 and h.kind == "u"
		# radar: a squad badge counts as that squad's units (tap picks it, a swipe from it starts with it)
		gest.badge = _badge_under(p, h)
		if gest.badge > 0: gest.own = true

func _sel_movers() -> Array:
	return S.sel.filter(func(e): return e.kind == "u" and not e.d.harv)

func _move(id: int, p: Vector2) -> void:
	if not ptrs.has(id): return
	ptrs[id] = p
	if gest == null: return
	if gest.mode == "pinch":
		if ptrs.size() < 2: return
		var v := ptrs.values(); var a: Vector2 = v[0]; var b: Vector2 = v[1]
		var m := (a + b) / 2
		var dd: float = max(1.0, a.distance_to(b))
		# fingers report one at a time: judge the spread only once both have moved, or a fast pan
		# (one finger ahead of the other) looks like a pinch
		gest.upd[id] = true
		if not gest.zoom and gest.upd.size() >= 2:
			gest.upd = {}
			if abs(dd / gest.d0 - 1) > .12: gest.zoom = true; gest.d0 = dd; gest.z0 = V.cam_z
		if gest.zoom: V.cam_z = gest.z0 * dd / gest.d0; V.clamp_cam()
		var w2 := V.s2w(m.x, m.y); V.cam_x += gest.w.x - w2.x; V.cam_y += gest.w.y - w2.y; V.clamp_cam()
		return
	# a finger wobbles more than a mouse: a touch must travel further before a tap turns into a drag
	var moved: bool = p.distance_to(gest.s) > (9.0 if gest.mouse else 14.0)
	if gest.mode == "pending" and moved:
		if gest.mouse: gest.mode = "box"
		elif placing != null:
			gest.mode = "ghost"; gest.g0 = Vector2(placing.tx, placing.ty); gest.w0 = V.s2w(gest.s.x, gest.s.y)
		elif gest.get("own", false):
			gest.mode = "paint"; gest.picked = {}; gest.trail = [gest.s]
			for e in (sq.members(S, gest.badge) if gest.get("badge", 0) > 0 else []):
				if e.intun <= 0: gest.picked[e.id] = e
			_paint(gest.s, gest.s, true)
		else: gest.mode = "pan"   # radar too: the same finger does the same thing at every zoom
	elif gest.mode == "rpending" and moved:
		gest.mode = "face" if (gest.btn == MOUSE_BUTTON_RIGHT and _sel_movers().size() and placing == null) else "pan"
		if gest.mode == "face": gest.from = V.s2w(gest.s.x, gest.s.y)
	match gest.mode:
		"pan":
			var a := V.s2w(gest.l.x, gest.l.y); var b := V.s2w(p.x, p.y)
			V.cam_x += a.x - b.x; V.cam_y += a.y - b.y; V.clamp_cam()
		"box": gest.e = p
		"paint":
			_paint(gest.l, p); gest.e = p
			if gest.trail.back().distance_to(p) > 6: gest.trail.append(p)
			if gest.trail.size() > 48: gest.trail.pop_front()
		"ghost":
			# the building moves with the finger from where it was, so it can be dragged from below without hiding it
			var dw: Vector2 = (V.s2w(p.x, p.y) - gest.w0) / T
			placing.tx = int(gest.g0.x + round(dw.x)); placing.ty = int(gest.g0.y + round(dw.y))
		"face":
			gest.e = p
			_face_preview()
	if gest.mouse and placing != null and gest.mode != "pan":
		var w := V.s2w(p.x, p.y); var d: Dictionary = D.BLD[placing.type]
		placing.tx = int(round(w.x / T - d.w / 2.0)); placing.ty = int(round(w.y / T - d.h / 2.0))
	gest.l = p

func _face_params():
	var from: Vector2 = gest.from; var to := V.s2w(gest.e.x, gest.e.y)
	if from.distance_to(to) < T * 0.6: return null
	return {"from": from, "to": to, "ang": atan2(to.y - from.y, to.x - from.x) - PI / 2, "width": from.distance_to(to) / T}

## The drag line is the front of the formation; the troops face across it (left of the drag direction, so a left-to-right drag faces up the screen).
func _face_preview() -> void:
	var fp = _face_params()
	if fp == null: _clear_preview(); return
	var movers := _sel_movers()
	var mid: Vector2 = (fp.from + fp.to) / 2
	var plan := S.plan_formation(movers, mid.x, mid.y, fp.ang, fp.width)
	preview_slots = plan.map(func(p): return p[1])
	pv_from = fp.from; pv_to = fp.to

func _clear_preview() -> void:
	preview_slots = []; pv_from = null; pv_to = null

func _up(id: int, p: Vector2, cancel: bool) -> void:
	if not ptrs.has(id): return
	ptrs.erase(id)
	if gest == null: return
	if gest.mode == "pinch":
		if ptrs.is_empty(): gest = null
		else: gest.mode = "dead"
		return
	if gest.mode == "dead":
		if ptrs.is_empty(): gest = null
		return
	if cancel: gest = null; _clear_preview(); return
	match gest.mode:
		"pending": tap(p.x, p.y, false)
		"rpending":
			if placing != null: end_placing()
			elif gest.btn == MOUSE_BUTTON_RIGHT: tap(p.x, p.y, true)
		"paint":
			_paint(gest.l, p)
			if S.sel.size(): sfx("click"); buzz(8); tut.ev("box"); tut.ev("select", S.sel)
		"box":
			var sz: Vector2 = (gest.e - gest.s).abs()
			if not gest.mouse and _box_units(gest.s, gest.e).is_empty():
				# an empty box from a finger keeps the selection; a short one was a shaky tap
				if sz.x < 48 and sz.y < 48: tap(gest.s.x, gest.s.y, false)
			else: box_select(gest.s.x, gest.s.y, gest.e.x, gest.e.y)
		"face":
			var fp = _face_params()
			var units := S.sel.filter(func(e): return e.kind == "u")
			if fp == null: tap(gest.s.x, gest.s.y, gest.mouse)
			elif units.size():
				var mid: Vector2 = (fp.from + fp.to) / 2
				command(null, mid.x, mid.y, units, fp.ang, fp.width)
	gest = null; _clear_preview()

func key_pan(dt: float) -> void:
	var s := 700.0 / V.cam_z * dt; var mv := false
	if keys.get("a", false) or keys.get("left", false): V.cam_x -= s; mv = true
	if keys.get("d", false) or keys.get("right", false): V.cam_x += s; mv = true
	if keys.get("w", false) or keys.get("up", false): V.cam_y -= s; mv = true
	if keys.get("s", false) or keys.get("down", false): V.cam_y += s; mv = true
	if mv: V.clamp_cam()

## While a Vanguard prefab is being placed: the edge of every Signal source, so the player sees where it may land.
func _draw_signal(c: Control) -> void:
	for b in S.ents:
		if not (b.alive and b.kind == "b" and b.team == 0 and b.d.signal > 0): continue
		var pts := PackedVector2Array(); var gh: float = S.h_at(b.x, b.y) + .08
		for i in 49:
			var a := TAU * i / 48.0
			var q := V.w2s(b.x + cos(a) * b.d.signal * T, b.y + sin(a) * b.d.signal * T, gh)
			if q.z < 0: pts = PackedVector2Array(); break
			pts.append(Vector2(q.x, q.y))
		if pts.size() > 2: c.draw_polyline(pts, Color(0.5, 0.9, 1.0, 0.55), 2.0, true)

## While a Choir growth is being placed: the edge of the Hum.
func _draw_hum(c: Control) -> void:
	for b in S.hums[0]:
		if not b.alive: continue
		var pts := PackedVector2Array(); var gh: float = S.h_at(b.x, b.y) + .08
		for i in 49:
			var a := TAU * i / 48.0
			var q := V.w2s(b.x + cos(a) * b.d.hum * T, b.y + sin(a) * b.d.hum * T, gh)
			if q.z < 0: pts = PackedVector2Array(); break
			pts.append(Vector2(q.x, q.y))
		if pts.size() > 2: c.draw_polyline(pts, Color(0.55, 1.0, 0.65, 0.55), 2.0, true)

# ---------------- HUD drawing ----------------
func draw_hud(c: Control) -> void:
	if S.teams.is_empty() or U.overlays.start.visible:
		U.radar_tint.visible = false; return
	var f: Font = U.f_disp
	var rk := V.radar_k()
	U.radar_tint.visible = rk > 0.0
	if rk > 0.0: (U.radar_tint.material as ShaderMaterial).set_shader_parameter("k", rk)
	rd.draw(c, self, rk)
	for e in S.ents:
		if V.radar_on: break   # radar: icons and badges instead of health bars
		if not e.alive or not (e.sel or e.hit_t > 0 or (e.sh_max > 0 and e.sh < e.sh_max) or (e.kind == "b" and (e.repairing or e.dorm or (e.upg >= 0 and e.team == 0)))): continue
		if e.team != 0 and not S.visible_to_player(e): continue
		var is_b: bool = e.kind == "b"
		var top: float = D.BH[e.type] + .25 if is_b else Models.uh(e.type) + .15 + S.lift(e)
		var p := V.w2s(e.x, e.y, S.h_at(e.x, e.y) + top)
		if p.z < 0: continue
		var q := V.w2s(e.x + T, e.y, S.h_at(e.x, e.y) + top); var ppt: float = abs(q.x - p.x)
		var w: float = max(24.0, e.w * ppt * .85) if is_b else max(18.0, e.r / T * 2 * ppt + 8)
		var x := p.x - w / 2; var y := p.y - 4; var fr: float = max(0.0, e.hp / e.max_hp)
		_hp_bar(c, Rect2(x, y, w, 4 if is_b else 3), fr, D.MINI_COL[e.team] if e.team < D.MINI_COL.size() else Color.WHITE, is_b)
		if e.sh_max > 0:
			# Aegis shield: a thin bright bar over the hull bar
			c.draw_rect(Rect2(x - 1, y - 4, w + 2, 4), Color(0, 0, 0, .75)); c.draw_rect(Rect2(x, y - 3, w * e.sh / e.sh_max, 2), Color("9ff3ff"))
		if is_b and e.dark and e.team == 0 and (e.dorm or sin(S.time * 5) > -0.3):
			c.draw_string(U.f_disp7, Vector2(p.x - 28, y - 8), "DORMANT" if e.dorm else "NO SIGNAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ff6a5a"))
		if e.kind == "u" and e.d.harv and e.sel:
			c.draw_rect(Rect2(x - 1, y + 4, w + 2, 4), Color(0, 0, 0, .75)); c.draw_rect(Rect2(x, y + 5, w * e.load / D.HARV_CAP, 2), Color("f0b93f"))
		if is_b and e.upg >= 0 and (e.team == 0 or e.sel):
			c.draw_rect(Rect2(x - 1, y + 5, w + 2, 4), Color(0, 0, 0, .75)); c.draw_rect(Rect2(x, y + 6, w * e.upg, 2), Color("f0b93f"))
		if is_b and e.repairing:
			c.draw_string(U.f_disp7, Vector2(p.x - 5, y - 5 + sin(S.time * 6) * 2), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("7fd68e"))
	if placing != null and D.rule(S.fac_of(0), "place") == "signal": _draw_signal(c)
	if D.rule(S.fac_of(0), "place") == "hum" and (placing != null or S.sel.any(func(e): return e.team == 0 and e.d.get("hum", 0.0) > 0)): _draw_hum(c)
	_draw_mission_marks(c)
	_draw_vo(c)
	# floating "+N" aurite numbers (refinery deliveries, sales)
	for p in S.parts:
		if p.k != "txt": continue
		var fr: float = p.life / p.max
		var q: Vector3 = V.w2s(p.x, p.y, S.h_at(p.x, p.y) + p.h + (1 - fr) * .8)
		if q.z < 0: continue
		var col: Color = p.c; col.a = min(1.0, fr * 2.2)
		var tw: float = f.get_string_size(p.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		c.draw_string_outline(f, Vector2(q.x - tw / 2, q.y), p.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, .7 * col.a))
		c.draw_string(f, Vector2(q.x - tw / 2, q.y), p.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
	if gest != null and gest.mode == "box":
		var r := Rect2(Vector2(min(gest.s.x, gest.e.x), min(gest.s.y, gest.e.y)), Vector2(abs(gest.e.x - gest.s.x), abs(gest.e.y - gest.s.y)))
		c.draw_rect(r, Color(.5, .84, .56, .12)); c.draw_rect(r, Color("7fd68e"), false, 1.5)
	if gest != null and gest.mode == "paint" and gest.trail.size() > 0:
		# the swipe's brush: a soft wide stroke behind the finger
		var pts := PackedVector2Array(gest.trail + [gest.e])
		if pts.size() > 1: c.draw_polyline(pts, Color(.94, .77, .33, .28), (BRUSH_RADAR if V.radar_on else BRUSH) * 2.0, true)
		c.draw_circle(gest.e, 10, Color(1, .88, .54, .6))
	if sw_aim: _order_banner(c, "launch", "SUPERWEAPON: TAP A TARGET", Color(.94, .73, .25))
	elif amove: _order_banner(c, "atk", "ATTACK-MOVE: TAP A DESTINATION", Color(.95, .32, .28))
	elif jump_aim: _order_banner(c, "jump", "JUMP: TAP WHERE TO LAND", Color(.56, .84, .48))
	elif unload_aim: _order_banner(c, "unload", "UNLOAD: TAP WHERE TO SET THEM DOWN", Color(.56, .84, .48))
	elif rally_aim: _order_banner(c, "move", "RALLY: TAP WHERE NEW UNITS GATHER", Color(.56, .84, .48))
	elif gest != null and gest.mode == "face" and pv_from != null: _order_banner(c, "form", "RELEASE TO FORM UP FACING THIS WAY", Color(.56, .84, .48))

## Health bar over a unit or building: dark frame, team-coloured cap, fill from green to red, quarter ticks.
func _hp_bar(c: Control, r: Rect2, fr: float, team: Color, big: bool) -> void:
	c.draw_rect(r.grow(1.5), Color(0, 0, 0, .78))
	c.draw_rect(r, Color(0.12, 0.13, 0.1, 0.9))
	var col := Color("8fcf7a") if fr > .6 else (Color("f0c23f") if fr > .3 else Color("ff5a52"))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * fr, r.size.y)), col)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * fr, 1)), col.lightened(0.35))
	if r.size.x >= 30:
		var n := 8 if big and r.size.x > 70 else 4
		for i in range(1, n): c.draw_rect(Rect2(r.position.x + r.size.x * i / n, r.position.y, 1, r.size.y), Color(0, 0, 0, .55))
	c.draw_rect(Rect2(r.position.x - 1.5, r.position.y - 1.5, 3, r.size.y + 3), team)

## A plate at the bottom centre naming the order the next tap gives.
func _order_banner(c: Control, g: String, txt: String, col: Color) -> void:
	var vr := V.view_rect(); var f: Font = U.f_disp
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var w := tw + 52; var r := Rect2(maxf(8.0, vr.size.x / 2 - w / 2), vr.end.y - U.ins_b - 48, w, 32)
	c.draw_style_box(UI.cut(Color(0.055, 0.062, 0.045, 0.9), Color(col, 0.8), 1, 8, 0), r)
	c.draw_rect(Rect2(r.position.x, r.position.y + 8, 3, r.size.y - 8), col)
	UI.glyph(c, g, Rect2(r.position.x + 14, r.position.y + 8, 16, 16), col)
	c.draw_string(f, Vector2(r.position.x + 38, r.position.y + 21), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col.lightened(0.3))

## Campaign markers over the 3D view: hero chevrons, prisoners, convoy trucks, targets, objective labels.
func _draw_mission_marks(c: Control) -> void:
	if S.mission == null: return
	var f: Font = U.f_disp7
	var g = S.goal()
	var tg: Array = S.goal_targets(g) if g != null and (g.k == "kill" or g.k == "capture") else []
	for e in S.ents:
		if not e.alive: continue
		var hero: bool = e.kind == "u" and e.d.hero
		if not (hero or e.captive or e.tag == "vip" or tg.has(e)): continue
		if e.team != 0 and not S.visible_to_player(e): continue
		if e.captive and S.vis[int(e.y / T) * D.MW + int(e.x / T)] == 0: continue
		var top: float = (D.BH[e.type] + .55) if e.kind == "b" else (Models.uh(e.type) + .5 + S.lift(e))
		var p := V.w2s(e.x, e.y, S.h_at(e.x, e.y) + top)
		if p.z < 0: continue
		var bob := sin(S.time * 4 + e.id) * 2
		if e.captive:
			c.draw_string_outline(f, Vector2(p.x - 4, p.y + bob), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, .8))
			c.draw_string(f, Vector2(p.x - 4, p.y + bob), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("f0b93f"))
		elif tg.has(e):
			var col := Color("ff5a52") if g.k == "kill" else Color("f0b93f")
			var q := Vector2(p.x, p.y - 4 + bob)
			c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -9), q + Vector2(7, 0), q + Vector2(0, 9), q + Vector2(-7, 0)]), Color(0, 0, 0, .6))
			c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(5, 0), q + Vector2(0, 7), q + Vector2(-5, 0)]), col)
		elif hero:
			var col: Color = Color("f0b93f") if e.team == 0 else Color("ff5a52")
			var q := Vector2(p.x, p.y + bob * .5)
			for k in 2:
				var o := Vector2(0, k * 5)
				c.draw_polyline(PackedVector2Array([q + o + Vector2(-7, -3), q + o + Vector2(0, 3), q + o + Vector2(7, -3)]), Color(0, 0, 0, .7), 4)
				c.draw_polyline(PackedVector2Array([q + o + Vector2(-7, -3), q + o + Vector2(0, 3), q + o + Vector2(7, -3)]), col, 2)
		else:
			c.draw_rect(Rect2(p.x - 4, p.y - 4 + bob * .5, 8, 8), Color(0, 0, 0, .7))
			c.draw_rect(Rect2(p.x - 3, p.y - 3 + bob * .5, 6, 6), Color("e4ebee"))
	for m in S.marks():
		var q := V.w2s(m[0] * T + 16, m[1] * T + 16, S.h_at(m[0] * T + 16, m[1] * T + 16) + 1.6)
		if q.z < 0 or g == null or g.label == "": continue
		var txt: String = g.label.to_upper()
		var tw: float = U.f_disp.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		c.draw_string_outline(U.f_disp, Vector2(q.x - tw / 2, q.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, .75))
		c.draw_string(U.f_disp, Vector2(q.x - tw / 2, q.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f0b93f"))

# ---------------- build icons ----------------
func render_icons(fac: String) -> void:
	icons_for = fac
	var vp := SubViewport.new(); vp.size = Vector2i(112, 88); vp.own_world_3d = true; vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new(); cam.fov = 30; vp.add_child(cam)
	var l := DirectionalLight3D.new(); l.light_energy = 1.0; vp.add_child(l); l.position = Vector3(-3, 6, 4); l.look_at(Vector3.ZERO)
	var env := Environment.new(); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("c8cfd6"); env.ambient_light_energy = .9
	env.background_mode = Environment.BG_CLEAR_COLOR
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	Models.material.set_shader_parameter("fog_on", 0.0)
	var dir := Vector3(.75, .75, 1).normalized()
	for k in U.items:
		var it = U.items[k]
		var m := Models.get_model("b" if it.cat == "bld" else "u", it.type, 0, fac)
		if it.cat != "bld": m.rotation.y = .5
		vp.add_child(m)
		var bb := AABB(); var first := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			if not (mi as Node3D).is_visible_in_tree(): continue
			var a: AABB = (m.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() if m.is_inside_tree() else mi.get_aabb()
			a = m.transform * a
			bb = a if first else bb.merge(a); first = false
		var ctr := bb.get_center(); var sz := bb.size
		var L: float = max(sz.x, max(sz.y * 1.2, sz.z))
		cam.position = ctr + dir * L * 2.2; cam.look_at(ctr)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		it.icon = ImageTexture.create_from_image(img); it.queue_redraw()
		m.queue_free()
	Models.material.set_shader_parameter("fog_on", 1.0)
	vp.queue_free()

# ---------------- loop ----------------
# ---------------- voice orders (scripts/orders.gd) ----------------
## Guillaume 2026-12-20: speak broad orders as a general ("flank left", "hold the bridge"), at no cost per order
## (the phone's own speech engine, nothing else), and always show what was understood. Plan: Claude Doc
## "Voice orders for generals: plan".
const VO_SHOW := 6.0        # seconds the understood-order card stays (a tap on it inside that time undoes the order)
const VO_COL := {"who": Color("f0c23f"), "what": Color("7fd68e"), "attack": Color("ff7a6a"), "where": Color("8fd3ff"), "dim": Color(0.62, 0.64, 0.58, 0.75), "bad": Color("ffb35a")}

func _vo_now() -> float:
	return Time.get_ticks_msec() * 0.001

## Per match: the map's named places and the spoken names of the player's units and buildings.
func vo_setup() -> void:
	vo_marks = Orders.landmarks(S, D)
	vo_names = Orders.names(D, S.teams[0].fac)
	vo_card = {}; vo_last = []; vo_listen = false; vo_live = ""; vo_tap = null

## The recognizer's guesses (best first), or typed words. Reads them, runs each understood order and shows the card.
func voice_order(guesses: Array, none_why := "") -> void:
	if S == null or S.teams.is_empty() or S.cine or S.over: return
	if vo_names.is_empty(): vo_setup()
	var r: Dictionary = vo.parse(guesses, vo_names)
	var rows: Array = []; var undo: Array = []; var draws: Array = []; var ack := ""
	for c in r.orders:
		var row: Array = Orders.card_parts(c, D)
		if c.missing != "":
			if c.missing == "what": row[1] = ""
			rows.append(row + ["SAY AGAIN: WHICH ORDER?" if c.missing == "what" else "SAY AGAIN: WHERE?"]); continue
		var why := _vo_run(c, undo, draws)
		if c.has("place"): row[2] = String(c.place).to_upper()   # the place it found, by its map name
		rows.append(row + [why])
		if why == "" and ack == "": ack = "ord_" + (c.what + ("_r" if c.side == "right" else "_l") if c.what == "flank" else c.what)
	var note := ""
	if String(r.heard).strip_edges() == "":
		rows = [["", "", "", "HEARD NOTHING"]]; note = none_why if none_why != "" else "Hold the mic button, speak, then let go"
	elif rows.is_empty():
		rows.append(["", "", "", "NO ORDER IN THAT: SAY AGAIN?"]); note = "Try: WHO + ORDER + WHERE, like \"tanks hold the north ford\""
	var alts: Array = []   # the engine's other guesses, shown when nothing went out (to see what it confused)
	if undo.is_empty():
		for g in guesses:
			var gs := String(g).strip_edges()
			if gs != "" and gs.to_lower() != String(r.heard).to_lower() and alts.size() < 2: alts.append(gs)
	vo_card = {"t": _vo_now(), "heard": r.heard, "words": r.words, "alts": alts, "note": note, "rows": rows, "undo": undo, "draws": draws, "rect": Rect2()}
	say(ack if ack != "" else "ord_again")
	if ack == "": sfx("click")
	vo_tap = null
	print("VOICE ", r.heard, " -> ", rows)

## Runs one understood order; "" when it went out, else why not (shown on the card).
func _vo_run(c: Dictionary, undo: Array, draws: Array) -> String:
	var units: Array = Orders.units_for(S, c, {"sel": S.sel, "last": vo_last, "squads": func(n): return sq.members(S, n)})
	if c.what in ["attack", "hold", "flank", "nofire", "fire"]:
		var armed := units.filter(func(u): return u.d.dmg > 0)
		if armed.size(): units = armed
	if units.is_empty(): return "NO UNITS FOR THAT"
	for u in units: undo.append(_vo_snap(u))
	var from := Orders.centre(units)
	sel_src = "all" if c.who.has("all") else ""
	S.set_sel(units)
	amove = false
	match c.what:
		"stop", "home", "scatter": cmd_btn(c.what)
		"nofire", "fire":
			for u in units:
				u.nofire = c.what == "nofire"
				if u.nofire and u.auto: u.target = null; u.auto = false
			update_cmd()
		"regroup":
			command(null, from.x, from.y, units)
			draws.append({"k": "regroup", "to": from})
		_:
			var pl: Dictionary = Orders.place_for(S, c, units, {"marks": vo_marks, "tap": vo_tap, "cam": Vector2(V.cam_x, V.cam_y)})
			var p = pl.p
			if pl.has("name"): c.place = pl.name
			if p == null:
				if c.what != "hold": undo.resize(undo.size() - units.size()); return String(pl.get("why", "NO PLACE")).to_upper()
				p = from
			match c.what:
				"attack":
					if pl.ent != null: command(pl.ent, p.x, p.y, units)
					else: amove = true; command(null, p.x, p.y, units)
					draws.append({"k": "attack", "from": from, "to": p})
				"move":
					command(null, p.x, p.y, units)
					draws.append({"k": "move", "from": from, "to": p})
				"hold":
					if (p as Vector2).distance_to(from) < 2.5 * T:
						for u in units: u.hold = true; u.guard = Vector2(u.x, u.y); u.then = null
					else:
						command(null, p.x, p.y, units)
						for u in units: u.then = {"o": "hold"}
					draws.append({"k": "hold", "from": from, "to": p})
				"flank":
					var wp: Vector2 = Orders.flank_point(S, from, p, c.side, units)
					command(null, wp.x, wp.y, units)
					for u in units:
						var ofs := Vector2.ZERO
						if u.dest != null: ofs = (Vector2(u.dest.x + 0.5, u.dest.y + 0.5) * T - wp).limit_length(3.0 * T)
						u.then = {"o": "amove", "x": clampf(p.x + ofs.x, T, D.WW - T), "y": clampf(p.y + ofs.y, T, D.WH - T)}
					draws.append({"k": "flank", "from": from, "via": wp, "to": p})
	vo_last = units.map(func(u): return u.id)
	return ""

func _vo_snap(u: Ent) -> Dictionary:
	return {"e": u, "path": u.path.duplicate(), "order": u.order, "target": u.target, "auto": u.auto, "guard": u.guard, "dest": u.dest,
		"face": u.face, "hold": u.hold, "nofire": u.nofire, "then": u.then}

## A tap on the card while it shows: the order is taken back and the units go back to what they were doing.
func vo_card_tap(p: Vector2) -> bool:
	if vo_card.is_empty() or _vo_now() - vo_card.t > VO_SHOW or not (vo_card.rect as Rect2).has_point(p): return false
	if vo_card.undo.is_empty(): vo_card = {}; return true
	for s in vo_card.undo:
		var u: Ent = s.e
		if not u.alive: continue
		u.path = s.path; u.order = s.order; u.target = s.target; u.auto = s.auto; u.guard = s.guard; u.dest = s.dest
		u.face = s.face; u.hold = s.hold; u.nofire = s.nofire; u.then = s.then
	vo_card = {"t": _vo_now(), "heard": "", "words": [], "rows": [["", "ORDER CANCELLED", "", ""]], "undo": [], "draws": [], "rect": Rect2()}
	sfx("click"); buzz(10); update_cmd()
	return true

# ---------------- TALK: the phone's own speech engine ----------------
# Android: tools/android/Speech.java (JavaClassWrapper). iOS: the AfSpeech GDExtension built from
# tools/ios/speech (Apple's on-device recognizer). Both on the device only: nothing costs per order.
var talk_j = null          # com.godot.game.Speech on Android
var talk_ios := false      # AfSpeech is loaded (iOS)
var talk_ok := false       # this phone can recognize speech: TALK listens
var talk_why := ""         # why TALK can't listen on this phone (the button still shows and says so when pressed)
var talk_diag := ""        # what the phone reports about speech (Android version, recognizers): small print on that card
var talk_st := ""          # the engine's state while TALK is held (starting, listening, error:<code>...)
var talk_lvl := 0.0        # mic level 0..1 while listening: proof the microphone hears you
var talk_on := false       # TALK held: listening
var talk_wait := 0.0       # TALK released: seconds left to wait for the engine's final words
var talk_vol := 0.0        # master volume before listening (the game goes quiet while you speak)
const TALK_LANG := "en-US"

func _activity():
	return Engine.get_singleton("AndroidRuntime").getActivity()

func _talk_eng() -> bool:
	return talk_j != null or talk_ios

## One call into whichever engine this phone has (same little protocol on both).
func _tk(op: String, arg := "") -> String:
	if talk_ios: return String(ClassDB.class_call_static("AfSpeech", "cmd", op, arg))
	if talk_j == null: return ""
	match op:
		# Strings only: on Android 17 / Godot 4.7 a Java boolean came back as something that is not true,
		# so the phone said yes and the game read no (Guillaume's Pixel 11 Pro, build 503)
		"available": return "1" if String(talk_j.engine(_activity())) != "" else "0"
		"level": return String(talk_j.level())
		"state": return String(talk_j.state())
		"partial": return String(talk_j.partial())
		"results": return String(talk_j.results())
		"start": talk_j.start(_activity(), TALK_LANG, arg); return "ok"
		"stop": talk_j.stop(_activity())
		"cancel": talk_j.cancel(_activity())
	return ""

## Once at start: is there an on-device recognizer? Only then does TALK show (Guillaume: native engines only).
func talk_init() -> void:
	talk_ok = OS.get_environment("AF_TALK") == "1"   # screenshots on desktop
	talk_why = OS.get_environment("AF_TALK_WHY")      # tests: the button's "why not" card
	if OS.get_name() == "iOS":
		talk_ios = ClassDB.class_exists("AfSpeech")
		if not talk_ios: talk_why = "This build has no speech engine for iPhone"
	elif OS.get_name() == "Android":
		if Engine.has_singleton("AndroidRuntime"): talk_j = JavaClassWrapper.wrap("com.godot.game.Speech")
		if talk_j == null: talk_why = "Install the new APK: a game update alone can't add the microphone"
	if not _talk_eng(): return
	talk_ok = _tk("available", TALK_LANG) == "1"
	if not talk_ok:
		talk_why = ("No speech engine found: install \"Speech Recognition & Synthesis\" by Google" if talk_j != null
			else "Speech recognition isn't available on this iPhone")
		if talk_j != null:
			var dg = talk_j.diag(_activity())
			talk_diag = String(dg) if dg is String else "the game's speech code didn't answer (%s)" % type_string(typeof(dg))
	print("voice orders: speech engine ", talk_ok, " ", talk_why, " ", talk_diag)

## A card with no order: the title in orange, then one plain line (why voice can't work, what to do).
func _vo_notice(title: String, note: String) -> void:
	vo_card = {"t": _vo_now(), "heard": "", "words": [], "alts": [], "note": note, "rows": [["", "", "", title]], "undo": [], "draws": [], "rect": Rect2()}
	sfx("click")

## Words the engine should expect (Android 13+ and iOS bias toward them): our orders, the army's names, the map's places.
func _talk_bias() -> String:
	var out: Array = []
	for t in [Orders.WHAT, Orders.WHO, Orders.KINDS]:
		for k in t: out.append(k)
	for k in ["north", "south", "east", "west", "left", "right", "flank left", "flank right", "enemy base", "our base", "there"]: out.append(k)
	for k in vo_names.get("types", {}): out.append(k)
	for l in vo_marks: out.append(String(l.name).replace("-", " "))
	return "\n".join(out.slice(0, 150))

func talk_start() -> void:
	if talk_on or S == null or S.teams.is_empty() or paused or S.cine: return
	if not talk_ok:
		_vo_notice("VOICE ORDERS OFF", talk_why if talk_why != "" else "No speech engine found")
		vo_card.detail = talk_diag; return
	if talk_j != null and not OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
		OS.request_permission("android.permission.RECORD_AUDIO")
		_vo_notice("MICROPHONE NEEDED", "Allow the microphone, then hold the mic button again"); return
	if talk_ios:
		var r := _tk("start", TALK_LANG + "\n" + _talk_bias())
		if r == "perm": _vo_notice("MICROPHONE NEEDED", "Allow the microphone and speech, then hold the mic button again"); return
		if r != "ok":
			_vo_notice("VOICE ORDERS OFF", "Turn on Microphone and Speech Recognition for this game in Settings"); return
	vo_card = {}; vo_live = ""; vo_tap = null; vo_listen = true; talk_on = true; talk_wait = 0.0
	talk_st = "starting"; talk_lvl = 0.0
	var mi := AudioServer.get_bus_index("Master")
	talk_vol = AudioServer.get_bus_volume_db(mi); AudioServer.set_bus_volume_db(mi, talk_vol - 14.0)
	if talk_j != null: _tk("start", _talk_bias())
	buzz(12)

## Released: wait for the final words (cancel: the thumb slid off, nothing is sent).
func talk_end(cancel: bool) -> void:
	if not talk_on: return
	talk_on = false
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), talk_vol)
	# state first, engine call last: if the engine call fails, the wait still ends with a card
	if cancel or not _talk_eng():
		vo_listen = false; vo_live = ""
		_tk("cancel"); return
	talk_wait = 4.0
	_tk("stop")

func talk_tick(dt: float) -> void:
	if not _talk_eng() or (not talk_on and talk_wait <= 0.0): return
	# the time-out runs before any engine call, so a failing engine can never leave LISTENING on screen
	if not talk_on:
		talk_wait -= dt
		if talk_wait <= 0.0: _talk_finish(talk_st if talk_st.begins_with("error") else "timeout"); return
	var st := _tk("state")
	talk_st = st
	var part := _tk("partial")
	if part != "": vo_live = part
	var lv := _tk("level")
	talk_lvl = lerpf(talk_lvl, clampf(lv.to_float(), 0.0, 1.0), 0.35) if lv != "" else 0.0
	if talk_on: return
	if st == "download":
		talk_wait = 0.0; vo_listen = false
		_vo_notice("SPEECH PACK DOWNLOADING", "Your phone is fetching its English speech pack: try again in a minute")
	elif st == "done" or st.begins_with("error"):
		_talk_finish(st)

## The engine finished (or gave up): read its guesses and show the card, even when it heard nothing.
func _talk_finish(st: String) -> void:
	talk_wait = 0.0; vo_listen = false
	var live := vo_live; vo_live = ""
	print("voice orders: engine ", st, " live '", live, "'")
	var guesses: Array = []
	if st == "done": guesses = Array(_tk("results").split("\n", false))
	if guesses.is_empty() and live != "": guesses = [live]
	voice_order(guesses if guesses.size() else [""], talk_err(st))

## The engine's state in plain words, for the card when nothing was heard.
func talk_err(st: String) -> String:
	if st == "done": return "The speech engine heard no words"
	if not st.begins_with("error"): return "The speech engine gave no answer (state: %s)" % (talk_st if talk_st != "" else "none")
	match st.trim_prefix("error:"):
		"1", "2", "4", "11": return "The speech engine needs the network and couldn't reach it"
		"3": return "The microphone couldn't record (another app may be using it)"
		"5", "start", "stop": return "The speech engine stopped: try again"
		"6": return "No speech heard: start speaking right after pressing"
		"7": return "Sound heard, but no words recognized: speak a bit louder and closer"
		"8": return "The speech engine was busy: try again"
		"9": return "Microphone permission is missing"
		"12", "13": return "English speech isn't installed on this phone"
	return "Speech engine error " + st.trim_prefix("error:")

## Desktop and tests: Enter opens a box to type an order, read exactly like speech.
func vo_type() -> void:
	if S == null or S.teams.is_empty() or paused or S.cine: return
	if vo_box == null:
		vo_box = LineEdit.new()
		vo_box.placeholder_text = "Order, e.g. tanks hold the north bridge"
		vo_box.custom_minimum_size = Vector2(420, 34)
		vo_box.add_theme_font_override("font", U.f_disp)
		vo_box.text_submitted.connect(func(t: String):
			vo_box.hide(); vo_listen = false
			if t.strip_edges() != "": voice_order([t]))
		vo_box.focus_exited.connect(func(): vo_box.hide(); vo_listen = false)
		U.add_child(vo_box)
	var vr := V.view_rect()
	vo_box.position = Vector2(vr.size.x / 2 - 210, vr.end.y - U.ins_b - 150)
	vo_box.text = ""; vo_box.show(); vo_box.grab_focus(); vo_listen = true

## The card (heard words lit by what they meant, then WHO · WHAT · WHERE per order), the orders drawn on the map,
## and, while listening, the names of the places you can say.
func _draw_vo(c: Control) -> void:
	var f: Font = U.f_disp; var vr := V.view_rect()
	if vo_listen:
		for l in vo_marks:
			if not Orders._known(S, l): continue
			var q := V.w2s(l.p.x, l.p.y, S.h_at(l.p.x, l.p.y) + 0.4)
			if q.z < 0 or not vr.has_point(Vector2(q.x, q.y)): continue
			var txt := String(l.name).to_upper()
			var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			c.draw_rect(Rect2(q.x - tw / 2 - 6, q.y - 15, tw + 12, 19), Color(0.05, 0.06, 0.045, 0.72))
			c.draw_string(f, Vector2(q.x - tw / 2, q.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VO_COL.where)
		_draw_vo_listen(c, f, vr)
	if vo_card.is_empty(): return
	var age: float = _vo_now() - vo_card.t
	var show: float = VO_SHOW * (2.0 if vo_card.has("detail") else 1.0)   # the "voice off" card has more to read
	if age > show: vo_card = {}; return
	var a := clampf((show - age) / 0.5, 0.0, 1.0)
	# the orders on the map: arrows (move, attack), a dog-leg (flank), a ring (hold)
	for d in vo_card.draws:
		var col: Color = VO_COL.attack if d.k in ["attack", "flank"] else VO_COL.what
		col.a = a
		var pts: Array = []
		for k in ["from", "via", "to"]:
			if d.has(k):
				var w: Vector2 = d[k]; var q := V.w2s(w.x, w.y, S.h_at(w.x, w.y) + 0.2)
				if q.z > 0: pts.append(Vector2(q.x, q.y))
		if pts.size() >= 2:
			c.draw_polyline(PackedVector2Array(pts), col, 3.0, true)
			var e: Vector2 = pts[-1]; var dv: Vector2 = (e - pts[-2]).normalized()
			if dv != Vector2.ZERO: c.draw_colored_polygon(PackedVector2Array([e, e - dv * 14 + dv.orthogonal() * 7, e - dv * 14 - dv.orthogonal() * 7]), col)
		if d.k in ["hold", "regroup"] and pts.size():
			c.draw_arc(pts[-1], 22.0, 0, TAU, 32, col, 3.0, true)
	# the card
	var lines: Array = []   # [[text, colour]] per line
	var heard: Array = []
	for wd in vo_card.words:
		var col: Color = VO_COL.dim
		match wd[1]:
			"who": col = VO_COL.who
			"what": col = VO_COL.what
			"dir", "kind", "base", "bld", "there", "enemy", "side": col = VO_COL.where
		heard.append([String(wd[0]).to_upper(), col])
	if heard.size(): heard.push_front(["HEARD:", Color(1, 1, 1, 0.55)])
	var w0 := 0.0
	for h in heard: w0 += f.get_string_size(h[0] + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var alts: Array = vo_card.get("alts", [])
	var alt := ("OR: " + " / ".join(alts.map(func(x): return '"%s"' % x))).to_upper() if alts.size() else ""
	var note: String = String(vo_card.get("note", "")).to_upper()
	var detail: String = String(vo_card.get("detail", ""))
	for extra in [alt, note, detail]:
		if extra != "": w0 = maxf(w0, f.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	for row in vo_card.rows:
		var parts: Array = []
		if row[0] != "": parts.append([row[0], VO_COL.who])
		if row[1] != "": parts.append([row[1], VO_COL.attack if row[1].begins_with("ATTACK") or row[1].begins_with("FLANK") else VO_COL.what])
		if row[2] != "": parts.append([row[2], VO_COL.where])
		if row[3] != "": parts.append([row[3], VO_COL.bad])
		lines.append(parts)
	var wmax := w0
	for parts in lines:
		var lw := 0.0
		for p in parts: lw += f.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26
		wmax = maxf(wmax, lw)
	var can_undo: bool = not vo_card.undo.is_empty()
	var hint := "TAP TO UNDO" if can_undo else ""
	wmax = maxf(wmax, f.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	# keep clear of the corner wheel: centre the card in the space beside it
	var left := 40.0; var right := vr.size.x - 40.0
	if U.wheel != null and U.wheel.visible:
		var wr: Rect2 = U.wheel.get_global_rect()
		if wr.get_center().x < vr.size.x / 2: left = maxf(left, wr.end.x + 12)
		else: right = minf(right, wr.position.x - 12)
	wmax = minf(wmax, right - left - 36)
	var h := 16.0 + (26.0 if heard.size() else 0.0) + lines.size() * 26.0 + (16.0 if hint != "" else 0.0) + (18.0 if alt != "" else 0.0) + (18.0 if note != "" else 0.0) + (18.0 if detail != "" else 0.0)
	# top centre, under the HUD and the tip line: the bottom corners hold the wheel and the selection plates
	var r := Rect2(clampf(vr.size.x / 2 - wmax / 2 - 18, left, right - wmax - 36), U.ins_t + 136, wmax + 36, h)
	vo_card.rect = r
	var ok: bool = vo_card.rows.any(func(x): return x[3] == "")
	var edge: Color = VO_COL.what if ok else VO_COL.bad
	c.draw_style_box(UI.cut(Color(0.055, 0.062, 0.045, 0.92 * a), Color(edge, 0.8 * a), 1, 8, 0), r)
	c.draw_rect(Rect2(r.position.x, r.position.y + 8, 3, r.size.y - 8), Color(edge, a))
	var y := r.position.y + 8
	if heard.size():
		var x := r.position.x + 18
		for hw in heard:
			var col: Color = hw[1]; col.a *= a
			c.draw_string(f, Vector2(x, y + 17), hw[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
			x += f.get_string_size(hw[0] + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		y += 26
	for parts in lines:
		var x := r.position.x + 18
		for i in parts.size():
			var col: Color = parts[i][1]; col.a = a
			if i > 0:
				c.draw_string(f, Vector2(x - 17, y + 19), "·", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.5 * a))
			c.draw_string(f, Vector2(x, y + 19), parts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
			x += f.get_string_size(parts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26
		y += 26
	for extra in [[alt, Color(1, 1, 1, 0.6 * a)], [note, Color(VO_COL.bad, a)], [detail, Color(1, 1, 1, 0.5 * a)]]:
		if extra[0] != "":
			c.draw_string(f, Vector2(r.position.x + 18, y + 14), extra[0], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30, 12, extra[1])
			y += 18
	if hint != "":
		c.draw_string(f, Vector2(r.position.x + 18, y + 11), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.55 * a))

## While TALK is held: what the engine is doing, the mic level, the words so far, and what you can say.
const VO_HELP := [
	["WHO", "ALL ARMY · TANKS · INFANTRY · AIR · NAVY · SQUAD 2 · THESE (picked units)"],
	["ORDER", "ATTACK · MOVE · HOLD · FLANK LEFT / RIGHT · STOP · FALL BACK · REGROUP · SCATTER · HOLD FIRE"],
	["WHERE", "NORTH · SOUTH-EAST... · CENTRE · ENEMY BASE · OUR BASE · A PLACE NAME ON THE MAP · THERE (tap the map)"],
	["SAY", "\"TANKS HOLD THE CENTRAL FORD\" · \"ALL ARMY ATTACK THE ENEMY BASE\" · \"INFANTRY FLANK LEFT\""],
]
func _draw_vo_listen(c: Control, f: Font, vr: Rect2) -> void:
	var status := ""
	var scol := Color(1, 1, 1, 0.6)
	if talk_on or OS.get_environment("AF_TALK") == "1":
		if talk_st == "starting" or talk_st == "idle": status = "MIC STARTING..."
		elif talk_st.begins_with("error"): status = "MIC: " + talk_err(talk_st).to_upper(); scol = VO_COL.bad
		elif talk_st == "done": status = "GOT IT: LET GO TO SEND"; scol = VO_COL.what
		else: status = "MIC ON: SPEAK NOW"; scol = VO_COL.what
	elif talk_wait > 0.0:
		status = "READING YOUR WORDS..."
	var live := vo_live if vo_live != "" else ("LISTENING..." if status == "" else "...")
	var lw := maxf(f.get_string_size(live, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, f.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	lw = minf(lw, vr.size.x - 120)
	var lr := Rect2(vr.size.x / 2 - lw / 2 - 18, vr.end.y - U.ins_b - 132, lw + 36, 52)
	c.draw_style_box(UI.cut(Color(0.055, 0.062, 0.045, 0.92), Color(VO_COL.where, 0.8), 1, 8, 0), lr)
	c.draw_string(f, Vector2(lr.position.x + 18, lr.position.y + 15), status, HORIZONTAL_ALIGNMENT_LEFT, lw, 11, scol)
	c.draw_string(f, Vector2(lr.position.x + 18, lr.position.y + 38), live, HORIZONTAL_ALIGNMENT_LEFT, lw, 18, Color.WHITE)
	# the mic level: a bar along the bubble's foot
	if talk_on:
		c.draw_rect(Rect2(lr.position.x + 8, lr.end.y - 5, (lr.size.x - 16) * talk_lvl, 3), Color(VO_COL.what, 0.9))
	# what you can say
	var hw := 0.0
	for l in VO_HELP: hw = maxf(hw, f.get_string_size(l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	hw = minf(hw + 70, vr.size.x - 260)
	var hh := 14.0 + VO_HELP.size() * 20
	var hr := Rect2(vr.size.x / 2 - hw / 2 - 14, lr.position.y - hh - 10, hw + 28, hh)   # just above the words
	c.draw_style_box(UI.cut(Color(0.055, 0.062, 0.045, 0.85), Color(1, 1, 1, 0.25), 1, 8, 0), hr)
	var y := hr.position.y + 22
	for l in VO_HELP:
		var k: String = l[0]
		var kc: Color = VO_COL.who if k == "WHO" else (VO_COL.what if k == "ORDER" else (VO_COL.where if k == "WHERE" else Color(1, 1, 1, 0.8)))
		c.draw_string(f, Vector2(hr.position.x + 14, y), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, kc)
		c.draw_string(f, Vector2(hr.position.x + 70, y), l[1], HORIZONTAL_ALIGNMENT_LEFT, hw - 60, 12, Color(1, 1, 1, 0.85))
		y += 20

func _process(delta: float) -> void:
	var dt: float = min(.05, delta)
	talk_tick(dt)
	if bc.active and not footage.is_empty():
		# the fight is the news's: under the briefing's map the ground holds still
		if bc._line().get("seg", "news") == "news":
			S.step(dt)
			footage_tick(dt)
		elif not footage.get("cleared", false):
			# the briefing's map shows the ground and the plan, not the news's fight
			footage.cleared = true
			for e in S.ents:
				if e.kind == "u": e.alive = false
			S.proj.clear(); S.parts.clear()
		V.render(dt, null, [], null, null)
		U.tick(dt)
		return
	if cut.active:
		S.step(dt)
		A.intensity = A.intensity + (S.combat - A.intensity) * min(1.0, dt * 0.5)
		V.render(dt, null, [], null, null)
		cut.tick(dt)
		U.tick(dt)
		return
	if S.teams.size():
		if not paused and not S.over:
			S.step(dt)
			if placing != null and not S.teams[0].prod.bld.ready: end_placing()
		elif S.over: S.upd_parts(dt)
		key_pan(dt)
		A.intensity = A.intensity + (S.combat - A.intensity) * min(1.0, dt * 0.5)
		V.render(dt, placing, preview_slots, pv_from, pv_to)
		hud_tick(dt)
		tut.tick(dt)
	else:
		V.update_cam()
	U.tick(dt)
	safe_t += dt
	if safe_t > 0.5:
		safe_t = 0.0; _apply_safe()

## AF_MODE=voice: each army's announcer over a few events, for a recording (--write-movie). The unit-ready line
## right after "not enough aurite" is meant to be dropped by the anti-spam rules.
func _voice_demo(dir: String) -> void:
	var ev := [[0.8, "Construction complete", "gold", "ready", "built"], [3.2, "Units under attack", "warn", "alert", "units_attack"],
		[6.0, "Insufficient aurite", "warn", "", "no_aurite"], [6.6, "Rifle ready", "", "ready", "unit_ready"],
		[9.0, "Base under attack", "warn", "alert", "base_attack"]]
	for fac in ["vanguard", "ashen", "choir"]:
		play({"fac": fac, "enemy": "", "diff": "normal"})
		var t0 := 0.0
		for e in ev:
			await get_tree().create_timer(e[0] - t0).timeout; t0 = e[0]
			toast(e[1], e[2])
			if e[3] != "": sfx(e[3])
			A.say(e[4])
		await get_tree().create_timer(3.0).timeout
	open_menu()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/pause_menu.png")

## AF_MODE=flight (flight plan, 2026-11-30), for a recording (--write-movie): hover craft crossing a cliff seen from the
## side, two Lances making passes at a drone, then the pad: Lances land, a Talon bombs, flies home to rearm, and the
## parked Lances scramble at a drone. The pad part runs only where jets land (flight phase 3).
func _flight_demo(_dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 1, "map": "crossing"})
	tut.set_mode("off"); S.hold = true; S.cine = true   # no AI, the whole map in view
	for e in S.ents.duplicate():
		if e.alive and e.kind == "u": S.kill(e)
	# the west cliff of the plateau east of the river (crossing map, seed 1)
	var cx := 44; var cy := 35
	for x in range(38, 50):
		if S.elev[cy * Sim.MW + x] < 0.5 and S.elev[cy * Sim.MW + x + 3] > 1.5: cx = x; break
	for v in S.vis.size(): S.vis[v] = 2
	S.update_vision(); V.fog_clear(true)
	var follow := func(us: Array, secs: float) -> void:
		var t := 0.0
		while t < secs:
			var p := Vector2.ZERO; var n := 0
			for u in us:
				if u.alive: p += Vector2(u.x, u.y); n += 1
			if n: V.center_on(p.x / n, p.y / n)
			await get_tree().process_frame
			t += get_process_delta_time()
	# 1: hover craft over a cliff, from the side
	var us: Array = []
	for k in 3:
		var u := S.spawn_unit(0, ["gyro", "skyhawk", "hornets"][k], (cx - 7) * T + 16, (cy - 1 + k) * T + 16)
		u.ang = 0.0; us.append(u)
	V.cine = {"yaw": 0.0, "pitch": deg_to_rad(24.0)}; V.cam_z = 1.9
	V.center_on(cx * T, cy * T)
	await get_tree().create_timer(0.6).timeout
	for u in us: S.set_path(u, cx + 9, int(u.y / T)); u.order = "move"
	await follow.call(us, 6.0)
	for u in us: S.kill(u)
	# 2: two Lances on a drone
	V.cine = null; V.cam_z = 0.8
	var dx := 36; var dy := 52
	var foe := S.spawn_unit(1, "hornets", dx * T + 16, dy * T + 16)
	foe.hp = 1e6; foe.max_hp = 1e6; foe.nofire = true
	var ls: Array = []
	for k in 2:
		var l := S.spawn_unit(0, "lance", (dx - 9) * T + 16, (dy + k) * T + 16); l.ang = 0.0; ls.append(l)
	S.attack_order(ls, foe)
	V.center_on(foe.x, foe.y)
	await follow.call([foe], 9.0)
	S.kill(foe)
	for l in ls: S.kill(l)
	if not S.has_method("pad_tick"): return
	# 3: the pad
	S.add_building(0, "sigmast", 26, 46).born = -9.0
	var pad := S.add_building(0, "lz", 30, 48); pad.born = -9.0
	for k in 2:
		var l := S.spawn_unit(0, "lance", pad.x + (k * 2 - 1) * T * 2, pad.y - T * 3)
		S.set_path(l, int(pad.x / T) + 2 * k, int(pad.y / T) - 4); l.order = "move"
	var tgt := S.add_building(1, "power", 41, 55); tgt.born = -9.0; tgt.hp = 1e6; tgt.max_hp = 1e6
	var tb := S.spawn_unit(0, "talon", pad.x, pad.y - T * 6)
	S.attack_order([tb], tgt)
	V.cam_z = 0.75; V.center_on((pad.x + tgt.x) / 2, pad.y)
	var t := 0.0
	while t < 40.0 and not (tb.park == 0 and tb.resume == null and tb.ammo == D.AIR.runs and t > 8.0):
		await get_tree().process_frame
		t += get_process_delta_time()
	var drone := S.spawn_unit(1, "hornets", pad.x - T * 9, pad.y + T * 1)
	S.set_path(drone, int(pad.x / T), int(pad.y / T)); drone.order = "move"
	await get_tree().create_timer(9.0).timeout

# ---------------- automated screenshot test (AF_SHOT=dir) ----------------
func _autotest(dir: String) -> void:
	await get_tree().create_timer(2.0).timeout
	await _shot(dir + "/00_start.png")
	var mode := OS.get_environment("AF_MODE")
	if mode == "splash":
		U.build_splash(); U.set_stage(menu_stage()); U.show_overlay("splash")
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://splash.png")
		await _shot(dir + "/splash.png"); get_tree().quit(); return
	if mode == "menus":
		await _menu_shots(dir); get_tree().quit(); return
	if mode == "loading":
		await _loading_trace(dir); get_tree().quit(); return
	if mode == "reset":
		await _reset_shots(dir); get_tree().quit(); return
	if mode == "camp":
		await _camp_shots(dir); get_tree().quit(); return
	if mode == "icon":
		await _icon_shots(); get_tree().quit(); return
	if mode == "radio":
		await _radio_shots(dir); get_tree().quit(); return
	if mode == "fields":
		await _field_shots(dir); get_tree().quit(); return
	if mode == "squads":
		await _squad_shots(dir); get_tree().quit(); return
	if mode == "radar":
		await _radar_shots(dir); get_tree().quit(); return
	if mode == "ctx":
		await _ctx_shots(dir); get_tree().quit(); return
	if mode == "themes":
		await _theme_shots(dir); get_tree().quit(); return
	if mode == "battle":
		await _battle_shots(dir); get_tree().quit(); return
	if mode == "people":
		await _people_shots(dir); get_tree().quit(); return
	if mode == "roster":
		await _roster_shots(dir); get_tree().quit(); return
	if mode == "flow":
		await _flow_shots(dir); get_tree().quit(); return
	if mode == "colony":
		await _colony_shots(dir); get_tree().quit(); return
	if mode == "store":
		await _store_shots(dir); get_tree().quit(); return
	if mode == "tut":
		await _tut_shots(dir); get_tree().quit(); return
	if mode == "firstrun":
		await _firstrun_shots(dir); get_tree().quit(); return
	if mode == "cine":
		await _cine_shots(dir); get_tree().quit(); return
	if mode == "voice":
		await _voice_demo(dir); get_tree().quit(); return
	if mode == "terrain":
		await _terrain_shots(dir); get_tree().quit(); return
	if mode == "height":
		await _height_shots(dir); get_tree().quit(); return
	if mode == "scale":
		await _scale_shots(dir); get_tree().quit(); return
	if mode == "voiceorders":
		await _vo_shots(dir); get_tree().quit(); return
	if mode == "levels":
		await _levels_shots(dir); get_tree().quit(); return
	if mode == "sea":
		await _sea_shots(dir); get_tree().quit(); return
	if mode == "seapact":
		await _sea_pact_shots(dir); get_tree().quit(); return
	if mode == "seavan":
		await _sea_van_shots(dir); get_tree().quit(); return
	if mode == "seachoir":
		await _sea_choir_shots(dir); get_tree().quit(); return
	if mode == "seamaps":
		await _sea_map_shots(dir); get_tree().quit(); return
	if mode == "seamissions":
		await _sea_mission_shots(dir); get_tree().quit(); return
	if mode == "seafx":
		await _sea_fx_shots(dir); get_tree().quit(); return
	if mode == "story":
		await _story_shots(dir); get_tree().quit(); return
	if mode == "opening":
		await _opening_shots(dir); get_tree().quit(); return
	if mode == "flight":
		await _flight_demo(dir); get_tree().quit(); return
	if OS.get_environment("AF_CAMP") != "": camp_id = OS.get_environment("AF_CAMP")
	if mode.begins_with("m"):
		open_brief(int(mode.substr(1)))
		await get_tree().create_timer(0.5).timeout
		await _shot(dir + "/01_brief.png")
		begin_mission()
	elif mode == "b":
		await _bld_test(dir); get_tree().quit(); return
	elif mode == "choir":
		await _choir_shots(dir); get_tree().quit(); return
	elif mode == "cards":
		# AF_MODE=cards: field manual pages for a few cards of each army (AF_KEYS=key,key overrides the list)
		var ks := OS.get_environment("AF_KEYS")
		var keys: Array = ks.split(",") if ks != "" else ["tank", "sigmast", "walker", "l_signal", "thrall", "garden", "carillon", "knot", "e:drill", "e:scorpion"]
		for k in keys: tut.seen[k] = true
		tut.open_manual("menu")
		for k in keys:
			var tab: int = 1 if k.begins_with("e:") else (2 if k.begins_with("l_") else 0)
			tut.man_tab = tab; tut.man_sel = k; tut._fill_manual(); U._seg_pick("tut_tab", str(tab))
			await get_tree().create_timer(.5).timeout
			await _shot(dir + "/card_%s.png" % k.replace(":", "_"))
		get_tree().quit(); return
	elif mode == "pact":
		await _pact_shots(dir); get_tree().quit(); return
	elif mode == "vanguard":
		await _vanguard_shots(dir); get_tree().quit(); return
	elif mode == "up":
		await _upgrade_shots(dir); get_tree().quit(); return
	else:
		play({"fac": OS.get_environment("AF_FAC") if OS.get_environment("AF_FAC") != "" else "vanguard", "enemy": OS.get_environment("AF_ENEMY"), "diff": "normal"})
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/02_game.png")
	if OS.get_environment("AF_INPUT") != "":
		await _input_test()
		get_tree().quit(); return
	# fast-forward with both sides on AI
	for i in 20 * 150:
		S.step(0.05)
		if i % 20 == 0: S.ai_think(S.teams[0])
		if S.over: break
	S.update_vision()
	var army := S.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.d.harv)
	S.set_sel(army)
	if army.size(): V.center_on(army[0].x, army[0].y)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/03_later.png")
	# formation preview
	gest = {"mode": "face", "s": Vector2(300, 300), "e": Vector2(520, 300), "l": Vector2(520, 300), "mouse": true, "btn": 2, "t0": 0, "from": V.s2w(300, 300)}
	_face_preview()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/04_face.png")
	_clear_preview(); gest = null
	V.cam_z = 2.2; V.clamp_cam()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/05_zoom.png")
	for i in 20 * 240:
		S.step(0.05)
		if i % 20 == 0: S.ai_think(S.teams[0])
		if S.over: break
	var fight = null
	for p in S.proj: fight = p
	if fight: V.center_on(fight.x, fight.y)
	V.cam_z = 1.4; V.clamp_cam()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/06_fight.png")
	print("AUTOTEST time=", S.time, " over=", S.over, " ents=", S.ents.size())
	get_tree().quit()

## AF_MODE=icon: app icons drawn by the menu's own code (UI.Insignia over UI.WarBG), one set per story stage.
## Stage I is the shipped icon (icon.png, Android adaptive icon_fg/icon_bg); every stage also goes to store/icons/
## (stage-N-*.png: 1024 iOS/store icon and the adaptive layers) for the optional icon swap.
func _icon_shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://store/icons"))
	for st in 3:
		UI.stage = st
		var full := await _icon_render(1024, true, true, 0.76)
		var fg := await _icon_render(432, false, true, 0.80 * 0.66)
		var bg := await _icon_render(432, true, false, 0.0)
		full.save_png("res://store/icons/stage-%d-1024.png" % (st + 1))
		fg.save_png("res://store/icons/stage-%d-fg.png" % (st + 1)); bg.save_png("res://store/icons/stage-%d-bg.png" % (st + 1))
		if st == 0:
			fg.save_png("res://icon_fg.png"); bg.save_png("res://icon_bg.png"); full.save_png("res://icon_1024.png")
			var small := full.duplicate(); small.resize(192, 192, Image.INTERPOLATE_LANCZOS); small.save_png("res://icon.png")

## One icon layer: the battlefield (bg), the shield (fg, sized as a share of the square), or both, on a transparent canvas.
func _icon_render(n: int, bg: bool, fg: bool, k: float) -> Image:
	var vp := SubViewport.new(); vp.size = Vector2i(n, n); vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Control.new(); root.size = Vector2(n, n); vp.add_child(root)
	if bg:
		var w := UI.WarBG.new(); w.hero = true; w.icon = true; w.t = 3.0; w.size = Vector2(n, n); root.add_child(w)
	if fg:
		var ins := UI.Insignia.new(); ins.chunky = true; var sz := n * k
		ins.size = Vector2(sz, sz) * Vector2(0.86, 1.0); ins.position = Vector2(n, n) * 0.5 - ins.size * Vector2(0.5, 0.40 if UI.stage == 2 else 0.47)
		if UI.stage == 2: ins.scale = Vector2.ONE * 0.92; ins.position += ins.size * 0.04
		root.add_child(ins)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img

## AF_MODE=radio: every speaker's portrait, the radio panel in a mission, then a debrief (sample lines from the
## campaign I script).
func _radio_shots(dir: String) -> void:
	var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 24); g.add_theme_constant_override("v_separation", 12)
	g.position = Vector2(40, 30); U.overlays.start.add_child(g)
	for k in D.SPEAKERS:
		var v := VBoxContainer.new(); g.add_child(v)
		var p := UI.Portrait.new(); p.sp = D.SPEAKERS[k]; p.custom_minimum_size = Vector2(150, 150); v.add_child(p)
		v.add_child(U.lbl(D.SPEAKERS[k].name.to_upper(), U.f_wide, 12, D.SPEAKERS[k].flash))
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/01_portraits.png")
	g.queue_free()
	camp_id = "ashen"; brief_i = 0
	play({"mission": D.camp("ashen").missions[0], "level": "normal"})
	await get_tree().create_timer(1.0).timeout
	radio("foreman", "Morning, Vey! Lovely day for a rebellion.")
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/02_radio_typing.png")
	await get_tree().create_timer(2.5).timeout
	await _shot(dir + "/03_radio.png")
	U.radio_q.clear(); U._radio_next()
	radio("dace", "A bonfire? How quaint. Take that hill.", true)
	await get_tree().create_timer(3.0).timeout
	await _shot(dir + "/04_radio_enemy.png")
	S.mission = S.mission.duplicate(); S.mission.debrief = {"win": [{"who": "vey", "say": "Hear that? Bells in every town."}, {"who": "brann", "say": "Kettleford's foundry is yours, girl. Come and use it."}]}
	S.over = true; end_game(true)
	await get_tree().create_timer(1.6).timeout
	await _shot(dir + "/05_debrief.png")

## AF_MODE=firstrun: a new player's first mission (Campaign I, mission 1) straight from Begin with the tutorial reset:
## the field at 3 s and 8 s, then Harrow's team picked (the selection plate beside the objective), then 20 s later.
func _firstrun_shots(dir: String) -> void:
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE); f.store_string("{}"); f = null
	tut.seen = {}; tut.mode = "full"
	camp_id = "vanguard"; brief_i = 0
	play({"mission": D.camp("vanguard").missions[0], "level": "normal"})
	for k in [3.0, 5.0]:
		await get_tree().create_timer(k).timeout
		await _shot(dir + "/first_%02d.png" % int(S.time))
	if tut.card_open: tut.close_card()
	var team := S.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u")
	S.set_sel(team); tut.ev("select", S.sel); tut.ev("box", S.sel)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/first_selected.png")
	await get_tree().create_timer(20.0).timeout
	await _shot(dir + "/first_later.png")
	print("FIRSTRUN done")

## AF_MODE=tut: the in-campaign tutorial from a fresh start: unit card, pointer lesson, enemy card, drills, a drill
## done, lesson and building cards, the base lesson, the pause menu setting, the field manual, briefing and reset.
func _tut_shots(dir: String) -> void:
	tut.seen = {}; tut.mode = "full"
	camp_id = "ashen"; brief_i = 0
	play({"mission": D.camp("ashen").missions[0], "level": "normal"})
	for i in 100:
		if tut.card_open: break
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/01_card_vey.png")
	tut.close_card()
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/02_lesson_select.png")
	var vey := tut._hero()
	S.set_sel([vey]); tut.ev("select", S.sel)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/03_lesson_move.png")
	var foe: Ent = null
	for e in S.ents:
		if e.alive and e.team == 1 and e.type == "rifle": foe = e; break
	if foe: V.center_on((foe.x + vey.x) / 2, (foe.y + vey.y) / 2)
	tut._show_enemy("e:rifle")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/04_enemy_card.png")
	tut.enemy_box.visible = false
	show_objective()
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/05_drills.png")
	var py: Ent = null
	for e in S.ents:
		if e.alive and e.team == 0 and e.type == "pyro": py = e; break
	if foe and py: tut.ev("kill", foe, py)
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/06_drill_done.png")
	tut.queue.clear(); tut.open_card("pyro")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/07_card_pyro.png")
	tut.close_card()
	brief_i = 1
	play({"mission": D.camp("ashen").missions[1], "level": "normal"})
	tut.queue.clear(); tut.step_i = 1; tut.step_on = false
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/08_lesson_build.png")
	tut.open_card("turret")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/09_card_building.png")
	tut.close_card(); tut.open_card("l_groups")
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/10_card_lesson.png")
	tut.close_card()
	open_menu()
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/11_pause.png")
	tut.seen["e:tank"] = true; tut.seen["raider"] = true
	tut.open_manual("menu")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/12_manual.png")
	tut.man_tab = 1; tut.man_sel = "e:tank"; tut._fill_manual(); U._seg_pick("tut_tab", "1")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/13_manual_enemy.png")
	tut.man_tab = 0; tut.man_sel = "arcc"; tut._fill_manual(); U._seg_pick("tut_tab", "0")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/14_manual_locked.png")
	show_start(); camp_id = "ashen"; open_brief(2)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/15_brief.png")
	show_campaigns()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/16_campaigns.png")

## AF_MODE=menus: one screenshot per menu screen.
func _menu_shots(dir: String) -> void:
	U.show_overlay("skirmish")
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/01_skirmish.png")
	U.btn.camp_tile.pressed.emit()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/01a_campaigns.png")
	U.camp_scroll.scroll_vertical = 0
	await get_tree().create_timer(0.1).timeout
	# drag the mission list: only the list moves, a drag that scrolled does not open a briefing
	var lr := U.camp_scroll.get_global_rect(); var p0 := lr.get_center() + Vector2(0, lr.size.y * 0.3)
	var sv0 := U.camp_scroll.scroll_vertical
	Input.set_emulate_touch_from_mouse(true)  # ScrollContainer only drag-scrolls on touch screens
	_mouse(p0, true); await get_tree().process_frame
	for k in 8:
		_mouse(p0 - Vector2(0, 25 * (k + 1)), true, true); await get_tree().process_frame
	_mouse(p0 - Vector2(0, 200), false); await get_tree().create_timer(0.4).timeout
	Input.set_emulate_touch_from_mouse(false)
	print("MENU list drag scroll ", sv0, " -> ", U.camp_scroll.scroll_vertical, " brief=", U.overlays.brief.visible)
	await get_tree().create_timer(0.2).timeout
	await _shot(dir + "/01b_scrolled.png")
	U.show_overlay("manual")
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/02_manual.png")
	open_brief(0)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/03_brief.png")
	begin_mission()
	await get_tree().create_timer(1.0).timeout
	open_menu()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/04_pause.png")
	resume()
	S.over = true; end_game(true)
	await get_tree().create_timer(1.6).timeout
	await _shot(dir + "/05_end.png")

## AF_MODE=cine: plays every cutscene (or AF_CINE=id,id) and shoots each shot halfway through, then the game it leads to.
## Run with --fixed-fps 20 so the scene keeps its pace on a slow renderer.
func _cine_shots(dir: String) -> void:
	var ids: Array = Array(OS.get_environment("AF_CINE").split(",", false)) if OS.get_environment("AF_CINE") != "" else Cutscenes.all().keys()
	for id in ids:
		var sc := Cutscenes.scene(id)
		var back := [false]
		start_cutscene(id, func(): back[0] = true)
		var last := -1
		while cut.active:
			await get_tree().process_frame
			if cut.si < cut.shots.size() and cut.si >= 0 and cut.si != last and cut.st >= cut.shots[cut.si].d * 0.6:
				last = cut.si
				await _shot(dir + "/%s_%d.png" % [id, cut.si + 1])
		print("CINE ", id, " done=", back[0])
	# Begin on mission 1 of campaign I: opening (already seen now, so skipped) and intro, then the game
	camp_id = "ashen"; open_brief(0); begin_mission()
	await get_tree().create_timer(1.0).timeout
	cut.skip()
	while cut.active: await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/after_skip.png")
	print("CINE game running=", not paused, " mission=", S.mission.title if S.mission else "")

## AF_MODE=opening: a new player's first start of Campaign I, from the prologue's newsreel through the I-1 news and
## briefing to the mission, one shot every 2 seconds. With --write-movie it records the whole run with its sound.
func _opening_shots(dir: String) -> void:
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE); f.store_string("{}"); f = null
	camp_id = "vanguard"; open_brief(0); begin_mission()
	var t := 0.0; var k := 0
	while (cut.active or bc.active or t < 2.0) and t < 300.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= k * 2.0:
			await _shot(dir + "/open_%03d.png" % k); k += 1
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/open_mission.png")
	print("OPENING done t=", snappedf(t, 0.1), " mission=", S.mission.title if S.mission else "")

## AF_MODE=story: an episode's news and briefing (AF_EP=I-1,II-1 ...), one shot halfway through each line. With
## --write-movie it records the whole reel with its voices.
func _story_shots(dir: String) -> void:
	var eps: Array = Array(OS.get_environment("AF_EP").split(",", false)) if OS.get_environment("AF_EP") != "" else ["I-1"]
	U.show_overlay(""); U.hud.visible = false; U.panel.visible = false
	for ep in eps:
		var done := [false]
		stage_footage(ep)
		bc.play(ep, func():
			end_footage()
			done[0] = true)
		var last := -1
		while bc.active:
			await get_tree().process_frame
			if bc.li != last and bc.lt >= bc.line_len * 0.5:
				last = bc.li
				await _shot(dir + "/%s_%02d.png" % [ep, bc.li + 1])
		print("STORY ", ep, " lines=", bc.lines.size(), " done=", done[0])

## AF_MODE=reset: a save with chapter III open, then the reset button (armed, then done) and the start screen after it.
func _reset_shots(dir: String) -> void:
	var d := {"_level": "hard"}
	for C in D.CAMPAIGNS: d[C.id] = C.missions.size()
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE); f.store_string(JSON.stringify(d)); f = null
	show_start(); await get_tree().create_timer(0.5).timeout; await _shot(dir + "/1_start_before.png")
	show_campaigns(); await get_tree().create_timer(0.3).timeout
	U.btn.reset.pressed.emit(); await get_tree().create_timer(0.2).timeout; await _shot(dir + "/2_armed.png")
	U.btn.reset.pressed.emit(); await get_tree().create_timer(0.3).timeout; await _shot(dir + "/3_reset.png")
	print("after reset: stage ", menu_stage(), " level ", camp_level(), " file ", _camp_file())
	show_start(); await get_tree().create_timer(0.5).timeout; await _shot(dir + "/4_start_after.png")

## AF_MODE=camp: the campaign menu, then every mission's briefing and its opening view, zoomed out. AF_CAMP picks one campaign.
func _camp_shots(dir: String) -> void:
	for C in D.CAMPAIGNS:
		if OS.get_environment("AF_CAMP") != "" and OS.get_environment("AF_CAMP") != C.id: continue   # AF_CAMP=choir: one campaign only
		show_start(); pick_campaign(C.id)
		await get_tree().create_timer(0.4).timeout
		await _shot(dir + "/%s_menu.png" % C.id)
		for i in C.missions.size():
			if OS.get_environment("AF_N") != "" and i >= int(OS.get_environment("AF_N")): break   # AF_N=2: the first two only
			open_brief(i)
			await get_tree().create_timer(0.3).timeout
			await _shot(dir + "/%s_%d_brief.png" % [C.id, i + 1])
			play({"mission": C.missions[i], "level": camp_level()})   # straight in (begin_mission plays scenes first)
			for k in 60:
				S.step(0.05)
			await get_tree().create_timer(1.0).timeout
			await _shot(dir + "/%s_%d_start.png" % [C.id, i + 1])
			paused = true
			V.cam_z = float(OS.get_environment("AF_ZOOM")) if OS.get_environment("AF_ZOOM") != "" else 0.5
			V.clamp_cam(); V.fog_clear(true)
			var m = S.marks()
			if OS.get_environment("AF_ZOOM") != "": V.center_on(D.WW / 2.0, D.WH / 2.0)   # the whole map
			elif m.size(): V.center_on(m[0][0] * T, m[0][1] * T)
			await get_tree().create_timer(0.5).timeout
			await _shot(dir + "/%s_%d_wide.png" % [C.id, i + 1])
			paused = true

## AF_MODE=height: high-ground vision on the terrain lab plateau. 1: from below the cliff top stays dark; 2: from the
## cliff top the plain below shows; 3: units on the cliff top that fire show for a moment.
func _height_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().terrain
	M.punits = []; M.posts = []
	D.norm_mission(M, "lab", "vanguard", 0)
	play({"mission": M, "level": "normal"})
	S.unlock_region("east")
	paused = true
	var low := [[57, 19, "tank"], [56, 22, "tank"], [57, 17, "rifle"], [56, 15, "rifle"], [55, 20, "rifle"]]
	var top := [[62, 17, "rifle"], [62, 19, "rifle"], [63, 21, "lancer"], [64, 15, "tank"], [63, 13, "rifle"]]
	for step in ["1_below", "2_above", "3_fire"]:
		for e in S.ents:
			if e.kind == "u": e.alive = false
		S.ents = S.ents.filter(func(e): return e.alive)
		var mine: Array = []; var foes: Array = []
		for k in 5:
			var a: Array = top[k] if step == "2_above" else low[k]
			var b: Array = low[k] if step == "2_above" else top[k]
			var m = S.spawn_unit(0, a[2], a[0] * T + 16, a[1] * T + 16); m.ang = PI if step == "2_above" else 0.0; mine.append(m)
			var f = S.spawn_unit(1, b[2], b[0] * T + 16, b[1] * T + 16); f.ang = 0.0 if step == "2_above" else PI; foes.append(f)
		for e in S.ents: e.hold = true
		if step == "3_fire":
			for k in [0, 2]: foes[k].fired_t = S.time; foes[k].target = mine[k]
		S.vis.fill(0); S.update_vision()
		V.cam_z = 1.2; V.center_on(60 * T, 19 * T)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/" + step + ".png")

## AF_MODE=scale (unit size and hit feedback, 2026-12-02): a skirmish across a cliff at the zoom a match starts at, then
## closer. Shoot it at phone size (AF_DPI=400 --resolution 2410x1080) to judge how big units read on a phone.
func _scale_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 8; var y0: float = hq.y - T * 10
	for i in 5:
		for t in [[0, "tank", 0.0], [1, "tank", 5.0], [0, "rifle", -1.2], [1, "rifle", 6.2], [0, "lancer" if i % 2 else "rifle", -2.2], [1, "brute", 7.0]]:
			var u := S.spawn_unit(t[0], t[1], x0 + i * T * 1.1, y0 + float(t[2]) * T)
			u.ang = PI / 2 if t[0] == 0 else -PI / 2; u.tang = u.ang
	S.update_vision(); V.fog_clear(true)
	S.group_move(S.ents.filter(func(e): return e.kind == "u" and e.team == 0 and e.alive and not e.d.harv), x0 + T * 2.2, y0 + T * 2.5, "amove")
	S.group_move(S.ents.filter(func(e): return e.kind == "u" and e.team == 1 and e.alive and not e.d.harv), x0 + T * 2.2, y0 + T * 1.5, "amove")
	V.cam_z = float(OS.get_environment("AF_ZOOM")) if OS.get_environment("AF_ZOOM") != "" else V.Z_PLAY; V.center_on(x0 + T * 2.2, y0 + T * 2.5)
	var mix := OS.get_environment("AF_MIX")   # sfx | music | all: record the fight's sound (--write-movie) to check the mix
	if mix != "":
		if mix == "sfx": AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
		if mix == "music": AudioServer.set_bus_mute(AudioServer.get_bus_index("Sfx"), true)
		A.intensity = 1.0
		await get_tree().create_timer(12.0).timeout
		return
	for k in 3:
		await get_tree().create_timer(1.3).timeout
		await _shot(dir + "/scale_default_%d.png" % k)
	V.cam_z = 1.8
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/scale_close.png")

## AF_MODE=voiceorders: spoken orders on the river map (typed here, read like speech): place names while listening,
## the understood-order card and the drawn orders for a hold, a flank, two orders at once and one not understood.
func _vo_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 95, "map": "crossing"})
	for v in S.vis.size(): S.vis[v] = 2
	for e in S.ents:
		if e.team == 1 and e.kind == "u": e.alive = false
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 6; var y0: float = hq.y - T * 6
	for i in 4:
		S.spawn_unit(0, "tank", x0 + i * T, y0)
		S.spawn_unit(0, "rifle", x0 + i * T, y0 + T * 1.5)
		S.spawn_unit(0, "rifle", x0 + i * T, y0 + T * 2.2)
	var foe := S.spawn_unit(1, "tank", x0 + T * 5, y0 - T * 4); foe.post = true; foe.d = foe.d.duplicate(); foe.d.dmg = 0
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 0.75; V.center_on(x0 + T * 5, y0 - T * 4)
	await get_tree().create_timer(0.6).timeout
	vo_listen = true; vo_live = "tanks hold the central ford"; U.talk.down = true; talk_st = "listening"; talk_lvl = 0.6; talk_on = true
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/vo_1_listening.png")
	vo_listen = false; vo_live = ""; U.talk.down = false; talk_on = false
	# the cards that say what went wrong: nothing heard, words but no order (with the engine's other guesses), voice off
	voice_order([""], talk_err("error:7"))
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/vo_7_heard_nothing.png")
	voice_order(["banana the bridge", "panama the bridge", "and then the bridge"])
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/vo_8_no_order_alts.png")
	_vo_notice("VOICE ORDERS OFF", "No speech engine found: install \"Speech Recognition & Synthesis\" by Google")
	vo_card.detail = "Android 14 (samsung SM-S911B) · on-device false · recognizer false · default none · services none"
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/vo_9_off.png")
	vo_card = {}
	var says := ["tanks hold the central ford", "infantry flank left", "tanks hold the ford, infantry flank right", "banana the bridge", "everyone go"]
	for i in says.size():
		voice_order([says[i]])
		await get_tree().create_timer(0.5).timeout
		await _shot(dir + "/vo_%d_%s.png" % [i + 2, says[i].replace(" ", "_").replace(",", "")])
		vo_card = {}

## AF_MODE=levels: every campaign mission with raised ground, fog lifted and the HUD hidden: the whole map, then
## close on its first ramp. A check that cliffs, ramps and decor read well at the current level height.
func _levels_shots(dir: String) -> void:
	# AF_EPS=I-2,I-3: only those episodes (with or without raised ground), no skirmish maps
	var eps: Array = Array(OS.get_environment("AF_EPS").split(",", false))
	# skirmish: each high-ground layout, whole map then close on the first hill
	for sd in ([] if eps.size() else [3000, 3001, 3002]):
		play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": sd})
		for k in 20: S.step(0.05)
		paused = true; U.visible = false
		S.vis.fill(2); V.upd_fog()
		V.cam_z = 0.45; V.center_on(D.WW / 2.0, D.WH / 2.0)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/skirmish_%d_wide.png" % (sd % 3))
		var c: Array = S.skirmish_levels(sd).levels[0].c
		V.cam_z = 1.0; V.center_on(c[0] * T, c[1] * T)
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/skirmish_%d_hill.png" % (sd % 3))
		U.visible = true; paused = false
	if OS.get_environment("AF_SKIRMISH_ONLY") != "": return
	for C in D.CAMPAIGNS:
		for m in C.missions:
			if not (m.map.has("levels") if eps.is_empty() else eps.has(m.get("ep", ""))): continue
			play({"mission": m, "level": "normal"})
			for k in 20: S.step(0.05)
			paused = true; U.visible = false
			S.vis.fill(2); V.upd_fog()
			var tag: String = m.get("ep", C.id + str(m.idx + 1))
			V.cam_z = 0.45; V.center_on(D.WW / 2.0, D.WH / 2.0)
			await get_tree().create_timer(0.8).timeout
			await _shot(dir + "/" + tag + "_wide.png")
			var r: Array = m.map.get("ramps", [[D.MW / 2, D.MH / 2]])[0]
			# AF_AT=x,y: the close shot looks at that tile instead of the first ramp
			var at: PackedStringArray = OS.get_environment("AF_AT").split(",", false)
			if at.size() == 2: r = [float(at[0]), float(at[1])]
			V.cam_z = 1.0; V.center_on(r[0] * T, r[1] * T)
			await get_tree().create_timer(0.6).timeout
			await _shot(dir + "/" + tag + "_ramp.png")
			U.visible = true; paused = false

## AF_MODE=terrain: the terrain lab (Campaign.labs()): a 96 x 48 map with a plateau and a terrace, the east region
## closed, then open, then cliffs falling across the pass. Shots near and zoomed out at each step.
func _terrain_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().terrain
	D.norm_mission(M, "lab", "vanguard", 0)
	play({"mission": M, "level": "normal"})
	for k in 40: S.step(0.05)
	var wide := func(name: String) -> void:
		for i in S.vis.size(): S.vis[i] = 0 if S.lock[i] else 2
		V.upd_fog()
		V.cam_z = 0.45; V.center_on(D.WW / 2.0, D.WH / 2.0)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/" + name + "_wide.png")
	paused = true
	await wide.call("1_closed")
	V.cam_z = 1.0; V.center_on(30 * T, 24 * T)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/1_closed_near.png")
	S.unlock_region("east")
	await wide.call("2_open")
	for i in S.vis.size(): S.vis[i] = 2
	V.upd_fog()
	V.cam_z = 1.0; V.center_on(70 * T, 26 * T)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/2_plateau_near.png")
	S.change_terrain(M.fall)
	V.cam_z = 1.0; V.center_on(34 * T, 24 * T)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/3_cliffs_fallen.png")
	await wide.call("3_after")

## AF_MODE=sea: the sea lab (Campaign.labs().sea): the bay wide, the coastal shelf and a reef near, then a Hydrofoil
## made a transport for the shot taking rifles aboard, the UNLOAD order, and the landing on the island.
func _sea_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().sea
	D.norm_mission(M, "lab", "vanguard", 0)
	D.UN.hydrofoil.hold = 8   # a stand-in transport until the faction phases add real ones
	play({"mission": M, "level": "normal"})
	tut.set_mode("off")
	for i in S.vis.size(): S.vis[i] = 2
	for k in 20: S.step(0.05)
	V.upd_fog()
	V.cam_z = 0.42; V.center_on(D.WW / 2.0, D.WH / 2.0)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/1_bay_wide.png")
	var sh := -1
	for x in range(20, 40):
		if S.shal[24 * D.MW + x]: sh = x; break
	var rs: Array = S.ents.filter(func(e): return e.team == 0 and e.type == "rifle")
	var boat := S.spawn_unit(0, "hydrofoil", (sh + 2) * T + 16, 24 * T + 16)
	for k in 3:   # three rifles wading along the shelf
		rs[k].x = (sh + 0.5) * T; rs[k].y = (20 + k * 1.2) * T; rs[k].lx = rs[k].x; rs[k].ly = rs[k].y
	S.group_move(rs.slice(0, 3), (sh + 0.5) * T, 15 * T, "move")
	for k in 30: S.step(0.05)
	V.cam_z = 1.1; V.center_on((sh + 3) * T, 20 * T)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/2_shelf_wading.png")
	S.board_order(rs, boat)
	for k in 30: S.step(0.05)
	V.cam_z = 1.2; V.center_on(boat.x - T * 3, boat.y)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/3_boarding.png")
	for k in 900:
		S.step(0.05)
		if boat.pax.size() == rs.size(): break
	S.set_sel([boat]); update_cmd()
	unload_aim = true; update_cmd()
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/4_unload_order.png")
	unload_aim = false
	S.unload_order([boat], 60 * T, 24 * T)
	for k in 1200:
		S.step(0.05)
		if boat.pax.is_empty(): break
	for k in 40: S.step(0.05)
	V.cam_z = 1.0; V.center_on(boat.x + T * 2, boat.y)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/5_landed.png")

## AF_MODE=seapact: the Pact's navy in the sea lab: a Drydock, a Dreadnought shelling the island, Flak Barges, a
## Landing Barge, a Dredger on a reef, a Sea Fort, a Pontoon Bridge, a Mudskipper, a Hauler and Ember Zeppelins.
func _sea_pact_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().sea.duplicate(true); M.tech = null
	D.norm_mission(M, "lab", "ashen", 0)
	play({"mission": M, "level": "normal", "fac": "ashen"})
	tut.set_mode("off")
	S.teams[0].fac = "ashen"; S.teams[0].credits = 50000
	for i in S.vis.size(): S.vis[i] = 2
	var sw: Ent = null
	for y in range(16, 34):
		for x in range(16, 34):
			if sw == null and S.can_place(0, "slipway", x, y, false) and S.water_beside(x, y, 2, 2): sw = S.add_building(0, "slipway", x, y)
	sw.born = -9.0; S.finish_upgrade(sw)
	var wet_at := func(x0: int, y0: int, m: int) -> Vector2:
		var w = S.nearest_walk(x0, y0, x0, y0, m)
		return Vector2(w.x * T + 16, w.y * T + 16) if w != null else Vector2(x0 * T, y0 * T)
	var put := func(t: String, at: Vector2, ang: float) -> Ent:
		var u := S.spawn_unit(0, t, at.x, at.y); u.ang = ang; u.tang = ang; return u
	put.call("dread", wet_at.call(44, 22, 3), 0.0)
	put.call("flakb", wet_at.call(41, 18, 1), 0.2); put.call("flakb", wet_at.call(41, 27, 1), -0.2)
	var bg: Ent = put.call("barge", wet_at.call(36, 24, 1), 0.0)
	var dr: Ent = put.call("dredger", wet_at.call(42, 12, 1), 0.5); dr.hs = "find"
	put.call("ironclad", wet_at.call(46, 32, 1), -0.4)
	put.call("mudskip", wet_at.call(34, 32, 2), 0.3)
	var x0 := 0   # a bridge from the shore out along row 36
	for x in range(20, 50):
		if x0 == 0 and S.wet(36 * D.MW + x): x0 = x
	for k in 4:
		if S.can_place(0, "pontoon", x0 + k * 2, 35, false): S.add_building(0, "pontoon", x0 + k * 2, 35).born = -9.0
	var fort := false   # a Sea Fort on the shelf north of the Slipway
	for y in range(8, 20):
		for x in range(20, 46):
			if not fort and S.shal[y * D.MW + x] and S.shal[y * D.MW + x + 1] and S.can_place(0, "seafort", x, y, false):
				S.add_building(0, "seafort", x, y).born = -9.0; fort = true
	var hl: Ent = put.call("hauler", Vector2(30 * T, 20 * T), 0.0)
	for k in 2: put.call("zeppelin", Vector2((48 + k * 2) * T, (18 + k * 3) * T), 0.0)
	for k in 2: put.call("gyro", Vector2(38 * T, (14 + k * 2) * T), 0.0)
	var ships := S.ents.filter(func(e): return e.team == 0 and e.kind == "u" and e.type == "scorpion")
	for k in 15: S.step(0.05)
	S.update_vision(); V.upd_fog()
	V.cam_z = 0.55; V.center_on(42 * T, 24 * T)
	await get_tree().create_timer(1.2).timeout
	await _shot(dir + "/1_pact_fleet_wide.png")
	V.cam_z = 1.15; V.center_on(42 * T, 23 * T)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/2_dreadnought.png")
	V.cam_z = 1.1; V.center_on((x0 + 4) * T, 33 * T)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/3_bridge_mudskipper.png")
	var sf := S.ents.filter(func(e): return e.type == "seafort")
	if sf.size():
		V.cam_z = 1.2; V.center_on(sf[0].x, sf[0].y)
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/3b_seafort.png")
	var isle := S.ents.filter(func(e): return e.team == 1 and e.alive)
	for z in S.ents.filter(func(e): return e.team == 0 and e.type == "zeppelin"):
		if isle.size(): z.target = isle[0]; z.order = "attack"; z.auto = false
	for k in 400:
		S.step(0.05)
		if S.ents.any(func(e): return e.type == "zeppelin" and e.cn > 0 and e.cn < 3): break
	var zz := S.ents.filter(func(e): return e.type == "zeppelin" and e.run == 1)
	V.cam_z = 1.0; V.center_on(zz[0].x if zz.size() else 58 * T, zz[0].y if zz.size() else 24 * T)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/4_carpet_run.png")
	V.cam_z = 1.2; V.center_on(sw.x + T * 2, sw.y)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/5_drydock.png")

## AF_MODE=seavan: the Vanguard's fleet in the sea lab: a Sea Pad with an Aegis Cruiser flown onto it, a Manta and a
## Hydrofoil, an Offshore Drill Rig on a reef, Lance fighters, a Talon run and a Kite carrying troopers.
func _sea_van_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().sea.duplicate(true); M.tech = null
	D.norm_mission(M, "lab", "vanguard", 0)
	play({"mission": M, "level": "normal", "fac": "vanguard"})
	tut.set_mode("off"); seed(5)
	S.teams[0].credits = 50000
	for i in S.vis.size(): S.vis[i] = 2
	S.add_building(0, "hq", 12, 20).born = -9.0
	S.add_building(0, "lz", 10, 27).born = -9.0
	S.add_building(0, "uplink", 16, 28).born = -9.0
	for x in range(30, 14, -1):
		if S.count(0, "sigmast") == 0 and S.tile_ok(x, 24): S.add_building(0, "sigmast", x, 24).born = -9.0
	for x in range(30, 14, -1):
		if S.count(0, "sigmast") < 2 and S.tile_ok(x, 14): S.add_building(0, "sigmast", x, 14).born = -9.0
	var pad: Ent = null
	for y in range(18, 30):
		for x in range(28, 44):
			if pad == null and S.can_place(0, "seapad", x, y, false) and S.terr[y * D.MW + x + 1] == D.WATER: pad = S.add_building(0, "seapad", x, y)
	if pad: pad.born = -9.0
	var rig := false   # on the north reef (a Relay Mast would carry Signal out there in a real game)
	for y in range(9, 15):
		for x in range(39, 46):
			if not rig and S.wet(y * D.MW + x) and S.wet(y * D.MW + x + 1) and S.wet((y + 1) * D.MW + x) and S.wet((y + 1) * D.MW + x + 1) and S.live_ore(x + 1.0, y + 1.0, 2.5) > 0:
				S.add_building(0, "rig", x, y).born = -9.0; rig = true
	var wet_at := func(x0: int, y0: int, m: int) -> Vector2:
		var w = S.nearest_walk(x0, y0, x0, y0, m)
		return Vector2(w.x * T + 16, w.y * T + 16) if w != null else Vector2(x0 * T, y0 * T)
	var put := func(t: String, at: Vector2, ang: float) -> Ent:
		var u := S.spawn_unit(0, t, at.x, at.y); u.ang = ang; u.tang = ang; return u
	var px: float = pad.x / T if pad else 36.0; var py: float = pad.y / T if pad else 24.0
	put.call("aegis", wet_at.call(int(px) + 5, int(py), 3), 0.0)
	put.call("hydrofoil", wet_at.call(int(px) + 4, int(py) + 5, 1), 0.3)
	put.call("manta", wet_at.call(int(px) - 1, int(py) + 6, 2), -0.4)
	for k in 3: put.call("lance", Vector2((px + 2 + k * 1.2) * T, (py - 6 - k * 0.6) * T), -0.3)
	var kt: Ent = put.call("kite", Vector2((px - 6) * T, (py - 3) * T), 0.2)
	var tl: Ent = put.call("talon", Vector2((px + 10) * T, (py - 2) * T), 0.0)
	for k in 30: S.step(0.05)
	S.update_vision(); V.upd_fog()
	V.cam_z = 0.6; V.center_on((px + 3) * T, py * T)
	await get_tree().create_timer(1.2).timeout
	await _shot(dir + "/1_vanguard_fleet_wide.png")
	V.cam_z = 1.2; V.center_on((px + 3) * T, py * T)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/2_seapad_aegis.png")
	var rg := S.ents.filter(func(e): return e.type == "rig")
	if rg.size():
		V.cam_z = 1.2; V.center_on(rg[0].x, rg[0].y)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/3_rig.png")
	# a Talon run on the island garrison, and a Kite lifting troopers
	var isle := S.ents.filter(func(e): return e.team == 1 and e.alive)
	if isle.size(): tl.target = isle[0]; tl.order = "attack"; tl.auto = false
	var rs := S.ents.filter(func(e): return e.team == 0 and e.type == "rifle").slice(0, 6)
	S.board_order(rs, kt)
	for k in 200:
		S.step(0.05)
		if tl.run == 1: break
	V.cam_z = 1.1; V.center_on(tl.x, tl.y)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/4_talon_run.png")
	for k in 300:
		S.step(0.05)
		if kt.pax.size() >= rs.size(): break
	S.set_sel([kt]); update_cmd()
	V.cam_z = 1.2; V.center_on(kt.x, kt.y)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/5_kite_loaded.png")

## AF_MODE=seachoir: the Choir at sea in the sea lab: a Reef Garden on the north reef with its Hum over the water, a
## Leviathan and Undertows, Drowned Thralls on the sea floor, Shrike flocks and Bloats over a Pact flotilla.
## AF_MODE=seamissions: the retuned campaign missions at their sea moments, fog lifted: I-1 in the Mantas under
## the Sea Forts, I-3's Pontoon Bridge and Ironclads, II-7's Dreadnought and the Aegis Cruisers, III-8's reefs.
func _sea_mission_shots(dir: String) -> void:
	var shots := [["I-1", 20, 0.0, [30, 50], 0.8], ["I-3", 20, 0.0, [50, 31], 0.8], ["II-7", 80, 0.0, [46, 46], 0.65], ["III-8", 20, 0.0, [32, 60], 0.5], ["II-4", 40, 0.0, [40, 32], 0.8]]
	for sh in shots:
		var M: Dictionary = {}
		for C in D.CAMPAIGNS:
			for m in C.missions:
				if m.ep == sh[0]: M = m
		play({"mission": M, "level": "normal"})
		tut.set_mode("off")
		for i in sh[1]: S.step(0.05)
		paused = true; U.visible = false
		S.vis.fill(2)
		for e in S.ents: e.seen = true
		V.upd_fog()
		V.cam_z = sh[4]; V.center_on(sh[3][0] * T, sh[3][1] * T)
		await get_tree().create_timer(0.9).timeout
		await _shot(dir + "/%s.png" % sh[0])
		U.visible = true; paused = false

## AF_MODE=seamaps: the skirmish setup with its map picker, then each skirmish map from high up, fog lifted.
func _sea_map_shots(dir: String) -> void:
	U.show_overlay("skirmish")
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/0_picker.png")
	var n := 1
	for k in Sim.SKIRMISH_MAPS:
		play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 5150, "map": k})
		tut.set_mode("off")
		for i in 20: S.step(0.05)
		paused = true; U.visible = false
		S.vis.fill(2); V.upd_fog()
		V.cam_z = 0.42; V.center_on(D.WW / 2.0, D.WH / 2.0)
		await get_tree().create_timer(0.9).timeout
		await _shot(dir + "/%d_%s.png" % [n, k]); n += 1
		U.visible = true; paused = false

func _sea_choir_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().sea.duplicate(true); M.tech = null
	D.norm_mission(M, "lab", "choir", 0)
	play({"mission": M, "level": "normal", "fac": "choir"})
	tut.set_mode("off"); seed(6)
	S.teams[0].credits = 50000
	for i in S.vis.size(): S.vis[i] = 2
	S.add_building(0, "hq", 12, 20).born = -9.0
	S.add_building(0, "garden", 16, 28).born = -9.0
	var rg: Ent = null
	for y in range(8, 16):
		for x in range(38, 46):
			if rg == null and S.can_place(0, "reefg", x, y, false): rg = S.add_building(0, "reefg", x, y)
	if rg: rg.born = -9.0
	var wet_at := func(x0: int, y0: int, m: int) -> Vector2:
		var w = S.nearest_walk(x0, y0, x0, y0, m)
		return Vector2(w.x * T + 16, w.y * T + 16) if w != null else Vector2(x0 * T, y0 * T)
	var put := func(t: String, at: Vector2, ang: float, team := 0) -> Ent:
		var u := S.spawn_unit(team, t, at.x, at.y); u.ang = ang; u.tang = ang; return u
	put.call("leviathan", wet_at.call(44, 20, 3), 0.3)
	for k in 2: put.call("undertow", wet_at.call(40 + k * 3, 26, 1), 0.0)
	for k in 3: put.call("thrall", wet_at.call(36 + k * 2, 30 + k % 2, 3), 0.0).fired_t = -10.0
	put.call("thrall", wet_at.call(37, 33, 3), 0.0).fired_t = 1e9   # one surfacing to strike
	for k in 2: put.call("shrike", Vector2((46 + k * 2) * T, (28 + k) * T), 0.4)
	put.call("bloat", Vector2(50 * T, 33 * T), 0.6)
	put.call("ironclad", wet_at.call(52, 34, 1), PI, 1); put.call("flakb", wet_at.call(55, 31, 1), PI, 1)
	for k in 20: S.step(0.05)
	S.update_vision(); V.upd_fog()
	V.cam_z = 0.6; V.center_on(44 * T, 24 * T)
	await get_tree().create_timer(1.2).timeout
	await _shot(dir + "/1_choir_sea_wide.png")
	if rg:
		V.cam_z = 1.2; V.center_on(rg.x, rg.y + T * 2)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/2_reef_garden_leviathan.png")
	V.cam_z = 1.2; V.center_on(38 * T, 30 * T)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/3_drowned_thralls.png")
	V.cam_z = 1.1; V.center_on(50 * T, 31 * T)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/4_shrikes_bloat.png")

## AF_MODE=seafx (naval and air phase 8): the sea lab in motion: wakes behind a squadron, a Dreadnought hit and
## sinking, shell splashes, a Zeppelin bomb run, and the reefs glowing under the water.
func _sea_fx_shots(dir: String) -> void:
	var M: Dictionary = Campaign.labs().sea.duplicate(true); M.tech = null
	D.norm_mission(M, "lab", "vanguard", 0)
	play({"mission": M, "level": "normal", "fac": "vanguard"})
	tut.set_mode("off"); seed(8)
	for i in S.vis.size(): S.vis[i] = 2
	var wet_at := func(x0: int, y0: int, m: int) -> Vector2:
		var w = S.nearest_walk(x0, y0, x0, y0, m)
		return Vector2(w.x * T + 16, w.y * T + 16) if w != null else Vector2(x0 * T, y0 * T)
	var put := func(t: String, at: Vector2, ang: float, team := 0) -> Ent:
		var u := S.spawn_unit(team, t, at.x, at.y); u.ang = ang; u.tang = ang; return u
	var foils: Array = []
	for k in 3: foils.append(put.call("hydrofoil", wet_at.call(38 + k * 2, 18 + k * 2, 1), 0.0))
	for u in foils: S.set_path(u, int(u.x / T) + 12, int(u.y / T) + 2); u.order = "move"
	put.call("aegis", wet_at.call(44, 30, 3), 0.0)
	var dread: Ent = put.call("dread", wet_at.call(52, 30, 3), PI, 1)
	dread.hp = dread.max_hp * 0.12
	put.call("ironclad", wet_at.call(55, 33, 1), PI, 1)
	var zep: Ent = put.call("zeppelin", Vector2(56 * T, 22 * T), PI, 1)
	zep.target = foils[0]
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 0.9; V.center_on(47 * T, 26 * T)
	for k in 6:
		await get_tree().create_timer(1.1 if k < 3 else 0.7).timeout
		for i in S.vis.size(): S.vis[i] = 2
		for e in S.ents: e.seen = true
		await _shot(dir + "/seafx_%d.png" % k)
		if k == 2 and dread.alive: S.damage(dread, 1e6, "shell", null)   # then it lists and goes under
	V.cam_z = 1.3; V.center_on(42 * T, 13 * T)
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/seafx_reef.png")

## AF_MODE=battle: two armies meet in the open; shots a few moments apart show muzzle flashes, smoke, fire and wrecks.
func _battle_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 8; var y0: float = hq.y - T * 10
	for i in 6:
		for t in [[0, "tank", 0.0], [1, "tank", 4.0], [0, "rifle", -1.0], [1, "rifle", 5.0]]:
			var u := S.spawn_unit(t[0], t[1], x0 + i * T * .9, y0 + float(t[2]) * T)
			u.ang = -PI / 2 if t[0] == 0 else PI / 2; u.tang = u.ang
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.5; V.center_on(x0 + T * 2.5, y0 + T * 2)
	for k in 4:
		await get_tree().create_timer(1.2).timeout
		await _shot(dir + "/battle_%d.png" % k)

## AF_MODE=people (with AF_PEOPLE=1 for the rigged soldiers): a Vanguard squad, Pact Rivet Brutes and Choir Thralls
## walk in, then trade fire. AF_N = soldiers per side (default 6; 60 for the crowd test).
## AF_MODE=roster: every infantry type of the three factions in a row (Vanguard, Pact, Choir), idle, then aiming.
func _roster_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 5; var y0: float = hq.y - T * 9
	var rows := [["rifle", "lancer", "ranger", "medic", "engineer", "jump", "harrow"], ["militia", "brute", "grenadier", "scrapper", "pyro", "vey"],
		["thrall", "keener", "sapper", "cantor"]]
	var all: Array = []
	for r in rows.size():
		for i in rows[r].size():
			var u := S.spawn_unit(0, rows[r][i], x0 + i * T * 1.1, y0 + r * T * 1.3)
			u.ang = PI / 2; u.tang = u.ang; all.append(u)
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 2.6; V.center_on(x0 + T * 3.3, y0 + T * 1.5)
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/roster_0_idle.png")
	var dummy := S.spawn_unit(1, "rifle", x0 + T * 3.3, y0 + T * 9)
	for u in all:
		if u.team == 0: u.target = dummy
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/roster_1_aim.png")
	V.cam_z = 1.3; V.center_on(x0 + T * 3.3, y0 + T * 1.8)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/roster_2_far.png")

func _people_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 6; var y0: float = hq.y - T * 9
	var n := int(OS.get_environment("AF_N")) if OS.get_environment("AF_N") != "" else 6
	var mine: Array = []; var theirs: Array = []
	for i in n:
		var row := i / 6; var col := i % 6
		mine.append(S.spawn_unit(0, "rifle", x0 + col * T * .7, y0 + T * (3.0 + row * .8)))
		var ty := "brute" if i % 2 == 0 else "thrall"
		theirs.append(S.spawn_unit(1, ty, x0 + col * T * .7, y0 - T * (2.5 + row * .8)))
	for u in mine: u.ang = -PI / 2; u.tang = u.ang
	for u in theirs: u.ang = PI / 2; u.tang = u.ang
	S.update_vision(); V.fog_clear(true)
	var near := 2.0 if n <= 6 else 1.2
	V.cam_z = near; V.center_on(x0 + T * 1.8, y0 + T * 0.5)
	S.group_move(mine, x0 + T * 1.8, y0 + T * 1.2, "move")
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/people_0_walk.png")
	V.cam_z = 2.4; V.center_on(x0 + T * 1.8, y0 + T * 2.0)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/people_1_walk_close.png")
	for k in 3:
		await get_tree().create_timer(1.4).timeout
		V.cam_z = near if k < 2 else 2.4; V.center_on(x0 + T * 1.8, y0 + T * (0.5 if k < 2 else -1.5))
		await _shot(dir + "/people_%d_fight.png" % (k + 2))
	var fps := 0.0
	for k in 60:
		await get_tree().process_frame; fps += Engine.get_frames_per_second()
	print("PEOPLE fps ", fps / 60.0, " units ", n * 2)

## Preview build of the rigged soldiers: every skirmish opens with 60 Troopers against 30 Rivet Brutes and 30 Thralls
## marching at each other in front of the player's base, and an FPS counter, to judge looks and speed on a phone.
var _fps_lbl: Label = null
func _people_crowd() -> void:
	var hq: Ent = S.find_hq(0)
	var x0: float = hq.x + T * 4; var y0: float = hq.y - T * 8
	var mine: Array = []; var theirs: Array = []
	for i in 60:
		var r := i / 10; var c := i % 10
		mine.append(S.spawn_unit(0, "rifle", x0 + c * T * .7, y0 + T * (2.0 + r * .7)))
		theirs.append(S.spawn_unit(1, "brute" if i % 2 == 0 else "thrall", x0 + c * T * .7, y0 - T * (5.0 + r * .7)))
	for u in mine: u.ang = -PI / 2; u.tang = u.ang
	for u in theirs: u.ang = PI / 2; u.tang = u.ang
	S.group_move(mine, x0 + T * 3, y0 - T * 1.5, "amove"); S.group_move(theirs, x0 + T * 3, y0 + T * 1.5, "amove")
	V.cam_z = 1.4; V.center_on(x0 + T * 3, y0)
	if _fps_lbl == null:
		_fps_lbl = Label.new(); _fps_lbl.position = Vector2(12, 120); _fps_lbl.add_theme_font_size_override("font_size", 22)
		_fps_lbl.add_theme_color_override("font_color", Color(1, 1, .6)); add_child(_fps_lbl)
		var tm := Timer.new(); tm.wait_time = 0.5; tm.autostart = true; add_child(tm)
		tm.timeout.connect(func(): _fps_lbl.text = "%d FPS · %d soldiers" % [Engine.get_frames_per_second(), S.ents.filter(func(e): return e.alive and e.kind == "u" and e.d.cat == "inf").size()])

## AF_MODE=flow: a campaign mission started as a player starts it (AF_CAMP, AF_I from 1): the campaign opening, the
## episode's news and briefing, the intro, then 12 s of the battle. Meant for --write-movie previews.
func _flow_shots(dir: String) -> void:
	camp_id = OS.get_environment("AF_CAMP") if OS.get_environment("AF_CAMP") != "" else "vanguard"
	var i := int(OS.get_environment("AF_I")) - 1 if OS.get_environment("AF_I") != "" else 0
	open_brief(i); begin_mission()
	while S.mission == null or S.mission.get("ep", "") != D.camp(camp_id).missions[i].get("ep", "") or S.cine or bc.active or cut.active:
		await get_tree().process_frame
	await get_tree().create_timer(12.0).timeout
	await _shot(dir + "/flow_%s_%d.png" % [camp_id, i + 1])

## AF_MODE=store: the store screenshots in aurite-front/store (run at 1920x1080): the campaign menu, a news
## broadcast, then a close battle for each army (no tutorial cards, the fog lifted).
func _store_shots(dir: String) -> void:
	tut.set_mode("off"); seed(7)
	show_start(); pick_campaign("vanguard")
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/1_campaigns.png")
	camp_id = "vanguard"; open_brief(0); begin_mission()
	while not bc.active: await get_tree().process_frame
	await get_tree().create_timer(9.0).timeout
	await _shot(dir + "/2_broadcast.png")
	bc.skip()
	while S.mission == null or S.cine or bc.active or cut.active: await get_tree().process_frame
	# a close fight for each army: player below facing up, enemy above facing down, away from the bases
	var fights := [
		["3_iron_tide", "vanguard", "ashen", [["tank", "scorpion"], ["rifle", "pyro"], ["ranger", "rifle"]], 0],
		["4_pact", "ashen", "vanguard", [["scorpion", "tank"], ["pyro", "rifle"], ["anvilf", "lancer"]], 1],
		["5_choir", "choir", "vanguard", [["mantis", "tank"], ["thrall", "rifle"], ["knot", "rifle"]], 2]]
	for f in fights:
		play({"fac": f[1], "enemy": f[2], "diff": "normal", "seed": 4242})
		S.time = 25.0; S.ai_t = 1e9
		for v in S.vis.size(): S.vis[v] = 2
		var hq: Ent = S.find_hq(0)
		var x0: float = hq.x + T * 3; var y0: float = hq.y - T * 20
		for i in 5:
			for r in 3:
				var pair: Array = f[3][r]
				for side in 2:
					var jx := randf_range(-0.35, 0.35) + (0.5 if r % 2 else 0.0); var jy := randf_range(-0.4, 0.4)
					var u := S.spawn_unit(side, pair[side], x0 + (i + jx) * T * 1.2, y0 + (5.5 + r * 1.3 + jy if side == 0 else r * 1.3 + jy) * T)
					if u: u.ang = -PI / 2 + randf_range(-.3, .3) if side == 0 else PI / 2 + randf_range(-.3, .3); u.tang = u.ang
		S.update_vision(); V.fog_clear(true)
		V.cam_z = 1.35; V.center_on(x0 + T * 2.5, y0 + T * 4)
		await get_tree().create_timer(3.6).timeout
		U.toast_box.visible = false
		await _shot(dir + "/%s.png" % f[0])
	# the Chorus Well sings on a Vanguard column
	play({"fac": "choir", "enemy": "vanguard", "diff": "normal", "seed": 4242})
	S.time = 25.0; S.ai_t = 1e9
	for v in S.vis.size(): S.vis[v] = 2
	var h2: Ent = S.find_hq(0)
	var w: Ent = S.place_near(0, "chorus", h2.tx + 4, h2.ty - 4)
	var cx: float = h2.x + T * 4; var cy: float = h2.y - T * 18
	for i in 4:
		S.spawn_unit(1, "tank", cx + (i - 1.5) * T * 1.4, cy - T)
		S.spawn_unit(1, "rifle", cx + (i - 1.5) * T * 1.2, cy + T)
	for i in 6:
		var th := S.spawn_unit(0, "thrall", cx + (i - 2.5) * T, cy + T * 6)
		if th: th.ang = -PI / 2; th.tang = th.ang
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.05; V.center_on(cx, cy + T * 2)
	if w: S.launch_sw(w, cx, cy)
	await get_tree().create_timer(2.9).timeout
	U.toast_box.visible = false
	await _shot(dir + "/6_chorus.png")

## AF_MODE=colony: a Choir colony past its field cap (dormant growths, a Seed, feeding Thralls) and the Pact surplus readout.
func _colony_shots(dir: String) -> void:
	play({"fac": "choir", "enemy": "vanguard", "diff": "normal", "seed": 4242})
	S.ai_t = 1e9
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var oi := -1
	for i in D.MW * D.MH:
		var dd := Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length()
		if S.ore[i] > 0 and dd < 16 and dd > 8: oi = i; break
	var g: Ent = S.place_near(0, "garden", oi % D.MW, oi / D.MW)
	g.born = -9.0
	for k in 9:
		var b: Ent = S.place_near(0, "spire" if k % 2 else "burrow", g.tx, g.ty)
		if b: b.born = -9.0
	for k in 4:
		var th := S.spawn_unit(0, "thrall", (oi % D.MW) * T + 16 + k * 10, (oi / D.MW) * T + 16)
		th.path = []
	S.spawn_unit(0, "seed", g.x + T * 3, g.y + T * 3)
	S.upd_colonies(0)
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.4; V.center_on(g.x, g.y)
	await get_tree().create_timer(2.5).timeout
	await _shot(dir + "/colony_choir.png")
	play({"fac": "ashen", "enemy": "vanguard", "diff": "normal", "seed": 4242})
	S.ai_t = 1e9
	hq = S.find_hq(0)
	for k in 4:
		var f: Ent = S.place_near(0, "power", hq.tx + 2, hq.ty + 6)
		if f: f.born = -9.0
	S.calc_power()
	for v in S.vis.size(): S.vis[v] = 2
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.4; V.center_on(hq.x + T * 2, hq.y + T * 4)
	await get_tree().create_timer(1.5).timeout
	await _shot(dir + "/surplus_ashen.png")

## AF_MODE=themes: the same skirmish map drawn in each of the six map themes, near and zoomed out (ground and decor checks).
func _theme_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	paused = true
	for v in S.vis.size(): S.vis[v] = 2
	S.update_vision(); V.fog_clear(true)
	var hq: Ent = S.find_hq(0)
	for th in D.THEMES:
		S.theme = th; V.build_world()
		for z in [[1.2, "near"], [2.6, "far"]]:
			V.cam_z = z[0]; V.center_on(hq.x + T * 3, hq.y - T * 4)
			await get_tree().create_timer(.35).timeout
			await _shot(dir + "/theme_%s_%s.png" % [th, z[1]])
		# the nearest river bank to the base
		var best := Vector2(-1, -1); var bd := 1e9
		for i in S.terr.size():
			if S.terr[i] == D.WATER:
				var p := Vector2(i % D.MW, i / D.MW); var dd := p.distance_to(Vector2(hq.tx, hq.ty))
				if dd < bd: bd = dd; best = p
		if best.x >= 0:
			V.cam_z = 1.6; V.center_on(best.x * T, best.y * T)
			await get_tree().create_timer(.35).timeout
			await _shot(dir + "/theme_%s_river.png" % th)

## AF_MODE=ctx: the side panel following the selection, for each army (AF_FAC=one to pick): nothing selected (the
## Yard's list), each producer with an order queued, a building with orders of its own, units, an enemy, and the
## hidden panel peeking out for a building. Prints what each context shows for the test log.
func _ctx_shots(dir: String) -> void:
	var facs := [OS.get_environment("AF_FAC")] if OS.get_environment("AF_FAC") != "" else ["ashen", "vanguard", "choir"]
	for fac in facs:
		play({"fac": fac, "enemy": "choir" if fac != "choir" else "ashen", "diff": "normal"})
		await get_tree().create_timer(6.0).timeout   # the build icons render a couple of frames each
		for i in 20 * 240:
			S.step(0.05)
			if i % 20 == 0: S.ai_think(S.teams[0])
		S.teams[0].auto = false
		S.teams[0].credits = 9000
		var hq := S.find_hq(0)
		V.cam_z = 1.0; V.center_on(hq.x + 40, hq.y + 20)
		S.set_sel([]); update_cmd()
		var bq := ""
		for k in U.items:
			if U.items[k].visible and not U.items[k].locked: bq = U.items[k].type; break
		if bq != "": click_item("bld", bq)
		for i in 30: S.step(0.05)
		refresh_panel(true)
		await get_tree().create_timer(0.5).timeout
		if placing != null: end_placing()   # a structure that finished early waits as READY instead
		S.set_sel([hq]); update_cmd()
		await get_tree().create_timer(0.5).timeout
		print("CTX ", fac, " yard ring: ", U.ring.secs.map(func(s): return s.key))
		await _shot(dir + "/%s_1_yard.png" % fac)
		S.set_sel([]); update_cmd()
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/%s_1c_none.png" % fac)
		var n := 2
		for bt in producers:
			if bt == "hq": continue
			var own := S.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "b" and e.type == bt)
			if own.is_empty(): print("CTX ", fac, " ", bt, ": none built"); continue
			prod_chip_tap(bt)
			if n == 2: cmd_btn("loop")
			for k in U.items:
				var it = U.items[k]
				if it.visible and not it.locked and it.cat != "bld": click_item(it.cat, it.type); click_item(it.cat, it.type); break
			for i in 10: S.step(0.05)
			refresh_panel(true)
			await get_tree().create_timer(0.4).timeout
			print("CTX ", fac, " ", bt, " tabs=", prod_cats(bt), ": ", U.ring.secs.map(func(s): return s.key), " head=", U.ctx_name.text, " / ", U.ctx_sub.text)
			await _shot(dir + "/%s_%d_%s.png" % [fac, n, bt]); n += 1
		# a producer shortcut: the Yard's half ring with the selection and the map left alone, caught mid-turn
		S.set_sel([]); update_cmd()
		U.ring.toggle_dock("hq")
		await get_tree().create_timer(0.4).timeout
		print("CTX ", fac, " shortcut hq: ", U.ring.secs.map(func(s): return s.key))
		await _shot(dir + "/%s_%d_shortcut_yard.png" % [fac, n]); n += 1
		U.ring.scroll_to = -1.0; U.ring.scroll = -1.45   # turned back past the start: the loop's last sectors come in at the top
		await RenderingServer.frame_post_draw
		U.ring.scrolling = true; U.ring.scroll = -1.45; U.ring._layout()
		await _shot(dir + "/%s_%d_shortcut_yard_turning.png" % [fac, n]); n += 1
		U.ring.scrolling = false
		U.ring.toggle_dock("hq")
		# a building with orders of its own (Hearth: Muster; else an upgradable one)
		var other: Ent = null
		for e in S.ents:
			if e.alive and e.team == 0 and e.kind == "b" and not producers.has(e.type) and (e.d.get("muster", 0) > 0 or not S.upg_def(e).is_empty()): other = e; break
		if other:
			S.set_sel([other]); V.center_on(other.x, other.y); update_cmd()
			await get_tree().create_timer(0.4).timeout
			print("CTX ", fac, " building ", other.type, " ring=", U.ring.secs.map(func(s): return s.key))
			await _shot(dir + "/%s_%d_building.png" % [fac, n]); n += 1
		# units: a few of the main infantry (Thralls: enough to fuse)
		var inf: String = S.tr_t(0, "rifle")
		var special: String = {"vanguard": "jump", "ashen": "scrapper", "choir": "thrall"}[fac]
		var us := []
		for i in 3: us.append(S.spawn_unit(0, inf, hq.x + 60 + i * 12, hq.y + 70))
		for i in 2: us.append(S.spawn_unit(0, special, hq.x + 60 + i * 12, hq.y + 86))
		us = us.filter(func(e): return e != null)
		S.set_sel(us); V.center_on(hq.x + 60, hq.y + 60); update_cmd()
		cmd_btn("hold")
		if fac == "vanguard": cmd_btn("jump")
		await get_tree().create_timer(0.4).timeout
		print("CTX ", fac, " units head=", U.ctx_name.text, " wheel=", U.wheel.secs.map(func(s): return s.key))
		await _shot(dir + "/%s_%d_units.png" % [fac, n]); n += 1
		print("CTX ", fac, " hold=", us.filter(func(u): return u.hold).size(), " jump_aim=", jump_aim)
		if jump_aim:
			var jt := us.filter(func(u): return u.d.jump > 0)
			var p0 := Vector2(jt[0].x, jt[0].y)
			var sp := V.w2s(p0.x + 5 * T, p0.y, S.h_at(p0.x + 5 * T, p0.y)); tap(sp.x, sp.y, false)
			for i in 30: S.step(0.05)
			print("CTX jump moved ", Vector2(jt[0].x, jt[0].y).distance_to(p0) / T, " tiles, cooldown cap ", U.btn.jump.cap)
		cmd_btn("scatter"); cmd_btn("hold")
		S.set_sel([]); update_cmd()

func _ctx_items() -> Array:
	var out := []
	for k in U.items:
		if U.items[k].visible: out.append(U.items[k].type)
	return out

## AF_MODE=radar: radar mode. A skirmish with five squads spread over the map and enemies at two of them; shots from
## today's closest zoom out to the whole map (near, the blend, radar), then real touches, the same as on the map: tap badge
## 2 (squad 2 alone), swipe from badge 2 across badge 3 (both), tap the enemy (they attack), drag open ground (the map
## moves, the pick stays), a double-tap (no dive), a swipe from an icon. The log lines start with RADAR.
func _radar_shots(dir: String) -> void:
	seed(7)
	play({"fac": OS.get_environment("AF_FAC") if OS.get_environment("AF_FAC") != "" else "ashen", "enemy": "vanguard", "diff": "normal"})
	for i in 20 * 240:
		S.step(0.05)
		if i % 20 == 0: S.ai_think(S.teams[0])
	S.teams[0].auto = false
	var types := {}
	for e in S.ents:
		if Squads.eligible(e) and not e.d.eng: types[e.type] = true
	var pk: Array = types.keys()
	if pk.size() < 2: pk = ["rifle", "brute", "grenadier", "boars", "scorpion"].filter(func(t): return D.UN.has(t) and not D.UN[t].get("no", []).has(S.fac_of(0)))
	var etypes := ["tank", "lancer", "rifle", "buggy"]
	var spots := [Vector2(22 * T, 30 * T), Vector2(38 * T, 40 * T), Vector2(14 * T, 38 * T), Vector2(30 * T, 18 * T), Vector2(46 * T, 50 * T)]
	var sizes := [9, 7, 5, 6, 4]
	for g in 5:
		var part := []
		for i in sizes[g]:
			var u := S.spawn_unit(0, pk[(g + i) % pk.size()], spots[g].x + randf_range(-50, 50), spots[g].y + randf_range(10, 90))
			if u != null: part.append(u)
		S.set_sel(part); sel_src = ""; command(null, spots[g].x, spots[g].y, part)
	var foes := []
	for i in 6: foes.append(S.spawn_unit(1, etypes[i % 4], 30 * T + randf_range(-40, 40), 13 * T + randf_range(-40, 40)))
	for i in 4: foes.append(S.spawn_unit(1, etypes[i % 4], 47 * T + randf_range(-40, 40), 44 * T + randf_range(-40, 40)))
	for i in 20 * 8: S.step(0.05)
	S.set_sel([]); _squad_chips(); update_cmd()
	print("RADAR squads ", sq.list.map(func(q): return [q.n, q.ids.size()]))
	var shots := [["1_near", 0.5], ["2_blend", 0.42], ["3_radar", V.Z_MIN]]
	for z in shots:
		V.cam_z = z[1]; V.center_on(28 * T, 34 * T)
		await get_tree().create_timer(0.5).timeout
		await _shot(dir + "/radar_" + z[0] + ".png")
		print("RADAR zoom ", z[1], " k=", V.radar_k(), " on=", V.radar_on, " badges ", rd.badges.size())
	var bpos := func(n: int) -> Vector2:
		for b in rd.badges:
			if b.n == n: return (b.rect as Rect2).get_center()
		return Vector2(-1, -1)
	var tap_at := func(p: Vector2) -> void:
		_touch(0, p, true); await get_tree().process_frame; _touch(0, p, false); await get_tree().process_frame
	var n2 := sq.members(S, 2).size(); var n3 := sq.members(S, 3).size()
	await tap_at.call(bpos.call(2)); await get_tree().create_timer(0.45).timeout
	print("RADAR tap badge 2: sel ", S.sel.size(), " of ", n2)
	# a swipe from badge 2 across badge 3 picks both squads, as a swipe across units does on the map
	var p2: Vector2 = bpos.call(2); var p3: Vector2 = bpos.call(3)
	_touch(0, p2, true); await get_tree().process_frame
	for i in 8:
		_drag(0, p2.lerp(p3, (i + 1) / 8.0)); await get_tree().process_frame
	_touch(0, p3, false); await get_tree().process_frame
	print("RADAR swipe badges 2 to 3: sel ", S.sel.size(), " squads fully in ", sq.list.filter(func(q): return sq.members(S, q.n).all(func(e): return e.sel)).map(func(q): return q.n))
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/radar_4_two_squads.png")
	var f: Ent = foes.filter(func(e): return e != null and e.alive)[0]
	f.x = sq.members(S, 2)[0].x; f.y = sq.members(S, 2)[0].y + 120
	for i in 10: S.step(0.05)
	var fp3 := V.w2s(f.x, f.y, S.h_at(f.x, f.y)); var fp := Vector2(fp3.x, fp3.y)
	print("RADAR enemy visible ", S.visible_to_player(f))
	await tap_at.call(fp); await get_tree().create_timer(0.45).timeout
	print("RADAR order on enemy: orders ", S.sel.map(func(e): return e.order), " sel ", S.sel.size())
	# one finger on open ground drags the map, as it does near the ground: no box
	var g0 := V.w2s(8 * T, 40 * T, 0.0); var o := Vector2(g0.x, g0.y); var cam0 := Vector2(V.cam_x, V.cam_y); var keep := S.sel.size()
	_touch(0, o, true); await get_tree().process_frame
	for i in 6:
		_drag(0, o + Vector2(-10 * (i + 1), -5 * (i + 1))); await get_tree().process_frame
	_touch(0, o + Vector2(-60, -30), false); await get_tree().process_frame
	print("RADAR drag on open ground: camera moved ", Vector2(V.cam_x, V.cam_y).distance_to(cam0) > 1.0, " sel kept ", S.sel.size() == keep)
	for i in 20: S.step(0.05)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/radar_6_orders.png")
	# double-tap open ground: no dive any more (its first tap sent the army there); pinching in is the way down
	var g3 := V.w2s(8 * T, 12 * T, 0.0); var g := Vector2(g3.x, g3.y)
	var z0 := V.cam_z
	tap(g.x, g.y, false); tap(g.x, g.y, false)   # straight to tap(): the software renderer here is too slow for real double-taps
	await get_tree().create_timer(0.8).timeout
	print("RADAR double-tap: cam_z ", z0, " -> ", V.cam_z, " radar ", V.radar_on)
	# a swipe from one of squad 2's icons picks the icons it passes over
	var m2 := sq.members(S, 2).filter(func(e): return e.alive)
	if m2.size():
		var q2 := V.w2s(m2[0].x, m2[0].y, S.h_at(m2[0].x, m2[0].y)); var s0 := Vector2(q2.x, q2.y)
		_touch(0, s0, true); await get_tree().process_frame
		for i in 6:
			_drag(0, s0 + Vector2(8 * (i + 1), 4 * (i + 1))); await get_tree().process_frame
		_touch(0, s0 + Vector2(48, 24), false); await get_tree().process_frame
		print("RADAR swipe from an icon: sel ", S.sel.size(), " src '", sel_src, "'")
	await _shot(dir + "/radar_7_swipe.png")

## AF_MODE=squads: the squad strip. Three squads formed by orders (one under fire, one idle), fresh units in NEW,
## squad 1 selected with JOIN showing, then a mixed selection with its type chips. AF_FAC picks the army.
func _squad_shots(dir: String) -> void:
	play({"fac": OS.get_environment("AF_FAC") if OS.get_environment("AF_FAC") != "" else "ashen", "enemy": "vanguard", "diff": "normal"})
	for i in 20 * 150:
		S.step(0.05)
		if i % 20 == 0: S.ai_think(S.teams[0])
	S.teams[0].auto = false
	var c := Vector2(S.p0.x * T + 16, (S.p0.y - 1) * T)
	var army := S.ents.filter(func(e): return Squads.eligible(e) and not e.d.eng and e.intun <= 0)
	for t in army.map(func(e): return e.type).slice(-2):   # a few more of the rarer types, so three squads fit
		for i in 3: S.spawn_unit(0, t, c.x + randf_range(-40, 40), c.y + randf_range(20, 60))
	army = S.ents.filter(func(e): return Squads.eligible(e) and not e.d.eng and e.intun <= 0)
	var by := {}
	for e in army: by[e.type] = by.get(e.type, []) + [e]
	var types := by.keys(); types.sort_custom(func(a, b): return by[a].size() > by[b].size())
	print("SQUADS army ", army.size(), " types ", types.map(func(t): return [t, by[t].size()]))
	# squad 1: the biggest type plus one of the second (mixed), squad 2: the rest of the second, squad 3: two of the third
	var s1: Array = by[types[0]].slice(0, 6) + (by[types[1]].slice(0, 2) if types.size() > 1 else [])
	S.set_sel(s1); command(null, c.x + 60, c.y + 30, s1)
	if types.size() > 1 and by[types[1]].size() > 3:
		var s2: Array = by[types[1]].slice(2, 5)
		S.set_sel(s2); command(null, c.x + 120, c.y - 40, s2)
	if types.size() > 2 and by[types[2]].size() >= 2:
		var s3: Array = by[types[2]].slice(0, 2)
		S.set_sel(s3); command(null, c.x - 40, c.y + 60, s3)
	for i in 60: S.step(0.05)
	var q2 = sq.find(2)
	if q2 != null:
		for e in sq.members(S, 2): e.hit_t = 3.0; e.hp = e.max_hp * 0.45
	print("SQUADS ", sq.list.map(func(q): return [q.n, q.ids.size()]), " new ", sq.fresh(S).size())
	S.set_sel([]); squad_tap(1); V.center_on(c.x + 60, c.y + 30)
	_squad_chips(); update_cmd()
	await get_tree().create_timer(0.6).timeout
	await _shot(dir + "/squads_1_join.png")
	S.set_sel(sq.members(S, 1)); sel_src = ""; update_cmd()
	await get_tree().create_timer(0.3).timeout
	print("SQUADS type chips ", U.type_btns.filter(func(b): return b.visible).map(func(b): return b.text))
	join_btn()
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/squads_2_joined.png")
	squad_tap(0)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir + "/squads_3_all_types.png")

## AF_MODE=fields: living fields. One ore field fresh, one tired (half its vitality), one killed (grey stumps).
func _field_shots(dir: String) -> void:
	play({"fac": "vanguard", "diff": "normal", "seed": 4242})
	paused = true
	for i in D.MW * D.MH: S.vis[i] = 2
	V.fog_clear(true)
	# group ore tiles into fields by flood fill, then pick three
	var seen := {}; var fields: Array = []
	for i in D.MW * D.MH:
		if S.ore[i] <= 0 or seen.has(i): continue
		var f: Array = []; var q := [i]; seen[i] = true
		while q.size():
			var c: int = q.pop_back(); f.append(c)
			for o in [1, -1, D.MW, -D.MW]:
				var n: int = c + o
				if n >= 0 and n < D.MW * D.MH and S.ore[n] > 0 and not seen.has(n): seen[n] = true; q.append(n)
		fields.append(f)
	fields.sort_custom(func(a, b): return a.size() > b.size())
	var names := ["fresh", "tired", "dead"]
	for k in mini(3, fields.size()):
		for i in fields[k]:
			if k == 1: S.take_ore(i, S.ore[i] * 6 / 10, 80.0)
			if k == 2: S.take_ore(i, S.ore[i], 100.0)
	V.upd_ore()
	for k in mini(3, fields.size()):
		var c: int = fields[k][fields[k].size() / 2]
		V.cam_z = 1.6; V.center_on((c % D.MW) * T + 16.0, (c / D.MW) * T + 16.0)
		await get_tree().create_timer(.4).timeout
		await _shot(dir + "/field_%s.png" % names[k])

## AF_MODE=b: every building model, then the build, sell and collapse animations and a harvester at work.
func _bld_test(dir: String) -> void:
	play({"fac": OS.get_environment("AF_FAC") if OS.get_environment("AF_FAC") != "" else "vanguard", "diff": "normal"})
	paused = true
	var hq: Ent = S.ents.filter(func(e): return e.team == 0 and e.type == "hq")[0]
	var bs: Array = []
	for t in D.ALLB:
		if t == "wall" or not S.avail(0, t): continue
		var sp = S.ai_spot(0, t, hq)
		if sp == null: continue
		var b := S.add_building(0, t, sp.x, sp.y); b.born = -9.0; bs.append(b)
		S.update_vision()
	S.update_vision(); V.fog_clear(true)
	await get_tree().create_timer(.5).timeout
	for b in [hq] + bs:
		V.cam_z = 2.4; V.center_on(b.x, b.y)
		await get_tree().create_timer(.25).timeout
		await _shot(dir + "/b_%s.png" % b.type)
	var f: Ent = bs.filter(func(e): return e.type == "factory")[0]
	V.cam_z = 1.9; V.center_on(f.x, f.y)
	for k in [.15, .4, .7, .95]:
		f.born = S.time - k * 2.2
		await get_tree().create_timer(.15).timeout
		await _shot(dir + "/build_%d.png" % int(k * 100))
	f.born = -9.0
	S.produce_done(S.teams[0], "tank"); S.time += .5
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/door.png")
	var ref := S.sell(f)
	print("BLDTEST sold for ", ref)
	for k in 3:
		S.time += .5
		await get_tree().create_timer(.3).timeout
		await _shot(dir + "/sell_%d.png" % k)
	var p: Ent = bs.filter(func(e): return e.type == "power")[0]
	V.center_on(p.x, p.y)
	S.kill(p)
	for k in 3:
		S.time += .45
		await get_tree().create_timer(.3).timeout
		await _shot(dir + "/die_%d.png" % k)
	if not S.avail(0, "harv"): return
	paused = false
	var hv = null
	for e in S.ents:
		if e.alive and e.type == "harv": hv = e
	for i in 20 * 40:
		S.step(.05)
		if hv.hs == "mine": break
	V.cam_z = 2.2; V.center_on(hv.x, hv.y)
	await get_tree().create_timer(.6).timeout
	await _shot(dir + "/mine.png")
	hv.load = D.HARV_CAP
	for i in 20 * 60:
		S.step(.05)
		if hv.hs == "unload": break
	V.center_on(hv.x, hv.y - 20)
	await get_tree().create_timer(.7).timeout
	await _shot(dir + "/unload.png")
	print("BLDTEST done hs=", hv.hs, " parts=", S.parts.size())

## AF_MODE=up: for each faction, every upgradable building next to its upgraded twin, then the scaffold while an
## upgrade runs, the reveal and the selected building's UPGRADE button.
func _upgrade_shots(dir: String) -> void:
	for fac in D.FAC_ORDER:
		play({"fac": fac, "enemy": "ashen" if fac != "ashen" else "vanguard", "diff": "normal", "seed": 4242})
		paused = true
		var hq: Ent = S.find_hq(0)
		var pairs: Array = []
		for t in D.UPG:
			if not S.avail(0, t): continue
			var two: Array = []
			var d: Dictionary = D.BLD[t]; var spot = null
			# side by side on open ground near the yard
			for r in range(4, 22):
				for a in 24:
					var x := hq.tx + int(round(cos(TAU * a / 24.0) * r)); var y := hq.ty + int(round(sin(TAU * a / 24.0) * r))
					var ok := true
					for yy in range(y - 1, y + d.h + 1):
						for xx in range(x - 1, x + d.w * 2 + 2):
							if not S.inb(xx, yy) or S.terr[yy * D.MW + xx] >= D.ROCK or S.ore[yy * D.MW + xx] > 0 or S.bmap[yy * D.MW + xx]: ok = false
					if ok: spot = Vector2i(x, y); break
				if spot != null: break
			if spot == null: continue
			for k in 2:
				var b := S.add_building(0, t, spot.x + k * (d.w + 1), spot.y); b.born = -9.0; two.append(b)
			S.update_vision()
			if two.size() == 2:
				S.finish_upgrade(two[1]); two[1].up_t = -99.0; pairs.append(two)
		S.update_vision(); V.fog_clear(true)
		await get_tree().create_timer(.5).timeout
		for two in pairs:
			V.cam_z = 2.4 - 0.3 * two[0].w; V.center_on((two[0].x + two[1].x) / 2, (two[0].y + two[1].y) / 2)
			await get_tree().create_timer(.25).timeout
			await _shot(dir + "/%s_%s.png" % [fac, two[0].type])
		if fac != "vanguard": continue
		# a reactor mid-upgrade, selected, with the button showing progress; then the reveal
		var p: Ent = pairs[0][0]
		S.teams[0].credits = 5000.0; S.add_building(0, "refinery", hq.tx - 6, hq.ty + 4)
		S.set_sel([p]); S.start_upgrade(p); p.upg = .42
		V.cam_z = 1.6; V.center_on(p.x, p.y)
		await get_tree().create_timer(.4).timeout
		await _shot(dir + "/upgrading.png")
		S.set_sel([]); S.finish_upgrade(p)
		for k in 3:
			S.time += .35
			await get_tree().create_timer(.2).timeout
			await _shot(dir + "/reveal_%d.png" % k)
		S.time += 2.0
		var fr: Ent = pairs.filter(func(two): return two[0].type == "factory")[0][0]
		S.set_sel([fr]); update_cmd()
		await get_tree().create_timer(.3).timeout
		await _shot(dir + "/button.png")

## AF_MODE=pact: the Ashen Pact's base, every Pact unit in rows, a boar charge, a wreck being revived by a Scrapper,
## and the HUD with the unit cap and the Hearth's MUSTER button.
## AF_MODE=vanguard: the Vanguard base inside its Signal, each prefab, the roster, a delivery landing and the HUD.
func _vanguard_shots(dir: String) -> void:
	play({"fac": "vanguard", "enemy": "ashen", "diff": "normal", "seed": 4242})
	paused = true
	S.teams[0].credits = 9000.0
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var bs: Array = []
	for t in ["sigmast", "barracks", "lz", "drill", "uplink", "sentry", "pdl", "dome", "sigmast", "bastion", "skyfall"]:
		var sp = S.ai_spot(0, t, hq)
		if sp == null: print("no spot for ", t); continue
		var b := S.add_building(0, t, sp.x, sp.y); b.born = -9.0; bs.append(b)
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.1; V.center_on(hq.x + T * 2, hq.y - T * 2)
	await get_tree().create_timer(.6).timeout
	await _shot(dir + "/v1_base.png")
	var seen := {}
	for b in bs:
		if seen.has(b.type): continue
		seen[b.type] = true
		V.cam_z = 2.6; V.center_on(b.x, b.y)
		await get_tree().create_timer(.25).timeout
		await _shot(dir + "/v_b_%s.png" % b.type)
	var x0: float = (hq.tx + 6) * T; var y0: float = (hq.ty - 14) * T
	var rows := [["rifle", "lancer", "ranger", "medic", "jump", "k9", "engineer"], ["buggy", "tank", "railtank", "walker"], ["spotter", "hornets", "hornets", "skyhawk", "dropship"]]
	for ri in rows.size():
		var row: Array = rows[ri]
		for i in row.size():
			var u := S.spawn_unit(0, row[i], x0 + i * T * (1.1 if ri == 0 else 2.0), y0 + ri * T * 2.4); u.ang = PI * .75; u.tang = u.ang
			if row[i] == "dropship": u.captive = true
	V.cam_z = 3.4; V.center_on(x0 + T * 3.4, y0)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/v2_infantry.png")
	V.cam_z = 2.6; V.center_on(x0 + T * 3, y0 + T * 2.4)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/v3_vehicles.png")
	V.cam_z = 2.2; V.center_on(x0 + T * 4, y0 + T * 3.4)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/v4_air.png")
	# a delivery on its way in, shields under fire
	var lz: Ent = bs.filter(func(e): return e.type == "lz")[0]
	var ship := S.send_dropship(S.teams[0], "pk_strike", lz)
	ship.x = lz.x - T * 4; ship.y = lz.y - T * 2
	var tk: Ent = S.ents.filter(func(e): return e.alive and e.type == "tank")[0]
	S.damage(tk, 90.0, "shell", null); S.set_sel([tk, S.ents.filter(func(e): return e.alive and e.type == "walker")[0]])
	paused = false
	for i in 12: S.step(.05)
	paused = true
	V.cam_z = 1.7; V.center_on(lz.x, lz.y)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/v5_delivery.png")
	# placing a prefab: the Signal rings
	S.teams[0].prod.bld.cur = "sentry"; S.teams[0].prod.bld.ready = true; S.teams[0].prod.bld.prog = 1.0
	start_placing("sentry")
	V.cam_z = 0.9; V.center_on(hq.x + T * 3, hq.y - T * 3)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/v6_signal.png")
	end_placing()

func _pact_shots(dir: String) -> void:
	play({"fac": "ashen", "enemy": "vanguard", "diff": "normal", "seed": 4242})
	paused = true
	S.teams[0].credits = 9000.0
	var hq: Ent = S.find_hq(0)
	var bs: Array = []
	for t in ["kiln", "kiln", "smelter", "muster", "hearth", "workshop", "works", "mast", "hammer", "hearth", "pylon", "rift"]:
		var sp = S.ai_spot(0, t, hq)
		if sp == null: continue
		var b := S.add_building(0, t, sp.x, sp.y); b.born = -9.0; bs.append(b)
		S.update_vision()
	S.update_vision(); V.fog_clear(true)
	V.cam_z = 1.1; V.center_on(hq.x + T * 2, hq.y - T * 2)
	await get_tree().create_timer(.6).timeout
	await _shot(dir + "/p1_base.png")
	var seen := {}
	for b in [hq] + bs:
		if seen.has(b.type): continue
		seen[b.type] = true
		V.cam_z = 2.4; V.center_on(b.x, b.y)
		await get_tree().create_timer(.25).timeout
		await _shot(dir + "/p_b_%s.png" % b.type)
	var x0: float = (hq.tx + 6) * T; var y0: float = (hq.ty - 14) * T
	var rows := [["militia", "brute", "grenadier", "pyro", "scrapper", "boars", "boars", "boars"],
		["raider", "scorpion", "anvilf", "anvila", "kettle", "howler", "crawler"], ["jugg", "arcc", "gyro", "zeppelin"]]
	for ri in rows.size():
		var row: Array = rows[ri]
		for i in row.size():
			var u := S.spawn_unit(0, row[i], x0 + i * T * (1.1 if ri == 0 else 1.7), y0 + ri * T * 2.2); u.ang = PI * .75; u.tang = u.ang
	S.update_vision()
	V.cam_z = 3.4; V.center_on(x0 + T * 4, y0)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/p2_infantry.png")
	V.cam_z = 2.6; V.center_on(x0 + T * 5, y0 + T * 2.2)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/p3_vehicles.png")
	V.cam_z = 2.4; V.center_on(x0 + T * 3, y0 + T * 4.4)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/p4_heavy_air.png")
	# a boar charge into a Vanguard squad, and a wreck a Scrapper is reviving
	var ex: float = x0 + T * 2; var ey: float = y0 - T * 6
	var foes: Array = []
	for i in 4:
		var f := S.spawn_unit(1, "rifle", ex + i * T, ey); f.hp *= 4; f.max_hp *= 4; foes.append(f)
	var tk := S.spawn_unit(1, "tank", ex + T * 6, ey + T * 2)
	S.kill(tk)
	var boars := S.ents.filter(func(e): return e.alive and e.type == "boars")
	S.attack_order(boars, foes[1])
	var sc: Ent = S.ents.filter(func(e): return e.alive and e.type == "scrapper")[0]
	S.scrap_order([sc], S.wrecks[0])
	S.update_vision(); paused = false
	for i in 20 * 3: S.step(.05)
	paused = true
	V.cam_z = 1.9; V.center_on(ex + T * 3, ey + T * 1)
	await get_tree().create_timer(.5).timeout
	await _shot(dir + "/p5_charge_wreck.png")
	# the river: a Slipway on the shore and a River Ironclad afloat
	var best := -1; var bd := 1e9
	for i in D.MW * D.MH:
		if S.terr[i] == D.WATER:
			var dd := Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length()
			if dd < bd: bd = dd; best = i
	if best >= 0:
		var wx: int = best % D.MW; var wy: int = best / D.MW
		for v in S.vis.size(): S.vis[v] = 2
		for r in range(1, 6):
			var placed := false
			for oy in range(-r, r + 1):
				for ox in range(-r, r + 1):
					if not placed and S.can_place(0, "slipway", wx + ox, wy + oy, false):
						var sw := S.add_building(0, "slipway", wx + ox, wy + oy); sw.born = -9.0; placed = true
			if placed: break
		var deep := Vector2i(wx, wy); var dn := 0
		for oy in range(-4, 5):
			for ox in range(-4, 5):
				var n := 0
				for ay in range(-2, 3):
					for ax in range(-2, 3):
						if S.passable(1, wx + ox + ax, wy + oy + ay): n += 1
				if n > dn and S.passable(1, wx + ox, wy + oy): dn = n; deep = Vector2i(wx + ox, wy + oy)
		var ic := S.spawn_unit(0, "ironclad", deep.x * T + 16, deep.y * T + 16); ic.ang = PI * .75; ic.tang = ic.ang
		S.update_vision(); V.fog_clear(true)
		V.cam_z = 3.0; V.center_on((wx + deep.x) * T / 2.0, (wy + deep.y) * T / 2.0)
		await get_tree().create_timer(.4).timeout
		await _shot(dir + "/p8_river.png")
	# the HUD: unit cap and the Hearth's MUSTER button
	var hearth: Ent = bs.filter(func(e): return e.type == "hearth")[0]
	S.set_sel([hearth]); update_cmd()
	V.cam_z = 1.6; V.center_on(hearth.x, hearth.y)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/p6_hud_muster.png")
	cmd_btn("muster")
	paused = false
	for i in 20 * 2: S.step(.05)
	paused = true
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/p7_mustered.png")

## AF_MODE=choir: the Hollow Choir's base inside its Hum, a Garden at each age, every form, mutations, the Hollowing,
## a fusion and the HUD with its Pods.
func _choir_shots(dir: String) -> void:
	play({"fac": "choir", "enemy": "vanguard", "diff": "normal", "seed": 4242})
	paused = true
	S.teams[0].credits = 9000.0
	for v in S.vis.size(): S.vis[v] = 2
	var hq: Ent = S.find_hq(0)
	var bs: Array = []
	for t in ["garden", "garden", "garden", "spire", "burrow", "spire", "chorus"]:
		var sp = S.ai_spot(0, t, hq, true)
		if sp == null: print("no spot for ", t); continue
		var b := S.add_building(0, t, sp.x, sp.y); b.born = -9.0; bs.append(b)
	var gs: Array = bs.filter(func(e): return e.type == "garden")
	if gs.size() > 1: S.finish_upgrade(gs[1])
	if gs.size() > 2:
		S.finish_upgrade(gs[2]); S.finish_upgrade(gs[2])
	for g in gs: g.up_t = -9.0; g.pods = 2
	for k in 4:
		if S.can_place(0, "thorn", hq.tx - 2 + k, hq.ty + 5, false): S.add_building(0, "thorn", hq.tx - 2 + k, hq.ty + 5).born = -9.0
	S.calc_hum(); S.update_vision(); V.fog_clear(true)
	S.set_sel([hq])
	V.cam_z = 0.9; V.center_on(hq.x + T * 2, hq.y - T * 2)
	await get_tree().create_timer(.6).timeout
	await _shot(dir + "/c1_base_hum.png")
	S.set_sel([])
	var nm := ["sprout", "bloom", "cathedral"]
	for i in gs.size():
		V.cam_z = 2.4; V.center_on(gs[i].x, gs[i].y - T * 0.5)
		await get_tree().create_timer(.25).timeout
		await _shot(dir + "/c_garden_%s.png" % nm[i])
	V.cam_z = 2.2; V.center_on(hq.x, hq.y - T * 0.4)
	await get_tree().create_timer(.25).timeout
	await _shot(dir + "/c_b_hq.png")
	for t in ["spire", "burrow", "chorus"]:
		var l: Array = bs.filter(func(e): return e.type == t)
		if l.is_empty(): continue
		V.cam_z = 2.4; V.center_on(l[0].x, l[0].y)
		await get_tree().create_timer(.25).timeout
		await _shot(dir + "/c_b_%s.png" % t)
	V.cam_z = 2.6; V.center_on((hq.tx) * T, (hq.ty + 5.5) * T)
	await get_tree().create_timer(.25).timeout
	await _shot(dir + "/c_b_thorn.png")
	# every form, in rows
	var x0: float = (hq.tx + 6) * T; var y0: float = (hq.ty - 14) * T
	var rows := [["thrall", "wretch", "keener", "sapper", "knot", "cantor"], ["skitter", "mantis", "geode", "carillon"], ["moth", "moth"]]
	var all: Array = []
	for ri in rows.size():
		var row: Array = rows[ri]
		for i in row.size():
			var u := S.spawn_unit(0, row[i], x0 + i * T * (1.2 if ri == 0 else 2.2), y0 + ri * T * 2.6); u.ang = PI * .75; u.tang = u.ang; all.append(u)
	V.cam_z = 3.4; V.center_on(x0 + T * 3.0, y0)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/c2_infantry.png")
	V.cam_z = 2.4; V.center_on(x0 + T * 3.3, y0 + T * 2.6)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/c3_beasts.png")
	V.cam_z = 3.0; V.center_on(x0 + T * 6.6, y0 + T * 2.4)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/c3_carillon.png")
	V.cam_z = 3.4; V.center_on(x0 + T * 1.1, y0 + T * 5.2)
	await get_tree().create_timer(.3).timeout
	await _shot(dir + "/c3_moths.png")
	# mutations: the same forms after three kills
	var mrow := ["thrall", "mantis", "skitter", "knot"]
	for i in mrow.size():
		var a := S.spawn_unit(0, mrow[i], x0 + i * T * 2.4, y0 - T * 3); a.ang = PI * .75
		var m := S.spawn_unit(0, mrow[i], x0 + i * T * 2.4 + T, y0 - T * 3); m.ang = PI * .75; S.mutate(m)
	V.cam_z = 3.0; V.center_on(x0 + T * 4, y0 - T * 3)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/c4_mutations.png")
	# an Undertow in the river
	var w = S.shore_near(hq)
	if w != null:
		var best := Vector2i(w.x, w.y); var bn := 0
		for ty in range(w.y - 6, w.y + 7):
			for tx in range(w.x - 6, w.x + 7):
				var n := 0
				for ay in range(-1, 2):
					for ax in range(-1, 2):
						if S.inb(tx + ax, ty + ay) and S.terr[(ty + ay) * D.MW + tx + ax] == D.WATER: n += 1
				if n > bn: bn = n; best = Vector2i(tx, ty)
		var ud := S.spawn_unit(0, "undertow", best.x * T + 16, best.y * T + 16); ud.ang = PI * .75; ud.reveal_t = 1e9
		S.update_vision(); V.fog_clear(true)
		V.cam_z = 3.0; V.center_on(ud.x, ud.y)
		await get_tree().create_timer(.4).timeout
		await _shot(dir + "/c5_undertow.png")
	# the Hollowing: Vanguard troopers die on the crystal by a Garden and get up again
	var g0: Ent = gs[0]; var ot := -1
	for i in D.MW * D.MH:
		if S.ore[i] > 0 and S.in_hum(0, (i % D.MW) * T + 16, (i / D.MW) * T + 16) and Vector2((i % D.MW) * T - g0.x, (i / D.MW) * T - g0.y).length() < T * 4: ot = i; break
	if ot >= 0:
		var fx: float = (ot % D.MW) * T + 16; var fy: float = (ot / D.MW) * T + 16
		for i in 5:
			var f := S.spawn_unit(1, "rifle", fx + (i % 3) * 12 - 12, fy + (i / 3) * 12); f.hp = 6.0 + i * 3
		for i in 3: S.spawn_unit(0, "thrall", fx - T * 2.5, fy + (i - 1) * 14)
		paused = false
		for i in 20 * 3: S.step(.05)
		V.cam_z = 3.0; V.center_on(fx, fy)
		await get_tree().create_timer(.3).timeout
		await _shot(dir + "/c6_crystal_cuts.png")
		for i in 20 * 5: S.step(.05)
		await get_tree().create_timer(.3).timeout
		await _shot(dir + "/c6_hollowing.png")
		paused = true
	# fusion: four Thralls selected, the FUSE button, then the Knot
	var fz: Array = []
	for u in all: u.alive = false
	for i in 4: fz.append(S.spawn_unit(0, "thrall", x0 + T * (2 + (i % 2) * 1.1), y0 + T * ((i / 2) * 1.1)))
	S.set_sel(fz); update_cmd()
	V.cam_z = 3.0; V.center_on(x0 + T * 2.3, y0 + T * 0.3)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/c7_fuse_button.png")
	cmd_btn("fuse")
	for i in 30: S.step(.05)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/c7_knot.png")
	# the HUD: Pods, and a Garden selected with its next age
	S.set_sel([gs[0]]); update_cmd()
	V.cam_z = 1.5; V.center_on(gs[0].x, gs[0].y)
	await get_tree().create_timer(.4).timeout
	await _shot(dir + "/c8_hud_garden.png")
	S.set_sel([])

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)

var mouse_last := Vector2()
func _mouse(p: Vector2, down: bool, motion := false) -> void:
	var e: InputEventMouse
	if motion:
		e = InputEventMouseMotion.new(); e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.relative = (p - mouse_last) * V.ui_scale()
	else:
		e = InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
	e.position = p * V.ui_scale(); e.global_position = e.position; mouse_last = p
	Input.parse_input_event(e)

func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.position = p * V.ui_scale(); e.pressed = down
	Input.parse_input_event(e)

func _drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = i; e.position = p * V.ui_scale()
	Input.parse_input_event(e)

func _input_test() -> void:
	var r: Ent = null
	for e in S.ents:
		if e.team == 0 and e.type == "rifle": r = e; break
	var p3 := V.w2s(r.x, r.y, S.h_at(r.x, r.y) + .2); var p := Vector2(p3.x, p3.y)
	print("INPUT rifle at ", p, " paused=", paused)
	_touch(0, p, true); await get_tree().process_frame; _touch(0, p, false); await get_tree().process_frame
	print("INPUT single tap sel=", S.sel.size())
	await get_tree().create_timer(0.1).timeout
	_touch(0, p, true); await get_tree().process_frame; _touch(0, p, false); await get_tree().process_frame
	print("INPUT double tap sel=", S.sel.size(), " types=", S.sel.map(func(e): return e.type))
	var g := p + Vector2(150, -60)
	_touch(0, g, true); await get_tree().process_frame; _touch(0, g, false); await get_tree().process_frame
	print("INPUT move order: ", S.sel.map(func(e): return e.order))
	# a swipe from one rifle picks the rifles the finger passes over, even with all of them already selected
	var rifles0 := S.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "rifle")
	S.set_sel(rifles0); sel_src = "all"; sel_set = rifles0
	var rp3 := V.w2s(r.x, r.y, S.h_at(r.x, r.y) + .2); var rp := Vector2(rp3.x, rp3.y)
	_touch(0, rp, true); await get_tree().process_frame
	for k in 4:
		_drag(0, rp + Vector2(6 * (k + 1), 3 * (k + 1))); await get_tree().process_frame
	print("INPUT swipe mode=", gest.mode if gest else "none", " sel=", S.sel.size(), " of ", rifles0.size())
	await _shot(OS.get_environment("AF_SHOT") + "/02b_swipe.png")
	_touch(0, rp + Vector2(24, 12), false); await get_tree().process_frame
	print("INPUT swipe sel=", S.sel.map(func(e): return e.type), " src '", sel_src, "' (empty: its next order makes a squad)")
	# a hold on open ground, then a drag, just pans (no hidden hold gestures any more)
	var cx := V.cam_x; var nsel := S.sel.size()
	_touch(0, Vector2(400, 300), true); await get_tree().create_timer(0.7).timeout
	for k in 5:
		_drag(0, Vector2(400 - 40 * (k + 1), 300 + 4 * k)); await get_tree().process_frame
	print("INPUT hold then drag on ground mode=", gest.mode if gest else "none")
	_touch(0, Vector2(200, 316), false); await get_tree().process_frame
	print("INPUT hold-drag pan dx=", V.cam_x - cx, " sel ", nsel, " -> ", S.sel.size())
	# two-finger drag pans, without zooming
	var z0 := V.cam_z
	_touch(0, Vector2(380, 280), true); _touch(1, Vector2(420, 320), true); await get_tree().process_frame
	for k in 5:
		var o := Vector2(-40 * (k + 1), 0)
		_drag(0, Vector2(380, 280) + o); _drag(1, Vector2(420, 320) + o + Vector2(k, 0)); await get_tree().process_frame
	_touch(0, Vector2(180, 280), false); _touch(1, Vector2(224, 320), false); await get_tree().process_frame
	print("INPUT two-finger pan dx=", V.cam_x - cx, " zoom ", z0, " -> ", V.cam_z)
	# the corner wheel: with rifles picked its hub is ATTACK; tap it (a real touch), then its squad ALL sector
	var rif := S.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "rifle")
	S.set_sel(rif); update_cmd(); U.wheel.rebuild()
	var hr = U.wheel.rect_of("amove")
	if hr != null:
		_touch(0, hr.get_center(), true); await get_tree().process_frame; _touch(0, hr.get_center(), false); await get_tree().process_frame
	print("INPUT wheel hub ATTACK amove=", amove, " gest=", gest.mode if gest else "none")
	await _shot(OS.get_environment("AF_SHOT") + "/03_wheel_attack.png")
	if amove: cmd_btn("amove")
	var ar = U.wheel.rect_of("sq_all")
	S.set_sel([]); update_cmd(); U.wheel.rebuild(); ar = U.wheel.rect_of("sq_all")
	if ar != null:
		_touch(0, ar.get_center(), true); await get_tree().process_frame; _touch(0, ar.get_center(), false); await get_tree().process_frame
	print("INPUT wheel ALL sel=", S.sel.size(), " src=", sel_src)
	U.wheel.rebuild()
	print("INPUT corner buttons: ", U.wheel.secs.map(func(s2): return s2.key))
	var srr = U.wheel.rect_of("stop")
	if srr != null and not S.sel.is_empty():
		_touch(0, srr.get_center(), true); await get_tree().process_frame; _touch(0, srr.get_center(), false); await get_tree().process_frame
		print("INPUT corner STOP tapped: sel=", S.sel.size())
	# pinch
	var z := V.cam_z
	_touch(0, Vector2(300, 300), true); _touch(1, Vector2(500, 300), true); await get_tree().process_frame
	for k in 10:
		_drag(0, Vector2(300 - 10 * (k + 1), 300)); _drag(1, Vector2(500 + 10 * (k + 1), 300)); await get_tree().process_frame
	_touch(0, Vector2(200, 300), false); _touch(1, Vector2(600, 300), false); await get_tree().process_frame
	print("INPUT pinch zoom ", z, " -> ", V.cam_z)
	# build a reactor through the panel
	click_item("bld", "power")
	for i in 20 * 9: S.step(0.05)
	click_item("bld", "power")
	print("INPUT placing=", placing)
	confirm_place()
	print("INPUT reactors=", S.count(0, "power"))
	# drag a ready structure out of the Yard's ring onto the map (a real touch on its READY sector)
	V.cam_z = 1.0; V.center_on(S.p0.x * T + 16, (S.p0.y - 1) * T)
	var pt := ""
	for t2 in D.CATS.bld:
		if S.avail(0, t2) and S.has_req(0, D.BLD[t2].req) and not D.BLD[t2].get("kit", 0) and not D.BLD[t2].get("onore", false) and not D.BLD[t2].get("shore", false): pt = t2; break
	click_item("bld", pt)
	for i in 20 * 30: S.step(0.05)
	S.set_sel([S.find_hq(0)]); update_cmd(); refresh_panel(true)
	for k in 3: await get_tree().process_frame
	U.ring.rebuild()
	var rsec = U.ring._find("i:bld:" + pt)
	var ic: Vector2 = U.ring.get_global_transform() * Radial.mid(U.ring.c, rsec.r0, rsec.r1, rsec.a0, rsec.a1) if rsec != null else Vector2()
	print("INPUT ring for yard: ", U.ring.secs.map(func(s2): return s2.key), " ready ", pt, " sector ", ic)
	await _shot(OS.get_environment("AF_SHOT") + "/03b_yard_ring.png")
	var dst := V.s2w(300, 330 - GHOST_LIFT)
	_touch(0, ic, true); await get_tree().process_frame
	for k in 8:
		_drag(0, ic.lerp(Vector2(300, 330), (k + 1) / 8.0)); await get_tree().process_frame
	print("INPUT drag-build placing=", placing)
	_touch(0, Vector2(300, 330), false); await get_tree().process_frame
	var rs := S.ents.filter(func(e): return e.alive and e.team == 0 and e.type == pt)
	print("INPUT drag-build ", pt, "=", rs.size(), " last at ", rs.back().x if rs.size() else 0, ",", rs.back().y if rs.size() else 0, " aimed ", dst)
	end_placing()
	# hold-to-queue five, groups, hidden panel with production chips and the big map
	S.teams[0].credits = 9000
	var inf_t: String = D.sub(S.teams[0].fac, "rifle")
	if S.count(0, "barracks") == 0: S.add_building(0, D.sub(S.teams[0].fac, "barracks") if D.BLD.has(D.sub(S.teams[0].fac, "barracks")) else "barracks", 12, 44)
	queue_many("inf", inf_t, 5)
	print("INPUT queue five: ", S.teams[0].prod.inf.queue.size() + (1 if S.teams[0].prod.inf.cur != "" else 0))
	var rifles := S.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "rifle")
	# squads: an order forms squad 1; its chip selects it, a second tap centres the camera on it
	S.set_sel(rifles); command(null, rifles[0].x + 20, rifles[0].y, rifles); S.set_sel([])
	squad_tap(1); print("INPUT squad 1 select: ", S.sel.size(), " of ", rifles.size(), " squads ", sq.list.size())
	V.center_on(D.WW / 2.0, D.WH / 2.0); squad_tap(1)
	print("INPUT squad 1 recentre: cam ", Vector2(V.cam_x, V.cam_y), " squad at ", Vector2(rifles[0].x, rifles[0].y))
	click_item("bld", "power"); S.step(0.5)
	refresh_panel(true)
	await get_tree().create_timer(0.3).timeout
	print("INPUT chips: ", U.prod_chips.keys().filter(func(c): return U.prod_chips[c].visible))
	await _shot(OS.get_environment("AF_SHOT") + "/04_chips_map_groups.png")
	# a structure's ring: a tap outside it closes it; RALLY then a tap sets the rally point
	var bk: Ent = null
	for e in S.ents:
		if e.alive and e.team == 0 and e.kind == "b" and _rallies(e): bk = e; break
	if bk:
		V.cam_z = 1.0; V.center_on(bk.x, bk.y); S.set_sel([bk]); update_cmd()
		for k in 3: await get_tree().process_frame
		var out := Vector2(V.view_rect().size.x / 2, 70)
		print("INPUT ring open for ", bk.type, ": ", U.ring.secs.size(), " sectors in view, centre ", U.ring.c, " keys ", U.ring.dock_list.map(func(s2): return s2.key))
		_touch(0, out, true); await get_tree().process_frame; _touch(0, out, false); await get_tree().process_frame
		print("INPUT tap outside the ring: sel=", S.sel.size())
		S.set_sel([bk]); update_cmd(); cmd_btn("rally")
		for k in 2: await get_tree().process_frame
		print("INPUT rally aim=", rally_aim, " ring hidden=", U.ring.secs.is_empty() or U.ring.bld == null)
		_touch(0, out, true); await get_tree().process_frame; _touch(0, out, false); await get_tree().process_frame
		print("INPUT rally set=", bk.rally, " sel=", S.sel.size(), " aim=", rally_aim)
	# a producer shortcut: the half ring opens by the column, a finger turns it along the arc, a tap orders, a tap on the
	# map closes it, and neither the selection nor the map moves
	S.set_sel([]); update_cmd()
	var cam0 := Vector2(V.cam_x, V.cam_y)
	var pcy = U.prod_chips.get("hq")
	if pcy != null:
		var cp: Vector2 = pcy.get_global_rect().get_center()
		_touch(0, cp, true); await get_tree().process_frame; _touch(0, cp, false)
		for k in 3: await get_tree().process_frame
		var rg = U.ring; var gt: Transform2D = rg.get_global_transform()
		print("INPUT dock open=", rg.docked, " sectors in view=", rg.secs.size(), " of ", rg.dock_list.size(), " first=", rg.secs.map(func(s2): return s2.key).slice(0, 2))
		var rm: float = (rg.r0 + rg.r1) / 2
		var steps := 8
		for i in steps + 1:
			var a: float = rg.ang(2.5 - 2.0 * float(i) / steps)   # drag two sectors' worth towards the top
			var q: Vector2 = gt * (rg.c + Vector2(cos(a), sin(a)) * rm)
			if i == 0: _touch(0, q, true)
			else: _drag(0, q)
			await get_tree().process_frame
		_touch(0, gt * (rg.c + Vector2(cos(rg.ang(0.5)), sin(rg.ang(0.5))) * rm), false)
		await get_tree().create_timer(0.5).timeout
		print("INPUT dock scrolled to=", rg.scroll_to, " scroll=", snappedf(rg.scroll, 0.01), " first=", rg.secs.map(func(s2): return s2.key).slice(0, 2), " queued=", S.teams[0].prod.bld.cur)
		# the other way, past the start: the loop brings the last sectors in at the top
		for rep in 2:   # two sectors back twice: past the start
			for i in steps + 1:
				var a: float = rg.ang(0.3 + 2.4 * float(i) / steps)
				var q: Vector2 = gt * (rg.c + Vector2(cos(a), sin(a)) * rm)
				if i == 0: _touch(0, q, true)
				else: _drag(0, q)
				await get_tree().process_frame
			_touch(0, gt * (rg.c + Vector2(cos(rg.ang(2.7)), sin(rg.ang(2.7))) * rm), false)
			await get_tree().create_timer(0.5).timeout
		var tops: Array = rg.secs.filter(func(s2): return s2.vf > 0.9)
		tops.sort_custom(func(x, y): return Radial.mid(rg.c, x.r0, x.r1, x.a0, x.a1).y < Radial.mid(rg.c, y.r0, y.r1, y.a0, y.a1).y)
		print("INPUT dock wrapped to=", rg.scroll_to, " top=", tops.map(func(s2): return s2.key).slice(0, 2), " last=", rg.dock_list[-1].key)
		rg.scroll_to = 0.0; rg.scroll = 0.0; rg._layout()   # back to the start for the tap
		var s0 = null
		for s2 in rg.secs:
			if s2.kind == "item" and not U.items[s2.cat + ":" + s2.type].locked and s2.vf > 0.9: s0 = s2; break
		if s0 != null:
			var tp: Vector2 = gt * Radial.mid(rg.c, s0.r0, s0.r1, s0.a0, s0.a1)
			_touch(0, tp, true); await get_tree().process_frame; _touch(0, tp, false)
			for k in 2: await get_tree().process_frame
			print("INPUT dock tap ", s0.type, ": building=", S.teams[0].prod.bld.cur, " queued=", U.items["bld:" + s0.type].n, " active=", U.items["bld:" + s0.type].active, " sel=", S.sel.size())
		var out2 := Vector2(V.view_rect().size.x / 3, V.view_rect().size.y / 2)
		_touch(0, out2, true); await get_tree().process_frame; _touch(0, out2, false); await get_tree().process_frame
		print("INPUT dock tap outside: open=", rg.docked != "", " sel=", S.sel.size(), " map moved=", Vector2(V.cam_x, V.cam_y).distance_to(cam0) > 1)
	# a READY structure dragged straight off its shortcut onto the map
	var pt2 := ""
	for t2 in D.CATS.bld:
		if S.avail(0, t2) and S.has_req(0, D.BLD[t2].req) and not D.BLD[t2].get("kit", 0) and not D.BLD[t2].get("onore", false) and not D.BLD[t2].get("shore", false) and not S.at_limit(0, t2): pt2 = t2; break
	var q2: Dictionary = S.teams[0].prod.bld
	q2.cur = ""; q2.ready = false
	V.cam_z = 1.0; V.center_on(S.p0.x * T + 16, (S.p0.y - 1) * T)
	click_item("bld", pt2)
	for i in 20 * 40: S.step(0.05)
	for k in 3: await get_tree().process_frame
	var hc = U.prod_chips.get("hq")
	var n0: int = S.count(0, pt2)
	await _shot(OS.get_environment("AF_SHOT") + "/09_shortcut_ready.png")
	print("INPUT shortcut ready ", pt2, "=", q2.ready, " chip ready=", hc.is_ready if hc else null)
	if hc != null:
		var c0: Vector2 = hc.get_global_rect().get_center()
		var to := Vector2(460, 420)   # clear of the structure the drag test above put at (300, 330)
		_touch(0, c0, true); await get_tree().process_frame
		for k in 8:
			_drag(0, c0.lerp(to, (k + 1) / 8.0)); await get_tree().process_frame
		print("INPUT shortcut drag placing=", placing != null, " half ring open=", U.ring.docked != "")
		_touch(0, to, false); await get_tree().process_frame
		for k in 2: await get_tree().process_frame
		print("INPUT shortcut drag-build ", pt2, " ", n0, " -> ", S.count(0, pt2), " placing=", placing != null)

## Takes the loading card down once the frame built under it has been drawn (a mission with no scenes to play).
func _close_loader_drawn() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	loader.close()

## AF_MODE=loading: taps Begin on mission 1 of campaign I (opening and episode unseen) and logs every drawn frame:
## whether the loading card is up, which player runs and whether anything is audible, so the card shows on the very
## next frame and no sound starts before the scene's picture does. Shots of the first frames go to dir.
func _loading_trace(dir: String) -> void:
	var f := FileAccess.open("user://campaigns.json", FileAccess.WRITE); f.store_string("{}"); f = null
	camp_id = OS.get_environment("AF_CAMP") if OS.get_environment("AF_CAMP") != "" else "vanguard"
	open_brief(0)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/load_0_brief.png")
	var t0 := Time.get_ticks_msec()
	begin_mission()
	var heard := -1; var card_off := -1
	for k in 600:
		await RenderingServer.frame_post_draw
		var snd := []
		for p in [["cut.voice", cut.voice], ["cut.bed", cut.bed], ["cut.cue", cut.cue], ["bc.voice", bc.voice], ["bc.bed", bc.bed], ["bc.cue", bc.cue], ["music", A.calm]]:
			if p[1].playing: snd.append(p[0])
		var veil: float = cut.veil.color.a if cut.active else (bc.veil.color.a if bc.active else 0.0)
		print("LOAD f=%d ms=%d card=%s a=%.2f cut=%s bc=%s veil=%.2f snd=%s" % [k, Time.get_ticks_msec() - t0, loader.visible, loader.modulate.a, cut.active, bc.active, veil, ",".join(snd)])
		if k < 3: get_viewport().get_texture().get_image().save_png(dir + "/load_f%d.png" % k)
		if heard < 0 and snd.size(): heard = k; get_viewport().get_texture().get_image().save_png(dir + "/load_first_sound.png")
		if card_off < 0 and not loader.visible and k > 0: card_off = k
		if heard >= 0 and k > heard + 20: break
	print("LOAD DONE first sound at frame ", heard, ", card down at frame ", card_off)
	# then the scenes are skipped one by one: each next scene (the episode's news included) must also stay silent until
	# its own first frame is out
	var was := ""
	for k in 900:
		if cut.active and cut.wait_f < 0 and not cut.leaving: cut.skip()
		await RenderingServer.frame_post_draw
		var who := "cut" if cut.active else ("bc" if bc.active else "game")
		var live := (cut.voice.playing or cut.cue.playing or cut.bed.playing) if cut.active else ((bc.voice.playing or bc.cue.playing or bc.bed.playing) if bc.active else false)
		var waiting: bool = (cut.wait_f >= 0) if cut.active else (bc.wait_f >= 0 if bc.active else false)
		if who != was or waiting or k % 30 == 0:
			print("NEXT f=%d %s waiting=%s sound=%s veil=%.2f" % [k, who, waiting, live, cut.veil.color.a if cut.active else (bc.veil.color.a if bc.active else 0.0)])
		if waiting and live: print("NEXT BAD sound while waiting")
		was = who
		if who == "bc" and bc.li > 2: bc.skip()
		if who == "game": break
	print("NEXT DONE")
