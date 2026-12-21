class_name StationPlan
extends RefCounted
## The ski station, drawn by hand on the mountain (Guillaume, 2026-12-21: "carefully hand drawn by
## you ... always interesting, well structured, it's a static mountain", then on build 1015: "add
## transversal ski slopes, from one lift top to another, make the mountain higher, staggered
## lifts", "add lobes to a bigger cirque" and "overall the slopes should be more dense").
## Five sectors, one per lobe of the cirque, left to right: Aiguille, Crête, Glacier, Dôme,
## Balcon. Each climbs in stages from its base by the village: a lift to a mid station, a second
## to an upper one, a third to a top under the walls, so lift tops stand at many heights. Pistes
## come down every stage, and traverses run across from one lift's top to the next sector's.
## Laid out as (fraction of the way to the crest, angle round the arc), each piste's control
## points then nudged by hand until no line climbs, written here as plain coordinates (x, z);
## `Resort` rounds each line and lays it on the snow.

const STATIONS := {
	"pre_ouest": Vector2(-870, -690),
	"pre_nord_ouest": Vector2(-600, -1270),
	"pre_nord": Vector2(40, -1580),
	"pre_nord_est": Vector2(680, -1320),
	"pre_est": Vector2(900, -710),
	"marmottes": Vector2(-2300, -1020),
	"aiguille": Vector2(-3250, -1270),
	"pic": Vector2(-3720, -1890),
	"chamois": Vector2(-1290, -2480),
	"crete": Vector2(-2290, -3410),
	"dents": Vector2(-1790, -4590),
	"plateau": Vector2(-20, -2990),
	"combe": Vector2(340, -4430),
	"glacier": Vector2(430, -5190),
	"bouquetins": Vector2(1390, -2320),
	"dome": Vector2(2230, -3370),
	"sommet": Vector2(2260, -4430),
	"edelweiss": Vector2(2020, -1080),
	"balcon": Vector2(3320, -1350),
}

const LINES := {
	"Le Pic": [Vector2(-3470, -1840)],
	"Les Pierriers": [Vector2(-3620, -1620), Vector2(-2350, -1600)],
	"L'Aiguille": [Vector2(-2350, -1400), Vector2(-2330, -1370)],
	"La Grande Combe": [Vector2(-2510, -1540), Vector2(-1670, -1200), Vector2(-1310, -590), Vector2(-1200, -260)],
	"Les Marmottes": [Vector2(-2280, -1210), Vector2(-1210, -840), Vector2(-1170, -850)],
	"Les Sapins": [Vector2(-2400, -1090), Vector2(-970, -1080)],
	"Les Dents": [Vector2(-2180, -3670)],
	"Le Couloir": [Vector2(-2220, -3350), Vector2(-1730, -2910)],
	"La Crête": [Vector2(-2090, -3010), Vector2(-1680, -2200)],
	"Les Ondulations": [Vector2(-2130, -2750), Vector2(-1580, -2490), Vector2(-1310, -2410)],
	"Le Vallon": [Vector2(-1770, -2400), Vector2(-1340, -2450), Vector2(-870, -1930)],
	"Les Chamois": [Vector2(-1170, -2080), Vector2(-810, -1760)],
	"Le Lac": [Vector2(-880, -2450), Vector2(-420, -2150), Vector2(-100, -1860)],
	"Le Glacier": [Vector2(500, -4920)],
	"La Face Nord": [Vector2(350, -4490), Vector2(360, -3520)],
	"Le Grand Tour": [Vector2(720, -4600), Vector2(540, -4720), Vector2(110, -4750), Vector2(-550, -2980)],
	"La Combe": [Vector2(460, -3990), Vector2(310, -3390)],
	"La Directe": [Vector2(490, -4140), Vector2(100, -2370), Vector2(80, -1770)],
	"Le Plateau": [Vector2(10, -2840), Vector2(170, -1930)],
	"Les Bosses": [Vector2(-30, -2800), Vector2(170, -1770), Vector2(80, -1690)],
	"Le Sommet": [Vector2(2370, -3910)],
	"Le Belvédère": [Vector2(1590, -3730), Vector2(2250, -2340)],
	"Le Dôme": [Vector2(2100, -2150), Vector2(1760, -2170)],
	"Les Vagues": [Vector2(2090, -2050)],
	"Le Mur": [Vector2(2010, -2160), Vector2(1630, -2250), Vector2(1200, -2310)],
	"Les Bouquetins": [Vector2(470, -1830), Vector2(780, -1570)],
	"La Forêt": [Vector2(1140, -2520), Vector2(400, -2400), Vector2(150, -1690)],
	"Le Balcon": [Vector2(2770, -1450), Vector2(2340, -1220)],
	"Le Toboggan": [Vector2(2890, -1050), Vector2(2440, -620), Vector2(1700, -730)],
	"L'Edelweiss": [Vector2(1360, -1120), Vector2(1240, -660)],
	"Les Clairières": [Vector2(1680, -1100), Vector2(1170, -1310), Vector2(770, -1350)],
	"La Grande Traversée": [Vector2(-2430, -1720), Vector2(-2070, -1650), Vector2(-1380, -1860)],
	"Le Chemin des Crêtes": [Vector2(-1210, -3380), Vector2(-880, -3090), Vector2(-220, -3060)],
	"Le Balcon du Glacier": [Vector2(560, -3500), Vector2(920, -2980), Vector2(1330, -2620)],
	"La Liaison": [Vector2(2170, -3130), Vector2(2260, -2590), Vector2(1950, -1820)],
	"Le Retour": [Vector2(3070, -1490), Vector2(2210, -1800), Vector2(1920, -2100)],
}
