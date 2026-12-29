# Robotz

Build a robot from the ground up (bottom, body, arms, head, weapons), then drive it in a 3D arena against the
computer's robots. For phones, landscape, in Godot 4.7. The game's text is in French.

Play: https://guillaumefont.github.io/games/robotz/ (Android APK: `robotz.apk` there; it updates itself).

Twelve weapons and twelve opponents. A win brings half the materials of the beaten robot (iron, copper, crystal), and the
workshop builds new parts with them. Parts are never lost.

## Controls

- Thumb on the **left half**: joystick, the robot moves all the time.
- **TIR** button on the right: hold it, every weapon in range fires at its own pace. While it is held the robot turns
  to face the opponent; the white mark shows the part the aim assist chose.
- Keys: WASD / ZQSD / arrows and Space.

## Rules

- Compact body: 6 insect legs or 4 wheels, 4 arm points. Large body: 4 wheels or 2 mechanical legs, 6 arm points.
- Small, medium and big arms take 2, 3 and 4 points. One weapon per arm, one on the body, one on the head, none on the legs.
- Weapon strength 1-2 fits anywhere, 3 needs the body or an arm, 4-5 the body or a big arm. Wherever it sits, a weapon
  reaches every height.
- Where you stand decides what you hit: the body from the front (the legs for close weapons), the arm from its side,
  the head from behind.
- Every part has its own strength and comes off when it breaks. A robot that lost half of its bottom falls and crawls.
- Weapons share the robot's power: each one beyond two slows them all down a little.
- You lose when your head or body breaks. After 60 seconds the least damaged robot wins. No luck anywhere.

See `AGENTS.md` for how the code is laid out.
