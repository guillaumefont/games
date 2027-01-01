class_name Ui
extends RefCounted
## The menus' racing look (Guillaume, 2026-12-06: "functional, but nothing to do with racing"):
## the same family as the Festival HUD. White italic type floating over the dimmed track, slanted
## chips like livery stripes, one accent colour (the player's car paint, orange by default),
## a chequered flag edge, and the logo.

## The accent of the HUD and menus: the paint of the player's car (orange by default).
static var accent := Color("#ff7a1a")

static var _italic: FontVariation


## Menu ink: white on the dark palette, near-black on the light one (`Home.is_dark`).
static func ink(a := 1.0) -> Color:
	return Color(Color.WHITE if Home.is_dark() else Home.INK, a)


## The accent as menu text (Guillaume, 2026-12-08, the car pick in yellow on the light page: "That's
## hard to read"): the paint, darkened on the light page (lightened on the dark one) until it stands
## out from the page by at least `ratio` (WCAG contrast: 4.5 for text, 3 for bars and marks). Keeps
## its hue, so a yellow car still reads as yellow-ish; a white car on the light page turns grey.
static func accent_on_page(ratio := 4.5) -> Color:
	return readable(accent, page(), ratio)


## The menus' page colour, roughly (its darker parts), to measure contrast against.
static func page() -> Color:
	return Color("#1a1c20") if Home.is_dark() else Color("#dcd9d2")


## The accent for bars and marks on the page (a lower contrast is enough for shapes).
static func accent_mark() -> Color:
	return accent_on_page(3.0)


## The menu buttons' colour: the stripe's, so grey for a white or black car (Guillaume, 2027-01-01:
## "Make the buttons grey as well") where the accent stays orange.
static func button_fill() -> Color:
	return Garage.stripe_for(Garage.paint())


## The same for a text button or a mark on the page (see `accent_on_page`). A white or black car's is the
## page's ink: grey text beside the other rows looks disabled.
static func button_on_page(ratio := 4.5) -> Color:
	return ink() if button_fill() != Garage.paint() else accent_on_page(ratio)


## Title rules and garage ratings: the accent, or the stripe's grey for a white or black car, stepped until
## it reads on the page (Guillaume, 2027-01-01, asked if he wanted those grey too: "Yes").
static func bar_on_page() -> Color:
	return readable(button_fill(), page(), 3.0)


## Text and marks drawn on a solid button: ink on a light paint (yellow, light grey), white on a dark one.
static func on_button() -> Color:
	return Home.INK if button_fill().get_luminance() > 0.55 else Color.WHITE


## `c` stepped towards black (on a light `bg`) or white (on a dark one) until its contrast with `bg`
## reaches `ratio`.
static func readable(c: Color, bg: Color, ratio: float) -> Color:
	var dark_bg := bg.get_luminance() < 0.5
	var out := Color(c, 1.0)
	for i in 40:
		if contrast(out, bg) >= ratio:
			break
		out = out.lightened(0.06) if dark_bg else out.darkened(0.06)
	return Color(out, c.a)


## WCAG contrast ratio of two colours (1 to 21).
static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
static var _italic_med: FontVariation


static func italic() -> FontVariation:
	if _italic == null:
		_italic = FontVariation.new()
		_italic.base_font = load("res://fonts/ChakraPetch-Bold.ttf")
		_italic.variation_transform = Transform2D(Vector2(1, 0.22), Vector2(0, 1), Vector2.ZERO)  # FreeType reads x_axis.y as the slant
	return _italic


static func italic_med() -> FontVariation:
	if _italic_med == null:
		_italic_med = FontVariation.new()
		_italic_med.base_font = load("res://fonts/ChakraPetch-Medium.ttf")
		_italic_med.variation_transform = Transform2D(Vector2(1, 0.18), Vector2(0, 1), Vector2.ZERO)
	return _italic_med


## A parallelogram `r` slanted by `k` pixels (top edge shifted right).
## The screen's safe insets (notch / camera cutout, rounded corners, system bars) in UI units:
## x = top, y = bottom. Phones only (a desktop's safe area is the work area, not the window).
## Zero when the device reports none; callers keep their own minimum margins on top of this.
## Guillaume, 2026-12-07: "Put the time a bit below because of the notch".
static func safe_insets(vp: Viewport) -> Vector2:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return Vector2.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var v := vp.get_visible_rect().size
	if win.y <= 0.0 or v.y <= 0.0:
		return Vector2.ZERO
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector2.ZERO
	var wp := Vector2(DisplayServer.window_get_position())
	var k := v.y / win.y  # pixels to UI units
	var top := clampf(safe.position.y - wp.y, 0.0, win.y * 0.25)
	var bottom := clampf(wp.y + win.y - safe.end.y, 0.0, win.y * 0.25)
	return Vector2(top, bottom) * k


static func slant(r: Rect2, k: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y)])


## Text with a soft drop shadow, the HUD's way.
static func shadow_label(l: Label) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


## Drawn behind a menu button (show_behind_parent): the slanted chip.
class Chip:
	extends Control
	var primary := false
	## The screen's main action (`Hud.go_button`): a solid slanted block in the accent.
	var cta := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var b := get_parent() as Button
		for sig in ["mouse_entered", "mouse_exited", "button_down", "button_up", "focus_entered", "focus_exited"]:
			b.connect(sig, queue_redraw)

	## The main menu's rows, for every screen (2026-12-08, "Make them coherent"): Carbon = a thin rule
	## above, a soft lift and an accent bar when hovered or focused; Livery = a solid band (ink on the
	## light page, cream on the dark one), the primary in the accent.
	func _draw() -> void:
		var b := get_parent() as Button
		var r := Rect2(Vector2.ZERO, size)
		var off := b.disabled
		var lit := (b.is_hovered() or b.has_focus()) and not off
		var down := b.button_pressed or (b.get_draw_mode() == BaseButton.DRAW_PRESSED)
		var dark := Home.is_dark()
		var fg := Color.WHITE if dark else Home.INK
		if cta:
			_draw_cta(r, off, lit, down, fg)
		elif Home.is_carbon():
			draw_rect(Rect2(0, 0, r.size.x, 1.0), Color(fg, 0.14 if dark else 0.2))
			if lit or down:
				draw_rect(Rect2(0, 1, r.size.x, r.size.y - 1), Color(fg, 0.1 if down else 0.05))
			if lit or (primary and not off):
				draw_rect(Rect2(0, r.size.y * 0.22, 4, r.size.y * 0.56), Color(Ui.button_on_page(3.0), 1.0 if lit else 0.6))
		else:
			var c := Ui.button_fill() if primary else (Home.INK if not dark else Home.CREAM)
			if off:
				c = Color(c, 0.5)
			elif down:
				c = c.darkened(0.15)
			elif lit:
				c = c.lightened(0.08) if not dark else c.darkened(0.06)
			draw_rect(r, c)
			if b.has_focus() and not off:
				draw_rect(r.grow(3), Ui.button_fill() if not primary else fg, false, 2.0)

	## Guillaume, 2026-12-09, on the car pick's "Race with the Proto" (a thin text row): "The play
	## button should be much more obvious. And maybe on the right side". A full accent block with a
	## hard offset shadow (like the class tabs), white or ink text by the paint's brightness, and a
	## pair of chevrons pointing on.
	func _draw_cta(r: Rect2, off: bool, lit: bool, down: bool, fg: Color) -> void:
		var k := r.size.y * 0.28
		var body := Rect2(r.position + (Vector2(3, 4) if down else Vector2.ZERO), r.size - Vector2(6, 6))
		var c := Ui.button_fill()
		if off:
			c = Color(fg, 0.16)
		elif down:
			c = c.darkened(0.12)
		elif lit:
			c = c.lightened(0.1)
		if not down:
			draw_colored_polygon(Ui.slant(Rect2(body.position + Vector2(5, 6), body.size), k), Color(0, 0, 0, 0.28 if not off else 0.1))
		draw_colored_polygon(Ui.slant(body, k), c)
		var on := Ui.on_button() if not off else Color(fg, 0.4)
		# chevrons at the right end
		var h := body.size.y * 0.3
		var cx := body.end.x - k - h * 1.6
		var cy := body.get_center().y
		for i in 2:
			var x := cx + i * h * 0.75
			draw_polyline(PackedVector2Array([Vector2(x - h * 0.35, cy - h * 0.6), Vector2(x + h * 0.25, cy), Vector2(x - h * 0.35, cy + h * 0.6)]), Color(on, 0.55 + 0.45 * i), maxf(3.0, h * 0.24), true)
		var b := get_parent() as Button
		if b.has_focus() and not off and not b.is_hovered():
			draw_polyline(Ui.slant(body.grow(4), k) + PackedVector2Array([Ui.slant(body.grow(4), k)[0]]), fg, 2.0, true)


## The SKIDIT logo: heavy italic letters, an accent racing stripe through them, two tyre marks
## sweeping out from under the word, and a chequered flag tab.
class Logo:
	extends Control
	var tagline := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Ui.draw_logo(self, Rect2(Vector2.ZERO, size), tagline)


## `word`: "SKIDIT", or "S" for the app icon. `mono`: one colour (Android's themed icon).
static func draw_logo(ci: CanvasItem, box: Rect2, tagline := "", word := "SKIDIT", mono := false) -> void:
	var font := italic()
	var fs := int(box.size.y * 0.62)
	var tw := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw > box.size.x * 0.92:
		fs = int(fs * box.size.x * 0.92 / tw)
		tw = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x0 := box.position.x + (box.size.x - tw) / 2.0
	var base := box.position.y + box.size.y * 0.62
	var cap := fs * 0.72
	# tyre marks: two curves sweeping in from the left, under the word
	for k in 2:
		var pts := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			var x := lerpf(box.position.x + box.size.x * 0.02, x0 + tw * 0.8, t)
			var y := base + fs * (0.2 + 0.09 * k) - sin(t * PI * 0.9) * fs * 0.18 + t * t * fs * 0.06
			pts.append(Vector2(x, y))
		ci.draw_polyline(pts, Color(1, 1, 1, 0.5) if mono else Color(0.04, 0.04, 0.05, 0.55 - k * 0.12), fs * 0.06, true)
	# the racing stripe: a slanted accent band through the lower half of the letters
	var band := Rect2(x0 - fs * 0.35, base - cap * 0.42, tw + fs * 0.6, cap * 0.3)
	ci.draw_colored_polygon(slant(Rect2(band.position + Vector2(4, 5), band.size), band.size.y * 0.6), Color(0, 0, 0, 0.3))
	ci.draw_colored_polygon(slant(band, band.size.y * 0.6), Color(1, 1, 1, 0.6) if mono else accent)
	# the word, with a deep shadow
	if not mono:
		ci.draw_string(font, Vector2(x0 + fs * 0.05, base + fs * 0.07), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.5))
		ci.draw_string_outline(font, Vector2(x0, base), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, fs / 14), Color("#16181d"))
	ci.draw_string(font, Vector2(x0, base), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# chequered tab trailing off the end of the stripe
	var cs := band.size.y / 2.0
	var cx := band.end.x + cs * 0.4
	for row in 2:
		for col in 4:
			var r := Rect2(cx + col * cs - row * cs * 0.6 + cs * 0.6, band.position.y + row * cs, cs, cs)
			var a := 1.0 - col * 0.22
			if (row + col) % 2 == 0 or not mono:
				ci.draw_colored_polygon(slant(r, cs * 0.6), Color(1, 1, 1, a) if (row + col) % 2 == 0 else Color(0.08, 0.08, 0.1, a))
	if tagline != "":
		var ts := maxi(14, int(fs * 0.16))
		var f2 := italic_med()
		var w2 := f2.get_string_size(tagline, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		ci.draw_string(f2, Vector2(box.position.x + (box.size.x - w2) / 2.0 + 2, base + fs * 0.5 + 2), tagline, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(0, 0, 0, 0.45))
		ci.draw_string(f2, Vector2(box.position.x + (box.size.x - w2) / 2.0, base + fs * 0.5), tagline, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(1, 1, 1, 0.85))


## A strip of chequered flag that fades out to the right.
class Checker:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cs := size.y / 2.0
		var n := int(size.x / cs)
		for col in n:
			var a := clampf(1.0 - float(col) / n * 1.4, 0.0, 1.0)
			for row in 2:
				var c := Color(1, 1, 1, a * 0.9) if (row + col) % 2 == 0 else Color(0.06, 0.06, 0.08, a * 0.7)
				draw_colored_polygon(Ui.slant(Rect2(col * cs - row * cs * 0.5 + cs * 0.5, row * cs, cs, cs), cs * 0.5), c)


## A circuit's outline, as on a map.
class TrackThumb:
	extends Control
	var pts := PackedVector2Array()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if pts.size() < 3:
			return
		var lo := pts[0]
		var hi := pts[0]
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var span := hi - lo
		var sc := minf((size.x - 8.0) / maxf(span.x, 1.0), (size.y - 8.0) / maxf(span.y, 1.0))
		var off := (size - span * sc) / 2.0
		var line := PackedVector2Array()
		for i in range(0, pts.size(), 2):
			line.append((pts[i] - lo) * sc + off)
		line.append(line[0])
		var sh := PackedVector2Array()
		for p in line:
			sh.append(p + Vector2(1.5, 2.5))
		if Home.is_dark() and Home.is_carbon():
			draw_polyline(sh, Color(0, 0, 0, 0.4), 5.0, true)
		# on the page (Carbon) the page's ink; on a Livery row the row's (ink rows on light, cream on dark)
		var c := Ui.ink() if Home.is_carbon() else (Home.INK if Home.is_dark() else Color.WHITE)
		draw_polyline(line, c, 3.5, true)
		draw_circle(line[0], 4.5, Ui.accent)


## The player's car, big, nose up, as in a showroom: a light pool under it, turning wheels.
class CarView:
	extends Control
	var model := 0
	var paint := Color.WHITE
	var t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var px := minf(size.y / (Sim.CAR_LENGTH * 1.15), size.x / (Sim.CAR_WIDTH * 2.6))
		# a turntable: soft light pool and a slanted accent plinth line
		for k in 6:
			draw_circle(c, size.y * (0.5 - k * 0.06), Color(1, 1, 1, 0.025))
		draw_arc(c, size.y * 0.47, 0, TAU, 64, Color(Ui.accent, 0.6), 3.0, true)
		Garage.draw_preview(self, c, px, model, paint, sin(t * 1.3) * 0.35)


## How each car class is labelled in the menus (Guillaume, 2026-12-07: "Within the menu, I want to
## be able to tell which circuit will be associated with which class of cars"). A class missing here
## still gets a tag: its name from Sim.CLASS_NAMES (or its id), a colour picked from it.
const CLASS_COLORS := {
	"circuit": Color("#3f7fe0"),
	"gt": Color("#3f7fe0"),
	"street": Color("#3f7fe0"),
	"muscle": Color("#7d4fd0"),
	"rally": Color("#c7832f"),
	"buggy": Color("#d2a23a"),
	"ice": Color("#2f9fd0"),
	"pickup": Color("#5a8fb0"),
}
## Each world's colour (Sim.WORLDS): asphalt, dirt, ice.
const WORLD_COLORS := {
	"tarmac": Color("#4a5160"),
	"gravel": Color("#a86a32"),
	"ice": Color("#4fa8d8"),
}


static func class_name_of(cls: String) -> String:
	var names: Dictionary = (Sim as Script).get_script_constant_map().get("CLASS_NAMES", {})
	return names.get(cls, cls.capitalize())


static func class_color(cls: String) -> Color:
	if CLASS_COLORS.has(cls):
		return CLASS_COLORS[cls]
	return Color.from_hsv(float(hash(cls) % 360) / 360.0, 0.6, 0.85)


## A car class's tag: a solid slanted chip in the class colour, the class's car, and its name.
## Put on circuits, cups and cars so the class each belongs to reads at a glance.
class ClassTag:
	extends Control
	var cls := "circuit"
	var text := ""
	const H := 26.0
	const FS := 15

	func _init(c := "circuit", suffix := " cars") -> void:
		cls = c
		text = (Ui.class_name_of(c) + suffix).to_upper()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var w := Ui.italic().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		custom_minimum_size = Vector2(ceilf(w) + 66.0, H)
		var models: Array = Sim.CLASS_MODELS.get(c, [])
		if not models.is_empty():
			var icon := CarIcon.new()  # its own node: the paint shader must not tint the chip
			icon.model = models[0]
			icon.position = Vector2(8.0 + 3.0, 0.0)
			icon.size = Vector2(32.0, H)
			add_child(icon)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := 8.0
		draw_colored_polygon(Ui.slant(Rect2(r.position + Vector2(2, 2), r.size), k), Color(0, 0, 0, 0.3))
		draw_colored_polygon(Ui.slant(r, k), Ui.class_color(cls))
		var f := Ui.italic()
		var y := (H + f.get_ascent(FS) - f.get_descent(FS)) / 2.0
		draw_string(f, Vector2(k + 42.0, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color.WHITE)


## A class's car, small and white, nose to the right.
class CarIcon:
	extends Control
	var model := 0
	var px := 6.4
	var paint := Color("#f1f3f6")

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Garage.draw_icon(self, size / 2.0, px, model, paint)


## A light wind past the menus' cars (Guillaume, 2026-12-12: "You can do a light wind effect (incl
## main menu)"): thin streaks drifting back along the stripe, against the way the cars face, fading in
## and out. White on the stripe, the page's ink faintly beside it. Clipped to its own rect; give it
## the stripe's centre, angle and thickness, in its parent's coordinates (`fit`). The streaks are shared, so
## they blow on from one screen to the next (Stripe).
class Wind:
	extends Control
	var angle := deg_to_rad(-16.0)
	var centre := Vector2.ZERO
	var band := 100.0
	var run := 100.0  # how far a streak blows, each side of the centre
	static var rush := 0.0  # a burst of speed (a menu flip): extra speed that dies away in about a second
	static var _streaks: Array = []
	static var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		if _streaks.is_empty():
			_rng.seed = 7
			for i in 16:
				_streaks.append(_spawn(_rng.randf()))

	func fit(at: Rect2, c: Vector2, h: float, ang: float, reach: float) -> void:
		position = at.position
		size = at.size
		centre = c - at.position
		run = reach
		band = h
		angle = ang

	## One streak: where across the stripe, how long (in stripe thicknesses), how fast, and its phase along its run.
	func _spawn(phase: float) -> Dictionary:
		var inside := _rng.randf() < 0.75
		var lane := _rng.randf_range(-0.45, 0.45) if inside else _rng.randf_range(0.6, 1.2) * (1.0 if _rng.randf() < 0.5 else -1.0)
		return {"lane": lane, "len": _rng.randf_range(0.6, 1.4), "speed": _rng.randf_range(0.5, 0.85),
			"t": phase, "w": _rng.randf_range(1.4, 2.8), "inside": inside}

	func _process(dt: float) -> void:
		if not is_visible_in_tree() or _streaks.is_empty():
			return
		var boost := 1.0 + rush * 3.0
		rush = maxf(0.0, rush - dt * 1.2)
		for i in _streaks.size():
			var s: Dictionary = _streaks[i]
			s.t += dt * s.speed * 0.5 * boost
			if s.t >= 1.0:
				_streaks[i] = _spawn(0.0)
		queue_redraw()

	func _draw() -> void:
		var dir := Vector2.RIGHT.rotated(angle)
		var nrm := Vector2(-dir.y, dir.x)
		var ink := Ui.ink()
		for s in _streaks:
			# drifts from ahead of the cars to behind them; fades in and out over its run
			var head: Vector2 = centre + nrm * band * float(s.lane) + dir * lerpf(run, -run, float(s.t))
			var tail: Vector2 = head + dir * float(s.len) * band
			var fade := sin(PI * float(s.t))
			var col := Color(1, 1, 1, 0.34 * fade) if s.inside else Color(ink, 0.12 * fade)
			var w: float = s.w * maxf(1.0, band / 120.0)
			draw_polygon(PackedVector2Array([head - nrm * w * 0.5, tail - nrm * w * 0.2, tail + nrm * w * 0.2, head + nrm * w * 0.5]),
				PackedColorArray([col, Color(col, 0.0), Color(col, 0.0), col]))
