class_name Looks
extends RefCounted
## Each board's look (Guillaume, 2026-12-31: "find a quiet theme for each of the boards"): its
## colours and materials, and a four-letter word for its top lanes. The pictures and the sky its
## metal mirrors are in boards/looks/<id>_floor.png, _tops.png and _env.hdr, all drawn by
## tools/looks/make.py. A board without an entry keeps the plain café colours.
##
## ENSEMBLE is Guillaume's pick; the others are classic pinball themes drawn as cleanly (2026-12-31:
## "You can also be inspired by classic pinball themes but with a clean esthetics").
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
			"lip": {"color": "cdbb9c", "rough": 0.5}, "drain": {"color": "3c4341"},
		},
	},
	# the western: mesas at sundown and a cactus
	"carrefour": {
		"word": "WEST",
		"palette": {"cream": "f0d3b0", "paper": "fdf6ea", "green": "6b3f28", "green_dark": "7f4e33", "red": "b8452c", "amber": "ffc860", "navy": "57341f", "sand": "a56a48"},
		"label": "5b3420", "lane_letters": "5b3420", "sign": "7f4e33",
		"caps": ["c94f35", "4f7a62"], "rings": ["fdf6ea", "f0d3b0", "fdf6ea"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {"wall": {"color": "8a5a3c", "rough": 0.7, "spec": 0.2}, "cabinet": {"color": "6f452c"}, "wood": {"color": "8a5a3c"}, "lip": {"color": "f3e2c8", "rough": 0.5}, "drain": {"color": "57341f"}},
	},
	# cards: a hand held like a fan, on felt
	"eventail": {
		"word": "ACES",
		"palette": {"cream": "5f8d77", "paper": "355648", "green": "f6efdc", "green_dark": "dfe8dc", "red": "ff9a85", "amber": "ffd070", "navy": "f6efdc", "sand": "3c5f51"},
		"label": "f6efdc", "lane_letters": "f6efdc", "sign": "f6efdc",
		"caps": ["d1493c", "2d3b38"], "rings": ["fbf7ec", "d1493c", "fbf7ec"],
		"floor": {"rough": 0.9, "spec": 0.08}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "3f6354", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "355648"}, "wood": {"color": "3f6354"}, "lip": {"color": "dfe8dc", "rough": 0.5}, "drain": {"color": "24302c"},
			"disc": {"color": "2d3b38", "rough": 0.5}, "groove": {"color": "fbf7ec", "rough": 0.6},
		},
	},
	# the circus: a seal and its ball
	"kiosque": {
		"word": "SHOW",
		"palette": {"cream": "f3e8d3", "paper": "fffaf0", "green": "34506a", "green_dark": "3f5c77", "red": "d5533f", "amber": "ffc860", "navy": "2a4259", "sand": "8b9aa5"},
		"label": "34506a", "lane_letters": "34506a", "sign": "34506a",
		"caps": ["d5533f", "e8b04a"], "rings": ["fffaf0", "d5533f", "fffaf0"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "4b6883", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "34506a"}, "wood": {"color": "4b6883"}, "lip": {"color": "fff6e6", "rough": 0.5}, "drain": {"color": "2a4259"}},
	},
	# space: a ringed planet and a small rocket
	"relais": {
		"word": "STAR",
		"palette": {"cream": "262c52", "paper": "323965", "green": "f3e9f0", "green_dark": "d9d6ec", "red": "f0946f", "amber": "ffd27a", "navy": "f3e9f0", "sand": "1c2142"},
		"label": "e8e4f4", "lane_letters": "ffffff", "sign": "d9d6ec",
		"caps": ["eda27f", "8f97cf"], "rings": ["fbf4ee", "f6dcb8", "fbf4ee"],
		"floor": {"rough": 0.5, "spec": 0.3}, "tops": {"rough": 0.4, "spec": 0.35},
		"mats": {
			"wall": {"color": "6771ad", "rough": 0.45, "spec": 0.4}, "cabinet": {"color": "20264a"}, "wood": {"color": "6771ad"}, "lip": {"color": "b9bfe4", "rough": 0.4}, "drain": {"color": "181c3a"},
			"wire": {"color": "e2e2f0", "rough": 0.2, "metal": 0.85}, "ball": {"color": "eef0f6", "rough": 0.16, "metal": 0.7, "spec": 0.7},
		},
	},
	# the toy train: a small red engine and its steam
	"train": {
		"word": "GARE",
		"palette": {"cream": "d3e3dc", "paper": "f7fbf6", "green": "2c565c", "green_dark": "386970", "red": "cf4b3a", "amber": "ffc860", "navy": "234549", "sand": "8fb0aa"},
		"label": "2c565c", "lane_letters": "2c565c", "sign": "2c565c",
		"target": "3f7fb5", "caps": ["cf4b3a", "e6ad45"], "rings": ["fbfaf2", "cf4b3a", "fbfaf2"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.55, "spec": 0.22},
		"mats": {"wall": {"color": "47797e", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "2c565c"}, "wood": {"color": "47797e"}, "lip": {"color": "f3f7ef", "rough": 0.5}, "drain": {"color": "234549"}},
	},
	# the ice-cream maker: a cone with three scoops, chocolate blocks on strawberry
	"glacier": {
		"word": "CONE",
		"palette": {"cream": "f3d8d6", "paper": "fffaf4", "green": "5f3b30", "green_dark": "7a4f40", "red": "cf4a68", "amber": "ffd27a", "navy": "4f3027", "sand": "b98a7c"},
		"label": "5f3b30", "lane_letters": "5f3b30", "sign": "5f3b30",
		"target": "7fa565", "caps": ["d8597a", "9fbf7f"], "rings": ["fffaf4", "f6e3b0", "fffaf4"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.55, "spec": 0.22},
		"mats": {"wall": {"color": "855747", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "5f3b30"}, "wood": {"color": "855747"}, "lip": {"color": "fdf0e0", "rough": 0.5}, "drain": {"color": "4f3027"}},
	},
	# the farmyard: a white hen on her nest, sky blue blocks on corn yellow
	"poule": {
		"word": "OEUF",
		"palette": {"cream": "f4e0a4", "paper": "fffaf0", "green": "35607a", "green_dark": "46748f", "red": "d2433a", "amber": "ffc44d", "navy": "2c4f66", "sand": "a8a98a"},
		"label": "35607a", "lane_letters": "35607a", "sign": "35607a",
		"target": "d2433a", "caps": ["d2433a", "fffaf0"], "rings": ["fffaf0", "d2433a", "fffaf0"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.55, "spec": 0.22},
		"mats": {"wall": {"color": "5a8ba6", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "35607a"}, "wood": {"color": "5a8ba6"}, "lip": {"color": "fff8ea", "rough": 0.5}, "drain": {"color": "2c4f66"}},
	},
	# the lagoon: an open shell with pearls, white coral walls and coral targets on turquoise water
	"lagon": {
		"word": "AZUR",
		"palette": {"cream": "86cfd0", "paper": "fffaf0", "green": "1f5f6b", "green_dark": "f6efe2", "red": "ee7a5f", "amber": "ffd27a", "navy": "1c4a57", "sand": "5faeb2"},
		"label": "1f5f6b", "lane_letters": "1f5f6b", "sign": "1f5f6b",
		"target": "ee7a5f", "caps": ["ee7a5f", "fffaf0"], "rings": ["fffaf0", "ee7a5f", "fffaf0"],
		"floor": {"rough": 0.6, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {"wall": {"color": "ece2d0", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "e9dfcd"}, "wood": {"color": "f6efe2"}, "lip": {"color": "ffffff", "rough": 0.4}, "drain": {"color": "1c4a57"}},
	},
	# the xylophone: seven coloured bars on pale wood, the rest in lavender and plum
	"xylo": {
		"word": "NOTE",
		"palette": {"cream": "cdc6e4", "paper": "fffaf2", "green": "4a3b78", "green_dark": "f0dcb8", "red": "d9776c", "amber": "e8cb72", "navy": "3a2f5e", "sand": "a79cc9"},
		"label": "4a3b78", "lane_letters": "4a3b78", "sign": "4a3b78",
		"target": "6a56a3", "caps": ["6a56a3", "fffaf2"], "rings": ["fffaf2", "6a56a3", "fffaf2"],
		"floor": {"rough": 0.7, "spec": 0.2}, "tops": {"rough": 0.55, "spec": 0.25},
		"mats": {"wall": {"color": "e9cf9f", "rough": 0.6, "spec": 0.25}, "cabinet": {"color": "e6ca98"}, "wood": {"color": "e9cf9f"}, "lip": {"color": "fffaf2", "rough": 0.5}, "drain": {"color": "3a2f5e"}},
	},
}

## Parts drawn the same on every board that has a look.
const SHARED := {
	"ball": {"color": "9aa0a6", "rough": 0.12, "metal": 0.9, "spec": 0.6},
	"wire": {"color": "8b8f8c", "rough": 0.25, "metal": 0.8},
	"zinc": {"color": "e2e6ea", "rough": 0.2, "metal": 0.9},
	"ramp": {"color": "f4f8fa", "alpha": 0.13, "rough": 0.05, "spec": 0.8},
	"ramp_side": {"color": "ffffff", "alpha": 0.24, "rough": 0.05, "spec": 0.8},
}


static func of(spec: Dictionary) -> Dictionary:
	return ALL.get(str(spec.get("id", "")), {})


## The word the top lanes spell.
static func word(spec: Dictionary) -> String:
	return of(spec).get("word", WORD)
