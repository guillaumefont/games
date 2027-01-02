class_name Figure
extends SubViewport
## The shadows of whoever and whatever moves: the rider, the others, the chairs of the lifts. The sun itself casts none
## while they ride: with shadows on, a phone draws all the snow twice (Guillaume, 2026-12-28: 30 fps, "bake landscape
## shadows"). What stands still is in the light map; what moves is drawn here once more, as the sun sees it, and the snow
## close by is dark where that picture has somebody. Flat cut-outs laid on the snow were tried for the others and the
## chairs: they never showed on Guillaume's phone, and this always did (2026-12-29).

const LAYER := 1 << 10                # what they are on, besides the usual one
const ACROSS := 80.0                  # m of snow it covers
const AHEAD := 26.0                   # m its middle lies ahead of the rider
const DOTS := 1152

var _cam := Camera3D.new()
var on := true                        # not over the map


func _init() -> void:
	size = Vector2i(DOTS, DOTS)
	transparent_bg = true
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = ACROSS
	_cam.near = 1.0
	_cam.far = 160.0
	_cam.cull_mask = LAYER
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_cam.environment = e
	add_child(_cam)


func follow(at: Vector3, snow: Array[ShaderMaterial]) -> void:
	var mode := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if render_target_update_mode != mode:
		render_target_update_mode = mode
	if on:
		_cam.look_at_from_position(at + Scenery.SUN.normalized() * 80.0, at)
	var b := _cam.global_basis
	for m in snow:
		m.set_shader_parameter("figure_at", at if on else at + Vector3(0, 9000, 0))
		m.set_shader_parameter("figure_x", b.x / ACROSS)
		m.set_shader_parameter("figure_y", b.y / ACROSS)
