class_name Looks
extends RefCounted
## Each board's look (Guillaume, 2026-12-31: "find a quiet theme for each of the boards"): its
## colours and materials, and a four-letter word for its top lanes. The pictures and the sky its
## metal mirrors are in boards/looks/<id>_floor.png, _tops.png and _env.hdr, all drawn by
## tools/looks/make.py. A board without an entry keeps the plain café colours.
##
## palette: Stage's colours (the menus and the score display use them too). mats: materials by part
## (Stage.part). label: painted words; lane_letters: the top lanes; sign: ZINC up the shooter lane.

const DIR := "res://boards/looks/"
const WORD := "CAFE"             # the top lanes' word on a board without a look

const ALL := {
	# a zen garden: raked sand, dark stones, moss (picked by Guillaume, 2026-12-31)
	"ensemble": {
		"word": "CALM",
		"palette": {"cream": "efe6d4", "paper": "fffaf0", "green": "4b5250", "green_dark": "6b6a55", "red": "c8683f", "amber": "ffc860", "navy": "3c4341", "sand": "6d6552"},
		"label": "4b5250", "lane_letters": "5d6b45", "sign": "6b6a55",
		"caps": ["c8683f", "7f9160"], "rings": ["fffaf0", "e6d9c1", "fffaf0"],
		"floor": {"rough": 0.9, "spec": 0.08}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "a88a66", "rough": 0.7, "spec": 0.2}, "cabinet": {"color": "8c7252"}, "wood": {"color": "a88a66"},
			"lip": {"color": "cdbb9c", "rough": 0.5}, "wire": {"color": "8b8f8c", "rough": 0.25, "metal": 0.8},
			"drain": {"color": "3c4341"}, "ball": {"color": "9aa0a6", "rough": 0.12, "metal": 0.9, "spec": 0.6},
		},
	},
	# the deep: dark water, coral, an octopus's shadow
	"carrefour": {
		"word": "DEEP",
		"palette": {"cream": "0e4263", "paper": "123f5c", "green": "c9f2ec", "green_dark": "8fdcd6", "red": "ff7d68", "amber": "ffd27a", "navy": "eafff8", "sand": "0a2a4b"},
		"label": "c9f2ec", "lane_letters": "ffffff", "sign": "c9f2ec",
		"caps": ["ff7d68", "ff7d68"], "rings": ["fff3ea", "ff7d68", "fff3ea"],
		"floor": {"rough": 0.45, "spec": 0.35}, "tops": {"rough": 0.3, "spec": 0.4},
		"mats": {
			"wall": {"color": "1f7f92"}, "cabinet": {"color": "0a2f4d"}, "wood": {"color": "1f7f92"},
			"lip": {"color": "5fb9bd", "rough": 0.3}, "wire": {"color": "cfe6ea", "rough": 0.2, "metal": 0.85},
			"drain": {"color": "08203a"}, "ball": {"color": "eef2f6", "rough": 0.16, "metal": 0.7, "spec": 0.7},
		},
	},
	# folded paper: white on white, one red
	"eventail": {
		"word": "FOLD",
		"palette": {"cream": "f6f1e8", "paper": "ffffff", "green": "5a4a52", "green_dark": "7c6a72", "red": "ec5a48", "amber": "ffc04a", "navy": "4a3d48", "sand": "c9bcae"},
		"label": "5a4a52", "lane_letters": "ec5a48", "sign": "8c7a80",
		"caps": ["ec5a48", "ec5a48"], "rings": ["ffffff", "ec5a48", "ffffff"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.8, "spec": 0.12},
		"mats": {
			"wall": {"color": "d6cbbc", "rough": 0.8, "spec": 0.15}, "cabinet": {"color": "d3c7b8", "rough": 0.8}, "wood": {"color": "d6cbbc"},
			"lip": {"color": "d9cfc2", "rough": 0.5}, "wire": {"color": "b9b4b0", "rough": 0.25, "metal": 0.7},
			"disc": {"color": "e9e0d3", "rough": 0.6}, "groove": {"color": "cfc3b4", "rough": 0.6},
			"drain": {"color": "5a4a52"}, "ball": {"color": "8d939c", "rough": 0.12, "metal": 0.9, "spec": 0.6},
		},
	},
	# dawn: violet to peach, a pale sun
	"kiosque": {
		"word": "DAWN",
		"palette": {"cream": "8f95c9", "paper": "56528f", "green": "ffffff", "green_dark": "f3ecff", "red": "ff8f7c", "amber": "ffe08a", "navy": "ffffff", "sand": "5a5590"},
		"label": "7a5f95", "lane_letters": "ffffff", "sign": "7a5f95",
		"caps": ["ff9a86", "8a86bd"], "rings": ["ffffff", "ffe3d0", "ffffff"],
		"floor": {"rough": 0.6, "spec": 0.2}, "tops": {"rough": 0.3, "spec": 0.4},
		"mats": {
			"wall": {"color": "8a86bd", "rough": 0.5, "spec": 0.3}, "cabinet": {"color": "6c69a3"}, "wood": {"color": "8a86bd"},
			"lip": {"color": "e6dcf0", "rough": 0.4}, "wire": {"color": "f4eef6", "rough": 0.2, "metal": 0.75},
			"drain": {"color": "5a5590"}, "ball": {"color": "a4a9b4", "rough": 0.12, "metal": 0.9, "spec": 0.6},
		},
	},
	# misty hills: sage greens, one amber light
	"relais": {
		"word": "MIST",
		"palette": {"cream": "e6ece4", "paper": "f8f8f2", "green": "3f6b5c", "green_dark": "35564b", "red": "d5803a", "amber": "f5bd5a", "navy": "2f4a41", "sand": "5f8575"},
		"label": "35564b", "lane_letters": "35564b", "sign": "5f8575",
		"caps": ["e39a3b", "6f9283"], "rings": ["f8f6ec", "c5d5c7", "f8f6ec"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "86a596", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "4d7568"}, "wood": {"color": "86a596"},
			"lip": {"color": "f2f4ec", "rough": 0.5}, "wire": {"color": "a9b5ae", "rough": 0.22, "metal": 0.8},
			"drain": {"color": "35564b"}, "ball": {"color": "959ca2", "rough": 0.12, "metal": 0.9, "spec": 0.6},
		},
	},
}

## Parts drawn the same on every board that has a look.
const SHARED := {
	"zinc": {"color": "e2e6ea", "rough": 0.2, "metal": 0.9},
	"ramp": {"color": "f4f8fa", "alpha": 0.13, "rough": 0.05, "spec": 0.8},
	"ramp_side": {"color": "ffffff", "alpha": 0.24, "rough": 0.05, "spec": 0.8},
}


static func of(spec: Dictionary) -> Dictionary:
	return ALL.get(str(spec.get("id", "")), {})


## The word the top lanes spell.
static func word(spec: Dictionary) -> String:
	return of(spec).get("word", WORD)
