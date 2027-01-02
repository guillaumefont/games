"""Takes out the trees nobody sees (Guillaume, 2026-12-29, at 15 fps in the forest: "we don't need that many trees").

The first rows along a run stay, they are what a missed bend ends in; deeper in the woods, where trees hide one another,
they stand further apart and a little taller. `bake.py` does this to its trees; on its own it does it to things.bin."""
import json, os
import numpy as np
from scipy.spatial import cKDTree

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mountain")


def thin(trees, pistes):
	"""`trees`: x, z, height."""
	deep = np.full(len(trees), 1e9)
	for p in pistes:
		l = np.array(p["line"], float)
		l = np.concatenate([l[:-1] + (l[1:] - l[:-1]) * t for t in (0, 0.25, 0.5, 0.75)] + [l[-1:]])
		deep = np.minimum(deep, cKDTree(l).query(trees[:, :2])[0] - p["half"])
	apart = np.interp(deep, [6, 16, 45], [0.0, 4.2, 8.0])
	near = cKDTree(trees[:, :2])
	kept = np.zeros(len(trees), bool)
	# those by the runs first, then the tallest
	for i in np.lexsort((-trees[:, 2], np.maximum(deep, 6) // 10)):
		kept[i] = apart[i] == 0 or not kept[near.query_ball_point(trees[i, :2], apart[i])].any()
	out = trees[kept].copy()
	out[:, 2] *= np.interp(deep[kept], [20, 60], [1.0, 1.12])
	print("trees", len(trees), "of which stay", len(out), "within 16 m of a run", (deep < 16).sum(), "stay", (deep[kept] < 16).sum())
	return out


if __name__ == "__main__":
	name = os.path.join(DIR, "things.bin")
	trees = np.fromfile(name, "<f4").reshape(-1, 3).astype(float)
	thin(trees, json.load(open(os.path.join(DIR, "mountain.json")))["pistes"]).astype("<f4").tofile(name)
