class_name Workshop
extends Control
## The building screen. The robot stands on the left, on a canvas; the parts are on the right. A part is built with
## materials, then dragged onto the robot: the places that can take it light up. Dragging it off the robot puts it back
## in stock. Nothing is ever mounted for the player. It edits `build` in place.

signal changed(dropped: Array)   # places where something was just put
signal fight
signal said(sound: String)
signal turned(angle: float)

const TABS := [["bas", "Bas"], ["corps", "Corps"], ["bras", "Bras"], ["tete", "Tête"], ["arme", "Armes"], ["dos", "Dos"], ["deco", "Déco"]]
const PANEL := 580.0
const NEAR := 95.0               # how close to a place a part has to be dropped, for a choice of places

var build := {}
var stock: Stock
var arena: Arena
var opponent := 0
var unlocked := 0
var first := false               # shows the gesture until the first robot is ready
var tab := 0
var held := ""                   # what the finger carries: "bas_roues", "arme_scie"...
var _from := ""                  # the place it was lifted from, "" when it comes from the stock
var _before := {}                # the robot before the lift
var _at := Vector2.ZERO
var _finger := -1
var _maybe := ""                 # touched, not dragged yet: a key of the stock or "@" and a place
var _start := Vector2.ZERO
var _turning := false
var _cards := {}                 # key -> the card or tile it is dragged from
var _ghost: TextureRect
var _canvas: Control            # under the panel: the places on the robot
var _over: Control              # over everything: the gesture shown to a beginner
var _tabs: Array[Button] = []
var _body: VBoxContainer
var _note: Label
var _hint: Label
var _foe: Label
var _foe_info: Label
var _prev: Button
var _next: Button
var _go: Button
var zones := false               # the next fight is for the zones A, B and C
var _modes: Array[Button] = []
var _bars := {}
var _banner: PanelContainer
var _banner_title: Label
var _banner_text: Label
var _banner_loot: CostRow
var _banner_new: HBoxContainer
var _purse: CostRow
var _loot: CostRow
var _foe_arms: HBoxContainer
var _seen := "fusil"             # weapon shown in the strip under the weapons
var _seen_dos := "saut"          # the same for the modules
var _t := 0.0
var version := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)
	var title := Ui.label("ROBOTZ", 40, Ui.WHITE, true)
	title.position = Vector2(36, 22)
	title.add_theme_color_override("font_outline_color", Ui.NAVY)
	title.add_theme_constant_override("outline_size", 12)
	add_child(title)
	var v := Ui.label(version, 15, Ui.WHITE)
	v.add_theme_color_override("font_outline_color", Ui.NAVY)
	v.add_theme_constant_override("outline_size", 6)
	v.position = Vector2(38, 70)
	add_child(v)
	var pp := PanelContainer.new()
	pp.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.92), Color.TRANSPARENT, 16, 0, 12))
	pp.position = Vector2(232, 22)
	pp.mouse_filter = MOUSE_FILTER_IGNORE
	_purse = CostRow.make({"fer": 0, "cuivre": 0, "cristal": 0}, 24)
	pp.add_child(_purse)
	add_child(pp)
	var son := Ui.button("", 17, Color(Ui.NAVY, 0.92))
	son.name = "son"
	son.position = Vector2(540, 22)
	son.custom_minimum_size = Vector2(90, 60)
	son.pressed.connect(func(): Sfx.set_mute(not Sfx.muted); refresh(); said.emit("clic"); changed.emit([]))
	add_child(son)
	_hint = Ui.label("", 21, Ui.WHITE, true)
	_hint.position = Vector2(36, 100)
	_hint.add_theme_stylebox_override("normal", Ui.box(Color(Ui.NAVY, 0.92), Color.TRANSPARENT, 14, 0, 12))
	add_child(_hint)
	_make_panel()
	_make_foe()
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.94), Color.TRANSPARENT, 14, 0, 16))
	_banner.position = Vector2(36, 104)
	_banner.custom_minimum_size.x = 380
	_banner.mouse_filter = MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.mouse_filter = MOUSE_FILTER_IGNORE
	_banner_title = Ui.label("", 30, Ui.ORANGE, true)
	_banner_text = Ui.label("", 20)
	_banner_text.custom_minimum_size.x = 348
	_banner_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_banner_title)
	vb.add_child(_banner_text)
	_banner_loot = CostRow.make({}, 30, {}, "+")
	vb.add_child(_banner_loot)
	_banner_new = HBoxContainer.new()
	_banner_new.add_theme_constant_override("separation", 12)
	vb.add_child(_banner_new)
	_banner.add_child(vb)
	_banner.visible = false
	add_child(_banner)
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_gesture)
	add_child(_over)
	_ghost = _picture("arme_fusil", 112)
	_ghost.size = Vector2(112, 112)
	_ghost.modulate.a = 0.85
	_ghost.visible = false
	add_child(_ghost)


func _make_panel() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.96), Color.TRANSPARENT, 24, 0, 18))
	Ui.place(p, PRESET_RIGHT_WIDE, -PANEL - 16, 16, -16, -16)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for i in TABS.size():
		var b := Ui.button(TABS[i][1], 18)
		b.name = "onglet_" + TABS[i][0]
		b.custom_minimum_size.y = 58
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func(): said.emit("clic"); tab = i; _face(); refresh())
		row.add_child(b)
		_tabs.append(b)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	v.add_child(_body)
	_note = Ui.label("", 18, Ui.ORANGE)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	for k in ["Charge", "Vitesse", "Solidité", "Force"]:
		var r := HBoxContainer.new()
		r.size_flags_horizontal = SIZE_EXPAND_FILL
		var l := Ui.label(k, 17, Ui.SOFT)
		l.custom_minimum_size.x = 70
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 12
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", Ui.box(Ui.CARD, Color.TRANSPARENT, 6, 0, 0))
		var n := Ui.label("", 17, Ui.WHITE, true)
		n.custom_minimum_size.x = 74
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for c in [l, bar, n]:
			r.add_child(c)
		grid.add_child(r)
		_bars[k] = [bar, n]


func _make_foe() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.92), Color.TRANSPARENT, 18, 0, 12))
	Ui.place(p, PRESET_BOTTOM_LEFT, 36, -168, 396, -28)
	add_child(p)
	var h := HBoxContainer.new()
	p.add_child(h)
	_prev = Ui.button("‹", 34)
	_next = Ui.button("›", 34)
	for b in [_prev, _next]:
		b.custom_minimum_size = Vector2(56, 60)
	_prev.pressed.connect(func(): _pick(-1))
	_next.pressed.connect(func(): _pick(1))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	_foe_info = Ui.label("", 16, Ui.SOFT)
	_foe = Ui.label("", 26, Ui.WHITE, true)
	for l in [_foe_info, _foe]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_foe_arms = HBoxContainer.new()
	_foe_arms.alignment = BoxContainer.ALIGNMENT_CENTER
	_foe_arms.add_theme_constant_override("separation", 2)
	v.add_child(_foe_arms)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(Ui.label("À gagner", 16, Ui.SOFT))
	_loot = CostRow.make({}, 18)
	row.add_child(_loot)
	v.add_child(row)
	h.add_child(_prev)
	h.add_child(v)
	h.add_child(_next)
	_go = Ui.button("COMBAT", 32, Ui.ORANGE, Color.WHITE)
	Ui.place(_go, PRESET_BOTTOM_LEFT, 412, -128, 642, -28)
	_go.pressed.connect(func():
		if Parts.error(build) == "":
			fight.emit())
	add_child(_go)
	for i in 2:
		var b := Ui.button(["Destruction", "Zones A B C"][i], 17)
		b.name = ["mode_destruction", "mode_zones"][i]
		Ui.place(b, PRESET_BOTTOM_LEFT, 412 + i * 117, -192, 525 + i * 117, -138)
		b.pressed.connect(func(): zones = i == 1; said.emit("clic"); refresh(); changed.emit([]))
		add_child(b)
		_modes.append(b)


## Shows the back of the robot for the modules, its front again for the rest.
func _face() -> void:
	var back: bool = TABS[tab][0] == "dos"
	if (cos(arena.spin) < 0.0) != back:
		create_tween().tween_property(arena, "spin", 2.75 if back else 0.4, 0.3).set_trans(Tween.TRANS_SINE)


func _pick(d: int) -> void:
	said.emit("clic")
	opponent = clampi(opponent + d, 0, unlocked)
	refresh()


## Shown after a fight: what happened, what it brought, and the weapon that can now be built.
func banner(title: String, text: String, color: Color, loot := {}, weapon := "") -> void:
	_banner_loot.visible = not loot.is_empty()
	_banner_loot.show_amounts(loot)
	_banner.visible = title != ""
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_text.text = text
	for c in _banner_new.get_children():
		_banner_new.remove_child(c)
		c.queue_free()
	if weapon != "":
		_banner_new.add_child(_picture("arme_" + weapon, 84))
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(Ui.label("Nouvelle arme à fabriquer", 17, Ui.CYAN))
		v.add_child(Ui.label(Parts.ARMES[weapon].nom, 24, Ui.WHITE, true))
		_banner_new.add_child(v)
	_banner.reset_size.call_deferred()
	_hint.visible = not _banner.visible and _hint.text != ""


func refresh(note := "") -> void:
	get_node("son").text = "Son\ncoupé" if Sfx.muted else "Son\nactivé"
	for i in _tabs.size():
		Ui.paint(_tabs[i], Ui.CYAN if i == tab else Ui.CARD, Ui.NAVY if i == tab else Ui.WHITE)
	for i in 2:
		Ui.paint(_modes[i], Ui.CYAN if zones == (i == 1) else Ui.CARD, Ui.NAVY if zones == (i == 1) else Ui.WHITE)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_cards.clear()
	match TABS[tab][0]:
		"bas": _choices(Parts.BAS, "bas_")
		"corps": _choices(Parts.CORPS, "corps_")
		"bras": _choices(Parts.BRAS, "bras_")
		"tete": _choices(Parts.TETES, "tete_")
		"arme": _grid("arme", Parts.ORDRE, _seen)
		"dos": _grid("dos", Parts.MODULES.keys(), _seen_dos)
		"deco": _decos()
	var foes := Parts.opponents()
	_foe.text = foes[opponent].nom
	_foe_info.text = "Équipe %d sur %d" % [opponent + 1, foes.size()]
	_loot.show_amounts(Stock.loot(foes[opponent].robot))
	for c in _foe_arms.get_children():
		_foe_arms.remove_child(c)
		c.queue_free()
	for w in Parts.weapons_of(foes[opponent].robot):
		_foe_arms.add_child(_picture("arme_" + w, 38))
	_purse.show_amounts({"fer": stock.fer, "cuivre": stock.cuivre, "cristal": stock.cristal})
	_prev.disabled = opponent == 0
	_next.disabled = opponent >= unlocked
	var err := Parts.error(build)
	_go.disabled = err != ""
	_hint.text = err
	_hint.visible = err != "" and not _banner.visible
	_hint.reset_size()
	_note.text = note
	_note.add_theme_color_override("font_color", Ui.ORANGE)
	_stats()
	_canvas.queue_redraw()


func _stats() -> void:
	var w := Parts.weight(build)
	var cap: float = Parts.BAS[build.bas].charge if build.bas != "" else 0.0
	_bar("Charge", w / maxf(cap, 1.0), "%s / %d" % [_num(w), int(cap)] if cap > 0.0 else "0", Ui.GREEN if w <= cap * 0.6 else Color("ffc23d") if w <= cap else Ui.ORANGE)
	_bar("Vitesse", Parts.speed(build) / 7.4, _num(Parts.speed(build)), Ui.CYAN)
	var hp := Parts.solidity(build)
	_bar("Solidité", hp / 2600.0, str(int(hp)), Ui.CYAN)
	var f := 0
	for x in Parts.weapons_of(build):
		f += int(Parts.ARMES[x].force)
	var hard := f * Parts.strength(build)
	_bar("Force", hard / 20.0, _num(hard), Ui.CYAN)
	if _note.text != "":
		return
	var share := Parts.sharing(build)
	if w > cap and cap > 0.0:
		_note.text = "Trop chargé : le robot sera très lent."
	elif share < 1.0:
		_note.text = "%d armes se partagent l’énergie : elles tirent %d %% moins vite." % [Parts.weapons_of(build).size(), roundi((1.0 - share) * 100)]
		_note.add_theme_color_override("font_color", Ui.SOFT)


static func _num(x: float) -> String:
	return ("%.1f" % x).replace(".0", "").replace(".", ",")


func _bar(k: String, v: float, text: String, c: Color) -> void:
	var b: ProgressBar = _bars[k][0]
	b.value = clampf(v, 0.0, 1.0) * 100.0
	b.add_theme_stylebox_override("fill", Ui.box(c, Color.TRANSPARENT, 7, 0, 0))
	_bars[k][1].text = text


static func _picture(icon: String, px := 0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://icons/pieces/%s.png" % icon)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = MOUSE_FILTER_IGNORE
	t.custom_minimum_size = Vector2(px, px)
	return t


## The button that builds a part, with its price. Dull when materials are missing, but it still answers.
func _build_button(key: String) -> Button:
	var short_ := stock.missing(key)
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.name = "construire_" + key
	Ui.paint(b, Ui.ORANGE if short_.is_empty() else Color("33425f"))
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var l := Ui.label("Fabriquer", 18, Color.WHITE if short_.is_empty() else Ui.SOFT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var c := CostRow.make(Stock.cost(key), 20, short_)
	c.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(c)
	b.add_child(v)
	b.custom_minimum_size = Vector2(126, 58)
	b.pressed.connect(func():
		banner("", "", Ui.WHITE)
		if stock.build_part(key):
			said.emit("construit")
			refresh("Fabriqué. Glisse-le sur le robot." if key.get_slice("_", 0) in ["bas", "corps", "bras", "dos"] else "Fabriqué. Glisse-les sur le robot." if key.begins_with("deco") else "Fabriquée. Glisse-la sur le robot.")
			_note.add_theme_color_override("font_color", Ui.GREEN)
			changed.emit([])
		else:
			said.emit("non")
			var need := stock.missing(key)
			_note.add_theme_color_override("font_color", Ui.ORANGE)
			_note.text = "Il manque %s. Gagne un combat, ou démonte une pièce." % ", ".join(need.keys().map(func(m): return "%d de %s" % [need[m], m])))
	return b


## Turns a spare part back into its materials.
func _recycle_button(key: String) -> Button:
	var b := Ui.button("Démonter", 16, Color("33425f"), Ui.SOFT)
	b.name = "demonter_" + key
	b.custom_minimum_size = Vector2(126, 40)
	b.pressed.connect(func():
		if stock.recycle(key, build):
			said.emit("chute")
			refresh("Démonté : tu récupères tous ses matériaux.")
			_note.add_theme_color_override("font_color", Ui.GREEN)
			changed.emit([]))
	return b


## One part: picture to drag, name, facts, and its buttons.
func _card(key: String, title: String, info: String, facts: String, px := 118) -> Control:
	var spare := stock.free_of(key, build)
	var mounted := stock.owned(key) - spare
	var p := PanelContainer.new()
	p.name = key
	p.size_flags_vertical = SIZE_EXPAND_FILL
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Ui.box(Color("2a3f69") if mounted > 0 else Ui.CARD, Ui.CYAN if spare > 0 else Color.TRANSPARENT, 14, 3, 8))
	var h := HBoxContainer.new()
	h.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var t := _picture(key, px)
	if stock.owned(key) == 0:
		t.modulate.a = 0.55
	h.add_child(t)
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Ui.label(title, 21, Ui.WHITE, true))
	var state := ""
	if spare > 0:
		state = "%d à glisser sur le robot" % spare
	elif mounted > 0:
		state = "Sur le robot"
	for line in [[info, Ui.SOFT], [facts, Ui.CYAN], [state, Ui.GREEN]]:
		if line[0] == "":
			continue
		var l := Ui.label(line[0], 16, line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var side := VBoxContainer.new()
	side.mouse_filter = MOUSE_FILTER_IGNORE
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	# one decoration of each kind is enough
	if not key.begins_with("deco_") or stock.owned(key) == 0:
		side.add_child(_build_button(key))
	if spare > 0:
		side.add_child(_recycle_button(key))
	elif key.begins_with("deco_") and mounted > 0:
		var off := Ui.button("Enlever", 17, Color("33425f"))
		off.name = "enlever_" + key
		off.custom_minimum_size = Vector2(126, 52)
		off.pressed.connect(func():
			Parts.put(build, key, "")
			said.emit("clic")
			refresh("Rangé en réserve.")
			changed.emit([]))
		side.add_child(off)
	h.add_child(side)
	_cards[key] = t
	return p


func _choices(set_: Dictionary, prefix: String) -> void:
	for k in set_:
		var d: Dictionary = set_[k]
		var facts := "Solidité %d   Poids %s" % [roundi(float(d.pv) * d.get("nombre", 1) * Parts.LIFE), _num(d.poids)]
		if d.has("charge"):
			facts = "Solidité %d   Porte %d" % [roundi(float(d.pv) * d.nombre * Parts.LIFE), int(d.charge)]
		elif prefix == "bras_":
			facts = "Solidité %d   Poids %s   Dégâts +%d %%" % [roundi(d.pv * Parts.LIFE), _num(d.poids), roundi(d.force * 100)]
		var info: String = d.info
		if prefix == "corps_":
			info += ". Sur " + ", ".join(d.bas.map(func(x): return x))
		_body.add_child(_card(prefix + k, d.nom, info, facts))


func _decos() -> void:
	for k in Parts.DECOS:
		_body.add_child(_card("deco_" + k, Parts.DECOS[k].nom, Parts.DECOS[k].info, "Pour le style, sans effet en combat", 92))


func _open(k: String) -> bool:
	return Parts.ORDRE.find(k) <= unlocked


## Twelve tiles to drag from, and a strip about the one that was touched.
func _grid(kind: String, all: Array, seen: String) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_body.add_child(grid)
	for k in all:
		grid.add_child(_tile(kind, k, seen))
	_body.add_child(_strip(kind, seen))


func _tile(kind: String, k: String, seen: String) -> Button:
	var key := kind + "_" + k
	var spare := stock.free_of(key, build)
	var open := kind == "dos" or _open(k) or stock.owned(key) > 0
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.name = key
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 74
	Ui.paint(b, Color("2a3f69") if k == seen else Ui.CARD, Ui.WHITE, Ui.CYAN if spare > 0 else Color(Ui.WHITE, 0.55) if k == seen else Color.TRANSPARENT)
	var t := _picture(key)
	Ui.place(t, PRESET_FULL_RECT, 6, 2, -6, -24)
	b.add_child(t)
	var l := Ui.label((Parts.MODULES if kind == "dos" else Parts.ARMES)[k].court if open else "Équipe %d" % Parts.ORDRE.find(k), 16, Ui.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(l, PRESET_BOTTOM_WIDE, 0, -26, 0, -4)
	b.add_child(l)
	if not open:
		t.modulate = Color(0.0, 0.0, 0.0, 0.55)
		l.modulate.a = 0.55
		var lock := Control.new()
		lock.mouse_filter = MOUSE_FILTER_IGNORE
		Ui.place(lock, PRESET_CENTER, 0, -12, 0, -12)
		lock.draw.connect(func():
			lock.draw_arc(Vector2(0, -4), 8, PI, TAU, 16, Ui.SOFT, 4, true)
			lock.draw_rect(Rect2(-12, -4, 24, 18), Ui.SOFT))
		b.add_child(lock)
	elif stock.owned(key) == 0:
		t.modulate = Color(0.6, 0.7, 0.9, 0.7)
	if spare > 0:
		var n := Ui.label("×%d" % spare, 17, Ui.GREEN, true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Ui.place(n, PRESET_TOP_WIDE, 0, 4, -8, 24)
		b.add_child(n)
	b.pressed.connect(func():
		if held == "":
			if kind == "dos":
				_seen_dos = k
			else:
				_seen = k
			said.emit("clic")
			refresh())
	_cards[key] = b
	return b


## What it does, and its buttons.
func _strip(kind: String, k: String) -> Control:
	var d: Dictionary = (Parts.MODULES if kind == "dos" else Parts.ARMES)[k]
	var key := kind + "_" + k
	var open := kind == "dos" or _open(k) or stock.owned(key) > 0
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color("16233f"), Color.TRANSPARENT, 14, 0, 10))
	p.custom_minimum_size.y = 80
	var h := HBoxContainer.new()
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(Ui.label(d.nom, 21, Ui.WHITE, true))
	var n := Parts.ORDRE.find(k)
	v.add_child(Ui.label(d.info if open else "Bats l’équipe %d, %s, pour la débloquer" % [n, Parts.opponents()[n - 1].nom], 16, Ui.SOFT if open else Ui.ORANGE))
	var facts := ""
	if kind == "dos":
		facts = ("Dure %s s   " % _num(d.duree) if float(d.duree) > 0.0 else "") + "Recharge %s s   Poids %s" % [_num(d.recharge), _num(d.poids)]
	else:
		var reach: float = d.portee
		facts = "Force %d   Poids %s   Portée %s" % [int(d.force), _num(d.poids), "contact" if d.genre == "contact" else "courte" if reach < 7.0 else "moyenne" if reach < 13.0 else "longue"]
	v.add_child(Ui.label(facts, 16, Ui.CYAN))
	if open:
		if stock.free_of(key, build) > 0:
			var r := _recycle_button(key)
			r.custom_minimum_size = Vector2(100, 58)
			h.add_child(r)
		h.add_child(_build_button(key))
	return p


# ---------------------------------------------------------------- dragging

## A place of the robot on the screen.
func _spot(place: String, b := build) -> Vector2:
	return arena.cam.unproject_position(Parts.spot(b, place).rotated(Vector3.UP, arena.spin))


## Everything on the robot that a finger can lift, the weapons first: they lie over the parts.
func _mounted() -> Array:
	return (Parts.weapon_places(build) + build.deco.map(func(d): return "deco_" + d) + ["dos", "tete", "bras_0", "bras_1", "corps", "bas"]).filter(func(p): return Parts.at(build, p) != "")


func _on_robot(at: Vector2) -> String:
	var best := ""
	var near := 1.0
	for p in _mounted():
		# a weapon is small, but it wins over the part behind it
		var d := at.distance_to(_spot(p)) / (34.0 if p.begins_with("arme") or p.begins_with("deco") or p == "dos" else 52.0)
		if d < near:
			near = d
			best = p
	return best


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed and _finger < 0:
			_finger = e.index
			_start = e.position
			_at = e.position
			_maybe = ""
			_turning = false
			if e.position.x < size.x - PANEL - 16:
				var free: bool = e.position.y > 100 and e.position.y < size.y - 175 or e.position.x > 660 and e.position.y > 100
				if free:
					var p := _on_robot(e.position)
					_maybe = "@" + p if p != "" else ""
					_turning = p == ""
			else:
				for key in _cards:
					if _cards[key].get_global_rect().has_point(e.position):
						_maybe = key
		elif not e.pressed and e.index == _finger:
			_finger = -1
			if held != "":
				_drop()
			_maybe = ""
	elif e is InputEventScreenDrag and e.index == _finger:
		if _turning:
			turned.emit((e.position.x - _at.x) * 0.01)
		_at = e.position
		if held == "" and _maybe != "" and _at.distance_to(_start) > 14.0:
			_lift()


func _lift() -> void:
	var what := _maybe
	_maybe = ""
	_from = ""
	banner("", "", Ui.WHITE)
	if what.begins_with("@"):
		_from = what.substr(1)
		var kind := _from.get_slice("_", 0)
		held = kind + "_" + Parts.at(build, _from)
		_before = build.duplicate(true)
		Parts.put(build, _from, "")
		refresh()
		changed.emit([])
	else:
		if stock.free_of(what, build) <= 0:
			said.emit("non")
			_seen = what.get_slice("_", 1) if what.begins_with("arme_") else _seen
			_seen_dos = what.get_slice("_", 1) if what.begins_with("dos_") else _seen_dos
			var open := not what.begins_with("arme_") or _open(what.get_slice("_", 1))
			refresh("" if not open else "Fabrique-la d’abord, puis glisse-la." if stock.owned(what) == 0 else "Elle est déjà sur le robot. Fabriques-en une autre.")
			return
		var no := Parts.why_not(build, what)
		held = what
		if no != "":
			_note.add_theme_color_override("font_color", Ui.ORANGE)
			_note.text = no
	said.emit("clic")
	_ghost.texture = load("res://icons/pieces/%s.png" % held)
	_ghost.visible = true


## The place under what the finger carries, "" when there is none.
func _target() -> String:
	if _at.x > size.x - PANEL - 16:
		return ""
	var places := Parts.places_for(build, held)
	if places.size() == 1 and not held.begins_with("arme"):
		return places[0]
	var best := ""
	var near := NEAR if held.begins_with("arme") else 400.0
	for p in places:
		var d := _hand().distance_to(_spot(p))
		if d < near:
			near = d
			best = p
	return best


## The picture is a little above the finger, so that it stays visible.
func _hand() -> Vector2:
	return _at + Vector2(0, -52)


func _drop() -> void:
	var what := held
	var place := _target()
	held = ""
	_ghost.visible = false
	var note := ""
	if place != "":
		var old := Parts.at(build, place)
		if _from != "" and place == _from:
			_restore()
			said.emit("pose")
			changed.emit([place])
			return
		var had := Stock.parts_of(build).size() - (0 if old == "" else 1)
		var full := Parts.at(build, place) != ""
		Parts.put(build, place, what.get_slice("_", 1))
		# two weapons, or two arms, change places
		if _from != "" and old != "" and _from.get_slice("_", 0) != "bas":
			if _from.begins_with("bras"):
				_swap_arms(place)
			else:
				Parts.put(build, _from, old)
				if Parts.at(build, _from) != old:
					note = "Ce qui ne tient plus est revenu en réserve."
		elif Stock.parts_of(build).size() < had + 1:
			note = "Ce qui ne tient plus est revenu en réserve."
		said.emit("pose")
		if not full and not what.begins_with("deco") and not what.begins_with("dos") and (first or Parts.error(build) != ""):
			_lead()
	elif _from != "" and _at.x <= size.x - PANEL - 16:
		_restore()   # let go beside the robot: nothing changes
	elif _from != "":
		said.emit("clic")
		note = "Rangé en réserve."
	else:
		said.emit("non")
		note = Parts.why_not(build, what)
		if note == "" and _at.x <= size.x - PANEL - 16:
			note = "Pose-la sur un rond bleu."
	refresh(note)
	changed.emit([place] if place != "" else [])


func _restore() -> void:
	build.clear()
	build.merge(_before.duplicate(true))
	refresh()


## An arm moved to the other side changes places with the one there.
func _swap_arms(_place: String) -> void:
	build.clear()
	build.merge(_before.duplicate(true))
	build.bras.reverse()


## Opens the drawer of the next part to put, from the ground up.
func _lead() -> void:
	var next := "bas" if build.bas == "" else "corps" if build.corps == "" else "bras" if "" in build.bras else "tete" if build.tete == "" else "arme"
	for i in TABS.size():
		if TABS[i][0] == next:
			tab = i
	_face()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	if held != "":
		_ghost.position = _hand() - _ghost.size / 2
	_canvas.queue_redraw()
	_over.queue_redraw()


## The places on the robot: bright ones for what the finger carries, faint ones for what can be lifted.
func _draw_canvas() -> void:
	if arena == null or build.is_empty() or _t < 0.1:   # the camera is not in place yet
		return
	if build.bas == "":
		# nothing yet: where the first part goes
		var c := _spot("bas")
		var lit := held.begins_with("bas")
		for i in 16:
			_canvas.draw_arc(c, 105, TAU * i / 16.0 + _t * 0.3, TAU * (i + 0.55) / 16.0 + _t * 0.3, 6, Ui.WHITE if lit else Ui.CYAN, 5, true)
		_canvas.draw_string(Ui.bold(), c + Vector2(-100, 2), "Glisse ici", HORIZONTAL_ALIGNMENT_CENTER, 200, 25, Ui.WHITE)
		_canvas.draw_string(Ui.bold(), c + Vector2(-100, 30), "tes pièces", HORIZONTAL_ALIGNMENT_CENTER, 200, 25, Ui.WHITE)
	if held == "" and TABS[tab][0] == "deco":
		for d in build.deco:
			_canvas.draw_circle(_spot("deco_" + d), 9, Color(Ui.WHITE, 0.9), false, 3, true)
	if held == "":
		var show_ := _turning == false and _finger < 0
		if show_ and TABS[tab][0] == "arme" and build.corps != "":
			for p in Parts.weapon_places(build):
				var at := _spot(p)
				var full := Parts.at(build, p) != ""
				_canvas.draw_circle(at, 9 if full else 13, Color(Ui.NAVY, 0.55), true, -1, true)
				_canvas.draw_circle(at, 9 if full else 13, Color(Ui.WHITE if full else Ui.CYAN, 0.9), false, 3, true)
		return
	var on := _target()
	for p in Parts.places_for(build, held):
		var at := _spot(p)
		var r := (24.0 if held.begins_with("arme") else 40.0 if held.begins_with("dos") else 58.0) * (1.0 + 0.06 * sin(_t * 7.0))
		_canvas.draw_circle(at, r, Color(Ui.CYAN, 0.65 if p == on else 0.22), true, -1, true)
		_canvas.draw_circle(at, r, Color.WHITE if p == on else Ui.CYAN, false, 5 if p == on else 3, true)
	if _from != "":
		var box := Rect2(size.x - PANEL - 16, 16, PANEL, size.y - 32)
		_canvas.draw_style_box(Ui.box(Color.TRANSPARENT, Ui.CYAN, 24, 5), box)


## Until the first robot is ready: the picture of a part that waits glides from its card to the robot, again and again.
func _gesture() -> void:
	if not first or _finger >= 0 or arena == null or _t < 0.1:
		return
	for key in _cards:
		if stock.free_of(key, build) <= 0:
			continue
		for p in Parts.places_for(build, key):
			if Parts.at(build, p) != "":
				continue
			var k := fmod(_t, 2.2) / 1.5
			if k > 1.0:
				return
			var from: Vector2 = _cards[key].get_global_rect().get_center()
			var at := from.lerp(_spot(p), smoothstep(0.0, 1.0, k))
			var a := minf(1.0, minf(k, 1.0 - k) * 6.0)
			_over.draw_texture_rect(load("res://icons/pieces/%s.png" % key), Rect2(at - Vector2(50, 50), Vector2(100, 100)), false, Color(1, 1, 1, 0.85 * a))
			_over.draw_circle(at + Vector2(0, 34), 20, Color(Ui.WHITE, 0.55 * a), true, -1, true)
			_over.draw_circle(at + Vector2(0, 34), 26, Color(Ui.WHITE, 0.8 * a), false, 3, true)
			return
