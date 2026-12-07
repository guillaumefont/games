class_name Faces
extends Node
## Each character's face for the portraits, rendered once from the real 3D figure (same clothes,
## hat and kit as in the game) on the character's colour.

const SIZE := 160
var _views: Array[SubViewport] = []
var _frames := 0


func _ready() -> void:
	for i in 3:
		var vp := SubViewport.new()
		vp.size = Vector2i(SIZE, SIZE)
		vp.own_world_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = (Stage.SQUAD_COLORS[i] as Color).darkened(0.25)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.75, 0.78, 0.85)
		env.ambient_light_energy = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var f := Figure.new()
		f.build(["wren", "keeper", "fuse"][i])
		vp.add_child(f)
		f.rotation.y = PI + 0.35   # three-quarter view, facing the camera
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-30, 150, 0)
		key.light_energy = 1.3
		vp.add_child(key)
		var cam := Camera3D.new()
		cam.fov = 26.0
		cam.position = Vector3(0, 1.79, 0.95)
		vp.add_child(cam)
		cam.look_at(Vector3(0, 1.74, 0))
		cam.current = true
		_views.append(vp)


func _process(_delta: float) -> void:
	# keep rendering until the noise textures are ready, then freeze the pictures
	_frames += 1
	if _frames == 90:
		for vp in _views:
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func texture(i: int) -> Texture2D:
	if i < 0 or i >= _views.size():
		return null
	return _views[i].get_texture()
