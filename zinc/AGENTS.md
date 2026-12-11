# Notes for coding agents

Zinc is Guillaume's 3D café pinball for phones, started 2026-12-08 from his brief: "3d pinball mobile
game. Take inspiration from real life cafe pinball machines. Adopt the same clean esthetics as the
other games." Godot 4.7, portrait (720 x 1440 base, `expand`). Original theme and layout: a French café
(awning, espresso cups, bar counter, till, croissants); only the genre and the parts of a real table
(flippers, slings, pop bumpers, ramp, saucer, drop targets, kickback, tilt, match) are borrowed.

## Design principle: use the board's digital nature (Guillaume, 2026-12-09)

"We can get creative and take advantage of the digital nature of the board: you can have objects fly
off, explosions, secret doors..." This holds for Le Zinc and every future board. A real table is
bound by what a machine can build; ours is not, so every board should have moments no real cabinet
could do. Look at video pinball like Ultra Pinball 3D for the spirit of it, but invent our own: never
copy a table's toys, modes or look.

- Physical, not lights. Guillaume removed the playfield light shows: the magic is in things that
  move, break, open, fly or transform, and the ball must feel it (they are solids in `sim.gd`, not
  decoration).
- Ideas to draw from: toys that fly off the table when hit enough (and come back); explosions that
  clear or reshape a lane; secret doors or trapdoors that open into a hidden lane or a lower level;
  walls that rise or sink; targets that walk, roll or hide; ramps that build or break; a part of the
  board that rotates; a mini playfield that appears; the ball changing size or splitting.
- Earn it, then pay it off: a transformation is a reward for a shot pattern (see "Shot patterns"),
  announced on the display, readable at a glance, and short enough not to stall play.
- Keep the rules fair: a change never traps a ball, never blocks both flippers' main shots, and
  resets at the end of the ball or the mode. Run the stuck-ball and bot tests with the board in every
  state it can take.
- Stay in theme: on Le Zinc that means café things (the till spitting coins, the espresso machine
  steaming open a passage, croissants flying off the counter).

### First digital tricks on Le Zinc (2026-12-09)
- La caisse bursts on every third visit in a ball (`Sim.CAISSE_BURST_EVERY`): coins fly out of the till and off the table (`Stage._burst`, `_fly`).
- It opens the secret door for `DOOR_TIME`: the espresso machine sinks into the table (its `espresso` segs go inactive) over a trapdoor (`Table.DOOR_ZONE`). A ball over it drops through (state `door`), then comes out on le zinc's descent near `DOOR_OUT`, on the wire's layer. Any ball in the zone is taken while open, so none can be inside the machine when it rises.
- The kickback is a small plunger in a slot in the left outlane (`Stage._kicker`): red tip while lit, grey when spent, it strokes up the lane when it fires (`Sim.kick_flash`).
- `tools/fx_frames.gd` grabs frames of these for GIFs.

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
- Shot patterns (Guillaume, 2026-12-09: "a ramp should be easy to reach from either 1, 2 or 3"): le comptoir from 2 and 3, le zinc from 1. Le zinc first got a 10 cm centre mouth, which Guillaume found far too easy ("I never miss it ... maybe no ramp right in front of the flippers"): its mouth is now a ball wide again, off the centre to the right, low (y 47, about a third of the way up: "isn't it too high"), steep at the start; about 2 of 32 shots from 1 make it. Keep ramps a real shot, never a funnel. `tools/shot_map.gd` (+ `shot_map.py` for the picture) fires 32 shots per flipper and tallies what each reaches first; run it headless after any layout change near the flippers' lines. What it taught: on this table the playfield incline costs as much speed as a ramp's height, so a ramp's length up the table matters as much as its peak (le zinc turns left at y~98, peak 7.6 cm); and a wall the ball rams at an angle eats most of its speed, so mouths are wide (zinc 10 cm, `taper` 16) and face the shot. Le comptoir's mouth is open on the right below `RAMP_RIGHT_POST` for 3's shot. 1's strong right-side shots (60-66 degrees) end on the croissants/upper-flipper housing; la caisse from 1 would need that corner moved.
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
- Board picker (Guillaume, 2026-12-10: "choose boards while seeing them"): the menu shows the board played (tap: CHANGE) and the title has a BOARD button; both open `Hud.show_boards`, a panel low on the screen (over the lower third every board shares) with the board's name, what it holds, its best score and dots, ‹ › arrows (or a swipe across the table, or the arrow keys). Each step rebuilds the real table in place (`Game._load_board`: new Sim + Stage, no scene reload) and the demo bot plays it, so the board is seen live in 3D. Only PLAY THIS BOARD saves it (and starts a game); BACK puts the board played back. From the pause card the picker ends the game. Top scores are kept per board (`high` for Le Zinc, `high_<id>` for the others). `tools/picker_shots.gd` screenshots the picker on every board.
- Options, saved in `zinc.json`: `volume` (0..1, master bus; replaces the old `sound` on/off, an old `sound: false` loads as volume 0), `buzz` (phones only; `ZINC_PHONE=1` shows it on desktop for screenshots), `left` (plunger on the left half, gauge drawn on the left), `shake` (the camera jolt). Never add a ball speed or difficulty option: the pace is part of the game.
- Build: `application/config/version` as CI stamps it ("b132 pr423 abc1234" shows "Build 132 · PR 423 · abc1234"); "Dev build" when not stamped.
- Check for updates (`Game.update_tap`, not in store builds; Guillaume, 2026-12-09: "replace force update with check update"): CHECK FOR UPDATES fetches `update.json` like `boot.gd` (preview, then main) and only reports (up to date, offline, or "build n is available"). Only then the button becomes UPDATE TO BUILD n (`install_update`): a pack for the same shell restarts (`OS.set_restart_on_exit` + quit) and the launch check installs it; a new shell opens the APK download; web reloads. It doesn't touch `boot.gd`, so it doesn't change the shell.
- Angular lower guides (Guillaume, 2026-12-09: "make these elements angular so they slow down the ball"): the inlane turns onto the flipper guide at a sharp corner again (the ball drops from ~38 to ~19 cm/s there, reaching the flipper in ~0.8 s; the grip-only-on-knocks fix keeps it from the old 1.5 s crawl). Don't round them again. `tools/roll_probe.gd` prints ball speed from rest on the lower table; `tools/stall_probe.gd -- x0 x1 y0 y1` finds where balls settle.
- Upper flipper `FLIP_U` hangs almost vertical against the right wall (x 46.4, rest -75°, up -10°: each `Flipper` has its own `rest`/`up`), Ski Jump style (Guillaume: "flipper almost vertical, on the far right"). A slim block (`Table.UBODY`) fills the gap between it and the wall; the space under it is open.
- Board map: `tools/board_map.gd` + `tools/board_map.py` render the whole table with numbered callouts (names as in the code) to `board-map.png`; a copy lives in project files `zinc/board-map.png`. Update `ELEMENTS` and re-render whenever the layout changes, so Guillaume and agents share the same names.
- Kickback (left outlane): straight up at `KICKBACK_V` (0, 320), riding the orbit round the top back into play; the old (42, 175) kick died in the orbit lane and fell back down the outlane every time. `tools/kick_probe.gd` and a sim_test check cover it.
- Ramp exits keep half the ball's speed (`Sim.RAMP_EXIT_KEEP` 0.5, was 0.9): ramp returns reached the inlanes at ~1.4 m/s (Guillaume: "5 to 9 is still too fast"). Gravity along the table is ~97 cm/s² real time, close to a real 6.5° table (111). `tools/inlane_speed.gd` measures inlane speeds in bot games.
- `CORNER` (11) is a channel about one ball wide under the inlane guide and the flipper. Keep ~4.5 cm from the flipper pivot to the channel line, or balls wedge under the pivot.

## Generated boards (Guillaume, 2026-12-09: "use this to generate new boards", his Claude Doc "Pinball board generation theory", https://claude.ai/artifact/TZ5p1XhNLyr1tADDEUeicy)
- A board is plain JSON (`boards/<id>.json`, format at the top of `scripts/board.gd`), packed into `scripts/boards.gd` by `python3 tools/boards_pack.py` (the export doesn't ship .json files; never edit `GENERATED` by hand). `Table.new(spec)` / `Sim.new(seed, spec)` build it; `{}` is Le Zinc, whose own `table.gd` code is untouched.
- The lower third (flippers, slings, inlanes, angular corner guides, shooter lane, arch) is Le Zinc's on every board (`Board._lower`), as the doc asks. Generated boards have no upper flipper (flippers[2] is parked off the table).
- `scripts/board_gen.gd` follows the doc: `measure` rolls a ball in from the inlane and flips at every substep (2.08 ms of real time apart), recording each path (the roll speed comes out at ~20 D/s like the doc); `candidate` places the archetype's elements on those paths, clear of each other and of the other shots' paths (G1/G11), ramps Le Zinc style with wide turns over the top and crossing rides at least 3.5 cm apart; `sweep` plays every flip on the built board and records each shot's window (real ms), tier and whether the ball comes back under control (flow); `metrics` scores the doc's measurable metrics into the fitness F; `rest_points` (G2), `launch_rate` (G4) and `scoop_eject` (95% to a flipper) gate the finalists, and three bot games must end with balls lasting over 15 s (G9, and a drop bank once trapped a ball for 20 minutes).
- Measured, not assumed: the aim is jagged (a few ms of flip timing jumps the ball between directions), so windows count every flip time that makes the shot, not only the longest run.
- Guillaume's Le Zinc feedback applies here: no ramp mouth right in front of the flippers (|x - 24| >= 7), and an easy ramp (window >= 30 ms) sinks a board's fitness ("so wide I never miss it").
- Rules on a generated board: Le Zinc's, with the orbits and standups standing in for the spinner and missing drop targets in the orders, and three ramps/orbits lighting the lock when there are no drop targets.
- Generate: `godot --headless --path . --script tools/board_gen.gd -- <flow|stop_and_go|classic> <first seed> <candidates> "<Name>"` (~3 min for 25 candidates), then `python3 tools/boards_pack.py`. Plan view with every measured flip: `python3 tools/board_plan.py /tmp/gen/<id>_dump.json out.png [shot to trace]`. In-game: `ZINC_BOARD=<id>` with `tools/shots.gd`. `tests/board_test.gd` re-checks the gates and has the bot play each board.
- Markov chain (`BoardGen.markov`): states L (launch), C_L/C_R (control on a flipper), W (wild), sinks X_out (outlanes) and X_ctr (centre). The player aims at the middle of a shot's longest run with a normal timing error (SIGMA: novice 30, intermediate 15, expert 7 ms); after the shot the survival bot plays on until control (an inlane, or a slow ball on a flipper), a drain, or 3 s of wild. Ball time is row 0 of (I-Q)^-1 * tau. Calibrated on Le Zinc (`tools/board_score.gd zinc`: F 0.40, 27 s a ball, 74% outlane drains), so ball time wants 30-60 s. Known limit: the skill gradient comes out ~1 on every board, because skill only enters through aimed shots and the skeleton's drains dominate; drain mix and chaos are also set by the shared lower third, so they barely separate boards.
- `tools/board_score.gd <id|zinc>` scores a packed board with the full metrics.
- Digital elements (`digital` key): a newspaper kiosk (`kind: kiosk`) stands on the table over a secret door, like Le Zinc's espresso machine: la caisse's burst sinks it (segs of kind "espresso", `Table.has_door/door_zone/door_out/door_ramp`), and a ball dropping through comes out on that ramp. Placed 7 cm clear of every ramp path seen from above. Boards without one say CAISSE PLEINE on the burst. On generated boards, drop targets and standups throw a copy of themselves off the table when hit (`Stage._targets_fly`). `ZINC_SHOT_DOOR=<frame>` in `tools/shots.gd` opens the door for a screenshot.
- Boards from real-table patterns (Guillaume, 2026-12-10: "not sure it is a good way to generate boards... take inspiration from existing boards"): `tools/board_patterns.gd` lays boards out by hand from proven layouts (the 90s fan of orbit/ramp/centre/ramp/orbit, the 70s-80s side drop bank, loop and stack), every mouth aimed at the opposite flipper (cross shots). The simulator only fine-tunes (`tune`: turns ramp mouths a few degrees, moves the saucer, aiming at ~14 ms windows, hard but makeable) and checks (`check`: windows, gates, bot games): `godot --headless --path . --script tools/board_patterns.gd -- /tmp/pat tune [ids]`, then copy `/tmp/pat/<id>.json` to `boards/` and pack. They list first in the menu (`pattern` key). Never copy a specific commercial table; borrow patterns only.
- Crates (`digital` kind `crates`): a diamond stack of wine crates walls in the saucer (segs of kind "crate"). Trigger shots (`trigger`, "+"-joined kinds: ramp, orbit, standup, drop, bank; `goal` of them, progress kept across balls) blow it up: the crates fly off the table in smoke (`Stage._crates_watch`) and the saucer becomes the cellar (LA CAVE, `SCORES.cellar`); it stacks up again 2.5 s after the cellar is collected (never over a ball) and at each new ball. `ZINC_SHOT_BLAST=<frame>` in `tools/shots.gd` blows them for a screenshot; `tests/board_test.gd` also plays each crated board with the crates gone. `Sim.drops`/`standups` are sized from the table's targets (a bank can hold 4).
- Le Grand Café (Guillaume, 2026-12-10: "more intricate designs, multi stage boards, toggles everywhere"; then, with a photo of a 90s table: "when hitting one or two I want to be able to shoot multiple targets: the ramp, a loop that goes behind the ramp, a short loop to the bumper", "the upper part has its own flipper and shot lines"). A fan of seven shot lines from the flippers, each with a painted arrow (`arrows`): left orbit, the loop up behind the left ramp (`loops`, kind "loop"), the left ramp, the loop's way back, the lane to the cups (kind "cuplane"), the right ramp, the right orbit, plus the cellar saucer. Stages (`stages`, `walls` with `stage: [lo, hi]`, `Sim.stage`, `_apply_stage`): morning, crates fill the right ramp's mouth; noon, both ramps; evening, the bar panel sinks, the upper flipper (`upper`, `flippers[2]`, on the left button) rises with its own fan (top lanes, cups; `tools/upper_fan.gd`), and the crates round the cellar blow up; two cellar shots pay TOURNÉE GÉNÉRALE and the day restarts. Flaps (`toggles`): two segs per flap, one active, swapped by events (`on`), never while a ball is in the sweep. A part that comes back waits while a ball is near it or inside its closed outline (a ball in the cellar once got walled in and looped the saucer 800 times). `board_test` checks rest points in every stage with the flaps both ways, and plays the last stage too. `ZINC_SHOT_STAGES="440:2,520:3"` in `tools/shots.gd` moves stages for screenshots; ``tools/board_stages_plan.py out.png` (after `tools/board_patterns.gd -- /tmp/pat none le_grand_cafe` ) draws the three stages with flaps, arrows and the upper flipper.
- Le Boulevard (Guillaume, 2026-12-10, after his 90s table photo: an original board that follows a dense 90s shot structure, not a copy of any machine). Two wireforms whose mouths sit left and right of a centre scoop lane and cross over the upper playfield to the opposite inlanes, both orbits, a lane past the scoop into the cup nest top right (`cuplane`), a target pair on each side wall, a 3-drop bank fed by an upper-left flipper. Morning: crates over the right ramp mouth and the scoop lane, blown up by ramp + orbit + drop hits; evening: the scoop is open. `scoop.fixed` keeps `tune()` from moving the saucer. `tools/board_stages_plan.py out.png le_boulevard` draws it; `tools/upper_fan.gd` measures the upper flipper's fan. Generated and pattern boards can have more than three standups: colours cycle.
- La Mezzanine (Guillaume, 2026-12-10: "now with that knowledge can you design an original intricate design?"): two levels, after the expired two-level playfield patent US 4,606,545. `spec.deck` is a raised floor on its own layer (`Table.DECK`, z `deck_z`): its rails, bottles (`bottle` segs, all three = CHAMPAGNE), balcony lane (`deckloop` sensor) and flippers (`Sim.flippers[3...]`, `Flipper.layer`, worked by their side's button) collide only with balls on that layer; the playfield under it is a solid block (`deckside` segs). A ramp with `to_deck` ends on it; a ball leaving its outline through the open edge between its flippers goes down the stairs (`drain: "scoop"`: held in the scoop, then kicked out). Keep the floor under each deck flipper sloped to that gap (a ball once slipped under a raised deck flipper and sat there). `arch_gate` is a one-way gate across the arch (clockwise passes, the launch and right orbit are turned into the pop column), so the left orbit has no gate of its own (`gate: false`): a gate there with the mezzanine beside it made a V that held balls. `BoardGen.deck_rest_points` checks G2 on the deck; `ZINC_SHOT_DECK=<frame>` in `tools/shots.gd` puts the ball on it. Ramps and orbits take a painted `name`.
- Not done yet from the doc: G7/G8/G12, the mutation search, generated rules and values. The classic archetype (6 mid elements) rarely places and tops out at F ~0.7 (no easy shot, short balls).
- L'Escalier (Guillaume, 2026-12-10: the board he designed with Claude on the design canvas https://claude.ai/artifact/Vz3NiCLxpKEtn8nCYhegAc, then "build the board"). `tools/escalier_board.py` writes `boards/l_escalier.json` from the canvas geometry (same cm coordinates; the canvas only squeezes the drawing), `pattern: "design"` lists it first. Four ramps (2 L'Escalier: loop over the back and an S down over its own climb; 4 Le Kiosque: arcs inside 2's loop and rides onto 2, drawn only up to there, `draw_to`; 5: a small raised ramp from P over the middle into 3's mouth, no roof and short lips so shots roll on under it; 6 Le Zinc: small loop, one wire arch down over its own climb), floor lanes 3 and 7 as `rails` with `orbit` sensors, two bumpers under three top lanes, P (`upper`, left button) hanging down, a square top right corner (`corner`, `Table.rim/shape`), no arch deflectors. New spec keys: `rails`, `posts`, `sensors`, `paint`, `corner`, `deflectors`, and per ramp `plastic_to`, `draw_to`, `mouth_layers`, `mouth_back`/`mouth_front`, `roof`. A ramp's side walls only hit a ball within `Sim.RAMP_WALL_NEAR` of it along the ramp (`Seg.along`), so a ramp can cross over itself; the ramp mouth sensor fires along the mouth's direction, not only up the table. Ramps loop close to the cabinet: keep the cabinet walls on layer 0 (on every layer they pinched ramp 2's loop top and held the ball). Shot map on a board: `ZINC_BOARD=<id> godot --headless --path . --script tools/shot_map.gd -- out`.

## The board model (Guillaume, 2026-12-10: "build some way to describe a board model that forces the game to build proper playable boards")
- After L'Escalier ("the ramps are cramped, angular"), boards are no longer drawn by hand: a board is a description (`boards/src/<id>.yaml`: bottom lanes, orbits, upper flipper and its feed, ramps by mouth + feeding flipper + via points + exit, pops, bank, scoop, flaps, digital tricks) that `tools/model/zmodel.py` compiles into the usual spec (`boards/<id>.json`, then `python3 tools/boards_pack.py`). Via points are corners of a control polygon: every corner becomes the largest circular arc that fits, and a corner that can't take the minimum radius is refused. Cells like "c12" work too (columns a-h of 6 cm, rows 1-16 of 8 cm).
- Static rules, all refused with the reason (never silently fixed): lanes >= ball + 1 cm (3.7); flipper tips 3.0-4.0 apart; sling body/face/angle; ramp turns >= 9 cm (plastic) / 7 cm (wire); climb <= 16%, drop <= 45%; ramps stay inside the cabinet; a ramp mouth faces its flipper (within 25 deg) and isn't in front of the flippers (|x - 24| >= 7); a ramp over floor parts is >= 4.2 cm above them; crossing tracks are >= 4 cm apart in height; a track rides over another for more than 12 cm only if the description says `over:`; pops >= 3.7 cm apart; no gap between two floor parts narrower than a ball unless they touch; flaps are checked in both positions.
- Dynamic checks: `godot --headless --path . --script tools/model/check.gd -- <id|zinc|spec.json> [fast] [L|R|U]` (rest points, launches, scoop eject, where 32 flips per flipper go first, bot games). Plan with the rules: `python3 tools/model/plan.py boards/src/<id>.yaml out.png`. Progress video: `tools/model/video.gd` (header).
- The model's bottom (`spec.lower`): 4 cm inlanes/outlanes, slings derived from the island between them (`Table.sep_top/guide_a/guide_b/sling_*/corner/drain_x`, Le Zinc's constants by default).
- Ramp mouths always get `mouth_layers: "own"`: with walls on every layer, another ramp passing over a mouth hit them (Le Toit failed at every speed under Le Belvédère's mouth).
- Le Belvédère (`boards/src/le_belvedere.yaml`), the first described board: orbits Le Tour and La Rue (no gate: the flap is its gate), Le Balcon (wire, from R, U-turn back to the left inlane over Le Tour), Le Toit (wire, from L, U-turn at the top right back to the right inlane over La Rue), an upper flipper inside Le Toit's loop shooting Le Belvédère (a short wire into the pops), a flap at the top of La Rue that every Le Toit ride swings (closed, the orbit feeds the upper flipper), a drop bank, the scoop walled in by crates (ramps + orbits blow them).
- Real proportions (Guillaume, 2026-12-11, after rejecting Le Belvédère: "the layout looks nothing like a real pinball"; he chose 107 cm): a board's `length` sets `Table.L` and `Table.ARC_C` (static vars, set by every `Table.new`); Le Zinc and the older boards stay 128. In a description: `table: {length: 107}`.
- Shots first: `tools/model/sketch.py <sketch.yaml> out.png [photo]` draws a skeleton's shots as smooth curves with height profiles and checks ramp crossings before anything is built (sketches in project files `zinc/model/le-nouveau/`). Then the board is described for zmodel as usual.
- `upper` can be a list: the first is `spec.upper` (flippers[2]), the rest go in `spec.flippers` (more playfield flippers, `Sim.flippers` after the deck's, worked by their side's button).
- Le Passage (`boards/src/le_passage.yaml`, 48 x 107): the first board on real proportions, an original skeleton with the structure of a modern widebody (Guillaume's reference photo; no part or look copied). Wide orbits Le Tour / La Rue; seven shots fan out from the flippers with their entrances about 55-65 cm up; Le Comptoir (from the right flipper) climbs the left and comes back down the right wall over La Rue; La Terrasse (from the left flipper) passes 4+ cm over Le Comptoir's climb and comes down the left wall over Le Tour; an upper right flipper under the orbit wire; a lane up to the top zone with a small flipper, two standups, three pops under three top lanes.
