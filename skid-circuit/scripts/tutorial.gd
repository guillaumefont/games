class_name Tutorial
extends RefCounted
## The first-run lesson, played on Drift Park with Score Attack's scoring: steer, hold a turn to
## slide, see two bends judged, then finish the lap. Each step waits until you have done it.

const TRACK := "driftpark"

var game: Game
var step := 0
var wait := 1.0      # pause between steps, so the "Nice!" can be read
var shown := -1
var t_step := 0.0
var seen_left := false
var seen_right := false
var start_lap := 0
var start_judged := 0
var done := false


func _init(g: Game) -> void:
	game = g


func steps(touch: bool) -> Array:
	return [
		["The car does the gas. You only steer.",
			"Turn the wheel at the bottom with your thumb. Let go and it springs back." if touch else "Steer with the arrows (or A / D). Try both ways."],
		["Swing hard to drift",
			("Throw the wheel past the marks around it: the tail breaks loose. Then ease off: the drift holds. Let go to straighten." if touch else "Keep the key down: the tail breaks loose. Let go to straighten.") + " Sliding is what scores."],
		["Every bend is judged",
			"Out of 100: a big steady angle, sideways all the way round, and close to the striped post on the inside. Swing straight from one slide into the next bend to LINK it: +50%."],
		["Now finish the lap",
			"Keep off the grass: it zeroes the bend and costs %d points. The lap ends at the chequered line." % Drift.PENALTY],
	]


func update(dt: float) -> void:
	if done:
		return
	var p := game.player
	var list := steps(game.touch_seen)
	if wait > 0.0:
		wait -= dt
		if wait <= 0.0:
			_enter(step)
		return
	if shown != step:
		_enter(step)
	if game.race.time < 0.0:
		return
	t_step += dt
	var ok := false
	match step:
		0:
			if p.in_steer > 0.3:
				seen_right = true
			if p.in_steer < -0.3:
				seen_left = true
			ok = seen_left and seen_right and t_step > 3.0
		1:
			ok = p.drift >= 0.45
		2:
			ok = (game.drift != null and game.drift.judged >= start_judged + 2) or t_step > 30.0  # never stuck on it
		3:
			ok = p.lap > start_lap
	game.hud.coach(list[step][0], list[step][1], step + 1, list.size())
	if ok:
		game.sfx.shot("win", 0.5)
		step += 1
		t_step = 0.0
		if step >= list.size():
			done = true
			game.hud.coach("", "", 0, 0)
			game.tutorial_done()
		else:
			game.hud.flash("Nice!", "", 1.0, true)
			wait = 1.2


func _enter(s: int) -> void:
	shown = s
	if s == 2:
		start_judged = game.drift.judged if game.drift else 0
	if s == 3:
		start_lap = maxi(1, game.player.lap)
