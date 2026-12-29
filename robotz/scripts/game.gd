class_name Game
extends Node
## Ties everything together: workshop -> fight -> back to the workshop with the part that gave way.

const SAVE := "user://robotz.json"

var build := {}
var stock := Stock.new()
var opponent := 0
var unlocked := 0
var fights := 0
var arena: Arena
var hud: Hud
var workshop: Workshop
var sfx: Sfx
var sim: Sim
var bot: Bot
var _acc := 0.0
var _end := 0.0
var _count := 0.0
var _stop := 0.0          # the fight holds its breath when a part breaks
var _turn: ColorRect


func _ready() -> void:
	_load()
	arena = Arena.new()
	add_child(arena)
	sfx = Sfx.new()
	add_child(sfx)
	var layer := CanvasLayer.new()
	add_child(layer)
	workshop = Workshop.new()
	workshop.version = str(ProjectSettings.get_setting("application/config/version", ""))
	workshop.build = build
	workshop.stock = stock
	workshop.opponent = opponent
	workshop.unlocked = unlocked
	layer.add_child(workshop)
	hud = Hud.new()
	hud.visible = false
	layer.add_child(hud)
	_turn = ColorRect.new()
	_turn.color = Ui.NAVY
	_turn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := Ui.label("Tourne ton téléphone\npour jouer", 64, Ui.WHITE, true)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn.add_child(l)
	layer.add_child(_turn)
	workshop.changed.connect(func(d): arena.show_robot(build, d); _save())
	workshop.fight.connect(start_fight)
	workshop.said.connect(func(s): sfx.play(s))
	hud.said.connect(func(s): sfx.play(s))
	hud.quit.connect(func(): to_workshop())
	to_workshop()


func to_workshop() -> void:
	sim = null
	hud.sim = null
	hud.visible = false
	workshop.visible = true
	workshop.banner("", "", Ui.WHITE)
	workshop.refresh()
	arena.show_robot(build)
	_quiet()


func start_fight() -> void:
	opponent = workshop.opponent
	_save()
	var foe: Dictionary = Parts.opponents()[opponent]
	sim = Sim.new(build, foe.robot)
	bot = Bot.new(1, foe.niveau)
	workshop.visible = false
	hud.visible = true
	hud.start(sim, "Toi", foe.nom, fights == 0)
	hud.say("Prêt ?", 0.9)
	fights += 1
	arena.start(sim)
	_acc = 0.0
	_end = 0.0
	_count = 1.0
	_stop = 0.0
	sfx.play("bip")


func _process(dt: float) -> void:
	# a browser cannot be forced to landscape
	_turn.visible = hud.size.y > hud.size.x
	if _turn.visible and sim and not hud.paused and not sim.over:
		hud.pause(true)
	if sim == null or hud.paused:
		if sim:
			_quiet()
		return
	if _count > 0.0:
		_count -= dt
		if _count <= 0.0:
			hud.say("Combat !", 0.7)
			sfx.play("depart")
		return
	if sim.over:
		_end += dt
		if _end > 3.4 or _end > 1.7 and hud.tapped:
			_finish()
		return
	if _stop > 0.0:
		_stop -= dt
		return
	_acc = minf(_acc + dt, 0.1)
	while _acc >= Sim.DT and not sim.over:
		_acc -= Sim.DT
		sim.robots[0].move = hud.move
		sim.robots[0].fire = hud.fire
		bot.think(sim)
		sim.step()
	arena.play(sim.events)
	_sounds(sim.events)
	_feel(sim.events)
	sim.events.clear()
	if sim.over:
		_quiet()
		sfx.loop("foule", true)
		hud.tapped = false
		hud.say(["Gagné !", "Perdu", "Égalité"][sim.winner], 3.4)
		sfx.play("explosion", 0.7, -2.0)
		sfx.play("gagne" if sim.winner == 0 else "perdu")
		sfx.play("clameur", 1.0, -8.0)


## Short freeze, vibration and message when something big happens.
func _feel(events: Array) -> void:
	var names := {"bras": "bras", "bas": Parts.BAS[sim.robots[0].build.bas].piece}
	for e in events:
		match e.t:
			"touche":
				if e.robot == 0:
					hud.hurt = clampf(hud.hurt + e.degats / 70.0, 0.0, 1.0)
					if e.degats >= 30.0:
						Input.vibrate_handheld(35)
			"casse":
				_stop = 0.07
				Input.vibrate_handheld(70)
				var id: String = sim.robots[e.robot].parts[e.piece].id
				if id == "bas":
					names.bas = Parts.BAS[sim.robots[e.robot].build.bas].piece
				if id in ["corps", "tete"]:
					continue   # the fight is over, the result says it
				var what: String = names[id]
				hud.tell("%s %s !" % [what.capitalize(), "arrachée" if id == "bas" else "arraché"], e.robot == 1)
			"chute":
				_stop = 0.12
				hud.tell("Il tombe !" if e.robot == 1 else "Ton robot tombe !", e.robot == 1)


func _sounds(events: Array) -> void:
	for e in events:
		match e.t:
			"tir":
				if e.arme != "minigun":
					sfx.play(e.arme, 1.0 if e.robot == 0 else 0.88, -4.0 if e.arme == "canon" else -9.0)
			"frappe": sfx.play("pilon", 1.0, -4.0)
			"eclair": sfx.play("taser", 1.0, -9.0)
			"perce": sfx.play("rail", 1.0, -4.0)
			"rayon": sfx.play("rayon", 1.0, -8.0)
			"touche":
				if e.par in ["fusil", "pistolet", "minigun", "boulons"]:
					sfx.play("touche", [0.9, 1.0, 1.12][e.piece % 3], -13.0)
			"impact":
				if e.arme in ["roquettes", "canon"]:
					sfx.play("explosion", 1.1 if e.arme == "roquettes" else 1.4, -5.0)
			"casse":
				sfx.play("clameur", 1.1, -16.0)
				sfx.play("casse", [0.92, 1.0, 1.1][e.piece % 3], -3.0)
			"chute": sfx.play("chute", 1.0, -2.0)
	for type in Sfx.LOOPS:
		var on: bool = type == "foule"
		for r in sim.robots:
			for w in r.weapons:
				on = on or (w.type == type and (w.beam > 0.0 if type == "mega" else w.firing and (type != "minigun" or w.spin >= 1.0)))
		sfx.loop(type, on)


func _quiet() -> void:
	for type in Sfx.LOOPS:
		sfx.loop(type, false)


func _finish() -> void:
	var s := sim
	var foes := Parts.opponents()
	var foe: String = foes[opponent].nom
	var piece := -1
	var title := ""
	var text := ""
	var color := Ui.GREEN
	var loot := {}
	if s.winner == 0:
		title = "Gagné !"
		loot = Stock.loot(foes[opponent].robot)
		stock.gain(loot)
		text = "%s est battu. " % foe if s.cause == "temps" else "Tu as cassé %s de %s. " % ["la tête" if s.cause == "tete" else "le corps", foe]
		if opponent == foes.size() - 1:
			text += "Tu as battu tous les adversaires !"
		elif opponent == unlocked:
			unlocked += 1
			text += "Nouvel adversaire : %s." % foes[unlocked].nom
			opponent = unlocked
	else:
		color = Ui.ORANGE
		title = "Perdu" if s.winner == 1 else "Égalité"
		if s.cause == "temps":
			text = "Temps écoulé : ton robot était plus abîmé." if s.winner == 1 else "Temps écoulé, vous êtes aussi abîmés l’un que l’autre."
		else:
			piece = 1 if s.cause == "tete" else 0
			text = "%s a cassé. " % ("Ta tête" if piece == 1 else "Ton corps")
			text += "Ne laisse pas l’adversaire passer derrière toi." if piece == 1 else "Tourne autour de l’adversaire pour l’abîmer par le côté."
			if s.robots[0].fallen:
				text += " Ton bas avait lâché avant."
	workshop.opponent = opponent
	workshop.unlocked = unlocked
	if piece >= 0:
		workshop.tab = 3 if piece == 1 else 0
	to_workshop()
	workshop.banner(title, text, color, loot)
	arena.views[0].blink = piece
	_save()


func _unhandled_input(e: InputEvent) -> void:
	# turning the robot round in the workshop
	if sim == null and e is InputEventScreenDrag:
		arena.spin += e.relative.x * 0.01


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if sim == null:
			_save()
			get_tree().quit()
		elif not hud.paused:
			hud.pause(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if sim and hud and not hud.paused and not sim.over:
			hud.pause(true)


func _load() -> void:
	build = Parts.starter()
	stock.grant(build)
	if not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary:
		return
	fights = int(d.get("fights", 0))
	Sfx.set_mute(d.get("muet", false) == true)
	var last := Parts.opponents().size() - 1
	var b = d.get("build")
	if b is Dictionary and _known(b):
		build = b
	if d.has("stock") and d.stock is Dictionary:
		unlocked = clampi(int(d.get("unlocked", 0)), 0, last)
		opponent = clampi(int(d.get("opponent", 0)), 0, unlocked)
		stock = Stock.from_dict(d.stock)
	else:
		# first version: every part was free and there were eight opponents. The robot stays the player's,
		# and the opponents already beaten give their materials now.
		var n := clampi(int(d.get("unlocked", 0)), 0, Parts.ANCIENS.size() - 1)
		unlocked = Parts.opponent_index(Parts.ANCIENS[n])
		opponent = unlocked
		stock.grant(Parts.starter())
		for i in n:
			stock.gain(Stock.loot(Parts.opponents()[Parts.opponent_index(Parts.ANCIENS[i])].robot))
	stock.grant(build)


## A saved robot from an older version may name parts that no longer exist.
static func _known(b: Dictionary) -> bool:
	if not b.has_all(["corps", "bas", "tete", "bras", "armes"]) or not (b.armes is Dictionary) or not b.armes.has_all(["corps", "tete", "bras"]):
		return false
	if not (Parts.CORPS.has(b.corps) and Parts.BAS.has(b.bas) and Parts.TETES.has(b.tete)):
		return false
	for a in b.bras:
		if not Parts.BRAS.has(a):
			return false
	for w in [b.armes.corps, b.armes.tete] + b.armes.bras:
		if w != "" and not Parts.ARMES.has(w):
			return false
	return true


func _save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"build": build, "opponent": opponent, "unlocked": unlocked, "fights": fights, "stock": stock.to_dict(), "muet": Sfx.muted}))
