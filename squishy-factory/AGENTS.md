# Notes for coding agents

Started 2026-12-28 from Guillaume's voice requests as a web prototype (`web/`), ported to Godot the same day ("fait un APK
Godot comme le reste"). The Godot game is the real one; `web/` is kept as a reference and no longer developed.

- **Slime is the base of everything** (Guillaume, 2026-12-28): it is sold alone or kept in the reserve as the filling
  of more complex squishies.
- **Orders combine options, richer with the level** ("les commandes peuvent être très riches, ça dépend du niveau du
  rush"). He rejected fixed recipes. `RUSHES[n].max` caps the options of an order, `rich` is how often each is used.
- **Finishing a rush unlocks options** ("X commandes à faire dans un temps donné"); **the inventory lists options, never
  combinations** ("il y en a trop"). Casual mode has no time limit. Everything is open there, even
  what no rush gave yet ("que ma fille puisse en casual essayer plein de recettes").
- **A mini squishy is a shape**, not something hidden inside another squishy.
- **The wax crust** cracks the first time the squishy is squeezed.
- **Next: a factory floor** (Guillaume, 2026-12-28). Customers come into the shop, leaf through the catalogue and order; a
  character walks from station to station to make the squishy; stations open as the rushes go. He asked for the plan first:
  wait for his go-ahead. He finds the present kneading animation "un peu décevante".

Code:

- `scripts/rules.gd`: options, rushes, orders, matching, scores. No drawing.
- `scripts/shapes.gd`: one function per shape (a surface point for each direction), meshes, ray hits, the wax cut in pieces.
- `scripts/soft.gd` + `shaders/soft.gdshaderinc`: up to four finger dents that rise back slowly, squash and lean. Every
  material of a squishy includes it, so all its parts move together. Bits (beads, glitter, rhinestones, face) are MultiMeshes
  whose instances only carry a place on the surface.
- `scripts/looks.gd` materials and small parts, `squishy.gd` a finished squishy from its spec, `bowl.gd`, `table.gd`, `dough.gd`
  (the skin: ball, flat disc and closed dumpling are vertex attributes, mixed in the shader), `stage.gd` (room, customers, camera).
- `scripts/game.gd`: state, orders, clock, fingers. `scripts/hud.gd` + `ui.gd`: every screen; 1 point = 1/400 of a phone's width.
- `scripts/pics.gd`: pictures of squishies for the cards, taken by off-screen cameras. `scripts/sfx.gd`: synthesised sounds.
- `scripts/feel.gd`: the home squishy felt through the motor (strength follows the dent). Without strength control (some
  phones, browsers) it uses pulse length instead. Home screen only until he has felt it.
- `scripts/boot.gd`: the shared self-update, settings `[squishy_factory]`; it must not use any game class.
- Order times in `RUSHES` are a first guess: tune them after Guillaume has played.
- Icons: `tools/icon_shot.gd` then `tools/icon.py`.
