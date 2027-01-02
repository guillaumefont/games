# Notes for coding agents

Grand Prix de Gym is a portrait 3D gymnastics game in Godot 4.7, designed with Constance (Guillaume's
daughter, 9) and Guillaume on 2026-11-27/28. It started as a single-page web prototype (Three.js) and was
ported to Godot on 2026-11-28 with the same rules and numbers. Keep it simple and readable for a child:
French text, big shapes, short words.

## The game

- Four apparatus ("agrès"), each a real competition event, ten levels each, four difficulty settings
  (`Rules.DIFFS`: Facile, Moyen, Difficile, Très difficile: speed and timing-window multipliers).
- You play with **gestures** drawn with a finger: swipes up/down/left/right, and from the middle levels
  shapes (`Gestures`: a loop, U, L, J, Z), recognised generously (it is a child's game). The cards
  ("pancartes") come down a column on the right: only the next one waits above a frame, small, so
  you see what is coming (Guillaume, 2026-12-01: the next one, not all of them), and the current one drops into the frame when the
  gesture is due: they come down with the music and reach
  the frame on the beat. The finger's line is drawn on screen
  (green when it counted, red when not). A shape started on time keeps its timing until the finger
  lifts, and time almost freezes while it is drawn. The next move can also be drawn early, as soon as its card is shown: it is kept ("Prête !", green tick on the card) and she does it by herself at its best moment (`GymEvent.input`, `armed`, `perfect_now()`; only the next move, order unchanged; a wrong gesture still costs points). Guillaume, 2026-12-13. Taps only for the vault's run-up. Keyboard:
  arrows, O U L J Z, space. Guillaume, 2026-11-30.
- The camera follows her a little when she is in the air (`Game.air`).
- Score like real gymnastics: D (difficulty, sum of the figures done) + E (execution out of 10, minus
  deductions listed on the result). The last level of every apparatus is worth D = 10 (tested).
  Gold/silver/bronze from the note against the best possible one (`Rules.medal`). The next level opens
  only at a target score (`Rules.target`: 85 % of the best possible note, shown in the
  score box during the routine and on the result). Guillaume's call, 2026-11-29.
- **Everything is in music** (Guillaume, 2027-01-01: "time the moves to music, like a rhythm game").
  Each card has a `time` on `GymEvent.clock`, a beat of the song (`beat` seconds long), and the clock
  follows `Music.song_time()`. `judge()` rates a gesture: within `perfect_window()` it is "parfait",
  within `window()` it counts for −0,1. A shape counts from the moment the finger starts it. A move
  drawn in advance costs nothing but is never "parfait". Perfect moves in a row (`streak`) add instruments
  (`Music.layer`, at 2 and 4). On screen a gold ring closes on the frame and touches it on the beat
  (`Hud._draw_beat`); the result says how many were perfect.
  The tempo never changes during a song, so the old slow motion on each gesture (Guillaume, 2026-11-29)
  is only left on the vault's springboard, before the song starts (`in_window()`, `Rules.DIFFS[].slowmo`).
- Levels add figures; from Constance (2026-11-28): "plus ça monte, plus ça ralentit un tout petit peu" so
  there is time to do everything. Guillaume wants it to stay genuinely hard ("l'intérêt d'un jeu c'est aussi
  de tomber sur des morceaux difficiles"): that is what the difficulty setting is for. Don't make the game
  easier across the board.

- **She composes her routine first** (Guillaume, 2027-01-02: "on a tous les éléments à l'avance, on les met
  dans l'ordre et ensuite on fait la combinaison qu'on a choisie"; it replaced a training where each move was
  asked for live). The same screen before every routine: tap moves to add them, drag a card to move it, tap it to take
  it out; then "C'est parti !" and it is played like any routine.
  - **Training** ("Entraînement", foot of the badge): every move, up to 8, nothing saved but the routine.
  - **Competition** ("la gymnaste choisit la difficulté de l'enchaînement"): starts from the level's own routine, so
    "C'est parti !" at once plays as before. Moves of the levels reached, and one place more than that routine. D is
    what she picked; the target and the medals stay the level's (`Rules.max_d`), so a harder routine leaves
    room for mistakes and too easy a one can't reach the target (the screen says so).

Per apparatus (`scripts/vault.gd`, `bars.gd`, `floor_event.gd`, `beam.gd`, all `GymEvent`):
- **Vault**: tap fast to run (speed bar), swipe up on the springboard (it lights up), swipe up to push off
  the table, then the figures in the air (salto up, twists left/right), swipe down to land. A faster run
  and a good push give a longer flight. The run-up is free, on a drum roll; the take-off starts the song
  (`song_cue`), then push on beat 1, a figure every 2 beats (1.5 after a slow run), landing on a beat. Figures not finished in the air: a fall.
- **Uneven bars**: she circles the bar a quarter turn per beat; swipe on the beat, when her body is in the
  middle of the green arc. Most moves have three spots per turn (in front, up top, behind) and come
  `LEAD` = 2 beats after the previous one, so gestures follow
  quickly (Guillaume found waiting a full turn boring, 2026-11-30). Lâcher and the dismounts
  only in front. Lâcher flies to the high bar, the Sortie lands on the mat. `MAX_MISSES` late passes: a
  fall (ragdoll).
- **Floor**: in music, seen from above at an angle. Cards scroll to a frame on the beat
  (`FloorEvent.WINDOW`, `PERFECT`). Her run-up ends on the beat; after a rondade or a flic-flac, saltos go
  backward on the same line, else forward (`FloorEvent._plan`, `FIGURES`). The routine follows the music's clock (`Music.song_time`).
- **Beam**: she walks by herself; each figure is drawn on its spot (coloured pad, light column, sign
  with the gesture) and reached on a beat (`_plan`, `_stride`: she walks a little faster or slower to be
  there on time), the dismount at the end over the mat. The walk is only as long as the figures need (`FIRST` + `GAP`
  per figure; Guillaume found the beam too long, 2026-12-01): one pass that starts close to the first
  figure, or, when that is longer than the beam, there and back in 3 shorter passes (no figure in a
  turn); at each end she waits for a drawn U to do a styled half-turn (else she turns by herself
  once its beat has passed, −0,1). Guillaume, 2026-11-30. Positions along the passes are `s`, not `x`.
  No balance to keep: Constance asked for that (2026-11-28) after trying a balance gauge.
  Every figure has its own shape so they read apart (Guillaume, 2026-12-01: chat and biche looked
  the same): saut groupé (knees to the chest), saut de biche (front knee bent, back leg long, travels),
  saut de chat (one knee then the other), pirouette with the free foot at the knee. Five dismounts,
  harder through the levels (`Rules.BEAM_EL` keys `sortie*`, `BeamEvent.is_dismount`): groupée,
  carpée, tendue, vrillée (J), double salto (loop). On the floor the saut de mains goes forward,
  the flic-flac backward.

## Code

- `rules.gd`: all data (figures, levels, difficulty), medals, saves (`user://grand_prix_de_gym.json`,
  temp file + backup).
- `gym_event.gd` + one file per apparatus: pure logic, no nodes. `pose()` tells the gymnast where to be.
  Positions use the prototype's 800 x 400 side view (`Rules.GROUND` is the floor); `Gymnast.x3/y3` map
  them to metres.
- `routine.gd`: the routine put together by the player (which moves are open, how many, saves in
  `save.routines`), given to the events as a list of keys (`Game.make_event(..., moves)`; none: the level's own).
  A move added to `Rules` gets its button by itself. `compose_panel.gd`: its screen (`Game.state` "compose").
- `moves.gd`: how her body goes through each figure, like real gymnastics (Guillaume, 2027-01-01: "more
  realistic gymnast movements"). `SHAPES`: joint angles in degrees; `MOVES`: per figure, key rows (time,
  shape, body pitch, twist, way along, what holds her: feet, hands or air). To add or change a
  figure, edit its rows and look at it with `tools/film.gd`. Walking and running (`gait`) go by distance, so
  feet don't slide; `giant` is the swing around a bar.
- `gymnast.gd`: the body (simple shapes, long-sleeved leotard, face, ponytail). `apply()` takes a pose of type
  `ground`, `air`, `bar` or `ragdoll`; the joints chase the angles (springs), then the body is placed by
  what holds her: hands stay on the bar, the lowest foot or hand stays planted, and in the air her centre of
  mass follows an arc and everything turns around it. Verlet ragdoll for falls. The feet never go into what
  is under them (Guillaume, 2026-11-30: they sank into the mats), and hanging from a bar she bends at the
  hips so her feet clear the mat. Her fists close on the bar (`grip`, `hold` in the pose: in the pirouette one hand
  always stays on it), and the camera looks at the bars from the side (`Game._bars_side`) so that no post hides
  her hands (Guillaume, 2027-01-02). Tested in `body_test.gd`.
- `arena.gd`: hall, crowd (MultiMesh), apparatus, beam spots, bars arc, springboard light.
- `menu.gd`: the main menu, "le badge de championne" (Guillaume's pick, 2026-11-30, from three mockups:
  he found the old menu bland, too long, with options that did not matter). An athlete's badge on a
  lanyard: a live photo of the gymnast (a SubViewport sharing the 3D world, camera set by `Game`),
  her first name (`save.name`, editable), the difficulty shown as a category (Débutante, Confirmée,
  Experte, Championne; tap to change), leotard colours, and the four events. Tapping an event plays
  it. **No level choice**: an event starts at its highest open level (`MenuScreen.level_of`); the
  "how to play" texts are behind the "?" button. Fredoka font (`fonts/`, OFL). Laid out on a
  720-wide portrait page, scaled and centred.
- `wardrobe.gd` / `wardrobe_panel.gd`: the progression beyond levels (Guillaume, 2027-01-01). Each level's
  best medal gives stars (3/2/1, counted from `save.best`, never spent) and the stars open leotards and
  hair accessories (`Wardrobe.ITEMS`), worn from "Ma tenue" on the badge. Passing every level once must
  be enough for all of them (tested), since the menu never goes back to an earlier level. The four
  apparatus are never locked. The result shows the stars, what was won, and the new figures of the
  level that opens (`Rules.new_figures`). Patterns are tiling textures put on `Gymnast.suit_mat` by
  triplanar mapping: a new body only has to keep using `suit_mat`, `neck` and `pony`.
- `gestures.gd`: the shape models (also drawn on the cards and beam signs) and the recognizer
  (resample, normalise, mean distance; a loop is total turning). Tested in `tests/gesture_test.gd`.
- `hud.gd`: result, score boxes, pop-up words, drawn in logical units with 400 on
  the short side (`frame()`, `lw` x `lh`: about 400 x 800 in portrait, 800 x 400 in landscape);
  the column of pancartes, the strip of the whole routine at the bottom (`_draw_routine`: one small
  card per move, ✓ done, ✗ missed, pink current; Guillaume and Constance, 2026-12-13, it replaced
  the progress dots) and the finger's line in screen pixels (frame on the right: at the
  bottom in landscape, at 3/4 of the height in portrait).
- Portrait is the normal way (Guillaume, 2026-11-30): `project.godot` is 720 x 1280, orientation
  portrait on Android. A landscape window (computer browser) still works: `Game._fit_window()` switches
  the base size to 1280 x 640 and the camera uses its landscape framing. In portrait
  `Game._portrait_camera()` uses a taller lens and follows her closer on every apparatus.
- `juice.gd` (+ `crowd_sounds.gd`): the excitement (Guillaume, 2027-01-01). It watches the routine and
  never changes its rules or score. A clean move: stars, claps, the crowd jumps. The beautiful ones
  (`Juice.is_beautiful`: the hardest of the routine and the last; in the vault only the last figure): slow
  motion at the top (`speed()`, only if `GymEvent.can_slow()`: the last move only, never on the vault, the
  rest follows the music), camera closer, ribbons behind her feet. Clean moves in a row: "3 de suite !".
  Landings: chalk, a small shake, applause; no fault at all: confetti and "Sans faute !". A fall: "oh".
  An apparatus says how far she is through a figure in the air with `air_k()`. The crowd moves in a
  shader (`Arena.CROWD_SHADER`). Hall sounds are synthesised once, into their own players, apart from
  the music's stream and clock. Tested in `tests/juice_test.gd`.
- `game.gd`: states, camera, input. `music.gd`: everything synthesised in an
  AudioStreamGenerator (one loop per apparatus, effects), no audio files.

## Tests and shots

- `tests/game_test.gd`: every apparatus played well (first and last level, Moyen and Très difficile:
  full D, no deduction, gold), played badly, timing, difficulty, saves.
- `tests/body_test.gd`: the gymnast through every routine (no NaN, no jumps, ends standing on the floor),
  a ragdoll fall that rests on the mat, beam spots, music.
- `tests/routine_test.gd`: routines of any moves in any order done in full, then the compose screen.
  `tools/shots_routine.gd`: its screenshots.
- `tools/shots.gd`: screenshots of the real game. Needs a display:
  `xvfb-run -s "-screen 0 1280x640x24" godot --rendering-driver opengl3 --fixed-fps 60 --path . --script tools/shots.gd -- out_dir`
- `tools/film.gd`: film strips of every figure from the side (its header has the command).
- `tools/icon.py` draws the icons (Pillow): a gold medal on a pink ribbon with a white gymnast in a split
  leap. Constance and Guillaume picked it on 2026-11-30 out of five proposals (she disliked the old one).

## Self-update (Android)

Same scheme as Vantage (Guillaume, 2026-11-30): `scenes/boot.tscn` (`scripts/boot.gd`) is the main scene. It
checks `update.json` at launch and loads a newer `grand-prix-de-gym.pck` built for the same shell; a new shell
(engine, `project.godot`, `export_presets.cfg`, the updater) offers the new APK instead, so avoid needless
edits to those files. `boot.gd` must not use any game class. The menu also checks quietly (`Game.check_update`)
and shows a "Nouvelle version N" button (`Game.refresh_game()`); the menu's last line is the build id and a
"Chercher une mise à jour" button (`Game.version_tap()`: looks now, says "c'est la dernière version" or
"pas de connexion", restarts into a newer build). Guillaume asked for it, 2026-11-30.
Tests load `scenes/main.tscn` directly; `tests/update_test.gd` covers the updater.
The "Android Store" preset (feature tag `store`) never updates itself and asks for no network access.
