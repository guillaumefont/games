class_name Game
extends Node
## Ties everything together: workshop -> fight -> back to the workshop with what it brought.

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
var _zones := false       # mode of the saved game
var _moved := false       # the save was from before 2026-12-29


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
	workshop.zones = _zones
	workshop.arena = arena
	workshop.first = fights == 0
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
	workshop.turned.connect(func(a): arena.spin += a)
	workshop.fight.connect(start_fight)
	workshop.said.connect(func(s): sfx.play(s))
	hud.said.connect(func(s): sfx.play(s))
	hud.quit.connect(func(): to_workshop())
	to_workshop()
	if _moved:
		workshop.banner("Nouvel atelier", "Tout se fabrique maintenant : tes anciennes pièces sont redevenues des matériaux. Fabrique ton robot et glisse les pièces dessus.", Ui.CYAN)
		_moved = false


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
	sim = Sim.new([build] + teams.allies.map(func(x): return x.robot), teams.foes.map(func(x): return x.robot), workshop.zones)
	bots.clear()
	for i in others.size():
		bots.append(Bot.new(i + 1, others[i].niveau))
	workshop.visible = false
	hud.visible = true
	hud.start(sim, ["Toi"] + others.map(func(x): return x.nom), fights < 2)
	hud.say("Prêt ?", 0.9)
	fights += 1
	workshop.first = false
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
			if not sim.zones.is_empty():
				hud.tell("Tiens les zones A, B et C : %d points pour gagner" % int(Sim.GOAL), true)
				hud._news[0][2] = 5.0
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
	arena.yaw = hud.yaw if not sim.robots[0].out else arena.yaw
	_acc = minf(_acc + dt, 0.1)
	while _acc >= Sim.DT and not sim.over:
		_acc -= Sim.DT
		var me := sim.robots[0]
		if not me.out:
			me.move = hud.move
			me.aim = hud.aim
			me.fire = hud.fire
			me.use = hud.use
			hud.use = false
		for b in bots:
			b.think(sim)
		sim.step()
	arena.play(sim.events)
	_sounds(sim.events)
	_feel(sim.events)
	sim.events.clear()
	if sim.over:
		_quiet()
		hud.tapped = false
		hud.say(["Gagné !", "Perdu", "Égalité"][sim.winner], 3.4)
		sfx.play("explosion", 0.7, -2.0)
		sfx.play("gagne" if sim.winner == 0 else "perdu")


## Short freeze, vibration and message when something big happens.
func _feel(events: Array) -> void:
	for e in events:
		match e.t:
			"touche":
				if e.robot == 0:
					hud.hurt = clampf(hud.hurt + e.degats / 70.0, 0.0, 1.0)
					if e.degats >= 30.0:
						Input.vibrate_handheld(35)
			"refus":
				if e.robot == 0:
					hud.tell("Rien à accrocher par là" if sim.robots[0].module == "grappin" else "Pas de place par là", false)
			"zone":
				if e.team >= 0:
					hud.tell("Zone %s %s" % ["ABC"[e.zone], "prise !" if e.team == 0 else "prise par l’adversaire"], e.team == 0)
			"retour":
				if e.robot == 0:
					hud.yaw = PI
					arena.yaw = PI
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
					sfx.play(e.arme, 1.0 if e.robot == 0 else 0.88, (-4.0 if e.arme == "canon" else -13.0 if e.arme == "mitraillette" else -9.0) + db)
			"frappe": sfx.play("pilon", 1.0, -5.0 + db)
			"eclair": sfx.play("taser", 1.0, -9.0 + db)
			"perce": sfx.play("rail", 1.0, -4.0 + db)
			"rayon": sfx.play("rayon", 1.0, -8.0 + db)
			"touche":
				if e.par in ["fusil", "pistolet", "minigun", "mitraillette"]:
					sfx.play("touche", [0.9, 1.0, 1.12][e.robot % 3], -13.0 + db)
			"module": sfx.play({"grappin": "touche", "teleport": "pistolet", "balise": "pose", "tremplin": "pose"}.get(e.quoi, "roquettes"), 0.8, -9.0 + db)
			"teleport": sfx.play("rail", 1.7, -12.0 + db)
			"atterrit": sfx.play("chute", 0.8, -7.0 + db)
			"zone":
				if e.team >= 0:
					sfx.play("gagne" if e.team == 0 else "non", 1.3 if e.team == 0 else 0.8, -8.0)
			"retour": sfx.play("rail", 1.7, -14.0 + db)
			"rebond": sfx.play("pilon", 1.4, -9.0 + db)
			"refus":
				if e.robot == 0:
					sfx.play("non")
			"impact":
				if e.arme in ["roquettes", "canon"]:
					sfx.play("explosion", 1.1 if e.arme == "roquettes" else 1.4, -5.0 + db)
			"mort":
				sfx.play("explosion", 0.7, -2.0 + db)
				sfx.play("casse", 1.0, -4.0 + db)
	for type in Sfx.LOOPS:
		var on := false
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
	var weapon := ""
	if s.winner == 0:
		title = "Gagné !"
		loot = Stock.loot(foes[opponent].robot)
		stock.gain(loot)
		text = "L’équipe de %s est battue. " % foe
		if opponent == foes.size() - 1:
			text += "Tu as battu tous les adversaires !"
		elif opponent == unlocked:
			unlocked += 1
			weapon = Parts.ORDRE[unlocked]
			workshop._seen = weapon
			text += "Nouvel adversaire : %s." % foes[unlocked].nom
			opponent = unlocked
	else:
		color = Ui.ORANGE
		title = "Perdu" if s.winner == 1 else "Égalité"
		text = "Ton équipe est détruite. Abrite-toi derrière les conteneurs et reste près des autres."
		if not s.zones.is_empty():
			text = "%d points à %d. Deux zones tenues sur trois suffisent pour gagner." % [int(s.score[0]), int(s.score[1])]
	workshop.opponent = opponent
	workshop.unlocked = unlocked
	to_workshop()
	workshop.banner(title, text, color, loot, weapon)
	_save()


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
	build = Parts.empty()
	stock = Stock.start()
	if not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary:
		return
	fights = int(d.get("fights", 0))
	Sfx.set_mute(d.get("muet", false) == true)
	_zones = d.get("zones", false) == true
	unlocked = clampi(int(d.get("unlocked", 0)), 0, Parts.opponents().size() - 1)
	var old: Dictionary = d.stock if d.get("stock") is Dictionary else {}
	if int(d.get("v", 1)) >= 2:
		stock = Stock.from_dict(old)
		if d.get("build") is Dictionary:
			_update(d.build)
		if d.get("build") is Dictionary and _known(d.build):
			build = d.build
			stock.grant(build)
	else:
		_moved = true
		stock = Stock.from_old(old)
		if old.is_empty():
			# first version: parts were free and there were eight opponents. The ones beaten give their materials now.
			var n := clampi(unlocked, 0, Parts.ANCIENS.size() - 1)
			unlocked = Parts.opponent_index(Parts.ANCIENS[n])
			for i in n:
				stock.gain(Stock.loot(Parts.opponents()[Parts.opponent_index(Parts.ANCIENS[i])].robot))
	opponent = unlocked if old.is_empty() else clampi(int(d.get("opponent", 0)), 0, unlocked)


## Robots saved before 2027-01-01 had weapons on the torso, the arms and the head: the first four go to the new places, the
## others wait in stock. Before 2026-12-30 there were no decorations.
static func _update(b: Dictionary) -> void:
	if not b.has("deco"):
		b.deco = []
	if not b.has("dos"):
		b.dos = ""
	var old = b.get("armes")
	if not old is Dictionary:
		return
	var all := []
	var arms = old.get("bras")
	for a in [old.get("torse"), [old.get("tete")]] + (arms if arms is Array else []):
		if a is Array:
			all += a.filter(func(w): return w is String and w != "")
	all.resize(maxi(all.size(), Parts.PLACES.size()))
	b.armes = all.slice(0, Parts.PLACES.size()).map(func(w): return w if w else "")


## A saved robot from another version may name parts that no longer exist, or places it does not have.
static func _known(b: Dictionary) -> bool:
	if not b.has_all(["corps", "bas", "tete", "bras", "armes", "deco", "dos"]) or not (b.deco is Array and b.bras is Array and b.armes is Array):
		return false
	if b.bras.size() != 2 or b.armes.size() != Parts.PLACES.size():
		return false
	for q in [[b.bas, Parts.BAS], [b.corps, Parts.CORPS], [b.tete, Parts.TETES], [b.bras[0], Parts.BRAS], [b.bras[1], Parts.BRAS], [b.dos, Parts.MODULES]]:
		if q[0] != "" and not q[1].has(q[0]):
			return false
	if b.bas != "" and b.corps != "" and not b.bas in Parts.CORPS[b.corps].bas:
		return false
	for w in b.armes:
		if not w is String or w != "" and not Parts.ARMES.has(w):
			return false
	for x in b.deco:
		if not x is String or not Parts.DECOS.has(x) or b.deco.count(x) > 1:
			return false
	# trims what does not fit
	var c := b.duplicate(true)
	Parts._tidy(c)
	return c == b


func _save() -> void:
	# a part in the player's hand is not lost: it is in stock either way
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"v": 2, "build": build, "opponent": opponent, "unlocked": unlocked, "fights": fights, "stock": stock.to_dict(), "muet": Sfx.muted, "zones": workshop.zones if workshop else _zones}))
