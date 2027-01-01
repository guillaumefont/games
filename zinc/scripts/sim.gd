class_name Sim
extends RefCounted
## The whole machine without nodes: ball physics on the playfield plane and the game rules.
## Stepped at 60 Hz by the scene (and by the tests), each step split into SUB physics substeps.
## Deterministic: same inputs, same game (the match number comes from a seeded generator).

const HZ := 60
## Time on the table runs at this pace (Guillaume, 2026-12-09: "too fast, impossible to play").
## Every speed, kick and the gravity keep their tuning; the ball just moves slower, about like a
## real table seen at arm's length: a fall from the top to the flippers takes ~1.5 s.
const SPEED := 0.55
const SUB := 8
const G := 320.0               # cm/s² down the table: heavier than real so the ball drops with weight (Guillaume: "a bit of heft")
const ROLL := 5.0              # rolling resistance, cm/s²
const WALL_DEAD := 0.75         # walls and guides keep only 75% of their bounce: a steel ball thuds
const MAX_SPEED := 620.0
const FLIP_UP_SPEED := 48.0    # rad/s
const FLIP_DOWN_SPEED := 20.0
const FLIP_E := 0.42
const FLIP_E_REST := 0.05      # a resting flipper soaks the ball up: it lands and stays
const BUMPER_KICK := 275.0
const TURN_MAX := 2.5        # table seconds a ball may take round the small loop
const LAP_TIME := 6.0        # seconds to shoot the next lap in a row
const LAPS_MAX := 5
# a ramp drops the ball onto its inlane and keeps half its speed, like a real ramp exit's drop
# (Guillaume, 2026-12-09: "5 to 9 and 6 to 9 is still too fast"; ramp returns arrived at 1.4 m/s)
## A ball on a ramp only meets that ramp's side walls near where it is along it: a ramp can pass
## over its own run (an S back over its climb) on the same layer.
const RAMP_WALL_NEAR := 14.0
const RAMP_EXIT_KEEP := 0.5
const RING_DROP_V := 18.0      # a ball dropping through a wire's end ring leaves it this slow
const LOCK_LIFT := 0.5          # a stored ball rises to the tube's top this long before it leaves
const LOCK_FEED_V := 40.0       # its push onto the feed rail
const BRANCH_V := 90.0         # the push a block's switch gives a ball onto its rail (board 3)
# board 3's switch (Guillaume, 2026-12-20: "an explicit way of showing how the ball chooses"): the
# ball rolls into the tower, the lift raises it to the rails' height, and the wheel turning on top
# sends it left or right depending on where its arms are when the ball arrives
const DISC_TURN := 0.35        # s for the record to stop and get going the other way
const WHEEL_W := 2.6           # the wheel's turn, rad/s
const LIFT_ROLL := 0.3         # s from the ramp's end into the tower
const LIFT_RISE := 0.7         # s up the lift
const LIFT_OUT := 0.25         # s pushed across the wheel to its rail
const SLING_KICK := 230.0
const SLING_MIN := 28.0
const PLUNGE_MIN := 190.0
const PLUNGE_MAX := 470.0
const AUTO_PLUNGE := 300.0
const NUDGE := 38.0
const CELL := 4.0

const BALLS_PER_GAME := 3
const BALL_SAVE := 10.0
const MB_BALL_SAVE := 15.0
const ORDER_TIME := 30.0
const COMBO_TIME := 4.0

## The café's orders, started at the till (saucer). "goal" counts that order's switch.
const ORDERS := [
	{"name": "UN EXPRESS", "hint": "POP BUMPERS", "what": "bumper", "goal": 15, "award": 75000},
	{"name": "UN CROISSANT", "hint": "DROP TARGETS", "what": "drop", "goal": 6, "award": 100000},
	{"name": "UN CREME", "hint": "SHOOT THE RAMP", "what": "ramp", "goal": 3, "award": 150000},
	{"name": "L'ADDITION", "hint": "SPIN THE SPINNER", "what": "spin", "goal": 40, "award": 125000},
]

const SCORES := {
	"bumper": 1000, "sling": 110, "lane": 500, "lane_lit": 5000, "spin": 100, "standup": 1500,
	"drop": 2500, "bank": 25000, "ramp": 10000, "orbit": 5000, "inlane": 500, "outlane": 5000,
	"scoop": 5000, "skill": 50000, "jackpot": 100000, "burst": 100000, "blast": 50000, "cellar": 150000, "stage": 75000, "loop": 15000, "disc": 1000, "cuplane": 5000, "tournee": 500000,
	"deck": 20000, "bottle": 3000, "palm": 1000, "nuts": 15000, "pin": 1000, "strike": 50000, "sail": 500, "gale": 50000, "duck": 5000, "ducks": 50000, "plate": 3000, "meal": 50000, "web": 5000, "webs": 50000, "flock": 50000, "bat": 2000, "lives": 50000, "puff": 1000, "croak": 50000, "ant": 5000, "picnic": 10000, "cuckoo": 10000, "noon": 50000, "splash": 3000, "podium": 50000, "pouch": 5000, "leaps": 50000, "gulp": 5000, "jonas": 50000, "log": 3000, "flood": 25000, "ride": 20000, "lodge": 500, "monkey": 1000, "banana": 5000, "feast": 50000, "mole": 5000, "moles": 50000, "hole": 3000, "holes": 50000, "captive": 1000, "bell": 50000, "champagne": 50000, "deckloop": 25000, "door": 250000,
}
## La caisse bursts every few visits in a ball and opens the secret door for a while.
const CAISSE_BURST_EVERY := 3
const DOOR_TIME := 20.0


class Ball:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var state := "play"        # play, held (saucer), door (in the trapdoor), locked (stored in a ball lock), gone
	var z := 0.0               # height above the playfield (ramp, saucer)
	var layer := 0             # 0 the playfield, n on ramp n-1
	var ramp_i := 0            # where on the ramp's centre line the ball was last
	var ramp_d := 0.0          # distance along the ramp
	var ramp_back := false     # came onto a two-way ramp from its far end
	var hold := 0.0
	var lz := 0.0              # a stored ball's place in an upright lock tube, as a height (it glides there)
	var ls := 0.0              # where along the tube it is now (lz is where it's going)
	var in_tube := false       # stored in an upright lock tube
	var hole := -1             # held in this hole of the floor (spec.holes), not in the scoop
	var auto := 0.0            # >0: auto-plunge after this delay
	var still := 0.0           # seconds without moving (ball search)
	var id := 0
	var turn := -1             # the small loop's end it last went up through (-1: none), and when
	var turn_t := 0.0
	var lift_r := -1           # in board 3's lift: the ramp whose switch it came through
	var lift_t := 0.0
	var lift_k := -1           # the rail the wheel sent it to
	var lift_from := Vector2.ZERO
	var lift_z := 0.0
	var above := false         # on the second table, until it falls into the gap in the arch
	var waits := ""            # state "wait": for the other balls, "up" (at a ramp's end above) or "down" (in the gap of the arch)


class Flipper:
	var pivot: Vector2
	var right: bool
	var a := deg_to_rad(Table.FLIP_REST)   # angle in the left flipper's frame
	var rest := deg_to_rad(Table.FLIP_REST)
	var up := deg_to_rad(Table.FLIP_UP)
	var w := 0.0
	var held := false
	var len := Table.FLIP_LEN
	var speed := FLIP_UP_SPEED    # rad/s going up (a short upper flipper may swing faster)
	var layer := 0             # Table.DECK for the mezzanine's flippers

	func angle() -> float:
		return PI - a if right else a

	func tip() -> Vector2:
		var ang := angle()
		return pivot + Vector2(cos(ang), sin(ang)) * len

	## Angular velocity of the real angle (the right flipper turns the other way).
	func omega() -> float:
		return -w if right else w


var table := Table.new()
var balls: Array[Ball] = []
var flippers: Array[Flipper] = []
var grid := {}                 # Vector2i -> [seg indices, circle indices]
var events: Array = []         # [kind, id, value] raised during the last step
var t := 0.0
var frame := 0
var rng := RandomNumberGenerator.new()
var _next_ball_id := 0
var _cool := {}                # "bumper0" -> time until it can fire again
var _pull := 0.0               # last plunger pull while held
var _prev_left := false
var _prev_right := false

# Game state.
var state := "attract"         # attract, play, bonus, over
var score := 0
var ball_no := 0
var extra_balls := 0
var mult := 1
var lanes := [false, false, false, false]
var lane_n := 4                  # how many top lanes this board has (ENSEMBLE: 3)
var drops := [false, false, false]
var line_used := false       # the scoop behind a guarded lane took a ball: its targets come back up
var standups := [false, false, false]
var bottles := []              # the mezzanine's bottles hit this round
var kickback := true
var kickback_r := false       # a second kickback in the right outlane (Board spec "kickbacks": 2)
var has_kick_r := false
var skill_sensor := false            # the board's skill shot is a rollover switch (kind "skillshot"), not a top lane
var kick_v := Table.KICKBACK_V
var lock_lit := false
var locks := 0
var multiball := false
var jackpot := 0
var jackpots := 0
var caisse := 0                # visits to la caisse this ball
var stage := 1                # multi-stage boards: the stage the board is in (1-based)
var stage_hits := 0
var _stage_wait := false       # a part that must come back is over a ball: wait
var toggle_b: Array = []       # per diverter flap: true when at its "b" angle
var _toggle_wait: Array = []
var crates_up := true         # a generated board's crate stack walls in the saucer
var crate_hits := 0
var crate_rebuild := 0.0      # >0: the crates stack up again after this
var door_t := 0.0             # the secret door is open while > 0
var extra_ball_lit := false
var order := -1                # running order, -1 none
var order_next := 0
var order_t := 0.0
var order_count := 0
var orders_done := [false, false, false, false]
var orders_total := 0
var ball_save := 0.0
var ball_save_armed := false   # starts counting at the first plunge
var skill_lane := -1
var tilt_meter := 0.0
var warnings := 0
var tilted := false
var combo_t := 0.0
var combo := 0
var laps := 0                       # laps of the small loop in a row (VÉLODROME), and the time left for the next
var lap_t := 0.0
var bonus_t := 0.0
var bonus_value := 0
var match_no := -1
var matched := false
var stats := {}                # per-ball counts for the bonus, and whole-game counts for tests
var game_stats := {}
var spinner_spin := 0.0        # spinner angular speed, for drawing
var disc_a := 0.0              # the record's angle and speed (rad/s; it eases to disc_to)
var disc_w := 0.0
var disc_to := 0.0
var wheel_a := 0.0             # board 3's switch wheel, its angle (it never stops)
var bumper_flash := [0.0, 0.0, 0.0]
var pins: Array = []           # bowling pins hit so far (spec.pins), kept from ball to ball
var pin_flash: Array = []
var holes: Array = []          # holes in the floor (spec.holes) a ball has been in, kept from ball to ball
const HOLE_R := 1.5
const HOLE_CATCH := 0.9        # how near its middle, and how slow, a ball must be to drop in
const HOLE_SPEED := 120.0
const HOLE_SPREAD := 0.12
var sling_run := 0             # sling kicks in a row with nothing hit but walls and posts between them
var zip_time := 0.0            # how long a finished row keeps the flippers zipped together (spec.zip), 0 for never
var zip_t := 0.0               # seconds left of it
var zip_shut := 0.0            # how far shut they are, 0 to 1
var _zip_home := [Vector2.ZERO, Vector2.ZERO]
var belt := false              # an oval counter with plates going round on it (spec.belt)
var belt_a := Vector2.ZERO
var belt_b := Vector2.ZERO
var belt_r := 4.0
var belt_len := 1.0            # once round its edge
var belt_s := 0.0              # how far the belt has gone round, cm
var belt_v := 1.0              # cm/s
var plates: Array[bool] = []   # which places on the belt have a plate
var plate_n := 0               # plates taken towards the next bonus
var web := false               # a web that slows balls and holds a slow one (spec.web)
var web_c := Vector2.ZERO
var web_r := 6.0
var web_ball: Ball = null      # the one it holds
var web_p := Vector2.ZERO      # where
var web_t := 0.0               # since when
var web_free := {}             # ball id -> seconds it can't be caught again
var web_n := 0                 # catches towards the next bonus
var sheep := []                # bumpers that walk (spec.sheep): {p, from, to (spots), t (0 to 1 on its way), rest (seconds)}
var sheep_at := PackedVector2Array()
var sheep_n := 0
var cat := false               # a cat before the scoop (spec.cat)
var cat_at := Vector2.ZERO
var cat_r := 3.0
var cat_nap := 0.0             # seconds it still sleeps
var cat_n := 0                 # balls batted away since the last bonus
var cat_side := 1.0            # the paw it used last
var puff := false              # a bumper that swells (spec.puff)
var puff_at := Vector2.ZERO
var puff_lo := 2.0
var puff_hi := 4.0
var puff_n := 0                # hits since it was last empty
var puff_r := 2.0              # how big it is now
var puff_t := 0.0              # seconds until it loses a little air
var puff_wait := 0.0           # seconds it still croaks
var ants := false              # an ant carries the picnic away piece by piece (spec.ants)
var ant_way := PackedVector2Array()
var ant_len := 0.0
var ant_s := 0.0               # how far along its way
var ant_go := 0                # 0 none about, 1 walks with its load, 2 runs on without it
var ant_wait := 3.0
var ant_dir := Vector2.DOWN
var ant_n := 0                 # ants stopped since the last fresh picnic
var food := 5                  # what is left of it
var clock := false             # a clock every hit moves on, with a cuckoo (spec.clock)
var clock_min := 540           # the time it shows, in minutes: a game starts at nine
var bird_in := Vector2.ZERO
var bird_at := Vector2.ZERO
var bird := 0.0                # how far the cuckoo is out, 0 to 1
var bird_time := 0.0           # it stays out for so long
var bird_flash := 0.0
var dive := false              # a diving board (spec.dive)
var dive_at := Vector2.ZERO
var dive_tip := Vector2.ZERO
var dive_u := Vector2.UP
var dive_ball: Ball = null     # on the board or in the air (its state is "air")
var dive_v := 0.0              # how fast it came
var dive_to := Vector2.ZERO    # where it comes down; the tip itself when it was too slow to jump
var dive_t := 0.0              # 0 to 1 up the board, 1 to 2 through the air
var dive_ring := -1            # the ring it will reach
var dive_marks := 0
var dive_flash := 0.0          # after a splash
var roo := false               # a kangaroo that carries a ball up to the top lanes (spec.roo)
var roo_way := PackedVector3Array()   # where it stands and where it lands (x, y, height of the ground)
var roo_ball: Ball = null      # in its pouch, then in the air
var roo_t := 0.0               # leaps done since the start; counts back down on the way home
var roo_go := 0                # 0 stands at home, 1 on its way up, 2 tosses the ball, 3 on its way home
var roo_lane := Vector2.ZERO   # where the ball will come down
var roo_toss := 0.0
var roo_n := 0
var whale := false             # a whale that swallows balls and blows them out (spec.whale)
var whale_mouth := Vector2.ZERO
var whale_hole := Vector2.ZERO
var whale_kick := Vector2.ZERO
var whale_ball: Ball = null    # in its belly
var whale_t := 0.0             # for so long; after the throw, how long the spout still shows (negative)
var whale_n := 0
var dam := false               # a dam of logs and the stream below it (spec.dam)
var dam_a := Vector2.ZERO
var dam_b := Vector2.ZERO
var lodge := Vector2.ZERO
var logs := 3                  # still standing
var flow := 0.0                # seconds the water still runs
var stream := PackedVector2Array()
var stream_w := 3.0
var riders := {}               # ball id -> where along the stream (0 to 1) the water took it
var vine := false              # a monkey swinging on a vine (spec.vine)
var vine_at := Vector2.ZERO
var vine_len := 10.0
var monkey_p := Vector2.ZERO
var monkey_v := Vector2.ZERO
var bananas := [BUNCH, BUNCH]  # left on each side
var _monkey_back := true       # it has come back through the middle since its last banana
var moles: Array[Vector2] = []  # targets that take turns to come up (spec.moles)
var mole := -1                 # the one that is up, or -1 between two
var mole_t := 1.5              # seconds until it goes down, or until the next comes up
var mole_h := 0.0              # how far up it is, 0 to 1 (for the eye: it is solid from the start)
var mole_last := -1            # the last one that was up
var mole_n := 0                # hits towards the next bonus
var mole_hit := false          # the last one went down because it was hit
var duck := false              # a target gliding to and fro (spec.duck), and its hits towards the next bonus
var duck_p := Vector2.ZERO
var duck_v := Vector2.ZERO
var duck_n := 0
var duck_flash := 0.0
var _duck_a := Vector2.ZERO
var _duck_b := Vector2.ZERO
var _duck_w := 1.0
var _duck_t := 0.0
const DUCK_R := 1.7
const DUCKS := 10              # so many hits pay the bonus
var mill := false              # four sails turning freely (spec.mill): their angle and speed (rad/s), as the ball feels it
var mill_c := Vector2.ZERO
var mill_r := 4.2
var mill_a := 0.0
var mill_w := 0.0
var mill_n := 0                # quarter turns a ball gave them, towards the next bonus
var _mill_wind := 0.8
var _mill_turn := 0.0
const MILL_I := 55.0           # their inertia against a ball's (cm2)
const MILL_DRAG := 0.55        # how fast they fall back to the wind's speed, 1/s
const MILL_MAX := 16.0
const SAIL_R := 0.35
const SLING_LOOP := 12         # after so many a ball may be going round for ever (LE JEAN): the kicks start to vary
const ZIP_SHIFT := 1.2         # cm each flipper moves towards the other: 0.8 cm is left between them
const ZIP_MOVE := 0.25         # seconds to shut or open
const PLATE_REACH := 1.9        # a plate this far along the edge from the hit is taken
const MEAL := 8                # so many plates pay the bonus
const WEB_DRAG := 9.0          # how much a ball slows per second in the web
const WEB_CATCH := 70.0        # a ball slower than this sticks
const WEB_HOLD := 1.3          # seconds until the spider has reached it and throws it
const WEB_THROW := 230.0
const WEBS := 6                # so many catches pay the bonus
const SHEEP_R := 2.0
const SHEEP_WALK := 0.9        # seconds from one spot to the next
const FLOCK := 20              # so many hits pay the bonus
const CAT_NAP := 14.0           # seconds
const CAT_V := Vector2(110.0, -20.0)   # how it bats, to the right
const LIVES := 5
const PUFFS := 5               # hits until it croaks
const PUFF_LEAK := 25.0
const PUFF_V := 6.0            # cm/s its edge moves
const PUFF_MIN := 12.0         # a softer touch does not count
const PUFF_KICK := 100.0
const PUFF_SHOW := 1.3
const FOOD := 5                # pieces of a picnic
const ANTS := 5                # so many ants stopped save it
const ANT_R := 1.3
const ANT_V := 5.0             # cm/s with a load, and without it
const ANT_RUN := 16.0
const ANT_REST := 3.5          # seconds until the next one comes
const BIRD_R := 1.5
const BIRD_MOVE := 0.25        # seconds to come out or go in
const BIRD_TIME := 9.0         # seconds the cuckoo stays out
const CLOCK_STEPS := {"bumper": 3, "standup": 10, "drop": 10, "spinner": 5, "orbit": 15, "ramp": 20, "scoop": 15, "bank": 15, "lane": 5}
const DIVE_MIN := 70.0         # slower than this rolls back down the board
const DIVE_MAX := 420.0        # this fast reaches the far end of the pool
const DIVE_RUN := 0.5          # seconds up the board and back; a jump takes half of it up the board
const DIVE_AIR := 0.9          # seconds in the air
const DIVE_SWAY := 0.07
const DIVE_MARKS := [6, 8, 10]
const PODIUM := 24
const ROO_R := 2.2
const ROO_CATCH := 45.0        # a ball this fast goes into the pouch, a slower one rolls off
const HOP := 0.5               # seconds for a leap
const TOSS := 0.45             # seconds the tossed ball is in the air
const ROO_TRIPS := 3           # so many balls carried pay the bonus
const GULP := 1.1              # seconds in the whale's belly
const SPOUT := 0.9             # seconds the fountain shows after the ball is out
const JONAS := 3               # so many swallowed balls pay the bonus
const LOGS := 3
const LOG_R := 0.7
const LODGE_R := 2.1
const LOG_HIT := 50.0          # a knock this hard takes a log
const FLOW := 20.0
const STREAM_V := 75.0
const STREAM_FAST := 190.0
const MONKEY_R := 1.9
const MONKEY_M := 1.6          # a ball is 1
const VINE_MAX := 62.0         # degrees to each side
const BANANA_AT := 50.0        # from here on it can reach a banana
const BUNCH := 3
const MOLE_R := 1.9
const MOLE_UP := Vector2(3.0, 5.0)    # seconds a mole stays up
const MOLE_GAP := Vector2(0.5, 1.2)   # and until the next
const MOLE_MOVE := 0.15               # and on the way up or down
const MOLES := 8                      # so many hits pay the bonus
const NUT_BACK := 4.0                 # seconds until the palm has new coconuts
const NUT_HIT := 20.0
const WAIT_GAP := 0.6                 # seconds between two waiting balls let go
var nuts := 0                  # coconuts left on the palm (spec.palm)
var nuts_t := 0.0
var palm_flash := 0.0
var wait_t := 0.0              # until the next waiting ball may go
const GALE := 60               # so many quarter turns pay the bonus
var cap := false               # a captive ball (spec.captive): it rests at cap_a, its lane climbs to the bell at cap_b
var cap_a := Vector2.ZERO
var cap_dir := Vector2.UP
var cap_len := 0.0
var cap_pull := 2.0
var cap_s := 0.0               # how far up its lane it is, and how fast it goes
var cap_v := 0.0
var cap_mark := 0              # the highest mark of the last hit, and how long it still shows
var cap_show := 0.0
var bell_flash := 0.0
const CAP_MASS := 2.4          # it weighs more than a ball in play, so it climbs slowly and takes a hard hit
const CAP_MARKS := 5           # the marks up the lane; the bell is above the last one
var sling_flash := [0.0, 0.0]
var kick_flash := 0.0           # the kickback plunger's stroke, for drawing
var kick_flash_r := 0.0
var messages: Array = []       # [text, sub, seconds] for the backglass display
## The orders this board can serve: Le Zinc's, or on a generated board (no spinner, maybe no
## drop targets) the same four with the orbits and the standups standing in.
var orders: Array = ORDERS
var flow_shots := 0            # generated boards without drop targets: ramps and orbits light the lock


func _init(seed_value: int = 1, board: Dictionary = {}) -> void:
	rng.seed = seed_value
	wheel_a = rng.randf() * TAU    # the switch wheel is already turning, somewhere, when the game starts
	if not board.is_empty():
		table = Table.new(board)
	disc_to = table.disc_spin
	disc_w = disc_to
	has_kick_r = int(table.spec.get("kickbacks", 1)) >= 2
	var top := 0
	for sn in table.sensors:
		if sn.kind == "lane":
			top = maxi(top, sn.id + 1)
	if top > 0:
		lane_n = mini(top, 4)
	for sn in table.sensors:
		if sn.kind == "skillshot":
			skill_sensor = true
	# one flash per pop (a board may have more than Le Zinc's three)
	var pops := 0
	for c in table.circles:
		if c.kind == "bumper":
			pops = maxi(pops, c.id + 1)
	bumper_flash.resize(maxi(3, pops))
	bumper_flash.fill(0.0)
	pins.resize(table.spec.get("pins", []).size())
	pins.fill(false)
	pin_flash.resize(pins.size())
	pin_flash.fill(0.0)
	holes.resize(table.spec.get("holes", []).size())
	holes.fill(false)
	sheep = []
	if table.spec.has("sheep"):
		sheep_at = PackedVector2Array()
		for p in table.spec.sheep.spots:
			sheep_at.append(Board.v2(p))
		for i in int(table.spec.sheep.count):
			var k := roundi(float(i) * sheep_at.size() / int(table.spec.sheep.count))
			sheep.append({"p": sheep_at[k], "from": k, "to": k, "t": 1.0, "rest": 3.0 + 2.0 * i})
		bumper_flash.resize(maxi(bumper_flash.size(), sheep.size()))
		bumper_flash.fill(0.0)
	cat = table.spec.has("cat")
	if cat:
		cat_at = Board.v2(table.spec.cat.at)
		cat_r = table.spec.cat.r
	puff = table.spec.has("puff")
	if puff:
		puff_at = Board.v2(table.spec.puff.at)
		puff_lo = table.spec.puff.r[0]
		puff_hi = table.spec.puff.r[1]
		puff_r = puff_lo
	ants = table.spec.has("ants")
	if ants:
		ant_way = PackedVector2Array()
		ant_len = 0.0
		for q in table.spec.ants.path:
			if not ant_way.is_empty():
				ant_len += ant_way[-1].distance_to(Board.v2(q))
			ant_way.append(Board.v2(q))
	clock = table.spec.has("clock")
	if clock:
		bird_in = Board.v2(table.spec.clock.door)
		bird_at = Board.v2(table.spec.clock.bird)
	dive = table.spec.has("dive")
	if dive:
		dive_at = Board.v2(table.spec.dive.at)
		dive_tip = Board.v2(table.spec.dive.tip)
		dive_u = (dive_tip - dive_at).normalized()
	roo = table.spec.has("roo")
	if roo:
		var at := Board.v2(table.spec.roo.at)
		roo_way = [Vector3(at.x, at.y, 0.0)]
		for q in table.spec.roo.hops:
			roo_way.append(Vector3(q[0], q[1], q[2]))
	whale = table.spec.has("whale")
	if whale:
		whale_mouth = Board.v2(table.spec.whale.mouth)
		whale_hole = Board.v2(table.spec.whale.hole)
		whale_kick = Board.v2(table.spec.whale.kick)
	dam = table.spec.has("dam")
	if dam:
		dam_a = Board.v2(table.spec.dam.a)
		dam_b = Board.v2(table.spec.dam.b)
		lodge = Board.v2(table.spec.dam.lodge)
		stream_w = float(table.spec.dam.w)
		stream = PackedVector2Array()
		for p in table.spec.dam.stream:
			stream.append(Board.v2(p))
	vine = table.spec.has("vine")
	if vine:
		vine_at = Board.v2(table.spec.vine.at)
		vine_len = float(table.spec.vine.length)
		monkey_p = vine_at - Vector2(0, vine_len)
	web = table.spec.has("web")
	if web:
		web_c = Board.v2(table.spec.web.c)
		web_r = float(table.spec.web.r)
	belt = table.spec.has("belt")
	if belt:
		var k: Dictionary = table.spec.belt
		belt_a = Board.v2(k.a)
		belt_b = Board.v2(k.b)
		belt_r = float(k.r)
		belt_len = 2.0 * belt_a.distance_to(belt_b) + TAU * belt_r
		belt_v = belt_len / float(k.lap)
		plates.resize(int(k.plates))
		plates.fill(true)
	for q in table.spec.get("moles", []):
		moles.append(Board.v2(q))
	duck = table.spec.has("duck")
	if duck:
		_duck_a = Board.v2(table.spec.duck.a)
		_duck_b = Board.v2(table.spec.duck.b)
		_duck_w = TAU / float(table.spec.duck.period)
		_glide(0.0)
	mill = table.spec.has("mill")
	if mill:
		mill_c = Board.v2(table.spec.mill.c)
		mill_r = float(table.spec.mill.r)
		_mill_wind = float(table.spec.mill.wind)
		mill_w = _mill_wind
	cap = table.spec.has("captive")
	if cap:
		cap_a = Board.v2(table.spec.captive.a)
		cap_len = cap_a.distance_to(Board.v2(table.spec.captive.b))
		cap_dir = (Board.v2(table.spec.captive.b) - cap_a) / cap_len
		cap_pull = float(table.spec.captive.pull)
	kickback_r = has_kick_r
	flippers = []
	for right in [false, true]:
		var f := Flipper.new()
		f.right = right
		f.pivot = Table.FLIP_R if right else Table.FLIP_L
		# a described board can place and size its main flippers (spec.lower.flipper, the left one)
		var mf: Dictionary = table.spec.get("lower", {}).get("flipper", {})
		if not mf.is_empty():
			var p := Board.v2(mf.pivot)
			f.pivot = Table.mirror(p) if right else p
			f.len = float(mf.get("len", Table.FLIP_LEN))
			f.rest = deg_to_rad(float(mf.get("rest", Table.FLIP_REST)))
			f.up = deg_to_rad(float(mf.get("up", Table.FLIP_UP)))
			f.a = f.rest
		flippers.append(f)
	var up := Flipper.new()
	up.right = true
	up.pivot = Table.FLIP_U
	up.len = Table.FLIP_U_LEN
	up.rest = deg_to_rad(Table.FLIP_U_REST)
	up.up = deg_to_rad(Table.FLIP_U_UP)
	up.a = up.rest
	if not table.spec.is_empty():
		orders = ORDERS.duplicate(true)
		orders[3] = {"name": "L'ADDITION", "hint": "SHOOT THE ORBITS", "what": "orbit", "goal": 4, "award": 125000}
		if not table.spec.get("sensors", []).any(func(q): return q.kind == "orbit"):   # no lane up a side wall on this board
			orders[3] = {"name": "L'ADDITION", "hint": "SHOOT THE HOLE", "what": "scoop", "goal": 3, "award": 125000}
		if table.ramps.is_empty():   # no ramps (LE XYLOPHONE): the lane up the side does their work, here and for the jackpot
			orders[2] = {"name": "UN CREME", "hint": "SHOOT THE LANE", "what": "orbit", "goal": 3, "award": 150000}
			orders[3] = {"name": "L'ADDITION", "hint": "SHOOT THE HOLE", "what": "scoop", "goal": 3, "award": 125000}
		if table.spec.get("banks", []).is_empty():
			orders[1] = {"name": "UN CROISSANT", "hint": "HIT THE TARGETS", "what": "standup", "goal": 4, "award": 100000}
	if not table.has_upper:
		up.pivot = Vector2(-500.0, -500.0)   # no upper flipper on this board: parked off the table
	if not table.upper.is_empty():
		up.right = table.upper.right
		up.len = table.upper.len
		up.rest = deg_to_rad(table.upper.rest)
		up.up = deg_to_rad(table.upper.up)
		if float(table.upper.get("speed", 0.0)) > 0.0:
			up.speed = float(table.upper.speed)
		up.a = up.rest
	flippers.append(up)
	# the mezzanine's own flippers (flippers[3...]), on its layer, worked by their side's button
	for df in table.deck.get("flippers", []):
		var f := Flipper.new()
		f.right = df.right
		f.pivot = Board.v2(df.pivot)
		f.len = df.get("len", 5.0)
		f.rest = deg_to_rad(df.get("rest", Table.FLIP_REST))
		f.up = deg_to_rad(df.get("up", Table.FLIP_UP))
		f.a = f.rest
		f.layer = Table.DECK
		flippers.append(f)
	# more flippers on the playfield (`flippers` in the spec), after those, worked by their side's button
	for xf in table.spec.get("flippers", []):
		var f := Flipper.new()
		f.right = xf.right
		f.pivot = Board.v2(xf.pivot)
		f.len = xf.get("len", 5.0)
		f.rest = deg_to_rad(xf.get("rest", Table.FLIP_REST))
		f.up = deg_to_rad(xf.get("up", Table.FLIP_UP))
		f.a = f.rest
		flippers.append(f)
	nuts = int(table.spec.get("palm", {}).get("nuts", 0))
	if table.spec.has("zip"):
		zip_time = float(table.spec.zip.time)
		_zip_home = [flippers[0].pivot, flippers[1].pivot]
	_build_grid()
	_reset_board()


## A multi-stage board back to its first stage, flaps at their start angles.
func _reset_board() -> void:
	stage = int(table.spec.get("start_stage", 1))     # start_stage / toggle starts: tests freeze a state
	stage_hits = 0
	toggle_b = []
	_toggle_wait = []
	for tg in table.toggles:
		toggle_b.append(tg.start == "b")
		_toggle_wait.append(false)
		_set_toggle(toggle_b.size() - 1)
	_apply_stage()


func _build_grid() -> void:
	var pad := Table.BALL_R + 0.6
	for i in table.segs.size():
		var s: Table.Seg = table.segs[i]
		var lo := Vector2(minf(s.a.x, s.b.x), minf(s.a.y, s.b.y)) - Vector2.ONE * (s.r + pad)
		var hi := Vector2(maxf(s.a.x, s.b.x), maxf(s.a.y, s.b.y)) + Vector2.ONE * (s.r + pad)
		_grid_add(lo, hi, 0, i)
	for i in table.circles.size():
		var c: Table.Circle = table.circles[i]
		_grid_add(c.c - Vector2.ONE * (c.r + pad), c.c + Vector2.ONE * (c.r + pad), 1, i)


func _grid_add(lo: Vector2, hi: Vector2, which: int, i: int) -> void:
	for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for gy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var k := Vector2i(gx, gy)
			if not grid.has(k):
				grid[k] = [PackedInt32Array(), PackedInt32Array()]
			grid[k][which].append(i)


# ---------------------------------------------------------------- game flow

func start_game() -> void:
	cat_nap = 0.0
	cat_n = 0
	puff_n = 0
	puff_wait = 0.0
	food = FOOD
	ant_n = 0
	ant_go = 0
	ant_wait = 3.0
	clock_min = 540
	bird_time = 0.0
	nuts = int(table.spec.get("palm", {}).get("nuts", 0))
	nuts_t = 0.0
	state = "play"
	score = 0
	_set_crates(true)
	_reset_board()
	ball_no = 0
	extra_balls = 0
	order_next = 0
	orders_done = [false, false, false, false]
	orders_total = 0
	locks = 0
	flow_shots = 0
	match_no = -1
	matched = false
	game_stats = {}
	balls.clear()
	_pull = 0.0
	_cool.clear()
	jackpots = 0
	_new_ball(true)


## Resets what belongs to one ball and puts it in the shooter lane.
func _new_ball(next: bool) -> void:
	if next:
		ball_no += 1
	mult = 1
	lanes = [false, false, false, false]
	if drops.size() != _blank("drop").size() or not next:
		drops = _blank("drop")
		line_used = false
	# a guarded lane keeps what is already knocked down from ball to ball
	_raise_drops(range(drops.size()).filter(func(i): return not next or _line_of(i).is_empty()))
	standups = _blank("standup")
	if not crates_up:
		_set_crates(true)       # blown crates stack up again; progress towards a blast carries on
	crate_rebuild = 0.0
	kickback = true
	kickback_r = has_kick_r
	lock_lit = false
	multiball = false
	extra_ball_lit = false
	order = -1
	caisse = 0
	_set_door(false)
	tilted = false
	tilt_meter = 0.0
	warnings = 0
	combo = 0
	lap_t = 0.0
	zip_t = 0.0
	stats = {}
	ball_save = BALL_SAVE
	ball_save_armed = true
	skill_lane = (ball_no * 3 + orders_total) % lane_n
	_add_ball_in_lane(0.0)
	_restock_lock()
	say("BALL %d" % ball_no, ("SHOOT FOR THE SKILL SHOT" if skill_sensor else "SHOOT FOR THE LIT LANE") if skill_lane >= 0 else "", 2.0)


func _add_ball_in_lane(auto_delay: float) -> Ball:
	var b := Ball.new()
	b.p = Vector2(Table.LANE_X, Table.PLUNGER_Y + Table.BALL_R + 0.01)
	b.id = _next_ball_id
	_next_ball_id += 1
	b.auto = auto_delay
	balls.append(b)
	return b


func say(text: String, sub: String = "", secs: float = 2.0) -> void:
	messages.append([text, sub, secs])


func add_score(points: int) -> void:
	if tilted or state != "play":
		return
	score += points * (2 if on_top() else 1)     # on the second table everything counts double


func _count(key: String, n: int = 1) -> void:
	stats[key] = stats.get(key, 0) + n
	game_stats[key] = game_stats.get(key, 0) + n


# ---------------------------------------------------------------- the second table
# LE LAGON (Guillaume, 2027-01-01: "a completely separate flipper that the camera moves to when necessary"). The balls in
# play are always all on one table, so that the camera can show them: one that comes up while others are still below waits at
# its ramp's end until they have come too or are gone, and one that falls back waits in the gap for those still above.

## Whether the balls in play are on the second table (the camera looks there).
func on_top() -> bool:
	return table.has_up and not _below() and balls.any(func(b): return _is_up(b) or _carried(b) or b.state == "wait")


func _is_up(b: Ball) -> bool:
	return b.state == "play" and b.above


## On the long way up, past the point where it could still roll back.
func _carried(b: Ball) -> bool:
	return b.state == "play" and b.layer > 0 and b.layer < Table.DECK and b.ramp_d >= table.ramps[b.layer - 1].carry_d


## What an award pays where the balls are now, for the display.
func _worth(points: int) -> String:
	return _fmt(points * (2 if on_top() else 1))


## Whether a ball is, or will be in a moment, in play on the big table; one on its way up a ramp counts until it is carried.
func _below() -> bool:
	for b in balls:
		match b.state:
			"gone", "wait":
				continue
			"locked":
				if b.hold > 0.0:
					return true
			"play":
				if not _carried(b) and not _is_up(b):
					return true
			_:
				return true
	return false


func _others_below(b: Ball) -> bool:
	var was := b.state
	b.state = "wait"
	var any := _below()
	b.state = was
	return any


func _wait(b: Ball, where: String) -> void:
	var n := 0
	for o in balls:
		if o != b and o.state == "wait" and o.waits == where and (where == "down" or o.layer == b.layer):
			n += 1
	b.state = "wait"
	b.waits = where
	b.v = Vector2.ZERO
	wait_t = WAIT_GAP
	if where == "down":
		b.p = Vector2((table.up_gap.x + table.up_gap.y) * 0.5, table.up_exit - 4.0 + n * 2.0 * Table.BALL_R)
		return
	var r: Table.Ramp = table.ramps[b.layer - 1]
	var d := r.length() - n * 2.1 * Table.BALL_R
	var i := r.pts.size() - 1
	while i > 0 and r.cum[i] > d:
		i -= 1
	b.p = Vector2(r.pts[i].x, r.pts[i].y)
	b.z = r.pts[i].z
	b.ramp_i = i


func _waiting(dt: float) -> void:
	wait_t = maxf(0.0, wait_t - dt)
	if wait_t > 0.0 or events.any(func(e): return e[0] == "drain"):
		return     # (a drained ball may be served again in this very step)
	var ups: Array = balls.filter(func(b): return b.state == "wait" and b.waits == "up")
	var downs: Array = balls.filter(func(b): return b.state == "wait" and b.waits == "down")
	if not ups.is_empty():
		if not _below():
			wait_t = WAIT_GAP
			ups[0].state = "play"
			ups[0].ramp_d = table.ramps[ups[0].layer - 1].length()
			_arrive(ups[0])
	elif not downs.is_empty() and not balls.any(func(b): return _is_up(b) or _carried(b)):
		wait_t = WAIT_GAP
		downs.sort_custom(func(a, b): return a.p.y < b.p.y)
		downs[0].state = "play"


## A ball drops off the end of its ramp onto the second table.
func _arrive(b: Ball) -> void:
	var r: Table.Ramp = table.ramps[b.layer - 1]
	var e := r.pts[r.pts.size() - 1]
	b.p = Vector2(e.x, e.y)
	b.v = Vector2(0, RING_DROP_V * 0.5)
	b.layer = 0
	b.z = 0.0
	b.above = true
	_event("surface", r.layer - 1)


func balls_live() -> int:
	var n := 0
	for b in balls:
		if b.state != "gone" and not (b.state == "locked" and b.hold < 0.0):
			n += 1
	return n


## The ball waiting on the plunger, or null.
func ball_on_plunger() -> Ball:
	for b in balls:
		if b.state == "play" and b.p.x > Table.PLAY_W and b.p.y < Table.PLUNGER_Y + Table.BALL_R + 1.0 and b.v.length() < 20.0:
			return b
	return null


# ---------------------------------------------------------------- stepping

## One 60 Hz step. `input`: left, right (flipper buttons held), pull (plunger 0..1 while held,
## 0 when released), nudge (Vector2, a push this step), start (bool).
func step(input: Dictionary = {}) -> void:
	events.clear()
	var dt := 1.0 / HZ
	t += dt
	frame += 1
	var left: bool = input.get("left", false)
	var right: bool = input.get("right", false)
	if input.get("start", false) and state in ["attract", "over"]:
		start_game()
	var can_flip := state == "play" and not tilted
	flippers[0].held = left and can_flip
	flippers[1].held = right and can_flip
	for k in range(2, flippers.size()):
		flippers[k].held = (right if flippers[k].right else left) and can_flip
	if state == "play":
		if left and not _prev_left:
			_lane_change(-1)
			_event("flip", 0)
		if right and not _prev_right:
			_lane_change(1)
			_event("flip", 1)
	if not left and _prev_left:
		_event("unflip", 0)
	if not right and _prev_right:
		_event("unflip", 1)
	_prev_left = left
	_prev_right = right

	# Plunger: pull while held, fire on release.
	var pull: float = input.get("pull", 0.0)
	if pull <= 0.0 and _pull > 0.02:
		var b := ball_on_plunger()
		if b != null:
			b.v = Vector2(0, plunge_speed(_pull))
			_event("plunge", 0, _pull)
	_pull = pull
	for b in balls:
		if b.auto > 0.0 and b.state == "play":
			b.auto -= dt
			if b.auto <= 0.0 and ball_on_plunger() == b:
				b.v = Vector2(0, AUTO_PLUNGE + 20.0 * (b.id % 3))
				_event("plunge", 1, 0.6)

	var nudge: Vector2 = input.get("nudge", Vector2.ZERO)
	if nudge != Vector2.ZERO and state == "play":
		_nudge(nudge)

	var h := dt * SPEED / SUB
	for i in SUB:
		_move_flippers(h)
		for b in balls:
			if b.state == "play":
				_move_ball(b, h)
		_ball_ball()
		if cap:
			_captive(h)
		if mill:
			_mill(h)
		if zip_time > 0.0:
			_zip(dt / SUB)
		if not sheep.is_empty():
			_sheep(dt / SUB)
		if cat:
			_cat(dt / SUB)
		if puff:
			_throat(dt / SUB)
		if ants:
			_ants(dt / SUB)
		if clock:
			_cuckoo(dt / SUB)
		if dive:
			_dive(dt / SUB)
		if roo:
			_roo(dt / SUB)
		if whale:
			_whale(dt / SUB)
		if dam:
			_dam(h, dt / SUB)
		if vine:
			_vine(h)
		if web:
			_web(h, dt / SUB)
		if belt:
			_belt(dt / SUB)
		if moles:
			_moles(dt / SUB)
		if duck:
			_glide(dt / SUB)
			_hit_duck()
	for b in balls:
		_special(b, dt)
	if table.has_up:
		_waiting(dt)
	palm_flash = maxf(0.0, palm_flash - dt)
	if nuts_t > 0.0:
		nuts_t -= dt
		if nuts_t <= 0.0:
			nuts = int(table.spec.palm.nuts)
	for k in _cool.keys():
		_cool[k] -= dt
	spinner_spin *= exp(-2.2 * dt)
	if table.has_disc:
		disc_w = move_toward(disc_w, disc_to, 2.0 * absf(table.disc_spin) / DISC_TURN * dt)
		disc_a = fposmod(disc_a + disc_w * SPEED * dt, TAU)
	wheel_a = fposmod(wheel_a + WHEEL_W * dt, TAU)
	for i in bumper_flash.size():
		bumper_flash[i] = maxf(0.0, bumper_flash[i] - dt)
	for i in pin_flash.size():
		pin_flash[i] = maxf(0.0, pin_flash[i] - dt)
	duck_flash = maxf(0.0, duck_flash - dt)
	cap_show = maxf(0.0, cap_show - dt)
	bell_flash = maxf(0.0, bell_flash - dt)
	for i in 2:
		sling_flash[i] = maxf(0.0, sling_flash[i] - dt)
	kick_flash = maxf(0.0, kick_flash - dt)
	kick_flash_r = maxf(0.0, kick_flash_r - dt)
	_line_rules()
	_row_rules()
	_rules(dt)


## Plunger speed for a pull: finer at the soft end, where the top lanes are chosen.
static func plunge_speed(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return lerpf(PLUNGE_MIN, PLUNGE_MAX, p * p)


func _event(kind: String, id: int = 0, value: float = 0.0) -> void:
	events.append([kind, id, value])


func _move_flippers(h: float) -> void:
	for f in flippers:
		var target := f.up if f.held else f.rest
		var old := f.a
		if f.a < target:
			f.a = minf(target, f.a + f.speed * h)
		elif f.a > target:
			f.a = maxf(target, f.a - FLIP_DOWN_SPEED * h)
		f.w = (f.a - old) / h


func _move_ball(b: Ball, h: float) -> void:
	var prev := b.p
	b.v.y -= G * h
	if b.layer > 0 and b.layer < Table.DECK:
		_on_ramp(b, h)
	var sp := b.v.length()
	if sp > 0.0:
		b.v -= b.v / sp * minf(sp, ROLL * h)
		if sp > MAX_SPEED:
			b.v *= MAX_SPEED / sp
	if table.has_disc and b.layer == 0 and b.p.distance_squared_to(table.disc) < table.disc_r * table.disc_r:
		# on the record: it carries the ball's path round with it, a slow ball more than a fast one,
		# and never changes its speed (so it can neither hold a ball nor fling it)
		b.v = b.v.rotated(disc_w * h)
		if prev.distance_squared_to(table.disc) < table.disc_r * table.disc_r and _ready("disc%d" % b.id, 0.6):
			_event("disc", b.id)
	b.p += b.v * h
	var cell: Array = grid.get(Vector2i(floori(b.p.x / CELL), floori(b.p.y / CELL)), [])
	if not cell.is_empty():
		for i in cell[0]:
			var sg: Table.Seg = table.segs[i]
			if (sg.layer == b.layer or sg.layer < 0) and (sg.along < 0.0 or absf(sg.along - b.ramp_d) < RAMP_WALL_NEAR):
				_hit_seg(b, sg)
		for i in cell[1]:
			var c: Table.Circle = table.circles[i]
			if c.layer == b.layer or c.layer < 0:
				_hit_circle(b, c)
	var free := b.p
	for f in flippers:
		if f.layer == b.layer:
			_hit_flipper(b, f)
	if b.p != free:
		_keep_out(b, free)
	for s in table.sensors:
		if s.layer == b.layer or s.layer < 0:
			_cross(b, prev, s)
	if b.layer == Table.DECK:
		b.z = table.deck_z
		if not Geometry2D.is_point_in_polygon(b.p, table.deck_poly):
			# off the mezzanine's open edge: down the stairs (a hatch under the deck flippers)
			# and out of the scoop, which kicks it to a flipper; or onto the playfield below
			b.layer = 0
			b.z = 0.0
			if table.deck.get("drain", "") == "scoop" and table.has_scoop:
				b.state = "held"
				b.hold = 1.0
				b.p = table.scoop
				b.v = Vector2.ZERO
			_event("deck_drain", 0)
	elif b.layer > 0:
		_ramp_ends(b)
	elif b.above and b.p.y <= table.up_exit:
		b.above = false
		_event("plunge_down", b.id)
		if balls.any(func(o): return o != b and (_is_up(o) or _carried(o) or (o.state == "wait" and o.waits == "up"))):
			_wait(b, "down")
	elif b.p.y < Table.DRAIN_Y:
		b.state = "gone"
		_event("drain", b.id)


## On a ramp: find the ball on the centre line, set its height, and let the slope pull it.
func _on_ramp(b: Ball, h: float) -> void:
	var r: Table.Ramp = table.ramps[b.layer - 1]
	var best := INF
	var bi := b.ramp_i
	var bt := 0.0
	for i in range(maxi(b.ramp_i - 3, 0), mini(b.ramp_i + 4, r.pts.size() - 1)):
		var a := Vector2(r.pts[i].x, r.pts[i].y)
		var c := Vector2(r.pts[i + 1].x, r.pts[i + 1].y)
		var ab := c - a
		var t := clampf((b.p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var dd := b.p.distance_squared_to(a + ab * t)
		if dd < best:
			best = dd
			bi = i
			bt = t
	b.ramp_i = bi
	if sqrt(best) > r.half_at(r.cum[bi]) + 1.5:
		# slipped out sideways (between a mouth wall and the ramp's own wall, where the ramp turns
		# at once): it falls to the playfield rather than flying on with no floor
		b.layer = 0
		b.z = 0.0
		b.ramp_back = false
		_event("ramp_fail", r.layer - 1)
		return
	var p0 := r.pts[bi]
	var p1 := r.pts[bi + 1]
	var seg := Vector2(p1.x - p0.x, p1.y - p0.y)
	var l := maxf(seg.length(), 1e-4)
	b.ramp_d = r.cum[bi] + l * bt
	b.z = lerpf(p0.z, p1.z, bt)
	var slope := (p1.z - p0.z) / l
	if r.exit_keep >= 1.0:
		return     # a launch ramp only lifts the shooter lane over the parts it crosses: no extra pull
	b.v -= seg / l * Table.RAMP_GV * slope * h
	if b.ramp_d > r.carry_d:
		var along := b.v.dot(seg / l)
		if along < r.carry_v:
			b.v += seg / l * (r.carry_v - along)


## Leaving a ramp: over its far end onto the playfield, or rolling back out of its mouth.
func _ramp_ends(b: Ball) -> void:
	var r: Table.Ramp = table.ramps[b.layer - 1]
	if r.fed and b.ramp_d < 0.6:
		# a rail out of a block has a closed back end: a ball rolling back bounces off it
		var d0 := Vector2(r.pts[2].x - r.pts[0].x, r.pts[2].y - r.pts[0].y).normalized()
		var vb := b.v.dot(d0)
		if vb < 0.0:
			b.v -= 1.5 * vb * d0
		return
	if b.ramp_d >= r.length() - 0.3:
		# the exit's guides hand the ball over along the ramp's end, centred
		var e := r.pts[r.pts.size() - 1]
		var e0 := r.pts[r.pts.size() - 3]
		var dir := Vector2(e.x - e0.x, e.y - e0.y).normalized()
		if r.two_way and b.v.dot(dir) <= 0.0:
			return     # just came in at the far end of a two-way ramp
		if r.two_way and b.ramp_back:
			# fell back out of the far end it came in by: not made
			b.layer = 0
			b.z = 0.0
			b.ramp_back = false
			_event("ramp_fail", r.layer - 1)
			return
		if not r.branch.is_empty():
			_branch(b, r)
			return
		if table.has_up and e.y > table.up_exit:
			_event("ramp", r.layer - 1)
			if balls.any(func(o): return o != b and o.state == "wait" and o.waits == "up") or _others_below(b):
				_wait(b, "up")
			else:
				_arrive(b)
			return
		b.p = Vector2(e.x, e.y)
		b.v = dir * b.v.length() * (r.exit_keep if r.exit_keep >= 0.0 else RAMP_EXIT_KEEP)
		if r.ring:
			b.v = dir * minf(b.v.length(), RING_DROP_V)   # dropped through the ring: almost dead
		b.layer = 0
		b.z = 0.0
		if r.to_deck:
			# this ramp climbs to the mezzanine: the ball rolls out onto its floor
			b.layer = Table.DECK
			b.z = table.deck_z
			b.v = dir * b.v.length() * 0.8
		_event("ramp", r.layer - 1)
		if r.to_deck:
			_event("deck", r.layer - 1)


## A switch inside a block (Guillaume, 2026-12-16, board 3: "the player can't know in advance which
## side the ball will come out"). The ramp's far end hands the ball to the lift: it rolls into the
## tower between the rails' starts, rises to their height, and the wheel on top sends it to one of
## them (_lift_step), on at that rail's start with a gentle push along it.
func _branch(b: Ball, r: Table.Ramp) -> void:
	b.state = "lift"
	b.lift_r = table.ramps.find(r)
	b.lift_t = 0.0
	b.lift_k = -1
	b.lift_from = b.p
	b.lift_z = b.z
	b.v = Vector2.ZERO
	_event("ramp", r.layer - 1)


## The tower's centre and top: between the starts of the rails the switch feeds.
func lift_top(r: Table.Ramp) -> Vector3:
	var c := Vector3.ZERO
	for k in r.branch:
		c += table.ramps[k].pts[0]
	return c / r.branch.size()


## Which rail the wheel sends a ball to now: the arm nearest the top sweeps it to the side it is
## turning toward, so the choice follows the wheel's angle (three arms, so it flips every 60 deg).
func wheel_pick(r: Table.Ramp) -> int:
	var a := fposmod(wheel_a, TAU / 3.0)
	return r.branch[0] if a < TAU / 6.0 or r.branch.size() < 2 else r.branch[1]


func _lift_step(b: Ball, dt: float) -> void:
	var r: Table.Ramp = table.ramps[b.lift_r]
	var top := lift_top(r)
	var c := Vector2(top.x, top.y)
	b.lift_t += dt
	var t := b.lift_t
	if t < LIFT_ROLL:
		b.p = b.lift_from.lerp(c, t / LIFT_ROLL)
		return
	t -= LIFT_ROLL
	if t < LIFT_RISE:
		b.p = c
		b.z = lerpf(b.lift_z, top.z, smoothstep(0.0, 1.0, t / LIFT_RISE))
		return
	t -= LIFT_RISE
	if b.lift_k < 0:
		b.lift_k = wheel_pick(r)
		_event("switch", b.lift_k)
	var nr: Table.Ramp = table.ramps[b.lift_k]
	var p0 := Vector2(nr.pts[0].x, nr.pts[0].y)
	b.z = top.z
	if t < LIFT_OUT:
		b.p = c.lerp(p0, t / LIFT_OUT)
		return
	var d := Vector2(nr.pts[2].x - p0.x, nr.pts[2].y - p0.y).normalized()
	b.state = "play"
	b.p = p0 + d * 0.5
	b.v = d * BRANCH_V
	b.layer = nr.layer
	b.z = nr.pts[0].z
	b.ramp_i = 0
	b.ramp_d = 0.5
	b.ramp_back = false
	b.lift_r = -1


## Whether no other piece of a curved flap is nearer the ball than this one.
func _nearest_piece(p: Vector2, s: Table.Seg, dist: float) -> bool:
	for i in s.curve.size() - 1:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s.curve[i], s.curve[i + 1])) < dist - 0.0001:
			return false
	return true


func _hit_seg(b: Ball, s: Table.Seg) -> void:
	if not s.active:
		return
	var ab := s.b - s.a
	var tt := clampf((b.p - s.a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var q := s.a + ab * tt
	var d := b.p - q
	var dist := d.length()
	var reach := Table.BALL_R + s.r
	if dist >= reach or dist < 1e-6:
		return
	var n := d / dist
	if s.one_way != Vector2.ZERO:
		if s.curve.size() > 0 and not _nearest_piece(b.p, s, dist):
			return     # a curved flap answers as one: only its piece nearest the ball counts
		if (b.p - s.a).dot(s.one_way) < 0.0:
			return
		n = s.one_way if n.dot(s.one_way) < 0.3 else n
	b.p = q + n * reach
	var vn := b.v.dot(n)
	if vn >= 0.0:
		return
	var e := s.e * WALL_DEAD if s.kind == "wall" else s.e
	b.v -= (1.0 + e) * vn * n
	# grip on a real knock only: a ball rolling along a guide must keep its speed (Guillaume,
	# 2026-12-09: "rolling is very slow" on the inlane guides, the grip was eating it every substep)
	if -vn > 25.0:
		b.v -= (b.v - b.v.dot(n) * n) * 0.03
	match s.kind:
		"sling":
			if -vn > SLING_MIN and not tilted and _ready("sling%d" % s.id, 0.12):
				var face := (s.b - s.a).normalized()
				var out := Vector2(-face.y, face.x)
				if s.id == 1:
					out = -out
				if n.dot(out) > 0.5:
					if sling_run >= SLING_LOOP:
						out = out.rotated(rng.randf_range(-0.25, 0.25))
					b.v += out * maxf(0.0, SLING_KICK - b.v.dot(out))
					sling_flash[s.id] = 0.12
					_event("sling", s.id)
		"drop":
			if -vn > 15.0 or n.dot(s.front) < 0.0:
				s.active = false
				_event("drop", s.id)
		"standup":
			if -vn > 15.0 and n.y < 0.0 and _ready("standup%d" % s.id, 0.2):
				_event("standup", s.id)
		"bottle":
			if -vn > 15.0 and _ready("bottle%d" % s.id, 0.2):
				_event("bottle", s.id)
		_:
			if -vn > 60.0:
				_event("clack", 0, -vn)


func _hit_circle(b: Ball, c: Table.Circle) -> void:
	var d := b.p - c.c
	var dist := d.length()
	var reach := Table.BALL_R + c.r
	if dist >= reach or dist < 1e-6:
		return
	var n := d / dist
	b.p = c.c + n * reach
	var vn := b.v.dot(n)
	if c.kind == "bumper" and not tilted and _ready("bumper%d" % c.id, 0.06):
		if vn < 0.0:
			b.v -= (1.0 + c.e) * vn * n
		b.v += n * maxf(0.0, BUMPER_KICK - b.v.dot(n))
		bumper_flash[c.id] = 0.15
		_event("bumper", c.id)
		return
	if vn >= 0.0:
		return
	b.v -= (1.0 + c.e) * vn * n
	if c.kind == "palm":
		if -vn > NUT_HIT and _ready("palm", 0.25):
			_event("palm", 0)
		return
	if c.kind == "pin" and -vn > 15.0 and _ready("pin%d" % c.id, 0.2):
		pin_flash[c.id] = 0.3
		_event("pin", c.id)
		return
	if -vn > 60.0:
		_event("rubber" if c.kind == "post" else "clack", 0, -vn)


func _hit_flipper(b: Ball, f: Flipper) -> void:
	var tip := f.tip()
	var ax := tip - f.pivot
	var tt := clampf((b.p - f.pivot).dot(ax) / ax.length_squared(), 0.0, 1.0)
	var q := f.pivot + ax * tt
	var rr := lerpf(Table.FLIP_R1, Table.FLIP_R2, tt)
	var d := b.p - q
	var dist := d.length()
	var reach := Table.BALL_R + rr
	if dist >= reach or dist < 1e-6:
		return
	var n := d / dist
	b.p = q + n * reach
	var c := q + n * rr
	var r := c - f.pivot
	var vf := f.omega() * Vector2(-r.y, r.x)
	var rel := b.v - vf
	var vn := rel.dot(n)
	if vn >= 0.0:
		return
	var e := FLIP_E if absf(f.w) > 0.1 else FLIP_E_REST
	b.v -= (1.0 + e) * vn * n
	if absf(f.w) > 0.1 and -vn > 40.0:
		_event("flip_hit", 1 if f.right else 0, -vn)


## A fast flipper can press the ball into the wood behind it, or right through its face in one step
## (LE CORSAIRE's upper flipper left balls inside its block): the wood wins.
func _keep_out(b: Ball, free: Vector2) -> void:
	for at: Vector2 in [free, b.p]:
		var cell: Array = grid.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), [])
		if cell.is_empty():
			continue
		for i in cell[0]:
			var sg: Table.Seg = table.segs[i]
			if not sg.active or (sg.layer != b.layer and sg.layer >= 0) or sg.along >= 0.0 or sg.one_way != Vector2.ZERO:
				continue
			if Geometry2D.segment_intersects_segment(free, b.p, sg.a, sg.b) != null:
				b.p = free
			_hit_seg(b, sg)


func _ball_ball() -> void:
	for i in balls.size():
		var a := balls[i]
		if a.state != "play":
			continue
		for j in range(i + 1, balls.size()):
			var b := balls[j]
			if b.state != "play" or b.layer != a.layer:
				continue
			var d := b.p - a.p
			var dist := d.length()
			if dist >= Table.BALL_R * 2.0 or dist < 1e-6:
				continue
			var n := d / dist
			var pen := Table.BALL_R * 2.0 - dist
			a.p -= n * pen * 0.5
			b.p += n * pen * 0.5
			var vn := (b.v - a.v).dot(n)
			if vn < 0.0:
				var imp := -0.95 * vn
				a.v -= n * imp
				b.v += n * imp
				if -vn > 40.0:
					_event("clack", 0, -vn)


## The mill (spec.mill): a ball pushes the sail it hits and the sails push the ball, as a door on a hinge.
func _mill(h: float) -> void:
	mill_w = _mill_wind + (mill_w - _mill_wind) * exp(-MILL_DRAG * h)
	mill_a = fposmod(mill_a + mill_w * h, TAU)
	# quarter turns count while they go faster than the wind alone would take them
	if absf(mill_w) > maxf(2.0, 1.5 * absf(_mill_wind)):
		_mill_turn += absf(mill_w) * h
		if _mill_turn >= PI * 0.5:
			_mill_turn -= PI * 0.5
			_event("sail", 0)
	for b in balls:
		if b.state != "play" or b.layer != 0 or b.p.distance_to(mill_c) > mill_r + Table.BALL_R + SAIL_R:
			continue
		for k in 4:
			var d := Vector2.from_angle(mill_a + k * PI * 0.5)
			var c := mill_c + d * clampf((b.p - mill_c).dot(d), 0.0, mill_r)
			var gap := b.p - c
			var dist := gap.length()
			if dist >= Table.BALL_R + SAIL_R or dist < 1e-6:
				continue
			var n := gap / dist
			b.p = c + n * (Table.BALL_R + SAIL_R)
			var arm := c - mill_c
			var turn := arm.cross(n)
			var vn := b.v.dot(n) - mill_w * turn
			if vn >= 0.0:
				continue
			var imp := -1.4 * vn / (1.0 + turn * turn / MILL_I)
			b.v += n * imp
			mill_w = clampf(mill_w - imp * turn / MILL_I, -MILL_MAX, MILL_MAX)
			if -vn > 50.0 and _ready("mill", 0.1):
				_event("clack", 0, -vn)


## The zip (spec.zip): while it is shut the two flippers stand closer together, and no ball fits between them.
func _zip(h: float) -> void:
	if zip_t > 0.0:
		zip_t = maxf(0.0, zip_t - h)
		if zip_t == 0.0:
			_event("unzip", 0)
	zip_shut = move_toward(zip_shut, 1.0 if zip_t > 0.0 else 0.0, h / ZIP_MOVE)
	for i in 2:
		flippers[i].pivot = _zip_home[i] + Vector2(ZIP_SHIFT * zip_shut * (1.0 if i == 0 else -1.0), 0.0)


## The sheep (spec.sheep): bumpers that walk. One that is hit trots on to the next spot as soon as that is free, and
## now and then one goes by itself. Every FLOCK hits pay a bonus.
func _sheep(real: float) -> void:
	for s in sheep:
		if s.t < 1.0:
			s.t = minf(1.0, s.t + real / SHEEP_WALK)
			s.p = sheep_at[s.from].lerp(sheep_at[s.to], smoothstep(0.0, 1.0, s.t))
			if s.t >= 1.0:
				s.from = s.to
				s.rest = rng.randf_range(4.0, 9.0)
		else:
			s.rest -= real
			if s.rest <= 0.0:
				for way in [1, sheep_at.size() - 1]:     # on to the next spot, or back to the last one if another sheep stands there
					var next: int = (s.from + way) % sheep_at.size()
					if sheep.all(func(o): return o.to != next and o.from != next):
						s.to = next
						s.t = 0.0
						break
		var i: int = sheep.find(s)
		for b in balls:
			if b.state != "play" or b.layer != 0:
				continue
			var e: Vector2 = b.p - s.p
			var gap := e.length()
			if gap >= SHEEP_R + Table.BALL_R or gap < 1e-6:
				continue
			var n := e / gap
			b.p = s.p + n * (SHEEP_R + Table.BALL_R)
			var vn: float = b.v.dot(n)
			if not tilted and _ready("bumper%d" % i, 0.06):
				if vn < 0.0:
					b.v -= 1.6 * vn * n
				b.v += n * maxf(0.0, BUMPER_KICK - b.v.dot(n))
				bumper_flash[i] = 0.15
				s.rest = minf(s.rest, 0.15)
				_event("bumper", i)
				sheep_n += 1
				if sheep_n >= FLOCK:
					sheep_n = 0
					_event("flock", 0)
			elif vn < 0.0:
				b.v -= 1.5 * vn * n


## The cat (spec.cat): awake, it bats a ball that comes near its bowl up and away to the side it came from, and then naps for CAT_NAP
## seconds. While it sleeps the way to the scoop is free. A ball that leaves the scoop is let go.
func _cat(real: float) -> void:
	if cat_nap > 0.0:
		cat_nap -= real
		return
	for b in balls:
		if b.state != "play" or b.layer != 0 or b.p.distance_squared_to(cat_at) > cat_r * cat_r or b.v.y < -60.0:
			continue
		cat_side = -1.0 if b.p.x < cat_at.x else 1.0
		b.v = Vector2(cat_side * CAT_V.x, CAT_V.y)
		cat_nap = CAT_NAP
		cat_n += 1
		_event("bat", cat_n)
		if cat_n >= LIVES:
			cat_n = 0
			_event("lives", 0)
		return


## The frog's throat (spec.puff): a bumper that grows with every hit. After PUFFS hits it croaks and lets its air out; left alone it
## loses a hit's worth of air every PUFF_LEAK seconds.
func _throat(real: float) -> void:
	if puff_wait > 0.0:
		puff_wait -= real
		if puff_wait <= 0.0:
			puff_n = 0
	elif puff_n > 0:
		puff_t -= real
		if puff_t <= 0.0:
			puff_n -= 1
			puff_t = PUFF_LEAK
	var want := lerpf(puff_lo, puff_hi, float(puff_n) / PUFFS)
	puff_r = move_toward(puff_r, want, PUFF_V * real)
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - puff_at
		var reach := puff_r + Table.BALL_R
		if d.length_squared() >= reach * reach:
			continue
		var n := d.normalized() if d != Vector2.ZERO else Vector2.DOWN
		b.p = puff_at + n * reach
		var vn := b.v.dot(n)
		if vn > -PUFF_MIN:                       # only rests against it or is pushed by its growing
			b.v += maxf(0.0, 12.0 - vn) * n
			continue
		b.v += (PUFF_KICK - vn) * n
		if puff_wait <= 0.0:
			puff_n += 1
			puff_t = PUFF_LEAK
			_event("puff", puff_n)
			if puff_n >= PUFFS:
				puff_wait = PUFF_SHOW
				_event("croak", 0)


## The ants (spec.ants): one at a time comes down from the picnic with a piece on its back. A ball that hits it on the floor
## makes it drop the piece, which goes back, and run. One that gets home has taken the piece away.
func _ants(real: float) -> void:
	if ant_go == 0:
		ant_wait -= real
		if ant_wait <= 0.0 and state == "play":
			ant_go = 1
			ant_s = 0.0
		return
	ant_s += real * (ANT_V if ant_go == 1 else ANT_RUN)
	if ant_s >= ant_len:
		if ant_go == 1:
			food -= 1
			_event("stolen", food)
			if food <= 0:
				food = FOOD
				ant_n = 0
		ant_go = 0
		ant_wait = ANT_REST
		return
	var at := ant_p()
	if ant_go != 1 or ant_s < ant_way[0].distance_to(ant_way[1]):
		return
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - at
		var reach := ANT_R + Table.BALL_R
		if d.length_squared() >= reach * reach:
			continue
		var n := d.normalized() if d != Vector2.ZERO else Vector2.DOWN
		b.p = at + n * reach
		var vn := b.v.dot(n)
		if vn < 0.0:
			b.v -= 1.5 * vn * n
		ant_go = 2
		_event("ant", 0)
		return


func ant_p() -> Vector2:
	var s := ant_s
	for i in ant_way.size() - 1:
		var l := ant_way[i].distance_to(ant_way[i + 1])
		if s <= l or i == ant_way.size() - 2:
			ant_dir = (ant_way[i + 1] - ant_way[i]).normalized()
			return ant_way[i].lerp(ant_way[i + 1], minf(1.0, s / l))
		s -= l
	return ant_way[0]


## The cuckoo (spec.clock): a round target that comes out of its door on the hour and goes back in when it is hit or its
## time is up. It pushes a ball that lies in its way.
func _cuckoo(real: float) -> void:
	bird_flash = maxf(0.0, bird_flash - real)
	bird_time = maxf(0.0, bird_time - real)
	bird = move_toward(bird, 1.0 if bird_time > 0.0 else 0.0, real / BIRD_MOVE)
	if bird <= 0.0:
		return
	var at := bird_p()
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - at
		var reach := BIRD_R + Table.BALL_R
		if d.length_squared() >= reach * reach:
			continue
		var n := d.normalized() if d != Vector2.ZERO else (bird_at - bird_in).normalized()
		b.p = at + n * reach
		var vn := b.v.dot(n)
		if vn < 0.0:
			b.v -= 1.6 * vn * n
		if vn < -40.0 and bird_time > 0.0:
			bird_time = 0.0
			bird_flash = 0.5
			_event("cuckoo", 0)


func bird_p() -> Vector2:
	return bird_in.lerp(bird_at, bird)


## A hit moves the clock on by CLOCK_STEPS minutes; a full hour brings the cuckoo out, twelve o'clock pays as well.
func _tick(kind: String) -> void:
	var was := clock_min
	clock_min += CLOCK_STEPS.get(kind, 0)
	if floori(clock_min / 60.0) == floori(was / 60.0):
		return
	var hour := posmod(clock_min / 60, 12)
	bird_time = BIRD_TIME
	if hour == 0:
		add_score(SCORES.noon)
		_count("noon")
		say("MIDI ! COUCOU !", _fmt(SCORES.noon), 2.4)
		_event("noon", 0)
	else:
		say("%d HEURE%s" % [hour, "" if hour == 1 else "S"], "COUCOU !", 1.4)
		_event("hour", hour)


## The diving board (spec.dive): a ball that runs into the foot of the board climbs it. A slow one rolls back down, a
## fast one flies off over the tip, the faster the farther, and comes down in the pool at one of three rings with the
## marks DIVE_MARKS. Marks add up; PODIUM points of them pay a bonus. Nothing touches the ball meanwhile (state "air").
func _dive(real: float) -> void:
	dive_flash = maxf(0.0, dive_flash - real)
	if dive_ball != null:
		if dive_ball not in balls or dive_ball.state != "air":
			dive_ball = null
			return
		var run := dive_at.distance_to(dive_tip)
		if dive_ring < 0:
			dive_t += real / DIVE_RUN
			dive_ball.p = dive_at.lerp(dive_tip, 0.75 * dive_v / DIVE_MIN * sin(minf(1.0, dive_t) * PI))
			if dive_t >= 1.0:
				dive_ball.p = dive_at - dive_u * 2.2
				dive_ball.v = -dive_u.rotated(rng.randf_range(-0.2, 0.2)) * 60.0
				dive_ball.state = "play"
				dive_ball = null
			return
		dive_t += real / (DIVE_RUN * 0.5 if dive_t < 1.0 else DIVE_AIR)
		if dive_t < 1.0:
			dive_ball.p = dive_at + dive_u * run * dive_t
		else:
			dive_ball.p = dive_tip.lerp(dive_to, minf(1.0, dive_t - 1.0))
		if dive_t >= 2.0:
			dive_ball.v = (dive_to - dive_tip).normalized() * 30.0
			dive_ball.state = "play"
			dive_ball = null
			dive_flash = 1.0
			_event("splash", dive_ring)
		return
	for b in balls:
		if b.state == "play" and b.layer == 0 and b.p.distance_to(dive_at) < 1.2 and b.v.dot(dive_u) > 15.0:
			dive_ball = b
			dive_v = minf(b.v.dot(dive_u), DIVE_MAX)
			dive_t = 0.0
			dive_ring = -1
			b.state = "air"
			b.v = Vector2.ZERO
			_event("board", 0)
			if dive_v >= DIVE_MIN:
				var far: Array = table.spec.dive.rings
				var s := lerpf(far[0] - 2.0, far[2] + 2.0, (dive_v - DIVE_MIN) / (DIVE_MAX - DIVE_MIN))
				dive_to = dive_tip + dive_u.rotated(rng.randf_range(-DIVE_SWAY, DIVE_SWAY)) * s
				dive_ring = 0
				for i in 3:
					if absf(far[i] - s) < absf(far[dive_ring] - s):
						dive_ring = i
			return


## The kangaroo (spec.roo): a round post that kicks a little, but a ball shot at it from below lands in its pouch. It
## leaps up the table with it, over ramps and all, tosses it down one of the top lanes and comes home. Every ROO_TRIPS
## balls pay a bonus. A ball in the pouch has the state "pouch": nothing else touches it.
func _roo(real: float) -> void:
	if roo_ball != null and (roo_ball not in balls or roo_ball.state != "pouch"):
		roo_ball = null
		if roo_go in [1, 2]:
			roo_go = 3
	var last := roo_way.size() - 1
	if roo_go == 1:
		var was := roo_t
		roo_t = minf(last, roo_t + real / HOP)
		if int(roo_t) > int(was):
			_event("hop", int(roo_t))
		roo_ball.p = roo_p()
		if roo_t >= last:
			roo_go = 2
			roo_toss = 0.0
			var l: Dictionary = table.spec.lanes
			var k := rng.randi_range(0, l.guides.size() - 2)
			roo_lane = Vector2((l.guides[k] + l.guides[k + 1]) * 0.5, l.y1 + 1.5)
	elif roo_go == 2:
		roo_toss += real / TOSS
		roo_ball.p = roo_p().lerp(roo_lane, minf(1.0, roo_toss))
		if roo_toss >= 1.0:
			roo_ball.state = "play"
			roo_ball.layer = 0
			roo_ball.v = Vector2(0, -25.0)
			roo_ball = null
			roo_go = 3
			_event("toss", 0)
	elif roo_go == 3:
		# the last leap home waits until there is room to land
		var home := Vector2(roo_way[0].x, roo_way[0].y)
		if roo_t > 1.0 or roo_t < 1.0 or balls.all(func(b): return b.state != "play" or b.layer != 0 or b.p.distance_to(home) > ROO_R + Table.BALL_R + 4.0):
			var was := roo_t
			roo_t = maxf(0.0 if roo_t <= 1.0 else 1.0, roo_t - real / HOP)
			if roo_t <= 0.0 or (roo_t == 1.0 and was > 1.0):
				_event("hop", 0)
			if roo_t <= 0.0:
				roo_go = 0
	if roo_go != 0:
		return
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var home := Vector2(roo_way[0].x, roo_way[0].y)
		var d := b.p - home
		var reach := ROO_R + Table.BALL_R
		if d.length_squared() >= reach * reach:
			continue
		var n := d.normalized() if d != Vector2.ZERO else Vector2.DOWN
		if n.y < -0.35 and b.v.dot(n) < -ROO_CATCH:
			roo_ball = b
			b.state = "pouch"
			b.v = Vector2.ZERO
			roo_go = 1
			_event("pouch", 0)
			return
		b.p = home + n * reach
		if b.v.dot(n) < 0.0:
			b.v -= 1.5 * b.v.dot(n) * n
		if n.y > 0.9 and b.v.length() < 30.0:
			b.v.x += 40.0 if n.x > 0.0 or (n.x == 0.0 and b.id % 2 == 0) else -40.0     # it shakes a ball off its back


## Where the kangaroo is, seen from above.
func roo_p() -> Vector2:
	var i := mini(int(roo_t), roo_way.size() - 2)
	var q := roo_way[i].lerp(roo_way[i + 1], roo_t - i)
	return Vector2(q.x, q.y)


## The whale (spec.whale): it swallows a ball that gets into its mouth, one at a time, and blows it out of its
## blowhole GULP seconds later, never twice the same way. Every JONAS balls pay a bonus.
func _whale(real: float) -> void:
	if whale_ball != null:
		if whale_ball not in balls or whale_ball.state != "play":
			whale_ball = null
			whale_t = 0.0
			return
		whale_ball.p = whale_mouth
		whale_ball.v = Vector2.ZERO
		whale_t += real
		if whale_t >= GULP:
			whale_ball.p = whale_hole
			whale_ball.v = whale_kick.rotated(rng.randf_range(-0.22, 0.22)) * rng.randf_range(0.88, 1.1)
			whale_ball = null
			whale_t = -SPOUT
			_event("spout", 0)
		return
	whale_t = minf(0.0, whale_t + real)
	for b in balls:
		if b.state == "play" and b.layer == 0 and b.p.distance_to(whale_mouth) < 1.1:
			whale_ball = b
			whale_t = 0.0
			_event("gulp", 0)
			return


## The dam (spec.dam): three hits take its logs away, then the water runs for FLOW seconds and carries slow balls
## down the stream, fast ones cross it. When it is dry and no ball is near, the beaver has built the dam again.
func _dam(h: float, real: float) -> void:
	if flow > 0.0:
		flow = maxf(0.0, flow - real)
		if flow == 0.0:
			riders.clear()
			_event("dry", 0)
	elif logs == 0:
		var free := true
		for b in balls:
			free = free and Geometry2D.get_closest_point_to_segment(b.p, dam_a, lodge).distance_to(b.p) > LOG_R + Table.BALL_R + 1.0
		if free:
			logs = LOGS
			_event("built", 0)
	for b in balls:
		if b.state != "play" or b.layer != 0:
			riders.erase(b.id)
			continue
		var hit := _bounce_off(b, lodge, LODGE_R)
		if hit > 60.0 and _ready("lodge", 0.25):
			_event("lodge", 0)
		if logs > 0:
			hit = _bounce_off(b, Geometry2D.get_closest_point_to_segment(b.p, dam_a, dam_b), LOG_R)
			if hit > LOG_HIT and _ready("log", 0.3):
				logs -= 1
				_event("log", logs)
				if logs == 0:
					flow = FLOW
					_event("flood", 0)
		if flow > 0.0:
			_ride(b, h)


## Bounces a ball off a round thing at c; how fast it came in (0: no touch).
func _bounce_off(b: Ball, c: Vector2, r: float) -> float:
	var e := b.p - c
	var gap := e.length()
	if gap >= r + Table.BALL_R or gap < 1e-6:
		return 0.0
	var m := e / gap
	b.p = c + m * (r + Table.BALL_R)
	var vn := b.v.dot(m)
	if vn >= 0.0:
		return 0.0
	b.v -= 1.4 * vn * m
	return -vn


## The running water: the slower a ball, the more of it is taken along, and kept in the middle of the stream.
func _ride(b: Ball, h: float) -> void:
	var whole := 0.0
	var done := 0.0
	var near := INF
	var at := Vector2.ZERO
	var way := Vector2.ZERO
	for i in stream.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(b.p, stream[i], stream[i + 1])
		if q.distance_to(b.p) < near:
			near = q.distance_to(b.p)
			at = q
			way = (stream[i + 1] - stream[i]).normalized()
			done = whole + stream[i].distance_to(q)
		whole += stream[i].distance_to(stream[i + 1])
	if near > stream_w or done >= whole - 0.5:
		if riders.has(b.id) and done >= whole - 2.0 and done / whole - riders[b.id] > 0.4:
			_event("ride", 0)
		riders.erase(b.id)
		return
	var speed := b.v.length()
	if speed > STREAM_FAST:
		return
	if not riders.has(b.id):
		riders[b.id] = done / whole
	var hold := 1.0 - 0.6 * speed / STREAM_FAST
	var want := way * STREAM_V + (at - b.p) * 14.0
	b.v.y += G * h * hold                                     # the water bears it
	b.v += (want - b.v) * minf(1.0, 9.0 * hold * h)


## The monkey on its vine (spec.vine): it hangs, swings and is knocked about like a ball on a string that gives a
## little. Far enough out it takes a banana, one a swing; when both bunches are gone there are new ones.
func _vine(h: float) -> void:
	monkey_v.y -= G * h
	monkey_v *= exp(-0.9 * h)
	monkey_p += monkey_v * h
	var d := monkey_p - vine_at
	var dist := maxf(d.length(), 0.01)
	var n := d / dist
	var l := clampf(dist, vine_len * 0.8, vine_len)
	if l != dist:
		var out := monkey_v.dot(n)
		if (dist > vine_len and out > 0.0) or (dist < l and out < 0.0):
			monkey_v -= out * n
	var ang := Vector2(0, -1).angle_to(n)
	var top := deg_to_rad(VINE_MAX)
	if absf(ang) > top:
		n = Vector2(0, -1).rotated(signf(ang) * top)
		var way := Vector2(-n.y, n.x) * signf(ang)
		monkey_v -= 1.3 * maxf(0.0, monkey_v.dot(way)) * way
	monkey_p = vine_at + n * l
	if absf(ang) < deg_to_rad(12.0):
		_monkey_back = true
	elif absf(ang) > deg_to_rad(BANANA_AT) and _monkey_back:
		_monkey_back = false
		var side := 1 if ang > 0.0 else 0
		if bananas[side] > 0:
			bananas[side] -= 1
			_event("banana", side)
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var e := b.p - monkey_p
		var gap := e.length()
		if gap >= Table.BALL_R + MONKEY_R or gap < 1e-6:
			continue
		var m := e / gap
		b.p = monkey_p + m * (Table.BALL_R + MONKEY_R)
		var vn := (b.v - monkey_v).dot(m)
		if vn >= 0.0:
			continue
		var j := -1.45 * vn / (1.0 + 1.0 / MONKEY_M)
		b.v += j * m
		monkey_v -= j / MONKEY_M * m
		if -vn > 60.0 and _ready("monkey", 0.25):
			_event("monkey", 0)


## The web (spec.web): every ball that crosses it slows down, a slow one sticks. The spider runs to it and
## throws it at one flipper or the other, never twice the same way, and for a moment it can't be caught again.
func _web(h: float, real: float) -> void:
	for id in web_free.keys():
		web_free[id] -= real
		if web_free[id] <= 0.0:
			web_free.erase(id)
	if web_ball != null:
		if web_ball not in balls or web_ball.state != "play" or web_ball.layer != 0:
			web_ball = null
			return
		web_ball.p = web_p
		web_ball.v = Vector2.ZERO
		web_t += real
		if web_t >= WEB_HOLD:
			var at := Vector2(rng.randf_range(16.3, 18.8) if rng.randf() < 0.5 else rng.randf_range(29.2, 31.7), 18.0)
			web_ball.v = (at - web_p).normalized() * WEB_THROW * rng.randf_range(0.9, 1.1)
			web_free[web_ball.id] = 1.5
			web_ball = null
			_event("webthrow", 0)
		return
	for b in balls:
		if b.state != "play" or b.layer != 0 or web_free.has(b.id):
			continue
		var d := b.p.distance_to(web_c)
		if d >= web_r:
			continue
		b.v *= exp(-WEB_DRAG * h)
		if d < web_r - 1.0 and b.v.length() < WEB_CATCH:
			web_ball = b
			web_p = b.p
			web_t = 0.0
			_event("web", 0)
			return


## The belt (spec.belt): the counter is solid, its plates go round on the edge (the sense of a clock). A knock on
## the counter takes the plate that is passing there; the kitchen, at the far end, fills the empty places again.
func _belt(h: float) -> void:
	var was := belt_s
	belt_s = fposmod(belt_s + belt_v * h, belt_len)
	var step := belt_len / plates.size()
	var kitchen := belt_a.distance_to(belt_b) + PI * belt_r * 0.5
	for i in plates.size():
		if not plates[i] and fposmod(was + i * step - kitchen, belt_len) > belt_len * 0.5 and fposmod(belt_s + i * step - kitchen, belt_len) < belt_len * 0.5:
			plates[i] = true
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var c := Geometry2D.get_closest_point_to_segment(b.p, belt_a, belt_b)
		var d := b.p - c
		var dist := d.length()
		var reach := Table.BALL_R + belt_r
		if dist >= reach or dist < 1e-6:
			continue
		var n := d / dist
		b.p = c + n * reach
		var vn := b.v.dot(n)
		if vn >= 0.0:
			continue
		b.v -= 1.5 * vn * n
		# the moving edge drags a ball that lies on it along, so none can rest on its round top
		b.v += Vector2(n.y, -n.x) * minf(-vn, 20.0) * 0.3
		if -vn > 45.0 and _ready("plate", 0.15):
			_take_plate(belt_at(b.p))


## How far round the belt the point nearest to `p` is: from the foot of its left side, up, over and down.
func belt_at(p: Vector2) -> float:
	var ax := belt_b - belt_a
	var l := ax.length()
	var u := ax / l
	var left := Vector2(-u.y, u.x)
	var t := (p - belt_a).dot(u)
	var side := (p - belt_a).dot(left)
	if t > l:
		return l + belt_r * Vector2(left).angle_to(p - belt_b) * -1.0
	if t < 0.0:
		return 2.0 * l + PI * belt_r + belt_r * fposmod(-(-left).angle_to(p - belt_a), TAU)
	return t if side > 0.0 else 2.0 * l + PI * belt_r - t


## The point `inner` cm in from the edge at `s` cm round the belt.
func belt_point(s: float, inner := 0.0) -> Vector2:
	var ax := belt_b - belt_a
	var l := ax.length()
	var u := ax / l
	var left := Vector2(-u.y, u.x)
	var r := belt_r - inner
	s = fposmod(s, belt_len)
	if s < l:
		return belt_a + u * s + left * r
	s -= l
	if s < PI * belt_r:
		return belt_b + left.rotated(-s / belt_r) * r
	s -= PI * belt_r
	if s < l:
		return belt_b - u * s - left * r
	return belt_a + (-left).rotated(-(s - l) / belt_r) * r


func _take_plate(at: float) -> void:
	var best := -1
	var gap := PLATE_REACH
	for i in plates.size():
		var d := absf(wrapf(belt_s + i * belt_len / plates.size() - at, -belt_len * 0.5, belt_len * 0.5))
		if plates[i] and d < gap:
			gap = d
			best = i
	if best >= 0:
		plates[best] = false
		_event("plate", best)


## The moles (spec.moles): one comes up at a time, never the same twice running and never under a ball, looks
## round for a few seconds and goes back down. A hit sends it down at once.
func _moles(h: float) -> void:
	mole_t -= h
	if mole < 0:
		mole_h = maxf(0.0, mole_h - h / MOLE_MOVE)
		if mole_t > 0.0:
			return
		var free: Array[int] = []
		for i in moles.size():
			if i != mole_last and balls.all(func(b): return b.state != "play" or b.layer != 0 or b.p.distance_to(moles[i]) > MOLE_R + Table.BALL_R + 0.5):
				free.append(i)
		if free.is_empty():
			return
		mole = free[rng.randi() % free.size()]
		mole_last = mole
		mole_hit = false
		mole_h = 0.0
		mole_t = rng.randf_range(MOLE_UP.x, MOLE_UP.y)
		return
	mole_h = minf(1.0, mole_h + h / MOLE_MOVE)
	if mole_t <= 0.0:
		_mole_down()
		return
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - moles[mole]
		var dist := d.length()
		var reach := Table.BALL_R + MOLE_R
		if dist >= reach or dist < 1e-6:
			continue
		var n := d / dist
		b.p = moles[mole] + n * reach
		var vn := b.v.dot(n)
		if vn >= 0.0:
			continue
		b.v -= 1.5 * vn * n
		if -vn > 30.0:
			_event("mole", mole)
			mole_hit = true
			_mole_down()
			return


func _mole_down() -> void:
	mole = -1
	mole_t = rng.randf_range(MOLE_GAP.x, MOLE_GAP.y)


## The gliding target (spec.duck): slowest at both ends of its way, never still for long.
func _glide(h: float) -> void:
	_duck_t += h
	duck_p = _duck_a.lerp(_duck_b, 0.5 - 0.5 * cos(_duck_w * _duck_t))
	duck_v = (_duck_b - _duck_a) * 0.5 * _duck_w * sin(_duck_w * _duck_t) / SPEED   # as the ball feels it


func _hit_duck() -> void:
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - duck_p
		var dist := d.length()
		var reach := Table.BALL_R + DUCK_R
		if dist >= reach or dist < 1e-6:
			continue
		var n := d / dist
		b.p = duck_p + n * reach
		var vn := (b.v - duck_v).dot(n)
		if vn >= 0.0:
			continue
		b.v -= 1.5 * vn * n
		if -vn > 50.0 and _ready("duck", 0.3):
			duck_flash = 0.5
			_event("duck", 0)


## The captive ball (spec.captive): it only moves along its lane. A ball in play gives it its push, as
## between two balls; it slows on the way up, scores the mark it got to, or the bell, and rolls back.
func _captive(h: float) -> void:
	var was := cap_v
	if cap_s > 0.0 or cap_v > 0.0:
		cap_v -= G * cap_pull * cap_dir.y * h
		cap_s += cap_v * h
		if cap_s >= cap_len:
			cap_s = cap_len
			if cap_v > 0.0:
				cap_v *= -0.3
				bell_flash = 0.6
				_event("bell", 0)
		elif was > 0.0 and cap_v <= 0.0:
			_captive_mark()
		if cap_s <= 0.0:
			cap_s = 0.0
			cap_v = -cap_v * 0.2 if cap_v < -30.0 else 0.0
	for b in balls:
		if b.state != "play" or b.layer != 0:
			continue
		var d := b.p - (cap_a + cap_dir * cap_s)
		var dist := d.length()
		if dist >= Table.BALL_R * 2.0 or dist < 1e-6:
			continue
		var n := d / dist
		b.p += n * (Table.BALL_R * 2.0 - dist)
		var k := cap_dir.dot(n)
		var vn := b.v.dot(n) - cap_v * k
		if vn >= 0.0:
			continue
		# at rest it can only go up the lane: hit any other way it stands like a post
		var free := cap_s > 0.0 or k < 0.0
		var imp := -1.9 * vn / (1.0 + (k * k / CAP_MASS if free else 0.0))
		b.v += n * imp
		if free:
			cap_v -= k * imp / CAP_MASS
		if -vn > 40.0:
			_event("clack", 0, -vn)


func _captive_mark() -> void:
	var m := int(cap_s / cap_len * (CAP_MARKS + 1))
	if m > 0:
		_event("captive", m)


## Sensor lines: fire when the ball's centre crosses one this substep.
func _cross(b: Ball, from: Vector2, s: Table.Sensor) -> void:
	var r := b.p - from
	var q := s.b - s.a
	var den := r.cross(q)
	if absf(den) < 1e-9:
		return
	var w := s.a - from
	var u := w.cross(q) / den
	var v := w.cross(r) / den
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return
	var up := b.v.y > 0.0
	match s.kind:
		"lane":
			if not up:
				_event("lane", s.id)
		"loop":
			_event("loop", s.id)
		"turn":
			if up:
				b.turn = s.id
				b.turn_t = t
			else:
				if b.turn == 1 - s.id and t - b.turn_t < TURN_MAX:
					_event("loop", s.id)
				b.turn = -1
		"skillshot":
			_event("skillshot", s.id)
		"cuplane":
			if up:
				_event("cuplane", s.id)
		"deckloop":
			if up:
				_event("deckloop", s.id)
		"spinner":
			var spins := int(absf(b.v.y) / 28.0) + 1
			spinner_spin = absf(b.v.y) * 0.25 * (1.0 if up else -1.0)
			_event("spinner", 0, spins)
		"orbit":
			if up:
				_event("orbit", s.id)
		"ramp":
			# into the ramp means along its mouth's direction (up the table on most ramps; a
			# ramp can also open sideways)
			var rr: Table.Ramp = table.ramps[s.id]
			var rd := Vector2(rr.pts[2].x - rr.pts[0].x, rr.pts[2].y - rr.pts[0].y)
			up = b.v.dot(rd) > 0.0
			if up and b.layer == 0:
				b.layer = s.id + 1
				b.ramp_i = 0
				b.ramp_d = 0.0
				b.ramp_back = false
				_event("ramp_enter", s.id)
			elif not up and b.layer == s.id + 1 and b.ramp_d < RAMP_WALL_NEAR:
				# (further along, it's the ramp's own return passing high over its mouth: LE COBRA)
				b.layer = 0
				b.z = 0.0
				if b.ramp_back and b.ramp_d < 3.0:
					# a two-way ramp ridden from its far end comes out of the mouth: made
					_event("ramp", s.id)
				else:
					_event("ramp_fail", s.id)
				b.ramp_back = false
		"ramp_back":
			# a two-way ramp's far end: into it means against the way its end points
			var rb: Table.Ramp = table.ramps[s.id]
			var n := rb.pts.size()
			var ed := Vector2(rb.pts[n - 1].x - rb.pts[n - 3].x, rb.pts[n - 1].y - rb.pts[n - 3].y)
			if b.v.dot(ed) < 0.0 and b.layer == 0:
				b.layer = s.id + 1
				b.ramp_i = n - 2
				b.ramp_d = rb.length()
				b.ramp_back = true
				_event("ramp_enter", s.id)
		"outlane":
			if not up:
				if s.id == 0 and kickback and not tilted:
					b.v = kick_v
					_kick_place(b, false)
					kickback = false
					kick_flash = 0.25
					_event("kickback", 0)
				elif s.id == 1 and kickback_r and not tilted:
					b.v = Vector2(-kick_v.x, kick_v.y)
					_kick_place(b, true)
					kickback_r = false
					kick_flash_r = 0.25
					_event("kickback", 1)
				else:
					_event("outlane", s.id)
		"inlane":
			if not up:
				_event("inlane", s.id)


## Ramps and the saucer move the ball outside the physics.
func _special(b: Ball, dt: float) -> void:
	match b.state:
		"locked":
			if table.lock_vertical and b.in_tube:
				if table.lock_feed >= 0 and b.hold > 0.0 and b.hold < LOCK_LIFT:
					b.lz = table.ramps[table.lock_feed].pts[0].z   # shot up to the tube's top
				b.ls = move_toward(b.ls, b.lz, (40.0 if b.hold > 0.0 else 22.0) * dt)
				_lock_place(b)
			if b.hold > 0.0:     # released: out of the scoop one after the other
				b.hold -= dt
				if b.hold <= 0.0 and b.in_tube and table.lock_feed >= 0:
					_lock_feed(b)
				elif b.hold <= 0.0:
					b.state = "play"
					b.in_tube = false
					b.z = 0.0
					b.p = table.scoop + table.scoop_kick.normalized() * 1.6
					b.v = table.scoop_kick
					_event("eject", 0)
		"lift":
			_lift_step(b, dt)
		"held":
			b.hold -= dt
			b.z = -0.7
			if b.hold <= 0.0:
				b.state = "play"
				b.z = 0.0
				if b.hole >= 0:
					# never twice the same kick, and not back into the same hole at once: a ball the slings
					# sent back up fell in the same hole for ever
					b.v = Board.v2(table.spec.holes[b.hole].kick).rotated(rng.randf_range(-HOLE_SPREAD, HOLE_SPREAD)) * rng.randf_range(0.9, 1.1)
					_cool["hole%d" % b.id] = 0.7
					_cool["hole%d_%d" % [b.id, b.hole]] = 4.0
					b.hole = -1
				else:
					b.p = table.scoop + table.scoop_kick.normalized() * 1.6
					b.v = table.scoop_kick
				_event("eject", 0)
		"door":
			b.hold -= dt
			b.z = -2.0
			if b.hold <= 0.0:
				# up through the hidden lane and out onto le zinc's descent
				var r: Table.Ramp = table.ramps[table.door_ramp]
				var bi := 0
				for i in r.pts.size():
					if Vector2(r.pts[i].x, r.pts[i].y).distance_to(table.door_out) < Vector2(r.pts[bi].x, r.pts[bi].y).distance_to(table.door_out):
						bi = i
				var a := r.pts[bi]
				var c := r.pts[mini(bi + 2, r.pts.size() - 1)]
				b.state = "play"
				b.layer = r.layer
				b.ramp_i = bi
				b.ramp_d = r.cum[bi]
				b.p = Vector2(a.x, a.y)
				b.z = a.z
				b.v = Vector2(c.x - a.x, c.y - a.y).normalized() * 70.0
				_event("door_out", 0)
		"play":
			if door_t > 0.0 and b.layer == 0 and table.has_door and table.door_zone.has_point(b.p):
				b.state = "door"
				b.hold = 1.3
				b.v = Vector2.ZERO
				b.p = table.door_zone.get_center()
				_event("door", 0)
				return
			# a ball at rest anywhere but on the plunger: in the start lane's column too, above its
			# wall's top (a weak launch there must never stay put; CARREFOUR, 2026-12-20)
			var in_shooter := b.p.x >= Table.PLAY_W and b.p.y <= float(table.spec.get("shooter_top", 999.0)) + 1.0
			if b.v.length() < 4.0 and not in_shooter and not _on_raised_flipper(b):
				b.still += dt
				if b.still > 3.0:
					# ball search: the machine fires its coils until the ball moves
					b.still = 0.0
					b.v = Vector2(50.0 if frame % 2 == 0 else -50.0, 90.0)
					_event("search", 0)
			else:
				b.still = 0.0
			if not holes.is_empty() and b.layer == 0 and b.v.length() < HOLE_SPEED and _cool.get("hole%d" % b.id, 0.0) <= 0.0:
				for k in holes.size():
					var hp := Board.v2(table.spec.holes[k].p)
					if b.p.distance_to(hp) < HOLE_CATCH and _cool.get("hole%d_%d" % [b.id, k], 0.0) <= 0.0 and not balls.any(func(o): return o != b and o.hole == k):
						b.state = "held"
						b.hole = k
						b.hold = 0.7
						b.v = Vector2.ZERO
						b.p = hp
						_event("hole", k)
						return
			if table.has_scoop and b.layer == 0 and b.p.distance_to(table.scoop) < Table.SCOOP_R and b.v.length() < Table.SCOOP_MAX_SPEED:
				line_used = true
				if not table.lock_slots.is_empty() and not multiball:
					_lock_ball(b)
					return
				b.state = "held"
				b.hold = 1.4
				b.p = table.scoop
				b.v = Vector2.ZERO
				_event("scoop", 0)


func _on_raised_flipper(b: Ball) -> bool:
	for f in flippers:
		if f.held and f.layer == b.layer and b.p.distance_to(f.pivot) < f.len + 3.0:
			return true
	return false


func _ready(key: String, cool: float) -> bool:
	if _cool.get(key, 0.0) > 0.0:
		return false
	_cool[key] = cool
	return true


## The espresso machine sinks (open) or rises back (closed); a ball cannot be inside it when it
## rises, as any ball over the open door drops through.
func _set_door(open: bool) -> void:
	door_t = DOOR_TIME if open else 0.0
	for s in table.segs:
		if s.kind == "espresso":
			s.active = not open


## Multi-stage boards and diverters: what each rules event does to the board.
func _board_hooks(kind: String, id: int) -> void:
	for i in table.toggles.size():
		var on: String = table.toggles[i].on
		if on == kind or on == "%s:%d" % [kind, id]:
			_toggle_wait[i] = true
			_flip_toggle(i)
	if table.stages.is_empty():
		return
	var st: Dictionary = table.stages[stage - 1]
	if not kind in String(st.what).split("+"):
		return
	stage_hits += 1
	if stage_hits < int(st.goal):
		if kind != "bumper":
			say(st.name, "%d MORE" % (int(st.goal) - stage_hits), 1.0)
		return
	stage_hits = 0
	if stage < table.stages.size():
		stage += 1
		add_score(SCORES.stage)
		_count("stage")
		say(table.stages[stage - 1].name, table.stages[stage - 1].sub, 3.0)
	else:
		stage = 1
		add_score(SCORES.tournee)
		_count("tournee")
		say("TOURNÉE GÉNÉRALE", _fmt(SCORES.tournee), 3.0)
	_event("stage", stage)
	_apply_stage()


## Sets the board's parts for the current stage. A part coming back over a ball waits for it.
func _apply_stage() -> void:
	_stage_wait = false
	for e in table.stage_segs:
		var s: Table.Seg = e[0]
		var want: bool = stage >= e[1] and stage <= e[2]
		if want and not s.active and (_ball_near_seg(s, 0.4) or _ball_inside(e[4])):
			_stage_wait = true
			continue
		s.active = want
	if not table.upper.is_empty():
		var u: Dictionary = table.upper
		var want: bool = stage >= u.lo and stage <= u.hi
		var f: Flipper = flippers[2]
		if want and f.pivot != u.pivot:
			var near := false
			for b in balls:
				near = near or b.p.distance_to(u.pivot) < u.len + Table.BALL_R + 1.0
			if near:
				_stage_wait = true
			else:
				f.pivot = u.pivot
				f.a = f.rest
				f.w = 0.0
		elif not want:
			f.pivot = Vector2(-500.0, -500.0)


## A ball (in the saucer, say) inside a closed outline that is about to stand up again.
func _ball_inside(poly: PackedVector2Array) -> bool:
	if poly.is_empty():
		return false
	for b in balls:
		if b.layer == 0 and Geometry2D.is_point_in_polygon(b.p, poly):
			return true
	return false


func _ball_near_seg(s: Table.Seg, pad: float) -> bool:
	for b in balls:
		if b.layer == 0 and Geometry2D.get_closest_point_to_segment(b.p, s.a, s.b).distance_to(b.p) < s.r + Table.BALL_R + pad:
			return true
	return false


## A diverter flap swings to its other angle, unless a ball is in its sweep (it waits).
func _flip_toggle(i: int) -> void:
	var tg: Dictionary = table.toggles[i]
	for b in balls:
		if b.layer == 0 and b.p.distance_to(tg.pivot) < tg.len + Table.BALL_R + 0.5:
			return
	_toggle_wait[i] = false
	toggle_b[i] = not toggle_b[i]
	_set_toggle(i)
	_event("toggle", i)


func _set_toggle(i: int) -> void:
	var segs: Array = table.toggles[i].segs
	segs[0].active = not toggle_b[i]
	segs[1].active = toggle_b[i]


## The crate stack: up walls in the saucer, down (blown away) opens the cellar.
func _set_crates(up: bool) -> void:
	crates_up = up
	crate_hits = 0
	for s in table.segs:
		if s.kind == "crate":
			s.active = up


## A trigger shot for the crates: enough of them and the stack blows up.
func _crate_progress(kind: String) -> void:
	if not table.has_crates or not crates_up or not kind in table.crate_trigger.split("+"):
		return
	crate_hits += 1
	if crate_hits >= table.crate_goal:
		_set_crates(false)
		add_score(SCORES.blast)
		_count("blast")
		say("BOUM !", "THE CELLAR IS OPEN", 2.4)
		_event("blast", 0)
	elif kind != "drop":
		say("LES CAISSES", "%d MORE TO BLOW" % (table.crate_goal - crate_hits), 1.2)


## One flag per target of that kind on the table (a generated board's bank can hold 4).
func _blank(kind: String) -> Array:
	var n := 0
	for sg in table.segs:
		if sg.kind == kind:
			n = maxi(n, sg.id + 1)
	var out := []
	out.resize(n if n > 0 else 3)
	out.fill(false)
	return out


## Puts drop targets back up (all of them, or the ones given).
func _raise_drops(ids: Array = range(drops.size())) -> void:
	for s in table.segs:
		if s.kind == "drop" and s.id in ids:
			s.active = true
			drops[s.id] = false


## The targets of the same bank, knocked down together (Le Zinc: all of them).
func _bank_of(id: int) -> Array:
	for g in table.drop_groups:
		if id in g.ids:
			return g.ids
	return range(drops.size())


func _line_of(id: int) -> Dictionary:
	for g in table.drop_groups:
		if g.line and id in g.ids:
			return g
	return {}


func _row_of(id: int) -> bool:
	return table.drop_groups.any(func(g): return g.get("row", false) and id in g.ids)


## Targets one behind another in a lane that ends at a wall (a bank's `row`, LE XYLOPHONE): all down, they
## pay like any bank and come back up together once no ball is left among them.
func _row_rules() -> void:
	for g in table.drop_groups:
		if not g.get("row", false) or not g.ids.all(func(i): return drops[i]):
			continue
		var mids := []
		for s in table.segs:
			if s.kind == "drop" and s.id in g.ids:
				mids.append((s.a + s.b) * 0.5)
		if not balls.any(func(b): return b.state == "play" and b.layer == 0 and b.p.distance_to(Geometry2D.get_closest_point_to_segment(b.p, mids[0], mids[-1])) < 4.0):
			_raise_drops(g.ids)


## Targets one behind another down a lane, the scoop at its end (a bank's `line`): once the scoop
## has taken a ball they come back up, never over a ball and never during multiball.
func _line_rules() -> void:
	if not line_used or multiball:
		return
	for g in table.drop_groups:
		if not g.line:
			continue
		var front := Vector2.INF
		for s in table.segs:
			if s.kind == "drop" and s.id == g.ids[0]:
				front = (s.a + s.b) * 0.5
		for b in balls:
			if b.state == "held" or (b.state == "locked" and b.hold >= 0.0):
				return
			if b.state == "play" and b.layer == 0 and b.p.distance_to(Geometry2D.get_closest_point_to_segment(b.p, front, table.scoop)) < 4.0:
				return
		_raise_drops(g.ids)
		_event("line_up", 0)
	line_used = false


func _nudge(dir: Vector2) -> void:
	for b in balls:
		if b.state == "play" and b.p.x < Table.PLAY_W:
			b.v += dir.normalized() * NUDGE
	_event("nudge", 0)
	if tilted:
		return
	if tilt_meter > 1.1:
		warnings += 1
		if warnings >= 3:
			tilted = true
			for f in flippers:
				f.held = false
			say("TILT", "", 4.0)
			_event("tilt", 0)
		else:
			say("DANGER", "", 1.2)
			_event("warning", warnings)
	tilt_meter += 1.0


func _lane_change(dir: int) -> void:
	if skill_lane >= 0 and skill_sensor:
		return
	if skill_lane >= 0:
		skill_lane = posmod(skill_lane + dir, lane_n)
		return
	var l: Array = lanes.duplicate()
	for i in lane_n:
		lanes[i] = l[posmod(i - dir, lane_n)]


# ---------------------------------------------------------------- rules

func _rules(dt: float) -> void:
	tilt_meter = maxf(0.0, tilt_meter - 0.5 * dt)
	if state == "bonus":
		bonus_t -= dt
		if bonus_t <= 0.0:
			_after_bonus()
		return
	if state != "play":
		return
	lap_t = maxf(0.0, lap_t - dt)
	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0
	if order >= 0:
		order_t -= dt
		if order_t <= 0.0:
			say(orders[order].name, "TOO LATE", 2.0)
			order = -1
			_event("order_fail", 0)
	if _stage_wait:
		_apply_stage()
	for i in _toggle_wait.size():
		if _toggle_wait[i]:
			_flip_toggle(i)
	if crate_rebuild > 0.0:
		crate_rebuild -= dt
		if crate_rebuild <= 0.0:
			for b in balls:
				if b.p.distance_to(table.crates_c) < table.crates_half + Table.BALL_R * 2.0:
					crate_rebuild = 0.2      # not over a ball: wait for it to leave
			if crate_rebuild <= 0.0:
				_set_crates(true)
				say("LES CAISSES", "STACKED AGAIN", 1.4)
				_event("crates_up", 0)
	if door_t > 0.0:
		door_t -= dt
		if door_t <= 0.0:
			_set_door(false)
			say("LA PORTE", "SE REFERME", 1.4)
			_event("door_close", 0)
	for ev in events.duplicate():
		_on(ev[0], ev[1], ev[2])
	if ball_save > 0.0 and ball_save_armed:
		ball_save -= dt
	# end of ball
	if balls_live() == 0:
		_end_of_ball()


func _skill_check(kind: String, id: int) -> void:
	if skill_lane < 0:
		return
	if (kind == "lane" and id == skill_lane and not skill_sensor) or kind == "skillshot":
		add_score(SCORES.skill)
		say("SKILL SHOT", _fmt(SCORES.skill), 2.0)
		_event("skill", 0)
	skill_lane = -1


func _on(kind: String, id: int, value: float) -> void:
	if kind == "sling":
		sling_run += 1
	elif kind not in ["clack", "rubber", "flip", "unflip"]:
		sling_run = 0
	if clock and not tilted:
		_tick(kind)
	if tilted:
		if kind == "drain":
			_drain(id)
		return
	if kind in ["bumper", "sling", "lane", "spinner", "standup", "drop", "ramp_enter", "scoop", "orbit", "inlane", "outlane", "skillshot"]:
		_skill_check(kind, id)
	_board_hooks(kind, id)
	match kind:
		"plunge":
			ball_save_armed = true
		"bumper":
			add_score(SCORES.bumper)
			_count("bumper")
			_order_progress("bumper", 1)
		"pin":
			add_score(SCORES.pin)
			_count("pin")
			pins[id] = true
			if pins.all(func(x): return x):
				pins.fill(false)
				add_score(SCORES.strike)
				_count("strike")
				say("STRIKE", _fmt(SCORES.strike), 2.0)
				_event("strike", 0)
		"surface":
			_count("surface")
			if not multiball:
				say("SURFACE", "EVERYTHING COUNTS DOUBLE", 2.0)
		"plunge_down":
			_count("plouf")
			say("PLOUF !", "", 1.2)
		"palm":
			palm_flash = 0.6
			add_score(SCORES.palm)
			_count("palm")
			if nuts > 0:
				nuts -= 1
				_event("nut", nuts)
				if nuts == 0:
					nuts_t = NUT_BACK
					add_score(SCORES.nuts)
					_count("nuts")
					say("NOIX DE COCO !", _worth(SCORES.nuts), 2.0)
					_event("nuts", 0)
		"hole":
			add_score(SCORES.hole)
			_count("hole")
			holes[id] = true
			if holes.all(func(x): return x):
				holes.fill(false)
				add_score(SCORES.holes)
				_count("holes")
				say("ALL HOLES", _fmt(SCORES.holes), 2.0)
				_event("holes", 0)
		"sail":
			add_score(SCORES.sail)
			_count("sail")
			mill_n += 1
			if mill_n >= GALE:
				mill_n = 0
				add_score(SCORES.gale)
				_count("gale")
				say("GRAND VENT", _fmt(SCORES.gale), 2.0)
				_event("gale", 0)
		"plate":
			add_score(SCORES.plate * (1 + id % 3))     # the dearer the plate's colour
			_count("plate")
			plate_n += 1
			if plate_n >= MEAL:
				plate_n = 0
				add_score(SCORES.meal)
				_count("meal")
				say("BON APPÉTIT", _fmt(SCORES.meal), 2.0)
				_event("meal", 0)
		"flock":
			add_score(SCORES.flock)
			_count("flock")
			say("20 MOUTONS... DODO !", _fmt(SCORES.flock), 2.0)
		"bat":
			add_score(SCORES.bat)
			_count("bat")
		"lives":
			add_score(SCORES.lives)
			_count("lives")
			say("PATTE DE VELOURS !", _fmt(SCORES.lives), 2.0)
		"puff":
			add_score(SCORES.puff * id)
			_count("puff")
		"croak":
			add_score(SCORES.croak)
			_count("croak")
			say("CROA !", _fmt(SCORES.croak), 2.0)
		"ant":
			add_score(SCORES.ant)
			_count("ant")
			ant_n += 1
			if ant_n >= ANTS:
				add_score(SCORES.picnic * food)
				_count("picnic")
				say("PIQUE-NIQUE SAUVÉ !", _fmt(SCORES.picnic * food), 2.2)
				_event("picnic", food)
				ant_n = 0
				food = FOOD
		"stolen":
			_count("stolen")
			if id <= 0:
				say("TOUT MANGÉ !", "", 1.8)
		"cuckoo":
			add_score(SCORES.cuckoo)
			_count("cuckoo")
			say("COUCOU !", _fmt(SCORES.cuckoo), 1.6)
		"splash":
			add_score(SCORES.splash * [1, 2, 5][id])
			_count("splash")
			dive_marks += DIVE_MARKS[id]
			if dive_marks >= PODIUM:
				dive_marks = 0
				add_score(SCORES.podium)
				_count("podium")
				say("LE PODIUM !", _fmt(SCORES.podium), 2.0)
				_event("podium", 0)
			else:
				say("NOTE : %d" % DIVE_MARKS[id], _fmt(SCORES.splash * [1, 2, 5][id]), 1.4)
		"pouch":
			add_score(SCORES.pouch)
			_count("pouch")
			roo_n += 1
			if roo_n >= ROO_TRIPS:
				roo_n = 0
				add_score(SCORES.leaps)
				_count("leaps")
				say("EN TROIS BONDS !", _fmt(SCORES.leaps), 2.0)
				_event("leaps", 0)
		"gulp":
			add_score(SCORES.gulp)
			_count("gulp")
			whale_n += 1
			if whale_n >= JONAS:
				whale_n = 0
				add_score(SCORES.jonas)
				_count("jonas")
				say("JONAS !", _fmt(SCORES.jonas), 2.0)
				_event("jonas", 0)
		"log":
			add_score(SCORES.log)
			_count("log")
		"flood":
			add_score(SCORES.flood)
			_count("flood")
			say("LE BARRAGE CÈDE !", _fmt(SCORES.flood), 2.0)
		"ride":
			add_score(SCORES.ride)
			_count("ride")
			say("BELLE DESCENTE !", _fmt(SCORES.ride), 2.0)
		"lodge":
			add_score(SCORES.lodge)
		"monkey":
			add_score(SCORES.monkey)
			_count("monkey")
		"banana":
			add_score(SCORES.banana)
			_count("banana")
			if bananas[0] + bananas[1] == 0:
				bananas = [BUNCH, BUNCH]
				add_score(SCORES.feast)
				_count("feast")
				say("QUEL RÉGIME !", _fmt(SCORES.feast), 2.0)
				_event("feast", 0)
		"web":
			add_score(SCORES.web)
			_count("web")
			web_n += 1
			if web_n >= WEBS:
				web_n = 0
				add_score(SCORES.webs)
				_count("webs")
				say("DANS LA TOILE", _fmt(SCORES.webs), 2.0)
				_event("webs", 0)
		"mole":
			add_score(SCORES.mole)
			_count("mole")
			mole_n += 1
			if mole_n >= MOLES:
				mole_n = 0
				add_score(SCORES.moles)
				_count("moles")
				say("TAUPE !", _fmt(SCORES.moles), 2.0)
				_event("moles", 0)
		"duck":
			add_score(SCORES.duck)
			_count("duck")
			duck_n += 1
			if duck_n >= DUCKS:
				duck_n = 0
				add_score(SCORES.ducks)
				_count("ducks")
				say("COIN COIN !", _fmt(SCORES.ducks), 2.0)
				_event("ducks", 0)
		"captive":
			cap_mark = id
			cap_show = 2.0
			add_score(SCORES.captive * id * id)
			_count("captive")
		"bell":
			cap_mark = CAP_MARKS
			cap_show = 2.0
			add_score(SCORES.bell)
			_count("bell")
			say("DING !", _fmt(SCORES.bell), 2.0)
		"sling":
			add_score(SCORES.sling)
			_count("sling")
		"lane":
			_count("lane")
			if lanes[id]:
				# rolling over a lit lane turns it off again (Guillaume, 2026-12-15: "the ball can
				# light up an item but also turn it off when it comes back over it")
				lanes[id] = false
				add_score(SCORES.lane)
			else:
				lanes[id] = true
				add_score(SCORES.lane_lit)
				if lanes.slice(0, lane_n).all(func(x): return x):
					lanes = [false, false, false, false]
					if mult < 5:
						mult += 1
						say(Looks.word(table.spec), "BONUS X%d" % mult, 2.0)
					else:
						add_score(50000)
						say(Looks.word(table.spec), _fmt(50000), 2.0)
					_event("cafe", mult)
		"spinner":
			var n := int(value)
			add_score(SCORES.spin * n)
			_count("spin", n)
			_order_progress("spin", n)
		"loop":
			# laps in a row are worth more and more: the small loop hands the ball to the other flipper,
			# which can send it straight back round
			laps = mini(laps + 1, LAPS_MAX) if lap_t > 0.0 else 1
			lap_t = LAP_TIME
			add_score(SCORES.loop * laps)
			_count("loop")
			_order_progress("orbit", 1)
			_flow_lock()
			_combo()
			say("LE TOUR" if laps == 1 else "LAP %d" % laps, _worth(SCORES.loop * laps), 1.0)
		"cuplane":
			add_score(SCORES.cuplane)
			_count("cuplane")
			say("AUX TASSES", _fmt(SCORES.cuplane), 1.0)
		"deck":
			add_score(SCORES.deck)
			_count("deck")
			_combo()
			say("LA MEZZANINE", _fmt(SCORES.deck), 1.4)
		"bottle":
			add_score(SCORES.bottle)
			_count("bottle")
			if bottles.size() != table.deck.get("bottles", []).size():
				bottles = []
				for k in table.deck.get("bottles", []).size():
					bottles.append(false)
			if id < bottles.size():
				bottles[id] = true
			if not bottles.is_empty() and bottles.all(func(x): return x):
				for k in bottles.size():
					bottles[k] = false
				add_score(SCORES.champagne)
				_count("champagne")
				say("CHAMPAGNE", _fmt(SCORES.champagne), 2.0)
				_event("champagne", 0)
		"deckloop":
			add_score(SCORES.deckloop)
			_count("deckloop")
			_combo()
			say("LE BALCON", _fmt(SCORES.deckloop), 1.2)
		"deck_drain":
			say("L'ESCALIER", "DOWN THE STAIRS", 1.0)
		"orbit":
			_crate_progress("orbit")
			add_score(SCORES.orbit)
			_count("orbit")
			_order_progress("orbit", 1)
			_flow_lock()
			if multiball and table.ramps.is_empty():
				_jackpot()
			else:
				_combo()
		"disc":
			add_score(SCORES.disc)
			_count("disc")
		"standup":
			add_score(SCORES.standup)
			_count("standup")
			_order_progress("standup", 1)
			if table.has_disc:
				disc_to = -disc_to
				_event("disc_flip", 0)
			_crate_progress("standup")
			standups[id] = true
			if standups.all(func(x): return x):
				standups = _blank("standup")
				if kickback and (kickback_r or not has_kick_r):
					add_score(25000)
					say("LA CARTE", _fmt(25000), 1.6)
				else:
					kickback = true
					kickback_r = has_kick_r
					say("KICKBACKS" if has_kick_r else "KICKBACK", "ARE LIT" if has_kick_r else "IS LIT", 1.6)
				_event("carte", 0)
		"drop":
			add_score(SCORES.drop)
			_count("drop")
			drops[id] = true
			_order_progress("drop", 1)
			_crate_progress("drop")
			var line := _line_of(id)
			if not line.is_empty():
				# the last one of a guarded lane: the scoop behind them is open until it takes a ball
				if line.ids.all(func(i): return drops[i]):
					add_score(SCORES.bank)
					_count("line")
					say("THE WAY IS OPEN", "LOCK THE BALL" if not multiball else _fmt(SCORES.bank), 2.0)
					_event("line", 0)
					_crate_progress("bank")
			elif _bank_of(id).all(func(i): return drops[i]):
				add_score(SCORES.bank)
				_count("bank")
				if not _row_of(id):           # a row comes back up when the ball has left its lane (_row_rules)
					_raise_drops(_bank_of(id))
				if not multiball and not lock_lit and table.has_scoop and table.lock_slots.is_empty():
					lock_lit = true
					say("CROISSANTS", "LOCK IS LIT", 2.0)
				else:
					say("CROISSANTS", _worth(SCORES.bank), 1.6)
				if zip_time > 0.0:
					zip_t = zip_time
					_count("zip")
					say("ZIP !", "NOTHING GETS THROUGH", 2.0)
					_event("zip", 0)
				_event("bank", 0)
				_crate_progress("bank")
				_board_hooks("bank", 0)
		"ramp_enter":
			pass
		"ramp":
			_count("ramp")
			_order_progress("ramp", 1)
			_crate_progress("ramp")
			_flow_lock()
			if multiball:
				_jackpot()
			else:
				_combo()
				# the steel bar top up the middle is the harder climb: it pays double
				var base: int = SCORES.ramp * (2 if id == 1 else 1)
				add_score(base * maxi(1, combo))
				if combo >= 2:
					say("COMBO X%d" % combo, _worth(base * combo), 1.4)
				elif id == 1:
					say("LE ZINC" if not table.has_up else "RAMPE", _worth(base), 1.4)
		"inlane":
			add_score(SCORES.inlane)
		"outlane":
			add_score(SCORES.outlane)
		"scoop":
			_count("scoop")
			add_score(SCORES.scoop)
			_order_progress("scoop", 1)
			if id == 1:
				return      # a ball stored in the lock (_lock_ball says so itself)
			if table.has_crates and not crates_up and crate_rebuild <= 0.0:
				add_score(SCORES.cellar)
				_count("cellar")
				say("LA CAVE", _fmt(SCORES.cellar), 2.2)
				crate_rebuild = 2.5   # after the saucer lets go
			_scoop_award()
			caisse += 1
			if caisse % CAISSE_BURST_EVERY == 0 and door_t <= 0.0:
				add_score(SCORES.burst)
				_count("burst")
				if table.has_door:
					say("CAISSE PLEINE", "A SECRET DOOR OPENS", 2.6)
					_set_door(true)
				else:
					say("CAISSE PLEINE", _fmt(SCORES.burst), 2.6)   # coins fly; no secret door here
				_event("burst", 0)
			elif door_t <= 0.0:
				say("LA CAISSE", "%d MORE TO BURST IT" % (CAISSE_BURST_EVERY - caisse % CAISSE_BURST_EVERY), 1.4)
		"door":
			_count("door")
			add_score(SCORES.door)
			say("PASSAGE SECRET", _fmt(SCORES.door), 2.6)
			_set_door(false)
		"drain":
			_drain(id)


## A generated board with no drop targets lights the lock after three ramps or orbits (never on a
## board without a saucer: nothing there could lock a ball).
func _flow_lock() -> void:
	if not table.has_scoop or table.spec.is_empty() or not table.spec.get("banks", []).is_empty() or multiball or lock_lit:
		return
	flow_shots += 1
	if flow_shots >= 3:
		flow_shots = 0
		lock_lit = true
		say("LOCK IS LIT", "AT THE TILL", 2.0)
		_event("lock_lit", 0)


func _combo() -> void:
	combo = combo + 1 if combo_t > 0.0 else 1
	combo_t = COMBO_TIME


func _scoop_award() -> void:
	if lock_lit and not multiball:
		lock_lit = false
		locks += 1
		if locks >= 3:
			locks = 0
			_start_multiball()
		else:
			say("BALL %d LOCKED" % locks, "", 2.0)
			_event("lock", locks)
	elif extra_ball_lit:
		extra_ball_lit = false
		extra_balls += 1
		say("EXTRA BALL", "", 2.5)
		_event("extra_ball", 0)
	elif order < 0:
		order = order_next
		order_t = ORDER_TIME
		order_count = 0
		say(orders[order].name, orders[order].hint, 2.5)
		_event("order", order)
	else:
		say("LA CAISSE", _fmt(SCORES.scoop), 1.2)


func _order_progress(what: String, n: int) -> void:
	if order < 0 or orders[order].what != what:
		return
	order_count += n
	if order_count >= orders[order].goal:
		var o: Dictionary = orders[order]
		var award: int = o.award * (1 + orders_total / 4)
		add_score(award)
		say(o.name, "SERVED  " + _fmt(award), 2.5)
		orders_done[order] = true
		orders_total += 1
		_count("order")
		_event("served", order)
		order = -1
		order_next = (order_next + 1) % orders.size()
		if orders_total % 4 == 0:
			add_score(500000)
			say("SERVICE COMPRIS", _fmt(500000), 3.0)
			orders_done = [false, false, false, false]
		if orders_total == 2:
			extra_ball_lit = true
			say("EXTRA BALL", "IS LIT AT THE TILL", 2.0)


## La Cafetiere (spec.lock): the ball is stored in the next place of the glass tube and a new one
## is served; the ball that takes the last place lets them all out of the scoop: multiball.
func _lock_ball(b: Ball) -> void:
	b.v = Vector2.ZERO
	_event("scoop", 1)
	if locks < table.lock_slots.size() - 1:
		b.state = "locked"
		b.hold = -1.0
		b.p = table.lock_slots[locks]
		b.z = table.lock_z
		if table.lock_vertical:
			# down the hole, under the board, and pushed up into the tube's foot: the balls
			# already stored ride up one place
			b.ls = table.lock_z - 4.0 * Table.BALL_R
			b.lz = table.lock_z
			b.in_tube = true
			_lock_place(b)
			for o in balls:
				if o != b and o.state == "locked" and o.hold < 0.0:
					o.lz += 2.0 * Table.BALL_R
		locks += 1
		say("BALL %d STORED" % locks, "LA CHEMINÉE" if table.spec.lock.get("chimney", false) else ("LE CORNET" if table.spec.lock.get("cone", false) else ("LE NID" if table.spec.lock.get("nest", false) else ("LE COQUILLAGE" if table.spec.lock.get("shell", false) else ("LA MAILLOCHE" if table.spec.lock.get("bars", false) else "LA CAFETIÈRE")))), 2.0)
		_event("lock", locks)
		_add_ball_in_lane(0.8)
		return
	b.state = "locked"
	b.hold = 1.0
	b.p = table.scoop
	b.z = -0.7
	var k := 0
	var stored: Array = balls.filter(func(o): return o.state == "locked" and o.hold < 0.0)
	# an upright tube lets its balls out at the foot: the lowest one first, each drops down out of
	# sight on its way back to the scoop
	stored.sort_custom(func(x, y): return x.lz < y.lz)
	if table.lock_feed >= 0:
		stored.reverse()     # out of the top onto the rail: the highest ball first
	for o in stored:
		k += 1
		o.hold = 1.0 + 0.9 * k
		if table.lock_vertical and table.lock_feed < 0:
			o.lz = table.lock_z - 6.0 * Table.BALL_R
	locks = 0
	_start_multiball(false)


## Guillaume, 2026-12-20 (ENSEMBLE): "when the multi-ball session starts, it shoots the balls up
## the tube one by one into the right rail": a released ball leaves the tube's top onto the feed
## rail (a ramp out of the block, running down into ramp 2's rail).
func _lock_feed(b: Ball) -> void:
	var nr: Table.Ramp = table.ramps[table.lock_feed]
	var p0 := nr.pts[0]
	var d := Vector2(nr.pts[2].x - p0.x, nr.pts[2].y - p0.y).normalized()
	b.state = "play"
	b.in_tube = false
	b.p = Vector2(p0.x, p0.y) + d * 0.5
	b.v = d * LOCK_FEED_V
	b.layer = nr.layer
	b.z = p0.z
	b.ramp_i = 0
	b.ramp_d = 0.5
	b.ramp_back = false
	_event("eject", 0)


## A ball in an upright lock tube, at height ls along it (Table.lock_tilt leans the tube toward
## Table.lock_lean, so the balls in it show from the player's camera).
func _lock_place(b: Ball) -> void:
	var t := deg_to_rad(table.lock_tilt)
	var off := b.ls - table.lock_z
	b.p = _lock_centre() + table.lock_lean * sin(t) * off
	b.z = table.lock_z + cos(t) * off


## Where an upright lock tube stands: the middle of the lock's places.
func _lock_centre() -> Vector2:
	var c := Vector2.ZERO
	for q in table.lock_slots:
		c += q
	return c / table.lock_slots.size()


## A new ball after a drain: the balls stored in the lock are still there.
func _restock_lock() -> void:
	for k in mini(locks, table.lock_slots.size()):
		var o := Ball.new()
		o.id = _next_ball_id
		_next_ball_id += 1
		o.state = "locked"
		o.hold = -1.0
		o.p = table.lock_slots[k]
		o.z = table.lock_z
		if table.lock_vertical:
			o.lz = table.lock_z + (locks - 1 - k) * 2.0 * Table.BALL_R
			o.ls = o.lz
			o.in_tube = true
			_lock_place(o)
		balls.append(o)


func _jackpot() -> void:
	add_score(jackpot)
	say("JACKPOT", _worth(jackpot), 2.5)
	jackpots += 1
	_count("jackpot")
	jackpot += 50000
	_event("jackpot", 0)


func _start_multiball(serve: bool = true) -> void:
	multiball = true
	jackpot = SCORES.jackpot
	ball_save = MB_BALL_SAVE
	ball_save_armed = true
	say("HAPPY HOUR", "JACKPOT ON THE LANE" if table.ramps.is_empty() else "JACKPOT ON THE RAMP", 3.0)
	_event("multiball", 0)
	if serve:
		_add_ball_in_lane(0.6)
		_add_ball_in_lane(1.6)


func _drain(id: int) -> void:
	_event("drained", id)
	if tilted:
		return
	if ball_save > 0.0 and ball_save_armed:
		_add_ball_in_lane(0.8)
		say("BALL SAVED", "", 1.5)
		_event("saved", 0)
		return
	if multiball and balls_live() <= 1:
		multiball = false
		say("LAST CALL", "HAPPY HOUR IS OVER", 2.0)


func _end_of_ball() -> void:
	balls.clear()
	var s := stats
	bonus_value = 0 if tilted else (s.get("bumper", 0) * 100 + s.get("ramp", 0) * 2000 + s.get("drop", 0) * 1000
		+ s.get("spin", 0) * 20 + s.get("lane", 0) * 200 + s.get("order", 0) * 10000) * mult
	if not tilted:
		say("BONUS %s" % _fmt(bonus_value), "X%d" % mult if mult > 1 else "", 2.2)
	state = "bonus"
	bonus_t = 2.4
	multiball = false
	order = -1


func _after_bonus() -> void:
	score += bonus_value
	state = "play"
	if extra_balls > 0:
		extra_balls -= 1
		say("SHOOT AGAIN", "", 2.0)
		ball_no -= 1
		_new_ball(true)
	elif ball_no < BALLS_PER_GAME:
		_new_ball(true)
	else:
		_game_over()


func _game_over() -> void:
	state = "over"
	match_no = rng.randi_range(0, 9) * 10
	matched = (score / 10) % 10 * 10 == match_no
	_event("game_over", 0)
	say("GAME OVER", "", 3.0)


static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


## Where a kickback sends the ball from: above its gate when the board has one (the plunger
## in an inset under the outlane guide), else the old fixed spot up the outlane.
func _kick_place(b: Ball, right: bool) -> void:
	if table.kick_gate.size() == 2:
		var g0: Vector2 = table.kick_gate[0]
		var g1: Vector2 = table.kick_gate[1]
		# straight up the middle of the outlane, just clear of the gate
		var xc: float = table.sep_top.x * 0.5
		var p := Vector2(xc, g0.y + (xc - g0.x) * (g1.y - g0.y) / (g1.x - g0.x) + Table.BALL_R / cos(atan2(g0.y - g1.y, g1.x - g0.x)) + 0.4)
		b.p = Table.mirror(p) if right else p
		return
	b.p.x = Table.mirror(Vector2(2.1, 0.0)).x if right else 2.1
	b.p.y = maxf(b.p.y, 24.5)
