class_name Night
extends Node2D
## Night circuits (Guillaume, 2026-12-08: "make the circuits dark mode compatible with a night
## version with lights etc"). When the phone is in dark mode (or Settings says so) the circuit is
## raced at night: lamp posts along the track throw warm pools of light, and every car has
## headlights, tail lights and a little light of its own so it never gets lost in the dark.
##
## How it is lit: a half-size SubViewport draws a light map (blue night ambient, plus each light
## added on top) with the same camera as the game, and that map is laid over the screen with a
## multiply blend. So a lit spot shows its true daytime colours and the rest goes dark blue,
## with any number of lights for the price of one small texture (Godot's own 2D lights cost a
## pass per light on phones and stop at a few lights per object). Lamps never leave the road
## dark for long: they're spaced so each pool reaches the next one, on both sides in turn.

const AMBIENT := Color(0.2, 0.24, 0.4)  # what an unlit spot keeps of its colour: dark, blue
const LAMP := Color(1.0, 0.86, 0.64)  # warm white
const LAMP_GAIN := 0.72
const HEAD := Color(1.0, 0.95, 0.82)
const TAIL := Color(1.0, 0.12, 0.08)
const MAP_SCALE := 0.5  # the light map is soft, half the screen's size is plenty

var world: World
var lamps: Array = []  # [post position, head position, pool radius, pool centre]

var _view: SubViewport
var _cars: CarLights
var _overlay: CanvasLayer
var _rect: TextureRect


## Night for the circuits? Settings "night": "auto" (follow the phone's dark mode), "on", "off".
## --night / --day on the command line override it (screenshots).
static func wanted() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--night"):
		return true
	if args.has("--day"):
		return false
	match Save.setting("night", "auto"):
		"on": return true
		"off": return false
	# auto: night when the menus are dark (the phone's dark mode, or the menus forced dark in Settings)
	return Home.is_dark()


## The phone's (or browser's) dark mode.
static func system_dark() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches", true))
	return DisplayServer.is_dark_mode_supported() and DisplayServer.is_dark_mode()


static func light_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.78), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func build(w: World) -> void:
	world = w
	_place_lamps()
	_view = SubViewport.new()
	_view.disable_3d = true
	_view.transparent_bg = false
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_view)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var tex := light_texture()
	var amb := Ambient.new()
	amb.area = world.bounds.grow(700.0)
	_view.add_child(amb)
	var pools := LampPools.new()
	pools.lamps = lamps
	pools.tex = tex
	pools.material = add
	_view.add_child(pools)
	_cars = CarLights.new()
	_cars.tex = tex
	_cars.material = add
	_view.add_child(_cars)
	# over the world, under the HUD (layer 5)
	_overlay = CanvasLayer.new()
	_overlay.layer = 1
	add_child(_overlay)
	_rect = TextureRect.new()
	_rect.texture = _view.get_texture()
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_rect.material = mul
	_overlay.add_child(_rect)
	RenderingServer.frame_pre_draw.connect(_follow)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_follow):
		RenderingServer.frame_pre_draw.disconnect(_follow)


func set_cars(cars: Array) -> void:
	_cars.cars = cars


## Right before the frame is drawn: the light map takes the game camera's view, at its own size.
func _follow() -> void:
	var vp := get_viewport()
	if vp == null or _view == null:
		return
	var size := vp.get_visible_rect().size
	var want := Vector2i(maxi(16, int(size.x * MAP_SCALE)), maxi(16, int(size.y * MAP_SCALE)))
	if _view.size != want:
		_view.size = want
	_view.canvas_transform = Transform2D(0.0, Vector2.ONE * MAP_SCALE, 0.0, Vector2.ZERO) * vp.canvas_transform
	_rect.position = Vector2.ZERO
	_rect.size = size
	_cars.queue_redraw()


func _place_lamps() -> void:
	var t := world.track
	# the pool reaches across the road to the far tyre wall
	var reach := t.half * 2.2 + 8.0
	var step := maxi(1, roundi(reach * 0.95 / t.ds))
	var side := 1.0
	var near_bridge := PackedByteArray()
	near_bridge.resize(t.n)
	if t.over.count(1) > 0:
		var span := roundi(reach / t.ds)
		for i in t.n:
			if t.over[i] == 1:
				continue
			# a lamp on the ground under or beside a bridge would light the deck from below
			var p := t.pos(i)
			for j in range(0, t.n, 2):
				if t.over[j] == 1 and p.distance_to(t.pos(j)) < reach * 0.8:
					near_bridge[i] = 1
					break
	var crowd: Array = world.crowd_zones()
	var i := 0
	while i < t.n:
		if near_bridge[i] == 0:
			# on the outside of a bend if there is one (the inside has the kerb), else in turn
			var s := side if t.kerb_side[i] == 0 else -float(t.kerb_side[i])
			var post := t.pos(i, s * (t.wall + 2.6))
			var head := t.pos(i, s * (t.wall - 0.4))
			if not crowd.any(func(z): return post.distance_to(z[0]) < z[1] * 0.6):
				lamps.append([post, head, reach, t.pos(i, s * t.half * 0.3)])
			side = -side
		i += step


## The lamp posts themselves, in the world: a base, an arm over the tyre wall, a lamp head.
## Flat and clean like the rest of the circuit.
func _draw() -> void:
	for l in lamps:
		var post: Vector2 = l[0]
		var head: Vector2 = l[1]
		var d := (head - post).normalized()
		draw_circle(post + Vector2(0.25, 0.35), 0.5, Color(0, 0, 0, 0.2))
		draw_line(post, head, Color("#3c4148"), 0.3)
		draw_circle(post, 0.45, Color("#4a5059"))
		var hp := head - d * 0.3
		draw_set_transform(hp, d.angle())
		draw_rect(Rect2(-0.75, -0.42, 1.5, 0.84), Color("#30343a"))
		draw_rect(Rect2(-0.6, -0.3, 1.2, 0.6), Color("#fff4dc"))
		draw_set_transform(Vector2.ZERO)


## The night itself: the colour an unlit spot keeps.
class Ambient:
	extends Node2D
	var area: Rect2

	func _draw() -> void:
		draw_rect(area, AMBIENT)


## Every lamp's pool of light, and its lamp head shining at full strength (drawn once: they
## don't move).
class LampPools:
	extends Node2D
	var lamps: Array
	var tex: Texture2D

	func _draw() -> void:
		for l in lamps:
			var head: Vector2 = l[1]
			var r: float = l[2]
			var c: Vector2 = l[3]  # over the road, a little to the lamp's side
			draw_texture_rect(tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(LAMP, LAMP_GAIN))
			draw_texture_rect(tex, Rect2(head - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), false, Color(1, 1, 1, 1))


## Headlight beams, tail lights and a small glow round every car (redrawn every frame).
class CarLights:
	extends Node2D
	var cars: Array = []
	var tex: Texture2D

	func _draw() -> void:
		for c: Sim.Car in cars:
			var p := Vector2(c.x, c.y)
			var f := Vector2(cos(c.h), sin(c.h))
			var s := Vector2(-f.y, f.x)
			# the car itself stays readable in the dark
			var own := 4.2 if c.is_player else 3.4
			draw_texture_rect(tex, Rect2(p - Vector2(own, own), Vector2(own, own) * 2.0), false, Color(1, 1, 1, 0.55))
			# two beams that merge into one cone ahead
			var nose := p + f * 2.0
			var reach := 26.0 if c.is_player else 18.0
			var gain := 0.62 if c.is_player else 0.45
			var far := nose + f * reach
			var pts := PackedVector2Array([nose - s * 0.7, nose + s * 0.7, far + s * reach * 0.36, far - s * reach * 0.36])
			var hot := Color(HEAD, gain)
			var cool := Color(HEAD, 0.0)
			draw_polygon(pts, PackedColorArray([hot, hot, cool, cool]))
			var mid := nose + f * reach * 0.45
			draw_texture_rect(tex, Rect2(mid - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), false, Color(HEAD, gain * 0.5))
			for k: float in [-1.0, 1.0]:
				draw_texture_rect(tex, Rect2(nose + s * k * 0.6 - Vector2(0.9, 0.9), Vector2(1.8, 1.8)), false, Color(1, 1, 1, 1))
				# tail lights: a red glow on the road behind
				var tail := p - f * 2.1 + s * k * 0.6
				draw_texture_rect(tex, Rect2(tail - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), false, Color(TAIL, 0.9))
