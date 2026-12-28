class_name Figure
extends SubViewport
## The rider's shadow. The sun itself casts none while they ride: with shadows on, a phone draws all the snow twice
## (Guillaume, 2026-12-28: 30 fps, "bake landscape shadows", "we can do without the lift shadows as well"). What
## stands still is in the light map; the riders are drawn here once more, small, as the sun sees them, and the snow
## close by is dark where that picture has somebody.

const LAYER := 1 << 10                # what riders are on, besides the usual one
const ACROSS := 22.0                  # m of snow it covers
const DOTS := 448

var _cam := Camera3D.new()
var on := true                        # not on a lift: nothing about one has a shadow


func _init() -> void:
	size = Vector2i(DOTS, DOTS)
	transparent_bg = true
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = ACROSS
	_cam.near = 1.0
	_cam.far = 120.0
	_cam.cull_mask = LAYER
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_cam.environment = e
	add_child(_cam)


func follow(at: Vector3, snow: ShaderMaterial) -> void:
	var mode := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if render_target_update_mode != mode:
		render_target_update_mode = mode
	if not on:
		snow.set_shader_parameter("figure_at", at + Vector3(0, 9000, 0))
		return
	var to_sun := Scenery.SUN.normalized()
	_cam.look_at_from_position(at + to_sun * 60.0, at)
	var b := _cam.global_basis
	snow.set_shader_parameter("figure_at", at)
	snow.set_shader_parameter("figure_x", b.x / ACROSS)
	snow.set_shader_parameter("figure_y", b.y / ACROSS)
