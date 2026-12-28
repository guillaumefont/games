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
- **A production line** (Guillaume, 2026-12-28 17:48), after a hall with workshops one walked into ("tu sors du truc, tu reviens
  dedans"). Customers come into the shop, leaf through the catalogue and order; the belt carries the squishy by itself from
  station to station. Stations open as the rushes go ("hyper important"): slime, then moulding and painting, charms, dumplings,
  wax. Gel and water are still to be made: `needs: null` in `Factory.SHOPS`.
- **Two ways to begin** (2026-12-28 19:25: "plutôt que de devoir aller à la xème étape pour la mousse"): from the start, foam goes to
  the left and slime to the right (`Factory.LINES`), each line showing only its own stations. Stations both lines have are
  built twice (`foam_charms`...; ask `Stage.x_of`). Until foam is won there is no start, only the slime line.
- **Few hints**: he found it "presque trop simple", the player must remember the order. Only the first two rushes guide.
- **The old hall is kept in case he wants it back**: commits a2e2733 (tap to walk) and 9e5c04b (joystick).
- **Painting**: a foam squishy leaves the oven without a face, and the player draws it (`paint.gd`). Orders accept any drawing.
- **"Butter" is only the moulded foam squishy**. The slime texture `butter` is shown as "Crémeux": with one name for both he picked
  the slime when the order wanted the mould.
- **A green line in the yellow zone** of the filling gauge is the perfect score (`Rules.FILL_BEST`).
- **Vibration** comes from the simulated squishy, never from how hard or how long the finger presses (he refused that): it swells
  while the squishy gives way, calms down as it gets compact ("plus il est compact, moins il vibre"), and stops once the finger
  has left ("pas quand il reprend sa forme"). Small ticks sent one by one were not natural enough: `Feel.curve_of` works
  out the whole press at once and the phone plays it without a seam. Three kinds to compare from the home screen: Guillaume
  liked "Pâte" (now the default), but on builds where "Vague" and "Grains" were both the same fallback; ask again, then make one feel per material: slime deep and soft, foam almost mute, beads in grains, wax a sharp crack.
- **Mixing follows the finger**: he found the first swirl "un peu décevante". Streaks go where the finger goes.
- **Pouring and colouring follow the finger** ("le geste pour mettre le slime dans le pot est un peu nul"): `Bowl.pour_at`.
- **Even or marbled**: the mixer works alone and only makes an even slime; marbling is made by hand, and mixing evenly by hand
  takes long (his decision). A place of the bowl blends only where the finger stirred it (`Marble.stir`): he disliked the
  moment when everything changed at once.
- **A tray for each order** (`job.gd`). Things that take time (mixer, oven) work while one does something else, like the oven of a
  pizza game, but two squishies sharing the belt were "awkward, les deux se superposent" (2026-12-28 18:41). So every order
  card holds its own bowl, dough, mould and squishy; only the chosen one is on the belt, a tap on a card changes trays, and
  the cards show how far the machines are. Casual mode has three trays. Nothing may show two trays at once.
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
- `scripts/factory.gd`: the line and the shop, `SHOPS` (the stations in order, and what opens each), one function per machine,
  `bake()` which melts the plain meshes together (a phone would draw hundreds of things otherwise). `walker.gd` someone who
  walks, `shop.gd` the customers.
- `scripts/stage.gd`: the camera (`VIEWS`), the belt, what lies on it.
- `scripts/game.gd`: state, orders, clock, fingers. `view` is home, shop, a station or press; `ride()` moves the belt, `after()` is the
  next station, `finished()` says when it may leave, `refusal()` why a station cannot take it. `scripts/hud.gd` + `ui.gd`:
  every screen; 1 point = 1/400 of a phone's width.
- `scripts/job.gd`: a tray. `Game.jobs` goes with `Game.active`; `game.bowl`, `table`, `mould` and `piece` are the chosen tray's (`sel`).
- `scripts/paint.gd`: strokes drawn on the front of a squishy, kept in its spec, and the picture its skin shows.
- `scripts/pics.gd`: pictures of squishies for the cards, taken by off-screen cameras. `scripts/sfx.gd`: synthesised sounds.
- `scripts/feel.gd`: the phone's motor. `Input.vibrate_handheld` is unmarked, so it counts as touch feedback, which is off on his
  phone: he felt nothing. `Feel` calls android.os.Vibrator itself, marked as a game, and he feels it. A curve is an envelope
  (Android 16, `areEnvelopeEffectsSupported`), else a waveform in 20 ms steps; grains are a composition of PRIMITIVE_LOW_TICK or
  TICK. A new effect replaces the one that plays, from 0: that is why live pieces feel chopped. **Godot hands a Java
  boolean over as the int 1 or 0**: read it with `Feel.yes`, since `== true` is always false (up to build 1014 a Pixel 11 Pro was told
  "non" twice). "Pâte" stays a waveform even where envelopes exist: that is the version he liked. The panel ends with a
  code, `37-111`: Android's version, then strength, envelope and grain, 1 yes, 0 no, ? no answer. Not confirmed on a phone yet.
- `scripts/boot.gd`: the shared self-update, settings `[squishy_factory]`; it must not use any game class.
- Order times in `RUSHES` are a first guess: tune them after Guillaume has played.
- Icons: `tools/icon_shot.gd` then `tools/icon.py`.
