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
var bots: Array[Bot] = []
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
	hud.arena = arena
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
	var teams := Parts.teams(opponent)
	var others: Array = teams.allies + teams.foes
	sim = Sim.new([build] + teams.allies.map(func(x): return x.robot), teams.foes.map(func(x): return x.robot))
	bots.clear()
	for i in others.size():
		bots.append(Bot.new(i + 1, others[i].niveau))
	workshop.visible = false
	hud.visible = true
	hud.start(sim, ["Toi"] + others.map(func(x): return x.nom), fights < 2)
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
		var me := sim.robots[0]
		if not me.out:
			me.move = hud.move
			me.aim = hud.aim
			me.fire = hud.fire
			me.chosen = hud.chosen()
		for b in bots:
			b.think(sim)
		sim.step()
	arena.aiming = hud.aim != Vector2.ZERO or hud.fire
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
	for e in events:
		match e.t:
			"touche":
				if e.robot == 0:
					hud.hurt = clampf(hud.hurt + e.degats / 70.0, 0.0, 1.0)
					if e.degats >= 30.0:
						Input.vibrate_handheld(35)
			"mort":
				if e.robot == 0:
					_stop = 0.2
					Input.vibrate_handheld(250)
					hud.release()
				else:
					hud.tell("%s est détruit !" % hud.names[e.robot], sim.robots[e.robot].team == 1)


## Quieter with the distance from the robot the camera follows.
func _far(at: Vector2) -> float:
	return -clampf((at.distance_to(sim.robots[arena.watched()].pos) - 6.0) * 0.55, 0.0, 22.0)


func _sounds(events: Array) -> void:
	for e in events:
		var db := 0.0
		if e.has("robot"):
			db = _far(sim.robots[e.robot].pos)
		elif e.has("pos"):
			db = _far(Vector2(e.pos.x, e.pos.z))
		match e.t:
			"tir":
				if e.arme != "minigun":
					sfx.play(e.arme, 1.0 if e.robot == 0 else 0.88, (-4.0 if e.arme == "canon" else -9.0) + db)
			"frappe": sfx.play("pilon", 1.0, -4.0 + db)
			"eclair": sfx.play("taser", 1.0, -9.0 + db)
			"perce": sfx.play("rail", 1.0, -4.0 + db)
			"rayon": sfx.play("rayon", 1.0, -8.0 + db)
			"touche":
				if e.par in ["fusil", "pistolet", "minigun", "boulons"]:
					sfx.play("touche", [0.9, 1.0, 1.12][e.robot % 3], -13.0 + db)
			"impact":
				if e.arme in ["roquettes", "canon"]:
					sfx.play("explosion", 1.1 if e.arme == "roquettes" else 1.4, -5.0 + db)
			"mort":
				sfx.play("explosion", 0.7, -2.0 + db)
				sfx.play("casse", 1.0, -4.0 + db)
				sfx.play("clameur", 1.0, -10.0)
	for type in Sfx.LOOPS:
		var on: bool = type == "foule"
		for r in sim.robots:
			if _far(r.pos) > -8.0:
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
	var title := ""
	var text := ""
	var color := Ui.GREEN
	var loot := {}
	if s.winner == 0:
		title = "Gagné !"
		loot = Stock.loot(foes[opponent].robot)
		stock.gain(loot)
		text = "L’équipe de %s est battue. " % foe
		if opponent == foes.size() - 1:
			text += "Tu as battu tous les adversaires !"
		elif opponent == unlocked:
			unlocked += 1
			text += "Nouvel adversaire : %s." % foes[unlocked].nom
			opponent = unlocked
	else:
		color = Ui.ORANGE
		title = "Perdu" if s.winner == 1 else "Égalité"
		text = "Ton équipe est détruite. Abrite-toi derrière les piliers et reste près des autres."
	workshop.opponent = opponent
	workshop.unlocked = unlocked
	to_workshop()
	workshop.banner(title, text, color, loot)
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
