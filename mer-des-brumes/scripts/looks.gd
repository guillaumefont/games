class_name Looks
extends RefCounted
## The colours of each ship style (Rules.SKINS): the hull, the sails, the crew's clothes and hats,
## the metal of their weapons. Written short (hex, in KEYS order) and spread into full looks by
## `of`. What each style fires, throws and swings is in Attacks; its deck ornaments in Skins.
## Bright, two or three frank colours a style, never pure black (2026-12-25).

const KEYS := ["hull", "band", "sail", "sail2", "trim", "deck", "wood", "iron", "glow", "flag", "emblem", "trail", "blade"]
const CREW_KINDS := ["sabre", "pistolet", "fusil", "grenade", "capitaine"]

## c: colours in KEYS order. crew: a shirt/coat and a hat/sash for each of CREW_KINDS.
## men: skin, trousers, boots. hat: "" gives each kind its own; else one of Crew's or Attacks'.
const T := {
	"classique": {"c": "9a5f34 e8b03e f6efdf eadfc6 d8552f c8955c 6e4a30 3c4452 ffd66e 2c3350 fff6e6 e6eaea dfe8ee",
		"men": "e8b48a 5a4a3e 3a2a22", "hat": "", "crew": "fff0d8 e0402e b06a3a 3a3038 4272a8 2e3450 b83a30 343c58 9a2430 2a2c44"},
	"foret": {"c": "7a7434 8ccf46 a8d85e 8cc248 5a9a34 b08e50 6e4e2c 5a4428 f4f884 4a8a30 f0f8a0 a4d060 a8743a",
		"men": "e0b088 5e4a2c 46321e", "hat": "hood", "crew": "86b43c 5a8a2a 96703a 5a9a34 5a8a38 42682a 6e562e 86c048 40762e 6e4e2c"},
	"glace": {"c": "a8daf2 5ab4f0 ffffff d2effc 58a8ec e8f6fc 88b4d2 8ccaf0 c4f8ff 4a96dc ffffff ffffff 9ce8ff",
		"men": "f0c8a8 5478a0 eef6fa", "hat": "fur", "crew": "ecf6fc 58a8ec 90ccf0 ffffff 4e90cc ffffff 3a6cb0 ffffff 2a54a0 ffffff"},
	"magie": {"c": "7040c0 f0b0ff e4d0ff c8a4fa 9c4af0 9c7ccc 5434a0 4a3890 dc8cff 3c2490 ffe46a f0c4ff dca0ff",
		"men": "ecc09c 3c2c74 2c2050", "hat": "wizard", "crew": "9450e0 6a38b4 5068dc 3a48ac 3a9cc8 266c94 d044ac 942c7c 3a2488 28185c"},
	"abysses": {"c": "1f8088 ff7c68 5cc8a8 44ac90 ff7c68 6aa89c 28605e 245058 7affd8 14505c a0ffe4 9cecdc ff8c78",
		"men": "a4d8c4 1c545c 163c44", "hat": "", "crew": "5cb4ac ff7c68 3e8c94 164a54 28747c 164a54 9458a0 164a54 14505c ff7c68"},
	"volcan": {"c": "4a3438 ff6a1a d83820 b02a1c ffa02c 6c5048 3c2a30 34282e ff8a1e 3a2028 ffa030 6a5450 ff7a1a",
		"men": "d89468 3c2c30 281e24", "hat": "", "crew": "5a3e3c ff6a1a a83020 34242a 743a2c 34242a e04a1c 34242a 3a262c d83018"},
	"festin": {"c": "e8b05a e84032 fff4dc ffd9a0 e84032 f4d08c c07a38 b8c4cc ffe27a e84032 fff4dc ffe8b8 e8a850",
		"men": "f0b890 f6f2ea 6a4030", "hat": "chef", "crew": "ffffff e84032 6cc04a ffffff ff9c34 ffffff e84032 ffffff ffffff ffd24a"},
	"cirque": {"c": "e8343c ffd23c fff6e4 e8343c 2f8ce8 f6d8a0 3a70d0 4a5ab0 fff08a 2f8ce8 ffd23c ffe48a ffd23c",
		"men": "ffdcc0 3a70d0 e8343c", "hat": "clown", "crew": "ffd23c e8343c 2f8ce8 ffd23c 44c46a e8343c ff7ab8 2f8ce8 e8343c ffd23c"},
	"viking": {"c": "a8622e 3f7fc0 f8eedc d03a34 e8b040 c89458 74482a 8494a4 ffd06a d03a34 f8eedc e8e4dc cdd9e2",
		"men": "f2c09a 6a5240 4c3626", "hat": "horns", "crew": "3f7fc0 98a6b4 a86a3a 98a6b4 5a8c50 98a6b4 d03a34 98a6b4 8a3a30 e8b040"},
	"bonbon": {"c": "ff8cc4 ffffff ffe0f0 ffb0d8 5cd8e0 ffe6b8 e85aa0 b06ae0 fff2a0 5cd8e0 ffffff ffd0e8 ff5a8c",
		"men": "ffd4b8 b06ae0 7a3a9c", "hat": "candy", "crew": "ffffff ff5a8c 8ce8d0 ff8cc4 c090f8 fff08a ffb84a 5cd8e0 ff5a9c ffffff"},
	"pharaon": {"c": "f0c868 2c6cd0 fff2cc f8d880 1ea0a0 f8e0a4 c08a3c d49c30 fff08c 2c6cd0 ffd84a f4dca0 ffcc3c",
		"men": "b87a4c fff4e0 c08a3c", "hat": "nemes", "crew": "fff4e0 2c6cd0 1ea0a0 ffcc3c 2c6cd0 ffcc3c e06a34 fff4e0 ffcc3c 2c6cd0"},
	"samourai": {"c": "c42c34 34305c fff0ee ffc4d0 f0b840 e0a870 34305c 4a4a74 ffc05a c42c34 ffffff ffc4d8 e4eef6",
		"men": "f4c8a0 34305c 28244a", "hat": "kasa", "crew": "34305c e8c480 fff0ee e8c480 c42c34 e8c480 5c4a9c e8c480 c42c34 f0b840"},
	"vapeur": {"c": "b8643a f0b84a e8d8b8 d8bc8c 3a8c84 a87c50 7c4a30 d08c44 8cfff0 5a3c34 f0b84a e8e4dc f0b84a",
		"men": "ecb890 5a4438 3c2a24", "hat": "goggles", "crew": "e8d8b8 b8643a 7a5038 5a3c34 3a8c84 5a3c34 a84a34 5a3c34 5a3c34 b8643a"},
	"squelette": {"c": "5c5070 fbf2dc 8c7ca8 7a6a98 fbf2dc 8a7c9c fbf2dc e8dcc0 a4ff6a 3c3454 fbf2dc e8e0d0 fbf2dc",
		"men": "fbf2dc fbf2dc e8dcc0", "hat": "skull", "crew": "5c5070 a43c5c 7a6a98 3c3454 4c6c8c 3c3454 8c4a7c 3c3454 3c3454 a4ff6a"},
	"fantome": {"c": "7ccfc4 e4fff8 dcfff6 b0f0e4 3cb8a8 a8e4da 5cA89c 4c8c88 9cfff0 3cb8a8 f4fffc c4fff2 b4fff0",
		"men": "d4fff4 8cdcd0 6cc0b4", "hat": "sheet", "crew": "c0f8ec 9cecdc a8e8f8 88d0e8 c4d8ff a0b8f0 d8c8ff b4a0f0 eafffa 3cb8a8"},
	"orage": {"c": "3c5cb0 ffe03c 8ca4e8 6c84d4 ffe03c 6c88c8 34488c 5468b4 fff48a 2c3c84 ffe03c d0dcff fff04a",
		"men": "f0c4a0 2c3c84 28346c", "hat": "storm", "crew": "5c84e0 ffe03c 4a68c0 c4d0f0 7c5cd0 c4d0f0 3cA0e0 c4d0f0 2c3c84 ffe03c"},
	"cosmos": {"c": "38308c 4ce4f4 5c4cc4 4a3cac ff62c4 6c64b8 2c2870 8c94d8 7cf0ff 28206c ffe66a b48cff 5cf4ff",
		"men": "a8f0a0 e8ecff ff62c4", "hat": "bubble", "crew": "e8ecff ff62c4 e8ecff 4ce4f4 c8ccff ffb03c c8ccff b48cff ffffff ffe66a"},
	"or": {"c": "ffd64a fff4b4 fff2c0 ffe07c e02c50 ffe69a f4bc3c ffcc48 fff6b0 e02c50 ffe46a fff0a0 ffd84a", "finish": "metal",
		"men": "f0c090 fff6e0 e8a020", "hat": "crown", "crew": "fff6e0 ffc22e e02c50 ffc22e 7c3cc0 ffc22e 2c6cd0 ffc22e e02c50 ffd84a"},
	"emeraude": {"c": "1cd07c b0ffd0 58e0a4 2cbc80 e8fff2 3ce08c 08a058 10b468 b4ffd8 08985a f0fff6 90ffc4 58ffac", "finish": "gem",
		"men": "a0f8c8 0c9c58 088048", "hat": "gem", "crew": "e8fff2 12c46c 48e898 0c9c58 1cc47c 0c9c58 0c9c68 7cffc0 08804c b0ffd0"},
	# not styles the player unlocks: the looks of the king's corsairs and of the merchants
	"royal": {"c": "2f5cb8 f4c040 ffffff eaf0f8 3a7ae0 d8a468 5c4636 3c4452 ffd66e ffffff f4c040 e6eaea eaf0f4",
		"men": "e8b48a fbf6ea 2c3048", "hat": "tricorn", "crew": "3a6cd0 2a2c44 3a6cd0 2a2c44 3a6cd0 2a2c44 3a6cd0 2a2c44 24449c 2a2c44"},
	"negoce": {"c": "c88444 3aa078 fff0c4 f0b058 3aa078 e8b470 805634 3c4452 ffd66e 3aa078 f8cc5c e6eaea dfe8ee",
		"men": "e8b48a 80684e 4c3628", "hat": "brim", "crew": "fff0d0 3aa078 e0b470 3aa078 e0b470 3aa078 e0b470 3aa078 3a7c60 3a3028"},
}

static var _full := {}


static func has(k: String) -> bool:
	return T.has(k)


## The full look of a style: every key Models and Crew read.
static func of(k: String) -> Dictionary:
	if not T.has(k):
		k = "classique"
	if _full.has(k):
		return _full[k]
	var t: Dictionary = T[k]
	var L := {"k": k, "hat": t.hat, "finish": t.get("finish", "")}
	var c: PackedStringArray = t.c.split(" ")
	for i in KEYS.size():
		L[KEYS[i]] = Color.html(c[i])
	L.wale = L.hull.darkened(0.38)
	if L.finish != "":
		L.wale = L.hull.darkened(0.16)
	L.bottom = L.hull.darkened(0.5).lerp(Color.html("30405c"), 0.25)
	L.rope = L.wood.lightened(0.12)
	L.pistol = L.iron
	L.musket = L.wood
	L.bomb = L.trim
	L.spark = L.glow
	# styles whose yards carry lights
	L.ball_glow = k in ["magie", "volcan", "abysses", "fantome", "orage", "cosmos", "or", "emeraude"]
	var men: PackedStringArray = t.men.split(" ")
	L.skin = Color.html(men[0])
	L.pants = Color.html(men[1])
	L.boots = Color.html(men[2])
	var cr: PackedStringArray = t.crew.split(" ")
	L.crew = {}
	for i in CREW_KINDS.size():
		L.crew[CREW_KINDS[i]] = [Color.html(cr[i * 2]), Color.html(cr[i * 2 + 1])]
	_full[k] = L
	return L
