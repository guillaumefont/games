# Notes for coding agents

Robotz is Guillaume's robot building and fighting game, started 2026-12-28. The rules and the plan, in French, are in
the project's recap document (validated by Guillaume on 2026-12-28):
https://claude.ai/artifact/KXWDQ47jSsCFb6epWyxTEV. Read it before changing a rule: it separates Guillaume's own rules from
suggestions. The look is the "Mécha blindé" style: white, dark blue and orange plates, glowing cyan attachments.

## Guillaume's rules, not to be changed without asking

- Compact body: 6 insect legs or 4 wheels. Large body: 4 wheels or 2 mechanical legs. No attachment points underneath.
- Arms take 2, 3 or 4 points, fixed on top of the body around the head.
- No weapon on the legs. A weapon can hit any height, down to the ground, wherever it is mounted.
- The robot moves all the time with a joystick on the left; a fire button with aim assist on the right.
- Parts are built from materials won in fights (iron, copper, crystal), never bought. Mechanical legs cost much more
  than the rest. The twelve weapons of `Parts.ARMES` are his validated list.

## Code

- `scripts/parts.gd`: every part with its numbers, the building rules, the opponents. Balance is changed here.
- `scripts/stock.gd`: what the player owns, prices, and what a win brings (half the materials of the beaten robot).
  `Stock.from_dict` and `Game._load` keep older saves working: never break them.
- `scripts/sim.gd`: the fight, without nodes and without randomness (60 steps a second). `scripts/bot.gd` drives a robot.
- `scripts/arena.gd` shows a `Sim` (camera, shots, debris); `scripts/robot_view.gd` assembles one robot. They never decide.
- `scripts/workshop.gd` (building screen), `scripts/hud.gd` (joystick, button, health), `scripts/game.gd` (flow, save).
- `scripts/boot.gd`: self-update, same as Zinc. It must not use any game class.
- `models/parts.glb` and `scripts/part_data.gd` are written by `tools/models/export.py` (needs `pip install bpy`).
  The drawings of the weapons are in `tools/models/weapons.py`.
- `tools/thumbs.gd` then `tools/icons.py`: pictures of the parts and app icons. `tools/sounds.py`: every sound, synthesised.
- `tools/shots.gd`: screens of the real game. `tools/balance.gd`: bots fight each other and print win rates.
  `tools/floor.py` draws `textures/sol.png`, one quarter of the arena floor.
  Stronger weapons should win more: about 70 % for forces 4 and 5, 50 % for force 3, 30 % for 1 and 2.
  `tools/balance_armes.gd` compares the weapons, `tools/ladder.gd` plays the whole progression with materials.

Vertex colours are stored as sRGB, so every material that reads them needs `vertex_color_is_srgb`.

On 2026-12-29 Guillaume's phone drew one glowing surface as huge cyan bands across the arena. It could not be reproduced
on a computer, where every transform and index is sound, so the cause is only suspected to be the phone's graphics driver.
As a precaution `parts.glb` is imported without mesh compression, levels of detail or shadow meshes, and the puffs of smoke
come from a fixed pool instead of a new mesh each. Keep it so unless a phone shows it is not needed.

## Tests

```
godot --headless --path . --import
godot --headless --path . --script tests/sim_test.gd
godot --headless --path . --fixed-fps 60 --script tests/play_test.gd
godot --headless --path . --script tests/update_test.gd
```
