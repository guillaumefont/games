# Notes for agents

## Pull requests

- Work on a branch and open a PR against `main`.
- **Merging:** see the root [`AGENTS.md`](../AGENTS.md): auto-merge only, once all checks are green
  (the required **CI gate** check).
- Add a **Try it** section to the PR body with the preview APK, once the PR number is known:

  ```
  ## Try it
  - Android APK: https://guillaumefont.github.io/games/aurite-front/pr/<N>/aurite-front.apk
  ```

## Layout

- `godot/`: the main version, Godot 4.7.2 (GDScript), exported to Android. Renderer: Mobile (Vulkan), with automatic fallback
  to GL Compatibility on devices without Vulkan (`rendering_device/fallback_to_opengl3`). Some phone GL drivers
  drew huge stretched triangles in Compatibility, so keep Mobile as the default and keep MultiMesh buffers fully
  initialised (`View3D._batch` uploads zeros first and hides empty batches).
  Test locally with `xvfb-run godot --path godot` (needs `mesa-vulkan-drivers`); add
  `--rendering-method gl_compatibility` to check the fallback.
  See `godot/README.md` for the scripts and controls.
- `web-3d/`: the low-poly 3D browser version the port is based on (one HTML file). Reference only.
- `android-webview/`: older Android WebView wrapper around `web-3d` (`build.sh`, no Gradle). Not built by CI.
- `web-2d/`: original 2D prototype. Archived.
- The game is called "Aurite Front". Team colours follow the faction (`D.FCOL`, set per match by `D.set_team_colors`):
  the Vanguard is blue `#3fb4e8`, the Ashen Pact red `#e0423a`, the Hollow Choir green `#3cc457`. Guillaume, 2026-11-14: the game is red themed, so
  campaign I is played as the (red) Ashen Pact and campaign II as the Vanguard.

## Hollow Choir (third faction; campaign III)

- The Choir's rules were rebuilt in the faction redesign: see "Hollow Choir (phase 5)" below. What follows here still holds.
- Faction-only types have `fac: "choir"`; shared types the Choir does without have `no: ["choir"]`, and
  `D.sub(fac, type)` gives the faction's stand-in (`refinery` → `garden`, `rifle` → `thrall`, `arty` → `geode`).
- Tunnels: `Sim.plan_tunnel` (from `group_move`), `tunnel_tick`, `_emerge`. A unit in a tunnel has `intun > 0`: it is
  hidden, unselectable and skipped by separation. `under` (tunnels and moving sappers) makes a unit untargetable and
  undamageable. Handle both in any new targeting or selection code.
- Shard fields are `Sim.fields`, drawn in `View3D.draw_parts`. Unit limits (`lim`, the Cantor) go through `Sim.at_limit`.
- New sounds (`shard`, `geode`, `burrow`, `ack_choir`) are in `tools/synth.py`. Re-rendering every sound on another
  numpy version changes the old files slightly, so copy only the new ones into `sfx/`.

## Faction redesign (Guillaume 2026-11-21: "Implement factions")

- Design: Claude Doc "Aurite Front: asymmetric factions proposal" (https://claude.ai/artifact/87i89SVadBBZEWp5AxmL81),
  with a Stats sheet tab. Flavour: Vanguard = high tech (flown in from the fleet), Pact = raw power, Choir = alien mutant.
  Order: groundwork, then Pact, Vanguard, Choir, then balance, each its own PR. Guillaume, 2026-11-21: "Finish the works
  don't ask at every step" and "Don't forget to show a preview" (screenshots in the project's faction-previews folder).
- Groundwork (phase 2): `D.RULES[fac]` holds each faction's rules (`power`, `place`, `cap`, `prod`); read them through
  `D.rule(fac, key)`, `D.producer(fac, cat)` or the Sim helpers `uses_power`, `producer(team, cat)`, `cap_max`,
  `cap_used`, `cap_full`. Never use `D.PRODUCER` directly. No faction runs on the old shared rules any more.
- Unit cap: buildings raise it with `capAdd`, units use `capCost` (defaults per category in `D.CAP_COST`). The HUD shows
  UNITS instead of POWER for factions with a cap and without power (`UI.cap_parts`, `UI.power_parts`).
- Living fields: `Sim.vit` (0..100 per ore tile), `ore0` (start amount), `touch_t`. Take ore only through
  `Sim.take_ore(i, n, drain)`: an earner's `drain` is the vitality lost for emptying a whole tile (harvester and garden
  20 today; negative heals). Rested tiles (`D.FIELD.rest`) regrow up to `ore0 * vit / 100`. At 0 a tile is dead for good
  (`field_dead`): grey stumps in `View3D.upd_ore`. `AF_MODE=fields` shoots fresh, tired and dead fields.
- `groundwork_tests()` in `tests/sim_test.gd` checks each faction's rules and field drain, death and regrowth. A test that
  changes `D.RULES` or `D.BLD` must restore them after itself.
- Ashen Pact (phase 3): `RULES.ashen` has `cap` (Hearths +10, the Yard +20) and `swap`. With `swap` on, the shared type
  names (`rifle`, `barracks`, `refinery`, `harv`, ...) mean the faction's own (`FACS.ashen.sub`) everywhere: `Sim.tr_t`
  translates in `spawn_unit`, `add_building`, `count` and mission tech lists, and `req_of` drops a requirement the faction
  has no stand-in for (`""`). So missions and the AI can keep saying "barracks". Use `d.dock` (ore drop-off) and `d.door`
  (units roll out) instead of literal type names. Mechanics: Furnace `burn` (aurite per second; a cold one makes no
  power, `Sim.fuel_reserve` keeps `D.FUEL_KEEP` seconds of fuel out of spending), Hearth `muster` (`Sim.muster`, once a
  match), unit `tough` (less bullet damage), `pack` (trained as several), `charge` (boars: x3 first hit, knockdown via
  `e.stun`), `ram` (Ram Bike runs infantry over), `bldOnly` (Kettle Ram), `salvo`, `w2` (second weapon with its own
  target and `cd2`). Wrecks: `Sim.wrecks` (`D.WRECK`), left by destroyed ground vehicles, drawn charred by
  `View3D.sync_wrecks`; a Scrapper (`scrap`) revives one above `revive` or strips it for aurite. `pact_tests()` checks all
  of it plus a 10 minute Pact AI game. `AF_MODE=pact` shoots the base, every unit, a charge, a wreck and the MUSTER button.

## Building upgrades (Guillaume 2026-11-14: "allow structure upgrade, for example the reactor to a superreactor")

- `D.UPG[type]` holds each upgrade (cost, time, req, say, plus the stats it replaces); `D.BLD2[type]` is the merged
  upgraded def. An upgraded building keeps its `type` (so counts, requirements and the AI build order still work) and
  gets `b.lv = 2`, `b.d = D.BLD2[type]`. Read stats from `b.d`, not `D.BLD[b.type]`, in any new building code.
- `Sim.start_upgrade` / `cancel_upgrade` / `upd_upgrade` (paid over time like a queue) / `finish_upgrade`; `upg_block`
  gives the reason a building cannot upgrade. Effects: `d.pwr`, `d.yield` (refinery deliveries, garden harvests),
  `d.speed` via `Sim.prod_speed` (training speed of the producer's category), weapon stats.
- Models: `Models.get_model(..., lv)` adds `_upgraded()` parts; the view rebuilds a building's model when `e.lv`
  changes and plays a reveal (`View3D._anim_upgrade`). `AF_MODE=up AF_SHOT=dir` shoots every base/upgraded pair per
  faction, a running upgrade, the reveal and the button.
- AI: upgrades in skirmish, in campaigns only on Hard (`ai_ups` in `ai_think`), to keep Normal beatable.
  `upgrade_tests()` in `tests/sim_test.gd` checks this and each effect.

## Self-update (`godot/scripts/updater.gd`, Guillaume 2026-11-14)

- Installed games update themselves: the `Updater` autoload (listed FIRST in `project.godot`) fetches `version.json`
  from the build's Pages folder on launch and on resume, downloads the newer `aurite-front.pck` into `user://update/`,
  and mounts it at the next launch in its `_init`, before any other game script loads. The menu's top-right line shows
  the build and status; tapping it restarts into a downloaded update. Saves in `user://` are untouched.
- A pack only fits its "shell": the engine version, `project.godot`, `export_presets.cfg`, `updater.gd`, the icons and
  the splash (CI hashes them into `build.json`/`version.json`). Changing any of them means installed games ask for the
  new APK instead, so avoid touching them casually. `updater.gd` must not use other game scripts or classes.
- A pack that fails to start twice is dropped (back to the APK). Locally `build.json` has build 0, so the updater is
  off; `AF_UPDATE=1` forces it on (with a `url` in `build.json`), `AF_UPDATE=0` turns it off.

## CI (`.github/workflows/`)

- **Headless sim** (`sim.yml`): `godot --headless --path godot tests/sim_test.tscn`. Godot exits 0 on script
  errors, so the job greps the log for script/parse errors and for `SIM TEST DONE`, the test's last line.
  Keep that line last when you change the test, and add a step there for any new test.
- **Builds** (`build.yml`): exports `godot/` with the Android preset as a release APK, signed with the committed
  `android-webview/debug.keystore` (or an `ANDROID_DEBUG_KEYSTORE_BASE64` secret). versionCode is
  `100 + run number`, so do not bump `version/code` by hand. It publishes to the `gh-pages` branch with
  `.github/publish-pages.sh` (at the repo root): `main` under `aurite-front/` on the games site, PR N under `aurite-front/pr/N/` (removed when the PR closes),
  each with `aurite-front.apk`, a download page (`.github/pages/index.html`) and `web-3d/`.
  The APK is also a run artifact.
- **Deploy Pages** (`pages.yml`): deploys `gh-pages`, one run at a time. Builds dispatches it from `main`.
  It needs Settings > Pages > Source = "GitHub Actions" and skips until then.

## Before pushing

```
cd godot
godot --headless --import
godot --headless tests/sim_test.tscn   # must end with SIM TEST DONE and no SCRIPT ERROR
```

## Building animations

- Build and sell reveal a building with `Models.cut_material()` (a copy of the lit shader that discards above `cut_y`),
  set as `material_override` only while the animation runs, so finished buildings keep the shared material.
  Sold and destroyed buildings stay in `View3D.recs` until their animation ends (`Ent.end_kind`, `end_t`).
- Check them with `AF_SHOT=<dir> AF_MODE=b xvfb-run godot --path godot`. The test pauses the sim, so it moves
  `S.time` by hand between shots.

## Campaigns

- Missions live in `godot/scripts/campaign.gd` (three campaigns, 8 missions each). Each one draws its own map with
  `MapGen` (rivers, lakes, ridges, mesas, sea, roads, ore) in one of the landscapes in `D.THEMES`, optionally at dusk.
- Goals run in order (`Sim.mission_tick`): destroy_all, kill (types and/or tag), mine, survive, reach, hold, escort,
  rescue, capture. `keep` loses the mission when a hero or the Command Yard is gone. Heroes (`vey`, `furnace`, `harrow`,
  `saint`) and the Convoy Truck are mission-only units (`req: ["never"]`).
- `tests/sim_test.gd` sets up every mission, runs it a minute, then wins it goal by goal by cheating (`solve()`).
  Add a branch there for any new goal kind.
- `AF_MODE=camp AF_SHOT=<dir>` shoots the campaign menu, every briefing, every opening view and a wide map view.
- Campaign III, *The Hollow Song* (Guillaume 2026-11-15: "a third campaign for the burrow", meaning the Hollow Choir),
  is played as the Choir during the Iron Tide war. Since the 2026-11 overhaul it is locked behind II (story order; it was `"free"` before) and each
  mission names its enemy army with `efac` (Vanguard or Pact; default is the old rule). The Cantor is its hero (required in
  1, 4, 6, 8; trainable from mission 7); the Deepmaw (`deepmaw`, mission-only) joins in 6 to 8 and is never required.
  Enemy waves sent at `"harv"` also go for Crystal Gardens. Use Choir types in its data (`garden`, `thrall`), not `D.sub`.
  It has no cutscenes yet (Guillaume has not judged the style of the first batch).
- Story stage (overhaul, 2026-11-17): the music is per faction now (see "Music (faction themes)"). `main.menu_stage()` picks the menu and logo stage from
  progress and `UI.set_stage()` restyles the menus (`UI.stage`, read by WarBG, Insignia, TitleMark, DoorArt, Hazard).
  `AF_STAGE=0|1|2` forces a stage for screenshots.
- Progress is saved per campaign in `user://campaigns.json`. Campaign II (the story sequel) stays locked until campaign I is won
  (Guillaume, 2026-11-14); `main.camp_open()`.
- Wave plans spawn the units they name whatever the mission's `aiTech` says (it is often empty). The test jumps to
  each wave of a wave goal and checks enemies really arrive.
- Heroes are only in some missions (Guillaume, 2026-11-14: not Vey in every mission). Campaign I: Vey in 1, 4, 6, 8
  (required), The Furnace in 6 to 8. Campaign II: Harrow in 1, 2, 7, 8 (required in 1, 2, 7), Iron Saint in 6 to 8
  (required only in 8). Other missions are plain army or base missions; keep `heroes`, `pheroes`, `keep` and the
  "must survive" line in `obj` in step.
- Campaign difficulty (Easy / Normal / Hard on the briefing, saved as `_level` in `user://campaigns.json`):
  `D.LEVELS` shifts the mission's AI tier (`D.DIFF_ORDER`, Easy can reach `recruit`), scales enemy start credits and
  wave sizes (`Sim.scaled`) and delays or advances the first attack. Balance target: Normal must be beatable on a phone
  (Guillaume could not beat Kettleford, 2026-11-14), so early missions keep the enemy off tanks and give the player a
  head start. Check a change with an AI-vs-AI soak (player side driven by `ai_think`) before raising enemy pressure.

## Cutscenes (Guillaume 2026-11-14: "Can you do cutscenes?")

- In-engine, no video: `scripts/cutscenes.gd` holds each scene as data (map borrowed from a mission, cast, shots with
  camera moves, subtitle lines, title cards, actions); `scripts/cutscene.gd` (`CutscenePlayer`, on top of the UI) draws
  the letterbox, subtitles, Skip and fades and drives the camera; `main.start_cutscene` / `play_reel` build the world.
- `Sim.cine` turns off AI, goals and win checks and shows the whole map; `"bare"` skips the mission's units (`gi = 99`, no marks).
  `View3D.cine` is a free orbit camera ({yaw, pitch}); `set_cine_look` swaps the black void for the menus' dusk sky.
- Scene ids: `<camp>_open` plays before the campaign's first mission the first time (seen ids in `_seen` of
  `user://campaigns.json`; the campaign screen has an OPENING button to replay it); `<camp>_<n>` is mission n's intro,
  played on every Begin. First batch: both openings and Embers mission 1. Guillaume wants to judge the style before more.
- Subtitles: short (the test fails over 64 characters), one per shot, large, in the bottom bar. Speakers in `Cutscenes.WHO`.
- Check with `AF_SHOT=dir AF_MODE=cine [AF_CINE=id,id] xvfb-run godot --path godot --fixed-fps 20` (one shot per camera cut).
  `cutscene_tests()` in `tests/sim_test.gd` runs every timeline on the sim.
- New scripts use `preload` constants, not `class_name`: the global class list comes from the installed APK's shell,
  so a class added in a self-update pack would be unknown on phones (cutscene.gd and cutscenes.gd do this).
- Boats: `mob` is a unit's movement class (0 land, 1 water, 2 hover; three A* grids). `shore` buildings need water beside
  them and may go on any seen bank. A finished boat is set down on the nearest open water (`Sim.roll_out`).
- Vanguard (phase 4): `RULES.vanguard` = no power, `place: "signal"`, cap from Command. Signal comes from the Yard and
  Signal Masts (`d.signal`, `Sim.in_signal`, `calc_signal`); a building outside it is `b.dark` (no production, no fire).
  Prefabs take `D.AEGIS.prefab` seconds whatever they cost. Deep Drill: `d.pump`, `d.onore`, `Sim.upd_drill` kills tiles
  and ends `b.dry`. Vehicles and aircraft are ordered at a Landing Zone (`d.pad`) and flown in (`send_dropship`,
  `upd_dropship`; packages are units with `cargo`). Aegis shields: `sh` in a def, `e.sh`/`sh_max`/`sh_t`, `Sim.aegis`,
  the Shield Dome (`d.dome`). Also `cloak`, `jump`, `detect`, `mark`, `pierce`, recovery beacons on wrecks.
  `vanguard_tests()`; `AF_MODE=vanguard`. Not built from the sheet: Kite as a player transport, Engineers planting
  Masts, the Walker crossing cliffs.
- Hollow Choir (phase 5): `RULES.choir` = no power, no cap, `place: "hum"`, `pods`, everything made by `garden`.
  The Hum (`d.hum` on the Yard, Gardens and the Carillon unit; `Sim.calc_hum`, `in_hum`, numbers in `D.HUM`): growths go
  only inside it, Choir units heal and hurry there (`Sim.hum_tick`, `u.inhum`), a Wretch (`wither`) fades outside it.
  A Garden (`grow`, `field`: roots beside live ore, anywhere seen) pays `d.rate` a second, ripens Pods (`b.pods`,
  `Sim.take_pod` when a unit starts), spreads crystal (`spread_crystal`) and ages twice: `D.UPG.garden` then
  `D.UPG3.garden` (`BLD3`, `b.lv` 3). `count(team, "bloom"|"cathedral")` counts aged Gardens, so forms use them as `req`.
  The Hollowing: `Sim.risers` (set in `kill`, raised by `upd_risers`). Mutation: `mut` in a def, `u.kills`, `Sim.mutate`
  (the unit gets its own def copy and `lv` 2, which the view shows as crystal on the model). Fusion: `fuse` in a def,
  `Sim.fuse`, the FUSE button. Keener `cry` sets `jam_t` (no firing) and drops shields. Burster `suicide`. Weapons
  `toll` (infantry only, round the target) and `crush`. Thornglass `thorn`. Units with `free` or `retired` are never
  ordered. `Sim.lacks(team, type)`: the army has no stand-in for a shared type. `choir_tests()`; `AF_MODE=choir`.
- Balance: `AF_ONLY=duel AF_A=ashen AF_B=choir AF_N=4 AF_MIN=14 godot --headless --path godot tests/sim_test.tscn` plays
  AI against AI and prints the score. Team 0 has a small edge, so run every pairing both ways. Each faction can have
  its own `ai_order` in `D.FACS`. Other partial runs: `AF_ONLY=vanguard|choir|choirsoak|missions|cards`.

## Unit tutorial (Guillaume 2026-11-19: "Add a full in campaign tutorial for each unit")
- All words and rules live in `godot/scripts/tutorial_data.gd` (`CARDS`, `ENEMY`, `LESSONS`, `MISSIONS`, `TXT`), kept in one
  place for i18n later. Behaviour is `godot/scripts/tutorial.gd` (a Node made by `main.gd`, field `main.tut`). Both are
  preloaded, no `class_name`.
- A card opens when a unit/building with a card first appears on the player's side and its `home` mission is reached, or
  earlier when the player trains/builds it. Cards pause the game; enemy cards are a small corner panel that does not.
  `LESSON_ONLY` (hq, power, barracks) are taught by the "base" lesson instead of a card.
- The sim calls `S.tut_cb` through `S._tut(kind, a, b)` for kills, heals, engineer fixes, launches, finished units and
  upgrades; `main.gd` sends input events (select, move, box, dbl, rally, group, queue5, placing...). New input that a
  lesson teaches must call `tut.ev(...)`.
- Saved in `user://tutorial.json` (`mode` full/cards/off, `seen` keys). Pause menu: "Tutorial:" mode and "Field manual";
  briefing: tips toggle; Campaigns header: "Reset tutorial" (two taps).
- Tests: `tutorial_tests` in `tests/sim_test.gd` checks line lengths for phones and that every unit/building the player
  owns at the start of a mission has a card due by that mission (buildable ones only need a card to exist).
- Screenshots: `AF_SHOT=dir AF_MODE=tut xvfb-run godot --path godot` (16 shots: cards, lessons, drills, manual, menus).
- Campaigns II and III have their own cards, enemy cards (`ENEMY.vanguard`, `ENEMY.choir`) and one pointer lesson each
  (`signal`, `hum`). They teach only what is new in that army. An enemy card shows once per type across all campaigns
  (`TD.enemy_card(type, camp)` picks the campaign's wording). Cards are drawn in their army's colours whatever match is
  on (`Turntable.show_model` builds outside the model cache). `AF_MODE=cards` shoots manual pages (`AF_KEYS=a,b`).

## Audio and UI on phones

- Sounds come from `godot/tools/synth.py` (`python3 tools/synth.py .` from `godot/`). Keep the current levels:
  Guillaume tried +9 to +20 dB louder (PR #4) and asked for the original levels back (2026-11-13).
  To check that the game makes sound without a sound card, record a run with `--write-movie out.avi --fixed-fps 20`
  and measure the audio track with ffmpeg.
- Voice alerts (announcer, Guillaume 2026-11-28): lines in `tools/voice_lines.tsv`, rendered by `tools/voice.py`
  (Kokoro TTS + ffmpeg, setup in the script's header) to `voice/<faction>/<key>.ogg`, which are committed. Priorities,
  cooldowns and the anti-spam rules are in `scripts/voice.gd` (tested headless by `voice_tests`, `AF_ONLY=voice`);
  `GameAudio.say` plays them on the "Voice" bus for the player's faction, and the Sim asks through `host.say(key, x, y)`.
  No in-game credit for the voice model (Guillaume: only where a licence requires it). `AF_MODE=voice` plays a short
  demo of each announcer for a `--write-movie` recording.
- `main.gd _on_resize` scales the UI on mobile from the screen DPI (`content_scale_factor`, about 180 UI units per
  inch, so about ×1.25 on a 2410×1080 phone; Guillaume found ×1.5 too big). Test a phone layout with `AF_DPI=400 ... --resolution 2410x1080`.

## Keeping this file up to date

When you learn something a future agent would need (a convention, a gotcha, a check to run), add it here
in your PR, keep it short, and mention the change in the PR description.
- Keep buttons and text inside the safe area: `main.gd _apply_safe` feeds `UI.set_insets` from the display safe area
  (camera hole/notch, either landscape side) with at least 24 UI units at the sides and 8 at top/bottom on phones
  for rounded corners. Backgrounds still bleed to the edges. Simulate a cutout with `AF_SAFE=left,top,right,bottom` (pixels).
- Touch controls (Guillaume, 2026-11-14): one finger drags the map (he tried two-finger panning and did not like it),
  taps select/order, hold-then-drag boxes (or faces a formation when units are selected and the hold starts on open
  ground). Pinch zooms past a 12% dead zone. `main.gd PAN_FINGERS = 2` is the two-finger variant. The side panel
  hides with the `»` button in the top bar (`UI.set_panel`, `user://prefs.json`); use `U.panel_px()` for its width.
- Contextual side panel (Guillaume 2026-11-27: "build for workers, hire on barracks ... custom actions on units"; no
  worker units, the Command Yard stays the builder, C&C style): `main.show_ctx()` picks the panel's context from the
  selection (`ctx_key`: "yard" for nothing or the Yard, "b<id>" a building, "u" units, "e<id>" an enemy) and only then
  re-filters the items; `_ctx_head` fills the header (`UI.ctx_box`), `sel_line(e)` gives a selection's one-line hint.
  A producer lists the units whose `S.unit_from` is its type; `prod_cats(bt)` > 1 shows sub-tabs (`UI.tabs`, now only
  INF/VEH/AIR). Production is still one queue per category per team. Building and unit orders (upgrade, repair, muster,
  fuse, sell) live in `UI.ctx_acts` in the panel; the bottom-left `cmd_top` keeps Launch, Attack, Stop, deselect and the
  squad strip's type chips. With the panel hidden, selecting a building (or Thralls that can fuse) "peeks" it open
  (`peek`, `_show_panel`) until the selection clears. `AF_MODE=ctx` (AF_FAC=one) shoots every context per army.
- Unit orders in the panel (phase 2, same day): stances `Ent.hold` (Hold ground: auto-targets only within weapon range
  and walks back to its spot, via the leash in `Sim.upd_unit`) and `Ent.nofire` (no auto targets; an attack order still
  fires), Scatter, To base (the Yard's rally point), JUMP (`main.jump_aim`, then `Sim.jump_to`, 12 s cooldown shown on
  the button), STRIP (`Ent.strip`: a Scrapper strips even a revivable wreck) and FUSE. `main._unit_btns` shows the ones
  the selection can use; an army's own button acts only on the units that have it. The AI never sets these.
  `order_tests` in `tests/sim_test.gd` (`AF_ONLY=orders`).
- LOOP (Guillaume 2026-11-27, "build units loops"): a selected producer's LOOP button sets `tm.loop[building type]`;
  `Sim.upd_prod` puts a finished unit back at the end of its line while it is on (never one-of-a-kind units). Paid per
  unit as usual; waits when broke or capped (the header says UNIT CAP FULL). The top-bar chip shows a loop mark.
- Phone HUD extras (2026-11-14): producer chips in the top bar (`UI.ProdChip`, one per kind of producer you own,
  `main.producers` from `_setup_producers`, `_prod_chips`, `prod_chip_tap(bt)` selects it, 2026-11-27), army groups
  (`main.groups`, `group_btn`), objective auto-hide (`obj_t`, `OBJ_SHOW`), drag-to-build from `BuildItem`
  (`drag_build_*`, `GHOST_LIFT`), hold a unit item = queue five, corner ✕ cancels. `AF_INPUT=1` replays all of them.
- HUD look (2026-11-14, "UI too simple, keep low poly but increase quality"): HUD buttons are `UI.HudBtn` made by `mkbtn(text, cb, w, h, size, glyph)`;
  `restyle`/`set_on` give them cached chamfered olive plates (`hsb`) with brass ticks. Icons are vector glyphs in `UI.glyph`
  (aur, pwr, atk, stop, form, inf, veh, air, map, build, repair, sell, up, launch, obj, lock, ...), no image files.
  Readouts sit on `UI.Plate` (`plate_sb`, optional coloured left bar). Health bars: `main._hp_bar`; order prompts: `main._order_banner`.
  The UI is 600 units tall divided by `content_scale_factor` (capped at 1.5), so a high-DPI phone has only ~400 UI units
  of height: Guillaume's phone hits the cap (2026-11-14, menu was cut off). Check menus and HUD with `AF_DPI=520` as well
  as 400. Group chips are pinned under the OBJECTIVE button; the objective box opens over them.
- Menus (2026-11-14, "too much small text"): few words, nothing under 12-13 UI units except the build line; the start
  screen is title + two doors + field manual, the briefing is two columns with difficulty and Begin on one row.
- 3D look (2026-11-14): `Models.LOOK` is pasted into both lit shaders (hemisphere shading, drifting cloud shadows,
  silhouette rim; off when `fog_on` is 0, as for the build icons). Filmic tone, mild grading and bloom on emissive parts
  are in `View3D._ready`, and turned off on the GL Compatibility fallback, which already renders darker. Water depth and
  shore foam come from a heightmap texture of `S.H` (`height_tex`), not the depth buffer (it read empty here).
- Front-end overhaul (2026-11-16, brief and story bible in the Aurite project): terrain calm-down constants are
  `View3D.TERR_*` (vertex jitter, colour noise, grass desaturation, softened facet normals). On units, large
  team-coloured parts are painted with the faction hull (`Models.HULL`), tinted by `PAINT_TOP` (roofs) and
  `PAINT_SIDE`; parts thinner than `ACCENT_MAX` keep the full team colour. Buildings are unchanged.
  Effects go through an `Sfx` bus (glue compressor) and the Music bus ducks under it (sidechain compressor);
  nothing is louder.

## Premium low-poly look (Guillaume 2026-11-22: "go for b")

- Plan: Claude Doc "Aurite Front: premium low-poly plan" (https://claude.ai/artifact/XWgUVVi5rV7LVkCJt3QYdN), 7 phases,
  each its own PR with a before/after preview. Target: the "premium low-poly" concept render (rounded edges, clean calm
  paint, soft crease shadow, faceted tidy nature, warm sun with cool shadow). Everything stays built in code; CC0 assets
  are allowed but credited.
- Graphics levels live in `scripts/gfx.gd` (preloaded as `GFX`, no class_name): 1 Low, 2 Medium, 3 High (Pixel 11
  Pro). The old flat "Classic" look (level 0) was removed in phase 7; a saved 0 or any unknown value loads as High
  (`GFX._valid`). The pause menu cycles High, Medium, Low (`main.cycle_gfx`, saved as `prefs.gfx`); `AF_GFX=1..3`
  forces one for tests and screenshots. Changing the level calls `View3D.apply_gfx()`: materials, the model cache and
  the world are rebuilt. New look features read `GFX.level`; every level gets the premium look, levels only trade
  detail (rounding, fir tiers, shadows) for speed.
- Models: `Builder.add` rounds boxes (`Models.bevel_box`) and shades round cylinders smooth
  (`Models.smooth_cyl`); `Builder.finish` bakes a crease shadow from nearby parts and the ground into UV.x
  (`bake_creases`), and UV.y holds each part's bottom-to-top gradient. Write vertices only through `Builder.buf(par)`
  so the five buffers (verts, normals, colours, uvs, prim index) stay the same length. `gfx_tests()` in
  `tests/sim_test.gd` (`AF_ONLY=gfx`) checks every level builds the same named parts and High rounds more than Low.
- Ground (phase 2): `scripts/ground.gd` (preloaded as `Ground`) builds one smooth indexed terrain mesh
  over `S.H` and paints it per pixel from a splat texture (R soil, G sand/shore, B rock, A ore ground; 4 px per tile)
  with noise-wobbled borders and a darker rim, slope cliffs, wet banks, and a contact shadow from `S.bmap`
  (`Ground.update_occ`, called from `View3D.refresh_decor` whenever buildings change). `AF_MODE=themes` shoots the same map in all six themes, near, far and at the river.
- Nature (phase 3): `scripts/nature.gd` (preloaded as `Nature`) makes the decor meshes: tiered faceted
  firs (pine, snowpine with a snow cap instance), round faceted crowns (broad), bushes, rocks and five-crystal aurite
  clusters. Vertex colours hold only shade (and glow alpha on crystal tips); MultiMesh instance colours give the hue.
  `View3D.refresh_decor` places them; dead trees (ash) are bare trunk and branch sticks. `Nature.reset()`
  runs on a level change.
- Light and mood (phase 4): `GFX.MOOD[theme]` sets how warm the sun and how cool the shadows are, the
  ambient energy and tint, and the ground brightness; `GFX.GRADE` grades by chapter from the player's faction in a
  campaign mission (`GFX.mood_of`): Ashen Pact "pulp" (warm, punchy), Vanguard "neutral", Hollow Choir "grim" (cold,
  flat, dimmer sun). Saturation and contrast only apply on the Mobile renderer (GL Compatibility has no adjustments).
- Faction polish (phase 5): `Models.pal()` lifts the near-black paints (`PREMIUM_PAL`, keyed by MAT
  name) and `Models.HULL` holds the lighter unit hull colours, so Pact iron and Choir earth read as material; on buildings,
  big team-coloured slabs (second-largest side over 0.3) are toned 35% toward the faction metal. Use MAT colours (not
  hand-made ones) for new parts so the palette applies.
- Battle effects (phase 6): smoke, flashes and flames use `Nature.puff()` (a smooth round puff) with
  rims that fade by `dot(NORMAL, VIEW)`, so smoke reads soft and fire as glowing balls. `View3D.apply_gfx` rebuilds the
  effect batches. `AF_MODE=battle` shoots two armies trading fire.

## Clean look on the map and models (Guillaume 2026-12-04: "only the game map and models", after Tether Rally)

- Plan approved 2026-12-04 ("Go with the 4 phases"): 1 map, 2 buildings and vehicles paint, 3 faceted trees and rocks,
  4 water, effects, story scenes and Low/Medium check. Menus, HUD and both half rings keep their current style
  ("don't touch the menu").
- `GFX.clean` is on by default; `AF_LOOK=premium` brings the previous premium look back for before/after shots until
  Guillaume has played it (then remove the old path). Rules from Tether's clean look: flat colour, crisp curved lines,
  soft light, nothing that darkens the scene.
- Map (phase 1): `ground.gd`'s `clean` uniform drops the grain and cloud drift, narrows the soil/sand/rock borders to
  crisp curves (still wavy), drops the darker rim, draws cliffs as flat bands, halves the contact shadow and turns fog
  of war into a pale veil. `GFX.light` softens the sun, lifts the sky-tinted ambient and sets `shadow_opacity` 0.55.
  Models use `Models.CLEAN_LOOK` (no cloud or rim, flatter hemisphere, `look_fog` caps fog darkening at 0.62); water
  has `fog_floor`. Off the map the void is a pale haze (`View3D` background, `under`), cutscenes keep their dusk sky.
- Buildings and vehicles (phase 2): `Models.CLEAN_PAL` (applied by `Models.pal` on top of `PREMIUM_PAL`) lifts the
  dark metals, concrete, earth, Pact iron and Choir stone; `CLEAN_HULL` lightens unit hulls (set in `init_materials`,
  which also clears the `_pal` cache). `CLEAN_LOOK`'s `look_paint` lifts and softens paint (crease and gradient at 60 %)
  and `look_spec` is matte. Team colours, lights and glow are untouched.
- Trees and rocks (phase 3): under `GFX.clean`, `Nature.crown/bush/rock` are gem-cut (`Nature._gems`: jittered,
  randomly turned 20-facet blobs, one tone per facet, lighter facing up) and `Nature.fir` is a folded-paper pine
  (`_paper_fir`: ten flat panels per tier, one tone per tier, a gentle wave on the hem, closed underneath).
- Water and effects (phase 4): the water shader's `clean` uniform gives two calm tones (shallow, open) with a crisp
  foam line and less glare; `PART_SHADER` has `fog_floor` too (effects never go black under fog); scorch decals and
  unit shadow discs are lighter. Studio rooms in news and briefings (`story3d.gd`) keep their own lighting on purpose.

## Squads (Guillaume 2026-11-27: "auto groups that would merge the bottom and numbered group")

- The squad chips (in the side column's dock since the two-thumb layout, see below) replace the old army groups 1-4
  (left edge, hold to store) and the ALL/INF/VEH/AIR/IDLE buttons. Rules live in `scripts/squads.gd` (preloaded as `Squads`, no class_name):
  a selection of 2+ units that gets an order (`main.command` calls `_squad_order`) becomes a squad; a unit is in one
  squad; part of a squad splits off, whole squads merge into the lowest number; five squads at most; deaths only shrink.
  A selection made by ALL (`main.sel_src == "all"`) never reshuffles squads.
- Chips: `UI.SquadChip` (key > 0 squad, 0 ALL, -1 NEW) in `U.cmd_bot`. JOIN (`U.btn.join`) and type chips
  (`U.type_btns`, `U.cmd_top`) sit above them. A box or a swipe sets `sel_src = ""`, so part of ALL picked by hand
  forms a squad on its next order. Tutorial drills use the `group_recall` event (a squad chip selecting squad i + 1).
- `squad_tests()` in `tests/sim_test.gd`; `AF_MODE=squads` shoots the strip, JOIN and type chips at phone size.

## Radar (Guillaume 2026-11-27: "a radar mode by zooming out, you can then handle units in bulk")

- It REPLACES the minimap and the MAP button (both removed), and opens by pinching only: Guillaume asked for no
  button. Proposal mock-up: project files `aurite-overhaul/radar/`.
- Camera (`view3d.gd`): `cam_z` now goes down to `Z_MIN` (whole 64x64 map in view). Past `Z_NEAR` (today's old limit)
  `radar_pull()` tilts the camera toward `PITCH_TOP` and `clamp_cam` draws it toward the map centre; `radar_k()` is 0 at
  `Z_NEAR` and 1 at `Z_RADAR`. From `radar_k() >= 0.6`, `radar_on`: `ents_root` (every unit and building model),
  trees, rocks, bushes and sun shadows are hidden, so the whole-map view is cheaper than normal play. A cutscene
  camera (`cine`) never counts as radar.
- Drawing: `scripts/radar.gd` (preloaded as `Radar`, no class_name), called from `main.draw_hud` (health bars are
  skipped in radar). `UI.radar_tint` is a screen-reading ColorRect under the HUD that greys the view by `k`.
  Icons: circle infantry, square vehicle, triangle air, diamond harvester; buildings are footprints (star = a `yard`);
  enemies follow the fog. Squads get a ring, a badge (`Radar.badges`, used for taps) and a heading line (red to an
  attacked enemy, pale to a move destination); hits pulse red; `S.ping` (the old minimap alert) pulses too.
- Input: the SAME gestures as near the ground (Guillaume 2026-11-30: going from the radar's controls to the map's was
  fiddly, "both should be consistent"). One finger on open ground drags the map (no box), a tap on the ground moves
  the pick, a tap on an enemy attacks, a swipe from one of your icons picks what it passes over. A squad badge counts
  as that squad's units (`_badge_under`, used by `tap` and `_down`; an enemy icon right under the finger wins): a tap
  selects that squad alone (`radar_badge`), a swipe from it starts with the whole squad and a swipe over another badge
  adds that squad (`_paint`). Gone since then: the one-finger box, dragging a badge to send its squad, badge taps that
  add or drop squads, and the double-tap dive (2026-11-28). Pinch in to come back down.
  Picking uses small radii in radar (14 own, 20 enemy).
- `AF_MODE=radar AF_SHOT=dir` shoots near / blend / radar, then replays with real touch events a badge tap, a swipe
  across two badges, an attack, a drag on open ground (the map moves, the pick stays), a double-tap (no dive) and a
  swipe from an icon, printing RADAR lines. Software rendering runs at ~4 fps here, so the double-tap goes straight to
  `tap()`.

## Two-thumb controls (Guillaume 2026-11-28: "one thumb for moving and the other for actions")

- He ended up selecting ALL every time because picking part of the army was too hard. Plan and mock-ups: project
  files `aurite-overhaul/controls/`. Portrait was discussed and set aside (landscape first).
- Map thumb (`main.gd` input): no buttons on the map. One finger on open ground drags the map; a finger that lands on
  one of your units and moves is a swipe (`gest.mode == "paint"`, `_paint`): every unit within `BRUSH` (34 UI units,
  `BRUSH_RADAR` 18 in radar) of the finger's path is picked, live, harvesters only if nothing else was swept. Tap,
  double-tap, pinch and the radar badges are unchanged. Removed on touch: hold-then-drag box, hold-drag formation
  facing, hold-and-release deselect (`_check_long_press`), the radar double-tap dive. The mouse keeps left-drag box and
  right-drag facing. Formation is always on (its button is gone; `S.formation` stays for tests).
- Action thumb: radial controls (`scripts/radial.gd`; he asked for "radial controls on the bottom right corner",
  "sectors instead of points", "ring menus around structures", "the structure visible in the middle, 8 sectors max").
  - `Radial.Wheel` (`U.wheel`) is no longer a wheel (Guillaume 2026-11-28: "I hate the left menu ... unusable", "don't
    hesitate to simplify it"; he picked "B: three big buttons", then called those "big and ugly" and picked "C: small
    quarter ring", found it cramped, then too big, and finally picked "B: small half ring on the edge", 2026-11-29): a
    small copy of the right half ring on the BOTTOM-LEFT screen edge by default (prefs `wheel`, Pause > Wheel: right
    mirrors it), centred just past the edge (`CX`, `CY`, `R0`, `R1`). Same-size sectors (`SPAN`) centred on the
    horizontal, top to bottom: ALL (`squad_tap(0)`, tutorial event `all_army`, brass count badge; shown also with
    nothing picked), the pick's special (first visible of Jump/Strip/Fuse), STOP, ATTACK (amove; absent for an unarmed
    pick). The rest of its wheel is drawn dimmed. `rect_of(key)` gives each one's rect for tests and tutorial pointers. Cut from the touch UI:
    the squad chips 1-5 and NEW, JOIN, the type plates, Hold, No fire, Scatter, To base (their logic and keys stay;
    squads still form and show as radar badges).
  - Producer shortcuts ("on the right add a shortcut menu for producing buildings"; after build 215 he asked for the
    half rings back as "the only one I need", "scrollable with big sectors"): `U.chip_box`, a column of ProdChips on the
    side away from the wheel (`U.prod_col_left`). A tap is `Ring.toggle_dock(bt)`: that building type's whole menu as a
    half ring beside the column (`docked`, `_dock`), selection and map untouched; a tap on the map closes it. One flat
    strip (`dock_list`: READY first, free items, orders, locked ones), no categories or ADVANCED; `vis` (3-4) big
    sectors in view, `scroll` in sectors; with more than fits it is an endless loop (`_wraps`, his "infinite wheel":
    no ends, a brass seam before the first sector, the scroll thumb wraps), centred at the side's middle height. He then
    said "the wheel overflows on the right" and, after a big off-screen wheel (build 235), "I want it to look like
    before, only overflow": the half ring keeps its look and place, and a looping one draws the rest of its wheel
    dimmed past the half's ends, under the shortcut column and off the screen edge (`ext` sectors each way, up to
    vis / 2). That side never takes touches (`_has_point`), so the chips stay usable. `ang(x)` gives the angle of strip
    position x; use it in tests instead of hand-made angles. A drag along the arc turns it (`_layout` cuts and fades the end sectors, it
    springs back past the ends and settles on a whole sector); a drag outward from a READY sector places the
    structure. A READY structure also drags straight off its shortcut (`ProdChip._gui_input` -> `main.drag_build_*`,
    he asked 2026-11-28; a brass arrow on the chip's map side hints it). The wheel's YARD hub opens the Yard's. The rings around structures on the map still work.
  - `Radial.Ring` (`U.ring`): the ONLY structure menu (Guillaume 2026-11-28: "keep only the half ring"; the full rings
    around structures, their categories and the Yard's ADVANCED split are gone). A single selected structure of yours
    opens the same half ring as its shortcut, plus its orders (`ui.btn` rally/upgrade/repair/loop/muster/sell that are
    visible); a shortcut (`docked`) shows only LOOP as an order since it leaves the selection alone. A tap on the map
    with a shortcut open closes it; on one of your structures it goes on to select that one. A READY sector always
    drags its structure out (never scrolls); other sectors scroll when dragged along the arc.
  - Both draw state they read from the old side column, which is built but never shown (`panel_px()` is 0,
    `set_panel` keeps it shut): `U.items` (BuildItem state from `refresh_panel`), `U.btn` visibility/on/cap from
    `update_cmd`, the SquadChips from `_squad_chips`, `U.prod_chips`. Game logic did not move.
  - Over the corner buttons (`U.plates`): the selection header (`ctx_box`, hidden for a mixed pick) and a row of
    Launch / "N PICKED ✕". While placing, `U.place_bar` (hint, Build here, Cancel) takes the wheel's corner.
  - Tutorial `{"item"}` pointers: the ring sector (or its category), else the producing building on the map, else its
    wheel sector, else the top chip.
- Pause > "Wheel: left/right" (`main.toggle_hand`, prefs `wheel`, default left) mirrors the wheel, plates and place
  bar (`U._place_radial`).
- `AF_MODE=ctx` shoots each faction's Yard ring, a category, producers' rings, an order-only building and a unit pick.
- `AF_INPUT=1 AF_SHOT=dir` prints INPUT lines for the swipe (from ALL), a hold-drag that now just pans, real touches on
  the wheel (hub ATTACK, ALL), a READY structure dragged out of the Yard's ring, and the rest.


## Maps of any size, regions, levels, terrain that changes (story overhaul phase 2, 2026-11-28)

- Plan: Claude Doc "Aurite Front: story and campaigns build plan"; scripts: "Aurite Front: episode scripts".
- Map size is per mission: `"map": {"size": [w, h]}` (64 x 64 when absent). `Sim.set_size(w, h)` (called in
  `new_game` before anything is allocated) sets `Sim.MW/MH`, the height grid `Sim.HW/HH` (2 samples per tile + 1),
  `D.MW/MH/WW/WH` and the shader global `af_map` (project.godot `[shader_globals]`). Never write 64 for the map:
  use `D.MW` / `Sim.MW` in code and `af_map` in shaders.
- Regions: `"regions": [{"id", "rect": [x0, y0, x1, y1]} or {"id", "c": [x, y, r]}, "open"?]`. A closed region is
  `Sim.lock` (region number + 1 per tile): not walkable or flyable, never seen (black in the fog), its units and
  buildings are not updated (asleep), and the camera stays in `Sim.open_rect`. `Sim.unlock_region(id)` opens it
  (host `on_region`).
- Raised ground: `"levels": [{"rect" | "c" | "pts" + "w", "z"}]` add `Sim.elev` (0.9 per z) to the heights; the upper
  edge of a level becomes rock marked in `Sim.cliff` (drawn as a slope); `"ramps": [[x, y, r]]` are the ways up.
- Terrain that changes: `Sim.change_terrain(patch)` draws a patch with `MapGen.patch` ("fill", ridges, mesas, rivers,
  lakes, gaps, roads, levels) on the ground as it is, rebuilds heights and pathing, moves units off closed ground
  (buildings under rock or water are destroyed) and calls host `on_terrain` (`View3D.rebuild_terrain`). Decor is
  hashed per tile, so only changed tiles change.
- Lab mission: `Campaign.labs().terrain` (not in a campaign; `D.norm_mission` fills it). `map_tests()` in
  tests/sim_test.gd (`AF_ONLY=maps`); `AF_MODE=terrain AF_SHOT=dir` shoots it closed, open and after the cliffs fall.

## Mission scripting and checkpoints (story overhaul phase 3, 2026-11-28)

- `mission.triggers`: `[{"id", "when": cond, "do": [act], "every"?}]`, run each mission tick (`Sim.run_triggers`).
  Conditions and actions are listed above `Sim.run_triggers`/`cond`/`act`. `mission.patches` names terrain patches
  for the `terrain` action. Flags (`Sim.flags`) link triggers and the `flag` goal.
- Enemy wake levels: posts take `"wake": "asleep" | "guard" | "hunt"` and `"tag"` (now set on the post's units too).
  Asleep units are not updated until woken (`wake` action, `Sim.wake_tag`) or hit (a hit wakes the whole tag to
  guard). Hunters leave their post and go for the player. Posts may `"patrol": [[x, y], ...]`.
- Goal kinds added: `own` (n player-owned targets), `signal` (Vanguard signal reaches a tile), `fire` (the player
  fires a superweapon within r of a tile), `any` (`"of"`: goals as conditions, first met wins, `gst.which`), `flag`.
  `reach` takes `"who"`: any, hero, or a tag (a carrier). Any goal may set `"min"` with `"tag"`: lose when fewer
  tagged player units are left. `goal_targets`: a tag without types matches anything tagged; types also match the
  faction's stand-ins (`tr_t`).
- Critical equipment (2026-12-01): a mission that can no longer be won ends in defeat with a reason naming what was
  lost. `mission.critical`: `[{"types"? | "tag"?, "n"?, "before"?: goal index, "why"}]` (`Sim.check_critical`).
  Goals take `"lost"` (the reason for escort, rescue with `"need"`, own, min); `own` fails when fewer than `n`
  targets are left on the map; an escort's `"ferry": {"tag", "lost"}` counts only the units that can still walk to the
  goal (`Sim.land_from`) once that transport is gone. Used by I-5, II-2, II-4, II-8, III-1.
- `{"air": false}` grounds dropships (`Sim.held_drops` wait), `{"air": true}` flies them.
- Checkpoints: the `checkpoint` action calls `Sim.save_checkpoint(act)`: `snapshot()` packs every script variable of
  the sim (entities by id, `d` by table name unless mutated) in memory. `restore_checkpoint()` rebuilds entities,
  pathing and solids; `main.retry_checkpoint()` rebuilds the view. The defeat screen shows FROM CHECKPOINT when one
  exists. A new script variable on Sim or Ent is saved automatically; add it to `SNAP_SKIP` if it holds objects that
  must be rebuilt instead.
- `Campaign.labs().script` and `script_tests()` (`AF_ONLY=script`).

## News broadcasts, briefings and story voices (story overhaul phase 4, 2026-11-29)

- The story's words live in `aurite-front/story/c1.md`..`c3.md` (Guillaume's memo turned into scripts: each episode
  `### I-1 · Title`, a `*place*` line, segments `**News** (Meridian News · headline: X · ticker: a · b)`,
  `**Briefing** (Marshal Dace · map: Y)`, `**Act 1 · ...**`, `**Twist**`, `**Scenes**`, lines `- SPEAKER: text`, 64 characters
  at most). `godot/tools/story_av.py parse` turns them into `godot/story/script.json` and `scripts/story_data.gd`
  (constants SCRIPT, LIPS, FACES; a .gd rather than JSON so it ships in self-update packs with no export filter).
  Line keys: lines a mission speaks are `<ep>_<nn>` (`i_1_02`), numbered through the episode; news, briefing and
  newsreel lines number on their own (`i_1_n01`, `i_1_b01`, `i_0_r01`), so rewriting a broadcast never moves a mission's
  key. Edit a line in the md, re-run parse, then voice (`--missing` after deleting the changed lines' .ogg).
- Voices: `story_av.py voice` renders every line with one Kokoro voice per speaker (`SPEAKERS`: Roe am_michael,
  Quill af_heart, Dace bm_lewis, Harrow bf_isabella, Brann bm_george, Vey bf_alice, the Cantor af_nicole slowed over a
  low drone with the Choir's octave shadow) to `voice/story/<key>.ogg`, and writes each line's mouth track to
  `story/lipsync.json` (25 digits a second, 0-9, from loudness and syllable onsets).
- Faces (Guillaume chose AI video clips, 2026-11-28): one AI portrait per on-screen speaker in `art/story/<who>.png`
  plus `<who>_blink.png` (DreamShaper 8 and its inpainting model, OpenRAIL-M; prompts and seeds in `PORTRAITS`), mouth and
  eye positions from OpenCV Zoo's YuNet (`story/faces.json`). They are not video files: `scripts/broadcast.gd`'s
  PORTRAIT_SHADER makes them speak live (jaw drop on the mouth track, mouth interior and teeth, blinks, head sway), which
  looks like the video sample but costs ~4 MB instead of ~200 MB of Theora. Faces: Roe, Quill, Dace, Brann, Cantor;
  other speakers in a news or briefing segment get "signal only" (waveform).
- `scripts/broadcast.gd` (preload `Broadcast`, `main.bc`): `bc.play(ep_id, done, kinds := ["news", "brief"])`. Looks per
  line (`reel_of`): news by Roe = "meridian" (clean studio, red LIVE tag, gold ticker), by Quill = "wire" (amber pirate
  signal, more jamming), Campaign III or anyone else = "overheard" (violet, heavy jamming, ghosting picture); briefings
  by Dace/Brann/Cantor = "dace"/"brann"/"cantor" (commander left, tactical map panel right with a sweep; the relief is a
  placeholder until the campaign missions exist). CRT_SHADER reads the screen: scan lines, chroma split, tearing, snow;
  `burst` is a channel-change flash when the look changes. Tap = next line, Skip/Esc = end.
- Act-break scenes: a cutscene with `"live": true`, asked by a trigger's `{"scene": id}`, plays over the battle being
  fought (`main.play_scene`): cast entries `{"id", "tag"}` take the battle's tagged units, `Sim.hold` stops AI, triggers,
  goals and win checks while it plays, the camera and HUD come back after.
- Check: `AF_SHOT=dir AF_MODE=story AF_EP=I-1,II-1 xvfb-run ... godot --path godot` (one shot per line; add
  `--write-movie x.avi --fixed-fps 25` for a recording with the voices). `story_tests()` (`AF_ONLY=story`) checks 24
  episodes, every line's voice and mouth track, every face, the looks, live casts by tag and the hold.

## Story voice size (2026-12-02)

Story voices are Vorbis `-q:a 1` (24 kHz mono, about 30 kbps; tools/story_av.py). The APK must stay under the 95 MB
cap of the export, and the believable-cutscene rewrite roughly doubles the spoken lines; re-encoding the existing
lines from q3 to q1 freed more than the new Campaign I lines cost. Keep new lines at q1.
Music (tools/score.py) is Vorbis `-q:a 1` too since Campaign III's lines (re-encoded from q3, -5.4 MB). The APK was
about 90.5 MB after the whole rewrite: check the export's size line before adding audio.

## News and briefings: the running order (2026-12-02)

Every episode's news opens on its station's ident (Meridian, the Valley Wire, or Campaign III's dial) and ends on a
`sign-off` line; every briefing opens on its room (Dace, Brann) or the Cantor's hum (`op:` alone, no `room:`) and
ends on its `**Objectives**` card. Spoken time is 8 to 45 s per part. `AF_ONLY=story` checks all of it. Tags:
`beat`, `hold`, `dead` (2.6 s of dead air; a knock on the Wire), `field` (over battlefield footage; Campaign II
callers show ON THE LINE), `show:` (map marks). A `wire:` field on a Meridian news gives the Wire's banner when Quill
cuts in. Campaign III's signal decays from III-1 to III-8 by episode number (voice and picture drop out).

## Cutscene framing: never the map's edge, never a jump (2026-12-01)

Guillaume: "during the introduction you don't see the edge of the map and the camera movement is smooth". The old
guard (slide the subject inward, haze over the far view) snapped the camera mid-shot and still let the haze show
where the map ends. Now `View3D.cine_fit` frames a cine camera so that every line of sight (a 9x9 grid over the
screen) meets the ground `FIT_MARGIN` (1.5) tiles inside the map: it tilts down half a degree at a time while the far
view leaves the map, and slides the point looked at while the near ground does.

- Cutscenes frame each shot's whole move in advance (`cutscene.gd _plan_fits`, 17 steps, while the scene fades in)
  and follow a smooth curve through those corrections (`cine.fixed`). A followed group's shot is framed live and the
  correction eases in, critically damped (`cine.strict`, `cut` resets it on each cut); the news's battlefield
  footage uses the same live mode.
- Author shots so the correction stays near zero: pitch at least ~30° (the camera's vertical fov is 38°, so a
  lower pitch puts the horizon, i.e. the edge, in frame), and look from the map's edge in toward its middle. A
  corner subject is shot from beyond that corner looking in, at 36-42°.
- The prologue's fleet lies in map 7's strait: the coast maps' seas are a strip along the edge of the map.
- No bobbing (Guillaume 2026-12-02: "the camera still moves up and down unnecessarily"): the height looked at is
  not the ground under the subject frame by frame (it climbed every hill and dropped off every cliff). A planned
  shot smooths the heights along its move (Gaussian over a third of the shot) and frames again at them; a live shot
  eases its height in over GY_EASE (1.2 s). Keep a shot's own moves mostly level: change distance and pitch by
  about 10% at most, so the eye height barely drifts.

## Believable news and briefings (2026-12-01)

Guillaume found the cutscenes missing the cues that make them believable (no context at the start, flat rhythm, no
anchor introducing himself or the topic). Plan doc: https://claude.ai/artifact/G6wwjEh5gLxMkQbDYwvMEx. Formatted
segments (a news with `edition:`/`clock:`, a briefing with `room:`) follow broadcast conventions in `broadcast.gd`:
- Script tags, comma separated in `- WHO (tags): words`: `sign-off`, `beat` (a new beat: longer pause before it, new
  camera), `hold` (a long pause after it), `field` (over the battlefield footage), `show: land|posts|g1|g2..|goals|route|all`
  (briefing: the tactical map, revealing that mark as it is named). Segment fields: `edition`, `clock`, `op`, `room`
  (write `room:` last, it keeps its dots). An `**Objectives** (Operation X)` segment lists the card's items.
- News: the station ident (`IDENT` s, `sfx/story/<look>_ident.ogg`, a drawn logo), lower third with the speaker's name
  and role (`ROLES` in story_av.py) on their first line, the headline after, edition and clock under LIVE. A reporter on
  a `field` line is heard BY RADIO (box with a level meter) over footage that cuts angle every 2.7 s. Music bed
  `<look>_bed.ogg` under the words; the card after the sign-off plays `<look>_outro.ogg`.
- Briefing: the room first (`ESTAB` s, caption typed out, operation name, `<look>_room.ogg` tone), then lines in beats,
  then the objectives card over the full plan, held until a tap (5 s when recording or testing, `_auto()`).
- Rhythm: `GAP_IN` inside a beat, `GAP_BEAT` between beats, `GAP_HOLD` after a hold. A beat keeps one camera moving
  from `cam_a` to `cam_b` over its whole length (`_beat_cams`: wide into mid, then close and mid, the last beat pulls back).
- The prologue (Campaign I opening, episode `I-0` in c1.md): `vanguard_open`, `vanguard_open2`, `vanguard_open3`
  (`Cutscenes.chain`), scenes with `"reel": true` (FILM_SHADER over the view, projector loop, `"sting"`), shots with
  `"voice": key` (the narrator; the line sets the shot's length plus `"pause"`) and `"card": [eyebrow, title, line]`.
- Sounds: `tools/stings.py <VSCO-2-CE dir>` renders `sfx/story/*.ogg` with score.py's orchestra.
- Check: `AF_MODE=opening` records a new player's first start of Campaign I (prologue, news, briefing, mission).

## Choir colonies and Ashen surplus (story overhaul phase 5, 2026-11-29)

Rule changes from the memo, all tuned in `scripts/data.gd` (`COLONY`, `SURPLUS`, unit `seed`):
- Choir colonies (`Sim.upd_colonies`, every 4 s per Choir team): each growth (not the HQ, kits or superweapons) belongs
  to the nearest Garden within its Hum + 2. A Garden's field is the living aurite tiles near it (`_field_tiles`, kept in
  `g.tiles`) and it feeds `tiles / COLONY.per` growths; the furthest ones past that cap go dormant (`b.dorm`, shown dark,
  no fire, no production) and wake when the field grows back. A Garden on a dead field earns nothing and goes dormant
  itself. Gardens under cap bud a Spire or Burrow beside them (`bud` s, `buds` each); every `seed` s a Garden sends out a
  Seed (unit `seed`, `root`: free, unarmed, at most `seeds`), which roots a new Garden after 2 s still on a free field
  (living aurite, no Garden within `apart`). The AI walks Seeds to the nearest free field. Chorus's blast kills the
  enemy wells it hits (`well_kill`).
- Choir feeding (`Sim.feed`): a form standing still 1 s on living aurite earns `COLONY.feed` a second and heals a little
  (gem particles). Moving, fighting, rooted and withering forms do not feed.
- Ashen surplus (`Sim.surplus`, RULES `"surplus"`): spare power (made minus used, full at `SURPLUS.full`) speeds
  production by up to `SURPLUS.prod` and turret fire by up to `SURPLUS.gun`; the HUD shows it as `+N%` after the
  power numbers.
- Cards: `seed`, `l_colony` (Choir lesson "hum"), `l_surplus` (Ashen mission 2). Tests: `rules_tests`
  (`AF_ONLY=rules`), plus the AI soak `AF_ONLY=choirsoak`.

## Campaign I, Iron Tide (story overhaul phase 6, 2026-11-29)

- Story order: `Campaign.all()` lists Iron Tide (id "vanguard") as I, Embers of the Pact (id "ashen") as II, the Hollow
  Song as III. Ids did not change, so saved progress stays with its campaign; `main.camp_open` also opens any campaign
  the player has already played.
- A mission's `"ep": "I-1"` plays that episode's news and briefing (`bc.play`) between the campaign opening and the
  mission's intro scene (`main.begin_mission`). `AF_MODE=flow AF_CAMP=vanguard AF_I=1` records that whole start
  (add `--write-movie`).
- Story lines in missions: `{"line": "i_1_01"}` works wherever a mission says something (triggers, events, goal
  `done`, `radio` cues). `scripts/story_lines.gd` finds the speaker and words in `story_data.gd`; the radio box plays
  `voice/story/<key>.ogg` (`GameAudio.story_line`) and stays up while it speaks. New radio portraits in
  `D.SPEAKERS`: roe, quill, cantor, prisoner, driller, old_woman.
- Episodes are built on the phase 2 and 3 tools (map size, levels and ramps, regions, triggers, wake levels,
  checkpoints). Goal kinds `signal`, `own`, `fire`, `flag` and `any` now have objective text and map marks, and the
  mission win test (`AF_ONLY=missions` path) knows how to complete them. `iron_tests()` (`AF_ONLY=iron`) plays each
  rebuilt episode through its goals and checks its voiced lines, regions and checkpoints.
- Tutorial: Campaign I opens on the `controls_v` lesson (Harrow and her Rangers); Embers keeps its base lesson.
- The eight episodes: I-1 Landfall (bunker, then a base and the clifftop guns), I-2 The Long Signal (Signal island by
  island, relay capture), I-3 Kettleford (cut the Furnaces on the spur and the town's Arc Pylons go dark), I-4 Glass
  Flats (12,000 aurite; the silent drill at 8,000; every raider at dusk), I-5 Redrock (rims, freeing the engineers, the
  Shaft 9 archive, the walk out), I-6 Three Spires (hold all three; Vey and the Furnace), I-7 Ironpine (plateau or
  pylon line, the yards, Vey's tunnels, the cliffs fall and the storm grounds dropships), I-8 Emberhold (the river, the
  first terrace, the Rift Engine, the ending). Lines after the last goal run on triggers and a final `flag` goal wins,
  so the ending is heard before the debrief. Conditions added for them: `{"mined": n}`, `{"dry": true}`.
- `AF_ONLY=win AF_CAMP=vanguard` runs only the mission win check for one campaign. `iron_tests` also checks that every
  `line` a mission speaks exists and that every act, twist and ending line of its episode is spoken somewhere.

## Campaign II, Embers of the Pact (story overhaul phase 7, 2026-11-29)

- Episodes II-1 to II-8 of `story/c2.md`: II-1 Smoke on the River (stealth between the Signal Masts' light, `spotted`
  brings hunters, light the fire, hold the Rise), II-2 Cold Furnaces (Scrappers take back four Furnaces, each one wakes
  more of the garrison; the church mast feeds their buildings), II-3 The Boneyard (no Workshop: revive wrecks, the dust
  lifts on a supply column), II-4 Refugee Road (the third truck holds the Rift Engine core), II-5 Ironpine Pass (ten
  minutes on the wall, the cliffs fall and the lake freezes, Harrow's tape), II-6 Silent Wires (the Array, the codes,
  Redrock under a Dome), II-7 The Iron Saint (the Saint patrols its road to the depot; after the kill, hold until the
  slag rises over the crossings), II-8 Embers (light the grid, carry the marker up the railway, FIRE on the Dome, the
  ending).
- Engine: mission `"wrecks": [[type, x, y, team?, intact?]]` and the `wreck` action place wrecks (`Sim.add_wreck`);
  `"swSurplus": true` makes the player's superweapon charge only on spare power (2.5 x `Sim.surplus`).
- The win check completes `fire` goals too; `iron_tests` checks the story lines of every campaign's missions.

## Campaign III, The Hollow Song (story overhaul phase 8, 2026-11-29)

- Episodes III-1 to III-8 of `story/c3.md`: III-1 First Song (the Redrock crater: feed at the seam, fuse a Knot, climb
  the terrace and the rim, silence the fire-post), III-2 Gardens of Glass (Pact harvesters strip the fields: hold five
  Gardens at once), III-3 Under the Wall (Burrow past the gun wall, put out Kettleford's Signal Masts, the old woman),
  III-4 Chainsong (free three pens, break Brann's Furnace, Brann dying), III-5 The Hum Below (break the rim drills,
  scripted Skyfall strikes on the crater, then the aiming Uplinks outside the rim), III-6 The Deepmaw (wake it, the
  tower reads the names), III-7 Iron in the Garden (the Saint burns Gardens, Vey and Harrow march in one line),
  III-8 The Last Chorus (64 x 96, eight Gardens down the valley, three Chorus Wells, sing on the fortress, the ending).
- `choir_open` (cutscenes.gd) is the campaign's opening: the crater at night, the Cantor at the seam.
- Engine: map levels take `{"ring": [cx, cy, r0, r1]}` (the crater's terraces); conditions `{"dorm": true}` (a player
  Garden sleeps) and the flag `fell_<type>` (set when a player building of that type falls); actions
  `{"strike": [[x, y], ...]}` (enemy Skyfall strikes) and `{"grey": true}` (`Sim.go_grey`: every field dies, the
  player's army stands still).

## Story polish (story overhaul phase 9, 2026-11-29)

- Music (faction themes, 2026-11-30): `tools/score.py` composes two themes per faction and a menu theme in code and
  plays them with CC0 orchestral samples (VSCO 2 CE, `tools/sampler.py`; only the rendered OGGs ship, no credit needed)
  plus synth voices. Each theme has a calm and a battle layer on one timeline (`<name>_calm/_combat.ogg`, the menu only
  calm). `Audio.MUSIC` lists the themes per group (vanguard, ashen, choir, menu); `Audio.music_for(group)` then
  `music_start()`. A match plays the player's faction (campaign or skirmish); the themes take turns every
  `MUSIC_TURN` seconds (at a loop end), and each new match starts on the next one. Cutscenes play their campaign's
  faction, the start and campaign screens the menu theme. Render: clone github.com/sgossner/VSCO-2-CE (5 GB, with
  `GIT_LFS_SKIP_SMUDGE=1`), then `VSCO_CACHE=/tmp/vsco python3 tools/score.py <vsco dir> music [theme] [--preview]`.
- Store screenshots live in `aurite-front/store/screenshots` (`AF_MODE=store`, see `store/README.md`).
- `AF_ONLY=normal` plays every episode on Normal for 4 minutes with an idle player and fails if one is lost within
  2 minutes (III-8's Skyfall used to start half charged and killed the Cantor at 2:02).

## High ground (Guillaume 2026-11-29: "real 3D terrain ... you can see what's below, not what's above")

- Plan (approved, 4 phases): Claude Doc https://claude.ai/artifact/Xkcjrkg2JKWNHfCZddNR9v.
- A map's `"levels"` raise ground by `Sim.LVL_H` (2.0) per level; `Sim.hl` holds each tile's level (`calc_levels`,
  run by `gen_heights`, so terrain changes follow). A ramp tile counts as the level below until near its top.
- Vision (`Sim.update_vision`): a viewer sees its own level and below, never higher ground nor the ground behind
  it (`sight_of`, cached per entity in `Ent.sight_key` / `sight_tiles`). Aircraft and Jump Troopers in a hop see
  every level (`lvl_of`). A viewer on the highest level, and every viewer on a flat map, uses the plain circle.
- Anything that fires at the player shows, with the 3 x 3 tiles around it, for `Sim.SHOT_REVEAL` seconds.
- `height_tests()` (inside `map_tests`) checks it. `AF_MODE=height` shoots the rules on the terrain lab plateau,
  `AF_MODE=levels` every campaign mission with raised ground (whole map and its first ramp).
- The enemy has its own sight on maps with raised ground (`Sim.vis1`, `enemy_vision()`, same height rule, and a
  player unit that fires at it shows for `SHOT_REVEAL`). `seen_by(team, e)` is the one check for targeting: use it in
  any new targeting code. The enemy always knows where buildings stand; on flat maps `seen_by` for the enemy is
  always true (its sight radius already limits it).
- Skirmish maps (64 x 64) get mirrored hills: `Sim.SKIRMISH_HILLS` (three layouts, picked by seed), laid by
  `skirmish_levels()` on the player's half and mirrored for the enemy. `skirmish_height_tests()` checks them.
- A building never stands across two levels (`can_place`), and the AI puts its guns on the highest ground near
  its base (`ai_spot`).
- Look: `Ground.lip_image` draws a pale rim along the top of every cliff (`lip_tex` in the ground shader) and each
  level is drawn a touch lighter. The first time the player is shot from higher ground, `Sim.damage` shows a hint
  once per match (`hg_tip`). `sight_of` skips rays when no higher ground is in reach. `AF_ONLY=perf` prints the cost
  of vision on every mission with raised ground.

- Natural terrain (Guillaume 2026-11-30: "cliffs too steep", "too blocky"): `Sim.soften_cliffs` turns each level's
  edge into a rocky slope (the cliff tile is drawn at the foot, the slope runs from the walkable top edge out 1.2 to
  2.7 tiles, concave, lumpy), and `Sim.soften_shores` blurs the height grid along shores and river beds so water
  lines curve. Both change H only (look and line of fire); terr, elev, hl and paths stay on the tile grid. The water
  shader blends the float height texture itself (`bed_at`): phones often cannot filter float textures, which drew
  the water in squares. `AF_AT=x,y` points the close shot of `AF_MODE=levels`.

## Naval and air warfare (Guillaume 2026-11-29: "naval and air war to take much more space")

- Plan (8 phases, approved 2026-11-29): Claude Doc "Aurite Front: naval and air warfare plan". Phase 1 is the
  groundwork below; the faction phases add the real units and structures on top of it.
- Shallows: `Sim.shal` (1 per tile) on SAND tiles. Land units wade (`D.SHALLOW_SPD`, path cost `D.SHALLOW_COST`),
  boats (`mob` 1) sail them, deep hulls (`d.deep`, `Sim.mob` 3, grid `astar_d`) do not. `Sim.wet(i)` is water or
  shallows; `Sim._resolid(x, y)` keeps all four grids right after any terrain change. Map keys: `"shelf": n` (water
  within n tiles of land), `"shallows": [[x, y, r]]`, `"fords": "shallow"` (gaps become fords), `"isles": [[x, y, r]]`,
  `"keepSea": true` (do not carve land paths to key points: islands need a transport). `MapGen.patch` fill
  `"shallow"`.
- Reefs: `"reefs": [[x, y, r]]` put aurite on water or shallows, `D.REEF.rich` times a land field, resting and
  regrowing by `D.REEF.rest` / `grow`. Harvesters look for ore by their own movement class (`find_ore`).
- Sea structures: `d.sea` buildings go on wet tiles only (anywhere seen, as shore buildings), drawn at `D.SEA_Y`;
  land buildings refuse shallows; a terrain change that dries a sea structure's tile destroys it.
- Transports: `d.hold` (room), `Sim.bulk(u)` (infantry 1, others 4, `d.bulk` overrides; 0 = cannot board). Ent fields
  `pax` (ids aboard), `abd` (the transport), `board`, `unl`. `board_order`, `unload_order`, `drop_pax` (ground within
  `D.DROP_R`), `_spill` (a transport lost at sea or in the air takes everyone with it; in the shallows or on land they
  get out). Passengers are hidden with `intun = 1e9` and `under`. Touch: with units picked, tap your transport to board
  (with only transports picked, tap a unit to fetch it); UNLOAD then a tap sets them down (`unload_aim`). A land move
  that can't get there toasts "No way across".
- Bombers (`d.bomber`): `bomber_tick` flies through the target, drops, flies on `D.BOMB_RUN` tiles and comes round.
  Fighters (`d.aaOnly`): `can_hit` aircraft only, guarding out to `D.GUARD_R`.
- Radar: boats and deep hulls are long hull icons.
- Lab: `Campaign.labs().sea`; `naval_tests()` (`AF_ONLY=naval`) uses test-only types (`t_barge`, `t_deep`, `t_bomber`,
  `t_fighter`, `t_rig`) removed afterwards; `AF_MODE=sea AF_SHOT=dir` shoots the bay, wading, boarding, UNLOAD and the
  landing (a Hydrofoil made a transport for the shot).
- Phase 2, the Pact's navy (`AF_MODE=seapact`, `_naval_pact` in the tests): the Slipway's upgrade is the Drydock
  (`count("drydock")` counts aged Slipways, like "bloom" for Gardens); Dreadnought (deep hull, flak tubs as a `w2` with
  `"air": true`), Flak Barge, Landing Barge (hold 8), Dredger (a boat harvester: unloads at the nearest shore building,
  `d.shore`, from the water), Mudskipper (hover with `d.swim` speed on open water), Hauler Zeppelin (hold 10), Ember
  Zeppelin as a bomber with `d.carpet` extra bombs (`drop_bomb`, `D.CARPET_GAP`). Sea Fort and Pontoon Bridge are sea
  structures from the Yard; a bridge (`d.bridge`) marks `Sim.brg`, which `walk()` treats as land and boats can't pass;
  when it goes (`_drop_bridge`) anything left on it over open water sinks. Sea structures have no concrete slab.
- Water look: the shader's `deep` runs from 0.06 to 0.34 of depth, so shallows read light and open water dark.
- Phase 3, the Vanguard (`AF_MODE=seavan`, `_naval_vanguard`): the Sea Pad (`seapad`, a sea `pad`) and the Offshore
  Drill Rig (`rig`, a sea `pump` on a reef) go on water inside Signal (`can_place`: sea structures follow the
  "signal" place rule). Aegis Cruiser (deep hull, rail, Aegis shield, point lasers as an `"air"` w2) and Manta
  Hover-Lander (hold 5) are made at the Sea Pad and flown in onto it (`roll_out` sets deep hulls on deep water). Lance
  Interceptor (`aaOnly`), Talon Strike Bomber (`d.stealth`: cloaked until it drops, visible that many seconds after;
  `d.strike`: structures and ships only), Kite Transport (`kite`, hold 6, the dropship's model). Every land unit,
  the Walker too, wades shallows.
- Phase 4, the Choir (`AF_MODE=seachoir`, `_naval_choir`): the Reef Garden (`reefg`, a sea Garden on a reef: pays,
  Pods, Hum over the water) grows the Leviathan (deep hull, hold 8, crystal spit at aircraft as an `"air"` w2).
  Hollow Thralls are Drowned Thralls (`mob` 2 with `swim`, `d.seafloor`): on open water they walk the sea floor,
  `under` (hidden, drawn sunk) until 1.5 s after they fire; a ship within 3.5 tiles finds them (`upd_sense`, sonar).
  `plan_tunnel` also takes a tunnel when there is no way on foot (water), so Burrows link islands. Shrike Flock
  (`aaOnly`, pack 3) and Bloat (air `suicide` with `shards`: bursts into a crystal field) grow at a Bloom Garden.
  Stealth bombers show as ghosts to their owner like cloaked units.
- Phase 5, the AI on the sea and in the air (`sim.gd`, "naval and air AI"): on only in skirmish and in a mission with
  `aiSea: true` (`sea_ai(M)`), so campaign missions play as before until phase 7 retunes them. `ai_sea(id)` reads the
  map once a minute: `island` (the AI's Yard is not on the ground that floods from the enemy goal, `comp`), `sea`
  0..1 (water on the line between the bases, reefs) and `reefs`. `ai_sea_build` adds anti-air once it saw enemy
  aircraft (`tm.air_seen`), the faction's `yard` on a wet map (Vanguard walks a Signal Mast to the shore first) and
  its `ai_reef_b` (rig, Reef Garden) on a reef; `ai_sea_veh` picks transports (`ai_lift`) for island fights, the
  Pact's Dredger (`ai_reef_u`) and warships (`ai_fleet`) by how wet the map is (more after a ship was lost to a
  cloaked or sea-floor attacker, `tm.stealth_hit`); `ai_sea_air` picks fighters (`ai_ftr`) after seeing aircraft,
  bombers (`ai_bomb`) and an air transport. `ai_sea_think` guards the base with fighters, raids harvesters, power
  and production with bombers (`_ai_raid_target`, fighters escort; every 150 s, 90 s on Hard), runs the fleet
  (`_ai_fleet_tick`: Hard keeps three home, groups of three sail on the nearest enemy in reach of the water) and
  lands armies (`_ai_landing`: board, `_ai_sail` to the reachable beach with the fewest seen guns, unload, attack).
  Easy and Recruit (`ai_soft()`) never land or raid. Transports, bombers, fighters and ships stay out of the waves
  (`ai_special`); on an island map the waves are only aircraft, hovercraft and units already ashore. Tests:
  `_naval_ai` (island lab `_isle_mission`); AI duels on it: `AF_ONLY=duel AF_MAP=isle`.
- Phase 6, skirmish maps (`sim.gd`): the setup screen's Battlefield row (`main.sk_map`, `opt.map`) picks one of
  `Sim.SKIRMISH_MAPS` or Random (`Sim.smap` holds the one in play; `MAP_INFO` names it). "crossing" is the river map
  (`gen_map`), now with its fords as shallows and a reef either side of the middle ford; the others are `SEA_MAPS`
  specs for MapGen given for the player's half (`sea_map()` adds the mirror images) and `gen_sea_map()` copies that
  half onto the enemy's, middle line included, then lays a causeway base to base if a walkable map has no land
  route. Twin Coasts (lake chain down the middle, open flanks), Archipelago (`keepSea`, an island each), Delta
  (shallow channels and islands, a plateau by each base), Highland Lakes (lakes and two plateaus each). `SEA_HINT`
  tells the AI how much each map is about the sea. Ore under rock is cleared with `== D.ROCK` (water sorts after
  rock: `>=` would wipe the reefs). Text view: `AF_ONLY=maps`; screenshots: `AF_MODE=seamaps`; duels on a map:
  `AF_ONLY=duel AF_MAP=twin`.
- Phase 7, campaign missions (`campaign.gd`, `sim.gd` mission setup): nine episodes now use the sea and the sky
  (I-1, I-3, I-7, II-1, II-4, II-7, III-3, III-6, III-8). Mission keys: `"pboard"` starts the player's infantry
  aboard transports (`board_start`, boats placed on water via `_sea_slot`); `"bridges": [{"at","team"?,"tag"?}]`
  lays Pontoon Bridges (`lay_bridge`, after `board_start`); posts flagged `"sea"` sit on water and skip the key
  carve, `"lift"` posts skip the carve too (I-7's plateau is reachable only by air). `squad` puts boats on water;
  the reach/enter "who" accepts `"ground"`, and units aboard a transport never count for reach or enter. MapGen's
  start clear turns water within 7 tiles of p0 into grass: keep boat spawns further out. New field manual CARDS
  for every sea and air unit (`tutorial_data.gd`). Screenshots: `AF_MODE=seamissions`; test: `_naval_missions`.
- Phase 8, look, sound and balance: boats leave foam wakes (`view3d._wake`, particle "foam" stretched along the
  heading; spray off fast hulls); a ship destroyed on water lists and goes under (`_anim_sink`, its model kept
  `SINK_T` after death) and `Sim.splash()` throws up white water and a foam ring (also shells and bombs that land in
  the sea, instead of a scorch). Reefs glow amber through the water: the water shader reads `reef_tex` (one texel a
  tile, refreshed with the ore in `upd_reefs`). Bombers whistle (`sfx/whistle`), boats sound a horn when ready
  (`sfx/horn`, `splash`; `tools/synth.py`). New announcer keys `naval_ready`, `air_ready`, `transport_attack`
  (rows in `tools/voice_lines.tsv`, rendered with `tools/voice.py --only ...`). Balance: the Vanguard AI plans the
  next Deep Drill or Offshore Rig while a field still holds `D.AI_PUMP_LOW` (`_pump_lasts`), `ai_ore` only aims at
  land fields joined to its base (`_land_from`), and it walks a Mast out to a reef for a rig; the Reef Garden's
  rate is 18 like a Garden's (reefs are already richer). Screenshots: `AF_MODE=seafx`. Duels on every sea map
  (both seats) after this: Ashen vs Vanguard 7:3 (Vanguard won 3 of 5 from the second seat), and the Choir wins
  every pairing on every map, as it already did on the dry map before the naval work: a faction balance question.

## Campaigns on high ground, sea and air (Guillaume 2026-11-29: "adjust the campaigns to take advantage of the 3d terrain and the new naval/air capabilities")

- Plan (approved, 5 phases: groundwork, then Campaign I, II, III, then balance): Claude Doc
  https://claude.ai/artifact/CFvqeT7sGrFttX6R3y3qSA. Every episode keeps its story, lines and goal order; maps, enemy
  setups and unlocks are redesigned so cliffs, the sea and the sky decide how it is won.
- `"aiSea"` per mission: false (default), `"air"` (fighters, bombers and raids only: no yards, reef structures, fleet
  or landings) or true / `"full"` (`sea_ai`, `sea_full`). In a campaign episode (a mission with `"ep"`) the enemy lands
  troops only when the player picked Hard (`ai_lands`); skirmish and the test labs keep landing on Normal. Easy
  (`ai_soft`) never raids or lands, as before.
- Scripted air raids: a spawn group with `"go": "raid"` attacks what the AI's bombers would (`_ai_raid_target`,
  harvesters, then power and production, the least guarded first), scouted (no sight needed).
- Conditions: `{"lvl": "hard" | [levels]}` (the difficulty picked on the briefing) and `{"watched": tag, "r"?}` (an
  awake enemy with that tag sees a player unit by the height rule: `Sim.sees(e, u, r)`), for rim watch posts that
  raise the alarm.
- New story lines for an episode go in a segment at the END of the episode in `story/c<n>.md` (after **Scenes**, e.g.
  `**Field** (radio during play)`), so no existing key shifts (the 3D story scenes use them); render only those with
  `story_av.py voice --model <dir> --only I-3 --missing`.
- `route_tests` (`AF_ONLY=routes`, also in the full run) checks every goal of every episode can be reached (on foot
  with regions open, by water when the player has boats or hovercraft, by air with Kites, Haulers or lift posts, by
  tunnel for the Choir) and prints the ground level of each target; `campaign_rule_tests` checks the tools above.
- Phase 2, Campaign I: I-1 guns on the cliff edge, I-2 far islands cut off (Sea Pad, Mantas, Rig unlocked at the
  middle islands; Mudskipper raid), I-3 Kettleford on a terrace (ramps at the ford and the bridgehead) with Gyro
  Hammers, I-4 two climbable tables with rich fields and Gyro/Zeppelin raids (Lance unlocked), I-5 rim watch posts
  (`watched` alarm), I-6 the spires on hills and artillery on the north ridge (Talon unlocked), I-7 guns on the
  fortress rim and flak on the lift plateau, I-8 a wider Cinder River with an Ironclad and a Dreadnought, terrace
  artillery and `aiSea: "full"` (Aegis unlocked). Their new radio lines are the `**Field**` segments of
  `story/c1.md`. `iron_terrain_tests` checks them. `AF_MODE=levels AF_EPS=I-1,I-2` shoots only those episodes.
- Phase 3, Campaign II: II-1 the Rise (level 1, hold it), II-2 the church on a hill and a Hydrofoil patrolling
  the river, II-3 an ambush ridge, II-4 cliff ledges with rangers over the road, II-5 the wall on a step over the pass
  (Mast and Gyro unlocked, Skyhawk raids on Normal/Hard), II-6 the Comms Array on an isle in a lake (Pact sea tech,
  `aiSea: "full"`, Hydrofoils hit the comms), II-7 a plateau over the Saint's road (Sea Fort, Pontoon, Dreadnought),
  II-8 two steps up to the Redrock rim (`aiSea: "air"`, Talon raids). `ashen_terrain_tests` checks them.
  Note: `levels` ADD up, so two overlapping rects of z 1 make level 2.
- Phase 4, Campaign III: III-1 rim guards and an enemy Spotter Drone patrol over the crater, III-2 a raised field
  (one ramp), river reefs and a Pact Dredger, III-3 the gun wall on a step and Kettleford a step higher, III-4 a
  quarry pit (a level of z -1 inside a z 1 rect) with a Gyro patrol, III-5 Shrike and Bloat unlocked, Skyhawk raids
  on Normal/Hard, III-6 the tower on a rise, `aiSea: "full"`, a Hydrofoil hunts the first Reef Garden (`go: "reef"`),
  III-7 the two Glass Flats tables of I-4, Talon raids, Zeppelin with Vey, III-8 the fortress two steps up the
  headland with Aegis Cruisers and Mantas in the harbour. `choir_terrain_tests` checks them.
- Phase 5, balance: `ai_raids()` keeps AI bomber raids off when the player picks Easy in a campaign (a mission's
  own `diff` only shifts one step, so a "hard" episode on Easy used to still raid). `AF_ONLY=normal AF_LVL=easy,normal,hard`
  runs the idle check on each level and lists the enemy sea and air units met in the first 4 minutes. Field manual
  card `home`s follow the unlock schedule (Sea Pad/Rig I-2, Lance I-4, Talon I-6, Aegis I-8, Mast/Gyro II-5,
  Slipway/Dredger/Mudskipper II-6, Sea Fort/Pontoon/Dreadnought II-7, Zeppelins II-8, Shrike/Bloat III-5).

### Choir balance pass (2026-11-30)
The Choir won every AI duel, on every map and from both seats, before and after the naval work. The cause is its colony
snowball: each Garden budded free Spires and Burrows, sent Seeds that rooted free Gardens, and idle units "fed" aurite
home, so by minute 5 an AI Choir had about 10 Gardens and 9 Spires. Tuned (all in `data.gd` unless noted):
`COLONY` bud 45→90 s and 1 bud per Garden (was 2), Seed every 150 s and 1 on the map (was 80 s, 2), feed 0.6→0.35/s;
Garden rate 18→14 (Reef Garden 14, Bloom 23→19, Cathedral 28→23); `upd_garden` floor 0.4→0.3 of full rate on a thin
field; the AI plants up to min(6, 2 + t/150) Gardens counting Reef Gardens (was min(7, 2 + t/110)) and builds a second
Reef Garden only for pump factions; Shard Spire 24→20 damage; Knot 700→600 HP. Duels after (normal, 30 games, every
map, both seats): Choir–Ashen 6:4, Choir–Vanguard 8:2, Ashen–Vanguard 7:3, so the Vanguard is now the weakest.
Fight lab: `AF_ONLY=armies AF_A AF_B AF_V AF_N [AF_HUM=1] [AF_SKIP=type,..]` (equal-value armies of each AI mix).
Note the duel's first seat is handicapped: team 0 can only build where it sees (`can_place`), so compare both seats.

## Flight (Guillaume 2026-11-30: "I don't want the aerial units to have a fixed height above the ground", "I'm a bit skeptical about planes hovering")

- Plan (4 phases, approved 2026-11-30): Claude Doc "Aircraft in Aurite: C&C benchmark and proposal". Planes fly like
  planes (passes, circling, they land on their pad); helicopters, drones and airships may hover.
- `d.fly` picks the flight class (`D.AIR`): "" hover craft, "jet" (Lance, Talon), "swoop" (Shrike Flock: flies like a
  jet, never lands), "high" (Zeppelins).
- Phase 1, height: `Ent.alt` is the aircraft's own height, eased by `Sim.upd_alt` (after `upd_unit`, every air unit)
  toward `Sim.air_goal`: jets and airships the level high band `Sim.air_top` (`D.AIR.top_pad` over the tallest ground
  of the map, set by `calc_air_top` at the end of `gen_heights`); the rest the low band, `D.ALT` over the highest ground
  under, beside and up to `max(look, spd * 0.8)` tiles ahead (`air_floor`: the sea counts as 0). Height changes at
  most `D.AIR.climb` (jets `jet_climb`) up and `sink` down a second. Everything that needs an aircraft's height uses
  `Sim.lift(e)` (height over the ground under it): `muzzle_h`/`aim_h`, picking, bars, badges, radar, tutorial
  arrows, the view. Tests: `flight_tests` (`AF_ONLY=flight`).
- Phase 2, jets never hover: `is_jet(u)` units run `Sim.jet_tick` instead of the walk/hover code. `jet_fly` turns at
  most `D.AIR.turn[fly]` a second at cruise speed (inside the map and out of closed regions); a sent jet flies to the
  spot and circles it (`jet_orbit`, `D.AIR.orbit` tiles at `orbit_spd`); on a target it flies passes: fixed guns
  fire only within `D.AIR.aim` of the nose, it breaks off at `D.AIR.break` tiles or once past the target
  (`_jet_overshot`) and flies on far enough to come round in one turn (`_jet_run`, at least `D.AIR.pass` tiles or
  2.2 turn radii, `jet_turn_r`). Bombers keep `bomber_tick` with the same arcs. The view banks jets into turns
  (`r.bank` from the change of heading).
- Phase 3, the pad: a jet (`fly` "jet") with nothing to do for `D.AIR.home_t` seconds flies home (`go_home`) to its pad
  (`find_pad`: its `lz`, else the nearest Landing Zone or Sea Pad of its team) and lands on a free parking spot
  (`pad_spot`: four on the deck, a ring of eight round it; `_free_spot`), gliding in over the last `D.AIR.glide` tiles
  and sinking `jet_sink` a second to `deck_h`. `Ent.park`: 0 flying, 1 going home, 2 parked (`pad_tick`). A parked
  jet is a ground target (`Sim.airborne(e)` is false: `can_hit`, fighters, `"air"` w2 weapons). Any order takes it off
  (`_take_off`); a parked fighter scrambles at enemy aircraft within `D.AIR.scramble` tiles of the pad; a jet bomber
  counts its drops (`Ent.ammo`, `D.AIR.runs`), flies home when the bay is empty (if it has a pad), rearms
  `D.AIR.rearm` seconds and goes back to its target (`Ent.resume`). A pad lost under parked jets puts them in the air.
  No pad: jets keep circling. Recording: `AF_MODE=flight AF_SHOT=dir` with `--write-movie out.avi --fixed-fps 30`
  (hover craft over a cliff from the side, two Lances on a drone, then the pad).
- Phase 4, AI and balance: passes cut how often a jet can fire, so the Lance fires a burst of two rockets twice as
  often (`rof` 0.5, `salvo` 2) and the Shrike Flock fires faster (`rof` 0.15) and breaks off closer
  (`D.AIR.break` per class: jet 1.4, swoop 0.6). Air fights of equal value (Lances against Gyros, Glassmoths,
  Zeppelins, Shrikes, Hornets; Shrikes against Gyros, Skyhawks, Zeppelins) end within a few seconds and a few hundred
  credits of the old hovering numbers. A jet lets go of a target only beyond its pass length past the old range, so a
  pass does not drop it. The AI does not count a jet going home or filling its bay as free (`ai_sea_think` idle); an
  attack order to a parked bomber that is still rearming waits for the full bay, and a bomber sent out empty goes
  home first. All 24 episodes still hold 4 idle minutes on Normal; Vanguard against Ashen duels on Twin Coasts are
  unchanged (the Pact wins them before and after: the Vanguard balance question stays open).

### Vanguard balance pass (2026-12-01)
After the Choir pass the Vanguard was the weakest army: 30 duels on current main (every map, both seats) gave the Pact
18:12 and the Choir 22:8 over it, and it lost every game on Islands. Causes and fixes:
- Its AI stayed on two Deep Drills all game: a third drill waited for 1200 aurite in hand, which it never had while its
  factories spent every coin. `Sim._ai_drills()` now sets the number of live pumps it keeps (2, 3 after 2:30, 4 after
  5:30, +1 on Hard), paid for as they go up, with no hoarding.
- With no pump left that still has a field, it orders no units until the next drill or rig is paid for (`broke` in
  `ai_think`), so it can no longer strand itself at 0 aurite with no income.
- Islands: its land runs dry by minute 8 and the nearest reef was often out of a Mast's reach. The Offshore Drill Rig
  now carries its own relay (`signal` 4 in its def): it goes on any reef the team has seen, outside Signal, and never
  goes dark (`can_place` skips the Signal rule for sea structures with their own `signal`). The AI aims rigs with
  `_rig_reef` (live reef, not under its own pump, within 6 tiles of water of its own land) and tops up its pump count
  with rigs when its land is short.
- Drills and rigs refine a little on the spot: `gain` 1.05 aurite per unit of ore (`upd_drill`).
- Units: Warden Tank 900→800 and 380→420 HP, Railtank 1700→1500, Jump Trooper 450→350, Trooper 60→70 HP; the `rail`
  weapon does 0.8 against heavy armour (was 0.5), which also helps the Hydrofoil and Aegis Cruiser against warships.
Duels after (50 games a pairing, every map, both seats): Vanguard–Pact 30:18 (2 draws), Choir–Vanguard 29:21; Choir–Pact
is untouched at 30:14 (6 draws). So the Choir is still on top and the Pact is now the weakest. Note `gain` is touchy:
1.10 gave Vanguard–Pact 32:14, 1.0 gave 19:30. Seat matters a lot (team 0 builds only where it sees): from the AI's
seat (team 1) the Vanguard now wins 21 of 25 against the Choir, from team 0 none, so always compare both seats.
All 24 episodes on Easy, Normal and Hard still hold the idle check (`AF_ONLY=normal AF_LVL=easy,normal,hard`) with
about the same units left.

## Cutscene quality pass (Guillaume 2026-12-02: "Plan and execute the cutscenes improvement")

Plan doc: https://claude.ai/artifact/SoDNk1jwdBak1tSzRqbeGZ (shorter parts, people that move, phone readability,
broken format, expressive voices).
- Faces: the speaker GLBs carry three more blend shapes, `brow_up`, `frown` and `smile`, written straight into the
  GLB by `tools/people/face_extra.py` (pygltflib + numpy; no Blender: re-running replaces them). `Story3D.animate_rigged`
  drives them from `p.mood`, which `broadcast.gd _mood()` sets per line: "grave" (hold, dead air, the Cantor) frowns,
  leans in and gestures wider, "ask" (a question) lifts the brows, "warm" (a sign-off) smiles and sits back; on plain
  lines the brows rise on loud syllables. Everything eases (`p.fx`, `p.lean`).
- Cameras: `Story3D.more_cams` adds "side", "low" and "tight" to every set from its close shot; a middle beat picks
  its angle from the line key and beat (`_beat_cams`), so episodes differ but a replay cuts the same way.
- Readability: the Meridian screen sits right of the anchor (the close shot no longer puts his head over the logo),
  rooms have more ambient light and a face light from the lens side (`env.face` per set), the tactical map is lighter
  with bigger marks and labels, subtitles are 25 UI units.

## Fair duels and honest mission checks (Guillaume 2026-12-02: "improve all the rest" after the whole-game review)

- The old duel tool measured the seat, not the faction: team 0 was thought for by the AI but still played by the
  player's rules (it built only where it had seen, targeted only what it saw, never auto-repaired, its idle harvesters
  stayed idle, no rally, no Choir feeding), so seat B won 45 of 56 games. `new_game(..., {"ai0": true})` makes team 0
  a full AI: `Sim.is_ai(team)` replaces the `team == 0` checks that are about who plays (can_place, seen_by, idle
  harvesters, formation), `teams[0].ai` turns on the AI's repairs and feeding, and the two AIs think in turn in
  `step`. `AF_ONLY=duel` uses it (`AF_OLD=1` for the old lopsided duel). Real games are unchanged (`ai0` is off).
  Run `godot/tools/duels.sh [games per map and seat] ["a:b c:d"]`: every pairing, every skirmish map, both seats, in
  parallel, with a seat A : seat B total that should stay near even.
- `AF_ONLY=play` plays episodes honestly with `tests/player_bot.gd` (player rules, fog, no teleports or kills by
  hand): base and production by the skirmish AI (`ai_think(tm, true)`), the army moved toward each goal, heroes kept
  behind the line, guards cleared before a capture, Scrappers sent to separate wrecks. `AF_EP=I-3,II-5`,
  `AF_LVL=easy,normal,hard`, `AF_SEEDS=n`, `AF_MIN` (default 40), `AF_DBG=2` prints both armies every 20 s.
  A win proves an episode can be won by real play; a loss is a lead, not proof (the bot is a plain player, it
  cannot sail or use transports, so I-1, I-2 and II-6 time out). `AF_ONLY=list` prints every episode's goals.
- Mission fixes from it: own units never auto-fire on a building the current goal wants captured (`Sim.spare_ids`,
  II-2's Furnaces); II-3 ends in defeat when no Scrapper is left (it soft-locked); II-8's Engine charges only after
  the marker is planted (`"swFrom"`: goal index); I-4 drills pump at 60% (`"pumpm"`; it was won in 3 minutes,
  before its raids); III-2 counts only awake Gardens 8 tiles apart (`count` takes `"apart"` and `"awake"`) with
  1500 starting aurite and earlier raids (it was won in 81 s). MapGen also takes `"orem"` (field richness).
- Faction rebalance on the fair tool (before it the Choir won 38 of 39 games against the others; earlier passes #270
  and #288 were tuned on the biased tool): Garden rate 14 to 12 (Bloom 16, Cathedral 20, Reef Garden 12), colony bud
  90 s to 150 s and Seed 150 s to 200 s, Shard Spire 20 to 17 damage, Vanguard drill gain 1.05 to 1.08, the Pact AI
  builds a third refinery after its turret. 80 games per pairing over all maps and both seats: Vanguard-Pact 38:42,
  Choir-Vanguard 40:35, Choir-Pact 43:33. Re-run `tools/duels.sh 5` after any cost, rate or damage change.

## First session (2026-12-02, after the whole-game review: "improve all the rest")

A new player used to sit through about 3.5 minutes of prologue, news, briefing and intro, then a first mission that
taught boats, unloading, Kites, high ground and a hero at once under three or four stacked panels. Now:
- Before a mission (`main.begin_mission`, plan in `intro_plan`): the campaign opening (first time), the episode's news
  and briefing and the mission's intro scene each play only the first time (`_seen` keys `ep:<ep>` and the scene id).
  When the opening plays it stands in for the episode's news, so a new player gets prologue, briefing, battle.
  Skip on any cutscene or broadcast before a mission goes straight to the battle (`main.skip_intro`, `intro_skip`
  read by `play_reel`). The briefing screen's "Watch briefing again" (`begin_mission(true)`) replays them.
- The start screen's Campaign tile takes a player with no progress straight to I-1's briefing (`campaign_tile`).
- I-1 Landfall teaches moving and fighting only: the team starts on the sand (no Mantas, no Sea Forts), no Kites in
  its tech. Mantas come in I-2, Kites later. Its tutorial entry is `"quiet": true` (no unit or enemy cards: what the
  player meets is filed in the field manual silently) with one drill; `l_aegis` moved to I-3.
- I-2 teaches Signal only: the `signal` lesson is the mast steps (Deep Drills are I-4's subject), one drill (the
  relay capture), a shorter objective list.
- One thing at a time (`tutorial.gd`): while a lesson runs, cards, enemy cards and the drill list wait; the lesson's
  speaker is named in the hint box's eyebrow instead of opening the radio panel with the same words; the hint sits at
  the bottom edge. The selection plates sit beside the corner wheel at the bottom, not above it (they covered the
  objective); the radio panel slides right of the objective box when both show; UNITS hides while the cap is 0.
- Check: `AF_MODE=firstrun AF_SHOT=dir AF_DPI=400 ... --resolution 2410x1080` (I-1 from Begin with the tutorial reset,
  the team picked, and 20 s later); `AF_MODE=opening` times the whole first start.

- Unit size and combat feel (2026-12-02 review: infantry ~2 mm tall on a phone, effects 8-30 dB under the music):
  matches start at `View3D.Z_PLAY` (1.3); soldiers are drawn `Models.INF_VIS` (1.3x) bigger, view only (use
  `Models.uh(type)` for drawn heights; `D.UH`, collision and combat numbers are unchanged). Hits flash white
  (`Ent.hurt_t`, `View3D._hit_flash`), blasts in view jolt the camera (`View3D.kick`, never in cutscenes), and rounds
  glancing off armour play `hit`. `tools/synth.py` writes each sound at its own peak (`PEAK`, `PUNCH`, `DRIVE`), so
  re-render them all together. Check the mix with `AF_MODE=scale AF_MIX=all|sfx|music ... --write-movie x.avi
  --fixed-fps 20` and ffmpeg's `ebur128`: a fight's effects should sit about level with the music (-16 LUFS).
  `AF_MODE=scale` alone shoots the same fight at the start zoom (`AF_ZOOM` overrides) for size checks.

## Voice orders (Guillaume 2026-12-20: "act as a general who speaks broad orders"; "it should not cost per order"; "only native"; "give feedback on understood commands")

- Plan: Claude Doc "Voice orders for generals: plan" (https://claude.ai/artifact/KBwqCYHYotenLFfbCjeX8b). Speech is turned
  into text by the phone's OWN on-device engine only (no paid API, no bundled or downloaded speech model: Guillaume
  refused an extra package). A phone without an on-device engine simply has no TALK button.
- `scripts/orders.gd` (preloaded as `Orders`, no class_name) reads text: `parse(guesses, ctx)` takes the engine's
  guesses (best first) and returns the best reading as clauses of WHO (`all`, `sel`, `rest`, `cat:inf|veh|air|sea`,
  `type:<unit>`, `sq:<n>`) + WHAT (`attack`, `move`, `hold`, `flank` + `side`, `stop`, `home`, `scatter`, `regroup`,
  `nofire`, `fire`) + WHERE (`dir`, `kind` cross/high/ore, `base` own/enemy, `bld`, `there`, `enemy`), and every heard
  word with the slot it filled ("" = not understood, shown dim). All words are in its tables (`WHO`, `WHAT`, `DIRS`,
  `KINDS`, `BASES`, `ELSE`, `SIDES`, sound-alikes in `HEARD`, `FILLER`): a language later gets its own tables.
  A WHO after an order with its own WHO or place starts a new order ("tanks hold the bridge, infantry flank right").
- Places: `Orders.landmarks(S, D)` finds crossings (bridges, fords, causeways), high ground (`Sim.hl` > 0) and ore
  fields and names them by compass ("central ford"); `place_for` picks the one furthest along a spoken direction,
  else the nearest. Only explored places count. `main.vo_marks` is rebuilt on `on_terrain`.
- `main.voice_order(guesses)` runs each clause through the existing commands (`command`, `cmd_btn`; the units get
  selected so the player sees who got it), shows the understood-order card (`_draw_vo`: heard words coloured by slot,
  then WHO · WHAT · WHERE per order, or SAY AGAIN; the order drawn on the map; a tap on it within `VO_SHOW` undoes the
  order from a snapshot) and has the announcer answer (`ord_*` keys in `voice_lines.tsv`, priority 1).
- New in the sim: `Ent.then`, the second part of an order when its move ends (`Sim.arrive_then`): `{"o": "hold"}`
  (hold-a-place: Hold ground where it arrived) or `{"o": "amove", x, y}` (a flank's second leg). `group_move`,
  `attack_order` and STOP clear it.
- Desktop: Enter opens a box to type an order (same path as speech). Tests: `voice_order_tests` (`AF_ONLY=voiceorders`,
  a phrase corpus plus places, flank sides, hold-a-place, the second leg). Shots: `AF_MODE=voiceorders AF_SHOT=dir`.

### Voice orders: TALK button (Android, phase 2)
- `godot/tools/android/Speech.java` wraps the phone's own on-device recognizer (`SpeechRecognizer.createOnDeviceSpeechRecognizer`, API 31+; biasing strings on API 33+, `triggerModelDownload` on error 13). No bundled or downloaded model, no cloud: nothing costs per order.
- `patch_build.py` copies it and adds the `<queries>` entry for `android.speech.RecognitionService`; `export_presets.cfg` asks for RECORD_AUDIO. Both change the shell hash: players need the new APK, a `.pck` update alone has no Speech class (`talk_ok` stays false, button hidden).
- `main.gd` talk_init/talk_start/talk_end/talk_tick poll the Java class each frame (same pattern as IconSwap); results go to `voice_order()`, which shows the understood-order card.
- `radial.gd` `Talk`: hold to speak, release to send, slide off to cancel. Sits above the left half ring (mirrors with the wheel). `AF_TALK=1` shows it on desktop for screenshots.

### Voice orders: iOS (phase 3)
- `tools/ios/speech/`: `af_speech.c` is a plain-C GDExtension (no godot-cpp) exposing `ClassDB.class_call_static("AfSpeech", "cmd", op, arg)`; `af_speech_ios.m` drives SFSpeechRecognizer with `requiresOnDeviceRecognition` and `contextualStrings` (same protocol as Speech.java). `af_speech_stub.c` is a desktop stand-in to test the binding (build a .so against `godot --dump-gdextension-interface`), never shipped.
- The class is registered with `is_exposed = 0`: exposed, the 4.7 editor segfaults on quit (doc generation).
- `build.sh` runs only in the iOS workflow (macOS): it builds `bin/ios/afspeech.xcframework` and writes `res://speech.gdextension` (both git-ignored), so Android/desktop never try to load it. A future signed iOS release build must run it too.
- iOS prompts live in the iOS preset: `privacy/microphone_usage_description` and `NSSpeechRecognitionUsageDescription` in `application/additional_plist_content`.
- `main.gd` `_tk(op, arg)` hides which engine is used. Untested on a real iPhone (no Apple account yet): the iOS CI only proves it compiles and links.

### Voice orders: showing what the mic did (2026-12-20, after "it doesn't show anything")
- The mic button shows on every phone; if voice can't work (`talk_why`: old APK, no engine) it is crossed out and a tap shows a VOICE ORDERS OFF card with the reason. `AF_TALK_WHY=...` fakes that on desktop.
- Speech.java falls back to the phone's regular recognizer (`createSpeechRecognizer`) when there is no on-device one; still the phone's own engine, no cost to us. States: starting -> listening (onReadyForSpeech) -> done/error:<code>; `level()` is the mic level.
- While held: status line (MIC STARTING / SPEAK NOW / MIC: error), live words, a level bar and the VO_HELP phrase panel (its examples are in the sim corpus). After: the card always appears (HEARD NOTHING + `talk_err` reason, or HEARD: words + the engine's other guesses when no order went out). The time-out in `talk_tick` runs before any engine call, so a failing Java call can't leave LISTENING stuck.
- 2026-12-20 build 499 said "no speech engine" on Guillaume's phone: Speech.java now also finds an installed RecognitionService by name (`queryIntentServices`, Google first) when the phone reports no default recognizer, and `diag()` gives one line (Android version, maker/model, on-device, recognizer, default service, services found) shown in small print on the VOICE ORDERS OFF card.
- 2026-12-20 build 503 on a Pixel 11 Pro (Android 17): diag said on-device true, recognizer true, yet the card said off. A Java `boolean` from `available()` did not compare `== true` through JavaClassWrapper here. Rule: Speech.java methods GDScript reads return `String` (`engine()`, `state()`, `level()`...); `available` is `engine() != ""`. The understood-order card now sits top centre, clear of the corner wheel and selection plates.
