extends SceneTree
## A bot plays whole games on the real rules. Every part of the table must be reached,
## balls must last, games must end, and the same inputs must give the same game.

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func play(seed_value: int, max_minutes: float = 20.0) -> Sim:
	var sim := Sim.new(seed_value)
	var bot := Bot.new(seed_value)
	sim.step({"start": true})
	var frames := int(max_minutes * 60.0 * Sim.HZ)
	for i in frames:
		sim.step(bot.input(sim))
		for b in sim.balls:
			if b.state == "play":
				assert(b.p.x > -1.0 and b.p.x < Table.W + 1.0 and b.p.y < Table.TOP + 1.0, "ball left the table")
		if sim.state == "over":
			break
	return sim


func _init() -> void:
	var total := {}
	var games := 6
	var secs := 0.0
	var balls := 0
	var scores := []
	for g in games:
		var sim := play(100 + g)
		check(sim.state == "over", "game %d ends (score %s, %.0f s)" % [g, Sim._fmt(sim.score), sim.t])
		scores.append(sim.score)
		secs += sim.t
		balls += Sim.BALLS_PER_GAME
		for k in sim.game_stats:
			total[k] = total.get(k, 0) + sim.game_stats[k]
	print("  stats over %d games: %s" % [games, total])
	print("  mean time per ball %.1f s, scores %s" % [secs / balls, scores])
	for k in ["bumper", "sling", "lane", "spin", "orbit", "standup", "drop", "bank", "ramp", "scoop"]:
		check(total.get(k, 0) > 0, "the bot reaches: " + k)
	check(secs / balls > 20.0, "a ball lasts more than 20 s on average with a simple player")
	var a := play(5, 4.0)
	var b := play(5, 4.0)
	check(a.score == b.score and a.frame == b.frame, "same inputs, same game (%d)" % a.score)
	print("FAILED %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)
