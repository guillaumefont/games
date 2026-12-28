class_name Marble
extends Node
## The picture of the colour in the bowl: 0 is the base, 1 the colour. Two small screens take turns, each
## drawn from the other (shaders/marble.gdshader), only when something moves.

const SIZE := 320
const SOAK := 1.1              # how fast stirring blends the colour in
const CELLS := 14              # the same stirring, counted on a coarse grid to know how far one is
const LONGEST := .16           # a longer stroke is cut in pieces
var _views := []
var _mats := []
var _front := 0
var _strokes := []
var _drops := []
var _wipe := true
var _dry := PackedFloat32Array()


func _init() -> void:
	_dry.resize(CELLS * CELLS)
	_dry.fill(1)
	for i in 2:
		var v := SubViewport.new()
		v.size = Vector2i(SIZE, SIZE)
		v.disable_3d = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var r := ColorRect.new()
		r.size = Vector2(SIZE, SIZE)
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/marble.gdshader")
		m.set_shader_parameter("soak", SOAK)
		r.material = m
		v.add_child(r)
		add_child(v)
		_views.append(v)
		_mats.append(m)


func clear() -> void:
	_strokes = []
	_drops = []
	_wipe = true
	_dry.fill(1)


## Colour lands at p.
func drop(p: Vector2, r: float, shape := 0.0) -> void:
	_drops.append(Vector4(p.x, p.y, r, shape))


## The finger went from p by v.
func stroke(p: Vector2, v: Vector2) -> void:
	var n := clampi(ceili(v.length() / LONGEST), 1, 6)
	for i in n:
		var s := v / n
		_strokes.append(Vector4(p.x + s.x * i, p.y + s.y * i, s.x, s.y))
	if _strokes.size() > 24:   # a phone that cannot follow skips the oldest
		_strokes = _strokes.slice(-24)


## Counts the stroke, and returns how much of the bowl is stirred, 0 to 1.
func stir(p: Vector2, v: Vector2) -> float:
	var sum := 0.0
	var n := 0
	for i in _dry.size():
		var c := (Vector2(i % CELLS, i / CELLS) + Vector2(.5, .5)) / CELLS * 2 - Vector2.ONE
		if c.length() > .8:
			continue
		_dry[i] *= exp(-(exp(-(c - p - v / 2).length_squared() / .075) + .04) * v.length() * SOAK)
		sum += 1 - _dry[i]
		n += 1
	return sum / n


func texture() -> Texture2D:
	return _views[_front].get_texture()


## Draws the next picture if something moved; returns whether texture() changed.
func step() -> bool:
	if not (_wipe or _strokes or _drops):
		return false
	var m: ShaderMaterial = _mats[1 - _front]
	m.set_shader_parameter("prev", texture())
	m.set_shader_parameter("wipe", 1.0 if _wipe else 0.0)
	for part in [["stroke", _strokes, 8], ["drop", _drops, 4]]:
		var a := PackedVector4Array(part[1].slice(0, part[2]))
		m.set_shader_parameter(part[0] + "_count", a.size())
		a.resize(part[2])
		m.set_shader_parameter(part[0] + "s", a)
	_strokes = _strokes.slice(8)
	_drops = _drops.slice(4)
	_wipe = false
	_front = 1 - _front
	_views[_front].render_target_update_mode = SubViewport.UPDATE_ONCE
	return true
