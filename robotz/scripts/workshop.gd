class_name Workshop
extends Control
## The building screen: the robot on the left, the parts on the right. It edits `build` in place.

signal changed(dropped: Array)   # indices of the parts to drop in
signal fight
signal said(sound: String)

const TABS := ["Corps", "Bas", "Bras", "Tête", "Armes"]
const PANEL := 580.0

var build := {}
var stock: Stock
var opponent := 0
var unlocked := 0
var tab := 0
var place := "corps"             # which mount the Armes tab edits: "corps", "tete" or an arm index
var _tabs: Array[Button] = []
var _body: VBoxContainer
var _note: Label
var _foe: Label
var _foe_info: Label
var _prev: Button
var _next: Button
var _go: Button
var _bars := {}
var _banner: PanelContainer
var _banner_title: Label
var _banner_text: Label
var _banner_loot: CostRow
var _purse: CostRow
var _loot: CostRow
var _foe_arms: HBoxContainer
var _seen := ""                  # weapon shown in the strip under the weapons
var version := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var title := Ui.label("ROBOTZ", 40, Ui.WHITE, true)
	title.position = Vector2(36, 22)
	add_child(title)
	var v := Ui.label(version, 15, Color(Ui.WHITE, 0.5))
	v.position = Vector2(38, 70)
	add_child(v)
	var pp := PanelContainer.new()
	pp.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.92), Color.TRANSPARENT, 16, 0, 12))
	pp.position = Vector2(262, 22)
	pp.mouse_filter = MOUSE_FILTER_IGNORE
	_purse = CostRow.make({"fer": 0, "cuivre": 0, "cristal": 0}, 24)
	pp.add_child(_purse)
	add_child(pp)
	var son := Ui.button("", 17, Color(Ui.NAVY, 0.92))
	son.name = "son"
	son.position = Vector2(500, 22)
	son.custom_minimum_size = Vector2(90, 60)
	son.pressed.connect(func(): Sfx.set_mute(not Sfx.muted); refresh(); said.emit("clic"); changed.emit([]))
	add_child(son)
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
	_banner.add_child(vb)
	_banner.visible = false
	add_child(_banner)


func _make_panel() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(Ui.NAVY, 0.96), Color.TRANSPARENT, 24, 0, 18))
	Ui.place(p, PRESET_RIGHT_WIDE, -PANEL - 16, 16, -16, -16)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for i in TABS.size():
		var b := Ui.button(TABS[i], 21)
		b.custom_minimum_size.y = 58
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func(): said.emit("clic"); tab = i; refresh())
		row.add_child(b)
		_tabs.append(b)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	v.add_child(_body)
	_note = Ui.label("", 18, Ui.ORANGE)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_note)
	for k in ["Charge", "Vitesse", "Solidité", "Force"]:
		var r := HBoxContainer.new()
		var l := Ui.label(k, 18, Ui.SOFT)
		l.custom_minimum_size.x = 92
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 14
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", Ui.box(Ui.CARD, Color.TRANSPARENT, 7, 0, 0))
		var n := Ui.label("", 18, Ui.WHITE, true)
		n.custom_minimum_size.x = 104
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for c in [l, bar, n]:
			r.add_child(c)
		v.add_child(r)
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


func _pick(d: int) -> void:
	said.emit("clic")
	opponent = clampi(opponent + d, 0, unlocked)
	refresh()


## Shown after a fight: what happened, and the tab of the part that gave way.
func banner(title: String, text: String, color: Color, loot := {}) -> void:
	_banner_loot.visible = not loot.is_empty()
	_banner_loot.show_amounts(loot)
	_banner.visible = title != ""
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_text.text = text
	_banner.reset_size.call_deferred()


func refresh() -> void:
	get_node("son").text = "Son\ncoupé" if Sfx.muted else "Son\nactivé"
	for i in _tabs.size():
		Ui.paint(_tabs[i], Ui.CYAN if i == tab else Ui.CARD, Ui.NAVY if i == tab else Ui.WHITE)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_note.text = ""
	_note.add_theme_color_override("font_color", Ui.ORANGE)
	match tab:
		0: _choices(Parts.CORPS, "corps_", build.corps, _set_body)
		1: _choices(Parts.BAS, "bas_", build.bas, _set_bottom)
		2: _arms()
		3: _choices(Parts.TETES, "tete_", build.tete, _set_head)
		4: _weapons()
	var foes := Parts.opponents()
	_foe.text = foes[opponent].nom
	_foe_info.text = "Adversaire %d sur %d" % [opponent + 1, foes.size()]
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
	if err != "":
		_note.text = err
	_stats()


func _stats() -> void:
	var w := Parts.weight(build)
	var cap: float = Parts.BAS[build.bas].charge
	_bar("Charge", w / cap, "%s / %d" % [_num(w), int(cap)], Ui.GREEN if w <= cap * 0.6 else Color("ffc23d") if w <= cap else Ui.ORANGE)
	_bar("Vitesse", Parts.speed(build) / 7.4, _num(Parts.speed(build)), Ui.CYAN)
	var hp: float = Parts.CORPS[build.corps].pv + Parts.TETES[build.tete].pv + Parts.BAS[build.bas].pv * Parts.BAS[build.bas].nombre
	for a in build.bras:
		hp += Parts.BRAS[a].pv
	_bar("Solidité", hp / 3200.0, str(int(hp)), Ui.CYAN)
	var f := 0
	for x in Parts.weapons_of(build):
		f += int(Parts.ARMES[x].force)
	_bar("Force", f / 18.0, str(f), Ui.CYAN)
	var share := Parts.sharing(build)
	if share < 1.0 and w <= cap and _note.text == "":
		_note.text = "%d armes se partagent l’énergie : elles tirent %d %% moins vite." % [Parts.weapons_of(build).size(), roundi((1.0 - share) * 100)]
		_note.add_theme_color_override("font_color", Ui.SOFT)
	if w > cap and _note.text == "":
		_note.text = "Trop chargé : le robot sera très lent."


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
func _build_button(key: String, act: Callable) -> Button:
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
	var l := Ui.label("Construire", 18, Color.WHITE if short_.is_empty() else Ui.SOFT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var c := CostRow.make(Stock.cost(key), 20, short_)
	c.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(c)
	b.add_child(v)
	b.custom_minimum_size = Vector2(130, 60)
	b.pressed.connect(func():
		if stock.build_part(key):
			said.emit("construit")
			act.call()
		else:
			said.emit("non")
			var need := stock.missing(key)
			_note.text = "Il manque %s. Bats un robot qui en donne." % ", ".join(need.keys().map(func(m): return "%d de %s" % [need[m], m])))
	return b


## One part: picture, name, one line of explanation, facts, and the building button when `make` is given.
func _card(icon: String, title: String, info: String, facts: String, on: bool, enabled: bool, act: Callable, make := Callable()) -> Button:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.disabled = not enabled
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_EXPAND_FILL
	b.name = icon
	Ui.paint(b, Color("2a3f69") if on else Ui.CARD, Ui.WHITE, Ui.CYAN if on else Color.TRANSPARENT)
	b.pressed.connect(act)
	var t := _picture(icon)
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.place(t, PRESET_LEFT_WIDE, 8, 4, 138, -4)
	Ui.place(v, PRESET_FULL_RECT, 150, 2, -154 if make.is_valid() else -12, -2)
	v.add_child(Ui.label(title, 22 if title.length() < 16 else 19, Ui.WHITE, true))
	for line in [[info, Ui.SOFT], [facts, Ui.CYAN]]:
		var l := Ui.label(line[0], 17, line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	b.add_child(t)
	b.add_child(v)
	if make.is_valid():
		var m := _build_button(icon, make)
		Ui.place(m, PRESET_CENTER_RIGHT, -144, -32, -12, 32)
		b.add_child(m)
	if not enabled:
		t.modulate.a = 0.6
		v.modulate.a = 0.75
	return b


func _choices(set_: Dictionary, prefix: String, now: String, act: Callable) -> void:
	for k in set_:
		var d: Dictionary = set_[k]
		var key: String = prefix + k
		var have := stock.owned(key) > 0
		var ok := have
		var info: String = d.info
		if prefix == "bas_" and not (k in Parts.CORPS[build.corps].bas):
			ok = false
			info = "Seulement sous le corps %s" % ("large" if k == "jambes" else "compact")
		elif prefix == "corps_" and _bottom_for(k) == "":
			ok = false
			info = "Il te faut d’abord %s" % " ou ".join(Parts.CORPS[k].bas.map(func(x): return Parts.BAS[x].nom))
		var hp: float = d.pv * d.get("nombre", 1)
		var facts := "Solidité %d   Poids %s" % [int(hp), _num(d.poids)]
		if d.has("charge"):
			facts += "   Porte %d" % int(d.charge)
		# a part built for later stays in stock, one that fits goes on at once
		var make := Callable() if have else func():
			if prefix == "bas_" and not (k in Parts.CORPS[build.corps].bas) or prefix == "corps_" and _bottom_for(k) == "":
				_done([])
				_note.text = "Construit. Tu pourras le monter plus tard."
			else:
				act.call(k)
		_body.add_child(_card(key, d.nom, info, facts, k == now, ok, act.bind(k), make))


## The bottom the robot would get with this body: the one it has, or one the player owns. "" if there is none.
func _bottom_for(corps: String) -> String:
	if build.bas in Parts.CORPS[corps].bas:
		return build.bas
	for x in Parts.CORPS[corps].bas:
		if stock.owned("bas_" + x) > 0:
			return x
	return ""


func _set_body(k: String) -> void:
	if k == build.corps or _bottom_for(k) == "":
		return
	var note := Parts.set_body(build, k, _bottom_for(k))
	_done([0], "" if note == "" else "Changé aussi : " + note)


func _set_bottom(k: String) -> void:
	if k == build.bas:
		return
	build.bas = k
	var out := []
	for i in int(Parts.BAS[k].nombre):
		out.append(2 + build.bras.size() + i)
	_done(out)


func _set_head(k: String) -> void:
	if k == build.tete:
		return
	build.tete = k
	_done([1])


func _done(dropped: Array, note := "") -> void:
	banner("", "", Ui.WHITE)
	said.emit("pose" if dropped.size() > 0 else "clic")
	refresh()
	if note != "":
		_note.text = note
	changed.emit(dropped)


func _arms() -> void:
	var total := int(Parts.CORPS[build.corps].points)
	var used := Parts.points_used(build)
	var head := HBoxContainer.new()
	head.add_child(Ui.label("Points de fixation  ", 19, Ui.SOFT))
	for i in total:
		head.add_child(Ui.label("●" if i < used else "○", 26, Ui.CYAN))
	_body.add_child(head)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 56
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	if build.bras.is_empty():
		row.add_child(Ui.label("Aucun bras. Choisis-en un en dessous.", 19, Ui.SOFT))
	for i in build.bras.size():
		var b := Ui.button("%s  ✕" % Parts.BRAS[build.bras[i]].nom, 18)
		b.name = "retirer_%d" % i
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Parts.remove_arm(build, i)
			place = "corps"
			_done([]))
		row.add_child(b)
	for k in Parts.BRAS:
		var d: Dictionary = Parts.BRAS[k]
		var key: String = "bras_" + k
		var room := used + int(d.points) <= total
		var spare := stock.free_of(key, build)
		var add := func():
			if Parts.points_used(build) + int(d.points) > int(Parts.CORPS[build.corps].points):
				_done([])
				_note.text = "Construit. Retire un bras pour le monter."
				return
			# it comes with a gun that is not used elsewhere, or empty
			var gun := "fusil" if stock.free_of("arme_fusil", build) > 0 else ""
			Parts.add_arm(build, k, gun)
			_done([1 + build.bras.size()], "" if gun != "" else "Choisis son arme dans l’onglet Armes.")
		var info: String = d.info
		if spare > 0:
			info = ("%d en réserve. " % spare) + ("Touche pour le monter" if room else "Retire un bras d’abord")
		_body.add_child(_card(key, "%s, %d attaches" % [d.nom, int(d.points)], info, "Solidité %d   Poids %s" % [int(d.pv), _num(d.poids)],
			false, spare > 0 and room, add, Callable() if spare > 0 else add))


func _weapon_at(p: String) -> String:
	return build.armes.bras[int(p)] if p.is_valid_int() else build.armes[p]


func _weapons() -> void:
	if place.is_valid_int() and int(place) >= build.bras.size():
		place = "corps"
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 58
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	var places := []
	for i in build.bras.size():
		places.append([str(i), "Bras %d" % (i + 1)])
	places.append_array([["corps", "Corps"], ["tete", "Tête"]])
	for p in places:
		var now := _weapon_at(p[0])
		var b := Ui.button(p[1] if now != "" else p[1] + "\nvide", 16)
		b.name = "place_" + p[0]
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		Ui.paint(b, Color("2a3f69") if p[0] == place else Ui.CARD, Ui.WHITE, Ui.CYAN if p[0] == place else Color.TRANSPARENT)
		if now != "":
			var t := _picture("arme_" + now)
			Ui.place(t, PRESET_FULL_RECT, 4, 22, -4, 2)
			b.add_child(t)
			b.text = ""
			var l := Ui.label(p[1], 15, Ui.WHITE, true)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			Ui.place(l, PRESET_TOP_WIDE, 0, 3, 0, 22)
			b.add_child(l)
		b.pressed.connect(func(): said.emit("clic"); place = p[0]; _seen = _weapon_at(place); refresh())
		row.add_child(b)
	var here := _weapon_at(place)
	if _seen == "":
		_seen = here if here != "" else "fusil"
	var kind: String = build.bras[int(place)] if place.is_valid_int() else place
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_body.add_child(grid)
	for k in Parts.ARMES:
		grid.add_child(_tile(k, here, kind))
	_body.add_child(_strip(_seen, here, kind))


func _tile(k: String, here: String, kind: String) -> Button:
	var spare := stock.free_of("arme_" + k, build)
	var fits := Parts.weapon_fits(k, kind)
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.name = "arme_" + k
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 74
	Ui.paint(b, Color("2a3f69") if k == here else Ui.CARD, Ui.WHITE, Ui.CYAN if k == here else Color(Ui.WHITE, 0.55) if k == _seen else Color.TRANSPARENT)
	var t := _picture("arme_" + k)
	Ui.place(t, PRESET_FULL_RECT, 6, 2, -6, -24)
	b.add_child(t)
	var l := Ui.label(Parts.ARMES[k].court, 16, Ui.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(l, PRESET_BOTTOM_WIDE, 0, -26, 0, -4)
	b.add_child(l)
	if stock.owned("arme_" + k) == 0:
		t.modulate = Color(0.45, 0.55, 0.75, 0.55)
		l.modulate.a = 0.6
	elif not fits:
		t.modulate.a = 0.35
		l.modulate.a = 0.5
	if spare > 0:
		var n := Ui.label("×%d" % spare, 16, Ui.GREEN, true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Ui.place(n, PRESET_TOP_WIDE, 0, 4, -8, 24)
		b.add_child(n)
	b.pressed.connect(func():
		_seen = k
		if k != here and fits and stock.free_of("arme_" + k, build) > 0:
			_set_weapon(k)
		else:
			said.emit("clic")
			refresh())
	return b


## What the weapon does, and what can be done with it here.
func _strip(k: String, here: String, kind: String) -> Control:
	var d: Dictionary = Parts.ARMES[k]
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
	var fits := Parts.weapon_fits(k, kind)
	var info: String = d.info if fits else "Trop lourde pour la tête" if kind == "tete" else "Demande un grand bras ou le corps"
	v.add_child(Ui.label(info, 16, Ui.SOFT if fits else Ui.ORANGE))
	var reach: float = d.portee
	v.add_child(Ui.label("Force %d   Poids %s   Portée %s" % [int(d.force), _num(d.poids), "contact" if d.genre == "contact" else "courte" if reach < 7.0 else "moyenne" if reach < 13.0 else "longue"], 16, Ui.CYAN))
	if k == here:
		var off := Ui.button("Retirer", 18)
		off.name = "sans_arme"
		off.custom_minimum_size = Vector2(130, 60)
		off.pressed.connect(_set_weapon.bind(""))
		h.add_child(off)
	elif stock.free_of("arme_" + k, build) <= 0:
		h.add_child(_build_button("arme_" + k, func():
			if fits:
				_set_weapon(k)
			else:
				_done([])))
	return p


func _set_weapon(k: String) -> void:
	if place.is_valid_int():
		build.armes.bras[int(place)] = k
	else:
		build.armes[place] = k
	_done([] if k == "" else [2 + int(place) if place.is_valid_int() else 0 if place == "corps" else 1])
