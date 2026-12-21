class_name StationPlan
extends RefCounted
## The ski station, drawn by hand on the mountain (Guillaume, 2026-12-21: "carefully hand drawn by
## you ... always interesting, well structured, it's a static mountain"). The bowl round the
## village steps up in terraces (Mountain.SKI_BANDS), so the stations sit in rings: five bases
## round the village, four mid stations on the first bench, two upper stations on the second
## bench, and the glacier, the Crête and the Balcon on the top bench under the walls. Sectors, left to right:
## Aiguille and Marmottes, Crête and Chamois, Glacier, Bouquetins and Dôme, Edelweiss and Balcon.
## Each piste is a few control points (x, z) between its two stations; `Resort` rounds the line
## and lays it on the snow. Laid out with the fraction-of-the-way-to-the-crest and the angle round
## the arc, then written here as plain coordinates.

const STATIONS := {
	"pre_ouest": Vector2(-550, -590),
	"pre_nord_ouest": Vector2(-340, -950),
	"pre_nord": Vector2(40, -1090),
	"pre_nord_est": Vector2(430, -960),
	"pre_est": Vector2(640, -590),
	"marmottes": Vector2(-1320, -900),
	"chamois": Vector2(-610, -1870),
	"bouquetins": Vector2(690, -1860),
	"edelweiss": Vector2(1440, -780),
	"aiguille": Vector2(-2140, -790),
	"crete": Vector2(-2100, -2320),
	"dome": Vector2(1580, -2240),
	"balcon": Vector2(2630, -760),
	"glacier": Vector2(-180, -3480),
}

const LINES := {
	"L'Aiguille": [Vector2(-1740, -680), Vector2(-1280, -680), Vector2(-830, -650)],
	"Les Sapins": [Vector2(-1860, -1090), Vector2(-1540, -1170)],
	"La Traversée": [Vector2(-1880, -880), Vector2(-1670, -1310), Vector2(-1370, -1670), Vector2(-940, -1860)],
	"Les Marmottes": [Vector2(-1020, -870), Vector2(-770, -620)],
	"La Combe Ouest": [Vector2(-1110, -1060), Vector2(-840, -1140), Vector2(-590, -1100)],
	"Le Couloir": [Vector2(-1780, -2160), Vector2(-1310, -1800), Vector2(-890, -1510), Vector2(-570, -1240)],
	"Les Ondulations": [Vector2(-1970, -1970), Vector2(-1750, -1520), Vector2(-1610, -1140), Vector2(-1410, -1240)],
	"La Crête": [Vector2(-1680, -2250), Vector2(-1280, -2080), Vector2(-900, -2020)],
	"Les Chamois": [Vector2(-280, -1680), Vector2(-50, -1390)],
	"La Bosse": [Vector2(-690, -1560), Vector2(-470, -1490), Vector2(-490, -1220)],
	"La Face Nord": [Vector2(-100, -3060), Vector2(0, -2580), Vector2(70, -2080), Vector2(40, -1580)],
	"Le Glacier": [Vector2(-240, -3040), Vector2(-250, -2430), Vector2(-460, -2150)],
	"Le Grand Tour": [Vector2(40, -3090), Vector2(440, -2700), Vector2(670, -2350), Vector2(720, -2090)],
	"Les Bouquetins": [Vector2(670, -1590), Vector2(590, -1240)],
	"Le Vallon": [Vector2(450, -1730), Vector2(240, -1520), Vector2(120, -1340)],
	"La Directe": [Vector2(1270, -1920), Vector2(930, -1580), Vector2(660, -1260)],
	"Le Dôme": [Vector2(1250, -2330), Vector2(890, -2140)],
	"Le Belvédère": [Vector2(1700, -1790), Vector2(1620, -1310), Vector2(1520, -940)],
	"L'Edelweiss": [Vector2(1150, -680), Vector2(860, -620)],
	"Les Bosses": [Vector2(1220, -1030), Vector2(940, -1100), Vector2(700, -1110)],
	"Le Mur": [Vector2(2350, -640), Vector2(1820, -520), Vector2(1380, -450), Vector2(920, -520)],
	"Le Balcon": [Vector2(2330, -800), Vector2(2030, -900), Vector2(1730, -950)],
	"La Liaison": [Vector2(2320, -970), Vector2(1950, -1170), Vector2(1530, -1330), Vector2(1230, -1550), Vector2(970, -1780)],
}
