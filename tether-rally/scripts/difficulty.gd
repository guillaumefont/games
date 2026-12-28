# Difficulty (Guillaume, 2026-12-15: "The game is too hard now ... the level that you've set
# could be used for hard difficulty"). Three levels, picked in Settings, saved on the device.
# Hard is the game as tuned on 2026-12-14: the rivals of Rivals.TIERS as they are and walls that
# cost real time (PR 505). Normal and Easy soften both, but never hand out speed: the car, rope
# and engine are the same on every level, only the rivals' pace and tidiness and what a wall
# touch costs change. Special Stages always run on Hard, so every lap on a board is comparable.
extends RefCounted

const EASY := 0
const NORMAL := 1
const HARD := 2
const DEFAULT := NORMAL
const NAMES := ["EASY", "NORMAL", "HARD"]

# rivals: pace is added to the tier's pace (speed cap), aim and blunder multiply the tier's
# hook error and blunder chance, block multiplies how hard they cover the player's line.
# walls (see race.gd): keep is the speed kept on a real hit (Guillaume, 2026-12-27: a wall hit
# almost stops the car, on every level), graze what a light first touch keeps, scrape the drag
# (1/s) while rubbing. Measured with tools/wall_cost.gd (ANG 6 / 12 / 25): Normal about
# 0.23 / 0.39 / 0.68 s, Hard 0.40 / 0.52 / 0.82 s (Easy is close to Normal: the AI's line
# after a hit varies more than the level changes it).
const LEVELS := [
	{ "pace": -0.035, "aim": 1.5, "blunder": 2.0, "block": 0.3,
		"keep": 0.2, "graze": 0.9, "scrape": 0.8 },
	{ "pace": -0.025, "aim": 1.3, "blunder": 1.6, "block": 0.6,
		"keep": 0.15, "graze": 0.85, "scrape": 1.2 },
	{ "pace": 0.0, "aim": 1.0, "blunder": 1.0, "block": 1.0,
		"keep": 0.1, "graze": 0.7, "scrape": 3.0 },
]

static func level(d: int) -> Dictionary:
	return LEVELS[clampi(d, 0, LEVELS.size() - 1)]

static func name_of(d: int) -> String:
	return NAMES[clampi(d, 0, NAMES.size() - 1)]

# the level a run is played on: the player's choice, but Hard on a Special Stage
static func for_run(chosen: int, special_stage: bool) -> int:
	return HARD if special_stage else clampi(chosen, 0, LEVELS.size() - 1)
