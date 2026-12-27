# Notes for coding agents

Carre (working title) replaced the ski resort game Poudreuse (PR 591, left as it is) on 2026-12-22.
What Guillaume asked for, mostly on a voice call:

- "Scratch the whole mountain thingy, just build one track, one freeride track, and a single rider going
  down, for now", with "the feel of the deep snow" and of carving; ski cross as the idea (rollers, jumps,
  banks). What they like in games: the feel, the trajectory, the feeling of a ride.
- Controls: thumb at the bottom of the screen, "positional, not relative", "progressive, not binary";
  middle = straight; lifting it jumps, by the terrain (hop on the flat, air at a lip); no steering in the
  air; no brake.
- On the first build (a natural run in deep snow): "a great improvement", "the jump feeling is quite good", but
  "I was thinking more of the snowboard cross track, with slanted turns, bumps, in a very organized track", and
  "keep the feeling, but on a very shallower snow thickness". So since then the track is a built, groomed lane
  with nets and blue lines, and the snow on it a thin layer that shows the edge's line.
- On the cross course: "that's not bad. Switch to snowboard." Regular stance (left foot in front), so a right
  turn is toe side and a left turn heel side; one carved line; edge to edge a bit slower than skis were.
- On the snowboard build: "on the big curves, jump out of the ledge and go back on it", and "add multiplayer: four
  people riding, everybody wants to be in first place". So banks have a red ledge to jump over (`Rider._ledge`)
  and every run is a race of four; seats without a person are bots.
- "An option for goofy versus regular": a button on the start screen, saved; a goofy body is the regular one mirrored.
- "The best line is to start outside, come inside like a car track apex, it doesn't feel realistic": so riding high
  and dropping out wins (`Rider._bank`: `held`, `SCRAPED`, `SCRUB`). `tools/lines.gd` times each line; run it after
  any physics change, the 3.4 m line must stay the fastest or close to it.
- Picked from a list we offered (2026-12-23): pumping the rollers, a timed gate start, a stronger sense of speed. The
  press is the thumb pulled down from where it rests (`Game.press`), because lifting is the jump. `Rider._pump`,
  `Game._gate_push`; `tools/pump.gd` times pumping early, late and never. Not picked: a ghost, online now.
- "The game needs a tutorial, I don't understand how the rollers work" (2026-12-24): `scripts/lesson.gd`, shown on the first
  thumb down and behind HOW TO RIDE. The rollers' backs are dyed blue: press on the blue, let up on the white.
- Then (2026-12-25): "tell the player what to do as they do it. Not tell them upfront and then wait for them to do it." So the
  lesson is one run down the real track: words and a ring for the thumb at the moment to act, time slows until it does
  (less each time), no cards, no demonstration. The words are about the thumb and must agree with where the ring is.
- Riders stay on the snow over the rollers (`Rider.SOAK`): when they flew off, a pull on the blue paid nothing.
- With the tutorial ask: "more realistic players, real track width, believable jumps". The lane is 8 to 9 m (was 13), flights are
  short and come down on the landing slope, nobody grabs the board, and the riders are a modelled body in race kit.
- "Just the time for now. We'll check style later." Later too: time attack against others, as in Skidit.
- From Poudreuse, still true: no wind streaks, no blocky specks or rectangles in the snow, a high camera,
  a feel of slope and speed, a realistic rider with bent knees, no menu.
- 2026-12-26: "I want something that looks like grand mountain thingy (Grand Mountain Adventure). The cross will be one of the
  challenge modes but I want to be able to roam the mountain", and "be ambitious in the mountain detail, the physics simulation,
  everything". It is a mood reference: nothing of it is copied. So the app opens on the mountain, and the cross sits in it.
  From the earlier resort game, still true: one static mountain drawn by hand, no slalom gates, challenges start by riding through
  flags, start on a flat patch at the top, see where to go, lifts as a quick ride, left/right to skate on the flat.
- Our picks, not confirmed: all lifts open from the start, medals, spins with the thumb, three other riders about, the avalanche.
- "Getting tangled in the side net should result in a crash and a DNF." Our picks: a light brush (under
  `Rider.NET_FALL`) only slows, and any other fall costs speed while the run goes on.

## The mountain

- **Coordinates are the cross course's own** (its start is 0, 0, 0; down is -z), so `Course` and the race work unchanged inside it.
- `tools/mountain/plan.py` is the drawing: ridges, valleys, runs, lifts, jumps, in metres. `tools/mountain/bake.py` (needs numpy, scipy,
  numba, pillow) stretches a surface over it, erodes it, lays cliffs, lets snow fall, blow and slide, grooms the runs, stamps the cross
  in, plants the trees and works out sun and sky. `python3 tools/mountain/bake.py --fast` takes 90 s for a look, `--keep` reuses the
  last erosion, no flags (3 min) is what gets committed: `assets/mountain/*.bin` (lossless WebP and raw) and `mountain.json`.
  **Bake again after any change to `Course`**: `roam_test` checks that they fit. Then run `tools/roam_balance.gd` and set
  `Challenges.MARKS` from it.
- `scripts/mountain.gd` (`Mountain extends Course`): height, normal, ground (rock, powder, groomed, ice), what stands where. Physics and
  shader read the same quadratic spline; keep `Mountain._wide` and `wide()` in `snow.gd` the same.
- `scripts/roam_rider.gd` (`RoamRider extends Rider`): the arcs are Rider's; snow types, leaving the ground, spins, falls, trees, skating and
  being swept away are added. `LEAVE` and `_worth` decide what is an air.
- `scripts/roam.gd` (`Roam`): riding, lifts, map, camera, the others. `Game` hands over to it and takes back for the cross
  (`enter_mountain`, `enter_cross`, `leave_cross`). `Game.autostart = false` opens at the cross's gate, for its own tests.
- `scripts/avalanche.gd`: 380 lumps with friction, drag and crowding, each drawn three times, and its own cloud. `loaded` says where it
  can start.
- A frame has to be cheap in GDScript: a phone takes about five times as long as a desktop. The dent map goes to the graphics card in
  32-cell tiles, only those that changed; `look` chooses blocks again only after the camera has moved; `keen.gd` draws with fewer dots
  when frames come late (its fps shows on the map).
- Each run in `plan.py` says what is built on it: kickers, jumps, slalom, giant, walls, path or plain. **No moguls, rollers or small bumps on
  any run** (Guillaume, 2026-12-27: "j'en veux pas"): what is built is a kicker, a small air when ridden over, a big one when the thumb lifts
  on it (`JUMP`, `BIG` in `roam_rider.gd`). Black means very steep: `roam_test` holds them over 70 %. Later runs fit themselves to
  earlier ones where they cross. Slalom gates are in `mountain.json` (`Challenges._poles`, a missed one costs 2 s); restaurants in `huts.gd`.
  After a bake: `tests/roam_test.gd` rides every run, `tools/roam_balance.gd -- "Name"` times it for `Challenges.MARKS`.
- **Runs lead into lifts, lifts lead onto flats.** A run ends at a lift's foot or on another run; `Roam.board` takes the rider when they ski
  into it (no button) through GLIDE, SIT, UP, RISE, OFF. Every lift ends on a flat (`FLATS`, `LINKS` in `plan.py`) from which runs leave;
  `tops.gd` puts up their posts and, at some of them only, a bar or a picnic. `roam_test` rides all of it.
- Touching the map puts a marker, never the rider: they find their own way to it, run by run and lift by lift.
- In the air the thumb's swipes turn the rider: sideways spins, up and down flips (`Roam._gesture`, `RoamRider._round`, which never begins
  a flip there is no time to finish). They never bend the flight.
- Slalom gates are ours: two bent larch poles and a string of pennants, chevrons on the snow for the next one. Keep them far from
  Grand Mountain Adventure's.
- The map is the mountain itself with lines drawn over it: `Roam.zoom_map/slide_map` turn and narrow the camera, `RoamHud._place_names`
  finds each name a clear place beside its line whenever the map stops moving.
- 2026-12-27: Guillaume sent eleven stills of Grand Mountain Adventure (map as a cut-out block, slalom, snowpark, powder, drag lift):
  the mood to aim for, not to copy. From them: `cutout.gd` (the map's block), `old_lines.gd` (tracks of others, drawn into `Trail`'s green
  channel as the ground comes into its picture), gate gaps (`Challenges`), `crowd.gd` (people as MultiMeshes),
  `traffic.gd` (others going down), `rails.gd` with `RoamRider._grind`, the drag lift (`plan.py` DRAGS).
- Snow has to read near white in the sun with blue shade (`light()` in `snow.gd`, sun and ambient in `scenery.gd`): change one and look at
  a run, powder, a tree's shaded side and the far valley together. Trees above about -200 m carry snow (`woods.gd`). Slalom nets stop the
  rider (`Challenges.nets`, `Roam._side_nets`). A built line (`PARK`, `BIG_AIR`) must meet the hill at its own height at both ends.
- Chairs, bars and people on lifts are placed once; `Resort.GOING` moves them in the shader. A MultiMesh with custom data needs
  `use_colors` too, or its vertex colours come out black in the compatibility renderer.
- What the graphics card has to draw matters as much as script time: compare primitives and draw calls (`RenderingServer.get_rendering_info`) before
  and after adding things. Lifts lose their people and shadows with distance (`Resort.tick`), the cross's small things end at 700 m.
- The runs' edges are dotted lines painted by the snow shader from `paint.bin` (`tools/mountain/paint.py`, run by bake.py).
- Never fill a MultiMesh anew every frame for something that must be seen: on Guillaume's Android phone it kept showing its
  first contents (build 1013, ground missing). `snow.gd` moves a pool of instances instead.
- `scripts/snow.gd` draws the mountain: blocks chosen by distance (`look`), a fine mesh with the dents round the rider, `Trail` for older
  lines. `woods.gd`: trees three times over, their shadows from the simpler ones (full trees in the shadow pass doubled the frame).
- `scripts/challenges.gd`, `resort.gd` (lifts, poles, village), `roam_hud.gd`, `guide.gd` (rides a line: others, tests, films).
- To look at it: `tools/roam_shots.gd` (stills), `tools/roam_film.gd` (film).

## Code

- `scripts/course.gd` (`Course`): the track as pieces and features, baked into `assets/course.bin` (1 m
  height grid, slopes, distance past the lane's edge, dye). **After any change there run `tools/bake.gd`**; the stamp in
  the file is checked by `course_test` and also ties the saved best time to the track. Bump `VERSION` when
  the shape code changes.
- `scripts/rider.gd` (`Rider`): physics at 60 Hz, no nodes, deterministic. Edge -> arc, `GRIP` x load is
  what the snow holds, more is a slide; clean arcs charge, the change of edge gives it back; `pop`/`lip`.
- `scripts/race.gd` (`Race`): the four seats (me, bot, someone far), contacts, slipstream, places, and what is
  told to other phones (`pack`, `unpack`). Each phone rides its own rider; the room's host rides the bots.
  Bots are held near the people (`SKILL`, `HANG`): run `tools/race.gd` after changing them.
- `scripts/net.gd` (`Net`): the WebSocket to `server/` (rooms on a Cloudflare Worker, see its README). `Net.URL` is empty
  until it is deployed: then everything is offline, against bots. Try it locally with `npx wrangler dev` in `server/`
  and `CARRE_SERVER=ws://localhost:8787`.
- `scripts/snow.gd` (`Snow`): the terrain shader and the dent map (512 x 512 at 5 cm, wraps round the
  rider) the board presses into; `profile` is the trace's cross-section (one line on the lane, a trench in deep snow). Heights are read with
  texelFetch (float textures can't be filtered on many phones), dents are half floats (they can).
- `scripts/powder.gd`: flying snow; each puff is set once and moved by its shader.
- `scripts/rider_body.gd` (`RiderBody`): the stance is worked out in `joints` (pure, 15 bones), the skinned body comes from
  `assets/rider.bin`. After a change to bone lengths or the stance's proportions, make it again: `tools/rest_pose.gd`, then
  `tools/rider_mesh.py` (its header has the commands).
- `scripts/lesson.gd` (`Lesson`): the tutorial, on the real track with `Race.solo`; `game_test` rides through it by its own hints.
- `scenery.gd` (firs, nets, flag panels, start gate, finish, sky, sun), `sfx.gd` (all sound is made from
  noise at start), `hud.gd`, `game.gd` (thumb, states, camera), `bot.gd`.
- Coordinates: +x right, -z down the hill; heading and turns are positive to the right.
- `scripts/boot.gd`, `updater.gd`: self-update, same as Zinc. boot.gd must not use a game class. Edits to
  `project.godot`, `export_presets.cfg` or boot make a new shell (players must reinstall).

- The nets (`Course.NET`, `Rider._nets`) keep the rider in: a brush costs speed, running into one is a DNF (`tangled`, `Race.out`).

## Tests and tools

`tests/course_test.gd`, `ride_test.gd` (feel rules, full runs), `game_test.gd` (the scene under touches),
`roam_test.gd` (the mountain), `race_test.gd` (ledge jumps, contacts, whole races, two phones in one race), `update_test.gd`, and
`node server/test.mjs` (the rooms). `tools/balance.gd` prints run times for several styles; run it after any physics change.
`tools/shots.gd` takes screenshots along a run (see its header). `CARRE_AUTOPLAY=1` lets the bot ski.
