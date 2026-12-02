# Notes for agents

Perigee is an original one-button orbit-hopping game for iOS and Android. It started as a single HTML canvas
file (`web/index.html`), wrapped as an Android WebView app (`android/`). On 2026-11-16 Guillaume decided to
build the full game in Godot 4.7: the folder is now also a Godot project (`project.godot`, `scripts/`), a port
of the web game. On 2026-11-17 Guillaume made the Godot game the Google Play build too. The web game and its
WebView APK stay as the reference for how the hop should feel.

The full-game plan (Claude Doc): https://claude.ai/artifact/5FQoqmDzx2NUVddVyQR8by. Check its
"Decisions and open questions" before assuming platform, business model or online features.

## Pull requests

- Merge via auto-merge (squash) once the required **CI gate** check is green (root `AGENTS.md`).
- Add a **Try it** section to the PR body once the PR number is known:

  ```
  ## Try it
  - Play in the browser: https://guillaumefont.github.io/games/perigee/pr/<N>/
  - Android APK: https://guillaumefont.github.io/games/perigee/pr/<N>/perigee.apk
  - Web prototype (reference): https://guillaumefont.github.io/games/perigee/pr/<N>/prototype/
  ```

## Build numbers

- Build number = 1000 + run number of the **Perigee builds** workflow, as for the other games. It is the
  `versionCode` of both APKs (Godot: stamped into `export_presets.cfg` by CI, the committed value is a placeholder;
  WebView: read from the `BUILD` environment variable by `android/build.gradle`). Don't hard-code one.
- All APKs share one app id (`io.github.guillaumefont.perigee`) and `android/debug.keystore`, so a PR build installs
  over the main build, and the Godot and WebView APKs install over each other.
- The Godot test APK updates itself (next section); the WebView APK and the Play build don't.

## Self-update (Godot test APK, as in Star Breaker)

- The main scene is `scenes/boot.tscn` (`scripts/boot.gd`): at launch it fetches `update.json` from Pages and, if
  a newer build was made for the same **shell**, downloads `perigee.pck` (the whole game), checks its size and
  SHA-256 and loads it over the bundled game with `ProjectSettings.load_resource_pack()`. No reinstall needed.
- The shell id (stamped by CI into a `[perigee]` section of `project.godot`, with the build and update urls) hashes
  what a pack can't change: Godot version, `project.godot`, `export_presets.cfg` and the updater (`boot.gd`,
  `boot.tscn`). Editing any of those makes the app offer the new APK instead ("Download update" or "Play this
  version"), so avoid needless changes to them.
- `boot.gd` must not use any game class (`Sim`, `Hud`, `Sfx`, ...): touching one before the pack loads would keep
  the bundled version. Tests and tools load `scenes/main.tscn` directly.
- PR APKs follow `pr/N/update.json`, then main once the preview is gone.
- The start card's build line (`hud.build_button`) shows the running build and, after a quiet check of
  `update.json`, "New build N · tap to update". Tapping it restarts the app (`main.refresh_game()`) so the launch
  check loads the new pack; the web page just reloads. It restarts **only when a newer build is out**: a tap with
  nothing new checks the server first and says "up to date" (or "can't check (offline)") instead.
- **The Play bundle never self-updates** (Google Play forbids apps downloading their own code): CI deletes the
  update urls before exporting "Android Play", and that preset has no internet permission. Only preset "Android"
  (the test APK) has `permissions/internet`. `tests/update_test.gd` checks both.

## Godot game

- `scripts/sim.gd` holds every rule and must stay deterministic: advance only with `step()` (fixed `DT`,
  120 Hz), and take every random choice that changes the game from `sim.rng`. Looks-only randomness
  (particles, stars, shake) uses `main._vis`. Never read the frame time or `randf()` in the sim.
- Leaving the play area kills, so it is part of the rules: every device plays the same fixed
  `Sim.PLAY_W` x `Sim.PLAY_H` (400 x 700), never the screen size. The view scales it to fit (`main.view_scale`,
  `main.play_scale()`) and `main._draw_frame` veils whatever the screen shows beyond it (bands above and below on
  tall phones, at the sides on tablets). World drawing must go through `view_scale` (see `glow.gd`).
- Moons are numbered by `sim.moons_made`, a running counter. (The web game numbers them by the list length,
  which repeats once far moons are culled, so its difficulty stops ramping after ~12 moons; `sim_test.gd`
  guards against that in the port.)
- The view interpolates between the last two steps (`px/py`, `cam_px/cam_py`). New moving things need
  their previous position kept the same way.
- Fuel (the hidden timer that used to end long flights): each flight has `Sim.MAX_FLIGHT` seconds; when it runs out
  the run ends with "Ran out of fuel" (leaving the screen is still "Drifted off into the dark"). `sim.fuel_left()`
  reads it, and every catch refills it. The view draws it as a gauge ring round the ship in flight (`main._draw_fuel`),
  sand while there is plenty and blinking coral in the last `Sim.FUEL_LOW` seconds (no blink with reduced motion).
- `main.advance(delta)` is the whole frame; tests call it with process turned off.
- Game input goes through `_unhandled_input` (left mouse button, emulated from touch, plus Space/Enter), so
  HUD buttons that take the tap must not pass it on. Keep `focus_mode = FOCUS_NONE` on buttons so Space
  never activates them.
- The save file is `scripts/save_data.gd`: add new fields to `DEFAULTS`; to change a field's meaning bump
  `VERSION` and add a step to `_migrate()`.
- Scoring (perigee combo and leaps, Guillaume's picks of 2026-11-16) is in `sim.gd` with the same numbers as
  the options page demos: a catch at depth >= `PERIGEE_DEPTH` (0.6) is a perigee worth `2 x mult`; perigees,
  sparks and skipped moons raise `combo`, a shallow catch resets it; `mult = 1 + combo / 2`, up to 5. Catching a
  moon past the next one is a leap (`LEAP_POINTS` 3/9/18 by moons skipped, times `mult`); skipped moons count as
  passed. A graze (within `INNER_GAP` of a surface, not caught) is +1 once per moon per flight.
- Combo milestones (Guillaume, 2026-12-02: "reward long combos"; the multiplier tops out at combo 8): each time the
  combo climbs past `Sim.MILESTONES` (15, 25, 40, then every `MILESTONE_EVERY` 20) it pays `MILESTONE_POINTS` (20/40/80,
  not multiplied) and a gold flourish (`milestone` event). 15, 25 and 40 also pay `MILESTONE_SPARKS` (1) bonus spark
  once per run each (`sim.milestone_sparks`, banked by `main._bank_sparks()`). At ×5 the HUD's combo line names the
  next milestone. Voyage points marks were re-suggested by `tools/par_times.gd` after this; rerun it if these change.
- Kinds of moon (`Planet.kind`): `twin` (a linked pair with the same `k`, sharing a figure-eight ring; catching
  either counts both), `retro` (the orbit reverses: `vt` starts negative and eases through zero), `pulsar` (the ring
  only catches while `lit(t)`). `sim.recipe.mix` weights them; an empty recipe is the endless mode and rolls nothing,
  so its worlds stay exactly as before. The lab buttons on the start and game over cards run one kind (never for
  the best score); they are for the vertical slice, not for release.
- Voyage (`scripts/voyage.gd`): systems of short sectors, each a fixed seed plus a recipe. Recipe keys the sim
  reads: `moons` (the waypoint is moon `k == moons`; catching it sets `state = "clear"`), `k_offset` (starts the
  difficulty curve further on), `zigzag` (for each `k`, moon k+1 sits off to the side and moon k+2 back in line with
  k, a shortcut line to leap), `mix`. Stars: clear, under `par`, the sector's goal. Pars come from
  `tools/par_times.gd` (bot best + 35%); rerun it after changing a sector or the rules, and keep `voyage_test.gd`
  green (the bot must clear every sector). Progress is `save.data.voyage[id] = {stars, score, time}`.
- The route (Guillaume, 2026-11-17: "a map that shows levels", at least a dozen): 18 levels in 3 systems of 6, Cradle
  (twins), Backwash (retro moons), Lantern (pulsars), numbered 1-18 along the route (`Voyage.level_number`; the HUD and
  clear card say "Level N", sector ids like `2-3` stay the save keys). The map is `scripts/voyage_map.gd` (VoyageMap,
  built by Hud): one scrolling, winding path of stops showing stars and medals, a padlock on locked ones, a pulse on
  the furthest open one (`Voyage.current_id`), and a reward stop after each system with its all-stars cosmetic. Tapping
  a stop opens its level card (goals, each medal's next tier and sparks, best run, Play). The test bot waits for a
  pulsar's ring to be lit; sector seeds were picked so both bots clear every sector, then `tools/par_times.gd` set the
  pars and points marks.
- Light and feel (Guillaume, 2026-11-22: "what would drastically improve graphics"), looks only, never the sim:
  `scripts/sky.gd` (SkyLayer, a child of Main with `show_behind_parent`) draws the sky gradient, a nebula made once
  from seamless noise (96x192, tiled up the sky), far planets, twinkling stars and the odd shooting star, each at its
  own parallax. `scripts/glow.gd` (GlowLayer, a child drawn over Main with additive blending) is a cheap bloom: halos
  from one texture (`main.bloom_texture()`) on moons, ship, combo-tinted trail (`GlowLayer.combo_color`), sparks and
  particles, plus catch shockwaves (`main.shockwaves`) and the screen flash (`main.pulse`). Score text pops in
  (`main.popup_scale`), outlined, above the caught moon. Reduced motion drops the flash, the pop and shooting stars;
  high contrast dims the nebula. Main still draws 560 throwaway numbers from `_vis` where the old star field did,
  so the worlds' seeds that tests pin with `vis_seed` stay the same. `tests/fx_test.gd` covers it.
- Moons with character (Guillaume, 2026-12-02: "give moons more character"), looks only: `scripts/moon_look.gd`
  (MoonLook) draws every moon body. Each moon is one of four worlds, `rock` (craters), `bands` (gas stripes with a
  drifting storm), `ice` (frost caps and bright cracks) and `magma` (dark crust with glowing seams that breathe),
  picked by `MoonLook.look_of()` from a hash of `pl.k` (twins share theirs; moon 0 is always rock). About one plain moon
  in three has a moonlet circling it (`has_moonlet()`), and a caught moon bounces (`bounce(pl.flash)`, none with reduced
  motion). Surfaces are 96 px white textures made once and tinted with the palette colour, so palettes keep their
  colours and lightness steps; one shared `shade` texture on top lights the moon from the upper left. Never take
  numbers from `sim.rng` or `main._vis` for looks like these. `tests/moons_test.gd` covers it.
- Medals (`scripts/medals.gd`, drawn by `scripts/medal_icon.gd`), Guillaume's ask of 2026-11-17: each sector has a
  speed medal (bronze at par, silver at 88%, gold at 76% of par), a points medal (the sector's `points` marks,
  suggested by `tools/par_times.gd`: 40/75/110% of the bot's all-perigee score) and an all-stars medal (3 of 3 stars);
  each system has an all-stars medal, and Drift has points medals by one run (`Medals.DRIFT_POINTS`). They are read
  from the best records the save already keeps (`voyage[id]`, `best`). Medals are rewards (Guillaume, 2026-11-17):
  the first time a tier is won it pays bonus sparks onto the unlock track (`Medals.REWARD_SPARKS` 1/2/3 per tier,
  3 for a sector's stars, 20 for a system's; rebalanced from 2/3/5, 5, 25 when the route grew to 18 levels, so every
  medal pays 330 of the track's 420 sparks), and a system's all-stars medal also unlocks a cosmetic that is never on
  the track or for sale (`Unlocks.REWARD_ITEMS`: Laurel ship, Eddy trail, Lantern ship). Paid reward ids go in `save.data.rewards`
  so each pays once; `main._bank_sparks()` pays them after a run's records are saved. Keep them earned only by
  play: purchases must never earn, upgrade or skip a medal or reward, and a future double-sparks purchase must not
  double reward sparks. `voyage_test.gd` checks the bot wins
  speed gold and points silver in every sector, so rerun `par_times.gd` after changing a sector.
- Rush and the Drift boards (Guillaume, 2026-11-21: boards for "the further you can go" and "the most points", plus
  "find a way to reward fast runs"). Rush is in `sim.gd`, Drift only (`rush_on` = an empty recipe): every
  `Sim.LAP_MOONS` (10) moons is a lap on a clock shown under the score ("Lap 3 · 7.2 s · par 18 s"); a lap within
  `Sim.LAP_PAR` (18 s) wins a speed star, `RUSH_POINTS` + `RUSH_PER_SECOND` per whole second to spare, and one bonus
  spark (`main._bank_sparks()` adds `sim.rush_stars`). Leaps count their skipped moons, so shortcuts are the way to
  very fast laps. The par is a first guess from `tools/drift_pace.gd` (the bot averages ~16 s a lap). The boards are
  `scripts/leaderboards.gd`: "Farthest" (moons reached) and "Top score", best 10 each in `save.data.boards`, each entry
  badged with its speed stars, perigees and leaps. Only Drift runs are entered (not lab, Voyage or the tutorial).
  They are local for now; online boards should subclass `Leaderboards` (override `submit()`/`top()`) so the HUD and
  main.gd don't change. Purchases must never touch an entry, a speed star or a lap par.
- Tuning from playtests (Guillaume, 2026-12-02: replace the guessed pars and medal marks with real play). Every
  launch and every run that ends (game over, clear, or left from pause) is noted in a play diary,
  `scripts/playtest_log.gd` (`main.playtest`, `user://save.playtest.json`, next to the save but not in it): mode, sector,
  outcome, time, score, moons, perigees, leaps, best combo, sparks, Drift lap times, aim guide, `sim.W`/`sim.H`, seed.
  It never leaves the device by itself: Settings' "Copy play data" puts it on the clipboard for the tester to send.
  `python3 perigee/tools/playtest_report.py files...` reads those copies and suggests Voyage pars, speed medal factors,
  each sector's points marks, `Sim.LAP_PAR` and `Medals.DRIFT_POINTS` as percentiles of real runs (`TARGETS` at the
  top of the script), and says which testers came back on another day. Runs from different play area sizes don't
  mix (a taller area is easier). After applying new pars or marks, `voyage_test.gd` still needs the bot to win speed
  gold and points silver everywhere: if a real-play mark is below the bot, keep the bot's number. Keep the diary
  free of names or contact details, and update `web/privacy.html` if it records anything new.
- Audio is original and generated: `tools/audio/compose.py` (numpy + ffmpeg) writes the music track and every
  sound effect to `audio/` as Ogg. Edit the script and rerun it rather than editing the files; keep the effects in
  D major pentatonic so they sit on the music. The music loops through `loop=true` in its `.import` file (a looping
  Ogg is fine on Android; looping WAVs are not). Music plays on the "Music" bus, effects on "Sfx" (`Sfx.ensure_buses()`).
- First run: until `save.data.tutorial_done`, the start card's tap starts the tutorial (`main.start_tutorial()`,
  a fixed seed and the recipe `{"moons": 6, "rescue": true}`; `rescue` turns a death into a return to the moon of the
  last fling, so the tutorial never ends in game over). Settings' "How to play" replays it. Tests that expect the start
  card to start Drift set `tutorial_done` from `main.ready` (see `game_test.gd`).
- Settings live in `save.data.settings` (volumes on the Music/Sfx buses, vibration, aim guide, reduced motion,
  high-contrast rings). Assists may change what you see, never how points are scored. The future Daily must record
  whether the aim guide was on.
- The spark unlock track (`scripts/unlocks.gd`): all-time sparks (`save.data.sparks`, banked by `main._bank_sparks()`
  at the end of every Drift and Voyage run) unlock cosmetics in a fixed order; `save.data.equipped` holds one id per
  kind (ship, trail, palette, sky). No random rewards. Cosmetics are drawn by `scripts/looks.gd` (ships, trails) and
  `scripts/sky.gd` (`SkyLayer.set_theme`, colours in `Unlocks.SKIES`) and must stay looks-only; palettes keep four moon
  colours apart by lightness too, and skies stay dark behind the moons. The Hangar card shows the track, one section
  per stretch, in a scrolling list that opens on the next item, and equips items.
- The track is long on purpose (Guillaume, 2026-12-02: free to play, purchases only speed up progress): 41 items to
  10,000 sparks in four stretches (`Unlocks.STRETCHES`: Launch, the old 10-item track at its old marks, then Orbit,
  Deep space, Far reaches), each stretch's steps longer than the last. Medals pay ~330 sparks, so collected sparks
  carry the track and a future double-sparks purchase or spark pack has something to speed up. Pace is a guess
  (~150 sparks a day finishes it in about two months); tune it with playtest data. Never move an existing item to a
  higher mark (it would lock what a player has), and `unlocks_test.gd` keeps medals under a tenth of the track.
- `web/`, `android/` and `store/` have a `.gdignore`, so Godot never imports them.
- Android uses the Compatibility renderer, like Star Breaker (the Vulkan Mobile renderer hitched and crashed
  on Guillaume's Pixel). Don't run GDScript on worker threads, and don't use looping `AudioStreamWAV`s or
  `AudioStreamPolyphonic` (both crashed Star Breaker on Android).

- Daily (Guillaume picked "Voyage sectors + Drift + Daily", 2026-11-16; built 2026-12-02): `scripts/daily.gd`. One run a
  day, the same for everyone: the day is the UTC date, the seed is FNV-1a of `perigee-daily-YYYY-MM-DD` (never
  `String.hash()`, which may change between Godot versions) and the recipe is plain moons plus the day's featured kind
  (twin, retro or pulsar) with the lap clock on (recipe key `rush`). The first run of the day is scored and counts as used
  the moment it starts (`Daily.begin`), so quitting can't buy a retry; a scored run left from pause keeps its score. Every
  later run that day is practice on the same layout: it pays no sparks and never changes the day's score. Practice only
  comes after the scored run. The Daily never touches Drift's best, medals or boards. Save: `save.data.daily`
  (day -> entry, last 60 days) and `daily_best_streak`. `main.clock` is the time source tests swap. The fixed play area
  (`Sim.PLAY_W` x `PLAY_H`) keeps a Daily score comparable between phones.

## Web prototype

- Everything is inside one IIFE in `web/index.html`. `window.perigeeTest` is a read-only view of the game
  state for the play test; keep its fields (`state`, `score`, `hops`, `holding`, `player`, `planets`) working.
- It must stay self-contained and work offline: no CDN scripts or remote fonts (the play test fails on
  any network request). Add assets under `web/`; the Gradle build copies all of `web/` into the APK.
- Known quirk, kept on purpose as the reference: the difficulty stops ramping after ~12 moons (see above).

## Android and Google Play

- The Play bundle is the Godot game: export preset "Android Play" (Gradle build, AAB, target SDK 36), built by the
  **Perigee builds** workflow, which installs Godot's build template into `android/build/` (gitignored) right
  after the WebView APK is built there. On `main` it is signed with the upload key (secrets
  `PERIGEE_UPLOAD_*`; Godot uses one password for keystore and key), on PRs with the test key.
- `android/` is also the WebView app's Gradle project (AGP 8.11), now only for the reference APK. Cloud sessions
  can't reach Google's Maven repository, so Android builds are only checked by the workflow.
- Never commit the upload key.
- `web/privacy.html` must describe what the app really collects (today: nothing, everything stays on the device);
  update it, and the Data safety answers in `store/listing.md`, before adding any SDK, purchase or data. CI
  publishes it at the site root (`/perigee/privacy.html`), the URL the Play listing uses. Launch steps are in
  `store/README.md`.

## Tests

- `tests/sim_test.gd` (rules: bot, replay, difficulty ramp, momentum, game over), `tests/game_test.gd`
  (scene: input, HUD, save, pause/resume, settings) and `tests/voyage_test.gd` (sectors, stars, unlocks, Voyage
  screens) `tests/onboarding_test.gd` (tutorial, settings), `tests/unlocks_test.gd` (unlock track, hangar) and
  `tests/update_test.gd` (self-update: pack download and checks, APK offer, Play build) and `tests/boards_test.gd`
  (Drift boards, speed stars on the game over card) and `tests/fx_test.gd` (light and feel) and `tests/daily_test.gd` (the Daily) and `tests/playtest_test.gd` (play diary) and `tests/moons_test.gd` (moons' looks) run in `perigee-test.yml` (check "Perigee headless test").
  Each prints `SIM TEST DONE` / `GAME TEST DONE` / `VOYAGE TEST DONE` / `ONBOARDING TEST DONE` / `UNLOCKS TEST DONE` / `BOARDS TEST DONE` / `FX TEST DONE` / `DAILY TEST DONE` / `PLAYTEST TEST DONE` / `MOONS TEST DONE` last; `tools/playtest_report.py --selftest` prints `PLAYTEST REPORT DONE`; CI greps for it. A new test file gets a step there.
- `tests/prototype_play_test.cjs` tests the web game in Chromium; CI greps for its last line, `PLAY TEST DONE`.
- Every change comes with a test of what it should do; a bug fix gets a regression test.
- Screenshots of the Godot game for reviews: `tools/screenshots.gd` (see README).
