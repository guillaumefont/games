# Notes for coding agents

Poudreuse (working title) is Guillaume's 3D ski game for phones, started 2026-12-20 from his voice
notes: "a 3D game where you ski down slopes in third-person view; single-touch controls where
touching left/right steers the skier; a 3D ski domain that the player discovers bit by bit by
completing challenges". Platform not decided yet: Android and web builds today like the other games;
iOS later. Godot 4.7, portrait (720 x 1440 base, `expand`). English UI, French place names.

Guillaume's first feedback (2026-12-20), all in place since:
- "a camera much further from the character" (then higher still, see below).
- "progressive controls: finger in the middle goes straight, the more on the side the more it
  turns": `Game.steer_at` (dead zone `DEAD`, full turn at `FULL`); the skier's steer is a float,
  and the pull back to the fall line fades as the steer grows.
- "téléskis ... teleported from the bottom of the mountain to the top": two lifts up the side
  walls (`Domain.LIFTS`), a 5 s ride (`Game.LIFT_TIME`) on a chair, then the summit plateau.
- "choose the challenge by entering a slope, between two posts": every piste starts at
  `Domain.START_Z` behind a start gate (`World.refresh`); going through an open one starts its
  Run (`Domain.gate_crossed`). The skier free rides otherwise (state FREE).
- "the whole field a bit like a toy": glossy plastic materials (`World.toy`), knobbed posts
  (`World.knob_post`), fat smooth firs, colourful chalets, a big-headed toy skier. No bloom.

Guillaume's second round (2026-12-20, after trying build 1003: "not good enough"):
- "even higher, I want to feel the slope, this is too flat": the mountain is steep (rise 0.62 +-
  0.2 per metre, 23 to 39 deg, `Domain._profile`); the camera sits 17 m behind and 21 m above
  the skier and looks down past them with a level horizon (`CAM_*`, `LOOK_*`), so the slope is
  seen dropping away. Drag raised (`Skier.DRAG`) so top speed stays ~90 km/h; carving quicker.
- "the main driver of the game is slalom ... slalom, giant slalom, super-G, downhill; some are
  by speed, some are about trajectory" and "the line is controlled by the gates you put" and
  "sometimes challenges do not have gates, just going down as fast as possible": every piste is
  a race (`Domain.DISCIPLINES`: slalom, giant, superg, downhill, descent = no gates). What a
  missed gate costs "depends on the challenge" (`rule`: count, clean, penalty, time).
- "slopes with bumps, jumps": `jumps` (kickers with a lip: the skier flies, `Skier.air`) and
  `moguls` stretches per piste, in `Domain.features`; no gates near a kicker.
- Mood reference he likes: the game Grand Mountain Adventure (open steep mountain, high camera).
  Use it for feel only, never copy its look or content.

Third round (2026-12-21, on a call): "start building a mountain, forget the slopes for now, and
show me the results". The app now opens on the mountain on its own (`scenes/main.tscn`,
`scripts/mountain_view.gd`); the ski prototype is behind SKI PROTOTYPE (`scenes/ski.tscn`, Back or
Esc on its map returns).

- `scripts/mountain.gd` (`Mountain`): node-free, one fixed mountain, a 10 km tile. Shaped by
  Guillaume on 2026-12-21: "expand so you can find a lot of places to put ski slopes", "a mountain
  cirque, with mountains all around", "you will be able to cross a mountain to go into the next
  valley", then "too circular, it's supposed to be the end of a valley, with a valley entrance".
  So: the head of a valley. A horseshoe crest (`CREST`) round the back (-z, main summit
  ~3 km above the floor) and down both sides, lower towards the front; spurs (`SPUR_ROOTS`)
  reaching into the valley and leaning down it, splitting its sides into bowls; the cirque floor
  at the back with the village (since the station layout); the valley floor (`axis`, a gentle
  bend) falling to the entrance at the front edge past the lake (`lake_level` follows the floor); `cols`
  (`COL_GAPS`: left, back, right) are passes with a skiable trough down both sides along
  `col_dirs`. Ridges are segments, each a long steady slope (15-30 deg) under a steep crest,
  domain-warped, ridged noise up high. Next step for "the next valley": make the tile a cell of
  an endless world (crests on shared borders hashed from cell coordinates so neighbours match)
  and load the neighbour through a col.
  Then (2026-12-21): "forget the randomly generated mountain. The mountain should be carefully
  hand drawn by you, so that it's always interesting, well structured, it's a static mountain".
  No seeds any more (`STATIC` only seeds the fixed fine noise; NEW MOUNTAIN is gone). Crest,
  spurs (`SPURS`), cols, village and lake are placed by hand, and the ski bowl round the village is
  drawn as terraces (`SKI_BANDS`: [fraction of the way from the village to the crest in that
  direction, height above the village]): green apron, blue band, mid bench, red band, upper bench,
  black faces, top bench under the rock walls, like a real station stepping up. `_ski_bowl`
  replaces the raw terrain there (fading out on the open side and at the crest, `_crest_r` gives
  the crest distance every 5 deg) and stands `SKI_SPURS` on it as ridges between the sectors.
  `piste_level` says which piste colour a slope suits (green 6-17, blue 17-24, red 24-31, black
  31-40 deg).
- `scripts/mountain_view.gd`: a toy diorama on a plinth cut like a cake (snow, earth, rock layers
  following the surface), smooth snow with blue hollows, rock in toy strata, firs as one
  MultiMesh, chalets and a church, a frozen lake, cotton clouds. Drag turns/tilts, pinch or wheel
  zooms, it turns by itself after 3 s idle. Orange flags mark the cols. SKI ZONES swaps to a copy of
  the terrain tinted by `piste_level` (slope read over ~120 m). The height grid, terrain colours
  and trees are built row by row on WorkerThreadPool (about 1 s on 4 desktop cores). Update button as on the map.
- `scripts/resort.gd` (`Resort`) and `scripts/station_plan.gd` (`StationPlan`): the ski station
  drawn on the Mountain. Guillaume (2026-12-21):
  "lay out like twenty ski slopes ... staggered so they don't all go from the top to the bottom
  ... some very steep, some quite wavy ... inspiration from real ski station maps", "be sure you
  can easily go from one side of the station to the other", then on the first layout: "at the
  bottom there should be a village; no ski station where all slopes join the same single point;
  very strange to have slopes on the open side of the valley; usually it's an arc from left to
  right where all the slopes are displayed". So the slopes fill the cirque's arc (left wall, back,
  right wall) above the village on the cirque floor (`Mountain.village`, `VILLAGE_RADIUS`).
  Since the static mountain everything is drawn by hand in `StationPlan`: stations in rings on the
  terraces (five bases round the village's edge, walking through the village links them; four
  mid stations on the first bench; Aiguille and Dôme on the upper bench; Crête, Glacier and
  Balcon on the top bench) and each piste as a few control points. `Resort.LIFTS` go base -> mid
  -> top per sector; `PISTES` [name, from, to, style] end at different bases and mids, some cross
  to the next sector (that is how you cross the arc). A piste's control points are rounded
  (Chaikin), resampled every ~10 m and laid on the snow, the profile groomed (smoothed over
  ~150 m, never rising), its colour from the steepest 300 m. To change the layout, edit
  `StationPlan` and check it with `tests/resort_test.gd` (no piste climbs more than 30 m on the raw
  snow, rings, network) and `tests/ride_test.gd`. `reachable` walks the network.
- The viewer draws the station like a piste map (`_resort_layer`): ribbons in the piste colour
  with numbers (fixed-size Label3D), lifts as dark cables on yellow pylons with stations (red for
  gondolas). PISTES toggles it.
- `tests/mountain_test.gd`, `tests/resort_test.gd`, `tools/mountain_shots.gd` (screenshots from several angles).

Fourth round (2026-12-21): "now I want to ride on those", then "I don't want to pick a slope. I
want to roam in the station, all slopes available, and challenge starts when I cross flags" and
"don't bother with slalom poles from now". SKI on the map (it replaced SKI PROTOTYPE; the old
prototype scene still exists for its tests) drops the skier off the village's gondola:
- `scripts/station.gd` (`Station`): the whole station as terrain for the `Skier` (duck-typed like
  `Domain`: height, grad, normal, tree_hit, bounds, stand_up_point). Each piste's line resampled
  every 4 m with a groomed profile (smoothed over ~150 m, climbing at most `MAX_RISE`; where it
  meets a piste laid before, eased over `PIN` m onto that one's snow so crossings agree; a line
  that climbs into its end station is cut at its low point), flat across `HALF_W` m either side,
  blending into the mountain over `EDGE` m (nearest line wins, weights 1/d^2). Firs from the
  Mountain's forest per 9 m cell, never on a piste or under a lift. `starts`: each piste's start
  flags stand where it has left the pistes it shares a station with. `crossed_start`, `finished`.
- `scripts/ride.gd` (`Ride`, built by `MountainView.ski()`, which hides the map's layers and sets
  haze and shadows to ski scale): detailed snow (4 m grid), firs and coloured edge poles in 64 m
  chunks streamed round the skier on WorkerThreadPool; beyond ~380 m the map's own terrain and firs,
  sunk under the detailed disc by a vertex shader (`FAR_SHADER`). Start flags with the piste's
  number and name; through them a timed race starts (chip and clock, a FINISH arch at its end,
  lost 1.5 s after leaving the piste by 70 m), the result on a card that fades (best time per
  piste this session). Lifts drawn at ski scale; ski within 30 m of a bottom hut to be taken to
  the top (not during a race). On a piste's flats and in the village the skier skates up to 32 km/h
  (`skate`); `Skier.FLAT`: on flat snow the skis turn freely (no fall line to come back to). Steering
  and chase camera are the prototype's. ✕, Esc or Back return to the map.
- Guillaume on build 1011: "a more toy-like vibe, right now the skier is lost in the immensity of
  the mountain, feels slow", then on 1012 (a bigger skier): "I was talking about the scale, not the
  look of the player". Builds 1013-1015 shrank the station 3x round the skier (`ToyScale`); on
  1015 he asked to "rollback the ratio skier/mountain": gone again, the skier is life size on the
  life-size mountain. (Speed feel: see the sixth round.)

Fifth round (2026-12-21, on build 1015):
- "I want the skier to look like a realistic skier": `SkierBody` is a jointed person (~1.8 m):
  skis, boots, legs (two-bone IK, knees forward), pelvis, torso, helmet, goggles, arms (IK) and
  poles. `pose` sets the joints each frame: crouch with speed, the whole body inclined into the
  turn and the upper body counter-rolled (angulation), pole plant on a new turn, `stride` for a
  skating push, spray off the outside ski when carving.
- "I want to feel the snow when I'm turning": spray scaled by how hard and fast the carve is,
  wider scraped tracks (`_lay_tracks`, `dig`), short phone buzzes while the edges bite
  (`_carve_feel`).
- "when there is no slope I can alternate left right to skate": `Ride.skate_by_hand` (a switch
  from one side to the other within `SKATE_GAP` s on gentle snow is a push of `SKATE_KICK`). The
  player's `Skier.min_speed` is 0 (it can stop); the bot keeps the old automatic `skate`.
- "no menu, start on a flat patch at the top of the mountain": `MountainView.autostart` (tests and
  tools set it false) opens straight onto the skis, `Ride.start_on_top` stands the skier still on
  the highest station's platform. MAP (top right) shows the map with CHECK FOR UPDATES and SKI.
  `Station.platforms`: every lift station stands on a flat platform (`PLATFORM` m).
- "the cirque is too regular, add lobes to a bigger cirque", "make the mountain higher": the tile
  is 14 km, the crest zigzags (spur roots near, lobe backs far, summit ~3350 m), the terraces
  follow it (crest distance smoothed +-10 deg) and `Mountain.LOBES` scoop five combes of different
  sizes into them, spurs (`SKI_SPURS`) standing between.
- "add transversal ski slopes, from one lift top to another ... staggered lifts" and "overall the
  slopes should be more dense": `StationPlan` now has 19 stations, 14 lifts climbing each sector in
  stages (base -> mid -> upper -> top), 36 pistes, the last five traverses from a lift top across
  to the next sector. Laid out in (fraction to the crest, angle) and the control points nudged by
  a small search until no line climbs (scratch tooling, not in the repo), then written as
  coordinates.
- Since the hand-drawn station the bot must ride every piste clean (`ride_test`).

Sixth round (2026-12-21, on build 1016):
- "when on the flat patch I can't see where I'm supposed to go": `Ride._signposts` puts a
  signpost (number, name, arrow, in the piste's colour) where each piste leaves its station and
  chevrons on the snow every 22 m down to its start flags; `start_on_top` stands the skier beside
  the top hut facing the easiest piste from there, its name called out.
- "descending a slope requires no skill whatsoever, make the slope more challenging" (Station
  domain only, `Skier.skill`; the old gate prototype's `Domain` keeps its forgiving physics and
  its tests): edges hold `GRIP` m/s^2; asking more skids (scrubs speed: the way to slow down);
  asking `CATCH` x the grip above 54 km/h for 0.3 s catches an edge (a fall). The steep parts of
  blue/red/black pistes have rollers (`Station.ROLLS`, never high enough to climb, only where a
  piste runs alone), the legs soak up crests to `ABSORB` g, beyond that the skier flies; landing
  harder than `LAND_HARD` after more than `LAND_FLIGHT` s in the air is a fall. (Build 1017 also
  failed a landing with the skis across the fall line: wrong, the skis always point where the
  skier goes, so a traverse counted as a bad landing; Guillaume: "I keep on hitting bad
  landing". Removed.) Falls last 2.2 s and stop
  the skier. Soft snow off the pistes (`Station.depth`, 0.32 m powder vs 0.05 m packed) holds the
  skis back. The bot checks its speed before rollers by skidding (`BOT_ROLLERS`).
- "I want to feel the thickness of the snow, and I want the skis to push it on the side": the
  trace is a trench (`GROOVE` cross-section: two ski lines in a floor, walls, a berm each side),
  wider and deeper in powder, shifted and widened to the outside in a turn, laid on the drawn
  mesh (`mesh_height`); the skier sinks into powder; a powder plume at speed off-piste. On 1017
  ("I see big rectangles when I should see a nice trace") the separate pieces became one
  continuous ribbon: a cross-section every 0.7 m, joined in blocks of 96 (`_lay_tracks`,
  `_build_track_block`, a ring of 48 blocks). Grain and glint specks in the snow shader removed
  (they read as rectangles). The skier keeps an athletic stance (knees bent even when slow),
  tucks in the air and sinks on a landing ("my skier is straight up").
- "the impression of speed is low. and remove the wind traces it seems fake": wind streaks gone.
  The snow shader (`SNOW_SHADER`) adds grain, glints and the groomer's corduroy along each piste
  (chunk UV = piste direction) so the snow rushes under the skis; the camera drops from 11 m
  behind / 12 m up to 7 / 5.5 m at speed with a slight judder (more on rollers and in powder);
  FOV up to 82; `PACE` 1.25.
- `tests/skill_test.gd`: edge catch, skid slows, bad landing, rollers by level, powder depth,
  signposts and chevrons at the start, no wind streaks.
- `tests/ride_test.gd` (bot from every piste's flags to its finish, the scene: SKI, steering,
  race start/finish, lift, back), `tools/ride_shots.gd` (screenshots of a ride).

## Code

- `scripts/domain.gd` (`Domain`): the mountain as data, in metres. x across (left -, right +),
  z down from the summit (0) to the village (1400), y up. The terrain is a function (`height`): a
  steep long profile (23 to 39 deg), side walls past |x| 300, bumps off-piste, each piste a smooth
  groomed trough with its jumps and moguls. `PISTES` holds the pistes: control points `[z, x]` of the centre
  line (Catmull-Rom, sampled every 2 m; pistes are functions x = f(z)), width, level, challenge,
  and `unlocks`. Race gates are placed from the centre line in `_place_challenge`.
  Trees: one candidate per 11 m cell, hashed (`tree_at`), never within 5 m of a piste's edge;
  collisions look up the 3 x 3 cells around the skier, no list needed.
- `scripts/skier.gd` (`Skier`): physics, node-free and deterministic at 60 Hz. One input, steer
  -1/0/+1; +1 is the skier's right, which is -x when facing down the slope (heading 0 = +z,
  heading grows to +x). Carving turns up to `TURN` rad/s and costs speed (`CARVE`); hands off,
  the skis come back to the fall line (`RECENTER`): that is what makes one-finger steering easy.
  Gravity along the skis, snow friction, air drag (top speed ~85 km/h on the steep part). A tree is
  a fall (`CRASH_TIME`), then the skier stands up on the piste's centre line.
- `scripts/run.gd` (`Run`): one race (gates crossed between the poles, streaks, penalties, a
  clean run ends on the first miss, the finish at the piste's last z), `passed`, `lost`, `total`.
- `scripts/progress.gd` (`Progress`): open pistes, met challenges, best times; JSON in
  `user://poudreuse.json` (saved by `game.gd`).
- `scripts/bot.gd`: aims a little inside the next gate, or at the centre line ahead; progressive
  steering like a finger. Tests and tools.
- `scripts/world.gd` (`World`): the 3D mountain from the Domain: terrain chunks (5 m grid, vertex
  colours: groomed pistes whiter, world-space snow texture for a sense of speed), fir trees as
  MultiMeshes per 100 m band with a visibility range, piste edge poles in the piste's colour,
  stations and village chalets, sky, sun, depth fog, and **cloud banks over closed pistes** that
  lift when a piste opens (`reveal`). The run's gates, snowflakes and START/FINISH banners are in
  `course` (`set_course`).
- `scripts/skier_body.gd`: the skier from simple shapes, posed on the slope, leaning into turns,
  crouching with speed, tumbling on a fall, snow spray while carving.
- `scripts/map_view.gd` (`MapView`): the home screen, the domain from the valley (summit on top,
  +x right) with a baked hill-shade and forests; open pistes in colour, closed ones dashed under
  clouds that fade when they open. Tap a piste for its card, PLAY to ski it.
- `scripts/hud.gd`: run overlay (piste or free ride, challenge progress, speed, pause, the steering
  gauge, callouts), the result card (MAP / TAKE THE LIFT) and the pause card.
- `scripts/game.gd`: the scene. States MAP (home), FREE (free ride), RUN (a challenge), END, LIFT,
  PAUSE. Map -> SKI THERE (above a start gate) -> through the gate -> run -> result -> lift ->
  summit plateau (`Domain.SPAWN`, z < 0) -> another gate. Reaching the village free riding takes
  the lift too. Touches: the newest finger held decides the steering. Third-person camera: behind the skis, swinging round at `CAM_TURN`, looking at the snow
  `LOOK_AHEAD` m ahead (so the slope, not the sky, fills the portrait screen), kept above the snow.
  `POUDREUSE_AUTOPLAY=1` lets the bot ski; `POUDREUSE_NOTCH=<px>` fakes a notch.
- `scripts/ui.gd`: Inter font weights (FontVariation keyed by `name_to_tag("wght")`: a plain
  `"wght"` key is ignored by Godot 4.7), buttons, cards.

## Lighting (compatibility renderer)

Snow is nearly white, so light clips fast: ambient 0.1 (colour source), sun 0.58 from the side
(so steep slopes and bumps keep some shading) and groomed snow at 0.9-0.98 keep the slope from
burning to flat white. Above ~0.15 ambient everything clips.

## Self-update (Android)

The map has Zinc's update button (Guillaume, 2026-12-20: "add such a button"), in
`scripts/updater.gd` (`Updater`): CHECK FOR UPDATES only reports; then UPDATE TO BUILD n restarts
into a pack for the same shell, opens the APK download for a new shell, or reloads the web page.
Hidden in store builds.

Same scheme as the other games: `scenes/boot.tscn` (`scripts/boot.gd`, settings `[poudreuse]`
stamped by CI) is the main scene and must not use any game class. Avoid needless edits to
`project.godot`, `export_presets.cfg` and the updater (they make a new shell, so installed apps must
reinstall).

## Tests and tools

- `tests/domain_test.gd`: pistes run downhill all the way, no tree on a piste, race gates on
  their piste, the unlock chain reaches every piste, no cliff.
- `tests/play_test.gd`: the bot meets every challenge and opens the whole domain in order; same
  inputs same run; steering direction; recentering; half vs full steering; speed range; falls;
  hands-off fails the slalom; every start gate reachable from the summit; saves.
- `tests/controls_test.gd`: real scene, `root.push_input(e, true)`: map taps, SKI THERE, progressive
  steering, two fingers, the start gate, pause, Esc, the lift, the update button.
- `play_test` also checks the kickers send the skier flying.
- `tests/update_test.gd`: the updater.
- `tools/balance.gd`: bot times per piste. Run it after any change to physics, pistes or limits;
  time limits are set from it (a fair player beats the bot by going straighter).
- `tools/shots.gd`: screenshots of the map, a run and the reveal, with physics stepped ahead so it
  is fast under software rendering:
  `xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path . --script tools/shots.gd -- out_dir [piste]`
- `tools/icon.py`: the icons (Pillow).
