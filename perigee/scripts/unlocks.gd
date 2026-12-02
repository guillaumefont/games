class_name Unlocks
extends RefCounted
## The spark unlock track (Guillaume's pick of 2026-11-16): every spark collected, in any mode,
## moves the player along one fixed track, and cosmetics unlock in order as it fills. No capsules,
## no random rewards. Cosmetics only change how things look, never the game. Later, a purchase
## will fill the track faster; it will never buy anything that changes a score.
##
## `at` is the all-time spark count (save.data.sparks) that unlocks an item.
##
## Lengthened on 2026-12-02 (Guillaume: free to play, purchases only speed up progress): the first
## stretch, Launch, is the old 10-item track and keeps its marks, so nobody loses an unlock. After it
## the track runs through three more stretches to 10,000 sparks, each step a little longer than the
## last. Medals pay 330 sparks in all, enough for most of Launch; the rest is earned by collecting
## sparks in runs (about one per moon), which is what a double-sparks purchase or a spark pack would
## speed up. Pace (a guess until playtests): ~150 sparks a day of regular play finishes it in about
## two months. Never put an item on the track that changes a score.
const TRACK: Array[Dictionary] = [
	# Launch
	{"id": "ship_pebble", "kind": "ship", "name": "Pebble", "at": 0},
	{"id": "trail_stardust", "kind": "trail", "name": "Stardust", "at": 0},
	{"id": "palette_pastel", "kind": "palette", "name": "Pastel", "at": 0},
	{"id": "sky_deep", "kind": "sky", "name": "Deep", "at": 0},
	{"id": "trail_comet", "kind": "trail", "name": "Comet", "at": 15},
	{"id": "ship_dart", "kind": "ship", "name": "Dart", "at": 40},
	{"id": "palette_aurora", "kind": "palette", "name": "Aurora", "at": 80},
	{"id": "trail_ribbon", "kind": "trail", "name": "Ribbon", "at": 130},
	{"id": "ship_halo", "kind": "ship", "name": "Halo", "at": 200},
	{"id": "palette_ember", "kind": "palette", "name": "Ember", "at": 300},
	{"id": "trail_sparkle", "kind": "trail", "name": "Sparkle", "at": 420},
	# Orbit
	{"id": "sky_dusk", "kind": "sky", "name": "Dusk", "at": 520},
	{"id": "ship_kite", "kind": "ship", "name": "Kite", "at": 640},
	{"id": "trail_morse", "kind": "trail", "name": "Morse", "at": 760},
	{"id": "palette_tide", "kind": "palette", "name": "Tide", "at": 880},
	{"id": "ship_orbiter", "kind": "ship", "name": "Orbiter", "at": 1000},
	{"id": "trail_helix", "kind": "trail", "name": "Helix", "at": 1130},
	{"id": "sky_glacier", "kind": "sky", "name": "Glacier", "at": 1260},
	{"id": "ship_swift", "kind": "ship", "name": "Swift", "at": 1400},
	{"id": "palette_candy", "kind": "palette", "name": "Candy", "at": 1550},
	{"id": "trail_flare", "kind": "trail", "name": "Flare", "at": 1700},
	# Deep space
	{"id": "ship_beetle", "kind": "ship", "name": "Beetle", "at": 1900},
	{"id": "trail_bubbles", "kind": "trail", "name": "Bubbles", "at": 2150},
	{"id": "sky_verdant", "kind": "sky", "name": "Verdant", "at": 2400},
	{"id": "palette_moonlight", "kind": "palette", "name": "Moonlight", "at": 2700},
	{"id": "ship_nova", "kind": "ship", "name": "Nova", "at": 3000},
	{"id": "trail_bolt", "kind": "trail", "name": "Bolt", "at": 3300},
	{"id": "palette_neon", "kind": "palette", "name": "Neon", "at": 3650},
	{"id": "ship_saucer", "kind": "ship", "name": "Saucer", "at": 4000},
	{"id": "trail_prism", "kind": "trail", "name": "Prism", "at": 4400},
	{"id": "sky_redshift", "kind": "sky", "name": "Redshift", "at": 4800},
	# Far reaches
	{"id": "palette_jewel", "kind": "palette", "name": "Jewel", "at": 5300},
	{"id": "ship_moth", "kind": "ship", "name": "Moth", "at": 5800},
	{"id": "trail_pearls", "kind": "trail", "name": "Pearls", "at": 6300},
	{"id": "sky_gilded", "kind": "sky", "name": "Gilded", "at": 6850},
	{"id": "palette_dawn", "kind": "palette", "name": "Dawn", "at": 7400},
	{"id": "ship_crown", "kind": "ship", "name": "Crown", "at": 8000},
	{"id": "trail_echo", "kind": "trail", "name": "Echo", "at": 8600},
	{"id": "sky_void", "kind": "sky", "name": "Void", "at": 9200},
	{"id": "palette_spectrum", "kind": "palette", "name": "Spectrum", "at": 9600},
	{"id": "ship_apogee", "kind": "ship", "name": "Apogee", "at": 10000},
]

## The track's stretches, shown as sections in the hangar: each starts at `from` sparks.
const STRETCHES: Array[Dictionary] = [
	{"name": "Launch", "from": 0},
	{"name": "Orbit", "from": 500},
	{"name": "Deep space", "from": 1800},
	{"name": "Far reaches", "from": 5000},
]

## Cosmetics that are not on the track: each is the reward for a feat (see Medals.rewards), with
## `reward` the id of that reward. Never sold.
const REWARD_ITEMS: Array[Dictionary] = [
	{"id": "ship_laurel", "kind": "ship", "name": "Laurel", "reward": "Cradle:stars", "how": "All Cradle stars"},
	{"id": "trail_eddy", "kind": "trail", "name": "Eddy", "reward": "Backwash:stars", "how": "All Backwash stars"},
	{"id": "ship_lantern", "kind": "ship", "name": "Lantern", "reward": "Lantern:stars", "how": "All Lantern stars"},
]

const KINDS := ["ship", "trail", "palette", "sky"]
const DEFAULT_EQUIPPED := {"ship": "ship_pebble", "trail": "trail_stardust", "palette": "palette_pastel", "sky": "sky_deep"}

## Moon colours by palette: four colours each, told apart by lightness as well as hue.
const PALETTES := {
	"palette_pastel": [Color("ff8a6b"), Color("6fd6c5"), Color("f2c879"), Color("b49cff")],
	"palette_aurora": [Color("5ee6a8"), Color("4fb3ff"), Color("c4f27a"), Color("9a7dff")],
	"palette_ember": [Color("ff6b5a"), Color("ffb347"), Color("ffe08a"), Color("e0688f")],
	"palette_tide": [Color("3fa7d6"), Color("7be0d0"), Color("f4e9c8"), Color("5a7bd8")],
	"palette_candy": [Color("ff7eb6"), Color("8fe3ff"), Color("fff07a"), Color("c38bff")],
	"palette_moonlight": [Color("8aa0c8"), Color("cfd8ea"), Color("f7f3e8"), Color("6d7fb0")],
	"palette_neon": [Color("ff3fa4"), Color("31f0d8"), Color("e8ff4a"), Color("8b5cff")],
	"palette_jewel": [Color("e0405e"), Color("2fbf8f"), Color("f5c542"), Color("4d6fe0")],
	"palette_dawn": [Color("ff9e7a"), Color("ffd3a8"), Color("fff4d6"), Color("d77fa1")],
	"palette_spectrum": [Color("ff5d5d"), Color("4fd8ff"), Color("fff36b"), Color("a86bff")],
}

## Sky themes: the gradient (top, bottom), the nebula's three colours (thin edge to dense heart),
## the three far planets and how strong the nebula is. Dark enough that every palette's moons and
## the rings stay clear in front.
const SKIES := {
	"sky_deep": {"top": Color("141634"), "bottom": Color("1d2150"),
		"nebula": [Color("2a6f8f"), Color("6a4fb8"), Color("c0507e")],
		"planets": [Color("5b4f9e"), Color("2f7c84"), Color("a0566a")], "neb": 1.0},
	"sky_dusk": {"top": Color("1c1430"), "bottom": Color("3a1f3f"),
		"nebula": [Color("6b3d7a"), Color("c0506a"), Color("e8955a")],
		"planets": [Color("a0566a"), Color("c07a4a"), Color("6a4fb8")], "neb": 1.0},
	"sky_glacier": {"top": Color("0f1d2e"), "bottom": Color("16344a"),
		"nebula": [Color("2a6f8f"), Color("4fb3c8"), Color("bfe8ff")],
		"planets": [Color("6fa8d0"), Color("2f7c84"), Color("8aa0c8")], "neb": 0.6},
	"sky_verdant": {"top": Color("0f1f22"), "bottom": Color("143327"),
		"nebula": [Color("1f6f5a"), Color("3fbf8a"), Color("b8e86a")],
		"planets": [Color("3f8f6a"), Color("6a9f3f"), Color("2f7c84")], "neb": 0.9},
	"sky_redshift": {"top": Color("1e0f1a"), "bottom": Color("3a1418"),
		"nebula": [Color("7a1f3a"), Color("c0402f"), Color("ff9a4a")],
		"planets": [Color("b0403f"), Color("8a2f5a"), Color("c07a4a")], "neb": 1.0},
	"sky_gilded": {"top": Color("17142a"), "bottom": Color("2e2418"),
		"nebula": [Color("6a5a2f"), Color("c09a3f"), Color("ffe08a")],
		"planets": [Color("c09a3f"), Color("8a6a3f"), Color("5b4f9e")], "neb": 0.6},
	"sky_void": {"top": Color("05060c"), "bottom": Color("0b0d1a"),
		"nebula": [Color("1a1f3a"), Color("2f2a5a"), Color("4a3f7a")],
		"planets": [Color("3a3f6a"), Color("2a3a4a"), Color("4a2f4a")], "neb": 0.5},
}


static func item(id: String) -> Dictionary:
	for it in TRACK + REWARD_ITEMS:
		if it.id == id:
			return it
	return {}


## Unlocked at `sparks` all-time, or for a reward item, once its reward is in `claimed`
## (save.data.rewards).
static func is_unlocked(id: String, sparks: int, claimed: Array = []) -> bool:
	var it := item(id)
	if it.has("reward"):
		return claimed.has(it.reward)
	return not it.is_empty() and sparks >= int(it.at)


## The reward item a reward id unlocks, or {}.
static func reward_item(reward_id: String) -> Dictionary:
	for it in REWARD_ITEMS:
		if it.reward == reward_id:
			return it
	return {}


## Items unlocked by going from `before` to `after` sparks, in track order.
static func newly_unlocked(before: int, after: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in TRACK:
		if before < int(it.at) and after >= int(it.at):
			out.append(it)
	return out


## The next item still locked at `sparks`, or {} when the track is full.
static func next_item(sparks: int) -> Dictionary:
	for it in TRACK:
		if sparks < int(it.at):
			return it
	return {}


## How far along the step to the next item, 0..1 (1 when the track is full).
static func progress(sparks: int) -> float:
	var nxt := next_item(sparks)
	if nxt.is_empty():
		return 1.0
	var prev := 0
	for it in TRACK:
		if int(it.at) <= sparks:
			prev = maxi(prev, int(it.at))
	return clampf(float(sparks - prev) / float(int(nxt.at) - prev), 0.0, 1.0)


static func palette(id: String) -> Array:
	return PALETTES.get(id, PALETTES.palette_pastel)


static func sky(id: String) -> Dictionary:
	return SKIES.get(id, SKIES.sky_deep)


## The stretch `it` sits in (its index in STRETCHES).
static func stretch_of(it: Dictionary) -> int:
	var n := 0
	for i in STRETCHES.size():
		if int(it.get("at", 0)) >= int(STRETCHES[i].from):
			n = i
	return n


static func label(it: Dictionary) -> String:
	return "%s %s" % [it.name, it.kind]
