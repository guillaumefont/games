extends SceneTree
## Boards laid out from patterns that real tables use, instead of searched for (Guillaume,
## 2026-12-10: "take inspiration from existing boards"). Each pattern places its shots where real
## designers put them, aims every mouth at the opposite flipper (cross-flipper shots), and the
## simulator only checks and fine-tunes. Writes <out>/<id>.json and <id>_dump.json for
## tools/board_plan.py:
##   godot --headless --path . --script tools/board_patterns.gd -- [out_dir]

const AIM_FROM_L := Vector2(19.0, 17.0)   # where a left-flipper shot leaves the flipper
const AIM_FROM_R := Vector2(29.0, 17.0)


static func aim(c: Vector2, from_left: bool) -> Vector2:
	return (c - (AIM_FROM_L if from_left else AIM_FROM_R)).normalized()


static func ramp(c: Vector2, from_left: bool, high: bool, half := 3.6) -> Dictionary:
	var d := aim(c, from_left)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := {"mouth": [c.x, c.y], "dir": [d.x, d.y], "half": half, "wire": true, "flipper": 0 if from_left else 1,
		"path": BoardGen.ramp_path(c, d, d.x < 0.0, high, rng)}
	if r.path.is_empty():
		push_error("ramp at %s has no ride" % c)
	return r


static func facing(c: Vector2, from_left: bool) -> Array:
	var n := -aim(c, from_left)
	return [n.x, n.y]


static func orbit(side: String) -> Dictionary:
	return {"side": side, "guide_x": 4.6 if side == "left" else Table.PLAY_W - 4.6, "y0": 48.0,
		"y1": 95.5 if side == "left" else 97.0}


static func cups(c: Vector2, sp := 9.6, rot := 0.0) -> Array:
	var out := []
	for k in 3:
		var a := rot + PI / 2.0 + k * TAU / 3.0
		var p := c + Vector2(cos(a), sin(a)) * sp / sqrt(3.0)
		out.append([p.x, p.y])
	return out


## The 90s fan: left orbit, left ramp, centre saucer, right ramp, right orbit, every ramp a
## cross shot that returns to the flipper on its far side; pops up top between the ramps.
static func fan() -> Dictionary:
	return {"name": "La Brasserie", "pattern": "fan",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [ramp(Vector2(14.0, 60.0), false, false), ramp(Vector2(34.0, 60.0), true, true)],
		"scoop": {"p": [24.0, 73.0], "kick": [0.0, -150.0]},
		"banks": [],
		"standups": [{"c": [18.0, 82.0], "n": facing(Vector2(18, 82), false), "w": 3.5},
			{"c": [30.0, 82.0], "n": facing(Vector2(30, 82), true), "w": 3.5}],
		"bumpers": cups(Vector2(24.0, 95.0)),
		"lanes": {"guides": [15.0, 21.0, 27.0, 33.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [24.0, 73.0], "half": 3.6, "trigger": "ramp+orbit+standup", "goal": 5}]}


## The 70s/80s side bank: a long drop bank down the left, one ramp on the right, a saucer on
## the right wall, a left orbit, pops in the middle under the top lanes.
static func side_bank() -> Dictionary:
	return {"name": "Le Tabac", "pattern": "side_bank",
		"orbits": [orbit("left")],
		"ramps": [ramp(Vector2(33.5, 61.0), true, false)],
		"scoop": {"p": [32.0, 82.0], "kick": [0.0, -150.0]},
		"banks": [{"c": [16.0, 63.0], "n": facing(Vector2(16, 63), false), "count": 4, "w": 2.7}],
		"standups": [{"c": [24.0, 74.0], "n": [0.0, -1.0], "w": 3.5}],
		"bumpers": cups(Vector2(22.0, 93.0), 10.0, 0.2),
		"lanes": {"guides": [12.0, 18.0, 24.0, 30.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [32.0, 82.0], "half": 3.6, "trigger": "bank", "goal": 1}]}


## Loop and stack: both orbits make one loop round the top, a left ramp, a drop bank on the
## right, pops tucked in the upper right where the right orbit lets out, a saucer upper left.
static func loop_stack() -> Dictionary:
	return {"name": "Le Comptoir", "pattern": "loop_stack",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [ramp(Vector2(15.0, 63.0), false, false)],
		"scoop": {"p": [16.0, 84.0], "kick": [10.0, -150.0]},
		"banks": [{"c": [33.0, 61.0], "n": facing(Vector2(33, 61), true), "count": 3, "w": 2.7}],
		"standups": [{"c": [24.0, 73.0], "n": [0.0, -1.0], "w": 3.5}],
		"bumpers": cups(Vector2(31.0, 93.0), 9.6, 0.3),
		"lanes": {"guides": [15.0, 21.0, 27.0, 33.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [16.0, 84.0], "half": 3.6, "trigger": "drop+orbit", "goal": 4}]}


## The spec with its crates blown away: the shots behind them are measured open.
static func opened(spec: Dictionary) -> Dictionary:
	var o := spec.duplicate(true)
	o.digital = o.digital.filter(func(d): return d.kind != "crates")
	return o


## Fine-tuning in the simulator: turns each ramp mouth a few degrees, and moves the saucer a
## little, to bring each shot's window (real ms, from its own flipper) near TARGET_MS: hard
## enough to miss, makeable (Guillaume: "make it more of a challenge").
const TARGET_MS := 14.0


static func _window(spec: Dictionary, shot: String, fi: int) -> float:
	var sw := BoardGen.sweep(opened(spec))
	var total := 0.0
	for k in sw.shots:
		var sh: Dictionary = sw.shots[k]
		if sh.shot == shot and sh.flipper == fi:
			total += sh.total
	return total


static func tune(spec: Dictionary) -> void:
	for i in spec.ramps.size():
		if "saucer" in OS.get_cmdline_user_args():
			break
		var r: Dictionary = spec.ramps[i]
		var c := Board.v2(r.mouth)
		var d0 := Board.v2(r.dir)
		var best := [INF, r.duplicate(true)]
		for deg in [0.0, -4.0, 4.0, -8.0, 8.0]:
			var d := d0.rotated(deg_to_rad(deg))
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var path := BoardGen.ramp_path(c, d, d.x < 0.0, i == 1, rng)
			if path.is_empty():
				continue
			spec.ramps[i] = r.duplicate(true)
			spec.ramps[i].dir = [d.x, d.y]
			spec.ramps[i].path = path
			var w := _window(spec, "ramp:%d" % i, r.flipper)
			print("    ramp %d turned %+.0f deg: %.0f ms" % [i, deg, w])
			if absf(w - TARGET_MS) < best[0]:
				best = [absf(w - TARGET_MS), spec.ramps[i].duplicate(true)]
		spec.ramps[i] = best[1]
	if spec.has("scoop"):
		var p0 := Board.v2(spec.scoop.p)
		var best := [INF, p0]
		for off in [Vector2.ZERO, Vector2(-3, 0), Vector2(3, 0), Vector2(-3, -3), Vector2(3, -3), Vector2(0, 3)]:
			spec.scoop.p = [p0.x + off.x, p0.y + off.y]
			var w := maxf(_window(spec, "scoop:0", 0), _window(spec, "scoop:0", 1))
			print("    saucer moved %s: %.0f ms" % [off, w])
			if absf(w - TARGET_MS) < best[0]:
				best = [absf(w - TARGET_MS), p0 + off]
		spec.scoop.p = [best[1].x, best[1].y]
		for st in spec.standups:     # standups beside the saucer move with it
			if Board.v2(st.c).distance_to(p0) < 10.0:
				st.c = [st.c[0] + best[1].x - p0.x, st.c[1] + best[1].y - p0.y]
		for d in spec.digital:
			if d.kind == "crates":
				d.c = spec.scoop.p.duplicate()


## The simulator's say: each shot's window and tier, the doc's gates, bot games.
static func check(spec: Dictionary) -> Dictionary:
	if spec.has("scoop"):
		var ej := BoardGen.scoop_eject(opened(spec))
		spec.scoop.kick = [ej[0].x, ej[0].y]
		print("  saucer eject %s, %.0f%% to a flipper" % [ej[0], ej[1] * 100.0])
	var o := opened(spec)
	var sw := BoardGen.sweep(o)
	var m := BoardGen.metrics(o, sw, BoardGen.markov(o, sw))
	for sh in m.shots:
		print("  %-10s from %s  %4.0f ms  %s" % [sh.shot, "LR"[sh.flipper], sh.total, sh.tier])
	print("  F %.2f, ball time %.0f s" % [m.fitness, m.metrics.ball_time[0]])
	print("  launch %.2f, rest points %d" % [BoardGen.launch_rate(spec), BoardGen.rest_points(spec, 4.0).size()])
	var games := BoardGen.bot_games(spec, 3)
	print("  bot games end %s, %.0f s a ball" % [games[0], games[1]])
	return sw


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/pat"
	DirAccess.make_dir_recursive_absolute(out)
	for spec in [fan(), side_bank(), loop_stack()]:
		var id: String = spec.name.to_snake_case()
		if args.size() > 2 and not id in args.slice(2):
			continue
		spec.id = id
		var sw := {}
		if "tune" in args:
			tune(spec)
		if "check" in args or "tune" in args:
			sw = check(spec)     # also sets the saucer's kick
		var f := FileAccess.open(out + "/%s.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(spec, "\t"))
		f.close()
		f = FileAccess.open(out + "/%s_dump.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(BoardGen.dump(spec, sw)))
		f.close()
		print("wrote ", id)
	quit()
