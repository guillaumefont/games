extends SceneTree
## The model's dynamic checks on a packed board (the static rules are in tools/model/zmodel.py):
## no rest points, launches reach the upper field, the shot fan from each flipper (where 32 flips
## per flipper go first), and the bot's games (seconds per ball, shots made per game).
##   godot --headless --path . --script tools/model/check.gd -- <id|zinc> [fast]
var paths := []          # every fan shot's path, written to $FAN_OUT for plan.py
const GOALS := ["ramp", "ramp_fail", "orbit", "scoop", "drop", "standup", "lane", "bumper"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "zinc"
	var fast := args.size() > 1 and args[1] == "fast"
	var spec: Dictionary = {} if id == "zinc" else Boards.spec(id)
	if id.ends_with(".json"):
		spec = JSON.parse_string(FileAccess.get_file_as_string(id))
	var only := args[2] if args.size() > 2 else ""      # "U": only that flipper's fan, no games
	print("== ", id)
	if not fast:
		var rest := BoardGen.rest_points(spec, 3.0)
		print("rest points: ", rest.size(), " ", rest.slice(0, 6))
		print("launch rate: %.0f%%" % (BoardGen.launch_rate(spec) * 100.0))
		if spec.has("scoop"):
			var ok := 0
			for k in 6:
				var kick: Vector2 = Board.v2(spec.scoop.kick).rotated(deg_to_rad((k - 2.5) * 1.6)) * (1.0 + (k % 3 - 1) * 0.05)
				ok += 1 if BoardGen._eject_ok(spec, kick) else 0
			print("scoop eject to a flipper: %d/6, best: %s" % [ok, BoardGen.scoop_eject(spec)])
	var fans := {}
	var nfl := 3 if (spec.is_empty() or spec.has("upper")) else 2
	var names := ["L", "R", "U"]
	for k in spec.get("flippers", []).size():   # more playfield flippers: U2, U3...
		names.append("U%d" % (k + 2))
	var fis: Array = range(nfl)
	var first_extra: int = 3 + spec.get("deck", {}).get("flippers", []).size()
	for k in spec.get("flippers", []).size():
		fis.append(first_extra + k)
	for j in fis.size():
		var fi: int = fis[j]
		var nm: String = names[j]
		if only != "" and only != "fans" and nm != only:
			continue
		var tally := {}
		for k in 16:
			var d := 0.12 + 0.88 * k / 15.0
			for roll in [0.0, 80.0]:
				var hit := shot(spec, fi, d, roll)
				tally[hit] = tally.get(hit, 0) + 1
		fans[nm] = tally
		print("fan ", nm, ": ", tally)
	if OS.get_environment("FAN_OUT") != "":
		var f := FileAccess.open(OS.get_environment("FAN_OUT"), FileAccess.WRITE)
		f.store_string(JSON.stringify(paths))
		f.close()
	if only != "":
		quit()
		return
	var games := 4 if fast else 8
	var made := {}
	var secs := 0.0
	for g in games:
		var sim := Sim.new(300 + g, spec)
		var bot := Bot.new(300 + g)
		sim.step({"start": true})
		for i in int(20.0 * 60.0 * Sim.HZ):
			sim.step(bot.input(sim))
			for e in sim.events:
				if e[0] in ["ramp", "orbit", "scoop", "drop", "standup", "disc", "spinner", "lane", "bumper", "ramp_fail", "flip_hit"]:
					var k: String = e[0] + (str(e[1]) if e[0] in ["ramp", "ramp_fail"] else "")
					made[k] = made.get(k, 0) + 1
			if sim.state == "over":
				break
		secs += sim.t
	var per := {}
	for k in made:
		per[k] = snappedf(made[k] / float(games), 0.1)
	print("bot: %.1f s per ball; per game: %s" % [secs / (games * Sim.BALLS_PER_GAME), per])
	quit()


## A ball set on flipper fi at fraction d along it (rolling down it at `roll`), flipped: what it
## reaches first.
func shot(spec: Dictionary, fi: int, d: float, roll: float) -> String:
	var s := Sim.new(1, spec)
	s.start_game()
	s.ball_save = 30.0
	var f: Sim.Flipper = s.flippers[fi]
	var b: Sim.Ball = s.balls[0]
	var ang := f.angle()
	var dir := Vector2(cos(ang), sin(ang))
	var n := Vector2(-dir.y, dir.x)
	if n.y < 0.0:
		n = -n
	var r := lerpf(Table.FLIP_R1, Table.FLIP_R2, d)
	b.p = f.pivot + dir * f.len * d + n * (r + Table.BALL_R + 0.05)
	b.v = -dir * roll
	var key := "left" if not f.right else "right"
	if fi >= 2:
		key = "right" if f.right else "left"
	var pts := []
	var hit := "none"
	for i in 200:
		s.step({key: true})
		if i % 3 == 0:
			pts.append([snappedf(b.p.x, 0.1), snappedf(b.p.y, 0.1)])
		for e in s.events:
			if e[0] in GOALS and hit == "none":
				hit = e[0] + (str(e[1]) if e[0] in ["ramp", "ramp_fail", "drop"] else "")
		if hit != "none":
			break
		if not (b in s.balls):
			hit = "drain"
			break
	paths.append({"f": fi, "hit": hit, "pts": pts})
	return hit
