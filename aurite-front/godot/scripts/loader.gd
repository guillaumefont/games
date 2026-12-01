extends Control
## The loading card between the briefing and the first scene of a mission. Starting a mission builds the whole map,
## the story sets and their people in one go, which takes a few seconds on a phone, so the card goes up and is drawn
## before any of that starts: the tap answers at once instead of the menu freezing. It stays over everything until the
## first scene (or the battle) has drawn its first frame, then fades away.

var U                       # UI (fonts, colours)
var eye: Label
var title_l: Label
var step_l: Label
var t := 0.0
var up_t := 0.0             # seconds shown, see MAX_UP
var going := false          # fading out
const MAX_UP := 40.0        # never left up for good if something upstream forgets to take it down

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # taps while loading go nowhere (no second Begin)
	visible = false

func build(ui) -> void:
	U = ui
	var box := VBoxContainer.new(); box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6); add_child(box)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 64); sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(sp)
	eye = U.lbl("", U.f_wide, 13, UI.W_BRASS); title_l = U.lbl("", U.f_title, 44, UI.W_KHAKI); step_l = U.lbl("", U.f_wide, 12, UI.W_SAND)
	for l in [eye, title_l, step_l]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; box.add_child(l)

## Puts the card up. Await it: it returns once the card is on screen, so the heavy work after it cannot freeze the
## menu that was there before.
func open(eyebrow: String, title: String) -> void:
	eye.text = eyebrow.to_upper(); title_l.text = title.to_upper(); step_l.text = "PREPARING THE OPERATION"
	going = false; modulate.a = 1.0; up_t = 0.0; visible = true
	queue_redraw()
	# the frame that shows the card, and one more so a slow driver has surely presented it
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

## Takes the card down with a short fade (the scene under it is still black and fades in on its own).
func close() -> void:
	if visible and not going: going = true

func _process(dt: float) -> void:
	if not visible: return
	dt = minf(dt, 0.05)
	t += dt; up_t += dt
	if up_t > MAX_UP: going = true
	if going:
		modulate.a = maxf(0.0, modulate.a - dt / 0.25)
		if modulate.a <= 0.0: visible = false; going = false; modulate.a = 1.0
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.C_BG)
	# an aurite shard turning in a ring of ticks: something is happening
	var c := Vector2(size.x * 0.5, size.y * 0.5 - 70.0)
	var n := 12
	for i in n:
		var a := TAU * i / n - PI * 0.5
		var k := fposmod(t * 1.6 - float(i) / n, 1.0)   # the lit tick runs round the ring
		var col := UI.W_BRASS; col.a = 0.18 + 0.82 * pow(1.0 - k, 3.0)
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * 22.0, c + d * 32.0, col, 3.0, true)
	var s := 9.0 + 1.5 * sin(t * 3.0)
	var r := t * 0.9
	var pts := PackedVector2Array()
	for p in [Vector2(0, -1.6), Vector2(0.8, 0), Vector2(0, 1.6), Vector2(-0.8, 0)]:
		pts.append(c + (p as Vector2).rotated(r) * s)
	draw_colored_polygon(pts, UI.C_AUR)
