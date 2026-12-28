class_name Hud
extends CanvasLayer
## Every screen: home, map of the rushes, inventory, shelf, workshop panels and cards.

const GUIDED := 2               # rushes that say what to touch; then the order must be read and remembered

var game: Game
var _root := Control.new()
var _base: Control              # the current screen
var _top: Control
var _dock: Control
var _dock_box: VBoxContainer
var _orders: HBoxContainer
var _page: Control              # full page, hides the workshop
var _sheet: Control             # card over the workshop
var _toast: PanelContainer
var _toast_t := 0.0
var _gauge: ColorRect
var _clock: ColorRect
var _clock_text: Label
var _count: Label
var _fold: Button
var _keep: Button
var _marks := {}                # hint name -> button
var _pulse: Control
var _trays := []                # what is drawn over each order card: [job, control, emblem]
var _blink: ColorRect           # hides the change of set
var _bubble: PanelContainer     # what a customer looks at in the catalogue
var _bubble_pic: TextureRect
var _back: Callable
var _time := 0.0


func _ready() -> void:
	var th := Theme.new()
	th.default_font = Ui.MEDIUM
	_root.theme = th
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_toast = Ui.panel(Color(Ui.INK, .92), 18, Vector4(18, 9, 18, 9), Ui.text("", 18, Color.WHITE))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast.z_index = 5
	_root.add_child(_toast)
	_bubble_pic = Ui.image(null, 58)
	_bubble = Ui.panel(Color.WHITE, 20, Vector4(5, 5, 5, 5), _bubble_pic)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	_root.add_child(_bubble)
	_blink = ColorRect.new()
	_blink.color = Color(Ui.PINK, 0)
	_blink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_blink)
	get_viewport().size_changed.connect(_lay_out)


## Notch and gesture bar, in points.
func _safe() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var r := DisplayServer.get_display_safe_area()
	var w := DisplayServer.window_get_size()
	var k := get_viewport().get_visible_rect().size.y / maxf(1, w.y)
	return Vector2(r.position.y * k, maxf(0, w.y - r.end.y) * k)


func _fresh() -> void:
	for c in [_base, _page, _sheet]:
		if c:
			_root.remove_child(c)
			c.queue_free()
	_page = null
	_sheet = null
	_top = null
	_dock = null
	_orders = null
	_gauge = null
	_clock = null
	_fold = null
	_pulse = null
	_marks = {}
	_base = Control.new()
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_base)
	_root.move_child(_base, 0)


## A block held to the top or the bottom of the screen, centred, at most `wide`.
func _hold(c: Control, bottom: bool, wide: float) -> void:
	c.set_meta("wide", wide)
	c.set_meta("bottom", bottom)
	_base.add_child(c)
	c.minimum_size_changed.connect(_lay_out)
	_lay_out()


func _lay_out() -> void:
	var s := get_viewport().get_visible_rect().size
	for c in [_top, _dock]:
		if c and c.is_inside_tree():
			var w := minf(s.x, c.get_meta("wide"))
			var h: float = c.get_combined_minimum_size().y
			c.size = Vector2(w, h)
			c.position = Vector2((s.x - w) / 2, s.y - h if c.get_meta("bottom") else 0.0)


func free_top() -> float:
	return _top.position.y + _top.size.y if _top else 0.0


func free_bottom() -> float:
	return _dock.position.y if _dock else get_viewport().get_visible_rect().size.y


func covered() -> bool:
	return _page != null


func back() -> void:
	if _back.is_valid():
		_back.call()


func toast(t: String, good := false, time := 1.7) -> void:
	var l: Label = _toast.get_child(0)
	l.text = t
	l.add_theme_color_override("font_color", Ui.INK if good else Color.WHITE)
	_toast.add_theme_stylebox_override("panel", Ui.style(Ui.YELLOW if good else Color(Ui.INK, .92), 18, Vector4(18, 9, 18, 9)))
	_toast.size = Vector2.ZERO
	_toast.visible = true
	_toast_t = time


func blink(v: float) -> void:
	_blink.color.a = clampf(v * 1.4, 0, 1)


## Over whoever leafs through the catalogue: pictures go by, then the one they choose.
func _think() -> void:
	var f := game.shop.reader() if game.view == "shop" and not covered() and _sheet == null else {}
	_bubble.visible = not f.is_empty()
	if f.is_empty():
		return
	var chosen: bool = f.order != null and f.t > Shop.READ * .68
	if chosen:
		_bubble_pic.texture = game.pics.of(Rules.spec_of(f.order))
	else:
		var ids := Rules.OPTIONS.filter(func(o): return o.group != "Couleurs" and game.has(o.id))
		_bubble_pic.texture = game.pics.of(_sample(ids[(int(f.t / .5) + f.look) % ids.size()].id))
	var st: StyleBoxFlat = _bubble.get_theme_stylebox("panel")
	st.bg_color = Ui.YELLOW if chosen else Color.WHITE
	_bubble.reset_size()
	var p := game.stage.spot(f.w.position + Vector3(0, 2.0, 0), _root.size)
	_bubble.position = Vector2(clampf(p.x - _bubble.size.x / 2, 6, _root.size.x - _bubble.size.x - 6), p.y - _bubble.size.y - 4)


## In the corner of a card: the station where its tray waits, and how far the machine is.
func _draw_tray(j: Job, c: Control, pic: Control) -> void:
	var at := Vector2(c.size.x - 17, 17)
	c.draw_circle(at, 15, Color.WHITE, true, -1, true)
	pic.position = at - pic.size / 2
	if j.busy():
		c.draw_arc(at, 15, 0, TAU, 40, Ui.SOFT, 4.5, true)
		c.draw_arc(at, 15, -PI / 2, -PI / 2 + TAU * maxf(.02, j.progress()), 40, Color("ef4d7f"), 4.5, true)
	elif j.ready:
		c.draw_arc(at, 15 + sin(_time * 8), 0, TAU, 40, Color("2fae68"), 4.5, true)


func tick() -> void:
	_think()
	for x in _trays:
		if is_instance_valid(x[1]):
			x[1].queue_redraw()
	var dt := get_process_delta_time()
	_time += dt
	if _toast.visible:
		_toast_t -= dt
		_toast.visible = _toast_t > 0
		_toast.modulate.a = clampf(_toast_t * 6, 0, 1)
		_toast.reset_size()
		_toast.position = Vector2((_root.size.x - _toast.size.x) / 2, free_top() + 14)
	if _pulse and is_instance_valid(_pulse):
		_pulse.pivot_offset = _pulse.size / 2
		_pulse.scale = Vector2.ONE * (1 + .05 * sin(_time * 6))
	if _clock and game.mode == "rush":
		var t := _mmss(ceili(maxf(0, game.left)))
		if _clock_text.text != t:
			_clock_text.text = t
			if game.left < 10 and game.left > 0 and not game.paused:
				game.sfx.play("tick")
		_clock.material.set_shader_parameter("value", game.left / game.total)
		if game.hot:
			_clock.material.set_shader_parameter("fill", Color("ff6b8f"))


func _mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _tapped(f: Callable) -> Callable:
	return func():
		game.sfx.play("tap")
		f.call()


# ---- pictures of the options ----

func _sample(id: String) -> Dictionary:
	var f := Game.plain
	match id:
		"glossy": return f.call({"color": "bleu"})
		"clear": return f.call({"base": "clear", "color": "bleu"})
		"butter": return f.call({"base": "butter", "color": "jaune"})
		"glitter": return f.call({"base": "clear", "glitter": true})
		"beads": return f.call({"beads": true, "color": "jaune"})
		"dum": return f.call({}, "dum", "rose")
		"mini": return f.call({}, "mini", "jaune")
		"cat": return f.call({}, "cat", "orange")
		"pat": return f.call({}, "pat", "jaune")
		"star": return f.call({}, "star", "lilas")
		"skinclear": return f.call({"base": "clear", "glitter": true, "color": "bleu"}, "dum", null, true)
		"bow", "heart", "crown":
			var s: Dictionary = f.call({}, "cat", {"bow": "menthe", "heart": "jaune", "crown": "rose"}[id])
			s.charm = {"kind": id, "at": Rules.CHARM_AT[id]}
			return s
		"strass", "wax":
			var s: Dictionary = f.call({}, "cat" if id == "strass" else "dum", "bleu" if id == "strass" else "rose")
			s.strass = 7 if id == "strass" else 0
			s.wax = id == "wax"
			return s
	return f.call()


func _picture(o: Dictionary, size: float) -> Control:
	if o.group == "Couleurs":
		var d := Ui.dot(Rules.color(o.id), size * .72)
		var c := CenterContainer.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.custom_minimum_size = Vector2(size, size)
		c.add_child(d)
		return c
	return Ui.image(game.pics.of(_sample(o.id)), size)


# ---- home ----

func home() -> void:
	_fresh()
	_back = func(): get_tree().quit()
	var safe := _safe()
	var name_ := Ui.text("Squishy\nFactory", 58, Ui.INK, true)
	name_.add_theme_constant_override("line_spacing", -16)
	var sign_ := Ui.panel(Color.WHITE, 34, Vector4(28, 10, 28, 16), name_)
	sign_.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sign_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign_.resized.connect(func():
		sign_.pivot_offset = sign_.size / 2
		sign_.rotation_degrees = -2)
	var tip := Ui.tag("Appuie dessus, il adore ça.", Ui.YELLOW, 17)
	tip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_top = _padded(Ui.vbox(12, [sign_, tip]), Vector4(24, 28 + safe.x, 24, 0))
	_hold(_top, false, 430)
	var rush_: int = game.save.rush
	var row := Ui.hbox(10, [Ui.btn("Mode casual", "w", _tapped(game.casual), 17, 60),
		Ui.btn("Inventaire" + (" •" if game.save.is_new else ""), "w", _tapped(inventory), 17, 60),
		Ui.icon("off" if game.save.mute else "on", _sound, 60)])
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	_dock = _padded(Ui.vbox(10, [Ui.btn("Rush %d" % mini(rush_ + 1, Rules.RUSHES.size()) if rush_ else "Commencer", "", _tapped(map), 21, 62), row,
		Ui.hbox(8, [_mark("vibration", _small("Vibration", _tapped(vibration))), _version(version) if version else null])]), Vector4(20, 0, 20, 14 + safe.y))
	_hold(_dock, true, 430)


## The build number: a tap looks for a newer one and installs it.
func _version(id: String) -> Button:
	var b := _small(id + "  ·  mettre à jour", _tapped(game.update_tap))
	return _mark("version", b)


func _small(t: String, do: Callable) -> Button:
	var b := Ui.least(Ui.press(Ui.text(t, 13, Color(Ui.INK, .8)), Color(1, 1, 1, .28), 14, Vector4(12, 4, 12, 4), do), Vector2(0, 40))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Three vibrations to compare: one chooses, then presses the squishy that stays above.
func vibration() -> void:
	home()
	_back = home
	_base.remove_child(_dock)
	_dock.queue_free()
	var names := {"wave": ["Vague", "Une seule vibration qui monte et s'efface"], "grain": ["Grains", "Des petits grains très fins, serrés puis espacés"], "paste": ["Pâte", "Épaisse et irrégulière, comme du slime qui glisse"]}
	var row := Ui.hbox(8, Feel.KINDS.map(func(k):
		var b := _mark("feel_" + k, Ui.opt([Ui.text(names[k][0], 17)], game.feel.kind == k, _tapped(func():
			game.save.feel = k
			game.feel.kind = k
			game.store()
			vibration())))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return b))
	_dock = _padded(Ui.panel(Color.WHITE, 26, Vector4(14, 14, 14, 14), Ui.vbox(10, [
		Ui.text("Choisis, puis appuie longtemps sur le squishy", 16, Ui.INK, false, true), row,
		Ui.text(names[game.feel.kind][1], 15, Ui.INK, false, true), Ui.text(game.feel.report(), 12, Color(Ui.INK, .7), false, true),
		_mark("feel_ok", Ui.btn("Garder celle-ci", "", _tapped(home), 17))])), Vector4(16, 0, 16, 14 + _safe().y))
	_hold(_dock, true, 430)


func _padded(c: Control, pad: Vector4) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(pad.x))
	m.add_theme_constant_override("margin_top", int(pad.y))
	m.add_theme_constant_override("margin_right", int(pad.z))
	m.add_theme_constant_override("margin_bottom", int(pad.w))
	m.add_child(c)
	return m


func _sound() -> void:
	game.save.mute = not game.save.mute
	game.sfx.muted = game.save.mute
	game.store()
	home()


# ---- full pages ----

func _open(title: String, items: Array, back_: Callable, extra: Control = null) -> void:
	if _page:
		_page.queue_free()
	_back = back_
	var safe := _safe()
	var bg := ColorRect.new()
	bg.color = Ui.PINK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	bg.add_child(sc)
	var head := Ui.hbox(12, [Ui.icon("back", _tapped(back_)), Ui.text(title, 30, Ui.INK, true), extra])
	head.alignment = BoxContainer.ALIGNMENT_BEGIN
	var v := Ui.vbox(14, [head] + items)
	v.custom_minimum_size.x = minf(620, get_viewport().get_visible_rect().size.x - 32)
	v.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	var m := _padded(v, Vector4(0, 14 + safe.x, 0, 28 + safe.y))
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	_page = bg
	_root.add_child(bg)
	_root.move_child(_toast, -1)


func _close_page() -> void:
	_root.remove_child(_page)
	_page.queue_free()
	_page = null
	_back = _leave


func _left(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func map() -> void:
	game.clean()
	game.mode = "home"
	game.view = "home"
	_fresh()
	var parts := []
	for k in Rules.CHAPTERS.size():
		var c: Array = Rules.CHAPTERS[k]
		var row := Ui.hbox(8)
		for j in 5:
			row.add_child(_node(c[1] + j, j == 4))
		parts.append(Ui.panel([Color("3fd6cd"), Color("ffd34d"), Color("b9a4ff")][k], 28, Vector4(16, 14, 16, 18),
			Ui.vbox(12, [_left(Ui.text("Chapitre %d : %s" % [k + 1, c[0]], 20, Ui.INK, true)), row])))
	var later := Ui.vbox(4, [_left(Ui.text("À venir", 20, Ui.INK, true))])
	for i in Rules.LATER.size():
		later.add_child(_left(Ui.text("Chapitre %d : %s" % [Rules.CHAPTERS.size() + 1 + i, Rules.LATER[i]])))
	parts.append(Ui.panel(Color(1, 1, 1, .4), 28, Vector4(16, 14, 16, 18), later))
	_open("Les rushs", parts, game.home)


func _node(i: int, big: bool) -> Button:
	var lock: bool = i > game.save.rush
	var now: bool = i == game.save.rush
	var under: Control
	if lock:
		under = Ui.text("bloqué", 13, Color(Ui.INK, .6))
	elif now:
		under = Ui.text("à toi !", 13)
	else:
		under = Ui.stars(int(game.save.stars[i]) if i < game.save.stars.size() else 0, 15, Color("ef4d7f") if big else Color("ffab00"))
	var v := Ui.vbox(8, [Ui.text(str(i + 1), 24, Color(Ui.INK, .55) if lock else Ui.INK, true), under])
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := Ui.press(v, Color(1, 1, 1, .45) if lock else Ui.YELLOW if big else Color.WHITE, 18, Vector4(2, 8, 2, 8), _tapped(brief.bind(i)), 4.0 if now else 0.0)
	b.disabled = lock
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Ui.least(b, Vector2(0, 88))


func inventory() -> void:
	game.store()
	var parts := []
	var got := 0
	var wide := minf(620, get_viewport().get_visible_rect().size.x - 32)
	var cols := maxi(3, int(wide / 118))
	for g in Rules.GROUPS:
		parts.append(_left(Ui.text(g, 20, Ui.INK, true)))
		var grid := Ui.grid(cols)
		for o in Rules.OPTIONS:
			if o.group != g:
				continue
			var ok: bool = game.has(o.id)
			got += int(ok)
			var pic := _picture(o, 76)
			if not ok:
				pic.modulate = Color(0, 0, 0, .22)
			var fresh: bool = game.save.is_new.has(o.id)
			var card := Ui.panel(Ui.YELLOW if fresh else Color.WHITE if ok else Color(1, 1, 1, .4), 20, Vector4(4, 6, 4, 10),
				Ui.vbox(2, [pic, Ui.text(o.name if ok else "Rush %d" % o.rush, 14, Ui.INK, false, true), Ui.text("nouveau", 13, Color("c2185b")) if fresh else null]))
			card.custom_minimum_size.x = floorf((wide - (cols - 1) * 10) / cols)
			card.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(card)
		parts.append(grid)
	parts.append(Ui.text("D'autres options arrivent avec les prochains chapitres.", 16, Ui.INK, false, true))
	_open("Inventaire", parts, game.home, Ui.tag("%d sur %d" % [got, Rules.OPTIONS.size()]))
	game.save.is_new = []
	game.store()


func shelf() -> void:
	var parts := []
	if game.save.shelf.is_empty():
		parts.append(Ui.text("Elle est vide. Fabrique un squishy et garde-le ici.", 16, Ui.INK, false, true))
	else:
		var wide := minf(620, get_viewport().get_visible_rect().size.x - 32)
		var cols := maxi(3, int(wide / 118))
		var grid := Ui.grid(cols)
		for i in game.save.shelf.size():
			var b := Ui.press(Ui.image(game.pics.of(game.save.shelf[i]), 90), Color.WHITE, 20, Vector4(4, 8, 4, 8), func():
				_close_page()
				game.take_out(Squishy.new(game.save.shelf[i].duplicate(true)), i))
			grid.add_child(Ui.least(b, Vector2(floorf((wide - (cols - 1) * 10) / cols), 0)))
		parts.append(grid)
	_open("Mon étagère", parts, _close_page)


# ---- cards ----

func _card(items: Array, bg := Color.WHITE, back_ := Callable()) -> void:
	if _sheet:
		_root.remove_child(_sheet)
		_sheet.queue_free()
	_back = back_
	var shade := ColorRect.new()
	shade.color = Color(Ui.INK, .5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(c)
	var box := Ui.panel(bg, 32, Vector4(22, 22, 22, 24), Ui.vbox(14, items))
	box.custom_minimum_size.x = minf(400, get_viewport().get_visible_rect().size.x - 36)
	c.add_child(box)
	_sheet = shade
	_root.add_child(shade)
	_root.move_child(_toast, -1)
	Ui.pop(box)


func _facts(pairs: Array) -> Control:
	var row := Ui.hbox(10)
	for p in pairs:
		var b := Ui.panel(Ui.SOFT, 18, Vector4(8, 6, 8, 10), Ui.vbox(-2, [Ui.text(p[0], 28, Ui.INK, true), Ui.text(p[1], 14)]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return row


func brief(i: int) -> void:
	var r: Dictionary = Rules.RUSHES[i]
	var w := Rules.won_by(i).filter(func(o): return o.group != "Couleurs")
	var items := [Ui.text("%s %d" % ["Grand rush" if i % 5 == 4 else "Rush", i + 1], 30, Ui.INK, true)]
	if w:
		items += [Ui.text("Les clients veulent essayer :"), _picture(w[0], 180), Ui.text(w[0].name, 20, Ui.INK, true)]
	else:
		items += [Ui.image(game.pics.of(Game.plain()), 180), Ui.text("Du slime brillant, tout simple.")]
	items += [_facts([[str(int(r.orders)), "commandes"], [_mmss(r.time), "pour les faire"]]),
		Ui.btn("C'est parti", "", _tapped(game.rush.bind(i))), Ui.btn("Retour", "s", _tapped(map))]
	_card(items, Color.WHITE, map)


func pause(on: bool) -> void:
	if on:
		_card([Ui.text("Pause", 30, Ui.INK, true), Ui.btn("Reprendre", "", game.pause.bind(false)),
			Ui.btn("Recommencer", "s", _tapped(game.rush.bind(game.n))), Ui.btn("Quitter le rush", "s", _tapped(map))], Color.WHITE, game.pause.bind(false))
	elif _sheet:
		_root.remove_child(_sheet)
		_sheet.queue_free()
		_sheet = null
		_back = _leave


func win(st: int, news: Array) -> void:
	var care := roundi(game.cares.reduce(func(a, b): return a + b, 0.0) / game.cares.size() * 100)
	var items := [Ui.text("Rush %d réussi !" % (game.n + 1), 30, Ui.INK, true), Ui.stars(st, 60, Color("ffc400")),
		_facts([["%d %%" % care, "de soin"], [_mmss(game.left), "de reste"]])]
	if st < 3:
		items.append(Ui.text("Une étoile de plus avec 90 % de soin." if care < 90 else "Une étoile de plus en gardant un quart du temps.", 16, Ui.INK, false, true))
	items += [Ui.btn("Voir ce que tu gagnes" if news else "Continuer", "", reveal.bind(news) if news else map), Ui.btn("Rejouer", "s", _tapped(game.rush.bind(game.n)))]
	_card(items, Color.WHITE, map)
	_confetti()


func reveal(news: Array) -> void:
	var main := news.filter(func(o): return o.group != "Couleurs")
	var cols := news.filter(func(o): return o.group == "Couleurs")
	game.sfx.play("reveal")
	var opens := Factory.SHOPS.filter(func(x): return main and x.needs == main[0].id)
	var items := [Ui.text(("Le poste %s rejoint la chaîne !" if opens.size() == 1 else "Les postes %s rejoignent la chaîne !") % " et ".join(opens.map(func(x): return x.name)) if opens else "Nouvelle option" if main else "Nouvelles couleurs", 20 if opens else 16)]
	if main:
		items += [_picture(main[0], 190), Ui.text(main[0].name, 30, Ui.INK, true), Ui.text(main[0].tip, 16, Ui.INK, false, true)]
	if cols:
		var names := " et ".join(cols.map(func(o): return o.name.to_lower()))
		items += [Ui.hbox(14, cols.map(func(o): return Ui.dot(Rules.color(o.id), 70 if main else 90))), Ui.text(("Et deux couleurs : " if main else "") + names)]
	var last: bool = game.n + 1 >= Rules.RUSHES.size()
	if last:
		items.append(Ui.text("Bravo, toute l'usine est à toi !", 16, Ui.INK, false, true))
	else:
		items.append(Ui.btn("Rush suivant", "", func():
			var i := game.n + 1
			map()
			brief(i)))
	items += [Ui.btn("Essayer en casual", "w", _tapped(game.casual)), Ui.btn("Retour aux rushs", "w", _tapped(map))]
	_card(items, Ui.YELLOW, map)
	_confetti()


func lose() -> void:
	_card([Ui.text("Temps écoulé", 30, Ui.INK, true),
		Ui.text("%d commande%s sur %d. Tu y étais presque !" % [game.done, "s" if game.done > 1 else "", game.count], 16, Ui.INK, false, true),
		Ui.btn("Réessayer", "", _tapped(game.rush.bind(game.n))), Ui.btn("Retour aux rushs", "s", _tapped(map))], Color.WHITE, map)


func _confetti() -> void:
	var s := _root.size
	for i in 46:
		var c := ColorRect.new()
		c.color = Color(["ff5d9e", "ffe45c", "12bdb5", "8d6bf0", "ffffff"][i % 5])
		c.size = Vector2(10, 14)
		c.pivot_offset = c.size / 2
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.position = Vector2(randf() * s.x, -20)
		_sheet.add_child(c)
		var t := c.create_tween()
		t.tween_interval(randf() * .6)
		t.tween_property(c, "position", c.position + Vector2(randf_range(-40, 40), s.y + 60), randf_range(1.8, 2.8))
		t.parallel().tween_property(c, "rotation", randf_range(-9, 9), 2.4)
		t.tween_callback(c.queue_free)


# ---- workshop ----

func _leave() -> void:
	if game.mode == "rush":
		game.pause(true)
	else:
		game.home()


func workshop() -> void:
	_fresh()
	_back = _leave
	var safe := _safe()
	var casual: bool = game.mode == "casual"
	var bar := Ui.hbox(8)
	if casual:
		var shelf_ := Ui.press(Ui.text("Étagère", 16), Ui.YELLOW, 14, Vector4(14, 6, 14, 6), _tapped(shelf))
		var title := Ui.panel(Color.WHITE, 16, Vector4(10, 6, 10, 6), Ui.text("Mode casual", 18))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar = Ui.hbox(8, [Ui.icon("back", _tapped(game.home), 42), title, shelf_])
	else:
		_clock = Ui.gauge(42, Color.WHITE, Color("5fe0d8"), 16)
		_clock_text = Ui.text("", 18, Ui.INK, true)
		_count = Ui.text("", 18, Ui.INK, true)
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.over(_clock, _padded(Ui.hbox(0, [_clock_text, gap, _count]), Vector4(14, 0, 14, 0)))
		bar = Ui.hbox(8, [Ui.icon("pause", _leave, 42), _clock])
		_orders = Ui.hbox(7)
	if casual:
		_orders = Ui.hbox(7)
	_top = _padded(Ui.vbox(8, [bar, _orders]), Vector4(10, 8 + safe.x, 10, 0))
	_hold(_top, false, 620)
	_dock_box = Ui.vbox(10)
	var p := Ui.panel(Color.WHITE, 28, Vector4(12, 12, 12, 14 + safe.y), _dock_box)
	var st: StyleBoxFlat = p.get_theme_stylebox("panel")
	st.corner_radius_bottom_left = 0
	st.corner_radius_bottom_right = 0
	_dock = p
	_hold(p, true, 560)
	orders()
	dock()


func orders(served_ := false) -> void:
	if _orders == null:
		return
	for c in _orders.get_children():
		_orders.remove_child(c)
		c.queue_free()
	_trays = []
	var rush: bool = game.mode == "rush"
	if rush:
		_count.text = "%d / %d" % [game.done, game.count]
	for i in game.jobs.size():
		var j := game.jobs[i]
		var on: bool = i == game.sel
		var o: Dictionary = game.active[i] if rush else {}
		var pic: Control
		var under := ""
		if rush:
			pic = Ui.image(game.pics.of(Rules.spec_of(o)), 68)
			under = Rules.TYPES[o.type]
		elif j.blank():
			pic = Ui.text("+", 30, Ui.INK, true)
			under = "Plateau libre"
		else:
			pic = Ui.dot(j.color(), 42)
			under = Factory.shop(j.at).name
		if j.ready:
			under = "Prêt !"
		var b := Ui.press(Ui.vbox(-2, [pic, Ui.text(under, 14)]),
			Ui.YELLOW if served_ and on else Color("c4f2d4") if j.ready else Color.WHITE, 18, Vector4(6, 6, 6, 9), func():
				game.sfx.play("tap")
				if rush and game.leaving <= 0:
					toast(", ".join(Rules.words(o)), true, 2.6)
				game.pick(i), 3.0 if on else 0.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not j.blank():
			var over := Control.new()
			over.set_anchors_preset(Control.PRESET_FULL_RECT)
			over.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var small := Ui.emblem(j.at, 22)
			over.add_child(small)
			over.draw.connect(_draw_tray.bind(j, over, small))
			b.add_child(over)
			_trays.append([j, over])
		_orders.add_child(b)
	for i in 3 - game.jobs.size():   # a card keeps its size while the shop fills
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_orders.add_child(gap)
	_lay_out()


func served() -> void:
	orders(true)


func _mark(key: String, b: Button) -> Button:
	_marks[key] = b
	return b


func _bar(t: String) -> Control:
	_gauge = Ui.gauge(32, Ui.SOFT, Color("6fdcd6"), 16)
	if t:
		Ui.over(_gauge, Ui.text(t, 15))
	return _gauge


func gauge() -> void:
	if _gauge == null or game.view == "press":
		return
	var t := game.table
	var v := 0.0
	if game.job.busy():
		_gauge.material.set_shader_parameter("value", game.job.progress())
		return
	match game.place():
		"bowl":
			v = game.bowl.poured if game.view in ["vats", "colors"] else game.bowl.spread if game.view == "glitter" else game.bowl.mix
			if _keep and _keep.disabled and game.bowl.usable():
				Ui.off(_keep, false)
		"table":
			match t.stage:
				"roll": v = t.dough.roll
				"fill":
					v = t.amount / 1.1
					if _fold and _fold.disabled and t.amount > Rules.FILL - Rules.FILL_GOOD:
						Ui.off(_fold, false)
				"fold": v = float(t.done) / t.dough.n
		"mould":
			var m := game.mould
			v = m.amount / 1.1 if m.stage == "fill" else m.heat / Mould.HEAT if m.stage == "heat" else m.pulled
			if _fold and _fold.disabled and m.amount > Rules.FILL - Rules.FILL_GOOD:
				Ui.off(_fold, false)
	_gauge.material.set_shader_parameter("value", v)


func dock() -> void:
	if _dock_box == null or _dock == null:
		return
	for c in _dock_box.get_children():
		_dock_box.remove_child(c)
		c.queue_free()
	_gauge = null
	_fold = null
	_keep = null
	_marks = {}
	_pulse = null
	var items := []
	if game.view not in ["press", "shop"]:
		items.append(_line())
		var o = game.order()
		if o and game.n < GUIDED:
			items.append(Ui.flow(5, Rules.words(o).map(func(w): return Ui.tag(w))))
	match "busy" if game.view not in ["press", "shop"] and game.job.busy() else game.view:
		"busy": items += _busy_dock()
		"shop": items.append(Ui.text("Un client choisit dans le catalogue", 17))
		"start": items += _start_dock()
		"vats": items += _vats_dock()
		"colors": items += _colors_dock()
		"mixer": items += _mixer_dock()
		"glitter": items += _glitter_dock()
		"dumplings": items += _dumpling_dock()
		"moulds": items += _mould_dock()
		"charms": items += _charms_dock()
		"paint": items += _paint_dock()
		"wax": items += _wax_dock()
		"press": items += _press_dock()
	for i in items:
		if i:
			_dock_box.add_child(i)
	gauge()
	_hint()
	_lay_out()
	_lay_out.call_deferred()


## The line in small: where one is, and a tap goes there.
func _line() -> Control:
	if game.view == "start":
		return null
	var row := Ui.hbox(3)
	for id in ["start"] + Factory.LINES["foam" if game.job.foam else "slime"]:
		if not game.stage.where.has(id):
			continue
		var here: bool = id == game.view
		var pic := Ui.emblem(id, 30)
		row.add_child(_mark("to_" + id, Ui.press(Ui.hbox(5, [pic, Ui.text(Factory.shop(id).name, 15)]) if here else pic, Ui.SOFT if here else Color(1, 1, 1, 0), 18, Vector4(2, 5, 8 if here else 2, 5), game.send.bind(id))))
	return row


## The last row of a station: throw away, and send the belt on when it does not go by itself.
func _ways(bin := false) -> Control:
	var row := Ui.hbox(8)
	if bin:
		var b := Ui.btn("Jeter", "s", game.throw_away, 16)
		b.size_flags_stretch_ratio = .5
		row.add_child(b)
	if game.finished():
		row.add_child(_mark("next", Ui.btn("Servir" if game.after() == "press" and game.mode == "rush" else "Terminer" if game.after() == "press" else "Envoyer sur le tapis", "", game.advance, 16)))
	if row.get_child_count() == 0:
		row.free()
		return null
	return row


func _colors(on, do: Callable, prefix: String) -> Array:
	return game.colors().map(func(c): return _mark(prefix + c, Ui.color_opt(Rules.color(c), on == c, func():
		do.call(c)
		dock())))


## The bar while the finger pours.
func _pour_bar(say: String) -> Control:
	var b := _bar(say)
	_gauge.material.set_shader_parameter("fill", Color("ff9ccb"))
	return b


## A machine works on this tray: another one can be taken meanwhile.
func _busy_dock() -> Array:
	var out := [_bar("Le mixeur tourne tout seul" if game.job.turning >= 0 else "Ça cuit tout seul")]
	if game.free_tray() >= 0:
		out.append(_mark("other", Ui.btn("Une autre commande en attendant" if game.mode == "rush" else "Un autre plateau en attendant", "y", game.other, 16)))
	else:
		out.append(Ui.text("Les autres clients n'ont pas encore choisi" if game.jobs.size() == 1 else "Toutes tes machines tournent !"))
	return out


## The two lines, each on its side.
func _start_dock() -> Array:
	var slimes := ["pot", "dum"].filter(game.has).map(func(k): return "pot" if k == "pot" else "dumpling")
	var foams := Rules.FOAMS.filter(game.has).map(func(k): return Rules.TYPES[k].to_lower())
	var row := Ui.hbox(10)
	for x in [["foam", "Mousse", foams, Game.plain({}, "cat", "orange")], ["slime", "Slime", slimes, Game.plain({})]]:
		var b := _mark("go_" + x[0], Ui.press(Ui.vbox(0, [Ui.image(game.pics.of(x[3]), 76), Ui.text(x[1], 20, Ui.INK, true), Ui.text(", ".join(x[2]), 14)]),
			Ui.SOFT, 22, Vector4(8, 8, 8, 12), game.choose.bind(x[0] == "foam")))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return [Ui.text("On part sur quoi ?", 17), row]


func _vats_dock() -> Array:
	var b := game.bowl
	var choices := []
	for k in Rules.BASES:
		if game.has(k):
			choices.append(_mark("base_" + k, Ui.opt([Ui.text(Rules.BASES[k], 16)], b.fill.base == k, func():
				b.pour_base(k)
				dock())))
	return [_pour_bar("Garde le doigt sur le bol pour verser") if b.need == "base" else Ui.text("Choisis ton slime" if b.fill.base == null else "Et voilà, le bol est plein !"),
		Ui.flow(8, choices), _ways(b.fill.base != null)]


func _colors_dock() -> Array:
	var b := game.bowl
	return [_pour_bar("Dessine sur le slime avec le doigt") if b.need == "color" else Ui.text("Choisis une couleur" if b.fill.color == null else "Maintenant, il faut mélanger" if b.mix < 1 else "Belle couleur !"),
		Ui.flow(8, _colors(b.fill.color, b.pour_color, "color_")), _ways(true)]


func _mixer_dock() -> Array:
	var b := game.bowl
	var out := [_bar("Bien uniforme" if b.mix >= 1 else "Un beau marbré !" if b.kept else "Marbre-le à la main, ou laisse le mixeur faire")]
	if b.mix < 1:
		_keep = Ui.off(Ui.btn("Garder marbré", "y", _tapped(func():
			b.kept = true
			game._auto = .5
			dock()), 16), b.mix < Bowl.MARBLED or b.kept)
		out.append(Ui.hbox(8, [_keep, _mark("park", Ui.off(Ui.btn("Laisser au mixeur", "y", game.start_mixer, 16), b.kept))]))
	out.append(_ways(true))
	return out


func _glitter_dock() -> Array:
	var b := game.bowl
	var choices := []
	for k in ["glitter", "beads"]:
		if game.has(k):
			choices.append(_mark(k, Ui.opt([Ui.text("Billes" if k == "beads" else "Paillettes", 16)], b.fill[k], func():
				b.toggle_bits(k)
				dock())))
	var some: bool = b.fill.glitter or b.fill.beads
	return [_bar("Malaxe pour les faire entrer" if b.spread < 1 else "Bien réparties") if some else Ui.text("Qu'est-ce qu'on saupoudre ?"), Ui.flow(8, choices), _ways(true)]


func _dumpling_dock() -> Array:
	if game.piece:
		return [Ui.text("Ton dumpling est sur le plateau"), _ways(true)]
	var t := game.table
	var out := []
	match t.stage:
		"skin", "roll":
			out.append(Ui.text("Dans un pot, ou dans une pâte ?") if t.stage == "skin" else _bar("Frotte la pâte pour l'étaler"))
			var shapes := ["dum", "mini"].filter(game.has).map(func(k): return _mark("type_" + k, Ui.opt([Ui.text(Rules.TYPES[k], 15)], t.type == k, func():
				t.set_type(k)
				dock())))
			if t.stage == "skin" and game.bowl.usable():
				shapes.push_front(_mark("type_pot", Ui.opt([Ui.text("Slime en pot", 15)], false, _tapped(game._serve_tray))))
			if shapes.size() > 1:
				out.append(Ui.flow(8, shapes))
			var skins := _colors(t.skin.color if t.skin else null, func(c): t.set_skin(c, false), "skin_")
			if game.has("skinclear"):
				skins.append(_mark("skin_clear", Ui.opt([Ui.text("Translucide", 15)], t.skin != null and t.skin.clear, func():
					t.set_skin(null, true)
					dock())))
			out.append(Ui.flow(8, skins))
		"fill":
			var all := game.fillings()
			if all.is_empty() and t.fill == null:
				return [Ui.text("La pâte attend sa garniture : envoie du slime"), _ways(true)]
			out.append(Ui.text("Choisis une garniture" if t.fill == null else "Appuie longtemps, vise le vert"))
			var list := []
			for i in all.size():
				var f: Dictionary = all[i]
				var bits := [Ui.dot(Rules.color(f.color), 26), Ui.text(Rules.BASES[f.base] + (" + paillettes" if f.glitter else "") + (" + billes" if f.beads else ""), 15)]
				if game.mode == "rush":
					var tag := Ui.tag(str(int(f.get("portions", 2))), Ui.INK, 13)
					tag.get_child(0).add_theme_color_override("font_color", Color.WHITE)
					bits.append(tag)
				var on: bool = is_same(t.fill, f)
				list.append(_mark("stock_%d" % i, Ui.off(Ui.opt(bits, on, func():
					game.use_filling(i)
					dock()), t.amount > .02 and not on)))
			out.append(Ui.flow(8, list))
			out.append(_bar(""))
			_aim()
			var pour := _pour_btn("Garnir", t.fill == null)
			_fold = Ui.off(Ui.btn("Plisser", "", func():
				game.pouring = false
				game.sfx.play("tap")
				t.start_fold(), 16), t.amount <= .25)
			out.append(Ui.hbox(8, [pour, _mark("fold", _fold)]))
		"fold":
			out.append(_bar("Passe le doigt sur tous les points roses"))
	return out


func _aim() -> void:
	_gauge.material.set_shader_parameter("aim", Vector2(Rules.FILL - Rules.FILL_GOOD, Rules.FILL + Rules.FILL_GOOD) / 1.1)
	_gauge.material.set_shader_parameter("best", Vector2(Rules.FILL - Rules.FILL_BEST, Rules.FILL + Rules.FILL_BEST) / 1.1)


## A button that pours as long as it is held.
func _pour_btn(t: String, dead: bool) -> Button:
	var pour := Ui.off(Ui.btn(t, "y", Callable(), 16), dead)
	pour.button_down.connect(func(): game.pouring = true)
	pour.button_up.connect(func():
		if game.pouring:
			game.pouring = false
			game.stopped()
			dock.call_deferred())
	return _mark("pour", pour)


func _mould_dock() -> Array:
	if game.piece:
		return [Ui.text("Ton squishy est sur le plateau"), _ways(true)]
	var m := game.mould
	match m.stage:
		"pull": return [_bar("Tire sur le moule pour l'enlever")]
	var out := [Ui.text("Choisis un moule et une couleur" if m.stage == "pick" else "Verse la mousse, vise le vert")]
	if m.amount < .02:
		out.append(Ui.flow(8, Rules.FOAMS.filter(game.has).map(func(k): return _mark("mould_" + k, Ui.opt([Ui.text(Rules.TYPES[k], 15)], m.type == k, func():
			m.set_type(k)
			dock())))))
		out.append(Ui.flow(8, _colors(m.color, m.set_color, "foam_")))
	if m.stage == "pick":
		return out
	out.append(_bar(""))
	_aim()
	_fold = _mark("heat", Ui.off(Ui.btn("Au four", "", _tapped(func():
		game.pouring = false
		m.start_heat()), 16), m.amount <= .25))
	return out + [Ui.hbox(8, [_pour_btn("Verser", false), _fold]), _ways(true) if m.amount > .02 else null]


func _paint_dock() -> Array:
	var p := game.piece.paint
	var n := p.strokes.size()
	var pens := Paint.PENS.keys().map(func(k): return _mark("pen_" + k, Ui.color_opt(Color(Paint.PENS[k][0]), game.pen == k, func():
		game.pen = k
		game.sfx.play("tap")
		dock())))
	pens.append(Ui.off(Ui.opt([Ui.text("Effacer", 15)], false, _tapped(func():
		p.clear()
		dock())), n == 0))
	return [Ui.text("Dessine son visage avec le doigt" if n < Paint.NEED else "Encore un détail ?"), Ui.flow(4, pens), _ways(true)]


func _charms_dock() -> Array:
	var s := game.piece
	if s.spec.wax:
		return [Ui.text("Sous la cire, on ne colle plus rien"), _ways(true)]
	var tools := []
	for k in ["strass"] + Rules.CHARMS.keys() + [""]:
		if k == "" or game.has(k):
			tools.append(_mark("deco_" + k, Ui.opt([Ui.text(Rules.option(k).name if k else "Presser", 15)], game.deco == k, _tapped(func():
				game.deco = k
				dock()))))
	if s.spec.strass or s.spec.charm:
		tools.append(Ui.opt([Ui.text("Tout enlever", 15)], false, _tapped(func():
			s.clear_gems()
			dock())))
	var say := "Presse-le pour voir" if game.deco == "" else "Touche ton squishy pour coller des strass (%d)" % s.spec.strass.size() if game.deco == "strass" else "Touche l'endroit où le poser"
	return [Ui.text(say), Ui.flow(8, tools), _ways()]


func _wax_dock() -> Array:
	var on: bool = game.piece.spec.wax
	return [Ui.text("La croûte craquera quand on le pressera" if on else "Plonge-le dans la cire fondue"),
		Ui.hbox(8, [_mark("wax", Ui.off(Ui.btn("Enlever la cire" if on else "Plonger", "s" if on else "y", game.dip, 16), game._dip >= 0))]), _ways()]


func _press_dock() -> Array:
	if game.mode == "rush":
		return [Ui.text("Appuie fort pour craquer la cire !" if game.pet and game.pet.wax_on else "Presse-le bien pour le client !")]
	var again := _mark("again", Ui.btn("En faire un autre", "s", _tapped(game.again), 16))
	var other: Button
	if game.on_shelf >= 0:
		other = Ui.btn("Retirer", "s", _tapped(func():
			game.save.shelf.remove_at(game.on_shelf)
			game.store()
			game.again()
			shelf()), 16)
	else:
		other = Ui.btn("Garder", "", game.keep, 16)
	return [Ui.text("Presse autant que tu veux"), Ui.hbox(8, [again, other])]


# ---- what to touch next, for the chosen order ----

func hint_for(o: Dictionary) -> String:
	if game.view in ["press", "shop", "home"] or not game._ride.is_empty():
		return ""
	if game.job.busy():
		return "other" if game.free_tray() >= 0 else ""
	var t := game.table
	var g: Dictionary = o.fill
	match game.view:
		"start": return "go_foam" if o.type in Rules.FOAMS else "go_slime"
		"vats":
			return "base_" + g.base if game.bowl.fill.base != g.base else "" if game.bowl.need else "next"
		"colors":
			var c: String = g.color if g.color != null else "rose"
			return "color_" + c if game.bowl.fill.color != c else "" if game.bowl.need else "next"
		"mixer": return "next" if game.bowl.mixed() else ""
		"glitter":
			for k in ["glitter", "beads"]:
				if game.bowl.fill[k] != g[k]:
					return k
			return "next" if game.finished() else ""
		"wax": return "wax" if o.wax != game.piece.spec.wax else "next"
		"paint": return "next" if game.finished() else ""
		"charms":
			var few: bool = o.strass and game.piece.spec.strass.size() < Rules.STRASS_MIN
			if not few and (o.charm == null or game.piece.spec.charm != null and game.piece.spec.charm.kind == o.charm):
				return "next"
			var want := "deco_strass" if few else "deco_%s" % o.charm
			return want if want != "deco_" + game.deco else ""
		"moulds":
			if game.piece:
				return "next"
			var m := game.mould
			match m.stage:
				"pick": return "mould_" + o.type if m.type != o.type else "foam_" + o.skin.color
				"fill":
					if m.amount < .02 and m.type != o.type:
						return "mould_" + o.type
					if m.amount < .02 and m.color != o.skin.color:
						return "foam_" + o.skin.color
					return "heat" if m.amount > Rules.FILL - Rules.FILL_GOOD else "pour"
		"dumplings":
			if game.piece:
				return "next"
			if o.type == "pot":
				return "type_pot"
			match t.stage:
				"skin": return "type_" + o.type if t.type != o.type else "skin_clear" if o.skin.clear else "skin_" + o.skin.color
				"fill":
					if t.amount > Rules.FILL - Rules.FILL_GOOD:
						return "fold"
					if t.fill and (t.amount > .02 or Rules.fill_fits(t.fill, o)):
						return "pour"
					var all := game.fillings()
					for i in all.size():
						if Rules.fill_fits(all[i], o):
							return "stock_%d" % i
	return ""


func _hint() -> void:
	var o = game.order()
	if o and game.n < GUIDED:
		_pulse = _marks.get(hint_for(o))
