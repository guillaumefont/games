# Notes for coding agents

Robotz is Guillaume's robot building and fighting game, started 2026-12-28. The rules and the plan, in French, are in
the project's recap document (validated by Guillaume on 2026-12-28):
https://claude.ai/artifact/KXWDQ47jSsCFb6epWyxTEV. Read it before changing a rule: it separates Guillaume's own rules from
suggestions. The look is the "Mécha blindé" style: white, dark blue and orange plates, glowing cyan attachments.

## Guillaume's rules, not to be changed without asking

- Three bodies, bare: each part is put on by the player (2026-12-29). Small: small arms, on 6 insect legs or 4 wheels. Medium:
  up to medium arms. Big: up to big arms, on 4 wheels or 2 mechanical legs. No attachment points underneath.
- Every robot has four places for weapons: two on top of the shoulders, two a little below them (2027-01-01, replaces the
  counts for each body, the head and the arms). Arms stay, without weapons. The bigger the arm the more damage (2026-12-29).
- One movement module on the back (2027-01-01): his list of twelve is `Parts.MODULES`. It only moves the robot: no damage and no push
  on opponents, ever. Never permanent: switched on with the one button of the fight, it lasts a few seconds, then recharges.
- Two modes, chosen over the fight button: destroy the other team, or the zones A, B and C (2027-01-01, in addition, never instead).
- No fists: the saw and the hammer ("piston" in his words) replace them (2026-12-30).
- The look is that of the screenshot he sent on 2027-01-01 (another mech game): industrial platform in the sky, low camera behind
  the robot, map at the top left, life at the bottom. Everything here is original: copy nothing of that game.
- The workshop is a canvas on the left and the parts on the right: a part or a weapon is built, then dragged onto the robot
  exactly where the player wants it. Never mount a weapon for him (2026-12-29).
- Nothing is free: the first materials are just enough for a first simple robot (2026-12-29).
- Weapons unlock little by little. The submachine gun replaced the bolt gun (2026-12-29).
- No weapon on the legs. A weapon can hit any height, down to the ground, wherever it is mounted.
- The robot moves all the time with a joystick on the left; a second joystick on the right aims (2026-12-29). Since the camera is
  behind the robot both follow the view: the right one turns the robot and the view towards where it points.
- Firing is automatic: every weapon fires while the aim joystick is held. No other button in a fight than the module's
  (2026-12-30, replaces the "tirer", weapon and fist buttons). `Sim.Robot.chosen` can still pick some of the weapons.
- The bodies are angular and aggressive, not round (2026-12-30).
- Simple robots that still look aggressive: with more detail he "understood nothing any more" (2027-01-02). Few big faceted plates, one
  face (the head), and one rule for colours: plates white (tinted by team), joints nearly black, weapons and modules gunmetal, one orange mark.
- Five robots a team, a very large arena, no time limit (2026-12-29).
- One life for the whole robot, in a bar over it. No part is lost during a fight (2026-12-29).
- Shots have their real colour: grey bullets, grey rockets, nothing yellow (2026-12-29).
- Parts are built from materials won in fights (iron, copper, crystal), never bought. Mechanical legs cost much more
  than the rest. The twelve weapons of `Parts.ARMES` are his validated list.
- Extra decoration on the robots is shown to him as images first. He chose shoulder plates, wings, horns and spikes
  (2026-12-29): `Parts.DECOS`, no effect in a fight. Add no other before he says yes to its image.

Asked for and not built yet (2027-01-01): a super weapon on the back under the module, 5 shots a fight, that locks several targets (he
has to choose which).

Claude's choices, told to him, that he may change: in the zones mode, a point a second for each zone held, 150 to win, a destroyed robot is back after 6 s;
  durations, recharge times and prices of the modules; each arm adds 3, 6 or 10 % to the damage of the weapons; each new team beaten
unlocks the weapon of its leader (`Parts.ORDRE`); the medium body takes any bottom; a big body also takes smaller arms; a spare part can be taken apart and gives all its materials back, so nobody
gets stuck; the computer plays the team mates; decorations are built with a few materials (iron or copper), one of each kind, and
four opponents wear some.

## Code

- `scripts/parts.gd`: every part with its numbers, the building rules, the opponents. Balance is changed here.
- `scripts/stock.gd`: what the player owns, prices, and what a win brings (half the materials of the beaten robot).
  `Stock.from_old` and `Game._load` keep older saves working (parts of before `"v": 2` become materials): never break them.
- `scripts/sim.gd`: the fight, without nodes and without randomness (60 steps a second). `scripts/bot.gd` drives a robot.
- The walls are `Sim.HALF`, mirrored for the other half. `tools/models/arena.py` reads the same list and draws
  `models/arena.glb`: run it again (4 minutes) after changing them. `tools/sky.py` makes the sky, the sea and the floor plate.
- A robot has a height (`Robot.y`): jumps, flight, tops of the walls. Between two robots on the ground walls are endless in height, once one
  is up their real height counts (`Sim.hidden`, `Sim.stops`).
- `scripts/arena.gd` shows a `Sim` (camera, shots, debris); `scripts/robot_view.gd` assembles one robot. They never decide.
- A place on the robot has a name ("bras_0", "arme_0" to "arme_3", see `Parts.at` and `Parts.put`), used by the build, the
  view, the workshop and the tests.
- `scripts/workshop.gd` (building screen, dragging), `scripts/hud.gd` (joysticks, health), `scripts/game.gd` (flow, save).
- No MultiMesh and no particle node in the arena: on Guillaume's phone a flat green covered the whole fight (2026-12-30). Never
  reproduced on a computer, instanced drawing is only the suspect. `scripts/jet.gd` draws flames and sparks with plain meshes.
  The pause menu shows the phone's graphics chip, so that a screenshot of it tells which one it is.
- `scripts/boot.gd`: self-update, same as Zinc. It must not use any game class.
- `models/parts.glb` and `scripts/part_data.gd` are written by `tools/models/export.py` (needs `pip install bpy`).
  The drawings of the weapons are in `tools/models/weapons.py`.
- `tools/thumbs.gd` then `tools/icons.py`: pictures of the parts and app icons. `tools/sounds.py`: every sound, synthesised.
- `tools/shots.gd`: screens of the real game.
  Stronger weapons should win more: about 70 % for forces 4 and 5, 50 % for force 3, 30 % for 1 and 2.
  `tools/balance_armes.gd` compares the weapons, `tools/ladder.gd` plays the whole progression with materials.

Vertex colours are stored as sRGB, so every material that reads them needs `vertex_color_is_srgb`.

On 2026-12-29 Guillaume's phone drew one glowing surface as huge cyan bands across the arena. It could not be reproduced
on a computer, where every transform and index is sound, so the cause is only suspected to be the phone's graphics driver.
As a precaution `parts.glb` and `arena.glb` are imported without mesh compression, levels of detail or shadow meshes, and the puffs of smoke
come from a fixed pool instead of a new mesh each. Keep it so unless a phone shows it is not needed.
The renderer also logged `Parameter "material" is null` whenever a material was freed together with the mesh that used it
(a rocket, a weapon, an old robot). Materials are now shared or kept one turn longer (`RobotView._plain`,
`Arena._old_paint`) and that error is gone: treat it as a bug if it comes back.

## Tests

```
godot --headless --path . --import
godot --headless --path . --script tests/sim_test.gd
godot --headless --path . --fixed-fps 60 --script tests/play_test.gd
godot --headless --path . --script tests/update_test.gd
```
