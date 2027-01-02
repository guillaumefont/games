class_name Game
extends Node3D
## The scene: makes the mountain and everything on it, reads the thumb, keeps what is saved. `Roam` does the riding.
##
## One thumb: its place across the screen steers (middle: straight down, further out: a harder carve); pull it down to
## press the legs; lift it to jump.

const DEAD := 0.07            # half width of the middle that goes straight (of half a screen)
const FULL := 0.80            # a full carve from here out
const STEP := 1.0 / 60.0
const PULL := 58.0            # how far down the thumb goes for a full press (of the 1440 screen)
const PULL_DEAD := 14.0
const LINES := "user://carre_lines.dat"
const SAVE := "user://carre.json"

var mountain: Mountain
var resort: Resort
var keen := Keen.new()        # how finely the picture is drawn
var roam: Roam
var goofy := false            # the player's stance
var kit := Rider.BOARD        # and what is on their feet
var snow: Snow
var scenery: Scenery
var woods: Woods
var powder: Powder
var sfx: Sfx
var music := Music.new()
var updater: Updater
var cam: Camera3D

var _touches := {}            # finger -> place
var _rest := 0.0              # the height the thumb rests at: pulling down is measured from here
var _rumble := 0.0
var _order: Array[int] = []
var _lifted := false          # a thumb came up since the last step
var _dropped := false         # one went down
var _hop_key := false


func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	mountain = Mountain.new()
	snow = Snow.new()
	add_child(snow)
	snow.setup(mountain)
	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup(mountain)
	woods = Woods.new()
	add_child(woods)
	woods.setup(mountain)
	resort = Resort.new()
	add_child(resort)
	resort.setup(mountain)
	powder = Powder.new()
	add_child(powder)
	sfx = Sfx.new()
	add_child(sfx)
	add_child(music)
	cam = Camera3D.new()
	cam.near = 0.3
	cam.far = 9000.0
	cam.cull_mask &= ~Figure.LAYER          # what is on that layer alone is only for the shadows' camera
	add_child(cam)
	cam.make_current()
	keen.setup(get_viewport())
	updater = Updater.new()
	add_child(updater)
	roam = Roam.new()
	add_child(roam)
	roam.setup(self)
	_load()
	roam.progress.count(true)          # medals from before the lifts had to be opened count too
	roam.progress.tell()
	roam.tasks.load_lines(LINES)
	sfx.start()
	roam.put_on(kit)
	roam.start()
	roam.draw_frame(0.0)      # the camera is in place before the first picture
	_unveil()


## The first pictures are where a phone gets its shaders ready: they stay under the loading screen's
## colour, which then fades, so the game doesn't flash up.
func _unveil() -> void:
	var over := CanvasLayer.new()
	over.name = "Veil"
	over.layer = 10
	add_child(over)
	var veil := ColorRect.new()
	veil.color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(veil)
	for i in 4:
		await get_tree().process_frame
	var t := create_tween()
	t.tween_property(veil, "color:a", 0.0, 0.45)
	t.tween_callback(over.queue_free)


func _save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"goofy": goofy, "kit": kit, "music": music.on, "ghost": roam.tasks.ghost, "ridden": roam.learnt, "pushed": roam.pushed, "flights": roam.flights, "floats": roam.floats, "medals": roam.tasks.pack(), "lifts": roam.progress.step, "fine": keen.scale, "huts": roam.huts.pack(), "day": roam.day_at,
			"marker": [roam.marker.x, roam.marker.z, roam.marker_name] if roam.marker != Vector3.INF else []}))


func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary:
			goofy = bool(d.get("goofy", false))
			music.on = bool(d.get("music", true))
			roam.tasks.ghost = bool(d.get("ghost", true))
			kit = clampi(int(d.get("kit", 0)), Rider.BOARD, Rider.SKIS)       # (the wing was a third one in builds 1055 to 1057)
			roam.learnt = int(d.get("ridden", 0))
			roam.pushed = int(d.get("pushed", 0))
			roam.flights = int(d.get("flights", 0))
			roam.floats = int(d.get("floats", 0))
			keen.take(float(d.get("fine", 0.0)))
			roam.day_at = fposmod(float(d.get("day", roam.day_at)), 1.12)
			if d.get("medals") is Dictionary:
				roam.tasks.unpack(d.medals)
			roam.progress.step = clampi(int(d.get("lifts", 0)), 0, Progress.STEPS.size() - 1)
			if d.get("huts") is Array:
				roam.huts.unpack(d.huts)
			if d.get("marker") is Array and d.marker.size() == 3:
				roam.mark(Vector3(float(d.marker[0]), 0, float(d.marker[1])), str(d.marker[2]))


## Regular (left foot in front) or goofy (right foot).
func switch_stance() -> void:
	goofy = not goofy
	_save()


func mute() -> void:
	music.on = not music.on
	_save()


## Whether their best run flies along (Guillaume, 2026-12-31: "Add it with an option in the settings").
func haunt() -> void:
	roam.tasks.ghost = not roam.tasks.ghost
	roam.tasks.rival.stop()                 # from the next race on
	_save()


## A snowboard or skis (Guillaume, 2026-12-29: "Ski vs surf is a menu toggle but wing is a type of run").
func wear(what: int) -> void:
	kit = what
	if roam.rider.kit != Rider.WING:                 # that one they keep until they are down
		roam.put_on(kit)
	_save()


# --- the thumb

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and roam and roam.hud.on_hop(e.position):
			roam.hop_on()                     # any finger will do, and the one that steers goes on steering
		elif e.pressed:
			_touches[e.index] = e.position
			_rest = e.position.y
			_order.erase(e.index)
			_order.append(e.index)
			_dropped = true
			touched = e.position
		elif _touches.has(e.index):
			_touches.erase(e.index)
			_order.erase(e.index)
			if _order.is_empty():
				_lifted = true
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE, KEY_UP, KEY_W:
				_hop_key = true
			KEY_M:
				roam.hud._map_button.pressed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if roam.state == Roam.MAP:
			roam.close_map()
		else:
			get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if roam:
			_save()
		_touches.clear()
		_order.clear()


## The thumb came up (or the jump key went down) since this was last asked.
func take_lift() -> bool:
	var was := _lifted or _hop_key
	_lifted = false
	_hop_key = false
	return was


## And: it came down.
func take_drop() -> bool:
	var was := _dropped
	_dropped = false
	return was


func keyed() -> bool:
	return [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D].any(Input.is_physical_key_pressed)


## The arrows in the air: x a spin, y a flip forward.
func keyed_air() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)))


var touched := Vector2.ZERO           # where the thumb last came down


func thumb_at() -> Vector2:
	return _touches[_order[-1]]


func thumb_down() -> bool:
	return not _order.is_empty()


## Where the thumb is, -1 .. 1 of the screen's half width.
func thumb() -> float:
	if _order.is_empty():
		return 0.0
	var w := get_viewport().get_visible_rect().size.x
	return clampf((_touches[_order[-1]].x - w * 0.5) / (w * 0.5), -1.0, 1.0)


## How far the thumb is pulled down from where it rests, 0 .. 1.
func press() -> float:
	if thumb_down():
		return clampf((_touches[_order[-1]].y - _rest - PULL_DEAD) / (PULL - PULL_DEAD), 0.0, 1.0)
	return 1.0 if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S) else 0.0


## The resting height follows the thumb: at once upwards, slowly downwards (a tired thumb slides).
func _settle_thumb(dt: float) -> void:
	if thumb_down():
		var y: float = _touches[_order[-1]].y
		_rest = minf(lerpf(_rest, y, 1.0 - exp(-0.35 * dt)), y)


static func steer_at(o: float) -> float:
	return signf(o) * clampf((absf(o) - DEAD) / (FULL - DEAD), 0.0, 1.0)


## What the player steers.
func steer_thumb() -> float:
	if thumb_down():
		return steer_at(thumb())
	return float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) \
		- float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))


# --- each frame

func _process(dt: float) -> void:
	keen.frame(dt)
	roam.frame(dt)


func _vibrate(ms: int, hard := 0.5) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(hard, 0.05, 1.0))


## The snow under the board, felt: a fine buzz that quickens with speed and hardens with the edge.
func _rumble_step(rider: Rider, dt: float) -> void:
	if rider.air or rider.down > 0.0 or rider.speed < 6.0:
		return
	_rumble -= dt * lerpf(4.0, 11.0, clampf(rider.speed / 26.0, 0.0, 1.0))
	if _rumble <= 0.0:
		_rumble = 1.0
		var bite := clampf(absf(rider.side) / Rider.GRIP + absf(rider.slip), 0.0, 1.0)
		var hard := 0.05 + 0.4 * bite
		if hard > 0.12:
			_vibrate(12, hard)
