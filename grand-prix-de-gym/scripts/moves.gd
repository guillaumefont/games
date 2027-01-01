class_name Moves
extends RefCounted
## How the gymnast's body goes through each figure, like the real ones: a list of key shapes
## (run-up, push, hands on the floor, tuck, opening, landing with bent knees...) and the curves between
## them. Pure data and maths, no nodes: the events ask for a figure at k (0 -> 1), Gymnast shows it.
##
## Angles are in degrees, from a body standing straight, arms down:
##   af arm raised forward (90 in front, 180 up), ao arm out to the side, at arm turned inward,
##   el elbow bend, lf leg raised forward (< 0 behind), lo leg out to the side, lt leg turned out,
##   kn knee bend, toe pointed foot (on the ground: heel raised), sp and ri lower and upper back
##   (> 0 arched, < 0 rounded), hd head back. One number for both sides, or [left, right].
## pitch: the whole body tips toward where she is going (180 upside down, 360 a full turn).
## twist: turn around her own length. 180 = she goes backward, so the pitch is a back salto.

const CH := ["af", "ao", "at", "el", "lf", "lo", "lt", "kn", "toe"]     ## two values each
const ONE := ["sp", "ri", "hd"]                                         ## one value each
const N := 21
const AF := 0
const AO := 2
const AT := 4
const EL := 6
const LF := 8
const LO := 10
const LT := 12
const KN := 14
const TOE := 16
const SP := 18
const RI := 19
const HD := 20

const SHAPES := {
	# standing and dancing
	"stand": {"af": 8, "ao": 22, "el": 12},
	"side": {"ao": 88, "el": 8, "sp": 4, "ri": 4},
	"up": {"af": 176, "ao": 10, "el": 4, "ri": 5},
	"salute": {"af": 172, "ao": 24, "el": 6, "sp": 8, "ri": 14, "hd": 10},
	"danceL": {"af": [150, 20], "ao": [25, 70], "el": [18, 18], "lf": [0, -14], "kn": [4, 16], "toe": [0, 50], "sp": 6, "ri": 8},
	"danceR": {"af": [20, 150], "ao": [70, 25], "el": [18, 18], "lf": [-14, 0], "kn": [16, 4], "toe": [50, 0], "sp": 6, "ri": 8},
	# pushing off and landing
	"plie": {"af": -25, "ao": 18, "el": 10, "lf": 48, "kn": 84, "sp": -14, "ri": -6},
	"swing": {"af": -40, "ao": 12, "el": 6, "lf": 62, "kn": 92, "sp": -22, "ri": -8},
	"push": {"af": 165, "ao": 14, "el": 8, "lf": -4, "toe": 48, "sp": 4, "ri": 8},
	"punch": {"af": 140, "ao": 16, "el": 30, "lf": 20, "kn": 30, "toe": 12, "sp": -4},
	"reach": {"af": 150, "ao": 25, "el": 10, "lf": 24, "kn": 16, "toe": 25, "sp": -6},
	"land": {"af": 80, "ao": 28, "el": 12, "lf": 54, "kn": 90, "sp": -20, "ri": -8},
	"landbeam": {"af": 30, "ao": 75, "el": 10, "lf": 42, "kn": 72, "sp": -12, "ri": -4},
	"landsoft": {"af": 60, "ao": 45, "el": 12, "lf": 30, "kn": 50, "sp": -10, "ri": -2},
	# shapes in the air
	"tuck": {"af": 62, "ao": 10, "el": 38, "lf": 122, "lo": 4, "kn": 138, "toe": 62, "sp": -28, "ri": -22, "hd": -18},
	"pike": {"af": 84, "ao": 6, "el": 4, "lf": 118, "toe": 65, "sp": -24, "ri": -20, "hd": -10},
	"layout": {"af": 30, "ao": 24, "el": 20, "lf": -12, "toe": 65, "sp": 10, "ri": 12, "hd": 8},
	"hollow": {"af": 168, "ao": 6, "el": 2, "lf": 10, "toe": 65, "sp": -8, "ri": -6},
	"wrap": {"af": 38, "ao": 12, "at": 72, "el": 118, "lf": 4, "toe": 65, "sp": -4, "ri": -2},
	"open": {"af": 120, "ao": 30, "el": 12, "lf": 34, "kn": 24, "toe": 50, "sp": -8, "ri": -4},
	"flight": {"af": 174, "ao": 14, "el": 4, "lf": -14, "toe": 65, "sp": 14, "ri": 14, "hd": 14},
	"tuckjump": {"af": 158, "ao": 22, "el": 8, "lf": 112, "kn": 128, "toe": 65, "sp": -8, "ri": 2},
	"stag": {"af": [160, 20], "ao": [10, 84], "el": 8, "lf": [84, -68], "kn": [118, 4], "toe": 65, "sp": 8, "ri": 10, "hd": 6},
	"stagland": {"af": [110, 20], "ao": [40, 84], "el": 8, "lf": [26, -46], "kn": [42, 8], "toe": [0, 65], "sp": 0, "ri": 6},
	"legback": {"af": [20, 150], "ao": [80, 25], "el": 10, "lf": [6, -34], "kn": [22, 10], "toe": [0, 60], "sp": 4, "ri": 6},
	"catR": {"af": 118, "ao": 22, "el": 20, "lf": [4, 98], "lt": [10, 22], "kn": [10, 112], "toe": 65, "ri": 4},
	"catL": {"af": 138, "ao": 26, "el": 20, "lf": [98, 30], "lt": [22, 10], "kn": [112, 60], "toe": 65, "ri": 4},
	# turns on one foot
	"prep": {"af": [70, 10], "ao": [12, 80], "el": [30, 10], "lf": [22, -22], "kn": [34, 18], "toe": [0, 30]},
	"passe": {"af": 150, "ao": 16, "at": 78, "el": 46, "lf": [0, 48], "lo": [0, 30], "lt": [0, 62], "kn": [0, 112], "toe": [44, 65], "ri": 4},
	"crown": {"af": 160, "ao": 18, "at": 78, "el": 46, "lf": [6, -6], "toe": 46, "ri": 4},
	# cartwheel and round-off (sideways: the left side leads)
	"lunge": {"af": 172, "ao": 8, "el": 4, "lf": [44, -30], "kn": [46, 4], "toe": [0, 40], "ri": 2},
	"tip": {"af": 168, "ao": [18, 0], "el": 2, "lf": [34, -20], "lo": [40, 42], "kn": [14, 0], "toe": [10, 65]},
	"wheel1": {"af": 180, "ao": [46, -14], "lf": [6, 0], "lo": [44, 64], "toe": 65},
	"wheel2": {"af": 180, "ao": [10, 10], "lo": 62, "toe": 65},
	"wheel3": {"af": 180, "ao": [-10, 44], "lo": [64, 52], "kn": [0, 6], "toe": [65, 30]},
	"wheel4": {"af": 180, "ao": [30, 60], "lo": [50, 44], "kn": [0, 20], "toe": [65, 0]},
	"wheel5": {"ao": [95, 95], "lo": [34, 8], "kn": [0, 14], "toe": [55, 0]},
	"round2": {"af": 180, "ao": [10, 12], "lo": 24, "toe": 65},
	"snap": {"af": 176, "ao": 8, "lf": 42, "toe": 60, "sp": -14, "ri": -10},
	"snapland": {"af": 150, "ao": 12, "lf": 50, "kn": 26, "toe": 16, "sp": -14, "ri": -8},
	# handspring and back handspring
	"kick1": {"af": 172, "ao": 6, "lf": [58, -34], "kn": [22, 0], "toe": [20, 65], "sp": -4},
	"kick2": {"af": 176, "ao": 4, "lf": [26, -44], "kn": [4, 0], "toe": 65, "sp": 6, "ri": 6, "hd": 14},
	"block": {"af": 182, "ao": 4, "lf": [-10, -16], "toe": 65, "sp": 10, "ri": 10, "hd": 18},
	"archfly": {"af": 184, "ao": 8, "lf": -26, "kn": 12, "toe": 62, "sp": 24, "ri": 20, "hd": 20},
	"archland": {"af": 176, "ao": 10, "lf": -14, "kn": 22, "toe": 10, "sp": 16, "ri": 12, "hd": 8},
	"sit": {"af": 20, "ao": 10, "el": 4, "lf": 74, "kn": 84, "sp": -4},
	"jumpback": {"af": 168, "ao": 6, "lf": -6, "kn": 12, "toe": 46, "sp": 14, "ri": 16, "hd": 18},
	"flicarch": {"af": 186, "ao": 5, "lf": -24, "kn": 20, "toe": 65, "sp": 30, "ri": 24, "hd": 24},
	"handstand": {"af": 180, "ao": 3, "toe": 65, "hd": 10},
	# bars
	"giant": {"af": 180, "ao": 0, "toe": 65},
	"giantarch": {"af": 183, "lf": -26, "kn": 10, "toe": 65, "sp": 16, "ri": 10, "hd": 6},
	"giantkick": {"af": 176, "lf": 40, "toe": 65, "sp": -16, "ri": -10, "hd": -8},
	"gianthollow": {"af": 176, "lf": 20, "toe": 65, "sp": -12, "ri": -8},
	"release": {"af": 120, "ao": 34, "el": 14, "lf": 76, "lo": 44, "toe": 65, "sp": -14, "ri": -8},
	"catch": {"af": 172, "ao": 4, "lf": 26, "lo": 16, "toe": 65, "sp": -6},
	# vault
	"hurdle": {"af": [60, 60], "ao": 30, "el": 30, "lf": [46, 20], "kn": [62, 40], "toe": 40},
	"preflight": {"af": 172, "ao": 6, "lf": -10, "toe": 65, "sp": 8, "ri": 8, "hd": 12},
}

## Each figure: rows of [k, shape, pitch, twist, way along (0 -> 1), contact until the next row, apex].
## Contact: "F" on her feet, "H" on her hands, "A" in the air (apex: how high, in metres).
const MOVES := {
	# ---- floor ----
	"roundoff": [
		[0.0, "lunge", 14, 0, 0.0, "F"], [0.13, "tip", 62, 45, 0.16, "F"], [0.26, "wheel1", 118, 90, 0.33, "H"],
		[0.38, "round2", 178, 120, 0.46, "H"], [0.48, "snap", 222, 180, 0.56, "A", 0.03], [0.60, "snapland", 318, 180, 0.76, "F"],
		[0.68, "push", 356, 180, 0.84, "A", 0.13], [0.86, "landsoft", 360, 180, 1.0, "F"], [1.0, "up", 360, 180, 1.0, "F"]],
	"flicflac": [
		[0.0, "swing", -4, 180, 0.0, "F"], [0.13, "sit", 18, 180, 0.05, "F"], [0.26, "jumpback", 48, 180, 0.2, "A", 0.06],
		[0.42, "flicarch", 128, 180, 0.48, "H"], [0.54, "handstand", 184, 180, 0.6, "H"], [0.63, "snap", 232, 180, 0.7, "A", 0.03],
		[0.74, "snapland", 322, 180, 0.9, "F"], [0.80, "push", 358, 180, 0.95, "A", 0.07], [0.91, "landsoft", 360, 180, 1.0, "F"],
		[1.0, "up", 360, 180, 1.0, "F"]],
	"handspring": [
		[0.0, "lunge", 14, 0, 0.0, "F"], [0.13, "kick1", 66, 0, 0.14, "F"], [0.27, "kick2", 128, 0, 0.32, "H"],
		[0.38, "block", 186, 0, 0.44, "A", 0.12], [0.55, "archfly", 262, 0, 0.66, "A"], [0.73, "archland", 340, 0, 0.9, "F"],
		[0.86, "push", 358, 0, 0.97, "F"], [1.0, "up", 360, 0, 1.0, "F"]],
	"salto": [
		[0.0, "punch", -8, 0, 0.0, "F"], [0.1, "push", 10, 0, 0.06, "A", 0.55], [0.22, "tuck", 58, 0, 0.24, "A"],
		[0.52, "tuck", 268, 0, 0.68, "A"], [0.64, "open", 334, 0, 0.86, "A"], [0.72, "land", 354, 0, 0.97, "F"],
		[0.8, "land", 360, 0, 1.0, "F"], [1.0, "up", 360, 0, 1.0, "F"]],
	"double": [
		[0.0, "punch", -8, 0, 0.0, "F"], [0.08, "push", 12, 0, 0.05, "A", 0.85], [0.18, "tuck", 76, 0, 0.18, "A"],
		[0.64, "tuck", 622, 0, 0.77, "A"], [0.72, "open", 692, 0, 0.9, "A"], [0.79, "land", 714, 0, 0.98, "F"],
		[0.85, "land", 720, 0, 1.0, "F"], [1.0, "up", 720, 0, 1.0, "F"]],
	"twist": [
		[0.0, "punch", -8, 0, 0.0, "F"], [0.1, "push", 10, 0, 0.06, "A", 0.62], [0.2, "wrap", 52, 60, 0.2, "A"],
		[0.56, "wrap", 272, 640, 0.72, "A"], [0.66, "open", 332, 712, 0.88, "A"], [0.74, "land", 354, 720, 0.98, "F"],
		[0.82, "land", 360, 720, 1.0, "F"], [1.0, "up", 360, 720, 1.0, "F"]],
	# the same ones backward, after a round-off or a back handspring
	"salto_b": [
		[0.0, "swing", -6, 180, 0.0, "F"], [0.12, "push", 6, 180, 0.06, "A", 0.55], [0.24, "tuck", 54, 180, 0.24, "A"],
		[0.53, "tuck", 262, 180, 0.7, "A"], [0.64, "open", 326, 180, 0.86, "A"], [0.72, "land", 350, 180, 0.97, "F"],
		[0.8, "land", 360, 180, 1.0, "F"], [1.0, "up", 360, 180, 1.0, "F"]],
	"double_b": [
		[0.0, "swing", -6, 180, 0.0, "F"], [0.1, "push", 8, 180, 0.05, "A", 0.85], [0.2, "tuck", 74, 180, 0.18, "A"],
		[0.65, "tuck", 618, 180, 0.78, "A"], [0.73, "open", 688, 180, 0.9, "A"], [0.79, "land", 710, 180, 0.98, "F"],
		[0.85, "land", 720, 180, 1.0, "F"], [1.0, "up", 720, 180, 1.0, "F"]],
	"twist_b": [
		[0.0, "swing", -6, 180, 0.0, "F"], [0.12, "push", 6, 180, 0.06, "A", 0.62], [0.22, "wrap", 46, 240, 0.2, "A"],
		[0.56, "wrap", 264, 820, 0.72, "A"], [0.66, "open", 328, 892, 0.88, "A"], [0.74, "land", 350, 900, 0.98, "F"],
		[0.82, "land", 360, 900, 1.0, "F"], [1.0, "up", 360, 900, 1.0, "F"]],
	# ---- beam ----
	"tuckjump": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.16, "plie", 0, 0, 0.0, "F"], [0.28, "push", 0, 0, 0.0, "A", 0.3],
		[0.46, "tuckjump", 0, 0, 0.5, "A"], [0.56, "tuckjump", 0, 0, 0.6, "A"], [0.74, "reach", 0, 0, 1.0, "F"],
		[0.84, "landbeam", 0, 0, 1.0, "F"], [1.0, "side", 0, 0, 1.0, "F"]],
	"stag": [
		[0.0, "prep", 0, 0, 0.0, "F"], [0.14, "plie", 6, 0, 0.12, "F"], [0.24, "push", 6, 0, 0.24, "A", 0.3],
		[0.42, "stag", 0, 0, 0.5, "A"], [0.56, "stag", 0, 0, 0.68, "A"], [0.72, "stagland", 4, 0, 0.92, "F"],
		[0.86, "legback", 6, 0, 1.0, "F"], [1.0, "side", 0, 0, 1.0, "F"]],
	"cat": [
		[0.0, "prep", 0, 0, 0.0, "F"], [0.14, "plie", 4, 0, 0.1, "F"], [0.24, "push", 2, 0, 0.2, "A", 0.26],
		[0.38, "catR", -4, 0, 0.45, "A"], [0.56, "catL", -4, 0, 0.7, "A"], [0.72, "reach", 0, 0, 0.95, "F"],
		[0.84, "landbeam", 0, 0, 1.0, "F"], [1.0, "side", 0, 0, 1.0, "F"]],
	"cartwheel": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.14, "lunge", 12, 0, 0.1, "F"], [0.28, "tip", 62, 60, 0.26, "F"],
		[0.38, "wheel1", 118, 90, 0.4, "H"], [0.5, "wheel2", 182, 90, 0.52, "H"], [0.62, "wheel3", 246, 90, 0.66, "H"],
		[0.72, "wheel4", 300, 90, 0.82, "F"], [0.84, "wheel5", 346, 80, 0.95, "F"], [1.0, "side", 360, 0, 1.0, "F"]],
	"fronttuck": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.14, "plie", 2, 0, 0.0, "F"], [0.25, "push", 10, 0, 0.08, "A", 0.5],
		[0.35, "tuck", 62, 0, 0.3, "A"], [0.58, "tuck", 270, 0, 0.72, "A"], [0.68, "open", 334, 0, 0.9, "A"],
		[0.75, "landbeam", 354, 0, 1.0, "F"], [0.84, "landbeam", 360, 0, 1.0, "F"], [1.0, "side", 360, 0, 1.0, "F"]],
	"spin": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.16, "prep", 0, 0, 0.0, "F"], [0.3, "passe", 0, 50, 0.0, "F"],
		[0.74, "passe", 0, 330, 0.0, "F"], [0.86, "crown", 0, 360, 0.0, "F"], [1.0, "side", 0, 360, 0.0, "F"]],
	"pivot": [
		[0.0, "side", 0, 0, 0.0, "F"], [0.25, "crown", 0, 20, 0.0, "F"], [0.78, "crown", 0, 168, 0.0, "F"],
		[1.0, "side", 0, 180, 0.0, "F"]],
	"turn": [
		[0.0, "side", 0, 0, 0.0, "F"], [1.0, "side", 0, 180, 0.0, "F"]],
	# dismounts: they end on the mat with bent knees, "stick" follows
	"off_plain": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.2, "plie", 4, 0, 0.0, "F"], [0.34, "push", 4, 0, 0.06, "A", 0.14],
		[0.7, "reach", 0, 0, 0.62, "A"], [1.0, "land", 0, 0, 1.0, "F"]],
	"off_tuck": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.13, "plie", 2, 0, 0.0, "F"], [0.23, "push", 10, 0, 0.06, "A", 0.5],
		[0.36, "tuck", 62, 0, 0.24, "A"], [0.68, "tuck", 272, 0, 0.66, "A"], [0.84, "open", 336, 0, 0.86, "A"], [1.0, "land", 360, 0, 1.0, "F"]],
	"off_pike": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.13, "plie", 2, 0, 0.0, "F"], [0.23, "push", 10, 0, 0.06, "A", 0.55],
		[0.38, "pike", 66, 0, 0.26, "A"], [0.68, "pike", 268, 0, 0.66, "A"], [0.84, "open", 334, 0, 0.86, "A"], [1.0, "land", 360, 0, 1.0, "F"]],
	"off_layout": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.13, "plie", 2, 0, 0.0, "F"], [0.23, "push", 10, 0, 0.06, "A", 0.6],
		[0.38, "layout", 74, 0, 0.26, "A"], [0.72, "layout", 276, 0, 0.7, "A"], [0.86, "open", 334, 0, 0.87, "A"], [1.0, "land", 360, 0, 1.0, "F"]],
	"off_twist": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.13, "plie", 2, 0, 0.0, "F"], [0.23, "push", 10, 0, 0.06, "A", 0.64],
		[0.36, "wrap", 64, 50, 0.24, "A"], [0.72, "wrap", 274, 340, 0.7, "A"], [0.86, "open", 334, 360, 0.87, "A"], [1.0, "land", 360, 360, 1.0, "F"]],
	"off_double": [
		[0.0, "stand", 0, 0, 0.0, "F"], [0.11, "plie", 2, 0, 0.0, "F"], [0.2, "push", 12, 0, 0.05, "A", 0.85],
		[0.31, "tuck", 76, 0, 0.18, "A"], [0.78, "tuck", 622, 0, 0.78, "A"], [0.89, "open", 692, 0, 0.9, "A"], [1.0, "land", 720, 0, 1.0, "F"]],
	# after every landing: absorb, stand up, arms up to the judges
	"stick": [
		[0.0, "land", 0, 0, 0.0, "F"], [0.14, "land", 0, 0, 0.0, "F"], [0.5, "stand", 0, 0, 0.0, "F"],
		[0.8, "salute", 0, 0, 0.0, "F"], [1.0, "salute", 0, 0, 0.0, "F"]],
}

## Height of her middle when she comes down on her feet (knees bent) or on her hands.
const LAND_H := {"F": 0.34, "H": 0.42}

## The giant swing around a bar by body angle (0 hanging, 90 in front, 180 handstand, 270 behind):
## arched just before the bottom, a kick of the legs in front, straight handstand on top.
const GIANT := [[0.0, "giant"], [45.0, "giantkick"], [95.0, "gianthollow"], [150.0, "giant"], [200.0, "giant"],
	[275.0, "gianthollow"], [328.0, "giantarch"], [360.0, "giant"]]

static var _arrays := {}


## A shape as an array of joint angles.
static func shape(name: String) -> PackedFloat32Array:
	if not _arrays.has(name):
		var d: Dictionary = SHAPES[name]
		var a := PackedFloat32Array()
		for c: String in CH:
			var v: Variant = d.get(c, 0.0)
			a.append(float(v[0] if v is Array else v))
			a.append(float(v[1] if v is Array else v))
		for c: String in ONE:
			a.append(float(d.get(c, 0.0)))
		_arrays[name] = a
	return _arrays[name]


static func mix(a: PackedFloat32Array, b: PackedFloat32Array, w: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N)
	for i in N:
		out[i] = lerpf(a[i], b[i], w)
	return out


static func blend(a: String, b: String, w: float) -> PackedFloat32Array:
	return mix(shape(a), shape(b), smoothstep(0.0, 1.0, w))


## Smooth curve through the keys without overshoot (monotone cubic): p0..p3 at t0..t3, between 1 and 2.
static func _curve(t0: float, p0: float, t1: float, p1: float, t2: float, p2: float, t3: float, p3: float, u: float) -> float:
	var h := t2 - t1
	var d := (p2 - p1) / h
	var m1 := 0.0
	var m2 := 0.0
	if t1 > t0:
		var d0 := (p1 - p0) / (t1 - t0)
		if d0 * d > 0.0:
			m1 = 2.0 * d0 * d / (d0 + d)
	if t3 > t2:
		var d3 := (p3 - p2) / (t3 - t2)
		if d3 * d > 0.0:
			m2 = 2.0 * d3 * d / (d3 + d)
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p1 + (u3 - 2.0 * u2 + u) * h * m1 + (3.0 * u2 - 2.0 * u3) * p2 + (u3 - u2) * h * m2


## A figure at k: {j: joint angles, pitch, twist, way, ph, and in the air fu (0 -> 1), apex, lh}.
static func sample(name: String, k: float) -> Dictionary:
	var rows: Array = MOVES[name]
	k = clampf(k, 0.0, 1.0)
	var i := 0
	while i < rows.size() - 2 and k >= float(rows[i + 1][0]):
		i += 1
	var r0: Array = rows[maxi(0, i - 1)]
	var r1: Array = rows[i]
	var r2: Array = rows[i + 1]
	var r3: Array = rows[mini(rows.size() - 1, i + 2)]
	var u := (k - float(r1[0])) / (float(r2[0]) - float(r1[0]))
	var s0 := shape(r0[1])
	var s1 := shape(r1[1])
	var s2 := shape(r2[1])
	var s3 := shape(r3[1])
	var j := PackedFloat32Array()
	j.resize(N)
	for n in N:
		j[n] = _curve(r0[0], s0[n], r1[0], s1[n], r2[0], s2[n], r3[0], s3[n], u)
	var out := {"j": j, "ph": r1[5] if k < 1.0 else rows[-1][5]}
	var names := ["pitch", "twist", "way"]
	for n in 3:
		out[names[n]] = _curve(r0[0], r0[2 + n], r1[0], r1[2 + n], r2[0], r2[2 + n], r3[0], r3[2 + n], u)
	if out.ph == "A":
		# the whole flight: from the row that leaves the ground to the one that touches it again
		var a := i
		while rows[a - 1][5] == "A":
			a -= 1
		var b := i + 1
		while rows[b][5] == "A":
			b += 1
		out.fu = (k - float(rows[a][0])) / (float(rows[b][0]) - float(rows[a][0]))
		out.apex = rows[a][6]
		out.lh = LAND_H[rows[b][5]]
		# in the air nothing pushes her: she moves along at a steady speed
		out.way = lerpf(rows[a][4], rows[b][4], out.fu)
	return out


## How far she is through the (last) flight of a figure: 0 until she leaves the ground, then 0 -> 1,
## and -1 once her feet are down again (the stars, the landing's dust and the slow motion follow it).
static func air_k(name: String, k: float) -> float:
	var rows: Array = MOVES[name]
	var b := rows.size() - 1
	while rows[b - 1][5] != "A":
		b -= 1
	var a := b - 1
	while rows[a - 1][5] == "A":
		a -= 1
	if k >= float(rows[b][0]) and b < rows.size() - 1:
		return -1.0
	return clampf((k - float(rows[a][0])) / (float(rows[b][0]) - float(rows[a][0])), 0.0, 1.0)


## Where a figure stands on the ground: from (x0, z0) to (x1, z1), in metres, going toward yaw.
static func ground(name: String, k: float, from: Vector2, to: Vector2, yaw: float) -> Dictionary:
	var p := sample(name, k)
	var at := from.lerp(to, p.way)
	p.merge({"type": "ground", "x": at.x, "z": at.y, "yaw": yaw, "plant": true})
	return p


## Just standing (or any shape) at a place.
static func still(j: PackedFloat32Array, x: float, z: float, yaw: float) -> Dictionary:
	return {"type": "ground", "j": j, "pitch": 0.0, "twist": 0.0, "ph": "F", "x": x, "z": z, "yaw": yaw}


const WALK_STEP := 0.30             ## metres per step
const RUN_STEP := 0.56


## Walking or running, by the distance covered, so the feet don't slide.
static func gait(dist: float, run: bool, j: PackedFloat32Array) -> PackedFloat32Array:
	var out := j.duplicate()
	var ph := dist / (RUN_STEP if run else WALK_STEP)
	for i in 2:
		var c := fposmod(ph + i, 2.0)          # 0 -> 1 foot on the ground, 1 -> 2 leg coming forward
		var amp := 42.0 if run else 27.0
		if c < 1.0:
			out[LF + i] = lerpf(amp, -amp, c)
			out[KN + i] = (18.0 if run else 3.0) * sin(c * PI) + (4.0 if run else 2.0)
			out[TOE + i] = (40.0 if run else 32.0) * smoothstep(0.55, 1.0, c) + (10.0 if run else 0.0)
		else:
			var u := c - 1.0
			out[LF + i] = lerpf(-amp, amp * (1.25 if run else 1.1), smoothstep(0.0, 0.85, u)) - amp * (0.25 if run else 0.1) * smoothstep(0.85, 1.0, u)
			out[KN + i] = (104.0 if run else 46.0) * pow(sin(clampf(u * 1.08, 0.0, 1.0) * PI), 1.2)
			out[TOE + i] = 45.0 * (1.0 - smoothstep(0.7, 1.0, u))
		if run:
			# the arms swing against the legs, elbows bent
			out[AF + 1 - i] = lerpf(out[LF + i], out[LF + i] * 1.35, 0.5) + 4.0
			out[AO + i] = 8.0
			out[AT + i] = 12.0
			out[EL + i] = 88.0
	if run:
		out[SP] = -4.0
		out[RI] = 0.0
	return out


static func run_pose(dist: float, x: float, z: float, yaw: float, lean := 12.0) -> Dictionary:
	var p := still(gait(dist, true, shape("stand")), x, z, yaw)
	p.pitch = lean
	p.hop = 0.035 * absf(sin(dist / RUN_STEP * PI))
	return p


static func walk_pose(dist: float, x: float, z: float, yaw: float, arms := "side") -> Dictionary:
	return still(gait(dist, false, shape(arms)), x, z, yaw)


## The body's shape on the bar at angle th (radians).
static func giant(th: float) -> PackedFloat32Array:
	var d := rad_to_deg(fposmod(th, TAU))
	for i in GIANT.size() - 1:
		if d <= GIANT[i + 1][0]:
			return blend(GIANT[i][1], GIANT[i + 1][1], (d - GIANT[i][0]) / (GIANT[i + 1][0] - GIANT[i][0]))
	return shape("giant")
