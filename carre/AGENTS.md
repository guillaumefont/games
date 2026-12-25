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
- "Getting tangled in the side net should result in a crash and a DNF." Our picks: a light brush (under
  `Rider.NET_FALL`) only slows, and any other fall costs speed while the run goes on.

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
`race_test.gd` (ledge jumps, contacts, whole races, two phones in one race), `update_test.gd`, and
`node server/test.mjs` (the rooms). `tools/balance.gd` prints run times for several styles; run it after any physics change.
`tools/shots.gd` takes screenshots along a run (see its header). `CARRE_AUTOPLAY=1` lets the bot ski.
