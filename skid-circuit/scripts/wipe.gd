class_name Wipe
extends Control
## The move from one screen to the next (Guillaume, 2026-12-23: "it would be a nice touch to have
## transitions in the menus"): slanted stripes in the page's colours, one in the accent, slide in from
## both sides until they meet, then slide apart over the next screen. Going back runs the other way.
## The next screen is live at once (Hud._swap): this only holds taps until the stripes have met, so
## a double tap can't press a button nobody has seen yet.

const COVER_S := 0.17  # the stripes meet
const OPEN_S := 0.3  # and part
const STAGGER := 0.35  # how much of each half the last stripe starts after the first
const TILT := -16.0  # the main menu's stripe
const BANDS := 7

var old: Control  # the screen being left: on show until the stripes meet, then freed (or null)
var next: Control  # the screen coming in (null: the race)
var back := false
var t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## The stripes have not met yet: what is behind them can still change.
func covering() -> bool:
	return t < COVER_S


func _process(dt: float) -> void:
	# a slow frame (a circuit being built) must not skip the move
	var was := covering()
	t = minf(t + minf(dt, 1.0 / 30.0), COVER_S + OPEN_S)
	if was and not covering():
		t = COVER_S  # always one frame fully closed: the screens change behind it
		reveal()
	if t >= COVER_S + OPEN_S:
		queue_free()
	queue_redraw()


## The old screen goes, the next one shows.
func reveal() -> void:
	if is_instance_valid(old):
		old.queue_free()
	old = null
	if is_instance_valid(next):
		next.modulate.a = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Where stripe i is along its run: -1 off one end, 0 across the screen, 1 off the other end.
func _along(i: int) -> float:
	var late := STAGGER * i / (BANDS - 1.0)
	if t <= COVER_S:
		var u := clampf((t / COVER_S - late) / (1.0 - STAGGER), 0.0, 1.0)
		return -pow(1.0 - u, 1.4)
	var o := clampf(((t - COVER_S) / OPEN_S - late) / (1.0 - STAGGER), 0.0, 1.0)
	return pow(o, 1.4)


func _draw() -> void:
	var dir := Vector2.RIGHT.rotated(deg_to_rad(TILT))
	var nrm := Vector2(-dir.y, dir.x)
	# the screen's reach along and across the stripes
	var along := absf(size.x * dir.x) + absf(size.y * dir.y)
	var across := absf(size.x * nrm.x) + absf(size.y * nrm.y)
	var h := across / BANDS
	var dark := Home.is_dark()
	var tones := [Color("#17191d"), Color("#22262c")] if dark else [Color("#e6e5e1"), Color("#d3d2cc")]
	for i in BANDS:
		var side := (1.0 if i % 2 == 0 else -1.0) * (-1.0 if back else 1.0)
		var c := size / 2.0 + nrm * h * (i - (BANDS - 1) / 2.0) + dir * side * _along(i) * along
		var accent := i == BANDS / 2
		_stripe(c, dir, nrm, along, h + 2.0, Ui.accent if accent else tones[i % 2])
		if accent:  # the main menu's thin line along the accent stripe
			_stripe(c + nrm * h * 0.42, dir, nrm, along, maxf(3.0, h * 0.03), Color(Ui.ink(), 0.8))


func _stripe(c: Vector2, dir: Vector2, nrm: Vector2, length: float, h: float, col: Color) -> void:
	var a := dir * (length / 2.0 + 1.0)
	var n := nrm * h / 2.0
	draw_colored_polygon(PackedVector2Array([c - a - n, c + a - n, c + a + n, c - a + n]), col)
