# Notes for coding agents

Zinc is Guillaume's 3D café pinball for phones, started 2026-12-08 from his brief: "3d pinball mobile
game. Take inspiration from real life cafe pinball machines. Adopt the same clean esthetics as the
other games." Godot 4.7, portrait (720 x 1440 base, `expand`). Original theme and layout: a French café
(awning, espresso cups, bar counter, till, croissants); only the genre and the parts of a real table
(flippers, slings, pop bumpers, ramp, saucer, drop targets, kickback, tilt, match) are borrowed.

## Code

- `scripts/table.gd`: the playfield as data, in centimetres (x right, y up the table, 52 x 106 cm,
  playfield x 0..48 plus the shooter lane). Every solid is a capsule segment or a circle; sensors are
  lines. **No upward-facing flat top and no gap narrower than a ball between two solids**: with
  gravity straight down the table, either one holds a ball forever. `tests/sim_test.gd` drops balls
  everywhere to check it (three such traps were found and fixed on day one).
- `scripts/sim.gd`: physics and rules, node-free and deterministic. **Pace**: Guillaume found the
  first version "too fast, impossible to play" (2026-12-09): table time runs at `Sim.SPEED` (0.55)
  of real time, every tuned speed kept, so a fall from the top takes ~1.5 s. No speed setting: Guillaume, 2026-12-09:
  "it's part of the game identity, not a difficulty setting". Rule timers (orders, ball save) stay in real
  seconds. 60 Hz steps of 8 substeps, a
  spatial grid for the walls, kinematic flippers (contact velocity from their angular speed),
  bumper/sling kicks, ramp and saucer move the ball outside the physics (ramp path in 3D from
  `Table.RAMP_PATH`). Rules react to `events` (`[kind, id, value]`), which the scene also uses for
  sounds. Messages for the backglass go in `messages`. Ball search kicks a ball that stops for 3 s.
- `scripts/stage.gd`: the 3D table built from the data (1 unit = 1 cm, sim (x, y) = 3D (x, h, -y)).
  Clean look: flat soft colours, white sun + ambient, no bloom. The playfield art is drawn once in a
  SubViewport (`PlayfieldArt`); lamps (inserts) are unshaded flat meshes recoloured each frame from
  the rules (`_lamps`); Label3D for text lying on the table.
- `scripts/backglass.gd`: the backbox at the top (awning, title, amber dot-matrix display, pause button).
  The display animates inside a clipped child (`_screen`, drawn by `_draw_screen`): the score rolls up and
  punches on awards >= 25,000 with floating "+points" tags, callouts slide in letter by letter, `BIG_NEWS`
  flashes in inverse video with sparks and a shimmer, `ALERTS` blink and shake, sub lines type on, long
  status lines scroll, and between games an attract loop runs (logo + cup, high score count-up, top 5,
  marquee, touch to play) with a scan-bar wipe. It never changes the backglass size.
- `scripts/hud.gd`: flipper/plunger marks and the cards (title, pause, game over, menu).
- `scripts/game.gd`: the scene, camera fit (`_fit_camera`: the whole table fits the view under the
  backglass, centred), touches (left/right halves; right half is the plunger while the ball waits;
  quick slide up = nudge), keys, sounds, short vibrations on phones (`BUZZ`, off in the pause card),
  saves (`user://zinc.json`: top 5 scores and the menu's options). Behind the title and the game-over card
  the bot plays silently (`demo`), like a real table's attract mode; `autoplay` lets the shots tool
  have it play a real game.
- `scripts/sfx.gd`: synthesised sounds (solenoid thunks, chime bells, arpeggios). No audio files.
- `scripts/bot.gd`: a simple player (tests, screenshots).
- Inter font (OFL) in `fonts/`. Font weights are FontVariations keyed by
  `TextServerManager.get_primary_interface().name_to_tag("wght")` as the key: a plain `"wght"`
  string key is silently ignored by Godot 4.7.

## Self-update (Android)

Same scheme as the other games: `scenes/boot.tscn` (`scripts/boot.gd`, settings `[zinc]` stamped by
CI) is the main scene and must not use any game class. Avoid needless edits to `project.godot`,
`export_presets.cfg` and the updater (they make a new shell, so installed apps must reinstall).

## Tests and tools

- `tests/sim_test.gd`: no resting place anywhere, plunger, cradle and flip, rules (locks, multiball,
  jackpot, lanes, orders, extra ball, tilt, kickback, ball save, game end).
- `tests/play_test.gd`: the bot plays six games: every feature reached, balls last > 20 s on
  average, same inputs give the same game. Its printed stats are the quickest balance check.
- `tests/controls_test.gd`: touches on the real scene. Headless Godot needs
  `root.push_input(e, true)`; `Input.parse_input_event` does not reach the GUI there.
- `tests/update_test.gd`: the updater.
- `tools/shots.gd`: screenshots of a scripted game:
  `xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir`
- `tools/display_shots.gd`: frames of the backglass alone at 2x (scripted awards and callouts, or the
  attract loop) for GIFs; usage in its header. Fast (~1 min) compared with `shots.gd`.
- `tools/icon.py`: the icons (Pillow).

## Framing (Guillaume, 2026-12-09)
The table must fill as much of the phone as possible: compact one-row backglass (`BACKGLASS_H` 128, title + display + pause on one row) and a steep camera (pitch 72→54) fitted tightly to the cabinet with no margins. Don't grow the backglass or add margins back.
Notch (Guillaume, 2026-12-09: "the scoreboard interferes with the notch"): `game.gd _safe_top()` reads the display safe area on phones and the backglass awning grows by that inset (`Backglass.inset`), so the score row sits below the cutout. `ZINC_NOTCH=<px>` fakes a notch for screenshots.

## Feel and finish (Guillaume, 2026-12-09: "a little bit of heft", "too many sharp angles", "bumpers don't look like bumpers")
- Heft: `G` 320 with `FLIP_UP_SPEED` 48 (shot reach about the same as before, the ball drops harder), walls keep 75% of their bounce (`WALL_DEAD`), a resting flipper soaks the ball (`FLIP_E_REST` 0.05), more grip along walls. Feedback in game.gd: `thud` on flipper hits and hard wall hits, a rolling rumble that follows the fastest ball (`Sfx.roll`), and a short camera jolt (`SHAKE`, via `cam.h_offset/v_offset`, never the camera fit).
- `tools/shot_sweep.gd` plays 12 bot games and prints shots per game: run it before and after any physics change.
- Look: pop bumpers are skirt + lit body (emission on hit) + steel ring (drops on hit) + domed cap with the cup printed on top. `Stage.wall` has a rounded bead on top and round ends; `Stage.soft(poly, r)` rounds a polygon's corners: use it for every new prism. Slings are a rubber ring round three posts under a rounded plastic. Inserts have an additive glow quad when lit; balls have a soft contact shadow.

## Real ramps and the follow camera (Guillaume chose this, 2026-12-09)
- Layers: every `Seg`, `Circle` and `Sensor` has a `layer` (0 playfield, n = ramp n-1's surface, -1 all layers). The ball carries `layer`, `z`, `ramp_i`, `ramp_d`. Collisions, sensors, flippers and ball-ball contact only happen within a layer.
- `Table.Ramp`: a smoothed centre line (x, y, height) with its walls on its own layer, wide at the mouth (`mouth_half`) and narrowing at the end. Crossing the mouth sensor upward puts the ball on the ramp; `Sim._on_ramp` sets its height and pulls it back by `RAMP_GV x slope`, so weak shots roll back out (`ramp_fail`). At the far end the exit guides hand it to the playfield along the end tangent (`ramp`). `wire = true` draws a wireform instead of plastic.
- Zinc's ramp sets the ball down inside the right inlane, past its posts (the inlane top is narrower than a ball between the posts; never end a ramp above it).
- `tools/ramp_try.gd` fires balls into the mouth at several speeds: today a ramp needs ~320 cm/s (sim units) to make it.
- Camera (game.gd): three framings, low (close, width at the flippers), high (slid up to show the arch), full (whole table). `_follow` blends them on the highest ball; multiball and the title use full. Following is off when the close look isn't >12% closer than the full one (true for the current 106 cm table), so it only kicks in for longer tables.

## Longer table: two ramps and an upper flipper (2026-12-09)
- The table is 128 cm long (everything above the slings moved up 22 cm). New: the centre wireform `WIRE_PATH` (ramp id 1, layer 2, `wire = true`) from a mouth in the middle, over the board and the cups, crossing above the counter ramp (keep at least 3.5 cm of height between crossing ramps), down the left side into the left inlane; and an upper flipper `FLIP_U` on the right (flippers[2], worked by the right button, `Flipper.len`).
- Under the upper flipper a closed block (`UBLOCK`) reaches down to the right outlane, and the orbit guide starts at y 46: long open side chutes feed the outlanes (the bot's games halved before these).
- Rules: a ramp event carries the ramp id; le zinc pays double. Both ramps score jackpots in Happy Hour.
- Scrolling play view (Guillaume, 2026-12-09: "use the full width of the screen for the board, and move the viewport up and down to follow the ball"): low and high are a steeper look (`PLAY_PITCH` 76°) than the whole-table view, fitted to the width, so the board is taller than the screen. Low has the table's foot on the screen bottom, high the arch on top; `_follow` slides between them on the highest ball, from `_follow_y0` (a little under what the low view reaches) over the slide's length. Multiball and the title use the whole table.

## Bottom of the board, lights (2026-12-09)
- Wall grip (`sim.gd`) only applies on a real knock (`-vn > 25`): applied every substep it stalled balls rolling down the inlane guides ("rolling is very slow at the bottom").
- `Table.CORNER`: solid corners (now angular: vertical along the outer wall, a sharp corner, a straight guide to the drain) from the foot of each outer wall, under the flippers, to the drain (Guillaume's sketch: show where the ball comes back up and how it's routed to the middle). Drawn in `Stage._apron`.
- Bottom fill (Guillaume: "recover the space at the bottom"): `_fit_camera` searches the pitch so that, fitted to the width, the table's foot sits on the screen bottom (above `_safe_bottom()`, the gesture bar) and the arch on the top. No cream strip below the table.
- No playfield light effects (Guillaume, 2026-12-09: "remove the light effects"): the light shows, flasher domes, sparks, GI dips and glow added in PR 422 were taken out. Inserts follow the rules only; bumpers still light on a hit. Ask before adding light effects back.
- No apron panel or instruction cards (Guillaume: "remove the bottom off-white panel"): the table ends at the corner guides and the drain slot; the camera's bottom edge is table y -1.

## Menu (Guillaume, 2026-12-09: "a menu to choose the board, set options, check the build number and force update")
- Reached from the title card and the pause card (`MENU`); `BACK` (or Esc) returns to where it came from. Built in `Hud.show_menu`, driven by `Game._show_menu` / `_set_option`.
- Board: `Boards.menu()` lists the tables (Le Zinc + the generated boards, see below). Picking another one saves it and reloads the scene on it. Top scores are kept per board (`high` for Le Zinc, `high_<id>` for the others).
- Options, saved in `zinc.json`: `volume` (0..1, master bus; replaces the old `sound` on/off, an old `sound: false` loads as volume 0), `buzz` (phones only; `ZINC_PHONE=1` shows it on desktop for screenshots), `left` (plunger on the left half, gauge drawn on the left), `shake` (the camera jolt). Never add a ball speed or difficulty option: the pace is part of the game.
- Build: `application/config/version` as CI stamps it ("b132 pr423 abc1234" shows "Build 132 · PR 423 · abc1234"); "Dev build" when not stamped.
- Check for updates (`Game.update_tap`, not in store builds; Guillaume, 2026-12-09: "replace force update with check update"): CHECK FOR UPDATES fetches `update.json` like `boot.gd` (preview, then main) and only reports (up to date, offline, or "build n is available"). Only then the button becomes UPDATE TO BUILD n (`install_update`): a pack for the same shell restarts (`OS.set_restart_on_exit` + quit) and the launch check installs it; a new shell opens the APK download; web reloads. It doesn't touch `boot.gd`, so it doesn't change the shell.
- Angular lower guides (Guillaume, 2026-12-09: "make these elements angular so they slow down the ball"): the inlane turns onto the flipper guide at a sharp corner again (the ball drops from ~38 to ~19 cm/s there, reaching the flipper in ~0.8 s; the grip-only-on-knocks fix keeps it from the old 1.5 s crawl). Don't round them again. `tools/roll_probe.gd` prints ball speed from rest on the lower table; `tools/stall_probe.gd -- x0 x1 y0 y1` finds where balls settle.
- Upper flipper `FLIP_U` hangs almost vertical against the right wall (x 46.4, rest -75°, up -10°: each `Flipper` has its own `rest`/`up`), Ski Jump style (Guillaume: "flipper almost vertical, on the far right"). A slim block (`Table.UBODY`) fills the gap between it and the wall; the space under it is open.
- Board map: `tools/board_map.gd` + `tools/board_map.py` render the whole table with numbered callouts (names as in the code) to `board-map.png`; a copy lives in project files `zinc/board-map.png`. Update `ELEMENTS` and re-render whenever the layout changes, so Guillaume and agents share the same names.
- Kickback (left outlane): straight up at `KICKBACK_V` (0, 320), riding the orbit round the top back into play; the old (42, 175) kick died in the orbit lane and fell back down the outlane every time. `tools/kick_probe.gd` and a sim_test check cover it.

## Generated boards (Guillaume, 2026-12-09: "use this to generate new boards", his Claude Doc "Pinball board generation theory", https://claude.ai/artifact/TZ5p1XhNLyr1tADDEUeicy)
- A board is plain JSON (`boards/<id>.json`, format at the top of `scripts/board.gd`), packed into `scripts/boards.gd` by `python3 tools/boards_pack.py` (the export doesn't ship .json files; never edit `GENERATED` by hand). `Table.new(spec)` / `Sim.new(seed, spec)` build it; `{}` is Le Zinc, whose own `table.gd` code is untouched.
- The lower third (flippers, slings, inlanes, angular corner guides, shooter lane, arch) is Le Zinc's on every board (`Board._lower`), as the doc asks. Generated boards have no upper flipper (flippers[2] is parked off the table).
- `scripts/board_gen.gd` follows the doc: `measure` rolls a ball in from the inlane and flips at every substep (2.08 ms of real time apart), recording each path (the roll speed comes out at ~20 D/s like the doc); `candidate` places the archetype's elements on those paths, clear of each other and of the other shots' paths (G1/G11), ramps Le Zinc style with wide turns over the top and crossing rides at least 3.5 cm apart; `sweep` plays every flip on the built board and records each shot's window (real ms), tier and whether the ball comes back under control (flow); `metrics` scores the doc's measurable metrics into the fitness F; `rest_points` (G2), `launch_rate` (G4) and `scoop_eject` (95% to a flipper) gate the finalists.
- Measured, not assumed: the aim is jagged (a few ms of flip timing jumps the ball between directions), so windows count every flip time that makes the shot, not only the longest run.
- Guillaume's Le Zinc feedback applies here: no ramp mouth right in front of the flippers (|x - 24| >= 7), and an easy ramp (window >= 30 ms) sinks a board's fitness ("so wide I never miss it").
- Rules on a generated board: Le Zinc's, with the orbits and standups standing in for the spinner and missing drop targets in the orders, and three ramps/orbits lighting the lock when there are no drop targets.
- Generate: `godot --headless --path . --script tools/board_gen.gd -- <flow|stop_and_go|classic> <first seed> <candidates> "<Name>"` (~3 min for 25 candidates), then `python3 tools/boards_pack.py`. Plan view with every measured flip: `python3 tools/board_plan.py /tmp/gen/<id>_dump.json out.png [shot to trace]`. In-game: `ZINC_BOARD=<id>` with `tools/shots.gd`. `tests/board_test.gd` re-checks the gates and has the bot play each board.
- Not done yet from the doc: the Markov chain (ball time, risk, dominance, skill gradient), G7/G8/G9/G12, the mutation search, generated rules and values. The `digital` key is reserved for digital-only elements (Guillaume: things that fly off, explosions, secret doors).
