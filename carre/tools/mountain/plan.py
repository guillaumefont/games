"""The mountain as drawn by hand. Metres; x right, y up, z towards the top; (0, 0, 0) is just under the shoulder.

Lines are lists of (x, z, y). `bake.py` stretches a surface over them, lets water, avalanches and wind work
on it, then lays the snow and what people built.
"""

# the playable tile
X0, Z0 = -1536, -2300
CELL = 2.0
NX, NZ = 1536, 2048            # to x 1536, z 1796

SUMMIT = (-180, 1480, 760)

RIDGES = [
	# the crest: west shoulder, summit, saddle, the needle, east arm
	[(-2300, -900, 250), (-1900, -100, 330), (-1500, 420, 430), (-1290, 850, 520), (-960, 1190, 570), (-600, 1370, 640), (-180, 1480, 760),
		(180, 1400, 640), (430, 1290, 590), (720, 1230, 690), (1000, 1010, 560), (1250, 640, 430), (1430, 160, 330), (1650, -500, 220), (1900, -1300, 60)],
	# the central spur, from the summit down to the shoulder
	[(-180, 1480, 760), (-120, 1220, 575), (-60, 940, 415), (40, 660, 280), (60, 420, 180), (30, 220, 95)],
	# a rock rib splitting the west bowl
	[(-960, 1190, 570), (-880, 900, 400), (-790, 640, 262), (-740, 420, 170)],
	# the blades: ribs under the needle
	[(720, 1230, 690), (640, 960, 455), (590, 760, 322)],
	[(1000, 1010, 560), (880, 740, 350), (820, 560, 235)],
	# lower spurs, in the woods
	[(-740, 420, 190), (-700, 100, 112), (-650, -300, -22), (-610, -760, -196), (-570, -1150, -372), (-560, -1420, -520)],
	[(330, 130, 88), (400, -60, 38), (430, -420, -78), (420, -800, -216), (360, -1160, -362), (300, -1420, -505)],
	[(1430, 160, 330), (1150, -160, 190), (1010, -560, 30), (900, -1000, -180), (830, -1350, -372), (800, -1650, -540)],
	# behind and around: the next mountains
	[(-180, 1480, 760), (-400, 2300, 600), (-900, 3200, 900), (-1500, 4200, 1300)],
	[(720, 1230, 690), (1500, 2200, 800), (2600, 2900, 1250), (4200, 3300, 900)],
	[(-1290, 850, 520), (-2400, 1500, 780), (-3800, 1700, 1150), (-5200, 1200, 800)],
	[(-6000, -4200, 500), (-4300, -4600, 850), (-2600, -5000, 520), (-900, -5300, 900), (700, -5000, 620), (2300, -5200, 1050), (4400, -4500, 700), (6000, -4300, 900)],
	[(-900, -5300, 900), (-700, -4300, 250), (-600, -3700, -250)],
	[(2300, -5200, 1050), (1900, -4300, 380), (1500, -3700, -150)],
	[(-4300, -4600, 850), (-3600, -3800, 200)],
	[(4200, 3300, 900), (4600, 1200, 1000), (4300, -800, 750), (4700, -2600, 700)],
	[(4300, -800, 750), (3300, -1200, 200)],
	[(-5200, 1200, 800), (-5000, -800, 950), (-5300, -2600, 600)],
	[(-5000, -800, 950), (-3700, -1000, 260)],
]

VALLEYS = [
	# the great bowl under the west crest, its gully, and down through the woods to the village
	[(-480, 1130, 432), (-440, 860, 285), (-390, 600, 178), (-360, 360, 88), (-370, 100, -8), (-390, -200, -122), (-370, -600, -262), (-330, -1000, -402), (-280, -1350, -500), (-240, -1640, -588)],
	# the open slope under the shoulder, between the two woods: no run on it, only snow
	[(0, 0, 0), (0, -90, -34), (43, -162, -57), (21, -230, -81), (16, -299, -104), (48, -376, -130), (47, -466, -159), (-13, -530, -181), (38, -596, -204), (7, -664, -228), (-3, -752, -254), (18, -836, -279), (-3, -920, -307), (-3, -1010, -340), (-3, -1100, -357), (-3, -1154, -360)],
	# the far west combe
	[(-1130, 640, 325), (-1080, 300, 178), (-1040, -100, 10), (-1010, -550, -170), (-930, -1050, -380), (-780, -1500, -520), (-560, -1800, -600)],
	# the couloir side: under the saddle to the frozen lake, then the east valley
	[(330, 1090, 440), (330, 820, 300), (350, 560, 190), (470, 330, 112), (640, 240, 100), (745, 60, 58), (730, -300, -108), (680, -700, -268), (610, -1100, -428), (420, -1500, -545), (150, -1750, -600)],
	[(1010, 560, 270), (940, 380, 160), (760, 260, 101)],
	# the main valley, running west to east past the village
	[(-6200, -2700, -420), (-3600, -2600, -520), (-1900, -2300, -585), (-900, -2050, -606), (-200, -1960, -613), (500, -2000, -619), (1500, -2300, -632), (3200, -2600, -660), (6200, -2500, -720)],
	[(-3300, 200, 0), (-2700, -900, -260), (-2400, -2100, -560)],
	[(2700, 1200, 250), (2500, -200, -80), (2300, -1500, -430), (2100, -2300, -636)],
	[(-1800, 2300, 250), (-3200, 2900, 100), (-5800, 3800, 0)],
	[(700, 3200, 150), (900, 4400, 0), (1000, 5900, -100)],
]

# frozen lake: x, z, radius x, radius z, level
LAKE = (660, 262, 105, 62, 99.0)

# flat groomed ground where lifts start and end: centre line (x, z, y; None: as high as the hill is there), half width.
# You ski in to a lift and come off it onto a place with a view, and the runs leave from its edge.
FLATS = [
	([(-252, 66, 2.0), (-196, 52, 4.4), (-112, 56, 1.2)], 21),              # the shoulder: Village's top, Grand Bol and Le Sommet
	([(-236, 1458, 737.0), (-184, 1448, 735.0)], 19),                        # the summit
	([(-722, 1310, 603.0), (-684, 1303, 601.0)], 18),                        # Le Grand Bol's top
	([(722, 188, 99.6), (668, 186, 98.4)], 17),                              # by the lake: L'Aiguille's top
	([(640, 1108, None), (672, 1104, None)], 17),                            # Les Lames' top
	([(618, 142, None), (628, 140, None)], 15),                              # Les Lames' foot, under the lake
	([(346, -20, None), (313, -32, None)], 11),                              # over the snowpark
	([(346, -592, None), (302, -590, None)], 13),                            # and under it
]

# groomed ways between two places, no run of their own: line (x, z, y; None: as the hill), half width
LINKS = [
	([(676, 182, 98.4), (652, 164, 88.0), (630, 146, None)], 9),             # from L'Aiguille down to Les Lames
]

# groomed runs: name, colour, half width, centre line (heights come from the snow itself, smoothed), what is
# built on it. Later ones fit themselves to earlier ones where they cross. No moguls and no ripples on any of
# them (Guillaume, 2026-12-27): smooth snow, and kickers to fly off.
#   kickers: one now and then, narrower than the run      jumps: tabletops, one after another
#   slalom, giant: smooth, with gates                     walls: as steep as it gets, with ledges between
#   pitches: ledge, jump, steep pitch                       path: an even grade, dug out
PISTES = [
	("Grande Arête", "blue", 13, [(-184, 1448), (-120, 1418), (-20, 1330), (30, 1180), (-70, 1040), (-30, 880), (90, 740), (130, 580), (40, 430), (-40, 320), (-125, 215), (-148, 120), (-134, 68)], "jumps"),
	("Le Bol", "red", 15, [(-690, 1304), (-645, 1262), (-600, 1150), (-520, 1040), (-540, 880), (-430, 750), (-480, 600), (-380, 470), (-410, 330), (-345, 215), (-300, 120), (-270, 72)], "pitches"),
	("Les Mélèzes", "red", 14, [(-202, 46), (-232, -20), (-240, -130), (-190, -290), (-280, -430), (-230, -600), (-300, -760), (-210, -920), (-260, -1080), (-160, -1230), (-220, -1390), (-170, -1540), (-168, -1682)], "pitches"),
	("Lac Blanc", "blue", 13, [(650, 1106), (560, 1010), (510, 860), (440, 700), (470, 540), (430, 420), (500, 300), (590, 200), (598, 130), (590, 60), (640, -100), (570, -270), (620, -430), (540, -600), (580, -780), (500, -960), (530, -1140), (400, -1300), (330, -1450), (130, -1580), (20, -1650), (-22, -1684)], "kickers"),
	("La Traverse", "blue", 11, [(452, 545), (340, 400), (250, 270), (110, 160), (-20, 105), (-84, 56)], "kickers"),
	("Combe Noire", "black", 12, [(-1130, 1010), (-1110, 820), (-1130, 640), (-1080, 460), (-1070, 280), (-1040, 100), (-1030, -100), (-1000, -300), (-975, -500), (-940, -700), (-890, -900), (-840, -1090), (-740, -1290), (-600, -1450), (-430, -1570), (-280, -1640), (-172, -1686)], "walls"),
	("Le Mur", "black", 12, [(676, 1106), (708, 1000), (735, 860), (742, 720), (728, 580), (700, 440), (672, 335)], "walls"),
	("Les Crêtes", "blue", 11, [(-712, 1306), (-790, 1235), (-880, 1175), (-960, 1130), (-1050, 1065), (-1125, 1010)], "path"),
	("Le Stade", "blue", 14, [(-238, 52), (-292, -10), (-370, -90), (-400, -250), (-395, -420), (-385, -580), (-330, -720), (-262, -840)], "slalom"),
	("La Diagonale", "blue", 13, [(92, 738), (0, 690), (-110, 640), (-230, 600), (-340, 545), (-440, 480), (-485, 390), (-450, 300), (-370, 205), (-310, 125), (-272, 74)], "giant"),
	("Le Petit Bois", "red", 9, [(-192, -285), (-125, -400), (-150, -540), (-230, -680), (-330, -800), (-380, -940), (-340, -1090), (-250, -1210), (-140, -1300), (-105, -1420), (-120, -1540), (-146, -1682)], "pitches"),
	("Les Tables", "blue", 13, [(706, 184), (716, 100), (700, 10), (740, -110), (735, -280), (705, -450), (715, -640), (650, -830), (640, -1000), (560, -1160), (430, -1280)], "jumps"),
	("La Liaison", "blue", 9, [(594, 90), (520, 40), (440, 5), (352, -20)], "path"),
	("Le Retour", "blue", 9, [(318, -594), (350, -690), (430, -800), (500, -890), (550, -970), (574, -1030)], "kickers"),
]

# parts of the mountain with a character of their own: name, kind, middle line, how far it reaches (m).
#   ice: blue towers and crevasses beside the runs      gorge: walls of rock on both sides of the run in it
#   larch: rust-coloured trees                          frost: every tree white, mist between them
#   needles: tall splinters of rock
AREAS = [
	("Le Glacier", "ice", [(-690, 1190), (-610, 1060), (-590, 900), (-500, 760)], 150),
	("Le Couloir", "gorge", [(-1125, 760), (-1080, 460), (-1070, 280), (-1040, 100), (-1030, -100), (-1000, -300)], 90),
	("Le Bois Roux", "larch", [(-230, -90), (-250, -330), (-260, -600)], 240),
	("La Forêt Blanche", "frost", [(-320, -860), (-240, -1100), (-140, -1330), (-140, -1480)], 230),
	("Les Aiguilles", "needles", [(610, 1040), (540, 860), (720, 800), (735, 600)], 140),
]

# lifts: name, bottom, top
LIFTS = [
	("Télésiège du Village", (-150, -1690), (-180, 50)),
	("Le Sommet", (-112, 58), (-212, 1455)),
	("Le Grand Bol", (-252, 66), (-696, 1308)),
	("L'Aiguille", (-10, -1690), (702, 188)),
	("Les Lames", (625, 140), (664, 1104)),
]

# drag lifts: the same, but the riders stay on the snow, on a groomed track of their own
DRAGS = [
	("Téléski du Parc", (346, -590), (346, -22)),
]

# mountain restaurants: name, place, which way the terrace looks (rad, 0 towards -z, right +)
HUTS = [
	("Refuge de l'Arête", (-300, 1395), 0.4),
	("Chalet du Bol", (-545, 760), 0.8),
	("Le Belvédère", (-60, 150), 0.0),
	("Auberge du Lac", (545, 345), 1.2),
	("La Table des Mélèzes", (-300, -300), 0.9),
]

VILLAGE = (-60, -1760, 150)        # x, z, radius of the flat ground
PARK = [(300, -60), (300, -520)]   # the line of the jumps, straight down
# along PARK: [m from its start, height, up, table, down]
JUMPS = [[50, 2.0, 11, 8, 26], [150, 2.6, 13, 11, 32], [262, 3.2, 15, 14, 38], [372, 1.6, 11, 4, 28]]
BIG_AIR = [(-560, 226), (-560, -210)]  # one kicker, alone, for distance
BIG_JUMP = [160, 7.0, 22, 9, 88]

# where the avalanche challenge runs: down the couloir under the saddle and out along its floor
SLIDE = [(318, 1205), (318, 1120), (316, 1030), (312, 940), (318, 860), (325, 780), (322, 700), (325, 620), (332, 540)]
