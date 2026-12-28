class_name Game
extends Node3D
## The game: what is being made, the orders and the clock, the fingers. The screens are in hud.gd.

const SAVE := "user://squishy.json"
const SWAP := .36
const DIP := 1.5
const TURN := 12.0             # seconds the mixer takes (a quick hand: about 5)

var save := Rules.new_save()
var mode := "home"             # home, rush, casual
var view := "home"             # home, floor (the factory), a workshop (Factory.SHOPS) or press (a customer)
var stage := Stage.new()
var sfx := Sfx.new()
var pics := Pics.new()
var hud: Hud
var feel := Feel.new()
var bowl: Bowl
var table: Table
var parked: Bowl               # the bowl left in the mixer
var turning := 0.0             # and for how long it has been
var mould: Mould
var pet: Squishy               # the squishy on the pedestal
var piece: Squishy             # the squishy on the tray, out of its mould or pleated shut
var deco := "strass"          # charms: what a touch sticks, or "" to squeeze
var me := Walker.new(Factory.ME)
var shop := Shop.new()
var push := Vector2.ZERO       # floor: the joystick, up to 1 long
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
var _refused := ""             # the workshop that just said no, until one steps away
var _dip := -1.0               # the wax: seconds since the squishy went down
var _built = null              # which workshops the factory was drawn with
var _fingers := {}             # touch index -> what it does
var _rising: Soft              # home: the squishy still rising back
var _rising_i := 0
var _felt: Soft               # the bowl: the slime falling back
var _felt_i := 0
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
	feel.channel = save.buzz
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
	for x in [bowl, parked, table, mould, piece]:
		if x:
			x.queue_free()
	bowl = null
	parked = null
	table = null
	mould = null
	piece = null
	push = Vector2.ZERO
	started = false
	_refused = ""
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
	stage.dress("")
	stage.show_floor(false)
	set_pet(Squishy.new(plain({}, "dum" if has("dum") else "cat" if has("cat") else "pot", "rose")))
	hud.home()


func _begin(m: String) -> void:
	clean()
	set_pet(null)
	mode = m
	stock = []
	on_shelf = -1
	deco = "strass"
	new_bowl()
	if has("dum"):
		new_table()
	if has("cat"):
		new_mould()
	var open := Rules.open_shops(save.rush, m == "casual")
	if _built != open:
		_built = open
		stage.factory.build(open, Rules.shop_labels())
	me.position = Factory.COUNTER + Vector3(0, 0, -1.6)
	me.go([], 0)
	_refused = ""
	_show_floor()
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
	hud.workshop()


func casual() -> void:
	_begin("casual")
	shop.open([], rng.randi_range(0, 5), true)
	hud.workshop()


## A customer reached the counter.
func _ordered(o) -> void:
	active.append(o)
	started = true
	sfx.play("pleat")
	hud.orders()
	if view == "floor":
		hud.dock()


# ---- the factory floor ----

func _show_floor() -> void:
	view = "floor"
	push = Vector2.ZERO
	stage.show_floor(true)
	_load_tray()


## Changes sets behind a short blink of colour.
func _change(f: Callable) -> void:
	_swap = SWAP
	_swap_to = f


## What the character carries: the dumpling, or the bowl.
func _load_tray() -> void:
	var o: Node3D
	if piece:
		o = Squishy.new(piece.spec.duplicate(true))
		o.scale *= .42
		o.position.y = o.lift * .42
	elif bowl.fill.base:
		o = Node3D.new()
		o.add_child(Looks.node(Stage._cylinder(.5, .34, .34, 32), Looks.plain(Color("f3e8f0"), .3), Vector3(0, .17, 0), true))
		var s := Looks.node(Looks.sphere(.44), Looks.plain(bowl.now_color(), .15), Vector3(0, .3, 0))
		s.scale.y = .5
		o.add_child(s)
	me.carry(o)


## Why one cannot work there now, or "".
func refusal(id: String) -> String:
	if id != "counter" and not _built.has(id):
		var l := Rules.shop_labels()
		return "Cet atelier s'ouvre en finissant le %s." % l[id].to_lower() if l.has(id) else "Cet atelier ouvre bientôt."
	if id in ["vats", "colors", "mixer", "glitter"] and piece:
		return "Ton plateau est pris par ton squishy."
	match id:
		"colors", "glitter":
			if bowl.fill.base == null:
				return "Va d'abord chercher du slime."
			if bowl.need == "base":
				return "Finis d'abord de remplir le bol."
		"mixer":
			if parked and bowl.fill.base == null and turning < TURN:
				return "Le mixeur tourne encore."
			if not bowl.ready_to_knead() and not (parked and bowl.fill.base == null):
				return "Il faut du slime et une couleur."
		"charms", "wax":
			if piece == null:
				return "Il faut un squishy sur ton plateau."
		"counter":
			if piece == null and not bowl.usable():
				return "Il n'y a rien à servir sur ton plateau."
			if mode == "rush" and active.is_empty():
				return "Personne n'a encore commandé."
	return ""


## The joystick moves the character; heading into a workshop from its mat enters it.
func walk(dt: float) -> void:
	var by := push if push else Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if by.length() < .15 or _swap > 0:
		return
	var to := Vector3(by.x, 0, by.y)
	me.drive(to, dt)
	var id := Factory.entered(me.position, to.normalized())
	if id != _refused:
		_refused = ""
	if id and _refused == "":
		go_in(id)


## Into a workshop from the hall, or to the counter to serve.
func go_in(id: String) -> void:
	var no := refusal(id)
	if no:
		_refused = id
		sfx.play("no")
		hud.toast(no)
		return
	if id == "counter":
		if not _serve_tray():
			_refused = id
		return
	sfx.play("tap")
	if id == "mixer" and parked and turning >= TURN and bowl.fill.base == null:
		unpark()
	stage.near = id
	_change(func():
		stage.show_floor(false)
		enter(id))


func enter(id: String) -> void:
	view = id
	stage.dress(id)
	stage.jump = true
	hud.dock()


## Back to the factory floor.
func leave() -> void:
	pouring = false
	_fingers = {}
	bowl.stop_pouring()
	_change(func():
		_show_floor()
		hud.dock())


## The place of the close view a workshop uses.
func place() -> String:
	match view:
		"vats", "colors", "mixer", "glitter": return "bowl"
		"dumplings": return "deco" if piece else "table"
		"moulds": return "deco" if piece else "mould"
		"charms": return "deco"
	return view


## The workshop the chosen order needs next (casual: the usual way).
func next_shop() -> String:
	var o = order()
	if mode == "rush" and o == null:
		return ""
	if piece:
		if o == null or o.type != piece.spec.type:
			return "counter"
		if o.strass and piece.spec.strass.size() < Rules.STRASS_MIN:
			return "charms"
		if o.charm and (piece.spec.charm == null or piece.spec.charm.kind != o.charm):
			return "charms"
		return "wax" if o.wax and not piece.spec.wax else "counter"
	if o and o.type in Rules.FOAMS:
		return "" if view == "floor" and mould.stage == "heat" and mould.type == o.type else "moulds"
	if o and o.type != "pot" and (table.amount > .02 or table.stage == "fold" or fillings().any(func(f): return Rules.fill_fits(f, o))):
		return "dumplings"
	var f := bowl.fill
	if parked and f.base == null and (o == null or (parked.fill.base == o.fill.base and parked.fill.color == o.fill.color)):
		return "mixer" if turning >= TURN else ""
	if f.base == null or bowl.need == "base" or (o and f.base != o.fill.base):
		return "vats"
	if f.color == null or bowl.need or (o and o.fill.color != null and f.color != o.fill.color):
		return "colors"
	if not bowl.mixed():
		return "mixer"
	if (o and (f.glitter != o.fill.glitter or f.beads != o.fill.beads)) or ((f.glitter or f.beads) and bowl.spread < 1):
		return "glitter"
	return "counter"


func order():
	return active[mini(sel, active.size() - 1)] if mode == "rush" and active else null


func new_bowl() -> void:
	if bowl:
		bowl.queue_free()
	bowl = Bowl.new()
	bowl.said.connect(sfx.play)
	bowl.kneaded.connect(func():
		sfx.play("good")
		hud.toast("Bien mélangé !", true, .8)
		hud.dock())
	stage.close.add_child(bowl)


## Leaves the bowl in the mixer, which works alone; takes the one that was done.
func park() -> void:
	if parked and turning < TURN:
		return
	var was := parked
	parked = bowl
	turning = 0
	parked.visible = false
	bowl = null
	if was:
		bowl = was
		bowl.visible = true
	else:
		new_bowl()
		if active.size() > 1:   # meanwhile, someone else's order
			sel = (sel + 1) % active.size()
			hud.orders()
	sfx.play("pour")
	hud.toast("Le mixeur s'en occupe !", true, 1.2)
	if was:
		hud.dock()
	else:
		leave()


func unpark() -> void:
	bowl.queue_free()
	bowl = parked
	bowl.visible = true
	parked = null


## What works alone now: {workshop: how far, 0 to 1}.
func alone() -> Dictionary:
	var d := {}
	if parked:
		d.mixer = minf(1, turning / TURN)
	if mould and mould.stage in ["heat", "pull"]:
		d.moulds = minf(1, mould.heat / Mould.HEAT)
	return d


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
	stage.close.add_child(table)


func new_mould(type := "cat") -> void:
	if mould:
		mould.queue_free()
	mould = Mould.new(type)
	mould.said.connect(sfx.play)
	mould.moved_on.connect(func():
		if mould.stage == "pull" and view != "moulds":
			sfx.play("bell")
			hud.toast("La mousse est cuite !", true)
		hud.dock())
	mould.out.connect(func(spec):
		var s := Squishy.new(spec)
		_hold(s)
		s.soft.bounce(-3.5)
		new_mould(spec.type)
		feel.tap(60, 1)
		hud.toast("Et hop, démoulé !", true, .8)
		hud.dock())
	stage.close.add_child(mould)


func _table_moved() -> void:
	if table.stage == "deco":
		if mode == "rush":
			table.fill.portions -= 1
			if table.fill.portions <= 0:
				stock.erase(table.fill)
		_hold(table.take())
		new_table()
		sfx.play("good")
		hud.toast("Joli dumpling !", true, .8)
	hud.dock()


## The dumpling on the tray.
func _hold(s: Squishy) -> void:
	if piece:
		piece.queue_free()
	piece = s
	if s:
		stage.close.add_child(s)
		_put_piece()
		stage.jump = true


func _put_piece() -> void:
	if view == "wax":
		var u := clampf(_dip / DIP, 0, 1)
		piece.position = Vector3(Stage.X.wax, piece.lift + lerpf(1.55, -1.1, smoothstep(0.0, .38, u) * smoothstep(1.0, .62, u)), 0)
	else:
		piece.position = Vector3(Stage.X.deco, .3 + piece.lift, 0)


func throw_away() -> void:
	sfx.play("plop")
	if piece:
		_hold(null)
	elif view == "dumplings":
		new_table()
	elif view == "moulds":
		new_mould(mould.type)
	else:
		new_bowl()
	if view == "floor":
		_load_tray()
	elif view in ["charms", "wax", "colors", "mixer", "glitter"]:
		leave()
	hud.dock()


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
		var hit := -1
		for i in range(active.size() - 1, -1, -1):
			if Rules.matches(s.spec, active[i]) and hit != sel:
				hit = i
		if hit < 0:
			sfx.play("no")
			hud.toast(Rules.faults(s.spec, active[mini(sel, active.size() - 1)])[0], false, 2.2)
			return false
		sel = hit
		hud.orders()
	if s == piece:
		stage.close.remove_child(piece)
		piece = null
	else:
		new_bowl()
	_change(func(): to_press(s))
	return true


func to_press(s: Squishy, shelf := -1) -> void:
	set_pet(s)
	on_shelf = shelf
	view = "press"
	stage.show_floor(false)
	stage.dress("")
	stage.set_client(shop.who(active[sel]).get("look", 0) if mode == "rush" else -1)
	hud.dock()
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
	shop.served(active[sel])
	active.remove_at(sel)
	sel = 0
	_change(func():
		set_pet(null)
		stage.set_client(-1)
		_show_floor()
		if done >= count:
			_win()
			return
		hud.orders()
		hud.dock())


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
	push = Vector2.ZERO
	_fingers = {}
	if bowl:
		bowl.stop_pouring()
	hud.hold_stick()
	sfx.music(not on, hot)
	hud.pause(on)


# ---- fingers ----

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed and not paused and not over and _swap <= 0:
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
	if view == "floor":
		f.stick = at
		hud.hold_stick(at)
	elif place() == "bowl" and bowl.need:
		f.pour = true
		_drip = 0
		sfx.play("pour")
		bowl.pour_at(r[0], r[1])
	elif place() == "bowl":
		var h := bowl.touch(r[0], r[1])
		if h:
			f.soft = bowl.soft
			f.on = bowl
			f.p = h.position
			f.i = bowl.soft.press(h.position, h.normal, .36, .26)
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
	if f.has("stick"):
		push = ((at - f.stick) / Hud.STICK).limit_length()
		return
	var r := _ray(at)
	f.run += d
	if f.has("pour"):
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
		feel.slide(d)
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
	if f.has("pour") and bowl:
		bowl.stop_pouring()
	if f.has("stick"):
		push = Vector2.ZERO
		hud.hold_stick()
	if not f.has("soft") or not is_instance_valid(f.on):
		return
	var deep: float = f.soft.depth[f.i]
	if f.on == bowl and deep > .1:
		f.soft.stretch(f.i, .3)   # it sticks to the finger
		_felt = bowl.soft
		_felt_i = f.i
	else:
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
				hud.dock()
				feel.tap(60, 1)
			elif bowl.open and place() == "bowl":
				hud.gauge()
				feel.hum(dt)
				_drip += dt
				if _drip > .8:
					_drip = 0
					sfx.play("pour")
			if place() == "bowl" and bowl.need == "":
				_feel_bowl(dt)
		if parked and turning < TURN:
			turning += dt
			if turning >= TURN:
				parked.machine_mixed()
				sfx.play("bell")
				hud.toast("Le mixeur a fini !", true)
				hud.dock()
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
					hud.dock()
			_put_piece()
		if mode in ["rush", "casual"]:
			shop.update(dt)
		if view == "floor":
			var was := me.position
			walk(dt)
			me.update(dt)
			if me.position != was and fmod(_now, .24) < dt:
				sfx.play("step", randf_range(.9, 1.15))
	if view == "floor":
		stage.follow = me.position
		stage.factory.animate(dt, "" if mode != "rush" else next_shop(), not shop.reader().is_empty())
		if shop.reader() and fmod(_now, .62) < dt and mode == "rush":
			sfx.play("page")
	if pet:
		pet.update(dt)
		if view == "home":
			_feel_pet(dt)
			if _fingers.is_empty() and fmod(_now, 4) < dt:
				pet.soft.bounce(1.3)
	joy = maxf(0, joy - dt)
	stage.animate_client(_now, joy)
	hud.tick()
	hud.blink(1 - absf(_swap - SWAP / 2) / (SWAP / 2) if _swap > 0 else 0.0)
	stage.visible = not hud.covered()
	if stage.visible:
		var s := get_viewport().get_visible_rect().size
		stage.frame(place(), s, hud.free_top(), hud.free_bottom(), dt)


## The slime resists, then sticks to the finger that leaves.
func _feel_bowl(dt: float) -> void:
	for f in _fingers.values():
		if f.has("soft") and f.get("on") == bowl:
			feel.follow(bowl.soft.depth[f.i], true, dt)
			return
	if _felt == bowl.soft:
		feel.follow(absf(_felt.depth[_felt_i]), false, dt)
		if absf(_felt.depth[_felt_i]) < .02:
			_felt = null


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
