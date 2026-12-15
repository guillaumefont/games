extends SceneTree
# How each difficulty level (scripts/difficulty.gd) plays against stand-in players. Each stand-in
# (the AI driver with a slower cap, a sloppier hook and some late hooks that run wide, often into
# the wall) races campaign race events of every world, with the campaign's tier and catch-up, on
# Easy, Normal and Hard. Prints the average place and the share of wins per world and level.
# Usage: godot --headless --path . --script tools/difficulty_sweep.gd  (RUNS=n seeds, EVERY=k: every k-th race event)
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Defs = preload("res://scripts/track_defs.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const PLAYERS := [
	{ "name": "scrappy", "skill": 0.95, "aim": 2.2, "blunder": 0.0 },
	{ "name": "walls", "skill": 0.97, "aim": 2.0, "blunder": 0.15 },
]

func _race(d: Dictionary, variant: String, tier: int, diff: int, pl: Dictionary) -> int:
	var race := Race.new(TrackData.new(d, variant), "race", 1)
	race.set_difficulty(diff)
	race.set_rivals(tier, true)
	var me = race.cars[0]
	me.skill = pl["skill"]; me.aim = pl["aim"]; me.blunder = pl["blunder"]
	var dt := 1.0 / 60.0
	while race.clock < 300.0 and not race.cars.all(func(c): return c.finished):
		race.ai_think(me, dt)
		race.inputs[0]["held"] = me.hook >= 0
		race.update(dt)
		race.events.clear()
	return race.standings().find(me) + 1

func _init() -> void:
	var runs := int(OS.get_environment("RUNS")) if OS.get_environment("RUNS") != "" else 2
	var every := int(OS.get_environment("EVERY")) if OS.get_environment("EVERY") != "" else 2
	var by_world := {}
	var k := 0
	for i in Campaign.count():
		var e := Campaign.event(i)
		if e["mode"] != "race": continue
		k += 1
		if k % every: continue
		by_world.get_or_add(Campaign.chapter_of(i), []).append(e)
	for pl in PLAYERS:
		for w in by_world:
			var line := "%-8s %-7s" % [pl["name"], Rivals.tier_name(Rivals.campaign_tier(w))]
			for diff in Difficulty.LEVELS.size():
				var places := 0; var wins := 0; var n := 0
				for e in by_world[w]:
					for r in runs:
						seed(900 + r)
						var p := _race(Defs.TRACKS[e["track"]], e["variant"], Rivals.campaign_tier(w), diff, pl)
						places += p; wins += 1 if p == 1 else 0; n += 1
				line += "  %s %.2f (%d%% wins)" % [Difficulty.name_of(diff), float(places) / n, 100 * wins / n]
			printerr(line)
	quit()
