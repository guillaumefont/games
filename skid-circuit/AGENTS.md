# Notes for coding agents

Skidit (folder `skid-circuit`, named Skidit by Guillaume on 2026-12-05) is the **top-down** racer of Guillaume's racing-style experiments (started 2026-12-04). On
2026-12-05 Guillaume said "make it a real game" and chose to port it to **Godot 4.7** (web + Android like his
other games); the web prototype in `web/` stays as the reference feel. Then: "Make it challenging. Realistic
physics, drafting, road dirt".

- Standing rule: **great game feel and very simple controls**. Steering only (auto throttle): keys, gamepad, or
  on touch an on-screen steering wheel turned with a finger, springing back on release (Guillaume found the slide's sensitivity strange, 2026-12-05; invert option kept). Don't add buttons.
- `scripts/sim.gd` holds every rule and number (`TUNING`) and must stay node-free for the headless tests.
- `tests/sim_test.gd` checks track geometry, bridges, the handling basics, drafting and dirt. The
  controllability checks are in `tests/drift_test.gd` (a keyboard drifter and a thumb on the touch wheel on
  every circuit): keep them passing when tuning the handling or tracks.
- Track rules (checked): tightest radius over 9 m, separate stretches further apart than the walls need.
- **Smooth bends** (Guillaume, 2026-12-18: "no break in the smoothness of the curves ... the curve can tighten or loosen, but not break"): control points go through a periodic cubic spline, then `Sim._smooth_bends` blurs the curvature (`SMOOTH_BENDS` m) and rebuilds the road, so every bend winds in and out. Draw tracks with points as before; the road moves up to ~3 m from them.
- **Hairpins, long linked bends** (Guillaume, 2026-12-18: "I want tighter bends and hairpins"; 2026-12-19 after playing PR 558's version: "too many small curves, that you can't really drift around ... long curves, hairpins, continuous curves, not small sections"): the five shared drift tracks are a walk of straights and arcs in `tools/tracks/draw.py` (`--apply` writes the points into `tracks.gd`): a few long arcs (R40-80) linked straight into each other and one or two 18 m hairpins (~14-17 m after the blur), no short kinks or pockets. A drift keeps its speed, so a hairpin at the end of a plain straight can't be made by anyone: each hairpin is fed by a long bend winding tighter into it, and full lock is a real brake (`lock_brake`, `lock_from` in `Sim.TUNING`, also in the rivals' plan model). Rivals brake at full lock when too fast for a hairpin (`Drift.hairpin_ahead`). `tools/probe/track_feel.gd` prints thumb / clumsy thumb / rival results per circuit to compare layouts. Dirt-only and ice tracks are unchanged.
- **Circuits that cross over themselves** (Guillaume, 2026-12-23: "I would like ... the tracks to come over one another, for the tracks, it's going to be a bridge. For the dirt, it's going to be a jump. For the ice, don't know yet"): Harbour Hook, Pine Ring, Mesa Bends and the dirt-only Quarry Sweep are figures of eight in `draw.py`. `Sim.build_track` finds each crossing itself (`_find_bridges`): the pass further round the lap goes over (the same one in reverse), the walls close in there, and the road rises (`Track.hgt`, `BRIDGE_*`): a rounded bridge on tarmac, a kicker, tabletop and landing on dirt (`JUMP_*`), with a deck across so a slow car can't fall short. Where the climb stops faster than gravity the car flies (`Car.air`, `z`, `vz`): the path is straight, the wheel only turns the nose. Rivals plan for that (`Drift._plan`). To draw one: a straight of 130 m or more over a straight, both marked `True`, 100 m or more from the line. **Keep back-to-back opposite bends (R50-60, 15-28 m apart) in the second loop**: the crossing straights use up the lap and a first draft lost most of the rivals' linked drifts.
  `View3D` lays a second picture of the road (`DECK_LAYER`) on the raised part and makes the deck see-through while your car is under it. `tools/probe/crossing.gd` takes pictures, `tools/probe/jumps.gd` measures flights.
- **Ice tunnels** (Guillaume, 2026-12-23: "no crossroad", the road "dips below", see-through ice, "Make it very slippery. Just for the section that is transparent, translucent"): Glacier Run and Polar Ring cross themselves by a tunnel (`Sim._dip_road`, `Track.dips`). The road above stays level; the one below (the start straight's side) dips `DIP_H` m (`Track.hgt` < 0) under a roof of clear ice. The road above runs across that roof: `Track.glass`, where grip is `GLASS` (0.4) of the ice around it. The tunnel's own floor has normal ice grip. The rivals plan with it (`Drift._plan`). To draw one, the road below needs 65 m of dead straight either side of the crossing. `View3D._build_tunnel` cuts the ground sheet open along that straight, lays the floor with the ground's own picture, and draws the roof always see-through, more so while you are under it; at night `LampPools` lights it blue from inside. On ice, bends over ~R80 score badly: the rivals can't hold a slide round them. Frozen Lake is unchanged.
- Saves in `user://save.cfg` (`scripts/save.gd`).
- `scripts/boot.gd` is the shared self-update (settings section `[skid_circuit]`, stamped by CI). Packs cannot change the launcher icon: the icons are part of the CI "shell" hash, so an icon change makes installed apps offer the new APK. `Game.check_update` (falls back to main, like boot, once a PR preview is gone)
  looks again from the menu, whose version line offers "Update to build N" (as in the other games).
- CI: `skid-circuit-test.yml` (Node prototype test + Godot tests); `skid-circuit-build.yml` exports Web +
  Android, publishes `web/` under `prototype/`, and comments the preview links on PRs.
- **Portrait first** (Guillaume, 2026-12-05, "very important"): the Android build is locked to portrait and the
  HUD lays itself out for a tall screen (`Hud._layout`); landscape still works on desktop. Base size 720x720 with
  `expand`, so the UI keeps its scale either way; check both shapes when touching the HUD or camera.
- **Steering lab** (`web/lab.html` + `web/lab.js`, 2026-12-05): Guillaume found the Godot handling uncontrollable
  and asked for several steering inputs and turning models to compare on his phone. The lab switches them live
  (published at `.../skid-circuit/pr/N/prototype/lab.html`). Bot tests did not predict his feel twice: let
  him choose in the lab, then carry the winning combination into `scripts/sim.gd` / `game.gd`.
- **Cars are 3D models rendered to 2D** (Guillaume, 2026-12-06: "Build them as very detailed 3d model, then
  project as a 2d image" and "Keep the 3d files in the repo so we can iterate on it"). Models are built by
  `tools/cars/build_cars.py` (Blender as a Python module: `pip install bpy`), saved to `cars/src/<id>.blend`,
  and rendered from above to `cars/<id>.png` + `cars/<id>_mask.png` (paint mask, tinted in the game by
  `shaders/car_paint.gdshader`). Change a car: edit the script (or the .blend), re-run it, commit the PNGs.
  `cars/logo.png` is the car-only logo render.
- **Car fronts** (Guillaume, 2026-12-08: "most of the cars look ugly at the front in the garage"). From above a
  real nose shows a darker sloped bumper face with intakes, lamps set into the body corners, and bonnet shut
  lines. `draw_cars.py` builds these from each car's outline: `nose_run` (the outline's front arc), `band`
  (a strip following it), `front_face`, `intake`, `lamp`, `shut_line`. Use them for any new car; no round
  white discs or loose white sticks for headlights (they read as cartoon eyes or scratches).
- **Car classes** (Guillaume, 2026-12-07, a trial): car types have their own feel, races don't mix them, and
  each class has its own kind of track. `Sim.CLASSES` holds each class's tuning (applied per car over the
  level's, in `make_race`), `Sim.CLASS_MODELS` which garage models belong to it. Only "rally" exists so far
  (the Rally car): gravel stages (`"class": "rally", "surface": "gravel"` in `tracks.gd`, no kerbs, dust)
  and the Rally Cup (open from the start, swaps your car for the Rally car in your paint). Rivals always
  drive the track's class; quick races and time trials let you take any car anywhere. Every other car is
  "circuit" until Guillaume has tried this. A rally slide still scrubs speed: with less scrub the test
  driver hit the trees 4x as often.
- **Class tags in the menus** (Guillaume, 2026-12-07): cups carry one `Ui.ClassTag` (class colour, its car, its
  name). Circuits do not: after "every circuit has three tags" he asked "Find another category system like road
  vs dirt. Then choose the class". (Superseded 2026-12-12: no road/dirt grouping, the car picks the ground, see below.) Then the car, not the class ("you may have more than one
  in a single class"): the garage screen itself ("choose the car by seeing it like in the garage"): `car_pick`
  set, `show_garage` swipes only through your cars that race there (`Game.cars_for` via `_garage_order`) and
  its action row is Back plus a big solid RACE block on the right (Guillaume, 2026-12-09: "much more obvious... on the right side"; `Hud.go_button`, used for every screen's main action); the pick's class is the race's `car_class`. One car: no pick screen. Class names come from
  `Sim.CLASS_NAMES`, colours from `Ui.CLASS_COLORS`, surfaces from `Ui.SURFACES`.
- **Classes now** (Guillaume, 2026-12-07): `gt` (Proto, Dart, Wedge, Speedster), `muscle` (Muscle, Roadster),
  `rally` (Arches, Hybrid: recent rally cars traced from his photos). Races never mix classes. Tarmac circuits
  are shared by GT and Muscle (`Sim.track_classes`); gravel is rally only. Club/National/Masters are the GT
  series; the Muscle Cup (wide circuits) opens after the Club Cup (`"after"` in `cups.gd`, `Cups.gate`). In a
  quick race, rivals drive your car's class when the track allows it (`Sim.race_class`). GT keeps the reference
  feel; Muscle ("quick from the start but should handle like shit") pulls hardest, grips least, slides early
  and wide. A Formula class (with six F1 eras) was built and removed the same day: "Remove F1 class and old
  rally cars", "I don't want to play old ones", "F1 cars don't skid". Don't bring back open-wheelers or
  period cars. The Formula and old Rally models stay in `Garage.MODELS` as `retired` (saved car numbers are
  indices), hidden and never raced. Class tuning is applied over the level's; use `grip_k`/`top_k`
  multipliers, not absolute `grip_g`/`top`. `tests/sim_test.gd` runs the keyboard driver in Muscle on its
  cup's circuits. Menu labels read `Sim.CLASS_NAMES`.
- **Open garage** (Guillaume, 2026-12-07: "a very open garage with dozens of models, rated acceleration, top
  speed, grip", "You start with low rate cars and you buy the new ones, upgrade them"): each `Garage.MODELS`
  entry has `rating` and `price` (0 = a starter,
  owned from the start: one per class). Credits come from race finishes and cup podiums (`Garage.race_pay`,
  `cup_pay`); each rating takes up to 3 upgrades. `Sim.rating_tuning` turns ratings into small multipliers over
  the class feel. Optional `secret` tuning is an Easter egg no rating shows ("There should be some Easter eggs,
  like really formula ones could be good on dirt?"). Old saves keep the car they had picked (`legacy`).
- **Drift ratings** (Guillaume, 2026-12-12: the ratings were "tuned for racing not for drifting"; he picked
  Power, Angle, Control over keeping acc/top/grip). Grip as a rating made a car score fewer drift points (a
  straighter, slower slide), and a maxed Dart scored no more than the free Proto. Now `rating` is pow/ang/ctl,
  1-10, comparable across classes: `Sim.CLASS_RATING` is what each class's tuning already is (rivals drive
  that), and `Sim.rating_tuning` applies the difference. Power = accel + top_k; Angle = wider spin guard
  (`spin`), more slide lag, lazier catch; Control = shorter `drift_delay`, a little more `grip_g`. Checked with
  `Drift.bot_key` on four circuits: 1->10 Power ~+40% slide points, Angle ~+14%, both lose more chains;
  Control cuts chains lost by about a third. Old acc/top/grip upgrades become pow (bigger of acc/top), ang (the
  other), ctl (grip) in `Garage._ups`.
- **Sound and music** (Guillaume, 2026-12-07: "Work on the background music and car specific engine sound"):
  `scripts/sfx.gd`. Engines are synthesised live: `Sfx.CLASS_ENGINES` gives each class its engine (Muscle: a
  lumpy V8 burble; Formula: a 10-cylinder scream; Rally: a raspy turbo four with pops; GT: a six in between),
  `ENGINE_HINTS` nudges named cars (Wedge V12, Roadster V8...), and `Sfx.engine_of` varies every car by its id
  and ratings, so a new car in `Garage.MODELS` gets its own sound with no work (an optional `"engine": {...}`
  entry overrides). The nearest rival has its own engine, panned and Doppler-shifted; the garage revs each car
  as you browse. `Motor.render` keeps its loop in locals for speed (it runs on phones). Music is pre-made loops
  in `music/` from `tools/music/make_music.py` (numpy + scipy + ffmpeg): `menu` plus one per class, quieter in
  races; Settings has Music on/off. `tools/engine_demo.gd` renders every car's engine to WAV to listen offline;
  `tests/audio_test.gd` checks the loops load and each class sounds apart.
- **Spectators** (Guillaume, 2026-12-07: "Put round living people in the public"): `World.Crowd` puts round
  people seen from above (shoulders, head with hair or cap, arms) in the grandstand and in loose groups behind
  a fence (red/white tape on gravel) on the outside of the slowest corners, never near the corner boards or
  another stretch of road; trees keep clear of them (`Props.avoid`). Drawn as one MultiMesh with
  `shaders/spectator.gdshader`: they bob and look around, and turn, jump and wave when a car comes near
  (`Crowd.watch` hands the shader the cars' positions each frame). About 350 people a track, built in ~10 ms.
- **Dirt roads** (Guillaume, 2026-12-07: "change the dirt layout to have two tire tracks"; 2026-12-25: "The dirt
  road could still be improved": it was flat stripes with ruled edges). `World._dirt_road` lays one strip from grass
  to grass, drawn by `shaders/dirt_road.gdshader`: packed dusty ground where cars drive,
  stones and clods where nobody does, tufts of grass at the sides (theme `green`, none in the quarry), a ragged bank
  of earth for an edge. The tracks on it are `World._dirt_tracks`: two ruts all round the lap were "awkward. They should
  be scattered around the apex" as on tarmac, "more pronounced", and seen between bends too (Guillaume, 2026-12-25), then "focus on
  apex but scatter in between": each past car has its own way round the lap, close to every clipping post and anywhere
  between them, plus extra slides round each clipping post, every track a lit groove. `tools/ground/dirt.py` makes the tiling close-up
  (`ground/dirt.webp`: slopes and stones), lit from the theme's `sun`: shades of its own colour only, the road stays
  matt. Tyre marks on dirt are grooves with a lit lip (`SkidChunk.lip`). Looks only: grip and the baked light are
  unchanged.
- **Menus scroll by finger** (Guillaume, 2026-12-07: "I cannot scroll the track selection"). Godot's
  ScrollContainer only starts a touch drag from a press its children pass up, and a Button (or a bare
  `Control` spacer) stops it by default. `Hud.open_screen` sets everything inside the scroll to
  `MOUSE_FILTER_PASS` once the screen is built; a control that needs the drag itself sets meta `own_drag`
  (the garage carousel). Headless Godot has no touchscreen, so `tests/menu_scroll_test.gd` checks that a
  press on a tile reaches the scroll in every menu, and that a tap still picks.
- **Main menu, full screen** (Guillaume, 2026-12-08: the old menu was "too basic, not very themed, very small
  in the middle of the screen"; after three rounds of mock-ups: "use livery for light mode and carbon livery
  for dark mode"). `scripts/home.gd` (`Home`) draws the whole screen itself: light = cream page, dark race-car
  stripes, numbered dark rows with white roundels; dark = carbon weave, one accent stripe carrying your car,
  outlined numbers. `Home.is_dark()` follows the device, overridable in Settings ("Menu look": auto / light /
  dark, setting `theme`). Then "Make them coherent": each style exists in both palettes (`Home.carbon` layout,
  `Home.dark` palette), and on a card he chose "Carbon in both modes". The Livery layout stays in the code behind
  the hidden setting `menu_style` = "livery" (no Settings row). Every other screen (`Hud.open_screen`) uses the
  same page (`Home.Backdrop`), upright spaced titles with a thin accent rule, rows from `Ui.Chip` (Carbon: a rule
  above, accent bar on focus, the primary's title in the accent), and `Hud._restyle` recolours white text to ink
  on the light palette. `Ui.ink()` is the menus' text colour for custom-drawn bits. Accent as text or marks on the
  page goes through `Ui.accent_on_page()` / `Ui.accent_mark()` (darkened/lightened to WCAG 4.5 / 3 contrast): the
  yellow car pick on the light page was "hard to read" (2026-12-08). The garage/car pick shows one car, side on
  (nose right); its neighbours only slide in while you swipe ("selected car to be horizontal. Hide the other two"). The accent is the car paint as elsewhere; the car is drawn
  by a child `CarArt` because the paint shader goes on the canvas item that draws it. Sizes come from a 412-wide
  phone mock-up (`k`); wide screens put the car left and the list right. The upright SKIDIT title stays
  (he rejected the italic logo). Mock-ups: project files `skidit/menu-designs/`.
- **Night circuits** (Guillaume, 2026-12-08: "make the circuits dark mode compatible with a night version with
  lights etc"): `scripts/night.gd`. When the phone (or browser) is in dark mode, or Settings "Night circuits"
  says always, `World.setup` adds a `Night`: lamp posts on the outside of bends (alternating on straights,
  none under or beside a bridge, none in a crowd), and every car gets headlight beams, tail lights and a
  small glow of its own. Lighting is a half-size SubViewport light map (dark blue `AMBIENT` + lights drawn
  additively, following the game camera in `frame_pre_draw`) multiplied over the screen on CanvasLayer 1,
  under the HUD: any number of lights for one small texture (Godot's 2D lights are per-pass and capped per
  object on phones). Each lamp throws a soft cone (~108 degrees wide, Guillaume 2026-12-09: "the cone is too narrow") from its head across its own half of the road
  and never reaches the middle of any road (Guillaume, 2026-12-08: "Too much light in the dark, make it so that the
  left and right light don't reach the middle of the road", then "Lamp shine is too wide. Make it a cone shape";
  "The cone is too defined make it softer": it fades smoothly to its sides and far end; `_fit_cone` shortens it in bends): the middle is lit by headlights only. `tests/night_test.gd` checks that. Car headlights are two soft beams, one per lamp (`Night.beam_texture`, drawn twice per car): Guillaume (2026-12-19) found the old single polygon cone "jagged" (the half-size light map stepped its hard edges) and the headlights not "split"; keep beams as textures that fade to nothing at every edge, never hard-edged polygons. Settings: `night` = auto / on / off; `--night` / `--day` override for screenshots.
  Menus and circuits switch together: `Home.is_dark()` reads `Night.system_dark()` (web: prefers-color-scheme),
  and `Night.wanted()` on auto follows `Home.is_dark()` (so forcing the menus dark in Settings also brings night).
- **Showroom car** (Guillaume, 2026-12-08: the car's "fine dark line" contour "doesn't match the clean
  aesthetics of the rest of the page", and the car "sits on the top of the screen"): menus draw
  `cars/<id>_show.png` (draw_cars.py's "clean" mode: no hairline edge strokes, a lighter edge roll-off)
  over its shadow (now `CarShadow`, below), with a fading light pool and no drawn rim. The race keeps
  `cars/<id>.png`. The garage / car pick column fills the screen's height; spare room goes above the car and
  above the ratings, so car + name float mid-screen and the controls sit at the bottom.
- **Car design, from scratch** (Guillaume, 2026-12-13: after a baked-lighting pass, PR 492, "There not good
  enough. Try new design from scratch that I want both simple and carefully designed", with two screenshots
  of top-down GT racers from another game as the style he means). The 8 garage cars now come from
  `tools/cars/design.py` (not draw_cars.py, which still holds the retired cars and the PR 492 `bake.py`):
  each car is a short spec (plan-view half widths, glass, roof, slots, louvres, trim strips along the
  outline, wing, stripes, number panel) drawn in one language: flat paint with one soft single-tone falloff
  to the edges, flat dark slate glass with the cabin faintly through it, near-black slits and louvres, slim
  lamp and tail strips set into the outline, black wing with paint-coloured end plates, a white number panel
  on the race cars. No hairlines, gradients, mesh or highlights. Race and showroom sprites are the same art.
  Keep designs original (references are style only).
- **Every menu is balanced** (Guillaume, 2026-12-09: "make sure that every menu is balanced... the pause menu
  is tiny on the top, so is the end of race menu"). `Hud.open_screen` is a column: the content (title, rule,
  subtitle, rows) in a scroll that is at least the screen's height and centres a short screen in it, then an
  action bar pinned at the bottom (`Hud.actions()`): `Hud.back_button` (Back / Menu / Done) on the left, the
  `go_button` on the right. Put a screen's actions there, never at the end of the list. Results and standings
  are full-width boards (`Game._board_row`). Screenshots of these screens: `--screen=pause|drift_results|
  drift_race_results` and `--theme=light|dark`.
- **Drift mode** (Guillaume, 2026-12-11: "I realize the fun part is the drift. Make a mode centered about
  drift racing"): `scripts/drift.gd` (`Drift`, node-free). Main menu row 4 "Drift" -> circuit list (Road/Dirt,
  three drift medals each) -> car pick (button "Drift") -> straight into the run, no level screen. Two laps
  alone on the Medium feel with `Drift.TUNING` over it (`lift`: the throttle stays half on in a held turn so a
  slide is driven, not bogged). Scoring: a slide (over ~10 degrees, over 11 m/s) fills a chain by angle and
  speed; a new slide within `GRACE` links (+x1) only if the slide before lasted `MIN_LINK` s, each
  `HOLD_STEP` (3) s of one slide adds x1, up to x8 (2026-12-12: "Drift multiplier goes up too quickly",
  then 5 s / 1 s was "hard to keep the multiplier up": a 0.18 s-reaction test driver averaged x1.6);
  when the grace runs out the chain x multiplier is banked. A wall (`Car.knocks`, counted in `step_car`
  because the renderer eats `hit`) or leaving the track (all four wheels past the edge line: centre
  `OFF_MARGIN` m past the road and its kerb, apron included, for `OFF_GRACE` s; `Drift.new(track.half)`) cashed the chain at x1 since 2026-12-12 evening, see "Crashes cost no points" below; it first lost the chain AND took `PENALTY` points off ("I should be
  penalized for going off track"). Medals are scores (`Drift.targets`: `PER_RADIAN` = the keyboard
  drifter's slide points per radian per lap, before multipliers; bronze x1.5, silver x3.5, gold x7);
  best score per circuit in save section `drift`. HUD: score in the time card, chain + multiplier + grace bar
  under it in the top band (middle stays free). `tests/drift_test.gd` checks the rules and that the drifting
  keyboard driver (`Drift.bot_key`, also the autopilot with `--mode=drift --autoplay`) lands between bronze
  and gold. Screens: `--screen=drift|drift_results`. Clips: Godot's `--write-movie x.avi --fixed-fps 30
  --resolution 720x1280` (match the window override or the frame is cropped).
- **Drift Park** (Guillaume, 2026-12-12, after playing drift mode: "Sliding feels good but the track is not
  appropriate. Design a special track to chain good drifts"): `driftpark` in `tracks.gd`, `"drift": true` =
  listed only in Drift mode (`Tracks.drift_only()`, both directions, first in the list), never in cups.
  Redrawn 2026-12-12 after Guillaume sent three drift-mat layouts ("Here is an example of a good drift
  track layouts"): an original layout in their spirit, not a copy. Long start straight into a huge
  sweeper, two hairpin pockets, an S folding through the middle, roads packed close with narrow islands;
  1357 m, tightest radius 13.8 m, desert theme, width 16, runoff 5 (runoff 3.5 gave the keyboard driver
  6 wall hits). `apron` (paved run-off, `Car.surface` = "apron", grip 0.85) still works in sim/world but
  Drift Park no longer uses it. Earlier asks still hold: varied radii and straight lengths.
- **Drift tracks only in Drift** (Guillaume, 2026-12-12: yes to more drift tracks, "drop the ones that are
  not fit"): the Drift list shows only `"drift": true` tracks (the regular circuits stay for races). Five:
  Drift Park, Harbour Hook, Snow Snake, Pine Ring (`medal_k` 1.7: its sweepers make big multipliers easy),
  Mesa Bends. Each comes on tarmac and on dirt ("maybe even the same tracks, but as dirt or as asphalt"):
  `Tracks.dirt` makes `<id>-dirt` (gravel, rally class, dirt theme); `drift_only()` lists all four
  variants. Drift-mode surface feel (`Drift.TUNING`, Guillaume: "asphalt should stick, and when you go
  into drift, should be quite sudden... dirt should be more progressive because you have less grip"):
  `onset_*` (curve of the hold-to-slide ramp), `slide_from_*`, `kick_*` (turn rate once it lets go),
  `loose_k` (extra dirt grip loss). Races keep the old curve. `drift_test` prints both slide curves.
- **Drift race and Score Attack** (Guillaume, 2026-12-12: drift is the main act; "it's not the fastest who
  wins. It's the one with the most points at the end. But if you arrive first, you have no point deduction.
  But as soon as the first arrives, the others start losing points"). Main menu row 1 "Drift" opens
  `Game.show_drift_modes`: **Race** (mode `drift_race`) and **Score Attack** (mode `drift`, the solo drift
  mode, renamed: "score attack kind of sells it"). A drift race is `Drift.RACE_RIVALS` (3) rivals,
  `RACE_LAPS` (2), the drift feel, one `Drift` scorer per car in a `Drift.Battle` (`Drift.battle(race)`):
  once the first car finishes, every car still racing loses `BLEED` (100) points a second (it can go below
  zero) until it finishes; the race ends when all are home or `CUTOFF` s after the first. Most points wins.
  Rivals drop the racing AI and drive as `Drift.Rival`: a planner on the touch wheel (Guillaume, 2026-12-13:
  they "drive like shit"; the old keyboard drifter averaged ~33/100 a bend and ~6 trips off a race). Ten
  times a second it rolls a simple model of `Sim.step_car` 3 s ahead (`Drift._plan`, within ~0.3 m of the
  real car over 0.6 s) for a few plans: grip, slide into the bend at a few angles, let go soon, a short
  slide outside the bends, a feint (slide away, then flick in: sheds speed before a fast bend). It scores
  each by time sideways at a good angle in the judged bends, the clipping point, links, and above all
  staying on the road, and takes the best. Lessons: in this handling a drift bends the path as hard as the
  tyres allow, so the line is set by when the tail is kicked and how much speed the angle sheds; model the
  thumb's lag and the nose's swing rate or the flicks run off; grip steering goes through
  `Drift._turn_table` (measured turn per wheel). Skills in `STYLES` (ace/pro/club): angle, reaction,
  thumb shake, timing, and how much it goes for clipping points and links. Shakier thumbs just meant
  trips off the road, so weaker rivals are tidy but less ambitious. `tests/drift_test.gd` (`rivals`)
  checks bends >= 55/100, <= 3 trips off a race, links, ace > club. Probes: `tools/probe/rivals.gd`
  (every circuit, totals per skill), `tools/probe/rival_trace.gd` (one rival, traced; `vals` prints
  each plan's worth). It thinks off the main thread (see "Smooth on a phone"). Tuned so the winner scores about bronze to
  silver of Score Attack's targets, and the first home doesn't always win. HUD: place and gap by points,
  "-100 a second" while bleeding. Wins per circuit in save section `drift_wins`. Screens:
  `--screen=drift_modes|drift_race|drift_race_results`; `--track=<id> --mode=drift_race --autoplay`.
- **Crashes** (superseded by judged bends below/above; kept for history) (Guillaume, 2026-12-12 evening: "Combo reset and penalty is too punishing", "Crashing is its
  own penalty as it slows you down", "When going off track the multiplier should reset to 1 not the
  score"; 2026-12-13, after the wheel held the angle: "Now that the angle is easier to master restore the
  penalty for going off track"). A wall or a trip off the track drops the multiplier to x1; the running
  chain carries on, its points so far kept in `Drift.carried` (x1 when it banks) and still shown
  (`chain_shown()`). Off track also costs `PENALTY` (300); a wall costs nothing. Medals back at x1.5/3/5.
- **Judged bends, no multiplier** (Guillaume, 2026-12-13: "How does a real drift competition work? I
  don't see them wiggling their tail to keep a multiplier", then "small wiggling does not count as
  linking"). Replaces the chain/multiplier/grace scoring and the two notes above about it. Like Formula
  Drift / D1GP judging: `Drift.zones(t)` = every bend tighter than `ZONE_RADIUS` (centreline,
  same-way bends within `ZONE_MERGE` merged, under `ZONE_MIN_TURN` dropped), each with a clipping point
  on the inside edge at its apex (drawn by `World.ClipMarks`: orange-and-white post + painted edge
  line). Each bend is scored /100: angle (40, mean slide angle `ANGLE_LOW`..`ANGLE_FULL`, less if it
  swings: `STEADY_SD`/`SHAKY_SD`), style (35, share of the bend past `STYLE_ANGLE`) and line (25,
  closest pass to the clip, `CLIP_NEAR`..`CLIP_FAR`). Pays score x `POINTS` x quarter turns x speed.
  LINK (+`LINK_BONUS`): the bend is entered still drifting from the last one: that one judged at least
  `LINK_MIN`, and the angle never under `BIG_ANGLE` for more than `LINK_GAP` s in between (the swing
  through zero). Wiggles never reach `BIG_ANGLE`, so never link. Off track zeroes the bend, breaks the
  link and costs `PENALTY`; walls cost nothing. Straights score nothing. Medals = `MEDAL_SHARE` of
  `Drift.par` (every bend 100, unlinked). HUD: the live bend score, LINK, an angle bar (accent past
  `BIG_ANGLE`); a verdict ("GREAT 84", "+1,240 · linked") when a bend ends. The thumb test driver
  averages ~50/100 a bend and ~0.3 of par (bronze); the keyboard drifter (and race rivals) ~0.17.
  `tools/probe/judge_probe.gd` prints each track's bends and the thumb's score sheet.
- **Drift tracks only, everywhere** (Guillaume, 2026-12-12, asked whether to drop the old racing circuits
  from the whole game: "Yes remove"; git history before this change keeps Pine Hairpins, Harbour Loop, Desert
  Mile, Snow Ridge, Dockside, Figure Eight, Loop Road, Hairpin Pass, Canyon Run, Timber Stage and Red Quarry).
  `Tracks.ALL` is the five drift tracks; every mode (cups, quick race, time trial, drift) runs them.
  `Tracks.listed()` = each both ways round (what the menus show), `Tracks.variants()` = also the dirt versions.
  Cups keep their ids (saved trophies) and run drift tracks; the Rally Cup runs the dirt versions; the Muscle
  Cup only Mesa Bends and Harbour Hook both ways (the keyboard driver hit the walls too often in a muscle car
  elsewhere). Every circuit is open from the start; cups still open in order. Old save keys on removed ids
  are simply ignored (`Tracks.by_id` falls back to `ALL[0]`). `tests/sim_test.gd` keeps the Figure Eight
  inline to test bridges (and checks the real crossings in `crossings()`).
- **The car picks the ground** (Guillaume, 2026-12-12: the road/dirt choice "is now implied by the car
  choice"): no surface grouping in the menus (`Ui.SurfaceTag` removed); `Game.cars_for` offers every class on
  a listed circuit, and the "car" action turns the id into `Tracks.on_ground(id, class)`: rally cars drive
  `<id>-dirt`, the rest tarmac. Records/medals stay per variant; the picker shows those of your current car's ground.
- **Dirt-only tracks** (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt?" ... "Yes, do
  it"): Timber Flick (forest: a pendulum of alternating flicks, a fold into the infield, a long carousel),
  Quarry Sweep (quarry: big open sweepers and, since 2026-12-23, a jump over its own start straight), Moor Snake (new `heath` theme:
  switchbacks). Entries in `Tracks.ALL` that set their own `"surface": "gravel", "class": "rally"`
  (`Tracks.dedicated`, the convention shared with ice tracks): no tarmac or `-dirt` version,
  `on_ground`/`menu_id` leave them alone, `Game.cars_for` offers rally cars only, listed after the five
  shared tracks with "Dirt only:" in the blurb. Drawn for dirt's progressive feel: width 18, tightest
  radius ~19 m (no 13 m pockets), alternating bends to swing from slide to slide. The shared tracks keep
  their dirt versions. `tools/probe/layout.gd` draws layouts to PNG with their judged bends. Measured with
  `ThumbDrift` (2 seeds, both ways): an average thumb went off 0-1.5 times a run vs 1-6.5 on the shared
  dirt versions, judged ~56-66 vs 26-65.
- **Track picker flips** (Guillaume, 2026-12-12: "switch the race choice UX from list to flipping from one
  track to another"): `Game.show_tracks` shows one big map at a time in the garage's `Carousel` (its `maps`
  mode, `MapSlot`), swipe / tap a side / arrow keys, dots for position (`track_view`), name, blurb, your
  record and medals under it, and the big go button (Race / Drive / Drift) bottom right.
- **Drift screen = two main-menu heroes** (Guillaume, 2026-12-12: the plain Race / Score Attack list was
  "boring"; animated drift-mat cards (PR 477) were "too cheesy": "Take the graphics from the main menu instead
  with one or multiple cars"). `Game.show_drift_modes` shows two `DriftCard`s (`scripts/drift_card.gd`, inside
  each mode's button), still, no animation: the main menu's fading accent band at -16 degrees with its thin
  line, carrying cars (Race: your car leading three rivals in other paints; Score Attack: your car alone,
  turned into a slide), then one main-menu row (rule, outlined number, spaced title, quiet line, medal dots).
  Text is drawn by the card so `Hud._restyle` leaves it alone; one child canvas item per car (paint shader).
- **Light wind** (Guillaume, 2026-12-12: "You can do a light wind effect (incl main menu)"): `Ui.Wind`, thin
  streaks drifting back along the accent stripe behind the cars (white on the stripe, faint ink beside it),
  on the main menu (Carbon only) and on both Drift cards. Keep it faint: he called animated scenes "cheesy".
- **Dirt runs slower** (Guillaume, 2026-12-13: "It's too hard to stay on track on dirt"): `top_gravel`
  0.85 of the top speed on gravel, grip and slide unchanged (still loose and progressive). A clumsy test
  thumb went off 17 times in two laps on dirt vs 8.5 on tarmac; now ~7. `tools/probe/dirt.gd` measures it.
- **The wheel holds the slide angle** (Guillaume, 2026-12-12: "I was imagining bliss while chasing the right
  angle but that's not happening, I'm struggling"). The handling set how fast the nose swings, while grip
  caps how fast the path can follow, so any wheel past the grip limit made the angle grow until the spin
  guard: held still from 28 m/s, wheel 0.35 gave 8 degrees and 0.45 gave 47, everything above ended at
  55-60 degrees with the speed falling to 12-20 m/s. No thumb position held an angle in between. Drift
  modes now set `hold_angle` (`Drift.TUNING`): below the slide point (`wheel_from_*` on touch, the hold
  ramp on keys) the nose never turns faster than the path; past it the wheel asks for an angle
  (`angle_from_*` up to the `spin` guard at full lock, so the Angle rating still widens it) and the nose
  settles on it at `hold_*` per second (tarmac snappier, dirt gentler). Wheel 0.6 / 0.8 / 1.0 now holds
  ~26 / 36 / 46 degrees. Races keep the old model. `tests/thumb_drift.gd` is a thumb on the touch wheel
  (0.25 s late, wobble, thumb speed) that drifts; `tools/probe/run_thumb.gd` and `tools/probe/field.gd`
  compare the handling with and without `hold_angle`. Bots with keys did not show this: they bang the key
  and let the catch straighten the car; the thumb holds a position, which is what broke.
- **Drift only** (Guillaume, 2026-12-12, asked whether to keep the regular races, cups and time trial or
  remove them: "Remove"; git history before this change keeps them, `cups.gd`, the Easy/Medium/Hard
  presets, per-circuit race medals, lap records and ghosts). The game has two modes: Race (`drift_race`) and
  Score Attack (`drift`). The main menu rows are Race, Score Attack, Garage (the in-between Drift screen and
  `drift_card.gd` went: with nothing else on the menu it was an extra tap). `Sim.TUNING` *is* the drift feel
  (the old Medium preset + what was `Drift.TUNING`); there is no race handling path or `hold_angle` flag any
  more, and `Sim.make_race` defaults to mode `drift`. Rivals in a drift race are `Drift.Rival`s; `Sim.make_ai`
  only cruises a car round after it finishes. Credits: `Garage.race_pay(place)` for a drift race, score and
  medals for Score Attack. The tutorial runs on Score Attack's scoring (steer, slide, link two slides, finish
  the lap) and its run is not scored. Old saves keep their `records`, `ghosts`, `medals`, `cups`,
  `cup_levels` sections and `level` setting: nothing reads them (`tests/game_test.gd` loads such a save).
- **Worn tyre marks, no apex guides** (Guillaume, 2026-12-17, voice): every track has old rubber laid down "like
  real tracks have", "not an apex guide at all ... you have no guarantee that it's the best course", "quite
  shaded because it has been worn out over the years", matching the clipping posts. `World._worn_marks` draws
  one static mesh: per judged bend (`Drift.zones`) ten past slides, each with its own entry, apex distance
  from the post (some clip it, many are wide), exit and drift angle, faint and broken up, plus a soft rubbered
  band. Rubber on tarmac, grooves on dirt, scratches on ice (`theme.skid`). Seeded by the track id, so a track
  always looks the same. With it he removed the old guides ("remove the arrow that points to the apex point.
  And remove the highlights around the apex points ... Leave the barrel as a target"): the screen-edge arrow
  (`EdgeArrow`, 2026-12-14), the orange target disc and the painted line by the post are gone; `ClipGuide`
  only bursts the post white/orange on a close pass. Don't bring back anything that shows the line to take.
- **Countersteer catches a slide** (Guillaume, 2026-12-15: "when I overshoot the drift, it's over ... I want
  to overcorrect"). In a real slide (over ~11 degrees), a wheel turned a little against it (under the slide
  point: 0.45 of the wheel on tarmac, 0.2 on dirt, or a key tap) trims the angle and the path keeps bending
  round the bend; more countersteer straightens it; past the slide point it still flicks into the opposite
  slide (links and rivals rely on that). `tools/probe/overshoot.gd` prints the recovery.
- **Ice** (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt and ice?", then "Yes, do it. And
  develop dedicated cars as well. There are dedicated cars for tarmac, for dirt, but not yet for ice"). A third
  ground, `"surface": "ice"`. Per-ground handling numbers are `<key>_<ground>` in `Sim.TUNING`, read through
  `Sim.gk(tun, key, ground)` (falls back to tarmac) and `Sim.ground_of(def)`: `ice` is the grip share on ice,
  `top_ice` its top speed, `onset/slide_from/kick/wheel_from/angle_from/hold_ice` the slide (lets go early and
  gently, the angle settles slowly: long floating slides that scrub little speed). The `ice` class (studded
  tyres, `Sim.CLASSES.ice`) keeps more grip on ice (`ice` 0.62 vs 0.42) and comes back lazily. Cars: Frost
  (starter hatch, roof light pod), Fjord (saloon, bonnet pod), Aurora (wide racer, big wing), all with a white
  roof and snow flaps (`roof_col`, `roof_lights`, `flaps` in `tools/cars/design.py`). Tracks: Frozen Lake,
  Glacier Run, Polar Ring, dedicated (`Tracks.dedicated`: the def sets its own surface): ice cars only (and
  ice cars only there), no dirt version, `on_ground` leaves them alone, blurbs start "Ice only:". Wider
  (20 m) and built from open bends so the slide has room. Look: themes `lake` / `glacier`, `World._ice_glaze`
  (snow-dusted edges, a polished middle, streaks of clear ice), white stud scratches, snow spray off a slide,
  no kerbs or painted edges. Sound: studs scratch (`Tyres.ice`), a turbo five engine, music `ice`.
  Measured with `tools/probe/ice.gd` (thumbs): the clumsy thumb leaves the ice ~5 times a run vs ~9 on tarmac,
  the steady one ~0; `top_ice` 0.82 made the clumsy one go off 11 times. Numbers are my picks; tune on his feel.
- **Powered drift** (Guillaume, 2026-12-16: "I'm not having as much fun as I hoped going around the corners", on
  every ground). A thumb's drift used to bog the car to ~45 km/h for 5-8 s a bend. Now, sideways the bend's way,
  the throttle stays on, the slide scrubs less and part of the drive bends the path into the bend
  (`power_*` in `Sim.TUNING`, per ground; dirt and ice keep more of their scrub). The last 0.2 rad up to full
  lock is still the brake (`power_brake`): throw it fully sideways to make a hairpin. The rivals' planner
  (`Drift._plan`) models the same. `tools/probe/power_drift.gd` compares it with the old drift (`power` = 0).
- **Worlds** (Guillaume, 2026-12-16, on a call: car and circuit were picked apart and didn't match, "a bit
  messy"). Supersedes the class notes above where they differ. Three worlds, each a ground with two classes,
  a serious one and a playful one (`Sim.WORLDS`, `Sim.WORLD_NAMES`, `Sim.world_of`): Tarmac = `street`
  (drift coupes and saloons; replaces the supercar GTs, now `retired`) + `muscle`; Dirt (`gravel`) =
  `rally` + `buggy` (slower, very slippery: `Sim.CLASSES.buggy`); Ice = `ice` (studded) + `pickup`
  (ice-racing pickups: heavy, lazy, long slides, and `roll`: `World.CarSprite` sways the body over its
  shadow by the cornering force). A track's classes come from its ground only (`Sim.track_classes`; no
  `class` key on tracks any more). Menus: Race / Score Attack -> `Game.show_worlds` (three `WorldCard`s,
  setting `world`) -> `show_tracks` lists `Tracks.in_world(world)` (real ids, tarmac or `-dirt`
  versions; dedicated tracks in their own world) -> car pick (only that world's two classes; chips are
  the classes). The garage chips are the worlds.
- **Quicker worlds and classes, homepage look** (Guillaume, 2026-12-16: going between worlds and classes was
  "quite tedious"; the screens after Race were "very bland compared to the homepage. Please reuse the slanted
  background big type. The speed animation as well"; "when you choose a car, you can buy them as well"). No
  world screen any more: Race / Score Attack open the track screen of the last world, with the worlds as big
  tabs (`Game.BigTab` via `Game._tabs`: picked solid with a bar in its colour, others outlined). The garage has
  the same world tabs, and under every car the world's two classes as small tabs (one tap to the other class).
  The car pick lists every car of the world's two classes (`Game.cars_for`), owned or not; one on sale shows
  Buy in place of Race. Titles use `open_screen(..., big = true)` (the home's big spaced type, shrunk to one
  line), and `Game.HeroBand` draws the home's tilted accent band and `Ui.Wind` streaks behind the circuit or
  the car, across the whole screen; the wind gusts (`Wind.rush`) as a new circuit, world or car flips in.
  Screens: `--screen=drift_race --world=gravel`, `--screen=cars`.
- **No upgrades, a ladder of cars** (same call: "scrap the car upgrade feature", more cars per class with
  progressive ratings, unlocked along the way, no real brands). Each class in `Sim.CLASS_MODELS` is five
  cars, cheapest (free starter) first, each dearer and stronger (`tests/game_test.gd` checks it); you buy
  them with credits from races and Score Attack. `Garage.rating` is the model's own. `Garage._migrate_worlds`
  (once, save key `garage/worlds`) refunds old saves what they spent on upgrades and on the retired GTs they
  bought, and keeps the Roadster and Arches (free starters before). `Sim.CLASS_RATING.street` is the
  Notch's rating, so the Notch drives the reference feel. New cars are specs in `tools/cars/design.py`
  (new pieces: `wheels` (exposed tyres, `top` to stand clear of the body), `panels`, `tubes`, `rounds`
  (spare, fan, spot lamp), a painted `wing`). `tools/probe/classes.gd` drives each class's starter and top
  car on its world with three test thumbs. Numbers are my picks; tune on Guillaume's feel.
- **Refined cars** (Guillaume, 2026-12-18: "some cars are too simple, not refined enough", "mainly the first
  blocky tarmac cars", "I want the head light to be split in two"). Notch, Box, Slide and Muscle have deeper
  headlights split in two (`lamp_split`: two separate lamp units with paint between them, so it reads at race size), a housing behind each lens and darker tail-lamp halves (`refined=True`).
  Panel shut lines, door cuts, handles, gutters and rub strips were tried (PRs 553, 555) and he found them
  "almost worse": `refine_body` / `refine_glass` stay in `tools/cars/design.py` but only run for `panel_lines=True`,
  which no car has. Don't refine cars by drawing lines on the paint.
- **Full 3D under the tilted camera** (Guillaume, 2026-12-16: "Go full 3d", after the flat tilted view looked
  off). **The only race view** since 2026-12-21 ("make 3d the only model"): the flat cameras (classic,
  look-ahead, north up), the Settings > Camera row and the C key were removed (git history keeps them), like
  the physics models in PR 596. `World.update_camera` turns `View3D` (`scripts/view3d.gd`) on for every race: a Camera3D placed to see the exact
  picture of the 2D Camera2D, tipped by `TILT_R`. The ground is a quad over that picture's footprint textured
  by `ground_vp`, a SubViewport sharing the main 2D world (track, kerbs, marks, smoke). Everything drawn in 3D
  instead (cars, walls, bridges, stand + crowd, trees/rocks, corner boards, clip posts, night lamps) is
  hidden from the 2D picture with `View3D.FLAT_ONLY`; the World is on `View3D.WORLD_LAYER`, culled from the
  main viewport while 3D is on. Cars are real meshes built from the design specs: `tools/cars/shapes3d.py`
  writes `scripts/car_shapes.gd`; rerun it after changing `tools/cars/design.py`. `tools/probe/cars3d.gd`
  renders every car in 3D. Sun energy is calibrated so the ground matches the 2D colours on both renderers
  (`SUN_COMPAT` for gl_compatibility); no custom `light()` in the ground shader (it crashed Vulkan on
  lavapipe). The menus' attract flyover stays flat (3D off). New scenery needs a 3D version in `View3D._build`.
- **Shallow drifts carry on** (Guillaume, 2026-12-16: "the angle is not big enough, so you end up ending your
  drift too soon ... you just get on grip and it stops your drift"). On the touch wheel, a thumb that dips under
  the slide point while sliding that way no longer snaps the car back to grip: down to `sustain_band` (0.6) of
  the slide point it holds a shallower angle (less wheel, less angle); below that, a gentle steer grips as
  before so you can still follow the road out of a bend. Keyboard unchanged. `tools/probe/shallow.gd` shows it.
- **More drift, same arc for fast and slow cars** (Guillaume, 2026-12-16: "I want more drift", then "low speed
  cars and high speed cars have to drift along the same curve. So the faster a car is, the less it should
  drift"). `grip_g` 1.5 -> 1.35, the slide starts from less wheel (`wheel_from_*`), slides linger after you ease
  off (`catch_mul` 0.65), the shallow-drift band goes lower (0.45). Each Power point above the class's rating
  adds 8% grip (`pace_grip`) so a fast car drifts the same arc as a slow one at the same wheel
  (`tools/probe/arc.gd`). Note: the thumb bot's habits are tuned to one grip level, so it goes off more in the
  grippier fast cars; it does not tell what a person feels. Score Attack's `--autoplay` drives like a rival
  (`Drift.drive`), not `Drift.bot_key`, which barely stayed on the road once the cars drifted more.
- **Realistic physics and the old Skidit model, retired** (2026-12-19..21). Guillaume tried a realistic engine
  (Settings > Physics: realistic, no countersteer help, wheel draws the curve; `Sim._step_real`, a single-track
  rear-drive car with Pacejka tyres and an automatic foot, rivals on `Drift.real_wheel`), then said "the
  realistic engine was an error... we aim for ease of use and freedom to draw a curve" and went back to the
  Skidit model ("much closer to what I want to achieve"). What he kept from realistic: the slower launch
  (traction cap `launch + launch_s x speed`, 0-100 km/h ~4.7 s) and no brake that knows the track ("the car
  should not know that you're in a bend"). The old Skidit model was then fixed (one wheel position = one slide
  angle both ways, PR 578), critiqued as a pile of special cases, and rebuilt as Skidit clean (below). On
  2026-12-21 he said: "Right, quality is good. So make it the default behavior, remove the old ones": Settings >
  Physics, `--physics=`, `_step_real`, the old `step_car` body and their probes were removed. Git history before
  PR "Skidit clean is the only physics" keeps them (and the notes on them in this file).
- **Daily challenge** (Guillaume, 2027-01-01, yes to "one track and one car a day, same for everyone, with one score
  to beat"): `scripts/daily.gd` (`Daily`, node-free), main menu row 3, one screen (`Game.show_daily`), nothing to
  choose. No server: the day's number on the phone's calendar picks the circuit and the car, so adding a circuit or a
  car changes the days to come. The car is lent if you don't own it. Score Attack's rules (`mode` "drift" with
  `daily` in the run's opts), its own save section, never Score Attack's bests or medals. To beat: `SHARE` (0.45) of
  par on every circuit and in every car; the autopilot earns 0.53-0.86 in all of them (`tools/probe/daily_par.gd`).
  The first win of a day pays `PRIZE` and counts the days in a row. Numbers are my picks. Screens:
  `--screen=daily|daily_results --day=<n>`.

## The car model: Skidit clean (2026-12-20, the only one since 2026-12-21)
After a critique of the Skidit model (a pile of special cases: held angle, shallow band, countersteer catch,
powered drift, lock brake, pace grip, a road-following assist), Guillaume: "go for rebuild". Built as a Settings
option first, made the only model once he had driven it ("quality is good"). `Sim.step_car` = `Sim._step_clean`.
Many TUNING keys of the old model are still read by it (`wheel_from_*`, `angle_from_*`, `hold_*`, `spin`, `grip`,
`drift`, `grip_g`, the grounds' grip); CLASSES and ratings still set `slide` and `catch`, which nothing reads now.
- One function, `Sim.clean_rates`, shared by the car and the rivals' planner (`Drift._plan` runs it in three
  substeps a plan step). Numbers in `Sim.CLEAN` (`tun.clean` overrides), per car and ground in `Sim.CleanK`.
- The wheel asks for a slide angle (`clean_want`, the one-curve map) plus the small slip a grip turn needs.
  The nose's yaw rate eases toward "path rate + `hold` x angle short" at `yaw_<ground>` per second (the
  car's turning momentum). Tyres: side force `stiff` x speed x slip, capped by grip, across the nose; the
  drive pushes along the nose, and sideways the spinning rear wheels push up to `push` x grip. The path
  bends with what is across it; speed changes with what is along it (`scrub` drags). More angle = more
  scrub = slower = a tighter arc: no lock brake, no power-turn rule. Auto throttle lifts a little at
  big angles (`lift`), from the wheel only. Under `slow_to` the slide asked for fades: sideways a slow car
  never picked up speed again (a test thumb crawled whole laps at 40 km/h). No assist knows the road.
- Measured when built (`tools/probe/arc_wheel.gd` arc per wheel, `tools/probe/clean_feel.gd` thumbs,
  `rivals.gd [-- tj={...}]`): tarmac thumb 0 trips off, bends ~66/100 (Skidit 1-3, ~58); dirt/ice clumsy
  thumb goes off more than on Skidit; rivals ~60/100 a bend, ~3.4 trips off a race on tarmac, ~1.1 on dirt
  (Skidit ~69, ~1.4). Keys ramp up the wheel while held. `tests/sim_test.gd` (`clean_physics`) checks it.
- Effort in, easy out (Guillaume, 2026-12-20, after trying it: "it should take a bit of effort to go into a
  drift, but it should be slightly easier to get out of it, as soon as the car straightens out"): the slide only
  starts past `enter_lo` of the slide point and the angle grows at `in_k` of the hold rate; easing off it comes
  off at `out_k`, and under `regrip` rad the tyres bite (`regrip_k`). Still no memory: the same wheel gives the
  same held angle either way. Test thumbs on dirt/ice went from ~20/44 trips off to ~6-8; rivals ~1.8 trips off
  a tarmac race (was ~3.7). Keys start gentle (`clean_straight.gd`: a 0.1 s tap turns the car 0.1 degrees).
- Turn without drifting (Guillaume, 2026-12-20: "When I'm going forwards and I want to turn, the car doesn't turn.
  Until suddenly it drifts. I should be able to turn without drifting"): the grip turn reaches all the tyres
  hold at the point where the slide starts (`enter_lo` x the slide point), as (wheel / that) ^ `grip_curve`.
  `tools/probe/clean_grip.gd` prints the arc per wheel under the slide point: at 100 km/h the tightest grip arc
  is ~68 m (was 122; the tyres' limit is ~60).
- Calmer switch between drifts (Guillaume, 2026-12-21, in the Kaiju: "the tilting is too lively, the car goes too
  fast from one drift to the other"): the tail swings into a slide or across to the other side no faster than
  `swing` rad/s (easing off and the regrip stay quick). +20 to -20 degrees: 0.23 s -> ~0.45 s
  (`tools/probe/clean_flick.gd`). 1.4 rad/s made links impossible (`Drift.LINK_GAP` 0.6 s under 24 degrees);
  at 1.8 rivals link ~0.7 a tarmac race (was 1.4).
- Made the only model (2026-12-21): `LINK_GAP` 0.6 -> 0.8 s, since a switch now takes ~0.5 s before the new
  slide builds (rivals' links in `tests/drift_test.gd` 4 -> 8 in 4 races); ice `yaw_ice` 8 -> 10 (the clumsy
  thumb left the ice road ~9.7 times a run vs ~7.8 on tarmac; now ~8). A drift keeps ~86% of its speed in
  `sim_test` (the old model's check wanted under 85%).

- **Thrown in, then it holds** (Guillaume, 2026-12-23: "All sliding is off actually", "What I want : to initiate
  the drift you need to swing the car hard. Then it holds the drift until the car straightens out"). Supersedes
  "one wheel = one angle both ways" and "effort in, easy out" above, and every "slides from less wheel" note.
  Before, a drift began at a third of the wheel (a seventh on dirt and ice) and was gone 0.3 s after easing off.
  Now the tail breaks loose only past `wheel_from_<ground>` (0.6 tarmac, 0.5 dirt, 0.45 ice); under it the wheel
  is a grip turn. Sideways (`held` rad), any wheel the drift's way holds it: `angle_from` (~16-18 degrees) with a
  light one, up to the spin guard at full lock (`held_angle`). Let go, the slide runs out at `let_go_<ground>`;
  countersteer ends it quicker; past `wheel_from` the other way flicks it over. There is no drift flag:
  `clean_want` reads the slide angle itself, so the rivals' planner gets it for free (`Drift._drift_wheel` throws
  then eases, `Drift._straighten` countersteers out). The orange marks on the touch wheel sit at the car's own
  `wheel_from`. The test thumb (`tests/thumb_drift.gd`) throws too, and does best when it mostly lets go at the exit.
- **The wheel draws the arc** (Guillaume, 2026-12-23, after playing the above: "Drift is not yet ok", "either I don't
  drift and I cannot turn around corners, or I drift and turn too much, right inside the curve"). Tracing the test
  thumb bend by bend (`tools/probe/drift_trace.gd`) showed it: sideways tyres always pulled as hard as they could, so
  every drift cut inside and was let go and thrown again, 4-7 slides a long bend, sideways half of it, at ~48 km/h.
  - Drifting: the side force follows the wheel, `arc_lo` with a light one to all of it at full lock. Thrown to ~38
    degrees then eased, the angle comes down at `ease` while the arc opens at once.
  - Pace: the scrub fades with speed squared under `scrub_full`, so a drift settles at a pace instead of stalling, and
    the asked angle only fades under `slow_to` (10 m/s, was 16). Full lock lifts the throttle (`lift` 0.7, as the 4th
    power of the depth): the brake for a hairpin.
  - Gripping: rolling tyres hold `grip_peak` x what sliding ones do, linear in the wheel (`grip_curve` 1), and leaning
    on them costs speed (`grip_drag`), so a hard grip turn slows into its arc. All from the wheel, never the track.
  - `tests/drift_test.gd` holds it to this: at most 2.5 slides a bend and sideways 65% of it on long bends. **Check a
    handling change with the trace, not only trips off and scores: those were fine while the drift was broken.**
- **It pulls harder the more it straightens** (Guillaume, 2026-12-24: "the car does not accelerate back until
  perfectly straight, which is not realistic. The car should accelerate more the more it straightens"). Two causes:
  with the wheel let go the spinning wheels' push was dropped but the scrub stayed (-5 m/s2 at 34 degrees), and
  `grip_drag` charged for the slip left over in the last degrees. Now speed in a slide depends on the angle alone:
  the wheels' push less the scrub, never more than the engine, which loses up to `spin_loss` to wheelspin; and
  `grip_drag` only counts the turn the wheel asks for. `tools/probe/drift_exit.gd` prints angle : acceleration.
- **Pickups and buggies slide more** (same day: "Pickups don't slide enough on the ice", "Same for dirt"): `slide`,
  `catch` and `drift_delay`, which made them loose, are not read by this model on the touch wheel, so they drove
  like the ice and rally cars. They now set `wheel_from`, `let_go`, `hold` and `spin`: thrown with less wheel,
  further out, and sliding on about twice as long. `tools/probe/slides.gd` compares every class. Numbers are my picks.

## The cars (2026-12-22)
Guillaume brought 30 models he had made from scratch in another Claude conversation (no credit needed), one per
garage car, "à challenger versus qui est en production"; they replace the bodies built from the drawings. This
supersedes the notes above on `design.py`, `shapes3d.py`, `car_shapes.gd`, `_show.png` and `Garage.ao` (all removed).
- `tools/cars/models/<id>.glb`: his files, untouched (not in the game: `.gdignore`). `tools/cars/prepare_models.py`
  makes `cars/models/<id>.glb` from them: bumpers, splitters and front corner intakes in the car's paint ("no black
  bumpers"), softer glass, and Roadster, Dune, Scamp open again, Rail as a tube frame (`OPEN`: cockpit, seats,
  screen, hoop or cage). Change a car there, not in the output.
- `View3D.make_car` puts `shaders/car_body.gdshader` on it: matt paint times its baked shading, stripes
  and the number roundel (`View3D.LIVERY`; the digits are `cars/numbers.png`, from `tools/cars/race_numbers.py`).
  Stripes are white, dark on light paints (`stripe_for`).
- The garage and menus show the same cars: `tools/cars/pictures.gd` photographs them from above into
  `cars/<id>.png` + `_mask.png` (red = paint, green = stripes). Re-run it after changing a model or `LIVERY`.
- **Nothing small standing proud** (Guillaume, 2026-12-23: "lower the car geometry complexity, at least in game...
  Not everything but for example notch's popping headlights"): a metre is ~35 phone pixels in a race. `tidy` in
  `prepare_models.py` takes off mirrors and diffuser fins and shuts the Notch's lamps; hoops and cages are thicker.
  Low pieces stay (handles, vents, slats, pins, exhausts, wheel nuts): the first pass dropped them too and he said
  "Keep the low elements, the pb is the ao and it does not affect the flat". 3D edges are smoothed (`msaa_3d`, 2x).
- **Baked shading**: `bake` in `prepare_models.py` replaces the models' own. Shading lives at the corners, up to
  30 cm apart, so a small contact shadow smears into a blotch: only big shapes cast it (body, roof, arches, wheels,
  ground), corners hidden inside another piece are left out, and a piece on a panel takes the panel's tone.
- About 8,000-16,500 triangles a car with its wheels; Godot's import adds lower levels of detail.
- **The look of the circuits** (2026-12-23: Guillaume pointed to Circuit Superstars for its "mechanics and
  esthetics"; after a first pass with only coloured shade and tree shadows (PR 616): "We are still very far from the
  style of the other game, please keep iterating"; after PR 617 on one circuit: "I like the harbor hook. Design.
  Please generalize it to all the circuits"). `Scenery.LANDS` says per theme what stands round the road: the barrier
  (beams on posts, snow-capped or not, or a dry stone wall), tyre stacks at the slow corners, what grows (woods,
  cacti and sandstone, heather, snowy conifers, blue ice and crags) and snow banks; nothing is planted where it would
  hide road from the race camera (`_hides_road`). `World.THEMES` has the colours: earth verges, kerbs red or `kerb2`,
  `sun` (a low sun), `shade` (the colour share the shade keeps, `View3D._tint_shade`: sunlit ground keeps its 2D
  colour in both renderers). `View3D.RICH_GROUND` gives the ground patches and grain, `_build_air` darker corners.
  A new theme needs an entry in both tables. Looks only: walls, grip and track limits are where they were. Shapes are
  original: that game is a style reference only.
- **The road is matt** (Guillaume, 2026-12-24: "the tarmac is too shiny. Was it an illusion with the car smoke, or is
  it shiny?"). Nothing on it reflects light; bright flecks in the tarmac, warm light shafts sliding over it and thick
  white smoke made it look so. All three are gone or thinned: don't bring them back.
- **Menu motion is the car's** (Guillaume, 2026-12-24: "Don't keep the sliding stripes. Only the car rotating, then
  the car leaving the screen in a whoosh to choose the circuit"; the stripes between screens and a turning 3D car
  in the garage, PR 619, lasted a day: "Keep the cars from the top in the garage and selection"). At rest a car
  is flat from above, nose right. The turn is only the main menu's car carrying over ("Transition should be a very
  slight turn from the home menu"): it moves from its pose there to its place in the garage, 16 degrees, in step
  with the stripe, and back again (`Carousel.from`, `Home.from`). Flips only slide, no turning. In the car pick the
  car drives in from the left. The cars sit on `Carousel.stage`, under the text and over the stripe, never clipped.
  Race / Score Attack on the main menu, and the main button in the garage and car pick, send the car off the
  screen first (`Game._press`, `DriveOff`, 0.36 s, straight along its nose with no roll back, the wind gusts); `_on_action` then runs. The accent stripe behind it all
  never cuts ("keep the stripes animated as well, but continuous from one screen to the other"): `Stripe`
  (`scripts/stripe.gd`, replaces `HeroBand` and Home's own band) keeps one shared state, so each screen's stripe
  starts where the last one was and eases to its place, its wind streaks blowing on; on a screen with no car or
  circuit it thins away (into a race the car no longer drives off: the intro below). The stripe is the car's paint, but dark grey
  behind a white car and light grey behind a black one (`Garage.stripe_for`, Guillaume, 2027-01-01). Every menu highlight
  follows it ("The orange default color is still used in the menu instead of the car highlight. Chase the last
  occurrences"): `Ui.button_fill` for solid buttons, `Ui.accent_mark` for bars and marks, `Ui.accent_on_page` for text (the page's
  ink for those two cars: grey text looks disabled). Never `Ui.accent` in a menu: that is the race HUD's, white for
  those two ("Switch to white"), with a dark edge on the minimap and the wheel's top marker, where it meets other white. Text and buttons change at once. Tests that tap those buttons set `drive_off = false` or wait.
- **The way into a race** (Guillaume, 2026-12-24: "transition into a pre race animation instead of just starting the
  car ... a 3d transition into a driving car in the selected circuit"). `Intro` (`scripts/intro.gd`), one shot with no
  cut, 3.6 s to the countdown: the car pick's text goes, its flat car shrinks as the camera pulls up from it, the page
  fades to the circuit rushing by, the 3D car takes over once it is as small as in a race, and the camera sweeps wide
  round it (`Intro.PATH`) as it slides to its grid place, into the race's view during the "3". **The camera never goes
  nearer than the race's, nor low** ("the camera does not get too close to the car or the road itself", 2026-12-25: the
  models and the ground are made for that distance; `game_test` checks it). Any tap or key skips it. Only from the car pick
  (`Game._into_the_race`): Restart, Race again and the tutorial start at once. While it runs `Game.state` is "intro" and
  `View3D.intro` moves the camera: the ground picture then covers the wedge the camera sees
  (`_place_intro`), at the race's own size, so no texture is made or resized as the race takes over.
  **Never use Godot's 3D particles** (`CPUParticles3D`, `GPUParticles3D`): the intro's tyre smoke once was some, and on
  Guillaume's phone a puff could fill the screen with solid green (0, 255, 0), standing at the rear tyres' depth: the
  ground cut off in a straight line, the car's nose gone (2026-12-25). It can't be seen here (desktop is fine). The
  intro's smoke is the race's own (`Effects`, flat on the ground). `Sky` / `BG_SKY`, blamed first, stays out too.
  `tools/probe/intro.gd` takes its pictures.
- **Baked light** (Guillaume, 2026-12-24: "I want you to bake landscape lighting to make it beautiful"). The light on
  the ground is path traced offline, per circuit and way round, from the scenery the game really builds, and the game
  reads it from `light/` (`scripts/bake.gd`): `<id>_sun.webp` (soft sun shadows, plus the lie of the land beside the
  road: a shallow ditch, a bank up to the barrier, swells in the grass, all light only, nothing moves), `<id>_sky.webp`
  (the shade: darker in the woods and at the foot of things, coloured by what is near) and `<theme>_kinds.png` (how open
  each corner of a tree or rock is, in the vertices' alpha). The sun is lower than before (`World.THEMES` `sun`) and
  warm (`Bake.SUNLIGHT`); at night the same shadows are the moon's, faint.
  - Nothing casts a live shadow (cars and people: `CarShadow`, below); what stands low takes the trees'
    shade from the ground's bake (`lit` in `Bake.LAND`). **Never a second light with shadows**: the phones' renderer
    draws the whole scene once more for each, even what it doesn't light. Bridges, jumps and tunnels' floors are lit live, tinted to match (`Bake.sun_tint`).
  - **Changed a circuit, `Scenery`, a theme's colours or its sun? Bake again** (tools/light/bake.py's first lines say
    how: export, bake, `import_settings.py`, `--import`; ~30 s a circuit on four cores). `tests/light_test.gd` fails
    until you do (it compares `Scenery._fingerprint` with `tools/light/scenes.json`). `--unbaked` shows a circuit
    without its bake; `tools/probe/light.gd` takes pictures. Look knobs that need no new bake: `Bake.SUNLIGHT`, the
    theme's `shade`; `DEEPER`, `BOUNCE` and `relief` in bake.py only need `--compose`.
  - Night must not change where things stand (a lamp takes a tree's place, the other trees stay): one bake, both.
  - The phones' renderer does its sums on screen (sRGB) colours: go through `share()` in the shaders.
- **A light of its own for every circuit** (Guillaume, 2026-12-26, on Circuit Superstars' "atmospheric lighting": "What
  can we do in that regard that is cheap at runtime"; Harbour Hook first, then "Yes, and every circuit").
  `World.MOODS`, by circuit (its dirt version has one too), goes over the theme. `canopy`: the share of the lap in the
  shade of tall trees that only the bake sees (`canopy()` in bake.py), so more shade costs nothing in the game; leaf
  crowns hang over the road, other kinds (`casts`: pines on snow, acacias in the desert) stand beside it, and none falls
  near a bridge, which is lit live. `sunlight`, `shade`, `glow`: its light's colours. `clouds`: soft shadows sliding
  over the map (`Bake.CLOUD`, one texture read; by day only). A new circuit needs its own entry.
- **Denser vegetation** (Guillaume, 2026-12-24: "How about denser vegetation"). Trees stand 5 m apart (was 6.2) in
  bigger woods, and an undergrowth (`LANDS` `under`, `green`, `bare`: bushes, ferns, tall grass, agaves, heather, small
  snowy firs) fills the ground between them up to the barrier. Thousands of plants a circuit, so keep each kind under
  ~110 triangles. What pays for it: scenery casts no live shadow (it is baked).
  `tools/probe/light.gd` prints draw calls and triangles: stay near 250k and 200 calls, day and night.
- **Smooth on a phone** (Guillaume, 2026-12-26: "It's a bit laggy"). The rivals' planner took 4-10 ms of a desktop
  frame, every other frame: it now thinks on another core (`Drift.aside`, on in the game where there are threads, so not
  in the browser; tests keep it off, so races repeat). `Drift._choose` may only read what doesn't change meanwhile
  (`_still` copies the car). Anything drawn many times over goes in one mesh: each `draw_polygon` is a draw call (the
  night's lamps were 3,000 of them). The 3D is drawn at most `View3D.MOST_ACROSS` px across.
- **Plants shaped like Tether Rally's** (Guillaume, 2026-12-25: "a little bit of simplified geometry", keeping "the
  current lighting and the vegetation density"; he passed on round cauliflower lumps: "take inspiration from tether trees
  shape"). Broad trees, acacias, scrub, heather and bushes are gem-cut (`Scenery._gem`: big flat faces, one tone each),
  conifers folded paper skirts with a wavy hem (`_conifer`); both follow `tether-rally/scripts/world_view.gd`. No leaf
  sprays. Places are as before and sizes nearly so, so the ground's bake stands; a changed shape needs only `--kinds`.
- **The cars roll** (Guillaume, 2026-12-25: "now that we are full 3d the car could have some visible rolling").
  `View3D.Lean` puts each car's `Body` on springs: it leans to the outside of the bend, tail down as it pulls, nose
  down as it slows, and swings a little past before it settles; the wheels stay flat on the road. Looks only, read
  from the car's change of speed; the handling knows nothing of it. `Lean.CLASSES` has each class's roll per g, spring
  speed and lift (buggies and pickups roll most, tarmac cars least), more than real so it shows from the race's
  camera. It runs on the race's clock, so a pause holds it. `tools/probe/roll.gd` films it.
- **The cars stand in the scenery's light** (Guillaume, 2026-12-26: "the cars seem fake: color too flat and to vibrant,
  no shadow cast on them ... keeping low runtime cost"). By day `car_body.gdshader` works out a car's light as the ground
  does (`Bake.set_car`: the circuit's `shade`, `sunlight`, baked sun and sky, clouds), at each point where the sun's ray
  through it meets the ground, so tree shadows drape over the bodywork. Bright colours ease off instead of clipping to
  one flat tone; `VIVID` and `BRIGHT` calm the paint (night too); the shade is 15% lighter than the road's so a car
  stands out. No extra light or shadow pass. Still matt. `tools/probe/car_light.gd` takes pictures.
  At night (same day, after build 1585: "Don't see the car color change ... At night") a car stood lit as if by day:
  its own glow had the light map at its brightest all over it. The glow is lower (`Night.CAR_GLOW`) and the body is lit
  by the lamps and headlights from above (`NIGHT_LAMPS`) and by a blue moon (`MOON`) with the trees' baked shadows in it.
  Not darker than this: "Cars too dark at night" (2026-12-16).
- **The menu's flat car becomes the 3D one without a seam** (Guillaume, same day: "be careful to keep the menu game
  transition seamless. With the car no[w] rocking there can be some jitter"; the 3D body leaned up to 14 degrees under
  the fading flat car). Until `Intro.LEAVE_AT` the 3D car stands level (`Lean.rest`) and wears the flat picture's own
  colours (`menu_look`), and the flat car's shadow goes before the car does (`drop` in `car_paint.gdshader`); by
  `Intro.LIT_AT` the circuit's light has come over it. Changed the menu's car shader or pictures? Match `flat_col`.
- **The cars' shadows are traced offline** (Guillaume, 2026-12-31: "Improve the car shadow, mainly in menu (should be
  perfect) but also in game (with a performance tradeoff in mind)"; the menus' was the picture's outline shrunk and blown
  back up, in steps; the races' came from a coarse live shadow map). `tools/cars/shadows.py` flattens each 3D model along
  many rays of light and averages them into `cars/shadows/`: sharp at the tyres, softer the higher what casts it, light
  under a wing, and the dark where the car hides the sky. `scripts/car_shadow.gd` has the light's angle and softness.
  **Changed a model? Run it again** (`xvfb-run -a python3 tools/cars/shadows.py <id>`, ~4 s a car).
  - Menus: one light, fixed on the screen (`CarShadow.LIGHT`). A picture holds the shadow at the main menu's angle and at
    the garage's, and the car's turn between them fades from one to the other. Another angle needs its own picture.
  - Races: one flat sheet a car (`CarShadow.sheet`), 25 ways round for the sun, two reads. It takes away only the sun
    that reaches that spot (`left`), so in a tree's shade the two shadows meet without a darker patch; in a jump it stays
    on the ground (`lay`). Every circuit's `sun` must stay near `CarShadow.THROW` metres a metre. People's are stamped
    into one picture a group when the circuit is built. Cars no longer shade each other's bodies.
  - The sun still has `shadow_enabled` with nothing to cast (`_share_sun`): the phones' renderer adds a plain sun before
    gamma and one with shadows after it, so turning it off darkens every circuit.
  - `tools/probe/menu_shadow.gd` and `tools/probe/car_shadow.gd` take pictures.
