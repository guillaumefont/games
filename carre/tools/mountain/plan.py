"""The mountain as drawn by hand. Metres; x right, y up, z towards the top; (0, 0, 0) is just under the shoulder.

Lines are lists of (x, z, y). `bake.py` stretches a surface over them, lets water and wind work
on it, then lays the snow and what people built.
"""

# the playable tile
X0, Z0 = -1536, -2300
CELL = 2.0
NX, NZ = 1536, 2048            # to x 1536, z 1796

SUMMIT = (-170, 1475, 770)

# A horseshoe open towards the village (Guillaume, 2026-12-28: "fanned out like a real ski station", not everything in
# parallel): two arms and the crest between them, ribs coming down off it like the sticks of a fan, a hollow between
# each two of them for the runs, and all the hollows meeting at the bottom.
RIDGES = [
	# the crest, from the end of the west arm over the summit and the needle to the end of the east arm
	[(-1450, -1700, -330), (-1430, -1200, -120), (-1420, -700, 130), (-1385, -200, 278), (-1250, 350, 420), (-1000, 890, 548), (-620, 1260, 665), (-170, 1475, 770),
		(300, 1370, 650), (700, 1220, 715), (1075, 860, 580), (1300, 330, 450), (1400, -250, 310), (1430, -750, 120), (1430, -1250, -130), (1450, -1700, -340)],
	# the central spur, with a col in it for the traverse, down to the shoulder
	[(-170, 1475, 770), (-190, 1050, 545), (-170, 740, 345), (-140, 590, 252), (-110, 380, 215), (-60, 150, 150), (-50, -10, 116)],
	# either side of the red wood
	[(-95, -20, 116), (-150, -300, 20), (-175, -600, -108), (-160, -900, -240), (-125, -1200, -380), (-65, -1450, -512)],
	[(100, -50, 112), (185, -300, 20), (205, -600, -108), (190, -900, -248), (150, -1200, -390), (75, -1450, -515)],
	# either side of the goulet
	[(-1000, 890, 548), (-910, 560, 400), (-830, 250, 270), (-710, -50, 120), (-660, -400, -30), (-620, -700, -160), (-560, -1000, -300), (-450, -1250, -425)],
	[(-745, 985, 560), (-640, 720, 420), (-560, 400, 270), (-505, 130, 130)],
	# either side of the couloir
	[(560, 1265, 680), (450, 920, 505), (400, 600, 330), (385, 330, 180)],
	[(800, 1130, 670), (680, 800, 500), (610, 470, 320), (545, 170, 140)],
	# between Combe Noire and the lake, and down between the woods
	[(1075, 860, 580), (985, 600, 440), (870, 300, 300), (780, 0, 170), (700, -430, 0), (660, -750, -130), (560, -1000, -270), (430, -1230, -400)],
	# behind and around: the next mountains
	[(-170, 1475, 770), (-400, 2300, 600), (-900, 3200, 900), (-1500, 4200, 1300)],
	[(700, 1220, 715), (1500, 2200, 800), (2600, 2900, 1250), (4200, 3300, 900)],
	[(-1000, 890, 548), (-2400, 1500, 780), (-3800, 1700, 1150), (-5200, 1200, 800)],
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
	# the great bowl, and the stream under it
	[(-440, 1120, 500), (-410, 820, 320), (-360, 520, 185), (-400, 200, 85), (-500, -150, 6), (-485, -400, -88), (-420, -650, -190), (-380, -900, -290), (-280, -1150, -390), (-200, -1400, -495), (-100, -1640, -588)],
	# the goulet
	[(-920, 800, 475), (-790, 500, 325), (-690, 230, 195), (-590, 0, 75), (-500, -150, 6)],
	# the wild combe under the ledge
	[(-1070, 660, 425), (-1060, 320, 240), (-1040, -100, 60), (-1000, -400, -60), (-950, -700, -180), (-820, -950, -290), (-620, -1200, -400), (-400, -1420, -500), (-150, -1640, -588)],
	# the glacier
	[(200, 1270, 590), (280, 1000, 435), (240, 680, 280), (250, 380, 155), (370, 70, 55), (460, -120, 15), (500, -400, -105), (480, -650, -210), (420, -850, -295), (330, -1080, -390), (240, -1350, -495), (120, -1640, -588)],
	# the couloir
	[(672, 1130, 642), (645, 1050, 588), (605, 940, 495), (565, 830, 400), (510, 530, 235), (470, 220, 95), (460, -120, 15)],
	# combe noire
	[(960, 760, 470), (840, 480, 295), (715, 230, 160), (580, 0, 48), (460, -120, 15)],
	# the lake in its hollow, and the valley under it
	[(1110, 660, 385), (1040, 430, 260), (960, 230, 205), (985, 90, 175), (990, -100, 75), (960, -350, -30), (910, -650, -150), (890, -900, -255), (760, -1060, -325), (580, -1230, -405), (380, -1430, -500), (140, -1640, -588)],
	# the red wood's hollow
	[(10, -100, 88), (10, -300, 0), (30, -600, -135), (10, -900, -270), (30, -1200, -405), (5, -1450, -530), (0, -1640, -590)],
	# the main valley, running west to east past the village
	[(-6200, -2700, -420), (-3600, -2600, -520), (-1900, -2300, -585), (-900, -2050, -606), (-200, -1960, -613), (500, -2000, -619), (1500, -2300, -632), (3200, -2600, -660), (6200, -2500, -720)],
	[(-3300, 200, 0), (-2700, -900, -260), (-2400, -2100, -560)],
	[(2700, 1200, 250), (2500, -200, -80), (2300, -1500, -430), (2100, -2300, -636)],
	[(-1800, 2300, 250), (-3200, 2900, 100), (-5800, 3800, 0)],
	[(700, 3200, 150), (900, 4400, 0), (1000, 5900, -100)],
]

# frozen lake: x, z, radius x, radius z, level
LAKE = (950, 235, 78, 58, 205.0)

# flat groomed ground where lifts start and end: centre line (x, z, y; None: as high as the hill is there), half width.
# You ski in to a lift and come off it onto a place with a view, and the runs leave from its edge.
FLATS = [
	([(-36, -14, 110.4), (20, -24, 111.0), (55, -26, 110.2)], 21),          # the shoulder: Village's top, Le Sommet
	([(-58, -34, 109.7), (-110, -26, 106.6), (-168, -14, 102.8)], 13),       # and the way down off it to La Passerelle
	([(-222, 1440, 745.0), (-130, 1430, 742.0)], 19),                        # the summit
	([(-985, 850, 522.0), (-945, 836, 520.0)], 17),                          # Le Col's top
	([(-530, -148, 6.5), (-476, -160, 5.0)], 18),                            # its foot
	([(-1322, -186, 236.0), (-1284, -196, 234.0)], 17),                      # Le Belvédère's top, the end of the ledge
	([(664, 1172, 664.0), (700, 1160, 662.0)], 17),                          # L'Aiguille's top
	([(1032, 812, 548.0), (1072, 802, 546.0)], 17),                          # Les Lames' top
	([(424, -120, 14.5), (512, -128, 13.0)], 19),                              # the foot of both
	([(1296, -246, 278.0), (1336, -252, 280.0)], 17),                        # Les Chalets' top
	([(346, -50, 41.6), (306, -62, 41.0), (304, -77, 39.4)], 11),                              # over the snowpark
	([(346, -622, None), (302, -620, None)], 13),                            # and under it
]

# groomed ways between two places, no run of their own: line (x, z, y; None: as the hill), half width
LINKS = [
	([(66, -28, 109.8), (190, -40, 96.0), (310, -58, 41.2)], 9),             # from the shoulder to the snowpark
]

# groomed runs: name, colour, half width, centre line (heights come from the snow itself, smoothed), what is
# built on it. Later ones fit themselves to earlier ones where they cross. No moguls and no ripples on any of
# them (Guillaume, 2026-12-27): smooth snow, and kickers to fly off. And none of them goes straight down
# (Guillaume, 2026-12-28): "what makes a slope interesting is the bends", crossing the flank of the hill, and the
# trees. `bake.courses` keeps the way each line goes but pulls it nearly straight
# down the hill and gives it quick bends round things that stand in it. Never draw one along a crest or a rib: a
# flank or a hollow (Guillaume, same day). A point with a third number is a corner, rounded to that radius (m): the hairpins of the black runs, too tight
# to take at full speed. So every line here swings across the hill, leg after leg, and `bake.py` keeps to it.
#   kickers: one now and then, narrower than the run      jumps: tabletops, one after another
#   slalom, giant: smooth, with gates                     walls: as steep as it gets wherever it points down the hill
#   pitches: ledge, jump, steep pitch                       path: an even grade, dug out
#   ledge: cut into a flank, a wall of snow above it and a precipice below          pipe: a U, its sides to ride up
#   woods: parts round clumps of trees and meets again      stream: over a frozen brook and its falls
#   hamlet: between chalets, with roofs to jump off
PISTES = [
	("L'Arête", "red", 9, [(-222, 1440), (-300, 1375), (-370, 1300), (-480, 1262), (-560, 1190), (-660, 1150), (-730, 1060), (-800, 990), (-880, 910), (-958, 842)], "ledge"),
	("La Corniche", "blue", 10, [(-985, 850), (-1060, 780), (-1080, 690), (-1150, 610), (-1160, 510), (-1215, 420), (-1205, 310), (-1260, 220), (-1255, 110), (-1310, 10), (-1300, -90), (-1310, -186)], "ledge"),
	("Le Grand Bol", "red", 9, [(-190, 1438), (-260, 1340), (-330, 1240), (-440, 1170), (-510, 1080), (-450, 990), (-350, 920), (-330, 830), (-420, 750), (-430, 660), (-340, 580), (-320, 490), (-410, 400), (-420, 310), (-370, 210), (-420, 110), (-470, 10), (-455, -80), (-490, -156)], "pitches"),
	("Le Goulet", "red", 11, [(-958, 842), (-900, 770), (-890, 680), (-810, 610), (-840, 510), (-740, 440), (-760, 340), (-680, 270), (-700, 170), (-610, 110), (-620, 10), (-530, -50), (-515, -150)], "pipe"),
	("Le Glacier", "blue", 11, [(-134, 1430), (-20, 1390), (120, 1330), (250, 1260), (330, 1160), (270, 1060), (230, 960), (310, 870), (300, 770), (210, 690), (200, 590), (290, 500), (290, 400), (220, 310), (270, 200), (370, 120), (370, 20), (430, -60), (446, -122)], "jumps"),
	("La Traverse", "blue", 9, [(-352, 700), (-270, 655), (-170, 615), (-60, 575), (60, 530), (160, 500), (262, 455)], "path"),
	("Les Lacets", "blue", 13, [(-140, 1432), (-60, 1370), (20, 1290), (90, 1220), (30, 1140), (-60, 1080), (-70, 1000), (30, 940), (120, 870), (90, 780), (-10, 720), (-40, 640), (40, 570), (110, 490), (70, 400), (-10, 340), (-10, 250), (70, 180), (60, 80), (30, -20)], "giant"),
	("Le Couloir", "black", 8, [(676, 1168), (640, 1080), (650, 990), (560, 900), (590, 800), (510, 700), (555, 590), (480, 490), (525, 380), (450, 280), (500, 170), (440, 70), (490, -30), (464, -122)], "walls"),
	("Combe Noire", "black", 8, [(1050, 808), (970, 750), (960, 660), (850, 600), (870, 490), (760, 430), (790, 320), (680, 260), (710, 160), (590, 100), (610, 0), (520, -50), (494, -126)], "walls"),
	("Le Vallon du Lac", "blue", 11, [(1062, 804), (1140, 730), (1110, 630), (1170, 530), (1110, 420), (1140, 310), (1080, 200), (1110, 90), (1020, 0), (1050, -110), (960, -210), (1000, -320), (910, -430), (950, -540), (870, -640), (920, -760), (880, -870), (900, -985)], "kickers"),
	("Le Hameau", "red", 10, [(1310, -248), (1230, -330), (1260, -430), (1170, -510), (1190, -620), (1090, -700), (1100, -800), (990, -870), (940, -960), (830, -1000), (780, -1100), (660, -1130), (610, -1230), (490, -1270), (430, -1380), (320, -1420), (250, -1530), (150, -1580), (130, -1684)], "hamlet"),
	("La Forêt Blanche", "blue", 11, [(-1300, -190), (-1220, -270), (-1230, -370), (-1130, -440), (-1130, -550), (-1030, -620), (-1040, -730), (-930, -800), (-920, -910), (-800, -960), (-760, -1070), (-640, -1100), (-580, -1210), (-460, -1240), (-410, -1350), (-300, -1400), (-250, -1510), (-150, -1570), (-134, -1684)], "woods"),
	("Le Ruisseau", "blue", 11, [(-500, -156), (-540, -260), (-460, -350), (-500, -450), (-420, -530), (-450, -640), (-370, -720), (-420, -820), (-340, -910), (-360, -1010), (-270, -1080), (-280, -1190), (-190, -1270), (-220, -1370), (-130, -1450), (-140, -1560), (-90, -1684)], "stream"),
	("Le Bois Roux", "red", 8, [(30, -24), (50, -110), (-30, -200), (50, -300), (-30, -390), (70, -480), (-10, -580), (70, -680), (-30, -780), (50, -880), (-30, -980), (60, -1080), (-10, -1180), (60, -1280), (-30, -1380), (30, -1480), (-20, -1580), (0, -1684)], "pitches"),
	("Les Tables", "blue", 11, [(480, -126), (540, -220), (460, -310), (530, -410), (450, -500), (520, -600), (430, -690), (450, -800), (350, -880), (370, -990), (270, -1070), (300, -1180), (210, -1270), (230, -1380), (130, -1470), (130, -1580), (92, -1682)], "jumps"),
	("La Passerelle", "blue", 13, [(-4, -33), (-58, -34), (-110, -26), (-168, -14), (-220, -30), (-270, -80), (-340, -80), (-390, -130), (-478, -160)], "slalom"),
]

# parts of the mountain with a character of their own: name, kind, middle line, how far it reaches (m).
#   ice: blue crevasses beside the runs                  gorge: walls of rock on both sides of the run in it
#   larch: rust-coloured trees                          frost: every tree white, mist between them
AREAS = [
	("Le Glacier", "ice", [(280, 1220), (290, 1000), (240, 720), (250, 480)], 150),
	("Le Couloir", "gorge", [(650, 1060), (570, 840), (510, 540), (475, 260), (470, 40)], 95),
	("Le Bois Roux", "larch", [(10, -140), (20, -600), (10, -1000)], 230),
	("La Forêt Blanche", "frost", [(-1170, -420), (-1000, -700), (-780, -1000), (-520, -1220)], 230),
]

# lifts: name, bottom, top
LIFTS = [
	("Télésiège du Village", (0, -1690), (20, -30)),
	("Le Sommet", (-34, 1), (-176, 1434)),
	("Le Belvédère", (-120, -1690), (-1304, -192)),
	("Les Chalets", (120, -1690), (1318, -250)),
	("Le Col", (-506, -154), (-966, 842)),
	("L'Aiguille", (438, -122), (684, 1164)),
	("Les Lames", (498, -128), (1047, 798)),
]

# drag lifts: the same, but the riders stay on the snow, on a groomed track of their own
DRAGS = [
	("Téléski du Parc", (346, -620), (346, -54)),
]

# mountain restaurants: name, place, which way the terrace looks (rad, 0 towards -z, right +)
HUTS = [
	("Refuge de l'Arête", (-290, 1290), 0.2),
	("Chalet du Bol", (-250, 860), -0.6),
	("Auberge du Lac", (1030, 330), -0.8),
	("La Table des Mélèzes", (110, -390), -0.4),
	("La Cabane Blanche", (-880, -760), 0.5),
]

VILLAGE = (0, -1760, 150)          # x, z, radius of the flat ground
PARK = [(304, -90), (304, -550)]   # the line of the jumps, straight down
# along PARK: [m from its start, height, up, table, down]
JUMPS = [[50, 2.0, 11, 8, 26], [150, 2.6, 13, 11, 32], [262, 3.2, 15, 14, 38], [372, 1.6, 11, 4, 28]]
BIG_AIR = [(-1050, 700), (-1050, 264)]  # one kicker, alone, for distance
BIG_JUMP = [160, 7.0, 22, 9, 88]
