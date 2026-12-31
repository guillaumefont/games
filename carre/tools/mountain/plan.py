"""The mountain as drawn by hand. Metres; x right, y up, z towards the top.

Lines are lists of (x, z, y). `bake.py` stretches a surface over them, lets water and wind work
on it, then lays the snow and what people built.

The shape (Guillaume, 2026-12-29: "more like a real mountain, not laid out flat one slope along the other. Either a cirque,
around a mount, probably a bit of both"): a cirque with the village in the middle of its floor, and runs coming down to it from
the west, the north and the east; and in the east a peak by itself, the Dent Blanche, with runs down every side of it: to
the village, to the lake behind it in the north, and round its far side to Les Praz.
"""
import math, random

# the playable tile
X0, Z0 = -1536, -2300
CELL = 2.0
NX, NZ = 2048, 2048            # to x 2560, z 1796 (the shadows at 1 m make a picture of 4096 x 4096: no phone takes a larger one for sure)

SUMMIT = (-380, 1215, 770)
VILLAGE = (-330, -800, 190)        # x, z, radius of the flat ground
HAMLET = (1990, -1900, 110)        # Les Praz, at the south-eastern foot of the peak
LAKE = (1905, 905, 74, 56, 98.0)  # frozen lake: x, z, radius x, radius z, level


def _round(a, far=172.0):
	"""A place at the edge of the village, `a` degrees round from north, east +: runs and lifts come in all the way round."""
	return (round(VILLAGE[0] + math.sin(math.radians(a)) * far * 1.08, 1), round(VILLAGE[1] + math.cos(math.radians(a)) * far, 1))


def _sway(way, wide, seed):
	"""A run's middle line made to wander across the hill, no two legs alike: long sweeps, short ones, now and then none at
	all (Guillaume, 2026-12-29: "Your shape is too regular. Put a bit of natural randomness in the mix")."""
	pick = random.Random(seed * 7919 + 13)
	d = [0.0]
	for a, b in zip(way, way[1:]):
		d.append(d[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
	out = [tuple(way[0][:2])]
	s, sd = 0.0, pick.choice((-1, 1))
	while True:
		leg = pick.choice((58.0, 72.0, 90.0, 118.0, 150.0)) * pick.uniform(0.88, 1.15)
		s += leg
		if s > d[-1] - 55:
			break
		x, z = _at(way, d, s)
		a, b = [_at(way, d, min(max(s + o, 0), d[-1])) for o in (-70, 70)]
		l = math.hypot(b[0] - a[0], b[1] - a[1])
		w = min(wide * pick.uniform(0.35, 1.3), 0.24 * leg) * sd * min(1.0, s / 130, (d[-1] - s) / 130)
		if pick.random() < 0.8:
			sd = -sd
		out.append((round(x + (b[1] - a[1]) / l * w, 1), round(z - (b[0] - a[0]) / l * w, 1)))
	return out + [tuple(way[-1][:2])]


def _at(way, d, s):
	i = max(j for j in range(len(d) - 1) if d[j] <= s)
	t = (s - d[i]) / (d[i + 1] - d[i])
	return [way[i][c] + (way[i + 1][c] - way[i][c]) * t for c in (0, 1)]


def _curve(p, n=6):
	"""Rounded through its points."""
	q = [tuple(2 * a - b for a, b in zip(p[0], p[1]))] + [tuple(a) for a in p] + [tuple(2 * a - b for a, b in zip(p[-1], p[-2]))]
	out = []
	for k in range(1, len(q) - 2):
		for i in range(n):
			t = i / n
			out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3) for a, b, c, e in zip(*q[k - 1:k + 3])))
	return out + [tuple(p[-1])]


# where lifts end and runs begin
S = (-380, 1190)               # Le Sommet, at the head of the cirque
K = (-1150, 560)               # Le Col, in its north-west
W = (-1395, -690)              # Le Belvédère, on its west wall
A = (430, 1050)                # L'Aiguille, in its north-east
P_ = (1270, -40)               # the Dent Blanche
J = (900, -1130)               # Les Chalets, on the peak's south-west shoulder
M = (-640, 170)                # L'Épaule, half way up the cirque
B = (1600, 1110)               # the lake
V, H = VILLAGE, HAMLET
E = (330, 130)                 # Le Plan, half way up between the Aiguille and the village
HIGH = {"E": 90.0, "S": 745.0, "K": 505.0, "W": 120.0, "A": 600.0, "P": 760.0, "J": 215.0, "M": 70.0, "V": -380.0, "B": 110.0, "H": -430.0}

# groomed runs: name, colour, half width, what is built on it, its middle line drawn by hand, how far it swings to either
# side, and the heights it goes from and to. The hollow it lies in is made along it (`VALLEYS`), and a rib between it and
# its neighbour (`RIBS`): never along a crest (Guillaume, 2026-12-28). `bake.courses` then pulls it nearly straight down the hill
# and gives it quick bends round things that stand in it. No moguls and no ripples (Guillaume, 2026-12-27).
#   kickers: one now and then, narrower than the run      jumps: tabletops, one after another
#   slalom, giant: smooth, with gates                     walls: as steep as it gets wherever it points down the hill
#   pitches: ledge, jump, steep pitch                       path: an even grade, dug out
#   ledge: cut into a flank, a wall of snow above it and a precipice below          pipe: a U, its sides to ride up
#   woods: parts round clumps of trees and meets again      stream: over a frozen brook and its falls
#   hamlet: between chalets, with roofs to jump off
#   wing: wide and smooth, a big ramp wherever it is straight, each higher than the last
#   cross: wide turns built up into banks, and between them rolls and tables from edge to edge (Guillaume, 2026-12-29: "cross
#   runs"), drawn as it is to be: nothing stands in it
#
# From the piste maps of real stations (Méribel, Valmeinier and Valloire; Guillaume, 2026-12-29: "Get inspiration from real station
# layouts", "you can have cross slopes, staggered slopes etc"): the runs are not spokes from a top to the village. They go
# from one gathering place to another, at many heights; they leave each other and join again half way ("@": on the run of
# that name); the steep ones go down between the wide sweeps of the easy ones, which cross them; some faces are full and
# others have none. A third number is the height a place is to have: where two cross they must agree, and the later one
# in this list takes the earlier one's. So the steep ones come first.
RUNS = [
	# the cirque, from the west round to the east
	("La Corniche", "blue", 10, "ledge", [(-1176, 540), (-1296, 420), (-1318, 250), (-1368, 90), (-1354, -90), (-1374, -230), (-1352, -390), (-1404, -530), (-1400, -665)], 16, "K", "W"),
	("La Forêt Blanche", "blue", 11, "woods", [(-1384, -710), (-1345, -880), (-1210, -905), (-1120, -1060), (-930, -1085), (-835, -945), (-700, -1040), (-600, -930), _round(-86)], 24, "W", "V"),
	("Le Goulet", "red", 11, "pipe", [(-1122, 562), (-985, 455), (-930, 270), (-840, 110), (-880, -60), (-790, -210), (-760, -350), (-620, -430), (-520, -560), _round(-34)], 26, "K", "V"),
	("Le Ruisseau", "blue", 11, "stream", [(-690, 155), (-740, 30), (-650, -80), (-655, -210), (-525, -300), (-505, -420), (-420, -530), _round(-19)], 24, "M", "V"),
	("La Passerelle", "blue", 13, "slalom", [(-628, 150), (-560, 40), (-520, -80), (-425, -170), (-335, -290), (-385, -420), (-305, -530), _round(-8)], 18, "M", "V"),
	("L'Arête", "red", 9, "ledge", [(-405, 1196), (-530, 1095), (-690, 1075), (-770, 930), (-935, 850), (-1000, 700), (-1130, 580)], 23, "S", "K"),
	("Le Grand Bol", "red", 9, "pitches", [(-404, 1180), (-475, 1010), (-458, 860), (-560, 710), (-700, 630), (-640, 480), (-740, 350), (-655, 206)], 26, "S", "M"),
	("Le Couloir", "black", 8, "walls", [(406, 1042), (330, 900), (300, 760), (370, 620), (430, 470), (345, 330), (322, 172)], 20, "A", "E"),
	("Les Lacets", "blue", 13, "giant", [(-362, 1176), (-235, 1085), (-60, 1000), (-20, 860), (-190, 760), (-235, 640), (-90, 545), (60, 440), (70, 300), (-90, 215), (-200, 90, -22), (-150, -60), (-30, -170), (-60, -310), (-190, -400), (-240, -530), _round(8)], 14, "S", "V"),
	("Les Tables", "blue", 11, "jumps", [(446, 1034), (540, 900), (500, 740), (360, 655), (230, 560), (185, 400), (215, 250), (110, 110, 42), (130, -60), (175, -210), (70, -330), (50, -470), (-70, -570), _round(28)], 20, "A", "V"),
	("Combe Noire", "black", 8, "walls", [(1246, -42), (1090, -30), (960, -130), (850, -110), (700, -230), (628, -335), (540, -392), (450, -405), (350, -505), (200, -500), (60, -640), _round(62)], 24, "P", "V"),
	("La Haute Route", "red", 9, "kickers", [(1084, -32), (1030, 80), (1000, 205), (922, 332), (790, 330), (690, 420), (560, 350), (500, 210), (400, 132)], 22, "@Combe Noire", "E"),
	("Le Bois Roux", "red", 8, "pitches", [(1256, -62), (1130, -200), (990, -290), (950, -440), (1000, -590), (890, -700), (850, -850), (905, -960), (896, -1086)], 24, "P", "J"),
	("Le Passage", "blue", 11, "kickers", [(866, -1130), (740, -1070), (640, -955), (480, -925), (400, -825), (250, -815), (120, -862), (0, -832), _round(90)], 22, "J", "V"),
	("La Balade", "blue", 11, "kickers", [(306, 96), (330, -20), (425, -115), (345, -245), (205, -280), (80, -330)], 18, "E", "@Les Tables"),
	("Le Balcon", "blue", 9, "path", [(276, 132), (195, 62), (60, 48), (-75, 55), (-190, 20), (-320, -40), (-425, -170)], 0, "E", "@La Passerelle"),
	# the north side of the peak, and of the cirque
	("Le Glacier", "blue", 11, "jumps", [(452, 1062), (590, 1150), (740, 1105), (860, 1170), (990, 1080), (1130, 1120), (1250, 1050), (1390, 1110), (1572, 1112)], 20, "A", "B"),
	("Le Vallon du Lac", "blue", 11, "kickers", [(1290, -26), (1430, 70), (1570, 120), (1600, 270), (1730, 340), (1755, 470), (1700, 600), (1800, 700), (1785, 830), (1700, 930), (1715, 1030), (1624, 1096)], 22, "P", "B"),
	("Les Séracs", "red", 10, "pitches", [(1405, 52), (1345, 190), (1322, 310), (1272, 460), (1395, 590), (1375, 760), (1485, 880), (1440, 985), (1490, 1050), (1580, 1094)], 24, "@Le Vallon du Lac", "B"),
	# and its far side: the blue one crosses the red and the black twice
	("Le Grand Blanc", "blue", 13, "jumps", [(1296, -42), (1480, -70), (1650, 10), (1850, -20), (2010, -150), (2070, -330), (2190, -480), (2130, -640), (1960, -690, 205), (1820, -790), (1650, -800, 104), (1560, -930), (1650, -1080, -38), (1830, -1110), (1960, -1230, -138), (2130, -1330), (2180, -1500), (2080, -1650), (2050, -1832)], 24, "P", "H"),
	("Le Torrent", "red", 10, "stream", [(1482, -68), (1575, -200), (1680, -380), (1840, -450), (1865, -610), (1910, -735), (1880, -930), (2030, -1060), (1995, -1250), (1920, -1385), (2010, -1520), (1960, -1680), (2010, -1830)], 22, "@Le Grand Blanc", "H"),
	("La Dent", "black", 8, "walls", [(1283, -64), (1350, -230), (1470, -330), (1500, -500), (1640, -620), (1695, -795), (1690, -950), (1740, -1095), (1800, -1250), (1918, -1382)], 20, "P", "@Le Torrent"),
	("Le Hameau", "red", 10, "hamlet", [(944, -1146), (1090, -1180), (1230, -1300), (1370, -1310), (1500, -1420), (1480, -1570), (1620, -1670), (1760, -1700), (1884, -1850)], 22, "J", "H"),
	("Le Schuss", "red", 13, "giant", [(1347, -222), (1310, -390), (1235, -560), (1330, -720), (1290, -890), (1420, -1030), (1380, -1190), (1410, -1330)], 24, "@La Dent", "@Le Hameau"),
	("Le Sous-Bois", "blue", 11, "woods", [(908, -1156), (900, -1330), (1040, -1420), (1200, -1450), (1370, -1545), (1492, -1500), (1620, -1520), (1740, -1590), (1830, -1720), (1930, -1830)], 22, "J", "H"),
	# side by side with the others and above and below them (Guillaume, 2026-12-29: "I want the station to be more dense: slopes side by
	# side, one above the other")
	("Les Marmottes", "red", 9, "kickers", [(-1146, 545), (-1212, 425), (-1206, 300), (-1258, 170), (-1238, 30), (-1276, -110), (-1240, -230, 249), (-1278, -340, 218), (-1296, -440, 192), (-1306, -540, 165), (-1342, -625, 139), (-1380, -676)], 16, "K", "W"),      # below La Corniche, never up into it
	("La Combe d'Or", "red", 9, "pitches", [(-935, 850), (-845, 745), (-880, 610), (-790, 500), (-838, 380), (-752, 290), (-690, 196)], 16, "@L'Arête", "M"),
	("Le Raccourci", "red", 9, "kickers", [(-560, 710), (-505, 610), (-560, 510), (-500, 420), (-560, 320), (-600, 190)], 12, "@Le Grand Bol", "M"),
	("Les Chamois", "red", 9, "pitches", [(742, 1105), (790, 985), (735, 880), (800, 770), (745, 660), (770, 540), (694, 420)], 18, "@Le Glacier", "@La Haute Route"),
	("Les Granges", "blue", 11, "kickers", [(1200, -1450), (1235, -1590), (1360, -1660), (1470, -1770), (1610, -1800), (1740, -1890), (1872, -1866)], 18, "@Le Sous-Bois", "H"),
	("La Traverse", "blue", 9, "path", [(-130, 575), (-250, 470, 190), (-380, 450), (-490, 330), (-585, 172)], 0, "@Les Lacets", "M"),
	# with the wing on: ordinary runs down the snow, wide, with ramps to fly from (Guillaume, 2026-12-29: "the para ski should be a
	# 'normal' slope descent, but jumps are much higher. The slope should have ramps")
	("Le Vol du Sommet", "red", 14, "wing", [(-372, 1176), (-345, 1080), (-215, 975), (-150, 880), (-270, 790), (-345, 700), (-330, 600), (-240, 520), (-250, 468), (-225, 400), (-300, 300), (-390, 200), (-350, 90), (-430, -20), (-415, -120), (-438, -158)], 0, "S", "@La Passerelle"),
	("Le Grand Vol", "red", 14, "wing", [(1852, -20), (1885, 60), (1935, 180), (1965, 300), (1930, 480), (1955, 650), (1890, 820), (1775, 980), (1632, 1104)], 0, "@Le Grand Blanc", "B"),
	("Le Cross", "red", 10, "cross", [(-994, -369), (-927, -386), (-868, -422), (-864, -505), (-900, -585), (-852, -652), (-762, -640), (-700, -588), (-640, -616), (-622, -682), (-562, -716), (-509, -702)], 0, "", ""),
]
PISTES = [(n, c, w, _sway(_curve([q[:2] for q in l], 4), wide, i) if wide else [q[:2] for q in l], kind) for i, (n, c, w, kind, l, wide, _, _) in enumerate(RUNS)]


def _fall(t):
	"""How much of its height is left `t` of the way down: steep at the top, easier at the foot, as ice leaves a cirque."""
	return 0.83 * (1 - t) + 0.17 * (1 - t) ** 2.4


def _cross(a, b, c, d):
	"""Where ab and cd cross: how far along ab and cd, or None."""
	r, q = (b[0] - a[0], b[1] - a[1]), (d[0] - c[0], d[1] - c[1])
	k = r[0] * q[1] - r[1] * q[0]
	if abs(k) < 1e-9:
		return None
	t = ((c[0] - a[0]) * q[1] - (c[1] - a[1]) * q[0]) / k
	u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / k
	return (t, u) if 0 <= t <= 1 and 0 <= u <= 1 else None


def _lay():
	"""How high every run lies, all the way down: from where it starts to where it ends by way of every place whose height is
	given, there or by a run it crosses; steeper here and easier there in between, no two the same."""
	laid = {}
	for k, (name, color, _, kind, pts, _, a, b) in enumerate(RUNS):
		if not a:
			continue
		l = _curve([q[:2] for q in pts], 8)
		d = [0.0]
		for p, q in zip(l, l[1:]):
			d.append(d[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
		pins = {}
		for where, i in ((a, 0), (b, -1)):
			pins[d[i]] = HIGH[where] if where[0] != "@" else min(laid[where[1:]], key=lambda r: math.hypot(r[0] - l[i][0], r[1] - l[i][1]))[2]
		for i, q in enumerate(pts):
			if len(q) > 2:
				pins[d[i * 8]] = q[2]
		for other, m in laid.items():
			if "@" + other in (a, b):
				continue
			for i in range(len(l) - 1):
				for j in range(len(m) - 1):
					t = _cross(l[i], l[i + 1], m[j], m[j + 1])
					if t and 60 < d[i] < d[-1] - 60:
						pins[d[i] + t[0] * (d[i + 1] - d[i])] = m[j][2] + t[1] * (m[j + 1][2] - m[j][2])
		at = sorted(pins)
		pick = random.Random(k * 101 + 5)
		waves = [(pick.uniform(170, 420), pick.uniform(0, 6.3), pick.uniform(0.10, 0.24)) for _ in range(3)]
		steep = lambda s: 1.0 if kind == "wing" else (1.25 - 0.55 * smooth_(0, 0.55, s / d[-1])) * (1 + sum(v * math.sin(6.283 * s / u + o) for u, o, v in waves))
		ys = []
		for s in d:
			i = max([j for j in range(len(at) - 1) if at[j] <= s])
			whole = [at[i] + (at[i + 1] - at[i]) * j / 40 for j in range(41)]
			sofar, all_ = 0.0, 0.0
			for u, v in zip(whole, whole[1:]):
				g = steep((u + v) / 2) * (v - u)
				all_ += g
				sofar += g * min(max((s - u) / (v - u), 0.0), 1.0)
			ys.append(pins[at[i]] + (pins[at[i + 1]] - pins[at[i]]) * sofar / all_)
		laid[name] = [(x, z, y, s / d[-1]) for (x, z), y, s in zip(l, ys, d)]
		GRADES[name] = (color, d[-1], [round((pins[u] - pins[v]) / (v - u), 2) for u, v in zip(at, at[1:])])
	return laid


def smooth_(a, b, x):
	t = min(max((x - a) / (b - a), 0.0), 1.0)
	return t * t * (3 - 2 * t)


GRADES = {}
LAID = _lay()

# the hollow every run lies in; those along a crest have none
VALLEYS = [[(x, z, y - 9 * math.sin(math.pi * t)) for x, z, y, t in l if 0.035 < t][::3] for n, l in LAID.items() if n not in ("La Corniche", "L'Arête", "La Traverse", "Le Balcon")]
VALLEYS += [
	[(-330, -960, -384), (-290, -1250, -418), (-210, -1600, -458), (-120, -2000, -500), (-60, -2350, -540), (0, -2750, -622)],      # the way out of the cirque
	[(1660, 1120, 106), (1780, 1010, 101), (1905, 905, 96), (2110, 850, 60), (2290, 700, 0), (2400, 400, -80), (2440, 0, -170), (2440, -500, -260), (2400, -1000, -335), (2320, -1500, -395), (2160, -1860, -432), (2060, -2100, -470), (2000, -2400, -540), (1950, -2780, -628)],     # round the back of the peak
	# the main valley, running west to east past the mouth of the cirque
	[(-6200, -2900, -420), (-3600, -2950, -520), (-1900, -2850, -585), (-900, -2780, -606), (-200, -2760, -613), (500, -2780, -619), (1400, -2800, -624), (2200, -2800, -632), (3300, -2900, -660), (6200, -2700, -720)],
	[(-3300, 200, 0), (-2700, -900, -260), (-2400, -2100, -500), (-2300, -2850, -575)],
	[(3300, 1200, 250), (3300, -200, -80), (3150, -1500, -430), (3050, -2850, -652)],
	[(-1800, 2300, 250), (-3200, 2900, 100), (-5800, 3800, 0)],
	[(700, 3200, 150), (900, 4400, 0), (1000, 5900, -100)],
]


RIDGES = [
	# the cirque's crest, from its south-western foot over the Belvédère, the Col, the summit and the Aiguille to the pass before the peak
	# (no two of its stretches alike: teeth and saddles, and where it steps back a hollow opens under it)
	[(-900, -2500, -500), (-960, -2230, -390), (-1130, -1960, -170), (-1120, -1720, -150), (-1250, -1480, -40), (-1330, -1270, 25), (-1430, -1040, 92), (-1425, -860, 95), (-1452, -690, 142), (-1490, -520, 262), (-1458, -330, 205), (-1492, -90, 385), (-1440, 60, 350), (-1462, 230, 470), (-1340, 440, 485), (-1255, 620, 610), (-1160, 600, 520), (-1090, 780, 640), (-960, 950, 610), (-845, 1130, 745), (-690, 1165, 690), (-560, 1190, 755), SUMMIT, (-230, 1290, 735), (-120, 1240, 660), (30, 1330, 745), (180, 1210, 590), (330, 1190, 672), (430, 1085, 628), (590, 985, 590), (640, 850, 490), (770, 760, 540), (800, 610, 425), (950, 520, 500), (985, 340, 480), (1090, 270, 640), (1190, 90, 700), (1270, -40, 780)],
	# the peak's south-west ridge, over the shoulder down to the mouth of the cirque
	[(1270, -40, 780), (1215, -190, 655), (1165, -330, 640), (1075, -480, 500), (1125, -650, 470), (1020, -800, 350), (1010, -960, 330), (925, -1115, 222), (850, -1290, 185), (790, -1420, 60), (640, -1560, 20), (610, -1800, -190), (450, -1990, -230), (400, -2300, -430), (360, -2550, -560)],
	# spurs running out from the crests, long and short, between the runs: they part the faces into hollows of every size
	[(30, 1330, 745), (95, 1120, 560), (170, 960, 430), (150, 800, 300), (90, 690, 215)],
	[(-690, 1165, 690), (-640, 960, 590)],
	[(-392, 1010, 652), (-385, 890, 568), (-398, 770, 470), (-460, 640, 372)],
	[(-1285, -340, 120), (-1190, -470, 50), (-1075, -560, -40), (-960, -700, -170)],
	[(640, 850, 490), (560, 690, 380), (590, 560, 320)],
	[(950, 520, 500), (850, 470, 420)],
	[(930, 40, 480), (760, 70, 370), (640, 10, 255), (560, -110, 130), (440, -240, -30)],
	[(1020, -800, 350), (760, -640, 260), (640, -720, 130), (480, -690, -20), (300, -720, -160)],
	[(1230, 330, 560), (1150, 480, 440), (1190, 660, 330), (1100, 850, 250)],
	[(1490, 260, 545), (1470, 400, 520), (1560, 520, 460), (1570, 720, 360), (1620, 850, 250)],
	[(1680, -90, 500), (1740, -210, 420), (1870, -260, 330), (1960, -420, 230)],
	[(2085, -200, 418), (2112, -300, 388), (2130, -400, 350)],
	[(1400, -420, 500), (1440, -640, 400), (1465, -820, 280), (1475, -960, 200), (1515, -1130, 105), (1600, -1250, 20), (1660, -1410, -95), (1740, -1480, -180)],
	[(850, -1290, 185), (760, -1240, 110), (560, -1110, -40)],
	# behind and around: the next mountains
	[(-380, 1215, 770), (-480, 1700, 560), (-600, 2300, 640), (-900, 3200, 900), (-1500, 4200, 1300)],
	[(170, 1190, 610), (520, 1450, 560), (950, 1620, 620), (1450, 1690, 700), (1900, 1600, 640), (2300, 1330, 560), (2560, 900, 420), (2740, 300, 330), (2800, -400, 190), (2780, -1100, 20), (2700, -1800, -220), (2600, -2400, -480)],
	[(1450, 1690, 700), (2150, 2250, 800), (2900, 2900, 1250), (4200, 3300, 900)],
	[(-1185, 590, 520), (-1700, 800, 520), (-2400, 1500, 780), (-3800, 1700, 1150), (-5200, 1200, 800)],
	[(-6000, -4200, 500), (-4300, -4600, 850), (-2600, -5000, 520), (-900, -5300, 900), (700, -5000, 620), (2300, -5200, 1050), (4400, -4500, 700), (6000, -4300, 900)],
	[(-900, -5300, 900), (-700, -4500, 250), (-600, -3900, -250)],
	[(2300, -5200, 1050), (1900, -4500, 380), (1500, -3900, -150)],
	[(-4300, -4600, 850), (-3600, -3900, 200)],
	[(4200, 3300, 900), (4600, 1200, 1000), (4300, -800, 750), (4700, -2600, 700)],
	[(4300, -800, 750), (3750, -1200, 200)],
	[(-5200, 1200, 800), (-5000, -800, 950), (-5300, -2600, 600)],
	[(-5000, -800, 950), (-3700, -1000, 260)],
]
# flat groomed ground where lifts start and end: centre line (x, z, y; None: as high as the hill is there), half width.
# You ski in to a lift and come off it onto a place with a view, and the runs leave from its edge.
FLATS = [
	([(-410, 1204, 745.0), (-348, 1196, 743.0)], 19),                       # the summit
	([(-1166, 572, 505.0), (-1130, 556, 503.5)], 18),                       # the Col
	([(-1412, -676, 120.0), (-1380, -696, 118.5)], 17),                     # the Belvédère
	([(412, 1052, 601.0), (450, 1052, 600.0)], 18),                         # the Aiguille
	([(1256, -40, 760.0), (1284, -42, 760.0)], 31),                         # the Dent Blanche
	([(872, -1122, 215.0), (958, -1122, 214.0)], 27),                       # the shoulder of Les Chalets
	([(-690, 182, 70.5), (-585, 174, 69.0)], 23),                           # L'Épaule: one lift ends here, the next begins
	([(290, 142, 90.5), (380, 122, 89.0)], 23),                             # Le Plan, the same
	([(1588, 1112, 109.0), (1628, 1118, 107.5)], 19),                       # by the lake
	([(332, -960, None), (300, -974, None), (286, -992, None)], 12),       # over the park and the jump line
	([(-106, -1002, -316.0), (-84, -995, -315.5)], 17),                     # and at its foot, where the drag lift sets off
	([(-998, -362, None), (-1034, -424, None), (-1050, -424, None)], 14),                       # over the cross
	([(-1138, 240, None), (-1096, 236, None)], 13),                           # over the big jump, and under it
	([(-960, -214, 74.0), (-992, -204, 74.5)], 12),
]

# groomed ways between two places, no run of their own: line (x, z, y; None: as the hill), half width
LINKS = [
	([(-1140, 552, 503.0), (-1136, 430, None), (-1126, 330, None), (-1112, 236, None)], 8),          # from the Col to the big jump,
	([(-966, -218, None), (-985, -290, None), (-997, -358, None)], 8),                              # and from under it to the cross
]

# parts of the mountain with a character of their own: name, kind, middle line, how far it reaches (m).
#   ice: blue crevasses beside the runs                  gorge: walls of rock on both sides of the run in it
#   larch: rust-coloured trees                          frost: every tree white, mist between them
AREAS = [
	("Le Glacier", "ice", [(620, 1120), (900, 1100), (1200, 1100)], 140),
	("Le Couloir", "gorge", [(345, 940), (325, 890), (302, 770)], 85),
	("Le Bois Roux", "larch", [(960, -440), (920, -680), (850, -850)], 170),
	("Les Séracs", "ice", [(1290, 320), (1290, 480), (1390, 620), (1380, 760)], 130),
	("La Forêt Blanche", "frost", [(-1210, -905), (-1000, -1070), (-840, -960), (-700, -1030)], 190),
	("La Grande Crête", "ridge", [(690, 812), (627, 702), (591, 579)], 55),
	("La Crête du Milieu", "ridge", [(176, 890), (165, 770), (95, 634)], 50),
]

# lifts: name, bottom, top
LIFTS = [
	("Télésiège du Village", _round(-26), (-662, 158)),
	("Le Sommet", (-590, 198), (-380, 1192)),
	("Le Belvédère", _round(-72), (-1390, -688)),
	("Les Chalets", _round(81), (882, -1124)),
	("Le Col", _round(-43), (-1150, 555)),
	("Le Plan", _round(39), (318, 116)),
	("L'Aiguille", (376, 148), (428, 1046)),
	("Les Lames", (948, -1096), (1242, -57)),
	("Le Lac", (1604, 1108), (1279, -12)),
	("Les Praz", (1911, -1850), (922, -1146)),
	("La Dent Blanche", (1960, -1828), (1275, -73)),
]

# drag lifts: the same, but the riders stay on the snow, on a groomed track of their own
DRAGS = [
	("Téléski du Parc", (-92, -986), (318, -958)),
	("Téléski du Cross", (-555, -778), (-1034, -436)),
	("Téléski du Tremplin", (-994, -196), (-1130, 226)),
]

# which of the lifts have cabins, not chairs (Guillaume, 2026-12-29: "télécabines")
CABINS = ["Les Chalets", "La Dent Blanche"]

# mountain restaurants: name, place, which way the terrace looks (rad, 0 towards -z, right +)
HUTS = [
	("Refuge de l'Arête", (-600, 990), 0.2),
	("Chalet du Bol", (-402, 640), 0.0),
	("Auberge du Lac", (1630, 930), 0.8),
	("La Table des Mélèzes", (535, -475), -0.9),
	("La Cabane Blanche", (-880, -870), 1.2),
	("Refuge de la Dent", (1555, -345), 1.2),
	("Bergerie des Praz", (1290, -1400), 0.6),
]

# where one run goes over another, on two levels (Guillaume, 2026-12-29: "one above the other, bridges, tunnels"): what it is, the
# run above, the run below, near which place. `bake.over` digs the lower one down and writes down what spans it (info.decks).
#   bridge: a deck as wide as the run        tunnel: a mound of snow over it, long enough to be dark inside
OVER = [
	("bridge", "Le Balcon", "Les Tables", (130, 60)),
	("tunnel", "Le Balcon", "Les Lacets", (-190, 20)),
	("bridge", "Les Tables", "Le Couloir", (343, 640)),
	("bridge", "Le Grand Blanc", "La Dent", (1692, -801)),
	("tunnel", "Le Grand Blanc", "Le Torrent", (1976, -1254)),
]

# galleries: a roof from the wall above a run to pillars on its open side, where it goes under a loaded slope. Run, from, to (m along)
EVEN = {"Les Marmottes": 540}                      # m along: from there it comes evenly down to its end, however the hill lies
GALLERIES = [("La Corniche", 456, 542)]

# the roads (Guillaume, 2026-12-29: "slopes crossing roads"): by which places they go. `bake.road` finds the way there, with its
# hairpins, never steeper than a bus gets up, and how it meets the runs: where a run is easy it goes straight across it, elsewhere in a tunnel under it
ROADS = [
	("Route du Village", [(-150, -2290), (-300, -1010)]),
	("Route des Praz", [(-150, -2200), (900, -2150), (1850, -1960)]),
	("Route de la Bergerie", [(1835, -1935), (1305, -1478), (1660, -1440), (2230, -1240)]),
	("Route de la Forêt", [(-545, -905), (-900, -1180), (-1010, -900), (-1062, -745), (-1108, -650)]),
	("Route de la Combe", [(-104, -908), (60, -745), (240, -700), (290, -320), (540, 245), (618, 140), (648, 300), (700, 175)], 1.5),      # and on up to Le Plan, back and forth through it
	("Route du Lac", [(2390, -1010), (2450, -300), (2440, 200), (2250, 720), (1960, 910), (1700, 1080), (1222, 1036)], 1.5),      # up the eastern valley
]
# the village and Les Praz, for `village.py`: two valley roads joined through each (the end of the first, by way of, the nearer end of the
# second, that one cut short by so many m), and the streets off them. The village lies inside the ring of run ends and lifts, with snow left all round it.
HIGH_ROADS = {"Route de la Combe": 0.115, "Route du Lac": 0.13}      # gentler, so that they can meet each run at its own height
THROUGH = [
	("Route du Village", "Route de la Forêt", [(-291, -1003), (-298, -960), (-322, -908), (-372, -886), (-440, -888), (-500, -888), (-536, -898)], 24),
	("Route des Praz", "Route de la Bergerie", [(1856, -1941), (1906, -1925)], 24),
]
UP = ["Route de la Combe", "Route du Lac"]                                    # starts in a street
STREETS = [
	[(-322, -908), (-312, -850), (-324, -790), (-317, -694)],                                             # up to the snow
	[(-372, -886), (-392, -830), (-406, -770), (-384, -712), (-317, -694), (-256, -702), (-222, -752), (-222, -822), (-250, -868), (-322, -908)],
	[(-400, -800), (-324, -806), (-223, -800)],
	[(-268, -699), (-263, -655), (-262, -600), (-257, -560)],                                            # up between two runs
	[(-222, -752), (-196, -706), (-166, -668), (-158, -606)],                                # and between two more
	[(-250, -868), (-196, -874), (-142, -884), (-104, -908)],                                             # out to the park's lift
	[(1906, -1928), (1938, -1962), (2000, -1972), (2062, -1950), (2092, -1908), (2088, -1862)],
	[(2000, -1972), (1996, -1921), (1990, -1880)],
	[(1230, 1040), (1194, 992), (1232, 956), (1290, 964), (1342, 998), (1352, 1036), (1296, 1050), (1240, 1052)],       # Le Lac
	[(1290, 964), (1268, 1006), (1264, 1053)],
]
TOWNS = [                                                     # x, z, how far each way, how many big ones; how many houses
	((-312, -745, 260, 290, 0.5), 96), ((1995, -1900, 180, 120, 0.16), 34),
	((-880, -1440, 130, 130, 0.0), 11),                       # where the forest road turns
	((160, -720, 130, 75, 0.1), 15),                          # La Combe, on the hill between Le Passage and Combe Noire
	((-470, -885, 95, 50, 0.1), 10),                          # by the end of La Forêt Blanche
	((-1000, -960, 80, 110, 0.0), 9),                         # at the end of the forest road
	((-290, -1400, 90, 130, 0.0), 11),                        # in the valley below the village
	((120, -2075, 130, 90, 0.0), 11),                         # on the road to Les Praz
	((2270, -1200, 110, 110, 0.0), 10),                       # at the end of the Bergerie road
	# higher up (Guillaume, 2026-12-30: "I think we can have villages higher up in the mountains")
	((600, 230, 190, 160, 0.3), 34),                          # Le Plan, on the shoulder under La Haute Route
	((290, -300, 140, 120, 0.0), 14),                         # the clearing below it
	((1330, 990, 220, 130, 0.3), 32),                         # Le Lac, on the plateau
	((-1070, -750, 90, 110, 0.0), 10),                        # under Le Belvédère
]
CHURCH = [(-338, -864, 0.12)]

# what else there is to stop at, right beside the runs (Guillaume, 2026-12-29: "restaurants in the side of the slopes, picnic tables
# with skiers on it"); `bake.halts` finds the places: small restaurants, and how many places with picnic tables
CABANES = ["La Crêperie", "Chez Fine", "Le Bivouac", "La Marmotte", "La Buvette", "Le Trappeur", "La Tartine", "L'Étape", "La Cabane aux Gaufres", "Le Grand Bol"]
PICNICS = 20

# along PARK, JUMP line: [m from its start, height, up, table, down]
PARK = [(262, -981), (-90, -1010)]   # the line of the jumps
JUMPS = [[26, 1.9, 10, 7, 24], [108, 2.4, 12, 9, 30], [194, 2.8, 13, 11, 34], [278, 1.6, 11, 4, 26]]
# the jump line: beside the park, each one bigger than the last (Guillaume, 2026-12-29: "jump runs")
LINE = [(262, -1015), (-190, -1060)]
BENDS = {"line": 212, "air": 276, "park": 292}              # m down each of the three, where its hill starts to bend out onto the flat
LINE_JUMPS = [[36, 1.7, 8, 4, 26], [118, 2.6, 11, 6, 34], [202, 3.5, 13, 9, 44], [300, 4.6, 16, 13, 56]]
BIG_AIR = [(-1092, 222), (-962, -196)]  # one kicker, alone, for distance
BIG_JUMP = [150, 7.0, 22, 9, 88]

# where the hill does something (Guillaume, 2026-12-29: "I want the landscape to be believable: nets, crossing slopes, real corniches, slow
# slope breaking into a drop, you name it"). Each on a run, near so many m down it; `bake.spots` finds the best place within reach.
#   run, wish, m of nearly flat ground before it, how steep the drop is, how high, how deep the dip below it
BREAKS = [
	("Combe Noire", 640, 80, 0.92, 44, 5),
	("La Dent", 760, 85, 0.92, 48, 5),
	("Le Couloir", 640, 60, 0.90, 34, 5),
	("Le Grand Bol", 430, 75, 0.78, 34, 4),
	("Le Bois Roux", 560, 70, 0.78, 32, 4),
	("Le Schuss", 520, 80, 0.80, 38, 6),
	("La Haute Route", 420, 60, 0.74, 26, 4),
	("Les Lacets", 760, 70, 0.58, 20, 3),
	("Le Grand Blanc", 1000, 70, 0.58, 20, 3),
	("Le Vallon du Lac", 700, 70, 0.58, 18, 3),
]
# cornices: snow the wind has built out over an edge, hanging over a loaded slope; the run goes through a gap in them.
#   run, wish, how far they reach to its left and right, how high
CORNICES = [
	("Le Grand Bol", 170, 120, 100, 5.0),
	("Les Séracs", 260, 110, 110, 5.5),
	("Le Vallon du Lac", 330, 70, 110, 4.5),
	("La Dent", 330, 100, 90, 5.5),
	("Les Tables", 330, 110, 40, 4.5),
	("L'Arête", 480, 0, 100, 5.0),
]
# bands of rock across the slope, open where the run comes through: round by the gap, or over it
BANDS = [
	("Le Bois Roux", 880, 100, 110, 6.0),
	("Combe Noire", 1000, 90, 100, 6.5),
	("Le Torrent", 760, 100, 90, 5.5),
	("Le Grand Bol", 700, 100, 90, 6.0),
]
# rock standing up in the middle of a run, level with the snow above it and a wall below: left, right, or over
ISLES = [("Le Schuss", 790, 6.5), ("Les Séracs", 640, 6.0), ("Le Grand Blanc", 1500, 5.0), ("Les Lacets", 1300, 5.0)]      # run, wish, how high
# long ridges between the runs, no run on them (Guillaume, 2026-12-28: a run is never on a crest): the wind has scraped their backs to hard
# snow and left what it took on the lee side. Down along the top, and off it to either side: name, its line, how high, how far its feet reach
CRESTS = [
	("La Grande Crête", [(668, 880), (690, 812), (656, 758), (627, 702), (609, 640), (591, 579), (564, 521), (550, 470)], 29, 58),
	("La Crête du Milieu", [(190, 980), (176, 934), (176, 870), (175, 806), (157, 746), (123, 692), (95, 634), (98, 571), (106, 520)], 21, 44),
	("La Crête des Bois", [(-1205, 40), (-1199, -18), (-1187, -81), (-1158, -138), (-1125, -193), (-1090, -236)], 15, 40),
]
# where a run crosses a flank it leans with it: run, from, to, how much
SIDES = [("La Balade", 90, 300, 0.24), ("Le Passage", 330, 560, 0.22), ("La Haute Route", 560, 760, 0.30), ("Le Vallon du Lac", 900, 1120, 0.22), ("Les Séracs", 860, 1040, 0.30)]
# runs that come out of a couloir onto the cone of what fell down it
FANS = ["Le Couloir"]
