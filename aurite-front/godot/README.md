# Aurite Front (Godot 4 port)

The low-poly 3D RTS from `aurite-front-3d/index.html`, rewritten in Godot 4.7 with GDScript.
Same map generator, units, buildings, factions, AI and skirmish, plus three 8-mission campaigns:
*Embers of the Pact* (play the Ashen Pact, red), *Iron Tide* (play the Vanguard, blue, a year later) and
*The Hollow Song* (play the Hollow Choir, green, against both armies; open from the start), with heroes,
hand-shaped maps in six landscapes and objectives beyond destroying a base (escort, rescue, capture, hold, hunt, survive, mine).

## The Hollow Choir
A third army, green, playable in skirmish, as the AI and in campaign III (pick it under *Choose your army* or *Enemy army*):
miners and deserters from both sides who stayed too long near raw aurite underground.
- **No refinery or harvesters.** A *Crystal Garden* yields aurite on its own every few seconds and drinks the ore
  within 5 tiles, so put it on an ore field.
- **Tunnels.** *Burrows* can be dug anywhere you have seen (not within 7 tiles of an enemy building) and let you
  build around them. Ground units ordered far away walk into the nearest burrow (or the Command Yard) and come out
  of the one nearest their destination when that is clearly shorter.
- **Swarm units, light armour only:** Hollow Thralls (cheap, trained in threes by the AI), Burrow Sappers (dig
  underground while moving, unseen and untouchable, then surface to set a charge that wrecks buildings),
  Skitters, Glass Mantises (spine launchers, their anti-armour), Geode Lobbers (artillery that leaves a field of
  shards hurting enemy ground units) and Glassmoths (fragile, cannot hit aircraft).
- **The Cantor**, a hero trained once at a time: friendly units near the Cantor fire 30% faster and mend slowly.
- **Shard Spire** defence and the **Chorus Well** superweapon: the ground hums, crystals burst up and a large
  shard field stays for 18 s.
- Shared types are swapped through `D.sub()` (`garden` for `refinery`, `thrall` for `rifle`, `geode` for `arty`).

## Building upgrades
Select one of your buildings and press **UPGRADE · cost** (bottom left, next to Repair and Sell). The building keeps
working while the upgrade is paid and built, under a scaffold with a gold progress bar; tap **UPGRADING n% ✕** to
cancel and get the aurite back. When it finishes the model changes (gold trim plus the parts below). A dimmed button
means a requirement is missing; tap it to see which. Same set for every faction (the Choir has the garden instead of
the refinery):

| Building | Upgrade | Cost / time | Needs | Gives |
|---|---|---|---|---|
| Reactor | Super Reactor | 450 / 12 s | Refinery (Garden) | +150 power (250), 1000 hp; taller towers, fusion core |
| Refinery | Deep Refinery | 1000 / 15 s | Comms Array | +25% aurite per load, 1400 hp; roof derrick, two tanks |
| Crystal Garden | Bloom Garden | 900 / 14 s | Comms Array | +40% aurite, 1150 hp; crystal spires at the corners |
| Barracks | Drill Hall | 600 / 10 s | War Factory | infantry trains 35% faster, 950 hp; armoured upper floor |
| War Factory | Heavy Works | 1200 / 16 s | Comms Array | vehicles build 30% faster, 1500 hp, −40 power; second deck, crane |
| Sentry Gun | Heavy Sentry | 400 / 8 s | War Factory | 44 damage (30), range 6.5 (6), 750 hp; twin barrels |
| Flak Nest | Flak Battery | 450 / 8 s | War Factory | 34 damage (24), range 8.5 (7.5), 650 hp; four barrels, radar |

Selling an upgraded building refunds half of both prices. The AI upgrades in skirmish; in the campaigns it only does
so on Hard, so Easy and Normal play as before.

## Install on Android
`build/aurite-front.apk` is a debug-signed APK (package `io.aurite.frontgodot`, 64-bit arm64 only, Android 6.0+).
Copy it to the phone and open it (allow "install unknown apps"). It installs next to the older WebView app.

## Controls
- **Touch**: drag moves the map, pinch to zoom (past a 12% dead zone). **Radar**: pinch far out and the whole map shows
  as icons, each squad a numbered badge. The controls are the map's: drag to move the map, tap a badge (or an icon)
  to pick, swipe across badges and icons to pick several, tap a target; pinch in to come back down. It replaces the old minimap and MAP button. Tap a unit to select it, then tap ground to move
  or an enemy to attack; tap another own unit to switch to it. **Hold, then drag** box-selects; with units selected,
  a hold that starts on open ground sets formation facing instead, one that starts on your own unit still boxes.
  Hold and let go deselects. `main.gd PAN_FINGERS = 2` switches to two-finger panning with a plain one-finger box
  (Guillaume tried it and preferred one finger). **Double-tap a unit** selects every unit of that type on screen.
  **Hold on open ground, then drag** (units selected) to place a formation along the drag line; it faces away from you for a left-to-right drag. You see a preview while dragging.
  Long-press a build button to cancel it. **»** in the top bar hides the side panel (build menu,
  remembered in `user://prefs.json`); **« BUILD** shows it again and reads **« READY** when a building waits to be placed.
  The side panel follows the selection: nothing selected (or the Yard) lists structures, a producer lists the units it
  trains (sub-tabs on a Landing Zone or Garden), a building or units show their orders (Upgrade, Repair, Sell, Muster,
  Fuse). Top-bar chips, one per kind of producer you own, show what each is making: tap one to select it (again: the
  next one), tap a ready building to place it. While the panel is hidden it peeks out for a selected building.
  Selected units get orders in the panel: **Hold** (fight only what is in reach, never chase), **No fire**, **Scatter**,
  **To base**, plus **Jump** (Jump Troopers: tap where to land), **Strip** (Scrappers strip wrecks instead of
  reviving them) and **Fuse** (Thralls). A selected producer's **Loop** repeats its queue: each finished unit goes back to the end. Hold a unit button to queue five; tap an item's corner ✕ to cancel one. Drag a ready
  building out of the menu to place it (drawn 70 UI units above the finger). **Squads** on the bottom strip form by themselves: give two
  or more selected units an order and they become a squad (numbers 1 to 5, keys 1 to 5 on a keyboard). Tap a squad to
  select it, tap again to centre. Ordering part of a squad splits it off, ordering whole squads together merges them.
  ALL selects everyone without changing squads; NEW holds units in no squad, and JOIN (with a squad selected) adds them.
  A mixed selection shows type chips above the strip: tap one to keep only that type. The objective box folds into an OBJECTIVE button after 8 s
  and comes back for each new goal. Tap targets around units are wider (32 UI units), and orders give a short vibration.
- **Mouse**: click to select or command, drag to box-select, **double-click** for the whole type,
  **right-drag** to face a formation, middle-drag or WASD to scroll, wheel to zoom, right-click a build button to cancel.

## What changed from the web version
- Colours follow the faction: the Vanguard is blue, the Ashen Pact red.
- Fire is terrain-aware. Direct-fire weapons need a clear line over the terrain: units with a blocked shot move closer, and turrets pick another target. Mortars fly a real ballistic arc whose peak clears every hill on the way. A shell that meets a hillside bursts on it.
- Formation facing by drag (see controls).
- Buildings have more low-poly detail (windows, rails, pipes, fans, lamps, sandbags, a crane, a flag) and animations: they assemble inside a scaffold with a glowing cut line and sparks, come apart top-down when sold, and sink and tilt when destroyed. Harvesters throw aurite crystals into their bin and stream them into the refinery, which shows a floating "+N". The war factory door rolls up when a unit comes out.
- Sound effects and the march are pre-rendered from the same synth recipes (`tools/synth.py`).
  The calm and combat layers of the march crossfade with how hot the fighting is.

## Layout
- `scripts/data.gd`: units, buildings, factions, landscapes (autoload `D`)
- `scripts/campaign.gd`: both campaigns' missions; `scripts/mapgen.gd`: campaign map shapes
- `scripts/sim.gd`: the simulation: pathfinding (AStarGrid2D), combat, harvesting, production, AI, campaign goals
- `scripts/models.gd`: low-poly models built from primitives, baked to one vertex-colour mesh per moving part
- `scripts/view3d.gd`: terrain, water, decor, fog of war, entity sync, particles, camera
- `scripts/ui.gd`, `scripts/main.gd`: HUD, side panel, overlays, input gestures, game flow
- `scripts/audio.gd`: sound pool with stereo pan buses, music layers

## Build
```
godot --headless --import
godot --headless --export-debug "Android" build/aurite-front.apk
```
You need the Godot 4.7.2 export templates. Set `export/android/android_sdk_path` (it needs `build-tools/*/apksigner`)
and `debug_keystore` in the editor settings. This APK was signed with the same debug keystore as the WebView APK
(`aurite-front-3d/apk/android-wrapper-src.tgz`).

Tests: `godot --headless --path . tests/sim_test.tscn` (AI vs AI soak + every mission's setup). With a display,
`AF_SHOT=<dir> godot --path .` takes screenshots and `AF_INPUT=1` also replays touch gestures. `AF_MODE=menus` shoots each menu screen (start, skirmish, field manual, briefing, pause, end) instead. `AF_MODE=camp` shoots every campaign briefing and map. `AF_MODE=icon` repaints the app icon from the menu's own shield and battlefield code (`icon.png`, adaptive `icon_fg.png` + `icon_bg.png`) and writes a set per story stage to `store/icons/` (1024 store/iOS icon plus adaptive layers) for the optional icon swap. `AF_MODE=loading` taps Begin on mission 1 (scenes unseen) and logs every drawn frame: the loading card must be up on the first frame, and no scene may make a sound before its own first frame is drawn (`LOAD`/`NEXT` lines; `NEXT BAD` means sound under a held frame). `AF_MODE=splash` repaints the boot splash art into `splash.png` (run it at `--resolution 2400x1080`). `AF_MODE=b` shoots every building model and the build, sell, collapse and harvesting animations. `AF_MODE=choir` shoots the Hollow Choir: skirmish pick, buildings, units, a fight with shard fields and the Cantor's aura, a burrowing sapper and the Chorus Well. `AF_FAC` and `AF_ENEMY` pick the armies for the default screenshot run.
