class_name Game
extends Node3D
## The game: what is being made, the orders and the clock, the fingers. The screens are in hud.gd.

const SAVE := "user://squishy.json"
const SWAP := .36
const DIP := 1.5
const TRAYS := 3
const TURN := 12.0             # seconds the mixer takes (a quick hand: about 5)

var save := Rules.new_save()
var mode := "home"             # home, rush, casual
var view := "home"             # home, shop (waiting for an order), a station (Factory.SHOPS) or press (a customer)
var stage := Stage.new()
var sfx := Sfx.new()
var pics := Pics.new()
var hud: Hud
var feel := Feel.new()
var jobs: Array[Job] = []      # a tray for each order of `active`; in casual mode, TRAYS of them
var job: Job:                  # the chosen one, the only one on the belt
	get: return jobs[sel] if sel < jobs.size() else null
var bowl: Bowl:
	get: return job.bowl if job else null
	set(v): job.bowl = v
var table: Table:
	get: return job.table if job else null
	set(v): job.table = v
var mould: Mould:
	get: return job.mould if job else null
	set(v): job.mould = v
var pet: Squishy               # the squishy on the pedestal
var piece: Squishy:
	get: return job.piece if job else null
	set(v): job.piece = v
var deco := "strass"          # charms: what a touch sticks, or "" to squeeze
var pen := "ink"              # painting: the pen in hand
var me := Walker.new(Factory.ME)
var shop := Shop.new()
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
var hot := false
var joy := 0.0
var started := false           # the clock waits for the first order
var leaving := 0.0             # seconds until the served customer goes
# casual
var on_shelf := -1             # the shelf place of the squishy on the pedestal
var rng := RandomNumberGenerator.new()
var _now := 0.0
var _drip := 0.0
var _swap := 0.0               # changing sets: seconds left, SWAP to 0
var _swap_to := Callable()
var _ride := {}                # from one station to another: from, to, long, t
var _auto := -1.0              # seconds until the line moves on by itself
var _dip := -1.0               # the wax: seconds since the squishy went down
var _was_at := ""
var _high := .3               # how high the squishy on the plate is
var _built = null              # which stations the line was built with
var _fingers := {}             # touch index -> what it does
var save_path := SAVE


func _ready() -> void:
	rng.randomize()
	_load()
	add_child(stage)
	me.add_tray()
	me.speed = 8.0
	stage.floor_set.add_child(me)
	stage.floor_set.add_child(shop)
	shop.ordered.connect(_ordered)
	shop.entered.connect(func(): sfx.play("bell"))
	add_child(sfx)
	sfx.muted = save.mute
	feel.kind = save.feel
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
	for j in jobs:
		j.clear()
	jobs = []
	sel = 0
	started = false
	_ride = {}
	_auto = -1
	_swap = 0
	_swap_to = Callable()
	_dip = -1
	shop.open([], 0, true)
	shop.folk = []
	shop.casual = false
	pouring = false
	paused = false
	over = false
	leaving = 0
	joy = 0
	_fingers = {}
	stage.set_client(-1)
	sfx.music(false)


func set_pet(s: Squishy) -> void:
	if pet:
		pet.queue_free()
	pet = s
	if s:
		s.position = Vector3(stage.cart, .3 + s.lift, 0)
		stage.close.add_child(s)
		s.soft.bounce(2.5)


static func plain(fill := {}, type := "pot", skin = null, clear := false) -> Dictionary:
	var f := {"base": "glossy", "color": "rose", "glitter": false, "beads": false}
	f.merge(fill, true)
	var s := {"type": type, "fill": f}
	if type != "pot":
		s.merge({"skin": {"color": skin, "clear": clear}, "strass": 0, "charm": null, "wax": false})
		if type in Rules.FOAMS:
			f.merge({"base": "foam", "color": skin}, true)
	return s


func home() -> void:
	clean()
	mode = "home"
	view = "home"
	stage.show_floor(false)
	stage.foam = false
	stage.cart = stage.x_of("press")
	set_pet(Squishy.new(plain({}, "dum" if has("dum") else "cat" if has("cat") else "pot", "rose")))
	hud.home()


func _begin(m: String) -> void:
	clean()
	set_pet(null)
	mode = m
	stock = []
	on_shelf = -1
	deco = "strass"
	var open := Rules.open_shops(save.rush, m == "casual")
	if _built != open:
		_built = open
		stage.lay(open)
	me.position = Factory.COUNTER
	me.go([], 0)
	stage.cart = 0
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
	shop.open(queue, rng.randi_range(0, 5))
	_show_shop()
	hud.workshop()


func casual() -> void:
	_begin("casual")
	for i in TRAYS:
		_new_job()
	hud.workshop()
	_show_job()


## A customer reached the counter.
func _ordered(o) -> void:
	active.append(o)
	_new_job()
	started = true
	sfx.play("pleat")
	hud.orders()
	if view == "shop" and not _swap_to.is_valid():
		_change(_show_job)
	elif job.busy():
		hud.dock()


# ---- the line ----

func _show_shop() -> void:
	view = "shop"
	stage.show_floor(true)


## Changes sets behind a short blink of colour.
func _change(f: Callable) -> void:
	_swap = SWAP
	_swap_to = f


func _new_job() -> void:
	var j := Job.new()
	j.bowl = _make_bowl()
	j.at = first()
	jobs.append(j)


## Where a tray begins: the choice between slime and foam, once there is one.
func first() -> String:
	return "start" if stage.where.has("start") else "vats"


## Slime or foam: each has its own line.
func choose(foam: bool) -> void:
	if view != "start" or _ride or _swap > 0:
		return
	job.foam = foam
	sfx.play("tap")
	ride("moulds" if foam else "vats")


## Puts the chosen tray on the belt, where it was left.
func _show_job() -> void:
	view = job.at
	stage.foam = job.foam
	stage.cart = stage.x_of(view)
	stage.show_floor(false)
	if job.ready and view == "mixer":
		_auto = 1.0
	job.ready = false
	hud.orders()
	hud.dock()


## Takes another tray; this one stays as it is.
func pick(i: int) -> void:
	if _swap > 0 or _ride or leaving > 0 or _dip >= 0 or view == "shop" or i >= jobs.size() or (i == sel and view != "press"):
		return
	if view == "press" and mode == "rush":
		hud.toast("Fais d'abord presser ton client !")
		return
	pouring = false
	_fingers = {}
	_auto = -1
	bowl.stop_pouring()
	_change(func():
		if pet:
			set_pet(null)
			on_shelf = -1
		sel = i
		_show_job())


## Another tray one can work on, the ones a machine has finished first; -1 if there is none.
func free_tray() -> int:
	var best := -1
	for i in jobs.size():
		if i != sel and not jobs[i].busy() and (best < 0 or (jobs[i].ready and not jobs[best].ready)):
			best = i
	return best


## The next customer, or the shop while nobody has ordered.
func _next_order() -> void:
	if mode == "rush" and active.is_empty():
		_change(func():
			_show_shop()
			hud.dock())
	else:
		_change(_show_job)


## Why one cannot work there now, or "".
func refusal(id: String) -> String:
	if job.busy():
		return "La machine tourne encore. Prends un autre plateau !"
	if piece and id not in ["paint", "charms", "wax"]:
		return "Ton plateau est pris par ton squishy."
	if mould and piece == null and id != "moulds" and (mould.stage == "pull" or mould.amount > .02):
		return "Finis d'abord ton moulage, ou jette-le."
	match id:
		"start":
			if not job.blank():
				return "Jette d'abord ce que tu as commencé."
		"colors":
			if bowl.fill.base == null or bowl.need == "base":
				return "Remplis d'abord le bol de slime."
		"mixer":
			if not bowl.ready_to_knead():
				return "Il faut du slime et une couleur."
		"glitter":
			if not bowl.usable():
				return "Mélange d'abord ton slime."
		"dumplings":
			if fillings().is_empty() and (table == null or table.fill == null):
				return "Il faut du slime bien mélangé."
		"charms", "wax":
			if piece == null:
				return "Il faut un squishy démoulé ou plissé."
		"paint":
			if piece == null or piece.paint == null:
				return "Il faut un squishy en mousse, démoulé."
			if piece.spec.wax:
				return "On ne peint pas sur la cire."
	return ""


## A tap on a station of the line.
func send(id: String) -> void:
	if id == view or leaving > 0 or _dip >= 0:
		return
	var no := refusal(id)
	if no:
		sfx.play("no")
		hud.toast(no)
		return
	ride(id)


## The belt carries everything to another station.
func ride(id: String) -> void:
	pouring = false
	_fingers = {}
	_auto = -1
	if bowl:
		bowl.stop_pouring()
	var from := stage.cart
	if job:
		if id == "start":
			job.foam = false
		stage.foam = job.foam
	var to := stage.x_of(id)
	_ride = {"from": from, "to": to, "long": .75 + absf(to - from) / Factory.STEP * .12, "t": 0.0}
	_was_at = view
	view = id
	if id in stage.where and id != "press" and job:
		job.at = id
	if id == "dumplings" and table == null:
		new_table()
	if id == "moulds" and mould == null:
		new_mould()
	sfx.play("belt")
	hud.orders()
	hud.dock()


func _ride_on(dt: float) -> void:
	_ride.t += dt
	var u := minf(1, _ride.t / _ride.long)
	stage.cart = lerpf(_ride.from, _ride.to, u * u * (3 - 2 * u))
	if u < 1:
		return
	_ride = {}
	hud.dock()


## The station after this one, for what is being made; "press" is the customer.
func after() -> String:
	var way := []
	match view:
		"vats": way = ["colors"]
		"colors": way = ["mixer"]
		"mixer": way = ["glitter", "dumplings"]
		"glitter": way = ["dumplings"]
		"moulds": way = ["paint"]
		"paint", "dumplings": way = ["charms", "wax"]
		"charms": way = ["wax"]
	for id in way:
		if stage.where.has(id):
			return id
	return "press"


## What this station does is done.
func finished() -> bool:
	match view:
		"vats": return bowl.fill.base != null and bowl.need == ""
		"colors": return bowl.fill.color != null and bowl.need == ""
		"mixer": return bowl.mixed()
		"glitter": return bowl.spread >= 1 or not (bowl.fill.glitter or bowl.fill.beads)
		"paint": return piece != null and piece.spec.paint.size() >= Paint.NEED
		"moulds", "dumplings", "charms", "wax": return piece != null and _dip < 0
	return false


func advance() -> void:
	_auto = -1
	if _ride or not finished():
		return
	var id := after()
	if id == "press":
		_serve_tray()
	else:
		ride(id)


## Kind of view the camera takes.
func place() -> String:
	match view:
		"vats", "colors", "mixer", "glitter": return "bowl"
		"dumplings": return "deco" if piece else "table"
		"moulds": return "deco" if piece else "mould"
		"charms", "paint": return "deco"
	return view


func order():
	return active[mini(sel, active.size() - 1)] if mode == "rush" and active else null


func new_bowl() -> void:
	bowl.queue_free()
	bowl = _make_bowl()


func _make_bowl() -> Bowl:
	var b := Bowl.new()
	b.visible = false
	b.said.connect(sfx.play)
	b.kneaded.connect(func():
		sfx.play("good")
		hud.toast("Bien mélangé !", true, .8)
		_auto = 1.1
		hud.dock())
	stage.close.add_child(b)
	return b


## The mixer works alone from now on: time for another tray.
func start_mixer() -> void:
	job.turning = 0
	bowl.stop_pouring()
	_fingers = {}
	sfx.play("pour")
	hud.orders()
	hud.dock()


func other() -> void:
	var i := free_tray()
	if i >= 0:
		pick(i)


## A machine has finished with a tray.
func _machine_done(j: Job) -> void:
	sfx.play("bell")
	if j == job and view == j.at:
		if view == "mixer":
			_auto = 1.0
	else:
		j.ready = true
		hud.toast("Un plateau est prêt !", true)
	hud.orders()
	hud.dock()


## The finger let go of the tap: right on the green line is a perfect score.
func stopped() -> void:
	var amount: float = mould.amount if view == "moulds" else table.amount
	if absf(amount - Rules.FILL) <= Rules.FILL_BEST:
		sfx.play("good")
		feel.tap(60, .9)
		hud.toast("Score parfait !", true)


func new_table() -> void:
	table = Table.new()
	table.said.connect(sfx.play)
	table.pleated.connect(func(i):
		sfx.play("pleat", pow(1.12, i))
		feel.tap(30, .7)
		hud.gauge())
	table.moved_on.connect(_table_moved)
	table.position.x = stage.where.get("dumplings", 0)
	table.scale = Vector3.ONE * .001
	stage.close.add_child(table)


func new_mould(type := "cat") -> void:
	mould = Mould.new(type)
	var j := job
	mould.position.x = stage.where.get("moulds", 0)
	mould.scale = Vector3.ONE * .001
	mould.said.connect(sfx.play)
	mould.moved_on.connect(func():
		if j.mould.stage == "pull":
			_machine_done(j)
		else:
			hud.orders()
			hud.dock())
	mould.out.connect(func(spec):
		var s := Squishy.new(spec)
		_hold(s)
		s.soft.bounce(-3.5)
		mould.queue_free()
		mould = null
		feel.tap(60, 1)
		hud.toast("Et hop, démoulé !", true, .8)
		_auto = 1.0
		hud.dock())
	stage.close.add_child(mould)


func _table_moved() -> void:
	if table.stage == "deco":
		if mode == "rush":
			table.fill.portions -= 1
			if table.fill.portions <= 0:
				stock.erase(table.fill)
		_hold(table.take())
		table.queue_free()
		table = null
		sfx.play("good")
		hud.toast("Joli dumpling !", true, .8)
		_auto = 1.0
	hud.dock()


## The dumpling on the tray.
func _hold(s: Squishy) -> void:
	if piece:
		piece.queue_free()
	piece = s
	if s:
		stage.close.add_child(s)
		_high = .3


## What rides on the belt, and what waits at its station.
func _set_out(dt: float) -> void:
	var moving := not _ride.is_empty()
	var at_bowl := func(v: String): return v in ["vats", "colors", "mixer", "glitter"]
	var show_bowl: bool = piece == null and pet == null and (at_bowl.call(view) or (moving and at_bowl.call(_was_at)))
	for j in jobs:
		if j != job:
			for x in j.things():
				x.visible = false
	if bowl:
		bowl.position.x = stage.cart
		bowl.visible = show_bowl
	stage.set_out(show_bowl, pet != null or (piece != null and view != "wax"), view == "wax", dt)
	for x in [[table, view == "dumplings"], [mould, view == "moulds"]]:
		if x[0]:
			var k := move_toward(x[0].scale.x, 1.0 if x[1] and piece == null else .001, dt * 5)
			x[0].scale = Vector3.ONE * k
			x[0].visible = k > .01
	if piece:
		piece.visible = true
		piece.position.x = stage.cart
		var y := .3
		if view == "wax":
			var u := clampf(_dip / DIP, 0, 1)
			y = lerpf(1.55, -1.1, smoothstep(0.0, .38, u) * smoothstep(1.0, .62, u))
		_high = y if _dip >= 0 else lerpf(_high, y, 1 - exp(-dt * 7))
		piece.position.y = piece.lift + _high
	if pet:
		pet.position.x = stage.cart


func throw_away() -> void:
	sfx.play("plop")
	if piece:
		_hold(null)
	elif view == "dumplings":
		table.queue_free()
		table = null
	elif view == "moulds":
		mould.queue_free()
		mould = null
	else:
		new_bowl()
	if view == first():
		hud.dock()
	else:
		ride(first())


## Down into the wax and up again.
func dip() -> void:
	if _dip >= 0 or piece == null:
		return
	if piece.spec.wax:
		piece.remove_wax()
		sfx.play("tap")
	else:
		_dip = 0
		sfx.play("pour")
	hud.dock()


# ---- making and serving ----

func _slime() -> Dictionary:
	var f := bowl.fill.duplicate()
	f.mix = bowl.mix
	f.kept = bowl.kept
	return f


## Fillings at hand: the slime on the tray, then the reserve.
func fillings() -> Array:
	return ([_slime()] if bowl.usable() and piece == null else []) + stock


## Fills the dumpling with one of them; the slime on the tray goes to the reserve first.
func use_filling(i: int) -> void:
	if bowl.usable():
		if i > 0:
			i -= 1
		else:
			if stock.size() > 5:
				stock.pop_front()
			var f := _slime()
			f.portions = 2
			stock.append(f)
			new_bowl()
			i = stock.size() - 1
	sfx.play("tap")
	table.set_fill(stock[i])


func _serve_tray() -> bool:
	if piece:
		if not serve(piece):
			return false
		return true
	var f := _slime()
	var s := Squishy.new({"type": "pot", "fill": f, "q": {"mix": f.mix, "kept": f.kept}})
	if not serve(s):
		s.free()
		return false
	return true


func serve(s: Squishy) -> bool:
	if mode == "rush":
		if active.is_empty():
			hud.toast("Personne n'a encore commandé.")
			return false
		var hit := -1
		for i in range(active.size() - 1, -1, -1):
			if Rules.matches(s.spec, active[i]) and hit != sel:
				hit = i
		if hit < 0:
			sfx.play("no")
			hud.toast(Rules.faults(s.spec, active[mini(sel, active.size() - 1)])[0], false, 2.2)
			return false
		var mine := jobs[sel]   # it was for someone else: the two trays change customers
		jobs[sel] = jobs[hit]
		jobs[hit] = mine
		sel = hit
		hud.orders()
	if s == piece:
		stage.close.remove_child(piece)
		piece = null
	else:
		new_bowl()
	_bring(s)
	return true


## The squishy rides to its customer.
func _bring(s: Squishy) -> void:
	set_pet(s)
	on_shelf = -1
	job.at = first()
	stage.set_client(shop.who(active[sel]).get("look", 0) if mode == "rush" else -1)
	ride("press")


## One from the shelf, straight on the pedestal.
func take_out(s: Squishy, shelf: int) -> void:
	_ride = {}
	_auto = -1
	view = "press"
	stage.foam = s.spec.type in Rules.FOAMS
	stage.cart = stage.x_of("press")
	stage.jump = true
	set_pet(s)
	on_shelf = shelf
	hud.dock()


## Casual: put it away and make another.
func again() -> void:
	set_pet(null)
	on_shelf = -1
	if job.at == first():
		ride(first())
	else:   # one from the shelf was out: back to what was being made
		_change(_show_job)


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
	shop.served(active[sel])
	active.remove_at(sel)
	job.clear()
	jobs.remove_at(sel)
	sel = jobs.size()
	sel = maxi(0, free_tray())
	set_pet(null)
	stage.set_client(-1)
	if done >= count:
		_win()
		return
	hud.orders()
	_next_order()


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
	_fingers = {}
	if bowl:
		bowl.stop_pouring()
	sfx.music(not on, hot)
	hud.pause(on)


# ---- fingers ----

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed and not paused and not over and _swap <= 0 and _ride.is_empty():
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
	if view == "shop":
		return
	if view == "start":
		choose(at.x < get_viewport().get_visible_rect().size.x / 2)
		return
	if place() == "bowl" and bowl.need:
		f.pour = true
		_drip = 0
		sfx.play("pour")
		bowl.pour_at(r[0], r[1])
	elif place() == "bowl" and job.turning < 0:
		var h := bowl.touch(r[0], r[1])
		if h:
			f.soft = bowl.soft
			f.on = bowl
			f.p = h.position
			f.i = bowl.soft.press(h.position, h.normal, .36, .26)
			feel.start(f.soft, f.i)
			sfx.play("knead")
	elif place() == "mould":
		var h := Shapes.hit(mould.type, r[0] - mould._foam.global_position, r[1])
		if h and mould.stage == "pull":
			f.pull = true
			sfx.play("squish")
			feel.tap()
	elif place() == "table":
		if table.stage == "fold":
			_fold(r)
	elif piece and view == "paint":
		var h := piece.touch(r[0], r[1])
		if h and h.position.z > .1:
			f.draw = true
			piece.paint.start(pen, Vector2(h.position.x, h.position.y))
	elif piece and view != "press":
		var h := piece.touch(r[0], r[1])
		if h and view == "charms" and deco and piece.spec.strass.size() < 30 and not piece.wax_on:
			var d := Shapes.dir_of(piece.kind, h.position)
			if deco == "strass":
				piece.add_gem(d)
			else:
				piece.set_charm(deco, d)
			piece.soft.bounce(.7)
			sfx.play("gem")
			hud.dock()
		elif h and not piece.wax_on:
			_grab(f, piece, h)
		elif not h:
			f.turn = piece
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
	feel.start(f.soft, f.i)
	sfx.play("squish")
	if s.spec.fill.beads:
		sfx.play("crunch")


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
	if f.has("draw"):
		var h: Dictionary = piece.touch(r[0], r[1]) if piece else {}
		if h and h.position.z > .1:
			piece.paint.go(Vector2(h.position.x, h.position.y))
			feel.slide(d)
	elif f.has("pour"):
		if bowl.need:
			bowl.pour_at(r[0], r[1])
	elif f.has("wax"):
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
		if f.on == bowl:
			if h and not bowl.pouring():
				var full := bowl.spread >= 1
				bowl.knead(f.p, h.position)
				hud.gauge()
				if bowl.spread >= 1 and not full:
					sfx.play("good")
					hud.dock()
			if h:
				f.p = h.position
		if f.run > 65:
			f.run = 0
			if f.on == bowl:
				sfx.play("knead")
			if (bowl.fill if f.on == bowl else f.sq.spec.fill).beads:
				sfx.play("crunch")
	elif f.has("pull"):
		if mould and mould.stage == "pull":
			feel.slide(d)
			mould.pull(d / stage.px)
			hud.gauge()
			if f.run > 45:
				f.run = 0
				sfx.play("knead")
	elif place() == "table" and table.stage == "roll":
		table.rolling(d / stage.px / 9)
		hud.gauge()
		if f.run > 70:
			f.run = 0
			sfx.play("knead")
	elif place() == "table" and table.stage == "fold":
		_fold(r)
	elif f.has("turn") and is_instance_valid(f.turn):
		f.turn.spin += by.x * .012


func _up(f: Dictionary) -> void:
	if f.has("draw"):
		sfx.play("gem")
		hud.dock()
	if f.has("pour") and bowl:
		bowl.stop_pouring()
	if not f.has("soft") or not is_instance_valid(f.on):
		return
	var deep: float = f.soft.depth[f.i]
	if f.on == bowl and deep > .1:
		f.soft.stretch(f.i, .3)   # it sticks to the finger
	else:
		f.soft.release(f.i)
	if f.has("sq"):
		sfx.play("unsquish")
	if mode == "rush" and view == "press" and pet and f.on == pet and not pet.wax_on and deep > .05:
		_delivered()


# ---- time ----

func _process(dt: float) -> void:
	tick(minf(dt, .05))


func tick(dt: float) -> void:
	_now += dt
	if not paused and not over:
		if mode == "rush" and leaving <= 0 and started:
			left -= dt
			if left < 20 and not hot:
				hot = true
				sfx.music(true, true)
			if left <= 0:
				_lose()
	if _swap > 0 and not paused:
		_swap -= dt
		if _swap <= SWAP / 2 and _swap_to.is_valid():
			var f := _swap_to
			_swap_to = Callable()
			f.call()
	if not paused and not over:
		if _ride:
			_ride_on(dt)
		elif _auto >= 0 and _fingers.is_empty():
			_auto -= dt
			if _auto < 0:
				advance()
		if leaving > 0:
			leaving -= dt
			if leaving <= 0:
				_next_customer()
		var into = mould if view == "moulds" else table
		if pouring and into and into.stage == "fill":
			into.pour(dt)
			hud.gauge()
			_drip += dt
			if _drip > .16:
				_drip = 0
				sfx.play("knead")
		for f in _fingers.values():
			if f.has("wax") and is_instance_valid(f.sq) and f.sq.wax_on:
				_crack(f, dt)
		if bowl:
			var was := bowl.pouring()
			bowl.update(dt)
			if was and not bowl.pouring():
				_auto = .7
				hud.dock()
				feel.tap(60, 1)
			elif bowl.open and place() == "bowl":
				hud.gauge()
				feel.hum()
				_drip += dt
				if _drip > .8:
					_drip = 0
					sfx.play("pour")
		for j in jobs:
			if j.turning >= 0:
				j.turning += dt
				if j == job and view == "mixer":
					bowl.machine(dt)
					hud.gauge()
				if j.turning >= TURN:
					j.turning = -1
					j.bowl.machine_mixed()
					_machine_done(j)
			if j.mould and j != job:
				j.mould.update(dt, false)
		if table:
			table.update(dt)
		if mould:
			mould.update(dt, pouring and view == "moulds")
			if view == "moulds" and mould.stage == "heat":
				hud.gauge()
		if piece:
			piece.update(dt)
			if _dip >= 0:
				_dip += dt
				if _dip > DIP / 2 and not piece.spec.wax:
					piece.add_wax()
				if _dip > DIP:
					_dip = -1
					piece.soft.bounce(1.5)
					sfx.play("good")
					if piece.spec.wax:
						_auto = .9
					hud.dock()
		if mode in ["rush", "casual"]:
			shop.update(dt)
		me.update(dt)
	_set_out(dt)
	if view == "shop":
		var reading := not shop.reader().is_empty()
		stage.factory.animate(dt, reading)
		if reading and fmod(_now, .62) < dt and mode == "rush":
			sfx.play("page")
	feel.update(dt)
	if pet:
		pet.update(dt)
		if view == "home":
			if _fingers.is_empty() and fmod(_now, 4) < dt:
				pet.soft.bounce(1.3)
	_feel_touch(dt)
	joy = maxf(0, joy - dt)
	stage.animate_client(_now, joy)
	hud.tick()
	hud.blink(1 - absf(_swap - SWAP / 2) / (SWAP / 2) if _swap > 0 else 0.0)
	stage.visible = not hud.covered()
	if stage.visible:
		var s := get_viewport().get_visible_rect().size
		stage.frame(place(), s, hud.free_top(), hud.free_bottom(), dt, sin(PI * minf(1, _ride.t / _ride.long)) if _ride else 0.0)


## The slime or the squishy under a finger is felt while it gives way, never while it takes its shape again.
func _feel_touch(dt: float) -> void:
	for f in _fingers.values():
		if f.has("soft") and is_instance_valid(f.on):
			feel.follow(f.soft, f.i, dt)
			return
	feel.stop()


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
