# The Garage: pick the vehicle for each world, the paint, livery and rope colour. Visual
# only. A 3D stage shows the car turning on a plinth; below or beside it, four tabs and a
# scrolling grid of swatches. Items not owned yet can be tried on (the stage shows them);
# the bar under the stage offers to buy them with coins, or offers the paid pack.
extends BoxContainer

const Cosmetics = preload("res://scripts/cosmetics.gd")
const Store = preload("res://scripts/store.gd")
const Monetization = preload("res://scripts/monetization.gd")
const Wallet = preload("res://scripts/wallet.gd")
const Campaign = preload("res://scripts/campaign.gd")
const WorldView = preload("res://scripts/world_view.gd")
const CarSide = preload("res://scripts/car_side.gd")
const Art = preload("res://scripts/menu_art.gd")

const Paper = preload("res://scripts/paper.gd")
# written on the roadbook paper (see paper.gd)
const C_FG := Paper.INK
const C_MUTED := Paper.INK_SOFT
const C_ACCENT := Paper.INK
const C_COIN := Paper.COIN_INK
const Themes = preload("res://scripts/themes.gd")
const Settings = preload("res://scripts/settings.gd")
const TABS := ["body", "paint", "livery", "rope"]
const TAB_NAMES := { "body": "Vehicle", "paint": "Paint", "livery": "Livery", "rope": "Rope" }
const TAB_ICONS := { "body": "car", "paint": "paint", "livery": "livery", "rope": "rope" }

var menu     # the menu (card style, ui helpers)
var ui
var tab := "body"
var home := ""            # the world whose vehicle is on the stage
var staged := []          # what the stage shows now
var on_coins: Callable    # the menu's coin counter, refreshed after a purchase
var trying := {}          # slot -> id of a locked item being tried on
var buying := false       # a store purchase is open, waiting for its answer
var scroller              # menu.Scroller holding the grid
var stage: SubViewportContainer
var view: WorldView
var status: Label
var buy_btn: Button
var tab_btns := {}
var grid: GridContainer
var shop_box: VBoxContainer   # under the swatches: No ads, the Starter pack, coin packs

func setup(owner_menu, scroller_class) -> void:
	menu = owner_menu
	ui = menu.ui
	var tall: bool = ui.is_portrait()
	vertical = tall
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# the stage and the status bar under it
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.62 if tall else 1.0
	add_child(left)
	stage = SubViewportContainer.new()
	stage.stretch = true
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.world_3d = World3D.new()   # its own world: the race view behind the menu stays apart
	# the same antialiasing as the race view behind the menu: a different sample count
	# makes the phone compile every material's pipeline again, which stalls the opening
	vp.msaa_3d = Viewport.MSAA_DISABLED if int(Settings.get_opt("quality", Settings.default_quality())) == 0 else Viewport.MSAA_2X
	stage.add_child(vp)
	view = WorldView.new()
	vp.add_child(view)
	# the stage is a photo taped onto the page: a white border, a strip of tape at the top
	var photo := PanelContainer.new()
	var ps := Paper.box(Color("#fdfcf8"), Color.TRANSPARENT, 0, 7)
	ps.set_content_margin_all(10)
	photo.add_theme_stylebox_override("panel", ps)
	photo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.add_child(stage)
	left.add_child(photo)
	photo.draw.connect(func():
		Paper.draw_tape(photo, Vector2(26, 8), 92, 24, -0.6)
		Paper.draw_tape(photo, Vector2(photo.size.x - 26, 8), 92, 24, 0.55))
	# the print lies a little crooked on the page
	photo.rotation = deg_to_rad(-1.2)
	photo.resized.connect(func(): photo.pivot_offset = photo.size * 0.5)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.custom_minimum_size.y = 44
	status = ui._label("", 14, C_FG, ui.f_bold)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(status)
	buy_btn = ui.icon_button("spark", "Buy", "go", false, 44)
	buy_btn.pressed.connect(_buy)
	bar.add_child(buy_btn)
	left.add_child(bar)
	# tabs and the swatch grid
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(right)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	home = Campaign.menu_theme()
	for t in TABS:
		# portrait: icon above the name, so four tabs fit a phone's width
		var b: Button = ui.icon_button(TAB_ICONS[t], TAB_NAMES[t], "card", tall, 52 if tall else 44)
		if tall:
			b.custom_minimum_size.x = 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_tab.bind(t))
		tabs.add_child(b)
		tab_btns[t] = b
	right.add_child(tabs)
	grid = GridContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.add_child(grid)
	shop_box = VBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 8)
	list.add_child(shop_box)
	var pad := Control.new()
	pad.custom_minimum_size.y = 8
	list.add_child(pad)
	scroller = scroller_class.new()
	scroller.clip_contents = true
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.hold(list)
	right.add_child(scroller)
	_show_tab.call_deferred()

func _process(dt: float) -> void:
	if view and view.showroom_rig:
		view.turn_showroom(dt)

# ---------------------------------------------------------------- state
func shown(slot: String) -> String:
	if slot == "body":
		return trying.get(slot, Cosmetics.equipped_body(home))
	return trying.get(slot, Cosmetics.equipped(slot))

func _restage() -> void:
	if view.camera == null:
		return
	var w3d: World3D = view.get_viewport().world_3d
	if w3d.environment != view.env:
		w3d.environment = view.env
	var key := [shown("paint"), shown("livery"), shown("rope"), shown("body"), home]
	if key == staged:
		return   # same car as on the stage: switching tabs needn't rebuild it
	staged = key
	view.showroom(Cosmetics.look(key[0], key[1], key[2], key[3]), home)

func _set_tab(t: String) -> void:
	tab = t
	scroller.scroll = 0.0
	_show_tab()

func _show_tab() -> void:
	for t in tab_btns:
		ui.set_tile_on(tab_btns[t], t == tab)
	var cols := 3 if ui.is_portrait() else 3
	grid.columns = cols
	for ch in grid.get_children():
		ch.queue_free()
	for it in Cosmetics.items(tab):
		grid.add_child(_tile(it))
	if staged.is_empty():
		await get_tree().process_frame   # first open: show the screen, then build the stage
		if not is_inside_tree():
			return
	_restage()
	_update_status()
	_build_shop()

# the shop under the swatches (docs/monetization.md): what the player doesn't own yet
const SHOP := ["starter_pack", "remove_ads", "coins_s", "coins_m"]
func _build_shop() -> void:
	for ch in shop_box.get_children():
		ch.queue_free()
	if not Store.available():
		return
	var items: Array = SHOP.filter(func(id):
		if id == "starter_pack":
			return Monetization.starter_for_sale()
		return Store.consumable(id) or not Store.owns(id))
	if items.is_empty():
		return
	shop_box.add_child(ui._label("Shop", 15, C_FG, ui.f_bold))
	for id in items:
		var pr := Store.product(id)
		var icon := "coin" if Store.consumable(id) else "spark"
		var b: Button = ui.icon_button(icon, "%s  ·  %s" % [String(pr["name"]).to_upper(), Store.price(id)], "card", false, 44)
		b.set_meta("shop", id)
		b.tooltip_text = pr["desc"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			if buying:
				return
			buying = true
			status.text = "Opening the store..."
			Store.buy(id, func(res):
				buying = false
				if res == "ok" or res == "owned":
					_show_tab()
					status.text = "%s: thank you!" % pr["name"]
					if on_coins.is_valid():
						on_coins.call()
				else:
					status.text = { "cancelled": "Purchase cancelled.", "unavailable": "The store isn't open yet." }.get(res, "The purchase didn't go through. Try again later.")))
		shop_box.add_child(b)
		var d: Label = ui._label(pr["desc"], 12, C_MUTED)
		shop_box.add_child(d)

func _pick(it: Dictionary) -> void:
	if tab == "body":
		menu.vehicle_picked.emit(it["id"])   # a taste of its engine
	if tab == "body" and it["home"] != home:
		home = it["home"]   # the stage moves to that vehicle's world
		trying.erase("body")
	if Cosmetics.owned(tab, it):
		Cosmetics.equip(tab, it["id"])
		trying.erase(tab)
	else:
		trying[tab] = it["id"]
	_show_tab()

func _update_status() -> void:
	buy_btn.visible = false
	var it := Cosmetics.find(tab, shown(tab))
	if not trying.has(tab):
		status.text = "%s  ·  equipped" % it["name"]
		if tab == "body":
			status.text = "%s  ·  driven in %s" % [it["name"], Themes.get_theme(it["home"])["name"]]
		status.add_theme_color_override("font_color", C_FG)
		return
	status.add_theme_color_override("font_color", C_ACCENT)
	var u: Dictionary = it["unlock"]
	var l: Label = buy_btn.get_meta("label")
	if u.has("product"):
		var pr := Store.product(u["product"])
		status.text = "%s: part of the %s" % [it["name"], pr["name"]]
		buy_btn.get_meta("icon").kind = "spark"
		l.text = Store.price(u["product"]) if Store.available() else "Soon"
		buy_btn.disabled = not Store.available() or buying
		buy_btn.visible = true
		return
	if not Cosmetics.can_buy_yet(it):
		status.text = "Trying on %s. %s" % [it["name"], Cosmetics.requirement(it)]
		return
	var cost := Cosmetics.price(it)
	var short := cost - Wallet.coins()
	status.text = "Trying on %s" % it["name"] if short <= 0 else "Trying on %s. %d more coins needed" % [it["name"], short]
	l.text = "%d" % cost
	buy_btn.get_meta("icon").kind = "coin"
	buy_btn.disabled = short > 0
	buy_btn.visible = true

func _buy() -> void:
	var it := Cosmetics.find(tab, shown(tab))
	var u: Dictionary = it["unlock"]
	if u.has("product"):
		if buying:
			return
		buying = true
		buy_btn.disabled = true
		status.text = "Opening the store..."
		Store.buy(u["product"], _bought.bind(tab, it["id"], u["product"]))
		return
	if Cosmetics.buy(tab, it) == "ok":
		Cosmetics.equip(tab, it["id"])
		trying.erase(tab)
		_show_tab()
		status.text = "%s bought and equipped. %d coins left" % [it["name"], Wallet.coins()]
		if on_coins.is_valid():
			on_coins.call()

# the store's answer to a purchase (a real store answers after its own sheet closes)
func _bought(res: String, slot: String, id: String, product: String) -> void:
	buying = false
	if res == "ok" or res == "owned":
		Cosmetics.equip(slot, id)
		trying.erase(slot)
		_show_tab()
		status.text = "%s unlocked. Thank you!" % Store.product(product)["name"]
		return
	_update_status()
	status.text = { "cancelled": "Purchase cancelled.", "unavailable": "The store isn't open yet." }.get(res, "The purchase didn't go through. Try again later.")

# ---------------------------------------------------------------- tiles
func _tile(it: Dictionary) -> Button:
	var open := Cosmetics.owned(tab, it)
	var on: bool = it["id"] == shown(tab)
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 112 if ui.is_portrait() else 118)
	b.clip_contents = true
	menu._card_style(b, not open)
	if on:
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
			sb.border_color = C_ACCENT
			sb.set_border_width_all(3)
			b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 6; v.offset_right = -6; v.offset_top = 8; v.offset_bottom = -6
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw := Swatch.new()
	sw.slot = tab
	sw.item = it
	sw.body = Cosmetics.find("paint", shown("paint"))["color"]
	sw.dim = not open
	sw.custom_minimum_size = Vector2(0, 52)
	sw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sw)
	var name: Label = ui._label(it["name"], 13, C_FG if open else C_MUTED, ui.f_bold)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.clip_text = true
	v.add_child(name)
	var sub := ""
	var sub_col := C_MUTED
	if open:
		sub = "Equipped" if Cosmetics.is_equipped(tab, it) else ""
		sub_col = C_ACCENT
		if tab == "body" and sub == "":
			sub = Themes.get_theme(it["home"])["name"]
			sub_col = C_MUTED
	elif it["unlock"].has("product"):
		sub = Store.price(it["unlock"]["product"])
		sub_col = C_ACCENT
	elif not Cosmetics.can_buy_yet(it):
		sub = _short_req(it)
	else:
		sub = "%d coins" % Cosmetics.price(it)
		sub_col = C_COIN if Cosmetics.price(it) <= Wallet.coins() else C_MUTED
	var sl: Label = ui._label(sub, 11, sub_col, ui.f_med)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.autowrap_mode = TextServer.AUTOWRAP_OFF
	sl.clip_text = true
	v.add_child(sl)
	b.add_child(v)
	if not open:
		var lk := Art.Icon.new()
		lk.ink = true
		lk.col = Paper.INK_SOFT
		lk.kind = "lock" if not Cosmetics.can_buy_yet(it) or it["unlock"].has("product") else "coin"
		lk.custom_minimum_size = Vector2(22, 22)
		lk.position = Vector2(6, 6)
		lk.size = Vector2(22, 22)
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lk)
	b.pressed.connect(_pick.bind(it))
	return b

static func _short_req(it: Dictionary) -> String:
	var u: Dictionary = it["unlock"]
	if u.has("world"): return String(Campaign.CHAPTERS[u["world"]]["theme"]).capitalize() + " leg"
	return ""

# A small drawing of an item: a paint blob with its finish, a car from above wearing a
# livery, or a length of rope.
class Swatch extends Control:
	var slot := "paint"
	var item := {}
	var body := Color("#f2b134")
	var dim := false

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y)
		var a := 0.55 if dim else 1.0
		match slot:
			"paint":
				var col: Color = item["color"]
				var r := s * 0.42
				draw_circle(c, r, Color(col.darkened(0.35), a))
				draw_circle(c - Vector2(r, r) * 0.08, r * 0.86, Color(col, a))
				match String(item["finish"]):
					"gloss", "pearl":
						draw_circle(c + Vector2(-r * 0.35, -r * 0.35), r * 0.18, Color(1, 1, 1, 0.55 * a))
						if item["finish"] == "pearl":
							draw_arc(c, r * 0.7, -2.6, -0.6, 16, Color(1, 1, 1, 0.35 * a), r * 0.12, true)
					"metallic":
						for k in 6:
							var p := c + Vector2.from_angle(k * 2.1) * r * (0.2 + 0.1 * k)
							draw_circle(p, r * 0.05, Color(1, 1, 1, 0.5 * a))
					"chrome":
						draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.1), Vector2(r * 1.5, r * 0.12)), Color(0.05, 0.05, 0.06, 0.7 * a))
						draw_circle(c + Vector2(-r * 0.3, -r * 0.45), r * 0.15, Color(1, 1, 1, 0.8 * a))
					"neon":
						draw_arc(c, r * 1.06, 0, TAU, 40, Color(col, 0.5 * a), r * 0.14, true)
			"body":
				_draw_vehicle(String(item["id"]), a)
			"rope":
				var col: Color = item["color"]
				if col.a == 0.0:
					col = body
				var pts := PackedVector2Array()
				for k in 25:
					var t := k / 24.0
					pts.append(Vector2(lerpf(size.x * 0.12, size.x * 0.88, t), c.y + sin(t * TAU) * s * 0.12))
				draw_polyline(pts, Color(col, a), maxf(4.0, s * 0.1), true)
			"livery":
				# the car from above, nose to the right
				var w := minf(size.x * 0.8, s * 2.0)
				var h := w * 0.48
				var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
				var acc := Color("#1d2229") if body.get_luminance() > 0.62 else Color("#f4f1ea")
				draw_rect(r, Color(body, a))
				var x0 := r.position.x
				var y0 := r.position.y
				var lv := String(item["id"])
				match lv:
					"stripes":
						for z in [0.36, 0.56]:
							draw_rect(Rect2(Vector2(x0, y0 + h * z), Vector2(w, h * 0.09)), Color(acc, a))
					"number":
						draw_circle(Vector2(x0 + w * 0.17, c.y), h * 0.28, Color(acc, a))
					"flash":
						for k in 3:
							draw_rect(Rect2(Vector2(x0 + w * (0.1 + k * 0.08), y0 + h * (0.05 + k * 0.05)), Vector2(w * 0.6, h * 0.04)), Color(acc, a))
							draw_rect(Rect2(Vector2(x0 + w * (0.1 + k * 0.08), y0 + h * (0.91 - k * 0.05)), Vector2(w * 0.6, h * 0.04)), Color(acc, a))
					"twotone":
						draw_rect(Rect2(Vector2(x0, y0), Vector2(w * 0.53, h)), Color(acc, a))
					"checker":
						var sq := h / 6.0
						for row in 6:
							for k in 2:
								if (row + k) % 2 == 0:
									draw_rect(Rect2(Vector2(x0 + w * 0.8 + k * sq, y0 + row * sq), Vector2(sq, sq)), Color(Color("#1d2229"), a))
								else:
									draw_rect(Rect2(Vector2(x0 + w * 0.8 + k * sq, y0 + row * sq), Vector2(sq, sq)), Color(Color("#f4f1ea"), a))
					"bolt":
						draw_colored_polygon(PackedVector2Array([Vector2(x0 + w * 0.2, y0 + h * 0.3), Vector2(x0 + w * 0.55, y0 + h * 0.42),
							Vector2(x0 + w * 0.5, y0 + h * 0.55), Vector2(x0 + w * 0.8, y0 + h * 0.7), Vector2(x0 + w * 0.42, y0 + h * 0.6),
							Vector2(x0 + w * 0.47, y0 + h * 0.47)]), Color(acc, a))
					"glow":
						draw_rect(r.grow(2.0), Color(Color("#3ff2ff"), 0.9 * a), false, 3.0)
				# the glasshouse on top
				draw_rect(Rect2(Vector2(x0 + w * 0.3, y0 + h * 0.12), Vector2(w * 0.42, h * 0.76)), Color(Color("#1a2330"), a))
				if lv == "twotone":
					draw_rect(Rect2(Vector2(x0 + w * 0.3, y0 + h * 0.2), Vector2(w * 0.23, h * 0.6)), Color(acc, a))
				elif lv == "stripes":
					for z in [0.36, 0.56]:
						draw_rect(Rect2(Vector2(x0 + w * 0.3, y0 + h * z), Vector2(w * 0.23, h * 0.09)), Color(acc, a))

	# the vehicle from the side, nose to the right: the game's own model, flat-coloured
	func _draw_vehicle(id: String, a: float) -> void:
		var pr: Dictionary = CarSide.profile(id)
		var lo: Vector2 = pr["lo"]
		var hi: Vector2 = pr["hi"]
		var top := minf(hi.y, 86.0)   # the buggy's whip flag may poke out of the tile
		var k := minf(size.x * 0.9 / maxf(hi.x - lo.x, 1.0), size.y * 0.9 / top)
		var base := Vector2(size.x * 0.5 - (lo.x + hi.x) * 0.5 * k, size.y * 0.5 + top * k * 0.5)
		draw_line(base + Vector2(lo.x - 4.0, 0) * k, base + Vector2(hi.x + 4.0, 0) * k, Color(0, 0, 0, 0.25 * a), maxf(2.0, k * 3.0))
		draw_mesh(CarSide.mesh(id, body), null, Transform2D(Vector2(k, 0), Vector2(0, -k), base), Color(1, 1, 1, a))
