class_name Tutorial
extends RefCounted
## The first-run lesson, played on Pine Hairpins: steer, drift (the brake), boost, the racing
## line, the slipstream, then a full lap. Each step waits until you have done it.

const TRACK := "pines"

var game: Game
var step := 0
var wait := 1.0      # pause between steps, so the "Nice!" can be read
var shown := -1
var t_step := 0.0
var seen_left := false
var seen_right := false
var hold := 0.0
var start_lap := 0
var rival: Sim.Car
var done := false


func _init(g: Game) -> void:
	game = g


func steps(touch: bool) -> Array:
	return [
		["The car does the gas. You only steer.",
			"Turn the wheel at the bottom with your thumb. Let go and it springs back." if touch else "Steer with the arrows (or A / D). Try both ways."],
		["Hold a turn to drift",
			("Turn the wheel further, past the orange marks: the tail steps out." if touch else "Keep the key down: the tail steps out.") + " A drift scrubs speed, so it is your brake for hairpins."],
		["Let go to boost",
			"Straighten up after a drift and its charge fires a boost. Longer drift, bigger boost."],
		["Stay on the racing line",
			"The dark rubbered line grips best. The dusty edges slide, and running onto the grass drags dirt onto the road."],
		["Slipstream",
			"Tuck in right behind Vega: the air in its wake pulls you along faster."],
		["Now finish the lap",
			"Drift into the corners, boost out of them. The lap ends at the chequered line."],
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
			ok = p.drift >= 0.45 or p.boost > 0.0
		2:
			ok = p.boost > 0.0
		3:
			if p.grip >= 0.97 and p.surface == "road":
				hold += dt
			ok = hold > 4.0
		4:
			if p.draft > 0.2:
				hold += dt
			ok = hold > 0.4 or t_step > 25.0  # never stuck on it: Vega may get away
		5:
			ok = p.lap > start_lap
	game.hud.coach(list[step][0], list[step][1], step + 1, list.size())
	if ok:
		game.sfx.shot("win", 0.5)
		step += 1
		hold = 0.0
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
	var p := game.player
	if s == 4 and rival == null:
		rival = _spawn_rival(p)
	if s == 5:
		start_lap = p.lap if p.lap > 0 else 1


## A slower car just ahead on the racing line, to tuck in behind.
func _spawn_rival(p: Sim.Car) -> Sim.Car:
	var t := game.race.track
	var c := Sim.Car.new()
	c.name = "Vega"
	c.color = Sim.ROSTER[0].color
	c.skill = 0.8
	c.ai = Sim.make_ai(0.8)
	c.ai.bias = 0.0
	c.idx = (p.idx + roundi(18.0 / t.ds)) % t.n
	Sim.reset_car(t, c)
	c.lap = p.lap
	c.halfway = p.halfway
	var v := maxf(15.0, p.s * 0.85)
	c.vx = cos(c.h) * v
	c.vy = sin(c.h) * v
	c.s = v
	game.race.cars.append(c)
	game.world.set_race(game.race)
	return c
