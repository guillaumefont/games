class_name Tracks
extends RefCounted
## The circuits: control points of a closed centreline (metres), driven in point order.
## Only drift tracks since 2026-12-12 (Guillaume, asked whether to drop the old racing circuits from the
## whole game: "Yes remove"; git history keeps them). Every mode races them; the car picks the ground
## (Guillaume: the road/dirt choice "is now implied by the car choice"): rally cars drive the dirt
## version, every other car the tarmac one.
## width: road width (widened ~25% on 2026-12-07, Guillaume: "Make the road larger"). runoff: grass between the kerb and the tyre wall. theme: the look.
## mood: the circuit's own light, over its theme's: "shade" and "glow" (World.THEMES), "sunlight" (Bake.SUNLIGHT),
## "clouds" (how much sun a passing cloud takes), "canopy" (share of the lap under tall trees' shade; needs a bake).
## surface: "tarmac" (default), "gravel" (dirt: looser, no kerbs) or "ice" (frozen lakes). The
## ground decides who races there: its world's two classes (Sim.WORLDS).
## A track that sets its own surface is dedicated to it (Tracks.dedicated): raced only by its class,
## listed as it is, with no dirt version.

const ALL := [
	# A drift track (Guillaume, 2026-12-11, after playing drift mode: "Sliding feels good but the track
	# is not appropriate. Design a special track to chain good drifts"). Raced in Drift mode only.
	# Redrawn 2026-12-12 after "make various bend radius and length" and three reference drift mats he
	# sent ("Here is an example of a good drift track layouts"): an original layout in their spirit.
	# A long main straight into a big sweeper, a fold back into the infield with a tight pocket, a
	# long sweeping top, a hairpin, an S that drops through the middle, a second pocket, and a wide
	# sweeper home. Roads packed close (narrow infields, low run-off) like a drift mat, bends from a
	# 13 m pocket to 60 m+ sweepers.
	{
		"id": "driftpark", "name": "Drift Park", "blurb": "Built to slide: long linked bends between two hairpins", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [108, 0], [121, 0], [133, 0], [145, 0], [157, 0], [169, -1], [180, -3], [191, -8], [201, -15], [210, -23], [216, -33], [221, -44], [224, -56], [225, -69], [225, -81], [225, -93], [225, -105], [225, -117], [225, -129], [225, -141], [225, -153], [225, -165], [225, -177], [222, -189], [217, -200], [208, -208], [196, -209], [188, -201], [184, -190], [181, -178], [178, -166], [172, -156], [164, -147], [154, -140], [142, -136], [130, -136], [118, -138], [107, -141], [95, -141], [83, -138], [73, -133], [64, -125], [57, -115], [53, -103], [52, -91], [50, -80], [43, -68], [34, -61], [22, -56], [10, -55], [-1, -58], [-11, -65], [-19, -74], [-25, -85], [-31, -95], [-37, -105], [-43, -116], [-50, -126], [-58, -134], [-69, -140], [-81, -143], [-91, -137], [-94, -125], [-90, -114], [-86, -102], [-82, -91], [-78, -80], [-74, -69], [-70, -57], [-66, -46], [-61, -35], [-54, -25], [-45, -17], [-35, -10], [-25, -4], [-13, -1]],
	},
	# Redrawn 2026-12-18 with the four below (Guillaume: "I want tighter bends and hairpins"), then
	# again 2026-12-19 after he played them ("too many small curves, that you can't really drift
	# around ... long curves, hairpins, continuous curves, not small sections"): a few long arcs
	# linked straight into each other, and hairpins fed by a long bend winding tighter into them.
	# Harbour Hook, Pine Ring, Mesa Bends and the dirt-only Quarry Sweep cross themselves since
	# 2026-12-23 (Guillaume: "I would like ... the tracks to come over one another, for the tracks, it's
	# going to be a bridge. For the dirt, it's going to be a jump"): see Sim._find_bridges.
	# Drawn as straights and arcs in tools/tracks/draw.py, which writes these points: edit the
	# walk there, not the points here.
	# More drift tracks (Guillaume, 2026-12-12: yes to more tracks in Drift Park's style, "drop the ones
	# that are not fit"). Original layouts, packed like a drift mat, each with its own character.
	{
		"id": "harbourhook", "name": "Harbour Hook", "blurb": "A carousel, over the start straight, a hook home", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "harbour",
		# late afternoon (Guillaume, 2026-12-26: the "atmospheric lighting" of Circuit Superstars, "cheap at runtime")
		"mood": {"canopy": 0.72, "clouds": 0.55, "sunlight": Vector3(1.62, 1.12, 0.74), "shade": Color(0.27, 0.225, 0.5), "glow": Color(1.0, 0.56, 0.3)},
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60.1, 0], [72.1, 0], [84.1, 0], [96.1, 0], [108.1, 0], [120.1, 0], [132.1, 0], [144.1, 0], [156.1, 0], [168.1, 0], [180.2, 0], [192.2, 0], [204.2, 0], [216.2, 0], [228.2, 0], [240.2, 0], [252.2, -0.2], [264.2, -2], [275.7, -5.7], [286.4, -11.2], [296.1, -18.5], [304.5, -27.1], [311.3, -37.1], [316.5, -48], [319.8, -59.6], [321.2, -71.5], [320.7, -83.4], [318.3, -95.2], [314.1, -106.4], [308.1, -116.8], [300.5, -126.1], [291.5, -134], [280.8, -139.4], [269, -141.7], [257, -140.7], [245.8, -136.5], [236.1, -129.4], [228.2, -120.4], [222.5, -109.8], [219.2, -98.3], [217.5, -86.4], [215.8, -74.4], [214.1, -62.5], [212.4, -50.6], [210.8, -38.6], [209.1, -26.7], [207.4, -14.8], [205.7, -2.8], [204, 9.1], [202.4, 21.1], [200.7, 33], [199, 44.9], [197.3, 56.9], [195.7, 68.8], [194, 80.7], [192.3, 92.7], [190.6, 104.6], [188, 116.3], [182.3, 126.9], [173.8, 135.3], [163.3, 141.1], [151.6, 143.6], [139.6, 142.8], [128.4, 138.6], [118.3, 133.7], [107.3, 128.3], [96.1, 124], [84.1, 122.6], [72.2, 124.2], [61, 128.7], [51.3, 135.8], [42.6, 144.8], [34.6, 153], [25, 160.3], [14.2, 165.5], [2.5, 168.5], [-9.5, 169.1], [-21.4, 167.2], [-32.7, 163.1], [-43, 156.7], [-51.8, 148.4], [-58.7, 138.6], [-63.5, 127.5], [-66.4, 115.8], [-69.1, 104.1], [-71.8, 92.4], [-74.5, 80.7], [-77.2, 69], [-79.9, 57.3], [-81.8, 45.3], [-81.2, 33.2], [-78.4, 22.4], [-71.4, 12.5], [-59.9, 8.4], [-47.9, 6.6], [-35.9, 4.8], [-23.9, 3], [-12.9, 1.3]],
	},
	{
		"id": "snowsnake", "name": "Snow Snake", "blurb": "Flick through the snake, then two hairpins", "laps": 2,
		"width": 17.5, "runoff": 6.0, "theme": "snow",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [108, 0], [120, 0], [132, 0], [144, 0], [156, 0], [168, 0], [180, 0], [193, 0], [205, -1], [217, -4], [227, -10], [236, -18], [242, -29], [246, -40], [247, -52], [247, -64], [247, -76], [247, -88], [247, -100], [247, -112], [247, -124], [247, -136], [247, -148], [247, -160], [247, -172], [246, -184], [241, -196], [233, -203], [221, -203], [211, -196], [208, -184], [206, -172], [203, -161], [197, -150], [188, -142], [178, -136], [166, -133], [154, -133], [142, -134], [130, -132], [119, -128], [109, -121], [100, -113], [94, -102], [89, -91], [82, -81], [73, -73], [64, -67], [53, -63], [41, -61], [29, -63], [17, -67], [8, -75], [1, -85], [-2, -97], [-2, -109], [-2, -121], [-2, -133], [-2, -145], [-3, -157], [-6, -169], [-12, -179], [-24, -183], [-34, -180], [-41, -170], [-44, -158], [-46, -147], [-48, -135], [-50, -123], [-52, -111], [-54, -99], [-56, -87], [-58, -75], [-60, -63], [-59, -51], [-56, -40], [-51, -29], [-44, -19], [-35, -11], [-24, -5], [-13, -1]],
	},
	{
		"id": "pinering", "name": "Pine Ring", "blurb": "A long keyhole, over the start straight, fast sweepers", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "pines", "medal_k": 1.7,
		"points": [[0, 0], [12, 0], [24, 0], [36.1, 0], [48.1, 0], [60.1, 0], [72.1, 0], [84.2, 0], [96.2, 0], [108.2, 0], [120.2, 0], [132.3, 0], [144.3, 0], [156.3, 0], [168.3, 0], [180.3, 0], [192.4, 0], [204.4, 0], [216.4, 0], [228.4, 0], [240.5, 0], [252.5, 0.4], [264.3, 2.7], [275.6, 6.8], [286.1, 12.6], [295.5, 20], [303.6, 28.9], [310.2, 38.9], [315.1, 49.9], [318.2, 61.5], [319.4, 73.5], [318.7, 85.5], [316.1, 97.2], [311.6, 108.4], [305.4, 118.7], [297.7, 127.8], [288.6, 135.7], [278.3, 141.9], [267.2, 146.5], [255.5, 149.2], [243.5, 150], [231.5, 148.9], [219.9, 145.9], [208.9, 141], [198.8, 134.5], [189.9, 126.4], [182.4, 117.1], [176.5, 106.6], [172.3, 95.3], [170, 83.6], [169.5, 71.5], [170.9, 59.6], [172.6, 47.7], [174.2, 35.8], [175.9, 23.9], [177.6, 12], [179.3, 0.1], [180.9, -11.8], [182.6, -23.7], [184.3, -35.6], [185.9, -47.5], [187.6, -59.4], [189.3, -71.3], [191, -83.2], [192.6, -95.1], [194.3, -107], [196, -118.9], [196.8, -130.9], [195.6, -142.9], [192.4, -154.5], [187.2, -165.4], [180.3, -175.2], [171.9, -183.8], [162.1, -190.8], [151.2, -196], [139.7, -199.4], [127.7, -200.7], [115.7, -200], [104, -197.3], [92.9, -192.6], [82.7, -186.2], [73.3, -178.6], [64, -171.1], [54.7, -163.5], [45.4, -156], [36, -148.4], [26.7, -140.9], [17.4, -133.3], [7.8, -126], [-2.8, -120.4], [-14.3, -116.7], [-26.2, -115.1], [-38.3, -115.6], [-50.2, -117.2], [-62.3, -116.5], [-73.9, -113.2], [-84.5, -107.6], [-93.6, -99.8], [-100.9, -90.2], [-105.5, -79], [-106.4, -66.9], [-103.4, -55.2], [-96.9, -45], [-87.5, -37.4], [-77.1, -31.4], [-66.7, -25.4], [-56.4, -19.4], [-46, -13.4], [-35.3, -7.7], [-23.9, -3.4], [-12.1, -0.9]],
	},
	{
		"id": "mesa", "name": "Mesa Bends", "blurb": "A hairpin, over the start straight, long linked bends", "laps": 2,
		"width": 17.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48.1, 0], [60.1, 0], [72.1, 0], [84.1, 0], [96.1, 0], [108.1, 0], [120.1, 0], [132.1, 0], [144.2, 0], [156.2, 0], [168.2, 0], [180.2, 0], [193.2, 0], [205.2, 0], [217.2, 0], [229.2, -1], [240.7, -4.4], [251.3, -10.1], [260.5, -17.8], [267.9, -27.2], [273.3, -37.9], [276.5, -49.4], [277.2, -61.4], [275.5, -73.3], [270.8, -84.9], [262.2, -93.2], [250.5, -94.7], [239.2, -90.6], [229.1, -84.2], [220.4, -75.9], [213.5, -66.1], [208.7, -55.1], [206.1, -43.4], [204.2, -31.6], [202.3, -19.7], [200.4, -7.8], [198.4, 4.1], [196.5, 15.9], [194.6, 27.8], [192.5, 40.7], [190.6, 52.5], [188.7, 64.4], [186.8, 76.3], [184.8, 88.2], [182.9, 100], [181, 111.9], [179.1, 123.8], [177.1, 135.7], [173.6, 147.2], [167.6, 157.6], [159.4, 166.5], [149.4, 173.2], [138.2, 177.5], [126.3, 179.2], [114.3, 178.1], [102.8, 174.3], [92.5, 168.1], [83.9, 159.7], [77.4, 149.5], [73.4, 138.2], [71.2, 126.1], [68.9, 114.1], [64.8, 102.7], [58.3, 92.6], [49.8, 84], [39.7, 77.5], [28.4, 73.3], [16.5, 71.6], [4.5, 72.4], [-7.1, 75.9], [-17.5, 80.5], [-28.8, 85.2], [-40.6, 87.6], [-52.7, 87.1], [-64.3, 83.8], [-74.8, 77.9], [-83.6, 69.6], [-90.3, 59.5], [-94.4, 48.2], [-95.6, 36.2], [-93.8, 24.3], [-88.9, 13.3], [-81.3, 4], [-71.4, -2.9], [-60.1, -7], [-48.1, -7.9], [-36.2, -5.9], [-24.4, -3.4], [-12.4, -0.9]],
	},
	# Dirt-only drift tracks (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt?" ...
	# "Yes, do it"). Drawn for dirt's feel rather than shared with tarmac: dirt lets go progressively
	# and runs slower (top_gravel), so these trade tight pockets for long sweepers and chains of
	# alternating bends to swing the car from one slide into the next (the pendulum flick), on wider
	# gravel. Rally cars only; no tarmac version.
	{
		"id": "timberflick", "name": "Timber Flick", "blurb": "Dirt only: a pendulum of flicks, then a long carousel", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "forest", "surface": "gravel",
		"points": [[0, 0], [80, 0], [150, 0], [195, -22], [240, -4], [285, -26], [330, -6], [375, -28], [398, -72], [380, -118], [335, -142], [280, -142], [240, -125], [215, -92], [180, -76], [148, -96], [140, -138], [115, -175], [65, -188], [20, -165], [-5, -120], [-35, -85], [-72, -72], [-95, -40], [-80, -10], [-45, 0]],
	},
	{
		"id": "quarrysweep", "name": "Quarry Sweep", "blurb": "Dirt only: a big jump between huge open sweepers", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "quarry", "surface": "gravel",
		"points": [[0, 0], [12, 0], [24, 0], [36.1, 0], [48.1, 0], [60.1, 0], [72.1, 0], [84.2, 0], [96.2, 0], [108.2, 0], [120.2, 0], [132.3, 0], [144.3, 0], [156.3, 0], [168.3, 0], [180.4, 0], [192.4, 0], [204.4, 0], [216.4, -0.1], [228.4, -1.5], [240, -4.6], [251.1, -9.3], [261.3, -15.5], [270.7, -23.1], [278.8, -31.9], [285.6, -41.8], [291, -52.6], [294.8, -64], [296.9, -75.8], [297.4, -87.8], [296.1, -99.8], [293.2, -111.5], [288.6, -122.6], [282.6, -133], [275.1, -142.4], [266.4, -150.7], [256.6, -157.6], [245.9, -163.1], [234.5, -167.1], [222.8, -169.4], [210.9, -171.2], [198.8, -171.9], [186.8, -170.8], [175.1, -168], [163.9, -163.6], [153.4, -157.6], [143.9, -150.2], [135.5, -141.6], [128.4, -131.8], [122.8, -121.2], [118.7, -109.8], [116.3, -98], [115.6, -86], [116.3, -74], [117.1, -62], [117.9, -50], [118.8, -38], [119.6, -26], [120.5, -14], [121.3, -2], [122.1, 10], [123, 22], [123.8, 33.9], [124.6, 45.9], [125.5, 57.9], [126.3, 69.9], [127.2, 81.9], [128, 93.9], [128.8, 105.9], [128.4, 117.9], [125.4, 129.5], [120, 140.2], [112.4, 149.5], [103.1, 157], [92.3, 162.3], [80.7, 165.3], [68.7, 165.6], [56.9, 163.4], [45.8, 158.8], [34.8, 153.9], [23, 151.1], [11, 150.4], [-1, 151.9], [-12.5, 155.6], [-23.5, 160.5], [-35.1, 163.5], [-47, 164.3], [-58.9, 162.7], [-70.2, 158.8], [-80.6, 152.7], [-89.5, 144.8], [-96.8, 135.2], [-102, 124.4], [-105, 112.8], [-105.7, 100.9], [-104.1, 89], [-100.1, 77.7], [-94, 67.4], [-86.7, 57.9], [-79.3, 48.4], [-71.9, 39], [-64.4, 29.6], [-56, 21], [-46.4, 13.8], [-35.9, 8], [-24.7, 3.7], [-13, 1]],
	},
	{
		"id": "moorsnake", "name": "Moor Snake", "blurb": "Dirt only: switchbacks over the heather", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "heath", "surface": "gravel",
		"points": [[0, 0], [90, 0], [150, -5], [185, -30], [190, -65], [165, -90], [125, -95], [85, -105], [65, -135], [80, -170], [120, -185], [165, -195], [200, -220], [205, -255], [175, -280], [120, -285], [60, -275], [10, -255], [-20, -220], [-15, -180], [-35, -150], [-70, -135], [-90, -100], [-80, -60], [-60, -30], [-35, -5]],
	},
	# Ice tracks (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt and ice?", then
	# "Yes, do it. And develop dedicated cars as well"). Ploughed out of frozen lakes, raced by the ice
	# cars only. Wider than the tarmac tracks and built from long, open bends: on ice the slide starts
	# early and floats, so the bends give it room to be set up and carried.
	{
		"id": "frozenlake", "name": "Frozen Lake", "blurb": "Ice only: long sweepers round the lake, one tight pocket", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "lake", "surface": "ice",
		"points": [[0, 0], [120, 0], [210, 0], [250, -18], [264, -58], [255, -105], [222, -140], [175, -150], [135, -140], [112, -112], [80, -92], [42, -100], [22, -135], [38, -178], [90, -205], [170, -218], [228, -235], [255, -272], [245, -315], [200, -338], [120, -342], [35, -338], [-45, -320], [-92, -282], [-105, -228], [-85, -180], [-112, -130], [-108, -62], [-72, -12]],
	},
	{
		"id": "glacier", "name": "Glacier Run", "blurb": "Ice only: a tunnel under clear ice, then a long slalom", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "glacier", "surface": "ice",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [108, 0], [120, 0], [132, 0], [144, 0], [156, 0], [168, 0], [180, 0], [192, 0], [204, 0], [216, 0], [228, 0], [240, 0], [252, -1.3], [263.6, -4.6], [274.5, -9.6], [284.5, -16.4], [293.2, -24.7], [300.5, -34.3], [306.1, -44.9], [309.5, -56.4], [310.7, -68.4], [309.6, -80.3], [305.8, -92.7], [300.1, -103.2], [292.5, -112.5], [283.2, -120.1], [272.6, -125.8], [261.2, -129.3], [249.3, -130.5], [237.3, -129.5], [225.8, -126.1], [215, -120.6], [205.5, -113], [198.3, -104.6], [192.2, -94.1], [188.3, -82.6], [185.4, -70.9], [182.5, -59.3], [179.6, -47.6], [176.7, -36], [173.8, -24.3], [170.6, -11.7], [167.7, 0], [164.8, 11.6], [161.9, 23.3], [159, 34.9], [156.1, 46.6], [153.2, 58.2], [150.3, 69.9], [147.4, 81.5], [144.5, 93.2], [141.6, 104.8], [138.7, 116.5], [135.8, 128.1], [132.9, 139.8], [130, 151.4], [127.1, 163.1], [124.2, 174.7], [121.3, 186.4], [118.4, 198.1], [115.4, 209.7], [110.8, 220.8], [103.9, 230.6], [94.9, 238.6], [84.5, 244.5], [72.9, 247.9], [61, 248.6], [49.1, 246.7], [38, 242.3], [28.1, 235.4], [20, 226.6], [13.2, 216.4], [6.5, 206.1], [-0.2, 195.9], [-8.4, 186.9], [-18, 179.7], [-29, 174.4], [-39.7, 171.5], [-51.7, 170.5], [-63.8, 171.9], [-75.9, 174.2], [-87.9, 175.6], [-99.9, 174.3], [-111.3, 170.2], [-121.5, 163.7], [-129.9, 155.1], [-136.2, 144.8], [-139.9, 133.3], [-141.2, 121.3], [-142, 110.2], [-143, 98.1], [-145.8, 86.3], [-151, 75.4], [-158.2, 65.7], [-167.2, 57.7], [-177.4, 50.6], [-187.3, 43.3], [-195, 35.3], [-201.3, 25], [-205.1, 13.6], [-206.4, 1.6], [-204.9, -10.4], [-200.8, -21.7], [-194.3, -31.9], [-185.7, -40.3], [-175.5, -46.7], [-164, -50.6], [-152.1, -52.1], [-140, -53.1], [-127.9, -54.2], [-115.8, -55.2], [-103.7, -56.2], [-92.8, -53.9], [-82.7, -47], [-73.2, -39.6], [-63.7, -32.2], [-54.2, -24.8], [-44.7, -17.4], [-34.9, -10.2], [-24, -4.6], [-12.2, -1.2]],
	},
	{
		"id": "polarring", "name": "Polar Ring", "blurb": "Ice only: a long ring over its own ice tunnel", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "lake", "surface": "ice",
		"points": [[0, 0], [12, 0], [24.1, 0], [36.1, 0], [48.1, 0], [60.2, 0], [72.2, 0], [84.2, 0], [96.2, 0], [108.3, 0], [120.3, 0], [132.3, 0], [144.4, 0], [156.4, 0], [168.4, 0], [180.5, 0], [192.5, 0], [204.5, 0], [216.6, 0], [228.6, 0], [240.6, 0], [252.7, 0], [264.7, 0], [276.7, 0], [288.7, 0], [300.8, 0], [312.7, -1.1], [324.4, -4], [335.4, -8.6], [345.7, -14.9], [354.8, -22.7], [362.6, -31.8], [369, -42], [373.7, -53], [376.8, -65.7], [377.8, -77.6], [376.9, -89.6], [374.2, -101.3], [369.7, -112.5], [362.9, -122.5], [354, -130.7], [344.4, -136.2], [332.8, -139.7], [320.7, -140.5], [308.9, -138.7], [297.6, -134.5], [287.5, -128.1], [278.8, -119.8], [271.6, -109.1], [267, -98], [262.8, -86.7], [258.7, -75.4], [254.6, -64.1], [250.5, -52.7], [246.4, -41.4], [242.3, -30.1], [238.1, -18.8], [234, -7.5], [229.9, 3.8], [225.8, 15.1], [221.7, 26.4], [217.6, 37.8], [213.4, 49.1], [208, 59.8], [200.5, 69.1], [191.2, 76.7], [180.5, 82.2], [169, 85.5], [157, 86.2], [145.1, 84.5], [133.9, 80.4], [122.9, 75.3], [112, 70.2], [100.8, 65.9], [89, 63.8], [77, 64.1], [65.2, 66.8], [54.3, 71.6], [44.5, 78.5], [36.2, 87.3], [29.2, 97.2], [22.1, 107.2], [15, 117.1], [6.5, 125.6], [-3.7, 132.1], [-15, 136.2], [-26.9, 137.8], [-38.9, 136.8], [-50.4, 133.3], [-60.9, 127.4], [-69.9, 119.4], [-77, 109.7], [-81.8, 98.7], [-84.2, 86.9], [-84, 74.8], [-81.2, 63.1], [-76, 52.3], [-68.9, 42.4], [-61.5, 32.7], [-53.9, 23.3], [-45, 15.2], [-34.8, 8.7], [-23.7, 3.9], [-12, 1]],
	},
]



## A track driven the other way round: same ground, new corners.
static func reversed(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	var p: Array = def.points
	var q := [p[0]]
	for i in range(p.size() - 1, 0, -1):
		q.append(p[i])
	d.points = q
	d.id = def.id + "-r"
	d.name = def.name + " Reverse"
	d.reverse = true
	return d


## A drift track's dirt version (Guillaume, 2026-12-12, asked whether to keep a dirt drift mode: "maybe
## even the same tracks, but as dirt or as asphalt"): the same layout on gravel, raced by rally cars,
## with a dirt look for its theme.
const DIRT_THEMES := {"desert": "quarry"}


## A track built for one ground (a dirt-only track): it sets its own surface, has no other version,
## and only its class drives it.
static func dedicated(def: Dictionary) -> bool:
	return def.has("surface")


static func dirt(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	d.id = def.id + "-dirt"
	d.name = def.name + " Dirt"
	d.surface = "gravel"
	d.theme = DIRT_THEMES.get(def.theme, "forest")
	d.erase("mood")  # another place, another light
	return d


## The ground a circuit is on: "tarmac" (road), "gravel" (dirt) or "ice".
static func surface(def: Dictionary) -> String:
	return def.get("surface", "tarmac")


## The circuits as the menus list them: each one both ways round, the shared ones on tarmac (the car
## picked afterwards decides the ground, see on_ground), the dirt-only ones as they are.
static func listed() -> Array:
	var out := []
	for d in ALL:
		out.append_array([d.id, d.id + "-r"])
	return out


## Every circuit the game can run: each both ways round, on tarmac and on dirt.
static func variants() -> Array:
	var out := []
	for d in ALL:
		out.append_array([d.id, d.id + "-r"])
		if not dedicated(d):
			out.append_array([d.id + "-dirt", d.id + "-dirt-r"])
	return out


## A listed circuit on the ground a class of car drives: dirt for rally cars, tarmac for the rest.
static func on_ground(id: String, cls: String) -> String:
	var rev := id.ends_with("-r")
	var base := id.trim_suffix("-r").trim_suffix("-dirt")
	for d in ALL:
		if d.id == base and dedicated(d):
			return id  # a dirt-only track stays itself
	return base + ("-dirt" if Sim.world_of(cls) == "gravel" else "") + ("-r" if rev else "")


## The circuits of a world (Guillaume, 2026-12-16: "pick the world first"), as raced: tarmac = the
## shared tracks; dirt = the dirt-only tracks, then the shared ones' dirt versions; ice = the ice
## tracks. Driven forward: the way round is an option on the circuit, not a circuit of its own
## (Guillaume, 2026-12-17: "Make reverse an option instead of a completely separate track"), see way().
static func in_world(world: String) -> Array:
	var out := []
	for d in ALL:
		if dedicated(d) and surface(d) == world:
			out.append(d.id)
	if world == "tarmac" or world == "gravel":
		var sfx := "-dirt" if world == "gravel" else ""
		for d in ALL:
			if not dedicated(d):
				out.append(d.id + sfx)
	return out


## A circuit id driven forward or the other way round.
static func way(id: String, rev: bool) -> String:
	var base := id.trim_suffix("-r")
	return base + "-r" if rev else base


## The menu's id for any variant (its tarmac version).
static func menu_id(id: String) -> String:
	return on_ground(id, "")


static func by_id(id: String) -> Dictionary:
	var base := id.trim_suffix("-r")
	var on_dirt := base.ends_with("-dirt")
	base = base.trim_suffix("-dirt")
	for d in ALL:
		if d.id == base:
			var v: Dictionary = dirt(d) if on_dirt and not dedicated(d) else d
			return reversed(v) if id.ends_with("-r") else v
	return ALL[0]
