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
- "Just the time for now. We'll check style later." Later too: time attack against others, as in Skidit.
- From Poudreuse, still true: no wind streaks, no blocky specks or rectangles in the snow, a high camera,
  a feel of slope and speed, a realistic rider with bent knees, no menu.
- Our pick, not Guillaume's: a fall costs speed and the run goes on.

## Code

- `scripts/course.gd` (`Course`): the track as pieces and features, baked into `assets/course.bin` (1 m
  height grid, slopes, distance past the lane's edge, dye). **After any change there run `tools/bake.gd`**; the stamp in
  the file is checked by `course_test` and also ties the saved best time to the track. Bump `VERSION` when
  the shape code changes.
- `scripts/rider.gd` (`Rider`): physics at 60 Hz, no nodes, deterministic. Edge -> arc, `GRIP` x load is
  what the snow holds, more is a slide; clean arcs charge, the change of edge gives it back; `pop`/`lip`.
- `scripts/snow.gd` (`Snow`): the terrain shader and the dent map (512 x 512 at 5 cm, wraps round the
  rider) the board presses into; `profile` is the trace's cross-section (one line on the lane, a trench in deep snow). Heights are read with
  texelFetch (float textures can't be filtered on many phones), dents are half floats (they can).
- `scripts/powder.gd`: flying snow; each puff is set once and moved by its shader.
- `scripts/rider_body.gd`, `scenery.gd` (firs, nets, flag panels, start gate, finish, sky, sun), `sfx.gd` (all sound is made from
  noise at start), `hud.gd`, `game.gd` (thumb, states, camera), `bot.gd`.
- Coordinates: +x right, -z down the hill; heading and turns are positive to the right.
- `scripts/boot.gd`, `updater.gd`: self-update, same as Zinc. boot.gd must not use a game class. Edits to
  `project.godot`, `export_presets.cfg` or boot make a new shell (players must reinstall).

- The nets (`Course.NET`, `Rider._nets`) keep the rider in: a glancing touch costs speed, head on is a fall.

## Tests and tools

`tests/course_test.gd`, `ride_test.gd` (feel rules, full runs), `game_test.gd` (the scene under touches),
`update_test.gd`. `tools/balance.gd` prints run times for several styles; run it after any physics change.
`tools/shots.gd` takes screenshots along a run (see its header). `CARRE_AUTOPLAY=1` lets the bot ski.
