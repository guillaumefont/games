class_name Workshop
extends Control
## The building screen: the robot on the left, the parts on the right. It edits `build` in place.

signal changed(dropped: Array)   # indices of the parts to drop in
signal fight
signal said(sound: String)

const TABS := ["Corps", "Bas", "Bras", "Tête", "Armes"]
const PANEL := 580.0

var build := {}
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
var version := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var title := Ui.label("ROBOTZ", 40, Ui.NAVY, true)
	title.position = Vector2(36, 22)
	add_child(title)
	var v := Ui.label(version, 15, Color(Ui.NAVY, 0.6))
	v.position = Vector2(38, 70)
	add_child(v)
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
	Ui.place(p, PRESET_BOTTOM_LEFT, 36, -112, 376, -28)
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
	h.add_child(_prev)
	h.add_child(v)
	h.add_child(_next)
	_go = Ui.button("COMBAT", 32, Ui.ORANGE, Color.WHITE)
	Ui.place(_go, PRESET_BOTTOM_LEFT, 392, -112, 632, -28)
	_go.pressed.connect(func():
		if Parts.error(build) == "":
			fight.emit())
	add_child(_go)


func _pick(d: int) -> void:
	said.emit("clic")
	opponent = clampi(opponent + d, 0, unlocked)
	refresh()


## Shown after a fight: what happened, and the tab of the part that gave way.
func banner(title: String, text: String, color: Color) -> void:
	_banner.visible = title != ""
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_text.text = text
	_banner.reset_size.call_deferred()


func refresh() -> void:
	for i in _tabs.size():
		Ui.paint(_tabs[i], Ui.CYAN if i == tab else Ui.CARD, Ui.NAVY if i == tab else Ui.WHITE)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_note.text = ""
	match tab:
		0: _choices(Parts.CORPS, "corps_", build.corps, _set_body)
		1: _choices(Parts.BAS, "bas_", build.bas, _set_bottom)
		2: _arms()
		3: _choices(Parts.TETES, "tete_", build.tete, _set_head)
		4: _weapons()
	var foes := Parts.opponents()
	_foe.text = foes[opponent].nom
	_foe_info.text = "Adversaire %d sur %d" % [opponent + 1, foes.size()]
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
	_bar("Solidité", hp / 2050.0, str(int(hp)), Ui.CYAN)
	var f := 0
	for x in Parts.weapons_of(build):
		f += int(Parts.ARMES[x].force)
	_bar("Force", f / 14.0, str(f), Ui.CYAN)
	if w > cap and _note.text == "":
		_note.text = "Trop chargé : le robot sera très lent."


static func _num(x: float) -> String:
	return ("%.1f" % x).replace(".0", "").replace(".", ",")


func _bar(k: String, v: float, text: String, c: Color) -> void:
	var b: ProgressBar = _bars[k][0]
	b.value = clampf(v, 0.0, 1.0) * 100.0
	b.add_theme_stylebox_override("fill", Ui.box(c, Color.TRANSPARENT, 7, 0, 0))
	_bars[k][1].text = text


## One part: picture, name, one line of explanation and up to two lines of facts.
func _card(icon: String, title: String, info: String, facts: String, on: bool, enabled: bool, act: Callable, tight := false) -> Button:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.disabled = not enabled
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_EXPAND_FILL
	b.name = icon
	Ui.paint(b, Color("2a3f69") if on else Ui.CARD, Ui.WHITE, Ui.CYAN if on else Color.TRANSPARENT)
	b.pressed.connect(act)
	var t := TextureRect.new()
	t.texture = load("res://icons/pieces/%s.png" % icon)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.place(t, PRESET_LEFT_WIDE, 8, 4, 138, -4)
	Ui.place(v, PRESET_FULL_RECT, 150, 2, -12, -2)
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_child(Ui.label(title, 22, Ui.WHITE, true))
	v.add_child(head)
	var i := Ui.label(info, 17, Ui.SOFT)
	i.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(i)
	var f := Ui.label(facts, 17, Ui.CYAN)
	if tight:
		f.size_flags_horizontal = SIZE_EXPAND_FILL
		f.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_child(f)
	else:
		v.add_child(f)
	b.add_child(t)
	b.add_child(v)
	if not enabled:
		t.modulate.a = 0.35
		v.modulate.a = 0.5
	return b


func _choices(set_: Dictionary, prefix: String, now: String, act: Callable) -> void:
	for k in set_:
		var d: Dictionary = set_[k]
		var ok := true
		var info: String = d.info
		if prefix == "bas_" and not (k in Parts.CORPS[build.corps].bas):
			ok = false
			info = "Seulement sous le corps %s" % ("large" if k == "jambes" else "compact")
		var hp: float = d.pv * d.get("nombre", 1)
		var facts := "Solidité %d   Poids %s" % [int(hp), _num(d.poids)]
		if d.has("charge"):
			facts += "   Porte %d" % int(d.charge)
		_body.add_child(_card(prefix + k, d.nom, info, facts, k == now, ok, act.bind(k)))


func _set_body(k: String) -> void:
	if k == build.corps:
		return
	var note := Parts.set_body(build, k)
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
		var ok := used + int(d.points) <= total
		_body.add_child(_card("bras_" + k, d.nom, d.info if ok else "Il manque des points : retire un bras",
			"%d attaches   Solidité %d   Poids %s" % [int(d.points), int(d.pv), _num(d.poids)], false, ok, func():
				Parts.add_arm(build, k)
				_done([1 + build.bras.size()])))


func _weapon_at(p: String) -> String:
	return build.armes.bras[int(p)] if p.is_valid_int() else build.armes[p]


func _weapons() -> void:
	if place.is_valid_int() and int(place) >= build.bras.size():
		place = "corps"
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 66
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	var places := []
	for i in build.bras.size():
		places.append([str(i), "Bras %d" % (i + 1)])
	places.append_array([["corps", "Corps"], ["tete", "Tête"]])
	for p in places:
		var now := _weapon_at(p[0])
		var b := Ui.button("%s\n%s" % [p[1], "vide" if now == "" else Parts.ARMES[now].nom.replace("Lance-", "").replace(" circulaire", "").capitalize()], 16)
		b.name = "place_" + p[0]
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		Ui.paint(b, Color("2a3f69") if p[0] == place else Ui.CARD, Ui.WHITE, Ui.CYAN if p[0] == place else Color.TRANSPARENT)
		b.pressed.connect(func(): said.emit("clic"); place = p[0]; refresh())
		row.add_child(b)
	var kind: String = build.bras[int(place)] if place.is_valid_int() else place
	for k in Parts.ARMES:
		var d: Dictionary = Parts.ARMES[k]
		var ok := Parts.weapon_fits(k, kind)
		_body.add_child(_card("arme_" + k, d.nom, d.info if ok else ("Trop lourde pour la tête" if kind == "tete" else "Demande un grand bras"),
			"Force %d   Poids %s" % [int(d.force), _num(d.poids)], _weapon_at(place) == k, ok, _set_weapon.bind(k), true))
	var none := Ui.button("Sans arme ici", 18)
	none.name = "sans_arme"
	none.custom_minimum_size.y = 46
	none.disabled = _weapon_at(place) == ""
	none.pressed.connect(_set_weapon.bind(""))
	_body.add_child(none)


func _set_weapon(k: String) -> void:
	if place.is_valid_int():
		build.armes.bras[int(place)] = k
	else:
		build.armes[place] = k
	_done([] if k == "" else [2 + int(place) if place.is_valid_int() else 0 if place == "corps" else 1])
