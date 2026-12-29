"""The mountain as drawn by hand. Metres; x right, y up, z towards the top.

Lines are lists of (x, z, y). `bake.py` stretches a surface over them, lets water and wind work
on it, then lays the snow and what people built.

The shape (Guillaume, 2026-12-29: "more like a real mountain, not laid out flat one slope along the other. Either a cirque,
around a mount, probably a bit of both"): a cirque with the village in the middle of its floor, and runs coming down to it from
the west, the north and the east; and in the east a peak by itself, the Dent Blanche, with runs down every side of it: to
the village, to the lake behind it in the north, and round its far side to Les Praz.
"""
import math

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


def _sway(way, wide, leg=100.0, first=1):
	"""A run's middle line made to swing across the hill, leg after leg, `wide` m to either side."""
	d = [0.0]
	for a, b in zip(way, way[1:]):
		d.append(d[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
	n = max(int(d[-1] / leg), 2)
	out = [tuple(way[0][:2])]
	for k in range(1, n):
		s = d[-1] * k / n
		i = max(j for j in range(len(d) - 1) if d[j] <= s)
		t = (s - d[i]) / (d[i + 1] - d[i])
		x, z = [way[i][c] + (way[i + 1][c] - way[i][c]) * t for c in (0, 1)]
		# across: from a while before to a while after
		a, b = [_at(way, d, min(max(s + o, 0), d[-1])) for o in (-90, 90)]
		l = math.hypot(b[0] - a[0], b[1] - a[1])
		w = wide * first * (-1) ** k * min(1.0, k / 1.5, (n - k) / 1.5)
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
HIGH = {"S": 745.0, "K": 505.0, "W": 120.0, "A": 600.0, "P": 760.0, "J": 215.0, "M": 70.0, "V": -380.0, "B": 110.0, "H": -430.0}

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
#   cross: wide turns built up into banks, and between them rolls and tables from edge to edge (Guillaume, 2026-12-29: "cross
#   runs"), drawn as it is to be: nothing stands in it
RUNS = [
	# the cirque, from the west round to the east
	("La Corniche", "blue", 10, "ledge", [(-1176, 540), (-1290, 380), (-1345, 180), (-1365, -40), (-1400, -260), (-1395, -480), (-1400, -665)], 34, "KW"),
	("La Forêt Blanche", "blue", 11, "woods", [(-1384, -710), (-1310, -850), (-1150, -950), (-960, -940), (-800, -1000), (-650, -930), _round(-92)], 46, "WV"),
	("Le Goulet", "red", 11, "pipe", [(-1122, 562), (-1010, 410), (-960, 190), (-840, -30), (-720, -230), (-590, -420), (-500, -580), _round(-34)], 42, "KV"),
	("Le Ruisseau", "blue", 11, "stream", [(-650, 150), (-690, -10), (-620, -190), (-520, -340), (-440, -500), _round(-19)], 44, "MV"),
	("La Passerelle", "blue", 13, "slalom", [(-620, 152), (-520, 10), (-470, -160), (-390, -330), (-370, -490), _round(-8)], 34, "MV"),
	("L'Arête", "red", 9, "ledge", [(-405, 1196), (-560, 1130), (-700, 1020), (-840, 890), (-960, 760), (-1060, 640), (-1130, 580)], 30, "SK"),
	("Le Grand Bol", "red", 9, "pitches", [(-404, 1180), (-445, 1000), (-430, 800), (-330, 600), (-300, 400), (-330, 180), (-300, -60), (-270, -300), _round(3)], 44, "SV"),
	("Les Lacets", "blue", 13, "giant", [(-362, 1176), (-250, 1030), (-150, 860), (-130, 660), (-60, 470), (-90, 250), (-130, 30), (-160, -220), (-200, -440), _round(13)], 62, "SV"),
	("Le Couloir", "black", 8, "walls", [(406, 1042), (322, 870), (290, 680), (200, 480), (150, 280), (60, 70), (-20, -140), (-90, -360), _round(23)], 40, "AV"),
	("Les Tables", "blue", 11, "jumps", [(446, 1034), (504, 850), (480, 650), (400, 440), (360, 240), (250, 40), (160, -170), (60, -380), _round(42)], 48, "AV"),
	("La Haute Route", "red", 9, "kickers", [(1254, -21), (1140, 130), (1000, 260), (850, 330), (700, 300), (570, 180), (440, 20), (330, -160), (190, -350), _round(51)], 36, "PV"),
	("Combe Noire", "black", 8, "walls", [(1246, -42), (1080, -62), (900, -145), (720, -230), (540, -330), (360, -420), (180, -540), _round(61)], 38, "PV"),
	("Le Bois Roux", "red", 8, "pitches", [(1256, -62), (1125, -230), (950, -330), (760, -420), (580, -540), (380, -630), (180, -690), _round(72)], 40, "PV"),
	("Le Passage", "blue", 11, "kickers", [(886, -1112), (735, -1035), (560, -960), (400, -900), (220, -850), (40, -860), _round(90)], 44, "JV"),
	# the north side of the peak, and of the cirque
	("Le Glacier", "blue", 11, "jumps", [(452, 1062), (620, 1130), (800, 1080), (980, 1130), (1170, 1080), (1360, 1130), (1572, 1112)], 44, "AB"),
	("Les Séracs", "red", 10, "pitches", [(1267, -16), (1240, 160), (1310, 350), (1330, 550), (1420, 740), (1480, 930), (1586, 1088)], 44, "PB"),
	("Le Vallon du Lac", "blue", 11, "kickers", [(1290, -26), (1450, 90), (1610, 230), (1720, 420), (1790, 620), (1800, 820), (1750, 980), (1624, 1096)], 48, "PB"),
	# and its far side
	("Le Grand Blanc", "blue", 13, "jumps", [(1296, -42), (1480, -60), (1700, -30), (1910, -110), (2080, -270), (2190, -480), (2240, -720), (2250, -960), (2230, -1200), (2170, -1430), (2090, -1640), (2050, -1832)], 48, "PH"),
	("Le Torrent", "red", 10, "stream", [(1290, -58), (1450, -190), (1620, -280), (1770, -410), (1880, -590), (1950, -800), (1980, -1020), (2010, -1240), (2040, -1450), (2020, -1650), (2020, -1830)], 44, "PH"),
	("La Dent", "black", 8, "walls", [(1283, -64), (1380, -235), (1480, -420), (1570, -620), (1660, -820), (1740, -1020), (1820, -1230), (1890, -1430), (1940, -1640), (1976, -1828)], 40, "PH"),
	("Le Schuss", "red", 13, "giant", [(1265, -68), (1235, -260), (1290, -470), (1340, -680), (1430, -880), (1520, -1080), (1630, -1270), (1740, -1460), (1850, -1650), (1944, -1826)], 50, "PH"),
	("Le Hameau", "red", 10, "hamlet", [(924, -1128), (1085, -1195), (1240, -1320), (1400, -1430), (1560, -1570), (1720, -1700), (1914, -1830)], 42, "JH"),
	("Le Sous-Bois", "blue", 11, "woods", [(908, -1156), (975, -1330), (1090, -1500), (1250, -1640), (1440, -1750), (1650, -1810), (1884, -1850)], 44, "JH"),
	("La Traverse", "blue", 9, "path", [(-112, 580), (-220, 500), (-340, 420), (-450, 330), (-540, 240), (-616, 186)], 0, ""),
	("Le Cross", "red", 10, "cross", [(-994, -369), (-927, -386), (-865, -411), (-845, -497), (-801, -549), (-711, -532), (-648, -556), (-629, -644), (-582, -690), (-509, -699)], 0, ""),
]
PISTES = [(n, c, w, _sway(_curve(l, 4), wide, first=1 if i % 2 else -1) if wide else l, kind) for i, (n, c, w, kind, l, wide, _) in enumerate(RUNS)]


def _fall(t):
	"""How much of its height is left `t` of the way down: steep at the top, easier at the foot, as ice leaves a cirque."""
	return 0.83 * (1 - t) + 0.17 * (1 - t) ** 2.4


def _heights(way, a, b):
	l = _curve(way)
	d = [0.0]
	for p, q in zip(l, l[1:]):
		d.append(d[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
	return [(x, z, b + (a - b) * _fall(s / d[-1]), s / d[-1]) for (x, z), s in zip(l, d)]


LAID = {n: _heights(l, HIGH[ab[0]], HIGH[ab[1]]) for n, _, _, _, l, _, ab in RUNS if ab}

# the hollow every run lies in; those along a crest have none
VALLEYS = [[(x, z, y - 9 * math.sin(math.pi * t)) for x, z, y, t in l if (0.18 if n == "La Haute Route" else 0.035) < t][::3] for n, l in LAID.items() if n not in ("La Corniche", "L'Arête", "Le Glacier")]
VALLEYS += [
	[(-330, -960, -384), (-290, -1250, -418), (-210, -1600, -458), (-120, -2000, -500), (-60, -2350, -540), (0, -2750, -622)],      # the way out of the cirque
	[(1660, 1120, 106), (1780, 1010, 101), (1905, 905, 96), (2110, 850, 60), (2290, 700, 0), (2400, 400, -80), (2440, 0, -170), (2440, -500, -260), (2400, -1000, -335), (2320, -1500, -395), (2160, -1860, -432), (2060, -2100, -470), (2000, -2400, -540), (1950, -2780, -628)],     # round the back of the peak
	[(450, 1062, 598), (620, 1130, 470), (800, 1080, 360), (980, 1130, 280), (1170, 1080, 210), (1360, 1130, 155), (1572, 1112, 110)],
	# the main valley, running west to east past the mouth of the cirque
	[(-6200, -2900, -420), (-3600, -2950, -520), (-1900, -2850, -585), (-900, -2780, -606), (-200, -2760, -613), (500, -2780, -619), (1400, -2800, -624), (2200, -2800, -632), (3300, -2900, -660), (6200, -2700, -720)],
	[(-3300, 200, 0), (-2700, -900, -260), (-2400, -2100, -500), (-2300, -2850, -575)],
	[(3300, 1200, 250), (3300, -200, -80), (3150, -1500, -430), (3050, -2850, -652)],
	[(-1800, 2300, 250), (-3200, 2900, 100), (-5800, 3800, 0)],
	[(700, 3200, 150), (900, 4400, 0), (1000, 5900, -100)],
]


def _rib(a, b, high, t0=0.10, t1=0.80):
	"""Between two runs that go down side by side: higher than both, dying out towards the foot."""
	p, q, out = LAID[a], LAID[b], []
	for t in [t0 + (t1 - t0) * k / 9 for k in range(10)]:
		u, v = [min(l, key=lambda r: abs(r[3] - t)) for l in (p, q)]
		if math.hypot(u[0] - v[0], u[1] - v[1]) > 85:
			out.append(((u[0] + v[0]) / 2, (u[1] + v[1]) / 2, (u[2] + v[2]) / 2 + high * math.sin(math.pi * min(1.0, 0.25 + 0.75 * (t - t0) / (t1 - t0) )) ** 0.7))
	return out


RIDGES = [
	# the cirque's crest, from its south-western foot over the Belvédère, the Col, the summit and the Aiguille to the pass before the peak
	[(-900, -2500, -500), (-1010, -2150, -330), (-1180, -1750, -110), (-1330, -1300, 30), (-1430, -950, 105), (-1445, -690, 140), (-1462, -400, 225), (-1435, -40, 335), (-1405, 200, 415), (-1320, 440, 492), (-1185, 590, 520), (-1040, 760, 575), (-820, 985, 660), (-600, 1160, 725), SUMMIT, (-120, 1230, 690), (170, 1190, 610), (430, 1085, 628), (640, 900, 520), (800, 690, 440), (930, 480, 455), (1070, 260, 560), (1190, 90, 700), (1270, -40, 780)],
	# the peak's south-west ridge, over the shoulder down to the mouth of the cirque
	[(1270, -40, 780), (1185, -330, 610), (1090, -620, 450), (985, -900, 300), (905, -1130, 222), (800, -1380, 100), (660, -1650, -70), (520, -1950, -260), (400, -2300, -430), (360, -2550, -560)],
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
RIBS = [("La Forêt Blanche", "Le Goulet", 30, 0.25, 0.75), ("Le Goulet", "Le Grand Bol", 60, 0.12, 0.42), ("Le Goulet", "Le Ruisseau", 34, 0.55, 0.85), ("La Passerelle", "Le Grand Bol", 26, 0.55, 0.85), ("Le Ruisseau", "La Passerelle", 20, 0.3, 0.8),
	("Le Grand Bol", "Les Lacets", 46, 0.12, 0.8), ("Les Lacets", "Le Couloir", 58, 0.10, 0.82), ("Le Couloir", "Les Tables", 46, 0.12, 0.8), ("Les Tables", "La Haute Route", 40, 0.5, 0.85),
	("La Haute Route", "Combe Noire", 50, 0.18, 0.82), ("Combe Noire", "Le Bois Roux", 44, 0.12, 0.8), ("Le Bois Roux", "Le Passage", 44, 0.45, 0.85),
	("Les Séracs", "Le Vallon du Lac", 52, 0.14, 0.8), ("Le Vallon du Lac", "Le Grand Blanc", 60, 0.12, 0.36), ("Le Grand Blanc", "Le Torrent", 44, 0.14, 0.86), ("Le Torrent", "La Dent", 40, 0.14, 0.84),
	("La Dent", "Le Schuss", 44, 0.14, 0.84), ("Le Schuss", "Le Hameau", 40, 0.62, 0.86), ("Le Hameau", "Le Sous-Bois", 34, 0.2, 0.8)]
RIDGES += [r for r in (_rib(*r) for r in RIBS) if len(r) > 2]

# flat groomed ground where lifts start and end: centre line (x, z, y; None: as high as the hill is there), half width.
# You ski in to a lift and come off it onto a place with a view, and the runs leave from its edge.
FLATS = [
	([(-410, 1204, 745.0), (-348, 1196, 743.0)], 19),                       # the summit
	([(-1166, 572, 505.0), (-1130, 556, 503.5)], 18),                       # the Col
	([(-1412, -676, 120.0), (-1380, -696, 118.5)], 17),                     # the Belvédère
	([(412, 1052, 601.0), (450, 1052, 600.0)], 18),                         # the Aiguille
	([(1256, -40, 760.0), (1284, -42, 760.0)], 31),                         # the Dent Blanche
	([(886, -1126, 215.0), (916, -1138, 214.0)], 25),                       # the shoulder of Les Chalets
	([(-656, 172, 70.0), (-618, 172, 69.0)], 18),                           # L'Épaule
	([(1588, 1112, 109.0), (1628, 1118, 107.5)], 19),                       # by the lake
	([(332, -960, None), (300, -974, None), (286, -992, None)], 12),       # over the park and the jump line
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
	("Le Couloir", "gorge", [(350, 900), (290, 680), (200, 480), (150, 280), (90, 130)], 95),
	("Le Bois Roux", "larch", [(860, -380), (580, -540), (250, -670)], 190),
	("Les Séracs", "ice", [(1310, 350), (1330, 550), (1430, 760)], 140),
	("La Forêt Blanche", "frost", [(-1220, -900), (-960, -950), (-700, -950)], 200),
]

# lifts: name, bottom, top
LIFTS = [
	("Télésiège du Village", _round(-26), (-638, 160)),
	("Le Sommet", _round(-2), (-380, 1192)),
	("Le Belvédère", _round(-72), (-1390, -688)),
	("Les Chalets", _round(81), (882, -1124)),
	("Le Col", _round(-43), (-1150, 555)),
	("L'Aiguille", _round(32), (428, 1046)),
	("Les Lames", _round(66), (1242, -57)),
	("Le Lac", (1604, 1108), (1279, -12)),
	("Les Praz", (1900, -1842), (922, -1146)),
	("La Dent Blanche", (1960, -1828), (1275, -73)),
]

# drag lifts: the same, but the riders stay on the snow, on a groomed track of their own
DRAGS = [
	("Téléski du Parc", (-60, -930), (318, -958)),
	("Téléski du Cross", (-566, -770), (-1034, -436)),
	("Téléski du Tremplin", (-994, -196), (-1130, 226)),
]

# which of the lifts have cabins, not chairs (Guillaume, 2026-12-29: "télécabines")
CABINS = ["Les Chalets", "La Dent Blanche"]

# mountain restaurants: name, place, which way the terrace looks (rad, 0 towards -z, right +)
HUTS = [
	("Refuge de l'Arête", (-520, 1085), 0.2),
	("Chalet du Bol", (-215, 560), 0.0),
	("Auberge du Lac", (1800, 960), 0.8),
	("La Table des Mélèzes", (470, -480), -0.9),
	("La Cabane Blanche", (-880, -870), 1.2),
	("Refuge de la Dent", (1560, -290), 1.2),
	("Bergerie des Praz", (1300, -1550), 0.6),
]

# along PARK, JUMP line: [m from its start, height, up, table, down]
PARK = [(262, -981), (-90, -1010)]   # the line of the jumps
JUMPS = [[26, 1.9, 10, 7, 24], [108, 2.4, 12, 9, 30], [194, 2.8, 13, 11, 34], [278, 1.6, 11, 4, 26]]
# the jump line: beside the park, each one bigger than the last (Guillaume, 2026-12-29: "jump runs")
LINE = [(262, -1015), (-190, -1060)]
BENDS = {"line": 212, "air": 276, "park": 292}              # m down each of the three, where its hill starts to bend out onto the flat
LINE_JUMPS = [[36, 1.7, 8, 4, 26], [118, 2.6, 11, 6, 34], [202, 3.5, 13, 9, 44], [300, 4.6, 16, 13, 56]]
BIG_AIR = [(-1092, 222), (-962, -196)]  # one kicker, alone, for distance
BIG_JUMP = [150, 7.0, 22, 9, 88]
