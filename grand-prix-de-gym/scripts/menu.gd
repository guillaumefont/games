class_name MenuScreen
extends Control
## The main menu, "le badge de championne" (Guillaume's pick, 2026-11-30): an athlete's badge hanging
## from a lanyard, with a live photo of the gymnast, her first name, her category (the difficulty),
## the leotard colours, and her four events. Tap an event to play it. No level choice: each
## apparatus starts at its highest open level. Laid out in a 720-wide portrait page, scaled to the
## window and centred (a column in landscape).

signal start_pressed
signal sound_pressed
signal training_pressed
signal update_pressed
signal update_check_pressed
signal choice_changed(what: String, value: Variant)

const DW := 720.0                   ## design width of the page
const DH := 1280.0                  ## shortest page height it is laid out for
const INK := Color("#1d2a4d")
const PINK := Color("#ff4f9a")
const PINK_DARK := Color("#c42c72")
const BLUE := Color("#1f4fb0")
const MUTED := Color("#5a6890")
const LABEL := Color("#8a95b5")
const NIGHT := Color("#0e1638")
const YELLOW := Color("#ffd23f")
const ROW := Color("#f5f8ff")
const ROW_LINE := Color("#d6e2fb")
## The difficulty, said as a competition category.
const CATS := ["Débutante", "Confirmée", "Experte", "Championne"]

var page := Control.new()
var photo_cam := Camera3D.new()     ## placed on the gymnast by Game while the menu is shown
var font_bold: Font
var font_semi: Font
var save := {}
var sound_on := true

var wardrobe: WardrobePanel
var _badge := PanelContainer.new()
var _dress: Button
var _dress_stars: Label
var _photo := SubViewport.new()
var _name := LineEdit.new()
var _cat: Button
var _swatches := HBoxContainer.new()
var _rows := VBoxContainer.new()
var _sound: Button
var _help := PanelContainer.new()
var _photo_box: SubViewportContainer
var _update: Button
var _version: Button


func _init() -> void:
	font_bold = _font("res://fonts/Fredoka-700.ttf")
	font_semi = _font("res://fonts/Fredoka-600.ttf")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	_build()
	resized.connect(_layout)
	draw.connect(_draw_back)


func _ready() -> void:
	# the photo shows the same 3D world as the game, from its own camera
	_photo.world_3d = get_viewport().world_3d
	photo_cam.fov = 34.0
	photo_cam.near = 0.05
	_photo.add_child(photo_cam)
	photo_cam.current = true


static func _font(path: String) -> Font:
	var f: Variant = load(path)
	return f if f is Font else ThemeDB.fallback_font


# ------------------------------------------------------------------ building

func _label(parent: Control, text: String, size: int, color: Color, bold := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_bold if bold else font_semi)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func _sb(bg: Color, radius: int, pad := 0, border := Color(0, 0, 0, 0), bw := 0, shadow := Color(0, 0, 0, 0), shadow_y := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	if shadow_y > 0:
		sb.shadow_color = shadow
		sb.shadow_offset = Vector2(0, shadow_y)
	sb.anti_aliasing = true
	return sb


func _button(parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _style_button(b: Button, sb: StyleBox, font_color: Color, size: int, font: Font) -> void:
	for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, font_color)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", size)


func _round(parent: Control, cb: Callable) -> Button:
	var b := _button(parent, cb)
	b.custom_minimum_size = Vector2(84, 84)
	_style_button(b, _sb(Color("#eef2fb"), 42), INK, 40, font_bold)
	return b


func _build() -> void:
	var strap := Lanyard.new()
	strap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strap.name = "Lanyard"
	page.add_child(strap)

	_badge.add_theme_stylebox_override("panel", _sb(Color.WHITE, 44, 0, Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0.35), 12))
	_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	page.add_child(_badge)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_badge.add_child(col)

	# blue band with the slot for the clip
	var band := PanelContainer.new()
	var bsb := _sb(BLUE, 0)
	bsb.corner_radius_top_left = 44
	bsb.corner_radius_top_right = 44
	bsb.content_margin_top = 56
	bsb.content_margin_bottom = 22
	band.add_theme_stylebox_override("panel", bsb)
	col.add_child(band)
	var bt := VBoxContainer.new()
	bt.add_theme_constant_override("separation", -4)
	band.add_child(bt)
	for l: Label in [_label(bt, "★  ATHLÈTE  ★", 24, YELLOW, false), _label(bt, "Grand Prix de Gym", 54, Color.WHITE)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var slot := Slot.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(slot)

	# photo, first name, category, leotards
	var who := MarginContainer.new()
	for side: String in ["left", "right"]:
		who.add_theme_constant_override("margin_" + side, 30)
	who.add_theme_constant_override("margin_top", 28)
	who.add_theme_constant_override("margin_bottom", 12)
	col.add_child(who)
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 26)
	who.add_child(wr)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _sb(PINK, 26, 7))
	wr.add_child(frame)
	var pc := SubViewportContainer.new()
	_photo_box = pc
	pc.stretch = true
	pc.custom_minimum_size = Vector2(200, 240)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pc)
	_photo.msaa_3d = Viewport.MSAA_4X
	pc.add_child(_photo)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 8)
	wr.add_child(info)
	_label(info, "GYMNASTE", 22, LABEL, false)
	_name.placeholder_text = "Ton prénom"
	_name.max_length = 14
	_name.add_theme_font_override("font", font_bold)
	_name.add_theme_font_size_override("font_size", 46)
	_name.add_theme_color_override("font_color", INK)
	_name.add_theme_color_override("font_placeholder_color", Color(LABEL, 0.8))
	_name.add_theme_color_override("caret_color", PINK)
	var nsb := _sb(Color(0, 0, 0, 0), 0)
	nsb.border_color = ROW_LINE
	nsb.border_width_bottom = 3
	nsb.content_margin_bottom = 2
	for st: String in ["normal", "focus", "read_only"]:
		_name.add_theme_stylebox_override(st, nsb)
	_name.text_submitted.connect(func(_t: String) -> void: _name.release_focus())
	_name.focus_exited.connect(func() -> void: choice_changed.emit("name", _name.text.strip_edges()))
	info.add_child(_name)
	_cat = _button(info, func() -> void: choice_changed.emit("diff", (int(save.diff) + 1) % Rules.DIFFS.size()))
	_cat.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var csb := _sb(Color("#fff4d6"), 20, 0, YELLOW, 3)
	csb.content_margin_left = 16
	csb.content_margin_right = 16
	csb.content_margin_top = 4
	csb.content_margin_bottom = 4
	_style_button(_cat, csb, INK, 28, font_bold)
	_swatches.add_theme_constant_override("separation", 10)
	info.add_child(_swatches)
	for c: String in Rules.COLORS:
		var sw := Swatch.new()
		sw.color = Color(c)
		sw.custom_minimum_size = Vector2(44, 44)
		sw.pressed.connect(func() -> void: choice_changed.emit("color", c))
		_swatches.add_child(sw)
	# her stars, and the way to what they open
	_dress = _button(info, func() -> void: wardrobe.open())
	_dress.custom_minimum_size.y = 54
	_style_button(_dress, StyleBoxEmpty.new(), Color.WHITE, 28, font_bold)
	var dr := HBoxContainer.new()
	dr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dr.alignment = BoxContainer.ALIGNMENT_CENTER
	dr.add_theme_constant_override("separation", 8)
	dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dress.add_child(dr)
	_label(dr, "Ma tenue", 28, Color.WHITE)
	dr.add_child(Wardrobe.StarRow.new(1, 1, 30.0))
	_dress_stars = _label(dr, "0", 28, Color.WHITE)

	# the four events
	var ev := MarginContainer.new()
	for side: String in ["left", "right"]:
		ev.add_theme_constant_override("margin_" + side, 24)
	ev.add_theme_constant_override("margin_top", 6)
	col.add_child(ev)
	var evc := VBoxContainer.new()
	evc.add_theme_constant_override("separation", 6)
	ev.add_child(evc)
	var cap := _label(evc, "MES ÉPREUVES", 22, LABEL, false)
	cap.custom_minimum_size.x = 0
	_rows.add_theme_constant_override("separation", 14)
	evc.add_child(_rows)
	for a: Dictionary in Rules.APPS:
		_rows.add_child(_event_row(a.id))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)

	# sound and help, at the bottom of the badge
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 22)
	var fm := MarginContainer.new()
	fm.add_theme_constant_override("margin_bottom", 6)
	fm.add_theme_constant_override("margin_top", 10)
	fm.add_child(foot)
	col.add_child(fm)
	_sound = _round(foot, func() -> void: sound_pressed.emit())
	var spk := SpeakerIcon.new()
	spk.menu = self
	spk.set_anchors_preset(Control.PRESET_FULL_RECT)
	spk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sound.add_child(spk)
	# free training: between the sound and the help, so the badge keeps its height
	var tr := _button(foot, func() -> void: training_pressed.emit())
	tr.text = "Entraînement"
	tr.custom_minimum_size = Vector2(330, 84)
	_style_button(tr, _sb(PINK, 42, 0, Color(0, 0, 0, 0), 0, PINK_DARK, 5), Color.WHITE, 38, font_bold)
	var q := _round(foot, func() -> void: _help.visible = true)
	q.text = "?"
	# the version, and a tap looks for a newer one (not on store builds: the store updates them)
	_version = _button(col, func() -> void: update_check_pressed.emit())
	_version.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_version.disabled = OS.has_feature("store")
	_style_button(_version, StyleBoxEmpty.new(), LABEL, 20, font_semi)
	_version.add_theme_color_override("font_disabled_color", LABEL)
	var vm := Control.new()
	vm.custom_minimum_size.y = 18
	vm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(vm)
	# a newer build was published while the game was open
	var um := MarginContainer.new()
	um.add_theme_constant_override("margin_top", 14)
	col.add_child(um)
	col.move_child(um, spacer.get_index())
	_update = _button(um, func() -> void: update_pressed.emit())
	_update.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_update.visible = false
	_style_button(_update, _sb(YELLOW, 30, 14, Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0.3), 6), INK, 28, font_bold)

	_build_help()
	wardrobe = WardrobePanel.new(self)
	wardrobe.choice_changed.connect(func(what: String, value: Variant) -> void: choice_changed.emit(what, value))
	page.add_child(wardrobe)


func _event_row(id: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 108)
	b.set_meta("app", id)
	b.pressed.connect(func() -> void:
		choice_changed.emit("app", id)
		start_pressed.emit())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18
	h.offset_right = -16
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var icon := ApparatusIcon.new()
	icon.kind = id
	icon.custom_minimum_size = Vector2(104, 74)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var n := _label(h, short_name(id), 44, INK, false)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_FILL
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 2)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.name = "Level"
	h.add_child(lv)
	var lt := _label(lv, "", 26, MUTED, false)
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lt.name = "Text"
	var md := Medal.new()
	md.custom_minimum_size = Vector2(0, 30)
	md.mouse_filter = Control.MOUSE_FILTER_IGNORE
	md.name = "Medal"
	lv.add_child(md)
	var play := PlayDisc.new()
	play.custom_minimum_size = Vector2(76, 76)
	play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(play)
	return b


func _build_help() -> void:
	_help.visible = false
	_help.add_theme_stylebox_override("panel", _sb(Color.WHITE, 40, 30, Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0.35), 12))
	_help.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_help.visible = false)
	page.add_child(_help)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_child(v)
	_label(v, "Comment jouer", 44, BLUE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for a: Dictionary in Rules.APPS:
		_label(v, short_name(a.id), 30, PINK)
		var t := _label(v, a.how, 23, INK, false)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = DW - 80 - 60
	_label(v, "Entraînement", 30, PINK)
	var tt := _label(v, Training.HOW, 23, INK, false)
	tt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tt.custom_minimum_size.x = DW - 80 - 60
	var ok := _label(v, "Touche pour fermer", 22, LABEL, false)
	ok.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ------------------------------------------------------------------ layout

## Scale of the page and the page's height in design units.
func _fit() -> Array:
	var s := minf(size.x / DW, size.y / DH)
	return [s, size.y / s] if s > 0.0 else [1.0, DH]


func _layout() -> void:
	var f := _fit()
	var s: float = f[0]
	var h: float = f[1]
	page.scale = Vector2(s, s)
	page.position = Vector2((size.x - DW * s) / 2.0, 0)
	page.size = Vector2(DW, h)
	# taller phones: bigger photo and event rows rather than an empty badge
	var extra := clampf(h - DH, 0.0, 360.0)
	_photo_box.custom_minimum_size = Vector2(200.0 + extra * 0.12, 240.0 + extra * 0.2)
	for row: Control in _rows.get_children():
		row.custom_minimum_size.y = 108.0 + extra * 0.12
	var top := clampf(h * 0.06, 56.0, 130.0)
	_badge.position = Vector2(36, top)
	_badge.size = Vector2(DW - 72, h - top - 32)
	var strap := page.get_node("Lanyard") as Control
	strap.position = Vector2(DW / 2.0 - 34, 0)
	strap.size = Vector2(68, top + 34)
	wardrobe.layout(h)
	_help.size = Vector2(DW - 80, 0)
	_help.reset_size()
	_help.size.x = DW - 80
	_help.position = Vector2(40, maxf(20.0, (h - _help.get_combined_minimum_size().y) / 2.0))
	queue_redraw()


func _draw_back() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(NIGHT, 0.6))


# ------------------------------------------------------------------ content

func refresh(s: Dictionary, new_build := 0, version := "dev", note := "") -> void:
	save = s
	_version.text = "Version " + version
	if not OS.has_feature("store"):
		_version.text += "  ·  " + (note if note != "" else "Chercher une mise à jour")
	_update.visible = new_build > 0
	_update.text = "Nouvelle version %d : touche pour relancer" % new_build
	_layout()
	if not _name.has_focus():
		_name.text = str(save.get("name", ""))
	var d := int(save.diff)
	_cat.text = "★".repeat(d + 1) + "  " + CATS[d]
	var n := Wardrobe.stars(save)
	_dress_stars.text = str(n)
	# yellow-ringed while something won has not been looked at yet
	var fresh_item := not Wardrobe.opened(int(save.get("seen_stars", 0)), n).is_empty()
	for st: String in ["normal", "hover", "pressed"]:
		_dress.add_theme_stylebox_override(st, _sb(PINK, 27, 0, YELLOW if fresh_item else PINK, 5, PINK_DARK, 4))
	wardrobe.refresh(save)
	for sw: Swatch in _swatches.get_children():
		sw.on = Color(save.color).is_equal_approx(sw.color)
		sw.queue_redraw()
	for row: Button in _rows.get_children():
		var id: String = row.get_meta("app")
		var lv := level_of(save, id)
		var best: Array = save.best[id]
		var fresh := lv == 0 and (best.is_empty() or best[0] == null or float(best[0]) <= 0.0)
		var txt := row.find_child("Text", true, false) as Label
		var md := row.find_child("Medal", true, false) as Medal
		txt.text = "Nouveau !" if fresh else "Niveau %d" % (lv + 1)
		txt.add_theme_color_override("font_color", PINK if fresh else MUTED)
		md.medal = medal_of(save, id)
		md.queue_redraw()
		var sb := _sb(Color("#fff4fa") if fresh else ROW, 26, 0, PINK if fresh else ROW_LINE, 4)
		for st: String in ["normal", "hover", "focus"]:
			row.add_theme_stylebox_override(st, sb)
		row.add_theme_stylebox_override("pressed", _sb(Color("#ffe3f0"), 26, 0, PINK, 4))


func set_sound(on: bool) -> void:
	sound_on = on
	for c in _sound.get_children():
		(c as Control).queue_redraw()


## Highest open level of an apparatus (0-based): where an event starts from the menu.
static func level_of(s: Dictionary, a: String) -> int:
	return clampi(int(s.unlocked[a]) - 1, 0, Rules.levels_of(a).size() - 1)


## Best medal won on any level of an apparatus: "or", "argent", "bronze" or "".
static func medal_of(s: Dictionary, a: String) -> String:
	var rank := {"": 0, "bronze": 1, "argent": 2, "or": 3}
	var out := ""
	var best: Array = s.best[a]
	for i in mini(best.size(), Rules.levels_of(a).size()):
		if best[i] == null or float(best[i]) <= 0.0:
			continue
		var m := Rules.medal(float(best[i]), Rules.max_d(a, i) + 10.0)
		if rank[m] > rank[out]:
			out = m
	return out


static func short_name(a: String) -> String:
	return {"vault": "Saut", "bars": "Barres", "floor": "Sol", "beam": "Poutre"}.get(a, a)


func _unhandled_key_input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not e.pressed or e.echo:
		return
	if (e as InputEventKey).keycode == KEY_ESCAPE and _help.visible:
		_help.visible = false
		get_viewport().set_input_as_handled()


func help_open() -> bool:
	return _help.visible


func close_help() -> void:
	_help.visible = false


# ------------------------------------------------------------------ small drawn pieces

## The pink striped strap with its metal clip.
class Lanyard extends Control:
	func _draw() -> void:
		var stripe := 26.0
		var y := 0.0
		var i := 0
		while y < size.y - 30.0:
			draw_rect(Rect2(0, y, size.x, minf(stripe, size.y - 30.0 - y)), PINK if i % 2 == 0 else Color("#ff73b0"))
			y += stripe
			i += 1
		var clip := StyleBoxFlat.new()
		clip.bg_color = Color(0, 0, 0, 0)
		clip.border_color = Color("#c7cfdd")
		clip.set_border_width_all(7)
		clip.set_corner_radius_all(8)
		draw_style_box(clip, Rect2(12, size.y - 44, size.x - 24, 40))


## The slot punched in the badge for the clip.
class Slot extends Control:
	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#d9deea")
		sb.set_corner_radius_all(9)
		draw_style_box(sb, Rect2(size.x / 2.0 - 50, -36, 100, 18))


## A round leotard colour; the chosen one gets a blue ring.
class Swatch extends Button:
	var color := Color.WHITE
	var on := false

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		var empty := StyleBoxEmpty.new()
		for st: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, empty)

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		if on:
			draw_circle(c, r, BLUE)
			draw_circle(c, r - 4.0, Color.WHITE)
			draw_circle(c, r - 8.0, color)
		else:
			draw_circle(c, r - 3.0, ROW_LINE)
			draw_circle(c, r - 5.0, color)


## The best medal of an event, as a small coin.
class Medal extends Control:
	var medal := ""

	func _draw() -> void:
		if medal == "":
			return
		var col: Color = {"or": YELLOW, "argent": Color("#cfd8e6"), "bronze": Color("#e09a5a")}[medal]
		var c := Vector2(size.x - 15.0, size.y / 2.0)
		draw_circle(c, 14.0, col.darkened(0.25))
		draw_circle(c + Vector2(0, -2), 12.0, col)


## The pink "play" disc at the end of each event.
class PlayDisc extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c + Vector2(0, 4), r - 2.0, PINK_DARK)
		draw_circle(c, r - 2.0, PINK)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -15), c + Vector2(17, 0), c + Vector2(-9, 15)]), Color.WHITE)


## The sound button's speaker, with waves when the sound is on, a cross when it is off.
class SpeakerIcon extends Control:
	var menu: MenuScreen

	func _draw() -> void:
		var c := size / 2.0 + Vector2(-8, 0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-16, -8), c + Vector2(-6, -8), c + Vector2(8, -20),
			c + Vector2(8, 20), c + Vector2(-6, 8), c + Vector2(-16, 8)]), INK)
		if menu == null or menu.sound_on:
			draw_arc(c + Vector2(10, 0), 10.0, -0.9, 0.9, 10, INK, 4.0, true)
			draw_arc(c + Vector2(10, 0), 19.0, -0.9, 0.9, 14, INK, 4.0, true)
		else:
			draw_line(c + Vector2(16, -9), c + Vector2(32, 9), PINK, 5.0, true)
			draw_line(c + Vector2(16, 9), c + Vector2(32, -9), PINK, 5.0, true)


## Simple pictures of the four apparatus, in a 90 x 64 box scaled to the control.
class ApparatusIcon extends Control:
	var kind := "vault"

	func _r(x: float, y: float, w: float, h: float, col: Color, k: float) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(minf(w, h) * k / 2.0))
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(x * k, y * k, w * k, h * k))

	func _poly(pts: Array, col: Color, k: float) -> void:
		var p := PackedVector2Array()
		for v: Vector2 in pts:
			p.append(v * k)
		draw_colored_polygon(p, col)

	func _draw() -> void:
		var k := minf(size.x / 90.0, size.y / 64.0)
		draw_set_transform(Vector2((size.x - 90.0 * k) / 2.0, (size.y - 64.0 * k) / 2.0))
		match kind:
			"vault":
				_r(14, 14, 62, 14, PINK, k)
				_poly([Vector2(40, 27), Vector2(50, 27), Vector2(50, 54), Vector2(40, 54)], BLUE, k)
				_r(24, 52, 42, 8, BLUE, k)
			"bars":
				_poly([Vector2(16, 22), Vector2(22, 22), Vector2(22, 62), Vector2(16, 62)], BLUE, k)
				_poly([Vector2(64, 6), Vector2(70, 6), Vector2(70, 62), Vector2(64, 62)], BLUE, k)
				_r(8, 21, 30, 6, PINK, k)
				_r(50, 5, 34, 6, PINK, k)
				_r(4, 58, 82, 5, YELLOW, k)
			"floor":
				_poly([Vector2(10, 58), Vector2(28, 24), Vector2(80, 24), Vector2(62, 58)], Color("#3b82f6"), k)
				var line := PackedVector2Array()
				for v: Vector2 in [Vector2(19, 53), Vector2(31, 29), Vector2(71, 29), Vector2(59, 53), Vector2(19, 53)]:
					line.append(v * k)
				draw_polyline(line, Color.WHITE, 2.5 * k, true)
				var star := PackedVector2Array()
				for i in 10:
					var a := -PI / 2.0 + i * PI / 5.0
					var r := 10.0 if i % 2 == 0 else 4.5
					star.append((Vector2(45, 13) + Vector2(cos(a), sin(a)) * r) * k)
				draw_colored_polygon(star, YELLOW)
			_:
				_r(4, 16, 82, 10, PINK, k)
				_poly([Vector2(20, 26), Vector2(27, 26), Vector2(22, 58), Vector2(14, 58)], BLUE, k)
				_poly([Vector2(63, 26), Vector2(70, 26), Vector2(76, 58), Vector2(68, 58)], BLUE, k)
				_r(2, 56, 86, 5, YELLOW, k)
		draw_set_transform(Vector2.ZERO)
