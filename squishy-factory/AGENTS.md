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
- **The factory floor** (Guillaume, 2026-12-28, plan approved the same day). Customers come into the shop, leaf through the
  catalogue and order; the character walks from workshop to workshop to make the squishy; workshops open as the rushes go
  ("hyper important"). A grid of boxes was refused ("c'est pas une vraie usine, c'est un schéma"): it is a real place,
  workshops around a big hall. Slime only at first, then moulding, then charms, then
  dumplings, wax (his order). Gel and water are still to be made: `needs: null` in `Factory.SHOPS`.
- **Mixing follows the finger**: he found the first swirl "un peu décevante". Streaks go where the finger goes.
- **Pouring and colouring follow the finger** ("le geste pour mettre le slime dans le pot est un peu nul"): `Bowl.pour_at`.
- **Even or marbled**: the mixer works alone and only makes an even slime; marbling is made by hand, and mixing evenly by hand
  takes long (his decision). A place of the bowl blends only where the finger stirred it (`Marble.stir`): he disliked the
  moment when everything changed at once.
- **Things that take time** (mixer, oven) work while one does something else, like the oven of a pizza game.
- **Glitter**: places are sent once to the GPU. Sent again at every move, they broke on his phone (a long yellow line).
- **A tap on the version number updates the game** (`Game.update_tap`): same shell, restart and `boot.gd` installs the
  pack; new shell, it opens the APK; web, it reloads.
- **The icon must be cute**: the pleated dumpling "fait un peu peur". Nothing toothy or pointed; pink on yellow stays.

Code:

- `scripts/rules.gd`: options, rushes, orders, matching, scores. No drawing.
- `scripts/shapes.gd`: one function per shape (a surface point for each direction), meshes, ray hits, the wax cut in pieces.
- `scripts/soft.gd` + `shaders/soft.gdshaderinc`: up to four finger dents that rise back slowly, squash and lean. Every
  material of a squishy includes it, so all its parts move together. Bits (beads, glitter, rhinestones, face) are MultiMeshes
  whose instances only carry a place on the surface.
- `scripts/looks.gd` materials and small parts, `squishy.gd` a finished squishy from its spec, `bowl.gd` (the bowl that goes
  round the slime workshops), `table.gd`, `dough.gd` (the skin: ball, flat disc and closed dumpling are vertex attributes,
  mixed in the shader).
- `scripts/mould.gd` + `shaders/foam.gdshader`: the moulding bench (pour, heat, pull the mould off). Foam squishies are `Rules.FOAMS`.
- `scripts/marble.gd` + `shaders/marble.gdshader`: the picture of the colour in the bowl, two small viewports in turn, dragged
  along the finger's strokes by a flow that keeps its volume.
- `scripts/factory.gd`: the hall and its workshops, `SHOPS` (what opens each), `door()` the mat one enters by, big signs,
  `bake()` which melts the plain meshes together (a phone would draw hundreds of things otherwise). `walker.gd` someone who
  walks, `shop.gd` the customers. `tools/factory_shot.gd` takes its picture.
- `scripts/stage.gd`: the camera and the two sets, the factory floor and the close view (a counter, `dress()`ed as the workshop).
- `scripts/game.gd`: state, orders, clock, fingers. `view` is home, floor, a workshop or press; `walk()` follows the joystick, `go_in()` enters, `refusal()` says
  why not, `next_shop()` guides. `scripts/hud.gd` + `ui.gd`: every screen; 1 point = 1/400 of a phone's width.
- `scripts/pics.gd`: pictures of squishies for the cards, taken by off-screen cameras. `scripts/sfx.gd`: synthesised sounds.
- `scripts/feel.gd`: the squishy felt through the motor. He felt nothing twice with `Input.vibrate_handheld`, whose vibrations
  are unmarked and count as touch feedback, often off. `Feel` now calls android.os.Vibrator itself, marked as a game; the
  "Vibration" button of the home screen tries three kinds, keeps one and shows what the phone reports. Untested on a phone.
- `scripts/boot.gd`: the shared self-update, settings `[squishy_factory]`; it must not use any game class.
- Order times in `RUSHES` are a first guess: tune them after Guillaume has played.
- Icons: `tools/icon_shot.gd` then `tools/icon.py`.
