class_name Progress
extends Node3D
## Which lifts run. They open one after the other, from the village outwards, each with new parts of the mountain (Guillaume,
## 2027-01-02: "build a progression into the game, unlocking lifts one after the other to unlock parts of the moutain").
##
## Riding opens them: a challenge ridden to its end is worth a star, silver two, gold three. The steps never ask for more stars
## than there are challenges within reach, so whoever finishes them all gets on, medals or not. A lift that opened stays open.

## Stars it takes, the lift, the ones that open with it (the ways back out of where it leads), and what there is to ride from it.
const STEPS := [
	[0, ["Télésiège du Village", "Téléski du Parc"], ["La Passerelle", "Le Ruisseau", "Snowpark", "La Ligne"]],
	[2, ["Le Plan"], ["La Balade", "Le Balcon"]],
	[4, ["Le Belvédère"], ["La Forêt Blanche"]],
	[7, ["Le Sommet"], ["Les Lacets", "Le Grand Bol", "L'Arête", "Le Vol du Sommet", "La Traverse", "Le Raccourci", "La Combe d'Or"]],
	[11, ["Le Col", "Téléski du Tremplin"], ["La Corniche", "Le Goulet", "Les Marmottes", "Big Air"]],
	[15, ["Téléski du Cross"], ["Le Cross"]],
	[19, ["Les Chalets", "Les Praz"], ["Le Passage", "Le Sous-Bois", "Le Hameau", "Les Granges"]],
	[23, ["Les Lames", "Le Lac"], ["Le Grand Blanc", "Le Vallon du Lac", "La Haute Route", "Le Bois Roux", "Les Séracs", "Le Schuss", "Combe Noire", "La Dent", "Le Torrent", "Le Grand Vol"]],
	[28, ["L'Aiguille"], ["Les Tables", "Le Glacier", "Les Chamois", "Le Couloir"]],
	[34, ["La Dent Blanche"], []],
]
const SHUT := Color("93a1ae")          # the colour of a closed lift on signs and map

var step := 0                         # the last one open
var news := -1                        # a step that has opened and has not been shown yet
var resort: Resort
var tasks: Challenges
var _bars := {}                       # lift -> what stands across its entrance


func setup(r: Resort, t: Challenges) -> void:
	resort = r
	tasks = t
	for l in resort.lifts:
		var b := _barrier(l)
		add_child(b)
		_bars[l] = b
	tell()


## What a challenge has brought so far, 0 .. 3.
static func worth(c: Challenges.One) -> int:
	return 3 - c.medal if c.medal >= 0 else int(c.best > 0.0)


func stars() -> int:
	var n := 0
	for c in tasks.all:
		n += worth(c)
	return n


## The step a lift or a challenge opens with.
static func step_of(name_: String) -> int:
	for i in STEPS.size():
		if name_ in STEPS[i][1] or name_ in STEPS[i][2]:
			return i
	return 0


func is_open(name_: String) -> bool:
	return step_of(name_) <= step


## Stars still missing for a lift.
func missing(l: Resort.Lift) -> int:
	return maxi(int(STEPS[step_of(l.name)][0]) - stars(), 1)


func all_open() -> bool:
	return step >= STEPS.size() - 1


## Opens what the stars are enough for. True if that was something.
func count(quiet := false) -> bool:
	var was := step
	var n := stars()
	while not all_open() and n >= int(STEPS[step + 1][0]):
		step += 1
	if step == was:
		return false
	if not quiet:
		news = step
	tell()
	return true


## Everything open at once: tests and tools.
func open_all() -> void:
	step = STEPS.size() - 1
	news = -1
	tell()


func tell() -> void:
	for l in resort.lifts:
		l.shut = not is_open(l.name)
		if l.shut:
			l.still = true
			l.empty = true
			l.run = 0.0
		elif news < 0 and l.still:         # open from the start of the day: it runs; one that has just opened waits to be shown
			l.still = false
			l.empty = false
			l.run = 1.0
		(_bars[l] as Node3D).visible = l.shut


## The lift a step is about.
func lift(n: int) -> Resort.Lift:
	for l in resort.lifts:
		if l.name == STEPS[n][1][0]:
			return l
	return null


## "3 more stars open Le Sommet"
func next_up() -> String:
	if all_open():
		return "All lifts are open"
	var l := lift(step + 1)
	var n := missing(l)
	return "%d more %s to open %s" % [n, "star" if n == 1 else "stars", l.title()]


## A rope with flags from post to post across the way in, and a round sign: closed.
func _barrier(l: Resort.Lift) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := resort.foot(l)
	var along := -15.0 if not l.drag else -7.0      # clear of the roof, so that it is seen
	var half := 3.1 if not l.drag else 1.6
	var side := Vector2(l.across.x, l.across.z)
	var mid := Vector2(foot.x, foot.z) + Vector2(l.way().x, l.way().z) * along
	var tops := []
	for i in 3:
		var p := mid + side * half * (i - 1)
		tops.append(resort.mountain.on(p.x, p.y) - foot + Vector3(0, 1.15, 0))
	Furniture.rope(st, tops)
	Furniture.closed_sign(st, Transform3D(Basis(l.across, Vector3.UP, l.across.cross(Vector3.UP)), tops[1] + l.way() * -0.15 - Vector3(0, 1.15, 0)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Picnics.paint()
	mi.position = foot
	mi.visibility_range_end = 320.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
