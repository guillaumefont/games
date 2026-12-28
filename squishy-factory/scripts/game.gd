class_name Game
extends Node3D
## The game: what is being made, the orders and the clock, the fingers. The screens are in hud.gd.

const SAVE := "user://squishy.json"

var save := Rules.new_save()
var mode := "home"             # home, rush, casual
var view := "home"             # home, bowl, table, press
var stage := Stage.new()
var sfx := Sfx.new()
var pics := Pics.new()
var hud: Hud
var feel := Feel.new()
var bowl: Bowl
var table: Table
var pet: Squishy               # the squishy on the pedestal
var stock := []                # reserve: slimes, with portions in a rush
var pouring := false
var paused := false
var over := false
# rush
var n := 0
var total := 1.0
var left := 1.0
var count := 0
var done := 0
var cares := []
var queue := []
var active := []
var sel := 0
var folk := 0
var hot := false
var joy := 0.0
var leaving := 0.0             # seconds until the served customer goes
# casual
var on_shelf := -1             # the shelf place of the squishy on the pedestal
var rng := RandomNumberGenerator.new()
var _now := 0.0
var _drip := 0.0
var _fingers := {}             # touch index -> what it does
var _rising: Soft              # home: the squishy still rising back
var _rising_i := 0
var save_path := SAVE


func _ready() -> void:
	rng.randomize()
	_load()
	add_child(stage)
	add_child(sfx)
	sfx.muted = save.mute
	add_child(pics)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	home()
	WorkerThreadPool.add_task(Shapes.warm_wax)


func _load() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if d is Dictionary and int(d.get("v", 0)) == 1:
		save.merge(d, true)
		save.rush = int(save.rush)


func store() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))


## Everything is open in casual mode (Guillaume, 2026-12-28); in rushes, what the rushes gave.
func has(id: String) -> bool:
	return mode == "casual" or Rules.is_open(id, save.rush)


func colors() -> Array:
	return Rules.COLORS.keys().filter(has)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			hud.back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if mode == "rush" and hud:
				pause(true)


# ---- going from one thing to another ----

func clean() -> void:
	for x in [bowl, table]:
		if x:
			x.queue_free()
	bowl = null
	table = null
	pouring = false
	paused = false
	over = false
	leaving = 0
	joy = 0
	_fingers = {}
	_rising = null
	stage.set_client(-1)
	sfx.music(false)


func set_pet(s: Squishy) -> void:
	if pet:
		pet.queue_free()
	pet = s
	_rising = null
	if s:
		s.position = Vector3(Stage.X.press, .3 + s.lift, 0)
		stage.add_child(s)
		s.soft.bounce(2.5)


static func plain(fill := {}, type := "pot", skin = null, clear := false) -> Dictionary:
	var f := {"base": "glossy", "color": "rose", "glitter": false, "beads": false}
	f.merge(fill, true)
	var s := {"type": type, "fill": f}
	if type != "pot":
		s.merge({"skin": {"color": skin, "clear": clear}, "strass": 0, "wax": false})
	return s


func home() -> void:
	clean()
	mode = "home"
	view = "home"
	stage.jump = true
	set_pet(Squishy.new(plain({}, "dum", "rose") if has("dum") else plain()))
	hud.home()


func _begin(m: String) -> void:
	clean()
	set_pet(null)
	mode = m
	view = "bowl"
	stock = []
	on_shelf = -1
	stage.jump = true
	new_bowl()
	if has("dum"):
		new_table()
	sfx.music(true)


func rush(number: int) -> void:
	_begin("rush")
	n = number
	queue = Rules.make_orders(n, rng)
	count = queue.size()
	total = Rules.RUSHES[n].time
	left = total
	done = 0
	cares = []
	active = []
	sel = 0
	hot = false
	folk = rng.randi_range(0, 5)
	while active.size() < 3 and queue:
		active.append(queue.pop_front())
	hud.workshop()


func casual() -> void:
	_begin("casual")
	hud.workshop()


func go(v: String) -> void:
	view = v
	hud.dock()


func order():
	return active[mini(sel, active.size() - 1)] if mode == "rush" and active else null


func new_bowl() -> void:
	if bowl:
		bowl.queue_free()
	bowl = Bowl.new()
	bowl.said.connect(sfx.play)
	bowl.kneaded.connect(func():
		sfx.play("good")
		hud.toast("Bien malaxé !", true, .8)
		hud.dock())
	stage.add_child(bowl)


func new_table() -> void:
	if table:
		table.queue_free()
	table = Table.new()
	table.said.connect(sfx.play)
	table.pleated.connect(func(i):
		sfx.play("pleat", pow(1.12, i))
		feel.tap(30, .7)
		hud.gauge())
	table.moved_on.connect(_table_moved)
	stage.add_child(table)


func _table_moved() -> void:
	if table.stage == "deco":
		if mode == "rush":
			table.fill.portions -= 1
			if table.fill.portions <= 0:
				stock.erase(table.fill)
		table.gem_tool = has("strass")
		sfx.play("good")
		hud.toast("Joli dumpling !", true, .8)
	hud.dock()


# ---- making and serving ----

func _slime() -> Dictionary:
	var f := bowl.fill.duplicate()
	f.mix = bowl.mix
	return f


func pot_it() -> void:
	var f := _slime()
	var s := Squishy.new({"type": "pot", "fill": f, "q": {"mix": f.mix}})
	if not serve(s):
		s.free()


func to_stock() -> void:
	if stock.size() > 5:
		hud.toast("La réserve est pleine")
		return
	var f := _slime()
	f.portions = 2
	stock.append(f)
	new_bowl()
	sfx.play("plop")
	hud.toast("En réserve : 2 portions" if mode == "rush" else "En réserve")
	go("table" if table.stage in ["fill", "skin"] else "bowl")


func serve(s: Squishy) -> bool:
	if mode == "rush":
		var hit := -1
		for i in range(active.size() - 1, -1, -1):
			if Rules.matches(s.spec, active[i]) and hit != sel:
				hit = i
		if hit < 0:
			sfx.play("no")
			hud.toast(Rules.faults(s.spec, active[sel])[0], false, 2.2)
			return false
		sel = hit
		hud.orders()
	if s.spec.type == "pot":
		new_bowl()
	else:
		table.take()
		new_table()
	to_press(s)
	return true


func to_press(s: Squishy, shelf := -1) -> void:
	set_pet(s)
	on_shelf = shelf
	if mode == "rush":
		stage.set_client(folk + done)
	go("press")
	sfx.play("plop")


func keep() -> void:
	var s := pet.spec.duplicate(true)
	s.erase("cracked")
	if save.shelf.size() >= 24:
		save.shelf.pop_front()
	save.shelf.append(s)
	on_shelf = save.shelf.size() - 1
	store()
	sfx.play("good")
	hud.toast("Sur l'étagère !", true, .9)
	hud.dock()


func _delivered() -> void:
	if leaving > 0:
		return
	leaving = 1.15
	joy = 1
	var c := Rules.care(pet.spec)
	cares.append(c)
	done += 1
	sfx.play("good")
	hud.served()
	hud.toast("Parfait !" if c >= Rules.PERFECT else "Super !" if c >= .75 else "Merci !", true, 1)


func _next_customer() -> void:
	active.remove_at(sel)
	if queue:
		active.append(queue.pop_front())
	sel = 0
	set_pet(null)
	stage.set_client(-1)
	if active.is_empty():
		_win()
		return
	hud.orders()
	var o: Dictionary = active[0]
	go("table" if o.type != "pot" and table and (table.stage == "deco" or stock.any(func(f): return Rules.fill_fits(f, o))) else "bowl")


func _win() -> void:
	over = true
	sfx.music(false)
	hud.orders()
	var st := Rules.rush_stars(cares, left, total)
	var first: bool = n == save.rush
	while save.stars.size() <= n:
		save.stars.append(0)
	save.stars[n] = maxi(int(save.stars[n]), st)
	var news := Rules.won_by(n + 1) if first else []
	if first:
		save.rush = n + 1
		for o in news:
			save.is_new.append(o.id)
	store()
	sfx.play("win")
	hud.win(st, news)


func _lose() -> void:
	over = true
	left = 0
	sfx.music(false)
	sfx.play("lose")
	hud.lose()


func pause(on: bool) -> void:
	if mode != "rush" or over or paused == on:
		return
	paused = on
	pouring = false
	sfx.music(not on, hot)
	hud.pause(on)


# ---- fingers ----

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed and not paused and not over:
		_down(e.index, e.position)


## Moves and releases are followed even when they pass over a panel.
func _input(e: InputEvent) -> void:
	if e is InputEventScreenDrag and _fingers.has(e.index):
		_drag(_fingers[e.index], e.position)
	elif e is InputEventScreenTouch and not e.pressed and _fingers.has(e.index):
		var f: Dictionary = _fingers[e.index]
		_fingers.erase(e.index)
		_up(f)


func _ray(at: Vector2) -> Array:
	return stage.ray(at, get_viewport().get_visible_rect().size)


func _down(index: int, at: Vector2) -> void:
	var f := {"at": at, "run": 0.0}
	_fingers[index] = f
	var r := _ray(at)
	if view == "bowl":
		var h := bowl.touch(r[0], r[1])
		if h:
			f.soft = bowl.soft
			f.on = bowl
			f.i = bowl.soft.press(h.position, h.normal, .4, .34)
			sfx.play("knead")
	elif view == "table":
		if table.stage == "fold":
			_fold(r)
		elif table.stage == "deco":
			var h := table.sq.touch(r[0], r[1])
			if h and table.gem_tool and table.sq.spec.strass.size() < 30:
				table.sq.add_gem(Shapes.dir_of(table.sq.kind, h.position))
				table.sq.soft.bounce(.7)
				sfx.play("gem")
				hud.dock()
			elif h:
				_grab(f, table.sq, h)
	elif pet:
		var h := pet.touch(r[0], r[1])
		if h:
			_grab(f, pet, h)
		else:
			f.turn = pet


func _fold(r: Array) -> void:
	table.fold_at(r[0] + r[1] * ((.2 - r[0].y) / r[1].y))


func _grab(f: Dictionary, s: Squishy, h: Dictionary) -> void:
	f.sq = s
	if s.wax_on:
		f.wax = h.position
		f.r = .25
		_crack(f, 0)
		return
	f.soft = s.soft
	f.on = s
	f.i = s.soft.press(h.position, h.normal, .5, .62)
	sfx.play("squish")
	if s.spec.fill.beads:
		sfx.play("crunch")
	feel.tap()
	if view == "home":
		_rising = null


func _crack(f: Dictionary, dt: float) -> void:
	f.r += dt * 1.5
	if f.sq.crack(f.wax, f.r) > 0:
		sfx.play("crack")
		feel.tap(40, 1)
		f.sq.soft.bounce(.5)
	if not f.sq.wax_on:
		f.erase("wax")
		if view == "press":
			hud.dock()


func _drag(f: Dictionary, at: Vector2) -> void:
	var by: Vector2 = at - f.at
	var d := by.length()
	f.at = at
	if paused or over:
		return
	var r := _ray(at)
	f.run += d
	if f.has("wax"):
		if is_instance_valid(f.sq):
			var h: Dictionary = f.sq.touch(r[0], r[1])
			if h:
				f.wax = h.position
	elif f.has("soft"):
		if not is_instance_valid(f.on):
			return
		var h: Dictionary = f.on.touch(r[0], r[1])
		if h:
			f.soft.move(f.i, h.position, h.normal)
		feel.slide(d)
		if view == "bowl" and f.on == bowl:
			bowl.knead(d / stage.px / 11)
			hud.gauge()
		if f.run > 65:
			f.run = 0
			if view == "bowl":
				sfx.play("knead")
			if (bowl.fill if view == "bowl" else f.sq.spec.fill).beads:
				sfx.play("crunch")
	elif view == "table" and table.stage == "roll":
		table.rolling(d / stage.px / 9)
		hud.gauge()
		if f.run > 70:
			f.run = 0
			sfx.play("knead")
	elif view == "table" and table.stage == "fold":
		_fold(r)
	elif f.has("turn") and is_instance_valid(f.turn):
		f.turn.spin += by.x * .012


func _up(f: Dictionary) -> void:
	if not f.has("soft") or not is_instance_valid(f.on):
		return
	var deep: float = f.soft.depth[f.i]
	f.soft.release(f.i)
	if f.has("sq"):
		sfx.play("unsquish")
	if view == "home":
		_rising = f.soft
		_rising_i = f.i
	if mode == "rush" and view == "press" and pet and f.on == pet and not pet.wax_on and deep > .15:
		_delivered()


# ---- time ----

func _process(dt: float) -> void:
	tick(minf(dt, .05))


func tick(dt: float) -> void:
	_now += dt
	if not paused and not over:
		if mode == "rush" and leaving <= 0:
			left -= dt
			if left < 20 and not hot:
				hot = true
				sfx.music(true, true)
			if left <= 0:
				_lose()
		if leaving > 0:
			leaving -= dt
			if leaving <= 0:
				_next_customer()
		if pouring and table and table.stage == "fill":
			table.pour(dt)
			hud.gauge()
			_drip += dt
			if _drip > .16:
				_drip = 0
				sfx.play("knead")
		for f in _fingers.values():
			if f.has("wax") and is_instance_valid(f.sq) and f.sq.wax_on:
				_crack(f, dt)
		if bowl:
			bowl.update(dt)
		if table:
			table.update(dt)
	if pet:
		pet.update(dt)
		if view == "home":
			_feel_pet(dt)
			if _fingers.is_empty() and fmod(_now, 4) < dt:
				pet.soft.bounce(1.3)
	joy = maxf(0, joy - dt)
	stage.animate_client(_now, joy)
	hud.tick()
	stage.visible = not hud.covered()
	if stage.visible:
		var s := get_viewport().get_visible_rect().size
		stage.frame("deco" if view == "table" and table.sq else view, s, hud.free_top(), hud.free_bottom(), dt)


## The squishy of the home screen is felt through the phone.
func _feel_pet(dt: float) -> void:
	for f in _fingers.values():
		if f.has("soft") and f.get("sq") == pet:
			feel.follow(pet.soft.depth[f.i], true, dt)
			return
	if _rising == pet.soft:
		feel.follow(_rising.depth[_rising_i], false, dt)
		if _rising.depth[_rising_i] < .02:
			_rising = null


# ---- the version number: a tap looks for a newer build and installs it ----

var _updating := false


## The build running now: a downloaded game pack's, else the APK's own.
static func running_build() -> int:
	var id := str(ProjectSettings.get_setting("application/config/version", ""))
	var n := id.get_slice(" ", 0).trim_prefix("b")
	return maxi(int(ProjectSettings.get_setting("squishy_factory/build", 0)), int(n) if n.is_valid_int() else 0)


## What a tap on the version does with the server's update.json: "offline", "same", "pack" (restart: the
## launch check installs it) or "apk" (the app itself changed: download it).
static func update_step(remote: Dictionary, have: int, shell: String) -> String:
	if remote.is_empty():
		return "offline"
	if int(remote.get("build", 0)) <= have:
		return "same"
	return "pack" if shell != "" and str(remote.get("shell", "")) == shell else "apk"


func update_tap() -> void:
	if _updating:
		return
	var base := str(ProjectSettings.get_setting("squishy_factory/update_url", ""))
	var fallback := str(ProjectSettings.get_setting("squishy_factory/update_fallback_url", ""))
	if OS.has_feature("store") or base == "":
		hud.toast("Pas de mise à jour pour cette version.")
		return
	_updating = true
	hud.toast("Recherche de mise à jour…")
	var remote := await _fetch_update(base)
	if remote.is_empty() and fallback != "" and fallback != base:
		remote = await _fetch_update(fallback)
	var build := int(remote.get("build", 0))
	match update_step(remote, running_build(), str(ProjectSettings.get_setting("squishy_factory/shell", ""))):
		"offline":
			hud.toast("Pas de connexion, réessaie plus tard.")
		"same":
			hud.toast("Tu as déjà la dernière version.", true)
		"pack":
			await _install_pack(build)
		"apk":
			if OS.has_feature("web"):
				await _install_pack(build)
			else:
				hud.toast("Ouvre le fichier téléchargé pour installer la version %d." % build, true, 5)
				OS.shell_open(str(remote._base) + str(remote.get("apk", "squishy-factory.apk")) + "?b=%d" % build)
	_updating = false


func _install_pack(build: int) -> void:
	hud.toast("Le jeu redémarre en version %d…" % build, true, 3)
	store()
	await get_tree().create_timer(.8).timeout
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()")
	else:
		OS.set_restart_on_exit(true)
		get_tree().quit()


## update.json from `base`, with `_base` added; {} on any failure. Same request as boot.gd.
func _fetch_update(base: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 6
	add_child(http)
	var d = null
	if http.request(base + "update.json?t=%d" % int(Time.get_unix_time_from_system())) == OK:
		var r: Array = await http.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			d = JSON.parse_string(r[3].get_string_from_utf8())
	http.queue_free()
	if not (d is Dictionary) or not d.has("build"):
		return {}
	d["_base"] = base
	return d
