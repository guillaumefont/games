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
	# the cycling track: one racing bike on celeste
	"velodrome": {
		"word": "TOUR",
		"target": "f7f3e6",
		"palette": {"cream": "a9d6cd", "paper": "f7f3e6", "green": "5c2436", "green_dark": "74344a", "red": "e2604a", "amber": "ffc95c", "navy": "4a1c2c", "sand": "7fb5ab"},
		"label": "5c2436", "lane_letters": "5c2436", "sign": "74344a",
		"caps": ["e2604a", "f7f3e6"], "rings": ["f7f3e6", "e2604a", "f7f3e6"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "8f4a61", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "74344a"}, "wood": {"color": "8f4a61"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "4a1c2c"}},
	},
	"swing": {
		"word": "JAZZ",
		"target": "fbf1da",
		"palette": {"cream": "ddb268", "paper": "fbf1da", "green": "2b3648", "green_dark": "2b3648", "red": "c4452d", "amber": "ffdf8a", "navy": "1f2836", "sand": "b98d42"},
		"label": "2b3648", "lane_letters": "2b3648", "sign": "2b3648",
		"caps": ["c4452d", "fbf1da"], "rings": ["fbf1da", "c4452d", "fbf1da"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "3d4a60", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "2b3648"}, "wood": {"color": "3d4a60"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "1f2836"}},
	},
	"slalom": {
		"word": "ALPE",
		"target": "fbfaf5",
		"palette": {"cream": "cfdde4", "paper": "fbfaf5", "green": "3d6275", "green_dark": "2f4858", "red": "d8453a", "amber": "ffd98a", "navy": "233642", "sand": "9db5c0"},
		"label": "2f4858", "lane_letters": "2f4858", "sign": "2f4858",
		"caps": ["d8453a", "fbfaf5"], "rings": ["fbfaf5", "d8453a", "fbfaf5"],
		"floor": {"rough": 0.7, "spec": 0.16}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "54798b", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "3d6275"}, "wood": {"color": "54798b"}, "lip": {"color": "ffffff", "rough": 0.5}, "drain": {"color": "233642"}},
	},
	"toucan": {
		"word": "PALM",
		"target": "fdf4e6",
		"palette": {"cream": "e5c8b4", "paper": "fdf4e6", "green": "2f5d50", "green_dark": "24473d", "red": "e8743b", "amber": "ffd27a", "navy": "1d2c27", "sand": "c4a08a"},
		"label": "24473d", "lane_letters": "24473d", "sign": "24473d",
		"caps": ["e8743b", "fdf4e6"], "rings": ["fdf4e6", "e8743b", "fdf4e6"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "437565", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "2f5d50"}, "wood": {"color": "437565"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "1d2c27"}},
	},
	"ballon": {
		"word": "VENT",
		"target": "fcf5ea",
		"palette": {"cream": "cbc4e0", "paper": "fcf5ea", "green": "4b4680", "green_dark": "3a3560", "red": "d9566a", "amber": "f6c673", "navy": "2a2648", "sand": "a69dc6"},
		"label": "3a3560", "lane_letters": "3a3560", "sign": "3a3560",
		"caps": ["d9566a", "fcf5ea"], "rings": ["fcf5ea", "d9566a", "fcf5ea"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "625c9c", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "4b4680"}, "wood": {"color": "625c9c"}, "lip": {"color": "fffaf5", "rough": 0.5}, "drain": {"color": "2a2648"}},
	},
	"phare": {
		"word": "PORT",
		"target": "fdf8ea",
		"palette": {"cream": "efdfa2", "paper": "fdf8ea", "green": "2f6270", "green_dark": "24454f", "red": "d2483a", "amber": "ffcf5c", "navy": "1c363f", "sand": "cdb974"},
		"label": "24454f", "lane_letters": "24454f", "sign": "24454f",
		"caps": ["d2483a", "fdf8ea"], "rings": ["fdf8ea", "d2483a", "fdf8ea"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "417d8c", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "2f6270"}, "wood": {"color": "417d8c"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "1c363f"}},
	},
	"voltige": {
		"word": "AERO",
		"target": "fff6e6",
		"palette": {"cream": "e9ae9f", "paper": "fff6e6", "green": "314670", "green_dark": "27375a", "red": "c8373c", "amber": "ffcf6b", "navy": "1f2c49", "sand": "c98f80"},
		"label": "27375a", "lane_letters": "27375a", "sign": "27375a",
		"caps": ["c8373c", "fff6e6"], "rings": ["fff6e6", "c8373c", "fff6e6"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "4a628f", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "314670"}, "wood": {"color": "4a628f"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "1f2c49"}},
	},
	"aimant": {
		"word": "POLE",
		"target": "fbfaf2",
		"palette": {"cream": "b9dccb", "paper": "fbfaf2", "green": "454c54", "green_dark": "33393f", "red": "d6393a", "amber": "ffcf5c", "navy": "272c31", "sand": "97c0ac"},
		"label": "33393f", "lane_letters": "33393f", "sign": "33393f",
		"caps": ["d6393a", "fbfaf2"], "rings": ["fbfaf2", "d6393a", "fbfaf2"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "646d76", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "454c54"}, "wood": {"color": "646d76"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "272c31"}},
	},
	"vague": {
		"word": "SURF",
		"target": "fff8ea",
		"palette": {"cream": "5cb3b1", "paper": "fff8ea", "green": "1f4f5e", "green_dark": "173c49", "red": "e8602f", "amber": "ffd27a", "navy": "12303b", "sand": "48979a"},
		"label": "123440", "lane_letters": "173c49", "sign": "173c49",
		"caps": ["e8602f", "fff8ea"], "rings": ["fff8ea", "e8602f", "fff8ea"],
		"floor": {"rough": 0.75, "spec": 0.14}, "tops": {"rough": 0.5, "spec": 0.25},
		"mats": {"wall": {"color": "35707f", "rough": 0.5, "spec": 0.25}, "cabinet": {"color": "1f4f5e"}, "wood": {"color": "35707f"}, "lip": {"color": "fffaf0", "rough": 0.5}, "drain": {"color": "12303b"}},
	},
	"cobra": {
		"word": "NILE",
		"target": "fbf0da",
		"palette": {"cream": "5b3b62", "paper": "6d4a75", "green": "f6e8d6", "green_dark": "ecd9c4", "red": "f2b63f", "amber": "ffe08a", "navy": "f6e8d6", "sand": "462c4c"},
		"label": "f6e8d6", "lane_letters": "3a2340", "sign": "ecd9c4",
		"caps": ["2fa396", "f2b63f"], "rings": ["fbf0da", "fbf0da", "fbf0da"],
		"floor": {"rough": 0.6, "spec": 0.22}, "tops": {"rough": 0.45, "spec": 0.3},
		"mats": {
			"wall": {"color": "835f8d", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "4a2f50"}, "wood": {"color": "835f8d"}, "lip": {"color": "f6dfae", "rough": 0.4}, "drain": {"color": "2e1c33"},
			"wire": {"color": "f0d9a0", "rough": 0.25, "metal": 0.8},
		},
	},
	# pirates: a skull under a three-cornered hat, on wine red
	"corsaire": {
		"word": "GOLD",
		"target": "f7ebd6",
		"palette": {"cream": "86303b", "paper": "9b404b", "green": "f7ebd6", "green_dark": "f0dcc0", "red": "eab64f", "amber": "ffe08a", "navy": "f7ebd6", "sand": "5d1f2a"},
		"label": "f7ebd6", "lane_letters": "2a2130", "sign": "f0dcc0",
		"caps": ["2a2130", "eab64f"], "rings": ["f7ebd6", "f7ebd6", "f7ebd6"],
		"floor": {"rough": 0.6, "spec": 0.22}, "tops": {"rough": 0.45, "spec": 0.3},
		"mats": {
			"wall": {"color": "9d5c3c", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "5a1f2a"}, "wood": {"color": "9d5c3c"}, "lip": {"color": "f3dfb8", "rough": 0.4}, "drain": {"color": "35121a"},
			"wire": {"color": "f0d9a0", "rough": 0.25, "metal": 0.8},
		},
	},
	# knights: a helmet with a red plume, on slate
	"chevalier": {
		"word": "DUEL",
		"target": "f6f9fa",
		"palette": {"cream": "56646f", "paper": "667682", "green": "f1f4f5", "green_dark": "dde4e8", "red": "e6b455", "amber": "ffe08a", "navy": "f1f4f5", "sand": "36424c"},
		"label": "f1f4f5", "lane_letters": "28323c", "sign": "dde4e8",
		"caps": ["d94a3f", "28323c"], "rings": ["f6f9fa", "f6f9fa", "f6f9fa"],
		"floor": {"rough": 0.6, "spec": 0.22}, "tops": {"rough": 0.45, "spec": 0.3},
		"mats": {
			"wall": {"color": "9aa8b2", "rough": 0.4, "spec": 0.4}, "cabinet": {"color": "36424c"}, "wood": {"color": "9aa8b2"}, "lip": {"color": "f1f4f5", "rough": 0.4}, "drain": {"color": "1f272e"},
			"wire": {"color": "e8edf0", "rough": 0.25, "metal": 0.8},
		},
	},
	# a haunted house: a small ghost in front of the moon, on bottle green
	"manoir": {
		"word": "BOUH",
		"target": "fbfaf2",
		"palette": {"cream": "35524a", "paper": "456459", "green": "eef3ea", "green_dark": "dbe6dc", "red": "f08a3c", "amber": "ffe08a", "navy": "eef3ea", "sand": "1f332d"},
		"label": "eef3ea", "lane_letters": "1f2f2a", "sign": "dbe6dc",
		"caps": ["f08a3c", "1f2f2a"], "rings": ["fbfaf2", "fbfaf2", "fbfaf2"],
		"floor": {"rough": 0.6, "spec": 0.22}, "tops": {"rough": 0.45, "spec": 0.3},
		"mats": {
			"wall": {"color": "5d8071", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "1f332d"}, "wood": {"color": "5d8071"}, "lip": {"color": "f2e6bd", "rough": 0.4}, "drain": {"color": "14211d"},
			"wire": {"color": "f2e6bd", "rough": 0.25, "metal": 0.8},
		},
	},
	# football: one ball on a mown pitch, white woodwork
	"stade": {
		"word": "GOAL",
		"target": "fbfbf6",
		"palette": {"cream": "5c9a55", "paper": "6daa65", "green": "fbfbf6", "green_dark": "eef4ea", "red": "ffd23f", "amber": "ffe680", "navy": "fbfbf6", "sand": "3a6b3a"},
		"label": "fbfbf6", "lane_letters": "22312a", "sign": "eef4ea",
		"caps": ["e4513f", "22312a"], "rings": ["fbfbf6", "fbfbf6", "fbfbf6"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.55, "spec": 0.22},
		"mats": {
			"wall": {"color": "dfe6da", "rough": 0.4, "spec": 0.4}, "cabinet": {"color": "3a6b3a"}, "wood": {"color": "dfe6da"}, "lip": {"color": "e8eee2", "rough": 0.4}, "drain": {"color": "22312a"},
			"wire": {"color": "eef2ee", "rough": 0.25, "metal": 0.8},
		},
	},
	"escargot": {
		"word": "SLOW",
		"target": "8fbf6a",
		"palette": {"cream": "cf7a54", "paper": "da8a64", "green": "fbf1de", "green_dark": "f3e4cb", "red": "8fbf6a", "amber": "fff0c2", "navy": "fbf1de", "sand": "8a4a33"},
		"label": "fbf1de", "lane_letters": "4a2c26", "sign": "f3e4cb",
		"caps": ["8fbf6a", "fbf1de"], "rings": ["fbf1de", "fbf1de", "fbf1de"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "f3e4cb", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "8a4a33"}, "wood": {"color": "f3e4cb"}, "lip": {"color": "f3e4cb", "rough": 0.45}, "drain": {"color": "4a2c26"},
			"wire": {"color": "f4ece0", "rough": 0.25, "metal": 0.8},
		},
	},
	"volcan": {
		"word": "LAVA",
		"target": "ff7f45",
		"palette": {"cream": "433c42", "paper": "504850", "green": "f7ead6", "green_dark": "efdfc8", "red": "ff7f45", "amber": "ffd9a0", "navy": "f7ead6", "sand": "2b262b"},
		"label": "f7ead6", "lane_letters": "3a2a2c", "sign": "efdfc8",
		"caps": ["ff7f45", "f7ead6"], "rings": ["f7ead6", "f7ead6", "f7ead6"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "e9dac4", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2b262b"}, "wood": {"color": "e9dac4"}, "lip": {"color": "efe2ce", "rough": 0.45}, "drain": {"color": "1f1a1f"},
			"wire": {"color": "e8e2dc", "rough": 0.25, "metal": 0.8},
		},
	},
	"papillon": {
		"word": "WING",
		"target": "ffc53d",
		"palette": {"cream": "4866c0", "paper": "5674cc", "green": "fbf4e4", "green_dark": "f0e8d6", "red": "ffc53d", "amber": "fff0c2", "navy": "fbf4e4", "sand": "2b3f86"},
		"label": "fbf4e4", "lane_letters": "1f2a55", "sign": "f0e8d6",
		"caps": ["ffc53d", "ff8a5c"], "rings": ["fbf4e4", "fbf4e4", "fbf4e4"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece6da", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2b3f86"}, "wood": {"color": "ece6da"}, "lip": {"color": "f0eade", "rough": 0.45}, "drain": {"color": "1f2a55"},
			"wire": {"color": "f0f0f4", "rough": 0.25, "metal": 0.8},
		},
	},
	"tournesol": {
		"word": "SEED",
		"target": "f0762b",
		"palette": {"cream": "8b9142", "paper": "989e4f", "green": "fbf3dc", "green_dark": "f0e7cc", "red": "ffc62e", "amber": "fff0c2", "navy": "fbf3dc", "sand": "50571f"},
		"label": "fbf3dc", "lane_letters": "4a2c1c", "sign": "f0e7cc",
		"caps": ["f0762b", "ffc62e"], "rings": ["fbf3dc", "fbf3dc", "fbf3dc"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece5d2", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "50571f"}, "wood": {"color": "ece5d2"}, "lip": {"color": "f0e9d6", "rough": 0.45}, "drain": {"color": "3a2416"},
			"wire": {"color": "f2efe6", "rough": 0.25, "metal": 0.8}, "disc": {"color": "5d3822", "rough": 0.6}, "groove": {"color": "a8713c", "rough": 0.6},
		},
	},
	"paquebot": {
		"word": "PORT",
		"target": "d8432f",
		"palette": {"cream": "b3bcc2", "paper": "fbf8f0", "green": "26344a", "green_dark": "1f2c40", "red": "d8432f", "amber": "ffdf9a", "navy": "182234", "sand": "93a0a9"},
		"label": "1f2c40", "lane_letters": "1f2c40", "sign": "f0e9da",
		"caps": ["d8432f", "26344a"], "rings": ["fbf6ea", "fbf6ea", "fbf6ea"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "efeae0", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "26344a"}, "wood": {"color": "efeae0"}, "lip": {"color": "f2ede3", "rough": 0.45}, "drain": {"color": "182234"},
			"wire": {"color": "f4f4f4", "rough": 0.25, "metal": 0.8},
		},
	},
	"renard": {
		"word": "BOIS",
		"target": "e8743a",
		"palette": {"cream": "b8c2a0", "paper": "fbf8ee", "green": "2f4a3a", "green_dark": "26402f", "red": "cf4a2c", "amber": "ffe09a", "navy": "22352a", "sand": "95a07e"},
		"label": "26402f", "lane_letters": "26402f", "sign": "f2ecdc",
		"caps": ["cf3f2c", "e8743a"], "rings": ["fbf8ee", "fbf8ee", "fbf8ee"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.65, "spec": 0.15},
		"mats": {
			"wall": {"color": "efe9da", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2f4a3a"}, "wood": {"color": "efe9da"}, "lip": {"color": "f2ecdf", "rough": 0.45}, "drain": {"color": "1f3027"},
			"wire": {"color": "f4f4ee", "rough": 0.25, "metal": 0.8},
		},
	},
	"rapide": {
		"word": "RAIL",
		"target": "e8502f",
		"palette": {"cream": "80594a", "paper": "8c6555", "green": "f7ead6", "green_dark": "efdfc8", "red": "e8502f", "amber": "ffd48a", "navy": "f7ead6", "sand": "4a322b"},
		"label": "f7ead6", "lane_letters": "3a2622", "sign": "efdfc8",
		"caps": ["e8502f", "f0b350"], "rings": ["f7ead6", "f7ead6", "f7ead6"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ecdfca", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "4a322b"}, "wood": {"color": "ecdfca"}, "lip": {"color": "f0e4d0", "rough": 0.45}, "drain": {"color": "2e1f1b"},
			"wire": {"color": "f0e6d8", "rough": 0.25, "metal": 0.8},
		},
	},
	"hippodrome": {
		"word": "RACE",
		"target": "ffc53d",
		"palette": {"cream": "dc8a78", "paper": "fff6e8", "green": "2a3557", "green_dark": "222b49", "red": "3d52a0", "amber": "fff0c2", "navy": "1e2744", "sand": "c9705f"},
		"label": "222b49", "lane_letters": "222b49", "sign": "fbeede",
		"caps": ["ffc53d", "3d52a0"], "rings": ["fff6e8", "fff6e8", "fff6e8"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "f3e9dc", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2a3557"}, "wood": {"color": "f3e9dc"}, "lip": {"color": "f6ecdf", "rough": 0.45}, "drain": {"color": "1e2744"},
			"wire": {"color": "f6f0ea", "rough": 0.25, "metal": 0.8},
		},
	},
	"piano": {
		"word": "NOTE",
		"target": "fbf6ee",
		"palette": {"cream": "8a7cc6", "paper": "fbf6ee", "green": "2a2342", "green_dark": "211b33", "red": "ef8b1f", "amber": "ffe7b0", "navy": "1b162b", "sand": "6c5fa8"},
		"label": "211b33", "lane_letters": "211b33", "sign": "f2ecf6",
		"caps": ["ffc04d", "2a2342"], "rings": ["fbf6ee", "fbf6ee", "fbf6ee"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "efe9e4", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2a2342"}, "wood": {"color": "efe9e4"}, "lip": {"color": "f2ecec", "rough": 0.45}, "drain": {"color": "1b162b"},
			"wire": {"color": "f2f0f6", "rough": 0.25, "metal": 0.8},
		},
	},
	"bowling": {
		"word": "BOWL",
		"target": "fbf4e4",
		"palette": {"cream": "6cc0ba", "paper": "fbf4e4", "green": "24405a", "green_dark": "1d3349", "red": "dc3f33", "amber": "ffe08a", "navy": "182a3c", "sand": "4fa29d"},
		"label": "1d3349", "lane_letters": "1d3349", "sign": "eef4ee",
		"caps": ["dc3f33", "24405a"], "rings": ["fbf4e4", "fbf4e4", "fbf4e4"],
		"floor": {"rough": 0.7, "spec": 0.2}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece6d8", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "24405a"}, "wood": {"color": "ece6d8"}, "lip": {"color": "f0eadc", "rough": 0.45}, "drain": {"color": "182a3c"},
			"wire": {"color": "f2f4f2", "rough": 0.25, "metal": 0.8},
		},
	},
	"costaud": {
		"word": "FORT",
		"captive": "e0362f",
		"target": "fff3e0",
		"palette": {"cream": "c9507a", "paper": "fff3e0", "green": "2b2347", "green_dark": "221b3a", "red": "ee7d12", "amber": "ffe9a8", "navy": "221b3a", "sand": "ad3f66"},
		"label": "221b3a", "lane_letters": "221b3a", "sign": "fbe9e4",
		"caps": ["f0b53c", "2b2347"], "rings": ["fff3e0", "fff3e0", "fff3e0"],
		"floor": {"rough": 0.7, "spec": 0.2}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "efe3d6", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2b2347"}, "wood": {"color": "efe3d6"}, "lip": {"color": "f3e8da", "rough": 0.45}, "drain": {"color": "221b3a"},
			"wire": {"color": "f2f0f2", "rough": 0.25, "metal": 0.8},
		},
	},
	"gruyere": {
		"word": "MIAM",
		"target": "fff6e0",
		"palette": {"cream": "8c9be0", "paper": "fff6e0", "green": "2c3566", "green_dark": "232a52", "red": "f0762a", "amber": "ffe08a", "navy": "1f2547", "sand": "7484cc"},
		"label": "1f2547", "lane_letters": "1f2547", "sign": "eef0fb",
		"caps": ["ffc83d", "2c3566"], "rings": ["fff6e0", "fff6e0", "fff6e0"],
		"floor": {"rough": 0.7, "spec": 0.2}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece7dc", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2c3566"}, "wood": {"color": "ece7dc"}, "lip": {"color": "f2ecdf", "rough": 0.45}, "drain": {"color": "1f2547"},
			"wire": {"color": "f2f2f6", "rough": 0.25, "metal": 0.8},
		},
	},
	"canard": {
		"word": "COIN",
		"target": "fff8e6",
		"palette": {"cream": "b4d088", "paper": "fff8e6", "green": "2f5a52", "green_dark": "25473f", "red": "e8682a", "amber": "ffe48a", "navy": "1d3b36", "sand": "9abb6c"},
		"label": "1d3b36", "lane_letters": "1d3b36", "sign": "f2f8e4",
		"caps": ["e8682a", "2f5a52"], "rings": ["fff8e6", "fff8e6", "fff8e6"],
		"floor": {"rough": 0.6, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece8da", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2f5a52"}, "wood": {"color": "ece8da"}, "lip": {"color": "f2eede", "rough": 0.45}, "drain": {"color": "1d3b36"},
			"wire": {"color": "f2f4f0", "rough": 0.25, "metal": 0.8},
		},
	},
	"moulin": {
		"word": "VENT",
		"target": "ffffff",
		"palette": {"cream": "dfe6ec", "paper": "ffffff", "green": "2f58a6", "green_dark": "27498c", "red": "e8562e", "amber": "ffd98a", "navy": "1f3a74", "sand": "c3cfda"},
		"label": "1f3a74", "lane_letters": "1f3a74", "sign": "2f58a6",
		"caps": ["e8562e", "2f58a6"], "rings": ["ffffff", "ffffff", "ffffff"],
		"floor": {"rough": 0.45, "spec": 0.4}, "tops": {"rough": 0.45, "spec": 0.35},
		"mats": {
			"wall": {"color": "5f83c4", "rough": 0.4, "spec": 0.4}, "cabinet": {"color": "2f58a6"}, "wood": {"color": "5f83c4"}, "lip": {"color": "6b8ecb", "rough": 0.45}, "drain": {"color": "1f3a74"},
			"wire": {"color": "7d93b5", "rough": 0.25, "metal": 0.8},
		},
	},
	"taupe": {
		"word": "TROU",
		"target": "fffaf0",
		"palette": {"cream": "cbd077", "paper": "fffaf0", "green": "3f6b35", "green_dark": "33572b", "red": "e2581c", "amber": "fff2a0", "navy": "3b2a24", "sand": "aeb35c"},
		"label": "3b2a24", "lane_letters": "3b2a24", "sign": "3f6b35",
		"caps": ["e2581c", "3f6b35"], "rings": ["fffaf0", "fffaf0", "fffaf0"],
		"floor": {"rough": 0.6, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "8a6a52", "rough": 0.5, "spec": 0.3}, "cabinet": {"color": "3f6b35"}, "wood": {"color": "8a6a52"}, "lip": {"color": "977559", "rough": 0.5}, "drain": {"color": "3b2a24"},
			"wire": {"color": "f4f2e4", "rough": 0.25, "metal": 0.8},
		},
	},
	"jean": {
		"word": "JEAN",
		"target": "fbf3e2",
		"palette": {"cream": "4d759f", "paper": "5f86ae", "green": "fbf3e2", "green_dark": "f2e6cf", "red": "e97b28", "amber": "ffe2a0", "navy": "fbf3e2", "sand": "345678"},
		"label": "fbf3e2", "lane_letters": "243f5c", "sign": "f2e6cf",
		"caps": ["d5641c", "a9683a"], "rings": ["fbf3e2", "fbf3e2", "fbf3e2"],
		"floor": {"rough": 0.9, "spec": 0.08}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "b9794a", "rough": 0.5, "spec": 0.3}, "cabinet": {"color": "2f4f73"}, "wood": {"color": "b9794a"}, "lip": {"color": "c58855", "rough": 0.5}, "drain": {"color": "243f5c"},
			"wire": {"color": "e6c27a", "rough": 0.25, "metal": 0.8},
		},
	},
	"sushi": {
		"word": "MAKI",
		"target": "ffc857",
		"palette": {"cream": "c4473b", "paper": "d25a4c", "green": "fff4e2", "green_dark": "f6e6cc", "red": "e8922a", "amber": "fff0c2", "navy": "fff4e2", "sand": "93302a"},
		"label": "fff4e2", "lane_letters": "3a2024", "sign": "f6e6cc",
		"caps": ["2c2a2e", "2c2a2e"], "rings": ["fffdf6", "ff8a5c", "7fb552"],
		"floor": {"rough": 0.35, "spec": 0.45}, "tops": {"rough": 0.35, "spec": 0.45},
		"mats": {
			"wall": {"color": "3a3236", "rough": 0.35, "spec": 0.45}, "cabinet": {"color": "2c2226"}, "wood": {"color": "3a3236"}, "lip": {"color": "4a4044", "rough": 0.4}, "drain": {"color": "2c2226"},
			"wire": {"color": "f0d9a8", "rough": 0.25, "metal": 0.8},
		},
	},
	"araignee": {
		"word": "HUIT",
		"target": "fff6e6",
		"palette": {"cream": "cf9a62", "paper": "fff6e6", "green": "4a3350", "green_dark": "3b2a3f", "red": "d94f1e", "amber": "ffe6a8", "navy": "3b2a3f", "sand": "b17e49"},
		"label": "3b2a3f", "lane_letters": "3b2a3f", "sign": "fff6e6",
		"caps": ["d94f1e", "4a3350"], "rings": ["fff6e6", "fff6e6", "fff6e6"],
		"floor": {"rough": 0.6, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "efe2cf", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "4a3350"}, "wood": {"color": "efe2cf"}, "lip": {"color": "f4e9d8", "rough": 0.45}, "drain": {"color": "3b2a3f"},
			"wire": {"color": "f6f0e6", "rough": 0.25, "metal": 0.8},
		},
	},
	"singe": {
		"word": "HOUP",
		"target": "ffd33d",
		"palette": {"cream": "58ab84", "paper": "fff8e4", "green": "1f4a3a", "green_dark": "183a2e", "red": "c23c1c", "amber": "ffe48a", "navy": "183a2e", "sand": "43906c"},
		"label": "143328", "lane_letters": "143328", "sign": "fff8e4",
		"caps": ["e5622a", "ffc42e"], "rings": ["fff8e4", "fff8e4", "fff8e4"],
		"floor": {"rough": 0.6, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "8a5f3f", "rough": 0.5, "spec": 0.3}, "cabinet": {"color": "1f4a3a"}, "wood": {"color": "8a5f3f"}, "lip": {"color": "976a48", "rough": 0.5}, "drain": {"color": "143328"},
			"wire": {"color": "f4f2e4", "rough": 0.25, "metal": 0.8},
		},
	},
	"castor": {
		"word": "BOIS",
		"target": "fff3d6",
		"palette": {"cream": "f2a94e", "paper": "fff6e2", "green": "2f4a3c", "green_dark": "26392f", "red": "b02a1f", "amber": "fff0b8", "navy": "2a2a33", "sand": "d98f38"},
		"label": "2a2a33", "lane_letters": "2a2a33", "sign": "fff6e2",
		"caps": ["b02a1f", "fff6e2"], "rings": ["fff6e2", "b02a1f", "fff6e2"],
		"floor": {"rough": 0.55, "spec": 0.25}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "6b4329", "rough": 0.5, "spec": 0.3}, "cabinet": {"color": "2f4a3c"}, "wood": {"color": "6b4329"}, "lip": {"color": "7b5035", "rough": 0.5}, "drain": {"color": "26392f"},
			"wire": {"color": "f6f1e4", "rough": 0.25, "metal": 0.8},
		},
	},
	"baleine": {
		"word": "PLOF",
		"target": "fff8e8",
		"palette": {"cream": "a8cfdb", "paper": "fff8e8", "green": "27476e", "green_dark": "1d3655", "red": "c8352b", "amber": "fff0b8", "navy": "1d3655", "sand": "86b5c6"},
		"label": "1d3655", "lane_letters": "1d3655", "sign": "fff8e8",
		"caps": ["c8352b", "fff8e8"], "rings": ["fff8e8", "c8352b", "fff8e8"],
		"floor": {"rough": 0.5, "spec": 0.3}, "tops": {"rough": 0.55, "spec": 0.25},
		"mats": {
			"wall": {"color": "f4f1e6", "rough": 0.45, "spec": 0.3}, "cabinet": {"color": "27476e"}, "wood": {"color": "f4f1e6"}, "lip": {"color": "fffaf0", "rough": 0.45}, "drain": {"color": "1d3655"},
			"wire": {"color": "f6f8fa", "rough": 0.25, "metal": 0.8},
		},
	},
	"mouton": {
		"word": "DODO",
		"target": "ffd97a",
		"palette": {"cream": "5d5aa6", "paper": "6f6cb8", "green": "fbf4e4", "green_dark": "f0e8d6", "red": "e4607a", "amber": "fff0c2", "navy": "fbf4e4", "sand": "3d3a7c"},
		"label": "fbf4e4", "lane_letters": "322f66", "sign": "f0e8d6",
		"caps": ["ef7d8e", "ffd97a"], "rings": ["fbf4e4", "fbf4e4", "fbf4e4"],
		"floor": {"rough": 0.8, "spec": 0.12}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "ece6da", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "3d3a7c"}, "wood": {"color": "ece6da"}, "lip": {"color": "f0eade", "rough": 0.45}, "drain": {"color": "2a2857"},
			"wire": {"color": "f0f0f4", "rough": 0.25, "metal": 0.8},
		},
	},
	"kangourou": {
		"word": "BOND",
		"target": "ffd06a",
		"palette": {"cream": "c98f9f", "paper": "fff3e2", "green": "8f3527", "green_dark": "74291f", "red": "a52f26", "amber": "ffe6a8", "navy": "4a2636", "sand": "b17888"},
		"label": "4a2636", "lane_letters": "4a2636", "sign": "fff3e2",
		"caps": ["d9532f", "ffd06a"], "rings": ["fff3e2", "fff3e2", "fff3e2"],
		"floor": {"rough": 0.75, "spec": 0.15}, "tops": {"rough": 0.7, "spec": 0.15},
		"mats": {
			"wall": {"color": "fbeee0", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "8f3527"}, "wood": {"color": "fbeee0"}, "lip": {"color": "fff6ec", "rough": 0.45}, "drain": {"color": "4a2636"},
			"wire": {"color": "f4f0f0", "rough": 0.25, "metal": 0.8},
		},
	},
	"plongeoir": {
		"word": "SAUT",
		"target": "ffc94d",
		"palette": {"cream": "eadfca", "paper": "fffaf0", "green": "1f5f95", "green_dark": "184c78", "red": "d2342e", "amber": "ffe08a", "navy": "173b5e", "sand": "d9ccb2"},
		"label": "173b5e", "lane_letters": "173b5e", "sign": "fffaf0",
		"caps": ["d83a34", "2b7fc0"], "rings": ["fffaf0", "fffaf0", "fffaf0"],
		"floor": {"rough": 0.45, "spec": 0.35}, "tops": {"rough": 0.5, "spec": 0.3},
		"mats": {
			"wall": {"color": "fffaf0", "rough": 0.4, "spec": 0.4}, "cabinet": {"color": "1f5f95"}, "wood": {"color": "fffaf0"}, "lip": {"color": "ffffff", "rough": 0.4}, "drain": {"color": "173b5e"},
			"wire": {"color": "eef2f6", "rough": 0.25, "metal": 0.8},
		},
	},
	"coucou": {
		"word": "MIDI",
		"target": "ffc53d",
		"palette": {"cream": "35705f", "paper": "3f7d6b", "green": "fbf3e0", "green_dark": "efe4cc", "red": "e25c40", "amber": "ffe3a0", "navy": "fbf3e0", "sand": "24564a"},
		"label": "fbf3e0", "lane_letters": "24423a", "sign": "fbf3e0",
		"caps": ["d4503a", "ffc53d"], "rings": ["fbf3e0", "fbf3e0", "fbf3e0"],
		"floor": {"rough": 0.75, "spec": 0.15}, "tops": {"rough": 0.65, "spec": 0.2},
		"mats": {
			"wall": {"color": "fbf3e0", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "24564a"}, "wood": {"color": "fbf3e0"}, "lip": {"color": "fffaf0", "rough": 0.45}, "drain": {"color": "1b3d35"},
			"wire": {"color": "f2eee0", "rough": 0.25, "metal": 0.8},
		},
	},
	"piquenique": {
		"word": "MIAM",
		"target": "ffd24a",
		"palette": {"cream": "cfe0f0", "paper": "fffaf0", "green": "9a6233", "green_dark": "7d4e28", "red": "d23c32", "amber": "fff0b0", "navy": "3b4a63", "sand": "b4cbe4"},
		"label": "33415a", "lane_letters": "33415a", "sign": "fffaf0",
		"caps": ["e0453a", "ffd24a"], "rings": ["fffaf0", "fffaf0", "fffaf0"],
		"floor": {"rough": 0.85, "spec": 0.1}, "tops": {"rough": 0.7, "spec": 0.15},
		"mats": {
			"wall": {"color": "fff8ec", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "9a6233"}, "wood": {"color": "fff8ec"}, "lip": {"color": "ffffff", "rough": 0.45}, "drain": {"color": "3b4a63"},
			"wire": {"color": "eef2f6", "rough": 0.25, "metal": 0.8},
		},
	},
	"grenouille": {
		"word": "CROA",
		"target": "f27fa0",
		"palette": {"cream": "fbe3c6", "paper": "fffaf0", "green": "3f7f4f", "green_dark": "2f6540", "red": "c8365a", "amber": "fff0b0", "navy": "2f5a48", "sand": "f0c296"},
		"label": "2f5a48", "lane_letters": "2f5a48", "sign": "fffaf0",
		"caps": ["f27fa0", "fffaf0"], "rings": ["fffaf0", "f27fa0", "fffaf0"],
		"floor": {"rough": 0.45, "spec": 0.3}, "tops": {"rough": 0.6, "spec": 0.2},
		"mats": {
			"wall": {"color": "fff6e6", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "3f7f4f"}, "wood": {"color": "fff6e6"}, "lip": {"color": "fffaf0", "rough": 0.45}, "drain": {"color": "2f5a48"},
			"wire": {"color": "f2efe6", "rough": 0.25, "metal": 0.8},
		},
	},
	"chat": {
		"word": "MIAO",
		"target": "e0523f",
		"palette": {"cream": "ecd9b8", "paper": "fffaf0", "green": "2c6178", "green_dark": "214b5d", "red": "c93a2e", "amber": "fff0b0", "navy": "2b3c4a", "sand": "dcbc8a"},
		"label": "2b3c4a", "lane_letters": "2b3c4a", "sign": "fffaf0",
		"caps": ["2c6178", "e0523f"], "rings": ["fffaf0", "fffaf0", "fffaf0"],
		"floor": {"rough": 0.5, "spec": 0.3}, "tops": {"rough": 0.8, "spec": 0.15},
		"mats": {
			"wall": {"color": "fff8ec", "rough": 0.45, "spec": 0.35}, "cabinet": {"color": "2c6178"}, "wood": {"color": "fff8ec"}, "lip": {"color": "fffaf0", "rough": 0.45}, "drain": {"color": "2b3c4a"},
			"wire": {"color": "eef0f2", "rough": 0.25, "metal": 0.8},
		},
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
