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
## Each lamp throws a narrow cone that stays on its own half of the road (Guillaume, 2026-12-08:
## "Too much light in the dark, make it so that the left and right light don't reach the middle of
## the road", then "Lamp shine is too wide. Make it a cone shape"): the middle is lit only by the
## cars' headlights.

const AMBIENT := Color(0.2, 0.24, 0.4)  # what an unlit spot keeps of its colour: dark, blue
const LAMP := Color(1.0, 0.86, 0.64)  # warm white
const LAMP_GAIN := 0.55
const HEAD := Color(1.0, 0.95, 0.82)
const TAIL := Color(1.0, 0.12, 0.08)
# a car's own light on its body, over its wider glow (Guillaume, 2026-12-16: "Cars too dark at
# night"); low enough that lamps, headlights and the moon still visibly light a car up (2026-12-26: at 0.4 the
# map was at its brightest all over the car, which stood in the dark as if in daylight)
const CAR_GLOW := 0.08
const CAR_GLOW_PLAYER := 0.14
const MAP_SCALE := 0.5  # the light map is soft, half the screen's size is plenty

var world: World
var lamps: Array = []  # [post, lamp head, cone of light (apex, then far arc)]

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


## One headlight's beam, pointing along +x (Guillaume, 2026-12-19: the beam's edge was "jagged" and the
## headlights didn't "seem split"): a cone whose strength fades to nothing towards its sides and far end,
## so it has no edge to step, and the light map's filtering keeps it smooth at any angle. Each car
## draws two, one per lamp, that overlap into one pool ahead.
static func beam_texture() -> ImageTexture:
	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in w:
		var u := (x + 0.5) / w
		var half := 0.05 + 0.45 * u  # the cone widens from the lamp to the far end (in texture heights)
		var along := (1.0 - smoothstep(0.35, 1.0, u)) * smoothstep(0.0, 0.05, u)
		for y in h:
			var v := absf((y + 0.5) / h - 0.5) / half
			var across := 1.0 - smoothstep(0.25, 1.0, v)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(along * across, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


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
	pools.track = w.track
	_view.add_child(pools)
	_cars = CarLights.new()
	_cars.tex = tex
	_cars.beam = beam_texture()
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


## The light map (the 3D view multiplies its ground by it, as the overlay does the screen).
func light_map() -> Texture2D:
	return _view.get_texture() if _view else null


## The 3D view lights the night itself (its ground picture already carries the light map).
func show_overlay(on: bool) -> void:
	if _overlay:
		_overlay.visible = on


func set_cars(cars: Array) -> void:
	_cars.cars = cars


var picture := []  # [map to picture, its size] when the 3D view's ground is not the game camera's view (its intro)


## Right before the frame is drawn: the light map takes the game camera's view, at its own size.
func _follow() -> void:
	var vp := get_viewport()
	if vp == null or _view == null:
		return
	var size: Vector2 = vp.get_visible_rect().size if picture.is_empty() else picture[1]
	var want := Vector2i(maxi(16, int(size.x * MAP_SCALE)), maxi(16, int(size.y * MAP_SCALE)))
	if _view.size != want:
		_view.size = want
	_view.canvas_transform = Transform2D(0.0, Vector2.ONE * MAP_SCALE, 0.0, Vector2.ZERO) * (vp.canvas_transform if picture.is_empty() else picture[0])
	_rect.position = Vector2.ZERO
	_rect.size = size
	_cars.queue_redraw()


func _place_lamps() -> void:
	var t := world.track
	var step := maxi(1, roundi((t.half * 2.4 + 6.0) * 0.95 / t.ds))
	var side := 1.0
	var near_bridge := PackedByteArray()
	near_bridge.resize(t.n)
	if t.over.count(1) > 0:
		for i in t.n:
			if t.over[i] == 1:
				continue
			# a lamp on the ground under or beside a bridge would light the deck from below
			var p := t.pos(i)
			for j in range(0, t.n, 2):
				if t.over[j] == 1 and p.distance_to(t.pos(j)) < t.wall * 2.0:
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
			# (beside a crossing the post could land on the other road)
			var clear: bool = t.crossings.is_empty() or Sim.locate(t, post.x, post.y)[2] > t.wall
			if clear and not crowd.any(func(z): return post.distance_to(z[0]) < z[1] * 0.6):
				var cone := _fit_cone(head, (t.pos(i) - head).normalized(), t)
				if cone.size() > 0:
					lamps.append([post, head, cone])
			side = -side
		i += step


## A lamp's light: a narrow cone from the lamp head across its own half of the road (Guillaume,
## 2026-12-08: "Lamp shine is too wide. Make it a cone shape"), stopping short of the middle
## ("the left and right light don't reach the middle of the road"). Shortened in bends and
## switchbacks until no road's centre line is inside it; empty if it can't reach the road.
## Points: the apex (lamp head), then the far arc.
const CONE_HALF_ANGLE := 0.95  # radians, ~54 degrees each side (Guillaume, 2026-12-09: "the cone is too narrow"); the light fades out before the edge
const CONE_ARC := 18


## Is p inside a lamp's cone (a circular sector: apex, then its far arc)? By distance and angle:
## Geometry2D.is_point_in_polygon misreported points hundreds of metres away for wide fans.
static func in_cone(p: Vector2, cone: PackedVector2Array) -> bool:
	var head := cone[0]
	var tip := cone[(cone.size() - 1) / 2 + 1]
	var d := p - head
	if d.length() > head.distance_to(tip):
		return false
	return absf(d.angle_to(tip - head)) <= CONE_HALF_ANGLE + 0.001


func _fit_cone(head: Vector2, dir: Vector2, t: Sim.Track) -> PackedVector2Array:
	var to_mid := t.wall - 0.4
	var length := to_mid - t.half * 0.15
	var near := PackedVector2Array()
	for j in t.n:
		var m := t.pos(j)
		if m.distance_to(head) < length + 1.0:
			near.append(m)
	while length > to_mid - t.half * 0.7:
		var cone := PackedVector2Array([head])
		for k in CONE_ARC + 1:
			var a := lerpf(-CONE_HALF_ANGLE, CONE_HALF_ANGLE, float(k) / CONE_ARC)
			cone.append(head + dir.rotated(a) * length)
		if not Array(near).any(func(m): return in_cone(m, cone)):
			return cone
		length *= 0.9
	return PackedVector2Array()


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


## Every lamp's cone of light, brightest a little way out from the lamp and fading before its
## end, and its lamp head shining at full strength (drawn once: they don't move).
class LampPools:
	extends Node2D
	var lamps: Array
	var track: Sim.Track
	var tex: Texture2D

	## Soft, no hard edge (Guillaume, 2026-12-08: "The cone is too defined make it softer"): the
	## light is a grid of rings and rays across the cone, its strength falling smoothly toward
	## the sides and toward the far end.
	func _draw() -> void:
		const RINGS := [0.0, 0.25, 0.5, 0.75, 1.0]
		const RING_GAIN := [0.85, 1.0, 0.7, 0.3, 0.0]
		if track and track.dips and not track.crossings.is_empty():
			# an ice tunnel glows blue from inside, up through the clear ice
			var x: Array = track.crossings[0]
			var reach := Sim.tunnel_half(track, x[0], x[1])
			var r := track.half * 1.7
			for k in 5:
				var p := track.pos((int(x[0]) + roundi((k - 2) * reach * 0.45 / track.ds) + track.n) % track.n)
				draw_texture_rect(tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.1, 0.42, 0.62, 0.6))
		if _cones == null:
			_cones = _cone_mesh(RINGS, RING_GAIN)
		if _cones.get_surface_count() > 0:
			draw_mesh(_cones, null)
		for l in lamps:
			draw_texture_rect(tex, Rect2(l[1] - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), false, Color(1, 1, 1, 1))

	var _cones: ArrayMesh

	## Every cone in one mesh, so all the lamps are one draw call: as polygons each was 65 of them, 3,000 a frame.
	func _cone_mesh(rings: Array, ring_gain: Array) -> ArrayMesh:
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for l in lamps:
			var head: Vector2 = l[1]
			var cone: PackedVector2Array = l[2]
			var rays := cone.size() - 1
			var first := verts.size()
			for ri in rings.size():
				for k in rays:
					var side := absf(float(k) / (rays - 1) * 2.0 - 1.0)  # 0 on the axis, 1 at the edge
					verts.append(head.lerp(cone[k + 1], rings[ri]))
					cols.append(Color(LAMP, LAMP_GAIN * ring_gain[ri] * (1.0 - smoothstep(0.15, 1.0, side))))
			for ri in rings.size() - 1:
				for k in rays - 1:
					var a := first + ri * rays + k
					var b := a + rays
					idx.append_array([a, b, b + 1])
					if ri > 0:  # the first ring is a point
						idx.append_array([a, b + 1, a + 1])
		var mesh := ArrayMesh.new()
		if not verts.is_empty():
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_COLOR] = cols
			arr[Mesh.ARRAY_INDEX] = idx
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return mesh


## Headlight beams, tail lights and a small glow round every car (redrawn every frame).
class CarLights:
	extends Node2D
	var cars: Array = []
	var tex: Texture2D
	var beam: Texture2D

	func _draw() -> void:
		for c: Sim.Car in cars:
			var p := Vector2(c.x, c.y)
			var f := Vector2(cos(c.h), sin(c.h))
			var s := Vector2(-f.y, f.x)
			# the car itself stays readable in the dark
			var own := 4.2 if c.is_player else 3.4
			draw_texture_rect(tex, Rect2(p - Vector2(own, own), Vector2(own, own) * 2.0), false, Color(1, 1, 1, 0.45))
			# and the body itself a little more: a tight glow the size of the car, so the
			# road round it stays dark
			draw_set_transform(p, c.h, Vector2(1.0, 0.55))
			draw_texture_rect(tex, Rect2(-Vector2(3.2, 3.2), Vector2(6.4, 6.4)), false, Color(1, 1, 1, CAR_GLOW_PLAYER if c.is_player else CAR_GLOW))
			draw_set_transform(Vector2.ZERO)
			# two beams, one per lamp, soft on every side, splaying a little apart and merging ahead
			var nose := p + f * 2.0
			var reach := 26.0 if c.is_player else 18.0
			var gain := 0.62 if c.is_player else 0.45
			for k: float in [-1.0, 1.0]:
				draw_set_transform(nose + s * k * 0.6, c.h + k * 0.1, Vector2.ONE)
				draw_texture_rect(beam, Rect2(0.0, -reach * 0.26, reach, reach * 0.52), false, Color(HEAD, gain))
			draw_set_transform(Vector2.ZERO)
			var mid := nose + f * reach * 0.45
			draw_texture_rect(tex, Rect2(mid - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), false, Color(HEAD, gain * 0.5))
			for k: float in [-1.0, 1.0]:
				draw_texture_rect(tex, Rect2(nose + s * k * 0.6 - Vector2(0.9, 0.9), Vector2(1.8, 1.8)), false, Color(1, 1, 1, 1))
				# tail lights: a red glow on the road behind
				var tail := p - f * 2.1 + s * k * 0.6
				draw_texture_rect(tex, Rect2(tail - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), false, Color(TAIL, 0.9))
