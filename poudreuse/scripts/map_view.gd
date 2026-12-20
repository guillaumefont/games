class_name MapView
extends Control
## The domain map, the game's home screen: the mountain from the valley (summit at the top,
## +x to the right), hill-shaded with its forests, the open pistes in their colours, and the
## closed ones still under cloud. Tap a piste to see its challenge, PLAY to ski it. When a
## run opens new pistes, `reveal` blows their clouds away.

signal play(id: String)

const REVEAL_TIME := 2.5
const PICK_PX := 44.0
const PIN_DOWN := 110.0

var domain: Domain
var progress: Progress
var selected := ""
var top_inset := 0.0
var _shade: ImageTexture
var _reveal := {}              # piste id -> seconds left
var _rect := Rect2()
var _card: PanelContainer
var _title: Label
var _sub: Label
var _info: Label
var _play: Button
var _build: Label
var _update: Button
var _update_note: Label
var updater: Updater

static var _shade_cache: ImageTexture


func setup(d: Domain, p: Progress) -> void:
	domain = d
	progress = p
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _shade_cache == null:
		_shade_cache = _hillshade(d)
	_shade = _shade_cache
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 36))
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)
	_title = UI.label("", 40, 800)
	_sub = UI.label("", 26, 600, UI.SOFT)
	_info = UI.label("", 28, 500)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 560
	v.add_child(_title)
	v.add_child(_sub)
	v.add_child(_info)
	_play = UI.button("SKI THERE")
	_play.pressed.connect(func(): play.emit(selected))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(_play)
	v.add_child(row)
	_build = UI.label(UI.build_name(str(ProjectSettings.get_setting("application/config/version", ""))), 20, 500, UI.SOFT)
	add_child(_build)
	# the update button (as Zinc's), under the card next to the build number
	_update = UI.button("CHECK FOR UPDATES", false)
	_update.custom_minimum_size = Vector2(0, 64)
	_update.add_theme_font_size_override("font_size", 22)
	_update.visible = Updater.available()
	_update.pressed.connect(_on_update)
	add_child(_update)
	_update_note = UI.label("", 20, 500, UI.SOFT)
	_update_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_update_note)
	resized.connect(_layout)
	select(_first_todo())
	_layout()


func _on_update() -> void:
	if updater:
		updater.tap()


func set_updater(u: Updater) -> void:
	updater = u
	u.changed.connect(_on_update_changed)


func _on_update_changed() -> void:
	_update.text = updater.label()
	_update_note.text = updater.note
	_layout()


func _first_todo() -> String:
	for p in domain.pistes:
		if progress.is_open(p.id) and not progress.done.has(p.id):
			return p.id
	return domain.pistes[0].id


func reveal(ids: Array) -> void:
	for id in ids:
		_reveal[id] = REVEAL_TIME
	if not ids.is_empty():
		select(ids[0])


func _process(dt: float) -> void:
	if _reveal.is_empty():
		return
	for id in _reveal.keys():
		_reveal[id] -= dt
		if _reveal[id] <= 0.0:
			_reveal.erase(id)
	queue_redraw()


func _layout() -> void:
	var w := size.x
	var card_h := 330.0
	var foot := 96.0 if _update.visible else 30.0
	_card.position = Vector2(30, size.y - card_h - foot)
	_card.size = Vector2(w - 60, card_h)
	_build.position = Vector2(34, size.y - 84)
	_update.position = Vector2(w - 30 - _update.get_combined_minimum_size().x, size.y - 82)
	_update.size = _update.get_combined_minimum_size()
	_update_note.position = Vector2(34, size.y - 56)
	_update_note.size = Vector2(_update.position.x - 50, 50)
	var top := 150.0 + top_inset
	var avail := Rect2(30, top, w - 60, size.y - top - card_h - foot - 40)
	var aspect := Domain.WIDTH / Domain.LENGTH
	var mw := minf(avail.size.x, avail.size.y * aspect)
	var mh := mw / aspect
	_rect = Rect2(avail.position.x + (avail.size.x - mw) * 0.5, avail.position.y + (avail.size.y - mh) * 0.5, mw, mh)
	queue_redraw()


func to_screen(x: float, z: float) -> Vector2:
	return _rect.position + Vector2((x + Domain.HALF) / Domain.WIDTH * _rect.size.x, z / Domain.LENGTH * _rect.size.y)


func select(id: String) -> void:
	selected = id
	var p := domain.piste(id)
	if p.is_empty():
		return
	var open := progress.is_open(id)
	_title.text = str(p.name)
	_title.add_theme_color_override("font_color", p.color if open else UI.SOFT)
	var state := "Done" if progress.done.has(id) else ("Open" if open else "Closed")
	var best := ""
	if progress.best.has(id):
		best = "  ·  best " + Run.clock(float(progress.best[id]))
	_sub.text = "%s piste  ·  %s%s" % [UI.LEVEL_NAME[p.level], state, best]
	if open:
		_info.text = Run.describe(p.challenge, p.gates.size())
	else:
		var from := []
		for q in domain.pistes:
			if id in q.unlocks:
				from.append(str(q.name))
		_info.text = "Hidden in the clouds. Meet the challenge on %s to open it." % " or ".join(from)
	_play.disabled = not open
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	var at := Vector2.INF
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		at = e.position
	elif e is InputEventScreenTouch and e.pressed:
		at = e.position
	if at == Vector2.INF or not _rect.grow(20).has_point(at):
		return
	var best := ""
	var bd := PICK_PX
	for p in domain.pistes:
		var z: float = p.z0
		while z <= float(p.z1):
			var d := to_screen(Domain.center_x(p, z), z).distance_to(at)
			if d < bd:
				bd = d
				best = p.id
			z += 10.0
	if best != "":
		select(best)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.PAPER)
	var f := UI.font(800)
	draw_string(f, Vector2(40, 82 + top_inset), "Poudreuse", HORIZONTAL_ALIGNMENT_LEFT, -1, 60, UI.INK)
	var n_open := progress.open.size()
	var n := domain.pistes.size()
	draw_string(UI.font(600), Vector2(42, 124 + top_inset), "Domain map  ·  %d of %d pistes open  ·  %d done" % [n_open, n, progress.done.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.SOFT)
	draw_texture_rect(_shade, _rect, false)
	# pistes: closed first (under the clouds), then open ones
	for pass_open in [false, true]:
		for p in domain.pistes:
			var open: bool = progress.is_open(p.id)
			if open != pass_open:
				continue
			_draw_piste(p, open)
	# clouds over closed pistes (and over pistes being revealed, fading)
	for p in domain.pistes:
		var a := 0.0
		if not progress.is_open(p.id):
			a = 1.0
		elif _reveal.has(p.id):
			a = _reveal[p.id] / REVEAL_TIME
		if a > 0.0:
			_draw_clouds(p, a)
	for k in domain.pistes.size():
		_draw_pin(domain.pistes[k], k + 1)
	# the lifts up the sides
	for l in Domain.LIFTS:
		var a := to_screen(l[0], l[1])
		var b := to_screen(l[0], maxf(l[2], 0.0))
		draw_line(a, b, Color(UI.INK, 0.7), 3.0, true)
		for k in 15:
			draw_circle(a.lerp(b, k / 14.0), 4.0, World.LIFT)


func _line(p: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var z: float = p.z0
	while z < float(p.z1):
		pts.append(to_screen(Domain.center_x(p, z), z))
		z += 10.0
	pts.append(to_screen(Domain.center_x(p, p.z1), p.z1))
	return pts


func _draw_piste(p: Dictionary, open: bool) -> void:
	var pts := _line(p)
	var w := 7.0 if p.level != "green" else 8.0
	if open:
		var sel: bool = p.id == selected
		draw_polyline(pts, Color.WHITE, w + (10.0 if sel else 5.0), true)
		draw_polyline(pts, p.color, w, true)
		if progress.done.has(p.id):
			var e := pts[pts.size() - 1]
			draw_circle(e, 16, Color.WHITE)
			draw_circle(e, 13, Color("3f9d4a"))
			draw_polyline(PackedVector2Array([e + Vector2(-6, 0), e + Vector2(-1, 5), e + Vector2(7, -5)]), Color.WHITE, 3.5)
	else:
		for k in range(0, pts.size() - 1, 2):
			draw_line(pts[k], pts[k + 1], Color(0.55, 0.6, 0.68), 4.0)


func _draw_clouds(p: Dictionary, a: float) -> void:
	var z: float = p.z0
	var k := 0
	var rise := (1.0 - a) * 30.0
	while z <= float(p.z1) + 10.0:
		var c := to_screen(Domain.center_x(p, z), z) + Vector2((Domain.rnd(k, 1, 7) - 0.5) * 24.0, -rise)
		var r := _rect.size.x * (0.045 + 0.02 * Domain.rnd(k, 2, 7))
		draw_circle(c + Vector2(0, 4), r * 1.05, Color(0.78, 0.84, 0.92, 0.5 * a))
		draw_circle(c, r, Color(1, 1, 1, 0.94 * a))
		draw_circle(c + Vector2(r * 0.7, r * 0.2), r * 0.7, Color(1, 1, 1, 0.94 * a))
		z += 55.0
		k += 1


func _draw_pin(p: Dictionary, n: int) -> void:
	var z: float = p.z0 + PIN_DOWN   # a little down the piste: several share the summit
	var c := to_screen(Domain.center_x(p, z), z)
	var open := progress.is_open(p.id)
	var col: Color = p.color if open else Color(0.6, 0.65, 0.72)
	var r := 22.0 if p.id == selected else 17.0
	draw_circle(c, r + 3.0, Color.WHITE)
	draw_circle(c, r, col)
	var f := UI.font(800)
	var s := str(n)
	var fs := int(r * 1.15)
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, c + Vector2(-tw * 0.5, fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Snow shaded by slope under a low sun from the left, forests as dark green dots.
static func _hillshade(d: Domain) -> ImageTexture:
	var w := 160
	var h := 280
	var px := Domain.WIDTH / w
	var hs := PackedFloat32Array()
	hs.resize((w + 1) * (h + 1))
	for j in h + 1:
		for i in w + 1:
			hs[j * (w + 1) + i] = d.height(-Domain.HALF + i * px, j * px)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.6, 0.55, -0.35).normalized()
	for j in h:
		for i in w:
			var a := hs[j * (w + 1) + i]
			var b := hs[j * (w + 1) + i + 1]
			var c := hs[(j + 1) * (w + 1) + i]
			var nrm := Vector3(a - b, px, a - c).normalized()
			var l := clampf(nrm.dot(light) * 1.3, 0.0, 1.0)
			var g := d.groom_any(-Domain.HALF + (i + 0.5) * px, (j + 0.5) * px)
			var col := Color(0.74, 0.8, 0.9).lerp(Color(1, 1, 1), l)
			col = col.lerp(Color(0.97, 0.98, 1.0), g * 0.6)
			img.set_pixel(i, j, col)
	for t in d.trees():
		var i := int((t.x + Domain.HALF) / px)
		var j := int(t.y / px)
		if i >= 0 and i < w and j >= 0 and j < h:
			img.set_pixel(i, j, img.get_pixel(i, j).lerp(World.FIR, 0.75))
	return ImageTexture.create_from_image(img)
