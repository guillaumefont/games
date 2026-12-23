class_name Turntable
extends Control
## A car in the garage, turning slowly (Guillaume, 2026-12-23: "car rotating for the garage"): the
## race's own 3D model (View3D.make_car) seen from a little above, matt and lit as in a race, over a soft
## contact shadow. It is only built and drawn while it can be seen. The angle is shared, so a flip to
## another car or a new paint (which rebuild the screen) never jumps.

const TURN_S := 14.0  # one full turn
const START := -0.45  # nose to the right, a little toward you
const HEIGHT := 17.0  # degrees the camera looks down
const FOV := 24.0
const LIGHT := 0.9  # brighter than the race's shade: here you see the car's sides, not its roof
const ROOM := 6.3  # metres the picture spans, at the car

static var angle := START
static var _turned_at := -1  # the frame the shared angle last moved

var model := 0
var paint := Color.WHITE
var _vp: SubViewport
var _pivot: Node3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shown or not (the carousel's neighbours only show during a flip).
func show_car(on: bool) -> void:
	visible = on
	if on and _vp == null:
		_build()
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _process(dt: float) -> void:
	if _vp == null or not visible:
		return
	if _turned_at != Engine.get_process_frames():
		_turned_at = Engine.get_process_frames()
		angle = fposmod(angle + minf(dt, 0.05) * TAU / TURN_S, TAU)
	_pivot.rotation.y = angle
	_fit()


## The picture's size in real pixels, so the car is as sharp as the screen.
func _fit() -> void:
	var px := size * get_viewport().get_screen_transform().get_scale()
	var want := Vector2i(px.max(Vector2(2, 2)).min(Vector2(2048, 2048)))
	if _vp.size != want:
		_vp.size = want


func _build() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = LIGHT
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var cam := Camera3D.new()
	cam.environment = env
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = FOV
	_vp.add_child(cam)
	var far := ROOM / 2.0 / tan(deg_to_rad(FOV / 2.0))
	var look := Vector3(0, 0.5, 0)
	cam.look_at_from_position(look + Vector3(0, sin(deg_to_rad(HEIGHT)), cos(deg_to_rad(HEIGHT))) * far, look)
	cam.current = true
	# the race's sun, moved to your side of the car
	var to_sun := Vector3(-0.36, 0.7, 0.62).normalized()
	var sun := DirectionalLight3D.new()
	sun.light_energy = View3D.SUN_ENERGY * (View3D.SUN_COMPAT if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0)
	_vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -to_sun)
	_pivot = Node3D.new()
	_pivot.rotation.y = angle
	_vp.add_child(_pivot)
	var car := View3D.make_car(model, paint)
	for m: ShaderMaterial in car.get_meta("mats"):
		m.set_shader_parameter("sun_dir", to_sun)
	_pivot.add_child(car)
	# the soft shadow it stands on
	var pm := PlaneMesh.new()
	pm.size = Garage.SPRITE_M * (1.0 + Garage.SHADOW_PAD * 2.0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = Garage.shadow(model)
	sm.albedo_color = Color(0, 0, 0, 0.6)
	var sh := MeshInstance3D.new()
	sh.mesh = pm
	sh.material_override = sm
	sh.position.y = 0.01
	_pivot.add_child(sh)
	var pic := TextureRect.new()
	pic.texture = _vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pic)
	_fit()
