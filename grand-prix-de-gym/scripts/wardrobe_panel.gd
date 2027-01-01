class_name WardrobePanel
extends Control
## "Ma tenue": opened from the badge (MenuScreen). She turns slowly in front of a live mirror while
## you dress her; locked items show how many stars they take. Covers the page (720 wide).

signal choice_changed(what: String, value: Variant)

const PAD := 30.0

var cam := Camera3D.new()
var save := {}
var _menu: MenuScreen
var _card := PanelContainer.new()
var _view := SubViewport.new()
var _box := SubViewportContainer.new()
var _count: Label
var _note: Label
var _swatches: Array[MenuScreen.Swatch] = []
var _tiles: Array[Tile] = []
var _t := 0.0


func _init(menu: MenuScreen) -> void:
	_menu = menu
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", MenuScreen._sb(Color.WHITE, 40, int(PAD)))
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_card.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	menu._label(head, "Ma tenue", 46, MenuScreen.BLUE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(Wardrobe.StarRow.new(1, 1, 46.0))
	_count = menu._label(head, "0", 46, MenuScreen.INK)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", MenuScreen._sb(MenuScreen.PINK, 26, 7))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(frame)
	_box.stretch = true
	_box.custom_minimum_size.y = 250
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_box)
	_view.msaa_3d = Viewport.MSAA_4X
	_box.add_child(_view)

	_note = menu._label(v, "", 26, MenuScreen.PINK)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var colors := HBoxContainer.new()
	colors.alignment = BoxContainer.ALIGNMENT_CENTER
	colors.add_theme_constant_override("separation", 22)
	v.add_child(colors)
	for c: String in Rules.COLORS:
		var sw := MenuScreen.Swatch.new()
		sw.color = Color(c)
		sw.custom_minimum_size = Vector2(60, 60)
		sw.pressed.connect(func() -> void: choice_changed.emit("color", c))
		colors.add_child(sw)
		_swatches.append(sw)

	for kind: String in ["outfit", "hair"]:
		menu._label(v, {"outfit": "JUSTAUCORPS", "hair": "COIFFURE"}[kind], 22, MenuScreen.LABEL, false)
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 12)
		g.add_theme_constant_override("v_separation", 12)
		v.add_child(g)
		for it: Dictionary in Wardrobe.items(kind):
			var tile := Tile.new()
			tile.item = it
			tile.font = menu.font_semi
			tile.custom_minimum_size = Vector2(0, 142)
			tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tile.pressed.connect(_tap.bind(it))
			g.add_child(tile)
			_tiles.append(tile)

	var ok := menu._button(v, close)
	ok.text = "C'est bon !"
	ok.custom_minimum_size.y = 84
	menu._style_button(ok, MenuScreen._sb(MenuScreen.PINK, 28, 8, Color(0, 0, 0, 0), 0, MenuScreen.PINK_DARK, 6), Color.WHITE, 36, menu.font_bold)


func _ready() -> void:
	_view.world_3d = get_viewport().world_3d
	cam.fov = 30.0
	cam.near = 0.05
	_view.add_child(cam)
	cam.current = true


func _draw() -> void:
	draw_rect(Rect2(Vector2(-2000, 0), Vector2(size.x + 4000, size.y)), Color(MenuScreen.NIGHT, 0.75))


func layout(h: float) -> void:
	size = Vector2(MenuScreen.DW, h)
	_card.position = Vector2(30, 24)
	_card.size = Vector2(MenuScreen.DW - 60, h - 48)


func open() -> void:
	visible = true
	_t = 0.0
	refresh(save)
	choice_changed.emit("seen_stars", Wardrobe.stars(save))


func close() -> void:
	visible = false


## Turns around her, from the front to the back of her head (the bow is there) and back.
func film(pelvis: Vector3, dt: float) -> void:
	_t += dt
	var a := 0.85 - 1.15 * cos(_t * 0.5)
	var at := pelvis + Vector3(0, 0.2, 0)
	cam.look_at_from_position(at + Vector3(cos(a), 0.12, sin(a)) * 1.9, at)


func _tap(it: Dictionary) -> void:
	if Wardrobe.is_open(save, it):
		choice_changed.emit(it.kind, it.id)
	else:
		_note.text = Wardrobe.goal_text(Wardrobe.stars(save), it)


func refresh(s: Dictionary) -> void:
	save = s
	if not visible:
		return
	var n := Wardrobe.stars(s)
	_count.text = str(n)
	_note.text = Wardrobe.goal_text(n, Wardrobe.next_item(n))
	for sw in _swatches:
		sw.on = Color(s.color).is_equal_approx(sw.color)
		sw.queue_redraw()
	for tile in _tiles:
		tile.open = n >= int(tile.item.need)
		tile.worn = Wardrobe.item(tile.item.kind, s[tile.item.kind]).id == tile.item.id
		tile.color = Color(s.color)
		tile.queue_redraw()


## One thing to wear: its picture and name, or how many stars it takes.
class Tile extends Button:
	var item := {}
	var font: Font
	var open := false
	var worn := false
	var color := Color.WHITE

	## Half a leotard (the right side), mirrored to draw it whole; 0..1 in a square.
	const HALF := [Vector2(0.5, 0.16), Vector2(0.6, 0.06), Vector2(0.7, 0.08), Vector2(0.95, 0.6), Vector2(0.84, 0.66),
		Vector2(0.69, 0.36), Vector2(0.66, 0.6), Vector2(0.72, 0.74), Vector2(0.56, 0.96), Vector2(0.5, 0.96)]

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		for st: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _draw() -> void:
		draw_style_box(MenuScreen._sb(Color("#fff4fa") if worn else (MenuScreen.ROW if open else Color("#e9edf7")), 22, 0,
			MenuScreen.PINK if worn else MenuScreen.ROW_LINE, 5 if worn else 3), Rect2(Vector2.ZERO, size))
		var s := 94.0
		var at := Vector2((size.x - s) / 2.0, 8.0)
		var dim := 1.0 if open else 0.4
		if item.kind == "outfit":
			_leotard(at, s, dim)
		else:
			_accessory(at + Vector2(s, s) / 2.0, dim)
		var y := size.y - 14.0
		if open:
			draw_string(font, Vector2(4, y), item.name, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 23, MenuScreen.INK)
		else:
			var txt := str(item.need)
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 34.0
			var x := (size.x - w) / 2.0
			Wardrobe.draw_star(self, Vector2(x + 13.0, y - 9.0), 14.0)
			draw_string(font, Vector2(x + 34.0, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, MenuScreen.INK)
			_lock(at + Vector2(s, s) / 2.0)

	func _leotard(at: Vector2, s: float, dim: float) -> void:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var all: Array = HALF.duplicate()
		for i in range(HALF.size() - 2, 0, -1):
			all.append(Vector2(1.0 - HALF[i].x, HALF[i].y))
		for p: Vector2 in all:
			pts.append(at + p * s)
			uvs.append(p * (1.0 if item.id in ["arcenciel", "galaxie"] else 3.0))
		var tex := Wardrobe.texture(item.id, color)
		draw_colored_polygon(pts, Color(color if tex == null else Color.WHITE, dim), uvs, tex)
		pts.append(pts[0])
		draw_polyline(pts, Color(Color("#b9c3dc"), dim), 2.0, true)

	func _accessory(c: Vector2, dim: float) -> void:
		var pink := Color(MenuScreen.PINK, dim)
		var gold := Color(Color("#ffc928"), dim)
		match item.id:
			"chouchou":
				draw_arc(c, 24.0, 0, TAU, 32, Color(Color("#b9c3dc"), dim), 18.0, true)
				draw_arc(c, 24.0, 0, TAU, 32, Color(Color.WHITE, dim), 12.0, true)
			"noeud":
				for side: float in [-1.0, 1.0]:
					draw_colored_polygon(PackedVector2Array([c, c + Vector2(side * 40, -26), c + Vector2(side * 40, 18)]), pink)
					draw_colored_polygon(PackedVector2Array([c, c + Vector2(side * 24, 40), c + Vector2(side * 8, 42)]), pink)
				draw_circle(c, 10.0, Color(MenuScreen.PINK_DARK, dim))
			"fleur":
				for i in 5:
					var p := c + Vector2.from_angle(-PI / 2.0 + i * TAU / 5.0) * 22.0
					draw_circle(p, 17.0, Color(Color("#b9c3dc"), dim))
					draw_circle(p, 14.5, Color(Color.WHITE, dim))
				draw_circle(c, 13.0, gold)
			"couronne":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-38, 28), c + Vector2(-42, -22), c + Vector2(-20, 2), c + Vector2(0, -32),
					c + Vector2(20, 2), c + Vector2(42, -22), c + Vector2(38, 28)]), gold)
				for x: float in [-42.0, 0.0, 42.0]:
					draw_circle(c + Vector2(x, -32.0 if x == 0.0 else -22.0), 6.0, pink)

	func _lock(c: Vector2) -> void:
		draw_arc(c + Vector2(0, -6), 11.0, PI, TAU, 16, MenuScreen.MUTED, 6.0, true)
		draw_style_box(MenuScreen._sb(MenuScreen.MUTED, 7), Rect2(c + Vector2(-18, -6), Vector2(36, 28)))
		draw_circle(c + Vector2(0, 7), 4.5, Color.WHITE)
