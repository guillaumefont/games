class_name Rules
extends RefCounted
## Data and rules shared by the four apparatus: figures, levels, difficulty settings, medals, saves.
## Game positions use the original 800 x 400 "logical" side view (y grows downward, GROUND is the floor).

const W := 800.0
const H := 400.0
const GROUND := 322.0

const GOOD := Color("#9cf59c")
const BAD := Color("#ff8a8a")
const GOLD := Color("#ffd23f")

const COLORS := ["#ff4f9a", "#3b82f6", "#8b5cf6", "#14b8a6", "#f4b400", "#e11d48"]

## Facile gives more time and wider windows; Très difficile is faster with tight windows.
## slowmo: game speed on the vault's springboard (the rest is in music, at a steady tempo).
const DIFFS := [
	{"name": "Facile", "spd": 0.8, "tol": 1.4, "slowmo": 0.4},
	{"name": "Moyen", "spd": 1.0, "tol": 1.0, "slowmo": 0.5},
	{"name": "Difficile", "spd": 1.15, "tol": 0.75, "slowmo": 0.65},
	{"name": "Très difficile", "spd": 1.3, "tol": 0.55, "slowmo": 0.8},
]

# ---- vault ----
const SKILLS := {
	"salto": {"name": "Salto", "dir": "U", "val": 1.2},
	"vrille": {"name": "Vrille", "dir": "R", "val": 1.4},
	"vrilleG": {"name": "Vrille", "dir": "L", "val": 1.4},
	"double": {"name": "Double salto", "dir": "shape_o", "val": 2.4},
}
const VAULT_LEVELS := [
	["salto"],
	["vrille"],
	["salto", "vrille"],
	["salto", "salto"],
	["vrilleG", "vrille"],
	["double"],
	["vrille", "salto", "vrilleG"],
	["salto", "double", "vrille"],
	["vrille", "double", "salto", "vrilleG"],
	["vrille", "vrilleG", "double", "vrille", "vrilleG"],
]

# ---- uneven bars ----
const MOVES := {
	"tour": {"name": "Grand tour", "dir": "U", "zone": "haut", "val": 1.0},
	"pirouette": {"name": "Pirouette", "dir": "L", "zone": "haut", "val": 1.4},
	"lacher": {"name": "Lâcher", "dir": "R", "zone": "devant", "val": 1.8},
	"sortie": {"name": "Sortie salto", "dir": "D", "zone": "devant", "val": 1.4},
	"soleil": {"name": "Soleil", "dir": "shape_o", "zone": "haut", "val": 1.6},
	"sortieV": {"name": "Sortie vrillée", "dir": "shape_j", "zone": "devant", "val": 1.6},
}
## Where on the circle around the bar (0 = hanging down, π/2 = in front, π = up top) a move can be
## made. Several spots per turn for most moves, so the next gesture comes quickly (Guillaume,
## 2026-11-30: "il faut attendre de faire un tour à chaque fois… on s'ennuie").
const ZONES := {"haut": [PI / 2.0, PI, 1.5 * PI], "devant": [PI / 2.0]}
const BARS_LEVELS := [
	["tour", "sortie"],
	["tour", "tour", "sortie"],
	["tour", "pirouette", "sortie"],
	["tour", "lacher", "sortie"],
	["pirouette", "lacher", "sortie"],
	["tour", "soleil", "lacher", "sortie"],
	["tour", "pirouette", "lacher", "soleil", "sortieV"],
	["soleil", "tour", "lacher", "pirouette", "sortie"],
	["pirouette", "soleil", "lacher", "pirouette", "tour", "sortieV"],
	["soleil", "pirouette", "lacher", "soleil", "tour", "sortieV"],
]

# ---- floor (in music) ----
const FLOOR_EL := {
	"rondade": {"name": "Rondade", "dir": "L", "val": 0.8, "anim": "low", "sense": 1},
	"flicflac": {"name": "Flic-flac", "dir": "D", "val": 1.0, "anim": "low", "sense": -1},
	"salto": {"name": "Salto", "dir": "U", "val": 1.2, "anim": "high", "sense": 1},
	"vrille": {"name": "Vrille", "dir": "R", "val": 1.4, "anim": "twist", "sense": 1},
	"sautmains": {"name": "Saut de mains", "dir": "shape_u", "val": 1.0, "anim": "front", "sense": 1},
	"double": {"name": "Double salto", "dir": "shape_o", "val": 2.0, "anim": "double", "sense": 1},
}
const FLOOR_LEVELS := [
	["rondade", "salto"],
	["rondade", "flicflac", "salto"],
	["flicflac", "salto", "vrille"],
	["rondade", "flicflac", "salto", "vrille"],
	["rondade", "sautmains", "rondade", "vrille"],
	["rondade", "flicflac", "salto", "sautmains", "salto"],
	["rondade", "flicflac", "double", "vrille", "salto"],
	["rondade", "sautmains", "vrille", "rondade", "double"],
	["rondade", "flicflac", "salto", "sautmains", "double", "vrille"],
	["rondade", "flicflac", "double", "vrille", "sautmains", "salto", "vrille"],
]

# ---- beam ----
const BEAM_EL := {
	"saut": {"name": "Saut groupé", "dir": "U", "val": 1.0, "anim": "tuckjump"},
	"roue": {"name": "Roue", "dir": "R", "val": 1.2, "anim": "wheel"},
	"pirouette": {"name": "Pirouette", "dir": "L", "val": 1.2, "anim": "spin"},
	"salto": {"name": "Salto", "dir": "U", "val": 1.6, "anim": "flip"},
	"biche": {"name": "Saut de biche", "dir": "shape_l", "val": 1.2, "anim": "stag"},
	"chat": {"name": "Saut de chat", "dir": "shape_z", "val": 1.2, "anim": "cat"},
	"demitour": {"name": "Demi-tour", "dir": "shape_u", "val": 0.0, "anim": "pivot"},
	# the dismounts (keys start with "sortie"), harder and harder through the levels
	# (Guillaume, 2026-12-01: "on aimerait bien avoir des sorties différentes")
	"sortie": {"name": "Sortie groupée", "dir": "D", "val": 1.0, "anim": "dismount", "style": "tuck"},
	"sortieC": {"name": "Sortie carpée", "dir": "D", "val": 1.2, "anim": "dismount", "style": "pike"},
	"sortieT": {"name": "Sortie tendue", "dir": "D", "val": 1.4, "anim": "dismount", "style": "layout"},
	"sortieV": {"name": "Sortie vrillée", "dir": "shape_j", "val": 1.6, "anim": "dismount", "style": "twist"},
	"sortieD": {"name": "Double salto", "dir": "shape_o", "val": 1.8, "anim": "dismount", "style": "double"},
}
const BEAM_LEVELS := [
	["saut", "sortie"],
	["saut", "pirouette", "sortie"],
	["saut", "roue", "sortieC"],
	["saut", "salto", "sortieC"],
	["saut", "roue", "pirouette", "sortieT"],
	["saut", "biche", "salto", "sortieT"],
	["saut", "roue", "pirouette", "salto", "sortieV"],
	["roue", "biche", "pirouette", "chat", "sortieV"],
	["saut", "roue", "salto", "biche", "chat", "sortieD"],
	["saut", "roue", "biche", "pirouette", "salto", "chat", "sortieD"],
]

const APPS := [
	{"id": "vault", "name": "Saut de cheval",
		"how": "Tape vite sur l'écran pour courir. Sur le tremplin elle ralentit : glisse vers le haut pour l'appel. Là, la musique démarre ! Dessine chaque geste en rythme, quand l'anneau doré touche le cadre : vers le haut pour pousser sur le cheval, puis les saltos et vrilles en l'air (une boucle pour le double salto), et vers le bas pour la réception."},
	{"id": "bars", "name": "Barres asymétriques",
		"how": "La gymnaste tourne autour de la barre. En musique ! Dessine le geste quand son corps passe dans l'arc vert et que l'anneau doré touche le cadre, en rythme. Le Lâcher la fait voler jusqu'à la barre du haut, la Sortie la fait atterrir sur le tapis."},
	{"id": "floor", "name": "Sol",
		"how": "En musique ! Les pancartes descendent à droite : dessine le geste quand la pancarte arrive dans le cadre et que l'anneau doré le touche, en rythme."},
	{"id": "beam", "name": "Poutre",
		"how": "La gymnaste avance sur la poutre. En musique ! Sur chaque tapis vert, dessine le geste quand l'anneau doré touche le cadre, en rythme. S'il y a beaucoup de figures, elle fait des allers-retours : dessine un U pour son demi-tour au bout de la poutre."},
]


static func levels_of(app: String) -> Array:
	match app:
		"vault": return VAULT_LEVELS
		"bars": return BARS_LEVELS
		"floor": return FLOOR_LEVELS
		_: return BEAM_LEVELS


static func app_name(app: String) -> String:
	for a: Dictionary in APPS:
		if a.id == app:
			return a.name
	return app


## Every figure of an apparatus: key -> {name, dir, val, ...}.
static func table(app: String) -> Dictionary:
	return {"vault": SKILLS, "bars": MOVES, "floor": FLOOR_EL, "beam": BEAM_EL}[app]


## Difficulty score of a routine done in full (base value + every figure).
static func routine_d(app: String, keys: Array) -> float:
	var d: float = {"vault": 2.0, "bars": 1.0, "floor": 1.2, "beam": 0.8}[app]
	for k: String in keys:
		d += float(table(app)[k].val)
	return d


## Difficulty score of a level's own routine. The medals and the target are counted from it, whatever
## routine the player puts together (Routine).
static func max_d(app: String, lv: int) -> float:
	return routine_d(app, levels_of(app)[lv])


## Score needed on a level to open the next one: 85 % of the best possible note
## (difficulty + 10), rounded to a tenth. Shown in the menu, during the routine and on the result.
const TARGET := 0.85


static func target(app: String, lv: int) -> float:
	return snappedf(TARGET * (max_d(app, lv) + 10.0), 0.1)


## True when this result opens the next level (a failed try never does).
static func unlocks(app: String, lv: int, total: float, failed: bool) -> bool:
	return not failed and lv + 1 < levels_of(app).size() and total >= target(app, lv) - 0.0005


## Names of the figures a level has that no lower level of the apparatus had.
static func new_figures(app: String, lv: int) -> PackedStringArray:
	var known := {}
	var out := PackedStringArray()
	for i in lv + 1:
		for k: String in levels_of(app)[i]:
			var n: String = table(app)[k].name
			if i == lv and not known.has(n):
				out.append(n)
			known[n] = true
	return out


## "or", "argent", "bronze" or "" from the final note against the best possible one.
static func medal(total: float, best_possible: float) -> String:
	var r := total / best_possible
	if r >= 0.93:
		return "or"
	if r >= 0.83:
		return "argent"
	if r >= 0.7:
		return "bronze"
	return ""


static func ang_diff(a: float, b: float) -> float:
	var d := fposmod(a - b, TAU)
	return minf(d, TAU - d)


## French score with one decimal: 11,2
static func fmt1(n: float) -> String:
	return ("%.1f" % n).replace(".", ",")


## French score with three decimals: 13,450
static func fmt(n: float) -> String:
	return ("%.3f" % n).replace(".", ",")


# ---- saves: temp file then rename, previous kept as a backup ----

static func fresh() -> Dictionary:
	return {
		"color": COLORS[0], "diff": 1, "name": "",
		"outfit": "uni", "hair": "chouchou", "seen_stars": 0,   # see Wardrobe
		"unlocked": {"vault": 1, "bars": 1, "floor": 1, "beam": 1},
		"best": {"vault": [], "bars": [], "floor": [], "beam": []},
		"routines": {},                                         # see Routine
	}


static func _read_save(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else null


static func load_game(path: String) -> Dictionary:
	var s := fresh()
	for p: String in [path, path + ".tmp", path + ".bak"]:
		var data: Variant = _read_save(p)
		if data != null:
			for k: String in data:
				if s.has(k) and typeof(s[k]) == TYPE_DICTIONARY and typeof(data[k]) == TYPE_DICTIONARY:
					(s[k] as Dictionary).merge(data[k], true)
				else:
					s[k] = data[k]
			s.diff = clampi(int(s.diff), 0, DIFFS.size() - 1)
			for a: String in ["vault", "bars", "floor", "beam"]:
				s.unlocked[a] = clampi(int(s.unlocked[a]), 1, levels_of(a).size())
			return s
	return s


static func save_game(s: Dictionary, path: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(s))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK
