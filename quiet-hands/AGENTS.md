# Notes for coding agents

Quiet Hands (working title) is Guillaume's mobile squad stealth game, started 2026-12-05 from his
brief (a Commandos-style game for touch, in an invented mid-century war). Godot 4.7, landscape.
The design is the Claude Doc "Stealth: first level and first three characters (design v1)"; the
numbers in `scripts/sim.gd` come from it and are meant to be tuned by playtest.

The game must stay original: its own names, art, layout and look; only genre and mechanics are
inspired by the references in the brief (Commandos, Defilade, Hitman, Trackmania).

## Principles from the brief

- **Pure real time.** No pause, no slow motion, no plan-then-execute. Don't add any.
- **Controls are the main thing.** One character driven at a time, very fast switching, directions
  by sliding thumbs. Nothing to hold (Guillaume, 2026-12-06): every button acts on one tap.
  Touch the world to act on a thing (Guillaume, 2026-12-06: "touch the tower to climb, touch the
  target to stab"): the character walks there quietly and does it; the stick cancels. Tapping
  bare ground does nothing (no tap-to-walk). Anyone can lie down and crawl.
- **Deterministic runs.** No randomness and no wall clock in the rules; patrols run on a clock that
  starts at the first input. The same inputs give the same run (`Sim.tape`, `step_from`), so times
  compare fairly and ghosts or replays stay possible. Tested.
- **3D since 2026-12-05** (Guillaume found the 2D greybox very poor and asked for a 3D version
  like Commandos): a raised, angled tactical camera over a 3D night headland. Everything is
  procedural (no imported models), placeholder sounds. Rules stay 2D on the ground plane.
- Guillaume also wants the controls, the level and the rules rethought (2026-12-05, "all of it");
  proposals were to follow the 3D rebuild.

Defaults picked in the design doc and not yet confirmed by Guillaume (easy to change): the title,
the invented war, the alarm brings reinforcements instead of failing, no "follow me" order, the
fixed top-down camera, the names Wren, Keeper, Fuse.

## Code

- `level.gd`: level 1 as data, in metres (x east, y south). Obstacles (`building` blocks moving
  and sight, `rock`, `lowwall` Wren vaults, `hedge` Wren squeezes through), the fence as cuttable
  segments, cover zones, bushes (hide bodies), lamps, mines, guard routines, guard nav points.
- `sim.gd`: all the rules, stepped at 60 Hz, no nodes. Squad actions, guard senses (cone, near and
  far sight, lamps, cover, hearing), the five states (calm, suspicious, startled = shout window,
  alert, and the siren/alarm with the truck), overwatch, mines, the charge and the blast, the boat,
  the clock, the measures the design asks for (`summary()`), and `tape` (every step's input).
- `stage.gd`: the 3D level built from `Level` (ground texture painted from the data, cliffs, sea
  shader, wind-blown grass, hedges, buildings, fence, mast, lamps, boats) and everyone on it from
  the Sim. Sim (x, y) = 3D (x, 0, y), north is -Z. Vision cones and flat marks (aims, rings, noise,
  routes) are ImmediateMeshes rebuilt each frame. Buildings fade while someone is behind them.
- `figure.gd`: a low-poly person from simple solids with a procedural walk, crouch, aim, lying
  and carried poses; each squad member and guard type has its own look.
- `missions.gd`: the missions in play order. Guillaume asked (2026-12-05) that controls be
  understandable at once and that each character get a tutorial, the first with a single
  character: Training 1 Wren alone, 2 Keeper alone, 3 Fuse alone, then the raid with all three.
  Each mission has its squad, starts, guards, goal and coach steps (one instruction at a time,
  each waiting for its condition, pointing at a control or a place). Same headland map.
- `hud.gd`: touch controls, drawn with pictures (`icons.gd`), no words on buttons: the MOVE
  stick, the action button (knife / rifle / firecracker: one tap; slide from it to aim by hand),
  the second button (whistle / mark), the lie-down button (everyone), the yellow USE button
  (one tap; its picture shows what is in reach), portraits with the character's face
  (`faces.gd` renders the 3D heads). Touchable things (`Sim.touch_targets`) get a small picture
  in the world; a short tap on one sends the character (`act("touch", kind, id)`). World tags (what USE does here, which guard the knife can take), the
  coach panel and its pointers, the mission list, the end screen with Retry / Next / Missions.
  Keyboard and mouse for computers.
- `game.gd`: the scene: Sim + Stage + Camera3D (56 degrees down, 18 m back, glides 0.25 s on a
  switch, backs off 40% for Keeper), `screen_pos()` for the HUD's markers,
  instant restart, saves (`user://quiet_hands.json`: best time, runs with their measures), the
  in-game "Update to build N" check. `sfx.gd`: synthesised placeholder sounds.

## Self-update (Android)

Same scheme as Grand Prix de Gym and Vantage: `scenes/boot.tscn` (`scripts/boot.gd`) is the main
scene. It checks `update.json` at launch and loads a newer `quiet-hands.pck` built for the same
shell; a new shell (engine, `project.godot`, `export_presets.cfg`, the updater) offers the new APK
instead, so avoid needless edits to those files. `boot.gd` must not use any game class. The game
also checks quietly and shows "Update to build N" at the top (restarts into it).
The "Android Store" preset (feature tag `store`) never updates itself.

## Tests and tools

- `tests/sim_test.gd`: the rules and the level's layout.
- `tests/route_test.gd`: a scripted player wins level 1 by the cliff route with real inputs only
  (stick, switches, aims, taps, holds), silently, and the tape replays to the same run. If a
  layout or rule change breaks it, fix the route or rethink the change, don't drop the test.
- `tests/training_test.gd`: each training mission is won with real inputs by following its
  coach steps in order (each step's condition must come true in turn).
- `tests/controls_test.gd`: fake touches on the real scene (buttons, mission list, Next).
- `tests/update_test.gd`: the updater.
- `tools/shots.gd`: screenshots; `tools/replay.gd`: plays a tape in the real scene (to film it);
  `tools/icon.py`: the placeholder icons.
  `xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --path . --script tools/shots.gd -- out_dir`
