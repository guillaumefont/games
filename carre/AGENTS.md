# Notes for coding agents

Carre (working title) replaced the ski resort game Poudreuse (PR 591, left as it is) on 2026-12-22.
What Guillaume asked for, mostly on a voice call:

- "Scratch the whole mountain thingy, just build one track, one freeride track, and a single rider going
  down, for now", with "the feel of the deep snow" and of carving; ski cross as the idea (rollers, jumps,
  banks). What they like in games: the feel, the trajectory, the feeling of a ride.
- Controls: thumb at the bottom of the screen, "positional, not relative", "progressive, not binary";
  middle = straight; lifting it jumps, by the terrain (hop on the flat, air at a lip); no steering in the
  air; no brake.
- "Switch to snowboard." Regular stance (left foot in front), so a right turn is toe side and a left turn heel side; one carved line.
  "An option for goofy versus regular": a button on the map screen, saved; a goofy body is the regular one mirrored.
- "Tell the player what to do as they do it. Not tell them upfront and then wait for them to do it": no cards, no demonstration
  (`Roam._learn`, `RoamHud._say`).
- From Poudreuse, still true: no wind streaks, no blocky specks or rectangles in the snow, a high camera, a feel of slope and speed,
  a realistic rider with bent knees, no menu, one static mountain drawn by hand, challenges start by riding through flags, start on a
  flat patch at the top, see where to go, left/right to skate on the flat.
- 2026-12-26: "I want something that looks like grand mountain thingy (Grand Mountain Adventure). I want to be able to roam the mountain",
  and "be ambitious in the mountain detail, the physics simulation, everything". It is a mood reference: nothing of it is copied.
- 2026-12-27: "Remove the ski cross mode altogether." The game began as a cross track (races of four, a lesson, an online relay); all of it
  is gone from here. It is in the history, and in PR 601. Don't bring it back unasked.
- 2026-12-28: "The concept of avalanche removed" (it is in the history; don't bring it back), "the camera should be further up", and getting on a
  lift "should happen under the roof of the ski lift, so you don't have to do something neat": no boarding animation.
- Our picks, not confirmed: medals, three other riders about. (Lifts open one after the other since 2027-01-02, see "Lifts to unlock".)

## The mountain

- Coordinates: +x right when looking down -z, y 0 about half way up; the village at (-330, -800), the summit at (-380, 1214). The map looks from the south, so +x is on its left; heading and turns are positive to the right.
- `tools/mountain/plan.py` is the drawing: ridges, valleys, runs, lifts, jumps, in metres. `tools/mountain/bake.py` (needs numpy, scipy,
  numba, pillow) stretches a surface over it, erodes it, lays cliffs, lets snow fall, blow and slide, grooms the runs, plants
  the trees and works out the light. `python3 tools/mountain/bake.py --fast` is for a look, `--keep` reuses the
  last erosion (when neither ridges, valleys nor flats of `plan.py` moved), no flags (12 min) is what gets committed: `assets/mountain/*.bin` (lossless WebP and raw) and `mountain.json`.
  After a bake run `roam_test`, then `tools/roam_balance.gd`, and set `Challenges.MARKS` from it.
- `scripts/mountain.gd` (`Mountain`): height, normal, ground (rock, powder, groomed, ice), what stands where. Physics and
  shader read the same quadratic spline; keep `Mountain._wide` and `wide()` in `snow.gd` the same.
- `scripts/rider.gd` (`Rider`): physics at 60 Hz, no nodes, deterministic. Edge -> arc, `HOLD` x load is what the snow holds, more is a slide;
  clean arcs charge, the change of edge gives it back. Snow types, leaving the ground, jumps, flips, falls, trees, pushing along the flat.
  `LEAVE` and `_worth` decide what is an air.
- `scripts/roam.gd` (`Roam`): riding, lifts, map, camera, the others. `Game` makes the scene, reads the thumb and saves.
- A frame has to be cheap in GDScript: a phone takes about five times as long as a desktop. The dent map goes to the graphics card in
  32-cell tiles, only those that changed; `look` chooses blocks again only after the camera has moved; `keen.gd` draws with fewer dots
  when frames come late (its fps shows on the map).
- **A cirque and a peak** (Guillaume, 2026-12-29: "Make the map layout more like a real mountain, not laid out flat one slope along the other. Either
  a cirque, around a mount, probably a bit or both"; on 2026-12-28 already: "fanned out like a real ski station", not "everything in parallel"): the
  village lies on the floor of a cirque, runs come down to it from the west, the north and the east, and lifts go up all round it (`_round` in
  `plan.py`); in the east stands a peak by itself, La Dent Blanche, with runs down every side: to the village, to the lake behind it, round its far
  side to Les Praz. Nothing may take it for granted that down the hill is -z. In `plan.py` `RUNS` holds each run's middle line; the hollow it lies in and
  the ground on both sides are worked out from there. So to move a run, move its line.
- **Nothing regular** (Guillaume, 2026-12-29: "Your shape is too regular. Put a bit of natural randomness in the mix... Get inspiration from real station
  layouts", "cross slopes, staggered slopes etc"; drawn after the piste maps of Méribel and Valloire): crests are jagged and run out into spurs of
  every length, `brooks` in `bake.py` digs branching gullies (kept off the runs, the park and the jumps), rock lies in folded bands. Runs wander by
  `_sway` and `esses`, never at one rhythm; they begin and end at different heights, on a hub (letter) or on another run (`"@Other run"`), and cross.
  Where two meet they must be equally high: `_cross` and `_lay` work that out (`LAID`), `meets` in `bake.py` evens the snow and keeps jumps away.
  A point's third number pins its height. Lifts go up in stages, over L'Épaule and Le Plan. At a crossing `Challenges._on_another` keeps gates, nets
  and flags off the other run, and `tops.gd` puts a signpost where a run leaves another one.
- **The wing is a type of run, not a kit** (Guillaume, 2026-12-29: "Ski vs surf is a menu toggle but wing is a type of run"): the map only switches between
  snowboard and skis. The runs of the kind "wing" in `plan.py` put it on at their flags, whatever is on their feet (`Roam._tasks`), and
  take it off again below. **They are ordinary descents with ramps** (Guillaume, same day: "the para ski should be a 'normal' slope descent,
  but jumps are much higher. The slope should have ramps"), against the clock through gates like the others: never bring back long flights, targets or points.
  Such a run needs room: 1 km or more at less than 35 degrees with straights for the ramps, or it comes down on a dam or in a hole.
- Each run has something no other has, by its kind: `ledge` (cut into a wall, a precipice beside it and no net there; only along a
  crest, where the hill falls no more than the ledge does), `pipe` (a U to ride up), `woods` (parts round clumps of trees, `CLUMPS`: always between two gates;
  whoever rides its line must use `Guide.past`), `stream` (a frozen brook, sheer falls), `hamlet` (chalets both sides, roofs to jump off:
  `Resort._hamlet`), `walls` in the gorge of rock, `cross` (banks, rolls and tables from edge to edge, no trees in it).
- **The cross** (Guillaume, 2026-12-29: "cross runs"; it is wanted again): `Challenges.CROSS`. The three friends line up in bibs when the player comes near
  (`Roam._at_the_gate`), go when the player crosses the flags, and `_race` holds them within reach (`HANDY`, how good each is). Medal = place.
- **La Ligne** (same day: "jump runs"): four tables, each bigger than the last, beside the snowpark, scored like it. `BENDS`: where the ground of the
  three jump lines begins to bend out onto the flat they end on; without it the end was a wall.
- **Télécabines** (same day): a lift in `CABINS` has cabins, `Resort.Lift.cabin`; the rider is inside and not drawn.
- **What a crest hides is not drawn** (`scripts/horizon.gd`): a thread looks how high the ground stands round the camera, one ray a degree;
  snow blocks, woods, and whatever stands in `Horizon.watch`'s roots ask it. Whatever moves by itself needs the meta `moves`. None on the web, none on the map.
  `Woods.look` goes round the blocks a few a frame, far ones four together: all at once was a hitch of 5 ms.
- **No loose rocks, no round heaps of snow** (Guillaume, 2026-12-28: "it's the blueish blobs that I want gone", "not realistic"). The mountain's own
  rock faces stay, and may be bolder here and there.
- **Buildings, chairs and trees have their light baked too** (Guillaume, 2026-12-28: "ski lift gondolas should not cast shadows, but
  buildings and other houses should", then "consider gondola shadows ... it's a bit weird without it", "new trees should be improved with
  pre baked lighting as well"). After `bake.py`, and after moving a building or changing a tree's shape, run them all:
  `tools/buildings.gd` and `tools/trees.gd` (write what stands: everything in the group `built`, every tree), then `tools/mountain/shadows.py`
  (`sun.bin` at 1 m everywhere; `sun_fine.bin` and `sun_where.bin` at 0.5 m in squares of 32 m along the runs and round the buildings,
  Guillaume, 2026-12-29: "précalculés à 50cm puis amélioration incrémentale") and `tools/mountain/trees.py` (`tree_light.bin`: sun, sky and snow on each corner of a tree, whichever
  way it is turned; `tree_stand.bin`: sun at the foot and the top of each tree, open sky round it).
  `bash tools/mountain/light.sh` does all that. Its last step, `tools/stands.gd`, writes how every tree stands
  (`stood.bin`): run that alone after touching `Woods.place` or `kind`. At the start pictures are unpacked in threads; anything slow in a
  `setup` is five times slower on a phone. Run `tools/buildings.gd` under xvfb with
  opengl3: headless, MultiMeshes (the people standing about) have no places. Whatever moves (riders,
  the others, chairs) is on `Figure.LAYER`: one picture from the sun, 80 m across, that the snow shader looks into. Cut-outs laid on
  the snow as meshes of their own never showed on Guillaume's phone (builds 1043 to 1048), though they did here.
- **Shadows get finer as they ride** (`Shades`, same day: "sur une tâche de fond"): a thread works out squares of 16 m at 10 cm round
  the rider, from the trees' shapes, `hills.bin` and `built.bin` (both written by `shadows.py`); they fade in over the 50 cm bake. The
  main thread only hands over one finished square a frame. No threads on the web: it keeps the bake.
- **The forest is thinned** (`tools/mountain/thin.py`, called by `bake.py`; Guillaume, same day, at 15 fps: "we don't need that many
  trees"): only deep in the woods, the edges of runs keep theirs. `Woods.look` picks each block's mesh by distance; only the trees by the
  camera can fade (`discard` is dear on phones). **No tree may be seen to change** (Guillaume, 2026-12-29: "I see tree transitions all the
  time it's distracting"): each shape lies inside the finer one and the shader slides its corners there with distance (`MELT`), light and paint too, all of it
  before the mesh is swapped (`NEAR`, `MID`). A new shape needs corners that land exactly on corners of the plainer one. Far chairs are three boxes (`Resort.PLAIN`). Phones draw with 2x smoothing (`Keen`).
- **The light of the landscape is baked** (Guillaume, same day: "I want the landscape shadows to be baked, including gi for quality"):
  `sun.bin` (1 m) holds the shadows of hills, trees and houses, `light.bin` what slopes throw back onto each other (`all_light`, three
  bounces; times 4, `GLOW` in `snow.gd`) and the open sky. **The sun itself casts no shadow at run time** (Guillaume, 2026-12-28,
  at 30 fps: "remove cloud shadows, bake landscape shadows", "we can do without the lift shadows as well"): with a shadow on, the phones'
  renderer draws all the snow a second time. What moves is in a small picture from the sun (`figure.gd`), and `RiderBody.shine`
  puts the rider in the shade. The sun stands still, in the south-west (`Scenery.SUN`, the same as `SUN` in `bake.py`), or the peak's whole west side would be in the dark; `Scenery.day` only changes its colour, and that of the light thrown back.
- **Snow and trees work out their own light** (`Scenery.SUMS`, `Scenery.shine`), unshaded: the sky's light and the sun's are added as the
  screen shows them, as the old shadow pass did, so the colours stayed. `Snow` is one shader cut four ways (`FINE, EDGE, MIDDLE, DISTANT`):
  put a new detail behind the cut that can show it. `Keen` lowers the resolution all the way before it gives up: a phone shows 60 or 30.
- **Trees are folded paper** (Guillaume, same day: "simplify the trees ... with distant LOD"), three meshes for all kinds in `woods.gd`. **Lift
  stations are modern ones** ("look like proper modern ones"): `Resort._station`, after pictures they sent; a smooth white shell was "inflated instead of realistic"; its glass is
  "glossy but not transparent" (`GLOSS`: a made-up reflection, no maker's name anywhere). The cable runs level through a station.
- **It is the bends that make a run** (Guillaume, 2026-12-28: "even the black one is just steep, you just have to go straight. What makes a
  slope interesting is the bends", crossing the flank of the hill, the trees), and then, once they had some: "beaucoup trop facile", "tu as
  toujours le temps de te reposer". So a run goes nearly straight down the hill, fast, in quick bends one after another. `bake.courses` makes
  that of the lines in `PISTES`: it keeps a third of the drawn swing and adds esses (`FAST`), each round a tree standing in the
  run. `roam_test` holds each run to its bends and to losing a rider whose thumb stays in the middle.
- **Miss a bend on a hard run and you are down** (Guillaume, same day: "ça doit être ça le benchmark"): trees outside
  the bends of the reds and blacks, and a net where it is dangerous. `roam_test._bends` rides straight on at each: 60 % must end in a fall on a black,
  half on a red (it was 85 and 70 before the next rule took most nets away). A bend that straight on does not leave the run does not count.
- **A run is never on a crest or a dam** ("à flanc de montagne, ou dans un creux"): `bake.py` keeps it under the middle of what lies to its
  left and right, and where the hill drops away faster than the run may, brings the hill up to it on one side. Tested too.
- **Every run has a race**, 30 s to a minute, with gates as wide as the run for checkpoints (`Challenges._run`). A run over 2.6 km would get a
  second one, named ", le bas" (`LOW`).
- Each run in `plan.py` says what is built on it: kickers, jumps, slalom, giant, pitches, walls or path. Colours: "the current red slopes should be
  blue, because current blue is so boring" (2026-12-27): a blue has kickers, tables or gates, a red (`pitches`) drops off ledges at 45 to
  80 %, a black (`walls`) at 70 to 95 %. No easier runs than that, but for the two links (La Traverse, La Passerelle). **No moguls, rollers or small bumps on
  any run** (Guillaume, 2026-12-27: "j'en veux pas"): what is built is a kicker, a small air when ridden over, a big one when the thumb lifts
  on it (`JUMP`, `BIG` in `rider.gd`). Black means very steep: `roam_test` holds them over 70 %. Later runs fit themselves to
  earlier ones where they cross. Slalom gates are in `mountain.json` (`Challenges._poles`, a missed one costs 2 s); restaurants in `huts.gd`.
  After a bake: `tests/roam_test.gd` rides every run, `tools/roam_balance.gd -- "Name"` times it for `Challenges.MARKS`.
- **Runs lead into lifts, lifts lead onto flats.** A run ends at a lift's foot or on another run; `Roam.board` takes the rider when they ski
  into it through GLIDE, UP, RISE, OFF, once they asked for it (Guillaume, 2026-12-29: "I want to be able to choose
  whether I want to hop on"): close by, `Roam._offer` puts a button with the lift's name over the thumb's place, any finger taps it
  (`Game` reads it, so the steering thumb stays), and left alone it lets them ride past. The station's roof hides them getting on and off: keep it over `foot` as the camera sees it. Every lift ends on a flat (`FLATS`, `LINKS` in `plan.py`) from which runs leave;
  `tops.gd` puts up their posts and, at some of them only, a bar or a picnic. `roam_test` rides all of it.
- **Off a lift they go straight on** (Guillaume, 2026-12-29: "I want to go straight to be able to choose between left and right
  slopes"): out from under the roof the thumb has them, ways down to the left and right (`Roam._step_off`, `AHEAD`). Keep that way clear.
- **Start flags stand at the edge of the flat**, where the slope begins (same day: "right at the edge of the flat"): `Challenges._brink`,
  clear of the stations (`_room`), two runs that leave together side by side (`_beside`). Gates keep their places on the run (`FIRST`).
- **Everybody crosses a challenge's flags at the same speed** (same day: "normalize speed when starting a challenge"): `Challenges.PACE`,
  eased in over `EASE` metres. Change it and `MARKS` must be measured again (`tools/roam_balance.gd`) and `DRAWN` go up.
- **The start is calm** (same day: "farther from the edge", "slowly crawl to the starting line"): `Roam.HOME` is at the back of the summit;
  without a thumb on a slope under `Rider.STAND` nobody moves; a held thumb crawls at `Rider.CRAWL` (twice that far from any flags) and lifting it then is no jump;
  flags by a flat are crossed at `Challenges.PUSH_OFF`, the runs in `ROLLING` at `PACE`; only who comes faster is slowed. `MARKS` are timed that way.
- **Nets only where there is danger** (Guillaume, 2026-12-29, on nets everywhere: "Only when there is a precipice or danger"; "It won't go right against
  the start gate. There will be a gap"; "Even between net segments there can be gaps"). `Mountain.danger` (rock within 12 m, or a drop over 45 degrees
  within 26) and `Mountain.needed` decide for all three kinds: orange round the tops (`fences.gd`), blue in the slaloms, red outside bends (drawn by
  `bake.py`, sifted by `tools/nets.gd` into `nets.json`). The edges of all runs, blue ones too, get nets from the
  same tool wherever the ground breaks away beside them (`Mountain.abyss`; same day: "From the start there are none on the right of the ruisseau"). They hang slack from posts and give ("Make the nets soggy", then "less uniform": `Challenges._net`): `Rider._meet_net` is caught by a
  spring over about a metre, `Challenges.sag` pushes the cloth. Hung a mesh per place: as one for the whole mountain they were never drawn.
- **Snowboard or skis** (`Rider.kit`; Guillaume, 2026-12-29: "Add a ski mode, paraski mode"), chosen on the map; the wing comes with its runs. Skis share the
  board's physics with quicker edges and two tracks, and its race times (`roam_test._kits`: within 4 %). With the wing (`wing.gd`, `Rider._soar`) they
  ride as on skis, but a jump is carried (`WING_HOLD`): the thumb pulls it to a side, pulled down it ends sooner.
- **Falls** (Guillaume, 2026-12-29: "When landing wrong I want a real animation, rolling in the snow, losing skis etc"): after a bad landing `Rider._tumble`
  rolls them on over at most 11 m (`ROLL_*`), in whole turns that end flat; `RiderBody._roll`, `_flail`, `_let_go` draw it. Skis and poles come off, a
  snowboard stays strapped on. Against a tree or a net they still stop where they are.
- **Stance and speed** (same day: "At low speed it's skis should be together and going apart as the speed increases. Same with the surfer position from
  standing up to crouching a bit"): `RiderBody._pace`, 0 below 7 km/h, 1 from 60. On skis a half turn lands backwards for half a second, then
  `Rider._face_ahead` swings them round; a snowboard rides on switch.
- **Drag lifts**: the bar is behind the thighs, its pole beside them, a hand on it (`Roam._hold_bar`, `Resort.tow_bar`; the shader draws the rope out to
  where the snow is). A regular snowboarder stands left of the pole, chest to it; everybody else right.
- Touching the map puts a marker, never the rider: they find their own way to it, run by run and lift by lift.
- In the air one quick swipe turns the rider: sideways spins, up and down flips. A thumb put back to land must never start one (`Roam._gesture`, `Rider._whirl`). They
  never bend the flight, and **nothing helps the landing** (Guillaume): no snapping to a whole turn; one not finished is a fall.
- Jumps are of real size: a kicker ridden over is about half a second (`Rider.KNEES`), with the thumb lifted 1.2 to 1.6 s and 20 to 35 m
  (`_swallow`). A fall stops the rider where they fell.
- **The hill does things** (Guillaume, 2026-12-29: "I want the landscape to be believable: nets, crossing slopes, real corniches, slow slope breaking into a
  drop, you name it"): `BREAKS`, `CORNICES`, `BANDS`, `ISLES`, `SIDES`, `FANS` at the end of `plan.py` name a run and about how far down it, and `spots` in `bake.py`
  finds the place that is steep enough with nothing near; the log says where, or "no room". They shape the ground before the runs are laid, so a run cuts its own gap
  through a cornice or a band. The ground cannot overhang: `scripts/cornices.gd` hangs a roll of snow over each lip (`info.edges`), lit from the same maps as the snow.
  A rock in a run is an outcrop with firs, level with the snow above it, never a loose boulder.
- **Long ridges** (`CRESTS` in `plan.py`, between the runs, never under one): hard wind-carved snow on their backs (`icy`, streaks in `Snow`), deep snow to the lee.
  What is hard is only a little blue: patches of blue in the snow were refused.
- **What people put up** (`tools/furnish.gd` finds the places, `scripts/furniture.gd` draws it): numbered marker poles, snow guns, mattresses round towers by a run,
  fences in rows on steep slopes, short nets and a sign before a crossing, one footbridge, ropes with a round "closed" sign where good snow beside a run
  ends at a cliff (nothing solid: they may go under). Run it after every bake (`light.sh` does).
- **The far country** (`far_shape`, `far_look` in `bake.py`) is a coarse shape under a 16 m picture of ribs, rock and woods. Every run going south looks at the range over the main
  valley: look there after a bake. (A variable called `big` once overwrote its shape, and for days there was a grey wall.)
- **Others on the mountain** (`Traffic`, and the three friends in `Roam._send`) come and go only where the camera can't see it (`Traffic.seen`; Guillaume, 2026-12-29: "I don't
  want other skiers to appear randomly on the slopes"), stop at the foot of a run, and stay off slaloms, races, blacks and the steepest reds (`Traffic.hard`).
- **Speed is felt by the camera coming down** (Guillaume, 2026-12-29: "50kph feels like 30kph, 100kph feels like 70kph"; `Roam._down`): lower and
  wider the faster they go, but always equally far back (`BACK`: closer was "too close", and Guillaume wants it "back all the time"), as it was when slow. No streaks.
- On the flat any movement of the thumb from side to side is speed at once (`Rider._push`), with the picture of a swinging thumb over the place
  where theirs is (`RoamHud._draw_push`). **It climbs anything that is not rock** (Guillaume, 2026-12-29: "crawl up the mountain even
  if it's a lot of" work): `_climbing` keeps the hill from pulling or turning them, `steps` is how much they walk (skis in a V, the board crosswise), about 50 m
  of height a minute, and a thumb that lies still is a rest. Two well placed swings used to be needed and the hint came too late: Guillaume never found it.
  The movement (`Rider._swing_legs`, drawn by `RiderBody.joints`' `twist` and `work`) follows the thumb through a spring: legs swing the board, the chest
  stays, and nothing jumps (a snap of the board under a frozen body looked "weird" to Guillaume). A resting thumb shuffles: no gliding without moving.
- Gates are real race gates (Guillaume, 2026-12-28: "realistic ones"; `Challenges._panels`): a short and a tall pole with a triangle of cloth
  on the slaloms, two tall ones with a banner on the other runs, red and blue in turn. The next one
  is marked by an overlay (`scripts/big_gate.gd`, `Challenges._point`): a flare of
  smoke in its colour beside each flag, with a last burst once ridden through. 2026-12-31: "Keep the physical as is. I want a virtual highlight", then "Keep the
  smoke", out of four tried on the phone (blocks, a paper bird, bowing poles). Turned down before: a solid big gate, an arrow with a number, neon light, flat arches. Nothing stands across the way through: a sheet of light "seems like a closed path".
- On a road nobody leaves a line, sinks in or throws up snow, and board and skis scrape (Guillaume, 2026-12-31: "There should be no snow trace when riding on
  the road, and the noise should change as well"). `Mountain.tarmac` is what lies underfoot (0 .. 1, `Rider.tarmac`); the snow's shader reads the same from
  `paint.bin` and wipes all lines there, old ones too; `Sfx._scrape` is the sound. Speed is the same as on snow.
- Under the wing a hard turn lifts the skis (Guillaume, 2026-12-31: "when you turn really hard, your ski should lift up"): `Rider._lofted` takes them off
  the snow (`loft`, about a metre up, still turning as sharply), lets them down when the thumb eases, with a rise as they swing back under it. The wing banks
  first and the body follows like a weight on a string (`Wing.pose`, `RiderBody._lean_v`).
- Under the wing the thumb decides a jump (Guillaume, 2027-01-01): held, it floats far; let go or pulled down, it drops early. `Rider._soar` has real lift, square
  to the flight, and a drag that makes the air about as fast as the snow (a little faster when steep); hard turns cost speed. The lift never quite carries
  them, less so high up, so every flight ends. `_floating` in the tests measures it on a plain slope.
- The best run of each timed challenge is ridden again by a faint blue rider (`scripts/best_line.gd`; 2026-12-31: "like a ghost"). White smoke in its place
  was "too distracting"; of a line on the snow, a shadow, a faint rider and a time bar they chose the rider. It has the rider's own kit and stance, casts no shadow,
  fades out when level with them, and goes by the race clock, missed gates included, so it agrees with the gaps. Lean and jumps are read from the places alone.
  A switch on the map turns it off. Places are kept every 0.2 s in `user://carre_lines.dat`; when runs are drawn anew their lines go with their times.
- The map is the mountain itself with, as a whole, only the start of each challenge on it (2026-12-31: "the map, when you see all the slopes, is too heavy.
  Maybe remove the trace of each slope and just put the start of each challenge"). A tap on a start draws that one run. Closer than `RoamHud.CLOSE` come
  names, lifts and restaurants. `RoamHud._part` moves badges that lie on each other apart; `Roam.zoom_map/slide_map` turn and narrow the camera.
- 2026-12-27: Guillaume sent eleven stills of Grand Mountain Adventure (map as a cut-out block, slalom, snowpark, powder, drag lift):
  the mood to aim for, not to copy. From them: `cutout.gd` (the map's block), `old_lines.gd` (tracks of others, drawn into `Trail`'s green
  channel as the ground comes into its picture), gate gaps (`Challenges`), `crowd.gd` (people as MultiMeshes),
  `traffic.gd` (others going down), `rails.gd` with `Rider._grind`, the drag lift (`plan.py` DRAGS).
- The hour: `Roam.day_at` runs from dawn to dusk in about 18 minutes of riding (`Scenery.DAY` holds the colours). Sun, shade, haze and sky all
  come from there, so nothing else may have a daylight colour of its own: things that are `unshaded` take `Scenery.tint()`. The sun never
  moves, because the long shadows are baked. The map is always in plain daylight.
- Four areas have a character of their own (`AREAS` in `plan.py`: a line, a reach and a kind). The bake shapes the ground and plants for them,
  `woods.gd` dresses trees by `Mountain.area()`, and `Roam._where` names an area on entering and sets its mist, on a timed run too
  (without the name).
- The mountains all round are a backdrop: their light is baked into one picture (`far_light.bin`), the shader looks at it once a pixel, and
  they are coarse but where they touch the mountain (Guillaume, 2026-12-28: "less detailed for performance"). `Flakes` and `Birds` are placed once and
  moved by their shaders.
- Snow must never burn out (`both` in `Scenery.SUMS` closes up the brightest tones; the snow shader lights slopes 1.35 times steeper than they are): in Grand Mountain Adventure's stills nothing is over 245 and sunlit snow is about 215, so a flat stays a step
  darker than a bank facing the sun and every roll has a violet side. Off the runs the shader draws what the wind carved; it is light
  only, never bumps to ride. Trees are a trunk and skirts (`Woods._tree`); the shader draws the snow on them as one crisp line, the same on the plainer shape, which only starts
  about 130 m from the camera (it was 55, "We need to fix tree lod"); a bare cone from 490 m. After a change to their corners bake `tree_light.bin` again (`tools/trees.gd`, `tools/mountain/trees.py`).
- Snow has to read near white in the sun with blue shade (`light()` in `snow.gd`, sun and ambient in `scenery.gd`): change one and look at
  a run, powder, a tree's shaded side and the far valley together. Trees above about -200 m carry snow (`woods.gd`). A built line (`PARK`, `BIG_AIR`) must meet the hill at its own height at both ends.
- Chairs, bars and people on lifts are placed once; `Resort.GOING` moves them in the shader. A MultiMesh with custom data needs
  `use_colors` too, or its vertex colours come out black in the compatibility renderer.
- What the graphics card has to draw matters as much as script time: compare primitives and draw calls (`RenderingServer.get_rendering_info`) before
  and after adding things. Lifts lose their people and shadows with distance (`Resort.tick`), stations are a few boxes
  from 600 m (`SMALL`), chairs are gone from 1400 (`FAINT`).
- The runs' edges are dotted lines painted by the snow shader from `paint.bin` (`tools/mountain/paint.py`, run by bake.py).
- Never fill a MultiMesh anew every frame for something that must be seen: on Guillaume's Android phone it kept showing its
  first contents (build 1013, ground missing). `snow.gd` moves a pool of instances instead.
- `scripts/snow.gd` draws the mountain: blocks chosen by distance (`look`), a fine mesh with the dents round the rider, `Trail` for older
  lines. `woods.gd`: trees three times over.
- `scripts/challenges.gd`, `resort.gd` (lifts, poles, village), `roam_hud.gd`, `guide.gd` (rides a line: others, tests, films).
- To look at it: `tools/roam_shots.gd` (stills), `tools/roam_film.gd` (film).

## Code

- `scripts/snow.gd` (`Snow`): the terrain shader and the dent map (512 x 512 at 5 cm, wraps round the
  rider) the board presses into; `profile` is the trace's cross-section (one line on a run, a trench in deep snow). Heights are read with
  texelFetch (float textures can't be filtered on many phones), dents are half floats (they can).
- `scripts/powder.gd`: flying snow; each puff is set once and moved by its shader.
- `scripts/rider_body.gd` (`RiderBody`): the stance is worked out in `joints`, on skis in `on_skis` (pure, 15 bones), the skinned body comes from
  `assets/rider.bin`. After a change to bone lengths or the stance's proportions, make it again: `tools/rest_pose.gd`, then
  `tools/rider_mesh.py` (its header has the commands).
- `music.gd`: chill electro in two moods on one beat, roaming (its air always, its beat with speed) and attack (challenges); MUSIC ON/OFF on
  the map. `python3 tools/music.py` (numpy, ffmpeg) makes `assets/music_0..2.bin`, which are ogg files.
- `scenery.gd` (sky, sun, the mountains all round), `sfx.gd` (all sound is made from noise at start), `ui.gd` (fonts, buttons).
- `scripts/boot.gd`, `updater.gd`: self-update, same as Zinc. boot.gd must not use a game class. Edits to
  `project.godot`, `export_presets.cfg` or boot make a new shell (players must reinstall).

## Tests and tools

`tests/roam_test.gd` (the mountain: every run and lift ridden, snow, airs, challenges; in parts to run side by side: `-- bake`, `-- snow`, `-- game`), `game_test.gd` (the scene under touches),
`update_test.gd`. Tools: see "The mountain".
- A lift that was asked for takes the rider within `Resort.BOARD` of its foot. Keep feet well off the way between a lift's top and the runs that leave from there;
  `roam_test` rides every such way.

## Places to stop beside the runs
`bake.halts` finds level places right beside the runs and evens them: small restaurants (`info.huts` with `small`, names in `plan.CABANES`) and
picnic places (`info.tables`). `scripts/huts.gd` draws the restaurants (`_cabane`), `scripts/picnics.gd` the tables with people eating, and
the racks of skis there, at every restaurant and at the foot of every lift. Everything of one place is one mesh. `tests/roam_test.gd` (bake)
checks that they lie level and off every run.

## Two levels: bridges, tunnels, galleries, roads
- `plan.OVER` names the run above, the run below and the place; `bake.over` digs the lower one out (never less than 6.6 m under the deck) and writes
  the deck down (`info.decks`: a strip of points with the way across, `cols` m aside and their height). `plan.GALLERIES` puts a roof over a run.
  The height map is always the ground: the deck is known only to `Mountain.deck_at`. `Mountain.level` says how high whoever asks is, and
  `height`, `normal` and `ground` answer with the deck for those up on it. Each `Rider.step` sets it; set it back to `Mountain.LOW` for anything else.
- `scripts/spans.gd` draws them. The rail holds riders on (`Rider._keep_on_deck`). `Mountain.under` brings the camera down behind a rider before they
  go under one, and keeps it there till it is out itself.
- `plan.ROADS` names the places a road goes by; `bake.road` finds the way with its hairpins (grade, side slope, runs and lips all cost), cuts the bench
  and marks where it crosses a run (1) or goes in a tunnel under it (2). `paint.py` paints the tarmac (alpha 1 in `paint.bin`), `scripts/roads.gd` has the
  cars, which stop for whoever comes near a crossing, the barriers and the tunnel mouths.
- The village and Les Praz (2026-12-30: "too far away from the bottom of the slopes", "a few roads ... just something to reach the houses"):
  `tools/mountain/village.py` joins two valley roads through each (`plan.THROUGH`), lays `plan.STREETS` (`info.streets`) and puts houses along both
  sides (`info.houses`, `plan.TOWNS`), none where a run comes in, on the way from it to a lift, or round a lift's foot. `python3 tools/mountain/village.py
  <game> <out.json>` tries a layout on what is baked, without baking. `STOP=1` before `bake.py` writes what stands before the roads are laid
  (`stop.pickle`), for `bake.settle` to be tried on again and again. Hamlets stand along the roads (`plan.TOWNS`), so that each leads somewhere.
- The hill starts right behind the village (`foot` in `bake.py`) and every run keeps 28, 35 or 42% up to its last metre ("I want the slopes to be
  steep until their very end"). `Mountain` makes the houses solid, `Resort._village` draws them.
- Villages higher up too (2026-12-30, "I think we can have villages higher up in the mountains"): Le Plan and Le Lac, with houses in a clearing between and
  under Le Belvédère, on two mountain roads (`plan.UP`). Mountain roads go back and forth through a village; `village.streets` keeps a street under `STEEP`.
- A road that crosses a run only eases its slope (`most_` in `bake.road`), or it throws everybody into the air: `roam_test -- snow` rides them all.
  It must have the length to be at each run's own height: `plan.HIGH_ROADS` gives a gentler grade to plan with than `most`, the one it may be built at.
- No run ends in front of a wall ("The slope ending in a vertical climb"): `roam_test` looks at the ground ahead of every run's last metre. La Corniche
  carves its own precipice (`gulf`) and must not take the ground from under a run below it. `plan.EVEN`: a run that comes down evenly to its end.
  A run's drawn heights only shape the hill through the carving, so change them without `--keep`.
- Back at a run's top, by the menu or after a fall, the rider stands still some metres before the start flags (`Challenges.before`).
- The menu after a run and after a fall has the same shape and signs (`UI.sign_`): the way on first and dark, again or back second, nothing moves.

After `tools/rider_mesh.py` run `tools/rider_lods.gd`: the lighter riders for further off, `assets/rider_lods.bin`.

## Life around the lifts, and grooming
- `scripts/queues.gd`: who waits at the bottom of the lifts. Each is a node of its own (a MultiMesh refilled every frame stands still on the
  phone). A row sets out when its chair is `LEAD` m of cable away and is moved by that chair, so both get there together; the shader of the chairs
  (`GOING`, `on_from`) shows the people on them only from there on. New ones join at the end, only from where the camera isn't looking.
- `scripts/boards.gd`: piste map and list of runs by every lift. The map is `assets/mountain/board.bin`, made from a picture of the open
  map by `tools/mountain/board.py`: make it again when runs change.
- Nothing drives where a challenge goes ("Snow plow should not interfere With challenges"): `Roam._races_near` gives the ones near the rider to
  `clear_for` of `groomers.gd` (off the run and back afterwards, parked at once when out of sight) and of `roads.gd` (its crossings are shut).
- `scripts/groomers.gd`: parked by day, at work from `EVENING` on. What they have done is kept in `fresh` until about noon and drawn
  into the blue of the trail's picture (`Trail.groom`, `Pen._groom`), which the snow's shader reads as ribs. Their light on the snow is a mesh only
  the figures' camera sees (`Figure.LAYER` alone): red without alpha there is light, alpha is shadow.

## Lifts to unlock

Guillaume, 2027-01-02: "build a progression into the game, unlocking lifts one after the other to unlock parts of the moutain".

- `scripts/progress.gd`: `STEPS` = stars wanted, the lifts that open, the runs that count as opened with them. Stars come from
  challenges only: 1 for a finish, 2 for silver, 3 for gold, counted once per challenge. The step reached is saved ("lifts") and
  never goes back; medals of an older save are counted quietly when it loads.
- Nobody may be stranded: from the foot of any run that can be reached there is an open lift near. `tests/roam_test.gd` `_steps()`
  walks through every step and checks it. Change `STEPS`, runs or lifts only with that test passing.
- A closed lift stands still, empty, its lamps red, with a rope and a sign 15 m before its foot (nearer, the station's roof hides it).
- The day starts on L'Epaule (`Roam.HOME_LOW`) until Le Sommet opens, then at the top.
- Tools and tests that need the whole mountain call `Progress.open_all()` or start with the save {"lifts": 99}.
