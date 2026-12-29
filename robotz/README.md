# Robotz

Build a robot from the ground up (bottom, body, arms, head, weapons), then drive it in a 3D arena against the
computer's robots. For phones, landscape, in Godot 4.7. The game's text is in French.

Play: https://guillaumefont.github.io/games/robotz/ (Android APK: `robotz.apk` there; it updates itself).

Twelve weapons and twelve opponents. A win brings half the materials of the beaten robot (iron, copper, crystal), and the
workshop builds new parts with them. Parts are never lost.

## Controls

- **Left thumb**: joystick, the robot moves all the time.
- **Right thumb**: joystick to aim. Around it, **TIRER** fires every weapon and one button for each kind of weapon fires
  only that one. Nothing ever fires by itself. Sliding from a fire button aims too, and the last aim holds for a moment.
- Keys: WASD / ZQSD to move, arrows to aim, Space for TIRER, 1 to 9 for each weapon.

## Rules

- Five robots against five, in a wide arena with pillars for cover. No time limit: a team loses when its five robots are
  destroyed. The computer plays the other nine.
- One life for each robot, shown over it. No part breaks before the end.
- Shots go through team mates. A light aim assist corrects a shot that is a few degrees off. No luck anywhere.
- Compact body: 6 insect legs or 4 wheels, 4 arm points. Large body: 4 wheels or 2 mechanical legs, 6 arm points.
- Small, medium and big arms take 2, 3 and 4 points. One weapon per arm, one on the body, one on the head, none on the legs.
- Weapon strength 1-2 fits anywhere, 3 needs the body or an arm, 4-5 the body or a big arm. Wherever it sits, a weapon
  reaches every height.
- Weapons share the robot's power: each one beyond two slows them all down a little.

See `AGENTS.md` for how the code is laid out.
