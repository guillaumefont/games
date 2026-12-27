class_name Keen
extends RefCounted
## Keeps the game smooth on a slow phone: draws the mountain with fewer dots when frames come too late.
## The writing on top stays sharp. It only ever goes down, a step at a time, and stops where it no longer helps
## (then it is not the drawing that is slow).

const DOTS := 1.7e6                  # a phone starts with no more than this
const STEPS := 0.12
const LEAST := 0.55
const LATE := 1.0 / 53.0             # s a frame may take on average
const LOOK := 1.5                    # s looked at before deciding

var scale := 1.0
var fps := 0.0
var _view: Viewport
var _phone := false
var _t := 0.0
var _n := 0
var _wait := 4.0                     # s: the first seconds are never smooth
var _before := 0.0                   # the average before the last step down
var _done := false


func setup(v: Viewport) -> void:
	_view = v
	_phone = OS.has_feature("mobile") or OS.has_feature("web")
	if not _phone:
		return
	if DisplayServer.screen_get_refresh_rate() > 75.0:
		Engine.max_fps = 60          # even frames, and a phone that stays cool
	var size := Vector2(DisplayServer.window_get_size())
	set_to(clampf(sqrt(DOTS / maxf(size.x * size.y, 1.0)), 0.7, 1.0))


## What it had come to the last time: it tries one step finer again.
func take(s: float) -> void:
	if _phone and s >= LEAST and s + STEPS < scale:
		set_to(s + STEPS)


func set_to(s: float) -> void:
	scale = s
	_view.scaling_3d_scale = s


func frame(dt: float) -> void:
	if dt > 0.25:                    # back from another app, or loading
		_wait = 1.0
	_wait -= dt
	if _wait > 0.0:
		return
	_t += dt
	_n += 1
	if _t >= LOOK:
		judge(_t / _n)
		_t = 0.0
		_n = 0


func judge(mean: float) -> void:
	fps = 1.0 / mean
	if not _phone or _done:
		return
	if _before > 0.0 and mean > _before * 0.95:
		_done = true                 # no better for it
		set_to(minf(scale + STEPS, 1.0))
		return
	_before = 0.0
	if mean > LATE and scale > LEAST + 0.01:
		_before = mean
		set_to(maxf(scale - STEPS, LEAST))
		_wait = 0.5
