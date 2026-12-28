class_name Pics
extends Node
## Pictures of squishies for the cards, taken by small cameras out of sight. A picture is asked for with
## of(); its texture is empty at first and fills in within a few frames.

const SIZE := 256
var _cache := {}
var _queue := []
var _booths := []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		var v := SubViewport.new()
		v.size = Vector2i(SIZE, SIZE)
		v.own_world_3d = true
		v.transparent_bg = true
		v.msaa_3d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(v)
		var we := WorldEnvironment.new()
		we.environment = Stage.environment(1.0)
		we.environment.background_mode = Environment.BG_CLEAR_COLOR
		v.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.light_energy = .75
		v.add_child(sun)
		sun.look_at_from_position(Vector3(-3, 5, 5), Vector3.ZERO)
		var c := Camera3D.new()
		c.fov = 24
		v.add_child(c)
		c.look_at_from_position(Vector3(0, 1.9, 6.9), Vector3(0, .02, 0))
		_booths.append({"view": v, "busy": false})


func of(spec: Dictionary) -> ImageTexture:
	var key := JSON.stringify(spec)
	if not _cache.has(key):
		var t := ImageTexture.create_from_image(Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8))
		_cache[key] = t
		_queue.append([spec.duplicate(true), t])
	return _cache[key]


func _process(_dt: float) -> void:
	for b in _booths:
		if not b.busy and _queue:
			_take(b, _queue.pop_front())


func _take(b: Dictionary, job: Array) -> void:
	b.busy = true
	var s := Squishy.new(job[0])
	s.rotation.y = -.22
	b.view.add_child(s)
	b.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 2:   # the first frame may still lack the studio's light
		await RenderingServer.frame_post_draw
	var im: Image = b.view.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	job[1].update(im)
	b.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	s.queue_free()
	b.busy = false
