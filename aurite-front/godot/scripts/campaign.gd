class_name Campaign
extends RefCounted
## The three campaigns, in story order (Guillaume's memo, 2026-11-28): I Iron Tide as the Vanguard (blue), II Embers
## of the Pact as the Ashen Pact (red), the same war from the other side, III The Hollow Song as the Choir (green),
## opened once II is won; its missions name their enemy army ("efac"). Ids are kept from the old order, so saved
## progress stays with its campaign. A mission's "ep" (I-1 ...) plays that episode's news and briefing
## (scripts/broadcast.gd) before it, and {"line": key} anywhere a mission says something speaks that script line.
## Mood (the story's descent; a mission can set "mood" itself): 0 pulpy for campaign I up to I-4, 1 cracked from
## I-5 (CRACK) and through campaign II, 2 grim for campaign III. Menu, logo and later music and grading follow it.
##
## Map coordinates are tiles (64×64 unless the map sets "size"): x grows east, y grows south. A mission's map is drawn by MapGen
## from the primitives in "map" (rivers, lakes, ridges, mesas, gaps, roads, ore fields, sea) on top of noise.
## Goals run one after the other; see Sim.goal_tick() for every kind:
##   destroy_all · kill (types or tag) · mine (n, t limit) · survive (t) · reach (at, who) · hold (zones, t)
##   escort (at, need: units tagged "vip" walk off there) · rescue (free every captive) · capture (tag, with engineers)
## A goal's "done" can give a base, credits, tech, units, and say something. "keep": lose if the player has none of
## these types left (heroes, the Command Yard). Posts are enemy positions that hold their ground.

## The Pact names its own: "power" is its Furnace, "barracks" its Muster Hall, "rifle" its Militia (D.FACS.ashen.sub).
const ASH_EARLY := ["power", "hearth", "refinery", "barracks", "turret", "wall", "rifle", "lancer", "pyro", "harv"]
const VAN_EARLY := ["power", "refinery", "barracks", "turret", "wall", "rifle", "lancer", "medic", "ranger", "harv"]
const CHO_EARLY := ["garden", "burrow", "spire", "thorn", "thrall", "sapper", "skitter"]

static func all() -> Array:
	return [
		{"id": "vanguard", "fac": "vanguard", "num": "I", "name": "Iron Tide",
		 "tag": "Play the Vanguard. The Directorate lands in the Sable valley to bring the Concession back under lawful administration.", "missions": vanguard()},
		{"id": "ashen", "fac": "ashen", "num": "II", "name": "Embers of the Pact",
		 "tag": "The same war from the other side. The foundry towns rise against the Iron Tide. Play the Ashen Pact.", "missions": ashen()},
		{"id": "choir", "fac": "choir", "num": "III", "name": "The Hollow Song",
		 "tag": "Play the Hollow Choir. While the Iron Tide breaks over the valley, the miners who stayed below wake up and sing.", "missions": choir()},
	]

const CRACK := 4   # index of I-5 (Redrock), where the news and the briefing stop agreeing

static func mood(camp_id: String, idx: int) -> int:
	match camp_id:
		"vanguard": return 1 if idx >= CRACK else 0
		"ashen": return 1
		"choir": return 2
	return 0

static func _plus(a: Array, b: Array) -> Array:
	var r := a.duplicate()
	for x in b:
		if not r.has(x): r.append(x)
	return r

# =====================================================================================
# Campaign II: Embers of the Pact (Ashen Pact); rewritten for the new story in phase 7
# =====================================================================================
static func ashen() -> Array:
	var t2 := _plus(ASH_EARLY, ["factory", "raider", "boars"])
	var t3 := _plus(t2, ["scorpion", "anvilf", "brute", "kettle", "flak", "arty", "engineer"])
	var t4 := _plus(t3, ["helipad", "wasp", "tech", "pylon", "arcc", "anvila"])
	var van_ai := ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "buggy", "tank", "harv", "k9"]
	var van_ai2 := _plus(van_ai, ["flak", "repair", "arty", "comms", "ranger", "helipad", "skyhawk", "jump", "hornets", "spotter"])
	return [
		# ---- 1: no base, the hero reaches a hilltop and holds it
		{"title": "Smoke on the River", "tag": "Light the warning fire", "seed": 1101, "diff": "easy", "credits": [0, 0],
		 "theatre": "Hollin's Rise, above the Sable river · dawn",
		 "brief": "Vanguard landing barges are on the Sable at first light, and the foundry towns are still asleep. Kestrel Vey, take your cell up Hollin's Rise and light the old signal fire. Then hold the hill until the town militia reaches you.",
		 "obj": ["Bring Kestrel Vey to the signal tower on Hollin's Rise", "Hold the rise for 2:30", "Kestrel Vey must survive", "New: heroes heal themselves when out of the fight"],
		 "heroes": ["vey"],
		 "map": {"theme": "temperate", "p0": [8, 55], "e0": null, "rock": 0.72,
			"rivers": [{"pts": [[48, 0], [45, 14], [50, 30], [46, 46], [51, 63]], "w": 1.8}], "gaps": [[47, 22, 2], [48, 40, 2]],
			"mesas": [[24, 32, 3], [38, 40, 3], [16, 18, 3], [30, 10, 2.5]], "roads": [[[8, 55], [16, 44], [25, 28], [33, 19]]],
			"ore": [[14, 44, 2.6], [40, 26, 2.4]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["vey"], "punits": [["rifle", 4], ["pyro", 2], ["medic", 1]], "keep": ["vey"],
		 "posts": [{"at": [22, 38], "u": [["rifle", 3]]}, {"at": [35, 21], "u": [["rifle", 2], ["lancer", 1]]}, {"at": [42, 30], "u": [["buggy", 1], ["rifle", 2]]}],
		 "goals": [
			{"k": "reach", "at": [33, 18], "r": 2.5, "who": "hero", "label": "signal tower",
			 "done": {"say": "The warning fire is lit. Every town in the valley can see it. Hold the rise!"}},
			{"k": "survive", "t": 150, "label": "Hold Hollin's Rise", "zone": [33, 18],
			 "waves": {"first": 8, "every": 32, "n": 5, "from": [[60, 14], [60, 34]], "to": [33, 18],
				"list": [["rifle", 2, 1, 1], ["buggy", 1, 0.5, 2], ["lancer", 0, 1, 3]]},
			 "done": {"say": "Militia on the road! The Pact is awake."}},
		 ]},
		# ---- 2: first base, wipe out the bridgehead
		{"title": "Kettleford", "tag": "Throw back the bridgehead", "seed": 1202, "diff": "easy", "credits": [4000, 1500],
		 "theatre": "Kettleford foundry town · autumn",
		 "brief": "The Vanguard has a bridgehead on our side of the river, right above Kettleford's foundries. The town council has handed you its yards. Build up, train a strike force and drive them back into the water.",
		 "obj": ["Destroy every Vanguard unit and structure", "Keep your Command Yard standing", "New: base building, the Workshop, Ram Bikes, Slag Boars"],
		 "map": {"theme": "autumn", "p0": [10, 52], "e0": [52, 12], "rock": 0.73,
			"rivers": [{"pts": [[0, 24], [16, 28], [30, 31], [44, 30], [63, 40]], "w": 1.7}], "gaps": [[14, 28, 2], [38, 31, 2], [56, 36, 2]],
			"ore": [[18, 46, 3.2], [7, 38, 3], [28, 42, 3], [44, 20, 3], [33, 12, 3], [55, 26, 2.6]], "roads": [[[10, 52], [14, 28], [30, 18], [52, 12]]]},
		 "tech": _plus(t2, []), "aiTech": ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "buggy", "harv"], "aiBuild": false, "aiFirst": 420,
		 "pbase": ["power", "power", "barracks", "refinery"], "punits": [["rifle", 7], ["lancer", 3], ["raider", 3]], "keep": ["hq"],
		 "ehq": "barracks", "ebase": ["power", "power", "refinery", "factory", "turret", "turret"], "eunits": [["rifle", 4], ["lancer", 1], ["buggy", 1]],
		 "posts": [{"at": [40, 26], "b": ["turret"], "u": [["rifle", 2]]}, {"at": [18, 24], "u": [["rifle", 3]]}],
		 "goals": [{"k": "destroy_all", "label": "Vanguard bridgehead"}]},
		# ---- 3: economy race against raiders
		{"title": "Dust and Ore", "tag": "Fill the foundries", "seed": 1303, "diff": "normal", "credits": [3000, 1500],
		 "theatre": "The Dust Flats, south of the valley · dry season",
		 "brief": "Every foundry in the Pact is cold for lack of aurite. The Dust Flats are thick with it, but Vanguard buggies hunt anything that moves out there. Build refineries, guard your harvesters and ship 10,000 aurite before the supply trains leave.",
		 "obj": ["Deliver 10,000 aurite within 13 minutes", "Keep your Command Yard standing", "New: Anvil Tanks and their kits, Rivet Brutes, Kettle Rams, Flak Nests, the Big Howler"],
		 "map": {"theme": "arid", "p0": [9, 54], "e0": [54, 9], "rock": 0.8, "dirt": 0.55,
			"mesas": [[20, 20, 4], [32, 32, 4.5], [44, 44, 4], [14, 34, 3], [40, 15, 3], [27, 50, 3], [50, 28, 3]],
			"ore": [[18, 48, 3.4], [7, 41, 3], [26, 40, 3.2], [38, 53, 3], [22, 27, 3], [42, 36, 3.4], [31, 13, 3], [51, 20, 3]]},
		 "tech": t3, "aiTech": van_ai, "aiFirst": 230,
		 "pbase": ["power", "refinery"], "punits": [["rifle", 4], ["raider", 2], ["scorpion", 1]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "refinery", "barracks", "factory", "turret", "turret"], "eunits": [["rifle", 3], ["buggy", 2]],
		 "events": [
			{"t": 120, "say": "Buggies on the flats, heading for your harvesters", "spawn": [{"at": [62, 34], "u": [["buggy", 3]], "go": "harv"}]},
			{"t": 330, "say": "Another raid on the harvesters", "spawn": [{"at": [36, 2], "u": [["buggy", 3], ["tank", 1]], "go": "harv"}]},
			{"t": 540, "say": "Vanguard armor rolling for the refineries", "spawn": [{"at": [62, 50], "u": [["tank", 2], ["buggy", 2]], "go": "harv"}]}],
		 "goals": [{"k": "mine", "n": 10000, "t": 780, "label": "aurite shipped"}]},
		# ---- 4: escort a refugee convoy through an ambush
		{"title": "Refugee Road", "tag": "Get the convoy through", "seed": 1404, "diff": "normal", "credits": [0, 0],
		 "theatre": "The Ironpine road · first snow",
		 "brief": "Kettleford is burning behind us and its families are on the road east, packed into three foundry trucks. The road runs between two ridges and the Vanguard knows it. Clear the ambushes and get at least two trucks to the Ironpine gate.",
		 "obj": ["Get 2 of the 3 Convoy Trucks to the Ironpine gate (east)", "Kestrel Vey must survive", "Trucks move only when you order them"],
		 "heroes": ["vey"],
		 "map": {"theme": "snow", "p0": [5, 32], "e0": null, "rock": 0.74,
			"ridges": [{"pts": [[0, 22], [14, 20], [28, 25], [42, 20], [63, 23]], "w": 2.4}, {"pts": [[0, 43], [16, 45], [30, 39], [46, 45], [63, 41]], "w": 2.4}],
			"gaps": [[28, 25, 2], [34, 40, 1.6]], "lakes": [[20, 10, 4], [44, 54, 4], [54, 10, 3]],
			"roads": [[[5, 32], [18, 33], [30, 30], [42, 33], [52, 29], [61, 31]]], "ore": [[12, 12, 2.4], [50, 54, 2.4]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["vey"], "punits": [["raider", 3], ["rifle", 4], ["lancer", 3], ["medic", 1]], "pvip": [["truck", 3]], "keep": ["vey"],
		 "posts": [{"at": [22, 29], "u": [["rifle", 3], ["lancer", 1]]}, {"at": [36, 35], "b": ["turret"], "u": [["rifle", 2], ["tank", 1]]},
			{"at": [48, 29], "b": ["turret", "turret"], "u": [["lancer", 2], ["rifle", 3]]}, {"at": [56, 34], "u": [["tank", 1], ["rifle", 2]]}],
		 "events": [
			{"t": 100, "say": "Buggies coming through the north pass, going for the trucks", "spawn": [{"at": [28, 8], "u": [["buggy", 2], ["rifle", 3]], "go": "vip"}]},
			{"t": 240, "say": "Vanguard tanks from the south", "spawn": [{"at": [36, 58], "u": [["tank", 2], ["rifle", 2]], "go": "vip"}]}],
		 "goals": [{"k": "escort", "at": [61, 31], "r": 3, "need": 2, "label": "Ironpine gate"}]},
		# ---- 5: hold a mountain pass
		{"title": "Ironpine Pass", "tag": "Hold the pass", "seed": 1505, "diff": "normal", "credits": [6000, 0],
		 "theatre": "Ironpine Pass · deep winter",
		 "brief": "The refugees are behind the Ironpine wall, and the Vanguard wants through before the snow closes the pass. Our sappers will bring the cliffs down in ten minutes. Until then, nothing gets past. Watch the sky: the Directorate flies gunships now.",
		 "obj": ["Hold out for 10 minutes", "Keep your Command Yard standing", "New: Scrappers revive wrecks and strip them for aurite"],
		 "map": {"theme": "snow", "p0": [32, 54], "e0": [32, 7], "rock": 0.75,
			"ridges": [{"pts": [[0, 27], [18, 29], [27, 31]], "w": 2.6}, {"pts": [[37, 31], [46, 29], [63, 27]], "w": 2.6}],
			"gaps": [[9, 28, 1.6]], "lakes": [[52, 46, 3.5], [12, 46, 3]],
			"ore": [[22, 48, 3.4], [42, 48, 3.4], [32, 40, 3], [24, 14, 3], [40, 14, 3]]},
		 "tech": t3, "aiTech": [], "aiBuild": false, "aiProd": false,
		 "pbase": ["power", "power", "refinery", "barracks", "factory"], "punits": [["scorpion", 2], ["rifle", 4], ["lancer", 3], ["pyro", 2]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "refinery", "barracks", "factory", "helipad", "turret", "turret", "bastion"],
		 "goals": [{"k": "survive", "t": 600, "label": "Hold the pass",
			"waves": {"first": 45, "every": 55, "n": 11, "from": [[20, 4], [44, 4], [32, 3]],
				"list": [["rifle", 3, 1, 1], ["lancer", 1, 0.5, 1], ["buggy", 2, 0, 2], ["tank", 0, 1, 3], ["ranger", 2, 0, 4], ["arty", 1, 0, 5], ["skyhawk", 2, 0, 6], ["bulwark", 1, 0, 8]]}}]},
		# ---- 6: capture with engineers, then keep it
		{"title": "Silent Wires", "tag": "Steal their codes", "seed": 1606, "diff": "normal", "credits": [6000, 4000],
		 "theatre": "The Reedmarsh · fog season",
		 "brief": "The Vanguard talks to its whole army through one Comms Array out in the Reedmarsh. Take it intact with Scrappers and we hear every order they give. Old Brann has rolled The Furnace out of the foundry to help: point it at anything that guards the array, but do not burn the array itself.",
		 "obj": ["Capture the Vanguard Comms Array with a Scrapper (do not destroy it)", "Then hold it for 2 minutes", "Kestrel Vey must survive", "New hero: The Furnace, Old Brann's arc tank"],
		 "heroes": ["vey", "furnace"],
		 "map": {"theme": "marsh", "p0": [8, 54], "e0": [55, 9], "rock": 0.78,
			"lakes": [[20, 20, 4], [30, 41, 4.5], [44, 32, 3.6], [13, 32, 3], [50, 49, 4], [36, 12, 3], [23, 55, 2.6], [58, 30, 2.6]],
			"rivers": [{"pts": [[0, 45], [18, 43], [26, 36]], "w": 1.1}], "gaps": [[10, 44, 1.5]],
			"ore": [[16, 48, 3.2], [6, 40, 2.8], [28, 28, 3], [40, 22, 3], [48, 12, 2.8], [52, 40, 2.8]]},
		 "tech": t3, "aiTech": van_ai2, "aiBuild": false, "aiFirst": 320,
		 "pbase": ["power", "power", "refinery", "barracks", "factory"], "pheroes": ["vey", "furnace"], "punits": [["engineer", 3], ["scorpion", 2], ["raider", 2], ["rifle", 4]], "keep": ["vey"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "refinery", "barracks", "factory", "turret", "flak", "helipad"], "eunits": [["tank", 2], ["rifle", 3]],
		 "posts": [{"at": [42, 24], "b": ["comms", "turret", "power"], "u": [["rifle", 3], ["ranger", 2]], "tag": "cap"}],
		 "goals": [
			{"k": "capture", "tag": "cap", "types": ["comms"], "label": "Vanguard Comms Array",
			 "done": {"say": "The array is ours and their orders are pouring in. They will want it back.", "credits": 2000}},
			{"k": "survive", "t": 120, "label": "Hold the Comms Array", "protect": ["comms"],
			 "waves": {"first": 6, "every": 40, "n": 3, "from": [[60, 6], [62, 20]], "to": "comms",
				"list": [["tank", 2, 1, 1], ["rifle", 4, 1, 1], ["skyhawk", 1, 1, 2]]}}]},
		# ---- 7: hunt the enemy hero
		{"title": "The Iron Saint", "tag": "Stop Marshal Dace", "seed": 1707, "diff": "normal", "credits": [7500, 5000],
		 "theatre": "The Cinder Hills, the Pact's heartland · dusk",
		 "brief": "From the codes we know the name of their spearhead: the Iron Saint, Marshal Corwin Dace's own command tank. Where it goes, the Vanguard follows. It is parked in the Cinder Hills, and it will come for our forges soon. Destroy the Iron Saint, then their forward Command Yard.",
		 "obj": ["Destroy the Iron Saint", "Then destroy the Vanguard Command Yard", "Keep your Command Yard standing", "New: the Old Works, Arc Crawlers, Arc Pylons, the Mooring Mast and Gyro Hammers"],
		 "heroes": ["furnace"],
		 "map": {"theme": "ash", "dusk": true, "p0": [10, 52], "e0": [52, 12], "rock": 0.7,
			"rivers": [{"pts": [[20, 0], [24, 16], [17, 30]], "w": 1.3}, {"pts": [[63, 30], [47, 36], [40, 50], [44, 63]], "w": 1.3}],
			"gaps": [[24, 10, 1.6], [43, 42, 1.6]], "ridges": [{"pts": [[28, 20], [36, 28], [30, 40]], "w": 2}],
			"ore": [[18, 46, 3.2], [8, 38, 3], [30, 48, 3], [36, 14, 3], [46, 24, 3], [54, 34, 2.6]]},
		 "tech": t4, "aiTech": van_ai2, "aiFirst": 260,
		 "pbase": ["power", "power", "refinery", "barracks", "factory", "tech"], "pheroes": ["furnace"], "punits": [["scorpion", 3], ["pyro", 3], ["lancer", 3], ["medic", 1]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "refinery", "barracks", "factory", "repair", "turret", "turret", "flak", "bastion"],
		 "eheroes": ["saint"], "eunits": [["tank", 3], ["bulwark", 1], ["rifle", 4], ["ranger", 2]],
		 "events": [{"t": 240, "say": "The Iron Saint is rolling. Marshal Dace leads from the front!", "attack": "hero"}],
		 "goals": [
			{"k": "kill", "types": ["saint"], "label": "Iron Saint",
			 "done": {"say": "The Iron Saint burns! Dace's crew drag him out and run. Now break their Command Yard."}},
			{"k": "kill", "types": ["hq"], "label": "Vanguard Command Yard"}]},
		# ---- 8: finale, superweapon race
		{"title": "Embers", "tag": "Break the Skyfall", "seed": 1808, "diff": "hard", "credits": [10000, 6000], "swCh": 80.0,
		 "theatre": "Sable Mouth, the Vanguard's sea camp · dusk",
		 "brief": "The Vanguard has fallen back to its sea camp at Sable Mouth and finished a Skyfall Battery there. Its missiles can reach every town we have. Captain Ilse Harrow, their best marksman, guards the cliffs. Every system the Pact owns is yours. Destroy the Skyfall Battery and their Command Yard, and the Directorate goes home.",
		 "obj": ["Destroy the Skyfall Battery and the Vanguard Command Yard", "The Skyfall strikes your biggest cluster of buildings each time it charges", "Kestrel Vey must survive", "New: Rift Engine, Foundry Juggernaut, Ember Zeppelins"],
		 "heroes": ["vey", "furnace"],
		 "map": {"theme": "temperate", "dusk": true, "p0": [12, 54], "e0": [50, 15], "rock": 0.74, "sea": {"edge": "n", "d": 5},
			"ridges": [{"pts": [[36, 4], [36, 20], [44, 30], [63, 30]], "w": 2}], "gaps": [[36, 13, 2], [42, 27, 2], [56, 30, 2]],
			"rivers": [{"pts": [[0, 30], [20, 34], [30, 44], [32, 63]], "w": 1.5}], "gaps2": [[18, 34, 2], [30, 53, 2]],
			"ore": [[18, 48, 3.4], [6, 42, 3], [24, 24, 3.2], [8, 18, 3], [46, 40, 3.2], [56, 40, 3], [44, 12, 2.8], [28, 56, 2.8]]},
		 "tech": null, "aiTech": null, "aiFirst": 230,
		 "pbase": ["power", "power", "power", "refinery", "barracks", "factory", "tech", "hearth"], "pheroes": ["vey", "furnace"],
		 "punits": [["scorpion", 3], ["arcc", 1], ["pyro", 3], ["lancer", 3], ["medic", 2]], "keep": ["vey"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "power", "refinery", "refinery", "barracks", "factory", "comms", "helipad", "tech", "flak", "flak", "bastion", "bastion", "turret", "skyfall"],
		 "eheroes": ["harrow"], "eunits": [["tank", 3], ["bulwark", 1], ["ranger", 2], ["skyhawk", 2], ["rifle", 4]],
		 "goals": [{"k": "kill", "types": ["skyfall", "hq"], "label": "Skyfall Battery and Command Yard"}]},
	]

# =====================================================================================
# Campaign I: Iron Tide (Vanguard), episodes I-1 to I-8 of aurite-front/story/c1.md
# =====================================================================================
static func vanguard() -> Array:
	var t1 := _plus(VAN_EARLY, ["factory", "buggy", "tank", "k9"])
	var t2 := _plus(t1, ["flak", "repair", "arty", "engineer", "comms", "jump", "spotter", "hornets", "pk_strike"])
	var t3 := _plus(t2, ["helipad", "skyhawk", "tech", "bulwark", "bastion", "walker", "dome", "pk_wing", "hydrofoil"])
	var ash_ai := ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "pyro", "raider", "scorpion", "harv", "comms"]
	var ash_ai2 := _plus(ash_ai, ["flak", "repair", "arty", "helipad", "wasp", "tech", "arcc", "pylon"])
	return [
		# ---- I-1 Landfall: no base, the bunker, then the Landing Zone and the guns on the cliffs
		{"title": "Landfall", "tag": "Get me a beach", "ep": "I-1", "seed": 2101, "diff": "easy", "credits": [0, 0],
		 "theatre": "Gull Strand, the south coast · morning",
		 "brief": "Three Pact guns on the cliffs over Gull Strand keep the fleet off the coast. Harrow goes in first with a Ranger team, no base and no help. Clear the bunker on the flat ground and Marshal Dace drops a Landing Zone. Then fly in armour, go up the gullies and silence the guns from behind.",
		 "obj": ["Destroy the Pact bunker on the flat ground", "Then destroy the three guns on the cliffs", "Ilse Harrow must survive", "New: the Landing Zone flies vehicles in"],
		 "heroes": ["harrow"],
		 "map": {"size": [72, 56], "theme": "temperate", "p0": [12, 50], "e0": null, "rock": 0.86, "sea": {"edge": "s", "d": 4},
			"levels": [{"rect": [0, 0, 72, 24], "z": 1}], "ramps": [[16, 24, 2.6], [56, 24, 2.6]],
			"roads": [[[12, 50], [24, 42], [36, 36], [50, 40], [56, 26], [52, 14]]],
			"ore": [[22, 44, 2.6], [48, 46, 2.6], [36, 10, 3]],
			"regions": [{"id": "cliff", "rect": [0, 0, 72, 24]}]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["harrow"], "punits": [["ranger", 3], ["rifle", 3], ["medic", 1]], "keep": ["harrow"],
		 "posts": [{"at": [36, 36], "b": ["turret", "barracks"], "u": [["rifle", 3], ["pyro", 1]], "tag": "bunker"},
			{"at": [24, 40], "u": [["rifle", 2]], "tag": "picket", "wake": "guard"},
			{"at": [16, 20], "b": ["turret"], "u": [["rifle", 2]], "tag": "guns"},
			{"at": [36, 18], "b": ["turret", "power"], "u": [["rifle", 2], ["lancer", 1]], "tag": "guns"},
			{"at": [56, 20], "b": ["turret"], "u": [["rifle", 2], ["pyro", 1]], "tag": "guns"},
			{"at": [40, 8], "b": ["barracks", "power"], "u": [["rifle", 3], ["raider", 2]], "tag": "camp", "wake": "asleep"}],
		 "triggers": [
			{"id": "ashore", "when": {"t": 2}, "do": [{"line": "i_1_10"}]},
			{"id": "bunker_seen", "when": {"any": [{"seen": "bunker"}, {"t": 25}]}, "do": [{"line": "i_1_11"}]},
			{"id": "lz", "when": {"goal": 0}, "do": [{"unlock": "cliff"}, {"tech": ["factory", "buggy", "tank", "lancer", "rifle", "barracks", "power"]}, {"checkpoint": "The guns"}]},
			{"id": "up", "when": {"after": ["lz", 9]}, "do": [{"line": "i_1_13"}]},
			{"id": "camp", "when": {"after": ["lz", 70]}, "do": [{"wake": "camp", "to": "hunt"}, {"say": "Pact riders coming down the gullies", "warn": true}]},
			{"id": "gun1", "when": {"all": [{"after": ["lz", 0]}, {"count": {"team": 1, "tag": "guns", "types": ["turret"], "le": 2}}]}, "do": [{"line": "i_1_14"}]}],
		 "goals": [
			{"k": "kill", "tag": "bunker", "types": ["turret", "barracks"], "label": "bunker",
			 "done": {"line": "i_1_12", "base": [24, 46], "pbase": ["factory"], "credits": 2500,
				"spawn": [{"team": 0, "at": [18, 50], "u": [["tank", 2], ["buggy", 1]]}]}},
			{"k": "kill", "tag": "guns", "types": ["turret"], "label": "cliff guns", "done": {"line": "i_1_15"}}]},
		# ---- I-2 The Long Signal: Signal Masts island by island across the Reedmarsh to the relay station
		{"title": "The Long Signal", "tag": "Carry the signal", "ep": "I-2", "seed": 2202, "diff": "easy", "credits": [5000, 0],
		 "theatre": "The Reedmarsh · fog season",
		 "brief": "No signal, no army. Vanguard structures land and work only inside Signal, and the Reedmarsh is a chain of islands in the fog. Plant Signal Masts island by island up to the old Concession relay station, guard them from the raiders in the reeds, and take the relay with an Engineer.",
		 "obj": ["Carry the Signal to the middle islands, then the far islands", "Capture the relay station with an Engineer", "Keep your Command Yard standing", "New: Signal Masts, Deep Drills, Engineers"],
		 "heroes": ["harrow"],
		 "map": {"size": [96, 48], "theme": "marsh", "p0": [9, 24], "e0": null, "rock": 0.86,
			"rivers": [{"pts": [[31, 0], [29, 16], [32, 32], [30, 47]], "w": 1.8}, {"pts": [[61, 0], [63, 14], [60, 30], [62, 47]], "w": 1.8}],
			"gaps": [[29, 12, 1.6], [31, 36, 1.6], [62, 18, 1.6], [61, 30, 1.4]],
			"lakes": [[18, 8, 3], [20, 40, 3], [46, 24, 3.5], [74, 10, 3], [76, 38, 3], [90, 6, 2.5]],
			"ore": [[16, 30, 3], [44, 12, 3], [48, 38, 3], [72, 26, 3]],
			"regions": [{"id": "mid", "rect": [33, 0, 62, 48]}, {"id": "far", "rect": [63, 0, 96, 48]}]},
		 "tech": ["power", "refinery", "barracks", "turret", "rifle", "lancer", "medic", "ranger", "engineer", "factory", "buggy"], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pbase": [], "pheroes": ["harrow"], "punits": [["rifle", 4], ["engineer", 2], ["buggy", 2]], "keep": ["hq"],
		 "posts": [{"at": [44, 30], "u": [["rifle", 3]], "tag": "reeds"},
			{"at": [64, 30], "b": ["turret", "power"], "u": [["rifle", 2], ["lancer", 1]], "tag": "causeway"},
			{"at": [80, 16], "u": [["rifle", 3], ["pyro", 1]]},
			{"at": [86, 26], "b": ["tech", "power", "turret"], "u": [["rifle", 3]], "tag": "relay"}],
		 "radio": [{"on": "bld_lost", "line": "i_2_10"}],
		 "triggers": [
			{"id": "mid", "when": {"goal": 0}, "do": [{"unlock": "mid"}, {"line": "i_2_08"}, {"checkpoint": "The middle islands"}]},
			{"id": "raid1", "when": {"after": ["mid", 45]}, "do": [{"line": "i_2_09"}, {"spawn": [{"at": [46, 2], "u": [["raider", 2], ["rifle", 2]], "go": "mast"}]}]},
			{"id": "raid2", "when": {"after": ["mid", 150]}, "do": [{"spawn": [{"at": [40, 46], "u": [["raider", 3]], "go": "mast"}]}]},
			{"id": "far", "when": {"goal": 1}, "do": [{"unlock": "far"}, {"line": "i_2_08"}, {"checkpoint": "The far islands"}]},
			{"id": "cut", "when": {"all": [{"region": "far"}, {"seen": "causeway"}]}, "do": [{"line": "i_2_11"}]},
			{"id": "raid3", "when": {"after": ["far", 60]}, "do": [{"spawn": [{"at": [94, 46], "u": [["raider", 3], ["pyro", 2]], "go": "mast"}]}]}],
		 "goals": [
			{"k": "signal", "at": [34, 22], "label": "middle islands"},
			{"k": "signal", "at": [65, 22], "label": "far islands"},
			{"k": "capture", "tag": "relay", "types": ["works"], "label": "relay station", "done": {"line": "i_2_12"}}]},
		# ---- I-3 Kettleford: the town will not attack; its guns drink from the Furnaces on the eastern spur
		{"title": "Kettleford", "tag": "Cut the Furnaces", "ep": "I-3", "seed": 2303, "diff": "normal", "credits": [6000, 30000],
		 "theatre": "Kettleford foundry town · autumn",
		 "brief": "Kettleford sits behind its river and its walls, and its garrison outnumbers you three to one. It will not attack. Its Arc Pylons drink from the Furnaces on the eastern spur: take a bridge or fly over the river, cut the Furnaces, and the guns go dark. Strike, pull back while the Aegis shields recover, strike again.",
		 "obj": ["Destroy the Furnaces on the eastern spur", "Then break the garrison: Command Yard, Muster Hall and Workshop", "Keep your Command Yard standing", "New: Aegis shields recover out of the fight, recovery beacons"],
		 "map": {"size": [80, 64], "theme": "autumn", "p0": [18, 54], "e0": [28, 9], "rock": 0.8,
			"rivers": [{"pts": [[0, 31], [20, 33], [40, 30], [58, 33], [80, 31]], "w": 1.8}], "gaps": [[22, 33, 1.8], [52, 32, 1.8]],
			"levels": [{"rect": [62, 4, 80, 26], "z": 1}], "ramps": [[63, 27, 2.4]],
			"roads": [[[18, 54], [22, 40], [22, 33], [24, 20], [28, 10]], [[52, 32], [60, 26], [70, 16]]],
			"ore": [[12, 46, 3.2], [30, 48, 3], [44, 52, 3], [8, 38, 2.6], [40, 14, 3], [14, 12, 3]]},
		 "tech": t2, "aiTech": [], "aiBuild": false, "aiProd": false,
		 "pbase": ["power", "barracks", "refinery", "factory"], "punits": [["tank", 3], ["rifle", 5], ["lancer", 3], ["buggy", 2]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["barracks", "refinery", "factory"], "eunits": [["rifle", 6], ["pyro", 3], ["scorpion", 2]],
		 "posts": [{"at": [14, 26], "b": ["pylon", "turret"], "u": [["rifle", 3], ["lancer", 1]], "tag": "town"},
			{"at": [32, 25], "b": ["pylon", "turret", "flak"], "u": [["rifle", 3], ["pyro", 2]], "tag": "town"},
			{"at": [48, 26], "b": ["pylon", "turret"], "u": [["scorpion", 2], ["rifle", 2]], "tag": "town"},
			{"at": [56, 22], "u": [["rifle", 3], ["lancer", 2]], "tag": "bridge"},
			{"at": [71, 14], "b": ["power", "power", "power"], "u": [["rifle", 3], ["pyro", 2], ["scorpion", 1]], "tag": "spur"}],
		 "triggers": [
			{"id": "bank", "when": {"t": 4}, "do": [{"line": "i_3_08"}]},
			{"id": "shields", "when": {"any": [{"t": 150}, {"count": {"team": 0, "types": ["tank"], "le": 2}}]}, "do": [{"line": "i_3_09"}]},
			{"id": "beacons", "when": {"all": [{"after": ["shields", 25]}, {"count": {"team": 0, "types": ["tank"], "le": 2}}]}, "do": [{"line": "i_3_10"}]},
			{"id": "spur", "when": {"any": [{"enter": [52, 30, 3]}, {"enter": [63, 28, 4]}, {"seen": "spur"}]}, "do": [{"line": "i_3_11"}, {"checkpoint": "The spur"}]}],
		 "goals": [
			{"k": "kill", "tag": "spur", "types": ["power"], "label": "Furnaces on the spur", "done": {"line": "i_3_12"}},
			{"k": "kill", "types": ["hq", "barracks", "factory"], "label": "Kettleford garrison"}]},
		# ---- I-4 Glass Flats: Deep Drills strip the fields; a drill goes silent; every raider comes at dusk
		{"title": "Glass Flats", "tag": "Strip the aurite", "ep": "I-4", "seed": 2404, "diff": "normal", "credits": [4000, 4000],
		 "theatre": "The Glass Flats · high summer",
		 "brief": "Twelve thousand aurite, then the transports lift. Deep Drills strip a field fast and leave it dead, so keep moving outward: there is always more ore. Raiders will come, and the Flats have no cover. Bring your own.",
		 "obj": ["Deliver 12,000 aurite within 14 minutes", "Keep your Command Yard standing", "Deep Drills kill their field: sell a dry one and land another"],
		 "map": {"theme": "arid", "p0": [10, 12], "e0": [53, 52], "rock": 0.8,
			"mesas": [[24, 26, 4], [38, 20, 3.5], [20, 44, 3.5], [40, 40, 4], [52, 30, 3], [32, 54, 3]],
			"rivers": [{"pts": [[0, 34], [22, 34], [34, 30], [63, 22]], "w": 0.9}], "gaps": [[14, 34, 1.5], [30, 31, 1.5], [48, 26, 1.5]],
			"ore": [[18, 16, 3.4], [8, 24, 3], [28, 12, 3], [14, 30, 3], [30, 38, 3.4], [46, 12, 3], [8, 48, 3], [44, 48, 3]]},
		 "tech": t2, "aiTech": ash_ai, "aiFirst": 300,
		 "pbase": ["power", "refinery", "barracks", "factory"], "punits": [["tank", 2], ["buggy", 2], ["rifle", 4]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "refinery", "barracks", "factory", "turret", "turret"], "eunits": [["raider", 3], ["rifle", 3]],
		 "events": [
			{"t": 150, "say": "Raider bikes going for your drills", "spawn": [{"at": [62, 8], "u": [["raider", 3]], "go": "harv"}]},
			{"t": 330, "say": "More raiders on the flats", "spawn": [{"at": [2, 62], "u": [["raider", 3], ["pyro", 2]], "go": "harv"}]}],
		 "triggers": [
			{"id": "dead", "when": {"dry": true}, "do": [{"line": "i_4_07"}]},
			{"id": "third", "when": {"mined": 8000}, "do": [{"line": "i_4_08"}]},
			{"id": "silent", "when": {"after": ["third", 12]}, "do": [{"line": "i_4_09"}, {"checkpoint": "The silent drill"}]},
			{"id": "crew", "when": {"after": ["silent", 6]}, "do": [{"line": "i_4_10"}]},
			{"id": "hum", "when": {"after": ["silent", 12]}, "do": [{"line": "i_4_11"}]},
			{"id": "maint", "when": {"after": ["silent", 18]}, "do": [{"line": "i_4_12"}]},
			{"id": "dust", "when": {"after": ["silent", 40]}, "do": [{"line": "i_4_13", "warn": true},
				{"spawn": [{"at": [62, 8], "u": [["raider", 4], ["scorpion", 1]], "go": "harv"}, {"at": [2, 62], "u": [["raider", 4], ["pyro", 2]], "go": "harv"}]}]},
			{"id": "hold", "when": {"after": ["dust", 6]}, "do": [{"line": "i_4_14"}]},
			{"id": "dust2", "when": {"after": ["dust", 60]}, "do": [{"spawn": [{"at": [62, 40], "u": [["scorpion", 2], ["raider", 3]], "go": "harv"}]}]}],
		 "goals": [{"k": "mine", "n": 12000, "t": 840, "label": "aurite delivered", "done": {"line": "i_4_15"}}]},
		# ---- I-5 Redrock: no base, along the rims to the camp, the engineers out, the archive in the camp office
		{"title": "Redrock", "tag": "Bring my people home", "ep": "I-5", "seed": 2505, "diff": "normal", "credits": [0, 0],
		 "theatre": "Redrock labour camp, the Dust Flats · noon",
		 "brief": "The Pact holds Directorate engineers at the Redrock labour camp. Harrow takes Jump Troopers and scouts in, no base. The guards own the canyon floors: use the rims. Free the engineers and walk them out through the canyon mouth. Touch nothing else in that place.",
		 "obj": ["Free the engineers at Redrock camp (move a unit next to them)", "Bring 4 of them to the canyon mouth (south-west)", "Ilse Harrow must survive", "Jump Troopers hop up and down the rims"],
		 "heroes": ["harrow"],
		 "map": {"theme": "arid", "p0": [7, 56], "e0": null, "rock": 0.84,
			"levels": [{"pts": [[4, 44], [12, 30], [20, 18], [34, 8], [46, 6]], "w": 4.5, "z": 1}, {"rect": [52, 30, 64, 64], "z": 1}],
			"ramps": [[6, 46, 2.4], [46, 8, 2.4], [53, 40, 2]],
			"mesas": [[30, 30, 4], [40, 44, 3.5], [22, 48, 3]],
			"ore": [[44, 10, 3], [50, 18, 3], [20, 54, 2.6]], "roads": [[[7, 56], [20, 46], [32, 30], [46, 15]]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["harrow"], "punits": [["jump", 4], ["ranger", 2], ["medic", 1]], "keep": ["harrow"],
		 "posts": [{"at": [47, 14], "b": ["turret", "turret", "barracks", "power"], "u": [["pyro", 2], ["rifle", 3]], "tag": "camp"},
			{"at": [30, 36], "u": [["rifle", 3], ["lancer", 1]], "tag": "garrison", "wake": "guard"},
			{"at": [20, 40], "u": [["raider", 2], ["rifle", 2]], "tag": "garrison", "wake": "guard"},
			{"at": [58, 50], "b": ["power", "barracks"], "u": [["rifle", 4], ["raider", 2]], "tag": "garrison", "wake": "asleep"}],
		 "captives": [{"at": [51, 10], "u": [["engineer", 4], ["rifle", 2]]}],
		 "triggers": [
			{"id": "rims", "when": {"t": 3}, "do": [{"line": "i_5_06"}]},
			{"id": "shafts", "when": {"t": 40}, "do": [{"line": "i_5_07"}]},
			{"id": "free", "when": {"goal": 0}, "do": [{"line": "i_5_08"}, {"checkpoint": "The walk out"}]},
			{"id": "office", "when": {"after": ["free", 6]}, "do": [{"line": "i_5_10"}]},
			{"id": "list", "when": {"after": ["free", 11]}, "do": [{"line": "i_5_11"}]},
			{"id": "names", "when": {"after": ["free", 16]}, "do": [{"line": "i_5_12"}]},
			{"id": "sings", "when": {"after": ["free", 21]}, "do": [{"line": "i_5_13"}]},
			{"id": "order9", "when": {"after": ["free", 25]}, "do": [{"line": "i_5_14"}]},
			{"id": "paper", "when": {"after": ["free", 29]}, "do": [{"line": "i_5_15"}]},
			{"id": "wake", "when": {"after": ["free", 36]}, "do": [{"line": "i_5_09", "warn": true}, {"wake": "garrison", "to": "hunt"},
				{"spawn": [{"at": [62, 2], "u": [["raider", 3], ["scorpion", 1]], "go": "vip"}]}]}],
		 "goals": [
			{"k": "rescue", "label": "engineers"},
			{"k": "escort", "at": [7, 56], "r": 3, "need": 4, "label": "canyon mouth"}]},
		# ---- I-6 Three Spires: light the spires one by one, then hold all three; Vey and the Furnace hit back
		{"title": "Three Spires", "tag": "Hold the valley's lights", "ep": "I-6", "seed": 2606, "diff": "normal", "credits": [7500, 6000],
		 "theatre": "The Spires, the middle valley · autumn afternoon",
		 "brief": "Three hills, three spires, each one lighting a third of the valley for our instruments. Take them one at a time, then hold all three at once. Kestrel Vey leads the Pact counterattack in Brann's Furnace, and Marshal Dace rides up in the Iron Saint to see it for himself.",
		 "obj": ["Hold all three spires at the same time for 2:30 in total (no enemy units inside)", "Keep your Command Yard standing", "Hero: the Iron Saint, Marshal Dace's command tank"],
		 "heroes": ["saint"],
		 "map": {"theme": "autumn", "p0": [10, 54], "e0": [54, 9], "rock": 0.72,
			"mesas": [[28, 22, 2.4], [40, 36, 2.4], [16, 34, 2.2], [48, 22, 2]],
			"rivers": [{"pts": [[63, 44], [44, 48], [30, 56], [24, 63]], "w": 1.4}], "gaps": [[38, 50, 2]],
			"ore": [[18, 48, 3.2], [8, 40, 3], [26, 42, 3], [36, 14, 3], [46, 28, 3], [56, 34, 2.8]],
			"regions": [{"id": "north", "rect": [0, 0, 64, 16]}]},
		 "tech": t3, "aiTech": ash_ai2, "aiFirst": 260,
		 "pbase": ["power", "power", "refinery", "barracks", "factory"], "pheroes": ["saint"], "punits": [["tank", 3], ["rifle", 4], ["lancer", 2], ["medic", 1]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "refinery", "barracks", "factory", "turret", "turret", "flak"], "eunits": [["scorpion", 2], ["pyro", 2], ["rifle", 4]],
		 "eheroes": ["vey", "furnace"],
		 "posts": [{"at": [33, 28], "u": [["rifle", 3], ["lancer", 1]]}],
		 "triggers": [
			{"id": "first", "when": {"any": [{"enter": [22, 26, 2.6]}, {"enter": [33, 30, 2.6]}, {"enter": [44, 18, 2.6]}]}, "do": [{"line": "i_6_07"}, {"unlock": "north"}]},
			{"id": "second", "when": {"all": [{"after": ["first", 20]}, {"any": [{"all": [{"enter": [22, 26, 2.6]}, {"enter": [33, 30, 2.6]}]}, {"all": [{"enter": [33, 30, 2.6]}, {"enter": [44, 18, 2.6]}]}, {"all": [{"enter": [22, 26, 2.6]}, {"enter": [44, 18, 2.6]}]}]}]}, "do": [{"line": "i_6_09"}, {"checkpoint": "Two spires"}]},
			{"id": "vey", "when": {"after": ["second", 10]}, "do": [{"line": "i_6_10", "warn": true}, {"line": "i_6_08"}]},
			{"id": "third", "when": {"all": [{"after": ["second", 5]}, {"enter": [22, 26, 2.6]}, {"enter": [33, 30, 2.6]}, {"enter": [44, 18, 2.6]}]}, "do": [{"line": "i_6_11"}]},
			{"id": "far", "when": {"goal": 0}, "do": [{"line": "i_6_12"}]},
			{"id": "power", "when": {"after": ["far", 5]}, "do": [{"line": "i_6_13"}]},
			{"id": "whole", "when": {"after": ["far", 10]}, "do": [{"line": "i_6_14"}]},
			{"id": "go", "when": {"after": ["far", 14]}, "do": [{"line": "i_6_15"}, {"flag": "emberhold"}]}],
		 "events": [{"t": 300, "say": "Kestrel Vey is leading a raid on the spires!", "attack": "hero"},
			{"t": 520, "say": "Vey and the Furnace are coming again", "attack": "hero"}],
		 "goals": [{"k": "hold", "zones": [[22, 26], [33, 30], [44, 18]], "r": 2.6, "t": 150, "label": "spires"},
			{"k": "flag", "tag": "emberhold", "label": "look toward Emberhold"}]},
		# ---- I-7 Ironpine: in by the plateau or the frozen lake, the fortress yards, Vey into the tunnels, the cliffs fall
		{"title": "Ironpine", "tag": "Find Kestrel Vey", "ep": "I-7", "seed": 2707, "diff": "normal", "credits": [9000, 8000],
		 "theatre": "Ironpine, the Pact's mountain fortress · snow",
		 "brief": "Nobody storms the Ironpine road. There is a plateau behind the fortress: fly a force onto it. Or cut the pylon line over the frozen lake and the fortress guns go dark. Either way, then break into the yards and find Kestrel Vey.",
		 "obj": ["Get in: land on the plateau, or cut the pylon line over the lake", "Break the fortress yards", "Chase Vey to the old mine tunnels", "Then hold out until the storm breaks", "Ilse Harrow must survive"],
		 "heroes": ["harrow"],
		 "map": {"size": [80, 64], "theme": "snow", "p0": [10, 56], "e0": [60, 12], "rock": 0.82,
			"ridges": [{"pts": [[0, 34], [18, 34], [30, 28]], "w": 2.4}, {"pts": [[42, 40], [58, 34], [80, 36]], "w": 2.4}],
			"gaps": [[36, 33, 2]], "lakes": [[22, 18, 5], [12, 10, 3]],
			"levels": [{"rect": [44, 2, 80, 30], "z": 1}, {"rect": [64, 40, 80, 56], "z": 1}], "ramps": [[40, 30, 2.6], [63, 48, 2.2]],
			"roads": [[[10, 56], [24, 46], [36, 33], [44, 24], [58, 14]]],
			"ore": [[16, 48, 3.2], [28, 52, 3], [6, 40, 3], [72, 48, 3], [54, 8, 3]],
			"regions": [{"id": "fort", "rect": [44, 0, 80, 31]}]},
		 "patches": {"fall": {"ridges": [{"pts": [[30, 36], [40, 30]], "w": 1.8}]}},
		 "tech": t3, "aiTech": ash_ai2, "aiBuild": false, "aiProd": true, "aiFirst": 9999,
		 "pbase": ["power", "power", "refinery", "barracks", "factory"], "pheroes": ["harrow"],
		 "punits": [["tank", 3], ["jump", 3], ["ranger", 2], ["lancer", 3], ["medic", 1]], "keep": ["harrow"],
		 "ehq": "hq", "ebase": ["power", "power", "barracks", "factory", "flak"], "eunits": [["scorpion", 2], ["pyro", 3]],
		 "posts": [{"at": [36, 30], "b": ["pylon", "turret", "turret"], "u": [["rifle", 4], ["brute", 2]], "tag": "road"},
			{"at": [20, 22], "b": ["pylon", "power"], "u": [["rifle", 2]], "tag": "pylons"},
			{"at": [24, 12], "b": ["pylon", "power"], "u": [["rifle", 2], ["lancer", 1]], "tag": "pylons"},
			{"at": [72, 46], "u": [["rifle", 3]], "tag": "plateau"},
			{"at": [56, 18], "b": ["barracks", "factory", "turret"], "u": [["rifle", 4], ["scorpion", 1]], "tag": "yards", "wake": "guard"}],
		 "triggers": [
			{"id": "in", "when": {"goal": 0}, "do": [{"unlock": "fort"}, {"checkpoint": "The fortress"}]},
			{"id": "lake", "when": {"all": [{"goal": 0}, {"dead": "pylons"}]}, "do": [{"line": "i_7_08"}]},
			{"id": "plat", "when": {"all": [{"goal": 0}, {"not": {"dead": "pylons"}}]}, "do": [{"line": "i_7_07"}]},
			{"id": "yards", "when": {"after": ["in", 8]}, "do": [{"line": "i_7_09"}]},
			{"id": "run", "when": {"goal": 1}, "do": [{"line": "i_7_10"}, {"spawn": [{"at": [58, 16], "u": [["vey", 1]], "tag": "vey", "go": [74, 6]}]}]},
			{"id": "fall", "when": {"goal": 2}, "do": [{"line": "i_7_11", "warn": true}, {"terrain": "fall"}, {"air": false}, {"checkpoint": "The storm"}]},
			{"id": "storm", "when": {"after": ["fall", 5]}, "do": [{"line": "i_7_12"}]},
			{"id": "hold", "when": {"after": ["fall", 10]}, "do": [{"line": "i_7_13"}]},
			{"id": "clear", "when": {"goal": 3}, "do": [{"line": "i_7_14"}, {"air": true}]},
			{"id": "after", "when": {"after": ["clear", 6]}, "do": [{"line": "i_7_15"}, {"flag": "believed"}]}],
		 "goals": [
			{"k": "any", "label": "Get in: land on the plateau or cut the pylon line", "of": [{"id": "plateau", "k": "reach", "at": [72, 46], "r": 3}, {"id": "lake", "k": "kill", "tag": "pylons", "types": ["pylon"]}]},
			{"k": "kill", "tag": "yards", "types": ["barracks", "factory"], "label": "fortress yards"},
			{"k": "reach", "at": [74, 6], "r": 3, "who": "hero", "label": "mine tunnels"},
			{"k": "survive", "t": 120, "label": "Hold until the storm breaks", "zone": [56, 16],
			 "waves": {"first": 10, "every": 30, "n": 4, "from": [[78, 2], [78, 28]], "to": [56, 16],
				"list": [["rifle", 3, 1, 1], ["pyro", 2, 0.5, 1], ["scorpion", 1, 0.5, 2], ["brute", 0, 1, 3]]}},
			{"k": "flag", "tag": "believed", "label": "Ironpine is taken"}]},
		# ---- I-8 Emberhold: over the Cinder River, the terraces, the Rift Engine at the top; the ending
		{"title": "Emberhold", "tag": "End the war", "ep": "I-8", "seed": 2808, "diff": "hard", "credits": [11000, 9000],
		 "theatre": "Emberhold, the Pact capital · ashfall at dusk",
		 "brief": "Cross the Cinder River and build inside their ring of forts. They will not come out: break them terrace by terrace. At the top stands the Rift Engine. Kill it before it charges. Tonight the Skyfall Battery is yours.",
		 "obj": ["Cross the Cinder River", "Break the forts on the first terrace", "Destroy the Rift Engine before it fires", "The Iron Saint must survive", "New: Skyfall Battery"],
		 "heroes": ["harrow", "saint"],
		 "map": {"size": [80, 80], "theme": "ash", "dusk": true, "p0": [12, 72], "e0": [62, 12], "rock": 0.82,
			"rivers": [{"pts": [[0, 56], [20, 58], [40, 54], [60, 58], [80, 55]], "w": 1.8}], "gaps": [[16, 57, 2], [46, 55, 2]],
			"levels": [{"rect": [0, 0, 80, 40], "z": 1}, {"rect": [40, 0, 80, 22], "z": 2}], "ramps": [[20, 40, 2.6], [58, 40, 2.4], [50, 22, 2.4]],
			"ore": [[10, 66, 3.2], [30, 70, 3], [50, 68, 3], [14, 46, 3], [34, 46, 3], [70, 30, 3], [24, 14, 3]]},
		 "tech": _plus(t3, ["skyfall"]), "aiTech": ash_ai2, "aiBuild": false, "aiProd": true, "aiFirst": 9999,
		 "pbase": ["power", "power", "power", "refinery", "barracks", "factory", "comms", "repair"], "pheroes": ["harrow", "saint"],
		 "punits": [["tank", 4], ["lancer", 4], ["ranger", 2], ["jump", 3], ["medic", 2]], "keep": ["saint"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "power", "power", "refinery", "barracks", "factory", "flak", "pylon", "rift"],
		 "eunits": [["scorpion", 3], ["arcc", 2], ["pyro", 3], ["rifle", 4]],
		 "posts": [{"at": [10, 50], "b": ["turret", "turret"], "u": [["rifle", 3], ["lancer", 1]], "tag": "ring"},
			{"at": [30, 50], "b": ["turret", "flak"], "u": [["rifle", 3], ["pyro", 1]], "tag": "ring"},
			{"at": [64, 50], "b": ["turret", "turret"], "u": [["rifle", 3], ["scorpion", 1]], "tag": "ring"},
			{"at": [20, 34], "b": ["pylon", "turret", "power"], "u": [["rifle", 3], ["brute", 2]], "tag": "t1"},
			{"at": [36, 30], "b": ["turret", "turret", "flak"], "u": [["pyro", 3], ["scorpion", 1]], "tag": "t1"},
			{"at": [58, 34], "b": ["pylon", "turret", "power"], "u": [["rifle", 3], ["arcc", 1]], "tag": "t1"},
			{"at": [50, 18], "b": ["pylon", "turret", "turret"], "u": [["brute", 3], ["scorpion", 2]], "tag": "t2", "wake": "guard"}],
		 "triggers": [
			{"id": "across", "when": {"goal": 0}, "do": [{"line": "i_8_07"}, {"checkpoint": "The river"}]},
			{"id": "sky", "when": {"goal": 1}, "do": [{"line": "i_8_08"}, {"tech": ["skyfall", "tech"]}, {"checkpoint": "The terraces"}]},
			{"id": "terr", "when": {"after": ["sky", 6]}, "do": [{"line": "i_8_09"}]},
			{"id": "charge", "when": {"after": ["sky", 40]}, "do": [{"line": "i_8_10", "warn": true}, {"wake": "t2", "to": "hunt"}]},
			{"id": "dont", "when": {"after": ["charge", 5]}, "do": [{"line": "i_8_11"}]},
			{"id": "empty", "when": {"goal": 2}, "do": [{"line": "i_8_12"}]},
			{"id": "logs", "when": {"after": ["empty", 5]}, "do": [{"line": "i_8_13"}]},
			{"id": "over", "when": {"after": ["empty", 10]}, "do": [{"line": "i_8_14"}]},
			{"id": "peace", "when": {"after": ["empty", 15]}, "do": [{"line": "i_8_15"}]},
			{"id": "dig", "when": {"after": ["empty", 19]}, "do": [{"line": "i_8_16"}]},
			{"id": "listen", "when": {"after": ["empty", 24]}, "do": [{"line": "i_8_17"}]},
			{"id": "end", "when": {"after": ["empty", 30]}, "do": [{"flag": "dug"}]}],
		 "goals": [
			{"k": "reach", "at": [30, 46], "r": 4, "label": "north bank"},
			{"k": "kill", "tag": "t1", "types": ["turret", "pylon", "flak"], "label": "first terrace forts"},
			{"k": "kill", "types": ["rift"], "label": "Rift Engine"},
			{"k": "flag", "tag": "dug", "label": "The war is over"}]},
	]

# =====================================================================================
# Campaign III: The Hollow Song (Hollow Choir), during the Iron Tide war, against both armies
# =====================================================================================
static func choir() -> Array:
	var t2 := _plus(CHO_EARLY, ["mantis", "keener"])
	var t3 := _plus(t2, ["geode", "moth", "undertow"])
	var t4 := _plus(t3, ["carillon", "cantor", "chorus"])
	var van_ai := ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "buggy", "tank", "harv", "k9"]
	var van_ai2 := _plus(van_ai, ["flak", "repair", "arty", "comms", "ranger", "helipad", "skyhawk", "jump", "hornets", "spotter"])
	var ash_ai := ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "pyro", "raider", "scorpion", "harv", "comms"]
	var ash_ai2 := _plus(ash_ai, ["flak", "repair", "arty", "helipad", "wasp", "tech", "arcc", "pylon"])
	return [
		# ---- 1: no base, sappers break the Directorate's deep drills, then the Cantor slips away
		{"title": "First Song", "tag": "Stop the deep drills", "seed": 3101, "diff": "easy", "credits": [0, 0], "efac": "vanguard",
		 "theatre": "Redrock mines, under the Dust Flats · night",
		 "brief": "The Directorate's drills are boring down into the caves where the Choir sleeps. One of the old miners woke and started to sing, and the others woke with her. Cantor, take the first of them up to the surface, blow up both deep drills, then lead them back down the old shaft.",
		 "obj": ["Destroy the two Vanguard deep drills", "Lead the Cantor to the old shaft", "The Cantor must survive", "New: Burrow Sappers dig unseen, then blow up buildings"],
		 "heroes": ["cantor"],
		 "map": {"theme": "arid", "dusk": true, "p0": [8, 54], "e0": null, "rock": 0.8,
			"mesas": [[20, 24, 3.5], [36, 40, 4], [14, 38, 3], [40, 22, 3], [52, 32, 3]],
			"ore": [[30, 30, 2.8], [50, 14, 2.6], [22, 50, 2.4]], "roads": [[[8, 54], [22, 44], [30, 30], [48, 15]]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["cantor"], "punits": [["thrall", 12], ["sapper", 3]], "keep": ["cantor"],
		 "posts": [{"at": [22, 42], "u": [["rifle", 2]]},
			{"at": [30, 27], "b": ["refinery", "power"], "u": [["rifle", 3]], "tag": "drills"},
			{"at": [48, 13], "b": ["refinery", "power", "turret"], "u": [["rifle", 2], ["lancer", 1]], "tag": "drills"},
			{"at": [44, 40], "u": [["rifle", 2], ["buggy", 1]]}],
		 "events": [{"t": 300, "say": "Buggies are hunting the Cantor", "spawn": [{"at": [62, 4], "u": [["buggy", 2]], "go": "hero"}]}],
		 "goals": [
			{"k": "kill", "tag": "drills", "types": ["refinery"], "label": "deep drills",
			 "done": {"say": "The drills are silent. Back to the old shaft before they come looking!"}},
			{"k": "reach", "at": [56, 54], "r": 2.5, "who": "hero", "label": "old shaft",
			 "waves": {"first": 4, "every": 30, "n": 3, "from": [[62, 30], [40, 2]], "to": "hero",
				"list": [["rifle", 3, 1, 1], ["buggy", 1, 0, 2]]}}]},
		# ---- 2: first base, gardens race the Pact's raiders
		{"title": "Gardens of Glass", "tag": "Grow the first gardens", "seed": 3202, "diff": "easy", "credits": [3000, 1500], "efac": "ashen",
		 "theatre": "The Gloam hollow, green river country · morning",
		 "brief": "The Choir needs aurite to grow, and the Gloam hollow is full of it. We have no refineries and no harvesters: our Crystal Gardens drink the ore around them. Plant them on the ore fields and grow 12,000 aurite. Pact raiders have seen the glow and will come for the gardens.",
		 "obj": ["Grow 12,000 aurite within 13 minutes", "Keep your Command Yard standing", "New: base building, Crystal Gardens on ore, Burrows to build further out"],
		 "map": {"theme": "temperate", "p0": [10, 53], "e0": [53, 11], "rock": 0.74,
			"rivers": [{"pts": [[0, 30], [20, 32], [36, 26], [63, 30]], "w": 1.3}], "gaps": [[12, 31, 2], [30, 28, 2], [50, 29, 2]],
			"ore": [[16, 47, 3.2], [6, 42, 3], [24, 40, 3], [30, 52, 3], [8, 22, 3], [36, 36, 3.2], [44, 18, 3], [54, 40, 3]]},
		 "tech": CHO_EARLY, "aiTech": ash_ai, "aiBuild": false, "aiFirst": 420,
		 "pbase": [], "punits": [["thrall", 8]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "refinery", "barracks", "factory", "turret"], "eunits": [["rifle", 3], ["raider", 1]],
		 "events": [
			{"t": 150, "say": "Raider bikes are heading for your gardens", "spawn": [{"at": [62, 34], "u": [["raider", 2]], "go": "harv"}]},
			{"t": 330, "say": "Pact riflemen are coming for the gardens", "spawn": [{"at": [40, 2], "u": [["rifle", 4], ["raider", 1]], "go": "harv"}]},
			{"t": 540, "say": "Pyros and raiders in the hollow", "spawn": [{"at": [62, 50], "u": [["pyro", 2], ["raider", 2]], "go": "harv"}]}],
		 "goals": [{"k": "mine", "n": 12000, "t": 780, "label": "aurite grown"}]},
		# ---- 3: tunnels under a firebase
		{"title": "Under the Wall", "tag": "Tunnel past the firebase", "seed": 3303, "diff": "easy", "credits": [4500, 1500], "efac": "vanguard",
		 "theatre": "Kettle gorge, autumn foundry country · afternoon",
		 "brief": "A Vanguard firebase sits on the only road into our caves, behind the river and its guns. We do not need the road. Dig Burrows forward, and your army walks into one and comes out of the other. Then wipe the firebase out.",
		 "obj": ["Destroy every Vanguard unit and structure", "Keep your Command Yard standing", "New: War Factory, Skitters, Glass Mantises (they hunt tanks)"],
		 "map": {"theme": "autumn", "p0": [10, 52], "e0": [52, 12], "rock": 0.73,
			"rivers": [{"pts": [[0, 22], [18, 26], [32, 30], [46, 28], [63, 36]], "w": 1.8}], "gaps": [[40, 29, 2]],
			"ridges": [{"pts": [[30, 2], [32, 14], [38, 22]], "w": 1.8}],
			"ore": [[18, 46, 3.2], [7, 38, 3], [28, 42, 3], [44, 18, 3], [33, 10, 2.6], [56, 26, 2.6]]},
		 "tech": t2, "aiTech": ["power", "refinery", "barracks", "factory", "turret", "rifle", "lancer", "medic", "buggy", "harv"], "aiBuild": false, "aiFirst": 420,
		 "pbase": ["garden", "spire"], "punits": [["thrall", 8], ["keener", 2], ["skitter", 3]], "keep": ["hq"],
		 "ehq": "barracks", "ebase": ["power", "power", "refinery", "factory", "turret", "turret"], "eunits": [["rifle", 4], ["lancer", 1], ["buggy", 1]],
		 "posts": [{"at": [40, 32], "b": ["turret", "turret"], "u": [["rifle", 3]]}, {"at": [24, 22], "u": [["rifle", 3]]}],
		 "goals": [{"k": "destroy_all", "label": "Vanguard firebase"}]},
		# ---- 4: free the captured singers and bring them home
		{"title": "Chainsong", "tag": "Free the captured Choir", "seed": 3404, "diff": "normal", "credits": [0, 0], "efac": "ashen",
		 "theatre": "Ironpine quarries · first snow",
		 "brief": "The Pact has chained a whole hall of our singers at the Ironpine quarries and works them in the pits. They call them hollow men and want to learn how we grow aurite. Cantor, go in with a small band, free every one of them and bring at least five home to the cave mouth.",
		 "obj": ["Free the prisoners at the quarry (move a unit next to them)", "Bring 5 of them to the cave mouth (south-west)", "The Cantor must survive"],
		 "heroes": ["cantor", "vey"],
		 "map": {"theme": "snow", "p0": [7, 56], "e0": null, "rock": 0.74,
			"ridges": [{"pts": [[0, 34], [14, 36], [26, 30]], "w": 2.2}, {"pts": [[34, 46], [46, 40], [63, 44]], "w": 2.2}],
			"gaps": [[8, 35, 1.8], [56, 43, 1.8]], "lakes": [[32, 34, 3.5], [20, 12, 3], [54, 56, 3]],
			"ore": [[46, 10, 3], [52, 20, 2.6], [18, 50, 2.4]], "roads": [[[7, 56], [18, 44], [30, 26], [48, 14]]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "pheroes": ["cantor"], "punits": [["thrall", 8], ["skitter", 3], ["mantis", 2]], "keep": ["cantor"],
		 "posts": [{"at": [48, 15], "b": ["turret", "turret", "barracks", "power"], "u": [["pyro", 3], ["rifle", 4], ["raider", 1]]},
			{"at": [30, 26], "u": [["rifle", 3], ["lancer", 1]]}, {"at": [18, 42], "u": [["raider", 2]]}],
		 "captives": [{"at": [50, 10], "u": [["thrall", 6], ["sapper", 2]]}],
		 "goals": [
			{"k": "rescue", "label": "prisoners", "done": {"say": "They are free and singing! Kestrel Vey is riding after you. Run for the cave mouth!",
				"spawn": [{"at": [62, 2], "u": [["vey", 1], ["raider", 3]], "go": "vip"}]}},
			{"k": "escort", "at": [7, 56], "r": 3, "need": 5, "label": "cave mouth"}]},
		# ---- 5: hold the caves while the Pact tries to collapse them
		{"title": "The Hum Below", "tag": "Hold the caves", "seed": 3505, "diff": "normal", "credits": [6000, 0], "efac": "ashen",
		 "theatre": "The Cinder vents · ashfall",
		 "brief": "The Pact has decided we are a danger and wants to blast our cave mouths shut. Their columns are coming down the Cinder vents. The halls below need ten minutes to seal the deep doors. Hold the surface until then.",
		 "obj": ["Hold out for 10 minutes", "Keep your Command Yard standing", "New: Burrow Sappers, Glassmoths, Comms Array, Flak Nests"],
		 "map": {"theme": "ash", "p0": [32, 54], "e0": [32, 6], "rock": 0.74,
			"rivers": [{"pts": [[0, 30], [20, 32], [44, 28], [63, 32]], "w": 1.6}], "gaps": [[12, 31, 2.2], [32, 30, 2.2], [52, 30, 2.2]],
			"ore": [[20, 46, 3.4], [44, 46, 3.4], [32, 42, 2.8], [10, 52, 3], [54, 52, 3], [20, 16, 3], [44, 16, 3]]},
		 "tech": t3, "aiTech": [], "aiBuild": false, "aiProd": false,
		 "pbase": ["garden", "garden", "spire", "spire"], "punits": [["mantis", 3], ["thrall", 8], ["keener", 3], ["skitter", 2]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "refinery", "barracks", "factory", "helipad", "turret", "pylon"],
		 "goals": [{"k": "survive", "t": 600, "label": "Hold the caves",
			"waves": {"first": 50, "every": 58, "n": 10, "from": [[14, 4], [50, 4], [32, 2]],
				"list": [["rifle", 3, 1, 1], ["raider", 2, 0.5, 1], ["pyro", 1, 0.5, 2], ["scorpion", 0, 1, 3], ["wasp", 2, 0, 5], ["arty", 1, 0, 6], ["arcc", 1, 0, 8]]}}]},
		# ---- 6: wake the Deepmaw, then break the listening post
		{"title": "The Deepmaw", "tag": "Wake the old beast", "seed": 3606, "diff": "normal", "credits": [6500, 3000], "efac": "vanguard",
		 "theatre": "The Reedmarsh sinkholes · fog",
		 "brief": "Deep under the Reedmarsh sleeps the Deepmaw, the oldest thing in the caves. The Directorate has built a listening post right over its hollow, and Captain Ilse Harrow guards it. Cantor, sing the Deepmaw awake at its sinkhole, then turn it on the post and the base behind it.",
		 "obj": ["Bring the Cantor to the Deepmaw's sinkhole", "Then destroy the listening post (Comms Array) and the Vanguard Command Yard", "The Cantor must survive", "New hero: the Deepmaw"],
		 "heroes": ["cantor", "deepmaw", "harrow"],
		 "map": {"theme": "marsh", "p0": [8, 54], "e0": [55, 9], "rock": 0.78,
			"lakes": [[20, 22, 4], [30, 42, 4], [46, 32, 3.6], [13, 32, 3], [50, 50, 4], [36, 12, 3], [58, 28, 2.6]],
			"ore": [[16, 48, 3.2], [6, 40, 2.8], [28, 30, 3], [40, 22, 3], [48, 12, 2.8], [54, 40, 2.8]]},
		 "tech": t3, "aiTech": van_ai, "aiBuild": false, "aiFirst": 420,
		 "pbase": ["garden", "garden", "burrow", "spire"], "pheroes": ["cantor"], "punits": [["mantis", 3], ["thrall", 6], ["sapper", 2], ["keener", 2]], "keep": ["cantor"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "refinery", "barracks", "factory", "turret", "flak", "helipad"],
		 "eheroes": ["harrow"], "eunits": [["tank", 1], ["rifle", 3], ["ranger", 1]],
		 "posts": [{"at": [46, 22], "b": ["comms", "turret", "flak", "power"], "u": [["rifle", 3], ["ranger", 1], ["tank", 1]], "tag": "post"}, {"at": [34, 30], "u": [["rifle", 3], ["lancer", 1]]}],
		 "events": [{"t": 420, "say": "Vanguard tanks are probing your base", "spawn": [{"at": [62, 30], "u": [["tank", 2], ["rifle", 3]], "go": "base"}]}],
		 "goals": [
			{"k": "reach", "at": [28, 26], "r": 2.5, "who": "hero", "label": "Deepmaw's sinkhole",
			 "done": {"say": "The ground splits and the Deepmaw rises. It follows the song.", "spawn": [{"team": 0, "at": [28, 26], "u": [["deepmaw", 1]]}]}},
			{"k": "kill", "types": ["comms", "hq"], "label": "listening post and Command Yard"}]},
		# ---- 7: hunt the Iron Saint
		{"title": "Iron in the Garden", "tag": "Stop the Iron Saint", "seed": 3707, "diff": "normal", "credits": [7500, 5000], "efac": "vanguard",
		 "theatre": "The Glass Flats · high summer",
		 "brief": "Marshal Dace has heard of the singing caves. He has turned the Iron Saint south to burn our gardens on the Glass Flats, with a whole battle group behind it. Its armour laughs at shards, but not at the Deepmaw or the Mantises. Break the Iron Saint, then their forward Command Yard.",
		 "obj": ["Destroy the Iron Saint", "Then destroy the Vanguard Command Yard", "Keep your Command Yard standing", "New: Tech Lab, Geode Lobbers, Shard Spires, train the Cantor"],
		 "heroes": ["deepmaw", "saint"],
		 "map": {"theme": "arid", "p0": [10, 52], "e0": [52, 12], "rock": 0.8,
			"mesas": [[24, 26, 4], [38, 20, 3.5], [20, 40, 3.5], [40, 40, 4], [52, 30, 3]],
			"rivers": [{"pts": [[0, 34], [22, 34], [34, 30], [63, 22]], "w": 0.9}], "gaps": [[14, 34, 1.5], [30, 31, 1.5], [48, 26, 1.5]],
			"ore": [[18, 46, 3.2], [8, 38, 3], [30, 48, 3], [36, 14, 3], [46, 24, 3], [54, 34, 2.6]]},
		 "tech": t4, "aiTech": van_ai2, "aiFirst": 260,
		 "pbase": ["garden", "garden", "burrow", "spire"], "pheroes": ["deepmaw"], "punits": [["mantis", 4], ["thrall", 8], ["keener", 3]], "keep": ["hq"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "refinery", "barracks", "factory", "repair", "turret", "turret", "flak", "bastion"],
		 "eheroes": ["saint"], "eunits": [["tank", 3], ["rifle", 4], ["ranger", 2]],
		 "events": [{"t": 240, "say": "The Iron Saint is rolling for your gardens!", "attack": "hero"}],
		 "goals": [
			{"k": "kill", "types": ["saint"], "label": "Iron Saint",
			 "done": {"say": "The Iron Saint is down in the glass! Now break their Command Yard."}},
			{"k": "kill", "types": ["hq"], "label": "Vanguard Command Yard"}]},
		# ---- 8: finale against the Pact's Rift Engine
		{"title": "The Last Chorus", "tag": "Silence the Rift Engine", "seed": 3808, "diff": "hard", "credits": [10000, 6000], "swCh": 80.0, "efac": "ashen",
		 "theatre": "The Emberhold rift · ashfall at dusk",
		 "brief": "Every shot of the Pact's Rift Engine cracks the caves below, and Kestrel Vey guards it. The Choir sings as one now. Cantor, raise a Chorus Well, break the Rift Engine and the Pact's Command Yard, and the deep will be quiet again.",
		 "obj": ["Destroy the Rift Engine and the Pact Command Yard", "The Rift Engine strikes your biggest cluster of buildings when charged", "The Cantor must survive", "New: Chorus Well"],
		 "heroes": ["cantor", "deepmaw", "vey"],
		 "map": {"theme": "ash", "dusk": true, "p0": [10, 54], "e0": [52, 12], "rock": 0.72,
			"rivers": [{"pts": [[0, 28], [18, 32], [30, 26], [40, 38], [63, 42]], "w": 1.6}], "gaps": [[10, 30, 2], [30, 27, 2], [52, 40, 2]],
			"ridges": [{"pts": [[38, 4], [40, 18], [48, 26]], "w": 1.8}], "gaps2": [[40, 12, 1.8]],
			"ore": [[18, 46, 3.4], [8, 38, 3], [28, 48, 3], [26, 14, 3], [46, 32, 3], [56, 26, 2.8], [20, 56, 2.8]]},
		 "tech": null, "aiTech": null, "aiFirst": 230,
		 "pbase": ["garden", "garden", "garden", "burrow", "spire", "spire"], "pheroes": ["cantor", "deepmaw"],
		 "punits": [["mantis", 4], ["geode", 1], ["thrall", 8], ["keener", 3]], "keep": ["cantor"],
		 "ehq": "hq", "ebase": ["power", "power", "power", "power", "refinery", "refinery", "barracks", "factory", "comms", "helipad", "tech", "flak", "flak", "pylon", "pylon", "turret", "rift"],
		 "eheroes": ["vey"], "eunits": [["scorpion", 3], ["arcc", 2], ["pyro", 3], ["wasp", 2], ["rifle", 4]],
		 "goals": [{"k": "kill", "types": ["rift", "hq"], "label": "Rift Engine and Command Yard"}]},
	]

# =====================================================================================
# Test missions (not in any campaign): engine features shown and tested on their own.
# =====================================================================================
## "terrain": a 96 x 48 map with raised ground (a plateau with a terrace on top, ramps), a closed east region and a
## patch that drops cliffs across the pass ("fall"). Used by AF_MODE=terrain and map_tests() in tests/sim_test.gd.
static func labs() -> Dictionary:
	return {
		"terrain": {"title": "Terrain lab", "tag": "Map size, regions, levels", "seed": 9101, "diff": "easy", "credits": [3000, 0],
		 "map": {"size": [96, 48], "theme": "snow", "p0": [8, 24], "e0": null, "rock": 0.8,
			"ridges": [{"pts": [[30, 0], [34, 18]], "w": 2.2}, {"pts": [[34, 30], [30, 47]], "w": 2.2}],
			"lakes": [[18, 8, 4], [20, 40, 3.5]], "roads": [[[8, 24], [24, 24], [44, 24], [62, 26]]],
			"levels": [{"rect": [60, 6, 92, 42], "z": 1}, {"c": [78, 24, 8], "z": 1}],
			"ramps": [[61, 26, 3], [71, 24, 2.5]],
			"ore": [[14, 30, 3], [48, 12, 3], [84, 14, 3]],
			"regions": [{"id": "east", "rect": [56, 0, 96, 48]}]},
		 "fall": {"ridges": [{"pts": [[34, 17], [34, 31]], "w": 1.6}]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "punits": [["rifle", 4], ["tank", 2]],
		 "posts": [{"at": [80, 24], "u": [["rifle", 3]]}],
		 "goals": [{"k": "reach", "at": [50, 24], "r": 2.5, "label": "the pass"}]},
		## "script": triggers, a sleeping camp woken in steps, a patrol, a checkpoint at the act break, an "any" goal.
		"script": {"title": "Script lab", "tag": "Triggers and checkpoints", "seed": 9102, "diff": "easy", "credits": [3000, 0],
		 "map": {"size": [80, 48], "theme": "temperate", "p0": [8, 24], "e0": null, "rock": 0.85,
			"regions": [{"id": "east", "rect": [56, 0, 80, 48]}], "ore": [[14, 30, 3]]},
		 "phq": false, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "ehq": "",
		 "punits": [["rifle", 4], ["tank", 2]],
		 "posts": [{"at": [44, 24], "u": [["rifle", 3]], "tag": "camp", "wake": "asleep"},
			{"at": [30, 12], "u": [["rifle", 2]], "tag": "watch", "patrol": [[30, 12], [30, 36]]},
			{"at": [66, 24], "u": [["rifle", 2]], "tag": "east"}],
		 "triggers": [
			{"id": "gate", "when": {"enter": [20, 24, 3]}, "do": [{"say": "Through the gate. The east is open.", "who": "harrow"}, {"unlock": "east"}, {"checkpoint": "The east"}]},
			{"id": "alarm", "when": {"after": ["gate", 2]}, "do": [{"wake": "camp", "to": "hunt"}]},
			{"id": "clear", "when": {"all": [{"dead": "camp"}, {"after": ["alarm", 0]}]}, "do": [{"flag": "clear"}]}],
		 "goals": [
			{"k": "any", "label": "Reach the pass or break the camp", "of": [{"id": "pass", "k": "reach", "at": [50, 24], "r": 2.5}, {"id": "camp", "k": "kill", "tag": "camp"}]},
			{"k": "flag", "tag": "clear", "label": "Clear the camp"}]},
	}
