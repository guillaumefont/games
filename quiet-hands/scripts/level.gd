class_name Level
extends RefCounted
## Level 1, "Operation Lighthouse Lamp": a rocky headland at night, 60 x 38 m of land.
## All positions are in metres, x to the east, y to the SOUTH (Godot's 2D axes), so north is up
## on screen. Pure data: Sim reads it, View draws it. See AGENTS.md for the layout.

const SIZE := Vector2(60, 38)

## Where people can stand (the land and the jetty). Everything else is sea.
const WALKABLE := [Rect2(0, 0, 60, 38), Rect2(53.8, 37, 2.4, 5.6)]

## Squad start: the shingle cove in the south-west, by the rowboat.
const ROWBOAT := Vector2(3.2, 37.6)
const STARTS := [Vector2(5.0, 35.0), Vector2(6.6, 36.0), Vector2(3.8, 35.8)]   # Wren, Keeper, Fuse

## Exit: the fishing boat at the end of the old jetty.
const BOAT := Vector2(57.4, 41.6)
const BOARD_POINT := Vector2(55.0, 41.8)
const BOARD_RADIUS := 1.8

const MAST := Vector2(31, 7)
const MAST_RADIUS := 1.8          # the raised platform
const SIREN := Vector2(26.2, 18.4)
const TRUCK_STOP := Vector2(33, 28.5)
const LIGHTHOUSE_STAIR := Vector2(56, 14.3)
const PERCH := Vector2(56, 12)
const GENERATOR_SPOT := Vector2(19.7, 8.5)   # where the cables are cut and repaired
const OFFICER_DOOR := Vector2(28, 19.3)

## Obstacles: [kind, Rect2]. Kinds:
##   building  blocks moving and seeing
##   rock      blocks moving (boulders, sandbags, crates)
##   lowwall   blocks the squad (Wren vaults it); guards step over; does not block sight
##   hedge     blocks the squad except Wren (squeezes through, slowly); cover; guards walk round
## Fences are separate (FENCES) because they can be cut.
const OBSTACLES := [
	["building", Rect2(25, 20, 10, 5)],          # farmhouse barracks
	["building", Rect2(16, 7, 3, 3)],            # generator hut
	["building", Rect2(54.6, 10.6, 2.8, 2.8)],   # old lighthouse
	["rock", Rect2(38.4, 23.4, 1.4, 1.4)],       # crates by the barracks
	["rock", Rect2(44.4, 23.2, 0.6, 3.4)],       # machine-gun nest sandbags (west)
	["rock", Rect2(44.4, 22.8, 3.4, 0.6)],       # (north)
	["rock", Rect2(47.4, 22.8, 0.6, 2.6)],       # (east)
	["rock", Rect2(14, 34.6, 1.6, 1.2)],         # shore boulders
	["rock", Rect2(23, 35.6, 2.0, 1.2)],
	["rock", Rect2(36, 34.8, 1.4, 1.4)],
	["rock", Rect2(49.5, 35.4, 1.6, 1.0)],
	["rock", Rect2(10.5, 3.0, 2.0, 1.6)],        # boulders near the cliff top
	["lowwall", Rect2(0.0, 25.0, 8.2, 0.5)],     # cliff path walls
	["lowwall", Rect2(0.0, 15.5, 8.2, 0.5)],
	["hedge", Rect2(8.4, 9.0, 0.9, 5.5)],        # hedges east of the cliff path
	["hedge", Rect2(8.4, 17.5, 0.9, 6.0)],
	["hedge", Rect2(8.4, 27.0, 0.9, 5.0)],
	["hedge", Rect2(20.4, 3.0, 0.8, 3.5)],       # by the back fence
]

## The mast compound's wire fence: [x0, y0, x1, y1] straight runs, cut into segments the sapper
## can open one at a time. The gate is the gap on the south side.
const FENCE_RUNS := [
	[22, 2, 40, 2],      # north
	[22, 2, 22, 14],     # west (back fence)
	[40, 2, 40, 14],     # east
	[22, 14, 30, 14],    # south, west of the gate
	[32.6, 14, 40, 14],  # south, east of the gate
]
const FENCE_SEG := 1.5
const GATE := Vector2(31.3, 14)

## Cover: tall grass, shore rocks, hedges, bushes. A SNEAKING squad member here is invisible to
## far sight (beyond 7 m).
const GRASS := [Rect2(10, 23, 10, 9), Rect2(12, 15.5, 6, 5), Rect2(41, 26, 5, 6)]
const SHORE_ROCKS := [Rect2(10, 34.2, 43, 3.8), Rect2(0, 33.6, 10, 4.4)]   # the shore, the cove
## Bushes: cover, and a body dropped in one is hidden for good.
const BUSHES := [Vector2(34.6, 16.6), Vector2(20.6, 13.2), Vector2(9.8, 35.0), Vector2(51.5, 27.0), Vector2(23.5, 28.6)]
const BUSH_RADIUS := 1.1

## Lamps: [position, radius]; powered by the generator.
const LAMPS := [[Vector2(29.4, 14.7), 4.5], [Vector2(30.6, 18.2), 5.0]]

## The small minefield in the east meadow.
const MINES := [Vector2(43, 12), Vector2(45.5, 14.2), Vector2(48, 11.5), Vector2(44, 17), Vector2(47.6, 16.6)]

## Guards. Sentries hold a post and turn on a beat ([heading, seconds] pairs). Patrollers walk
## a loop of [point, wait, facing-while-waiting]; speed in m/s. Headings are unit vectors.
static func guards() -> Array:
	var S := Vector2(0, 1)
	var N := Vector2(0, -1)
	var E := Vector2(1, 0)
	var W := Vector2(-1, 0)
	# the courtyard pair: opposite directions round the barracks, meeting at the lamppost
	var meet := Vector2(30, 18.8)
	var loop := [meet, Vector2(36, 18.8), Vector2(36, 26), Vector2(24, 26), Vector2(24, 18.8)]
	var g4 := []
	var g5 := []
	for p in loop:
		g4.append([p, 0.0, Vector2.ZERO])
	g5.append([meet, 0.0, Vector2.ZERO])
	for i in range(loop.size() - 1, 0, -1):
		g5.append([loop[i], 0.0, Vector2.ZERO])
	g4[0] = [meet, 2.0, N]
	g5[0] = [meet, 2.0, N]
	var pair_speed := _loop_len(loop) / 22.0   # 24 s round, 2 s at the lamppost
	return [
		{"id": "G1", "name": "cliff walker", "kind": "patrol", "speed": 1.25,
			"route": [[Vector2(5, 23.5), 2.0, W], [Vector2(5, 9), 6.0, N]]},
		{"id": "G2", "name": "gate sentry", "kind": "sentry", "post": Vector2(31.3, 15.3),
			"beat": [[S, 10.0], [E, 3.0]]},
		{"id": "G3", "name": "mast sentry", "kind": "sentry", "post": Vector2(31.3, 9.3),
			"beat": [[S, 1000.0]]},
		{"id": "G4", "name": "courtyard pair", "kind": "patrol", "speed": pair_speed, "route": g4, "partner": 4},
		{"id": "G5", "name": "courtyard pair", "kind": "patrol", "speed": pair_speed, "route": g5, "partner": 3},
		{"id": "G6", "name": "gunner", "kind": "sentry", "post": Vector2(46, 24.8),
			"beat": [[Vector2(0.55, 0.83).normalized(), 8.0], [Vector2(-0.25, -0.97).normalized(), 8.0]]},
		{"id": "G7", "name": "officer", "kind": "officer", "speed": 1.2,
			"route": [[OFFICER_DOOR, 10.0, S], [Vector2(28.6, 16.2), 6.0, N], [Vector2(20.6, 10.8), 8.0, W]]},
	]


## Posts for the 4 reinforcements the truck brings after the siren.
const REINFORCEMENT_POSTS := [Vector2(31, 16.5), Vector2(42, 21), Vector2(47, 33), Vector2(12, 12)]

## Guard navigation: corner points around everything guards can't cross.
const NAV := [
	Vector2(21.2, 1.2), Vector2(21.2, 14.8), Vector2(40.8, 14.8), Vector2(40.8, 1.2),
	Vector2(31.3, 12.5), Vector2(31.3, 15.6),
	Vector2(24, 19), Vector2(36, 19), Vector2(36, 26), Vector2(24, 26),
	Vector2(15.2, 6.2), Vector2(19.8, 6.2), Vector2(19.8, 10.8), Vector2(15.2, 10.8),
	Vector2(53.8, 9.8), Vector2(58.2, 9.8), Vector2(53.8, 14.2), Vector2(58.2, 14.2),
	Vector2(43.6, 22.2), Vector2(48.6, 22.2), Vector2(43.6, 27.0), Vector2(48.6, 27.0),
	Vector2(39.8, 22.8), Vector2(40.2, 25.4),
	Vector2(7.6, 8.6), Vector2(10, 33), Vector2(10, 14.8), Vector2(10, 24.0), Vector2(5, 9), Vector2(5, 23.5), Vector2(7.8, 26.2),
	Vector2(33, 28.5), Vector2(47, 33), Vector2(55, 36.5),
]


static func _loop_len(pts: Array) -> float:
	var l := 0.0
	for i in pts.size():
		l += (pts[i] as Vector2).distance_to(pts[(i + 1) % pts.size()])
	return l


## The fence as segments: [Rect2 (thin), centre]. Index = segment id.
static func fence_segments() -> Array:
	var out := []
	for r in FENCE_RUNS:
		var a := Vector2(r[0], r[1])
		var b := Vector2(r[2], r[3])
		var n := maxi(1, int(ceil(a.distance_to(b) / FENCE_SEG)))
		for i in n:
			var p := a.lerp(b, float(i) / n)
			var q := a.lerp(b, float(i + 1) / n)
			var rect := Rect2(p, Vector2.ZERO).expand(q).grow(0.12)
			out.append([rect, (p + q) / 2.0])
	return out
