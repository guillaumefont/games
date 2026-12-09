extends SceneTree
## Bot games: how often each shot is made per game and how long balls last. A quick check
## that the table's pace still reaches everything after a physics change.
func _init() -> void:
	var tally := {}
	var frames := 0
	var games := 12
	for g in games:
		var s := Sim.new(g + 3)
		var bot := Bot.new(g + 11)
		s.start_game()
		var n := 0
		while s.state != "over" and n < 60 * 60 * 12:
			s.step(bot.input(s))
			n += 1
			for e in s.events:
				tally[e[0]] = tally.get(e[0], 0) + 1
		frames += n
	var out := ""
	for k in ["ramp_enter", "ramp_fail", "ramp", "orbit", "scoop", "spinner", "bumper", "sling", "drop", "standup", "inlane", "outlane", "drained", "flip_hit", "saved", "search", "plunge"]:
		out += "%s %.1f  " % [k, tally.get(k, 0) / float(games)]
	print("per game: ", out)
	print("seconds per game %.0f" % (frames / 60.0 / games))
	quit()
