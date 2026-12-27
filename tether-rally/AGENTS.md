# Notes for coding agents

## Pull requests

- **Merging:** see the root [`AGENTS.md`](../AGENTS.md): auto-merge only, once all checks are green
  (the required **CI gate** check).
- Every PR body must list its preview builds, near the top, under a `## Preview` heading:

  ```
  ## Preview
  - Play in the browser: https://guillaumefont.github.io/games/tether-rally/pr/<N>/
  - Android APK: https://guillaumefont.github.io/games/tether-rally/pr/<N>/tether-racing.apk
  ```

  `<N>` is the PR number. Add the section right after opening the PR (edit the body once the
  number is known) and keep it when you rewrite the body. The **Builds** workflow publishes these
  on every push to the PR (allow a few minutes) and deletes them when the PR closes. `main` is at
  https://guillaumefont.github.io/games/tether-rally/ and `.../tether-racing.apk`.
- The repo is `guillaumefont/tether-rally` (renamed from `tether` on 2026-11-13). The Pages site path
  follows the repo name; `build.yml` and `.github/pages/404.html` (at the repo root) derive it, so only the docs spell it out.
- All APKs share one app id: installing a PR build replaces the installed `main` build.
- Test APKs update themselves (Guillaume, 2026-11-14; `scripts/self_update.gd`, an autoload so it
  runs before `main.tscn` loads). Each build also publishes `game.pck` (the game data alone) and
  `update.json` beside its APK; an installed APK reads `update.json` from its own folder (main, or
  `pr/N/` for a PR's APK), downloads newer game data in the background and mounts it at the next
  launch (home page slip: "restart"). Data alone can't change the engine, `project.godot`, the export
  presets, `self_update.gd` or the launcher icons `icons/icon-192.png` / `icons/adaptive-*.png`, which
  live in the APK itself (the `SHELL` fingerprint CI writes into `scripts/build_info.gd`): a
  change to any of those makes installed apps offer the new APK instead (one tap to install, Android
  always asks). Only CI test APKs carry the `self_update` feature; a store build must never have it
  (Play forbids self-updating code). Keep `self_update.gd` to what must run before the game data
  is mounted (it is frozen into the APK, and changing it forces a reinstall); checking, downloading
  and the UI text live in `scripts/updater.gd` (`/root/SelfUpdate/Updater`), which comes from the
  mounted data and so updates itself. A PR's APK falls back to main's `update.json` once its PR
  folder is gone. The home page shows the build as a discreet pencil note in the top corner (tap =
  check now); it becomes a red taped slip only when there is an update to take (`menu._update_slip`).
- Crash reports (Guillaume, 2026-12-14: crashes when the app opens, "I'd prefer to copy a log in app"):
  `scripts/crash_report.gd` reads Android's record of the app's last exits (ApplicationExitInfo, through
  `JavaClassWrapper`, no plugin, so it ships in the game data) and turns a native crash's tombstone or an
  ANR trace into text. After a crash the home page shows a red slip, "it crashed · copy report" (`menu._crash_slip`);
  a tap copies it. Ask Guillaume for that report instead of guessing at a crash on his phone.
- Settings is two columns in landscape (`_set_cols`, switched in `ui.layout()`): a landscape phone
  is only ~450 logical px tall. Check that anything added there still fits (the self-update test does).

## Game design: a simulation, not an arcade racer (Guillaume, 2026-12-04)

- His words: "It's a simulation game. You should not get too much boost from releasing at the
  right time. You should get quick because your trajectory is good, because you have a smooth
  attachment to the tower and it doesn't cost you speed."
- So nothing hands out speed for timing: no kick on release, no speed built up by holding the
  rope (the rope only pulls sideways; the engine drives toward cruise as on a straight). Skill
  pays off through physics: a good line, a short rope (a tighter turn), a hook that doesn't snap
  taut, no wall or post touches. Feedback (GOOD / PERFECT words, wind, camera) may reward good
  driving, but must not change the car's speed. A short rope is its own reward, so it only
  counts in the grade words, not as a bonus.
- Boost strips are a track element (a placed piece, taken by line), not a timing reward.
- Walls must cost real time (Guillaume, 2026-12-14: one of the best incentives for a good line).
  A real hit almost stops the car (Guillaume, 2026-12-27: "Hitting the wall should almost put the
  car to a stop"); only a graze of a couple of degrees keeps most of the speed.
  The engine wins lost speed back fast, so check any change to speed, throttle or wall tuning with
  `tools/wall_cost.gd` (Hard about 0.4 / 0.5 / 0.8 s for ANG 6 / 12 / 25).
- Difficulty (Guillaume, 2026-12-15: the game got too hard, the 2026-12-14 tuning "could be used for
  hard difficulty"): Easy / Normal (default) / Hard in the home Settings (`scripts/difficulty.gd`).
  A level only changes the rivals (pace, hook error, blunders, blocking) and what a wall touch costs;
  never the player's car, rope or engine. Hard is the tuning the medal times and Gold ghosts were
  set with; Special Stages always run Hard. Tune levels with `tools/difficulty_sweep.gd` (places
  per world and level) and `DIFF=n tools/wall_cost.gd`.

## Keeping this file up to date

- When you learn something a future agent would need (a convention, a gotcha, a workflow step, a
  check to run), add it to this file yourself, in the section where it fits, as part of your PR.
  Keep entries short and only add lasting facts, not one-off details of the current task.
- Always tell Guillaume when you do: say what you added under an `## AGENTS.md` heading in the PR
  body, and mention it in your reply in the project thread.

## Tests (rule from Guillaume, 2026-11-12)

- Every change comes with tests that cover it. A new feature gets a test of what it should do; a
  bug fix gets a regression test that fails on the old code and passes with the fix, named after the
  case that found it (first one: the "Pretzel" case in `tests/medals_test.gd`, a race win that showed
  no medal on the menu).
- Test what the player sees, not just the stored value: if a menu shows it, test the function the
  menu reads. Keep that logic in a static function (e.g. `Campaign.medal_counts()`,
  `Campaign.save_race()`) so a headless test can call it without building the UI.
- A new test file gets a step in `.github/workflows/tether-rally-sim.yml` (at the repo root) and a line in the list below.
- Can't run Godot locally? CI runs every test on each push: wait for it to pass before merging
  (merging is auto-merge only, see the root [`AGENTS.md`](../AGENTS.md)).

## Checks to run before pushing

```
godot --headless --path . --import
godot --headless --path . --script tests/sim_test.gd     # AI finishes every track and variant
godot --headless --path . --script tests/levels_test.gd  # bends stay level, medal times, campaign
godot --headless --path . --script tests/hook_test.gd    # hooking picks the current bend's tower
godot --headless --path . --script tests/swipe_test.gd   # menu lists scroll, event swipe flips, tap opens
godot --headless --path . --script tests/home_tabs_test.gd # home bookmark tabs on screen and tappable on a phone
godot --headless --path . --script tests/boot_test.gd    # launch: no splash picture, loading screen drawn first
godot --headless --path . --script tests/pause_test.gd   # pause page stays short, options on its Settings page
godot --headless --path . --script tests/wall_test.gd    # a car on the road edge always gets off it again; a real hit almost stops it, a graze does not
godot --headless --path . --script tests/difficulty_test.gd # Easy / Normal / Hard: rivals and walls only, Settings button, Stages Hard
godot --headless --path . --script tests/tutorial_test.gd  # the first-launch tutorial can be finished
godot --headless --path . --script tests/cosmetics_test.gd  # garage items: prices, every look builds, looks only
godot --headless --path . --script tests/car_ao_test.gd    # baked car AO fits every vehicle's current parts
godot --headless --path . --script tests/economy_test.gd    # coins, Track of the day, awards, buying, progress reset
godot --headless --path . --script tests/monetization_test.gd # ads/store stubs: rewards, daily caps, full-screen pacing, No ads
godot --headless --path . --script tests/results_offers_test.gd # results ad offers, Gold ghost, Daily Detour attempts, full-screen ads
godot --headless --path . --script tests/store_build_test.gd  # Play preset: AAB, no preview/self_update
godot --headless --path . --script tests/medals_test.gd     # medals saved and shown: race wins, layout bumps
godot --headless --path . --script tests/race_results_test.gd # race results = order over the line, medal from it
godot --headless --path . --script tests/attack_unlock_test.gd # Time attack tracks open with the campaign
godot --headless --path . --script tests/time_attack_test.gd  # Time attack: Standard only, world chip
godot --headless --path . --script tests/stage_rank_test.gd  # Special Stages: own best, no medal, world rank (fake server)
godot --headless --path . --script tests/custom_game_test.gd # Off the Map: hidden link, all picks open, saves nothing
godot --headless --path . --script tests/colours_test.gd    # no blue accent in UI, icons, splash, web page
godot --headless --path . --script tests/logo_test.gd       # medal logo: icons up to date, web page and game draw it
godot --headless --path . --script tests/award_anim_test.gd # every award has a medallion scene that draws
godot --headless --path . --script tests/names_test.gd       # Tether Rally + traveller mode names, no old names in UI text
godot --headless --path . --script tests/rivals_test.gd    # rival tiers get harder, stay beatable (~4 min)
godot --headless --path . --script tests/obstacles_test.gd # the AI's line never touches an Obstacles post
godot --headless --path . --script tests/camera_test.gd    # low camera shots: off while racing, never inside the land, never too close
godot --headless --path . --script tests/shadow_test.gd    # sun shadows: soft edges, range holds still, covers the screen
godot --headless --path . --script tests/quality_switch_test.gd # first switch to Low compiles shaders behind the loading screen
godot --headless --path . --script tests/finish_stutter_test.gd # ghost, rope, sparks, wind drawn once behind the loading screen
godot --headless --path . --script tests/light_test.gd       # sky-tinted light, colour grade, baked ground/prop occlusion
godot --headless --path . --script tests/engine_test.gd    # every vehicle has an engine sound that loops cleanly
godot --headless --path . --script tests/underpass_test.gd # all deck over a lower lane is a see-through window
godot --headless --path . --script tests/ghost_bridge_test.gd # ghosts stay on the deck over a bridge, under it below
godot --headless --path . --script tests/road_trip_colour_test.gd # Road Trip pages in their world's colour, stop names fit
godot --headless --path . --script tests/self_update_test.gd  # test APKs update themselves safely
godot --headless --path . --script tests/crash_report_test.gd # Android crash report: tombstone as text, home slip to copy it
godot --headless --path . --script tests/premium_test.gd   # premium look: palette, gradient props, triangle budget
godot --headless --path . --script tests/pieces_test.gd    # boost strips, the late worlds use them, towers never move
godot --headless --path . --script tests/release_grade_test.gd # release grade follows the fastest line, wind/widening, word over the car
godot --headless --path . --script tests/rope_test.gd          # rope length counts in the release grade
godot --headless --path . --script tests/no_boost_test.gd      # no speed for timing: no swing boost, no release kick, a taut snap costs speed
godot --headless --path . --script tests/clean_look_test.gd # clean + circuit look: light, smooth road, mown grass, grandstand, vehicles in budget
godot --headless --path . --script tests/car_side_test.gd  # garage side views are projected from the vehicle models
```

After changing a track layout, rerun `tools/gen_obstacles.gd` (posts placed off the AI's racing line,
`scripts/obstacle_spots.gd`, ~3 min), then `tools/gen_medals.gd` to refresh `scripts/medal_times.gd`,
then `tools/gen_gold_ghosts.gd` (the Gold medal ghosts in `ghosts/gold.res`, ~1 min; `tests/results_offers_test.gd` checks they lap at the Gold time).
Also bump `LAYOUT_VERSION` in `scripts/records.gd`, so players' best times and ghosts from the old
road are dropped (medals and campaign progress stay). `tools/tighten_layout.gd` searches for a
layout with short links (about one lane between bends) that still passes the layout check.

Writing a `SceneTree` test: after `view.build()` the old nodes are only queued for deletion, so a
new node given the same `name` gets renamed; tag nodes a test looks for with `set_meta()` instead.
Also in a `SceneTree` test: a node added to `root` only gets `_ready()` after `await process_frame`
(see `tests/camera_test.gd`), and a runtime error stops the test function before `quit()`, so the run
hangs instead of failing. Wrap local runs in `timeout`.
A headless run lays the UI out for 640 logical pixels (desktop); to test at a phone's size set
`main.ui._uh = 450` and then change `root.size` (or call `ui._apply_scale()`), as `tests/home_tabs_test.gd`
does. Test with a long save too (four-digit coins, every medal kind): the home page grows with its content.

Screenshots without a GPU: `xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1280x720 -- <demo flag>`
with `SHOT_DIR=<dir>`. Demo flags in `scripts/main.gd`: `--demo=`, `--tutorial-demo`, `--cine-demo=` (camera shots).
`SHOT_RACE_ONLY=1` makes `--demo=` skip the menu pages (race frames in ~1 min instead of ~3). `SHOT_PERFECT=1` makes the autopilot (demo and `--promo=`) let go on the Perfect line, for clips of the release grade. For the phones'
look, install lavapipe (`apt-get install mesa-vulkan-drivers`) and use `--rendering-driver vulkan --rendering-method mobile`;
`opengl3` draws the browser's Compatibility look, which is darker and harder.

Clean look (Guillaume, 2026-12-03): the game's look is flat colour, crisp lines and smooth vehicles
(`WorldView.proto_cc`, on by default; `CLASSIC_LOOK=1` in the environment brings the previous look back
for comparison shots). Rules he set: soft colours, flat shading, nothing that darkens the scene, no red and
white kerbs, lines must be smooth curves. Circuit look on top (Guillaume, 2026-12-24, inspired by Circuit
Superstars; `WorldView.proto_cs`, `NO_CIRCUIT_LOOK=1` turns it off): mown grass stripes (`cs_mown()` per world),
grey asphalt with grit, gravel speckle in the run-off, a grandstand of fans beside the start,
a lower near-white sun with softer shadows. He left kerb stripes and tyre walls out, and kept car paint matte
("I prefer matte", after glossy paint shipped in PR 627). Vehicles: choose what is round and what is flat; glass is always
flat panes, the cabin is one painted piece (`_cc_cabin`: pillars run into the roof, no overhang, feet sunk
into the body), roofs are flat. The browser's Compatibility renderer shows the same lights about 2.3x
brighter than Mobile under this look (`cc_gain`, `cc_glow`): check both renderers after touching the light.
Depth pass on top (Guillaume, 2026-12-25: "Keep the esthetics but bring in the complexity: more defined car models,
richer environment, baked gi"): baked GI (`proto_gi`, `NO_GI=1` off) stamps each prop's sky occlusion and colour
bounce into a light map (`_gi_commit`, Image.blend_rect stamps, so it costs little at load) read by the ground and
road shaders, lights the land's relief, and shows the cars' baked AO in their paint. It must never darken the scene
overall (he rejected everything that did). Defined vehicles (`proto_def`, `NO_DEF=1`): `_def_loft` builds bodies
from sections (shoulder crease, tucked sill, fenders, arches cut round the tyres): the pickup and monster directly,
the other boxy bodies through `_body_loft`, which converts their clean-look loft stations; the sled, beach bug,
buggy and crawler keep their round or open forms (he called the sled the benchmark). All wheels are `_def_wheels`. Godot's front faces wind clockwise. After reshaping a vehicle, rerun
`tools/bake_car_ao.gd` and keep it inside the triangle budget in `tests/clean_look_test.gd`. Richer environment
(`proto_env`, `NO_ENV=1`): small groups (a tree, bushes or stones) in the open land beside the road.
Landscape detail (`proto_land`, `NO_LAND=1`; Guillaume, 2026-12-26, on the baked GI: "I want more landscape detail
to really feel it"): knolls and dips that rise soon past the bank (`_land_knolls`, `KNOLL_RAMP`) and small things in
the bends near the road (bushes, stone clusters, young trees, heather). The soil stays one even colour per world:
lighter patches were tried and rejected ("Soil color change is weird"). Low items may sit in a tower's infield, trees may not; stone-only worlds get fewer.
Vehicles modelled from briefs (Guillaume, 2026-12-25/26: "start building 3D models from scratch with a brief of what each car looks like"): all twelve are Blender models, one script per vehicle in `tools/cars/` (shared helpers `kit.py`, snow track pods `pods.py`; run with a venv that has pip `bpy`), written to `art/cars/<id>.glb` and loaded by `WorldView._modelled` for the ids in `MODELLED_DONE` (`PREVIEW_CARS=id,...` shows a model still in review, `OLD_CARS=1` the previous build). Briefs in `docs/car-briefs.md`; review each vehicle with him one at a time. `tests/car_side_test.gd` needs a fifth of a model's triangles painted and no paint in front of the near side window: keep wheels lean and cut side windows as explicit panes.
The garage's vehicle tiles are side views projected from the 3D models at run time (`scripts/car_side.gd`), so a
reshaped vehicle needs no icon work. Loading art and world cards under the clean look are rendered in the game's own
daylight under a pale sky (`tools/gen_loading_art.gd`, which no longer bakes shade into them): no dusk, nothing darker
than the game. World cards show only land, so they get a bit more shading (Guillaume, 2026-12-04: "too light, it needs a bit of
shading"): a lower, stronger sun over a weaker sky-blue ambient, lit ground as bright as before (settings in the tool's header). Props on the cards also take a lit and a shaded side
(`ART_SHADE=0.5`, his pick of three levels; the scenery shader's `shade` stays 0 in the game).
Scenery under the clean look (Guillaume, 2026-12-03: "some inspiration from the esthetics of art of rally",
a style reference only): each kind of tree in a few close tones plus a rare warm one (`CC_SCENERY`, dealt
per spot by `a_var` / `b_var` in the prop kit). Shapes keep their irregularities (his words: "the blobs should
not be round and symmetrical but faceted at random", then "closer to regular shapes", "not rectangular,
but mostly convex"): crowns, bushes and boulders are gem-cut (`_cc_gem`: a convex volume of flat, fairly
even, many-sided facets), stone stacks are near-regular rings of flat facets (`_facets`),
one shape per tone; only trunks and cacti are turned smooth (`_lathe`). A flat face must have one tone:
`Premium.gradient` varies tone per face, not per triangle (the "house roof" diagonal). Pines are folded paper (Guillaume, 2026-12-04, of a
paper-craft tree: "I like this shape for the pine trees", then "I don't want to shade the pine trees so they look the
reference, I want you to shape them like so"): a wide stack of cones, each a skirt of ten flat panels with crisp folds,
one tone per tier, never a painted pattern (`cc_conifer`, `_cc_panel`). The hem is a real wave ("I want the edge to go up
and down when going around the tree", after a level rim with dark notches read as "a triangle shade"): hem points sit
low and high in turn; he picked the gentle wave over a deep, spiky one. The hem points keep their reach and only move up
and down, each tier is a full skirt up to a narrow ring, and its underside is closed in the tier's tone ("I want the faces
to have some width as well, now it looks empty behind"; approved "Perfect"). Tether towers
(`_cc_tower`, `_cc_reel`): a round column on a pale plinth, a pale reel lid with one amber pointer.
The walls along raised
road and bridges take the world's run-off colour (`rail_cols`), never the road's dark grey (Guillaume, 2026-12-04:
"Black barriers aren't the nicest"; he picked the world colour over a white wall and a low wall).
`SHOT_ZOOM=1.7` in the environment widens the race view for screenshots that show the scenery.

Light and grade: the world is lit by a warm sun and a sky-tinted ambient (theme keys `sky`, `shade`, `glint`;
`WorldView._apply_light`), with a colour grade (Environment adjustments, `grade_curve`) switched on once in `_ready`.
Only colours change per world. The road and its dashes are lit by the ambient alone (their winding), so the
ambient's energy sets the road's brightness. Compatibility (web) keeps a brighter ambient and no extra contrast.
A sky dome (ProceduralSky ambient) and AgX were tried (2026-11-22): they blackened the road and turned the amber car olive.
Ground occlusion is baked at load (`ao_stamp` round props and towers, `_cavity` in hollows, `base_ao` on prop meshes);
a new kind of prop should call `ao_stamp` where it is placed.

Sun shadows: one orthogonal shadow map (the near top-down camera sees all its ground at about one
depth, so cascades would waste pixels). Map size and edge filter per quality are in
`WorldView.shadow_setup`, set at run time rather than in `project.godot` so the APK shell stays
the same; the range follows the camera in x1.25 steps (`shadow_range`), never every frame,
or shadow edges flicker. The world is generated at load, so LightmapGI baking does not fit.
Low (no shadows, no MSAA) needs other shader versions than Medium/High, compiled on the first frame
drawn with it: `main._apply_quality` covers that first switch with the loading screen
(`WorldView.quality_compiles`). Anything else that changes shader variants at run time needs the same.

Mid-race hitches are usually first-time shader compiles: any `Environment` switch (`fog_enabled`, glow, SSAO...)
or a material flag picks other shader versions for everything drawn. Don't toggle such switches during a
race: keep them set and vary an amount instead (fog stays on at density 0, `_cine_fog`; the
"finish line stutter" case in `tests/camera_test.gd`). A material that is first drawn mid-race stalls the
same way (the Time Trial ghost showed first on the line after lap 1: a frozen frame, Guillaume 2026-12-26): anything
new that only appears during a race must be added to `WorldView.prewarm`, which the loading screen draws once
(`tests/finish_stutter_test.gd`). To find one, log frame times from `main._process`
in a `--promo=` run under xvfb (Mobile renderer on lavapipe shows the phones' stalls; also log
`RenderingServer.get_rendering_info(RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)`, which goes up on each one), and delete the caches first (`~/.local/share/godot/app_userdata/Tether Rally/shader_cache`
and `~/.cache/mesa_shader_cache*`), or the hitch only shows on the very first run.

Car ambient occlusion is baked, not rendered (the Mobile renderer has no SSAO): `tools/bake_car_ao.gd`
ray traces each vehicle's game model once into `art/car_ao.res` (per-vertex shading, applied as vertex
colours by `WorldView.apply_ao`). After changing any vehicle's parts, rerun
`godot --headless --path . --script tools/bake_car_ao.gd` (~10 s) and commit the `.res`;
`tests/car_ao_test.gd` fails until you do. Livery decals and detail-2 artwork models are left out.

Engine sounds: each vehicle has a profile in `scripts/engines.gd` (a new vehicle needs one, the
test checks). Hear them without a speaker-equipped game: `ENGINE_OUT=<dir> godot --headless --path .
--script tools/engine_preview.gd` writes a short drive per vehicle as WAV (ffmpeg to mp3 to share).
Keep every engine small-sounding (no big-V8 boom; phone speakers drop everything under ~150 Hz).

## Visuals stay in sync with the game

When a change alters something that shows in the visuals (cars, landscape, track, towers, obstacles,
menus, HUD...), re-render the affected visuals in the same PR, never "later":
- loading art `art/loading_*` and world cards `art/world_*`: `tools/gen_loading_art.gd` (commands in its header);
- web loading page: `tools/gen_web_shell.gd`, after the loading art;
- store screenshots and feature graphic: `store/` (exact `--demo` commands and frames in `store/README.md`,
  title overlay `tools/feature_graphic.py`);
- README screenshots `docs/*.png` (same `--demo` runs).

Only redo the ones where the change is visible, and put before/after images in the PR. A full batch of
`--demo` runs takes 30+ min on the cloud container, so run it in the background.

## Monetization (Guillaume, 2026-11-14)

- Free-to-play on Google Play. The spec is `docs/monetization.md` (decisions dated inside); build from it.
- Menus never talk to a billing or ad SDK: purchases go through `Store` (`scripts/store.gd`, async
  `buy(id, done)`, `price(id)`), ads through `Ads` (`scripts/ads.gd`: `rewarded_ready`, `show_rewarded`,
  `maybe_interstitial`, `ads_removed`), and every tunable number lives in `scripts/monetization.gd`.
  Debug and `preview` builds use stubs (a purchase is granted at once, a "video" grants after
  `Ads.stub_delay`), so everything is testable without accounts. A store build must never carry
  `preview` (the stub would give purchases away) nor `self_update`.
- A reward is granted only when the ad was watched to the end; "No ads" grants every reward at once.
  Nothing paid touches race times; Reset progress never takes a purchase back (store.cfg is apart).
- The app id is temporary and will change: reconfirm it with Guillaume before any Play upload,
  Play product, AdMob app or ad unit.
- Export presets: "Android" is the test APK (CI adds `preview,self_update`), "Web" gets `preview` in CI, and
  "Android Play" is the store AAB (Gradle): never give it `preview` or `self_update` (`tests/store_build_test.gd`).
- Shop: the Garage lists what is for sale under the swatches (Starter pack, No ads, coin packs); a bundle's
  contents count as owned (`Store.owns` checks `includes`); coin packs are consumables that pay coins each time.
- A GDScript parse error in `main.gd` (e.g. `:=` on an untyped value) makes every `SceneTree` test that
  loads `main.tscn` hang instead of failing, and `--import` doesn't report it: run tests under `timeout`
  and grep their output for `SCRIPT ERROR`.
- Tests: `Daily.fake_day` and `Monetization.fake_now` fake the date and clock. A `SceneTree` test that
  leaves lambdas in a static var (e.g. `Store.on_changed`) aborts at exit: clear them before `quit()`.

## Design rules

- Original game: track layouts and art must be original, never copied from another game.
- Targets Android and iOS (web build via WASM).
- Colour roles (Guillaume, 2026-11-13): the UI has no coloured accent. On paper, emphasis is `Paper.INK`
  (bolder, boxed, filled or under the grey marker `Paper.HL`); on dark (HUD, splash, loading ring,
  logo, icon hub) it is chalk cream `#f3efe6` (`C_ACCENT` in `menu_art.gd`, mirrored in `ui.gd`).
  Amber `#f2b134` is the player's car and rope; gold is only for medals and coins (`C_COIN`). Don't
  bring back a blue (or any new) accent colour; `tests/colours_test.gd` checks it (it also counts
  saturated blue pixels in the icons).
- Logo (Guillaume, 2026-11-14): "the medal", a round chalk-cream medal, dark inside, the amber car
  swinging round the tower seen from above with three speed trails. No background behind it
  (Guillaume, 2026-11-14): the icon is the medal on transparent; where an icon must be opaque (store
  icon) it is one flat colour, `ICON_BG`. The Android adaptive icon is the medal filling the
  launcher's visible circle (`ADAPTIVE_SCALE`) on its cream (`ADAPTIVE_BG`), so no dark ring shows
  (Guillaume, 2026-11-14). One source, `scripts/logo_art.gd` (SVG strings, -50..50 box): the
  game draws its frame as a texture and the moving parts in code (`draw_medal`, used by the menu
  header `Logo` and the loading emblem/ring), and the web page `web/shell_template.html` repeats
  the same SVG. After changing it, run `tools/gen_icons.gd` (icon.svg, `icons/`, `store/icon-512.png`),
  `tools/gen_splash.gd` and `tools/gen_web_shell.gd`; `tests/logo_test.gd` fails if icon.svg is stale.
  An inner class of a script cannot call the outer script's static functions: shared drawing goes
  in its own script (`Logo_.draw_medal`), not in `menu_art.gd`'s top level.
- Launch (Guillaume, 2026-11-14): no static splash. The engine's boot splash shows no picture
  (`boot_splash/show_image=false`), only the night colour `#06121b`, and `main.gd` draws the loading
  screen before any slow setup (`booting()`); put new startup work after those frames, never before
  `ui.show_loading`. In the browser, `web/shell_template.html` keeps its loading page up until the game
  calls `window.tetherReady` (its ring fills to `WEB_HANDOFF`, the game's ring goes on from there).
  `icons/splash.png` is kept for the store/icon set but no longer shows at launch.
- Menu look ("Roadbook", chosen by Guillaume 2026-11-11): every menu screen, panel and overlay is a page
  of a rally co-driver's notebook, built from `scripts/paper.gd` (cream ruled `Sheet`, navy `INK`, white
  index cards, tape, stamps, tulip bend diagrams, grey marker). On paper, write in `Paper.INK` (the main
  button's block shadow is `Paper.SHADE`) and coin amounts in `Paper.COIN_INK`; `Paper.ink_of()` darkens a HUD colour for paper. The race HUD and the
  full-screen award / world-unlock shows stay dark. Containers lay out every child, so tape on a
  container is drawn with `Paper.draw_tape()` in a `draw` callback, not added as a `Tape` child.
  The page lies on the desk: a slight tilt, the live world visible round it (home is a smaller sheet
  with the Track of the day as a separate photo). Handwritten notes use `Paper.note()` (Caveat, black
  pen / pencil grey / red) for asides only, never for something you must read to play. Motion is
  paper-like: pages slide in (`_land` in `menu.gd`), marker strokes draw on, medals are stamped
  (`Stamp.thump()`). The in-race pause page stays short (Guillaume, 2026-11-13: it was too busy): where you
  are, Menu / Restart / Resume and one Settings button; options live on the pause Settings page, never on
  the pause page itself. Any full-screen container laid over buttons must have
  `mouse_filter = MOUSE_FILTER_IGNORE`, or it eats their taps (the home bookmarks broke that way).
- Campaign progression: you need Gold (or Pivot) to advance. Gold on an event opens the next one;
  Gold on all 12 events finishes a world (`Campaign.cleared`, `Campaign.GOLD`). Finished worlds are
  saved as `done_<theme>` flags, so a stricter rule never re-locks a world; an event that already
  has a medal stays playable. Covered by `tests/economy_test.gd`.
- World colour on paper (Guillaume, 2026-11-14: the Road Trip page "looked sad"): colour on the
  menus comes from content, never from a UI accent. A world's own colours are `Menu.WORLD_TINT`
  (pale tab) and `Menu.WORLD_INK` (its marker band and its photo tape, `Menu.world_tape()`);
  medals are stamped filled in their metal (`Menu.medal_stamp()`, `Stamp.fill`). Colour stays in
  touches: no full background of world colour behind a page's content (Guillaume tried it on the
  Road Trip events and didn't like it, 2026-11-14).
  Landscape on a phone (~800 logical px wide) gets one column of stops: two cut the names.
- Road Trip screens (Guillaume, 2026-11-14): the world select (taped photos) is the only way to change
  world; a world's stops page has no world tabs. A tap on a stop starts its race at once: no page,
  panel or target times per stop (the medal stamped on the line says enough). After a race the list
  scrolls back to that stop (`ev`). The stand-alone event page (`show_event`) is only for Special
  Stages, Two for the Road and the Daily Detour.
  Covered by `tests/swipe_test.gd`.
- Time attack tracks (Guillaume, 2026-11-13): a track is open in Time attack once a campaign event on
  it is unlocked (`Campaign.attack_tracks()`); shut ones are greyed with a padlock and skipped by the
  swipe. Tracks raced before the rule were kept as `[attack]` flags (`attack_gate`). So every track
  must appear in some campaign event, or it can never open (`tests/attack_unlock_test.gd` checks).
  2-player races and the Track of the day ignore the lock. A menu test that needs every track open
  sets those flags in memory (see `tests/swipe_test.gd`).
- Time attack is the Standard layout only (Guillaume, 2026-11-13): one record and one ghost per
  track. Reverse / Obstacles / Collect live in campaign events and the Track of the day (whose
  `kind` is not "attack"); 2-player races keep all four (`Menu.variants_for()`). The world is one
  chip in the track screen's header that steps through opened worlds (`_world_chip`), not a grid.
  Its list cards are the road and its name, with the Standard medal once won (`Menu.attack_medal()`).
  Covered by `tests/time_attack_test.gd`.
- Special Stages (Guillaume, 2026-11-18): time and rank only, never medals. A stage keeps its own
  best lap and ghost (`Records.stage_key`, seeded once from the old shared Standard record), so a
  stage time never earns a Road Trip medal, medal coins, the Gold ghost or a medal pace on the HUD
  (the gap is to your own best). Cards, the stage page and the results show the best and its rank
  (`Ranking`, `scripts/ranking.gd`): the world rank always, plus the narrowest of continent /
  country / zip code once that region has `Ranking.OPEN_AT` players. Ranks come from the board
  server in `server/` (Cloudflare Worker + D1, deploy steps in its README; it reads the region from
  the connection); while `Ranking.URL` is empty nothing is sent and ranks read "offline". Covered
  by `tests/stage_rank_test.gd` (a fake board server) and `node --experimental-sqlite server/test.mjs`.
  Tests that need a medal-paying Time trial use a `campaign` event, not `attack`.
- Off the Map (Guillaume, 2026-11-14): a custom run (any track, world, mode, layout, lap count,
  rival level), reached from a small taped paper scrap on the home page ("off the map", under the
  Track of the day photo in landscape, at the page foot in portrait), not a numbered line.
  Nothing is locked there, and nothing is saved from it: no record, ghost, medal, coin, award or
  Daily Detour (`main.gd` `free_run`; the event's `kind` is "custom"). Anything new that saves or
  pays after a run must skip a free run too. Picks are kept in settings (`Menu.custom_picks()`).
  Covered by `tests/custom_game_test.gd`. In `main.gd`, never name a member `free`: it shadows
  `Object.free()` and the script fails to parse.
- Race vs Time trial scoring: a Race is won by the first car over the line; time penalties (+1 s per
  post, +0.25 s per missed gem) only exist in Time trial (`Race.OBS_PEN`, `TOKEN_PEN`). Anything that
  says where the player finished (results title, HUD position, medal) reads `Race.result()` /
  `standings()`, never its own sort. Covered by `tests/race_results_test.gd` (the Twin Bend case).
- Release grade (Guillaume, 2026-12-02): letting go is graded Perfect / Good / none by how far the heading is
  from the bend's exit (`Race.release_grade`, windows `GRADE_PERFECT` / `GRADE_GOOD`), feedback only, never score.
  The grade sets the release wind and camera widening (`WorldView.WIND_BY_GRADE`, `WIDEN_BY_GRADE`). A release with no grade gets
  neither, and the release sound is a flat click: letting go adds no speed, so nothing may sell a speed kick
  (Guillaume, 2026-12-12). "Clean" is
  already the no-touch streak's word, so grades never use it. After changing the driving rules, rerun
  `tools/release_grade_sweep.gd` and check Perfect still covers the fastest angles.
- Tether: fixed length, set by the distance to the tower at the moment of hooking. It never
  shortens (no ratchet, no reel-in) and never pays out; hooked early, the rope hangs slack until the
  car swings out to that length. Grab timing alone sets the line. After changing the driving rules,
  rerun `tools/gen_medals.gd` (then `tools/gen_gold_ghosts.gd`) and bump `LAYOUT_VERSION` in `scripts/records.gd` (old times were set
  under the old rules). The bump drops best times and ghosts only: medals live in their own keys
  (`medal_trial`, `medal_race` in `records.cfg`), so anything a player earned must be saved as its
  own value, never only worked out from a time the bump erases.
- Track pieces (2026-12): a track def can carry `"boosts"` (straight k, place f, side -1/0/1: a strip
  that throws the car to `Race.BOOST_K` x cruise speed), mirrored like jumps in Reverse. Used by
  Slipstream and Catapult (sand); covered by `tests/pieces_test.gd`. Towers never move: sliding
  towers on rails were taken out (Guillaume, 2026-12-06: "It adds an element of luck in what should
  be a skill game"); don't bring back anything that makes the line depend on when you arrive.
- Bridges (Guillaume, 2026-11-13): the stretch of deck right above the lane below is a see-through
  window in the world's material (clear ice, timber planks, carved lattice, steel grating), so a car
  under a bridge never vanishes; visual only (`_window_spans`, `_window_mat` in `world_view.gd`).
  `track.bridges[k]["under"]` is not always the lower road (the height solver can swap levels):
  compare `height_at` of both passes, as `WorldView._crossings()` does.
- The race camera stays fairly top-down (68°) while the player steers, so lines through bends stay
  readable. Near the circuit's outer edge the view slides inward instead of centring on the car
  (`WorldView.frame_on_circuit`; Guillaume, 2026-12-03: "no need to show that much of the landscape
  outside of the circuit"), keeping the car within the middle half of the screen. The view must never jolt (Guillaume, 2026-12-04:
  "can be too wavy"): its stops are eased (`FRAME_KNEE`) and it follows in two eased stages (`WorldView.follow_step`);
  don't add a hard clamp or a single stiff lerp to the gameplay view (the "wavy camera" case in `tests/camera_test.gd`). Low cinematic shots (`WorldView.CINE_SHOTS`, picked in `main.gd` `_pick_shot`) are only
  for moments nobody steers: countdown, finish/results, the tutorial's cards and frozen bends.
  No shot comes closer than `WorldView.CINE_MIN_DIST` (5.5 m): closer, the low-poly cars stop
  reading as toys and their facets show (Guillaume, 2026-11-16; checked by `camera_test`).
  The start and after-finish shots stay well off the ground and back from the car (Guillaume, 2026-12-04: both were
  "too close"), and take no mist; only the low tutorial shots keep the fog that hides the world's edge (`"mist"` in `CINE_SHOTS`).
  After a finish the cars drive on behind the results (AI drives the player's car; their events
  are dropped except skids/sparks) and the results panel sits to one side so the chase cam shows it.
